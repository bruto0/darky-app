<#
.SYNOPSIS
Incrementally rebuilds both release APKs and installs them over wireless ADB.

.DESCRIPTION
Reuses the per-flavor worktrees and Gradle caches of build-both-parallel.ps1.
Only APK artifacts are built; AABs and Yandex Disk uploads are skipped.

Wireless devices are discovered through adb mDNS, not from a hardcoded serial.
The phone is checked before the build and the list is refreshed immediately
before installation. Press Enter at the menu to select the last advertised
device, or enter its number. -Device selects one serial, instance, or endpoint
without showing the menu.
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 120)]
    [int]$DiscoveryTimeoutSeconds = 5,

    [ValidateRange(1024, 16384)]
    [int]$GradleHeapMb = 6144,

    [string]$Device
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Invoke-Adb {
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [switch]$AllowFailure
    )

    # adb routinely writes informational messages to stderr. Only its exit
    # code (and, for install, the Success line) is authoritative.
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $raw = & $script:AdbPath @Arguments 2>&1
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousPreference
    }

    $lines = @()
    if ($null -ne $raw) {
        $lines = @($raw | ForEach-Object { "$_" })
    }
    $text = $lines -join [Environment]::NewLine
    if (-not $AllowFailure -and $exitCode -ne 0) {
        throw "adb $($Arguments -join ' ') failed (exit $exitCode).`n$text"
    }
    return [pscustomobject]@{
        ExitCode = $exitCode
        Lines = $lines
        Text = $text
    }
}

function ConvertFrom-MdnsServices {
    param([AllowEmptyCollection()][string[]]$Lines)

    $result = @()
    $seen = @{}
    foreach ($rawLine in @($Lines)) {
        $line = "$rawLine".Trim()
        if ([string]::IsNullOrWhiteSpace($line) -or
            $line -eq 'List of discovered mdns services') {
            continue
        }

        $parts = @($line -split '\s+')
        if ($parts.Count -lt 3) { continue }
        $instance = $parts[0]
        $serviceType = $parts[1].Trim().TrimEnd('.')
        $endpoint = $parts[2]
        if ($serviceType -ne '_adb-tls-connect._tcp') { continue }
        if ($endpoint -notmatch '^(\[[0-9A-Fa-f:.]+\]|[0-9.]+):(\d{1,5})$') {
            continue
        }

        $port = [int]$Matches[2]
        if ($port -lt 1 -or $port -gt 65535) { continue }
        $serial = "$instance.$serviceType"
        if ($seen.ContainsKey($serial)) { continue }
        $seen[$serial] = $true
        $result += [pscustomobject]@{
            Instance = $instance
            ServiceType = $serviceType
            Endpoint = $endpoint
            Serial = $serial
        }
    }
    return $result
}

function Get-WirelessAdbDevices {
    param([Parameter(Mandatory = $true)][int]$TimeoutSeconds)

    $started = Invoke-Adb -Arguments @('start-server') -AllowFailure
    if ($started.ExitCode -ne 0) {
        throw "Could not start adb server.`n$($started.Text)"
    }
    $mdns = Invoke-Adb -Arguments @('mdns', 'check') -AllowFailure
    if ($mdns.ExitCode -ne 0 -or $mdns.Text -notmatch 'mdns') {
        throw "adb mDNS discovery is unavailable.`n$($mdns.Text)"
    }

    # adb lists services discovered and still active. Poll long enough for a
    # freshly restarted server to receive advertisements, and keep the last
    # complete snapshot so the menu contains all devices visible right now.
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    $latest = @()
    do {
        $response = Invoke-Adb -Arguments @('mdns', 'services') -AllowFailure
        if ($response.ExitCode -eq 0) {
            $snapshot = @(ConvertFrom-MdnsServices -Lines $response.Lines)
            if ($snapshot.Count -gt 0) { $latest = $snapshot }
        }
        if ((Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 500
        }
    } while ((Get-Date) -lt $deadline)
    return $latest
}

function Find-AdbTransport {
    param([Parameter(Mandatory = $true)][pscustomobject]$Service)

    $response = Invoke-Adb -Arguments @('devices') -AllowFailure
    if ($response.ExitCode -ne 0) {
        throw "Could not list adb devices.`n$($response.Text)"
    }

    $entries = @()
    foreach ($line in $response.Lines) {
        if ($line -match '^(\S+)\s+(\S+)') {
            $entries += [pscustomobject]@{ Serial = $Matches[1]; State = $Matches[2] }
        }
    }

    $fallback = $null
    foreach ($candidate in @($Service.Serial, $Service.Endpoint, $Service.Instance)) {
        $entry = $entries | Where-Object { $_.Serial -eq $candidate } | Select-Object -First 1
        if ($null -eq $entry) { continue }
        if ($entry.State -eq 'device') { return $entry }
        if ($null -eq $fallback) { $fallback = $entry }
    }
    return $fallback
}

function Connect-AdbService {
    param(
        [Parameter(Mandatory = $true)][pscustomobject]$Service,
        [int]$TimeoutSeconds = 15
    )

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    $nextConnectAt = Get-Date
    $lastResponse = $null
    do {
        $transport = Find-AdbTransport -Service $Service
        if ($null -ne $transport -and $transport.State -eq 'device') {
            return $transport
        }
        if ((Get-Date) -ge $nextConnectAt) {
            $lastResponse = Invoke-Adb -Arguments @('connect', $Service.Endpoint) -AllowFailure
            $nextConnectAt = (Get-Date).AddSeconds(2)
        }
        if ((Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 500
        }
    } while ((Get-Date) -lt $deadline)

    $state = if ($null -eq $transport) { 'not listed' } else { $transport.State }
    $detail = if ($null -eq $lastResponse) { '' } else { $lastResponse.Text }
    throw @"
Device $($Service.Instance) did not become available over wireless ADB (state: $state).
$detail
Keep the phone unlocked, Wireless debugging enabled and on the same network, then retry.
"@
}

function Select-WirelessAdbDevice {
    param(
        [Parameter(Mandatory = $true)][object[]]$Devices,
        [string]$RequestedDevice
    )

    if (-not [string]::IsNullOrWhiteSpace($RequestedDevice)) {
        $matchedDevices = @($Devices | Where-Object {
            $_.Serial -eq $RequestedDevice -or
            $_.Instance -eq $RequestedDevice -or
            $_.Endpoint -eq $RequestedDevice
        })
        if ($matchedDevices.Count -eq 0) {
            throw "Requested device '$RequestedDevice' is not visible over wireless debugging."
        }
        if ($matchedDevices.Count -gt 1) {
            throw "Requested device '$RequestedDevice' matches more than one visible phone."
        }
        return $matchedDevices[0]
    }

    Write-Host ''
    Write-Host "Visible phones with Wireless debugging enabled ($($Devices.Count)):"
    for ($i = 0; $i -lt $Devices.Count; $i++) {
        Write-Host ("  [{0}] {1}  {2}" -f ($i + 1), $Devices[$i].Instance, $Devices[$i].Endpoint)
    }
    while ($true) {
        $answer = Read-Host "Select phone 1-$($Devices.Count) [Enter = $($Devices.Count), last in list]"
        if ([string]::IsNullOrWhiteSpace($answer)) {
            return $Devices[$Devices.Count - 1]
        }
        if ($answer.Trim() -match '^(?i:q|quit)$') {
            throw 'Cancelled.'
        }
        $number = 0
        if ([int]::TryParse($answer.Trim(), [ref]$number) -and
            $number -ge 1 -and $number -le $Devices.Count) {
            return $Devices[$number - 1]
        }
        Write-Host 'Invalid selection. Enter a number from the list, or press Enter for the last phone.'
    }
}

function Install-BrandApk {
    param(
        [Parameter(Mandatory = $true)][string]$Serial,
        [Parameter(Mandatory = $true)][string]$ApkPath,
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string]$Package,
        [Parameter(Mandatory = $true)][string]$ExpectedVersionName,
        [Parameter(Mandatory = $true)][int]$ExpectedVersionCode
    )

    Write-Host "Installing $Label from $ApkPath ..."
    $install = Invoke-Adb -Arguments @('-s', $Serial, 'install', '-r', $ApkPath) -AllowFailure
    foreach ($line in $install.Lines) {
        if (-not [string]::IsNullOrWhiteSpace($line)) { Write-Host "  $line" }
    }
    if ($install.ExitCode -ne 0 -or $install.Text -notmatch '(?m)^\s*Success\s*$') {
        throw "Could not install $Label (exit $($install.ExitCode))."
    }

    $packageInfo = Invoke-Adb -Arguments @(
        '-s', $Serial, 'shell', 'dumpsys', 'package', $Package
    ) -AllowFailure
    if ($packageInfo.ExitCode -ne 0) {
        throw "Could not read the installed package info for $Package."
    }
    $nameMatch = [regex]::Match($packageInfo.Text, 'versionName=([^\s]+)')
    $codeMatch = [regex]::Match($packageInfo.Text, 'versionCode=(\d+)')
    if (-not $nameMatch.Success -or -not $codeMatch.Success) {
        throw "Package $Package is not reported by dumpsys after installation."
    }
    $actualName = $nameMatch.Groups[1].Value
    $actualCode = [int]$codeMatch.Groups[1].Value
    if ($actualName -ne $ExpectedVersionName -or $actualCode -ne $ExpectedVersionCode) {
        throw "Installed $Label has $actualName+$actualCode, expected $ExpectedVersionName+$ExpectedVersionCode."
    }
    Write-Host "Installed $Label $actualName+$actualCode ($Package)."
}

function Invoke-BuildAndInstall {
    $root = Split-Path -Parent $PSScriptRoot
    $app = Join-Path $root 'app'
    . (Join-Path $PSScriptRoot 'env.ps1') | Out-Null
    $script:AdbPath = Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe'
    if (-not (Test-Path -LiteralPath $script:AdbPath -PathType Leaf)) {
        throw "Android SDK adb not found: $script:AdbPath"
    }

    $total = [Diagnostics.Stopwatch]::StartNew()
    Write-Host 'Scanning for phones with Wireless debugging enabled ...'
    $beforeBuild = @(Get-WirelessAdbDevices -TimeoutSeconds $DiscoveryTimeoutSeconds)
    if ($beforeBuild.Count -eq 0) {
        throw "No phone with Wireless debugging was visible for $DiscoveryTimeoutSeconds s. Unlock it, enable Wireless debugging, keep it on the same network, then retry."
    }
    Write-Host "Phone found. Starting incremental APK-only build of Darky and Virage ..."

    $build = [Diagnostics.Stopwatch]::StartNew()
    & (Join-Path $PSScriptRoot 'build-both-parallel.ps1') `
        -ApkOnly -SkipUpload -GradleHeapMb $GradleHeapMb
    $build.Stop()
    Write-Host ("Build finished in {0:N1} s. Refreshing the wireless device list ..." -f $build.Elapsed.TotalSeconds)

    $visible = @(Get-WirelessAdbDevices -TimeoutSeconds $DiscoveryTimeoutSeconds)
    if ($visible.Count -eq 0) {
        throw 'The build succeeded, but the phone is no longer visible over wireless debugging. Wake it, enable Wireless debugging, then rerun the script.'
    }
    $selected = Select-WirelessAdbDevice -Devices $visible -RequestedDevice $Device
    Write-Host "Connecting to $($selected.Instance) at $($selected.Endpoint) ..."
    $transport = Connect-AdbService -Service $selected
    $serial = $transport.Serial

    $versionLine = Select-String -Path (Join-Path $app 'pubspec.yaml') -Pattern '^version:\s*(.+)$' |
        Select-Object -First 1
    if (-not $versionLine) { throw 'version not found in app/pubspec.yaml' }
    $version = $versionLine.Matches[0].Groups[1].Value.Trim()
    $versionForFile = $version -replace '\+', '-'
    $versionName = ($version -split '\+', 2)[0]
    $versionCode = [int](($version -split '\+', 2)[1])
    $artifacts = @(
        [pscustomobject]@{ Flavor = 'darky'; Label = 'Darky'; Package = 'ru.impulsecrm.darky' }
        [pscustomobject]@{ Flavor = 'virage'; Label = 'Virage'; Package = 'ru.impulsecrm.virage' }
    )

    foreach ($artifact in $artifacts) {
        $apk = Join-Path $root "dist\$($artifact.Flavor)\$($artifact.Label)-$versionForFile.apk"
        if (-not (Test-Path -LiteralPath $apk -PathType Leaf)) {
            throw "Built APK is missing: $apk"
        }
        Install-BrandApk -Serial $serial -ApkPath $apk -Label $artifact.Label `
            -Package $artifact.Package -ExpectedVersionName $versionName `
            -ExpectedVersionCode $versionCode
    }

    $total.Stop()
    Write-Host ''
    Write-Host ("Done: {0} {1}+{2} installed on {3} at {4} in {5:N1} s." -f
        'Darky and Virage', $versionName, $versionCode, $selected.Instance,
        $selected.Endpoint, $total.Elapsed.TotalSeconds)
}

if ($MyInvocation.InvocationName -ne '.') {
    Invoke-BuildAndInstall
}

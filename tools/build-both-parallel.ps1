<#
.SYNOPSIS
Builds the Darky and Virage release APK/AAB at the same time.

.DESCRIPTION
Creates one reusable git worktree per brand, runs the normal build-brand.ps1
against each root in a separate process, then publishes the verified artifacts
to dist/<flavor>. Worker outputs, logs and timings live in .tmp-parallel-build.
The app/ directory must have no uncommitted changes because workers build HEAD.

Use -ApkOnly for a faster local build without AABs. Add -SkipUpload to keep
those APKs off Yandex Disk, as build-install-both.ps1 does.
#>
[CmdletBinding()]
param(
    # Each worker gets fewer MB than the 8 GB configured for an ordinary build.
    [ValidateRange(1024, 16384)]
    [int]$GradleHeapMb = 6144,

    # Build only the APKs for a fast local install. AABs are not published or
    # uploaded in this mode.
    [switch]$ApkOnly,
    [switch]$SkipUpload
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$root = Split-Path -Parent $PSScriptRoot
$app = Join-Path $root 'app'
$workerRoot = Join-Path $root '.tmp-parallel-build\workers'
$registryRoot = Join-Path $root '.tmp-parallel-build\gradle-registries'
$logRoot = Join-Path $root '.tmp-parallel-build\logs'
$flavors = @('darky', 'virage')

# Use the same toolchain as the serial build, even when this script is invoked
# without dot-sourcing tools/env.ps1 first.
. (Join-Path $PSScriptRoot 'env.ps1')

function Invoke-Git {
    param(
        [Parameter(Mandatory = $true)][string]$Repo,
        [Parameter(Mandatory = $true)][string[]]$GitArgs
    )
    # git writes normal progress lines such as "HEAD is now at ..." to stderr.
    # Windows PowerShell would turn them into terminating errors while the
    # script-level ErrorActionPreference is Stop, so inspect the exit code.
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & git -C $Repo @GitArgs 2>&1
    }
    finally {
        $ErrorActionPreference = $previousPreference
    }
    if ($LASTEXITCODE -ne 0) {
        throw "git $($GitArgs -join ' ') failed in $Repo`n$($output -join [Environment]::NewLine)"
    }
    return $output
}

function Initialize-Worker {
    param([Parameter(Mandatory = $true)][string]$Flavor)

    $path = Join-Path $workerRoot $Flavor
    $gitMarker = Join-Path $path '.git'
    if (Test-Path -LiteralPath $gitMarker) {
        $top = @(Invoke-Git -Repo $path -GitArgs @('rev-parse', '--show-toplevel'))[0]
        $actual = [IO.Path]::GetFullPath([string]$top).TrimEnd('\', '/')
        $expected = [IO.Path]::GetFullPath($path).TrimEnd('\', '/')
        if (-not [string]::Equals($actual, $expected, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Worker path is not its own git worktree: $path"
        }
    }
    elseif (Test-Path -LiteralPath $path) {
        throw "Worker path exists but is not a git worktree: $path. Remove it and retry."
    }
    else {
        Invoke-Git -Repo $root -GitArgs @('worktree', 'prune') | Out-Null
        Invoke-Git -Repo $root -GitArgs @('worktree', 'add', '--detach', $path, $headSha) | Out-Null
    }

    # Tracked files must match the main checkout exactly. Ignored build outputs
    # and Dart/Gradle caches stay in the worker so later runs are incremental.
    Invoke-Git -Repo $path -GitArgs @('checkout', '--detach', '--force', $headSha) | Out-Null
    Invoke-Git -Repo $path -GitArgs @('reset', '--hard', $headSha) | Out-Null

    # These two files are ignored by git. The signing config contains an
    # absolute storeFile path, so both workers sign with the same release key.
    foreach ($name in @('key.properties', 'local.properties')) {
        $source = Join-Path $app "android\$name"
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Required Android configuration file is missing: $source"
        }
        Copy-Item -LiteralPath $source -Destination (Join-Path $path "app\android\$name") -Force
    }

    $gradlePropsPath = Join-Path $path 'app\android\gradle.properties'
    $gradleProps = [IO.File]::ReadAllText($gradlePropsPath)
    $heapMatch = [regex]::Match($gradleProps, 'org\.gradle\.jvmargs=.*-Xmx\d+[GgMm]')
    if (-not $heapMatch.Success) {
        throw "Cannot find the Gradle heap setting in $gradlePropsPath"
    }
    $argsWithSmallerHeap = $heapMatch.Value -replace '-Xmx\d+[GgMm]', "-Xmx${GradleHeapMb}m"
    # Gradle keeps only one idle daemon per registry. Give each worker its own
    # registry so both warmed daemons stay alive between parallel runs instead
    # of one worker starting a cold JVM on every build.
    $registryPath = Join-Path $registryRoot $Flavor
    New-Item -ItemType Directory -Force -Path $registryPath | Out-Null
    $registryProperty = ([IO.Path]::GetFullPath($registryPath)).Replace('\', '/')
    $updatedGradleProps = $gradleProps.Replace($heapMatch.Value, $argsWithSmallerHeap).TrimEnd() +
        "`norg.gradle.daemon.registry.base=$registryProperty`n"
    [IO.File]::WriteAllText(
        $gradlePropsPath,
        $updatedGradleProps,
        (New-Object System.Text.UTF8Encoding($false))
    )
    return $path
}

function Quote-PsLiteral {
    param([Parameter(Mandatory = $true)][string]$Value)
    return "'" + $Value.Replace("'", "''") + "'"
}

function Get-WorkerCommand {
    param([Parameter(Mandatory = $true)][string]$Flavor)

    $worker = Join-Path $workerRoot $Flavor
    $timingPath = Join-Path $logRoot "$Flavor.timing.json"
    $logPath = Join-Path $logRoot "$Flavor.log"
    $brandArguments = "-Brand $(Quote-PsLiteral $Flavor) -Root $(Quote-PsLiteral $worker)"
    if ($ApkOnly) { $brandArguments += ' -ApkOnly' }
    if ($SkipUpload) { $brandArguments += ' -SkipUpload' }
    $lines = @(
        '$ErrorActionPreference = ''Stop'''
        '$ProgressPreference = ''SilentlyContinue'''
        '$sw = [Diagnostics.Stopwatch]::StartNew()'
        '$exitCode = 0'
        'try {'
        "    & $(Quote-PsLiteral (Join-Path $PSScriptRoot 'build-brand.ps1')) $brandArguments *> $(Quote-PsLiteral $logPath)"
        '    if (-not $?) { throw ''build-brand.ps1 reported failure'' }'
        '} catch {'
        '    $exitCode = 1'
        ('    ($_ | Out-String) | Add-Content -LiteralPath ' + (Quote-PsLiteral $logPath) + ' -Encoding UTF8')
        '}'
        '$sw.Stop()'
        "[ordered]@{ brand = $(Quote-PsLiteral $Flavor); seconds = [math]::Round(`$sw.Elapsed.TotalSeconds, 3); exitCode = `$exitCode } | ConvertTo-Json | Set-Content -LiteralPath $(Quote-PsLiteral $timingPath) -Encoding UTF8"
        'exit $exitCode'
    )
    return ($lines -join [Environment]::NewLine)
}

foreach ($command in @('git', 'flutter', 'java')) {
    if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
        throw "Required command is not available after loading tools/env.ps1: $command"
    }
}

# A worktree is taken from HEAD. Refuse to silently build different Dart/Kotlin
# sources than the serial script would use from this checkout. Build scripts
# stay in the main checkout and are passed the worker root explicitly.
$dirty = @(& git -C $root status --porcelain -- app)
if ($LASTEXITCODE -ne 0) { throw 'Could not inspect git status' }
if ($dirty.Count -gt 0) {
    throw "Build sources have uncommitted changes:`n$($dirty -join [Environment]::NewLine)`nCommit them before the parallel build so both workers build the current source."
}

$headSha = ((& git -C $root rev-parse HEAD) | Select-Object -First 1).Trim()
if ($LASTEXITCODE -ne 0 -or $headSha -notmatch '^[0-9a-f]{40}$') {
    throw 'Could not resolve the current git commit'
}
$versionLine = Select-String -Path (Join-Path $app 'pubspec.yaml') -Pattern '^version:\s*(.+)$' |
    Select-Object -First 1
if (-not $versionLine) { throw 'version not found in app/pubspec.yaml' }
$version = $versionLine.Matches[0].Groups[1].Value.Trim()
$versionForFile = $version -replace '\+', '-'

$startedAt = [DateTime]::Now.ToString('o')
$total = [Diagnostics.Stopwatch]::StartNew()
$prep = [Diagnostics.Stopwatch]::StartNew()
$workerCommands = @{}
New-Item -ItemType Directory -Force -Path $workerRoot, $logRoot | Out-Null
foreach ($flavor in $flavors) {
    Initialize-Worker -Flavor $flavor | Out-Null
    $workerCommand = Get-WorkerCommand -Flavor $flavor
    $encodedWorkerCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($workerCommand))
    $workerCommands[$flavor] = $encodedWorkerCommand
}
$prep.Stop()

Write-Host ("Prepared isolated workers in {0:N3} s (Gradle heap {1} MB each)" -f $prep.Elapsed.TotalSeconds, $GradleHeapMb)
foreach ($flavor in $flavors) {
    foreach ($name in @("$flavor.timing.json", "$flavor.log")) {
        Remove-Item -LiteralPath (Join-Path $logRoot $name) -Force -ErrorAction SilentlyContinue
    }
}
$build = [Diagnostics.Stopwatch]::StartNew()
$processes = @{}
$psExe = (Get-Process -Id $PID).Path
foreach ($flavor in $flavors) {
    $proc = Start-Process -FilePath $psExe `
        -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $workerCommands[$flavor]) `
        -WindowStyle Hidden -PassThru
    $processes[$flavor] = $proc
    Write-Host ("Started {0} worker (PID {1})" -f $flavor, $proc.Id)
}

foreach ($flavor in $flavors) {
    $processes[$flavor].WaitForExit()
}
$build.Stop()

$published = @()
$failed = @()
foreach ($flavor in $flavors) {
    $exitCode = $processes[$flavor].ExitCode
    $timingPath = Join-Path $logRoot "$flavor.timing.json"
    $workerSeconds = $null
    if (Test-Path -LiteralPath $timingPath) {
        $timing = Get-Content -LiteralPath $timingPath -Raw | ConvertFrom-Json
        $workerSeconds = [double]$timing.seconds
    }
    Write-Host ("Worker {0}: exit={1}, worker time={2} s" -f $flavor, $exitCode, $workerSeconds)
    if ($exitCode -ne 0) {
        $failed += $flavor
        continue
    }

    $label = if ($flavor -eq 'virage') { 'Virage' } else { 'Darky' }
    $sourceDir = Join-Path $workerRoot "$flavor\dist\$flavor"
    $destDir = Join-Path $root "dist\$flavor"
    New-Item -ItemType Directory -Force -Path $destDir | Out-Null
    $extensions = if ($ApkOnly) { @('apk') } else { @('apk', 'aab') }
    foreach ($extension in $extensions) {
        $name = "$label-$versionForFile.$extension"
        $source = Join-Path $sourceDir $name
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Worker $flavor succeeded but its artifact is missing: $source"
        }
        $dest = Join-Path $destDir $name
        $temp = "$dest.$PID.tmp"
        Copy-Item -LiteralPath $source -Destination $temp -Force
        $sourceHash = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
        $tempHash = (Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash
        if ($sourceHash -ne $tempHash) {
            Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
            throw "Copy verification failed for $source"
        }
        Move-Item -LiteralPath $temp -Destination $dest -Force
        $published += [pscustomobject]@{
            brand = $flavor
            file = $name
            bytes = (Get-Item -LiteralPath $dest).Length
            sha256 = $sourceHash.ToLowerInvariant()
        }
    }
}
$total.Stop()

$report = [ordered]@{
    mode = 'parallel'
    startedAt = $startedAt
    finishedAt = [DateTime]::Now.ToString('o')
    gradleHeapMbPerWorker = $GradleHeapMb
    apkOnly = [bool]$ApkOnly
    skippedUpload = [bool]$SkipUpload
    prepareSeconds = [math]::Round($prep.Elapsed.TotalSeconds, 3)
    buildSeconds = [math]::Round($build.Elapsed.TotalSeconds, 3)
    totalSeconds = [math]::Round($total.Elapsed.TotalSeconds, 3)
    workerSeconds = [ordered]@{
        darky = $(if (Test-Path -LiteralPath (Join-Path $logRoot 'darky.timing.json')) { (Get-Content -LiteralPath (Join-Path $logRoot 'darky.timing.json') -Raw | ConvertFrom-Json).seconds } else { $null })
        virage = $(if (Test-Path -LiteralPath (Join-Path $logRoot 'virage.timing.json')) { (Get-Content -LiteralPath (Join-Path $logRoot 'virage.timing.json') -Raw | ConvertFrom-Json).seconds } else { $null })
    }
    published = $published
    failed = $failed
}
$report | ConvertTo-Json -Depth 6 | Tee-Object -FilePath (Join-Path $logRoot 'parallel.timing.json')

if ($failed.Count -gt 0) {
    throw "Parallel build failed for: $($failed -join ', '). See logs in $logRoot"
}

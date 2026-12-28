param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('darky', 'дарки', 'virage', 'вираж', 'halo', 'хало')]
    [string]$Brand,

    # Optional checkout root. Used by build-both-parallel.ps1 to build a
    # particular isolated worktree while reusing this script unchanged.
    [string]$Root,

    # Fast local-install mode: build only the APK and do not upload it.
    # The default (both switches off) remains the full release build.
    [switch]$ApkOnly,
    [switch]$SkipUpload
)

$ErrorActionPreference = 'Stop'
$root = if ([string]::IsNullOrWhiteSpace($Root)) {
    Split-Path -Parent $PSScriptRoot
} else {
    [IO.Path]::GetFullPath($Root)
}
$app = Join-Path $root 'app'

$flavor = if ($Brand.ToLowerInvariant() -in @('virage', 'вираж', 'halo', 'хало')) {
    'virage'
} else {
    'darky'
}

$label = if ($flavor -eq 'virage') { 'Virage' } else { 'Darky' }
$versionLine = Select-String -Path (Join-Path $app 'pubspec.yaml') -Pattern '^version:\s*(.+)$' |
    Select-Object -First 1
if (-not $versionLine) { throw 'version not found in app/pubspec.yaml' }
$version = $versionLine.Matches[0].Groups[1].Value.Trim()
$versionForFile = $version -replace '\+', '-'

Push-Location $app
try {
    # flutter.bat writes progress and warnings to stderr. With redirected output
    # Windows PowerShell turns those lines into errors; only the exit code is
    # authoritative here. A warning such as Flutter's startup lock wait is not
    # a build failure.
    $artifacts = if ($ApkOnly) { @('apk') } else { @('apk', 'appbundle') }
    foreach ($artifact in $artifacts) {
        $previousPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & flutter build $artifact --release --flavor $flavor --dart-define="BRAND=$flavor"
            $flutterExitCode = $LASTEXITCODE
        }
        finally {
            $ErrorActionPreference = $previousPreference
        }
        if ($flutterExitCode -ne 0) {
            throw "flutter build $artifact failed with exit code $flutterExitCode"
        }
    }
} finally {
    Pop-Location
}

$outDir = Join-Path $root "dist\$flavor"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$apkCandidates = @(
    (Join-Path $app "build\app\outputs\flutter-apk\app-$flavor-release.apk"),
    (Join-Path $app "build\app\outputs\apk\release\app-$flavor-release.apk")
)
$apk = $apkCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $apk) { throw "Release APK for flavor '$flavor' not found" }

$apkOut = Join-Path $outDir "$label-$versionForFile.apk"
Copy-Item $apk $apkOut -Force
$aabOut = $null
if (-not $ApkOnly) {
    $aabCandidates = @(
        (Join-Path $app "build\app\outputs\bundle\${flavor}Release\app-$flavor-release.aab"),
        (Join-Path $app "build\app\outputs\bundle\release\app-release.aab")
    )
    $aab = $aabCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($aab) {
        $aabOut = Join-Path $outDir "$label-$versionForFile.aab"
        Copy-Item $aab $aabOut -Force
    }
}

Write-Host "Brand: $flavor"
Write-Host "APK:   $apkOut"
if ($aabOut) { Write-Host "AAB:   $aabOut" }

$uploadScript = Join-Path $PSScriptRoot 'upload-yandex-disk.ps1'
if (-not $SkipUpload -and (Test-Path -LiteralPath $uploadScript)) {
    & $uploadScript -Brand $flavor -ApkPath $apkOut
    if ($LASTEXITCODE -ne 0) {
        throw "Yandex Disk upload failed with exit code $LASTEXITCODE"
    }
}

param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('darky', 'дарки', 'virage', 'вираж', 'halo', 'хало')]
    [string]$Brand
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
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
    & flutter build apk --release --flavor $flavor --dart-define="BRAND=$flavor"
    if ($LASTEXITCODE -ne 0) { throw "flutter build apk failed with exit code $LASTEXITCODE" }

    & flutter build appbundle --release --flavor $flavor --dart-define="BRAND=$flavor"
    if ($LASTEXITCODE -ne 0) { throw "flutter build appbundle failed with exit code $LASTEXITCODE" }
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

$aabCandidates = @(
    (Join-Path $app "build\app\outputs\bundle\${flavor}Release\app-$flavor-release.aab"),
    (Join-Path $app "build\app\outputs\bundle\release\app-release.aab")
)
$aab = $aabCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1

$apkOut = Join-Path $outDir "$label-$versionForFile.apk"
Copy-Item $apk $apkOut -Force
$aabOut = $null
if ($aab) {
    $aabOut = Join-Path $outDir "$label-$versionForFile.aab"
    Copy-Item $aab $aabOut -Force
}

Write-Host "Brand: $flavor"
Write-Host "APK:   $apkOut"
if ($aabOut) { Write-Host "AAB:   $aabOut" }

$uploadScript = Join-Path $PSScriptRoot 'upload-yandex-disk.ps1'
if (Test-Path -LiteralPath $uploadScript) {
    & $uploadScript -Brand $flavor -ApkPath $apkOut
    if ($LASTEXITCODE -ne 0) {
        throw "Yandex Disk upload failed with exit code $LASTEXITCODE"
    }
}

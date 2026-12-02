param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('darky', 'virage')]
    [string]$Brand,

    [Parameter(Mandatory = $true)]
    [string]$ApkPath
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

if (-not (Test-Path -LiteralPath $ApkPath)) {
    throw "APK not found: $ApkPath"
}
$apk = (Resolve-Path -LiteralPath $ApkPath).Path
$name = Split-Path -Leaf $apk
if ($name -notmatch '(?i)\.apk$') {
    throw "Only APK files are uploaded: $name"
}

$token = $env:YANDEX_DISK_TOKEN
if ([string]::IsNullOrWhiteSpace($token)) {
    $tokenFile = Join-Path $env:USERPROFILE '.darky\yandex-disk-token'
    if (Test-Path -LiteralPath $tokenFile) {
        $token = (Get-Content -LiteralPath $tokenFile -Raw).Trim()
    }
}
if ([string]::IsNullOrWhiteSpace($token)) {
    Write-Warning 'YANDEX_DISK_TOKEN is not set; upload skipped.'
    return
}

$folder = switch ($Brand) {
    'darky' { 'disk:/darky app' }
    'virage' { 'disk:/virage app' }
}
$headers = @{ Authorization = "OAuth $token" }
$api = 'https://cloud-api.yandex.net/v1/disk'

function Get-Resource([string]$path) {
    $url = "$api/resources?path=" + [uri]::EscapeDataString($path) +
        '&limit=100'
    return Invoke-RestMethod -Uri $url -Headers $headers -Method Get `
        -TimeoutSec 60
}

$folderMeta = Get-Resource $folder
$targetPath = "$folder/$name"

# Delete previous APK builds in this brand folder, but keep unrelated files.
foreach ($item in @($folderMeta._embedded.items)) {
    if ($item.type -eq 'file' -and $item.name -match '(?i)\.apk$') {
        $oldPath = "$folder/$($item.name)"
        $url = "$api/resources?path=" + [uri]::EscapeDataString($oldPath) +
            '&permanently=true'
        Invoke-WebRequest -Uri $url -Headers $headers -Method Delete `
            -UseBasicParsing -TimeoutSec 60 | Out-Null
        Write-Host "Deleted old artifact: $oldPath"
    }
}

# Request the upload URL before transferring the large APK.
$uploadUrl = "$api/resources/upload?path=" +
    [uri]::EscapeDataString($targetPath) + '&overwrite=true'
$link = Invoke-RestMethod -Uri $uploadUrl -Headers $headers -Method Get `
    -TimeoutSec 60

& curl.exe --silent --show-error --fail --retry 3 --retry-delay 2 `
    -X PUT --upload-file $apk $link.href
if ($LASTEXITCODE -ne 0) {
    throw "Yandex Disk upload failed with curl exit code $LASTEXITCODE"
}

$remote = Get-Resource $targetPath
$localMd5 = (Get-FileHash -LiteralPath $apk -Algorithm MD5).Hash.ToLower()
if ($remote.md5 -ne $localMd5) {
    throw "Yandex Disk MD5 mismatch: local=$localMd5 remote=$($remote.md5)"
}

Write-Host "Uploaded: $($folderMeta.public_url)"
Write-Host "Artifact: $name ($($remote.size) bytes, md5=$($remote.md5))"

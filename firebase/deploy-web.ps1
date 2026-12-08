$ErrorActionPreference = 'Stop'

$FirebaseDir = $PSScriptRoot
$RepoRoot = Split-Path -Parent $FirebaseDir
$MobileDir = Join-Path $RepoRoot 'mobile'
$SourceDir = Join-Path $MobileDir (Join-Path 'build' 'web')
$TargetDir = Join-Path $FirebaseDir 'web-build'

Write-Host '[1/3] Dang build ban Web (flutter build web --release)...'
Push-Location $MobileDir
try {
    & flutter build web --release
    if ($LASTEXITCODE -ne 0) {
        throw "flutter build web --release that bai voi ma loi $LASTEXITCODE."
    }
}
finally {
    Pop-Location
}

$IndexFile = Join-Path $SourceDir 'index.html'
if (-not (Test-Path -LiteralPath $IndexFile -PathType Leaf)) {
    throw "Khong tim thay tep index.html tai $IndexFile."
}

Write-Host '[2/3] Dang sao chep ban build sang firebase\web-build...'
if (Test-Path -LiteralPath $TargetDir) {
    Remove-Item -LiteralPath $TargetDir -Recurse -Force
}
New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
Get-ChildItem -LiteralPath $SourceDir -Force | Copy-Item -Destination $TargetDir -Recurse -Force

Write-Host '[3/3] Dang deploy Firebase Hosting len du an gia-ky...'
Push-Location $FirebaseDir
try {
    & npx firebase deploy --only hosting:gia-ky --project gia-ky
    if ($LASTEXITCODE -ne 0) {
        throw "npx firebase deploy that bai voi ma loi $LASTEXITCODE."
    }
}
finally {
    Pop-Location
}

Write-Host 'Hoan tat deploy ban Web len Firebase Hosting (du an gia-ky).'

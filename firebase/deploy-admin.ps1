# Build va deploy trang quan tri he thong len https://gia-ky-admin.web.app
$ErrorActionPreference = 'Stop'

$FirebaseDir = $PSScriptRoot
$MobileDir = Join-Path (Split-Path -Parent $FirebaseDir) 'mobile'
$SourceDir = Join-Path $MobileDir (Join-Path 'build' 'web_admin')
$TargetDir = Join-Path $FirebaseDir 'admin-build'

Write-Host '[1/3] Dang build trang quan tri (lib/main_admin.dart)...'
Push-Location $MobileDir
try {
    & flutter build web --release -t lib/main_admin.dart -o build/web_admin
    if ($LASTEXITCODE -ne 0) { throw "flutter build web that bai voi ma loi $LASTEXITCODE." }
}
finally { Pop-Location }

$IndexFile = Join-Path $SourceDir 'index.html'
if (-not (Test-Path -LiteralPath $IndexFile -PathType Leaf)) { throw "Khong tim thay $IndexFile." }
$html = [System.IO.File]::ReadAllText($IndexFile)
$html = [regex]::Replace($html, '<title>[^<]*</title>', '<title>Gia Ký - Quản trị hệ thống</title>')
[System.IO.File]::WriteAllText($IndexFile, $html, (New-Object System.Text.UTF8Encoding $false))
foreach ($f in 'chinh-sach.html', 'xoa-tai-khoan.html') {
    Remove-Item -LiteralPath (Join-Path $SourceDir $f) -ErrorAction SilentlyContinue
}

Write-Host '[2/3] Dang sao chep sang firebase\admin-build...'
if (Test-Path -LiteralPath $TargetDir) { Remove-Item -LiteralPath $TargetDir -Recurse -Force }
New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
Get-ChildItem -LiteralPath $SourceDir -Force | Copy-Item -Destination $TargetDir -Recurse -Force

Write-Host '[3/3] Dang deploy site gia-ky-admin...'
Push-Location $FirebaseDir
try {
    & npx firebase deploy --only hosting:gia-ky-admin --project gia-ky
    if ($LASTEXITCODE -ne 0) { throw "npx firebase deploy that bai voi ma loi $LASTEXITCODE." }
}
finally { Pop-Location }

Write-Host 'Xong: https://gia-ky-admin.web.app'

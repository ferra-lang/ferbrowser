# FerBrowser per-user uninstaller: removes the install folder
# and shortcuts created by install.ps1.
$dstDir = Join-Path $env:LOCALAPPDATA "FerBrowser"
if (Test-Path $dstDir) { Remove-Item -Recurse -Force $dstDir }
foreach ($p in @((Join-Path ([Environment]::GetFolderPath("Desktop")) "FerBrowser.lnk"),
                 (Join-Path ([Environment]::GetFolderPath("StartMenu")) "Programs\FerBrowser.lnk"))) {
    if (Test-Path $p) { Remove-Item -Force $p }
}
Write-Host "FerBrowser removed."

# FerBrowser per-user installer (no admin rights needed).
# Copies ferbrowser.exe to %LOCALAPPDATA%\FerBrowser and creates
# Desktop + Start Menu shortcuts. Run from the folder containing
# ferbrowser.exe:
#   powershell -ExecutionPolicy Bypass -File install.ps1
$ErrorActionPreference = "Stop"
$src = Join-Path $PSScriptRoot "ferbrowser.exe"
if (-not (Test-Path $src)) { throw "ferbrowser.exe not found next to install.ps1" }
$dstDir = Join-Path $env:LOCALAPPDATA "FerBrowser"
New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
$dst = Join-Path $dstDir "ferbrowser.exe"
Copy-Item -Force $src $dst
# Mozilla CA bundle for HTTPS (the Windows ROOT store is filled on demand).
$ca = Join-Path $PSScriptRoot "cacert.pem"
$caDst = Join-Path $dstDir "cacert.pem"
if (Test-Path $ca) { Copy-Item -Force $ca $caDst }
else {
    try { Invoke-WebRequest -UseBasicParsing "https://curl.se/ca/cacert.pem" -OutFile $caDst }
    catch { Write-Warning "Could not download cacert.pem; HTTPS sites whose root CA is missing from the Windows store will fail." }
}
# Window icon fallback (the exe also embeds it): same file as assets/ferbrowser.ico.
$ico = Join-Path $PSScriptRoot "ferbrowser.ico"
if (Test-Path $ico) { Copy-Item -Force $ico (Join-Path $dstDir "ferbrowser.ico") }
$shell = New-Object -ComObject WScript.Shell
foreach ($dir in @([Environment]::GetFolderPath("Desktop"),
                   (Join-Path ([Environment]::GetFolderPath("StartMenu")) "Programs"))) {
    $lnk = $shell.CreateShortcut((Join-Path $dir "FerBrowser.lnk"))
    $lnk.TargetPath = $dst
    $lnk.WorkingDirectory = $dstDir
    $lnk.Description = "FerBrowser - pure-Ferra web browser"
    $lnk.Save()
}
Write-Host "Installed: $dst"
Write-Host "Shortcuts created on Desktop and in Start Menu."

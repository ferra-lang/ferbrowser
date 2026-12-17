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

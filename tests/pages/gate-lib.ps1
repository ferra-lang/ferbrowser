# gate-lib.ps1 — dot-source from the repo root: . tests\pages\gate-lib.ps1; $Exe = "$PWD\shell-windows\target"  (or "$env:TEMP\fb-base0")
# Lock (shared by every bot, build and browser run): dir ferra-lang\.ferra-build.lock, file owner = $LockOwner. mkdir fails => busy => wait 60 s.
# Get-GateLock sets $global:HAVELOCK; ALWAYS test it (a failed lock must stop the run), and Release-GateLock only removes a lock we own.
$LockDir = "C:/Users/Nitro V 15/Desktop/Source/ferra-lang/.ferra-build.lock"; $LockOwner = "qa-gate"
function Get-GateLock([int]$Tries = 40) {
  $global:HAVELOCK = $false
  for ($i = 0; $i -lt $Tries; $i++) {
    try { New-Item -ItemType Directory -Path $LockDir -ErrorAction Stop | Out-Null; Set-Content "$LockDir/owner" $LockOwner; $global:HAVELOCK = $true; Write-Host "LOCK acquired"; return }
    catch { Write-Host ("LOCK busy owner=" + (Get-Content "$LockDir/owner" -ErrorAction SilentlyContinue)); Start-Sleep 60 }
  }
  Write-Host "LOCK TIMEOUT"
}
function Release-GateLock { $o = Get-Content "$LockDir/owner" -ErrorAction SilentlyContinue
  if ($global:HAVELOCK -and $o -and $o.Trim() -eq $LockOwner) { Remove-Item -Recurse -Force $LockDir; "LOCK released" } else { "LOCK not ours (owner=$o), not removed" } }
function Stop-All { Get-Process ferbrowser, slowserver -ErrorAction SilentlyContinue | Stop-Process -Force }
function Start-Slow { Remove-Item "$env:TEMP\slow.log" -ErrorAction SilentlyContinue
  Start-Process "$PWD\tests\pages\slowserver.exe" -WorkingDirectory $PWD -WindowStyle Hidden -RedirectStandardOutput "$env:TEMP\slow.log" | Out-Null; Start-Sleep 1 }
# Run-Gate <name> <Url incl. flags> <Steps> [-Lad dir]; prints drive-bg stdout, leftover process count, slow.log GET lines. Logs: $env:TEMP\<name>\run.log, <name>.txt
function Run-Gate([string]$Name, [string]$Url, [string]$Steps, [string]$Lad = "") {
  $W = "$env:TEMP\$Name"; Remove-Item -Recurse -Force $W, "$W.txt" -ErrorAction SilentlyContinue
  "T0=$([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())"
  $a = @("-Exe", $Exe, "-Work", $W, "-Boot", 3000, "-Url", $Url, "-Steps", $Steps); if ($Lad) { $a += @("-Lad", $Lad) }
  powershell -File shell-windows\scripts\drive-bg.ps1 @a | Tee-Object "$W.txt"
  Start-Sleep 2; "left=$(@(Get-Process ferbrowser -ErrorAction SilentlyContinue).Count)"
  Get-Content "$env:TEMP\slow.log" -ErrorAction SilentlyContinue | Select-String "GET" | ForEach-Object { $_.Line }
}

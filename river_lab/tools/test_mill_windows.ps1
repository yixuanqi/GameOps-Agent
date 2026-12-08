$ErrorActionPreference = 'Stop'
$build = (Resolve-Path Riverbend).Path
$profileDir = Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'Godot/app_userdata/River Playable Lab'
if (Test-Path $profileDir) {
  Move-Item $profileDir (Join-Path $env:RUNNER_TEMP ('prior-mill-profile-' + [guid]::NewGuid()))
}
if (Test-Path $profileDir) { throw 'Fresh profile setup failed' }
$env:RIVER_WINDOW_EVIDENCE = '1'
$exe = Join-Path $build 'Riverbend.exe'
$stdout = Join-Path $env:RUNNER_TEMP 'mill-game-stdout.txt'
$stderr = Join-Path $env:RUNNER_TEMP 'mill-game-stderr.txt'
$run = Start-Process -FilePath $exe -WorkingDirectory $build -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class RiverInput {
 [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, UIntPtr w, IntPtr l);
 [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
}
'@
function Read-Log {
  $events = Join-Path $profileDir 'mill-window-events.txt'
  if (Test-Path $events) { return [string](Get-Content $events -Raw) }
  $log = Join-Path $profileDir 'logs/godot.log' 
  if (Test-Path $log) { return [string](Get-Content $log -Raw) }
  if (Test-Path $stdout) { return [string](Get-Content $stdout -Raw) }
  return ''

}
function Wait-Log([string]$pattern,[int]$count) {
  for ($i=0;$i -lt 720;$i++) {
    if ($run.HasExited) { throw 'Window exited' }
    if ([regex]::Matches((Read-Log),$pattern).Count -ge $count) { return }
    Start-Sleep -Milliseconds 250
  }
  throw "Missing window evidence $pattern x$count"
}
function Press([byte]$vk,[byte]$scan,[int]$ms) {
  [RiverInput]::PostMessage($run.MainWindowHandle,0x100,[UIntPtr]$vk,[IntPtr](1 + ([int]$scan -shl 16))) | Out-Null
  Start-Sleep -Milliseconds $ms
  [RiverInput]::PostMessage($run.MainWindowHandle,0x101,[UIntPtr]$vk,[IntPtr](-1073741823 + ([int]$scan -shl 16))) | Out-Null
}
try {
  $spawn='MILL_WALK_READY manual=true spawn=\(-9\.1, [0-9.]+, 5\.3\)'
  Wait-Log $spawn 1
  $run.Refresh()
  if ($run.MainWindowHandle -eq 0) { throw 'No native game window' }
  [RiverInput]::SetForegroundWindow($run.MainWindowHandle) | Out-Null
  Press 87 17 1600
  Wait-Log 'MILL_MANUAL_DEPART' 1
  Press 82 19 120
  Wait-Log $spawn 2
  Press 68 32 1600
  Wait-Log 'MILL_MANUAL_DEPART' 2
  Write-Output 'WINDOWS_FRESH_LAUNCH_MOVE_RESET_MOVE PASS'
} finally {
  (Read-Log) | Set-Content mill-windows-input.log
  Get-Content $stdout -ErrorAction SilentlyContinue | Add-Content mill-windows-input.log
  Get-Content $stderr -ErrorAction SilentlyContinue | Add-Content mill-windows-input.log
  Get-Content mill-windows-input.log | Select-Object -Last 35
  if (!$run.HasExited) { Stop-Process -Id $run.Id }
}

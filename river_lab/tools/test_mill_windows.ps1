$ErrorActionPreference = 'Stop'
$build = (Resolve-Path Riverbend).Path
$env:APPDATA = Join-Path $env:RUNNER_TEMP ('river-profile-' + [guid]::NewGuid())
New-Item -Type Directory $env:APPDATA | Out-Null
$exe = Join-Path $build 'Riverbend.exe'
$run = Start-Process -FilePath $exe -WorkingDirectory $build -PassThru
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class RiverInput {
 [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
}
'@
function Read-Log {
  $file = Get-ChildItem $env:APPDATA -Recurse -Filter godot.log | Select-Object -First 1
  if ($file) { return (Get-Content $file.FullName -Raw) }
  return ''
}
function Wait-Log([string]$pattern,[int]$count) {
  for ($i=0;$i -lt 240;$i++) {
    if ($run.HasExited) { throw 'Window exited' }
    if ([regex]::Matches((Read-Log),$pattern).Count -ge $count) { return }
    Start-Sleep -Milliseconds 250
  }
  throw "Missing window evidence $pattern x$count"
}
function Press([byte]$vk,[byte]$scan,[int]$ms) {
  [RiverInput]::keybd_event($vk,$scan,0,[UIntPtr]::Zero)
  Start-Sleep -Milliseconds $ms
  [RiverInput]::keybd_event($vk,$scan,2,[UIntPtr]::Zero)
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
  if (!$run.HasExited) { Stop-Process -Id $run.Id }
}

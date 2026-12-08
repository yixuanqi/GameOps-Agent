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
 public delegate bool EachWindow(IntPtr hwnd,IntPtr data);
 [DllImport("user32.dll")] static extern bool EnumWindows(EachWindow cb,IntPtr data);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,System.Text.StringBuilder text,int max);
 public static IntPtr GameWindow(int pid) {
   IntPtr found=IntPtr.Zero;
   EnumWindows((h,d)=>{uint owner;GetWindowThreadProcessId(h,out owner);
     if(owner==pid){var c=new System.Text.StringBuilder(256);GetClassName(h,c,256);
       Console.WriteLine("Game HWND "+h+" class="+c);
       if(c.ToString()=="Engine" || c.ToString().Contains("Godot")) found=h;}
     return true;},IntPtr.Zero);
   return found;
 }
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
  [RiverInput]::PostMessage($gameWindow,0x100,[UIntPtr]$vk,[IntPtr](1 + ([int]$scan -shl 16))) | Out-Null
  Start-Sleep -Milliseconds $ms
  [RiverInput]::PostMessage($gameWindow,0x101,[UIntPtr]$vk,[IntPtr](-1073741823 + ([int]$scan -shl 16))) | Out-Null
}
try {
  $spawn='MILL_WALK_READY manual=true spawn=\(-9\.1, [0-9.]+, 5\.3\)'
  Wait-Log $spawn 1
  Wait-Log 'MILL_WINDOW_SETTLED' 1
  $run.Refresh()
  $gameWindow = [RiverInput]::GameWindow($run.Id)
  if ($gameWindow -eq [IntPtr]::Zero) { $gameWindow = $run.MainWindowHandle }
  if ($gameWindow -eq [IntPtr]::Zero) { throw 'No native game window' }
  [RiverInput]::SetForegroundWindow($gameWindow) | Out-Null
  Press 82 19 500
  Wait-Log $spawn 2
  Wait-Log 'MILL_WINDOW_SETTLED' 2
  [RiverInput]::keybd_event(87,17,0,[UIntPtr]::Zero)
  try {
    [RiverInput]::PostMessage($gameWindow,0x100,[UIntPtr]87,[IntPtr]0x110001) | Out-Null
    Wait-Log 'MILL_MANUAL_DEPART' 1
  } finally {
    [RiverInput]::keybd_event(87,17,2,[UIntPtr]::Zero)
    [RiverInput]::PostMessage($gameWindow,0x101,[UIntPtr]87,[IntPtr](-1072627711)) | Out-Null
  }
  # Native Windows mouse messages target the same HWND as the keyboard.
  $point = (220 -shl 16) + 310
  [RiverInput]::PostMessage($gameWindow,0x200,[UIntPtr]0,[IntPtr]$point) | Out-Null
  Start-Sleep -Milliseconds 200
  [RiverInput]::PostMessage($gameWindow,0x201,[UIntPtr]1,[IntPtr]$point) | Out-Null
  try {
    for ($i=1; $i -le 8; $i++) {
      [RiverInput]::PostMessage($gameWindow,0x200,[UIntPtr]1,[IntPtr]($point + $i*18)) | Out-Null
      Start-Sleep -Milliseconds 160
    }
    Wait-Log 'PEAR_NATIVE_MOUSE_ORBIT' 1
  } finally {
    [RiverInput]::PostMessage($gameWindow,0x202,[UIntPtr]0,[IntPtr]($point+144)) | Out-Null
  }
  Press 82 19 500
  Wait-Log $spawn 3
  Write-Output 'WINDOWS_FRESH_LAUNCH_RESET_MOVE_RESET PASS'
  Write-Output 'WINDOWS_NATIVE_MOUSE_ORBIT PASS'
} finally {
  (Read-Log) | Set-Content mill-windows-input.log
  Get-Content $stdout -ErrorAction SilentlyContinue | Add-Content mill-windows-input.log
  Get-Content $stderr -ErrorAction SilentlyContinue | Add-Content mill-windows-input.log
  Get-Content mill-windows-input.log | Select-Object -Last 35
  if (!$run.HasExited) { Stop-Process -Id $run.Id }
}

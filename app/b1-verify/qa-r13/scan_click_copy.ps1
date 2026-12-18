# 点击指纹扫描：y 52..76 步进4，x 60..110 步进4，点击后检查剪贴板==种子文本即命中"复制"
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class C4 {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L,T,Rr,B; }
  [StructLayout(LayoutKind.Sequential)] public struct P { public int X,Y; }
}
"@
function ClickNow($sx, $sy, $btn) {
  [void][C4]::SetCursorPos($sx, $sy)
  Start-Sleep -Milliseconds 90
  if ($btn -eq 'down') {
    [C4]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero)
  } else {
    [C4]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 40
    [C4]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
  }
  Start-Sleep -Milliseconds 200
}
$p = Get-Process -Name todaycn -ErrorAction Stop | Where-Object { $_.Path -eq 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe' } | Select-Object -First 1
$h = $p.MainWindowHandle
if ([C4]::IsIconic($h)) { [void][C4]::ShowWindow($h, 9); Start-Sleep -Milliseconds 800 }
[void][C4]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 500
$cr = New-Object C4+R; [void][C4]::GetClientRect($h, [ref]$cr)
$pt = New-Object C4+P; [void][C4]::ClientToScreen($h, [ref]$pt)
Write-Output "ORIGIN=$($pt.X),$($pt.Y) CLIENT=$($cr.Rr)x$($cr.B)"

# 先验证：整窗范围内点击管理 —— 只扫 x 60..110 × y 52..76
$found = @()
for ($cy = 52; $cy -le 76; $cy += 4) {
  for ($cx = 60; $cx -le 110; $cx += 4) {
    [void]([System.Windows.Forms.Clipboard]::Clear())
    ClickNow ($pt.X + $cx) ($pt.Y + $cy) 'up'
    $cb = [System.Windows.Forms.Clipboard]::GetText()
    if ($cb -eq 'QA_SEED_COPY_TARGET_42') {
      $found += "($cx,$cy)"
      Write-Output "HIT_COPY x=$cx y=$cy"
    }
  }
}
Write-Output ("HITS=[" + ($found -join ' ') + "]")
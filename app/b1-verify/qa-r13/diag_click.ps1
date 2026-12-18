# 诊断：DPI 缩放、窗口信息、客户区原点；点击候选 y=97 后对比像素变化
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Diag {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern int GetDpiForWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L,T,Rr,B; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X,Y; }
}
"@
$p = Get-Process -Name todaycn -ErrorAction Stop | Where-Object { $_.Path -eq 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe' } | Select-Object -First 1
$h = $p.MainWindowHandle
$dpi = [Diag]::GetDpiForWindow($h)
$cr = New-Object Diag+R
[void][Diag]::GetClientRect($h, [ref]$cr)
$pt = New-Object Diag+POINT
[void][Diag]::ClientToScreen($h, [ref]$pt)
Write-Output "DPI=$dpi CLIENT_RECT=$($cr.L),$($cr.T),$($cr.Rr),$($cr.B) CLIENT_SCREEN=$($pt.X),$($pt.Y)"
# 判据：客户区屏幕原点用于精确换算

# 点击 y 候选 92..102，x=87，每次点击后截图对比按钮所在行是否出现 hover 高亮
[void][Diag]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 400
function Grab($path) {
  $r = New-Object Diag+R
  [void][Diag]::GetClientRect($h, [ref]$r)
  $w = $r.Rr - $r.L; $t = $r.B - $r.T
  $bmp = New-Object System.Drawing.Bitmap $w, $t
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($pt.X, $pt.Y, 0, 0, $bmp.Size)
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose()
}
$row = 22  # 截图 → 客户区偏移后按钮行 y（客户区 y = 97 - (客户区内起始)敬请先粗略 80..105 全扫）
foreach ($cy in @(80, 85, 90, 95, 100, 105)) {
  [void][Diag]::SetCursorPos($pt.X + 87, $pt.Y + $cy)
  Start-Sleep -Milliseconds 80
  [Diag]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 40
  [Diag]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 200
  Grab("$env:TEMP\qa-diag-click-$cy.png")
}
Write-Output "DIAG_DONE"
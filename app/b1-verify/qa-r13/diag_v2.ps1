# 综合诊断v2：窗口状态 + 真实客户区原点 + 全窗截图
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class D2 {
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L,T,Rr,B; }
  [StructLayout(LayoutKind.Sequential)] public struct P { public int X,Y; }
}
"@
$p = Get-Process -Name todaycn -ErrorAction Stop | Where-Object { $_.Path -eq 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe' } | Select-Object -First 1
$h = $p.MainWindowHandle
Write-Output "PID=$($p.Id) HWND=$h IsWindow=$([D2]::IsWindow($h)) Visible=$([D2]::IsWindowVisible($h)) Iconic=$([D2]::IsIconic($h))"

# 若最小化则恢复
if ([D2]::IsIconic($h)) { [void][D2]::ShowWindow($h, 9); Start-Sleep -Milliseconds 600 }
[void][D2]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 500

$wr = New-Object D2+R
[void][D2]::GetWindowRect($h, [ref]$wr)
$cr = New-Object D2+R
[void][D2]::GetClientRect($h, [ref]$cr)
$pt = New-Object D2+P
[void][D2]::ClientToScreen($h, [ref]$pt)
Write-Output "WIN_RECT=$($wr.L),$($wr.T),$($wr.Rr),$($wr.B) | CLIENT_RECT=$($cr.L),$($cr.T),$($cr.Rr),$($cr.B) | CLIENT_SCREEN_ORIGIN=$($pt.X),$($pt.Y)"

# 全客户端截图（客户区原点起步）
$w = $cr.Rr - $cr.L; $t = $cr.B - $cr.T
$bmp = New-Object System.Drawing.Bitmap -ArgumentList ([int]$w), ([int]$t)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($pt.X, $pt.Y, 0, 0, $bmp.Size)
$bmp.Save('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_client_area.png', [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
Write-Output "SHOT_W=$w H=$t"
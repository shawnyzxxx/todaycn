# R13 B-1 验收·重新启动隔离实例 + 固定窗口位置 + 前台化 + 截图
$ErrorActionPreference = 'Stop'
$iso = Join-Path $env:TEMP 'todaycn-qa-b1-r13'
$exe = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe'
$env:LOCALAPPDATA = $iso
$env:TODAY_LAUNCH = 'aaaaaaaa-1111-2222-3333-444444444444'
$p = Start-Process -FilePath $exe -PassThru
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class WPos {
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L,T,Rr,B; }
  [StructLayout(LayoutKind.Sequential)] public struct P { public int X,Y; }
}
"@
$h = [IntPtr]::Zero
$stable = $false
for ($i = 0; $i -lt 60; $i++) {
  Start-Sleep -Milliseconds 500
  $p.Refresh()
  if ($p.MainWindowHandle -ne 0) { $h = $p.MainWindowHandle }
  if ($h -ne [IntPtr]::Zero) {
    $r = New-Object WPos+R; [void][WPos]::GetWindowRect($h, [ref]$r)
    if ($r.R - $r.L -ge 900 -and $r.B - $r.T -ge 600) { $stable = $true; break }
  }
}
if (-not $stable) { throw "窗口 rect 未稳定: h=$h" }
# 固定到 (60,60)，尺寸 1195x799 + 边框 → 窗口 rect 约 (60,60,1269,896)
[void][WPos]::ShowWindow($h, 9)
Start-Sleep -Milliseconds 500
[void][WPos]::SetWindowPos($h, [IntPtr]::Zero, 60, 60, 0, 0, 0x0005)  # SWP_NOSIZE|SWP_NOZORDER
Start-Sleep -Milliseconds 600
[void][WPos]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 600
$wr = New-Object WPos+R; [void][WPos]::GetWindowRect($h, [ref]$wr)
$cr = New-Object WPos+R; [void][WPos]::GetClientRect($h, [ref]$cr)
$pt = New-Object WPos+P; [void][WPos]::ClientToScreen($h, [ref]$pt)
Write-Output "PID=$($p.Id) HWND=$h WIN=$($wr.L),$($wr.T),$($wr.Rr),$($wr.B) CLIENT=$($cr.Rr)x$($cr.B) ORIGIN=$($pt.X),$($pt.Y)"
# 截图
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap -ArgumentList ([int]$cr.Rr), ([int]$cr.B)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($pt.X, $pt.Y, 0, 0, $bmp.Size)
$bmp.Save('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_client_area.png', [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
Write-Output SHOT_OK
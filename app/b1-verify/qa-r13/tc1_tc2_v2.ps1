# R13 B-1 验收·TC1 复制 + TC2 赞踩（修正版：动态客户区原点 + 确保前台/非最小化）
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Clicker2 {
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
function Click-Client($cx, $cy) {
  $sx = $script:Ox + $cx; $sy = $script:Oy + $cy
  [void][Clicker2]::SetCursorPos($sx, $sy)
  Start-Sleep -Milliseconds 120
  [Clicker2]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 60
  [Clicker2]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 350
}
$iso = Join-Path $env:TEMP 'todaycn-qa-b1-r13'
$sidecar = Join-Path $iso 'Today\launch-aaaaaaaa-1111-2222-3333-444444444444.json'

$p = Get-Process -Name todaycn -ErrorAction Stop | Where-Object { $_.Path -eq 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe' } | Select-Object -First 1
$h = $p.MainWindowHandle
if ([Clicker2]::IsIconic($h)) { [void][Clicker2]::ShowWindow($h, 9); Start-Sleep -Milliseconds 800 }
[void][Clicker2]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 600
$cr = New-Object Clicker2+R; [void][Clicker2]::GetClientRect($h, [ref]$cr)
$pt = New-Object Clicker2+P; [void][Clicker2]::ClientToScreen($h, [ref]$pt)
$script:Ox = $pt.X; $script:Oy = $pt.Y
Write-Output "ORIGIN=$($pt.X),$($pt.Y) CLIENT=$($cr.Rr)x$($cr.B)"

# ---- TC1 复制：按钮中心约 (87, 97) ----
[System.Windows.Forms.Clipboard]::Clear()
Click-Client 87 97
$cb = [System.Windows.Forms.Clipboard]::GetText()
Write-Output "TC1_COPY clipboard=[$cb]"

# ---- TC2 赞/踩 ----
Click-Client 151 97
$j = Get-Content $sidecar -Raw | ConvertFrom-Json
Write-Output "TC2_LIKE like=$($j.messages[0].like)"
Click-Client 151 97
$j = Get-Content $sidecar -Raw | ConvertFrom-Json
Write-Output "TC2_LIKE_TOGGLE like=$($j.messages[0].like)"
Click-Client 177 97
$j = Get-Content $sidecar -Raw | ConvertFrom-Json
Write-Output "TC2_DISLIKE like=$($j.messages[0].like)"
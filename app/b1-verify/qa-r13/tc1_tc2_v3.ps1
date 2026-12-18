# R13 B-1 验收·TC1 复制 + TC2 赞踩（坐标修正版：客户区 y=65）
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class C3 {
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
  [void][C3]::SetCursorPos($sx, $sy)
  Start-Sleep -Milliseconds 120
  [C3]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 60
  [C3]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 350
}
$iso = Join-Path $env:TEMP 'todaycn-qa-b1-r13'
$sidecar = Join-Path $iso 'Today\launch-aaaaaaaa-1111-2222-3333-444444444444.json'
$p = Get-Process -Name todaycn -ErrorAction Stop | Where-Object { $_.Path -eq 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe' } | Select-Object -First 1
$h = $p.MainWindowHandle
if ([C3]::IsIconic($h)) { [void][C3]::ShowWindow($h, 9); Start-Sleep -Milliseconds 800 }
[void][C3]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 600
$cr = New-Object C3+R; [void][C3]::GetClientRect($h, [ref]$cr)
$pt = New-Object C3+P; [void][C3]::ClientToScreen($h, [ref]$pt)
$script:Ox = $pt.X; $script:Oy = $pt.Y
Write-Output "ORIGIN=$($pt.X),$($pt.Y)"

# ---- TC1 复制（客户区 x=79, y=65）----
[void]([System.Windows.Forms.Clipboard]::Clear())
Click-Client 79 65
$cb = [System.Windows.Forms.Clipboard]::GetText()
Write-Output "TC1_COPY=[$cb]"

# ---- TC2 赞（x=143）踩（x=169）三态 ----
Click-Client 143 65
$j = Get-Content $sidecar -Raw | ConvertFrom-Json
Write-Output "TC2_LIKE1=$($j.messages[0].like)"
Click-Client 143 65
$j = Get-Content $sidecar -Raw | ConvertFrom-Json
Write-Output "TC2_LIKE_TOGGLE0=$($j.messages[0].like)"
Click-Client 169 65
$j = Get-Content $sidecar -Raw | ConvertFrom-Json
Write-Output "TC2_DISLIKE2=$($j.messages[0].like)"
# 复位（再点踩 → 0）
Click-Client 169 65
$j = Get-Content $sidecar -Raw | ConvertFrom-Json
Write-Output "TC2_DISLIKE_RESET0=$($j.messages[0].like)"
# R13 B-1 验收·TC1 气泡复制 + TC2 赞踩（先验证坐标假设，可修正）
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Clicker {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
}
"@
function Click($sx, $sy) {
  [void][Clicker]::SetCursorPos($sx, $sy)
  Start-Sleep -Milliseconds 120
  [Clicker]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 60
  [Clicker]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 350
}
$iso = Join-Path $env:TEMP 'todaycn-qa-b1-r13'
$sidecar = Join-Path $iso 'Today\launch-aaaaaaaa-1111-2222-3333-444444444444.json'
$winL = 78; $winT = 78   # 窗口客户区屏幕原点（GetWindowRect L,T）
# y=97（操作行中心）调整：气泡在窗口内客户区 y≈97，客户区起点即窗口 rect(L,T)（截图同坐标系）
# 窗口截图是 CopyFromScreen(L,T)，所以窗口客户区 (x,y) → 屏幕 (L+x, T+y)

$p = Get-Process -Name todaycn -ErrorAction Stop | Where-Object { $_.Path -eq 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe' } | Select-Object -First 1
[void][Clicker]::SetForegroundWindow($p.MainWindowHandle)
Start-Sleep -Milliseconds 500

# ---- TC1 复制：候选 x=87 ----
[System.Windows.Forms.Clipboard]::Clear()
Click ($winL + 87) ($winT + 97)
$cb = [System.Windows.Forms.Clipboard]::GetText()
Write-Output "TC1_COPY clipboard=[$cb]"

# ---- TC2 赞：候选 x=151 ----
Click ($winL + 151) ($winT + 97)
$j = Get-Content $sidecar -Raw | ConvertFrom-Json
Write-Output "TC2_LIKE like=$($j.messages[0].like)"
# 再点赞（toggle 取消 → 0）
Click ($winL + 151) ($winT + 97)
$j = Get-Content $sidecar -Raw | ConvertFrom-Json
Write-Output "TC2_LIKE_TOGGLE like=$($j.messages[0].like)"
# 点踩：x=177
Click ($winL + 177) ($winT + 97)
$j = Get-Content $sidecar -Raw | ConvertFrom-Json
Write-Output "TC2_DISLIKE like=$($j.messages[0].like)"
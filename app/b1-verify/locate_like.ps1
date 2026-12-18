Add-Type @"
using System;
using System.Runtime.InteropServices;
public class MG {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
}
"@
Add-Type -AssemblyName System.Windows.Forms
$p = Get-Process todaycn | Select-Object -First 1
[void][MG]::SetForegroundWindow([IntPtr]$p.MainWindowHandle)
Start-Sleep -Milliseconds 600
# 赞按钮 x=126（客户区），屏幕 x=60+126=186；纵向从 185 到 205 逐 2px 点击
$hits = @()
for ($sy = 185; $sy -le 205; $sy += 2) {
    [System.Windows.Forms.Clipboard]::Clear()
    [MG]::SetCursorPos(186, $sy)
    Start-Sleep -Milliseconds 250
    [MG]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 80
    [MG]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 400
    $f = Get-ChildItem "$env:TEMP\todaycn-b1-iso\Today\launch-*.json" | Select-Object -First 1
    $j = Get-Content $f.FullName -Raw | ConvertFrom-Json
    $l = $j.messages[0].like
    Write-Output ("sy=$sy like=$l")
    if ($l -eq 1) { $hits += $sy }
}
Write-Output ("LIKE_HITS=[" + ($hits -join ',') + "]")
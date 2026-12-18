# R13 B-1 隔离验收·准备脚本 2/3：启动应用 + 截图窗口（种子 2 条消息）
$ErrorActionPreference = 'Stop'
$iso = Join-Path $env:TEMP 'todaycn-qa-b1-r13'
$exe = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe'
$out = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13'
$env:LOCALAPPDATA = $iso
$env:TODAY_LAUNCH = 'aaaaaaaa-1111-2222-3333-444444444444'

# 启动（非 --screenshot：附件/粘贴副作用只在有头模式发生）
$p = Start-Process -FilePath $exe -PassThru
# 等待主窗口就绪：轮询 MainWindowHandle 非 0 且 rect 稳定
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class WinInfo {
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
}
"@
[void][WinInfo]::SetProcessDPIAware()
$h = [IntPtr]::Zero
$r = New-Object WinInfo+RECT
for ($i = 0; $i -lt 40; $i++) {
  Start-Sleep -Milliseconds 500
  $p.Refresh()
  if ($p.MainWindowHandle -ne 0) { $h = $p.MainWindowHandle }
  if ($h -ne [IntPtr]::Zero) {
    [void][WinInfo]::GetWindowRect($h, [ref]$r)
    if ($r.R - $r.L -ge 900 -and $r.B - $r.T -ge 600) { break }
  }
}
if ($h -eq [IntPtr]::Zero) { throw "主窗口未就绪" }
[void][WinInfo]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 800
[void][WinInfo]::GetWindowRect($h, [ref]$r)
Write-Output "HWND=$h RECT=$($r.L),$($r.T),$($r.R),$($r.B) W=$($r.R-$r.L) H=$($r.B-$r.T)"

# 窗口截图（含非客户区）
$w = $r.R - $r.L; $ht = $r.B - $r.T
$bmp = New-Object System.Drawing.Bitmap $w, $ht
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($r.L, $r.T, 0, 0, $bmp.Size)
$png = Join-Path $out 'qa_seed_window.png'
$bmp.Save($png, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
Write-Output "SHOT=$png"

# 同时输出进程句柄供后续脚本
$p.Id | Set-Content (Join-Path $out 'pid.txt')
Write-Output "PID=$($p.Id)"
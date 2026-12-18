# TASK-04 证据工具 v2：真实窗口下的任务栏/标题栏图标截取（R11，2026-12-11）
# 相比 v1 的改进：
#   1. LOCALAPPDATA 隔离到 %TEMP%\todaycn-task4-iso，不触碰真实 %LOCALAPPDATA%\Today
#   2. 输出到 app\task4-verify\ 目录（证据集中在 task4-verify）
#   3. 启动前先清理残留 todaycn 进程，避免单实例锁让本次启动直接退出
# 用法: pwsh -File capture_icon2.ps1
param(
    [string]$Exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class IC2W32 {
    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int L, T, R, B; }
}
"@

[IC2W32]::SetProcessDPIAware() | Out-Null

$exe = (Resolve-Path $Exe).Path
$outDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$outBar = Join-Path $outDir "taskbar_icon.png"    # 任务栏按钮区（含系统托盘，左起）
$outCap = Join-Path $outDir "caption_icon.png"    # 标题栏 260x48 x3
$outWin = Join-Path $outDir "window_region.png"   # 窗口左上 320x120 x2（含图标+标题）

# 1) 清理残留实例（单实例锁 Global\today：残留进程会让新启动直接退出）
Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600

# 2) 隔离 LOCALAPPDATA + 固定 launch id，启动真实窗口
$iso = Join-Path $env:TEMP "todaycn-task4-iso"
New-Item -ItemType Directory -Force -Path $iso | Out-Null
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = "task4-icon-check"
$p = [System.Diagnostics.Process]::Start($psi)

# 3+4) 等待主窗口**尺寸稳定**：每轮 Refresh 刷新 MainWindowHandle（启动早期会拿到
#     6x6 的过渡句柄，须随窗口重建更新），直到 GetWindowRect 宽>800 且高>600
$hwnd = [IntPtr]::Zero
$rect = New-Object IC2W32+RECT
$stable = $false
for ($i = 0; $i -lt 80 -and -not $stable; $i++) {
    Start-Sleep -Milliseconds 250
    if (-not $p.HasExited) { $p.Refresh() }
    $h = $p.MainWindowHandle
    if ($h -ne [IntPtr]::Zero) {
        [IC2W32]::GetWindowRect($h, [ref]$rect) | Out-Null
        $w = $rect.R - $rect.L; $hh = $rect.B - $rect.T
        if ($w -gt 800 -and $hh -gt 600) { $hwnd = $h; $stable = $true }
    }
}
if (-not $stable) {
    Write-Host "WINDOW_NOT_FOUND pid=$($p.Id) last_rect=$($rect.L),$($rect.T),$($rect.R),$($rect.B)"
    if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
    exit 2
}
Start-Sleep -Milliseconds 1500
[IC2W32]::SetForegroundWindow($hwnd) | Out-Null
Start-Sleep -Milliseconds 800
[IC2W32]::GetWindowRect($hwnd, [ref]$rect) | Out-Null
Write-Host "HWND=$($hwnd) RECT=$($rect.L),$($rect.T),$($rect.R),$($rect.B)"

function Save-RectToFile($l, $t, $r, $b, $path, $scale) {
    $w = $r - $l; $h = $b - $t
    if ($w -le 0 -or $h -le 0) { Write-Host "BAD_RECT $l,$t,$r,$b"; return }
    $bmp = New-Object System.Drawing.Bitmap($w, $h)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($l, $t, 0, 0, (New-Object System.Drawing.Size($w, $h)))
    $g.Dispose()
    $out = [System.Drawing.Bitmap]::new([int]($w * $scale), [int]($h * $scale))
    $g2 = [System.Drawing.Graphics]::FromImage($out)
    $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
    $g2.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
    $g2.DrawImage($bmp, 0, 0, $out.Width, $out.Height)
    $g2.Dispose(); $bmp.Dispose()
    $out.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $out.Dispose()
}

# 5) 标题栏区 260x48（图标在左上角）x3
Save-RectToFile $rect.L $rect.T ($rect.L + 260) ($rect.T + 48) $outCap 3
# 6) 窗口左上 320x120 x2（含标题栏+首行内容，便于确认窗口身份）
Save-RectToFile $rect.L $rect.T ($rect.L + 320) ($rect.T + 120) $outWin 2

# 7) 任务栏按钮区：底栏（Bounds.WorkingArea 差反推）全宽、高=任务栏高，x1 原样存
$sc = [System.Windows.Forms.Screen]::PrimaryScreen
$B = $sc.Bounds; $W = $sc.WorkingArea
if ($B.Bottom -gt $W.Bottom) {
    # 任务栏在底部
    Save-RectToFile $W.Left $W.Bottom $B.Right $B.Bottom $outBar 1
} elseif ($B.Right -gt $W.Right) {
    # 任务栏在右侧（竖排）
    Save-RectToFile $W.Right $W.Top $B.Right $B.Bottom $outBar 1
} else {
    Write-Host "NO_TASKBAR_REGION B=$($B) W=$($W)"
    if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
    exit 3
}

Write-Host "TASKBAR_OK -> $outBar"
Write-Host "CAPTION_OK -> $outCap"
Write-Host "WINDOW_OK  -> $outWin"
Write-Host "ISO_LOCALAPPDATA=$iso"

if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0
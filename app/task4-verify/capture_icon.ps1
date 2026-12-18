# TASK-04 证据工具：真实窗口下的任务栏/标题栏图标截取（R11）
# 用法: pwsh -File capture_icon.ps1 -Exe <path> -Label <baseline|icon>
# 输出: shots/taskbar_<Label>.png（任务栏按钮区）+ shots/caption_<Label>.png（标题栏区）
# 说明: 窗口句柄取自主进程 MainWindowHandle（FindWindowW 标题精确匹配在本机不可靠，
#       已实测返回 0 而 MainWindowHandle 有效）；任务栏区域由 Bounds-WorkingArea 差反推
param(
    [string]$Exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe",
    [string]$Label = "capture"
)
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class ICW32 {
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

[ICW32]::SetProcessDPIAware() | Out-Null

$exe = (Resolve-Path $Exe).Path
$shots = Join-Path (Split-Path $exe -Parent) "shots"
New-Item -ItemType Directory -Force -Path $shots | Out-Null
$outBar = Join-Path $shots "taskbar_$Label.png"
$outCap = Join-Path $shots "caption_$Label.png"

# 启动 exe（真实可见窗口）
$p = Start-Process -FilePath $exe -PassThru
$hwnd = [IntPtr]::Zero
$proc = $null
for ($i = 0; $i -lt 40 -and $hwnd -eq [IntPtr]::Zero; $i++) {
    Start-Sleep -Milliseconds 250
    $proc = Get-Process -Id $p.Id -ErrorAction SilentlyContinue
    if ($proc -and $proc.MainWindowHandle -ne 0) { $hwnd = $proc.MainWindowHandle }
}
if ($hwnd -eq [IntPtr]::Zero) {
    Write-Host "WINDOW_NOT_FOUND"
    if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force }
    exit 2
}
Start-Sleep -Milliseconds 800
[ICW32]::SetForegroundWindow($hwnd) | Out-Null
Start-Sleep -Milliseconds 500

$rect = New-Object ICW32+RECT
[ICW32]::GetWindowRect($hwnd, [ref]$rect) | Out-Null

function Save-Rect($r) {
    $w = [Math]::Max(1, $r.R - $r.L); $h = [Math]::Max(1, $r.B - $r.T)
    $bmp = New-Object System.Drawing.Bitmap($w, $h)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($r.L, $r.T, 0, 0, (New-Object System.Drawing.Size($w, $h)))
    $g.Dispose()
    return $bmp
}

# 1) 标题栏区：窗口左上 260x48（含图标+标题），放大 3x 便于人眼对比
$capRect = New-Object ICW32+RECT
$capRect.L = $rect.L; $capRect.T = $rect.T
$capRect.R = $rect.L + 260; $capRect.B = $rect.T + 48
$capW = 260; $capH = 48
$bmp0 = Save-Rect $capRect
$scale = 3
$outW = [int]($capW * $scale)
$outH = [int]($capH * $scale)
$bmp = [System.Drawing.Bitmap]::new($outW, $outH)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
$g.DrawImage($bmp0, 0, 0, $outW, $outH)
$g.Dispose(); $bmp0.Dispose()
$bmp.Save($outCap, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()

$sc = [System.Windows.Forms.Screen]::PrimaryScreen
$B = $sc.Bounds; $W = $sc.WorkingArea
$bar = New-Object ICW32+RECT
if ($B.Bottom -gt $W.Bottom) {
    $bar.L = $W.Left; $bar.R = $B.Right; $bar.T = $W.Bottom; $bar.B = $B.Bottom
} elseif ($B.Right -gt $W.Right) {
    $bar.L = $W.Right; $bar.R = $B.Right; $bar.T = $W.Top; $bar.B = $B.Bottom
} else {
    Write-Host "NO_TASKBAR_REGION"
    if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force }
    exit 3
}
$bm = Save-Rect $bar
$bw = [Math]::Min(900, $bm.Width)
$bm2 = $bm.Clone((New-Object System.Drawing.Rectangle(0, 0, $bw, $bm.Height)), $bm.PixelFormat)
$bm2.Save($outBar, [System.Drawing.Imaging.ImageFormat]::Png)
$bm2.Dispose(); $bm.Dispose()

Write-Host "TASKBAR_OK rect=$($bar.L),$($bar.T),$($bar.R),$($bar.B) -> $outBar"
Write-Host "CAPTION_OK -> $outCap"

if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0
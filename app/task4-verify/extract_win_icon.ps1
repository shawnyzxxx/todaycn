# TASK-04 决定性证据：从运行中窗口提取真实图标句柄并落盘 PNG（R11, 2026-12-11）
# 路径：启动 exe（LOCALAPPDATA 隔离）→ 定位主窗口 → WM_GETICON(ICON_SMALL/ICON_BIG)
#       → GetIconInfo 取 HBITMAP → System.Drawing 转 PNG。
# 意义：任务栏与标题栏显示的就是窗口图标（WM_SETICON），拿到窗口图标位图即拿到
#       用户实际看到的图素，无需依赖截图背景。
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class ICO32 {
    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")]
    public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")]
    public static extern IntPtr GetClassLongPtr(IntPtr h, int idx);
    [DllImport("user32.dll")]
    public static extern bool GetIconInfo(IntPtr icon, out ICONINFO ii);
    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)]
    public struct ICONINFO {
        public bool fIcon;
        public int xHotspot;
        public int yHotspot;
        public IntPtr hbmMask;
        public IntPtr hbmColor;
    }
}
"@
[ICO32]::SetProcessDPIAware() | Out-Null

Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600

$exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$outDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$iso = Join-Path $env:TEMP "todaycn-task4-ico"
New-Item -ItemType Directory -Force -Path $iso | Out-Null
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = "task4-icon-raw"
$p = [System.Diagnostics.Process]::Start($psi)

$hwnd = [IntPtr]::Zero
$rect = New-Object ICO32+RECT
for ($i = 0; $i -lt 80 -and $hwnd -eq [IntPtr]::Zero; $i++) {
    Start-Sleep -Milliseconds 250
    if (-not $p.HasExited) { $p.Refresh() }
    $h = $p.MainWindowHandle
    if ($h -ne [IntPtr]::Zero) {
        [ICO32]::GetWindowRect($h, [ref]$rect) | Out-Null
        if (($rect.R - $rect.L) -gt 800 -and ($rect.B - $rect.T) -gt 600) { $hwnd = $h }
    }
}
if ($hwnd -eq [IntPtr]::Zero) { Write-Host "WINDOW_NOT_FOUND"; if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }; exit 2 }

# WM_GETICON 常量
$WM_GETICON = 0x7F
$ICON_SMALL = 0      # 16x16 或任务栏小图标
$ICON_BIG   = 1      # 32x32
$ICON_SMALL2 = 2     # 资源里的小图标
$GCLP_HICONSM = (-14)
$GCLP_HICON = (-14)  # GCL_HICON = -14

function Save-IconHbitmap([IntPtr]$hbm, [string]$path) {
    if ($hbm -eq [IntPtr]::Zero) { Write-Host "  hbm=0 skip"; return $false }
    $bmp = [System.Drawing.Bitmap]::FromHbitmap($hbm)
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    Write-Host "  saved $path size=$($bmp.Width)x$($bmp.Height) bytes=$((Get-Item $path).Length)"
    $bmp.Dispose()
    return $true
}

function Dump-WindowIcon([string]$label, [string]$fn) {
    Write-Host "$label"
    # 1) SendMessage WM_GETICON ICON_SMALL2（egui/winit 一般用 16x16 作为小图标）
    $icon = [ICO32]::SendMessage($hwnd, $WM_GETICON, [IntPtr]$ICON_SMALL2, [IntPtr]::Zero)
    Write-Host "  WM_GETICON/SMALL2 => $icon"
    if ($icon -ne [IntPtr]::Zero) {
        $ii = New-Object ICO32+ICONINFO
        if ([ICO32]::GetIconInfo($icon, [ref]$ii) -and $ii.hbmColor -ne [IntPtr]::Zero) {
            Save-IconHbitmap $ii.hbmColor (Join-Path $outDir "$fn`_small2.png") | Out-Null
        }
    }
    # 2) SendMessage WM_GETICON ICON_BIG
    $icon2 = [ICO32]::SendMessage($hwnd, $WM_GETICON, [IntPtr]$ICON_BIG, [IntPtr]::Zero)
    Write-Host "  WM_GETICON/BIG    => $icon2"
    if ($icon2 -ne [IntPtr]::Zero) {
        $ii2 = New-Object ICO32+ICONINFO
        if ([ICO32]::GetIconInfo($icon2, [ref]$ii2) -and $ii2.hbmColor -ne [IntPtr]::Zero) {
            Save-IconHbitmap $ii2.hbmColor (Join-Path $outDir "$fn`_big.png") | Out-Null
        }
    }
    # 3) 类图标兜底
    $cls = [ICO32]::GetClassLongPtr($hwnd, $GCLP_HICON)
    Write-Host "  GetClassLongPtr(GCLP_HICON) => $cls"
    if ($cls -ne [IntPtr]::Zero -and $cls -ne $icon) {
        $ii3 = New-Object ICO32+ICONINFO
        if ([ICO32]::GetIconInfo($cls, [ref]$ii3) -and $ii3.hbmColor -ne [IntPtr]::Zero) {
            Save-IconHbitmap $ii3.hbmColor (Join-Path $outDir "$fn`_class.png") | Out-Null
        }
    }
}

$rect2 = New-Object ICO32+RECT
[ICO32]::GetWindowRect($hwnd, [ref]$rect2) | Out-Null
Write-Host "HWND=$hwnd RECT=$($rect2.L),$($rect2.T),$($rect2.R),$($rect2.B)"
Dump-WindowIcon "窗口图标（隔离运行）" "win"

if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
Write-Host "DONE"
exit 0
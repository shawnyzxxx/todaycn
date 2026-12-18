# DEF-06 通用窗口截图工具（R11，2026-12-11）
# 用法: pwsh -File capture_win.ps1 -Exe <exe路径> -Out <输出png> [-Title <标题过滤>] [-MaxWaitSec 30] [-IsolateLocalAppData <目录>]
# 逻辑：启动(或附加)进程 -> 轮询 MainWindowHandle 与 GetWindowRect 至窗口尺寸稳定
#       -> SetForegroundWindow -> CopyFromScreen 截取完整窗口 -> PNG
param(
    [string]$Exe = "",
    [string]$Out = "",
    [int]$MaxWaitSec = 40,
    [string]$Title = "",
    [string]$IsolateLocalAppData = ""
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class CW32 {
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern IntPtr FindWindowW(string cls, string name);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
}
"@
[CW32]::SetProcessDPIAware() | Out-Null

if ([string]::IsNullOrWhiteSpace($Out)) { Write-Host "NO_OUT"; exit 9 }
$outAbs = (Resolve-Path (Split-Path $Out)).Path + "\" + (Split-Path $Out -Leaf)
New-Item -ItemType Directory -Force -Path (Split-Path $outAbs) | Out-Null

$p = $null
if (-not [string]::IsNullOrWhiteSpace($Exe)) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.UseShellExecute = $false
    if (-not [string]::IsNullOrWhiteSpace($IsolateLocalAppData)) {
        New-Item -ItemType Directory -Force -Path $IsolateLocalAppData | Out-Null
        $psi.Environment["LOCALAPPDATA"] = $IsolateLocalAppData
        $psi.Environment["TODAY_LAUNCH"] = "def6-verify"
    }
    $p = [System.Diagnostics.Process]::Start($psi)
    Write-Host "STARTED pid=$($p.Id)"
} else {
    $p = Get-Process | Where-Object { $_.ProcessName -match 'TodayCN|todaycn' } | Select-Object -First 1
    if (-not $p) { Write-Host "NO_PROCESS"; exit 2 }
    Write-Host "ATTACHED pid=$($p.Id)"
}

$hwnd = [IntPtr]::Zero
$rect = New-Object CW32+RECT
$stable = $false
$sw = [System.Diagnostics.Stopwatch]::StartNew()
while ($sw.Elapsed.TotalSeconds -lt $MaxWaitSec -and -not $stable) {
    Start-Sleep -Milliseconds 400
    if ($null -ne $p -and -not $p.HasExited) { $p.Refresh() }
    if ($null -ne $p -and $p.HasExited) { Write-Host "EXITED_EARLY code=$($p.ExitCode)"; exit 3 }
    $h = [IntPtr]::Zero
    if ($null -ne $p) { $h = $p.MainWindowHandle }
    if ($h -eq [IntPtr]::Zero) { $h = [CW32]::FindWindowW($null, "Today") }
    if ($h -eq [IntPtr]::Zero) { continue }
    [CW32]::GetWindowRect($h, [ref]$rect) | Out-Null
    $w = $rect.R - $rect.L; $hh = $rect.B - $rect.T
    if ($w -gt 700 -and $hh -gt 500) { $hwnd = $h; $stable = $true; Write-Host "STABLE rect=($($rect.L),$($rect.T),$($rect.R),$($rect.B)) w=$w h=$hh" }
}
if (-not $stable) {
    Write-Host "WINDOW_NOT_STABLE rect=($($rect.L),$($rect.T),$($rect.R),$($rect.B))"
    if ($null -ne $p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force }
    exit 4
}
Start-Sleep -Milliseconds 2500   # 等 UI 首帧稳定
[CW32]::SetForegroundWindow($hwnd) | Out-Null
Start-Sleep -Milliseconds 900
[CW32]::GetWindowRect($hwnd, [ref]$rect) | Out-Null
$w = $rect.R - $rect.L; $hh = $rect.B - $rect.T
if ($w -le 0 -or $hh -le 0) { Write-Host "BAD_RECT"; exit 5 }
$bmp = New-Object System.Drawing.Bitmap($w, $hh)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($rect.L, $rect.T, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
$g.Dispose()
$bmp.Save($outAbs, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Host "SAVED $outAbs ($w x $hh)"
Write-Host "HWND=$hwnd RECT=($($rect.L),$($rect.T),$($rect.R),$($rect.B))"
Write-Host "DONE"
exit 0
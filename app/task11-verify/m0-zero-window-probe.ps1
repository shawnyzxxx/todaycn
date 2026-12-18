# M0 前置自证脚本：EnumWindows 主桌面可见窗口探测（A02-11-7 口径）
# 用途：阶段 2 放行前置②「M0 前置 EnumWindows 自证可见窗口=0」。
# 口径：与「主桌面工作区相交的可见顶层窗口」计数；todaycn 相关窗口单独标记。
# 基线模式（-Baseline）：不启动任何 todaycn 进程，仅验证脚本自身工作正常且当前桌面无 todaycn 窗口。
# 无人值守模式（-Once）：单次快照。环测模式（-Loop N）：N 次采样取 peak，供阶段 2 后台验证使用。
# 本脚本无任何写操作/进程启动副作用。
# v2：修复 PowerShell 语法——$pid 与内置只读变量 $PID 冲突、`0u` 非法字面量、ArrayList 显式初始化。

param(
    [switch]$Baseline,
    [int]$Loop = 0,
    [int]$IntervalMs = 250
)

Add-Type @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public struct RECT { public int Left, Top, Right, Bottom; }
public class W32 {
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc cb, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
    [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int max);
    [DllImport("user32.dll")] public static extern int GetClassName(IntPtr hWnd, StringBuilder text, int max);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] public static extern bool IntersectRect(out RECT dest, ref RECT a, ref RECT b);
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
}
"@

function Get-WorkArea {
    Add-Type -AssemblyName System.Windows.Forms
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    return @{ Left = $wa.Left; Top = $wa.Top; Right = $wa.Right; Bottom = $wa.Bottom }
}

function Get-VisibleTodayWindows {
    $work = Get-WorkArea
    $wrect = New-Object RECT
    $wrect.Left = $work.Left; $wrect.Top = $work.Top; $wrect.Right = $work.Right; $wrect.Bottom = $work.Bottom
    $script:result = New-Object System.Collections.ArrayList
    $callback = {
        param($hWnd, $lParam)
        if (-not [W32]::IsWindowVisible($hWnd)) { return $true }
        $r = New-Object RECT
        if (-not [W32]::GetWindowRect($hWnd, [ref]$r)) { return $true }
        $iw = New-Object RECT
        if (-not [W32]::IntersectRect([ref]$iw, [ref]$wrect, [ref]$r)) { return $true }
        # 与工作区相交面积过小（< 100 px²）视为消息窗/残影，不计（口径豁免 winit 内部 6×6 窗）
        $iwArea = ($iw.Right - $iw.Left) * ($iw.Bottom - $iw.Top)
        if ($iwArea -lt 100) { return $true }
        $title = New-Object System.Text.StringBuilder 512
        [void][W32]::GetWindowText($hWnd, $title, 512)
        $cls = New-Object System.Text.StringBuilder 256
        [void][W32]::GetClassName($hWnd, $cls, 256)
        $procId = [uint32]0
        [void][W32]::GetWindowThreadProcessId($hWnd, [ref]$procId)
        [void]$script:result.Add([PSCustomObject]@{
            Hwnd = ('0x{0:X}' -f $hWnd.ToInt64())
            Title = $title.ToString()
            Class = $cls.ToString()
            Pid = $procId
            Rect = ("({0},{1},{2},{3})" -f $r.Left, $r.Top, $r.Right, $r.Bottom)
            InterArea = $iwArea
        })
        return $true
    }
    [W32]::EnumWindows($callback, [IntPtr]::Zero) | Out-Null
    $todayPids = @()
    Get-Process -Name "todaycn" -ErrorAction SilentlyContinue | ForEach-Object { $todayPids += $_.Id }
    return @{ All = @($script:result); TodayPids = $todayPids; WorkArea = ("({0},{1},{2},{3})" -f $wrect.Left, $wrect.Top, $wrect.Right, $wrect.Bottom) }
}

$ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
if ($Baseline) {
    $r = Get-VisibleTodayWindows
    $todayWin = @($r.All | Where-Object { $_.Pid -in $r.TodayPids })
    $otherVisible = @($r.All | Where-Object { $_.Pid -notin $r.TodayPids })
    Write-Output "[$ts] BASELINE workarea=$($r.WorkArea)"
    Write-Output "[$ts] BASELINE todaycn_pids=$($r.TodayPids -join ',')"
    Write-Output "[$ts] BASELINE todaycn_visible_windows=$($todayWin.Count)"
    Write-Output "[$ts] BASELINE other_visible_windows=$($otherVisible.Count)"
    Write-Output "[$ts] BASELINE verdict=$(if ($todayWin.Count -eq 0) { 'PASS' } else { 'FAIL' })"
    if ($otherVisible.Count -gt 0) {
        Write-Output "[$ts] BASELINE other_windows_detail:"
        $otherVisible | ForEach-Object { Write-Output ("  [{0}] pid={1} title='{2}' class={3} rect={4}" -f $_.Hwnd, $_.Pid, $_.Title, $_.Class, $_.Rect) }
    }
    exit 0
}

if ($Loop -gt 0) {
    $peak = 0
    $last = @()
    for ($i = 1; $i -le $Loop; $i++) {
        $r = Get-VisibleTodayWindows
        $todayWin = @($r.All | Where-Object { $_.Pid -in $r.TodayPids })
        if ($todayWin.Count -gt $peak) { $peak = $todayWin.Count; $last = $todayWin }
        Write-Output ("[{0}] LOOP {1}/{2} todaycn_visible={3} peak={4}" -f (Get-Date -Format "HH:mm:ss.fff"), $i, $Loop, $todayWin.Count, $peak)
        if ($IntervalMs -gt 0) { Start-Sleep -Milliseconds $IntervalMs }
    }
    Write-Output "[$ts] LOOP_DONE peak_todaycn_visible=$peak"
    Write-Output "[$ts] LOOP_VERDICT=$(if ($peak -eq 0) { 'PASS' } else { 'FAIL' })"
    $last | ForEach-Object { Write-Output ("  PEAK_WIN pid={0} title='{1}' class={2} rect={3}" -f $_.Pid, $_.Title, $_.Class, $_.Rect) }
    exit 0
}

$r = Get-VisibleTodayWindows
$todayWin = @($r.All | Where-Object { $_.Pid -in $r.TodayPids })
Write-Output "[$ts] ONCE workarea=$($r.WorkArea)"
Write-Output "[$ts] ONCE todaycn_visible=$($todayWin.Count) verdict=$(if ($todayWin.Count -eq 0) { 'PASS' } else { 'FAIL' })"
$todayWin | ForEach-Object { Write-Output ("  WIN pid={0} title='{1}' class={2} rect={3}" -f $_.Pid, $_.Title, $_.Class, $_.Rect) }
exit 0
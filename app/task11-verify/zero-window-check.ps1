# TASK-11 A02-11-7 零窗口自证（R08，2026-12-17）
# 纪律：EnumWindows 全程扫描 todaycn 进程的 WS_VISIBLE 顶层窗口数，峰值必须=0。
# 用法: pwsh -File zero-window-check.ps1 [-OutPng <path>]
param([string]$OutPng = "")
$ErrorActionPreference = "Stop"
$Exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$VDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task11-verify"
$Iso  = Join-Path $env:TEMP "todaycn-task11-zero"
$DataDir = Join-Path $Iso "Today"
Get-Process todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600
Remove-Item $Iso -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
$env:LOCALAPPDATA = $Iso

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class Z {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll", SetLastError=true)] public static extern int GetWindowLong(IntPtr hWnd, int index);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT r);
    public const int GWL_STYLE = -16;
    public const int WS_VISIBLE = 0x10000000;
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
}
"@

# 启动：必须先于扫描启动 --screenshot 原生无头（应用层 with_visible(false)）
$pngArg = if ($OutPng) { @("--screenshot", "`"$OutPng`"") } else { @("--screenshot", "`"$VDir\z0_native.png`"") }
$p = Start-Process -FilePath $Exe -ArgumentList $pngArg -PassThru -WindowStyle Hidden

$peak = 0
$samples = 0
$visibleLog = @()
$deadline = (Get-Date).AddSeconds(15)
while ((Get-Date) -lt $deadline) {
    $p.Refresh()
    if ($p.HasExited) { break }
    $pidTarget = $p.Id
    $found = [System.Collections.Generic.List[string]]::new()
    $visible = 0
    $total = 0
    $cb = [Z+EnumProc]{ param($h, $l)
        [uint32]$wpid = 0
        [Z]::GetWindowThreadProcessId($h, [ref]$wpid) | Out-Null
        if ($wpid -eq $pidTarget) {
            $total++
            $vis = [Z]::IsWindowVisible($h)
            if ($vis) {
                $visible++
                $r = New-Object Z+RECT
                [Z]::GetWindowRect($h, [ref]$r) | Out-Null
                $found.Add("hwnd=$h rect=($($r.L),$($r.T),$($r.R),$($r.B))")
            }
        }
        return $true
    }
    [Z]::EnumWindows($cb, [IntPtr]::Zero) | Out-Null
    $samples++
    if ($visible -gt $peak) { $peak = $visible }
    if ($visible -gt 0) { $visibleLog += "sample=$samples visible=$visible -> $($found -join '; ')" }
    Start-Sleep -Milliseconds 40
}
if (-not $p.HasExited) { Wait-Process -Id $p.Id -Timeout 20 -ErrorAction SilentlyContinue }
$exited = $p.HasExited
$exitCode = if ($exited) { $p.ExitCode } else { -1 }
$pngOk = if ($OutPng) { Test-Path $OutPng } else { Test-Path "$VDir\z0_native.png" }
Write-Host "RESULT peak_visible_windows=$peak samples=$samples exited=$exited exitcode=$exitCode png_exists=$pngOk"
if ($visibleLog.Count -gt 0) { $visibleLog | ForEach-Object { Write-Host "  $_" } }
if ($peak -eq 0) { Write-Host "ZERO_WINDOW=PASS" } else { Write-Host "ZERO_WINDOW=FAIL" }
# 结论落盘
Set-Content -Path "$VDir\zero_window_report.txt" -Value @(
    "zero-window self-check (EnumWindows)", 
    "peak_visible_windows=$peak",
    "samples=$samples (40ms 间隔全程轮询)",
    "process_exited=$exited exitcode=$exitCode",
    "png_exists=$pngOk",
    "verdict=$(if ($peak -eq 0) {'PASS'} else {'FAIL'})"
) -Encoding UTF8
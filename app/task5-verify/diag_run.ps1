# TASK-05 诊断：定位 app 提前退出原因（R08，2026-12-11）
param([string]$Mode = "main")
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public class D32 {
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    public static void Click(int x, int y) {
        SetCursorPos(x, y); System.Threading.Thread.Sleep(120);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(60);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(150);
    }
}
"@
[ D32]::SetProcessDPIAware() | Out-Null

$exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$iso = Join-Path $env:TEMP "todaycn-e2e-$Mode"
Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = "e2e05aaa-1111-2222-3333-444455558888"
$p = [System.Diagnostics.Process]::Start($psi)

$stable = $false; $rect = New-Object D32+RECT; $hwnd = [IntPtr]::Zero
for ($i = 0; $i -lt 80 -and -not $stable; $i++) {
    Start-Sleep -Milliseconds 250
    if (-not $p.HasExited) { $p.Refresh() }
    $h2 = $p.MainWindowHandle
    if ($h2 -ne [IntPtr]::Zero) {
        [D32]::GetWindowRect($h2, [ref]$rect) | Out-Null
        $w = $rect.R - $rect.L; $hh = $rect.B - $rect.T
        if ($w -gt 800 -and $hh -gt 600) { $hwnd = $h2; $stable = $true }
    }
}
if (-not $stable) { Write-Output "NO_STABLE_WINDOW exited=$($p.HasExited) code=$($p.ExitCode)"; exit 2 }
Write-Output "WINDOW_STABLE hwnd=$hwnd rect=$($rect.L),$($rect.T),$($rect.R),$($rect.B) pid=$($p.Id)"
Start-Sleep -Milliseconds 1500
[D32]::SetForegroundWindow($hwnd) | Out-Null
Start-Sleep -Milliseconds 800

# 阶段 1：无交互观察 10s，确认进程存活性
Start-Sleep -Seconds 10
Write-Output ("T10 alive=" + (-not $p.HasExited))
if (-not $p.HasExited) { $p.Refresh() }

# 阶段 2：点击输入框 → 粘贴 → 发送，立即打点
$pt = New-Object D32+POINT; $pt.X = 180; $pt.Y = 757
[D32]::ClientToScreen($hwnd, [ref]$pt) | Out-Null
[D32]::Click($pt.X, $pt.Y)
Start-Sleep -Milliseconds 400
[System.Windows.Forms.Clipboard]::SetText("你好，请用一句话简单介绍一下自己。")
[System.Windows.Forms.SendKeys]::SendWait("^v")
Start-Sleep -Milliseconds 500
$pt2 = New-Object D32+POINT; $pt2.X = 338; $pt2.Y = 757
[D32]::ClientToScreen($hwnd, [ref]$pt2) | Out-Null
[D32]::Click($pt2.X, $pt2.Y)
Write-Output "SENT_AT=$(Get-Date -Format HH:mm:ss.fff)"

for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Milliseconds 2000
    $exited = $p.HasExited
    $code = if ($exited) { $p.ExitCode } else { "-" }
    $src = if (Test-Path (Join-Path $iso "Today\launch-e2e05aaa-1111-2222-3333-444455558888.json")) {
        (Get-Content (Join-Path $iso "Today\launch-e2e05aaa-1111-2222-3333-444455558888.json") -Raw -Encoding UTF8 | ConvertFrom-Json).messages.Count
    } else { "no-sidecar" }
    Write-Output ("T+$([int](($i+1)*2))s exited=$exited code=$code msgs=$src")
    if ($exited) { break }
}
if (-not $p.HasExited) {
    [D32]::PostMessage($hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
    if ($p.WaitForExit(10000)) { Write-Output ("CLOSE exit=" + $p.ExitCode) } else { $p.Kill(); Write-Output "CLOSE=kill" }
} else {
    Write-Output "EXITED code=$($p.ExitCode)"
}
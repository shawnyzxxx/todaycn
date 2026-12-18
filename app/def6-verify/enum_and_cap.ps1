# DEF-06 取证：枚举全部可见窗口 + 对指定窗口截图
# 用法: pwsh -File enum_and_cap.ps1 [-Hwnd 8914578] [-Out xxx.png]
param(
    [long]$Hwnd = 0,
    [string]$Out = ""
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public class EN32 {
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L,T,R,B; }
}
"@
[EN32]::SetProcessDPIAware() | Out-Null

$script:rows = @()
$cb = [EN32+EnumProc]{
    param($hh, $ll)
    if ([EN32]::IsWindowVisible($hh)) {
        $t = New-Object System.Text.StringBuilder 256
        $c = New-Object System.Text.StringBuilder 128
        [EN32]::GetWindowText($hh, $t, 256) | Out-Null
        [EN32]::GetClassName($hh, $c, 128) | Out-Null
        $pid2 = 0; [EN32]::GetWindowThreadProcessId($hh, [ref]$pid2) | Out-Null
        $r = New-Object EN32+RECT; [EN32]::GetWindowRect($hh, [ref]$r) | Out-Null
        $script:rows += ("HWND=$hh PID=$pid2 CLASS=[$($c.ToString())] TITLE=[$($t.ToString())] RECT=($($r.L),$($r.T),$($r.R),$($r.B)) W=$($r.R-$r.L) H=$($r.B-$r.T)")
    }
    return $true
}
[EN32]::EnumWindows($cb, [IntPtr]::Zero) | Out-Null
$script:rows | ForEach-Object { Write-Host $_ }

if ($Hwnd -ne 0 -and -not [string]::IsNullOrWhiteSpace($Out)) {
    $h = [IntPtr]$Hwnd
    $r2 = New-Object EN32+RECT
    [EN32]::GetWindowRect($h, [ref]$r2) | Out-Null
    $w = $r2.R - $r2.L; $hh = $r2.B - $r2.T
    Write-Host "CAPTURE hwnd=$Hwnd w=$w h=$hh -> $Out"
    if ($w -le 0 -or $hh -le 0) { Write-Host "BAD_RECT"; exit 3 }
    [EN32]::SetForegroundWindow($h) | Out-Null
    Start-Sleep -Milliseconds 1200
    $bmp = New-Object System.Drawing.Bitmap($w, $hh)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $g.CopyFromScreen($r2.L, $r2.T, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
    } catch {
        # 后台窗口兜底：PrintWindow 渲染
        $hdc = $g.GetHdc()
        $ok = [EN32]::PrintWindow($h, $hdc, 2)
        $g.ReleaseHdc($hdc)
        Write-Host "PrintWindow fallback ok=$ok"
    }
    $g.Dispose()
    $bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Write-Host "SAVED $Out"
}
Write-Host "DONE"
exit 0
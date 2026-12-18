# TASK-05 快照：启动隔离实例 → 全窗口截图 + 像素定位发送按钮（R08）
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class S32 {
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
}
"@
[S32]::SetProcessDPIAware() | Out-Null
$exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$iso = Join-Path $env:TEMP "todaycn-e2e-main"
Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = "e2e05aaa-1111-2222-3333-444455558888"
$p = [System.Diagnostics.Process]::Start($psi)
$rect = New-Object S32+RECT; $hwnd = [IntPtr]::Zero
for ($i = 0; $i -lt 80; $i++) {
    Start-Sleep -Milliseconds 250
    if (-not $p.HasExited) { $p.Refresh() }
    $h2 = $p.MainWindowHandle
    if ($h2 -ne [IntPtr]::Zero) {
        [S32]::GetWindowRect($h2, [ref]$rect) | Out-Null
        $w = $rect.R - $rect.L; $hh = $rect.B - $rect.T
        if ($w -gt 800 -and $hh -gt 600) { $hwnd = $h2; break }
    }
}
if ($hwnd -eq [IntPtr]::Zero) { Write-Output "NO_WINDOW"; exit 2 }
Start-Sleep -Seconds 5
$out = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify\diag_window.png"
$w = $rect.R - $rect.L; $hh = $rect.B - $rect.T
$bmp = New-Object System.Drawing.Bitmap($w, $hh)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($rect.L, $rect.T, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
$g.Dispose()
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Output "SHOT=$out RECT=$($rect.L),$($rect.T),$($rect.R),$($rect.B) SIZE=$w x $hh"
# 像素扫描：蓝色发送按钮（systemBlue #007AFF ≈ R0 G122 B255）在窗口内坐标
$src = [System.Drawing.Image]::FromFile($out)
$b2 = New-Object System.Drawing.Bitmap $src
$minX=99999; $maxX=-1; $minY=99999; $maxY=-1; $cnt=0
for ($y = 0; $y -lt $b2.Height; $y++) {
    for ($x = 0; $x -lt $b2.Width; $x++) {
        $px = $b2.GetPixel($x, $y)
        if ([math]::Abs($px.R-0) -lt 40 -and [math]::Abs($px.G-122) -lt 40 -and [math]::Abs($px.B-255) -lt 40) {
            $cnt++
            if ($x -lt $minX) { $minX = $x }; if ($x -gt $maxX) { $maxX = $x }
            if ($y -lt $minY) { $minY = $y }; if ($y -gt $maxY) { $maxY = $y }
        }
    }
}
Write-Output ("BLUE_PX=$cnt bbox=($minX,$minY)-($maxX,$maxY)")
$b2.Dispose(); $src.Dispose()
if (-not $p.HasExited) {
    Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public class S32B { [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp); }
"@
    [S32B]::PostMessage($hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
    if ($p.WaitForExit(8000)) { Write-Output ("CLOSE exit=" + $p.ExitCode) } else { $p.Kill() }
}
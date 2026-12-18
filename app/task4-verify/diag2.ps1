# TASK-04 诊断 v2：定位截图失败根因（R11, 2026-12-11）
# 检查点：A 桌面截图能力  B 窗口位置尺寸  C 截图像素多样性  D 窗口可见性
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class DG2W32 {
    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")]
    public static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int L, T, R, B; }
}
"@
[DG2W32]::SetProcessDPIAware() | Out-Null

Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600

$exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$iso = Join-Path $env:TEMP "todaycn-task4-diag"
New-Item -ItemType Directory -Force -Path $iso | Out-Null
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = "task4-icon-diag"
$p = [System.Diagnostics.Process]::Start($psi)

Start-Sleep -Seconds 6
$p.Refresh()
$hwnd = $p.MainWindowHandle
Write-Host "A1 alive=$(-not $p.HasExited) title='$($p.MainWindowTitle)' hwnd=$hwnd"
if ($hwnd -ne [IntPtr]::Zero) {
    $r = New-Object DG2W32+RECT
    [DG2W32]::GetWindowRect($hwnd, [ref]$r) | Out-Null
    Write-Host "A2 visible=$( [DG2W32]::IsWindowVisible($hwnd) ) rect=$($r.L),$($r.T),$($r.R),$($r.B)"
}

# B 枚举全部顶层窗口标题含 Today 的
$code = @"
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public class DG2Enum {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")]
    public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)]
    public static extern int GetWindowText(IntPtr h, StringBuilder sb, int max);
    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr h);
    public struct RECT { public int L, T, R, B; }
    public static List<string> Rows = new List<string>();
    public static void Run() {
        EnumWindows((h, l) => {
            var sb = new StringBuilder(256);
            GetWindowText(h, sb, 256);
            string t = sb.ToString();
            RECT r; GetWindowRect(h, out r);
            Rows.Add(String.Format("hwnd={0} vis={1} rect={2},{3},{4},{5} title='{6}'",
                h, IsWindowVisible(h), r.L, r.T, r.R, r.B, t));
            return true;
        }, IntPtr.Zero);
    }
}
"@
Add-Type -TypeDefinition $code
[DG2Enum]::Run()
Write-Host "B Today 相关窗口:"
[DG2Enum]::Rows | Where-Object { $_ -match "Today|today" } | ForEach-Object { Write-Host "   $_" }

# C 全屏截图多样性（验证 CopyFromScreen 是否可用）
$bmp = New-Object System.Drawing.Bitmap(200, 120)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen(0, 0, 0, 0, (New-Object System.Drawing.Size(200, 120)))
$g.Dispose()
$colors = @{}
for ($y = 0; $y -lt $bmp.Height; $y += 6) {
    for ($x = 0; $x -lt $bmp.Width; $x += 6) {
        $c = $bmp.GetPixel($x, $y)
        $k = "{0},{1},{2}" -f $c.R, $c.G, $c.B
        $colors[$k] = $true
    }
}
Write-Host "C fullscreen 采样区(200x120) 不同颜色数=$($colors.Count)"
$bmp.Dispose()

# D 该进程的所有窗口
$p.Refresh()
foreach ($w in $p.MainWindowHandle) { }
Write-Host "E 桌面分辨率= $([System.Windows.Forms.Screen]::PrimaryScreen.Bounds)"

if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0
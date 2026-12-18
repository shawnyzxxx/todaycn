# TASK-04 图标截图 · 诊断脚本（临时，验证后可删）
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class TIW32 {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr FindWindowW(string cls, string title);
    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int L, T, R, B; }
}
"@
$p = Start-Process 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe' -PassThru
Start-Sleep -Seconds 3
$h1 = [TIW32]::FindWindowW($null, 'Today')
Write-Host "find_null=$h1"
$h2 = [TIW32]::FindWindowW('', 'Today')
Write-Host "find_empty=$h2"
if ($h1 -ne [IntPtr]::Zero) {
    $r = New-Object TIW32+RECT
    [TIW32]::GetWindowRect($h1, [ref]$r) | Out-Null
    Write-Host "rect=$($r.L),$($r.T),$($r.R),$($r.B)"
}
$proc = Get-Process -Id $p.Id -ErrorAction SilentlyContinue
if ($proc) { Write-Host "pid=$($proc.Id) title='$($proc.MainWindowTitle)' hwnd=$($proc.MainWindowHandle)" }
Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
# TASK-05 探测：隔离启动 + 窗口定位 + sidecar 读取链路验证（R07, 2026-12-11）
# 不发送消息，只验证基础设施可用。LOCALAPPDATA 完全隔离，不回显任何密钥。
param(
    [string]$Exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$exe = (Resolve-Path $Exe).Path

Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public class P5W32 {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
}
'@
[P5W32]::SetProcessDPIAware() | Out-Null

# 1) 清理残留（单实例锁）
Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600

# 2) 隔离目录：从真实 ini 拷贝（仅拷贝，不回显值），sidecar 全新
$isoBase = Join-Path $env:TEMP "todaycn-task5-probe"
if (Test-Path $isoBase) { Remove-Item $isoBase -Recurse -Force }
New-Item -ItemType Directory -Path (Join-Path $isoBase "Today") -Force | Out-Null
$srcIni = Join-Path $env:LOCALAPPDATA "Today\Today CN.ini"
if (-not (Test-Path $srcIni)) { throw "REAL_INI_MISSING $srcIni" }
Copy-Item $srcIni (Join-Path $isoBase "Today\Today CN.ini")
$iso = $isoBase

$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = "aaaaaaaa-1111-2222-3333-444444444444"
$p = [System.Diagnostics.Process]::Start($psi)

# 3) 等待窗口稳定（尺寸 > 800x600）
$rect = New-Object P5W32+RECT
$hwnd = [IntPtr]::Zero
$stable = $false
for ($i = 0; $i -lt 80 -and -not $stable; $i++) {
    Start-Sleep -Milliseconds 250
    if (-not $p.HasExited) { $p.Refresh() }
    $h = $p.MainWindowHandle
    if ($h -ne [IntPtr]::Zero) {
        [P5W32]::GetWindowRect($h, [ref]$rect) | Out-Null
        $w = $rect.R - $rect.L; $hh = $rect.B - $rect.T
        if ($w -gt 800 -and $hh -gt 600) { $hwnd = $h; $stable = $true }
    }
}
if (-not $stable) { throw "WINDOW_NOT_FOUND pid=$($p.Id)" }
Start-Sleep -Milliseconds 1500
[P5W32]::GetWindowRect($hwnd, [ref]$rect) | Out-Null

# 4) sidecar 与 messages 基线
$sidecar = Join-Path $iso "Today\launch-aaaaaaaa-1111-2222-3333-444444444444.json"
$j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
$iniAfter = Get-Content (Join-Path $iso "Today\Today CN.ini") -Raw -Encoding UTF8
$hasKey = $iniAfter -match "(?im)^\s*api_key\s*=\s*\S"
$hasUrl = $iniAfter -match "(?im)^\s*base_url\s*=\s*\S"
$hasModel = $iniAfter -match "(?im)^\s*model\s*=\s*\S"

$report = [ordered]@{
    pid = $p.Id
    hwnd = $hwnd.ToString()
    rect = "$($rect.L),$($rect.T),$($rect.R),$($rect.B)"
    win_w = $rect.R - $rect.L
    win_h = $rect.B - $rect.T
    sidecar = $sidecar
    messages_before = @($j.messages).Count
    ini_keys_present = ([string]::Join(",", @("api_key=$hasKey","base_url=$hasUrl","model=$hasModel")))
    iso = $iso
}
$json = $report | ConvertTo-Json
$out = Join-Path $env:TEMP "todaycn-task5-probe-report.json"
Set-Content -Path $out -Value $json -Encoding UTF8
Write-Output $json

# 5) 干净退出
[P5W32+RECT]::new() | Out-Null
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0
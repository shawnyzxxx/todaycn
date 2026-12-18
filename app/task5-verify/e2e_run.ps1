# TASK-05 端到端模型链路联调（R07, 2026-12-11）
# 场景：happy（真实链路闭环）/ offline（不可达 base_url 模拟断网）/ nokey（空 key）
# 原则：
#   * LOCALAPPDATA 完全隔离到 %TEMP%\todaycn-task5-<mode>，真实 %LOCALAPPDATA%\Today 零触碰
#   * 真实 ini 仅拷贝（不回显任何值）；offline 只改 base_url、nokey 只清 api_key，均改隔离副本
#   * 全程真实窗口 + SendInput 键盘输入，验证 UI 层闭环
param(
    [string]$Mode = "happy",
    [string]$Exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe",
    [string]$OutDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
if ($Mode -notin @("happy","offline","nokey")) { throw "MODE must be happy|offline|nokey" }

$exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public class T5W32 {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] ins, int size);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public UIntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public KEYBDINPUT ki; }
    public static void Click(int x, int y) {
        SetCursorPos(x, y); System.Threading.Thread.Sleep(120);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(60);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(120);
    }
    public static void Key(uint vk) {
        INPUT[] d = new INPUT[1]; d[0].type = 1; d[0].ki.wVk = (ushort)vk; d[0].ki.wScan = 0; d[0].ki.dwFlags = 0;
        SendInput(1, d, Marshal.SizeOf(typeof(INPUT)));
        INPUT[] u = new INPUT[1]; u[0].type = 1; u[0].ki.wVk = (ushort)vk; u[0].ki.wScan = 0; u[0].ki.dwFlags = 2;
        SendInput(1, u, Marshal.SizeOf(typeof(INPUT)));
        System.Threading.Thread.Sleep(40);
    }
    public static void TypeUnicode(string s) {
        foreach (char c in s) {
            INPUT[] d = new INPUT[1]; d[0].type = 1; d[0].ki.wVk = 0;
            d[0].ki.wScan = (ushort)c; d[0].ki.dwFlags = 4; // KEYEVENTF_UNICODE
            SendInput(1, d, Marshal.SizeOf(typeof(INPUT)));
            INPUT[] u = new INPUT[1]; u[0].type = 1; u[0].ki.wVk = 0;
            u[0].ki.wScan = (ushort)c; u[0].ki.dwFlags = 6; // UNICODE | KEYUP
            SendInput(1, u, Marshal.SizeOf(typeof(INPUT)));
            System.Threading.Thread.Sleep(18);
        }
    }
}
'@
[T5W32]::SetProcessDPIAware() | Out-Null

function Get-TodayWindow([System.Diagnostics.Process]$p) {
    $script:h = [IntPtr]::Zero
    $script:pid = $p.Id
    $cb = [T5W32+EnumProc]{ param($hw, $l)
        $wid = 0
        [void][T5W32]::GetWindowThreadProcessId($hw, [ref]$wid)
        if ($wid -eq $script:pid) {
            $sb = New-Object System.Text.StringBuilder 256
            [void][T5W32]::GetWindowText($hw, $sb, 256)
            if ($sb.ToString() -eq 'Today') { $script:h = $hw; return $false }
        }
        return $true
    }
    [void][T5W32]::EnumWindows($cb, [IntPtr]::Zero)
    return $script:h
}

# ---------- 1. 清理残留（单实例锁）+ 隔离目录 ----------
Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600
$iso = Join-Path $env:TEMP "todaycn-task5-$Mode"
if (Test-Path $iso) { Remove-Item $iso -Recurse -Force }
New-Item -ItemType Directory -Path (Join-Path $iso "Today") -Force | Out-Null
$srcIni = Join-Path $env:LOCALAPPDATA "Today\Today CN.ini"
if (-not (Test-Path $srcIni)) { throw "REAL_INI_MISSING" }
$iniPath = Join-Path $iso "Today\Today CN.ini"
Copy-Item $srcIni $iniPath
# 场景化修改隔离 ini（不改真实文件、不回显值）：offline -> base_url 不可达；nokey -> api_key 置空
if ($Mode -eq "offline") { (Get-Content $iniPath) -replace "(?im)^\s*base_url\s*=.*", "base_url=http://127.0.0.1:9" | Set-Content $iniPath -Encoding UTF8 }
if ($Mode -eq "nokey")  { (Get-Content $iniPath) -replace "(?im)^\s*api_key\s*=.*", "api_key=" | Set-Content $iniPath -Encoding UTF8 }

$launch = "aaaaaaaa-1111-2222-3333-444444444444"
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = $launch
$p = [System.Diagnostics.Process]::Start($psi)

# ---------- 2. 等窗口稳定 ----------
$rect = New-Object T5W32+RECT
$hwnd = [IntPtr]::Zero
$stable = $false
for ($i = 0; $i -lt 80 -and -not $stable; $i++) {
    Start-Sleep -Milliseconds 250
    if (-not $p.HasExited) { $p.Refresh() }
    $h = $p.MainWindowHandle
    if ($h -ne [IntPtr]::Zero) {
        [T5W32]::GetWindowRect($h, [ref]$rect) | Out-Null
        $w = $rect.R - $rect.L; $hh = $rect.B - $rect.T
        if ($w -gt 800 -and $hh -gt 600) { $hwnd = $h; $stable = $true }
    }
}
if (-not $stable) { throw "WINDOW_NOT_FOUND pid=$($p.Id)" }
Start-Sleep -Milliseconds 2000
[T5W32]::GetWindowRect($hwnd, [ref]$rect) | Out-Null
[T5W32]::SetForegroundWindow($hwnd) | Out-Null
Start-Sleep -Milliseconds 600

$sidecar = Join-Path $iso "Today\launch-$launch.json"
function Get-MsgCount { (Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json).messages.Count }
function Get-LastAgent { $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json; $a = @($j.messages | Where-Object { $_.from -eq 'Agent' }); if ($a.Count -gt 0) { return $a[-1].text } else { return "" } }

# 等待任务触发的「到点了」消息落盘（新隔离目录首次启动可能触发）到稳定基线
$before0 = Get-MsgCount
Start-Sleep -Seconds 3
$before = Get-MsgCount
if ($before -ne $before0) { Start-Sleep -Seconds 3; $before = Get-MsgCount }

# ---------- 3. UI 交互：点输入框 -> 打字 -> Enter ----------
# 布局：inner 左上 ≈ (rect.L+8, rect.T+31)；rail 宽 380，composer 高 67 位于 rail 底部
$innerL = $rect.L + 8
$innerT = $rect.T + 31
$innerH = ($rect.B - $rect.T) - 31 - 8
$composerTop = $innerT + $innerH - 67
$inputX = $innerL + 200          # 输入框中部（rail 内 x≈200）
$inputY = $composerTop + 33      # 输入框垂直中心
$msg = "在吗？请简单回一句。"
[T5W32]::Click($inputX, $inputY)
Start-Sleep -Milliseconds 400
[T5W32]::TypeUnicode($msg)
Start-Sleep -Milliseconds 300
[T5W32]::Key(0x0D)  # VK_RETURN

# ---------- 4. 轮询等回复（happy 等真实回复；offline/nokey 等错误气泡） ----------
$deadline = [DateTime]::Now.AddSeconds(150)
$after = $before
$reply = ""
while ([DateTime]::Now -lt $deadline) {
    Start-Sleep -Milliseconds 1000
    $after = Get-MsgCount
    if ($after -ge $before + 2) { $reply = Get-LastAgent; sleep 1; break }
    if ($p.HasExited) { throw "APP_EXITED_EARLY exit=$($p.ExitCode)" }
}
$after = Get-MsgCount
$lastAgent = Get-LastAgent

# ---------- 5. 截图（窗口完整 + rail 气泡区放大） ----------
function Save-Rect($l,$t,$r,$b,$path,$scale) {
    $w = $r-$l; $h = $b-$t
    if ($w -le 0 -or $h -le 0) { return }
    $bmp = New-Object System.Drawing.Bitmap($w,$h)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($l,$t,0,0,(New-Object System.Drawing.Size($w,$h)))
    $g.Dispose()
    $out = [System.Drawing.Bitmap]::new([int]($w*$scale),[int]($h*$scale))
    $g2 = [System.Drawing.Graphics]::FromImage($out)
    $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
    $g2.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
    $g2.DrawImage($bmp,0,0,$out.Width,$out.Height)
    $g2.Dispose(); $bmp.Dispose()
    $out.Save($path,[System.Drawing.Imaging.ImageFormat]::Png)
    $out.Dispose()
}
Add-Type -AssemblyName System.Drawing
$stamp = Get-Date -Format "HHmmss"
$shotFull = Join-Path $OutDir "task5_${Mode}_full_$stamp.png"
$shotRail = Join-Path $OutDir "task5_${Mode}_rail_$stamp.png"
$shotRailL = [int]$rect.L; $shotRailT = [int]$rect.T + 60
$shotRailR = [int]$rect.L + 400; $shotRailB = [int]$rect.B
Save-Rect $rect.L $rect.T $rect.R $rect.B $shotFull 1
Save-Rect $shotRailL $shotRailT $shotRailR $shotRailB $shotRail 1.5

# ---------- 6. 报告 ----------
$report = [ordered]@{
    mode = $Mode
    rect = "$($rect.L),$($rect.T),$($rect.R),$($rect.B)"
    msg_sent = $msg
    messages_before = $before
    messages_after = $after
    delta = $after - $before
    last_agent_text = $lastAgent
    reply_received = ($lastAgent.Length -gt 0 -and -not $lastAgent.StartsWith("（没发出去"))
    app_alive = (-not $p.HasExited)
    shot_full = $shotFull
    shot_rail = $shotRail
    sidecar = $sidecar
    iso = $iso
}
$json = $report | ConvertTo-Json
Write-Output $json
Set-Content -Path (Join-Path $OutDir "task5_${Mode}_report.json") -Value $json -Encoding UTF8

if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0
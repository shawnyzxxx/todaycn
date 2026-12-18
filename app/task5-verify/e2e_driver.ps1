# TASK-05 E2E 驱动脚本：UI 层端到端模型链路联调（R08，2026-12-11）
# 模式:
#   main   — 真实配置发消息，等待模型回复气泡（验收 1/2）
#   off    — base_url 改为不可达地址，验证可读错误不崩溃（验收 3）
#   nokey  — api_key 置空 + base_url 不可达，验证「还没有填 API Key」且不发起请求（验收 4）
# 全程隔离 LOCALAPPDATA，不触碰真实 %LOCALAPPDATA%\Today；key 值不回显。
param([string]$Mode = "main")

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public class E2EW32 {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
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
[E2EW32]::SetProcessDPIAware() | Out-Null

$exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$proj = "C:\Users\28446\Documents\Craft Anything\todaycn\app"
$realIni = Join-Path $env:LOCALAPPDATA "Today\Today CN.ini"
$verifyDir = Join-Path $proj "task5-verify"
New-Item -ItemType Directory -Force -Path $verifyDir | Out-Null

# ---- 隔离环境（三套，互不干扰） ----
$tag = $Mode
$iso  = Join-Path $env:TEMP "todaycn-e2e-$tag"
$launchId = if ($Mode -eq "main")   { "e2e05aaa-1111-2222-3333-444455558888" }
             elseif ($Mode -eq "off") { "e2e05aaa-1111-2222-3333-444455559999" }
             else                    { "e2e05aaa-1111-2222-3333-444455550000" }
$sidecar = Join-Path $iso "Today\launch-$launchId.json"

function Set-IniValue([string]$path, [string]$key, [string]$value) {
    $lines = Get-Content $path -Encoding UTF8
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($line in $lines) {
        if ($line -match "^(\s*[A-Za-z0-9_-]+\s*=)(.*)$") {
            $k = $matches[1].TrimEnd("=").Trim()
            if ($k -eq $key) { $out.Add("$key=$value"); continue }
        }
        $out.Add($line)
    }
    Set-Content -Path $path -Value ($out -join "`r`n") -Encoding UTF8
}

# ---- 准备隔离目录 ----
if (Test-Path $iso) { Remove-Item $iso -Recurse -Force }
New-Item -ItemType Directory -Path (Join-Path $iso "Today") -Force | Out-Null
Copy-Item $realIni (Join-Path $iso "Today\Today CN.ini")
if ($Mode -eq "off") {
    Set-IniValue (Join-Path $iso "Today\Today CN.ini") "base_url" "http://127.0.0.1:9/v1"
} elseif ($Mode -eq "nokey") {
    Set-IniValue (Join-Path $iso "Today\Today CN.ini") "api_key" ""
    Set-IniValue (Join-Path $iso "Today\Today CN.ini") "base_url" "http://127.0.0.1:9/v1"
}

# ---- 清理残留实例（单实例锁 Global\today）----
Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600

# ---- 启动真实窗口（非无头） ----
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = $launchId
$p = [System.Diagnostics.Process]::Start($psi)

# ---- 等待主窗口尺寸稳定 ----
$stable = $false; $lastRect = New-Object E2EW32+RECT
for ($i = 0; $i -lt 80 -and -not $stable; $i++) {
    Start-Sleep -Milliseconds 250
    if (-not $p.HasExited) { $p.Refresh() }
    $h = $p.MainWindowHandle
    if ($h -ne [IntPtr]::Zero) {
        [E2EW32]::GetWindowRect($h, [ref]$lastRect) | Out-Null
        $w = $lastRect.R - $lastRect.L; $hh = $lastRect.B - $lastRect.T
        if ($w -gt 800 -and $hh -gt 600) { $stable = $true }
    }
}
if (-not $stable -or $p.HasExited) { throw "WINDOW_NOT_STABLE pid=$($p.Id) exited=$($p.HasExited)" }
Start-Sleep -Milliseconds 1500
[E2EW32]::SetForegroundWindow($h) | Out-Null
Start-Sleep -Milliseconds 800

# ---- 截图函数 ----
function Save-WindowShot([IntPtr]$hwnd, [string]$path) {
    $r = New-Object E2EW32+RECT
    [E2EW32]::GetWindowRect($hwnd, [ref]$r) | Out-Null
    $w = $r.R - $r.L; $hh = $r.B - $r.T
    $bmp = New-Object System.Drawing.Bitmap($w, $hh)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($r.L, $r.T, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
    $g.Dispose()
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

# ---- sidecar messages 计数 ----
function Get-MsgCount {
    if (-not (Test-Path $sidecar)) { return 0 }
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -eq $j.messages) { return 0 }
    return @($j.messages).Count
}

$before = Get-MsgCount
Write-Output "LAUNCH_ID=$launchId"
Write-Output "SIDECAR=$sidecar"
Write-Output "MSGS_BEFORE=$before"

# ---- 发送消息：点击输入框 → 粘贴文本 → 点击发送按钮 ----
# 发送按钮 client bbox ≈ x[319..358] y[738..777]（DEF-06 实测），中心 (338,757)
# 输入框在按钮左侧，取 (180,757)（rail 内 TextEdit 区域，附有 hint 文案，点击聚焦）
$pt = New-Object E2EW32+POINT
$pt.X = 180; $pt.Y = 757
[E2EW32]::ClientToScreen($h, [ref]$pt) | Out-Null
[E2EW32]::Click($pt.X, $pt.Y)
Start-Sleep -Milliseconds 400
# 用剪贴板写入一条普通问候（无特殊字符），Ctrl+V 粘贴到输入框
$msg = "你好，请用一句话简单介绍一下自己。"
[System.Windows.Forms.Clipboard]::SetText($msg)
[System.Windows.Forms.SendKeys]::SendWait("^v")
Start-Sleep -Milliseconds 500
# 点击发送按钮（client 中心 338,757 → 屏幕坐标）
$pt2 = New-Object E2EW32+POINT
$pt2.X = 338; $pt2.Y = 757
[E2EW32]::ClientToScreen($h, [ref]$pt2) | Out-Null
[E2EW32]::Click($pt2.X, $pt2.Y)

# ---- 等待回复（轮询 sidecar，长超时覆盖 3 次重试上限） ----
$deadline = (Get-Date).AddSeconds(150)
$after = $before; $waited = 0
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 1500
    $after = Get-MsgCount
    if ($after -ge ($before + 2)) { break }
    if ($p.HasExited) { Write-Output "APP_EXITED_EARLY code=$($p.ExitCode)"; break }
    $waited += 1.5
}
Start-Sleep -Milliseconds 2000   # 等气泡渲染完成
Write-Output "MSGS_AFTER=$after WAIT_S=$([math]::Round($waited,1))"
Write-Output "DELTA=$($after - $before)"

# ---- 截图（验收证据） ----
$shot = Join-Path $verifyDir "e2e_$tag.png"
Save-WindowShot $h $shot
Write-Output "SHOT=$shot"

# ---- sidecar 最后两条消息（只记 from 与 text 前缀，不碰 api_key） ----
if (Test-Path $sidecar) {
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    $n = @($j.messages).Count
    for ($i = [Math]::Max(0, $n - 2); $i -lt $n; $i++) {
        $m = $j.messages[$i]
        $t = [string]$m.text
        $pre = if ($t.Length -gt 80) { $t.Substring(0, 80) + "…" } else { $t }
        Write-Output ("MSG[{0}] from={1} text={2}" -f $i, $m.from, $pre)
    }
    # 异常两模态错误文案判定（不回显 key）
    if ($Mode -eq "nokey") {
        $all = ($j.messages | ForEach-Object { [string]$_.text }) -join " | "
        Write-Output ("NOKEY_HINT_SHOWN=" + $all.Contains("还没有填 API Key"))
        Write-Output ("NOKEY_NO_NETWORK_ERR=" + (-not $all.Contains("连不上模型服务")))
    }
    if ($Mode -eq "off") {
        $all = ($j.messages | ForEach-Object { [string]$_.text }) -join " | "
        Write-Output ("OFFLINE_HINT_SHOWN=" + $all.Contains("连不上模型服务"))
    }
    if ($Mode -eq "main") {
        $last2 = @($j.messages)[-2..-1]
        $ok = ($last2[0].from -eq "User" -and $last2[1].from -eq "Agent" -and [string]$last2[1].text -notlike "*（没发出去*")
        Write-Output ("REPLY_OK=" + $ok)
    }
}

# ---- 干净退出 ----
if (-not $p.HasExited) {
    [E2EW32]::PostMessage($h, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) # WM_CLOSE
    if ($p.WaitForExit(10000)) { Write-Output ("CLOSE=WM_CLOSE exit=" + $p.ExitCode) }
    else { $p.Kill(); $p.WaitForExit(); Write-Output "CLOSE=force-killed" }
}
Write-Output "ISO=$iso"
Write-Output "DONE_MODE=$Mode"
# TASK-11 验证驱动（R08 离屏改造，2026-12-17)
# 纪律：禁止任何前台窗口/焦点抢占——全程离屏运行（-32000,-32000），
#       键盘/鼠标经 PostMessage 注入目标窗口，截图经 PrintWindow 离屏捕获。
# 用法: pwsh -File task11-driver.ps1 -Phase <baseline|type1|relaunch1|send4|relaunch2|compat|closeall>
param([string]$Phase = "help")

$ErrorActionPreference = "Stop"
$Exe   = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$Iso   = Join-Path $env:TEMP "todaycn-task11"
$VDir  = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task11-verify"
$DataDir = Join-Path $Iso "Today"
$OFFSCREEN = -32000   # 经典离屏坐标（Windows 允许 SetWindowPos 到屏幕外，WS_VISIBLE 保持）
New-Item -ItemType Directory -Force -Path $VDir | Out-Null
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
$env:LOCALAPPDATA = $Iso

Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class W {
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("imm32.dll")] public static extern IntPtr ImmGetContext(IntPtr hWnd);
    [DllImport("imm32.dll")] public static extern bool ImmSetOpenStatus(IntPtr hIMC, bool fOpen);
    [DllImport("imm32.dll")] public static extern bool ImmReleaseContext(IntPtr hWnd, IntPtr hIMC);
    // PrintWindow 离屏捕获：PW_RENDERFULLCONTENT=2 时对 DX/GL 前台渲染内容有效
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
    [DllImport("user32.dll")] public static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] public static extern int ReleaseDC(IntPtr h, IntPtr dc);

    public const uint SWP_NOSIZE = 0x0001;
    public const uint SWP_NOMOVE = 0x0002;
    public const uint SWP_NOZORDER = 0x0004;
    public const uint SWP_NOACTIVATE = 0x0010;
    public const uint SWP_SHOWWINDOW = 0x0040;
    public static IntPtr HWND_BOTTOM = new IntPtr(1);

    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }

    public const uint WM_MOUSEMOVE   = 0x0200;
    public const uint WM_LBUTTONDOWN = 0x0201;
    public const uint WM_LBUTTONUP   = 0x0202;
    public const uint WM_KEYDOWN     = 0x0100;
    public const uint WM_KEYUP       = 0x0101;
    public const uint WM_CHAR        = 0x0102;

    public const ushort VK_SHIFT = 0x10;
    public const ushort VK_RETURN = 0x0D;
    public const ushort VK_SPACE = 0x20;
    public const int MK_LBUTTON = 0x0001;

    // 键位 → 扫描码（美式布局，供 lParam 构造；winit 从 lParam 提取 scancode）
    public static ushort Scan(ushort vk) {
        switch (vk) {
            case VK_RETURN: return 0x1C;
            case VK_SHIFT:  return 0x2A;
            case VK_SPACE:  return 0x39;
            case 0x30: return 0x0B; case 0x31: return 0x02; case 0x32: return 0x03;
            case 0x33: return 0x04; case 0x34: return 0x05; case 0x35: return 0x06;
            case 0x36: return 0x07; case 0x37: return 0x08; case 0x38: return 0x09;
            case 0x39: return 0x0A;
            case 0x41: return 0x1E; case 0x42: return 0x30; case 0x43: return 0x2E;
            case 0x44: return 0x20; case 0x45: return 0x12; case 0x46: return 0x21;
            case 0x47: return 0x22; case 0x48: return 0x23; case 0x49: return 0x17;
            case 0x4A: return 0x24; case 0x4B: return 0x25; case 0x4C: return 0x26;
            case 0x4D: return 0x32; case 0x4E: return 0x31; case 0x4F: return 0x18;
            case 0x50: return 0x19; case 0x51: return 0x10; case 0x52: return 0x13;
            case 0x53: return 0x1F; case 0x54: return 0x14; case 0x55: return 0x16;
            case 0x56: return 0x2F; case 0x57: return 0x11; case 0x58: return 0x2D;
            case 0x59: return 0x15; case 0x5A: return 0x2C;
            default: return 0x00;
        }
    }
    public static IntPtr PackLParam(ushort scan, bool keyup, bool extended) {
        uint l = (uint)(scan & 0xFF);
        if (extended) l |= 0x01000000;       // bit 24: extended
        if (keyup) l |= 0xC0000000;          // bit 30: previous state, bit 31: transition(up)
        if (!keyup && false) l |= 0x40000000; // down 时 previous=0（省略即可）
        return new IntPtr((long)l);
    }
    public static IntPtr PackCursorLParam(int x, int y) {
        return new IntPtr((long)((y & 0xFFFF) << 16 | (x & 0xFFFF)));
    }
    public static void PostKey(IntPtr h, ushort vk, bool down, bool extended) {
        IntPtr w = new IntPtr((long)vk);
        IntPtr l = PackLParam(Scan(vk), !down, extended);
        PostMessage(h, down ? WM_KEYDOWN : WM_KEYUP, w, l);
    }
    public static void CloseIme(IntPtr hWnd) {
        IntPtr ctx = ImmGetContext(hWnd);
        if (ctx != IntPtr.Zero) { ImmSetOpenStatus(ctx, false); ImmReleaseContext(hWnd, ctx); }
    }
}
"@

function Get-Cfg {
    $ini = Join-Path $DataDir "Today CN.ini"
    $prev = $null
    if (Test-Path $ini) {
        foreach ($l in Get-Content $ini) {
            if ($l -match '^\s*previous\s*=\s*(\S+)') { $prev = $matches[1] }
        }
    }
    $sc = Get-ChildItem (Join-Path $DataDir "launch-*.json") -ErrorAction SilentlyContinue | Select-Object -First 1
    return @{ Prev = $prev; Sidecar = if ($sc) { $sc.FullName } else { $null } }
}

function Start-Today([string[]]$Extra) {
    # 杀残留 → 启动 → 轮询取 hwnd → 立即离屏定位（不激活、不置顶、保持 WS_VISIBLE 以维持渲染）
    Get-Process todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Milliseconds 800
    # 纪律（M0 强令，2026-12-17）：T-1 验证期间严禁任何前台窗口。
    # 唯一合法启动方式 = 应用原生 --screenshot 无头模式（零窗口）；如确需交互注入，
    # 统一经 PostMessage 离屏窗口（窗口立即 SetWindowPos 到 -32000,-32000，不激活、不置顶）。
    # 严禁 WindowStyle Normal / SetForegroundWindow / TOPMOST / SW_RESTORE。
    $p = Start-Process -FilePath $Exe -ArgumentList $Extra -PassThru -WindowStyle Hidden
    $h = [IntPtr]::Zero
    $deadline = (Get-Date).AddSeconds(15)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 80
        $p.Refresh()
        if ($p.MainWindowHandle -ne 0) { $h = $p.MainWindowHandle; break }
        if ($p.HasExited) { break }
    }
    if ($h -eq [IntPtr]::Zero) {
        # 绝不回退 Normal 启动（会弹窗）。Hidden 拿不到句柄时直接终止本轮注入，
        # 由调用方（--screenshot 无头路径）兜底取证。
        Get-Process todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
        Write-Host "NO_HWND_ABORT (禁止 Normal 兜底启动)"
        return [IntPtr]::Zero
    }
    # 立即移出所有屏幕：不激活(SWP_NOACTIVATE)、不置顶(HWND_BOTTOM)、保持尺寸并 ShowWindow 保持可见位
    [W]::SetWindowPos($h, [W]::HWND_BOTTOM, $OFFSCREEN, $OFFSCREEN, 0, 0,
        [W]::SWP_NOSIZE -bor [W]::SWP_NOACTIVATE -bor [W]::SWP_NOZORDER -bor [W]::SWP_SHOWWINDOW) | Out-Null
    Start-Sleep -Milliseconds 600
    return $h
}

function Get-TodayHwnd {
    $p = Get-Process todaycn -ErrorAction Stop | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    return $p.MainWindowHandle
}

function Click-At([IntPtr]$h, [int]$cx, [int]$cy) {
    # PostMessage 鼠标：lParam=(y<<16|x)，先 move 再 down/up；全程无真实光标移动、无前台要求
    $l = [W]::PackCursorLParam($cx, $cy)
    [W]::PostMessage($h, [W]::WM_MOUSEMOVE, [IntPtr]::Zero, $l) | Out-Null
    Start-Sleep -Milliseconds 60
    [W]::PostMessage($h, [W]::WM_LBUTTONDOWN, [IntPtr]::new([W]::MK_LBUTTON), $l) | Out-Null
    Start-Sleep -Milliseconds 60
    [W]::PostMessage($h, [W]::WM_LBUTTONUP, [IntPtr]::Zero, $l) | Out-Null
    Start-Sleep -Milliseconds 300
}

function Type-Text([IntPtr]$h, [string]$s) {
    [W]::CloseIme($h)
    Start-Sleep -Milliseconds 120
    foreach ($c in $s.ToCharArray()) {
        $u = [uint16]$c
        if ($c -ge 'a' -and $c -le 'z') {
            $vk = [uint16](0x41 + ($c - 'a'))
            [W]::PostKey($h, $vk, $true, $false); [W]::PostKey($h, $vk, $false, $false)
        } elseif ($c -ge 'A' -and $c -le 'Z') {
            $vk2 = [uint16](0x41 + ($c - 'A'))
            [W]::PostKey($h, 0x10, $true, $false)
            [W]::PostKey($h, $vk2, $true, $false); [W]::PostKey($h, $vk2, $false, $false)
            [W]::PostKey($h, 0x10, $false, $false)
        } elseif ($c -ge '0' -and $c -le '9') {
            $vk3 = [uint16](0x30 + ($c - '0'))
            [W]::PostKey($h, $vk3, $true, $false); [W]::PostKey($h, $vk3, $false, $false)
        } elseif ($c -eq ' ') {
            [W]::PostKey($h, [W]::VK_SPACE, $true, $false); [W]::PostKey($h, [W]::VK_SPACE, $false, $false)
        } else {
            # 非 ASCII 直接 WM_CHAR 文本通道（egui 收 ReceivedCharacter）
            [W]::PostMessage($h, [W]::WM_CHAR, [IntPtr]::new($u), [IntPtr]::Zero) | Out-Null
        }
        Start-Sleep -Milliseconds 14
    }
}

function Press-Return([IntPtr]$h, [bool]$shift) {
    [W]::CloseIme($h)
    Start-Sleep -Milliseconds 120
    if ($shift) { [W]::PostKey($h, [W]::VK_SHIFT, $true, $false) }
    [W]::PostKey($h, [W]::VK_RETURN, $true, $false)
    [W]::PostKey($h, [W]::VK_RETURN, $false, $false)
    if ($shift) { [W]::PostKey($h, [W]::VK_SHIFT, $false, $false) }
    Start-Sleep -Milliseconds 200
}

function Cap-Window([IntPtr]$h, [string]$Out) {
    # PrintWindow 离屏捕获（PW_RENDERFULLCONTENT）：窗口在屏幕外也能拿到 GL 帧
    $r = New-Object W+RECT; [W]::GetWindowRect($h, [ref]$r) | Out-Null
    $w = $r.R - $r.L; $ht = $r.B - $r.T
    $bmp = New-Object System.Drawing.Bitmap($w, $ht)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $hdc = $g.GetHdc()
    $ok = [W]::PrintWindow($h, $hdc, 2)
    $g.ReleaseHdc($hdc)
    $g.Dispose()
    if (-not $ok) { Write-Host "PRINTWINDOW_FAIL" }
    $bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    return @($w, $ht)
}

function Close-Today([IntPtr]$h) {
    [W]::PostMessage($h, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null  # WM_CLOSE
    Start-Sleep -Seconds 2
    Get-Process todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Milliseconds 800
}

function Dump-Sidecar([string]$Tag) {
    $cfg = Get-Cfg
    if (-not $cfg.Sidecar) { Write-Host "$Tag SIDECAR=NONE"; return $null }
    $json = Get-Content $cfg.Sidecar -Raw -Encoding UTF8
    $obj = $json | ConvertFrom-Json
    $draft = if ($null -ne $obj.draft) { $obj.draft } else { "(absent)" }
    $msgs = @($obj.messages).Count
    $lastMsg = if ($msgs -gt 0) { (@($obj.messages))[$msgs-1].text } else { "" }
    $out = "$VDir\sidecar_$Tag.json"
    Set-Content -Path $out -Value $json -Encoding UTF8
    Write-Host "$Tag SIDECAR=$($cfg.Sidecar | Split-Path -Leaf) draft=$draft msgs=$msgs lastMsg=[$lastMsg]"
    return @{ Draft = $draft; Msgs = $msgs; LastMsg = $lastMsg; File = $cfg.Sidecar }
}

switch ($Phase) {
"baseline" {
    # 干净数据目录 + 应用原生无头 --screenshot（零窗口）
    Remove-Item $Iso -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
    Get-Process todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Milliseconds 600
    $p = Start-Process -FilePath $Exe -ArgumentList @("--screenshot", "`"$VDir\b0_baseline.png`"") -PassThru -WindowStyle Hidden
    Start-Sleep -Seconds 6
    if (Get-Process todaycn -ErrorAction SilentlyContinue) {
        Wait-Process -Id $p.Id -Timeout 30 -ErrorAction SilentlyContinue
    }
    $cfg = Get-Cfg
    Write-Host "BASELINE sidecar=$($cfg.Sidecar) png=$(Test-Path "$VDir\b0_baseline.png")"
}

"type1" {
    # 离屏交互：点击输入框 → 输入 line one → Shift+Enter → line two → 不发送，关闭
    $h = Start-Today ""
    $cr = New-Object W+RECT; [W]::GetClientRect($h, [ref]$cr) | Out-Null
    $sw = $cr.R - $cr.L; $sh = $cr.B - $cr.T
    Write-Host "TYPE1 client=$sw x $sh hwnd=$h"
    $sx = $sw / 1195.0
    Click-At $h ([int](30*$sx)) ([int](300*$sx))
    Start-Sleep -Milliseconds 400
    Click-At $h ([int](190*$sx)) ([int](756*$sx))
    Type-Text $h "line one"
    Press-Return $h $true            # Shift+Enter → 换行
    Type-Text $h "line two of the draft"
    Start-Sleep -Milliseconds 500
    Cap-Window $h "$VDir\t1_probe_after_typing.png" | Out-Null
    Start-Sleep -Seconds 4          # 等 30 帧草稿同步落盘
    Cap-Window $h "$VDir\t1_after_shiftenter.png" | Out-Null
    $s = Dump-Sidecar "t1_before_relaunch"
    Close-Today $h
}

"relaunch1" {
    # 离屏重开 → 草稿应恢复；PrintWindow 截图 + sidecar 比对
    $h = Start-Today ""
    Start-Sleep -Seconds 2
    Cap-Window $h "$VDir\t2_after_relaunch_restored.png" | Out-Null
    $s = Dump-Sidecar "t2_after_relaunch"
    Close-Today $h
}

"send4" {
    # 恢复后点击输入框 → Enter 发送 → 气泡多行、草稿清空
    $h = Start-Today ""
    $cr = New-Object W+RECT; [W]::GetClientRect($h, [ref]$cr) | Out-Null
    $sw = $cr.R - $cr.L; $sx = $sw / 1195.0
    Click-At $h ([int](30*$sx)) ([int](300*$sx))
    Start-Sleep -Milliseconds 400
    Click-At $h ([int](190*$sx)) ([int](756*$sx))
    Start-Sleep -Milliseconds 500
    Press-Return $h $false            # 纯 Enter → 发送
    Start-Sleep -Seconds 4
    Cap-Window $h "$VDir\t3_after_enter_sent.png" | Out-Null
    $s = Dump-Sidecar "t3_after_send"
    Close-Today $h
}

"relaunch2" {
    # 发送成功后重开 → 输入框应为空
    $h = Start-Today ""
    Start-Sleep -Seconds 2
    Cap-Window $h "$VDir\t4_after_send_relaunch_empty.png" | Out-Null
    $s = Dump-Sidecar "t4_after_send_relaunch"
    Close-Today $h
}

"compat" {
    # 旧版 sidecar（无 draft 字段）→ 不 panic、草稿空、默认回落
    $cfg = Get-Cfg
    $old = '{"settings":{"base_url":"https://api.openai.com/v1","api_key":"","model":"gpt-4o-mini","profile_name":"我","agent_name":"Shawn"},"messages":[{"from":"Agent","text":"旧版消息"}],"tasks":[],"memories":[],"profile_about":"","diary":[],"window":{"inner_size":[1195.0,799.0],"outer_pos":null}}'
    if ($cfg.Sidecar) { Set-Content -Path $cfg.Sidecar -Value $old -Encoding UTF8 }
    $h = Start-Today ""
    Start-Sleep -Seconds 2
    Cap-Window $h "$VDir\t5_old_sidecar_compat.png" | Out-Null
    $s = Dump-Sidecar "t5_old_sidecar"
    Close-Today $h
}

"closeall" {
    Get-Process todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
    Write-Host "CLOSED"
}

default {
    Write-Host "Usage: -Phase baseline|type1|relaunch1|send4|relaunch2|compat|closeall"
}
}
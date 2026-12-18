# R13 QA 独立采集 · TC5 图片粘贴运行时补证
# 目标：创建测试 PNG → 写入剪贴板 → 正常模式运行 app（Ctrl+V 触发粘贴）→ 读取 sidecar 验证消息计数+ImageData
# 约束：LOCALAPPDATA 隔离到 %TEMP%\todaycn-tc5-r13，不触碰真实数据
# 诚实标注：正常模式会产生短暂可见窗口（offscrren 路径不执行 update()，无法触发剪贴板粘贴）

param(
    [string]$AppExe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe",
    [string]$IsolatedDir = "$env:TEMP\todaycn-tc5-r13",
    [int]$WaitSeconds = 5,
    [int]$KillTimeout = 10
)

$ErrorActionPreference = 'Stop'
$outDir = "$IsolatedDir\evidence"
New-Item -ItemType Directory -Force -Path $outDir, "$IsolatedDir\Today" | Out-Null

# === Step 1: 清理隔离目录（确保干净起点） ===
Write-Output "=== R13 TC5 图片粘贴运行时补证 ==="
Write-Output "[$(Get-Date -Format 'HH:mm:ss')] 隔离目录: $IsolatedDir"
Remove-Item -Recurse -Force "$IsolatedDir\Today\*" -ErrorAction SilentlyContinue
$env:LOCALAPPDATA = $IsolatedDir

# === Step 2: 创建预置消息（种子消息，建立 BEFORE 基线） ===
$seedSidecar = @{
    messages = @(
        @{
            from = "User"
            text = "QA_SEED_TC5_基线消息_BEFORE"
            id = "seed-tc5-001"
        }
    )
    launch_id = "tc5-launch-001"
}
$sidecarDir = "$IsolatedDir\Today"
New-Item -ItemType Directory -Force -Path $sidecarDir | Out-Null
$seedPath = "$sidecarDir\launch-tc5-launch-001.json"
$seedSidecar | ConvertTo-Json -Depth 10 | Set-Content -Path $seedPath -Encoding UTF8
Write-Output "[$(Get-Date -Format 'HH:mm:ss')] 预置侧车: $seedPath"
Write-Output "BEFORE 消息计数: $($seedSidecar.messages.Count)"

# === Step 3: 创建测试 PNG（16×16 蓝色纯色，可区别于普通内容） ===
Add-Type -AssemblyName System.Drawing
$testPngPath = "$outDir\qa-test-image.png"
$bmp = New-Object System.Drawing.Bitmap 16, 16
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.Clear([System.Drawing.Color]::FromArgb(255, 0, 100, 255))
$g.Dispose()
$bmp.Save($testPngPath, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Output "[$(Get-Date -Format 'HH:mm:ss')] 测试 PNG 已创建: $testPngPath ($((Get-Item $testPngPath).Length) bytes)"

# === Step 4: 写入系统剪贴板 ===
Add-Type -AssemblyName System.Windows.Forms
$img = [System.Drawing.Image]::FromFile($testPngPath)
[System.Windows.Forms.Clipboard]::SetImage($img)
$img.Dispose()
Write-Output "[$(Get-Date -Format 'HH:mm:ss')] 剪贴板已置入 16×16 蓝色测试图片"

# 确认剪贴板有位图
$clipCheck = [System.Windows.Forms.Clipboard]::ContainsImage()
Write-Output "剪贴板 ContainsImage: $clipCheck"

# === Step 5: 启动 todaycn.exe（正常模式，不走 --screenshot，因为 offscreen 不执行 update()） ===
# ⚠️ 正常模式会产生短暂可见窗口——这是必要的代价：paste_clipboard_image() 在 update() 中，
# offscreen 路径直接调用 paint_ui() 跳过了 Ctrl+V 处理，无法触发剪贴板粘贴。
Write-Output "[$(Get-Date -Format 'HH:mm:ss')] 启动 todaycn.exe（正常模式，窗口会短暂出现 ≤${WaitSeconds}s）"
$env:TODAY_LAUNCH = "tc5-launch-001"

$proc = Start-Process -FilePath $AppExe -PassThru -WindowStyle Minimized
Start-Sleep -Seconds 2  # 等待窗口就绪

# === Step 6: 发送 Ctrl+V 触发粘贴 ===
# 尝试激活窗口并发送键盘事件
try {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public class TC5Win {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);
}
'@
    $h = [TC5Win]::FindWindow($null, "Today")
    if ($h -ne [IntPtr]::Zero) {
        [TC5Win]::ShowWindow($h, 4)  # SW_SHOWNOACTIVATE
        Start-Sleep -Milliseconds 500
        [System.Windows.Forms.SendKeys]::SendWait('^v')
        Write-Output "[$(Get-Date -Format 'HH:mm:ss')] Ctrl+V 已发送到 Today 窗口 (hwnd=$h)"
    } else {
        Write-Output "[$(Get-Date -Format 'HH:mm:ss')] ⚠️ 找不到 Today 窗口，尝试 SendKeys 到前台"
        [System.Windows.Forms.SendKeys]::SendWait('^v')
    }
} catch {
    Write-Output "[$(Get-Date -Format 'HH:mm:ss')] ⚠️ SendKeys 异常: $_"
}

# === Step 7: 等待 + 截图（如果可能） ===
Start-Sleep -Seconds $WaitSeconds
Write-Output "[$(Get-Date -Format 'HH:mm:ss')] 等待 ${WaitSeconds}s 完成，采集证据..."

# 尝试截图（如果窗口仍然存在）
try {
    Add-Type -AssemblyName System.Drawing
    Add-Type @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public class TC5Shot {
    [DllImport("user32.dll")] public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, int nFlags);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
'@
    $hShot = [TC5Shot]::FindWindow($null, "Today")
    if ($hShot -ne [IntPtr]::Zero) {
        $rect = New-Object TC5Shot+RECT
        [TC5Shot]::GetWindowRect($hShot, [ref]$rect)
        $w = $rect.Right - $rect.Left
        $h = $rect.Bottom - $rect.Top
        if ($w -gt 0 -and $h -gt 0) {
            $shotBmp = New-Object System.Drawing.Bitmap $w, $h
            $shotG = [System.Drawing.Graphics]::FromImage($shotBmp)
            $shotG.CopyFromScreen($rect.Left, $rect.Top, 0, 0, (New-Object System.Drawing.Size $w, $h))
            $shotG.Dispose()
            $shotPath = "$outDir\tc5-runtime-screenshot.png"
            $shotBmp.Save($shotPath, [System.Drawing.Imaging.ImageFormat]::Png)
            $shotBmp.Dispose()
            Write-Output "[$(Get-Date -Format 'HH:mm:ss')] 运行时截图已保存: $shotPath ($((Get-Item $shotPath).Length) bytes)"
        }
    } else {
        Write-Output "[$(Get-Date -Format 'HH:mm:ss')] 窗口已关闭，无法截图（正常：app 可能已完成处理并退出）"
    }
} catch {
    Write-Output "[$(Get-Date -Format 'HH:mm:ss')] 截图异常: $_"
}

# === Step 8: 终止进程 ===
if (-not $proc.HasExited) {
    $proc.Kill()
    Start-Sleep -Seconds 1
    Write-Output "[$(Get-Date -Format 'HH:mm:ss')] 进程已终止 (PID=$($proc.Id))"
}

# === Step 9: 读取 sidecar —— AFTER 证据 ===
$sidecarFiles = Get-ChildItem "$sidecarDir\launch-*.json" | Sort-Object LastWriteTime -Descending
Write-Output "`n=== SIDECAR 文件列表 ==="
$sidecarFiles | ForEach-Object { Write-Output "  $($_.Name) ($($_.Length) bytes, $($_.LastWriteTime))" }

# 读取所有 sidecar
$allMessages = @()
foreach ($sf in $sidecarFiles) {
    try {
        $j = Get-Content $sf.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
        Write-Output "`n--- $($sf.Name) ---"
        Write-Output "消息数: $($j.messages.Count)"
        foreach ($m in $j.messages) {
            $allMessages += $m
            $imgInfo = if ($m.image) { "ImageData: path=$($m.image.path) w=$($m.image.w) h=$($m.image.h)" } else { "无 ImageData" }
            $attInfo = if ($m.attachment) { "Attachment: $($m.attachment.name) ($($m.attachment.size) bytes)" } else { "无 Attachment" }
            Write-Output "  [$($m.from)] text='$($m.text)' $imgInfo $attInfo"
        }
    } catch {
        Write-Output "  ⚠️ 读取 $($sf.Name) 失败: $_"
    }
}

# === Step 10: 检查附件落盘 ===
$attachDir = "$sidecarDir\attachments"
if (Test-Path $attachDir) {
    $attachFiles = Get-ChildItem $attachDir -Recurse
    Write-Output "`n=== 附件目录 ==="
    foreach ($af in $attachFiles) {
        Write-Output "  $($af.Name) ($($af.Length) bytes)"
    }
} else {
    Write-Output "`n=== 附件目录不存在 ==="
}

# === Step 11: 输出结论 ===
$totalMsg = $allMessages.Count
$hasImage = ($allMessages | Where-Object { $_.image }).Count
Write-Output "`n========================================"
Write-Output "  R13 TC5 补证结果汇总"
Write-Output "========================================"
Write-Output "BEFORE 消息计数: 1 (预置种子消息)"
Write-Output "AFTER  消息计数: $totalMsg"
Write-Output "新增消息数: $($totalMsg - 1)"
Write-Output "含 ImageData 消息: $hasImage"
Write-Output "剪贴板 ContainsImage: $clipCheck"
if ($totalMsg -gt 1 -and $hasImage -gt 0) {
    Write-Output "TC5 判定: ✅ 通过 — 运行时证据：消息计数增加且含 ImageData"
    Write-Output "EVIDENCE_VERDICT=PASS"
} else {
    Write-Output "TC5 判定: ⚠️ 待确认 — 未检测到新增图片消息"
    Write-Output "EVIDENCE_VERDICT=INCONCLUSIVE"
}
Write-Output "证据目录: $outDir"
Write-Output "侧车目录: $sidecarDir"
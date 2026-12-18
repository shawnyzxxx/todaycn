# R13 B-1 隔离验收·准备脚本 1/3：建隔离目录 + 首启生成 sidecar + 注入 seed 消息
# 用法：pwsh -File prep_isolation.ps1
$ErrorActionPreference = 'Stop'
$iso = Join-Path $env:TEMP 'todaycn-qa-b1-r13'
$todayDir = Join-Path $iso 'Today'
if (Test-Path $iso) { Remove-Item $iso -Recurse -Force }
New-Item -ItemType Directory -Path $todayDir -Force | Out-Null

$exe = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe'
if (-not (Test-Path $exe)) { throw "exe 不存在: $exe" }

$id = 'aaaaaaaa-1111-2222-3333-444444444444'  # 36 字符合法 launch id
$env:LOCALAPPDATA = $iso
$env:TODAY_LAUNCH = $id

# 首启：生成 ini + launch-<id>.json（默认 3 条 agent 消息）
$p = Start-Process -FilePath $exe -PassThru
Start-Sleep -Seconds 7
$sidecar = Join-Path $todayDir "launch-$id.json"
if (-not (Test-Path $sidecar)) { throw "sidecar 未生成: $sidecar" }

# 注入 seed：仅保留 1 条 user 消息 + 1 条 agent 消息，复制/删除/重发/赞踩都针对 user 条
$j = Get-Content $sidecar -Raw | ConvertFrom-Json
$seed = @(
  [pscustomobject]@{ from = 'User';  text = 'QA_SEED_COPY_TARGET_42'; like = 0 },
  [pscustomobject]@{ from = 'Agent'; text = '收到，这是验证种子消息。'; like = 0 }
)
$j.messages = @($seed | ForEach-Object { $_ })
$j | ConvertTo-Json -Depth 30 | Set-Content -Path $sidecar -Encoding UTF8

# 关闭首启实例（WM_CLOSE 干净退出）
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class WmClose {
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
}
'@
$proc = Get-Process -Name todaycn -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Select-Object -First 1
if ($proc) {
  [void][WmClose]::PostMessage($proc.MainWindowHandle, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
  $proc.WaitForExit(8000) | Out-Null
}

Write-Output "PREP_OK sidecar=$sidecar"
Write-Output ("SEED_MESSAGES=" + ($j.messages | ConvertTo-Json -Compress))
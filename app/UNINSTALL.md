# xuezhimiao 卸载 / 清理说明

> TASK-08（D6）验收标准 4 交付物，R15 撰写，2026-12-17 签字核对。
> 本文回答一个问题：把应用**干净地**从本机移除，需要动哪些东西、按什么顺序。

## 清理范围清单

本应用（`xuezhimiao`，Rust/eframe 重建版）在本机留下的痕迹共四类：

| # | 位置 | 内容 | 是否必须清理 |
|---|---|---|---|
| 1 | exe 文件 | `app\target\release\xuezhimiao.exe`（及 `release-archive\` 归档） | 是 |
| 2 | 数据目录 | `%LOCALAPPDATA%\Today\`（launch-*.json / sessions.json / Today CN.ini） | 是（含用户数据与 API key，敏感） |
| 3 | 桌面快捷方式 | `C:\Users\28446\Desktop\靴芝喵.lnk` | 是（如存在） |
| 4 | 原版 Today CN 目录 | `%LOCALAPPDATA%\Programs\Today CN\`、`%LOCALAPPDATA%\today-desktop-cn-updater\` 等 | **否**——这是原版 Electron 应用的安装目录，与重建版无关，清理时会误伤原版，一律不动 |

> **重要区分**：桌面还有 `Today.lnk` 指向 `%LOCALAPPDATA%\Programs\Today CN\TodayCN.exe`（原版），不是本应用，**不要删**。本应用对应的是 `靴芝喵.lnk`。

## 完整卸载步骤（PowerShell）

### 第 1 步：结束进程

```powershell
Get-Process xuezhimiao -ErrorAction SilentlyContinue | Stop-Process -Force
```

### 第 2 步：删除桌面快捷方式（如存在）

```powershell
$lnk = "$env:USERPROFILE\Desktop\靴芝喵.lnk"
if (Test-Path $lnk) { Remove-Item $lnk -Force }
# 验证：不应再有指向重建版 exe 的快捷方式
Get-ChildItem "$env:USERPROFILE\Desktop" -Filter "*.lnk" |
  Where-Object { $_.Name -match '私人版|xuezhimiao' }   # 应无输出
```

### 第 3 步：删除 exe 与归档

```powershell
$app = 'C:\Users\28446\Documents\Craft Anything\xuezhimiao\app'
Remove-Item "$app\target\release\xuezhimiao.exe" -Force
Remove-Item "$env:USERPROFILE\..\Documents\Craft Anything\xuezhimiao\release-archive" -Recurse -Force -ErrorAction SilentlyContinue
# 注意：release-archive 含回滚基线与数据备份，清前务必确认不再需要
```

### 第 4 步：删除数据目录（含 API key，最后删）

```powershell
$data = "$env:LOCALAPPDATA\Today"
# 可选：先备份一份再删（见 ROLLBACK.md 第 2 节备份命令）
Remove-Item $data -Recurse -Force
# 验证
Test-Path $data   # 应为 False
```

> 若原版 Today 仍在用 `%LOCALAPPDATA%\Today\` 引申目录而需保留，可将清理收窄为本应用文件：
> `launch-*.json`、`sessions.json`、`Today CN.ini`、`Today CN.ini.bak`。

### 第 5 步：验证清理结果

```powershell
# 1) 进程无残留
Get-Process xuezhimiao -ErrorAction SilentlyContinue          # 无
# 2) 快捷方式无残留
Test-Path "$env:USERPROFILE\Desktop\靴芝喵.lnk"       # False
# 3) exe 无残留
Test-Path 'C:\Users\28446\Documents\Craft Anything\xuezhimiao\app\target\release\xuezhimiao.exe'  # False
# 4) 数据目录无残留（若选择了全删）
Test-Path "$env:LOCALAPPDATA\Today"                          # False
```

## 说明

- 本应用**不写注册表**（无 Run 键、无 CLSID）、**不装服务**、**不写系统目录**（除 LOCALAPPDATA 外零系统足迹），因此第 1~4 步已覆盖全部痕迹。
- 卸载是可逆操作：步骤 4 前保留数据备份即可随时还原（步骤与方法见 `ROLLBACK.md`）。
- 交叉验证（R15 实查 2026-12-17）：桌面快捷方式目录中仅 `Today.lnk`（原版）与 `靴芝喵.lnk`（本应用）存在，无其他 xuezhimiao 相关 `.lnk`；`%LOCALAPPDATA%` 下 `Today*` 目录 4 个（Today / today-desktop-cn-updater / TodaySetup / TodayStartupFunnel-cn），其中后 3 个属原版组件，不在清理范围。
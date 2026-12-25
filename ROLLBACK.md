# D6 部署与回滚方案（R15 DevOps 签字附档）

> 本文为 TASK-08（D6 部署与回滚）验收标准 2/4 的交付文档，由 R15 独立撰写并在 G5 轮签字时核对。
> 交付池：`C:\Users\28446\Documents\Craft Anything\xuezhimiao\TASKS.md`（附录 A/B/C）
> 签字时间：2026-12-17　签字人：R15（DevOps，D6 否决权）

## 0. 部署模型（本方案的前提）

- 应用为**单文件分发**：`xuezhimiao.exe`（release 构建，PE Subsystem=2 无控制台，Import 表仅系统 DLL → 静态依赖、免安装）。
- 部署 = 将 `xuezhimiao.exe` 放至目标位置（当前为桌面快捷方式指向的 `app\target\release\xuezhimiao.exe`）并运行。
- 数据目录 = `%LOCALAPPDATA%\Today\`（单用户、无注册表写入、无服务）。
- 版本追溯 = `release-archive\` 目录 + SHA256 哈希（无 git 仓库，文件级归档即版本管理）。

## 1. 上一版 exe 备份位置（约定）

每次发布新版本**之前**，把将退役的 exe 复制到归档目录并带日期 + 哈希前缀命名：

```
release-archive\xuezhimiao-YYYYMMDD-<SHA256前8位>.exe
```

E-081 基线（2026-12-17 已落盘）：

| 项 | 值 |
|---|---|
| 归档路径 | `C:\Users\28446\Documents\Craft Anything\xuezhimiao\release-archive\xuezhimiao-20261217-AF1E0A37.exe` |
| SHA256 | `AF1E0A37565044E9F6B0C2C56FEE300CCD5350735D051AE51D90E3C347E1291B` |
| 字节数 | 16,162,909 |
| 对应产物 | `app\target\release\xuezhimiao.exe`（2026-12-17 14:44:22，D4 签发的可发布基线） |

> 注：TASK-03/04/06/11 及 B-1 各代 exe 的 SHA256 在 TASKS.md 附录 A/C 中逐条留痕（E-019/E-029/E-074 等），任何一代均可从证据链追溯。

## 2. 数据目录备份方式

数据目录为 `%LOCALAPPDATA%\Today\`，包含：

- `launch-<id>.json` —— 会话历史（消息/任务/记忆/日记/点赞重发等，store.rs sidecar）
- `sessions.json` —— 多会话索引
- `Today CN.ini` —— 设置（含用户自填的 API base_url/key/model，**敏感**）

备份命令（PowerShell，推荐部署变更前后各执行一次）：

```powershell
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = "release-archive\data-backup-$stamp"
New-Item -ItemType Directory -Path $backup -Force
Copy-Item "$env:LOCALAPPDATA\Today\*" $backup -Recurse -Force
# 校验备份完整
(Get-ChildItem "$env:LOCALAPPDATA\Today" -File -Recurse).Count
(Get-ChildItem $backup -File -Recurse).Count
```

备份后对新目录逐文件比对 SHA256 视为校验完成（推荐）。

## 3. 三步恢复步骤（回滚）

> 适用：新版本出现导致无法启动 / 数据读写异常 / 用户要求退回。恢复期间应用不可用约 1 分钟。

**第 1 步：停止运行中的应用**

```powershell
Get-Process xuezhimiao -ErrorAction SilentlyContinue | Stop-Process -Force
```

**第 2 步：还原上一版 exe**

```powershell
# 从归档取回上一版（示例取 E-081 基线；实际按需选对应归档文件）
Copy-Item "release-archive\xuezhimiao-20261217-AF1E0A37.exe" "app\target\release\xuezhimiao.exe" -Force
Get-FileHash "app\target\release\xuezhimiao.exe" -Algorithm SHA256
# 核对 SHA256 与归档一致后再继续
```

**第 3 步：还原数据目录（仅当需要回退数据时）**

```powershell
# 退回之前备份的数据（注意会覆盖当前数据，先确认）
Copy-Item "release-archive\data-backup-<stamp>\*" "$env:LOCALAPPDATA\Today\" -Recurse -Force
```

**验证**：启动 `xuezhimiao.exe` → 桌面出现主窗口（或 `--screenshot` 离屏出图 exit=0）→ 会话历史可读 → `%LOCALAPPDATA%\Today\` 内文件与备份一致。三项通过即回滚成功。

## 4. 部署/回滚否决权说明

- 部署可行性签字权归属 R15（DevOps）；R15 与 SRE 共同拥有 D6 部署与回滚否决权。
- 上述三步未全部执行前，不得声称"已回滚"；任何回滚动作必须在 TASKS.md 附录 A 追加记录（时间/原因/恢复到的 SHA256/证据）。

## 5. 相关验收证据

| 验收项 | 证据 |
|---|---|
| 1 打包产物可独立运行 | E-082（干净目录运行：仅 exe、双哈希一致、进程存活采样、零窗口 20/20、exit=0、出图 191811B/1195×799） |
| 2 回滚方案 | 本文档 + E-081（上一版 exe 归档基线） |
| 3 无黑框 | E-083（PE Subsystem=2 + main.rs L6 `windows_subsystem` + 运行窗口枚举） |
| 4 卸载/清理路径 | `app\UNINSTALL.md`（E-084） |
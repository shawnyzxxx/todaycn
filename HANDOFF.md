# HANDOFF — 靴芝喵桌面应用

> **这是自包含交接文档。** 接手方看不到上一轮的对话，所有需要的信息都在这里。
> 首次生成：2026-12-11 14:20　｜　**TASK-10 R22 定稿更新：2026-12-17**　｜　最后构建：2026-12-17 15:00（EXIT=0，0 warning，E-061/E-074）

---

## 一、这是什么

原程序 `TodayCN.exe` 是一个 Electron 商业桌面应用（AI 陪伴助手，带聊天、定时任务、记忆、日记）。本项目是它的**私人重建版**：

- **Rust + eframe/egui 0.28** 原生 Windows 桌面应用
- **数据全部留在本机**（不联网存数据）
- **模型接第三方 OpenAI 兼容 API**（用户自填 base_url / key / model）
- **视觉语言：Apple HIG**（浅色分层、systemBlue、柔和圆角、克制阴影）——注意：**不是**像素级复刻原版

原程序的逆向文档在 `app/MECHANICS.md`（53KB）和 `app/mechanics.json`，是理解原版行为的唯一权威来源。
原版按钮/组件功能映射在 `app/orig-ui-function-map.md`（E-028，41 组件对照），原版技术架构解析在 `app/orig-architecture.md`（E-046~E-056），当前版与原版 UI 差距审计在 `app/ui-gap-audit.md`（E-060）。

---

## 二、环境与路径

| 项 | 值 |
|---|---|
| 项目根 | `C:\Users\28446\Documents\Craft Anything\xuezhimiao` |
| 源码 | `app\src\` |
| 产物 | `app\target\release\xuezhimiao.exe`（16,162,909 bytes，2026-12-17 14:44:22，SHA256=AF1E0A37…1291B，E-074/E-081） |
| 回滚归档 | `release-archive\xuezhimiao-20261217-AF1E0A37.exe`（与当前产物同哈希，E-081） |
| 数据目录 | `%LOCALAPPDATA%\Today\`（INI 设置 + launch-*.json 会话内容 + sessions.json 多会话） |
| 桌面快捷方式 | `C:\Users\28446\Desktop\靴芝喵.lnk` |
| 回滚文档 | `ROLLBACK.md`（交付池同级，E-084） |
| 卸载文档 | `app\UNINSTALL.md`（E-084） |

**工具链（都是硬约束，改了就编不过）**

- cargo 必须用**全路径**：`C:\Users\28446\.cargo\bin\cargo.exe`
  - 不要用 `set PATH=...&cargo build`——继承的 PATH 太长会报 "command line too long"
- 链接器是**外部 MinGW**：`C:\mingw64winlibs\mingw64\bin`，由 `app\.cargo\config.toml` 的 `[target.x86_64-pc-windows-gnu]` 与 `[env] PATH` 固定
  - **不要删这个目录，不要动 config.toml 那几项**。rust-mingw 自带的 MinGW 缺 `as.exe`/`cc1.exe`，重装组件修不好
- `crtbegin.o` / `crtend.o` 是手写的 20 字节空 COFF 对象，在工具链 self-contained 目录里，**别清理**
- crates 走清华 tuna sparse index（config.toml 已配）；GitHub 不可达，取 release 用 `mirror.nju.edu.cn`
- 控制台是 **GBK**：命令输出要写文件再读，不要直接看 stdout

---

## 三、现状：已完成（含 G4 补充轮 / TASK-11 / B-1）

| 功能 | 状态 | 实现位置 |
|---|---|---|
| 三栏 UI（会话栏 / 内容区 / 顶部 tab） | ✅ | `main.rs` paint_ui()（L1588，C2 共享绘制） |
| 四个页面：任务 / 记忆 / 日记 / profile | ✅ | `tasks_panel` / `memory_panel` / `diary_panel` / `profile_panel` |
| 任务卡 + 开关 + 「每天 HH:MM」 | ✅ | `tasks_panel` + `switch()` |
| **真实调度器** | ✅ | `tick_schedule()`，每 30 帧跑，本地时间触发，`last_fired` 按天去重，重启补跑 |
| 日记（一天一篇，同日覆盖，date 倒序） | ✅ | `diary_panel` + `DiaryEntry` |
| 记忆增删 | ✅ | `memory_panel` |
| **多会话**（新建/切换/改名/删除，各自独立历史） | ✅ | `sessions.rs` + `sessions_ui()`；D4 逐项实测 E-077 |
| 第三方模型调用 | ✅（待用户填 key） | `api.rs`：POST `{base_url}/chat/completions`，Bearer，3 次退避重试；空 key 直接报错不发请求（E-086） |
| 本地存储 | ✅ | `store.rs`：INI（设置）+ JSON sidecar（内容）+ `sessions.json`（会话） |
| 设置窗口（设置 / 会话 两个 tab） | ✅ | `settings_window()`；「保存」关窗回归 E-076 |
| **窗口尺寸/位置记忆**（TASK-03） | ✅ | store.rs window 字段；首启回落 [1195,799]、恢复 0px 误差、最小 clamp ≥900×600（E-012~E-016） |
| **产品图标**（TASK-04） | ✅ | `app/assets/today.ico`（七档 32bpp）；main.rs `include_bytes!` + 手写 ICONDIR 解析 `product_icon()` + `viewport.with_icon()`（L1902）；WM_GETICON 实测像素差 4.2/255（E-017~E-026） |
| **多行输入 + 草稿持久化**（TASK-11） | ✅ | main.rs L607-652 `TextEdit::multiline`：Enter=发送、Shift+Enter=换行；draft 启动取回（L167）+ 每 30 帧落盘（L1559）+ 发送后双重清空（L264-267）；store.rs L177 serde default 旧侧车兼容（E-067） |
| **发送按钮完整圆**（DEF-06） | ✅ | main.rs L390-407/556+：三态 rounding 抬 18px + 显式宽度预算，40px 圆按钮 bbox x[319..358] y[738..777] right_edge≤372（E-029/E-030/E-067） |
| **B-1 气泡操作六项** | ✅（TC6 待人工验证） | 复制 `copy_text()`（L1377-1380）/ 删除 + 3s 确认态（L1392-1393/L504-515）/ 重发（L1382-1384/L488-492）/ 赞踩 toggle 去重（L1386-1390/L494-502）/ 图片粘贴 Ctrl+V（L200-225/L1540-1543）/ 附件文件选择（L247-257/platform.rs L244）；E-068~E-073 + T-5 补证 E-089~E-091 |
| **`--screenshot` 零窗口离屏渲染**（TASK-11 方案 A） | ✅ | `--screenshot` 在单实例守卫前分流（main.rs L1776-1807）→ `offscreen::render_screenshot`（offscreen.rs 259 行，32×32 隐藏窗口+glutin+自建 FBO，不出现在桌面）；零窗口 30/30 实测（E-065~E-067） |
| `--tab <name>` 指定截图落在哪一页 | ✅ | `parse_tab()` |
| Apple 风格视觉 | ✅ | 见下方「设计系统」 |
| release 无黑框 | ✅ | `#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]`（main.rs L6）；PE Subsystem=2 实测（E-083） |

### 验收数字（实测，非估计）

```
cargo build --release   → EXIT=0，0 warning（E-061/E-074）
cargo test --release    → 12 passed，0 failed（E-062/E-078；含 TASK-11 draft 用例与 B-1 兼容用例）
--screenshot            → exit=0，PNG 1195×799，零可见窗口（E-065~E-067）
四个 tab 分别截图        → 全部 exit=0，SHA256 4/4 唯一（E-075）
设置「保存」按钮         → 桌面实测：点击后弹窗关闭，主窗口存活（E-076）
多会话四操作            → 新建/切换/改名/删除各验证一次，数据不串（E-077）
B-1 六项                → TC1-4 ✅ + TC5 ✅ + TC6 ⏳（E-068~E-091）
商用量产最小尺寸        → 窗口最小 900×600 生效（E-012~E-016）
mechanics.json          → 159 值，10 estimated（原版机制表，未改）
```

### G5 签署状态（2026-12-17）

| 放行单 | 岗位 | 状态 | 证据 |
|---|---|---|---|
| D4 质量放行 | R13 | ✅ 已签（有条件：DEF-05 后置，用户自填 key 后补） | E-074~E-079 |
| D5 安全放行 | R17 | ✅ 已签（0 缺陷退回） | E-085~E-088 |
| D6 部署回滚 | R15 | ✅ 已签（四项验收全过） | E-081~E-084 |
| D7 最终发布 | M0 | ⬜ 待签（G5 出口，D4/D5/D6 已齐） | 附录 B L306 |

**留遗项（诚实清单，接手必读）**：DEF-05/TASK-05 后置（用户完工自填 API key）；B-1 TC6 附件文件选择待人工验证（步骤见 E-091）；`cargo audit` 未安装（依赖安全以 E-088 人工核对为准）；记忆服务故障中（会话过载规则兜底于 `会话过载处理规则.md`）。

---

## 四、设计系统（Apple HIG）

所有色值在 `main.rs` 顶部常量区（**注意**：`layout.rs` 只保留 COMPOSER_H/COMPOSER_RULE_H/TASKS_TOP_GAP/RAIL_MSG_GAP + UNKNOWN_*×2 共 6 个，已无废弃值，TASK-01/DEF-01）。

| 角色 | 值 | 用途 |
|---|---|---|
| `C_BG` | `#f5f5f7` | 内容区背景 |
| `C_RAIL` | `#f2f2f4` | 侧栏背景（比内容区略深） |
| `C_CARD` | `#ffffff` | 卡片 |
| `C_LINE` | `#e5e5ea` | 0.5px 描边 |
| `C_ACCENT` | `#007aff` | Apple systemBlue |
| `C_TEXT` | `#1d1d1f` | 正文 |
| `C_MUTED` | `#86868b` | 次要文字 |
| `C_BUBBLE_MINE` | `#e3f0ff` | 自己的消息气泡 |
| `C_SHADOW` | `rgba(0,0,0,10)` | 卡片/开关投影 |

组件规格：

- **卡片**：圆角 16，内边距 16×14，0.5px 描边，offset(0,2)/blur 8 投影
- **气泡**：圆角 18（iMessage 风格），内边距 14×10，最大宽度 `RAIL_W - 76`
- **开关**：iOS 51×31，圆钮 13.5，带投影
- **tab**：segmented control，未选中 `#e8e8ec` 底 / 选中白底，圆角 9，min 60×30
- **输入框**：圆角胶囊（三态 rounding 18px，add 后立即恢复，DEF-06），内边距 14×11，多行可换行；发送键 40px 圆形 `↑`
- **侧栏宽度**：`RAIL_W = 380.0`
- **主题差异说明**：用户气泡浅蓝 #e3f0ff vs 原版黑 8% 半透明、背景 Apple 浅灰 vs 原版 Dawn 渐变，均判定为有意设计差异，非遗漏（E-060）

---

## 五、代码地图

```
app/
├── Cargo.toml          eframe 0.28 / egui 0.28 / egui_glow 0.28 / glutin 0.31 / glutin-winit 0.4 / winit 0.29 / glow 0.13 / rwh_05（TASK-11 方案 A，全在既有传递树，E-063）＋ serde / serde_json / png / ureq
├── .cargo/config.toml  工具链固定（勿动）
├── src/
│   ├── main.rs   2090行  App 结构、update() 主循环、paint_ui() 共享绘制、调度器、settings、B-1 气泡操作、--screenshot 分流（L1776-1807）
│   ├── offscreen.rs 259行  方案 A 离屏渲染（隐藏窗口 + glutin + FBO + read_pixels，zero visible windows）
│   ├── store.rs    676行  Data / Task / Memory / DiaryEntry / Settings，INI 方言读写 + draft 字段 + window 字段
│   ├── platform.rs 367行  系统桥：剪贴板图片 DIB→PNG、文件对话框
│   ├── sessions.rs  114行  SessionStore：多会话，独立 sessions.json
│   ├── api.rs      102行  OpenAI 兼容请求 + 重试
│   └── layout.rs    39行  几何常量表（TASK-01 精简后 6 个，干净）
├── build.cmd            release 构建 → build_out.txt
├── build_debug.cmd      debug 构建 → build_debug_out.txt
├── shoot.cmd            release 截图 → shots/out.png + shots/run122.txt
├── compare.py           冻结的相似度尺子（client-1200x800-v1）
├── MECHANICS.md   53KB  原程序逆向文档（权威）
├── mechanics.json 159值 原程序机制表，10 项标 estimated
├── BASELINE.md          相似度基准与新旧口径对照
├── REGRESSION.md        逐格回归定位记录
├── orig-ui-function-map.md 原版 41 组件对照表（E-028）
├── orig-architecture.md    原版技术架构解析（E-046~E-056）
├── ui-gap-audit.md          UI 差距审计（E-060）
├── UNINSTALL.md            卸载/清理路径（E-084）
└── STATUS.md            历次改动的完整日志（含 2026-12-11→12-17 追加轮，TASK-10 更新）

交付池同级的 ROLLBACK.md 为回滚方案（E-084），release-archive\ 存上一版 exe 归档（E-081）。
```

**备份（可回溯）**：`src/main.rs.bak-task11-offscreen-20261217` / `Cargo.toml.bak-task11-offscreen-20261217`（方案 A 改前）/ `main.rs.bak-def6-20261211-194108.txt`（DEF-06 改前）/ `main.rs.bak-apple-20261211-002103`（Apple 重构前）。

**数据流**：`data.messages` 是当前会话的唯一真相；`session_store` 做切换时的 stash/load，并每 30 帧 `sync_now()` 落盘；`data.draft` 同 30 帧节拍同步（`shot.is_none()` 门控，TASK-11）。

---

## 六、验证命令（照抄即可）

```powershell
cd "C:\Users\28446\Documents\Craft Anything\xuezhimiao\app"

# 构建（release）
cmd /c build.cmd
Get-Content build_out.txt -Tail 3          # 应见 EXIT=0；warning: 应为 0 条

# 离屏截图（方案 A，零窗口）+ 打分
cmd /c shoot.cmd
Get-Content shots\run122.txt | Select-String real_exitcode   # 应 real_exitcode=0
python compare.py                          # mean= / worst= / size= 三行

# 单元测试（12 passed，含 TASK-11 draft 与 B-1 兼容用例）
C:\Users\28446\.cargo\bin\cargo.exe test --release

# 零窗口自证（后台验证用，v2）
powershell -File "app\task11-verify\m0-zero-window-probe.ps1" -Loop 30 -IntervalMs 50
# 期望：30/30 todaycn_visible=0，peak=0，LOOP_VERDICT=PASS（E-064~E-067）
```

---

## 七、已知问题（诚实清单）

1. **`worst` 颜色差** —— 局部颜色差系 Apple 配色与原版截图的天然差异，**不是缺陷**，不要为了刷这个数字去改视觉（E-060 判定主题 token 差异为有意设计）。
2. **DEF-05 端到端联调未完成** —— 阻塞因子为用户外部资源（API key），非代码缺陷。用户已裁决「完工后自己填」，后置（E-079）。
3. **B-1 TC6 附件文件选择待人工验证** —— Windows IFileDialog 原生模态对话框无自动化可控路径，R13 判「无法判定」退回，5 步人工验证见 E-091。
4. **`cargo audit` 未安装（离线）** —— 依赖安全以 R17 人工核对 RustSec 为准（E-088）。
5. **原版多会话草稿隔离协议未复刻** —— `today:chat-v2:composer-draft:${conv}` 与附件草稿投影显式降范围外（D1 裁决，E-060）。
6. **记忆服务故障中** —— 影响的是群组全局记忆，不影响应用本身；会话过载规则兜底于 `会话过载处理规则.md`。
7. **`shots\` 下 jsonchk/land/seven/size.py 属截图取证工具链** —— 不在 TASK-02 清理清单，勿删（R13 观察项）。

---

## 八、剩余事项（按依赖排序）

1. **D7 最终发布（M0）** —— G5 出口：D4/D5/D6 三方签字已齐（见交付池 `TASKS.md` 附录 B L304-306），无开放豁免，制品哈希 + 文档完备（本 HANDOFF + STATUS.md + MECHANICS.md + mechanics.json），桌面快捷方式指向最终 exe。签署后交付闭环。
2. **TASK-05 / DEF-05 端到端联调（用户自填 key 后）** —— 填好 base_url/key/model → 发消息 → 收模型回复 → sidecar 增两条。空 key 报错是预期行为（E-086）。
3. **B-1 TC6 人工验证（用户）** —— 按 E-091 五步操作，完成后请 R13 补签 D4 前置。
4. **卸载路径演练（可选）** —— 按 `UNINSTALL.md` 验证清 exe + `%LOCALAPPDATA%\Today\` + 桌面快捷方式，注意 `Today.lnk`（原版）勿删。
5. **视觉细节打磨（可选）** —— 字体/过渡动效，截图目检不比现状差即可。

**串行约束**：main.rs 是单文件 2090 行，改它需一人占用；其余文件可并行。文档类（*.md）改动不受限（TASK-10 冲突面声明）。

---

## 九、红线（不要做的事）

1. **不要改 `compare.py` 的规则** — 它是冻结的回归护栏。规则写死在 `BASELINE.md`。
2. **不要为了刷相似度去改 Apple 配色** — mean/worst 已不是目标，降了不代表好看。
3. **不要动 `.cargo/config.toml`、`C:\mingw64winlibs\`、`crtbegin.o`/`crtend.o`** — 动了整个工具链就崩。
4. **不要用 `set PATH=...&cargo build`** — 用 `build.cmd` 或全路径 cargo。
5. **不要用可见窗口做验证** — 零窗口纪律（M0 强令，E-061+）：用户桌面 0 可感知窗口；验证只允许走 `--screenshot`（方案 A 离屏）或隔离离屏注入（SetWindowPos -32000,-32000，task11-driver.ps1 离屏版）。
6. **不要在没有 `--screenshot` 验证的情况下宣称 UI 改好了** — egui 是自绘，编译器不会告诉你布局错了。
7. **不要相信 `%ERRORLEVEL%` 的裸用法** — 用 `start /wait`（`shoot.cmd` 已是这个写法），否则拿到的是 echo 的退出码不是 exe 的。
8. **`mechanics.json` 只记录原程序的机制与出处** — 不要把重建自己的实现参数塞进去充数。
9. **不要改任何 `.rs` 文件来做文档工作** — 文档定稿（TASK-10）是只读动作，需改代码另立任务并串行占用。
10. **发布前确认** — D7 未签前不得把 exe 视为最终发布件；回滚永远先看 `ROLLBACK.md`。

---

## 十、给接手方的第一件事

```powershell
cd "C:\Users\28446\Documents\Craft Anything\xuezhimiao\app"
cmd /c build.cmd ; Get-Content build_out.txt -Tail 3
cmd /c shoot.cmd ; Get-Content shots\run122.txt | Select-String real_exitcode
python compare.py
C:\Users\28446\.cargo\bin\cargo.exe test --release
```

四条都正常（`EXIT=0` / `real_exitcode=0` / 三行输出 / `12 passed`），说明环境是通的，可以开工。
任何一条不通，先修工具链，别改业务代码。

详细的历次改动日志在 `app/STATUS.md`（含 2026-12-11→12-17 追加轮），任务与签署证据在交付池 `TASKS.md`（唯一事实源，附录 A 变更记录 / 附录 B 放行单 / 附录 C 证据索引）。
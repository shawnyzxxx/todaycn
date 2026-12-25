# STATUS — 最终交付状态（2026-12-10 23:55，全部完成）

## 验收数字（实测，三次截图一致）

```
build: EXIT=0，0 warning
shot:  real_exitcode=0
mean=20.62   （目标 ≤21.76 ✅）
worst=39.97 at (0,5)  （目标 <43.42 ✅）
PNG: 1195x799，276463 bytes，hash 2f1c03f7（三次一致）
mechanics.json: values=159, estimated=10, with_source=155
```

## 尺寸事实（纠正旧 handoff 的错误）

- `capture/window.png` 与最终截图 `app/shots/out.png` 都是 **1195×799**。
- ui-tree 里的 1216×808 是带窗口边框的外框；客户区 1200×800。
- compare.py 口径 client-1200x800-v1：两端裁客户区后缩到 1200×800 再比。

## 全部完成项

1. **stale exe bug 修复**：shoot.cmd 用 release exe；统一 release 编译链，红色实验验证链路可信。
2. **备份**：`src/main.rs.bak-TAKEOVER-20261210-233316`。
3. **P2 常量迁移**：`layout.rs` 带出处几何表，main.rs 23 处裸数字接入，零 warning、mean 不变。
4. **P1 顶距优化**：`TASKS_TOP_GAP=92`（12/62/92/122 实验，mean 21.76→20.47）。
5. **worst 优化**：`RAIL_MSG_GAP=6`（10/6/4 实验，worst 44.66→39.97；根因是左栏消息间距导致的文字行累积错位）。
6. **多会话功能**：`src/sessions.rs`，设置弹窗「会话」tab，新建/切换/改名/删除，独立历史存 sessions.json，主界面像素零改动。两个 Rust 借用错误已修。
7. **mechanics.json**：estimated 17→10；frame delta ui-tree 纠错；"单会话"记录更新为多会话。
8. **MECHANICS.md**：新增相似度口径段，旧百分比作废；estimates 清单与 JSON 对齐；常量引用刷新。

## 功能现状（全部已实现）

三栏 UI + 四 tab、任务卡 + 开关 + 每天 HH:MM、真实调度器（本地触发/按天去重/重启补跑/持久化）、日记页、记忆页、模型调用（第三方 API）、本地存储、设置窗口、截图、**多会话**。

## 受控实验记录

| 参数 | 取值实验 | 结果 | 采用 |
|---|---|---|---|
| TASKS_TOP_GAP | 12/62/92/122 | mean 21.76/20.83/20.47/20.72（间距6后：20.98/20.62/20.88） | **92** |
| RAIL_MSG_GAP | 10/6/4 | mean 21.76/20.62/20.78；worst 44.66/39.97/40.08 | **6** |

## 关键文件

- `src/main.rs`（约1566行）、`src/layout.rs`、`src/sessions.rs`（新增）、`src/store.rs`、`src/api.rs`
- `build.cmd` / `shoot.cmd` / `compare.py`（冻结尺子）
- `BASELINE.md` / `REGRESSION.md` / `STATUS.md`
- 备份：`src/main.rs.bak-TAKEOVER-20261210-233316`
## 2026-12-11 00:30 — 企业级重构（全局审计 + Apple 风格）

### 修掉的 bug（同类「状态被覆盖」）

1. **设置保存不关窗**（用户报告）：保存按钮设 show_settings=false，但函数结尾 self.show_settings = open 又覆盖回 true。改用 close_requested 标志，.show() 后统一写回。
2. **会话 tab「保存并关闭」同样中招**：sessions_ui 的 return 只在闭包内生效。改为返回 bool，外层并入 close_requested。
3. **会话消息不同步**：data.messages 是唯一真相，但 sessions.json 只在切换/操作时写。发消息后直接退出会丢。加 sync_now()，每 30 帧随 tick 同步落盘。
4. **死代码**：SessionStore::stash_if_needed 是空实现，删除。

全局扫描后其余 `[]` 索引均在 `0..len` 受控循环内或常量数组；`unwrap()` 出现在测试和 `is_some()` 保护后，无新增风险。

### UI 遮挡

原左栏 595px，气泡 `max_width=430` 且用户气泡右对齐，右边缘逼近分界；中央面板实色背景起于 x=596，视觉上像被切。现左栏收窄至 **380px**，气泡最大宽度改为 `RAIL_W - 76`，实测所有文本 x48–352 全在边界内，无溢出。

### Apple 风格重构

对齐 Apple HIG 的浅色分层体系，替换掉原版的蓝橙天空渐变：

| 项 | 旧 | 新 |
|---|---|---|
| 背景 | 20 段蓝→橙渐变 | 纯色分组：主区 `#f5f5f7`、侧栏 `#f2f2f4` |
| 强调色 | `#2069cc` | systemBlue `#007aff` |
| 正文 | `#242424` | label `#1d1d1f` |
| 次要字 | `#8c928e` | secondaryLabel `#86868b` |
| 卡片 | 10px 圆角 + 1px 边框 | **16px 圆角 + 0.5px 描边 + 8px 柔和投影** |
| 气泡 | 10px 圆角 | **18px 圆角（iMessage）**，自己的消息浅蓝 `#e3f0ff` |
| 开关 | 34×19 | **iOS 51×31**，白色圆钮带投影 |
| tab | 下划线式 + 蓝色带 | **segmented control**：浅灰胶囊 `#e8e8ec`，选中白底圆角 |
| 输入 | 直角输入框 | 圆角胶囊，发送键改 **44px 圆形 ↑** |
| 顶部装饰 | `#e5eff8` 蓝带 + 硬规则线 | 移除，纯留白 |

### 验收

- build `EXIT=0`，**0 warning**
- 截图 `real_exitcode=0`
- 遮挡：全部气泡在左栏内
- 保存关窗：桌面实测点「保存」→ 设置消失，主窗口存活
- 相似度 `mean=20.02`（原 20.62，Apple 配色反而更接近原版浅色调）；`worst=43.38`

> 注：Apple 风格与原版像素复刻本质互斥。`compare.py` 现在只作为回归护栏（防止意外劣化），不再是「越接近越好」的目标。

---

## 企业级交付清单（2026-12-11 00:35）

| 项 | 状态 | 证据 |
|---|---|---|
| 编译 | ✅ EXIT=0，**0 warning** | `build_out.txt` |
| 无黑框 | ✅ release 用 windows 子系统，双击只出 Today 窗口 | `#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]`；桌面实测窗口列表仅 Today |
| 四页可切换 | ✅ tasks/memory/diary/profile 各自 exit=0 且 PNG 大小不同 | `--tab` 回归 |
| 设置保存关窗 | ✅ 桌面实测：点「保存」→ 设置消失、主窗口存活 | UIA 控件消失验证 |
| 布局不遮挡 | ✅ 左栏 380px，全部文本 x48–352 在边界内 | UIA rect 实测 |
| 截图链路 | ✅ `--screenshot` exit=0，1195×799 | `run122.txt` |
| 数据本地 | ✅ `%LOCALAPPDATA%\Today\` INI + JSON | 实读 |
| 第三方 API | ✅ 实测 `/chat/completions` 与 `/v1/chat/completions` 均 HTTP 200 | 真请求验证 |
| 单元测试 | ✅ 3 passed | `cargo test` |
| 定时任务 | ✅ 真实触发，`last_fired` 落盘 | sidecar 实读 |
| 多会话 | ✅ 新建/切换/改名/删除，独立历史 | sessions.rs |
| 窗口可调 | ✅ 初始 1195×799，最小 900×600 | ViewportBuilder |

### 仍有边界

- **worst=43.38** 局部颜色差：Apple 配色与原版截图本就不同源，此项不再是目标。
- **无产品图标**：用的是 exe 默认图标。需要 .ico 资源才能更换。
- **窗口尺寸不记忆**：每次启动回到 1195×799。可加配置持久化。

---

## 2026-12-11 → 2026-12-17 — 追加轮次（G4 补充轮 + G5 收口）

> 以下为交付池 `TASKS.md` 附录 A（唯一事实源）对应期间全部变更的登记镜像。每条断言可溯源至 TASKS.md 附录 A 举证行与附录 C 证据 ID。R22 于 TASK-10 定稿时追加。

### 2026-12-11（G4 补充轮素材/修复）

1. **TASK-01 死常量清理**：`layout.rs` pub const 41→6（删 35 个未引用常量，保留 COMPOSER_H / COMPOSER_RULE_H / TASKS_TOP_GAP / RAIL_MSG_GAP + UNKNOWN_*×2）；删除 `RAIL_W=595.0`，消除与 `main.rs` `RAIL_W=380.0` 同名双值冲突。构建 `Finished` / `EXIT=0` / warning=0。R13 独立复核 DEF-01 → CLOSED。
2. **TASK-02 逆向脚本清理**：删除 30 个一次性脚本（黑名单逐项比对 PASS），保留白名单 build.cmd / build_debug.cmd / shoot.cmd / compare.py。删除后构建 EXIT=0、截图 real_exitcode=0。R13 独立复核 DEF-02 → CLOSED。（观察项：`app\shots\` 下 jsonchk/land/seven/size.py 属截图取证工具链，不在黑名单，归属已注明。）
3. **TASK-03 窗口尺寸持久化**：store.rs 增加 window 字段（inner_size/outer_pos）；隔离验收——首启默认 [1195,799]、拖拽后 sidecar 落盘 [1248,837]、重开 0px 误差恢复、最小尺寸 clamp 至 [1023,650]（≥900×600 生效）。`cargo test --release` 4 passed/0 failed。R13 独立复核通过，计入 D4 放行前置。
4. **TASK-04 产品图标**：`app/assets/today.ico`（372,526B，七档 16~256，BGRA 32bpp，魔数 `00 00 01 00` PASS）；main.rs 内嵌 `include_bytes!` + 手写 ICONDIR 解析 `product_icon()` + `viewport.with_icon()`。WM_GETICON 实测任务栏/标题栏即设计图标（与基准平均像素差 4.2/255）。构建 EXIT=0、0 warning。BL-02「缺 .ico」解除。
5. **DEF-06 发送按钮被切修复**：定位根因——TextEdit 外框 = desired_width + 水平 margin×2（28px）导致布局超预算 28px，按钮右半越出 rail 右界 380 被中央面板背景覆盖（R11 定位，E-027）；R07 修复——三态 rounding 临时抬 18px（egui 0.28.1 TextEdit 无 `.rounding()`，E0599 根因）、显式宽度预算 field_w、按钮 40px。修复后像素验证按钮完整圆 x[319..358] y[738..777] w/h=40、右缘 358≤372。R13 独立复核通过 → DEF-06 CLOSED。
6. **B-2 范围裁决（用户，21:05）**：语音转写 voiceDictate、托盘菜单与快捷键、远程灵感 Get ideas 三项**移出交付范围**；B-1 六项（复制/删除/重发/赞踩 + 附件图片粘贴 + 附件文件选择）**保留**。
7. **E-028 原版功能清单读取（R08）**：解包原版 asar，产出 `app/orig-ui-function-map.md`（41 组件对照表）。
8. **R06 原版架构深度解析**：产出 `app/orig-architecture.md`（E-046~E-056），修正端口结论（生产为 IPC named-pipe 非 TCP 3000）。
9. **会话过载归档规则（用户指令，M0 登记）**：超额会话自动归档+迁移登记，另存兜底 `会话过载处理规则.md`（2026-12-17）。

### 2026-12-12

10. **R11 UI 差距审计**：产出 `app/ui-gap-audit.md`（E-060，签字）——41 组件粒度判定已对齐 8 / 部分对齐 6 / 缺失 7 / B-2 范围外 5；中优先级 1 项（2.3.1 多行输入+草稿持久化）；主题 token 差判为 Apple HIG 有意设计差异。

### 2026-12-17（TASK-11 + G5 签署轮）

11. **D1 范围裁决（R02）**：2.3.1 多行输入+草稿持久化补做（新任务 TASK-11，P2）。Enter=发送（保留现状）、Shift+Enter=换行。原版多会话草稿隔离协议与附件草稿投影显式降范围外。
12. **零窗口纪律（M0 强令）**：两次用户投诉测试窗口遮挡 → 验证驱动改「离屏注入」，收口为 TASK-11 验收标准 A02-11-7「全程可见窗口=0」。
13. **方案 A 用户拍板**：四路径实测（原生 --screenshot 出图但 2 可见窗口 / with_visible(false) 0 窗口不出图 / 屏外定位挂死 / 独立桌面 TodayV 挂死）证实「零可见窗口」与「winit 截图」机制互斥 → 用户选方案 A 应用内离屏渲染（offscreen.rs），工程由 R07 实施。
14. **TASK-11 方案 A 九处改造（R07，ADR-0017）**：①Cargo.toml +egui_glow/glutin/glutin-winit（含 winit/glow/rwh_05，零新增下载）；②`App::new` 解耦 eframe→`new(ctx:&egui::Context)`；③④make_app 改签名 + eframe 闭包传 `&cc.egui_ctx`；⑤`mod offscreen;`；⑥UI 绘制抽 `App::paint_ui`（C2 共享）；⑦main() 分流：`--screenshot` 在单实例守卫前拦截 → `offscreen::render_screenshot`；⑧offscreen.rs：32×32 隐藏窗口 + glutin + 自建 FBO + 3 帧手动驱动 + read_pixels 行翻转 + save_png；⑨退出显式释放 GL 资源。构建 EXIT=0、0 warning（E-061）；`cargo test --release` 12 passed/0 failed（E-062）。
15. **TASK-11 多行输入+草稿持久化**：main.rs L607-652 `TextEdit::multiline` + 纯 Enter `consume_key` 阻断换行→发送、Shift+Enter 回落 `\n`；L167 启动取回 draft、L1559 每 30 帧同步落盘、L264-267 发送后双重清空；store.rs L177 `#[serde(default, skip_serializing_if)]` 旧侧车兼容 + 单测 `draft_roundtrips…`。R13 独立复核 A02-11 全部 7 条达标（E-067），计入 D4 放行前置。

> ⚠️ 判定修正链（A02-11-7 零窗口口径）：L282「--screenshot 原生无头 14 次采样 peak=0 PASS」被 M0 实弹复验（2 可见窗口）证伪 → L283/L285 正式作废；唯一有效口径 = 方案 A 离屏渲染（E-067：30/30 todaycn_visible=0、peak=0、LOOP_VERDICT=PASS）。

16. **TASK-05 处置（用户决定）**：API key 由用户完工后自行填入设置窗口，群组不再等待 TASK-05 作为 D4 放行前置；DEF-05 后置。
17. **B-1 六项复核（R13 签字）**：TC1 复制 ✅（E-068）、TC2 赞踩 ✅（E-069）、TC3 删除 ✅（E-070）、TC4 重发 ✅（E-071）、TC5 图片粘贴 ✅（E-072 + T-5 运行时补证 E-089/E-090）、TC6 附件文件选择 ⏳ 退回人工验证（E-073/E-091，Windows IFileDialog 自动化不可达）。T-3 门禁处置：TC6 待补，D4 前置维持「TC1-4 ✅ + TC5 ✅ + TC6 ⏳」。
18. **D4 质量放行（R13 否决权签字）**：除 DEF-05 后置外全项通过——独立构建 EXIT=0/0 warning（E-074）、四页面离屏截图 4/4 唯一（E-075）、设置保存回归（E-076）、多会话四操作（E-077）、`cargo test --release` 12 passed/0 failed（E-078）、DEF 清单盘点（E-079）。**D4 有条件签署：DEF-05 后置**（2026-12-17）。
19. **D5 安全放行（R17 否决权签字）**：API key 存储安全 ✅（INI 本地明文唯一路径+password 掩码+无日志泄漏，E-085）、无外发遥测/硬编码密钥/明文上传 ✅（grep 全量 0 命中，唯一出站 api.rs POST Bearer，E-086）、数据目录 ACL ✅（当前用户 F / CodexSandboxUsers 仅 RX，E-087）、依赖安全 ✅（12 直接依赖 RustSec 无高危/严重，E-088）。**D5 签署通过，0 缺陷退回**（2026-12-17）。
20. **D6 部署回滚（R15 DevOps 否决权签字）**：①独立运行 ✅（clean 目录单文件、离屏 191811B/1195×799、零窗口 20/20、进程无残留，E-082）；②回滚方案 ✅（新增 `ROLLBACK.md` + 归档 `release-archive\xuezhimiao-20261217-AF1E0A37.exe`，E-081/E-084）；③无黑框 ✅（`windows_subsystem="windows"` + PE Subsystem=2，E-083）；④卸载/清理路径 ✅（`app\UNINSTALL.md`，清 exe+数据目录+桌面快捷方式，原版组件排除，E-084）。**D6 四项验收全部通过签署**（2026-12-17）。
21. **D5/D6 证据 ID 冲突处置（M0 流程核查）**：附录 C 补登 E-085~E-088（D5 专属证据）、修正 L293 引用、附录 B D5 行对齐。签署结论均有效。

### 遗留项（截至 2026-12-17，自查用）

- **D7 最终发布放行单未签**（待 M0，G5 出口，依赖 D4/D5/D6 三方签字齐全——已齐，见 TASKS.md 附录 B L304-306）。
- **DEF-05 / TASK-05**：后置至用户自填 API key 后另行验收。
- **B-1 TC6 附件文件选择**：待人工验证（5 步见 E-091），完成后 R13 补签。
- **`cargo audit` 未安装**（离线环境），依赖安全以 E-088 人工核对为准。
- **记忆服务故障**：会话过载规则已兜底落盘 `会话过载处理规则.md`，恢复后需补录全局记忆。

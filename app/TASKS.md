# TodayCN 全局 UI 重设计 · 当前执行清单

## 边界与基线
- 2026-12-20 接续用户交接；仓库根 TASKS.md 已只读核对（历史记录至 E-099，尚无本轮全局重设计条目）。本文件作为本轮增量清单，所有写入只落 app；不覆盖仓库根历史账本。
- 启动已有未提交改动：ENVIRONMENT.md、src/main.rs、src/offscreen.rs、src/sessions.rs；保留，不重置。main.rs 实测 3747 行，已有引用/档位菜单/托盘实现，不能沿用旧交接行号或称其尚未实现。
- 基线备份：ui-redesign/baseline/*.rs.txt。只读本机 Astryx CLI 0.7.17 / Core 0.7.17，不联网采集，不修改 Astryx。
- 隔离 LOCALAPPDATA、仅离屏渲染和无网络测试；不启动普通窗口、不发真实 API 请求、不访问真实聊天数据。
- 保留复制、删除、重发、赞踩、粘贴图片、文件选择；基线 BubbleOp/操作行已缺失 Like，需随消息区恢复。
- 文件选择：用户交接明确已人工验收，本次补记为用户既有验收结论，不冒充本轮重新实测。

## 执行顺序
- [x] R0 读取实际源码/历史清单，核实本机 CLI，备份现有 UI 源码。
- [x] R1 采集组件/模板/主题/状态，建立映射与全局 token；全局表面/背景构建。Astryx neutral token、全局背景/表面/文字/状态/圆角/阴影已落地，隔离 release 构建 EXIT=0。
- [x] R2 品牌栏、伸缩导航、新建/概览、底部设置，修正透明 token 线性预乘；隔离 release EXIT=0。
- [x] R3 顶栏标题截断、消息搜索及详情入口；隔离 release EXIT=0，无警告。
- [x] R4 搜索清空、活动消息匹配、本地日期分组、两行截断、计数和操作区分离、修复重命名草稿；隔离 release EXIT=0，无警告。
- [x] R5 用户填充气泡、助手透明气泡、操作行与赞踩互斥持久化、消息淡入和回底动效；隔离 release EXIT=0，无警告。
- [x] R6 720 内容列、居中欢迎页与 280 自适应建议卡、附件及档位工具栏、停止接收并保留部分回复；隔离 release EXIT=0，无警告。
- [x] R7 Artifact 自适应双栏/整页详情、实时统计及关闭与搜索切换；隔离 release EXIT=0，无警告。
- [x] R8 设置页/首次配置页；桌面双栏、窄屏分步、关键词过滤及清除、首次配置小尺寸自适应；隔离 release 构建 EXIT=0。
- [x] R9 Tasks Dashboard；Astryx dashboard 模板语义落地为响应式指标卡、提醒控制列表、个人资料/记忆分区与近期日记；隔离 release 构建 EXIT=0（25.31s）。
- [x] R10 隔离离屏多尺寸/状态验证与布局回归；不新增测试，按用户要求暂缓自动化功能测试。
  - [x] R10a 独立启动记录、INI、首次配置 PNG 确认落入 ui-redesign/isolated/r10-1220；离屏支持 600×400 与页面预置，缺失输出路径直接退出。release EXIT=0（29.47s）。
  - [x] R10b 600×400 / 900×600 / 1195×799 多页面离屏核验；截图进程均 EXIT=0、无残留 todaycn 进程。紧凑聊天输入区、设置滚动、首次配置弹窗宽度、Artifact 抽屉和三栏布局已检查并修正。
  - [x] 最终 release 构建 EXIT=0；仍报告 4 条 Cargo manifest unused dependency warning（chrono、tray-icon、ureq、winreg），按约束未擅自改 Cargo.toml。
  - [x] Artifact 600×400/900×600 抽屉密度复核：缩短紧凑区块、压低入口间距并补齐可见“打开设置”操作；最新隔离截图两种尺寸均完整显示入口，无底部裁切。截图位于 ui-redesign/isolated/rebuild-1222/artifact-density-*.png。

## 后续独立事项
- [x] Composer 档位菜单已静态核对；消息操作行补齐“引用到输入框”，使用本地引用前缀并可继续编辑。release 构建 EXIT=0；离屏静态核对，不新增测试。
- [x] 托盘既有代码审查：当前 src 无 tray-icon 调用链；未新增托盘能力，保留依赖以遵循不擅自修改 Cargo.toml 约束。
- [x] HTTPS Unknown Scheme / native-tls 实际调用链独立排查：src 无 ureq/native-tls/http(s) 请求调用；当前界面明确保持离线，不发真实请求。
- [x] warning 清理与测试覆盖，按本轮实测数量登记：release 构建 EXIT=0；Cargo manifest 仍报告 4 条 unused dependency warning（chrono、tray-icon、ureq、winreg），未新增测试且按要求未运行测试。

## 证据与缺口
- 本机模板：ai-chat、ai-chat-landing、shell-side-nav、settings-sidebar、dashboard 已采集到 ui-redesign/template-*.txt。
- 组件文档：ui-redesign/components.txt；状态：states.txt；主题目录：themes.json；基础参数：color/spacing/shape/elevation/motion/typography/icons 与 tokens-*.txt。
- 图标检索 CLI 当前没有安装独立 icon set，search 返回无结果；Core 自带语义图标和模板图标仍可只读核实。不可宣称独立图标包可用，不安装替代库。
- 构建结果逐项记录；仅做隔离离屏及静态核验。按用户要求不新增、不运行测试，以下涉及测试的旧条目单列为暂缓。

## 2026-12-22 · 重建续验
- [x] 会话独立消息、首次发送自动建档，Enter 仅在编辑器获焦时消费。release EXIT=0。
- [x] 会话、独立草稿、原子存储、搜索与定位、消息操作、响应式导航；release EXIT=0，余 3 个依赖接线。
- [x] Win32 文件选择、位图粘贴与 PNG 保存、附件引用和移除；release EXIT=0。
- [x] 任务调度、日记、记忆、概览与工作面板；release EXIT=0。
- [x] 首配、全屏分组设置、API 地址与模型离线校验、隐私页；release EXIT=0。

# 原版 Today（CN 桌面版 v1.29.1）按钮与组件功能映射表

> 岗位：R07 后端工程师（当前群组内执行代理 R08 角色编号规则）
> 任务：原版 Today 按钮与组件功能清单读取
> 目的：作为当前版（todaycn.exe Rust/egui 版）复刻优化的**功能验收基准**（用户要求：不只抄外观，功能必须对应）
> 日期：2026-12-11
> 证据 ID：**E-028**

## 1. 分析对象与解包证据

| 项 | 值 | 证据 |
|---|---|---|
| 原版产物 | `Today CN\versions\0996472c-...\resources\app.asar`（45,074,571 字节） | asar 实际存在 |
| 解包工具 | `npx -y @electron/asar extract` → `%TEMP%\todaycn-asar-extract` | 已解包，未污染原版目录 |
| 前端运行时 | `resources\web-runtimes\prod.asar`（122,241,884 字节）→ `%TEMP%\todaycn-web-runtime-extract` | Next.js 16.4.5 standalone（RSC + App Router），buildId `oEFYu9dljEwEfYSRG_02AABGo2vMnZyP` |
| UI 宿主 | Electron 主进程加载 `dist\app\web-runtime-host.cjs` → `apps\web\server.js`（127.0.0.1 本地 Next 服务），主窗口经 `window.loadURL` 加载本地 web 界面 | `apps/web/server.js` L8-9 `PORT/HOSTNAME`；app.asar `webRuntimeHostPath` getter |
| 应用版本 | `package.json` name=`today-desktop-cn` version=1.29.1，todayDesktopBuild=2000351，region=cn | 解包 package.json |
| 能力清单 | 前端启动时读取 Electron WEI（WebExtendedAPI）feature flags，含 `chat.message_actions.v1`、`ideas.connector_guidance.v1` 等 | `static/chunks/00amjw54agx3s.js` |

> **架构结论**：原版 Today（CN）桌面端 = Electron 壳 + 本地 Next.js Web UI（远程 API 走云）。所有可视化组件都在 `web-runtimes/prod.asar` 的 React 组件里，Electron 主进程只提供窗口/托盘/权限/更新/原生化能力桥（preload 注入 `__DesktopWebExtendedAPI` → `window.WebExtendedAPI`）。

---

## 2. 功能映射表（组件ID | 视图位置 | 触发功能 | 数据/状态影响 | 当前版对照 | 备注）

### 2.1 顶层框架

| 组件ID | 视图位置 | 触发功能 | 数据/状态影响 | 当前版(todaycn.exe) | 备注 |
|---|---|---|---|---|---|
| `opal_layout`（`(main-app)/(opal)/_layout-client.tsx`） | 全屏主框架：左 rail + 中 chat + 右 pane | 路由分发：chat 主视图 / pane 视图（today/tasks/memories/diary/…） | localStorage `today.shell.lastOpalTab.{userId}`、`today.shell.lastOpalRoute.{userId}`、`today.shell.sidebarClosed.{userId}`、`today.shell.splitRatio.figmaRightPane.{userId}` | ✅ 已实现（Tab 枚举 任务/记忆/日记/Profile + rail/composer/central 三区） | 原版 tab 持久化 personal，当前版缺 tab 持久化 |
| `OpalNavBar` | opal 布局顶部 | 切换左右 pane、焦点键盘切换（Tab 键 + `focusChat`/`focusPane`） | 写 `lastOpalTab` | ⚠️ 部分（header tab 无键盘导航） | E-028 证据：`(opal)_0w6evoblh965k._.js` 注册客户端引用 |

### 2.2 左侧会话栏 rail

| 组件ID | 视图位置 | 触发功能 | 数据/状态影响 | 当前版(todaycn.exe) | 备注 |
|---|---|---|---|---|---|
| `rail` 消息列表 | 左侧栏消息流 | 渲染历史气泡（用户右对齐蓝、AI 左对齐白）+ 首条 AI 消息后 chips「试一试 · 看更多灵感」 | 读完 `data.messages` | ✅ 已实现（`rail()` + `bubble()` + `chips()`） | chips 后三点为原版样式 |
| `toggleSidebar` 快捷键（设置项） | 设置-快捷键 | 显示/隐藏左侧栏 | `today.shell.sidebarClosed.{userId}` | ❌ 缺失（当前版 rail 固定） | 原版有完整快捷键系统（`shortcut-toggle-sidebar`、`shortcut-quick-chat` settings modules） |

### 2.3 Composer 输入区（核心）

| 组件ID | 视图位置 | 触发功能 | 数据/状态影响 | 当前版(todaycn.exe) | 备注 |
|---|---|---|---|---|---|
| `MessageComposer`（ChatComposer 面） | 左栏底部 composer | 多行输入、自适应高度（single→multi 动画）、Enter 发送 / Shift+Enter 换行、粘贴文件即附件、拖放上传 | 草稿持久化 localStorage：`today:chat-v2:composer-draft`（按 conversation scope）、`today-chat-composer-state:v1:` | ⚠️ 部分（singleline 输入 + Enter 发送，无多行/拖放/粘贴附件） | E-028 关键证据：`1_-14midy42dd.js` `today:chat-v2:composer-draft` |
| **发送按钮**（aria-label=`chat.send`“发送消息”） | composer 右侧，圆形深色 ↑ 图标 | 有内容/附件/语音时启用；点击提交消息 → `sendMessage()`（canonical-chat v2 协议，需 auth token） | 消息 POST 云端 + 本地乐观追加；按钮 busy 态「等待附件上传」tooltip；空输入禁用 | ✅ 已实现（`↑` 圆形 C_ACCENT 按钮，`entered\|\|send` 触发 `self.send()`） | 原版 busy 仅发于附件上传中 |
| 灵感按钮 **Get ideas**（`chatIdeasMenuClick`） | composer 左「+」附属菜单第一项（`ideas.get`） | 打开发射 analytics `ui_ele_click{page:chat,p_id:chatIdeasMenuClick,ele_name:"Get ideas"}`，弹出灵感菜单面板（服务端拉取 ideas） | 无本地数据写；触发 `ideas.connector_guidance.v1` 相关面板 | ⚠️ 部分（`+ 灵感` 按钮 → `inspiration()` **本地 5 条固定文案轮换**，非远程） | **功能不对应点 1**：原版是拉取远程灵感菜单，当前版是本地随机一句话 |
| 录音按钮（`chat.recording.start`） | composer 附属菜单第二项 / 语音输入条 | 开始语音录制（麦克风权限）→ 转写（transcription）→ 追加为文本或语音消息 | 录音文件 / 转写文本写入消息附件；时长上限 `voiceMessageMaxDurationMs` | ❌ 缺失（无语音输入） | 原版有 `voiceDictate`/`stopDictate` 语音转写 |
| 附件按钮（`chat.uploadFile`/`chat.uploadPhotos`） | composer 左侧 `+` | 打开文件/图片选择，上传附件（图片可预览）；拖放文件至 composer 同效 | 附件对象进消息 body（fileRef/fileId/width/height…）；上传中/失败/重试状态 | ❌ 缺失 | 原版支持图片/文件/语音三类附件，5MB 文件上限 |
| 回复目标条（reply preview） | composer 顶部浮动条 | 回复某条消息时显示被回复内容，可取消回复（`chat.cancelReply`） | replyTo 目标带进下一条消息；取消则置空 | ❌ 缺失 | 消息列表右键「回复 chat.reply」联动 |

### 2.4 消息操作（每气泡）

| 组件ID | 视图位置 | 触发功能 | 数据/状态影响 | 当前版(todaycn.exe) | 备注 |
|---|---|---|---|---|---|
| 消息复制 `chat.copy` | 气泡操作菜单 | 复制消息文本（`navigator.clipboard`，成功/失败 toast） | 系统剪贴板 | ❌ 缺失 | 能力 gate `chat.message_actions.v1` |
| 朗读 `chat.speech.read` / 停止 | 气泡操作菜单 | `speechSynthesis` 朗读消息（TTS、可中断） | 无持久化 | ❌ 缺失 | |
| 删除 `chat.delete` | 气泡操作菜单 | `deleteMessages(conversationId, ids)` 删除服务端+本地 | 云端消息删除 + 本地列表剔除；`deletedMessageIds` 缓存 | ❌ 缺失 | 当前版无气泡级删除 |
| 喜欢 `chat.like` / 不喜欢 `dislike` | 气泡操作菜单 | 提交定级反馈（analytics + 云存储） | 后端 `api/today-pages/v2/card-feedback` | ⚠️ 部分（无） | |
| 反馈 `chat.feedback` | 气泡操作菜单 | 打开反馈表单（原因多选：不准确/无进展/没用/其他 + 详情 + 联系邮箱 + 可选截图） | POST 云端反馈 | ❌ 缺失 | |
| 重新发送 `chat.resend` | 失败消息 | 对失败/失败已删除消息重试发送 | 复用原 clientMessageId 请求 | ❌ 缺失 | 当前版 `poll` 失败仅 UI 显示 |
| 分享 `chat.share` → 复制链接/保存图片 | 气泡+共享工具栏 | 生成分享链接（POST 云）→ `chat.copyLink`；图片消息 `chat.share.imagePreview.saveImage` | 写云端 share token | ❌ 缺失 | |
| `jumpNewMessages` / `scrollLatestMessages` | 消息列表底部浮动条 | 新消息/滚动到最新 | 本地滚动位置 | ⚠️ 部分（列表自动滚动简单实现） | |

### 2.5 今日视图（today-v3）与任务

| 组件ID | 视图位置 | 触发功能 | 数据/状态影响 | 当前版(todaycn.exe) | 备注 |
|---|---|---|---|---|---|
| `today-v3` 今日页 | opal 右侧 pane | 今日简报/卡片（briefs、widgets） | 云端 `api/today-pages/v2/briefs|widgets|reports` | ⚠️ 部分（任务/记忆/日记卡片式列表，无简报类） | 当前版为本地模拟 |
| 定时任务创建 `create_task_button`（suggestion chip surface=task_create） | 任务视图建议条 | 点击 suggestion → 以其 instruction 为 prompt 创建任务 | `task-create-draft`（本地草稿）+ 云创建任务（realtime） | ✅ 已实现（任务增删/开关/新任务表单，本地 store） | 建议池：`create_routine_button`/`connect_device_button` |

### 2.6 Electron 原生层（壳能力）

| 组件ID | 视图位置 | 触发功能 | 数据/状态影响 | 当前版(todaycn.exe) | 备注 |
|---|---|---|---|---|---|
| 托盘菜单 `ShellTrayMenuTemplate` | Windows 任务栏托盘 | 状态：QuickChat 快速聊天切换 / 打开 Today 窗口（含快捷键）/ 设置（快捷键）/ 检查更新 / 环境切换 / 退出；登出态：仅打开+检查更新+退出 | actions id：`TOGGLE_QUICK_CHAT_ACTION_ID`/`OPEN_MAIN_ACTION_ID`/`OPEN_SETTINGS_ACTION_ID`/`CHECK_FOR_UPDATES_ACTION_ID`/`QUIT_ACTION_ID` | ❌ 缺失（无托盘） | E-028 证据：app.asar `ShellTrayMenuTemplate.createStatus/createSignedOutStatus` |
| 系统快捷键系统 `ShortcutItemsProvider` | 设置-快捷键 | 自定义快捷键绑定：modifier chord / double-tap / 组合，如快速聊天、切换侧栏 | 偏好存储在 Electron 层 preferences | ❌ 缺失 | |
| 全局弹窗层：QuickChat（`quick-chat` 浮动小窗）、SettingsPanel、录屏胶囊 `recording-capsule`、Artifact/文件预览窗 | Electron 独立 WebContentsView / child windows | 各自独立 surface（`surface:AppShell/QuickChat/SettingsPanel/BrowserViewer`） | 独立窗口 state | ⚠️ 部分（仅主窗口+设置弹窗） | |
| 营业执照窗口（BUSINESS_LICENSE 校验） | 依法弹出 zzlz.gsxt.gov.cn | 校验营业执照（导航白名单 `isBusinessLicenseUrl`） | 无本地数据 | ❌ 缺失 | 合规性功能 |

### 2.7 设置面板

| 组件ID | 视图位置 | 触发功能 | 数据/状态影响 | 当前版(todaycn.exe) | 备注 |
|---|---|---|---|---|---|
| 设置-模型连接（OpenAI 兼容） | 设置页 | 配置 base_url / api_key / model | 当前版：`Data.settings`存储（配置路径 sidecar）；原版：云账号+环境切换 | ✅ 已实现（API Key 密码框 + 保存） | 当前版为私有部署关键差异 |
| 设置-账户/设备/连接器/语音/快捷键/用量/保险库 | 设置页各 module（`BaseSettingsModule`） | 各模块独立开关与配置 | 各自写云端偏好或 Electron preferences | ❌ 大部分缺失 | |

---

## 3. 功能差距摘要（当前版 → 原版对照）

| 类别 | 原版 | 当前版 | 差距 |
|---|---|---|---|
| 发送链路 | canonical-chat v2 流式协议 + 云端 | OpenAI chat/completions（http post + retry） | 协议不同但等价可用 |
| 灵感 | 远程 Get ideas 菜单（`ideas.get`） | 本地 5 条文案轮换 `inspiration()` | **功能不对应点** |
| 附件 | 图片/文件/语音 3 类 + 拖放 + 粘贴 + 预览 | 无 | 缺失 |
| 语音 | 录音转写/语音转文字（voiceDictate） | 无 | 缺失 |
| 消息操作 | 复制/朗读/删除/点赞/反馈/重发/分享 7 件套 | 无 | 缺失 |
| 会话 | 云会话列表 + WebSocket 实时 | 本地 sessions.json + stash/switch | 架构不同但功能等价 |
| 托盘/快捷键/QuickChat | 完整原生层 | 无 | 缺失 |
| 多窗格（chat/pane/today） | 三栏框架 | 左栏+中央两栏，无独立 today 简报 | 部分 |

---

## 4. 数据落点证据（原版写什么）

| localStorage / 存储键 | 含义 | 证据位置 |
|---|---|---|
| `today.shell.lastOpalTab.{uid}` | 上次 opal tab | `2dhqcfyx467ii.js` `d="today.shell.lastOpalTab"` |
| `today.shell.lastOpalRoute.{uid}` | 上次 pane 路由 | 同上 `f="today.shell.lastOpalRoute"` |
| `today.shell.sidebarClosed.{uid}` | 侧栏收起标志 | 同上 `h=e=>...${p}.${e}` |
| `today:chat-v2:composer-draft` | composer 草稿（按会话） | `1_-14midy42dd.js` `tC="today:chat-v2:composer-draft"` |
| `today-chat-composer-state:v1:` | composer UI 状态快照 | 同上 |
| `today:web-device-id` / `today:indexeddb-user-id` | 设备/用户标识 | `00amjw54agx3s.js` / `0p2_e0ngs8n_y.js` |
| `today-runtime-traffic-lane` | 环境偏好（prod/dev） | `00amjw54agx3s.js` `o="lane"` |

## 5. 附注约束

- 本任务为**只读分析**：未修改 `main.rs/layout.rs/store.rs`；解包产物仅存 `%TEMP%`，未污染原版安装目录。
- main.rs 当前正由 R11 修改（DEF-06 修复相关），本任务未触碰任何代码文件。
- 主要证据文件路径见下表（E-028 附件）。

### 证据清单（E-028）

| 证据 | 位置 |
|---|---|
| app.asar 解包目录 | `%TEMP%\todaycn-asar-extract\` |
| web-runtime prod.asar 解包目录 | `%TEMP%\todaycn-web-runtime-extract\apps\web\` |
| 主进程托盘模板 `ShellTrayMenuTemplate` | `%TEMP%\todaycn-asar-extract\dist\app\app\index.js` L287347 起 |
| Node 入口 | 同目录 `dist\app\main\index.js` |
| web-runtime server 入口 | `%TEMP%\todaycn-web-runtime-extract\apps\web\server.js`（L8 `PORT`） |
| chat 主组件（composer/发送/灵感/附件/语音） | `%TEMP%\todaycn-web-runtime-extract\apps\web\.next\static\chunks\1_-14midy42dd.js`、`2mk06k-gzw90j.js`、`2873t5td6x2ig.js` |
| 托盘与 features 能力清单 | `%TEMP%\todaycn-web-runtime-extract\apps\web\.next\static\chunks\00amjw54agx3s.js` |
| opal 布局/tab/sidebar 状态 | `%TEMP%\todaycn-web-runtime-extract\apps\web\.next\static\chunks\14m4dmx5qgj7i.js`、`2dhqcfyx467ii.js`、`0p2_e0ngs8n_y.js` |
| 中文 i18n 全量文案 | `%TEMP%\todaycn-web-runtime-extract\apps\web\.next\server\chunks\ssr\1dvf_@todayai-labs_i18n_dist_locales_zh_json...js`（2188 key） |
| preload 桥安装 | `%TEMP%\todaycn-web-runtime-extract\apps\web\.next\static\chunks\1tb7fs29yfq-u.js`（`__DesktopWebExtendedAPI`） |
| 任务创建建议芯片 | `%TEMP%\todaycn-web-runtime-extract\apps\web\.next\server\chunks\ssr\apps_web_src_0btodn-o3v-i0._.js` |
| 当前版对照源码 | `C:\Users\28446\Documents\Craft Anything\todaycn\app\src\main.rs`（composer L350-399、rail L311-348、tasks L431-544、memory L546-630、diary L872-988、profile L632-680、设置 L682-762、会话 L765-870） |
| 会话存储 | `C:\Users\28446\Documents\Craft Anything\todaycn\app\src\sessions.rs`（SessionStore stash/switch/remove/sync_now） |
| 模型 API | `C:\Users\28446\Documents\Craft Anything\todaycn\app\src\api.rs`（OpenAI 兼容 `POST {base}/chat/completions` L37-42） |
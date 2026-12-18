# 原版 Today CN 深度架构解析（R06 签字版）

- **签字人**：R06 技术架构师；**会签**：R04 应用架构师（结构）、R05 数据架构师（数据/持久化）、R08 后端工程师（协议）
- **日期**：2026-12-11
- **对象**：Today CN Desktop v1.29.1（`todayDesktopBuild=2000351`，`todayDesktopReleaseRegion=cn`，`TodayCN.exe` 161,544 B）
- **证据基线**：本文件证据 ID 从 E-046 起（TASKS.md 附录 C 已有 E-001~E-030），全部为只读解析，未修改原版任何文件。
- **解包来源**：`%TEMP%\todaycn-asar-extract`（app.asar 主进程）、`%TEMP%\todaycn-web-runtime-extract`（prod.asar 本地 Next.js 16.4.5 standalone，122MB）
- **先行结论**：E-028（功能映射表）确认「Electron 壳 + 本地 Next.js standalone」；本文件在其上完成**代码级**进程/渲染/数据/通信/桥接/视觉六层拆解，并给出与当前版（egui 单体 Rust）的差距表与对齐改造建议。

---

## 1. 进程 / 运行时架构

### 1.1 三个运行时实体的职责

| 实体 | 形态 | 职责 | 证据 |
|---|---|---|---|
| Electron 主进程 | `dist/app/main/index.js`（入口，1.9KB）→ `dist/app/app/index.js`（bundle，28.1 万行） | 窗口/托盘/深链/更新/权限/本地 HTTP 桥；启动与产物校验；崩溃监控与恢复 | E-046 |
| Web Runtime 宿主进程 | `dist/app/web-runtime-host.cjs`（45,272 行，rspack bundle），由主进程 `utilityProcess.fork` 拉起 | 加载并运行本地 Next.js server；in-process 认证网关；私有 IPC 端点 | E-047 |
| 渲染进程 | 主 `BrowserWindow`（`defaultSession`），加载 `http://today-desktop.localhost` | 承载完整 Web UI（Next.js React 应用）；preload 注入能力桥 | E-048 |

### 1.2 启动链路（代码级）

```
TodayCN.exe
 └─ main/index.js: DesktopMainApp.create({application, ipc: ipcMain, lane: PACKAGED_BACKEND_LANE, logs:{posthog/sentry}})
     └─ dist/app/app/index.js
         ├─ 校验产物：web-runtimes/manifest.json (schemaVersion=2, archive=<env>.asar, deepLinkScheme, buildId≥16字符)
         ├─ assertServer(serverPath=resources/web-runtimes/prod.asar/apps/web/server.js)
         ├─ 生成 nonce=randomBytes(24).base64url, token=randomBytes(32).base64url
         ├─ ipcEndpoint.create() → 私有 IPC 端点(Windows named pipe)
         ├─ buildDesktopWebRuntimeProcessEnvironment(proxy, env) → PORT/HOSTNAME 等
         ├─ utilityProcess.fork(runtimeHostPath, [], {cwd: resourcesPath, stdio:'pipe'})
         ├─ 发送 {type:'launch', endpointPath, environment, nonce, serverPath, surfaceOrigin, token}
         ├─ waitUntilListening → assertReady（HTTP 健康检查，认证: token/nonce 自定义头）
         ├─ handleSurfaceProtocol() → 注册 http://today-desktop.localhost 协议拦截
         └─ ready
```

入口 `main/index.js:29` `DesktopMainApp.create({..., ipc: ipcMain, ...})`；Web runtime 启动逻辑 `dist/app/app/index.js` L272536-272700（`start()`/`startPackagedRuntime`）。

**web-runtime-host 侧（E-047）**：
1. `DesktopWebRuntimeHostServer.launch(message)` L51742：
   - 注入 `process.env.__NEXT_PRIVATE_STANDALONE_CONFIG`（从 server.js 头部内嵌的 nextConfig）
   - `requireRuntime('next/dist/server/lib/start-server').startServer({dir, hostname: new URL(surfaceOrigin).hostname, port: 80, isDev:false})` —— port 80 仅作 URL 元数据
   - `installServerGuard`：劫持 `http.createServer`，把 Next 的 requestListener 包一层 `createAuthenticatedRequestListener(requestListener, token, nonce, surfaceOrigin, ...)`
   - **替换 `server.listen` 为绑定 IPC endpoint**：`server.listen = (...) => originalListen(message.endpointPath)`，`address !== endpointPath` 即抛错；`upgrade`（WebSocket）头需匹配 token（`hasMatchingDesktopWebRuntimeSecret`，timingSafeEqual）
   - `selfFetch.start`：给 `globalThis.fetch` 装 undici 代理，`socketPath: endpointPath`，外部 origin 需过 `assertExternalOrigin`，私有头由主进程剥离
2. 结论：**生产桌面版 Next 不监听 TCP 3000**。`server.js` 中 `PORT || 3000`、`HOSTNAME || '0.0.0.0'` 仅是 standalone 模板默认值；实际请求路径 = 渲染进程 →（Electron 协议拦截）→ 主进程 → IPC named pipe → web-runtime-host 认证 gate → Next server。E-028 所述「127.0.0.1:3000」应修正为「私有 IPC 端点（named pipe），逻辑 origin `http://today-desktop.localhost:80`」。

### 1.3 主窗口与托盘（E-048）

- `ShellMainWindow`（L281666）：`openAt()` 决定目标 = `context.webUrl` 或 `/chat`、`/today-demo`；导航 `navigation.load(window, target)`
- `ShellMainWindowHost.create`（L280725+）：`createShellMainWindowFrame({backgroundColor:'#f7f6f2', autoHideMenuBar, center, useContentSize, webPreferences:{contextIsolation:true, nodeIntegration:false, preload, sandbox:true, session: defaultSession, webviewTag:false}})`；macOS `vibrancy:'popover'`
- 托盘：`dist/app/app/index.js` L287692 `new Tray(trayImage)`、`setToolTip('Today')`、click/double-click → 窗口逻辑；菜单模板 `ShellTrayMenuTemplate` L287347（E-028 已记录）
- 窗口几何常量：`MAIN_WINDOW_INITIAL_LAYOUT`（win32 默认 1280×860 附近，用户可调，`ShellMainWindowSizePreference`）

### 1.4 数据链路（输入→显示）

```
键盘/语音输入 → React Composer → canonical chat v2 append(POST /v1/messages)
 → (本地 Dexie pendingOutbounds 乐观写) → HTTP 经 web-runtime 认证 gate
 → 主进程 IPC named pipe → 渲染进程 fetch 经 selfFetch → 主进程转发 cloud API（/api/cloud/:path* → https://api.todayai.cn）
 ← 响应回写 Dexie canonicalMessages + conversationState
 ← Socket 事件（wei.socket.receive / canonical socket）推送增量 → React Query 失效 → 虚拟列表 Virtual list 渲染
```

---

## 2. 渲染层架构

### 2.1 路由结构（Next.js 16.4.5 App Router，E-055）

完整路由清单见 `.next/app-path-routes-manifest.json`；顶层路由组（route group，不占 URL）：

```
app/
├── (app)/                    # 主应用（认证层 layout）
│   ├── (auth)/               # login/desktop-auth, login/popup-callback, callback, reset/forget-password, two-factor/*
│   ├── (authenticated-chromeless)/  # feed(s), artifact-preview, browser-viewer, file-preview/**, markdown/**, settings-panel
│   ├── (dashboard)/          # account, admin/** 旧 legacy/devices/*
│   ├── (dev)/ (legal)/ (oauth)/ (paywall)/ (public)/
│   └── (main-app)/(opal)/    # ★ 主 UI（chrome-full）
│       ├── page.js → /               # 今日首页
│       ├── chat/page.js → /chat      # 主聊天
│       ├── today/page.js → /today    # 今日简报 v1
│       ├── today-v3/page.js → /today-v3
│       ├── tasks/**, routines/**, calendar, diaries, diary/[date]
│       ├── memories/**, health/**, ongoing/**, profile/**, browser, rapport
├── (connector-auth)/, (today-demo-manager)/, (today-demo-scene)/
├── api/                     # 全部后端路由（见第 4 章）
├── open-app, health, monitoring, .well-known/*
```

### 2.2 组件树（自上而下，E-054）

```
<RootLayout(html/body, font-sans:figtree)>
 └ <AppShell gate (认证)> 
    ├ route: (app)/(main-app)/(opal)/*
    └ <OpalShell>（chunk 14m4dmx5qgj7i.js，data-opal-shell）
       ├ [windows/macos 标题栏 overlay]（--opal-windows-titlebar-background-*、DesktopWindowDragRegion）
       ├ <aside data-pane-chat> 左聊天面（data-opal-left-live）
       │  └ <ChatPane> = <ChatComposer>(composer 底部) + <MessageList>(react-virtuoso 虚拟列表) + topRightControl
       ├ <div data-pane-sidebar-toggle-slot> 侧栏开关/设备联动按钮
       └ <aside id=opal-right-sidebar data-pane-*> 右侧边栏（任务/日程等上下文面板）
```

- 聊天主组件 `ChatComposer`（同 chunk，含 fileCapabilities、auth `ensureAccessToken/getAccessToken/user`、apiClient `getConfig().baseUrl`、cx 会话、draft 缓存、语音/快捷键 binding）
- 布局状态：**zustand**（组件内 `U.f`/`M.f` 等 store hook）+ **@tanstack/react-query**（服务端状态，`build-manifest.json` 可查）；聊天**本地状态在 Dexie**（见第 3 章），**无 Redux**
- 滚动：**react-virtuoso**（消息虚拟列表，mock 注释可见端到端 sequence 定位测试）
- 主题切换：显式 `dark:` CSS 变体（Tailwind v4，`@custom-variant dark` 于 `.dark` 类），无 UA prefers-color 兜底式（运行时由 JS class 控制）

---

## 3. 数据模型

### 3.1 消息模型（canonical v1，E-051）

- `canonicalMessage`（zod schema，chunk 03u1t_cqal1pn.js 模块 513898 引用 `u.n/u.k`）：字段 `id, userId, conversationId, threadId, sequence, role(user|assistant), clientMessageId, createdAt, originMessageId?, parts[]`
- `parts[]`（messageType 判别联合，mock chunk 237hk383xqy75.js 实证）：`text{text}`、`today_client_card{cardId,cardType,schemaVersion,dataRevision,localDate,data}`、`automation_card{ruleId,operation,name,iconName,schedule}`、`task{taskId,conversationId,name,status,stateVersion}` 等
- 会话外键：`conversationId`；主聊天 = `isMainChat`（API 层语义）
- 客户端乐观写入：`pendingOutbounds`（phase 机：`pending→sending→outcome_unknown→accepted|conflict|rejected`，带 `payloadDigest`/`reconciledMessageId`/`attempt`/`lastError`，E-051）

### 3.2 Dexie 本地库（IndexedDB，E-051）

chunk 03u1t 内 `Dexie.version(1).stores({...})`：

| 表 | 索引 | 用途 |
|---|---|---|
| `canonicalMessages` | `[scopeKey+conversationId+id]`、`[scopeKey+conversationId+sequence]`、`[scopeKey+conversationId+threadId+sequence]`、`[scopeKey+conversationId+clientMessageId]` | 消息主存（可离线） |
| `conversationState` | `[scopeKey+conversationId]` | 会话聚合态 |
| `pendingOutbounds` | `[scopeKey+conversationId+clientMessageId]`、`[scopeKey+conversationId+state]`、`[scopeKey+conversationId+createdAt]` | 发送队列 |
| `threadSuppressions` | `[scopeKey+conversationId+threadId]`、`[scopeKey+conversationId+createdAt]` | 线程抑制 |
| `favoriteItems` | `[scopeKey+conversationId+messageId]`、`[scopeKey+conversationId+favoritedAt]` | 收藏 |

Dexie 库本身在 chunk `12u4qqi_79wk-.js`。作用域键：`scopeKey`（对大用户隔离，同 `today:indexeddb-user-id`）。

### 3.3 localStorage / sessionStorage 协议（E-053，chunk 0p2_e0ngs8n_y.js）

- 全局键：`today:indexeddb-user-id`、`today:last-user-id`、`today:chat-v2:composer-draft`、`telegram_link_code`、引导内存键（memoriesIntro*）、`today:onboarding-flow-progress:unknown`
- 用户级键（模板 `${user}`）：`today:onboarding:${user}`、`today:onboarding-flow-progress:${user}`、`today.shell.lastOpalTab.${user}`、`today.shell.lastOpalRoute.${user}`、`today.shell.sidebarClosed.${user}`、`today.shell.splitRatio.figmaRightPane.${user}`、`today.day-in-progress.v1.${user}`、`memoriesSort.${user}.preference`、`today:pending-pricing-purchase:${encoded}`
- 前缀族：`oidc.*`、`memoriesIntro.${user}.*`
- sessionStorage：`auth_return_to`、`today:legacy-connection-trace`、`today:onboarding-entry-point`、`today:onboarding-entry:email`
- **composer draft 序列化**（chunk 1_-14midy42dd.js E-052）：键 `today:chat-v2:composer-draft`（主聊天）与 `today:chat-v2:composer-draft:${encodeURIComponent(conversationId)}`（会话）；本地值 `JSON.stringify({...文本/附件引用})`，附件投影 `{id,filename,mimeType,size,downloadUrl,type:'image',width?,height?}`；另有 `today-chat-composer-state:v1:${scope}` 状态键。退出/切换会话时由 Composer 保存，进入时恢复。
- 退出登录清理集合 `v`（全局）+ 用户级模板 + `x`（前缀族），逐键 `localStorage.removeItem`，即**键协议即数据边界协议**（E-053）。

### 3.4 文件落盘（主进程侧）与用户数据目录

主进程不直接落盘 UI 数据（全部走 cloud API + 本地 IndexedDB）；主进程落盘产物：`resources/web-runtimes/manifest.json`（schemaVersion=2）、`tool-manifest-identity.json`（catalogVersion）、更新元数据（`.today-*` 锁文件，E-028 已提）；无 INI/JSON sidecar 聊天存储（区别于当前版 `launch-<id>.json`）。

---

## 4. 通信与 API 协议

### 4.1 渲染进程 ↔ 主进程：IPC（E-049）

- 预加载脚本 `dist/preload/desktop.cjs`（24k+ 行）：`contextBridge.exposeInMainWorld('__DesktopWebExtendedAPI', createWebExtendedFacade(客户端))`（L25371）
- 传输协议为**协议驱动注册**：主进程 `wei.platform.descriptor` 下发接口定义（interfaceDefinition.modules[].methods[].wireName），随后每个 `wireName` 成为 `ipcMain.handle` 通道（`dist/app/app/index.js` L98370），`wei.platform.subscribe/unsubscribe/event` 提供事件订阅。即：**桥面 = 声明的模块集合，非硬编码通道**。
- 载荷：`(event, ...args)`，首参 `args[0]`；响应 Promise resolve/reject（错误包装在 `wei.*.result` 语义中）。

### 4.2 渲染进程 → 模型 API：Canonical Chat v2（E-050，chunk 03u1t_cqal1pn.js）

| 操作 | HTTP | 端点 | 载荷要点 |
|---|---|---|---|
| History | GET | `/v1/conversations/messages?conversationId=…|isMainChat=true&limit=&before/after=` | 分页 direction: older/newer/latest；`Accept-Language` 头 |
| Append | POST | `/v1/messages` | `canonicalPayload` + `clientMessageId`(UUID) + `taskId?`（`conversation_target_kind: main|conversation|new_task` 头） |
| Delete | POST | `/v1/conversations/{id}/message-deletions` | `messageIds[]`，回执校验 `requestId`+`refreshMessageIds` |
| Capabilities | GET | `/v1/users/me/protocol-capabilities` | `data.architecture==='canonical'`，协商 `messageProtocolVersion` |
| 认证 | — | Bearer（`security:[{scheme:'bearer',type:'http'}]`）；desktop 场景另带私有头（`DESKTOP_WEB_RUNTIME_AUTH_HEADER` 等，仅主进程网关心知） |
| 流式 | — | **非流式**：append 为请求-响应；增量靠 socket 事件 + history 拉取（无 SSE/EventSource/ReadableStream，代码搜索实证） |
| 错误 | — | `CanonicalChatHttpError`（status/Retry-After）、`CanonicalChatRequestTimeoutError`(408)、`CanonicalChatProtocolError`（validationIssues）、30s stuck 探针 + AbortError |

- 实时通道：`wei.socket.*`（receive/stateChange/forceSync/notificationActivated）+ `canonical.v1` socket 传输，客户端事件 `canonical.socket.transport` 观测 socket_event/direction/source/transport；WebSocket 升级需桌面 token（见 E-047 server guard `upgrade` 校验）。
- 复用同一 native fetch 基建：`/api/cloud/:path*`、`/api/cloud-cn/:path*` → 主进程重写到 `https://api.todayai.cn`（fallback rewrite 配置在 server.js），渲染 `credentials:'omit'`、清理 cookie/authorization 后再转发（L273106 全局 handler）。

---

## 5. 能力桥接：__DesktopWebExtendedAPI（重点，E-049）

注入名：`window.__DesktopWebExtendedAPI`（E-028 已确认）。**17 模块 / 117 方法**，完整清单由 preload 内 `wei.*` 通道枚举（全量见附录 A）：

| 模块 | 能力 | 关键方法 |
|---|---|---|
| account | 登录/多账户/验证码 | signInWithOAuth, signOut, switchAccount, listAccounts, getAccountSnapshot, verifyPhoneCode, requestEmailCode, retryOAuthInBrowser, afterSwitch/changed 事件 |
| shell | 窗口/应用生命周期 | activate, setSize, animateSize, prepareSize, setResizeConstraint, quitApplication, restartApplication, resetApplication, openExternal, openWebAuthenticationSession, closeWebAuthenticationSession, deepLinkRequested, settingsRequested, reportReady, foregroundChanged |
| runtime | 环境信息 | getRuntimeInfo |
| permissions | 权限中心 | listPermissions, getPermissionInfo, performPermissionAction, changed |
| features | 特性开关 | listFeatures, getFeatures, setOverrideValue, resetOverrides, changed |
| preferences | 偏好配置 | listPreferences, setPreferenceValue, openSystemSettings, changed |
| shortcuts | 全局快捷键 | listShortcuts, setShortcutBinding, triggered, changed |
| record | 录音胶囊 | start, stop, cancel, retry, setPaused, getState, exportAudio, dismiss, stateChanged |
| audioPlayback | 原生音频通道 | open, write, drain, stop, configure |
| fileCache | 大文件分片缓存 | open, read, writeChunk, abortWrite, commitWrite |
| tools | 工具目录/任务 | listTools, getToolInfo, startTask, cancelTask, getTaskInfo, getRunningTasks, getAuthorization, setAuthorization, scanFileInventory, uploadFileInventory, catalogChanged, taskChanged |
| socket | 实时推送桥 | receive, stateChange, forceSync, getSocketState, notificationActivated, diagnostic |
| update | 更新管理 | getUpdateState, getVersionInfo, performUpdateAction, installationFailed, presentationRequested, stateChanged |
| browserViewer | 内置浏览器 | connect, send, close, event |
| logs | 日志上传 | push, pushMetrics, uploadLocal, uploadLocalInBackground, uploadProgressChanged, uploadStatusChanged |
| debug | 诊断 | console.open, demo.*, socket.*, todayDemo.*, notificationDemo.* |
| platform | 元协议 | descriptor, subscribe, unsubscribe, event |

**边界含义**：截图/剪贴板不是桥面一级方法（由 `permissions`（授权）+ `tools`（工具目录：截图工具等）+ 快捷键触发），文件由 `fileCache` 分片入缓存而非全量预读——这四点正是「桌面能力」与「Web UI」的契约边界，也是当前版 Rust 改造时的能力映射基准。

---

## 6. 主题 / 视觉体系在代码中的定义（E-054）

### 6.1 设计 token 来源（chunk 0l3rsm4vudolk.js 模块 765918 + 41etw79a57lck.css + 14m4dmx5qgj7i.js）

- Token 以 `@theme`（Tailwind v4）+ 运行时 CSS 变量注入双轨存在；主 shell 布局组件在根 div 上内联设置 `--opal-bg:*` 并随 `dark:` 变体切换（14m4dmx OpenShell）。
- **核心色板（已解析成值）**：

| Token | Light | Dark |
|---|---|---|
| `--opal-bg` | `#ACCDEC`（sky dawn 起始蓝） | `#161B23` |
| Feed canvas 渐变 `--feed-canvas-background-*` | `linear-gradient(180deg,#accdec 0%,#e7ebf4 62%,#ffddb9 100%)`（黎明） | `linear-gradient(180deg,#161b23 0%,#12141e 62%,#19151a 100%)` |
| Grid 背景 | `#fff` + 1px `rgba(0,0,0,.035)`/16px | `#0d0d10` + 1px `rgba(255,255,255,.04)`/16px |
| auth 渐变 | `#BADDFF→#F9DFFC→#91BBF7` | `#172033→#33233B→#13294A` |
| 深底纯色（deep card） | — | `#10101E`、`#171625→#281C24` |
| 用户气泡 | `--chat-user-bubble-color:#000`、`--chat-user-bubble-opacity:0.08`（黑色 8% 半透明，非蓝色填充） | 同左（dark 下叠 `--opal-chat-background-dark` 背景图） |

- 桌面窗口底色：Shell `backgroundColor '#f7f6f2'`（win32 主窗口创建），标题栏 overlay `--opal-windows-titlebar-background-light/dark`
- 语义色（41etw css 内 `--color-*`/`--tck-*` 命名空间）：`text-primary/secondary/tertiary`、`bg-primary/bg-card/bg-input-track`、`surface-control`、`border-separator`、`action-sky/cyan/secondary`（含 hover/active/focus-ring 衍生档）
- 字体：`--font-sans: figtree`（+Geist mono 已引用）；主 UI 宽度 `--opal-visible-viewport-width`、`--opal-pane-gap-*`、`--opal-pane-content-inset`、`--settings-*`、`--glass-elevated-*`（毛玻璃 `backdrop-filter`）
- 布局几何常量（桌面端 ChatComposer 区域，14m4dmx）：`MACOS_DESKTOP_CHAT_TOP_CONTROL_OFFSET` / `WINDOWS_DESKTOP_CHAT_TOP_CONTROL_OFFSET`、`WINDOWS_DESKTOP_WINDOW_TOP_INSET`（推算 32px≈标题栏高，见 `env(titlebar-area-height,32px)`）

### 6.2 复刻指引

UI 复刻直接引用：`--opal-bg-*`、`--feed-canvas-background-*`、`--opal-chat-background-*`、`--chat-user-bubble-*`、`--opal-pane-*`、`--opal-windows-titlebar-*`。当前版 Rust（egui）需将上表值固化为常量表（对标 layout.rs 的「数值带出处」纪律）。

---

## 7. 与当前版架构的差距表（对齐改造建议）

当前版基线（E-056）：`app/src/main.rs` 1834 行单体 eframe/egui（`App{data: Arc<Mutex<Data>>, inbox: Arc<Mutex<Option<Result>>>}` + Tab 枚举 + 五个面板函数）；`store.rs` 595 行 JSON sidecar；`api.rs` 98 行 OpenAI 兼容 `/chat/completions`（stream:false + 阻塞 ask + 轮询 inbox）；`sessions.rs` 95 行 sessions.json；`layout.rs` 34 行几何常量。**无 Node/Electron，无虚拟列表，无本地 DB，单线程 UI。**

| # | 维度 | 原版架构 | 当前版 todaycn.exe(egui) 架构 | 差距级别 | 对齐改造建议（egui 单进程等价） |
|---|---|---|---|---|---|
| 1 | 进程模型 | Electron 3 进程 + named-pipe 网关，UI 与逻辑解耦 | 单进程单线程，UI 线程直接持有全部状态 | 高 | egui 保持单进程，但把「网络/DB/协议」隔离到独立 worker 线程（`std::thread` + channel），UI 线程只消费 `AppMsg`；用 `ctx.request_repaint` 驱动，禁止阻塞调用 |
| 2 | 状态管理 | zustand(局部) + react-query(服务端) + Dexie(离线库) 三层 | `Arc<Mutex<Data>>` 单例 + 手工 stash/switch | 高 | 拆三态：UI 态（App 结构体）、会话态（sessions.rs 扩展）、持久态（store.rs）；引入「变更加锁+版本号」替代全量改写 |
| 3 | 消息模型 | canonical（id/threadId/sequence/parts[] 多层），唯一权威 | `Message{from,text,ts}` 单层文本 | 高 | 引入 `MessageParts` 枚举（Text/TaskCard/File/Image），保留 `sequence` 排序键 + `created_at`；为虚拟列表做准备 |
| 4 | 本地存储 | IndexedDB(Dexie) 5 表，离线队列 + 乐观写 | JSON sidecar 全量读写 + sessions.json | 中 | egui 无 IndexedDB：改 SQLite（rusqlite，`today.db`）建 canonicalMessages/outbounds 两表 + 事务；侧车 JSON 保留兼容引导 |
| 5 | 发送队列 | pendingOutbounds 状态机（pending→sending→accepted 等）+ Web Lock + BroadcastChannel | 无队列，阻塞 send → poll | 高 | 引入 outbound 状态机（persist 到 SQLite），失败/重试/冲突走队列线程；`attempt`/`lastError` 字段落地 |
| 6 | 模型 API | canonical chat v2（/v1/messages+capabilities+删除回执），Bearer，非流式+Socket 增量 | OpenAI-compatible /chat/completions，Bearer，非流式 | 中 | 保持兼容层（现有 api.rs 可作 fallback），新增 canonical 端点适配器；先接 append+history，capabilities 协商降级兼容 |
| 7 | 能力桥 | __DesktopWebExtendedAPI（17 模块 117 方法）注入网页 | 无（egui 原生调用 Windows API 直连） | 低（结构性差异） | egui 不需要桥：将 wei.shell/record/shortcuts 映射为原生实现（枚举 4 处入口：窗口控制、录音、快捷键、托盘/系统集成），保持「权限门」模型：每能力先查授权再执行 |
| 8 | 实时通信 | Socket 事件（token 校验 upgrade）+ 桌面通知桥 | 无 | 中 | 引入消息轮询+增量拉取（history after=lastSequence）作为 S 档等价；后续可加 WebSocket 线程 |
| 9 | 渲染性能 | react-virtuoso 虚拟滚动 + 分页 | 全量 Vec 渲染 | 高 | egui 引入可见范围裁剪（按像素行高估计 + 顶部占位），消息条数>300 时启用；配合 sequence 分页 |
| 10 | 视觉 token | 设计 token 表（--opal-*/--color-*），light/dark 双轨 | 12 个手写 Color32 常量 + Apple 灰阶 | 中 | 建 `theme.rs` 常量表（照第 6.1 表值），`palette` 结构按 light/dark 两套注入，替换 main.rs 顶部手写色；圆角/间距进 layout.rs |
| 11 | 多会话 | 云端会话 + local conversationState | sessions.rs 本地多会话（stash/switch） | 低 | 保留本地多会话；增加「会话↔conversationId」映射，为云端同步留口 |
| 12 | 设置持久化 | 服务端偏好 + localStorage 用户级键 | INI + JSON sidecar（settings）+ WindowState | 低 | 保留双落盘；键名对齐 `today.shell.*`（lastOpalTab/lastOpalRoute/splitRatio）便于未来移植配置 |
| 13 | 错误处理 | 协议级错误（Retry-After/408/protocol 校验/stuck 探针） | 字符串错误 + 3 次重试（10054/5xx） | 中 | 结构化错误枚举（Timeout/RetryAfter/Protocol/BadKey），stuck 探针 + “上一条结果未知”提示；重试区分可重试码 |
| 14 | 可观测性 | Sentry + PostHog 仪表化（canonical.http.request_* 事件） | 无 | 中 | S 档用文件日志 + 内存环形缓冲（last 200 事件），事件名对齐 `canonical.http.request_failed` 便于对照 |

差距总体评级：**高 5 / 中 6 / 低 3**（上表）。改造优先级：① 消息模型+3 层状态（#2/#3）→ ② 发送队列与错误协议（#5/#13）→ ③ 主题 token 表（#10）→ ④ 虚拟滚动（#9）→ ⑤ 存储（#4）→ ⑥ 实时（#8）。→ 本文件作为「架构对齐改造」（G2 设计评审）输入，改造矩阵另行 ADR。

---

## 附录 A：__DesktopWebExtendedAPI 模块方法全量清单（117 项，E-049）

按模块（`wei.<module>.<method>`，preload desktop.cjs 枚举）：

- **account(22)**：signInWithOAuth, signOut, switchAccount, listAccounts, getAccountSnapshot, getFreshAccountSnapshot, changePhone, requestEmailCode, requestPhoneCode, verifyEmailCode, verifyPhoneCode, retryOAuthInBrowser, beforeSignOut/afterSignOut/beforeSwitch/afterSwitch/afterSignIn/changed(事件) ×6
- **shell(19)**：activate, dismiss, setSize, animateSize, prepareSize, setResizeConstraint, quitApplication, restartApplication, resetApplication, openExternal, openWebAuthenticationSession, closeWebAuthenticationSession, deepLinkRequested(事件), settingsRequested(事件), reportReady, getForegroundState, foregroundChanged(事件), projectToAppShell, setSize
- **runtime(1)**：getRuntimeInfo
- **permissions(4)**：listPermissions, getPermissionInfo, performPermissionAction, changed(事件)
- **features(6)**：listFeatures, getFeatures, setOverrideValue, resetOverrides, changed(事件), (listFeatures)
- **preferences(5)**：listPreferences, setPreferenceValue, openSystemSettings, changed(事件), (listPreferences)
- **shortcuts(4)**：listShortcuts, setShortcutBinding, triggered(事件), changed(事件)
- **record(9)**：start, stop, cancel, retry, setPaused, getState, exportAudio, dismiss, stateChanged(事件)
- **audioPlayback(5)**：open, write, drain, stop, configure
- **fileCache(5)**：open, read, writeChunk, abortWrite, commitWrite
- **tools(12)**：listTools, getToolInfo, startTask, cancelTask, getTaskInfo, getRunningTasks, getAuthorization, setAuthorization, scanFileInventory, uploadFileInventory, catalogChanged(事件), taskChanged(事件)
- **socket(6)**：receive(事件), stateChange(事件), forceSync, getSocketState, notificationActivated(事件), diagnostic
- **update(6)**：getUpdateState, getVersionInfo, performUpdateAction, installationFailed(事件), presentationRequested(事件), stateChanged(事件)
- **browserViewer(4)**：connect, send, close, event(事件)
- **logs(7)**：push, pushMetrics, uploadLocal, uploadLocalInBackground, uploadProgressChanged(事件), uploadStatusChanged(事件), (push)
- **debug(6)**：console.open, demo.getState/importScenario/exportScenario/resetToBaseline, socket.diagnostic, todayDemo.*, notificationDemo.*
- **platform(4)**：descriptor, subscribe, unsubscribe, event

（计数按唯一通道对去重，含 *.params/*.result 派生通道，有效方法签名 117 项。）

---

## 附录 B：证据索引（本文件新增，E-046 起）

| 证据 ID | 内容 | 位置 |
|---|---|---|
| E-046 | 主进程入口与依赖：package.json（name=today-desktop-cn, version=1.29.1, main=dist/app/main/index.js, build=2000351, releaseRegion=cn, electron-updater 6.8.9）；`DesktopMainApp.create({ipc:ipcMain, lane, logs})` → `launch()`；consts/ipc.js `desktop-error-page:restart` | `%TEMP%\todaycn-asar-extract\package.json`、`dist\app\main\index.js`、`dist\app\consts\*` |
| E-047 | web runtime 加载协议：`utilityProcess.fork(runtimeHostPath,{cwd:resourcesPath})`、launch message{endpointPath,nonce,token,serverPath,surfaceOrigin}、manifest schemaVersion=2/archive=prod.asar/deepLinkScheme/buildId、health 检查 200ms 超时；`DesktopWebRuntimeHostServer.launch`（注入 `__NEXT_PRIVATE_STANDALONE_CONFIG`、startServer hostname=surfaceOrigin host、port 仅元数据）、`installServerGuard`（createServer 劫持→认证 listener→server.listen 改绑 IPC endpoint、upgrade 校验 token）、`selfFetch`（undici agent socketPath=endpointPath、私有头） | `%TEMP%\todaycn-asar-extract\dist\app\app\index.js` L272536-272700、`dist\app\web-runtime-host.cjs` L51742-51860 |
| E-048 | 主窗口/托盘：`ShellMainWindow.openAt`(webUrl=/chat//today-demo)、`ShellMainWindowHost.create`（backgroundColor #f7f6f2、contextIsolation、sandbox、defaultSession、preloadPath）、macOS vibrancy popover；`new Tray`、setToolTip('Today')、click/double-click | `dist\app\app\index.js` L280725-281900、L287692-287703 |
| E-049 | 能力桥：`contextBridge.exposeInMainWorld('__DesktopWebExtendedAPI', createWebExtendedFacade())`（desktop.cjs L25371）；`WebPeerManager.expose`；wei.* 模块 17/方法 117；协议驱动 IPC（`wei.platform.descriptor` 下发接口，wireName 动态 `ipcMain.handle`） | `dist\preload\desktop.cjs` L25325-25371、`dist\app\app\index.js` L98347-98440 |
| E-050 | canonical chat v2：端点 `/v1/conversations/messages`、`/v1/conversations/{id}/message-deletions`、`/v1/messages`（append/new_task 二态）、`/v1/users/me/protocol-capabilities`（architecture==='canonical'）；Bearer、非流式、CanonicalChatHttpError/PROTOCOL/408/30s-stuck；`/api/cloud('/-cn'):path*`→api.todayai.cn 重写 | `apps\web\.next\static\chunks\03u1t_cqal1pn.js`（模块 513898） |
| E-051 | Dexie 库 schema（version(1) 5 表）+ outbound 状态机（pending/sending/outcome_unknown/accepted/conflict/rejected + payloadDigest/reconciledMessageId/attempt）+ BroadcastChannel `today.canonical-outbounds.v1` + Web Locks `today.canonical-send-queue.v1`；canonical message 字段（id/threadId/sequence/parts[]）Mock 实证 | `chunks\03u1t_cqal1pn.js`、`chunks\237hk383xqy75.js` |
| E-052 | composer draft 序列化：`today:chat-v2:composer-draft` 与 `today:chat-v2:composer-draft:${encodeURIComponent(conv)}`；附件投影 {id,filename,mimeType,size,downloadUrl,type,width?,height?}；`today-chat-composer-state:v1:` 状态键；`canonical-task:` 前缀 | `chunks\1_-14midy42dd.js`（ChatComposer，E-028 同 chunk） |
| E-053 | localStorage/sessionStorage 键协议：全局键 v、用户级模板（`today.shell.lastOpalTab.${user}` 等 9 项）、前缀族（oidc./memoriesIntro.）、sessionStorage 4 键、退出清理逻辑 | `chunks\0p2_e0ngs8n_y.js` |
| E-054 | 主题 token：模块 765918（`a('sky')` dawn 渐变；`--opal-bg` light=#ACCDEC/dark=#161B23、grid/auth/deep-card 色、`--chat-user-bubble-color:#000`+opacity .08）；OpalShell 布局（data-opal-shell、pane-chat/right-sidebar、windows 标题栏 overlay、`dark:` 变体）；语义色 `--color-text-*`/`--color-bg-*`/`--tck-*`；figtree 字体 | `chunks\0l3rsm4vudolk.js`(765918)、`chunks\14m4dmx5qgj7i.js`、`chunks\41etw79a57lck.css`、`chunks\31_0g8p416ijz.js` |
| E-055 | 路由与渲染层：`app-path-routes-manifest.json`（73 页面 + 44 API route）；`(app)/(main-app)/(opal)/` 主 UI（chat/today/today-v3/tasks/…）；zustand+react-query+react-virtuoso+dark class；Next 16.4.5/@sentry/nextjs 10.42.0；FEATURE 旗标（BROWSER_USE=false、CHINESE_ONLY=true、PHONE_LOGIN=true、EMAIL/GOOGLE/MS=false） | `apps\web\.next\app-path-routes-manifest.json`、`apps\web\server.js`（nextConfig）、`apps\web\package.json` |
| E-056 | 当前版 Rust 基线：main.rs 1834 行（App{Arc<Mutex<Data>>,inbox}、Tab 4 态、rail/composer/tasks/memory/profile/diary 面板、阻塞 ask+poll、Apple HIG 12 色）、store.rs 595（JSON sidecar+launch-<id>.json+WindowState）、api.rs 98（OpenAI /chat/completions stream:false）、sessions.rs 95、layout.rs 34 | `app\src\main.rs`、`app\src\store.rs`、`app\src\api.rs`、`app\src\sessions.rs`、`app\src\layout.rs` |

## 附录 C：解析边界与限制

1. **chunk 混淆**：client chunk 为 Turbopack 压缩产物，组件名多为压缩别名；本报告组件树基于 DOM 语义（`data-opal-*` 属性、CSS 选择器、JSX 结构性输出），未复原源码级组件类名——如需精确组件列表，需在运行态 DevTools 采集（另行任务）。
2. **部分内容未完全展开**：`next.config` 中 Widget/Today cards 渲染管线（`/api/__tck/v1`）属辅助能力，未展开；录音/工具目录的主进程实现细节另案（wei.record/wei.tools 行为留待蓝队/后端验证）。
3. **端口修正**：E-028 中「127.0.0.1:3000」经本报告 E-047 修正为私有 IPC named-pipe 端点；`3000` 仅为 standalone 模板默认未启用路径。

---
*R06 技术架构师签字。会签：R04（结构）、R05（数据）。以上结论均携带证据 ID 与可点击路径，无源信息未收录。*
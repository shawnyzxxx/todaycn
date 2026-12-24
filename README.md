<p align="center"><img src="app/src/today.png" width="88" height="88" alt="TodayCN 温润蓝应用图标"></p>
<h1 align="center">Today 私人版</h1>
<p align="center">在自己的电脑上，记下想法、安排任务、回看今天。</p>
<p align="center"><strong>Windows x64 · v0.1.0</strong>　|　Rust + egui　|　仅限个人本地学习</p>

![Today 对话工作区：左侧切换会话，中间记录想法，右侧查看任务、日记和记忆](app/ui-redesign/screenshots/chat-1195x799.png)

TodayCN 把会话、任务、日记和记忆放在同一个 Windows 桌面工作区。用 `Ctrl+N` 开始一条新记录，用 `Ctrl+K` 找回之前的会话。窗口缩小时，侧栏和工作面板可以收起，输入区仍然可用。

> **v0.1.0 是本地记录工具，不提供 AI 回复。** 发送和重发只会把消息写入本地会话。档位随消息保存；API 设置仅在本机校验地址与模型标识，不请求模型服务，也不需要密钥。

## 开始使用

1. 从 [Releases](https://github.com/shawnyzxxx/todaycn/releases) 选择 `TodayCN-v0.1.0-windows-x64.zip` 和 `SHA256SUMS.txt`。在下载目录用 PowerShell 运行 `Get-FileHash .\TodayCN-v0.1.0-windows-x64.zip -Algorithm SHA256`，与清单中同名条目比对。
2. 解压到本机目录，运行 `todaycn.exe`。首次打开时选择发送方式，点击「进入工作区」。本版本未做代码签名，请确认来源后再运行。
3. 关闭窗口会收起至托盘。双击托盘图标可恢复窗口；需要完全退出时，使用托盘菜单中的「退出」。任务提醒依赖程序运行，请勿用它承担关键提醒。

## 工作区

| 今日概览 | 设置 |
| :--- | :--- |
| ![查看待办、完成情况、日记和记忆](app/ui-redesign/screenshots/dashboard-900x600.png) | ![配置发送方式、窗口布局和快捷键](app/ui-redesign/screenshots/settings-900x600.png) |
| 先看今天的待办，再添加任务、写日记或保存一条记忆。 | 选择 Enter 或 Ctrl+Enter 发送；Shift+Enter 换行。 |

- **会话**：新建、搜索、切换、重命名和删除。可以粘贴图片、选择文件，或复制、引用和重发消息。
- **键盘操作**：`Ctrl+B` 切换侧栏，`Ctrl+,` 打开设置，`Esc` 返回或取消。
- **界面预览**：以上三张图均由程序在隔离空工作区离屏生成，不包含个人记录。

## 数据在哪里？

默认工作区是 `%LOCALAPPDATA%\TodayCN\Private`，可在启动前设置 `TODAY_WORKDIR` 指向独立的本机目录。会话与设置写入 `desktop-v1.json`，粘贴的图片保存在 `images` 下。选择已有文件时保留的是本地路径，备份工作区不会替你备份原文件。

本地保存不等于加密。请避免将工作区放进同步盘，也不要把它提交到 Git。备份前从托盘完全退出，再复制整个工作区以及需要保留的原附件。

## 从源码学习

使用 Windows x64、Rust stable（2021 edition）、MinGW-w64 的 GCC 和 `windres`，以及支持 OpenGL 的图形驱动。确保编译工具在 `PATH` 中。若使用完整开发仓库，请先检查 `app/.cargo/config.toml` 的本机链接器路径；精简源码包不包含此配置。依赖缓存齐备后，在源码根目录执行：

```powershell
cd app
cargo build --release --locked --offline --target x86_64-pc-windows-gnu
```

从 `app/src/main.rs` 进入窗口与托盘逻辑，`dialogue.rs` 管理会话界面，`desk.rs` 负责工作区，`data.rs` 负责本地存储。图标由 `build_icon.rs` 在构建时嵌入 EXE，无需另放素材文件。

## 知识产权与使用范围

**© 2026 shawnyzxxx。** 本项目原创部分仅供个人在本机进行非商业源码阅读、编译、修改和学习验证。未经另行书面授权，不得商用、再分发、改名发布或搭建在线服务，请保留原作者署名和权利声明。

这是**限制用途的源码学习许可**，不是 OSI 定义的开源许可证。图标与品牌不授权独立复用。第三方组件和字体的权利归各原权利人所有，适用各自许可。详见 [使用许可](LICENSE) 和 [第三方声明](THIRD_PARTY_NOTICES.md)。

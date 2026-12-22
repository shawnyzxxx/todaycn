# 开发环境档案（ENVIRONMENT）——TodayCN 项目

> 最后更新：2026-12-19（由 Lobe AI 修复后建立）
> 此文件用于开发助手快速确认本机工具链状态，**不要删除**。

## 一、Rust 工具链（已修复 ✅）

| 项目 | 状态 | 说明 |
|---|---|---|
| rustc | `1.100.1 (20ddd0171 2026-11-25)` | 实测可运行 |
| cargo | `1.100.1 (3acc79c0c 2026-11-05)` | 实测可运行 |
| rustfmt / clippy | 均可用 | 已补齐 |
| 工具链 | `stable-x86_64-pc-windows-gnu` | rustup 默认工具链 |

### 关键路径
- rustup 代理/二进制目录：`C:\Users\28446\.cargo\bin\`（`cargo.exe` 等已用真实二进制补齐）
- 工具链真实目录：`C:\Users\28446\.rustup\toolchains\stable-x86_64-pc-windows-gnu\bin\`
- 用户 PATH 已包含 `C:\Users\28446\.cargo\bin`

### 历史故障（2026-12 期间）
`.cargo\bin` 下所有 rustup 代理（cargo/rustc/rustfmt 等 13 个 exe）曾为 **0 字节**，导致 `cargo check`、`.\build.cmd` 全部不可用。
修复方式：删除 0 字节文件后，从工具链真实目录复制真实二进制回 `.cargo\bin`（含 `rustc_driver-*.dll`、`libgcc_s_seh-1.dll`、`libwinpthread-1.dll`）。

### 历史故障 2（2026-12-20）：sysroot 指向 .cargo 导致 E0463「找不到 core/std」
**现象**：`cargo test` 报 `error[E0463]: can't find crate for core` / `std`，提示"target may not be installed"。
**真相**：不是缺 target（`x86_64-pc-windows-gnu` 已装、标准库文件齐全），而是把真实 `rustc.exe` 复制到 `~\.cargo\bin` 后，rustc 依据自身 exe 位置推断 sysroot = `C:\Users\28446\.cargo`，在 `~\.cargo\lib\rustlib\x86_64-pc-windows-gnu\lib` 找不到 libstd/libcore。之前 `cargo check` 秒过只是命中增量缓存，`cargo test` 真正重新编译才暴露。
**修复方式**：在 `~\.cargo\lib\rustlib\x86_64-pc-windows-gnu` 创建 **Junction**，指向真实工具链标准库目录：
```powershell
New-Item -ItemType Junction -Path "$env:USERPROFILE\.cargo\lib\rustlib\x86_64-pc-windows-gnu" -Target "$env:USERPROFILE\.rustup\toolchains\stable-x86_64-pc-windows-gnu\lib\rustlib\x86_64-pc-windows-gnu"
```
**验证**：`cargo test` 21/21 通过（0.75s）；`.\build.cmd` release 构建 2.48s，EXIT=0。
**注意**：环境变量 `RUSTC_SYSROOT` 无效（rustc 不读取），不要用；junction 是正解。

### 注意事项（避免复发）
1. 不要再用 `rustup toolchain install --force` —— 会卡在 rustup 自更新，且不重建 0 字节代理。
2. 若再次发现 0 字节：先 `Get-ChildItem $env:USERPROFILE\.cargo\bin | Where Length -eq 0`，删除后按上文从工具链目录复制真实文件。
3. 构建命令用 `<cargo路径> build --release` 还是 `.\build.cmd` 均可，`build.cmd` 已正常。
4. 若 `cargo test` 报 E0463（找不到 core/std）：不要怀疑缺 target，检查 `~\.cargo\lib\rustlib\x86_64-pc-windows-gnu` junction 是否还在，重建即可。

## 二、Git 元数据（已修复 ✅）

| 项目 | 状态 |
|---|---|
| 仓库根 | `C:\Users\28446\Documents\Craft Anything\todaycn` |
| 首次提交 | `bb57a51 chore: baseline snapshot for todaycn dev`（2026-12-19 建立基线） |
| .gitignore | 已忽略 `target/`、`release-archive/`、`*.log`、`*.txt` 等 |
| git 用户 | shawny / 2844684764@qq.com |

- 现在可以用 `git diff` / `git status` 辅助审查改动；基线提交之后的新改动即为工作区变更。

## 三、项目构建入口

- 项目根：`app/`（Cargo.toml 在 `app\Cargo.toml`）
- `app\build.cmd`：`cargo.exe build --release > build_out.txt 2>&1`
- `app\build_debug.cmd`：`cargo.exe build > build_debug_out.txt 2>&1`
- cargo 走清华镜像（`app\.cargo\config.toml`），linker 指向 `C:\mingw64winlibs\mingw64\bin`
- 验证：`cargo check` 于 `app\` 执行，2~3 秒内完成（增量缓存），退出码 0。
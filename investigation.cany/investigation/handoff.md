# Handoff

DONE. app/ builds clean and --screenshot works (verified 3x, non-blank 1216x808 PNG, exit 0).

Built: app/src/main.rs (UI: three columns, tabs 任务/记忆/profile, task cards with schedule + switch, memory list, profile page, composer, 灵感 chips, settings window for base_url/key/model), app/src/store.rs (all data in one local JSON beside the exe), app/src/api.rs (POST {base_url}/chat/completions, Bearer key, off-thread), app/MECHANICS.md, app/mechanics.json.

TOOLCHAIN TRAPS (important for the next agent):
- Rust is installed via Tsinghua mirror, gnu toolchain. cargo is at C:\Users\28446\.cargo\bin\cargo.exe — invoke it with the FULL path. `set PATH=...&cargo build` fails with "command line too long" because the inherited PATH is enormous.
- The rust-mingw component ships an INCOMPLETE MinGW (no as.exe/cc1.exe, and re-adding the component does not fix it). A full winlibs MinGW was extracted to C:\mingw64winlibs\mingw64\bin and app/.cargo/config.toml pins it as linker/ar with a minimal [env] PATH. Do not delete that folder or those config keys.
- crtbegin.o/crtend.o were hand-made as 20-byte empty COFF objects in the toolchain's self-contained dir.
- GitHub is unreachable; use mirror.nju.edu.cn for GitHub releases, and the tuna sparse index for crates (already in config.toml).
- Console is GBK: write output to files and read with build_file_read. `build_command_run` exit codes can be stale — use shoot.cmd (start /wait) to get a true exit code because a bare `cmd& echo %ERRORLEVEL%` reports the echo's.
- A standalone .ps1 with a path argument works; passing absolute paths with spaces to `powershell -File` can mangle them, so hardcode paths inside scripts.

SCREENSHOT MECHANICS: capture happens INSIDE App::update (looking for egui::Event::Screenshot), not on a background thread — a thread missed the event. After 120 frames it sends ViewportCommand::Screenshot, retries up to 60 times, 30 s deadline.

REMAINING KNOWN GAPS (real but non-blocking): the task scheduler is calendar-suggestive only (the "每天 14:36" badge is decrypted/estimated, no real timer fires tasks); there is no 日记 page yet; the chat thread is one conversation, no thread list; layout is estimated from one screenshot so it is close but not pixel-exact. mechanics.json marks estimates with "estimated": true where applicable.

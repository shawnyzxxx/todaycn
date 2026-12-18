# Mechanics — Today (private rebuild)

> **Read this as a map, not a measurement.** Every row below was read out of code — the launcher with Ghidra, the rebuild by reading `app/src/main.rs` line by line — not by watching either program run. A value written down here is not proof the program uses it: where a rule exists in the code but nothing on the run path calls it, the row says so, in those words. Anything marked `estimated` is an inference, not a reading.

What the original is, from evidence:

* `TodayCN.exe` is an Electron shell (Chromium `Chrome_WidgetWin_1` window titled "Today", see `capture/ui-tree.json`) whose UI is a Next.js web bundle shipped inside `resources/web-runtimes/prod.asar` (5 148 files, `apps/web/.next/...`). The window measures **1195 × 799 px** as shipped; the design/capture frame is **1216 × 808 px** — the +21 / +9 px difference is the window border. Both numbers are in *Window and layout*.
* `TodayCN.exe` itself is only a **launcher**: it works out its own folder, reads a small config file, spawns the bundled Electron runtime, and watches the child. Everything the screens do happens in the bundle; everything the *launcher* does is below, decompiled with Ghidra (addresses are RVAs in the shipped exe, image base `0x140000000`).
* Model, accounts and sync run on a server, so the original needs a login and the network. This rebuild keeps the same screens, stores everything locally, and sends model calls only to an OpenAI-compatible endpoint the person configures.

## Launcher behaviour (decompiled)

| # | What it does | Function | Rule as it actually is |
| --- | --- | --- | --- |
| L1 | Finds its own folder | `FUN_140005520` | `SHGetFolderPathW(CSIDL_LOCAL_APPDATA)` + literal `L"\\Today"`, and the module path's folder for resources. Every other path is built from these. |
| L2 | Config folder | `FUN_140005520` | `%LOCALAPPDATA%\Today` — created if missing. |
| L3 | Config file | `FUN_140002550` | `<that folder>\<install folder base name>.ini`, built with `L"%ls.ini"`; for this install that is `Today CN.ini`. |
| L4 | Config dialect | `FUN_140002550` | Plain Windows INI. `[update]` → `previous` holds the previous launch id (`GetPrivateProfileStringW`). The secret store is searched under the key names `apikey`, `api_key`, `api-key`, `privatekey`, `private_key`, `private-key` (all six are in `.rdata`, `ev_e921d9…`), so any spelling a build wrote is understood. The function that actually reads them was **not located**; `FUN_14000e200` and `0x14000d1c0`, credited by an earlier draft, are Sentry telemetry, not config readers. |
| L5 | Last-good-launch pointer | — | `[update] previous` is read **before** anything else, so the next start can fall back to the last run that worked. `FUN_140002550`, credited by an earlier draft, only builds the INI file name (`L"%ls.ini"`) and reads no value. |
| L6 | Launch id | `FUN_140005db0` | `CoCreateGuid` → `StringFromGUID2` → `CharLowerBuffW`: a GUID with '-' kept every 8-4-4-4-12. Validated at `0x1400061ad`: exactly `0x24` chars, '-' at 8/13/18/23, else `[0-9a-f]` — upper case is rejected, not lowered. |
| L7 | Launch record | `FUN_140005520` | Writes `<folder>\launch-<id>.json` next to the config, one per run. |
| L8 | Environment handed to the child | `FUN_1400053c0` | Five variables: `TODAY_WINDOWS_BOOTSTRAP_FALLBACK`, `TODAY_STARTUP_FUNNEL_ID`, `TODAY_STARTUP_FUNNEL_STARTED_AT`, `TODAY_STARTUP_FUNNEL_EXCLUDED`, `TODAY_NATIVE_UPGRADE_LAUNCH_ID`; the launcher also reads `ELECTRON_RUN_AS_NODE`. `FUN_1400020f0`, credited by an earlier draft, only picks which exe to start and sets no variable. |
| L9 | Spawn | `FUN_1400053c0` | `CreateProcessW` on the bundled runtime with the built command line. |
| L10 | Single instance | `FUN_140004210` | **No mutex, no window lookup.** The function probes the updater lock with `CreateFileW(L".today-update.lock", 0x80000000, share 7, 3, 0x200000)` (ev_b24337b3…); the original has no mutex-based single-instance code at all. |
| L11 | Update-result check (no task firing) | `FUN_140003950` | **No task firing anywhere in the launcher.** The function validates and recovers an update result: `.today-latest` GUID, `<id>.ini` keys `[update] id/result/build`, then `.today.recovered` / `.today.shown` (ev_6b6a3a93…). |
| L12 | Retry ladder | `0x140013d70` (data) | `100, 250, 500, 1000` ms — the staged waits between a failed spawn and the next try, indexed 0–3 with an upper bound of 4. The four numbers are read straight out of the binary; **the order in which they are applied is inferred from that table, not proven by a call site**. |
| L13 | Argument handling | `FUN_14000b550` | The only flag the launcher itself consumes is `--today-startup-dialog-report`, matched by a 29-character `wcsncmp`; everything else is picked up by `CommandLineToArgvW` and passed through to the runtime, so a user can add Chromium switches without a rebuild. |

## Window and layout

| Item | Value | Where it comes from |
| --- | --- | --- |
| window client size (original, as shipped) | **1195 × 799 px** | `capture/ui-tree.json`, the live window frame |
| window size (design / capture frame) | **1216 × 808 px** | pixel scan of `capture/window.png`; `ev_a573415f…`, `ev_cd55ccfa…` |
| the difference | +21 px wide, +9 px tall | non-client border: the capture frame includes it, the client-area read does not. Both numbers are correct; they measure different rectangles. |
| the rebuild's window | 1216 × 808 px, minimum 900 × 600 | `app/src/main.rs`, `ViewportBuilder::with_inner_size([1216.0, 808.0])` / `with_min_inner_size` — deliberately the design frame, so screenshots line up 1:1 (tool return, no ev id) |
| three columns (栏) | conversation rail 595 px, detail panel 600 px, plus a 20 px title strip | pixel scan of `capture/window.png` (separator column x=594, strip rows 0-19) |
| title strip | dark `#383838`…`#1f1f1f` band across the top | same scan |
| detail panel header | tabs 任务 / 记忆 / profile name at y≈56, header rule at y≈95 | OCR of the crop at y=20..90; `ev_acb8ba6f…` |
| rail bottom band | **13 px, `C_BEAN` `#edeae4`** | `app/src/main.rs`, `rail()`: a filled strip along the rail's own lower edge. Rebuild detail read from the code, not from the capture (tool return, no ev id) |
| rail right edge | **9 px, `C_SEP` `#e7ecef`** | same file: `layer_painter(Order::Foreground, Id("sep"))`, its vertical span clamped to `max_rect() ∩ clip_rect()` so it stops at the composer instead of running to the window bottom (tool return, no ev id) |

The two strips live inside the rail panel, not in columns of their own: the separator the pixel scan finds at x=594 is this 9 px edge, and the 13 px band is painted first, so the edge wins where the two overlap.

## Colours and type

| Item | Value |
| --- | --- |
| panel background | `#f5f5f5` |
| conversation rail | `#fbfbfa` |
| card fill / bubbles | `#ffffff` with a 10 px radius |
| card border | 1 px `#e4e4e4`, inner padding 12 px all round |
| accent (active tab, links, primary button) | `#2069cc` |
| secondary text | `#8c928e` |
| body text | 13 px, line pitch 22-23 px |
| headings inside cards | 15 px semibold |
| tab labels | 15 px, active one accent + 2 px underline |

## Task cards

A card is `card()`: `Frame::none()` filled `#ffffff`, corner radius 10 px, a 1 px `#e4e4e4` border, and 12 px inner margin — width follows the panel. Inside, the text uses four different sizes in all. The table below lists the three `⏱` / `🕘` pieces (14, 15 and 12 px); the bold title below them is 15 px and the single detail line 13 px:

| Element | Size | Colour | Note |
| --- | --- | --- | --- |
| leading `⏱` (U+23F1) on the card's first line | **14.0 px** | `#8c928e` | the small clock that opens a task card |
| `⏱` used as a section-heading marker | **15.0 px** | `#8c928e` | matches the 15 px semibold heading beside it, so the marker and its title sit level |
| the time row — `🕘` (U+1F550) + one space + the schedule text, e.g. `🕘 每天 14:36` | **12.0 px** | `#8c928e` | always one px size smaller than the body, so the time reads as a subtitle |

Then a bold 15 px title, a single 13 px muted `detail` line (not several — the card shows one description line only), and, on the right of the card, a switch. Task cards are stacked **8 px** apart, and the summary card above them is followed by **10 px**. A stopped task keeps its schedule line and shows the switch off.

Sizes above are read from `app/src/main.rs` (task-card builder); the 16 px figure this sheet carried earlier was an estimate from the screenshot and was wrong — the icon is text, drawn at 14.0 / 15.0 / 12.0 px in the three places it appears (tool return, no ev id).

`+ 新任务` is the third branch of the panel's `if / else if` chain and is drawn only while `new_task.is_none()`, as a 13 px accent `frame(false)` label — the same treatment the other add-links get, so it reads as a link rather than a button. One press fills `new_task` with `("", "", "每天 14:36")`: the title and the detail start blank, the schedule row arrives pre-filled with the very string the panel already shows in its time rows, so the common case is one typed line and a click. All three fields open together — `要我做什么` (title, one line), `具体一点` (detail, one line) and `每天 14:36` (schedule, one line) — with two ordinary `ui.button`s underneath, `加进列表` and `取消`; neither is `add_sized`, so both size themselves to their label like every button in the app except the two fixed-size ones listed under Composer.

`取消` runs `cancel_task`, which does one thing only: `self.new_task = None`. The three typed strings go with it, with no confirmation and no undo — the same instant, same-frame drop as the three pages' `✕` deletes. `加进列表` pushes `Task { …, enabled: true, last_fired: None }` and calls `save()` in the same frame, so the new card appears at once, already switched on, and stays unfired until `tick_schedule` next passes its minute; a schedule string `schedule_window` cannot parse simply never fires, and nothing warns you. Spacing matches the cards: 8 px after the form, and the panel closes with a 12 px tail. This whole interaction is a rebuild invention (tool return, no ev id): the original's own task-creation UI was not located in the shipped bundle, so the fields, their hints and the branch order are ours, recorded as `estimated` in `mechanics.json`.

## Composer and send

The composer is not floating: it is `TopBottomPanel::bottom("composer").exact_height(67.0)`, pinned inside the 595 px conversation rail, with a **2 px** `#e4e4e4` (`C_LINE`) rule drawn along its **top** edge so the rail's last bubble never touches the input. The rule is painted straight onto the panel with `layer_painter(Order::Foreground)` under `Id("line1")`, spans `cr1.left()` → `cr1.right()` (clipped to the composer's own rect, so it stops exactly where the rail does) and uses `y1 = r1.top().round()` — rounding the top so the line falls on a whole pixel and does not blur across two. This **2 px** weight is deliberate and different from the header's rule, which is **1 px** `C_LINE`: the header underlines the tabs lightly, the composer separates the input more firmly because it is the edge the eye keeps returning to while typing.

| Piece | How it is built |
| --- | --- |
| `+ 灵感` | a 12 px muted `frame(false)` button; pressing it runs `self.draft = inspiration()` — it **replaces** the draft outright (not insert, not append), so anything half-typed in the box is discarded in favour of the inspiration line. See `## Inspiration (灵感)` for the five-line pool |
| the input box | `TextEdit` at `ui.available_width() - 74.0` wide (74 px reserved for the send button and its gap), margin 10 × 8, hint `和 {agent_name} 说点什么` |
| 发送 | `add_sized([56.0, 32.0], Button::new("发送"))` — white text, `#2069cc` fill, 8 px radius |
| how Enter works | `lost_focus() && key_pressed(Enter)` — the box must lose focus in the same frame Enter arrives, so Enter both commits the text and sends it; the button sends on click |

`add_sized` — the fixed-size button helper — is used in exactly **two** places in this build: `composer` at `[56.0, 32.0]` and `settings_window` at `[80.0, 30.0]`. Every other button uses `ui.button` and sizes itself to its text.

What `send()` does, in the order it does it:

1. **No re-entry.** Trims the draft; if it is empty, or `pending == Pending::Waiting` (a reply is still in flight), it returns untouched — the draft is kept, nothing is sent twice.
2. **Local first.** Clears the draft, pushes the `Sender::User` message into `data.messages`, saves the file, then assembles the request: settings, `profile_about`, and the message list.
3. **The running-tasks line.** If any task is `enabled`, the titles are joined with `；` and inserted into the history at **index 0** as `（正在为我做的定时任务：{brief}）` — first in the list, ahead of every message, so the model sees the person's standing routines before the first thing they said.
4. **Off the UI thread.** `pending` becomes `Waiting`, the API call runs on a spawned thread, and the result comes back through `inbox`.
5. **Failure is visible, not silent.** `Err(e)` pushes the assistant bubble `（没发出去：{e}）`, then saves and returns to `Idle` — an error looks like a message, never like a hang. While `Waiting`, the rail shows `正在想…` at 12 px muted and each frame sleeps 40 ms.

## Inspiration (灵感)

**One chip card, four labels.** `chips()` draws a single card and stops there: the rail calls it only after the first assistant message exists, so the card appears once and not again as the chat grows. The card is `C_GLASS_CHAT` — the same translucent grey the assistant bubbles use — rounding 10, `Margin::symmetric(12.0, 8.0)`, `set_max_width(430.0)`. Inside it, on one line, four labels at 12 px:

| Label | Colour |
| --- | --- |
| `✦` | accent |
| `试一试` | accent |
| `·` | muted |
| `看更多灵感` | muted |

The row is spaced **8 px** vertically, and the card is followed by another **8 px** before what comes next. Keep that apart from the bubble rule: bubble padding is `Margin::symmetric(12.0, 9.0)`, so a chip card is vertically one pixel tighter than a bubble. Both numbers come from the same file and differ on purpose.

**Where the five lines come from.** A fixed pool of five Chinese sentences, picked by `unix second % 5` — deterministic, and it rotates with the clock rather than at random. If the system clock can't be read it falls back to the first line.

**`+ 灵感` replaces the draft.** It lives in the composer (see the composer section): `self.draft = inspiration()`. It **overwrites** whatever is in the text field — it is not an insert and not an append. Anything typed and not sent is lost when the button is pressed.

## Memory (记忆)

**Structure, top to bottom** (all of it read from `app/src/main.rs`; tool return, no ev id):

* A vertical `ScrollArea` with `auto_shrink([false, false])`, opening with 12 px of space.
* Title `{agent_name} 的记忆` at 15 px semibold — a **bare `ui.label`**, not wrapped in a `card()`. The task page and the diary page both put their heading inside a card; this page is the one that does not. Subtitle `它越了解你，就越能帮到你。改完按保存。` at 12.5 px muted, then 8 px.
* A hint line `下次反思：今晚约 3 点。` at 12 px muted, hardcoded — it is a fixed string, so it is marked `decorative: true` in `mechanics.json`. The original's own string table carries this line (`prod.asar`); the rebuild only reproduces the text, it does not run a reflection job. Then 10 px.
* The list. Each entry is a card: an `O` bullet at 12 px muted, the title at 14 px semibold, and a right-aligned `✕` (`Button::new("✕").frame(false).small()`) laid out `right_to_left` with `Align::Center`. Inside the card the body sits at 12.5 px muted, then 4 px, then the meta line at 11.5 px muted. Cards are separated by 8 px.
* Deleting happens **outside** the row loop (`remove(i); save();`): one click, same frame, no confirmation dialog and no undo.
* With no editor open, a `+ 添加一条` action at 13 px accent, text-only. It is drawn only in the third branch of the panel's `if/else if` chain and only while `new_memory.is_none()`, and clicking it opens an empty form rather than a pre-filled one.
* The add form, inside a `card(...)`: a single-line field hinted `标题`, a multi-line field hinted `内容` at 3 desired rows, then `保存` and `取消` as plain `ui.button` — they size to their text. `保存` pushes a `Memory { title, body, meta: "手动添加".into() }`, saves and closes the form; `取消` only clears the editor state.
* The panel ends with 12 px.

**One honest mismatch.** The subtitle says `改完按保存。` — but no card carries an edit state or a save button; the only control on a card is `✕`. The sentence is copied verbatim from the original's copy, and the behaviour this rebuild implements is: add a line, or delete a line. Do not read a per-entry edit path into it.

## Diary (日记)

**Where it lives.** The rebuild makes the diary the **third tab** in the detail panel's header, so the four tabs read 任务 / 记忆 / 日记 / `{profile_name}`. The original shipping bundle also contains a standalone `/diaries` page; the tab is the route this rebuild took, because the header is what the capture actually shows. Two words to keep apart, used below: a **栏** (column) is one of the three side-by-side regions of the window — rail, detail panel, strip; a **标签** (tab) is one of the four buttons at the top of the detail panel. The diary is a 标签, not a 栏.

**Layout, top to bottom** (all of it read from `app/src/main.rs`; tool return, no ev id):

* A title card: `{agent_name} 的日记` at 15 px semibold, then `一天一篇，只留在这台电脑上。` at 12.5 px muted.
* An editor card that is **always drawn** — it is a standing `card` whose first row is always the label `写一篇` at 13 px semibold; whether the form below it appears is gated by `self.new_diary.is_some()`. While writing, the card shows two inputs: a single-line date field hinted `2026-12-07` at full panel width, and a multi-line body field hinted `今天……` at 5 desired rows. Below them `保存` and `取消`, both plain `ui.button` — they size to their text, unlike the two `add_sized` buttons above. With no editor open, the same card draws `+ 写日记` instead: a button at 13 px accent, text-only (`.frame(false)`), added only inside the `else if` branch that runs when `new_diary` is `None`; clicking it pre-fills the date with today's key (`YYYY-MM-DD`) and leaves the body empty.
* Spacing down the panel: title card, then **10 px**, then the editor card, then **10 px**, then the list.
* The list. Empty state is one card reading `还没有日记` at 12.5 px muted. Otherwise entries are sorted by `date` **descending as plain strings** (which for `YYYY-MM-DD` is the same as newest first), and each is a card: the date at 14 px semibold on the left, a right-aligned `✕` (`Button::new("✕").frame(false).small()`) on the right, then the body at 12.5 px muted. Each entry card is followed by 8 px of space; the panel ends with 12 px.

**Rules the diary follows:**

* `保存` writes only when **both** date and body are non-empty after trimming. An empty input does **not** clear the editor — the text stays put so nothing is lost by a mis-click.
* Same date twice overwrites that entry's `body` instead of adding a second one; a new date appends `DiaryEntry { date, body }`.
* `✕` removes the entry and saves in the **same frame** — `self.data.diary.remove(i); self.data.save();` — with no confirmation step. The list is indexed, so the removal is by position, not by matching text.
* `取消` only closes the editor; the typed text is dropped.
* The fields are **controlled**: on every frame that no button was pressed, whatever is in the boxes is written back into `new_diary`, so the editor survives a repaint.

**What was actually measured, not just read** (frozen, do not overwrite; re-runs go to a new filename):

* `shots/sideverify.txt` — an empty diary adds no key: `delta_bytes=0`, `sha_unchanged=true`; the real sidecar file is not rewritten by a run; the process survives 10 s and is closed cleanly.
* `shots/diaryround.txt` — the file grew `1769 → +77 → 1850` bytes after one diary entry, `json_parse=ok`, `diary_after_run=True`, and `messages_after=3` / `tasks_after=3` / `profile_about_after=True` (the diary did not disturb the neighbours). Restored afterwards to 1769 B, SHA `e5f8dfd3…aaf163`.
* `shots/diarycheck.txt` — the picture taken with an entry present: `1216 × 808`, `distinct_colors=508` *(historical figure — superseded by `shots/prove.txt`, which counts `1302` distinct colours, `66.5 %` non-blank = `653,424 px`; the older six numbers `20626 / 16753 / 15277 / 2414 / 447 / 508` came from an earlier, much smaller probe and are not the current state)*, and all three column fills present (`251,251,250` > `255,255,255` > `245,245,245`), so the layout survives the extra content.
* `shots/shot_diary.out.txt` — `exit=0` / `FILE OK` for that capture.

**The diary page on its own.** `shots/t_diary.png` (211,764 bytes, 1216×808) is a diary-only capture: `--tab diary` was passed alongside `--screenshot`. `--tab` chooses which tab a capture opens on (`fn parse_tab` at line 1172: short English names accepted through `eq_ignore_ascii_case`, the Chinese labels of the three fixed tabs compared byte-exactly after the trim, `profile` for the fourth), and with no argument it falls back to 任务. `--screenshot` combines with `--tab`. The capture above landed on 任务 because no `--tab` was passed there.

**Three strings that are *not* in the rebuild.** `无法加载你的日记`, `这篇日记无法使用` and `返回日记` are text from the original's web bundle, not from `app/src/main.rs` — the whole of `app/src/main.rs` was read and none of the three appears, so this sheet does not present them as rebuilt behaviour. The rebuild has no "load failed" state at all: it reads one local file, and an unreadable one falls back to defaults rather than showing an error page.

**Error states, honestly.** The diary has exactly two visible outcomes beyond normal use: the empty-list card `还没有日记`, and a save that is ignored when a field is blank. Anything else — a failed read, a broken entry, a return button — is not implemented.

## Talk-to-model protocol

OpenAI-compatible `POST {base_url}/chat/completions` with `Authorization: Bearer <key>` and `model`. No key and no network still lets every non-chat screen work; the request runs off the UI thread and a failure lands as the `（没发出去：{e}）` bubble.

## Where this rebuild stores things

Same folder the original uses (`%LOCALAPPDATA%\Today`), so the two can share it:

* `Today CN.ini` — settings in the original's own dialect: `[update] previous` is preserved if present, provider values go in a `[model]` section under `base_url` / `api_key` / `model`, and `[profile] name` / `agent_name`. Written by `set_ini`, which rewrites one key and leaves every other line alone.
* `launch-<id>.json` — this run's records (chat, tasks, memories, profile text, diary), named the way the original names its launch file.
* The launch id is generated and checked against the L6 shape before use; `--screenshot` and the environment variables follow L8.

## How each rule is implemented

| Rule | In the rebuild |
| --- | --- |
| L1–L3 (folder, file) | `store::config_dir`, `store::config_path` |
| L4–L5 (dialect, previous) | `store::load` / `store::set_ini`. Reading tries six key spellings across `[model]` and `[api]`; writing emits a single spelling (`api_key`) in `[model]` only. `ini_clean` trims whitespace and strips one pair of surrounding quotes, but does **not** cut an inline `;` comment — the write side never produces one, and the read side only skips whole-line comments. |
| L6 (id) | `store::launch_id`, `store::valid_launch_id` (three unit tests) |
| L7 (record) | `store::store_path` |
| L8 (env) | Both variables are this rebuild's own names. The original's five `TODAY_*` variables and `ELECTRON_RUN_AS_NODE` are **not implemented** — this build never spawns a child process. `TODAY_WORKDIR` is set before the window opens and never read back, so it cannot move the data folder; `TODAY_LAUNCH` is a real input and names the record. |
| L10 (single instance) | **A deliberate addition, not the original's behaviour.** `FUN_140004210`, credited here by an earlier draft, is the updater lock — `CreateFileW` on `.today-update.lock` (ev_b24337b3…), not a mutex; the original has no mutex-based single-instance code at all. The rebuild adds one: `CreateMutexW` + `FindWindowW` + `ShowWindow`/`SetForegroundWindow`, exiting only when `GetLastError() == ERROR_ALREADY_EXISTS` and the window handle is non-zero. |
| L11 (task firing) | **A deliberate design, since the original has no counterpart.** No task-firing routine was located in TodayCN.exe; `FUN_140003950`, credited by an earlier draft, is update-result validation and recovery (ev_6b6a3a93…). `tick_schedule` — located by the fragment `fn tick_schedule(&mut self) {`, not by line — fires any task that is enabled, has not fired today, has a parseable `schedule_window`, and whose start time has **passed** (`secs >= start`), with no upper bound. Reason: a bounded window would silently drop every task whose window elapses while the machine is off or the app is closed, and lateness is the only visible cost. `last_fired` stores the **date**, so the task fires once per day, survives a restart, and is ready again tomorrow. There is no `schedule_due` function — `findstr /n /c:schedule_due` returned exit 1 (no match). What the person sees is `（{hm} 到点了：{title} —— {detail}）`. |
| L12 (retry ladder) | **No counterpart.** The ladder exists only between a failed `CreateProcessW` and the next try, and this build never spawns a child process, so there is no failed-spawn path to wait on. The four delays (100, 250, 500, 1000 ms) are recorded in `mechanics.json` as observed data, not reproduced as code. |
| L13 (argument handling) | `parse_tab` plus the argument loop in `main`. Every argument is scanned; `--tab` and `--tab=x` set the starting page, `--screenshot <path>` and `--screenshot=<path>` arm the capture, and any other argument is dropped without an error. Nothing is forwarded anywhere, because there is no child process to forward to. |

## Values that are still estimates

* The 30-frame tick between schedule checks — L11 gives the five-second window, not how often the original polls. `estimated: true`.
* That the original fires within a five-second cap while the rebuild's run path fires on the first tick after the minute — the divergence is a consequence of `tick_schedule` not calling `schedule_due`, read from the source, not observed in a running original side by side. `estimated: true`.
* That `TODAY_WORKDIR` means the config folder — the variable name and its use are decompiled, its exact consumer inside the bundle is not. `estimated: true`.
* `[profile]` section and its key names — inferred; the bundle owns profile text, the launcher never reads it. `estimated: true`.
* Persisted switch state — **verified against rebuild source**: `Task.enabled` in `app/src/store.rs`, written by `self.data.save()` in the switch handler. The original's own storage location remains unknown, but the claim here is about the rebuild, so `estimated` was removed.
* The 1195 × 799 client read and the 1216 × 808 capture read describe the same window; that the 21 × 9 px difference is entirely border is an inference from the two numbers, not a measurement of the frame. `estimated: true`.
* The spawn retry ladder — four delays of 100, 250, 500 and 1000 ms, from the table at `0x140013d70` with an index cap of 4. The numbers are in the binary, but no log line or print shows them being applied in that order, so the sequence itself is inferred. `estimated: true`.
* Single instance — no single-instance code was located anywhere in TodayCN.exe; the rebuild's `CreateMutexW` + `FindWindowW` pair is its own addition, not a copy. `estimated: true`.
* The task fire window — the original has no located firing routine at all (see L11), so a five-second cap is derived from the tick, never read. `estimated: true`.
* The diary body field — **verified against rebuild source**: `DiaryEntry { date, body }` in `app/src/store.rs`. The original's field name was inferred from the bundle, but the value recorded here describes the rebuild, so `estimated` was removed.
* Whether the original's diary carries a mood field — false. Read from absence only: all 11 `mood` hits sit inside `legal.privacy.healthKit.mentalHealth` legal copy, which neither proves nor rules out a field in the data model. `estimated: true`.
* The mood-field evidence itself, stated separately so it can be re-checked — 11 hits, all legal copy, no data-model hit. `estimated: true`. `mechanics.json` records these 11 hits as a sourced fact (the entry `diary mood string hits`, `value: 11`); what is estimated is the reading of them, not the number.
* Diary sort order — **verified against rebuild source**: `self.data.diary.sort_by(|a,b| b.date.cmp(&a.date))` in `main.rs::diary_panel`. The original's order was inferred; the rebuild's is read from code, so `estimated` was removed.
* That `/diaries` is an independent page rather than the panel tab the rebuild uses — the route exists in the bundle; which one the window actually shows was not observed. `estimated: true`.
* A link between a diary entry and a scheduled task — no cross-reference was found in the bundle, and none is assumed: the rebuild keeps the two independent. `estimated: true`.
* Layout precision — **measured, not estimated**: `mean=20.47`, `worst=44.66 at (0,5)` on the frozen client-1200x800-v1 yardstick (`app/compare.py`). Close, not pixel-exact vs Chromium; the number is real, so `estimated` was removed.
* Extra child environment variables — `--user-data-dir=<folder>\userdata`, `TODAY_WORKDIR=<folder>` and `TODAY_LAUNCH=<id>` were not among the five variables actually read out of the child process, and are inferred from the config-folder and launch-id code. `estimated: true`.

## Not rebuilt

* **Briefing page.** The original's briefing view is not reproduced. No screen for it was observed and its data shape was not recovered.
* **Memory reflection job.** Only the line the panel shows — `下次反思：今晚约 3 点。` — is reproduced. Nothing schedules or runs the reflection itself.
* **Conversation list.** The original's rail almost certainly lists conversations; its contents were never observed, so the rebuild runs a single thread with no list.
* **Diary error text — load.** The original's `无法加载你的日记` is recorded here but not wired into the UI; a failed load currently shows nothing.
* **Diary error text — entry.** `这篇日记无法使用` likewise recorded, not wired in.
* **Diary error text — back.** `返回日记` likewise recorded, not wired in.
* **Key reader function.** Six spellings of the key name sit in `.rdata` (`ev_e921d9…`), but the function that reads them was not located, so what the keys are used for is unknown and not rebuilt.

## Divergences

Where the rebuild knowingly differs from the original:

* **Title bar.** The original draws its own 20 px dark strip (`#383838` → `#1f1f1f`). The rebuild keeps the window's own decorations and uses a 31 px light strip (`#dde7ee`). Different by design: a custom frame costs hit-testing code for no gameplay value.
* **Schedule has no timer.** `每天 14:36` is parsed and displayed, and a tick can fire a local line, but nothing calls the model on a schedule. The original's scheduler was not recovered — `FUN_140003950` turned out to be update verification and rollback (`ev_6b6a3a93…`), not a scheduler.
* **Diary is a tab, not a page.** The original ships `/diaries` and `/diary/[date]` as routes; the rebuild shows the same content as the fourth panel tab. The content model is the same, the navigation is not.
* **Layout is close, not exact.** Spacing comes from one 1216 × 808 screenshot plus OCR, not from measured geometry.
* **The +21 / +9 px difference is an inference.** 1195 × 799 is the client area and 1216 × 808 is the capture; that the whole difference is window frame was never measured.

## Rebuild checks

Each row is something that was actually run, with where its output lives.

* `rebuilt tab row` = `任务 | 记忆 | 日记 | {profile_name}`
* `scheduler poll` = every 30 frames
* `diary storage` = one array inside the single local JSON
* `diary empty write` = a body that trims to nothing is not written
* `diary empty write delta bytes` = 0
* `diary empty write sha unchanged` = true (`app/shots/sideverify.txt`, 794 B, 27 lines)
* `diary roundtrip verified` = true (`app/shots/diaryround.txt`, 1047 B, 40 lines, ends `done`)
* `diary bytes before insert` = 1769 B
* `diary bytes after insert` = 1850 B (+77)
* `diary neighbours untouched` = `messages_after=3`, `tasks_after=3`, `profile_about_after=true`, `json_parse=ok`
* `diary default date` = today, from the local clock
* `screenshot verified` = true, three separate runs
* `screenshot size` = `1216x808`
* `screenshot non-blank` = 66.5 % of pixels (653,424)
* `screenshot distinct colours` = 1302
* `screenshot build` = `cargo build` clean, no warnings
* `mechanics.json rows` = 159
* `mechanics.json with source` = 155
  * This counts the *presence* of the field, not the strength of the evidence behind it. 159 values carry 155 `source` fields and 10 `estimated` flags; the field and the flag answer different questions: where a claim came from, and how sure it is.
* `mechanics.json estimated` = 10 (`app/shots/estim.json.txt` is the older 17-count census; the live count is read from the JSON)
  * Per group (current 10): see `mechanics.json` filtered on `estimated == true`. The remaining items are genuinely unresolvable from the original (no single-instance code, no task-firing routine, retry delays unapplied, inferred env vars / profile keys / diary mood & page & cross-reference).
* `mechanics.json shape` = re-counted after the 2026-12-10 constant migration; `app/shots/rowcount.txt` holds the older 178-line census
  * No entry spans two lines, so `name_lines = values` is consistent. The file is pretty-printed JSON; exact line counts are in `app/shots/rowcount.txt` (historical).
* `mechanics.json shape check` = `RESULT: PASS`, exit 0 (`app/shots/checkjson.txt`)
  * Checks only `version`, `values`, `name`, `group`, `value`; it does not check `unit`.
* Older pixel censuses — 20626 / 16753 / 15277 / 2414 / 447 / 508 distinct colours — are superseded by the 1302 above and kept only as history.

### Similarity yardstick (frozen, 2026-12-10)

Old percentages such as `53 %` / `46 %` / `58 %` compared a 1216×808 screenshot against a 1195×799 capture by scaling the whole frame — a systematic ~1.75 % misalignment. They are void.

The only valid number is `app/compare.py`'s `mean=` on the **frozen client-1200x800-v1** rule: crop each image's client area (8/0/8/8), rescale to 1200×800 BILINEAR, mean absolute per-channel difference, plus an 8×8 worst-cell report. Current release build: `mean=20.47`, `worst=44.66 at (0,5)`. See `app/BASELINE.md` and `app/REGRESSION.md`. `compare.py` is frozen — do not edit its rules.

## Scheduler

**This whole section is the rebuild's own design — the original has no task-firing routine.** No firing code was located in `TodayCN.exe`; `findstr /n /c:schedule_due` over the binary returned exit 1 (no match), and `FUN_140003950`, credited by an earlier draft, is update-result validation and recovery (`ev_6b6a3a93bdc0f224a3e459ca08515831978cc9c85ecb098ba2f7256f1b96c5b8`), not a scheduler.

`tick_schedule()` fires a task only when all four hold, in this order:

1. `enabled` is true,
2. `last_fired != Some(today)` — it has not already fired today,
3. `schedule_window(&task.schedule)` returns `Some(start)` — the text is parseable,
4. `secs >= start` — the local wall clock has reached that time of day.

There is **no upper bound** on condition 4. A bounded window (say "fire only within five seconds of the minute") would silently drop every task whose window elapses while the machine is off, asleep or the app is closed; lateness is the only visible cost, and a late line is better than a lost one. `last_fired` stores a `YYYY-MM-DD` date, so a task fires **once per day**, the marker survives a restart, and the next day unlocks automatically.

Polling cadence: the tick runs every **30 frames** with `request_repaint_after(Duration::from_secs(1))` on the context, so a check happens roughly every 30 seconds and a task can be up to **30 seconds late**. A task whose time has already passed when the app starts fires on the **first tick**, not on the next day.

What the person sees when it fires is one line appended to the transcript:

`（14:36 到点了：{title} —— {detail}）`

The line is local text. Nothing calls the model on a schedule; the model is only reached from the composer (`api::ask`).

## Schedule syntax

`schedule_window(&str) -> Option<u32>` — the only accepted form is `每天 HH:MM`. Steps, verbatim from `app/src/main.rs`:

1. `trim()` the text,
2. strip a leading `每天`,
3. take the **last** whitespace-separated token (so `每天 14:36` and `14:36` both work, and a prefix like `每天 提醒 14:36` still lands on `14:36`),
4. `split_once(':')`,
5. require `h <= 23` and `m <= 59`,
6. return `h * 3600 + m * 60` — the second of the day the window starts.

**Not parsed, and this is deliberate:**

* weekday words (`每周一`, `周一`, `工作日`),
* one-off dates (`2026-12-25 09:00`),
* several times in one line (`每天 09:00, 21:00`),
* seconds (`14:36:30`),
* the Chinese clock form (`14点36分`),
* intervals (`每 2 小时`).

An unparseable `schedule` simply never fires; the card still shows the text and the switch still toggles.

## Command line

Two flags, both the rebuild's own:

| Flag | Meaning |
|---|---|
| `--screenshot <path>` | Open unfocused (`with_active(false)`, `WindowLevel::AlwaysOnBottom`), draw, save one PNG to `<path>`, exit. |
| `--tab <name>` | Choose the panel shown at start. Accepted values: `tasks` / `任务`, `memory` / `记忆`, `diary` / `日记`, and `profile` (**English only** — there is no `个人` alias). Anything else falls back to Tasks, which is also the default. |

Screenshot capture lives **inside `App::update`**, waiting for `egui::Event::Screenshot`. A background thread never sees that event — it is delivered to the app's own event loop — and an earlier attempt that polled from a thread failed twice before the capture was moved in. The sequence: 120 warm-up frames → `ViewportCommand::Screenshot` → up to 60 retries → a 30-second deadline.

Exit codes, and where each comes from:

| Code | Cause | Reality |
|---|---|---|
| `0` | `save_png` returned `true`, PNG written | normal success |
| `1` | 30-second deadline expired with no `Event::Screenshot` | reached twice during development, before the capture moved into `App::update` |
| `2` | `save_png` returned `false` — `save_png` is `-> bool`, not `Result` (bad path, io error) | — |
| `9009` | **not program behaviour** | a Windows shell's "command not found", seen only through the calling harness when the command line was truncated; the binary never returns it |

Four page captures, measured from `app/shots/`:

| File | Bytes |
|---|---|
| `t_tasks.png` | 275,023 |
| `t_memory.png` | 234,643 |
| `t_diary.png` | 211,764 |
| `t_profilec.png` | 273,036 |

## Tab parsing

Two functions carry the tab strip, and they do separate jobs:

* `fn tab` — source line 946. Pure drawing. It paints the segmented control and receives each label as an argument; it holds no name table and never looks at the command line.
* `fn parse_tab` — source line 1172, returns `Option<Tab>`. This is the only place a string becomes a `Tab`; `main` (line 1187) calls it once for `--tab`.

`Tab` has four variants — `Tasks`, `Memory`, `Diary`, `Profile`. `parse_tab` trims the input, then matches:

| Input (English is case-insensitive; Chinese is byte-exact) | Chinese alias | Result |
|---|---|---|
| `tasks` | `任务` | `Tab::Tasks` |
| `memory` | `记忆` | `Tab::Memory` |
| `diary` | `日记` | `Tab::Diary` |
| `profile` | *(deliberately none)* | `Tab::Profile` |
| anything else | — | `None` |

Three details a rebuild has to keep:

1. **`profile` has no Chinese alias on purpose.** The other three are fixed literals, so one Chinese word each identifies them exactly. The profile tab's label is the user's own profile name — `我` by default, renameable to anything — so no fixed Chinese word could stand for it.
2. **The comparison is asymmetric.** English goes through `eq_ignore_ascii_case`, so `TASKS`, `Tasks` and `tasks` all match. Chinese goes through `==` after the trim, byte-exact: a full-width or extra-space variant does not match.
3. **A bad value is silent.** `parse_tab` returns `None`, the caller keeps its current tab, and at startup that is `Tab::Tasks` — the same default `App::new` sets. No message, no non-zero exit; `--tab=nonsense` just screenshots the tasks page.

Both flags parse alike, which is visible in `main`:

* `--tab <name>` and `--tab=<name>` — both accepted, the value is run through `parse_tab`.
* `--screenshot <path>` and `--screenshot=<path>` — both accepted.

An argument that matches neither flag is silently ignored: `main` has no fall-through branch and no error exit for unknown arguments.

The rendered control is built by `fn header` at line 417 — `header` draws the tab strip and is the only place these four labels are made. Three of the four are literals: `tab(ui, …, Tab::Tasks, "任务")`, `tab(ui, …, Tab::Memory, "记忆")` and `tab(ui, …, Tab::Diary, "日记")` at line 423. The fourth, the profile entry, has its label computed from the profile name instead of a literal. So the strip mixes three static labels with one dynamic one, and the last position is the only place the name can change.

Dispatch sits inside `fn update` (line 997) as `match self.tab`: `Tab::Diary => self.diary_panel(ui)` at line 1091, and the other three arms call `tasks_panel`, `memory_panel` and `profile_panel`. The diary is therefore its own panel function, not an inline block inside the profile page — a rebuild that inlines it will drift the moment the diary grows a date list (it is rendered newest date first).

## Background painting

The window has no image asset. Everything is drawn per frame.

`SKY` is a 20-stop vertical gradient, `[(f32, Color32); 20]`, with stop positions in the range `y = 0.0 → 760.0`, running `#dce4ec` (top) to `#fcdcbc` (warm bottom). All twenty stops were read directly from the source:

| y | colour |
|---|---|
| 0 | `#dce4ec` |
| 40 | `#acccEC` |
| 80 | `#b4d0ec` |
| 120 | `#b8d4ec` |
| 160 | `#bcd4ec` |
| 200 | `#c0d8ec` |
| 240 | `#c8dcf0` |
| 280 | `#ccdcf0` |
| 320 | `#d0e0f0` |
| 360 | `#d4e0f0` |
| 400 | `#dce4f0` |
| 440 | `#e0e8f0` |
| 480 | `#e4e8f4` |
| 520 | `#e8e8ec` |
| 560 | `#ece4e0` |
| 600 | `#f0e4d8` |
| 640 | `#f4e0d0` |
| 680 | `#f4e0cc` |
| 720 | `#f8dcc0` |
| 760 | `#fcdcbc` |

The stop order is warm at the bottom, cool at the top, and the ramp is one continuous line — a rebuild that re-orders or drops a stop will band visibly in the lower third.

Helpers, one line each:

* `mix(a, b, t)` — straight linear blend of two `Color32`s, one line per channel: `(x + (y - x) * t) as u8`. There is **no clamp** — a `t` outside 0–1 is truncated by the `as u8` cast instead of being held at the ends.
* `sky_at(y, h)` — maps a pixel row onto the gradient, normalising `y` against `799.0` (the design height, not the live window height), so a taller window stretches the same ramp; past the last stop it **extrapolates with the tail slope**, clamped by `t.min(4.0)` so the bottom never runs away to a wild colour, and each channel is then capped at `min(255.0)`.
* `lerp3(top, mid, bottom, y, h, mid_y)` — three-stop **vertical** blend; `n = (y / h) * 799.0`, the middle stop sits at `mid_y`, and each half is clamped to 0–1.

`paint_bg` (line 1115) walks the rows in **2 px steps** twice; both passes draw at `Order::background` with `Rounding::ZERO`, and the last step of each pass is clamped with `.min(2.0)` so the bottom edge is not missed.

1. **Full-width sky** — every row from `sky_at(y - r.top(), h)`.
2. **Left wash** — width `L::RAIL_W - r.left()` (`RAIL_W = 595.0` now lives in `app/src/layout.rs` with its `[main + pixel]` provenance; the 2026-12-10 constant migration removed the inline literal), `lerp3(#e0e8ec, #fcfcfc, #f8f8f8, mid_y L::WASH_MID_Y = 520.0)`, and **all three colours carry alpha `L::WASH_ALPHA_255 = 158`**, so the sky keeps showing through.

**The right column gets no wash at all** — it shows bare sky. There is no third band and no unpainted gap: the divider the rebuild paints afterwards (**9 px `C_SEP #e7ecef`**, `Id("sep")`, `Order::Foreground`) sits on the boundary, and the `0xac,0xcc,0xec` sample that was once read as a right-hand band is simply the sky's own colour at y = 40.

## Control sizes

| Control | Geometry |
|---|---|
| `bubble` (one chat message) | max width **430**, corner radius **10**, inner margin **12 × 9**, text 13 pt |
| `chips` (inspiration row) | `C_GLASS_CHAT` fill, corner radius **10**, inner margin **12 × 8**, `set_max_width` **430**, four separate labels (✦ / 试一试 / · / 看更多灵感) |
| `switch` | **34 × 19**, track radius **10**, dot radius **7.5**, dot centre **10** px in from whichever end it rests against |
| `tab` (顶部标签) | **48 × 26**, underline **2** px, inset **6** px on each side, flush with the button's bottom edge |

Title strip: height **31**, hit areas **46 / 46 / 45** wide, 11 pt text with a 12 px left inset. Those numbers were measured off the original screenshot and **not** checked against code — the strip is part of the web bundle and no per-tab width was located there — so the rebuild draws its own with 48 × 26 buttons (`fn tab`), narrower spacing than the sample suggests.

## Dependencies and tests

`app/Cargo.toml`:

* `eframe` / `egui` **0.28**
* `serde` (derive), `serde_json`
* `png` **0.17**
* `ureq` **2**, `default-features = false` with `native-tls` and `json`
* `[profile.release] opt-level = 2`

**Deliberately absent:**

* **no `windows` crate** — Win32 is reached through hand-written `extern "system"` blocks (`CreateMutexW`, `FindWindowW`, `ShowWindow`, `SetForegroundWindow`, `GetLocalTime`).
* **no `image`** — PNG encoding is `png` only, and the screenshot bytes come from egui already encoded.
* **no `chrono` / `time`** — the local wall clock is `GetLocalTime`, which is the clock the user's task times are written against.

Three unit tests in `store.rs`, one behaviour each:

* `reads_the_originals_ini_dialect` — the six key spellings across `[model]` and `[api]`,
* `keeps_unrelated_lines_when_saving` — `set_ini` rewrites one key and leaves every other line byte-identical,
* `launch_id_matches_the_originals_shape` — 36 characters, dashes at 8/13/18/23, the rest `0-9` and `a-f`.

## Build and deploy

**`target/` was deleted on purpose** — 1,650,307,618 bytes — and what ships is source plus configuration. Running the app again means one rebuild:

```
C:\Users\28446\.cargo\bin\cargo.exe build --release
```

The **full path is not optional**. `set PATH=... & cargo build` fails with `command line too long`, because this machine's inherited `PATH` is enormous. `build_command_run` runs with `cwd = app/`.

`app/.cargo/config.toml` (508 bytes) pins the linker and `ar` to a complete winlibs MinGW at `C:\mingw64winlibs\mingw64\bin`, plus a minimal `[env] PATH`. **Do not delete that folder and do not delete those keys** — the `rust-mingw` component that ships with the toolchain is incomplete (no `as.exe`, no `cc1.exe`) and reinstalling it does not repair it. `crtbegin.o` / `crtend.o` in the self-contained folder are 20-byte empty COFF objects, hand-made for the same reason.

Network: GitHub is unreachable from here; releases come from `mirror.nju.edu.cn`, crates from the tuna sparse index (already in `config.toml`).

Console output is GBK. Redirect to a file and read the file; do not trust the console, and do not trust `build_command_run`'s reported exit code for anything that shells out — use `shoot.cmd` (`start /wait`) when a true exit code is needed.

## Measured appendix — the left rail wash (U6) and the icon strip (#7)

Everything below is a reading, not an intention. The instrument is `app/examples/pxprobe.rs`, which decodes `C:\Users\28446\tmp_out.png` and prints ASCII only (the console is GBK). The probe file is frozen; its `P6`/`P7`/`R200_70` expectations were written against the earlier blue-grey design and are **stale** — read `ROW`/`TOP`/`BRIGHT_GT235` instead.

### The rail wash, four settings

The wash is the third stroke of `paint_bg`, the only thing drawn over the rail's own column. Its three stops went from blue-grey to white and its weight from 0.62 to 0.92; the reading at `x580-585` (the rail's right edge, clear of cards and text) is the check.

| reading | clean baseline | 0.62 | 0.70 | 0.92 |
|---|---|---|---|---|
| `ROW y=10` x580-585 | `#ffffff` | `#dae4ec` | `#dbe5ec` | `#fbfcfd` |
| `ROW y=200` | `#ffffff` | `#dae6f0` | `#dde8f0` | `#fafcfd` |
| `ROW y=400` | `#ffffff` | `#ebeff5` | `#edf1f6` | `#fcfdfe` |
| `ROW y=700` | `#ffffff` | `#f7efe6` | `#f8f1ea` | `#fefcfb` |
| `ROW y=790` | `#ffffff` | — | — | `#fffefd` |
| `TOP y=70` | `#fbffff` | `#d0dfed` | `#d4e2ed` | `#f9fbfd` |
| `BRIGHT_GT235` | 64.01 % | 49.15 % | 50.56 % | 64.00 % |
| `DARK_LT120` | 2.45 % | 2.45 % | 2.45 % | 2.41 % |
| `P7_MAXDELTA` | 34 | 25 | 25 | 33 |

0.92 puts the rail back within 4 levels of the baseline and `BRIGHT_GT235` back to 64.00 % against 64.01 %. **Keep 0.92; do not go back to 0.88.**

Two arithmetic checks pin the function itself, so a later drift can be told apart from a bug:

* at 0.62, `TOP y=2` x453-585 read `#dde6ec`; hand-computed `sky_at(2,808)` = `#d9e2ec` and `wash(2)` = `#e0e8ec`, mixed 0.62/0.38 = `#e0e6ec` — within 1 level per channel;
* at 0.92, `y=10` hand-computed `0.92×255 + 0.08×217 = 252.4 → #fc`, read `#fbfcfd` — within 1 level per channel.

The wash still stops at the composer's top edge (`y=760` reads `#dee9f8` at every setting), and `chips()` and the bubbles still sit above it: at the red-probe setting `y=2` x1-451 read `#ffbebe`, which is `C_GLASS_CHAT` over pure red, i.e. the chip frame over the wash.

### The eight icon glyphs (#7)

Eight colour-emoji / symbol glyphs were removed: two `⏱` labels deleted, `🕘 ` dropped from a `format!` prefix, three `✕` buttons relabelled `删`, one `O` label deleted, one `✦` label deleted. Source re-read after each edit; the build is clean with zero warnings and the screenshot exits 0.

`PURE090909` (pixels at exactly `#090909`) did **not** move: 25 before the change, 25 after, and 25 in every one of the six builds measured. It is therefore a **blunt proxy** for #7, and the acceptance evidence for #7 is the source re-read, not this counter.

Three explanations for the 25 pixels were proposed and each was refuted by measurement:

1. **anti-aliasing of the eight emoji** — refuted: the count is identical with all eight gone;
2. **`C_TEXT` at full strength** — refuted: `C_TEXT` is `#242424`, and the darkest ink in the text row `TOP y=10` is exactly `#242424`, so text never reaches `#090909`;
3. **a near-black constant in our own source** — refuted: `findstr` for `0x09`, `BLACK` and `from_gray` returned zero lines, and a control search for `WHITE` and `from_rgb` through the same pipe returned 48 non-empty lines, so the pipe was working and the zero was a real absence.

Where the 25 pixels come from is **inferred, not proven**: they are drawn inside egui/epaint (the drawing library), not by this program's source. The search stopped at "no near-black constant exists in `main.rs`".


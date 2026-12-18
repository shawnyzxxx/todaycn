# Brief

**Question:** What does TodayCN.exe do, and how do I rebuild its core features as a private, local-first Windows desktop app whose data stays on the machine and whose model calls go to a third-party API the user configures?

**Purpose:** The person wants their own rebuild of this app: same core features, local data, pluggable third-party model API.

**Targets:**
- C:\Users\28446\AppData\Local\Programs\Today CN\TodayCN.exe

**Constraints:**
- Rust + eframe/egui desktop app in app/
- no running dev servers
- data stored locally
- third-party API for the model
- deep mode: decompile before estimating

**Done when:** A working eframe/egui app in app/ that reproduces the original's core features with a MECHANICS.md and mechanics.json backed by decompiled evidence, plus a --screenshot option.

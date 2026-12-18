//! 权威几何常量表 — TodayCN 私人重建
//!
//! 每个数值都带出处。禁止在本文件里放"感觉差不多"的数字。
//! 出处缩写：
//!   [main] = 现有 app/src/main.rs 的既有实现值
//!   [exp]  = 受控实验实测（改值→release 编译→截图→compare.py mean 变化）
//!
//! 集成方式：main.rs 顶部 `mod layout; use layout as L;`
//! 本文件整体 `allow(dead_code)`：UNKNOWN_* 说明项未被引用，不应产生 warning。
//!
//! 2026-12-11（G4 补充，TASK-01）：清理 35 个未被引用的常量（41 → 6），保留
//! 4 个在用（COMPOSER_H / COMPOSER_RULE_H / TASKS_TOP_GAP / RAIL_MSG_GAP）
//! 与 2 个 UNKNOWN_* 说明项。原 RAIL_W=595.0 与 main.rs:57 的 RAIL_W=380.0
//! 同名双值冲突：RAIL_W 未被引用，统一以 main.rs 实现值 380.0 为准后删除本文件项。

#![allow(dead_code)]

// ---------------------------------------------------------------------------
// 主布局 — 在用常量（main.rs 全部 L:: 引用点）
// ---------------------------------------------------------------------------
/// 新对话和消息页共用的内容列与输入卡片。
pub const CHAT_MAX_W: f32 = 672.0;
pub const COMPOSER_H: f32 = 142.0;
pub const COMPOSER_COMPACT_H: f32 = 104.0;

/// 任务面板首卡片顶部留白。原实现 12.0，受控实验 12/62/92/122 的 mean 依次
/// 21.76 / 20.83 / 20.47 / 20.72，92 为最优。[exp]
/// 作用：让原版主区顶部 y100-150 的裸蓝天露出来，不被首卡片过早盖住。
pub const TASKS_TOP_GAP: f32 = 92.0;

/// 左栏每条消息后的间距。原 10.0；受控实验 10/6/4 的 mean 21.76/20.62/20.78、
/// worst 44.66/39.97/40.08，6.0 让 worst 达标(<43.42)。[exp]
pub const RAIL_MSG_GAP: f32 = 6.0;

// ---------------------------------------------------------------------------
// 尚未解析 — 禁止用猜测填
// ---------------------------------------------------------------------------
pub const UNKNOWN_CAPTION_COLORS: &str = "caption button colours not sampled";
pub const UNKNOWN_CARD_PADDING: &str = "card inner padding not pixel-verified";

//! 主布局按 egui 逻辑像素计算；侧栏、正文、详情依次分配宽度。
/// 设置切换到整页、会话栏默认收起的断点。
pub const MOBILE_MAX: f32 = 768.0;
/// 三栏模式下保证消息操作行和详情各自的最小空间。
pub const CHAT_MIN: f32 = 480.0;
pub const DETAIL_MIN: f32 = 320.0;
/// Astryx ai-chat / ai-chat-landing 的内容列。输入区包含上下 12、工具行 36、间隔 8 和编辑区。
pub const CHAT_MAX_W: f32 = 720.0;
pub const COMPOSER_H: f32 = 24.0 + 36.0 + 8.0 + 72.0;
pub const COMPOSER_COMPACT_H: f32 = 24.0 + 36.0 + 8.0 + 36.0;

pub const RAIL_MSG_GAP: f32 = 6.0;

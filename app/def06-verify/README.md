# DEF-06 定位证据包（R11 UI设计师，2026-12-11 19:22）
# 现象：应用界面中间（中央面板区）遮挡左栏 composer 的发送按钮右半圆。
# 复现环境：todaycn.exe(18:58:26, 新于 main.rs 18:52:03)，LOCALAPPDATA 隔离到 %TEMP%\todaycn-ui-probe，
#           未触碰真实 %LOCALAPPDATA%\Today；--screenshot 无头模式，1195x799，pixels_per_point=1。

# 一、截图证据（见同目录 png）
def06_full.png           # 原始截图 1195x799
def06_annotated.png      # 标注：红竖线=rail右界x=380；绿框=发送按钮可见区；蓝框=完整圆理论区；红带=中央面板覆盖区
def06_btn_zoom.png       # 按钮区放大(4x)
def06_composer.png       # composer 整行
def06_btn_annotated.png  # 按钮区放大+标注

# 二、像素测量（shot_default.png 实测，python/PIL）
# 发送按钮(0,122,255)可见 bbox：x=[356,379]，y=[738,781]
#   逐行轮廓：max_x 恒=379（y738..781 共44行全被竖切），min_x 从 377(行738) 渐扩到 356(行759)
#   结论：44px 圆被 x=380 竖线垂直平切，仅左半(356..379)可见，宽度24px、高度44px
# y=759 中心行：x=356..376 纯蓝(0,122,255)，x=378 淡蓝(221,237,255)，x=380 起=(245,245,247)=C_BG 中央面板背景
# 反推完整圆：左缘356, 右缘=356+44-1=399→400, 圆心x≈378 → 右半 x∈[380,400] 落在 rail(380) 之外
# 输入区行宽预算（main.rs composer）：10(space)+灵感按钮+4(space)+TextEdit(w)+44(发送)+8(space)
#   w = available_width-58，TextEdit 外框实际=desired_width+margin.x*2 (egui 0.28.1 builder.rs:512)

# 三、代码根因证据
# 1. main.rs:361  let w = ui.available_width() - 58.0;        # 只预留58px(44按钮+余量)，未计入 TextEdit margin
# 2. main.rs:366  .margin(Vec2::new(14.0, 11.0))              # 水平 margin=28px
# 3. egui 0.28.1 builder.rs:482 available_width = ui.available_width() - margin.sum().x  # margin 从可用宽扣除
#    builder.rs:512 desired_outer_size = (desired_inner_size + margin.sum()).at_least(min_size)  # 外框=期望+margin
#    即 TextEdit 实际占用 = (available-58) + 28 = available-30，比预算多28px → 水平总宽超 380 ≈ 20px
# 4. main.rs:1157-1160 SidePanel left "rail" exact_width(RAIL_W=380) → clip rect=[0,0,380,H]
#    发送按钮(356..400)右半 380..400 超出 rail clip → 被裁剪；x>=380 画面为 CentralPanel 背景(C_BG)，
#    视觉上"中间元素遮挡发送按钮"
# 5. 层序：composer 在 TopBottomPanel bottom(SidePanel 内)，CentralPanel 同时绘制于 x>=380
#    该区中央面板无内容，露出 paint_bg 的 C_BG(245,245,247) → 按钮右半被"吞"进中央面板底色

# 四、修复方向（R11 建议，需 R07/R08 实施）
# 方案A（最小改动，main.rs:361）：w = ui.available_width() - 86.0;  # 58+28(margin 水平) = 86
# 方案B（消除魔法数，main.rs:361-367）：用 egui::TextEdit 的 available_width 语义改造——
#   改 .desired_width((ui.available_width() - 44.0 - margin_x).max(80.0))，或改 .margin 为对称(0,11)
#   由 R07 决定；两方案均需 release 重编译后 --screenshot 复核按钮完整（右缘<=372 贴合 rail）
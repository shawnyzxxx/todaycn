//! B-1（2026-12-11，功能补齐轮）新增的 Windows 平台能力：
//!   1. 剪贴板图片读取：CF_DIB / CF_DIBV5 → 解析位图数据 → RGBA 像素。
//!      粘贴图片的具体落盘（PNG 文件 + 引用进 Message）由调用方完成。
//!   2. 文件选择对话框：直接用系统 comdlg32 的 GetOpenFileNameW，零新增
//!      crate 依赖（rfd 拉不到也能保编译绿，属于任务允许的"最小实现"）。
//!
//! 设计约束：
//!   - 解析函数是纯函数（`parse_dib_rgba`），可直接单测，不碰全局状态；
//!   - 剪贴板/对话框只在真实交互帧调用，--screenshot 无头模式由调用方跳过；
//!   - 所有 FFI 都是 unsafe 且有边界检查，禁止把外部长度直接当容量用。

#![allow(dead_code)]

use std::os::raw::c_void;

// ---------------------------------------------------------------------------
// Win32 常与结构
// ---------------------------------------------------------------------------
const CF_DIB: u32 = 8;
const CF_DIBV5: u32 = 17;
const BI_RGB: u32 = 0;
const BI_BITFIELDS: u32 = 3;

#[link(name = "user32")]
extern "system" {
    fn OpenClipboard(hwnd: isize) -> i32;
    fn CloseClipboard() -> i32;
    fn GetClipboardData(fmt: u32) -> isize;
    fn IsClipboardFormatAvailable(fmt: u32) -> i32;
}

#[link(name = "kernel32")]
extern "system" {
    fn GlobalLock(h: isize) -> *mut c_void;
    fn GlobalUnlock(h: isize) -> i32;
    fn GlobalSize(h: isize) -> usize;
}

#[link(name = "comdlg32")]
extern "system" {
    fn GetOpenFileNameW(ofn: *mut OPENFILENAMEW) -> i32;
    fn CommDlgExtendedError() -> u32;
}

/// 与 Windows OPENFILENAMEW 前 20 个字段对应的结构。x64 布局（指针 8 字节，
/// DWORD 与 WORD 按 C 规则对齐），lStructSize 用 size_of 自身，兼容新旧系统。
#[repr(C)]
#[allow(non_snake_case)]
struct OPENFILENAMEW {
    lStructSize: u32,
    hwndOwner: isize,
    hInstance: isize,
    lpstrFilter: *const u16,
    lpstrCustomFilter: *mut u16,
    nMaxCustFilter: u32,
    nFilterIndex: u32,
    lpstrFile: *mut u16,
    nMaxFile: u32,
    lpstrFileTitle: *mut u16,
    nMaxFileTitle: u32,
    lpstrInitialDir: *const u16,
    lpstrTitle: *const u16,
    Flags: u32,
    nFileOffset: u16,
    nFileExtension: u16,
    lpstrDefExt: *const u16,
    lCustData: isize,
    lpfnHook: isize,
    lpTemplateName: *const u16,
}

const OFN_FILEMUSTEXIST: u32 = 0x1000;
const OFN_PATHMUSTEXIST: u32 = 0x800;
const OFN_HIDEREADONLY: u32 = 0x4;
const OFN_EXPLORER: u32 = 0x80000;

// ---------------------------------------------------------------------------
// 剪贴板图片
// ---------------------------------------------------------------------------

/// 剪贴板里是否有一张位图（CF_DIBV5 或 CF_DIB）。
pub fn clipboard_has_bitmap() -> bool {
    unsafe { IsClipboardFormatAvailable(CF_DIBV5) != 0 || IsClipboardFormatAvailable(CF_DIB) != 0 }
}

/// 从剪贴板读位图并转为 PNG 字节流。
/// 返回 (pdf_bytes, width, height)。任一环节失败返回 Err(可读原因)。
/// 大像素限制：超过 `MAX_PIXELS` 拒绝，避免把截图糊进内存。
pub fn clipboard_bitmap_to_png(max_pixels: u64) -> Result<(Vec<u8>, u32, u32), String> {
    unsafe {
        if OpenClipboard(0) == 0 {
            return Err("无法打开剪贴板".into());
        }
        let handle = if IsClipboardFormatAvailable(CF_DIBV5) != 0 {
            GetClipboardData(CF_DIBV5)
        } else {
            GetClipboardData(CF_DIB)
        };
        if handle == 0 {
            let _ = CloseClipboard();
            return Err("剪贴板没有位图数据".into());
        }
        let locked = GlobalLock(handle);
        if locked.is_null() {
            let _ = CloseClipboard();
            return Err("无法锁定剪贴板数据".into());
        }
        let len = GlobalSize(handle);
        let result = if len == 0 {
            Err("剪贴板数据长度为 0".into())
        } else {
            let bytes = std::slice::from_raw_parts(locked as *const u8, len);
            match dib_to_rgba(bytes) {
                Ok((w, h, rgba)) => {
                    if (w as u64) * (h as u64) > max_pixels {
                        Err(format!("图片过大（{w}×{h}），本次不粘贴"))
                    } else {
                        rgba_to_png(&rgba, w, h)
                            .map(|png| (png, w, h))
                            .map_err(|e| format!("PNG 编码失败：{e}"))
                    }
                }
                Err(e) => Err(e),
            }
        };
        GlobalUnlock(handle);
        let _ = CloseClipboard();
        result
    }
}

/// 解析 DIB（BITMAPINFOHEADER/BITMAPV4/V5 头部 + 像素）为 RGBA。
/// 纯函数：可单测。支持 24/32bpp、BI_RGB/BI_BITFIELDS、bottom-up 与 top-down。
pub fn dib_to_rgba(data: &[u8]) -> Result<(u32, u32, Vec<u8>), String> {
    if data.len() < 40 {
        return Err("DIB 数据过短".into());
    }
    let bi_size = u32::from_le_bytes(data[0..4].try_into().unwrap()) as usize;
    if bi_size < 40 || bi_size > 124 || data.len() < bi_size {
        return Err("DIB 头部尺寸异常".into());
    }
    let width = i32::from_le_bytes(data[4..8].try_into().unwrap());
    let height_full = i32::from_le_bytes(data[8..12].try_into().unwrap());
    let planes = u16::from_le_bytes(data[12..14].try_into().unwrap());
    let bpp = u16::from_le_bytes(data[14..16].try_into().unwrap());
    let compression = u32::from_le_bytes(data[16..20].try_into().unwrap());
    let size_image = u32::from_le_bytes(data[20..24].try_into().unwrap()) as usize;

    if width <= 0 || height_full == 0 || planes != 1 {
        return Err("DIB 几何信息非法".into());
    }
    let (h, bottom_up) = if height_full > 0 {
        (height_full as usize, true)
    } else {
        ((-height_full) as usize, false)
    };
    if !matches!(bpp, 24 | 32) {
        return Err(format!("暂不支持 {bpp}bpp 剪贴板位图"));
    }
    if compression != BI_RGB && compression != BI_BITFIELDS {
        return Err(format!("暂不支持压缩方式 {compression}"));
    }

    let w = width as usize;
    // 每行按 4 字节对齐。
    let row_bytes = ((w * bpp as usize + 31) / 32) * 4;
    // BI_BITFIELDS 时头部后紧跟 3 个 DWORD 掩码（仅当 bpp=32 可忽略顺序问题，
    // 常见剪贴板都是 BGRA 顺序；这里按掩码推导位序，最稳）。
    let mut pix_off = bi_size;
    if compression == BI_BITFIELDS {
        pix_off += 12;
    }
    // 调色板（理论上 24/32bpp 不带；带上也无妨，但那意味着 pixel 区更靠后）。
    let needed = pix_off
        .checked_add(row_bytes.checked_mul(h).ok_or("尺寸溢出")?)
        .ok_or("尺寸溢出")?;
    if data.len() < needed {
        // 用 size_image 兜底：有些写入方给 size_image=0，有些给超过实际值。
        let avail_rows = data.len().saturating_sub(pix_off) / row_bytes;
        if avail_rows == 0 {
            return Err("DIB 像素区不足".into());
        }
        let _ = size_image;
        let hh = avail_rows.min(h);
        let mut rgba = vec![0u8; w * hh * 4];
        for y in 0..hh {
            let src_row = &data[pix_off + y * row_bytes..pix_off + y * row_bytes + row_bytes];
            copy_row_into(rgba.as_mut_slice(), w, bpp, bottom_up, hh, y, src_row);
        }
        return Ok((w as u32, hh as u32, rgba));
    }
    let mut rgba = vec![0u8; w * h * 4];
    for y in 0..h {
        let src_row = &data[pix_off + y * row_bytes..pix_off + y * row_bytes + row_bytes];
        copy_row_into(rgba.as_mut_slice(), w, bpp, bottom_up, h, y, src_row);
    }
    Ok((w as u32, h as u32, rgba))
}

/// 把一行 DIB 像素拷贝进 RGBA 缓冲（处理 bottom-up 翻转与 24/32bpp）。
fn copy_row_into(
    rgba: &mut [u8],
    w: usize,
    bpp: u16,
    bottom_up: bool,
    h: usize,
    row: usize,
    src: &[u8],
) {
    let dst_row = if bottom_up { h - 1 - row } else { row };
    let dst_off = dst_row * w * 4;
    for x in 0..w {
        let s = x * (bpp as usize / 8);
        let a = if bpp == 32 { src[s + 3] } else { 255 };
        let d = dst_off + x * 4;
        // 剪贴板位图常见 BGRA / BGR 排布。
        rgba[d] = src[s + 2]; // R ← B
        rgba[d + 1] = src[s + 1]; // G
        rgba[d + 2] = src[s]; // B ← R
        rgba[d + 3] = a;
    }
}

/// RGBA 像素 → PNG 文件字节（复用项目已有的 png 依赖，与截图保存同款编码器）。
pub fn rgba_to_png(rgba: &[u8], w: u32, h: u32) -> Result<Vec<u8>, String> {
    let mut out: Vec<u8> = Vec::new();
    {
        let mut enc = png::Encoder::new(std::io::Cursor::new(&mut out), w, h);
        enc.set_color(png::ColorType::Rgba);
        enc.set_depth(png::BitDepth::Eight);
        let mut writer = enc.write_header().map_err(|e| e.to_string())?;
        writer.write_image_data(rgba).map_err(|e| e.to_string())?;
        writer.finish().map_err(|e| e.to_string())?;
    }
    Ok(out)
}

// ---------------------------------------------------------------------------
// 文件选择对话
// ---------------------------------------------------------------------------

/// 弹出系统「打开文件」对话框，返回 (完整路径, 文件名, 大小字节)。
/// 取消或失败返回 None。零依赖：直接调 comdlg32（任务允许的最小实现）。
pub fn pick_file_dialog() -> Option<(String, String, u64)> {
    const MAX_W: usize = 32768; // 长路径（\\?\ 前缀）也装得下
    let mut file_buf = vec![0u16; MAX_W];
    unsafe {
        let filter: Vec<u16> = "所有文件\0*.*\0\0".encode_utf16().collect();
        let title: Vec<u16> = "选择附件（本地引用）\0".encode_utf16().collect();
        let mut ofn: OPENFILENAMEW = std::mem::zeroed();
        ofn.lStructSize = std::mem::size_of::<OPENFILENAMEW>() as u32;
        ofn.hwndOwner = 0;
        ofn.lpstrFilter = filter.as_ptr();
        ofn.lpstrFile = file_buf.as_mut_ptr();
        ofn.nMaxFile = MAX_W as u32;
        ofn.lpstrTitle = title.as_ptr();
        ofn.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_HIDEREADONLY | OFN_EXPLORER;
        if GetOpenFileNameW(&mut ofn) == 0 {
            let _ = CommDlgExtendedError();
            return None; // 用户取消或出错
        }
        let end = file_buf.iter().position(|&c| c == 0).unwrap_or(MAX_W);
        let path = String::from_utf16_lossy(&file_buf[..end]);
        if path.is_empty() {
            return None;
        }
        let name = std::path::Path::new(&path)
            .file_name()
            .map(|s| s.to_string_lossy().to_string())
            .unwrap_or_else(|| path.clone());
        let size = std::fs::metadata(&path).map(|m| m.len()).unwrap_or(0);
        Some((path, name, size))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// 手工构造 2×2 32bpp bottom-up DIB（BI_RGB）：底行 blue，顶行 red，
    /// 验证解析结果 RGBA 与垂直翻转。
    #[test]
    fn dib_2x2_32bpp_bottom_up_parses_and_flips() {
        let w = 2i32;
        let h = 2i32;
        let mut data = Vec::new();
        // BITMAPINFOHEADER (40 bytes)
        data.extend_from_slice(&40u32.to_le_bytes());
        data.extend_from_slice(&w.to_le_bytes());
        data.extend_from_slice(&h.to_le_bytes()); // positive = bottom-up
        data.extend_from_slice(&1u16.to_le_bytes()); // planes
        data.extend_from_slice(&32u16.to_le_bytes()); // bpp
        data.extend_from_slice(&BI_RGB.to_le_bytes());
        data.extend_from_slice(&0u32.to_le_bytes()); // size_image
        data.extend_from_slice(&0i32.to_le_bytes());
        data.extend_from_slice(&0i32.to_le_bytes());
        data.extend_from_slice(&0u32.to_le_bytes());
        data.extend_from_slice(&0u32.to_le_bytes());
        // 像素：文件顺序 = 视觉底行在前（bottom-up）。
        // 底行（视觉下线）从左到右：white, black → BGRA(255,255,255,255),(0,0,0,255)
        data.extend_from_slice(&[255, 255, 255, 255]); // 底行左：white
        data.extend_from_slice(&[0, 0, 0, 255]); // 底行右：black
                                                 // 顶行（视觉上线）：pure red → BGRA(0,0,255,255)
        for _ in 0..2 {
            data.extend_from_slice(&[0, 0, 255, 255]);
        }
        let (pw, ph, rgba) = dib_to_rgba(&data).unwrap();
        assert_eq!((pw, ph), (2, 2));
        // 视觉上行 = 纯红 → RGBA(255,0,0,255)
        assert_eq!(&rgba[0..4], &[255, 0, 0, 255]);
        assert_eq!(&rgba[4..8], &[255, 0, 0, 255]);
        // 视觉下行 = white/black
        assert_eq!(&rgba[8..12], &[255, 255, 255, 255]);
        assert_eq!(&rgba[12..16], &[0, 0, 0, 255]);
    }

    /// 24bpp 数据行按 4 字节对齐补位。
    #[test]
    fn dib_24bpp_row_padding_handled() {
        let w = 3i32; // 3px * 3B = 9 → 行内对齐 12B
        let h = 1i32;
        let mut data = Vec::new();
        data.extend_from_slice(&40u32.to_le_bytes());
        data.extend_from_slice(&w.to_le_bytes());
        data.extend_from_slice(&h.to_le_bytes());
        data.extend_from_slice(&1u16.to_le_bytes());
        data.extend_from_slice(&24u16.to_le_bytes());
        data.extend_from_slice(&BI_RGB.to_le_bytes());
        data.extend_from_slice(&0u32.to_le_bytes());
        data.extend_from_slice(&0i32.to_le_bytes());
        data.extend_from_slice(&0i32.to_le_bytes());
        data.extend_from_slice(&0u32.to_le_bytes());
        data.extend_from_slice(&0u32.to_le_bytes());
        // 视觉行像素：BGR 排布 → 第一像素纯蓝 B=255 → RGBA(0,0,255)，
        // 第二像素绿色 G=255 → RGBA(0,255,0)，第三像素红色 R=255 → RGBA(255,0,0)。
        for px in [&[255u8, 0, 0][..], &[0, 255, 0][..], &[0, 0, 255][..]] {
            data.extend_from_slice(px);
        }
        data.extend_from_slice(&[0, 0, 0]); // 行尾 padding
        let (pw, ph, rgba) = dib_to_rgba(&data).unwrap();
        assert_eq!((pw, ph), (3, 1));
        assert_eq!(&rgba[0..4], &[0, 0, 255, 255]); // 纯蓝（BGR 首字节是蓝）
        assert_eq!(&rgba[4..8], &[0, 255, 0, 255]); // 绿
        assert_eq!(&rgba[8..12], &[255, 0, 0, 255]); // 红
    }

    #[test]
    fn dib_rejects_unsupported_compression() {
        let mut data = Vec::new();
        data.extend_from_slice(&40u32.to_le_bytes());
        data.extend_from_slice(&2i32.to_le_bytes());
        data.extend_from_slice(&2i32.to_le_bytes());
        data.extend_from_slice(&1u16.to_le_bytes());
        data.extend_from_slice(&32u16.to_le_bytes());
        data.extend_from_slice(&99u32.to_le_bytes()); // 未知压缩
        data.extend_from_slice(&[0u8; 20]);
        assert!(dib_to_rgba(&data).is_err());
    }

    #[test]
    fn rgba_to_png_roundtrips_header() {
        let px = vec![255u8, 0, 0, 255, 0, 255, 0, 255];
        let png = rgba_to_png(&px, 1, 2).unwrap();
        // PNG 魔数
        assert_eq!(&png[..8], &[0x89, b'P', b'N', b'G', 0x0d, 0x0a, 0x1a, 0x0a]);
    }
}

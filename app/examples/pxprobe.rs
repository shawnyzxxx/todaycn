//! Screenshot pixel probe. Reads a PNG and prints ASCII only, so the console
//! codepage (GBK here) can never mangle the output.
//!
//!   cargo run --example pxprobe            -> C:\Users\28446\tmp_out.png
//!   cargo run --example pxprobe -- <path>
//!
//! This replaces every PowerShell measuring script (px24/px25/px26): PowerShell
//! launched through the tool layer does not execute, and `cmd /c *.ps1` hangs.

use png::Transformations;

struct Img {
    w: usize,
    h: usize,
    px: Vec<[u8; 4]>,
}

fn load(path: &str) -> Result<Img, String> {
    let file = std::fs::File::open(path).map_err(|e| format!("open: {e}"))?;
    let mut dec = png::Decoder::new(std::io::BufReader::new(file));
    dec.set_transformations(Transformations::normalize_to_color8());
    let mut reader = dec.read_info().map_err(|e| format!("header: {e}"))?;
    let mut buf = vec![0u8; reader.output_buffer_size()];
    let info = reader
        .next_frame(&mut buf)
        .map_err(|e| format!("frame: {e}"))?;
    let (w, h, stride) = (info.width as usize, info.height as usize, info.line_size);
    let bpp = stride / w.max(1);
    let mut px = Vec::with_capacity(w * h);
    for y in 0..h {
        let row = &buf[y * stride..y * stride + stride];
        for x in 0..w {
            let p = &row[x * bpp..];
            let c = match info.color_type {
                png::ColorType::Rgba => [p[0], p[1], p[2], p[3]],
                png::ColorType::Rgb => [p[0], p[1], p[2], 255],
                png::ColorType::GrayscaleAlpha => [p[0], p[0], p[0], p[1]],
                png::ColorType::Grayscale => [p[0], p[0], p[0], 255],
                png::ColorType::Indexed => return Err("indexed png unsupported".into()),
            };
            px.push(c);
        }
    }
    Ok(Img { w, h, px })
}

impl Img {
    fn at(&self, x: usize, y: usize) -> [u8; 4] {
        if x >= self.w || y >= self.h {
            return [0, 0, 0, 0];
        }
        self.px[y * self.w + x]
    }
}

fn hex(c: [u8; 4]) -> String {
    format!("#{:02x}{:02x}{:02x}", c[0], c[1], c[2])
}

fn dmax(a: [u8; 4], b: [u8; 4]) -> i32 {
    let mut m = 0;
    for i in 0..3 {
        let d = (a[i] as i32 - b[i] as i32).abs();
        if d > m {
            m = d;
        }
    }
    m
}

fn parse_hex(s: &str) -> [u8; 4] {
    let b = s.trim_start_matches('#').as_bytes();
    let v = |i: usize| u8::from_str_radix(std::str::from_utf8(&b[i..i + 2]).unwrap(), 16).unwrap();
    [v(0), v(2), v(4), 255]
}

/// Collapse a run of pixels into "x_from..x_to colour" segments.
fn runs(img: &Img, y: usize, x0: usize, x1: usize) -> String {
    let mut out = String::new();
    let mut start = x0;
    let mut cur = img.at(x0, y);
    for x in x0 + 1..=x1 {
        let c = if x == x1 {
            [0, 0, 0, 255]
        } else {
            img.at(x, y)
        };
        let same = x < x1 && c[0] == cur[0] && c[1] == cur[1] && c[2] == cur[2];
        if !same {
            if start == x - 1 {
                out.push_str(&format!("x{} {}  ", start, hex(cur)));
            } else {
                out.push_str(&format!("x{}-{} {}  ", start, x - 1, hex(cur)));
            }
            start = x;
            cur = c;
        }
    }
    out.trim_end().to_string()
}

fn main() {
    let path = std::env::args()
        .nth(1)
        .unwrap_or_else(|| r"C:\Users\28446\tmp_out.png".to_string());
    let img = match load(&path) {
        Ok(i) => i,
        Err(e) => {
            println!("LOAD_FAIL {path} :: {e}");
            return;
        }
    };
    println!("FILE {path}");
    println!("SIZE {}x{}", img.w, img.h);

    // The seven checkpoints, expectations unchanged since round 29.
    let pts: [(&str, usize, usize, &str); 7] = [
        ("P1", 605, 40, "#afceec"),
        ("P2", 605, 190, "#bfd7ee"),
        ("P3", 605, 400, "#dbe4f2"),
        ("P4", 605, 700, "#f8e1ca"),
        ("P5", 900, 40, "#a8c9e8"),
        ("P6", 400, 70, "#dee7ee"),
        ("P7", 200, 10, "#dde7ee"),
    ];
    let mut pass = 0;
    let mut sum = 0;
    let mut worst = 0;
    for (name, x, y, exp) in pts {
        let act = img.at(x, y);
        let exp_c = parse_hex(exp);
        let d = dmax(act, exp_c);
        let ok = d <= 30;
        if ok {
            pass += 1;
        }
        sum += d;
        if d > worst {
            worst = d;
        }
        println!(
            "{name} ({x},{y}) act={} exp={exp} dmax={d} {}",
            hex(act),
            if ok { "PASS" } else { "FAIL" }
        );
    }
    println!("P7_PASS={pass}/7 P7_MAXDELTA={worst} P7_MEAN={}", sum / 7);

    // Regression probe from round 40 (left rail, inside the first glass bubble).
    let r = img.at(200, 70);
    println!(
        "R200_70 act={} target=#d2dce6 dmax={}",
        hex(r),
        dmax(r, parse_hex("#d2dce6"))
    );

    // Histogram over the whole canvas.
    let mut bright = 0usize;
    let mut dark = 0usize;
    let mut pure_dark = 0usize;
    let mut red = 0usize;
    for c in &img.px {
        let lum = (c[0] as u32 * 299 + c[1] as u32 * 587 + c[2] as u32 * 114) / 1000;
        if lum > 235 {
            bright += 1;
        }
        if lum < 120 {
            dark += 1;
        }
        if c[0] == 9 && c[1] == 9 && c[2] == 9 {
            pure_dark += 1;
        }
        // The temporary red probe: red channel far above the other two.
        if c[0] > 180 && c[1] < 90 && c[2] < 90 {
            red += 1;
        }
    }
    let total = img.px.len().max(1);
    println!("TOTAL={total}");
    println!(
        "BRIGHT_GT235={bright} ({:.2}%)  DARK_LT120={dark} ({:.2}%)  PURE090909={pure_dark}",
        bright as f64 * 100.0 / total as f64,
        dark as f64 * 100.0 / total as f64
    );
    println!(
        "RED_PROBE_PIXELS={red} ({:.2}%)",
        red as f64 * 100.0 / total as f64
    );

    // The divider band, run-length compressed, at a few heights.
    for y in [10usize, 200, 400, 700, 760, 790, 805] {
        println!("ROW y={y} :: {}", runs(&img, y, 580, 624));
    }
    // Full-width rows at the top, to see what covers the left rail.
    for y in [2usize, 10, 40, 70, 120] {
        println!("TOP y={y} :: {}", runs(&img, y, 0, 640));
    }
    println!("DONE");
}

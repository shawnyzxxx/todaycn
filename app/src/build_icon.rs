use std::{env, path::PathBuf, process::Command};

fn main() {
    println!("cargo:rerun-if-changed=src/today.rc");
    println!("cargo:rerun-if-changed=src/today.ico");
    println!("cargo:rerun-if-env-changed=WINDRES");
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    let msvc = env::var("CARGO_CFG_TARGET_ENV").as_deref() == Ok("msvc");
    let artifact = out.join(if msvc { "today.res" } else { "today.o" });
    let status = if msvc {
        Command::new("rc.exe")
            .args(["/nologo", "/fo"])
            .arg(&artifact)
            .arg("src/today.rc")
            .status()
    } else {
        Command::new(env::var_os("WINDRES").unwrap_or_else(|| "windres".into()))
            .args(["-i", "src/today.rc", "-O", "coff", "-o"])
            .arg(&artifact)
            .status()
    }
    .expect("Windows resource compiler not found (MinGW windres or Windows SDK rc.exe)");
    assert!(status.success(), "Failed to compile TodayCN icon");
    println!("cargo:rustc-link-arg-bin=todaycn={}", artifact.display());
}

@echo off
set "RUST_TOOLCHAIN=C:\Users\28446\.rustup\toolchains\stable-x86_64-pc-windows-gnu\bin"
set "PATH=%RUST_TOOLCHAIN%;C:\mingw64winlibs\mingw64\bin;%PATH%"
"%RUST_TOOLCHAIN%\cargo.exe" build --release > build_out.txt 2>&1
echo EXIT=%ERRORLEVEL% >> build_out.txt

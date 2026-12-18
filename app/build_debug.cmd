@echo off
C:\Users\28446\.cargo\bin\cargo.exe build > build_debug_out.txt 2>&1
echo EXIT=%ERRORLEVEL% >> build_debug_out.txt

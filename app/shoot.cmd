@echo off
set EXE=C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe
set OUT=C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\out.png
set LOG=C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\run122.txt
del "%OUT%" >nul 2>nul
del "%LOG%" >nul 2>nul
> "%LOG%" echo === shoot122 ===
>> "%LOG%" echo exe_path:
>> "%LOG%" echo   %EXE%
if exist "%EXE%" (>> "%LOG%" echo exe_exists: YES) else (>> "%LOG%" echo exe_exists: NO)
>> "%LOG%" echo exe_time:
dir "%EXE%" >> "%LOG%" 2>&1
>> "%LOG%" echo src_time:
dir "C:\Users\28446\Documents\Craft Anything\todaycn\app\src\main.rs" >> "%LOG%" 2>&1
>> "%LOG%" echo out_before:
>> "%LOG%" echo   (deleted)
start "" /wait "%EXE%" --screenshot "%OUT%"
>> "%LOG%" echo real_exitcode=%ERRORLEVEL%
>> "%LOG%" echo out_after:
dir "%OUT%" >> "%LOG%" 2>&1
>> "%LOG%" echo === end ===

@echo off
setlocal EnableExtensions DisableDelayedExpansion
if not exist "%~dp0statusline.sh" goto missing_script

rem Keep paths out of CALL's second round of variable expansion.
for %%i in (".\bash.exe") do set "AGY_CWD=%%~dpi"
set "AGY_BASH="
if defined AGY_STATUSLINE_BASH set "AGY_BASH=%AGY_STATUSLINE_BASH:"=%"
call :check_bash
if defined AGY_BASH goto find_jq
if defined ProgramFiles set "AGY_BASH=%ProgramFiles%\Git\bin\bash.exe"
call :check_bash
if defined AGY_BASH goto find_jq
if not "%ProgramFiles(x86)%"=="" set "AGY_BASH=%ProgramFiles(x86)%\Git\bin\bash.exe"
call :check_bash
if defined AGY_BASH goto find_jq
if defined LocalAppData set "AGY_BASH=%LocalAppData%\Programs\Git\bin\bash.exe"
call :check_bash
if defined AGY_BASH goto find_jq
if defined SCOOP set "AGY_BASH=%SCOOP%\apps\git\current\bin\bash.exe"
call :check_bash
if defined AGY_BASH goto find_jq
if defined USERPROFILE set "AGY_BASH=%USERPROFILE%\scoop\apps\git\current\bin\bash.exe"
call :check_bash
if defined AGY_BASH goto find_jq
for %%i in (bash.exe) do set "AGY_BASH=%%~$PATH:i"
call :check_bash
if not defined AGY_BASH goto missing_bash

:find_jq
for %%i in (jq.exe) do set "AGY_JQ=%%~$PATH:i"
if defined AGY_JQ goto run
if defined SCOOP if exist "%SCOOP%\shims\jq.exe" set "AGY_JQ=%SCOOP%\shims"
if not defined AGY_JQ if defined USERPROFILE if exist "%USERPROFILE%\scoop\shims\jq.exe" set "AGY_JQ=%USERPROFILE%\scoop\shims"
if not defined AGY_JQ if defined LocalAppData if exist "%LocalAppData%\Microsoft\WinGet\Links\jq.exe" set "AGY_JQ=%LocalAppData%\Microsoft\WinGet\Links"
if defined AGY_JQ set "PATH=%AGY_JQ%;%PATH%"

:run
"%AGY_BASH%" "%~dp0statusline.sh"
exit /b %ERRORLEVEL%

:check_bash
if not defined AGY_BASH exit /b
for %%i in ("%AGY_BASH%") do set "AGY_BASH=%%~fi"
for %%i in ("%AGY_BASH%") do set "AGY_BASH_DIR=%%~dpi"
if not exist "%AGY_BASH%" goto reject
if exist "%AGY_BASH%\*" goto reject
if not "%AGY_BASH:\System32\=%"=="%AGY_BASH%" goto reject
if not "%AGY_BASH:\WindowsApps\=%"=="%AGY_BASH%" goto reject
if /i "%AGY_BASH_DIR%"=="%AGY_CWD%" goto reject
exit /b

:reject
set "AGY_BASH="
exit /b

:missing_bash
>&2 echo Git Bash not found. Install Git for Windows or set AGY_STATUSLINE_BASH.
exit /b 127

:missing_script
>&2 echo Missing statusline.sh beside statusline.cmd.
exit /b 1

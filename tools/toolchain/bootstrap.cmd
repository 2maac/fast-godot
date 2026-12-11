@echo off
setlocal EnableExtensions EnableDelayedExpansion
rem Bootstraps the whole Grit toolchain without editor-side source logic.
rem   bootstrap.cmd <toolchain-dir> [progress-file]
rem Downloads the patch stack and Godot source, obtains a Git (pinned MinGit
rem when the host has none), applies every patch layer, then delegates to the
rem patched tree's download_toolchain.cmd for compilers/SDKs.

set "DEST=%~1"
set "PROG=%~2"
if not defined DEST set "DEST=%USERPROFILE%\patch_stack_toolchain"

set "STACK_URL=https://github.com/2maac/godot-performance-patches/archive/refs/heads/4.8-stable.tar.gz"
set "MINGIT_URL=https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.2/MinGit-2.56.1.2-64-bit.zip"
set "MINGIT_SHA=e9a9cad9be796c049d2bf709aadb728d85615011675b8e0c67548bda66f30d28"

if not exist "%DEST%\engine\source\tools\toolchain\download_toolchain.cmd" goto :bootstrap
call "%DEST%\engine\source\tools\toolchain\download_toolchain.cmd" "%DEST%" "%PROG%"
endlocal & exit /b %ERRORLEVEL%

:bootstrap

set "WORK=%DEST%\.bootstrap-work"
if exist "%WORK%" rmdir /s /q "%WORK%"
mkdir "%WORK%" || goto :fail

call :progress 2 "Downloading the patch stack"
curl.exe -sSfL --retry 3 -o "%WORK%\stack.tar.gz" "%STACK_URL%" || goto :fail
mkdir "%WORK%\stack" || goto :fail
tar.exe -xzf "%WORK%\stack.tar.gz" -C "%WORK%\stack" --strip-components=1 || goto :fail

set "PIN="
for /f "tokens=2 delims== " %%A in ('findstr /b "godot_commit" "%WORK%\stack\patches\upstream.lock"') do set "PIN=%%~A"
set "PIN=%PIN:"=%"
if not defined PIN goto :fail

call :progress 6 "Downloading the engine source"
curl.exe -sSfL --retry 3 -o "%WORK%\godot.tar.gz" "https://github.com/godotengine/godot/archive/%PIN%.tar.gz" || goto :fail
mkdir "%WORK%\godot" || goto :fail
tar.exe -xzf "%WORK%\godot.tar.gz" -C "%WORK%\godot" --strip-components=1 || goto :fail

set "GIT=git"
git --version >nul 2>&1
if errorlevel 1 (
  call :progress 9 "Downloading a portable Git"
  curl.exe -sSfL --retry 3 -o "%WORK%\mingit.zip" "%MINGIT_URL%" || goto :fail
  set "GOT="
  for /f "delims=" %%H in ('certutil -hashfile "%WORK%\mingit.zip" SHA256 ^| findstr /r "^[0-9a-fA-F][0-9a-fA-F]*$"') do (
    set "H=%%H"
    set "H=!H: =!"
    if not defined GOT set "GOT=!H!"
  )
  if /i not "!GOT!"=="%MINGIT_SHA%" goto :fail
  mkdir "%WORK%\mingit" || goto :fail
  tar.exe -xf "%WORK%\mingit.zip" -C "%WORK%\mingit" || goto :fail
  set "GIT=%WORK%\mingit\cmd\git.exe"
)
"%GIT%" --version >nul 2>&1 || goto :fail

call :progress 12 "Applying the patch stack"
dir /b /s /o:n "%WORK%\stack\patches\*.patch" > "%WORK%\patches.txt" || goto :fail
for /f "usebackq delims=" %%P in ("%WORK%\patches.txt") do (
  "%GIT%" -C "%WORK%\godot" apply --whitespace=nowarn "%%P"
  if errorlevel 1 goto :fail
)

if exist "%DEST%\engine" rmdir /s /q "%DEST%\engine"
call "%WORK%\godot\tools\toolchain\download_toolchain.cmd" "%DEST%" "%PROG%"
if errorlevel 1 goto :fail
rmdir /s /q "%WORK%"
endlocal & exit /b 0

:progress
rem %1 percent, %2 label
echo GRIT_PROGRESS %~1 %~2
if defined PROG echo GRIT_PROGRESS %~1 %~2>>"%PROG%"
exit /b 0

:fail
echo GRIT_ERROR the bootstrap failed
if defined PROG echo GRIT_ERROR the bootstrap failed>>"%PROG%"
if exist "%WORK%" rmdir /s /q "%WORK%"
endlocal & exit /b 1

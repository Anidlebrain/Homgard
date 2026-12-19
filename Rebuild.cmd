@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not defined HOMGARD_GAME set /p "HOMGARD_GAME=Steam Homgard installation directory: "
python -B -X utf8 package.py --verify
if errorlevel 1 (
    popd
    pause
    exit /b 1
)
popd
pause

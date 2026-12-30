@echo off
setlocal
cd /d "%~dp0"
if not exist "venv\Scripts\python.exe" (
    echo Once setup_server.cmd calistirin.
    exit /b 1
)
if not exist "models\TwoStream_complete.pth" (
    echo Ses modeli bulunamadi. Proje kokunde git lfs pull calistirin.
    exit /b 1
)
"venv\Scripts\python.exe" -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --workers 1
exit /b %errorlevel%

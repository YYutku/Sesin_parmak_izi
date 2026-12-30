@echo off
setlocal
cd /d "%~dp0"
if not exist "venv\Scripts\python.exe" (
    py -3.11 -m venv venv
    if errorlevel 1 goto :failed
)
"venv\Scripts\python.exe" -m pip install --upgrade pip
if errorlevel 1 goto :failed
"venv\Scripts\python.exe" -m pip install -r requirements.txt
if errorlevel 1 goto :failed
echo Sunucu kurulumu tamamlandi.
exit /b 0
:failed
echo Kurulum basarisiz. Yukaridaki hata mesajini kontrol edin.
exit /b 1

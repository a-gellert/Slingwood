@echo off
cd /d "%~dp0"
if not exist dist\web\index.html python tools\build.py
start "" http://127.0.0.1:8090/
python -m http.server 8090 --bind 127.0.0.1 --directory dist\web

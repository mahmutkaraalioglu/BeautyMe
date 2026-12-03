@echo off
title BeautyMe - FastAPI Backend
cd /d "%~dp0backend"
call venv\Scripts\activate.bat
echo Starting BeautyMe FastAPI Backend on http://0.0.0.0:8000 ...
uvicorn api.main:app --host 0.0.0.0 --port 8000
pause

@echo off
title BeautyMe - FastAPI Backend
cd /d "%~dp0backend"
echo Starting BeautyMe FastAPI Backend on http://0.0.0.0:8000 ...
venv\Scripts\python.exe -m uvicorn api.main:app --host 0.0.0.0 --port 8000
pause

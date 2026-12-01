@echo off
title D-Care SATUSEHAT Proxy (Port 8085)
cd /d "%~dp0.."
echo Menjalankan jembatan SATUSEHAT Kemenkes untuk D-Care...
python scripts\satusehat_proxy.py
pause

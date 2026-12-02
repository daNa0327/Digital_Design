@echo off
rem RVA run_agent: put rtl\, tb\ (self-checking TB) and spec.md under dut\<name>\ and run:
rem   run_agent.bat <name>            (or a folder path)
rem   run_agent.bat <name> --check-only
rem Without arguments (double-click) it lists the folders under dut\ and asks for a name.
setlocal
cd /d "%~dp0"
chcp 65001 >nul
set PYTHONIOENCODING=utf-8
if not exist ".venv\Scripts\python.exe" (
  echo .venv not found. Create it first: python -m venv .venv ^&^& .venv\Scripts\pip install -r requirements.txt
  exit /b 2
)
if "%~1"=="" goto ask
".venv\Scripts\python.exe" -m scripts.run_agent --dut %*
goto done
:ask
".venv\Scripts\python.exe" -m scripts.run_agent --ask
:done
set RC=%ERRORLEVEL%
pause
exit /b %RC%

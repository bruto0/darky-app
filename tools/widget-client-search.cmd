@echo off
rem Find clients in the impulseCRM client widget (read-only).
rem Key may be a phone (+7...), a client_id (needs --secret/WIDGET_SECRET) or a
rem socialPage prefix (https://t.me/).
rem Prints: id, name, status (pipeline/stage), deposit, bonus, RFM, LTV, tags, age,
rem the number of visits in the period (default 3m; formats 3w/6m/1y) and, for
rem socialPage prefixes, the client secret (use --no-secret to hide it).
rem Picks the first working Python 3.8+ in this order:
rem   1) DSH runtime
rem   2) YubiKey Manager
rem   3) py -3 launcher
rem   4) python from PATH
rem Set WIDGET_DEBUG=1 to see which interpreter was chosen.
rem Usage: widget-client-search.cmd virage https://t.me/
rem        widget-client-search.cmd darky +79000000001 --period 1y
rem        widget-client-search.cmd halo 5024 --secret <64hex> --period 6m
rem The first argument may also be a full URL (https://demo.impulsecrm.ru).
rem Aliases: darky, virage, halo (case-insensitive; virage and halo are the same tenant).
setlocal
chcp 65001 >nul
set "PYTHONIOENCODING=utf-8"
set "PY="
set "DSH_PY=%USERPROFILE%\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe"
set "YUBICO_PY=C:\Program Files\Yubico\YubiKey Manager\python.exe"
set "CHECK=import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)"

if exist "%DSH_PY%" (
  "%DSH_PY%" -c "%CHECK%" >nul 2>nul
  if not errorlevel 1 set PY="%DSH_PY%"
)

if not defined PY if exist "%YUBICO_PY%" (
  "%YUBICO_PY%" -c "%CHECK%" >nul 2>nul
  if not errorlevel 1 set PY="%YUBICO_PY%"
)

if not defined PY (
  py -3 -c "%CHECK%" >nul 2>nul
  if not errorlevel 1 set "PY=py -3"
)

if not defined PY (
  python -c "%CHECK%" >nul 2>nul
  if not errorlevel 1 set "PY=python"
)

if not defined PY (
  echo Python 3.8+ not found. Install Python or edit the paths in this file. 1>&2
  exit /b 2
)

if "%WIDGET_DEBUG%"=="1" echo Using Python: %PY% 1>&2

%PY% "%~dp0widget-client-search.py" %*
exit /b %ERRORLEVEL%

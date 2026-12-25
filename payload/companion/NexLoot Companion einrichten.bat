@echo off
rem Oeffnet die Einstellungen der NexLoot Companion-App.
rem (1.6.2: ueber conhost --headless, damit Windows 11 kein Terminal-Fenster in der Taskleiste zeigt)
set "NEXPS=%~dp0NexLootCompanion.ps1"
if not exist "%SystemRoot%\System32\conhost.exe" goto plain
start "" "%SystemRoot%\System32\conhost.exe" --headless powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%NEXPS%" -Setup
goto :eof
:plain
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%NEXPS%" -Setup

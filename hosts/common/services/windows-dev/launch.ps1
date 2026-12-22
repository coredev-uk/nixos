# `windows-dev launch`: starts a command line (base64 of its UTF-8) on the signed-in desktop. ssh's
# own session has no desktop; an interactive scheduled task runs in the user's, without the
# administrator rights ssh has. Replaces whatever still runs from C:\work.
param([string]$Encoded)
$ErrorActionPreference = 'Stop'
$command = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Encoded))

Get-Process | Where-Object Path -Like 'C:\work\*' | Stop-Process -Force
Remove-Item C:\work\run -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force C:\work\run | Out-Null
@"
@echo off
cd /d C:\work
$command > C:\work\run\stdout.txt 2> C:\work\run\stderr.txt
> C:\work\run\exit.txt echo %ERRORLEVEL%
"@ | Set-Content C:\work\run.cmd -Encoding ascii

$action = New-ScheduledTaskAction -Execute conhost.exe -Argument '--headless cmd.exe /c C:\work\run.cmd'
$principal = New-ScheduledTaskPrincipal -UserId "$env:COMPUTERNAME\dev" -LogonType Interactive -RunLevel Limited
# The defaults drop a second start without a word, and stop a program after three days.
$settings = New-ScheduledTaskSettingsSet -MultipleInstances Parallel -ExecutionTimeLimit 0
Register-ScheduledTask -TaskName windows-dev-launch -Action $action -Principal $principal -Settings $settings -Force | Out-Null
Start-ScheduledTask windows-dev-launch

# Starting a task reports success even when nobody is signed in to run it.
for ($i = 0; $i -lt 50 -and -not (Test-Path C:\work\run\stdout.txt); $i++) { Start-Sleep -Milliseconds 200 }
if (-not (Test-Path C:\work\run\stdout.txt)) { throw 'Nothing started: is the desktop signed in?' }

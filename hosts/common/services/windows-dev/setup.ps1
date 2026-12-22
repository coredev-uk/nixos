# Runs once, elevated, at the first sign-in (autounattend.xml). Its log is C:\work\setup.log;
# `windows-dev build` waits for C:\work\setup.done.
New-Item -ItemType Directory -Force C:\work | Out-Null
Start-Transcript C:\work\setup.log
Copy-Item "$PSScriptRoot\launch.ps1" C:\work\
# Files from the disc come read-only.
Set-ItemProperty C:\work\launch.ps1 IsReadOnly $false

function Set-Reg($path, $name, $value, $type = 'DWord') {
  if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
  New-ItemProperty -Path $path -Name $name -Value $value -PropertyType $type -Force | Out-Null
}
$user = 'HKCU:\Software\Microsoft\Windows\CurrentVersion'
$policy = 'HKLM:\SOFTWARE\Policies\Microsoft'

# Signed in, awake and unlocked from every boot on.
Set-Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\PasswordLess\Device' DevicePasswordLessBuildVersion 0
Remove-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' AutoLogonCount -ErrorAction SilentlyContinue
Set-LocalUser dev -PasswordNeverExpires $true
powercfg /change standby-timeout-ac 0
powercfg /change monitor-timeout-ac 0
powercfg /h off
Set-Reg 'HKCU:\Control Panel\Desktop' ScreenSaveActive '0' String
Set-Reg 'HKCU:\Control Panel\Desktop' ForegroundLockTimeout 0
Set-Reg "$policy\Windows\Personalization" NoLockScreen 1

# Nothing restarts it or opens over a program under test. `windows-dev build` is the update.
Set-Reg "$policy\Windows\WindowsUpdate\AU" NoAutoUpdate 1
Set-Reg "$policy\Windows\OOBE" DisablePrivacyExperience 1
Set-Reg "$policy\Edge" HideFirstRunExperience 1
Set-Reg "$policy\Windows\OneDrive" DisableFileSyncNGSC 1
Set-Reg "$policy\Windows\WindowsAI" DisableAIDataAnalysis 1
Set-Reg "$policy\Windows\WindowsAI" AllowRecallEnablement 0
Set-Reg "$user\UserProfileEngagement" ScoobeSystemSettingEnabled 0
Set-Reg "$user\PushNotifications" ToastEnabled 0

# Fresh, unsigned builds start. UAC and Defender stay as on anyone's PC: programs are tested
# against those.
Set-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' VerifiedAndReputablePolicyState 0
Set-Reg "$policy\Windows\System" EnableSmartScreen 0
Add-MpPreference -ExclusionPath C:\work
Set-MpPreference -SubmitSamplesConsent NeverSend
Set-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' LongPathsEnabled 1

# A crash reports nothing on screen. Leave Windows Error Reporting's LocalDumps unset: Sona
# refuses protected video while they are on.
Set-Reg 'HKLM:\SOFTWARE\Microsoft\Windows\Windows Error Reporting' DontShowUI 1

# `windows-dev reset` pulls the plug, and swaps the disk under the TPM.
bcdedit /set '{current}' bootstatuspolicy IgnoreAllFailures
Set-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\BitLocker' PreventDeviceEncryption 1

Start-Process msiexec -Wait -ArgumentList '/i', "`"$PSScriptRoot\qemu-ga-x86_64.msi`"", '/qn', '/norestart'

# `build` connects the network when the agent above answers.
while (-not (Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object IPv4Connectivity -eq Internet)) {
  Start-Sleep 2
}

# ssh by key only. Windows' own server: the stand-alone releases have open bugs. cmd.exe stays its
# shell, as PowerShell there breaks scp. It comes from Windows Update, which can fail once.
for ($try = 0; $try -lt 5 -and -not (Get-Service sshd -ErrorAction SilentlyContinue); $try++) {
  Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
}
Set-Service sshd -StartupType Automatic
Start-Service sshd
$keys = 'C:\ProgramData\ssh\administrators_authorized_keys'
Copy-Item "$PSScriptRoot\key.pub" $keys -Force
Set-ItemProperty $keys IsReadOnly $false
icacls $keys /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F'
$conf = 'C:\ProgramData\ssh\sshd_config'
(Get-Content $conf) -replace '^#?PasswordAuthentication.*', 'PasswordAuthentication no' | Set-Content $conf -Encoding ascii
Restart-Service sshd
Set-NetFirewallRule -Name OpenSSH-Server-In-TCP -Profile Any

'done' | Set-Content C:\work\setup.done
Stop-Transcript

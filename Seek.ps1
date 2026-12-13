# ===== PC Tuning By Seek | FiveM Low Latency ULTRA++ (no QoS) | edited: more net speed + latency + display =====
# NOTE: this is an EDITED LOCAL COPY. Run it as a file:  powershell -NoP -EP Bypass -File .\Seek.ps1   (undo: add -Undo / keep: add -KeepExisting)
#       The irm lines below download the ORIGINAL script from GitHub, which does not contain these extra values.
# Quick run (paste into cmd / Win+R / any PowerShell - no need to open Admin yourself, the script asks for it):
#   powershell -NoP -EP Bypass -C "[Net.ServicePointManager]::SecurityProtocol=3072; irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1 | iex"
# License key   : no longer required (-Key is still accepted but ignored, so old commands keep working)
# Undo           : use this form instead ->  & ([scriptblock]::Create((irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1))) -Undo
# Keep existing  : same, but use -KeepExisting
# Old values are saved to the same backup file, everything can be undone with -Undo
# After a FiveM update (GTAProcess name changes) -> run it again
# Timer Resolution 0.5ms: installed as Scheduled Task SeekTimerResolution (runs hidden at boot) / no Power Plan
# SOCD: installed as Scheduled Task SeekSocd (runs hidden at logon) - set key pairs/mode in the $Socd* lines below
# RAM cleaner: installed as Scheduled Task SeekRamClean (runs hidden at logon) - set interval / protected game in the $Ram* lines below
# X3D split: installed as Scheduled Task SeekX3d (dual-chiplet Ryzen X3D only: game -> V-Cache cores, Discord/browser -> other cores) - set the app lists in the $X3d* lines below
param([switch]$Undo, [switch]$KeepExisting, [switch]$Elevated, [string]$Key = '')

# ---- Machine checks + auto-elevate to Admin (supports irm|iex / running as a file / pwsh 7 / 32-bit PowerShell) ----
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$doUndo = ($Undo.IsPresent -or "$env:SEEK" -match 'undo')
$doKeep = ($KeepExisting.IsPresent -or "$env:SEEK" -match 'keep')
$env:SEEK = $null


if ([Environment]::OSVersion.Version.Major -lt 10) { Write-Host 'This script only works on Windows 10 / 11' -F Red; return }
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { Write-Host 'PowerShell on this PC is restricted (Constrained Language) - cannot run this script' -F Red; return }
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$wrongHost = ($PSVersionTable.PSEdition -eq 'Core') -or ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess)
if (-not $isAdmin -or $wrongHost) {
    if ($Elevated) { Write-Host 'Could not get Admin rights: right-click PowerShell > Run as administrator, then paste the command again' -F Red; return }
    $self = $PSCommandPath
    if (-not $self) {    # Running via irm|iex: save the script itself to a temp file (UTF-8 BOM) so it can be relaunched as Admin
        try {
            $txt = (Get-PSCallStack)[0].Position.StartScriptPosition.GetFullScript()   # full text of the script that iex is running
            if (-not $txt -or $txt.Length -le 5000) { $txt = $MyInvocation.MyCommand.ScriptBlock.ToString() }
            if ($txt.Length -gt 5000) { $self = Join-Path $env:TEMP 'SeekTweak.ps1'; [IO.File]::WriteAllText($self, $txt, (New-Object Text.UTF8Encoding $true)) }
        } catch {}
    }
    if (-not $self) { Write-Host 'Cannot elevate automatically: right-click PowerShell > Run as administrator, then paste the command again' -F Red; return }
    $psExe = "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe"
    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) { $psExe = "$env:windir\Sysnative\WindowsPowerShell\v1.0\powershell.exe" }
    $sw = ''; if ($doUndo) { $sw += ' -Undo' }; if ($doKeep) { $sw += ' -KeepExisting' }; if ($Key) { $sw += " -Key `"$Key`"" }
    $sp = @{ FilePath = $psExe; ArgumentList = "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$self`" -Elevated$sw" }
    if (-not $isAdmin) { $sp.Verb = 'RunAs'; Write-Host 'Requesting Admin rights: click Yes in the window that pops up' -F Cyan }
    try { Start-Process @sp } catch { Write-Host 'Admin request cancelled' -F Yellow }
    return
}
try {    # warn if the elevating account is not the logged-in user (HKCU values and SOCD go to the account running the script)
    $cu = (Get-CimInstance Win32_ComputerSystem -EA Stop).UserName
    if ($cu -and $cu -ne "$env:USERDOMAIN\$env:USERNAME") {
        Write-Host "Warning: the logged-in user is $cu but the script is running as $env:USERDOMAIN\$env:USERNAME - per-user settings and SOCD will be applied to the latter account" -F Yellow
    }
} catch {}

# ---- SOCD (opposite keys pressed together) edit here ----
$SocdPairs  = 'A+D', 'W+S', 'Left+Right', 'Up+Down'   # opposing key pairs, any keys allowed, e.g. 'Q+E', 'Z+X', 'D1+D2'
$SocdMode   = 'Last'    # Last = the key pressed last wins (like Snap Tap)  |  Neutral = both keys held = nothing moves
$SocdApps   = '*'       # '*' = all programs  |  or specific games only, e.g. 'GTA5','FiveM*'
$SocdToggle = 'Scroll'  # key to toggle SOCD on/off while playing (ScrollLock)  '' = none

# ---- RAM cleaner (background, low priority, no stutter) edit here ----
$RamEvery     = 60                   # seconds between each clean (60 = every 1 minute)
$RamProtect   = 'GTA5*', 'FiveM*'    # the game's own memory is never emptied (that is what makes games hitch) - set @() to clean it too
$RamFreeBelow = 1536                 # MB: only drop LOW-priority standby RAM when free RAM is below this ...
$RamStandby   = 1024                 # MB: ... and the standby list is bigger than this

# ---- X3D CCD split (only on dual-chiplet Ryzen X3D: 7900X3D / 7950X3D / 9900X3D / 9950X3D - ignored on every other CPU) edit here ----
$X3dEnable = $true
$X3dEvery  = 3                                   # seconds between checks
$X3dGame   = 'GTA5*', 'FiveM*'                   # these run ONLY on the 3D V-Cache cores (process names, no .exe, * allowed)
$X3dOther  = 'Discord*', 'Teams', 'ms-teams', 'Slack', 'Zoom', 'Telegram', 'Spotify', 'chrome', 'msedge', 'firefox', 'brave', 'opera', 'vivaldi',
             'obs64', 'obs32', 'Streamlabs*', 'steamwebhelper', 'EpicWebHelper', 'RiotClient*', 'Battle.net', 'OneDrive', 'qbittorrent', 'uTorrent',
             'TeamSpeak', 'ts3client_win64', 'Mumble', 'voicemeeter*'    # these are moved to the OTHER cores while the game is running

# ---- ULTRA+ harsh switches (OFF by default: they trade security / heat for little or no gain on modern CPUs) ----
$CpuMitigationsOff = $false   # $true = turn off Spectre/Meltdown CPU mitigations (small gain on old Intel, ~none on new CPUs, weaker security)
$CpuIdleOff        = $false   # $true = CPU never enters idle C-states (lowest wake-up latency, but hotter + more power; not for laptops)
$HypervisorOff    = $true    # $true = bcdedit hypervisorlaunchtype off (slightly lower timer/interrupt latency, but WSL2 / Docker / Hyper-V / Windows Sandbox stop working)
$FastDns          = '1.1.1.1', '1.0.0.1'   # e.g. '1.1.1.1','1.0.0.1' (Cloudflare) or '8.8.8.8','8.8.4.4' (Google): sets DNS on the active adapters, -Undo puts the old DNS back. @() = leave DNS alone

$dir = "$env:ProgramData\SeekTweak"; $bkFile = "$dir\backup.json"
New-Item $dir -ItemType Directory -Force | Out-Null
$bk = @{}
if (Test-Path $bkFile) {
    try { (Get-Content $bkFile -Raw -Encoding UTF8 -EA Stop | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $bk[$_.Name] = $_.Value } }
    catch { Write-Host "Cannot read backup file, stopping: $bkFile" -F Red; return }
}
function Save-Bk { $bk | ConvertTo-Json -Depth 4 | Set-Content $bkFile -Encoding UTF8 }
$script:ok = 0; $script:skip = 0; $script:kept = 0; $script:cur = $null; $script:base = 0

function Sec($t) {
    if ($script:cur) { Write-Host ("  {0,-34} {1,5} values" -f $script:cur, ($script:ok - $script:base)) -F DarkGray }
    $script:cur = $t; $script:base = $script:ok
}
function To-Ps($k) { $k.Name -replace '^HKEY_LOCAL_MACHINE', 'HKLM:' -replace '^HKEY_CURRENT_USER', 'HKCU:' }

# Ask whether to restart now: shows a Yes/No popup (if a window cannot be shown, asks in the PowerShell console instead)
function Ask-Restart {
    $msg = "Setup is finished. A restart is required for all settings to take effect.`n`nRestart now?`n(Save your work and close your programs before clicking Yes)"
    try {
        [System.Media.SystemSounds]::Asterisk.Play()
        Add-Type -AssemblyName System.Windows.Forms -EA Stop
        $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
        $yes = ([System.Windows.Forms.MessageBox]::Show($owner, $msg, 'PC Tuning By Seek', 'YesNo', 'Question') -eq 'Yes')
        $owner.Dispose()
    } catch {
        $yes = ((Read-Host "Restart now? (Y = restart / N = later)") -match '^(y|yes)$')
    }
    if ($yes) {
        Write-Host "Restarting in 5 seconds..." -F Yellow
        Start-Sleep -Seconds 5
        Restart-Computer -Force
    } else {
        Write-Host "Not restarting yet: some settings only take effect after a restart, so remember to restart the PC yourself" -F Yellow
    }
}

function Set-Reg($Path, $Name, $Value, $Type = 'DWord') {
    $Path = $Path -replace '^HKEY_LOCAL_MACHINE', 'HKLM:' -replace '^HKEY_CURRENT_USER', 'HKCU:'    # accept regedit-style hive names
    $id = "reg|$Path|$Name"; $added = $false
    try {
        $had = $false; $old = $null; $kind = $null
        if (Test-Path -LiteralPath $Path) {
            $k = Get-Item -LiteralPath $Path -EA Stop
            if ($k.GetValueNames() -contains $Name) {
                $had = $true
                $old = $k.GetValue($Name, $null, 'DoNotExpandEnvironmentNames'); $kind = "$($k.GetValueKind($Name))"
            }
        }
        if ($doKeep -and $had -and -not $bk.ContainsKey($id)) { $script:kept++; return }
        if (-not $bk.ContainsKey($id)) { $bk[$id] = @{ Value = $old; Kind = $kind }; $added = $true }
        if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force -EA Stop | Out-Null }
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force -EA Stop | Out-Null
        $script:ok++
    } catch { if ($added) { $bk.Remove($id) }; $script:skip++ }
}
function Set-Many($Path, $Values, $Type = 'DWord') { foreach ($n in $Values.Keys) { Set-Reg $Path $n $Values[$n] $Type } }
# Sets Name=Value under [Section] in an existing ini file (e.g. citizenfx.ini), backed up like Set-Reg for -Undo.
function Set-Ini($Path, $Section, $Name, $Value) {
    $id = "ini|$Path|$Section|$Name"
    try {
        if (-not (Test-Path -LiteralPath $Path)) { $script:skip++; return }
        $lines = New-Object System.Collections.Generic.List[string]
        (Get-Content -LiteralPath $Path -Encoding UTF8 -EA Stop) | ForEach-Object { $lines.Add($_) }
        $secStart = -1; $secEnd = $lines.Count
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i].Trim() -match '^\[(.+)\]$') {
                if ($secStart -ge 0) { $secEnd = $i; break }
                if ($Matches[1] -eq $Section) { $secStart = $i }
            }
        }
        $lineIdx = -1
        if ($secStart -ge 0) {
            for ($i = $secStart + 1; $i -lt $secEnd; $i++) {
                $kv = $lines[$i] -split '=', 2
                if ($kv.Count -eq 2 -and $kv[0].Trim() -eq $Name) { $lineIdx = $i; break }
            }
        }
        $had = ($lineIdx -ge 0); $old = $null
        if ($had) { $old = ($lines[$lineIdx] -split '=', 2)[1] }
        if ($doKeep -and $had -and -not $bk.ContainsKey($id)) { $script:kept++; return }
        if (-not $bk.ContainsKey($id)) { $bk[$id] = @{ Had = $had; Value = $old } }
        if ($had) { $lines[$lineIdx] = "$Name=$Value" }
        elseif ($secStart -ge 0) { $lines.Insert($secStart + 1, "$Name=$Value") }
        else { $lines.Add(''); $lines.Add("[$Section]"); $lines.Add("$Name=$Value") }
        Set-Content -LiteralPath $Path -Value $lines -Encoding UTF8 -EA Stop
        $script:ok++
    } catch { $script:skip++ }
}
function Set-Svc($Names, $Start) {
    foreach ($n in $Names) { if (Test-Path -LiteralPath "$svc\$n") { Set-Reg "$svc\$n" Start $Start } }
}
function Set-Bcd($Name, $Value) {
    try {
        $id = "bcd2|$Name"
        if (-not $bk.ContainsKey($id)) {
            $m = bcdedit /enum '{current}' 2>$null | Select-String "^\s*$Name\s+(\S+)"
            $bk[$id] = if ($m) { $m.Matches[0].Groups[1].Value } else { '' }
        }
        bcdedit /set $Name $Value 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { $script:ok++ } else { $script:skip++ }
    } catch { $script:skip++ }
}
# Reads regedit (.reg) style blocks:  [HKEY_LOCAL_MACHINE\...]  then  "Name"=dword:0000000a  /  "Name"="text"  /  "Name"=hex:0a,00
# (the old short form  Name=d:10  /  Name=s:text  is still accepted). HKEY_ hive names are converted to HKLM: / HKCU: inside Set-Reg.
function Import-Reg([string]$Text) {
    $path = $null
    foreach ($line in ($Text -split "\r?\n")) {
        $l = $line.Trim()
        if (-not $l -or $l.StartsWith('#') -or $l.StartsWith(';') -or $l -like 'Windows Registry Editor*') { continue }
        if ($l.StartsWith('[')) { $path = $l.Substring(1, $l.Length - 2); continue }
        if (-not $path) { continue }
        if ($l -match '^"((?:[^"\\]|\\.)*)"=(.*)$') {      # regedit form:  "Name"=dword:xxxxxxxx | "text" | hex:aa,bb
            $name = $Matches[1] -replace '\\(["\\])', '$1'; $data = $Matches[2].Trim()
            if ($data -match '^dword:([0-9a-fA-F]{1,8})$') { Set-Reg $path $name ([Convert]::ToInt32($Matches[1], 16)) 'DWord' }
            elseif ($data -match '^"((?:[^"\\]|\\.)*)"$') { Set-Reg $path $name ($Matches[1] -replace '\\(["\\])', '$1') 'String' }
            elseif ($data -match '^hex:([0-9a-fA-F]{2}(,[0-9a-fA-F]{2})*)$') { Set-Reg $path $name ([byte[]]($Matches[1] -split ',' | ForEach-Object { [Convert]::ToByte($_, 16) })) 'Binary' }
            else { $script:skip++ }
            continue
        }
        $i = $l.IndexOf('=')                                # old short form:  Name=d:10  /  Name=s:text  /  Name=b:aa,bb
        if ($i -lt 1) { continue }
        $name = $l.Substring(0, $i); $t = [string]$l[$i + 1]; $raw = $l.Substring($i + 3)
        if ($t -eq 'd') {
            $n = 0
            if ([int]::TryParse($raw, [ref]$n)) { Set-Reg $path $name $n 'DWord' }
            elseif ($raw -match '^(0x)?[0-9a-fA-F]+$') { try { Set-Reg $path $name ([Convert]::ToInt32(($raw -replace '^0x', ''), 16)) 'DWord' } catch { $script:skip++ } }
            else { $script:skip++ }
        }
        elseif ($t -eq 's') { Set-Reg $path $name $raw 'String' }
        elseif ($t -eq 'b') { Set-Reg $path $name ([byte[]]($raw -split ',' | ForEach-Object { [Convert]::ToByte($_, 16) })) 'Binary' }
    }
}

$svc = 'HKLM:\SYSTEM\CurrentControlSet\Services'
$ifeo = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
$adapters = @(Get-NetAdapter -Physical -EA SilentlyContinue | Where-Object Status -eq 'Up')
$allPhys = @(Get-NetAdapter -Physical -EA SilentlyContinue)
$cpuName = ''; $cpuCores = 0
try { $cpu0 = Get-CimInstance Win32_Processor -EA Stop | Select-Object -First 1; $cpuName = "$($cpu0.Name)"; $cpuCores = [int]$cpu0.NumberOfCores } catch {}
$x3dDual = ($X3dEnable -and $cpuName -match 'X3D' -and $cpuCores -gt 8)    # 12/16-core X3D = two chiplets, only one has the V-Cache

# ---------- UNDO ----------
if ($doUndo) {
    foreach ($id in @($bk.Keys)) {
        $p = $id.Split('|'); $o = $bk[$id]
        try {
            switch ($p[0]) {
                'reg' {
                    if ($o.Kind) {
                        $v = $o.Value
                        if ($o.Kind -eq 'Binary') { $v = [byte[]]$o.Value }
                        elseif ($o.Kind -eq 'MultiString') { $v = [string[]]$o.Value }
                        elseif ($o.Kind -eq 'DWord') { $v = [int]$o.Value }
                        elseif ($o.Kind -eq 'QWord') { $v = [long]$o.Value }
                        New-ItemProperty -LiteralPath $p[1] -Name $p[2] -Value $v -PropertyType $o.Kind -Force -EA Stop | Out-Null
                    } else {
                        Remove-ItemProperty -LiteralPath $p[1] -Name $p[2] -EA Stop
                        if ($p[1] -like '*\Image File Execution Options\*\PerfOptions') {
                            foreach ($q in $p[1], (Split-Path $p[1])) {
                                $kk = Get-Item -LiteralPath $q -EA SilentlyContinue
                                if ($kk -and -not $kk.GetValueNames() -and -not $kk.GetSubKeyNames()) { Remove-Item -LiteralPath $q -EA SilentlyContinue }
                            }
                        }
                    }
                }
                'ini'   {
                    if (Test-Path -LiteralPath $p[1]) {
                        $lines = New-Object System.Collections.Generic.List[string]
                        (Get-Content -LiteralPath $p[1] -Encoding UTF8 -EA Stop) | ForEach-Object { $lines.Add($_) }
                        $secStart = -1; $secEnd = $lines.Count
                        for ($i = 0; $i -lt $lines.Count; $i++) {
                            if ($lines[$i].Trim() -match '^\[(.+)\]$') {
                                if ($secStart -ge 0) { $secEnd = $i; break }
                                if ($Matches[1] -eq $p[2]) { $secStart = $i }
                            }
                        }
                        $lineIdx = -1
                        if ($secStart -ge 0) {
                            for ($i = $secStart + 1; $i -lt $secEnd; $i++) {
                                $kv = $lines[$i] -split '=', 2
                                if ($kv.Count -eq 2 -and $kv[0].Trim() -eq $p[3]) { $lineIdx = $i; break }
                            }
                        }
                        if ($o.Had) { if ($lineIdx -ge 0) { $lines[$lineIdx] = "$($p[3])=$($o.Value)" } }
                        elseif ($lineIdx -ge 0) { $lines.RemoveAt($lineIdx) }
                        Set-Content -LiteralPath $p[1] -Value $lines -Encoding UTF8 -EA Stop
                    }
                }
                'rss'   { Set-NetAdapterRss -Name $p[1] -BaseProcessorNumber ([int]$o.Base) -MaxProcessors ([int]$o.Max) -EA Stop }
                'pcfg'  { powercfg /setacvalueindex $p[1] $p[2] $p[3] $o.AC | Out-Null; powercfg /setdcvalueindex $p[1] $p[2] $p[3] $o.DC | Out-Null }
                'task'  { Enable-ScheduledTask -TaskPath $p[1] -TaskName $p[2] -EA Stop | Out-Null }
                'nic'   { Get-NetAdapterAdvancedProperty -Name $p[1] -AllProperties | Where-Object RegistryKeyword -eq $p[2] | Set-NetAdapterAdvancedProperty -RegistryValue @($o) -NoRestart }
                'bind'  { Enable-NetAdapterBinding -Name $p[1] -ComponentID $p[2] }
                'off'   { $h = @{ $p[1] = "$o" }; Set-NetOffloadGlobalSetting @h }
                'power' { powercfg /setactive $o.Old; powercfg /delete $o.New }
                'socd' { Stop-ScheduledTask -TaskName 'SeekSocd' -EA SilentlyContinue; Unregister-ScheduledTask -TaskName 'SeekSocd' -Confirm:$false -EA SilentlyContinue; Remove-Item -LiteralPath "$dir\SeekSocd.ps1", "$dir\SeekSocd.cs", "$dir\socd.log" -Force -EA SilentlyContinue }
                'timerres' { Stop-ScheduledTask -TaskName 'SeekTimerResolution' -EA SilentlyContinue; Unregister-ScheduledTask -TaskName 'SeekTimerResolution' -Confirm:$false -EA SilentlyContinue; Remove-Item -LiteralPath "$dir\TimerRes.ps1" -Force -EA SilentlyContinue }
                'ramclean' { Stop-ScheduledTask -TaskName 'SeekRamClean' -EA SilentlyContinue; Unregister-ScheduledTask -TaskName 'SeekRamClean' -Confirm:$false -EA SilentlyContinue; Remove-Item -LiteralPath "$dir\SeekRamClean.ps1", "$dir\SeekRamClean.cs", "$dir\ramclean.log" -Force -EA SilentlyContinue }
                'dns'   { if ("$($o.Static)") { Set-DnsClientServerAddress -InterfaceAlias $p[1] -ServerAddresses @("$($o.Static)" -split '[ ,]+' | Where-Object { $_ }) -EA Stop } else { Set-DnsClientServerAddress -InterfaceAlias $p[1] -ResetServerAddresses -EA Stop } }
                'x3d' { Stop-ScheduledTask -TaskName 'SeekX3d' -EA SilentlyContinue; Unregister-ScheduledTask -TaskName 'SeekX3d' -Confirm:$false -EA SilentlyContinue; Remove-Item -LiteralPath "$dir\SeekX3d.ps1", "$dir\SeekX3d.cs", "$dir\x3d.log" -Force -EA SilentlyContinue }
                'bcd'   { bcdedit /deletevalue disabledynamictick | Out-Null }
                'bcd2'  { if ($o) { bcdedit /set $p[1] $o | Out-Null } else { bcdedit /deletevalue $p[1] | Out-Null } }
                'cmd'   { $x = "$o" -split ' '; & netsh int @x | Out-Null }
                'tcpcustom' { Set-NetTCPSetting -SettingName InternetCustom -AutomaticUseCustom Disabled }
                'ifmetric' {
                    if ($o.Auto -eq 'Enabled') { Set-NetIPInterface -InterfaceAlias $p[1] -AddressFamily IPv4 -AutomaticMetric Enabled }
                    else { Set-NetIPInterface -InterfaceAlias $p[1] -AddressFamily IPv4 -InterfaceMetric ([int]$o.Metric) }
                }
            }
        } catch { Write-Host "Could not undo: $id" -F Yellow }
    }
    try { powercfg /setactive SCHEME_CURRENT 2>&1 | Out-Null } catch {}
    netsh int tcp reset | Out-Null
    netsh int udp reset | Out-Null
    netsh int ip set global icmpredirects=enabled sourceroutingbehavior=dontforward | Out-Null
    if ($adapters) { $adapters | Restart-NetAdapter -EA SilentlyContinue }
    Move-Item $bkFile "$bkFile.old" -Force
    Write-Host "Undo complete (both the first file and ULTRA). Please restart your PC." -F Green
    Ask-Restart
    return
}

Write-Host "`n   PC Tuning By Seek  |  FiveM Low Latency ULTRA+`n" -F Cyan
try { Enable-ComputerRestore -Drive "$env:SystemDrive\" -EA Stop; Checkpoint-Computer -Description 'SeekTweak ULTRA' -RestorePointType MODIFY_SETTINGS -WarningAction SilentlyContinue -EA Stop } catch {}

# ---------- 1) LAN card / Wi-Fi: extra values (no overlap with the first file, no QoS/VLAN tag) ----------
Sec 'NIC/Wi-Fi (per driver)'
$nic2 = @{
 '*TCPConnectionOffloadIPv4'=0; '*TCPConnectionOffloadIPv6'=0; '*IPsecOffloadV1IPv4'=0; '*IPsecOffloadV2'=0; '*IPsecOffloadV2IPv4'=0
 '*HeaderDataSplit'=0; '*VMQ'=0; '*SRIOV'=0; '*PtpHardwareTimestamp'=0; '*SoftwareTimestamp'=0; '*JumboPacket'=1514
 'AdaptiveIFS'=0; 'LogLinkStateEvent'=16; 'AutoDisableGigabit'=0; 'ShutdownWakeOnLan'=0; 'WakeOnMagicPacketFromS5'=0
 'GreenEthernet'=0; 'FatChannelIntolerant'=0
 '*UDPChecksumOffloadIPv4'=0; '*UDPChecksumOffloadIPv6'=0
 '*TCPChecksumOffloadIPv4'=0; '*TCPChecksumOffloadIPv6'=0; '*LsoV2IPv4'=0; '*LsoV2IPv6'=0
 '*ARPOffload'=0; '*NSOffload'=0; '*InterruptModeration'=0; '*EEE'=0; '*FlowControl'=0; '*UdpRsc'=0
}
foreach ($a in $adapters) {
    foreach ($p in Get-NetAdapterAdvancedProperty -Name $a.Name -AllProperties -EA SilentlyContinue) {
        $kw = $p.RegistryKeyword
        if (-not $kw -or -not $nic2.ContainsKey($kw)) { continue }
        try {
            $id = "nic|$($a.Name)|$kw"
            if (-not $bk.ContainsKey($id)) { $bk[$id] = @($p.RegistryValue) }
            $p | Set-NetAdapterAdvancedProperty -RegistryValue "$($nic2[$kw])" -NoRestart -EA Stop
            $script:ok++
        } catch { $script:skip++ }
    }
}

# ---------- 2) System-level network: TCP / IPv6 / DNS / NetBT / AFD (no QoS) ----------
Sec 'System network (netsh/cmdlet)'
$net = @(
 'tcp set global dca=enabled|tcp set global dca=disabled',
 'ip set global dhcpmediasense=disabled|ip set global dhcpmediasense=enabled',
 'ip set global mldlevel=none|ip set global mldlevel=all',
 'ipv6 set global randomizeidentifiers=disabled|ipv6 set global randomizeidentifiers=enabled',
 'ipv6 set privacy state=disabled|ipv6 set privacy state=enabled',
 'teredo set state disabled|teredo set state default',
 '6to4 set state disabled|6to4 set state default',
 'isatap set state disabled|isatap set state default',
 'tcp set security mpp=disabled profiles=disabled|tcp set security mpp=enabled profiles=enabled',
 'udp set global uro=disabled|udp set global uro=default',
 'udp set global uso=disabled|udp set global uso=default'
)
foreach ($pair in $net) {
    $do, $undoCmd = $pair -split '\|'
    $x = $do -split ' '; & netsh int @x 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) { $bk["cmd|$do"] = $undoCmd; $script:ok++ } else { $script:skip++ }
}
$tcpc = [ordered]@{
 DelayedAckFrequency=1; DelayedAckTimeoutMs=10; MemoryPressureProtection='Disabled'; AutoTuningLevelLocal='Normal'
 CongestionProvider='CUBIC'; EcnCapability='Disabled'; Timestamps='Disabled'; MaxSynRetransmissions=2
 NonSackRttResiliency='Disabled'; ScalingHeuristics='Disabled'; AutomaticUseCustom='Enabled'
}
foreach ($k in $tcpc.Keys) {
    $h = @{ SettingName = 'InternetCustom' }; $h[$k] = $tcpc[$k]
    try { Set-NetTCPSetting @h -EA Stop; $bk['tcpcustom'] = 1; $script:ok++ } catch { $script:skip++ }
}

Sec 'Network: system registry'
Import-Reg @'
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters]
"EnableDca"=dword:00000001
"KeepAliveTime"=dword:000493e0
"MaxHashTableSize"=dword:00010000
"TcpTimedWaitDelay"=dword:0000001e
"MaxUserPort"=dword:0000fffe
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters]
"DisabledComponents"=dword:00000020
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\ServiceProvider]
"LocalPriority"=dword:00000004
"HostsPriority"=dword:00000005
"DnsPriority"=dword:00000006
"NetbtPriority"=dword:00000007
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\AFD\Parameters]
"IgnorePushBitOnReceives"=dword:00000001
"NonBlockingSendSpecialBuffering"=dword:00000001
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters]
"MaxNegativeCacheTtl"=dword:00000000
"NegativeCacheTime"=dword:00000000
"NegativeSOACacheTime"=dword:00000000
"NetFailureCacheTime"=dword:00000000
"CacheHashTableBucketSize"=dword:00000001
"CacheHashTableSize"=dword:00000180
"MaxCacheEntryTtlLimit"=dword:0000fa00
"MaxSOACacheEntryTtlLimit"=dword:0000012d
"DisableDynamicUpdate"=dword:00000001
"DisableReverseAddressRegistrations"=dword:00000001
"UseDomainNameDevolution"=dword:00000000
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\NetBT\Parameters]
"EnableLMHOSTS"=dword:00000000
"NoNameReleaseOnDemand"=dword:00000001
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters]
"DisableBandwidthThrottling"=dword:00000001
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters]
"IRPStackSize"=dword:00000020
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Internet Settings]
"MaxConnectionsPerServer"=dword:00000010
"MaxConnectionsPer1_0Server"=dword:00000010
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient]
"DisableSmartProtocolReordering"=dword:00000001
"EnableNetbios"=dword:00000000
"UseDomainNameDevolution"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows NT\Printers]
"DisableWebPnPDownload"=dword:00000001
"DisableHTTPPrinting"=dword:00000001
'@

Sec 'Per-NIC net (Interface/NetBT/PnP)'
foreach ($a in $adapters) {
    $g = $a.InterfaceGuid
    Set-Many "$svc\Tcpip\Parameters\Interfaces\$g" @{ PerformRouterDiscovery=0; RegistrationEnabled=0; EnableAdapterDomainNameRegistration=0; DisableDynamicUpdate=1
                                                      TcpAckFrequency=1; TCPNoDelay=1; TcpDelAckTicks=0 }
    Set-Reg "$svc\NetBT\Parameters\Interfaces\Tcpip_$g" NetbiosOptions 2
    $cls = Get-ChildItem -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}' -EA SilentlyContinue |
           Where-Object { (Get-ItemProperty -LiteralPath $_.PSPath -EA SilentlyContinue).NetCfgInstanceId -eq $g }
    foreach ($c in $cls) { Set-Reg (To-Ps $c) PnPCapabilities 24 }
}

Sec 'UDP / network routes (extra)'
Import-Reg @'
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\AFD\Parameters]
"DefaultReceiveWindow"=dword:00020000
"FastSendDatagramThreshold"=dword:000005dc
"FastCopyReceiveThreshold"=dword:000005dc
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters]
"EnableMDNS"=dword:00000000
'@
# Always prefer the LAN cable over Wi-Fi/VPN (lower metric = chosen first) - can be undone with -Undo
foreach ($a in $adapters) {
    try {
        $id = "ifmetric|$($a.Name)"
        $i4 = Get-NetIPInterface -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -EA Stop
        if (-not $bk.ContainsKey($id)) { $bk[$id] = @{ Auto = "$($i4.AutomaticMetric)"; Metric = [int]$i4.InterfaceMetric } }
        $mt = if ($a.PhysicalMediaType -match '802\.3') { 5 } else { 50 }
        Set-NetIPInterface -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -AutomaticMetric Disabled -InterfaceMetric $mt -EA Stop
        $script:ok++
    } catch { $script:skip++ }
}

Sec 'Extra net (WPAD/Gateway/Binding)'
Import-Reg @'
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters]
"EnableDeadGWDetect"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Internet Settings\WinHttp]
"DisableWpad"=dword:00000001
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Internet Settings]
"AutoDetect"=dword:00000000
'@
# Disable File & Printer Sharing (ms_server) on all physical adapters - less background SMB/NetBIOS traffic (QoS/ms_pacer untouched)
foreach ($a in $allPhys) {
    if ((Get-NetAdapterBinding -Name $a.Name -ComponentID ms_server -EA SilentlyContinue).Enabled) {
        $bk["bind|$($a.Name)|ms_server"] = 1; Disable-NetAdapterBinding -Name $a.Name -ComponentID ms_server -EA SilentlyContinue; $script:ok++
    }
}
# Adapters that are not connected (e.g. Wi-Fi while the LAN cable is plugged in): pre-apply the network values so they take effect as soon as you switch to them
foreach ($a in ($allPhys | Where-Object Status -ne 'Up')) {
    $g = $a.InterfaceGuid
    Set-Many "$svc\Tcpip\Parameters\Interfaces\$g" @{ TcpAckFrequency=1; TCPNoDelay=1; TcpDelAckTicks=0; PerformRouterDiscovery=0
                                                      RegistrationEnabled=0; EnableAdapterDomainNameRegistration=0; DisableDynamicUpdate=1 }
    Set-Reg "$svc\NetBT\Parameters\Interfaces\Tcpip_$g" NetbiosOptions 2
    $cls = Get-ChildItem -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}' -EA SilentlyContinue |
           Where-Object { (Get-ItemProperty -LiteralPath $_.PSPath -EA SilentlyContinue).NetCfgInstanceId -eq $g }
    foreach ($c in $cls) { Set-Reg (To-Ps $c) PnPCapabilities 24 }
}

# ---------- 3) Input: USB / HID per device + input stack ----------
Sec 'USB/HID per-device (no power save)'
$usbVals = @{ EnhancedPowerManagementEnabled=0; AllowIdleIrpInD3=0; D3ColdSupported=0; DeviceSelectiveSuspended=0
              EnableSelectiveSuspend=0; SelectiveSuspendEnabled=0; SelectiveSuspendOn=0; WaitWakeEnabled=0 }
foreach ($root in 'USB', 'HID') {
    foreach ($dev in Get-ChildItem -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Enum\$root" -EA SilentlyContinue) {
        foreach ($inst in Get-ChildItem -LiteralPath $dev.PSPath -EA SilentlyContinue) {
            $dp = (To-Ps $inst) + '\Device Parameters'
            if (-not (Test-Path -LiteralPath $dp)) { continue }
            Set-Many $dp $usbVals
            if (Test-Path -LiteralPath "$dp\WDF") { Set-Reg "$dp\WDF" IdleInWorkingState 0 }
        }
    }
}

Sec 'Input/UI/GameBar'
Import-Reg @'
[HKEY_CURRENT_USER\Software\Microsoft\Multimedia\Audio]
"UserDuckingPreference"=dword:00000003
[HKEY_CURRENT_USER\Control Panel\Mouse]
"MouseSpeed"="0"
"MouseThreshold1"="0"
"MouseThreshold2"="0"
[HKEY_CURRENT_USER\Control Panel\Keyboard]
"KeyboardDelay"="0"
"KeyboardSpeed"="31"
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\mouclass\Parameters]
"MouseDataQueueSize"=dword:00000010
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\kbdclass\Parameters]
"KeyboardDataQueueSize"=dword:0000000a
[HKEY_CURRENT_USER\Control Panel\Desktop]
"ForegroundLockTimeout"=dword:00000000
"LowLevelHooksTimeout"=dword:000003e8
"AutoEndTasks"="1"
"HungAppTimeout"="1000"
"WaitToKillAppTimeout"="2000"
[HKEY_CURRENT_USER\Control Panel\Desktop\WindowMetrics]
"MinAnimate"="0"
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\USB]
"DisableSelectiveSuspend"=dword:00000001
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\PriorityControl]
"IRQ8Priority"=dword:00000001
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced]
"ListviewAlphaSelect"=dword:00000000
"ListviewShadow"=dword:00000000
"DisablePreviewDesktop"=dword:00000001
"ExtendedUIHoverTime"=dword:00000001
"Start_TrackProgs"=dword:00000000
"Start_TrackDocs"=dword:00000000
"ShowSyncProviderNotifications"=dword:00000000
"TaskbarMn"=dword:00000000
"TaskbarDa"=dword:00000000
"ShowTaskViewButton"=dword:00000000
"Start_IrisRecommendations"=dword:00000000
"Start_AccountNotifications"=dword:00000000
"ShowCortanaButton"=dword:00000000
"ShowCopilotButton"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects]
"VisualFXSetting"=dword:00000002
[HKEY_CURRENT_USER\Software\Microsoft\Windows\DWM]
"EnableAeroPeek"=dword:00000000
"AlwaysHibernateThumbnails"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize]
"StartupDelayInMSec"=dword:00000000
"WaitForIdleState"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\PushNotifications]
"ToastEnabled"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings]
"NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK"=dword:00000000
"NOC_GLOBAL_SETTING_ALLOW_CRITICAL_TOASTS_ABOVE_LOCK"=dword:00000000
"NOC_GLOBAL_SETTING_ALLOW_NOTIFICATION_SOUND"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\GameDVR]
"HistoricalCaptureEnabled"=dword:00000000
"AudioCaptureEnabled"=dword:00000000
"CursorCaptureEnabled"=dword:00000000
"MicrophoneCaptureEnabled"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\GameBar]
"ShowStartupPanel"=dword:00000000
"GamePanelStartupTipIndex"=dword:00000003
"AllowAutoGameMode"=dword:00000001
[HKEY_CURRENT_USER\System\GameConfigStore]
"GameDVR_EFSEFeatureFlags"=dword:00000000
"GameDVR_DSEBehavior"=dword:00000002
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\PolicyManager\default\ApplicationManagement\AllowGameDVR]
"value"=dword:00000000
'@

Sec 'Background apps per app (UWP)'
$baa = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'
foreach ($k in Get-ChildItem -LiteralPath $baa -EA SilentlyContinue) { Set-Many (To-Ps $k) @{ Disabled=1; DisabledByUser=1 } }

# ---------- 4) Kernel / Memory / Power latency / Disk ----------
Sec 'Kernel/Memory/Power/Disk'
Import-Reg @'
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\kernel]
"DistributeTimers"=dword:00000001
"GlobalTimerResolutionRequests"=dword:00000001
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management]
"DisablePagingExecutive"=dword:00000001
"DisablePageCombining"=dword:00000001
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters]
"EnablePrefetcher"=dword:00000000
"EnableSuperfetch"=dword:00000000
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\FileSystem]
"NtfsDisable8dot3NameCreation"=dword:00000001
"NtfsMemoryUsage"=dword:00000002
"NtfsMftZoneReservation"=dword:00000002
"NtfsDisableLastAccessUpdate"=dword:80000001
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Power]
"HiberbootEnabled"=dword:00000000
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Power]
"EnergyEstimationEnabled"=dword:00000000
"EventProcessorEnabled"=dword:00000000
"CoalescingTimerInterval"=dword:00000000
"ExitLatency"=dword:00000001
"ExitLatencyCheckEnabled"=dword:00000001
"Latency"=dword:00000001
"LatencyToleranceDefault"=dword:00000001
"LatencyToleranceFSVP"=dword:00000001
"LatencyTolerancePerfOverride"=dword:00000001
"LatencyToleranceScreenOffIR"=dword:00000001
"LatencyToleranceVSyncEnabled"=dword:00000001
"RtlCapabilityCheckLatency"=dword:00000001
"DefaultD3TransitionLatencyActivelyUsed"=dword:00000001
"DefaultD3TransitionLatencyIdleLongTime"=dword:00000001
"DefaultD3TransitionLatencyIdleMonitorOff"=dword:00000001
"DefaultD3TransitionLatencyIdleNoContext"=dword:00000001
"DefaultD3TransitionLatencyIdleShortTime"=dword:00000001
"DefaultD3TransitionLatencyIdleVeryLongTime"=dword:00000001
"DefaultLatencyToleranceIdle0"=dword:00000001
"DefaultLatencyToleranceIdle0MonitorOff"=dword:00000001
"DefaultLatencyToleranceIdle1"=dword:00000001
"DefaultLatencyToleranceIdle1MonitorOff"=dword:00000001
"DefaultLatencyToleranceMemory"=dword:00000001
"DefaultLatencyToleranceNoContext"=dword:00000001
"DefaultLatencyToleranceNoContextMonitorOff"=dword:00000001
"DefaultLatencyToleranceOther"=dword:00000001
"DefaultLatencyToleranceTimerPeriod"=dword:00000001
"DefaultMemoryRefreshLatencyToleranceActivelyUsed"=dword:00000001
"DefaultMemoryRefreshLatencyToleranceMonitorOff"=dword:00000001
"DefaultMemoryRefreshLatencyToleranceNoContext"=dword:00000001
"MaxIAverageGraphicsLatencyInOneBucket"=dword:00000001
"MiracastPerfTrackGraphicsLatency"=dword:00000001
"MonitorLatencyTolerance"=dword:00000001
"MonitorRefreshLatencyTolerance"=dword:00000001
"TransitionLatency"=dword:00000001
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\PriorityControl]
"Win32PrioritySeparation"=dword:00000026
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling]
"PowerThrottlingOff"=dword:00000001
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\GraphicsDrivers]
"HwSchMode"=dword:00000002
'@
foreach ($root in 'SCSI', 'PCI') {
    foreach ($dev in Get-ChildItem -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Enum\$root" -EA SilentlyContinue) {
        foreach ($inst in Get-ChildItem -LiteralPath $dev.PSPath -EA SilentlyContinue) {
            $sp = (To-Ps $inst) + '\Device Parameters\StorPort'
            if (Test-Path -LiteralPath $sp) { Set-Reg $sp EnableIdlePowerManagement 0 }
        }
    }
}
Set-Bcd tscsyncpolicy enhanced
Set-Bcd disabledynamictick yes
Set-Bcd useplatformclock false

# ---------- 5) MMCSS / Game scheduler ----------
Sec 'MMCSS / Game scheduler'
Import-Reg @'
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile]
"AlwaysOn"=dword:00000001
"NoLazyMode"=dword:00000001
"NetworkThrottlingIndex"=dword:ffffffff
"SystemResponsiveness"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games]
"Affinity"=dword:00000000
"Latency Sensitive"="True"
"GPU Priority"=dword:00000008
"Priority"=dword:00000006
"Scheduling Category"="High"
"SFIO Priority"="High"
"Background Only"="False"
"Clock Rate"=dword:00002710
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Audio]
"Latency Sensitive"="True"
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Pro Audio]
"Latency Sensitive"="True"
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Playback]
"Latency Sensitive"="True"
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Capture]
"Latency Sensitive"="True"
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Window Manager]
"Latency Sensitive"="True"
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\DisplayPostProcessing]
"Latency Sensitive"="True"
'@

# ---------- 6) GPU (depending on the brand found in the PC) + MSI/Priority per PCI device ----------
Sec 'GPU (NVIDIA/AMD if detected)'
$gcls = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
$nv = @{ PerfLevelSrc=8738; PowerMizerEnable=1; PowerMizerLevel=1; PowerMizerLevelAC=1; DisableDynamicPstate=1
         D3PCLatency=1; F1TransitionLatency=1; LOWLATENCY=1; Node3DLowLatency=1; PciLatencyTimerControl=32
         RMDeepL1EntryLatencyUsec=1; RMLpwrEiIdleThresholdUs=1; RMLpwrGrIdleThresholdUs=1
         RMLpwrGrRgIdleThresholdUs=1; RMLpwrMsIdleThresholdUs=1 }
$amd = @{ EnableUlps=0; PP_SclkDeepSleepDisable=1; PP_GPUPowerDownEnabled=0; DisableDMACopy=1; DisableBlockWrite=0
          StutterMode=0; EnableAspmL0s=0; EnableAspmL1=0; KMD_DeLagEnabled=1; KMD_FRTEnabled=0
          DisableDrmdmaPowerGating=1; DisableSAMUPowerGating=1; DisableUVDPowerGatingDynamic=1
          DisableVCEPowerGating=1; EnableVceSwClockGating=0; EnableUvdClockGating=0 }
foreach ($k in Get-ChildItem -LiteralPath $gcls -EA SilentlyContinue | Where-Object PSChildName -match '^\d{4}$') {
    $desc = (Get-ItemProperty -LiteralPath $k.PSPath -EA SilentlyContinue).DriverDesc
    $kp = To-Ps $k
    if ($desc -match 'NVIDIA') { Set-Many $kp $nv }
    elseif ($desc -match 'AMD|Radeon|ATI') { Set-Many $kp $amd; Set-Reg $kp EnableUlps_NA '0' String }
}

Sec 'MSI + Priority per PCI device'
foreach ($d in @(Get-PnpDevice -PresentOnly -EA SilentlyContinue | Where-Object { $_.InstanceId -like 'PCI\*' -and $_.Class -in 'Display', 'Net', 'USB', 'SCSIAdapter', 'HDC', 'Media' })) {
    $b = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($d.InstanceId)\Device Parameters\Interrupt Management"
    if (Test-Path -LiteralPath "$b\MessageSignaledInterruptProperties") {
        Set-Reg "$b\MessageSignaledInterruptProperties" MSISupported 1
        Set-Reg "$b\Affinity Policy" DevicePriority 3
    }
}

# ---------- 7) Per-process priority (IFEO PerfOptions) ----------
# CpuPriorityClass: 1=Idle 3=High 5=BelowNormal 6=AboveNormal | IoPriority: 0=VeryLow 1=Low 2=Normal 3=High | PagePriority 1-5
Sec 'Process priority (IFEO)'
$tiers = @(
 @{ C=1; I=0; P=1; L = ('CompatTelRunner.exe|DeviceCensus.exe|wermgr.exe|WerFault.exe|WerFaultSecure.exe|TiWorker.exe|TrustedInstaller.exe|MoUsoCoreWorker.exe|UsoClient.exe|SIHClient.exe|MpCmdRun.exe|' +
   'GoogleUpdate.exe|GoogleCrashHandler.exe|GoogleCrashHandler64.exe|MicrosoftEdgeUpdate.exe|AdobeARM.exe|AdobeUpdateService.exe|jusched.exe|jucheck.exe|SearchIndexer.exe|SearchProtocolHost.exe|' +
   'SearchFilterHost.exe|OneDriveStandaloneUpdater.exe|OfficeC2RClient.exe|dmclient.exe|wuauclt.exe|DismHost.exe|SppExtComObj.exe|wsqmcons.exe|AggregatorHost.exe|InstallAgent.exe|HxTsr.exe|' +
   'MicrosoftEdgeUpdateCore.exe|OneDriveSetup.exe|FileCoAuth.exe|sdxhelper.exe|MusNotification.exe|MusNotificationUx.exe|wlrmdr.exe') -split '\|' },
 @{ C=5; I=1; P=3; L = ('chrome.exe|msedge.exe|firefox.exe|brave.exe|opera.exe|vivaldi.exe|OneDrive.exe|Dropbox.exe|GoogleDriveFS.exe|MEGAsync.exe|iCloudServices.exe|iCloudDrive.exe|iTunesHelper.exe|' +
   'Teams.exe|ms-teams.exe|Slack.exe|Zoom.exe|Skype.exe|LINE.exe|Telegram.exe|WhatsApp.exe|Viber.exe|Signal.exe|' +
   'EpicGamesLauncher.exe|EpicWebHelper.exe|steamwebhelper.exe|Origin.exe|OriginWebHelperService.exe|EADesktop.exe|EABackgroundService.exe|UbisoftConnect.exe|upc.exe|UplayWebCore.exe|GalaxyClient.exe|Battle.net.exe|' +
   'RiotClientServices.exe|RiotClientUx.exe|RiotClientUxRender.exe|LeagueClient.exe|LeagueClientUx.exe|LeagueClientUxRender.exe|' +
   'Creative Cloud.exe|AdobeIPCBroker.exe|CCXProcess.exe|CCLibrary.exe|CoreSync.exe|Adobe Desktop Service.exe|AcrobatNotificationClient.exe|AdobeCollabSync.exe|acrotray.exe|' +
   'SearchApp.exe|SearchHost.exe|YourPhone.exe|PhoneExperienceHost.exe|Widgets.exe|WidgetService.exe|GameBar.exe|GameBarFTServer.exe|GameBarPresenceWriter.exe|XboxPcApp.exe|XboxPcAppFT.exe|Cortana.exe|' +
   'wallpaper32.exe|wallpaper64.exe|RadeonSoftware.exe|qbittorrent.exe|uTorrent.exe|BitTorrent.exe|' +
   'AnyDesk.exe|TeamViewer.exe|TeamViewer_Service.exe|Notion.exe|Obsidian.exe|Evernote.exe|Lightshot.exe|Postman.exe|GitHubDesktop.exe|' +
   'RockstarService.exe|SocialClubHelper.exe|LauncherPatcher.exe|nvsphelper64.exe|NVIDIA Share.exe|AMDRSServ.exe|AMDRSSrcExt.exe|cncmd.exe|iCUE.exe|lghub_updater.exe|lghub_agent.exe|Lively.exe|' +
   'RazerCentralService.exe|Razer Central.exe|RzSynapse.exe|SteelSeriesGG.exe|SSE3.exe|obs64.exe|obs32.exe|Streamlabs OBS.exe|MSIAfterburner.exe|RTSS.exe|voicemeeter8x64.exe|voicemeeterpro.exe|parsecd.exe|' +
   'MicrosoftStartFeedProvider.exe|WebExperienceHostApp.exe|Copilot.exe|HxOutlook.exe|OneDrive.Sync.Service.exe|GalaxyCommunication.exe|UnrealCEFSubProcess.exe|OriginClientService.exe|EACefSubProcess.exe|UplayService.exe|UbisoftGameLauncher.exe|RiotClientCrashHandler.exe') -split '\|' },
 @{ C=6; I=2; P=5; L = 'Discord.exe|DiscordPTB.exe|DiscordCanary.exe|TeamSpeak.exe|ts3client_win64.exe|ts3client_win32.exe|Mumble.exe' -split '\|' },
 @{ C=3; I=3; P=5; L = 'GTA5.exe|GTA5_Enhanced.exe|PlayGTAV.exe|GTAVLauncher.exe|csrss.exe' -split '\|' }
)
foreach ($t in $tiers) {
    foreach ($e in $t.L) { Set-Many "$ifeo\$e\PerfOptions" @{ CpuPriorityClass=$t.C; IoPriority=$t.I; PagePriority=$t.P } }
}
$fm = Get-ChildItem "$env:LOCALAPPDATA\FiveM" -Recurse -Filter *.exe -EA SilentlyContinue |
      Where-Object { $_.Name -eq 'FiveM.exe' -or $_.Name -like '*GTAProcess.exe' -or $_.Name -like '*ChromeBrowser.exe' -or $_.Name -like 'CitizenFX_SubProcess*.exe' }
foreach ($e in $fm) {
    if ($e.Name -like '*ChromeBrowser.exe' -or $e.Name -like 'CitizenFX_SubProcess*.exe') {
        Set-Many "$ifeo\$($e.Name)\PerfOptions" @{ CpuPriorityClass=6; IoPriority=2; PagePriority=5 }
    } else { Set-Reg "$ifeo\$($e.Name)\PerfOptions" PagePriority 5 }
}

# ---------- 7b) CitizenFX.ini (FiveM game config: input + renderer latency settings) ----------
Sec 'CitizenFX.ini (FiveM)'
$cfxIni = Get-ChildItem "$env:LOCALAPPDATA\FiveM" -Recurse -Filter 'citizenfx.ini' -EA SilentlyContinue | Select-Object -First 1
if ($cfxIni) {
    # IVPath / SavedBuildNumber / DefaultBuild are left alone: they're machine-specific (GTA V install path)
    # and version-specific (FiveM's own cached build tracking) - forcing them here could point at the wrong
    # game folder or pin a stale build after FiveM updates itself.
    Set-Ini $cfxIni.FullName 'Game'     'UpdateChannel'                'beta'
    Set-Ini $cfxIni.FullName 'Game'     'PoolSizesIncrease'            '{"TxdStore":26000}'
    Set-Ini $cfxIni.FullName 'Game'     'PureLevel'                    '2'
    Set-Ini $cfxIni.FullName 'Input'    'UseRawInput'                  '1'
    Set-Ini $cfxIni.FullName 'Input'    'DisableMouseSmoothing'        '1'
    Set-Ini $cfxIni.FullName 'Input'    'DisableControllerDeadzone'    '1'
    Set-Ini $cfxIni.FullName 'Input'    'LockMouseToWindow'            '1'
    Set-Ini $cfxIni.FullName 'Input'    'RawInputBufferSize'           '512'
    Set-Ini $cfxIni.FullName 'Input'    'RawInputBufferFlush'          '1'
    Set-Ini $cfxIni.FullName 'Input'    'EnableLowLatencyInput'        '1'
    Set-Ini $cfxIni.FullName 'Input'    'DisableKeyboardDebounce'      '1'
    Set-Ini $cfxIni.FullName 'Renderer' 'DisableVSync'                 '1'
    Set-Ini $cfxIni.FullName 'Renderer' 'ForceRenderAheadLimit'        '0'
    Set-Ini $cfxIni.FullName 'Renderer' 'SwapChainUseWaitableSwapChain' '1'
    Set-Ini $cfxIni.FullName 'Renderer' 'EnableFramePacing'            '0'
    Set-Ini $cfxIni.FullName 'Renderer' 'EnableTripleBuffering'        '0'
    Set-Ini $cfxIni.FullName 'Renderer' 'DisableLatencyLimiter'        '1'
    Set-Ini $cfxIni.FullName 'Renderer' 'WaitForVBlank'                '0'
    Set-Ini $cfxIni.FullName 'Renderer' 'ReduceInputLatency'           '1'
    Set-Ini $cfxIni.FullName 'Renderer' 'ImmediatePresent'             '1'
    Set-Ini $cfxIni.FullName 'Renderer' 'DisableOcclusionQueries'      '1'
    Write-Host "  citizenfx.ini: $($cfxIni.FullName)" -F DarkGray
} else { $script:skip++; Write-Host '  citizenfx.ini not found under %LOCALAPPDATA%\FiveM (run FiveM once first)' -F Yellow }

# ---------- 8) Services: reduce background work (skips ones the PC does not have) ----------
Sec 'Background services'
$svcOff = ('DiagTrack|dmwappushservice|DcpSvc|RetailDemo|MapsBroker|WpcMonSvc|PhoneSvc|SEMgrSvc|WalletService|lfsvc|TrkWks|WMPNetworkSvc|AJRouter|diagsvc|WdiServiceHost|WdiSystemHost|PcaSvc|WerSvc|' +
           'SharedRealitySvc|spectrum|perceptionsimulation|MixedRealityOpenXRSvc|NcdAutoSetup|SmsRouter|RemoteRegistry|Ndu|lmhosts|SysMain') -split '\|'
$svcManual = 'edgeupdate|edgeupdatem|gupdate|gupdatem|AdobeARMservice|AdobeFlashPlayerUpdateSvc|AGMService|AGSService|MozillaMaintenance|GoogleChromeElevationService|BITS' -split '\|'
Set-Svc $svcOff 4
Set-Svc $svcManual 3

# ---------- 9) Policies / Privacy / less background noise ----------
Sec 'Policies (HKLM)'
Import-Reg @'
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\DataCollection]
"DoNotShowFeedbackNotifications"=dword:00000001
"DisableOneSettingsDownloads"=dword:00000001
"AllowCommercialDataPipeline"=dword:00000000
"LimitEnhancedDiagnosticDataWindowsAnalytics"=dword:00000001
"AllowDeviceNameInTelemetry"=dword:00000000
"DisableTelemetryOptInChangeNotification"=dword:00000001
"DisableTelemetryOptInSettingsUx"=dword:00000001
"LimitDiagnosticLogCollection"=dword:00000001
"LimitDumpCollection"=dword:00000001
"AllowUpdateComplianceProcessing"=dword:00000000
"AllowDesktopAnalyticsProcessing"=dword:00000000
"MicrosoftEdgeDataOptIn"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection]
"AllowTelemetry"=dword:00000000
"MaxTelemetryAllowed"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\SQMClient\Windows]
"CEIPEnable"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\SQMClient\Windows]
"CEIPEnable"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\AppCompat]
"AITEnable"=dword:00000000
"DisableInventory"=dword:00000001
"DisablePCA"=dword:00000001
"DisableUAR"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\System]
"AllowCrossDeviceClipboard"=dword:00000000
"DisableLockScreenAppNotifications"=dword:00000001
"EnableCdp"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WindowsStore]
"AutoDownload"=dword:00000002
"DisableOSUpgrade"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Maps]
"AutoDownloadAndUpdateMapData"=dword:00000000
"AllowUntriggeredNetworkTrafficOnSettingsPage"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors]
"DisableLocation"=dword:00000001
"DisableLocationScripting"=dword:00000001
"DisableWindowsLocationProvider"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\TabletPC]
"PreventHandwritingDataSharing"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\HandwritingErrorReports]
"PreventHandwritingErrorReports"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\InputPersonalization]
"RestrictImplicitInkCollection"=dword:00000001
"RestrictImplicitTextCollection"=dword:00000001
"AllowInputPersonalization"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Windows Search]
"AllowCloudSearch"=dword:00000000
"AllowSearchToUseLocation"=dword:00000000
"ConnectedSearchPrivacy"=dword:00000003
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\CloudContent]
"DisableWindowsSpotlightFeatures"=dword:00000001
"DisableThirdPartySuggestions"=dword:00000001
"DisableTailoredExperiencesWithDiagnosticData"=dword:00000001
"DisableCloudOptimizedContent"=dword:00000001
"DisableSpotlightCollectionOnDesktop"=dword:00000001
"DisableWindowsSpotlightOnActionCenter"=dword:00000001
"DisableWindowsSpotlightOnSettings"=dword:00000001
"DisableWindowsSpotlightWindowsWelcomeExperience"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Windows Chat]
"ChatIcon"=dword:00000003
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Metadata]
"PreventDeviceMetadataFromNetwork"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\MRT]
"DontReportInfectionInformation"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate]
"ExcludeWUDriversInQualityUpdate"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\DriverSearching]
"DontSearchWindowsUpdate"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching]
"SearchOrderConfig"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\PreviewBuilds]
"AllowBuildPreview"=dword:00000000
"EnableConfigFlighting"=dword:00000000
"EnableExperimentation"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Explorer]
"HideRecommendedSection"=dword:00000001
"HideRecentlyAddedApps"=dword:00000001
"HideRecommendedPersonalizedSites"=dword:00000001
"DisableSearchBoxSuggestions"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot]
"TurnOffWindowsCopilot"=dword:00000001
[HKEY_CURRENT_USER\Software\Policies\Microsoft\Windows\WindowsCopilot]
"TurnOffWindowsCopilot"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WindowsAI]
"DisableAIDataAnalysis"=dword:00000001
"AllowRecallEnablement"=dword:00000000
"DisableClickToDo"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Edge]
"EdgeShoppingAssistantEnabled"=dword:00000000
"PersonalizationReportingEnabled"=dword:00000000
"MetricsReportingEnabled"=dword:00000000
"DiagnosticData"=dword:00000000
"HubsSidebarEnabled"=dword:00000000
"ShowRecommendationsEnabled"=dword:00000000
"SpotlightExperiencesAndRecommendationsEnabled"=dword:00000000
"NewTabPageContentEnabled"=dword:00000000
"UserFeedbackAllowed"=dword:00000000
"SendSiteInfoToImproveServices"=dword:00000000
"WebWidgetAllowed"=dword:00000000
"EdgeFollowEnabled"=dword:00000000
"ShowMicrosoftRewards"=dword:00000000
"EdgeCollectionsEnabled"=dword:00000000
"ResolveNavigationErrorsUseWebService"=dword:00000000
"AlternateErrorPagesEnabled"=dword:00000000
"PromotionalTabsEnabled"=dword:00000000
"MicrosoftEdgeInsiderPromotionEnabled"=dword:00000000
'@

Sec 'Privacy/ads/app suggestions (HKCU)'
Import-Reg @'
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Search]
"SearchboxTaskbarMode"=dword:00000000
"BingSearchEnabled"=dword:00000000
"CortanaConsent"=dword:00000000
"AllowSearchToUseLocation"=dword:00000000
"DeviceHistoryEnabled"=dword:00000000
"HistoryViewEnabled"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\SearchSettings]
"IsDynamicSearchBoxEnabled"=dword:00000000
"IsDeviceSearchHistoryEnabled"=dword:00000000
"IsAADCloudSearchEnabled"=dword:00000000
"IsMSACloudSearchEnabled"=dword:00000000
[HKEY_CURRENT_USER\Software\Policies\Microsoft\Windows\Explorer]
"DisableSearchBoxSuggestions"=dword:00000001
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Privacy]
"TailoredExperiencesWithDiagnosticDataEnabled"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo]
"Enabled"=dword:00000000
[HKEY_CURRENT_USER\Control Panel\International\User Profile]
"HttpAcceptLanguageOptOut"=dword:00000001
[HKEY_CURRENT_USER\Software\Microsoft\Input\TIPC]
"Enabled"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\InputPersonalization]
"RestrictImplicitInkCollection"=dword:00000001
"RestrictImplicitTextCollection"=dword:00000001
[HKEY_CURRENT_USER\Software\Microsoft\InputPersonalization\TrainedDataStore]
"HarvestContacts"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Personalization\Settings]
"AcceptedPrivacyPolicy"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement]
"ScoobeSystemSettingEnabled"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager]
"ContentDeliveryAllowed"=dword:00000000
"FeatureManagementEnabled"=dword:00000000
"OemPreInstalledAppsEnabled"=dword:00000000
"PreInstalledAppsEnabled"=dword:00000000
"PreInstalledAppsEverEnabled"=dword:00000000
"RotatingLockScreenEnabled"=dword:00000000
"RotatingLockScreenOverlayEnabled"=dword:00000000
"SilentInstalledAppsEnabled"=dword:00000000
"SlideshowEnabled"=dword:00000000
"SoftLandingEnabled"=dword:00000000
"SystemPaneSuggestionsEnabled"=dword:00000000
"SubscribedContentEnabled"=dword:00000000
"SubscribedContent-202914Enabled"=dword:00000000
"SubscribedContent-280810Enabled"=dword:00000000
"SubscribedContent-280811Enabled"=dword:00000000
"SubscribedContent-280813Enabled"=dword:00000000
"SubscribedContent-280814Enabled"=dword:00000000
"SubscribedContent-280815Enabled"=dword:00000000
"SubscribedContent-280817Enabled"=dword:00000000
"SubscribedContent-310091Enabled"=dword:00000000
"SubscribedContent-310092Enabled"=dword:00000000
"SubscribedContent-310093Enabled"=dword:00000000
"SubscribedContent-314558Enabled"=dword:00000000
"SubscribedContent-314559Enabled"=dword:00000000
"SubscribedContent-314562Enabled"=dword:00000000
"SubscribedContent-314563Enabled"=dword:00000000
"SubscribedContent-338380Enabled"=dword:00000000
"SubscribedContent-338381Enabled"=dword:00000000
"SubscribedContent-338387Enabled"=dword:00000000
"SubscribedContent-338388Enabled"=dword:00000000
"SubscribedContent-338389Enabled"=dword:00000000
"SubscribedContent-338393Enabled"=dword:00000000
"SubscribedContent-346480Enabled"=dword:00000000
"SubscribedContent-346481Enabled"=dword:00000000
"SubscribedContent-353694Enabled"=dword:00000000
"SubscribedContent-353695Enabled"=dword:00000000
"SubscribedContent-353696Enabled"=dword:00000000
"SubscribedContent-353697Enabled"=dword:00000000
"SubscribedContent-353698Enabled"=dword:00000000
"SubscribedContent-353699Enabled"=dword:00000000
"SubscribedContent-88000044Enabled"=dword:00000000
"SubscribedContent-88000045Enabled"=dword:00000000
"SubscribedContent-88000105Enabled"=dword:00000000
"SubscribedContent-88000106Enabled"=dword:00000000
"SubscribedContent-88000161Enabled"=dword:00000000
"SubscribedContent-88000162Enabled"=dword:00000000
"SubscribedContent-88000163Enabled"=dword:00000000
"SubscribedContent-88000164Enabled"=dword:00000000
"SubscribedContent-88000165Enabled"=dword:00000000
"SubscribedContent-88000166Enabled"=dword:00000000
'@

# ---------- 9.5) Extra GPEDIT settings (written directly to Policies, some work on Home / no QoS) ----------
Sec 'GPEDIT extras'
Import-Reg @'
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization]
"DOPercentageMaxBackgroundBandwidth"=dword:0000000a
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate]
"SetActiveHours"=dword:00000001
"ActiveHoursStart"=dword:0000000a
"ActiveHoursEnd"=dword:00000004
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows Defender\Scan]
"LowCpuPriority"=dword:00000001
"AvgCPULoadFactor"=dword:0000000a
"ScanOnlyIfIdle"=dword:00000001
"DisableCatchupFullScan"=dword:00000001
"DisableCatchupQuickScan"=dword:00000001
"RandomizeScheduleTaskTimes"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\TCPIP\v6Transition]
"Teredo_State"="Disabled"
"6to4_State"="Disabled"
"ISATAP_State"="Disabled"
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\LLTD]
"EnableLLTDIO"=dword:00000000
"AllowLLTDIOOnDomain"=dword:00000000
"AllowLLTDIOOnPublicNet"=dword:00000000
"ProhibitLLTDIOOnPrivateNet"=dword:00000001
"EnableRspndr"=dword:00000000
"AllowRspndrOnDomain"=dword:00000000
"AllowRspndrOnPublicNet"=dword:00000000
"ProhibitRspndrOnPrivateNet"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WCN\Registrars]
"EnableRegistrars"=dword:00000000
"DisableUPnPRegistrar"=dword:00000001
"DisableInBand802DOT11Registrar"=dword:00000001
"DisableFlashConfigRegistrar"=dword:00000001
"DisableWPDRegistrar"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WCN\UI]
"DisableWcnUi"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Peernet]
"Disabled"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\PeerDist\Service]
"Enable"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Network Connections]
"NC_AllowNetBridge_NLA"=dword:00000000
"NC_ShowSharedAccessUI"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\NetCache]
"Enabled"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient]
"DisableDynamicUpdate"=dword:00000001
"RegisterReverseLookup"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\System]
"DisableBkGndGroupPolicy"=dword:00000001
"EnableFontProviders"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\StorageHealth]
"AllowDiskHealthModelUpdates"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\StorageSense]
"AllowStorageSenseGlobal"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WDI\{9c5a40da-b965-4fc3-8781-88dd50a6299d}]
"ScenarioExecutionEnabled"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\ScriptedDiagnosticsProvider\Policy]
"EnableQueryRemoteServer"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting]
"DontSendAdditionalData"=dword:00000001
"LoggingDisabled"=dword:00000001
"DontShowUI"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\Windows Error Reporting]
"Disabled"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\EventViewer]
"MicrosoftEventVwrDisableLinks"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Assistance\Client\1.0]
"NoImplicitFeedback"=dword:00000001
"NoOnlineAssist"=dword:00000001
"NoExplicitFeedback"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Registration Wizard Control]
"NoRegistration"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\SearchCompanion]
"DisableContentFileUpdates"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Messenger\Client]
"CEIP"=dword:00000002
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Internet Connection Wizard]
"ExitOnMSICW"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer]
"NoInternetOpenWith"=dword:00000001
"NoUseStoreOpenWith"=dword:00000001
"NoWebServices"=dword:00000001
"NoPublishingWizard"=dword:00000001
"NoOnlinePrintsWizard"=dword:00000001
"NoDriveTypeAutoRun"=dword:000000ff
"NoAutorun"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\DWM]
"DisallowAnimations"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\WindowsInkWorkspace]
"AllowWindowsInkWorkspace"=dword:00000000
"AllowSuggestedAppsInWindowsInkWorkspace"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\WindowsMediaPlayer]
"PreventCDDVDMetadataRetrieval"=dword:00000001
"PreventMusicFileMetadataRetrieval"=dword:00000001
"PreventRadioPresetsRetrieval"=dword:00000001
"DisableAutoUpdate"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Windows Search]
"EnableDynamicContentInWSB"=dword:00000000
"AllowIndexingEncryptedStoresOrItems"=dword:00000000
"PreventRemoteQueries"=dword:00000001
"DisableRemovableDriveIndexing"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\DataCollection]
"DisableEnterpriseAuthProxy"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy]
"LetAppsGetDiagnosticInfo"=dword:00000002
"LetAppsActivateWithVoice"=dword:00000002
"LetAppsActivateWithVoiceAboveLock"=dword:00000002
"LetAppsSyncWithDevices"=dword:00000002
"LetAppsAccessTrustedDevices"=dword:00000002
[HKEY_CURRENT_USER\Software\Policies\Microsoft\Windows\CurrentVersion\PushNotifications]
"NoToastApplicationNotification"=dword:00000001
"NoTileApplicationNotification"=dword:00000001
"NoToastApplicationNotificationOnLockScreen"=dword:00000001
[HKEY_CURRENT_USER\Software\Policies\Microsoft\Windows\CloudContent]
"DisableWindowsSpotlightFeatures"=dword:00000001
"DisableThirdPartySuggestions"=dword:00000001
"DisableTailoredExperiencesWithDiagnosticData"=dword:00000001
"ConfigureWindowsSpotlight"=dword:00000002
"IncludeEnterpriseSpotlight"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer]
"NoInstrumentation"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\DeviceGuard]
"EnableVirtualizationBasedSecurity"=dword:00000000
"HypervisorEnforcedCodeIntegrity"=dword:00000000
"HVCIMATRequired"=dword:00000000
"LsaCfgFlags"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\GameDVR]
"AllowGameDVR"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\System]
"EnableSmartScreen"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\OneDrive]
"DisableFileSyncNGSC"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy]
"LetAppsRunInBackground"=dword:00000002
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\SystemCertificates\AuthRoot]
"DisableRootAutoUpdate"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU]
"NoAutoRebootWithLoggedOnUsers"=dword:00000001
'@

# ---------- 10) Remove previously created Power Plan + Timer Resolution 0.5ms ----------
Sec 'Power plan (remove Seek FiveM plan if present)'
if ($bk.ContainsKey('power')) {
    try {
        $pw = $bk['power']; $pwNew = "$($pw.New)"; $pwOld = "$($pw.Old)"
        if ($pwNew -and "$(powercfg /getactivescheme)" -match $pwNew) {
            powercfg /setactive $pwOld 2>$null
            if ($LASTEXITCODE -ne 0) { powercfg /setactive SCHEME_BALANCED }
        }
        if ($pwNew) { powercfg /delete $pwNew 2>$null }
        $bk.Remove('power'); $script:ok++
    } catch { $script:skip++ }
}

Sec 'Timer Resolution 0.5ms'
$trFile = "$dir\TimerRes.ps1"
$trCode = @'
# Timer Resolution 0.5ms - runs hidden via Scheduled Task "SeekTimerResolution"
Add-Type -Namespace Seek -Name Timer -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtSetTimerResolution(uint want, bool enable, out uint cur);'
[uint32]$cur = 0
while ($true) {
    [void][Seek.Timer]::NtSetTimerResolution(5000, $true, [ref]$cur)
    Start-Sleep -Seconds 300
}
'@
try {
    Set-Content -LiteralPath $trFile -Value $trCode -Encoding ASCII -EA Stop
    $tn = 'SeekTimerResolution'
    Stop-ScheduledTask -TaskName $tn -EA SilentlyContinue
    $tAct = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$trFile`""
    $tTrg = New-ScheduledTaskTrigger -AtStartup
    $tPrn = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $tSet = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
    Register-ScheduledTask -TaskName $tn -Action $tAct -Trigger $tTrg -Principal $tPrn -Settings $tSet -Force -EA Stop | Out-Null
    Start-ScheduledTask -TaskName $tn -EA Stop
    $bk['timerres'] = 1; $script:ok++
} catch { $script:skip++; Write-Host "Failed to set Timer Resolution: $($_.Exception.Message)" -F Yellow }
# Check the value the system is using now (unit 100ns: 5000 = 0.5ms)
try {
    Start-Sleep -Seconds 2
    Add-Type -Namespace Seek -Name TimerQ -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtQueryTimerResolution(out uint lo, out uint hi, out uint cur);' -EA Stop
    [uint32]$tLo = 0; [uint32]$tHi = 0; [uint32]$tCur = 0
    [void][Seek.TimerQ]::NtQueryTimerResolution([ref]$tLo, [ref]$tHi, [ref]$tCur)
    Write-Host ("  Timer now {0:N3} ms (finest this PC supports {1:N3} ms) - will be set to 0.5ms automatically after restart" -f ($tCur / 10000), ($tHi / 10000)) -F DarkGray
} catch {}

# ---------- 10.5) ULTRA+ extras: NIC power/RSC, network, input, fullscreen/GPU path, policies, power values, tasks (NO QoS) ----------
Sec 'ULTRA+ NIC (RSC / RSS / power save)'
$nic3 = @{
 '*RscIPv4'=0; '*RscIPv6'=0; '*IPChecksumOffloadIPv4'=0; '*LsoV1IPv4'=0; '*RSS'=1; '*NumRssQueues'=2
 '*WakeOnMagicPacket'=0; '*WakeOnPattern'=0; '*PMARPOffload'=0; '*PMNSOffload'=0; 'EnablePME'=0
 'PowerSavingMode'=0; 'ULPMode'=0; 'EnableGreenEthernet'=0; 'AdvancedEEE'=0; 'EEELinkAdvertisement'=0
 'ReduceSpeedOnPowerDown'=0; 'EnableConnectedPowerGating'=0; 'EnableDynamicPowerGating'=0; 'EnableSavePowerNow'=0
 'NicAutoPowerSaver'=0; 'S5WakeOnLan'=0; 'WakeOnLink'=0; '*SelectiveSuspend'=0; 'ITR'=0
 'MIMOPowerSaveMode'=3; 'uAPSDSupport'=0; 'ThroughputBoosterEnabled'=1
}
foreach ($a in $adapters) {
    foreach ($p in Get-NetAdapterAdvancedProperty -Name $a.Name -AllProperties -EA SilentlyContinue) {
        $kw = $p.RegistryKeyword
        if (-not $kw -or -not $nic3.ContainsKey($kw)) { continue }
        try {
            $id = "nic|$($a.Name)|$kw"
            if (-not $bk.ContainsKey($id)) { $bk[$id] = @($p.RegistryValue) }
            $p | Set-NetAdapterAdvancedProperty -RegistryValue "$($nic3[$kw])" -NoRestart -EA Stop
            $script:ok++
        } catch { $script:skip++ }
    }
}

Sec 'ULTRA+ network (RSC / heuristics / DNS / DO)'
try {
    $og = Get-NetOffloadGlobalSetting -EA Stop
    foreach ($n in 'ReceiveSegmentCoalescing', 'PacketCoalescingFilter') {
        $id = "off|$n"
        if (-not $bk.ContainsKey($id)) { $bk[$id] = "$($og.$n)" }
        $h = @{ $n = 'Disabled' }; Set-NetOffloadGlobalSetting @h -EA Stop; $script:ok++
    }
} catch { $script:skip++ }
$net2 = @(
 'tcp set global rsc=disabled|tcp set global rsc=default',
 'tcp set global rss=enabled|tcp set global rss=default',
 'tcp set global initialrto=2000|tcp set global initialrto=3000',
 'tcp set global timestamps=disabled|tcp set global timestamps=default',
 'tcp set heuristics disabled|tcp set heuristics default',
 'ip set global icmpredirects=disabled|ip set global icmpredirects=enabled'
)
foreach ($pair in $net2) {
    $do, $undoCmd = $pair -split '\|'
    $x = $do -split ' '; & netsh int @x 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) { $bk["cmd|$do"] = $undoCmd; $script:ok++ } else { $script:skip++ }
}
Import-Reg @'
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\AFD\Parameters]
"DefaultSendWindow"=dword:00020000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient]
"EnableMulticast"=dword:00000000
"DisableSmartNameResolution"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization]
"DODownloadMode"=dword:00000000
'@

Sec 'ULTRA+ input / fullscreen / background'
Import-Reg @'
[HKEY_CURRENT_USER\Control Panel\Mouse]
"MouseSensitivity"="10"
"SnapToDefaultButton"="0"
"MouseTrails"="0"
[HKEY_CURRENT_USER\Control Panel\Accessibility\StickyKeys]
"Flags"="506"
[HKEY_CURRENT_USER\Control Panel\Accessibility\Keyboard Response]
"Flags"="122"
[HKEY_CURRENT_USER\Control Panel\Accessibility\ToggleKeys]
"Flags"="58"
[HKEY_CURRENT_USER\Control Panel\Accessibility\MouseKeys]
"Flags"="58"
[HKEY_CURRENT_USER\Control Panel\Desktop]
"MenuShowDelay"="0"
[HKEY_CURRENT_USER\System\GameConfigStore]
"GameDVR_Enabled"=dword:00000000
"GameDVR_FSEBehaviorMode"=dword:00000002
"GameDVR_HonorUserFSEBehaviorMode"=dword:00000001
"GameDVR_DXGIHonorFSEWindowsCompatible"=dword:00000001
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\GameDVR]
"AppCaptureEnabled"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\GameBar]
"UseNexusForGameBarEnabled"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\DirectX\UserGpuPreferences]
"DirectXUserGlobalSettings"="SwapEffectUpgradeEnable=1;"
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications]
"GlobalUserDisabled"=dword:00000001
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Search]
"BackgroundAppGlobalToggle"=dword:00000000
'@

Sec 'ULTRA+ FiveM process / GPU path'
# dwm.exe = the compositor that presents every frame: High CPU + High IO priority
Set-Many "$ifeo\dwm.exe\PerfOptions" @{ CpuPriorityClass=3; IoPriority=3; PagePriority=5 }
$lay = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
$gpr = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
foreach ($e in $fm) {
    if ($e.Name -like '*GTAProcess.exe') {
        Set-Many "$ifeo\$($e.Name)\PerfOptions" @{ CpuPriorityClass=3; IoPriority=3 }    # game process: High (not Realtime)
        Set-Reg $gpr $e.FullName 'GpuPreference=2;' 'String'                              # high-performance GPU (matters on laptops / iGPU+dGPU)
    }
    if ($e.Name -like '*GTAProcess.exe' -or $e.Name -eq 'FiveM.exe') {
        Set-Reg $lay $e.FullName '~ DISABLEDXMAXIMIZEDWINDOWEDMODE' 'String'             # = "Disable fullscreen optimizations" on the exe
    }
}
if (Test-Path -LiteralPath "$svc\nvlddmkm") {
    Set-Reg "$svc\nvlddmkm" RmGpsPsEnablePerCpuCoreDpc 1
    Set-Reg "$svc\nvlddmkm\Global\NVTweak" DisplayPowerSaving 0
}

Sec 'ULTRA+ policies (gpedit)'
Import-Reg @'
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\System]
"EnableActivityFeed"=dword:00000000
"PublishUserActivities"=dword:00000000
"UploadUserActivities"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Windows Search]
"AllowCortana"=dword:00000000
"ConnectedSearchUseWeb"=dword:00000000
"DisableWebSearch"=dword:00000001
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds]
"EnableFeeds"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Dsh]
"AllowNewsAndInterests"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Speech]
"AllowSpeechModelUpdate"=dword:00000000
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\Maintenance]
"MaintenanceDisabled"=dword:00000001
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\DeviceGuard]
"EnableVirtualizationBasedSecurity"=dword:00000000
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity]
"Enabled"=dword:00000000
'@
if ($CpuMitigationsOff) {
    $mm = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
    Set-Reg $mm FeatureSettingsOverride 3
    Set-Reg $mm FeatureSettingsOverrideMask 3
}

Sec 'ULTRA+ power values (active plan, no new plan)'
$aplan = ''
try { $m = [regex]::Match("$(powercfg /getactivescheme)", '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}'); if ($m.Success) { $aplan = $m.Value } } catch {}
$hasBat = $false; try { $hasBat = [bool](Get-CimInstance Win32_Battery -EA Stop) } catch {}    # laptop: leave the on-battery (DC) values alone
function Set-Pcfg($Sub, $Set, $Val) {
    if (-not $aplan) { $script:skip++; return }
    try {
        $id = "pcfg|$aplan|$Sub|$Set"
        if (-not $bk.ContainsKey($id)) {
            $q = @(powercfg /query $aplan $Sub $Set 2>$null | Where-Object { $_ -match '0x[0-9a-fA-F]{8}\s*$' })
            if ($q.Count -lt 2) { $script:skip++; return }
            $ac = [Convert]::ToUInt32([regex]::Match($q[$q.Count - 2], '0x([0-9a-fA-F]{8})\s*$').Groups[1].Value, 16)
            $dc = [Convert]::ToUInt32([regex]::Match($q[$q.Count - 1], '0x([0-9a-fA-F]{8})\s*$').Groups[1].Value, 16)
            $bk[$id] = @{ AC = [int64]$ac; DC = [int64]$dc }
        }
        powercfg /setacvalueindex $aplan $Sub $Set $Val 2>&1 | Out-Null; $okAc = ($LASTEXITCODE -eq 0)
        if (-not $hasBat) { powercfg /setdcvalueindex $aplan $Sub $Set $Val 2>&1 | Out-Null }
        if ($okAc) { $script:ok++ } else { $script:skip++ }
    } catch { $script:skip++ }
}
$cpuSub = '54533251-82be-4824-96c1-47b60b740d00'
Set-Pcfg $cpuSub '893dee8e-2bef-41e0-89c6-b55d0929964c' 100     # min processor state 100%
Set-Pcfg $cpuSub 'bc5038f7-23e0-4960-96da-33abaf5935ec' 100     # max processor state 100%
# dual-chiplet X3D: AMD's V-Cache driver uses core parking to keep games on the cache chiplet, so parking is left alone there (the SeekX3d task pins FiveM explicitly)
if (-not $x3dDual) { Set-Pcfg $cpuSub '0cc5b647-c1df-4637-891a-dec35c318583' 100 }     # core parking: min cores 100% (no parking)
if (-not $x3dDual) { Set-Pcfg $cpuSub 'ea062031-0e34-4ff1-9b6d-eb1059334028' 100 }     # core parking: max cores 100%
Set-Pcfg $cpuSub 'be337238-0d82-4146-a960-4f3749d470c7' 2       # boost mode: aggressive
Set-Pcfg $cpuSub '45bcc044-d885-43e2-8605-ee0ec6e96b59' 100     # boost policy 100%
Set-Pcfg $cpuSub '36687f9e-e3a5-4dbf-b1dc-15eb381c6863' 0       # energy/performance preference: performance
Set-Pcfg $cpuSub '465e1f50-b610-473a-ab58-00d1077dc418' 2       # perf increase policy: rocket
if ($CpuIdleOff) { Set-Pcfg $cpuSub '5d76a2ca-e8c0-402f-a133-2158492d58ad' 1 }    # processor idle disable (harsh switch)
Set-Pcfg '501a4d13-42af-4429-9fd1-a8218c268e20' 'ee12f906-d277-404b-b6da-e5fa1a576df5' 0      # PCIe link state power management: off
Set-Pcfg '2a737441-1930-4402-8d77-b2bebba308a3' '48e6b7a6-50f5-4782-a5d4-53bb8f07e226' 0      # USB selective suspend: disabled
Set-Pcfg '2a737441-1930-4402-8d77-b2bebba308a3' 'd4e98f31-5ffe-4ce1-be31-1b38b384c009' 0      # USB 3 link power management: off
Set-Pcfg '0012ee47-9041-4b5d-9b77-535fba8b1442' '6738e2c4-e8a5-4a42-b16a-e040e769756e' 0      # disk: never turn off
Set-Pcfg '19cbb8fa-5279-450e-9fac-8a3d5fedd0c1' '12bbebe6-58d6-4636-95bb-3217ef867c1a' 0      # Wi-Fi power saving: maximum performance
if ($aplan) { try { powercfg /setactive $aplan 2>&1 | Out-Null } catch {} }

Sec 'ULTRA+ scheduled tasks (telemetry / maintenance)'
$tasks = @(
 '\Microsoft\Windows\Application Experience\|Microsoft Compatibility Appraiser',
 '\Microsoft\Windows\Application Experience\|ProgramDataUpdater',
 '\Microsoft\Windows\Application Experience\|StartupAppTask',
 '\Microsoft\Windows\Customer Experience Improvement Program\|Consolidator',
 '\Microsoft\Windows\Customer Experience Improvement Program\|UsbCeip',
 '\Microsoft\Windows\Customer Experience Improvement Program\|KernelCeipTask',
 '\Microsoft\Windows\Windows Error Reporting\|QueueReporting',
 '\Microsoft\Windows\DiskDiagnostic\|Microsoft-Windows-DiskDiagnosticDataCollector',
 '\Microsoft\Windows\Feedback\Siuf\|DmClient',
 '\Microsoft\Windows\Feedback\Siuf\|DmClientOnScenarioDownload',
 '\Microsoft\Windows\Maps\|MapsUpdateTask',
 '\Microsoft\Windows\Maps\|MapsToastTask'
)
foreach ($tk in $tasks) {
    $tp, $tn = $tk -split '\|'
    try {
        $st = Get-ScheduledTask -TaskPath $tp -TaskName $tn -EA Stop
        if ($st.State -ne 'Disabled') {
            $bk["task|$tp|$tn"] = 1
            Disable-ScheduledTask -TaskPath $tp -TaskName $tn -EA Stop | Out-Null
            $script:ok++
        }
    } catch { $script:skip++ }
}

# ---------- 10.6) UDP-only pass (FiveM game traffic is UDP): NIC UDP offloads, RSS off core 0, fewer NDIS filters, less UDP discovery noise (NO QoS) ----------
Sec 'UDP: NIC offloads / power (extra)'
$nic4 = @{ '*UsoIPv4'=0; '*UsoIPv6'=0; 'GigaLite'=0; 'AutoPowerSaveModeEnabled'=0 }
foreach ($a in $adapters) {
    foreach ($p in Get-NetAdapterAdvancedProperty -Name $a.Name -AllProperties -EA SilentlyContinue) {
        $kw = $p.RegistryKeyword
        if (-not $kw -or -not $nic4.ContainsKey($kw)) { continue }
        try {
            $id = "nic|$($a.Name)|$kw"
            if (-not $bk.ContainsKey($id)) { $bk[$id] = @($p.RegistryValue) }
            $p | Set-NetAdapterAdvancedProperty -RegistryValue "$($nic4[$kw])" -NoRestart -EA Stop
            $script:ok++
        } catch { $script:skip++ }
    }
}

Sec 'UDP: NIC interrupts off core 0 (6+ logical CPUs)'
if ([Environment]::ProcessorCount -ge 6) {
    foreach ($a in $adapters) {
        try {
            $r = Get-NetAdapterRss -Name $a.Name -EA Stop
            if (-not $r.Enabled) { continue }
            $id = "rss|$($a.Name)"
            if (-not $bk.ContainsKey($id)) { $bk[$id] = @{ Base = [int]$r.BaseProcessorNumber; Max = [int]$r.MaxProcessors } }
            Set-NetAdapterRss -Name $a.Name -BaseProcessorNumber 2 -MaxProcessors 2 -EA Stop
            $script:ok++
        } catch { $script:skip++ }
    }
}

Sec 'UDP: fewer NDIS filters on the NIC (QoS untouched)'
foreach ($a in $allPhys) {
    foreach ($c in 'ms_lltdio', 'ms_rspndr', 'ms_lldp', 'ms_implat') {
        $bn = Get-NetAdapterBinding -Name $a.Name -ComponentID $c -EA SilentlyContinue
        if ($bn -and $bn.Enabled) {
            try { Disable-NetAdapterBinding -Name $a.Name -ComponentID $c -EA Stop; $bk["bind|$($a.Name)|$c"] = 1; $script:ok++ } catch { $script:skip++ }
        }
    }
}

Sec 'UDP: background discovery chatter (SSDP / UPnP / WS-Discovery)'
Set-Svc (('SSDPSRV|upnphost|FDResPub|fdPHost') -split '\|') 4

# ---------- 10.7) EXTRA PASS: more net speed + lower latency + display smoothness ----------
# NO QoS here: nothing below touches Psched / DSCP / TOS / 802.1p / reserved bandwidth / ms_pacer. Every value is saved to backup.json, so -Undo restores it.
Sec 'MAX NET: TCP globals (netsh)'
$net3 = @(
 'tcp set global autotuninglevel=normal|tcp set global autotuninglevel=normal',
 'tcp set global fastopen=enabled|tcp set global fastopen=default',
 'tcp set global fastopenfallback=enabled|tcp set global fastopenfallback=default',
 'tcp set global pacingprofile=off|tcp set global pacingprofile=off',
 'tcp set global ecncapability=disabled|tcp set global ecncapability=default',
 'tcp set global nonsackrttresiliency=disabled|tcp set global nonsackrttresiliency=default'
)
foreach ($pair in $net3) {
    $do, $undoCmd = $pair -split '\|'
    $x = $do -split ' '; & netsh int @x 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) { $bk["cmd|$do"] = $undoCmd; $script:ok++ } else { $script:skip++ }
}
# Bigger first burst (10 -> 16 segments), no slow-start restart after idle, force window scaling (faster downloads / quicker recovery after a pause)
$tcpc2 = [ordered]@{ InitialCongestionWindowMss=16; CwndRestart='False'; ForceWS='Enabled' }
foreach ($k in $tcpc2.Keys) {
    $h = @{ SettingName = 'InternetCustom' }; $h[$k] = $tcpc2[$k]
    try { Set-NetTCPSetting @h -EA Stop; $bk['tcpcustom'] = 1; $script:ok++ } catch { $script:skip++ }
}

Sec 'MAX NET: TCP/IP + AFD registry'
Import-Reg @'
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters]
"Tcp1323Opts"=dword:00000001
"SackOpts"=dword:00000001
"TcpMaxDupAcks"=dword:00000002
"DefaultTTL"=dword:00000040
"EnablePMTUDiscovery"=dword:00000001
"EnablePMTUBHDetect"=dword:00000000
"EnableConnectionRateLimiting"=dword:00000000
[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\AFD\Parameters]
"DoNotHoldNicBuffers"=dword:00000001
"DynamicSendBufferDisable"=dword:00000000
'@

Sec 'MAX NET: NIC buffers / interrupt delay'
# RX/TX buffers are only RAISED (never lowered); the driver rejects a value above its own maximum and that value is simply skipped
$nic5 = @{ '*ReceiveBuffers'=512; '*TransmitBuffers'=256; 'TxIntDelay'=0; 'RxIntDelay'=0; 'TxAbsIntDelay'=0; 'RxAbsIntDelay'=0
           '*PMWiFiRekeyOffload'=0; '*PacketCoalescing'=0; 'PacketCoalescing'=0 }
foreach ($a in $adapters) {
    foreach ($p in Get-NetAdapterAdvancedProperty -Name $a.Name -AllProperties -EA SilentlyContinue) {
        $kw = $p.RegistryKeyword
        if (-not $kw -or -not $nic5.ContainsKey($kw)) { continue }
        if ($kw -like '*Buffers') {
            $curV = 0; [void][int]::TryParse("$($p.RegistryValue | Select-Object -First 1)", [ref]$curV)
            if ($curV -ge $nic5[$kw]) { continue }
        }
        try {
            $id = "nic|$($a.Name)|$kw"
            if (-not $bk.ContainsKey($id)) { $bk[$id] = @($p.RegistryValue) }
            $p | Set-NetAdapterAdvancedProperty -RegistryValue "$($nic5[$kw])" -NoRestart -EA Stop
            $script:ok++
        } catch { $script:skip++ }
    }
}

Sec 'MAX NET: fast DNS (optional, see $FastDns)'
if (@($FastDns).Count) {
    foreach ($a in $adapters) {
        try {
            $id = "dns|$($a.Name)"
            if (-not $bk.ContainsKey($id)) {
                $ns = ''
                try { $ns = "$((Get-ItemProperty -LiteralPath "$svc\Tcpip\Parameters\Interfaces\$($a.InterfaceGuid)" -EA Stop).NameServer)" } catch {}
                $bk[$id] = @{ Static = $ns }    # empty = it was automatic (DHCP) before
            }
            Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses @($FastDns) -EA Stop
            $script:ok++
        } catch { $script:skip++ }
    }
}

Sec 'MAX LATENCY: display / DWM / camera smoothness'
Import-Reg @'
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\Dwm]
"OverlayTestMode"=dword:00000005
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize]
"EnableTransparency"=dword:00000000
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced]
"TaskbarAnimations"=dword:00000000
[HKEY_CURRENT_USER\Control Panel\Mouse]
"MouseHoverTime"="10"
'@
# OverlayTestMode=5 turns off Multi-Plane Overlay (MPO): fixes frame-pacing hitches / flicker on many NVIDIA + AMD drivers
# NVMe: no deep idle power state (removes the wake-up stall on the first read after idle)
if (Test-Path -LiteralPath "$svc\stornvme") { Set-Reg "$svc\stornvme\Parameters\Device" IdlePowerMode 0 }

Sec 'MAX LATENCY: boot / timer switches'
if ($HypervisorOff) { Set-Bcd hypervisorlaunchtype off }

Sec 'LOW INPUT LAG: MMCSS scheduling for input / display path'
Import-Reg @'
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Window Manager]
"Scheduling Category"="High"
"SFIO Priority"="High"
"Priority"=dword:00000006
"GPU Priority"=dword:00000008
"Background Only"="False"
[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\DisplayPostProcessing]
"Scheduling Category"="High"
"SFIO Priority"="High"
"Priority"=dword:00000008
"GPU Priority"=dword:00000008
"Background Only"="False"
'@

# ---------- 11) SOCD: opposite keys pressed together (e.g. A+D, W+S) ----------
Sec 'SOCD (opposite keys pressed together)'
$socdCs = @'
using System;
using System.Diagnostics;
using System.Media;
using System.Runtime.InteropServices;
using System.Threading;

namespace Seek
{
    // Pure state machine (no Win32). Key id = scancode | (extended ? 0x100 : 0).
    // Handle() returns true when the ORIGINAL key event must be swallowed; events to inject are in OutId/OutDown.
    public sealed class SocdEngine
    {
        const int N = 512;
        readonly int[] partner = new int[N];
        readonly bool[] phys = new bool[N];   // key physically held
        readonly bool[] logi = new bool[N];   // key as the game sees it
        readonly bool neutral;

        public readonly int[] OutId = new int[N];
        public readonly bool[] OutDown = new bool[N];
        public int OutCount;

        public SocdEngine(int[] a, int[] b, bool neutralMode)
        {
            neutral = neutralMode;
            for (int i = 0; i < N; i++) partner[i] = -1;
            int n = Math.Min(a.Length, b.Length);
            for (int i = 0; i < n; i++)
            {
                int x = a[i], y = b[i];
                if (x < 0 || y < 0 || x >= N || y >= N || x == y) continue;
                if (partner[x] >= 0 || partner[y] >= 0) continue;
                partner[x] = y;
                partner[y] = x;
            }
        }

        public bool InPair(int id) { return id >= 0 && id < N && partner[id] >= 0; }

        void Emit(int id, bool down)
        {
            if (OutCount < N) { OutId[OutCount] = id; OutDown[OutCount] = down; OutCount++; }
        }

        public bool Handle(int id, bool down)
        {
            OutCount = 0;
            int o = partner[id];
            if (down)
            {
                if (phys[id]) return !logi[id];          // auto-repeat: let it through only if the game sees the key as held
                phys[id] = true;
                if (!phys[o]) { logi[id] = true; return false; }   // no conflict: untouched native event
                if (logi[o]) { Emit(o, false); logi[o] = false; }  // conflict: release the other key first
                if (!neutral) { Emit(id, true); logi[id] = true; } // last input wins
                return true;                                        // neutral: both stay up
            }
            if (!phys[id]) return false;                 // release of a key held before we started
            phys[id] = false;
            bool was = logi[id];
            logi[id] = false;
            bool resume = phys[o] && !logi[o];           // other key still held but currently suppressed
            if (!resume) return !was;                    // normal release passes; stray release of a suppressed key is swallowed
            if (was) Emit(id, false);
            Emit(o, true);
            logi[o] = true;
            return true;
        }

        // Used while SOCD is inactive (toggled off / other window): just follow the keyboard.
        public void Passive(int id, bool down)
        {
            if (!InPair(id)) return;
            phys[id] = down;
            logi[id] = down;
        }

        // Make the game's view equal to the physical keyboard (emit = also produce the events to inject).
        public void SyncToPhysical(bool emit)
        {
            OutCount = 0;
            for (int i = 0; i < N; i++)
            {
                if (partner[i] >= 0 && phys[i] != logi[i])
                {
                    if (emit) Emit(i, phys[i]);
                    logi[i] = phys[i];
                }
            }
        }

        public void ReleaseAll()
        {
            OutCount = 0;
            for (int i = 0; i < N; i++)
            {
                if (partner[i] >= 0 && logi[i]) { Emit(i, false); logi[i] = false; }
            }
        }
    }

    public static class Socd
    {
        [StructLayout(LayoutKind.Sequential)]
        struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public UIntPtr dwExtraInfo; }
        [StructLayout(LayoutKind.Sequential)]
        struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public UIntPtr dwExtraInfo; }
        [StructLayout(LayoutKind.Explicit)]
        struct InputUnion { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; }
        [StructLayout(LayoutKind.Sequential)]
        struct INPUT { public uint type; public InputUnion U; }
        [StructLayout(LayoutKind.Sequential)]
        struct MSG { public IntPtr hwnd; public uint message; public UIntPtr wParam; public IntPtr lParam; public uint time; public int ptX; public int ptY; }

        delegate IntPtr LowLevelProc(int nCode, IntPtr wParam, IntPtr lParam);

        [DllImport("user32.dll", SetLastError = true)] static extern IntPtr SetWindowsHookEx(int idHook, LowLevelProc lpfn, IntPtr hMod, uint dwThreadId);
        [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);
        [DllImport("user32.dll")] static extern int GetMessage(out MSG lpMsg, IntPtr hWnd, uint wMsgFilterMin, uint wMsgFilterMax);
        [DllImport("user32.dll")] static extern bool TranslateMessage(ref MSG lpMsg);
        [DllImport("user32.dll")] static extern IntPtr DispatchMessage(ref MSG lpMsg);
        [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);
        [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
        [DllImport("user32.dll")] static extern uint MapVirtualKeyEx(uint uCode, uint uMapType, IntPtr dwhkl);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr LoadKeyboardLayout(string pwszKLID, uint Flags);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetModuleHandle(string lpModuleName);

        const uint KEYEVENTF_EXTENDEDKEY = 0x1, KEYEVENTF_KEYUP = 0x2, KEYEVENTF_SCANCODE = 0x8;

        static SocdEngine engine;
        static LowLevelProc proc;
        static IntPtr hook = IntPtr.Zero;
        static Mutex single;
        static string[] patterns;
        static bool allApps = true;
        static bool enabled = true;
        static bool wasActive = true;
        static bool toggleHeld = false;
        static int toggleId = -1;
        static IntPtr lastHwnd = IntPtr.Zero;
        static bool lastMatch = false;

        // Physical-key id from a Windows virtual-key code, always using the US layout (so WASD = physical WASD on any layout).
        public static int ScanId(int vk)
        {
            IntPtr us = LoadKeyboardLayout("00000409", 0);
            uint r = MapVirtualKeyEx((uint)vk, 4, us);   // MAPVK_VK_TO_VSC_EX
            if (r == 0) return -1;
            int sc = (int)(r & 0xFF);
            int hi = (int)((r >> 8) & 0xFF);
            return sc | ((hi == 0xE0 || hi == 0xE1) ? 0x100 : 0);
        }

        static bool Like(string name, string pat)
        {
            if (pat == "*") return true;
            bool s = pat.StartsWith("*"), e = pat.EndsWith("*");
            string core = pat.Trim('*');
            if (s && e) return name.IndexOf(core, StringComparison.OrdinalIgnoreCase) >= 0;
            if (e) return name.StartsWith(core, StringComparison.OrdinalIgnoreCase);
            if (s) return name.EndsWith(core, StringComparison.OrdinalIgnoreCase);
            return string.Equals(name, core, StringComparison.OrdinalIgnoreCase);
        }

        static bool ForegroundMatches()
        {
            if (allApps) return true;
            IntPtr h = GetForegroundWindow();
            if (h == lastHwnd) return lastMatch;
            lastHwnd = h;
            lastMatch = false;
            try
            {
                uint pid;
                GetWindowThreadProcessId(h, out pid);
                string name = Process.GetProcessById((int)pid).ProcessName;
                for (int i = 0; i < patterns.Length; i++)
                {
                    if (Like(name, patterns[i])) { lastMatch = true; break; }
                }
            }
            catch { }
            return lastMatch;
        }

        static void SendAll()
        {
            int n = engine.OutCount;
            if (n == 0) return;
            INPUT[] inp = new INPUT[n];
            for (int i = 0; i < n; i++)
            {
                int id = engine.OutId[i];
                uint f = KEYEVENTF_SCANCODE;
                if (!engine.OutDown[i]) f |= KEYEVENTF_KEYUP;
                if ((id & 0x100) != 0) f |= KEYEVENTF_EXTENDEDKEY;
                inp[i].type = 1;   // INPUT_KEYBOARD
                inp[i].U.ki.wVk = 0;
                inp[i].U.ki.wScan = (ushort)(id & 0xFF);
                inp[i].U.ki.dwFlags = f;
                inp[i].U.ki.time = 0;
                inp[i].U.ki.dwExtraInfo = UIntPtr.Zero;
            }
            SendInput((uint)n, inp, Marshal.SizeOf(typeof(INPUT)));
        }

        static void Toggle()
        {
            enabled = !enabled;
            if (!enabled)
            {
                engine.SyncToPhysical(true);
                SendAll();
                wasActive = false;
            }
            try { if (enabled) SystemSounds.Asterisk.Play(); else SystemSounds.Hand.Play(); } catch { }
        }

        static IntPtr HookCb(int nCode, IntPtr wParam, IntPtr lParam)
        {
            if (nCode >= 0)
            {
                try
                {
                    int flags = Marshal.ReadInt32(lParam, 8);
                    if ((flags & 0x12) == 0)   // ignore injected events (ours and other programs')
                    {
                        int id = (Marshal.ReadInt32(lParam, 4) & 0xFF) | (((flags & 1) != 0) ? 0x100 : 0);
                        int msg = wParam.ToInt32();
                        bool down = (msg == 0x100 || msg == 0x104);
                        if (id == toggleId)
                        {
                            if (down) { if (!toggleHeld) { toggleHeld = true; Toggle(); } }
                            else toggleHeld = false;
                        }
                        if (engine.InPair(id))
                        {
                            bool active = enabled && ForegroundMatches();
                            if (!active)
                            {
                                if (wasActive) engine.SyncToPhysical(false);
                                wasActive = false;
                                engine.Passive(id, down);
                            }
                            else
                            {
                                wasActive = true;
                                bool swallow = engine.Handle(id, down);
                                SendAll();
                                if (swallow) return (IntPtr)1;
                            }
                        }
                    }
                }
                catch { }
            }
            return CallNextHookEx(IntPtr.Zero, nCode, wParam, lParam);
        }

        // a[i] <-> b[i] are opposing keys (ids from ScanId). apps: process names ("*" = all programs, "FiveM*" wildcard ok).
        public static void Run(int[] a, int[] b, bool neutral, string[] apps, int toggle)
        {
            bool created;
            single = new Mutex(true, "Local\\SeekSocd", out created);
            if (!created) return;

            engine = new SocdEngine(a, b, neutral);
            toggleId = toggle;
            allApps = (apps == null || apps.Length == 0 || Array.IndexOf(apps, "*") >= 0);
            if (!allApps)
            {
                patterns = new string[apps.Length];
                for (int i = 0; i < apps.Length; i++)
                {
                    string p = apps[i].Trim();
                    if (p.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) p = p.Substring(0, p.Length - 4);
                    patterns[i] = p;
                }
            }

            try { Process.GetCurrentProcess().PriorityClass = ProcessPriorityClass.High; } catch { }
            try { Thread.CurrentThread.Priority = ThreadPriority.Highest; } catch { }

            proc = new LowLevelProc(HookCb);   // keep a reference so the GC does not collect the delegate
            IntPtr mod = GetModuleHandle(Process.GetCurrentProcess().MainModule.ModuleName);
            hook = SetWindowsHookEx(13, proc, mod, 0);   // WH_KEYBOARD_LL
            if (hook == IntPtr.Zero) throw new Exception("SetWindowsHookEx failed, error " + Marshal.GetLastWin32Error());

            AppDomain.CurrentDomain.ProcessExit += delegate
            {
                try { engine.ReleaseAll(); SendAll(); } catch { }
            };

            MSG m;
            while (GetMessage(out m, IntPtr.Zero, 0, 0) > 0)
            {
                TranslateMessage(ref m);
                DispatchMessage(ref m);
            }
        }
    }
}

'@
$socdTpl = @'
# SOCD cleaner (Seek) - runs hidden via Scheduled Task "SeekSocd" at logon.
# Edit the 4 lines below, then run in PowerShell (Admin):  Stop-ScheduledTask SeekSocd; Start-ScheduledTask SeekSocd
$Pairs  = '__PAIRS__'     # opposing keys, any key names: A+D;W+S;Left+Right;Up+Down;Q+E
$Mode   = '__MODE__'      # Last = last key pressed wins | Neutral = both held -> nothing
$Apps   = '__APPS__'      # * = all programs, or process names e.g. GTA5;FiveM*
$Toggle = '__TOGGLE__'    # key that turns SOCD on/off (empty = none)

$log = Join-Path $PSScriptRoot 'socd.log'
try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'SeekSocd.cs')))
    function KeyId([string]$n) {
        $n = $n.Trim()
        if ($n -match '^[0-9]$') { $n = "D$n" }
        if ($n -match '^\d+$') { $vk = [int]$n } else { $vk = [int][System.Windows.Forms.Keys]$n }
        $id = [Seek.Socd]::ScanId($vk)
        if ($id -lt 0) { throw "unknown key: $n" }
        return $id
    }
    $a = New-Object 'System.Collections.Generic.List[int]'
    $b = New-Object 'System.Collections.Generic.List[int]'
    foreach ($pr in ($Pairs -split ';')) {
        $k = $pr -split '\+'
        if ($k.Count -ne 2) { continue }
        $a.Add((KeyId $k[0])); $b.Add((KeyId $k[1]))
    }
    $apps = @($Apps -split ';' | Where-Object { $_ })
    $tid = -1; if ($Toggle) { $tid = KeyId $Toggle }
    [Seek.Socd]::Run($a.ToArray(), $b.ToArray(), ($Mode -eq 'Neutral'), [string[]]$apps, $tid)
} catch { "$(Get-Date)  $($_ | Out-String)" | Add-Content -LiteralPath $log }

'@
try {
    $socdTn = 'SeekSocd'
    $socdPs = $socdTpl.Replace('__PAIRS__', (@($SocdPairs) -join ';')).Replace('__MODE__', "$SocdMode").Replace('__APPS__', (@($SocdApps) -join ';')).Replace('__TOGGLE__', "$SocdToggle")
    Set-Content -LiteralPath "$dir\SeekSocd.cs" -Value $socdCs -Encoding ASCII -EA Stop
    Set-Content -LiteralPath "$dir\SeekSocd.ps1" -Value $socdPs -Encoding ASCII -EA Stop
    Stop-ScheduledTask -TaskName $socdTn -EA SilentlyContinue; Start-Sleep -Milliseconds 500
    $sUser = "$env:USERDOMAIN\$env:USERNAME"
    $sAct = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$dir\SeekSocd.ps1`""
    $sTrg = New-ScheduledTaskTrigger -AtLogOn -User $sUser
    $sPrn = New-ScheduledTaskPrincipal -UserId $sUser -LogonType Interactive -RunLevel Highest
    $sSet = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
    Register-ScheduledTask -TaskName $socdTn -Action $sAct -Trigger $sTrg -Principal $sPrn -Settings $sSet -Force -EA Stop | Out-Null
    Start-ScheduledTask -TaskName $socdTn -EA Stop
    $bk['socd'] = 1; $script:ok++
    Write-Host ("  SOCD ready: {0} | mode {1} | on/off key {2}" -f (@($SocdPairs) -join '  '), $SocdMode, $(if ($SocdToggle) { $SocdToggle } else { '-' })) -F DarkGray
} catch { $script:skip++; Write-Host "Failed to set up SOCD: $($_.Exception.Message)" -F Yellow }

# ---------- 12) RAM cleaner: every 1 minute, hidden background task (like SOCD) ----------
Sec 'RAM cleaner (background task)'
$ramCs = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;

namespace Seek
{
    // Smooth background RAM cleaner. Hitching only happens when pages a program is USING get emptied,
    // so: busy programs, the window you are using and the game are left alone; idle apps are emptied;
    // low-priority standby pages are dropped only when free RAM is short. Runs at lowest CPU/IO/memory
    // priority and spreads the work out in tiny steps.
    public static class RamClean
    {
        [DllImport("ntdll.dll")] static extern int RtlAdjustPrivilege(int priv, bool enable, bool currentThread, out bool old);
        [DllImport("ntdll.dll")] static extern int NtQuerySystemInformation(int cls, long[] info, int len, out int ret);
        [DllImport("ntdll.dll")] static extern int NtSetSystemInformation(int cls, ref int info, int len);
        [DllImport("psapi.dll")] static extern bool EmptyWorkingSet(IntPtr h);
        [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
        [DllImport("kernel32.dll")] static extern bool SetPriorityClass(IntPtr h, uint cls);
        [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out int pid);

        static readonly string[] Always = new string[] {
            "idle", "system", "registry", "smss", "csrss", "wininit", "services", "lsass", "winlogon",
            "dwm", "explorer", "audiodg", "fontdrvhost", "memory compression", "msmpeng", "ctfmon", "sihost"
        };

        static bool IsProtected(string name, string[] protect)
        {
            for (int i = 0; i < Always.Length; i++)
                if (string.Equals(name, Always[i], StringComparison.OrdinalIgnoreCase)) return true;
            for (int i = 0; i < protect.Length; i++)
            {
                string p = protect[i].Trim();
                if (p.Length == 0) continue;
                if (p.EndsWith("*"))
                {
                    if (name.StartsWith(p.Substring(0, p.Length - 1), StringComparison.OrdinalIgnoreCase)) return true;
                }
                else if (string.Equals(name, p, StringComparison.OrdinalIgnoreCase)) return true;
            }
            return false;
        }

        static int ForegroundPid()
        {
            try
            {
                int pid;
                IntPtr w = GetForegroundWindow();
                if (w == IntPtr.Zero) return -1;
                GetWindowThreadProcessId(w, out pid);
                return pid;
            }
            catch { return -1; }
        }

        // Standby list purge, LOW priority pages only (command 5), and only when RAM is actually short.
        static void MaybePurge(int freeBelowMB, int standbyAboveMB)
        {
            if (!Environment.Is64BitProcess) return;
            long[] b = new long[22];   // SYSTEM_MEMORY_LIST_INFORMATION (22 x 8 bytes)
            int ret;
            if (NtQuerySystemInformation(80, b, b.Length * 8, out ret) != 0) return;
            long freeMB = (b[0] + b[1]) * 4096L / (1024L * 1024L);
            long standPages = 0;
            for (int i = 5; i < 13; i++) standPages += b[i];
            long standMB = standPages * 4096L / (1024L * 1024L);
            if (freeMB < freeBelowMB && standMB > standbyAboveMB)
            {
                int cmd = 5;   // MemoryPurgeLowPriorityStandbyList
                NtSetSystemInformation(80, ref cmd, 4);
            }
        }

        static void Pass(string[] protect, int freeBelowMB, int standbyAboveMB, Dictionary<int, double> prev)
        {
            int fg = ForegroundPid();
            int self = Process.GetCurrentProcess().Id;
            Dictionary<int, double> now = new Dictionary<int, double>();
            Process[] list = Process.GetProcesses();
            int done = 0;
            foreach (Process p in list)
            {
                try
                {
                    int pid = p.Id;
                    if (pid <= 4 || pid == self) continue;
                    if (IsProtected(p.ProcessName, protect)) continue;
                    double cpu;
                    try { cpu = p.TotalProcessorTime.TotalMilliseconds; } catch { continue; }
                    now[pid] = cpu;
                    if (pid == fg) continue;                               // the window you are using right now
                    double before;
                    if (!prev.TryGetValue(pid, out before)) continue;      // first sight: only record it
                    if (cpu - before > 400) continue;                      // was busy this minute: pages are hot, leave it
                    if (p.WorkingSet64 < 48L * 1024L * 1024L) continue;    // too small to matter
                    if (done >= 40) continue;                              // never do a huge batch in one go
                    IntPtr h = OpenProcess(0x0500, false, pid);            // SET_QUOTA | QUERY_INFORMATION
                    if (h != IntPtr.Zero) { EmptyWorkingSet(h); CloseHandle(h); done++; }
                    Thread.Sleep(15);                                      // one process at a time, no CPU spike
                }
                catch { }
                finally { p.Dispose(); }
            }
            prev.Clear();
            foreach (KeyValuePair<int, double> kv in now) prev[kv.Key] = kv.Value;
            MaybePurge(freeBelowMB, standbyAboveMB);
        }

        public static void Run(int everySec, string[] protect, int freeBelowMB, int standbyAboveMB)
        {
            bool old;
            RtlAdjustPrivilege(20, true, false, out old);   // SeDebugPrivilege
            RtlAdjustPrivilege(13, true, false, out old);   // SeProfileSingleProcessPrivilege
            bool bg = false;
            try { bg = SetPriorityClass(GetCurrentProcess(), 0x00100000u); } catch { }   // background mode: low CPU + I/O + memory priority
            if (!bg) { try { Process.GetCurrentProcess().PriorityClass = ProcessPriorityClass.Idle; } catch { } }
            int wait = Math.Max(15, everySec) * 1000;
            Dictionary<int, double> prev = new Dictionary<int, double>();
            while (true)
            {
                try { Pass(protect, freeBelowMB, standbyAboveMB, prev); } catch { }
                try { EmptyWorkingSet(Process.GetCurrentProcess().Handle); GC.Collect(); } catch { }
                Thread.Sleep(wait);
            }
        }
    }
}
'@
$ramTpl = @'
# RAM cleaner (Seek) - runs hidden via Scheduled Task "SeekRamClean" at logon.
# Edit the 4 lines below, then run in PowerShell (Admin):  Stop-ScheduledTask SeekRamClean; Start-ScheduledTask SeekRamClean
$Every   = __EVERY__           # seconds between each clean
$Protect = '__PROTECT__'       # never touched, e.g. GTA5*;FiveM*
$FreeMB  = __FREEMB__          # drop low-priority standby only when free RAM (MB) is below this
$StandMB = __STANDMB__         # ... and standby list (MB) is bigger than this

$log = Join-Path $PSScriptRoot 'ramclean.log'
try {
    Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'SeekRamClean.cs')))
    [Seek.RamClean]::Run($Every, [string[]]@($Protect -split ';' | Where-Object { $_ }), $FreeMB, $StandMB)
} catch { "$(Get-Date)  $($_ | Out-String)" | Add-Content -LiteralPath $log }

'@
try {
    $ramTn = 'SeekRamClean'
    $ramPs = $ramTpl.Replace('__EVERY__', "$RamEvery").Replace('__PROTECT__', (@($RamProtect) -join ';')).Replace('__FREEMB__', "$RamFreeBelow").Replace('__STANDMB__', "$RamStandby")
    Set-Content -LiteralPath "$dir\SeekRamClean.cs" -Value $ramCs -Encoding ASCII -EA Stop
    Set-Content -LiteralPath "$dir\SeekRamClean.ps1" -Value $ramPs -Encoding ASCII -EA Stop
    Stop-ScheduledTask -TaskName $ramTn -EA SilentlyContinue; Start-Sleep -Milliseconds 500
    $rUser = "$env:USERDOMAIN\$env:USERNAME"
    $rAct = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$dir\SeekRamClean.ps1`""
    $rTrg = New-ScheduledTaskTrigger -AtLogOn -User $rUser
    $rPrn = New-ScheduledTaskPrincipal -UserId $rUser -LogonType Interactive -RunLevel Highest
    $rSet = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
    Register-ScheduledTask -TaskName $ramTn -Action $rAct -Trigger $rTrg -Principal $rPrn -Settings $rSet -Force -EA Stop | Out-Null
    Start-ScheduledTask -TaskName $ramTn -EA Stop
    $bk['ramclean'] = 1; $script:ok++
    Write-Host ("  RAM cleaner ready: every {0}s | protected: {1} | low-priority standby purge only when free < {2} MB" -f $RamEvery, $(if (@($RamProtect).Count) { @($RamProtect) -join ' ' } else { 'none' }), $RamFreeBelow) -F DarkGray
} catch { $script:skip++; Write-Host "Failed to set up RAM cleaner: $($_.Exception.Message)" -F Yellow }


# ---------- 13) X3D CCD split: game on the 3D V-Cache cores, Discord / browser / etc. on the other cores ----------
Sec 'X3D CCD split (background task)'
$x3dCs = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;

namespace Seek
{
    // Dual-chiplet Ryzen X3D (7900X3D / 7950X3D / 9900X3D / 9950X3D): only ONE chiplet has the big 3D V-Cache L3.
    // This finds that chiplet by L3 size, pins the game to it, and pins the listed background apps (Discord, browser, ...)
    // to the other chiplet - only while a game is running. When the game closes, those apps get all cores back.
    public static class X3d
    {
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool GetLogicalProcessorInformationEx(int relationship, IntPtr buffer, ref int length);

        static string logPath;
        static void Log(string m)
        {
            try { if (logPath != null) File.AppendAllText(logPath, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + m + "\r\n"); } catch { }
        }

        // Returns { V-Cache cores mask, other cores mask } or null when there is nothing to split (one L3 size only).
        public static long[] Detect()
        {
            if (!Environment.Is64BitProcess) return null;
            int len = 0;
            GetLogicalProcessorInformationEx(2, IntPtr.Zero, ref len);   // 2 = RelationCache
            if (len <= 0) return null;
            IntPtr buf = Marshal.AllocHGlobal(len);
            try
            {
                if (!GetLogicalProcessorInformationEx(2, buf, ref len)) return null;
                return Parse(buf, len);
            }
            catch { return null; }
            finally { Marshal.FreeHGlobal(buf); }
        }

        // SYSTEM_LOGICAL_PROCESSOR_INFORMATION_EX, RelationCache entry: +0 Relationship, +4 Size, +8 Level, +12 CacheSize, +40 GroupMask.Mask, +48 GroupMask.Group
        public static long[] Parse(IntPtr buf, int len)
        {
            List<long> masks = new List<long>();
            List<long> sizes = new List<long>();
            int off = 0;
            while (off + 56 <= len)
            {
                int rel = Marshal.ReadInt32(buf, off);
                int size = Marshal.ReadInt32(buf, off + 4);
                if (size <= 0) break;
                if (rel == 2 && Marshal.ReadByte(buf, off + 8) == 3)
                {
                    long cacheSize = (long)(uint)Marshal.ReadInt32(buf, off + 12);
                    long mask = Marshal.ReadInt64(buf, off + 40);
                    int group = Marshal.ReadInt16(buf, off + 48);
                    if (group == 0 && mask != 0) { masks.Add(mask); sizes.Add(cacheSize); }
                }
                off += size;
            }
            if (masks.Count < 2) return null;
            long max = 0, min = long.MaxValue;
            for (int i = 0; i < sizes.Count; i++)
            {
                if (sizes[i] > max) max = sizes[i];
                if (sizes[i] < min) min = sizes[i];
            }
            if (max == min) return null;
            long cache = 0, other = 0;
            for (int i = 0; i < sizes.Count; i++)
            {
                if (sizes[i] == max) cache |= masks[i]; else other |= masks[i];
            }
            return new long[] { cache, other };
        }

        static Regex[] Compile(string[] pats)
        {
            List<Regex> r = new List<Regex>();
            for (int i = 0; i < pats.Length; i++)
            {
                string p = pats[i].Trim();
                if (p.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) p = p.Substring(0, p.Length - 4);
                if (p.Length == 0) continue;
                r.Add(new Regex("^" + Regex.Escape(p).Replace("\\*", ".*") + "$", RegexOptions.IgnoreCase));
            }
            return r.ToArray();
        }

        static bool Any(Regex[] r, string name)
        {
            for (int i = 0; i < r.Length; i++) if (r[i].IsMatch(name)) return true;
            return false;
        }

        static bool Pin(Process p, long mask, Dictionary<int, bool> failed)
        {
            try
            {
                if ((long)p.ProcessorAffinity == mask) return true;
                p.ProcessorAffinity = (IntPtr)mask;
                return true;
            }
            catch
            {
                int id = 0;
                try { id = p.Id; } catch { }
                if (!failed.ContainsKey(id)) { failed[id] = true; Log("could not set affinity (access denied?) on pid " + id); }
                return false;
            }
        }

        public static void Run(int every, string[] game, string[] other, string log)
        {
            logPath = log;
            long[] t = Detect();
            if (t == null) { Log("no 3D V-Cache split found on this CPU - nothing to do"); return; }
            long cache = t[0], freq = t[1], all = cache | freq;
            Log("V-Cache cores mask 0x" + cache.ToString("X") + " | other cores mask 0x" + freq.ToString("X"));
            Regex[] g = Compile(game);
            Regex[] o = Compile(other);
            Dictionary<int, bool> moved = new Dictionary<int, bool>();
            Dictionary<int, bool> failed = new Dictionary<int, bool>();
            bool wasUp = false;
            int wait = Math.Max(1, every) * 1000;
            while (true)
            {
                try
                {
                    Process[] list = Process.GetProcesses();
                    List<Process> games = new List<Process>();
                    List<Process> others = new List<Process>();
                    foreach (Process p in list)
                    {
                        string n;
                        try { n = p.ProcessName; } catch { continue; }
                        if (Any(g, n)) games.Add(p);
                        else if (Any(o, n)) others.Add(p);
                    }
                    if (games.Count > 0)
                    {
                        foreach (Process p in games) Pin(p, cache, failed);
                        foreach (Process p in others)
                        {
                            if (Pin(p, freq, failed)) { try { moved[p.Id] = true; } catch { } }
                        }
                        if (!wasUp)
                        {
                            wasUp = true;
                            Log("game running (" + games.Count + " process) -> V-Cache cores; " + others.Count + " background process -> other cores");
                        }
                    }
                    else if (wasUp)
                    {
                        wasUp = false;
                        foreach (Process p in list)
                        {
                            try { if (moved.ContainsKey(p.Id)) Pin(p, all, failed); } catch { }
                        }
                        moved.Clear();
                        failed.Clear();
                        Log("game closed -> background apps have all cores again");
                    }
                    foreach (Process p in list) { try { p.Dispose(); } catch { } }
                }
                catch { }
                Thread.Sleep(wait);
            }
        }
    }
}
'@
$x3dTpl = @'
# X3D CCD split (Seek) - runs hidden via Scheduled Task "SeekX3d" at logon. Does nothing on CPUs that are not dual-chiplet X3D.
# Edit the 3 lines below, then run in PowerShell (Admin):  Stop-ScheduledTask SeekX3d; Start-ScheduledTask SeekX3d
$Every = __EVERY__             # seconds between checks
$Game  = '__GAME__'            # run ONLY on the 3D V-Cache cores
$Other = '__OTHER__'           # moved to the other cores while a game from $Game is running

$log = Join-Path $PSScriptRoot 'x3d.log'
try {
    Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'SeekX3d.cs')))
    [Seek.X3d]::Run($Every, [string[]]@($Game -split ';' | Where-Object { $_ }), [string[]]@($Other -split ';' | Where-Object { $_ }), $log)
} catch { "$(Get-Date)  $($_ | Out-String)" | Add-Content -LiteralPath $log }

'@
if ($X3dEnable) {
    if ($cpuName -notmatch 'X3D') {
        Write-Host "  X3D split skipped: this CPU is not an X3D ($cpuName)" -F DarkGray
    } else {
        try {
            Add-Type -TypeDefinition $x3dCs -EA Stop
            $xt = [Seek.X3d]::Detect()
            if (-not $xt) {
                Write-Host '  X3D split skipped: Windows reports one L3 size only (single-chiplet X3D = every core already has the V-Cache, or both chiplets have it) - nothing to split' -F DarkGray
            } else {
                $xv = (0..63 | Where-Object { ($xt[0] -shr $_) -band 1 }) -join ','
                $xf = (0..63 | Where-Object { ($xt[1] -shr $_) -band 1 }) -join ','
                $x3dTn = 'SeekX3d'
                $x3dPs = $x3dTpl.Replace('__EVERY__', "$X3dEvery").Replace('__GAME__', (@($X3dGame) -join ';')).Replace('__OTHER__', (@($X3dOther) -join ';'))
                Set-Content -LiteralPath "$dir\SeekX3d.cs" -Value $x3dCs -Encoding ASCII -EA Stop
                Set-Content -LiteralPath "$dir\SeekX3d.ps1" -Value $x3dPs -Encoding ASCII -EA Stop
                Stop-ScheduledTask -TaskName $x3dTn -EA SilentlyContinue; Start-Sleep -Milliseconds 500
                $xUser = "$env:USERDOMAIN\$env:USERNAME"
                $xAct = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$dir\SeekX3d.ps1`""
                $xTrg = New-ScheduledTaskTrigger -AtLogOn -User $xUser
                $xPrn = New-ScheduledTaskPrincipal -UserId $xUser -LogonType Interactive -RunLevel Highest
                $xSet = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
                Register-ScheduledTask -TaskName $x3dTn -Action $xAct -Trigger $xTrg -Principal $xPrn -Settings $xSet -Force -EA Stop | Out-Null
                Start-ScheduledTask -TaskName $x3dTn -EA Stop
                $bk['x3d'] = 1; $script:ok++
                Write-Host ("  X3D split ready: {0} -> V-Cache cores [{1}] | background apps -> other cores [{2}]" -f (@($X3dGame) -join ' '), $xv, $xf) -F DarkGray
            }
        } catch { $script:skip++; Write-Host "Failed to set up X3D split: $($_.Exception.Message)" -F Yellow }
    }
}


Sec $null
Save-Bk
ipconfig /flushdns | Out-Null
if ($adapters) { $adapters | Restart-NetAdapter -EA SilentlyContinue }
$extra = ''; if ($doKeep) { $extra = " / kept existing: $($script:kept)" }
Write-Host "`nDone: applied $($script:ok) settings / skipped $($script:skip) (not present on this PC / not supported by the driver)$extra" -F Green
Write-Host "Restart the PC once  -  PC Tuning By Seek" -F Cyan
Ask-Restart

# ===== PC Tuning By Seek | FiveM Low Latency ULTRA (no QoS) =====
# Quick run (paste into cmd / Win+R / any PowerShell - no need to open Admin yourself, the script asks for it):
#   powershell -NoP -EP Bypass -C "[Net.ServicePointManager]::SecurityProtocol=3072; irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1 | iex"
# License key   : no longer required (-Key is still accepted but ignored, so old commands keep working)
# Undo           : use this form instead ->  & ([scriptblock]::Create((irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1))) -Undo
# Keep existing  : same, but use -KeepExisting
# Old values are saved to the same backup file, everything can be undone with -Undo
# After a FiveM update (GTAProcess name changes) -> run it again
# Timer Resolution 0.5ms: installed as Scheduled Task SeekTimerResolution (runs hidden at boot) / no Power Plan
# SOCD: installed as Scheduled Task SeekSocd (runs hidden at logon) - set key pairs/mode in the $Socd* lines below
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
# Read blocks in the form  [path]  followed by  Name=type:value   (d=DWord  s=String  b=Binary hex)
function Import-Reg([string]$Text) {
    $path = $null
    foreach ($line in ($Text -split "\r?\n")) {
        $l = $line.Trim()
        if (-not $l -or $l.StartsWith('#')) { continue }
        if ($l.StartsWith('[')) { $path = $l.Substring(1, $l.Length - 2); continue }
        $i = $l.IndexOf('=')
        if ($i -lt 1 -or -not $path) { continue }
        $name = $l.Substring(0, $i); $t = [string]$l[$i + 1]; $raw = $l.Substring($i + 3)
        if ($t -eq 'd') { Set-Reg $path $name ([int]$raw) 'DWord' }
        elseif ($t -eq 's') { Set-Reg $path $name $raw 'String' }
        elseif ($t -eq 'b') { Set-Reg $path $name ([byte[]]($raw -split ',' | ForEach-Object { [Convert]::ToByte($_, 16) })) 'Binary' }
    }
}

$svc = 'HKLM:\SYSTEM\CurrentControlSet\Services'
$ifeo = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
$adapters = @(Get-NetAdapter -Physical -EA SilentlyContinue | Where-Object Status -eq 'Up')
$allPhys = @(Get-NetAdapter -Physical -EA SilentlyContinue)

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
                'nic'   { Get-NetAdapterAdvancedProperty -Name $p[1] -AllProperties | Where-Object RegistryKeyword -eq $p[2] | Set-NetAdapterAdvancedProperty -RegistryValue @($o) -NoRestart }
                'bind'  { Enable-NetAdapterBinding -Name $p[1] -ComponentID $p[2] }
                'off'   { $h = @{ $p[1] = "$o" }; Set-NetOffloadGlobalSetting @h }
                'power' { powercfg /setactive $o.Old; powercfg /delete $o.New }
                'socd' { Stop-ScheduledTask -TaskName 'SeekSocd' -EA SilentlyContinue; Unregister-ScheduledTask -TaskName 'SeekSocd' -Confirm:$false -EA SilentlyContinue; Remove-Item -LiteralPath "$dir\SeekSocd.ps1", "$dir\SeekSocd.cs", "$dir\socd.log" -Force -EA SilentlyContinue }
                'timerres' { Stop-ScheduledTask -TaskName 'SeekTimerResolution' -EA SilentlyContinue; Unregister-ScheduledTask -TaskName 'SeekTimerResolution' -Confirm:$false -EA SilentlyContinue; Remove-Item -LiteralPath "$dir\TimerRes.ps1" -Force -EA SilentlyContinue }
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
    netsh int tcp reset | Out-Null
    netsh int udp reset | Out-Null
    netsh int ip set global icmpredirects=enabled sourceroutingbehavior=dontforward | Out-Null
    if ($adapters) { $adapters | Restart-NetAdapter -EA SilentlyContinue }
    Move-Item $bkFile "$bkFile.old" -Force
    Write-Host "Undo complete (both the first file and ULTRA). Please restart your PC." -F Green
    Ask-Restart
    return
}

Write-Host "`n   PC Tuning By Seek  |  FiveM Low Latency ULTRA`n" -F Cyan
try { Enable-ComputerRestore -Drive "$env:SystemDrive\" -EA Stop; Checkpoint-Computer -Description 'SeekTweak ULTRA' -RestorePointType MODIFY_SETTINGS -EA Stop } catch {}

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
[HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters]
EnableDca=d:1
KeepAliveTime=d:300000
MaxHashTableSize=d:65536
TcpTimedWaitDelay=d:30
MaxUserPort=d:65534
[HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters]
DisabledComponents=d:32
[HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\ServiceProvider]
LocalPriority=d:4
HostsPriority=d:5
DnsPriority=d:6
NetbtPriority=d:7
[HKLM:\SYSTEM\CurrentControlSet\Services\AFD\Parameters]
IgnorePushBitOnReceives=d:1
NonBlockingSendSpecialBuffering=d:1
[HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters]
MaxNegativeCacheTtl=d:0
NegativeCacheTime=d:0
NegativeSOACacheTime=d:0
NetFailureCacheTime=d:0
CacheHashTableBucketSize=d:1
CacheHashTableSize=d:384
MaxCacheEntryTtlLimit=d:64000
MaxSOACacheEntryTtlLimit=d:301
DisableDynamicUpdate=d:1
DisableReverseAddressRegistrations=d:1
UseDomainNameDevolution=d:0
[HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters]
EnableLMHOSTS=d:0
NoNameReleaseOnDemand=d:1
[HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters]
DisableBandwidthThrottling=d:1
[HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters]
IRPStackSize=d:32
[HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings]
MaxConnectionsPerServer=d:16
MaxConnectionsPer1_0Server=d:16
[HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient]
DisableSmartProtocolReordering=d:1
EnableNetbios=d:0
UseDomainNameDevolution=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers]
DisableWebPnPDownload=d:1
DisableHTTPPrinting=d:1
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
[HKLM:\SYSTEM\CurrentControlSet\Services\AFD\Parameters]
DefaultReceiveWindow=d:131072
FastSendDatagramThreshold=d:1500
FastCopyReceiveThreshold=d:1500
[HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters]
EnableMDNS=d:0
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
[HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters]
EnableDeadGWDetect=d:0
[HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Internet Settings\WinHttp]
DisableWpad=d:1
[HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings]
AutoDetect=d:0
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
[HKCU:\Software\Microsoft\Multimedia\Audio]
UserDuckingPreference=d:3
[HKCU:\Control Panel\Mouse]
MouseSpeed=s:0
MouseThreshold1=s:0
MouseThreshold2=s:0
[HKCU:\Control Panel\Keyboard]
KeyboardDelay=s:0
KeyboardSpeed=s:31
[HKLM:\SYSTEM\CurrentControlSet\Services\mouclass\Parameters]
MouseDataQueueSize=d:10
[HKLM:\SYSTEM\CurrentControlSet\Services\kbdclass\Parameters]
KeyboardDataQueueSize=d:a
[HKCU:\Control Panel\Desktop]
ForegroundLockTimeout=d:0
LowLevelHooksTimeout=d:1000
AutoEndTasks=s:1
HungAppTimeout=s:1000
WaitToKillAppTimeout=s:2000
[HKCU:\Control Panel\Desktop\WindowMetrics]
MinAnimate=s:0
[HKLM:\SYSTEM\CurrentControlSet\Services\USB]
DisableSelectiveSuspend=d:1
[HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl]
IRQ8Priority=d:1
[HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced]
ListviewAlphaSelect=d:0
ListviewShadow=d:0
DisablePreviewDesktop=d:1
ExtendedUIHoverTime=d:1
Start_TrackProgs=d:0
Start_TrackDocs=d:0
ShowSyncProviderNotifications=d:0
TaskbarMn=d:0
TaskbarDa=d:0
ShowTaskViewButton=d:0
Start_IrisRecommendations=d:0
Start_AccountNotifications=d:0
ShowCortanaButton=d:0
ShowCopilotButton=d:0
[HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects]
VisualFXSetting=d:2
[HKCU:\Software\Microsoft\Windows\DWM]
EnableAeroPeek=d:0
AlwaysHibernateThumbnails=d:0
[HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize]
StartupDelayInMSec=d:0
WaitForIdleState=d:0
[HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications]
ToastEnabled=d:0
[HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings]
NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK=d:0
NOC_GLOBAL_SETTING_ALLOW_CRITICAL_TOASTS_ABOVE_LOCK=d:0
NOC_GLOBAL_SETTING_ALLOW_NOTIFICATION_SOUND=d:0
[HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR]
HistoricalCaptureEnabled=d:0
AudioCaptureEnabled=d:0
CursorCaptureEnabled=d:0
MicrophoneCaptureEnabled=d:0
[HKCU:\Software\Microsoft\GameBar]
ShowStartupPanel=d:0
GamePanelStartupTipIndex=d:3
AllowAutoGameMode=d:1
[HKCU:\System\GameConfigStore]
GameDVR_EFSEFeatureFlags=d:0
GameDVR_DSEBehavior=d:2
[HKLM:\SOFTWARE\Microsoft\PolicyManager\default\ApplicationManagement\AllowGameDVR]
value=d:0
'@

Sec 'Background apps per app (UWP)'
$baa = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'
foreach ($k in Get-ChildItem -LiteralPath $baa -EA SilentlyContinue) { Set-Many (To-Ps $k) @{ Disabled=1; DisabledByUser=1 } }

# ---------- 4) Kernel / Memory / Power latency / Disk ----------
Sec 'Kernel/Memory/Power/Disk'
Import-Reg @'
[HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel]
DistributeTimers=d:1
GlobalTimerResolutionRequests=d:1
[HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management]
DisablePagingExecutive=d:1
DisablePageCombining=d:1
[HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters]
EnablePrefetcher=d:0
EnableSuperfetch=d:0
[HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem]
NtfsDisable8dot3NameCreation=d:1
NtfsMemoryUsage=d:2
NtfsMftZoneReservation=d:2
NtfsDisableLastAccessUpdate=d:-2147483647
[HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power]
HiberbootEnabled=d:0
[HKLM:\SYSTEM\CurrentControlSet\Control\Power]
EnergyEstimationEnabled=d:0
EventProcessorEnabled=d:0
CoalescingTimerInterval=d:0
ExitLatency=d:1
ExitLatencyCheckEnabled=d:1
Latency=d:1
LatencyToleranceDefault=d:1
LatencyToleranceFSVP=d:1
LatencyTolerancePerfOverride=d:1
LatencyToleranceScreenOffIR=d:1
LatencyToleranceVSyncEnabled=d:1
RtlCapabilityCheckLatency=d:1
DefaultD3TransitionLatencyActivelyUsed=d:1
DefaultD3TransitionLatencyIdleLongTime=d:1
DefaultD3TransitionLatencyIdleMonitorOff=d:1
DefaultD3TransitionLatencyIdleNoContext=d:1
DefaultD3TransitionLatencyIdleShortTime=d:1
DefaultD3TransitionLatencyIdleVeryLongTime=d:1
DefaultLatencyToleranceIdle0=d:1
DefaultLatencyToleranceIdle0MonitorOff=d:1
DefaultLatencyToleranceIdle1=d:1
DefaultLatencyToleranceIdle1MonitorOff=d:1
DefaultLatencyToleranceMemory=d:1
DefaultLatencyToleranceNoContext=d:1
DefaultLatencyToleranceNoContextMonitorOff=d:1
DefaultLatencyToleranceOther=d:1
DefaultLatencyToleranceTimerPeriod=d:1
DefaultMemoryRefreshLatencyToleranceActivelyUsed=d:1
DefaultMemoryRefreshLatencyToleranceMonitorOff=d:1
DefaultMemoryRefreshLatencyToleranceNoContext=d:1
MaxIAverageGraphicsLatencyInOneBucket=d:1
MiracastPerfTrackGraphicsLatency=d:1
MonitorLatencyTolerance=d:1
MonitorRefreshLatencyTolerance=d:1
TransitionLatency=d:1
[HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl]
Win32PrioritySeparation=d:26
[HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling]
PowerThrottlingOff=d:1
[HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers]
HwSchMode=d:2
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
[HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile]
AlwaysOn=d:1
NoLazyMode=d:1
NetworkThrottlingIndex=d:-1
SystemResponsiveness=d:0
[HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games]
Affinity=d:0
Latency Sensitive=s:True
GPU Priority=d:8
Priority=d:6
Scheduling Category=s:High
SFIO Priority=s:High
Background Only=s:False
Clock Rate=d:10000
[HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Audio]
Latency Sensitive=s:True
[HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Pro Audio]
Latency Sensitive=s:True
[HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Playback]
Latency Sensitive=s:True
[HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Capture]
Latency Sensitive=s:True
[HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Window Manager]
Latency Sensitive=s:True
[HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\DisplayPostProcessing]
Latency Sensitive=s:True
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
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection]
DoNotShowFeedbackNotifications=d:1
DisableOneSettingsDownloads=d:1
AllowCommercialDataPipeline=d:0
LimitEnhancedDiagnosticDataWindowsAnalytics=d:1
AllowDeviceNameInTelemetry=d:0
DisableTelemetryOptInChangeNotification=d:1
DisableTelemetryOptInSettingsUx=d:1
LimitDiagnosticLogCollection=d:1
LimitDumpCollection=d:1
AllowUpdateComplianceProcessing=d:0
AllowDesktopAnalyticsProcessing=d:0
MicrosoftEdgeDataOptIn=d:0
[HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection]
AllowTelemetry=d:0
MaxTelemetryAllowed=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\SQMClient\Windows]
CEIPEnable=d:0
[HKLM:\SOFTWARE\Microsoft\SQMClient\Windows]
CEIPEnable=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppCompat]
AITEnable=d:0
DisableInventory=d:1
DisablePCA=d:1
DisableUAR=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\System]
AllowCrossDeviceClipboard=d:0
DisableLockScreenAppNotifications=d:1
EnableCdp=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsStore]
AutoDownload=d:2
DisableOSUpgrade=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\Maps]
AutoDownloadAndUpdateMapData=d:0
AllowUntriggeredNetworkTrafficOnSettingsPage=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors]
DisableLocation=d:1
DisableLocationScripting=d:1
DisableWindowsLocationProvider=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\TabletPC]
PreventHandwritingDataSharing=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\HandwritingErrorReports]
PreventHandwritingErrorReports=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\InputPersonalization]
RestrictImplicitInkCollection=d:1
RestrictImplicitTextCollection=d:1
AllowInputPersonalization=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search]
AllowCloudSearch=d:0
AllowSearchToUseLocation=d:0
ConnectedSearchPrivacy=d:3
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent]
DisableWindowsSpotlightFeatures=d:1
DisableThirdPartySuggestions=d:1
DisableTailoredExperiencesWithDiagnosticData=d:1
DisableCloudOptimizedContent=d:1
DisableSpotlightCollectionOnDesktop=d:1
DisableWindowsSpotlightOnActionCenter=d:1
DisableWindowsSpotlightOnSettings=d:1
DisableWindowsSpotlightWindowsWelcomeExperience=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Chat]
ChatIcon=d:3
[HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Metadata]
PreventDeviceMetadataFromNetwork=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\MRT]
DontReportInfectionInformation=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate]
ExcludeWUDriversInQualityUpdate=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching]
DontSearchWindowsUpdate=d:1
[HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching]
SearchOrderConfig=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\PreviewBuilds]
AllowBuildPreview=d:0
EnableConfigFlighting=d:0
EnableExperimentation=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer]
HideRecommendedSection=d:1
HideRecentlyAddedApps=d:1
HideRecommendedPersonalizedSites=d:1
DisableSearchBoxSuggestions=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot]
TurnOffWindowsCopilot=d:1
[HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot]
TurnOffWindowsCopilot=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI]
DisableAIDataAnalysis=d:1
AllowRecallEnablement=d:0
DisableClickToDo=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Edge]
EdgeShoppingAssistantEnabled=d:0
PersonalizationReportingEnabled=d:0
MetricsReportingEnabled=d:0
DiagnosticData=d:0
HubsSidebarEnabled=d:0
ShowRecommendationsEnabled=d:0
SpotlightExperiencesAndRecommendationsEnabled=d:0
NewTabPageContentEnabled=d:0
UserFeedbackAllowed=d:0
SendSiteInfoToImproveServices=d:0
WebWidgetAllowed=d:0
EdgeFollowEnabled=d:0
ShowMicrosoftRewards=d:0
EdgeCollectionsEnabled=d:0
ResolveNavigationErrorsUseWebService=d:0
AlternateErrorPagesEnabled=d:0
PromotionalTabsEnabled=d:0
MicrosoftEdgeInsiderPromotionEnabled=d:0
'@

Sec 'Privacy/ads/app suggestions (HKCU)'
Import-Reg @'
[HKCU:\Software\Microsoft\Windows\CurrentVersion\Search]
SearchboxTaskbarMode=d:0
BingSearchEnabled=d:0
CortanaConsent=d:0
AllowSearchToUseLocation=d:0
DeviceHistoryEnabled=d:0
HistoryViewEnabled=d:0
[HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings]
IsDynamicSearchBoxEnabled=d:0
IsDeviceSearchHistoryEnabled=d:0
IsAADCloudSearchEnabled=d:0
IsMSACloudSearchEnabled=d:0
[HKCU:\Software\Policies\Microsoft\Windows\Explorer]
DisableSearchBoxSuggestions=d:1
[HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy]
TailoredExperiencesWithDiagnosticDataEnabled=d:0
[HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo]
Enabled=d:0
[HKCU:\Control Panel\International\User Profile]
HttpAcceptLanguageOptOut=d:1
[HKCU:\Software\Microsoft\Input\TIPC]
Enabled=d:0
[HKCU:\Software\Microsoft\InputPersonalization]
RestrictImplicitInkCollection=d:1
RestrictImplicitTextCollection=d:1
[HKCU:\Software\Microsoft\InputPersonalization\TrainedDataStore]
HarvestContacts=d:0
[HKCU:\Software\Microsoft\Personalization\Settings]
AcceptedPrivacyPolicy=d:0
[HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement]
ScoobeSystemSettingEnabled=d:0
[HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager]
ContentDeliveryAllowed=d:0
FeatureManagementEnabled=d:0
OemPreInstalledAppsEnabled=d:0
PreInstalledAppsEnabled=d:0
PreInstalledAppsEverEnabled=d:0
RotatingLockScreenEnabled=d:0
RotatingLockScreenOverlayEnabled=d:0
SilentInstalledAppsEnabled=d:0
SlideshowEnabled=d:0
SoftLandingEnabled=d:0
SystemPaneSuggestionsEnabled=d:0
SubscribedContentEnabled=d:0
SubscribedContent-202914Enabled=d:0
SubscribedContent-280810Enabled=d:0
SubscribedContent-280811Enabled=d:0
SubscribedContent-280813Enabled=d:0
SubscribedContent-280814Enabled=d:0
SubscribedContent-280815Enabled=d:0
SubscribedContent-280817Enabled=d:0
SubscribedContent-310091Enabled=d:0
SubscribedContent-310092Enabled=d:0
SubscribedContent-310093Enabled=d:0
SubscribedContent-314558Enabled=d:0
SubscribedContent-314559Enabled=d:0
SubscribedContent-314562Enabled=d:0
SubscribedContent-314563Enabled=d:0
SubscribedContent-338380Enabled=d:0
SubscribedContent-338381Enabled=d:0
SubscribedContent-338387Enabled=d:0
SubscribedContent-338388Enabled=d:0
SubscribedContent-338389Enabled=d:0
SubscribedContent-338393Enabled=d:0
SubscribedContent-346480Enabled=d:0
SubscribedContent-346481Enabled=d:0
SubscribedContent-353694Enabled=d:0
SubscribedContent-353695Enabled=d:0
SubscribedContent-353696Enabled=d:0
SubscribedContent-353697Enabled=d:0
SubscribedContent-353698Enabled=d:0
SubscribedContent-353699Enabled=d:0
SubscribedContent-88000044Enabled=d:0
SubscribedContent-88000045Enabled=d:0
SubscribedContent-88000105Enabled=d:0
SubscribedContent-88000106Enabled=d:0
SubscribedContent-88000161Enabled=d:0
SubscribedContent-88000162Enabled=d:0
SubscribedContent-88000163Enabled=d:0
SubscribedContent-88000164Enabled=d:0
SubscribedContent-88000165Enabled=d:0
SubscribedContent-88000166Enabled=d:0
'@

# ---------- 9.5) Extra GPEDIT settings (written directly to Policies, some work on Home / no QoS) ----------
Sec 'GPEDIT extras'
Import-Reg @'
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization]
DOPercentageMaxBackgroundBandwidth=d:10
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate]
SetActiveHours=d:1
ActiveHoursStart=d:10
ActiveHoursEnd=d:4
[HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Scan]
LowCpuPriority=d:1
AvgCPULoadFactor=d:10
ScanOnlyIfIdle=d:1
DisableCatchupFullScan=d:1
DisableCatchupQuickScan=d:1
RandomizeScheduleTaskTimes=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\TCPIP\v6Transition]
Teredo_State=s:Disabled
6to4_State=s:Disabled
ISATAP_State=s:Disabled
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\LLTD]
EnableLLTDIO=d:0
AllowLLTDIOOnDomain=d:0
AllowLLTDIOOnPublicNet=d:0
ProhibitLLTDIOOnPrivateNet=d:1
EnableRspndr=d:0
AllowRspndrOnDomain=d:0
AllowRspndrOnPublicNet=d:0
ProhibitRspndrOnPrivateNet=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\WCN\Registrars]
EnableRegistrars=d:0
DisableUPnPRegistrar=d:1
DisableInBand802DOT11Registrar=d:1
DisableFlashConfigRegistrar=d:1
DisableWPDRegistrar=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\WCN\UI]
DisableWcnUi=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Peernet]
Disabled=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\PeerDist\Service]
Enable=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\Network Connections]
NC_AllowNetBridge_NLA=d:0
NC_ShowSharedAccessUI=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\NetCache]
Enabled=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient]
DisableDynamicUpdate=d:1
RegisterReverseLookup=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\System]
DisableBkGndGroupPolicy=d:1
EnableFontProviders=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\StorageHealth]
AllowDiskHealthModelUpdates=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\StorageSense]
AllowStorageSenseGlobal=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\WDI\{9c5a40da-b965-4fc3-8781-88dd50a6299d}]
ScenarioExecutionEnabled=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\ScriptedDiagnosticsProvider\Policy]
EnableQueryRemoteServer=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting]
DontSendAdditionalData=d:1
LoggingDisabled=d:1
DontShowUI=d:1
[HKLM:\SOFTWARE\Microsoft\Windows\Windows Error Reporting]
Disabled=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\EventViewer]
MicrosoftEventVwrDisableLinks=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Assistance\Client\1.0]
NoImplicitFeedback=d:1
NoOnlineAssist=d:1
NoExplicitFeedback=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\Registration Wizard Control]
NoRegistration=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\SearchCompanion]
DisableContentFileUpdates=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Messenger\Client]
CEIP=d:2
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\Internet Connection Wizard]
ExitOnMSICW=d:1
[HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer]
NoInternetOpenWith=d:1
NoUseStoreOpenWith=d:1
NoWebServices=d:1
NoPublishingWizard=d:1
NoOnlinePrintsWizard=d:1
NoDriveTypeAutoRun=d:255
NoAutorun=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\DWM]
DisallowAnimations=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\WindowsInkWorkspace]
AllowWindowsInkWorkspace=d:0
AllowSuggestedAppsInWindowsInkWorkspace=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\WindowsMediaPlayer]
PreventCDDVDMetadataRetrieval=d:1
PreventMusicFileMetadataRetrieval=d:1
PreventRadioPresetsRetrieval=d:1
DisableAutoUpdate=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search]
EnableDynamicContentInWSB=d:0
AllowIndexingEncryptedStoresOrItems=d:0
PreventRemoteQueries=d:1
DisableRemovableDriveIndexing=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection]
DisableEnterpriseAuthProxy=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy]
LetAppsGetDiagnosticInfo=d:2
LetAppsActivateWithVoice=d:2
LetAppsActivateWithVoiceAboveLock=d:2
LetAppsSyncWithDevices=d:2
LetAppsAccessTrustedDevices=d:2
[HKCU:\Software\Policies\Microsoft\Windows\CurrentVersion\PushNotifications]
NoToastApplicationNotification=d:1
NoTileApplicationNotification=d:1
NoToastApplicationNotificationOnLockScreen=d:1
[HKCU:\Software\Policies\Microsoft\Windows\CloudContent]
DisableWindowsSpotlightFeatures=d:1
DisableThirdPartySuggestions=d:1
DisableTailoredExperiencesWithDiagnosticData=d:1
ConfigureWindowsSpotlight=d:2
IncludeEnterpriseSpotlight=d:0
[HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer]
NoInstrumentation=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeviceGuard]
EnableVirtualizationBasedSecurity=d:0
HypervisorEnforcedCodeIntegrity=d:0
HVCIMATRequired=d:0
LsaCfgFlags=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR]
AllowGameDVR=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\System]
EnableSmartScreen=d:0
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive]
DisableFileSyncNGSC=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy]
LetAppsRunInBackground=d:2
[HKLM:\SOFTWARE\Policies\Microsoft\SystemCertificates\AuthRoot]
DisableRootAutoUpdate=d:1
[HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU]
NoAutoRebootWithLoggedOnUsers=d:1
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

Sec $null
Save-Bk
ipconfig /flushdns | Out-Null
if ($adapters) { $adapters | Restart-NetAdapter -EA SilentlyContinue }
$extra = ''; if ($doKeep) { $extra = " / kept existing: $($script:kept)" }
Write-Host "`nDone: applied $($script:ok) settings / skipped $($script:skip) (not present on this PC / not supported by the driver)$extra" -F Green
Write-Host "Restart the PC once  -  PC Tuning By Seek" -F Cyan
Ask-Restart

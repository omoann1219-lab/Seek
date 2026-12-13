# ===== Seek Launcher (license checked on the server) =====
# Run:   powershell -NoP -EP Bypass -C "irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1 | iex"
# Undo:  powershell -NoP -EP Bypass -C "& ([scriptblock]::Create((irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1))) -Undo"
# Keep:  same as Undo but with -KeepExisting
param([switch]$Undo, [switch]$KeepExisting, [string]$Key = '')

# ---- edit here: your Cloudflare Worker address (no slash at the end) ----
$Api = 'https://seek.omoann1219.workers.dev'
# --------------------------------------------------------------------------

try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072 } catch {}

if ($Api -match 'YOUR-WORKER') { Write-Host 'Edit $Api in this file first (put your Worker address)' -F Red; return }
if ([Environment]::OSVersion.Version.Major -lt 10) { Write-Host 'This script only works on Windows 10 / 11' -F Red; return }
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { Write-Host 'PowerShell on this PC is restricted (Constrained Language) - cannot run' -F Red; return }

$doUndo = ($Undo.IsPresent -or "$env:SEEK" -match 'undo')
$doKeep = ($KeepExisting.IsPresent -or "$env:SEEK" -match 'keep')
$env:SEEK = $null

# ---- if started from PowerShell ISE (no real console), reopen in a normal PowerShell window ----
if ($Host.Name -match 'ISE' -and $PSCommandPath) {
    $sw0 = ''; if ($doUndo) { $sw0 += ' -Undo' }; if ($doKeep) { $sw0 += ' -KeepExisting' }; if ($Key) { $sw0 += " -Key `"$Key`"" }
    try { Start-Process -FilePath "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`"$sw0" }
    catch { Write-Host "Cannot open a console window: $($_.Exception.Message)" -F Red }
    return
}

function Get-Sha([string]$s) { $h = [Security.Cryptography.SHA256]::Create(); (($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($s)) | ForEach-Object { $_.ToString('x2') }) -join '') }

# ---- key screen: stays here until the server accepts the key ----
try { Clear-Host } catch {}
Write-Host ''
Write-Host '  ===== PC Tuning By Seek =====' -F Cyan
Write-Host '  Type your license key and press Enter  (type exit to quit)' -F DarkGray
$txt = $null
while (-not $txt) {
    if ($Key) { $k = $Key; $Key = '' } else { Write-Host ''; $k = Read-Host '  Key' }
    $k = "$k".Trim()
    if ($k -eq 'exit') { return }
    if (-not $k) { continue }
    try {
        $body = @{ key = $k; undo = [bool]$doUndo } | ConvertTo-Json -Compress
        $r = Invoke-WebRequest -Uri "$Api/run" -Method Post -Body $body -ContentType 'application/json' -UseBasicParsing -ErrorAction Stop
        $t = [string]$r.Content
        if ($t.Length -lt 5000 -or $t -notmatch 'PC Tuning By Seek') { Write-Host '  Server returned an unexpected answer' -F Red; continue }
        $txt = $t
        if ($doUndo) { Write-Host '  Key accepted' -F Green } else { Write-Host '  Key accepted (this key is now used)' -F Green }
    } catch {
        $msg = $_.Exception.Message
        try { $sr = New-Object IO.StreamReader($_.Exception.Response.GetResponseStream()); $e = ($sr.ReadToEnd() | ConvertFrom-Json).error; if ($e) { $msg = $e } } catch {}
        Write-Host "  $msg" -F Red
    }
}

# ---- run the script as Admin in a new window, delete the temp copy when that window is closed ----
$dst = Join-Path $env:TEMP ('s' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
try { [IO.File]::WriteAllText($dst, $txt, (New-Object Text.UTF8Encoding $true)) }
catch { Write-Host "Cannot write $dst : $($_.Exception.Message)" -F Red; return }
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$psExe = "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe"
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) { $psExe = "$env:windir\Sysnative\WindowsPowerShell\v1.0\powershell.exe" }
$sw = ''; if ($doUndo) { $sw += ' -Undo' }; if ($doKeep) { $sw += ' -KeepExisting' }
$sp = @{ FilePath = $psExe; ArgumentList = "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$dst`" -Elevated$sw"; Wait = $true }
if (-not $isAdmin) { $sp.Verb = 'RunAs'; Write-Host '  Requesting Admin rights: click Yes in the window that pops up' -F Cyan }
try { Start-Process @sp } catch { Write-Host '  Admin request cancelled' -F Yellow }
finally { Remove-Item -LiteralPath $dst -Force -ErrorAction SilentlyContinue }

# ===== Seek Launcher =====
# Downloads SeekCore.ps1 from your GitHub repo and runs it as Admin (UAC prompt appears by itself).
#
# Run (paste into PowerShell / cmd / Win+R):
#   powershell -NoP -EP Bypass -C "irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1 | iex"
# Undo:
#   powershell -NoP -EP Bypass -C "& ([scriptblock]::Create((irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1))) -Undo"
# Keep existing values:
#   powershell -NoP -EP Bypass -C "& ([scriptblock]::Create((irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1))) -KeepExisting"
param([switch]$Undo, [switch]$KeepExisting, [string]$Key = '')

# ---- edit here: link to the main script (same repo, file SeekCore.ps1) ----
$CoreUrl = 'https://raw.githubusercontent.com/omoann1219-lab/Seek/main/SeekCore.ps1'
$RevokedUrl = 'https://raw.githubusercontent.com/omoann1219-lab/Seek/main/revoked.txt'   # optional: keys to block, one per line
# ---------------------------------------------------------------------------

try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072 } catch {}

if ($CoreUrl -match 'YOUR_USER|YOUR_REPO') { Write-Host 'Edit $CoreUrl in this file first (replace YOUR_USER / YOUR_REPO)' -F Red; return }
if ([Environment]::OSVersion.Version.Major -lt 10) { Write-Host 'This script only works on Windows 10 / 11' -F Red; return }
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { Write-Host 'PowerShell on this PC is restricted (Constrained Language) - cannot run' -F Red; return }

$doUndo = ($Undo.IsPresent -or "$env:SEEK" -match 'undo')
$doKeep = ($KeepExisting.IsPresent -or "$env:SEEK" -match 'keep')
$env:SEEK = $null

# ---- if started from PowerShell ISE (no real console), reopen in a normal PowerShell window so the key prompt stays on screen ----
if ($Host.Name -match 'ISE' -and $PSCommandPath) {
    $sw0 = ''; if ($doUndo) { $sw0 += ' -Undo' }; if ($doKeep) { $sw0 += ' -KeepExisting' }; if ($Key) { $sw0 += " -Key `"$Key`"" }
    try { Start-Process -FilePath "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`"$sw0" }
    catch { Write-Host "Cannot open a console window: $($_.Exception.Message)" -F Red }
    return
}

# ---- license key gate: stays on this screen until a valid key is typed (-Undo does not need a key) ----
# Keys are made by the generator page. Each key carries its own check digits, so no list has to be uploaded.
# Optional: put a key in revoked.txt (repo root, one per line) to block it.
$KeySalt = 'seekshop-v1-salt'    # must be the same as SALT in the generator page
if (-not $doUndo) {
    function Get-Sha([string]$s) { $h = [Security.Cryptography.SHA256]::Create(); (($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($s)) | ForEach-Object { $_.ToString('x2') }) -join '') }
    function Test-Key([string]$k) {
        if ($k -match '^seekshop-(\d{6})(\d{4})$') { $p = $Matches[1]; $c = $Matches[2] } else { return $false }
        $n = [Convert]::ToUInt64((Get-Sha ($KeySalt + $p)).Substring(0, 8), 16)
        return (('{0:D4}' -f [int]($n % 10000)) -eq $c)
    }
    $revoked = @()
    try {
        $sep = '?'; if ($RevokedUrl -match '\?') { $sep = '&' }
        $raw = [string](Invoke-RestMethod -Uri ($RevokedUrl + $sep + 't=' + [DateTime]::UtcNow.Ticks) -UseBasicParsing -Headers @{ 'Cache-Control' = 'no-cache' } -ErrorAction Stop)
        $revoked = @([regex]::Matches($raw.ToLower(), 'seekshop-\d{10}') | ForEach-Object { $_.Value })
    } catch {}
    try { Clear-Host } catch {}
    Write-Host ''
    Write-Host '  ===== PC Tuning By Seek =====' -F Cyan
    Write-Host '  Type your license key and press Enter  (type exit to quit)' -F DarkGray
    while ($true) {
        if ($Key) { $k = $Key; $Key = '' }
        else { Write-Host ''; $k = Read-Host '  Key' }
        $k = "$k".Trim().ToLower()
        if ($k -eq 'exit') { return }
        if ($k -and (Test-Key $k)) {
            if ($revoked -contains $k) { Write-Host '  This key has been disabled' -F Red; continue }
            Write-Host '  Key accepted' -F Green; break
        }
        Write-Host '  Invalid key - try again' -F Red
    }
}

# ---- download the main script ----
Write-Host 'Downloading SeekCore.ps1 ...' -F Cyan
try {
    $sep = '?'; if ($CoreUrl -match '\?') { $sep = '&' }
    $txt = [string](Invoke-RestMethod -Uri ($CoreUrl + $sep + 't=' + [DateTime]::UtcNow.Ticks) -UseBasicParsing -Headers @{ 'Cache-Control' = 'no-cache' } -ErrorAction Stop)
} catch {
    Write-Host "Download failed: $($_.Exception.Message)" -F Red
    Write-Host 'Check that the repo is Public and the file name / branch in $CoreUrl are correct' -F Yellow
    return
}
if (-not $txt -or $txt.Length -lt 5000 -or $txt -notmatch 'PC Tuning By Seek') {
    Write-Host 'Downloaded file does not look like SeekCore.ps1 - stopping' -F Red
    return
}

# ---- save (UTF-8 BOM so Windows PowerShell 5.1 reads it correctly) ----
$dst = Join-Path $env:TEMP 'SeekCore.ps1'
try { [IO.File]::WriteAllText($dst, $txt, (New-Object Text.UTF8Encoding $true)) }
catch { Write-Host "Cannot write $dst : $($_.Exception.Message)" -F Red; return }

# ---- run it in a new Windows PowerShell (64-bit), elevated ----
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$psExe = "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe"
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) { $psExe = "$env:windir\Sysnative\WindowsPowerShell\v1.0\powershell.exe" }
$sw = ''; if ($doUndo) { $sw += ' -Undo' }; if ($doKeep) { $sw += ' -KeepExisting' }
$sp = @{ FilePath = $psExe; ArgumentList = "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$dst`" -Elevated$sw" }
if (-not $isAdmin) { $sp.Verb = 'RunAs'; Write-Host 'Requesting Admin rights: click Yes in the window that pops up' -F Cyan }
try { Start-Process @sp } catch { Write-Host 'Admin request cancelled' -F Yellow }

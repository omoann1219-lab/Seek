# ===== Seek Launcher =====
# Downloads SeekCore.ps1 from your GitHub repo and runs it as Admin (UAC prompt appears by itself).
#
# Run (paste into PowerShell / cmd / Win+R):
#   powershell -NoP -EP Bypass -C "irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1 | iex"
# Undo:
#   powershell -NoP -EP Bypass -C "& ([scriptblock]::Create((irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1))) -Undo"
# Keep existing values:
#   powershell -NoP -EP Bypass -C "& ([scriptblock]::Create((irm https://raw.githubusercontent.com/omoann1219-lab/Seek/main/Seek.ps1))) -KeepExisting"
param([switch]$Undo, [switch]$KeepExisting)

# ---- edit here: link to the main script (same repo, file SeekCore.ps1) ----
$CoreUrl = 'https://raw.githubusercontent.com/omoann1219-lab/Seek/main/SeekCore.ps1'
# ---------------------------------------------------------------------------

try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072 } catch {}

if ($CoreUrl -match 'YOUR_USER|YOUR_REPO') { Write-Host 'Edit $CoreUrl in this file first (replace YOUR_USER / YOUR_REPO)' -F Red; return }
if ([Environment]::OSVersion.Version.Major -lt 10) { Write-Host 'This script only works on Windows 10 / 11' -F Red; return }
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { Write-Host 'PowerShell on this PC is restricted (Constrained Language) - cannot run' -F Red; return }

$doUndo = ($Undo.IsPresent -or "$env:SEEK" -match 'undo')
$doKeep = ($KeepExisting.IsPresent -or "$env:SEEK" -match 'keep')
$env:SEEK = $null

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

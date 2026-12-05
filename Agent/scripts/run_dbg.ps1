# Debug Agent evaluation runner for the free Gemini tier (Windows PowerShell 5.1+).
#   503 (overload) -> wait 90 s and resume the same results folder; daily quota -> stop.
#   After all cases finish, runs verify_fixes.
# Usage (from anywhere):
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run_dbg.ps1 -Dut spi -Label spi5
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run_dbg.ps1 -Dut spi -Label spi5 -Resume
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run_dbg.ps1 -Dut spi -Label g1 -Only B06,B09   (id 일부, 쉼표 구분)
# The first attempt prints its results folder; later attempts pass it with --out, so a stray newer folder
# with the same label cannot be picked up by mistake (8-16).
param([Parameter(Mandatory = $true)][string]$Dut,
      [Parameter(Mandatory = $true)][string]$Label,
      [switch]$Resume,
      [string]$Only = '')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..')
$py = '.\.venv\Scripts\python.exe'
$env:PYTHONUNBUFFERED = '1'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
$env:PYTHONIOENCODING = 'utf-8'

Write-Host ("=== [1/2] debug eval  dut={0} label={1}  (503 -> wait 90s and resume, quota -> stop)" -f $Dut, $Label) -ForegroundColor Cyan
$done = $false
$outDir = $null
for ($i = 1; $i -le 15; $i++) {
    Write-Host ("--- attempt {0}  {1}" -f $i, (Get-Date -Format 'HH:mm:ss')) -ForegroundColor Yellow
    $extra = @()
    if ($outDir) { $extra = @('--resume', '--out', $outDir) }
    elseif ($Resume -or $i -gt 1) { $extra = @('--resume') }
    if ($Only) { $extra += @('--only') + ($Only -split ',') }
    & $py -m scripts.run_debug_eval --dut $Dut --no-cache --label $Label @extra 2>&1 | Tee-Object -Variable lines | Out-Host
    $txt = ($lines | Out-String)
    if (-not $outDir -and $txt -match '(\S*runs[\\/]dbgeval_[^\s\\/]+)') { $outDir = $Matches[1] }
    if ($txt -match ': quota \(') { Write-Host 'QUOTA STOP: daily quota hit, resume tomorrow with -Resume' -ForegroundColor Red; break }
    if ($txt -notmatch 'llm_error \(') { $done = $true; break }
    Write-Host 'transient LLM error (503 etc.), waiting 90s' -ForegroundColor DarkYellow
    Start-Sleep -Seconds 90
}

if ($done) {
    Write-Host '=== [2/2] verify_fixes' -ForegroundColor Cyan
    if ($outDir) { & $py -m scripts.verify_fixes --dut $Dut --label $Label --results $outDir }
    else { & $py -m scripts.verify_fixes --dut $Dut --label $Label }
    Write-Host 'ALL DONE' -ForegroundColor Green
} else {
    Write-Host 'not finished; verify_fixes skipped' -ForegroundColor Red
}

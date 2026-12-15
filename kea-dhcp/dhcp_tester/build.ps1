$ErrorActionPreference = "Stop"
Write-Host "DHCP DORA Tester - EXE build" -ForegroundColor Cyan
if (-not (Get-Command py -ErrorAction SilentlyContinue)) {
    throw "Python Launcher nem található. Telepíts Python 3.12 x64-et."
}
py -3.12 --version
if ($LASTEXITCODE -ne 0) { throw "Python 3.12 nem található." }
if (-not (Test-Path ".venv")) { py -3.12 -m venv .venv }
& ".\.venv\Scripts\python.exe" -m pip install --upgrade pip
& ".\.venv\Scripts\python.exe" -m pip install psutil pyinstaller
& ".\.venv\Scripts\pyinstaller.exe" --clean --noconfirm --onefile --console --name "DHCP-DORA-Tester" --collect-all psutil ".\dhcp_dora.py"
Write-Host "Elkeszult: .\dist\DHCP-DORA-Tester.exe" -ForegroundColor Green

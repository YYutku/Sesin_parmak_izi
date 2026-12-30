# sesin_parmak_izi çıkarım servisini yerelde başlatır (Windows PowerShell).
# Kullanım:  .\run_local.ps1 -ModelPath "C:\yol\TwoStream_complete.pth"

param(
    [string]$ModelPath = "models\TwoStream_complete.pth",
    [string]$FraudModelPath = "models\fraud_tfidf",
    [string]$BindHost = "0.0.0.0",
    [int]$Port = 8000,
    [string]$Device = "auto"
)

Set-Location -LiteralPath $PSScriptRoot
$env:MODEL_PATH = $ModelPath
$env:FRAUD_MODEL_PATH = $FraudModelPath
$env:DEVICE = $Device

Write-Host "Model: $env:MODEL_PATH"
Write-Host "Fraud text model: $env:FRAUD_MODEL_PATH"
Write-Host "Adres: http://${BindHost}:$Port"
Write-Host "API docs: http://127.0.0.1:$Port/docs"

$venvPython = Join-Path $PSScriptRoot "venv\Scripts\python.exe"
if (Test-Path -LiteralPath $venvPython) {
    & $venvPython -m uvicorn app.main:app --host $BindHost --port $Port --workers 1
} else {
    Write-Error "Server venv Python not found at $venvPython"
    exit 1
}
exit $LASTEXITCODE

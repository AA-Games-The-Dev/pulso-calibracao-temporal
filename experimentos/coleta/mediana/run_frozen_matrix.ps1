[CmdletBinding(DefaultParameterSetName='Conferir')]
param(
    [Parameter(Mandatory,ParameterSetName='Conferir')][switch]$Conferir,
    [Parameter(Mandatory,ParameterSetName='Executar')][string]$Exe,
    [Parameter(Mandatory,ParameterSetName='Executar')][string]$Saida,
    [Parameter(Mandatory,ParameterSetName='Executar')][switch]$PerfilDeTeste
)
$ErrorActionPreference = 'Stop'
$cases = @('baseline-zero','variant-zero','variant-positive140','variant-negative140','variant-positive280','variant-negative280','variant-jitter','variant-last-acq-miss','variant-incomplete','variant-drift80','variant-hitch240','variant-verify-failure')
$caso = Join-Path $PSScriptRoot 'run_case.ps1'
$auditor = Join-Path $PSScriptRoot 'audit_case.py'

# A ordem e os parâmetros seguem os pedidos arquivados junto com as partidas de novembro.
$pedidos = foreach ($nome in $cases) { & $caso -Case $nome -SomentePedido }
$pedidos | ConvertTo-Json -Depth 10 | & python -B -X utf8 $auditor --conferir
if ($LASTEXITCODE -ne 0) { throw 'Os pedidos diferem dos da matriz original.' }
if ($Conferir) { return }
if (!$IsWindows -or !$PerfilDeTeste) { throw 'Use um perfil de teste do Windows.' }
$raiz = New-Item -ItemType Directory -Path $Saida -ErrorAction Stop
$manifestPath = Join-Path $raiz.FullName 'matriz.json'
$manifest = @{schema='transition-frozen-matrix/1';started_utc=[DateTime]::UtcNow.ToString('o');
    cases=$cases;tag='frozen-r2';status='running';completed_cases=@();audits_failed=@()}
$manifest | ConvertTo-Json -Depth 8 | Out-File -LiteralPath $manifestPath -Encoding utf8 -NoClobber
foreach ($caseName in $cases) {
    $pasta = Join-Path $raiz.FullName ($caseName + '-' + $manifest.tag)
    & $caso -Case $caseName -Exe $Exe -Saida $pasta -PerfilDeTeste
    & python -B -X utf8 $auditor $pasta
    $manifest.completed_cases += $caseName
    if ($LASTEXITCODE -ne 0) { $manifest.audits_failed += $caseName }
    $manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $manifestPath -Encoding utf8
}
$manifest.status = $(if ($manifest.audits_failed.Count -eq 0) { 'passed' } else { 'audit_failed' })
$manifest.completed_utc = [DateTime]::UtcNow.ToString('o')
$manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $manifestPath -Encoding utf8
if ($manifest.audits_failed.Count) { throw "Falha na conferência de $($manifest.audits_failed -join ', ')." }

[CmdletBinding(DefaultParameterSetName='Pedido')]
param(
    [Parameter(Mandatory)]
    [ValidateSet('baseline-zero','variant-zero','variant-positive140','variant-negative140',
        'variant-positive280','variant-negative280','variant-drift80','variant-hitch240',
        'variant-jitter','variant-last-acq-miss','variant-incomplete','variant-verify-failure')]
    [string]$Case,
    [Parameter(Mandatory,ParameterSetName='Pedido')][switch]$SomentePedido,
    [Parameter(Mandatory,ParameterSetName='Executar')][string]$Exe,
    [Parameter(Mandatory,ParameterSetName='Executar')][string]$Saida,
    [Parameter(Mandatory,ParameterSetName='Executar')][switch]$PerfilDeTeste
)
$ErrorActionPreference = 'Stop'
$caseId = "$Case-frozen-r2"
$bias = 0
if ($Case -match 'positive(\d+)$') { $bias = [int]$Matches[1] }
if ($Case -match 'negative(\d+)$') { $bias = -[int]$Matches[1] }
$request = @{sequence='gameplay_runtime_smoke';case_id=$caseId;run_id=('transition-20261117-01-' + $caseId);variant_enabled=($Case -ne 'baseline-zero');bias_ms=$bias;expected_correction_ms=$bias;fps_pattern=@(60);expected_outcome='persist';truth_tolerance_ms=25;reference_tolerance_ms=15}
$request.prototype_revision = 2
$request.expected_errors_exact = @()
$request.expected_error = 'ok'
if ($Case -eq 'baseline-zero') { $request.expected_outcome='reject_preflight'; $request.expected_errors_exact=@('fronteira_holdout_invalida','candidato_fino_incompleto'); $request.expected_error='fronteira_holdout_invalida' }
if ($Case -eq 'variant-drift80') { $request.holdout_shift_ms=80; $request.expected_outcome='reject_holdout'; $request.expected_errors_exact=@('mediana_residual_acima_do_limite','mediana_residual_por_lane_acima_do_limite','mediana_residual_por_bloco_acima_do_limite'); $request.expected_error='mediana_residual_acima_do_limite' }
if ($Case -eq 'variant-hitch240') { $request.forced_holdout_hitch_ms=240; $request.forced_holdout_hitch_frames=1; $request.expected_outcome='reject_holdout'; $request.expected_errors_exact=@('step_individual_acima_da_janela_de_julgamento'); $request.expected_error='step_individual_acima_da_janela_de_julgamento' }
if ($Case -eq 'variant-jitter') { $request.bias_ms=140; $request.expected_correction_ms=140; $request.jitter_pattern_ms=@(-12,0,12,0) }
if ($Case -eq 'variant-last-acq-miss') { $request.acquisition_miss_every_n=999; $request.acquisition_miss_phase=79 }
if ($Case -eq 'variant-incomplete') { $request.acquisition_miss_every_n=1; $request.acquisition_miss_phase=0; $request.expected_outcome='reject_holdout'; $request.expected_errors_exact=@('candidato_fino_incompleto'); $request.expected_error='candidato_fino_incompleto' }
if ($Case -eq 'variant-verify-failure') { $request.bias_ms=140; $request.expected_correction_ms=140; $request.force_persistence_verification_failure=$true; $request.expected_outcome='reject_persistence' }
if ($SomentePedido) { return $request }
if (!$IsWindows -or !$PerfilDeTeste) { throw 'Use um perfil de teste do Windows.' }

# Cada partida começa com uma pasta nova. Os arquivos de um perfil anterior ficam intactos.
$programa = Get-Item -LiteralPath $Exe
if ($programa.Name -ne 'PulsoMediana.exe' -or $programa.PSIsContainer) {
    throw 'Informe o executável da variante de 99 notas.'
}
$local = [Environment]::GetFolderPath('LocalApplicationData')
if (!$local -or $local -ne $env:LOCALAPPDATA) { throw 'O perfil do Windows diverge de LOCALAPPDATA.' }
$saveRoot = Join-Path $local 'PulsoMediana'
if ((Test-Path -LiteralPath $saveRoot) -or (Get-Process -Name PulsoMediana -ErrorAction SilentlyContinue)) {
    throw 'O perfil deve estar livre de partidas e arquivos anteriores de PulsoMediana.'
}
$destino = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Saida)
if ($destino -eq $saveRoot -or $destino.StartsWith("$saveRoot\", 'OrdinalIgnoreCase')) {
    throw 'A pasta da partida precisa ficar fora de PulsoMediana.'
}
$null = New-Item -Path $destino -ItemType Directory -ErrorAction Stop
$null = New-Item -Path $saveRoot -ItemType Directory -ErrorAction Stop
$debugRoot = Join-Path $saveRoot 'debug_logs'
$null = New-Item -Path $debugRoot -ItemType Directory
$request.run_id = 'transition-' + [Guid]::NewGuid().ToString('N')
$arquivo = Join-Path $destino 'request.json'
$request | ConvertTo-Json -Depth 10 | Out-File -LiteralPath $arquivo -Encoding utf8 -NoClobber
Copy-Item -LiteralPath $arquivo -Destination (Join-Path $debugRoot 'debug_request.json')
$execucao = Start-Process -FilePath $programa.FullName -WorkingDirectory $programa.DirectoryName -WindowStyle Hidden -PassThru
if (!$execucao.WaitForExit(240000)) { throw "A partida excedeu quatro minutos. PID $($execucao.Id)." }
$dados = Get-Item -LiteralPath $saveRoot
if ($dados.Parent.FullName -ne $local -or $dados.Name -ne 'PulsoMediana' -or $dados.LinkType) {
    throw 'A pasta da partida foi alterada durante o ensaio.'
}
foreach ($nome in @('debug_logs/transition_probe_result.json','debug_logs/transition_probe_preflight.json',
                    'save/experiment_log.jsonl','save/settings.ini')) {
    $origem = Join-Path $saveRoot $nome
    if (Test-Path -LiteralPath $origem -PathType Leaf) {
        Copy-Item -LiteralPath $origem -Destination $destino
    }
}
# A próxima partida deve começar sem o ajuste salvo nesta. Preserva-se a pasta recém-criada.
Rename-Item -LiteralPath $dados.FullName -NewName ('PulsoMediana-' + $request.run_id)
if ($execucao.ExitCode -ne 0) { throw "O jogo encerrou com código $($execucao.ExitCode)." }

param(
    [ValidateSet('quick', 'full', 'all')]
    [string]$Tier = 'quick',
    [string]$CaseId = '',
    [string]$RunnerScript = ''
)

$ErrorActionPreference = 'Stop'

# Helpers de caminho e hash mantêm os artefatos portáveis e permitem reproduzir
# exatamente qual estado de fontes originou uma execução.
function ConvertTo-JsonPath {
    param([Parameter(Mandatory = $true)][string]$Path)

    return [System.IO.Path]::GetFullPath($Path).Replace('\', '/')
}

function Get-RelativeRepoPath {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$Path
    )

    $rootFull = [System.IO.Path]::GetFullPath($Root).TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar
    )
    $pathFull = [System.IO.Path]::GetFullPath($Path)
    $rootPrefix = $rootFull + [System.IO.Path]::DirectorySeparatorChar
    if (
        !$pathFull.StartsWith(
            $rootPrefix,
            [System.StringComparison]::OrdinalIgnoreCase
        )
    ) {
        throw "Arquivo fora da raiz esperada: $pathFull"
    }

    return $pathFull.Substring($rootPrefix.Length).Replace('\', '/')
}

function Get-OptionalFileSha256 {
    param([Parameter(Mandatory = $true)][string]$Path)

    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) {
        return '<absent>'
    }

    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}

function Get-TextSha256 {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)

    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $utf8 = [System.Text.UTF8Encoding]::new($false)
        $bytes = $utf8.GetBytes($Text)
        $hashBytes = $sha256.ComputeHash($bytes)
        return ([System.BitConverter]::ToString($hashBytes)).Replace('-', '')
    } finally {
        $sha256.Dispose()
    }
}

function Get-SourceFingerprint {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [Parameter(Mandatory = $true)][string]$ToolsRoot
    )

    $sourcePathSet = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )
    $generatedDirectoryPrefixes = @('.git/', 'output/', 'tmp/')
    $selectionMode = 'filesystem_fallback'
    $gitCommand = Get-Command git -ErrorAction SilentlyContinue
    if ($null -ne $gitCommand) {
        $gitRelativePaths = @(
            & $gitCommand.Source `
                -C $RepoRoot `
                ls-files `
                --cached `
                --others `
                --exclude-standard 2>$null
        )
        if ($LASTEXITCODE -eq 0) {
            $selectionMode = 'git_tracked_and_nonignored_untracked'
            foreach ($gitRelativePath in $gitRelativePaths) {
                $normalizedRelativePath =
                    ([string]$gitRelativePath).Replace('\', '/')
                $isGeneratedPath = $false
                foreach ($generatedPrefix in $generatedDirectoryPrefixes) {
                    if ($normalizedRelativePath.StartsWith(
                        $generatedPrefix,
                        [System.StringComparison]::OrdinalIgnoreCase
                    )) {
                        $isGeneratedPath = $true
                        break
                    }
                }
                if ($isGeneratedPath) {
                    continue
                }

                $sourcePath = Join-Path $RepoRoot $normalizedRelativePath
                if (Test-Path -LiteralPath $sourcePath -PathType Leaf) {
                    [void]$sourcePathSet.Add(
                        [System.IO.Path]::GetFullPath($sourcePath)
                    )
                }
            }
        }
    }

    if ($sourcePathSet.Count -eq 0) {
        Get-ChildItem -LiteralPath $RepoRoot -Recurse -File |
            ForEach-Object {
                $relativePath = Get-RelativeRepoPath `
                    -Root $RepoRoot `
                    -Path $_.FullName
                $isGeneratedPath = $false
                foreach ($generatedPrefix in $generatedDirectoryPrefixes) {
                    if ($relativePath.StartsWith(
                        $generatedPrefix,
                        [System.StringComparison]::OrdinalIgnoreCase
                    )) {
                        $isGeneratedPath = $true
                        break
                    }
                }
                if (!$isGeneratedPath) {
                    [void]$sourcePathSet.Add(
                        [System.IO.Path]::GetFullPath($_.FullName)
                    )
                }
            }
    }

    [string[]]$sourcePaths = @($sourcePathSet)
    [System.Array]::Sort(
        $sourcePaths,
        [System.StringComparer]::OrdinalIgnoreCase
    )

    # O fingerprint agrega hashes binários individuais em uma representação
    # canônica; assim conteúdo e nome/caminho do arquivo fazem parte da prova.
    $entries = [System.Collections.Generic.List[object]]::new()
    $canonicalLines = [System.Collections.Generic.List[string]]::new()
    foreach ($sourcePath in $sourcePaths) {
        $relativePath = Get-RelativeRepoPath -Root $RepoRoot -Path $sourcePath
        $fileHash = (
            Get-FileHash -LiteralPath $sourcePath -Algorithm SHA256
        ).Hash
        $entries.Add([pscustomobject]@{
            path = $relativePath
            sha256 = $fileHash
        })
        $canonicalLines.Add($relativePath + "`0" + $fileHash)
    }

    $canonicalText = [string]::Join("`n", $canonicalLines.ToArray()) + "`n"
    return [pscustomobject]@{
        sha256 = Get-TextSha256 -Text $canonicalText
        file_count = $entries.Count
        algorithm = 'SHA256 of UTF-8: ordinal-ignore-case sorted relative_path + NUL + file_sha256 + LF'
        selection_mode = $selectionMode
        excluded_generated_directories = @('.git', 'output', 'tmp')
        files = @($entries.ToArray())
    }
}

# Registra os scripts auxiliares que realmente definem a execucao desktop.
function Get-RunnerDependencyFingerprint {
    param(
        [Parameter(Mandatory = $true)][string]$RunnerScriptPath
    )

    $resolvedRunnerPath = (Resolve-Path -LiteralPath $RunnerScriptPath).Path
    $runnerDirectory = Split-Path -Parent $resolvedRunnerPath
    $requiredScriptNames = @(
        'gm-desktop-sequence.ps1',
        'gm-desktop.ps1',
        'gm-igor-run.ps1',
        'gm-window-capture.ps1'
    )
    $entries = [System.Collections.Generic.List[object]]::new()
    $canonicalLines = [System.Collections.Generic.List[string]]::new()
    foreach ($scriptName in $requiredScriptNames) {
        $scriptPath = Join-Path $runnerDirectory $scriptName
        if (!(Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
            throw "Dependencia do runner ausente: $scriptPath"
        }
        $scriptHash = (
            Get-FileHash -LiteralPath $scriptPath -Algorithm SHA256
        ).Hash
        $entries.Add([pscustomobject][ordered]@{
            name = $scriptName
            path = ConvertTo-JsonPath -Path $scriptPath
            sha256 = $scriptHash
        })
        $canonicalLines.Add($scriptName + "`0" + $scriptHash)
    }

    $canonicalText = [string]::Join(
        "`n",
        $canonicalLines.ToArray()
    ) + "`n"
    return [pscustomobject][ordered]@{
        sha256 = Get-TextSha256 -Text $canonicalText
        file_count = $entries.Count
        files = @($entries.ToArray())
    }
}

# Resolve e sela os executaveis GameMaker usados para compilar e rodar o pacote.
function Resolve-GameMakerToolchainFingerprint {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectPath
    )

    $resolvedProjectPath = (Resolve-Path -LiteralPath $ProjectPath).Path
    $projectText = Get-Content -LiteralPath $resolvedProjectPath -Raw
    $ideVersion = ''
    $ideMatch = [regex]::Match(
        $projectText,
        '"IDEVersion"\s*:\s*"([^"]+)"'
    )
    if ($ideMatch.Success) {
        $ideVersion = $ideMatch.Groups[1].Value
    }

    $runtimeBase = 'C:\ProgramData\GameMakerStudio2\Cache\runtimes'
    if (!(Test-Path -LiteralPath $runtimeBase -PathType Container)) {
        throw "Cache de runtimes do GameMaker ausente: $runtimeBase"
    }
    $runtimeCandidates = @(
        Get-ChildItem -LiteralPath $runtimeBase -Directory |
            ForEach-Object {
                $versionMatch = [regex]::Match(
                    $_.Name,
                    '^runtime-(\d+)\.(\d+)\.(\d+)\.(\d+)$'
                )
                $runtimeVersion = if ($versionMatch.Success) {
                    [version](
                        '{0}.{1}.{2}.{3}' -f
                            $versionMatch.Groups[1].Value,
                            $versionMatch.Groups[2].Value,
                            $versionMatch.Groups[3].Value,
                            $versionMatch.Groups[4].Value
                    )
                } else {
                    [version]'0.0.0.0'
                }
                [pscustomobject]@{
                    directory = $_
                    version = $runtimeVersion
                }
            } |
            Sort-Object version -Descending
    )
    if ($runtimeCandidates.Count -eq 0) {
        throw "Nenhum runtime do GameMaker encontrado em $runtimeBase"
    }

    $selectedRuntime = $null
    if (![string]::IsNullOrWhiteSpace($ideVersion)) {
        $ideParts = $ideVersion.Split('.')
        if ($ideParts.Count -ge 3) {
            $runtimePrefix =
                'runtime-{0}.{1}.{2}.' -f
                    $ideParts[0],
                    $ideParts[1],
                    $ideParts[2]
            $selectedRuntime = @(
                $runtimeCandidates |
                    Where-Object {
                        $_.directory.Name -like "$runtimePrefix*"
                    }
            ) | Select-Object -First 1
        }
    }
    if ($null -eq $selectedRuntime) {
        $selectedRuntime = $runtimeCandidates[0]
    }

    $runtimeRoot = $selectedRuntime.directory.FullName
    $igorPath = Join-Path `
        $runtimeRoot `
        'bin\igor\windows\x64\Igor.exe'
    $runtimeExecutablePath = Join-Path `
        $runtimeRoot `
        'windows\x64\Runner.exe'
    foreach ($requiredExecutable in @($igorPath, $runtimeExecutablePath)) {
        if (!(Test-Path -LiteralPath $requiredExecutable -PathType Leaf)) {
            throw "Executavel do GameMaker ausente: $requiredExecutable"
        }
    }

    $igorHash = (
        Get-FileHash -LiteralPath $igorPath -Algorithm SHA256
    ).Hash
    $runtimeExecutableHash = (
        Get-FileHash `
            -LiteralPath $runtimeExecutablePath `
            -Algorithm SHA256
    ).Hash
    $canonicalText =
        $selectedRuntime.directory.Name + "`n" +
        'Igor.exe' + "`0" + $igorHash + "`n" +
        'Runner.exe' + "`0" + $runtimeExecutableHash + "`n"

    return [pscustomobject][ordered]@{
        sha256 = Get-TextSha256 -Text $canonicalText
        project_ide_version = $ideVersion
        runtime_name = $selectedRuntime.directory.Name
        runtime_root = ConvertTo-JsonPath -Path $runtimeRoot
        runtime_type = 'VM'
        igor = [pscustomobject][ordered]@{
            path = ConvertTo-JsonPath -Path $igorPath
            sha256 = $igorHash
        }
        package_runtime_executable = [pscustomobject][ordered]@{
            path = ConvertTo-JsonPath -Path $runtimeExecutablePath
            sha256 = $runtimeExecutableHash
        }
    }
}

function Get-GitState {
    param([Parameter(Mandatory = $true)][string]$RepoRoot)

    $gitCommand = Get-Command git -ErrorAction SilentlyContinue
    if ($null -eq $gitCommand) {
        return [pscustomobject]@{
            available = $false
            root = $null
            head = $null
            dirty = $null
        }
    }

    $gitRootOutput = @(
        & $gitCommand.Source -C $RepoRoot rev-parse --show-toplevel 2>$null
    )
    if ($LASTEXITCODE -ne 0 -or $gitRootOutput.Count -eq 0) {
        return [pscustomobject]@{
            available = $false
            root = $null
            head = $null
            dirty = $null
        }
    }

    $headOutput = @(
        & $gitCommand.Source -C $RepoRoot rev-parse HEAD 2>$null
    )
    $head = if ($LASTEXITCODE -eq 0 -and $headOutput.Count -gt 0) {
        [string]$headOutput[0]
    } else {
        $null
    }
    $statusOutput = @(
        & $gitCommand.Source -C $RepoRoot status --porcelain=v1 --untracked-files=normal 2>$null
    )
    $statusSucceeded = $LASTEXITCODE -eq 0

    return [pscustomobject]@{
        available = $true
        root = ConvertTo-JsonPath -Path ([string]$gitRootOutput[0])
        head = $head
        dirty = if ($statusSucceeded) {
            $statusOutput.Count -gt 0
        } else {
            $null
        }
    }
}

function Get-ObjectPropertyValue {
    param(
        [AllowNull()][object]$Source,
        [Parameter(Mandatory = $true)][string]$Name,
        [AllowNull()][object]$Fallback = $null
    )

    if ($null -eq $Source) {
        return $Fallback
    }
    $property = $Source.PSObject.Properties[$Name]
    if ($null -eq $property) {
        return $Fallback
    }

    return $property.Value
}

# Aceita somente o JSONL completo e pertencente ao caso atualmente executado.
function Test-ExperimentLogEvidence {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)]
        [ValidateSet('runtime_result', 'request_rejection')]
        [string]$ResultKind,
        [Parameter(Mandatory = $true)][string]$ExpectedRunId,
        [Parameter(Mandatory = $true)][string]$ExpectedCaseId,
        [Parameter(Mandatory = $true)][int]$ExpectedSchemaVersion,
        [Parameter(Mandatory = $true)][string]$ExpectedContextModel,
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()][string]$ExpectedDeviceContextId,
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()][string]$ExpectedPresentationContextId,
        [Parameter(Mandatory = $true)]
        [bool]$ExpectedContextPersistenceEligible,
        [int]$ExpectedJudgementCount = 96
    )

    $errors = [System.Collections.Generic.List[string]]::new()
    $contextIdentityErrors = [System.Collections.Generic.List[string]]::new()
    $exists = Test-Path -LiteralPath $Path -PathType Leaf
    if ($ResultKind -eq 'request_rejection') {
        if ($exists) {
            $errors.Add('request_rejection_gerou_log_de_partida')
        }
        return [pscustomobject][ordered]@{
            valid = $errors.Count -eq 0
            errors = @($errors.ToArray())
            exists = $exists
            sha256 = Get-OptionalFileSha256 -Path $Path
            line_count = 0
            match_start_count = 0
            match_end_count = 0
            match_abort_count = 0
            match_runtime_id = ''
            run_id = ''
            case_id = ''
            judgement_count = 0
            unique_judgement_note_count = 0
            context_identity_applicable = $false
            context_identity_valid = $true
            context_identity_errors = @()
            calibration_context_contract_id = ''
            device_context_id = ''
            presentation_context_id = ''
            context_persistence_eligible = $null
        }
    }

    if (!$exists) {
        $errors.Add('experiment_log_ausente')
        return [pscustomobject][ordered]@{
            valid = $false
            errors = @($errors.ToArray())
            exists = $false
            sha256 = '<absent>'
            line_count = 0
            match_start_count = 0
            match_end_count = 0
            match_abort_count = 0
            match_runtime_id = ''
            run_id = ''
            case_id = ''
            judgement_count = 0
            unique_judgement_note_count = 0
            context_identity_applicable = $true
            context_identity_valid = $false
            context_identity_errors = @('experiment_log_ausente')
            calibration_context_contract_id = ''
            device_context_id = ''
            presentation_context_id = ''
            context_persistence_eligible = $null
        }
    }

    $events = [System.Collections.Generic.List[object]]::new()
    $lineNumber = 0
    foreach ($line in Get-Content -LiteralPath $Path) {
        $lineNumber += 1
        if ([string]::IsNullOrWhiteSpace($line)) {
            $errors.Add("linha_vazia:$lineNumber")
            continue
        }
        try {
            $eventData = $line | ConvertFrom-Json -ErrorAction Stop
            $events.Add($eventData)
            if (
                (Get-ObjectPropertyValue `
                    -Source $eventData `
                    -Name 'schema_version' `
                    -Fallback $null) -ne $ExpectedSchemaVersion
            ) {
                $errors.Add("schema_version_divergente:$lineNumber")
            }
        } catch {
            $errors.Add("jsonl_invalido:$lineNumber")
        }
    }

    # Schema 4 torna a identidade de persistencia autocontida em cada linha.
    # O runner confere os dois contextos declarados, a elegibilidade derivada e
    # a versao do contrato, sem confiar apenas nos eventos de fronteira.
    $contextContractIds = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::Ordinal
    )
    $observedContextContractId = ''
    $observedDeviceContextId = ''
    $observedPresentationContextId = ''
    $observedContextPersistenceEligible = $null
    for ($eventIndex = 0; $eventIndex -lt $events.Count; $eventIndex++) {
        $experiment = Get-ObjectPropertyValue `
            -Source $events[$eventIndex] `
            -Name 'experiment' `
            -Fallback $null
        if ($null -eq $experiment) {
            $contextIdentityErrors.Add(
                "evento_experiment_ausente:$eventIndex"
            )
            continue
        }

        $contextContractId = [string](Get-ObjectPropertyValue `
            -Source $experiment `
            -Name 'calibration_context_contract_id' `
            -Fallback '')
        $deviceContextId = [string](Get-ObjectPropertyValue `
            -Source $experiment `
            -Name 'device_context_id' `
            -Fallback '')
        $presentationContextId = [string](Get-ObjectPropertyValue `
            -Source $experiment `
            -Name 'presentation_context_id' `
            -Fallback '')
        $contextPersistenceEligible = Get-ObjectPropertyValue `
            -Source $experiment `
            -Name 'context_persistence_eligible' `
            -Fallback $null

        if ($eventIndex -eq 0) {
            $observedContextContractId = $contextContractId
            $observedDeviceContextId = $deviceContextId
            $observedPresentationContextId = $presentationContextId
            $observedContextPersistenceEligible =
                $contextPersistenceEligible
        }
        if (![string]::IsNullOrWhiteSpace($contextContractId)) {
            [void]$contextContractIds.Add($contextContractId)
        }

        if (
            [string]::IsNullOrWhiteSpace($contextContractId) -or
            !$contextContractId.StartsWith(
                $ExpectedContextModel + '|',
                [System.StringComparison]::Ordinal
            )
        ) {
            $contextIdentityErrors.Add(
                "evento_context_contract_divergente:$eventIndex"
            )
        }
        if ($deviceContextId -cne $ExpectedDeviceContextId) {
            $contextIdentityErrors.Add(
                "evento_device_context_divergente:$eventIndex"
            )
        }
        if ($presentationContextId -cne $ExpectedPresentationContextId) {
            $contextIdentityErrors.Add(
                "evento_presentation_context_divergente:$eventIndex"
            )
        }
        if (
            $contextPersistenceEligible -isnot [bool] -or
            [bool]$contextPersistenceEligible -ne
                $ExpectedContextPersistenceEligible
        ) {
            $contextIdentityErrors.Add(
                "evento_persistence_eligibility_divergente:$eventIndex"
            )
        }
        if (
            ![string]::IsNullOrWhiteSpace($ExpectedDeviceContextId) -and
            $contextContractId.IndexOf(
                $ExpectedDeviceContextId,
                [System.StringComparison]::Ordinal
            ) -lt 0
        ) {
            $contextIdentityErrors.Add(
                "evento_contract_sem_device_context:$eventIndex"
            )
        }
        if (
            ![string]::IsNullOrWhiteSpace($ExpectedPresentationContextId) -and
            $contextContractId.IndexOf(
                $ExpectedPresentationContextId,
                [System.StringComparison]::Ordinal
            ) -lt 0
        ) {
            $contextIdentityErrors.Add(
                "evento_contract_sem_presentation_context:$eventIndex"
            )
        }
    }
    if ($contextContractIds.Count -ne 1) {
        $contextIdentityErrors.Add(
            "context_contract_count:$($contextContractIds.Count)"
        )
    }
    foreach ($contextIdentityError in $contextIdentityErrors) {
        $errors.Add($contextIdentityError)
    }

    $starts = @($events | Where-Object {
        (Get-ObjectPropertyValue `
            -Source $_ `
            -Name 'event' `
            -Fallback '') -ceq 'match_start'
    })
    $ends = @($events | Where-Object {
        (Get-ObjectPropertyValue `
            -Source $_ `
            -Name 'event' `
            -Fallback '') -ceq 'match_end'
    })
    $aborts = @($events | Where-Object {
        (Get-ObjectPropertyValue `
            -Source $_ `
            -Name 'event' `
            -Fallback '') -ceq 'match_abort'
    })
    $judgements = @($events | Where-Object {
        (Get-ObjectPropertyValue `
            -Source $_ `
            -Name 'event' `
            -Fallback '') -ceq 'judgement'
    })

    if ($starts.Count -ne 1) {
        $errors.Add("match_start_count:$($starts.Count)")
    }
    if ($ends.Count -ne 1) {
        $errors.Add("match_end_count:$($ends.Count)")
    }
    if ($aborts.Count -ne 0) {
        $errors.Add("match_abort_count:$($aborts.Count)")
    }
    if (
        $events.Count -le 0 -or
        (Get-ObjectPropertyValue `
            -Source $events[0] `
            -Name 'event' `
            -Fallback '') -cne 'match_start'
    ) {
        $errors.Add('primeiro_evento_nao_e_match_start')
    }
    if (
        $events.Count -le 0 -or
        (Get-ObjectPropertyValue `
            -Source $events[$events.Count - 1] `
            -Name 'event' `
            -Fallback '') -cne 'match_end'
    ) {
        $errors.Add('ultimo_evento_nao_e_match_end')
    }

    $matchRuntimeId = if ($starts.Count -eq 1) {
        [string](Get-ObjectPropertyValue `
            -Source $starts[0] `
            -Name 'match_runtime_id' `
            -Fallback '')
    } else {
        ''
    }
    $endMatchRuntimeId = if ($ends.Count -eq 1) {
        [string](Get-ObjectPropertyValue `
            -Source $ends[0] `
            -Name 'match_runtime_id' `
            -Fallback '')
    } else {
        ''
    }
    if ([string]::IsNullOrWhiteSpace($matchRuntimeId)) {
        $errors.Add('match_runtime_id_ausente')
    } elseif ($endMatchRuntimeId -cne $matchRuntimeId) {
        $errors.Add('match_runtime_id_divergente')
    }

    # O identificador da execucao/caso impede aceitar um JSONL residual de
    # outro caso mesmo quando a estrutura e a contagem de notas coincidem.
    $startRunId = if ($starts.Count -eq 1) {
        [string](Get-ObjectPropertyValue `
            -Source $starts[0] `
            -Name 'run_id' `
            -Fallback '')
    } else {
        ''
    }
    $endRunId = if ($ends.Count -eq 1) {
        [string](Get-ObjectPropertyValue `
            -Source $ends[0] `
            -Name 'run_id' `
            -Fallback '')
    } else {
        ''
    }
    $startCaseId = if ($starts.Count -eq 1) {
        [string](Get-ObjectPropertyValue `
            -Source $starts[0] `
            -Name 'case_id' `
            -Fallback '')
    } else {
        ''
    }
    $endCaseId = if ($ends.Count -eq 1) {
        [string](Get-ObjectPropertyValue `
            -Source $ends[0] `
            -Name 'case_id' `
            -Fallback '')
    } else {
        ''
    }
    if ($startRunId -cne $ExpectedRunId) {
        $errors.Add('match_start_run_id_divergente')
    }
    if ($endRunId -cne $ExpectedRunId) {
        $errors.Add('match_end_run_id_divergente')
    }
    if ($startCaseId -cne $ExpectedCaseId) {
        $errors.Add('match_start_case_id_divergente')
    }
    if ($endCaseId -cne $ExpectedCaseId) {
        $errors.Add('match_end_case_id_divergente')
    }

    # Toda linha deve carregar a mesma identidade imutavel, nao apenas as
    # fronteiras e os julgamentos. Isso torna o JSONL autocontido.
    for ($eventIndex = 0; $eventIndex -lt $events.Count; $eventIndex++) {
        $eventData = $events[$eventIndex]
        $eventMatchRuntimeId = [string](
            Get-ObjectPropertyValue `
                -Source $eventData `
                -Name 'match_runtime_id' `
                -Fallback ''
        )
        $eventRunId = [string](
            Get-ObjectPropertyValue `
                -Source $eventData `
                -Name 'run_id' `
                -Fallback ''
        )
        $eventCaseId = [string](
            Get-ObjectPropertyValue `
                -Source $eventData `
                -Name 'case_id' `
                -Fallback ''
        )
        if ($eventMatchRuntimeId -cne $matchRuntimeId) {
            $errors.Add("evento_match_runtime_id_divergente:$eventIndex")
        }
        if ($eventRunId -cne $ExpectedRunId) {
            $errors.Add("evento_run_id_divergente:$eventIndex")
        }
        if ($eventCaseId -cne $ExpectedCaseId) {
            $errors.Add("evento_case_id_divergente:$eventIndex")
        }
    }

    # Os eventos temporais precisam declarar de forma verificavel se usam o
    # instante agendado do oraculo ou o instante corrente do runtime.
    $timedEvents = @($events | Where-Object {
        $eventName = [string](Get-ObjectPropertyValue `
            -Source $_ `
            -Name 'event' `
            -Fallback '')
        $eventName -ceq 'judgement' -or $eventName -ceq 'input_attempt'
    })
    for ($timedIndex = 0; $timedIndex -lt $timedEvents.Count; $timedIndex++) {
        $timedEvent = $timedEvents[$timedIndex]
        $numericValues = @{}
        $numericFieldsValid = $true
        foreach ($fieldName in @(
            'song_time_ms',
            'input_event_time_ms',
            'runtime_song_time_ms',
            'input_event_lateness_ms'
        )) {
            try {
                $rawNumericValue = Get-ObjectPropertyValue `
                    -Source $timedEvent `
                    -Name $fieldName `
                    -Fallback $null
                if ($null -eq $rawNumericValue) {
                    throw "campo ausente"
                }
                $numericValue = [double]$rawNumericValue
                if (
                    [double]::IsNaN($numericValue) -or
                    [double]::IsInfinity($numericValue)
                ) {
                    throw "valor nao finito"
                }
                $numericValues[$fieldName] = $numericValue
            } catch {
                $errors.Add(
                    "evento_temporal_campo_invalido:$timedIndex`:$fieldName"
                )
                $numericFieldsValid = $false
            }
        }

        $inputSource = [string](Get-ObjectPropertyValue `
            -Source $timedEvent `
            -Name 'input_source' `
            -Fallback '')
        $eventTimeBasis = [string](Get-ObjectPropertyValue `
            -Source $timedEvent `
            -Name 'event_time_basis' `
            -Fallback '')
        $expectedTimeBasis = if ($inputSource -ceq 'validation_driver') {
            'scheduled'
        } else {
            'runtime'
        }
        if ($eventTimeBasis -cne $expectedTimeBasis) {
            $errors.Add("evento_temporal_base_divergente:$timedIndex")
        }

        if ($numericFieldsValid) {
            $eventTime = [double]$numericValues['input_event_time_ms']
            $runtimeTime = [double]$numericValues['runtime_song_time_ms']
            $reportedLateness =
                [double]$numericValues['input_event_lateness_ms']
            $legacySongTime = [double]$numericValues['song_time_ms']
            if ([math]::Abs($legacySongTime - $eventTime) -gt 0.001) {
                $errors.Add(
                    "evento_temporal_song_time_divergente:$timedIndex"
                )
            }
            if (
                [math]::Abs(
                    $reportedLateness - ($runtimeTime - $eventTime)
                ) -gt 0.001
            ) {
                $errors.Add(
                    "evento_temporal_lateness_divergente:$timedIndex"
                )
            }
        }
    }

    $noteIndices = [System.Collections.Generic.HashSet[int]]::new()
    for ($judgementIndex = 0; $judgementIndex -lt $judgements.Count; $judgementIndex++) {
        $judgement = $judgements[$judgementIndex]
        $judgementMatchRuntimeId = [string](
            Get-ObjectPropertyValue `
                -Source $judgement `
                -Name 'match_runtime_id' `
                -Fallback ''
        )
        if ($judgementMatchRuntimeId -cne $matchRuntimeId) {
            $errors.Add("judgement_match_runtime_id_divergente:$judgementIndex")
        }

        $rawNoteIndex = Get-ObjectPropertyValue `
            -Source $judgement `
            -Name 'note_index' `
            -Fallback $null
        $numericNoteIndex = 0.0
        try {
            $numericNoteIndex = [double]$rawNoteIndex
        } catch {
            $numericNoteIndex = [double]::NaN
        }
        if (
            [double]::IsNaN($numericNoteIndex) -or
            $numericNoteIndex -ne [math]::Floor($numericNoteIndex) -or
            $numericNoteIndex -lt 0 -or
            $numericNoteIndex -ge $ExpectedJudgementCount
        ) {
            $errors.Add("judgement_note_index_invalido:$judgementIndex")
            continue
        }
        if (!$noteIndices.Add([int]$numericNoteIndex)) {
            $errors.Add("judgement_note_index_duplicado:$([int]$numericNoteIndex)")
        }
    }
    if ($judgements.Count -ne $ExpectedJudgementCount) {
        $errors.Add("judgement_count:$($judgements.Count)")
    }
    if ($noteIndices.Count -ne $ExpectedJudgementCount) {
        $errors.Add("judgement_indices_unicos:$($noteIndices.Count)")
    }

    return [pscustomobject][ordered]@{
        valid = $errors.Count -eq 0
        errors = @($errors.ToArray())
        exists = $exists
        sha256 = Get-OptionalFileSha256 -Path $Path
        line_count = $events.Count
        match_start_count = $starts.Count
        match_end_count = $ends.Count
        match_abort_count = $aborts.Count
        match_runtime_id = $matchRuntimeId
        run_id = $startRunId
        case_id = $startCaseId
        judgement_count = $judgements.Count
        unique_judgement_note_count = $noteIndices.Count
        context_identity_applicable = $true
        context_identity_valid = $contextIdentityErrors.Count -eq 0
        context_identity_errors = @($contextIdentityErrors.ToArray())
        calibration_context_contract_id = $observedContextContractId
        device_context_id = $observedDeviceContextId
        presentation_context_id = $observedPresentationContextId
        context_persistence_eligible =
            $observedContextPersistenceEligible
    }
}

function Write-JsonAtomically {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object]$Value,
        [Parameter(Mandatory = $true)][string]$Path,
        [int]$Depth = 30
    )

    # O ponteiro latest nunca deve observar JSON parcialmente gravado.
    $directory = Split-Path -Parent $Path
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    $temporaryPath = Join-Path $directory (
        '.{0}.{1}.tmp' -f
        ([System.IO.Path]::GetFileName($Path)),
        [System.Guid]::NewGuid().ToString('N')
    )
    try {
        $json = ConvertTo-Json -InputObject $Value -Depth $Depth
        [System.IO.File]::WriteAllText(
            $temporaryPath,
            $json + [System.Environment]::NewLine,
            [System.Text.UTF8Encoding]::new($false)
        )
        Move-Item -LiteralPath $temporaryPath -Destination $Path -Force
    } finally {
        if (Test-Path -LiteralPath $temporaryPath -PathType Leaf) {
            Remove-Item -LiteralPath $temporaryPath -Force
        }
    }
}

function Restore-FileSnapshot {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][bool]$ExistedBefore,
        [Parameter(Mandatory = $true)][string]$ExpectedHash,
        [Parameter(Mandatory = $true)][string]$BackupPath,
        [Parameter(Mandatory = $true)][string]$Label
    )

    # A ausência original também é estado: qualquer arquivo criado pela
    # execução precisa ser removido e verificado como ausente.
    if ($ExistedBefore) {
        if (!(Test-Path -LiteralPath $BackupPath -PathType Leaf)) {
            throw "Backup de $Label ausente: $BackupPath"
        }
        $fileDirectory = Split-Path -Parent $Path
        New-Item -ItemType Directory -Path $fileDirectory -Force |
            Out-Null
        Copy-Item -LiteralPath $BackupPath -Destination $Path -Force
    } elseif (Test-Path -LiteralPath $Path -PathType Leaf) {
        Remove-Item -LiteralPath $Path -Force
    }

    $restoredHash = Get-OptionalFileSha256 -Path $Path
    if ($restoredHash -ne $ExpectedHash) {
        throw (
            '{0} nao restaurado exatamente. esperado={1} atual={2}' -f
            $Label,
            $ExpectedHash,
            $restoredHash
        )
    }

    return $restoredHash
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$projectPath = Join-Path $repoRoot 'TCC auto calibration.yyp'
$casesPath = Join-Path $PSScriptRoot 'auto_calibration_stress_cases.json'
$matrixRoot = Join-Path $repoRoot 'output\auto-calibration-stress-matrix'
$runsRoot = Join-Path $matrixRoot 'runs'
$artifactRoot = Join-Path $env:LOCALAPPDATA 'TCC_auto_calibration'
$runtimeResultPath = Join-Path $artifactRoot 'debug_logs\auto_calibration_validation_result.json'
$settingsPath = Join-Path $artifactRoot 'save\settings.ini'
$experimentLogPath = Join-Path $artifactRoot 'save\experiment_log.jsonl'
$expectedArtifactSchemaVersion = 4
$expectedContextModel = 'model_v8'
$defaultDeviceContextId = 'technical_validation_runner_output'
$defaultPresentationContextId =
    'technical_validation_runner_presentation'

# A restauração pode remover somente os arquivos conhecidos dentro do save
# oficial; esta barreira evita ampliar o alvo por erro de composição.
$artifactRootFull = [System.IO.Path]::GetFullPath($artifactRoot).TrimEnd(
    [System.IO.Path]::DirectorySeparatorChar
)
$settingsPathFull = [System.IO.Path]::GetFullPath($settingsPath)
$experimentLogPathFull = [System.IO.Path]::GetFullPath($experimentLogPath)
foreach ($guardedPath in @($settingsPathFull, $experimentLogPathFull)) {
    if (!$guardedPath.StartsWith(
        $artifactRootFull + [System.IO.Path]::DirectorySeparatorChar,
        [System.StringComparison]::OrdinalIgnoreCase
    )) {
        throw "Caminho de artefato fora do artifact root: $guardedPath"
    }
}

$discoveredRunnerVersion = $null
if ([string]::IsNullOrWhiteSpace($RunnerScript)) {
    throw 'Informe -RunnerScript com o caminho de gm-desktop-sequence.ps1.'
}
if (!(Test-Path -LiteralPath $RunnerScript -PathType Leaf)) {
    throw "Runner nao encontrado: $RunnerScript"
}
$RunnerScript = (Resolve-Path -LiteralPath $RunnerScript).Path
$runnerVersion = if ($null -ne $discoveredRunnerVersion) {
    $discoveredRunnerVersion
} elseif (
    $RunnerScript -match
        '[\\/]gamemaker-desktop-tester[\\/](?<version>[^\\/]+)[\\/]'
) {
    $Matches.version
} else {
    'custom-or-unknown'
}
$runnerScriptHashBefore = (
    Get-FileHash -LiteralPath $RunnerScript -Algorithm SHA256
).Hash
$runnerDependencyFingerprintBefore =
    Get-RunnerDependencyFingerprint -RunnerScriptPath $RunnerScript
$gameMakerToolchainBefore =
    Resolve-GameMakerToolchainFingerprint -ProjectPath $projectPath
$powershellExecutable = (Get-Command powershell.exe -ErrorAction Stop).Source

$parsedCases = Get-Content -LiteralPath $casesPath -Raw |
    ConvertFrom-Json
$allCases = @($parsedCases)
$selectedCases = @(
    $allCases |
        Where-Object {
            $tierMatches =
                $Tier -eq 'all' -or
                [string]$_.tier -eq $Tier
            (
                [string]::IsNullOrWhiteSpace($CaseId) -or
                $_.case_id -eq $CaseId
            ) -and $tierMatches
        }
)
if ($selectedCases.Count -eq 0) {
    throw "Nenhum caso selecionado para Tier=$Tier CaseId=$CaseId."
}

$selectedCaseIds = [System.Collections.Generic.HashSet[string]]::new(
    [System.StringComparer]::OrdinalIgnoreCase
)
foreach ($case in $selectedCases) {
    $selectedCaseId = [string]$case.case_id
    if ($selectedCaseId -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') {
        throw "case_id inseguro para uso em caminho: $selectedCaseId"
    }
    if (!$selectedCaseIds.Add($selectedCaseId)) {
        throw "case_id duplicado na selecao: $selectedCaseId"
    }
}

# Cada invocação ganha uma pasta imutável própria. Artefatos de execuções
# anteriores permanecem históricos, mas nunca participam do resumo atual.
$startedAt = [System.DateTimeOffset]::UtcNow
$runId = '{0}-{1}' -f
    $startedAt.ToString('yyyyMMddTHHmmssfffZ'),
    [System.Guid]::NewGuid().ToString('N').Substring(0, 8)
$runDirectory = Join-Path $runsRoot $runId
if (Test-Path -LiteralPath $runDirectory) {
    throw "run_id ja existente: $runId"
}
New-Item -ItemType Directory -Path $runDirectory | Out-Null
$casesDirectory = Join-Path $runDirectory 'cases'
New-Item -ItemType Directory -Path $casesDirectory | Out-Null

$matrixHashBefore = (
    Get-FileHash -LiteralPath $casesPath -Algorithm SHA256
).Hash
$sourceFingerprintBefore = Get-SourceFingerprint `
    -RepoRoot $repoRoot `
    -ToolsRoot $PSScriptRoot
$gitState = Get-GitState -RepoRoot $repoRoot

$settingsBackup = Join-Path $runDirectory 'settings-before-run.bin'
$settingsExisted = Test-Path -LiteralPath $settingsPath -PathType Leaf
$settingsHashBefore = Get-OptionalFileSha256 -Path $settingsPath
if ($settingsExisted) {
    Copy-Item -LiteralPath $settingsPath -Destination $settingsBackup
}
$experimentLogBackup = Join-Path $runDirectory 'experiment-log-before-run.bin'
$experimentLogExisted = Test-Path -LiteralPath $experimentLogPath -PathType Leaf
$experimentLogHashBefore = Get-OptionalFileSha256 -Path $experimentLogPath
if ($experimentLogExisted) {
    Copy-Item -LiteralPath $experimentLogPath -Destination $experimentLogBackup
}

# Cada caso ainda exige que o próprio produto restaure settings. Se ele falhar,
# o runner registra a falha e recupera o baseline antes do caso seguinte.
$summaries = [System.Collections.Generic.List[object]]::new()
$runExecutionError = $null
$settingsRestoreError = $null
$settingsHashAfterFinally = $null
$settingsRestoredFinally = $false
$experimentLogRestoreError = $null
$experimentLogHashAfterFinally = $null
$experimentLogRestoredFinally = $false

try {
    foreach ($case in $selectedCases) {
        $caseStartedAt = [System.DateTimeOffset]::UtcNow
        $caseDirectory = Join-Path $casesDirectory ([string]$case.case_id)
        New-Item -ItemType Directory -Path $caseDirectory | Out-Null
        $sequencePath = Join-Path $caseDirectory 'sequence.json'
        $sequenceResultPath = Join-Path $caseDirectory 'sequence-result.json'
        $runnerLogPath = Join-Path $caseDirectory 'runner.log'
        $resultCopyPath = Join-Path $caseDirectory 'result.json'
        $experimentLogCopyPath = Join-Path $caseDirectory 'experiment_log.jsonl'

        # Cada caso parte de log vazio. Isso limita o custo de append e impede
        # que eventos de outras partidas contaminem a evidencia deste caso.
        if (Test-Path -LiteralPath $experimentLogPath -PathType Leaf) {
            Remove-Item -LiteralPath $experimentLogPath -Force
        }

        $request = [ordered]@{
            sequence = 'auto_calibration_stress_validation'
            run_id = $runId
            case_id = $case.case_id
            restore_settings_at_end = $true
            # Ambos os componentes da identidade sao sempre declarados pelo
            # runner; casos session-only sobrescrevem exatamente um deles.
            device_context_id = $defaultDeviceContextId
            presentation_context_id = $defaultPresentationContextId
        }
        foreach ($property in $case.PSObject.Properties) {
            if ($property.Name -notin @('case_id', 'tier', 'run_id')) {
                $request[$property.Name] = $property.Value
            }
        }
        $expectedDeviceContextId = [string]$request.device_context_id
        $expectedPresentationContextId =
            [string]$request.presentation_context_id
        $expectedContextPersistenceEligible =
            ![string]::IsNullOrWhiteSpace($expectedDeviceContextId) -and
            ![string]::IsNullOrWhiteSpace($expectedPresentationContextId)

        $sequence = [ordered]@{
            projectPath = $projectPath.Replace('\', '/')
            launchMode = 'igor'
            allowMissingRunnerWindow = $true
            runnerWindowTimeoutSec = 8
            # O jogo executa uma musica completa; compilacao fria e maquina sob
            # carga nao devem virar falso negativo de produto.
            maxDurationSec = 240
            outputDir = $caseDirectory.Replace('\', '/')
            steps = @(
                [ordered]@{ action = 'prepare-game-save-dir' },
                [ordered]@{
                    action = 'delete-files'
                    paths = @(
                        'debug_logs/debug_request.json',
                        'debug_logs/debug_manifest.json',
                        'debug_logs/auto_calibration_validation_result.json',
                        'debug_logs/matrix_debug_tools.log'
                    )
                },
                [ordered]@{
                    action = 'write-json'
                    path = 'debug_logs/debug_request.json'
                    value = $request
                },
                [ordered]@{ action = 'launch'; timeoutSec = 90 },
                [ordered]@{
                    action = 'wait-json-value'
                    path = 'debug_logs/auto_calibration_validation_result.json'
                    property = 'stop_reason'
                    truthy = $true
                    timeoutSec = 180
                },
                [ordered]@{
                    action = 'read-json'
                    path = 'debug_logs/auto_calibration_validation_result.json'
                }
            )
        }

        $runnerExit = $null
        $result = $null
        $caseError = $null
        try {
            Write-JsonAtomically `
                -Value $sequence `
                -Path $sequencePath `
                -Depth 20
            & $powershellExecutable `
                -NoProfile `
                -ExecutionPolicy Bypass `
                -File $RunnerScript `
                -SequencePath $sequencePath *>&1 |
                Set-Content -LiteralPath $runnerLogPath -Encoding UTF8
            $runnerExit = $LASTEXITCODE

            if (Test-Path -LiteralPath $runtimeResultPath -PathType Leaf) {
                Copy-Item `
                    -LiteralPath $runtimeResultPath `
                    -Destination $resultCopyPath
                $result = Get-Content -LiteralPath $resultCopyPath -Raw |
                    ConvertFrom-Json
            }
        } catch {
            $caseError = $_.Exception.Message
        }

        $experimentLogRuntimeHash =
            Get-OptionalFileSha256 -Path $experimentLogPath
        if (Test-Path -LiteralPath $experimentLogPath -PathType Leaf) {
            Copy-Item `
                -LiteralPath $experimentLogPath `
                -Destination $experimentLogCopyPath
        }
        $experimentLogCopyHash =
            Get-OptionalFileSha256 -Path $experimentLogCopyPath
        $resultHash = Get-OptionalFileSha256 -Path $resultCopyPath
        $sequenceHash = Get-OptionalFileSha256 -Path $sequencePath
        $sequenceResultHash =
            Get-OptionalFileSha256 -Path $sequenceResultPath
        $runnerLogHash = Get-OptionalFileSha256 -Path $runnerLogPath

        # Um JSON antigo ou pertencente a outro caso nunca pode satisfazer o
        # oraculo, mesmo que contenha passed=true.
        $resultIdentityErrors =
            [System.Collections.Generic.List[string]]::new()
        $expectedResultKind = if (
            [string]$case.expected_outcome -eq 'request_rejected'
        ) {
            'request_rejection'
        } else {
            'runtime_result'
        }
        if ($null -eq $result) {
            $resultIdentityErrors.Add('resultado_ausente')
        } else {
            $resultSequence = [string](
                Get-ObjectPropertyValue `
                    -Source $result `
                    -Name 'sequence' `
                    -Fallback ''
            )
            $resultRunId = [string](
                Get-ObjectPropertyValue `
                    -Source $result `
                    -Name 'run_id' `
                    -Fallback ''
            )
            $resultCaseId = [string](
                Get-ObjectPropertyValue `
                    -Source $result `
                    -Name 'case_id' `
                    -Fallback ''
            )
            $resultSchemaVersion = Get-ObjectPropertyValue `
                -Source $result `
                -Name 'schema_version' `
                -Fallback $null
            $resultKindForIdentity = [string](
                Get-ObjectPropertyValue `
                    -Source $result `
                    -Name 'result_kind' `
                    -Fallback ''
            )
            if ($resultSequence -cne 'auto_calibration_stress_validation') {
                $resultIdentityErrors.Add('sequence_divergente')
            }
            if ($resultRunId -cne $runId) {
                $resultIdentityErrors.Add('run_id_divergente')
            }
            if ($resultCaseId -cne [string]$case.case_id) {
                $resultIdentityErrors.Add('case_id_divergente')
            }
            if ($resultSchemaVersion -ne $expectedArtifactSchemaVersion) {
                $resultIdentityErrors.Add('schema_version_divergente')
            }
            if ($resultKindForIdentity -cne $expectedResultKind) {
                $resultIdentityErrors.Add('result_kind_divergente')
            }
        }
        $resultIdentityValid = $resultIdentityErrors.Count -eq 0
        if (!$resultIdentityValid) {
            $identityErrorText =
                'identidade_resultado_invalida:' +
                [string]::Join(',', $resultIdentityErrors.ToArray())
            $caseError = if ([string]::IsNullOrWhiteSpace($caseError)) {
                $identityErrorText
            } else {
                $caseError + '; ' + $identityErrorText
            }
        }

        # O schema 4 exige que todo resultado prove a identidade model_v8 usada
        # para decidir entre persistencia e memoria de sessao. No runtime,
        # conferimos a copia do holdout e a copia imutavel do validation_driver;
        # na rejeicao antecipada, conferimos o resultado e o request enriquecido.
        $resultContextIdentityErrors =
            [System.Collections.Generic.List[string]]::new()
        $resultContextIdentityApplicable = $true
        $resultContextContractId = ''
        $resultDeviceContextId = ''
        $resultPresentationContextId = ''
        $resultContextPersistenceEligible = $null
        if ($null -eq $result) {
            $resultContextIdentityErrors.Add('resultado_contextual_ausente')
        } elseif ($expectedResultKind -eq 'runtime_result') {
            $resultHoldout = Get-ObjectPropertyValue `
                -Source $result `
                -Name 'holdout_validation' `
                -Fallback $null
            $resultValidationDriver = Get-ObjectPropertyValue `
                -Source $result `
                -Name 'validation_driver' `
                -Fallback $null
            if ($null -eq $resultHoldout) {
                $resultContextIdentityErrors.Add(
                    'holdout_validation_ausente'
                )
            }
            if ($null -eq $resultValidationDriver) {
                $resultContextIdentityErrors.Add(
                    'validation_driver_ausente'
                )
            }

            if ($null -ne $resultHoldout) {
                $resultContextContractId = [string](
                    Get-ObjectPropertyValue `
                        -Source $resultHoldout `
                        -Name 'calibration_context_contract_id' `
                        -Fallback ''
                )
                $resultDeviceContextId = [string](
                    Get-ObjectPropertyValue `
                        -Source $resultHoldout `
                        -Name 'device_context_id' `
                        -Fallback ''
                )
                $resultPresentationContextId = [string](
                    Get-ObjectPropertyValue `
                        -Source $resultHoldout `
                        -Name 'presentation_context_id' `
                        -Fallback ''
                )
                $resultContextPersistenceEligible =
                    Get-ObjectPropertyValue `
                        -Source $resultHoldout `
                        -Name 'context_persistence_eligible' `
                        -Fallback $null
                $holdoutHasDevice = Get-ObjectPropertyValue `
                    -Source $resultHoldout `
                    -Name 'context_has_declared_device_id' `
                    -Fallback $null
                $holdoutHasPresentation = Get-ObjectPropertyValue `
                    -Source $resultHoldout `
                    -Name 'context_has_declared_presentation_id' `
                    -Fallback $null
                $holdoutFingerprinted = Get-ObjectPropertyValue `
                    -Source $resultHoldout `
                    -Name 'context_fingerprinted' `
                    -Fallback $null

                if (
                    [string]::IsNullOrWhiteSpace($resultContextContractId) -or
                    !$resultContextContractId.StartsWith(
                        $expectedContextModel + '|',
                        [System.StringComparison]::Ordinal
                    )
                ) {
                    $resultContextIdentityErrors.Add(
                        'holdout_context_contract_divergente'
                    )
                }
                if ($resultDeviceContextId -cne $expectedDeviceContextId) {
                    $resultContextIdentityErrors.Add(
                        'holdout_device_context_divergente'
                    )
                }
                if (
                    $resultPresentationContextId -cne
                        $expectedPresentationContextId
                ) {
                    $resultContextIdentityErrors.Add(
                        'holdout_presentation_context_divergente'
                    )
                }
                if (
                    $resultContextPersistenceEligible -isnot [bool] -or
                    [bool]$resultContextPersistenceEligible -ne
                        $expectedContextPersistenceEligible
                ) {
                    $resultContextIdentityErrors.Add(
                        'holdout_persistence_eligibility_divergente'
                    )
                }
                if (
                    $holdoutHasDevice -isnot [bool] -or
                    [bool]$holdoutHasDevice -ne
                        ![string]::IsNullOrWhiteSpace(
                            $expectedDeviceContextId
                        )
                ) {
                    $resultContextIdentityErrors.Add(
                        'holdout_device_presence_divergente'
                    )
                }
                if (
                    $holdoutHasPresentation -isnot [bool] -or
                    [bool]$holdoutHasPresentation -ne
                        ![string]::IsNullOrWhiteSpace(
                            $expectedPresentationContextId
                        )
                ) {
                    $resultContextIdentityErrors.Add(
                        'holdout_presentation_presence_divergente'
                    )
                }
                if (
                    $holdoutFingerprinted -isnot [bool] -or
                    [bool]$holdoutFingerprinted -ne
                        $expectedContextPersistenceEligible
                ) {
                    $resultContextIdentityErrors.Add(
                        'holdout_fingerprint_eligibility_divergente'
                    )
                }
            }

            if ($null -ne $resultValidationDriver) {
                $driverContextContractId = [string](
                    Get-ObjectPropertyValue `
                        -Source $resultValidationDriver `
                        -Name 'calibration_context_contract_id' `
                        -Fallback ''
                )
                $driverDeviceContextId = [string](
                    Get-ObjectPropertyValue `
                        -Source $resultValidationDriver `
                        -Name 'device_context_id' `
                        -Fallback ''
                )
                $driverPresentationContextId = [string](
                    Get-ObjectPropertyValue `
                        -Source $resultValidationDriver `
                        -Name 'presentation_context_id' `
                        -Fallback ''
                )
                $driverContextPersistenceEligible =
                    Get-ObjectPropertyValue `
                        -Source $resultValidationDriver `
                        -Name 'context_persistence_eligible' `
                        -Fallback $null
                if ($driverContextContractId -cne $resultContextContractId) {
                    $resultContextIdentityErrors.Add(
                        'driver_context_contract_divergente'
                    )
                }
                if ($driverDeviceContextId -cne $expectedDeviceContextId) {
                    $resultContextIdentityErrors.Add(
                        'driver_device_context_divergente'
                    )
                }
                if (
                    $driverPresentationContextId -cne
                        $expectedPresentationContextId
                ) {
                    $resultContextIdentityErrors.Add(
                        'driver_presentation_context_divergente'
                    )
                }
                if (
                    $driverContextPersistenceEligible -isnot [bool] -or
                    [bool]$driverContextPersistenceEligible -ne
                        $expectedContextPersistenceEligible
                ) {
                    $resultContextIdentityErrors.Add(
                        'driver_persistence_eligibility_divergente'
                    )
                }
            }

            if (
                ![string]::IsNullOrWhiteSpace($expectedDeviceContextId) -and
                $resultContextContractId.IndexOf(
                    $expectedDeviceContextId,
                    [System.StringComparison]::Ordinal
                ) -lt 0
            ) {
                $resultContextIdentityErrors.Add(
                    'context_contract_sem_device_context'
                )
            }
            if (
                ![string]::IsNullOrWhiteSpace(
                    $expectedPresentationContextId
                ) -and
                $resultContextContractId.IndexOf(
                    $expectedPresentationContextId,
                    [System.StringComparison]::Ordinal
                ) -lt 0
            ) {
                $resultContextIdentityErrors.Add(
                    'context_contract_sem_presentation_context'
                )
            }
        } else {
            # A rejeicao acontece antes da partida, mas o resultado ainda deve
            # expor o contrato e a elegibilidade calculados antes da validacao.
            $resultContextContractId = [string](
                Get-ObjectPropertyValue `
                    -Source $result `
                    -Name 'calibration_context_contract_id' `
                    -Fallback ''
            )
            $resultDeviceContextId = [string](
                Get-ObjectPropertyValue `
                    -Source $result `
                    -Name 'device_context_id' `
                    -Fallback ''
            )
            $resultPresentationContextId = [string](
                Get-ObjectPropertyValue `
                    -Source $result `
                    -Name 'presentation_context_id' `
                    -Fallback ''
            )
            $resultContextPersistenceEligible =
                Get-ObjectPropertyValue `
                    -Source $result `
                    -Name 'context_persistence_eligible' `
                    -Fallback $null
            if (
                [string]::IsNullOrWhiteSpace($resultContextContractId) -or
                !$resultContextContractId.StartsWith(
                    $expectedContextModel + '|',
                    [System.StringComparison]::Ordinal
                )
            ) {
                $resultContextIdentityErrors.Add(
                    'request_rejection_context_contract_divergente'
                )
            }
            if ($resultDeviceContextId -cne $expectedDeviceContextId) {
                $resultContextIdentityErrors.Add(
                    'request_rejection_device_context_divergente'
                )
            }
            if (
                $resultPresentationContextId -cne
                    $expectedPresentationContextId
            ) {
                $resultContextIdentityErrors.Add(
                    'request_rejection_presentation_context_divergente'
                )
            }
            if (
                $resultContextPersistenceEligible -isnot [bool] -or
                [bool]$resultContextPersistenceEligible -ne
                    $expectedContextPersistenceEligible
            ) {
                $resultContextIdentityErrors.Add(
                    'request_rejection_persistence_eligibility_divergente'
                )
            }
            if (
                ![string]::IsNullOrWhiteSpace($expectedDeviceContextId) -and
                $resultContextContractId.IndexOf(
                    $expectedDeviceContextId,
                    [System.StringComparison]::Ordinal
                ) -lt 0
            ) {
                $resultContextIdentityErrors.Add(
                    'request_rejection_contract_sem_device_context'
                )
            }
            if (
                ![string]::IsNullOrWhiteSpace(
                    $expectedPresentationContextId
                ) -and
                $resultContextContractId.IndexOf(
                    $expectedPresentationContextId,
                    [System.StringComparison]::Ordinal
                ) -lt 0
            ) {
                $resultContextIdentityErrors.Add(
                    'request_rejection_contract_sem_presentation_context'
                )
            }

            # O request devolvido deve reproduzir exatamente os mesmos quatro
            # campos; isso prova que o runner enviou ambos os componentes.
            $rejectedRequest = Get-ObjectPropertyValue `
                -Source $result `
                -Name 'request' `
                -Fallback $null
            if ($null -eq $rejectedRequest) {
                $resultContextIdentityErrors.Add(
                    'request_rejection_sem_request'
                )
            } else {
                $rejectedDeviceContextId = [string](
                    Get-ObjectPropertyValue `
                        -Source $rejectedRequest `
                        -Name 'device_context_id' `
                        -Fallback ''
                )
                $rejectedPresentationContextId = [string](
                    Get-ObjectPropertyValue `
                        -Source $rejectedRequest `
                        -Name 'presentation_context_id' `
                        -Fallback ''
                )
                $rejectedContextContractId = [string](
                    Get-ObjectPropertyValue `
                        -Source $rejectedRequest `
                        -Name 'calibration_context_contract_id' `
                        -Fallback ''
                )
                $rejectedContextPersistenceEligible =
                    Get-ObjectPropertyValue `
                        -Source $rejectedRequest `
                        -Name 'context_persistence_eligible' `
                        -Fallback $null
                if ($rejectedDeviceContextId -cne $expectedDeviceContextId) {
                    $resultContextIdentityErrors.Add(
                        'request_device_context_divergente'
                    )
                }
                if (
                    $rejectedPresentationContextId -cne
                        $expectedPresentationContextId
                ) {
                    $resultContextIdentityErrors.Add(
                        'request_presentation_context_divergente'
                    )
                }
                if ($rejectedContextContractId -cne $resultContextContractId) {
                    $resultContextIdentityErrors.Add(
                        'request_context_contract_divergente'
                    )
                }
                if (
                    $rejectedContextPersistenceEligible -isnot [bool] -or
                    [bool]$rejectedContextPersistenceEligible -ne
                        $expectedContextPersistenceEligible
                ) {
                    $resultContextIdentityErrors.Add(
                        'request_persistence_eligibility_divergente'
                    )
                }
            }
        }
        $resultContextIdentityValid =
            $resultContextIdentityErrors.Count -eq 0
        if (!$resultContextIdentityValid) {
            $contextIdentityErrorText =
                'identidade_contexto_resultado_invalida:' +
                [string]::Join(
                    ',',
                    $resultContextIdentityErrors.ToArray()
                )
            $caseError = if ([string]::IsNullOrWhiteSpace($caseError)) {
                $contextIdentityErrorText
            } else {
                $caseError + '; ' + $contextIdentityErrorText
            }
        }

        $settingsHashAfterCase = Get-OptionalFileSha256 -Path $settingsPath
        $settingsRestoredByCase = (
            $settingsHashAfterCase -eq $settingsHashBefore
        )
        $settingsRecoveredForNextCase = $settingsRestoredByCase
        $settingsRecoveryError = $null
        if (!$settingsRestoredByCase) {
            try {
                [void](Restore-FileSnapshot `
                    -Path $settingsPath `
                    -ExistedBefore $settingsExisted `
                    -ExpectedHash $settingsHashBefore `
                    -BackupPath $settingsBackup `
                    -Label 'settings.ini')
                $settingsRecoveredForNextCase = $true
            } catch {
                $settingsRecoveryError = $_.Exception.Message
                $settingsRecoveredForNextCase = $false
            }
        }

        $resultReportedPassed = (
            Get-ObjectPropertyValue `
                -Source $result `
                -Name 'passed' `
                -Fallback $false
        ) -eq $true
        $requestRejected = (
            Get-ObjectPropertyValue `
                -Source $result `
                -Name 'request_rejected' `
                -Fallback $false
        ) -eq $true
        $explicitResultKind = [string](
            Get-ObjectPropertyValue `
                -Source $result `
                -Name 'result_kind' `
                -Fallback ''
        )
        $resultKind = if ($null -eq $result) {
            'missing_result'
        } elseif (![string]::IsNullOrWhiteSpace($explicitResultKind)) {
            $explicitResultKind
        } elseif ($requestRejected) {
            'request_rejection'
        } else {
            'runtime_result'
        }
        $experimentLogEvidence = Test-ExperimentLogEvidence `
            -Path $experimentLogCopyPath `
            -ResultKind $expectedResultKind `
            -ExpectedRunId $runId `
            -ExpectedCaseId ([string]$case.case_id) `
            -ExpectedSchemaVersion $expectedArtifactSchemaVersion `
            -ExpectedContextModel $expectedContextModel `
            -ExpectedDeviceContextId $expectedDeviceContextId `
            -ExpectedPresentationContextId $expectedPresentationContextId `
            -ExpectedContextPersistenceEligible `
                $expectedContextPersistenceEligible `
            -ExpectedJudgementCount 96
        $crossArtifactContextIdentityErrors =
            [System.Collections.Generic.List[string]]::new()
        if ($expectedResultKind -eq 'runtime_result') {
            if (
                [string]$experimentLogEvidence.calibration_context_contract_id `
                    -cne $resultContextContractId
            ) {
                $crossArtifactContextIdentityErrors.Add(
                    'result_jsonl_context_contract_divergente'
                )
            }
            if (
                [string]$experimentLogEvidence.device_context_id `
                    -cne $resultDeviceContextId
            ) {
                $crossArtifactContextIdentityErrors.Add(
                    'result_jsonl_device_context_divergente'
                )
            }
            if (
                [string]$experimentLogEvidence.presentation_context_id `
                    -cne $resultPresentationContextId
            ) {
                $crossArtifactContextIdentityErrors.Add(
                    'result_jsonl_presentation_context_divergente'
                )
            }
            if (
                $experimentLogEvidence.context_persistence_eligible `
                    -isnot [bool] -or
                [bool]$experimentLogEvidence.context_persistence_eligible `
                    -ne [bool]$resultContextPersistenceEligible
            ) {
                $crossArtifactContextIdentityErrors.Add(
                    'result_jsonl_persistence_eligibility_divergente'
                )
            }
        }
        $crossArtifactContextIdentityValid =
            $crossArtifactContextIdentityErrors.Count -eq 0
        if (!$crossArtifactContextIdentityValid) {
            $crossContextErrorText =
                'identidade_contexto_entre_artefatos_invalida:' +
                [string]::Join(
                    ',',
                    $crossArtifactContextIdentityErrors.ToArray()
                )
            $caseError = if ([string]::IsNullOrWhiteSpace($caseError)) {
                $crossContextErrorText
            } else {
                $caseError + '; ' + $crossContextErrorText
            }
        }
        $experimentLogHashMatches =
            $experimentLogRuntimeHash -eq $experimentLogCopyHash
        if (
            !$experimentLogEvidence.valid -or
            !$experimentLogHashMatches
        ) {
            $experimentLogErrorText =
                'evidencia_experiment_log_invalida:' +
                [string]::Join(
                    ',',
                    @(
                        $experimentLogEvidence.errors +
                        @(
                            if (!$experimentLogHashMatches) {
                                'hash_da_copia_divergente'
                            }
                        )
                    )
                )
            $caseError = if ([string]::IsNullOrWhiteSpace($caseError)) {
                $experimentLogErrorText
            } else {
                $caseError + '; ' + $experimentLogErrorText
            }
        }

        $requiredArtifactHashes = @(
            $resultHash,
            $sequenceHash,
            $sequenceResultHash,
            $runnerLogHash
        )
        $caseArtifactHashesValid =
            @(
                $requiredArtifactHashes |
                    Where-Object { $_ -eq '<absent>' }
            ).Count -eq 0 -and
            (
                (
                    $expectedResultKind -eq 'runtime_result' -and
                    $experimentLogCopyHash -ne '<absent>'
                ) -or
                (
                    $expectedResultKind -eq 'request_rejection' -and
                    $experimentLogCopyHash -eq '<absent>'
                )
            )
        if (!$caseArtifactHashesValid) {
            $artifactErrorText = 'hash_de_artefato_obrigatorio_ausente'
            $caseError = if ([string]::IsNullOrWhiteSpace($caseError)) {
                $artifactErrorText
            } else {
                $caseError + '; ' + $artifactErrorText
            }
        }

        $sequenceToolchainErrors =
            [System.Collections.Generic.List[string]]::new()
        $sequenceResultData = $null
        if (!(Test-Path -LiteralPath $sequenceResultPath -PathType Leaf)) {
            $sequenceToolchainErrors.Add('sequence_result_ausente')
        } else {
            try {
                $sequenceResultData =
                    Get-Content -LiteralPath $sequenceResultPath -Raw |
                        ConvertFrom-Json -ErrorAction Stop
            } catch {
                $sequenceToolchainErrors.Add('sequence_result_invalido')
            }
        }

        $actualIgorPath = ''
        $actualIgorHash = '<absent>'
        $actualRuntimeRoot = ''
        $actualRuntimeType = ''
        $actualRuntimeExecutablePath = ''
        $actualRuntimeExecutableHash = '<absent>'
        $expectedIgorPath = $gameMakerToolchainBefore.igor.path
        $expectedIgorHash = $gameMakerToolchainBefore.igor.sha256
        $expectedRuntimeRoot = $gameMakerToolchainBefore.runtime_root
        $expectedRuntimeType = $gameMakerToolchainBefore.runtime_type
        $expectedRuntimeExecutablePath =
            $gameMakerToolchainBefore.package_runtime_executable.path
        $expectedRuntimeExecutableHash =
            $gameMakerToolchainBefore.package_runtime_executable.sha256
        if ($null -ne $sequenceResultData) {
            if (
                (Get-ObjectPropertyValue `
                    -Source $sequenceResultData `
                    -Name 'Succeeded' `
                    -Fallback $false) -ne $true
            ) {
                $sequenceToolchainErrors.Add('sequence_result_falhou')
            }
            $launchSteps = @(
                $sequenceResultData.Steps |
                    Where-Object {
                        (Get-ObjectPropertyValue `
                            -Source $_ `
                            -Name 'Action' `
                            -Fallback '') -ceq 'launch'
                    }
            )
            if ($launchSteps.Count -ne 1) {
                $sequenceToolchainErrors.Add(
                    "launch_step_count:$($launchSteps.Count)"
                )
            } else {
                $launchResult = Get-ObjectPropertyValue `
                    -Source $launchSteps[0] `
                    -Name 'Result' `
                    -Fallback $null
                $actualIgorPath = [string](
                    Get-ObjectPropertyValue `
                        -Source $launchResult `
                        -Name 'IgorExe' `
                        -Fallback ''
                )
                $actualRuntimeRoot = [string](
                    Get-ObjectPropertyValue `
                        -Source $launchResult `
                        -Name 'RuntimeRoot' `
                        -Fallback ''
                )
                $actualRuntimeType = [string](
                    Get-ObjectPropertyValue `
                        -Source $launchResult `
                        -Name 'RuntimeType' `
                        -Fallback ''
                )

                if (![string]::IsNullOrWhiteSpace($actualIgorPath)) {
                    $actualIgorPath = ConvertTo-JsonPath `
                        -Path $actualIgorPath
                    $actualIgorHash =
                        Get-OptionalFileSha256 -Path $actualIgorPath
                }
                if (![string]::IsNullOrWhiteSpace($actualRuntimeRoot)) {
                    $actualRuntimeRoot = ConvertTo-JsonPath `
                        -Path $actualRuntimeRoot
                    $actualRuntimeExecutablePath = ConvertTo-JsonPath `
                        -Path (
                            Join-Path `
                                $actualRuntimeRoot `
                                'windows\x64\Runner.exe'
                        )
                    $actualRuntimeExecutableHash =
                        Get-OptionalFileSha256 `
                            -Path $actualRuntimeExecutablePath
                }

                if (
                    $actualIgorPath -ine $expectedIgorPath -or
                    $actualIgorHash -cne $expectedIgorHash
                ) {
                    $sequenceToolchainErrors.Add(
                        'igor_executado_divergente'
                    )
                }
                if (
                    $actualRuntimeRoot -ine $expectedRuntimeRoot -or
                    $actualRuntimeType -ine $expectedRuntimeType -or
                    $actualRuntimeExecutablePath -ine
                        $expectedRuntimeExecutablePath -or
                    $actualRuntimeExecutableHash -cne
                        $expectedRuntimeExecutableHash
                ) {
                    $sequenceToolchainErrors.Add(
                        'package_runtime_executado_divergente'
                    )
                }
            }
        }
        $sequenceToolchainIdentityValid =
            $sequenceToolchainErrors.Count -eq 0
        if (!$sequenceToolchainIdentityValid) {
            $toolchainErrorText =
                'identidade_toolchain_invalida:' +
                [string]::Join(
                    ',',
                    $sequenceToolchainErrors.ToArray()
                )
            $caseError = if ([string]::IsNullOrWhiteSpace($caseError)) {
                $toolchainErrorText
            } else {
                $caseError + '; ' + $toolchainErrorText
            }
        }

        $holdout = Get-ObjectPropertyValue `
            -Source $result `
            -Name 'holdout_validation' `
            -Fallback $null
        $casePassed =
            $runnerExit -eq 0 -and
            $null -ne $result -and
            $resultReportedPassed -and
            $settingsRestoredByCase -and
            $experimentLogEvidence.valid -and
            $experimentLogEvidence.context_identity_valid -and
            $experimentLogHashMatches -and
            $caseArtifactHashesValid -and
            $sequenceToolchainIdentityValid -and
            $resultIdentityValid -and
            $resultContextIdentityValid -and
            $crossArtifactContextIdentityValid -and
            [string]::IsNullOrWhiteSpace($caseError)
        $caseCompletedAt = [System.DateTimeOffset]::UtcNow

        $summaries.Add([pscustomobject][ordered]@{
            run_id = $runId
            case_id = $case.case_id
            tier = $case.tier
            started_at_utc = $caseStartedAt.ToString('o')
            completed_at_utc = $caseCompletedAt.ToString('o')
            duration_ms = [math]::Round(
                ($caseCompletedAt - $caseStartedAt).TotalMilliseconds,
                0
            )
            passed = $casePassed
            runner_exit = $runnerExit
            result_path = ConvertTo-JsonPath -Path $resultCopyPath
            result_relative_path = Get-RelativeRepoPath `
                -Root $runDirectory `
                -Path $resultCopyPath
            result_exists = Test-Path -LiteralPath $resultCopyPath -PathType Leaf
            result_sha256 = $resultHash
            sequence_path = ConvertTo-JsonPath -Path $sequencePath
            sequence_sha256 = $sequenceHash
            sequence_result_path =
                ConvertTo-JsonPath -Path $sequenceResultPath
            sequence_result_sha256 = $sequenceResultHash
            runner_log_path = ConvertTo-JsonPath -Path $runnerLogPath
            runner_log_sha256 = $runnerLogHash
            experiment_log_path = ConvertTo-JsonPath -Path $experimentLogCopyPath
            experiment_log_exists = Test-Path -LiteralPath $experimentLogCopyPath -PathType Leaf
            experiment_log_sha256 = $experimentLogCopyHash
            experiment_log_runtime_sha256 = $experimentLogRuntimeHash
            experiment_log_hash_matches_runtime =
                $experimentLogHashMatches
            experiment_log_evidence_valid =
                $experimentLogEvidence.valid
            experiment_log_evidence_errors =
                @($experimentLogEvidence.errors)
            experiment_log_line_count =
                $experimentLogEvidence.line_count
            experiment_log_match_runtime_id =
                $experimentLogEvidence.match_runtime_id
            experiment_log_run_id =
                $experimentLogEvidence.run_id
            experiment_log_case_id =
                $experimentLogEvidence.case_id
            experiment_log_judgement_count =
                $experimentLogEvidence.judgement_count
            experiment_log_unique_judgement_note_count =
                $experimentLogEvidence.unique_judgement_note_count
            experiment_log_context_identity_applicable =
                $experimentLogEvidence.context_identity_applicable
            experiment_log_context_identity_valid =
                $experimentLogEvidence.context_identity_valid
            experiment_log_context_identity_errors =
                @($experimentLogEvidence.context_identity_errors)
            experiment_log_calibration_context_contract_id =
                $experimentLogEvidence.calibration_context_contract_id
            experiment_log_device_context_id =
                $experimentLogEvidence.device_context_id
            experiment_log_presentation_context_id =
                $experimentLogEvidence.presentation_context_id
            experiment_log_context_persistence_eligible =
                $experimentLogEvidence.context_persistence_eligible
            artifact_hashes_valid = $caseArtifactHashesValid
            toolchain_identity_valid =
                $sequenceToolchainIdentityValid
            toolchain_identity_errors =
                @($sequenceToolchainErrors.ToArray())
            igor_exe_path = $actualIgorPath
            igor_exe_sha256 = $actualIgorHash
            runtime_root = $actualRuntimeRoot
            runtime_type = $actualRuntimeType
            package_runtime_executable_path =
                $actualRuntimeExecutablePath
            package_runtime_executable_sha256 =
                $actualRuntimeExecutableHash
            schema_version = Get-ObjectPropertyValue `
                -Source $result `
                -Name 'schema_version' `
                -Fallback $null
            result_kind = $resultKind
            result_identity_valid = $resultIdentityValid
            result_identity_errors = @($resultIdentityErrors.ToArray())
            expected_artifact_schema_version =
                $expectedArtifactSchemaVersion
            expected_context_model = $expectedContextModel
            expected_device_context_id = $expectedDeviceContextId
            expected_presentation_context_id =
                $expectedPresentationContextId
            expected_context_persistence_eligible =
                $expectedContextPersistenceEligible
            result_context_identity_applicable =
                $resultContextIdentityApplicable
            result_context_identity_valid = $resultContextIdentityValid
            result_context_identity_errors =
                @($resultContextIdentityErrors.ToArray())
            result_calibration_context_contract_id =
                $resultContextContractId
            result_device_context_id = $resultDeviceContextId
            result_presentation_context_id =
                $resultPresentationContextId
            result_context_persistence_eligible =
                $resultContextPersistenceEligible
            cross_artifact_context_identity_valid =
                $crossArtifactContextIdentityValid
            cross_artifact_context_identity_errors =
                @($crossArtifactContextIdentityErrors.ToArray())
            context_identity_valid =
                $resultContextIdentityValid -and
                $experimentLogEvidence.context_identity_valid -and
                $crossArtifactContextIdentityValid
            result_reported_passed = $resultReportedPassed
            behavior_matches_expectation = Get-ObjectPropertyValue `
                -Source $result `
                -Name 'behavior_matches_expectation' `
                -Fallback $false
            expected_outcome = Get-ObjectPropertyValue `
                -Source $result `
                -Name 'expected_outcome' `
                -Fallback $case.expected_outcome
            product_persisted = Get-ObjectPropertyValue `
                -Source $result `
                -Name 'product_persisted' `
                -Fallback $null
            candidate_offset_ms = Get-ObjectPropertyValue `
                -Source $result `
                -Name 'candidate_offset_ms' `
                -Fallback $null
            truth_error_ms = Get-ObjectPropertyValue `
                -Source $result `
                -Name 'truth_error_ms' `
                -Fallback $null
            reference_error_ms = Get-ObjectPropertyValue `
                -Source $result `
                -Name 'reference_error_ms' `
                -Fallback $null
            holdout_reason = Get-ObjectPropertyValue `
                -Source $holdout `
                -Name 'reason' `
                -Fallback 'missing'
            settings_sha256_before = $settingsHashBefore
            settings_sha256_after_case = $settingsHashAfterCase
            settings_restored_by_case = $settingsRestoredByCase
            settings_recovered_for_next_case = $settingsRecoveredForNextCase
            settings_recovery_error = $settingsRecoveryError
            error = $caseError
        })

        Write-Output (
            '[{0}] {1} expected={2} persisted={3}' -f
            ($(if ($casePassed) { 'PASS' } else { 'FAIL' })),
            $case.case_id,
            $summaries[$summaries.Count - 1].expected_outcome,
            $summaries[$summaries.Count - 1].product_persisted
        )

        if (!$settingsRecoveredForNextCase) {
            throw (
                'Nao foi possivel recuperar settings apos o caso {0}: {1}' -f
                $case.case_id,
                $settingsRecoveryError
            )
        }
    }
} catch {
    $runExecutionError = $_.Exception.Message
} finally {
    # Esta restauração é incondicional e o hash final faz parte do manifesto.
    try {
        $settingsHashAfterFinally = Restore-FileSnapshot `
            -Path $settingsPath `
            -ExistedBefore $settingsExisted `
            -ExpectedHash $settingsHashBefore `
            -BackupPath $settingsBackup `
            -Label 'settings.ini'
        $settingsRestoredFinally = (
            $settingsHashAfterFinally -eq $settingsHashBefore
        )
    } catch {
        $settingsRestoreError = $_.Exception.Message
        $settingsHashAfterFinally = Get-OptionalFileSha256 -Path $settingsPath
        $settingsRestoredFinally = $false
    }
    try {
        $experimentLogHashAfterFinally = Restore-FileSnapshot `
            -Path $experimentLogPath `
            -ExistedBefore $experimentLogExisted `
            -ExpectedHash $experimentLogHashBefore `
            -BackupPath $experimentLogBackup `
            -Label 'experiment_log.jsonl'
        $experimentLogRestoredFinally = (
            $experimentLogHashAfterFinally -eq $experimentLogHashBefore
        )
    } catch {
        $experimentLogRestoreError = $_.Exception.Message
        $experimentLogHashAfterFinally =
            Get-OptionalFileSha256 -Path $experimentLogPath
        $experimentLogRestoredFinally = $false
    }
}

$completedAt = [System.DateTimeOffset]::UtcNow
$summaryArray = @($summaries.ToArray())
$failedCases = @($summaryArray | Where-Object { !$_.passed })
$integrityError = $null
$matrixHashAfter = $null
$sourceFingerprintAfter = $null
$runnerScriptHashAfter = $null
$runnerDependencyFingerprintAfter = $null
$gameMakerToolchainAfter = $null
try {
    $matrixHashAfter = (
        Get-FileHash -LiteralPath $casesPath -Algorithm SHA256
    ).Hash
    $sourceFingerprintAfter = Get-SourceFingerprint `
        -RepoRoot $repoRoot `
        -ToolsRoot $PSScriptRoot
    $runnerScriptHashAfter = (
        Get-FileHash -LiteralPath $RunnerScript -Algorithm SHA256
    ).Hash
    $runnerDependencyFingerprintAfter =
        Get-RunnerDependencyFingerprint -RunnerScriptPath $RunnerScript
    $gameMakerToolchainAfter =
        Resolve-GameMakerToolchainFingerprint -ProjectPath $projectPath
} catch {
    $integrityError = $_.Exception.Message
}
$matrixStable =
    $null -ne $matrixHashAfter -and
    $matrixHashAfter -eq $matrixHashBefore
$sourcesStable =
    $null -ne $sourceFingerprintAfter -and
    $sourceFingerprintAfter.sha256 -eq $sourceFingerprintBefore.sha256
$runnerStable =
    $null -ne $runnerScriptHashAfter -and
    $runnerScriptHashAfter -eq $runnerScriptHashBefore -and
    $null -ne $runnerDependencyFingerprintAfter -and
    $runnerDependencyFingerprintAfter.sha256 -eq
        $runnerDependencyFingerprintBefore.sha256
$gameMakerToolchainStable =
    $null -ne $gameMakerToolchainAfter -and
    $gameMakerToolchainAfter.sha256 -eq
        $gameMakerToolchainBefore.sha256
$runPassed =
    $failedCases.Count -eq 0 -and
    $summaryArray.Count -eq $selectedCases.Count -and
    [string]::IsNullOrWhiteSpace($runExecutionError) -and
    $settingsRestoredFinally -and
    $experimentLogRestoredFinally -and
    [string]::IsNullOrWhiteSpace($integrityError) -and
    $matrixStable -and
    $sourcesStable -and
    $runnerStable -and
    $gameMakerToolchainStable

$summaryPath = Join-Path $runDirectory 'summary.json'
Write-JsonAtomically -Value $summaryArray -Path $summaryPath -Depth 12
$summaryHash = (
    Get-FileHash -LiteralPath $summaryPath -Algorithm SHA256
).Hash

$manifestPath = Join-Path $runDirectory 'manifest.json'
$manifest = [pscustomobject][ordered]@{
    schema_version = 1
    result_kind = 'auto_calibration_stress_run_manifest'
    run_id = $runId
    status = if ($runPassed) { 'passed' } else { 'failed' }
    started_at_utc = $startedAt.ToString('o')
    completed_at_utc = $completedAt.ToString('o')
    duration_ms = [math]::Round(
        ($completedAt - $startedAt).TotalMilliseconds,
        0
    )
    tier = $Tier
    case_filter = if ([string]::IsNullOrWhiteSpace($CaseId)) {
        $null
    } else {
        $CaseId
    }
    selected_case_count = $selectedCases.Count
    selected_case_ids = @($selectedCases | ForEach-Object { $_.case_id })
    passed_case_count = $summaryArray.Count - $failedCases.Count
    failed_case_count = $failedCases.Count
    run_directory = ConvertTo-JsonPath -Path $runDirectory
    summary_path = ConvertTo-JsonPath -Path $summaryPath
    summary_sha256 = $summaryHash
    matrix = [pscustomobject][ordered]@{
        path = ConvertTo-JsonPath -Path $casesPath
        sha256_before = $matrixHashBefore
        sha256_after = $matrixHashAfter
        stable = $matrixStable
    }
    sources = [pscustomobject][ordered]@{
        stable = $sourcesStable
        before = $sourceFingerprintBefore
        after = $sourceFingerprintAfter
    }
    git = $gitState
    runner = [pscustomobject][ordered]@{
        path = ConvertTo-JsonPath -Path $RunnerScript
        version = $runnerVersion
        sha256_before = $runnerScriptHashBefore
        sha256_after = $runnerScriptHashAfter
        dependency_fingerprint_before =
            $runnerDependencyFingerprintBefore
        dependency_fingerprint_after =
            $runnerDependencyFingerprintAfter
        stable = $runnerStable
    }
    gamemaker_toolchain = [pscustomobject][ordered]@{
        before = $gameMakerToolchainBefore
        after = $gameMakerToolchainAfter
        stable = $gameMakerToolchainStable
    }
    powershell = [pscustomobject][ordered]@{
        executable = ConvertTo-JsonPath -Path $powershellExecutable
        edition = $PSVersionTable.PSEdition
        version = $PSVersionTable.PSVersion.ToString()
    }
    settings = [pscustomobject][ordered]@{
        path = ConvertTo-JsonPath -Path $settingsPath
        existed_before = $settingsExisted
        sha256_before = $settingsHashBefore
        backup_path = ConvertTo-JsonPath -Path $settingsBackup
        sha256_after_finally = $settingsHashAfterFinally
        restored_in_finally = $settingsRestoredFinally
        restore_error = $settingsRestoreError
    }
    experiment_log = [pscustomobject][ordered]@{
        path = ConvertTo-JsonPath -Path $experimentLogPath
        existed_before = $experimentLogExisted
        sha256_before = $experimentLogHashBefore
        backup_path = ConvertTo-JsonPath -Path $experimentLogBackup
        sha256_after_finally = $experimentLogHashAfterFinally
        restored_in_finally = $experimentLogRestoredFinally
        restore_error = $experimentLogRestoreError
        isolated_per_case = $true
    }
    execution_error = $runExecutionError
    integrity_error = $integrityError
}
Write-JsonAtomically -Value $manifest -Path $manifestPath -Depth 40
$manifestHash = (
    Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256
).Hash

# Os arquivos latest são apenas a visão da última run concluída; o manifesto
# aponta para os artefatos autoritativos preservados em runs/<run_id>.
$latestSummaryPath = Join-Path $matrixRoot 'latest-summary.json'
$latestManifestPath = Join-Path $matrixRoot 'latest-manifest.json'
Write-JsonAtomically `
    -Value $summaryArray `
    -Path $latestSummaryPath `
    -Depth 12
$latestPointer = [pscustomobject][ordered]@{
    schema_version = 1
    result_kind = 'auto_calibration_stress_latest_pointer'
    updated_at_utc = [System.DateTimeOffset]::UtcNow.ToString('o')
    run_id = $runId
    status = if ($runPassed) { 'passed' } else { 'failed' }
    run_directory = ConvertTo-JsonPath -Path $runDirectory
    manifest_path = ConvertTo-JsonPath -Path $manifestPath
    manifest_sha256 = $manifestHash
    summary_path = ConvertTo-JsonPath -Path $summaryPath
    summary_sha256 = $summaryHash
    latest_summary_path = ConvertTo-JsonPath -Path $latestSummaryPath
}
Write-JsonAtomically `
    -Value $latestPointer `
    -Path $latestManifestPath `
    -Depth 10

Write-Output "Run ID: $runId"
Write-Output (
    'Resumo: {0}/{1} passaram.' -f
    ($summaryArray.Count - $failedCases.Count),
    $summaryArray.Count
)
Write-Output "Manifesto: $manifestPath"
Write-Output "Resumo: $summaryPath"
if (![string]::IsNullOrWhiteSpace($runExecutionError)) {
    Write-Output "Erro de execucao: $runExecutionError"
}
if (!$settingsRestoredFinally) {
    Write-Output "Erro de restauracao: $settingsRestoreError"
}
if (!$experimentLogRestoredFinally) {
    Write-Output "Erro de restauracao do log: $experimentLogRestoreError"
}
if (!$runPassed) {
    exit 1
}

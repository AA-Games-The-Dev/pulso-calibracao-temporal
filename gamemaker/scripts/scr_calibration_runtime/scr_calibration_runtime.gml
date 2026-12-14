/// @description Estados e regras de calibração automática, manual e fix offset.

#region Identidade E Estado Global
/// @function calibration_get_declared_device_context_id()
/// @description Retorna somente uma identidade de saida explicitamente declarada e auditavel.
/// @return {String} Identidade declarada ou string vazia.
function calibration_get_declared_device_context_id() {
    var experiment_is_active =
        variable_global_exists("experiment_enabled") &&
        global.experiment_enabled;
    var experiment_device_id =
        variable_global_exists("experiment_device_context_id")
        ? string_trim(string(global.experiment_device_context_id))
        : "";
    // Em coleta ativa, o manifesto e a unica fonte autorizada. Um campo vazio
    // nao pode herdar silenciosamente a rota salva por outro uso do jogo.
    if (experiment_is_active) {
        return experiment_device_id;
    }

    var runtime_device_id =
        variable_global_exists("calibration_device_context_id")
        ? string_trim(string(global.calibration_device_context_id))
        : "";
    return runtime_device_id;
}

/// @function calibration_get_declared_presentation_context_id()
/// @description Retorna somente uma identidade de apresentacao explicitamente declarada e auditavel.
/// @return {String} Identidade declarada ou string vazia.
function calibration_get_declared_presentation_context_id() {
    var experiment_is_active =
        variable_global_exists("experiment_enabled") &&
        global.experiment_enabled;
    var experiment_presentation_id =
        variable_global_exists("experiment_presentation_context_id")
        ? string_trim(string(global.experiment_presentation_context_id))
        : "";
    if (experiment_is_active) {
        return experiment_presentation_id;
    }

    return variable_global_exists("calibration_presentation_context_id")
        ? string_trim(string(global.calibration_presentation_context_id))
        : "";
}

/// @function calibration_context_has_declared_device_id()
/// @description Indica somente se existe identificador de saida declarado; nao verifica o hardware ativo.
/// @return {Bool} true quando a string contextual declarada nao esta vazia.
function calibration_context_has_declared_device_id() {
    return string_length(calibration_get_declared_device_context_id()) > 0;
}

/// @function calibration_context_has_declared_presentation_id()
/// @description Indica se existe identificador declarado da cadeia visual; nao verifica o display ativo.
/// @return {Bool} true quando a string contextual declarada nao esta vazia.
function calibration_context_has_declared_presentation_id() {
    return string_length(calibration_get_declared_presentation_context_id()) > 0;
}

/// @function calibration_context_can_persist()
/// @description Autoriza persistencia Auto somente com saida de audio e apresentacao declaradas.
/// @return {Bool} true quando os dois componentes obrigatorios estao presentes.
function calibration_context_can_persist() {
    return
        calibration_context_has_declared_device_id() &&
        calibration_context_has_declared_presentation_id();
}

/// @function calibration_context_is_fingerprinted()
/// @description Alias legado. Significa contexto declarativo completo, nao fingerprint de hardware.
/// @return {Bool} true quando saida e apresentacao foram declaradas.
function calibration_context_is_fingerprinted() {
    return calibration_context_can_persist();
}

/// @function calibration_get_player_context_id()
/// @description Separa o vies comportamental por participante experimental ou dono do save local.
/// @return {String} Contexto pseudonimo/operacional do jogador usado na chave.
function calibration_get_player_context_id() {
    var experiment_is_active =
        variable_global_exists("experiment_enabled") &&
        global.experiment_enabled;
    var participant_id = variable_global_exists("experiment_participant_id")
        ? string(global.experiment_participant_id)
        : "";

    if (
        experiment_is_active &&
        string_length(participant_id) > 0 &&
        participant_id != "sem_participante"
    ) {
        return "participant:" + participant_id;
    }

    if (
        variable_global_exists("calibration_player_context_id") &&
        string_length(string(global.calibration_player_context_id)) > 0
    ) {
        return "player:" + string(global.calibration_player_context_id);
    }

    // Fora de um experimento, cada save e tratado como perfil monousuario.
    return "local_save_owner";
}

/// @function calibration_get_input_context_id()
/// @description Identifica o caminho de entrada que participa da latencia medida.
function calibration_get_input_context_id() {
    if (
        variable_global_exists("calibration_input_context_id") &&
        string_length(string(global.calibration_input_context_id)) > 0
    ) {
        return string(global.calibration_input_context_id);
    }
    return "keyboard_step_polling";
}

/// @function calibration_get_timing_context_id()
/// @description Separa regimes de polling; o FPS-alvo nao e o FPS efetivo.
function calibration_get_timing_context_id() {
    if (
        variable_global_exists("calibration_timing_context_id") &&
        string_length(string(global.calibration_timing_context_id)) > 0
    ) {
        return string(global.calibration_timing_context_id);
    }
    return "target_fps:" + string(round(game_get_speed(gamespeed_fps)));
}

/// @function calibration_context_encode_component(value)
/// @description Codifica um componente com comprimento para impedir colisoes por delimitadores nos IDs externos.
/// @param {Any} value Valor textual do componente.
/// @return {String} Componente no formato comprimento:valor.
function calibration_context_encode_component(value) {
    var text = string(value);
    return string(string_length(text)) + ":" + text;
}

/// @function calibration_get_context_contract_id()
/// @description Separa offsets por versao, audio, jogador, saida, apresentacao, entrada e polling.
/// @return {String} Contrato estavel usado na chave de persistencia.
function calibration_get_context_contract_id() {
    var device_context_id = calibration_get_declared_device_context_id();
    var presentation_context_id =
        calibration_get_declared_presentation_context_id();
    return (
        "model_v8|audio:" +
        calibration_context_encode_component("snd_song_asset_2026_07_30") +
        "|player:" +
        calibration_context_encode_component(calibration_get_player_context_id()) +
        "|output:" +
        calibration_context_encode_component(device_context_id) +
        "|presentation:" +
        calibration_context_encode_component(presentation_context_id) +
        "|input:" +
        calibration_context_encode_component(calibration_get_input_context_id()) +
        "|timing:" +
        calibration_context_encode_component(calibration_get_timing_context_id())
    );
}

/// @function calibration_get_context_identity_snapshot()
/// @description Captura os componentes declarativos usados na identidade e na politica de persistencia.
/// @return {Struct} Snapshot serializavel; nao representa verificacao do hardware fisico.
function calibration_get_context_identity_snapshot() {
    var device_context_id = calibration_get_declared_device_context_id();
    var presentation_context_id =
        calibration_get_declared_presentation_context_id();
    var has_device = string_length(device_context_id) > 0;
    var has_presentation = string_length(presentation_context_id) > 0;
    return {
        model_id: "model_v8",
        audio_context_id: "snd_song_asset_2026_07_30",
        player_context_id: calibration_get_player_context_id(),
        device_context_id: device_context_id,
        presentation_context_id: presentation_context_id,
        input_context_id: calibration_get_input_context_id(),
        timing_context_id: calibration_get_timing_context_id(),
        context_has_declared_device_id: has_device,
        context_has_declared_presentation_id: has_presentation,
        context_persistence_eligible: has_device && has_presentation,
        context_identity_source: "declared",
        context_hardware_verified: false,
        calibration_context_contract_id: calibration_get_context_contract_id()
    };
}

/// @function calibration_get_chart_id(chart_path, [context_contract_id])
/// @description Gera um identificador estável de chart a partir do caminho.
/// @param {String} chart_path Caminho do chart.
/// @param {String|Undefined} [context_contract_id] Contrato congelado da sessao.
/// @return {String} Identificador estável.
function calibration_get_chart_id(chart_path, context_contract_id = undefined) {
    var path = string(chart_path);
    var base = filename_name(path);
    var contract_id = is_undefined(context_contract_id)
        ? calibration_get_context_contract_id()
        : string(context_contract_id);
    var identity_source = contract_id + "|" + path;

    // Um chart editado recebe outra identidade para nao herdar calibracao obsoleta.
    if (file_exists(path)) {
        var file_id = file_text_open_read(path);
        if (file_id >= 0) {
            while (!file_text_eof(file_id)) {
                identity_source += "|" + file_text_readln(file_id);
            }
            file_text_close(file_id);
        }
    }

    if (string_length(base) <= 0) {
        base = "chart";
    }

    // SHA-1 e usado como fingerprint de integridade, nao como mecanismo de seguranca.
    var content_fingerprint = sha1_string_utf8(identity_source);
    content_fingerprint = string_replace_all(content_fingerprint, " ", "");
    return base + "_" + content_fingerprint;
}

/// @function calibration_get_session_offset_cache()
/// @description Mantem resultados sem ID de saida somente na memoria do processo.
function calibration_get_session_offset_cache() {
    if (
        !variable_global_exists("calibration_session_offsets") ||
        !is_struct(global.calibration_session_offsets)
    ) {
        global.calibration_session_offsets = {};
    }
    return global.calibration_session_offsets;
}

/// @function calibration_load_session_offset(chart_id)
/// @description Reutiliza um resultado aprovado apenas ate o jogo ser encerrado.
function calibration_load_session_offset(chart_id) {
    var cache = calibration_get_session_offset_cache();
    var key = string(chart_id);
    if (!struct_exists(cache, key)) {
        return {
            found: false,
            offset_auto: 0,
            offset_auto_musica: 0
        };
    }
    var entry = struct_get(cache, key);
    return {
        found: true,
        offset_auto: match_report_read(entry, "offset_auto", 0),
        offset_auto_musica: match_report_read(
            entry,
            "offset_auto_musica",
            0
        )
    };
}

/// @function calibration_register_session_offset(chart_id, offset_value)
/// @description Guarda uma correcao aprovada sem permitir que ela chegue ao INI.
function calibration_register_session_offset(chart_id, offset_value) {
    var cache = calibration_get_session_offset_cache();
    struct_set(cache, string(chart_id), {
        offset_auto: offset_value,
        offset_auto_musica: offset_value,
        stored_at: date_datetime_string(date_current_datetime())
    });
    return true;
}

/// @function calibration_get_state_registry()
/// @description Retorna o registro global de estados por chart.
/// @return {Struct} Registro global.
function calibration_get_state_registry() {
    if (!variable_global_exists("calibration_state_by_chart") || !is_struct(global.calibration_state_by_chart)) {
        global.calibration_state_by_chart = {};
    }

    return global.calibration_state_by_chart;
}

/// @function calibration_get_legacy_diff_state()
/// @description Retorna o estado legado usado para manter compatibilidade com globals antigas.
/// @return {Struct} Estado legado.
function calibration_get_legacy_diff_state() {
    if (!variable_global_exists("legacy_diff_state") || !is_struct(global.legacy_diff_state)) {
        global.legacy_diff_state = {
            diff_buffer: [],
            diff_buffer_times: [],
            diff_time_window: []
        };
    }

    return global.legacy_diff_state;
}

/// @function calibration_sync_legacy_diff_globals(state)
/// @description Espelha o estado legado de diff buffer nas globals antigas.
/// @param {Struct} state Estado legado de diff buffer.
function calibration_sync_legacy_diff_globals(state) {
    global.diff_buffer = state.diff_buffer;
    global.diff_buffer_times = state.diff_buffer_times;
    global.diff_time_window = state.diff_time_window;
}

/// @function calibration_experiment_log_path()
/// @description Retorna o arquivo JSONL usado para auditoria experimental.
/// @return {String} Caminho do log dentro do sandbox do jogo.
function calibration_experiment_log_path() {
    return "save/experiment_log.jsonl";
}

/// @function calibration_experiment_config_path()
/// @description Retorna o JSON opcional usado pelo pesquisador para identificar participante e condicao.
/// @return {String} Caminho do arquivo de configuracao experimental.
function calibration_experiment_config_path() {
    return "save/experiment_config.json";
}

/// @function calibration_experiment_apply_default_metadata()
/// @description Garante metadados experimentais neutros quando nenhum JSON externo foi carregado.
function calibration_experiment_apply_default_metadata() {
    global.experiment_enabled = false;
    global.experiment_participant_id = "sem_participante";
    global.experiment_session_id = "sem_sessao";
    global.experiment_condition_id = "sem_condicao";
    global.experiment_condition_label = "";
    global.experiment_condition_order = 0;
    global.experiment_run_index = 0;
    global.experiment_protocol = "nao_informado";
    global.experiment_latency_condition = "";
    global.experiment_chart_condition = "";
    global.experiment_operator_id = "";
    global.experiment_notes = "";
    global.experiment_reset_state_before_condition = false;
    global.experiment_reset_applied = false;
    global.experiment_expected_calibration_method = "";
    global.experiment_expected_chart_id = "";
    global.experiment_expected_debug_audio_late_ms = undefined;
    global.experiment_expected_hit_sound_enabled = undefined;
    global.experiment_expected_music_volume_percent = undefined;
    global.experiment_expected_effects_volume_percent = undefined;
    global.experiment_consent_confirmed = false;
    global.experiment_adult_confirmed = false;
    global.experiment_state_policy = "nao_informado";
    global.experiment_device_context_id = "";
    global.experiment_presentation_context_id = "";
    global.experiment_config_path = calibration_experiment_config_path();
    global.experiment_config_found = false;
    global.experiment_config_loaded = false;
    global.experiment_config_error = "";
    global.experiment_log_enabled = true;
}

/// @function calibration_experiment_read_text(path)
/// @description Le um arquivo texto pequeno de configuracao experimental.
/// @param {String} path Caminho relativo do arquivo.
/// @return {String|Undefined} Conteudo lido ou undefined em falha.
function calibration_experiment_read_text(path) {
    if (!file_exists(path)) {
        return undefined;
    }

    var file_id = file_text_open_read(path);
    if (file_id < 0) {
        return undefined;
    }

    var text = "";
    while (!file_text_eof(file_id)) {
        text += file_text_readln(file_id);
        if (!file_text_eof(file_id)) {
            text += "\n";
        }
    }

    file_text_close(file_id);
    return text;
}

/// @function calibration_experiment_read_value(source, key, fallback)
/// @description Le campos do JSON de experimento sem exigir todas as chaves.
/// @param {Struct} source Struct do JSON.
/// @param {String} key Chave desejada.
/// @param {Any} fallback Valor padrao.
/// @return {Any} Valor encontrado ou fallback.
function calibration_experiment_read_value(source, key, fallback) {
    if (is_struct(source) && struct_exists(source, key)) {
        return struct_get(source, key);
    }

    return fallback;
}

/// @function calibration_experiment_bool_value(value, fallback)
/// @description Normaliza booleanos vindos de JSON ou texto.
/// @param {Any} value Valor recebido.
/// @param {Bool} fallback Valor usado quando o campo esta ausente.
/// @return {Bool} Booleano normalizado.
function calibration_experiment_bool_value(value, fallback) {
    if (is_undefined(value)) {
        return fallback;
    }

    var text = string_lower(string(value));
    if (text == "true" || text == "1" || text == "sim" || text == "yes") {
        return true;
    }

    if (text == "false" || text == "0" || text == "nao" || text == "no") {
        return false;
    }

    return fallback;
}

/// @function calibration_experiment_load_config()
/// @description Carrega save/experiment_config.json para rotular sessoes sem criar UI extra para o pesquisador.
/// @return {Struct} Snapshot dos metadados apos o carregamento.
function calibration_experiment_load_config() {
    calibration_experiment_apply_default_metadata();

    var path = calibration_experiment_config_path();
    global.experiment_config_path = path;
    if (!file_exists(path)) {
        global.experiment_config_error = "arquivo_nao_encontrado";
        return calibration_experiment_metadata_snapshot();
    }

    global.experiment_config_found = true;
    var raw_text = calibration_experiment_read_text(path);
    if (is_undefined(raw_text) || string_length(raw_text) <= 0) {
        global.experiment_config_error = "arquivo_vazio_ou_ilegivel";
        return calibration_experiment_metadata_snapshot();
    }

    var config = undefined;
    try {
        config = json_parse(raw_text);
    } catch (exception) {
        global.experiment_config_error = "json_invalido: " + string(exception.message);
        show_debug_message("[experiment] Config JSON invalida: " + string(exception.message));
        return calibration_experiment_metadata_snapshot();
    }

    if (!is_struct(config)) {
        global.experiment_config_error = "json_raiz_nao_struct";
        return calibration_experiment_metadata_snapshot();
    }

    global.experiment_enabled = calibration_experiment_bool_value(calibration_experiment_read_value(config, "enabled", undefined), true);
    global.experiment_participant_id = string(calibration_experiment_read_value(config, "participant_id", calibration_experiment_read_value(config, "participante", global.experiment_participant_id)));
    global.experiment_session_id = string(calibration_experiment_read_value(config, "session_id", calibration_experiment_read_value(config, "sessao", global.experiment_session_id)));
    global.experiment_condition_id = string(calibration_experiment_read_value(config, "condition_id", calibration_experiment_read_value(config, "condicao", global.experiment_condition_id)));
    global.experiment_condition_label = string(calibration_experiment_read_value(config, "condition_label", calibration_experiment_read_value(config, "rotulo_condicao", global.experiment_condition_label)));
    global.experiment_condition_order = real(calibration_experiment_read_value(config, "condition_order", calibration_experiment_read_value(config, "ordem_condicao", global.experiment_condition_order)));
    global.experiment_run_index = real(calibration_experiment_read_value(config, "run_index", calibration_experiment_read_value(config, "rodada", global.experiment_run_index)));
    global.experiment_protocol = string(calibration_experiment_read_value(config, "protocol", calibration_experiment_read_value(config, "protocolo", global.experiment_protocol)));
    global.experiment_latency_condition = string(calibration_experiment_read_value(config, "latency_condition", calibration_experiment_read_value(config, "latencia_condicao", global.experiment_latency_condition)));
    global.experiment_chart_condition = string(calibration_experiment_read_value(config, "chart_condition", calibration_experiment_read_value(config, "chart_condicao", global.experiment_chart_condition)));
    global.experiment_operator_id = string(calibration_experiment_read_value(config, "operator_id", calibration_experiment_read_value(config, "pesquisador", global.experiment_operator_id)));
    global.experiment_notes = string(calibration_experiment_read_value(config, "notes", calibration_experiment_read_value(config, "observacoes", global.experiment_notes)));
    global.experiment_reset_state_before_condition = calibration_experiment_bool_value(calibration_experiment_read_value(config, "reset_state_before_condition", calibration_experiment_read_value(config, "reset_antes_condicao", undefined)), global.experiment_reset_state_before_condition);
    global.experiment_reset_applied = calibration_experiment_bool_value(calibration_experiment_read_value(config, "reset_applied", calibration_experiment_read_value(config, "reset_aplicado", undefined)), global.experiment_reset_applied);
    global.experiment_expected_calibration_method = string(calibration_experiment_read_value(config, "expected_calibration_method", calibration_experiment_read_value(config, "metodo_calibracao_esperado", global.experiment_expected_calibration_method)));
    global.experiment_expected_chart_id = string(calibration_experiment_read_value(config, "expected_chart_id", calibration_experiment_read_value(config, "chart_id_esperado", global.experiment_expected_chart_id)));
    global.experiment_expected_debug_audio_late_ms = calibration_experiment_read_value(config, "expected_debug_audio_late_ms", calibration_experiment_read_value(config, "latencia_artificial_esperada_ms", global.experiment_expected_debug_audio_late_ms));
    global.experiment_expected_hit_sound_enabled = calibration_experiment_read_value(config, "expected_hit_sound_enabled", calibration_experiment_read_value(config, "hit_sound_esperado", global.experiment_expected_hit_sound_enabled));
    global.experiment_expected_music_volume_percent = calibration_experiment_read_value(config, "expected_music_volume_percent", calibration_experiment_read_value(config, "volume_musica_esperado_percentual", global.experiment_expected_music_volume_percent));
    global.experiment_expected_effects_volume_percent = calibration_experiment_read_value(config, "expected_effects_volume_percent", calibration_experiment_read_value(config, "volume_efeitos_esperado_percentual", global.experiment_expected_effects_volume_percent));
    global.experiment_consent_confirmed = calibration_experiment_bool_value(calibration_experiment_read_value(config, "consent_confirmed", calibration_experiment_read_value(config, "consentimento_confirmado", undefined)), global.experiment_consent_confirmed);
    global.experiment_adult_confirmed = calibration_experiment_bool_value(calibration_experiment_read_value(config, "adult_confirmed", calibration_experiment_read_value(config, "maior_de_idade_confirmado", undefined)), global.experiment_adult_confirmed);
    global.experiment_state_policy = string(calibration_experiment_read_value(config, "state_policy", calibration_experiment_read_value(config, "politica_estado", global.experiment_state_policy)));
    global.experiment_device_context_id = string(calibration_experiment_read_value(config, "device_context_id", calibration_experiment_read_value(config, "contexto_dispositivo_id", global.experiment_device_context_id)));
    global.experiment_presentation_context_id = string(calibration_experiment_read_value(config, "presentation_context_id", calibration_experiment_read_value(config, "contexto_apresentacao_id", global.experiment_presentation_context_id)));
    global.experiment_log_enabled = calibration_experiment_bool_value(calibration_experiment_read_value(config, "log_enabled", undefined), global.experiment_log_enabled);
    global.experiment_config_loaded = true;
    global.experiment_config_error = "";

    return calibration_experiment_metadata_snapshot();
}

/// @function calibration_experiment_metadata_snapshot()
/// @description Copia os metadados experimentais para logs e relatorios sem acoplar ao estado mutavel.
/// @return {Struct} Snapshot dos metadados.
function calibration_experiment_metadata_snapshot() {
    var context_identity = calibration_get_context_identity_snapshot();
    return {
        enabled: variable_global_exists("experiment_enabled") && global.experiment_enabled,
        participant_id: variable_global_exists("experiment_participant_id") ? string(global.experiment_participant_id) : "sem_participante",
        session_id: variable_global_exists("experiment_session_id") ? string(global.experiment_session_id) : "sem_sessao",
        condition_id: variable_global_exists("experiment_condition_id") ? string(global.experiment_condition_id) : "sem_condicao",
        condition_label: variable_global_exists("experiment_condition_label") ? string(global.experiment_condition_label) : "",
        condition_order: variable_global_exists("experiment_condition_order") ? global.experiment_condition_order : 0,
        run_index: variable_global_exists("experiment_run_index") ? global.experiment_run_index : 0,
        protocol: variable_global_exists("experiment_protocol") ? string(global.experiment_protocol) : "nao_informado",
        latency_condition: variable_global_exists("experiment_latency_condition") ? string(global.experiment_latency_condition) : "",
        chart_condition: variable_global_exists("experiment_chart_condition") ? string(global.experiment_chart_condition) : "",
        operator_id: variable_global_exists("experiment_operator_id") ? string(global.experiment_operator_id) : "",
        notes: variable_global_exists("experiment_notes") ? string(global.experiment_notes) : "",
        reset_state_before_condition: variable_global_exists("experiment_reset_state_before_condition") && global.experiment_reset_state_before_condition,
        reset_applied: variable_global_exists("experiment_reset_applied") && global.experiment_reset_applied,
        expected_calibration_method: variable_global_exists("experiment_expected_calibration_method") ? string(global.experiment_expected_calibration_method) : "",
        expected_chart_id: variable_global_exists("experiment_expected_chart_id") ? string(global.experiment_expected_chart_id) : "",
        expected_debug_audio_late_ms: variable_global_exists("experiment_expected_debug_audio_late_ms") ? global.experiment_expected_debug_audio_late_ms : undefined,
        expected_hit_sound_enabled: variable_global_exists("experiment_expected_hit_sound_enabled") ? global.experiment_expected_hit_sound_enabled : undefined,
        expected_music_volume_percent: variable_global_exists("experiment_expected_music_volume_percent") ? global.experiment_expected_music_volume_percent : undefined,
        expected_effects_volume_percent: variable_global_exists("experiment_expected_effects_volume_percent") ? global.experiment_expected_effects_volume_percent : undefined,
        consent_confirmed: variable_global_exists("experiment_consent_confirmed") && global.experiment_consent_confirmed,
        adult_confirmed: variable_global_exists("experiment_adult_confirmed") && global.experiment_adult_confirmed,
        state_policy: variable_global_exists("experiment_state_policy") ? string(global.experiment_state_policy) : "nao_informado",
        player_context_id: context_identity.player_context_id,
        device_context_id: context_identity.device_context_id,
        presentation_context_id: context_identity.presentation_context_id,
        input_context_id: context_identity.input_context_id,
        timing_context_id: context_identity.timing_context_id,
        context_has_declared_device_id:
            context_identity.context_has_declared_device_id,
        context_has_declared_presentation_id:
            context_identity.context_has_declared_presentation_id,
        context_persistence_eligible:
            context_identity.context_persistence_eligible,
        context_identity_source: context_identity.context_identity_source,
        context_hardware_verified: context_identity.context_hardware_verified,
        calibration_context_contract_id:
            context_identity.calibration_context_contract_id,
        config_path: variable_global_exists("experiment_config_path") ? string(global.experiment_config_path) : calibration_experiment_config_path(),
        config_found: variable_global_exists("experiment_config_found") && global.experiment_config_found,
        config_loaded: variable_global_exists("experiment_config_loaded") && global.experiment_config_loaded,
        config_error: variable_global_exists("experiment_config_error") ? string(global.experiment_config_error) : "",
        log_enabled: variable_global_exists("experiment_log_enabled") ? global.experiment_log_enabled : true
    };
}

/// @function calibration_experiment_validate_preflight(calibration_method, chart_id, chart_file, debug_was_requested, bot_was_requested)
/// @description Valida o manifesto da condicao antes de permitir aprendizado automatico em coleta experimental.
/// @param {String} calibration_method Metodo efetivamente ativo.
/// @param {String} chart_id Fingerprint do chart carregado.
/// @param {String} chart_file Caminho do chart carregado.
/// @param {Bool} debug_was_requested Indica se o HUD de debug precisou ser bloqueado.
/// @param {Bool} bot_was_requested Indica se o bot precisou ser bloqueado.
/// @return {Struct} Resultado serializavel com erros e avisos.
function calibration_experiment_validate_preflight(calibration_method, chart_id, chart_file, debug_was_requested, bot_was_requested) {
    var metadata = calibration_experiment_metadata_snapshot();
    var errors = [];
    var warnings = [];
    var actual_latency_ms = variable_global_exists("debug_audio_late_ms") ? global.debug_audio_late_ms : 0;
    var actual_hit_sound_enabled = variable_global_exists("hit_sound_enabled") && global.hit_sound_enabled;
    var actual_music_volume_percent = round(clamp(variable_global_exists("music_volume") ? global.music_volume : 1, 0, 1) * 100);
    var actual_effects_volume_percent = round(clamp(variable_global_exists("effects_volume") ? global.effects_volume : 1, 0, 1) * 100);
    var actual_offsets_are_neutral =
        abs(variable_global_exists("player_offset") ? global.player_offset : 0) <= 0.001 &&
        abs(variable_global_exists("offset_global_jogador") ? global.offset_global_jogador : 0) <= 0.001 &&
        abs(variable_global_exists("offset_auto_musica") ? global.offset_auto_musica : 0) <= 0.001 &&
        abs(variable_global_exists("offset_perfil") ? global.offset_perfil : 0) <= 0.001;
    var actual_profiles_are_empty =
        !variable_global_exists("offset_profiles") ||
        !is_array(global.offset_profiles) ||
        array_length(global.offset_profiles) == 0;
    var reset_state_verified = actual_offsets_are_neutral && actual_profiles_are_empty;

    if (!metadata.enabled) {
        return {
            applicable: false,
            passed: true,
            errors: errors,
            warnings: warnings,
            actual_calibration_method: calibration_method,
            actual_chart_id: chart_id,
            actual_chart_file: chart_file,
            actual_debug_audio_late_ms: actual_latency_ms,
            debug_locked_off: false,
            bot_locked_off: false
        };
    }

    if (!metadata.config_loaded) {
        array_push(errors, "config_experimental_nao_carregada");
    }
    if (metadata.participant_id == "" || metadata.participant_id == "sem_participante") {
        array_push(errors, "participant_id_ausente");
    }
    if (metadata.session_id == "" || metadata.session_id == "sem_sessao") {
        array_push(errors, "session_id_ausente");
    }
    if (metadata.condition_id == "" || metadata.condition_id == "sem_condicao") {
        array_push(errors, "condition_id_ausente");
    }
    if (!metadata.consent_confirmed) {
        array_push(errors, "consentimento_nao_confirmado");
    }
    if (!metadata.adult_confirmed) {
        array_push(errors, "maioridade_nao_confirmada");
    }
    if (string_length(metadata.device_context_id) <= 0) {
        array_push(errors, "device_context_id_ausente");
    }
    if (string_length(metadata.presentation_context_id) <= 0) {
        array_push(errors, "presentation_context_id_ausente");
    }

    if (string_length(metadata.expected_calibration_method) <= 0) {
        array_push(errors, "metodo_esperado_ausente");
    } else if (metadata.expected_calibration_method != calibration_method) {
        array_push(errors, "metodo_ativo_diverge_do_manifesto");
    }

    if (string_length(metadata.expected_chart_id) <= 0) {
        array_push(errors, "chart_id_esperado_ausente");
    } else if (metadata.expected_chart_id != chart_id) {
        array_push(errors, "chart_id_diverge_do_manifesto");
    }

    if (is_undefined(metadata.expected_debug_audio_late_ms)) {
        array_push(errors, "latencia_artificial_esperada_ausente");
    } else if (abs(real(metadata.expected_debug_audio_late_ms) - actual_latency_ms) > 0.001) {
        array_push(errors, "latencia_artificial_diverge_do_manifesto");
    }
    if (is_undefined(metadata.expected_hit_sound_enabled)) {
        array_push(errors, "hit_sound_esperado_ausente");
    } else if (calibration_experiment_bool_value(metadata.expected_hit_sound_enabled, false) != actual_hit_sound_enabled) {
        array_push(errors, "hit_sound_diverge_do_manifesto");
    }
    if (is_undefined(metadata.expected_music_volume_percent)) {
        array_push(errors, "volume_musica_esperado_ausente");
    } else if (abs(real(metadata.expected_music_volume_percent) - actual_music_volume_percent) > 0.001) {
        array_push(errors, "volume_musica_diverge_do_manifesto");
    }
    if (is_undefined(metadata.expected_effects_volume_percent)) {
        array_push(errors, "volume_efeitos_esperado_ausente");
    } else if (abs(real(metadata.expected_effects_volume_percent) - actual_effects_volume_percent) > 0.001) {
        array_push(errors, "volume_efeitos_diverge_do_manifesto");
    }

    if (metadata.reset_state_before_condition && !reset_state_verified) {
        array_push(errors, "reset_solicitado_mas_estado_real_nao_esta_neutro");
    }
    if (metadata.reset_state_before_condition && !metadata.reset_applied) {
        array_push(warnings, "reset_nao_atestado_no_manifesto_mas_estado_real_esta_neutro");
    }
    if (debug_was_requested) {
        array_push(warnings, "hud_debug_foi_bloqueado_para_coleta");
    }
    if (bot_was_requested) {
        array_push(warnings, "bot_humano_foi_bloqueado_para_coleta");
    }

    return {
        applicable: true,
        passed: array_length(errors) == 0,
        errors: errors,
        warnings: warnings,
        actual_calibration_method: calibration_method,
        expected_calibration_method: metadata.expected_calibration_method,
        actual_chart_id: chart_id,
        expected_chart_id: metadata.expected_chart_id,
        actual_chart_file: chart_file,
        actual_debug_audio_late_ms: actual_latency_ms,
        expected_debug_audio_late_ms: metadata.expected_debug_audio_late_ms,
        actual_hit_sound_enabled: actual_hit_sound_enabled,
        expected_hit_sound_enabled: metadata.expected_hit_sound_enabled,
        actual_music_volume_percent: actual_music_volume_percent,
        expected_music_volume_percent: metadata.expected_music_volume_percent,
        actual_effects_volume_percent: actual_effects_volume_percent,
        expected_effects_volume_percent: metadata.expected_effects_volume_percent,
        reset_requested: metadata.reset_state_before_condition,
        reset_attested_in_manifest: metadata.reset_applied,
        reset_state_verified: reset_state_verified,
        actual_offsets_are_neutral: actual_offsets_are_neutral,
        actual_profiles_are_empty: actual_profiles_are_empty,
        consent_confirmed: metadata.consent_confirmed,
        adult_confirmed: metadata.adult_confirmed,
        device_context_id: metadata.device_context_id,
        presentation_context_id: metadata.presentation_context_id,
        context_persistence_eligible:
            metadata.context_persistence_eligible,
        calibration_context_contract_id: metadata.calibration_context_contract_id,
        debug_locked_off: debug_was_requested,
        bot_locked_off: bot_was_requested
    };
}

/// @function calibration_experiment_log_flush()
/// @description Serializa e grava o buffer JSONL somente nas fronteiras da partida.
/// @return {Bool} true quando nao ha dados pendentes ou a gravacao foi concluida.
function calibration_experiment_log_flush() {
    if (!variable_global_exists("experiment_log_buffer") || !is_array(global.experiment_log_buffer) || array_length(global.experiment_log_buffer) <= 0) {
        return true;
    }

    // Converte os structs depois da janela de inputs. Alem de evitar I/O no
    // gameplay, isso impede que json_stringify e suas alocacoes provoquem GC
    // exatamente no Step em que uma entrada e julgada.
    var serialized_lines = [];
    try {
        for (var serialize_i = 0; serialize_i < array_length(global.experiment_log_buffer); serialize_i++) {
            var buffered_event = global.experiment_log_buffer[serialize_i];
            array_push(
                serialized_lines,
                is_string(buffered_event)
                    ? buffered_event
                    : json_stringify(buffered_event, false)
            );
        }
    } catch (exception) {
        show_debug_message(
            "[experiment] Falha ao serializar log na fronteira: " +
            string(exception)
        );
        return false;
    }

    var path = calibration_experiment_log_path();
    var dir_path = filename_path(path);
    if (string_length(dir_path) > 0 && !directory_exists(dir_path)) {
        directory_create(dir_path);
    }

    var file_id = file_text_open_append(path);
    if (file_id < 0) {
        show_debug_message("[experiment] Falha ao abrir log: " + string(path));
        return false;
    }

    for (var line_i = 0; line_i < array_length(serialized_lines); line_i++) {
        file_text_write_string(file_id, serialized_lines[line_i]);
        file_text_writeln(file_id);
    }

    var close_ok = file_text_close(file_id);
    if (!close_ok) {
        show_debug_message("[experiment] Falha ao fechar log: " + string(path));
        return false;
    }

    global.experiment_log_buffer = [];
    return true;
}

/// @function calibration_experiment_log_write(event_name, payload)
/// @description Acrescenta um evento JSONL para reconstituir julgamentos e decisoes de calibracao.
/// @param {String} event_name Nome do evento.
/// @param {Struct} payload Dados do evento.
/// @return {Bool} true quando o evento ficou em memoria ou a fronteira foi descarregada.
function calibration_experiment_log_write(event_name, payload) {
    if (variable_global_exists("experiment_log_enabled") && !global.experiment_log_enabled) {
        return true;
    }

    if (!is_struct(payload)) {
        payload = {};
    }

    // A identidade nasce em match_start e e anexada a todas as linhas. Isso
    // torna cada evento autocontido mesmo quando o JSONL e separado da pasta.
    if (event_name == "match_start") {
        global.experiment_log_match_identity_snapshot = {
            run_id: struct_exists(payload, "run_id")
                ? string(payload.run_id)
                : "",
            case_id: struct_exists(payload, "case_id")
                ? string(payload.case_id)
                : "",
            match_runtime_id: struct_exists(payload, "match_runtime_id")
                ? string(payload.match_runtime_id)
                : ""
        };
    }
    if (
        variable_global_exists("experiment_log_match_identity_snapshot") &&
        is_struct(global.experiment_log_match_identity_snapshot)
    ) {
        var match_identity =
            global.experiment_log_match_identity_snapshot;
        payload.run_id = match_identity.run_id;
        payload.case_id = match_identity.case_id;
        payload.match_runtime_id = match_identity.match_runtime_id;
    }

    // O contexto experimental e imutavel durante a partida. Reutilizar um
    // unico snapshot evita dezenas de structs e strings redundantes por input.
    if (
        event_name == "match_start" ||
        !variable_global_exists("experiment_log_metadata_snapshot") ||
        !is_struct(global.experiment_log_metadata_snapshot)
    ) {
        global.experiment_log_metadata_snapshot =
            calibration_experiment_metadata_snapshot();
    }
    if (!struct_exists(payload, "experiment")) {
        payload.experiment = global.experiment_log_metadata_snapshot;
    }

    payload.schema_version = 4;
    payload.event = event_name;
    payload.logged_at = date_datetime_string(date_current_datetime());

    if (!variable_global_exists("experiment_log_buffer") || !is_array(global.experiment_log_buffer)) {
        global.experiment_log_buffer = [];
    }

    // O struct literal pertence exclusivamente a este evento. Mantemos a
    // referencia em memoria e adiamos a serializacao para a fronteira.
    array_push(global.experiment_log_buffer, payload);

    // Nunca serialize nem grave durante a janela de inputs. Match start ocorre
    // antes do primeiro input; end/abort descarregam todo o lote apos a coleta.
    var boundary_event = event_name == "match_start" || event_name == "match_end" || event_name == "match_abort";
    if (boundary_event) {
        var flush_ok = calibration_experiment_log_flush();
        if (
            flush_ok &&
            (event_name == "match_end" || event_name == "match_abort")
        ) {
            global.experiment_log_metadata_snapshot = undefined;
            global.experiment_log_match_identity_snapshot = undefined;
        }
        return flush_ok;
    }

    return true;
}
#endregion

#region Relatorios De Partida
/// @function match_report_get_dir_path()
/// @description Retorna a pasta sandboxed onde cada partida grava um relatorio proprio.
/// @return {String} Caminho relativo dentro do save do jogo.
function match_report_get_dir_path() {
    return "save/relatorios/";
}

/// @function match_report_bool_text(value)
/// @description Converte flags para o texto usado no relatorio.
/// @param {Bool} value Valor booleano.
/// @return {String} "Sim" ou "Nao".
function match_report_bool_text(value) {
    return value ? "Sim" : "Nao";
}

/// @function match_report_read(source, key, [fallback])
/// @description Le um campo de struct sem gerar erro quando o campo nao existe.
/// @param {Struct} source Struct de origem.
/// @param {String} key Nome do campo.
/// @param {Any} [fallback] Valor de fallback.
/// @return {Any} Valor encontrado ou fallback.
function match_report_read(source, key, fallback = undefined) {
    if (is_struct(source) && struct_exists(source, key)) {
        return struct_get(source, key);
    }

    return fallback;
}

/// @function match_report_read_struct(source, key)
/// @description Le um sub-bloco do contexto garantindo retorno em formato struct.
/// @param {Struct} source Struct de origem.
/// @param {String} key Nome do campo.
/// @return {Struct} Struct encontrada ou struct vazia.
function match_report_read_struct(source, key) {
    var value = match_report_read(source, key, {});
    return is_struct(value) ? value : {};
}

/// @function match_report_number_text(value, [suffix], [decimals])
/// @description Formata numeros do relatorio com fallback legivel.
/// @param {Real|Undefined} value Numero ou undefined.
/// @param {String} [suffix] Sufixo textual.
/// @param {Real} [decimals] Casas decimais.
/// @return {String} Texto formatado.
function match_report_number_text(value, suffix = "", decimals = 2) {
    if (is_undefined(value)) {
        return "indisponivel";
    }

    return string_format(value, 0, decimals) + string(suffix);
}

/// @function match_report_array_text(values, [decimals])
/// @description Serializa arrays numericos pequenos usados por amostras de calibracao.
/// @param {Array<Real>} values Valores a listar.
/// @param {Real} [decimals] Casas decimais.
/// @return {String} Lista textual.
function match_report_array_text(values, decimals = 2) {
    if (!is_array(values)) {
        return "[]";
    }

    var text = "[";
    for (var i = 0; i < array_length(values); i++) {
        if (i > 0) {
            text += ", ";
        }

        var value = values[i];
        text += is_undefined(value) ? "undefined" : string_format(value, 0, decimals);
    }

    return text + "]";
}

/// @function match_report_calculate_timing_stats(samples)
/// @description Calcula metricas prontas de timing a partir dos erros brutos da partida.
/// @param {Array<Real>} samples Erros assinados em milissegundos.
/// @return {Struct} Estatisticas agregadas.
function match_report_calculate_timing_stats(samples) {
    var count = is_array(samples) ? array_length(samples) : 0;
    if (count <= 0) {
        return {
            sample_count: 0,
            signed_mean_ms: undefined,
            signed_median_ms: undefined,
            absolute_mean_ms: undefined,
            absolute_median_ms: undefined,
            standard_deviation_ms: undefined,
            signed_mad_ms: undefined,
            robust_sigma_ms: undefined,
            j_general_ms: undefined,
            jitter_ms: undefined
        };
    }

    var signed_sum = 0;
    var absolute_sum = 0;
    var absolute_values = array_create(count, 0);

    for (var i = 0; i < count; i++) {
        var value = samples[i];
        signed_sum += value;
        absolute_sum += abs(value);
        absolute_values[i] = abs(value);
    }

    var signed_mean = signed_sum / count;
    var signed_median = median_array(samples);
    var absolute_mean = absolute_sum / count;
    var absolute_median = median_array(absolute_values);
    var variance_sum = 0;
    var signed_deviations = array_create(count, 0);
    var j_general_sum = 0;

    for (var j = 0; j < count; j++) {
        var sample = samples[j];
        var deviation = sample - signed_mean;
        variance_sum += deviation * deviation;
        signed_deviations[j] = abs(sample - signed_median);
        j_general_sum += abs(abs(sample) - absolute_median);
    }

    var signed_mad = median_array(signed_deviations);

    return {
        sample_count: count,
        signed_mean_ms: signed_mean,
        signed_median_ms: signed_median,
        absolute_mean_ms: absolute_mean,
        absolute_median_ms: absolute_median,
        standard_deviation_ms: sqrt(variance_sum / count),
        signed_mad_ms: signed_mad,
        robust_sigma_ms: signed_mad * 1.4826,
        j_general_ms: j_general_sum / count,
        // Campo legado: agora representa a dispersao assinada robusta.
        jitter_ms: signed_mad
    };
}

/// @function calibration_wilson_interval(success_count, total_count, [z])
/// @description Calcula limites de Wilson para uma proporcao binomial observada.
/// @return {Struct} Limites em [0, 1]; diagnostico, nao prova de independencia temporal.
function calibration_wilson_interval(success_count, total_count, z = 1.96) {
    var n = max(0, total_count);
    if (n <= 0) {
        return {
            valid: false,
            proportion: undefined,
            lower: undefined,
            upper: undefined,
            z: z
        };
    }

    var p = clamp(success_count / n, 0, 1);
    var z_squared = z * z;
    var denominator = 1 + (z_squared / n);
    var center = (p + (z_squared / (2 * n))) / denominator;
    var half_width =
        (z / denominator) *
        sqrt(
            (p * (1 - p) / n) +
            (z_squared / (4 * n * n))
        );
    return {
        valid: true,
        proportion: p,
        lower: max(0, center - half_width),
        upper: min(1, center + half_width),
        z: z
    };
}

/// @function match_report_append_section(lines, title)
/// @description Adiciona um titulo de secao preservando leitura em TXT simples.
/// @param {Array<String>} lines Buffer de linhas.
/// @param {String} title Titulo da secao.
function match_report_append_section(lines, title) {
    if (array_length(lines) > 0) {
        array_push(lines, "");
    }

    array_push(lines, "== " + string(title) + " ==");
}

/// @function match_report_append_line(lines, label, value)
/// @description Adiciona uma linha chave/valor ao relatorio.
/// @param {Array<String>} lines Buffer de linhas.
/// @param {String} label Rotulo.
/// @param {String} value Valor ja formatado.
function match_report_append_line(lines, label, value) {
    array_push(lines, string(label) + ": " + string(value));
}

/// @function match_report_lines_to_text(lines)
/// @description Converte o buffer de linhas em conteudo final do arquivo.
/// @param {Array<String>} lines Linhas do relatorio.
/// @return {String} Texto com quebras de linha.
function match_report_lines_to_text(lines) {
    var text = "";

    for (var i = 0; i < array_length(lines); i++) {
        text += string(lines[i]);

        if (i < array_length(lines) - 1) {
            text += "\n";
        }
    }

    return text;
}

/// @function match_report_get_last_fix_offset_snapshot()
/// @description Copia o resumo persistido sobre fix offset aplicado na partida anterior.
/// @return {Struct} Snapshot de uso anterior de fix offset.
function match_report_get_last_fix_offset_snapshot() {
    return {
        used: variable_global_exists("match_report_last_fix_offset_used") && global.match_report_last_fix_offset_used,
        report_id: variable_global_exists("match_report_last_fix_offset_report_id") ? string(global.match_report_last_fix_offset_report_id) : "",
        before_ms: variable_global_exists("match_report_last_fix_offset_before_ms") ? global.match_report_last_fix_offset_before_ms : 0,
        after_ms: variable_global_exists("match_report_last_fix_offset_after_ms") ? global.match_report_last_fix_offset_after_ms : 0,
        delta_ms: variable_global_exists("match_report_last_fix_offset_delta_ms") ? global.match_report_last_fix_offset_delta_ms : 0,
        average_diff_ms: variable_global_exists("match_report_last_fix_offset_average_diff_ms") ? global.match_report_last_fix_offset_average_diff_ms : 0,
        sample_count: variable_global_exists("match_report_last_fix_offset_sample_count") ? global.match_report_last_fix_offset_sample_count : 0
    };
}

/// @function match_report_mark_completed_without_fix(report_id)
/// @description Marca a partida encerrada como sem fix offset aplicado ate o momento.
/// @param {String} report_id Identificador do relatorio da partida atual.
function match_report_mark_completed_without_fix(report_id) {
    global.match_report_last_fix_offset_used = false;
    global.match_report_last_fix_offset_report_id = string(report_id);
    global.match_report_last_fix_offset_before_ms = 0;
    global.match_report_last_fix_offset_after_ms = 0;
    global.match_report_last_fix_offset_delta_ms = 0;
    global.match_report_last_fix_offset_average_diff_ms = 0;
    global.match_report_last_fix_offset_sample_count = 0;
    options_save_settings();
}

/// @function match_report_record_manual_offset_adjustment()
/// @description Conta ajustes manuais de offset quando relatorios estao ativos.
function match_report_record_manual_offset_adjustment() {
    if (!variable_global_exists("match_report_enabled") || !global.match_report_enabled) {
        return;
    }

    global.match_report_manual_adjustments_since_report = (variable_global_exists("match_report_manual_adjustments_since_report") ? global.match_report_manual_adjustments_since_report : 0) + 1;
    global.match_report_total_manual_adjustments = (variable_global_exists("match_report_total_manual_adjustments") ? global.match_report_total_manual_adjustments : 0) + 1;
    options_save_settings();
}

/// @function match_report_record_tap_test_run()
/// @description Conta execucoes ou repeticoes do tap test quando relatorios estao ativos.
function match_report_record_tap_test_run() {
    if (!variable_global_exists("match_report_enabled") || !global.match_report_enabled) {
        return;
    }

    global.match_report_tap_tests_since_report = (variable_global_exists("match_report_tap_tests_since_report") ? global.match_report_tap_tests_since_report : 0) + 1;
    global.match_report_total_tap_tests = (variable_global_exists("match_report_total_tap_tests") ? global.match_report_total_tap_tests : 0) + 1;
    options_save_settings();
}

/// @function match_report_record_fix_offset_application()
/// @description Conta confirmacoes de fix offset e a tentativa em que ocorreram.
function match_report_record_fix_offset_application() {
    if (!variable_global_exists("match_report_enabled") || !global.match_report_enabled) {
        return;
    }

    global.match_report_fix_offsets_since_report = (variable_global_exists("match_report_fix_offsets_since_report") ? global.match_report_fix_offsets_since_report : 0) + 1;
    global.match_report_total_fix_offsets = (variable_global_exists("match_report_total_fix_offsets") ? global.match_report_total_fix_offsets : 0) + 1;
    global.match_report_last_fix_offset_attempt_index = variable_global_exists("match_report_attempt_index") ? global.match_report_attempt_index : 0;
    options_save_settings();
}

/// @function match_report_clear_interventions_since_report()
/// @description Zera contadores de intervencao consumidos pelo TXT atual.
function match_report_clear_interventions_since_report() {
    global.match_report_manual_adjustments_since_report = 0;
    global.match_report_tap_tests_since_report = 0;
    global.match_report_fix_offsets_since_report = 0;
    options_save_settings();
}

/// @function match_report_mark_fix_offset_used(report_id, before_ms, after_ms, average_diff_ms, sample_count)
/// @description Atualiza o resumo persistido quando o jogador confirma o fix offset da tela final.
/// @param {String} report_id Identificador do relatorio da partida que gerou o ajuste.
/// @param {Real} before_ms Offset antes da aplicacao.
/// @param {Real} after_ms Offset depois da aplicacao.
/// @param {Real|Undefined} average_diff_ms Media das amostras usadas.
/// @param {Real} sample_count Quantidade de amostras usadas.
function match_report_mark_fix_offset_used(report_id, before_ms, after_ms, average_diff_ms, sample_count) {
    global.match_report_last_fix_offset_used = true;
    global.match_report_last_fix_offset_report_id = string(report_id);
    global.match_report_last_fix_offset_before_ms = before_ms;
    global.match_report_last_fix_offset_after_ms = after_ms;
    global.match_report_last_fix_offset_delta_ms = after_ms - before_ms;
    global.match_report_last_fix_offset_average_diff_ms = is_undefined(average_diff_ms) ? 0 : average_diff_ms;
    global.match_report_last_fix_offset_sample_count = sample_count;
    match_report_record_fix_offset_application();
    options_save_settings();
}

/// @function match_report_write_text_to_path(report_path, report_text)
/// @description Atualiza o arquivo da partida atual quando uma intervencao acontece depois da tela de resultado.
/// @param {String} report_path Caminho do TXT atual.
/// @param {String} report_text Conteudo atualizado.
/// @return {Bool} true se a escrita terminou sem erro.
function match_report_write_text_to_path(report_path, report_text) {
    if (string_length(string(report_path)) <= 0) {
        return false;
    }

    var file_id = file_text_open_write(report_path);
    if (file_id < 0) {
        return false;
    }

    file_text_write_string(file_id, string(report_text));
    file_text_writeln(file_id);
    return file_text_close(file_id);
}

/// @function match_report_build_text(context)
/// @description Monta o TXT completo de uma partida a partir de um contexto explicito.
/// @param {Struct} context Dados consolidados da partida.
/// @return {String} Conteudo final do relatorio.
function match_report_build_text(context) {
    var lines = [];
    var result = match_report_read_struct(context, "result");
    var settings = match_report_read_struct(context, "settings");
    var judgement = match_report_read_struct(context, "judgement");
    var manual_judgement = match_report_read_struct(context, "manual_judgement");
    var auto_data = match_report_read_struct(context, "auto_calibration");
    var holdout_validation = match_report_read_struct(auto_data, "holdout_validation");
    var density = match_report_read_struct(auto_data, "density");
    var confidence = match_report_read_struct(auto_data, "last_confidence");
    var coarse_result = match_report_read_struct(auto_data, "last_coarse_result");
    var profile = match_report_read_struct(context, "profile_monitor");
    var fix_data = match_report_read_struct(context, "fix_offset");
    var human_bot = match_report_read_struct(context, "human_bot");
    var previous_fix = match_report_read_struct(context, "previous_fix_offset");
    var timing_stats = match_report_read_struct(context, "timing_stats");
    var fixed_timing_stats = match_report_read_struct(context, "fixed_reference_timing_stats");
    var holdout_timing_stats = match_report_read_struct(context, "holdout_timing_stats");
    var holdout_fixed_timing_stats = match_report_read_struct(context, "holdout_fixed_reference_timing_stats");
    var primary_evaluation = match_report_read_struct(context, "primary_evaluation");
    var holdout_snapshot = match_report_read_struct(context, "holdout_snapshot");
    var interventions = match_report_read_struct(context, "interventions");
    var experiment = match_report_read_struct(context, "experiment");
    var experiment_preflight = match_report_read_struct(context, "experiment_preflight");
    var initial_state = match_report_read_struct(context, "initial_state");
    var final_state = match_report_read_struct(context, "final_state");
    var chart_contract = match_report_read_struct(context, "chart_contract");

    match_report_append_section(lines, "Relatorio da partida");
    match_report_append_line(lines, "Gerado em", match_report_read(context, "generated_at", date_datetime_string(date_current_datetime())));
    match_report_append_line(lines, "Chart", match_report_read(context, "chart_file", ""));
    match_report_append_line(lines, "Chart ID", match_report_read(context, "chart_id", ""));
    match_report_append_line(lines, "BPM", match_report_number_text(match_report_read(context, "chart_bpm", undefined), "", 2));
    match_report_append_line(lines, "Lanes", match_report_number_text(match_report_read(context, "lane_count", undefined), "", 0));
    match_report_append_line(lines, "Total de notas", match_report_number_text(match_report_read(context, "total_notes", undefined), "", 0));
    match_report_append_line(lines, "Tempo final da musica", match_report_number_text(match_report_read(context, "song_time_ms", undefined), " ms", 2));

    match_report_append_section(lines, "Contrato do chart");
    match_report_append_line(lines, "Valido", match_report_bool_text(match_report_read(chart_contract, "valid", false)));
    match_report_append_line(lines, "Erros", json_stringify(match_report_read(chart_contract, "errors", []), false));
    match_report_append_line(lines, "Notas com formato invalido", match_report_number_text(match_report_read(chart_contract, "invalid_note_shape_count", 0), "", 0));
    match_report_append_line(lines, "Lanes invalidas", match_report_number_text(match_report_read(chart_contract, "invalid_lane_count", 0), "", 0));
    match_report_append_line(lines, "Tempos invalidos", match_report_number_text(match_report_read(chart_contract, "invalid_time_count", 0), "", 0));
    match_report_append_line(lines, "Notas apos limite seguro do audio", match_report_number_text(match_report_read(chart_contract, "note_past_audio_count", 0), "", 0));
    match_report_append_line(lines, "Duplicatas na mesma lane/onset", match_report_number_text(match_report_read(chart_contract, "duplicate_lane_onset_count", 0), "", 0));
    match_report_append_line(lines, "Duracao do audio", match_report_number_text(match_report_read(chart_contract, "audio_length_ms", undefined), " ms", 0));
    match_report_append_line(lines, "Ultimo tempo seguro de nota", match_report_number_text(match_report_read(chart_contract, "latest_safe_note_time_ms", undefined), " ms", 0));

    match_report_append_section(lines, "Experimento");
    match_report_append_line(lines, "Modo experimental", match_report_bool_text(match_report_read(experiment, "enabled", false)));
    match_report_append_line(lines, "Participante", match_report_read(experiment, "participant_id", "sem_participante"));
    match_report_append_line(lines, "Sessao", match_report_read(experiment, "session_id", "sem_sessao"));
    match_report_append_line(lines, "Condicao", match_report_read(experiment, "condition_id", "sem_condicao"));
    match_report_append_line(lines, "Rotulo da condicao", match_report_read(experiment, "condition_label", ""));
    match_report_append_line(lines, "Ordem da condicao", match_report_number_text(match_report_read(experiment, "condition_order", 0), "", 0));
    match_report_append_line(lines, "Rodada", match_report_number_text(match_report_read(experiment, "run_index", 0), "", 0));
    match_report_append_line(lines, "Protocolo", match_report_read(experiment, "protocol", "nao_informado"));
    match_report_append_line(lines, "Condicao de latencia", match_report_read(experiment, "latency_condition", ""));
    match_report_append_line(lines, "Condicao de chart", match_report_read(experiment, "chart_condition", ""));
    match_report_append_line(lines, "Pesquisador", match_report_read(experiment, "operator_id", ""));
    match_report_append_line(lines, "Reset solicitado antes da condicao", match_report_bool_text(match_report_read(experiment, "reset_state_before_condition", false)));
    match_report_append_line(lines, "Reset atestado no manifesto", match_report_bool_text(match_report_read(experiment, "reset_applied", false)));
    match_report_append_line(lines, "Consentimento confirmado", match_report_bool_text(match_report_read(experiment, "consent_confirmed", false)));
    match_report_append_line(lines, "Maioridade confirmada", match_report_bool_text(match_report_read(experiment, "adult_confirmed", false)));
    match_report_append_line(lines, "Metodo esperado", match_report_read(experiment, "expected_calibration_method", ""));
    match_report_append_line(lines, "Chart ID esperado", match_report_read(experiment, "expected_chart_id", ""));
    match_report_append_line(lines, "Latencia artificial esperada", match_report_number_text(match_report_read(experiment, "expected_debug_audio_late_ms", undefined), " ms", 0));
    match_report_append_line(lines, "Hit sound esperado", match_report_bool_text(match_report_read(experiment, "expected_hit_sound_enabled", false)));
    match_report_append_line(lines, "Volume de musica esperado", match_report_number_text(match_report_read(experiment, "expected_music_volume_percent", undefined), "%", 0));
    match_report_append_line(lines, "Volume de efeitos esperado", match_report_number_text(match_report_read(experiment, "expected_effects_volume_percent", undefined), "%", 0));
    match_report_append_line(lines, "Politica de estado", match_report_read(experiment, "state_policy", "nao_informado"));
    match_report_append_line(lines, "Contexto declarado da saida", match_report_read(experiment, "device_context_id", ""));
    match_report_append_line(lines, "Contexto declarado da apresentacao", match_report_read(experiment, "presentation_context_id", ""));
    match_report_append_line(lines, "Contexto elegivel para persistencia Auto", match_report_bool_text(match_report_read(experiment, "context_persistence_eligible", false)));
    match_report_append_line(lines, "Contrato de contexto da calibracao", match_report_read(experiment, "calibration_context_contract_id", ""));
    match_report_append_line(lines, "Config experimental", match_report_read(experiment, "config_path", calibration_experiment_config_path()));
    match_report_append_line(lines, "Config carregada", match_report_bool_text(match_report_read(experiment, "config_loaded", false)));
    match_report_append_line(lines, "Erro da config", match_report_read(experiment, "config_error", ""));
    match_report_append_line(lines, "Observacoes", match_report_read(experiment, "notes", ""));
    match_report_append_line(lines, "Preflight aplicavel", match_report_bool_text(match_report_read(experiment_preflight, "applicable", false)));
    match_report_append_line(lines, "Preflight aprovado", match_report_bool_text(match_report_read(experiment_preflight, "passed", true)));
    match_report_append_line(lines, "Erros de preflight", json_stringify(match_report_read(experiment_preflight, "errors", []), false));
    match_report_append_line(lines, "Avisos de preflight", json_stringify(match_report_read(experiment_preflight, "warnings", []), false));
    match_report_append_line(lines, "Metodo efetivo no preflight", match_report_read(experiment_preflight, "actual_calibration_method", ""));
    match_report_append_line(lines, "Chart ID efetivo no preflight", match_report_read(experiment_preflight, "actual_chart_id", ""));
    match_report_append_line(lines, "Latencia artificial efetiva", match_report_number_text(match_report_read(experiment_preflight, "actual_debug_audio_late_ms", undefined), " ms", 0));
    match_report_append_line(lines, "Hit sound efetivo", match_report_bool_text(match_report_read(experiment_preflight, "actual_hit_sound_enabled", false)));
    match_report_append_line(lines, "Volume de musica efetivo", match_report_number_text(match_report_read(experiment_preflight, "actual_music_volume_percent", undefined), "%", 0));
    match_report_append_line(lines, "Volume de efeitos efetivo", match_report_number_text(match_report_read(experiment_preflight, "actual_effects_volume_percent", undefined), "%", 0));
    match_report_append_line(lines, "Reset verificado no estado real", match_report_bool_text(match_report_read(experiment_preflight, "reset_state_verified", false)));

    match_report_append_section(lines, "Resultado");
    match_report_append_line(lines, "Musica completa", match_report_bool_text(!match_report_read(result, "failed", false)));
    match_report_append_line(lines, "Falhou", match_report_bool_text(match_report_read(result, "failed", false)));
    match_report_append_line(lines, "Rank", match_report_read(result, "rank", ""));
    match_report_append_line(lines, "Accuracy", match_report_number_text(match_report_read(result, "accuracy_percent", undefined), "%", 2));
    match_report_append_line(lines, "Score", match_report_number_text(match_report_read(result, "score", undefined), "", 0));
    match_report_append_line(lines, "Vida final", match_report_number_text(match_report_read(result, "life_percent", undefined), "%", 2));

    match_report_append_section(lines, "Julgamentos");
    match_report_append_line(lines, "Perfect", match_report_number_text(match_report_read(judgement, "Perfect", 0), "", 0));
    match_report_append_line(lines, "Great", match_report_number_text(match_report_read(judgement, "Great", 0), "", 0));
    match_report_append_line(lines, "Bad", match_report_number_text(match_report_read(judgement, "Bad", 0), "", 0));
    match_report_append_line(lines, "Miss", match_report_number_text(match_report_read(judgement, "Miss", 0), "", 0));
    match_report_append_line(lines, "Perfect manual", match_report_number_text(match_report_read(manual_judgement, "Perfect", 0), "", 0));
    match_report_append_line(lines, "Great manual", match_report_number_text(match_report_read(manual_judgement, "Great", 0), "", 0));
    match_report_append_line(lines, "Bad manual", match_report_number_text(match_report_read(manual_judgement, "Bad", 0), "", 0));
    match_report_append_line(lines, "Miss por input manual", match_report_number_text(match_report_read(manual_judgement, "Miss_by_input", 0), "", 0));
    match_report_append_line(lines, "Miss automatico sem diff numerico", match_report_number_text(match_report_read(manual_judgement, "Miss_automatic", 0), "", 0));
    match_report_append_line(lines, "Taxa Perfect + Great manual", match_report_number_text(match_report_read(manual_judgement, "pg_rate_percent", undefined), "%", 2));
    match_report_append_line(lines, "Taxa de Miss manual", match_report_number_text(match_report_read(manual_judgement, "miss_rate_percent", undefined), "%", 2));

    match_report_append_section(lines, "Avaliacao primaria em holdout congelado");
    match_report_append_line(lines, "Avaliavel", match_report_bool_text(match_report_read(primary_evaluation, "evaluable", false)));
    match_report_append_line(lines, "Motivo", match_report_read(primary_evaluation, "reason", ""));
    match_report_append_line(lines, "Notas reservadas", match_report_number_text(match_report_read(primary_evaluation, "holdout_note_count", 0), "", 0));
    match_report_append_line(lines, "Onsets reservados", match_report_number_text(match_report_read(primary_evaluation, "holdout_onset_count", 0), "", 0));
    match_report_append_line(lines, "Primeiro indice reservado", match_report_number_text(match_report_read(primary_evaluation, "holdout_start_note_index", undefined), "", 0));
    match_report_append_line(lines, "Desfechos observados", match_report_number_text(match_report_read(primary_evaluation, "holdout_outcome_count", 0), "", 0));
    match_report_append_line(lines, "Amostras numericas minimas", match_report_number_text(match_report_read(primary_evaluation, "minimum_numeric_samples", 0), "", 0));
    match_report_append_line(lines, "Amostras numericas", match_report_number_text(match_report_read(primary_evaluation, "numeric_sample_count", 0), "", 0));
    match_report_append_line(lines, "Gap da fronteira", match_report_number_text(match_report_read(primary_evaluation, "boundary_gap_ms", undefined), " ms", 0));
    match_report_append_line(lines, "Gap minimo da fronteira", match_report_number_text(match_report_read(primary_evaluation, "boundary_required_gap_ms", undefined), " ms", 0));
    match_report_append_line(lines, "Fronteira valida", match_report_bool_text(match_report_read(primary_evaluation, "boundary_valid", false)));
    match_report_append_line(lines, "B primario no alvo ativo", match_report_number_text(match_report_read(primary_evaluation, "active_target_absolute_median_ms", undefined), " ms", 2));
    match_report_append_line(lines, "B descritivo na referencia fixa", match_report_number_text(match_report_read(primary_evaluation, "fixed_chart_absolute_median_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Taxa Perfect + Great no holdout", match_report_number_text(match_report_read(primary_evaluation, "pg_rate_percent", undefined), "%", 2));
    match_report_append_line(lines, "Taxa de Miss no holdout", match_report_number_text(match_report_read(primary_evaluation, "miss_rate_percent", undefined), "%", 2));
    match_report_append_line(lines, "Miss por input no holdout", match_report_number_text(match_report_read(primary_evaluation, "input_miss_count", 0), "", 0));
    match_report_append_line(lines, "Miss automatico no holdout", match_report_number_text(match_report_read(primary_evaluation, "automatic_miss_count", 0), "", 0));
    match_report_append_line(lines, "Snapshot congelado", match_report_bool_text(match_report_read(holdout_snapshot, "initialized", false)));
    match_report_append_line(lines, "Versao temporal congelada", match_report_number_text(match_report_read(holdout_snapshot, "timeline_version", undefined), "", 0));
    match_report_append_line(lines, "Mudancas apos congelamento", match_report_number_text(match_report_read(holdout_snapshot, "timeline_mismatch_count", 0), "", 0));
    match_report_append_line(lines, "Offset total congelado", match_report_number_text(match_report_read(holdout_snapshot, "total_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset de musica congelado", match_report_number_text(match_report_read(holdout_snapshot, "music_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset de perfil congelado", match_report_number_text(match_report_read(holdout_snapshot, "profile_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset temporario congelado", match_report_number_text(match_report_read(holdout_snapshot, "live_offset_ms", undefined), " ms", 2));

    match_report_append_section(lines, "Timing do holdout no alvo ativo");
    match_report_append_line(lines, "Amostras", match_report_number_text(match_report_read(holdout_timing_stats, "sample_count", 0), "", 0));
    match_report_append_line(lines, "Mediana assinada", match_report_number_text(match_report_read(holdout_timing_stats, "signed_median_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Mediana absoluta", match_report_number_text(match_report_read(holdout_timing_stats, "absolute_median_ms", undefined), " ms", 2));
    match_report_append_line(lines, "MAD assinado", match_report_number_text(match_report_read(holdout_timing_stats, "signed_mad_ms", undefined), " ms", 2));

    match_report_append_section(lines, "Timing do holdout na referencia fixa do chart");
    match_report_append_line(lines, "Amostras", match_report_number_text(match_report_read(holdout_fixed_timing_stats, "sample_count", 0), "", 0));
    match_report_append_line(lines, "Mediana assinada", match_report_number_text(match_report_read(holdout_fixed_timing_stats, "signed_median_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Mediana absoluta", match_report_number_text(match_report_read(holdout_fixed_timing_stats, "absolute_median_ms", undefined), " ms", 2));
    match_report_append_line(lines, "MAD assinado", match_report_number_text(match_report_read(holdout_fixed_timing_stats, "signed_mad_ms", undefined), " ms", 2));

    match_report_append_section(lines, "Metricas de timing no alvo ativo");
    match_report_append_line(lines, "Amostras humanas com erro numerico", match_report_number_text(match_report_read(timing_stats, "sample_count", 0), "", 0));
    match_report_append_line(lines, "Erro medio assinado", match_report_number_text(match_report_read(timing_stats, "signed_mean_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Mediana assinada", match_report_number_text(match_report_read(timing_stats, "signed_median_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Erro absoluto medio", match_report_number_text(match_report_read(timing_stats, "absolute_mean_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Mediana do erro absoluto", match_report_number_text(match_report_read(timing_stats, "absolute_median_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Desvio padrao assinado", match_report_number_text(match_report_read(timing_stats, "standard_deviation_ms", undefined), " ms", 2));
    match_report_append_line(lines, "MAD assinado", match_report_number_text(match_report_read(timing_stats, "signed_mad_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Sigma robusto (1.4826 x MAD)", match_report_number_text(match_report_read(timing_stats, "robust_sigma_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Dispersao do modulo J_geral", match_report_number_text(match_report_read(timing_stats, "j_general_ms", undefined), " ms", 2));

    match_report_append_section(lines, "Metricas de timing na referencia fixa do chart");
    match_report_append_line(lines, "Amostras humanas com erro numerico", match_report_number_text(match_report_read(fixed_timing_stats, "sample_count", 0), "", 0));
    match_report_append_line(lines, "Erro medio assinado", match_report_number_text(match_report_read(fixed_timing_stats, "signed_mean_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Mediana assinada", match_report_number_text(match_report_read(fixed_timing_stats, "signed_median_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Mediana do erro absoluto", match_report_number_text(match_report_read(fixed_timing_stats, "absolute_median_ms", undefined), " ms", 2));
    match_report_append_line(lines, "MAD assinado", match_report_number_text(match_report_read(fixed_timing_stats, "signed_mad_ms", undefined), " ms", 2));

    match_report_append_section(lines, "Estado inicial da partida");
    match_report_append_line(lines, "Metodo de calibracao", match_report_read(initial_state, "calibration_method_label", ""));
    match_report_append_line(lines, "Offset manual inicial", match_report_number_text(match_report_read(initial_state, "player_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset manual ativo inicial", match_report_number_text(match_report_read(initial_state, "offset_user_active_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset global inicial", match_report_number_text(match_report_read(initial_state, "offset_global_jogador_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset global ativo inicial", match_report_number_text(match_report_read(initial_state, "offset_global_jogador_active_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset auto da musica inicial", match_report_number_text(match_report_read(initial_state, "offset_auto_musica_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset auto ativo inicial", match_report_number_text(match_report_read(initial_state, "offset_auto_musica_active_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset de perfil inicial", match_report_number_text(match_report_read(initial_state, "offset_perfil_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset de perfil ativo inicial", match_report_number_text(match_report_read(initial_state, "offset_perfil_active_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset temporario inicial", match_report_number_text(match_report_read(initial_state, "offset_live_session_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Tinha perfil no inicio", match_report_bool_text(match_report_read(initial_state, "profile_match_applied", false)));
    match_report_append_line(lines, "Auto calibracao inicial", match_report_bool_text(match_report_read(initial_state, "auto_calibration_enabled", false)));
    match_report_append_line(lines, "Fix offset inicial", match_report_bool_text(match_report_read(initial_state, "fix_offset_enabled", false)));

    match_report_append_section(lines, "Estado final apos a partida");
    match_report_append_line(lines, "Metodo de calibracao", match_report_read(final_state, "calibration_method_label", ""));
    match_report_append_line(lines, "Offset manual final", match_report_number_text(match_report_read(final_state, "player_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset manual ativo final", match_report_number_text(match_report_read(final_state, "offset_user_active_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset global final", match_report_number_text(match_report_read(final_state, "offset_global_jogador_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset global ativo final", match_report_number_text(match_report_read(final_state, "offset_global_jogador_active_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset auto da musica final", match_report_number_text(match_report_read(final_state, "offset_auto_musica_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset auto ativo final", match_report_number_text(match_report_read(final_state, "offset_auto_musica_active_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset de perfil final", match_report_number_text(match_report_read(final_state, "offset_perfil_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset de perfil ativo final", match_report_number_text(match_report_read(final_state, "offset_perfil_active_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset temporario final", match_report_number_text(match_report_read(final_state, "offset_live_session_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Tinha perfil no final", match_report_bool_text(match_report_read(final_state, "profile_match_applied", false)));
    match_report_append_line(lines, "Auto calibracao final", match_report_bool_text(match_report_read(final_state, "auto_calibration_enabled", false)));
    match_report_append_line(lines, "Fix offset final", match_report_bool_text(match_report_read(final_state, "fix_offset_enabled", false)));

    match_report_append_section(lines, "Configuracoes usadas");
    match_report_append_line(lines, "Metodo de calibracao", match_report_read(settings, "calibration_method_label", ""));
    match_report_append_line(lines, "Gerar relatorio", match_report_bool_text(match_report_read(settings, "match_report_enabled", false)));
    match_report_append_line(lines, "Calibracao automatica", match_report_bool_text(match_report_read(settings, "auto_calibration_enabled", false)));
    match_report_append_line(lines, "Fix offset pos-musica", match_report_bool_text(match_report_read(settings, "fix_offset_mode_enabled", false)));
    match_report_append_line(lines, "Informacoes de debug", match_report_bool_text(match_report_read(settings, "debug_info_enabled", false)));
    match_report_append_line(lines, "Som de hit", match_report_bool_text(match_report_read(settings, "hit_sound_enabled", false)));
    match_report_append_line(lines, "Bot humano", match_report_bool_text(match_report_read(settings, "human_bot_enabled", false)));
    match_report_append_line(lines, "Volume da musica", match_report_number_text(match_report_read(settings, "music_volume_percent", undefined), "%", 0));
    match_report_append_line(lines, "Volume dos efeitos", match_report_number_text(match_report_read(settings, "effects_volume_percent", undefined), "%", 0));
    match_report_append_line(lines, "Offset manual", match_report_number_text(match_report_read(settings, "player_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset global do jogador", match_report_number_text(match_report_read(settings, "offset_global_jogador_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset auto da musica", match_report_number_text(match_report_read(settings, "offset_auto_musica_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset de perfil", match_report_number_text(match_report_read(settings, "offset_perfil_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset de perfil ativo", match_report_number_text(match_report_read(settings, "offset_perfil_active_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset temporario da sessao", match_report_number_text(match_report_read(settings, "offset_live_session_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Latencia artificial", match_report_number_text(match_report_read(settings, "debug_audio_late_ms", undefined), " ms", 0));
    match_report_append_line(lines, "Compatibilidade: flag historica auto_calibration_apply_live", match_report_bool_text(match_report_read(settings, "auto_calibration_apply_live", false)));
    match_report_append_line(lines, "Politica efetiva de persistencia", "temporario na sessao; salvar somente ao fim apos 32 amostras finas confiaveis");
    match_report_append_line(lines, "Falha por vida desativada no experimento", match_report_bool_text(match_report_read(settings, "failure_disabled_for_experiment", false)));
    match_report_append_line(lines, "Monitor de perfil", match_report_bool_text(match_report_read(settings, "profile_monitor_enabled", false)));
    match_report_append_line(lines, "Janela Perfect", match_report_number_text(match_report_read(settings, "perfect_window_ms", undefined), " ms", 0));
    match_report_append_line(lines, "Janela Great", match_report_number_text(match_report_read(settings, "great_window_ms", undefined), " ms", 0));
    match_report_append_line(lines, "Janela Bad", match_report_number_text(match_report_read(settings, "bad_window_ms", undefined), " ms", 0));
    match_report_append_line(lines, "Janela Miss", match_report_number_text(match_report_read(settings, "miss_window_ms", undefined), " ms", 0));

    match_report_append_section(lines, "Intervencoes");
    match_report_append_line(lines, "Tentativa reportada", match_report_number_text(match_report_read(interventions, "attempt_index", 0), "", 0));
    match_report_append_line(lines, "Ajustes manuais desde ultimo relatorio", match_report_number_text(match_report_read(interventions, "manual_adjustments_since_report", 0), "", 0));
    match_report_append_line(lines, "Tap tests desde ultimo relatorio", match_report_number_text(match_report_read(interventions, "tap_tests_since_report", 0), "", 0));
    match_report_append_line(lines, "Fix offsets aplicados desde ultimo relatorio", match_report_number_text(match_report_read(interventions, "fix_offsets_since_report", 0), "", 0));
    match_report_append_line(lines, "Total de ajustes manuais", match_report_number_text(match_report_read(interventions, "total_manual_adjustments", 0), "", 0));
    match_report_append_line(lines, "Total de tap tests", match_report_number_text(match_report_read(interventions, "total_tap_tests", 0), "", 0));
    match_report_append_line(lines, "Total de fix offsets aplicados", match_report_number_text(match_report_read(interventions, "total_fix_offsets", 0), "", 0));
    match_report_append_line(lines, "Ultima tentativa com fix offset", match_report_number_text(match_report_read(interventions, "last_fix_offset_attempt_index", 0), "", 0));

    match_report_append_section(lines, "Auto calibracao");
    var auto_enabled = match_report_read(auto_data, "enabled", false);
    match_report_append_line(lines, "Ativada nesta partida", match_report_bool_text(auto_enabled));
    if (auto_enabled) {
        match_report_append_line(lines, "Flag legada apply_live", match_report_bool_text(match_report_read(auto_data, "apply_live", false)));
        match_report_append_line(lines, "Alvo adaptativo future-only aplicado", match_report_bool_text(match_report_read(auto_data, "adaptive_target_applied", false)));
        match_report_append_line(lines, "Modo do alvo adaptativo", match_report_read(auto_data, "adaptive_target_mode", ""));
        match_report_append_line(lines, "Etapa atual", match_report_number_text(match_report_read(auto_data, "stage", undefined), "", 0));
        match_report_append_line(lines, "Completa", match_report_bool_text(match_report_read(auto_data, "complete", false)));
        match_report_append_line(lines, "Resultado salvo", match_report_bool_text(match_report_read(auto_data, "result_saved", false)));
        match_report_append_line(lines, "Erro de persistencia", match_report_read(auto_data, "persistence_error", ""));
        match_report_append_line(lines, "Preflight aprovado", match_report_bool_text(match_report_read(auto_data, "preflight_passed", false)));
        match_report_append_line(lines, "Motivo do preflight", match_report_read(auto_data, "preflight_reason", ""));
        match_report_append_line(lines, "Estimativa saturada", match_report_bool_text(match_report_read(auto_data, "saturated", false)));
        match_report_append_line(lines, "Resultado inconclusivo", match_report_bool_text(match_report_read(auto_data, "inconclusive", false)));
        match_report_append_line(lines, "Offset pendente pronto", match_report_bool_text(match_report_read(auto_data, "pending_offset_ready", false)));
        match_report_append_line(lines, "Offset pendente", match_report_number_text(match_report_read(auto_data, "pending_offset_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Holdout de persistencia avaliado", match_report_bool_text(match_report_read(holdout_validation, "evaluated", false)));
        match_report_append_line(lines, "Holdout autorizou persistencia", match_report_bool_text(match_report_read(holdout_validation, "passed", false)));
        match_report_append_line(lines, "Holdout: regra", match_report_read(holdout_validation, "rule_kind", ""));
        match_report_append_line(lines, "Holdout: fonte", match_report_read(holdout_validation, "source", ""));
        match_report_append_line(lines, "Identificador de saida declarado presente", match_report_bool_text(match_report_read(holdout_validation, "context_has_declared_device_id", match_report_read(holdout_validation, "context_fingerprinted", false))));
        match_report_append_line(lines, "Identificador declarado da saida", match_report_read(holdout_validation, "device_context_id", ""));
        match_report_append_line(lines, "Identificador de apresentacao declarado presente", match_report_bool_text(match_report_read(holdout_validation, "context_has_declared_presentation_id", false)));
        match_report_append_line(lines, "Identificador declarado da apresentacao", match_report_read(holdout_validation, "presentation_context_id", ""));
        match_report_append_line(lines, "Contexto elegivel para persistencia Auto", match_report_bool_text(match_report_read(holdout_validation, "context_persistence_eligible", false)));
        match_report_append_line(lines, "Contrato de contexto da calibracao", match_report_read(holdout_validation, "calibration_context_contract_id", ""));
        match_report_append_line(lines, "Identificador verificado no hardware", match_report_bool_text(match_report_read(holdout_validation, "context_hardware_verified", false)));
        match_report_append_line(lines, "Contexto do jogador", match_report_read(holdout_validation, "player_context_id", ""));
        match_report_append_line(lines, "Holdout: motivo", match_report_read(holdout_validation, "reason", ""));
        match_report_append_line(lines, "Holdout: erros", json_stringify(match_report_read(holdout_validation, "errors", []), false));
        match_report_append_line(lines, "Holdout testou exatamente o candidato", match_report_bool_text(match_report_read(holdout_validation, "candidate_snapshot_matches_pending", false)));
        match_report_append_line(lines, "Holdout: componente M+L testado", match_report_number_text(match_report_read(holdout_validation, "holdout_tested_music_component_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Holdout: candidato persistente", match_report_number_text(match_report_read(holdout_validation, "candidate_offset_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Holdout: erro snapshot-candidato", match_report_number_text(match_report_read(holdout_validation, "candidate_snapshot_error_ms", undefined), " ms", 3));
        match_report_append_line(lines, "Holdout: tolerancia snapshot-candidato", match_report_number_text(match_report_read(holdout_validation, "candidate_snapshot_tolerance_ms", undefined), " ms", 3));
        match_report_append_line(lines, "Holdout: mediana absoluta", match_report_number_text(match_report_read(holdout_validation, "absolute_median_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Holdout: limite da mediana", match_report_number_text(match_report_read(holdout_validation, "maximum_absolute_median_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Holdout: taxa Perfect + Great", match_report_number_text(match_report_read(holdout_validation, "pg_rate_percent", undefined), "%", 2));
        match_report_append_line(lines, "Holdout: minimo Perfect + Great", match_report_number_text(match_report_read(holdout_validation, "minimum_pg_rate_percent", undefined), "%", 2));
        match_report_append_line(lines, "Holdout: taxa de Miss", match_report_number_text(match_report_read(holdout_validation, "miss_rate_percent", undefined), "%", 2));
        match_report_append_line(lines, "Holdout: maximo de Miss", match_report_number_text(match_report_read(holdout_validation, "maximum_miss_rate_percent", undefined), "%", 2));
        match_report_append_line(lines, "Holdout: mediana da razao de Step", match_report_number_text(match_report_read(holdout_validation, "frame_ratio_median", undefined), "x", 3));
        match_report_append_line(lines, "Holdout: taxa de hitches", match_report_number_text(match_report_read(holdout_validation, "hitch_rate_percent", undefined), "%", 2));
        match_report_append_line(lines, "Holdout: maior Step individual", match_report_number_text(match_report_read(holdout_validation, "maximum_single_step_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Holdout: maior razao de Step", match_report_number_text(match_report_read(holdout_validation, "maximum_single_step_ratio", undefined), "x", 3));
        match_report_append_line(lines, "Holdout: limite do Step individual", match_report_number_text(match_report_read(holdout_validation, "maximum_single_step_limit_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Ultimo offset aplicado", match_report_number_text(match_report_read(auto_data, "last_applied_offset_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Offset temporario aplicado", match_report_number_text(match_report_read(auto_data, "live_session_offset_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Alvo temporario de checkpoint", match_report_number_text(match_report_read(auto_data, "live_session_target_offset_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Ajustes temporarios", match_report_number_text(match_report_read(auto_data, "live_session_adjustment_count", 0), "", 0));
        match_report_append_line(lines, "Descartes de evidencia Fine", match_report_number_text(match_report_read(auto_data, "fine_evidence_reset_count", 0), "", 0));
        match_report_append_line(lines, "Motivo do ultimo descarte Fine", match_report_read(auto_data, "fine_evidence_reset_reason", ""));
        match_report_append_line(lines, "Comecou com perfil", match_report_bool_text(match_report_read(auto_data, "started_with_profile", false)));
        match_report_append_line(lines, "Perfil resolvido nesta partida", match_report_bool_text(match_report_read(auto_data, "profile_resolved_this_session", false)));
        match_report_append_line(lines, "Origem do perfil resolvido", match_report_read(auto_data, "profile_resolution_source", ""));
        match_report_append_line(lines, "Offset do perfil resolvido", match_report_number_text(match_report_read(auto_data, "profile_context_offset_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Offset da musica adiado por perfil", match_report_bool_text(match_report_read(auto_data, "music_offset_deferred_by_profile", false)));
        match_report_append_line(lines, "Mensagem", match_report_read(auto_data, "last_update_text", ""));
        match_report_append_line(lines, "Amostras aceitas", match_report_number_text(match_report_read(auto_data, "sample_count", 0), "", 0));
        match_report_append_line(lines, "Valores das amostras", match_report_array_text(match_report_read(auto_data, "samples_ms", []), 2));
        match_report_append_line(lines, "Tempos das amostras", match_report_array_text(match_report_read(auto_data, "sample_times_ms", []), 2));
        match_report_append_line(lines, "Lanes das amostras", match_report_array_text(match_report_read(auto_data, "sample_lanes", []), 0));
        match_report_append_line(lines, "Marcos", match_report_array_text(match_report_read(auto_data, "milestones", []), 0));
        match_report_append_line(lines, "Confianca: motivo", match_report_read(confidence, "reason", ""));
        match_report_append_line(lines, "Confianca: mediana assinada", match_report_number_text(match_report_read(confidence, "signed_median_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Confianca: MAD assinado", match_report_number_text(match_report_read(confidence, "signed_mad_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Confianca: sigma robusto", match_report_number_text(match_report_read(confidence, "robust_sigma_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Confianca: concordancia de sinal", match_report_number_text(match_report_read(confidence, "sign_agreement", undefined), "", 3));
        match_report_append_line(lines, "Confianca: cobertura de lanes", match_report_number_text(match_report_read(confidence, "lane_coverage", undefined), "", 0));
        match_report_append_line(lines, "Observacoes coarse pendentes", match_report_number_text(match_report_read(auto_data, "coarse_sample_count", 0), "", 0));
        match_report_append_line(lines, "Ajustes coarse realizados", match_report_number_text(match_report_read(auto_data, "coarse_adjustment_count", 0), "", 0));
        match_report_append_line(lines, "Piso de vida na aquisicao", match_report_number_text(match_report_read(auto_data, "acquisition_life_floor", 0) * 100, "%", 0));
        match_report_append_line(lines, "Protecoes de vida na aquisicao", match_report_number_text(match_report_read(auto_data, "acquisition_life_protection_count", 0), "", 0));
        match_report_append_line(lines, "Ultimo coarse: motivo", match_report_read(coarse_result, "reason", ""));
        match_report_append_line(lines, "Ultimo coarse: candidato", match_report_number_text(match_report_read(coarse_result, "candidate_offset_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Filtro de densidade ativo", match_report_bool_text(match_report_read(density, "enabled", false)));
        match_report_append_line(lines, "Janela de densidade", match_report_number_text(match_report_read(density, "window_ms", undefined), " ms", 0));
        match_report_append_line(lines, "Densidade maxima ativa", match_report_number_text(match_report_read(density, "active_max_density", undefined), " ev/s", 2));
        match_report_append_line(lines, "Densidade minima do chart", match_report_number_text(match_report_read(density, "minimum_density", undefined), " ev/s", 2));
        match_report_append_line(lines, "Densidade maxima do chart", match_report_number_text(match_report_read(density, "maximum_density", undefined), " ev/s", 2));
        match_report_append_line(lines, "Usando fallback de densidade", match_report_bool_text(match_report_read(density, "using_fallback", false)));
        match_report_append_line(lines, "Amostras rejeitadas por densidade", match_report_number_text(match_report_read(density, "rejected_samples", 0), "", 0));
        match_report_append_line(lines, "Ancoras elegiveis na aquisicao", match_report_number_text(match_report_read(density, "eligible_anchor_count", 0), "", 0));
        match_report_append_line(lines, "Ancoras exigidas para persistencia", match_report_number_text(match_report_read(density, "required_anchor_count", 0), "", 0));
        match_report_append_line(lines, "Ancoras exigidas para pior caso da faixa", match_report_number_text(match_report_read(density, "full_range_required_anchor_count", 0), "", 0));
        match_report_append_line(lines, "Horizonte de aplicacao future-only", match_report_number_text(match_report_read(density, "application_horizon_ms", 0), " ms", 0));
        match_report_append_line(lines, "Reserva de ancoras future-only", match_report_number_text(match_report_read(density, "application_horizon_anchor_reserve", 0), "", 0));
        match_report_append_line(lines, "Janela curta do buffer", match_report_number_text(match_report_read(density, "sample_window_ms", undefined), " ms", 0));
        match_report_append_line(lines, "Densidade maxima do buffer", match_report_number_text(match_report_read(density, "sample_max_density", undefined), " ev/s", 2));
        match_report_append_line(lines, "Lanes elegiveis", match_report_number_text(match_report_read(density, "eligible_lane_count", 0), "", 0));
        match_report_append_line(lines, "Lanes exigidas", match_report_number_text(match_report_read(density, "required_lane_count", 0), "", 0));
        match_report_append_line(lines, "Lotes coarse disponiveis", match_report_number_text(match_report_read(density, "available_coarse_batches", 0), "", 0));
        match_report_append_line(lines, "Menor gap na mesma lane", match_report_number_text(match_report_read(density, "minimum_same_lane_gap_ms", undefined), " ms", 0));
        match_report_append_line(lines, "Faixa segura pela associacao", match_report_number_text(match_report_read(density, "association_safe_offset_ms", 0), " ms", 0));
        match_report_append_line(lines, "Associacao viavel", match_report_bool_text(match_report_read(density, "association_requirement_met", false)));
        match_report_append_line(lines, "Faixa maxima viavel estimada", match_report_number_text(match_report_read(density, "supported_max_offset_ms", 0), " ms", 0));
        match_report_append_line(lines, "Auto viavel", match_report_bool_text(match_report_read(density, "auto_viable", false)));
        match_report_append_line(lines, "Pior caso da faixa viavel", match_report_bool_text(match_report_read(density, "auto_viable_full_range", false)));
    }

    match_report_append_section(lines, "Monitor de perfil");
    match_report_append_line(lines, "Auto calibracao ativa", match_report_bool_text(match_report_read(profile, "auto_calibration_enabled", false)));
    match_report_append_line(lines, "Perfil aplicado pela auto calibracao", match_report_bool_text(match_report_read(profile, "profile_applied_by_auto", false)));
    match_report_append_line(lines, "Observacao passiva", match_report_bool_text(match_report_read(profile, "passive_observation", false)));
    match_report_append_line(lines, "Ativo", match_report_bool_text(match_report_read(profile, "enabled", false)));
    match_report_append_line(lines, "Tem perfil", match_report_bool_text(match_report_read(profile, "has_profile", false)));
    match_report_append_line(lines, "Estado", match_report_read(profile, "state_name", ""));
    match_report_append_line(lines, "Offset inicial", match_report_number_text(match_report_read(profile, "start_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset atual", match_report_number_text(match_report_read(profile, "current_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset alvo", match_report_number_text(match_report_read(profile, "target_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Offset observado", match_report_number_text(match_report_read(profile, "observed_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Jitter", match_report_number_text(match_report_read(profile, "jitter_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Ajuste aplicado", match_report_number_text(match_report_read(profile, "applied_shift_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Persistencia pendente", match_report_bool_text(match_report_read(profile, "persist_pending", false)));
    match_report_append_line(lines, "Amostras de observacao", match_report_number_text(match_report_read(profile, "observation_sample_count", 0), "", 0));
    match_report_append_line(lines, "Offset observado em observacao", match_report_number_text(match_report_read(profile, "observation_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Jitter observado em observacao", match_report_number_text(match_report_read(profile, "observation_jitter_ms", undefined), " ms", 2));

    match_report_append_section(lines, "Fix offset da partida");
    match_report_append_line(lines, "Modo ativo", match_report_bool_text(match_report_read(fix_data, "enabled", false)));
    match_report_append_line(lines, "Amostras coletadas", match_report_number_text(match_report_read(fix_data, "sample_count", 0), "", 0));
    match_report_append_line(lines, "Minimo necessario", match_report_number_text(match_report_read(fix_data, "min_hits", undefined), "", 0));
    match_report_append_line(lines, "Amostras", match_report_array_text(match_report_read(fix_data, "samples_ms", []), 2));
    match_report_append_line(lines, "Media calculada", match_report_number_text(match_report_read(fix_data, "average_diff_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Sugestao disponivel", match_report_bool_text(match_report_read(fix_data, "result_available", false)));
    match_report_append_line(lines, "Aplicado nesta partida", match_report_bool_text(match_report_read(fix_data, "applied_this_match", false)));
    match_report_append_line(lines, "Offset sugerido", match_report_number_text(match_report_read(fix_data, "preview_offset_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Status", match_report_read(fix_data, "status_text", ""));

    match_report_append_section(lines, "Bot humano");
    match_report_append_line(lines, "Ativo nesta partida", match_report_bool_text(match_report_read(human_bot, "enabled", false)));
    match_report_append_line(lines, "Resumo", match_report_read(human_bot, "summary", ""));
    match_report_append_line(lines, "Notas planejadas", match_report_number_text(match_report_read(human_bot, "planned_count", 0), "", 0));
    match_report_append_line(lines, "Tentativas", match_report_number_text(match_report_read(human_bot, "attempted_count", 0), "", 0));
    match_report_append_line(lines, "Acertos bons", match_report_number_text(match_report_read(human_bot, "hit_count", 0), "", 0));
    match_report_append_line(lines, "Misses planejados", match_report_number_text(match_report_read(human_bot, "planned_miss_count", 0), "", 0));
    match_report_append_line(lines, "Erros humanos", match_report_number_text(match_report_read(human_bot, "mistake_count", 0), "", 0));
    match_report_append_line(lines, "Pulados por atraso", match_report_number_text(match_report_read(human_bot, "skipped_late_count", 0), "", 0));
    match_report_append_line(lines, "Fadiga final", match_report_number_text(match_report_read(human_bot, "fatigue_ms", undefined), " ms", 2));
    match_report_append_line(lines, "Correcao adaptativa", match_report_number_text(match_report_read(human_bot, "correction_ms", undefined), " ms", 2));

    match_report_append_section(lines, "Fix offset utilizado na partida anterior");
    var previous_used = match_report_read(previous_fix, "used", false);
    match_report_append_line(lines, "Usado", match_report_bool_text(previous_used));
    match_report_append_line(lines, "Relatorio da partida anterior", match_report_read(previous_fix, "report_id", ""));
    if (previous_used) {
        match_report_append_line(lines, "Offset antes", match_report_number_text(match_report_read(previous_fix, "before_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Offset depois", match_report_number_text(match_report_read(previous_fix, "after_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Delta aplicado", match_report_number_text(match_report_read(previous_fix, "delta_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Media usada", match_report_number_text(match_report_read(previous_fix, "average_diff_ms", undefined), " ms", 2));
        match_report_append_line(lines, "Amostras usadas", match_report_number_text(match_report_read(previous_fix, "sample_count", undefined), "", 0));
    }

    return match_report_lines_to_text(lines);
}

/// @function match_report_write_text(report_text)
/// @description Grava um relatorio novo sem sobrescrever arquivos existentes.
/// @param {String} report_text Conteudo do relatorio.
/// @return {Struct} Resultado da escrita.
function match_report_write_text(report_text) {
    var save_dir = "save/";
    var dir_path = match_report_get_dir_path();

    if (!directory_exists(save_dir)) {
        directory_create(save_dir);
    }

    if (!directory_exists(dir_path)) {
        directory_create(dir_path);
    }

    var report_index = variable_global_exists("match_report_next_id") ? max(1, floor(global.match_report_next_id)) : 1;
    var max_attempts = 10000;
    var attempt = 0;
    var report_id = "";
    var report_path = "";

    while (attempt < max_attempts) {
        report_id = "partida_" + string(report_index);
        report_path = dir_path + report_id + ".txt";

        if (!file_exists(report_path)) {
            break;
        }

        report_index += 1;
        attempt += 1;
    }

    if (attempt >= max_attempts) {
        return {
            success: false,
            path: "",
            report_id: "",
            message: "sem_nome_livre"
        };
    }

    var file_id = file_text_open_write(report_path);
    if (file_id < 0) {
        return {
            success: false,
            path: report_path,
            report_id: report_id,
            message: "falha_abrir"
        };
    }

    file_text_write_string(file_id, string(report_text));
    file_text_writeln(file_id);

    if (!file_text_close(file_id)) {
        return {
            success: false,
            path: report_path,
            report_id: report_id,
            message: "falha_fechar"
        };
    }

    global.match_report_next_id = report_index + 1;
    options_save_settings();

    return {
        success: true,
        path: report_path,
        report_id: report_id,
        message: "ok"
    };
}
#endregion

#region Auto Calibração
/// @function calibration_get_milestone_config()
/// @description Retorna a configuração compartilhada de marcos da auto calibração.
/// @return {Struct} Configuração dos marcos.
function calibration_get_milestone_config() {
    static _config = {
        // Seis hits fazem o recentramento inicial; depois dele, 32 novas
        // evidencias confirmam o candidato sem misturar regimes temporais.
        sample_targets: [6, 32],
        min_lane_coverage: [2, 4],
        // O marco final precisa de evidencia repetida em cada lane; apenas
        // "ter visto" quatro lanes deixava uma lane dominante mascarar as outras.
        min_samples_per_lane: [1, 4],
        min_sign_agreement: [0.65, 0.75],
        max_robust_sigma_ms: [50, 35],
        coarse_sample_target: 6,
        coarse_confirmation_blocks: 2,
        coarse_min_sign_agreement: 1,
        coarse_max_robust_sigma_ms: 25,
        coarse_block_agreement_ms: 30,
        coarse_max_adjustment_count: 1,
        future_only_adjustment_reserve_count: 2,
        zero_deadband_ms: 2,
        fine_entry_window_ms: 80,
        // Faixa nominal da validacao; a barreira interna absorve quantizacao de um frame a 60 Hz.
        declared_max_offset_ms: 300,
        max_total_offset_ms: 320,
        acquisition_window_ms: 340,
        ambiguity_margin_ms: 120
    };

    return _config;
}

/// @function calibration_get_session_offset_config()
/// @description Retorna os limites do offset temporario aplicado apenas durante a partida.
/// @return {Struct} Configuracao do ajuste temporario de sessao.
function calibration_get_session_offset_config() {
    static _config = {
        enabled: true,
        step_ms: 50,
        deadband_ms: 2,
        // A faixa nominal e +/-300 ms; 20 ms extras absorvem quantizacao do
        // Runner sem ampliar a alegacao experimental nem o preflight nominal.
        max_shift_ms: 320
    };

    return _config;
}

/// @function calibration_music_residual_from_diff(diff_ms, current_music_offset_ms, live_session_offset_ms)
/// @description Converte o erro de hit no dominio do offset da musica, sem absorver offset de perfil.
/// @param {Real} diff_ms Erro medido pelo julgamento.
/// @param {Real} current_music_offset_ms Offset de musica ja persistido/aplicado.
/// @param {Real} live_session_offset_ms Offset temporario aplicado nesta sessao.
/// @return {Real} Erro residual usado para estimar offset_auto_musica.
function calibration_music_residual_from_diff(diff_ms, current_music_offset_ms, live_session_offset_ms) {
    return diff_ms - current_music_offset_ms - live_session_offset_ms;
}

/// @function calibration_profile_context_from_diff(diff_ms, active_profile_offset_ms, live_session_offset_ms)
/// @description Converte o erro de hit no dominio de perfil/contexto do jogador.
/// @param {Real} diff_ms Erro medido pelo julgamento.
/// @param {Real} active_profile_offset_ms Offset de perfil ativo, quando houver.
/// @param {Real} live_session_offset_ms Offset temporario aplicado nesta sessao.
/// @return {Real} Offset corretivo observado para perfil/relatorio.
function calibration_profile_context_from_diff(diff_ms, active_profile_offset_ms, live_session_offset_ms) {
    return active_profile_offset_ms + live_session_offset_ms - diff_ms;
}

/// @function calibration_should_defer_music_offset_for_profile(state, profile_monitor)
/// @description Decide se a correcao da partida pertence ao perfil/contexto, nao ao offset da musica.
/// @param {Struct} state Estado da auto calibracao.
/// @param {Struct} profile_monitor Estado do monitor de perfil.
/// @return {Bool} True quando salvar offset_auto_musica causaria dupla correcao.
function calibration_should_defer_music_offset_for_profile(state, profile_monitor) {
    if (is_struct(state) && state.music_offset_deferred_by_profile) {
        return true;
    }

    if (!is_struct(profile_monitor) || !profile_monitor.persist_pending) {
        return false;
    }

    var cfg = struct_exists(profile_monitor, "config") && is_struct(profile_monitor.config)
        ? profile_monitor.config
        : calibration_get_profile_monitor_config();
    var start_offset = struct_exists(profile_monitor, "start_offset") ? profile_monitor.start_offset : 0;
    var target_offset = struct_exists(profile_monitor, "target_offset") ? profile_monitor.target_offset : start_offset;

    return abs(target_offset - start_offset) > cfg.micro_adjust_deadband_ms;
}

/// @function calibration_get_density_config()
/// @description Retorna os limites usados para aceitar amostras em trechos leves do chart.
/// @return {Struct} Configuracao do filtro de densidade.
function calibration_get_density_config() {
    static _config = {
        enabled: true,
        window_ms: 2000,
        preferred_max_density: 3.5,
        fallback_max_density: 5,
        fallback_lightest_ratio: 0.35,
        min_notes_for_density: 4,
        onset_merge_tolerance_ms: 8,
        min_anchor_gap_ms: 120,
        // Este segundo filtro representa exatamente a janela curta usada pelo buffer.
        // O preflight aplica a intersecao dos dois para nao prometer amostras que o runtime rejeitaria.
        sample_window_ms: 500,
        sample_max_density: 4
    };

    return _config;
}

/// @function calibration_count_events_in_window(note_times, center_time_ms, window_ms)
/// @description Conta onsets do chart em uma janela centrada no tempo informado.
/// @param {Array<Real>} note_times Tempos das notas em milissegundos.
/// @param {Real} center_time_ms Centro da janela.
/// @param {Real} window_ms Tamanho total da janela.
/// @return {Real} Quantidade de eventos na janela.
function calibration_count_events_in_window(note_times, center_time_ms, window_ms) {
    var half_window = max(1, window_ms) * 0.5;
    var start_time = center_time_ms - half_window;
    var end_time = center_time_ms + half_window;
    var count = 0;

    for (var i = 0; i < array_length(note_times); i++) {
        var note_time = note_times[i];

        if (note_time >= start_time && note_time <= end_time) {
            count += 1;
        }
    }

    return count;
}

/// @function calibration_get_note_association_safe_offset(note_data, association_notes)
/// @description Mede a faixa inequivoca local da nota contra vizinhas da mesma lane.
function calibration_get_note_association_safe_offset(
    note_data,
    association_notes
) {
    if (
        !is_array(note_data) ||
        array_length(note_data) < 2 ||
        !is_array(association_notes)
    ) {
        return 0;
    }

    var density_cfg = calibration_get_density_config();
    var milestone_cfg = calibration_get_milestone_config();
    var nearest_same_lane_gap_ms = 1000000000;
    for (var other_i = 0; other_i < array_length(association_notes); other_i++) {
        var other_note = association_notes[other_i];
        if (
            !is_array(other_note) ||
            array_length(other_note) < 2 ||
            other_note[1] != note_data[1]
        ) {
            continue;
        }
        var gap_ms = abs(other_note[0] - note_data[0]);
        if (gap_ms > density_cfg.onset_merge_tolerance_ms) {
            nearest_same_lane_gap_ms = min(
                nearest_same_lane_gap_ms,
                gap_ms
            );
        }
    }

    return nearest_same_lane_gap_ms >= 1000000000
        ? milestone_cfg.max_total_offset_ms
        : max(
            0,
            (
                nearest_same_lane_gap_ms -
                milestone_cfg.ambiguity_margin_ms
            ) * 0.5
        );
}

/// @function calibration_create_density_context(notes, [application_horizon_ms], [association_notes], [expected_lane_count])
/// @description Analisa o chart e define o limite de densidade para amostras confiaveis.
/// @param {Array<Array<Real>>} notes Notas normalizadas do chart.
/// @param {Real} [application_horizon_ms] Horizonte future-only ja spawnado quando L muda.
/// @param {Array<Array<Real>>} [association_notes] Chart inteiro usado para provar que um input nao pode casar com a nota vizinha.
/// @param {Real} [expected_lane_count] Quantidade de lanes que a confirmacao Fine precisa cobrir.
/// @return {Struct} Contexto de densidade do chart.
function calibration_create_density_context(
    notes,
    application_horizon_ms = 0,
    association_notes = undefined,
    expected_lane_count = undefined
) {
    var cfg = calibration_get_density_config();
    var note_times = [];
    var potential_lanes = [];
    var inferred_lane_count = 0;
    // A densidade e a capacidade pertencem somente a aquisicao. A seguranca
    // de associacao precisa cobrir tambem o holdout, onde o resultado e validado.
    var association_source = is_array(association_notes) ? association_notes : notes;

    for (var i = 0; i < array_length(notes); i++) {
        var note_data = notes[i];

        if (is_array(note_data) && array_length(note_data) >= 1) {
            array_push(note_times, max(0, note_data[0]));

            if (array_length(note_data) >= 2) {
                var lane_value = note_data[1];
                if (
                    is_real(lane_value) &&
                    lane_value >= 0 &&
                    lane_value == floor(lane_value)
                ) {
                    inferred_lane_count = max(
                        inferred_lane_count,
                        lane_value + 1
                    );
                }
                var lane_seen = false;
                for (var lane_i = 0; lane_i < array_length(potential_lanes); lane_i++) {
                    if (potential_lanes[lane_i] == lane_value) {
                        lane_seen = true;
                        break;
                    }
                }
                if (!lane_seen) {
                    array_push(potential_lanes, lane_value);
                }
            }
        }
    }
    var resolved_expected_lane_count =
        !is_undefined(expected_lane_count) &&
        is_real(expected_lane_count) &&
        expected_lane_count >= 1
        ? max(1, floor(expected_lane_count))
        : max(1, inferred_lane_count);

    array_sort(note_times, true);

    // Acordes representam um unico onset temporal para a inferencia estatistica.
    var unique_note_times = [];
    for (var onset_i = 0; onset_i < array_length(note_times); onset_i++) {
        var onset_time = note_times[onset_i];
        if (array_length(unique_note_times) <= 0 || onset_time - unique_note_times[array_length(unique_note_times) - 1] > cfg.onset_merge_tolerance_ms) {
            array_push(unique_note_times, onset_time);
        }
    }
    note_times = unique_note_times;

    var density_values = [];
    var preferred_count = 0;
    var window_seconds = max(1, cfg.window_ms) / 1000;

    for (var j = 0; j < array_length(note_times); j++) {
        var event_count = calibration_count_events_in_window(note_times, note_times[j], cfg.window_ms);
        var density = event_count / window_seconds;
        array_push(density_values, density);

        if (density <= cfg.preferred_max_density) {
            preferred_count += 1;
        }
    }

    var has_enough_notes = array_length(note_times) >= cfg.min_notes_for_density;
    var active_max_density = cfg.preferred_max_density;
    var using_fallback = false;
    var minimum_density = 0;
    var maximum_density = 0;
    var sorted_densities = [];

    if (array_length(density_values) > 0) {
        sorted_densities = array_create(array_length(density_values), 0);
        array_copy(sorted_densities, 0, density_values, 0, array_length(density_values));
        array_sort(sorted_densities, true);
        minimum_density = sorted_densities[0];
        maximum_density = sorted_densities[array_length(sorted_densities) - 1];
    }

    if (has_enough_notes && preferred_count <= 0 && array_length(sorted_densities) > 0) {
        var fallback_index = floor((array_length(sorted_densities) - 1) * cfg.fallback_lightest_ratio);
        fallback_index = clamp(fallback_index, 0, array_length(sorted_densities) - 1);
        active_max_density = min(cfg.fallback_max_density, sorted_densities[fallback_index]);
        using_fallback = true;
    }

    var has_usable_sections = !has_enough_notes || preferred_count > 0 || minimum_density <= active_max_density;
    var milestone_config = calibration_get_milestone_config();
    var required_anchor_count = milestone_config.sample_targets[array_length(milestone_config.sample_targets) - 1];
    var required_lane_count = milestone_config.min_lane_coverage[array_length(milestone_config.min_lane_coverage) - 1];
    // O pior caso nominal reserva lotes coarse e as notas ja spawnadas que ainda
    // carregam o snapshot anterior quando um ajuste future-only entra em vigor.
    // Um lote coarse robusto estima diretamente a faixa inteira. Sao
    // reservados dois horizontes: coarse->burn-in e burn-in->confirmacao.
    var coarse_batches_for_full_range =
        milestone_config.coarse_confirmation_blocks;
    var application_horizon_anchor_reserve_per_adjustment = ceil(
        max(0, application_horizon_ms) /
        max(1, cfg.min_anchor_gap_ms)
    );
    var application_horizon_anchor_reserve =
        application_horizon_anchor_reserve_per_adjustment *
        milestone_config.future_only_adjustment_reserve_count;
    var fine_recenter_sample_reserve = milestone_config.sample_targets[0];
    var full_range_required_anchor_count =
        required_anchor_count +
        (coarse_batches_for_full_range * milestone_config.coarse_sample_target) +
        fine_recenter_sample_reserve +
        application_horizon_anchor_reserve;
    // No pior caso, somente o sufixo posterior a Coarse, burn-in e horizontes
    // future-only pode alimentar as 32 evidencias finais.
    var full_range_prefix_reserve_count =
        full_range_required_anchor_count - required_anchor_count;
    var required_fine_samples_per_lane =
        milestone_config.min_samples_per_lane[
            array_length(milestone_config.min_samples_per_lane) - 1
        ];
    var anchor_candidate_lanes = [];
    var anchor_candidate_safe_offsets_ms = [];
    for (
        var anchor_meta_i = 0;
        anchor_meta_i < array_length(note_times);
        anchor_meta_i++
    ) {
        var onset_candidate_lanes = [];
        var onset_candidate_safe_offsets_ms = [];
        for (
            var representative_search_i = 0;
            representative_search_i < array_length(notes);
            representative_search_i++
        ) {
            var candidate_note = notes[representative_search_i];
            if (
                is_array(candidate_note) &&
                array_length(candidate_note) >= 2 &&
                abs(candidate_note[0] - note_times[anchor_meta_i]) <=
                    cfg.onset_merge_tolerance_ms
            ) {
                var candidate_lane = candidate_note[1];
                if (
                    !is_real(candidate_lane) ||
                    candidate_lane != floor(candidate_lane) ||
                    candidate_lane < 0 ||
                    candidate_lane >= resolved_expected_lane_count
                ) {
                    continue;
                }
                var candidate_lane_seen = false;
                for (
                    var onset_lane_i = 0;
                    onset_lane_i < array_length(onset_candidate_lanes);
                    onset_lane_i++
                ) {
                    if (onset_candidate_lanes[onset_lane_i] == candidate_lane) {
                        candidate_lane_seen = true;
                        break;
                    }
                }
                if (!candidate_lane_seen) {
                    array_push(onset_candidate_lanes, candidate_lane);
                    array_push(
                        onset_candidate_safe_offsets_ms,
                        calibration_get_note_association_safe_offset(
                            candidate_note,
                            association_source
                        )
                    );
                }
            }
        }
        array_push(anchor_candidate_lanes, onset_candidate_lanes);
        array_push(
            anchor_candidate_safe_offsets_ms,
            onset_candidate_safe_offsets_ms
        );
    }

    // Notas que existem apenas na fonte completa pertencem ao holdout. Todas
    // precisam ser seguras, pois o holdout nao pode escolher uma nota vizinha.
    var holdout_association_safe_offset_ms = 1000000000;
    var holdout_association_note_count = 0;
    for (
        var association_note_i = 0;
        association_note_i < array_length(association_source);
        association_note_i++
    ) {
        var association_note = association_source[association_note_i];
        if (!is_array(association_note) || array_length(association_note) < 2) {
            continue;
        }
        var belongs_to_acquisition = false;
        for (var acquisition_note_i = 0; acquisition_note_i < array_length(notes); acquisition_note_i++) {
            var acquisition_note = notes[acquisition_note_i];
            if (
                is_array(acquisition_note) &&
                array_length(acquisition_note) >= 2 &&
                acquisition_note[1] == association_note[1] &&
                abs(acquisition_note[0] - association_note[0]) <=
                    cfg.onset_merge_tolerance_ms
            ) {
                belongs_to_acquisition = true;
                break;
            }
        }
        if (!belongs_to_acquisition) {
            holdout_association_note_count += 1;
            holdout_association_safe_offset_ms = min(
                holdout_association_safe_offset_ms,
                calibration_get_note_association_safe_offset(
                    association_note,
                    association_source
                )
            );
        }
    }
    if (holdout_association_note_count <= 0) {
        holdout_association_safe_offset_ms =
            milestone_config.max_total_offset_ms;
    }
    var eligible_anchor_count = 0;
    var eligible_lanes = [];
    var eligible_anchor_times = [];
    var eligible_anchor_lanes = [];
    var eligible_anchor_counts_by_lane = array_create(
        resolved_expected_lane_count,
        0
    );
    var fine_suffix_anchor_counts_by_lane = array_create(
        resolved_expected_lane_count,
        0
    );
    var minimum_eligible_association_safe_offset_ms = 1000000000;
    var last_eligible_time = -1000000000;
    var sample_window_times = [];

    if (has_usable_sections) {
        for (var anchor_i = 0; anchor_i < array_length(note_times); anchor_i++) {
            var density_allowed = !has_enough_notes || density_values[anchor_i] <= active_max_density;
            // Um acorde continua valendo um unico onset. Entre suas lanes
            // inequivocas, a menos representada e escolhida deterministicamente
            // para que acordes nao inflem N nem excluam lanes do preflight.
            var representative_lane = undefined;
            var representative_association_safe_offset_ms = 0;
            var representative_lane_count = 1000000000;
            var onset_lanes = anchor_candidate_lanes[anchor_i];
            var onset_safe_offsets =
                anchor_candidate_safe_offsets_ms[anchor_i];
            for (
                var representative_i = 0;
                representative_i < array_length(onset_lanes);
                representative_i++
            ) {
                var onset_lane = onset_lanes[representative_i];
                var onset_safe_offset_ms =
                    onset_safe_offsets[representative_i];
                if (
                    onset_safe_offset_ms <
                    milestone_config.declared_max_offset_ms
                ) {
                    continue;
                }
                var onset_lane_count =
                    eligible_anchor_counts_by_lane[onset_lane];
                if (
                    onset_lane_count < representative_lane_count ||
                    (
                        onset_lane_count == representative_lane_count &&
                        (
                            is_undefined(representative_lane) ||
                            onset_lane < representative_lane
                        )
                    )
                ) {
                    representative_lane = onset_lane;
                    representative_association_safe_offset_ms =
                        onset_safe_offset_ms;
                    representative_lane_count = onset_lane_count;
                }
            }
            var association_allowed =
                !is_undefined(representative_lane) &&
                representative_association_safe_offset_ms >=
                milestone_config.declared_max_offset_ms;
            var sample_cutoff = note_times[anchor_i] - cfg.sample_window_ms;
            var filtered_sample_times = [];
            for (var sample_time_i = 0; sample_time_i < array_length(sample_window_times); sample_time_i++) {
                if (sample_window_times[sample_time_i] >= sample_cutoff) {
                    array_push(filtered_sample_times, sample_window_times[sample_time_i]);
                }
            }
            if (density_allowed) {
                // O buffer registra a tentativa antes de decidir se a densidade curta a rejeita.
                array_push(filtered_sample_times, note_times[anchor_i]);
            }
            sample_window_times = filtered_sample_times;
            var sample_density = array_length(sample_window_times) / (max(1, cfg.sample_window_ms) / 1000);
            var sample_density_allowed = !density_allowed || sample_density <= cfg.sample_max_density;
            var gap_allowed = note_times[anchor_i] - last_eligible_time >= cfg.min_anchor_gap_ms;
            if (
                density_allowed &&
                sample_density_allowed &&
                gap_allowed &&
                association_allowed
            ) {
                var eligible_anchor_index = eligible_anchor_count;
                eligible_anchor_count += 1;
                last_eligible_time = note_times[anchor_i];
                array_push(eligible_anchor_times, note_times[anchor_i]);
                minimum_eligible_association_safe_offset_ms = min(
                    minimum_eligible_association_safe_offset_ms,
                    representative_association_safe_offset_ms
                );

                array_push(eligible_anchor_lanes, representative_lane);
                if (
                    is_real(representative_lane) &&
                    representative_lane == floor(representative_lane) &&
                    representative_lane >= 0 &&
                    representative_lane < resolved_expected_lane_count
                ) {
                    eligible_anchor_counts_by_lane[
                        representative_lane
                    ] += 1;
                    if (
                        eligible_anchor_index >=
                        full_range_prefix_reserve_count
                    ) {
                        fine_suffix_anchor_counts_by_lane[
                            representative_lane
                        ] += 1;
                    }
                    var representative_seen = false;
                    for (
                        var eligible_lane_i = 0;
                        eligible_lane_i < array_length(eligible_lanes);
                        eligible_lane_i++
                    ) {
                        if (
                            eligible_lanes[eligible_lane_i] ==
                            representative_lane
                        ) {
                            representative_seen = true;
                            break;
                        }
                    }
                    if (!representative_seen) {
                        array_push(eligible_lanes, representative_lane);
                    }
                }
            }
        }
    }
    var minimum_same_lane_gap_ms = 1000000000;
    for (var gap_i = 0; gap_i < array_length(association_source); gap_i++) {
        var gap_note_a = association_source[gap_i];
        if (!is_array(gap_note_a) || array_length(gap_note_a) < 2) {
            continue;
        }
        for (var gap_j = gap_i + 1; gap_j < array_length(association_source); gap_j++) {
            var gap_note_b = association_source[gap_j];
            if (
                is_array(gap_note_b) &&
                array_length(gap_note_b) >= 2 &&
                gap_note_a[1] == gap_note_b[1]
            ) {
                var same_lane_gap = abs(gap_note_b[0] - gap_note_a[0]);
                if (same_lane_gap > cfg.onset_merge_tolerance_ms) {
                    minimum_same_lane_gap_ms = min(minimum_same_lane_gap_ms, same_lane_gap);
                }
            }
        }
    }
    var raw_association_safe_offset_ms =
        minimum_eligible_association_safe_offset_ms >= 1000000000
        ? 0
        : min(
            minimum_eligible_association_safe_offset_ms,
            holdout_association_safe_offset_ms
        );
    var association_safe_offset_ms = min(
        raw_association_safe_offset_ms,
        milestone_config.declared_max_offset_ms
    );
    var association_gate_max_correction_ms = min(
        raw_association_safe_offset_ms,
        milestone_config.max_total_offset_ms
    );

    var eligible_lane_quota_met = true;
    var fine_suffix_lane_quota_met = true;
    for (
        var quota_lane_i = 0;
        quota_lane_i < resolved_expected_lane_count;
        quota_lane_i++
    ) {
        if (
            eligible_anchor_counts_by_lane[quota_lane_i] <
            required_fine_samples_per_lane
        ) {
            eligible_lane_quota_met = false;
        }
        if (
            fine_suffix_anchor_counts_by_lane[quota_lane_i] <
            required_fine_samples_per_lane
        ) {
            fine_suffix_lane_quota_met = false;
        }
    }
    var lane_requirement_met =
        array_length(eligible_lanes) >= required_lane_count &&
        eligible_lane_quota_met;
    var association_requirement_met =
        association_safe_offset_ms >= milestone_config.declared_max_offset_ms;
    var available_coarse_batches = floor(
        max(
            0,
            eligible_anchor_count -
            required_anchor_count -
            fine_recenter_sample_reserve -
            application_horizon_anchor_reserve
        ) /
        milestone_config.coarse_sample_target
    );
    var supported_max_offset_ms = eligible_anchor_count >= required_anchor_count && lane_requirement_met
        ? min(
            association_safe_offset_ms,
            available_coarse_batches >=
                milestone_config.coarse_confirmation_blocks
                ? milestone_config.declared_max_offset_ms
                : milestone_config.fine_entry_window_ms
        )
        : 0;

    return {
        enabled: cfg.enabled && has_enough_notes,
        note_times: note_times,
        eligible_anchor_times: eligible_anchor_times,
        eligible_anchor_lanes: eligible_anchor_lanes,
        anchor_candidate_lanes: anchor_candidate_lanes,
        anchor_candidate_safe_offsets_ms:
            anchor_candidate_safe_offsets_ms,
        window_ms: cfg.window_ms,
        preferred_max_density: cfg.preferred_max_density,
        fallback_max_density: cfg.fallback_max_density,
        active_max_density: active_max_density,
        minimum_density: minimum_density,
        maximum_density: maximum_density,
        has_usable_sections: has_usable_sections,
        eligible_anchor_count: eligible_anchor_count,
        required_anchor_count: required_anchor_count,
        full_range_required_anchor_count: full_range_required_anchor_count,
        coarse_batches_for_full_range: coarse_batches_for_full_range,
        application_horizon_ms: max(0, application_horizon_ms),
        application_horizon_anchor_reserve: application_horizon_anchor_reserve,
        application_horizon_anchor_reserve_per_adjustment: application_horizon_anchor_reserve_per_adjustment,
        future_only_adjustment_reserve_count: milestone_config.future_only_adjustment_reserve_count,
        fine_recenter_sample_reserve: fine_recenter_sample_reserve,
        full_range_prefix_reserve_count: full_range_prefix_reserve_count,
        fine_suffix_anchor_count: max(
            0,
            eligible_anchor_count - full_range_prefix_reserve_count
        ),
        potential_lane_count: array_length(potential_lanes),
        expected_lane_count: resolved_expected_lane_count,
        eligible_lane_count: array_length(eligible_lanes),
        required_lane_count: required_lane_count,
        required_fine_samples_per_lane: required_fine_samples_per_lane,
        eligible_anchor_counts_by_lane: eligible_anchor_counts_by_lane,
        fine_suffix_anchor_counts_by_lane:
            fine_suffix_anchor_counts_by_lane,
        eligible_lane_quota_met: eligible_lane_quota_met,
        fine_suffix_lane_quota_met: fine_suffix_lane_quota_met,
        available_coarse_batches: available_coarse_batches,
        association_note_count: array_length(association_source),
        minimum_same_lane_gap_ms: minimum_same_lane_gap_ms >= 1000000000 ? undefined : minimum_same_lane_gap_ms,
        minimum_eligible_association_safe_offset_ms:
            minimum_eligible_association_safe_offset_ms >= 1000000000
                ? undefined
                : minimum_eligible_association_safe_offset_ms,
        holdout_association_note_count: holdout_association_note_count,
        holdout_association_safe_offset_ms:
            holdout_association_safe_offset_ms,
        raw_association_safe_offset_ms: raw_association_safe_offset_ms,
        association_safe_offset_ms: association_safe_offset_ms,
        association_gate_max_correction_ms: association_gate_max_correction_ms,
        supported_max_offset_ms: supported_max_offset_ms,
        association_requirement_met: association_requirement_met,
        auto_viable:
            eligible_anchor_count >= required_anchor_count &&
            lane_requirement_met &&
            association_requirement_met,
        auto_viable_full_range:
            eligible_anchor_count >= full_range_required_anchor_count &&
            lane_requirement_met &&
            fine_suffix_lane_quota_met &&
            association_requirement_met &&
            supported_max_offset_ms >= milestone_config.declared_max_offset_ms,
        onset_merge_tolerance_ms: cfg.onset_merge_tolerance_ms,
        min_anchor_gap_ms: cfg.min_anchor_gap_ms,
        sample_window_ms: cfg.sample_window_ms,
        sample_max_density: cfg.sample_max_density,
        preferred_sections_found: preferred_count > 0,
        using_fallback: using_fallback,
        last_density: 0,
        last_event_count: 0,
        last_rejected_density: 0,
        rejected_samples: 0
    };
}

/// @function calibration_density_check_sample(context, sample_time_ms, [count_rejection], [lane_value])
/// @description Verifica se a amostra caiu em um trecho suficientemente leve do chart.
/// @param {Struct} context Contexto criado por calibration_create_density_context.
/// @param {Real} sample_time_ms Tempo da amostra.
/// @param {Bool} [count_rejection] Se true, soma rejeicoes no contexto.
/// @param {Real} [lane_value] Quando informado, exige a lane representativa da ancora.
/// @return {Struct} Resultado com accepted, density, threshold e event_count.
function calibration_density_check_sample(
    context,
    sample_time_ms,
    count_rejection = true,
    lane_value = undefined
) {
    if (!is_struct(context) || !context.enabled) {
        return {
            accepted: true,
            density: 0,
            threshold: 0,
            event_count: 0,
            association_anchor_allowed: true,
            lane_anchor_allowed: true
        };
    }

    var event_count = calibration_count_events_in_window(context.note_times, sample_time_ms, context.window_ms);
    var density = event_count / (max(1, context.window_ms) / 1000);
    var association_anchor_allowed = false;
    var lane_anchor_allowed = is_undefined(lane_value);
    var eligible_anchor_times =
        struct_exists(context, "eligible_anchor_times") &&
        is_array(context.eligible_anchor_times)
        ? context.eligible_anchor_times
        : [];
    var eligible_anchor_lanes =
        struct_exists(context, "eligible_anchor_lanes") &&
        is_array(context.eligible_anchor_lanes)
        ? context.eligible_anchor_lanes
        : [];
    for (
        var eligible_i = 0;
        eligible_i < array_length(eligible_anchor_times);
        eligible_i++
    ) {
        if (
            abs(eligible_anchor_times[eligible_i] - sample_time_ms) <=
            context.onset_merge_tolerance_ms
        ) {
            association_anchor_allowed = true;
            lane_anchor_allowed =
                is_undefined(lane_value) ||
                (
                    eligible_i < array_length(eligible_anchor_lanes) &&
                    eligible_anchor_lanes[eligible_i] == lane_value
                );
            break;
        }
    }
    var accepted =
        density <= context.active_max_density &&
        association_anchor_allowed &&
        lane_anchor_allowed;

    context.last_density = density;
    context.last_event_count = event_count;

    if (!accepted && count_rejection) {
        context.last_rejected_density = density;
        context.rejected_samples += 1;
    }

    return {
        accepted: accepted,
        density: density,
        threshold: context.active_max_density,
        event_count: event_count,
        association_anchor_allowed: association_anchor_allowed,
        lane_anchor_allowed: lane_anchor_allowed
    };
}

enum CalibrationProfileMonitorState {
    OBSERVING,
    ATTENTIVE,
    TRANSITIONING
}

/// @function calibration_get_profile_monitor_config()
/// @description Retorna os parametros do monitor responsivo de perfil.
/// @return {Struct} Configuracao do monitor de perfil.
function calibration_get_profile_monitor_config() {
    static _config = {
        enabled: true,
        sample_window: 12,
        min_samples_before_attention: 4,
        alert_threshold_ms: 22,
        return_threshold_ms: 10,
        confirm_samples: 2,
        max_jitter_ms: 18,
        micro_adjust_step_ms: 5,
        micro_adjust_deadband_ms: 1.5,
        min_samples_between_adjustments: 1,
        max_live_shift_ms: 40
    };

    return _config;
}

/// @function calibration_profile_monitor_state_name(state)
/// @description Converte o estado interno do monitor em texto curto para HUD/log.
/// @param {Real} state Estado do monitor.
/// @return {String} Nome legivel do estado.
function calibration_profile_monitor_state_name(state) {
    switch (state) {
        case CalibrationProfileMonitorState.OBSERVING:
            return "observando";

        case CalibrationProfileMonitorState.ATTENTIVE:
            return "atento";

        case CalibrationProfileMonitorState.TRANSITIONING:
            return "ajustando";
    }

    return "inativo";
}

/// @function calibration_profile_monitor_copy_recent_samples(samples, max_count)
/// @description Copia apenas a janela recente usada pelo monitor.
/// @param {Array<Real>} samples Amostras de offset observadas.
/// @param {Real} max_count Tamanho maximo da janela.
/// @return {Array<Real>} Janela copiada.
function calibration_profile_monitor_copy_recent_samples(samples, max_count) {
    var copied = [];

    if (!is_array(samples)) {
        return copied;
    }

    var count = array_length(samples);
    var start_index = max(0, count - max(1, max_count));

    for (var i = start_index; i < count; i++) {
        array_push(copied, samples[i]);
    }

    return copied;
}

/// @function calibration_profile_monitor_mad(samples, center_value)
/// @description Calcula dispersao robusta pela mediana dos desvios absolutos.
/// @param {Array<Real>} samples Amostras recentes.
/// @param {Real} center_value Centro usado para medir desvio.
/// @return {Real} MAD em milissegundos.
function calibration_profile_monitor_mad(samples, center_value) {
    var deviations = [];

    for (var i = 0; i < array_length(samples); i++) {
        array_push(deviations, abs(samples[i] - center_value));
    }

    if (array_length(deviations) <= 0) {
        return 0;
    }

    return median_array(deviations);
}

/// @function calibration_profile_observation_create_state([window_size])
/// @description Cria um estado passivo para relatorio sem aprender, aplicar ou salvar perfis.
/// @param {Real} [window_size] Tamanho da janela recente usada para mediana e jitter.
/// @return {Struct} Estado de observacao.
function calibration_profile_observation_create_state(window_size = undefined) {
    var cfg = calibration_get_profile_monitor_config();
    return {
        samples: [],
        sample_times: [],
        sample_count: 0,
        sample_window: is_undefined(window_size) ? cfg.sample_window : max(1, window_size),
        has_samples: false,
        observed_offset: undefined,
        jitter_ms: undefined,
        last_update_text: "Aguardando amostras confiaveis."
    };
}

/// @function calibration_profile_observation_record_sample(state, diff_ms, timestamp)
/// @description Atualiza apenas a estatistica observada; nao cria perfil nem altera offset.
/// @param {Struct} state Estado criado por calibration_profile_observation_create_state.
/// @param {Real} diff_ms Diferenca observada do julgamento.
/// @param {Real} timestamp Tempo da musica em milissegundos.
/// @return {Bool} True quando a amostra foi registrada.
function calibration_profile_observation_record_sample(state, diff_ms, timestamp) {
    if (!is_struct(state)) {
        return false;
    }

    var cfg = calibration_get_profile_monitor_config();
    var window_size = struct_exists(state, "sample_window") ? state.sample_window : cfg.sample_window;
    array_push(state.samples, diff_ms);
    array_push(state.sample_times, timestamp);

    state.samples = calibration_profile_monitor_copy_recent_samples(state.samples, window_size);
    state.sample_times = calibration_profile_monitor_copy_recent_samples(state.sample_times, window_size);
    state.sample_count += 1;
    state.has_samples = array_length(state.samples) > 0;

    if (state.has_samples) {
        state.observed_offset = median_array(state.samples);
        state.jitter_ms = calibration_profile_monitor_mad(state.samples, state.observed_offset);
        state.last_update_text =
            "Observacao passiva: " +
            string_format(state.observed_offset, 0, 2) +
            " ms, jitter " +
            string_format(state.jitter_ms, 0, 2) +
            " ms.";
    }

    return true;
}

/// @function calibration_profile_monitor_create(profile_offset, current_offset, [config], [seed_samples])
/// @description Cria um monitor que observa um perfil e faz microajustes quando a divergencia persiste.
/// @param {Real|Undefined} profile_offset Offset do perfil escolhido.
/// @param {Real} current_offset Offset de perfil atualmente aplicado.
/// @param {Struct} [config] Configuracao opcional.
/// @param {Array<Real>} [seed_samples] Amostras ja coletadas para iniciar a janela.
/// @return {Struct} Estado do monitor de perfil.
function calibration_profile_monitor_create(profile_offset, current_offset, config = undefined, seed_samples = undefined) {
    var cfg = is_undefined(config) ? calibration_get_profile_monitor_config() : config;
    var has_profile = !is_undefined(profile_offset);
    var recent_samples = calibration_profile_monitor_copy_recent_samples(seed_samples, cfg.sample_window);
    var observed_offset = (array_length(recent_samples) > 0)
        ? median_array(recent_samples)
        : (has_profile ? profile_offset : current_offset);
    var initial_state = CalibrationProfileMonitorState.OBSERVING;
    var initial_target = has_profile ? profile_offset : current_offset;

    if (has_profile && abs(profile_offset - current_offset) > cfg.micro_adjust_deadband_ms) {
        initial_state = CalibrationProfileMonitorState.TRANSITIONING;
    }

    return {
        enabled: cfg.enabled,
        config: cfg,
        has_profile: has_profile,
        profile_offset: has_profile ? profile_offset : current_offset,
        start_offset: current_offset,
        current_offset: current_offset,
        target_offset: initial_target,
        observed_offset: observed_offset,
        drift_from_profile: observed_offset - (has_profile ? profile_offset : current_offset),
        jitter_ms: calibration_profile_monitor_mad(recent_samples, observed_offset),
        samples: recent_samples,
        total_samples: array_length(recent_samples),
        state: initial_state,
        attentive_confirmations: 0,
        drift_direction: 0,
        last_adjust_total_samples: 0,
        last_adjustment_ms: 0,
        applied_shift_ms: 0,
        persist_pending: false,
        last_update_text: has_profile
            ? "Perfil em observacao."
            : "Aguardando perfil confiavel."
    };
}

/// @function calibration_profile_monitor_update(monitor, sample_diff_ms, current_offset)
/// @description Atualiza a maquina observando/atento/ajustando e retorna o microajuste recomendado.
/// @param {Struct} monitor Estado criado por calibration_profile_monitor_create.
/// @param {Real} sample_diff_ms Nova amostra observada.
/// @param {Real} current_offset Offset de perfil aplicado no momento.
/// @return {Struct} Resultado com ajuste, estado e motivo.
function calibration_profile_monitor_update(monitor, sample_diff_ms, current_offset) {
    if (!is_struct(monitor)) {
        return {
            adjustment: 0,
            changed: false,
            state_changed: false,
            old_state: CalibrationProfileMonitorState.OBSERVING,
            new_state: CalibrationProfileMonitorState.OBSERVING,
            observed_offset_ms: current_offset,
            drift_from_profile_ms: 0,
            jitter_ms: 0,
            reason: "monitor_invalid"
        };
    }

    var cfg = monitor.config;
    var old_state = monitor.state;
    var reason = "";
    var adjustment = 0;

    if (!monitor.enabled || !monitor.has_profile) {
        return {
            adjustment: 0,
            changed: false,
            state_changed: false,
            old_state: old_state,
            new_state: monitor.state,
            observed_offset_ms: monitor.observed_offset,
            drift_from_profile_ms: monitor.drift_from_profile,
            jitter_ms: monitor.jitter_ms,
            reason: "monitor_disabled"
        };
    }

    array_push(monitor.samples, sample_diff_ms);
    monitor.samples = calibration_profile_monitor_copy_recent_samples(monitor.samples, cfg.sample_window);
    monitor.total_samples += 1;
    monitor.current_offset = current_offset;

    var sample_count = array_length(monitor.samples);
    var observed_offset = median_array(monitor.samples);
    var jitter_ms = calibration_profile_monitor_mad(monitor.samples, observed_offset);
    var drift_from_profile = observed_offset - monitor.profile_offset;
    var abs_drift = abs(drift_from_profile);
    var signal_stable = jitter_ms <= cfg.max_jitter_ms;
    var drift_direction = sign(drift_from_profile);

    monitor.observed_offset = observed_offset;
    monitor.jitter_ms = jitter_ms;
    monitor.drift_from_profile = drift_from_profile;

    if (sample_count < cfg.min_samples_before_attention) {
        monitor.last_update_text = "Perfil em observacao: " + string(sample_count) + "/" + string(cfg.min_samples_before_attention) + " amostras.";

        return {
            adjustment: 0,
            changed: false,
            state_changed: false,
            old_state: old_state,
            new_state: monitor.state,
            observed_offset_ms: observed_offset,
            drift_from_profile_ms: drift_from_profile,
            jitter_ms: jitter_ms,
            reason: "warming_up"
        };
    }

    switch (monitor.state) {
        case CalibrationProfileMonitorState.OBSERVING:
            monitor.attentive_confirmations = 0;

            if (signal_stable && abs_drift >= cfg.alert_threshold_ms) {
                monitor.state = CalibrationProfileMonitorState.ATTENTIVE;
                monitor.attentive_confirmations = 1;
                monitor.drift_direction = drift_direction;
                monitor.target_offset = observed_offset;
                reason = "drift_detected";
            }
        break;

        case CalibrationProfileMonitorState.ATTENTIVE:
            if (abs_drift <= cfg.return_threshold_ms) {
                monitor.state = CalibrationProfileMonitorState.OBSERVING;
                monitor.attentive_confirmations = 0;
                monitor.drift_direction = 0;
                monitor.target_offset = monitor.profile_offset;
                reason = "returned_to_profile";
            } else if (signal_stable && abs_drift >= cfg.alert_threshold_ms && drift_direction == monitor.drift_direction) {
                monitor.attentive_confirmations += 1;
                monitor.target_offset = observed_offset;
                reason = "drift_confirming";

                if (monitor.attentive_confirmations >= cfg.confirm_samples) {
                    monitor.state = CalibrationProfileMonitorState.TRANSITIONING;
                    reason = "drift_confirmed";
                }
            } else {
                monitor.attentive_confirmations = max(0, monitor.attentive_confirmations - 1);

                if (monitor.attentive_confirmations <= 0) {
                    monitor.state = CalibrationProfileMonitorState.OBSERVING;
                    monitor.drift_direction = 0;
                    monitor.target_offset = monitor.profile_offset;
                    reason = "drift_inconsistent";
                }
            }
        break;

        case CalibrationProfileMonitorState.TRANSITIONING:
            if (signal_stable && abs_drift >= cfg.return_threshold_ms) {
                monitor.target_offset = observed_offset;
                monitor.drift_direction = drift_direction;
            }
        break;
    }

    if (monitor.state == CalibrationProfileMonitorState.TRANSITIONING) {
        var samples_since_adjust = monitor.total_samples - monitor.last_adjust_total_samples;
        var delta_to_target = monitor.target_offset - current_offset;

        if (samples_since_adjust >= cfg.min_samples_between_adjustments && abs(delta_to_target) > cfg.micro_adjust_deadband_ms) {
            adjustment = clamp(delta_to_target, -cfg.micro_adjust_step_ms, cfg.micro_adjust_step_ms);

            var next_offset = current_offset + adjustment;
            var total_shift = next_offset - monitor.start_offset;

            if (abs(total_shift) > cfg.max_live_shift_ms) {
                next_offset = monitor.start_offset + (sign(total_shift) * cfg.max_live_shift_ms);
                adjustment = next_offset - current_offset;
                reason = "live_shift_capped";
            }

            if (abs(adjustment) > 0) {
                monitor.current_offset = current_offset + adjustment;
                monitor.applied_shift_ms = monitor.current_offset - monitor.start_offset;
                monitor.last_adjustment_ms = adjustment;
                monitor.last_adjust_total_samples = monitor.total_samples;
                monitor.persist_pending = true;

                if (string_length(reason) <= 0) {
                    reason = "micro_adjustment";
                }
            }
        }

        if (abs(monitor.target_offset - monitor.current_offset) <= cfg.micro_adjust_deadband_ms) {
            monitor.profile_offset = monitor.target_offset;
            monitor.state = CalibrationProfileMonitorState.OBSERVING;
            monitor.attentive_confirmations = 0;
            monitor.drift_direction = 0;

            if (string_length(reason) <= 0) {
                reason = "target_reached";
            }
        }
    }

    monitor.last_update_text =
        "Perfil " +
        calibration_profile_monitor_state_name(monitor.state) +
        ": alvo " +
        string_format(monitor.target_offset, 0, 2) +
        " ms, observado " +
        string_format(observed_offset, 0, 2) +
        " ms.";

    var state_changed = old_state != monitor.state;

    return {
        adjustment: adjustment,
        changed: state_changed || abs(adjustment) > 0 || string_length(reason) > 0,
        state_changed: state_changed,
        old_state: old_state,
        new_state: monitor.state,
        observed_offset_ms: observed_offset,
        drift_from_profile_ms: drift_from_profile,
        jitter_ms: jitter_ms,
        reason: reason
    };
}

/// @function calibration_apply_temporary_session_offset(state, target_delta_ms, has_active_profile, [max_adjustment_ms], [deadband_ms])
/// @description Move o offset temporario de sessao em direcao ao alvo sem salvar no INI.
/// @param {Struct} state Estado da auto calibracao.
/// @param {Real} target_delta_ms Delta desejado em relacao ao offset de musica persistido.
/// @param {Bool} has_active_profile Se true, o perfil ja esta cuidando do contexto.
/// @param {Real} [max_adjustment_ms] Limite desta aplicacao; por padrao usa o passo gradual.
/// @param {Real} [deadband_ms] Deadband desta aplicacao; zero permite congelar exatamente o candidato final.
/// @return {Struct} Resultado do ajuste temporario.
function calibration_apply_temporary_session_offset(state, target_delta_ms, has_active_profile, max_adjustment_ms = undefined, deadband_ms = undefined) {
    var cfg = calibration_get_session_offset_config();

    if (!is_struct(state) || !cfg.enabled || has_active_profile) {
        return {
            changed: false,
            adjustment_ms: 0,
            offset_ms: is_struct(state) && struct_exists(state, "live_session_offset") ? state.live_session_offset : 0,
            target_ms: target_delta_ms,
            reason: has_active_profile ? "profile_active" : "disabled"
        };
    }

    var previous_offset = struct_exists(state, "live_session_offset") ? state.live_session_offset : 0;
    var clamped_target = clamp(target_delta_ms, -cfg.max_shift_ms, cfg.max_shift_ms);
    var delta = clamped_target - previous_offset;

    if (!struct_exists(state, "live_session_adjustment_count")) {
        state.live_session_adjustment_count = 0;
    }

    state.live_session_target_offset = clamped_target;

    var active_deadband_ms = is_undefined(deadband_ms)
        ? cfg.deadband_ms
        : max(0, deadband_ms);
    if (abs(delta) <= active_deadband_ms) {
        state.live_session_last_adjustment = 0;
        state.live_session_offset_ready = abs(previous_offset) > cfg.deadband_ms;
        return {
            changed: false,
            adjustment_ms: 0,
            offset_ms: previous_offset,
            target_ms: clamped_target,
            reason: "deadband"
        };
    }

    var adjustment_limit = is_undefined(max_adjustment_ms)
        ? cfg.step_ms
        : clamp(max_adjustment_ms, 0, cfg.max_shift_ms);
    var adjustment = clamp(delta, -adjustment_limit, adjustment_limit);
    var next_offset = clamp(previous_offset + adjustment, -cfg.max_shift_ms, cfg.max_shift_ms);

    state.live_session_offset = next_offset;
    state.live_session_last_adjustment = next_offset - previous_offset;
    state.live_session_offset_ready = abs(next_offset) > cfg.deadband_ms;
    state.live_session_adjustment_count += (abs(state.live_session_last_adjustment) > 0) ? 1 : 0;

    return {
        changed: abs(state.live_session_last_adjustment) > 0,
        adjustment_ms: state.live_session_last_adjustment,
        offset_ms: state.live_session_offset,
        target_ms: clamped_target,
        reason: "checkpoint_temporary"
    };
}

/// @function calibration_transfer_live_session_offset_to_profile(state, profile_adjustment_ms)
/// @description Reduz o offset temporario enquanto o perfil absorve a mesma correcao ao vivo.
/// @param {Struct} state Estado da auto calibracao.
/// @param {Real} profile_adjustment_ms Ajuste aplicado ao offset de perfil.
/// @return {Struct} Resultado da transferencia.
function calibration_transfer_live_session_offset_to_profile(state, profile_adjustment_ms) {
    if (!is_struct(state) || !struct_exists(state, "live_session_offset") || abs(profile_adjustment_ms) <= 0) {
        return {
            changed: false,
            offset_ms: is_struct(state) && struct_exists(state, "live_session_offset") ? state.live_session_offset : 0,
            adjustment_ms: 0
        };
    }

    var cfg = calibration_get_session_offset_config();
    var previous_offset = state.live_session_offset;
    var next_offset = previous_offset - profile_adjustment_ms;

    if (sign(previous_offset) != 0 && sign(next_offset) != sign(previous_offset)) {
        next_offset = 0;
    }

    next_offset = clamp(next_offset, -cfg.max_shift_ms, cfg.max_shift_ms);
    state.live_session_offset = next_offset;
    state.live_session_last_adjustment = next_offset - previous_offset;
    state.live_session_offset_ready = abs(next_offset) > cfg.deadband_ms;

    return {
        changed: abs(next_offset - previous_offset) > 0,
        offset_ms: next_offset,
        adjustment_ms: next_offset - previous_offset
    };
}

/// @function calibration_create_state(chart_id, base_offset)
/// @description Cria o estado da auto calibração para um chart.
/// @param {String} chart_id Identificador do chart.
/// @param {Real} base_offset Offset inicial.
/// @return {Struct} Estado inicializado.
function calibration_create_state(chart_id, base_offset) {
    var milestone_config = calibration_get_milestone_config();

    return {
        chart_id: chart_id,
        initial_music_offset: base_offset,
        expected_lane_count:
            variable_global_exists("lane_count")
                ? max(1, floor(global.lane_count))
                : 4,
        diff_buffer: [],
        diff_buffer_times: [],
        diff_buffer_lanes: [],
        diff_time_window: [],
        coarse_state: {
            diff_buffer: [],
            diff_buffer_times: [],
            diff_buffer_lanes: [],
            diff_time_window: [],
            pending_candidate_offset_ms: undefined,
            pending_block_count: 0,
            last_block_result: {}
        },
        coarse_adjustment_count: 0,
        last_coarse_result: {},
        milestones: milestone_config.sample_targets,
        stage: 0,
        last_applied_offset: base_offset,
        pending_offset: base_offset,
        pending_offset_ready: false,
        live_session_offset: 0,
        live_session_target_offset: 0,
        live_session_offset_ready: false,
        live_session_last_adjustment: 0,
        live_session_adjustment_count: 0,
        started_with_profile: false,
        profile_resolved_this_session: false,
        profile_resolution_source: "",
        profile_context_offset: undefined,
        music_offset_deferred_by_profile: false,
        last_update_text: "",
        last_confidence: {},
        saturated: false,
        inconclusive: false,
        preflight_passed: true,
        preflight_reason: "",
        density_context: undefined,
        last_calibration_onset_time_ms: -1000000000,
        fine_evidence_reset_count: 0,
        fine_evidence_reset_reason: "",
        fine_epoch_timeline_version: 0,
        complete: false,
        result_saved: false,
        session_result_applied: false,
        persistence_error: "",
        holdout_validation: {
            evaluated: false,
            passed: false,
            reason: "not_evaluated"
        }
    };
}

/// @function calibration_reset_fine_evidence(state, next_stage, timeline_version, reason)
/// @description Descarta evidencias Fine de um alvo antigo antes de confirmar um novo regime temporal.
/// @param {Struct} state Estado da auto calibracao.
/// @param {Real} next_stage Proximo marco a exigir depois do reset.
/// @param {Real} timeline_version Versao minima aceita para novas notas.
/// @param {String} reason Motivo auditavel do reset.
/// @return {Bool} true quando o estado foi reiniciado.
function calibration_reset_fine_evidence(state, next_stage, timeline_version, reason) {
    if (!is_struct(state)) {
        return false;
    }

    state.diff_buffer = [];
    state.diff_buffer_times = [];
    state.diff_buffer_lanes = [];
    state.diff_time_window = [];
    if (struct_exists(state, "coarse_state") && is_struct(state.coarse_state)) {
        state.coarse_state.diff_buffer = [];
        state.coarse_state.diff_buffer_times = [];
        state.coarse_state.diff_buffer_lanes = [];
        state.coarse_state.diff_time_window = [];
        state.coarse_state.pending_candidate_offset_ms = undefined;
        state.coarse_state.pending_block_count = 0;
        state.coarse_state.last_block_result = {};
    }
    state.stage = clamp(next_stage, 0, array_length(state.milestones) - 1);
    state.pending_offset_ready = false;
    state.complete = false;
    state.last_confidence = {};
    state.fine_evidence_reset_count += 1;
    state.fine_evidence_reset_reason = reason;
    state.fine_epoch_timeline_version = timeline_version;
    return true;
}

/// @function calibration_reset_state(chart_id, base_offset)
/// @description Reseta o estado da auto calibração para o chart informado.
/// @param {String} chart_id Identificador do chart.
/// @param {Real} base_offset Offset inicial.
/// @return {Struct} Estado armazenado.
function calibration_reset_state(chart_id, base_offset) {
    var registry = calibration_get_state_registry();
    var state = calibration_create_state(chart_id, base_offset);
    struct_set(registry, string(chart_id), state);
    return state;
}

/// @function calibration_get_state(chart_id, base_offset)
/// @description Retorna o estado atual da auto calibração do chart.
/// @param {String} chart_id Identificador do chart.
/// @param {Real} base_offset Offset inicial em caso de criação.
/// @return {Struct} Estado encontrado ou criado.
function calibration_get_state(chart_id, base_offset) {
    var chart_key = string(chart_id);
    var registry = calibration_get_state_registry();

    if (!struct_exists(registry, chart_key)) {
        struct_set(registry, chart_key, calibration_create_state(chart_key, base_offset));
    }

    return struct_get(registry, chart_key);
}

/// @function calibration_update_profile_from_samples(samples)
/// @description Atualiza ou cria perfis a partir das amostras consolidadas.
/// @param {Array<Real>} samples Amostras coletadas.
/// @return {String} Texto de status da operação.
function calibration_update_profile_from_samples(samples) {
    if (array_length(samples) <= 0) {
        return "";
    }

    var profile_cfg = scr_profiles_get_config();
    var stats = scr_profiles_calculate_stats(samples);
    var profile_offset = struct_exists(stats, "median") ? stats.median : stats.mean;
    var match = scr_profiles_try_match(profile_offset, stats.jitter, profile_cfg.match_threshold_ms, profile_cfg.jitter_blend);

    if (match.matched) {
        return "Perfil atualizado (offset " + string_format(match.offset_ms, 0, 2) + " ms)";
    }

    var learned = scr_profiles_learn_from_song(samples, stats);
    return "Novo perfil criado (offset " + string_format(learned.offset_ms, 0, 2) + " ms)";
}

/// @function calibration_update_profile_from_offset(profile_offset_ms, jitter_ms)
/// @description Atualiza ou cria um perfil a partir de um offset de contexto ja estimado.
/// @param {Real} profile_offset_ms Offset que deve ser aplicado pelo perfil.
/// @param {Real} jitter_ms Jitter observado na janela usada para resolver o perfil.
/// @return {String} Texto de status da operacao.
function calibration_update_profile_from_offset(profile_offset_ms, jitter_ms) {
    profiles_ensure_global();

    var profile_cfg = scr_profiles_get_config();
    var safe_jitter = is_undefined(jitter_ms) ? 0 : jitter_ms;
    var match = scr_profiles_try_match(profile_offset_ms, safe_jitter, profile_cfg.match_threshold_ms, profile_cfg.jitter_blend);

    if (match.matched) {
        var matched_profile = global.offset_profiles[match.index];
        matched_profile.offset_ms = profile_offset_ms;
        matched_profile.jitter_ms = match.jitter_ms;
        matched_profile.uses = max(1, matched_profile.uses);
        global.offset_profiles[match.index] = matched_profile;

        return "Perfil atualizado (offset " + string_format(profile_offset_ms, 0, 2) + " ms)";
    }

    var learned = scr_profiles_learn_from_song(
        [profile_offset_ms],
        {
            mean: profile_offset_ms,
            median: profile_offset_ms,
            jitter: safe_jitter,
            count: 1
        }
    );

    return "Novo perfil criado (offset " + string_format(learned.offset_ms, 0, 2) + " ms)";
}

/// @function calibration_calculate_sample_confidence(state, stage_index)
/// @description Mede estabilidade, concordancia de sinal e cobertura de lanes antes de ajustar.
/// @param {Struct} state Estado com amostras assinadas e lanes.
/// @param {Real} stage_index Marco que esta sendo avaliado.
/// @return {Struct} Diagnostico de confianca usado para aceitar ou adiar o marco.
function calibration_calculate_sample_confidence(state, stage_index) {
    var cfg = calibration_get_milestone_config();
    var safe_stage = clamp(stage_index, 0, array_length(cfg.sample_targets) - 1);
    var samples = is_struct(state) && is_array(state.diff_buffer) ? state.diff_buffer : [];
    var lanes = is_struct(state) && struct_exists(state, "diff_buffer_lanes") && is_array(state.diff_buffer_lanes)
        ? state.diff_buffer_lanes
        : [];
    var count = array_length(samples);

    if (count <= 0) {
        return {
            reliable: false,
            reason: "sem_amostras",
            sample_count: 0,
            signed_median_ms: undefined,
            signed_mad_ms: undefined,
            robust_sigma_ms: undefined,
            sign_agreement: 0,
            lane_coverage: 0
        };
    }

    var signed_median = median_array(samples);
    var deviations = array_create(count, 0);
    var agreeing_signs = 0;
    var near_zero = abs(signed_median) <= cfg.zero_deadband_ms;
    var expected_sign = sign(signed_median);
    var seen_lanes = [];
    var expected_lane_count =
        is_struct(state) && struct_exists(state, "expected_lane_count")
        ? max(1, floor(state.expected_lane_count))
        : 4;
    var lane_sample_counts = array_create(expected_lane_count, 0);

    for (var i = 0; i < count; i++) {
        var sample = samples[i];
        deviations[i] = abs(sample - signed_median);

        if (near_zero || sign(sample) == expected_sign) {
            agreeing_signs += 1;
        }

        if (i < array_length(lanes)) {
            var lane_value = lanes[i];
            if (lane_value >= 0 && lane_value < expected_lane_count) {
                lane_sample_counts[lane_value] += 1;
            }
            var lane_seen = false;
            for (var lane_i = 0; lane_i < array_length(seen_lanes); lane_i++) {
                if (seen_lanes[lane_i] == lane_value) {
                    lane_seen = true;
                    break;
                }
            }
            if (!lane_seen) {
                array_push(seen_lanes, lane_value);
            }
        }
    }

    var signed_mad = median_array(deviations);
    var robust_sigma = signed_mad * 1.4826;
    var sign_agreement = agreeing_signs / max(1, count);
    var lane_coverage = array_length(seen_lanes);
    var required_samples_per_lane = cfg.min_samples_per_lane[safe_stage];
    var lanes_meeting_sample_quota = 0;
    var minimum_observed_lane_sample_count = 1000000000;
    for (var lane_count_i = 0; lane_count_i < expected_lane_count; lane_count_i++) {
        var lane_sample_count = lane_sample_counts[lane_count_i];
        if (lane_sample_count > 0) {
            minimum_observed_lane_sample_count = min(
                minimum_observed_lane_sample_count,
                lane_sample_count
            );
        }
        if (lane_sample_count >= required_samples_per_lane) {
            lanes_meeting_sample_quota += 1;
        }
    }
    if (minimum_observed_lane_sample_count >= 1000000000) {
        minimum_observed_lane_sample_count = 0;
    }
    var enough_samples = count >= cfg.sample_targets[safe_stage];
    var enough_lanes =
        lane_coverage >= cfg.min_lane_coverage[safe_stage] &&
        lanes_meeting_sample_quota >= cfg.min_lane_coverage[safe_stage];
    var stable = robust_sigma <= cfg.max_robust_sigma_ms[safe_stage];
    var signs_agree = near_zero || sign_agreement >= cfg.min_sign_agreement[safe_stage];
    var reliable = enough_samples && enough_lanes && stable && signs_agree;
    var reason = "ok";

    if (!enough_samples) {
        reason = "amostras_insuficientes";
    } else if (!enough_lanes) {
        reason = lane_coverage < cfg.min_lane_coverage[safe_stage]
            ? "cobertura_de_lanes_insuficiente"
            : "quota_por_lane_insuficiente";
    } else if (!stable) {
        reason = "dispersao_alta";
    } else if (!signs_agree) {
        reason = "sinal_inconsistente";
    }

    return {
        reliable: reliable,
        reason: reason,
        sample_count: count,
        signed_median_ms: signed_median,
        signed_mad_ms: signed_mad,
        robust_sigma_ms: robust_sigma,
        sign_agreement: sign_agreement,
        lane_coverage: lane_coverage,
        lane_sample_counts: lane_sample_counts,
        lanes_meeting_sample_quota: lanes_meeting_sample_quota,
        minimum_observed_lane_sample_count:
            minimum_observed_lane_sample_count,
        required_samples: cfg.sample_targets[safe_stage],
        required_lane_coverage: cfg.min_lane_coverage[safe_stage],
        required_samples_per_lane: required_samples_per_lane,
        max_robust_sigma_ms: cfg.max_robust_sigma_ms[safe_stage],
        min_sign_agreement: cfg.min_sign_agreement[safe_stage]
    };
}

/// @function calibration_process_coarse_observations(coarse_state)
/// @description Usa erros amplos apenas para um ajuste temporario; nunca autoriza persistencia.
/// @param {Struct} coarse_state Buffer separado de Bad/Miss por input/Observed.
/// @return {Struct} Candidato temporario e diagnostico.
function calibration_process_coarse_observations(coarse_state) {
    var cfg = calibration_get_milestone_config();
    var required_samples = cfg.coarse_sample_target;
    if (!is_struct(coarse_state) || !is_array(coarse_state.diff_buffer) || array_length(coarse_state.diff_buffer) < required_samples) {
        return {
            ready: false,
            reliable: false,
            reason: "amostras_insuficientes",
            sample_count: is_struct(coarse_state) && is_array(coarse_state.diff_buffer) ? array_length(coarse_state.diff_buffer) : 0
        };
    }

    // Cada avaliacao consome um bloco fechado. Um lote reprovado nao pode ficar
    // no buffer ate que uma unica amostra futura o faca parecer confiavel.
    var block_state = {
        diff_buffer: [],
        diff_buffer_times: [],
        diff_buffer_lanes: [],
        diff_time_window: [],
        expected_lane_count: 4
    };
    for (var block_i = 0; block_i < required_samples; block_i++) {
        array_push(block_state.diff_buffer, coarse_state.diff_buffer[block_i]);
        array_push(
            block_state.diff_buffer_times,
            coarse_state.diff_buffer_times[block_i]
        );
        array_push(
            block_state.diff_buffer_lanes,
            coarse_state.diff_buffer_lanes[block_i]
        );
    }
    var remaining_values = [];
    var remaining_times = [];
    var remaining_lanes = [];
    for (
        var remaining_i = required_samples;
        remaining_i < array_length(coarse_state.diff_buffer);
        remaining_i++
    ) {
        array_push(remaining_values, coarse_state.diff_buffer[remaining_i]);
        array_push(remaining_times, coarse_state.diff_buffer_times[remaining_i]);
        array_push(remaining_lanes, coarse_state.diff_buffer_lanes[remaining_i]);
    }
    coarse_state.diff_buffer = remaining_values;
    coarse_state.diff_buffer_times = remaining_times;
    coarse_state.diff_buffer_lanes = remaining_lanes;
    coarse_state.diff_time_window = [];

    var confidence = calibration_calculate_sample_confidence(block_state, 0);
    var reliable =
        confidence.reliable &&
        confidence.sign_agreement >= cfg.coarse_min_sign_agreement &&
        confidence.robust_sigma_ms <= cfg.coarse_max_robust_sigma_ms;
    if (!reliable) {
        var coarse_reason = confidence.reason;
        if (
            confidence.reliable &&
            confidence.robust_sigma_ms > cfg.coarse_max_robust_sigma_ms
        ) {
            coarse_reason = "dispersao_coarse_alta";
        } else if (
            confidence.reliable &&
            confidence.sign_agreement < cfg.coarse_min_sign_agreement
        ) {
            coarse_reason = "sinal_inconsistente";
        }
        coarse_state.pending_candidate_offset_ms = undefined;
        coarse_state.pending_block_count = 0;
        coarse_state.last_block_result = {
            ready: false,
            reliable: false,
            reason: coarse_reason,
            sample_count: confidence.sample_count,
            confidence: confidence
        };
        return coarse_state.last_block_result;
    }

    var candidate_offset = clamp(
        -confidence.signed_median_ms,
        -cfg.max_total_offset_ms,
        cfg.max_total_offset_ms
    );
    var has_previous_block =
        struct_exists(coarse_state, "pending_candidate_offset_ms") &&
        !is_undefined(coarse_state.pending_candidate_offset_ms);
    if (!has_previous_block) {
        coarse_state.pending_candidate_offset_ms = candidate_offset;
        coarse_state.pending_block_count = 1;
        coarse_state.last_block_result = {
            ready: false,
            reliable: true,
            reason: "aguardando_segundo_bloco_coarse",
            sample_count: confidence.sample_count,
            candidate_offset_ms: candidate_offset,
            required_confirmation_blocks: cfg.coarse_confirmation_blocks,
            confirmed_blocks: 1,
            confidence: confidence
        };
        return coarse_state.last_block_result;
    }

    var previous_candidate = coarse_state.pending_candidate_offset_ms;
    var blocks_agree =
        sign(previous_candidate) == sign(candidate_offset) &&
        abs(previous_candidate - candidate_offset) <=
            cfg.coarse_block_agreement_ms;
    if (!blocks_agree) {
        coarse_state.pending_candidate_offset_ms = candidate_offset;
        coarse_state.pending_block_count = 1;
        coarse_state.last_block_result = {
            ready: false,
            reliable: false,
            reason: "blocos_coarse_divergentes",
            sample_count: confidence.sample_count,
            previous_candidate_offset_ms: previous_candidate,
            candidate_offset_ms: candidate_offset,
            block_agreement_limit_ms: cfg.coarse_block_agreement_ms,
            required_confirmation_blocks: cfg.coarse_confirmation_blocks,
            confirmed_blocks: 1,
            confidence: confidence
        };
        return coarse_state.last_block_result;
    }

    var confirmed_candidate = (previous_candidate + candidate_offset) * 0.5;
    var result = {
        ready: true,
        reliable: true,
        reason: "coarse_two_blocks_temporary_only",
        sample_count: required_samples * cfg.coarse_confirmation_blocks,
        candidate_offset_ms: confirmed_candidate,
        saturated: abs(-confidence.signed_median_ms) > cfg.max_total_offset_ms,
        previous_candidate_offset_ms: previous_candidate,
        current_candidate_offset_ms: candidate_offset,
        required_confirmation_blocks: cfg.coarse_confirmation_blocks,
        confirmed_blocks: cfg.coarse_confirmation_blocks,
        confidence: confidence
    };

    coarse_state.pending_candidate_offset_ms = undefined;
    coarse_state.pending_block_count = 0;
    coarse_state.last_block_result = result;
    return result;
}

/// @function calibration_process_milestones(state, current_offset)
/// @description Processa os marcos da auto calibração e devolve o offset atualizado.
/// @param {Struct} state Estado da auto calibração.
/// @param {Real} current_offset Offset atual.
/// @return {Struct} Struct com offset_auto, changed e completed.
function calibration_process_milestones(state, current_offset, keep_samples_between_stages = true) {
    var changed = false;
    var completed = false;

    if (state.complete) {
        return {
            offset_auto: current_offset,
            changed: false,
            completed: true
        };
    }

    var milestone_config = calibration_get_milestone_config();
    var total_samples = array_length(state.diff_buffer);

    while (state.stage < array_length(state.milestones) && total_samples >= state.milestones[state.stage]) {
        var confidence = calibration_calculate_sample_confidence(state, state.stage);
        state.last_confidence = confidence;
        if (!confidence.reliable) {
            state.last_update_text =
                "Marco adiado por " +
                confidence.reason +
                " (n=" +
                string(confidence.sample_count) +
                ", lanes=" +
                string(confidence.lane_coverage) +
                ", sigma robusto=" +
                string_format(confidence.robust_sigma_ms, 0, 2) +
                " ms).";
            break;
        }

        var median_value = confidence.signed_median_ms;
        var raw_candidate_offset = -median_value;
        if (abs(raw_candidate_offset) > milestone_config.max_total_offset_ms) {
            state.saturated = true;
            state.inconclusive = true;
            state.pending_offset_ready = false;
            state.last_update_text =
                "Estimativa fora da faixa segura (" +
                string_format(raw_candidate_offset, 0, 2) +
                " ms); resultado nao sera persistido.";
            break;
        }
        var clamped_offset = raw_candidate_offset;
        state.saturated = false;
        state.inconclusive = false;

        current_offset = clamped_offset;
        state.last_applied_offset = clamped_offset;
        state.pending_offset = clamped_offset;
        // Marcos intermediarios produzem apenas candidatos temporarios.
        // O sinal de persistencia so fica pronto no marco final de 32 amostras.
        state.pending_offset_ready = state.stage >= array_length(state.milestones) - 1;
        changed = true;

        if (state.stage >= array_length(state.milestones) - 1) {
            state.complete = true;
            completed = true;

            state.last_update_text =
                "Etapa final (" +
                string(state.milestones[state.stage]) +
                " amostras): offset efetivo = " +
                string_format(clamped_offset, 0, 2) +
                " ms (mediana " +
                string_format(median_value, 0, 2) +
                " ms, MAD " +
                string_format(confidence.signed_mad_ms, 0, 2) +
                " ms)." +
                (state.saturated ? " Limite de seguranca atingido." : "");
        } else {
            state.last_update_text =
                "Etapa " +
                string(state.stage + 1) +
                " (" +
                string(state.milestones[state.stage]) +
                " amostras): alvo " +
                string_format(clamped_offset, 0, 2) +
                " ms (concordancia " +
                string_format(confidence.sign_agreement * 100, 0, 1) +
                "%, lanes " +
                string(confidence.lane_coverage) +
                ").";
        }

        state.stage += 1;

        if (!keep_samples_between_stages) {
            state.diff_buffer = [];
            state.diff_buffer_times = [];
            state.diff_buffer_lanes = [];
            state.diff_time_window = [];
            total_samples = 0;
        }
    }

    return {
        offset_auto: current_offset,
        changed: changed,
        completed: completed
    };
}

/// @function diff_buffer_push(v, timestamp, judgement, lane, lane_count, [state], [allow_extended])
/// @description Filtra e registra amostras confiáveis para calibração.
/// @param {Real} v Valor da amostra.
/// @param {Real} timestamp Momento do hit.
/// @param {String} judgement Resultado do hit.
/// @param {Real} lane Lane do hit.
/// @param {Real} lane_count Quantidade de lanes.
/// @param {Struct} [state] Estado-alvo.
/// @param {Bool} [allow_extended] Inclui observacoes inequivocas fora de Perfect/Great.
/// @return {Bool} true quando a amostra foi registrada.
function diff_buffer_push(v, timestamp, judgement, lane, lane_count, state = undefined, allow_extended = false) {
    var density_cfg = calibration_get_density_config();
    var sample_window_ms = density_cfg.sample_window_ms;
    var sample_density_threshold = density_cfg.sample_max_density;
    var minimum_gap_ms = density_cfg.min_anchor_gap_ms;

    var standard_judgement = judgement == "Perfect" || judgement == "Great";
    var extended_judgement = allow_extended && (judgement == "Bad" || judgement == "Miss" || judgement == "Observed");
    if (!standard_judgement && !extended_judgement) {
        return false;
    }

    var target_state = is_undefined(state) ? calibration_get_legacy_diff_state() : state;

    if (!struct_exists(target_state, "diff_time_window") || !is_array(target_state.diff_time_window)) {
        target_state.diff_time_window = [];
    }
    if (!struct_exists(target_state, "diff_buffer_times") || !is_array(target_state.diff_buffer_times)) {
        target_state.diff_buffer_times = [];
    }
    if (!struct_exists(target_state, "diff_buffer") || !is_array(target_state.diff_buffer)) {
        target_state.diff_buffer = [];
    }
    if (!struct_exists(target_state, "diff_buffer_lanes") || !is_array(target_state.diff_buffer_lanes)) {
        target_state.diff_buffer_lanes = [];
    }

    var hit_time = is_undefined(timestamp) ? global.song_time : timestamp;
    var cutoff = hit_time - sample_window_ms;
    var filtered = [];

    for (var i = 0; i < array_length(target_state.diff_time_window); i++) {
        var sample_time = target_state.diff_time_window[i];

        if (is_struct(sample_time) && struct_exists(sample_time, "time")) {
            if (sample_time.time >= cutoff) {
                array_push(filtered, sample_time.time);
            }
        } else if (sample_time >= cutoff) {
            array_push(filtered, sample_time);
        }
    }

    array_push(filtered, hit_time);
    target_state.diff_time_window = filtered;

    var density = array_length(filtered) / (max(1, sample_window_ms) / 1000);
    if (density > sample_density_threshold) {
        if (is_undefined(state)) {
            calibration_sync_legacy_diff_globals(target_state);
        }
        return false;
    }

    var can_use = true;
    if (array_length(target_state.diff_buffer_times) > 0) {
        var last_time = target_state.diff_buffer_times[array_length(target_state.diff_buffer_times) - 1];
        if (hit_time - last_time < minimum_gap_ms) {
            can_use = false;
        }
    }

    if (can_use) {
        array_push(target_state.diff_buffer, v);
        array_push(target_state.diff_buffer_times, hit_time);
        array_push(target_state.diff_buffer_lanes, lane);
    }

    if (is_undefined(state)) {
        calibration_sync_legacy_diff_globals(target_state);
    }

    return can_use;
}
#endregion

#region Fix Offset
/// @function calibration_get_fix_offset_config([min_hits], [max_offset_ms])
/// @description Retorna a configuração compartilhada do fix offset.
/// @return {Struct} Configuração do fix offset.
function calibration_get_fix_offset_config(min_hits = 8, max_offset_ms = 250) {
    return {
        min_hits: min_hits,
        max_offset_ms: max_offset_ms
    };
}

/// @function calibration_create_fix_offset_state(config)
/// @description Cria o estado explícito do fix offset.
/// @param {Struct} config Configuração do fix offset.
/// @return {Struct} Estado inicializado.
function calibration_create_fix_offset_state(config) {
    return {
        config: config,
        enabled: false,
        samples: [],
        sum: 0
    };
}

/// @function calibration_reset_fix_offset_state(state)
/// @description Limpa as amostras do fix offset.
/// @param {Struct} state Estado do fix offset.
function calibration_reset_fix_offset_state(state) {
    state.samples = [];
    state.sum = 0;
}

/// @function calibration_fix_offset_register_sample(state, diff, judgement)
/// @description Registra um hit para cálculo do fix offset.
/// @param {Struct} state Estado do fix offset.
/// @param {Real} diff Diferença do hit.
/// @param {String} judgement Resultado do hit.
/// @return {Bool} true quando a amostra foi aceita.
function calibration_fix_offset_register_sample(state, diff, judgement) {
    if (!state.enabled || judgement == "Miss") {
        return false;
    }

    array_push(state.samples, diff);
    state.sum += diff;
    return true;
}

/// @function calibration_fix_offset_calculate_average(state)
/// @description Calcula a média válida para o fix offset.
/// @param {Struct} state Estado do fix offset.
/// @return {Real|Undefined} Média limitada ou undefined se insuficiente.
function calibration_fix_offset_calculate_average(state) {
    var sample_count = array_length(state.samples);
    if (sample_count < state.config.min_hits) {
        return undefined;
    }

    var raw_average = state.sum / sample_count;
    return clamp(raw_average, -state.config.max_offset_ms, state.config.max_offset_ms);
}

/// @function calibration_fix_offset_apply_average(state, average_diff, current_offset)
/// @description Aplica a média calculada a um offset base.
/// @param {Struct} state Estado do fix offset.
/// @param {Real} average_diff Média calculada.
/// @param {Real} current_offset Offset atual.
/// @return {Real} Novo offset corrigido.
function calibration_fix_offset_apply_average(state, average_diff, current_offset) {
    var correction = -average_diff;
    return clamp(current_offset + correction, -state.config.max_offset_ms, state.config.max_offset_ms);
}
#endregion

#region Calibração Manual
/// @function calibration_create_manual_state(offset_user, target_taps)
/// @description Cria o estado explícito da calibração manual.
/// @param {Real} offset_user Offset inicial do jogador.
/// @param {Real} target_taps Quantidade de taps necessária.
/// @return {Struct} Estado da calibração manual.
function calibration_create_manual_state(offset_user, target_taps) {
    return {
        samples: [],
        preview_offset: offset_user,
        ready: false,
        result: offset_user,
        target_taps: target_taps,
        last_precision: 0,
        last_result: "",
        precision_timer: 0,
        score_flash_color: c_white
    };
}

/// @function calibration_reset_manual_state(state, offset_user)
/// @description Reseta o estado da calibração manual.
/// @param {Struct} state Estado manual.
/// @param {Real} offset_user Offset inicial.
function calibration_reset_manual_state(state, offset_user) {
    state.samples = [];
    state.preview_offset = offset_user;
    state.ready = false;
    state.result = offset_user;
    state.last_precision = 0;
    state.last_result = "";
    state.precision_timer = 0;
    state.score_flash_color = c_white;
}

/// @function calibration_manual_register_sample(state, diff, judgement)
/// @description Registra uma amostra da calibração manual.
/// @param {Struct} state Estado manual.
/// @param {Real} diff Precisão do hit.
/// @param {String} judgement Resultado do hit.
/// @return {Bool} true quando a calibração ficou pronta.
function calibration_manual_register_sample(state, diff, judgement) {
    state.last_precision = diff;
    state.last_result = judgement;
    state.score_flash_color = judgement_get_color(judgement);
    state.precision_timer = 60;

    if (judgement != "Miss") {
        array_push(state.samples, diff);
        var median_diff = median_array(state.samples);

        // O offset salvo e uma compensacao: erro positivo indica tap adiantado,
        // entao o alvo precisa ser deslocado no sentido oposto.
        state.preview_offset = -median_diff;
        state.ready = array_length(state.samples) >= state.target_taps;

        if (state.ready) {
            state.result = state.preview_offset;
        }
    }

    return state.ready;
}

/// @function calibration_manual_step_feedback(state)
/// @description Atualiza o feedback visual da calibração manual.
/// @param {Struct} state Estado manual.
function calibration_manual_step_feedback(state) {
    if (state.precision_timer > 0) {
        state.precision_timer = max(0, state.precision_timer - 1);
    }
}
#endregion

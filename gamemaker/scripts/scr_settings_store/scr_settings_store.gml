/// @description Persistência de opções, offsets e perfis.

#region Defaults
/// @function settings_get_defaults()
/// @description Retorna os defaults gerais de opções persistidas.
/// @return {Struct} Defaults de opções.
function settings_get_defaults() {
    static _defaults = {
        calibration_method: "auto",
        auto_calibration_enabled: true,
        debug_info_enabled: false,
        hit_sound_enabled: false,
        match_report_enabled: false,
        fix_offset_mode_enabled: false,
        human_bot_enabled: false,
        music_volume: 1,
        effects_volume: 1,
        player_offset: 0,
        debug_audio_late_ms: 0,
        // Qualquer identidade obrigatoria vazia restringe o Auto a esta sessao.
        calibration_device_context_id: "",
        calibration_presentation_context_id: ""
    };

    return _defaults;
}

/// @function calibration_get_offset_config_defaults()
/// @description Retorna os defaults dos offsets compartilhados.
/// @return {Struct} Defaults de offset.
function calibration_get_offset_config_defaults() {
    static _defaults = {
        offset_global_jogador: 0,
        offset_auto_musica: 0,
        offset_perfil: 0
    };

    return _defaults;
}
#endregion

#region Cache De Offset Por Chart
/// @function calibration_get_chart_offsets_cache()
/// @description Retorna o cache em memória dos offsets por chart.
/// @return {Struct} Cache de offsets.
function calibration_get_chart_offsets_cache() {
    if (!variable_global_exists("calibration_chart_offsets") || !is_struct(global.calibration_chart_offsets)) {
        global.calibration_chart_offsets = {};
    }

    return global.calibration_chart_offsets;
}

/// @function calibration_reset_chart_offsets_cache()
/// @description Limpa o cache de offsets por chart.
/// @return {Struct} Novo cache vazio.
function calibration_reset_chart_offsets_cache() {
    global.calibration_chart_offsets = {};
    return global.calibration_chart_offsets;
}

/// @function calibration_get_chart_registry_section()
/// @description Retorna o nome da seção-índice usada no INI.
/// @return {String} Nome da seção.
function calibration_get_chart_registry_section() {
    return "calibration_charts";
}

/// @function calibration_register_chart_offset(chart_id, offset_auto_value, offset_auto_musica_value)
/// @description Registra em cache os offsets calculados para um chart.
/// @param {String} chart_id Identificador do chart.
/// @param {Real} offset_auto_value Offset legado.
/// @param {Real} offset_auto_musica_value Offset por música.
/// @return {Struct} Payload registrado.
function calibration_register_chart_offset(chart_id, offset_auto_value, offset_auto_musica_value) {
    var cache = calibration_get_chart_offsets_cache();
    var payload = {
        offset_auto: offset_auto_value,
        offset_auto_musica: offset_auto_musica_value
    };

    struct_set(cache, string(chart_id), payload);
    return payload;
}

/// @function calibration_write_chart_offsets_to_ini()
/// @description Grava todos os offsets por chart na INI atualmente aberta.
function calibration_write_chart_offsets_to_ini() {
    var cache = calibration_get_chart_offsets_cache();
    var registry_section = calibration_get_chart_registry_section();
    var chart_ids = struct_get_names(cache);

    ini_write_real(registry_section, "count", array_length(chart_ids));

    for (var i = 0; i < array_length(chart_ids); i++) {
        var chart_id = chart_ids[i];
        var data = struct_get(cache, chart_id);
        var chart_section = "chart_" + string(chart_id);

        ini_write_string(registry_section, "chart_id_" + string(i), chart_id);
        ini_write_real(chart_section, "offset_auto", data.offset_auto);
        ini_write_real(chart_section, "offset_auto_musica", data.offset_auto_musica);
    }
}

/// @function calibration_load_chart_offsets_from_ini_opened()
/// @description Lê o cache de offsets por chart a partir de uma INI já aberta.
function calibration_load_chart_offsets_from_ini_opened() {
    calibration_reset_chart_offsets_cache();

    var registry_section = calibration_get_chart_registry_section();
    var count = ini_read_real(registry_section, "count", 0);

    for (var i = 0; i < count; i++) {
        var chart_id = ini_read_string(registry_section, "chart_id_" + string(i), "");
        if (string_length(chart_id) <= 0) {
            continue;
        }

        var chart_section = "chart_" + chart_id;
        var offset_auto_value = ini_read_real(chart_section, "offset_auto", 0);
        var offset_auto_musica_value = ini_read_real(chart_section, "offset_auto_musica", offset_auto_value);

        calibration_register_chart_offset(chart_id, offset_auto_value, offset_auto_musica_value);
    }
}
#endregion

#region Perfis
/// @function profiles_ensure_global()
/// @description Garante a existência do array global de perfis de offset.
function profiles_ensure_global() {
    if (!variable_global_exists("offset_profiles") || !is_array(global.offset_profiles)) {
        global.offset_profiles = [];
    }
}

/// @function profiles_get_ini_section_name()
/// @description Retorna o nome da seção de perfis no INI.
/// @return {String} Nome da seção.
function profiles_get_ini_section_name() {
    return "offset_profiles";
}

/// @function profiles_load_from_ini()
/// @description Lê os perfis persistidos no INI já aberto.
function profiles_load_from_ini() {
    profiles_ensure_global();

    var section = profiles_get_ini_section_name();
    var count = ini_read_real(section, "count", 0);
    var loaded = [];

    for (var i = 0; i < count; i++) {
        var prefix = section + "_" + string(i);
        array_push(loaded, {
            offset_ms: ini_read_real(section, prefix + "_offset_ms", 0),
            jitter_ms: ini_read_real(section, prefix + "_jitter_ms", 0),
            uses: max(0, ini_read_real(section, prefix + "_uses", 0))
        });
    }

    global.offset_profiles = loaded;
}

/// @function profiles_save_to_ini()
/// @description Grava os perfis globais na INI já aberta.
function profiles_save_to_ini() {
    profiles_ensure_global();

    var section = profiles_get_ini_section_name();
    var profile_count = array_length(global.offset_profiles);

    ini_write_real(section, "count", profile_count);

    for (var i = 0; i < profile_count; i++) {
        var profile = global.offset_profiles[i];
        var prefix = section + "_" + string(i);

        ini_write_real(section, prefix + "_offset_ms", profile.offset_ms);
        ini_write_real(section, prefix + "_jitter_ms", profile.jitter_ms);
        ini_write_real(section, prefix + "_uses", profile.uses);
    }
}
#endregion

#region Offsets Por Chart
/// @function calibration_load_chart_offsets(chart_id, [fallback_auto], [fallback_auto_musica])
/// @description Carrega offsets específicos de um chart, usando cache quando possível.
/// @param {String} chart_id Identificador do chart.
/// @param {Real} [fallback_auto] Fallback do offset legado.
/// @param {Real} [fallback_auto_musica] Fallback do offset por música.
/// @return {Struct} Struct com offset_auto e offset_auto_musica.
function calibration_load_chart_offsets(chart_id, fallback_auto = 0, fallback_auto_musica = 0) {
    var chart_key = string(chart_id);
    var cache = calibration_get_chart_offsets_cache();

    if (struct_exists(cache, chart_key)) {
        var cached = struct_get(cache, chart_key);
        return {
            offset_auto: cached.offset_auto,
            offset_auto_musica: cached.offset_auto_musica
        };
    }

    var path = options_get_save_path();
    if (!file_exists(path)) {
        return {
            offset_auto: fallback_auto,
            offset_auto_musica: fallback_auto_musica
        };
    }

    ini_open(path);

    // Quando o registro existe, ele vira a fonte de verdade para evitar offsets antigos depois de resetar o save.
    var registry_section = calibration_get_chart_registry_section();
    if (ini_key_exists(registry_section, "count")) {
        var registry_count = ini_read_real(registry_section, "count", 0);
        var chart_registered = false;

        for (var i = 0; i < registry_count; i++) {
            if (ini_read_string(registry_section, "chart_id_" + string(i), "") == chart_key) {
                chart_registered = true;
                break;
            }
        }

        if (!chart_registered) {
            ini_close();
            calibration_register_chart_offset(chart_key, fallback_auto, fallback_auto_musica);

            return {
                offset_auto: fallback_auto,
                offset_auto_musica: fallback_auto_musica
            };
        }
    }

    var section = "chart_" + chart_key;
    var has_offset_auto = ini_key_exists(section, "offset_auto");
    var offset_auto_value = ini_read_real(section, "offset_auto", fallback_auto);
    var offset_auto_musica_value = ini_read_real(section, "offset_auto_musica", has_offset_auto ? offset_auto_value : fallback_auto_musica);

    ini_close();

    calibration_register_chart_offset(chart_key, offset_auto_value, offset_auto_musica_value);

    return {
        offset_auto: offset_auto_value,
        offset_auto_musica: offset_auto_musica_value
    };
}

/// @function calibration_load_chart_offset(chart_id, [fallback])
/// @description Wrapper compatível que devolve apenas o offset automático por música.
/// @param {String} chart_id Identificador do chart.
/// @param {Real} [fallback] Valor de fallback.
/// @return {Real} Offset carregado.
function calibration_load_chart_offset(chart_id, fallback = 0) {
    var result = calibration_load_chart_offsets(chart_id, fallback, fallback);
    return result.offset_auto_musica;
}

/// @function calibration_save_chart_offset(chart_id, offset_value)
/// @description Salva imediatamente os offsets do chart no disco.
/// @param {String} chart_id Identificador do chart.
/// @param {Real} offset_value Offset legado.
function calibration_save_chart_offset(chart_id, offset_value) {
    var auto_musica_value = variable_global_exists("offset_auto_musica") ? global.offset_auto_musica : offset_value;
    calibration_register_chart_offset(chart_id, offset_value, auto_musica_value);

    var path = options_get_save_path();
    var dir_path = filename_path(path);

    if (string_length(dir_path) > 0 && !directory_exists(dir_path)) {
        directory_create(dir_path);
    }

    ini_open(path);
    calibration_write_chart_offsets_to_ini();
    ini_close();
    return calibration_verify_chart_offset_on_disk(chart_id, offset_value, auto_musica_value);
}

/// @function calibration_verify_chart_offset_on_disk(chart_id, expected_auto, expected_music)
/// @description Reabre o INI e confirma que o valor consolidado realmente chegou ao disco.
/// @return {Bool} true quando ambos os campos foram relidos com tolerancia.
function calibration_verify_chart_offset_on_disk(chart_id, expected_auto, expected_music) {
    var path = options_get_save_path();
    if (!file_exists(path)) {
        return false;
    }

    var section = "chart_" + string(chart_id);
    ini_open(path);
    var has_auto = ini_key_exists(section, "offset_auto");
    var has_music = ini_key_exists(section, "offset_auto_musica");
    var stored_auto = ini_read_real(section, "offset_auto", 1000000000);
    var stored_music = ini_read_real(section, "offset_auto_musica", 1000000000);
    ini_close();
    return (
        has_auto &&
        has_music &&
        abs(stored_auto - expected_auto) <= 0.001 &&
        abs(stored_music - expected_music) <= 0.001
    );
}
#endregion

#region Opções E Áudio
/// @function options_get_save_path()
/// @description Retorna o caminho padrão do INI de opções.
/// @return {String} Caminho do arquivo de save.
function options_get_save_path() {
    return "save/settings.ini";
}

/// @function options_reset_legacy_diff_buffers()
/// @description Mantém compatibilidade com globals antigas de diff buffer.
function options_reset_legacy_diff_buffers() {
    var legacy_state = calibration_get_legacy_diff_state();
    legacy_state.diff_buffer = [];
    legacy_state.diff_buffer_times = [];
    legacy_state.diff_time_window = [];

    global.diff_buffer = legacy_state.diff_buffer;
    global.diff_buffer_times = legacy_state.diff_buffer_times;
    global.diff_time_window = legacy_state.diff_time_window;
}

/// @function options_enforce_exclusive_calibration_method([preferred_method])
/// @description Mantem auto calibracao e fix offset como metodos separados e mutuamente exclusivos.
/// @param {String} [preferred_method] "auto" ou "fix_offset" quando houver conflito.
/// @return {Bool} true quando algum flag precisou ser alterado.
function options_enforce_exclusive_calibration_method(preferred_method = "fix_offset") {
    var auto_enabled = variable_global_exists("auto_calibration_enabled") && global.auto_calibration_enabled;
    var fix_enabled = variable_global_exists("fix_offset_mode_enabled") && global.fix_offset_mode_enabled;

    if (!auto_enabled || !fix_enabled) {
        return false;
    }

    if (preferred_method == "auto") {
        global.fix_offset_mode_enabled = false;
        global.calibration_method = "auto";
    } else {
        global.auto_calibration_enabled = false;
        global.calibration_method = "fix_offset";
        options_reset_legacy_diff_buffers();
    }

    return true;
}

/// @function options_normalize_calibration_method(method)
/// @description Garante que o preset de sincronizacao fique em um dos valores aceitos.
/// @param {String} method Preset solicitado.
/// @return {String} Preset normalizado.
function options_normalize_calibration_method(method) {
    var value = string_lower(string(method));

    switch (value) {
        case "manual":
        case "tap_test":
        case "fix_offset":
        case "auto":
            return value;
    }

    return "auto";
}

/// @function options_derive_calibration_method_from_flags()
/// @description Migra saves antigos que ainda usavam toggles independentes.
/// @return {String} Preset equivalente ao estado legado.
function options_derive_calibration_method_from_flags() {
    if (variable_global_exists("fix_offset_mode_enabled") && global.fix_offset_mode_enabled) {
        return "fix_offset";
    }

    if (variable_global_exists("auto_calibration_enabled") && global.auto_calibration_enabled) {
        return "auto";
    }

    return "manual";
}

/// @function options_apply_calibration_method_flags(method)
/// @description Aplica o preset escolhido aos flags internos mutuamente exclusivos.
/// @param {String} method Preset normalizado.
function options_apply_calibration_method_flags(method) {
    var normalized = options_normalize_calibration_method(method);
    global.calibration_method = normalized;

    global.auto_calibration_enabled = (normalized == "auto");
    global.fix_offset_mode_enabled = (normalized == "fix_offset");

    if (normalized != "auto") {
        options_reset_legacy_diff_buffers();
    }
}

/// @function options_set_calibration_method(method)
/// @description Troca o preset de calibracao e persiste a escolha.
/// @param {String} method Preset solicitado.
function options_set_calibration_method(method) {
    options_apply_calibration_method_flags(method);
    options_save_settings();
}

/// @function options_get_calibration_method()
/// @description Retorna o preset atual, migrando flags antigos quando necessario.
/// @return {String} Preset atual.
function options_get_calibration_method() {
    if (!variable_global_exists("calibration_method")) {
        global.calibration_method = options_derive_calibration_method_from_flags();
    }

    var normalized = options_normalize_calibration_method(global.calibration_method);
    if (normalized != global.calibration_method) {
        global.calibration_method = normalized;
    }

    return normalized;
}

/// @function options_get_calibration_method_labels()
/// @description Lista fixa de labels usada pelo seletor de preset.
/// @return {Array<String>} Labels exibidas na UI.
function options_get_calibration_method_labels() {
    static _labels = ["Manual", "Tap test", "Fix offset", "Auto"];
    return _labels;
}

/// @function options_get_calibration_method_values()
/// @description Lista fixa de valores persistidos pelo seletor de preset.
/// @return {Array<String>} Valores de preset.
function options_get_calibration_method_values() {
    static _values = ["manual", "tap_test", "fix_offset", "auto"];
    return _values;
}

/// @function options_get_calibration_method_index()
/// @description Retorna o indice do preset atual para a entrada de escolha.
/// @return {Real} Indice entre 0 e 3.
function options_get_calibration_method_index() {
    var values = options_get_calibration_method_values();
    var selected_method = options_get_calibration_method();

    for (var i = 0; i < array_length(values); i++) {
        if (values[i] == selected_method) {
            return i;
        }
    }

    return array_length(values) - 1;
}

/// @function options_set_calibration_method_index(index)
/// @description Aplica um preset a partir do indice da UI.
/// @param {Real} index Indice solicitado.
function options_set_calibration_method_index(index) {
    var values = options_get_calibration_method_values();
    var clamped = clamp(round(index), 0, array_length(values) - 1);
    options_set_calibration_method(values[clamped]);
}

/// @function options_get_calibration_method_label()
/// @description Retorna o label visivel do preset atual.
/// @return {String} Label do preset.
function options_get_calibration_method_label() {
    var labels = options_get_calibration_method_labels();
    return labels[options_get_calibration_method_index()];
}

/// @function options_get_output_route_ids()
/// @description Retorna IDs estaveis das rotas que o usuario pode declarar.
/// @return {Array<String>} IDs persistidos; string vazia representa Sessao.
function options_get_output_route_ids() {
    static _ids = [
        "",
        "user_speakers",
        "user_wired_headphones",
        "user_bluetooth"
    ];
    return _ids;
}

/// @function options_get_output_route_labels()
/// @description Retorna labels visiveis das rotas declaradas pelo usuario.
/// @return {Array<String>} Labels na mesma ordem dos IDs persistidos.
function options_get_output_route_labels() {
    static _labels = [
        "Sessao",
        "Alto-falantes",
        "Fone com fio",
        "Bluetooth"
    ];
    return _labels;
}

/// @function options_normalize_output_route_id(route_id)
/// @description Restringe o save aos perfis declarativos suportados pelo produto.
/// @param {Any} route_id ID lido da memoria ou do INI.
/// @return {String} ID conhecido ou string vazia para politica session-only.
function options_normalize_output_route_id(route_id) {
    var candidate = is_undefined(route_id)
        ? ""
        : string_trim(string(route_id));
    var ids = options_get_output_route_ids();

    for (var i = 0; i < array_length(ids); i++) {
        if (ids[i] == candidate) {
            return ids[i];
        }
    }

    return "";
}

/// @function options_get_output_route_index()
/// @description Retorna o indice da rota declarada atualmente.
/// @return {Real} Indice seguro para a entrada choice.
function options_get_output_route_index() {
    var route_id = variable_global_exists("calibration_device_context_id")
        ? options_normalize_output_route_id(
            global.calibration_device_context_id
        )
        : "";
    var ids = options_get_output_route_ids();

    for (var i = 0; i < array_length(ids); i++) {
        if (ids[i] == route_id) {
            return i;
        }
    }

    return 0;
}

/// @function options_set_output_route_index(index)
/// @description Persiste somente a identidade de saida declarada pelo usuario.
/// @param {Real} index Indice solicitado pela UI.
function options_set_output_route_index(index) {
    var ids = options_get_output_route_ids();
    var clamped = clamp(round(index), 0, array_length(ids) - 1);

    // Isto nao detecta nem confirma o hardware ativo; apenas separa contextos
    // que o proprio usuario declarou antes de iniciar uma nova partida.
    global.calibration_device_context_id = ids[clamped];
    // Trocar a identidade invalida a autorizacao da partida anterior. O proximo
    // gameplay recalcula o gate depois de congelar o novo contrato.
    global.auto_offset_persistence_allowed = false;
    options_save_settings();
}

/// @function options_get_output_route_label()
/// @description Retorna o label da rota declarada atual.
/// @return {String} Label visivel no submenu.
function options_get_output_route_label() {
    var labels = options_get_output_route_labels();
    return labels[options_get_output_route_index()];
}

/// @function options_get_presentation_context_ids()
/// @description Retorna aliases operacionais de apresentacao declarados pelo usuario.
/// @return {Array<String>} IDs persistidos; string vazia representa Sessao.
function options_get_presentation_context_ids() {
    static _ids = [
        "",
        "user_display_a",
        "user_display_b",
        "user_tv_projector"
    ];
    return _ids;
}

/// @function options_get_presentation_context_labels()
/// @description Retorna labels dos aliases de apresentacao; nao identifica o monitor automaticamente.
/// @return {Array<String>} Labels na mesma ordem dos IDs persistidos.
function options_get_presentation_context_labels() {
    static _labels = [
        "Sessao",
        "Tela A",
        "Tela B",
        "TV/Projetor"
    ];
    return _labels;
}

/// @function options_normalize_presentation_context_id(presentation_id)
/// @description Restringe o save aos aliases declarativos suportados pelo produto.
/// @param {Any} presentation_id ID lido da memoria ou do INI.
/// @return {String} ID conhecido ou string vazia para politica session-only.
function options_normalize_presentation_context_id(presentation_id) {
    var candidate = is_undefined(presentation_id)
        ? ""
        : string_trim(string(presentation_id));
    var ids = options_get_presentation_context_ids();
    for (var i = 0; i < array_length(ids); i++) {
        if (ids[i] == candidate) {
            return ids[i];
        }
    }
    return "";
}

/// @function options_get_presentation_context_index()
/// @description Retorna o indice do alias de apresentacao declarado atualmente.
/// @return {Real} Indice seguro para a entrada choice.
function options_get_presentation_context_index() {
    var presentation_id =
        variable_global_exists("calibration_presentation_context_id")
        ? options_normalize_presentation_context_id(
            global.calibration_presentation_context_id
        )
        : "";
    var ids = options_get_presentation_context_ids();
    for (var i = 0; i < array_length(ids); i++) {
        if (ids[i] == presentation_id) {
            return i;
        }
    }
    return 0;
}

/// @function options_set_presentation_context_index(index)
/// @description Persiste somente o alias de apresentacao declarado pelo usuario.
/// @param {Real} index Indice solicitado pela UI.
function options_set_presentation_context_index(index) {
    var ids = options_get_presentation_context_ids();
    var clamped = clamp(round(index), 0, array_length(ids) - 1);
    global.calibration_presentation_context_id = ids[clamped];
    global.auto_offset_persistence_allowed = false;
    options_save_settings();
}

/// @function options_get_presentation_context_label()
/// @description Retorna o label do alias de apresentacao declarado atual.
/// @return {String} Label visivel no submenu.
function options_get_presentation_context_label() {
    var labels = options_get_presentation_context_labels();
    return labels[options_get_presentation_context_index()];
}

/// @function options_apply_default_settings_to_globals()
/// @description Restaura todos os valores persistidos para o estado padrao em memoria.
function options_apply_default_settings_to_globals() {
    var defaults = settings_get_defaults();
    var offset_defaults = calibration_get_offset_config_defaults();

    global.auto_calibration_enabled = defaults.auto_calibration_enabled;
    global.calibration_method = defaults.calibration_method;
    global.debug_info_enabled = defaults.debug_info_enabled;
    global.hit_sound_enabled = defaults.hit_sound_enabled;
    global.match_report_enabled = defaults.match_report_enabled;
    global.fix_offset_mode_enabled = defaults.fix_offset_mode_enabled;
    global.human_bot_enabled = defaults.human_bot_enabled;
    global.music_volume = defaults.music_volume;
    global.effects_volume = defaults.effects_volume;
    global.player_offset = defaults.player_offset;
    global.debug_audio_late_ms = defaults.debug_audio_late_ms;
    global.calibration_device_context_id =
        defaults.calibration_device_context_id;
    global.calibration_presentation_context_id =
        defaults.calibration_presentation_context_id;
    global.offset_auto = offset_defaults.offset_auto_musica;
    global.offset_global_jogador = offset_defaults.offset_global_jogador;
    global.offset_auto_musica = offset_defaults.offset_auto_musica;
    // Valores efetivos de uma sessao sem contexto completo nunca devem
    // substituir estes baselines persistiveis no INI.
    global.offset_auto_persisted_baseline =
        offset_defaults.offset_auto_musica;
    global.offset_auto_musica_persisted_baseline =
        offset_defaults.offset_auto_musica;
    global.auto_offset_persistence_allowed =
        calibration_context_can_persist();
    global.offset_perfil = offset_defaults.offset_perfil;
    global.offset_profiles = [];
    global.calibration_state_by_chart = {};
    global.calibration_session_offsets = {};
    global.match_report_next_id = 1;
    global.match_report_last_fix_offset_used = false;
    global.match_report_last_fix_offset_report_id = "";
    global.match_report_last_fix_offset_before_ms = 0;
    global.match_report_last_fix_offset_after_ms = 0;
    global.match_report_last_fix_offset_delta_ms = 0;
    global.match_report_last_fix_offset_average_diff_ms = 0;
    global.match_report_last_fix_offset_sample_count = 0;
    global.match_report_attempt_index = 0;
    global.match_report_manual_adjustments_since_report = 0;
    global.match_report_tap_tests_since_report = 0;
    global.match_report_fix_offsets_since_report = 0;
    global.match_report_total_manual_adjustments = 0;
    global.match_report_total_tap_tests = 0;
    global.match_report_total_fix_offsets = 0;
    global.match_report_last_fix_offset_attempt_index = 0;

    calibration_experiment_load_config();
    global.auto_offset_persistence_allowed =
        calibration_context_can_persist();
    options_apply_calibration_method_flags(global.calibration_method);
    calibration_reset_chart_offsets_cache();
    options_reset_legacy_diff_buffers();
}

/// @function options_reset_saved_settings()
/// @description Reinicia o save de configuracoes, offsets por chart e perfis aprendidos.
/// @return {Bool} true quando a rotina de reset foi executada.
function options_reset_saved_settings() {
    options_apply_default_settings_to_globals();
    global.options_loaded = true;

    var path = options_get_save_path();
    if (file_exists(path) && !file_delete(path)) {
        show_debug_message("[options] Nao foi possivel apagar o INI antigo; gravando defaults por cima.");
    }

    options_apply_audio_settings();
    options_save_settings();
    return true;
}

/// @function options_load_saved_settings()
/// @description Carrega opções, offsets e perfis do INI.
function options_load_saved_settings() {
    if (variable_global_exists("options_loaded") && global.options_loaded) {
        return;
    }

    global.options_loaded = true;

    var path = options_get_save_path();
    var dir_path = filename_path(path);

    if (string_length(dir_path) > 0 && !directory_exists(dir_path)) {
        directory_create(dir_path);
    }

    if (!file_exists(path)) {
        ini_open(path);
        ini_close();
        calibration_reset_chart_offsets_cache();
        profiles_ensure_global();
        options_reset_legacy_diff_buffers();
        return;
    }

    ini_open(path);

    var defaults = settings_get_defaults();
    global.auto_calibration_enabled = ini_read_real("options", "auto_calibration_enabled", defaults.auto_calibration_enabled ? 1 : 0) > 0;
    global.debug_info_enabled = ini_read_real("options", "debug_info_enabled", defaults.debug_info_enabled ? 1 : 0) > 0;
    global.hit_sound_enabled = ini_read_real("options", "hit_sound_enabled", defaults.hit_sound_enabled ? 1 : 0) > 0;
    global.match_report_enabled = ini_read_real("options", "match_report_enabled", defaults.match_report_enabled ? 1 : 0) > 0;
    global.music_volume = ini_read_real("options", "music_volume", defaults.music_volume);
    global.effects_volume = ini_read_real("options", "effects_volume", defaults.effects_volume);
    global.fix_offset_mode_enabled = ini_read_real("options", "fix_offset_mode_enabled", defaults.fix_offset_mode_enabled ? 1 : 0) > 0;
    global.human_bot_enabled = ini_read_real("options", "human_bot_enabled", defaults.human_bot_enabled ? 1 : 0) > 0;
    if (ini_key_exists("options", "calibration_method")) {
        global.calibration_method = options_normalize_calibration_method(ini_read_string("options", "calibration_method", defaults.calibration_method));
    } else {
        global.calibration_method = options_derive_calibration_method_from_flags();
    }
    options_apply_calibration_method_flags(global.calibration_method);
    global.debug_audio_late_ms = clamp(ini_read_real("debug", "audio_late_ms", defaults.debug_audio_late_ms), 0, 300);
    global.calibration_device_context_id =
        options_normalize_output_route_id(
            ini_read_string(
                "calibration",
                "device_context_id",
                defaults.calibration_device_context_id
            )
        );
    global.calibration_presentation_context_id =
        options_normalize_presentation_context_id(
            ini_read_string(
                "calibration",
                "presentation_context_id",
                defaults.calibration_presentation_context_id
            )
        );

    profiles_load_from_ini();

    var offset_defaults = calibration_get_offset_config_defaults();
    var has_offset_auto_key = ini_key_exists("calibration", "offset_auto");
    var has_offset_auto_musica_key = ini_key_exists("calibration", "offset_auto_musica");

    global.player_offset = ini_read_real("calibration", "player_offset", defaults.player_offset);
    global.offset_auto = ini_read_real("calibration", "offset_auto", offset_defaults.offset_auto_musica);
    global.offset_global_jogador = ini_read_real("calibration", "offset_global_jogador", offset_defaults.offset_global_jogador);

    var offset_auto_musica_lido = ini_read_real("calibration", "offset_auto_musica", offset_defaults.offset_auto_musica);
    if (!has_offset_auto_musica_key && has_offset_auto_key) {
        offset_auto_musica_lido = global.offset_auto;
    }
    global.offset_auto_musica = offset_auto_musica_lido;
    global.offset_auto_persisted_baseline = global.offset_auto;
    global.offset_auto_musica_persisted_baseline =
        global.offset_auto_musica;
    global.auto_offset_persistence_allowed =
        calibration_context_can_persist();
    global.offset_perfil = ini_read_real("calibration", "offset_perfil", offset_defaults.offset_perfil);

    calibration_load_chart_offsets_from_ini_opened();

    // Metadados do relatorio ficam separados das opcoes jogaveis para nao misturar auditoria com calibracao.
    global.match_report_next_id = max(1, ini_read_real("reporting", "next_id", 1));
    global.match_report_last_fix_offset_used = ini_read_real("reporting", "last_fix_offset_used", 0) > 0;
    global.match_report_last_fix_offset_report_id = ini_read_string("reporting", "last_fix_offset_report_id", "");
    global.match_report_last_fix_offset_before_ms = ini_read_real("reporting", "last_fix_offset_before_ms", 0);
    global.match_report_last_fix_offset_after_ms = ini_read_real("reporting", "last_fix_offset_after_ms", 0);
    global.match_report_last_fix_offset_delta_ms = ini_read_real("reporting", "last_fix_offset_delta_ms", 0);
    global.match_report_last_fix_offset_average_diff_ms = ini_read_real("reporting", "last_fix_offset_average_diff_ms", 0);
    global.match_report_last_fix_offset_sample_count = ini_read_real("reporting", "last_fix_offset_sample_count", 0);
    global.match_report_attempt_index = max(0, ini_read_real("reporting", "attempt_index", 0));
    global.match_report_manual_adjustments_since_report = max(0, ini_read_real("interventions", "manual_adjustments_since_report", 0));
    global.match_report_tap_tests_since_report = max(0, ini_read_real("interventions", "tap_tests_since_report", 0));
    global.match_report_fix_offsets_since_report = max(0, ini_read_real("interventions", "fix_offsets_since_report", 0));
    global.match_report_total_manual_adjustments = max(0, ini_read_real("interventions", "total_manual_adjustments", 0));
    global.match_report_total_tap_tests = max(0, ini_read_real("interventions", "total_tap_tests", 0));
    global.match_report_total_fix_offsets = max(0, ini_read_real("interventions", "total_fix_offsets", 0));
    global.match_report_last_fix_offset_attempt_index = max(0, ini_read_real("interventions", "last_fix_offset_attempt_index", 0));

    ini_close();

    options_reset_legacy_diff_buffers();
}

/// @function options_save_settings()
/// @description Persiste opções, offsets, perfis e offsets por chart.
function options_save_settings() {
    var path = options_get_save_path();
    var dir_path = filename_path(path);

    if (string_length(dir_path) > 0 && !directory_exists(dir_path)) {
        directory_create(dir_path);
    }

    // Fail-closed: nem a ausencia da flag nem apenas um dos IDs autoriza que
    // um valor aprendido na sessao substitua o baseline persistido.
    var persist_runtime_auto_offsets =
        variable_global_exists("auto_offset_persistence_allowed") &&
        global.auto_offset_persistence_allowed &&
        calibration_context_can_persist();
    var persisted_auto_value = persist_runtime_auto_offsets
        ? (variable_global_exists("offset_auto") ? global.offset_auto : 0)
        : (
            variable_global_exists("offset_auto_persisted_baseline")
            ? global.offset_auto_persisted_baseline
            : 0
        );
    var persisted_music_value = persist_runtime_auto_offsets
        ? (
            variable_global_exists("offset_auto_musica")
            ? global.offset_auto_musica
            : persisted_auto_value
        )
        : (
            variable_global_exists(
                "offset_auto_musica_persisted_baseline"
            )
            ? global.offset_auto_musica_persisted_baseline
            : persisted_auto_value
        );

    ini_open(path);

    ini_write_string("options", "calibration_method", variable_global_exists("calibration_method") ? options_get_calibration_method() : "auto");
    ini_write_real("options", "auto_calibration_enabled", (variable_global_exists("auto_calibration_enabled") && global.auto_calibration_enabled) ? 1 : 0);
    ini_write_real("options", "debug_info_enabled", (variable_global_exists("debug_info_enabled") && global.debug_info_enabled) ? 1 : 0);
    ini_write_real("options", "hit_sound_enabled", (variable_global_exists("hit_sound_enabled") && global.hit_sound_enabled) ? 1 : 0);
    ini_write_real("options", "match_report_enabled", (variable_global_exists("match_report_enabled") && global.match_report_enabled) ? 1 : 0);
    ini_write_real("options", "music_volume", variable_global_exists("music_volume") ? global.music_volume : 1);
    ini_write_real("options", "effects_volume", variable_global_exists("effects_volume") ? global.effects_volume : 1);
    ini_write_real("options", "fix_offset_mode_enabled", (variable_global_exists("fix_offset_mode_enabled") && global.fix_offset_mode_enabled) ? 1 : 0);
    ini_write_real("options", "human_bot_enabled", (variable_global_exists("human_bot_enabled") && global.human_bot_enabled) ? 1 : 0);
    ini_write_real("debug", "audio_late_ms", variable_global_exists("debug_audio_late_ms") ? clamp(global.debug_audio_late_ms, 0, 300) : 0);

    ini_write_string(
        "calibration",
        "device_context_id",
        options_normalize_output_route_id(
            variable_global_exists("calibration_device_context_id")
            ? global.calibration_device_context_id
            : ""
        )
    );
    ini_write_string(
        "calibration",
        "presentation_context_id",
        options_normalize_presentation_context_id(
            variable_global_exists("calibration_presentation_context_id")
            ? global.calibration_presentation_context_id
            : ""
        )
    );
    ini_write_real("calibration", "player_offset", variable_global_exists("player_offset") ? global.player_offset : 0);
    ini_write_real("calibration", "offset_auto", persisted_auto_value);
    ini_write_real("calibration", "offset_global_jogador", variable_global_exists("offset_global_jogador") ? global.offset_global_jogador : 0);
    ini_write_real(
        "calibration",
        "offset_auto_musica",
        persisted_music_value
    );
    ini_write_real("calibration", "offset_perfil", variable_global_exists("offset_perfil") ? global.offset_perfil : 0);

    profiles_save_to_ini();
    calibration_write_chart_offsets_to_ini();

    // Estado auxiliar do relatorio: proximo nome livre e resumo do fix offset da partida anterior.
    ini_write_real("reporting", "next_id", variable_global_exists("match_report_next_id") ? max(1, global.match_report_next_id) : 1);
    ini_write_real("reporting", "last_fix_offset_used", (variable_global_exists("match_report_last_fix_offset_used") && global.match_report_last_fix_offset_used) ? 1 : 0);
    ini_write_string("reporting", "last_fix_offset_report_id", variable_global_exists("match_report_last_fix_offset_report_id") ? string(global.match_report_last_fix_offset_report_id) : "");
    ini_write_real("reporting", "last_fix_offset_before_ms", variable_global_exists("match_report_last_fix_offset_before_ms") ? global.match_report_last_fix_offset_before_ms : 0);
    ini_write_real("reporting", "last_fix_offset_after_ms", variable_global_exists("match_report_last_fix_offset_after_ms") ? global.match_report_last_fix_offset_after_ms : 0);
    ini_write_real("reporting", "last_fix_offset_delta_ms", variable_global_exists("match_report_last_fix_offset_delta_ms") ? global.match_report_last_fix_offset_delta_ms : 0);
    ini_write_real("reporting", "last_fix_offset_average_diff_ms", variable_global_exists("match_report_last_fix_offset_average_diff_ms") ? global.match_report_last_fix_offset_average_diff_ms : 0);
    ini_write_real("reporting", "last_fix_offset_sample_count", variable_global_exists("match_report_last_fix_offset_sample_count") ? global.match_report_last_fix_offset_sample_count : 0);
    ini_write_real("reporting", "attempt_index", variable_global_exists("match_report_attempt_index") ? max(0, global.match_report_attempt_index) : 0);
    ini_write_real("interventions", "manual_adjustments_since_report", variable_global_exists("match_report_manual_adjustments_since_report") ? max(0, global.match_report_manual_adjustments_since_report) : 0);
    ini_write_real("interventions", "tap_tests_since_report", variable_global_exists("match_report_tap_tests_since_report") ? max(0, global.match_report_tap_tests_since_report) : 0);
    ini_write_real("interventions", "fix_offsets_since_report", variable_global_exists("match_report_fix_offsets_since_report") ? max(0, global.match_report_fix_offsets_since_report) : 0);
    ini_write_real("interventions", "total_manual_adjustments", variable_global_exists("match_report_total_manual_adjustments") ? max(0, global.match_report_total_manual_adjustments) : 0);
    ini_write_real("interventions", "total_tap_tests", variable_global_exists("match_report_total_tap_tests") ? max(0, global.match_report_total_tap_tests) : 0);
    ini_write_real("interventions", "total_fix_offsets", variable_global_exists("match_report_total_fix_offsets") ? max(0, global.match_report_total_fix_offsets) : 0);
    ini_write_real("interventions", "last_fix_offset_attempt_index", variable_global_exists("match_report_last_fix_offset_attempt_index") ? max(0, global.match_report_last_fix_offset_attempt_index) : 0);

    ini_close();

    if (persist_runtime_auto_offsets) {
        global.offset_auto_persisted_baseline = persisted_auto_value;
        global.offset_auto_musica_persisted_baseline =
            persisted_music_value;
    }
}

/// @function options_ensure_globals()
/// @description Garante que todas as globals persistidas tenham valores válidos.
function options_ensure_globals() {
    options_load_saved_settings();

    var defaults = settings_get_defaults();
    if (!variable_global_exists("calibration_method")) {
        global.calibration_method = defaults.calibration_method;
    }
    if (!variable_global_exists("auto_calibration_enabled")) {
        global.auto_calibration_enabled = defaults.auto_calibration_enabled;
    }
    if (!variable_global_exists("debug_info_enabled")) {
        global.debug_info_enabled = defaults.debug_info_enabled;
    }
    if (!variable_global_exists("hit_sound_enabled")) {
        global.hit_sound_enabled = defaults.hit_sound_enabled;
    }
    if (!variable_global_exists("match_report_enabled")) {
        global.match_report_enabled = defaults.match_report_enabled;
    }
    if (!variable_global_exists("fix_offset_mode_enabled")) {
        global.fix_offset_mode_enabled = defaults.fix_offset_mode_enabled;
    }
    if (!variable_global_exists("human_bot_enabled")) {
        global.human_bot_enabled = defaults.human_bot_enabled;
    }
    if (!variable_global_exists("music_volume")) {
        global.music_volume = defaults.music_volume;
    }
    if (!variable_global_exists("effects_volume")) {
        global.effects_volume = defaults.effects_volume;
    }
    if (!variable_global_exists("player_offset")) {
        global.player_offset = defaults.player_offset;
    }
    if (!variable_global_exists("debug_audio_late_ms")) {
        global.debug_audio_late_ms = defaults.debug_audio_late_ms;
    }
    if (!variable_global_exists("calibration_device_context_id")) {
        global.calibration_device_context_id =
            defaults.calibration_device_context_id;
    }
    if (!variable_global_exists("calibration_presentation_context_id")) {
        global.calibration_presentation_context_id =
            defaults.calibration_presentation_context_id;
    }
    if (!variable_global_exists("offset_auto")) {
        global.offset_auto = 0;
    }

    var offset_defaults = calibration_get_offset_config_defaults();
    if (!variable_global_exists("offset_global_jogador")) {
        global.offset_global_jogador = offset_defaults.offset_global_jogador;
    }
    if (!variable_global_exists("offset_auto_musica")) {
        global.offset_auto_musica = offset_defaults.offset_auto_musica;
    }
    if (!variable_global_exists("offset_auto_persisted_baseline")) {
        global.offset_auto_persisted_baseline = global.offset_auto;
    }
    if (
        !variable_global_exists(
            "offset_auto_musica_persisted_baseline"
        )
    ) {
        global.offset_auto_musica_persisted_baseline =
            global.offset_auto_musica;
    }
    if (!variable_global_exists("auto_offset_persistence_allowed")) {
        global.auto_offset_persistence_allowed =
            calibration_context_can_persist();
    }
    if (!variable_global_exists("offset_perfil")) {
        global.offset_perfil = offset_defaults.offset_perfil;
    }

    profiles_ensure_global();
    calibration_get_chart_offsets_cache();
    if (!variable_global_exists("match_report_next_id")) {
        global.match_report_next_id = 1;
    }
    if (!variable_global_exists("match_report_last_fix_offset_used")) {
        global.match_report_last_fix_offset_used = false;
    }
    if (!variable_global_exists("match_report_last_fix_offset_report_id")) {
        global.match_report_last_fix_offset_report_id = "";
    }
    if (!variable_global_exists("match_report_last_fix_offset_before_ms")) {
        global.match_report_last_fix_offset_before_ms = 0;
    }
    if (!variable_global_exists("match_report_last_fix_offset_after_ms")) {
        global.match_report_last_fix_offset_after_ms = 0;
    }
    if (!variable_global_exists("match_report_last_fix_offset_delta_ms")) {
        global.match_report_last_fix_offset_delta_ms = 0;
    }
    if (!variable_global_exists("match_report_last_fix_offset_average_diff_ms")) {
        global.match_report_last_fix_offset_average_diff_ms = 0;
    }
    if (!variable_global_exists("match_report_last_fix_offset_sample_count")) {
        global.match_report_last_fix_offset_sample_count = 0;
    }
    if (!variable_global_exists("match_report_attempt_index")) {
        global.match_report_attempt_index = 0;
    }
    if (!variable_global_exists("match_report_manual_adjustments_since_report")) {
        global.match_report_manual_adjustments_since_report = 0;
    }
    if (!variable_global_exists("match_report_tap_tests_since_report")) {
        global.match_report_tap_tests_since_report = 0;
    }
    if (!variable_global_exists("match_report_fix_offsets_since_report")) {
        global.match_report_fix_offsets_since_report = 0;
    }
    if (!variable_global_exists("match_report_total_manual_adjustments")) {
        global.match_report_total_manual_adjustments = 0;
    }
    if (!variable_global_exists("match_report_total_tap_tests")) {
        global.match_report_total_tap_tests = 0;
    }
    if (!variable_global_exists("match_report_total_fix_offsets")) {
        global.match_report_total_fix_offsets = 0;
    }
    if (!variable_global_exists("match_report_last_fix_offset_attempt_index")) {
        global.match_report_last_fix_offset_attempt_index = 0;
    }
    calibration_experiment_load_config();
    global.auto_offset_persistence_allowed =
        calibration_context_can_persist();
    options_apply_calibration_method_flags(options_get_calibration_method());
    options_reset_legacy_diff_buffers();
}

/// @function options_apply_audio_settings()
/// @description Aplica as opções globais de áudio aos sons do projeto.
function options_apply_audio_settings() {
    var music_gain = clamp(variable_global_exists("music_volume") ? global.music_volume : 1, 0, 1);
    audio_sound_gain(snd_song, music_gain, 0);

    var effects_gain = clamp(variable_global_exists("effects_volume") ? global.effects_volume : 1, 0, 1);
    audio_sound_gain(snd_hit, effects_gain, 0);
}

/// @function options_get_effects_gain()
/// @description Retorna o ganho atual dos efeitos.
/// @return {Real} Ganho entre 0 e 1.
function options_get_effects_gain() {
    return clamp(variable_global_exists("effects_volume") ? global.effects_volume : 1, 0, 1);
}

/// @function options_should_play_hit_sound()
/// @description Informa se o hit sound deve ser reproduzido.
/// @return {Bool} true quando o som deve tocar.
function options_should_play_hit_sound() {
    var defaults = settings_get_defaults();
    var enabled = variable_global_exists("hit_sound_enabled") ? global.hit_sound_enabled : defaults.hit_sound_enabled;
    return enabled && options_get_effects_gain() > 0;
}

/// @function options_play_hit_sound([priority], [loop], [pitch], [effect], [effect_param])
/// @description Reproduz o hit sound respeitando as configurações globais.
function options_play_hit_sound(priority = 0, loop = false, pitch = 1, effect = 0, effect_param = 0) {
    if (!options_should_play_hit_sound()) {
        return;
    }

    var gain = options_get_effects_gain();
    audio_sound_gain(snd_hit, gain, 0);
    audio_play_sound(snd_hit, priority, loop, pitch, effect, effect_param);
}

/// @function options_play_ui_sound()
/// @description Hook mantido para futuras interações de UI.
function options_play_ui_sound() {
    return;
}
#endregion

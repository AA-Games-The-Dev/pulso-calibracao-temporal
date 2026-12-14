/// @description Automacao interna para validacoes do GameMaker Desktop Tester.

/// @function matrix_debug_tools_dir()
/// @description Retorna a pasta estavel usada pelos artefatos de teste.
/// @return {String} Caminho absoluto da pasta de artefatos.
function matrix_debug_tools_dir() {
    var dir_path = working_directory + "debug_logs/";

    if (!directory_exists(dir_path)) {
        directory_create(dir_path);
    }

    return dir_path;
}

/// @function matrix_debug_tools_path(file_name)
/// @description Monta um caminho dentro da pasta de artefatos.
/// @param {String} file_name Nome do arquivo.
/// @return {String} Caminho absoluto.
function matrix_debug_tools_path(file_name) {
    return matrix_debug_tools_dir() + string(file_name);
}

/// @function matrix_debug_tools_read_text(path)
/// @description Le um arquivo texto inteiro.
/// @param {String} path Caminho do arquivo.
/// @return {String|Undefined} Conteudo do arquivo ou undefined em falha.
function matrix_debug_tools_read_text(path) {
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

/// @function matrix_debug_tools_write_text(path, text)
/// @description Escreve texto em um arquivo, criando a pasta quando necessario.
/// @param {String} path Caminho do arquivo.
/// @param {String} text Conteudo a escrever.
/// @return {Bool} true em sucesso.
function matrix_debug_tools_write_text(path, text) {
    var dir_path = filename_path(path);

    if (string_length(dir_path) > 0 && !directory_exists(dir_path)) {
        directory_create(dir_path);
    }

    var file_id = file_text_open_write(path);
    if (file_id < 0) {
        return false;
    }

    file_text_write_string(file_id, string(text));
    return file_text_close(file_id);
}

/// @function matrix_debug_tools_backup_file_bytes(path)
/// @description Mantem uma copia binaria para restauracao sem alterar quebras de linha.
/// @param {String} path Arquivo a preservar.
/// @return {Struct} Snapshot com buffer, tamanho e SHA-1.
function matrix_debug_tools_backup_file_bytes(path) {
    var existed = file_exists(path);
    var data_buffer = existed ? buffer_load(path) : -1;
    var valid = !existed || data_buffer >= 0;
    var data_size = valid && existed ? buffer_get_size(data_buffer) : 0;
    return {
        path: path,
        existed: existed,
        buffer: data_buffer,
        size: data_size,
        sha1: valid && existed ? buffer_sha1(data_buffer, 0, data_size) : "",
        valid: valid
    };
}

/// @function matrix_debug_tools_restore_file_bytes(snapshot)
/// @description Restaura e verifica tamanho/SHA-1; sempre libera os buffers criados.
/// @param {Struct} snapshot Snapshot retornado por matrix_debug_tools_backup_file_bytes.
/// @return {Bool} true quando o estado final coincide com o snapshot.
function matrix_debug_tools_restore_file_bytes(snapshot) {
    if (!is_struct(snapshot) || !struct_exists(snapshot, "valid") || !snapshot.valid) {
        return false;
    }

    if (!snapshot.existed) {
        if (file_exists(snapshot.path)) {
            file_delete(snapshot.path);
        }
        return !file_exists(snapshot.path);
    }

    if (snapshot.buffer < 0) {
        return false;
    }

    buffer_save(snapshot.buffer, snapshot.path);
    var verify_buffer = file_exists(snapshot.path) ? buffer_load(snapshot.path) : -1;
    var verified = false;
    if (verify_buffer >= 0) {
        var verify_size = buffer_get_size(verify_buffer);
        verified =
            verify_size == snapshot.size &&
            buffer_sha1(verify_buffer, 0, verify_size) == snapshot.sha1;
        buffer_delete(verify_buffer);
    }

    buffer_delete(snapshot.buffer);
    snapshot.buffer = -1;
    return verified;
}

/// @function matrix_debug_tools_read_auto_persistence_snapshot(chart_id)
/// @description Le somente os campos de offset que o produto pode alterar, antes do teardown externo.
function matrix_debug_tools_read_auto_persistence_snapshot(chart_id) {
    var path = options_get_save_path();
    var snapshot = {
        settings_exists: file_exists(path),
        generic_auto_present: false,
        generic_music_present: false,
        generic_auto_ms: undefined,
        generic_music_ms: undefined,
        chart_registered: false,
        chart_auto_ms: undefined,
        chart_music_ms: undefined
    };
    if (!snapshot.settings_exists) {
        return snapshot;
    }

    ini_open(path);
    snapshot.generic_auto_present =
        ini_key_exists("calibration", "offset_auto");
    snapshot.generic_music_present =
        ini_key_exists("calibration", "offset_auto_musica");
    if (snapshot.generic_auto_present) {
        snapshot.generic_auto_ms =
            ini_read_real("calibration", "offset_auto", 0);
    }
    if (snapshot.generic_music_present) {
        snapshot.generic_music_ms =
            ini_read_real("calibration", "offset_auto_musica", 0);
    }

    var registry_section = calibration_get_chart_registry_section();
    var registry_count = max(
        0,
        floor(ini_read_real(registry_section, "count", 0))
    );
    for (var registry_i = 0; registry_i < registry_count; registry_i++) {
        if (
            ini_read_string(
                registry_section,
                "chart_id_" + string(registry_i),
                ""
            ) == string(chart_id)
        ) {
            snapshot.chart_registered = true;
            break;
        }
    }
    if (snapshot.chart_registered) {
        var chart_section = "chart_" + string(chart_id);
        snapshot.chart_auto_ms =
            ini_read_real(chart_section, "offset_auto", 0);
        snapshot.chart_music_ms =
            ini_read_real(chart_section, "offset_auto_musica", 0);
    }
    ini_close();
    return snapshot;
}

/// @function matrix_debug_tools_auto_persistence_snapshot_equal(a, b)
/// @description Compara o estado de offsets antes da restauracao binaria do harness.
function matrix_debug_tools_auto_persistence_snapshot_equal(a, b) {
    if (!is_struct(a) || !is_struct(b)) {
        return false;
    }
    if (
        a.settings_exists != b.settings_exists ||
        a.generic_auto_present != b.generic_auto_present ||
        a.generic_music_present != b.generic_music_present ||
        a.chart_registered != b.chart_registered
    ) {
        return false;
    }
    if (
        a.generic_auto_present &&
        abs(a.generic_auto_ms - b.generic_auto_ms) > 0.001
    ) {
        return false;
    }
    if (
        a.generic_music_present &&
        abs(a.generic_music_ms - b.generic_music_ms) > 0.001
    ) {
        return false;
    }
    if (
        a.chart_registered &&
        (
            abs(a.chart_auto_ms - b.chart_auto_ms) > 0.001 ||
            abs(a.chart_music_ms - b.chart_music_ms) > 0.001
        )
    ) {
        return false;
    }
    return true;
}

/// @function matrix_debug_tools_write_json(file_name, payload)
/// @description Escreve um payload JSON dentro da pasta de artefatos.
/// @param {String} file_name Nome do arquivo.
/// @param {Struct} payload Dados do JSON.
/// @return {Bool} true em sucesso.
function matrix_debug_tools_write_json(file_name, payload) {
    return matrix_debug_tools_write_text(matrix_debug_tools_path(file_name), json_stringify(payload, false));
}

/// @function matrix_debug_tools_append_log(message)
/// @description Acrescenta uma linha ao log de automacao.
/// @param {String} message Mensagem de log.
function matrix_debug_tools_append_log(message) {
    var path = matrix_debug_tools_path("matrix_debug_tools.log");
    var file_id = file_text_open_append(path);

    if (file_id < 0) {
        return;
    }

    file_text_write_string(file_id, date_datetime_string(date_current_datetime()) + " " + string(message));
    file_text_writeln(file_id);
    file_text_close(file_id);
}

/// @function matrix_debug_tools_add_check(result, name, passed, details)
/// @description Registra um assert de validacao no resultado final.
/// @param {Struct} result Resultado agregado.
/// @param {String} name Nome do assert.
/// @param {Bool} passed Resultado do assert.
/// @param {Struct} details Detalhes extras.
function matrix_debug_tools_add_check(result, name, passed, details) {
    var check = {
        name: string(name),
        passed: passed,
        details: details
    };

    array_push(result.checks, check);

    if (!passed) {
        result.passed = false;
    }
}

/// @function matrix_debug_tools_find_option_entry(entries, token, entry_type)
/// @description Localiza uma entrada do menu de opcoes por trecho de label e tipo.
/// @param {Array<Struct>} entries Entradas do modelo de opcoes.
/// @param {String} token Trecho ASCII esperado na label.
/// @param {String} entry_type Tipo esperado ou string vazia.
/// @return {Struct|Undefined} Entrada encontrada.
function matrix_debug_tools_find_option_entry(entries, token, entry_type) {
    for (var i = 0; i < array_length(entries); i++) {
        var entry = entries[i];

        if (!is_struct(entry) || !struct_exists(entry, "label") || !struct_exists(entry, "type")) {
            continue;
        }

        var label_match = string_pos(string(token), string(entry.label)) > 0;
        var type_match = string_length(entry_type) <= 0 || string(entry.type) == string(entry_type);

        if (label_match && type_match) {
            return entry;
        }
    }

    return undefined;
}

/// @function matrix_debug_tools_run_options_checks(result)
/// @description Valida as novas entradas de opcoes e o toggle de debug.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_options_checks(result) {
    options_ensure_globals();
    var settings_snapshot =
        matrix_debug_tools_backup_file_bytes(options_get_save_path());

    var entries = options_create_entries();
    var method_entry = matrix_debug_tools_find_option_entry(entries, "Metodo", "choice");
    var debug_entry = matrix_debug_tools_find_option_entry(entries, "Debug", "toggle");
    var report_entry = matrix_debug_tools_find_option_entry(entries, "Relatorio", "toggle");
    var human_bot_entry = matrix_debug_tools_find_option_entry(entries, "Bot", "toggle");
    var latency_entry = matrix_debug_tools_find_option_entry(entries, "Latencia", "choice");
    var output_route_entry =
        matrix_debug_tools_find_option_entry(entries, "Saida Declarada", "choice");
    var presentation_entry =
        matrix_debug_tools_find_option_entry(
            entries,
            "Apresentacao Declarada",
            "choice"
        );
    var reset_entry = matrix_debug_tools_find_option_entry(entries, "Resetar", "action");

    matrix_debug_tools_add_check(result, "options_model_contains_new_entries",
        !is_undefined(method_entry) &&
            !is_undefined(debug_entry) &&
            !is_undefined(latency_entry) &&
            !is_undefined(output_route_entry) &&
            !is_undefined(presentation_entry) &&
            is_undefined(reset_entry),
        {
            entry_count: array_length(entries),
            has_method_choice: !is_undefined(method_entry),
            has_debug: !is_undefined(debug_entry),
            has_latency_choice: !is_undefined(latency_entry),
            has_declared_output_route:
                !is_undefined(output_route_entry),
            has_declared_presentation:
                !is_undefined(presentation_entry),
            reset_is_button_not_list_entry: is_undefined(reset_entry)
        });

    matrix_debug_tools_add_check(result, "options_model_contains_report_toggle",
        !is_undefined(report_entry),
        {
            entry_count: array_length(entries),
            has_report_toggle: !is_undefined(report_entry)
        });

    matrix_debug_tools_add_check(result, "options_model_contains_human_bot_toggle",
        !is_undefined(human_bot_entry),
        {
            entry_count: array_length(entries),
            has_human_bot_toggle: !is_undefined(human_bot_entry)
        });

    var debug_toggle_ok = false;
    var old_debug = global.debug_info_enabled;
    var old_method = options_get_calibration_method();
    var old_auto = variable_global_exists("auto_calibration_enabled") ? global.auto_calibration_enabled : true;
    var old_fix = variable_global_exists("fix_offset_mode_enabled") ? global.fix_offset_mode_enabled : false;
    var old_report = variable_global_exists("match_report_enabled") ? global.match_report_enabled : false;
    var old_human_bot = variable_global_exists("human_bot_enabled") ? global.human_bot_enabled : false;
    var old_player_offset = variable_global_exists("player_offset") ? global.player_offset : 0;
    var old_offset_user = variable_global_exists("offset_user") ? global.offset_user : old_player_offset;
    var old_latency = variable_global_exists("debug_audio_late_ms") ? global.debug_audio_late_ms : 0;
    var old_attempt_index = variable_global_exists("match_report_attempt_index") ? global.match_report_attempt_index : 0;
    var old_manual_since = variable_global_exists("match_report_manual_adjustments_since_report") ? global.match_report_manual_adjustments_since_report : 0;
    var old_tap_since = variable_global_exists("match_report_tap_tests_since_report") ? global.match_report_tap_tests_since_report : 0;
    var old_fix_since = variable_global_exists("match_report_fix_offsets_since_report") ? global.match_report_fix_offsets_since_report : 0;
    var old_manual_total = variable_global_exists("match_report_total_manual_adjustments") ? global.match_report_total_manual_adjustments : 0;
    var old_tap_total = variable_global_exists("match_report_total_tap_tests") ? global.match_report_total_tap_tests : 0;
    var old_fix_total = variable_global_exists("match_report_total_fix_offsets") ? global.match_report_total_fix_offsets : 0;
    var old_last_fix_attempt = variable_global_exists("match_report_last_fix_offset_attempt_index") ? global.match_report_last_fix_offset_attempt_index : 0;
    var old_output_route = variable_global_exists(
        "calibration_device_context_id"
    )
        ? global.calibration_device_context_id
        : "";
    var old_presentation_context = variable_global_exists(
        "calibration_presentation_context_id"
    )
        ? global.calibration_presentation_context_id
        : "";
    var old_experiment_enabled =
        variable_global_exists("experiment_enabled") &&
        global.experiment_enabled;

    if (!is_undefined(debug_entry) && is_callable(debug_entry.get) && is_callable(debug_entry.set)) {
        var requested_value = !old_debug;
        debug_entry.set(requested_value);
        var changed = debug_entry.get() == requested_value && global.debug_info_enabled == requested_value;

        debug_entry.set(old_debug);
        var restored = debug_entry.get() == old_debug && global.debug_info_enabled == old_debug;
        debug_toggle_ok = changed && restored;
    }

    matrix_debug_tools_add_check(result, "debug_info_toggle_changes_and_restores_global",
        debug_toggle_ok,
        { restored_value: old_debug });

    var report_toggle_ok = false;
    if (!is_undefined(report_entry) && is_callable(report_entry.get) && is_callable(report_entry.set)) {
        var requested_report_value = !old_report;
        report_entry.set(requested_report_value);
        var report_changed = report_entry.get() == requested_report_value && global.match_report_enabled == requested_report_value;

        report_entry.set(old_report);
        var report_restored = report_entry.get() == old_report && global.match_report_enabled == old_report;
        report_toggle_ok = report_changed && report_restored;
    }

    matrix_debug_tools_add_check(result, "report_toggle_changes_and_restores_global",
        report_toggle_ok,
        { restored_value: old_report });

    var human_bot_toggle_ok = false;
    if (!is_undefined(human_bot_entry) && is_callable(human_bot_entry.get) && is_callable(human_bot_entry.set)) {
        var requested_bot_value = !old_human_bot;
        human_bot_entry.set(requested_bot_value);
        var bot_changed = human_bot_entry.get() == requested_bot_value && global.human_bot_enabled == requested_bot_value;

        human_bot_entry.set(old_human_bot);
        var bot_restored = human_bot_entry.get() == old_human_bot && global.human_bot_enabled == old_human_bot;
        human_bot_toggle_ok = bot_changed && bot_restored;
    }

    matrix_debug_tools_add_check(result, "human_bot_toggle_changes_and_restores_global",
        human_bot_toggle_ok,
        { restored_value: old_human_bot });

    var preset_contract_ok = false;
    var manual_slider_ok = false;
    var tap_action_ok = false;
    var tap_compensation_sign_ok = false;
    var latency_choice_ok = false;

    if (!is_undefined(method_entry) && is_callable(method_entry.set)) {
        options_set_calibration_method("auto");
        var auto_ok = global.auto_calibration_enabled && !global.fix_offset_mode_enabled && options_get_calibration_method() == "auto";

        options_set_calibration_method("fix_offset");
        var fix_ok = global.fix_offset_mode_enabled && !global.auto_calibration_enabled && options_get_calibration_method() == "fix_offset";

        options_set_calibration_method("manual");
        var manual_entries = options_create_entries();
        var manual_entry = matrix_debug_tools_find_option_entry(manual_entries, "Offset Manual", "range");
        if (!is_undefined(manual_entry) && is_callable(manual_entry.set)) {
            manual_entry.set(35);
            manual_slider_ok = global.player_offset == 35;
        }

        options_set_calibration_method("tap_test");
        var tap_entries = options_create_entries();
        var tap_entry = matrix_debug_tools_find_option_entry(tap_entries, "Tap test", "action");
        tap_action_ok = !is_undefined(tap_entry) && struct_exists(tap_entry, "run") && is_callable(tap_entry.run);

        preset_contract_ok = auto_ok && fix_ok && !global.auto_calibration_enabled && !global.fix_offset_mode_enabled && options_get_calibration_method() == "tap_test";
    }

    var tap_positive_state = calibration_create_manual_state(0, 3);
    calibration_manual_register_sample(tap_positive_state, 20, "Great");
    calibration_manual_register_sample(tap_positive_state, 30, "Great");
    calibration_manual_register_sample(tap_positive_state, 40, "Great");

    var tap_negative_state = calibration_create_manual_state(0, 3);
    calibration_manual_register_sample(tap_negative_state, -20, "Great");
    calibration_manual_register_sample(tap_negative_state, -30, "Great");
    calibration_manual_register_sample(tap_negative_state, -40, "Great");

    tap_compensation_sign_ok =
        tap_positive_state.ready &&
        tap_positive_state.result == -30 &&
        tap_positive_state.preview_offset == -30 &&
        tap_negative_state.ready &&
        tap_negative_state.result == 30 &&
        tap_negative_state.preview_offset == 30;

    if (!is_undefined(latency_entry) && is_callable(latency_entry.set)) {
        latency_entry.set(2);
        latency_choice_ok = global.debug_audio_late_ms == 100;
    }

    // Estas entradas representam a UI local, portanto um manifesto experimental
    // eventualmente carregado nao deve substituir os valores sob teste.
    global.experiment_enabled = false;
    global.calibration_device_context_id = "user_wired_headphones";
    global.calibration_presentation_context_id = "user_display_b";
    var declared_context_ok =
        options_get_output_route_index() == 2 &&
        options_get_output_route_label() == "Fone com fio" &&
        options_get_presentation_context_index() == 2 &&
        options_get_presentation_context_label() == "Tela B" &&
        calibration_context_can_persist();
    global.calibration_device_context_id = "";
    var missing_output_is_session_only =
        !calibration_context_can_persist() &&
        calibration_context_has_declared_presentation_id();
    global.calibration_device_context_id = "user_wired_headphones";
    global.calibration_presentation_context_id = "";
    var missing_presentation_is_session_only =
        calibration_context_has_declared_device_id() &&
        !calibration_context_can_persist();
    global.calibration_device_context_id = "";
    var empty_context_is_session_only =
        options_get_output_route_index() == 0 &&
        options_get_presentation_context_index() == 0 &&
        !calibration_context_can_persist();
    global.calibration_device_context_id = old_output_route;
    global.calibration_presentation_context_id = old_presentation_context;
    global.experiment_enabled = old_experiment_enabled;

    global.player_offset = old_player_offset;
    global.offset_user = old_offset_user;
    global.debug_audio_late_ms = old_latency;
    global.match_report_attempt_index = old_attempt_index;
    global.match_report_manual_adjustments_since_report = old_manual_since;
    global.match_report_tap_tests_since_report = old_tap_since;
    global.match_report_fix_offsets_since_report = old_fix_since;
    global.match_report_total_manual_adjustments = old_manual_total;
    global.match_report_total_tap_tests = old_tap_total;
    global.match_report_total_fix_offsets = old_fix_total;
    global.match_report_last_fix_offset_attempt_index = old_last_fix_attempt;
    options_set_calibration_method(old_method);
    options_save_settings();
    var options_settings_restored_exactly =
        matrix_debug_tools_restore_file_bytes(settings_snapshot);

    matrix_debug_tools_add_check(result, "calibration_method_presets_are_exclusive",
        preset_contract_ok && manual_slider_ok && tap_action_ok && tap_compensation_sign_ok,
        {
            restored_method: old_method,
            previous_auto: old_auto,
            previous_fix_offset: old_fix,
            restored_auto: global.auto_calibration_enabled,
            restored_fix_offset: global.fix_offset_mode_enabled,
            manual_slider_ok: manual_slider_ok,
            tap_action_ok: tap_action_ok,
            tap_compensation_sign_ok: tap_compensation_sign_ok
        });

    matrix_debug_tools_add_check(result, "artificial_latency_choice_changes_and_restores_global",
        latency_choice_ok,
        { restored_latency_ms: old_latency });
    matrix_debug_tools_add_check(
        result,
        "declared_output_and_presentation_gate_persistence",
        declared_context_ok &&
            missing_output_is_session_only &&
            missing_presentation_is_session_only &&
            empty_context_is_session_only,
        {
            declared_context_ok: declared_context_ok,
            missing_output_is_session_only:
                missing_output_is_session_only,
            missing_presentation_is_session_only:
                missing_presentation_is_session_only,
            empty_context_is_session_only: empty_context_is_session_only,
            restored_output_route: old_output_route,
            restored_presentation_context: old_presentation_context
        }
    );
    matrix_debug_tools_add_check(
        result,
        "options_checks_restore_settings_bytes",
        options_settings_restored_exactly,
        {
            had_settings_backup: settings_snapshot.existed,
            binary_restore_verified: options_settings_restored_exactly
        }
    );
}

/// @function matrix_debug_tools_run_reset_checks(result)
/// @description Exercita reset de save e restaura o INI original depois do teste.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_reset_checks(result) {
    var settings_path = options_get_save_path();
    var settings_snapshot = matrix_debug_tools_backup_file_bytes(settings_path);

    global.calibration_method = "fix_offset";
    global.auto_calibration_enabled = false;
    global.debug_info_enabled = false;
    global.hit_sound_enabled = false;
    global.match_report_enabled = true;
    global.fix_offset_mode_enabled = true;
    global.human_bot_enabled = true;
    global.music_volume = 0.25;
    global.effects_volume = 0.35;
    global.player_offset = 12;
    global.debug_audio_late_ms = 150;
    global.calibration_device_context_id = "user_bluetooth";
    global.calibration_presentation_context_id = "user_tv_projector";
    global.offset_global_jogador = 34;
    global.offset_auto = 56;
    global.offset_auto_musica = 78;
    global.offset_perfil = 90;
    global.offset_profiles = [{ offset_ms: 11, jitter_ms: 2, uses: 1 }];
    global.calibration_state_by_chart = { debug_chart: { pending_offset: 45 } };
    global.calibration_session_offsets = {
        debug_chart: {
            offset_auto: 56,
            offset_auto_musica: 56
        }
    };
    global.auto_offset_persistence_allowed = false;
    global.match_report_next_id = 4321;
    global.match_report_last_fix_offset_used = true;
    global.match_report_last_fix_offset_report_id = "debug_report";
    global.match_report_last_fix_offset_before_ms = 10;
    global.match_report_last_fix_offset_after_ms = 20;
    global.match_report_last_fix_offset_delta_ms = 10;
    global.match_report_last_fix_offset_average_diff_ms = -10;
    global.match_report_last_fix_offset_sample_count = 8;
    global.match_report_attempt_index = 9;
    global.match_report_manual_adjustments_since_report = 3;
    global.match_report_tap_tests_since_report = 2;
    global.match_report_fix_offsets_since_report = 1;
    global.match_report_total_manual_adjustments = 6;
    global.match_report_total_tap_tests = 4;
    global.match_report_total_fix_offsets = 2;
    global.match_report_last_fix_offset_attempt_index = 8;
    calibration_register_chart_offset("debug_chart", 22, 33);
    options_save_settings();

    var reset_ran = options_reset_saved_settings();
    var defaults = settings_get_defaults();
    var offset_defaults = calibration_get_offset_config_defaults();
    var cache = calibration_get_chart_offsets_cache();

    var reset_ok =
        reset_ran &&
        options_get_calibration_method() == defaults.calibration_method &&
        global.auto_calibration_enabled == defaults.auto_calibration_enabled &&
        global.debug_info_enabled == defaults.debug_info_enabled &&
        global.hit_sound_enabled == defaults.hit_sound_enabled &&
        global.match_report_enabled == defaults.match_report_enabled &&
        global.fix_offset_mode_enabled == defaults.fix_offset_mode_enabled &&
        variable_global_exists("human_bot_enabled") &&
        global.human_bot_enabled == defaults.human_bot_enabled &&
        global.music_volume == defaults.music_volume &&
        global.effects_volume == defaults.effects_volume &&
        global.player_offset == defaults.player_offset &&
        global.debug_audio_late_ms == defaults.debug_audio_late_ms &&
        global.calibration_device_context_id ==
            defaults.calibration_device_context_id &&
        global.calibration_presentation_context_id ==
            defaults.calibration_presentation_context_id &&
        global.offset_global_jogador == offset_defaults.offset_global_jogador &&
        global.offset_auto_musica == offset_defaults.offset_auto_musica &&
        global.offset_auto_persisted_baseline ==
            offset_defaults.offset_auto_musica &&
        global.offset_auto_musica_persisted_baseline ==
            offset_defaults.offset_auto_musica &&
        global.auto_offset_persistence_allowed ==
            calibration_context_can_persist() &&
        global.offset_perfil == offset_defaults.offset_perfil &&
        global.match_report_next_id == 1 &&
        !global.match_report_last_fix_offset_used &&
        global.match_report_attempt_index == 0 &&
        global.match_report_manual_adjustments_since_report == 0 &&
        global.match_report_tap_tests_since_report == 0 &&
        global.match_report_fix_offsets_since_report == 0 &&
        global.match_report_total_manual_adjustments == 0 &&
        global.match_report_total_tap_tests == 0 &&
        global.match_report_total_fix_offsets == 0 &&
        global.match_report_last_fix_offset_attempt_index == 0 &&
        array_length(global.offset_profiles) == 0 &&
        array_length(
            struct_get_names(global.calibration_session_offsets)
        ) == 0 &&
        !struct_exists(cache, "debug_chart");

    // Um offset efetivo de sessao pode coexistir com saves de opcoes sem
    // vazar para os campos genericos de calibracao.
    global.offset_auto_persisted_baseline = 12;
    global.offset_auto_musica_persisted_baseline = 13;
    global.offset_auto = 112;
    global.offset_auto_musica = 113;
    global.auto_offset_persistence_allowed = false;
    options_save_settings();
    var guarded_snapshot =
        matrix_debug_tools_read_auto_persistence_snapshot(
            "debug_session_only_guard"
        );
    var session_only_guard_preserves_persistent_baseline =
        guarded_snapshot.generic_auto_present &&
        guarded_snapshot.generic_music_present &&
        abs(guarded_snapshot.generic_auto_ms - 12) < 0.001 &&
        abs(guarded_snapshot.generic_music_ms - 13) < 0.001;

    var settings_restored_exactly = matrix_debug_tools_restore_file_bytes(settings_snapshot);

    global.options_loaded = false;
    options_ensure_globals();

    matrix_debug_tools_add_check(result, "reset_save_restores_defaults_and_clears_learned_state",
        reset_ok &&
            session_only_guard_preserves_persistent_baseline &&
            settings_restored_exactly,
        {
            had_settings_backup: settings_snapshot.existed,
            restored_original_file: settings_restored_exactly,
            binary_restore_verified: settings_restored_exactly,
            session_only_guard_preserves_persistent_baseline:
                session_only_guard_preserves_persistent_baseline
        });
}

/// @function matrix_debug_tools_run_profile_auto_calibration_gate_checks(result)
/// @description Valida que observacao passiva nao aprende nem salva perfis fora da auto calibracao.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_profile_auto_calibration_gate_checks(result) {
    profiles_ensure_global();

    var old_profiles = global.offset_profiles;
    var old_offset_perfil = variable_global_exists("offset_perfil") ? global.offset_perfil : 0;

    global.offset_profiles = [];
    global.offset_perfil = 25;

    var observation_state = calibration_profile_observation_create_state(12);
    for (var passive_i = 0; passive_i < 6; passive_i++) {
        var passive_context_sample = calibration_profile_context_from_diff(8 + passive_i, 0, 0);
        calibration_profile_observation_record_sample(observation_state, passive_context_sample, passive_i * 300);
    }

    var passive_does_not_mutate =
        array_length(global.offset_profiles) == 0 &&
        global.offset_perfil == 25 &&
        observation_state.sample_count == 6 &&
        observation_state.has_samples &&
        !is_undefined(observation_state.observed_offset) &&
        !is_undefined(observation_state.jitter_ms) &&
        observation_state.observed_offset < 0;

    var learning_state = scr_profiles_create_learning_state({
        sample_target: 3,
        match_threshold_ms: 9,
        jitter_blend: 0.35
    });

    scr_profiles_record_sample(learning_state, 11, 0, "Perfect", 0, 4);
    scr_profiles_record_sample(learning_state, 12, 300, "Great", 1, 4);
    scr_profiles_record_sample(learning_state, 13, 600, "Perfect", 2, 4);

    var learning_result = scr_profiles_finalize_learning(learning_state);
    var auto_learning_still_works =
        learning_result.ready &&
        !learning_result.matched &&
        struct_exists(learning_result, "learned") &&
        array_length(global.offset_profiles) == 1;

    global.offset_profiles = old_profiles;
    global.offset_perfil = old_offset_perfil;

    matrix_debug_tools_add_check(result, "profile_learning_is_auto_calibration_gated",
        passive_does_not_mutate && auto_learning_still_works,
        {
            passive_does_not_mutate: passive_does_not_mutate,
            auto_learning_still_works: auto_learning_still_works,
            passive_sample_count: observation_state.sample_count,
            passive_observed_offset_ms: observation_state.observed_offset,
            passive_jitter_ms: observation_state.jitter_ms
        });
}

/// @function matrix_debug_tools_run_live_checkpoint_profile_checks(result)
/// @description Valida o ajuste temporario por checkpoint e a separacao entre perfil e offset de musica.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_live_checkpoint_profile_checks(result) {
    profiles_ensure_global();

    var old_profiles = global.offset_profiles;
    global.offset_profiles = [];

    var state = calibration_create_state("matrix_debug_live_profile", 0);
    var cfg = calibration_get_session_offset_config();
    var active_profile_offset = -30;
    var simulated_diff_with_profile = 10;
    var music_residual = calibration_music_residual_from_diff(simulated_diff_with_profile, 0, 0);
    var profile_context = calibration_profile_context_from_diff(simulated_diff_with_profile, active_profile_offset, 0);
    var profile_does_not_pollute_music_offset =
        music_residual == simulated_diff_with_profile &&
        profile_context == -40;

    // O primeiro marco agora exige seis amostras finas, cobertura de lanes e baixa dispersao.
    var checkpoint_samples = [32, 31, 33, 32, 31, 32];
    for (var checkpoint_i = 0; checkpoint_i < array_length(checkpoint_samples); checkpoint_i++) {
        diff_buffer_push(
            checkpoint_samples[checkpoint_i],
            checkpoint_i * 260,
            (checkpoint_i mod 2 == 0) ? "Perfect" : "Great",
            checkpoint_i mod 4,
            4,
            state
        );
    }

    var progress = calibration_process_milestones(state, 0, true);
    var temporary = calibration_apply_temporary_session_offset(state, progress.offset_auto, false);

    // Uma estimativa fora da faixa configurada deve ser inconclusiva, nunca salva por clamp.
    var saturated_state = calibration_create_state("matrix_debug_saturated", 0);
    saturated_state.stage = array_length(saturated_state.milestones) - 1;
    for (var saturated_i = 0; saturated_i < 32; saturated_i++) {
        diff_buffer_push(-400, saturated_i * 260, "Perfect", saturated_i mod 4, 4, saturated_state);
    }
    var saturated_progress = calibration_process_milestones(saturated_state, 0, true);
    var milestone_config = calibration_get_milestone_config();
    var saturated_result_is_inconclusive =
        milestone_config.declared_max_offset_ms == 300 &&
        milestone_config.max_total_offset_ms == 320 &&
        !saturated_progress.completed &&
        saturated_progress.offset_auto == 0 &&
        saturated_state.saturated &&
        saturated_state.inconclusive &&
        !saturated_state.pending_offset_ready;

    // O caminho persistente so conclui com 32 amostras finas confiaveis.
    var persistent_state = calibration_create_state("matrix_debug_persistent", 0);
    persistent_state.stage = array_length(persistent_state.milestones) - 1;
    for (var persistent_i = 0; persistent_i < 32; persistent_i++) {
        diff_buffer_push(-100, persistent_i * 260, "Perfect", persistent_i mod 4, 4, persistent_state);
    }
    var persistent_progress = calibration_process_milestones(persistent_state, 0, true);
    var persistent_result_requires_fine_evidence =
        persistent_progress.completed &&
        persistent_progress.offset_auto == 100 &&
        persistent_state.pending_offset_ready &&
        persistent_state.pending_offset == 100 &&
        persistent_state.last_confidence.sample_count == 32 &&
        persistent_state.last_confidence.lane_coverage == 4;

    var almost_persistent_state = calibration_create_state("matrix_debug_almost_persistent", 0);
    almost_persistent_state.stage = array_length(almost_persistent_state.milestones) - 1;
    for (var almost_i = 0; almost_i < 31; almost_i++) {
        diff_buffer_push(-100, almost_i * 260, "Perfect", almost_i mod 4, 4, almost_persistent_state);
    }
    var almost_persistent_progress = calibration_process_milestones(almost_persistent_state, 0, true);
    var thirty_one_samples_do_not_persist =
        !almost_persistent_progress.completed &&
        !almost_persistent_state.complete &&
        !almost_persistent_state.pending_offset_ready;

    // Observacoes amplas podem aliviar a sessao, mas ficam em buffer separado e nunca persistem.
    var coarse_state = calibration_create_state("matrix_debug_coarse", 0);
    for (var coarse_i = 0; coarse_i < calibration_get_milestone_config().coarse_sample_target; coarse_i++) {
        diff_buffer_push(180, coarse_i * 260, "Observed", coarse_i mod 4, 4, coarse_state.coarse_state, true);
    }
    var coarse_first_block = calibration_process_coarse_observations(
        coarse_state.coarse_state
    );
    for (var coarse_confirm_i = 0; coarse_confirm_i < calibration_get_milestone_config().coarse_sample_target; coarse_confirm_i++) {
        diff_buffer_push(
            178,
            (coarse_confirm_i + 10) * 260,
            "Observed",
            coarse_confirm_i mod 4,
            4,
            coarse_state.coarse_state,
            true
        );
    }
    var coarse_result = calibration_process_coarse_observations(
        coarse_state.coarse_state
    );
    var coarse_temporary = calibration_apply_temporary_session_offset(
        coarse_state,
        coarse_result.ready ? coarse_result.candidate_offset_ms : 0,
        false,
        cfg.max_shift_ms
    );
    var coarse_never_authorizes_persistence =
        !coarse_first_block.ready &&
        coarse_first_block.reliable &&
        coarse_result.ready &&
        coarse_result.candidate_offset_ms == -179 &&
        coarse_temporary.changed &&
        coarse_state.live_session_offset == -179 &&
        array_length(coarse_state.diff_buffer) == 0 &&
        !coarse_state.pending_offset_ready &&
        !coarse_state.complete;

    var inconsistent_coarse_state = calibration_create_state("matrix_debug_coarse_inconsistent", 0);
    for (var inconsistent_i = 0; inconsistent_i < 6; inconsistent_i++) {
        var inconsistent_diff = (inconsistent_i mod 2 == 0) ? -180 : 180;
        diff_buffer_push(
            inconsistent_diff,
            inconsistent_i * 260,
            "Observed",
            inconsistent_i mod 4,
            4,
            inconsistent_coarse_state.coarse_state,
            true
        );
    }
    var inconsistent_coarse_result = calibration_process_coarse_observations(inconsistent_coarse_state.coarse_state);
    var inconsistent_coarse_is_rejected =
        !inconsistent_coarse_result.ready &&
        !inconsistent_coarse_result.reliable &&
        inconsistent_coarse_state.live_session_offset == 0 &&
        !inconsistent_coarse_state.pending_offset_ready;

    // O contraexemplo antigo de cinco caudas em um sentido e uma no oposto
    // nao pode mais recentrar o alvo.
    var censored_tail_state = calibration_create_state(
        "matrix_debug_coarse_censored_tail",
        0
    );
    var censored_tail_samples = [-112, -109, -106, -103, -100, 110];
    for (
        var censored_i = 0;
        censored_i < array_length(censored_tail_samples);
        censored_i++
    ) {
        diff_buffer_push(
            censored_tail_samples[censored_i],
            censored_i * 260,
            "Observed",
            censored_i mod 4,
            4,
            censored_tail_state.coarse_state,
            true
        );
    }
    var censored_tail_result = calibration_process_coarse_observations(
        censored_tail_state.coarse_state
    );
    var censored_tail_cannot_recenter =
        !censored_tail_result.ready &&
        !censored_tail_result.reliable &&
        censored_tail_result.reason == "sinal_inconsistente";

    // Trinta e duas amostras nao bastam quando tres lanes aparecem apenas uma vez.
    var lane_dominated_state = calibration_create_state(
        "matrix_debug_lane_dominated",
        0
    );
    lane_dominated_state.stage =
        array_length(lane_dominated_state.milestones) - 1;
    for (var dominant_i = 0; dominant_i < 29; dominant_i++) {
        diff_buffer_push(
            0,
            dominant_i * 260,
            "Perfect",
            0,
            4,
            lane_dominated_state
        );
    }
    for (var sparse_lane = 1; sparse_lane < 4; sparse_lane++) {
        diff_buffer_push(
            -70,
            (29 + sparse_lane) * 260,
            "Great",
            sparse_lane,
            4,
            lane_dominated_state
        );
    }
    var lane_dominated_progress = calibration_process_milestones(
        lane_dominated_state,
        0,
        true
    );
    var lane_quota_rejects_dominant_lane =
        !lane_dominated_progress.completed &&
        lane_dominated_state.last_confidence.reason ==
            "quota_por_lane_insuficiente";

    // O candidato congelado para o holdout precisa ser exato mesmo quando a
    // diferenca restante e menor que o deadband gradual da sessao.
    var exact_holdout_state = calibration_create_state("matrix_debug_exact_holdout", 0);
    exact_holdout_state.live_session_offset = 100;
    var default_deadband_result = calibration_apply_temporary_session_offset(
        exact_holdout_state,
        100.75,
        false,
        cfg.max_shift_ms
    );
    var exact_holdout_result = calibration_apply_temporary_session_offset(
        exact_holdout_state,
        100.75,
        false,
        cfg.max_shift_ms,
        0
    );
    var exact_holdout_ignores_gradual_deadband =
        !default_deadband_result.changed &&
        exact_holdout_result.changed &&
        abs(exact_holdout_state.live_session_offset - 100.75) < 0.0001;

    // O chart de referencia tem folga sobre as 66 ancoras do pior caso.
    var synthetic_acquisition_map = [];
    for (var anchor_i = 0; anchor_i < 80; anchor_i++) {
        array_push(synthetic_acquisition_map, [3000 + (anchor_i * 500), anchor_i mod 4]);
    }
    var full_range_density = calibration_create_density_context(synthetic_acquisition_map, 910);
    var full_range_preflight_is_exact =
        full_range_density.eligible_anchor_count == 80 &&
        full_range_density.required_anchor_count == 32 &&
        full_range_density.full_range_required_anchor_count == 66 &&
        full_range_density.application_horizon_anchor_reserve == 16 &&
        full_range_density.eligible_lane_count == 4 &&
        full_range_density.auto_viable &&
        full_range_density.auto_viable_full_range;

    // O holdout tambem participa da prova de associacao: duas notas da mesma
    // lane separadas por 100 ms tornam a faixa declarada inequivocamente inviavel.
    var alias_full_map = [];
    for (var alias_copy_i = 0; alias_copy_i < array_length(synthetic_acquisition_map); alias_copy_i++) {
        array_push(alias_full_map, synthetic_acquisition_map[alias_copy_i]);
    }
    array_push(alias_full_map, [43100, 0]);
    array_push(alias_full_map, [43200, 0]);
    var alias_density = calibration_create_density_context(
        synthetic_acquisition_map,
        910,
        alias_full_map
    );
    var full_chart_association_blocks_phase_alias =
        full_range_density.auto_viable_full_range &&
        !alias_density.auto_viable_full_range &&
        alias_density.association_note_count == 82 &&
        alias_density.association_safe_offset_ms == 0;

    // As seis primeiras Fine simulam selecao truncada na borda. Depois do
    // recentramento, o reset obriga 32 evidencias novas e a mediana final nao
    // pode herdar nenhuma amostra do regime anterior.
    var epoch_state = calibration_create_state("matrix_debug_fine_epoch", 0);
    var boundary_samples = [-80, -79, -78, -77, -76, -75];
    for (var boundary_i = 0; boundary_i < array_length(boundary_samples); boundary_i++) {
        diff_buffer_push(
            boundary_samples[boundary_i],
            boundary_i * 260,
            "Great",
            boundary_i mod 4,
            4,
            epoch_state
        );
    }
    var boundary_progress = calibration_process_milestones(epoch_state, 0, true);
    var epoch_reset = calibration_reset_fine_evidence(
        epoch_state,
        array_length(epoch_state.milestones) - 1,
        1,
        "synthetic_recenter"
    );
    for (var confirmed_i = 0; confirmed_i < 32; confirmed_i++) {
        var confirmed_sample = -142 + (confirmed_i mod 4);
        diff_buffer_push(
            confirmed_sample,
            (confirmed_i + 10) * 260,
            "Perfect",
            confirmed_i mod 4,
            4,
            epoch_state
        );
    }
    var epoch_progress = calibration_process_milestones(epoch_state, 0, true);
    var fine_epochs_do_not_mix =
        boundary_progress.changed &&
        !boundary_progress.completed &&
        epoch_reset &&
        epoch_state.fine_evidence_reset_count == 1 &&
        epoch_state.fine_epoch_timeline_version == 1 &&
        epoch_progress.completed &&
        epoch_state.last_confidence.sample_count == 32 &&
        abs(epoch_state.last_confidence.signed_median_ms + 140.5) < 0.001;

    var short_map = [];
    for (var short_i = 0; short_i < 12; short_i++) {
        array_push(short_map, [3000 + (short_i * 500), short_i mod 4]);
    }
    var short_density = calibration_create_density_context(short_map);
    var short_chart_fails_preflight =
        short_density.eligible_anchor_count == 12 &&
        !short_density.auto_viable &&
        !short_density.auto_viable_full_range;

    var chord_map = [
        [3000, 0],
        [3000, 1],
        [3000, 2],
        [3000, 3],
        [3500, 0]
    ];
    var chord_density = calibration_create_density_context(chord_map);
    // Em um chart viavel composto por acordes, cada onset ainda fornece uma
    // unica evidencia. A lane representativa gira pela menos coberta, sem
    // permitir que as quatro notas simultaneas inflem o tamanho amostral.
    var chord_viable_map = [];
    for (var chord_onset_i = 0; chord_onset_i < 80; chord_onset_i++) {
        for (var chord_lane_i = 0; chord_lane_i < 4; chord_lane_i++) {
            array_push(
                chord_viable_map,
                [3000 + (chord_onset_i * 1000), chord_lane_i]
            );
        }
    }
    var chord_viable_density = calibration_create_density_context(
        chord_viable_map,
        910,
        chord_viable_map,
        4
    );
    var chord_representative_check = calibration_density_check_sample(
        chord_viable_density,
        3000,
        false,
        0
    );
    var chord_non_representative_check = calibration_density_check_sample(
        chord_viable_density,
        3000,
        false,
        1
    );
    var chord_second_representative_check =
        calibration_density_check_sample(
            chord_viable_density,
            4000,
            false,
            1
        );
    var chords_count_as_one_anchor =
        array_length(chord_density.note_times) == 2 &&
        chord_density.eligible_anchor_count <= 2 &&
        !chord_density.auto_viable &&
        array_length(chord_viable_density.note_times) == 80 &&
        chord_viable_density.eligible_anchor_count == 80 &&
        chord_viable_density.eligible_lane_count == 4 &&
        chord_viable_density.auto_viable &&
        chord_viable_density.auto_viable_full_range &&
        chord_representative_check.accepted &&
        chord_second_representative_check.accepted &&
        !chord_non_representative_check.accepted &&
        !chord_non_representative_check.lane_anchor_allowed;

    // Cobertura total no inicio nao basta: as 32 evidencias Fine precisam
    // continuar disponiveis por lane depois de Coarse, burn-in e horizontes.
    var fine_suffix_starved_map = [];
    for (var suffix_anchor_i = 0; suffix_anchor_i < 80; suffix_anchor_i++) {
        var suffix_lane = suffix_anchor_i < 34
            ? suffix_anchor_i mod 4
            : 0;
        array_push(
            fine_suffix_starved_map,
            [3000 + (suffix_anchor_i * 1000), suffix_lane]
        );
    }
    var fine_suffix_starved_density = calibration_create_density_context(
        fine_suffix_starved_map,
        910,
        fine_suffix_starved_map,
        4
    );
    var fine_suffix_lane_quota_is_required =
        fine_suffix_starved_density.eligible_anchor_count == 80 &&
        fine_suffix_starved_density.eligible_lane_quota_met &&
        !fine_suffix_starved_density.fine_suffix_lane_quota_met &&
        fine_suffix_starved_density.auto_viable &&
        !fine_suffix_starved_density.auto_viable_full_range;

    // Identidade que permite auditar o alvo adaptado sem reescrever o chart original.
    var simulated_chart_time = 1000;
    var simulated_input_time = 1040;
    var simulated_total_snapshot = 25;
    var simulated_active_diff = (simulated_chart_time + simulated_total_snapshot) - simulated_input_time;
    var simulated_fixed_diff = simulated_chart_time - simulated_input_time;
    var active_fixed_identity_holds =
        abs(simulated_fixed_diff - (simulated_active_diff - simulated_total_snapshot)) < 0.0001;

    var checkpoint_is_temporary =
        progress.changed &&
        !progress.completed &&
        temporary.changed &&
        state.live_session_offset < 0 &&
        abs(state.live_session_offset) <= cfg.step_ms &&
        array_length(global.offset_profiles) == 0 &&
        !state.pending_offset_ready &&
        !state.profile_resolved_this_session;
    var profile_sample_before_checkpoint = calibration_profile_context_from_diff(32, 0, 0);
    var profile_sample_after_checkpoint = calibration_profile_context_from_diff(32, 0, temporary.offset_ms);
    var profile_uses_hit_offsets_before_checkpoint_shift =
        profile_sample_before_checkpoint == -32 &&
        profile_sample_after_checkpoint != profile_sample_before_checkpoint;

    var learning_state = scr_profiles_create_learning_state({
        sample_target: 3,
        match_threshold_ms: 9,
        jitter_blend: 0.35
    });

    scr_profiles_record_sample(learning_state, -32, 0, "Perfect", 0, 4);
    scr_profiles_record_sample(learning_state, -31, 180, "Great", 1, 4);
    scr_profiles_record_sample(learning_state, -30, 700, "Perfect", 2, 4);
    var profile_result = scr_profiles_finalize_learning(learning_state);

    state.profile_resolved_this_session = profile_result.ready;
    if (profile_result.ready && profile_result.matched) {
        state.profile_resolution_source = "matched";
        state.profile_context_offset = profile_result.match.offset_ms;
    } else if (profile_result.ready && struct_exists(profile_result, "learned")) {
        state.profile_resolution_source = "learned";
        state.profile_context_offset = profile_result.learned.offset_ms;
    } else {
        state.profile_resolution_source = "unresolved";
        state.profile_context_offset = 0;
    }
    state.music_offset_deferred_by_profile = !state.started_with_profile && state.profile_resolved_this_session;

    var transfer = calibration_transfer_live_session_offset_to_profile(state, -5);
    var profile_owns_context =
        profile_result.ready &&
        !profile_result.matched &&
        struct_exists(profile_result, "learned") &&
        profile_result.learned.offset_ms < 0 &&
        state.music_offset_deferred_by_profile &&
        transfer.changed &&
        abs(state.live_session_offset) < abs(temporary.offset_ms);

    var existing_profile_monitor = calibration_profile_monitor_create(-30, -30, calibration_get_profile_monitor_config());
    var existing_profile_offset = -30;
    var existing_profile_adjusted = false;
    for (var monitor_i = 0; monitor_i < 6; monitor_i++) {
        var existing_monitor_result = calibration_profile_monitor_update(existing_profile_monitor, -70, existing_profile_offset);
        if (abs(existing_monitor_result.adjustment) > 0) {
            existing_profile_offset += existing_monitor_result.adjustment;
            existing_profile_adjusted = true;
        }
    }
    var existing_profile_state = calibration_create_state("matrix_debug_existing_profile", 0);
    existing_profile_state.started_with_profile = true;
    var existing_profile_defers_music_offset =
        existing_profile_adjusted &&
        calibration_should_defer_music_offset_for_profile(existing_profile_state, existing_profile_monitor);

    global.offset_profiles = [{ offset_ms: -30, jitter_ms: 2, uses: 1 }];
    var profile_update_text = calibration_update_profile_from_offset(-35, 2);
    var matched_profile_update_persists_offset =
        array_length(global.offset_profiles) == 1 &&
        global.offset_profiles[0].offset_ms == -35;

    global.offset_profiles = old_profiles;

    matrix_debug_tools_add_check(result, "live_checkpoint_uses_temporary_offset_until_profile_resolves",
        checkpoint_is_temporary && profile_owns_context && profile_does_not_pollute_music_offset && profile_uses_hit_offsets_before_checkpoint_shift && existing_profile_defers_music_offset && matched_profile_update_persists_offset,
        {
            checkpoint_is_temporary: checkpoint_is_temporary,
            profile_owns_context: profile_owns_context,
            profile_does_not_pollute_music_offset: profile_does_not_pollute_music_offset,
            profile_uses_hit_offsets_before_checkpoint_shift: profile_uses_hit_offsets_before_checkpoint_shift,
            existing_profile_defers_music_offset: existing_profile_defers_music_offset,
            existing_profile_adjusted: existing_profile_adjusted,
            existing_profile_target_offset_ms: existing_profile_monitor.target_offset,
            matched_profile_update_persists_offset: matched_profile_update_persists_offset,
            profile_update_text: profile_update_text,
            profile_sample_before_checkpoint_ms: profile_sample_before_checkpoint,
            profile_sample_after_checkpoint_ms: profile_sample_after_checkpoint,
            music_residual_with_active_profile_ms: music_residual,
            profile_context_with_active_profile_ms: profile_context,
            temporary_offset_ms: temporary.offset_ms,
            learned_profile_offset_ms: state.profile_context_offset,
            live_offset_after_transfer_ms: state.live_session_offset
        });

    matrix_debug_tools_add_check(result, "auto_saturated_estimate_is_inconclusive",
        saturated_result_is_inconclusive,
        {
            max_total_offset_ms: milestone_config.max_total_offset_ms,
            declared_max_offset_ms: milestone_config.declared_max_offset_ms,
            simulated_median_ms: -400,
            returned_offset_ms: saturated_progress.offset_auto,
            pending_offset_ready: saturated_state.pending_offset_ready,
            saturated: saturated_state.saturated,
            inconclusive: saturated_state.inconclusive,
            completed: saturated_progress.completed
        });

    matrix_debug_tools_add_check(result, "auto_persistence_requires_32_fine_samples",
        persistent_result_requires_fine_evidence && thirty_one_samples_do_not_persist,
        {
            sample_count_before_final: array_length(almost_persistent_state.diff_buffer),
            completed_before_final: almost_persistent_progress.completed,
            pending_before_final: almost_persistent_state.pending_offset_ready,
            sample_count: persistent_state.last_confidence.sample_count,
            lane_coverage: persistent_state.last_confidence.lane_coverage,
            final_offset_ms: persistent_progress.offset_auto,
            pending_offset_ms: persistent_state.pending_offset,
            completed: persistent_progress.completed
        });

    matrix_debug_tools_add_check(result, "auto_coarse_observations_are_temporary_only",
        coarse_never_authorizes_persistence,
        {
            coarse_ready: coarse_result.ready,
            candidate_offset_ms: coarse_result.ready ? coarse_result.candidate_offset_ms : undefined,
            temporary_offset_ms: coarse_state.live_session_offset,
            fine_sample_count: array_length(coarse_state.diff_buffer),
            pending_offset_ready: coarse_state.pending_offset_ready,
            completed: coarse_state.complete
        });

    matrix_debug_tools_add_check(result, "auto_coarse_inconsistent_signal_is_rejected",
        inconsistent_coarse_is_rejected,
        {
            coarse_ready: inconsistent_coarse_result.ready,
            coarse_reliable: inconsistent_coarse_result.reliable,
            reason: inconsistent_coarse_result.reason,
            temporary_offset_ms: inconsistent_coarse_state.live_session_offset,
            pending_offset_ready: inconsistent_coarse_state.pending_offset_ready
        });

    matrix_debug_tools_add_check(result, "auto_coarse_censored_tail_cannot_recenter",
        censored_tail_cannot_recenter,
        {
            samples_ms: censored_tail_samples,
            coarse_ready: censored_tail_result.ready,
            coarse_reliable: censored_tail_result.reliable,
            reason: censored_tail_result.reason
        });

    matrix_debug_tools_add_check(result, "auto_fine_requires_repeated_evidence_per_lane",
        lane_quota_rejects_dominant_lane,
        {
            completed: lane_dominated_progress.completed,
            reason: lane_dominated_state.last_confidence.reason,
            lane_sample_counts:
                lane_dominated_state.last_confidence.lane_sample_counts,
            required_samples_per_lane:
                lane_dominated_state.last_confidence.required_samples_per_lane
        });

    matrix_debug_tools_add_check(result, "holdout_candidate_bypasses_only_the_gradual_deadband",
        exact_holdout_ignores_gradual_deadband,
        {
            default_changed: default_deadband_result.changed,
            exact_changed: exact_holdout_result.changed,
            exact_offset_ms: exact_holdout_state.live_session_offset,
            gradual_deadband_ms: cfg.deadband_ms
        });

    matrix_debug_tools_add_check(result, "auto_full_range_preflight_reserves_future_only_horizon",
        full_range_preflight_is_exact,
        {
            eligible_anchor_count: full_range_density.eligible_anchor_count,
            required_anchor_count: full_range_density.required_anchor_count,
            full_range_required_anchor_count: full_range_density.full_range_required_anchor_count,
            application_horizon_anchor_reserve: full_range_density.application_horizon_anchor_reserve,
            eligible_lane_count: full_range_density.eligible_lane_count,
            auto_viable: full_range_density.auto_viable,
            auto_viable_full_range: full_range_density.auto_viable_full_range
        });

    matrix_debug_tools_add_check(result, "holdout_association_is_included_in_full_range_preflight",
        full_chart_association_blocks_phase_alias,
        {
            acquisition_only_full_range: full_range_density.auto_viable_full_range,
            full_chart_full_range: alias_density.auto_viable_full_range,
            association_note_count: alias_density.association_note_count,
            minimum_same_lane_gap_ms: alias_density.minimum_same_lane_gap_ms,
            association_safe_offset_ms: alias_density.association_safe_offset_ms
        });

    matrix_debug_tools_add_check(result, "fine_evidence_is_restarted_after_target_recenter",
        fine_epochs_do_not_mix,
        {
            boundary_sample_count: array_length(boundary_samples),
            reset_count: epoch_state.fine_evidence_reset_count,
            required_timeline_version: epoch_state.fine_epoch_timeline_version,
            confirmed_sample_count: epoch_state.last_confidence.sample_count,
            confirmed_median_ms: epoch_state.last_confidence.signed_median_ms,
            completed: epoch_progress.completed
        });

    matrix_debug_tools_add_check(result, "short_chart_fails_preflight_without_persistence",
        short_chart_fails_preflight,
        {
            eligible_anchor_count: short_density.eligible_anchor_count,
            required_anchor_count: short_density.required_anchor_count,
            auto_viable: short_density.auto_viable,
            auto_viable_full_range: short_density.auto_viable_full_range
        });

    matrix_debug_tools_add_check(result, "chords_count_as_one_temporal_anchor",
        chords_count_as_one_anchor,
        {
            source_note_count: array_length(chord_map),
            unique_onset_count: array_length(chord_density.note_times),
            eligible_anchor_count: chord_density.eligible_anchor_count,
            eligible_lane_count: chord_density.eligible_lane_count,
            auto_viable: chord_density.auto_viable,
            viable_chord_source_note_count: array_length(chord_viable_map),
            viable_chord_unique_onset_count:
                array_length(chord_viable_density.note_times),
            viable_chord_eligible_anchor_count:
                chord_viable_density.eligible_anchor_count,
            viable_chord_eligible_lane_count:
                chord_viable_density.eligible_lane_count,
            representative_lane_accepted:
                chord_representative_check.accepted,
            non_representative_lane_accepted:
                chord_non_representative_check.accepted
        });

    matrix_debug_tools_add_check(
        result,
        "auto_full_range_preflight_requires_fine_suffix_lane_quotas",
        fine_suffix_lane_quota_is_required,
        {
            eligible_anchor_count:
                fine_suffix_starved_density.eligible_anchor_count,
            eligible_anchor_counts_by_lane:
                fine_suffix_starved_density.eligible_anchor_counts_by_lane,
            fine_suffix_anchor_counts_by_lane:
                fine_suffix_starved_density.fine_suffix_anchor_counts_by_lane,
            eligible_lane_quota_met:
                fine_suffix_starved_density.eligible_lane_quota_met,
            fine_suffix_lane_quota_met:
                fine_suffix_starved_density.fine_suffix_lane_quota_met,
            auto_viable: fine_suffix_starved_density.auto_viable,
            auto_viable_full_range:
                fine_suffix_starved_density.auto_viable_full_range
        }
    );

    matrix_debug_tools_add_check(result, "active_and_fixed_diff_identity",
        active_fixed_identity_holds,
        {
            chart_time_ms: simulated_chart_time,
            input_time_ms: simulated_input_time,
            total_snapshot_ms: simulated_total_snapshot,
            active_target_diff_ms: simulated_active_diff,
            fixed_chart_diff_ms: simulated_fixed_diff
        });
}

/// @function matrix_debug_tools_run_chart_integrity_checks(result)
/// @description Valida identidade por conteudo, jogador/contexto e falha segura de JSON invalido.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_chart_integrity_checks(result) {
    var chart_path = "debug_logs/chart_integrity_test.json";
    var invalid_path = "debug_logs/chart_invalid_test.json";
    var old_device_context = variable_global_exists("experiment_device_context_id")
        ? global.experiment_device_context_id
        : "";
    var old_presentation_context = variable_global_exists(
        "experiment_presentation_context_id"
    )
        ? global.experiment_presentation_context_id
        : "";
    var old_calibration_device_context = variable_global_exists("calibration_device_context_id")
        ? global.calibration_device_context_id
        : "";
    var old_calibration_presentation_context = variable_global_exists(
        "calibration_presentation_context_id"
    )
        ? global.calibration_presentation_context_id
        : "";
    var old_experiment_enabled = variable_global_exists("experiment_enabled")
        ? global.experiment_enabled
        : false;
    var old_participant_id = variable_global_exists("experiment_participant_id")
        ? global.experiment_participant_id
        : "sem_participante";
    var old_input_context = variable_global_exists(
        "calibration_input_context_id"
    )
        ? global.calibration_input_context_id
        : "";
    var old_timing_context = variable_global_exists(
        "calibration_timing_context_id"
    )
        ? global.calibration_timing_context_id
        : "";
    var old_session_offset_cache =
        variable_global_exists("calibration_session_offsets") &&
        is_struct(global.calibration_session_offsets)
        ? global.calibration_session_offsets
        : {};

    matrix_debug_tools_write_text(chart_path, "{\"lane_count\":4,\"notes\":[{\"time\":1000,\"lane\":0}]}");
    var first_id = calibration_get_chart_id(chart_path);
    var first_chart = load_chart_from_json(chart_path);

    matrix_debug_tools_write_text(chart_path, "{\"lane_count\":4,\"notes\":[{\"time\":1200,\"lane\":0}]}");
    var second_id = calibration_get_chart_id(chart_path);
    var second_chart = load_chart_from_json(chart_path);

    matrix_debug_tools_write_text(invalid_path, "{\"notes\":[");
    var invalid_chart = load_chart_from_json(invalid_path);
    global.experiment_enabled = false;
    global.experiment_device_context_id = "";
    global.experiment_presentation_context_id = "";
    global.calibration_device_context_id = "";
    global.calibration_presentation_context_id = "";
    var incomplete_context_is_session_only =
        !calibration_context_is_fingerprinted() &&
        string_pos("model_v8", calibration_get_context_contract_id()) == 1 &&
        string_pos(
            "|output:0:|presentation:0:",
            calibration_get_context_contract_id()
        ) > 0;
    global.experiment_device_context_id = "stale_disabled_device";
    global.experiment_presentation_context_id =
        "stale_disabled_presentation";
    var disabled_experiment_context_is_ignored =
        !calibration_context_is_fingerprinted();
    global.experiment_enabled = true;
    global.calibration_device_context_id = "runtime_device_must_not_leak";
    global.calibration_presentation_context_id =
        "runtime_presentation_must_not_leak";
    global.experiment_device_context_id = "   ";
    global.experiment_presentation_context_id = "   ";
    var blank_experiment_context_does_not_fallback =
        !calibration_context_is_fingerprinted() &&
        calibration_get_declared_device_context_id() == "" &&
        calibration_get_declared_presentation_context_id() == "";
    global.experiment_device_context_id = "debug_device_a";
    global.experiment_presentation_context_id =
        "debug_presentation_identity";
    var device_a_id = calibration_get_chart_id(chart_path);
    global.experiment_device_context_id = "debug_device_b";
    var device_b_id = calibration_get_chart_id(chart_path);
    global.experiment_device_context_id = "debug_device_identity";
    global.experiment_presentation_context_id = "debug_presentation_a";
    var presentation_a_id = calibration_get_chart_id(chart_path);
    global.experiment_presentation_context_id = "debug_presentation_b";
    var presentation_b_id = calibration_get_chart_id(chart_path);
    global.experiment_device_context_id = "debug_device_player_test";
    global.experiment_presentation_context_id =
        "debug_presentation_player_test";
    global.experiment_enabled = true;
    global.experiment_participant_id = "P_PLAYER_A";
    var player_a_id = calibration_get_chart_id(chart_path);
    global.experiment_participant_id = "P_PLAYER_B";
    var player_b_id = calibration_get_chart_id(chart_path);
    global.experiment_device_context_id = "debug_device_identity";
    global.experiment_presentation_context_id =
        "debug_presentation_identity";
    global.experiment_participant_id = "P_IDENTITY";
    global.calibration_input_context_id = "keyboard_step_polling_a";
    global.calibration_timing_context_id = "fixed_60_fps";
    var input_a_id = calibration_get_chart_id(chart_path);
    global.calibration_input_context_id = "keyboard_step_polling_b";
    var input_b_id = calibration_get_chart_id(chart_path);
    global.calibration_input_context_id = "keyboard_step_polling_a";
    global.calibration_timing_context_id = "fixed_30_fps";
    var timing_30_id = calibration_get_chart_id(chart_path);
    global.calibration_timing_context_id = "fixed_120_fps";
    var timing_120_id = calibration_get_chart_id(chart_path);
    // Estes pares colidiriam em uma concatenacao delimitada sem comprimentos.
    global.experiment_device_context_id = "a|presentation:b";
    global.experiment_presentation_context_id = "c";
    var length_prefixed_a_id = calibration_get_chart_id(chart_path);
    global.experiment_device_context_id = "a";
    global.experiment_presentation_context_id = "b|presentation:c";
    var length_prefixed_b_id = calibration_get_chart_id(chart_path);
    global.experiment_device_context_id = "output_only";
    global.experiment_presentation_context_id = "";
    var missing_presentation_is_session_only =
        !calibration_context_can_persist();
    global.experiment_device_context_id = "";
    global.experiment_presentation_context_id = "presentation_only";
    var missing_output_is_session_only =
        !calibration_context_can_persist();
    global.calibration_session_offsets = {};
    var session_before =
        calibration_load_session_offset("debug_session_chart");
    calibration_register_session_offset("debug_session_chart", 42.5);
    var session_after =
        calibration_load_session_offset("debug_session_chart");
    var session_other_chart =
        calibration_load_session_offset("debug_other_chart");
    var session_cache_reuses_only_same_chart =
        !session_before.found &&
        session_after.found &&
        abs(session_after.offset_auto_musica - 42.5) < 0.001 &&
        !session_other_chart.found;
    global.experiment_device_context_id = old_device_context;
    global.experiment_presentation_context_id = old_presentation_context;
    global.calibration_device_context_id = old_calibration_device_context;
    global.calibration_presentation_context_id =
        old_calibration_presentation_context;
    global.experiment_enabled = old_experiment_enabled;
    global.experiment_participant_id = old_participant_id;
    global.calibration_input_context_id = old_input_context;
    global.calibration_timing_context_id = old_timing_context;
    global.calibration_session_offsets = old_session_offset_cache;

    var content_change_invalidates_identity =
        first_id != second_id &&
        is_struct(first_chart) &&
        is_struct(second_chart) &&
        first_chart.notes[0][0] == 1000 &&
        second_chart.notes[0][0] == 1200;
    var invalid_json_fails_safely = is_undefined(invalid_chart);

    if (file_exists(chart_path)) {
        file_delete(chart_path);
    }
    if (file_exists(invalid_path)) {
        file_delete(invalid_path);
    }

    matrix_debug_tools_add_check(result, "chart_content_change_invalidates_calibration_identity",
        content_change_invalidates_identity,
        {
            first_chart_id: first_id,
            second_chart_id: second_id
        });
    matrix_debug_tools_add_check(result, "invalid_chart_json_fails_safely",
        invalid_json_fails_safely,
        {
            returned_undefined: is_undefined(invalid_chart)
        });
    matrix_debug_tools_add_check(result, "device_context_change_invalidates_calibration_identity",
        device_a_id != device_b_id,
        {
            device_a_chart_id: device_a_id,
            device_b_chart_id: device_b_id
        });
    matrix_debug_tools_add_check(
        result,
        "presentation_context_change_invalidates_calibration_identity",
        presentation_a_id != presentation_b_id,
        {
            presentation_a_chart_id: presentation_a_id,
            presentation_b_chart_id: presentation_b_id
        }
    );
    matrix_debug_tools_add_check(result, "player_context_change_invalidates_calibration_identity",
        player_a_id != player_b_id,
        {
            player_a_chart_id: player_a_id,
            player_b_chart_id: player_b_id
        });
    matrix_debug_tools_add_check(result, "input_context_change_invalidates_calibration_identity",
        input_a_id != input_b_id,
        {
            input_a_chart_id: input_a_id,
            input_b_chart_id: input_b_id
        });
    matrix_debug_tools_add_check(result, "timing_context_change_invalidates_calibration_identity",
        timing_30_id != timing_120_id,
        {
            timing_30_chart_id: timing_30_id,
            timing_120_chart_id: timing_120_id
        });
    matrix_debug_tools_add_check(result, "session_only_cache_reuses_only_the_same_chart",
        session_cache_reuses_only_same_chart,
        {
            first_load_found: session_before.found,
            second_load_found: session_after.found,
            reused_offset_ms: session_after.offset_auto_musica,
            other_chart_found: session_other_chart.found
        });
    matrix_debug_tools_add_check(result, "incomplete_declared_context_is_session_only",
        incomplete_context_is_session_only &&
            missing_presentation_is_session_only &&
            missing_output_is_session_only,
        {
            context_fingerprinted: false,
            persistence_policy: "session_only",
            missing_presentation_is_session_only:
                missing_presentation_is_session_only,
            missing_output_is_session_only: missing_output_is_session_only
        });
    matrix_debug_tools_add_check(
        result,
        "context_contract_components_are_length_prefixed",
        length_prefixed_a_id != length_prefixed_b_id,
        {
            first_chart_id: length_prefixed_a_id,
            second_chart_id: length_prefixed_b_id
        }
    );
    matrix_debug_tools_add_check(
        result,
        "disabled_or_blank_experiment_context_is_ignored",
        disabled_experiment_context_is_ignored &&
            blank_experiment_context_does_not_fallback,
        {
            disabled_experiment_ids_ignored:
                disabled_experiment_context_is_ignored,
            blank_experiment_ids_do_not_fallback:
                blank_experiment_context_does_not_fallback
        }
    );
}

/// @function matrix_debug_tools_create_report_context()
/// @description Cria um contexto artificial para validar o texto e a escrita de relatorios.
/// @return {Struct} Contexto de relatorio.
function matrix_debug_tools_create_report_context() {
    var debug_context_contract_id =
        "model_v8|audio:" +
        calibration_context_encode_component("snd_song_asset_2026_07_30") +
        "|player:" +
        calibration_context_encode_component("participant:P01") +
        "|output:" +
        calibration_context_encode_component("debug_device_context") +
        "|presentation:" +
        calibration_context_encode_component("debug_presentation_context") +
        "|input:" +
        calibration_context_encode_component("keyboard_step_polling") +
        "|timing:" +
        calibration_context_encode_component("target_fps:60");
    return {
        generated_at: "debug",
        match_runtime_id: "debug_match",
        experiment: {
            enabled: true,
            participant_id: "P01",
            session_id: "S01",
            condition_id: "AUTO_150",
            condition_label: "Auto 150 ms",
            condition_order: 3,
            run_index: 2,
            protocol: "comparacao_controlada",
            latency_condition: "150ms",
            chart_condition: "tutorial",
            operator_id: "pesquisador",
            notes: "debug",
            reset_state_before_condition: true,
            reset_applied: true,
            expected_calibration_method: "auto",
            expected_chart_id: "debug_chart",
            expected_debug_audio_late_ms: 100,
            expected_hit_sound_enabled: false,
            expected_music_volume_percent: 80,
            expected_effects_volume_percent: 70,
            consent_confirmed: true,
            adult_confirmed: true,
            player_context_id: "participant:P01",
            device_context_id: "debug_device_context",
            presentation_context_id: "debug_presentation_context",
            input_context_id: "keyboard_step_polling",
            timing_context_id: "target_fps:60",
            context_has_declared_device_id: true,
            context_has_declared_presentation_id: true,
            context_persistence_eligible: true,
            context_identity_source: "declared",
            context_hardware_verified: false,
            calibration_context_contract_id: debug_context_contract_id,
            state_policy: "reset_total_por_condicao",
            config_path: "save/experiment_config.json",
            config_found: true,
            config_loaded: true,
            config_error: "",
            log_enabled: true
        },
        experiment_preflight: {
            applicable: true,
            passed: true,
            errors: [],
            warnings: [],
            actual_calibration_method: "auto",
            actual_chart_id: "debug_chart",
            actual_chart_file: "charts/debug_chart.json",
            actual_debug_audio_late_ms: 100,
            actual_hit_sound_enabled: false,
            actual_music_volume_percent: 80,
            actual_effects_volume_percent: 70,
            reset_state_verified: true
        },
        chart_contract: {
            valid: true,
            errors: [],
            invalid_note_shape_count: 0,
            invalid_lane_count: 0,
            invalid_time_count: 0,
            note_past_audio_count: 0,
            duplicate_lane_onset_count: 0,
            audio_length_ms: 70000,
            latest_safe_note_time_ms: 69330
        },
        initial_state: {
            calibration_method: "auto",
            calibration_method_label: "Auto",
            player_offset_ms: 0,
            offset_user_active_ms: 0,
            offset_global_jogador_ms: 0,
            offset_global_jogador_active_ms: 0,
            offset_auto_musica_ms: 0,
            offset_auto_musica_active_ms: 0,
            offset_perfil_ms: 0,
            offset_perfil_active_ms: 0,
            offset_live_session_ms: 0,
            profile_match_applied: false,
            auto_calibration_enabled: true,
            fix_offset_enabled: false
        },
        final_state: {
            calibration_method: "auto",
            calibration_method_label: "Auto",
            player_offset_ms: 1,
            offset_user_active_ms: 0,
            offset_global_jogador_ms: 2,
            offset_global_jogador_active_ms: 0,
            offset_auto_musica_ms: 3,
            offset_auto_musica_active_ms: 3,
            offset_perfil_ms: 4,
            offset_perfil_active_ms: 4,
            offset_live_session_ms: -6,
            profile_match_applied: true,
            auto_calibration_enabled: true,
            fix_offset_enabled: false
        },
        chart_file: "charts/debug_chart.json",
        chart_id: "debug_chart",
        chart_bpm: 120,
        lane_count: 4,
        total_notes: 3,
        song_time_ms: 12345,
        result: {
            failed: false,
            rank: "S",
            accuracy_percent: 98.5,
            score: 985000,
            life_percent: 100
        },
        judgement: {
            Perfect: 2,
            Great: 1,
            Bad: 0,
            Miss: 0
        },
        manual_judgement: {
            Perfect: 2,
            Great: 1,
            Bad: 0,
            Miss_by_input: 0,
            Miss_automatic: 0,
            outcome_count: 3,
            pg_rate_percent: 100,
            miss_rate_percent: 0
        },
        timing_stats: match_report_calculate_timing_stats([-10, 0, 10]),
        fixed_reference_timing_stats: match_report_calculate_timing_stats([-20, -10, 0]),
        holdout_timing_stats: match_report_calculate_timing_stats([-4, 0, 4]),
        holdout_fixed_reference_timing_stats: match_report_calculate_timing_stats([-14, -10, -6]),
        primary_evaluation: {
            evaluable: true,
            reason: "ok",
            holdout_note_count: 3,
            holdout_start_note_index: 0,
            holdout_outcome_count: 3,
            minimum_numeric_samples: 3,
            numeric_sample_count: 3,
            active_target_absolute_median_ms: 0,
            fixed_chart_absolute_median_ms: 10,
            pg_rate_percent: 100,
            miss_rate_percent: 0,
            input_miss_count: 0,
            automatic_miss_count: 0
        },
        settings: {
            calibration_method: "auto",
            calibration_method_label: "Auto",
            match_report_enabled: true,
            auto_calibration_enabled: true,
            fix_offset_mode_enabled: false,
            debug_info_enabled: true,
            hit_sound_enabled: false,
            human_bot_enabled: true,
            music_volume_percent: 80,
            effects_volume_percent: 70,
            player_offset_ms: 1,
            offset_global_jogador_ms: 2,
            offset_auto_musica_ms: 3,
            offset_perfil_ms: 4,
            offset_perfil_active_ms: 4,
            offset_live_session_ms: -6,
            debug_audio_late_ms: 100,
            auto_calibration_apply_live: false,
            profile_monitor_enabled: true,
            perfect_window_ms: 30,
            great_window_ms: 80,
            bad_window_ms: 140,
            miss_window_ms: 200
        },
        auto_calibration: {
            enabled: true,
            apply_live: false,
            adaptive_target_applied: true,
            adaptive_target_mode: "future_only_versioned_snapshots",
            stage: 1,
            complete: true,
            result_saved: true,
            preflight_passed: true,
            preflight_reason: "",
            saturated: false,
            inconclusive: false,
            pending_offset_ready: false,
            pending_offset_ms: -12,
            holdout_validation: {
                evaluated: true,
                passed: true,
                reason: "ok",
                errors: [],
                rule_kind: "engineering_provisional",
                source: "human_manual_input",
                context_fingerprinted: true,
                context_has_declared_device_id: true,
                context_has_declared_presentation_id: true,
                context_persistence_eligible: true,
                context_identity_source: "declared",
                context_hardware_verified: false,
                calibration_context_contract_id: debug_context_contract_id,
                device_context_id: "debug_device_context",
                presentation_context_id: "debug_presentation_context",
                player_context_id: "participant:P01",
                input_context_id: "keyboard_step_polling",
                timing_context_id: "target_fps:60",
                candidate_snapshot_matches_pending: true,
                holdout_tested_music_component_ms: -12,
                candidate_offset_ms: -12,
                candidate_snapshot_error_ms: 0,
                candidate_snapshot_tolerance_ms: 0.5,
                absolute_median_ms: 0,
                maximum_absolute_median_ms: 25,
                pg_rate_percent: 100,
                minimum_pg_rate_percent: 75,
                miss_rate_percent: 0,
                maximum_miss_rate_percent: 25
            },
            last_applied_offset_ms: -12,
            live_session_offset_ms: -6,
            live_session_target_offset_ms: -12,
            live_session_adjustment_count: 2,
            started_with_profile: false,
            profile_resolved_this_session: true,
            profile_resolution_source: "learned",
            profile_context_offset_ms: -12,
            music_offset_deferred_by_profile: true,
            last_update_text: "debug auto",
            sample_count: 3,
            samples_ms: [10, 12, 14],
            sample_times_ms: [1000, 2000, 3000],
            sample_lanes: [0, 1, 2],
            coarse_sample_count: 0,
            coarse_adjustment_count: 1,
            last_coarse_result: {
                reason: "coarse_temporary_only",
                candidate_offset_ms: -40
            },
            last_confidence: {
                reason: "ok",
                signed_median_ms: 12,
                signed_mad_ms: 2,
                robust_sigma_ms: 2.9652,
                sign_agreement: 1,
                lane_coverage: 4
            },
            milestones: [6, 32],
            density: {
                enabled: true,
                window_ms: 2000,
                active_max_density: 3.5,
                minimum_density: 1,
                maximum_density: 4,
                using_fallback: false,
                rejected_samples: 1,
                eligible_anchor_count: 80,
                required_anchor_count: 32,
                full_range_required_anchor_count: 66,
                application_horizon_ms: 910,
                application_horizon_anchor_reserve: 16,
                sample_window_ms: 500,
                sample_max_density: 4,
                eligible_lane_count: 4,
                required_lane_count: 4,
                association_requirement_met: true,
                auto_viable: true,
                auto_viable_full_range: true
            }
        },
        profile_monitor: {
            enabled: true,
            has_profile: true,
            auto_calibration_enabled: true,
            profile_applied_by_auto: true,
            passive_observation: false,
            state_name: "observando",
            start_offset_ms: 4,
            current_offset_ms: 5,
            target_offset_ms: 5,
            observed_offset_ms: 6,
            jitter_ms: 1.5,
            applied_shift_ms: 1,
            persist_pending: false,
            observation_sample_count: 3,
            observation_offset_ms: 6,
            observation_jitter_ms: 1.5,
            observation_has_samples: true
        },
        fix_offset: {
            enabled: false,
            sample_count: 0,
            min_hits: 8,
            samples_ms: [],
            average_diff_ms: undefined,
            result_available: false,
            applied_this_match: true,
            preview_offset_ms: 2,
            status_text: "debug fix"
        },
        human_bot: {
            enabled: true,
            summary: "debug bot",
            planned_count: 12,
            attempted_count: 11,
            hit_count: 10,
            planned_miss_count: 1,
            mistake_count: 1,
            skipped_late_count: 0,
            fatigue_ms: 2.5,
            correction_ms: -1.25
        },
        interventions: {
            attempt_index: 2,
            manual_adjustments_since_report: 3,
            tap_tests_since_report: 1,
            fix_offsets_since_report: 1,
            total_manual_adjustments: 8,
            total_tap_tests: 4,
            total_fix_offsets: 2,
            last_fix_offset_attempt_index: 2
        },
        previous_fix_offset: {
            used: true,
            report_id: "partida_77",
            before_ms: 10,
            after_ms: 6,
            delta_ms: -4,
            average_diff_ms: 4,
            sample_count: 8
        }
    };
}

/// @function matrix_debug_tools_run_report_checks(result)
/// @description Valida que o relatorio contem os blocos obrigatorios e nao sobrescreve arquivos.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_report_checks(result) {
    var settings_path = options_get_save_path();
    var experiment_config_path = calibration_experiment_config_path();
    var settings_snapshot = matrix_debug_tools_backup_file_bytes(settings_path);
    var experiment_config_snapshot = matrix_debug_tools_backup_file_bytes(experiment_config_path);
    var old_next_id = variable_global_exists("match_report_next_id") ? global.match_report_next_id : 1;

    global.match_report_next_id = 910000;
    options_save_settings();

    matrix_debug_tools_write_text(experiment_config_path, "{\"enabled\":");
    var invalid_experiment = calibration_experiment_load_config();
    var invalid_experiment_json_fails_safely =
        !invalid_experiment.config_loaded &&
        string_pos("json_invalido", invalid_experiment.config_error) > 0;

    // O preflight deriva o reset do estado real, nao confia apenas no rótulo do JSON.
    global.player_offset = 0;
    global.offset_global_jogador = 0;
    global.offset_auto_musica = 0;
    global.offset_perfil = 0;
    global.offset_profiles = [];
    global.hit_sound_enabled = false;
    global.music_volume = 1;
    global.effects_volume = 1;

    matrix_debug_tools_write_text(experiment_config_path, json_stringify({
        enabled: true,
        participant_id: "P99",
        session_id: "S99",
        condition_id: "FIX_150",
        condition_order: 4,
        run_index: 1,
        protocol: "debug_config_load",
        reset_state_before_condition: true,
        reset_applied: true,
        expected_calibration_method: "auto",
        expected_chart_id: "debug_chart",
        expected_debug_audio_late_ms: 0,
        expected_hit_sound_enabled: false,
        expected_music_volume_percent: 100,
        expected_effects_volume_percent: 100,
        consent_confirmed: true,
        adult_confirmed: true,
        device_context_id: "debug_device_context",
        presentation_context_id: "debug_presentation_context",
        state_policy: "reset_total_por_condicao",
        log_enabled: true
    }, false));
    var loaded_experiment = calibration_experiment_load_config();
    var experiment_preflight = calibration_experiment_validate_preflight("auto", "debug_chart", "charts/debug_chart.json", false, false);
    var experiment_config_load_ok =
        loaded_experiment.config_loaded &&
        loaded_experiment.participant_id == "P99" &&
        loaded_experiment.condition_id == "FIX_150" &&
        loaded_experiment.protocol == "debug_config_load" &&
        loaded_experiment.reset_state_before_condition &&
        loaded_experiment.reset_applied &&
        loaded_experiment.consent_confirmed &&
        loaded_experiment.adult_confirmed &&
        loaded_experiment.device_context_id == "debug_device_context" &&
        loaded_experiment.presentation_context_id ==
            "debug_presentation_context" &&
        loaded_experiment.context_persistence_eligible &&
        experiment_preflight.passed &&
        invalid_experiment_json_fails_safely;

    var context = matrix_debug_tools_create_report_context();
    var report_text = match_report_build_text(context);
    var timing_stats = match_report_calculate_timing_stats([-10, 0, 10]);
    var timing_math_ok =
        timing_stats.sample_count == 3 &&
        abs(timing_stats.signed_mean_ms - 0) < 0.01 &&
        abs(timing_stats.absolute_mean_ms - 6.6667) < 0.01 &&
        abs(timing_stats.absolute_median_ms - 10) < 0.01 &&
        abs(timing_stats.standard_deviation_ms - 8.165) < 0.01 &&
        abs(timing_stats.signed_mad_ms - 10) < 0.01 &&
        abs(timing_stats.robust_sigma_ms - 14.826) < 0.01 &&
        abs(timing_stats.j_general_ms - 3.3333) < 0.01 &&
        abs(timing_stats.jitter_ms - 10) < 0.01;
    var passive_context = matrix_debug_tools_create_report_context();
    passive_context.settings.auto_calibration_enabled = false;
    passive_context.auto_calibration.enabled = false;
    passive_context.profile_monitor.enabled = false;
    passive_context.profile_monitor.has_profile = false;
    passive_context.profile_monitor.auto_calibration_enabled = false;
    passive_context.profile_monitor.profile_applied_by_auto = false;
    passive_context.profile_monitor.passive_observation = true;
    passive_context.profile_monitor.observation_sample_count = 4;
    passive_context.profile_monitor.observation_offset_ms = 7;
    passive_context.profile_monitor.observation_jitter_ms = 2.25;
    passive_context.profile_monitor.observation_has_samples = true;
    var passive_report_text = match_report_build_text(passive_context);
    var text_has_required_sections =
        string_pos("Configuracoes usadas", report_text) > 0 &&
        string_pos("Experimento", report_text) > 0 &&
        string_pos("Participante: P01", report_text) > 0 &&
        string_pos("Condicao: AUTO_150", report_text) > 0 &&
        string_pos("Reset solicitado antes da condicao: Sim", report_text) > 0 &&
        string_pos("Reset atestado no manifesto: Sim", report_text) > 0 &&
        string_pos("Consentimento confirmado: Sim", report_text) > 0 &&
        string_pos("Preflight aprovado: Sim", report_text) > 0 &&
        string_pos("Estado inicial da partida", report_text) > 0 &&
        string_pos("Offset auto da musica inicial: 0.00 ms", report_text) > 0 &&
        string_pos("Estado final apos a partida", report_text) > 0 &&
        string_pos("Offset auto da musica final: 3.00 ms", report_text) > 0 &&
        string_pos("Metricas de timing", report_text) > 0 &&
        string_pos("Metodo de calibracao: Auto", report_text) > 0 &&
        string_pos("Latencia artificial: 100 ms", report_text) > 0 &&
        string_pos("Erro medio assinado: 0.00 ms", report_text) > 0 &&
        string_pos("Erro absoluto medio: 6.67 ms", report_text) > 0 &&
        string_pos("Mediana do erro absoluto: 10.00 ms", report_text) > 0 &&
        string_pos("Desvio padrao assinado: 8.16 ms", report_text) > 0 &&
        string_pos("MAD assinado: 10.00 ms", report_text) > 0 &&
        string_pos("Dispersao do modulo J_geral: 3.33 ms", report_text) > 0 &&
        string_pos("Avaliacao primaria em holdout congelado", report_text) > 0 &&
        string_pos("B primario no alvo ativo: 0.00 ms", report_text) > 0 &&
        string_pos("B descritivo na referencia fixa: 10.00 ms", report_text) > 0 &&
        string_pos("Ancoras exigidas para pior caso da faixa: 66", report_text) > 0 &&
        string_pos("Holdout autorizou persistencia: Sim", report_text) > 0 &&
        string_pos("Holdout testou exatamente o candidato: Sim", report_text) > 0 &&
        string_pos("Identificador de saida declarado presente: Sim", report_text) > 0 &&
        string_pos("Identificador de apresentacao declarado presente: Sim", report_text) > 0 &&
        string_pos("Contexto elegivel para persistencia Auto: Sim", report_text) > 0 &&
        string_pos("Identificador verificado no hardware: Nao", report_text) > 0 &&
        string_pos("Contexto do jogador: participant:P01", report_text) > 0 &&
        string_pos("Alvo adaptativo future-only aplicado: Sim", report_text) > 0 &&
        string_pos("Contrato do chart", report_text) > 0 &&
        string_pos("Intervencoes", report_text) > 0 &&
        string_pos("Tentativa reportada: 2", report_text) > 0 &&
        string_pos("Ajustes manuais desde ultimo relatorio: 3", report_text) > 0 &&
        string_pos("Tap tests desde ultimo relatorio: 1", report_text) > 0 &&
        string_pos("Fix offsets aplicados desde ultimo relatorio: 1", report_text) > 0 &&
        string_pos("Ultima tentativa com fix offset: 2", report_text) > 0 &&
        string_pos("Auto calibracao", report_text) > 0 &&
        string_pos("Fix offset utilizado na partida anterior", report_text) > 0 &&
        string_pos("Gerar relatorio: Sim", report_text) > 0 &&
        string_pos("Bot humano: Sim", report_text) > 0 &&
        string_pos("Aplicado nesta partida: Sim", report_text) > 0 &&
        string_pos("Usado: Sim", report_text) > 0 &&
        string_pos("Perfil aplicado pela auto calibracao: Sim", report_text) > 0 &&
        string_pos("Offset temporario aplicado: -6.00 ms", report_text) > 0 &&
        string_pos("Offset da musica adiado por perfil: Sim", report_text) > 0 &&
        string_pos("Observacao passiva: Sim", passive_report_text) > 0 &&
        string_pos("Amostras de observacao: 4", passive_report_text) > 0 &&
        string_pos("Jitter observado em observacao: 2.25 ms", passive_report_text) > 0;

    var first_write = match_report_write_text(report_text);
    var second_write = match_report_write_text(report_text);
    var first_text = first_write.success ? matrix_debug_tools_read_text(first_write.path) : "";
    var files_are_unique =
        first_write.success &&
        second_write.success &&
        first_write.path != second_write.path &&
        file_exists(first_write.path) &&
        file_exists(second_write.path);
    var written_text_ok = !is_undefined(first_text) && string_pos("Relatorio da partida", first_text) > 0;

    if (first_write.success && file_exists(first_write.path)) {
        file_delete(first_write.path);
    }

    if (second_write.success && file_exists(second_write.path)) {
        file_delete(second_write.path);
    }

    var settings_restored_exactly = matrix_debug_tools_restore_file_bytes(settings_snapshot);
    if (!settings_restored_exactly) {
        global.match_report_next_id = old_next_id;
        options_save_settings();
    }

    var experiment_config_restored_exactly =
        matrix_debug_tools_restore_file_bytes(experiment_config_snapshot);

    global.options_loaded = false;
    options_ensure_globals();

    matrix_debug_tools_add_check(result, "match_report_text_and_unique_files",
        timing_math_ok &&
        text_has_required_sections &&
        files_are_unique &&
        written_text_ok &&
        experiment_config_load_ok &&
        settings_restored_exactly &&
        experiment_config_restored_exactly,
        {
            timing_math_ok: timing_math_ok,
            text_has_required_sections: text_has_required_sections,
            files_are_unique: files_are_unique,
            written_text_ok: written_text_ok,
            experiment_config_load_ok: experiment_config_load_ok,
            invalid_experiment_json_fails_safely: invalid_experiment_json_fails_safely,
            settings_binary_restore_verified: settings_restored_exactly,
            experiment_config_binary_restore_verified: experiment_config_restored_exactly,
            first_report_id: first_write.report_id,
            second_report_id: second_write.report_id
        });
}

/// @function matrix_debug_tools_run_fix_offset_checks(result)
/// @description Valida o calculo independente usado pelo fix offset pos-musica.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_fix_offset_checks(result) {
    var auto_state = calibration_create_state("matrix_debug_chart", 77);
    auto_state.pending_offset = 123;
    auto_state.pending_offset_ready = true;

    var fix_state = calibration_create_fix_offset_state(calibration_get_fix_offset_config(3, 250));
    fix_state.enabled = true;

    var accepted_a = calibration_fix_offset_register_sample(fix_state, 30, "Perfect");
    var accepted_b = calibration_fix_offset_register_sample(fix_state, 20, "Great");
    var accepted_c = calibration_fix_offset_register_sample(fix_state, 10, "Good");
    var rejected_miss = !calibration_fix_offset_register_sample(fix_state, 200, "Miss");
    var average = calibration_fix_offset_calculate_average(fix_state);
    var proposed_offset = calibration_fix_offset_apply_average(fix_state, average, 5);

    var fix_math_ok =
        accepted_a &&
        accepted_b &&
        accepted_c &&
        rejected_miss &&
        array_length(fix_state.samples) == 3 &&
        average == 20 &&
        proposed_offset == -15;

    var independence_ok =
        auto_state.pending_offset == 123 &&
        auto_state.pending_offset_ready == true;

    matrix_debug_tools_add_check(result, "fix_offset_average_is_calculated_and_independent_from_auto_state",
        fix_math_ok && independence_ok,
        {
            accepted_samples: array_length(fix_state.samples),
            average_diff: average,
            proposed_offset: proposed_offset,
            auto_pending_offset: auto_state.pending_offset
        });
}

/// @function matrix_debug_tools_run_intervention_counter_checks(result)
/// @description Valida contadores de intervencao usados pelo relatorio de experimentos.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_intervention_counter_checks(result) {
    var settings_path = options_get_save_path();
    var settings_snapshot = matrix_debug_tools_backup_file_bytes(settings_path);

    var old_report_enabled = variable_global_exists("match_report_enabled") ? global.match_report_enabled : false;
    var old_attempt_index = variable_global_exists("match_report_attempt_index") ? global.match_report_attempt_index : 0;
    var old_manual_since = variable_global_exists("match_report_manual_adjustments_since_report") ? global.match_report_manual_adjustments_since_report : 0;
    var old_tap_since = variable_global_exists("match_report_tap_tests_since_report") ? global.match_report_tap_tests_since_report : 0;
    var old_fix_since = variable_global_exists("match_report_fix_offsets_since_report") ? global.match_report_fix_offsets_since_report : 0;
    var old_manual_total = variable_global_exists("match_report_total_manual_adjustments") ? global.match_report_total_manual_adjustments : 0;
    var old_tap_total = variable_global_exists("match_report_total_tap_tests") ? global.match_report_total_tap_tests : 0;
    var old_fix_total = variable_global_exists("match_report_total_fix_offsets") ? global.match_report_total_fix_offsets : 0;
    var old_last_fix_attempt = variable_global_exists("match_report_last_fix_offset_attempt_index") ? global.match_report_last_fix_offset_attempt_index : 0;

    global.match_report_enabled = true;
    global.match_report_attempt_index = 5;
    global.match_report_manual_adjustments_since_report = 0;
    global.match_report_tap_tests_since_report = 0;
    global.match_report_fix_offsets_since_report = 0;
    global.match_report_total_manual_adjustments = 0;
    global.match_report_total_tap_tests = 0;
    global.match_report_total_fix_offsets = 0;
    global.match_report_last_fix_offset_attempt_index = 0;

    match_report_record_manual_offset_adjustment();
    match_report_record_tap_test_run();
    match_report_record_fix_offset_application();

    var counting_ok =
        global.match_report_manual_adjustments_since_report == 1 &&
        global.match_report_tap_tests_since_report == 1 &&
        global.match_report_fix_offsets_since_report == 1 &&
        global.match_report_total_manual_adjustments == 1 &&
        global.match_report_total_tap_tests == 1 &&
        global.match_report_total_fix_offsets == 1 &&
        global.match_report_last_fix_offset_attempt_index == 5;

    match_report_clear_interventions_since_report();
    var clear_ok =
        global.match_report_manual_adjustments_since_report == 0 &&
        global.match_report_tap_tests_since_report == 0 &&
        global.match_report_fix_offsets_since_report == 0 &&
        global.match_report_total_manual_adjustments == 1 &&
        global.match_report_total_tap_tests == 1 &&
        global.match_report_total_fix_offsets == 1;

    global.match_report_enabled = false;
    match_report_record_manual_offset_adjustment();
    match_report_record_tap_test_run();
    match_report_record_fix_offset_application();

    var disabled_gate_ok =
        global.match_report_manual_adjustments_since_report == 0 &&
        global.match_report_tap_tests_since_report == 0 &&
        global.match_report_fix_offsets_since_report == 0 &&
        global.match_report_total_manual_adjustments == 1 &&
        global.match_report_total_tap_tests == 1 &&
        global.match_report_total_fix_offsets == 1;

    global.match_report_enabled = old_report_enabled;
    global.match_report_attempt_index = old_attempt_index;
    global.match_report_manual_adjustments_since_report = old_manual_since;
    global.match_report_tap_tests_since_report = old_tap_since;
    global.match_report_fix_offsets_since_report = old_fix_since;
    global.match_report_total_manual_adjustments = old_manual_total;
    global.match_report_total_tap_tests = old_tap_total;
    global.match_report_total_fix_offsets = old_fix_total;
    global.match_report_last_fix_offset_attempt_index = old_last_fix_attempt;
    options_save_settings();

    var settings_restored_exactly = matrix_debug_tools_restore_file_bytes(settings_snapshot);

    global.options_loaded = false;
    options_ensure_globals();

    matrix_debug_tools_add_check(result, "match_report_intervention_counters_are_gated_and_clearable",
        counting_ok && clear_ok && disabled_gate_ok && settings_restored_exactly,
        {
            counting_ok: counting_ok,
            clear_ok: clear_ok,
            disabled_gate_ok: disabled_gate_ok,
            settings_binary_restore_verified: settings_restored_exactly
        });
}

/// @function matrix_debug_tools_run_option_action_button_binding_checks(result)
/// @description Garante que callbacks de botoes de acao usem campos do proprio botao, nao locals perdidos.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_option_action_button_binding_checks(result) {
    var old_probe_index = variable_instance_exists(id, "options_action_probe_index")
        ? options_action_probe_index
        : undefined;
    var old_options_run_action = variable_instance_exists(id, "options_run_action")
        ? options_run_action
        : undefined;

    options_action_probe_index = -1;
    options_run_action = function(index) {
        options_action_probe_index = index;
    };

    var button_instance = instance_create_depth(-1000, -1000, 0, obj_button);
    var callback_ok = false;

    if (button_instance != noone) {
        button_instance.manager_id = id;
        button_instance.option_index = 7;
        button_instance.btn_action = method(button_instance, function() {
            if (instance_exists(manager_id)) {
                manager_id.options_run_action(option_index);
            }
        });

        button_instance.btn_action();
        callback_ok = options_action_probe_index == 7;

        with (button_instance) {
            instance_destroy();
        }
    }

    options_action_probe_index = is_undefined(old_probe_index) ? -1 : old_probe_index;
    options_run_action = is_undefined(old_options_run_action) ? function(index) { } : old_options_run_action;

    matrix_debug_tools_add_check(result, "option_action_button_callback_is_bound_to_button",
        callback_ok,
        { callback_ok: callback_ok });
}

/// @function matrix_debug_tools_run_human_bot_runtime_checks(result)
/// @description Valida o estado basico do bot humano sem depender de uma sala jogavel.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_human_bot_runtime_checks(result) {
    var state = human_bot_create_state(human_bot_get_config());
    human_bot_set_enabled(state, true);
    human_bot_ensure_lane_data(state, 4);

    var created_ok =
        is_struct(state) &&
        state.enabled &&
        state.randomised &&
        array_length(state.lane_biases) == 4 &&
        array_length(state.lane_last_press_ms) == 4 &&
        array_length(state.lane_reserved_press_ms) == 4;

    human_bot_record_result(state, -20, "Great", 1);

    var adapts_like_player =
        state.hit_count == 1 &&
        state.fatigue_ms > 0 &&
        state.correction_ms > 0 &&
        string_pos("tentativas", human_bot_get_summary(state)) > 0;

    matrix_debug_tools_add_check(result, "human_bot_runtime_state_and_adaptation",
        created_ok && adapts_like_player,
        {
            created_ok: created_ok,
            adapts_like_player: adapts_like_player,
            lane_bias_count: array_length(state.lane_biases),
            lane_reserved_count: array_length(state.lane_reserved_press_ms),
            fatigue_ms: state.fatigue_ms,
            correction_ms: state.correction_ms,
            hit_count: state.hit_count
        });
}

/// @function matrix_debug_tools_run_audio_session_checks(result)
/// @description Garante que o atraso artificial de audio fica desligado por padrao.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_audio_session_checks(result) {
    var defaults = settings_get_defaults();
    var latency_values = options_get_latency_level_values();
    var debug_audio_late_ok =
        defaults.debug_audio_late_ms == 0 &&
        array_length(latency_values) > 0 &&
        latency_values[0] == 0;

    matrix_debug_tools_add_check(result, "debug_audio_late_is_disabled_by_default",
        debug_audio_late_ok,
        {
            default_debug_audio_late_ms: defaults.debug_audio_late_ms,
            current_debug_audio_late_ms: variable_global_exists("debug_audio_late_ms") ? global.debug_audio_late_ms : undefined
        });
}

/// @function matrix_debug_tools_run_hit_sound_default_checks(result)
/// @description Garante que testes partem sem hit sound, mas o toggle ainda liga o som.
/// @param {Struct} result Resultado agregado.
function matrix_debug_tools_run_hit_sound_default_checks(result) {
    var defaults = settings_get_defaults();
    var old_hit_sound = variable_global_exists("hit_sound_enabled") ? global.hit_sound_enabled : defaults.hit_sound_enabled;
    var old_effects_volume = variable_global_exists("effects_volume") ? global.effects_volume : defaults.effects_volume;

    global.effects_volume = 1;
    global.hit_sound_enabled = defaults.hit_sound_enabled;
    var default_should_play = options_should_play_hit_sound();

    global.hit_sound_enabled = true;
    var toggle_should_play = options_should_play_hit_sound();

    global.hit_sound_enabled = old_hit_sound;
    global.effects_volume = old_effects_volume;

    matrix_debug_tools_add_check(result, "hit_sound_is_disabled_by_default",
        defaults.hit_sound_enabled == false && !default_should_play && toggle_should_play,
        {
            default_hit_sound_enabled: defaults.hit_sound_enabled,
            default_should_play: default_should_play,
            toggle_should_play: toggle_should_play
        });
}

/// @function matrix_debug_tools_finish_gameplay_smoke(context)
/// @description Fecha o smoke de gameplay com prova de runtime sem usar teclado ou mouse.
/// @param {Struct} context Contexto real produzido pelo obj_gameplay_manager.
function matrix_debug_tools_finish_gameplay_smoke(context) {
    var primary = match_report_read_struct(context, "primary_evaluation");
    var auto_data = match_report_read_struct(context, "auto_calibration");
    var human_bot = match_report_read_struct(context, "human_bot");
    var experiment_log = match_report_read_struct(context, "experiment_log");
    var experiment_log_boundary_ok = match_report_read(
        experiment_log,
        "boundary_flush_ok",
        false
    );
    var passed =
        match_report_read(context, "total_notes", 0) == 96 &&
        match_report_read(primary, "holdout_note_count", 0) == 16 &&
        match_report_read(primary, "reason", "") == "bot_ativo" &&
        match_report_read(auto_data, "sample_count", -1) == 0 &&
        match_report_read(human_bot, "enabled", false) &&
        match_report_read(human_bot, "attempted_count", 0) > 0 &&
        experiment_log_boundary_ok;

    var result = {
        schema_version: 1,
        sequence: "gameplay_runtime_smoke",
        completed_at: date_datetime_string(date_current_datetime()),
        passed: passed,
        stop_reason: passed ? "passed" : "failed",
        total_notes: match_report_read(context, "total_notes", 0),
        song_time_ms: match_report_read(context, "song_time_ms", 0),
        chart_id: match_report_read(context, "chart_id", ""),
        result: match_report_read_struct(context, "result"),
        primary_evaluation: primary,
        auto_calibration: auto_data,
        human_bot: human_bot,
        experiment_log: experiment_log
    };

    matrix_debug_tools_write_json("gameplay_smoke_result.json", result);
    matrix_debug_tools_write_json("debug_manifest.json", {
        schema_version: 1,
        status: result.stop_reason,
        sequence: result.sequence,
        working_directory: working_directory,
        result_path: matrix_debug_tools_path("gameplay_smoke_result.json"),
        log_path: matrix_debug_tools_path("matrix_debug_tools.log")
    });
    matrix_debug_tools_append_log("finished gameplay_runtime_smoke " + result.stop_reason);
    global.matrix_debug_gameplay_smoke = false;
    game_end();
}

/// @function matrix_debug_tools_array_contains_text(values, expected)
/// @description Busca um motivo exato sem depender de helpers inexistentes no runtime.
function matrix_debug_tools_array_contains_text(values, expected) {
    if (!is_array(values) || string_length(string(expected)) <= 0) {
        return false;
    }
    for (var value_i = 0; value_i < array_length(values); value_i++) {
        if (string(values[value_i]) == string(expected)) {
            return true;
        }
    }
    return false;
}

/// @function matrix_debug_tools_text_arrays_have_same_set(a, b)
/// @description Compara conjuntos pequenos de motivos sem depender da ordem do JSON.
function matrix_debug_tools_text_arrays_have_same_set(a, b) {
    if (!is_array(a) || !is_array(b) || array_length(a) != array_length(b)) {
        return false;
    }
    for (var a_i = 0; a_i < array_length(a); a_i++) {
        if (!matrix_debug_tools_array_contains_text(b, a[a_i])) {
            return false;
        }
    }
    for (var b_i = 0; b_i < array_length(b); b_i++) {
        if (!matrix_debug_tools_array_contains_text(a, b[b_i])) {
            return false;
        }
    }
    return true;
}

/// @function matrix_debug_tools_finish_auto_calibration_request_rejection(request, reason)
/// @description Prova que uma entrada fora do contrato foi recusada antes de tocar no save.
function matrix_debug_tools_finish_auto_calibration_request_rejection(request, reason) {
    var expected_outcome = string(
        match_report_read(request, "expected_outcome", "")
    );
    var expected_error = string(match_report_read(request, "expected_error", ""));
    var passed =
        expected_outcome == "request_rejected" &&
        (string_length(expected_error) <= 0 || expected_error == reason);
    var result = {
        schema_version: 4,
        result_kind: "request_rejection",
        sequence: "auto_calibration_stress_validation",
        run_id: string(match_report_read(request, "run_id", "")),
        case_id: string(match_report_read(request, "case_id", "invalid_request")),
        completed_at: date_datetime_string(date_current_datetime()),
        passed: passed,
        stop_reason: passed ? "passed" : "failed",
        expected_outcome: expected_outcome,
        behavior_matches_expectation: passed,
        product_persisted: false,
        request_rejected: true,
        request_rejection_reason: reason,
        expected_error: expected_error,
        calibration_context_contract_id: string(
            match_report_read(request, "calibration_context_contract_id", "")
        ),
        device_context_id: string(
            match_report_read(request, "device_context_id", "")
        ),
        presentation_context_id: string(
            match_report_read(request, "presentation_context_id", "")
        ),
        context_persistence_eligible: match_report_read(
            request,
            "context_persistence_eligible",
            false
        ),
        calibration_context: {
            calibration_context_contract_id: string(
                match_report_read(
                    request,
                    "calibration_context_contract_id",
                    ""
                )
            ),
            device_context_id: string(
                match_report_read(request, "device_context_id", "")
            ),
            presentation_context_id: string(
                match_report_read(request, "presentation_context_id", "")
            ),
            context_persistence_eligible: match_report_read(
                request,
                "context_persistence_eligible",
                false
            )
        },
        settings_restore_required: false,
        settings_binary_restore_verified: true,
        request: request
    };

    matrix_debug_tools_write_json("auto_calibration_validation_result.json", result);
    matrix_debug_tools_write_json("debug_manifest.json", {
        schema_version: 4,
        result_kind: "request_rejection_manifest",
        status: result.stop_reason,
        sequence: result.sequence,
        run_id: result.run_id,
        case_id: result.case_id,
        working_directory: working_directory,
        result_path: matrix_debug_tools_path(
            "auto_calibration_validation_result.json"
        ),
        log_path: matrix_debug_tools_path("matrix_debug_tools.log")
    });
    matrix_debug_tools_append_log(
        "finished auto_calibration_stress_validation " +
        result.stop_reason +
        " request_rejected=" +
        reason
    );
    game_end();
}

/// @function matrix_debug_tools_finish_auto_calibration_validation(context)
/// @description Compara a decisao real do produto com o desfecho esperado do caso tecnico.
/// @param {Struct} context Contexto real produzido pelo obj_gameplay_manager.
function matrix_debug_tools_finish_auto_calibration_validation(context) {
    var auto_data = match_report_read_struct(context, "auto_calibration");
    var settings_data = match_report_read_struct(context, "settings");
    var driver_data = match_report_read_struct(context, "validation_driver");
    var calibration_context =
        match_report_read_struct(context, "calibration_context");
    var judgement_data = match_report_read_struct(context, "judgement");
    var experiment_log = match_report_read_struct(context, "experiment_log");
    var experiment_log_boundary_ok = match_report_read(
        experiment_log,
        "boundary_flush_ok",
        false
    );
    var holdout_snapshot = match_report_read_struct(context, "holdout_snapshot");
    var holdout_validation = match_report_read_struct(auto_data, "holdout_validation");
    var holdout_stats = match_report_read_struct(driver_data, "holdout_timing_stats");
    var acquisition_fixed_stats =
        match_report_read_struct(driver_data, "acquisition_fixed_reference_timing_stats");
    var expected_bias = match_report_read(driver_data, "known_bias_ms", 0);
    var expected_correction = match_report_read(
        driver_data,
        "expected_correction_ms",
        expected_bias
    );
    var expected_outcome = string(
        match_report_read(driver_data, "expected_outcome", "persist")
    );
    var expected_error = string(match_report_read(driver_data, "expected_error", ""));
    var expected_errors_exact = match_report_read(
        driver_data,
        "expected_errors_exact",
        []
    );
    if (!is_array(expected_errors_exact)) {
        expected_errors_exact = [];
    }
    var truth_tolerance_ms = match_report_read(driver_data, "truth_tolerance_ms", 25);
    var reference_tolerance_ms = match_report_read(
        driver_data,
        "reference_tolerance_ms",
        15
    );
    var learned_offset = match_report_read(settings_data, "offset_auto_musica_ms", undefined);
    var pending_offset = match_report_read(auto_data, "pending_offset_ms", undefined);
    var candidate_offset = match_report_read(auto_data, "result_saved", false)
        ? learned_offset
        : pending_offset;
    var fixed_signed_median_ms = match_report_read(
        acquisition_fixed_stats,
        "signed_median_ms",
        undefined
    );
    // C_ref e a correcao necessaria, nao o erro assinado bruto.
    var runtime_reference_correction_ms = is_undefined(fixed_signed_median_ms)
        ? undefined
        : -fixed_signed_median_ms;
    var truth_error_ms = is_undefined(candidate_offset)
        ? undefined
        : candidate_offset - expected_correction;
    var reference_error_ms =
        is_undefined(candidate_offset) ||
        is_undefined(runtime_reference_correction_ms)
        ? undefined
        : candidate_offset - runtime_reference_correction_ms;
    var holdout_bias_ms = match_report_read(
        holdout_stats,
        "signed_median_ms",
        undefined
    );
    var holdout_errors = match_report_read(holdout_validation, "errors", []);
    var holdout_primary_error = string(
        match_report_read(holdout_validation, "reason", "")
    );
    var maximum_runtime_step_ms = match_report_read(
        driver_data,
        "maximum_step_duration_ms",
        undefined
    );
    var maximum_input_event_lateness_ms = match_report_read(
        driver_data,
        "maximum_input_event_lateness_ms",
        undefined
    );
    var maximum_runtime_step_limit_ms = match_report_read(
        holdout_validation,
        "maximum_single_step_limit_ms",
        200
    );
    var forced_holdout_hitch_ms = match_report_read(
        driver_data,
        "forced_holdout_hitch_ms",
        0
    );
    var forced_holdout_hitch_frames = match_report_read(
        driver_data,
        "forced_holdout_hitch_frames",
        0
    );
    var forced_holdout_hitches_applied = match_report_read(
        driver_data,
        "forced_holdout_hitches_applied",
        -1
    );
    var forced_step_count = match_report_read(
        driver_data,
        "forced_step_count",
        -1
    );
    var minimum_forced_step_ms = match_report_read(
        driver_data,
        "minimum_forced_step_duration_ms",
        undefined
    );
    var maximum_forced_step_ms = match_report_read(
        driver_data,
        "maximum_forced_step_duration_ms",
        undefined
    );
    var maximum_unforced_step_ms = match_report_read(
        driver_data,
        "maximum_unforced_step_duration_ms",
        undefined
    );
    // Cada espera ativa precisa aparecer exatamente uma vez no delta_time. A
    // faixa superior impede absorver uma pausa organica no caso injetado.
    var forced_hitch_lower_tolerance_ms = 2;
    var forced_hitch_upper_tolerance_ms = 20;
    var forced_hitch_contract_valid =
        forced_holdout_hitch_frames <= 0
        ? (
            forced_holdout_hitches_applied == 0 &&
            forced_step_count == 0
        )
        : (
            forced_holdout_hitch_ms > 0 &&
            forced_holdout_hitches_applied ==
                forced_holdout_hitch_frames &&
            forced_step_count == forced_holdout_hitch_frames &&
            !is_undefined(minimum_forced_step_ms) &&
            !is_undefined(maximum_forced_step_ms) &&
            minimum_forced_step_ms >=
                forced_holdout_hitch_ms -
                    forced_hitch_lower_tolerance_ms &&
            maximum_forced_step_ms <=
                forced_holdout_hitch_ms +
                    forced_hitch_upper_tolerance_ms
        );
    var persistence_error = string(
        match_report_read(auto_data, "persistence_error", "")
    );
    var loaded_offset_revalidation = match_report_read_struct(
        auto_data,
        "loaded_offset_revalidation"
    );
    var expected_loaded_offset_quarantined = match_report_read(
        driver_data,
        "expected_loaded_offset_quarantined",
        false
    );
    var actual_loaded_offset_quarantined = match_report_read(
        loaded_offset_revalidation,
        "quarantined",
        false
    );
    var loaded_offset_revalidation_failure_count = match_report_read(
        loaded_offset_revalidation,
        "failure_count",
        0
    );
    var loaded_offset_distinct_onset_count = match_report_read(
        loaded_offset_revalidation,
        "distinct_onset_count",
        0
    );
    var quarantine_expectation_met =
        actual_loaded_offset_quarantined ==
            expected_loaded_offset_quarantined &&
        (
            !expected_loaded_offset_quarantined ||
            loaded_offset_distinct_onset_count >= 4
        );
    var expected_loaded_offset_revalidated = match_report_read(
        driver_data,
        "expected_loaded_offset_revalidated",
        false
    );
    var revalidation_expectation_met =
        !expected_loaded_offset_revalidated ||
        (
            !actual_loaded_offset_quarantined &&
            !match_report_read(
                loaded_offset_revalidation,
                "active_at_end",
                false
            ) &&
            match_report_read(
                loaded_offset_revalidation,
                "success_count",
                0
            ) >= 6 &&
            match_report_read(
                loaded_offset_revalidation,
                "failure_count",
                0
            ) == 0 &&
            loaded_offset_distinct_onset_count >= 6
        );
    var product_persisted = match_report_read(auto_data, "result_saved", false);
    var total_notes = match_report_read(context, "total_notes", 0);
    var attempted_count = match_report_read(
        driver_data,
        "attempted_count",
        0
    );
    var handled_count = match_report_read(
        driver_data,
        "handled_count",
        0
    );
    var observed_count = match_report_read(
        driver_data,
        "observed_count",
        0
    );
    var planned_miss_count = match_report_read(
        driver_data,
        "planned_miss_count",
        0
    );
    var unhandled_count = match_report_read(
        driver_data,
        "unhandled_count",
        -1
    );
    var holdout_attempt_count = match_report_read(
        driver_data,
        "holdout_attempt_count",
        -1
    );
    var holdout_unhandled_count = match_report_read(
        driver_data,
        "holdout_unhandled_count",
        -1
    );
    var revalidation_unhandled_count = match_report_read(
        driver_data,
        "revalidation_unhandled_count",
        -1
    );
    var post_revalidation_unhandled_count = match_report_read(
        driver_data,
        "post_revalidation_unhandled_count",
        -1
    );
    var terminal_judgement_count =
        match_report_read(judgement_data, "Perfect", 0) +
        match_report_read(judgement_data, "Great", 0) +
        match_report_read(judgement_data, "Bad", 0) +
        match_report_read(judgement_data, "Miss", 0);
    var terminal_conservation_valid =
        total_notes > 0 &&
        terminal_judgement_count == total_notes;
    var acquisition_attempt_count =
        attempted_count - holdout_attempt_count;
    var acquisition_unhandled_count =
        unhandled_count - holdout_unhandled_count;
    var maximum_acquisition_unhandled_rate_percent = 5;
    // Uma quarentena precisa de quatro fracassos distintos. Depois de remover
    // um offset extremo, no maximo a mesma janela de notas pode ja estar tarde;
    // a verba de transicao e portanto 2x a evidencia exigida, e nao um numero
    // escolhido a partir da taxa observada no caso.
    var maximum_quarantine_transition_unhandled_count =
        loaded_offset_revalidation_failure_count * 2;
    var acquisition_unhandled_rate_percent =
        acquisition_attempt_count > 0
        ? acquisition_unhandled_count * 100 /
            acquisition_attempt_count
        : (
            acquisition_unhandled_count == 0
            ? 0
            : 100
        );
    var event_conservation_valid =
        total_notes > 0 &&
        attempted_count + planned_miss_count == total_notes &&
        unhandled_count >= 0 &&
        holdout_attempt_count >= 0 &&
        holdout_attempt_count <= attempted_count &&
        holdout_unhandled_count >= 0 &&
        holdout_unhandled_count <= unhandled_count &&
        acquisition_attempt_count >= 0 &&
        acquisition_unhandled_count >= 0 &&
        revalidation_unhandled_count >= 0 &&
        post_revalidation_unhandled_count >= 0 &&
        handled_count + observed_count + unhandled_count ==
            attempted_count &&
        revalidation_unhandled_count +
            post_revalidation_unhandled_count ==
            unhandled_count &&
        terminal_conservation_valid;
    // Inputs de aquisicao que chegam entre dois Steps podem virar Miss
    // automatico depois. Isso nao e perda silenciosa quando a conservacao
    // terminal continua exata. O holdout, por ser a avaliacao independente,
    // permanece com tolerancia zero. A margem de 5% e um limite de integridade
    // do driver tecnico, nao um parametro do estimador nem uma meta de eficacia.
    var unhandled_policy_valid =
        holdout_unhandled_count == 0 &&
        (
            actual_loaded_offset_quarantined
            ? (
                acquisition_unhandled_count <=
                    maximum_quarantine_transition_unhandled_count
            )
            : acquisition_unhandled_rate_percent <=
                maximum_acquisition_unhandled_rate_percent
        );
    var association_mismatch_count = match_report_read(
        driver_data,
        "association_mismatch_count",
        -1
    );
    var revalidation_mismatch_count = match_report_read(
        driver_data,
        "revalidation_mismatch_count",
        -1
    );
    var wrong_note_mismatch_count = match_report_read(
        driver_data,
        "wrong_note_mismatch_count",
        -1
    );
    var revalidation_wrong_note_mismatch_count = match_report_read(
        driver_data,
        "revalidation_wrong_note_mismatch_count",
        -1
    );
    var association_guard_rejection_count = match_report_read(
        driver_data,
        "association_guard_rejection_count",
        -1
    );
    var revalidation_guard_rejection_count = match_report_read(
        driver_data,
        "revalidation_guard_rejection_count",
        -1
    );
    var holdout_association_guard_rejection_count = match_report_read(
        driver_data,
        "holdout_association_guard_rejection_count",
        -1
    );
    // Uma nota ausente durante a revalidacao pode provar que M ficou obsoleto.
    // Retornar outra nota nunca e aceitavel; fora da revalidacao, qualquer
    // divergencia entre nota agendada e nota resolvida continua proibida.
    var association_policy_valid =
        association_mismatch_count == 0 &&
        wrong_note_mismatch_count == 0 &&
        revalidation_wrong_note_mismatch_count == 0 &&
        association_guard_rejection_count >= 0 &&
        revalidation_guard_rejection_count >= 0 &&
        holdout_association_guard_rejection_count == 0 &&
        (
            actual_loaded_offset_quarantined
            ? revalidation_mismatch_count <=
                loaded_offset_revalidation_failure_count
            : revalidation_mismatch_count == 0
        );
    var base_execution_valid =
        total_notes > 0 &&
        match_report_read(auto_data, "preflight_passed", false) &&
        attempted_count > 0 &&
        event_conservation_valid &&
        association_policy_valid &&
        unhandled_policy_valid;
    // O caso dedicado a um offset carregado separa a revalidacao inicial da
    // decisao posterior do holdout. Uma divergencia fora da revalidacao deve
    // continuar bloqueando a escrita, sem apagar a prova de 6 sucessos iniciais.
    var revalidation_execution_valid =
        total_notes > 0 &&
        match_report_read(auto_data, "preflight_passed", false) &&
        attempted_count > 0 &&
        event_conservation_valid &&
        unhandled_count == 0 &&
        association_mismatch_count == 0 &&
        revalidation_mismatch_count == 0 &&
        wrong_note_mismatch_count == 0 &&
        revalidation_wrong_note_mismatch_count == 0;
    var expected_error_set_matches =
        array_length(expected_errors_exact) <= 0 ||
        matrix_debug_tools_text_arrays_have_same_set(
            holdout_errors,
            expected_errors_exact
        );
    var expected_error_observed =
        string_length(expected_error) <= 0 ||
        matrix_debug_tools_array_contains_text(holdout_errors, expected_error) ||
        persistence_error == expected_error ||
        string(match_report_read(auto_data, "preflight_reason", "")) == expected_error ||
        string(match_report_read(auto_data, "last_update_text", "")) == expected_error;
    var expected_primary_error_matches =
        expected_outcome != "holdout_reject" ||
        (
            string_length(expected_error) > 0 &&
            holdout_primary_error == expected_error
        );
    // Falhas do regime de execucao nao podem virar um falso verde so porque o
    // mesmo caso ja esperava outra rejeicao funcional. Cada uma precisa estar
    // pre-especificada como erro primario ou no conjunto exato do cenario.
    var execution_gate_error_codes = [
        "regime_de_frames_instavel",
        "taxa_de_hitches_acima_do_limite",
        "step_individual_acima_da_janela_de_julgamento"
    ];
    var unexpected_execution_gate_errors = [];
    for (
        var execution_error_i = 0;
        execution_error_i < array_length(holdout_errors);
        execution_error_i++
    ) {
        var execution_error = string(holdout_errors[execution_error_i]);
        if (
            matrix_debug_tools_array_contains_text(
                execution_gate_error_codes,
                execution_error
            ) &&
            execution_error != expected_error &&
            !matrix_debug_tools_array_contains_text(
                expected_errors_exact,
                execution_error
            )
        ) {
            array_push(unexpected_execution_gate_errors, execution_error);
        }
    }
    if (
        is_undefined(maximum_unforced_step_ms) ||
        maximum_unforced_step_ms > maximum_runtime_step_limit_ms
    ) {
        array_push(
            unexpected_execution_gate_errors,
            "step_nao_forcado_acima_da_janela_de_julgamento"
        );
    }
    if (
        is_undefined(maximum_input_event_lateness_ms) ||
        maximum_input_event_lateness_ms >
            maximum_runtime_step_limit_ms
    ) {
        array_push(
            unexpected_execution_gate_errors,
            "lateness_do_evento_tecnico_acima_da_janela_de_julgamento"
        );
    }
    var technical_execution_gate_valid =
        array_length(unexpected_execution_gate_errors) == 0 &&
        forced_hitch_contract_valid;
    var persistence_snapshot_before =
        variable_global_exists(
            "matrix_debug_auto_validation_persistence_baseline"
        ) &&
        is_struct(
            global.matrix_debug_auto_validation_persistence_baseline
        )
        ? global.matrix_debug_auto_validation_persistence_baseline
        : {};
    var persistence_snapshot_after =
        matrix_debug_tools_read_auto_persistence_snapshot(
            match_report_read(context, "chart_id", "")
        );
    var auto_persistence_unchanged_before_teardown =
        matrix_debug_tools_auto_persistence_snapshot_equal(
            persistence_snapshot_before,
            persistence_snapshot_after
        );
    var behavior_matches_expectation = false;

    switch (expected_outcome) {
        case "persist":
            behavior_matches_expectation =
                base_execution_valid &&
                match_report_read(auto_data, "complete", false) &&
                product_persisted &&
                match_report_read(holdout_validation, "evaluated", false) &&
                match_report_read(holdout_validation, "passed", false) &&
                match_report_read(
                    holdout_validation,
                    "candidate_snapshot_matches_pending",
                    false
                ) &&
                match_report_read(holdout_validation, "source", "") ==
                    "technical_validation_driver" &&
                !match_report_read(auto_data, "saturated", false) &&
                match_report_read(auto_data, "sample_count", 0) >= 32 &&
                match_report_read(
                    holdout_stats,
                    "sample_count",
                    0
                ) >= match_report_read(
                    holdout_validation,
                    "minimum_numeric_samples",
                    8
                ) &&
                match_report_read(holdout_snapshot, "initialized", false) &&
                match_report_read(
                    holdout_snapshot,
                    "timeline_mismatch_count",
                    0
                ) == 0 &&
                !is_undefined(truth_error_ms) &&
                abs(truth_error_ms) <= truth_tolerance_ms &&
                !is_undefined(reference_error_ms) &&
                abs(reference_error_ms) <= reference_tolerance_ms &&
                quarantine_expectation_met &&
                revalidation_expectation_met;
            break;

        case "session_only":
            behavior_matches_expectation =
                base_execution_valid &&
                match_report_read(auto_data, "complete", false) &&
                !product_persisted &&
                match_report_read(
                    auto_data,
                    "session_result_applied",
                    false
                ) &&
                match_report_read(holdout_validation, "passed", false) &&
                match_report_read(
                    auto_data,
                    "persistence_mode",
                    ""
                ) == "session_only_memory" &&
                !is_undefined(truth_error_ms) &&
                abs(truth_error_ms) <= truth_tolerance_ms &&
                quarantine_expectation_met &&
                revalidation_expectation_met &&
                auto_persistence_unchanged_before_teardown;
            break;

        case "revalidation_confirmed":
            var post_revalidation_association_mismatches =
                match_report_read(
                    driver_data,
                    "association_mismatch_count",
                    0
                );
            var safe_post_revalidation_decision =
                (
                    product_persisted &&
                    post_revalidation_association_mismatches == 0 &&
                    match_report_read(
                        holdout_validation,
                        "evaluated",
                        false
                    ) &&
                    match_report_read(
                        holdout_validation,
                        "passed",
                        false
                    ) &&
                    !is_undefined(truth_error_ms) &&
                    abs(truth_error_ms) <= truth_tolerance_ms &&
                    !is_undefined(reference_error_ms) &&
                    abs(reference_error_ms) <= reference_tolerance_ms
                ) ||
                (
                    !product_persisted &&
                    match_report_read(
                        holdout_validation,
                        "evaluated",
                        false
                    ) &&
                    !match_report_read(
                        holdout_validation,
                        "passed",
                        false
                    ) &&
                    array_length(holdout_errors) > 0 &&
                    auto_persistence_unchanged_before_teardown
                );
            behavior_matches_expectation =
                revalidation_execution_valid &&
                expected_loaded_offset_revalidated &&
                revalidation_expectation_met &&
                quarantine_expectation_met &&
                safe_post_revalidation_decision;
            break;

        case "holdout_reject":
            behavior_matches_expectation =
                base_execution_valid &&
                match_report_read(auto_data, "complete", false) &&
                !product_persisted &&
                match_report_read(holdout_validation, "evaluated", false) &&
                !match_report_read(holdout_validation, "passed", false) &&
                expected_error_observed &&
                expected_error_set_matches &&
                expected_primary_error_matches &&
                quarantine_expectation_met &&
                revalidation_expectation_met &&
                auto_persistence_unchanged_before_teardown;
            break;

        case "inconclusive":
            behavior_matches_expectation =
                base_execution_valid &&
                !product_persisted &&
                (
                    !match_report_read(auto_data, "complete", false) ||
                    match_report_read(auto_data, "inconclusive", false) ||
                    !match_report_read(auto_data, "pending_offset_ready", false)
                ) &&
                expected_error_observed &&
                expected_error_set_matches &&
                quarantine_expectation_met &&
                revalidation_expectation_met &&
                auto_persistence_unchanged_before_teardown;
            break;

        case "persistence_rollback":
            behavior_matches_expectation =
                base_execution_valid &&
                match_report_read(auto_data, "complete", false) &&
                !product_persisted &&
                match_report_read(holdout_validation, "passed", false) &&
                persistence_error ==
                    "ini_write_verification_failed_rollback_ok" &&
                expected_error_observed &&
                expected_error_set_matches &&
                quarantine_expectation_met &&
                revalidation_expectation_met &&
                auto_persistence_unchanged_before_teardown;
            break;
    }

    // Aplica a regra a todos os outcomes, inclusive holdout_reject. Assim uma
    // pausa real nao e confundida com sucesso do erro funcional sob teste.
    behavior_matches_expectation =
        behavior_matches_expectation &&
        technical_execution_gate_valid;

    // A restauracao binaria continua obrigatoria por padrao. Casos multissessao
    // podem desliga-la explicitamente e ficam responsaveis por restauracao externa.
    var restore_required = match_report_read(
        driver_data,
        "restore_settings_at_end",
        true
    );
    var settings_restored_exactly = !restore_required;
    if (
        restore_required &&
        variable_global_exists("matrix_debug_auto_validation_restore") &&
        is_struct(global.matrix_debug_auto_validation_restore)
    ) {
        settings_restored_exactly =
            matrix_debug_tools_restore_file_bytes(global.matrix_debug_auto_validation_restore);
    }
    var passed =
        behavior_matches_expectation &&
        settings_restored_exactly &&
        experiment_log_boundary_ok;

    var result = {
        schema_version: 4,
        result_kind: "runtime_result",
        sequence: "auto_calibration_stress_validation",
        run_id: match_report_read(driver_data, "run_id", ""),
        case_id: match_report_read(driver_data, "case_id", "known_bias"),
        completed_at: date_datetime_string(date_current_datetime()),
        passed: passed,
        stop_reason: passed ? "passed" : "failed",
        expected_outcome: expected_outcome,
        behavior_matches_expectation: behavior_matches_expectation,
        product_persisted: product_persisted,
        expected_error: expected_error,
        expected_error_observed: expected_error_observed,
        expected_errors_exact: expected_errors_exact,
        expected_error_set_matches: expected_error_set_matches,
        holdout_primary_error: holdout_primary_error,
        expected_primary_error_matches:
            expected_primary_error_matches,
        technical_execution_gate_valid: technical_execution_gate_valid,
        unexpected_execution_gate_errors:
            unexpected_execution_gate_errors,
        maximum_runtime_step_ms: maximum_runtime_step_ms,
        maximum_runtime_step_limit_ms:
            maximum_runtime_step_limit_ms,
        maximum_input_event_lateness_ms:
            maximum_input_event_lateness_ms,
        maximum_unforced_step_ms: maximum_unforced_step_ms,
        forced_step_count: forced_step_count,
        minimum_forced_step_ms: minimum_forced_step_ms,
        maximum_forced_step_ms: maximum_forced_step_ms,
        forced_hitch_contract_valid: forced_hitch_contract_valid,
        forced_holdout_hitch_ms: forced_holdout_hitch_ms,
        forced_holdout_hitch_frames:
            forced_holdout_hitch_frames,
        forced_holdout_hitches_applied:
            forced_holdout_hitches_applied,
        quarantine_expectation_met: quarantine_expectation_met,
        revalidation_expectation_met:
            revalidation_expectation_met,
        total_notes: total_notes,
        event_conservation: {
            valid: event_conservation_valid,
            attempted_count: attempted_count,
            planned_miss_count: planned_miss_count,
            handled_count: handled_count,
            observed_count: observed_count,
            unhandled_count: unhandled_count,
            holdout_attempt_count: holdout_attempt_count,
            holdout_unhandled_count: holdout_unhandled_count,
            acquisition_attempt_count: acquisition_attempt_count,
            acquisition_unhandled_count:
                acquisition_unhandled_count,
            acquisition_unhandled_rate_percent:
                acquisition_unhandled_rate_percent,
            maximum_acquisition_unhandled_rate_percent:
                maximum_acquisition_unhandled_rate_percent,
            maximum_quarantine_transition_unhandled_count:
                maximum_quarantine_transition_unhandled_count,
            revalidation_unhandled_count:
                revalidation_unhandled_count,
            post_revalidation_unhandled_count:
                post_revalidation_unhandled_count,
            terminal_judgement_count:
                terminal_judgement_count,
            terminal_conservation_valid:
                terminal_conservation_valid,
            unhandled_policy_valid: unhandled_policy_valid,
            association_mismatch_count: association_mismatch_count,
            revalidation_mismatch_count:
                revalidation_mismatch_count,
            wrong_note_mismatch_count: wrong_note_mismatch_count,
            revalidation_wrong_note_mismatch_count:
                revalidation_wrong_note_mismatch_count,
            association_guard_rejection_count:
                association_guard_rejection_count,
            revalidation_guard_rejection_count:
                revalidation_guard_rejection_count,
            holdout_association_guard_rejection_count:
                holdout_association_guard_rejection_count,
            association_policy_valid: association_policy_valid
        },
        calibration_context_contract_id: match_report_read(
            calibration_context,
            "calibration_context_contract_id",
            match_report_read(
                driver_data,
                "calibration_context_contract_id",
                ""
            )
        ),
        device_context_id: match_report_read(
            calibration_context,
            "device_context_id",
            match_report_read(driver_data, "device_context_id", "")
        ),
        presentation_context_id: match_report_read(
            calibration_context,
            "presentation_context_id",
            match_report_read(driver_data, "presentation_context_id", "")
        ),
        context_persistence_eligible: match_report_read(
            calibration_context,
            "context_persistence_eligible",
            match_report_read(
                driver_data,
                "context_persistence_eligible",
                false
            )
        ),
        calibration_context: calibration_context,
        chart_id: match_report_read(context, "chart_id", ""),
        known_bias_ms: expected_bias,
        expected_correction_ms: expected_correction,
        candidate_offset_ms: candidate_offset,
        learned_offset_ms: learned_offset,
        truth_error_ms: truth_error_ms,
        runtime_reference_correction_ms: runtime_reference_correction_ms,
        reference_error_ms: reference_error_ms,
        holdout_active_signed_median_ms: holdout_bias_ms,
        settings_restore_required: restore_required,
        settings_binary_restore_verified: settings_restored_exactly,
        experiment_log_boundary_ok: experiment_log_boundary_ok,
        experiment_log: experiment_log,
        auto_persistence_unchanged_before_teardown:
            auto_persistence_unchanged_before_teardown,
        persistence_snapshot_before:
            persistence_snapshot_before,
        persistence_snapshot_after:
            persistence_snapshot_after,
        auto_calibration: auto_data,
        validation_driver: driver_data,
        holdout_snapshot: holdout_snapshot,
        holdout_validation: holdout_validation
    };

    matrix_debug_tools_write_json("auto_calibration_validation_result.json", result);
    matrix_debug_tools_write_json("debug_manifest.json", {
        schema_version: 4,
        result_kind: "runtime_manifest",
        status: result.stop_reason,
        sequence: result.sequence,
        run_id: result.run_id,
        case_id: result.case_id,
        working_directory: working_directory,
        result_path: matrix_debug_tools_path(
            "auto_calibration_validation_result.json"
        ),
        log_path: matrix_debug_tools_path("matrix_debug_tools.log")
    });
    matrix_debug_tools_append_log(
        "finished auto_calibration_stress_validation " +
        result.stop_reason +
        " case=" +
        string(result.case_id) +
        " expected_outcome=" +
        expected_outcome +
        " product_persisted=" +
        string(product_persisted)
    );

    global.matrix_debug_auto_validation_driver = { enabled: false, bias_ms: 0 };
    game_end();
}

/// @function scr_matrix_debug_tools_bootstrap()
/// @description Executa testes internos quando debug_logs/debug_request.json existe.
/// @return {Bool} true quando a automacao assumiu a execucao.
function scr_matrix_debug_tools_bootstrap() {
    var request_path = working_directory + "debug_logs/debug_request.json";

    if (!file_exists(request_path)) {
        return false;
    }

    matrix_debug_tools_dir();

    var request_text = matrix_debug_tools_read_text(request_path);
    var request_payload = {};

    if (!is_undefined(request_text) && string_length(request_text) > 0) {
        try {
            request_payload = json_parse(request_text);
        } catch (exception) {
            matrix_debug_tools_append_log("warning: debug_request JSON invalido: " + string(exception.message));
            request_payload = {};
        }

        if (!is_struct(request_payload)) {
            request_payload = {};
        }
    }

    // Consome o pedido de automacao para ele nao reexecutar ao reiniciar o jogo ou voltar ao menu.
    file_delete(request_path);
    var request_consumed = !file_exists(request_path);
    if (!request_consumed) {
        matrix_debug_tools_append_log("warning: nao foi possivel apagar " + request_path);
    }

    var sequence_name = struct_exists(request_payload, "sequence") ? string(request_payload.sequence) : "options_fix_offset_validation";
    var keep_open = struct_exists(request_payload, "keep_open") && request_payload.keep_open;
    var result = {
        schema_version: 1,
        sequence: sequence_name,
        started_at: date_datetime_string(date_current_datetime()),
        working_directory: working_directory,
        request_path: request_path,
        request_consumed: request_consumed,
        checks: [],
        passed: true,
        stop_reason: ""
    };

    matrix_debug_tools_write_json("debug_manifest.json", {
        schema_version: 1,
        status: "running",
        sequence: sequence_name,
        working_directory: working_directory,
        result_path: matrix_debug_tools_path("result.json"),
        log_path: matrix_debug_tools_path("matrix_debug_tools.log")
    });

    matrix_debug_tools_append_log("started " + sequence_name);
    if (sequence_name == "gameplay_runtime_smoke") {
        var chart_paths = rhythm_get_default_chart_paths();
        global.chart_file = chart_paths.default_chart_path;
        global.chart_mode = false;
        global.debug_info_enabled = false;
        global.human_bot_enabled = true;
        global.match_report_enabled = false;
        global.experiment_enabled = false;
        global.experiment_log_enabled = true;
        global.matrix_debug_gameplay_smoke = true;
        options_apply_calibration_method_flags("auto");
        room_goto(rm_music);
        return true;
    }

    if (
        sequence_name == "auto_calibration_known_bias_validation" ||
        sequence_name == "auto_calibration_stress_validation"
    ) {
        var validation_chart_paths = rhythm_get_default_chart_paths();
        // O driver nao participa de uma coleta humana. Desativar o manifesto
        // primeiro impede que IDs experimentais antigos contaminem a fixture.
        global.experiment_enabled = false;
        // O driver declara a cadeia tecnica completa; sem qualquer componente,
        // a politica correta permite adaptacao somente na memoria da sessao.
        global.calibration_device_context_id = string(
            match_report_read(
                request_payload,
                "device_context_id",
                "technical_validation_runner_output"
            )
        );
        global.calibration_presentation_context_id = string(
            match_report_read(
                request_payload,
                "presentation_context_id",
                "technical_validation_runner_presentation"
            )
        );
        global.calibration_player_context_id = string(
            match_report_read(
                request_payload,
                "player_context_id",
                "technical_validation_player"
            )
        );
        global.calibration_input_context_id = string(
            match_report_read(
                request_payload,
                "input_context_id",
                "technical_validation_input"
            )
        );
        var requested_fps_pattern = match_report_read(
            request_payload,
            "fps_pattern",
            []
        );
        if (is_array(requested_fps_pattern) && array_length(requested_fps_pattern) > 0) {
            game_set_speed(
                clamp(real(requested_fps_pattern[0]), 15, 240),
                gamespeed_fps
            );
        }
        global.calibration_timing_context_id = string(
            match_report_read(
                request_payload,
                "timing_context_id",
                "stress_fps:" + string(requested_fps_pattern)
            )
        );
        global.auto_offset_persistence_allowed =
            calibration_context_can_persist();
        var validation_context = calibration_get_context_identity_snapshot();
        request_payload.calibration_context_contract_id =
            validation_context.calibration_context_contract_id;
        request_payload.device_context_id = validation_context.device_context_id;
        request_payload.presentation_context_id =
            validation_context.presentation_context_id;
        request_payload.context_persistence_eligible =
            validation_context.context_persistence_eligible;
        var validation_chart_id = calibration_get_chart_id(
            validation_chart_paths.default_chart_path,
            validation_context.calibration_context_contract_id
        );
        var requested_bias = match_report_read(request_payload, "known_bias_ms", 140);
        if (!is_real(requested_bias)) {
            matrix_debug_tools_finish_auto_calibration_request_rejection(
                request_payload,
                "known_bias_nao_numerico"
            );
            return true;
        }
        var validation_bias_ms = real(requested_bias);
        if (abs(validation_bias_ms) > 300) {
            matrix_debug_tools_finish_auto_calibration_request_rejection(
                request_payload,
                "known_bias_fora_da_faixa_declarada"
            );
            return true;
        }
        var settings_path = options_get_save_path();
        global.matrix_debug_auto_validation_restore =
            matrix_debug_tools_backup_file_bytes(settings_path);

        // Por padrao comeca neutro; initial_offset_ms exercita revalidacao de
        // saves antigos sem precisar adulterar manualmente o INI.
        var reset_start_offset = match_report_read(
            request_payload,
            "reset_start_offset",
            true
        );
        var initial_offset_ms = clamp(
            match_report_read(request_payload, "initial_offset_ms", 0),
            -320,
            320
        );
        var initial_offset_auto_ms = clamp(
            match_report_read(
                request_payload,
                "initial_offset_auto_ms",
                initial_offset_ms
            ),
            -320,
            320
        );
        var initial_offset_music_ms = clamp(
            match_report_read(
                request_payload,
                "initial_offset_music_ms",
                initial_offset_ms
            ),
            -320,
            320
        );
        var fixture_can_persist =
            validation_context.context_persistence_eligible;
        if (reset_start_offset) {
            global.offset_auto = initial_offset_auto_ms;
            global.offset_auto_musica = initial_offset_music_ms;
            // Um caso sem a cadeia declarada completa precisa nascer realmente
            // session-only: a fixture nao pode criar a chave que pretende proibir.
            if (fixture_can_persist) {
                calibration_register_chart_offset(
                    validation_chart_id,
                    initial_offset_auto_ms,
                    initial_offset_music_ms
                );
                // O baseline do rollback inclui tanto os campos genericos quanto
                // o par por chart; ambos precisam nascer assimetricos para que
                // uma restauracao que os colapse nao consiga passar no oraculo.
                options_save_settings();
            }
        }
        // Este snapshot ocorre depois da preparacao da fixture e antes do
        // produto. Assim rollback/session-only nao podem ser mascarados pela
        // restauracao binaria executada no fim do harness.
        global.matrix_debug_auto_validation_persistence_baseline =
            matrix_debug_tools_read_auto_persistence_snapshot(
                validation_chart_id
            );
        global.chart_file = validation_chart_paths.default_chart_path;
        global.chart_mode = false;
        global.debug_info_enabled = false;
        global.human_bot_enabled = false;
        global.match_report_enabled = false;
        global.experiment_enabled = false;
        global.experiment_log_enabled = true;
        request_payload.enabled = true;
        request_payload.bias_ms = validation_bias_ms;
        request_payload.case_id = string(
            match_report_read(request_payload, "case_id", "known_bias")
        );
        request_payload.expected_outcome = string(
            match_report_read(request_payload, "expected_outcome", "persist")
        );
        request_payload.expected_correction_ms = match_report_read(
            request_payload,
            "expected_correction_ms",
            validation_bias_ms
        );
        global.matrix_debug_auto_validation_driver = request_payload;
        options_apply_calibration_method_flags("auto");
        room_goto(rm_music);
        return true;
    }

    matrix_debug_tools_run_options_checks(result);
    matrix_debug_tools_run_reset_checks(result);
    matrix_debug_tools_run_profile_auto_calibration_gate_checks(result);
    matrix_debug_tools_run_live_checkpoint_profile_checks(result);
    matrix_debug_tools_run_chart_integrity_checks(result);
    matrix_debug_tools_run_report_checks(result);
    matrix_debug_tools_run_fix_offset_checks(result);
    matrix_debug_tools_run_intervention_counter_checks(result);
    matrix_debug_tools_run_option_action_button_binding_checks(result);
    matrix_debug_tools_run_human_bot_runtime_checks(result);
    matrix_debug_tools_run_audio_session_checks(result);
    matrix_debug_tools_run_hit_sound_default_checks(result);

    result.completed_at = date_datetime_string(date_current_datetime());
    result.stop_reason = result.passed ? "passed" : "failed";

    matrix_debug_tools_write_json("result.json", result);
    matrix_debug_tools_write_json("debug_manifest.json", {
        schema_version: 1,
        status: result.stop_reason,
        sequence: sequence_name,
        working_directory: working_directory,
        result_path: matrix_debug_tools_path("result.json"),
        log_path: matrix_debug_tools_path("matrix_debug_tools.log")
    });
    matrix_debug_tools_append_log("finished " + result.stop_reason);

    if (keep_open) {
        return false;
    }

    game_end();
    return true;
}

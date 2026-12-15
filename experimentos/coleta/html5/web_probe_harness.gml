/// @description Guard puro: a acao escolhe um ID, nunca fornece os parametros da fixture.
function web_probe_take_request(state, action) {
    if (!is_struct(state) || !is_struct(action) || state.running || state.finished ||
        match_report_read(action, "action", "") != "web_probe_start" ||
        match_report_read(action, "session_id", "") != state.session_id ||
        match_report_read(action, "screen_id", "") != state.screen_id ||
        !is_string(match_report_read(action, "case_id", undefined))) return undefined;
    for (var index = 0; index < array_length(state.cases); index++) {
        var definition = state.cases[index];
        if (definition.case_id != action.case_id) continue;
        var request = json_parse(json_stringify(definition, false));
        request.case_id = definition.case_id;
        request.run_id = state.session_id + "_" + definition.case_id;
        request.sequence = "gameplay_runtime_smoke";
        request.variant_enabled = true;
        request.prototype_revision = 3;
        request.truth_tolerance_ms = 25;
        request.reference_tolerance_ms = 15;
        return request;
    }
    return undefined;
}

/// @description Reutiliza os caminhos e o leitor HTML5 do logger, sem prefixar o bundle.
function web_probe_read_runtime_files() {
    var log_path = calibration_experiment_log_path();
    var ini_path = options_get_save_path();
    return {log_path: log_path, ini_path: ini_path,
        log: calibration_experiment_log_read_html5(log_path),
        ini: calibration_experiment_log_read_html5(ini_path)};
}

/// @description Schema tecnico separado do piloto; nao converte fixtures em participantes.
function web_probe_create_export(result, log_text, ini_text, build_identity) {
    return {schema_version: "transition-html5-probe/1", protocol: "transition_probe_html5_v1",
        algorithm_id: "model_v8_transition_probe_v3", platform_boundary: "html5_technical_transition_v1",
        is_html5: os_browser != browser_not_a_browser, os_browser: os_browser,
        not_human_data: true, build_identity: build_identity,
        result: result, experiment_log_jsonl: log_text, settings_ini: ini_text};
}

/// @description Entrada exclusiva do clone QA; nenhuma configuracao pessoal e importada.
function web_probe_bootstrap() {
    if (os_browser == browser_not_a_browser) return false;
    if (variable_global_exists("web_probe_state")) return true;
    var definitions = json_parse(matrix_debug_tools_read_text(working_directory + "web_probe/cases.json"));
    var prior_text = matrix_debug_tools_read_text(working_directory + "debug_logs/web_probe_last_result.json");
    var prior = is_string(prior_text) && string_length(prior_text) > 2 ? json_parse(prior_text) : {};
    var previous_files = web_probe_read_runtime_files();
    var previous_ini = previous_files.ini.text;
    global.web_probe_state = {
        session_id: "web_probe_" + string(rr_web_random_seed()), screen_id: "web-probe-ready",
        cases: definitions, running: false, finished: false, build_identity: {},
        started_us: 0, hidden_steps: 0, observed_steps: 0,
        prior: prior, previous_ini: is_string(previous_ini) ? previous_ini : ""
    };
    options_apply_default_settings_to_globals();
    options_ensure_globals();
    options_apply_audio_settings();
    instance_create_depth(0, 0, 0, obj_research_manager);
    rr_web_show_screen(json_stringify({schema_version: 1, screen: "qa_probe",
        screen_id: global.web_probe_state.screen_id, session_id: global.web_probe_state.session_id,
        title: "Verificacao HTML5", message: "Clone de QA. Inputs injetados; sem dados de participantes.",
        qa_phase: "ready", qa_cases: definitions, qa_previous: prior,
        qa_previous_ini: global.web_probe_state.previous_ini}, false));
    return true;
}

/// @description Durante inputs, consulta apenas uma mascara escalar; JSON fica nas fronteiras.
function web_probe_step() {
    var state = global.web_probe_state;
    if (state.finished) return;
    if (state.running) {
        var signal = rr_web_signal_state();
        state.observed_steps += 1;
        if ((signal & 1) != 0) state.hidden_steps += 1;
        if ((signal & 2) != 0) web_probe_failure("operator_aborted");
        else if (get_timer() - state.started_us > 120000000) web_probe_failure("technical_timeout_120s");
        return;
    }
    var action_text = rr_web_poll_action();
    if (!is_string(action_text) || string_length(action_text) == 0) return;
    var action = json_parse(action_text);
    var request = web_probe_take_request(state, action);
    if (is_undefined(request)) return;
    state.build_identity = match_report_read(action, "build_identity", {});
    // Somente o sandbox nominal deste clone/origem e reiniciado antes do caso.
    var ini_path = options_get_save_path();
    if (file_exists(ini_path)) file_delete(ini_path);
    matrix_debug_tools_write_text(calibration_experiment_log_path(), "");
    matrix_debug_tools_write_text(matrix_debug_tools_path("matrix_debug_tools.log"), "");
    options_apply_default_settings_to_globals();
    options_ensure_globals();
    matrix_debug_tools_write_json("debug_request.json", request);
    var readback = matrix_debug_tools_read_text(matrix_debug_tools_path("debug_request.json"));
    if (!is_string(readback) || string_length(readback) == 0) {
        web_probe_failure("request_write_not_read_back"); return;
    }
    var copied = json_parse(readback);
    if (copied.run_id != request.run_id || copied.case_id != request.case_id) {
        web_probe_failure("request_identity_not_read_back"); return;
    }
    state.running = true;
    state.started_us = get_timer();
    rr_web_show_screen(json_stringify({schema_version: 1, screen: "playing",
        screen_id: "web-probe-running", session_id: state.session_id,
        title: request.case_id, message: "Execucao tecnica", key_codes: [68, 70, 74, 75]}, false));
    if (!scr_matrix_debug_tools_bootstrap()) web_probe_failure("native_harness_did_not_boot");
}

/// @description Fecha o caso fora da janela medida e usa o Blob/download real da ponte.
function web_probe_finish(result) {
    var state = global.web_probe_state;
    state.running = false;
    state.finished = true;
    var runtime_files = web_probe_read_runtime_files();
    var packet = web_probe_create_export(result, runtime_files.log.text, runtime_files.ini.text, state.build_identity);
    packet.file_readback = {working_directory: working_directory,
        log_path: runtime_files.log_path, ini_path: runtime_files.ini_path,
        log_success: runtime_files.log.success, ini_success: runtime_files.ini.success,
        log_chars: string_length(runtime_files.log.text), ini_chars: string_length(runtime_files.ini.text)};
    packet.export_integrity = runtime_files.log.success && runtime_files.ini.success &&
        string_length(runtime_files.log.text) > 0 && string_length(runtime_files.ini.text) > 0
        ? "prepared_with_raw_text" : "incomplete_raw_text";
    packet.browser_step_signals = {hidden_steps: state.hidden_steps, observed_steps: state.observed_steps};
    packet.previous_settings_before_run = state.previous_ini;
    packet.active_chart_source_sha256 = global.transition_probe_config.source_chart_sha256;
    var filename = global.transition_probe_config.case_id + "_" + state.session_id + ".json";
    matrix_debug_tools_write_json("web_probe_last_result.json", {case_id: global.transition_probe_config.case_id,
        run_id: global.transition_probe_config.run_id, final_pair: match_report_read(result.context, "transition_probe_final_pair", {}),
        full_chart_completed: match_report_read(result, "full_chart_completed", false)});
    rr_web_show_screen(json_stringify({schema_version: 1, screen: "qa_probe",
        screen_id: "web-probe-finished", session_id: state.session_id,
        title: "Execucao encerrada", message: "Resultado tecnico. O arquivo precisa passar pelo auditor externo.",
        qa_phase: "finished", qa_result: {case_id: global.transition_probe_config.case_id,
            full_chart_completed: match_report_read(result, "full_chart_completed", false),
            diagnostic_failure: match_report_read(result, "diagnostic_failure", ""),
            final_pair: match_report_read(result.context, "transition_probe_final_pair", {}),
            auto_calibration: result.context.auto_calibration, export_integrity: packet.export_integrity,
            browser_step_signals: packet.browser_step_signals}}, false));
    rr_web_set_export(json_stringify(packet, false), filename);
    room_goto(rm_comeco);
}

/// @description Falha de infraestrutura nao vira evidencia aprovada.
function web_probe_failure(reason) {
    global.matrix_debug_gameplay_smoke = false;
    global.matrix_debug_auto_validation_driver = {enabled: false};
    if (!variable_global_exists("transition_probe_config")) {
        global.transition_probe_config = {case_id: "failed_before_start", run_id: global.web_probe_state.session_id,
            source_chart_sha256: ""};
    }
    web_probe_finish({diagnostic_failure: reason, not_human_data: true, full_chart_completed: false,
        context: {auto_calibration: {result_saved: false}}, spawns: []});
}

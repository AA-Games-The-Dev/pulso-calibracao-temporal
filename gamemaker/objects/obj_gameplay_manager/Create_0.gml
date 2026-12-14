/// @description Configura a sessao principal de gameplay.

global.gameplay_manager = id;

// Estado global e caminhos padrao usados pelo runtime.
options_ensure_globals();
options_apply_audio_settings();

var chart_paths = rhythm_get_default_chart_paths();
default_chart_path = chart_paths.default_chart_path;
default_custom_path = chart_paths.default_custom_path;

if (!variable_global_exists("chart_file") || is_undefined(global.chart_file) || string_length(string(global.chart_file)) <= 0) {
    global.chart_file = default_chart_path;
}

if (!variable_global_exists("chart_save_path") || is_undefined(global.chart_save_path) || string_length(string(global.chart_save_path)) <= 0) {
    global.chart_save_path = default_custom_path;
}

chart_file = global.chart_file;
chart_save_path = global.chart_save_path;

// Offsets persistidos e contratos legados mantidos.
offset_user = variable_global_exists("player_offset") ? global.player_offset : offset_user;
global.player_offset = offset_user;

var offset_defaults = calibration_get_offset_config_defaults();
offset_global_jogador = variable_global_exists("offset_global_jogador") ? global.offset_global_jogador : offset_defaults.offset_global_jogador;
offset_perfil = variable_global_exists("offset_perfil") ? global.offset_perfil : offset_defaults.offset_perfil;
offset_auto = variable_global_exists("offset_auto") ? global.offset_auto : offset_defaults.offset_auto_musica;
offset_auto_musica = variable_global_exists("offset_auto_musica") ? global.offset_auto_musica : offset_auto;

global.offset_global_jogador = offset_global_jogador;
global.offset_perfil = offset_perfil;
global.offset_auto = offset_auto;
global.offset_auto_musica = offset_auto_musica;

// A identidade fica congelada para chart, holdout, logs e persistencia usarem
// exatamente o mesmo contexto durante toda a partida.
calibration_context_snapshot = calibration_get_context_identity_snapshot();
chart_id = calibration_get_chart_id(
    chart_file,
    calibration_context_snapshot.calibration_context_contract_id
);
global.current_chart_id = chart_id;
calibration_has_declared_device_context =
    calibration_context_snapshot.context_has_declared_device_id;
calibration_has_declared_presentation_context =
    calibration_context_snapshot.context_has_declared_presentation_id;
calibration_context_persistence_eligible =
    calibration_context_snapshot.context_persistence_eligible;
// A flag protege qualquer salvamento indireto (relatorio, opcoes ou menu):
// se qualquer identidade obrigatoria faltar, apenas a memoria recebe o Auto.
global.auto_offset_persistence_allowed =
    calibration_context_persistence_eligible;

// Saida e apresentacao sao declaracoes, nao verificacao do hardware ativo. Sem
// o par completo, um offset antigo nao pode ser atribuido a esta cadeia.
var chart_offsets = calibration_context_persistence_eligible
    ? calibration_load_chart_offsets(chart_id, 0, 0)
    : calibration_load_session_offset(chart_id);
session_offset_reused =
    !calibration_context_persistence_eligible &&
    match_report_read(chart_offsets, "found", false);
offset_auto = chart_offsets.offset_auto;
offset_auto_musica = chart_offsets.offset_auto_musica;
global.offset_auto = offset_auto;
global.offset_auto_musica = offset_auto_musica;

// Configuracoes compartilhadas do runtime. O limite absoluto de um Step usa
// a maior janela de julgamento: acima dela, um input pode atravessar todo o
// intervalo observavel sem que mediana ou taxa de hitches revelem o evento.
judgement_config = judgement_create_config(30, 80, 140, 200);
session_config = {
    score_fade_speed: 0.04,
    fail_fade_duration: 45,
    fail_stop_delay: 60,
    fail_pitch_target: 0.5,
    // Padrao cientifico: coletar passivamente para nao mover a ancora temporal no meio da musica.
    auto_calibration_apply_live: false,
    // Evita cauda ociosa quando o chart termina muito antes do arquivo de audio.
    completion_tail_ms: 1500,
    // As ultimas notas ficam congeladas para avaliacao e nunca alimentam o estimador.
    holdout_note_count: 16,
    holdout_min_numeric_samples: 8,
    holdout_min_numeric_samples_per_lane: 2,
    holdout_temporal_block_count: 4,
    holdout_min_numeric_samples_per_block: 2,
    // Regra de engenharia conservadora para autorizar persistencia.
    // Estes limites devem ser pre-registrados novamente depois do piloto humano.
    holdout_gate_max_abs_median_ms: 25,
    holdout_gate_max_robust_sigma_ms: 35,
    holdout_gate_max_miss_rate_percent: 25,
    holdout_gate_min_pg_rate_percent: 75,
    holdout_gate_max_lane_abs_median_ms: 35,
    holdout_gate_max_block_abs_median_ms: 35,
    holdout_gate_max_block_median_span_ms: 40,
    holdout_gate_min_pg_wilson_lower_percent: 50,
    holdout_gate_max_miss_wilson_upper_percent: 50,
    holdout_gate_hitch_ratio_threshold: 2.5,
    holdout_gate_max_hitch_rate_percent: 10,
    holdout_gate_max_median_frame_ratio: 1.5,
    holdout_gate_max_single_step_ms: judgement_config.miss_window_ms,
    holdout_candidate_snapshot_tolerance_ms: 0.5,
    // A fronteira precisa deixar a ultima nota de aquisicao expirar antes do spawn do holdout.
    note_miss_timeout_ms: 350,
    // A nota logica deve existir durante toda a janela ampla, incluindo uma
    // margem de Step para o polling discreto do input.
    auto_preflight_step_margin_multiplier: 1,
    // Durante a aquisicao grossa, erros observados continuam no score/log,
    // mas nao podem encerrar a partida antes de existir uma correcao utilizavel.
    auto_acquisition_life_floor: 0.25,
    // Um offset carregado que produz varias tentativas inequivocamente fora da
    // janela e colocado em quarentena somente na sessao e reaprendido do zero.
    loaded_offset_revalidation_success_count: 6,
    loaded_offset_revalidation_failure_count: 4,
    loaded_offset_revalidation_min_sign_agreement: 0.75,
    // Perfis globais sem jogador/dispositivo/chart identificados nao podem ser reutilizados.
    enable_legacy_unfingerprinted_profiles: false
};

song_state = audio_session_create(snd_song);

song_time = 0;
global.song_time = 0;
// Charts legados podem nao trazer lane_count; nesses casos usamos 4 lanes como contrato padrao.
default_lane_count = 4;
chart_bpm = max(1, (variable_global_exists("chart_bpm") ? global.chart_bpm : 120));
global.lane_count = default_lane_count;

map = [];
var chart_data = load_chart_from_json(chart_file);
chart_contract_errors = [];
var maximum_supported_lane_count = array_length(rhythm_get_lane_keys());

if (is_struct(chart_data)) {
    if (is_array(chart_data.notes)) {
        map = chart_data.notes;
    }

    if (!is_undefined(chart_data.note_speed)) {
        if (is_real(chart_data.note_speed)) {
            note_speed = chart_data.note_speed;
        } else {
            array_push(chart_contract_errors, "note_speed_nao_numerico");
        }
    }

    if (!is_undefined(chart_data.receptor_y)) {
        if (is_real(chart_data.receptor_y)) {
            receptor_y = chart_data.receptor_y;
        } else {
            array_push(chart_contract_errors, "receptor_y_nao_numerico");
        }
    }

    if (!is_undefined(chart_data.nota_inicio)) {
        if (is_real(chart_data.nota_inicio)) {
            nota_inicio = chart_data.nota_inicio;
        } else {
            array_push(chart_contract_errors, "nota_inicio_nao_numerico");
        }
    }

    if (!is_undefined(chart_data.bpm)) {
        if (is_real(chart_data.bpm)) {
            chart_bpm = chart_data.bpm;
        } else {
            array_push(chart_contract_errors, "bpm_nao_numerico");
        }
    }

    if (!is_undefined(chart_data.lane_count)) {
        if (
            is_real(chart_data.lane_count) &&
            chart_data.lane_count == floor(chart_data.lane_count) &&
            chart_data.lane_count >= 1 &&
            chart_data.lane_count <= maximum_supported_lane_count
        ) {
            global.lane_count = chart_data.lane_count;
        } else {
            global.lane_count = default_lane_count;
            array_push(chart_contract_errors, "lane_count_invalido_ou_nao_suportado");
        }
    } else {
        global.lane_count = default_lane_count;
    }

    if (chart_data.invalid_note_shape_count > 0) {
        array_push(chart_contract_errors, "notas_com_formato_invalido");
    }
    if (!chart_data.notes_were_monotonic) {
        array_push(chart_contract_errors, "notas_fora_de_ordem_temporal");
    }
} else {
    global.lane_count = default_lane_count;
    array_push(chart_contract_errors, "chart_ausente_ou_json_invalido");
    show_debug_message("[gameplay] Falha ao carregar chart, usando mapa vazio: " + string(chart_file));
}
// O gameplay aceita 1--4 lanes, mas o estimador validado neste prototipo usa
// quotas e holdout especificamente definidos para quatro lanes.
auto_required_lane_count = 4;
auto_lane_contract_valid = global.lane_count == auto_required_lane_count;

if (!is_real(note_speed) || note_speed <= 0) {
    array_push(chart_contract_errors, "note_speed_invalido");
}
if (
    !is_real(receptor_y) ||
    !is_real(nota_inicio) ||
    receptor_y <= nota_inicio
) {
    array_push(chart_contract_errors, "trajetoria_visual_invalida");
}
if (!is_real(chart_bpm) || chart_bpm <= 0) {
    array_push(chart_contract_errors, "bpm_invalido");
}

// Estes contadores alimentam metodos chamados depois do Create, portanto
// precisam pertencer a instancia em vez de ficar presos ao escopo local.
chart_duplicate_lane_onset_count = 0;
chart_invalid_lane_count = 0;
chart_invalid_time_count = 0;
chart_note_past_audio_count = 0;
chart_invalid_note_shape_count = is_struct(chart_data)
    ? chart_data.invalid_note_shape_count
    : 0;
var chart_onset_tolerance_ms = calibration_get_density_config().onset_merge_tolerance_ms;
chart_latest_safe_time_ms = max(
    0,
    song_state.length_ms -
    calibration_get_milestone_config().max_total_offset_ms -
    session_config.note_miss_timeout_ms
);
for (var contract_note_i = 0; contract_note_i < array_length(map); contract_note_i++) {
    var contract_note = map[contract_note_i];
    if (!is_array(contract_note) || array_length(contract_note) < 2) {
        continue;
    }

    if (!is_real(contract_note[0]) || contract_note[0] < 0) {
        chart_invalid_time_count += 1;
    } else if (song_state.length_ms > 0 && contract_note[0] > chart_latest_safe_time_ms) {
        chart_note_past_audio_count += 1;
    }

    if (
        !is_real(contract_note[1]) ||
        contract_note[1] != floor(contract_note[1]) ||
        contract_note[1] < 0 ||
        contract_note[1] >= global.lane_count
    ) {
        chart_invalid_lane_count += 1;
    }

    for (var duplicate_i = contract_note_i - 1; duplicate_i >= 0; duplicate_i--) {
        var previous_contract_note = map[duplicate_i];
        if (contract_note[0] - previous_contract_note[0] > chart_onset_tolerance_ms) {
            break;
        }
        if (
            abs(contract_note[0] - previous_contract_note[0]) <= chart_onset_tolerance_ms &&
            contract_note[1] == previous_contract_note[1]
        ) {
            chart_duplicate_lane_onset_count += 1;
            break;
        }
    }
}
if (array_length(map) <= 0) {
    array_push(chart_contract_errors, "chart_sem_notas");
}
if (chart_invalid_time_count > 0) {
    array_push(chart_contract_errors, "tempos_de_nota_invalidos");
}
if (chart_note_past_audio_count > 0) {
    array_push(chart_contract_errors, "notas_fora_da_duracao_segura_do_audio");
}
if (chart_invalid_lane_count > 0) {
    array_push(chart_contract_errors, "lanes_de_nota_invalidas");
}
if (chart_duplicate_lane_onset_count > 0) {
    array_push(chart_contract_errors, "notas_duplicadas_na_mesma_lane_e_onset");
}
chart_contract_valid = array_length(chart_contract_errors) == 0;

global.chart_bpm = chart_bpm;
total_notes = array_length(map);
holdout_note_count = min(session_config.holdout_note_count, total_notes);
holdout_start_note_index = max(0, total_notes - holdout_note_count);
// Precisa ser estado da instancia: process_lane_input roda depois, no Step.
holdout_onset_tolerance_ms = calibration_get_density_config().onset_merge_tolerance_ms;
while (
    holdout_start_note_index > 0 &&
    holdout_start_note_index < total_notes &&
    abs(map[holdout_start_note_index][0] - map[holdout_start_note_index - 1][0]) <= holdout_onset_tolerance_ms
) {
    holdout_start_note_index -= 1;
}
holdout_note_count = total_notes - holdout_start_note_index;
holdout_onset_count = 0;
holdout_potential_numeric_samples_by_lane = array_create(
    global.lane_count,
    0
);
holdout_potential_numeric_samples_by_block = array_create(
    session_config.holdout_temporal_block_count,
    0
);
holdout_onset_times = [];
var last_holdout_onset_time = -1000000000;
for (var holdout_onset_i = holdout_start_note_index; holdout_onset_i < total_notes; holdout_onset_i++) {
    var holdout_potential_lane = map[holdout_onset_i][1];
    if (
        is_real(holdout_potential_lane) &&
        holdout_potential_lane == floor(holdout_potential_lane) &&
        holdout_potential_lane >= 0 &&
        holdout_potential_lane < global.lane_count
    ) {
        holdout_potential_numeric_samples_by_lane[
            holdout_potential_lane
        ] += 1;
    }

    if (map[holdout_onset_i][0] - last_holdout_onset_time > holdout_onset_tolerance_ms) {
        holdout_onset_count += 1;
        last_holdout_onset_time = map[holdout_onset_i][0];
        array_push(holdout_onset_times, last_holdout_onset_time);
    }
}
for (
    var holdout_block_onset_i = 0;
    holdout_block_onset_i < array_length(holdout_onset_times);
    holdout_block_onset_i++
) {
    var holdout_potential_block = clamp(
        floor(
            (holdout_block_onset_i *
                session_config.holdout_temporal_block_count) /
                max(1, holdout_onset_count)
        ),
        0,
        session_config.holdout_temporal_block_count - 1
    );
    holdout_potential_numeric_samples_by_block[
        holdout_potential_block
    ] += 1;
}
var holdout_spawn_lead_ms = (receptor_y - nota_inicio) / max(1, note_speed) * 1000;
auto_preflight_target_step_duration_ms =
    game_get_speed(gamespeed_microseconds) / 1000;
auto_preflight_required_spawn_lead_ms =
    calibration_get_milestone_config().acquisition_window_ms +
    (
        auto_preflight_target_step_duration_ms *
        session_config.auto_preflight_step_margin_multiplier
    );
auto_preflight_spawn_lead_valid =
    holdout_spawn_lead_ms >= auto_preflight_required_spawn_lead_ms;
holdout_lane_potential_valid = true;
for (
    var holdout_lane_quota_i = 0;
    holdout_lane_quota_i <
        array_length(holdout_potential_numeric_samples_by_lane);
    holdout_lane_quota_i++
) {
    if (
        holdout_potential_numeric_samples_by_lane[holdout_lane_quota_i] <
        session_config.holdout_min_numeric_samples_per_lane
    ) {
        holdout_lane_potential_valid = false;
    }
}
holdout_block_potential_valid = true;
for (
    var holdout_block_quota_i = 0;
    holdout_block_quota_i <
        array_length(holdout_potential_numeric_samples_by_block);
    holdout_block_quota_i++
) {
    if (
        holdout_potential_numeric_samples_by_block[holdout_block_quota_i] <
        session_config.holdout_min_numeric_samples_per_block
    ) {
        holdout_block_potential_valid = false;
    }
}
holdout_boundary_gap_ms = (
    holdout_start_note_index > 0 &&
    holdout_start_note_index < total_notes
)
    ? map[holdout_start_note_index][0] - map[holdout_start_note_index - 1][0]
    : 0;
holdout_boundary_required_gap_ms = session_config.note_miss_timeout_ms + holdout_spawn_lead_ms;
holdout_boundary_valid =
    holdout_note_count > 0 &&
    holdout_start_note_index > 0 &&
    holdout_boundary_gap_ms >= holdout_boundary_required_gap_ms;
calibration_acquisition_map = [];
for (var acquisition_i = 0; acquisition_i < holdout_start_note_index; acquisition_i++) {
    array_push(calibration_acquisition_map, map[acquisition_i]);
}
last_chart_time_ms = 0;
for (var map_i = 0; map_i < total_notes; map_i++) {
    if (is_array(map[map_i]) && array_length(map[map_i]) >= 1) {
        last_chart_time_ms = max(last_chart_time_ms, map[map_i][0]);
    }
}
judgement_state = judgement_create_state(judgement_config, total_notes);

profile_config = scr_profiles_get_config();
profile_monitor_config = calibration_get_profile_monitor_config();
profile_monitor_enabled = variable_global_exists("profile_monitor_enabled") ? global.profile_monitor_enabled : profile_monitor_config.enabled;
global.profile_monitor_enabled = profile_monitor_enabled;
profile_learning_state = scr_profiles_create_learning_state(profile_config);
profile_observation_state = calibration_profile_observation_create_state(profile_monitor_config.sample_window);
profiles_ensure_global();
calibration_method = options_get_calibration_method();

// Coletas experimentais usam configuracao travada: HUD e bot nao podem revelar/contaminar a condicao.
experiment_mode_active = variable_global_exists("experiment_enabled") && global.experiment_enabled;
experiment_locked_calibration_method = calibration_method;
experiment_debug_was_requested = variable_global_exists("debug_info_enabled") && global.debug_info_enabled;
experiment_bot_was_requested = variable_global_exists("human_bot_enabled") && global.human_bot_enabled;
if (experiment_mode_active) {
    global.debug_info_enabled = false;
    global.human_bot_enabled = false;
    global.match_report_enabled = true;
    global.experiment_log_enabled = true;
}
experiment_preflight = calibration_experiment_validate_preflight(
    calibration_method,
    chart_id,
    chart_file,
    experiment_debug_was_requested,
    experiment_bot_was_requested
);
experiment_preflight.chart_contract_valid = chart_contract_valid;
experiment_preflight.chart_contract_errors = chart_contract_errors;
experiment_preflight.invalid_note_shape_count = is_struct(chart_data)
    ? chart_invalid_note_shape_count
    : 0;
experiment_preflight.invalid_lane_count = chart_invalid_lane_count;
experiment_preflight.invalid_time_count = chart_invalid_time_count;
experiment_preflight.note_past_audio_count = chart_note_past_audio_count;
experiment_preflight.duplicate_lane_onset_count = chart_duplicate_lane_onset_count;
if (!chart_contract_valid) {
    for (var chart_error_i = 0; chart_error_i < array_length(chart_contract_errors); chart_error_i++) {
        array_push(
            experiment_preflight.errors,
            "chart_contract:" + chart_contract_errors[chart_error_i]
        );
    }
}
experiment_run_blocked = experiment_mode_active && !experiment_preflight.passed;

calibration_density_context = calibration_create_density_context(
    calibration_acquisition_map,
    holdout_spawn_lead_ms,
    map,
    global.lane_count
);
if (experiment_mode_active && calibration_method == "auto") {
    var expected_bias_ms = is_undefined(experiment_preflight.expected_debug_audio_late_ms)
        ? undefined
        : real(experiment_preflight.expected_debug_audio_late_ms);
    var initial_effective_auto_offset_ms = offset_auto_musica;
    var required_correction_ms = is_undefined(expected_bias_ms)
        ? undefined
        : abs(expected_bias_ms - initial_effective_auto_offset_ms);
    experiment_preflight.initial_effective_auto_offset_ms = initial_effective_auto_offset_ms;
    experiment_preflight.required_correction_ms = required_correction_ms;
    experiment_preflight.chart_supported_max_offset_ms = calibration_density_context.supported_max_offset_ms;
    experiment_preflight.acquisition_window_ms = calibration_get_milestone_config().acquisition_window_ms;

    if (!calibration_density_context.auto_viable_full_range) {
        array_push(experiment_preflight.errors, "chart_sem_capacidade_para_faixa_declarada_auto");
    } else if (
        !is_undefined(required_correction_ms) &&
        required_correction_ms >
        calibration_density_context.supported_max_offset_ms
    ) {
        array_push(experiment_preflight.errors, "correcao_inicial_excede_capacidade_do_chart");
    } else if (
        !is_undefined(required_correction_ms) &&
        required_correction_ms > calibration_get_milestone_config().acquisition_window_ms
    ) {
        array_push(experiment_preflight.errors, "correcao_inicial_excede_janela_de_aquisicao");
    }
    experiment_preflight.passed = array_length(experiment_preflight.errors) == 0;
}
experiment_preflight.holdout_boundary_gap_ms = holdout_boundary_gap_ms;
experiment_preflight.holdout_boundary_required_gap_ms = holdout_boundary_required_gap_ms;
experiment_preflight.holdout_boundary_valid = holdout_boundary_valid;
experiment_preflight.holdout_note_count = holdout_note_count;
experiment_preflight.holdout_onset_count = holdout_onset_count;
experiment_preflight.holdout_min_numeric_samples = session_config.holdout_min_numeric_samples;
experiment_preflight.holdout_min_numeric_samples_per_lane =
    session_config.holdout_min_numeric_samples_per_lane;
experiment_preflight.holdout_potential_numeric_samples_by_lane =
    holdout_potential_numeric_samples_by_lane;
experiment_preflight.holdout_lane_potential_valid =
    holdout_lane_potential_valid;
experiment_preflight.holdout_temporal_block_count =
    session_config.holdout_temporal_block_count;
experiment_preflight.holdout_min_numeric_samples_per_block =
    session_config.holdout_min_numeric_samples_per_block;
experiment_preflight.holdout_potential_numeric_samples_by_block =
    holdout_potential_numeric_samples_by_block;
experiment_preflight.holdout_block_potential_valid =
    holdout_block_potential_valid;
experiment_preflight.auto_spawn_lead_ms = holdout_spawn_lead_ms;
experiment_preflight.auto_required_spawn_lead_ms =
    auto_preflight_required_spawn_lead_ms;
experiment_preflight.auto_target_step_duration_ms =
    auto_preflight_target_step_duration_ms;
experiment_preflight.auto_spawn_lead_valid =
    auto_preflight_spawn_lead_valid;
experiment_preflight.auto_required_lane_count = auto_required_lane_count;
experiment_preflight.auto_lane_contract_valid = auto_lane_contract_valid;
if (
    experiment_mode_active &&
    calibration_method == "auto" &&
    !auto_lane_contract_valid
) {
    array_push(
        experiment_preflight.errors,
        "auto_requer_chart_de_quatro_lanes"
    );
}
if (experiment_mode_active && !holdout_boundary_valid) {
    array_push(experiment_preflight.errors, "fronteira_holdout_sem_intervalo_suficiente");
}
if (
    experiment_mode_active &&
    calibration_method == "auto" &&
    holdout_onset_count < session_config.holdout_min_numeric_samples
) {
    array_push(experiment_preflight.errors, "holdout_com_onsets_independentes_insuficientes");
}
if (
    experiment_mode_active &&
    calibration_method == "auto" &&
    !holdout_lane_potential_valid
) {
    array_push(
        experiment_preflight.errors,
        "holdout_sem_quota_potencial_por_lane"
    );
}
if (
    experiment_mode_active &&
    calibration_method == "auto" &&
    !holdout_block_potential_valid
) {
    array_push(
        experiment_preflight.errors,
        "holdout_sem_quota_potencial_por_bloco"
    );
}
if (
    experiment_mode_active &&
    calibration_method == "auto" &&
    !auto_preflight_spawn_lead_valid
) {
    array_push(
        experiment_preflight.errors,
        "spawn_lead_insuficiente_para_janela_auto"
    );
}
experiment_preflight.passed = array_length(experiment_preflight.errors) == 0;
experiment_run_blocked = experiment_mode_active && !experiment_preflight.passed;
runtime_run_blocked = !chart_contract_valid || experiment_run_blocked;
calibration_state = calibration_reset_state(chart_id, offset_auto_musica);
calibration_state.density_context = calibration_density_context;
calibration_state.preflight_passed =
    chart_contract_valid &&
    auto_lane_contract_valid &&
    calibration_density_context.auto_viable_full_range &&
    holdout_boundary_valid &&
    holdout_onset_count >= session_config.holdout_min_numeric_samples &&
    holdout_lane_potential_valid &&
    holdout_block_potential_valid &&
    auto_preflight_spawn_lead_valid &&
    experiment_preflight.passed;
calibration_state.preflight_reason = "";
if (!chart_contract_valid) {
    calibration_state.preflight_reason = "chart_contract_invalido";
} else if (!auto_lane_contract_valid) {
    calibration_state.preflight_reason = "auto_requer_chart_de_quatro_lanes";
} else if (!calibration_density_context.auto_viable_full_range) {
    calibration_state.preflight_reason = "chart_sem_capacidade_segura_para_faixa_declarada";
} else if (!holdout_boundary_valid) {
    calibration_state.preflight_reason = "fronteira_holdout_sem_intervalo_suficiente";
} else if (holdout_onset_count < session_config.holdout_min_numeric_samples) {
    calibration_state.preflight_reason = "holdout_com_onsets_independentes_insuficientes";
} else if (!holdout_lane_potential_valid) {
    calibration_state.preflight_reason = "holdout_sem_quota_potencial_por_lane";
} else if (!holdout_block_potential_valid) {
    calibration_state.preflight_reason = "holdout_sem_quota_potencial_por_bloco";
} else if (!auto_preflight_spawn_lead_valid) {
    calibration_state.preflight_reason = "spawn_lead_insuficiente_para_janela_auto";
} else if (!experiment_preflight.passed) {
    calibration_state.preflight_reason = "manifesto_experimental_invalido";
}
if (!calibration_state.preflight_passed) {
    calibration_state.last_update_text =
        !calibration_density_context.auto_viable_full_range
        ? "Auto indisponivel neste chart: " +
            string(calibration_density_context.eligible_anchor_count) +
            "/" +
            string(calibration_density_context.full_range_required_anchor_count) +
            " ancoras seguras para a faixa declarada."
        : "Auto bloqueado pelo preflight: " +
            calibration_state.preflight_reason +
            ".";
}
global.current_calibration_state = calibration_state;
auto_calibration_enabled = variable_global_exists("auto_calibration_enabled") ? global.auto_calibration_enabled : true;
global.auto_calibration_enabled = auto_calibration_enabled;
options_apply_calibration_method_flags(calibration_method);
auto_calibration_enabled = global.auto_calibration_enabled;
loaded_offset_initial_ms = offset_auto_musica;
loaded_offset_revalidation_active =
    auto_calibration_enabled &&
    abs(loaded_offset_initial_ms) >
        calibration_get_milestone_config().zero_deadband_ms;
loaded_offset_revalidation_successes = 0;
loaded_offset_revalidation_failures = 0;
loaded_offset_revalidation_failure_diffs = [];
loaded_offset_revalidation_failure_sign_agreement = 0;
// Uma mesma onset vale no maximo uma vez, mesmo quando o chart possui acordes.
loaded_offset_revalidation_evidence_onset_times = [];
loaded_offset_quarantined = false;
loaded_offset_quarantine_reason = "";

var profile_anchor_offset = undefined;
var profile_anchor_distance = profile_config.match_threshold_ms;
if (auto_calibration_enabled && session_config.enable_legacy_unfingerprinted_profiles) {
    for (var profile_i = 0; profile_i < array_length(global.offset_profiles); profile_i++) {
        var known_profile = global.offset_profiles[profile_i];
        var profile_distance = abs(offset_perfil - known_profile.offset_ms);

        if (profile_distance <= profile_anchor_distance) {
            profile_anchor_offset = known_profile.offset_ms;
            profile_anchor_distance = profile_distance;
        }
    }
}

profile_monitor_state = calibration_profile_monitor_create(profile_anchor_offset, offset_perfil, profile_monitor_config);
profile_monitor_state.enabled =
    auto_calibration_enabled &&
    session_config.enable_legacy_unfingerprinted_profiles &&
    profile_monitor_enabled &&
    profile_monitor_state.enabled;
profile_match_applied =
    auto_calibration_enabled &&
    session_config.enable_legacy_unfingerprinted_profiles &&
    profile_monitor_state.has_profile;
calibration_state.started_with_profile = profile_match_applied;
if (!auto_calibration_enabled) {
    profile_monitor_state.persist_pending = false;
    profile_monitor_state.last_update_text = "Auto calibracao desligada: apenas observacao para relatorio.";
}
if (!session_config.enable_legacy_unfingerprinted_profiles) {
    profile_monitor_state.enabled = false;
    profile_monitor_state.persist_pending = false;
    profile_monitor_state.last_update_text = "Perfis globais desativados: contexto sem jogador/saida declarados.";
}
global.current_profile_monitor_state = profile_monitor_state;

if (auto_calibration_enabled && profile_monitor_state.has_profile) {
    show_debug_message("[perfil] Monitor observando perfil existente: " + string_format(profile_monitor_state.profile_offset, 0, 2) + " ms");
}

if (calibration_density_context.enabled) {
    show_debug_message(
        "[auto] Filtro de densidade ativo: ate " +
        string_format(calibration_density_context.active_max_density, 0, 2) +
        " eventos/s em janela de " +
        string_format(calibration_density_context.window_ms / 1000, 0, 1) +
        "s"
    );
}

fix_offset_state = calibration_create_fix_offset_state(calibration_get_fix_offset_config(8, 250));
fix_offset_state.enabled = variable_global_exists("fix_offset_mode_enabled") ? global.fix_offset_mode_enabled : false;
calibration_reset_fix_offset_state(fix_offset_state);
fix_offset_result_available = false;
fix_offset_result_applied = false;
fix_offset_average_diff = undefined;
fix_offset_preview_offset = offset_global_jogador;
fix_offset_status_text = "";

match_report_previous_fix_offset = match_report_get_last_fix_offset_snapshot();
match_report_current_id = "";
match_report_current_path = "";
match_report_written = false;
match_report_status_text = "";

debug_info_enabled = variable_global_exists("debug_info_enabled") ? global.debug_info_enabled : false;
auto_calibration_apply_live = variable_global_exists("auto_calibration_apply_live") ? global.auto_calibration_apply_live : session_config.auto_calibration_apply_live;
global.auto_calibration_apply_live = auto_calibration_apply_live;
human_bot_enabled = variable_global_exists("human_bot_enabled") ? global.human_bot_enabled : false;
global.human_bot_enabled = human_bot_enabled;
human_bot_state = human_bot_create_state(human_bot_get_config());
human_bot_set_enabled(human_bot_state, human_bot_enabled);
// Driver deterministico existe apenas para validacao interna de ponta a ponta.
// Ele usa o pipeline real, mas nunca entra nas metricas humanas nem em perfis.
validation_driver_config =
    variable_global_exists("matrix_debug_auto_validation_driver") &&
    is_struct(global.matrix_debug_auto_validation_driver)
    ? global.matrix_debug_auto_validation_driver
    : {};
validation_driver_enabled =
    is_struct(validation_driver_config) &&
    match_report_read(validation_driver_config, "enabled", false);
validation_driver_bias_ms = validation_driver_enabled
    ? match_report_read(validation_driver_config, "bias_ms", 0)
    : 0;
validation_driver_case_id = string(match_report_read(validation_driver_config, "case_id", "known_bias"));
validation_driver_run_id = string(match_report_read(validation_driver_config, "run_id", ""));
validation_driver_expected_outcome = string(match_report_read(validation_driver_config, "expected_outcome", "persist"));
validation_driver_expected_error = string(match_report_read(validation_driver_config, "expected_error", ""));
validation_driver_expected_errors_exact =
    is_array(
        match_report_read(
            validation_driver_config,
            "expected_errors_exact",
            []
        )
    )
    ? match_report_read(
        validation_driver_config,
        "expected_errors_exact",
        []
    )
    : [];
validation_driver_expected_correction_ms = match_report_read(
    validation_driver_config,
    "expected_correction_ms",
    validation_driver_bias_ms
);
validation_driver_truth_tolerance_ms = max(
    0,
    match_report_read(validation_driver_config, "truth_tolerance_ms", 25)
);
validation_driver_reference_tolerance_ms = max(
    0,
    match_report_read(validation_driver_config, "reference_tolerance_ms", 15)
);
validation_driver_drift_start_ms = match_report_read(validation_driver_config, "drift_start_ms", 0);
validation_driver_drift_end_ms = match_report_read(validation_driver_config, "drift_end_ms", 0);
validation_driver_holdout_shift_ms = match_report_read(validation_driver_config, "holdout_shift_ms", 0);
validation_driver_outlier_every_n = max(
    0,
    floor(match_report_read(validation_driver_config, "outlier_every_n", 0))
);
validation_driver_outlier_phase = max(
    0,
    floor(match_report_read(validation_driver_config, "outlier_phase", 0))
);
validation_driver_outlier_offset_ms = match_report_read(validation_driver_config, "outlier_offset_ms", 0);
validation_driver_outlier_alternating =
    match_report_read(validation_driver_config, "outlier_alternating", true);
validation_driver_outlier_apply_to_acquisition =
    match_report_read(
        validation_driver_config,
        "outlier_apply_to_acquisition",
        true
    );
validation_driver_outlier_apply_to_holdout =
    match_report_read(
        validation_driver_config,
        "outlier_apply_to_holdout",
        true
    );
validation_driver_acquisition_miss_every_n = max(
    0,
    floor(match_report_read(validation_driver_config, "acquisition_miss_every_n", 0))
);
validation_driver_acquisition_miss_phase = max(
    0,
    floor(match_report_read(validation_driver_config, "acquisition_miss_phase", 0))
);
validation_driver_holdout_miss_every_n = max(
    0,
    floor(match_report_read(validation_driver_config, "holdout_miss_every_n", 0))
);
validation_driver_holdout_miss_phase = max(
    0,
    floor(match_report_read(validation_driver_config, "holdout_miss_phase", 0))
);
validation_driver_force_persistence_verification_failure =
    match_report_read(validation_driver_config, "force_persistence_verification_failure", false);
validation_driver_expected_loaded_offset_quarantined =
    match_report_read(
        validation_driver_config,
        "expected_loaded_offset_quarantined",
        false
    );
validation_driver_expected_loaded_offset_revalidated =
    match_report_read(
        validation_driver_config,
        "expected_loaded_offset_revalidated",
        false
    );
validation_driver_restore_settings_at_end =
    match_report_read(validation_driver_config, "restore_settings_at_end", true);
validation_driver_jitter_pattern_ms =
    is_array(match_report_read(validation_driver_config, "jitter_pattern_ms", []))
    ? match_report_read(validation_driver_config, "jitter_pattern_ms", [])
    : [];
if (array_length(validation_driver_jitter_pattern_ms) <= 0) {
    validation_driver_jitter_pattern_ms = [0];
}
validation_driver_lane_bias_ms =
    is_array(match_report_read(validation_driver_config, "lane_bias_ms", []))
    ? match_report_read(validation_driver_config, "lane_bias_ms", [])
    : [];
validation_driver_holdout_lane_bias_ms =
    is_array(
        match_report_read(
            validation_driver_config,
            "holdout_lane_bias_ms",
            []
        )
    )
    ? match_report_read(
        validation_driver_config,
        "holdout_lane_bias_ms",
        []
    )
    : [];
validation_driver_fps_pattern =
    is_array(match_report_read(validation_driver_config, "fps_pattern", []))
    ? match_report_read(validation_driver_config, "fps_pattern", [])
    : [];
validation_driver_fps_change_every_notes = max(
    1,
    floor(match_report_read(validation_driver_config, "fps_change_every_notes", 8))
);
validation_driver_forced_holdout_hitch_ms = clamp(
    real(
        match_report_read(
            validation_driver_config,
            "forced_holdout_hitch_ms",
            0
        )
    ),
    0,
    // O harness precisa ultrapassar a janela de julgamento para provar o gate
    // de Step extremo, mas nunca injeta atraso suficiente para expirar a nota.
    session_config.note_miss_timeout_ms - 1
);
validation_driver_forced_holdout_hitch_frames = clamp(
    floor(
        match_report_read(
            validation_driver_config,
            "forced_holdout_hitch_frames",
            0
        )
    ),
    0,
    120
);
validation_driver_forced_holdout_hitches_applied = 0;
validation_driver_last_requested_fps = -1;
// `delta_time` descreve o intervalo encerrado; o denominador precisa ser a
// meta que vigorou nesse intervalo, antes de qualquer troca tecnica de FPS.
step_target_duration_us_for_delta = max(
    1,
    game_get_speed(gamespeed_microseconds)
);
validation_driver_attempt_count = 0;
validation_driver_holdout_attempt_count = 0;
validation_driver_handled_count = 0;
validation_driver_observed_count = 0;
validation_driver_unhandled_count = 0;
validation_driver_holdout_unhandled_count = 0;
validation_driver_revalidation_unhandled_count = 0;
validation_driver_post_revalidation_unhandled_count = 0;
validation_driver_association_mismatch_count = 0;
validation_driver_revalidation_mismatch_count = 0;
validation_driver_wrong_note_mismatch_count = 0;
validation_driver_revalidation_wrong_note_mismatch_count = 0;
validation_driver_association_guard_rejection_count = 0;
validation_driver_revalidation_guard_rejection_count = 0;
validation_driver_holdout_association_guard_rejection_count = 0;
validation_driver_planned_miss_count = 0;
validation_driver_next_note_index = 0;
validation_due_note_index = -1;
validation_due_note_id = noone;
validation_due_input_time_ms = 0;
validation_driver_active_diffs = [];
validation_driver_fixed_diffs = [];
validation_driver_scheduled_biases = [];
validation_driver_acquisition_fixed_diffs = [];
validation_driver_acquisition_scheduled_biases = [];
validation_driver_holdout_active_diffs = [];
validation_driver_holdout_fixed_diffs = [];
validation_driver_holdout_scheduled_biases = [];
validation_driver_holdout_recorded_onset_times = [];
validation_driver_fps_real_samples = [];
validation_driver_effective_fps_samples = [];
validation_driver_holdout_frame_ratios = [];
// A integridade do driver cobre a partida inteira. O holdout mantem sua serie
// propria porque e a fase que decide a persistencia do produto.
validation_driver_step_frame_ratios = [];
validation_driver_step_durations_ms = [];
validation_driver_maximum_step_duration_ms = 0;
validation_driver_maximum_input_event_lateness_ms = 0;
validation_driver_forced_hitch_pending_measurement = false;
validation_driver_forced_step_count = 0;
validation_driver_minimum_forced_step_duration_ms = undefined;
validation_driver_maximum_forced_step_duration_ms = undefined;
validation_driver_maximum_unforced_step_duration_ms = 0;
holdout_frame_ratios = [];
// O gate de estabilidade usa todos os Steps do holdout, inclusive os que
// terminam em timeout/Miss e os frames sem input.
holdout_step_frame_ratios = [];
holdout_step_durations_ms = [];
validation_driver_holdout_active_diffs_by_lane = [];
holdout_timing_error_samples_by_lane = [];
validation_driver_holdout_active_diffs_by_block = [];
holdout_timing_error_samples_by_block = [];
for (var validation_lane_i = 0; validation_lane_i < global.lane_count; validation_lane_i++) {
    array_push(validation_driver_holdout_active_diffs_by_lane, []);
    array_push(holdout_timing_error_samples_by_lane, []);
}
for (
    var validation_block_i = 0;
    validation_block_i < session_config.holdout_temporal_block_count;
    validation_block_i++
) {
    array_push(validation_driver_holdout_active_diffs_by_block, []);
    array_push(holdout_timing_error_samples_by_block, []);
}
validation_driver_holdout_judgement_counts = {
    Perfect: 0,
    Great: 0,
    Bad: 0,
    Miss: 0
};

/// @function validation_driver_get_scheduled_bias_for_values(note_index, lane, is_holdout)
/// @description Compoe a verdade sintetica mesmo se a instancia da nota ja expirou.
validation_driver_get_scheduled_bias_for_values = function(
    note_index_value,
    lane_value,
    note_is_holdout
) {
    var progress = total_notes > 1
        ? clamp(note_index_value / (total_notes - 1), 0, 1)
        : 0;
    var drift_ms =
        validation_driver_drift_start_ms +
        (validation_driver_drift_end_ms - validation_driver_drift_start_ms) * progress;
    var jitter_index = note_index_value mod array_length(validation_driver_jitter_pattern_ms);
    var jitter_ms = validation_driver_jitter_pattern_ms[jitter_index];
    var lane_ms =
        lane_value >= 0 &&
        lane_value < array_length(validation_driver_lane_bias_ms)
        ? validation_driver_lane_bias_ms[lane_value]
        : 0;
    var holdout_lane_ms =
        note_is_holdout &&
        lane_value >= 0 &&
        lane_value < array_length(validation_driver_holdout_lane_bias_ms)
        ? validation_driver_holdout_lane_bias_ms[lane_value]
        : 0;
    var outlier_ms = 0;

    var outlier_allowed_in_phase =
        (
            note_is_holdout &&
            validation_driver_outlier_apply_to_holdout
        ) ||
        (
            !note_is_holdout &&
            validation_driver_outlier_apply_to_acquisition
        );
    if (
        outlier_allowed_in_phase &&
        validation_driver_outlier_every_n > 0 &&
        note_index_value >= validation_driver_outlier_phase &&
        (note_index_value - validation_driver_outlier_phase) mod
            validation_driver_outlier_every_n == 0
    ) {
        var outlier_slot = floor(
            (note_index_value - validation_driver_outlier_phase) /
            validation_driver_outlier_every_n
        );
        var outlier_sign =
            validation_driver_outlier_alternating &&
            outlier_slot mod 2 == 1
            ? -1
            : 1;
        outlier_ms = validation_driver_outlier_offset_ms * outlier_sign;
    }

    return
        validation_driver_bias_ms +
        drift_ms +
        jitter_ms +
        lane_ms +
        holdout_lane_ms +
        outlier_ms +
        (note_is_holdout ? validation_driver_holdout_shift_ms : 0);
};

/// @function validation_driver_get_scheduled_bias(note_id)
/// @description Wrapper de instancia usado por diagnosticos locais.
validation_driver_get_scheduled_bias = function(note_id) {
    if (!instance_exists(note_id)) {
        return validation_driver_bias_ms;
    }
    var note_index_value = variable_instance_exists(note_id, "note_index")
        ? variable_instance_get(note_id, "note_index")
        : 0;
    var lane_value = variable_instance_exists(note_id, "target_lane")
        ? variable_instance_get(note_id, "target_lane")
        : 0;
    var note_is_holdout =
        variable_instance_exists(note_id, "is_holdout_note") &&
        variable_instance_get(note_id, "is_holdout_note");
    return validation_driver_get_scheduled_bias_for_values(
        note_index_value,
        lane_value,
        note_is_holdout
    );
};

/// @function validation_driver_should_skip_values(note_index, is_holdout)
/// @description Produz misses planejados usando o indice do chart, sem depender da instancia.
validation_driver_should_skip_values = function(
    note_index_value,
    note_is_holdout
) {
    var local_index = note_is_holdout
        ? note_index_value - holdout_start_note_index
        : note_index_value;
    var cadence = note_is_holdout
        ? validation_driver_holdout_miss_every_n
        : validation_driver_acquisition_miss_every_n;
    var phase = note_is_holdout
        ? validation_driver_holdout_miss_phase
        : validation_driver_acquisition_miss_phase;

    return
        cadence > 0 &&
        local_index >= phase &&
        (local_index - phase) mod cadence == 0;
};

/// @function validation_driver_should_skip_note(note_id)
/// @description Wrapper de instancia para o mascara de misses sinteticos.
validation_driver_should_skip_note = function(note_id) {
    if (!instance_exists(note_id)) {
        return false;
    }
    var note_index_value = variable_instance_exists(note_id, "note_index")
        ? variable_instance_get(note_id, "note_index")
        : -1;
    var note_is_holdout =
        variable_instance_exists(note_id, "is_holdout_note") &&
        variable_instance_get(note_id, "is_holdout_note");
    return validation_driver_should_skip_values(
        note_index_value,
        note_is_holdout
    );
};

/// @function validation_driver_get_requested_fps(note_index)
/// @description Alterna o FPS-alvo apenas quando o caso tecnico declara um padrao.
validation_driver_get_requested_fps = function(note_index_value) {
    if (array_length(validation_driver_fps_pattern) <= 0) {
        return undefined;
    }

    var fps_slot =
        floor(max(0, note_index_value) / validation_driver_fps_change_every_notes) mod
        array_length(validation_driver_fps_pattern);
    return clamp(real(validation_driver_fps_pattern[fps_slot]), 15, 240);
};

/// @function get_holdout_temporal_block(note_id)
/// @description Mapeia o onset da nota a um bloco cronologico, sem distorcao por acordes.
get_holdout_temporal_block = function(note_id) {
    if (!instance_exists(note_id)) {
        return -1;
    }
    var note_index_value = variable_instance_exists(note_id, "note_index")
        ? variable_instance_get(note_id, "note_index")
        : -1;
    if (note_index_value < holdout_start_note_index) {
        return -1;
    }
    var note_chart_time_ms = variable_instance_exists(note_id, "chart_time")
        ? variable_instance_get(note_id, "chart_time")
        : map[note_index_value][0];
    var holdout_onset_index = -1;
    for (
        var block_onset_i = 0;
        block_onset_i < array_length(holdout_onset_times);
        block_onset_i++
    ) {
        if (
            abs(holdout_onset_times[block_onset_i] - note_chart_time_ms) <=
            holdout_onset_tolerance_ms
        ) {
            holdout_onset_index = block_onset_i;
            break;
        }
    }
    if (holdout_onset_index < 0) {
        return -1;
    }
    return clamp(
        floor(
            (holdout_onset_index *
                session_config.holdout_temporal_block_count) /
                max(1, holdout_onset_count)
        ),
        0,
        session_config.holdout_temporal_block_count - 1
    );
};

/// @function validation_driver_build_lane_stats(samples_by_lane)
/// @description Mantem diagnostico por lane para revelar cancelamento na mediana global.
validation_driver_build_lane_stats = function(samples_by_lane) {
    var result = [];
    for (var lane_i = 0; lane_i < array_length(samples_by_lane); lane_i++) {
        array_push(result, {
            lane: lane_i,
            timing_stats: match_report_calculate_timing_stats(samples_by_lane[lane_i])
        });
    }
    return result;
};

/// @function build_holdout_block_stats(samples_by_block)
/// @description Resume blocos cronologicos sem tratar onsets sequenciais como replicas livres.
build_holdout_block_stats = function(samples_by_block) {
    var result = [];
    for (var block_i = 0; block_i < array_length(samples_by_block); block_i++) {
        array_push(result, {
            block: block_i,
            timing_stats: match_report_calculate_timing_stats(
                samples_by_block[block_i]
            )
        });
    }
    return result;
};

/// @function validation_driver_calculate_fps_stats(samples)
/// @description Resume o FPS efetivamente observado sem rotular a unidade como milissegundos.
validation_driver_calculate_fps_stats = function(samples) {
    var count = array_length(samples);
    if (count <= 0) {
        return {
            sample_count: 0,
            minimum_fps: undefined,
            maximum_fps: undefined,
            mean_fps: undefined,
            median_fps: undefined
        };
    }

    var minimum_fps = samples[0];
    var maximum_fps = samples[0];
    var sum_fps = 0;
    for (var fps_i = 0; fps_i < count; fps_i++) {
        minimum_fps = min(minimum_fps, samples[fps_i]);
        maximum_fps = max(maximum_fps, samples[fps_i]);
        sum_fps += samples[fps_i];
    }
    return {
        sample_count: count,
        minimum_fps: minimum_fps,
        maximum_fps: maximum_fps,
        mean_fps: sum_fps / count,
        median_fps: median_array(samples)
    };
};
timing_error_samples = [];
fixed_reference_timing_error_samples = [];
holdout_timing_error_samples = [];
holdout_fixed_reference_timing_error_samples = [];
holdout_recorded_onset_times = [];
manual_judgement_counts = {
    Perfect: 0,
    Great: 0,
    Bad: 0,
    Miss: 0
};
holdout_manual_judgement_counts = {
    Perfect: 0,
    Great: 0,
    Bad: 0,
    Miss: 0
};
automatic_miss_count = 0;
input_miss_count = 0;
holdout_automatic_miss_count = 0;
holdout_input_miss_count = 0;
auto_acquisition_life_protection_count = 0;
calibration_timeline_version = 0;
holdout_snapshot_initialized = false;
holdout_snapshot_timeline_version = -1;
holdout_snapshot_fix_offset_ms = 0;
holdout_snapshot_music_offset_ms = 0;
holdout_snapshot_profile_offset_ms = 0;
holdout_snapshot_live_offset_ms = 0;
holdout_snapshot_manual_offset_ms = 0;
holdout_snapshot_total_offset_ms = 0;
holdout_timeline_mismatch_count = 0;
match_start_log_flush_attempted = false;
match_start_log_flush_ok = true;
match_end_log_flush_attempted = false;
match_end_log_flush_ok = true;
match_end_logged = false;
match_abort_reason = "room_cleanup_before_match_end";
match_runtime_id = "match_" + string(get_timer());
match_initial_state = {};

next_note_idx = 0;
can_spawn_notes = true;
is_failed = false;
is_song_finished = false;
is_showing_score = false;
score_alpha = 0;
fail_fade_timer = 0;

last_result = "";
last_precision = 0;
final_accuracy = 0;
final_rank = "";
final_score = 0;

spawn_lead = holdout_spawn_lead_ms;

/// @function sync_song_time
/// @description Atualiza o tempo da musica fora do Draw.
sync_song_time = function() {
    song_time = audio_session_update_time(song_state);
    global.song_time = song_time;
};

/// @function start_song_playback
/// @description Inicia a sessao de audio do gameplay.
start_song_playback = function() {
    audio_session_start(song_state);
    sync_song_time();
};

/// @function stop_song_playback
/// @description Encerra a sessao de audio atual.
stop_song_playback = function() {
    audio_session_stop(song_state);
    song_time = song_state.current_time_ms;
    global.song_time = song_time;
};

/// @function get_active_profile_offset
/// @description Retorna o offset de perfil somente quando um perfil esta ativo na auto calibracao.
get_active_profile_offset = function() {
    return (auto_calibration_enabled && profile_match_applied) ? offset_perfil : 0;
};

/// @function get_active_music_offset
/// @description Usa offset aprendido por musica apenas no preset automatico.
get_active_music_offset = function() {
    return (calibration_method == "auto") ? offset_auto_musica : 0;
};

/// @function get_active_fix_offset
/// @description Usa o offset global apenas no preset de fix offset pos-musica.
get_active_fix_offset = function() {
    return (calibration_method == "fix_offset") ? offset_global_jogador : 0;
};

/// @function get_live_session_offset
/// @description Retorna o offset temporario de checkpoint, sem persistencia.
get_live_session_offset = function() {
    return (auto_calibration_enabled && is_struct(calibration_state)) ? calibration_state.live_session_offset : 0;
};

/// @function get_active_manual_offset
/// @description Aplica offset manual somente nos presets que dependem dele.
get_active_manual_offset = function() {
    return (calibration_method == "manual" || calibration_method == "tap_test") ? offset_user : 0;
};

/// @function get_note_target_time
/// @description Retorna somente o alvo final para chamadas legadas.
get_note_target_time = function(note_data) {
    return get_note_target_snapshot(note_data).target_time_ms;
};

/// @function get_note_target_snapshot
/// @description Congela todos os componentes usados por uma nota para auditoria e inferencia coerentes.
get_note_target_snapshot = function(note_data) {
    var fix_offset = get_active_fix_offset();
    var music_offset = get_active_music_offset();
    var profile_offset = get_active_profile_offset();
    var live_offset = get_live_session_offset();
    var manual_offset = get_active_manual_offset();
    var total_offset = fix_offset + music_offset + profile_offset + live_offset + manual_offset;

    return {
        chart_time_ms: note_data[0],
        target_time_ms: note_data[0] + total_offset,
        fix_offset_ms: fix_offset,
        music_offset_ms: music_offset,
        profile_offset_ms: profile_offset,
        live_offset_ms: live_offset,
        manual_offset_ms: manual_offset,
        total_offset_ms: total_offset,
        timeline_version: calibration_timeline_version
    };
};

/// @function advance_calibration_timeline
/// @description Versiona mudancas que so devem afetar notas geradas depois da fronteira.
advance_calibration_timeline = function(reason) {
    calibration_timeline_version += 1;
    holdout_note_still_active = false;
    with (obj_note) {
        if (manager_id == other.id && is_holdout_note && !has_judged) {
            other.holdout_note_still_active = true;
        }
    }
    if (holdout_snapshot_initialized && holdout_note_still_active) {
        holdout_timeline_mismatch_count += 1;
    }
    calibration_experiment_log_write("calibration_timeline_changed", {
        match_runtime_id: match_runtime_id,
        chart_id: chart_id,
        timeline_version: calibration_timeline_version,
        reason: reason,
        holdout_was_frozen: holdout_snapshot_initialized,
        holdout_note_still_active: holdout_note_still_active,
        holdout_timeline_mismatch_count: holdout_timeline_mismatch_count,
        song_time_ms: song_time
    });
};

/// @function capture_match_offset_state
/// @description Copia o estado de offset em um instante para separar inicio e fim da partida no relatorio.
capture_match_offset_state = function(state_label) {
    return {
        label: state_label,
        match_runtime_id: match_runtime_id,
        calibration_method: calibration_method,
        calibration_method_label: options_get_calibration_method_label(),
        player_offset_ms: offset_user,
        offset_user_active_ms: get_active_manual_offset(),
        offset_global_jogador_ms: offset_global_jogador,
        offset_global_jogador_active_ms: get_active_fix_offset(),
        offset_auto_musica_ms: offset_auto_musica,
        offset_auto_musica_active_ms: get_active_music_offset(),
        offset_perfil_ms: offset_perfil,
        offset_perfil_active_ms: get_active_profile_offset(),
        offset_live_session_ms: get_live_session_offset(),
        profile_match_applied: profile_match_applied,
        auto_calibration_enabled: auto_calibration_enabled,
        auto_calibration_apply_live: auto_calibration_apply_live,
        fix_offset_enabled: is_struct(fix_offset_state) && fix_offset_state.enabled,
        profile_monitor_enabled: profile_monitor_enabled,
        profile_monitor_has_profile: is_struct(profile_monitor_state) && profile_monitor_state.has_profile,
        started_with_profile: is_struct(calibration_state) && calibration_state.started_with_profile
    };
};

match_initial_state = capture_match_offset_state("inicio");
match_start_log_flush_attempted = true;
match_start_log_flush_ok = calibration_experiment_log_write("match_start", {
    run_id: validation_driver_enabled ? validation_driver_run_id : "",
    case_id: validation_driver_enabled ? validation_driver_case_id : "",
    match_runtime_id: match_runtime_id,
    chart_id: chart_id,
    chart_file: chart_file,
    chart_bpm: chart_bpm,
    lane_count: global.lane_count,
    total_notes: total_notes,
    initial_state: match_initial_state,
    experiment_preflight: experiment_preflight,
    auto_preflight: {
        passed: calibration_state.preflight_passed,
        reason: calibration_state.preflight_reason,
        eligible_anchor_count: calibration_density_context.eligible_anchor_count,
        required_anchor_count: calibration_density_context.required_anchor_count,
        full_range_required_anchor_count: calibration_density_context.full_range_required_anchor_count,
        eligible_lane_count: calibration_density_context.eligible_lane_count
    }
});
if (!match_start_log_flush_ok) {
    match_abort_reason = "match_start_log_flush_failed";
    show_debug_message(
        "[experiment] Falha fail-closed no flush de match_start: " +
        string(match_runtime_id)
    );
}

/// @function get_judgement_count
/// @description Wrapper para leitura do contador agregado.
get_judgement_count = function(judgement_key) {
    return judgement_get_count(judgement_state, judgement_key);
};

/// @function format_signed_ms
/// @description Formata deltas de offset preservando o sinal no texto de UI.
format_signed_ms = function(value, decimals = 2) {
    return (value >= 0 ? "+" : "") + string_format(value, 0, decimals) + " ms";
};

/// @function apply_judgement
/// @description Aplica o julgamento apenas uma vez no runtime central.
apply_judgement = function(judgement_result, diff_ms = undefined) {
    last_result = judgement_result;
    if (!is_undefined(diff_ms)) {
        last_precision = diff_ms;
    }

    return judgement_register(judgement_state, judgement_result, diff_ms);
};

/// @function protect_auto_acquisition_life
/// @description Mantem a sessao viva durante aquisicao grossa sem remover Miss do score ou log.
protect_auto_acquisition_life = function(note_id, input_source) {
    if (
        !auto_calibration_enabled ||
        !is_struct(calibration_state) ||
        !calibration_state.preflight_passed ||
        calibration_state.complete ||
        calibration_state.stage > 0 ||
        !instance_exists(note_id)
    ) {
        return false;
    }

    var note_is_holdout =
        variable_instance_exists(note_id, "is_holdout_note") &&
        variable_instance_get(note_id, "is_holdout_note");
    if (note_is_holdout) {
        return false;
    }

    var observation_recorded =
        variable_instance_exists(note_id, "auto_observation_recorded") &&
        variable_instance_get(note_id, "auto_observation_recorded");
    var valid_source =
        input_source == "manual" ||
        input_source == "validation_driver" ||
        (
            input_source == "none" &&
            (
                observation_recorded ||
                validation_driver_enabled ||
                loaded_offset_revalidation_active
            )
        );
    if (!valid_source || judgement_state.life >= session_config.auto_acquisition_life_floor) {
        return false;
    }

    var life_before = judgement_state.life;
    judgement_state.life = session_config.auto_acquisition_life_floor;
    auto_acquisition_life_protection_count += 1;
    calibration_experiment_log_write("auto_acquisition_life_floor", {
        match_runtime_id: match_runtime_id,
        chart_id: chart_id,
        note_index: variable_instance_exists(note_id, "note_index") ? variable_instance_get(note_id, "note_index") : -1,
        input_source: input_source,
        life_before: life_before,
        life_after: judgement_state.life,
        calibration_stage: calibration_state.stage,
        protection_count: auto_acquisition_life_protection_count
    });
    return true;
};

/// @function apply_note_miss
/// @description Recebe misses disparados pelo runtime da nota.
apply_note_miss = function(note_id) {
    if (!instance_exists(note_id)) {
        return;
    }

    apply_judgement("Miss");
    protect_auto_acquisition_life(note_id, "none");
    automatic_miss_count += 1;
    if (variable_instance_exists(note_id, "is_holdout_note") && variable_instance_get(note_id, "is_holdout_note")) {
        holdout_automatic_miss_count += 1;
    }

    var miss_lane = variable_instance_exists(note_id, "target_lane")
        ? variable_instance_get(note_id, "target_lane")
        : -1;
    // Timeout nao possui input: diff_ms fica indefinido e a origem e explicita.
    log_judgement_attempt(note_id, miss_lane, undefined, "Miss", song_time, "none");
};

/// @function find_closest_note_for_lane
/// @description Busca a nota ativa mais proxima na lane informada.
find_closest_note_for_lane = function(lane_value, current_time_ms) {
    search_lane = lane_value;
    search_time = current_time_ms;
    search_note_id = noone;
    search_diff_ms = 1000000000;
    search_second_abs_diff_ms = 1000000000;
    search_candidate_count = 0;

    with (obj_note) {
        var logically_expired =
            other.search_time - hit_time > miss_timeout_ms;
        if (
            manager_id == other.id &&
            target_lane == other.search_lane &&
            !has_judged &&
            !logically_expired
        ) {
            var diff_ms = hit_time - other.search_time;
            var abs_diff_ms = abs(diff_ms);
            other.search_candidate_count += 1;
            if (abs(diff_ms) < abs(other.search_diff_ms)) {
                if (other.search_note_id != noone) {
                    other.search_second_abs_diff_ms = abs(other.search_diff_ms);
                }
                other.search_note_id = id;
                other.search_diff_ms = diff_ms;
            } else if (abs_diff_ms < other.search_second_abs_diff_ms) {
                other.search_second_abs_diff_ms = abs_diff_ms;
            }
        }
    }

    var acquisition_config = calibration_get_milestone_config();
    var association_ambiguous =
        search_candidate_count > 1 &&
        search_second_abs_diff_ms - abs(search_diff_ms) < acquisition_config.ambiguity_margin_ms;

    return {
        note_id: search_note_id,
        diff_ms: search_diff_ms,
        candidate_count: search_candidate_count,
        second_abs_diff_ms: search_second_abs_diff_ms,
        ambiguous: association_ambiguous
    };
};

/// @function find_planned_note_for_lane
/// @description Valida a nota planejada pelo bot sem redirecionar para outra nota ativa.
find_planned_note_for_lane = function(note_id, lane_value, current_time_ms) {
    if (!instance_exists(note_id)) {
        return {
            note_id: noone,
            diff_ms: 1000000000,
            candidate_count: 0,
            second_abs_diff_ms: 1000000000,
            ambiguous: false
        };
    }

    var note_lane = variable_instance_exists(note_id, "target_lane")
        ? variable_instance_get(note_id, "target_lane")
        : -1;
    var note_judged = variable_instance_exists(note_id, "has_judged")
        ? variable_instance_get(note_id, "has_judged")
        : true;
    var target_time = variable_instance_exists(note_id, "hit_time")
        ? variable_instance_get(note_id, "hit_time")
        : current_time_ms;
    var note_miss_timeout_ms =
        variable_instance_exists(note_id, "miss_timeout_ms")
        ? variable_instance_get(note_id, "miss_timeout_ms")
        : session_config.note_miss_timeout_ms;
    var note_expired = current_time_ms - target_time > note_miss_timeout_ms;

    if (note_lane != lane_value || note_judged || note_expired) {
        return {
            note_id: noone,
            diff_ms: 1000000000,
            candidate_count: 0,
            second_abs_diff_ms: 1000000000,
            ambiguous: false
        };
    }

    return {
        note_id: note_id,
        diff_ms: target_time - current_time_ms,
        candidate_count: 1,
        second_abs_diff_ms: 1000000000,
        ambiguous: false
    };
};

/// @function register_fix_offset_sample
/// @description Coleta uma amostra para o modo fix offset.
register_fix_offset_sample = function(diff_ms, judgement_result) {
    calibration_fix_offset_register_sample(fix_offset_state, diff_ms, judgement_result);
};

/// @function log_judgement_attempt
/// @description Exporta uma linha auditavel para cada nota julgada pelo runtime.
log_judgement_attempt = function(note_id, lane_value, diff_ms, judgement_result, current_time_ms, input_source = "manual", planned_diff_ms = undefined, bot_reason = "", runtime_song_time_ms = undefined) {
    if (!instance_exists(note_id)) {
        return;
    }

    var note_chart_time = variable_instance_exists(note_id, "chart_time")
        ? variable_instance_get(note_id, "chart_time")
        : undefined;
    var note_target_time = variable_instance_exists(note_id, "hit_time")
        ? variable_instance_get(note_id, "hit_time")
        : undefined;
    var note_index_value = variable_instance_exists(note_id, "note_index")
        ? variable_instance_get(note_id, "note_index")
        : -1;
    var note_snapshot = get_note_timing_snapshot(note_id, current_time_ms);
    var miss_origin = judgement_result == "Miss"
        ? (input_source == "none" ? "automatic_note_timeout" : "judged_input")
        : "";

    calibration_experiment_log_write("judgement", {
        match_runtime_id: match_runtime_id,
        chart_id: chart_id,
        chart_file: chart_file,
        note_index: note_index_value,
        note_chart_time_ms: note_chart_time,
        note_target_time_ms: note_target_time,
        lane: lane_value,
        song_time_ms: current_time_ms,
        input_event_time_ms: current_time_ms,
        event_time_basis: input_source == "validation_driver"
            ? "scheduled"
            : "runtime",
        runtime_song_time_ms: is_undefined(runtime_song_time_ms)
            ? current_time_ms
            : runtime_song_time_ms,
        input_event_lateness_ms: is_undefined(runtime_song_time_ms)
            ? 0
            : runtime_song_time_ms - current_time_ms,
        diff_ms: diff_ms,
        active_target_diff_ms: diff_ms,
        raw_chart_diff_ms: input_source == "none" ? undefined : note_snapshot.raw_diff_ms,
        fixed_chart_diff_ms: input_source == "none" ? undefined : note_snapshot.raw_diff_ms,
        judgement: judgement_result,
        miss_origin: miss_origin,
        is_holdout_note: note_snapshot.is_holdout_note,
        note_timeline_version: note_snapshot.timeline_version,
        note_fix_offset_ms: note_snapshot.fix_offset_ms,
        note_music_offset_ms: note_snapshot.music_offset_ms,
        note_profile_offset_ms: note_snapshot.profile_offset_ms,
        note_live_offset_ms: note_snapshot.live_offset_ms,
        note_manual_offset_ms: note_snapshot.manual_offset_ms,
        note_applied_total_offset_ms: note_snapshot.total_offset_ms,
        calibration_method: calibration_method,
        offset_user_ms: offset_user,
        offset_user_active_ms: get_active_manual_offset(),
        offset_global_jogador_ms: offset_global_jogador,
        offset_global_jogador_active_ms: get_active_fix_offset(),
        offset_auto_musica_ms: offset_auto_musica,
        offset_auto_musica_active_ms: get_active_music_offset(),
        offset_perfil_ms: offset_perfil,
        offset_perfil_active_ms: get_active_profile_offset(),
        offset_live_session_ms: get_live_session_offset(),
        profile_match_applied: profile_match_applied,
        auto_calibration_enabled: auto_calibration_enabled,
        auto_calibration_apply_live: auto_calibration_apply_live,
        fix_offset_enabled: fix_offset_state.enabled,
        input_source: input_source,
        human_bot_enabled: human_bot_enabled,
        human_bot_planned_diff_ms: planned_diff_ms,
        human_bot_reason: bot_reason,
        fps_real: fps_real
    });
};

/// @function log_unjudged_input_attempt
/// @description Registra inputs que nao geraram julgamento para medir erro, antecipacao ou ruido de controle.
log_unjudged_input_attempt = function(lane_value, reject_reason, current_time_ms, note_id, diff_ms = undefined, input_source = "manual", planned_note_id = noone, planned_diff_ms = undefined, bot_reason = "", runtime_song_time_ms = undefined) {
    var has_note = instance_exists(note_id);
    var note_chart_time = has_note && variable_instance_exists(note_id, "chart_time")
        ? variable_instance_get(note_id, "chart_time")
        : undefined;
    var note_target_time = has_note && variable_instance_exists(note_id, "hit_time")
        ? variable_instance_get(note_id, "hit_time")
        : undefined;
    var note_index_value = has_note && variable_instance_exists(note_id, "note_index")
        ? variable_instance_get(note_id, "note_index")
        : -1;
    var note_snapshot = has_note
        ? get_note_timing_snapshot(note_id, current_time_ms)
        : {
            raw_diff_ms: undefined,
            fix_offset_ms: 0,
            timeline_version: -1,
            music_offset_ms: 0,
            profile_offset_ms: 0,
            live_offset_ms: 0,
            manual_offset_ms: 0,
            total_offset_ms: 0
        };

    calibration_experiment_log_write("input_attempt", {
        match_runtime_id: match_runtime_id,
        chart_id: chart_id,
        chart_file: chart_file,
        handled: false,
        reject_reason: reject_reason,
        lane: lane_value,
        song_time_ms: current_time_ms,
        input_event_time_ms: current_time_ms,
        event_time_basis: input_source == "validation_driver"
            ? "scheduled"
            : "runtime",
        runtime_song_time_ms: is_undefined(runtime_song_time_ms)
            ? current_time_ms
            : runtime_song_time_ms,
        input_event_lateness_ms: is_undefined(runtime_song_time_ms)
            ? 0
            : runtime_song_time_ms - current_time_ms,
        diff_ms: diff_ms,
        active_target_diff_ms: diff_ms,
        raw_chart_diff_ms: note_snapshot.raw_diff_ms,
        fixed_chart_diff_ms: note_snapshot.raw_diff_ms,
        nearest_note_found: has_note,
        note_index: note_index_value,
        note_chart_time_ms: note_chart_time,
        note_target_time_ms: note_target_time,
        is_holdout_note: has_note && variable_instance_exists(note_id, "is_holdout_note") && variable_instance_get(note_id, "is_holdout_note"),
        note_timeline_version: note_snapshot.timeline_version,
        note_fix_offset_ms: note_snapshot.fix_offset_ms,
        note_music_offset_ms: note_snapshot.music_offset_ms,
        note_profile_offset_ms: note_snapshot.profile_offset_ms,
        note_live_offset_ms: note_snapshot.live_offset_ms,
        note_manual_offset_ms: note_snapshot.manual_offset_ms,
        note_applied_total_offset_ms: note_snapshot.total_offset_ms,
        calibration_method: calibration_method,
        offset_user_active_ms: get_active_manual_offset(),
        offset_global_jogador_active_ms: get_active_fix_offset(),
        offset_auto_musica_active_ms: get_active_music_offset(),
        offset_perfil_active_ms: get_active_profile_offset(),
        offset_live_session_ms: get_live_session_offset(),
        auto_calibration_enabled: auto_calibration_enabled,
        fix_offset_enabled: is_struct(fix_offset_state) && fix_offset_state.enabled,
        input_source: input_source,
        planned_note_present: planned_note_id != noone,
        planned_note_exists: instance_exists(planned_note_id),
        human_bot_enabled: human_bot_enabled,
        human_bot_planned_diff_ms: planned_diff_ms,
        human_bot_reason: bot_reason,
        fps_real: fps_real
    });
};

/// @function get_note_timing_snapshot
/// @description Le os offsets realmente congelados na nota, sem usar globals que podem ter mudado.
get_note_timing_snapshot = function(note_id, current_time_ms) {
    if (!instance_exists(note_id)) {
        return {
            chart_time_ms: undefined,
            target_time_ms: undefined,
            raw_diff_ms: undefined,
            fix_offset_ms: 0,
            music_offset_ms: 0,
            profile_offset_ms: 0,
            live_offset_ms: 0,
            manual_offset_ms: 0,
            total_offset_ms: 0,
            timeline_version: -1,
            is_holdout_note: false
        };
    }

    var chart_time_value = variable_instance_exists(note_id, "chart_time")
        ? variable_instance_get(note_id, "chart_time")
        : undefined;
    var target_time_value = variable_instance_exists(note_id, "hit_time")
        ? variable_instance_get(note_id, "hit_time")
        : undefined;

    return {
        chart_time_ms: chart_time_value,
        target_time_ms: target_time_value,
        raw_diff_ms: is_undefined(chart_time_value) ? undefined : chart_time_value - current_time_ms,
        fix_offset_ms: variable_instance_exists(note_id, "applied_fix_offset_ms") ? variable_instance_get(note_id, "applied_fix_offset_ms") : get_active_fix_offset(),
        music_offset_ms: variable_instance_exists(note_id, "applied_music_offset_ms") ? variable_instance_get(note_id, "applied_music_offset_ms") : get_active_music_offset(),
        profile_offset_ms: variable_instance_exists(note_id, "applied_profile_offset_ms") ? variable_instance_get(note_id, "applied_profile_offset_ms") : get_active_profile_offset(),
        live_offset_ms: variable_instance_exists(note_id, "applied_live_offset_ms") ? variable_instance_get(note_id, "applied_live_offset_ms") : get_live_session_offset(),
        manual_offset_ms: variable_instance_exists(note_id, "applied_manual_offset_ms") ? variable_instance_get(note_id, "applied_manual_offset_ms") : get_active_manual_offset(),
        total_offset_ms: variable_instance_exists(note_id, "applied_total_offset_ms") ? variable_instance_get(note_id, "applied_total_offset_ms") : 0,
        timeline_version: variable_instance_exists(note_id, "calibration_timeline_version") ? variable_instance_get(note_id, "calibration_timeline_version") : -1,
        is_holdout_note: variable_instance_exists(note_id, "is_holdout_note") && variable_instance_get(note_id, "is_holdout_note")
    };
};

/// @function find_revalidation_chart_candidate(lane, current_time_ms)
/// @description Encontra uma ancora bruta e inequivoca mesmo quando a instancia visual ja expirou.
find_revalidation_chart_candidate = function(lane_value, current_time_ms) {
    var nearest_index = -1;
    var nearest_abs_diff_ms = 1000000000;
    var second_abs_diff_ms = 1000000000;
    var nearest_diff_ms = undefined;

    for (
        var revalidation_note_i = 0;
        revalidation_note_i < holdout_start_note_index;
        revalidation_note_i++
    ) {
        var revalidation_note = map[revalidation_note_i];
        if (
            !is_array(revalidation_note) ||
            array_length(revalidation_note) < 2 ||
            revalidation_note[1] != lane_value
        ) {
            continue;
        }

        var raw_diff_ms = revalidation_note[0] - current_time_ms;
        var raw_abs_diff_ms = abs(raw_diff_ms);
        if (raw_abs_diff_ms < nearest_abs_diff_ms) {
            second_abs_diff_ms = nearest_abs_diff_ms;
            nearest_abs_diff_ms = raw_abs_diff_ms;
            nearest_diff_ms = raw_diff_ms;
            nearest_index = revalidation_note_i;
        } else if (raw_abs_diff_ms < second_abs_diff_ms) {
            second_abs_diff_ms = raw_abs_diff_ms;
        }
    }

    var acquisition_config = calibration_get_milestone_config();
    var chart_time_ms = nearest_index >= 0
        ? map[nearest_index][0]
        : undefined;
    var density_check = nearest_index >= 0
        ? calibration_density_check_sample(
            calibration_state.density_context,
            chart_time_ms,
            false,
            lane_value
        )
        : { accepted: false };
    var ambiguous =
        nearest_index >= 0 &&
        second_abs_diff_ms - nearest_abs_diff_ms <
            acquisition_config.ambiguity_margin_ms;
    var reliable =
        nearest_index >= 0 &&
        nearest_abs_diff_ms <= acquisition_config.acquisition_window_ms &&
        !ambiguous &&
        density_check.accepted;

    return {
        note_index: reliable ? nearest_index : -1,
        chart_time_ms: reliable ? chart_time_ms : undefined,
        raw_diff_ms: reliable ? nearest_diff_ms : undefined,
        reliable: reliable,
        ambiguous: ambiguous
    };
};

/// @function observe_raw_auto_candidate(raw_candidate, lane, input_source)
/// @description Alimenta somente o Coarse com a ancora bruta quando M distorce a instancia ativa.
observe_raw_auto_candidate = function(
    raw_candidate,
    lane_value,
    input_source
) {
    var valid_source =
        input_source == "manual" ||
        input_source == "validation_driver";
    if (
        !valid_source ||
        !auto_calibration_enabled ||
        calibration_state.complete ||
        !is_struct(raw_candidate) ||
        !match_report_read(raw_candidate, "reliable", false)
    ) {
        return false;
    }

    // register_auto_calibration_sample recebe diff contra o alvo ativo e remove
    // M+L para obter e_i. Reconstruir esse diff a partir da ancora bruta deixa
    // o residual igual ao erro do chart sem precisar julgar uma instancia errada.
    var active_equivalent_diff_ms =
        raw_candidate.raw_diff_ms +
        get_active_music_offset() +
        get_live_session_offset();
    return register_auto_calibration_sample(
        active_equivalent_diff_ms,
        "Observed",
        lane_value,
        song_time,
        get_active_profile_offset(),
        get_live_session_offset(),
        get_active_music_offset(),
        raw_candidate.chart_time_ms,
        calibration_timeline_version
    );
};

/// @function accept_loaded_offset_revalidation_onset(evidence_note_index)
/// @description Aceita uma unica evidencia representativa por onset, sempre antes do holdout.
accept_loaded_offset_revalidation_onset = function(evidence_note_index) {
    if (
        evidence_note_index < 0 ||
        evidence_note_index >= holdout_start_note_index ||
        evidence_note_index >= total_notes ||
        holdout_snapshot_initialized
    ) {
        return false;
    }

    var evidence_note = map[evidence_note_index];
    if (!is_array(evidence_note) || array_length(evidence_note) < 2) {
        return false;
    }

    var evidence_chart_time_ms = evidence_note[0];
    var evidence_lane = evidence_note[1];
    var density_check = calibration_density_check_sample(
        calibration_state.density_context,
        evidence_chart_time_ms,
        false,
        evidence_lane
    );
    if (!density_check.accepted) {
        return false;
    }

    for (
        var evidence_onset_i = 0;
        evidence_onset_i <
            array_length(loaded_offset_revalidation_evidence_onset_times);
        evidence_onset_i++
    ) {
        if (
            abs(
                loaded_offset_revalidation_evidence_onset_times[
                    evidence_onset_i
                ] -
                evidence_chart_time_ms
            ) <= holdout_onset_tolerance_ms
        ) {
            return false;
        }
    }

    array_push(
        loaded_offset_revalidation_evidence_onset_times,
        evidence_chart_time_ms
    );
    return true;
};

/// @function revalidate_loaded_offset_failure(input_source, reason, observed_diff_ms, evidence_note_index)
/// @description Coloca um M antigo em quarentena apos falhas repetidas e inequivocas.
revalidate_loaded_offset_failure = function(
    input_source,
    reason,
    observed_diff_ms = undefined,
    evidence_note_index = -1
) {
    var valid_source =
        input_source == "manual" ||
        input_source == "validation_driver";
    if (
        !loaded_offset_revalidation_active ||
        !valid_source ||
        !is_real(observed_diff_ms) ||
        !accept_loaded_offset_revalidation_onset(evidence_note_index)
    ) {
        return false;
    }

    loaded_offset_revalidation_successes = 0;
    loaded_offset_revalidation_failures += 1;
    array_push(loaded_offset_revalidation_failure_diffs, observed_diff_ms);
    if (
        loaded_offset_revalidation_failures <
        session_config.loaded_offset_revalidation_failure_count
    ) {
        return false;
    }

    var failure_positive_count = 0;
    var failure_negative_count = 0;
    for (
        var failure_diff_i = 0;
        failure_diff_i <
            array_length(loaded_offset_revalidation_failure_diffs);
        failure_diff_i++
    ) {
        var failure_diff_ms =
            loaded_offset_revalidation_failure_diffs[failure_diff_i];
        if (failure_diff_ms > 0) {
            failure_positive_count += 1;
        } else if (failure_diff_ms < 0) {
            failure_negative_count += 1;
        }
    }
    loaded_offset_revalidation_failure_sign_agreement =
        max(failure_positive_count, failure_negative_count) /
        max(1, array_length(loaded_offset_revalidation_failure_diffs));
    var failure_signed_median_ms =
        median_array(loaded_offset_revalidation_failure_diffs);
    if (
        loaded_offset_revalidation_failure_sign_agreement <
            session_config.loaded_offset_revalidation_min_sign_agreement ||
        abs(failure_signed_median_ms) <= judgement_config.bad_window_ms
    ) {
        // Evidencia aleatoria nao invalida M. Uma nova sequencia precisa de
        // outros onsets independentes e novamente concordantes.
        loaded_offset_revalidation_failures = 0;
        loaded_offset_revalidation_failure_diffs = [];
        return false;
    }

    var old_offset_ms = offset_auto_musica;
    var old_density_context = calibration_state.density_context;
    var old_preflight_passed = calibration_state.preflight_passed;
    var old_preflight_reason = calibration_state.preflight_reason;
    calibration_state = calibration_reset_state(chart_id, 0);
    calibration_state.density_context = old_density_context;
    calibration_state.preflight_passed = old_preflight_passed;
    calibration_state.preflight_reason = old_preflight_reason;
    set_auto_calibration_offset(0, false);
    global.current_calibration_state = calibration_state;
    loaded_offset_revalidation_active = false;
    loaded_offset_quarantined = true;
    loaded_offset_quarantine_reason = reason;

    calibration_experiment_log_write("auto_loaded_offset_quarantined", {
        match_runtime_id: match_runtime_id,
        chart_id: chart_id,
        chart_file: chart_file,
        previous_offset_ms: old_offset_ms,
        replacement_session_offset_ms: 0,
        failure_count: loaded_offset_revalidation_failures,
        failure_sign_agreement:
            loaded_offset_revalidation_failure_sign_agreement,
        failure_signed_median_ms: failure_signed_median_ms,
        reason: reason,
        observed_diff_ms: observed_diff_ms,
        persistence_changed: false,
        timeline_version: calibration_timeline_version
    });
    return true;
};

/// @function revalidate_loaded_offset_success(input_source, judgement, evidence_note_index)
/// @description Confirma que o offset carregado ainda produz evidencias fortes.
revalidate_loaded_offset_success = function(
    input_source,
    judgement_result,
    evidence_note_index
) {
    var valid_source =
        input_source == "manual" ||
        input_source == "validation_driver";
    if (
        !loaded_offset_revalidation_active ||
        !valid_source ||
        (judgement_result != "Perfect" && judgement_result != "Great") ||
        !accept_loaded_offset_revalidation_onset(evidence_note_index)
    ) {
        return false;
    }

    loaded_offset_revalidation_successes += 1;
    // A politica e consecutiva: uma evidencia forte encerra a sequencia de
    // falhas; o onset permanece consumido para acordes nao contarem novamente.
    loaded_offset_revalidation_failures = 0;
    loaded_offset_revalidation_failure_diffs = [];
    if (
        loaded_offset_revalidation_successes >=
        session_config.loaded_offset_revalidation_success_count
    ) {
        loaded_offset_revalidation_active = false;
        calibration_experiment_log_write("auto_loaded_offset_revalidated", {
            match_runtime_id: match_runtime_id,
            chart_id: chart_id,
            loaded_offset_ms: loaded_offset_initial_ms,
            success_count: loaded_offset_revalidation_successes
        });
        return true;
    }
    return false;
};

/// @function process_lane_input
/// @description Processa input manual, bot ou evento tecnico agendado pelo mesmo pipeline.
process_lane_input = function(lane_index, input_source = "manual", planned_note_id = noone, planned_diff_ms = undefined, bot_reason = "", input_event_time_ms = undefined) {
    receptor_pulse_for_lane(lane_index);
    options_play_hit_sound(0, false, 2, 0, 2);

    // Manual e bot nao possuem timestamp externo e usam o tempo corrente. O
    // driver conserva o instante sintético agendado mesmo se o SO pausar o
    // Runner; a duracao real do Step continua separada e pode reprovar o gate.
    var runtime_song_time_ms = song_time;
    var judgement_time_ms = is_undefined(input_event_time_ms)
        ? runtime_song_time_ms
        : input_event_time_ms;
    if (
        validation_driver_enabled &&
        input_source == "validation_driver" &&
        !is_undefined(input_event_time_ms)
    ) {
        validation_driver_maximum_input_event_lateness_ms = max(
            validation_driver_maximum_input_event_lateness_ms,
            max(0, runtime_song_time_ms - judgement_time_ms)
        );
    }

    // Inputs planejados pelo bot nao devem ser redirecionados para outra nota.
    var has_planned_note = planned_note_id != noone;
    var search = has_planned_note
        ? find_planned_note_for_lane(
            planned_note_id,
            lane_index,
            judgement_time_ms
        )
        : find_closest_note_for_lane(lane_index, judgement_time_ms);

    if (search.note_id == noone) {
        var raw_revalidation_candidate =
            find_revalidation_chart_candidate(lane_index, judgement_time_ms);
        if (raw_revalidation_candidate.reliable) {
            revalidate_loaded_offset_failure(
                input_source,
                "sem_nota_durante_revalidacao",
                raw_revalidation_candidate.raw_diff_ms,
                raw_revalidation_candidate.note_index
            );
        }
        var raw_observation_recorded = observe_raw_auto_candidate(
            raw_revalidation_candidate,
            lane_index,
            input_source
        );
        log_unjudged_input_attempt(lane_index, has_planned_note ? "nota_planejada_invalida" : "sem_nota", judgement_time_ms, search.note_id, undefined, input_source, planned_note_id, planned_diff_ms, bot_reason, runtime_song_time_ms);
        return {
            handled: false,
            reason: has_planned_note ? "nota_planejada_invalida" : "sem_nota",
            observed_for_auto: raw_observation_recorded
        };
    }

    // Um erro ainda nao corrigido ou M muito obsoleto pode aproximar uma nota
    // vizinha da mesma lane. A ancora bruta funciona como sentinela: divergencia
    // rejeita a instancia escolhida. Durante Coarse, a ancora pode ser observada
    // sem julgamento; durante revalidacao, tambem fornece evidencia de quarentena.
    if (
        auto_calibration_enabled &&
        !calibration_state.complete &&
        (input_source == "manual" || input_source == "validation_driver")
    ) {
        var raw_association_candidate =
            find_revalidation_chart_candidate(lane_index, judgement_time_ms);
        var selected_revalidation_note_index =
            variable_instance_exists(search.note_id, "note_index")
            ? variable_instance_get(search.note_id, "note_index")
            : -1;
        if (
            raw_association_candidate.reliable &&
            selected_revalidation_note_index !=
                raw_association_candidate.note_index
        ) {
            if (loaded_offset_revalidation_active) {
                revalidate_loaded_offset_failure(
                    input_source,
                    "associacao_divergente_durante_revalidacao",
                    raw_association_candidate.raw_diff_ms,
                    raw_association_candidate.note_index
                );
            }
            var guarded_raw_observation_recorded =
                observe_raw_auto_candidate(
                    raw_association_candidate,
                    lane_index,
                    input_source
                );
            var association_guard_reason =
                loaded_offset_revalidation_active
                ? "associacao_divergente_durante_revalidacao"
                : "associacao_divergente_durante_aquisicao";
            log_unjudged_input_attempt(
                lane_index,
                association_guard_reason,
                judgement_time_ms,
                search.note_id,
                search.diff_ms,
                input_source,
                planned_note_id,
                planned_diff_ms,
                bot_reason,
                runtime_song_time_ms
            );
            return {
                handled: false,
                reason: association_guard_reason,
                observed_for_auto: guarded_raw_observation_recorded,
                association_guard_rejected: true
            };
        }
    }

    var note_snapshot =
        get_note_timing_snapshot(search.note_id, judgement_time_ms);
    var acquisition_config = calibration_get_milestone_config();
    var observation_recorded = variable_instance_exists(search.note_id, "auto_observation_recorded")
        && variable_instance_get(search.note_id, "auto_observation_recorded");
    var calibration_evidence_source =
        input_source == "manual" ||
        input_source == "validation_driver";
    var can_observe_for_auto =
        calibration_evidence_source &&
        !note_snapshot.is_holdout_note &&
        !search.ambiguous &&
        !observation_recorded &&
        abs(search.diff_ms) <= acquisition_config.acquisition_window_ms;
    var judgement_result = judgement_resolve_result(judgement_config, search.diff_ms);
    if (is_undefined(judgement_result)) {
        var revalidation_note_index =
            variable_instance_exists(search.note_id, "note_index")
            ? variable_instance_get(search.note_id, "note_index")
            : -1;
        var revalidation_density_check =
            !is_undefined(note_snapshot.chart_time_ms)
            ? calibration_density_check_sample(
                calibration_state.density_context,
                note_snapshot.chart_time_ms,
                false,
                lane_index
            )
            : { accepted: false };
        if (!search.ambiguous && revalidation_density_check.accepted) {
            revalidate_loaded_offset_failure(
                input_source,
                "fora_da_janela_durante_revalidacao",
                search.diff_ms,
                revalidation_note_index
            );
        }
        if (can_observe_for_auto) {
            register_auto_calibration_sample(
                search.diff_ms,
                "Observed",
                lane_index,
                judgement_time_ms,
                note_snapshot.profile_offset_ms,
                note_snapshot.live_offset_ms,
                note_snapshot.music_offset_ms,
                note_snapshot.chart_time_ms,
                note_snapshot.timeline_version
            );
            variable_instance_set(search.note_id, "auto_observation_recorded", true);
        }

        var reject_reason = search.ambiguous ? "associacao_ambigua" : "fora_da_janela";
        log_unjudged_input_attempt(lane_index, reject_reason, judgement_time_ms, search.note_id, search.diff_ms, input_source, planned_note_id, planned_diff_ms, bot_reason, runtime_song_time_ms);
        return {
            handled: false,
            reason: reject_reason,
            diff_ms: search.diff_ms,
            note_id: search.note_id,
            observed_for_auto: can_observe_for_auto
        };
    }

    apply_judgement(judgement_result, search.diff_ms);
    var successful_revalidation_note_index =
        variable_instance_exists(search.note_id, "note_index")
        ? variable_instance_get(search.note_id, "note_index")
        : -1;
    revalidate_loaded_offset_success(
        input_source,
        judgement_result,
        successful_revalidation_note_index
    );
    protect_auto_acquisition_life(search.note_id, input_source);
    if (input_source == "manual") {
        switch (judgement_result) {
            case "Perfect": manual_judgement_counts.Perfect += 1; break;
            case "Great": manual_judgement_counts.Great += 1; break;
            case "Bad": manual_judgement_counts.Bad += 1; break;
            case "Miss": manual_judgement_counts.Miss += 1; break;
        }
        if (note_snapshot.is_holdout_note) {
            switch (judgement_result) {
                case "Perfect": holdout_manual_judgement_counts.Perfect += 1; break;
                case "Great": holdout_manual_judgement_counts.Great += 1; break;
                case "Bad": holdout_manual_judgement_counts.Bad += 1; break;
                case "Miss": holdout_manual_judgement_counts.Miss += 1; break;
            }
        }
        array_push(timing_error_samples, search.diff_ms);
        if (!is_undefined(note_snapshot.raw_diff_ms)) {
            array_push(fixed_reference_timing_error_samples, note_snapshot.raw_diff_ms);
        }
        if (note_snapshot.is_holdout_note) {
            if (
                lane_index >= 0 &&
                lane_index < array_length(holdout_timing_error_samples_by_lane)
            ) {
                var manual_lane_samples = holdout_timing_error_samples_by_lane[lane_index];
                array_push(manual_lane_samples, search.diff_ms);
                holdout_timing_error_samples_by_lane[lane_index] = manual_lane_samples;
            }
            var manual_holdout_onset_is_new = true;
            for (
                var manual_onset_i = 0;
                manual_onset_i < array_length(holdout_recorded_onset_times);
                manual_onset_i++
            ) {
                if (
                    abs(
                        holdout_recorded_onset_times[manual_onset_i] -
                        note_snapshot.chart_time_ms
                    ) <= holdout_onset_tolerance_ms
                ) {
                    manual_holdout_onset_is_new = false;
                    break;
                }
            }
            if (manual_holdout_onset_is_new) {
                array_push(holdout_recorded_onset_times, note_snapshot.chart_time_ms);
                array_push(holdout_timing_error_samples, search.diff_ms);
                array_push(
                    holdout_frame_ratios,
                    delta_time /
                        max(
                            1,
                            step_target_duration_us_for_delta
                        )
                );
                var manual_holdout_block =
                    get_holdout_temporal_block(search.note_id);
                if (
                    manual_holdout_block >= 0 &&
                    manual_holdout_block <
                        array_length(holdout_timing_error_samples_by_block)
                ) {
                    var manual_block_samples =
                        holdout_timing_error_samples_by_block[
                            manual_holdout_block
                        ];
                    array_push(manual_block_samples, search.diff_ms);
                    holdout_timing_error_samples_by_block[
                        manual_holdout_block
                    ] = manual_block_samples;
                }
                if (!is_undefined(note_snapshot.raw_diff_ms)) {
                    array_push(holdout_fixed_reference_timing_error_samples, note_snapshot.raw_diff_ms);
                }
            }
        }
        if (judgement_result == "Miss") {
            input_miss_count += 1;
            if (note_snapshot.is_holdout_note) {
                holdout_input_miss_count += 1;
            }
        }
    }
    log_judgement_attempt(search.note_id, lane_index, search.diff_ms, judgement_result, judgement_time_ms, input_source, planned_diff_ms, bot_reason, runtime_song_time_ms);

    with (search.note_id) {
        hit_success(other.last_result, other.last_precision);
    }

    if (input_source == "manual") {
        register_fix_offset_sample(search.diff_ms, judgement_result);
    }

    if (can_observe_for_auto) {
        register_auto_calibration_sample(
            search.diff_ms,
            judgement_result,
            lane_index,
            judgement_time_ms,
            note_snapshot.profile_offset_ms,
            note_snapshot.live_offset_ms,
            note_snapshot.music_offset_ms,
            note_snapshot.chart_time_ms,
            note_snapshot.timeline_version
        );
        variable_instance_set(search.note_id, "auto_observation_recorded", true);
    }

    if (input_source == "manual") {
        if (!note_snapshot.is_holdout_note) {
            register_profile_sample(
                search.diff_ms,
                judgement_result,
                lane_index,
                judgement_time_ms,
                note_snapshot.profile_offset_ms,
                note_snapshot.live_offset_ms
            );
        }
    }

    if (input_source == "validation_driver") {
        array_push(validation_driver_active_diffs, search.diff_ms);
        if (!is_undefined(note_snapshot.raw_diff_ms)) {
            array_push(validation_driver_fixed_diffs, note_snapshot.raw_diff_ms);
        }
        if (note_snapshot.is_holdout_note) {
            if (
                lane_index >= 0 &&
                lane_index < array_length(validation_driver_holdout_active_diffs_by_lane)
            ) {
                var driver_lane_samples =
                    validation_driver_holdout_active_diffs_by_lane[lane_index];
                array_push(driver_lane_samples, search.diff_ms);
                validation_driver_holdout_active_diffs_by_lane[lane_index] =
                    driver_lane_samples;
            }
            var driver_holdout_onset_is_new = true;
            for (
                var driver_onset_i = 0;
                driver_onset_i < array_length(validation_driver_holdout_recorded_onset_times);
                driver_onset_i++
            ) {
                if (
                    abs(
                        validation_driver_holdout_recorded_onset_times[driver_onset_i] -
                        note_snapshot.chart_time_ms
                    ) <= holdout_onset_tolerance_ms
                ) {
                    driver_holdout_onset_is_new = false;
                    break;
                }
            }
            switch (judgement_result) {
                case "Perfect": validation_driver_holdout_judgement_counts.Perfect += 1; break;
                case "Great": validation_driver_holdout_judgement_counts.Great += 1; break;
                case "Bad": validation_driver_holdout_judgement_counts.Bad += 1; break;
                case "Miss": validation_driver_holdout_judgement_counts.Miss += 1; break;
            }
            if (driver_holdout_onset_is_new) {
                array_push(validation_driver_holdout_recorded_onset_times, note_snapshot.chart_time_ms);
                array_push(validation_driver_holdout_active_diffs, search.diff_ms);
                array_push(
                    validation_driver_holdout_frame_ratios,
                    delta_time /
                        max(
                            1,
                            step_target_duration_us_for_delta
                        )
                );
                var driver_holdout_block =
                    get_holdout_temporal_block(search.note_id);
                if (
                    driver_holdout_block >= 0 &&
                    driver_holdout_block <
                        array_length(
                            validation_driver_holdout_active_diffs_by_block
                        )
                ) {
                    var driver_block_samples =
                        validation_driver_holdout_active_diffs_by_block[
                            driver_holdout_block
                        ];
                    array_push(driver_block_samples, search.diff_ms);
                    validation_driver_holdout_active_diffs_by_block[
                        driver_holdout_block
                    ] = driver_block_samples;
                }
                if (!is_undefined(note_snapshot.raw_diff_ms)) {
                    array_push(validation_driver_holdout_fixed_diffs, note_snapshot.raw_diff_ms);
                }
            }
        } else {
            if (!is_undefined(note_snapshot.raw_diff_ms)) {
                array_push(
                    validation_driver_acquisition_fixed_diffs,
                    note_snapshot.raw_diff_ms
                );
            }
            array_push(
                validation_driver_acquisition_scheduled_biases,
                planned_diff_ms
            );
        }
    }

    if (input_source == "human_bot") {
        human_bot_record_result(human_bot_state, search.diff_ms, judgement_result, lane_index);
    }

    // Console por nota tambem e trabalho sincrono do thread principal. Mantemos
    // a mensagem apenas no debug interativo, nunca no experimento ou harness.
    if (
        debug_info_enabled &&
        !experiment_mode_active &&
        !validation_driver_enabled
    ) {
        show_debug_message(
            "[judge] " +
            judgement_result +
            " (" +
            string_format(search.diff_ms, 0, 2) +
            " ms, " +
            string(input_source) +
            ")"
        );
    }

    return {
        handled: true,
        judgement: judgement_result,
        diff_ms: search.diff_ms,
        raw_chart_diff_ms: note_snapshot.raw_diff_ms,
        note_id: search.note_id,
        planned_note_id: planned_note_id
    };
};

/// @function set_auto_calibration_offset_pair(new_auto, new_music, [register_persistent_cache])
/// @description Atualiza separadamente o campo legado e o componente por musica.
set_auto_calibration_offset_pair = function(
    new_auto,
    new_music,
    register_persistent_cache = true
) {
    var previous_offset = offset_auto_musica;
    offset_auto = new_auto;
    offset_auto_musica = new_music;
    global.offset_auto = offset_auto;
    global.offset_auto_musica = offset_auto_musica;
    if (register_persistent_cache) {
        calibration_register_chart_offset(
            chart_id,
            offset_auto,
            offset_auto_musica
        );
    }
    if (abs(offset_auto_musica - previous_offset) > 0) {
        advance_calibration_timeline("music_offset");
    }
};

/// @function save_auto_calibration_offset
/// @description Persiste o offset automatico consolidado para reutilizacao futura.
save_auto_calibration_offset = function() {
    // set_auto_calibration_offset ja atualizou cache e globals. Uma unica escrita
    // final evita resultados contraditorios entre duas tentativas consecutivas.
    options_save_settings();
    // Injetor estritamente tecnico: a escrita ocorre de verdade, mas a primeira
    // verificacao e reprovada para exercitar o rollback transacional do produto.
    if (
        validation_driver_enabled &&
        validation_driver_force_persistence_verification_failure
    ) {
        return false;
    }
    return calibration_verify_chart_offset_on_disk(chart_id, offset_auto, offset_auto_musica);
};

/// @function set_profile_offset
/// @description Atualiza o offset de perfil sem transformar cada microajuste em escrita imediata no INI.
set_profile_offset = function(new_offset, persist_now = false) {
    var previous_offset = offset_perfil;
    offset_perfil = new_offset;
    global.offset_perfil = offset_perfil;

    if (is_struct(profile_monitor_state)) {
        profile_monitor_state.current_offset = offset_perfil;
        profile_monitor_state.persist_pending = profile_monitor_state.persist_pending || !persist_now;
    }

    if (persist_now) {
        options_save_settings();

        if (is_struct(profile_monitor_state)) {
            profile_monitor_state.persist_pending = false;
        }
    }

    if (abs(offset_perfil - previous_offset) > 0) {
        advance_calibration_timeline("profile_offset");
    }
};

/// @function set_auto_calibration_offset(new_offset, [register_persistent_cache])
/// @description Consolida um novo candidato nos dois campos de compatibilidade.
set_auto_calibration_offset = function(
    new_offset,
    register_persistent_cache = true
) {
    set_auto_calibration_offset_pair(
        new_offset,
        new_offset,
        register_persistent_cache
    );
};

/// @function deactivate_profile_auto_runtime
/// @description Desliga uso/aprendizado de perfil quando a auto calibracao e desativada.
deactivate_profile_auto_runtime = function() {
    if (is_struct(profile_monitor_state) && profile_monitor_state.persist_pending) {
        offset_perfil = profile_monitor_state.start_offset;
        global.offset_perfil = offset_perfil;
    }

    profile_monitor_state = calibration_profile_monitor_create(undefined, offset_perfil, profile_monitor_config);
    profile_monitor_state.enabled = false;
    profile_monitor_state.persist_pending = false;
    profile_monitor_state.last_update_text = "Auto calibracao desligada: apenas observacao para relatorio.";
    profile_match_applied = false;
    if (is_struct(calibration_state)) {
        calibration_state.live_session_offset = 0;
        calibration_state.live_session_target_offset = 0;
        calibration_state.live_session_offset_ready = false;
    }
    global.current_profile_monitor_state = profile_monitor_state;
};

/// @function activate_profile_auto_runtime
/// @description Reativa o uso de perfis existentes quando a auto calibracao volta a ficar ligada.
activate_profile_auto_runtime = function() {
    profile_learning_state = scr_profiles_create_learning_state(profile_config);

    if (!session_config.enable_legacy_unfingerprinted_profiles) {
        profile_match_applied = false;
        profile_monitor_state = calibration_profile_monitor_create(undefined, offset_perfil, profile_monitor_config);
        profile_monitor_state.enabled = false;
        profile_monitor_state.persist_pending = false;
        profile_monitor_state.last_update_text = "Perfis globais desativados: contexto sem jogador/saida declarados.";
        global.current_profile_monitor_state = profile_monitor_state;
        return;
    }

    var profile_anchor_offset = undefined;
    var profile_anchor_distance = profile_config.match_threshold_ms;
    for (var profile_i = 0; profile_i < array_length(global.offset_profiles); profile_i++) {
        var known_profile = global.offset_profiles[profile_i];
        var profile_distance = abs(offset_perfil - known_profile.offset_ms);

        if (profile_distance <= profile_anchor_distance) {
            profile_anchor_offset = known_profile.offset_ms;
            profile_anchor_distance = profile_distance;
        }
    }

    profile_monitor_state = calibration_profile_monitor_create(profile_anchor_offset, offset_perfil, profile_monitor_config);
    profile_monitor_state.enabled = profile_monitor_enabled && profile_monitor_state.enabled;
    profile_match_applied = profile_monitor_state.has_profile;
    if (is_struct(calibration_state)) {
        calibration_state.started_with_profile = profile_match_applied;
        calibration_state.live_session_offset = 0;
        calibration_state.live_session_target_offset = 0;
        calibration_state.live_session_offset_ready = false;
    }
    global.current_profile_monitor_state = profile_monitor_state;

    if (profile_monitor_state.has_profile) {
        show_debug_message("[perfil] Monitor observando perfil existente: " + string_format(profile_monitor_state.profile_offset, 0, 2) + " ms");
    }
};

/// @function save_profile_monitor_result
/// @description Persiste ao fim da sessao os microajustes de perfil feitos durante a musica.
save_profile_monitor_result = function() {
    if (!auto_calibration_enabled) {
        if (is_struct(profile_monitor_state)) {
            profile_monitor_state.persist_pending = false;
        }
        return;
    }

    if (
        is_struct(calibration_state) &&
        is_struct(calibration_state.holdout_validation) &&
        calibration_state.holdout_validation.evaluated &&
        !calibration_state.holdout_validation.passed
    ) {
        if (is_struct(profile_monitor_state)) {
            profile_monitor_state.persist_pending = false;
        }
        return;
    }

    if (!is_struct(profile_monitor_state) || !profile_monitor_state.persist_pending) {
        return;
    }

    var final_profile_offset = profile_monitor_state.target_offset;
    var profile_save_text = calibration_update_profile_from_offset(final_profile_offset, profile_monitor_state.jitter_ms);
    set_profile_offset(final_profile_offset, true);
    profile_monitor_state.persist_pending = false;

    calibration_experiment_log_write("profile_monitor_saved", {
        chart_id: chart_id,
        chart_file: chart_file,
        offset_perfil_ms: offset_perfil,
        profile_offset_ms: profile_monitor_state.profile_offset,
        target_offset_ms: profile_monitor_state.target_offset,
        applied_shift_ms: profile_monitor_state.applied_shift_ms,
        observed_offset_ms: profile_monitor_state.observed_offset,
        jitter_ms: profile_monitor_state.jitter_ms,
        profile_save_text: profile_save_text
    });
};

/// @function handle_profile_monitor_result
/// @description Aplica microajustes sugeridos pelo monitor e registra a decisao para auditoria.
handle_profile_monitor_result = function(monitor_result, lane_value, current_time_ms) {
    if (!is_struct(monitor_result) || !monitor_result.changed) {
        return;
    }

    var offset_before = offset_perfil;
    var live_offset_before = get_live_session_offset();
    var live_transfer = { changed: false, offset_ms: live_offset_before, adjustment_ms: 0 };

    if (abs(monitor_result.adjustment) > 0) {
        set_profile_offset(offset_perfil + monitor_result.adjustment, false);
        live_transfer = calibration_transfer_live_session_offset_to_profile(calibration_state, monitor_result.adjustment);
        show_debug_message("[perfil] Microajuste " + string_format(monitor_result.adjustment, 0, 2) + " ms; perfil agora " + string_format(offset_perfil, 0, 2) + " ms");
    }

    if (is_struct(calibration_state) && profile_monitor_state.persist_pending) {
        calibration_state.profile_resolved_this_session = true;
        calibration_state.profile_resolution_source = "monitor_adjustment";
        calibration_state.profile_context_offset = profile_monitor_state.target_offset;
        calibration_state.music_offset_deferred_by_profile = true;
    }

    calibration_experiment_log_write("profile_monitor", {
        chart_id: chart_id,
        chart_file: chart_file,
        lane: lane_value,
        song_time_ms: current_time_ms,
        state_before: calibration_profile_monitor_state_name(monitor_result.old_state),
        state_after: calibration_profile_monitor_state_name(monitor_result.new_state),
        state_changed: monitor_result.state_changed,
        reason: monitor_result.reason,
        observed_offset_ms: monitor_result.observed_offset_ms,
        drift_from_profile_ms: monitor_result.drift_from_profile_ms,
        jitter_ms: monitor_result.jitter_ms,
        adjustment_ms: monitor_result.adjustment,
        offset_perfil_before_ms: offset_before,
        offset_perfil_after_ms: offset_perfil,
        offset_live_session_before_ms: live_offset_before,
        offset_live_session_after_ms: live_transfer.offset_ms,
        live_session_transfer_ms: live_transfer.adjustment_ms,
        profile_offset_ms: profile_monitor_state.profile_offset,
        target_offset_ms: profile_monitor_state.target_offset
    });
};

/// @function evaluate_auto_calibration_holdout
/// @description Aplica a regra de engenharia que autoriza ou barra persistencia automatica.
/// @param {Bool} failed Indica termino antecipado por falha.
/// @return {Struct} Diagnostico completo e serializavel do holdout.
evaluate_auto_calibration_holdout = function(failed = false) {
    var use_validation_driver = validation_driver_enabled;
    var active_diffs = use_validation_driver
        ? validation_driver_holdout_active_diffs
        : holdout_timing_error_samples;
    var timing_stats = match_report_calculate_timing_stats(active_diffs);
    var samples_by_lane = use_validation_driver
        ? validation_driver_holdout_active_diffs_by_lane
        : holdout_timing_error_samples_by_lane;
    var samples_by_block = use_validation_driver
        ? validation_driver_holdout_active_diffs_by_block
        : holdout_timing_error_samples_by_block;
    var frame_ratios = holdout_step_frame_ratios;
    var step_durations_ms = holdout_step_durations_ms;
    var lane_timing_stats =
        validation_driver_build_lane_stats(samples_by_lane);
    var block_timing_stats = build_holdout_block_stats(samples_by_block);
    var counts = use_validation_driver
        ? validation_driver_holdout_judgement_counts
        : holdout_manual_judgement_counts;
    var pg_count = counts.Perfect + counts.Great;
    var input_misses = counts.Miss;
    var automatic_misses = holdout_automatic_miss_count;
    var outcome_count =
        counts.Perfect +
        counts.Great +
        counts.Bad +
        input_misses +
        automatic_misses;
    var miss_count = input_misses + automatic_misses;
    var pg_rate_percent = outcome_count > 0 ? (pg_count / outcome_count) * 100 : undefined;
    var miss_rate_percent = outcome_count > 0 ? (miss_count / outcome_count) * 100 : undefined;
    var pg_wilson = calibration_wilson_interval(pg_count, outcome_count);
    var miss_wilson = calibration_wilson_interval(miss_count, outcome_count);
    var pg_wilson_lower_percent = pg_wilson.valid
        ? pg_wilson.lower * 100
        : undefined;
    var miss_wilson_upper_percent = miss_wilson.valid
        ? miss_wilson.upper * 100
        : undefined;
    var absolute_median_ms = is_undefined(timing_stats.signed_median_ms)
        ? undefined
        : abs(timing_stats.signed_median_ms);
    var robust_sigma_ms = timing_stats.robust_sigma_ms;
    var frame_ratio_median = array_length(frame_ratios) > 0
        ? median_array(frame_ratios)
        : undefined;
    var maximum_single_step_ms =
        array_length(step_durations_ms) > 0 ? 0 : undefined;
    for (
        var step_duration_i = 0;
        step_duration_i < array_length(step_durations_ms);
        step_duration_i++
    ) {
        maximum_single_step_ms = max(
            maximum_single_step_ms,
            step_durations_ms[step_duration_i]
        );
    }
    var hitch_count = 0;
    var maximum_single_step_ratio =
        array_length(frame_ratios) > 0 ? 0 : undefined;
    for (var frame_ratio_i = 0; frame_ratio_i < array_length(frame_ratios); frame_ratio_i++) {
        maximum_single_step_ratio = max(
            maximum_single_step_ratio,
            frame_ratios[frame_ratio_i]
        );
        if (
            frame_ratios[frame_ratio_i] >
            session_config.holdout_gate_hitch_ratio_threshold
        ) {
            hitch_count += 1;
        }
    }
    var hitch_rate_percent = array_length(frame_ratios) > 0
        ? (hitch_count / array_length(frame_ratios)) * 100
        : undefined;
    var lane_samples_sufficient = true;
    var maximum_lane_absolute_median_ms = 0;
    for (var lane_stats_i = 0; lane_stats_i < array_length(lane_timing_stats); lane_stats_i++) {
        var lane_stats = lane_timing_stats[lane_stats_i].timing_stats;
        if (
            lane_stats.sample_count <
            session_config.holdout_min_numeric_samples_per_lane
        ) {
            lane_samples_sufficient = false;
        }
        if (!is_undefined(lane_stats.signed_median_ms)) {
            maximum_lane_absolute_median_ms = max(
                maximum_lane_absolute_median_ms,
                abs(lane_stats.signed_median_ms)
            );
        }
    }
    var block_samples_sufficient = true;
    var maximum_block_absolute_median_ms = 0;
    var minimum_block_median_ms = 1000000000;
    var maximum_block_median_ms = -1000000000;
    for (
        var block_stats_i = 0;
        block_stats_i < array_length(block_timing_stats);
        block_stats_i++
    ) {
        var block_stats = block_timing_stats[block_stats_i].timing_stats;
        if (
            block_stats.sample_count <
            session_config.holdout_min_numeric_samples_per_block
        ) {
            block_samples_sufficient = false;
        }
        if (!is_undefined(block_stats.signed_median_ms)) {
            maximum_block_absolute_median_ms = max(
                maximum_block_absolute_median_ms,
                abs(block_stats.signed_median_ms)
            );
            minimum_block_median_ms = min(
                minimum_block_median_ms,
                block_stats.signed_median_ms
            );
            maximum_block_median_ms = max(
                maximum_block_median_ms,
                block_stats.signed_median_ms
            );
        }
    }
    var block_median_span_ms =
        minimum_block_median_ms >= 1000000000 ||
        maximum_block_median_ms <= -1000000000
        ? undefined
        : maximum_block_median_ms - minimum_block_median_ms;
    var candidate_correction_ms = abs(
        calibration_state.pending_offset -
        calibration_state.initial_music_offset
    );
    var holdout_tested_music_component_ms =
        holdout_snapshot_music_offset_ms +
        holdout_snapshot_live_offset_ms;
    var candidate_snapshot_error_ms =
        holdout_tested_music_component_ms -
        calibration_state.pending_offset;
    var association_gate_max_correction_ms =
        calibration_state.density_context.association_gate_max_correction_ms;
    var errors = [];

    if (failed) {
        array_push(errors, "partida_encerrada_por_falha");
    }
    if (human_bot_enabled && !use_validation_driver) {
        array_push(errors, "bot_humano_ativo");
    }
    if (experiment_mode_active && !experiment_preflight.passed) {
        array_push(errors, "preflight_experimental_invalido");
    }
    if (!holdout_boundary_valid) {
        array_push(errors, "fronteira_holdout_invalida");
    }
    if (!calibration_state.complete || !calibration_state.pending_offset_ready) {
        array_push(errors, "candidato_fino_incompleto");
    }
    // A ausencia de ID nao invalida a correcao dentro do processo; ela apenas
    // muda a politica de destino para cache de sessao, nunca para o INI.
    if (!calibration_state.density_context.auto_viable_full_range) {
        array_push(errors, "chart_sem_capacidade_segura_para_faixa_declarada");
    }
    // O nearest-note so identifica o alvo sem alias ate este limite, calculado
    // sobre aquisicao + holdout. Fora dele, uma mediana pequena pode pertencer
    // a nota vizinha da mesma lane e nao autoriza persistencia.
    if (
        candidate_correction_ms >
        association_gate_max_correction_ms
    ) {
        array_push(errors, "candidato_excede_faixa_de_associacao_do_chart");
    }
    if (!holdout_snapshot_initialized) {
        array_push(errors, "holdout_nao_congelado");
    }
    if (
        !holdout_snapshot_initialized ||
        abs(candidate_snapshot_error_ms) >
        session_config.holdout_candidate_snapshot_tolerance_ms
    ) {
        array_push(errors, "holdout_nao_testou_o_candidato_persistente");
    }
    if (holdout_timeline_mismatch_count > 0) {
        array_push(errors, "holdout_alterado_apos_congelamento");
    }
    if (outcome_count < holdout_note_count) {
        array_push(errors, "holdout_incompleto");
    }
    if (timing_stats.sample_count < session_config.holdout_min_numeric_samples) {
        array_push(errors, "amostras_numericas_insuficientes");
    }
    if (
        is_undefined(absolute_median_ms) ||
        absolute_median_ms > session_config.holdout_gate_max_abs_median_ms
    ) {
        array_push(errors, "mediana_residual_acima_do_limite");
    }
    if (
        is_undefined(robust_sigma_ms) ||
        robust_sigma_ms > session_config.holdout_gate_max_robust_sigma_ms
    ) {
        array_push(errors, "dispersao_residual_acima_do_limite");
    }
    if (!lane_samples_sufficient) {
        array_push(errors, "amostras_por_lane_insuficientes");
    }
    if (
        maximum_lane_absolute_median_ms >
        session_config.holdout_gate_max_lane_abs_median_ms
    ) {
        array_push(errors, "mediana_residual_por_lane_acima_do_limite");
    }
    if (!block_samples_sufficient) {
        array_push(errors, "amostras_por_bloco_temporal_insuficientes");
    }
    if (
        maximum_block_absolute_median_ms >
        session_config.holdout_gate_max_block_abs_median_ms
    ) {
        array_push(errors, "mediana_residual_por_bloco_acima_do_limite");
    }
    if (
        is_undefined(block_median_span_ms) ||
        block_median_span_ms >
            session_config.holdout_gate_max_block_median_span_ms
    ) {
        array_push(errors, "deriva_entre_blocos_acima_do_limite");
    }
    if (
        is_undefined(frame_ratio_median) ||
        frame_ratio_median >
            session_config.holdout_gate_max_median_frame_ratio
    ) {
        array_push(errors, "regime_de_frames_instavel");
    }
    if (
        is_undefined(hitch_rate_percent) ||
        hitch_rate_percent >
            session_config.holdout_gate_max_hitch_rate_percent
    ) {
        array_push(errors, "taxa_de_hitches_acima_do_limite");
    }
    if (
        is_undefined(maximum_single_step_ms) ||
        maximum_single_step_ms >
            session_config.holdout_gate_max_single_step_ms
    ) {
        array_push(errors, "step_individual_acima_da_janela_de_julgamento");
    }
    if (
        is_undefined(miss_rate_percent) ||
        miss_rate_percent > session_config.holdout_gate_max_miss_rate_percent
    ) {
        array_push(errors, "taxa_de_miss_acima_do_limite");
    }
    if (
        is_undefined(pg_rate_percent) ||
        pg_rate_percent < session_config.holdout_gate_min_pg_rate_percent
    ) {
        array_push(errors, "taxa_perfect_great_abaixo_do_limite");
    }
    if (
        is_undefined(pg_wilson_lower_percent) ||
        pg_wilson_lower_percent <
            session_config.holdout_gate_min_pg_wilson_lower_percent
    ) {
        array_push(errors, "limite_wilson_perfect_great_abaixo_do_minimo");
    }
    if (
        is_undefined(miss_wilson_upper_percent) ||
        miss_wilson_upper_percent >
            session_config.holdout_gate_max_miss_wilson_upper_percent
    ) {
        array_push(errors, "limite_wilson_miss_acima_do_maximo");
    }
    if (use_validation_driver && validation_driver_association_mismatch_count > 0) {
        array_push(errors, "associacao_do_driver_incorreta");
    }
    if (loaded_offset_revalidation_active) {
        // Fine e holdout nao apagam silenciosamente a obrigacao de confirmar ou
        // quarentenar um M carregado. Enquanto a decisao estiver aberta, nenhuma
        // nova escrita automatica e autorizada.
        array_push(errors, "revalidacao_offset_carregado_incompleta");
    }

    return {
        evaluated: true,
        passed: array_length(errors) == 0,
        reason: array_length(errors) == 0 ? "ok" : errors[0],
        errors: errors,
        rule_kind: "engineering_provisional",
        source: use_validation_driver ? "technical_validation_driver" : "human_manual_input",
        // Campo legado preservado; agora significa o par declarativo completo.
        context_fingerprinted: calibration_context_persistence_eligible,
        context_has_declared_device_id: calibration_has_declared_device_context,
        context_has_declared_presentation_id:
            calibration_has_declared_presentation_context,
        context_persistence_eligible:
            calibration_context_persistence_eligible,
        context_identity_source:
            calibration_context_snapshot.context_identity_source,
        context_hardware_verified:
            calibration_context_snapshot.context_hardware_verified,
        calibration_context_contract_id:
            calibration_context_snapshot.calibration_context_contract_id,
        device_context_id: calibration_context_snapshot.device_context_id,
        presentation_context_id:
            calibration_context_snapshot.presentation_context_id,
        player_context_id: calibration_context_snapshot.player_context_id,
        holdout_note_count: holdout_note_count,
        holdout_outcome_count: outcome_count,
        numeric_sample_count: timing_stats.sample_count,
        signed_median_ms: timing_stats.signed_median_ms,
        absolute_median_ms: absolute_median_ms,
        robust_sigma_ms: robust_sigma_ms,
        maximum_lane_absolute_median_ms:
            maximum_lane_absolute_median_ms,
        maximum_block_absolute_median_ms:
            maximum_block_absolute_median_ms,
        block_median_span_ms: block_median_span_ms,
        frame_ratio_median: frame_ratio_median,
        maximum_single_step_ms: maximum_single_step_ms,
        maximum_single_step_ratio: maximum_single_step_ratio,
        hitch_count: hitch_count,
        hitch_rate_percent: hitch_rate_percent,
        pg_rate_percent: pg_rate_percent,
        miss_rate_percent: miss_rate_percent,
        pg_wilson_lower_percent: pg_wilson_lower_percent,
        miss_wilson_upper_percent: miss_wilson_upper_percent,
        input_miss_count: input_misses,
        automatic_miss_count: automatic_misses,
        maximum_absolute_median_ms: session_config.holdout_gate_max_abs_median_ms,
        maximum_robust_sigma_ms: session_config.holdout_gate_max_robust_sigma_ms,
        minimum_numeric_samples_per_lane:
            session_config.holdout_min_numeric_samples_per_lane,
        maximum_lane_absolute_median_limit_ms:
            session_config.holdout_gate_max_lane_abs_median_ms,
        temporal_block_count:
            session_config.holdout_temporal_block_count,
        minimum_numeric_samples_per_block:
            session_config.holdout_min_numeric_samples_per_block,
        maximum_block_absolute_median_limit_ms:
            session_config.holdout_gate_max_block_abs_median_ms,
        maximum_block_median_span_ms:
            session_config.holdout_gate_max_block_median_span_ms,
        hitch_ratio_threshold:
            session_config.holdout_gate_hitch_ratio_threshold,
        maximum_hitch_rate_percent:
            session_config.holdout_gate_max_hitch_rate_percent,
        maximum_median_frame_ratio:
            session_config.holdout_gate_max_median_frame_ratio,
        maximum_single_step_limit_ms:
            session_config.holdout_gate_max_single_step_ms,
        input_context_id: calibration_context_snapshot.input_context_id,
        timing_context_id: calibration_context_snapshot.timing_context_id,
        maximum_miss_rate_percent: session_config.holdout_gate_max_miss_rate_percent,
        minimum_pg_rate_percent: session_config.holdout_gate_min_pg_rate_percent,
        minimum_pg_wilson_lower_percent:
            session_config.holdout_gate_min_pg_wilson_lower_percent,
        maximum_miss_wilson_upper_percent:
            session_config.holdout_gate_max_miss_wilson_upper_percent,
        minimum_numeric_samples: session_config.holdout_min_numeric_samples,
        initial_music_offset_ms: calibration_state.initial_music_offset,
        candidate_offset_ms: calibration_state.pending_offset,
        candidate_correction_ms: candidate_correction_ms,
        holdout_tested_music_component_ms: holdout_tested_music_component_ms,
        candidate_snapshot_error_ms: candidate_snapshot_error_ms,
        candidate_snapshot_tolerance_ms: session_config.holdout_candidate_snapshot_tolerance_ms,
        candidate_snapshot_matches_pending:
            holdout_snapshot_initialized &&
            abs(candidate_snapshot_error_ms) <=
            session_config.holdout_candidate_snapshot_tolerance_ms,
        association_gate_max_correction_ms: association_gate_max_correction_ms,
        boundary_gap_ms: holdout_boundary_gap_ms,
        boundary_required_gap_ms: holdout_boundary_required_gap_ms,
        boundary_valid: holdout_boundary_valid,
        timeline_mismatch_count: holdout_timeline_mismatch_count,
        association_mismatch_count: use_validation_driver ? validation_driver_association_mismatch_count : 0,
        lane_timing_stats: lane_timing_stats,
        block_timing_stats: block_timing_stats
    };
};

/// @function apply_pending_auto_calibration_result
/// @description Aplica no fim da sessao a estimativa final coletada passivamente.
apply_pending_auto_calibration_result = function(failed = false) {
    if (!auto_calibration_enabled || !is_struct(calibration_state)) {
        return;
    }

    if (!calibration_state.complete || !calibration_state.pending_offset_ready || calibration_state.result_saved) {
        return;
    }

    var holdout_validation = evaluate_auto_calibration_holdout(failed);
    calibration_state.holdout_validation = holdout_validation;
    if (!holdout_validation.passed) {
        calibration_state.inconclusive = true;
        calibration_state.pending_offset_ready = false;
        calibration_state.result_saved = false;
        calibration_state.last_update_text =
            "Candidato descartado pelo holdout: " +
            holdout_validation.reason +
            ".";

        // Nenhum ajuste automatico reprovado pode vazar para a proxima sessao.
        if (is_struct(profile_monitor_state) && profile_monitor_state.persist_pending) {
            offset_perfil = profile_monitor_state.start_offset;
            global.offset_perfil = offset_perfil;
            profile_monitor_state.current_offset = offset_perfil;
            profile_monitor_state.target_offset = offset_perfil;
            profile_monitor_state.persist_pending = false;
        }

        calibration_experiment_log_write("auto_calibration_holdout_rejected", {
            chart_id: chart_id,
            chart_file: chart_file,
            pending_offset_ms: calibration_state.pending_offset,
            holdout_validation: holdout_validation
        });
        return;
    }

    if (!calibration_context_persistence_eligible) {
        set_auto_calibration_offset(
            calibration_state.pending_offset,
            false
        );
        calibration_register_session_offset(
            chart_id,
            calibration_state.pending_offset
        );
        calibration_state.live_session_offset = 0;
        calibration_state.live_session_target_offset = 0;
        calibration_state.pending_offset_ready = false;
        calibration_state.result_saved = false;
        calibration_state.session_result_applied = true;
        calibration_state.persistence_error = "";
        var missing_context_label =
            !calibration_has_declared_device_context &&
            !calibration_has_declared_presentation_context
            ? "saida e apresentacao"
            : (
                !calibration_has_declared_device_context
                ? "saida"
                : "apresentacao"
            );
        calibration_state.last_update_text =
            "Candidato aprovado e mantido apenas nesta execucao; falta contexto declarado de " +
            missing_context_label +
            ".";
        calibration_experiment_log_write(
            "auto_calibration_session_result_applied",
            {
                chart_id: chart_id,
                chart_file: chart_file,
                offset_auto_musica_ms: offset_auto_musica,
                persistence_mode: "session_only",
                device_context_id:
                    calibration_context_snapshot.device_context_id,
                presentation_context_id:
                    calibration_context_snapshot.presentation_context_id,
                context_persistence_eligible: false,
                calibration_context_contract_id:
                    calibration_context_snapshot.calibration_context_contract_id,
                missing_context: missing_context_label
            }
        );
        return;
    }

    if (calibration_should_defer_music_offset_for_profile(calibration_state, profile_monitor_state)) {
        calibration_state.pending_offset_ready = false;
        calibration_state.result_saved = true;
        calibration_state.last_update_text = "Offset da musica mantido; correcao consolidada como perfil de contexto.";
        show_debug_message("[auto] Offset da musica mantido para evitar dupla correcao com perfil de contexto.");
        calibration_experiment_log_write("auto_calibration_deferred_by_profile", {
            chart_id: chart_id,
            chart_file: chart_file,
            offset_auto_musica_ms: offset_auto_musica,
            pending_offset_ms: calibration_state.pending_offset,
            profile_context_offset_ms: calibration_state.profile_context_offset,
            profile_resolution_source: calibration_state.profile_resolution_source,
            profile_monitor_persist_pending: is_struct(profile_monitor_state) && profile_monitor_state.persist_pending,
            profile_monitor_target_offset_ms: is_struct(profile_monitor_state) ? profile_monitor_state.target_offset : undefined
        });
        return;
    }

    var previous_auto_offset = offset_auto;
    var previous_music_offset = offset_auto_musica;
    set_auto_calibration_offset(calibration_state.pending_offset);
    var persistence_verified = save_auto_calibration_offset();
    if (!persistence_verified) {
        set_auto_calibration_offset_pair(
            previous_auto_offset,
            previous_music_offset
        );
        // O rollback tambem precisa chegar ao INI; restaurar apenas o cache
        // deixaria a proxima execucao contaminada pelo candidato rejeitado.
        options_save_settings();
        var rollback_verified = calibration_verify_chart_offset_on_disk(
            chart_id,
            previous_auto_offset,
            previous_music_offset
        );
        calibration_state.persistence_error = rollback_verified
            ? "ini_write_verification_failed_rollback_ok"
            : "ini_write_verification_failed_rollback_failed";
        calibration_state.pending_offset_ready = true;
        calibration_state.result_saved = false;
        calibration_state.last_update_text = rollback_verified
            ? "Falha ao persistir candidato; offset anterior restaurado e verificado."
            : "Falha critica: persistencia e rollback do INI nao foram verificados.";
        calibration_experiment_log_write("auto_calibration_persistence_failed", {
            chart_id: chart_id,
            chart_file: chart_file,
            pending_offset_ms: calibration_state.pending_offset,
            restored_auto_offset_ms: previous_auto_offset,
            restored_offset_ms: previous_music_offset,
            rollback_verified: rollback_verified,
            error: calibration_state.persistence_error
        });
        return;
    }
    calibration_state.persistence_error = "";
    // O candidato persistido ja incorpora o deslocamento temporario da sessao.
    // Zerar L evita que o relatorio final apresente M+L como dupla correcao.
    calibration_state.live_session_offset = 0;
    calibration_state.live_session_target_offset = 0;
    calibration_state.pending_offset_ready = false;
    calibration_state.result_saved = true;
    calibration_state.last_update_text = "Offset aplicado ao fim da sessao: " + string_format(offset_auto_musica, 0, 2) + " ms";
    show_debug_message("[auto] Offset final aplicado para " + string(chart_id) + ": " + string_format(offset_auto_musica, 0, 2) + " ms");
};

/// @function register_auto_calibration_sample
/// @description Alimenta o estado de auto calibracao da musica atual.
register_auto_calibration_sample = function(
    diff_ms,
    judgement_result,
    lane_value,
    current_time_ms,
    active_profile_offset_at_hit = undefined,
    live_session_offset_at_hit = undefined,
    music_offset_at_hit = undefined,
    sample_chart_time_ms = undefined,
    sample_timeline_version = undefined
) {
    if (!auto_calibration_enabled || calibration_state.complete) {
        return false;
    }

    if (!calibration_state.preflight_passed) {
        calibration_state.last_update_text =
            "Auto bloqueado pelo preflight: " +
            string(calibration_state.density_context.eligible_anchor_count) +
            "/" +
            string(calibration_state.density_context.required_anchor_count) +
            " ancoras elegiveis.";
        return false;
    }

    var offset_auto_at_hit = is_undefined(music_offset_at_hit) ? offset_auto_musica : music_offset_at_hit;
    var active_profile_offset = is_undefined(active_profile_offset_at_hit) ? get_active_profile_offset() : active_profile_offset_at_hit;
    var live_session_offset = is_undefined(live_session_offset_at_hit) ? get_live_session_offset() : live_session_offset_at_hit;
    var residual_diff = calibration_music_residual_from_diff(diff_ms, offset_auto_at_hit, live_session_offset);
    var density_anchor_time_ms = is_undefined(sample_chart_time_ms)
        ? current_time_ms
        : sample_chart_time_ms;
    var evidence_timeline_version = is_undefined(sample_timeline_version)
        ? calibration_timeline_version
        : sample_timeline_version;
    var density_check = calibration_density_check_sample(
        calibration_state.density_context,
        density_anchor_time_ms,
        true,
        lane_value
    );

    if (!density_check.accepted) {
        var density_reject_reason =
            !match_report_read(
                density_check,
                "association_anchor_allowed",
                true
            )
            ? "ancora_sem_associacao_local_segura"
            : (
                !match_report_read(
                    density_check,
                    "lane_anchor_allowed",
                    true
                )
                ? "lane_nao_representativa_do_onset"
                : "chart_density"
            );
        calibration_experiment_log_write("auto_calibration_sample", {
            chart_id: chart_id,
            lane: lane_value,
            song_time_ms: current_time_ms,
            density_anchor_time_ms: density_anchor_time_ms,
            diff_ms: diff_ms,
            residual_diff_ms: residual_diff,
            judgement: judgement_result,
            accepted: false,
            buffer_type: "none",
            reject_reason: density_reject_reason,
            density_events_per_second: density_check.density,
            density_threshold: density_check.threshold,
            offset_auto_musica_at_hit_ms: offset_auto_at_hit,
            offset_perfil_at_hit_ms: active_profile_offset,
            offset_live_session_at_hit_ms: live_session_offset
        });
        calibration_state.last_update_text =
            density_reject_reason == "lane_nao_representativa_do_onset"
            ? "Amostra ignorada: outra lane representa este onset."
            : (
                density_reject_reason ==
                    "ancora_sem_associacao_local_segura"
                ? "Amostra ignorada: ancora sem associacao local segura."
                : "Amostra ignorada por densidade: " +
                    string_format(density_check.density, 0, 2) +
                    " > " +
                    string_format(density_check.threshold, 0, 2) +
                    " ev/s"
            );
        return false;
    }

    // Notas ja spawnadas conservam o alvo antigo por design. Depois de um
    // ajuste, elas continuam jogaveis, mas nao podem confirmar o novo regime.
    if (
        evidence_timeline_version < calibration_timeline_version ||
        evidence_timeline_version < calibration_state.fine_epoch_timeline_version
    ) {
        calibration_experiment_log_write("auto_calibration_sample", {
            chart_id: chart_id,
            lane: lane_value,
            song_time_ms: current_time_ms,
            density_anchor_time_ms: density_anchor_time_ms,
            diff_ms: diff_ms,
            residual_diff_ms: residual_diff,
            judgement: judgement_result,
            accepted: false,
            buffer_type: "none",
            reject_reason: "snapshot_temporal_obsoleto",
            sample_timeline_version: evidence_timeline_version,
            required_timeline_version: calibration_timeline_version
        });
        return false;
    }

    // Um onset pode contribuir com no maximo uma evidencia, independentemente
    // de quantas lanes existam no acorde ou de cair no buffer fino/grosso.
    var density_cfg = calibration_get_density_config();
    if (
        density_anchor_time_ms - calibration_state.last_calibration_onset_time_ms <
        density_cfg.min_anchor_gap_ms
    ) {
        calibration_experiment_log_write("auto_calibration_sample", {
            chart_id: chart_id,
            lane: lane_value,
            song_time_ms: current_time_ms,
            density_anchor_time_ms: density_anchor_time_ms,
            diff_ms: diff_ms,
            residual_diff_ms: residual_diff,
            judgement: judgement_result,
            accepted: false,
            buffer_type: "none",
            reject_reason: "onset_repetido_ou_fora_de_ordem"
        });
        return false;
    }
    // A tentativa e reservada antes do buffer: outra lane do mesmo acorde nao
    // pode contornar uma rejeicao de densidade curta usando o outro buffer.
    calibration_state.last_calibration_onset_time_ms = density_anchor_time_ms;

    var fine_sample = judgement_result == "Perfect" || judgement_result == "Great";
    if (
        !fine_sample &&
        calibration_state.coarse_adjustment_count >=
            calibration_get_milestone_config().coarse_max_adjustment_count
    ) {
        calibration_experiment_log_write("auto_calibration_sample", {
            chart_id: chart_id,
            lane: lane_value,
            song_time_ms: current_time_ms,
            density_anchor_time_ms: density_anchor_time_ms,
            diff_ms: diff_ms,
            residual_diff_ms: residual_diff,
            judgement: judgement_result,
            accepted: false,
            buffer_type: "coarse_temporary_only",
            reject_reason: "limite_de_recentramento_coarse_atingido",
            coarse_adjustment_count:
                calibration_state.coarse_adjustment_count,
            coarse_adjustment_limit:
                calibration_get_milestone_config().coarse_max_adjustment_count
        });
        return false;
    }
    var target_buffer = fine_sample ? calibration_state : calibration_state.coarse_state;
    var sample_added = diff_buffer_push(
        residual_diff,
        current_time_ms,
        judgement_result,
        lane_value,
        global.lane_count,
        target_buffer,
        !fine_sample
    );

    if (!sample_added) {
        calibration_experiment_log_write("auto_calibration_sample", {
            chart_id: chart_id,
            lane: lane_value,
            song_time_ms: current_time_ms,
            density_anchor_time_ms: density_anchor_time_ms,
            diff_ms: diff_ms,
            residual_diff_ms: residual_diff,
            judgement: judgement_result,
            accepted: false,
            buffer_type: fine_sample ? "fine" : "coarse",
            reject_reason: "quality_filter",
            density_events_per_second: density_check.density,
            density_threshold: density_check.threshold,
            offset_auto_musica_at_hit_ms: offset_auto_at_hit,
            offset_perfil_at_hit_ms: active_profile_offset,
            offset_live_session_at_hit_ms: live_session_offset
        });
        return false;
    }

    var temporary_adjustment = {
        changed: false,
        adjustment_ms: 0,
        offset_ms: get_live_session_offset(),
        target_ms: 0,
        reason: ""
    };

    // Bad/Miss por input/Observed servem apenas para aquisicao grossa temporaria.
    if (!fine_sample) {
        var coarse_result = calibration_process_coarse_observations(calibration_state.coarse_state);
        calibration_state.last_coarse_result = coarse_result;

        if (coarse_result.ready && coarse_result.reliable) {
            temporary_adjustment = calibration_apply_temporary_session_offset(
                calibration_state,
                coarse_result.candidate_offset_ms - offset_auto_musica,
                false,
                calibration_get_session_offset_config().max_shift_ms
            );
            calibration_state.coarse_adjustment_count += temporary_adjustment.changed ? 1 : 0;
            if (temporary_adjustment.changed) {
                advance_calibration_timeline("coarse_session_offset");
                calibration_reset_fine_evidence(
                    calibration_state,
                    0,
                    calibration_timeline_version,
                    "coarse_session_offset"
                );
            }
            calibration_state.last_update_text =
                "Aquisicao ampla: ajuste temporario " +
                format_signed_ms(temporary_adjustment.adjustment_ms) +
                "; persistencia exige 32 Perfect/Great confiaveis.";
        } else {
            calibration_state.last_update_text =
                "Aquisicao ampla: " +
                string(array_length(calibration_state.coarse_state.diff_buffer)) +
                "/" +
                string(calibration_get_milestone_config().coarse_sample_target) +
                " observacoes; nenhuma persistencia.";
        }

        calibration_experiment_log_write("auto_calibration_sample", {
            chart_id: chart_id,
            lane: lane_value,
            song_time_ms: current_time_ms,
            density_anchor_time_ms: density_anchor_time_ms,
            diff_ms: diff_ms,
            residual_diff_ms: residual_diff,
            judgement: judgement_result,
            accepted: true,
            buffer_type: "coarse_temporary_only",
            persistence_eligible: false,
            coarse_result: coarse_result,
            density_events_per_second: density_check.density,
            density_threshold: density_check.threshold,
            offset_auto_musica_at_hit_ms: offset_auto_at_hit,
            offset_perfil_at_hit_ms: active_profile_offset,
            offset_live_session_at_hit_ms: live_session_offset,
            offset_live_session_after_ms: get_live_session_offset(),
            temporary_adjustment_ms: temporary_adjustment.adjustment_ms
        });
        return true;
    }

    var progress = calibration_process_milestones(calibration_state, offset_auto_musica, true);
    var progress_confidence = calibration_state.last_confidence;
    // O primeiro marco Fine e burn-in: suas seis evidencias nunca entram na
    // confirmacao. Mesmo dentro do deadband, o marco final exige 32 novas.
    if (progress.changed && !progress.completed) {
        temporary_adjustment = calibration_apply_temporary_session_offset(
            calibration_state,
            progress.offset_auto - offset_auto_musica,
            false,
            calibration_get_session_offset_config().max_shift_ms
        );
        if (temporary_adjustment.changed) {
            advance_calibration_timeline("fine_session_offset");
        }
        calibration_reset_fine_evidence(
            calibration_state,
            array_length(calibration_state.milestones) - 1,
            calibration_timeline_version,
            temporary_adjustment.changed
                ? "fine_session_offset"
                : "fine_burn_in_discarded"
        );
        calibration_state.last_update_text +=
            " | Ajuste temporario: " +
            string_format(calibration_state.live_session_offset, 0, 2) +
            " ms.";
    } else if (progress.completed) {
        // O holdout precisa testar exatamente M_pending. Aplicamos esse
        // componente apenas a notas futuras; a fronteira dedicada impede
        // contaminacao entre aquisicao e validacao.
        temporary_adjustment = calibration_apply_temporary_session_offset(
            calibration_state,
            progress.offset_auto - offset_auto_musica,
            false,
            calibration_get_session_offset_config().max_shift_ms,
            0
        );
        if (temporary_adjustment.changed) {
            advance_calibration_timeline("fine_candidate_for_holdout");
        }
        calibration_state.last_update_text +=
            " | Candidato aplicado future-only para o holdout: " +
            string_format(
                offset_auto_musica + calibration_state.live_session_offset,
                0,
                2
            ) +
            " ms.";
    } else if (!is_struct(calibration_state.last_confidence) || !struct_exists(calibration_state.last_confidence, "reason")) {
        calibration_state.last_update_text = "Amostras finas: " + string(array_length(calibration_state.diff_buffer));
    }

    calibration_experiment_log_write("auto_calibration_sample", {
        chart_id: chart_id,
        lane: lane_value,
        song_time_ms: current_time_ms,
        density_anchor_time_ms: density_anchor_time_ms,
        diff_ms: diff_ms,
        residual_diff_ms: residual_diff,
        judgement: judgement_result,
        accepted: true,
        buffer_type: "fine_persistence_candidate",
        persistence_eligible: progress.completed,
        density_events_per_second: density_check.density,
        density_threshold: density_check.threshold,
        samples_in_buffer: array_length(calibration_state.diff_buffer),
        stage_index: calibration_state.stage,
        milestone_changed: progress.changed,
        completed: progress.completed,
        confidence: progress_confidence,
        pending_offset_ms: calibration_state.pending_offset,
        offset_auto_musica_at_hit_ms: offset_auto_at_hit,
        offset_auto_musica_after_ms: offset_auto_musica,
        offset_perfil_at_hit_ms: active_profile_offset,
        offset_live_session_at_hit_ms: live_session_offset,
        offset_live_session_after_ms: get_live_session_offset(),
        temporary_adjustment_ms: temporary_adjustment.adjustment_ms,
        temporary_adjustment_reason: temporary_adjustment.reason
    });

    if (progress.completed && !calibration_state.result_saved) {
        show_debug_message("[auto] Calibracao concluida; aguardando fim da sessao para salvar.");
    }
    return true;
};

/// @function register_profile_sample
/// @description Tenta reaproveitar ou aprender um perfil global de offset.
register_profile_sample = function(diff_ms, judgement_result, lane_value, current_time_ms, active_profile_offset_at_hit = undefined, live_session_offset_at_hit = undefined) {
    var density_check = calibration_density_check_sample(calibration_density_context, current_time_ms, false);
    if (!density_check.accepted) {
        return;
    }

    if (judgement_result != "Perfect" && judgement_result != "Great") {
        return;
    }

    var active_profile_offset = is_undefined(active_profile_offset_at_hit) ? get_active_profile_offset() : active_profile_offset_at_hit;
    var live_session_offset = is_undefined(live_session_offset_at_hit) ? get_live_session_offset() : live_session_offset_at_hit;
    var profile_sample_value = calibration_profile_context_from_diff(diff_ms, active_profile_offset, live_session_offset);

    calibration_profile_observation_record_sample(profile_observation_state, profile_sample_value, current_time_ms);

    if (!auto_calibration_enabled || !session_config.enable_legacy_unfingerprinted_profiles) {
        return;
    }

    if (profile_match_applied) {
        var monitor_result = calibration_profile_monitor_update(profile_monitor_state, profile_sample_value, offset_perfil);
        handle_profile_monitor_result(monitor_result, lane_value, current_time_ms);
        return;
    }

    var sample_added = scr_profiles_record_sample(
        profile_learning_state,
        profile_sample_value,
        current_time_ms,
        judgement_result,
        lane_value,
        global.lane_count
    );

    if (!sample_added) {
        return;
    }

    var profile_result = scr_profiles_finalize_learning(profile_learning_state);
    if (!profile_result.ready) {
        return;
    }

    profile_match_applied = true;

    var resolved_profile_offset = undefined;
    var resolved_profile_source = "";

    if (profile_result.matched) {
        resolved_profile_offset = profile_result.match.offset_ms;
        resolved_profile_source = "matched";
        show_debug_message("[perfil] Perfil reutilizado para observacao: " + string_format(resolved_profile_offset, 0, 2) + " ms");
    } else if (struct_exists(profile_result, "learned")) {
        resolved_profile_offset = profile_result.learned.offset_ms;
        resolved_profile_source = "learned";
        show_debug_message("[perfil] Novo perfil aprendido para observacao: " + string_format(resolved_profile_offset, 0, 2) + " ms");
    }

    if (is_undefined(resolved_profile_offset)) {
        return;
    }

    calibration_state.profile_resolved_this_session = true;
    calibration_state.profile_resolution_source = resolved_profile_source;
    calibration_state.profile_context_offset = resolved_profile_offset;

    if (!calibration_state.started_with_profile) {
        calibration_state.music_offset_deferred_by_profile = true;
    }

    profile_monitor_state = calibration_profile_monitor_create(
        resolved_profile_offset,
        offset_perfil,
        profile_monitor_config,
        profile_learning_state.diff_buffer
    );
    profile_monitor_state.enabled = profile_monitor_enabled && profile_monitor_state.enabled;
    profile_monitor_state.persist_pending = abs(profile_monitor_state.target_offset - offset_perfil) > profile_monitor_config.micro_adjust_deadband_ms;
    global.current_profile_monitor_state = profile_monitor_state;

    calibration_experiment_log_write("profile_monitor_defined", {
        chart_id: chart_id,
        chart_file: chart_file,
        source: resolved_profile_source,
        offset_perfil_ms: offset_perfil,
        profile_offset_ms: profile_monitor_state.profile_offset,
        target_offset_ms: profile_monitor_state.target_offset,
        observed_offset_ms: profile_monitor_state.observed_offset,
        jitter_ms: profile_monitor_state.jitter_ms,
        sample_count: array_length(profile_learning_state.diff_buffer),
        monitor_state: calibration_profile_monitor_state_name(profile_monitor_state.state),
        offset_live_session_ms: get_live_session_offset(),
        music_offset_deferred_by_profile: calibration_state.music_offset_deferred_by_profile
    });

    options_save_settings();
};

/// @function calculate_results
/// @description Consolida accuracy, score e rank finais.
calculate_results = function(failed) {
    var results = judgement_calculate_results(judgement_state, failed, total_notes);
    final_accuracy = results.accuracy;
    final_score = results.score;
    final_rank = results.rank;
};

/// @function prepare_fix_offset_result
/// @description Calcula a sugestao de fix offset para a tela final sem aplicar automaticamente.
prepare_fix_offset_result = function() {
    fix_offset_result_available = false;
    fix_offset_result_applied = false;
    fix_offset_average_diff = undefined;
    fix_offset_preview_offset = offset_global_jogador;
    fix_offset_status_text = "";

    if (!fix_offset_state.enabled) {
        fix_offset_status_text = "Fix offset: ative nas opcoes para coletar amostras.";
        return;
    }

    var average_diff = calibration_fix_offset_calculate_average(fix_offset_state);
    if (is_undefined(average_diff)) {
        var sample_count = array_length(fix_offset_state.samples);
        fix_offset_status_text = "Fix offset: amostras insuficientes (" + string(sample_count) + "/" + string(fix_offset_state.config.min_hits) + ").";
        show_debug_message("[fix offset] Amostras insuficientes para sugerir correcao.");
        return;
    }

    fix_offset_average_diff = average_diff;
    fix_offset_preview_offset = calibration_fix_offset_apply_average(fix_offset_state, average_diff, global.offset_global_jogador);
    fix_offset_result_available = true;
    fix_offset_status_text = "Correção sugerida: " + format_signed_ms(fix_offset_preview_offset - offset_global_jogador);
    show_debug_message("[fix offset] Sugestao pronta: " + string_format(fix_offset_preview_offset, 0, 2) + " ms");
};

/// @function build_match_report_context
/// @description Consolida todos os dados da partida atual em um contexto serializavel para TXT.
build_match_report_context = function(failed) {
    var density_context = is_struct(calibration_state) && is_struct(calibration_state.density_context)
        ? calibration_state.density_context
        : {};
    var profile_state = is_struct(profile_monitor_state) ? profile_monitor_state : {};
    var profile_observation = is_struct(profile_observation_state) ? profile_observation_state : {};
    var profile_applied_by_auto = auto_calibration_enabled && is_struct(profile_state) && profile_state.enabled && profile_state.has_profile;
    var fix_sample_count = is_struct(fix_offset_state) && is_array(fix_offset_state.samples)
        ? array_length(fix_offset_state.samples)
        : 0;
    var fix_min_hits = is_struct(fix_offset_state) && is_struct(fix_offset_state.config)
        ? fix_offset_state.config.min_hits
        : undefined;
    var timing_stats = match_report_calculate_timing_stats(timing_error_samples);
    var fixed_reference_timing_stats = match_report_calculate_timing_stats(fixed_reference_timing_error_samples);
    var holdout_timing_stats = match_report_calculate_timing_stats(holdout_timing_error_samples);
    var holdout_fixed_reference_timing_stats = match_report_calculate_timing_stats(holdout_fixed_reference_timing_error_samples);
    var manual_outcome_count =
        manual_judgement_counts.Perfect +
        manual_judgement_counts.Great +
        manual_judgement_counts.Bad +
        manual_judgement_counts.Miss +
        automatic_miss_count;
    var holdout_outcome_count =
        holdout_manual_judgement_counts.Perfect +
        holdout_manual_judgement_counts.Great +
        holdout_manual_judgement_counts.Bad +
        holdout_manual_judgement_counts.Miss +
        holdout_automatic_miss_count;
    var manual_pg_count = manual_judgement_counts.Perfect + manual_judgement_counts.Great;
    var holdout_pg_count = holdout_manual_judgement_counts.Perfect + holdout_manual_judgement_counts.Great;
    var manual_miss_count = input_miss_count + automatic_miss_count;
    var holdout_miss_count = holdout_input_miss_count + holdout_automatic_miss_count;
    var holdout_complete = holdout_note_count > 0 && holdout_outcome_count >= holdout_note_count;
    var primary_reason = "ok";
    if (!experiment_mode_active || !experiment_preflight.applicable) {
        primary_reason = "fora_de_coleta_experimental";
    } else if (validation_driver_enabled) {
        primary_reason = "validacao_tecnica_nao_humana";
    } else if (human_bot_enabled) {
        primary_reason = "bot_ativo";
    } else if (runtime_run_blocked || !experiment_preflight.passed) {
        primary_reason = "preflight_experimental_invalido";
    } else if (!holdout_boundary_valid) {
        primary_reason = "fronteira_holdout_invalida";
    } else if (!holdout_complete) {
        primary_reason = "holdout_incompleto";
    } else if (!holdout_snapshot_initialized || holdout_timeline_mismatch_count > 0) {
        primary_reason = "holdout_nao_congelado";
    } else if (holdout_onset_count < session_config.holdout_min_numeric_samples) {
        primary_reason = "onsets_independentes_insuficientes";
    } else if (holdout_timing_stats.sample_count < session_config.holdout_min_numeric_samples) {
        primary_reason = "amostras_numericas_insuficientes";
    }
    var primary_evaluable = primary_reason == "ok";
    var holdout_validation_snapshot = is_struct(calibration_state.holdout_validation)
        ? calibration_state.holdout_validation
        : {
            evaluated: false,
            passed: false,
            reason: "not_evaluated"
        };
    if (
        auto_calibration_enabled &&
        (
            !is_struct(holdout_validation_snapshot) ||
            !holdout_validation_snapshot.evaluated
        )
    ) {
        holdout_validation_snapshot = evaluate_auto_calibration_holdout(failed);
    }
    var current_attempt = variable_global_exists("match_report_attempt_index") ? global.match_report_attempt_index : 0;

    return {
        generated_at: date_datetime_string(date_current_datetime()),
        match_runtime_id: match_runtime_id,
        experiment: calibration_experiment_metadata_snapshot(),
        experiment_preflight: experiment_preflight,
        calibration_context: calibration_context_snapshot,
        initial_state: match_initial_state,
        final_state: capture_match_offset_state("fim"),
        chart_file: chart_file,
        chart_id: chart_id,
        chart_bpm: chart_bpm,
        lane_count: global.lane_count,
        total_notes: total_notes,
        chart_contract: {
            valid: chart_contract_valid,
            errors: chart_contract_errors,
            invalid_note_shape_count: chart_invalid_note_shape_count,
            invalid_lane_count: chart_invalid_lane_count,
            invalid_time_count: chart_invalid_time_count,
            note_past_audio_count: chart_note_past_audio_count,
            duplicate_lane_onset_count: chart_duplicate_lane_onset_count,
            audio_length_ms: song_state.length_ms,
            latest_safe_note_time_ms: chart_latest_safe_time_ms
        },
        song_time_ms: song_time,
        result: {
            failed: failed,
            rank: final_rank,
            accuracy_percent: final_accuracy * 100,
            score: final_score,
            life_percent: judgement_state.life * 100
        },
        judgement: {
            Perfect: get_judgement_count("Perfect"),
            Great: get_judgement_count("Great"),
            Bad: get_judgement_count("Bad"),
            Miss: get_judgement_count("Miss")
        },
        manual_judgement: {
            Perfect: manual_judgement_counts.Perfect,
            Great: manual_judgement_counts.Great,
            Bad: manual_judgement_counts.Bad,
            Miss_by_input: input_miss_count,
            Miss_automatic: automatic_miss_count,
            outcome_count: manual_outcome_count,
            pg_rate_percent: manual_outcome_count > 0 ? (manual_pg_count / manual_outcome_count) * 100 : undefined,
            miss_rate_percent: manual_outcome_count > 0 ? (manual_miss_count / manual_outcome_count) * 100 : undefined
        },
        timing_stats: timing_stats,
        fixed_reference_timing_stats: fixed_reference_timing_stats,
        holdout_timing_stats: holdout_timing_stats,
        holdout_fixed_reference_timing_stats: holdout_fixed_reference_timing_stats,
        primary_evaluation: {
            evaluable: primary_evaluable,
            reason: primary_reason,
            holdout_note_count: holdout_note_count,
            holdout_onset_count: holdout_onset_count,
            holdout_start_note_index: holdout_start_note_index,
            holdout_outcome_count: holdout_outcome_count,
            minimum_numeric_samples: session_config.holdout_min_numeric_samples,
            numeric_sample_count: holdout_timing_stats.sample_count,
            boundary_gap_ms: holdout_boundary_gap_ms,
            boundary_required_gap_ms: holdout_boundary_required_gap_ms,
            boundary_valid: holdout_boundary_valid,
            active_target_absolute_median_ms: is_undefined(holdout_timing_stats.signed_median_ms) ? undefined : abs(holdout_timing_stats.signed_median_ms),
            fixed_chart_absolute_median_ms: is_undefined(holdout_fixed_reference_timing_stats.signed_median_ms) ? undefined : abs(holdout_fixed_reference_timing_stats.signed_median_ms),
            pg_rate_percent: holdout_outcome_count > 0 ? (holdout_pg_count / holdout_outcome_count) * 100 : undefined,
            miss_rate_percent: holdout_outcome_count > 0 ? (holdout_miss_count / holdout_outcome_count) * 100 : undefined,
            input_miss_count: holdout_input_miss_count,
            automatic_miss_count: holdout_automatic_miss_count
        },
        holdout_snapshot: {
            initialized: holdout_snapshot_initialized,
            timeline_version: holdout_snapshot_timeline_version,
            timeline_mismatch_count: holdout_timeline_mismatch_count,
            fix_offset_ms: holdout_snapshot_fix_offset_ms,
            music_offset_ms: holdout_snapshot_music_offset_ms,
            profile_offset_ms: holdout_snapshot_profile_offset_ms,
            live_offset_ms: holdout_snapshot_live_offset_ms,
            manual_offset_ms: holdout_snapshot_manual_offset_ms,
            total_offset_ms: holdout_snapshot_total_offset_ms
        },
        settings: {
            calibration_method: calibration_method,
            calibration_method_label: options_get_calibration_method_label(),
            match_report_enabled: variable_global_exists("match_report_enabled") && global.match_report_enabled,
            auto_calibration_enabled: auto_calibration_enabled,
            fix_offset_mode_enabled: fix_offset_state.enabled,
            debug_info_enabled: debug_info_enabled,
            hit_sound_enabled: variable_global_exists("hit_sound_enabled") ? global.hit_sound_enabled : settings_get_defaults().hit_sound_enabled,
            human_bot_enabled: human_bot_enabled,
            failure_disabled_for_experiment: experiment_mode_active,
            music_volume_percent: round(clamp(variable_global_exists("music_volume") ? global.music_volume : 1, 0, 1) * 100),
            effects_volume_percent: round(clamp(variable_global_exists("effects_volume") ? global.effects_volume : 1, 0, 1) * 100),
            player_offset_ms: offset_user,
            offset_global_jogador_ms: offset_global_jogador,
            offset_auto_musica_ms: offset_auto_musica,
            offset_auto_persisted_baseline_ms:
                variable_global_exists(
                    "offset_auto_musica_persisted_baseline"
                )
                ? global.offset_auto_musica_persisted_baseline
                : 0,
            auto_offset_persistence_allowed:
                variable_global_exists(
                    "auto_offset_persistence_allowed"
                ) &&
                global.auto_offset_persistence_allowed,
            device_context_id:
                calibration_context_snapshot.device_context_id,
            presentation_context_id:
                calibration_context_snapshot.presentation_context_id,
            context_persistence_eligible:
                calibration_context_persistence_eligible,
            calibration_context_contract_id:
                calibration_context_snapshot.calibration_context_contract_id,
            offset_perfil_ms: offset_perfil,
            offset_perfil_active_ms: get_active_profile_offset(),
            offset_live_session_ms: get_live_session_offset(),
            offset_user_active_ms: get_active_manual_offset(),
            offset_global_jogador_active_ms: get_active_fix_offset(),
            offset_auto_musica_active_ms: get_active_music_offset(),
            debug_audio_late_ms: variable_global_exists("debug_audio_late_ms") ? global.debug_audio_late_ms : 0,
            auto_calibration_apply_live: auto_calibration_apply_live,
            profile_monitor_enabled: profile_monitor_enabled,
            perfect_window_ms: judgement_config.perfect_window_ms,
            great_window_ms: judgement_config.great_window_ms,
            bad_window_ms: judgement_config.bad_window_ms,
            miss_window_ms: judgement_config.miss_window_ms
        },
        auto_calibration: {
            enabled: auto_calibration_enabled,
            apply_live: auto_calibration_apply_live,
            adaptive_target_applied:
                is_struct(calibration_state) &&
                calibration_state.live_session_adjustment_count > 0,
            adaptive_target_mode: "future_only_versioned_snapshots",
            stage: is_struct(calibration_state) ? calibration_state.stage : undefined,
            complete: is_struct(calibration_state) && calibration_state.complete,
            result_saved: is_struct(calibration_state) && calibration_state.result_saved,
            session_result_applied:
                is_struct(calibration_state) &&
                calibration_state.session_result_applied,
            session_offset_reused: session_offset_reused,
            persistence_mode: calibration_context_persistence_eligible
                ? "declared_context_ini"
                : "session_only_memory",
            loaded_offset_revalidation: {
                initial_offset_ms: loaded_offset_initial_ms,
                active_at_end: loaded_offset_revalidation_active,
                success_count: loaded_offset_revalidation_successes,
                failure_count: loaded_offset_revalidation_failures,
                failure_sign_agreement:
                    loaded_offset_revalidation_failure_sign_agreement,
                distinct_onset_count:
                    array_length(
                        loaded_offset_revalidation_evidence_onset_times
                    ),
                quarantined: loaded_offset_quarantined,
                quarantine_reason: loaded_offset_quarantine_reason
            },
            persistence_error: is_struct(calibration_state) ? calibration_state.persistence_error : "",
            pending_offset_ready: is_struct(calibration_state) && calibration_state.pending_offset_ready,
            pending_offset_ms: is_struct(calibration_state) ? calibration_state.pending_offset : undefined,
            holdout_validation: holdout_validation_snapshot,
            saturated: is_struct(calibration_state) && calibration_state.saturated,
            inconclusive: is_struct(calibration_state) && calibration_state.inconclusive,
            preflight_passed: is_struct(calibration_state) && calibration_state.preflight_passed,
            preflight_reason: is_struct(calibration_state) ? calibration_state.preflight_reason : "",
            required_lane_count: auto_required_lane_count,
            lane_contract_valid: auto_lane_contract_valid,
            last_applied_offset_ms: is_struct(calibration_state) ? calibration_state.last_applied_offset : undefined,
            live_session_offset_ms: is_struct(calibration_state) ? calibration_state.live_session_offset : undefined,
            live_session_target_offset_ms: is_struct(calibration_state) ? calibration_state.live_session_target_offset : undefined,
            live_session_adjustment_count: is_struct(calibration_state) ? calibration_state.live_session_adjustment_count : 0,
            started_with_profile: is_struct(calibration_state) && calibration_state.started_with_profile,
            profile_resolved_this_session: is_struct(calibration_state) && calibration_state.profile_resolved_this_session,
            profile_resolution_source: is_struct(calibration_state) ? calibration_state.profile_resolution_source : "",
            profile_context_offset_ms: is_struct(calibration_state) ? calibration_state.profile_context_offset : undefined,
            music_offset_deferred_by_profile: is_struct(calibration_state) && calibration_state.music_offset_deferred_by_profile,
            last_update_text: is_struct(calibration_state) ? calibration_state.last_update_text : "",
            sample_count: is_struct(calibration_state) && is_array(calibration_state.diff_buffer) ? array_length(calibration_state.diff_buffer) : 0,
            samples_ms: is_struct(calibration_state) ? calibration_state.diff_buffer : [],
            sample_times_ms: is_struct(calibration_state) ? calibration_state.diff_buffer_times : [],
            sample_lanes: is_struct(calibration_state) ? calibration_state.diff_buffer_lanes : [],
            coarse_sample_count: is_struct(calibration_state) && is_struct(calibration_state.coarse_state) ? array_length(calibration_state.coarse_state.diff_buffer) : 0,
            coarse_adjustment_count: is_struct(calibration_state) ? calibration_state.coarse_adjustment_count : 0,
            fine_evidence_reset_count: is_struct(calibration_state) ? calibration_state.fine_evidence_reset_count : 0,
            fine_evidence_reset_reason: is_struct(calibration_state) ? calibration_state.fine_evidence_reset_reason : "",
            fine_epoch_timeline_version: is_struct(calibration_state) ? calibration_state.fine_epoch_timeline_version : 0,
            acquisition_life_floor: session_config.auto_acquisition_life_floor,
            acquisition_life_protection_count: auto_acquisition_life_protection_count,
            last_coarse_result: is_struct(calibration_state) ? calibration_state.last_coarse_result : {},
            last_confidence: is_struct(calibration_state) ? calibration_state.last_confidence : {},
            milestones: is_struct(calibration_state) ? calibration_state.milestones : [],
            density: {
                enabled: is_struct(density_context) && density_context.enabled,
                window_ms: is_struct(density_context) ? density_context.window_ms : undefined,
                active_max_density: is_struct(density_context) ? density_context.active_max_density : undefined,
                minimum_density: is_struct(density_context) ? density_context.minimum_density : undefined,
                maximum_density: is_struct(density_context) ? density_context.maximum_density : undefined,
                using_fallback: is_struct(density_context) && density_context.using_fallback,
                rejected_samples: is_struct(density_context) ? density_context.rejected_samples : 0,
                eligible_anchor_count: is_struct(density_context) ? density_context.eligible_anchor_count : 0,
                required_anchor_count: is_struct(density_context) ? density_context.required_anchor_count : 0,
                full_range_required_anchor_count: is_struct(density_context) ? density_context.full_range_required_anchor_count : 0,
                application_horizon_ms: is_struct(density_context) ? density_context.application_horizon_ms : 0,
                application_horizon_anchor_reserve: is_struct(density_context) ? density_context.application_horizon_anchor_reserve : 0,
                sample_window_ms: is_struct(density_context) ? density_context.sample_window_ms : undefined,
                sample_max_density: is_struct(density_context) ? density_context.sample_max_density : undefined,
                eligible_lane_count: is_struct(density_context) ? density_context.eligible_lane_count : 0,
                required_lane_count: is_struct(density_context) ? density_context.required_lane_count : 0,
                available_coarse_batches: is_struct(density_context) ? density_context.available_coarse_batches : 0,
                minimum_same_lane_gap_ms: is_struct(density_context) ? density_context.minimum_same_lane_gap_ms : undefined,
                association_safe_offset_ms: is_struct(density_context) ? density_context.association_safe_offset_ms : 0,
                supported_max_offset_ms: is_struct(density_context) ? density_context.supported_max_offset_ms : 0,
                association_requirement_met: is_struct(density_context) && density_context.association_requirement_met,
                auto_viable: is_struct(density_context) && density_context.auto_viable,
                auto_viable_full_range: is_struct(density_context) && density_context.auto_viable_full_range
            }
        },
        profile_monitor: {
            enabled: is_struct(profile_state) && profile_state.enabled,
            has_profile: is_struct(profile_state) && profile_state.has_profile,
            auto_calibration_enabled: auto_calibration_enabled,
            profile_applied_by_auto: profile_applied_by_auto,
            state_name: is_struct(profile_state) ? calibration_profile_monitor_state_name(profile_state.state) : "",
            start_offset_ms: is_struct(profile_state) ? profile_state.start_offset : undefined,
            current_offset_ms: is_struct(profile_state) ? profile_state.current_offset : undefined,
            target_offset_ms: is_struct(profile_state) ? profile_state.target_offset : undefined,
            observed_offset_ms: is_struct(profile_state) ? profile_state.observed_offset : undefined,
            jitter_ms: is_struct(profile_state) ? profile_state.jitter_ms : undefined,
            applied_shift_ms: is_struct(profile_state) ? profile_state.applied_shift_ms : undefined,
            persist_pending: is_struct(profile_state) && profile_state.persist_pending,
            passive_observation: !auto_calibration_enabled,
            observation_sample_count: is_struct(profile_observation) ? profile_observation.sample_count : 0,
            observation_offset_ms: is_struct(profile_observation) ? profile_observation.observed_offset : undefined,
            observation_jitter_ms: is_struct(profile_observation) ? profile_observation.jitter_ms : undefined,
            observation_has_samples: is_struct(profile_observation) && profile_observation.has_samples
        },
        fix_offset: {
            enabled: is_struct(fix_offset_state) && fix_offset_state.enabled,
            sample_count: fix_sample_count,
            min_hits: fix_min_hits,
            samples_ms: is_struct(fix_offset_state) ? fix_offset_state.samples : [],
            average_diff_ms: fix_offset_average_diff,
            result_available: fix_offset_result_available,
            applied_this_match: fix_offset_result_applied,
            preview_offset_ms: fix_offset_preview_offset,
            status_text: fix_offset_status_text
        },
        human_bot: {
            enabled: human_bot_enabled,
            summary: human_bot_get_summary(human_bot_state),
            planned_count: is_struct(human_bot_state) ? human_bot_state.planned_count : 0,
            attempted_count: is_struct(human_bot_state) ? human_bot_state.attempted_count : 0,
            hit_count: is_struct(human_bot_state) ? human_bot_state.hit_count : 0,
            planned_miss_count: is_struct(human_bot_state) ? human_bot_state.planned_miss_count : 0,
            mistake_count: is_struct(human_bot_state) ? human_bot_state.mistake_count : 0,
            skipped_late_count: is_struct(human_bot_state) ? human_bot_state.skipped_late_count : 0,
            fatigue_ms: is_struct(human_bot_state) ? human_bot_state.fatigue_ms : 0,
            correction_ms: is_struct(human_bot_state) ? human_bot_state.correction_ms : 0
        },
        validation_driver: {
            enabled: validation_driver_enabled,
            run_id: validation_driver_run_id,
            case_id: validation_driver_case_id,
            calibration_context_contract_id:
                calibration_context_snapshot.calibration_context_contract_id,
            device_context_id:
                calibration_context_snapshot.device_context_id,
            presentation_context_id:
                calibration_context_snapshot.presentation_context_id,
            context_persistence_eligible:
                calibration_context_persistence_eligible,
            expected_outcome: validation_driver_expected_outcome,
            expected_error: validation_driver_expected_error,
            expected_errors_exact:
                validation_driver_expected_errors_exact,
            known_bias_ms: validation_driver_bias_ms,
            expected_correction_ms: validation_driver_expected_correction_ms,
            truth_tolerance_ms: validation_driver_truth_tolerance_ms,
            reference_tolerance_ms: validation_driver_reference_tolerance_ms,
            drift_start_ms: validation_driver_drift_start_ms,
            drift_end_ms: validation_driver_drift_end_ms,
            holdout_shift_ms: validation_driver_holdout_shift_ms,
            jitter_pattern_ms: validation_driver_jitter_pattern_ms,
            lane_bias_ms: validation_driver_lane_bias_ms,
            holdout_lane_bias_ms:
                validation_driver_holdout_lane_bias_ms,
            outlier_every_n: validation_driver_outlier_every_n,
            outlier_phase: validation_driver_outlier_phase,
            outlier_offset_ms: validation_driver_outlier_offset_ms,
            outlier_alternating: validation_driver_outlier_alternating,
            outlier_apply_to_acquisition:
                validation_driver_outlier_apply_to_acquisition,
            outlier_apply_to_holdout:
                validation_driver_outlier_apply_to_holdout,
            acquisition_miss_every_n: validation_driver_acquisition_miss_every_n,
            acquisition_miss_phase: validation_driver_acquisition_miss_phase,
            holdout_miss_every_n: validation_driver_holdout_miss_every_n,
            holdout_miss_phase: validation_driver_holdout_miss_phase,
            fps_pattern: validation_driver_fps_pattern,
            fps_change_every_notes: validation_driver_fps_change_every_notes,
            forced_holdout_hitch_ms:
                validation_driver_forced_holdout_hitch_ms,
            forced_holdout_hitch_frames:
                validation_driver_forced_holdout_hitch_frames,
            forced_holdout_hitches_applied:
                validation_driver_forced_holdout_hitches_applied,
            force_persistence_verification_failure:
                validation_driver_force_persistence_verification_failure,
            expected_loaded_offset_quarantined:
                validation_driver_expected_loaded_offset_quarantined,
            expected_loaded_offset_revalidated:
                validation_driver_expected_loaded_offset_revalidated,
            restore_settings_at_end: validation_driver_restore_settings_at_end,
            attempted_count: validation_driver_attempt_count,
            holdout_attempt_count: validation_driver_holdout_attempt_count,
            handled_count: validation_driver_handled_count,
            observed_count: validation_driver_observed_count,
            unhandled_count: validation_driver_unhandled_count,
            holdout_unhandled_count:
                validation_driver_holdout_unhandled_count,
            revalidation_unhandled_count:
                validation_driver_revalidation_unhandled_count,
            post_revalidation_unhandled_count:
                validation_driver_post_revalidation_unhandled_count,
            association_mismatch_count: validation_driver_association_mismatch_count,
            revalidation_mismatch_count:
                validation_driver_revalidation_mismatch_count,
            wrong_note_mismatch_count:
                validation_driver_wrong_note_mismatch_count,
            revalidation_wrong_note_mismatch_count:
                validation_driver_revalidation_wrong_note_mismatch_count,
            association_guard_rejection_count:
                validation_driver_association_guard_rejection_count,
            revalidation_guard_rejection_count:
                validation_driver_revalidation_guard_rejection_count,
            holdout_association_guard_rejection_count:
                validation_driver_holdout_association_guard_rejection_count,
            planned_miss_count: validation_driver_planned_miss_count,
            timing_stats: match_report_calculate_timing_stats(validation_driver_active_diffs),
            fixed_reference_timing_stats: match_report_calculate_timing_stats(validation_driver_fixed_diffs),
            scheduled_bias_timing_stats: match_report_calculate_timing_stats(validation_driver_scheduled_biases),
            acquisition_fixed_reference_timing_stats: match_report_calculate_timing_stats(
                validation_driver_acquisition_fixed_diffs
            ),
            acquisition_scheduled_bias_timing_stats: match_report_calculate_timing_stats(
                validation_driver_acquisition_scheduled_biases
            ),
            holdout_timing_stats: match_report_calculate_timing_stats(validation_driver_holdout_active_diffs),
            holdout_fixed_reference_timing_stats: match_report_calculate_timing_stats(validation_driver_holdout_fixed_diffs),
            holdout_scheduled_bias_timing_stats: match_report_calculate_timing_stats(validation_driver_holdout_scheduled_biases),
            holdout_frame_ratios:
                validation_driver_holdout_frame_ratios,
            step_frame_ratios: validation_driver_step_frame_ratios,
            step_durations_ms: validation_driver_step_durations_ms,
            maximum_step_duration_ms:
                validation_driver_maximum_step_duration_ms,
            maximum_input_event_lateness_ms:
                validation_driver_maximum_input_event_lateness_ms,
            forced_step_count: validation_driver_forced_step_count,
            minimum_forced_step_duration_ms:
                validation_driver_minimum_forced_step_duration_ms,
            maximum_forced_step_duration_ms:
                validation_driver_maximum_forced_step_duration_ms,
            maximum_unforced_step_duration_ms:
                validation_driver_maximum_unforced_step_duration_ms,
            holdout_step_frame_ratios: holdout_step_frame_ratios,
            holdout_step_durations_ms: holdout_step_durations_ms,
            holdout_lane_timing_stats: validation_driver_build_lane_stats(
                validation_driver_holdout_active_diffs_by_lane
            ),
            fps_real_stats: validation_driver_calculate_fps_stats(
                validation_driver_fps_real_samples
            ),
            effective_fps_from_delta_time_stats:
                validation_driver_calculate_fps_stats(
                    validation_driver_effective_fps_samples
                )
        },
        interventions: {
            attempt_index: current_attempt,
            manual_adjustments_since_report: variable_global_exists("match_report_manual_adjustments_since_report") ? global.match_report_manual_adjustments_since_report : 0,
            tap_tests_since_report: variable_global_exists("match_report_tap_tests_since_report") ? global.match_report_tap_tests_since_report : 0,
            fix_offsets_since_report: variable_global_exists("match_report_fix_offsets_since_report") ? global.match_report_fix_offsets_since_report : 0,
            total_manual_adjustments: variable_global_exists("match_report_total_manual_adjustments") ? global.match_report_total_manual_adjustments : 0,
            total_tap_tests: variable_global_exists("match_report_total_tap_tests") ? global.match_report_total_tap_tests : 0,
            total_fix_offsets: variable_global_exists("match_report_total_fix_offsets") ? global.match_report_total_fix_offsets : 0,
            last_fix_offset_attempt_index: variable_global_exists("match_report_last_fix_offset_attempt_index") ? global.match_report_last_fix_offset_attempt_index : 0
        },
        previous_fix_offset: match_report_previous_fix_offset
    };
};

/// @function write_match_report
/// @description Gera um TXT novo quando a opcao "Gerar Relatorio" esta ativa.
write_match_report = function(failed) {
    if (!variable_global_exists("match_report_enabled") || !global.match_report_enabled) {
        return;
    }

    global.match_report_attempt_index = (variable_global_exists("match_report_attempt_index") ? global.match_report_attempt_index : 0) + 1;
    options_save_settings();

    var report_context = build_match_report_context(failed);
    var report_text = match_report_build_text(report_context);
    var write_result = match_report_write_text(report_text);

    match_report_written = write_result.success;
    match_report_current_id = write_result.report_id;
    match_report_current_path = write_result.path;

    if (write_result.success) {
        match_report_status_text = "Relatorio gerado: " + string(write_result.report_id) + ".txt";
        match_report_clear_interventions_since_report();
        show_debug_message("[relatorio] Gerado " + string(write_result.path));
    } else {
        match_report_status_text = "Falha ao gerar relatorio: " + string(write_result.message);
        show_debug_message("[relatorio] Falha: " + string(write_result.message));
    }
};

/// @function refresh_match_report_after_late_intervention
/// @description Atualiza o TXT da mesma partida quando uma acao ocorre na tela final.
refresh_match_report_after_late_intervention = function(failed = false) {
    if (!match_report_written || string_length(match_report_current_path) <= 0) {
        return false;
    }

    var report_context = build_match_report_context(failed);
    var report_text = match_report_build_text(report_context);
    var updated = match_report_write_text_to_path(match_report_current_path, report_text);

    if (updated) {
        match_report_clear_interventions_since_report();
    }

    return updated;
};

/// @function apply_fix_offset_result
/// @description Aplica no offset global a sugestao confirmada na tela final.
apply_fix_offset_result = function() {
    if (!fix_offset_result_available || fix_offset_result_applied) {
        return false;
    }

    var previous_offset = offset_global_jogador;
    global.offset_global_jogador = fix_offset_preview_offset;
    offset_global_jogador = fix_offset_preview_offset;
    options_save_settings();
    match_report_mark_fix_offset_used(match_report_current_id, previous_offset, offset_global_jogador, fix_offset_average_diff, array_length(fix_offset_state.samples));
    fix_offset_result_available = false;
    fix_offset_result_applied = true;
    fix_offset_status_text = "Fix offset aplicado: " + format_signed_ms(offset_global_jogador - previous_offset);
    refresh_match_report_after_late_intervention(is_failed);
    show_debug_message("[fix offset] Novo offset global: " + string_format(offset_global_jogador, 0, 2) + " ms");
    return true;
};

/// @function show_score_screen
/// @description Fecha o gameplay e exibe o painel final.
show_score_screen = function(failed) {
    if (is_showing_score) {
        return;
    }

    with (obj_note) {
        instance_destroy();
    }

    with (obj_receptor) {
        visible = false;
    }

    calculate_results(failed);
    apply_pending_auto_calibration_result(failed);
    save_profile_monitor_result();
    prepare_fix_offset_result();
    write_match_report(failed);
    match_report_mark_completed_without_fix(match_report_current_id);

    var match_end_context = build_match_report_context(failed);
    match_end_log_flush_attempted = true;
    match_end_log_flush_ok = calibration_experiment_log_write("match_end", {
        run_id: validation_driver_enabled ? validation_driver_run_id : "",
        case_id: validation_driver_enabled ? validation_driver_case_id : "",
        match_runtime_id: match_runtime_id,
        report_written: match_report_written,
        report_id: match_report_current_id,
        report_path: match_report_current_path,
        chart_id: chart_id,
        chart_file: chart_file,
        result: match_end_context.result,
        timing_stats: match_end_context.timing_stats,
        fixed_reference_timing_stats: match_end_context.fixed_reference_timing_stats,
        holdout_timing_stats: match_end_context.holdout_timing_stats,
        holdout_fixed_reference_timing_stats: match_end_context.holdout_fixed_reference_timing_stats,
        primary_evaluation: match_end_context.primary_evaluation,
        experiment_preflight: match_end_context.experiment_preflight,
        initial_state: match_end_context.initial_state,
        final_state: match_end_context.final_state,
        auto_calibration: match_end_context.auto_calibration,
        fix_offset: match_end_context.fix_offset,
        profile_monitor: match_end_context.profile_monitor
    });
    match_end_logged = match_end_log_flush_ok;

    // Uma fronteira que falhou continua sendo falha mesmo que um flush posterior
    // consiga esvaziar o buffer. Isso impede que a evidencia tecnica fique verde
    // depois de uma perda de durabilidade observada em match_start ou match_end.
    var experiment_log_boundary_ok =
        match_start_log_flush_attempted &&
        match_start_log_flush_ok &&
        match_end_log_flush_attempted &&
        match_end_log_flush_ok;
    match_end_context.experiment_log = {
        run_id: validation_driver_enabled ? validation_driver_run_id : "",
        case_id: validation_driver_enabled ? validation_driver_case_id : "",
        match_start_flush_attempted: match_start_log_flush_attempted,
        match_start_flush_ok: match_start_log_flush_ok,
        match_end_flush_attempted: match_end_log_flush_attempted,
        match_end_flush_ok: match_end_log_flush_ok,
        boundary_flush_ok: experiment_log_boundary_ok,
        pending_event_count:
            variable_global_exists("experiment_log_buffer") &&
            is_array(global.experiment_log_buffer)
            ? array_length(global.experiment_log_buffer)
            : 0
    };
    if (!experiment_log_boundary_ok) {
        if (!match_end_log_flush_ok) {
            match_abort_reason = "match_end_log_flush_failed";
        }
        show_debug_message(
            "[experiment] Evidencia incompleta por falha de flush em fronteira: " +
            string(match_runtime_id)
        );
    }

    is_song_finished = true;
    is_showing_score = true;
    score_alpha = 0;

    if (variable_global_exists("matrix_debug_gameplay_smoke") && global.matrix_debug_gameplay_smoke) {
        matrix_debug_tools_finish_gameplay_smoke(match_end_context);
    } else if (
        variable_global_exists("matrix_debug_auto_validation_driver") &&
        is_struct(global.matrix_debug_auto_validation_driver) &&
        global.matrix_debug_auto_validation_driver.enabled
    ) {
        matrix_debug_tools_finish_auto_calibration_validation(match_end_context);
    }
};

/// @function start_fail_sequence
/// @description Inicia a queda de volume e pitch ao zerar a vida.
start_fail_sequence = function() {
    if (is_failed || is_showing_score) {
        return;
    }

    is_failed = true;
    can_spawn_notes = false;
    fail_fade_timer = 0;
};

/// @function get_score_layout
/// @description Retorna a geometria usada pelo painel de resultados.
get_score_layout = function() {
    var panel_w = 580;
    var panel_h = 400;
    var panel_x = room_width * 0.5;
    var panel_y = room_height * 0.5;
    var btn_w = 160;
    var btn_h = 46;
    var btn_gap = 16;
    var btn_y = panel_y + (panel_h * 0.5) - btn_h - 24;
    var buttons_total_w = (btn_w * 3) + (btn_gap * 2);
    var first_btn_x = panel_x - (buttons_total_w * 0.5);

    return {
        panel_x: panel_x,
        panel_y: panel_y,
        panel_w: panel_w,
        panel_h: panel_h,
        btn_w: btn_w,
        btn_h: btn_h,
        btn_fix_offset: {
            x1: first_btn_x,
            y1: btn_y - btn_h * 0.5,
            x2: first_btn_x + btn_w,
            y2: btn_y + btn_h * 0.5
        },
        btn_restart: {
            x1: first_btn_x + btn_w + btn_gap,
            y1: btn_y - btn_h * 0.5,
            x2: first_btn_x + (btn_w * 2) + btn_gap,
            y2: btn_y + btn_h * 0.5
        },
        btn_menu: {
            x1: first_btn_x + (btn_w * 2) + (btn_gap * 2),
            y1: btn_y - btn_h * 0.5,
            x2: first_btn_x + (btn_w * 3) + (btn_gap * 2),
            y2: btn_y + btn_h * 0.5
        }
    };
};

/// @function spawn_pending_notes
/// @description Gera notas de forma sequencial usando o tempo alvo calculado.
spawn_pending_notes = function() {
    while (can_spawn_notes && next_note_idx < array_length(map)) {
        var note_data = map[next_note_idx];
        if (!is_array(note_data) || array_length(note_data) < 2) {
            next_note_idx += 1;
            continue;
        }

        var note_is_holdout = next_note_idx >= holdout_start_note_index;
        if (note_is_holdout && !holdout_snapshot_initialized) {
            // Espera a ultima nota de aquisicao sair do runtime antes de congelar o holdout.
            holdout_acquisition_note_pending = false;
            with (obj_note) {
                if (manager_id == other.id && note_index < other.holdout_start_note_index && !has_judged) {
                    other.holdout_acquisition_note_pending = true;
                }
            }
            if (holdout_acquisition_note_pending) {
                break;
            }

            var frozen_snapshot = get_note_target_snapshot(note_data);
            holdout_snapshot_initialized = true;
            holdout_snapshot_timeline_version = frozen_snapshot.timeline_version;
            holdout_snapshot_fix_offset_ms = frozen_snapshot.fix_offset_ms;
            holdout_snapshot_music_offset_ms = frozen_snapshot.music_offset_ms;
            holdout_snapshot_profile_offset_ms = frozen_snapshot.profile_offset_ms;
            holdout_snapshot_live_offset_ms = frozen_snapshot.live_offset_ms;
            holdout_snapshot_manual_offset_ms = frozen_snapshot.manual_offset_ms;
            holdout_snapshot_total_offset_ms = frozen_snapshot.total_offset_ms;
            calibration_experiment_log_write("holdout_frozen", {
                match_runtime_id: match_runtime_id,
                chart_id: chart_id,
                holdout_start_note_index: holdout_start_note_index,
                timeline_version: holdout_snapshot_timeline_version,
                total_offset_ms: holdout_snapshot_total_offset_ms,
                song_time_ms: song_time
            });
        }

        var target_snapshot = note_is_holdout
            ? {
                chart_time_ms: note_data[0],
                target_time_ms: note_data[0] + holdout_snapshot_total_offset_ms,
                fix_offset_ms: holdout_snapshot_fix_offset_ms,
                music_offset_ms: holdout_snapshot_music_offset_ms,
                profile_offset_ms: holdout_snapshot_profile_offset_ms,
                live_offset_ms: holdout_snapshot_live_offset_ms,
                manual_offset_ms: holdout_snapshot_manual_offset_ms,
                total_offset_ms: holdout_snapshot_total_offset_ms,
                timeline_version: holdout_snapshot_timeline_version
            }
            : get_note_target_snapshot(note_data);
        var target_time = target_snapshot.target_time_ms;
        if (target_time > song_time + spawn_lead) {
            break;
        }

        var lane_value = note_data[1];
        instance_create_layer(
            lane_to_x(lane_value),
            nota_inicio,
            "Instances",
            obj_note,
            {
                target_lane: lane_value,
                note_index: next_note_idx,
                chart_time: note_data[0],
                hit_time: target_time,
                applied_fix_offset_ms: target_snapshot.fix_offset_ms,
                applied_music_offset_ms: target_snapshot.music_offset_ms,
                applied_profile_offset_ms: target_snapshot.profile_offset_ms,
                applied_live_offset_ms: target_snapshot.live_offset_ms,
                applied_manual_offset_ms: target_snapshot.manual_offset_ms,
                applied_total_offset_ms: target_snapshot.total_offset_ms,
                calibration_timeline_version: target_snapshot.timeline_version,
                is_holdout_note: note_is_holdout,
                auto_observation_recorded: false,
                note_speed: note_speed,
                receptor_y: receptor_y,
                nota_inicio: nota_inicio,
                miss_timeout_ms: session_config.note_miss_timeout_ms
            }
        );

        next_note_idx += 1;
    }
};

/// @function reposition_receptors
/// @description Mantem os receptores sincronizados com o chart carregado.
reposition_receptors = function() {
    with (obj_receptor) {
        x = lane_to_x(lane);
        y = other.receptor_y;
        visible = true;
    }
};

reposition_receptors();
if (runtime_run_blocked) {
    can_spawn_notes = false;
    match_abort_reason = chart_contract_valid
        ? "experiment_preflight_blocked"
        : "chart_contract_blocked";
    calibration_experiment_log_write("match_blocked", {
        match_runtime_id: match_runtime_id,
        chart_id: chart_id,
        experiment_preflight: experiment_preflight
    });
} else {
    start_song_playback();
}

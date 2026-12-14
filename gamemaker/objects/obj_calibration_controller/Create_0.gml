/// @description Configura a sessao de calibracao manual.

global.gameplay_manager = id;

options_ensure_globals();
options_apply_audio_settings();

var chart_paths = rhythm_get_default_chart_paths();
default_chart_path = chart_paths.default_chart_path;
default_custom_path = chart_paths.default_custom_path;

chart_file = (variable_global_exists("chart_file") && !is_undefined(global.chart_file) && string_length(string(global.chart_file)) > 0)
    ? global.chart_file
    : default_chart_path;

chart_save_path = (variable_global_exists("chart_save_path") && !is_undefined(global.chart_save_path) && string_length(string(global.chart_save_path)) > 0)
    ? global.chart_save_path
    : default_custom_path;

offset_user = variable_global_exists("player_offset") ? global.player_offset : offset_user;
offset_auto = variable_global_exists("offset_auto") ? global.offset_auto : offset_auto;
global.player_offset = offset_user;
global.offset_auto = offset_auto;

calibration_bpm = 120;
calibration_target_lane = 3;
calibration_prep_beats = 5;
calibration_required_samples = 30;
calibration_hit_spacing_ms = 60000 / calibration_bpm;
calibration_first_note_time = calibration_prep_beats * calibration_hit_spacing_ms;
calibration_last_tap_time = 0;
calibration_clock_start_ms = current_time;
calibration_audio_loop_margin_ms = 100;
calibration_max_spawn_per_step = 16;
// O Tap test e uma baseline visual. A musica nao possui click alinhado a grade
// de 120 BPM e, portanto, nao pode atuar como estimulo auditivo experimental.
calibration_audio_stimulus_enabled = false;
calibration_response_sound_enabled = false;

chart_bpm = calibration_bpm;
global.chart_bpm = chart_bpm;
global.lane_count = 4;

song_state = audio_session_create(snd_song);
song_time = 0;
global.song_time = 0;

judgement_config = judgement_create_config(30, 80, 140, 200);
judgement_state = judgement_create_state(judgement_config, calibration_required_samples);
manual_state = calibration_create_manual_state(offset_user, calibration_required_samples);

next_note_idx = 0;
spawn_lead = (receptor_y - nota_inicio) / max(1, note_speed) * 1000;
calibration_spawn_lead = max(spawn_lead, abs(receptor_y - nota_inicio) / max(1, note_speed) * 1000);

/// @function sync_song_time
/// @description Atualiza o tempo compartilhado da sessao.
sync_song_time = function() {
    var audio_time = calibration_audio_stimulus_enabled
        ? audio_session_update_time(song_state)
        : song_time;

    // A calibracao manual usa um relogio proprio para continuar gerando notas
    // mesmo quando o asset de musica termina e precisa reiniciar.
    song_time = max(0, current_time - calibration_clock_start_ms);
    global.song_time = song_time;

    if (
        calibration_audio_stimulus_enabled &&
        !manual_state.ready &&
        song_state.started &&
        song_state.length_ms > 0 &&
        audio_time >= song_state.length_ms - calibration_audio_loop_margin_ms
    ) {
        song_state.current_time_ms = 0;
        audio_session_start(song_state);
    }
};

/// @function start_song_playback
/// @description Inicia o relogio visual e, apenas se habilitado, o estimulo de audio alinhado.
start_song_playback = function() {
    calibration_clock_start_ms = current_time;
    song_state.current_time_ms = 0;
    if (calibration_audio_stimulus_enabled) {
        audio_session_start(song_state);
    } else {
        song_state.started = true;
    }
    sync_song_time();
};

/// @function stop_song_playback
/// @description Encerra a sessao de audio.
stop_song_playback = function() {
    if (calibration_audio_stimulus_enabled) {
        audio_session_stop(song_state);
    } else {
        song_state.started = false;
    }
    global.song_time = 0;
    song_time = 0;
};

/// @function apply_judgement
/// @description Aplica feedback compartilhado de julgamento.
apply_judgement = function(judgement_result, diff_ms = undefined) {
    return judgement_register(judgement_state, judgement_result, diff_ms);
};

/// @function apply_note_miss
/// @description Recebe misses automaticos das notas da calibracao.
apply_note_miss = function(note_id) {
    if (!instance_exists(note_id)) {
        return;
    }

    apply_judgement("Miss");
};

/// @function find_target_note
/// @description Busca a nota ativa mais proxima na lane alvo.
find_target_note = function() {
    search_lane = calibration_target_lane;
    search_time = song_time;
    search_note_id = noone;
    search_diff_ms = 1000000000;

    with (obj_note) {
        if (target_lane == other.search_lane && !has_judged) {
            var diff_ms = hit_time - other.search_time;
            if (abs(diff_ms) < abs(other.search_diff_ms)) {
                other.search_note_id = id;
                other.search_diff_ms = diff_ms;
            }
        }
    }

    return {
        note_id: search_note_id,
        diff_ms: search_diff_ms
    };
};

/// @function spawn_calibration_notes
/// @description Gera notas continuamente ate atingir as amostras validas necessarias.
spawn_calibration_notes = function() {
    if (manual_state.ready) {
        return;
    }

    var spawned_this_step = 0;
    while (spawned_this_step < calibration_max_spawn_per_step) {
        var note_hit_time = calibration_first_note_time + (next_note_idx * calibration_hit_spacing_ms);
        if (note_hit_time > song_time + calibration_spawn_lead) {
            break;
        }

        instance_create_layer(
            lane_to_x(calibration_target_lane),
            nota_inicio,
            "Instances",
            obj_note,
            {
                target_lane: calibration_target_lane,
                hit_time: note_hit_time,
                note_speed: note_speed,
                receptor_y: receptor_y,
                nota_inicio: nota_inicio
            }
        );

        next_note_idx += 1;
        spawned_this_step += 1;
    }
};

/// @function reset_calibration_run
/// @description Reinicia amostras, feedback e timeline do teste.
reset_calibration_run = function() {
    calibration_reset_manual_state(manual_state, offset_user);
    judgement_state = judgement_create_state(judgement_config, calibration_required_samples);
    next_note_idx = 0;
    calibration_clock_start_ms = current_time;

    with (obj_note) {
        instance_destroy();
    }

    audio_session_set_time_ms(song_state, 0);
    start_song_playback();
};

/// @function return_to_menu
/// @description Finaliza a calibracao e volta ao menu principal.
return_to_menu = function() {
    stop_song_playback();
    global.chart_file = chart_file;
    global.chart_mode = "play";
    room_goto(rm_comeco);
};

with (obj_receptor) {
    x = lane_to_x(lane);
    y = other.receptor_y;
}

start_song_playback();
show_debug_message("[calib] Tap test visual iniciado em " + string(calibration_bpm) + " BPM.");

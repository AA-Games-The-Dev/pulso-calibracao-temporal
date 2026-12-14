/// @description Configura a sessao do editor de charts.

global.chart_editor = id;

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

if (file_exists(chart_save_path) && chart_file == default_chart_path) {
    chart_file = chart_save_path;
}

offset_user = variable_global_exists("player_offset") ? global.player_offset : offset_user;
offset_auto = variable_global_exists("offset_auto") ? global.offset_auto : offset_auto;
global.player_offset = offset_user;
global.offset_auto = offset_auto;

global.lane_count = max(1, (variable_global_exists("lane_count") ? global.lane_count : 4));
chart_bpm = max(1, (variable_global_exists("chart_bpm") ? global.chart_bpm : 120));
global.chart_bpm = chart_bpm;
// Em "Criar Chart", o BPM escolhido no menu precisa sobreviver ao carregamento do chart-base.
requested_record_bpm = chart_bpm;

recorded_notes = [];
song_state = audio_session_create(snd_song);
song_length_ms = max(60000, song_state.length_ms);
song_time = 0;
global.song_time = 0;

editor_state = {
    recording_saved: false,
    selected_note_index: -1,
    is_dragging_note: false,
    is_scrubbing: false,
    is_paused: false,
    ui_visible: true,
    rewind_amount_ms: 2000,
    button_w: 80,
    button_h: 22
};

ui_margin = 24;
timeline_height = 160;
timeline_slider_height = 18;
timeline_padding = 12;
toggle_button_w = 150;
toggle_button_h = 24;
toggle_button_x = ui_margin;
toggle_button_y = ui_margin;

chart_mode = variable_global_exists("chart_mode") ? global.chart_mode : "record";
is_record_mode = (chart_mode == "record");

/// @function refresh_timeline_layout
/// @description Atualiza as medidas da UI da timeline.
refresh_timeline_layout = function() {
    timeline_x = ui_margin;
    timeline_width = room_width - (ui_margin * 2);
    timeline_y = room_height - timeline_height - ui_margin;
    lane_area_y = timeline_y + timeline_slider_height + timeline_padding;
    lane_area_height = timeline_height - timeline_slider_height - (timeline_padding * 2);
    lane_height = lane_area_height / max(1, global.lane_count);
};

/// @function sync_song_time
/// @description Atualiza o tempo exibido pelo editor.
sync_song_time = function() {
    song_time = audio_session_update_time(song_state);
    global.song_time = song_time;
};

/// @function start_song_playback
/// @description Inicia a sessao de audio do editor.
start_song_playback = function() {
    audio_session_start(song_state);
    editor_state.is_paused = false;
    sync_song_time();
};

/// @function pause_song_playback
/// @description Pausa a musica atual.
pause_song_playback = function() {
    audio_session_pause(song_state);
    editor_state.is_paused = song_state.paused;
};

/// @function resume_song_playback
/// @description Retoma a musica atual.
resume_song_playback = function() {
    audio_session_resume(song_state);
    editor_state.is_paused = song_state.paused;
    sync_song_time();
};

/// @function set_song_time_ms
/// @description Ajusta o tempo atual da timeline.
set_song_time_ms = function(time_ms) {
    song_time = audio_session_set_time_ms(song_state, time_ms);
    global.song_time = song_time;
};

/// @function ensure_song_started
/// @description Garante que a musica esteja pronta para scrub ou gravacao.
ensure_song_started = function() {
    if (!song_state.started) {
        start_song_playback();
    }
};

/// @function rewind_song_time
/// @description Rebobina a musica alguns milissegundos.
rewind_song_time = function() {
    set_song_time_ms(max(0, song_time - editor_state.rewind_amount_ms));
};

/// @function reset_chart_data
/// @description Limpa notas, selecao e tempo atual do editor.
reset_chart_data = function() {
    recorded_notes = [];
    editor_state.recording_saved = false;
    editor_state.selected_note_index = -1;
    editor_state.is_dragging_note = false;
    editor_state.is_scrubbing = false;
    editor_state.is_paused = false;

    set_song_time_ms(0);

    if (song_state.started) {
        start_song_playback();
    }

    show_debug_message("[chart] Editor resetado para um chart em branco.");
};

/// @function find_note_index_near
/// @description Retorna a nota mais proxima do cursor na timeline.
find_note_index_near = function(target_x, target_y) {
    var closest_index = -1;
    var closest_dist = 9999;

    for (var i = 0; i < array_length(recorded_notes); i++) {
        var note_data = recorded_notes[i];
        var note_x = timeline_x + (note_data[0] / max(1, song_length_ms)) * timeline_width;
        var note_y = lane_area_y + (note_data[1] + 0.5) * lane_height;
        var dist = point_distance(target_x, target_y, note_x, note_y);

        if (dist < closest_dist && dist <= max(12, lane_height * 0.6)) {
            closest_dist = dist;
            closest_index = i;
        }
    }

    return closest_index;
};

/// @function get_button_layout
/// @description Retorna as posicoes dos botoes da timeline.
get_button_layout = function() {
    var button_y = timeline_y - editor_state.button_h - 6;
    var play_x = timeline_x;
    var pause_x = play_x + editor_state.button_w + 8;
    var rewind_x = pause_x + editor_state.button_w + 8;
    var reset_x = rewind_x + editor_state.button_w + 8;

    return {
        button_y: button_y,
        play_x: play_x,
        pause_x: pause_x,
        rewind_x: rewind_x,
        reset_x: reset_x
    };
};

/// @function draw_editor_button
/// @description Desenha um botao simples reutilizado pela UI do editor.
draw_editor_button = function(draw_x, draw_y, draw_w, draw_h, label) {
    draw_set_colour(c_dkgray);
    draw_rectangle(draw_x, draw_y, draw_x + draw_w, draw_y + draw_h, false);
    draw_set_colour(c_white);
    draw_text(draw_x + 6, draw_y + 4, label);
};

/// @function load_chart_for_editing
/// @description Abre um chart existente para edicao sem perder defaults locais.
load_chart_for_editing = function() {
    var source_path = file_exists(chart_save_path) ? chart_save_path : chart_file;
    var chart_data = load_chart_from_json(source_path);

    if (!is_struct(chart_data)) {
        show_debug_message("[chart] Nenhum chart existente carregado para edicao.");
        return;
    }

    if (is_array(chart_data.notes)) {
        recorded_notes = chart_data.notes;
    }

    if (!is_undefined(chart_data.note_speed)) {
        note_speed = chart_data.note_speed;
    }

    if (!is_undefined(chart_data.receptor_y)) {
        receptor_y = chart_data.receptor_y;
    }

    if (!is_undefined(chart_data.nota_inicio)) {
        nota_inicio = chart_data.nota_inicio;
    }

    if (!is_undefined(chart_data.bpm)) {
        chart_bpm = max(1, chart_data.bpm);
        global.chart_bpm = chart_bpm;
    }

    if (!is_undefined(chart_data.lane_count)) {
        global.lane_count = max(1, chart_data.lane_count);
    }

    refresh_timeline_layout();
    show_debug_message("[chart] Chart carregado para edicao: " + string(source_path));
};

/// @function refresh_receptors
/// @description Mantem os receptores alinhados com o chart atual.
refresh_receptors = function() {
    with (obj_receptor) {
        x = lane_to_x(lane);
        y = other.receptor_y;
    }
};

/// @function save_recording
/// @description Serializa e salva o chart editado.
save_recording = function() {
    if (editor_state.recording_saved) {
        return;
    }

    var payload = chart_build_save_payload(
        recorded_notes,
        note_speed,
        receptor_y,
        nota_inicio,
        global.lane_count,
        chart_bpm
    );

    if (!chart_save_to_json(chart_save_path, payload)) {
        return;
    }

    editor_state.recording_saved = true;
    global.chart_save_path = chart_save_path;
    global.chart_file = chart_save_path;
    audio_session_stop(song_state);
    room_goto(rm_comeco);
};

refresh_timeline_layout();
load_chart_for_editing();
refresh_receptors();

if (is_record_mode) {
    chart_bpm = max(1, requested_record_bpm);
    global.chart_bpm = chart_bpm;
}

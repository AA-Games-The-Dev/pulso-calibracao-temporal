/// @description Libera a sessao de audio do editor.

if (is_struct(song_state)) {
    audio_session_stop(song_state);
}

if (variable_global_exists("chart_editor") && global.chart_editor == id) {
    global.chart_editor = noone;
}

global.song_time = 0;

/// @description Libera audio e referencias globais da calibracao manual.

if (is_struct(song_state)) {
    audio_session_stop(song_state);
}

if (variable_global_exists("gameplay_manager") && global.gameplay_manager == id) {
    global.gameplay_manager = noone;
}

global.song_time = 0;

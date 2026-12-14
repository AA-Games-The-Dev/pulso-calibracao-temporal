/// @description Sessão compartilhada de áudio e tempo da música.

/// @function audio_session_get_asset_length_ms(sound_asset)
/// @description Retorna a duração conhecida de um asset de som em milissegundos.
/// @param {Asset.GMSound} sound_asset Asset de som.
/// @return {Real} Duração em milissegundos.
if (!variable_global_exists("debug_audio_late_ms")) {
    global.debug_audio_late_ms = 0;
}
function audio_session_get_asset_length_ms(sound_asset) {
    // audio_sound_length cobre assets e instancias sem depender de aliases legados.
    var length_seconds = audio_sound_length(sound_asset);
    return max(0, length_seconds * 1000);
}

/// @function audio_session_create(sound_asset)
/// @description Cria o estado compartilhado de reprodução da música.
/// @param {Asset.GMSound} sound_asset Asset de som.
/// @return {Struct} Estado da sessão de áudio.
function audio_session_create(sound_asset) {
    return {
        sound_asset: sound_asset,
        sound_id: noone,
        started: false,
        paused: false,
        current_time_ms: 0,
        start_time_ms: 0,
        base_gain: 1,
        base_pitch: 1,
        length_ms: audio_session_get_asset_length_ms(sound_asset)
    };
}

/// @function audio_session_start(state)
/// @description Inicia ou reinicia a reprodução da sessão.
/// @param {Struct} state Estado da sessão.
/// @return {Real} Sound ID retornado pela reprodução.
function audio_session_start(state) {
    options_apply_audio_settings();

    state.base_gain = clamp(variable_global_exists("music_volume") ? global.music_volume : 1, 0, 1);
    audio_stop_sound(state.sound_asset);

    state.sound_id = audio_play_sound(state.sound_asset, 1, false);
    if (state.sound_id != noone) {
        audio_sound_gain(state.sound_id, state.base_gain, 0);
        audio_sound_pitch(state.sound_id, state.base_pitch);

        if (state.current_time_ms > 0) {
            audio_sound_set_track_position(state.sound_id, state.current_time_ms / 1000);
        }
    }
    state.start_time_ms = current_time - state.current_time_ms;
    state.started = true;
    state.paused = false;

    return state.sound_id;
}

/// @function audio_session_stop(state)
/// @description Para a sessão de áudio e limpa o estado de reprodução.
/// @param {Struct} state Estado da sessão.
function audio_session_stop(state) {
    audio_stop_sound(state.sound_asset);
    state.sound_id = noone;
    state.started = false;
    state.paused = false;
}

/// @function audio_session_pause(state)
/// @description Pausa a reprodução atual.
/// @param {Struct} state Estado da sessão.
function audio_session_pause(state) {
    if (!state.started || state.paused) {
        return;
    }

    audio_session_update_time(state);

    if (state.sound_id != noone) {
        audio_pause_sound(state.sound_id);
    }

    state.paused = true;
}

/// @function audio_session_resume(state)
/// @description Retoma a reprodução pausada.
/// @param {Struct} state Estado da sessão.
function audio_session_resume(state) {
    if (!state.started || !state.paused) {
        return;
    }

    if (state.sound_id != noone) {
        audio_resume_sound(state.sound_id);
    }

    state.start_time_ms = current_time - state.current_time_ms;
    state.paused = false;
}

/// @function audio_session_set_time_ms(state, time_ms)
/// @description Ajusta o tempo atual da música.
/// @param {Struct} state Estado da sessão.
/// @param {Real} time_ms Novo tempo em milissegundos.
/// @return {Real} Tempo final aplicado.
function audio_session_set_time_ms(state, time_ms) {
    var max_length = max(0, state.length_ms);
    var clamped_time = (max_length > 0) ? clamp(time_ms, 0, max_length) : max(0, time_ms);

    state.current_time_ms = clamped_time;

    if (state.started) {
        if (state.sound_id != noone) {
            audio_sound_set_track_position(state.sound_id, state.current_time_ms / 1000);
        }

        state.start_time_ms = current_time - state.current_time_ms;
    }

    return state.current_time_ms;
}

/// @function audio_session_update_time(state)
/// @description Atualiza o tempo corrente da sessão.
/// @param {Struct} state Estado da sessão.
/// @return {Real} Tempo atualizado.
function audio_session_update_time(state) {
    if (!state.started || state.paused) {
        return state.current_time_ms;
    }

    if (state.sound_id == noone) {
        state.current_time_ms = max(0, current_time - state.start_time_ms);
        return state.current_time_ms;
    }

    // Quando a reproducao termina, congelamos o cursor no ultimo ponto valido.
    if (!audio_is_playing(state.sound_id)) {
        state.current_time_ms = max(state.current_time_ms, state.length_ms);
        return state.current_time_ms;
    }

    var audio_pos_seconds = audio_sound_get_track_position(state.sound_id);

    if (is_real(audio_pos_seconds)) {
		// 🐾 Atraso artificial de áudio para teste de calibração.
		// Valor positivo faz o jogo "achar" que a música está mais avançada,
		// então o áudio ouvido pelo jogador fica atrasado em relação às notas.
		var debug_audio_late_ms = variable_global_exists("debug_audio_late_ms")
		    ? global.debug_audio_late_ms
		    : 0;

		var target_ms = (audio_pos_seconds * 1000) + debug_audio_late_ms;
        var max_length = max(state.length_ms, target_ms);
        state.current_time_ms = clamp(target_ms, 0, max_length);
    } else {
        state.current_time_ms = max(0, current_time - state.start_time_ms);
    }

    return state.current_time_ms;
}

/// @function audio_session_is_finished(state)
/// @description Informa se a sessão terminou de tocar.
/// @param {Struct} state Estado da sessão.
/// @return {Bool} true quando não há mais reprodução ativa.
function audio_session_is_finished(state) {
    if (!state.started || state.paused) {
        return false;
    }

    if (state.sound_id == noone) {
        return true;
    }

    // Verifica apenas a instancia desta sessao; o asset pode estar tocando em outro runtime.
    return !audio_is_playing(state.sound_id);
}

/// @function audio_session_apply_mix(state, gain_factor, pitch_value)
/// @description Aplica ganho e pitch temporários na música da sessão.
/// @param {Struct} state Estado da sessão.
/// @param {Real} gain_factor Fator multiplicador do ganho base.
/// @param {Real} pitch_value Pitch absoluto a aplicar.
function audio_session_apply_mix(state, gain_factor, pitch_value) {
    var target_id = (state.sound_id != noone) ? state.sound_id : state.sound_asset;
    audio_sound_gain(target_id, max(0, state.base_gain * gain_factor), 0);
    audio_sound_pitch(target_id, pitch_value);
}

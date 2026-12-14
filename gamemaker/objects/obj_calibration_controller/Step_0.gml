/// @description Atualiza a calibracao manual e compartilha o mesmo pipeline de julgamento.

if (!song_state.started) {
    start_song_playback();
}

sync_song_time();
judgement_step_feedback(judgement_state);
calibration_manual_step_feedback(manual_state);

spawn_calibration_notes();

var in_preparation = (song_time < calibration_first_note_time);
var lane_keys = rhythm_get_lane_keys();

if (!manual_state.ready && !in_preparation && calibration_target_lane < array_length(lane_keys) && keyboard_check_pressed(lane_keys[calibration_target_lane])) {
    receptor_pulse_for_lane(calibration_target_lane);
    if (calibration_response_sound_enabled) {
        options_play_hit_sound(0, false, 2, 0, 2);
    }

    var search = find_target_note();
    if (search.note_id != noone) {
        var judgement_result = judgement_resolve_result(judgement_config, search.diff_ms);

        if (!is_undefined(judgement_result)) {
            apply_judgement(judgement_result, search.diff_ms);

            with (search.note_id) {
                hit_success(other.judgement_state.last_judgement, other.judgement_state.last_precision);
            }

            calibration_manual_register_sample(manual_state, search.diff_ms, judgement_result);

            if (manual_state.ready) {
                with (obj_note) {
                    instance_destroy();
                }
            }
        }
    }
}

if (keyboard_check_pressed(ord("R"))) {
    match_report_record_tap_test_run();
    reset_calibration_run();
    show_debug_message("[calib] Sessao reiniciada.");
}

if (keyboard_check_pressed(vk_enter) && manual_state.ready) {
    offset_user = manual_state.result;
    global.player_offset = offset_user;
    global.offset_user = offset_user;
    options_save_settings();
    show_debug_message("[calib] Offset aplicado: " + string_format(offset_user, 0, 2) + " ms");
    return_to_menu();
}

if (keyboard_check_pressed(vk_escape)) {
    return_to_menu();
}

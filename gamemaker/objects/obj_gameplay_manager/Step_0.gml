/// @description Atualiza a sessao de gameplay, input, falha e painel final.

// Guarda a meta pertencente ao `delta_time` atual antes que o driver possa
// trocar a velocidade-alvo para o proximo intervalo.
step_target_duration_us_for_delta = max(
    1,
    game_get_speed(gamespeed_microseconds)
);
sync_song_time();
judgement_step_feedback(judgement_state);

var previous_auto_calibration_enabled = auto_calibration_enabled;
var previous_calibration_method = calibration_method;
var requested_calibration_method = options_get_calibration_method();
calibration_method = experiment_mode_active
    ? experiment_locked_calibration_method
    : requested_calibration_method;
if (experiment_mode_active && requested_calibration_method != experiment_locked_calibration_method) {
    options_apply_calibration_method_flags(experiment_locked_calibration_method);
}
if (previous_calibration_method != calibration_method) {
    options_apply_calibration_method_flags(calibration_method);
    advance_calibration_timeline("calibration_method");
}
auto_calibration_enabled = variable_global_exists("auto_calibration_enabled") ? global.auto_calibration_enabled : auto_calibration_enabled;
if (previous_auto_calibration_enabled != auto_calibration_enabled) {
    if (auto_calibration_enabled) {
        activate_profile_auto_runtime();
    } else {
        deactivate_profile_auto_runtime();
    }
    advance_calibration_timeline("auto_calibration_toggle");
}
fix_offset_state.enabled = variable_global_exists("fix_offset_mode_enabled") ? global.fix_offset_mode_enabled : fix_offset_state.enabled;
if (experiment_mode_active) {
    global.debug_info_enabled = false;
    global.human_bot_enabled = false;
    global.match_report_enabled = true;
    global.experiment_log_enabled = true;
    debug_info_enabled = false;
    human_bot_enabled = false;
} else {
    debug_info_enabled = variable_global_exists("debug_info_enabled") ? global.debug_info_enabled : debug_info_enabled;
    human_bot_enabled = variable_global_exists("human_bot_enabled") ? global.human_bot_enabled : human_bot_enabled;
}
human_bot_set_enabled(human_bot_state, human_bot_enabled);

var gameplay_locked = is_failed || is_showing_score;

if (!gameplay_locked) {
    if (validation_driver_enabled) {
        var validation_step_ratio =
            delta_time / max(1, step_target_duration_us_for_delta);
        var validation_step_duration_ms = delta_time / 1000;
        var validation_step_was_forced =
            validation_driver_forced_hitch_pending_measurement;
        validation_driver_forced_hitch_pending_measurement = false;
        array_push(
            validation_driver_step_frame_ratios,
            validation_step_ratio
        );
        array_push(
            validation_driver_step_durations_ms,
            validation_step_duration_ms
        );
        validation_driver_maximum_step_duration_ms = max(
            validation_driver_maximum_step_duration_ms,
            validation_step_duration_ms
        );
        if (validation_step_was_forced) {
            validation_driver_forced_step_count += 1;
            validation_driver_minimum_forced_step_duration_ms =
                is_undefined(
                    validation_driver_minimum_forced_step_duration_ms
                )
                ? validation_step_duration_ms
                : min(
                    validation_driver_minimum_forced_step_duration_ms,
                    validation_step_duration_ms
                );
            validation_driver_maximum_forced_step_duration_ms =
                is_undefined(
                    validation_driver_maximum_forced_step_duration_ms
                )
                ? validation_step_duration_ms
                : max(
                    validation_driver_maximum_forced_step_duration_ms,
                    validation_step_duration_ms
                );
        } else {
            validation_driver_maximum_unforced_step_duration_ms = max(
                validation_driver_maximum_unforced_step_duration_ms,
                validation_step_duration_ms
            );
        }
    }
    spawn_pending_notes();
    if (
        validation_driver_enabled &&
        holdout_snapshot_initialized &&
        validation_driver_forced_holdout_hitch_ms > 0 &&
        validation_driver_forced_holdout_hitches_applied <
            validation_driver_forced_holdout_hitch_frames
    ) {
        // Somente o harness tecnico injeta stall real. O delta_time do Step
        // seguinte precisa carregar o atraso para exercitar o gate de hitches.
        var forced_hitch_deadline_us =
            get_timer() +
            validation_driver_forced_holdout_hitch_ms * 1000;
        while (get_timer() < forced_hitch_deadline_us) {
            // Espera ativa deliberada e estritamente limitada pelo contrato.
        }
        validation_driver_forced_holdout_hitches_applied += 1;
        validation_driver_forced_hitch_pending_measurement = true;
    }
    if (holdout_snapshot_initialized) {
        array_push(
            holdout_step_frame_ratios,
            delta_time / max(1, step_target_duration_us_for_delta)
        );
        array_push(holdout_step_durations_ms, delta_time / 1000);
    }

    var bot_actions = human_bot_step(human_bot_state, song_time, global.lane_count);
    for (var bot_i = 0; bot_i < array_length(bot_actions); bot_i++) {
        var bot_action = bot_actions[bot_i];
        process_lane_input(bot_action.lane, "human_bot", bot_action.note_id, bot_action.planned_diff_ms, bot_action.reason);
    }

    // O driver agenda o input pelo chart, e nao pela existencia da instancia.
    // Assim ele tambem reproduz um jogador pressionando quando um offset salvo
    // ruim ja fez a nota expirar antes do input fisico.
    if (validation_driver_enabled) {
        var requested_validation_fps =
            validation_driver_get_requested_fps(
                validation_driver_next_note_index
            );
        if (
            !is_undefined(requested_validation_fps) &&
            requested_validation_fps != validation_driver_last_requested_fps
        ) {
            game_set_speed(requested_validation_fps, gamespeed_fps);
            validation_driver_last_requested_fps = requested_validation_fps;
        }

        for (var validation_i = 0; validation_i < global.lane_count; validation_i++) {
            if (validation_driver_next_note_index >= total_notes) {
                break;
            }

            var validation_note_index =
                validation_driver_next_note_index;
            var validation_note_data = map[validation_note_index];
            var validation_chart_time = validation_note_data[0];
            var validation_lane = validation_note_data[1];
            var validation_note_is_holdout =
                validation_note_index >= holdout_start_note_index;
            var validation_scheduled_bias_ms =
                validation_driver_get_scheduled_bias_for_values(
                    validation_note_index,
                    validation_lane,
                    validation_note_is_holdout
                );
            var validation_fixed_input_time =
                validation_chart_time +
                validation_scheduled_bias_ms;
            if (song_time < validation_fixed_input_time) {
                break;
            }

            validation_driver_next_note_index += 1;
            if (
                validation_driver_should_skip_values(
                    validation_note_index,
                    validation_note_is_holdout
                )
            ) {
                validation_driver_planned_miss_count += 1;
                continue;
            }

            // O bloco `with` so enxerga o indice esperado por meio da instancia
            // do manager; uma variavel local nao pode ser lida como `other.*`.
            validation_due_note_index = validation_note_index;
            validation_due_input_time_ms = validation_fixed_input_time;
            validation_due_note_id = noone;
            with (obj_note) {
                if (
                    manager_id == other.id &&
                    note_index == other.validation_due_note_index &&
                    !has_judged &&
                    other.validation_due_input_time_ms - hit_time <=
                        miss_timeout_ms
                ) {
                    other.validation_due_note_id = id;
                }
            }

            if (validation_due_note_id != noone) {
                variable_instance_set(
                    validation_due_note_id,
                    "validation_driver_attempted",
                    true
                );
            }
            var revalidation_was_active =
                loaded_offset_revalidation_active;
            var validation_result = process_lane_input(
                validation_lane,
                "validation_driver",
                noone,
                validation_scheduled_bias_ms,
                "deterministic_stress_trace",
                validation_fixed_input_time
            );
            validation_driver_attempt_count += 1;
            array_push(
                validation_driver_scheduled_biases,
                validation_scheduled_bias_ms
            );
            array_push(validation_driver_fps_real_samples, fps_real);
            array_push(
                validation_driver_effective_fps_samples,
                1000000 / max(1, delta_time)
            );
            if (validation_note_is_holdout) {
                validation_driver_holdout_attempt_count += 1;
                array_push(
                    validation_driver_holdout_scheduled_biases,
                    validation_scheduled_bias_ms
                );
            }
            var returned_note_id = struct_exists(
                validation_result,
                "note_id"
            )
                ? validation_result.note_id
                : noone;
            var wrong_note_mismatch =
                returned_note_id != noone &&
                returned_note_id != validation_due_note_id;
            var expected_note_missing =
                validation_due_note_id != noone &&
                returned_note_id == noone;
            var association_guard_rejected =
                struct_exists(
                    validation_result,
                    "association_guard_rejected"
                ) &&
                validation_result.association_guard_rejected;
            var association_mismatch =
                !association_guard_rejected &&
                (
                    wrong_note_mismatch ||
                    expected_note_missing
                );
            if (association_guard_rejected) {
                if (revalidation_was_active) {
                    validation_driver_revalidation_guard_rejection_count += 1;
                } else {
                    validation_driver_association_guard_rejection_count += 1;
                }
                if (validation_note_is_holdout) {
                    validation_driver_holdout_association_guard_rejection_count += 1;
                }
            }
            if (association_mismatch) {
                if (revalidation_was_active) {
                    validation_driver_revalidation_mismatch_count += 1;
                    if (wrong_note_mismatch) {
                        validation_driver_revalidation_wrong_note_mismatch_count += 1;
                    }
                } else {
                    validation_driver_association_mismatch_count += 1;
                    if (wrong_note_mismatch) {
                        validation_driver_wrong_note_mismatch_count += 1;
                    }
                }
            }
            if (validation_result.handled) {
                validation_driver_handled_count += 1;
            } else if (struct_exists(validation_result, "observed_for_auto") && validation_result.observed_for_auto) {
                validation_driver_observed_count += 1;
            } else {
                validation_driver_unhandled_count += 1;
                if (validation_note_is_holdout) {
                    validation_driver_holdout_unhandled_count += 1;
                }
                if (revalidation_was_active) {
                    validation_driver_revalidation_unhandled_count += 1;
                } else {
                    validation_driver_post_revalidation_unhandled_count += 1;
                }
            }
        }
    }

    var lane_keys = rhythm_get_lane_keys();
    var lane_cap = min(global.lane_count, array_length(lane_keys));

    for (var lane_index = 0; lane_index < lane_cap; lane_index++) {
        if (!keyboard_check_pressed(lane_keys[lane_index])) {
            continue;
        }

        process_lane_input(lane_index, "manual");
    }

    if (keyboard_check_pressed(vk_escape)) {
        match_abort_reason = "user_escape";
        stop_song_playback();
        room_goto(rm_comeco);
    }
}

// Coletas precisam de exposicao igual em todas as condicoes; Miss continua contado,
// mas o bloco experimental nao termina cedo por vida.
if (!experiment_mode_active && !is_showing_score && judgement_state.life <= 0) {
    start_fail_sequence();
}

if (is_failed && !is_showing_score) {
    fail_fade_timer += 1;

    var fade_progress = clamp(fail_fade_timer / max(1, session_config.fail_stop_delay), 0, 1);
    var gain_factor = 1 - fade_progress;
    var pitch_progress = clamp(fail_fade_timer / max(1, session_config.fail_fade_duration), 0, 1);
    var target_pitch = lerp(song_state.base_pitch, session_config.fail_pitch_target, pitch_progress);

    audio_session_apply_mix(song_state, gain_factor, target_pitch);

    if (fail_fade_timer >= session_config.fail_stop_delay) {
        stop_song_playback();
        show_score_screen(true);
    }
}

if (!is_failed && !is_showing_score) {
    var all_notes_processed = (next_note_idx >= array_length(map)) && (instance_number(obj_note) <= 0);
    var chart_tail_elapsed = song_time >= last_chart_time_ms + session_config.completion_tail_ms;
    if (song_state.started && all_notes_processed && (audio_session_is_finished(song_state) || chart_tail_elapsed)) {
        stop_song_playback();
        show_score_screen(false);
    }
}

if (is_showing_score) {
    score_alpha = min(1, score_alpha + session_config.score_fade_speed);

    var layout = get_score_layout();
    var mx = mouse_x;
    var my = mouse_y;

    if (mouse_check_button_pressed(mb_left)) {
        if (fix_offset_result_available && !fix_offset_result_applied && point_in_rectangle(mx, my, layout.btn_fix_offset.x1, layout.btn_fix_offset.y1, layout.btn_fix_offset.x2, layout.btn_fix_offset.y2)) {
            apply_fix_offset_result();
        } else if (point_in_rectangle(mx, my, layout.btn_restart.x1, layout.btn_restart.y1, layout.btn_restart.x2, layout.btn_restart.y2)) {
            room_restart();
        } else if (point_in_rectangle(mx, my, layout.btn_menu.x1, layout.btn_menu.y1, layout.btn_menu.x2, layout.btn_menu.y2)) {
            stop_song_playback();
            room_goto(rm_comeco);
        }
    }
}

/// @description Libera a sessao de gameplay e limpa contratos globais temporarios.

var cleanup_run_id =
    variable_instance_exists(id, "validation_driver_enabled") &&
    validation_driver_enabled &&
    variable_instance_exists(id, "validation_driver_run_id")
    ? validation_driver_run_id
    : "";
var cleanup_case_id =
    variable_instance_exists(id, "validation_driver_enabled") &&
    validation_driver_enabled &&
    variable_instance_exists(id, "validation_driver_case_id")
    ? validation_driver_case_id
    : "";
var previous_boundary_flush_failed =
    (
        variable_instance_exists(id, "match_start_log_flush_attempted") &&
        match_start_log_flush_attempted &&
        variable_instance_exists(id, "match_start_log_flush_ok") &&
        !match_start_log_flush_ok
    ) ||
    (
        variable_instance_exists(id, "match_end_log_flush_attempted") &&
        match_end_log_flush_attempted &&
        variable_instance_exists(id, "match_end_log_flush_ok") &&
        !match_end_log_flush_ok
    );
var cleanup_abort_flush_ok = true;

// Toda sessao iniciada precisa terminar com match_end ou match_abort no JSONL.
if (variable_instance_exists(id, "match_end_logged") && !match_end_logged) {
    cleanup_abort_flush_ok = calibration_experiment_log_write("match_abort", {
        run_id: cleanup_run_id,
        case_id: cleanup_case_id,
        match_runtime_id: variable_instance_exists(id, "match_runtime_id") ? match_runtime_id : "",
        chart_id: variable_instance_exists(id, "chart_id") ? chart_id : "",
        chart_file: variable_instance_exists(id, "chart_file") ? chart_file : "",
        reason: variable_instance_exists(id, "match_abort_reason") ? match_abort_reason : "cleanup_before_match_end",
        song_time_ms: variable_instance_exists(id, "song_time") ? song_time : undefined,
        previous_boundary_flush_failed: previous_boundary_flush_failed
    });
}

// A escrita de match_abort ja tenta descarregar por ser uma fronteira. O flush
// explicito e uma segunda tentativa; seu sucesso nunca apaga uma falha anterior.
var cleanup_retry_flush_ok = calibration_experiment_log_flush();
if (
    previous_boundary_flush_failed ||
    !cleanup_abort_flush_ok ||
    !cleanup_retry_flush_ok
) {
    show_debug_message(
        "[experiment] Cleanup preservou falha de flush: prior=" +
        string(previous_boundary_flush_failed) +
        " abort=" +
        string(cleanup_abort_flush_ok) +
        " retry=" +
        string(cleanup_retry_flush_ok)
    );
}

if (is_struct(song_state)) {
    audio_session_stop(song_state);
}

if (variable_global_exists("gameplay_manager") && global.gameplay_manager == id) {
    global.gameplay_manager = noone;
}

if (variable_global_exists("current_chart_id") && global.current_chart_id == chart_id) {
    global.current_chart_id = "";
}

if (variable_global_exists("current_calibration_state") && global.current_calibration_state == calibration_state) {
    global.current_calibration_state = undefined;
}

global.song_time = 0;

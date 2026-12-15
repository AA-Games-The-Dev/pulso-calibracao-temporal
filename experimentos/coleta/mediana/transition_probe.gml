/// @description Particao de QA definida pelo chart antes dos inputs, sem retirar notas.
function calibration_transition_partition_create(notes, holdout_start, lead_ms, miss_ms, offset_bound_ms, guard_ms, onset_tolerance_ms, enabled) {
    var result = {
        enabled: enabled, valid: false, acquisition_end_note_index: 0,
        holdout_start_note_index: holdout_start, transition_note_count: 0,
        last_acquisition_chart_ms: -1, evidence_gap_ms: 0, physical_gap_ms: 0,
        required_gap_ms: 0, freeze_deadline_ms: -1,
        earliest_holdout_spawn_ms: -1, latest_acquisition_resolution_ms: -1
    };
    if (!is_array(notes) || holdout_start <= 0 || holdout_start >= array_length(notes) ||
        !is_real(lead_ms) || !is_real(miss_ms) || !is_real(offset_bound_ms) || !is_real(guard_ms) ||
        lead_ms <= 0 || miss_ms < 0 || offset_bound_ms < 0 || guard_ms < 0) return result;
    var first_validation_ms = notes[holdout_start][0];
    result.physical_gap_ms = first_validation_ms - notes[holdout_start - 1][0];
    result.required_gap_ms = lead_ms + miss_ms + (enabled ? 2 * offset_bound_ms + guard_ms : 0);
    var cutoff_ms = first_validation_ms - result.required_gap_ms;
    var acquisition_end = holdout_start;
    if (enabled) {
        acquisition_end = 0;
        while (acquisition_end < holdout_start && notes[acquisition_end][0] <= cutoff_ms) acquisition_end += 1;
        // Nenhum acorde e dividido entre aquisicao e transicao.
        while (acquisition_end > 0 && acquisition_end < holdout_start &&
            abs(notes[acquisition_end][0] - notes[acquisition_end - 1][0]) <= onset_tolerance_ms) acquisition_end -= 1;
    }
    result.acquisition_end_note_index = acquisition_end;
    result.transition_note_count = holdout_start - acquisition_end;
    result.earliest_holdout_spawn_ms = first_validation_ms - lead_ms - offset_bound_ms;
    result.freeze_deadline_ms = result.earliest_holdout_spawn_ms - guard_ms;
    if (acquisition_end > 0) {
        result.last_acquisition_chart_ms = notes[acquisition_end - 1][0];
        result.evidence_gap_ms = first_validation_ms - result.last_acquisition_chart_ms;
        result.latest_acquisition_resolution_ms = result.last_acquisition_chart_ms + offset_bound_ms + miss_ms;
        result.valid = result.evidence_gap_ms >= result.required_gap_ms;
    }
    return result;
}

/// @description Rejeita transicao, validacao e observacao recebida depois do prazo conservador.
function calibration_transition_accept_sample(partition, chart_time_ms, event_time_ms, runtime_time_ms) {
    if (!partition.enabled) return true;
    return partition.valid && is_real(chart_time_ms) && is_real(event_time_ms) && is_real(runtime_time_ms) &&
        chart_time_ms <= partition.last_acquisition_chart_ms && max(event_time_ms, runtime_time_ms) < partition.freeze_deadline_ms;
}

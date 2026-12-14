/// @description Coleta de amostras iniciais e criação de novos perfis de offset

function scr_profiles_get_config() {
    // ⚙️ Configurações principais mantidas aqui para fácil ajuste e reuso.
    static _profile_target_samples = 20;      // Quantidade de amostras confiáveis a coletar
    static _profile_match_threshold_ms = 9;   // Limiar para considerar um perfil existente (8–10 ms sugerido)
    static _profile_jitter_blend = 0.35;      // Suavização ao atualizar jitter salvo

    return {
        sample_target: _profile_target_samples,
        match_threshold_ms: _profile_match_threshold_ms,
        jitter_blend: _profile_jitter_blend
    };
}

function scr_profiles_calculate_stats(samples) {
    // A mediana vira o offset principal; a media fica como diagnostico.
    // Calcula média e jitter (desvio médio absoluto) para as amostras coletadas.
    var count = array_length(samples);

    if (count <= 0) {
        return { mean: 0, median: 0, jitter: 0, count: 0 };
    }

    var sum = 0;
    for (var i = 0; i < count; i++) {
        sum += samples[i];
    }

    var mean_value = sum / max(1, count);
    var median_value = median_array(samples);

    var jitter_sum = 0;
    for (var j = 0; j < count; j++) {
        jitter_sum += abs(samples[j] - median_value);
    }

    var jitter_value = jitter_sum / max(1, count);

    return {
        mean: mean_value,
        median: median_value,
        jitter: jitter_value,
        count: count
    };
}

function scr_profiles_learn_from_song(samples, stats_override = undefined) {
    // Gera um novo perfil a partir das amostras coletadas.
    profiles_ensure_global();

    var stats = is_undefined(stats_override) ? scr_profiles_calculate_stats(samples) : stats_override;
    var profile_offset = struct_exists(stats, "median") ? stats.median : stats.mean;
    var new_profile = {
        offset_ms: profile_offset,
        jitter_ms: stats.jitter,
        uses: 1
    };

    array_push(global.offset_profiles, new_profile);

    return {
        offset_ms: new_profile.offset_ms,
        jitter_ms: new_profile.jitter_ms,
        index: array_length(global.offset_profiles) - 1
    };
}

function scr_profiles_create_learning_state(config = undefined) {
    // Struct usado para armazenar buffers temporários de amostras iniciais.
    var cfg = is_undefined(config) ? scr_profiles_get_config() : config;
    return {
        diff_buffer: [],
        diff_buffer_times: [],
        diff_time_window: [],
        required_samples: cfg.sample_target,
        resolved: false,
        config: cfg
    };
}

function scr_profiles_record_sample(state, diff_value, timestamp, judgement, lane, lane_count) {
    // Usa a mesma lógica de filtragem do diff_buffer_push para garantir amostras confiáveis.
    // diff_value deve ser o valor bruto observado no hit (já inclui offsets aplicados no spawn).
    if (state.resolved) {
        return false;
    }

    return diff_buffer_push(diff_value, timestamp, judgement, lane, lane_count, state);
}

function scr_profiles_finalize_learning(state) {
    // Processa o buffer quando atingirmos as amostras necessárias e retorna o resultado.
    var cfg = state.config;

    if (state.resolved) {
        return { ready: true, matched: false };
    }

    if (array_length(state.diff_buffer) < state.required_samples) {
        return { ready: false, matched: false };
    }

    var stats = scr_profiles_calculate_stats(state.diff_buffer);
    var profile_offset = struct_exists(stats, "median") ? stats.median : stats.mean;
    var match = scr_profiles_try_match(profile_offset, stats.jitter, cfg.match_threshold_ms, cfg.jitter_blend);

    state.resolved = true;

    if (match.matched) {
        return {
            ready: true,
            matched: true,
            stats: stats,
            match: match
        };
    }

    var learned = scr_profiles_learn_from_song(state.diff_buffer, stats);
    return {
        ready: true,
        matched: false,
        stats: stats,
        learned: learned
    };
}

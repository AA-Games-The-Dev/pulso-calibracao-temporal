/// @description Funções para comparar amostras com perfis existentes

function scr_profiles_try_match(observed_offset_ms, jitter_estimate_ms, match_threshold_ms = undefined, jitter_blend = undefined) {
    // ⚙️ Configurações de matching mantidas como estáticas para fácil ajuste.
    static _default_match_threshold_ms = 9;   // Limiar principal (8–10 ms sugerido)
    static _default_jitter_blend = 0.35;      // Peso para suavizar jitter salvo vs. medido

    if (is_undefined(match_threshold_ms)) {
        match_threshold_ms = _default_match_threshold_ms;
    }

    if (is_undefined(jitter_blend)) {
        jitter_blend = _default_jitter_blend;
    }
    // Garante que temos uma lista de perfis antes de tentar qualquer busca.
    profiles_ensure_global();

    var best_index = -1;
    var best_distance = 1000000;

    // Procura o perfil mais próximo dentro do limiar definido.
    for (var i = 0; i < array_length(global.offset_profiles); i++) {
        var profile = global.offset_profiles[i];
        var distance = abs(observed_offset_ms - profile.offset_ms);

        if (distance <= match_threshold_ms && distance < best_distance) {
            best_distance = distance;
            best_index = i;
        }
    }

    if (best_index >= 0) {
        // Atualiza jitter e uses com suavização para evitar saltos bruscos.
        var matched_profile = global.offset_profiles[best_index];
        matched_profile.uses = max(0, matched_profile.uses) + 1;
        matched_profile.jitter_ms = lerp(matched_profile.jitter_ms, jitter_estimate_ms, jitter_blend);
        global.offset_profiles[best_index] = matched_profile;

        return {
            matched: true,
            offset_ms: matched_profile.offset_ms,
            jitter_ms: matched_profile.jitter_ms,
            index: best_index
        };
    }

    // Sem match → devolve estatísticas calculadas para criar novo perfil.
    return {
        matched: false,
        offset_ms: observed_offset_ms,
        jitter_ms: jitter_estimate_ms,
        index: -1
    };
}

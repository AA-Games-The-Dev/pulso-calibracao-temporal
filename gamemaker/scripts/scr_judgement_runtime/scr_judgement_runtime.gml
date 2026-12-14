/// @description Regras compartilhadas de julgamento, HUD e resultado final.

/// @function judgement_get_color(judgement)
/// @description Retorna a cor padrão de um julgamento.
/// @param {String} judgement Nome do julgamento.
/// @return {Real} Cor correspondente.
function judgement_get_color(judgement) {
    switch (judgement) {
        case "Perfect": return c_aqua;
        case "Great": return c_lime;
        case "Bad": return c_yellow;
        case "Miss": return c_red;
        default: return c_white;
    }
}

/// @function judgement_create_config([perfect_window_ms], [great_window_ms], [bad_window_ms], [miss_window_ms])
/// @description Cria a configuração compartilhada de janelas e vida.
/// @return {Struct} Configuração de julgamento.
function judgement_create_config(perfect_window_ms = 30, great_window_ms = 80, bad_window_ms = 140, miss_window_ms = 200) {
    return {
        perfect_window_ms: perfect_window_ms,
        great_window_ms: great_window_ms,
        bad_window_ms: bad_window_ms,
        miss_window_ms: miss_window_ms,
        judgement_duration_frames: 30,
        precision_duration_frames: 60,
        life_delta: {
            Perfect: 0.08,
            Great: 0.03,
            Bad: -0.03,
            Miss: -0.12
        }
    };
}

/// @function judgement_create_state(config, [total_notes])
/// @description Cria o estado de julgamento e HUD da sessão.
/// @param {Struct} config Configuração compartilhada.
/// @param {Real} [total_notes] Quantidade total de notas.
/// @return {Struct} Estado inicializado.
function judgement_create_state(config, total_notes = 0) {
    return {
        config: config,
        total_notes: total_notes,
        last_judgement: "",
        judgement_timer: 0,
        judgement_alpha: 0,
        judgement_color: c_white,
        judgement_fade_step: 1 / max(1, config.judgement_duration_frames),
        last_precision: 0,
        precision_timer: 0,
        precision_color: c_white,
        life: 1,
        counts: {
            Perfect: 0,
            Great: 0,
            Bad: 0,
            Miss: 0
        },
        final_accuracy: 0,
        final_rank: "",
        final_score: 0
    };
}

/// @function judgement_resolve_result(config, diff_ms)
/// @description Resolve o julgamento correspondente para um diff.
/// @param {Struct} config Configuração de janelas.
/// @param {Real} diff_ms Diferença em milissegundos.
/// @return {String|Undefined} Resultado do julgamento ou undefined fora da janela.
function judgement_resolve_result(config, diff_ms) {
    var abs_diff = abs(diff_ms);

    if (abs_diff <= config.perfect_window_ms) {
        return "Perfect";
    }
    if (abs_diff <= config.great_window_ms) {
        return "Great";
    }
    if (abs_diff <= config.bad_window_ms) {
        return "Bad";
    }
    if (abs_diff <= config.miss_window_ms) {
        return "Miss";
    }

    return undefined;
}

/// @function judgement_register(state, judgement, [diff_ms])
/// @description Aplica um julgamento ao estado compartilhado.
/// @param {Struct} state Estado do julgamento.
/// @param {String} judgement Julgamento aplicado.
/// @param {Real} [diff_ms] Precisão do hit em milissegundos.
/// @return {Real} Vida resultante.
function judgement_register(state, judgement, diff_ms = undefined) {
    state.last_judgement = judgement;
    state.judgement_timer = state.config.judgement_duration_frames;
    state.judgement_alpha = 1;
    state.judgement_color = judgement_get_color(judgement);

    if (!is_undefined(diff_ms)) {
        state.last_precision = diff_ms;
        state.precision_timer = state.config.precision_duration_frames;
        state.precision_color = state.judgement_color;
    }

    if (struct_exists(state.counts, judgement)) {
        struct_set(state.counts, judgement, struct_get(state.counts, judgement) + 1);
    }

    var life_delta = struct_exists(state.config.life_delta, judgement) ? struct_get(state.config.life_delta, judgement) : 0;
    state.life = clamp(state.life + life_delta, 0, 1);

    return state.life;
}

/// @function judgement_step_feedback(state)
/// @description Atualiza timers e fades do HUD fora do Draw.
/// @param {Struct} state Estado do julgamento.
function judgement_step_feedback(state) {
    if (state.judgement_timer > 0) {
        state.judgement_timer = max(0, state.judgement_timer - 1);
        state.judgement_alpha = max(0, state.judgement_alpha - state.judgement_fade_step);
    }

    if (state.precision_timer > 0) {
        state.precision_timer = max(0, state.precision_timer - 1);
    }
}

/// @function judgement_get_count(state, key)
/// @description Retorna a quantidade acumulada de um julgamento.
/// @param {Struct} state Estado do julgamento.
/// @param {String} key Nome do julgamento.
/// @return {Real} Quantidade acumulada.
function judgement_get_count(state, key) {
    if (!struct_exists(state.counts, key)) {
        return 0;
    }

    return struct_get(state.counts, key);
}

/// @function judgement_calculate_results(state, failed, [total_notes])
/// @description Calcula accuracy, score e rank finais.
/// @param {Struct} state Estado do julgamento.
/// @param {Bool} failed Indica se a música terminou em falha.
/// @param {Real} [total_notes] Quantidade total de notas.
/// @return {Struct} Struct com accuracy, score e rank.
function judgement_calculate_results(state, failed, total_notes = undefined) {
    var note_count = is_undefined(total_notes) ? state.total_notes : total_notes;
    note_count = max(1, note_count);

    var perfect = judgement_get_count(state, "Perfect");
    var great = judgement_get_count(state, "Great");
    var bad = judgement_get_count(state, "Bad");
    var weighted_hits = (perfect * 1) + (great * 0.8) + (bad * 0.4);

    state.final_accuracy = clamp(weighted_hits / note_count, 0, 1);
    state.final_score = round(state.final_accuracy * 1000000);

    if (failed) {
        state.final_rank = "F";
    } else if (state.final_accuracy >= 0.95) {
        state.final_rank = "S";
    } else if (state.final_accuracy >= 0.9) {
        state.final_rank = "A";
    } else if (state.final_accuracy >= 0.8) {
        state.final_rank = "B";
    } else if (state.final_accuracy >= 0.7) {
        state.final_rank = "C";
    } else {
        state.final_rank = "D";
    }

    return {
        accuracy: state.final_accuracy,
        score: state.final_score,
        rank: state.final_rank
    };
}

/// @description Runtime do bot humano usado como automacao jogavel opcional.

#region Configuracao
/// @function human_bot_get_config()
/// @description Centraliza os parametros ajustaveis que tornam o bot imperfeito como um jogador real.
/// @return {Struct} Configuracao do bot humano.
function human_bot_get_config() {
    static _config = {
        // Diff desejado usa o mesmo contrato do julgamento: positivo = cedo, negativo = tarde.
        target_diff_mean_ms: -8,
        target_diff_jitter_ms: 22,
        lane_bias_ms: 6,
        correction_strength: 0.08,
        max_correction_ms: 16,

        // Limites de erro humano: falhas ocasionais, batidas ruins e fadiga gradual.
        miss_chance: 0.015,
        mistake_chance: 0.035,
        fatigue_per_hit_ms: 0.18,
        fatigue_recovery_ms: 0.04,
        fatigue_max_ms: 18,
        fatigue_miss_bonus: 0.02,

        // Pequenas diferencas entre dedos evitam acordes matematicamente perfeitos.
        chord_cluster_ms: 24,
        chord_stagger_min_ms: 3,
        chord_stagger_max_ms: 12,
        min_same_lane_gap_ms: 38,
        min_action_gap_jitter_ms: 8,

        // Erros intencionais ainda tentam ficar dentro da janela de Bad por padrao.
        mistake_min_abs_ms: 92,
        mistake_max_abs_ms: 132,
        max_fire_lateness_ms: 95,
        frame_grace_ms: 4
    };

    return _config;
}

/// @function human_bot_random_centered(range_ms)
/// @description Aproxima uma distribuicao normal simples sem dependencia externa.
/// @param {Real} range_ms Amplitude maxima aproximada.
/// @return {Real} Valor aleatorio centrado em zero.
function human_bot_random_centered(range_ms) {
    var roll = (
        random_range(-1, 1) +
        random_range(-1, 1) +
        random_range(-1, 1)
    ) / 3;

    return roll * range_ms;
}

/// @function human_bot_chance(probability)
/// @description Testa uma probabilidade normalizada entre 0 e 1.
/// @param {Real} probability Chance de sucesso.
/// @return {Bool} true quando a chance dispara.
function human_bot_chance(probability) {
    return random_range(0, 1) <= clamp(probability, 0, 1);
}
#endregion

#region Estado
/// @function human_bot_create_state([config])
/// @description Cria o estado isolado do bot para uma partida.
/// @param {Struct} [config] Configuracao opcional.
/// @return {Struct} Estado do bot humano.
function human_bot_create_state(config = undefined) {
    var cfg = is_struct(config) ? config : human_bot_get_config();

    return {
        enabled: false,
        config: cfg,
        random_seed: 0,
        randomised: false,
        lane_biases: [],
        lane_last_press_ms: [],
        lane_reserved_press_ms: [],
        last_cluster_target_time_ms: -1000000000,
        last_cluster_offset_ms: 0,
        fatigue_ms: 0,
        correction_ms: 0,
        planned_count: 0,
        attempted_count: 0,
        hit_count: 0,
        planned_miss_count: 0,
        mistake_count: 0,
        skipped_late_count: 0,
        last_summary: ""
    };
}

/// @function human_bot_set_enabled(state, enabled)
/// @description Liga/desliga o bot e randomiza a primeira partida em que ele entra ativo.
/// @param {Struct} state Estado do bot.
/// @param {Bool} enabled Novo estado.
function human_bot_set_enabled(state, enabled) {
    if (!is_struct(state)) {
        return;
    }

    state.enabled = enabled;

    if (enabled && !state.randomised) {
        state.random_seed = randomise();
        state.randomised = true;
    }
}

/// @function human_bot_ensure_lane_data(state, lane_count)
/// @description Inicializa vieses por lane e reservas de aperto por dedo.
/// @param {Struct} state Estado do bot.
/// @param {Real} lane_count Quantidade de lanes ativas.
function human_bot_ensure_lane_data(state, lane_count) {
    var cfg = state.config;
    var safe_lane_count = max(1, floor(lane_count));

    while (array_length(state.lane_biases) < safe_lane_count) {
        array_push(state.lane_biases, random_range(-cfg.lane_bias_ms, cfg.lane_bias_ms));
        array_push(state.lane_last_press_ms, -1000000000);
        array_push(state.lane_reserved_press_ms, -1000000000);
    }
}

/// @function human_bot_get_summary(state)
/// @description Resume o estado atual para HUD, relatorio e logs.
/// @param {Struct} state Estado do bot.
/// @return {String} Texto curto do estado.
function human_bot_get_summary(state) {
    if (!is_struct(state)) {
        return "indisponivel";
    }

    return
        "tentativas " + string(state.attempted_count) +
        ", acertos " + string(state.hit_count) +
        ", misses planejados " + string(state.planned_miss_count) +
        ", erros " + string(state.mistake_count) +
        ", fadiga " + string_format(state.fatigue_ms, 0, 2) + " ms";
}
#endregion

#region Planejamento
/// @function human_bot_get_note_real(note_id, key, fallback)
/// @description Le uma variavel da nota com fallback seguro.
/// @param {Id.Instance} note_id Instancia da nota.
/// @param {String} key Nome da variavel.
/// @param {Real} fallback Valor padrao.
/// @return {Real} Valor lido.
function human_bot_get_note_real(note_id, key, fallback) {
    if (!instance_exists(note_id) || !variable_instance_exists(note_id, key)) {
        return fallback;
    }

    var value = variable_instance_get(note_id, key);
    return is_undefined(value) ? fallback : value;
}

/// @function human_bot_note_has_plan(note_id)
/// @description Informa se uma nota ja recebeu decisao do bot.
/// @param {Id.Instance} note_id Instancia da nota.
/// @return {Bool} true quando a nota ja tem plano.
function human_bot_note_has_plan(note_id) {
    return
        instance_exists(note_id) &&
        variable_instance_exists(note_id, "human_bot_has_plan") &&
        variable_instance_get(note_id, "human_bot_has_plan");
}

/// @function human_bot_plan_note(state, note_id, current_time_ms, lane_count)
/// @description Define quando e se o bot tentara acertar uma nota especifica.
/// @param {Struct} state Estado do bot.
/// @param {Id.Instance} note_id Instancia da nota.
/// @param {Real} current_time_ms Tempo atual da musica.
/// @param {Real} lane_count Quantidade de lanes ativas.
function human_bot_plan_note(state, note_id, current_time_ms, lane_count) {
    if (!is_struct(state) || !instance_exists(note_id)) {
        return;
    }

    var cfg = state.config;
    human_bot_ensure_lane_data(state, lane_count);

    var lane_value = clamp(floor(human_bot_get_note_real(note_id, "target_lane", 0)), 0, max(0, lane_count - 1));
    var target_time = human_bot_get_note_real(note_id, "hit_time", current_time_ms);
    var fatigue_ratio = clamp(state.fatigue_ms / max(1, cfg.fatigue_max_ms), 0, 1);
    var miss_probability = cfg.miss_chance + (fatigue_ratio * cfg.fatigue_miss_bonus);
    var will_hit = !human_bot_chance(miss_probability);
    var is_mistake = false;
    var target_diff = cfg.target_diff_mean_ms +
        human_bot_random_centered(cfg.target_diff_jitter_ms) +
        state.lane_biases[lane_value] +
        state.correction_ms -
        state.fatigue_ms;

    if (will_hit && human_bot_chance(cfg.mistake_chance)) {
        is_mistake = true;
        target_diff = (human_bot_chance(0.5) ? 1 : -1) * random_range(cfg.mistake_min_abs_ms, cfg.mistake_max_abs_ms);
    }

    var fire_time = target_time - target_diff;

    if (abs(target_time - state.last_cluster_target_time_ms) <= cfg.chord_cluster_ms) {
        state.last_cluster_offset_ms += random_range(cfg.chord_stagger_min_ms, cfg.chord_stagger_max_ms);
        fire_time += state.last_cluster_offset_ms;
        target_diff = target_time - fire_time;
    } else {
        state.last_cluster_target_time_ms = target_time;
        state.last_cluster_offset_ms = 0;
    }

    // Usa tambem a reserva futura para impedir dois planos irreais na mesma lane.
    var lane_next_allowed = max(state.lane_last_press_ms[lane_value], state.lane_reserved_press_ms[lane_value]) + cfg.min_same_lane_gap_ms;
    if (fire_time < lane_next_allowed) {
        fire_time = lane_next_allowed + random_range(0, cfg.min_action_gap_jitter_ms);
        target_diff = target_time - fire_time;
    }

    variable_instance_set(note_id, "human_bot_has_plan", true);
    variable_instance_set(note_id, "human_bot_will_hit", will_hit);
    variable_instance_set(note_id, "human_bot_fire_time_ms", fire_time);
    variable_instance_set(note_id, "human_bot_target_diff_ms", target_diff);
    variable_instance_set(note_id, "human_bot_plan_reason", will_hit ? (is_mistake ? "erro_humano" : "normal") : "miss_humano");
    variable_instance_set(note_id, "human_bot_fired", false);

    if (will_hit) {
        state.lane_reserved_press_ms[lane_value] = fire_time;
    }

    state.planned_count += 1;
    if (!will_hit) {
        state.planned_miss_count += 1;
    }
    if (is_mistake) {
        state.mistake_count += 1;
    }
}

/// @function human_bot_step(state, current_time_ms, lane_count)
/// @description Planeja notas novas e retorna apertos que devem acontecer neste Step.
/// @param {Struct} state Estado do bot.
/// @param {Real} current_time_ms Tempo atual da musica.
/// @param {Real} lane_count Quantidade de lanes ativas.
/// @return {Array<Struct>} Acoes de input simuladas.
function human_bot_step(state, current_time_ms, lane_count) {
    var actions = [];

    if (!is_struct(state) || !state.enabled) {
        return actions;
    }

    var cfg = state.config;
    human_bot_ensure_lane_data(state, lane_count);
    state.fatigue_ms = max(0, state.fatigue_ms - cfg.fatigue_recovery_ms);

    var note_count = instance_number(obj_note);
    for (var i = 0; i < note_count; i++) {
        var note_id = instance_find(obj_note, i);
        if (note_id == noone || !instance_exists(note_id)) {
            continue;
        }

        if (human_bot_get_note_real(note_id, "has_judged", false)) {
            continue;
        }

        if (!human_bot_note_has_plan(note_id)) {
            human_bot_plan_note(state, note_id, current_time_ms, lane_count);
        }

        var will_hit = variable_instance_exists(note_id, "human_bot_will_hit") && variable_instance_get(note_id, "human_bot_will_hit");
        var already_fired = variable_instance_exists(note_id, "human_bot_fired") && variable_instance_get(note_id, "human_bot_fired");
        if (!will_hit || already_fired) {
            continue;
        }

        var fire_time = human_bot_get_note_real(note_id, "human_bot_fire_time_ms", current_time_ms + 1000000);
        if ((current_time_ms + cfg.frame_grace_ms) < fire_time) {
            continue;
        }

        if ((current_time_ms - fire_time) > cfg.max_fire_lateness_ms) {
            variable_instance_set(note_id, "human_bot_will_hit", false);
            variable_instance_set(note_id, "human_bot_plan_reason", "tarde_demais");
            state.skipped_late_count += 1;
            state.planned_miss_count += 1;
            continue;
        }

        var lane_value = clamp(floor(human_bot_get_note_real(note_id, "target_lane", 0)), 0, max(0, lane_count - 1));
        var planned_diff = human_bot_get_note_real(note_id, "human_bot_target_diff_ms", 0);
        var reason = variable_instance_exists(note_id, "human_bot_plan_reason")
            ? variable_instance_get(note_id, "human_bot_plan_reason")
            : "normal";

        array_push(actions, {
            lane: lane_value,
            note_id: note_id,
            fire_time_ms: fire_time,
            planned_diff_ms: planned_diff,
            reason: reason
        });

        variable_instance_set(note_id, "human_bot_fired", true);
        state.lane_last_press_ms[lane_value] = current_time_ms;
        state.lane_reserved_press_ms[lane_value] = max(state.lane_reserved_press_ms[lane_value], current_time_ms);
        state.attempted_count += 1;
    }

    return actions;
}

/// @function human_bot_record_result(state, diff_ms, judgement_result, lane_value)
/// @description Ajusta fadiga e correcao de timing depois de cada tentativa julgada.
/// @param {Struct} state Estado do bot.
/// @param {Real} diff_ms Diferenca medida pelo julgamento.
/// @param {String} judgement_result Resultado aplicado.
/// @param {Real} lane_value Lane usada.
function human_bot_record_result(state, diff_ms, judgement_result, lane_value) {
    if (!is_struct(state)) {
        return;
    }

    var cfg = state.config;
    state.fatigue_ms = clamp(state.fatigue_ms + cfg.fatigue_per_hit_ms, 0, cfg.fatigue_max_ms);
    state.correction_ms = clamp(
        state.correction_ms + (-diff_ms * cfg.correction_strength),
        -cfg.max_correction_ms,
        cfg.max_correction_ms
    );

    if (judgement_result == "Perfect" || judgement_result == "Great") {
        state.hit_count += 1;
    }

    state.last_summary = human_bot_get_summary(state);
}
#endregion

/// @description Modelo das entradas de opcoes exibidas no submenu.

/// @function options_set_music_volume_percent(value)
/// @description Ajusta e persiste o volume da musica em percentual.
/// @param {Real} value Valor em percentual.
function options_set_music_volume_percent(value) {
    var clamped = clamp(value, 0, 100);
    global.music_volume = clamped / 100;
    options_apply_audio_settings();
    options_save_settings();
}

/// @function options_set_effects_volume_percent(value)
/// @description Ajusta e persiste o volume dos efeitos em percentual.
/// @param {Real} value Valor em percentual.
function options_set_effects_volume_percent(value) {
    var clamped = clamp(value, 0, 100);
    global.effects_volume = clamped / 100;
    options_apply_audio_settings();
    options_save_settings();
}

/// @function options_get_latency_level_values()
/// @description Retorna niveis fechados de atraso artificial para testes tecnicos.
/// @return {Array<Real>} Valores em milissegundos.
function options_get_latency_level_values() {
    static _values = [0, 50, 100, 150, 300];
    return _values;
}

/// @function options_get_latency_level_index()
/// @description Encontra o indice mais proximo do atraso artificial atual.
/// @return {Real} Indice usado pela entrada de escolha.
function options_get_latency_level_index() {
    var values = options_get_latency_level_values();
    var current = variable_global_exists("debug_audio_late_ms") ? global.debug_audio_late_ms : 0;
    var best_index = 0;
    var best_distance = abs(current - values[0]);

    for (var i = 1; i < array_length(values); i++) {
        var distance = abs(current - values[i]);
        if (distance < best_distance) {
            best_distance = distance;
            best_index = i;
        }
    }

    return best_index;
}

/// @function options_set_latency_level_index(index)
/// @description Aplica um nivel fechado de atraso artificial.
/// @param {Real} index Indice solicitado pela UI.
function options_set_latency_level_index(index) {
    var values = options_get_latency_level_values();
    var clamped = clamp(round(index), 0, array_length(values) - 1);
    global.debug_audio_late_ms = values[clamped];
    options_save_settings();
}

/// @function options_get_latency_level_text()
/// @description Texto exibido para o atraso artificial atual.
/// @return {String} Valor formatado.
function options_get_latency_level_text() {
    var values = options_get_latency_level_values();
    return string(values[options_get_latency_level_index()]) + " ms";
}

/// @function options_create_entries()
/// @description Cria as entradas configuraveis usadas no menu de opcoes.
/// @return {Array<Struct>} Array de entradas configuraveis.
function options_create_entries() {
    var selected_method = options_get_calibration_method();
    var entries = [
        {
            label: "Metodo de Calibracao",
            type: "choice",
            min: 0,
            max: array_length(options_get_calibration_method_values()) - 1,
            step: 1,
            get: function() {
                return options_get_calibration_method_index();
            },
            set: function(value) {
                options_set_calibration_method_index(value);
            },
            display: function() {
                return options_get_calibration_method_label();
            }
        }
    ];

    // A escolha e uma identidade declarada, nao deteccao do dispositivo ativo.
    // "Sessao" usa string vazia e mantem qualquer aprendizado apenas em memoria.
    array_push(entries, {
        label: "Saida Declarada",
        type: "choice",
        min: 0,
        max: array_length(options_get_output_route_ids()) - 1,
        step: 1,
        get: function() {
            return options_get_output_route_index();
        },
        set: function(value) {
            options_set_output_route_index(value);
        },
        display: function() {
            return options_get_output_route_label();
        }
    });

    // O alias visual complementa a rota de audio. Ele e uma declaracao do
    // usuario, nao deteccao nem verificacao automatica do monitor em uso.
    array_push(entries, {
        label: "Apresentacao Declarada",
        type: "choice",
        min: 0,
        max: array_length(options_get_presentation_context_ids()) - 1,
        step: 1,
        get: function() {
            return options_get_presentation_context_index();
        },
        set: function(value) {
            options_set_presentation_context_index(value);
        },
        display: function() {
            return options_get_presentation_context_label();
        }
    });

    // O preset manual e o unico que expoe ajuste direto de offset pelo jogador.
    if (selected_method == "manual") {
        array_push(entries, {
            label: "Offset Manual",
            type: "range",
            min: -250,
            max: 250,
            step: 5,
            suffix: " ms",
            get: function() {
                return variable_global_exists("player_offset") ? global.player_offset : 0;
            },
            set: function(value) {
                var previous = variable_global_exists("player_offset") ? global.player_offset : 0;
                global.player_offset = clamp(value, -250, 250);
                global.offset_user = global.player_offset;

                if (global.player_offset != previous) {
                    match_report_record_manual_offset_adjustment();
                }

                options_save_settings();
            }
        });
    }

    // O tap test fica dentro de opcoes para manter a escolha de metodo em um unico lugar.
    if (selected_method == "tap_test") {
        array_push(entries, {
            label: "Tap test",
            type: "action",
            display_text: "Abrir",
            run: function() {
                match_report_record_tap_test_run();
                global.chart_mode = "calibration";
                global.chart_bpm = 120;
                global.chart_file = undefined;
                global.chart_save_path = undefined;
                room_goto(rm_calibration);
            }
        });
    }

    array_push(entries, {
        label: "Informacoes de Debug",
        type: "toggle",
        get: function() {
            return variable_global_exists("debug_info_enabled") ? global.debug_info_enabled : true;
        },
        set: function(value) {
            global.debug_info_enabled = value;
            options_save_settings();
        }
    });

    array_push(entries, {
        label: "Som de Hit",
        type: "toggle",
        get: function() {
            return variable_global_exists("hit_sound_enabled") ? global.hit_sound_enabled : settings_get_defaults().hit_sound_enabled;
        },
        set: function(value) {
            global.hit_sound_enabled = value;
            options_save_settings();
        }
    });

    array_push(entries, {
        label: "Bot Humano",
        type: "toggle",
        get: function() {
            return variable_global_exists("human_bot_enabled") ? global.human_bot_enabled : false;
        },
        set: function(value) {
            global.human_bot_enabled = value;
            options_save_settings();
        }
    });

    array_push(entries, {
        label: "Gerar Relatorio",
        type: "toggle",
        get: function() {
            return variable_global_exists("match_report_enabled") ? global.match_report_enabled : false;
        },
        set: function(value) {
            global.match_report_enabled = value;
            options_save_settings();
        }
    });

    array_push(entries, {
        label: "Latencia Artificial",
        type: "choice",
        min: 0,
        max: array_length(options_get_latency_level_values()) - 1,
        step: 1,
        get: function() {
            return options_get_latency_level_index();
        },
        set: function(value) {
            options_set_latency_level_index(value);
        },
        display: function() {
            return options_get_latency_level_text();
        }
    });

    array_push(entries, {
        label: "Volume da Musica",
        type: "range",
        min: 0,
        max: 100,
        step: 5,
        suffix: "%",
        get: function() {
            var volume = variable_global_exists("music_volume") ? global.music_volume : 1;
            return round(clamp(volume, 0, 1) * 100);
        },
        set: function(value) {
            options_set_music_volume_percent(value);
        }
    });

    array_push(entries, {
        label: "Volume dos Efeitos",
        type: "range",
        min: 0,
        max: 100,
        step: 5,
        suffix: "%",
        get: function() {
            var volume = variable_global_exists("effects_volume") ? global.effects_volume : 1;
            return round(clamp(volume, 0, 1) * 100);
        },
        set: function(value) {
            options_set_effects_volume_percent(value);
        }
    });

    return entries;
}

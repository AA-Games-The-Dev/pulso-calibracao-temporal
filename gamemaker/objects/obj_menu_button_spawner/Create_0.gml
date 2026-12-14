/// @description Cria os botoes do menu principal e controla a transicao para opcoes.

options_ensure_globals();
options_apply_audio_settings();

if (scr_matrix_debug_tools_bootstrap()) {
    exit;
}

start_x = x;
start_y = y;
self_id = id;
menu_layer_name = layer_get_name(layer);
menu_state = "main";
menu_buttons = [];
menu_exit_pending = 0;
menu_exit_callback = noone;
chart_bpm_request_id = noone;
chart_bpm_default = 120;

var spacing = sprite_get_height(spr_buttons) + 12;
var offset_distance = sprite_get_width(spr_buttons) + 64;
var stagger_frames = 6;
var anim_speed = 0.05;

/// @function menu_on_button_exit_complete
/// @description Recebe a notificacao quando um botao termina sua animacao de saida.
menu_on_button_exit_complete = function(btn_id) {
    menu_exit_pending = max(0, menu_exit_pending - 1);

    if (menu_exit_pending == 0) {
        var exit_callback = menu_exit_callback;
        menu_exit_callback = noone;

        if (exit_callback != noone && is_callable(exit_callback)) {
            method_call(exit_callback);
        }
    }
};

/// @function menu_begin_exit
/// @description Inicia a saida dos botoes do menu principal.
menu_begin_exit = function(after_exit_callback) {
    if (menu_exit_pending > 0) {
        return;
    }

    menu_exit_callback = after_exit_callback;
    menu_exit_pending = 0;

    for (var i = 0; i < array_length(menu_buttons); i++) {
        var button_instance = menu_buttons[i];

        if (instance_exists(button_instance)) {
            menu_exit_pending += 1;

            with (button_instance) {
                btn_enabled = false;
                menu_anim_direction = -1;
                menu_anim_elapsed = 0;
                menu_anim_active = true;
                menu_anim_progress = 1;
                menu_exit_callback = other.menu_on_button_exit_complete;
            }
        }
    }

    if (menu_exit_pending <= 0) {
        var exit_callback = menu_exit_callback;
        menu_exit_callback = noone;

        if (exit_callback != noone && is_callable(exit_callback)) {
            method_call(exit_callback);
        }
    }
};

/// @function menu_restore_main_buttons
/// @description Reinicia a animacao de entrada dos botoes principais.
menu_restore_main_buttons = function() {
    with (obj_menu_button) {
        if (variable_instance_exists(id, "menu_reset_animation") && is_callable(menu_reset_animation)) {
            menu_reset_animation();
        } else {
            menu_anim_progress = 0;
            menu_anim_elapsed = 0;
            menu_anim_active = true;
            menu_anim_direction = 1;
            btn_enabled = false;
            x = menu_offset_x;
        }
    }
};

/// @function menu_open_options
/// @description Troca do menu principal para o submenu de opcoes.
menu_open_options = function() {
    if (menu_state != "main") {
        return;
    }

    menu_state = "transition_to_options";
    menu_begin_exit(function() {
        var options_origin_x = room_width * 0.5;
        var options_origin_y = room_height * 0.25;
        var options_instance = instance_create_layer(options_origin_x, options_origin_y, menu_layer_name, obj_options_manager);

        if (options_instance != noone) {
            options_instance.menu_spawner = self_id;
            menu_state = "options";
        } else {
            menu_state = "main";
            menu_restore_main_buttons();
        }
    });
};

/// @function menu_return_from_options
/// @description Restaura o menu principal apos o fechamento do submenu.
menu_return_from_options = function() {
    menu_state = "main";
    menu_exit_pending = 0;
    menu_exit_callback = noone;
    menu_restore_main_buttons();
};

/// @function menu_start_chart_editor
/// @description Entra no editor de chart com o BPM ja validado pelo fluxo do menu.
menu_start_chart_editor = function(selected_bpm) {
    global.chart_mode = "record";
    global.chart_file = undefined;
    global.chart_save_path = "charts/custom_chart.json";
    global.chart_bpm = selected_bpm;
    room_goto(rm_music);
};

/// @function menu_request_chart_bpm
/// @description Abre o dialogo assincrono de BPM sem usar get_integer, que gera aviso deprecated.
menu_request_chart_bpm = function() {
    if (chart_bpm_request_id != noone) {
        return;
    }

    chart_bpm_default = variable_global_exists("chart_bpm") ? global.chart_bpm : 120;
    chart_bpm_request_id = get_integer_async("Informe o BPM da musica:", chart_bpm_default);
};

var menu_entries = [
    {
        text: "Jogar",
        action: function() {
            global.chart_mode = "play";
            global.chart_file = undefined;
            global.chart_save_path = undefined;
            room_goto(rm_music);
        }
    },
    {
        text: "Tap test",
        action: function() {
            options_set_calibration_method("tap_test");
            match_report_record_tap_test_run();
            global.chart_mode = "calibration";
            global.chart_bpm = 120;
            global.chart_file = undefined;
            global.chart_save_path = undefined;
            room_goto(rm_calibration);
        }
    },
    {
        text: "Criar Chart",
        action: function() {
            if (instance_exists(obj_menu_button_spawner)) {
                with (obj_menu_button_spawner) {
                    menu_request_chart_bpm();
                }
            }
        }
    },
    {
        text: "Opcoes",
        action: function() {
            if (instance_exists(obj_menu_button_spawner)) {
                with (obj_menu_button_spawner) {
                    menu_open_options();
                }
            }
        }
    },
    {
        text: "Sair",
        action: function() {
            game_end();
        }
    }
];

for (var i = 0; i < array_length(menu_entries); i++) {
    var entry = menu_entries[i];
    var button_y = start_y + (i * spacing);
    var target_x = start_x;
    var offset_x = start_x - offset_distance;
    var button_instance = instance_create_layer(offset_x, button_y, menu_layer_name, obj_menu_button);

    if (button_instance != noone) {
        button_instance.btn_text = entry.text;
        button_instance.btn_action = entry.action;
        button_instance.menu_target_x = target_x;
        button_instance.menu_offset_x = offset_x;
        button_instance.menu_anim_index = i;
        button_instance.menu_anim_delay_frames = stagger_frames;
        button_instance.menu_anim_speed = anim_speed;
        button_instance.menu_anim_progress = 0;
        button_instance.menu_anim_elapsed = 0;
        button_instance.menu_anim_active = true;
        button_instance.menu_anim_direction = 1;
        button_instance.menu_anim_max_index = array_length(menu_entries) - 1;
        button_instance.menu_exit_callback = menu_on_button_exit_complete;
        array_push(menu_buttons, button_instance);
    }
}

menu_restore_main_buttons();

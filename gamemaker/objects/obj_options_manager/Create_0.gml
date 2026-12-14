/// @description Configura o submenu de opcoes e seus filhos controlados.

options_ensure_globals();
options_apply_audio_settings();

origin_x = x;
origin_y = y;
layer_name = layer_get_name(layer);
manager_id = id;
menu_spawner = noone;

anim_progress = 0;
anim_direction = 1;
anim_speed = 0.1;
input_enabled = false;
state = "enter";
exit_notified = false;
row_spacing = 56;
panel_width = 520;
arrow_gap = 10;
option_arrows = [];
option_action_buttons = [];
back_button = noone;
reset_save_button = noone;
title_text = "Opcoes";
scroll_offset = 0;
scroll_render_offset = 0;
scroll_smooth_speed = 0.24;
visible_rows = 4;
options_status_text = "";
options_status_timer = 0;

/// @function options_is_input_enabled
/// @description Informa se as setas e atalhos podem ser usados.
options_is_input_enabled = function() {
    return input_enabled;
};

/// @function options_get_offset_x
/// @description Retorna o deslocamento horizontal usado na animacao.
options_get_offset_x = function() {
    return (1 - anim_progress) * 64;
};

/// @function options_get_center_x
/// @description Retorna o centro atual do painel.
options_get_center_x = function() {
    return origin_x + options_get_offset_x();
};

/// @function options_get_total_rows
/// @description Retorna a quantidade de linhas rolaveis do painel.
options_get_total_rows = function() {
    return array_length(options_list);
};

/// @function options_get_max_scroll
/// @description Calcula o scroll maximo visivel.
options_get_max_scroll = function() {
    return max(0, options_get_total_rows() - visible_rows);
};

/// @function options_clamp_scroll
/// @description Mantem o scroll dentro do intervalo valido.
options_clamp_scroll = function() {
    scroll_offset = clamp(scroll_offset, 0, options_get_max_scroll());
};

/// @function options_get_row_y
/// @description Retorna a posicao Y de uma linha do painel.
options_get_row_y = function(index) {
    return origin_y + (index * row_spacing) - (scroll_render_offset * row_spacing);
};

/// @function options_get_arrow_x
/// @description Retorna a posicao X de uma seta lateral.
options_get_arrow_x = function(index, image_xscale) {
    var arrow_distance = (panel_width * 0.5) + arrow_gap;
    return options_get_center_x() + (arrow_distance * image_xscale);
};

/// @function options_get_footer_y
/// @description Mantem os botoes fixos dentro da altura visivel da sala.
/// @return {Real} Posicao Y dos botoes de rodape.
options_get_footer_y = function() {
    return min(room_height - 28, origin_y + (visible_rows * row_spacing) + 18);
};

/// @function options_is_row_visible
/// @description Informa se a linha esta no viewport atual.
options_is_row_visible = function(index) {
    var row_y = options_get_row_y(index);
    var viewport_top = origin_y - (row_spacing * 0.5);
    var viewport_bottom = origin_y + ((visible_rows - 0.5) * row_spacing);
    return row_y >= viewport_top && row_y <= viewport_bottom;
};

/// @function options_can_interact_with_row
/// @description Libera clique apenas em linhas estaveis e logicamente visiveis.
options_can_interact_with_row = function(index) {
    if (!input_enabled) {
        return false;
    }

    var is_target_visible = index >= scroll_offset && index < scroll_offset + visible_rows;
    var scroll_settled = abs(scroll_render_offset - scroll_offset) <= 0.08;
    return is_target_visible && scroll_settled;
};

/// @function options_get_display_value
/// @description Formata o valor exibido na coluna da direita.
options_get_display_value = function(index) {
    if (index < 0 || index >= array_length(options_list)) {
        return "";
    }

    var entry = options_list[index];
    if (entry.type == "action") {
        return struct_exists(entry, "display_text") ? entry.display_text : "Executar";
    }

    if (entry.type == "toggle") {
        return entry.get() ? "Ativado" : "Desativado";
    }

    if (entry.type == "choice" && struct_exists(entry, "display") && is_callable(entry.display)) {
        return entry.display();
    }

    var suffix = struct_exists(entry, "suffix") ? entry.suffix : "";
    return string_format(entry.get(), 0, 0) + suffix;
};

/// @function options_show_status
/// @description Exibe uma mensagem curta de retorno para botoes de acao.
/// @param {String} message Texto exibido abaixo das opcoes.
options_show_status = function(message) {
    options_status_text = string(message);
    options_status_timer = 150;
};

/// @function options_configure_footer_button(button_instance, text, horizontal_scale)
/// @description Aplica o visual padrao spr_buttons aos botoes fixos do rodape.
/// @param {Id.Instance} button_instance Instancia de obj_button.
/// @param {String} text Texto exibido no botao.
/// @param {Real} horizontal_scale Escala horizontal para acomodar textos maiores.
options_configure_footer_button = function(button_instance, text, horizontal_scale) {
    if (button_instance == noone) {
        return;
    }

    button_instance.sprite_index = spr_buttons;
    button_instance.image_xscale = horizontal_scale;
    button_instance.image_yscale = 1;
    button_instance.btn_width = sprite_get_width(spr_buttons) * abs(horizontal_scale);
    button_instance.btn_height = sprite_get_height(spr_buttons);
    button_instance.btn_draw_width = button_instance.btn_width;
    button_instance.btn_draw_height = button_instance.btn_height;
    button_instance.btn_text = text;
    button_instance.btn_font = fnt_game_font;
    button_instance.btn_enabled = false;
    button_instance.visible = false;
};

/// @function options_adjust_value
/// @description Aplica ajuste em uma entrada do painel.
options_adjust_value = function(index, direction_sign) {
    if (!input_enabled || index < 0 || index >= array_length(options_list)) {
        return;
    }

    var entry = options_list[index];
    if (entry.type == "action") {
        if (struct_exists(entry, "run") && is_callable(entry.run)) {
            entry.run();
        }
        return;
    }

    if (entry.type == "toggle") {
        entry.set(!entry.get());
        return;
    }

    var step = struct_exists(entry, "step") ? entry.step : 1;
    var min_value = struct_exists(entry, "min") ? entry.min : 0;
    var max_value = struct_exists(entry, "max") ? entry.max : 100;
    var next_value = clamp(entry.get() + (step * direction_sign), min_value, max_value);
    entry.set(next_value);

    if (entry.type == "choice") {
        options_rebuild_entries();
    }
};

/// @function options_run_action
/// @description Executa a acao associada a uma linha do painel.
/// @param {Real} index Indice da entrada.
options_run_action = function(index) {
    if (!input_enabled || index < 0 || index >= array_length(options_list)) {
        return;
    }

    var entry = options_list[index];
    if (entry.type == "action" && struct_exists(entry, "run") && is_callable(entry.run)) {
        entry.run();
    }
};

/// @function destroy_owned_children
/// @description Destroi setas e botao pertencentes ao submenu.
destroy_owned_children = function() {
    for (var i = 0; i < array_length(option_arrows); i++) {
        var arrow_instance = option_arrows[i];
        if (instance_exists(arrow_instance)) {
            with (arrow_instance) {
                instance_destroy();
            }
        }
    }

    option_arrows = [];

    for (var action_i = 0; action_i < array_length(option_action_buttons); action_i++) {
        var action_button = option_action_buttons[action_i];
        if (instance_exists(action_button)) {
            with (action_button) {
                instance_destroy();
            }
        }
    }

    option_action_buttons = [];

    if (instance_exists(back_button)) {
        with (back_button) {
            instance_destroy();
        }
    }

    back_button = noone;

    if (instance_exists(reset_save_button)) {
        with (reset_save_button) {
            instance_destroy();
        }
    }

    reset_save_button = noone;
};

/// @function spawn_owned_children
/// @description Cria os controles auxiliares do submenu.
spawn_owned_children = function() {
    destroy_owned_children();

    for (var i = 0; i < array_length(options_list); i++) {
        var row_y = options_get_row_y(i);
        var entry = options_list[i];

        if (entry.type == "action") {
            var action_button = instance_create_depth(options_get_center_x() + (panel_width * 0.34), row_y, depth - 1, obj_button);
            if (action_button != noone) {
                options_configure_footer_button(action_button, options_get_display_value(i), 0.8);
                action_button.manager_id = manager_id;
                action_button.option_index = i;
                action_button.btn_action = method(action_button, function() {
                    if (instance_exists(manager_id)) {
                        manager_id.options_run_action(option_index);
                    }
                });
                array_push(option_action_buttons, action_button);
            }
            continue;
        }

        var left_arrow = instance_create_depth(options_get_center_x() - 64, row_y, depth - 1, obj_option_arrow);
        if (left_arrow != noone) {
            left_arrow.manager_id = manager_id;
            left_arrow.option_index = i;
            left_arrow.image_xscale = -1;
            array_push(option_arrows, left_arrow);
        }

        var right_arrow = instance_create_depth(options_get_center_x() - 64, row_y, depth - 1, obj_option_arrow);
        if (right_arrow != noone) {
            right_arrow.manager_id = manager_id;
            right_arrow.option_index = i;
            right_arrow.image_xscale = 1;
            array_push(option_arrows, right_arrow);
        }
    }

    var controls_y = options_get_footer_y();
    back_button = instance_create_depth(options_get_center_x() - 132, controls_y, depth - 1, obj_button);

    if (back_button != noone) {
        options_configure_footer_button(back_button, "Voltar", 1);
        back_button.manager_id = manager_id;
        back_button.btn_action = method(back_button, function() {
            if (instance_exists(manager_id)) {
                manager_id.options_begin_exit();
            }
        });
    }

    reset_save_button = instance_create_depth(options_get_center_x() + 132, controls_y, depth - 1, obj_button);

    if (reset_save_button != noone) {
        options_configure_footer_button(reset_save_button, "Resetar Save", 1.35);
        reset_save_button.manager_id = manager_id;
        reset_save_button.btn_action = method(reset_save_button, function() {
            if (instance_exists(manager_id)) {
                options_reset_saved_settings();
                manager_id.options_show_status("Save reiniciado para os valores padrao.");
            }
        });
    }
};

/// @function options_rebuild_entries
/// @description Recria a lista dinamica de opcoes quando o preset muda.
options_rebuild_entries = function() {
    var previous_scroll = scroll_offset;
    options_list = options_create_entries();
    options_clamp_scroll();
    scroll_offset = clamp(previous_scroll, 0, options_get_max_scroll());
    scroll_render_offset = clamp(scroll_render_offset, 0, options_get_max_scroll());
    spawn_owned_children();
};

/// @function sync_owned_children
/// @description Atualiza posicoes e visibilidade dos filhos.
sync_owned_children = function() {
    for (var i = 0; i < array_length(option_arrows); i++) {
        var arrow_instance = option_arrows[i];
        if (instance_exists(arrow_instance)) {
            with (arrow_instance) {
                x = other.options_get_arrow_x(option_index, image_xscale);
                y = other.options_get_row_y(option_index);
                visible = other.options_is_row_visible(option_index) && other.anim_progress > 0;
                input_enabled = other.options_can_interact_with_row(option_index);
            }
        }
    }

    for (var action_i = 0; action_i < array_length(option_action_buttons); action_i++) {
        var action_button = option_action_buttons[action_i];
        if (instance_exists(action_button)) {
            with (action_button) {
                x = other.options_get_center_x() + (other.panel_width * 0.34);
                y = other.options_get_row_y(option_index);
                visible = other.options_is_row_visible(option_index) && other.anim_progress > 0;
                btn_enabled = other.options_can_interact_with_row(option_index);
            }
        }
    }

    if (instance_exists(back_button)) {
        with (back_button) {
            x = other.options_get_center_x() - 132;
            y = other.options_get_footer_y();
            visible = other.anim_progress > 0;
            btn_enabled = other.input_enabled;
        }
    }

    if (instance_exists(reset_save_button)) {
        with (reset_save_button) {
            x = other.options_get_center_x() + 132;
            y = other.options_get_footer_y();
            visible = other.anim_progress > 0;
            btn_enabled = other.input_enabled;
        }
    }
};

/// @function options_begin_exit
/// @description Inicia a saida animada do submenu.
options_begin_exit = function() {
    if (state == "exit") {
        return;
    }

    state = "exit";
    anim_direction = -1;
    input_enabled = false;

    if (instance_exists(back_button)) {
        with (back_button) {
            btn_enabled = false;
        }
    }

    if (instance_exists(reset_save_button)) {
        with (reset_save_button) {
            btn_enabled = false;
        }
    }

    for (var action_i = 0; action_i < array_length(option_action_buttons); action_i++) {
        var action_button = option_action_buttons[action_i];
        if (instance_exists(action_button)) {
            with (action_button) {
                btn_enabled = false;
            }
        }
    }
};

options_list = options_create_entries();
spawn_owned_children();

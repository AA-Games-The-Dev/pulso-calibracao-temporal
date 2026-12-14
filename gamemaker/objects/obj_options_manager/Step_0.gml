/// @description Atualiza animacao, scroll e ciclo de vida do submenu de opcoes.

if (anim_direction != 0) {
    anim_progress = clamp(anim_progress + (anim_speed * anim_direction), 0, 1);

    if (anim_direction > 0 && anim_progress >= 1) {
        anim_progress = 1;
        anim_direction = 0;
        state = "idle";
        input_enabled = true;

        if (instance_exists(back_button)) {
            with (back_button) {
                btn_enabled = true;
                visible = true;
            }
        }
    }

    if (anim_direction < 0 && anim_progress <= 0) {
        anim_progress = 0;
        anim_direction = 0;
    }
}

if (input_enabled) {
    var scroll_delta = 0;

    if (mouse_wheel_up()) {
        scroll_delta -= 1;
    }

    if (mouse_wheel_down()) {
        scroll_delta += 1;
    }

    if (keyboard_check_pressed(vk_pageup)) {
        scroll_delta -= visible_rows;
    }

    if (keyboard_check_pressed(vk_pagedown)) {
        scroll_delta += visible_rows;
    }

    if (keyboard_check_pressed(vk_up)) {
        scroll_delta -= 1;
    }

    if (keyboard_check_pressed(vk_down)) {
        scroll_delta += 1;
    }

    if (scroll_delta != 0) {
        scroll_offset += scroll_delta;
        options_clamp_scroll();
    }
}

scroll_render_offset = lerp(scroll_render_offset, scroll_offset, scroll_smooth_speed);
if (abs(scroll_render_offset - scroll_offset) <= 0.01) {
    scroll_render_offset = scroll_offset;
}

if (options_status_timer > 0) {
    options_status_timer -= 1;
}

sync_owned_children();

if (input_enabled && keyboard_check_pressed(vk_escape)) {
    options_begin_exit();
}

if (state == "exit" && !exit_notified && anim_progress <= 0) {
    exit_notified = true;

    if (instance_exists(menu_spawner)) {
        with (menu_spawner) {
            menu_return_from_options();
        }
    }

    instance_destroy();
}

/// @description Animate the menu button entrance then handle standard behaviour
if (menu_anim_active) {
    var index_for_delay = (menu_anim_direction >= 0) ? menu_anim_index : max(0, menu_anim_max_index - menu_anim_index);
    var delay_total = menu_anim_delay_frames * index_for_delay;
    if (menu_anim_elapsed < delay_total) {
        menu_anim_elapsed += 1;
        x = (menu_anim_direction >= 0) ? menu_offset_x : menu_target_x;
    } else {
        var delta = menu_anim_speed * (menu_anim_direction >= 0 ? 1 : -1);
        menu_anim_progress = clamp(menu_anim_progress + delta, 0, 1);
        x = lerp(menu_offset_x, menu_target_x, menu_anim_progress);
        var finished = (menu_anim_direction >= 0 && menu_anim_progress >= 1) || (menu_anim_direction < 0 && menu_anim_progress <= 0);
        if (finished) {
            menu_anim_active = false;
            menu_anim_progress = clamp(menu_anim_progress, 0, 1);
            x = (menu_anim_direction >= 0) ? menu_target_x : menu_offset_x;
            if (menu_anim_direction >= 0) {
                btn_enabled = true;
            }
            if (menu_anim_direction < 0 && menu_exit_callback != noone && is_callable(menu_exit_callback)) {
                var cb = menu_exit_callback;
                menu_exit_callback = noone;
                method_call(cb, [id]);
            }
        }
    }
} else {
    x = (menu_anim_direction >= 0) ? menu_target_x : menu_offset_x;
}

event_inherited();

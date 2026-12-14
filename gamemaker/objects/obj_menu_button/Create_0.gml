/// @description Configure menu button animation defaults
event_inherited();

menu_target_x = x;
menu_offset_x = x;
menu_anim_progress = 1;
menu_anim_speed = 0.15;
menu_anim_elapsed = 0;
menu_anim_delay_frames = 6;
menu_anim_index = 0;
menu_anim_active = false;
menu_anim_direction = 1;
menu_anim_max_index = 0;
menu_exit_callback = noone;

menu_reset_animation = function () {
    menu_anim_progress = 0;
    menu_anim_elapsed = 0;
    menu_anim_active = true;
    menu_anim_direction = 1;
    btn_enabled = false;
    x = menu_offset_x;
};

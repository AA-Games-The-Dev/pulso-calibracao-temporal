/// @description Update arrow placement and handle clicks
if (!instance_exists(manager_id)) {
    instance_destroy();
    exit;
}

if (image_xscale < 0) {
    image_xscale = -1;
} else if (image_xscale > 0) {
    image_xscale = 1;
}

var manager = manager_id;
var target_x = manager.options_get_arrow_x(option_index, image_xscale);
var target_y = manager.options_get_row_y(option_index);

x = target_x;
y = target_y;
image_alpha = manager.anim_progress;

var active = visible && manager.options_can_interact_with_row(option_index);
if (!active) {
    image_index = 0;
    exit;
}

var sprite_w = sprite_get_width(sprite_index) * abs(image_xscale);
var sprite_h = sprite_get_height(sprite_index) * abs(image_yscale);
var hovered = point_in_rectangle(mouse_x, mouse_y, x - sprite_w * 0.5, y - sprite_h * 0.5, x + sprite_w * 0.5, y + sprite_h * 0.5);

if (hovered && mouse_check_button_pressed(mb_left)) {
    manager.options_adjust_value(option_index, image_xscale);
}

image_index = (hovered && mouse_check_button(mb_left)) ? 1 : 0;

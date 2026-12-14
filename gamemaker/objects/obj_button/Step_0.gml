/// @description Handles hover state and clicks
var mx = mouse_x;
var my = mouse_y;

if (!visible) {
    btn_hovered = false;
    btn_hover_amount = lerp(btn_hover_amount, 0, btn_hover_speed);
    btn_draw_width = btn_width;
    btn_draw_height = btn_height;
    exit;
}

var base_width = (sprite_index != -1) ? sprite_get_width(sprite_index) * abs(image_xscale) : btn_width;
var base_height = (sprite_index != -1) ? sprite_get_height(sprite_index) * abs(image_yscale) : btn_height;

var prev_half_w = (base_width + (btn_hover_extension * btn_hover_amount)) * 0.5;
var prev_half_h = base_height * 0.5;
var hovered_now = btn_enabled && point_in_rectangle(mx, my, x - prev_half_w, y - prev_half_h, x + prev_half_w, y + prev_half_h);

var target = hovered_now ? 1 : 0;
btn_hover_amount = lerp(btn_hover_amount, target, btn_hover_speed);

btn_draw_width = base_width + (btn_hover_extension * btn_hover_amount);
btn_draw_height = base_height;

if (btn_enabled) {
    var half_w = btn_draw_width * 0.5;
    var half_h = btn_draw_height * 0.5;
    btn_hovered = point_in_rectangle(mx, my, x - half_w, y - half_h, x + half_w, y + half_h);
} else {
    btn_hovered = false;
}

if (btn_hovered && mouse_check_button_pressed(mb_left)) {
    if (is_callable(btn_action)) {
        btn_action();
    }
}

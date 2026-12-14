/// @description Draws the button directly in the room layer
var draw_width = btn_draw_width;
var draw_height = btn_draw_height;
var alpha = btn_enabled ? 1 : 0.4;

if (sprite_index != -1) {
    var base_w = max(1, sprite_get_width(sprite_index));
    var base_h = max(1, sprite_get_height(sprite_index));
    var xscale = draw_width / base_w;
    var yscale = draw_height / base_h;
    draw_sprite_ext(sprite_index, image_index, x, y, xscale, yscale, image_angle, image_blend, alpha);
} else {
    var left = x - draw_width * 0.5;
    var top = y - draw_height * 0.5;
    draw_set_alpha(alpha);
    draw_set_color(c_white);
    draw_roundrect(left, top, left + draw_width, top + draw_height, false);
    draw_set_alpha(1);
}

var prev_font = -1;
var using_custom_font = (btn_font != -1);
if (using_custom_font) {
    prev_font = draw_get_font();
    draw_set_font(btn_font);
}
draw_set_color(btn_text_color);
draw_set_halign(fa_center);
draw_set_valign(fa_middle);
draw_text(x, y, btn_text);

if (using_custom_font) {
    draw_set_font(prev_font);
}

draw_set_halign(fa_left);
draw_set_valign(fa_top);
draw_set_color(c_white);

/// @description Draw the options interface
if (anim_progress <= 0) {
    exit;
}

var alpha = anim_progress;
var center_x = options_get_center_x();
var option_count = array_length(options_list);
var panel_height = (visible_rows * row_spacing) + 120;
var panel_left = center_x - (panel_width * 0.5) - 48;
var panel_right = center_x + (panel_width * 0.5) + 48;
var panel_top = max(8, origin_y - 76);
var panel_bottom = min(room_height - 8, panel_top + panel_height);

var previous_alpha = draw_get_alpha();
var previous_color = draw_get_color();
var previous_font = draw_get_font();
var previous_halign = draw_get_halign();
var previous_valign = draw_get_valign();

draw_set_alpha(alpha * 0.85);
draw_set_color(c_black);
draw_roundrect(panel_left, panel_top, panel_right, panel_bottom, false);

draw_set_alpha(alpha);
draw_set_color(c_white);
draw_set_font(fnt_game_font);
draw_set_halign(fa_center);
draw_set_valign(fa_middle);
draw_text(center_x, panel_top + 36, title_text);

draw_set_halign(fa_left);
var label_x = center_x - (panel_width * 0.45);
var value_x = center_x + (panel_width * 0.45);
var start_index = max(0, floor(scroll_render_offset) - 1);
var end_index = min(option_count, ceil(scroll_render_offset) + visible_rows + 1);
for (var i = start_index; i < end_index; ++i) {
    if (!options_is_row_visible(i)) {
        continue;
    }

    var entry = options_list[i];
    var row_y = options_get_row_y(i);
    draw_text(label_x, row_y, entry.label);
    if (entry.type != "action") {
        draw_set_halign(fa_right);
        draw_text(value_x, row_y, options_get_display_value(i));
        draw_set_halign(fa_left);
    }
}

var total_rows = options_get_total_rows();
if (total_rows > visible_rows) {
    var track_left = panel_right - 24;
    var track_right = panel_right - 12;
    var track_top = origin_y - 24;
    var track_bottom = track_top + (visible_rows * row_spacing);

    draw_set_color(c_dkgray);
    draw_rectangle(track_left, track_top, track_right, track_bottom, false);

    var scroll_range = total_rows - visible_rows;
    var thumb_height = max(24, (visible_rows / total_rows) * (track_bottom - track_top));
    var max_thumb_travel = (track_bottom - track_top) - thumb_height;
    var thumb_offset = 0;
    if (scroll_range > 0) {
        thumb_offset = (scroll_render_offset / scroll_range) * max_thumb_travel;
    }

    var thumb_top = track_top + thumb_offset;
    var thumb_bottom = thumb_top + thumb_height;

    draw_set_color(c_white);
    draw_rectangle(track_left + 2, thumb_top + 2, track_right - 2, thumb_bottom - 2, false);
}

if (options_status_timer > 0 && string_length(options_status_text) > 0) {
    draw_set_color(c_lime);
    draw_set_halign(fa_center);
    draw_text(center_x, options_get_footer_y() - 34, options_status_text);
}

// restore previous draw state
draw_set_alpha(previous_alpha);
draw_set_color(previous_color);
draw_set_font(previous_font);
draw_set_halign(previous_halign);
draw_set_valign(previous_valign);

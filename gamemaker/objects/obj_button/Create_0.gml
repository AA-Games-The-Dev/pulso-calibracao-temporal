/// @description Generic button defaults
btn_text = "Botão";
btn_action = function () { };
manager_id = noone;
option_index = -1;
btn_enabled = true;
btn_font = fnt_game_font;
btn_text_color = c_white;
btn_width = (sprite_index != -1) ? sprite_get_width(sprite_index) : 200;
btn_height = (sprite_index != -1) ? sprite_get_height(sprite_index) : 48;
btn_hover_extension = 32;
btn_hover_speed = 0.25;
btn_hover_amount = 0;
btn_hovered = false;
btn_draw_width = btn_width;
btn_draw_height = btn_height;

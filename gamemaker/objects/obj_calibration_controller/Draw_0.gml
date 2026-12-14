/// @description Desenha o HUD da calibracao manual sem mutar estado.

draw_set_halign(fa_left);
draw_set_valign(fa_top);
draw_set_font(fnt_game_font);
draw_set_colour(c_white);

draw_text(10, 10, "Offset manual: " + string_format(offset_user, 0, 2) + " ms");
draw_text(10, 26, "Offset auto: " + string_format(offset_auto, 0, 2) + " ms");

if (judgement_state.judgement_timer > 0 && string_length(judgement_state.last_judgement) > 0) {
    draw_set_halign(fa_center);
    draw_set_valign(fa_middle);
    draw_set_colour(judgement_state.judgement_color);
    draw_set_alpha(judgement_state.judgement_alpha);
    draw_text(room_width * 0.5, room_height * 0.5, judgement_state.last_judgement);
    draw_set_alpha(1);
    draw_set_halign(fa_left);
    draw_set_valign(fa_top);
    draw_set_colour(c_white);
}

if (manual_state.precision_timer > 0) {
    draw_set_colour(manual_state.score_flash_color);
    draw_text(
        10,
        46,
        "Precisao: " +
        (manual_state.last_precision >= 0 ? "+" : "") +
        string_format(manual_state.last_precision, 0, 0) +
        " ms"
    );
    draw_set_colour(c_white);
}

var info_y = 70;
draw_text(10, info_y, "Calibracao visual - " + string(calibration_bpm) + " BPM"); info_y += 18;
draw_text(10, info_y, "Fase: " + (manual_state.ready ? "pronta" : (song_time < calibration_first_note_time ? "preparacao" : "teste continuo"))); info_y += 18;
draw_text(10, info_y, "Lane alvo: " + string(calibration_target_lane + 1) + " (tecla K)"); info_y += 18;
draw_text(10, info_y, "Amostras validas: " + string(array_length(manual_state.samples)) + " / " + string(manual_state.target_taps)); info_y += 18;
draw_text(10, info_y, "Offset sugerido: " + string_format(manual_state.preview_offset, 0, 2) + " ms"); info_y += 18;

if (manual_state.ready) {
    draw_text(10, info_y, "Enter: aplicar | R: reiniciar | Esc: cancelar");
} else {
    draw_text(10, info_y, "K no ritmo quando as notas chegarem | R: reiniciar | Esc: cancelar");
}

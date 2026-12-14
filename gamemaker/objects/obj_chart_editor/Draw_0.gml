/// @description Desenha a timeline, lista e pre-visualizacao do chart.

draw_set_halign(fa_left);
draw_set_valign(fa_top);
draw_set_font(fnt_game_font);
draw_set_colour(c_white);

draw_editor_button(
    toggle_button_x,
    toggle_button_y,
    toggle_button_w,
    toggle_button_h,
    editor_state.ui_visible ? "Ocultar UI (H)" : "Mostrar UI (H)"
);

if (!editor_state.ui_visible) {
    draw_text(toggle_button_x, toggle_button_y + toggle_button_h + 6, "UI oculta. Use H ou o botao para voltar.");
}

if (editor_state.ui_visible) {
    var info_y = 10;
    draw_text(10, info_y, "Offset manual: " + string_format(offset_user, 0, 2) + " ms"); info_y += 16;
    draw_text(10, info_y, "Offset auto: " + string_format(offset_auto, 0, 2) + " ms"); info_y += 20;
    draw_text(10, info_y, "Tempo: " + string_format(song_time, 0, 0) + " / " + string_format(song_length_ms, 0, 0) + " ms"); info_y += 18;
    draw_text(10, info_y, "Espaco: tocar | P: pausar | R: -2s | Enter: salvar | Esc: cancelar"); info_y += 20;
    draw_text(10, info_y, "Notas gravadas: " + string(array_length(recorded_notes))); info_y += 18;
    draw_text(10, info_y, "Delete/Backspace ou botao direito removem a nota selecionada"); info_y += 18;
    draw_text(10, info_y, "N: resetar chart"); info_y += 20;

    var sorted_notes = chart_sort_notes_copy(recorded_notes);
    var selected_note = (editor_state.selected_note_index >= 0 && editor_state.selected_note_index < array_length(recorded_notes))
        ? recorded_notes[editor_state.selected_note_index]
        : undefined;
    var list_count = min(8, array_length(sorted_notes));

    for (var i = 0; i < list_count; i++) {
        var note_data = sorted_notes[i];
        var is_selected = !is_undefined(selected_note) && selected_note[0] == note_data[0] && selected_note[1] == note_data[1];
        draw_text(10, info_y, (is_selected ? "> " : "- ") + string_format(note_data[0], 0, 0) + " ms | trilha " + string(note_data[1]));
        info_y += 16;
    }

    var buttons = get_button_layout();
    draw_editor_button(buttons.play_x, buttons.button_y, editor_state.button_w, editor_state.button_h, "Tocar");
    draw_editor_button(buttons.pause_x, buttons.button_y, editor_state.button_w, editor_state.button_h, editor_state.is_paused ? "Retomar" : "Pausar");
    draw_editor_button(buttons.rewind_x, buttons.button_y, editor_state.button_w, editor_state.button_h, "Rebobinar");
    draw_editor_button(buttons.reset_x, buttons.button_y, editor_state.button_w, editor_state.button_h, "Resetar");

    var slider_top = timeline_y;
    var slider_bottom = timeline_y + timeline_slider_height;
    var lane_area_top = lane_area_y;
    var lane_area_bottom = lane_area_y + lane_area_height;

    draw_set_colour(c_black);
    draw_rectangle(timeline_x, slider_top, timeline_x + timeline_width, timeline_y + timeline_height, false);

    draw_set_colour(c_silver);
    draw_rectangle(timeline_x, slider_top, timeline_x + timeline_width, slider_bottom, false);
    var handle_x = timeline_x + (song_time / max(1, song_length_ms)) * timeline_width;
    draw_set_colour(c_lime);
    draw_line(handle_x, slider_top, handle_x, slider_bottom);

    draw_set_colour(c_dkgray);
    draw_rectangle(timeline_x, lane_area_top, timeline_x + timeline_width, lane_area_bottom, false);

    for (var lane_index = 0; lane_index < global.lane_count; lane_index++) {
        var lane_top = lane_area_top + (lane_index * lane_height);
        draw_set_colour(merge_colour(c_gray, c_white, 0.2));
        draw_rectangle(timeline_x, lane_top, timeline_x + timeline_width, lane_top + lane_height, false);
        draw_set_colour(c_white);
        draw_text(timeline_x + 4, lane_top + 2, "Trilha " + string(lane_index));
    }

    for (var note_index = 0; note_index < array_length(recorded_notes); note_index++) {
        var note_runtime = recorded_notes[note_index];
        var note_x = timeline_x + (note_runtime[0] / max(1, song_length_ms)) * timeline_width;
        var note_y = lane_area_top + (note_runtime[1] + 0.5) * lane_height;
        var note_size = (note_index == editor_state.selected_note_index) ? 8 : 6;
        draw_set_colour((note_index == editor_state.selected_note_index) ? c_orange : c_aqua);
        draw_circle(note_x, note_y, note_size, false);
    }
}

var preview_range = room_height + 400;
for (var preview_index = 0; preview_index < array_length(recorded_notes); preview_index++) {
    var preview_note = recorded_notes[preview_index];
    var tempo_restante = preview_note[0] - song_time;
    var preview_y = receptor_y - (tempo_restante / 1000) * note_speed;

    if (preview_y > -preview_range && preview_y < preview_range) {
        var lane_x = lane_to_x(preview_note[1]);
        draw_set_colour((preview_index == editor_state.selected_note_index) ? c_orange : c_aqua);
        draw_circle(lane_x, preview_y, 10, false);
    }
}

draw_set_colour(c_white);
draw_line(0, receptor_y, room_width, receptor_y);

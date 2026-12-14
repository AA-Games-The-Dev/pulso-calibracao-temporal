/// @description Atualiza audio, timeline, selecao e persistencia do editor.

if (keyboard_check_pressed(vk_escape)) {
    editor_state.recording_saved = true;
    audio_session_stop(song_state);
    room_goto(rm_comeco);
}

refresh_timeline_layout();

if (editor_state.selected_note_index >= array_length(recorded_notes)) {
    editor_state.selected_note_index = -1;
    editor_state.is_dragging_note = false;
}

var mx = mouse_x;
var my = mouse_y;
var lane_limit = global.lane_count;
var lane_area_bottom = lane_area_y + lane_area_height;
var timeline_right = timeline_x + timeline_width;
var is_in_slider = point_in_rectangle(mx, my, timeline_x, timeline_y, timeline_right, timeline_y + timeline_slider_height);
var is_in_lane_area = point_in_rectangle(mx, my, timeline_x, lane_area_y, timeline_right, lane_area_bottom);
var is_in_toggle = point_in_rectangle(mx, my, toggle_button_x, toggle_button_y, toggle_button_x + toggle_button_w, toggle_button_y + toggle_button_h);

var buttons = get_button_layout();
var in_play_button = point_in_rectangle(mx, my, buttons.play_x, buttons.button_y, buttons.play_x + editor_state.button_w, buttons.button_y + editor_state.button_h);
var in_pause_button = point_in_rectangle(mx, my, buttons.pause_x, buttons.button_y, buttons.pause_x + editor_state.button_w, buttons.button_y + editor_state.button_h);
var in_rewind_button = point_in_rectangle(mx, my, buttons.rewind_x, buttons.button_y, buttons.rewind_x + editor_state.button_w, buttons.button_y + editor_state.button_h);
var in_reset_button = point_in_rectangle(mx, my, buttons.reset_x, buttons.button_y, buttons.reset_x + editor_state.button_w, buttons.button_y + editor_state.button_h);

if (keyboard_check_pressed(ord("H"))) {
    editor_state.ui_visible = !editor_state.ui_visible;
}

if (mouse_check_button_pressed(mb_left) && is_in_toggle) {
    editor_state.ui_visible = !editor_state.ui_visible;
}

if (!editor_state.ui_visible) {
    editor_state.is_scrubbing = false;
    editor_state.is_dragging_note = false;
}

if (song_state.started && !editor_state.is_paused && !editor_state.is_scrubbing) {
    sync_song_time();
}

if (keyboard_check_pressed(vk_space)) {
    if (!song_state.started) {
        start_song_playback();
        show_debug_message("[chart] Musica iniciada para gravacao (BPM " + string(chart_bpm) + ").");
    } else if (editor_state.is_paused) {
        resume_song_playback();
    }
}

if (keyboard_check_pressed(ord("P"))) {
    if (editor_state.is_paused) {
        resume_song_playback();
    } else {
        pause_song_playback();
    }
}

if (keyboard_check_pressed(ord("R"))) {
    ensure_song_started();
    rewind_song_time();
}

if (keyboard_check_pressed(ord("N"))) {
    reset_chart_data();
}

if (mouse_check_button_pressed(mb_left) && editor_state.ui_visible) {
    if (in_play_button) {
        if (!song_state.started) {
            start_song_playback();
        } else {
            resume_song_playback();
        }
    } else if (in_pause_button) {
        if (editor_state.is_paused) {
            resume_song_playback();
        } else {
            pause_song_playback();
        }
    } else if (in_rewind_button) {
        ensure_song_started();
        rewind_song_time();
    } else if (in_reset_button) {
        reset_chart_data();
    }
}

if (editor_state.ui_visible) {
    if (mouse_check_button_pressed(mb_left) && is_in_slider) {
        ensure_song_started();
        editor_state.is_scrubbing = true;
        set_song_time_ms((mx - timeline_x) / max(1, timeline_width) * song_length_ms);
    }

    if (editor_state.is_scrubbing) {
        if (mouse_check_button(mb_left)) {
            set_song_time_ms((mx - timeline_x) / max(1, timeline_width) * song_length_ms);
        } else {
            editor_state.is_scrubbing = false;
        }
    }

    if (mouse_check_button_pressed(mb_left) && is_in_lane_area && !editor_state.is_scrubbing) {
        var found_index = find_note_index_near(mx, my);

        if (found_index >= 0) {
            editor_state.selected_note_index = found_index;
            editor_state.is_dragging_note = true;
        } else {
            var target_lane = floor((my - lane_area_y) / lane_height);
            if (target_lane >= 0 && target_lane < lane_limit) {
                var new_time = clamp((mx - timeline_x) / max(1, timeline_width) * song_length_ms, 0, song_length_ms);
                editor_state.selected_note_index = chart_notes_add(recorded_notes, new_time, target_lane);
                editor_state.is_dragging_note = true;
                ensure_song_started();
                set_song_time_ms(new_time);
            }
        }
    }

    if (editor_state.is_dragging_note) {
        if (mouse_check_button(mb_left)) {
            var drag_time = clamp((mx - timeline_x) / max(1, timeline_width) * song_length_ms, 0, song_length_ms);
            var drag_lane = clamp(floor((my - lane_area_y) / lane_height), 0, lane_limit - 1);
            recorded_notes[editor_state.selected_note_index][0] = drag_time;
            recorded_notes[editor_state.selected_note_index][1] = drag_lane;
        } else {
            editor_state.is_dragging_note = false;
        }
    }

    if (mouse_check_button_pressed(mb_right) && is_in_lane_area) {
        var delete_index = find_note_index_near(mx, my);
        if (delete_index >= 0) {
            recorded_notes = chart_notes_delete_at(recorded_notes, delete_index);
            editor_state.selected_note_index = -1;
            editor_state.is_dragging_note = false;
        }
    }
}

if (song_state.started && !editor_state.is_paused) {
    var record_keys = rhythm_get_lane_keys();
    var lane_cap = min(global.lane_count, array_length(record_keys));

    for (var lane_index = 0; lane_index < lane_cap; lane_index++) {
        if (keyboard_check_pressed(record_keys[lane_index])) {
            options_play_hit_sound(0, false, 2, 0, 2);
            chart_notes_add(recorded_notes, song_time, lane_index);
            show_debug_message("[chart] Nota gravada na trilha " + string(lane_index) + " em " + string_format(song_time, 0, 0) + " ms");
        }
    }
}

if (editor_state.selected_note_index >= 0 && (keyboard_check_pressed(vk_delete) || keyboard_check_pressed(vk_backspace))) {
    recorded_notes = chart_notes_delete_at(recorded_notes, editor_state.selected_note_index);
    editor_state.selected_note_index = -1;
    editor_state.is_dragging_note = false;
}

if (keyboard_check_pressed(vk_enter)) {
    save_recording();
}

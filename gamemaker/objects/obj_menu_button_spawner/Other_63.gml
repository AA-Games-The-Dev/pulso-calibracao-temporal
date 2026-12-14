/// @description Recebe o BPM digitado no dialogo assincrono do menu.

if (chart_bpm_request_id == noone) {
    exit;
}

if (!ds_map_exists(async_load, "id") || async_load[? "id"] != chart_bpm_request_id) {
    exit;
}

var default_bpm = chart_bpm_default;
chart_bpm_request_id = noone;

if (!ds_map_exists(async_load, "status") || async_load[? "status"] != 1) {
    exit;
}

// get_integer_async devolve o valor como string; entrada vazia conserva o BPM anterior.
var raw_bpm = ds_map_exists(async_load, "value") ? async_load[? "value"] : "";
var bpm_input = default_bpm;

if (is_real(raw_bpm)) {
    bpm_input = raw_bpm;
} else if (is_string(raw_bpm) && string_length(raw_bpm) > 0) {
    var bpm_text = raw_bpm;
    var bpm_digits = string_digits(bpm_text);

    if (bpm_text == bpm_digits && string_length(bpm_digits) > 0) {
        bpm_input = real(bpm_digits);
    }
}

if (bpm_input <= 0) {
    bpm_input = default_bpm;
}

menu_start_chart_editor(bpm_input);

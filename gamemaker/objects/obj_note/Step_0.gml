/// @description Atualiza movimento, miss automatico e fadeout da nota.

if (!is_fading) {
    var tempo_restante = hit_time - global.song_time;
    y = receptor_y - (tempo_restante / 1000) * note_speed;

    if (global.song_time - hit_time > miss_timeout_ms && !has_judged) {
        has_judged = true;
        start_fadeout("Miss");

        if (instance_exists(manager_id)) {
            with (manager_id) {
                apply_note_miss(other.id);
            }
        }
    }
} else {
    life_timer += 1;
    image_alpha = max(0, image_alpha - fade_alpha_speed);
    image_yscale = max(0, image_yscale - fade_scale_speed);

    if (image_alpha <= 0) {
        instance_destroy();
    }
}

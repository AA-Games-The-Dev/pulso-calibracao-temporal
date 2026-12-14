/// @description Desenha HUD, painel de calibracao e resultado final.

draw_set_halign(fa_left);
draw_set_valign(fa_top);
draw_set_font(fnt_game_font);

if (runtime_run_blocked) {
    draw_set_alpha(1);
    draw_set_colour(c_black);
    draw_rectangle(0, 0, room_width, room_height, false);
    draw_set_halign(fa_center);
    draw_set_valign(fa_middle);
    draw_set_colour(c_red);
    draw_text(
        room_width * 0.5,
        room_height * 0.42,
        chart_contract_valid
            ? "COLETA BLOQUEADA PELO PREFLIGHT"
            : "CHART BLOQUEADO PELO CONTRATO DE RUNTIME"
    );
    draw_set_colour(c_white);
    draw_text(
        room_width * 0.5,
        room_height * 0.5,
        chart_contract_valid
            ? "Corrija experiment_config.json antes de iniciar o bloco."
            : "Corrija ordem, lanes, tempos e parametros do chart."
    );
    draw_text(room_width * 0.5, room_height * 0.56, "ESC: voltar ao menu");
    draw_set_halign(fa_left);
    draw_set_valign(fa_top);
    exit;
}

if (is_showing_score) {
    var layout = get_score_layout();
    var bg_alpha = score_alpha * 0.6;

    draw_set_alpha(bg_alpha);
    draw_set_colour(c_black);
    draw_rectangle_colour(0, 0, room_width, room_height, c_black, c_black, c_black, c_black, false);

    draw_set_alpha(score_alpha);
    draw_set_colour(make_colour_rgb(20, 20, 20));
    var px1 = layout.panel_x - layout.panel_w * 0.5;
    var py1 = layout.panel_y - layout.panel_h * 0.5;
    var px2 = layout.panel_x + layout.panel_w * 0.5;
    var py2 = layout.panel_y + layout.panel_h * 0.5;
    draw_roundrect(px1, py1, px2, py2, false);

    draw_set_colour(c_white);
    draw_set_halign(fa_center);
    draw_set_valign(fa_middle);
    draw_text(layout.panel_x, py1 + 40, "Rank: " + string(final_rank));
    draw_text(layout.panel_x, py1 + 80, "Accuracy: " + string_format(final_accuracy * 100, 0, 2) + "%");

    draw_set_halign(fa_left);
    var stats_x = layout.panel_x - layout.panel_w * 0.35;
    var stats_y = layout.panel_y - 56;
    draw_text(stats_x, stats_y, "Perfect: " + string(get_judgement_count("Perfect"))); stats_y += 22;
    draw_text(stats_x, stats_y, "Great: " + string(get_judgement_count("Great"))); stats_y += 22;
    draw_text(stats_x, stats_y, "Bad: " + string(get_judgement_count("Bad"))); stats_y += 22;
    draw_text(stats_x, stats_y, "Miss: " + string(get_judgement_count("Miss")));

    draw_set_halign(fa_center);
    draw_text(layout.panel_x, layout.panel_y + 38, "Score: " + string(final_score));

    if (string_length(fix_offset_status_text) > 0) {
        draw_text(layout.panel_x, layout.panel_y + 74, fix_offset_status_text);
    }

    var fix_enabled = fix_offset_result_available && !fix_offset_result_applied;
    var fix_hover = fix_enabled && point_in_rectangle(mouse_x, mouse_y, layout.btn_fix_offset.x1, layout.btn_fix_offset.y1, layout.btn_fix_offset.x2, layout.btn_fix_offset.y2);
    var restart_hover = point_in_rectangle(mouse_x, mouse_y, layout.btn_restart.x1, layout.btn_restart.y1, layout.btn_restart.x2, layout.btn_restart.y2);
    var menu_hover = point_in_rectangle(mouse_x, mouse_y, layout.btn_menu.x1, layout.btn_menu.y1, layout.btn_menu.x2, layout.btn_menu.y2);

    draw_set_colour(fix_enabled ? (fix_hover ? c_yellow : c_white) : make_colour_rgb(90, 90, 90));
    draw_roundrect(layout.btn_fix_offset.x1, layout.btn_fix_offset.y1, layout.btn_fix_offset.x2, layout.btn_fix_offset.y2, false);
    draw_set_colour(restart_hover ? c_aqua : c_white);
    draw_roundrect(layout.btn_restart.x1, layout.btn_restart.y1, layout.btn_restart.x2, layout.btn_restart.y2, false);
    draw_set_colour(menu_hover ? c_lime : c_white);
    draw_roundrect(layout.btn_menu.x1, layout.btn_menu.y1, layout.btn_menu.x2, layout.btn_menu.y2, false);

    draw_set_colour(fix_enabled ? c_black : c_white);
    draw_text((layout.btn_fix_offset.x1 + layout.btn_fix_offset.x2) * 0.5, (layout.btn_fix_offset.y1 + layout.btn_fix_offset.y2) * 0.5, fix_offset_result_applied ? "Aplicado" : "Fix Offset");
    draw_set_colour(c_black);
    draw_text((layout.btn_restart.x1 + layout.btn_restart.x2) * 0.5, (layout.btn_restart.y1 + layout.btn_restart.y2) * 0.5, "Reiniciar");
    draw_text((layout.btn_menu.x1 + layout.btn_menu.x2) * 0.5, (layout.btn_menu.y1 + layout.btn_menu.y2) * 0.5, "Menu");

    draw_set_colour(c_white);
    draw_set_alpha(1);
    draw_set_halign(fa_left);
    draw_set_valign(fa_top);
    exit;
}

if (judgement_state.judgement_timer > 0 && string_length(judgement_state.last_judgement) > 0) {
    draw_set_halign(fa_center);
    draw_set_valign(fa_middle);
    draw_set_colour(judgement_state.judgement_color);
    draw_set_alpha(judgement_state.judgement_alpha);
    draw_text(room_width * 0.5, room_height * 0.5, judgement_state.last_judgement);
    draw_set_alpha(1);
    draw_set_colour(c_white);
    draw_set_halign(fa_left);
    draw_set_valign(fa_top);
}

if (debug_info_enabled) {
    draw_text(10, 10, "Offset manual: " + string_format(offset_user, 0, 2) + " ms");
    draw_text(10, 26, "Offset auto: " + string_format(offset_auto_musica, 0, 2) + " ms");
    draw_text(10, 42, "Offset perfil: " + string_format(offset_perfil, 0, 2) + " ms");
    draw_text(10, 58, "Offset temporario: " + string_format(get_live_session_offset(), 0, 2) + " ms");

    if (judgement_state.precision_timer > 0) {
        draw_set_colour(judgement_state.precision_color);
        draw_text(
            10,
            74,
            "Precisao: " +
            (judgement_state.last_precision >= 0 ? "+" : "") +
            string_format(judgement_state.last_precision, 0, 0) +
            " ms"
        );
        draw_set_colour(c_white);
    }

    var info_y = 98;
    draw_text(10, info_y, "Metodo de calibracao: " + options_get_calibration_method_label()); info_y += 18;
    draw_text(10, info_y, "Calibracao automatica: " + (auto_calibration_enabled ? "Ativada" : "Desativada")); info_y += 18;
    draw_text(10, info_y, "Bot humano: " + (human_bot_enabled ? "Ativado" : "Desativado")); info_y += 18;
    if (human_bot_enabled && is_struct(human_bot_state)) {
        draw_text(10, info_y, human_bot_get_summary(human_bot_state)); info_y += 18;
    }
    if (auto_calibration_enabled) {
        draw_text(10, info_y, "Offset: temporario durante a musica; persistente somente no fim"); info_y += 18;
    }
    draw_text(10, info_y, "Esc: Menu"); info_y += 18;

    if (profile_monitor_enabled && is_struct(profile_monitor_state)) {
        if (profile_monitor_state.has_profile) {
            draw_text(
                10,
                info_y,
                "Monitor de perfil: " +
                calibration_profile_monitor_state_name(profile_monitor_state.state) +
                " | alvo " +
                string_format(profile_monitor_state.target_offset, 0, 2) +
                " ms"
            );
            info_y += 18;

            draw_text(
                10,
                info_y,
                "Perfil observado: " +
                string_format(profile_monitor_state.observed_offset, 0, 2) +
                " ms, jitter " +
                string_format(profile_monitor_state.jitter_ms, 0, 2) +
                " ms"
            );
            info_y += 18;
        } else {
            draw_text(10, info_y, "Monitor de perfil: aguardando perfil confiavel"); info_y += 18;
        }
    }

    if (auto_calibration_enabled && is_struct(calibration_state)) {
        var last_milestone = calibration_state.milestones[array_length(calibration_state.milestones) - 1];
        var collected = array_length(calibration_state.diff_buffer);
        var next_stage = calibration_state.stage;
        var next_target = (next_stage < array_length(calibration_state.milestones)) ? calibration_state.milestones[next_stage] : last_milestone;

        draw_text(10, info_y, "Amostras da etapa: " + string(collected) + " / " + string(next_target)); info_y += 18;

        if (is_struct(calibration_state.density_context) && calibration_state.density_context.enabled) {
            var density_context = calibration_state.density_context;
            draw_text(
                10,
                info_y,
                "Densidade local: " +
                string_format(density_context.last_density, 0, 2) +
                " / " +
                string_format(density_context.active_max_density, 0, 2) +
                " ev/s"
            );
            info_y += 18;

            if (!density_context.has_usable_sections) {
                draw_text(10, info_y, "Chart sem trecho confiavel: calibre no tutorial."); info_y += 18;
            } else if (density_context.using_fallback) {
                draw_text(10, info_y, "Sem trecho ideal: usando apenas os trechos mais leves."); info_y += 18;
            }

            if (density_context.rejected_samples > 0) {
                draw_text(10, info_y, "Amostras ignoradas por densidade: " + string(density_context.rejected_samples)); info_y += 18;
            }
        }

        if (string_length(calibration_state.last_update_text) > 0) {
            draw_text(10, info_y, calibration_state.last_update_text); info_y += 18;
        }

        if (calibration_state.pending_offset_ready && !calibration_state.result_saved) {
            draw_text(10, info_y, "Offset pendente: " + string_format(calibration_state.pending_offset, 0, 2) + " ms"); info_y += 18;
        }

        if (calibration_state.complete) {
            var completion_text = calibration_state.result_saved ? "Calibracao do chart concluida e salva." : "Calibracao do chart concluida; aguardando fim da musica.";
            draw_text(10, info_y, completion_text); info_y += 18;
        }
    }
}

var bar_x = room_width - 40;
var bar_top = 20;
var bar_bottom = room_height - 20;
var bar_width = 24;
var bar_height = bar_bottom - bar_top;
var fill_height = bar_height * judgement_state.life;
var fill_top = bar_bottom - fill_height;

draw_set_colour(make_colour_rgb(40, 40, 40));
draw_rectangle(bar_x - bar_width * 0.5, bar_top, bar_x + bar_width * 0.5, bar_bottom, false);

draw_set_colour(c_aqua);
draw_rectangle(bar_x - (bar_width * 0.5) + 3, fill_top, bar_x + (bar_width * 0.5) - 3, bar_bottom - 3, false);

draw_set_colour(c_white);
draw_rectangle(bar_x - bar_width * 0.5, bar_top, bar_x + bar_width * 0.5, bar_bottom, true);

draw_set_halign(fa_center);
draw_set_valign(fa_middle);
draw_text(bar_x, bar_top - 12, string_format(judgement_state.life * 100, 0, 0) + "%");
draw_set_halign(fa_left);
draw_set_valign(fa_top);

/// @description Inicializa a nota runtime e seus metodos locais.

// Esses valores chegam pelo creation struct de instance_create_layer e ficam declarados nas Variable Definitions.
x = lane_to_x(target_lane);
y = nota_inicio;

sprite_index = spr_bars;
image_index = target_lane;
image_speed = 0;
image_xscale = 1;
image_yscale = 1;
image_alpha = 1;

manager_id = (variable_global_exists("gameplay_manager") && instance_exists(global.gameplay_manager))
    ? global.gameplay_manager
    : noone;

is_fading = false;
life_timer = 0;
fade_alpha_speed = 0.1;
fade_scale_speed = 0.05;
has_judged = false;
// Flag estritamente tecnica: impede que um input sintetico rejeitado seja reenviado.
validation_driver_attempted = false;
fade_judgement = "";
judged_diff_ms = undefined;
// Mantem a nota observavel alem da janela de score para aquisicao ampla inequivoca.
// O manager fornece o mesmo valor usado para validar a fronteira do holdout.
miss_timeout_ms = max(1, miss_timeout_ms);

/// @function start_fadeout
/// @description Inicia a saida visual da nota apos um julgamento.
start_fadeout = function(judgement_result) {
    if (is_fading) {
        return;
    }

    is_fading = true;
    life_timer = 0;
    fade_judgement = judgement_result;
};

/// @function hit_success
/// @description Recebe o julgamento pronto sem recalcular score no objeto.
hit_success = function(judgement_result, diff_ms = undefined) {
    if (has_judged) {
        return false;
    }

    has_judged = true;
    judged_diff_ms = diff_ms;
    start_fadeout(is_string(judgement_result) ? judgement_result : "Perfect");
    return true;
};

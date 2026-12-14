/// @description Helpers gerais de runtime, matematica e utilidades visuais.

#region Caminhos E Teclas
/// @function rhythm_get_default_chart_paths()
/// @description Retorna os caminhos padrao usados pelo projeto para charts.
/// @return {Struct} Struct com default_chart_path e default_custom_path.
function rhythm_get_default_chart_paths() {
    static _paths = {
        default_chart_path: "charts/tutorial_chart.json",
        default_custom_path: "charts/custom_chart.json"
    };

    return _paths;
}

/// @function rhythm_get_lane_keys()
/// @description Retorna o mapeamento padrao de teclas para as lanes.
/// @return {Array<Real>} Array com os keycodes das lanes.
function rhythm_get_lane_keys() {
    static _lane_keys = [ord("D"), ord("F"), ord("J"), ord("K")];
    return _lane_keys;
}
#endregion

#region Layout E Feedback
/// @function lane_to_x(lane)
/// @description Converte o indice da lane para a posicao X usada na sala atual.
/// @param {Real} lane Indice da lane.
/// @return {Real} Coordenada X da lane.
function lane_to_x(lane) {
    static _lane_spacing = 64;

    var lane_count = variable_global_exists("lane_count") ? max(1, global.lane_count) : 4;
    var span = (lane_count - 1) * _lane_spacing;
    var start_x = (room_width * 0.5) - (span * 0.5);
    return start_x + (lane * _lane_spacing);
}

/// @function receptor_pulse_for_lane(lane_index, [target_scale])
/// @description Dispara a animacao visual do receptor correspondente a lane.
/// @param {Real} lane_index Indice da lane.
/// @param {Real} [target_scale] Escala-alvo temporaria para o pulso.
function receptor_pulse_for_lane(lane_index, target_scale = 2) {
    var receptor_count = instance_number(obj_receptor);
    var pulse_scale = target_scale;

    for (var i = 0; i < receptor_count; i++) {
        var receptor_id = instance_find(obj_receptor, i);

        if (receptor_id != noone && receptor_id.lane == lane_index) {
            with (receptor_id) {
                if (is_callable(pulse_receptor)) {
                    pulse_receptor(pulse_scale);
                }
            }

            break;
        }
    }
}
#endregion

#region Matematica
/// @function median(arr)
/// @description Wrapper compativel para calculo de mediana.
/// @param {Array<Real>} arr Array de valores.
/// @return {Real} Mediana calculada.
function median(arr) {
    return median_array(arr);
}

/// @function median_array(src)
/// @description Calcula a mediana de um array numerico sem alterar o array original.
/// @param {Array<Real>} src Array de entrada.
/// @return {Real} Mediana calculada ou 0 quando vazio.
function median_array(src) {
    var count = array_length(src);
    if (count <= 0) {
        return 0;
    }

    var sorted = array_create(count, 0);
    array_copy(sorted, 0, src, 0, count);
    array_sort(sorted, true);

    var half = count div 2;
    if ((count mod 2) != 0) {
        return sorted[half];
    }

    return (sorted[half - 1] + sorted[half]) * 0.5;
}
#endregion

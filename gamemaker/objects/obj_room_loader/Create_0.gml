/// @description Decide qual controlador de sala criar
global.chart_mode = (variable_global_exists("chart_mode") ? global.chart_mode : "play");

var target_object = (global.chart_mode == "record") ? obj_chart_editor : obj_gameplay_manager;
var controller = instance_create_layer(x, y, layer, target_object);

if (controller != noone) {
    controller.chart_mode = global.chart_mode;
}

instance_destroy();

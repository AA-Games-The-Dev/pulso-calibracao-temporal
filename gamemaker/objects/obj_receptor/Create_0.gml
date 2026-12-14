/// @description Inicializa o receptor visual de uma lane.

x = lane_to_x(lane);
y = 500;

sprite_index = spr_receptors;
image_speed = 0;
image_index = lane;
image_xscale = 1;
image_yscale = 1;

rest_scale = 1;
pulse_lerp = 0.1;

/// @function pulse_receptor
/// @description Dispara um pulso visual sem acoplar input ao objeto.
pulse_receptor = function(target_scale = 2) {
    image_xscale = max(image_xscale, target_scale);
    image_yscale = image_xscale;
};

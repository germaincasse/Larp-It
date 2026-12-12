shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Bonhomme baton des avatars, tout entier a la couleur du joueur.

uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform float rim : hint_range(0.0, 1.0) = 0.3;
uniform float rim_tint : hint_range(0.0, 1.0) = 0.4;

// Par instance (un seul materiau partage) : set_instance_shader_parameter().
instance uniform vec4 tint : source_color = vec4(1.0);

// Rien n'est dessine au-dessus de cette hauteur (repere global, metres) : Avatar.cut_above().
instance uniform float cut_above = 1000.0;

varying float v_height;

void vertex() {
	v_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (v_height > cut_above) {
		discard;
	}
	ALBEDO = tint.rgb;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	RIM = rim;
	RIM_TINT = rim_tint;
}

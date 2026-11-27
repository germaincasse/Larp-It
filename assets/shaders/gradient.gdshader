shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Degrade vertical en espace OBJET : chaque piece garde son degrade quel que soit
// l'endroit ou elle est posee dans la scene (direction artistique "Gamble With Your Friends").
uniform vec4 color_bottom : source_color = vec4(1.0);
uniform vec4 color_top : source_color = vec4(1.0);
uniform float gradient_min_y = -0.5;
uniform float gradient_max_y = 0.5;
uniform float gradient_power : hint_range(0.2, 4.0) = 1.0;

// Les modeles .glb portent deja leur degrade dans la couleur de sommet (faite dans
// Blender) : on la multiplie pour que le rendu reste identique a Blender.
uniform bool use_vertex_color = false;

uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular : hint_range(0.0, 1.0) = 0.4;

// Lisere leger optionnel : detache les silhouettes dans les salles sombres.
uniform float rim : hint_range(0.0, 1.0) = 0.0;
uniform float rim_tint : hint_range(0.0, 1.0) = 0.5;

uniform float emission_strength : hint_range(0.0, 8.0) = 0.0;

// Teinte par instance (couleur du joueur) : un seul materiau partage par tous les
// avatars, la couleur se regle par MeshInstance avec set_instance_shader_parameter().
instance uniform vec4 tint : source_color = vec4(1.0);

varying float v_local_y;

void vertex() {
	v_local_y = VERTEX.y;
}

void fragment() {
	float span = max(gradient_max_y - gradient_min_y, 0.0001);
	float t = pow(clamp((v_local_y - gradient_min_y) / span, 0.0, 1.0), gradient_power);
	vec3 col = mix(color_bottom.rgb, color_top.rgb, t) * tint.rgb;
	if (use_vertex_color) {
		col *= COLOR.rgb;
	}
	ALBEDO = col;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = specular;
	RIM = rim;
	RIM_TINT = rim_tint;
	EMISSION = col * emission_strength;
}

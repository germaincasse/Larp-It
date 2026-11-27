shader_type canvas_item;
// Cadre en plastique d'un moniteur cathodique. Dessine tout ce qui entoure l'ecran :
// la coque beige, le rebord sombre autour de la dalle, et une ombre portee sur le verre.
// La zone de l'ecran (rectangle aux coins arrondis) reste transparente.
// Les marges et la taille sont fournies par le script crt_bezel.gd.

uniform vec2 rect_size = vec2(1920.0, 1080.0);
// Epaisseur du cadre en pixels : gauche, haut, droite, bas.
uniform vec4 margins = vec4(70.0, 60.0, 70.0, 104.0);
uniform float corner_radius = 36.0;
uniform float rim_width = 16.0;
uniform vec3 plastic_top : source_color = vec3(0.93, 0.91, 0.84);
uniform vec3 plastic_bottom : source_color = vec3(0.78, 0.75, 0.66);
uniform vec3 rim_color : source_color = vec3(0.09, 0.09, 0.10);
// Assombrissement du verre le long du rebord (0 = aucun).
uniform float glass_shadow : hint_range(0.0, 1.0) = 0.45;
uniform float glass_shadow_width = 34.0;

float rounded_box(vec2 point, vec2 half_size, float radius) {
	vec2 q = abs(point) - half_size + vec2(radius);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

void fragment() {
	vec2 pixel = UV * rect_size;
	vec2 screen_min = margins.xy;
	vec2 screen_max = rect_size - margins.zw;
	vec2 center = (screen_min + screen_max) * 0.5;
	vec2 half_size = (screen_max - screen_min) * 0.5;
	// Distance au bord de l'ecran : negative dedans, positive dans le cadre.
	float dist = rounded_box(pixel - center, half_size, corner_radius);

	// Coque : degrade vertical, avec un leger arrondi vers les bords de la fenetre.
	vec3 plastic = mix(plastic_top, plastic_bottom, UV.y);
	vec2 edge = min(pixel, rect_size - pixel);
	float outer_shade = smoothstep(0.0, 26.0, min(edge.x, edge.y));
	plastic *= mix(0.78, 1.0, outer_shade);
	// Reflet clair en haut du cadre, ombre en bas : le plastique est bombe.
	plastic += 0.05 * smoothstep(margins.y, 0.0, pixel.y);

	// Rebord sombre qui plonge vers la dalle.
	float rim_mix = 1.0 - smoothstep(rim_width - 1.5, rim_width + 1.5, dist);
	float rim_depth = clamp(dist / rim_width, 0.0, 1.0);
	vec3 rim = mix(rim_color, plastic * 0.55, rim_depth * rim_depth);
	vec3 frame = mix(plastic, rim, rim_mix);

	float outside = smoothstep(-1.0, 1.0, dist);
	float shadow = glass_shadow * smoothstep(-glass_shadow_width, 0.0, dist) * (1.0 - outside);
	COLOR = vec4(mix(vec3(0.0), frame, outside), max(outside, shadow));
}

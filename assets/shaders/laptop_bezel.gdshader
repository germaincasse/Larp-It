shader_type canvas_item;
// Cadre d'un laptop moderne autour du bureau : bord noir fin autour de la dalle,
// puis, sous l'ecran, la charniere et le haut du chassis en aluminium.
// La zone de l'ecran (rectangle aux coins arrondis) reste transparente.
// Les marges et la taille sont fournies par le script screen_bezel.gd.

uniform vec2 rect_size = vec2(1920.0, 1080.0);
// Epaisseur du cadre en pixels : gauche, haut, droite, bas. Le bas comprend le chassis.
uniform vec4 margins = vec4(26.0, 34.0, 26.0, 96.0);
// Rayon des coins de la dalle.
uniform float corner_radius = 12.0;
// Rayon des coins exterieurs du capot (en haut).
uniform float lid_radius = 30.0;
// Hauteur de la bande de chassis visible en bas de l'image.
uniform float base_height = 66.0;
uniform vec3 bezel_color : source_color = vec3(0.035, 0.035, 0.045);
uniform vec3 metal_light : source_color = vec3(0.86, 0.87, 0.90);
uniform vec3 metal_dark : source_color = vec3(0.60, 0.62, 0.67);
// Couleur de ce qu'on voit derriere le capot, dans les coins.
uniform vec3 backdrop : source_color = vec3(0.10, 0.10, 0.14);
// Largeur de l'encoche d'ouverture au milieu du chassis.
uniform float notch_width = 230.0;
// Assombrissement du verre le long du bord (0 = aucun).
uniform float glass_shadow : hint_range(0.0, 1.0) = 0.25;
uniform float glass_shadow_width = 10.0;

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
	// Distance au bord de la dalle : negative dedans, positive dans le cadre.
	float dist = rounded_box(pixel - center, half_size, corner_radius);

	// Capot : un grand rectangle dont on ne voit que les coins du haut arrondis.
	float lid_bottom = rect_size.y - base_height;
	vec2 lid_center = vec2(rect_size.x * 0.5, lid_bottom * 0.5 + lid_radius);
	vec2 lid_half = vec2(rect_size.x * 0.5, lid_bottom * 0.5 + lid_radius);
	float lid = rounded_box(pixel - lid_center, lid_half, lid_radius);
	vec3 frame = mix(bezel_color, backdrop, smoothstep(-1.0, 1.0, lid));
	// Reflet tres leger sur le bord superieur du capot.
	frame += 0.05 * smoothstep(3.0, 0.0, abs(lid + 2.0)) * step(lid, 0.0);

	// Chassis en aluminium sous l'ecran.
	float in_base = smoothstep(lid_bottom - 0.5, lid_bottom + 0.5, pixel.y);
	float base_v = clamp((pixel.y - lid_bottom) / base_height, 0.0, 1.0);
	vec3 metal = mix(metal_light, metal_dark, base_v);
	// Ombre de la charniere, puis arete eclairee.
	metal *= mix(0.55, 1.0, smoothstep(0.0, 9.0, pixel.y - lid_bottom));
	metal += 0.10 * smoothstep(3.0, 0.0, abs(pixel.y - lid_bottom - 11.0));
	// Encoche pour ouvrir le capot.
	float notch = rounded_box(pixel - vec2(rect_size.x * 0.5, lid_bottom + 2.0), vec2(notch_width * 0.5, 14.0), 12.0);
	metal = mix(metal * 0.72, metal, smoothstep(-1.0, 1.0, notch));
	frame = mix(frame, metal, in_base);

	float outside = smoothstep(-1.0, 1.0, dist);
	float shadow = glass_shadow * smoothstep(-glass_shadow_width, 0.0, dist) * (1.0 - outside);
	COLOR = vec4(mix(vec3(0.0), frame, outside), max(outside, shadow));
}

// Volumes de la ville vue des baies (res://scenes/world/city_view.gd) : MultiMesh de cubes
// (ou de spheres pour les arbres) mis a l'echelle. Les fenetres sont dessinees ici, en
// metres, d'apres la taille de chaque instance.
// INSTANCE_CUSTOM : r = style (< 0 : uni ; < 0.35 : mur-rideau de verre ; sinon fenetres
// percees), g = graine, b = hauteur du bas du volume au-dessus de la rue.
// COLOR : teinte du volume (pour un mur-rideau, celle du verre).
shader_type spatial;

uniform float floor_height = 3.4;
uniform vec4 window_color : source_color = vec4(0.14, 0.19, 0.26, 1.0);

varying vec3 p;
varying vec3 size;
varying vec3 n;
varying vec4 custom;

float hash(vec2 v) {
	return fract(sin(dot(v, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	p = (VERTEX + 0.5) * size;
	n = NORMAL;
	custom = INSTANCE_CUSTOM;
}

void fragment() {
	float style = custom.r;
	float seed = custom.g;
	bool curtain = style < 0.35;
	float side = abs(n.x) > 0.5 ? 1.0 : 0.0;
	float u = mix(p.x, p.z, side);
	float width = mix(size.x, size.z, side);
	float col_w = curtain ? mix(1.5, 2.2, fract(seed * 7.13)) : mix(2.6, 4.2, fract(seed * 7.13));
	float cols = max(1.0, floor(width / col_w));
	float y = p.y + custom.b;
	vec2 cell = vec2(u / width * cols, (y - 4.5) / floor_height);
	vec2 f = fract(cell);
	vec2 margin = curtain ? vec2(0.03, 0.05) : vec2(mix(0.14, 0.3, fract(seed * 3.71)), 0.28);
	float win = step(margin.x, f.x) * step(f.x, 1.0 - margin.x) * step(margin.y, f.y) * step(f.y, 0.9);
	float cover = (1.0 - 2.0 * margin.x) * (0.9 - margin.y);
	// Rez-de-chaussee : vitrines continues
	float shop = step(y, 4.5);
	win = mix(win, step(0.6, y) * step(y, 3.8) * step(0.06, f.x) * step(f.x, 0.94), shop);
	cover = mix(cover, 0.55, shop);
	// Fenetres plus petites qu'un pixel : couverture moyenne, sinon la facade fourmille
	vec2 fw = fwidth(cell);
	float blur = clamp(max(fw.x, fw.y) * 2.5 - 0.5, 0.0, 1.0);
	win = mix(win, cover, blur);
	// Pas de fenetre sur l'acrotere, les toits ni les volumes unis
	win *= step(p.y, size.y - 1.2) * step(0.0, style) * step(abs(n.y), 0.5);
	float shade = mix(mix(0.55, 1.35, hash(floor(cell) + seed * 17.0)), 1.0, blur);
	vec3 base = COLOR.rgb;
	vec3 wall = curtain ? base * 0.45 + 0.12 : base;
	vec3 glass = (curtain ? base * 0.5 : window_color.rgb) * shade;
	float roof = step(0.5, n.y) * step(0.0, style);
	// Toit : membrane en les un peu inegaux, couvertine claire de l'acrotere sur le pourtour
	float edge = min(min(p.x, size.x - p.x), min(p.z, size.z - p.z));
	vec3 roof_color = base * mix(0.5 + 0.1 * hash(floor(p.xz / vec2(3.0, 9.0)) + seed), 0.85, step(edge, 0.5));
	ALBEDO = mix(mix(wall, roof_color, roof), glass, win);
	ROUGHNESS = mix(0.85, 0.06, win);
	METALLIC = mix(0.0, 0.75, win);
}

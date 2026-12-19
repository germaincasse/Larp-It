shader_type canvas_item;
// Image qui se dechire un instant (MenuGlitches) : bandes horizontales decalees, couleurs
// separees et lignes de balayage, lues dans ce qui est deja dessine dessous.

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
// 0 = image intacte, 1 = dechirure franche.
uniform float strength : hint_range(0.0, 1.0) = 0.8;
// Change a chaque sursaut : d'autres bandes glissent.
uniform float seed = 0.0;
// Nombre de bandes sur la hauteur de l'ecran.
uniform float bands = 22.0;

float hash(float n) {
	return fract(sin(n * 12.9898 + seed * 78.233) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float band = floor(uv.y * bands);
	// Environ une bande sur trois glisse a l'horizontale.
	float shift = step(0.66, hash(band)) * (hash(band + 7.0) - 0.5) * 0.14 * strength;
	uv.x = fract(uv.x + shift);
	float split = 0.007 * strength;
	vec3 color = vec3(
		texture(screen_texture, uv + vec2(split, 0.0)).r,
		texture(screen_texture, uv).g,
		texture(screen_texture, uv - vec2(split, 0.0)).b);
	color *= 1.0 - 0.14 * strength * step(0.5, fract(FRAGCOORD.y * 0.5));
	COLOR = vec4(color, 1.0);
}

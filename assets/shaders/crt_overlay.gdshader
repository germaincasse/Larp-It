shader_type canvas_item;
// Voile "vieux moniteur" pose par-dessus le faux bureau : lignes de balayage,
// vignettage, et un leger scintillement. Ne lit pas l'ecran, il ne fait qu'assombrir.

uniform float scanline_strength : hint_range(0.0, 0.5) = 0.08;
uniform float scanline_count : hint_range(100.0, 1000.0) = 360.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.35;
uniform float flicker_strength : hint_range(0.0, 0.1) = 0.012;

void fragment() {
	float line = 0.5 + 0.5 * sin(UV.y * scanline_count * 6.2831853);
	float dark = scanline_strength * line;

	vec2 centered = UV * 2.0 - 1.0;
	float vignette = dot(centered * vec2(0.85, 0.95), centered * vec2(0.85, 0.95));
	dark += vignette_strength * smoothstep(0.6, 1.9, vignette);

	dark += flicker_strength * (0.5 + 0.5 * sin(TIME * 55.0));
	COLOR = vec4(0.0, 0.0, 0.0, clamp(dark, 0.0, 1.0));
}

shader_type canvas_item;
// Fond d'ecran du laptop : grandes vagues de couleur superposees, facon fond d'ecran
// de systeme moderne. Chaque vague est une zone pleine sous une courbe, plus sombre
// en profondeur, avec un lisere clair sur la crete.

uniform vec3 sky_top : source_color = vec3(0.30, 0.20, 0.72);
uniform vec3 sky_bottom : source_color = vec3(0.10, 0.07, 0.30);
uniform vec3 glow_color : source_color = vec3(1.0, 0.55, 0.32);
uniform vec3 wave_back : source_color = vec3(0.47, 0.27, 0.93);
uniform vec3 wave_mid : source_color = vec3(0.86, 0.26, 0.66);
uniform vec3 wave_front : source_color = vec3(1.0, 0.52, 0.36);
uniform vec3 wave_near : source_color = vec3(0.16, 0.10, 0.42);
// Vitesse du mouvement des vagues (0 = image fixe).
uniform float speed : hint_range(0.0, 0.5) = 0.05;
// Largeur / hauteur de la zone dessinee, pour garder un halo rond.
uniform float aspect = 1.95;

float crest(vec2 uv, float base, float amplitude, float frequency, float phase) {
	return base + amplitude * sin(uv.x * frequency + phase)
		+ amplitude * 0.45 * sin(uv.x * frequency * 2.3 + phase * 1.7 + 1.1);
}

vec3 layer(vec3 under, vec2 uv, float line, vec3 tint, float depth) {
	float fill = smoothstep(line - 0.0015, line + 0.0015, uv.y);
	float shade = clamp((uv.y - line) * depth, 0.0, 1.0);
	vec3 body = mix(tint, tint * 0.42, shade);
	// Lisere clair juste sous la crete.
	body += 0.16 * smoothstep(0.02, 0.0, uv.y - line);
	return mix(under, body, fill);
}

void fragment() {
	vec2 uv = UV;
	float t = TIME * speed;
	vec3 color = mix(sky_top, sky_bottom, smoothstep(0.0, 0.8, uv.y));
	float halo = distance(vec2(uv.x * aspect, uv.y), vec2(0.74 * aspect, 0.2));
	color += glow_color * 0.5 * smoothstep(0.75, 0.0, halo);
	color += glow_color * 0.35 * smoothstep(0.16, 0.0, halo);

	color = layer(color, uv, crest(uv, 0.50, 0.075, 3.1, t + 0.4), wave_back, 2.2);
	color = layer(color, uv, crest(uv, 0.63, 0.085, 2.4, -t * 1.3 + 2.0), wave_mid, 2.6);
	color = layer(color, uv, crest(uv, 0.77, 0.065, 3.6, t * 0.8 + 4.2), wave_front, 3.2);
	color = layer(color, uv, crest(uv, 0.90, 0.045, 2.8, -t * 0.6 + 1.0), wave_near, 5.0);
	COLOR = vec4(color, 1.0);
}

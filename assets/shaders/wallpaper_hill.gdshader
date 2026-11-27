shader_type canvas_item;
// Fond d'ecran du faux Windows : une colline verte sous un ciel bleu, facon dessin.

uniform vec3 sky_top : source_color = vec3(0.16, 0.45, 0.93);
uniform vec3 sky_bottom : source_color = vec3(0.62, 0.84, 1.0);
uniform vec3 grass_light : source_color = vec3(0.5, 0.82, 0.22);
uniform vec3 grass_dark : source_color = vec3(0.16, 0.52, 0.12);
uniform float hill_height : hint_range(0.2, 0.8) = 0.42;
uniform float cloud_speed : hint_range(0.0, 0.1) = 0.008;

float blob(vec2 uv, vec2 center, vec2 radius) {
	vec2 d = (uv - center) / radius;
	return smoothstep(1.0, 0.75, dot(d, d));
}

float cloud(vec2 uv, vec2 center, float scale) {
	float c = blob(uv, center, vec2(0.09, 0.035) * scale);
	c = max(c, blob(uv, center + vec2(-0.05, 0.012) * scale, vec2(0.05, 0.028) * scale));
	c = max(c, blob(uv, center + vec2(0.055, 0.01) * scale, vec2(0.06, 0.03) * scale));
	c = max(c, blob(uv, center + vec2(0.01, -0.022) * scale, vec2(0.05, 0.03) * scale));
	return c;
}

void fragment() {
	vec2 uv = UV;
	vec3 color = mix(sky_top, sky_bottom, smoothstep(0.0, 0.75, uv.y));

	float drift = TIME * cloud_speed;
	float clouds = cloud(vec2(fract(uv.x + drift), uv.y), vec2(0.22, 0.18), 1.3);
	clouds = max(clouds, cloud(vec2(fract(uv.x + drift * 0.6 + 0.3), uv.y), vec2(0.6, 0.11), 0.9));
	clouds = max(clouds, cloud(vec2(fract(uv.x + drift * 1.4 + 0.1), uv.y), vec2(0.85, 0.27), 1.1));
	color = mix(color, vec3(1.0), clouds * 0.92);

	// Deux collines qui se chevauchent.
	float back_line = 1.0 - hill_height - 0.10 * sin(uv.x * 2.6 + 2.2) - 0.03 * sin(uv.x * 6.0);
	float back = smoothstep(back_line - 0.004, back_line + 0.004, uv.y);
	color = mix(color, mix(grass_light, grass_dark, 0.45), back);

	float front_line = 1.0 - hill_height + 0.12 - 0.13 * sin(uv.x * 2.1 + 0.4) + 0.02 * sin(uv.x * 9.0);
	float front = smoothstep(front_line - 0.004, front_line + 0.004, uv.y);
	vec3 grass = mix(grass_light, grass_dark, clamp((uv.y - front_line) * 2.2, 0.0, 1.0));
	color = mix(color, grass, front);

	COLOR = vec4(color, 1.0);
}

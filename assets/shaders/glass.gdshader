// Verre liquide (facon Apple) pour les panneaux de l'interface, pose par l'autoload Glass.
// Remplace le dessin du StyleBox : arriere-plan flou et un peu sature, teinte, coins arrondis,
// fond legerement devie pres des bords (comme une lentille), liseret et reflet plus vifs en
// haut (la lumiere vient d'en haut). L'ombre du StyleBox, s'il en a une, devient une ombre douce.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 rect_size = vec2(100.0, 40.0);
// Rayon des coins en pixels (au plus la moitie du petit cote : une pilule).
uniform float radius = 20.0;
// Flou de l'arriere-plan (niveau de mipmap).
uniform float blur = 3.5;
uniform vec4 tint : source_color = vec4(0.05, 0.05, 0.09, 0.42);
uniform float saturation = 1.4;
// Deviation du fond au bord, en pixels.
uniform float refraction = 10.0;
// Force du reflet et du liseret.
uniform float rim = 0.5;
// Lueur claire le long du bord (0 : verre plat facon Office, juste le liseret).
uniform float glow = 0.35;
// Couleur du liseret (gris sur le verre clair, sinon il disparait).
uniform vec3 rim_color : source_color = vec3(1.0);
uniform float shadow_size = 18.0;
// Ombre seulement pour les styles qui en ont une (Glass : shadow_size) ; sinon les coins
// de la boite autour d'une forme arrondie feraient un halo.
uniform float shadow_alpha = 0.0;

varying vec2 local;

void vertex() {
	local = VERTEX;
}

float rounded_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 half_size = rect_size * 0.5;
	vec2 p = local - half_size;
	float r = min(radius, min(half_size.x, half_size.y));
	float d = rounded_box(p, half_size, r);
	float inside = clamp(0.5 - d, 0.0, 1.0);
	if (inside <= 0.0) {
		COLOR = vec4(0.0, 0.0, 0.0, shadow_alpha * (1.0 - smoothstep(0.0, shadow_size, d)));
	} else {
		float edge = 1.0 - smoothstep(0.0, 14.0, -d);
		vec2 dir = length(p) > 0.0 ? normalize(p) : vec2(0.0);
		vec2 uv = SCREEN_UV - dir * edge * edge * refraction * SCREEN_PIXEL_SIZE;
		vec3 bg = textureLod(screen_tex, uv, blur).rgb;
		float luma = dot(bg, vec3(0.2126, 0.7152, 0.0722));
		bg = mix(vec3(luma), bg, saturation);
		vec3 col = mix(bg, tint.rgb, tint.a);
		float top = clamp(1.0 - local.y / max(rect_size.y, 1.0), 0.0, 1.0);
		col += vec3(edge * edge * rim * (0.25 + 0.75 * top) * glow);
		float hairline = 1.0 - smoothstep(0.0, 1.5, abs(d + 0.75));
		col = mix(col, rim_color, hairline * rim * (0.35 + 0.45 * top));
		COLOR = vec4(col, inside);
	}
}

shader_type canvas_item;

// Visage d'un joueur dans l'interface, tel que sur la tete de son avatar : une boule a sa
// couleur (self_modulate du TextureRect) avec les traits du visage (assets/emojis/faces, la
// texture du TextureRect) enroules comme dans emoji_head.gdshader, vue de face.
//
// Meme projection azimutale que la tete 3D : un point du disque a la distance r du centre
// (rayon 1 au bord) est a l'angle asin(r) de l'avant de la boule.

// Memes reglages que emoji_head.gdshader : le visage de l'icone ressemble a celui de la tete.
uniform float face_angle : hint_range(30.0, 70.0) = 48.0;
uniform float face_radius = 0.335;
// Assombrissement vers le bord, pour lire une boule plutot qu'un rond plat.
uniform float rim_shade : hint_range(0.0, 0.5) = 0.14;

varying vec4 v_tint;

void vertex() {
	v_tint = COLOR;  // couleur du joueur (self_modulate), modulate compris
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float edge = fwidth(r);
	float disc = 1.0 - smoothstep(1.0 - edge, 1.0, r);
	float theta = asin(min(r, 1.0));
	float stretch = r > 0.0001 ? theta / r : 1.0;
	vec2 uv = vec2(0.5) + p * stretch * face_radius / radians(face_angle);
	vec4 face = texture(TEXTURE, uv);
	vec3 ball = v_tint.rgb * (1.0 - rim_shade * r * r);
	COLOR = vec4(mix(ball, face.rgb, face.a), disc * v_tint.a);
}

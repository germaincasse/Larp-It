shader_type canvas_item;
// Hack "Modem 56K" : une image qui arrive par un modem se dessine de haut en bas. Ce qui
// n'est pas encore recu reste transparent, la place de l'image est deja reservee.

// Part de l'image deja recue, du haut vers le bas (0 : rien, 1 : toute l'image).
uniform float reveal : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	if (UV.y > reveal) {
		discard;
	}
}

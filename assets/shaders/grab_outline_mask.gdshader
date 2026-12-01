shader_type spatial;
// Premiere passe du contour de l'objet vise (GrabOutline.set_aimed) : invisible, elle marque
// dans le stencil les pixels ou l'on VOIT l'objet (test de profondeur actif). Les passes
// suivantes (grab_outline.gdshader) dessinent le contour partout autour, jamais dessus.
// Les deux faces : un objet plat ou ouvert (feuille, ecran) montre aussi son dos.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode write, compare_always, 64;

// Rapproche un peu la passe de la camera (metres) : le maillage est le meme que celui de
// l'objet, mais un autre shader peut arrondir sa profondeur autrement, et un pixel de l'objet
// rate par le masque se remplirait de jaune.
uniform float depth_pull = 0.01;

void vertex() {
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float dist = length(view.xyz);
	view.xyz -= view.xyz / max(dist, 0.0001) * min(depth_pull, dist * 0.5);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}

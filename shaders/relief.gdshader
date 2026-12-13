// Relevo real (canal R de terrain.png, 0.5 = plano) sobre as cores politicas, so em terra (canal B).
shader_type canvas_item;

uniform float strength = 1.0;
uniform float zoom_fade = 1.0; // de muito perto o relevo suaviza

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float s = t.r - 0.502;
	if (s < 0.0) {
		COLOR = vec4(0.07, 0.06, 0.10, min(-s * 2.2 * strength * zoom_fade, 0.62) * t.b);
	} else {
		COLOR = vec4(1.0, 0.96, 0.84, min(s * 2.0 * strength * zoom_fade, 0.42) * t.b);
	}
}

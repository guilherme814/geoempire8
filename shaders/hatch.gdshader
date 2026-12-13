// Hachura de ocupação: listras na cor do ocupante sobre a cor do dono legal.
shader_type canvas_item;

uniform float spacing = 14.0;   // em unidades do mundo (ajustado ao zoom)

varying vec2 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	float d = (world.x + world.y) / spacing;
	float w = fwidth(d);
	float f = abs(fract(d) - 0.5);
	float stripe = 1.0 - smoothstep(0.22 - w, 0.22 + w, f);
	COLOR = vec4(COLOR.rgb, COLOR.a * stripe);
}

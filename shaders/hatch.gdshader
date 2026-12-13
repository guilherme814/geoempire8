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
	float stripe = 1.0 - smoothstep(0.23 - w, 0.23 + w, f);
	float edge = (1.0 - smoothstep(0.33 - w, 0.33 + w, f)) - stripe;   // filete escuro: contraste em qualquer cor
	COLOR = vec4(mix(vec3(0.04, 0.03, 0.05), COLOR.rgb, stripe), COLOR.a * clamp(stripe + edge * 0.7, 0.0, 1.0));
}

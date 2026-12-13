// Linha de frente pulsante: UV.x = distancia ao longo da fronteira (unidades do mapa), UV.y = largura.
shader_type canvas_item;

uniform float dash = 14.0;
uniform float speed = 1.0;

void fragment() {
	float edge = 1.0 - abs(UV.y * 2.0 - 1.0);
	float march = smoothstep(0.35, 0.65, fract(UV.x / dash - TIME * speed));
	float pulse = 0.75 + 0.25 * sin(TIME * 4.0);
	vec3 col = mix(vec3(0.85, 0.10, 0.06), vec3(1.0, 0.78, 0.25), march);
	COLOR = vec4(col, smoothstep(0.0, 0.45, edge) * pulse);
}

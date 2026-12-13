// Oceano vivo: profundidade pela distancia ate a costa (canal G de terrain.png), marulho,
// reflexos e ondas quebrando no litoral. Tudo na GPU; anim = 0 congela (qualidade baixa).
shader_type canvas_item;

uniform vec2 map_px = vec2(3072.0, 1394.0);
uniform float anim = 1.0;
uniform float detail = 1.0;

const vec3 DEEP = vec3(0.160, 0.290, 0.400);
const vec3 MID = vec3(0.275, 0.440, 0.545);
const vec3 SHALLOW = vec3(0.420, 0.650, 0.690);
const vec3 FOAM = vec3(0.780, 0.900, 0.910);

float hash(vec2 p) {
	p = fract(p * vec2(0.3183099, 0.3678794)) * 17.0;
	return fract(p.x * p.y * (p.x + p.y));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float d = texture(TEXTURE, UV).g;
	vec2 p = UV * map_px;
	float t = TIME * anim;

	vec3 col = mix(SHALLOW, MID, smoothstep(0.0, 0.26, d));
	col = mix(col, DEEP, smoothstep(0.35, 1.0, d));

	// massas de agua se movendo devagar
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	float n = noise(rot * p * 0.019 + vec2(t * 0.10, t * 0.04)) + noise(rot * rot * p * 0.047 - vec2(t * 0.08, t * 0.12));
	col += (n - 1.0) * 0.034;
	// de longe os detalhes finos somem, para nao virar chuvisco
	float fine = 1.0 - smoothstep(0.6, 1.5, fwidth(p.x));

	if (detail > 0.5) {
		// reflexos curtos na superficie
		float g = noise(p * vec2(0.14, 0.34) + vec2(t * 0.45, 0.0)) + noise(p * vec2(0.17, 0.29) - vec2(0.0, t * 0.38));
		col += smoothstep(1.48, 1.85, g) * 0.085 * fine;
		// ondas chegando na costa
		float band = 1.0 - smoothstep(0.02, 0.24, d);
		float w = sin(d * 95.0 + t * 1.7 + noise(p * 0.09) * 5.0);
		col += smoothstep(0.78, 1.0, w) * band * 0.15 * (0.35 + 0.65 * fine);
	}
	col = mix(col, FOAM, (1.0 - smoothstep(0.0, 0.05, d)) * 0.34);

	// borda do mapa escurecida
	vec2 e = min(UV, 1.0 - UV) * map_px;
	col *= mix(0.72, 1.0, smoothstep(0.0, 90.0, min(e.x, e.y)));
	COLOR = vec4(col, 1.0);
}

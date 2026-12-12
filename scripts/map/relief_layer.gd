class_name ReliefLayer
extends Sprite2D
## Relevo sombreado de atlas: um mapa de normais procedural (ruído fractal) iluminado por um shader
## de multiplicação, sobre as cores políticas. Só desenho: não toca no estado do jogo, é gerado
## uma vez e custa um quadrilátero por quadro.

const SHADER_CODE := """
shader_type canvas_item;
render_mode blend_mul;
uniform sampler2D relief : filter_linear, repeat_disable;
uniform float strength = 0.30;
void fragment() {
	vec3 n = normalize(texture(relief, UV).rgb * 2.0 - 1.0);
	vec3 l = normalize(vec3(-0.55, -0.65, 0.62));
	float d = dot(n, l) - l.z;
	COLOR = vec4(vec3(1.0 + d * strength), 1.0);
}
"""

var _noise_tex: NoiseTexture2D


func setup(map_size: Vector2) -> void:
	centered = false
	show_behind_parent = true
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	noise.frequency = 0.010
	noise.seed = 1836
	_noise_tex = NoiseTexture2D.new()
	_noise_tex.noise = noise
	_noise_tex.width = 1024
	_noise_tex.height = maxi(256, int(1024.0 * map_size.y / maxf(map_size.x, 1.0)))
	_noise_tex.as_normal_map = true
	_noise_tex.bump_strength = 7.0
	_noise_tex.seamless = false
	var sh := Shader.new()
	sh.code = SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("relief", _noise_tex)
	material = mat
	texture = _noise_tex
	scale = Vector2(map_size.x / float(_noise_tex.width), map_size.y / float(_noise_tex.height))


func set_strength(v: float) -> void:
	if material != null:
		(material as ShaderMaterial).set_shader_parameter("strength", v)

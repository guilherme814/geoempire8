class_name OceanLayer
extends Sprite2D
## Oceano animado (shader): profundidade costeira, marulho e ondas no litoral.


func setup(map_size: Vector2) -> void:
	centered = false
	show_behind_parent = true
	texture = load(ReliefLayer.TERRAIN_PATH)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ocean.gdshader")
	mat.set_shader_parameter("map_px", map_size)
	material = mat
	if texture != null:
		scale = map_size / texture.get_size()


## 0 = parado e simples (economia de bateria), 1 = animado, 2+ = com reflexos e ondas.
func set_quality(q: int) -> void:
	var mat := material as ShaderMaterial
	mat.set_shader_parameter("anim", 1.0 if q >= 1 else 0.0)
	mat.set_shader_parameter("detail", 1.0 if q >= 2 else 0.0)

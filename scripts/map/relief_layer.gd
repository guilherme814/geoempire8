class_name ReliefLayer
extends Sprite2D
## Relevo sombreado REAL (Natural Earth) sobre as cores políticas: cordilheiras e planaltos onde
## eles existem de verdade. Um quadrilátero por quadro; a textura vem de tools/data_gen/bake_map_layers.py.

const TERRAIN_PATH := "res://assets/map/terrain.png"


func setup(map_size: Vector2) -> void:
	centered = false
	show_behind_parent = true
	texture = load(TERRAIN_PATH)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/relief.gdshader")
	material = mat
	if texture != null:
		scale = map_size / texture.get_size()


func set_zoom(z: float) -> void:
	(material as ShaderMaterial).set_shader_parameter("zoom_fade", clampf(1.25 - 0.14 * z, 0.62, 1.0))


func set_strength(v: float) -> void:
	(material as ShaderMaterial).set_shader_parameter("strength", v)

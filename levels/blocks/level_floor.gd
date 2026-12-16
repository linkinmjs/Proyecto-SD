@tool
class_name LevelFloor
extends Block
## El piso de un nivel: un Block enorme y chato, con la grilla de siempre y sin marcas. A
## diferencia de una caja común, se le pueden abrir huecos con el panel de piezas; abajo espera el
## abismo (ver level_template.tscn).

const MATERIAL := preload("res://assets/materials/grid_material.tres")


func _hidden_properties() -> Array[StringName]:
	return [&"color", &"face_right", &"face_left", &"face_back", &"face_front",
			&"edge_right", &"edge_left", &"edge_back", &"edge_front"]


func _block_material() -> Material:
	return MATERIAL

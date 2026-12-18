# La misma receta se usa para la previsualización, al guardar, al reabrir y en juego.
extends Node

const Catalog := preload("res://addons/level_pieces/pieces_panel.gd")
const Shape := preload("res://addons/level_pieces/piece_shape.gd")
const BASE := Vector3(140, 10, 60)
var fails := 0


func check(ok: bool, message: String) -> void:
	print(("  OK   " if ok else "  FAIL ") + message)
	if not ok:
		fails += 1


func wait_refresh() -> void:
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame


func hit(piece: UrbanAsset, local: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(piece.to_global(local + Vector3.BACK * 6),
			piece.to_global(local + Vector3.FORWARD * 6), Layers.TERRAIN)
	return piece.get_world_3d().direct_space_state.intersect_ray(query).get("collider") == piece


# La fábrica asigna un color y un acabado (UV) por cara. Sólo hay conflicto si
# dos triángulos de acabados distintos cubren área en el mismo plano y sentido.
func clear_surfaces(mesh: Mesh) -> bool:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var finishes: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var planes := {}
	for i in range(0, indices.size(), 3):
		var idx := indices[i]
		var a := points[idx]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		var normal := (c - a).cross(b - a).normalized()
		var axis := normal.abs().max_axis_index()
		# Muros y losas en los ejes locales, salvo la cara enterrada de la base.
		if absf(normal[axis]) < 0.999999 or (normal.y < -0.99 and is_zero_approx(a.y)):
			continue
		var key := Vector3i(axis, roundi(normal[axis]), roundi(a[axis] * 10000))
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var tri := PackedVector2Array([Vector2(a[u], a[v]), Vector2(b[u], b[v]), Vector2(c[u], c[v])])
		var bounds := Rect2(tri[0], Vector2.ZERO).expand(tri[1]).expand(tri[2])
		var others: Array = planes.get_or_add(key, [])
		for prev: Dictionary in others:
			if colors[idx] == colors[prev.idx] and finishes[idx] == finishes[prev.idx]:
				continue
			if not bounds.intersects(prev.bounds):
				continue
			for polygon in Geometry2D.intersect_polygons(tri, prev.tri):
				var area := 0.0
				for p in polygon.size():
					area += polygon[p - 1].cross(polygon[p]) * 0.5
				if absf(area) > 0.0001: # 1 cm², tolera el redondeo en las juntas.
					print("  Caras superpuestas cerca de ", a, " con normal ", normal)
					return false
		others.append({"idx": idx, "bounds": bounds, "tri": tri})
	return true


func _ready() -> void:
	await wait_refresh()
	for row in Catalog.URBAN:
		var item := (load(row[1]) as PackedScene).instantiate() as UrbanAsset
		var ghost := Shape.ghost_mesh(item)
		item.position = BASE
		item.rotation.y = 0.7
		get_tree().current_scene.add_child(item)
		await wait_refresh()
		var visual := item.get_child(-1, true) as MeshInstance3D
		var initial := visual.mesh.get_faces()
		check(clear_surfaces(visual.mesh), "%s, acabados sin superposición" % row[0])
		check(ghost.get_faces() == initial and item.get_child_count() == 0 and item.get_shape_owners().size() > 0,
				"%s, vista previa idéntica y sólidos internos" % row[0])
		check(Shape.measures(item).size() == 3 and Shape.bounds(item).position.y == 0.0, "medidas desde la base")
		if item.kind == UrbanAsset.Kind.SCREEN or item.kind == UrbanAsset.Kind.PASSAGE:
			check(not hit(item, Vector3(0, 2, 0)) and hit(item, Vector3(item.size.x * 0.45, 2, 0)),
					"paso real en la pieza girada")
			check(Surface.layers_of(item, item.global_basis.z) & Layers.WALLRIDE != 0 and
					Surface.layers_of(item, Vector3.UP) == Layers.TERRAIN, "wallride sólo en las caras")
		if item.kind == UrbanAsset.Kind.LEDGE:
			var edge: GrindRail
			for node in item.get_children(true):
				if node is GrindRail:
					edge = node
			check(edge != null and is_equal_approx(edge.get_length(), item.size.x), "grind de extremo a extremo")
		if item.kind == UrbanAsset.Kind.PASSAGE:
			item.old_quarter = true
		if item.kind == UrbanAsset.Kind.LEDGE:
			item.checkpoint = true
			item.grind = false
		item.destruction = 0.88
		item.variation = 417
		await wait_refresh()
		var damaged := item.preview_mesh()
		check(clear_surfaces(damaged), "%s, acabados tras el derrumbe" % row[0])
		var broken := damaged.get_faces()
		check(broken != initial and item.get_child_count() == 0, "daño en la geometría")
		if item.kind == UrbanAsset.Kind.LEDGE:
			check(hit(item, Vector3(2.2, 0.2, 0)) != hit(item, Vector3(-2.2, 0.2, 0)), "el trozo faltante no colisiona")
		var packed := PackedScene.new()
		var err := packed.pack(item)
		var again := packed.instantiate() as UrbanAsset
		check(err == OK and again.get_child_count(true) == 0 and again.preview_mesh().get_faces() == broken,
				"se guarda sólo la receta y se reproduce el daño")
		again.size = again.minimum_size()
		again.destruction = 1.0
		check(clear_surfaces(again.preview_mesh()), "%s, remates con medidas mínimas" % row[0])
		again.free()
		if item.kind == UrbanAsset.Kind.PASSAGE:
			item.old_quarter = false
		if item.kind == UrbanAsset.Kind.LEDGE:
			item.checkpoint = false
			item.grind = true
		item.destruction = 0.0
		item.variation = 1
		await wait_refresh()
		check(item.preview_mesh().get_faces() == initial, "volver a la semilla original")
		item.free()
	print("RESULTADO urban: %d fallas" % fails)
	get_tree().unload_current_scene()
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(fails)

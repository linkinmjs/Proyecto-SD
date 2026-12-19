class_name BlockMap
extends BlockKit
## Todo lo que cambia de un bloque a otro cuelga de este nodo. Se libera
## completo entre compuertas. El eje de avance es -Z.

signal picked(index: int)
signal struck(index: int)

const PAD := Vector3(-5, 0, -9)
const HOOP := Vector3(5, 4, -10)
const BONUS := [Vector3(0, 5, -12), Vector3(0, 5, -24), Vector3(0, 5, -36)]
const FINISH := Vector3(0, 0, -44)
const CARDS := [Vector3(-5, 0.45, -25), Vector3(5, 0.45, -25), Vector3(0, 1.0, -34)]
const ENEMIES := [Vector3(-4, 1.65, -13), Vector3(4, 1.65, -25), Vector3(0, 1.65, -39)]
const RAIL := preload("res://levels/props/grind_rail/grind_rail.tscn")
const SKATE_COLOR := Color("#ffbb36")
const DRONE_COLOR := Color("#38d5ff")

var cards: Array[SdCard] = []
var sentries: Array[BlockSentry] = []
var bridges: Array[StaticBody3D] = []
var finish := FINISH
var exit: StaticBody3D
var _exit_label: Label3D
var _indicators: Array[MeshInstance3D] = []
var _marks: Array[Node3D] = []
var _bonus: Array[MeshInstance3D] = []
var _prices: Array[Label3D] = []
var _open := false
var _flags := 0


func build(progress: BlockProgress) -> void:
	name = "Block%d" % progress.number
	var kind := progress.kind()
	var fantasy := kind == BlockProgress.Kind.TRICKS or kind == BlockProgress.Kind.CROSSING
	if kind == BlockProgress.Kind.CUSTOM:
		var layout := progress.cube().instantiate() as CubeLayout
		_shell(layout.tema == CubeLayout.Tema.PISCINA, layout.tema == CubeLayout.Tema.CASTILLO)
		_custom(layout, progress)
	else:
		_shell(kind == BlockProgress.Kind.POOL, fantasy)
	match kind:
		BlockProgress.Kind.POOL:
			_pool()
		BlockProgress.Kind.TRICKS:
			_park()
		BlockProgress.Kind.SENTRIES:
			_gallery()
		BlockProgress.Kind.CROSSING:
			_crossing()
	apply(progress, true)


func _shell(pool: bool, fantasy: bool) -> void:
	var wall := STONE if fantasy else (POOL if pool else YELLOW)
	var trim := SAND if fantasy else (RIM if pool else BLUE)
	var accent := GOLD if fantasy else MINT
	var tint := Color("#ffbd82") if fantasy else Color("#96eaff")
	# Las paredes bajan hasta el fondo de la fosa. No hay salidas laterales.
	solid(Vector3(0, -4.4, -24), Vector3(32, 0.8, LENGTH), material(SLIME if fantasy else WATER, 3))
	solid(Vector3(0, 14.5, -24), Vector3(32, 1, LENGTH), material(WOOD if fantasy else CEILING, 4))
	# El hueco incluye el espesor del pasillo, que ya aporta piso, techo y laterales.
	var lintel := 14.0 - PORTAL.y - HALL_THICKNESS
	var base := 4.0 - HALL_THICKNESS
	var side_width := (32.0 - HALL_OUTER_WIDTH) * 0.5
	for z in [0.0, -LENGTH]:
		var offset := 0.5 if z == 0.0 else -0.5
		solid(Vector3(0, 14.0 - lintel * 0.5, z + offset), Vector3(HALL_OUTER_WIDTH, lintel, 1), material(wall, 4))
		solid(Vector3(0, -4.0 + base * 0.5, z + offset), Vector3(HALL_OUTER_WIDTH, base, 1), material(wall, 4))
		for side in [-1, 1]:
			solid(Vector3(side * (16.0 - side_width * 0.5), 5, z + offset), Vector3(side_width, 18, 1), material(wall, 4))
			visual(Vector3(side * 9, 6, z - offset * 0.1), Vector3(3.8, 7.4, 0.08),
					material(BANNER if fantasy else trim, 0))
	for side in [-1, 1]:
		solid(Vector3(side * 16.5, 5, -24), Vector3(1, 18, LENGTH), material(wall, 4))
		stripe(Vector3(side * 15.95, 1, -24), Vector3(0.12, 0.14, LENGTH), accent)
		for z in range(-4, -48, -8):
			solid(Vector3(side * 15, 5, z), Vector3(2, 18, 2), material(trim, 3))
			var inset := visual(Vector3(side * 13.97, 6.5, z), Vector3(1.95, 5, 0.07),
					material(WINDOW if fantasy else LIGHT, 0))
			inset.rotation.y = -side * PI * 0.5
			if not fantasy:
				visual(Vector3(side * 5, 13.94, z), Vector3(3.6, 0.09, 3.6), material(LIGHT, 0))
			elif z % 16 == -4:
				lamp(Vector3(side * 12, 5, z), tint, 12, 90)
	for z in [-7, -23, -40]:
		lamp(Vector3(0, 9, z), tint, 19, 325)
		if fantasy:
			visual(Vector3(0, 12.8, z), Vector3(32, 1.2, 1.25), material(BLOCK))
	exit = shutter(-LENGTH, GATE if fantasy else TAPE)
	_exit_label = sign_at(Vector3(0, 6.6, -47.8), "BLOCK_LOCKED", RED, 1.1)


## Una plataforma se especifica por el ancho y las dos distancias a la entrada.
func _deck(x: float, width: float, near_z: float, far_z: float, y: float, tile: Texture2D,
		color: Color = MINT, front_trim := true) -> StaticBody3D:
	const EDGE := 0.04
	var depth := far_z - near_z
	var at := Vector3(x, y - 0.55, -(near_z + far_z) / 2.0)
	var body := solid(at, Vector3(width, 1.1, depth), material(tile, 3))
	for side in [-1, 1]:
		if side < 0 or front_trim:
			stripe(Vector3(0, 0.505, side * depth * 0.5), Vector3(width + EDGE, 0.12, EDGE), color, body)
		stripe(Vector3(side * (width / 2.0 - 0.08), 0.55, 0), Vector3(0.12, 0.018, depth - EDGE), color, body)
	return body


func _pool() -> void:
	_deck(0, 32, 0, 14, 0, TILE)
	# La pista y el aro habilitan cada uno su propia mitad del recorrido.
	var pad := stripe(PAD + Vector3.UP * 0.02, Vector3(4.5, 0.03, 4.5), SKATE_COLOR)
	for side in [-1, 1]:
		for i in 3:
			var chevron := stripe(PAD + Vector3(side * 0.61, 0.042, i - 1), Vector3(1.47, 0.01, 0.28), INK)
			chevron.rotation.y = -side * 0.55
	_indicators.append(pad)
	_indicators.append(ring(HOOP, 2.05, DRONE_COLOR))
	sign_at(PAD + Vector3.UP * 1.15, "BLOCK_PAD", SKATE_COLOR, 0.55, true)
	sign_at(HOOP + Vector3.UP * 2.35, "BLOCK_HOOP", DRONE_COLOR, 0.54, true)
	for i in 2:
		var x := -5.0 if i == 0 else 5.0
		var color := SKATE_COLOR if i == 0 else DRONE_COLOR
		# El borde de la plataforma inicial ya marca la unión con ambos puentes.
		var bridge := _deck(x, 5, 14, 20, 0, TRACK, color, false)
		bridges.append(bridge)
		_deck(x, 7, 21.5, 29, 0.45, RIM, color)
		for j in 3:
			stripe(Vector3(x, -0.05, -13.6 - j * 2.6), Vector3(1.0, 0.07, 0.1), color)
	_deck(0, 14, 30.5, 37, 1, TILE)
	_deck(0, 32, 39, 48, 0, TILE)
	for i in CARDS.size():
		var card := SdCard.new()
		card.position = CARDS[i]
		_register_card(card)
		add_child(card)
		_mark_card(card)


func _custom(layout: CubeLayout, progress: BlockProgress) -> void:
	for note in layout.find_children("*", "Marker3D", true, false):
		if note is CubeNote:
			note.preview = progress.preview
	for card in layout.cards():
		_register_card(card)
	progress.card_total = cards.size()
	add_child(layout)
	for card in cards:
		_mark_card(card)
	finish = (layout.get_node("Meta") as Marker3D).global_position
	ring(finish + Vector3.UP * 0.08, 2, GOLD, true)
	sign_at(finish + Vector3.UP * 2.25, "B", GOLD, 1.45, true)


func _register_card(card: SdCard) -> void:
	var index := cards.size()
	card.high_contrast = true
	card.pickup_requested.connect(func(_by: Node3D) -> void: picked.emit(index))
	cards.append(card)


func _mark_card(card: SdCard) -> void:
	var at := to_local(card.global_position)
	_marks.append(sign_at(at + Vector3.UP * 1.8, "SD %02d" % (_marks.size() + 1), GOLD, 0.53, true))
	ring(at + Vector3.UP * 0.08, 0.82, GOLD, true).reparent(card)


func _park() -> void:
	_deck(0, 32, 0, 48, 0, FLOOR, GOLD)
	for side in [-1, 1]:
		var x: float = side * 8.0
		# Un lomo al que se entra desde ambos extremos.
		for end in [-1, 1]:
			var ramp := solid(Vector3(x, 0.8, -24 + end * 6.0), Vector3(6, 0.4, 8.25), material(WOOD))
			ramp.rotation.x = end * atan(0.25)
		# El revestimiento cubre los extremos inclinados sin ensanchar la colisión.
		var support := terrain_body(Vector3(x, 1, -24), Vector3(6, 2, 4))
		visual(Vector3.ZERO, Vector3(6.04, 2, 4), material(BLOCK, 4), support)
		_rail(3.7 * side, 12, 35, 0.55)
		for z in [-8, -40]:
			solid(Vector3(x, 0.46, z), Vector3(4.4, 0.92, 2.1), material(PATTERN))
	for point: Vector3 in BONUS:
		_bonus.append(ring(point, 2.5, GOLD))
		_prices.append(sign_at(point + Vector3.UP, "+%d" % BlockProgress.HOOP_POINTS, GOLD, 0.54, true))


func _rail(x: float, from: float, to: float, height: float) -> void:
	var rail := RAIL.instantiate() as GrindRail
	rail.get_node("Start").position = Vector3(x, height, -from)
	rail.get_node("End").position = Vector3(x, height, -to)
	add_child(rail)
	stripe(Vector3(x, height, -(from + to) / 2.0), Vector3(0.105, 0.105, to - from), GOLD)


func _gallery() -> void:
	_deck(0, 32, 0, 48, 0, CARPET, RED)
	for side in [-1, 1]:
		for z in [-9, -22, -35]:
			solid(Vector3(side * 10, 7, z), Vector3(2.2, 14, 2.2), material(CONCRETE, 3))
			visual(Vector3(side * 10, 2, z), Vector3(2.3, 0.25, 2.3), material(LIGHT, 0))
	for i in ENEMIES.size():
		var target := BlockSentry.new()
		target.position = ENEMIES[i]
		target.struck.connect(func() -> void: struck.emit(i))
		add_child(target)
		sentries.append(target)
		var base: Vector3 = ENEMIES[i] * Vector3(1, 0, 1)
		var danger := ring(base + Vector3.UP * 0.04, BlockSentry.REACH, RED, true)
		_marks.append(danger)
		stripe(base + Vector3.UP * 0.01, Vector3(2, 0.015, 2), RED).reparent(target)
		lamp(base + Vector3.UP * 2, RED, 7, 30)


func _crossing() -> void:
	_deck(0, 32, 0, 10, 0, TILES)
	sign_at(Vector3(0, 3.5, -8), "A", MINT, 1.5)
	_deck(-2.5, 8, 12, 17, 0.5, WOOD)
	_deck(-5, 7, 19, 23, 1.1, PATTERN)
	_deck(0, 13, 25, 29, 1.5, TILES)
	_deck(4, 7, 31, 35, 1.0, WOOD)
	_deck(2, 7, 36.7, 40.9, 0.5, PATTERN)
	_deck(0, 32, 42.5, 48, 0, FLOOR)
	_rail(3.8, 9, 26, 1.7)
	ring(FINISH + Vector3.UP * 0.04, 2, GOLD, true)
	sign_at(FINISH + Vector3.UP * 2.25, "B", GOLD, 1.45, true)


func apply(progress: BlockProgress, instant := false) -> void:
	for i in bridges.size():
		var active := bool(progress.switches & (1 << i))
		var bridge := bridges[i]
		bridge.visible = active
		bridge.collision_layer = Layers.TERRAIN if active else 0
		_indicators[i].material_override = material(null, 0, MINT if active else (SKATE_COLOR if i == 0 else DRONE_COLOR))
	for i in _bonus.size():
		var paid := bool(progress.switches & (1 << i))
		_bonus[i].material_override = material(null, 0, MINT if paid else GOLD)
		_prices[i].visible = not paid
	if not instant and _flags != progress.switches and progress.switches:
		Sfx.play(self, GATE_SOUND if _bonus.is_empty() else SdCard.PICKUP)
	_flags = progress.switches
	for i in _marks.size():
		var active := not bool(progress.collected & (1 << i))
		if _marks[i].visible and not active and not instant:
			Sfx.play(self, SdCard.PICKUP if not cards.is_empty() else preload("res://assets/audio/game/scan_done.wav"))
		_marks[i].visible = active
		if not cards.is_empty():
			cards[i].visible = active
			cards[i].get_node("Interactable").enabled = active
		else:
			sentries[i].visible = active
			sentries[i].collision_layer = Layers.ENEMY if active else 0
	var opened := progress.complete() and not progress.sealing
	if instant or _open != opened:
		set_open(exit, opened, instant)
		_open = opened
		_exit_label.text = "BLOCK_EXIT" if opened else "BLOCK_LOCKED"
		_exit_label.modulate = MINT if opened else RED

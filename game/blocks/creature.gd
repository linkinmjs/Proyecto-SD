class_name Creature
extends Sprite3D
## La ficha de selección y los billboards comparten las mismas piezas de 24 × 24.
## La orientación depende del observador. Por red sólo viajan los tres índices y el rumbo.

const BODIES := [
	preload("res://assets/kenney/creature/body-bunny.png"),
	preload("res://assets/kenney/creature/body-round.png"),
	preload("res://assets/kenney/creature/body-horns.png"),
	preload("res://assets/kenney/creature/body-square.png"),
	preload("res://assets/kenney/creature/body-antenna.png"),
]
const FACES := [
	preload("res://assets/kenney/creature/face-default.png"),
	preload("res://assets/kenney/creature/face-cyclops.png"),
	preload("res://assets/kenney/creature/face-grumpy.png"),
	preload("res://assets/kenney/creature/face-robot.png"),
]
const COLORS := [Color("#52edcf"), Color("#ffb345"), Color("#ff7188"),
		Color("#b69aff"), Color("#7cbcff"), Color("#c9ef62")]
const ARMS := preload("res://assets/kenney/creature/arms-default.png")
const LEGS := [
	preload("res://assets/kenney/creature/legs-default0.png"),
	preload("res://assets/kenney/creature/legs-default1.png"),
	preload("res://assets/kenney/creature/legs-default2.png"),
]
const PROFILE := "user://config/creature.cfg"
const EDGE := Color("#16192e")
const SIZE := Vector2i(24, 24)

var _frames: Array[Texture2D] = []
var _player: Player
var _last_position: Vector3
var _stride := 0.0


static func validated(look: Vector3i) -> Vector3i:
	return Vector3i(posmod(look.x, BODIES.size()), posmod(look.y, COLORS.size()),
			posmod(look.z, FACES.size()))


static func read_profile() -> Vector3i:
	var config := ConfigFile.new()
	if config.load(PROFILE) == OK:
		var value: Variant = config.get_value("pilot", "look", Vector3i.ZERO)
		if value is Vector3i:
			return validated(value)
	return Vector3i.ZERO


static func save_profile(look: Vector3i) -> void:
	var config := ConfigFile.new()
	config.set_value("pilot", "look", validated(look))
	if config.save(PROFILE) != OK:
		push_warning("No se pudo guardar la criatura")


## Sustituye los dos tonos de la paleta de Kenney, conserva ojos y dientes.
static func frame(look: Vector3i, back := false, step := 0, enemy := false) -> Texture2D:
	var image := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var bounds := Rect2i(Vector2i.ZERO, SIZE)
	# El brazo más cercano y la cara se corren un píxel hacia el lado de la mirada.
	image.blit_rect(ARMS.get_image(), bounds, Vector2i(-1, 0))
	image.blend_rect(BODIES[look.x].get_image(), bounds, Vector2i.ZERO)
	image.blend_rect(LEGS[step].get_image(), bounds, Vector2i(0, step))
	if not back:
		var face: Texture2D = preload("res://assets/kenney/creature/face-evil.png") if enemy else FACES[look.z]
		image.blend_rect(face.get_image(), bounds, Vector2i(1, 0))
	var result := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var color: Color = COLORS[look.y]
	for y in SIZE.y:
		for x in SIZE.x:
			var pixel := image.get_pixel(x, y)
			if pixel.a == 0:
				for offset: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					var adjacent := Vector2i(x, y) + offset
					if bounds.has_point(adjacent) and image.get_pixelv(adjacent).a > 0:
						pixel = EDGE
						break
			elif pixel.r8 == 44:
				pixel = color.darkened(0.17 if x < 9 or y >= 19 else 0.0)
			elif pixel.r8 == 20:
				pixel = color.darkened(0.42)
			result.set_pixel(x, y, pixel)
	return ImageTexture.create_from_image(result)


func _init(player: Player, look: Vector3i, own: bool) -> void:
	_player = player
	_last_position = player.global_position
	for back: bool in [false, true]:
		for step in LEGS.size():
			_frames.append(frame(look, back, step))
	texture = _frames[0]
	layers = 2 if own else 1
	pixel_size = 0.094
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var toward := (camera.global_position - _player.global_position).slide(Vector3.UP).normalized()
	var forward := _player.get_flat_forward()
	var back := forward.dot(toward) < 0.0
	flip_h = forward.dot(Vector3.UP.cross(toward)) < 0.0
	var moved := (_player.global_position - _last_position).slide(Vector3.UP).length()
	_last_position = _player.global_position
	_stride += moved * 3.0
	var step := 0
	if moved > 0.001 and not _player.on_board:
		step = [0, 1, 2, 1][int(_stride) % 4]
	texture = _frames[step + (LEGS.size() if back else 0)]
	scale.y = _player.mesh_instance.position.y / 0.91
	position.y = 12.0 * pixel_size * scale.y + (0.14 if _player.on_board else 0.0)

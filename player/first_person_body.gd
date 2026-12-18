class_name FirstPersonBody
extends Node3D
## Silueta de primera persona. Cada extremidad tiene dos segmentos articulados.
## La vista del dron y la foto usan sus propias capas.
const LAYER := 1 << 12
const CANVAS := Color("#4b544c")
const CUFF := Color("#2c3432")
const PANTS := Color("#38404c")
const RUBBER := Color("#c0af92")
const LEATHER := Color("#3c332f")
const STITCH := Color("#d48a43")
var _pl: Player
var _parts: Array[Node3D] = []
var _material: Dictionary[Color, StandardMaterial3D] = {}
var _waist := Node3D.new()
var _stride := 0.0
var _board := 0.0
var _push := 0.0
var _down := 0.0
var _spring := 0.0


func _init(player: Player) -> void:
	_pl = player


func _ready() -> void:
	for i in 2:
		_limb(0.083, 0.112, PANTS)
		_limb(0.065, 0.083, PANTS)
		_shoe()
		_limb(0.062, 0.082, CANVAS)
		_limb(0.049, 0.072, CANVAS)
		_glove(-1 if i == 0 else 1)
	add_child(_waist)
	for band in 3:
		var fabric := CylinderMesh.new()
		fabric.radial_segments = 16
		fabric.top_radius = 0.27
		fabric.bottom_radius = 0.26
		fabric.height = 0.19 if band < 2 else 0.054
		var cloth := _piece(_waist, fabric, [PANTS, CANVAS, CUFF][band],
				Vector3(0, 0.06 + band * 0.14, 0.012 + 0.05 * band))
		cloth.scale.z = 0.67
	_box(_waist, Vector3(0.038, 0.15, 0.018), Vector3(0.018, 0.21, -0.109), CUFF)
	_box(_waist, Vector3(0.013, 0.047, 0.021), Vector3(0.018, 0.15, -0.123), STITCH)
	_pl.landed.connect(func(force: float, _clean: bool) -> void: _spring = minf(force * 0.016, 0.16))


func _piece(parent: Node3D, mesh: Mesh, color: Color, at := Vector3.ZERO) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh = mesh
	if not _material.has(color):
		var cloth := StandardMaterial3D.new()
		cloth.albedo_color = color
		cloth.roughness = 0.94
		_material[color] = cloth
	obj.material_override = _material[color]
	obj.layers = LAYER
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obj.position = at
	parent.add_child(obj)
	return obj


func _box(parent: Node3D, dim: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dim
	return _piece(parent, mesh, color, at)


func _limb(end: float, start: float, color: Color) -> void:
	var sleeve := CylinderMesh.new()
	sleeve.height = 1.0
	sleeve.top_radius = start
	sleeve.bottom_radius = end
	sleeve.radial_segments = 9
	sleeve.rings = 1
	_parts.append(_piece(self, sleeve, color))


func _shoe() -> void:
	var shoe := Node3D.new()
	add_child(shoe)
	_parts.append(shoe)
	_box(shoe, Vector3(0.116, 0.034, 0.28), Vector3(0, 0.019, -0.058), RUBBER)
	_box(shoe, Vector3(0.114, 0.066, 0.265), Vector3(0, 0.063, -0.055), LEATHER)
	_box(shoe, Vector3(0.12, 0.075, 0.14), Vector3(0, 0.108, 0.006), CUFF)
	for i in 4:
		_box(shoe, Vector3(0.075, 0.012, 0.009), Vector3(0, 0.1, -0.08 - i * 0.02), RUBBER)


func _glove(side: int) -> void:
	var hand := Node3D.new()
	add_child(hand)
	_parts.append(hand)
	_box(hand, Vector3(0.106, 0.105, 0.095), Vector3(0, 0, 0.017), CUFF)
	_box(hand, Vector3(0.108, 0.106, 0.014), Vector3(0, 0, 0.032), STITCH)
	_box(hand, Vector3(0.093, 0.052, 0.112), Vector3(0, 0, -0.071), LEATHER)
	for i in 4:
		var length := 0.08 - absf(i - 1.0) * 0.012
		var finger := _box(hand, Vector3(0.021, 0.028, length),
				Vector3((i - 1.5) * 0.023 * side, -0.012, -0.115 - length * 0.44), CUFF)
		finger.rotation.x = -0.41
	var thumb := _box(hand, Vector3(0.032, 0.034, 0.078), Vector3(-side * 0.051, -0.015, -0.075), LEATHER)
	thumb.rotation.y = 0.48 * side


func _between(idx: int, a: Vector3, b: Vector3) -> void:
	var axis := a - b
	var up := axis.normalized()
	var x := up.cross(Vector3.BACK if absf(up.z) < 0.95 else Vector3.UP).normalized()
	var frame := Basis(x, up * (axis.length() + 0.056), x.cross(up))
	_parts[idx].global_transform = Transform3D(frame, (a + b) * 0.5)


func _process(dt: float) -> void:
	var pl := _pl
	visible = pl.camera.current and not pl.dead
	if not visible:
		return
	var head := pl.head.global_basis
	var speed := smoothstep(0.15, 4.8, pl.get_ground_speed())
	_stride = lerpf(_stride, speed if pl.is_on_floor() and not pl.on_board else 0.0, 1.0 - exp(-14 * dt))
	_board = move_toward(_board, 1.0 if pl.on_board else 0.0, 6.0 * dt)
	_push = lerpf(_push, pl.skate_physics.push_weight, 1.0 - exp(-22 * dt))
	_down = move_toward(_down, 1.0 if pl.is_crouching else 0.0, 6 * dt)
	_spring = move_toward(_spring, 0.0, 0.84 * dt)
	var bend := _down * 0.31 + _spring + maxf(0.0, -pl.camera.position.y - _down * 0.4)
	_waist.global_transform = Transform3D(head, global_position + head * Vector3(0, 0.91 - bend, 0.18))
	var since := pl.stones.cooldown.seconds - pl.stones.cooldown.time_left
	var throwing := 1.0 - smoothstep(0.0, 0.36, since) if pl.stones.cooldown.is_running() else 0.0
	for i in 2:
		var j := i * 6
		var side := -1.0 if i == 0 else 1.0
		var step := side * cos(pl.motion.stride_phase) * _stride
		var lift := maxf(0, side * sin(pl.motion.stride_phase)) * _stride * 0.14
		var walk := global_position + head * Vector3(side * 0.145, lift + 0.008, -0.1 - step * 0.34)
		var kick := _push if i == 1 and pl.is_on_floor() else 0.0
		var stance := Vector3(0.19 * absf(kick), -0.1 * absf(kick), side * 0.225 + kick * 0.2)
		if pl.player_is_tricking:
			stance.y += 0.23
			stance.x += side * 0.19
		var shoe := walk.lerp(pl.skate_pivot.global_transform * stance, _board)
		var sole := head.slerp(pl.skate_pivot.global_basis.orthonormalized(), _board)
		sole *= Basis(Vector3.UP, -side * 0.085 - _board * (1.23 + side * 0.19))
		_parts[j + 2].global_transform = Transform3D(sole, shoe)
		var hip := global_position + head * Vector3(side * 0.117, 0.91 - bend, 0.167)
		var ankle := shoe + sole.y * 0.118
		var knee := hip.lerp(ankle, 0.51) - sole.z * (0.076 + bend * 0.48 + lift)
		_between(j, hip, knee)
		_between(j + 1, knee, ankle)
		var balance := _board * clampf(absf(pl.skate_physics.lean) + absf(pl.skate_physics.slide), 0, 1)
		var reach := throwing if i == 1 else 0.0
		var shoulder := pl.camera.global_position + head * Vector3(side * 0.2, -0.23, 0.09)
		var wrist := shoulder + head * Vector3(side * (0.13 + balance * 0.27), -0.47 + 0.19 * _stride + 0.25 * balance,
				-0.24 - side * 0.045 + 0.28 * step - balance * 0.13)
		wrist = wrist.lerp(pl.camera.global_transform * Vector3(0.215, -0.17, -0.395), reach)
		var elbow := shoulder.lerp(wrist, 0.51) + head * Vector3(side * 0.084, -0.082, 0.14)
		_between(j + 3, shoulder, elbow)
		_between(j + 4, elbow, wrist)
		var glove := head * Basis(Vector3.RIGHT, -0.74 + reach * 0.64) * Basis(Vector3.BACK, -side * 0.54)
		_parts[j + 5].global_transform = Transform3D(glove, wrist)

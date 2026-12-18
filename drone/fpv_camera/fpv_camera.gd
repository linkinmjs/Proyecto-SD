class_name FPVCamera
extends Camera3D


@export_range (90, 180) var fov_h := 150.0 :
	set(angle):
		fov_h = angle
		mat.set_shader_parameter("hfov", fov_h)
@export_range (0.001, 1) var clip_near := 0.005
@export_range (10, 10000) var clip_far := 1000.0

## In Position the stabilized lens can look down at the ground independently of bank.
@export_range(0.0, 1.0, 0.05) var stabilization := 0.8
var _blend := 0.0

## Only sampled in the active stabilized view. No steering or collision assist.
const FRONT_RANGE := 5.0
const GROUND_RANGE := 8.0
var front_clearance := INF
var ground_clearance := INF
var _probe := PhysicsRayQueryParameters3D.new()
var _sample_in := 0.0

var viewports: Array[SubViewport] = []
var cameras: Array[Camera3D] = []
var camera_layer := 11
var num_cameras := 5

@onready var render_quad: MeshInstance3D = null
var mat: ShaderMaterial = preload("res://drone/fpv_camera/fpv_camera.tres").duplicate()


func _ready() -> void:
	# Un dron remoto no necesita reservar las cinco texturas del ojo de pez.
	if not is_multiplayer_authority():
		set_process(false)
		set_physics_process(false)
		return
	var _discard := Graphics.fisheye_resolution_changed.connect(_on_fisheye_resolution_changed)
	_discard = Graphics.fisheye_msaa_changed.connect(_on_fisheye_msaa_changed)
	_discard = QuadSettings.settings_updated.connect(_apply_quad_fov)

	# The level WorldEnvironment enables auto exposure. The fisheye sub-cameras already
	# render without it, so applying it again on the composited view makes the image
	# pulse (very visible lying on the ground after a crash). Use neutral attributes.
	attributes = CameraAttributesPractical.new()

	var fisheye_mode: int = Graphics.graphics_settings["fisheye_mode"]
	if fisheye_mode == Graphics.FisheyeMode.OFF:
		near = clip_near
		far = clip_far
		# Deferred: the drone loads the quad settings after its children are ready
		_apply_quad_fov.call_deferred()
		return
	elif fisheye_mode == Graphics.FisheyeMode.FAST:
		num_cameras = 2
		mat.shader = load("res://drone/fpv_camera/fpv_camera_fast.gdshader")
	cull_mask = int(pow(2, camera_layer - 1))
	render_quad = MeshInstance3D.new()
	add_child(render_quad)
	render_quad.translate_object_local(Vector3.FORWARD * (near + 0.1))
	render_quad.mesh = QuadMesh.new()
	render_quad.mesh.size = Vector2(2, 2)
	render_quad.layers = int(pow(2, camera_layer - 1))
	render_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	render_quad.mesh.material = mat
	render_quad.visible = false

	mat.set_shader_parameter("hfov", fov_h)
	_apply_quad_fov.call_deferred()

	var root_viewport := get_tree().root as Viewport
	for i in num_cameras:
		var viewport := SubViewport.new()
		add_child(viewport)
		viewport.size = Graphics.fisheye_resolution * Vector2.ONE
		viewport.positional_shadow_atlas_size = root_viewport.positional_shadow_atlas_size
		if Graphics.graphics_settings["fisheye_msaa"] == Graphics.FisheyeMSAA.SAME_AS_GAME:
			viewport.msaa_3d = root_viewport.msaa_3d
		else:
			viewport.msaa_3d = Graphics.graphics_settings["fisheye_msaa"]
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		viewports.append(viewport)

		var camera := Camera3D.new()
		viewport.add_child(camera)
		camera.fov = 100
		if fisheye_mode == Graphics.FisheyeMode.FAST and i == 1:
			camera.fov = 160
		camera.near = clip_near
		camera.far = clip_far
		camera.cull_mask -= int(pow(2, camera_layer - 1))
		cameras.append(camera)

		camera.attributes = CameraAttributesPractical.new()

	update_viewport_textures.call_deferred()


func _physics_process(delta: float) -> void:
	var drone := get_parent() as Drone
	if not current or not drone or not drone.is_flying() or not drone.flight_controller.flight_mode is FlightModeTrack:
		front_clearance = INF
		ground_clearance = INF
		_sample_in = 0.0
		return
	_sample_in -= delta
	if _sample_in > 0.0:
		return
	_sample_in = 1.0 / 20.0
	var heading := -global_basis.z.slide(Vector3.UP).normalized()
	front_clearance = _distance(heading, FRONT_RANGE)
	ground_clearance = _distance(Vector3.DOWN, GROUND_RANGE)


func _distance(direction: Vector3, reach: float) -> float:
	_probe.from = global_position
	_probe.to = global_position + direction * reach
	_probe.collision_mask = Layers.TERRAIN
	var hit := get_world_3d().direct_space_state.intersect_ray(_probe)
	return INF if hit.is_empty() else global_position.distance_to(hit.position)


func _process(delta: float) -> void:
	var drone := get_parent() as Drone
	if drone:
		var survey := drone.flight_controller.flight_mode is FlightModeTrack
		var amount := stabilization if survey else 0.0
		if survey and drone.flight_controller.flight_mode.type == FlightMode.Type.CINE:
			amount = 1.0
		_blend = move_toward(_blend, amount, delta * 3.8)
		var mount := Basis(Vector3.RIGHT, deg_to_rad(QuadSettings.angle))
		var level := Basis(Vector3.UP, drone.global_rotation.y) * Basis(Vector3.RIGHT, deg_to_rad(-13.0))
		basis = mount.slerp(drone.global_basis.transposed() * level, _blend).orthonormalized()
	var fisheye_mode: int = Graphics.graphics_settings["fisheye_mode"]
	if current and fisheye_mode != Graphics.FisheyeMode.OFF:
		for camera in cameras:
			camera.global_transform = global_transform
		if fisheye_mode == Graphics.FisheyeMode.FULL:
			cameras[1].rotate_object_local(Vector3.UP, PI/2)
			cameras[2].rotate_object_local(Vector3.UP, -PI/2)
			cameras[3].rotate_object_local(Vector3.RIGHT, -PI/2)
			cameras[4].rotate_object_local(Vector3.RIGHT, PI/2)


## Makes this the camera on screen, or parks it. While parked the fisheye sub-cameras stop
## rendering (they are several full views of the level) and the composited quad is hidden,
## so the other camera of the level does not see it floating in front of the drone.
func set_active(active: bool) -> void:
	if active:
		make_current()
	else:
		clear_current(false)
	if render_quad:
		render_quad.visible = active
	var update_mode := SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	for viewport in viewports:
		viewport.render_target_update_mode = update_mode


func _on_fisheye_resolution_changed() -> void:
	for viewport in viewports:
		viewport.size = Graphics.fisheye_resolution * Vector2.ONE


func _on_fisheye_msaa_changed() -> void:
	for viewport in viewports:
		if Graphics.graphics_settings["fisheye_msaa"] == Graphics.FisheyeMSAA.SAME_AS_GAME:
			viewport.msaa_3d = Graphics.graphics_settings["msaa"]
		else:
			viewport.msaa_3d = Graphics.graphics_settings["fisheye_msaa"]


func update_viewport_textures() -> void:
	await RenderingServer.frame_post_draw
	for i in num_cameras:
		var viewport := viewports[i] as SubViewport
		var viewport_texture := viewport.get_texture()
		mat.set_shader_parameter("Texture%d" % [i], viewport_texture)


## Field of view chosen in Quad Settings. With the fisheye it drives the shader; without it
## the regular camera only changes if the player moved the value away from the default, so
## the classic view stays exactly as it was.
func _apply_quad_fov() -> void:
	if Graphics.graphics_settings["fisheye_mode"] != Graphics.FisheyeMode.OFF:
		fov_h = QuadSettings.fov
	elif QuadSettings.fov == QuadSettings.DEFAULT_FOV:
		keep_aspect = Camera3D.KEEP_HEIGHT
		fov = 75.0
	else:
		keep_aspect = Camera3D.KEEP_WIDTH
		fov = clampf(QuadSettings.fov, 60.0, 120.0)


## Projects a world-space direction to viewport coordinates, following the same lens as the
## image (rectilinear without fisheye, equidistant fisheye otherwise). Used by the HUD to draw
## the real horizon. Returns Vector2(NAN, NAN) when the direction is outside the image.
func project_direction(direction: Vector3) -> Vector2:
	var viewport_size := get_viewport().get_visible_rect().size
	if Graphics.graphics_settings["fisheye_mode"] == Graphics.FisheyeMode.OFF:
		if is_position_behind(global_position + direction):
			return Vector2(NAN, NAN)
		return unproject_position(global_position + direction)
	var local := global_transform.basis.inverse() * direction.normalized()
	var theta := acos(clampf(-local.z, -1.0, 1.0))
	var half_fov := deg_to_rad(fov_h) / 2.0
	var planar := Vector2(local.x, -local.y)
	if planar.length_squared() < 1e-8:
		return viewport_size / 2.0
	var radius := theta / half_fov * minf(viewport_size.x, viewport_size.y)
	return viewport_size / 2.0 + planar.normalized() * radius

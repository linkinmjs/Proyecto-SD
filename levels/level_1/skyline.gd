@tool
extends StaticBody3D
## Continuación del barrio al otro lado del límite. Una malla para las siluetas
## lejanas y una caja por volumen para los vuelos que siguen más allá de la calle.

const Geometry := preload("res://levels/urban/urban_geometry.gd")
const Quarter := preload("res://levels/urban/quarter_front.gd")
const DARK := Color("#383534")


func _ready() -> void:
	collision_layer = Layers.TERRAIN
	collision_mask = 0
	var g := Geometry.new(self)
	var rng := RandomNumberGenerator.new()
	rng.seed = 95567
	var zone := get_node_or_null("../Blocks/Limite") as PlayZone
	if zone == null:
		return
	var half_size: Vector2 = zone.size * 0.5
	for side in 4:
		var face := Basis(Vector3.UP, side * PI * 0.5)
		for row in 2:
			var depth := half_size[(side + 1) % 2] + 14.0 + row * 21.0
			var extent := half_size[side % 2] + 10.0 + row * 18.0
			var x := -extent
			while x < extent:
				var w := rng.randf_range(9.0, 17.0)
				var offset := Vector3(x + w * 0.5, 0, -depth + rng.randf_range(-3.0, 3.0))
				var turn := face * Basis(Vector3.UP, rng.randf_range(-0.38, 0.38))
				var base := to_local(zone.to_global(face * offset))
				_block(g, rng, base, turn, w, row)
				x += w + rng.randf_range(0.5, 5.0)
	g.build()


func _block(g: Geometry, rng: RandomNumberGenerator, base: Vector3, turn: Basis, width: float, row: int) -> void:
	var d := rng.randf_range(7.0, 11.5)
	var tint: Color = Quarter.WALL[rng.randi_range(0, 3)].darkened(rng.randf_range(0.15, 0.34))
	var height := rng.randi_range(2, 5) + row * 2
	var story := lerpf(2.96, 3.24, (width - 9.0) / 8.0)
	for side: float in [-1.0, 1.0]:
		var count := maxi(1, height - rng.randi_range(0, 2))
		var h := count * story
		var foot := base + turn.x * width * 0.25 * side
		var roof := foot + Vector3.UP * (h + 0.11)
		g.solid(foot + Vector3.UP * h * 0.5, Vector3(width * 0.5, h, d), tint, Geometry.MASONRY, turn)
		g.box(roof - Vector3.UP * 0.055, Vector3(width * 0.5, 0.11, d + 0.26), Quarter.ASH, Geometry.MASONRY, turn)
		for floor_index in count:
			var front := foot + turn * Vector3(0, (floor_index + 0.5) * story, d * 0.5 + 0.035)
			for column: float in [-1.0, 1.0]:
				if rng.randf() < 0.26:
					continue
				g.box(front + turn.x * column * width * 0.12, Vector3(1.25, 1.65, 0.09),
						DARK, Geometry.MASONRY, turn)
		if count < height:
			var remnant := Vector3(width * 0.16, rng.randf_range(0.53, 2.7), d)
			g.solid(roof + turn.x * width * 0.16 * side + Vector3.UP * remnant.y * 0.5,
					remnant, tint, Geometry.MASONRY, turn)
		elif rng.randf() < 0.65:
			g.tube(roof, roof + Vector3.UP * 1.45, Vector2.ONE * 0.68, DARK, 0.89)
			g.box(roof + turn.x * 1.45 + Vector3.UP * 1.97, Vector3(0.07, 4.0, 0.07), DARK, Geometry.METAL)

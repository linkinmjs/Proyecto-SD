class_name Sfx
## Sonidos sueltos: suenan una vez y se borran solos.

## En un lugar del mundo. `reach` es a cuántos metros todavía se oye fuerte.
static func play_at(parent: Node, stream: AudioStream, at: Vector3, reach := 10.0, volume_db := 0.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.unit_size = reach
	player.volume_db = volume_db
	parent.add_child(player)
	player.global_position = at
	player.finished.connect(player.queue_free)
	player.play()


## Sin lugar: lo que es de la pantalla de este jugador.
static func play(parent: Node, stream: AudioStream, volume_db := 0.0) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	parent.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

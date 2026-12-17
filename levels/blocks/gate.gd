@tool
class_name Gate
extends Block
## Una compuerta: un bloque que se hunde en el piso cuando algo la acciona (ver StoneSwitch).

const SOUND := preload("res://assets/audio/game/gate_open.wav")

## Cuánto tarda en abrirse
@export_range(0.1, 10.0, 0.1, "suffix:s") var open_seconds := 1.0

var is_open := false


func activate() -> void:
	if is_open:
		return
	is_open = true
	Sfx.play_at(get_parent(), SOUND, global_position, 12.0)
	# Un poco más que su alto, para que la tapa no quede al ras del piso
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(self, ^"position", position - basis.y.normalized() * (size.y + 0.05), open_seconds) \
			.set_trans(Tween.TRANS_SINE)

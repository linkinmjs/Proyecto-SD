class_name BlockHud
extends CanvasLayer

var slot := 0
var title: Label
var objective: Label
var tip: Label
var _last := ""
var changing_room := false
var _curtain: ColorRect
var _fade: Tween


func _ready() -> void:
	layer = 3
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#101725dc")
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	style.content_margin_left = 26
	style.content_margin_right = 26
	panel.add_theme_stylebox_override(&"panel", style)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.offset_top = 16
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 1)
	panel.add_child(stack)
	title = _line(stack, 19, BlockKit.MINT)
	objective = _line(stack, 31, Color.WHITE)
	tip = _line(stack, 20, BlockKit.WHITE)
	objective.text = "BLOCK_WAIT"
	# Por encima de los HUD y debajo del menú de pausa.
	var layer_fx := CanvasLayer.new()
	layer_fx.layer = 40
	add_child(layer_fx)
	_curtain = ColorRect.new()
	_curtain.color = Color("#0a101b00")
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer_fx.add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func begin_passage() -> void:
	changing_room = true
	# La puerta trasera termina de bajar a la vista del jugador.
	_fade = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_fade.tween_interval(BlockProgress.SEAL_SECONDS - 0.38)
	_fade.tween_property(_curtain, "color:a", 1.0, 0.31).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func end_passage() -> void:
	changing_room = false
	if _fade:
		_fade.kill()
	_fade = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_fade.tween_property(_curtain, "color:a", 0.0, 0.34).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _line(stack: VBoxContainer, size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_override(&"font", preload("res://assets/fonts/Barlow-SemiBold.ttf"))
	label.add_theme_font_size_override(&"font_size", size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(label)
	return label


func refresh(state: BlockProgress, total: int, inside: int, rig: PilotRig) -> void:
	var p := rig.player
	var view := rig.view == PilotRig.View.DRONE
	var status := str(state.snapshot(), ceili(state.remaining), total, inside, view, p.on_board,
			rig.drone.is_flying(), TranslationServer.get_locale())
	if status == _last:
		return
	_last = status
	var kind := state.kind()
	var party := tr("BLOCK_PARTY") % [slot + 1, total] if BlockNet.online else tr("BLOCK_SOLO")
	title.text = "%s   /   %02d    ·    %s" % [party, state.number + 1, tr(state.room_name(state.number))]
	if state.sealing:
		objective.text = "BLOCK_SEALED"
		tip.text = tr(state.room_name(state.number + 1))
	elif state.complete():
		objective.text = "BLOCK_FINISHED"
		tip.text = tr("BLOCK_GROUP") % [inside, total]
	elif kind == BlockProgress.Kind.POOL:
		objective.text = "SD   %d / 3     ·     %s  %d / 2" % [state.count(), tr("BLOCK_SWITCHES"),
				int(bool(state.switches & 1)) + int(bool(state.switches & 2))]
		if view and not rig.drone.is_flying():
			tip.text = "BLOCK_ARM"
		elif view and not state.switches & BlockProgress.DRONE:
			tip.text = "BLOCK_FLY"
		elif view:
			tip.text = "BLOCK_RETURN"
		elif not state.switches & BlockProgress.SKATE:
			tip.text = "BLOCK_RIDE" if p.on_board else "BLOCK_MOUNT"
		elif not state.switches & BlockProgress.DRONE:
			tip.text = "BLOCK_LAUNCH"
		else:
			tip.text = "BLOCK_TAKE"
	elif kind == BlockProgress.Kind.TRICKS:
		var left := ceili(state.remaining) if state.remaining > 0 else int(state.SECONDS)
		objective.text = "%d / %d   PTS     ·     %02d s" % [state.points, state.TARGET, left]
		if state.remaining > 0:
			tip.text = "BLOCK_TRICK_VALUES"
		else:
			tip.text = "BLOCK_RETRY" if state.attempt else "BLOCK_BEGIN"
	elif kind == BlockProgress.Kind.SENTRIES:
		objective.text = tr("BLOCK_HITS") % state.count()
		tip.text = "BLOCK_THROW"
	elif kind == BlockProgress.Kind.CUSTOM:
		if state.count() < state.card_total:
			objective.text = "SD   %d / %d" % [state.count(), state.card_total]
			tip.text = "BLOCK_CUBE_TAKE"
		else:
			objective.text = "BLOCK_REACH"
			tip.text = "BLOCK_CUBE_GOAL"
	else:
		objective.text = "BLOCK_REACH"
		tip.text = "BLOCK_JUMP"

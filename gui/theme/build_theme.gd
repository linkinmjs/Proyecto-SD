extends SceneTree
## Regenerates `gui/theme/main_theme.tres` from `UIPalette` and `ThemeBuilder`:
##
##   godot --headless --path . --script res://gui/theme/build_theme.gd


const PATH := "res://gui/theme/main_theme.tres"


func _init() -> void:
	var builder := load("res://gui/theme/theme_builder.gd")
	var err := ResourceSaver.save(builder.build(), PATH)
	if err == OK:
		print("Theme saved to ", PATH)
	else:
		push_error("Could not save %s (error %d)" % [PATH, err])
	quit(err)

class_name ScreenHeader
extends VBoxContainer
## Title of a menu screen, with an optional line below. Every screen starts with one, at the
## same corner and with the same height, so going from one to another moves neither the title
## nor the start of the content.


const HEIGHT := 128.0

## Translation keys
@export var title := ""
@export var subtitle := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, HEIGHT)
	add_theme_constant_override(&"separation", 0)
	var title_label := Label.new()
	title_label.theme_type_variation = &"TitleLabel"
	title_label.text = title
	add_child(title_label)
	if not subtitle.is_empty():
		var subtitle_label := Label.new()
		subtitle_label.theme_type_variation = &"CaptionLabel"
		subtitle_label.text = subtitle
		add_child(subtitle_label)


## The line the cursor points at while nothing is selected.
func get_title_label() -> Label:
	return get_child(0) as Label

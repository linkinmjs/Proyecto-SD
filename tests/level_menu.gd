# Selector de niveles: el catálogo encuentra solo los niveles (una escena con el nombre de su
# carpeta), los ordena y les pone nombre; «Jugar» abre el selector, que tiene un botón por nivel,
# arranca en el último jugado, vuelve al menú principal y abre el nivel elegido.
# Correr con: tests/run_headless.sh tests/level_menu.gd (ver tests/README.md). Crea niveles de prueba
# en levels/: correrla siempre con el runner, que trabaja sobre una copia.
extends Node

const MAIN_MENU := preload("res://gui/main_menu.tscn")
const LEVEL_MENU_PATH := "res://gui/level_menu.tscn"
## Un nivel que arma la prueba y una carpeta con una escena que no se llama como ella
const FAKE_LEVEL := "prueba_selector"
const NOT_A_LEVEL := "prueba_no_nivel"

var fails := 0


func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c:
		fails += 1


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func save_scene(path: String) -> void:
	var _discard := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var root := Node3D.new()
	var packed := PackedScene.new()
	_discard = packed.pack(root)
	root.free()
	_discard = ResourceSaver.save(packed, path)


func remove_fake_folders() -> void:
	for folder: String in [FAKE_LEVEL, NOT_A_LEVEL]:
		var dir := LevelCatalog.LEVELS_DIR + folder
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for file in DirAccess.get_files_at(dir):
			var _discard := DirAccess.remove_absolute(dir + "/" + file)
		var _discard := DirAccess.remove_absolute(dir)


## El selector abierto dentro del menú principal, o null.
func find_level_menu(main: Node) -> MenuScreen:
	for child in main.get_children():
		if child.scene_file_path == LEVEL_MENU_PATH and not child.is_queued_for_deletion():
			return child as MenuScreen
	return null


func open_level_menu(main: Node) -> MenuScreen:
	(main.get_node("%ButtonPlay") as Button).pressed.emit()
	await wait(0.3)
	return find_level_menu(main)


func level_button(menu: MenuScreen, id: String) -> Button:
	return menu.call(&"get_level_button", id) as Button


func focused() -> Control:
	return get_viewport().gui_get_focus_owner()


func _ready() -> void:
	# Un paso que espera algo que no llega no deja el proceso colgado
	var _discard := get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("RESULTADO level_menu: FALLA (se quedó esperando)")
		remove_fake_folders()
		get_tree().quit(fails + 1))
	remove_fake_folders()
	save_scene("%s%s/%s.tscn" % [LevelCatalog.LEVELS_DIR, FAKE_LEVEL, FAKE_LEVEL])
	save_scene("%s%s/otra_escena.tscn" % [LevelCatalog.LEVELS_DIR, NOT_A_LEVEL])
	await wait(0.5)

	print("== 1. Qué niveles encuentra el catálogo")
	var ids := LevelCatalog.get_ids()
	print("  ids: %s" % ", ".join(ids))
	check(ids.has("level_1") and ids.has("sandbox"), "están level_1 y el sandbox")
	check(ids.has(FAKE_LEVEL), "un nivel nuevo aparece solo, sin registrarlo")
	for folder: String in ["template", "blocks", "props", "skies", NOT_A_LEVEL]:
		check(not ids.has(folder), "deja afuera %s/" % folder)
	check(not ids.is_empty() and ids[ids.size() - 1] == "sandbox", "el sandbox va al final")
	check(LevelCatalog.get_scene_path("level_1") == "res://levels/level_1/level_1.tscn",
			"la escena de level_1 es levels/level_1/level_1.tscn")
	var all_exist := true
	for id in ids:
		all_exist = all_exist and ResourceLoader.exists(LevelCatalog.get_scene_path(id))
	check(all_exist, "cada id tiene su escena")
	check(LevelCatalog.is_unlocked("level_1") and LevelCatalog.is_unlocked("sandbox"),
			"hoy están todos destrabados")

	print("== 2. Orden natural")
	var sorted := LevelCatalog.sort_ids(PackedStringArray(["sandbox", "level_10", "puerto",
			"level_2", "Azotea", "level_1"]))
	check(sorted == PackedStringArray(["Azotea", "level_1", "level_2", "level_10", "puerto",
			"sandbox"]), "level_2 antes que level_10 y el sandbox al final (%s)" % ", ".join(sorted))
	sorted = LevelCatalog.sort_ids(PackedStringArray(["b", "sandbox", "a"]))
	check(sorted == PackedStringArray(["a", "b", "sandbox"]),
			"el sandbox al final aunque no venga último (%s)" % ", ".join(sorted))

	print("== 3. Títulos")
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("es")
	check(LevelCatalog.get_title("sandbox") == "Sandbox", "el de su clave, si tiene")
	check(LevelCatalog.get_title("level_12") == "Nivel 12", "un nivel numerado, en español: «%s»"
			% LevelCatalog.get_title("level_12"))
	TranslationServer.set_locale("en")
	check(LevelCatalog.get_title("level_12") == "Level 12", "y en inglés: «%s»"
			% LevelCatalog.get_title("level_12"))
	check(LevelCatalog.get_title("azotea_norte") == "Azotea norte",
			"sin traducción, el nombre de la carpeta: «%s»" % LevelCatalog.get_title("azotea_norte"))
	check(LevelCatalog.get_title("bajo-el__puente") == "Bajo el puente",
			"guiones y dobles guiones bajos: «%s»" % LevelCatalog.get_title("bajo-el__puente"))
	TranslationServer.set_locale(locale)

	print("== 4. «Jugar» abre el selector")
	# El probe no pasa por el arranque: que el menú no cargue los ajustes ni muestre avisos
	Global.startup = false
	UI.set_input_kind(UI.InputKind.KEYBOARD)
	LevelCatalog.last_played = ""
	var main := MAIN_MENU.instantiate()
	get_tree().root.add_child(main)
	await wait(0.3)
	var play := main.get_node("%ButtonPlay") as Button
	var column := main.get_node("%MenuColumn") as Control
	check(play.text == "MENU_PLAY", "el botón es «Jugar»")
	check(focused() == play, "el menú principal arranca en «Jugar»")
	var menu := await open_level_menu(main)
	check(menu != null, "abre el selector")
	if menu == null:
		finish()
		return
	check(not column.visible, "el menú principal se esconde mientras")

	print("== 5. Un botón por nivel")
	var list := menu.get_node("%LevelList") as Container
	var scroll := menu.get_node("%Scroll") as ScrollContainer
	check(list.get_child_count() == ids.size(), "%d botones para %d niveles"
			% [list.get_child_count(), ids.size()])
	var same := list.get_child_count() == ids.size()
	for i in mini(list.get_child_count(), ids.size()):
		var button := list.get_child(i) as Button
		same = same and button != null and button == level_button(menu, ids[i]) \
				and button.text == LevelCatalog.get_title(ids[i]) \
				and button.theme_type_variation == &"MenuItemButton" and not button.disabled
	check(same, "en el orden del catálogo, con su título y como MenuItemButton")
	check(scroll.is_ancestor_of(list) and scroll.follow_focus, "la lista hace scroll y sigue al foco")

	print("== 6. El foco inicial")
	check(focused() == list.get_child(0), "sin nivel jugado, arranca en el primero")
	var preview := menu.get_node("Preview") as ChapterPreview
	check(preview.visible and preview.selected == "chapter_1", "foto inicial del patio")
	level_button(menu, "sandbox").grab_focus()
	check(preview.selected == "sandbox", "la ficha sigue al foco")
	level_button(menu, "chapter_3").mouse_entered.emit()
	check(preview.selected == "chapter_3", "la ficha sigue al mouse")
	var lang := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	await wait(0.1)
	check(level_button(menu, "level_1").text == "04   The neighborhood", "cambiar el idioma cambia los títulos")
	TranslationServer.set_locale(lang)
	await wait(0.1)
	LevelCatalog.last_played = FAKE_LEVEL
	(menu.get_node("%ButtonBack") as Button).pressed.emit()
	await wait(0.4)
	menu = await open_level_menu(main)
	check(menu != null and focused() == level_button(menu, FAKE_LEVEL),
			"vuelve a abrir en el último jugado (%s)" % (str(focused().get_path()) if focused() else "nada"))

	if menu:
		check(not menu.get_node("Preview").visible, "sin ficha para un nivel nuevo sin foto")
	print("== 7. «Volver» regresa al menú principal")
	if menu:
		(menu.get_node("%ButtonBack") as Button).pressed.emit()
	await wait(0.4)
	check(find_level_menu(main) == null, "el selector se cierra")
	check(column.visible and focused() == play, "el menú principal vuelve, con el foco en «Jugar»")

	print("== 8. Elegir un nivel")
	LevelCatalog.last_played = ""
	menu = await open_level_menu(main)
	check(menu != null and not SceneTransition.is_busy(), "antes de elegir no hay transición")
	if menu:
		level_button(menu, "level_1").pressed.emit()
	await wait(0.1)
	# Sin ventana la carga espera un cuadro dibujado y no termina: alcanza con que arranque
	check(SceneTransition.is_busy(), "arranca la transición")
	check(LevelCatalog.last_played == "level_1", "queda como el último jugado")
	finish()


func finish() -> void:
	remove_fake_folders()
	print("RESULTADO level_menu: %s (%d fallas)" % ["OK" if fails == 0 else "FALLA", fails])
	get_tree().quit(fails)

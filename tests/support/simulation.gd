extends Node
## Los pasos simulados pueden ir mucho más rápido que el mezclador de audio.
## Dejar que retire las voces del nivel antes de cerrar el proceso.
func finish_simulation(failures: int) -> void:
	var tree := get_tree()
	tree.unload_current_scene()
	for frame in 30:
		OS.delay_msec(10)
		await tree.process_frame
	tree.quit(failures)

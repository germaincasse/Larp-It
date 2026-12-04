extends "res://tests/test_case.gd"
## Chaque .gd et .tscn du projet se charge (erreur de syntaxe, ressource manquante, script
## casse). Exclus : addons/ et roblox/ (code tiers ou hors jeu), et les dossiers caches.

const SKIPPED_DIRS: PackedStringArray = ["addons", "roblox"]


func _collect(dir: String, extension: String, into: PackedStringArray) -> void:
	for sub in DirAccess.get_directories_at(dir):
		if sub.begins_with(".") or (dir == "res://" and sub in SKIPPED_DIRS):
			continue
		_collect(dir.path_join(sub), extension, into)
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(extension):
			into.append(dir.path_join(file))


func test_all_scripts_load() -> void:
	var paths := PackedStringArray()
	_collect("res://", ".gd", paths)
	ok(paths.size() > 100, "seulement %d scripts trouves : le parcours est casse ?" % paths.size())
	for path in paths:
		var script := load(path) as GDScript
		ok(script != null and script.can_instantiate(), "%s : ne se charge pas (voir les erreurs au-dessus)" % path)


func test_all_scenes_load() -> void:
	var paths := PackedStringArray()
	_collect("res://", ".tscn", paths)
	ok(paths.size() > 50, "seulement %d scenes trouvees : le parcours est casse ?" % paths.size())
	for path in paths:
		var scene := load(path) as PackedScene
		ok(scene != null and scene.can_instantiate(), "%s : ne se charge pas (voir les erreurs au-dessus)" % path)


func test_main_scene_and_autoloads_exist() -> void:
	ok(ResourceLoader.exists(ProjectSettings.get_setting("application/run/main_scene")), "scene principale introuvable")
	for setting in ProjectSettings.get_property_list():
		var name: String = setting["name"]
		if name.begins_with("autoload/"):
			var path: String = str(ProjectSettings.get_setting(name)).trim_prefix("*")
			ok(ResourceLoader.exists(path), "autoload %s : %s introuvable" % [name.get_slice("/", 1), path])

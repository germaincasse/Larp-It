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


## L'ecran de chargement est dans main.tscn : si elle depend d'un ecran du jeu, il se charge avant
## et la fenetre reste vide pendant ce temps.
func test_main_scene_does_not_wait_for_the_screens() -> void:
	var path := "res://scenes/main/main.tscn"
	var main := (load(path) as PackedScene).instantiate()
	for property: String in ["menu_scene", "cdi_scene", "stage_scene"]:
		var screen: String = main.get(property)
		ok(ResourceLoader.exists(screen, "PackedScene"), "%s : %s introuvable" % [property, screen])
		for dependency in ResourceLoader.get_dependencies(path):
			ok(not dependency.ends_with(screen), "main.tscn charge %s avant l'ecran de chargement" % screen)
	main.free()


## Godot 4.8 reenregistre tout le projet a la mise a jour : un noeud ajoute a l'interieur d'une
## instance sans [editable path] y est supprime sans un mot (le menu ne s'ouvrait plus).
func test_scenes_survive_an_editor_save() -> void:
	var node_line := RegEx.create_from_string("(?m)^\\[node name=\"([^\"]+)\"(.*)\\]$")
	var parent_of := RegEx.create_from_string(" parent=\"([^\"]*)\"")
	var paths := PackedStringArray()
	_collect("res://", ".tscn", paths)
	for path in paths:
		var text := FileAccess.get_file_as_string(path)
		var instances := PackedStringArray()
		for node in node_line.search_all(text):
			var found := parent_of.search(node.get_string(2))
			if found == null:
				continue  # la racine
			var parent := found.get_string(1)
			for instance in instances:
				if parent.begins_with(instance + "/"):
					ok(text.contains("[editable path=\"%s\"]" % instance),
						"%s : %s est dans l'instance %s, sans [editable path]" % [path, node.get_string(1), instance])
			if " instance=" in node.get_string(2):
				instances.append(node.get_string(1) if parent == "." else parent.path_join(node.get_string(1)))


## L'editeur 4.8 vide la valeur enregistree d'un `@export var x: PackedStringArray = []` : il faut
## ecrire PackedStringArray() (le filtre web et les images du captcha s'etaient vides).
func test_packed_array_exports_survive_an_editor_save() -> void:
	var literal := RegEx.create_from_string("(?m)^@export.*: *Packed\\w+Array *= *\\[")
	var paths := PackedStringArray()
	_collect("res://", ".gd", paths)
	for path in paths:
		var bad := literal.search(FileAccess.get_file_as_string(path))
		ok(bad == null, "%s : %s" % [path, bad.get_string() if bad else ""])


## Le meme reenregistrement ajoutait `anchors_preset` aux poignees des fenetres, ce qui remettait
## leurs marges a zero : plus moyen d'agrandir une fenetre par ses bords.
func test_windows_keep_their_resize_handles() -> void:
	var paths := PackedStringArray()
	_collect("res://scenes", ".tscn", paths)
	for path in paths:
		ok(not FileAccess.get_file_as_string(path).contains("ResizeHandles\" parent_id_path"),
			"%s : poignees de fenetre modifiees, retirer ces noeuds" % path)


## Une icone passee en compression 3D (l'editeur le fait seul quand un objet 3D s'en sert) bave.
func test_icons_stay_lossless() -> void:
	var paths := PackedStringArray()
	_collect("res://assets/icons/lucide", ".import", paths)  # celles de l'interface
	ok(not paths.is_empty(), "aucune icone trouvee")
	for path in paths:
		ok(not FileAccess.get_file_as_string(path).contains("compress/mode=2"), "%s : compression 3D" % path)

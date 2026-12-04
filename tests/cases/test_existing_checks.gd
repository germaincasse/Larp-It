extends "res://tests/test_case.gd"
## Rejoue les verifications deja presentes dans tools/check_*.gd / .tscn, chacune dans son
## propre Godot (elles s'arretent par quit() ou par assert). Une verification qui a un .tscn
## est lancee comme scene, les autres comme script.

const TIMEOUT_NOTE := "tools/%s : pas de ligne OK dans la sortie"


func test_tools_checks_pass() -> void:
	var names := {}
	for file in DirAccess.get_files_at("res://tools"):
		if file.begins_with("check_") and (file.ends_with(".gd") or file.ends_with(".tscn")):
			names[file.get_basename()] = names.get(file.get_basename(), []) + [file.get_extension()]
	ok(names.size() >= 5, "verifications tools/check_* introuvables")
	var keys := names.keys()
	keys.sort()
	for check in keys:
		var args := PackedStringArray(["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://")])
		if "tscn" in names[check]:
			args.append("res://tools/%s.tscn" % check)
		else:
			args.append_array(["-s", "res://tools/%s.gd" % check])
		var output := []
		var code := OS.execute(OS.get_executable_path(), args, output, true)
		var text := "\n".join(output)
		ok(code == 0, "tools/%s : code de sortie %d" % [check, code])
		ok(not "Assertion failed" in text, "tools/%s : assertion en echec\n%s" % [check, text.right(600)])
		ok(": OK" in text or " : OK" in text, TIMEOUT_NOTE % check)

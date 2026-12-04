extends "res://tests/test_case.gd"
## locale/ui.csv et locale/hacks.csv : forme, cellules, formats, et import a jour.

const Helpers := preload("res://tests/helpers.gd")


func _csvs() -> PackedStringArray:
	return PackedStringArray([Helpers.UI_CSV, Helpers.HACKS_CSV])


func _languages() -> PackedStringArray:
	# Profile.LANGUAGES : "en" (colonne keys) puis les 9 colonnes de traduction.
	return autoload("Profile").LANGUAGES


func _short(text: String) -> String:
	return text.left(40).replace("\n", " ")


func test_header_matches_profile_languages() -> void:
	var langs = _languages()
	for path in _csvs():
		var rows = Helpers.read_csv(path)
		if not ok(rows.size() > 1, "%s vide ou illisible" % path):
			continue
		eq(rows[0].size(), langs.size(), "%s : nombre de colonnes de l'en-tete" % path)
		eq(rows[0][0], "keys", "%s : premiere colonne" % path)
		for i in range(1, mini(rows[0].size(), langs.size())):
			eq(rows[0][i], langs[i], "%s : colonne %d" % [path, i])


func test_every_row_has_all_cells_filled() -> void:
	for path in _csvs():
		var rows = Helpers.read_csv(path)
		var expected: int = rows[0].size()
		var seen := {}
		for i in range(1, rows.size()):
			var row: PackedStringArray = rows[i]
			var label := "%s ligne %d (%s)" % [path.get_file(), i + 1, _short(row[0])]
			if not ok(row.size() == expected, "%s : %d cellules au lieu de %d" % [label, row.size(), expected]):
				continue
			ok(not row[0].strip_edges().is_empty(), "%s : cle vide" % label)
			ok(not seen.has(row[0]), "%s : cle en double (deja ligne %s)" % [label, seen.get(row[0])])
			seen[row[0]] = i + 1
			for c in range(1, row.size()):
				ok(not row[c].strip_edges().is_empty(), "%s : cellule vide, colonne %s" % [label, rows[0][c]])


func test_format_specifiers_match_the_key() -> void:
	for path in _csvs():
		var rows = Helpers.read_csv(path)
		for i in range(1, rows.size()):
			var row: PackedStringArray = rows[i]
			var wanted: PackedStringArray = Helpers.format_specifiers(row[0])
			for c in range(1, row.size()):
				var got: PackedStringArray = Helpers.format_specifiers(row[c])
				ok(got == wanted, "%s ligne %d [%s] (%s) : la traduction a %s, la cle a %s" % [
					path.get_file(), i + 1, rows[0][c], _short(row[0]), got, wanted])


func test_translation_files_exist_and_are_registered() -> void:
	var registered: PackedStringArray = ProjectSettings.get_setting("internationalization/locale/translations")
	var langs = _languages()
	for lang in langs.slice(1):
		for base in ["ui", "hacks"]:
			var path := "res://locale/%s.%s.translation" % [base, lang]
			ok(FileAccess.file_exists(path), "%s absent (reimporter le projet)" % path)
			ok(path in registered, "%s absent de project.godot (locale/translations)" % path)


## Une cle presente dans ui.csv ET hacks.csv avec des traductions differentes : Godot ne
## garde que la premiere chargee, l'autre n'est jamais affichee.
func test_no_conflicting_key_between_csvs() -> void:
	var ui = Helpers.index_by_key(Helpers.read_csv(Helpers.UI_CSV))
	var hacks = Helpers.index_by_key(Helpers.read_csv(Helpers.HACKS_CSV))
	for key in hacks:
		if not ui.has(key):
			continue
		var same := true
		for c in range(1, mini(ui[key].size(), hacks[key].size())):
			if ui[key][c] != hacks[key][c]:
				same = false
		ok(same, "cle \"%s\" dans ui.csv ET hacks.csv avec des traductions differentes (une seule est utilisee)" % _short(key))


## Le .translation importe doit contenir le texte actuel du CSV : un CSV modifie sans
## reimport donne en jeu l'ancienne traduction.
func test_imported_translations_match_the_csv() -> void:
	var previous := TranslationServer.get_locale()
	var ui = Helpers.index_by_key(Helpers.read_csv(Helpers.UI_CSV))
	var hacks = Helpers.index_by_key(Helpers.read_csv(Helpers.HACKS_CSV))
	for path in _csvs():
		var rows = Helpers.read_csv(path)
		for c in range(1, rows[0].size()):
			var lang: String = rows[0][c]
			TranslationServer.set_locale(lang)
			var stale := 0
			var first := ""
			for i in range(1, rows.size()):
				if rows[i].size() <= c or (ui.has(rows[i][0]) and hacks.has(rows[i][0])):
					continue  # cle en double : voir test_no_conflicting_key_between_csvs
				if String(TranslationServer.translate(rows[i][0])) != rows[i][c]:
					stale += 1
					if first.is_empty():
						first = _short(rows[i][0])
			ok(stale == 0, "%s [%s] : %d messages importes differents du CSV (premier : %s), reimporter le projet" % [
				path.get_file(), lang, stale, first])
	TranslationServer.set_locale(previous)

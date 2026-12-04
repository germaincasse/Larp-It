extends RefCounted
## Fonctions partagees par les tests.

const UI_CSV := "res://locale/ui.csv"
const HACKS_CSV := "res://locale/hacks.csv"


## Toutes les lignes d'un CSV de traduction (cellules entre guillemets multilignes comprises,
## comme le fait l'import de Godot). La premiere est l'en-tete.
static func read_csv(path: String) -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return rows
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() == 1 and row[0].is_empty():
			continue  # ligne vide (fin de fichier)
		rows.append(row)
	return rows


## Cle -> ligne, pour chercher un texte source dans un CSV.
static func index_by_key(rows: Array[PackedStringArray]) -> Dictionary:
	var index := {}
	for i in range(1, rows.size()):
		index[rows[i][0]] = rows[i]
	return index


## Les specificateurs de format d'un texte, dans l'ordre ("%d", "%s", "%.1f"...). `%%` est ignore.
static func format_specifiers(text: String) -> PackedStringArray:
	var found := PackedStringArray()
	var regex := RegEx.create_from_string(r"%%|%[-+0#]*\d*(?:\.\d+)?[sdfxXoc]")
	for m in regex.search_all(text):
		if m.get_string() != "%%":
			found.append(m.get_string())
	return found


## Texte de la fonction `tutorial_pages` etc. : source GDScript d'un fichier du projet.
static func source_of(path: String) -> String:
	return FileAccess.get_file_as_string(path)

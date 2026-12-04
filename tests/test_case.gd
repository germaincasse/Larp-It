extends RefCounted
## Base d'un fichier de test : les methodes `test_*` sont lancees par run_tests.gd.
## Chaque verification (ok, eq, near...) compte comme une assertion ; un echec est range
## dans `failures` avec son message, sans arreter le test.

var failures: PackedStringArray = []
var assertions := 0


## Appele par le runner avant chaque test : (re)met a zero le compte du test.
func begin_test() -> void:
	failures = PackedStringArray()
	assertions = 0


func ok(condition: bool, message: String = "") -> bool:
	assertions += 1
	if not condition:
		failures.append(message if not message.is_empty() else "condition fausse")
	return condition


func eq(actual: Variant, expected: Variant, message: String = "") -> bool:
	assertions += 1
	if typeof(actual) == typeof(expected) and actual == expected:
		return true
	if (actual is int or actual is float) and (expected is int or expected is float) and is_equal_approx(float(actual), float(expected)):
		return true
	failures.append("%s : obtenu %s, attendu %s" % [message, var_to_str(actual), var_to_str(expected)])
	return false


func near(actual: float, expected: float, margin: float, message: String = "") -> bool:
	assertions += 1
	if absf(actual - expected) <= margin:
		return true
	failures.append("%s : obtenu %f, attendu %f +/- %f" % [message, actual, expected, margin])
	return false


func fail(message: String) -> void:
	assertions += 1
	failures.append(message)


## Autoload du jeu (Game, Net, Profile...) : le runner tourne en `--script`, ou le nom
## global peut ne pas etre resolu a la compilation d'un script de test.
func autoload(autoload_name: String) -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null(autoload_name)

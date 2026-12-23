extends "res://tests/test_case.gd"
## Code de salon (SteamService) : forme, saisie du joueur, resultat de la recherche.

const Service := preload("res://autoloads/steam_service.gd")


class StubSteam:
	extends RefCounted
	func getLobbyData(id: int, key: String) -> String:
		return "ABC234" if id == 7 and key == "code" else ""


func test_made_codes_are_accepted_as_typed() -> void:
	for i in 50:
		var code: String = Service.make_code()
		eq(Service.clean_code(" %s-%s " % [code.left(3).to_lower(), code.right(3)]), code, "code retape")


func test_impossible_codes_are_refused() -> void:
	for text in ["", "ABC23", "ABC2345", "ABC10O", "ABC23!"]:
		eq(Service.clean_code(text), "", "refuse \"%s\"" % text)


func test_search_only_finds_the_exact_code() -> void:
	var service = Service.new()
	service._steam = StubSteam.new()
	var found: Array[int] = []
	service.lobby_search_done.connect(func(id: int) -> void: found.append(id))
	service._search_code = "ABC234"
	service._on_lobby_match_list([3, 7])
	service._search_code = "ZZZ999"
	service._on_lobby_match_list([3, 7])
	eq(found, [7, 0] as Array[int], "salon trouve, puis aucun")
	service.free()

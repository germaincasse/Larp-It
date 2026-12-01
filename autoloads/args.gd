extends Node
## Arguments de ligne de commande des outils de dev (bots, partie locale, tests).
## Branche de release (Steam) : jamais lus, has() est toujours faux. La version complete
## est dans la branche main.


func has(_key: String) -> bool:
	return false


func get_str(_key: String, default: String = "") -> String:
	return default


func get_int(_key: String, default: int = 0) -> int:
	return default

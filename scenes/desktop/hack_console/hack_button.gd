class_name HackButton
extends Button
## Un hack dans la console du larpeur : un clic le lance sur la cible choisie. Affiche son temps
## de recharge.

signal hack_pressed(definition: HackDef)

var definition: HackDef
## La cible choisie subit deja un hack, ou il n'y en a pas (mis a jour par la console).
var target_busy := false
## La cible choisie est assise a son PC (mis a jour par la console) : les hacks
## HackDef.requires_standing ne peuvent pas partir.
var target_seated := true


func _ready() -> void:
	pressed.connect(func() -> void: hack_pressed.emit(definition))


func set_hack(hack: HackDef) -> void:
	definition = hack
	tooltip_text = tr(hack.description)
	if hack.icon != null:
		icon = hack.icon
	_refresh()


func _process(_delta: float) -> void:
	if definition != null:
		_refresh()


func _refresh() -> void:
	var left := Game.hack_cooldown_left(definition.id)
	disabled = left > 0.0 or target_busy or (definition.requires_standing and target_seated)
	var hack_name := tr(definition.display_name)
	text = hack_name if left <= 0.0 else "%s (%d s)" % [hack_name, ceili(left)]

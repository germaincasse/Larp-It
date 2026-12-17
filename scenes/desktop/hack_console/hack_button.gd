class_name HackButton
extends Button
## Un hack dans la console du larpeur. Un clic le copie sur sa cle USB (Game.load_usb) : le
## bouton reste enfonce tant que la cle le porte. Affiche son temps de recharge.

signal hack_pressed(definition: HackDef)

var definition: HackDef


func _ready() -> void:
	toggle_mode = true  # enfonce : le hack est sur la cle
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
	disabled = left > 0.0
	set_pressed_no_signal(Game.usb_hack == definition.id)
	var hack_name := tr(definition.display_name)
	text = hack_name if left <= 0.0 else "%s (%d s)" % [hack_name, ceili(left)]

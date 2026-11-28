class_name SettingsWindow
extends OsWindow
## Fenetre des parametres du joueur : langue (menu deroulant), volume de la musique et
## des sons, vitesse du regard a la souris, plein ecran, chat vocal.
## Chaque reglage est applique et enregistre tout de suite (voir Profile) : pas de bouton
## de validation. La scene peut etre posee dans n'importe quel ecran.

## Le joueur a choisi une autre langue : les textes ecrits par code sont a refaire.
signal language_changed

## Nom de chaque langue, ecrit dans cette langue (jamais traduit).
const LANGUAGE_NAMES: Dictionary = {
	"en": "English", "fr": "Français", "zh_CN": "简体中文", "ru": "Русский", "es": "Español",
	"pt_BR": "Português (Brasil)", "de": "Deutsch", "ja": "日本語", "pl": "Polski", "ko": "한국어",
}

@onready var _language: OptionButton = %LanguageOption
@onready var _music: HSlider = %MusicSlider
@onready var _sounds: HSlider = %SoundsSlider
@onready var _mouse: HSlider = %MouseSlider
@onready var _fullscreen: CheckButton = %FullscreenCheck
@onready var _voice: CheckButton = %VoiceCheck


func _ready() -> void:
	super()
	for code in Profile.LANGUAGES:
		_language.add_item(str(LANGUAGE_NAMES.get(code, code)))
	_language.select(maxi(Profile.LANGUAGES.find(Profile.language), 0))
	_music.value = Profile.music_volume
	_sounds.value = Profile.sfx_volume
	_mouse.value = Profile.mouse_sensitivity
	_fullscreen.button_pressed = Profile.fullscreen
	_voice.button_pressed = Profile.voice_enabled
	_language.item_selected.connect(_on_language_selected)
	_music.value_changed.connect(Profile.set_music_volume)
	_sounds.value_changed.connect(Profile.set_sfx_volume)
	# Un petit son en relachant le curseur, pour entendre le volume choisi.
	_sounds.drag_ended.connect(func(_changed: bool) -> void: Sfx.play("ui_click"))
	_mouse.value_changed.connect(Profile.set_mouse_sensitivity)
	_fullscreen.toggled.connect(Profile.set_fullscreen)
	_voice.toggled.connect(Profile.set_voice_enabled)


func _on_language_selected(index: int) -> void:
	Sfx.play("ui_click")
	Profile.set_language(Profile.LANGUAGES[index])
	language_changed.emit()

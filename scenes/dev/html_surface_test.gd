extends Control
## Prototype : le navigateur integre de Steam (ISteamHTMLSurface, via GodotSteam) affiche
## dans le jeu, pour decider s'il peut remplacer le navigateur cache (HiddenBrowser) qui
## relit les pages puis les reaffiche a la sauce du jeu.
##
## Steam fait tourner un vrai Chromium (steamwebhelper) hors ecran et nous envoie l'image
## de la page (signal html_needs_paint, deja en RGBA) : on la pose dans un TextureRect, un shader
## force l'alpha. Souris, molette et clavier sont renvoyes a Steam.
##
## Lancement (avec une fenetre, Steam ne s'initialise pas en headless) :
##   godot --path . res://scenes/dev/html_surface_test.tscn -- [options]
## Options :
##   --html-interactive     pas de tournee automatique, on navigue a la main
##   --html-urls=a,b,c      pages de la tournee (defaut : DEFAULT_URLS)
##   --html-skip-extras     tournee seule, sans les tests clavier, JS, 2e navigateur, 4K
##   --html-google-cookie   pose le cookie de refus de Google avant (evite le mur de cookies)
##   --html-shots=DOSSIER   ou ranger les captures (defaut : user://html_surface_shots)
## Tout le journal sort aussi sur la console avec le prefixe [HTML].

const DEFAULT_URLS: PackedStringArray = [
	"https://www.google.com/search?q=chupacabra",
	"https://en.wikipedia.org/wiki/Chupacabra",
]
## Temps maximal d'attente de la fin de chargement d'une page, en secondes.
const PAGE_TIMEOUT := 15.0
## Temps laisse aux scripts et images apres la fin du chargement, avant la capture.
const SETTLE_TIME := 2.0
## Garde-fou : la scene se ferme toute seule au bout de ce temps en tournee automatique.
const SAFETY_QUIT := 300.0

## Codes de touches virtuelles Windows attendus par keyDown (Steam veut le code natif).
const _VK := {
	KEY_BACKSPACE: 0x08, KEY_TAB: 0x09, KEY_ENTER: 0x0D, KEY_KP_ENTER: 0x0D,
	KEY_SHIFT: 0x10, KEY_CTRL: 0x11, KEY_ALT: 0x12, KEY_ESCAPE: 0x1B, KEY_SPACE: 0x20,
	KEY_PAGEUP: 0x21, KEY_PAGEDOWN: 0x22, KEY_END: 0x23, KEY_HOME: 0x24,
	KEY_LEFT: 0x25, KEY_UP: 0x26, KEY_RIGHT: 0x27, KEY_DOWN: 0x28, KEY_DELETE: 0x2E,
}
const _MOD_ALT := 1
const _MOD_CTRL := 2
const _MOD_SHIFT := 4

## Sonde lancee dans la page : ExecuteJavascript ne renvoie rien, alors la page nous
## repond par un alert(), que Steam remonte (html_js_alert). C'est le seul canal retour.
const _PROBE_JS := """(function(){
var t=document.body?document.body.innerText:'';var low=t.toLowerCase();var f=[];
if(/unusual traffic|not a robot|recaptcha|captcha/.test(low))f.push('captcha');
if(/just a moment|checking your browser|verify you are human/.test(low))f.push('challenge');
var big=0;document.querySelectorAll('body *').forEach(function(e){var s=getComputedStyle(e);
if((s.position=='fixed'||s.position=='sticky')&&e.offsetWidth*e.offsetHeight>innerWidth*innerHeight*0.2)big++;});
if(big>0)f.push('overlay'+big);
var ifr=document.querySelectorAll('iframe').length;
alert('PROBE|'+t.length+'|'+f.join(',')+'|ifr'+ifr+'|'+document.title.substring(0,60)+'|'+navigator.userAgent);})();"""

## Faux hacks de page, faits en JavaScript dans la vraie page : textes a l'envers
## (hack Langue) puis blocs qui tombent de travers (hack Gravite).
const _HACK_JS := """(function(){
var w=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT);var n;
while(n=w.nextNode()){n.nodeValue=n.nodeValue.replace(/[A-Za-z]{2,}/g,function(m){return m.split('').reverse().join('');});}
var els=[...document.querySelectorAll('p,h1,h2,h3,img,li,table,figure')].filter(function(e){var r=e.getBoundingClientRect();return r.height>0&&r.bottom>0&&r.top<innerHeight;});
els.forEach(function(e,i){if(i>60)return;e.style.transition='transform 1.1s cubic-bezier(.5,0,1,1) '+(Math.random()*0.5)+'s';
e.style.transform='translateY('+(innerHeight*0.55+Math.random()*250)+'px) rotate('+(Math.random()*44-22)+'deg)';});
})();"""

@onready var _page: TextureRect = %Page
@onready var _address: LineEdit = %Address
@onready var _stats: Label = %Stats
@onready var _log_label: Label = %Log
@onready var _back: Button = %Back
@onready var _forward: Button = %Forward
@onready var _reload: Button = %Reload

var _steam: Object = null
var _handle := 0
## Navigateurs crees en plus (test "plusieurs navigateurs") : poignee -> nombre d'images recues.
var _extra_paints: Dictionary = {}
var _pending_extra := 0
var _image: Image = null
var _texture: ImageTexture = null
var _shots_dir := ""
var _shot_index := 0
var _log_lines: PackedStringArray = []

var _create_usec := 0
var _load_start_usec := 0
var _first_paint_usec := 0
var _finished_usec := 0
var _load_finished := false
var _last_probe := ""
var _probe_received := false
var _paint_keys_logged := false
var _scroll_logged := false

## Statistiques de rendu, remises a zero chaque seconde.
var _paints := 0
var _paint_cost_usec := 0
var _paint_bytes := 0
var _stat_clock := 0.0
var _paint_fps := 0
var _paint_ms := 0.0
## Moyennes sur toute la tournee.
var _total_paints := 0
var _total_paint_usec := 0
var _results: Array[Dictionary] = []


func _ready() -> void:
	_shots_dir = ProjectSettings.globalize_path(Args.get_str("html-shots", "user://html_surface_shots"))
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	_page.gui_input.connect(_on_page_input)
	_page.resized.connect(_on_page_resized)
	_address.text_submitted.connect(_on_address_submitted)
	_back.pressed.connect(func() -> void: _call("goBack", [_handle]))
	_forward.pressed.connect(func() -> void: _call("goForward", [_handle]))
	_reload.pressed.connect(func() -> void: _call("reload", [_handle]))
	await get_tree().process_frame
	if not SteamService.available:
		_log("Steam indisponible (pas lance, ou --no-steam) : rien a tester.")
		await get_tree().create_timer(3.0, true, true).timeout
		get_tree().quit()
		return
	_steam = Engine.get_singleton("Steam")
	_log("Steam pret, App ID %d, compte %s" % [SteamService.APP_ID, SteamService.persona_name])
	if not Args.has("html-interactive"):
		_log("Memoire steamwebhelper avant : %s" % _webhelper_usage())
		get_tree().create_timer(SAFETY_QUIT, true, true).timeout.connect(_quit)
	_connect_signals()
	var t := Time.get_ticks_usec()
	var ok: bool = _steam.htmlInit()
	_log("htmlInit -> %s en %.1f ms" % [ok, (Time.get_ticks_usec() - t) / 1000.0])
	if not ok:
		_log("htmlInit a echoue.")
		return
	_create_usec = Time.get_ticks_usec()
	_steam.createBrowser("", "")
	var ready_ok := await _wait_for(func() -> bool: return _handle != 0, 10.0)
	if not ready_ok:
		_log("html_browser_ready jamais recu en 10 s.")
		_quit()
		return
	_log("Navigateur pret (poignee %d) en %.0f ms" % [_handle, _ms_since(_create_usec)])
	if Args.has("html-google-cookie"):
		# Cookie de choix "Tout refuser" de Google : sans lui, le mur de consentement couvre
		# chaque recherche en Europe. Valeur relevee sur un vrai refus, valable un an.
		var expires := int(Time.get_unix_time_from_system()) + 365 * 86400
		_steam.setCookie(".google.com", "SOCS", "CAESEwgDEgk0ODE3Nzk3MjQaAmVuIAEaBgiA_LyaBg",
				"/", expires, true, false)
		_log("Cookie SOCS de Google pose avant la tournee")
	_on_page_resized()
	if Args.has("html-interactive"):
		_steam.setKeyFocus(true, _handle)
		_go(DEFAULT_URLS[0])
		return
	await _run_tour()
	_quit()


func _exit_tree() -> void:
	if _steam == null:
		return
	if _handle != 0:
		_steam.removeBrowser(_handle)
	_steam.htmlShutdown()


func _process(delta: float) -> void:
	_stat_clock += delta
	if _stat_clock < 1.0:
		return
	_paint_fps = _paints
	_paint_ms = (_paint_cost_usec / 1000.0 / _paints) if _paints > 0 else 0.0
	var size_text := "%dx%d" % [_image.get_width(), _image.get_height()] if _image else "-"
	_stats.text = "page %s | images/s %d | maj %.2f ms | %.1f Mo/s | jeu %d fps | mem %.0f Mo" % [
		size_text, _paint_fps, _paint_ms, _paint_bytes / 1048576.0,
		Engine.get_frames_per_second(), OS.get_static_memory_usage() / 1048576.0]
	_paints = 0
	_paint_cost_usec = 0
	_paint_bytes = 0
	_stat_clock = 0.0


# --- Tournee automatique ----------------------------------------------------------

func _run_tour() -> void:
	var urls := DEFAULT_URLS
	if Args.has("html-urls"):
		urls = Args.get_str("html-urls").split(",", false)
	var first := true
	for url in urls:
		await _visit(url, first)
		first = false
	if not Args.has("html-skip-extras"):
		await _test_keyboard()
		await _test_wheel_and_hack()
		await _test_second_browser()
		await _test_big_size()
	_log("--- Bilan ---")
	for r in _results:
		_log("%s : premier rendu %s ms, charge %s ms, texte %s, %s" % [
			r.url, r.first_paint, r.load, r.text_len, r.flags])
	if _total_paints > 0:
		_log("Images recues %d, mise a jour moyenne %.2f ms" % [
			_total_paints, _total_paint_usec / 1000.0 / _total_paints])
	_log("Memoire steamwebhelper apres : %s" % _webhelper_usage())
	_log("Memoire statique Godot : %.0f Mo" % (OS.get_static_memory_usage() / 1048576.0))


## Charge une page, attend sa fin, la sonde puis la capture.
func _visit(url: String, show_agent: bool) -> void:
	_go(url)
	var loaded := await _wait_for(func() -> bool: return _load_finished, PAGE_TIMEOUT)
	var load_ms := _finished_usec - _load_start_usec if loaded else -1
	var paint_ms := _first_paint_usec - _load_start_usec if _first_paint_usec > 0 else -1
	await _sleep(SETTLE_TIME)
	var probe := await _probe()
	var parts := probe.split("|")
	var text_len := parts[1] if parts.size() > 1 else "?"
	var flags := parts[2] if parts.size() > 2 else "?"
	if parts.size() > 3:
		flags += " " + parts[3]
	if show_agent and parts.size() > 5:
		_log("User-Agent : %s" % parts[5])
	var shot := await _capture(url.get_slice("/", 2))
	_results.append({
		"url": url, "first_paint": paint_ms / 1000 if paint_ms >= 0 else -1,
		"load": load_ms / 1000 if load_ms >= 0 else -1, "text_len": text_len,
		"flags": flags if loaded else "PAS FINI en %d s" % int(PAGE_TIMEOUT), "shot": shot,
	})


## Souris et clavier : la page d'accueil de Google. Un clic sur "Tout refuser" si le mur de
## cookies est la, un clic dans le champ de recherche, la saisie puis Entree.
func _test_keyboard() -> void:
	_log("Test souris + clavier : google.com, clic, saisie de 'chupacabra' puis Entree")
	_go("https://www.google.com/")
	await _wait_for(func() -> bool: return _load_finished, PAGE_TIMEOUT)
	await _sleep(1.5)
	_steam.setKeyFocus(true, _handle)
	var consent := await _element_center(
			"[...document.querySelectorAll('button,div[role=button]')].find(function(b){return /tout refuser|reject all/i.test(b.innerText);})")
	if consent.x >= 0:
		_log("Mur de cookies : clic sur Tout refuser en %s" % str(consent))
		await _click(consent)
		await _sleep(1.5)
	var box := await _element_center("document.querySelector('textarea[name=q],input[name=q]')")
	_log("Champ de recherche en %s" % str(box))
	if box.x >= 0:
		await _click(box)
		await _sleep(0.3)
	for c in "chupacabra":
		_steam.keyDown(c.to_upper().unicode_at(0), 0, _handle, false)
		_steam.keyChar(c.unicode_at(0), 0, _handle)
		_steam.keyUp(c.to_upper().unicode_at(0), 0, _handle)
		await _sleep(0.05)
	await _sleep(0.6)
	await _capture("google_saisie")
	_load_finished = false
	_load_start_usec = Time.get_ticks_usec()
	_steam.keyDown(0x0D, 0, _handle, false)
	_steam.keyChar(13, 0, _handle)
	_steam.keyUp(0x0D, 0, _handle)
	var loaded := await _wait_for(func() -> bool: return _load_finished, PAGE_TIMEOUT)
	_log("Entree -> page de resultats : %s (%.0f ms), adresse %s" % [
		loaded, _ms_since(_load_start_usec), _address.text])
	await _sleep(SETTLE_TIME)
	await _capture("google_entree")


## Molette sur Wikipedia, puis faux hacks Langue + Gravite injectes en JavaScript.
func _test_wheel_and_hack() -> void:
	_log("Test molette et hack JS : Wikipedia")
	_go("https://en.wikipedia.org/wiki/Chupacabra")
	await _wait_for(func() -> bool: return _load_finished, PAGE_TIMEOUT)
	await _sleep(1.0)
	var center := _page.size / 2.0
	_steam.mouseMove(int(center.x), int(center.y), _handle)
	_scroll_logged = false
	for i in 4:
		_steam.mouseWheel(-240, _handle)
		await _sleep(0.15)
	await _sleep(0.8)
	await _capture("wiki_molette")
	_steam.executeJavascript(_HACK_JS, _handle)
	await _sleep(2.2)
	await _capture("wiki_hack_js")


## Plusieurs navigateurs a la fois : un deuxieme, plus petit, charge une autre page.
func _test_second_browser() -> void:
	_log("Test deuxieme navigateur")
	_pending_extra = -1
	_steam.createBrowser("", "")
	var ok := await _wait_for(func() -> bool: return _pending_extra > 0, 10.0)
	if not ok:
		_log("Deuxieme navigateur : jamais pret.")
		return
	var second := _pending_extra
	_steam.setSize(800, 600, second)
	_steam.loadURL("https://en.wikipedia.org/wiki/Bigfoot", "", second)
	await _sleep(5.0)
	_log("Deuxieme navigateur (poignee %d) : %d images recues en 5 s" % [
		second, int(_extra_paints.get(second, 0))])
	_steam.removeBrowser(second)


## Grande taille : cout d'une page en 2560x1440, puis retour a la taille de l'ecran.
func _test_big_size() -> void:
	_log("Test grande taille 2560x1440")
	_steam.setSize(2560, 1440, _handle)
	_go("https://en.wikipedia.org/wiki/Mothman")
	await _wait_for(func() -> bool: return _load_finished, PAGE_TIMEOUT)
	await _sleep(1.0)
	_paints = 0
	_paint_cost_usec = 0
	_stat_clock = 0.0
	for i in 6:
		_steam.mouseWheel(-120, _handle)
		await _sleep(0.25)
	await _sleep(0.6)
	var w := _image.get_width() if _image else 0
	var h := _image.get_height() if _image else 0
	_log("Grande taille : image %dx%d, %d images/s, maj %.2f ms" % [w, h, _paint_fps, _paint_ms])
	_on_page_resized()


# --- Steam --------------------------------------------------------------------------

func _connect_signals() -> void:
	_steam.html_browser_ready.connect(_on_browser_ready)
	_steam.html_needs_paint.connect(_on_needs_paint)
	_steam.html_start_request.connect(_on_start_request)
	_steam.html_finished_request.connect(_on_finished_request)
	_steam.html_url_changed.connect(_on_url_changed)
	_steam.html_js_alert.connect(_on_js_alert)
	_steam.html_js_confirm.connect(_on_js_confirm)
	_steam.html_new_window.connect(_on_new_window)
	_steam.html_open_link_in_new_tab.connect(_on_new_tab)
	_steam.html_vertical_scroll.connect(_on_vertical_scroll)
	_steam.html_set_cursor.connect(_on_set_cursor)
	_steam.html_close_browser.connect(func(h: int) -> void: _log("html_close_browser %d" % h))


func _on_browser_ready(handle: int) -> void:
	if _handle == 0:
		_handle = handle
	elif _pending_extra == -1:
		_pending_extra = handle


func _on_needs_paint(handle: int, data: Dictionary) -> void:
	if handle != _handle:
		_extra_paints[handle] = int(_extra_paints.get(handle, 0)) + 1
		return
	# GodotSteam 4.24 range le tampon sous "rgba" et l'a deja converti depuis le BGRA de
	# Steam (verifie sur les captures : liens Wikipedia bleus). Pas de conversion ici.
	var bgra: Variant = data.get("rgba", data.get("bgra"))
	if not _paint_keys_logged:
		_paint_keys_logged = true
		_log("html_needs_paint : cles %s, bgra de type %s" % [
			str(data.keys()), type_string(typeof(bgra))])
	if not bgra is PackedByteArray:
		return
	var bytes: PackedByteArray = bgra
	var w := int(data.get("wide", 0))
	var h := int(data.get("tall", 0))
	if w <= 0 or h <= 0 or bytes.size() < w * h * 4:
		return
	if _first_paint_usec == 0 and _load_start_usec > 0:
		_first_paint_usec = Time.get_ticks_usec()
	var t := Time.get_ticks_usec()
	if _image == null or _image.get_width() != w or _image.get_height() != h:
		_image = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes)
		_texture = ImageTexture.create_from_image(_image)
		_page.texture = _texture
	else:
		_image.set_data(w, h, false, Image.FORMAT_RGBA8, bytes)
		_texture.update(_image)
	var cost := Time.get_ticks_usec() - t
	_paints += 1
	_paint_cost_usec += cost
	_paint_bytes += bytes.size()
	_total_paints += 1
	_total_paint_usec += cost


## Steam bloque chaque navigation tant qu'on n'a pas repondu : c'est ici qu'un filtre de
## sites (WebFilter) pourrait refuser une page.
func _on_start_request(handle: int, url: String, _target: String, _post: String, _redirect: bool) -> void:
	_steam.allowStartRequest(true, handle)
	if handle == _handle:
		_address.text = url


func _on_finished_request(handle: int, url: String, title: String) -> void:
	if handle != _handle:
		return
	if not _load_finished:
		_finished_usec = Time.get_ticks_usec()
	_load_finished = true
	_log("Fini : %s (%s) en %.0f ms" % [url.left(90), title.left(50), _ms_since(_load_start_usec)])


func _on_url_changed(handle: int, url_data: Dictionary) -> void:
	if handle == _handle and not _address.has_focus():
		_address.text = str(url_data.get("url", _address.text))


func _on_js_alert(handle: int, message: String) -> void:
	_steam.jsDialogResponse(true, handle)
	if message.begins_with("PROBE|") or message.begins_with("POS|"):
		_last_probe = message
		_probe_received = true
	else:
		_log("alert de la page : %s" % message.left(80))


func _on_js_confirm(handle: int, _message: String) -> void:
	_steam.jsDialogResponse(true, handle)


## Un seul onglet dans le jeu : les nouvelles fenetres s'ouvrent a la place.
func _on_new_window(handle: int, window_data: Dictionary) -> void:
	var url := str(window_data.get("url", ""))
	if url != "":
		_steam.loadURL(url, "", handle)


func _on_new_tab(handle: int, url: String) -> void:
	_steam.loadURL(url, "", handle)


func _on_vertical_scroll(_handle_id: int, scroll_data: Dictionary) -> void:
	if not _scroll_logged:
		_scroll_logged = true
		_log("html_vertical_scroll : %s" % str(scroll_data))


func _on_set_cursor(_handle_id: int, cursor: int) -> void:
	match cursor:
		20:
			_page.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		3:
			_page.mouse_default_cursor_shape = Control.CURSOR_IBEAM
		_:
			_page.mouse_default_cursor_shape = Control.CURSOR_ARROW


# --- Entrees -----------------------------------------------------------------------

func _on_page_input(event: InputEvent) -> void:
	if _handle == 0:
		return
	if event is InputEventMouseMotion:
		var p: Vector2 = event.position
		_steam.mouseMove(int(p.x), int(p.y), _handle)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				_steam.mouseWheel(120 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -120, _handle)
		else:
			var button := {MOUSE_BUTTON_LEFT: 0, MOUSE_BUTTON_RIGHT: 1, MOUSE_BUTTON_MIDDLE: 2}.get(mb.button_index, -1) as int
			if button < 0:
				return
			_page.grab_focus()
			_steam.setKeyFocus(true, _handle)
			_steam.mouseMove(int(mb.position.x), int(mb.position.y), _handle)
			if mb.pressed:
				_steam.mouseDown(button, _handle)
			else:
				_steam.mouseUp(button, _handle)
		_page.accept_event()
	elif event is InputEventKey:
		var k := event as InputEventKey
		var mods := (_MOD_ALT if k.alt_pressed else 0) | (_MOD_CTRL if k.ctrl_pressed else 0) \
				| (_MOD_SHIFT if k.shift_pressed else 0)
		var vk := _native_key(k.keycode)
		if k.pressed:
			if vk != 0:
				_steam.keyDown(vk, mods, _handle, false)
			if k.unicode != 0:
				_steam.keyChar(k.unicode, mods, _handle)
			elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
				_steam.keyChar(13, mods, _handle)
		elif vk != 0:
			_steam.keyUp(vk, mods, _handle)
		_page.accept_event()


func _native_key(key: Key) -> int:
	# Lettres et chiffres : le code virtuel Windows est le code ASCII majuscule, comme Godot.
	if (key >= KEY_A and key <= KEY_Z) or (key >= KEY_0 and key <= KEY_9):
		return key
	return int(_VK.get(key, 0))


func _on_page_resized() -> void:
	if _steam == null or _handle == 0:
		return
	var s := _page.size
	if s.x >= 16 and s.y >= 16:
		_steam.setSize(int(s.x), int(s.y), _handle)


func _on_address_submitted(text: String) -> void:
	var url := text.strip_edges()
	if not url.contains("://"):
		url = "https://www.google.com/search?q=" + url.uri_encode() if url.contains(" ") \
				or not url.contains(".") else "https://" + url
	_go(url)
	_page.grab_focus()


# --- Outils --------------------------------------------------------------------------

func _go(url: String) -> void:
	_load_finished = false
	_first_paint_usec = 0
	_load_start_usec = Time.get_ticks_usec()
	_address.text = url
	_steam.loadURL(url, "", _handle)


## Centre d'un element de la page (expression JS qui rend l'element), en pixels de la
## surface. (-1, -1) si absent. Meme canal retour que la sonde : un alert().
func _element_center(js_element: String) -> Vector2:
	_probe_received = false
	_last_probe = ""
	var js := "(function(){var e=%s;if(!e){alert('POS|-1|-1');return;}" % js_element \
			+ "var r=e.getBoundingClientRect();alert('POS|'+Math.round(r.left+r.width/2)+'|'+Math.round(r.top+r.height/2));})();"
	_steam.executeJavascript(js, _handle)
	await _wait_for(func() -> bool: return _probe_received, 4.0)
	var parts := _last_probe.split("|")
	if parts.size() < 3:
		return Vector2(-1, -1)
	return Vector2(float(parts[1]), float(parts[2]))


func _click(pos: Vector2) -> void:
	_steam.mouseMove(int(pos.x), int(pos.y), _handle)
	await _sleep(0.05)
	_steam.mouseDown(0, _handle)
	await _sleep(0.05)
	_steam.mouseUp(0, _handle)


func _probe() -> String:
	_probe_received = false
	_last_probe = ""
	_steam.executeJavascript(_PROBE_JS, _handle)
	await _wait_for(func() -> bool: return _probe_received, 4.0)
	return _last_probe


func _call(method: String, args: Array) -> void:
	if _steam != null and _handle != 0:
		_steam.callv(method, args)


func _capture(label: String) -> String:
	await RenderingServer.frame_post_draw
	_shot_index += 1
	var path := _shots_dir.path_join("%02d_%s.png" % [_shot_index, label.validate_filename()])
	get_viewport().get_texture().get_image().save_png(path)
	_log("Capture : %s" % path)
	return path


## Attend qu'une condition soit vraie, en temps reel : rend faux si le delai est depasse.
func _wait_for(condition: Callable, timeout: float) -> bool:
	var start := Time.get_ticks_msec()
	while not condition.call():
		if Time.get_ticks_msec() - start > int(timeout * 1000.0):
			return false
		await get_tree().create_timer(0.05, true, true).timeout
	return true


func _sleep(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout


func _ms_since(usec: int) -> float:
	return (Time.get_ticks_usec() - usec) / 1000.0


## Nombre de processus steamwebhelper, memoire (Mo) et temps CPU cumule (s) : Steam en
## fait tourner deja pour sa propre interface, on compare avant et apres.
func _webhelper_usage() -> String:
	var out: Array = []
	var cmd := "$p=Get-Process steamwebhelper -ErrorAction SilentlyContinue;" \
			+ "'{0} processus, {1:N0} Mo, CPU {2:N1} s' -f $p.Count," \
			+ "(($p|Measure-Object WorkingSet64 -Sum).Sum/1MB),($p|Measure-Object CPU -Sum).Sum"
	OS.execute("powershell.exe", ["-NoProfile", "-Command", cmd], out)
	return str(out[0]).strip_edges() if out.size() > 0 else "?"


func _log(text: String) -> void:
	print("[HTML] ", text)
	_log_lines.append(text)
	if _log_lines.size() > 8:
		_log_lines = _log_lines.slice(_log_lines.size() - 8)
	_log_label.text = "\n".join(_log_lines)


func _quit() -> void:
	_log("Fin du test.")
	get_tree().quit()

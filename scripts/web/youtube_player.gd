class_name YoutubePlayer
extends RefCounted
## Musique de l'enceinte (objet Items.SPEAKER) : une video YouTube jouee par le navigateur
## Chromium du PC, dans une petite fenetre rangee hors de l'ecran (le navigateur cache du jeu
## est muet et sert a la recherche). Profil vierge et a part dans user:// : aucun acces au
## vrai profil du joueur. Seul l'identifiant de la video (11 caracteres) arrive jusqu'ici.

static var _pid := -1


static func play(video_id: String) -> void:
	stop()
	if Args.has("bot") or Args.has("no-music") or DisplayServer.get_name() == "headless":
		return
	if not RegEx.create_from_string("^[A-Za-z0-9_-]{11}$").search(video_id):
		return
	var path: String = HiddenBrowser.browser_path()
	if path.is_empty():
		push_warning("YoutubePlayer : aucun navigateur Chromium trouve, pas de musique.")
		return
	var profile := ProjectSettings.globalize_path("user://speaker_browser")
	DirAccess.make_dir_recursive_absolute(profile)
	_pid = OS.create_process(path, [
		"--user-data-dir=" + profile,
		"--no-first-run",
		"--no-default-browser-check",
		"--disable-extensions",
		"--disable-sync",
		"--autoplay-policy=no-user-gesture-required",
		"--window-position=-32000,-32000",
		"--window-size=480,270",
		"--app=https://www.youtube-nocookie.com/embed/%s?autoplay=1&controls=0" % video_id,
	])


static func stop() -> void:
	if _pid > 0:
		OS.kill(_pid)
	_pid = -1


static func is_playing() -> bool:
	return _pid > 0

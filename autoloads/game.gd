extends Node
## Deroulement d'une partie. L'hote (pair 1) fait autorite : il tient le chrono,
## distribue les roles, valide les hacks et les votes, calcule les scores.
## Les clients ne font que refleter l'etat recu et envoyer des demandes.
##
## Phases d'une manche :
##   INTRO      annonce du theme et du role de chacun
##   RESEARCH   recherches sur les PC ; le larpeur hacke, puis recupere son PC a la fin
##   TALK_INTRO annonce de l'orateur suivant et de son sujet
##   TALK       expose de l'orateur, les autres sont dans le public
##   JUDGE      (defis de la roue, TalkEvents.PROMPTS) le public vote oui/non : l'orateur
##              a-t-il tenu son defi ? Puis expose suivant (TALK_INTRO) ou VOTE
##   VOTE      classement des exposes + designation du larpeur
##   RESULTS    revelation et points
## Apres la derniere manche : FINAL (classement general), puis retour au LOBBY.
## Mode rules.player_topics : chaque manche commence par WRITE, ou chacun ecrit un sujet
## qui sera donne a un autre joueur.
## Mode rules.accomplice_mode ("Larper + Accomplice"), tout sur la scene TEDx, en cercle :
##   WRITE   chacun ecrit une question ; une est tiree, jamais celle du larpeur, qui ne la voit pas
##   ANSWERS tous sauf le larpeur tapent leurs reponses (points par reponse) ; chacun en
##           recoit une comme sujet, le larpeur celle d'un autre (son complice)
##   INTRO   les roles, puis DEBATE (on marche, les buzzers accelerent le chrono) et VOTE,
##           jusqu'a demasquer le larpeur.
##
## Convention des RPC :
##   _req_*  client -> hote  (any_peer, l'hote verifie qui demande)
##   _rpc_*  hote -> clients (authority)

signal phase_changed(phase: Phase)
## Le joueur local connait (ou vient d'apprendre) son role, le theme et son sujet.
signal brief_changed
signal config_changed
## Un hack arrive sur le PC du joueur local.
signal hack_received(hack_id: StringName, hack_seed: int)
## (larpeur) l'hote a accepte un hack, les temps de recharge ont change.
signal hack_cooldowns_changed
## (larpeur) l'hote a accepte un hack sur `target_id` (la console le montre sur son ecran).
signal hack_sent(target_id: int, hack_id: StringName)
## Un hack vient de toucher le joueur du routeur `router_index` (rang dans wifi_routers) : il fait des etincelles chez tous.
signal router_hacked(router_index: int)
## (larpeur) la place des fenetres d'un joueur vient d'arriver (voir screen_layouts).
signal screen_layout_received(player_id: int)
## (larpeur) le contenu de l'ecran d'un joueur vient d'arriver (voir screen_pages).
signal screen_page_received(player_id: int)
## (larpeur) image du hack que subit le joueur regarde en grand, et sa souris (0..1).
signal hack_frame_received(player_id: int, jpg: PackedByteArray, cursor: Vector2)
signal vote_progress_changed(done: int, total: int)
signal whiteboard_stroke(points: PackedVector2Array, color_index: int, width: float, begins: bool)
signal whiteboard_cleared
## Un autre joueur a bouge dans la salle de conference. `seated` : il est sur son siege, et
## `yaw` est alors l'angle de sa tete par rapport au siege ; sinon `position` est celle de
## ses pieds et `yaw` l'orientation de son corps dans la salle.
signal player_moved(player_id: int, position: Vector3, yaw: float, pitch: float, seated: bool)
## Un autre joueur a deplace le meuble mobile numero `index` (MovableProp).
signal prop_moved(index: int, place: Transform3D)
## Un autre joueur a coupe l'enceinte de l'open space.
signal speaker_stopped
## Un autre joueur fait jouer un MP3 a l'enceinte (salon prive), deja verifie (mp3_stream).
signal speaker_mp3_received(stream: AudioStreamMP3)
## Un autre joueur lance un objet (voir ThrowableDef) depuis `origin`, a la vitesse `velocity`.
signal item_thrown(player_id: int, item_id: StringName, origin: Vector3, velocity: Vector3)
## Un message arrive dans le chat du direct (plus tard : chat Twitch).
signal chat_message(author: String, text: String, color: Color)
## Un joueur sort ou range son telephone pendant un expose, ou le tourne (le larpeur sur son PC).
signal phone_updated(player_id: int, raised: bool, sideways: bool)
## Un spectateur vient de buzzer (Game.buzzed).
signal buzzers_changed
## Un spectateur leve ou baisse la main pour poser une question (voir asker).
signal question_changed
## (RESEARCH) La liste des joueurs prets (research_ready) a change.
signal research_ready_changed
## (RESEARCH) Codes ou routeurs changes (wifi_codes, wifi_routers), ou le joueur local a perdu
## ou retrouve le Wi-Fi (wifi_connected).
signal wifi_changed
## Un joueur deconnecte est revenu dans la partie sous un nouvel id de pair.
signal player_returned(old_id: int, new_id: int)
## (mode equipes) Ecran partage recu d'un coequipier : "cursor" (Vector2 de 0 a 1, negatif s'il
## n'est pas sur l'ecran), "layout" (ScreenState), "url" (adresse ouverte).
signal team_screen(player_id: int, kind: StringName, value: Variant)
## Diaporama de l'expose en cours (talk_slides) recu, ou diapositive affichee (talk_slide) changee.
signal talk_slides_changed
signal talk_slide_changed
## (larpeur, mode diapos) L'image de son sujet est arrivee (larper_slide_image) : Pointless la pose.
signal larper_slide_image_changed

## JUDGE, ANSWERS et DEBATE sont en fin d'enum pour ne pas decaler les autres valeurs (comme WRITE).
enum Phase { LOBBY, INTRO, RESEARCH, TALK_INTRO, TALK, VOTE, RESULTS, FINAL, WRITE, JUDGE, ANSWERS, DEBATE }
## Role que l'hote s'impose pour tester une partie avec des bots (bouton du lobby).
enum TestRole { RANDOM, LARPER, NORMAL }
## Modes de jeu du lobby, dans l'ordre de son menu (LobbyUI.MODES).
enum Mode { CLASSIC, ACCOMPLICE, TEAMS }

const RULES_PATH := "res://data/game_rules.tres"
const CATALOG_PATH := "res://data/hack_catalog.tres"
## Un fichier de sujets par langue : topics_en.json, topics_fr.json.
const TOPICS_PATH := "res://data/topics_%s.json"
## Themes ajoutes a la main, charges en plus, dans toutes les langues.
const CUSTOM_TOPICS_PATH := "res://data/topics_custom.txt"
const THROWABLES_PATH := "res://data/throwable_catalog.tres"
## Questions de secours du mode complice, par langue : { "en": ["Pokemon prefere ?", ...] }.
const QUESTIONS_PATH := "res://data/accomplice_questions.json"
## Mode complice : reponses gardees par joueur au plus.
const MAX_ANSWERS := 12
## Delai mini (s) entre deux brouillons envoyes a l'hote (send_draft).
const DRAFT_INTERVAL := 0.25
## Tout le monde est pret en recherche : il ne reste plus que ce temps (s), le temps de le voir.
const READY_END_TIME := 3.0
const MAX_STROKE_POINTS := 96
## Les joueurs ne sortent pas de la salle de conference : au-dela de cette distance du
## centre (en metres), une position recue est ignoree.
const MAX_ROAM_DISTANCE := 80.0
## Vitesse maximale d'un objet lance, en metres par seconde.
const MAX_THROW_SPEED := 30.0
## Delai minimal entre deux lancers d'un meme joueur, en secondes (l'hote le fait respecter).
const MIN_THROW_INTERVAL := 0.3
## MP3 de l'enceinte : taille maximale, et envoi par morceaux de MP3_CHUNK_BYTES toutes les
## MP3_CHUNK_INTERVAL secondes (~300 Ko/s : la partie reste fluide pendant l'envoi).
const MAX_MP3_BYTES := 8_000_000
const MP3_CHUNK_BYTES := 32_000
const MP3_CHUNK_INTERVAL := 0.1
## Etat d'ecran d'un expert (place des fenetres, contenu), voir scripts/desktop/screen_state.gd.
## Charge par son chemin : un autoload ne doit pas dependre du cache des class_name.
const ScreenStateScript := preload("res://scripts/desktop/screen_state.gd")
## Succes Steam (scripts/achievements.gd), charges par leur chemin pour la meme raison.
const AchievementsScript := preload("res://scripts/achievements.gd")
## Filtre de gros mots (scripts/text_filter.gd), charge par son chemin pour la meme raison.
const TextFilterScript := preload("res://scripts/text_filter.gd")
## Messages d'ecran relayes par seconde au plus pour un meme joueur (anti-flood).
const MAX_SCREEN_LAYOUTS_PER_SECOND := 12
const MAX_SCREEN_PAGES_PER_SECOND := 4
## Images du hack en cours (ecran regarde en grand) : par seconde et taille au plus.
const MAX_HACK_FRAMES_PER_SECOND := 8
const MAX_HACK_FRAME_BYTES := 64_000
## Cote maximale d'une image recue du reseau (image du sujet), en pixels.
const MAX_IMAGE_SIDE := 2560
## Messages relayes par seconde au plus pour un meme joueur et une meme action (anti-flood).
const MAX_RELAYS_PER_SECOND := 120
## Longueur maximale d'un sujet ecrit par un joueur (mode player_topics).
const MAX_TOPIC_LENGTH := 60
## (mode equipes) Ecran partage : taille d'une adresse, messages par seconde.
const MAX_TEAM_URL := 2000
const MAX_TEAM_LIVE_PER_SECOND := 40
const MAX_TEAM_EVENTS_PER_SECOND := 8
## Diapositives tournees par seconde au plus par l'orateur.
const MAX_SLIDE_TURNS_PER_SECOND := 6
## Diaporamas (application Pointless), voir scripts/desktop/slide_deck.gd, charge par son chemin.
const SlideDeckScript := preload("res://scripts/desktop/slide_deck.gd")
## Debut de WRITE : le temps que la camera amene chacun a son poste, avant le champ du sujet.
const SEAT_TIME := 3.0
## Compte a rebours affiche a tous quand l'hote lance la partie, en secondes.
const START_COUNTDOWN := 5.0
## Temps de question de chaque spectateur par expose, en secondes (chrono de l'expose arrete).
const QUESTION_TIME := 60.0
## Delai avant qu'un spectateur releve la main apres l'avoir baissee, en secondes : pas de
## main qui clignote pour geler le chrono (retour du playtest du 2026-12).
const QUESTION_COOLDOWN := 3.0
## Secondes pendant lesquelles un joueur deconnecte compte encore dans la manche du mode complice :
## sans lui (le larpeur surtout), elle finirait au vote et dirait a tous qui il etait.
const RETURN_GRACE := 90.0
## Secondes laissees aux joueurs pour rejoindre le nouvel hote avant que la manche reparte. Qui
## arrive plus tard joue la manche suivante.
const RESUME_WAIT := 20.0
## Perte du Wi-Fi d'un joueur (panneau scenes/hacks/wifi_drop). Pas dans le catalogue : le
## larpeur ne la lance pas, l'hote la tire au sort apres chaque hack recu (_roll_wifi_drop).
const WIFI_DROP := &"wifi_drop"
const WIFI_DROP_PATH := "res://data/wifi_drop.tres"
## Chiffres du code du Wi-Fi : des chiffres seulement, faciles a taper sur tous les claviers.
const WIFI_PASSWORD_LENGTH := 6
## Routeurs caches dans la salle des serveurs (scenes/world/server_room.tscn) : au moins un par joueur.
const WIFI_ROUTERS := 20
## Pouvoir du telephone du larpeur pendant les exposes, une fois par manche : echanger les sujets
## de deux joueurs.
const POWER_SWAP := &"swap"
## Sources de points, dans l'ordre ou les ecrans de resultats les devoilent (results["parts"],
## game_parts) : reponses tapees (mode complice), classement des votants, secondes d'expose sans buzz, defis de la roue,
## larpeur demasque, joueurs dupes et bonus du larpeur, etoiles bonus de fin de partie.
const SCORE_PARTS: Array[String] = ["answers", "votes", "airtime", "wheel", "caught", "fooled", "escaped", "stars"]

## Reglages de la partie (copie locale, l'hote envoie les valeurs utiles aux clients).
var rules: GameRules
var catalog: HackCatalog
## Objets que le public peut lancer pendant les exposes.
var throwables: ThrowableCatalog

# --- Etat public, identique chez tout le monde ---
var phase := Phase.LOBBY
var time_left := 0.0
var round_index := 0
var rounds_total := 3
var scores: Dictionary = {}  ## id -> points
var talk_index := 0
var talk_count := 0
## Ordre de passage des orateurs de la manche (recu avec TALK_INTRO), pour la carte d annonce.
var talk_order: Array[int] = []
var speaker_id := 0
var speaker_subject := ""
var speaker_image: Texture2D
## Expose qui vient de finir : {"id", "points"} de buzzer gagnes (vide hors fin d'expose).
var talk_gain: Dictionary = {}
## Evenement de la roue pour toute la manche (index dans TalkEvents.DEFS), tire a son debut.
var round_event := 0
## Question en cours : le spectateur qui a la main levee (0 : personne). Le chrono de
## l'expose est arrete tant qu'elle dure.
var asker := 0
## Secondes de question restantes a chaque spectateur pour l'expose en cours (absent : QUESTION_TIME).
var question_left: Dictionary = {}
## Moment (Time.get_ticks_msec) ou chaque spectateur a baisse la main, pour QUESTION_COOLDOWN.
var _hand_down_at: Dictionary = {}
## Spectateurs qui ont buzze pendant l'expose en cours (un buzz ne s'annule pas).
var buzzed: Array[int] = []
## (hote) Points de buzzer gagnes par chaque orateur pendant la manche, ajoutes au vote.
var _buzz_points: Dictionary = {}
## (hote) Secondes de lumieres rouges restantes avant l'expose suivant, une fois tout le public buzze.
var _buzz_out_left := 0.0
## Parts de la roue de la manche (index dans TalkEvents.DEFS), dont round_event.
var wheel_events: Array[int] = []
## Larper's Choice : l'evenement choisi par le larpeur (index dans TalkEvents.DEFS), -1 sinon.
var chosen_event := -1
## (mode equipes) Les equipes de la manche, listes d'ids annoncees a tous avec INTRO.
var teams: Array = []
## Duree totale de la phase en cours, en secondes (time_left part de la).
var phase_duration := 0.0
## (RESEARCH) Code du Wi-Fi de chaque joueur (id -> chiffres). Le sien change quand il perd le Wi-Fi.
var wifi_codes: Dictionary = {}
## (RESEARCH) Joueur dont chaque routeur montre le code, dans sa couleur. Melange par l'hote toutes
## les rules.wifi_shuffle_time secondes (_shuffle_wifi).
var wifi_routers: Array[int] = []
var talks: Array = []  ## pour le vote : [{ "id": int, "subject": String }]
var vote_picks := 0
## La manche en cours est du mode rules.accomplice_mode (recu avec WRITE et INTRO).
var accomplice_round := false
## (VOTE) vote du mode complice : on designe seulement le larpeur (lui, son complice).
var debate := false
## (DEBATE) joueur elimine au vote d'avant, 0 au premier debat de la manche.
var voted_out := 0
## (DEBATE) id -> reponse a defendre de chaque joueur encore en jeu (le larpeur : la fausse),
## affichee au-dessus de sa tete pendant le debat (retour du playtest 2026-12).
var debate_subjects: Dictionary = {}
## Langue des sujets et de la recherche pour toute la partie : c'est celle de l'hote.
var content_lang := "en"
var results: Dictionary = {}
## Etoiles bonus de fin de partie (BonusStars), recues avec FINAL : [{ "id", "winners" }].
var bonuses: Array = []
## Recu avec FINAL : les stats montrees sous le podium (BonusStars.highlights).
var highlights: Array = []
## Recu avec FINAL : points de toute la partie par source, id -> { SCORE_PARTS -> points }.
## Les etoiles bonus y sont deja ("stars").
var game_parts: Dictionary = {}
## Recu avec FINAL : une entree par manche, { "larper", "subject", "suspect_votes" }
## (suspect_votes : id du votant -> id du joueur qu'il a designe, 0 s'il n'a designe personne).
var larper_history: Array = []
## XP du joueur local pour la partie qui vient de finir, donnee a la reception de FINAL
## (voir _reward_local_player) : { "gained", "level_before", "unlocked" }, vide avant.
var last_reward: Dictionary = {}
## Secondes avant le lancement de la partie (l'hote a appuye sur Lancer), 0 : pas de compte a rebours.
var start_countdown := 0.0
## (hote) Compte a rebours lance sans attendre que tout le monde soit pret ("Start anyway").
var _start_forced := false
## Au lobby, chez un nouvel hote : la partie reprend des que les joueurs sont revenus.
var resuming := false
## (nouvel hote) partie a reprendre (match_snapshot), et secondes d'attente restantes.
var _resume: Dictionary = {}
var _resume_left := 0.0
## (invite) reglages de partie de l'hote (_rpc_host_rules), pour reprendre la partie s'il s'en va.
var _host_rules: Dictionary = {}
## (nouvel hote) nos reglages sont ceux de l'hote parti, jusqu'a la fin de la partie.
var _borrowed_rules := false

# --- Etat prive du joueur local ---
var is_larper := false
## (RESEARCH) faux apres une perte du Wi-Fi, jusqu'a ce que le joueur retape son code.
var wifi_connected := true
## (expert) le larpeur regarde notre ecran en grand : on l'envoie plus souvent.
var watched := false
var theme := ""
var subject := ""
## Titre de l'article Wikipedia du sujet (pour la cle USB), dans la langue de la partie.
var subject_wiki := ""
## (mode complice, complice) le larpeur qu'on couvre et son sujet (ecrit par nous) ; 0 sinon.
var accomplice_of := 0
var larper_topic := ""
## (mode complice) question de la manche ; vide pour le larpeur, qui ne connait que `theme`.
var question := ""
## (mode complice, ANSWERS) reponses tapees par le joueur local, et s'il a valide.
var my_answers: PackedStringArray = []
var answers_sent := false
## (larpeur) vrai pendant la fenetre ou son PC a le navigateur (rules.larper_window secondes).
var larper_unlocked := false
## time_left auquel le larpeur recupere le navigateur, tire au hasard a chaque manche par l'hote.
var larper_pc_at := 0.0
## time_left auquel le larpeur perd le navigateur ; -1 tant qu'il ne s'est pas assis devant.
var larper_pc_end := -1.0
var _pc_start_asked := false
## Notes prises dans le bloc-notes, relues pendant l'expose.
var notes := ""
## Diaporama du joueur local (application Pointless) et ses images (adresse -> JPEG), pour son
## expose. En mode equipes, le meme pour toute l'equipe (Desktop le partage).
var slides: Array = []
var slide_images: Dictionary = {}
## (larpeur, mode diapos) Image de son sujet en JPEG d'expose, envoyee par l'hote pendant la
## recherche : il ne connait pas son sujet, mais il en voit l'image et finit sa diapositive
## autour (retour du playtest 2026-12). Vide : pas encore arrivee, ou pas larpeur.
var larper_slide_image := PackedByteArray()
## Diaporama de l'orateur (SlideDeck.clean avec "jpg"), diapositive a l'ecran geant et clics
## deja faits dessus (ses zones apparaissent clic apres clic, voir SlideDeck "step").
var talk_slides: Array = []
var talk_slide := 0
var talk_build := 0
## Notes gardees quand la connexion tombe, avec le sujet auquel elles se rapportent.
var _lost_notes: Dictionary = {}
var has_voted := false
## (JUDGE) le joueur local a deja dit si l'orateur a tenu son defi.
var has_judged := false
## (mode player_topics) le joueur local a envoye son sujet pour cette manche.
var topic_sent := false
## (larpeur) id de hack -> instant (Time.get_ticks_msec) ou il redevient disponible.
var hack_ready_at: Dictionary = {}
var hack_global_ready_at := 0
## (larpeur) joueurs qui subissent deja un hack : on ne peut pas les hacker en plus.
var hacked_players: Array = []
## (RESEARCH) Joueurs qui ont clique Ready : quand tous le sont, la recherche finit (READY_END_TIME).
var research_ready: Array = []
## (larpeur) Batterie de son telephone tourne en ordinateur (Phone), de 0 a 1 : elle se vide en
## rules.larper_phone_time secondes de PC, pour toute la manche.
## shortcut: tenue par le larpeur seul (l'hote ne la connait pas), pleine s'il revient en pleine manche ; a passer
## chez l'hote si un client modifie s'en sert pour chercher plus longtemps.
var phone_battery := 1.0
## (larpeur) pouvoirs du telephone (POWER_*) deja utilises pendant la manche.
var powers_used: Array[StringName] = []
## (larpeur) id du joueur -> derniere place de ses fenetres (ScreenState.read_layout).
var screen_layouts: Dictionary = {}
## (larpeur) id du joueur -> dernier contenu de son ecran (ScreenState.clean_page).
var screen_pages: Dictionary = {}
## (expert) ce que l'hote croit : vrai depuis qu'il nous a envoye un hack, jusqu'a ce qu'on lui dise le contraire.
var _hack_busy_sent := false
var _hacks_pending := 0  ## hacks recus dont le delai (rules.hack_delay_min..max) n'est pas fini

# --- Etat prive de l'hote ---
## Role de test choisi dans le lobby. Ne compte que s'il y a des bots dans la partie.
var test_role := TestRole.RANDOM
var _themes: Array = []
var _used_themes: Array[String] = []
var _larper_id := 0
## (mode complice) auteur du sujet du larpeur, 0 sans complice.
var _accomplice_id := 0
## (mode complice) points de la manche cumules vote apres vote : id -> { part -> points }.
var _debate_parts: Dictionary = {}
## (mode complice) id du votant -> dernier joueur qu'il a designe (ecran de resultats).
var _debate_suspects: Dictionary = {}
## (mode complice) question de la manche, id -> reponses tapees (ANSWERS), et ceux qui ont valide.
var _round_question := ""
var _answers: Dictionary = {}
var _answers_done: Dictionary = {}
var _assignments: Dictionary = {}  ## id -> { "name", "wiki" }
var _talk_order: Array[int] = []
var _images: Dictionary = {}  ## id -> PackedByteArray (jpg)
var _votes: Dictionary = {}  ## id du votant -> { "ranking": Array[int], "suspect": int }
## (hote, JUDGE) id du spectateur -> vrai s'il juge que l'orateur a tenu son defi.
var _judges: Dictionary = {}
## (hote) Points de defi (+/- rules.challenge_vote_points selon la majorite) de chaque orateur
## pendant la manche, ajoutes au vote comme les buzzers.
var _challenge_points: Dictionary = {}
var _larper_unlock_sent := false
var _round_theme := ""  ## nom du theme de la manche en cours
var _written: Dictionary = {}  ## (mode player_topics) id de l'auteur -> sujet ecrit
## (WRITE, ANSWERS) id -> ce que le joueur tape sans l'avoir encore envoye (Entree non pressee) :
## compte a la fin du chrono (playtest du 2026-12-18 : il ne faut pas avoir a valider).
var _drafts: Dictionary = {}
## (client) brouillon a envoyer a l'hote, et delai avant le prochain envoi (send_draft).
var _draft_text := ""
var _draft_dirty := false
var _draft_wait := 0.0
var _pending_round := 0  ## manche qui commencera apres WRITE
var _srv_hack_ready: Dictionary = {}
var _srv_hack_global_ready := 0
var _srv_hacked: Dictionary = {}  ## id des joueurs qui subissent un hack en ce moment
var _srv_ready: Dictionary = {}  ## (RESEARCH) id des joueurs qui ont clique Ready
## id du joueur -> vrai s'il est assis a son PC (dernier _req_move). Absent : assis.
var _srv_seated: Dictionary = {}
## (RESEARCH) Wi-Fi : hacks recus pendant cette recherche, instant (ms) prevu d'une perte, et
## joueurs qui n'ont pas encore retape le code (id -> valeur).
var _srv_hits: Dictionary = {}
var _srv_drop_at: Dictionary = {}
var _srv_offline: Dictionary = {}
var _srv_powers_used: Dictionary = {}  ## pouvoirs du telephone (POWER_*) deja utilises cette manche
var _srv_watched_id := 0  ## joueur dont le larpeur regarde l'ecran en grand
var _srv_last_throw: Dictionary = {}  ## id du joueur -> instant (ms) de son dernier lancer
var _srv_ammo: Dictionary = {}  ## (Ammo Limit) id du joueur -> lancers pendant l'expose en cours
## id du joueur -> { stat -> nombre } : de quoi decerner les etoiles bonus (BonusStars).
var _stats: Dictionary = {}
## Comme _stats, mais pour l'expose en cours seulement (succes Steam "en un expose").
var _talk_stats: Dictionary = {}
## Succes Steam deja envoyes pendant la partie : "id:NOM" -> vrai.
var _achievements_sent: Dictionary = {}
## Themes et sujets ecartes par l'hote dans les reglages du lobby (cles : topic_key()).
var _disabled_topics: Dictionary = {}
var _default_cooldowns: Dictionary = {}  ## id du hack -> recharge d'origine (hack_catalog.tres)
var _host_profanity_filter := true  ## (client) rules.profanity_filter de l'hote, recu par _rpc_config
var _host_lobby_public := false  ## (client) salon ouvert au matchmaking, recu par _rpc_config
var _host_mode := Mode.CLASSIC  ## (client) mode de jeu de l'hote, recu par _rpc_config
var _host_phone_notes := true  ## (client) rules.phone_notes de l'hote, recu avec la phase INTRO
## (hote) identifiant de la partie en cours, tire au lancement et envoye avec FINAL.
var _game_id := 0
## (hote) debut de la manche en cours (ms), pour sa duree dans CATCH_LOG_PATH.
var _round_started_ms := 0
## (hote) cumul de la partie, envoye avec FINAL (voir game_parts et larper_history).
var _game_parts: Dictionary = {}
var _larper_history: Array = []
## Derniere partie dont le joueur local a recu l'XP : une seule fois par partie.
var _rewarded_game_id := 0
var _mp3_upload := 0  ## numero de l'envoi de MP3 en cours (send_speaker_mp3) : un nouveau son l'interrompt
var _mp3_parts: Dictionary = {}  ## id du joueur qui envoie -> debut de son MP3 recu (PackedByteArray)
## (hote) Joueurs partis pendant la manche en cours et attendus : ancien id -> { "order" (rang dans
## _talk_order, -1 sans expose), "spoken" (expose deja fait), "left_at" (ms) }. Revenus, ils
## reprennent leur role et leur sujet : le larpeur comme les autres, rien ne le trahit.
var _seats: Dictionary = {}
var _srv_relay_counts: Dictionary = {}  ## (hote) "id:action" -> [debut de la seconde (ms), messages]

@onready var _image_fetcher: SubjectImageFetcher = SubjectImageFetcher.new()


func _ready() -> void:
	catalog = load(CATALOG_PATH) as HackCatalog if ResourceLoader.exists(CATALOG_PATH) else HackCatalog.new()
	throwables = load(THROWABLES_PATH) as ThrowableCatalog if ResourceLoader.exists(THROWABLES_PATH) else ThrowableCatalog.new()
	for hack in catalog.hacks:
		if hack != null:
			_default_cooldowns[hack.id] = hack.cooldown
	_load_rules()
	content_lang = Profile.language
	add_child(_image_fetcher)
	Net.session_ended.connect(func(_reason: String) -> void: _reset_to_lobby())


## Reglages de ce joueur : ceux du jeu, puis les siens (SETTINGS_PATH), puis la ligne de commande.
## Relus a chaque fin de session : en partie, l'hote en change chez les invites.
func _load_rules() -> void:
	rules = (load(RULES_PATH) as GameRules).duplicate()
	for hack in catalog.hacks:
		if hack != null:
			hack.cooldown = float(_default_cooldowns.get(hack.id, hack.cooldown))
	_disabled_topics.clear()
	_load_settings()
	if Args.has("fast"):
		_apply_fast_rules()
	# tests : un mode de jeu sans toucher aux reglages enregistres
	if Args.has("accomplice") or Args.has("teams") or Args.has("classic"):
		rules.accomplice_mode = Args.has("accomplice")
		rules.team_mode = Args.has("teams") and not rules.accomplice_mode
	if Args.has("wifi-drops"):  # tests : chaque hack fait perdre le Wi-Fi
		rules.wifi_drop_chance_per_hack = 1.0
		rules.wifi_drop_chance_max = 1.0
	if Args.has("rounds"):
		rules.rounds = clampi(Args.get_int("rounds", rules.rounds), 1, 10)
	rounds_total = rules.rounds


func _process(delta: float) -> void:
	_draft_wait -= delta
	if _draft_dirty and _draft_wait <= 0.0 and phase in [Phase.WRITE, Phase.ANSWERS] and Net.is_active():
		_draft_dirty = false
		_draft_wait = DRAFT_INTERVAL
		_req_draft.rpc_id(1, _draft_text)
	if phase == Phase.RESEARCH and not is_larper:
		var busy := _hacks_pending > 0 or get_tree().get_first_node_in_group(&"active_hacks") != null
		if busy != _hack_busy_sent:
			_hack_busy_sent = busy
			_req_hack_state.rpc_id(1, busy)
	if start_countdown > 0.0:
		start_countdown = maxf(start_countdown - delta, 0.0)
		if Net.is_host():
			if not can_start() or not (_start_forced or all_ready()):
				_rpc_countdown.rpc(0.0)  # quelqu'un n'est plus pret, est parti ou arrive
			elif start_countdown <= 0.0:
				start_game()
	if not _resume.is_empty():
		_resume_left -= delta
		if _resume_left <= 0.0 or not Net.awaits_players():
			_finish_resume()
		return
	if phase == Phase.LOBBY or time_left <= 0.0:
		return
	# Buzze : le chrono de l'expose s'arrete (talk_time reste juste), l'hote enchaine apres le delai.
	if is_buzzed_out():
		if Net.is_host():
			_buzz_out_left -= delta
			if _buzz_out_left <= 0.0:
				_start_next_talk()
		return
	# Main levee : le chrono de l'expose attend, c'est le temps de question qui file.
	if asker != 0:
		question_left[asker] = maxf(question_time_left(asker) - delta, 0.0)
		if Net.is_host() and question_left[asker] <= 0.0:
			_rpc_question.rpc(0, time_left, question_left)
		return
	var shuffle_left := wifi_shuffle_left()
	time_left = maxf(time_left - delta * debate_speed(), 0.0)
	if not Net.is_host():
		return
	if phase == Phase.TALK and not is_buzzed_out():
		_buzz_points[speaker_id] = float(_buzz_points.get(speaker_id, 0.0)) \
			+ delta * rules.buzz_points_per_second
	if phase == Phase.RESEARCH:
		var now := Time.get_ticks_msec()
		for id: int in _srv_drop_at.keys():
			if now >= int(_srv_drop_at[id]):
				_srv_drop_at.erase(id)
				_drop_wifi(id)
		if wifi_shuffle_left() > shuffle_left:  # le compte a rebours est reparti
			_shuffle_wifi()
		# PC rendu a l'instant tire au hasard, repris larper_window s apres que le larpeur s'est assis.
		if rules.larper_window > 0.0 and not _larper_unlock_sent and larper_pc_end < 0.0 and time_left <= larper_pc_at:
			_set_larper_pc(true)
		elif _larper_unlock_sent and larper_pc_end >= 0.0 and time_left <= larper_pc_end:
			_set_larper_pc(false)
	if time_left <= 0.0:
		_on_phase_timeout()


func _apply_fast_rules() -> void:
	rules.rounds = 2
	rules.intro_time = 4.0
	rules.research_time = 40.0
	rules.larper_window = 12.0
	rules.talk_intro_time = 3.0
	rules.talk_time = 12.0
	rules.vote_time = 15.0
	rules.answers_time = 20.0
	rules.debate_time = 20.0
	rules.judge_time = 6.0
	rules.results_time = 10.0
	rules.hack_global_cooldown = 1.5


# =============================================================================
# Lecture de l'etat
# =============================================================================

func accepts_new_players() -> bool:
	return phase == Phase.LOBBY and _resume.is_empty()


## Joueur revenu en pleine manche sans pouvoir la reprendre (can_resume), ou elimine du mode
## complice : il regarde jusqu'a la manche suivante,
## sans role, sans sujet, sans vote ni buzzer. Drapeau tenu par l'hote dans Net.players.
func is_spectator(id: int) -> bool:
	return bool(Net.players.get(id, {}).get("spectator", false))


## Le joueur local attend la manche suivante (ecran d'attente des scenes de phase).
func is_spectating() -> bool:
	return phase != Phase.LOBBY and is_spectator(Net.local_id())


## Les joueurs qui jouent la manche en cours : tous sauf les spectateurs.
func active_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(Net.player_ids().filter(func(id: int) -> bool: return not is_spectator(id)))
	return ids


func is_local_speaker() -> bool:
	return speaker_id != 0 and speaker_id == Net.local_id()


## (mode equipes) L'equipe de ce joueur dans la manche, lui compris ; vide hors mode equipes.
func team_of(id: int) -> Array:
	for team: Variant in teams:
		if team is Array and id in team:
			return team
	return []


## (mode equipes) Ceux qui partagent l'ordinateur et la salle vocale de `id` (0 : le joueur local).
func teammates(id: int = 0) -> Array[int]:
	if id == 0:
		id = Net.local_id()
	var mates: Array[int] = []
	for mate: Variant in team_of(id):
		if mate is int and mate != id:
			mates.append(mate)
	return mates


## Voix : en mode equipes, pendant l'annonce et la recherche, chaque equipe est dans sa salle
## privee ; le reste du temps tout le monde s'entend. L'hote relaie la voix selon ceci (Voice).
func can_hear(listener: int, speaker: int) -> bool:
	return teams.is_empty() or phase not in [Phase.INTRO, Phase.RESEARCH] or speaker in team_of(listener)


## (mode equipes) Paires au hasard ; nombre impair : la derniere equipe a trois joueurs.
static func make_teams(ids: Array[int]) -> Array:
	var shuffled := ids.duplicate()
	shuffled.shuffle()
	var made: Array = []
	for i in range(0, shuffled.size() - 1, 2):
		made.append(shuffled.slice(i, i + 2))
	if shuffled.size() % 2 == 1:
		if made.is_empty():
			made.append(shuffled.slice(-1))
		else:
			(made[-1] as Array).append(shuffled[-1])
	return made


## Vrai quand le PC du joueur local a le navigateur (les experts toujours, le larpeur pendant sa fenetre).
func has_computer() -> bool:
	return not is_larper or larper_unlocked


## Vrai pendant les rules.larper_window secondes ou le larpeur a le navigateur (lancees quand il s'assoit).
func larper_has_pc() -> bool:
	return phase == Phase.RESEARCH and larper_pc_end >= 0.0 and time_left > larper_pc_end


## (larpeur) Assis devant son PC rendu : demande a l'hote de lancer ses larper_window secondes.
func larper_sat_down() -> void:
	if is_larper and larper_unlocked and larper_pc_end < 0.0 and not _pc_start_asked:
		_pc_start_asked = true
		_req_larper_seated.rpc_id(1)


## L'hote peut lancer la partie, meme si un joueur absent n'est pas pret (all_ready).
func can_start() -> bool:
	return Net.is_host() and phase == Phase.LOBBY and not resuming and Net.players.size() >= rules.min_players


## Tout le monde est pret dans le lobby (l'hote compte comme pret : c'est lui qui lance).
func all_ready() -> bool:
	return Net.player_ids().all(func(id: int) -> bool: return id == 1 or Net.is_ready(id))


func score_of(id: int) -> int:
	return int(scores.get(id, 0))


## Joueurs tries du meilleur score au moins bon.
func ranking() -> Array[int]:
	var ids := Net.player_ids()
	ids.sort_custom(func(a: int, b: int) -> bool: return score_of(a) > score_of(b))
	return ids


## Le filtre de gros mots de l'hote est actif pour cette partie (listes du jeu, quand le
## filtre de Steam n'est pas la : voir TextFilter).
func filters_profanity() -> bool:
	return rules.profanity_filter if not Net.is_active() or Net.is_host() else _host_profanity_filter


## Le telephone montre les notes pendant les exposes (reglage de l'hote, rules.phone_notes).
## Copie a part chez les invites : leurs propres reglages, s'ils hebergent ensuite, restent intacts.
func shows_phone_notes() -> bool:
	return rules.phone_notes if not Net.is_active() or Net.is_host() else _host_phone_notes


## Texte ecrit par un joueur, tel que le joueur local doit le voir : filtre de Steam (selon ses
## reglages Steam), sinon listes du jeu si l'hote a laisse le filtre actif. `context` :
## TextFilter.Context ; `source_steam_id` : compte Steam de l'auteur, 0 si inconnu.
func clean_text(text: String, context: int = TextFilterScript.Context.CHAT, source_steam_id: int = 0) -> String:
	return TextFilterScript.clean(text, context, source_steam_id)


func hack_cooldown_left(hack_id: StringName) -> float:
	var ready_at := maxi(int(hack_ready_at.get(hack_id, 0)), hack_global_ready_at)
	return maxf(float(ready_at - Time.get_ticks_msec()) / 1000.0, 0.0)


# =============================================================================
# Demandes du joueur local
# =============================================================================

func start_game() -> void:
	if not can_start():
		return
	_load_topics()
	_used_themes.clear()
	var start_scores := {}
	for id in Net.player_ids():
		start_scores[id] = 0
	scores = start_scores
	_stats = {}
	_talk_stats = {}
	_achievements_sent = {}
	_game_parts = {}
	_larper_history = []
	_game_id = randi_range(1, 0x7FFFFFFF)
	Net.forget_departed()
	SteamService.set_lobby_playing(true)
	_rpc_host_rules.rpc(_match_rules())
	_begin_round(0)


## (hote) bouton Lancer du lobby : lance le compte a rebours, ou l'annule s'il tourne deja.
func toggle_start_countdown() -> void:
	if not Net.is_host() or phase != Phase.LOBBY:
		return
	if start_countdown > 0.0:
		_rpc_countdown.rpc(0.0)
	elif can_start():
		_start_forced = not all_ready()
		_rpc_countdown.rpc(START_COUNTDOWN)


## (hote) passe a la suite depuis l'ecran de resultats ou l'ecran final.
func host_continue() -> void:
	if not Net.is_host():
		return
	if phase == Phase.RESULTS:
		_after_results()
	elif phase == Phase.FINAL:
		_return_to_lobby()


## (hote) regle le nombre de manches depuis le lobby, garde pour les prochaines parties.
func set_rounds(count: int, save: bool = true) -> void:
	if Net.is_host() and phase == Phase.LOBBY:
		_rpc_config.rpc(clampi(count, 1, 10), rules.profanity_filter, is_lobby_public(), game_mode())
		if save:
			_save_settings()


## (hote) mode de jeu choisi dans le lobby : classique, "Larper + Accomplice" ou "Teams".
func set_game_mode(mode: Mode) -> void:
	if Net.is_host() and phase == Phase.LOBBY:
		rules.accomplice_mode = mode == Mode.ACCOMPLICE
		rules.team_mode = mode == Mode.TEAMS
		_save_settings()
		_rpc_config.rpc(rounds_total, rules.profanity_filter, is_lobby_public(), mode)


## Le mode de jeu du salon, tel que l'hote l'a choisi (les invites l'apprennent par _rpc_config).
func game_mode() -> Mode:
	if Net.is_active() and not Net.is_host():
		return _host_mode
	return Mode.ACCOMPLICE if rules.accomplice_mode else Mode.TEAMS if rules.team_mode else Mode.CLASSIC


func accomplice_mode_on() -> bool:
	return game_mode() == Mode.ACCOMPLICE


## (hote) choisit son role pour les prochaines manches, pour tester avec des bots.
func set_test_role(role: TestRole) -> void:
	test_role = role
	config_changed.emit()


## (mode complice, WRITE) envoie la question ecrite par le joueur local et son theme.
func submit_question(question_text: String) -> void:
	topic_sent = true
	_req_accomplice_question.rpc_id(1, question_text)


## (mode complice, ANSWERS) envoie toutes ses reponses (a chaque ajout) ; `done` : il a valide.
func submit_answers(answers: PackedStringArray, done: bool) -> void:
	my_answers = answers
	answers_sent = done
	_req_answers.rpc_id(1, answers, done)


## Tape son code du Wi-Fi (lu sur un routeur). Vrai s'il est bon : le joueur a de nouveau internet.
func join_wifi(code: String) -> bool:
	var mine := str(wifi_codes.get(multiplayer.get_unique_id(), ""))
	if mine.is_empty() or code.replace(" ", "") != mine:
		return false
	wifi_connected = true
	wifi_changed.emit()
	_req_wifi_back.rpc_id(1)
	return true


## (RESEARCH) Secondes avant que les codes changent de routeur : le meme chrono chez tous.
func wifi_shuffle_left() -> float:
	return rules.wifi_shuffle_time - fmod(phase_duration - time_left, rules.wifi_shuffle_time)


## Chance de perdre le Wi-Fi apres son hits-ieme hack de la recherche (0 a 1).
func wifi_drop_chance(hits: int) -> float:
	return clampf(rules.wifi_drop_chance_per_hack * hits, 0.0, rules.wifi_drop_chance_max)


## Definition d'un hack : celles du catalogue, plus la perte du Wi-Fi (hors catalogue).
func hack_def(hack_id: StringName) -> HackDef:
	if hack_id == WIFI_DROP:
		return load(WIFI_DROP_PATH) as HackDef
	return catalog.find(hack_id)


## (WRITE : sujet ou question ; ANSWERS : reponse en cours) ce que le joueur local tape, sans
## l'envoyer : l'hote le prend a la fin du chrono s'il n'a rien valide. Envoye au plus toutes les
## DRAFT_INTERVAL s (_process).
func send_draft(text: String) -> void:
	if text != _draft_text:
		_draft_text = text
		_draft_dirty = true


## (RESEARCH) Pret ou plus pret : quand tous les joueurs le sont, la recherche finit.
func set_research_ready(on: bool) -> void:
	_req_research_ready.rpc_id(1, on)


## (mode player_topics) envoie le sujet ecrit par le joueur local.
func submit_topic(text: String) -> void:
	topic_sent = true
	_req_topic.rpc_id(1, text)


## (larpeur) lance le hack `hack_id` sur `target_id`, depuis sa console (HackConsole).
func request_hack(target_id: int, hack_id: StringName) -> void:
	_req_hack.rpc_id(1, target_id, String(hack_id))


## (expert) envoie la place de ses fenetres (ScreenState.make_layout). L'hote la transmet
## au larpeur, et a lui seul. Sans garantie d'arrivee : la suivante la remplace.
func send_screen_layout(layout: PackedInt32Array) -> void:
	if phase == Phase.RESEARCH and not is_larper:
		_req_screen_layout.rpc_id(1, layout)


## (expert) envoie le contenu de son ecran (ScreenState.make_page), au larpeur seulement.
func send_screen_page(page: Dictionary) -> void:
	if phase == Phase.RESEARCH and not is_larper:
		_req_screen_page.rpc_id(1, page)


## (expert regarde en grand pendant un hack) envoie une petite image JPEG de son ecran et
## la place de sa souris (0..1) : le larpeur voit le hack et comment on s'en debat.
func send_hack_frame(jpg: PackedByteArray, cursor: Vector2) -> void:
	if phase == Phase.RESEARCH and not is_larper and watched:
		_req_hack_frame.rpc_id(1, jpg, cursor)


## (mode equipes) envoie a ses coequipiers ce qui change sur l'ordinateur partage (voir
## team_screen). Souris et fenetres sans garantie d'arrivee (la suivante remplace), le reste fiable.
func send_team_screen(kind: StringName, value: Variant) -> void:
	if phase != Phase.RESEARCH or teammates().is_empty():
		return
	if kind == &"cursor" or kind == &"layout":
		_req_team_live.rpc_id(1, String(kind), value)
	else:
		_req_team_event.rpc_id(1, String(kind), value)


## Valeur d'ecran partage relue (elle vient du reseau), ou null si elle est invalide.
static func team_value(kind: String, value: Variant) -> Variant:
	match kind:
		"cursor":
			if value is Vector2 and (value as Vector2).is_finite():
				return (value as Vector2).clamp(-Vector2.ONE, Vector2.ONE)
		"layout":
			if not ScreenStateScript.read_layout(value).is_empty():
				return value
		"url":
			if value is String and (value as String).length() <= MAX_TEAM_URL:
				return value
		"deck":
			return SlideDeckScript.clean(value, false)
	return null


## (larpeur) regarde l'ecran d'un joueur en grand (0 : plus personne). Ce joueur
## envoie alors la place de ses fenetres plus souvent.
func watch_screen(player_id: int) -> void:
	_req_watch.rpc_id(1, player_id)


func end_talk() -> void:
	_req_end_talk.rpc_id(1)


func submit_vote(ranking_ids: Array, suspect_id: int) -> void:
	has_voted = true
	_req_vote.rpc_id(1, ranking_ids, suspect_id)


## (JUDGE, spectateur) l'orateur a-t-il tenu son defi ?
func judge_challenge(done: bool) -> void:
	has_judged = true
	_req_judge.rpc_id(1, done)


func send_stroke(points: PackedVector2Array, color_index: int, width: float, begins: bool) -> void:
	_req_stroke.rpc_id(1, points, color_index, width, begins)


func clear_whiteboard() -> void:
	_req_clear_whiteboard.rpc_id(1)


## (orateur) Clic suivant (1) ou precedent (-1) sur l'ecran geant : la zone suivante, puis la
## diapositive suivante (SlideDeck.next_position).
func turn_slide(direction: int) -> void:
	if not talk_slides.is_empty():
		var target := SlideDeckScript.next_position(talk_slides, talk_slide, talk_build, direction)
		if target != Vector2i(talk_slide, talk_build):
			_req_turn_slide.rpc_id(1, target.x, target.y)


## (orateur) Ses diapositives, avec leurs images, pour l'ecran geant. Zones de texte vides et
## images jamais arrivees laissees de cote ; une diapositive sans rien ni fond colore aussi.
func _send_talk_slides() -> void:
	var deck: Array = []
	for slide: Dictionary in slides:
		var zones: Array = []
		for zone: Dictionary in slide.get("zones", []):
			if zone.get("kind") == "image" and slide_images.has(str(zone.get("image", ""))):
				zones.append({"kind": "image", "rect": zone["rect"], "jpg": slide_images[str(zone["image"])]})
			elif zone.get("kind") == "text" and not str(zone.get("text", "")).strip_edges().is_empty():
				zones.append(zone)
		if not zones.is_empty() or int(slide.get("bg", 0)) != 0:
			deck.append({"bg": slide.get("bg", 0), "transition": slide.get("transition", 0), "zones": zones})
	if phase == Phase.TALK_INTRO and is_local_speaker() and not deck.is_empty():
		_req_talk_slides.rpc_id(1, deck)


## Position du joueur local dans la salle de conference (voir le signal player_moved).
func send_move(position: Vector3, yaw: float, pitch: float, seated: bool) -> void:
	_req_move.rpc_id(1, position, yaw, pitch, seated)


## Position d'un meuble mobile (MovableProp) que le joueur local mene.
func send_prop(index: int, place: Transform3D) -> void:
	_req_prop.rpc_id(1, index, place)


## Le joueur local coupe l'enceinte, ici et chez les autres.
func send_speaker_stop() -> void:
	_mp3_upload += 1  # un MP3 en cours d'envoi s'arrete
	_req_speaker_stop.rpc_id(1)


## Le joueur local fait jouer un MP3 a l'enceinte (salons prives seulement, voir
## is_lobby_public) : envoye par morceaux, sans saturer la connexion.
func send_speaker_mp3(data: PackedByteArray) -> void:
	_mp3_upload += 1
	var upload := _mp3_upload
	for offset in range(0, data.size(), MP3_CHUNK_BYTES):
		if upload != _mp3_upload or not Net.is_active():
			return  # un autre son a ete choisi, ou on a quitte la partie
		var last := offset + MP3_CHUNK_BYTES >= data.size()
		_req_speaker_mp3.rpc_id(1, offset, data.slice(offset, offset + MP3_CHUNK_BYTES), last)
		await get_tree().create_timer(MP3_CHUNK_INTERVAL).timeout


## Un MP3 lisible, ou null. Les octets viennent d'un autre joueur : on verifie l'en-tete
## (ID3, ou synchro de trame MPEG) avant de le donner au decodeur.
static func mp3_stream(data: PackedByteArray) -> AudioStreamMP3:
	if data.size() < 4 or data.size() > MAX_MP3_BYTES:
		return null
	var id3 := data[0] == 0x49 and data[1] == 0x44 and data[2] == 0x33
	var frame_sync := data[0] == 0xFF and (data[1] & 0xE0) == 0xE0
	if not id3 and not frame_sync:
		return null
	var stream := AudioStreamMP3.load_from_buffer(data)
	return stream if stream != null and stream.get_length() > 0.0 else null


## Salon ouvert au matchmaking (Steam public). L'hote le sait, les autres l'apprennent par _rpc_config.
func is_lobby_public() -> bool:
	return SteamService.lobby_public if Net.is_host() else _host_lobby_public


## (hote) ouvre le salon au matchmaking ou le reserve aux amis, et le dit a tous.
func set_lobby_public(public: bool) -> void:
	SteamService.set_lobby_public(public)
	if Net.is_host():
		_rpc_config.rpc(rounds_total, rules.profanity_filter, public, game_mode())


## (dev, hote) Scene de test des buzzers : seul l'orateur local peut finir l'expose avant
## le chrono (les bots ne le font plus).
var debug_hold_talk := false


## (dev, hote) Fait buzzer un joueur comme s'il avait appuye (bots de la scene de test).
func debug_buzz(player_id: int) -> void:
	if OS.is_debug_build() and Net.is_host():
		_accept_buzz(player_id)


## Points de buzzer gagnes par `player_id` comme orateur pendant la manche (connus de l'hote).
func buzz_points(player_id: int) -> int:
	return roundi(float(_buzz_points.get(player_id, 0.0)))


## Secondes de question qu'il reste a `player_id` pour l'expose en cours.
func question_time_left(player_id: int) -> float:
	return float(question_left.get(player_id, QUESTION_TIME))


## Secondes avant que `player_id` puisse relever la main (QUESTION_COOLDOWN), 0 s'il peut.
func question_cooldown_left(player_id: int) -> float:
	if not _hand_down_at.has(player_id):
		return 0.0
	return maxf(QUESTION_COOLDOWN - (Time.get_ticks_msec() - int(_hand_down_at[player_id])) / 1000.0, 0.0)


## Le joueur local (spectateur) leve la main (le chrono s'arrete) ou la baisse.
func ask_question(raise: bool) -> void:
	_req_question.rpc_id(1, raise)


## Le joueur local (spectateur) appuie sur son buzzer : il veut que l'expose s'arrete.
func buzz() -> void:
	_req_buzz.rpc_id(1)


## (larpeur) Vrai quand son telephone a ses applis (PC) : pendant les exposes.
func has_phone_powers() -> bool:
	return is_larper and phase == Phase.TALK


## (larpeur) Peut tourner son telephone pour chercher son sujet sur son PC : pendant les exposes
## des autres avant le sien, tant qu'il a de la batterie. Pas en equipe : il a deja cherche.
func can_research_on_phone() -> bool:
	return has_phone_powers() and phone_battery > 0.0 and talk_order.find(Net.local_id()) > talk_index \
		and teammates().is_empty()


## (larpeur, une fois par manche) Echange les sujets de deux joueurs, pas leurs notes.
func swap_subjects(first_id: int, second_id: int) -> void:
	_req_swap_subjects.rpc_id(1, first_id, second_id)


## Joueurs dont le sujet peut encore etre echange : ceux qui passeront apres l'orateur en cours.
func swappable_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(talk_order.slice(talk_order.find(speaker_id) + 1).filter(func(id: int) -> bool: return id in active_ids()))
	return ids


## Le joueur local est l'orateur, et le sujet annonce n'est pas celui qu'il a prepare.
func is_subject_swapped() -> bool:
	return is_local_speaker() and not subject.is_empty() and speaker_subject != subject


## Les spectateurs de l'expose en cours : tous les joueurs sauf l'orateur (et sauf ceux qui
## attendent la manche suivante, is_spectator : ils ne buzzent ni ne jugent).
func audience() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(active_ids().filter(func(id: int) -> bool: return id != speaker_id))
	return ids


## Les spectateurs qui n'ont pas encore buzze.
func unbuzzed() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(audience().filter(func(id: int) -> bool: return id not in buzzed))
	return ids


## (DEBATE) vitesse du chrono : 1 sans buzz, rules.debate_max_speed quand tout le monde a buzze.
## Calculee pareil chez tous a partir de `buzzed` : les chronos restent d'accord.
func debate_speed() -> float:
	if phase != Phase.DEBATE or audience().is_empty():
		return 1.0
	var share := float(audience().size() - unbuzzed().size()) / audience().size()
	return lerpf(1.0, maxf(rules.debate_max_speed, 1.0), share)


## Tout le public a buzze : l'expose est fini, lumieres rouges avant la suite (chez tous).
func is_buzzed_out() -> bool:
	return phase == Phase.TALK and not audience().is_empty() and unbuzzed().is_empty()


## (larpeur, Larper's Choice) choisit l'evenement de la manche, index dans TalkEvents.DEFS.
func pick_event(index: int) -> void:
	_req_pick_event.rpc_id(1, index)


## Le joueur local lance un objet. Il l'affiche lui-meme tout de suite : l'hote ne previent
## que les autres.
func send_throw(item_id: StringName, origin: Vector3, velocity: Vector3) -> void:
	_req_throw.rpc_id(1, String(item_id), origin, velocity)


## Previent les autres que le joueur local sort (ou range) son telephone, et s'il le tient tourne.
func send_phone(raised: bool, sideways: bool = false) -> void:
	_req_phone.rpc_id(1, raised, sideways)


## Ajoute un message au chat du direct, sur cette machine seulement.
## C'est le point d'entree a utiliser pour brancher un chat externe (Twitch...).
func post_chat(author: String, text: String, color: Color = Color.WHITE) -> void:
	chat_message.emit(author, text, color)


# =============================================================================
# Hote : deroulement
# =============================================================================

func on_player_joined(id: int) -> void:
	_rpc_config.rpc_id(id, rounds_total, rules.profanity_filter, is_lobby_public(), game_mode())
	if resuming:
		_rpc_resuming.rpc_id(id, true)
	elif phase != Phase.LOBBY:
		_rpc_host_rules.rpc_id(id, _match_rules())


## `spectator` : il ne jouait pas la manche (elimine, ou revenu trop tard), il n'y a pas de place a garder.
func on_player_left(id: int, spectator: bool = false) -> void:
	if phase == Phase.LOBBY:
		return
	var order_index := _talk_order.find(id)
	if not spectator:
		# Coupe pendant l'annonce de son expose : il n'a pas encore parle, il repassera.
		var spoken := phase in [Phase.TALK_INTRO, Phase.TALK, Phase.JUDGE, Phase.VOTE, Phase.RESULTS] \
			and (order_index < talk_index or (order_index == talk_index and phase != Phase.TALK_INTRO))
		_seats[id] = {"order": order_index, "spoken": spoken, "left_at": Time.get_ticks_msec()}
	_srv_offline.erase(id)  # revenu, il a de nouveau le Wi-Fi
	_srv_drop_at.erase(id)
	_talk_order.erase(id)
	if order_index >= 0 and order_index <= talk_index:
		talk_index -= 1  # la liste se decale : l'orateur suivant garde son tour
	_votes.erase(id)
	_judges.erase(id)
	# Les spectateurs ne comptent pas : une manche ne se joue pas seul.
	if active_ids().size() < 2:
		_return_to_lobby()
		return
	match phase:
		Phase.TALK_INTRO, Phase.TALK:
			if id == asker:
				_rpc_question.rpc(0, time_left, question_left)
			if id == speaker_id:
				_start_next_talk()
			else:
				_check_all_buzzed()
		Phase.JUDGE:
			if id == speaker_id:
				_start_next_talk()
			else:
				_check_all_judged()
		Phase.VOTE:
			_check_all_voted()
		Phase.WRITE:
			_check_all_written()
		Phase.ANSWERS:
			_check_all_answered()


# --- L'hote est parti : la partie continue chez un autre (Net._migrate) -------------

## Reglages de l'hote dont depend la suite de la partie. Rien de secret : ni role, ni sujet.
func _match_rules() -> Dictionary:
	var timers := {}
	for rule in TIMER_RULES:
		timers[rule] = rules.get(rule)
	var cooldowns := {}
	for hack in catalog.hacks:
		if hack != null:
			cooldowns[String(hack.id)] = hack.cooldown
	return {"timers": timers, "cooldowns": cooldowns, "disabled": _disabled_topics.keys(),
		"player_topics": rules.player_topics, "phone_notes": rules.phone_notes}


## (invite) Ce qu'il faut pour reprendre la partie. Les roles et les sujets de la manche en cours
## ne sont connus que de l'hote parti (les envoyer trahirait le larpeur) : la manche repart au debut.
func match_snapshot() -> Dictionary:
	var done := phase == Phase.RESULTS
	return {
		"round": round_index + (1 if done else 0), "rounds": rounds_total, "mode": _host_mode,
		# Premiere manche : les points encore affiches sont ceux de la partie d'avant.
		"scores": scores.duplicate() if round_index > 0 or done else {},
		"parts": _game_parts.duplicate(true), "larpers": _larper_history.duplicate(true),
		"filter": _host_profanity_filter, "public": _host_lobby_public, "rules": _host_rules.duplicate(true),
	}


## (nouvel hote) Avant d'ouvrir la session : la partie de `saved`, et ses reglages le temps de la
## finir (les notres reviennent avec _load_rules). `my_old_id` : notre id chez l'hote parti.
func prepare_resume(saved: Dictionary, my_old_id: int) -> void:
	_resume = saved
	_resume_left = RESUME_WAIT
	resuming = true
	_borrowed_rules = true
	var from: Dictionary = saved.get("rules", {})
	for rule: String in from.get("timers", {}):
		if rule in TIMER_RULES:
			rules.set(rule, maxf(float(from["timers"][rule]), rule_minimum(rule)))
	for hack in catalog.hacks:
		if hack != null:
			hack.cooldown = maxf(float((from.get("cooldowns", {}) as Dictionary).get(String(hack.id), hack.cooldown)), 0.0)
	_disabled_topics.clear()
	for key: Variant in from.get("disabled", []):
		_disabled_topics[str(key)] = true
	rules.player_topics = bool(from.get("player_topics", rules.player_topics))
	rules.phone_notes = bool(from.get("phone_notes", rules.phone_notes))
	rules.accomplice_mode = saved["mode"] == Mode.ACCOMPLICE
	rules.team_mode = saved["mode"] == Mode.TEAMS
	rules.profanity_filter = saved["filter"]
	_host_lobby_public = saved["public"]
	rules.rounds = clampi(int(saved["rounds"]), 1, 10)
	rounds_total = rules.rounds
	scores = saved["scores"]
	_game_parts = saved["parts"]
	_larper_history = saved["larpers"]
	# shortcut: les statistiques des etoiles bonus et les themes deja joues restent chez l'hote
	# parti ; a envoyer aux invites si leur absence se remarque.
	_stats = {}
	_talk_stats = {}
	_achievements_sent = {}
	_used_themes.clear()
	transfer_player(1, Net.OLD_HOST_ID)
	transfer_player(my_old_id, 1)


## (nouvel hote) Tout le monde est revenu, ou l'attente est finie : la manche repart. Seul, on
## reste au lobby.
func _finish_resume() -> void:
	var next := int(_resume["round"])
	_resume = {}
	if Net.players.size() < 2:
		_rpc_resuming.rpc(false)
		_return_to_lobby()
		return
	_game_id = randi_range(1, 0x7FFFFFFF)
	_load_topics()
	_rpc_host_rules.rpc(_match_rules())
	print("[game] partie reprise, manche %d" % next)
	if next < rules.rounds:
		_begin_round(next)
	else:
		round_index = rules.rounds - 1
		_after_results()


## (hote) Ce joueur, parti sous cet id, reprend la manche en cours s'il revient maintenant. En
## WRITE la manche n'a pas commence : tout le monde peut la jouer.
func can_resume(old_id: int) -> bool:
	return phase == Phase.WRITE or resuming or _seats.has(old_id)


## (hote) Joueurs partis depuis moins de RETURN_GRACE secondes et attendus dans la manche.
func _expected_back() -> Array[int]:
	var ids: Array[int] = []
	for id: int in _seats:
		if Time.get_ticks_msec() - int(_seats[id]["left_at"]) < RETURN_GRACE * 1000.0:
			ids.append(id)
	return ids


## (hote) Un joueur parti en route revient sous un nouvel id de pair (Net._register) : il
## retrouve ses points, ses stats et sa place dans l'historique, et recoit l'etat de la phase
## en cours pour y arriver sans attendre la suivante. Parti pendant cette manche, il la reprend
## (can_resume). En FINAL, il arrive simplement au lobby.
func on_player_rejoined(id: int, old_id: int) -> void:
	var seat: Dictionary = _seats.get(old_id, {})
	_seats.erase(old_id)
	transfer_player(old_id, id)
	if phase in [Phase.LOBBY, Phase.FINAL]:
		return
	# Vue en grand du larpeur : elle ne survit ni a son retour ni a celui du joueur regarde.
	if id == _larper_id or _srv_watched_id == old_id:
		if Net.players.has(_srv_watched_id):
			_rpc_watched.rpc_id(_srv_watched_id, false)
		_srv_watched_id = 0
	if not seat.is_empty():
		_restore_talk(id, seat)
	var state := _public_state()
	if not is_spectator(id):
		state["me"] = _private_state(id)
	_rpc_rejoin.rpc_id(id, state)
	# Les autres le connaissent sous son ancien id (vote, resultats, larpeur a couvrir).
	for other: int in Net.players:
		if other != id:
			_rpc_player_returned.rpc_id(other, old_id, id, talks)


## (hote) Remet le joueur revenu dans l'ordre des exposes (sans toucher a l'orateur en cours) et
## dans la liste du vote.
func _restore_talk(id: int, seat: Dictionary) -> void:
	var order := int(seat["order"])
	if order >= 0 and id not in _talk_order:
		if phase in [Phase.TALK_INTRO, Phase.TALK, Phase.JUDGE] and bool(seat["spoken"]):
			_talk_order.push_front(id)
			talk_index += 1  # la liste se decale : l'orateur suivant garde son tour
		elif phase in [Phase.TALK_INTRO, Phase.TALK, Phase.JUDGE]:
			_talk_order.insert(clampi(order, talk_index + 1, _talk_order.size()), id)
		else:
			_talk_order.insert(mini(order, _talk_order.size()), id)
	if phase == Phase.VOTE and not talks.any(func(talk: Dictionary) -> bool: return int(talk["id"]) == id):
		# Copie : sur l'hote, l'ecran de vote lit la meme liste.
		talks = talks + [{"id": id, "subject": "" if debate else str((_assignments.get(id, {}) as Dictionary).get("name", ""))}]


## (hote) Ce que seul ce joueur sait de la manche, pour la lui rendre a son retour (_rpc_rejoin).
func _private_state(id: int) -> Dictionary:
	var now := Time.get_ticks_msec()
	var larper := id == _larper_id and phase != Phase.WRITE
	var mine: Dictionary = _assignments.get(id, {}) if phase not in [Phase.WRITE, Phase.ANSWERS] else {}
	var covers := accomplice_round and id == _accomplice_id and phase != Phase.ANSWERS
	# Larpeur sans equipe ni PC (voir _start_round) : pas de sujet avant le debut des exposes.
	if larper and not accomplice_round and teams.is_empty() and rules.larper_window <= 0.0 \
			and phase in [Phase.INTRO, Phase.RESEARCH]:
		mine = {}
	var state := {
		"larper": larper,
		# Sujet echange : on lui rend celui qu'il a prepare (ses notes y sont attachees).
		"subject": str(mine.get("prepared", mine.get("name", ""))), "wiki": str(mine.get("wiki", "")),
		"theme": "" if phase == Phase.WRITE or (accomplice_round and larper) else _round_theme,
		"question": _round_question if accomplice_round and not larper and phase != Phase.WRITE else "",
		"covers": _larper_id if covers else 0,
		"larper_topic": str((_assignments.get(_larper_id, {}) as Dictionary).get("name", "")) if covers else "",
		"topic_sent": phase == Phase.WRITE and _written.has(id),
		"answers": PackedStringArray(_answers.get(id, [])) if accomplice_round else PackedStringArray(),
		"answers_sent": _answers_done.has(id),
		"judged": _judges.has(id),
	}
	if larper:
		# Recharges en secondes restantes : l'horloge de chaque machine est differente.
		var cooldowns := {}
		for hack_id: String in _srv_hack_ready:
			cooldowns[hack_id] = maxi(int(_srv_hack_ready[hack_id]) - now, 0)
		state.merge({"unlocked": _larper_unlock_sent, "cooldowns": cooldowns,
			"global_cooldown": maxi(_srv_hack_global_ready - now, 0), "hacked": _srv_hacked.keys(),
			"powers": _srv_powers_used.keys()})
	return state


## (hote) Tout ce qui est compte sous l'ancien id d'un joueur passe a `new_id`.
func transfer_player(old_id: int, new_id: int) -> void:
	if old_id == new_id or old_id == 0:
		return
	for table: Dictionary in [_stats, _game_parts, _assignments, _images, _buzz_points, _challenge_points,
			_debate_parts, _answers, _answers_done, _written, _judges, _srv_ammo, _talk_stats, _srv_hits]:
		_rename_key(table, old_id, new_id)
	_srv_hacked.erase(old_id)  # son ecran repart de zero
	_srv_seated.erase(old_id)
	_debate_suspects = _renamed(_debate_suspects, old_id, new_id)
	_votes = _renamed(_votes, old_id, new_id)
	_larper_history = _renamed(_larper_history, old_id, new_id)
	if _larper_id == old_id:
		_larper_id = new_id
	if _accomplice_id == old_id:
		_accomplice_id = new_id
	_rename_public(old_id, new_id)


## Ce que tout le monde sait de la manche et qui designe un joueur par son id.
func _rename_public(old_id: int, new_id: int) -> void:
	_rename_key(scores, old_id, new_id)
	_rename_key(question_left, old_id, new_id)
	_rename_key(debate_subjects, old_id, new_id)
	for drawings in Whiteboard.album:
		_rename_key(drawings, old_id, new_id)
	talks = talks.map(func(talk: Dictionary) -> Dictionary:
		return {"id": new_id if int(talk["id"]) == old_id else int(talk["id"]), "subject": talk["subject"]})
	teams = _renamed(teams, old_id, new_id)
	for key: String in ["larper", "accomplice"]:
		if int(results.get(key, 0)) == old_id:
			results[key] = new_id
	for key: String in ["subjects", "talk_points", "rank_votes", "suspect_votes", "finders", "gains", "parts"]:
		if results.has(key):
			results[key] = _renamed(results[key], old_id, new_id, key in ["rank_votes", "suspect_votes", "finders"])
	var at := buzzed.find(old_id)
	if at >= 0:
		buzzed[at] = new_id
	at = talk_order.find(old_id)  # carte d annonce des orateurs
	if at >= 0:
		talk_order[at] = new_id
	if speaker_id == old_id:
		speaker_id = new_id
	if voted_out == old_id:
		voted_out = new_id


static func _rename_key(table: Dictionary, old_id: int, new_id: int) -> void:
	if table.has(old_id):
		table[new_id] = table[old_id]
		table.erase(old_id)


## Copie de `value` (dictionnaires et listes imbriques) ou l'id d'un joueur est remplace, dans les
## cles, et dans les valeurs si `in_values` (a eviter pour des points, qui sont aussi des nombres).
static func _renamed(value: Variant, old_id: int, new_id: int, in_values: bool = true) -> Variant:
	if value is Dictionary:
		var renamed := {}
		for key: Variant in value:
			renamed[new_id if key is int and int(key) == old_id else key] = _renamed(value[key], old_id, new_id, in_values)
		return renamed
	if value is Array:
		var list: Array = (value as Array).duplicate()
		for i in list.size():
			list[i] = _renamed(list[i], old_id, new_id, in_values)
		return list
	return new_id if in_values and value is int and int(value) == old_id else value


## (hote) Etat public de la partie, celui que tout le monde a deja (voir _rpc_phase), pour
## un joueur qui arrive en cours de route.
func _public_state() -> Dictionary:
	return {
		"phase": phase, "time_left": time_left, "duration": phase_duration,
		"round": round_index, "rounds": rounds_total, "scores": scores, "lang": content_lang,
		"event": round_event, "wheel": wheel_events, "chosen": chosen_event, "teams": teams,
		"talk_index": talk_index, "talk_count": talk_count, "talk_order": talk_order, "speaker": speaker_id, "subject": speaker_subject,
		"image": _images.get(speaker_id, PackedByteArray()), "talks": talks, "picks": vote_picks,
		"results": results, "buzzed": buzzed, "phone_notes": rules.phone_notes,
		"accomplice": accomplice_round, "debate": debate, "out": voted_out,
		"debate_subjects": debate_subjects,
		"asker": asker, "question_left": question_left,
		"slides": talk_slides, "slide": talk_slide, "build": talk_build,
		"wifi": wifi_codes, "routers": wifi_routers,
		"larper_at": larper_pc_at, "larper_end": larper_pc_end, "larper_window": rules.larper_window,
	}


## Tous les themes de la langue de l'hote (et de topics_custom.txt), sans aucun filtre.
func topic_entries() -> Array:
	# Langue du salon (reglage de l'hote, Net.lobby_lang). Sans sujets dans cette langue,
	# toute la partie (sujets, recherche) passe en anglais.
	var lang := Net.lobby_lang if not Net.lobby_lang.is_empty() else Profile.language
	content_lang = lang if FileAccess.file_exists(TOPICS_PATH % lang) else "en"
	var topics_path := TOPICS_PATH % content_lang
	var entries: Array = []
	if FileAccess.file_exists(topics_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(topics_path))
		if parsed is Dictionary:
			entries.append_array((parsed as Dictionary).get("themes", []))
	if FileAccess.file_exists(CUSTOM_TOPICS_PATH):
		entries.append_array(parse_custom_topics(FileAccess.get_file_as_string(CUSTOM_TOPICS_PATH), content_lang))
	return entries.filter(func(entry: Variant) -> bool: return entry is Dictionary)


func _load_topics() -> void:
	_themes = []
	for entry: Dictionary in topic_entries():
		var theme_id := str(entry.get("id", ""))
		if not is_topic_enabled(topic_key(theme_id)):
			continue
		var subjects: Array = (entry.get("subjects", []) as Array).filter(func(s: Dictionary) -> bool:
			return is_topic_enabled(topic_key(theme_id, str(s["name"]))))
		if subjects.size() >= Net.players.size():
			var kept := entry.duplicate()
			kept["subjects"] = subjects
			_themes.append(kept)
	if _themes.is_empty():
		push_warning("Aucun theme utilisable (langue %s, reglages du lobby) : theme de secours." % content_lang)
		_themes = [_fallback_theme()]


# =============================================================================
# Reglages de partie choisis par l'hote dans le lobby (enregistres sur sa machine)
# =============================================================================

## Durees reglables (proprietes de GameRules, en secondes).
const TIMER_RULES: PackedStringArray = ["write_time", "intro_time", "research_time", "larper_window", "talk_intro_time",
	"talk_time", "judge_time", "vote_time", "answers_time", "debate_time", "results_time", "hack_global_cooldown"]
const SETTINGS_PATH := "user://game_settings.cfg"
## Tests entre amis : l'hote y ajoute une ligne par manche classique ou en equipes (catch_row).
const CATCH_LOG_PATH := "user://catch_log.csv"
const CATCH_LOG_HEADER := "date,game,round,mode,players,accusers,caught,catch_rate,chance,seconds"
## Version des reglages enregistres. Avant la 2, toutes les durees etaient ecrites, meme
## celles jamais touchees : les anciennes valeurs par defaut (OLD_TIMER_DEFAULTS) sont
## ignorees au chargement pour que les nouvelles s'appliquent.
const SETTINGS_VERSION := 2
const OLD_TIMER_DEFAULTS := {"larper_window": 30.0, "vote_time": 60.0, "talk_time": 90.0, "hack_global_cooldown": 4.0}


## Cle d'un theme (`subject_name` vide) ou d'un sujet. Les sujets sont propres a une langue.
static func topic_key(theme_id: String, subject_name: String = "") -> String:
	return theme_id if subject_name.is_empty() else "%s/%s" % [theme_id, subject_name]


func is_topic_enabled(key: String) -> bool:
	return not _disabled_topics.has(key)


func set_topic_enabled(key: String, enabled: bool) -> void:
	if enabled:
		_disabled_topics.erase(key)
	else:
		_disabled_topics[key] = true
	_save_settings()


func set_rule(rule: String, seconds: float) -> void:
	if rule in TIMER_RULES:
		rules.set(rule, maxf(seconds, rule_minimum(rule)))
		_save_settings()


## Une phase de 0 s ne finirait jamais (Game._process ignore un chrono a 0) : 1 s minimum.
static func rule_minimum(rule: String) -> float:
	return 0.0 if rule in ["larper_window", "hack_global_cooldown"] else 1.0


func set_player_topics(enabled: bool) -> void:
	rules.player_topics = enabled
	_save_settings()


## Filtre de gros mots, envoye tout de suite aux joueurs deja la.
func set_profanity_filter(enabled: bool, save: bool = true) -> void:
	rules.profanity_filter = enabled
	if save:
		_save_settings()
	else:
		config_changed.emit()
	if Net.is_host():
		_rpc_config.rpc(rounds_total, enabled, is_lobby_public(), game_mode())


## Notes sur le telephone pendant les exposes. Les invites l'apprennent avec la phase
## INTRO de chaque manche (_start_round) : le reglage ne change qu'au lobby.
func set_phone_notes(enabled: bool) -> void:
	rules.phone_notes = enabled
	_save_settings()


func set_hack_cooldown(hack_id: StringName, seconds: float) -> void:
	var def := catalog.find(hack_id)
	if def != null:
		def.cooldown = maxf(seconds, 0.0)  # en memoire seulement : hack_catalog.tres ne change pas
		_save_settings()


## Remet durees, recharges et themes comme dans les fichiers du jeu.
func reset_settings() -> void:
	var defaults := load(RULES_PATH) as GameRules
	for rule in TIMER_RULES:
		rules.set(rule, defaults.get(rule))
	rules.player_topics = defaults.player_topics
	rules.phone_notes = defaults.phone_notes
	set_profanity_filter(defaults.profanity_filter, false)
	for hack in catalog.hacks:
		if hack != null:
			hack.cooldown = float(_default_cooldowns.get(hack.id, hack.cooldown))
	_disabled_topics.clear()
	_save_settings()


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", SETTINGS_VERSION)
	# Seulement les durees changees par l'hote : les autres suivent les valeurs du jeu.
	var defaults := load(RULES_PATH) as GameRules
	for rule in TIMER_RULES:
		if not is_equal_approx(float(rules.get(rule)), float(defaults.get(rule))):
			cfg.set_value("timers", rule, rules.get(rule))
	for hack in catalog.hacks:
		if hack != null:
			cfg.set_value("hack_cooldowns", String(hack.id), hack.cooldown)
	cfg.set_value("topics", "disabled", PackedStringArray(_disabled_topics.keys()))
	cfg.set_value("topics", "expert_mode", not rules.player_topics)
	cfg.set_value("chat", "profanity_filter", rules.profanity_filter)
	cfg.set_value("talk", "phone_notes", rules.phone_notes)
	cfg.set_value("topics", "accomplice_mode", rules.accomplice_mode)
	cfg.set_value("topics", "team_mode", rules.team_mode)
	cfg.set_value("game", "rounds", rules.rounds)
	cfg.save(SETTINGS_PATH)
	config_changed.emit()


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	var old_file := int(cfg.get_value("meta", "version", 1)) < SETTINGS_VERSION
	for rule in TIMER_RULES:
		var saved := float(cfg.get_value("timers", rule, rules.get(rule)))
		if old_file and OLD_TIMER_DEFAULTS.has(rule) and is_equal_approx(saved, float(OLD_TIMER_DEFAULTS[rule])):
			continue
		rules.set(rule, maxf(saved, rule_minimum(rule)))
	for hack in catalog.hacks:
		if hack != null:
			hack.cooldown = maxf(float(cfg.get_value("hack_cooldowns", String(hack.id), hack.cooldown)), 0.0)
	for key: String in cfg.get_value("topics", "disabled", PackedStringArray()):
		_disabled_topics[key] = true
	# nouvelle cle : les anciennes sauvegardes (player_topics=false par defaut) ne forcent pas l'Expert Mode
	rules.player_topics = not bool(cfg.get_value("topics", "expert_mode", not rules.player_topics))
	rules.profanity_filter = bool(cfg.get_value("chat", "profanity_filter", rules.profanity_filter))
	rules.phone_notes = bool(cfg.get_value("talk", "phone_notes", rules.phone_notes))
	rules.accomplice_mode = bool(cfg.get_value("topics", "accomplice_mode", rules.accomplice_mode))
	rules.team_mode = bool(cfg.get_value("topics", "team_mode", rules.team_mode)) and not rules.accomplice_mode
	rules.rounds = clampi(int(cfg.get_value("game", "rounds", rules.rounds)), 1, 10)


## Liste de themes ecrite a la main (voir l'en-tete de topics_custom.txt) :
## "[Theme]" ouvre un theme, chaque ligne dessous est un sujet, "Nom | Titre wiki" si besoin.
## "@fr Nom" sous un theme : son nom quand la partie est dans cette langue (`lang`).
static func parse_custom_topics(text: String, lang: String = "en") -> Array:
	var themes: Array = []
	for raw: String in text.split("\n"):
		var line := raw.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if line.begins_with("[") and line.ends_with("]"):
			var theme_name := line.substr(1, line.length() - 2).strip_edges()
			themes.append({"id": "custom:" + theme_name, "name": theme_name, "subjects": []})
		elif themes.is_empty():
			continue
		elif line.begins_with("@"):
			var parts := line.substr(1).split(" ", true, 1)
			if parts.size() == 2 and parts[0] == lang:
				themes.back()["name"] = parts[1].strip_edges()
		else:
			var parts := line.split("|", true, 1)
			var subject_name := parts[0].strip_edges()
			var wiki := parts[1].strip_edges() if parts.size() > 1 else subject_name
			(themes.back()["subjects"] as Array).append({"name": subject_name, "wiki": wiki})
	return themes


func _fallback_theme() -> Dictionary:
	var names := ["Death cap", "Jackalope", "Principality of Sealand", "Theremin",
		"Dancing plague of 1518", "Emu War", "Blobfish", "Chindogu"]
	var subjects: Array = []
	for subject_name: String in names:
		subjects.append({"name": subject_name, "wiki": subject_name})
	return {"id": "fallback", "name": "Odd facts", "subjects": subjects}


## Mode player_topics : on fait d'abord ecrire un sujet a chacun (phase WRITE).
func _begin_round(index: int) -> void:
	_round_started_ms = Time.get_ticks_msec()
	# Le mode complice a besoin des sujets ecrits (l'auteur du sujet du larpeur est son complice).
	if not rules.player_topics and not rules.accomplice_mode:
		accomplice_round = false
		_start_round(index)
		return
	Net.end_spectating()  # les joueurs revenus ecrivent eux aussi
	_seats.clear()
	_drafts.clear()
	_written.clear()
	_pending_round = index
	_set_phase(Phase.WRITE, SEAT_TIME + rules.write_time, {"round": index, "rounds": rules.rounds,
		"accomplice": rules.accomplice_mode})


func _check_all_written() -> void:
	if phase == Phase.WRITE and active_ids().all(func(id: int) -> bool: return _written.has(id)):
		_after_write()


## (fin du chrono de WRITE) Qui n'a pas valide son sujet (ou sa question) avec Entree ou le bouton
## garde ce qu'il avait tape (playtest du 2026-12-18).
func _take_drafts() -> void:
	for id: int in _drafts:
		if not _written.has(id) and id in active_ids():
			_written[id] = _drafts[id]
	_drafts.clear()


## (fin de ANSWERS) La reponse en cours de frappe, pas encore ajoutee avec Entree, compte aussi.
func _take_answer_drafts() -> void:
	for id: int in _drafts:
		if id == _larper_id or id not in active_ids():
			continue
		var list: Array = _answers.get(id, [])
		var draft := str(_drafts[id])
		if draft not in list and list.size() < MAX_ANSWERS:
			list.append(draft)
			_answers[id] = list
	_drafts.clear()


func _start_round(index: int) -> void:
	# Les joueurs revenus pendant la manche d'avant (ou pendant WRITE) jouent celle-ci.
	Net.end_spectating()
	_seats.clear()
	var ids := Net.player_ids()
	if Args.has("quit-after"):  # tests automatiques : qui joue chaque manche
		print("[round] %d : %s" % [index, ", ".join(PackedStringArray(ids.map(func(id: int) -> String:
			return "%s=%d" % [Net.player_name(id), score_of(id)])))])
	_votes.clear()
	_buzz_points.clear()
	_challenge_points.clear()
	_debate_parts.clear()
	_debate_suspects.clear()
	_accomplice_id = 0
	_images.clear()
	_srv_hack_ready.clear()
	_srv_hack_global_ready = 0
	_srv_hacked.clear()
	_srv_seated.clear()
	_larper_unlock_sent = false
	_srv_powers_used.clear()
	_srv_ready.clear()
	_srv_watched_id = 0
	_srv_hits.clear()
	_srv_drop_at.clear()
	_srv_offline.clear()

	# Theme : jamais deux fois le meme dans une partie tant qu'il en reste.
	var candidates := _themes.filter(func(t: Dictionary) -> bool: return str(t["id"]) not in _used_themes)
	if candidates.is_empty():
		_used_themes.clear()
		candidates = _themes
	var picked_theme: Dictionary = candidates.pick_random()
	_used_themes.append(str(picked_theme["id"]))

	_pick_larper(ids)

	# Un sujet different par joueur, larpeur compris.
	var subjects: Array = (picked_theme["subjects"] as Array).duplicate()
	subjects.shuffle()
	_assignments.clear()
	for i in ids.size():
		_assignments[ids[i]] = subjects[i % subjects.size()]
	_round_theme = str(picked_theme["name"])
	if phase == Phase.WRITE and not _written.is_empty():
		_round_theme = tr("Players' topics")
		# Cercle melange : chacun recoit le sujet du suivant, donc jamais le sien (2 joueurs mini).
		# Le suivant n'a rien ecrit : on garde le sujet tire dans le theme.
		var ring := ids.duplicate()
		ring.shuffle()
		for i in ring.size():
			var author: int = ring[(i + 1) % ring.size()]
			if _written.has(author):
				_assignments[ring[i]] = {"name": _written[author], "wiki": _written[author], "written": true, "by": author}
	# Mode equipes : toute l'equipe prend le sujet d'un de ses membres, pas ecrit par l'un d'eux si possible.
	var made_teams := make_teams(ids) if rules.team_mode else []
	for team: Array in made_teams:
		var shared: Dictionary = _assignments[team[0]]
		for id: int in team:
			if int((_assignments[id] as Dictionary).get("by", 0)) not in team:
				shared = _assignments[id]
				break
		for id: int in team:
			_assignments[id] = shared

	_talk_order = ids.duplicate()
	_talk_order.shuffle()

	# Le larpeur ne decouvre son sujet qu'au debut des exposes (_on_phase_timeout) : il ne peut pas le
	# chercher ailleurs (son telephone) pendant qu'il hacke. Ensuite, il le cherche sur son telephone
	# tourne, au vu de tous (Phone). Sauf en equipe (son coequipier verrait qu'il ne le connait pas) et
	# si l'hote lui rend son PC (larper_window) pour le chercher. Voir aussi _private_state.
	var hide_larper_subject := made_teams.is_empty() and rules.larper_window <= 0.0
	for id in ids:
		var hidden := id == _larper_id and hide_larper_subject
		_rpc_brief.rpc_id(id, id == _larper_id, _round_theme, "" if hidden else str(_assignments[id]["name"]),
			"" if hidden else str(_assignments[id]["wiki"]), 0, "", "")
	# La roue de la manche : quelques evenements au hasard (lisibles), dont celui tire.
	var wheel := range(TalkEvents.DEFS.size())
	wheel.shuffle()
	wheel = wheel.slice(0, TalkEvents.WHEEL_SLOTS)
	# La fenetre du PC du larpeur tombe n'importe ou dans la recherche.
	var pc_at := randf_range(rules.larper_window, maxf(rules.research_time, rules.larper_window))
	_set_phase(Phase.INTRO, rules.intro_time, {
		"round": index, "rounds": rules.rounds, "scores": scores,
		"larper_window": rules.larper_window, "larper_at": pc_at, "lang": content_lang, "event": wheel.pick_random(), "wheel": wheel,
		"phone_notes": rules.phone_notes, "teams": made_teams, "phone_time": rules.larper_phone_time,
	})
	_fetch_images()


## Larpeur : au hasard parmi tous, celui de la manche d'avant compris : toute regle de tirage
## dirait aux joueurs qui ne peut pas l'etre (ou force pour les tests).
func _pick_larper(ids: Array[int]) -> void:
	_larper_id = ids.pick_random()
	# Role de test : choisi dans le lobby (avec des bots) ou force par la ligne de commande.
	var forced := test_role if Net.has_bots() else TestRole.RANDOM
	if Args.has("larper-host"):
		forced = TestRole.LARPER
	elif Args.has("larper-guest"):
		forced = TestRole.NORMAL
	if forced == TestRole.LARPER:
		_larper_id = 1  # l'hote est le larpeur
	elif forced == TestRole.NORMAL:
		# le larpeur est un invite : l'hote fait ses recherches et subit les hacks
		var guests := ids.filter(func(id: int) -> bool: return id != 1)
		if not guests.is_empty():
			_larper_id = guests.pick_random()


## Fin de WRITE (tous ont ecrit, ou chrono fini).
func _after_write() -> void:
	if accomplice_round:
		_start_accomplice_round(_pending_round)
	else:
		_start_round(_pending_round)


## (mode complice) Larpeur tire, question tiree parmi celles des autres (sinon dans
## data/accomplice_questions.json), puis ANSWERS. Le larpeur n'apprend que le theme.
func _start_accomplice_round(index: int) -> void:
	Net.end_spectating()
	_seats.clear()
	var ids := Net.player_ids()
	if Args.has("quit-after"):  # tests automatiques : qui joue chaque manche
		print("[round] %d : %s" % [index, ", ".join(PackedStringArray(ids.map(func(id: int) -> String:
			return "%s=%d" % [Net.player_name(id), score_of(id)])))])
	_votes.clear()
	_debate_parts.clear()
	_debate_suspects.clear()
	_answers.clear()
	_answers_done.clear()
	_assignments.clear()
	_drafts.clear()
	_accomplice_id = 0
	_pick_larper(ids)
	var authors := _written.keys().filter(func(id: int) -> bool: return id != _larper_id and id in ids)
	_round_question = str(_written[authors.pick_random()]) if not authors.is_empty() else fallback_question(content_lang)
	_round_theme = _round_question  # le theme de la manche, c'est la question (resultats, etc.)
	for id in ids:
		var shown := "" if id == _larper_id else _round_question  # le larpeur ne la voit jamais
		_rpc_brief.rpc_id(id, id == _larper_id, shown, "", "", 0, "", shown)
	_set_phase(Phase.ANSWERS, rules.answers_time, {"round": index, "rounds": rules.rounds, "scores": scores,
		"accomplice": true})


## Question de secours (personne d'autre que le larpeur n'a ecrit) : data/accomplice_questions.json,
## dans la langue de la partie si elle y est, sinon en anglais.
static func fallback_question(lang: String) -> String:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(QUESTIONS_PATH))
	var lists: Dictionary = parsed if parsed is Dictionary else {}
	var questions: Array = lists.get(lang, lists.get("en", []))
	if questions.is_empty():
		return "Favorite animal?"
	return str(questions.pick_random())


## (mode complice) Fin de ANSWERS : chacun recoit une de ses reponses comme sujet ; le larpeur
## recoit celle d'un autre, tiree au hasard, et son auteur devient le complice (qui recoit alors
## une autre de ses reponses, ou celle de quelqu'un d'autre). Sans reponse du tout : la question.
## Chaque reponse tapee rapporte rules.answer_points.
func _finish_answers() -> void:
	_take_answer_drafts()
	# Les absents attendus ont un sujet eux aussi (le larpeur compris) : ils le trouvent en revenant.
	var ids := active_ids()
	ids.append_array(_expected_back())
	var pool: Array = []  # [auteur, reponse]
	for author: int in _answers:
		if author in ids and author != _larper_id:
			for answer: String in _answers[author]:
				pool.append([author, answer])
	var fake := _round_question
	if not pool.is_empty():
		var pick: Array = pool.pick_random()
		_accomplice_id = int(pick[0])
		fake = str(pick[1])
	var others := pool.map(func(entry: Array) -> String: return str(entry[1])).filter(func(a: String) -> bool: return a != fake)
	for author: int in _answers:
		if author in ids and author != _larper_id and not (_answers[author] as Array).is_empty():
			_add_debate_part(author, "answers", (_answers[author] as Array).size() * rules.answer_points)
	for id in ids:
		var subject_name := fake
		if id != _larper_id:
			var own: Array = (_answers.get(id, []) as Array).filter(func(a: String) -> bool: return a != fake)
			subject_name = own.pick_random() if not own.is_empty() else (others.pick_random() if not others.is_empty() else fake)
		_assignments[id] = {"name": subject_name, "wiki": subject_name}
		var accomplice := id == _accomplice_id
		var shown := "" if id == _larper_id else _round_question  # le larpeur ne la voit jamais
		if Net.players.has(id):
			_rpc_brief.rpc_id(id, id == _larper_id, shown, subject_name, subject_name,
				_larper_id if accomplice else 0, fake if accomplice else "", shown)
	_set_phase(Phase.INTRO, rules.intro_time, {
		"round": round_index, "rounds": rules.rounds, "scores": scores, "larper_window": rules.larper_window, "lang": content_lang,
		"event": -1, "wheel": [], "phone_notes": rules.phone_notes, "accomplice": true,
	})


func _check_all_answered() -> void:
	var typing := active_ids().filter(func(id: int) -> bool: return id != _larper_id)
	if phase == Phase.ANSWERS and typing.all(func(id: int) -> bool: return _answers_done.has(id)):
		_finish_answers()


func _fetch_images() -> void:
	var round_at_start := round_index
	_image_fetcher.wiki_lang = content_lang.get_slice("_", 0)  # "zh_CN" -> zh.wikipedia.org
	var fetched: Array = []
	for assignment: Dictionary in _assignments.values():
		if assignment in fetched:  # sujet partage (mode equipes) : une seule image pour tous
			continue
		fetched.append(assignment)
		# Sujet tire dans un theme : la recherche d'image commence par le theme (retour du test
		# du 2026-12-06 : "Dahu" seul donnait n'importe quoi). Un sujet ecrit par un joueur est
		# cherche tel quel.
		var theme_hint := "" if bool(assignment.get("written", false)) else _round_theme
		var bytes := await _image_fetcher.fetch(assignment, theme_hint)
		if round_index != round_at_start or phase == Phase.LOBBY:
			return  # la manche a change pendant le telechargement
		# L'image va a qui a ce sujet maintenant : un joueur revenu entre-temps a change d'id
		# (transfer_player), le larpeur a pu echanger deux sujets, deux joueurs ont pu ecrire le meme.
		for id: int in _assignments:
			if _assignments[id]["name"] == assignment["name"]:
				_images[id] = bytes
				if id == _larper_id and not accomplice_round:
					_send_larper_slide_image(bytes)


## (mode diapos) L'image du sujet du larpeur, reduite au format d'une image de diapositive.
func _send_larper_slide_image(bytes: PackedByteArray) -> void:
	if not Net.players.has(_larper_id) or bytes.is_empty():
		return
	var image := Image.new()
	if image.load_jpg_from_buffer(bytes) != OK:
		return
	var jpg := SubjectImageFetcher.to_jpg(image, SlideDeckScript.IMAGE_SIDE, SlideDeckScript.IMAGE_QUALITY)
	if jpg.size() > SlideDeckScript.MAX_IMAGE_BYTES:
		jpg = SubjectImageFetcher.to_jpg(image, SlideDeckScript.IMAGE_SIDE * 3 / 4, 0.5)
	if jpg.size() <= SlideDeckScript.MAX_IMAGE_BYTES:
		_rpc_larper_slide_image.rpc_id(_larper_id, jpg)


## Rend (on) ou reprend (off) le navigateur au larpeur ; le reste de son PC, il l'a toujours.
func _set_larper_pc(on: bool) -> void:
	_larper_unlock_sent = on
	if not Net.players.has(_larper_id):
		return
	if on:
		_rpc_larper_unlock.rpc_id(_larper_id, _round_theme, str(_assignments[_larper_id]["name"]),
			str(_assignments[_larper_id]["wiki"]))
	else:
		_rpc_larper_lock.rpc_id(_larper_id)


func _on_phase_timeout() -> void:
	match phase:
		Phase.WRITE:
			_take_drafts()
			_after_write()
		Phase.INTRO:
			if accomplice_round:
				_start_debate()
			else:
				_set_phase(Phase.RESEARCH, rules.research_time)
				_shuffle_wifi()
		Phase.ANSWERS:
			_finish_answers()
		Phase.DEBATE:
			_start_debate_vote()
		Phase.RESEARCH:
			# Le larpeur decouvre son sujet : il peut le chercher sur son telephone tourne (Phone)
			# pendant les exposes des autres.
			var larper_assignment: Dictionary = _assignments.get(_larper_id, {})
			if Net.players.has(_larper_id) and not larper_assignment.is_empty():
				_rpc_larper_topic.rpc_id(_larper_id, str(larper_assignment["name"]), str(larper_assignment["wiki"]))
			talk_index = -1
			_start_next_talk()
		Phase.TALK_INTRO:
			# Larper's Choice : sans choix du larpeur avant le premier expose, on tire au hasard.
			if TalkEvents.id_at(round_event) == TalkEvents.LARPER_CHOICE and chosen_event < 0:
				_rpc_chosen_event.rpc(TalkEvents.pickable(wheel_events).pick_random())
			_set_phase(Phase.TALK, _talk_duration())
		Phase.TALK, Phase.JUDGE:
			_start_next_talk()
		Phase.VOTE:
			_finish_vote()
		Phase.RESULTS:
			_after_results()


## Duree d'un expose de la manche (Speed Run la reduit).
func _talk_duration() -> float:
	return rules.talk_time * TalkEvents.talk_scale()


func _start_next_talk() -> void:
	# Fin d'un expose : son temps compte pour Speedrunner et Filibuster.
	var gain := {}
	if phase == Phase.TALK:
		add_stat(speaker_id, "talk_time", _talk_duration() - time_left)
		_grant_achievement(speaker_id, AchievementsScript.FIRST_TALK)
		# Defi de la roue tenu ou pas : le public juge avant la suite.
		if _challenge_due() and Net.players.has(speaker_id) and not audience().is_empty():
			_judges.clear()
			_set_phase(Phase.JUDGE, rules.judge_time)
			return
		gain = _talk_gain()
	elif phase == Phase.JUDGE:
		gain = _talk_gain()
	_srv_ammo.clear()
	_talk_stats.clear()
	var next_index := talk_index + 1
	# Les orateurs partis en cours de route ont ete retires de _talk_order.
	if next_index >= _talk_order.size():
		_start_vote(gain)
		return
	var next_speaker := _talk_order[next_index]
	_set_phase(Phase.TALK_INTRO, rules.talk_intro_time, {
		"index": next_index,
		"count": _talk_order.size(),
		"order": _talk_order,
		"speaker": next_speaker,
		"subject": str(_assignments[next_speaker]["name"]),
		"image": _images.get(next_speaker, PackedByteArray()),
		"gain": gain,
	})


## L'expose qui finit avait un defi (TalkEvents.PROMPTS) et il etait deja arrive sur le
## telephone de l'orateur (un expose ecourte avant n'est pas juge).
func _challenge_due() -> bool:
	var event := TalkEvents.current()
	return TalkEvents.PROMPTS.has(event) \
		and time_left <= _talk_duration() * float(TalkEvents.PROMPTS[event]["at"])


## Points de l'expose qui finit, pour l'affichage (StagePhase._show_gain) : buzzers, et apres
## JUDGE le defi (+/- rules.challenge_vote_points selon la majorite), compte pour le vote.
func _talk_gain() -> Dictionary:
	if not Net.players.has(speaker_id):
		return {}
	var gain := {"id": speaker_id, "points": buzz_points(speaker_id)}
	if phase == Phase.JUDGE:
		var yes := _judges.values().count(true)
		var no := _judges.size() - yes
		# La majorite l'emporte, une seule fois : + ou - les points, rien en cas d'egalite.
		var challenge := signi(yes - no) * rules.challenge_vote_points
		_challenge_points[speaker_id] = int(_challenge_points.get(speaker_id, 0)) + challenge
		gain.merge({"challenge": challenge, "yes": yes, "no": no})
	return gain


func _check_all_judged() -> void:
	if phase != Phase.JUDGE:
		return
	var voters := audience()
	_rpc_vote_progress.rpc(_judges.size(), voters.size())
	if voters.all(func(id: int) -> bool: return _judges.has(id)):
		_start_next_talk()


func _start_vote(gain: Dictionary = {}) -> void:
	var talk_list: Array = []
	for id in _talk_order:
		talk_list.append({"id": id, "subject": str(_assignments[id]["name"])})
	# Places de classement a donner aux autres exposes. La derniere place du bareme est
	# celle du joueur designe comme larpeur : il reste donc un expose de moins a classer.
	var picks := clampi(_talk_order.size() - 2, 0, maxi(rules.rank_points.size() - 1, 0))
	_votes.clear()
	_set_phase(Phase.VOTE, rules.vote_time, {"talks": talk_list, "picks": picks, "gain": gain})


func _check_all_voted() -> void:
	var voters := active_ids().size()  # les spectateurs ne votent pas
	_rpc_vote_progress.rpc(_votes.size(), voters)
	if _votes.size() >= voters:
		_finish_vote()


## (mode complice) Debat en cercle entre les joueurs encore en jeu (les elimines sont
## spectateurs). `out` : elimine au vote d'avant, annonce a tous.
func _start_debate(out: int = 0) -> void:
	var subjects := {}
	for id in active_ids():
		subjects[id] = str((_assignments.get(id, {}) as Dictionary).get("name", ""))
	_set_phase(Phase.DEBATE, rules.debate_time, {"out": out, "subjects": subjects})


## (mode complice) Fin du debat : chacun designe le larpeur (le larpeur, son complice).
func _start_debate_vote() -> void:
	var talk_list: Array = []
	for id in active_ids():
		talk_list.append({"id": id, "subject": ""})  # le sujet trahirait le larpeur
	_votes.clear()
	_set_phase(Phase.VOTE, rules.vote_time, {"talks": talk_list, "picks": 0, "debate": true})


func _add_debate_part(id: int, part: String, points: int) -> void:
	var parts: Dictionary = _debate_parts.get(id, {})
	parts[part] = int(parts.get(part, 0)) + points
	_debate_parts[id] = parts


## (mode complice) Depouille un vote. Le plus designe (au hasard entre ex aequo) est elimine ;
## le vote du larpeur ne compte pas, c'est son pari sur le complice. Chaque vote qui rate le
## larpeur rapporte au larpeur et au complice encore en jeu. La manche finit quand le larpeur
## tombe, ou qu'il ne reste que deux joueurs. Larpeur deconnecte : on continue sans rien dire tant
## qu'il peut revenir (_expected_back), sinon finir la manche le designerait.
func _finish_debate() -> void:
	var tally := {}
	for voter: int in _votes:
		var suspect: int = _votes[voter]["suspect"]
		if suspect == 0:
			continue
		if voter == _larper_id:
			if suspect == _accomplice_id and not _debate_parts.get(voter, {}).has("caught"):
				_add_debate_part(voter, "caught", rules.accomplice_found_points)
			continue
		_debate_suspects[voter] = suspect
		tally[suspect] = int(tally.get(suspect, 0)) + 1
		if suspect == _larper_id:
			_add_debate_part(voter, "caught", rules.found_larper_points)
			add_stat(voter, "caught_larper")
	var out := 0
	if not tally.is_empty():
		var top: int = tally.values().max()
		out = tally.keys().filter(func(id: int) -> bool: return tally[id] == top).pick_random()
	var caught := out == _larper_id
	if not caught:
		_add_debate_part(_larper_id, "fooled", rules.accomplice_survive_points)
		if _accomplice_id != 0 and _accomplice_id != out and _accomplice_id in active_ids():
			_add_debate_part(_accomplice_id, "fooled", rules.accomplice_survive_points)
		if out != 0:
			Net.set_spectator(out)  # avant la phase suivante, pour que son ecran le sache deja
			_seats.erase(out)  # elimine pendant son absence : il revient spectateur
	var away := _expected_back()
	var larper_gone := not Net.players.has(_larper_id) and _larper_id not in away
	if caught or out == 0 or active_ids().size() + away.size() <= 2 or larper_gone:
		_end_debate(not caught)
	else:
		_start_debate(out)


## Fin de manche du mode complice : memes resultats que _finish_vote, sans exposes.
func _end_debate(survived: bool) -> void:
	if survived:
		_add_debate_part(_larper_id, "escaped", rules.larper_survive_bonus)
	Net.end_spectating()  # les elimines voient les resultats avec les autres
	var gains := {}
	var parts := {}
	var finders: Array[int] = []
	for id in Net.player_ids():
		var part := {"answers": 0, "votes": 0, "airtime": 0, "wheel": 0, "caught": 0, "fooled": 0, "escaped": 0}
		part.merge(_debate_parts.get(id, {}), true)
		parts[id] = part
		gains[id] = part.values().reduce(func(sum: int, value: int) -> int: return sum + value, 0)
		scores[id] = score_of(id) + int(gains[id])
		_add_game_parts(id, part)
		if id != _larper_id and int(part["caught"]) > 0:
			finders.append(id)
	var subjects := {}
	for id: int in _assignments:
		subjects[id] = str(_assignments[id]["name"])
	_larper_history.append({"larper": _larper_id, "subject": str(subjects.get(_larper_id, "")),
		"suspect_votes": _debate_suspects.duplicate()})
	var larper_part: Dictionary = parts.get(_larper_id, {})
	_set_phase(Phase.RESULTS, rules.results_time, {
		"results": {
			"larper": _larper_id,
			"accomplice": _accomplice_id, "question": _round_question,
			"theme": _round_theme,
			"subjects": subjects,
			"talk_points": {},
			"rank_votes": {},
			"suspect_votes": _debate_suspects.duplicate(),
			"finders": finders,
			"survived": survived,
			"larper_points": int(larper_part.get("fooled", 0)) + int(larper_part.get("escaped", 0)),
			"found_points": rules.found_larper_points,
			"gains": gains,
			"parts": parts,
			"multiplier": 1,
		},
		"scores": scores,
	})


## Cumul de la partie (game_parts, envoye avec FINAL).
func _add_game_parts(id: int, part: Dictionary) -> void:
	var total: Dictionary = _game_parts.get(id, {})
	for key: String in part:
		total[key] = int(total.get(key, 0)) + int(part[key])
	_game_parts[id] = total


func _finish_vote() -> void:
	if phase != Phase.VOTE:
		return
	if debate:
		_finish_debate()
		return
	var talk_points := {}
	var gains := {}
	for id in Net.player_ids():
		talk_points[id] = 0
		gains[id] = 0
	var finders: Array[int] = []
	var rank_votes := {}
	var suspect_votes := {}
	for voter: int in _votes:
		var ranking_ids: Array = _votes[voter]["ranking"]
		rank_votes[voter] = ranking_ids
		for i in ranking_ids.size():
			var target: int = ranking_ids[i]
			if i == 0:
				add_stat(target, "first_votes")
			if talk_points.has(target) and i < rules.rank_points.size():
				talk_points[target] += rules.rank_points[i]
		var suspect: int = _votes[voter]["suspect"]
		suspect_votes[voter] = suspect
		# Le joueur designe comme larpeur compte comme le dernier du podium de ce votant.
		if talk_points.has(suspect) and not rules.rank_points.is_empty():
			talk_points[suspect] += rules.rank_points[rules.rank_points.size() - 1]
		if suspect == _larper_id and voter != _larper_id:
			finders.append(voter)
			add_stat(voter, "caught_larper")
		elif suspect != 0 and suspect != _larper_id:
			add_stat(suspect, "suspected")
			if voter != _larper_id:
				add_stat(voter, "wrong_accusations")
	# Les spectateurs n'ont pas pu etre dupes ; le larpeur, peut-etre deconnecte, ne se compte pas.
	var others := active_ids().filter(func(id: int) -> bool: return id != _larper_id).size()
	var fooled := maxi(others - finders.size(), 0)
	var survived := finders.size() * 2 < others
	_log_catch(others + 1, suspect_votes.keys().filter(func(voter: int) -> bool:
		return voter != _larper_id and int(suspect_votes[voter]) != 0).size(), finders.size())
	var best_fooled: float = (_stats.get(_larper_id, {}) as Dictionary).get("fooled_max", 0.0)
	if fooled > best_fooled:
		add_stat(_larper_id, "fooled_max", fooled - best_fooled)
	var larper_points := fooled * rules.larper_fooled_points
	if survived:
		larper_points += rules.larper_survive_bonus
		_grant_achievement(_larper_id, AchievementsScript.MASTER_LARPER)
	# Detail par source pour les ecrans de resultats (SCORE_PARTS), avant d'ajouter le reste.
	var vote_points := talk_points.duplicate()
	# Buzzers : ce que chaque orateur a tenu sans se faire buzzer, en plus du vote.
	for id: int in _buzz_points:
		if talk_points.has(id):
			talk_points[id] += roundi(float(_buzz_points[id]))
	# Defis de la roue juges par le public (JUDGE) : peut faire perdre des points.
	for id: int in _challenge_points:
		if talk_points.has(id):
			talk_points[id] += int(_challenge_points[id])
	# Bonus Points! (roue) : tous les points de la manche comptent double.
	var multiplier := TalkEvents.BONUS_MULTIPLIER if TalkEvents.current() == TalkEvents.BONUS else 1
	for id: int in talk_points:
		talk_points[id] = int(talk_points[id]) * multiplier
	larper_points *= multiplier
	var found_points := rules.found_larper_points * multiplier
	var parts := {}
	for id: int in gains:
		gains[id] = int(talk_points[id])
		if id in finders:
			gains[id] += found_points
		if id == _larper_id:
			gains[id] += larper_points
		scores[id] = score_of(id) + int(gains[id])
		# Meme calcul que gains, source par source : la somme des parts vaut gains[id].
		var part := {
			"votes": int(vote_points[id]) * multiplier,
			"airtime": roundi(float(_buzz_points.get(id, 0.0))) * multiplier,
			"wheel": int(_challenge_points.get(id, 0)) * multiplier,
			"caught": found_points if id in finders else 0,
			"fooled": fooled * rules.larper_fooled_points * multiplier if id == _larper_id else 0,
			"escaped": rules.larper_survive_bonus * multiplier if id == _larper_id and survived else 0,
		}
		parts[id] = part
		_add_game_parts(id, part)
	var subjects := {}
	for id: int in _assignments:
		subjects[id] = str(_assignments[id]["name"])
	_larper_history.append({"larper": _larper_id, "subject": str(subjects.get(_larper_id, "")),
		"suspect_votes": suspect_votes.duplicate()})
	_set_phase(Phase.RESULTS, rules.results_time, {
		"results": {
			"larper": _larper_id,
			"theme": _round_theme,
			"subjects": subjects,
			"talk_points": talk_points,
			"rank_votes": rank_votes,
			"suspect_votes": suspect_votes,
			"finders": finders,
			"survived": survived,
			"larper_points": larper_points,
			"found_points": found_points,
			"gains": gains,
			"parts": parts,
			"multiplier": multiplier,
		},
		"scores": scores,
	})


## (hote) Ligne de CATCH_LOG_PATH pour la manche qui finit. Pas avec des bots : leurs votes
## sont tires au hasard et fausseraient le taux.
## shortcut: rien pour le mode complice (le hasard change a chaque elimination), a ajouter s'il faut le mesurer.
func _log_catch(players: int, accusers: int, caught: int) -> void:
	if Net.has_bots():
		return
	var row := catch_row(Time.get_datetime_string_from_system(), _game_id, round_index + 1,
		str(Mode.keys()[game_mode()]).to_lower(), players, accusers, caught,
		roundi((Time.get_ticks_msec() - _round_started_ms) / 1000.0))
	print("[catch] " + row)
	var exists := FileAccess.file_exists(CATCH_LOG_PATH)
	var file := FileAccess.open(CATCH_LOG_PATH, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if file == null:
		push_warning("%s : %s" % [CATCH_LOG_PATH, error_string(FileAccess.get_open_error())])
		return
	if exists:
		file.seek_end()
	else:
		file.store_line(CATCH_LOG_HEADER)
	file.store_line(row)


## Une ligne de CATCH_LOG_PATH (colonnes : CATCH_LOG_HEADER). catch_rate : part des accusations
## tombees sur le larpeur ; chance : la meme en accusant au hasard (1 sur players - 1). Si
## catch_rate reste pres de chance partie apres partie, les indices du jeu ne servent a rien.
static func catch_row(date: String, game_id: int, round_number: int, mode: String, players: int,
		accusers: int, caught: int, seconds: int) -> String:
	var rate := float(caught) / accusers if accusers > 0 else 0.0
	var chance := 1.0 / (players - 1) if players > 1 else 1.0
	return "%s,%d,%d,%s,%d,%d,%d,%.2f,%.2f,%d" % [date, game_id, round_number, mode, players, accusers,
		caught, rate, chance, seconds]


func _after_results() -> void:
	if round_index + 1 < rules.rounds:
		_begin_round(round_index + 1)
	else:
		# Etoiles bonus : PER_GAME tirees au hasard, POINTS pour chaque gagnant (ex aequo compris).
		var awarded := BonusStars.draw(_stats, Net.player_ids())
		for bonus: Dictionary in awarded:
			for id: int in bonus["winners"]:
				scores[id] = score_of(id) + BonusStars.POINTS
				var total: Dictionary = _game_parts.get(id, {})
				total["stars"] = int(total.get("stars", 0)) + BonusStars.POINTS
				_game_parts[id] = total
		_grant_final_achievements()
		Net.end_spectating()  # plus de manche a attendre : le classement final est pour tous
		_set_phase(Phase.FINAL, 0.0, {"scores": scores, "bonuses": awarded, "game": _game_id,
			"highlights": BonusStars.highlights(_stats, Net.player_ids(), awarded), "parts": _game_parts, "larpers": _larper_history})


func _return_to_lobby() -> void:
	SteamService.set_lobby_playing(false)
	_seats.clear()
	Net.end_spectating()
	Net.forget_departed()  # au lobby, tout le monde peut entrer : plus de retour a reconnaitre
	if _borrowed_rules:
		_load_rules()
		_borrowed_rules = false
		_rpc_config.rpc(rounds_total, rules.profanity_filter, is_lobby_public(), game_mode())
	_set_phase(Phase.LOBBY, 0.0)
	Net.reset_ready()


func _set_phase(new_phase: Phase, duration: float, data: Dictionary = {}) -> void:
	_rpc_phase.rpc(new_phase, duration, data)


## Qui a envoye le RPC en cours de traitement. Un appel local direct (sans passer par
## le reseau) compte comme venant du joueur local.
func _sender() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else multiplayer.get_unique_id()


## (hote) Vrai si `sender` a deja envoye plus de `per_second` messages `kind` cette seconde :
## un client modifie ne peut pas inonder les autres par l'hote, qui relaie a chacun.
func is_flooding(sender: int, kind: StringName, per_second: int = MAX_RELAYS_PER_SECOND) -> bool:
	var key := "%d:%s" % [sender, kind]
	var now := Time.get_ticks_msec()
	var entry: Array = _srv_relay_counts.get(key, [now, 0])
	if now - int(entry[0]) >= 1000:
		entry = [now, 0]
	entry[1] = int(entry[1]) + 1
	_srv_relay_counts[key] = entry
	return int(entry[1]) > per_second


## Envoie un RPC a tous les joueurs sauf un (celui qui est a l'origine de l'action).
func _relay(except_id: int, method: StringName, args: Array) -> void:
	if is_flooding(except_id, method):
		return
	for id: int in Net.players:
		if id != except_id:
			callv(&"rpc_id", [id, method] + args)


# =============================================================================
# RPC hote -> clients
# =============================================================================

@rpc("authority", "call_local", "reliable")
func _rpc_config(new_rounds: int, profanity_filter: bool, lobby_public: bool, mode: int) -> void:
	rounds_total = new_rounds
	rules.rounds = new_rounds
	_host_profanity_filter = profanity_filter
	_host_lobby_public = lobby_public
	_host_mode = clampi(mode, 0, Mode.size() - 1) as Mode
	config_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_host_rules(host_rules: Dictionary) -> void:
	_host_rules = host_rules


## Au lobby chez un nouvel hote : la partie va reprendre (ou non, s'il est reste seul).
@rpc("authority", "call_local", "reliable")
func _rpc_resuming(on: bool) -> void:
	resuming = on
	config_changed.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_countdown(seconds: float) -> void:
	start_countdown = seconds
	config_changed.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_larper_slide_image(jpg: PackedByteArray) -> void:
	if not is_larper or jpg.size() > SlideDeckScript.MAX_IMAGE_BYTES or not is_safe_jpg(jpg):
		return
	larper_slide_image = jpg
	larper_slide_image_changed.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_brief(larper: bool, theme_name: String, subject_name: String, wiki_title: String,
		accomplice_of_id: int, larper_topic_name: String, question_text: String) -> void:
	is_larper = larper
	accomplice_of = accomplice_of_id
	larper_topic = clean_text(larper_topic_name)
	question = clean_text(question_text)  # ecrite par un autre joueur
	theme = clean_text(theme_name) if accomplice_round else theme_name
	subject = clean_text(subject_name)  # peut avoir ete ecrit par un autre joueur
	subject_wiki = clean_text(wiki_title)
	larper_unlocked = false
	_pc_start_asked = false
	watched = false
	notes = ""
	slides = []
	slide_images = {}
	has_voted = false
	larper_slide_image = PackedByteArray()
	hack_ready_at.clear()
	hack_global_ready_at = 0
	hacked_players = []
	powers_used.clear()
	phone_battery = 1.0
	screen_layouts = {}
	screen_pages = {}
	_hack_busy_sent = false
	if Args.has("quit-after"):  # tests automatiques
		print("[brief] larpeur=%s, sujet=%s" % [is_larper, subject])
	brief_changed.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_larper_unlock(theme_name: String, subject_name: String, wiki_title: String) -> void:
	theme = theme_name
	subject = clean_text(subject_name)
	subject_wiki = clean_text(wiki_title)
	larper_unlocked = true
	brief_changed.emit()


## (larpeur) Son sujet, au debut des exposes (voir _on_phase_timeout).
@rpc("authority", "call_local", "reliable")
func _rpc_larper_topic(subject_name: String, wiki_title: String) -> void:
	subject = clean_text(subject_name)
	subject_wiki = clean_text(wiki_title)
	brief_changed.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_larper_lock() -> void:
	larper_unlocked = false
	brief_changed.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_larper_pc_end(end: float) -> void:
	larper_pc_end = end


@rpc("authority", "call_local", "reliable")
func _rpc_phase(new_phase: Phase, duration: float, data: Dictionary) -> void:
	resuming = false
	if not Net.is_host() and int(data.get("round", -1)) == 0:
		_game_parts = {}  # nouvelle partie : l'hote, lui, l'a fait dans start_game
		_larper_history = []
	match new_phase:
		Phase.WRITE:
			round_index = int(data["round"])
			rounds_total = int(data["rounds"])
			accomplice_round = bool(data.get("accomplice", false))
			topic_sent = false
		Phase.ANSWERS:
			round_index = int(data["round"])
			rounds_total = int(data["rounds"])
			scores = data["scores"]
			accomplice_round = true
			my_answers = PackedStringArray()
			answers_sent = false
			results = {}
		Phase.INTRO:
			round_index = int(data["round"])
			rounds_total = int(data["rounds"])
			scores = data["scores"]
			rules.larper_window = float(data["larper_window"])
			larper_pc_at = float(data.get("larper_at", rules.larper_window))
			_host_phone_notes = bool(data.get("phone_notes", true))
			rules.larper_phone_time = float(data.get("phone_time", rules.larper_phone_time))
			accomplice_round = bool(data.get("accomplice", false))
			larper_pc_end = -1.0
			_reset_wifi()
			content_lang = str(data.get("lang", "en"))
			round_event = int(data.get("event", 0))
			wheel_events.assign(data.get("wheel", range(TalkEvents.DEFS.size())))
			chosen_event = -1
			teams = data.get("teams", [])
			results = {}
		Phase.TALK_INTRO:
			talk_index = int(data["index"])
			talk_count = int(data["count"])
			talk_order.assign(data.get("order", []))
			speaker_id = int(data["speaker"])
			speaker_subject = clean_text(str(data["subject"]))
			speaker_image = _decode_image(data["image"])
			talk_slides = []
			talk_slide = 0
			talk_build = 0
			talk_slides_changed.emit()
			# Son expose commence : ses diapositives partent chez tout le monde (une fois la phase changee).
			if speaker_id == Net.local_id() and not slides.is_empty():
				_send_talk_slides.call_deferred()
		Phase.JUDGE:
			has_judged = false  # speaker_id reste celui de l'expose juge
		Phase.DEBATE:
			speaker_id = 0  # tout le monde est public : tout le monde peut buzzer
			voted_out = int(data.get("out", 0))
			debate_subjects.clear()
			var subjects: Variant = data.get("subjects", {})
			if subjects is Dictionary:
				for id: Variant in subjects:
					debate_subjects[int(id)] = clean_text(str(subjects[id]))
		Phase.VOTE:
			speaker_id = 0
			talks = data["talks"]
			for talk: Variant in talks:
				if talk is Dictionary:
					talk["subject"] = clean_text(str(talk.get("subject", "")))
			vote_picks = int(data["picks"])
			debate = bool(data.get("debate", false))
			has_voted = false
		Phase.RESULTS:
			results = data["results"]
			var subjects: Variant = results.get("subjects")
			if subjects is Dictionary:
				for id: Variant in subjects:
					subjects[id] = clean_text(str(subjects[id]))
			scores = data["scores"]
			if not Net.is_host():  # tenu aussi chez les invites, pour l'ecran final si l'hote s'en va
				for id: Variant in results.get("parts", {}):
					_add_game_parts(int(id), results["parts"][id])
				if results.has("suspect_votes"):
					_larper_history.append({"larper": int(results.get("larper", 0)),
						"subject": str((results.get("subjects", {}) as Dictionary).get(int(results.get("larper", 0)), "")),
						"suspect_votes": results["suspect_votes"].duplicate()})
		Phase.FINAL:
			scores = data["scores"]
			bonuses = data.get("bonuses", [])
			highlights = data.get("highlights", [])
			game_parts = data.get("parts", {})
			larper_history = data.get("larpers", [])
			for entry: Variant in larper_history:
				if entry is Dictionary:
					entry["subject"] = clean_text(str(entry.get("subject", "")))
			_reward_local_player(int(data.get("game", 0)))
		Phase.LOBBY:
			_reset_round_state()
	if phase == Phase.LOBBY and new_phase != Phase.LOBBY:
		start_countdown = 0.0
		Sfx.play("game_start")
	_draft_text = ""  # nouvelle phase : rien de tape
	if new_phase == Phase.RESEARCH:
		research_ready = []
	_draft_dirty = false
	talk_gain = data.get("gain", {})
	phase = new_phase
	time_left = duration
	phase_duration = duration
	buzzed.clear()
	question_left.clear()
	if asker != 0:
		asker = 0
		question_changed.emit()
	phase_changed.emit(phase)


## (les autres) Un joueur deconnecte est revenu sous un nouvel id. Arrive avant la liste des
## joueurs : elle trouve deja le bon id partout. `talk_list` : liste du vote, ou il est revenu.
@rpc("authority", "call_local", "reliable")
func _rpc_player_returned(old_id: int, new_id: int, talk_list: Array) -> void:
	if not Net.is_host():  # l'hote a deja tout renomme (transfer_player)
		transfer_player(old_id, new_id)
		talks = talk_list
		for talk: Variant in talks:
			if talk is Dictionary:
				talk["subject"] = clean_text(str(talk.get("subject", "")))
	if accomplice_of == old_id:
		accomplice_of = new_id
	player_returned.emit(old_id, new_id)


## (joueur revenu) Son role, son sujet et ce qu'il avait deja fait (_private_state).
func _restore_private(me: Dictionary) -> void:
	is_larper = bool(me.get("larper", false))
	theme = clean_text(str(me.get("theme", ""))) if accomplice_round else str(me.get("theme", ""))
	subject = clean_text(str(me.get("subject", "")))
	subject_wiki = clean_text(str(me.get("wiki", "")))
	question = clean_text(str(me.get("question", "")))
	accomplice_of = int(me.get("covers", 0))
	larper_topic = clean_text(str(me.get("larper_topic", "")))
	topic_sent = bool(me.get("topic_sent", false))
	my_answers = me.get("answers", PackedStringArray())
	answers_sent = bool(me.get("answers_sent", false))
	has_judged = bool(me.get("judged", false))
	larper_unlocked = bool(me.get("unlocked", false))
	hacked_players = me.get("hacked", [])
	powers_used.assign(me.get("powers", []))
	var now := Time.get_ticks_msec()
	hack_ready_at.clear()
	var cooldowns: Dictionary = me.get("cooldowns", {})
	for hack_id: Variant in cooldowns:
		hack_ready_at[StringName(str(hack_id))] = now + int(cooldowns[hack_id])
	hack_global_ready_at = now + int(me.get("global_cooldown", 0))
	# Coupe sans quitter le jeu : ses notes sont encore la.
	if not subject.is_empty() and _lost_notes.get("subject", "") == subject:
		notes = str(_lost_notes["notes"])


## (joueur revenu en pleine partie) la phase en cours et ce que les autres en savent deja
## (Game.on_player_rejoined), avec "me" s'il reprend la manche. Arrive avant la liste des
## joueurs : la scene de la phase s'ouvre directement, avec l'ecran d'attente (is_spectating)
## pour qui n'en etait pas.
@rpc("authority", "call_remote", "reliable")
func _rpc_rejoin(state: Dictionary) -> void:
	var new_phase := int(state.get("phase", Phase.LOBBY))
	if new_phase < 0 or new_phase >= Phase.size():
		return
	_reset_round_state()
	round_index = int(state.get("round", 0))
	rounds_total = int(state.get("rounds", rounds_total))
	scores = state.get("scores", {})
	content_lang = str(state.get("lang", "en"))
	round_event = int(state.get("event", 0))
	wheel_events.assign(state.get("wheel", []))
	chosen_event = int(state.get("chosen", -1))
	teams = state.get("teams", [])
	_host_phone_notes = bool(state.get("phone_notes", true))
	accomplice_round = bool(state.get("accomplice", false))
	debate = bool(state.get("debate", false))
	voted_out = int(state.get("out", 0))
	debate_subjects.clear()
	var state_subjects: Variant = state.get("debate_subjects", {})
	if state_subjects is Dictionary:
		for id: Variant in state_subjects:
			debate_subjects[int(id)] = clean_text(str(state_subjects[id]))
	talk_index = int(state.get("talk_index", 0))
	talk_count = int(state.get("talk_count", 0))
	talk_order.assign(state.get("talk_order", []))
	speaker_id = int(state.get("speaker", 0))
	speaker_subject = clean_text(str(state.get("subject", "")))
	speaker_image = _decode_image(state.get("image", PackedByteArray()))
	var deck: Variant = SlideDeckScript.clean(state.get("slides", []), true)
	talk_slides = deck if deck != null else []
	talk_slide = clampi(int(state.get("slide", 0)), 0, maxi(talk_slides.size() - 1, 0))
	talk_build = clampi(int(state.get("build", 0)), 0, SlideDeckScript.builds(talk_slides[talk_slide])) if not talk_slides.is_empty() else 0
	talks = state.get("talks", [])
	for talk: Variant in talks:
		if talk is Dictionary:
			talk["subject"] = clean_text(str(talk.get("subject", "")))
	vote_picks = int(state.get("picks", 0))
	results = state.get("results", {})
	var subjects: Variant = results.get("subjects")
	if subjects is Dictionary:
		for id: Variant in subjects:
			subjects[id] = clean_text(str(subjects[id]))
	talk_gain = {}
	phase = new_phase as Phase
	time_left = float(state.get("time_left", 0.0))
	phase_duration = float(state.get("duration", time_left))
	buzzed.assign(state.get("buzzed", []))
	asker = int(state.get("asker", 0))
	question_left = state.get("question_left", {})
	larper_pc_at = float(state.get("larper_at", 0.0))
	larper_pc_end = float(state.get("larper_end", -1.0))
	rules.larper_window = float(state.get("larper_window", rules.larper_window))
	wifi_codes = state.get("wifi", {})
	wifi_routers.assign(state.get("routers", []))
	wifi_connected = true  # l'hote l'a retire des joueurs sans Wi-Fi a son depart
	if state.has("me"):
		_restore_private(state["me"])
	if Args.has("quit-after"):  # tests automatiques
		print("[rejoin] phase %s, %s" % [Phase.keys()[phase], "reprend la manche, larpeur=%s, sujet=%s" % [is_larper, subject]
			if state.has("me") else "spectateur jusqu'a la manche suivante"])
	phase_changed.emit(phase)


@rpc("authority", "call_local", "reliable")
func _rpc_hack(hack_id: String, hack_seed: int) -> void:
	_hack_busy_sent = true  # l'hote nous compte deja comme hacke : _process le detrompera si rien ne s'affiche
	_hacks_pending += 1
	await get_tree().create_timer(randf_range(rules.hack_delay_min, maxf(rules.hack_delay_max, rules.hack_delay_min))).timeout
	_hacks_pending -= 1
	if phase == Phase.RESEARCH:
		hack_received.emit(StringName(hack_id), hack_seed)


# --- Wi-Fi de la salle des PC ------------------------------------------------------

## (hote) Plus un joueur se fait hacker pendant la recherche, plus il risque de perdre le Wi-Fi,
## pour lui seul et quelques secondes apres le hack : il doit se lever et trouver, dans la salle
## des serveurs, un routeur qui montre son code. Le larpeur n'y est pour rien et n'y peut rien : c'est le hasard.
func _roll_wifi_drop(id: int) -> void:
	var hits := int(_srv_hits.get(id, 0)) + 1
	_srv_hits[id] = hits
	if _srv_offline.has(id) or _srv_drop_at.has(id) or randf() >= wifi_drop_chance(hits):
		return
	var delay := randf_range(rules.wifi_drop_delay_min, maxf(rules.wifi_drop_delay_max, rules.wifi_drop_delay_min))
	_srv_drop_at[id] = Time.get_ticks_msec() + int(delay * 1000.0)


func _drop_wifi(id: int) -> void:
	if phase != Phase.RESEARCH or not Net.players.has(id) or id == _larper_id or is_spectator(id) or _srv_offline.has(id):
		return
	_srv_offline[id] = true
	wifi_codes[id] = _new_wifi_code()  # l'ancien, il a pu le lire et le retenir
	if id in wifi_routers:
		_rpc_wifi.rpc(wifi_codes, wifi_routers)
	else:  # revenu en cours de manche, depuis le dernier melange
		_shuffle_wifi()
	if Args.has("quit-after"):  # tests automatiques
		print("[wifi] perdu : %s" % Net.player_name(id))
	_rpc_wifi_drop.rpc_id(id)


func _new_wifi_code() -> String:
	var code := ""
	for i in WIFI_PASSWORD_LENGTH:
		code += str(randi_range(0, 9))
	return code


## (hote) Donne a chaque routeur un joueur au hasard, chacun au moins une fois. Les codes, eux, ne
## changent pas : un code deja lu reste bon. Le larpeur en a un aussi : sa couleur absente le trahirait.
func _shuffle_wifi() -> void:
	var ids := Net.player_ids().filter(func(id: int) -> bool: return not is_spectator(id))
	var codes := {}
	for id: int in ids:
		codes[id] = wifi_codes.get(id, _new_wifi_code())
	var owners: Array[int] = ids.duplicate()
	for i in WIFI_ROUTERS - ids.size():
		owners.append(ids.pick_random())
	owners.shuffle()
	_rpc_wifi.rpc(codes, owners)


@rpc("authority", "call_local", "reliable")
func _rpc_wifi(codes: Dictionary, owners: Array) -> void:
	wifi_codes = codes
	wifi_routers.assign(owners)
	wifi_changed.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_wifi_drop() -> void:
	if phase != Phase.RESEARCH or is_larper or is_spectating() or not wifi_connected:
		return
	wifi_connected = false
	hack_received.emit(WIFI_DROP, 0)
	wifi_changed.emit()


## Le joueur a retape le bon code : l'hote ne l'attend plus.
@rpc("any_peer", "call_local", "reliable")
func _req_wifi_back() -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	if _srv_offline.erase(sender) and Args.has("quit-after"):
		print("[wifi] retrouve : %s" % Net.player_name(sender))


func _reset_wifi() -> void:
	wifi_codes = {}
	wifi_routers.clear()
	wifi_connected = true
	wifi_changed.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_hacked_players(ids: Array) -> void:
	hacked_players = ids


@rpc("authority", "call_local", "reliable")
func _rpc_router_hacked(router_index: int) -> void:
	router_hacked.emit(router_index)


@rpc("authority", "call_local", "reliable")
func _rpc_hack_ack(hack_id: String, cooldown: float, global_cooldown: float, target_id: int) -> void:
	var now := Time.get_ticks_msec()
	hack_ready_at[StringName(hack_id)] = now + int(cooldown * 1000.0)
	hack_global_ready_at = now + int(global_cooldown * 1000.0)
	hack_cooldowns_changed.emit()
	hack_sent.emit(target_id, StringName(hack_id))


## Ce qui arrive est relu comme si l'hote pouvait se tromper : nombres bornes, textes recoupes.
@rpc("authority", "call_local", "unreliable_ordered", 3)
func _rpc_screen_layout(player_id: int, layout: PackedInt32Array) -> void:
	var clean: Dictionary = ScreenStateScript.read_layout(layout)
	if is_larper and Net.players.has(player_id) and not clean.is_empty():
		screen_layouts[player_id] = clean
		screen_layout_received.emit(player_id)


@rpc("authority", "call_local", "unreliable_ordered", 3)
func _rpc_hack_frame(player_id: int, jpg: PackedByteArray, cursor: Vector2) -> void:
	if is_larper and Net.players.has(player_id) and jpg.size() <= MAX_HACK_FRAME_BYTES and cursor.is_finite():
		hack_frame_received.emit(player_id, jpg, cursor.clamp(Vector2.ZERO, Vector2.ONE))


@rpc("authority", "call_local", "reliable")
func _rpc_screen_page(player_id: int, page: Dictionary) -> void:
	var clean: Dictionary = ScreenStateScript.clean_page(page)
	if is_larper and Net.players.has(player_id) and not clean.is_empty():
		# Notes et recherches de l'autre joueur, texte de ses pages : filtres chez nous.
		clean = TextFilterScript.clean_screen_page(clean, int(Net.players[player_id].get("steam_id", 0)))
		screen_pages[player_id] = clean
		screen_page_received.emit(player_id)


@rpc("authority", "call_local", "reliable")
func _rpc_vote_progress(done: int, total: int) -> void:
	vote_progress_changed.emit(done, total)


@rpc("authority", "call_local", "reliable")
func _rpc_stroke(points: PackedVector2Array, color_index: int, width: float, begins: bool) -> void:
	whiteboard_stroke.emit(points, color_index, width, begins)


@rpc("authority", "call_local", "reliable")
func _rpc_clear_whiteboard() -> void:
	whiteboard_cleared.emit()


## Canal 5 (comme les MP3) : un gros diaporama ne retient pas les autres messages fiables.
@rpc("authority", "call_local", "reliable", 5)
func _rpc_talk_slides(deck: Array) -> void:
	var clean: Variant = SlideDeckScript.clean(deck, true)  # l'hote peut etre un inconnu
	if clean == null or phase not in [Phase.TALK_INTRO, Phase.TALK]:
		return
	talk_slides = clean
	talk_slide = 0
	talk_build = 0
	talk_slides_changed.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_turn_slide(index: int, build: int) -> void:
	if talk_slides.is_empty():
		return
	talk_slide = clampi(index, 0, talk_slides.size() - 1)
	talk_build = clampi(build, 0, SlideDeckScript.builds(talk_slides[talk_slide]))
	talk_slide_changed.emit()


@rpc("authority", "call_local", "unreliable_ordered", 1)
func _rpc_move(player_id: int, position: Vector3, yaw: float, pitch: float, seated: bool) -> void:
	player_moved.emit(player_id, position, yaw, pitch, seated)


@rpc("authority", "call_local", "reliable")
func _rpc_throw(player_id: int, item_id: String, origin: Vector3, velocity: Vector3) -> void:
	item_thrown.emit(player_id, StringName(item_id), origin, velocity)


@rpc("authority", "call_local", "reliable")
func _rpc_phone(player_id: int, raised: bool, sideways: bool) -> void:
	phone_updated.emit(player_id, raised, sideways)


## Joueurs prets (bouton Ready de la barre des taches) et chrono de recherche raccourci (left < 0 : inchange).
@rpc("authority", "call_local", "reliable")
func _rpc_research_ready(ids: Array, left: float) -> void:
	research_ready = ids
	if left >= 0.0:
		time_left = minf(time_left, left)
	research_ready_changed.emit()


## Main levee (player_id) ou baissee (0). Le chrono et les temps de question de l'hote
## remplacent ceux de chacun : tout le monde reste d'accord.
@rpc("authority", "call_local", "reliable")
func _rpc_question(player_id: int, talk_left: float, left: Dictionary) -> void:
	if asker != 0 and asker != player_id:
		_hand_down_at[asker] = Time.get_ticks_msec()
	time_left = talk_left
	question_left = left.duplicate()
	asker = player_id
	question_changed.emit()


## Succes Steam gagne (voir _grant_achievement). Le nom est relu par SteamService.unlock_achievement.
@rpc("authority", "call_local", "reliable")
func _rpc_achievement(api_name: String) -> void:
	SteamService.unlock_achievement(api_name)


# =============================================================================
# RPC clients -> hote
# =============================================================================

@rpc("any_peer", "call_local", "reliable")
func _req_hack(target_id: int, hack_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	if phase != Phase.RESEARCH or sender != _larper_id:
		return
	var def := catalog.find(StringName(hack_id))
	if def == null:
		return
	if target_id == sender or not Net.players.has(target_id) or _srv_hacked.has(target_id) or is_spectator(target_id):
		return
	if def.requires_standing and bool(_srv_seated.get(target_id, true)):
		return  # la console ne le propose pas, mais un client modifie pourrait insister
	var now := Time.get_ticks_msec()
	if now < _srv_hack_global_ready or now < int(_srv_hack_ready.get(hack_id, 0)):
		return
	_srv_hack_ready[hack_id] = now + int(def.cooldown * 1000.0)
	_srv_hack_global_ready = now + int(rules.hack_global_cooldown * 1000.0)
	_set_hacked(target_id, true)
	_rpc_hack.rpc_id(target_id, hack_id, randi())
	_rpc_hack_ack.rpc_id(sender, hack_id, def.cooldown, rules.hack_global_cooldown, target_id)
	for router_index in wifi_routers.size():  # les routeurs qui montrent son code font des etincelles
		if wifi_routers[router_index] == target_id:
			_rpc_router_hacked.rpc(router_index)
	add_stat(sender, "hacks_sent")
	add_stat(target_id, "hacks_received")
	_roll_wifi_drop(target_id)


@rpc("any_peer", "call_local", "reliable")
func _req_topic(text: String) -> void:
	if not multiplayer.is_server() or phase != Phase.WRITE or accomplice_round:  # complice : _req_accomplice_question
		return
	var clean := _clean_written(text)
	if clean.is_empty():
		return
	_written[_sender()] = clean
	_check_all_written()


## Une ligne courte, sans BBCode : le texte s'affiche dans des labels et sert de recherche.
## Il est donne a d'autres joueurs, affiche a tous et sert de recherche (images, web) : l'hote
## le passe aux listes du jeu si son filtre est actif. Chacun le refiltre a la reception.
func _clean_written(text: String) -> String:
	var clean := text.replace("\n", " ").replace("[", "(").replace("]", ")").strip_edges().left(MAX_TOPIC_LENGTH)
	return Profanity.clean(clean) if filters_profanity() else clean


## (WRITE, ANSWERS) ce que le joueur tape sans l'avoir valide (send_draft) : garde pour la fin du chrono.
@rpc("any_peer", "call_local", "reliable")
func _req_draft(text: String) -> void:
	var sender := _sender()
	if not multiplayer.is_server() or phase not in [Phase.WRITE, Phase.ANSWERS] or is_spectator(sender):
		return
	if phase == Phase.ANSWERS and (sender == _larper_id or _answers_done.has(sender)):
		return
	var clean := _clean_written(text)
	if clean.is_empty():
		_drafts.erase(sender)
	else:
		_drafts[sender] = clean


## (RESEARCH) Un joueur est pret (bouton Ready du bureau) ou ne l'est plus. Tous prets, larpeur
## compris : il ne reste que READY_END_TIME s (playtest du 2026-12-18).
@rpc("any_peer", "call_local", "reliable")
func _req_research_ready(on: bool) -> void:
	var sender := _sender()
	if not multiplayer.is_server() or phase != Phase.RESEARCH or is_spectator(sender) or not Net.players.has(sender):
		return
	if on:
		_srv_ready[sender] = true
	else:
		_srv_ready.erase(sender)
	var everyone := active_ids().all(func(id: int) -> bool: return _srv_ready.has(id))
	_rpc_research_ready.rpc(_srv_ready.keys(), READY_END_TIME if everyone and time_left > READY_END_TIME else -1.0)


## (mode complice, WRITE) question d'un joueur : l'une d'elles sera celle de la manche.
@rpc("any_peer", "call_local", "reliable")
func _req_accomplice_question(question_text: String) -> void:
	if not multiplayer.is_server() or phase != Phase.WRITE or not accomplice_round:
		return
	var clean_question := _clean_written(question_text)
	if clean_question.is_empty():
		return
	_written[_sender()] = clean_question
	_check_all_written()


## (mode complice, ANSWERS) reponses d'un joueur (pas du larpeur), la liste entiere a chaque fois.
@rpc("any_peer", "call_local", "reliable")
func _req_answers(answers: PackedStringArray, done: bool) -> void:
	var sender := _sender()
	if not multiplayer.is_server() or phase != Phase.ANSWERS or sender == _larper_id or is_spectator(sender):
		return
	var clean: Array[String] = []
	for answer in answers:
		var one := _clean_written(answer)
		if not one.is_empty() and one not in clean and clean.size() < MAX_ANSWERS:
			clean.append(one)
	_answers[sender] = clean
	if done:
		_answers_done[sender] = true
		_check_all_answered()


## (expert -> hote) "j'ai un hack actif" / "je n'en ai plus".
@rpc("any_peer", "call_local", "reliable")
func _req_hack_state(busy: bool) -> void:
	if multiplayer.is_server() and phase == Phase.RESEARCH and not is_spectator(_sender()):
		_set_hacked(_sender(), busy)


func _set_hacked(id: int, busy: bool) -> void:
	if busy == _srv_hacked.has(id):
		return
	if busy:
		_srv_hacked[id] = true
	else:
		_srv_hacked.erase(id)
	if Net.players.has(_larper_id):
		_rpc_hacked_players.rpc_id(_larper_id, _srv_hacked.keys())


@rpc("any_peer", "call_local", "unreliable_ordered", 3)
func _req_screen_layout(layout: PackedInt32Array) -> void:
	var sender := _screen_sender()
	if sender == 0 or is_flooding(sender, &"screen_layout", MAX_SCREEN_LAYOUTS_PER_SECOND):
		return
	if not ScreenStateScript.read_layout(layout).is_empty():
		_rpc_screen_layout.rpc_id(_larper_id, sender, layout)


@rpc("any_peer", "call_local", "reliable")
func _req_screen_page(page: Dictionary) -> void:
	var sender := _screen_sender()
	if sender == 0 or is_flooding(sender, &"screen_page", MAX_SCREEN_PAGES_PER_SECOND):
		return
	# Le larpeur recoit la version nettoyee, jamais ce que le client a envoye tel quel.
	var clean: Dictionary = ScreenStateScript.clean_page(page)
	if not clean.is_empty():
		_rpc_screen_page.rpc_id(_larper_id, sender, clean)


@rpc("any_peer", "call_local", "unreliable_ordered", 3)
func _req_team_live(kind: String, value: Variant) -> void:
	_relay_team(kind, value, true)


@rpc("any_peer", "call_local", "reliable")
func _req_team_event(kind: String, value: Variant) -> void:
	_relay_team(kind, value, false)


## (hote) Ecran partage : relu, puis relaye aux seuls coequipiers de l'envoyeur, pendant la recherche.
func _relay_team(kind: String, value: Variant, live: bool) -> void:
	if not multiplayer.is_server() or phase != Phase.RESEARCH:
		return
	var sender := _sender()
	var clean: Variant = team_value(kind, value)
	if clean == null or not Net.players.has(sender) \
			or is_flooding(sender, StringName("team_" + kind), MAX_TEAM_LIVE_PER_SECOND if live else MAX_TEAM_EVENTS_PER_SECOND):
		return
	for mate in teammates(sender):
		if not Net.players.has(mate):
			continue
		if live:
			_rpc_team_live.rpc_id(mate, sender, kind, clean)
		else:
			_rpc_team_event.rpc_id(mate, sender, kind, clean)


@rpc("authority", "call_local", "unreliable_ordered", 3)
func _rpc_team_live(player_id: int, kind: String, value: Variant) -> void:
	_receive_team(player_id, kind, value)


@rpc("authority", "call_local", "reliable")
func _rpc_team_event(player_id: int, kind: String, value: Variant) -> void:
	_receive_team(player_id, kind, value)


## Relu aussi a l'arrivee : l'hote peut etre un inconnu (matchmaking).
func _receive_team(player_id: int, kind: String, value: Variant) -> void:
	var clean: Variant = team_value(kind, value)
	if clean != null and phase == Phase.RESEARCH and player_id in teammates():
		team_screen.emit(player_id, StringName(kind), clean)


## Seulement l'ecran regarde en grand, seulement pendant un hack : rien d'autre ne part en image.
@rpc("any_peer", "call_local", "unreliable_ordered", 3)
func _req_hack_frame(jpg: PackedByteArray, cursor: Vector2) -> void:
	var sender := _screen_sender()
	if sender == 0 or sender != _srv_watched_id or not _srv_hacked.has(sender) \
			or jpg.size() > MAX_HACK_FRAME_BYTES or is_flooding(sender, &"hack_frame", MAX_HACK_FRAMES_PER_SECOND):
		return
	_rpc_hack_frame.rpc_id(_larper_id, sender, jpg, cursor)


## (hote) Joueur qui envoie un message d'ecran, s'il en a le droit (sinon 0) : recherche
## en cours, larpeur connu, envoyeur connu qui n'est pas le larpeur.
func _screen_sender() -> int:
	if not multiplayer.is_server() or phase != Phase.RESEARCH:
		return 0
	var sender := _sender()
	if sender == _larper_id or not Net.players.has(sender) or not Net.players.has(_larper_id) or is_spectator(sender):
		return 0
	return sender


@rpc("any_peer", "call_local", "reliable")
func _req_watch(player_id: int) -> void:
	if not multiplayer.is_server() or phase != Phase.RESEARCH or _sender() != _larper_id:
		return
	if not Net.players.has(player_id) or player_id == _larper_id or is_spectator(player_id):
		player_id = 0
	if player_id == _srv_watched_id:
		return
	if Net.players.has(_srv_watched_id):
		_rpc_watched.rpc_id(_srv_watched_id, false)
	_srv_watched_id = player_id
	if player_id != 0:
		_rpc_watched.rpc_id(player_id, true)


@rpc("authority", "call_local", "reliable")
func _rpc_watched(on: bool) -> void:
	watched = on


@rpc("any_peer", "call_local", "reliable")
func _req_end_talk() -> void:
	if not multiplayer.is_server():
		return
	# Scene de test des buzzers : un bot orateur ne rend pas l'antenne tout seul.
	if debug_hold_talk and _sender() != multiplayer.get_unique_id():
		return
	if phase == Phase.TALK and _sender() == speaker_id:
		_start_next_talk()


@rpc("any_peer", "call_local", "reliable")
func _req_vote(ranking_ids: Array, suspect_id: int) -> void:
	if not multiplayer.is_server():
		return
	var voter := _sender()
	if phase != Phase.VOTE or _votes.has(voter) or not Net.players.has(voter) or is_spectator(voter):
		return
	# Le larpeur ne designe personne : son classement seul compte. Un spectateur n'a pas joue la
	# manche : on ne peut pas le designer.
	# Vote du mode complice : le larpeur designe son complice.
	# Un joueur deconnecte reste accusable : partir pendant le vote ne sauve pas le larpeur.
	var suspect := suspect_id if (suspect_id != voter and (voter != _larper_id or debate)
		and (Net.players.has(suspect_id) or _seats.has(suspect_id)) and not is_spectator(suspect_id)) else 0
	# Un expose n'a qu'une place : celui qu'on designe comme larpeur n'est pas classe en plus.
	var clean: Array[int] = []
	for raw: Variant in ranking_ids:
		var target := int(raw)
		if target != voter and target != suspect and target in _talk_order and target not in clean and clean.size() < vote_picks:
			clean.append(target)
	_votes[voter] = {"ranking": clean, "suspect": suspect}
	_check_all_voted()


@rpc("any_peer", "call_local", "reliable")
func _req_judge(done: bool) -> void:
	if not multiplayer.is_server():
		return
	var voter := _sender()
	# L'orateur ne se juge pas lui-meme ; un vote par spectateur.
	if phase != Phase.JUDGE or _judges.has(voter) or voter not in audience():
		return
	_judges[voter] = done
	_check_all_judged()


@rpc("any_peer", "call_local", "reliable")
func _req_stroke(points: PackedVector2Array, color_index: int, width: float, begins: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	if phase != Phase.TALK or sender != speaker_id or points.size() > MAX_STROKE_POINTS:
		return
	_relay(sender, &"_rpc_stroke", [points, color_index, clampf(width, 1.0, 40.0), begins])
	add_stat(sender, "ink", points.size())


@rpc("any_peer", "call_local", "reliable", 5)
func _req_talk_slides(deck: Array) -> void:
	if not multiplayer.is_server() or _sender() != speaker_id or phase not in [Phase.TALK_INTRO, Phase.TALK] \
			or is_flooding(speaker_id, &"talk_slides", 2):
		return
	var clean: Variant = SlideDeckScript.clean(deck, true)
	if clean != null:
		_rpc_talk_slides.rpc(clean)


@rpc("any_peer", "call_local", "reliable")
func _req_turn_slide(index: int, build: int) -> void:
	if not multiplayer.is_server() or _sender() != speaker_id or phase != Phase.TALK or talk_slides.is_empty() \
			or is_flooding(speaker_id, &"turn_slide", MAX_SLIDE_TURNS_PER_SECOND):
		return
	index = clampi(index, 0, talk_slides.size() - 1)
	build = clampi(build, 0, SlideDeckScript.builds(talk_slides[index]))
	if Vector2i(index, build) != Vector2i(talk_slide, talk_build):
		_rpc_turn_slide.rpc(index, build)


@rpc("any_peer", "call_local", "reliable")
func _req_clear_whiteboard() -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	if phase == Phase.TALK and sender == speaker_id:
		_relay(sender, &"_rpc_clear_whiteboard", [])


@rpc("any_peer", "call_local", "reliable")
func _req_larper_seated() -> void:
	if not multiplayer.is_server() or _sender() != _larper_id or phase != Phase.RESEARCH:
		return
	if _larper_unlock_sent and larper_pc_end < 0.0:
		_rpc_larper_pc_end.rpc(maxf(time_left - rules.larper_window, 0.0))


@rpc("any_peer", "call_local", "unreliable_ordered", 1)
func _req_move(position: Vector3, yaw: float, pitch: float, seated: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	if not Net.players.has(sender) or not position.is_finite() or position.length() > MAX_ROAM_DISTANCE:
		return
	_srv_seated[sender] = seated  # retenu meme si le relais est ecrete : _req_hack s'y fie
	if is_finite(yaw) and is_finite(pitch):
		_relay(sender, &"_rpc_move", [sender, position, yaw, clampf(pitch, -PI / 2.0, PI / 2.0), seated])


@rpc("any_peer", "call_local", "unreliable_ordered", 4)
func _req_prop(index: int, place: Transform3D) -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	if not Net.players.has(sender) or index < 0 or index > 512 or not place.is_finite() or place.origin.length() > MAX_ROAM_DISTANCE:
		return
	_relay(sender, &"_rpc_prop", [index, place.orthonormalized()])


@rpc("authority", "call_local", "unreliable_ordered", 4)
func _rpc_prop(index: int, place: Transform3D) -> void:
	prop_moved.emit(index, place)


@rpc("any_peer", "call_local", "reliable")
func _req_speaker_stop() -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	# Salon public (des inconnus) : l'enceinte ne sert pas.
	if Net.players.has(sender) and not is_lobby_public():
		_relay(sender, &"_rpc_speaker_stop", [sender])


@rpc("authority", "call_local", "reliable")
func _rpc_speaker_stop(from_id: int) -> void:
	_mp3_parts.erase(from_id)  # son MP3 encore en route ne jouera pas
	speaker_stopped.emit()


## Morceau du MP3 que `sender` fait jouer a l enceinte. Refuse dans un salon public (des
## inconnus) : la, l enceinte ne joue rien.
@rpc("any_peer", "call_local", "reliable", 5)
func _req_speaker_mp3(offset: int, part: PackedByteArray, last: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	if not Net.players.has(sender) or is_lobby_public() or offset < 0 or offset + part.size() > MAX_MP3_BYTES:
		return
	_relay(sender, &"_rpc_speaker_mp3", [sender, offset, part, last])


@rpc("authority", "call_local", "reliable", 5)
func _rpc_speaker_mp3(from_id: int, offset: int, part: PackedByteArray, last: bool) -> void:
	# Un morceau d'offset 0 commence un nouveau MP3 ; un trou dans la suite l'abandonne.
	var data: PackedByteArray = PackedByteArray() if offset == 0 else _mp3_parts.get(from_id, PackedByteArray())
	if data.size() != offset or offset + part.size() > MAX_MP3_BYTES:
		_mp3_parts.erase(from_id)
		return
	data.append_array(part)
	if not last:
		_mp3_parts[from_id] = data
		return
	_mp3_parts.erase(from_id)
	var stream := mp3_stream(data)
	if stream != null:
		speaker_mp3_received.emit(stream)


## Un spectateur leve la main (une question a la fois, tant qu'il lui reste du temps) ou la baisse.
@rpc("any_peer", "call_local", "reliable")
func _req_question(raise: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	if not raise:
		if asker == sender:
			_rpc_question.rpc(0, time_left, question_left)
		return
	if phase != Phase.TALK or asker != 0 or sender not in audience() or is_buzzed_out() \
			or time_left <= 0.0 or question_time_left(sender) <= 0.0 or question_cooldown_left(sender) > 0.0:
		return
	_rpc_question.rpc(sender, time_left, question_left)


## Un spectateur buzze (une seule fois par expose). Quand tout le public a buzze, l'expose
## s'arrete tout de suite.
@rpc("any_peer", "call_local", "reliable")
func _req_buzz() -> void:
	if not multiplayer.is_server():
		return
	_accept_buzz(_sender())


func _accept_buzz(player_id: int) -> void:
	if phase not in [Phase.TALK, Phase.DEBATE] or player_id == speaker_id or not Net.players.has(player_id) or player_id in buzzed \
			or is_spectator(player_id):
		return
	_rpc_buzzed.rpc(player_id)
	_check_all_buzzed()


@rpc("authority", "call_local", "reliable")
func _rpc_buzzed(player_id: int) -> void:
	if player_id not in buzzed:
		buzzed.append(player_id)
	buzzers_changed.emit()


func _check_all_buzzed() -> void:
	if is_buzzed_out():
		_buzz_out_left = rules.buzz_out_delay  # _process passe a la suite apres le delai


# --- Telephone du larpeur (applis Swap et PC, PhoneApps) ---

## (hote) Le larpeur peut utiliser ce pouvoir maintenant : pendant un expose, une fois par manche.
func _can_use_power(sender: int, power: StringName) -> bool:
	return phase == Phase.TALK and sender == _larper_id and not is_buzzed_out() and not _srv_powers_used.has(power)


func _use_power(sender: int, power: StringName) -> void:
	_srv_powers_used[power] = true
	_rpc_power_used.rpc_id(sender, String(power))


@rpc("authority", "call_local", "reliable")
func _rpc_power_used(power: String) -> void:
	powers_used.append(StringName(power))
	hack_cooldowns_changed.emit()


## Deux joueurs qui n'ont pas encore parle echangent leurs sujets. Ils gardent leurs notes, et ne
## l'apprennent qu'a l'annonce de leur expose (is_subject_swapped). Une image encore en
## telechargement ira au bon joueur (_fetch_images).
@rpc("any_peer", "call_local", "reliable")
func _req_swap_subjects(first_id: int, second_id: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	var waiting := swappable_ids()
	if not rules.subject_swap or first_id == second_id or first_id not in waiting or second_id not in waiting or not _can_use_power(sender, POWER_SWAP):
		return
	_use_power(sender, POWER_SWAP)
	var first: Dictionary = _assignments[first_id]
	var second: Dictionary = _assignments[second_id]
	_assignments[first_id] = second.merged({"prepared": first["name"]})
	_assignments[second_id] = first.merged({"prepared": second["name"]})
	var first_image: PackedByteArray = _images.get(first_id, PackedByteArray())
	_images[first_id] = _images.get(second_id, PackedByteArray())
	_images[second_id] = first_image


## Larper's Choice : seulement le larpeur, pendant l'annonce du premier expose. Il peut
## changer d'avis jusqu'au debut de l'expose ; Larper's Choice lui-meme est exclu.
@rpc("any_peer", "call_local", "reliable")
func _req_pick_event(index: int) -> void:
	if not multiplayer.is_server():
		return
	if _sender() != _larper_id or phase != Phase.TALK_INTRO or talk_index != 0:
		return
	if TalkEvents.id_at(round_event) != TalkEvents.LARPER_CHOICE or not index in TalkEvents.pickable(wheel_events):
		return
	_rpc_chosen_event.rpc(index)


@rpc("authority", "call_local", "reliable")
func _rpc_chosen_event(index: int) -> void:
	chosen_event = index


@rpc("any_peer", "call_local", "reliable")
func _req_throw(item_id: String, origin: Vector3, velocity: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	# Resultats : tout le monde (elimines compris) peut lancer des tomates au larpeur demasque.
	var at_larper := phase == Phase.RESULTS and item_id == "tomato" and Net.players.has(sender) \
		and sender != int(results.get("larper", 0)) and not bool(results.get("survived", false))
	# Debat du mode complice : pas d'orateur, chacun peut viser les autres (playtest 2026-12).
	var debating := phase == Phase.DEBATE
	if not at_larper and ((phase != Phase.TALK and not debating) or not Net.players.has(sender) \
			or (sender == speaker_id and not debating) or is_spectator(sender)):
		return
	if throwables == null or throwables.find(StringName(item_id)) == null or not TalkEvents.item_allowed(StringName(item_id)):
		return
	# Ammo Limit : _srv_ammo est vide au debut de chaque expose (_start_next_talk).
	if TalkEvents.active(TalkEvents.AMMO):
		if int(_srv_ammo.get(sender, 0)) >= TalkEvents.AMMO_LIMIT:
			return
		_srv_ammo[sender] = int(_srv_ammo.get(sender, 0)) + 1
	if not origin.is_finite() or not velocity.is_finite() or origin.length() > MAX_ROAM_DISTANCE:
		return
	# Pas de mitraillage : un lancer trop rapproche du precedent est ignore.
	var now := Time.get_ticks_msec()
	var interval := TalkEvents.FOOD_FIGHT_INTERVAL if TalkEvents.active(TalkEvents.FOOD_FIGHT) else MIN_THROW_INTERVAL
	if now - int(_srv_last_throw.get(sender, -100_000)) < int(interval * 1000.0):
		return
	_srv_last_throw[sender] = now
	if item_id == "rose" and phase == Phase.TALK:
		add_stat(sender, "roses")
	_relay(sender, &"_rpc_throw", [sender, item_id, origin, velocity.limit_length(MAX_THROW_SPEED)])


@rpc("any_peer", "call_local", "reliable")
func _req_phone(raised: bool, sideways: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := _sender()
	if Net.players.has(sender):
		_relay(sender, &"_rpc_phone", [sender, raised, raised and sideways])


# =============================================================================
# Divers
# =============================================================================

## (hote) Ajoute `amount` a une statistique d'un joueur pour les etoiles bonus (BonusStars).
## Ne compte que pendant une partie.
func add_stat(player_id: int, stat: String, amount: float = 1.0) -> void:
	if not Net.is_host() or phase == Phase.LOBBY or player_id == 0:
		return
	var entry: Dictionary = _stats.get(player_id, {})
	entry[stat] = float(entry.get(stat, 0.0)) + amount
	_stats[player_id] = entry
	var talk_entry: Dictionary = _talk_stats.get(player_id, {})
	talk_entry[stat] = float(talk_entry.get(stat, 0.0)) + amount
	_talk_stats[player_id] = talk_entry
	var api_name := AchievementsScript.for_stat(stat, float(entry[stat]), float(talk_entry[stat]))
	if not api_name.is_empty():
		_grant_achievement(player_id, api_name)


## (hote) Une rose a touche l'orateur (StagePhase._on_gift) : rules.rose_points, avec ses points de buzzer.
func add_gift_points() -> void:
	if Net.is_host() and phase == Phase.TALK:
		_buzz_points[speaker_id] = float(_buzz_points.get(speaker_id, 0.0)) + rules.rose_points


## (hote) Fait debloquer un succes Steam a `player_id`, sur sa machine et a lui seul : l'hote
## est le seul a savoir ce qui s'est passe, le client ne fait que recevoir. Une fois par
## partie, et jamais pour un bot.
func _grant_achievement(player_id: int, api_name: String) -> void:
	var key := "%d:%s" % [player_id, api_name]
	if not Net.is_host() or _achievements_sent.has(key) or not Net.players.has(player_id):
		return
	if bool(Net.players[player_id].get("bot", false)):
		return
	_achievements_sent[key] = true
	_rpc_achievement.rpc_id(player_id, api_name)


## (hote) Fin de partie : tous l'ont finie, les premiers (ex aequo compris) l'ont gagnee.
func _grant_final_achievements() -> void:
	var order := ranking()
	for id in order:
		_grant_achievement(id, AchievementsScript.FIRST_GAME)
		if score_of(id) > 0 and score_of(id) == score_of(order[0]):
			_grant_achievement(id, AchievementsScript.WINNER)


## Taille annoncee par l'en-tete d'un JPEG (marqueur SOF), sans le decoder ; ZERO si illisible.
static func jpg_size(bytes: PackedByteArray) -> Vector2i:
	if bytes.size() < 4 or bytes[0] != 0xFF or bytes[1] != 0xD8:
		return Vector2i.ZERO
	var i := 2
	while i + 3 < bytes.size():
		if bytes[i] != 0xFF:
			return Vector2i.ZERO
		var marker := bytes[i + 1]
		if marker == 0xFF:
			i += 1  # octet de remplissage
			continue
		var is_sof := marker >= 0xC0 and marker <= 0xCF and marker not in [0xC4, 0xC8, 0xCC]
		if is_sof:
			if i + 8 >= bytes.size():
				return Vector2i.ZERO
			return Vector2i(bytes[i + 7] << 8 | bytes[i + 8], bytes[i + 5] << 8 | bytes[i + 6])
		i += 2 + (bytes[i + 2] << 8 | bytes[i + 3])
	return Vector2i.ZERO


## Un JPEG recu du reseau peut annoncer une taille enorme pour quelques octets et faire
## allouer des Go au decodage : on lit d'abord l'en-tete.
static func is_safe_jpg(bytes: PackedByteArray) -> bool:
	var dims := jpg_size(bytes)
	return dims.x > 0 and dims.y > 0 and dims.x <= MAX_IMAGE_SIDE and dims.y <= MAX_IMAGE_SIDE


func _decode_image(bytes: PackedByteArray) -> Texture2D:
	if bytes.is_empty() or not is_safe_jpg(bytes):
		return null
	var image := Image.new()
	if image.load_jpg_from_buffer(bytes) != OK:
		return null
	return ImageTexture.create_from_image(image)


func _reset_round_state() -> void:
	is_larper = false
	accomplice_of = 0
	larper_topic = ""
	question = ""
	my_answers = PackedStringArray()
	answers_sent = false
	accomplice_round = false
	debate = false
	voted_out = 0
	theme = ""
	subject = ""
	larper_unlocked = false
	_pc_start_asked = false
	watched = false
	screen_layouts = {}
	screen_pages = {}
	notes = ""
	has_voted = false
	has_judged = false
	speaker_id = 0
	speaker_subject = ""
	speaker_image = null
	talks = []
	slides = []
	slide_images = {}
	talk_slides = []
	talk_slide = 0
	talk_build = 0
	teams = []
	results = {}
	round_index = 0
	Whiteboard.album.clear()
	_reset_wifi()


## XP de fin de partie du joueur local : Cosmetics.PLAY_XP plus son score, une seule fois
## par partie (`game_id` vient de l'hote ; 0 : une fois par passage en FINAL). Donnee ici,
## a la reception de FINAL, et pas par l'ecran final : elle ne depend pas de la scene affichee.
func _reward_local_player(game_id: int) -> void:
	if (game_id != 0 and game_id == _rewarded_game_id) or (game_id == 0 and phase == Phase.FINAL):
		return
	_rewarded_game_id = game_id
	var score := score_of(Net.local_id())
	var gained := Cosmetics.PLAY_XP + maxi(score, 0)
	var before := Profile.level()
	var unlocked := Profile.add_xp(gained)
	last_reward = {"gained": gained, "level_before": before, "unlocked": unlocked}
	if Args.has("quit-after"):  # tests automatiques : XP donnee, meme si le profil n'est pas sauvegarde
		print("[xp] %s id=%d score=%d +%d xp=%d" % [Profile.player_name, Net.local_id(), score, gained, Profile.xp])


## La session reseau s'est terminee : on revient a l'etat d'avant partie.
func _reset_to_lobby() -> void:
	_lost_notes = {"subject": subject, "notes": notes}  # s'il revient dans la manche (_restore_private)
	_reset_round_state()
	_load_rules()
	_borrowed_rules = false
	_resume = {}
	resuming = false
	scores = {}
	phase = Phase.LOBBY
	time_left = 0.0
	start_countdown = 0.0
	phase_changed.emit(phase)

extends SceneTree
## Verifie le filtre de gros mots (scripts/profanity.gd, data/profanity.txt).
## Lancer : godot --headless --path . -s res://tools/check_profanity.gd

## Textes qui doivent etre masques : variantes d'orthographe, leetspeak, espaces, langues.
const BAD := [
	"fuck", "FUCK", "Fuuuuck", "f u c k", "f.u.c.k", "f-u-c-k", "fucking", "motherfucker",
	"sh1t", "$hit", "bullshit", "a$$", "@ss", "asses", "asshole", "b!tch", "bitches",
	"cunt", "n1gger", "nigga", "faggot", "retarded", "kys", "kill yourself",
	"fu ck", "fu.ck", "fuc king", "sh it", "a ss hole", "bit ch", "ni gger", "pu tain", "傻 逼",
	"putain", "enculé", "salope", "pute", "hijo de puta", "pendejo", "coño", "caralho",
	"foda-se", "arschloch", "Hurensohn", "Scheiße", "scheisse", "kurwa", "spierdalaj",
	"хуй", "пиздец", "блядь", "сука", "nahuy", "傻逼", "操你妈", "死ね", "マンコ", "씨발", "병신",
	# liste LDNOOBW (data/profanity_ldnoobw.txt)
	"wanker", "tosser", "camwhore", "gilipollas", "chupapollas", "paneleiro", "Wichser", "Schwuchtel",
	"skurwysyn", "мудило", "гандон", "婊子", "王八蛋", "フェラチオ", "개새끼", "니기미",
]
## Textes qui ne doivent pas bouger (Scunthorpe et voisins).
const GOOD := [
	"Scunthorpe", "assassin", "class", "bass", "passage", "embarrass", "Assume", "cocktail",
	"cockpit", "shiitake", "analysis", "therapist", "grape", "Dickens", "snigger", "Penistone",
	"title", "constitution", "hello", "shell", "as", "Niger", "technique", "computer",
	"vergüenza", "употреблять", "застрахуйте", "시발점", "バカンス", "我操心", "我妈妈的书",
	"cum laude", "The Emu War of 1932", "Player 1", "buzzer", "Spaß", "Fukushima", "pass the ball",
	"an all-in-one", "an Al Pacino movie", "por nada", "por no", "la mer de Chine", "go ok", "mil fans",
	"I am so in to it as we go", "this hit", "do it as I do", "P. D. James", "ni qu'il",
	# entrees de LDNOOBW ignorees ("-mot" dans profanity.txt) : mots courants ou neutres
	"Anales de historia", "café con leche", "un cul-de-sac", "Bitte schön", "mit den Vögeln", "uma aranha",
	"o veado corre", "jajko", "какая разница", "体操比赛", "性能很好", "ファンタジー小説", "グローバル",
	"ホモサピエンス", "보지 않았다", "자지 않았다", "유모차", "Super Bowl XXX", "suck it up", "hardcore punk",
]


func _initialize() -> void:
	for text: String in BAD:
		assert(Profanity.has_profanity(text), "non masque : %s" % text)
	for text: String in GOOD:
		assert(Profanity.clean(text) == text, "masque a tort : %s -> %s" % [text, Profanity.clean(text)])
	# Seul le mot est masque, a la meme longueur ; espaces et ponctuation restent.
	assert(Profanity.clean("what the fuck!") == "what the ****!")
	assert(Profanity.clean("f u c k off") == "* * * * off")
	assert(Profanity.clean("Scunthorpe cunt") == "Scunthorpe ****")
	assert(Profanity.clean("你是傻逼吗") == "你是**吗")
	assert(Profanity.clean("you fu ck") == "you ** **")
	# une expression d'exception ne protege pas le mot qui la suit
	assert(Profanity.clean("por nigger") == "por ******")
	assert(Profanity.clean("mil fuck") == "mil ****")
	# un mot deja entier n'entraine pas le suivant ("fuck yeah" n'est pas "fuckyeah")
	assert(Profanity.clean("fuck yeah") == "**** yeah")
	# texte de page web : pas de recherche des mots deguises
	assert(Profanity.clean("f u c k", false) == "f u c k")
	assert(Profanity.clean("what the fuck", false) == "what the ****")
	assert(Profanity.clean("") == "")
	print("check_profanity: OK")
	quit()

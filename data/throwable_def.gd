class_name ThrowableDef
extends Resource
## Un objet que le public peut lancer pendant un expose (tomate, rose...). Un fichier .tres
## par objet dans res://data/throwables/, a ajouter a res://data/throwable_catalog.tres.
## Le vol et l'impact sont joues par scenes/talk/projectile.tscn chez chaque joueur.

## Identifiant technique, unique, en snake_case.
@export var id: StringName
## Nom de l'objet, en anglais (langue source des textes).
@export var display_name: String
## Icone de la barre du public.
@export var icon: Texture2D
## Modele 3D de l'objet en vol (un .glb de assets/models/).
@export var model: PackedScene

@export_group("Vol")
## Vitesse de depart, en metres par seconde.
@export_range(4.0, 30.0) var speed: float = 14.0
## Poids apparent : 1 tombe comme un objet normal, moins de 1 plane.
@export_range(0.1, 3.0) var gravity_scale: float = 1.0
## Vitesse de rotation en vol, en tours par seconde.
@export_range(0.0, 6.0) var spin: float = 1.5
## Le lancer part un peu au-dessus de la visee, en degres, pour une belle cloche.
@export_range(0.0, 30.0) var loft: float = 6.0
## Au sol, l'objet roule tout droit en ralentissant au lieu de s'arreter (boule de bowling).
@export var rolls: bool = false

@export_group("Impact")
## Cadeau : au lieu de renverser qui il touche, il fait des coeurs et rapporte
## GameRules.rose_points a l'orateur (une fois par spectateur et par expose).
@export var gift: bool = false
## Peau de banane : posee au sol, elle fait glisser et tomber qui marche dessus (une fois).
@export var slippery: bool = false
## Tache laissee a l'impact : de preference un Decal (projete selon -Y, voir
## scenes/talk/tomato_splat.tscn), sinon un modele a plat, normale vers +Y. Vide : l'objet reste pose
## la ou il est tombe.
@export var splat: PackedScene
## Temps pendant lequel la tache ou l'objet reste visible, en secondes.
@export_range(1.0, 60.0) var stay_time: float = 12.0
## Un joueur touche en pleine tete a l'ecran barbouille pendant ce temps, en secondes
## (0 : aucun effet sur son ecran).
@export_range(0.0, 10.0) var face_splat_time: float = 0.0
## Couleur de la tache sur l'ecran du joueur touche.
@export var face_splat_color: Color = Color(0.86, 0.1, 0.08)

@export_group("Sons")
## Son du lancer (nom dans assets/audio/sfx, sans extension).
@export var throw_sound: String = "throw_whoosh"
## Sons de l'impact : un au hasard dans la liste.
@export var hit_sounds: PackedStringArray = PackedStringArray(["thud_soft"])

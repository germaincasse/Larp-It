class_name HackAdContent
extends Resource
## Contenu d'une fausse pub du hack "Popups" : titre de fenetre, slogan, bouton,
## image et couleur. Consigne de Germain : tres peu de texte (slogan de 3 a 6 mots,
## bouton d'un mot), c'est l'image qui fait passer le message.
## Les pubs sont listees dans popup_storm.tscn (propriete `ads`) : pour en ajouter une, ajoute un element a la liste dans l'inspecteur.

## Titre de la fenetre (barre bleue).
@export var title: String = "Congrats!"
## Slogan en gros (3 a 6 mots).
@export var headline: String = ""
## Texte du bouton clignotant (un mot).
@export var button_text: String = "CLICK"
## Grosse image de la pub (une icone Tango suffit).
@export var icon: Texture2D
## Couleur du bandeau.
@export var accent: Color = Color(0.85, 0.1, 0.1)

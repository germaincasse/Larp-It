"""Cotes de la salle de conference (scenes/world/ted_stage.tscn), en coordonnees GODOT.

Module sans dependance a Blender : il est importe par build_ted_stage.py (modeles) et sert
de reference pour placer les noeuds de ted_stage.tscn (rangees, collisions, lumieres).
Changer une cote ici deplace le modele : penser a deplacer les noeuds du .tscn avec.

Repere : origine au sol de la salle, au pied de la face avant de la scene, dans l'axe.
La scene et l'ecran sont vers +Z, le public vers -Z, x negatif = cote "Left" des noeuds.
"""

import math

# --- Salle (cotes interieures) -------------------------------------------------------
HALL_X = 13.0          # demi-largeur
HALL_Z_BACK = 9.3      # mur derriere le fond de scene
HALL_Z_REAR = -23.0    # mur du fond, derriere le dernier rang
HALL_H = 13.0          # plafond

# --- Scene ---------------------------------------------------------------------------
STAGE_W = 26.0         # de mur a mur
STAGE_D = 9.0          # de z 0 (face avant) a z 9
STAGE_H = 1.0
CIRCLE_R = 2.0         # rond de tapis rouge
CIRCLE_Z = 2.4         # son centre (bord avant a 0.4 m du nez de scene)
SPEAKER = (0.0, STAGE_H, CIRCLE_Z)   # SpeakerSpot

# Deux escaliers a l'avant, dans l'axe des deux allees.
STAIR_X = 5.74
STAIR_W = 2.0
STAIR_RISERS = 6       # 6 contremarches de 1/6 m, 5 marches
STAIR_TREAD = 0.32
STAIR_RUN = STAIR_RISERS * STAIR_TREAD   # 1.92 m : longueur de la rampe de collision

# --- Ecran geant ---------------------------------------------------------------------
SCREEN_W = 16.0
SCREEN_H = 7.0
SCREEN_CLEAR = 2.8     # bas de l'ecran au-dessus du plancher de scene
SCREEN_POS = (0.0, STAGE_H + SCREEN_CLEAR + SCREEN_H / 2.0, 8.3)
BACKDROP_Z = 8.75      # face avant des rideaux de fond

# --- Lettres LARP IT -----------------------------------------------------------------
LETTERS_POS = (0.0, STAGE_H, 6.8)   # derriere l'orateur, centrees sous l'ecran geant
LETTERS_YAW = 0.0      # degres : face au public

# --- Public --------------------------------------------------------------------------
SLOPE_DEG = 10.0
SLOPE_Z0 = -4.0        # le sol monte a partir d'ici (y = 0), vers -Z
ROW_COUNT = 13
ROW_Z0 = -4.9          # origine des sieges du 1er rang
ROW_PITCH = 1.3
SEAT_PITCH = 0.7       # largeur d'une place, accoudoir partage
SEAT_FRONT = 0.22      # emprise d'un siege devant son origine (vers la scene)
SEAT_BACK = 0.38       # et derriere : 0.6 m de siege, 0.7 m de passage libre
SEAT_TOP = 1.26        # haut du dossier au-dessus de l'origine du siege
SEAT_REF_AHEAD = 0.25  # l'origine d'un siege est a la hauteur du sol 0.25 m devant lui
STAND_AHEAD = 0.57     # StandPoint : milieu du passage, devant le siege
CENTER_SEATS = 14
SIDE_SEATS = 6
PLAYER_SEATS = 4       # places des joueurs au milieu des 2 premiers rangs
AISLE_W = 1.6

SEAT_END = 0.04        # demi-epaisseur d'un montant de bout de rangee
CENTER_HALF = CENTER_SEATS * SEAT_PITCH / 2.0 + SEAT_END        # 4.94
SIDE_W = SIDE_SEATS * SEAT_PITCH + 2.0 * SEAT_END               # 4.28
AISLE_X = CENTER_HALF + AISLE_W / 2.0                           # 5.74 : axe d'une allee
SIDE_X = CENTER_HALF + AISLE_W + SIDE_W / 2.0                   # 8.68 : centre d'un bloc lateral
SIDE_AISLE_W = HALL_X - (SIDE_X + SIDE_W / 2.0)                 # 2.18 : allee le long du mur

SLOPE_TAN = math.tan(math.radians(SLOPE_DEG))


def floor_y(z: float) -> float:
    """Hauteur du sol de la salle a la profondeur z (0 devant la scene, puis la pente)."""
    return max(0.0, (SLOPE_Z0 - z) * SLOPE_TAN)


def row_z(k: int) -> float:
    return ROW_Z0 - ROW_PITCH * k


def row_y(k: int) -> float:
    """Hauteur de l'origine des sieges du rang k (0 = premier rang)."""
    return floor_y(row_z(k) + SEAT_REF_AHEAD)


def player_seat_x(i: int) -> float:
    """x du siege joueur i (0..3) dans son rang."""
    return (i - (PLAYER_SEATS - 1) / 2.0) * SEAT_PITCH


# --- Projecteurs ---------------------------------------------------------------------
# Deux ponts : un pont de face au-dessus du public, un pont de contre au-dessus du fond de
# scene. Chaque projecteur du modele (stage_rig.glb) correspond a un SpotLight3D de meme
# nom dans ted_stage.tscn : (nom, position, point vise, teinte de la lentille).
TRUSS_Y = 11.6
TRUSS_FRONT_Z = -6.0
TRUSS_BACK_Z = 5.5
TRUSS_FRONT_X = 10.5   # demi-longueur
TRUSS_BACK_X = 12.0
LAMP_Y = 11.0

FIXTURES = [
    ("KeyLeft", (-4.5, LAMP_Y, TRUSS_FRONT_Z), (0.0, 2.3, CIRCLE_Z), "warm"),
    ("KeyRight", (4.5, LAMP_Y, TRUSS_FRONT_Z), (0.0, 2.3, CIRCLE_Z), "warm"),
    ("WashLeft", (-8.5, LAMP_Y, TRUSS_FRONT_Z), (-8.0, 1.0, 3.0), "warm"),
    ("WashCenter", (0.0, LAMP_Y, TRUSS_FRONT_Z), (0.0, 1.0, 5.0), "warm"),
    ("WashRight", (8.5, LAMP_Y, TRUSS_FRONT_Z), (8.0, 1.0, 3.0), "warm"),
    ("LettersLight", (-6.5, LAMP_Y, TRUSS_FRONT_Z), (-8.3, 1.7, 6.0), "white"),
    ("TopCircle", (0.0, LAMP_Y, TRUSS_BACK_Z), (0.0, 1.0, CIRCLE_Z), "warm"),
    ("BackLeft", (-5.5, LAMP_Y, TRUSS_BACK_Z), (0.0, 1.8, CIRCLE_Z), "red"),
    ("BackRight", (5.5, LAMP_Y, TRUSS_BACK_Z), (0.0, 1.8, CIRCLE_Z), "red"),
    ("BeamLeft", (-10.0, LAMP_Y, TRUSS_BACK_Z), (-7.0, 1.0, 1.5), "red"),
    ("BeamRight", (10.0, LAMP_Y, TRUSS_BACK_Z), (7.0, 1.0, 1.5), "red"),
]

# Projecteurs rouges poses au sol de la scene, qui remontent le long des rideaux de fond.
UPLIGHTS = [
    ("Uplight0", (-11.4, STAGE_H + 0.16, 8.0), (-11.4, 8.0, BACKDROP_Z)),
    ("Uplight1", (-9.4, STAGE_H + 0.16, 8.0), (-9.4, 8.0, BACKDROP_Z)),
    ("Uplight2", (-5.4, STAGE_H + 0.16, 7.7), (-5.4, 3.0, BACKDROP_Z)),
    ("Uplight3", (-1.8, STAGE_H + 0.16, 7.7), (-1.8, 3.0, BACKDROP_Z)),
    ("Uplight4", (1.8, STAGE_H + 0.16, 7.7), (1.8, 3.0, BACKDROP_Z)),
    ("Uplight5", (5.4, STAGE_H + 0.16, 7.7), (5.4, 3.0, BACKDROP_Z)),
    ("Uplight6", (9.4, STAGE_H + 0.16, 8.0), (9.4, 8.0, BACKDROP_Z)),
    ("Uplight7", (11.4, STAGE_H + 0.16, 8.0), (11.4, 8.0, BACKDROP_Z)),
]

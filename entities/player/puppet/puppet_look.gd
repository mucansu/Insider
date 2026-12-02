class_name PuppetLook
extends Resource
## Puppet look (US-014; GDD §14.1, KR-017): role silhouette from the headgear, proportions and costume colours. Role is a cosmetic parameter,
## not a separate class (S10). Player identity is the scarf colour from `ThemeTokens.PLAYER_COLORS[slot]`, not from here; the look
## says whether there is a scarf (civilians have none).
## Texture slots: optional texture per part (hand-drawn/generated part art later). If empty the part is drawn in code; if set, Puppet draws
## the texture into the part's frame (frames from Puppet.part_rect()).

enum Gear { NONE, HOOD, BEANIE, CAP, POLICE }
## US-058 NPC accessory (one per look).
enum Accessory { NONE, BAG, HAT, NECK_SCARF }

## Headgear (role silhouette).
@export var gear: Gear = Gear.NONE
## Body width multiplier (Muscle wide, Tech narrow).
@export_range(0.5, 1.5, 0.01) var width: float = 1.0
## Whether there is a scarf (player identity).
@export var has_scarf: bool = true
## Body badge (guard/police).
@export var badge: bool = false

@export_group("Renkler")
@export var skin_color: Color = Color.WHITE
@export var hair_color: Color = Color.BLACK
@export var coat_color: Color = Color.BLACK
@export var shoe_color: Color = Color.BLACK
@export var eye_color: Color = Color.BLACK
@export var blush_color: Color = Color.TRANSPARENT
## Headgear main / dark / accent colour (hood, beanie band, headphones, visor, badge).
@export var gear_color: Color = Color.BLACK
@export var gear_dark_color: Color = Color.BLACK
@export var gear_accent_color: Color = Color.WHITE

@export_group("NPC kılığı")
## US-058 NPC costume (all off for players): apron over the torso (owner/clerk), short sleeve caps, long coat (passerby), tank top +
## slippers (neighbour), angry brows, moustache and one accessory. Drawn by PuppetCostume; colours below.
@export var apron: bool = false
@export var short_sleeves: bool = false
@export var long_coat: bool = false
@export var tank_top: bool = false
@export var slippers: bool = false
@export var angry_brows: bool = false
@export var moustache: bool = false
@export var accessory: Accessory = Accessory.NONE
## Apron / accessory colour (bag, hat, neck scarf).
@export var apron_color: Color = Color.WHITE
@export var accessory_color: Color = Color.BLACK

@export_group("Doku yuvaları")
@export var head_texture: Texture2D = null
@export var headgear_texture: Texture2D = null
@export var body_texture: Texture2D = null
@export var hand_texture: Texture2D = null

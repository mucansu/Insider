class_name ThemeTokens
extends RefCounted
## Theme tokens and tone infrastructure (S9 — docs/notes/mimari.md, KR-005, GDD §13).
##
## Layout:
## - Constants (BG, FG, ...) are the **noir** tone's values: used where compile-time constants are needed (e.g. level placeholder colours). This file is noir's single source.
## - A tone is a `Tone` resource (ui/theme/tone.gd): palette + type + shape. `noir_tone()` builds noir from these constants; future tones are `ui/theme/tones/<id>.tres`.
## - Each tone's Godot theme is `ui/theme/<id>.tres` (`noir.tres` for noir), generated from the tone by ThemeBuilder: `godot --headless --path . -s res://ui/theme/build_themes.gd`.
##   Never hand-edited; tests/unit/test_ui_theme.gd checks the generated file matches the tone.
## - Screens get the theme via `ThemeTokens.apply(root)`; tone-aware code reads colours from `ThemeTokens.tone()`.
## - GAMEPLAY_* and PLAYER_COLORS are gameplay-meaningful: not tone-dependent, identical in every tone (no counterpart in `Tone`; the theme takes them straight from here).

# --- noir palette ---
const BG := Color("#0f1114")
const FG := Color("#e6e2d8")
## Lightened from the stub value (#7a7e86) so AA contrast (>= 4.5) also holds on card and input backgrounds.
const MUTED := Color("#868a92")
const ACCENT := Color("#c9a24b")
const WALL := Color("#2c2f36")
const FLOOR := Color("#1a1c21")
## Card/panel background.
const SURFACE := Color("#161920")
## Input field and button background.
const SURFACE_RAISED := Color("#1f232b")
## Edge and divider line.
const LINE := Color("#2f343d")

# --- noir level palette (IS-008): level placeholder drawing, levels/level_layout.gd ---
## Tone counterparts are `Tone.level_*_color`; the level reads them from `tone()`. Map edge fill is BG; edge scan, kerb border and glass frame are WALL (bg_color, wall_color in the tone).
## Values are today's results of the US-002 derivations (ratios in the comments); fixed so UI tweaks (e.g. MUTED contrast) do not shift the level look.
## Sales floor and door gap: FLOOR -> ACCENT 12% (lit interior).
const LEVEL_FLOOR := Color("#2f2c26")
## Back room floor: FLOOR -> ACCENT 5%.
const LEVEL_BACKROOM := Color("#232323")
## Pavement and alley: FLOOR -> WALL 40%.
const LEVEL_SIDEWALK := Color("#212429")
## Street: BG -> FLOOR 50%.
const LEVEL_STREET := Color("#15171b")
## Wall fill: WALL -> MUTED 45%.
const LEVEL_WALL := Color("#55585f")
## Edge line on the walkable side of a wall (MUTED).
const LEVEL_WALL_EDGE := Color("#868a92")
## Shop-window glass strip: MUTED -> FG 25%.
const LEVEL_GLASS := Color("#9ea0a4")
## Shelf fill: WALL -> MUTED 20%.
const LEVEL_SHELF := Color("#3e4148")
## Shelf outline and dividers: MUTED darkened 25%.
const LEVEL_SHELF_EDGE := Color("#65686e")
## Counter fill: ACCENT darkened 60%.
const LEVEL_COUNTER := Color("#50411e")
## Counter outline: ACCENT darkened 35%.
const LEVEL_COUNTER_EDGE := Color("#836931")

# --- noir type and shape (font: Godot default) ---
const FONT_SIZE_SMALL := 15
const FONT_SIZE_BODY := 18
const FONT_SIZE_HEADING := 24
const FONT_SIZE_TITLE := 64
const TITLE_LETTER_SPACING := 10
const CAPTION_LETTER_SPACING := 2
const CORNER_RADIUS := 2
const BORDER_WIDTH := 1
const FOCUS_WIDTH := 2

# --- tone-independent layout ---
const SPACING := 10
const PADDING := 16
const SCREEN_MARGIN := 20

# --- gameplay-meaningful colours (identical in every tone) ---
const GAMEPLAY_ALERT := Color("#d8453a")
const GAMEPLAY_CASH := Color("#58b368")
## Escape point (US-038): world marker, HUD edge arrow and escape rows. Yellow: distinct from cash green, alert red and player colours; high contrast on the noir ground (BG).
const GAMEPLAY_ESCAPE := Color("#e9dd4f")
## Job start point in prep (IS-114, GB-13): world ring + "START" tag, host edge arrow and the HUD prep line. Pink: distinct from the
## escape yellow (players gathered at the escape point thinking it was the start), cash green, alert red and player colours.
const GAMEPLAY_START := Color("#f27ac8")

# --- vision fog (US-011a; GDD §6.5): tile tones, levels/fog/fog_layer ---
## Fog tone = BG overlaid with alpha; the saturation multiplier applies to the image below first.
## Unknown: opaque flat tone (no content leaks); only the sketch (wall edges, door thresholds) draws above the fog.
const GAMEPLAY_FOG_UNKNOWN := Color(BG.r, BG.g, BG.b, 1.0)
const GAMEPLAY_FOG_UNKNOWN_SATURATION := 1.0
## Memory: seen earlier this phase, not currently seen (structures and furniture as last seen, faded).
const GAMEPLAY_FOG_MEMORY := Color(BG.r, BG.g, BG.b, 0.55)
const GAMEPLAY_FOG_MEMORY_SATURATION := 0.5
## Ambient (directional mode only): the sides of the sharp cone.
const GAMEPLAY_FOG_PERIPHERAL := Color(BG.r, BG.g, BG.b, 0.30)
const GAMEPLAY_FOG_PERIPHERAL_SATURATION := 0.6
## Dark-zone scan (45 deg; dark tiles in memory tone even inside the line of sight): MUTED, alpha 0.35.
const GAMEPLAY_FOG_DARK_HATCH := Color(MUTED.r, MUTED.g, MUTED.b, 0.35)

# --- NPC attention readability (IS-096; GDD §9.3 "Sahip okunurluğu"): NpcVisual cone, drawn in the tone's FG ---
## Cone fill opacity when calm (the local player is not inside it).
const GAMEPLAY_CONE_ALPHA := 0.15
## Cone fill opacity while the local player stands inside the cone, plus an edge line of this opacity and width (px).
const GAMEPLAY_CONE_WATCHED_ALPHA := 0.25
const GAMEPLAY_CONE_EDGE_ALPHA := 0.35
const GAMEPLAY_CONE_EDGE_WIDTH := 1.0

# --- NPC costumes (US-058; GDD §14.1): NpcLooks builds the NPC puppet looks from these (identical in every tone) ---
## Muted, desaturated cloth so NPCs never read as a player colour (scarf identity, PLAYER_COLORS).
const NPC_SKIN: Array[Color] = [Color("#e8d5bf"), Color("#c9a27e"), Color("#8f6a4c")]
const NPC_HAIR: Array[Color] = [Color("#2a2523"), Color("#5a3e2b"), Color("#8a8580"), Color("#a5844f")]
const NPC_EYE := Color("#1b1d23")
const NPC_BLUSH := Color(0.87, 0.47, 0.43, 0.22)
const NPC_SHOE := Color("#121418")
## Owner / clerk: off-white short-sleeved shirt + brown-gold apron (the owner's old accent identity).
const NPC_OWNER_SHIRT := Color("#cfc9bb")
const NPC_APRON := Color("#8c6a32")
## Customer palettes (coat) and accessory colours (bag, hat, neck scarf).
const NPC_CUSTOMER_COATS: Array[Color] = [Color("#6b5a3a"), Color("#4d5a3c"), Color("#6a3a3e"), Color("#3f4a5c")]
const NPC_ACCESSORIES: Array[Color] = [Color("#a8743f"), Color("#7a2f2f"), Color("#c7b48a"), Color("#55606a")]
## Passerby long coats.
const NPC_PASSERBY_COATS: Array[Color] = [Color("#4a4540"), Color("#2f3440")]
## Neighbour (chaser): tank top and slippers.
const NPC_TANK_TOP := Color("#d6d3cc")
const NPC_SLIPPER := Color("#4a5a70")

## Player colours, in join order (max 4 players).
const PLAYER_COLORS: Array[Color] = [
	Color("#4f9ddf"),
	Color("#e48a3a"),
	Color("#a77fd8"),
	Color("#45b8aa"),
]

const DEFAULT_TONE_ID := &"noir"
const THEME_DIR := "res://ui/theme"
const TONES_DIR := "res://ui/theme/tones"

static var _tone: Tone = null
## US-025: player font scale (GameSettings); 1.0 = the generated theme as is, otherwise a cached runtime copy with scaled font sizes.
static var _font_scale: float = 1.0
static var _scaled_cache: Dictionary = {}

## Group of screen roots that got the theme through `apply` (re-themed when the font scale changes).
const THEMED_GROUP := &"theme_roots"
const FONT_CAP_META := &"font_scale_cap"
## Theme types whose font size the player scale leaves alone (display title).
const FONT_SCALE_EXEMPT: Array[StringName] = [&"TitleLabel", &"AlertTitleLabel"]


## Noir tone, from the constants above.
static func noir_tone() -> Tone:
	var t := Tone.new()
	t.id = DEFAULT_TONE_ID
	t.name_key = "TONE_NOIR"
	t.bg_color = BG
	t.surface_color = SURFACE
	t.raised_color = SURFACE_RAISED
	t.line_color = LINE
	t.fg_color = FG
	t.muted_color = MUTED
	t.accent_color = ACCENT
	t.wall_color = WALL
	t.floor_color = FLOOR
	t.level_floor_color = LEVEL_FLOOR
	t.level_backroom_color = LEVEL_BACKROOM
	t.level_sidewalk_color = LEVEL_SIDEWALK
	t.level_street_color = LEVEL_STREET
	t.level_wall_color = LEVEL_WALL
	t.level_wall_edge_color = LEVEL_WALL_EDGE
	t.level_glass_color = LEVEL_GLASS
	t.level_shelf_color = LEVEL_SHELF
	t.level_shelf_edge_color = LEVEL_SHELF_EDGE
	t.level_counter_color = LEVEL_COUNTER
	t.level_counter_edge_color = LEVEL_COUNTER_EDGE
	t.font_size_small = FONT_SIZE_SMALL
	t.font_size_body = FONT_SIZE_BODY
	t.font_size_heading = FONT_SIZE_HEADING
	t.font_size_title = FONT_SIZE_TITLE
	t.title_letter_spacing = TITLE_LETTER_SPACING
	t.caption_letter_spacing = CAPTION_LETTER_SPACING
	t.corner_radius = CORNER_RADIUS
	t.border_width = BORDER_WIDTH
	t.focus_width = FOCUS_WIDTH
	return t


## Active tone (default noir). Online the host picks the tone (GDD §13); the picker flow comes in later items.
static func tone() -> Tone:
	if _tone == null:
		_tone = noir_tone()
	return _tone


## Sets the active tone; null returns to noir. Screens opened afterwards get the new tone's theme.
static func set_tone(value: Tone) -> void:
	_tone = value


## Noir + ui/theme/tones/*.tres (by file name, noir first).
static func available_tones() -> Array[Tone]:
	var out: Array[Tone] = [noir_tone()]
	if not DirAccess.dir_exists_absolute(TONES_DIR):
		return out
	var files: PackedStringArray = DirAccess.get_files_at(TONES_DIR)
	files.sort()
	for f: String in files:
		if not f.ends_with(".tres"):
			continue
		var t: Tone = load(TONES_DIR.path_join(f)) as Tone
		if t == null:
			push_warning("ThemeTokens: ton kaynağı okunamadı: " + f)
		elif t.id == DEFAULT_TONE_ID:
			push_warning("ThemeTokens: noir sabitlerden gelir, %s yok sayıldı" % f)
		else:
			out.append(t)
	return out


## Path of the tone's generated Godot theme.
static func theme_path(tone_id: StringName) -> String:
	return THEME_DIR.path_join("%s.tres" % tone_id)


## Theme of the active tone; falls back to the noir theme if its file is missing. Under a font scale other than 1 a scaled copy
## (`max_font_scale` > 0 caps the scale).
static func theme(max_font_scale: float = 0.0) -> Theme:
	var path: String = theme_path(tone().id)
	if not ResourceLoader.exists(path):
		push_warning("ThemeTokens: tema yok (%s), noir kullanılıyor; build_themes.gd çalıştırılmalı" % path)
		path = theme_path(DEFAULT_TONE_ID)
	var base: Theme = load(path) as Theme
	var scale: float = effective_font_scale(max_font_scale)
	if is_equal_approx(scale, 1.0):
		return base
	var cache_key: String = "%s@%s" % [path, scale]
	if not _scaled_cache.has(cache_key):
		_scaled_cache[cache_key] = scaled_theme(base, scale)
	return _scaled_cache[cache_key] as Theme


## Player font scale, capped by `max_font_scale` (0 = no cap).
static func effective_font_scale(max_font_scale: float = 0.0) -> float:
	return _font_scale if max_font_scale <= 0.0 else minf(_font_scale, max_font_scale)


## Copy of `base` with the default and every type's font sizes multiplied by `scale` (rounded); the display title
## (FONT_SCALE_EXEMPT, already 64 px) keeps its size.
static func scaled_theme(base: Theme, scale: float) -> Theme:
	var t: Theme = base.duplicate() as Theme
	t.default_font_size = roundi(base.default_font_size * scale)
	for type: StringName in base.get_font_size_type_list():
		if type in FONT_SCALE_EXEMPT:
			continue
		for item: StringName in base.get_font_size_list(type):
			t.set_font_size(item, type, roundi(base.get_font_size(item, type) * scale))
	return t


static func font_scale() -> float:
	return _font_scale


## Sets the font scale (US-025) and re-themes every screen root currently in the tree.
static func set_font_scale(scale: float) -> void:
	if is_equal_approx(scale, _font_scale):
		return
	_font_scale = scale
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for node: Node in tree.get_nodes_in_group(THEMED_GROUP):
		(node as Control).theme = theme(float(node.get_meta(FONT_CAP_META, 0.0)))


## The screen root gets the active tone's theme through this call. `max_font_scale` (> 0) caps the player font scale for a
## dense screen (US-025: the main menu form at 720p); the cap is kept for later re-theming.
static func apply(root: Control, max_font_scale: float = 0.0) -> void:
	root.set_meta(FONT_CAP_META, max_font_scale)
	root.theme = theme(max_font_scale)
	root.add_to_group(THEMED_GROUP)

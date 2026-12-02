class_name NpcLooks
extends RefCounted
## NPC puppet looks (US-058; GDD §14.1, KR-017): builds a PuppetLook per role and seed, colours from ThemeTokens.NPC_* (S9). The seed is
## the NPC node name's hash (`seed_of`): spawned NPCs get the same name on every peer, so every peer draws the same costume (no network
## field). Owner/clerk = shirt + apron + short sleeves + moustache; customer = 4 coat palettes x accessory (none, bag, hat, neck scarf);
## passerby = long coat (sometimes a hat); neighbour (chaser) = tank top + slippers + angry brows. Small width/height variation. No
## trailing scarf: that is player identity.

## Body width (PuppetLook.width) and height (puppet scale) ranges for civilians; owner and neighbour are fixed.
const WIDTH_MIN := 0.92
const WIDTH_STEP := 0.05
const WIDTH_STEPS := 5
const HEIGHT_MIN := 0.95
const HEIGHT_STEP := 0.025
const HEIGHT_STEPS := 5
const OWNER_WIDTH := 1.12
const OWNER_HEIGHT := 1.03
const NEIGHBOUR_WIDTH := 1.25
const NEIGHBOUR_HEIGHT := 0.98

static var _cache: Dictionary = {}


## Deterministic seed of an NPC (same on every peer).
static func seed_of(npc_name: String) -> int:
	return absi(npc_name.hash())


## Customer palette index (0..NPC_CUSTOMER_COATS.size()-1).
static func palette(npc_seed: int) -> int:
	return _part(npc_seed, 0, ThemeTokens.NPC_CUSTOMER_COATS.size())


static func accessory(role: NpcVisual.Role, npc_seed: int) -> PuppetLook.Accessory:
	match role:
		NpcVisual.Role.CUSTOMER:
			return _part(npc_seed, 2, 4) as PuppetLook.Accessory
		NpcVisual.Role.PASSERBY:
			return PuppetLook.Accessory.HAT if _part(npc_seed, 6, 3) == 0 else PuppetLook.Accessory.NONE
	return PuppetLook.Accessory.NONE


## Puppet height scale.
static func height(role: NpcVisual.Role, npc_seed: int) -> float:
	match role:
		NpcVisual.Role.OWNER:
			return OWNER_HEIGHT
		NpcVisual.Role.CHASER:
			return NEIGHBOUR_HEIGHT
	return HEIGHT_MIN + _part(npc_seed, 8, HEIGHT_STEPS) * HEIGHT_STEP


## Look for a role and seed (cached; shared, do not modify).
static func look_for(role: NpcVisual.Role, npc_seed: int) -> PuppetLook:
	var key: String = "%d:%d" % [role, npc_seed]
	if _cache.has(key):
		return _cache[key] as PuppetLook
	var look := PuppetLook.new()
	look.has_scarf = false
	look.gear = PuppetLook.Gear.NONE
	look.eye_color = ThemeTokens.NPC_EYE
	look.blush_color = ThemeTokens.NPC_BLUSH
	look.shoe_color = ThemeTokens.NPC_SHOE
	look.skin_color = _pick(ThemeTokens.NPC_SKIN, _part(npc_seed, 12, 3))
	look.hair_color = _pick(ThemeTokens.NPC_HAIR, _part(npc_seed, 16, 4))
	look.width = WIDTH_MIN + _part(npc_seed, 4, WIDTH_STEPS) * WIDTH_STEP
	look.accessory = accessory(role, npc_seed)
	look.accessory_color = _pick(ThemeTokens.NPC_ACCESSORIES, _part(npc_seed, 20, 4))
	match role:
		NpcVisual.Role.OWNER:
			look.width = OWNER_WIDTH
			look.skin_color = ThemeTokens.NPC_SKIN[0]
			look.hair_color = ThemeTokens.NPC_HAIR[2]
			look.coat_color = ThemeTokens.NPC_OWNER_SHIRT
			look.apron = true
			look.apron_color = ThemeTokens.NPC_APRON
			look.short_sleeves = true
			look.moustache = true
		NpcVisual.Role.CUSTOMER:
			look.coat_color = ThemeTokens.NPC_CUSTOMER_COATS[palette(npc_seed)]
		NpcVisual.Role.PASSERBY:
			look.coat_color = _pick(ThemeTokens.NPC_PASSERBY_COATS, _part(npc_seed, 24, 2))
			look.long_coat = true
		NpcVisual.Role.CHASER:
			look.width = NEIGHBOUR_WIDTH
			look.skin_color = ThemeTokens.NPC_SKIN[1]
			look.hair_color = ThemeTokens.NPC_HAIR[0]
			look.coat_color = ThemeTokens.NPC_TANK_TOP
			look.shoe_color = ThemeTokens.NPC_SLIPPER
			look.tank_top = true
			look.slippers = true
			look.angry_brows = true
	_cache[key] = look
	return look


static func _pick(colors: Array[Color], index: int) -> Color:
	return colors[posmod(index, colors.size())]


## Bits of the seed from `shift` up, reduced to 0..count-1 (independent choices from one seed).
static func _part(npc_seed: int, shift: int, count: int) -> int:
	return posmod(npc_seed >> shift, count)

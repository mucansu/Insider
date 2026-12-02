class_name PuppetCostume
extends RefCounted
## NPC costume parts of the puppet (US-058; GDD §14.1, KR-017): apron, short sleeve caps, long coat, tank top, slippers, bag, hat and neck
## scarf, drawn into the puppet's PuppetMesh buffer (no extra draw command). Stateless, values only; Puppet calls these between its own
## parts with the transform already set (body parts: body transform; feet: ground transform). Colours come from the PuppetLook (the look
## builder takes them from the theme tokens). All flags off (players) = nothing drawn.

## Apron (units): top / bottom half width, top / bottom edge, neck strap top; shift toward the facing side; side-view narrowing.
const APRON_TOP_HALF := 5.0
const APRON_BOTTOM_HALF := 7.4
const APRON_TOP_Y := -16.0
const APRON_BOTTOM_Y := -1.6
const APRON_STRAP_Y := -21.0
const APRON_SHIFT := 3.0
const APRON_SIDE_NARROW := 0.45
const APRON_TIE_Y := -9.0
## Short sleeve caps (units): inset from the torso edge, height, radius.
const SLEEVE_INSET := 0.8
const SLEEVE_Y := -16.0
const SLEEVE_RADIUS := Vector2(3.6, 3.2)
## Long coat: centre and radius of the longer silhouette (units), lapel / button positions.
const COAT_CENTER := Vector2(0.0, -10.0)
const COAT_RADIUS := Vector2(10.2, 12.8)
const COAT_LAPEL_TOP := -18.0
const COAT_LAPEL_SIDE := 2.6
const COAT_LAPEL_BOTTOM := -9.5
const COAT_BUTTONS := [-7.0, -3.0]
const BUTTON_RADIUS := 0.8
## Tank top: bare shoulders (centre, radius) and straps (units).
const SHOULDER_CENTER := Vector2(0.0, -16.6)
const SHOULDER_RADIUS := Vector2(8.6, 3.1)
const STRAP_SIDE := 3.4
const STRAP_TOP := -19.8
const STRAP_BOTTOM := -14.0
const STRAP_WIDTH := 1.6
## Slippers: sole radius and bare toes (units).
const SLIPPER_RADIUS := Vector2(3.8, 2.4)
const TOES_OFFSET := Vector2(0.0, 0.7)
const TOES_RADIUS := Vector2(2.1, 1.0)
## Bag at the hip (units) and its strap.
const BAG_CENTER := Vector2(9.6, -5.0)
const BAG_RADIUS := Vector2(3.2, 3.0)
const BAG_STRAP_FROM := Vector2(-6.0, -19.0)
const BAG_STRAP_WIDTH := 1.3
## Hat (ratios of the head radius): crown, band, brim.
const HAT_CROWN := Vector2(0.78, 0.5)
const HAT_CROWN_Y := -0.66
const HAT_BAND_Y := -0.44
const HAT_BRIM := Vector2(1.3, 0.27)
const HAT_BRIM_Y := -0.36
## Neck scarf: wrap and the hanging end (units).
const NECK_CENTER := Vector2(0.0, -16.8)
const NECK_RADIUS := Vector2(8.4, 2.9)
const NECK_END := Vector2(3.0, -12.4)
const NECK_END_RADIUS := Vector2(1.9, 3.6)
## Darkening of the main colour for seams, lapels, bag strap, hat brim.
const DARKEN := 0.35


## Over the torso (body transform), before the front hands: long coat, tank top, sleeves, apron, bag. `face` = body direction.
static func body(mesh: PuppetMesh, look: PuppetLook, face: Vector2, width: float, back: bool) -> void:
	if look.long_coat:
		_long_coat(mesh, look, face, width, back)
	if look.tank_top:
		_tank_top(mesh, look, width)
	if look.short_sleeves:
		for side: float in [-1.0, 1.0]:
			mesh.ellipse(Vector2(side * (PuppetBody.BODY_RADIUS.x * width - SLEEVE_INSET), SLEEVE_Y), SLEEVE_RADIUS,
				look.coat_color.darkened(DARKEN * 0.4))
	if look.apron:
		_apron(mesh, look, face, width, back)
	if look.accessory == PuppetLook.Accessory.BAG:
		_bag(mesh, look, face, width, back)


## Feet (ground transform): slippers with bare toes instead of shoes. Returns false if the look has shoes (Puppet draws them).
static func foot(mesh: PuppetMesh, look: PuppetLook, at: Vector2) -> bool:
	if not look.slippers:
		return false
	mesh.ellipse(at, SLIPPER_RADIUS, look.shoe_color)
	mesh.ellipse(at + TOES_OFFSET, TOES_RADIUS, look.skin_color)
	return true


## Neck (body transform, after the head): neck scarf accessory (no trailing cloth: the trailing scarf is player identity).
static func neck(mesh: PuppetMesh, look: PuppetLook, face: Vector2, width: float, back: bool) -> void:
	if look.accessory != PuppetLook.Accessory.NECK_SCARF:
		return
	mesh.ellipse(NECK_CENTER, NECK_RADIUS * Vector2(width, 1.0), look.accessory_color)
	if not back:
		mesh.ellipse(NECK_END + Vector2(face.x * 2.0, 0.0), NECK_END_RADIUS, look.accessory_color.darkened(DARKEN * 0.5))


## Head (body transform, after the face): hat accessory.
static func head(mesh: PuppetMesh, look: PuppetLook) -> void:
	if look.accessory != PuppetLook.Accessory.HAT:
		return
	var c: Vector2 = PuppetBody.HEAD_CENTER
	var r: float = PuppetBody.HEAD_RADIUS
	mesh.ellipse(c + Vector2(0.0, r * HAT_BRIM_Y), HAT_BRIM * r, look.accessory_color.darkened(DARKEN))
	mesh.ellipse(c + Vector2(0.0, r * HAT_CROWN_Y), HAT_CROWN * r, look.accessory_color)
	mesh.rect(Rect2(c.x - r * HAT_CROWN.x, c.y + r * HAT_BAND_Y - 1.0, r * HAT_CROWN.x * 2.0, 1.6),
		look.accessory_color.darkened(DARKEN))


static func _apron(mesh: PuppetMesh, look: PuppetLook, face: Vector2, width: float, back: bool) -> void:
	if back:
		var tie := Vector2(0.0, APRON_TIE_Y)
		mesh.rect(Rect2(-PuppetBody.BODY_RADIUS.x * width, APRON_TIE_Y - 0.6, PuppetBody.BODY_RADIUS.x * width * 2.0, 1.2),
			look.apron_color)
		for side: float in [-1.0, 1.0]:
			mesh.ellipse(tie + Vector2(side * 1.8, 0.0), Vector2(1.8, 1.2), look.apron_color)
		return
	var narrow: float = 1.0 - absf(face.x) * APRON_SIDE_NARROW
	var shift: float = face.x * APRON_SHIFT
	var top: float = APRON_TOP_HALF * width * narrow
	var bottom: float = APRON_BOTTOM_HALF * width * narrow
	mesh.fill(PackedVector2Array([Vector2(shift - top, APRON_TOP_Y), Vector2(shift + top, APRON_TOP_Y),
		Vector2(shift + bottom, APRON_BOTTOM_Y), Vector2(shift - bottom, APRON_BOTTOM_Y)]), look.apron_color)
	for side: float in [-1.0, 1.0]:
		mesh.stroke(PackedVector2Array([Vector2(shift + side * top * 0.8, APRON_TOP_Y), Vector2(shift + side * top * 0.5,
			APRON_STRAP_Y)]), look.apron_color, 1.1)
	# Pocket seam.
	mesh.stroke(PackedVector2Array([Vector2(shift - top * 0.7, -7.0), Vector2(shift + top * 0.7, -7.0)]),
		look.apron_color.darkened(DARKEN), 0.8)


static func _long_coat(mesh: PuppetMesh, look: PuppetLook, face: Vector2, width: float, back: bool) -> void:
	mesh.ellipse(COAT_CENTER, COAT_RADIUS * Vector2(width, 1.0), look.coat_color)
	if back:
		return
	var dark: Color = look.coat_color.darkened(DARKEN)
	var x: float = face.x * 1.5
	for side: float in [-1.0, 1.0]:
		mesh.stroke(PackedVector2Array([Vector2(x + side * COAT_LAPEL_SIDE * width, COAT_LAPEL_TOP),
			Vector2(x, COAT_LAPEL_BOTTOM)]), dark, 1.0)
	for y: float in COAT_BUTTONS:
		mesh.circle(Vector2(x, y), BUTTON_RADIUS, dark)


static func _tank_top(mesh: PuppetMesh, look: PuppetLook, width: float) -> void:
	mesh.ellipse(SHOULDER_CENTER, SHOULDER_RADIUS * Vector2(width, 1.0), look.skin_color)
	for side: float in [-1.0, 1.0]:
		mesh.stroke(PackedVector2Array([Vector2(side * STRAP_SIDE * width, STRAP_TOP),
			Vector2(side * STRAP_SIDE * width * 1.1, STRAP_BOTTOM)]), look.coat_color, STRAP_WIDTH)


static func _bag(mesh: PuppetMesh, look: PuppetLook, face: Vector2, width: float, back: bool) -> void:
	var side: float = -1.0 if face.x > 0.3 else 1.0  # bag on the hip away from the walking direction
	var at := Vector2(BAG_CENTER.x * side * width, BAG_CENTER.y)
	var from := Vector2(BAG_STRAP_FROM.x * side * width * (-1.0 if back else 1.0), BAG_STRAP_FROM.y)
	mesh.stroke(PackedVector2Array([from, at]), look.accessory_color.darkened(DARKEN), BAG_STRAP_WIDTH)
	mesh.ellipse(at, BAG_RADIUS, look.accessory_color)

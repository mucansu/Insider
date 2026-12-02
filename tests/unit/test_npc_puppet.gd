extends TestCase
## US-058: NPCs drawn with the player puppet family - deterministic costume per role/seed (NpcLooks), pose from replicated state
## (NpcPose), NpcVisual puppet child (cone under, markers over), pause off screen / outside FULL, reduced motion = static pose.


func test_looks_deterministic_per_seed() -> void:
	var a: PuppetLook = NpcLooks.look_for(NpcVisual.Role.CUSTOMER, NpcLooks.seed_of("Customer3"))
	NpcLooks._cache.clear()
	var b: PuppetLook = NpcLooks.look_for(NpcVisual.Role.CUSTOMER, NpcLooks.seed_of("Customer3"))
	eq(a.coat_color, b.coat_color, "aynı ad -> aynı palet (her peer'da aynı)")
	eq(a.accessory, b.accessory)
	eq(a.width, b.width)
	eq(NpcLooks.seed_of("Customer3"), NpcLooks.seed_of("Customer3"))
	is_false(a.has_scarf, "NPC'de uzun atkı yok (oyuncu kimliği)")


func test_customer_variety_and_role_costumes() -> void:
	var palettes: Dictionary = {}
	var accessories: Dictionary = {}
	for i: int in 64:
		var s: int = NpcLooks.seed_of("Customer%d" % i)
		palettes[NpcLooks.palette(s)] = true
		accessories[NpcLooks.accessory(NpcVisual.Role.CUSTOMER, s)] = true
		var h: float = NpcLooks.height(NpcVisual.Role.CUSTOMER, s)
		is_true(h >= 0.94 and h <= 1.06, "boy küçük varyasyon: %f" % h)
	eq(palettes.size(), ThemeTokens.NPC_CUSTOMER_COATS.size(), "4 palet de çıkar")
	eq(accessories.size(), 4, "çanta/şapka/atkı/yok")
	var owner_look: PuppetLook = NpcLooks.look_for(NpcVisual.Role.OWNER, 1)
	is_true(owner_look.apron and owner_look.short_sleeves, "sahip: önlük + kısa kol")
	var chaser: PuppetLook = NpcLooks.look_for(NpcVisual.Role.CHASER, 1)
	is_true(chaser.tank_top and chaser.slippers and chaser.angry_brows, "komşu: atlet + terlik + kızgın kaş")
	is_true(NpcLooks.look_for(NpcVisual.Role.PASSERBY, 5).long_coat, "yoldan geçen: palto")


func test_owner_pose_from_state() -> void:
	eq(NpcPose.owner_pose(OwnerBrain.State.AGENDA, &"counter", 0.0, false), NpcPose.Pose.COUNTER)
	eq(NpcPose.owner_pose(OwnerBrain.State.AGENDA, &"counter", 80.0, false), NpcPose.Pose.NONE, "yürürken yürüyüş")
	eq(NpcPose.owner_pose(OwnerBrain.State.AGENDA, &"phone", 0.0, false), NpcPose.Pose.PHONE)
	eq(NpcPose.owner_pose(OwnerBrain.State.AGENDA, &"restock", 0.0, false), NpcPose.Pose.SHELF)
	eq(NpcPose.owner_pose(OwnerBrain.State.AGENDA, &"counter", 0.0, true), NpcPose.Pose.SUSPICIOUS, "dinlerken")
	eq(NpcPose.owner_pose(OwnerBrain.State.QUESTION, &"", 0.0, false), NpcPose.Pose.SUSPICIOUS)
	eq(NpcPose.owner_pose(OwnerBrain.State.SHOUT, &"", 0.0, false), NpcPose.Pose.SHOUT)
	eq(NpcPose.owner_pose(OwnerBrain.State.CHASE, &"", 160.0, false), NpcPose.Pose.CHASE)
	eq(NpcPose.owner_pose(OwnerBrain.State.HOLD, &"", 0.0, false), NpcPose.Pose.HOLD)
	eq(NpcPose.chaser_pose(ChaserBrain.State.CHASE), NpcPose.Pose.CHASE)
	eq(NpcPose.civilian_pose(CivilianBrain.State.FLEE), NpcPose.Pose.FLEE)
	eq(NpcPose.gait(NpcPose.Pose.CHASE, 0.0), PuppetRig.Gait.SPRINT, "kovalayan koşar")
	is_true(NpcPose.mouth_open(NpcPose.Pose.SHOUT) and NpcPose.angry(NpcPose.Pose.SHOUT), "bağırırken ağız açık")


func test_pose_hands() -> void:
	is_true(NpcPose.hands(NpcPose.Pose.NONE, Vector2.DOWN, Vector2.ZERO, 1.0, 0.0, false).is_empty(), "poz yok: kendi elleri")
	for hand: Vector2 in NpcPose.hands(NpcPose.Pose.SHOUT, Vector2.DOWN, Vector2.ZERO, 1.0, 0.0, false):
		is_true(hand.y < -35.0, "kollar havada: %s" % hand)
	var hold: PackedVector2Array = NpcPose.hands(NpcPose.Pose.HOLD, Vector2.DOWN, Vector2.RIGHT, 1.0, 0.0, false)
	is_true(hold[0].x > PuppetHoldPose.GRAB_REACH, "tutan el tutulana uzanır: %s" % hold[0])
	is_true(NpcPose.lean(NpcPose.Pose.SUSPICIOUS, Vector2.RIGHT, Vector2.ZERO) > 0.0, "şüphede bakış yönüne eğilir")
	var a: PackedVector2Array = NpcPose.hands(NpcPose.Pose.SHELF, Vector2.DOWN, Vector2.ZERO, 1.0, 0.0, true)
	var b: PackedVector2Array = NpcPose.hands(NpcPose.Pose.SHELF, Vector2.DOWN, Vector2.ZERO, 1.0, 0.7, true)
	eq(a, b, "azaltılmış hareket: poz statik")


func test_visual_puppet_child_and_pause() -> void:
	var holder := Node2D.new()
	holder.name = "Customer7"
	holder.position = Vector2(200.0, 200.0)
	var visual := NpcVisual.new()
	visual.name = "Visual"
	holder.add_child(visual)
	tree().root.add_child(holder)
	autofree(holder)
	visual.role = NpcVisual.Role.CUSTOMER
	for i: int in 3:
		await tree().physics_frame
	await tree().process_frame
	await tree().process_frame
	var puppet: Puppet = visual.puppet()
	if not is_true(puppet != null, "kukla çocuğu var"):
		return
	is_true(puppet.show_behind_parent, "kukla işaretlerin altında")
	is_true(visual.get_node(^"Under").get_index() < puppet.get_index(), "koni kuklanın altında")
	eq(puppet.look, NpcLooks.look_for(NpcVisual.Role.CUSTOMER, NpcLooks.seed_of("Customer7")), "rol + ad kılığı")
	is_true(visual.on_screen(), "ekranda")
	is_true(visual.is_fully_visible(), "sissiz: FULL")
	is_true(puppet.is_processing(), "ekrandaki kukla güncellenir (FULL %s, ekranda %s)" % [visual.is_fully_visible(), visual.on_screen()])
	holder.position = Vector2(100000.0, 0.0)
	await tree().process_frame
	await tree().process_frame
	is_false(visual.on_screen(), "ekran dışı")
	is_false(puppet.is_processing(), "ekran dışında kukla güncellemesi atlanır")


func test_puppet_pose_overrides_hands() -> void:
	var puppet: Puppet = (load("res://entities/player/puppet/puppet.tscn") as PackedScene).instantiate() as Puppet
	tree().root.add_child(puppet)
	autofree(puppet)
	is_true(puppet.rig().pose_hands.is_empty(), "oyuncu kuklası: poz yok")
	var hands := PackedVector2Array([Vector2(-15.0, -40.0), Vector2(15.0, -40.0)])
	puppet.set_pose(hands, 0.1, 1.0)
	eq(puppet.rig().hand_offsets(), hands, "dış poz elleri")
	puppet.set_held(true, Vector2.RIGHT)
	ne(puppet.rig().hand_offsets(), hands, "tutulan poz önceliklidir")

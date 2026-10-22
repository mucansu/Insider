extends TestCase
## US-025 settings v0: GameSettings store (apply at once + settings.cfg round trip), reduced motion single source, font scale
## through the theme, hints, settings screen reached from the main menu and the pause menu (focus return, keyboard/gamepad walk),
## no overflow at 1280x720 / 1920x1080 for every font scale.

const Fakes := preload("res://tests/unit/test_ui_fakes.gd")
const MAIN_MENU := preload("res://ui/main_menu.tscn")
const HUD_SCENE := preload("res://ui/hud.tscn")
const SETTINGS_SCENE := preload("res://ui/settings_menu.tscn")
const TMP_PATH := "user://test_us025_settings.cfg"
const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
const EPSILON := 0.5
const SETTLE_FRAMES := 3

var _viewports: Array[SubViewport] = []


func _fresh() -> void:
	GameSettings.file_path = TMP_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PATH))
	GameSettings.reset_to_defaults()


func _restore() -> void:
	# Screens go before the fakes (autofree queue_frees in-tree nodes but frees the fakes at once).
	for vp: SubViewport in _viewports:
		if is_instance_valid(vp):
			vp.free()
	_viewports.clear()
	GameSettings.reset_to_defaults()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PATH))
	GameSettings.file_path = Fakes.TEST_GAME_SETTINGS_PATH


# --- AC1: store ---

func test_values_apply_at_once_and_come_back_after_restart() -> void:
	_fresh()
	var buses: Array[StringName] = GameSettings.audio_buses()
	is_true(buses.has(&"Master") and buses.has(&"Music") and buses.has(&"SFX") and buses.has(&"Ambience"),
		"default_bus_layout'taki dört kanal sunulur: %s" % [buses])
	GameSettings.set_value(GameSettings.audio_key(&"Music"), 0.5)
	near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music")), linear_to_db(0.5), 0.01, "ses anında uygulanır")
	GameSettings.set_value(GameSettings.audio_key(&"SFX"), 0.0)
	is_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX")), "0 = sessiz")
	GameSettings.set_value(GameSettings.KEY_MAX_FPS, 60)
	eq(Engine.max_fps, 60, "FPS sınırı anında")
	GameSettings.set_value(GameSettings.KEY_FONT_SCALE, 1.25)
	near(ThemeTokens.font_scale(), 1.25, 0.001, "yazı ölçeği temaya geçer")
	GameSettings.set_value(GameSettings.KEY_REDUCE_MOTION, true)
	GameSettings.set_value(GameSettings.KEY_HINTS, false)
	GameSettings.set_value(GameSettings.KEY_VSYNC, false)
	GameSettings.set_value(GameSettings.KEY_WINDOW_MODE, GameSettings.FULLSCREEN)
	is_true(FileAccess.file_exists(TMP_PATH), "her değişiklik dosyaya yazılır")
	# "Restart": memory back to defaults (and applied), then the file is read.
	GameSettings.reset_to_defaults()
	is_false(GameSettings.reduced_motion())
	eq(Engine.max_fps, 0)
	GameSettings.load_and_apply()
	near(GameSettings.bus_volume(&"Music"), 0.5, 0.001)
	near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music")), linear_to_db(0.5), 0.01, "açılışta uygulanır")
	is_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX")))
	eq(Engine.max_fps, 60)
	near(ThemeTokens.font_scale(), 1.25, 0.001)
	is_true(GameSettings.reduced_motion())
	is_false(GameSettings.hints_enabled())
	is_false(bool(GameSettings.get_value(GameSettings.KEY_VSYNC)))
	eq(int(GameSettings.get_value(GameSettings.KEY_WINDOW_MODE)), GameSettings.FULLSCREEN)
	_restore()


func test_bad_file_and_bad_values_fall_back() -> void:
	_fresh()
	var file: FileAccess = FileAccess.open(TMP_PATH, FileAccess.WRITE)
	file.store_string("[access]\nfont_scale=1.3\nreduce_motion=\"yes\"\n[display]\nmax_fps=77\n[audio]\nMusic=4.0\n")
	file.close()
	GameSettings.load_and_apply()
	near(GameSettings.font_scale(), 1.25, 0.001, "ölçek en yakın seviyeye")
	is_false(GameSettings.reduced_motion(), "yanlış tür yok sayılır")
	eq(int(GameSettings.get_value(GameSettings.KEY_MAX_FPS)), 0, "listede olmayan FPS sınırsız")
	near(GameSettings.bus_volume(&"Music"), 1.0, 0.001, "ses 0..1'e kırpılır")
	file = FileAccess.open(TMP_PATH, FileAccess.WRITE)
	file.store_string("bozuk [[[")
	file.close()
	GameSettings.load_and_apply()
	eq(GameSettings.get_value(GameSettings.KEY_HINTS), true, "bozuk dosya: varsayılanlar")
	_restore()


func test_main_skips_user_settings_under_automation_and_tools() -> void:
	const MainScript := preload("res://main.gd")
	is_true(MainScript.user_settings_allowed(false, false), "normal açılış")
	is_false(MainScript.user_settings_allowed(true, false), "otomasyon (--dump/--quit-after) deterministik")
	is_false(MainScript.user_settings_allowed(false, true), "test koşucusu")


## IS-075 "Low graphics": applied at once through FogLayer.set_lite and kept in settings.cfg; a stored value wins over --low-gfx,
## without one the flag state stays and is not written to the file.
func test_low_gfx_setting_and_flag_priority() -> void:
	_fresh()
	const MainScript := preload("res://main.gd")
	GameSettings.set_value(GameSettings.KEY_LOW_GFX, true)
	is_true(FogLayer.lite_enabled(), "ayar sisi anında hafifletir")
	GameSettings.reset_to_defaults()
	is_false(FogLayer.lite_enabled())
	GameSettings.load_and_apply()
	is_true(FogLayer.lite_enabled(), "kayıtlı değer açılışta geri gelir")
	# Stored false beats the flag (main applies the flag first, then the settings).
	GameSettings.set_value(GameSettings.KEY_LOW_GFX, false)
	GameSettings.reset_to_defaults()
	MainScript.apply_low_gfx(true)
	GameSettings.load_and_apply()
	is_false(FogLayer.lite_enabled(), "dosyadaki değer bayrağı yener")
	# No stored value: the flag stays, and saving another setting does not persist it.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PATH))
	GameSettings.reset_to_defaults()
	MainScript.apply_low_gfx(true)
	GameSettings.load_and_apply()
	is_true(FogLayer.lite_enabled(), "değer yoksa --low-gfx geçerli")
	is_true(GameSettings.low_gfx(), "ekran bayrağın durumunu gösterir")
	GameSettings.set_value(GameSettings.audio_key(&"Master"), 0.5)
	var cfg := ConfigFile.new()
	cfg.load(TMP_PATH)
	is_false(cfg.has_section_key("display", "low_gfx"), "bayrak durumu dosyaya yazılmaz")
	# The screen toggle drives it too.
	var menu: SettingsMenu = SETTINGS_SCENE.instantiate() as SettingsMenu
	tree().root.add_child(menu)
	autofree(menu)
	menu.open()
	is_true(menu.low_gfx_check().button_pressed)
	menu.low_gfx_check().button_pressed = false
	is_false(FogLayer.lite_enabled(), "ekran düğmesi")
	cfg.load(TMP_PATH)
	eq(cfg.get_value("display", "low_gfx", null), false, "oyuncu seçimi kaydedilir")
	_restore()
	is_false(FogLayer.lite_enabled(), "test sonunda tam sis")


# --- AC2: reduced motion single source ---

func test_reduced_motion_single_source_drives_consumers() -> void:
	_fresh()
	var fog: FogLayer = autofree(FogLayer.new()) as FogLayer
	var ladder: AlertLadder = autofree(AlertLadder.new()) as AlertLadder
	var badge: ExposureBadge = autofree(ExposureBadge.new()) as ExposureBadge
	var marker: EscapeMarker = autofree(EscapeMarker.new()) as EscapeMarker
	var ring: NoiseRing = autofree(NoiseRing.new()) as NoiseRing
	ring.radius = 120.0
	is_false(Puppet.is_reduced_motion() or fog.reduce_motion or ladder.reduce_motion or badge.reduce_motion
		or marker.is_motion_reduced(), "varsayılan kapalı")
	ne(ring.current_radius(), 120.0, "kapalıyken halka büyür")
	GameSettings.set_value(GameSettings.KEY_REDUCE_MOTION, true)
	is_true(Puppet.is_reduced_motion(), "kukla (+ NPC görseli/görüş kapısı, çanta) aynı kaynaktan")
	is_true(fog.reduce_motion, "sis")
	is_true(ladder.reduce_motion, "uyarı merdiveni")
	is_true(badge.reduce_motion, "görünürlük rozeti")
	is_true(marker.is_motion_reduced(), "kaçış işareti")
	eq(ring.current_radius(), 120.0, "halka büyümeden tam yarıçap")
	eq(marker.current_fill_alpha(), EscapeMarker.FILL_ALPHA, "kaçış işareti nabızsız")
	# Old Puppet API writes the same source (no save).
	Puppet.set_reduced_motion(false)
	is_false(GameSettings.reduced_motion())
	is_false(fog.reduce_motion)
	_restore()


# --- AC4: font scale through the theme; hints ---

func test_font_scale_rethemes_open_screens() -> void:
	_fresh()
	var menu: SettingsMenu = SETTINGS_SCENE.instantiate() as SettingsMenu
	tree().root.add_child(menu)
	autofree(menu)
	var base: Theme = load("res://ui/theme/noir.tres") as Theme
	eq(menu.theme, base, "%100: üretilmiş tema aynen")
	GameSettings.set_value(GameSettings.KEY_FONT_SCALE, 1.25)
	eq(menu.theme.default_font_size, roundi(base.default_font_size * 1.25), "açık ekran yeniden temalanır")
	eq(menu.theme.get_font_size(&"font_size", &"HeadingLabel"),
		roundi(base.get_font_size(&"font_size", &"HeadingLabel") * 1.25), "tür boyutları da ölçeklenir")
	eq(menu.theme.get_color(&"font_color", &"Label"), base.get_color(&"font_color", &"Label"), "renkler aynı")
	is_true(ThemeTokens.theme() == menu.theme, "önbellekten aynı kopya")
	GameSettings.set_value(GameSettings.KEY_FONT_SCALE, 1.0)
	eq(menu.theme, base, "%100'e dönünce temel tema")
	_restore()


func test_hints_off_hide_pause_note_and_prep_reminder() -> void:
	_fresh()
	var pair: Array = Fakes.make_pair(self)
	GameSettings.file_path = TMP_PATH
	var net: Object = pair[0]
	var game: Object = pair[1]
	net.set(&"hosting", true)
	var vp: SubViewport = _viewport(Vector2i(1280, 720))
	var hud: Hud = HUD_SCENE.instantiate() as Hud
	hud.net = net
	hud.game = game
	hud.menu_override = func(_key: StringName) -> void: pass
	hud.warning_override = func(_k: String) -> void: pass
	vp.add_child(hud)
	await _settle()
	GameSettings.set_value(GameSettings.KEY_HINTS, false)
	hud.toggle_pause()
	is_false((hud.get_node("%PauseMenu").get_node("%Note") as Control).visible, "ipuçları kapalı: duraklat notu gizli")
	hud.toggle_pause()
	game.set(&"prep_s", Hud.PREP_REMINDER_S + 1.0)
	hud.advance(0.01)
	eq((hud.get_node("Root/Frame/TopCenter/Toasts") as Node).get_child_count(), 0, "hazırlık hatırlatması gösterilmez")
	GameSettings.set_value(GameSettings.KEY_HINTS, true)
	game.set(&"prep_s", Hud.PREP_REMINDER_S * 2.0 + 1.0)
	hud.advance(0.01)
	eq((hud.get_node("Root/Frame/TopCenter/Toasts") as Node).get_child_count(), 1, "açılınca sonraki hatırlatma gelir")
	hud.toggle_pause()
	is_true((hud.get_node("%PauseMenu").get_node("%Note") as Control).visible, "not yeniden görünür")
	_restore()


# --- settings screen controls ---

func test_screen_controls_write_settings() -> void:
	_fresh()
	var menu: SettingsMenu = SETTINGS_SCENE.instantiate() as SettingsMenu
	tree().root.add_child(menu)
	autofree(menu)
	menu.open()
	is_true(menu.is_open())
	eq(menu.get_viewport().gui_get_focus_owner(), menu.focus_controls()[0], "açılışta odak ilk denetimde")
	menu.volume_slider(&"Master").value = 40.0
	near(GameSettings.bus_volume(&"Master"), 0.4, 0.001, "kaydırıcı ana sese")
	menu.motion_check().button_pressed = true
	is_true(GameSettings.reduced_motion(), "hareket azaltma düğmesi")
	menu.hints_check().button_pressed = false
	is_false(GameSettings.hints_enabled(), "ipuçları düğmesi")
	menu.vsync_check().button_pressed = false
	is_false(bool(GameSettings.get_value(GameSettings.KEY_VSYNC)), "VSync düğmesi")
	menu.font_option().select(1)
	menu.font_option().item_selected.emit(1)
	near(GameSettings.font_scale(), 1.25, 0.001, "yazı ölçeği seçimi")
	menu.fps_option().select(1)
	menu.fps_option().item_selected.emit(1)
	eq(Engine.max_fps, GameSettings.FPS_CHOICES[1], "FPS seçimi")
	menu.window_option().select(1)
	menu.window_option().item_selected.emit(1)
	eq(int(GameSettings.get_value(GameSettings.KEY_WINDOW_MODE)), GameSettings.FULLSCREEN, "pencere kipi")
	# Reopen after a reload: controls show the stored values.
	GameSettings.reset_to_defaults()
	GameSettings.load_and_apply()
	menu.close()
	menu.open()
	near(menu.volume_slider(&"Master").value, 40.0, 0.01)
	is_true(menu.motion_check().button_pressed)
	eq(menu.font_option().selected, 1)
	eq(menu.font_option().text, tr(&"SETTINGS_PERCENT") % 125, "sayısal seçenek metni")
	_restore()


# --- AC3: access from the main menu and the pause menu; focus return; keyboard/gamepad walk ---

func test_open_from_main_menu_and_focus_returns() -> void:
	_fresh()
	var pair: Array = Fakes.make_pair(self)
	GameSettings.file_path = TMP_PATH
	var vp: SubViewport = _viewport(Vector2i(1280, 720))
	var menu: MainMenu = MAIN_MENU.instantiate() as MainMenu
	menu.net = pair[0]
	menu.game = pair[1]
	vp.add_child(menu)
	await _settle()
	var button: Button = menu.get_node("%SettingsButton") as Button
	var settings: SettingsMenu = menu.get_node("%Settings") as SettingsMenu
	is_true(UiSfx.is_wired(button), "Ayarlar düğmesi ses bağlı")
	is_true(UiSfx.is_wired(settings.get_node("%BackButton") as BaseButton), "ayar ekranı düğmeleri ses bağlı")
	button.grab_focus()
	_press_a(vp)
	is_true(settings.is_open(), "gamepad A ile açılır")
	_walk(vp, settings, "ana menü")
	vp.push_input(_joy(JOY_BUTTON_B))
	is_false(settings.is_open(), "gamepad B kapatır")
	eq(vp.gui_get_focus_owner(), button, "odak Ayarlar düğmesine döner")
	button.pressed.emit()
	(settings.get_node("%BackButton") as Button).pressed.emit()
	is_false(settings.is_open(), "Geri kapatır")
	eq(vp.gui_get_focus_owner(), button)
	_restore()


func test_open_from_pause_menu_and_focus_returns() -> void:
	_fresh()
	var pair: Array = Fakes.make_pair(self)
	GameSettings.file_path = TMP_PATH
	var vp: SubViewport = _viewport(Vector2i(1280, 720))
	var hud: Hud = HUD_SCENE.instantiate() as Hud
	hud.net = pair[0]
	hud.game = pair[1]
	hud.menu_override = func(_key: StringName) -> void: pass
	hud.warning_override = func(_k: String) -> void: pass
	vp.add_child(hud)
	await _settle()
	vp.push_input(_esc())
	is_true(hud.is_pause_open())
	vp.push_input(_joy(JOY_BUTTON_DPAD_DOWN))
	var button: Button = hud.get_node("%PauseMenu").get_node("%SettingsButton") as Button
	eq(vp.gui_get_focus_owner(), button, "Devam'ın altında Ayarlar")
	_press_a(vp)
	var settings: SettingsMenu = (hud.get_node("%PauseMenu") as PauseMenu).settings()
	is_true(settings.is_open(), "duraklat menüsünden açılır")
	is_true(UiInput.is_gameplay_input_blocked(), "oyun girdisi engelli kalır")
	_walk(vp, settings, "duraklat")
	vp.push_input(_esc())
	is_false(settings.is_open(), "Esc önce ayarları kapatır")
	is_true(hud.is_pause_open(), "duraklat menüsü açık kalır")
	eq(vp.gui_get_focus_owner(), button, "odak Ayarlar düğmesine döner")
	vp.push_input(_esc())
	is_false(hud.is_pause_open(), "ikinci Esc duraklatı kapatır")
	_restore()


# --- AC4: layout ---

func test_settings_fit_every_font_scale() -> void:
	_fresh()
	var previous_locale: String = TranslationServer.get_locale()
	for scale: float in GameSettings.FONT_SCALES:
		GameSettings.set_value(GameSettings.KEY_FONT_SCALE, scale, false)
		for locale: String in ["tr", "en"]:
			TranslationServer.set_locale(locale)
			for size: Vector2i in SIZES:
				var label: String = "%d%%/%s/%dx%d" % [roundi(scale * 100.0), locale, size.x, size.y]
				var pair: Array = Fakes.make_pair(self, true, true, true)
				GameSettings.file_path = TMP_PATH
				var vp: SubViewport = _viewport(size)
				var menu: MainMenu = MAIN_MENU.instantiate() as MainMenu
				menu.net = pair[0]
				menu.game = pair[1]
				# Worst case like test_ui_layout: longest invite address list + an error line.
				(menu.get_node("%HostInvite") as InvitePanel).addresses_provider = func() -> PackedStringArray:
					return PackedStringArray(["192.168.100.100", "172.31.255.255", "10.100.100.100", "192.168.200.200"])
				MainMenu.pending_error = &"MENU_ERROR_CONNECTION_FAILED"
				vp.add_child(menu)
				var from_menu: SettingsMenu = menu.get_node("%Settings") as SettingsMenu
				from_menu.open()
				await _settle()
				_check_fits(from_menu, size, "ana menü " + label)
				var column: Control = menu.get_node("Center/Column") as Control
				is_true(Rect2(Vector2.ZERO, Vector2(size)).grow(EPSILON).encloses(column.get_global_rect()),
					"ana menü formu taşmaz %s %s" % [label, column.get_global_rect()])
				var hud: Hud = HUD_SCENE.instantiate() as Hud
				hud.net = pair[0]
				hud.game = pair[1]
				hud.menu_override = func(_key: StringName) -> void: pass
				hud.warning_override = func(_k: String) -> void: pass
				menu.queue_free()
				vp.add_child(hud)
				hud.toggle_pause()
				await _settle()
				var pause: PauseMenu = hud.get_node("%PauseMenu") as PauseMenu
				_check_pause_fits(pause, size, "istemci " + label)
				pause.close()
				(pair[0] as Object).set(&"hosting", true)
				pause.net = pair[0]
				(pause.get_node("%Invite") as InvitePanel).addresses_provider = func() -> PackedStringArray:
					return PackedStringArray(["192.168.100.100", "172.31.255.255", "10.100.100.100", "192.168.200.200",
						"10.200.200.200", "172.16.100.100"])
				pause.open()
				await _settle()
				_check_pause_fits(pause, size, "host davet " + label)
				pause.open_settings()
				await _settle()
				_check_fits(pause.settings(), size, "duraklat " + label)
				vp.free()  # in-tree nodes would outlive the fakes (queue_free) and tick on freed objects
	TranslationServer.set_locale(previous_locale)
	_restore()


## Dense screens cap the scale (main menu / pause card / heist end 100%, HUD 125%); the settings overlay takes it fully;
## the capped HUD does not overflow 1280x720 at the largest scale.
func test_dense_screens_cap_font_scale() -> void:
	_fresh()
	GameSettings.set_value(GameSettings.KEY_FONT_SCALE, 1.25, false)
	var base: Theme = load("res://ui/theme/noir.tres") as Theme
	var pair: Array = Fakes.make_pair(self)
	GameSettings.file_path = TMP_PATH
	var vp: SubViewport = _viewport(Vector2i(1280, 720))
	var hud: Hud = HUD_SCENE.instantiate() as Hud
	hud.net = pair[0]
	hud.game = pair[1]
	hud.menu_override = func(_key: StringName) -> void: pass
	hud.warning_override = func(_k: String) -> void: pass
	vp.add_child(hud)
	await _settle()
	var root: Control = hud.get_node("Root") as Control
	var pause: PauseMenu = hud.get_node("%PauseMenu") as PauseMenu
	eq(root.theme.default_font_size, roundi(base.default_font_size * Hud.MAX_FONT_SCALE), "HUD %125'te kalır")
	pause.open()
	eq(pause.theme.default_font_size, roundi(base.default_font_size * 1.25), "istemci duraklat kartı %125")
	pause.close()
	(pair[0] as Object).set(&"hosting", true)
	pause.net = pair[0]
	pause.open()
	eq(pause.theme, base, "host davet kartı açıkken %100")
	pause.close()
	eq((hud.get_node("%HeistEnd") as Control).theme, base, "iş sonu %100")
	eq(pause.settings().theme.default_font_size, roundi(base.default_font_size * 1.25), "ayar ekranı %125")
	eq(pause.settings().theme.get_font_size(&"font_size", &"TitleLabel"), base.get_font_size(&"font_size", &"TitleLabel"),
		"başlık yazısı ölçeklenmez")
	var bounds := Rect2(Vector2.ZERO, Vector2(1280.0, 720.0)).grow(EPSILON)
	var problems: PackedStringArray = []
	for c: Control in _visible_controls(root):
		if not bounds.encloses(c.get_global_rect()):
			problems.append("%s %s" % [root.get_path_to(c), c.get_global_rect()])
	is_true(problems.is_empty(), "HUD %%125 ayarında taşmaz: %s" % "; ".join(problems.slice(0, 4)))
	var menu: MainMenu = MAIN_MENU.instantiate() as MainMenu
	menu.net = pair[0]
	menu.game = pair[1]
	vp.add_child(menu)
	await _settle()
	eq(menu.theme, base, "ana menü formu %100")
	_restore()


# --- helpers ---

func _check_pause_fits(pause: PauseMenu, size: Vector2i, label: String) -> void:
	var card: Control = pause.get_node("Center/Card") as Control
	is_true(Rect2(Vector2.ZERO, Vector2(size)).grow(EPSILON).encloses(card.get_global_rect()),
		"duraklat kartı taşmaz %s %s" % [label, card.get_global_rect()])


## The card is inside the viewport; every visible row control stays inside the scroll area horizontally and is not squeezed;
## the scroll area itself is inside the viewport (rows below scroll into view).
func _check_fits(settings: SettingsMenu, size: Vector2i, label: String) -> void:
	var bounds := Rect2(Vector2.ZERO, Vector2(size)).grow(EPSILON)
	var card: Control = settings.get_node("%Card") as Control
	var scroll: Control = settings.get_node("%Scroll") as Control
	var problems: PackedStringArray = []
	if not bounds.encloses(card.get_global_rect()):
		problems.append("kart taşıyor %s" % card.get_global_rect())
	var area: Rect2 = scroll.get_global_rect()
	for c: Control in _visible_controls(settings.get_node("%Rows")):
		var r: Rect2 = c.get_global_rect()
		if r.position.x < area.position.x - EPSILON or r.end.x > area.end.x + EPSILON:
			problems.append("yatay taşma %s %s" % [c.name, r])
		var min_size: Vector2 = c.get_combined_minimum_size()
		if c.size.x + EPSILON < min_size.x or c.size.y + EPSILON < min_size.y:
			problems.append("sıkışma %s %s < %s" % [c.name, c.size, min_size])
	is_true(area.size.y > 100.0, "%s: kaydırma alanı çok kısa %s" % [label, area])
	is_true(problems.is_empty(), "%s: %s" % [label, "; ".join(problems.slice(0, 4))])


static func _visible_controls(root: Node) -> Array[Control]:
	var out: Array[Control] = []
	if root is Control and (root as Control).is_visible_in_tree():
		out.append(root as Control)
	for child: Node in root.get_children():
		if child is CanvasItem and not (child as CanvasItem).visible:
			continue
		out.append_array(_visible_controls(child))
	return out


## Down on the d-pad visits every control in order and wraps to the first; Tab does the same.
func _walk(vp: Viewport, settings: SettingsMenu, label: String) -> void:
	var order: Array[Control] = settings.focus_controls()
	eq(vp.gui_get_focus_owner(), order[0], "%s: odak ilk denetimde" % label)
	is_true(order.size() >= 9, "%s: 4 ses + 3 görüntü + 3 erişilebilirlik + Geri: %d" % [label, order.size()])
	for i: int in order.size():
		vp.push_input(_joy(JOY_BUTTON_DPAD_DOWN))
		if not eq(vp.gui_get_focus_owner(), order[(i + 1) % order.size()], "%s: gamepad aşağı %d" % [label, i]):
			return
	for i: int in order.size():
		var tab := InputEventKey.new()
		tab.keycode = KEY_TAB
		tab.physical_keycode = KEY_TAB
		tab.pressed = true
		vp.push_input(tab)
		if not eq(vp.gui_get_focus_owner(), order[(i + 1) % order.size()], "%s: Tab %d" % [label, i]):
			return


func _joy(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	return e


func _esc() -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.physical_keycode = KEY_ESCAPE
	e.pressed = true
	return e


func _viewport(size: Vector2i) -> SubViewport:
	var vp: SubViewport = autofree(SubViewport.new()) as SubViewport
	vp.size = size
	tree().root.add_child(vp)
	_viewports.append(vp)
	return vp


func _settle() -> void:
	for i: int in SETTLE_FRAMES:
		await tree().process_frame


## Gamepad A press + release (a Button fires on release).
func _press_a(vp: Viewport) -> void:
	var e: InputEventJoypadButton = _joy(JOY_BUTTON_A)
	vp.push_input(e)
	e = e.duplicate() as InputEventJoypadButton
	e.pressed = false
	vp.push_input(e)

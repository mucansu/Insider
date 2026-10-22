extends TestCase
## IS-075: lite vision-fog shader (`fog_layer_lite.gdshader`: no screen read, no saturation drop), `--low-gfx` flag (Args),
## runtime switch `FogLayer.set_lite(on)` (single source; settings wire to it), dump `render.fog_shader`, and the US-011a AC10
## contrast rule for the lite look (three tones, wall line, crew scarves, ghost silhouette >= 3:1).

const ArgsScript := preload("res://autoload/args.gd")
const FogTest := preload("res://tests/unit/test_fog_layer.gd")
const MainScript := preload("res://main.gd")
const STORE := "res://levels/store_a.tscn"
const LITE_PATH := "res://levels/fog/fog_layer_lite.gdshader"


func _store() -> Level:
	var level: Level = (load(STORE) as PackedScene).instantiate() as Level
	tree().root.add_child(level)
	autofree(level)
	await tree().physics_frame
	return level


func _fog(level: Level) -> FogLayer:
	var me := Node2D.new()
	level.add_child(me)
	me.global_position = level.to_global(VisionGrid.cell_center(Vector2i(6, 15)))
	return level.attach_fog(me)


static func _material(fog: FogLayer) -> ShaderMaterial:
	return (fog.get_node("Shade") as CanvasItem).material as ShaderMaterial


func test_low_gfx_flag_parses() -> void:
	var a: ArgsScript = autofree(ArgsScript.new()) as ArgsScript
	a.parse(PackedStringArray([]))
	is_false(a.low_gfx, "varsayılan: full")
	a.parse(PackedStringArray(["--host", "--low-gfx", "--port=9000"]))
	is_true(a.low_gfx)
	is_true(a.want_host)
	eq(a.port, 9000)
	eq(a.unknown.size(), 0, "tanınan argüman unknown'a girmez")
	a.parse(PackedStringArray(["--host"]))
	is_false(a.low_gfx, "parse önceki değeri sıfırlar")


## AC1: --low-gfx -> lite at build (main.gd apply_low_gfx); without it full; runtime switch on a live layer (and later ones)
## without rebuilding.
func test_flag_selects_shader_and_runtime_switch() -> void:
	var saved: bool = FogLayer.lite_enabled()
	FogLayer.set_lite(false)
	MainScript.apply_low_gfx(false)
	var level: Level = await _store()
	var fog: FogLayer = _fog(level)
	is_false(fog.is_lite(), "bayraksız full")
	eq(FogLayer.shader_name(), "full")
	eq(_material(fog).shader, FogLayer.SHADER)
	level.queue_free()
	await tree().process_frame
	MainScript.apply_low_gfx(true)
	level = await _store()
	fog = _fog(level)
	is_true(fog.is_lite(), "--low-gfx ile lite")
	eq(FogLayer.shader_name(), "lite")
	eq(_material(fog).shader, FogLayer.SHADER_LITE)
	# Runtime: switch to full and back; uniforms (tones, data textures, blend) survive the swap.
	var mat: ShaderMaterial = _material(fog)
	var data: Variant = mat.get_shader_parameter(&"next_data")
	is_true(data is Texture2D, "veri dokusu var")
	FogLayer.set_lite(false)
	is_false(fog.is_lite(), "çalışma anında full")
	eq(FogLayer.shader_name(), "full")
	eq(mat.get_shader_parameter(&"next_data"), data, "veri dokusu korunur")
	eq(mat.get_shader_parameter(&"unknown_color"), ThemeTokens.GAMEPLAY_FOG_UNKNOWN)
	eq(mat.get_shader_parameter(&"memory_saturation"), ThemeTokens.GAMEPLAY_FOG_MEMORY_SATURATION)
	near(float(mat.get_shader_parameter(&"blend_t")), fog.blend_t(), 0.0001)
	FogLayer.set_lite(true)
	is_true(fog.is_lite(), "çalışma anında lite")
	eq(mat.get_shader_parameter(&"memory_color"), ThemeTokens.GAMEPLAY_FOG_MEMORY)
	eq(mat.get_shader_parameter(&"prev_data") != null, true)
	# Later layers follow the runtime choice; no flag does not reset it.
	MainScript.apply_low_gfx(false)
	var level2: Level = await _store()
	is_true(_fog(level2).is_lite(), "sonraki katman da lite (tek kaynak)")
	FogLayer.set_lite(saved)


## Lite shader: no screen read (the point of IS-075), no hard-coded colour, same uniforms the layer feeds.
func test_lite_shader_has_no_screen_read() -> void:
	var text: String = FileAccess.get_file_as_string(LITE_PATH)
	is_false(text.is_empty(), LITE_PATH)
	is_false(text.contains("hint_screen_texture"), "ekran okuması yok")
	is_false(text.contains("SCREEN_UV"), "ekran UV yok")
	is_false(text.contains("saturation"), "doygunluk yok")
	var literal := RegEx.create_from_string(
		"Color\\s*\\(\\s*[\"'0-9.]|Color\\.[A-Z]|#[0-9a-fA-F]{6}\\b|source_color|hint_color|vec[34]\\s*\\(\\s*[0-9.]+\\s*,")
	var hit: RegExMatch = literal.search(text)
	is_true(hit == null, "sabit renk '%s'" % (hit.get_string() if hit else ""))
	var full: String = FileAccess.get_file_as_string("res://levels/fog/fog_layer.gdshader")
	for uniform: String in ["prev_data", "next_data", "blend_t", "grid_size", "unknown_color", "memory_color",
			"peripheral_color", "hatch_color", "view_origin", "view_radius", "soft_edge_px", "edge_px"]:
		is_true(text.contains("uniform") and text.contains(" " + uniform), "lite uniform " + uniform)
		is_true(full.contains(" " + uniform), "full uniform " + uniform)


## Lite tone = alpha blend of the fog colour over the content, no desaturation (saturation 1.0).
static func lite_fogged(under: Color, fog: Color) -> Color:
	return FogTest.fogged(under, fog, 1.0)


## AC2 (US-011a AC10 lite variant): wall line + crew scarves >= 3:1 on lite peripheral, memory and unknown tones (directional mode: four tones); unknown is a flat tone
## (no content leak); visible > memory > unknown in brightness; the ghost silhouette (MUTED, above the fog) stays >= 3:1 on
## the lite memory/unknown tones too.
func test_contrast_on_lite_fog_tones() -> void:
	var tone: Tone = ThemeTokens.tone()
	var grounds: Array[Color] = [tone.level_floor_color, tone.level_backroom_color, tone.level_sidewalk_color,
		tone.level_street_color, tone.level_shelf_color, tone.level_counter_color, tone.level_wall_color]
	var flat: Color = lite_fogged(grounds[0], ThemeTokens.GAMEPLAY_FOG_UNKNOWN)
	var worst := 99.0
	for ground: Color in grounds:
		var memory: Color = lite_fogged(ground, ThemeTokens.GAMEPLAY_FOG_MEMORY)
		var unknown: Color = lite_fogged(ground, ThemeTokens.GAMEPLAY_FOG_UNKNOWN)
		var peripheral: Color = lite_fogged(ground, ThemeTokens.GAMEPLAY_FOG_PERIPHERAL)
		near(Vector3(unknown.r, unknown.g, unknown.b), Vector3(flat.r, flat.g, flat.b), 0.0001,
			"bilinmeyen düz ton, zemin %s sızmaz" % ground.to_html(false))
		for fog_tone: Array in [["çevresel", peripheral], ["hafıza", memory], ["bilinmeyen", unknown]]:
			var under: Color = fog_tone[1]
			var on_peripheral: bool = fog_tone[0] == "çevresel"
			# The sketch line is masked to unknown + memory tiles (fog_outline.gdshader), so it is not checked on peripheral.
			if not on_peripheral:
				var ratio: float = FogTest.contrast(tone.level_wall_edge_color, under)
				worst = minf(worst, ratio)
				is_true(ratio >= 3.0, "duvar çizgisi / %s(%s) %.2f" % [fog_tone[0], ground.to_html(false), ratio])
			for scarf: Color in ThemeTokens.PLAYER_COLORS:
				var r: float = FogTest.contrast(scarf, under)
				worst = minf(worst, r)
				is_true(r >= 3.0, "atkı %s / %s(%s) %.2f" % [scarf.to_html(false), fog_tone[0], ground.to_html(false), r])
			# Silhouette/ghost stands on walkable ground: never on a wall tile (full shader gives the same ~2.9 there).
			if ground == tone.level_wall_color:
				continue
			var ghost: float = FogTest.contrast(tone.muted_color, under)
			worst = minf(worst, ghost)
			is_true(ghost >= 3.0, "hayalet / %s(%s) %.2f" % [fog_tone[0], ground.to_html(false), ghost])
	var floor_visible: Color = tone.level_floor_color
	var floor_peripheral: Color = lite_fogged(floor_visible, ThemeTokens.GAMEPLAY_FOG_PERIPHERAL)
	var floor_memory: Color = lite_fogged(floor_visible, ThemeTokens.GAMEPLAY_FOG_MEMORY)
	is_true(luminance(floor_visible) > luminance(floor_peripheral) and luminance(floor_peripheral) > luminance(floor_memory)
		and luminance(floor_memory) > luminance(flat), "görünen > çevresel > hafıza > bilinmeyen")
	print("    lite en düşük kontrast: %.2f" % worst)
	# Reference: the full shader gives the same wall-tile silhouette value on peripheral (not a lite regression).
	var full_wall: Color = FogTest.fogged(tone.level_wall_color, ThemeTokens.GAMEPLAY_FOG_PERIPHERAL,
		ThemeTokens.GAMEPLAY_FOG_PERIPHERAL_SATURATION)
	print("    duvar karosu çevresel, MUTED: full %.2f / lite %.2f" % [FogTest.contrast(tone.muted_color, full_wall),
		FogTest.contrast(tone.muted_color, lite_fogged(tone.level_wall_color, ThemeTokens.GAMEPLAY_FOG_PERIPHERAL))])


## AC3: the dump "render" section names the fog shader.
func test_render_dump_has_fog_shader() -> void:
	var probe := autofree(PerfProbe.new()) as PerfProbe
	FogLayer.set_lite(true)
	eq(probe.report().get("fog_shader"), "lite")
	FogLayer.set_lite(false)
	eq(probe.report().get("fog_shader"), "full")
	has(probe.report(), "frame_ms", "kare ms aynı bölümde")


static func luminance(c: Color) -> float:
	return FogTest.luminance(c)

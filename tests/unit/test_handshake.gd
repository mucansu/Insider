extends TestCase
## US-027 handshake reasons (Game, S3 addendum) and build identity (BuildInfo, Args test flags). The far end is a fake peer in its
## own SceneMultiplayer branch (/root/<name>), as in test_game.gd::test_leave_during_handshake_cleans_up; the real Game is the
## other side. Multi-process proof: tests/net/version_mismatch.json.

const LEVEL := "res://tests/fixtures/empty_level.tscn"
const MISSING_LEVEL := "res://tests/fixtures/does_not_exist_us027.tscn"
const WAIT_MS := 4000


## The far end of a handshake in its own multiplayer branch. Host mode sends `hello` on authenticating; client mode replies
## with `reply` to the first message. Every received auth message is kept in `got`.
class FakePeer extends Node:
	var api: SceneMultiplayer = SceneMultiplayer.new()
	var enet: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var hello: Dictionary = {}
	var reply: Dictionary = {}
	var got: Array[Dictionary] = []
	var disconnected: bool = false

	func start(tree: SceneTree, as_host: bool, port: int) -> Error:
		tree.root.add_child(self)
		tree.set_multiplayer(api, get_path())
		api.auth_callback = _on_auth
		api.peer_authenticating.connect(_on_authenticating)
		api.server_disconnected.connect(_on_server_disconnected)
		var err: Error = enet.create_server(port, 4) if as_host else enet.create_client("127.0.0.1", port)
		if err == OK:
			api.multiplayer_peer = enet
		return err

	func _on_authenticating(peer_id: int) -> void:
		if not hello.is_empty():
			api.send_auth(peer_id, var_to_bytes(hello))

	func _on_auth(peer_id: int, data: PackedByteArray) -> void:
		var msg: Variant = bytes_to_var(data)
		got.append(msg if typeof(msg) == TYPE_DICTIONARY else {})
		if got.size() == 1 and not reply.is_empty():
			api.send_auth(peer_id, var_to_bytes(reply))

	func _on_server_disconnected() -> void:
		disconnected = true

	func connection_open() -> bool:
		return enet.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

	func stop(tree: SceneTree) -> void:
		enet.close()
		api.multiplayer_peer = OfflineMultiplayerPeer.new()
		api.auth_callback = Callable()
		tree.set_multiplayer(null, get_path())
		queue_free()


var _failed: int = 0


func _on_failed() -> void:
	_failed += 1


func _wait(condition: Callable, ms: int = WAIT_MS) -> bool:
	var deadline: int = Time.get_ticks_msec() + ms
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await tree().process_frame
	return condition.call()


static func free_udp_port() -> int:
	var udp := PacketPeerUDP.new()
	udp.bind(0, "127.0.0.1")
	var port: int = udp.get_local_port()
	udp.close()
	return port


## Client side: Game joins a fake host sending `hello`; returns Game.last_join_error() after connection_failed.
func _join_fake_host(hello: Dictionary) -> Dictionary:
	var fake := FakePeer.new()
	fake.name = "FakeHost"
	fake.hello = hello
	var port: int = free_udp_port()
	eq(fake.start(tree(), true, port), OK)
	_failed = 0
	Net.connection_failed.connect(_on_failed)
	eq(Net.join("127.0.0.1", port), OK)
	is_true(await _wait(func() -> bool: return _failed > 0), "connection_failed beklenirdi: %s" % hello)
	Net.connection_failed.disconnect(_on_failed)
	await tree().process_frame
	is_false(Net.is_online())
	is_true(Game.current_level() == null, "ret sonrası seviye kalmaz")
	fake.stop(tree())
	await tree().process_frame
	return Game.last_join_error()


func test_client_records_version_mismatch_with_host_build() -> void:
	var err: Dictionary = await _join_fake_host({"v": Game.PROTOCOL_VERSION + 1, "level": LEVEL, "build": "9.9.9+abc1234"})
	eq(err, {"code": Game.JOIN_VERSION_MISMATCH, "host_v": Game.PROTOCOL_VERSION + 1, "local_v": Game.PROTOCOL_VERSION,
		"host_build": "9.9.9+abc1234", "local_build": Game.build_id()})
	eq(Game.collect_dump()["join_error"]["code"], Game.JOIN_VERSION_MISMATCH, "dökümde")


func test_client_old_host_without_build() -> void:
	# A pre-US-027 (protocol 10) host: no "build" key -> mismatch with an unknown build, no crash.
	var err: Dictionary = await _join_fake_host({"v": 10, "level": LEVEL})
	eq(err["code"], Game.JOIN_VERSION_MISMATCH)
	eq(err["host_v"], 10)
	eq(err["host_build"], "")


func test_client_reads_reject_before_version() -> void:
	# The reject is read before "v" (a host on another version still gets its own reason through).
	var err: Dictionary = await _join_fake_host({"v": 3, "reject": Game.JOIN_LEVEL_MISMATCH, "build": "x+y"})
	eq(err["code"], Game.JOIN_LEVEL_MISMATCH)
	eq(err["host_build"], "x+y")
	err = await _join_fake_host({"v": Game.PROTOCOL_VERSION, "reject": "full"})
	eq(err["code"], Game.JOIN_REJECTED, "bilinmeyen ret kodu")


func test_client_level_load_failed() -> void:
	var err: Dictionary = await _join_fake_host({"v": Game.PROTOCOL_VERSION, "level": MISSING_LEVEL, "build": "a+b"})
	eq(err["code"], Game.JOIN_LEVEL_LOAD_FAILED)
	err = await _join_fake_host({"v": Game.PROTOCOL_VERSION, "level": "user://not_a_level.tscn"})
	eq(err["code"], Game.JOIN_LEVEL_LOAD_FAILED, "seviye olmayan yol")


func test_client_bad_format_and_sanitised_build() -> void:
	var err: Dictionary = await _join_fake_host({"v": "11", "build": "0.1.0+<b>evil</b>\n" + "x".repeat(200)})
	eq(err["code"], Game.JOIN_VERSION_MISMATCH)
	eq(err["host_v"], -1)
	is_true(str(err["host_build"]).length() <= BuildInfo.MAX_PART_LENGTH * 2 + 1, "uzunluk sınırı")
	is_false(str(err["host_build"]).contains("<"), "yalnız kimlik karakterleri")


## Host side: Game hosts; a fake client replies `reply` to the hello. Returns the fake (still running).
func _fake_client_to_game(reply: Dictionary) -> FakePeer:
	var fake := FakePeer.new()
	fake.name = "FakeClient"
	fake.reply = reply
	var port: int = free_udp_port()
	eq(Net.host(port), OK)
	await tree().process_frame
	eq(fake.start(tree(), false, port), OK)
	return fake


func test_host_rejects_with_reason_then_drops() -> void:
	Game.auth_reject_grace_ms = 300
	var fake: FakePeer = await _fake_client_to_game({"v": Game.PROTOCOL_VERSION + 5, "name": "old", "level": ""})
	is_true(await _wait(func() -> bool: return fake.got.size() >= 2), "hello + ret gelmeli")
	var hello: Dictionary = fake.got[0]
	eq(hello.get("v"), Game.PROTOCOL_VERSION)
	eq(hello.get("build"), Game.build_id(), "hello build kimliği taşır")
	eq(fake.got[1], {"v": Game.PROTOCOL_VERSION, "reject": Game.JOIN_VERSION_MISMATCH, "build": Game.build_id()})
	# The fake does not leave on its own: the host drops it after the grace.
	is_true(await _wait(func() -> bool: return not fake.connection_open()), "ret sonrası host düşürür")
	is_true(await _wait(func() -> bool: return Game._authenticating_peers().is_empty()), "el sıkışmada kimse kalmaz")
	eq(Game._auth_rejects, {})
	eq(Game.players().size(), 1, "reddedilen oyuncu eklenmez")
	fake.stop(tree())
	Net.leave()
	Game.auth_reject_grace_ms = Game.AUTH_REJECT_GRACE_MS
	await tree().process_frame


func test_host_rejects_level_mismatch_and_bad_format() -> void:
	Game.auth_reject_grace_ms = 300
	for case: Array in [[{"v": Game.PROTOCOL_VERSION, "name": "c", "level": LEVEL}, Game.JOIN_LEVEL_MISMATCH],
			[{"x": 1}, Game.JOIN_VERSION_MISMATCH]]:
		var fake: FakePeer = await _fake_client_to_game(case[0])
		is_true(await _wait(func() -> bool: return fake.got.size() >= 2), "ret gelmeli: %s" % case[1])
		if fake.got.size() >= 2:
			eq(fake.got[1].get("reject"), case[1])
		is_true(await _wait(func() -> bool: return not fake.connection_open()), "düşürülür: %s" % case[1])
		fake.stop(tree())
		Net.leave()
		await tree().process_frame
		await tree().process_frame
	Game.auth_reject_grace_ms = Game.AUTH_REJECT_GRACE_MS


## (Acceptance of a matching reply is covered by every tests/net scenario; a fake client here would receive Game's RPCs on a
## path it does not have.)

func test_build_info_label() -> void:
	eq(BuildInfo.label_from({}, "0.1.0"), "0.1.0+dev", "dosya yok -> dev")
	eq(BuildInfo.label_from({"version": "0.2.0", "git": "a1b2c3d"}, "0.1.0"), "0.2.0+a1b2c3d")
	eq(BuildInfo.label_from({"git": "a1b2c3d"}, "0.1.0"), "0.1.0+a1b2c3d", "sürüm yoksa proje sürümü")
	eq(BuildInfo.label_from({"version": 5, "git": ["x"]}, ""), "0.0.0+dev", "bozuk alanlar")
	eq(BuildInfo.label_from({"git": "a b;c"}, "0.1.0"), "0.1.0+abc", "yalnız kimlik karakterleri")
	eq(BuildInfo.read("res://tests/fixtures/does_not_exist_build_info.json"), {})
	# Editor / test run: no res://build_info.json (export.sh removes it after exporting).
	is_false(FileAccess.file_exists(Game.BUILD_INFO_PATH), "depoda build_info.json olmamalı")
	var dev: String = "%s+dev" % ProjectSettings.get_setting("application/config/version")
	eq(BuildInfo.label_at(Game.BUILD_INFO_PATH), dev)
	eq(Game.build_id(), dev)
	eq(Game.collect_dump()["build"], dev)
	eq(Game.collect_dump()["protocol"], Game.PROTOCOL_VERSION)


func test_build_info_reads_file() -> void:
	var path: String = "user://us027_build_info.json"
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": "0.1.0", "git": "deadbee", "date": "2026-10-22T00:00:00Z"}))
	f.close()
	eq(BuildInfo.label_from(BuildInfo.read(path), "9.9.9"), "0.1.0+deadbee")
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("[1, 2]")
	f.close()
	eq(BuildInfo.read(path), {}, "nesne değil")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_menu_join_codes_match_game() -> void:
	# The menu (ui/ may only use contract members) keeps its own code -> text table; it must name exactly Game's JOIN_* codes.
	var codes: Array = [Game.JOIN_VERSION_MISMATCH, Game.JOIN_LEVEL_MISMATCH, Game.JOIN_LEVEL_LOAD_FAILED, Game.JOIN_REJECTED]
	var menu_codes: Array = MainMenu.JOIN_ERROR_KEYS.keys()
	codes.sort()
	menu_codes.sort()
	eq(menu_codes, codes)


func test_args_handshake_flags() -> void:
	var saved: PackedStringArray = OS.get_cmdline_user_args()
	Args.parse(PackedStringArray(["--protocol-override=99", "--build-override=0.1.0+hosttest"]))
	eq(Args.protocol_override, 99)
	eq(Args.build_override, "0.1.0+hosttest")
	eq(Game.build_id(), "0.1.0+hosttest")
	eq(Game._protocol(), 99)
	eq(Args.unknown, PackedStringArray())
	Args.parse(PackedStringArray(["--protocol-override=0", "--build-override="]))
	eq(Args.protocol_override, 0, "geçersiz değer yok sayılır")
	eq(Args.build_override, "")
	eq(Game._protocol(), Game.PROTOCOL_VERSION)
	Args.parse(saved)

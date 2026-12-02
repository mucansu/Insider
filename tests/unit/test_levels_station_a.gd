extends TestCase
## US-054: night gas station `station_a` - store_a marker names plus the night/camera contract markers exist.

const PATH := "res://levels/station_a.tscn"
const CONTRACT: Array[String] = ["Night", "Lamp1", "Lamp4", "Glow1", "Glow3", "Camera1", "Camera2", "CameraFake1", "Dvr", "Bottle1", "Bottle3"]


func test_station_a_has_store_markers_and_contract() -> void:
	var scene: PackedScene = load(PATH) as PackedScene
	if not is_true(scene != null, "station_a yüklenir"):
		return
	var level: Node = scene.instantiate()
	for n: String in ["FrontDoor", "BackDoor", "BackroomDoor", "Register", "Counter", "ClerkSpot", "BackroomSafe", "BackroomCash", "Exit", "NeighbourSpawn", "PhoneSpot"] + CONTRACT:
		is_true(level.has_node("Markers/" + n), "işaretçi var: " + n)
	for n: String in ["FrontDoor", "BackDoor", "BackroomDoor", "Register", "Bag"]:
		is_true(level.has_node("Props/" + n), "prop var: " + n)
	for z: String in ["EscapeZone", "CustomerArea", "StaffArea", "Backroom"]:
		is_true(level.has_node("Zones/" + z), "bölge var: " + z)
	eq(level.get_node("SpawnPoints").get_child_count(), 4, "4 spawn")
	level.free()

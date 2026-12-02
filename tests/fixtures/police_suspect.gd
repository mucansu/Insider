extends Node2D
## US-059 test fixture: a stand-in player for the patrol's sight check (actor group, `is_free`, `is_carrying`). Unit tests only.

var carrying: bool = true


func _ready() -> void:
	add_to_group(Interactable.ACTOR_GROUP)


func is_free() -> bool:
	return true


func is_carrying() -> bool:
	return carrying

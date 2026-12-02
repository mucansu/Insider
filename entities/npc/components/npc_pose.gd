class_name NpcPose
extends RefCounted
## NPC puppet poses (US-058; GDD §14.1, KR-003/KR-017): node-free, values only. Derives a pose from state every peer already has (the
## replicated `net_state`, the owner's `net_task`, listening, observed speed) - no new network field - and turns it into puppet inputs:
## hand centres (puppet units, body transform), extra lean (rad), silhouette scale, gait, open mouth, angry brows. NpcVisual feeds them
## to its Puppet. Reduced motion (GDD §14.1 rule 5): wobbles off, the pose stays static.

enum Pose { NONE, COUNTER, PHONE, SHELF, SUSPICIOUS, SHOUT, CHASE, HOLD, FLEE }

## Above this observed speed (px/s) the NPC counts as walking: counter/shelf poses give way to the walk.
const MOVING_SPEED := 25.0
## Above this observed speed (px/s) the puppet runs (sprint gait) even without a running pose.
const SPRINT_SPEED := 150.0
## Counter: hands resting on the counter in front (side, forward, height, depth; units).
const COUNTER_SIDE := 6.5
const COUNTER_FORWARD := 8.0
const COUNTER_Y := -8.0
const COUNTER_DEPTH := 4.0
## Shelf: hands forward and up, alternately placing items (units, rad/s).
const SHELF_SIDE := 5.5
const SHELF_FORWARD := 9.0
const SHELF_Y := -18.0
const SHELF_DEPTH := 3.0
const SHELF_BOB := 1.6
const SHELF_RATE := 4.5
## Phone: one hand at the ear (outside the head circle: hands are drawn before the head), the other at the side (units).
const PHONE_EAR := Vector2(14.0, -27.0)
const REST_HAND := Vector2(10.5, -9.0)
## Suspicious: hands on the hips, lean toward the look side, a little hunched.
const HIPS := Vector2(11.5, -10.0)
const SUSPICIOUS_LEAN := 0.14
const SUSPICIOUS_SQUASH := 0.95
## Shouting / fleeing: both hands up, shaking (units, rad/s).
const ARMS_UP := Vector2(15.0, -40.0)
const ARMS_SHAKE := 1.8
const SHOUT_RATE := 14.0
const FLEE_RATE := 20.0
const SHOUT_SQUASH := 1.04
## Chasing: extra forward lean on top of the sprint lean (rad).
const CHASE_LEAN := 0.12
## Holding: the grabbing hand reaches further than the held puppet's (PuppetHoldPose), the holder leans back (rad).
const HOLD_REACH := 1.35
const HOLD_DEPTH := 1.5
const HOLD_LEAN := 0.08


## Owner pose from `net_state` (OwnerBrain.State), `net_task`, listening and observed speed.
static func owner_pose(state: int, task: StringName, speed: float, listening: bool) -> Pose:
	match state:
		OwnerBrain.State.SHOUT, OwnerBrain.State.DISCOVER:
			return Pose.SHOUT
		OwnerBrain.State.CHASE:
			return Pose.CHASE
		OwnerBrain.State.HOLD:
			return Pose.HOLD
		OwnerBrain.State.LOOK, OwnerBrain.State.QUESTION, OwnerBrain.State.SEARCH:
			return Pose.SUSPICIOUS
		OwnerBrain.State.STAGGER:
			return Pose.NONE
	if listening:
		return Pose.SUSPICIOUS
	if task == &"phone":
		return Pose.PHONE
	if speed > MOVING_SPEED:
		return Pose.NONE
	match task:
		&"counter", &"customer":
			return Pose.COUNTER
		&"restock":
			return Pose.SHELF
	return Pose.NONE


## Chaser (neighbour) pose from `net_state` (ChaserBrain.State).
static func chaser_pose(state: int) -> Pose:
	match state:
		ChaserBrain.State.RUN, ChaserBrain.State.CHASE:
			return Pose.CHASE
		ChaserBrain.State.WAIT:
			return Pose.SHOUT
		ChaserBrain.State.SEARCH, ChaserBrain.State.MISLED:
			return Pose.SUSPICIOUS
	return Pose.NONE


## Customer / passerby pose from `net_state` (CivilianBrain.State).
static func civilian_pose(state: int) -> Pose:
	match state:
		CivilianBrain.State.WATCH:
			return Pose.SUSPICIOUS
		CivilianBrain.State.TELL:
			return Pose.SHOUT
		CivilianBrain.State.FLEE:
			return Pose.FLEE
	return Pose.NONE


## Hand centres (units; body transform) for the pose; empty = the puppet's own walk/idle hands. `face` = body direction, `toward` =
## world direction to the held player (HOLD), `clock` = rig clock (s).
static func hands(pose: Pose, face: Vector2, toward: Vector2, width: float, clock: float, reduced: bool) -> PackedVector2Array:
	var f: Vector2 = face.normalized() if face.length_squared() > 0.0001 else Vector2.DOWN
	var side_dir := Vector2(-f.y, f.x)
	var out: PackedVector2Array = []
	match pose:
		Pose.COUNTER:
			for side: float in [-1.0, 1.0]:
				out.append(Vector2(side_dir.x * side * COUNTER_SIDE * width + f.x * COUNTER_FORWARD, COUNTER_Y + f.y * COUNTER_DEPTH))
		Pose.SHELF:
			for side: float in [-1.0, 1.0]:
				var bob: float = 0.0 if reduced else sin(clock * SHELF_RATE + (0.0 if side > 0.0 else PI)) * SHELF_BOB
				out.append(Vector2(side_dir.x * side * SHELF_SIDE * width + f.x * SHELF_FORWARD,
					SHELF_Y + f.y * SHELF_DEPTH + bob))
		Pose.PHONE:
			var ear: float = -1.0 if f.x > 0.3 else 1.0
			out.append(Vector2(-ear * REST_HAND.x * width, REST_HAND.y))
			out.append(Vector2(ear * PHONE_EAR.x, PHONE_EAR.y))
		Pose.SUSPICIOUS:
			for side: float in [-1.0, 1.0]:
				out.append(Vector2(side * HIPS.x * width, HIPS.y))
		Pose.SHOUT, Pose.FLEE:
			var rate: float = FLEE_RATE if pose == Pose.FLEE else SHOUT_RATE
			for side: float in [-1.0, 1.0]:
				var shake: float = 0.0 if reduced else sin(clock * rate + side) * ARMS_SHAKE
				out.append(Vector2(side * ARMS_UP.x * width + shake * 0.5, ARMS_UP.y + shake))
		Pose.HOLD:
			var to: Vector2 = PuppetHoldPose.holder_dir(f, toward)
			var grab := Vector2(to.x * PuppetHoldPose.GRAB_REACH * HOLD_REACH * width,
				PuppetHoldPose.GRAB_Y + to.y * PuppetHoldPose.GRAB_DEPTH * HOLD_DEPTH)
			var rest := Vector2(PuppetHoldPose.free_side(to) * REST_HAND.x * width, REST_HAND.y)
			out.append(grab)
			out.append(rest)
	return out


## Extra lean (rad) on top of the puppet's own lean.
static func lean(pose: Pose, face: Vector2, toward: Vector2) -> float:
	match pose:
		Pose.SUSPICIOUS:
			return face.x * SUSPICIOUS_LEAN
		Pose.CHASE:
			return face.x * CHASE_LEAN
		Pose.HOLD:
			return -PuppetHoldPose.holder_dir(face, toward).x * HOLD_LEAN
	return 0.0


## Silhouette scale factor.
static func squash(pose: Pose) -> float:
	match pose:
		Pose.SUSPICIOUS:
			return SUSPICIOUS_SQUASH
		Pose.SHOUT:
			return SHOUT_SQUASH
	return 1.0


static func gait(pose: Pose, speed: float) -> PuppetRig.Gait:
	if pose == Pose.CHASE or pose == Pose.FLEE or speed > SPRINT_SPEED:
		return PuppetRig.Gait.SPRINT
	return PuppetRig.Gait.WALK


static func mouth_open(pose: Pose) -> bool:
	return pose == Pose.SHOUT or pose == Pose.FLEE or pose == Pose.CHASE


static func angry(pose: Pose) -> bool:
	return pose == Pose.SHOUT or pose == Pose.CHASE or pose == Pose.HOLD

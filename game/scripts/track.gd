# Everything that comes down the road: obstacles, coins, boosters and signals.
extends Node3D

const Rules := preload("res://scripts/rules.gd")
const Look := preload("res://scripts/look.gd")
const Vehicles := preload("res://scripts/vehicles.gd")
const SCENES := {
	"pothole": preload("res://models/pothole.glb"), "cone": preload("res://models/cone.glb"), "barricade": preload("res://models/barricade.glb"),
	"taxi": preload("res://models/taxi.glb"), "police": preload("res://models/police.glb"),
	"vip": preload("res://models/vip.glb"), "truck": preload("res://models/truck.glb"),
	"coin": preload("res://models/coin.glb"), "magnet": preload("res://models/magnet.glb"),
	"shield": preload("res://models/shield.glb"), "nitro": preload("res://models/nitro.glb"),
	"double": preload("res://models/double.glb"), "autohop": preload("res://models/autohop.glb"),
	"signal": preload("res://models/signal.glb"), "car": preload("res://models/car.glb"),
	"rickshaw": preload("res://models/rickshaw.glb"), "erickshaw": preload("res://models/erickshaw.glb"),
	"bike": preload("res://models/bike.glb"), "carrier": preload("res://models/carrier.glb"),
	"gate": preload("res://models/gate.glb"), "wagon": preload("res://models/wagon.glb"),
}
const KERB_X := 4.7
const SPAWN_AHEAD := 100.0
const FIRST_ROW := 30.0
# half the length of the player's vehicle
const REACH := 0.8
# a lane changer flashes from SIGNAL_AT, moves at MOVE_AT and is never started nearer than LATEST
const SIGNAL_AT := -62.0
const MOVE_AT := -46.0
const LATEST := -36.0
const SWERVE_SPEED := 4.4
# road the player travels between a lane changer and anything else in the two lanes it touches
const ROOM := 21.0

signal obstacle_hit(node: Node3D)
signal coin_taken
signal boost_taken(kind: String)
signal sound_wanted(sound: String)
signal signal_passed

var rng := RandomNumberGenerator.new()
var obstacles: Array[Node3D] = []
var items: Array[Node3D] = []
var signals_ahead: Array[Node3D] = []
var green_lane := 1
# made once, because Look keeps every material it converts
var _paint := {}
var _ring: TorusMesh
var next_row := FIRST_ROW
var rows := 0
var clock := 0.0
var closed_lane := 0
var swerve_chance := 0.0
var player_lane := 1

static func lane_x(index: int) -> float:
	return (index - 1) * Rules.LANE_WIDTH

func _ready() -> void:
	rng.randomize()
	for scene: PackedScene in SCENES.values():
		Look.apply(scene)

func clear() -> void:
	for node in obstacles + items + signals_ahead:
		node.queue_free()
	obstacles.clear()
	items.clear()
	signals_ahead.clear()
	next_row = FIRST_ROW
	rows = 0

func _place(kind: String, at: Vector3, list: Array[Node3D], pace := 1.0) -> Node3D:
	var node: Node3D = SCENES[kind].instantiate()
	node.position = at
	node.set_meta("pace", pace)
	node.set_meta("kind", kind)
	node.set_meta("x", at.x)
	node.set_meta("y", at.y)
	add_child(node)
	list.append(node)
	return node

func _remove(node: Node3D, list: Array[Node3D]) -> void:
	list.erase(node)
	node.queue_free()

func start_event(event: String) -> void:
	if event == "diversion":
		closed_lane = 0 if rng.randf() < 0.5 else 2
	elif event == "portal":
		var gate := _gate()
		var lane := rng.randi_range(0, Rules.LANES - 1)
		gate.position = Vector3(lane_x(lane), 1.2, -_beyond(lane, 70.0))
		gate.set_meta("kind", "portal")
		gate.set_meta("lane", lane)
		gate.set_meta("pace", 1.0)
		add_child(gate)
		items.append(gate)
	elif event == "bonus":
		# the other side has no traffic
		for node in obstacles:
			node.queue_free()
		obstacles.clear()
	elif event == "signal":
		# the one lane the police wave through
		green_lane = rng.randi_range(0, 2)
		var gantry := _place("signal", Vector3(0, 0, -_beyond(green_lane, 70.0)), signals_ahead)
		gantry.set_meta("lane", green_lane)
		_dress(gantry, green_lane)
	elif event == "crossing":
		_build_crossing()

func _gate() -> Node3D:
	if not _ring:
		# kept, so the shader compiled at load is not thrown away
		_ring = TorusMesh.new()
		_ring.inner_radius = 0.95
		_ring.outer_radius = 1.25
		var light := StandardMaterial3D.new()
		light.albedo_color = Color("b36bff")
		light.emission_enabled = true
		light.emission = Color("8a3cff")
		light.emission_energy_multiplier = 2.0
		_ring.material = light
	var ring := MeshInstance3D.new()
	ring.mesh = _ring
	ring.rotation.x = PI / 2
	var gate := Node3D.new()
	gate.add_child(ring)
	return gate

# The red light, the zebra crossing and the green way of a signal.
func _dress(gantry: Node3D, lane: int) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color.RED
	lamp.light_energy = 4.0
	lamp.position.y = 3.9
	gantry.add_child(lamp)
	# the zebra crossing the light protects
	_zebra(gantry)
	var carpet := BoxMesh.new()
	carpet.size = Vector3(1.6, 0.014, 14.0)
	carpet.subdivide_depth = 12
	carpet.material = _flat("1fbf5b")
	var way := MeshInstance3D.new()
	way.mesh = carpet
	way.position = Vector3(lane_x(lane), 0.02, 10.0)
	gantry.add_child(way)

# One of each thing that can come down the road, for the warm-up at load.
func warm_up(into: Node3D) -> void:
	for scene: PackedScene in SCENES.values():
		into.add_child(scene.instantiate())
	into.add_child(_gate())
	_dress(into, 1)
	Vehicles.add_headlights(into)
	var rail := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.material = _flat("6b6f78")
	rail.mesh = bar
	into.add_child(rail)

# A level crossing: gates and a goods train shut two lanes, the lane at one edge stays open.
func _build_crossing() -> void:
	var open := 0 if rng.randf() < 0.5 else Rules.LANES - 1
	var z := -_beyond(-1, 90.0)
	var road := Node3D.new()
	road.position.z = z
	road.set_meta("kind", "crossing")
	road.set_meta("lane", open)
	add_child(road)
	signals_ahead.append(road)
	_zebra(road)
	var rail := BoxMesh.new()
	rail.size = Vector3(24.0, 0.08, 0.14)
	rail.subdivide_width = 12
	rail.material = _flat("6b6f78")
	for offset: float in [-1.6, -2.8]:
		var line := MeshInstance3D.new()
		line.mesh = rail
		line.position = Vector3(0, 0.04, offset)
		road.add_child(line)
	for lane in Rules.LANES:
		if lane == open:
			continue
		var gate := _place("gate", Vector3(lane_x(lane), 0, z), obstacles)
		# the train rolls in from the closed side, so it never enters the open lane
		gate.set_meta("side", -1.0 if open > lane else 1.0)
		var wagon: Node3D = SCENES["wagon"].instantiate()
		wagon.name = "wagon"
		wagon.position.z = -2.2
		gate.add_child(wagon)
		_roll_train(gate)
	# coins show the way through
	for i in 6:
		_coin(open, 0.8, z + 6.0 + i * 1.35)

func _roll_train(gate: Node3D) -> void:
	gate.get_node("wagon").position.x = gate.get_meta("side") * maxf(-gate.position.z - 10.0, 0.0) * 0.15

func _zebra(parent: Node3D) -> void:
	var stripe := BoxMesh.new()
	stripe.size = Vector3(0.5, 0.012, 2.2)
	stripe.subdivide_depth = 2
	stripe.material = _flat("ece9df")
	for i in 7:
		var mark := MeshInstance3D.new()
		mark.mesh = stripe
		mark.position = Vector3(-3.0 + i, 0.02, 1.6)
		parent.add_child(mark)

func _flat(colour: String) -> ShaderMaterial:
	if not _paint.has(colour):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(colour)
		_paint[colour] = material
	return Look.shaded(_paint[colour])

# The lane a red light, crossing or portal asks the player to take; -1 when there is none ahead.
func _wanted_lane() -> int:
	for node in signals_ahead + items:
		if node.has_meta("lane") and node.position.z < 0.0:
			return node.get_meta("lane")
	return -1

# How far off something must appear so that all now ahead in this lane (-1: any lane) has gone by
# before the player reaches it: nothing has to vanish, and there is still time to steer in.
func _beyond(lane: int, least: float) -> float:
	for node in obstacles:
		if lane < 0 or absf(node.position.x - lane_x(lane)) < 0.1:
			# for every lane, traffic must also be nearer than it now, or it would drive through it
			var pace: float = node.get_meta("pace")
			var away := -node.position.z / (minf(pace, 1.0) if lane < 0 else pace)
			least = maxf(least, away + Rules.SPEED_CAP * Rules.MIN_REACT)
	return least

func spawn_row(z: float, event: String, district := "", hard := 0.0) -> Dictionary:
	# nothing new beyond a shut crossing: it would drive through the gates
	if signals_ahead.any(func(n: Node3D) -> bool: return n.get_meta("kind") == "crossing" and n.position.z < 0.0):
		return {}
	rows += 1
	var row := Rules.make_row(rng, event, district, hard)
	row.erase(_wanted_lane())
	if event == "diversion":
		# the closed lane is coned off; one of the other two stays open
		row.erase(closed_lane)
		if row.size() > 1:
			row.erase(row.keys()[0])
		row[closed_lane] = "cone"
	for lane: int in row.keys():
		var kind: String = row[lane]
		# only the lanes going your way have a ramp to drive up
		if kind == "carrier" and lane == Rules.ONCOMING:
			kind = "truck"
			row[lane] = kind
		var moving := kind in Rules.TRAFFIC or kind == "carrier"
		# a vehicle and a standing blocker in one lane would drive through each other: leave this one out
		if kind != "pothole" and _lane_has(lane, not moving):
			row.erase(lane)
			continue
		var pace: float = Rules.PACE[lane] if moving else 1.0
		var node := _place(kind, Vector3(lane_x(lane), 0, z * pace), obstacles, pace)
		if kind in Rules.TRAFFIC:
			Vehicles.add_headlights(node)
		if moving and lane == Rules.ONCOMING:
			node.rotation.y = PI
		if moving and event in ["", "police"] and swerve_chance > 0.0 and rng.randf() < swerve_chance:
			_plan_swerve(node, lane)
	_place_coins(z, event, row)
	return row

# Only between the two lanes going your way, which close at the same pace. Police move only towards the player.
func _plan_swerve(node: Node3D, lane: int) -> void:
	var to := 1 - lane
	var kind: String = node.get_meta("kind")
	if lane >= Rules.ONCOMING or kind == "carrier":
		return
	node.set_meta("to_lane", to)
	var lamp := Vehicles.blinker()
	lamp.name = "lamp"
	lamp.position = Vector3(signf(lane_x(to) - lane_x(lane)) * 0.8, 1.2, Rules.OBSTACLES[kind]["half"])
	lamp.visible = false
	node.add_child(lamp)

# Nothing else near in either lane going your way, so the swap never forces a quick second move.
func _room(node: Node3D, lane: int) -> bool:
	var due: float = node.position.z / node.get_meta("pace")
	return lane != _wanted_lane() and not _lane_has(lane, false) and not obstacles.any(func(n: Node3D) -> bool:
		return n != node and n.get_meta("kind") != "pothole" and n.position.x < lane_x(Rules.ONCOMING) - 0.5 \
			and absf(n.position.z / n.get_meta("pace") - due) < ROOM)

func _swerve(node: Node3D, delta: float) -> void:
	var to: int = node.get_meta("to_lane")
	var z := node.position.z
	var lamp: Node3D = node.get_node("lamp")
	# police choose as they start to signal, so they go where the player is now
	if z > SIGNAL_AT and node.get_meta("kind") == "police" and not node.has_meta("aimed"):
		node.set_meta("aimed", true)
		if player_lane != to:
			node.remove_meta("to_lane")
			return
	lamp.visible = z > SIGNAL_AT and fmod(clock, 0.3) < 0.18
	if z < MOVE_AT:
		return
	if not node.has_meta("moving"):
		if z > LATEST or not _room(node, to):
			node.remove_meta("to_lane")
			lamp.visible = false
			return
		node.set_meta("moving", true)
		# coins it would drive through
		for item in items.duplicate():
			if item.get_meta("kind") == "coin" and absf(item.position.x - lane_x(to)) < 0.1 and absf(item.position.z - z) < 5.0:
				_remove(item, items)
	node.position.x = move_toward(node.position.x, lane_x(to), SWERVE_SPEED * delta)
	if node.position.x == lane_x(to):
		node.remove_meta("to_lane")
		lamp.visible = false

# Is something still ahead in this lane that moves (or stands still)?
func _lane_has(lane: int, moving: bool) -> bool:
	return obstacles.any(func(n: Node3D) -> bool:
		return n.position.z < 0.0 and n.get_meta("kind") != "pothole" and absf(n.position.x - lane_x(lane)) < 0.1 \
			and (n.get_meta("kind") in Rules.TRAFFIC or n.get_meta("kind") == "carrier") == moving)

# Coins show the way: a line down a free lane, an arc over something low, a row on a carrier's deck.
func _place_coins(z: float, event: String, row: Dictionary) -> void:
	var free: Array = range(Rules.LANES).filter(func(i: int) -> bool: return not row.has(i))
	for lane: int in row:
		if row[lane] == "carrier":
			# they ride along with the deck
			for i in 5:
				_coin(lane, 0.8 + Rules.DECK_HEIGHT, z * Rules.PACE[lane] - 3.2 + i * 1.3, Rules.PACE[lane])
			return
	var shower := event in ["coins", "bonus"]
	if not shower:
		for lane: int in row:
			if Rules.OBSTACLES[row[lane]]["top"] <= 1.0 and rng.randf() < 0.45:
				for i in 5:
					_coin(lane, 0.8 + 1.4 * sin(PI * i / 4.0), z + (i - 2) * 1.2)
				return
	if event == "festival" and rows % 3 == 0:
		var gift: String = Rules.BOOSTS.keys()[rng.randi_range(0, Rules.BOOSTS.size() - 1)]
		_place(gift, Vector3(lane_x(free[rng.randi_range(0, free.size() - 1)]), 1.0, z), items)
	elif shower or event == "festival" or rng.randf() < 0.6:
		for lane: int in (free if shower else [free[rng.randi_range(0, free.size() - 1)]]):
			for i in 6:
				_coin(lane, 0.8, z + (i - 2.5) * 1.35)
	elif rows % 7 == 3:
		var kind: String = Rules.BOOSTS.keys()[rng.randi_range(0, Rules.BOOSTS.size() - 1)]
		_place(kind, Vector3(lane_x(free[0]), 1.0, z), items)

func _coin(lane: int, y: float, z: float, pace := 1.0) -> void:
	_place("coin", Vector3(lane_x(lane), y, z), items, pace)

# What the vehicle at this place stands on: the road, or a carrier it has driven or jumped onto.
func floor_at(vehicle_x: float, height: float) -> float:
	for node in obstacles:
		if node.get_meta("kind") != "carrier" or node.has_meta("flee") or absf(node.position.x - vehicle_x) >= 1.3:
			continue
		var half: float = Rules.OBSTACLES["carrier"]["half"]
		var along := node.position.z + half
		if along >= 0.0 and along <= half * 2.0 and height >= Rules.deck_height(along) - Rules.DECK_REACH:
			return Rules.deck_height(along)
	return 0.0

# True when a jumpable obstacle in this lane is about to arrive.
func hop_due(vehicle_x: float, speed: float) -> bool:
	for node in obstacles:
		# counted to where the hit is, so the jump is high enough when it gets there
		var time_away: float = (-node.position.z - Rules.OBSTACLES[node.get_meta("kind")]["half"] - REACH) / (speed * node.get_meta("pace"))
		if time_away > 0.0 and time_away < 0.18 and absf(node.position.x - vehicle_x) < 1.2 and Rules.OBSTACLES[node.get_meta("kind")]["top"] <= 1.0:
			return true
	return false

func advance(delta: float, speed: float, vehicle: Vector3, magnet: bool, width := 1.3) -> void:
	clock += delta
	var step := speed * delta
	_move_signals(step)
	_move_items(step, delta, vehicle, magnet)
	for node in obstacles.duplicate():
		var before: float = node.position.z
		var kind: String = node.get_meta("kind")
		var pace: float = node.get_meta("pace")
		node.position.z += step * pace
		_animate(node, kind, delta, before)
		if kind in Rules.TRAFFIC or kind == "carrier":
			Vehicles.roll_wheels(node, step * absf(pace - (1.0 if pace < 1.0 else 0.0)))
		var reach: float = Rules.OBSTACLES[kind]["half"] + REACH
		# swept check, so a slow frame cannot skip past an obstacle
		# a carrier is only a wall to a vehicle that is not up on it
		var on_top: bool = kind == "carrier" and vehicle.y >= Rules.deck_height(before + Rules.OBSTACLES[kind]["half"]) - Rules.DECK_REACH
		if not on_top and before < reach and node.position.z > -reach and absf(node.position.x - vehicle.x) < width and Rules.hits(kind, vehicle.y):
			obstacle_hit.emit(node)
			if not is_inside_tree() or obstacles.is_empty():
				return
		if node.position.z > 12.0:
			_remove(node, obstacles)

func _animate(node: Node3D, kind: String, delta: float, before: float) -> void:
	var z := node.position.z
	if node.has_meta("flee"):
		# knocked aside: it tumbles off the road
		node.position.x += node.get_meta("flee") * 9.0 * delta
		node.position.y = absf(sin(clock * 14.0)) * 0.9
		node.rotation.z -= node.get_meta("flee") * 9.0 * delta
		return
	if node.has_meta("to_lane"):
		_swerve(node, delta)
	if kind == "gate":
		_roll_train(node)
	if kind in Rules.TRAFFIC:
		# the engine shakes the body, so it reads as running even from behind
		node.position.y = 0.025 * absf(sin(clock * 14.0 + node.position.x * 7.0))
		Vehicles.drive(node, 0.0, clock + node.position.x)
	if kind in ["police", "vip"] and before < -45.0 and z >= -45.0:
		sound_wanted.emit("siren")
	elif kind == "truck" and before < -22.0 and z >= -22.0:
		sound_wanted.emit("horn")

func _move_items(step: float, delta: float, vehicle: Vector3, magnet: bool) -> void:
	for node in items.duplicate():
		node.position.z += step * node.get_meta("pace")
		var kind: String = node.get_meta("kind")
		# coins rock instead of spinning, so their face never goes edge-on
		if kind == "coin":
			node.rotation.y = 0.8 * sin(clock * 5.0 + node.position.z * 0.4)
		elif kind != "portal":
			node.rotate_y(4.0 * delta)
		if magnet and kind == "coin" and node.position.z > -14.0 and node.position.z < 2.0:
			node.position = node.position.move_toward(vehicle + Vector3(0, 0.8, 0), 30.0 * delta)
		var taken := absf(node.position.z) < 1.0 and absf(node.position.x - vehicle.x) < 1.1 and absf(node.position.y - vehicle.y - 0.8) < 1.2
		if taken:
			if kind == "coin":
				coin_taken.emit()
			else:
				boost_taken.emit(kind)
		if taken or node.position.z > 10.0:
			_remove(node, items)

func _move_signals(step: float) -> void:
	for node in signals_ahead.duplicate():
		var before: float = node.position.z
		node.position.z += step
		if node.get_meta("kind") == "signal" and before < 0.0 and node.position.z >= 0.0:
			signal_passed.emit()
		if node.position.z > 12.0:
			_remove(node, signals_ahead)

# Run: godot --headless --path game -s tests/test.gd
extends SceneTree

const Rules := preload("res://scripts/rules.gd")
const Progression := preload("res://scripts/progression.gd")
var failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", what)

func _initialize() -> void:
	_test_rules()
	_test_models()
	_test_night_glow()
	_test_motion()
	_test_traffic()
	_test_traffic(1.0)
	_test_traffic(1.0, 1.0)
	_test_progression()
	_test_quality()
	_test_update()
	_test_swerve()
	_test_levels()
	for script in ["main", "track", "world", "hud"]:
		var loaded: GDScript = load("res://scripts/%s.gd" % script)
		check(loaded != null and loaded.can_instantiate(), "%s.gd compiles" % script)
	if not failures:
		await _test_game()
	print("failures: ", failures)
	quit(1 if failures else 0)

# The in-app update, offline: versions, GitHub's reply and a file that does not match.
func _test_update() -> void:
	var update: GDScript = load("res://scripts/update.gd")
	check(update.is_newer("v0.6.0", "0.5.0") and update.is_newer("0.10.0", "0.9.9") and update.is_newer("1.0.0", "0.99.0"), "newer versions")
	for old: String in ["0.5.0", "v0.4.9", "0.6", "v0.6.0-rc1", "", "latest"]:
		check(not update.is_newer(old, "0.5.0"), "not newer: " + old)
	var hex := "ab".repeat(32)
	var apk := {"name": "g.apk", "browser_download_url": update.PAGES + "download/v0.6.0/g.apk", "digest": "sha256:" + hex, "size": 5}
	var reply := {"tag_name": "v0.6.0", "html_url": update.PAGES + "tag/v0.6.0", "assets": [{"name": "g.apk.sha256"}, apk]}
	var found: Dictionary = update.parse(JSON.stringify(reply), "0.5.0")
	check(found.get("version") == "0.6.0" and found.get("sha256") == hex and found.get("size") == 5, "release is read")
	check(update.parse(JSON.stringify(reply), "0.6.0").is_empty(), "same version offers nothing")
	for bad: Array in [["browser_download_url", "https://example.com/g.apk"], ["digest", null], ["size", 0]]:
		var changed := reply.duplicate(true)
		changed["assets"][1][bad[0]] = bad[1]
		check(update.parse(JSON.stringify(changed), "0.5.0").is_empty(), "refused: bad " + bad[0])
	for junk: String in ["", "<html>", "[]", "{}", "{\"tag_name\": \"v9.0.0\", \"assets\": 3}"]:
		check(update.parse(junk, "0.5.0").is_empty(), "junk reply: " + junk)
	var path := "user://update_test.bin"
	FileAccess.open(path, FileAccess.WRITE).store_string("abc")
	check(update.verify(path, "abc".sha256_text()) and FileAccess.file_exists(path), "a matching file is kept")
	check(not update.verify(path, hex) and not FileAccess.file_exists(path), "a wrong file is deleted")
	check(not update.verify(path, hex), "a missing file does not match")

# A slow phone steps down, one step at a time; a good one or a single stall changes nothing.
func _test_quality() -> void:
	var quality: Node = load("res://scripts/quality.gd").new()
	var steps := func(fps: float, seconds: float) -> int:
		var taken := 0
		for i in int(seconds * 10):
			taken += int(quality.tick(fps, 0.1))
		return taken
	check(steps.call(20.0, quality.SETTLE - 0.5) == 0, "loading does not count")
	check(steps.call(60.0, 30.0) == 0, "60 fps keeps full quality")
	check(steps.call(30.0, quality.PATIENCE - 0.5) + steps.call(60.0, 1.0) + steps.call(30.0, 1.0) == 0, "a short dip is forgiven")
	check(steps.call(30.0, quality.PATIENCE) == 1 and quality.level == 1, "a slow phone steps down once")
	check(steps.call(30.0, 60.0) == quality.LAST - 1 and quality.level == quality.LAST, "and stops at the last step")
	quality.free()

# The baked lighting and the wheel nodes come out of tools/make_models.py; a rebuild must keep both.
func _test_models() -> void:
	var vehicles: GDScript = load("res://scripts/vehicles.gd")
	for name: String in vehicles.ALL:
		var scene: PackedScene = vehicles.ALL[name]["scene"]
		check(ResourceLoader.exists("res://models/ao/%s.png" % scene.resource_path.get_file().get_basename()), "%s has baked AO" % name)
		var body: Node3D = scene.instantiate()
		var wheels := body.find_children("wheel*", "Node3D", true, false)
		check(wheels.size() >= 2, "%s has wheel nodes" % name)
		vehicles.roll_wheels(body, 0.1)
		check(wheels.all(func(w: Node3D) -> bool: return w.rotation.x != 0.0), "%s wheels turn" % name)
		body.free()
		load("res://scripts/look.gd").apply(scene)
		var drawn: Node3D = scene.instantiate()
		# one matte surface, plus clear-coated paint if the model has any
		check(drawn.find_children("*", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.mesh.get_surface_count() <= 2), "%s is merged" % name)
		drawn.free()

# Coins and potholes must show after dark: their own glow, baked into the vertices (look.gd).
func _test_night_glow() -> void:
	var Look: GDScript = load("res://scripts/look.gd")
	for name: String in ["coin", "pothole"]:
		var scene: PackedScene = load("res://models/%s.glb" % name)
		Look.apply(scene)
		var model: Node3D = scene.instantiate()
		var bright := 0
		for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for i in node.mesh.get_surface_count():
				for colour: Color in node.mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]:
					bright += int(colour.a * Look.GLOW_RANGE >= 1.0)
		check(bright > 50, "%s glows at night" % name)
		model.free()

# Squash, sway and the driver.
func _test_motion() -> void:
	var vehicles: GDScript = load("res://scripts/vehicles.gd")
	check(vehicles.squash(0.0) < 0.9 and absf(vehicles.squash(1.0) - 1.0) < 0.001, "a landing squashes, then settles")
	var ends := []
	for fps: int in [20, 60]:
		var sway := Vector2.ZERO
		var peak := 0.0
		for i in fps:
			sway = vehicles.spring(sway, 0.2, 1.0 / fps)
			peak = maxf(peak, sway.x)
		check(peak > 0.21 and peak < 0.25, "the lean overshoots a little at %d fps (%.3f)" % [fps, peak])
		ends.append(sway.x)
	check(absf(ends[0] - ends[1]) < 0.001, "the lean settles the same at any frame rate")
	check(vehicles.topple(0.0) == 0.0 and vehicles.topple(0.6) == 1.0 and is_equal_approx(vehicles.topple(1.0), 1.0), "a wreck ends on its side")
	for name: String in ["Auto", "E-rickshaw", "Bike"]:
		var body: Node3D = vehicles.ALL[name]["scene"].instantiate()
		var head: Node3D = body.find_child("head", true, false)
		var home := head.position
		for i in 20:
			vehicles.drive(body, 10.0, i / 60.0)
		var torso: Node3D = body.find_child("torso", true, false)
		check(torso != null and torso.rotation.z < -0.05 and head.position.x > home.x, name + " driver leans into the turn, head and all")
		body.free()

# Traffic drives at its lane's pace, and whatever arrives together still leaves a lane open.
# A vehicle that signals and changes lane: only into room, with time to react, and police aim at the player.
func _test_swerve() -> void:
	var track: Node3D = load("res://scripts/track.gd").new()
	root.add_child(track)
	track.swerve_chance = 1.0
	var car: Node3D = track._place("car", Vector3(track.lane_x(0), 0, -52), track.obstacles, 0.75)
	track._plan_swerve(car, 0)
	check(car.get_meta("to_lane") == 1, "it picks the other lane going your way")
	for i in 60:
		track.advance(0.05, 20.0, Vector3(100, 0, 0), false)
		if car.position.z > -30.0:
			break
	check(is_equal_approx(car.position.x, track.lane_x(1)), "and is settled there while still far off")
	track.clear()
	var other: Node3D = track._place("truck", Vector3(track.lane_x(1), 0, -54), track.obstacles, 0.75)
	car = track._place("car", Vector3(track.lane_x(0), 0, -52), track.obstacles, 0.75)
	track._plan_swerve(car, 0)
	for i in 40:
		track.advance(0.05, 20.0, Vector3(100, 0, 0), false)
	check(is_equal_approx(car.position.x, track.lane_x(0)) and is_instance_valid(other), "never into a lane that is taken")
	track.clear()
	car = track._place("car", Vector3(track.lane_x(2), 0, -52), track.obstacles, 1.3)
	track._plan_swerve(car, 2)
	check(not car.has_meta("to_lane"), "oncoming traffic stays in its lane")
	var police: Node3D = track._place("police", Vector3(track.lane_x(1), 0, -52), track.obstacles, 0.75)
	track.player_lane = 0
	track._plan_swerve(police, 1)
	for i in 40:
		track.advance(0.05, 20.0, Vector3(100, 0, 0), false)
	check(is_equal_approx(police.position.x, track.lane_x(0)), "police move towards the player")
	track.clear()
	police = track._place("police", Vector3(track.lane_x(1), 0, -52), track.obstacles, 0.75)
	track.player_lane = 1
	track._plan_swerve(police, 1)
	for i in 40:
		track.advance(0.05, 20.0, Vector3(100, 0, 0), false)
	check(is_equal_approx(police.position.x, track.lane_x(1)), "and stay put when the player is not there")
	track.clear()
	track._place("truck", Vector3(track.lane_x(0), 0, -64), track.obstacles, 0.75)
	car = track._place("car", Vector3(track.lane_x(0), 0, -52), track.obstacles, 0.75)
	track._plan_swerve(car, 0)
	for i in 40:
		track.advance(0.05, 20.0, Vector3(100, 0, 0), false)
	check(is_equal_approx(car.position.x, track.lane_x(0)), "nor when something follows close in its own lane")
	track.queue_free()

func _test_levels() -> void:
	check(Progression.level_goal(1) == 500 and Progression.level_goal(3) > Progression.level_goal(2), "each level asks for more distance")
	check(Progression.level_hard(1) == 0.0 and Progression.level_hard(6) > 0.0 and Progression.level_hard(99) == 1.0, "and gets harder")

func _test_traffic(hard := 0.0, swerve := 0.0) -> void:
	var track: Node3D = load("res://scripts/track.gd").new()
	root.add_child(track)
	track.rng.seed = 3
	track.swerve_chance = swerve
	var far := Vector3(100, 0, 0)
	var changed := 0
	var next := 30.0
	var travelled := 0.0
	var oncoming := 0
	for frame in 4000:
		var speed := Rules.speed_at(travelled, hard)
		travelled += speed * 0.05
		if travelled + track.SPAWN_AHEAD >= next:
			track.spawn_row(travelled - next, "", "", hard)
			next += Rules.row_gap(speed, 1.0, hard)
		track.advance(0.05, speed, far, false)
		var blocked := {}
		for node: Node3D in track.obstacles:
			var kind: String = node.get_meta("kind")
			if node.rotation.y != 0.0:
				oncoming += 1
			if Rules.OBSTACLES[kind]["top"] > 1.0 and absf(node.position.z) < Rules.OBSTACLES[kind]["half"] + 0.8:
				blocked[roundi(node.position.x / Rules.LANE_WIDTH)] = true
		changed += track.obstacles.filter(func(n: Node3D) -> bool: return n.has_meta("moving") and n.has_meta("to_lane")).size()
		if blocked.size() >= Rules.LANES:
			check(false, "traffic blocked every lane at frame %d" % frame)
			break
	check(oncoming > 0, "some traffic comes the other way")
	check((changed > 0) == (swerve > 0.0), "lane changers change lane")
	track.queue_free()

func _test_rules() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for event in [""] + Rules.EVENTS:
		for i in 3000:
			var row := Rules.make_row(rng, event)
			if row.size() >= Rules.LANES or row.values().any(func(k: String) -> bool: return not Rules.OBSTACLES.has(k)):
				check(false, "bad row in event '%s': %s" % [event, row])
				break
	check(Rules.speed_at(1e9) == Rules.MAX_SPEED, "speed is capped")
	check(Rules.hits("pothole", 0.0) and not Rules.hits("pothole", 1.0), "pothole can be hopped")
	check(Rules.hits("truck", 1.5) and not Rules.hits("barricade", 1.5) and Rules.hits("barricade", 0.0), "a barricade can be hopped, a truck cannot")
	check(Rules.zone_at(0) == 0 and Rules.zone_at(Rules.ZONE_LENGTH) == 1, "zones change with distance")
	check(Rules.multiplier(0) == 1 and Rules.multiplier(10) == 3 and Rules.multiplier(999) == 5, "combo is capped")
	check(Rules.deck_height(0.0) == 0.0 and Rules.deck_height(Rules.RAMP_LENGTH) == Rules.DECK_HEIGHT, "the ramp climbs to the deck")
	var chase: RefCounted = load("res://scripts/chase.gd").new()
	chase.start()
	check(chase.in_sight() and chase.pace() == 1.0, "police seen at the start")
	chase.tick(chase.INTRO)
	check(not chase.in_sight(), "and left behind")
	check(not chase.stumble() and chase.in_sight() and chase.pace() < 1.0, "a stumble brings them close and costs speed")
	check(not chase.stumble(), "a double flick is one mistake")
	chase.tick(chase.FORGIVE + 0.1)
	check(chase.stumble(), "a second mistake while close is caught")
	chase.start()
	chase.stumble()
	chase.tick(chase.CLOSE_FOR)
	check(not chase.stumble(), "a later mistake is forgiven again")
	var vehicles: GDScript = load("res://scripts/vehicles.gd")
	check(vehicles.level(0) == 0 and vehicles.level(1500) == 1 and vehicles.level(999999) == 3, "mastery levels")
	for name: String in vehicles.ALL:
		var top: Dictionary = vehicles.stats(name, 999999)
		check(top["upgrades"].size() == vehicles.LEVEL_AT.size() and top["grip"] <= 1.0, name + " upgrades")
		check(top["hop"] >= vehicles.ALL[name]["hop"] and top["pace"] > vehicles.ALL[name]["pace"], name + " only gets better")
	var boosts: RefCounted = load("res://scripts/boosts.gd").new()
	boosts.start("magnet")
	boosts.tick(Rules.BOOSTS["magnet"] - 0.1)
	check(boosts.has("magnet"), "booster lasts")
	boosts.tick(0.2)
	check(not boosts.has("magnet"), "booster ends")
	var Scores: GDScript = load("res://scripts/scores.gd")
	var scores: RefCounted = Scores.new()
	check(scores.add(50, 0, "d", "Auto", 1) == 0 and scores.add(80, 0, "d", "Car", 1) == 0 and scores.add(60, 0, "d", "Auto", 1) == 1, "board ranks runs")
	check(scores.top("Auto").size() == 2 and scores.top("Car")[0]["distance"] == 80, "each vehicle has its own board")
	for i in 20:
		scores.add(100 + i, 0, "d", "Auto", 1)
	check(scores.top().size() == Scores.KEEP and scores.add(1, 0, "d", "Auto", 1) == -1, "board keeps ten")
	var I18n: GDScript = load("res://scripts/i18n.gd")
	for key: String in I18n.TEXT:
		check(I18n.TEXT[key].size() == I18n.LOCALES.size() - 1, "missing translation: " + key)
		for text: String in I18n.TEXT[key]:
			check(text.count("%d") == key.count("%d"), "placeholder mismatch: " + key)

func _test_progression() -> void:
	check(Progression.score(1200, 35) == 1550, "score is metres plus ten a coin")
	check(Progression.tenths(0, 1) == 10 and Progression.tenths(3, 1) == 13 and Progression.tenths(0, 5) == 14, "perk levels and stages raise the multiplier")
	check(Progression.tenths(15, 99) == Progression.MAX_TENTHS, "up to a cap")
	check(Progression.score(1200, 35, 13) == 2015, "and it multiplies the whole score")
	check(Progression.xp(1234) == 123, "distance earns XP")
	var Scores: GDScript = load("res://scripts/scores.gd")
	var board: RefCounted = Scores.new()
	board.load_boards({Scores.ALL: [{"distance": 900, "coins": 0}, {"distance": 500, "coins": 100}]})
	check(board.top()[0]["score"] == 1500 and board.top()[1]["score"] == 900, "old runs get a score and are ranked by it")
	check(board.add(1000, 0, "d", "Auto", 1) == 1, "a new run is ranked by score too")
	check(board.add(800, 0, "d", "Auto", 11, 2) == 0 and board.top()[0]["score"] == 1760, "with its multiplier")
	board.load_boards(board.boards)
	check(board.top()[0]["score"] == 1760, "which a reload keeps")
	for name: String in ["E-rickshaw", "Car", "Bike"]:
		var need: Dictionary = Progression.UNLOCK[name]
		check(Progression.can_unlock(name, need["metres"], need["missions"], need["coins"]), name + " can be unlocked")
		check(not Progression.can_unlock(name, need["metres"] - 1, need["missions"], need["coins"])
			and not Progression.can_unlock(name, need["metres"], need["missions"] - 1, need["coins"])
			and not Progression.can_unlock(name, need["metres"], need["missions"], need["coins"] - 1), name + " needs all three")
	check(Progression.price(0) < Progression.price(4) and Progression.price(Progression.PRICES.size()) == 0, "levels get dearer, then stop")
	check(Progression.CAPACITY["Car"] > Progression.CAPACITY["E-rickshaw"] and Progression.CAPACITY.values().min() == Rules.FULL,
		"the car is toughest and no vehicle is weaker than before")
	check(Rules.hardness(1) == 0.0 and Rules.hardness(Rules.RAMP_STAGES + 1) == 1.0 and Rules.hardness(99) == 1.0, "stages ramp up")
	check(Rules.speed_at(1e9, 1.0) > Rules.MAX_SPEED and Rules.speed_at(1e9, 1.0) <= Rules.SPEED_CAP, "later stages are faster, within the cap")
	check(is_equal_approx(Rules.row_gap(Rules.MAX_SPEED), Rules.MAX_SPEED * 1.1), "the first stage spaces rows as 0.5.0 did")
	check(Rules.row_gap(26.0, 1.0, 1.0) < Rules.row_gap(26.0, 1.0, 0.0), "later rows are tighter at speed")
	var rng := RandomNumberGenerator.new()
	var two := [0, 0]
	var walls := [0, 0]
	for hard: int in [0, 1]:
		rng.seed = 9
		for i in 4000:
			var row := Rules.make_row(rng, "", "", hard)
			check(row.size() < Rules.LANES, "a lane stays open")
			two[hard] += int(row.size() == 2)
			walls[hard] += int("cone" in row.values())
	check(two[1] > two[0] * 1.3 and walls[1] > walls[0] * 1.5, "later rows block more")
	var vehicles: GDScript = load("res://scripts/vehicles.gd")
	for name: String in vehicles.ALL:
		for hard: float in [0.0, 0.5, 1.0]:
			for metres: int in [0, 1200, 9000]:
				var pace: float = vehicles.stats(name, 999999)["pace"]
				var base := Rules.speed_at(metres, hard)
				check(Rules.row_gap(base, pace, hard) / minf(base * pace * Rules.NITRO, Rules.SPEED_CAP) >= Rules.MIN_REACT - 0.001, name + " has time to react")

# XP, the perks it buys, what they do in a run, and what an old save becomes.
# Help is complete, and no screen is wider than its column in any language.
func _test_screens(game: Node) -> void:
	game.go_home()
	game.city_level = 1
	game.play()
	game.next_event = 1e9
	var before: int = game.total_coins
	game.distance = Progression.level_goal(1)
	game._check_rewards()
	game._check_rewards()
	check(game.city_level == 2 and game.total_coins >= before + Progression.LEVEL_REWARD, "reaching the goal completes a level, once")
	game._save()
	var saved: Node = load("res://scripts/main.gd").new()
	saved._load()
	check(saved.city_level == 2, "and the level is kept")
	saved.free()
	game.go_home()
	var legal := FileAccess.get_file_as_string("res://legal.txt")
	check("[" not in legal and "Harshit Bargujar" in legal, "the terms name the publisher")
	game.open_page("settings")
	var site: Button = game.hud.find_child("Website", true, false)
	check(site != null and "https://" + site.text == game.hud.WEBSITE, "settings link to the developer's website")
	game.back()
	game.open_page("help")
	var help: Array = game.hud.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	check("Swipe down in the air to land early" in help and "At a rail crossing, take the open lane" in help, "help covers swipe down and the crossing")
	var locale := TranslationServer.get_locale()
	var column: float = game.hud._screen.offset_right - game.hud._screen.offset_left
	for language: String in ["en", "hi", "mr", "bn", "ta"]:
		TranslationServer.set_locale(language)
		for page: String in ["help", "settings", "board", "legal", "upgrade", "home"]:
			game.page = page
			game._refresh()
			for i in 3:
				await process_frame
			check(game.hud._screen.size.x <= column + 0.5, "%s %s screen fits" % [language, page])
	TranslationServer.set_locale(locale)
	game.page = "home"
	game._refresh()

func _test_garage(game: Node) -> void:
	game.go_home()
	check(game.hud.updater._button.get_index() == 1, "the update button is above the name, clear of the vehicle")
	game.owned = ["Auto"]
	game.upgrades = {}
	game.tiers = {}
	game._set_vehicle("Auto")
	game.xp = 150
	game.open_page("upgrade")
	var buy: Button = game.hud.find_child("Buy_magnet", true, false)
	check(buy != null and not buy.disabled, "a perk can be bought from its screen")
	buy.pressed.emit()
	check(game.perk_level("magnet") == 1 and game.xp == 50, "it costs XP")
	game.buy_perk("magnet")
	check(game.perk_level("magnet") == 1 and game.xp == 50, "no level without the XP")
	game.back()
	check(game.page == "home", "upgrades lead home")
	game.xp = 100000
	for i in 8:
		game.buy_perk("heal")
	check(game.perk_level("heal") == Progression.PRICES.size(), "and stops at the top")
	game.buy_perk("tough")
	check(game.perk_level("tough") == 0, "only the vehicle's own perks are sold")
	game.next_vehicle(2)
	game.buy_perk("tough")
	check(game.vehicle == "Car" and not game.upgrades.has("Car"), "a locked vehicle is not upgraded")
	game.next_vehicle(-2)
	game.play()
	check(is_equal_approx(game.boosts.left.get("magnet", 0.0), Progression.MAGNET_SECONDS), "magnet at the start")
	check(game.tenths() == 16, "six levels raise the multiplier")
	game.next_event = 1e9
	game.distance = 1000.0
	game.run_coins = 10
	check(game.run_score() == 1760, "and the score")
	game._damage(50)
	game._mend(1.0)
	game._repair_left = 0.0
	game.boosts.clear()
	game.track.clear()
	game.track.next_row = 1e9
	game._physics_process(1.0)
	check(is_equal_approx(game.damage, 49.0 - game.REPAIR_RATE * 2.0), "quick repair drains damage faster")
	var xp_was: int = game.xp
	game.tiers = {}
	game.total_coins = game.REVIVE_COST
	game.crash()
	var earned: int = Progression.xp(int(game.distance))
	check(game.xp == xp_was + earned and earned > 0, "a run earns XP")
	game.revive()
	check(game.xp == xp_was, "and a continued run earns it once")
	game.go_home()
	game.owned = ["Auto", "E-rickshaw", "Car", "Bike"]
	game.upgrades = {"Car": {"tough": 2, "boost": 5}, "Bike": {"nitro": 3, "bonus": 2}}
	game.next_vehicle(2)
	game.play()
	game.boosts.clear()
	check(game.capacity() == 170.0, "toughness adds capacity")
	game._damage(150)
	check(game.state == game.State.RUNNING, "the car takes more than others could")
	game._damage(20)
	check(game.state == game.State.CRASHED, "until it is full")
	game.play()
	game.boosts.clear()
	game._on_boost("magnet")
	check(is_equal_approx(game.boosts.left["magnet"], Rules.BOOSTS["magnet"] * 1.5), "longer boosters")
	game.go_home()
	game.next_vehicle(1)
	game.play()
	check(is_equal_approx(game.boosts.left.get("nitro", 0.0), 3.0), "nitro at the start")
	game.distance = game.BONUS_EVERY
	game.run_coins = 0
	game._check_rewards()
	check(game.run_coins == game.BONUS_COINS + 2 * Progression.BONUS, "a bigger coin bonus")
	game.run_xp = 0
	xp_was = game.xp
	game.progress = {"coins": 1000}
	game._check_missions()
	check(game.xp >= xp_was + Progression.MISSION_XP and game.run_xp >= Progression.MISSION_XP, "missions earn XP")
	game._save()
	var reloaded: Node = load("res://scripts/main.gd").new()
	reloaded._load()
	check(reloaded.upgrades == game.upgrades and reloaded.xp == game.xp, "XP and perks are saved")
	reloaded.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.cfg.bak"))
	FileAccess.open("user://save.cfg", FileAccess.WRITE).store_string(
		'[player]\nbest=900\nowned=["Auto","Bike"]\nmileage={"Auto":6000}\nboard=[{"distance":900,"coins":50,"date":"d"}]\n')
	reloaded = load("res://scripts/main.gd").new()
	reloaded._load()
	check(reloaded.owned == ["Auto", "Bike"] and reloaded.best == 1400, "an old save keeps its vehicles and gets its best score")
	check(reloaded.lifetime() == 6000 and reloaded.xp == 0, "and its mileage")
	reloaded.free()

func _test_game() -> void:
	for file in ["user://save.cfg.bak", "user://save.cfg.tmp", "user://save.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	var game: Node = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var warmed := {}
	_materials(game, warmed, true)
	check(game.has_node("WarmUp"), "one of everything is drawn at load")
	check(game.state == game.State.HOME, "starts at home")
	for i in 10:
		await process_frame
	check(not game.has_node("WarmUp"), "and cleared away")
	_test_fixed_step(game)
	_test_warm_up(game, warmed)
	game.go_home()
	game.next_vehicle(1)
	check(game.vehicle == "E-rickshaw", "vehicle can be changed")
	game.play()
	check(game.state == game.State.HOME, "a locked vehicle cannot be driven")
	game.unlock_with_coins()
	check("E-rickshaw" not in game.owned, "no unlock without enough coins")
	game.total_coins = 1600
	game.unlock_with_coins()
	check("E-rickshaw" not in game.owned, "nor by coins alone")
	game.mileage = {"Auto": 5000}
	game.tiers = {"coins": 3}
	game.unlock_with_coins()
	check("E-rickshaw" in game.owned and game.total_coins == 100, "distance, missions and coins unlock a vehicle")
	game.mileage = {"Auto": 20000}
	game.tiers = {"coins": 10}
	game.total_coins = 6000
	game.next_vehicle(1)
	game.unlock_with_coins()
	# a level far off, so only the distance bonus pays here
	game.city_level = 500
	game.play()
	check(game.boosts.has("shield"), "the car starts with a shield")
	game.boosts.clear()
	game.distance = 60000.0
	game._check_rewards()
	check("Bike" not in game.owned and game.run_coins == game.BONUS_COINS, "distance pays a bonus and unlocks nothing by itself")
	game.move(-5)
	check(game.lane == 0, "lane is clamped")
	game.pause()
	check(game.state == game.State.PAUSED, "pauses")
	game.resume()
	for name: String in Rules.EVENTS:
		game.start_event(name)
		for i in 5:
			game.track.spawn_row(-40.0 - i * 10.0, name)
		await process_frame
	game.track.clear()
	game.boosts.start("shield")
	var cone: Node3D = game.track._place("cone", game.car.position, game.track.obstacles)
	game._on_hit(cone)
	check(game.state == game.State.RUNNING and not game.boosts.has("shield"), "shield absorbs one hit")
	game.safe_left = 0.0
	game.boosts.clear()
	game.run_coins = 30
	game.start_event("signal")
	game.lane = game.track.green_lane
	game._on_signal()
	check(game.run_coins == 40, "taking the green lane pays")
	game.lane = (game.track.green_lane + 1) % 3
	game._on_signal()
	check(game.run_coins == 20, "any other lane is fined")
	var cached: int = game.Look._done.size()
	for slice in game.world._slices:
		game.world._fill(slice)
	check(game.Look._done.size() == cached, "rebuilding scenery must not leak materials")
	for i in 100:
		game.world.scroll(5.0)
	check(range(game.world._far.size()).all(func(kind: int) -> bool:
		return game.world._places[kind].all(func(at: Transform3D) -> bool:
			var z: float = game.world._far[kind].position.z + at.origin.z
			return z <= 20.0 and z > 20.0 - game.world.FAR_STEP * (game.world.FAR_ROWS + 1))), "towers that pass go to the far end")
	_test_moves(game)
	_test_chase(game)
	game.distance = 100.0
	game.crash()
	check(game.state == game.State.CRASHED and game.hud.is_open(), "crash shows the menu")
	game._physics_process(game.CRASH_TIME)
	var flank: float = game.Vehicles.ALL[game.vehicle]["flank"]
	check(absf(game.car.rotation.z) > 1.2 and is_equal_approx(game.car.position.y, flank * absf(sin(game.car.rotation.z))) and game._camera.h_offset == 0.0, "the wreck lies on its side and the shake settles")
	game.play()
	check(game.state == game.State.RUNNING and game.distance == 0.0 and game.car.rotation == Vector3.ZERO, "play again resets")
	game.go_home()
	game.open_page("board")
	await process_frame
	game.back()
	check(game.page == "home", "the board leads home")
	for name in ["settings", "help"]:
		game.open_page(name)
		await process_frame
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(game.page == "settings", "back goes up one page")
	game.open_page("legal")
	await process_frame
	game.back()
	game.back()
	check(game.page == "home", "settings leads home")
	var gear: Button = game.hud.find_child("Gear", true, false)
	check(gear != null, "settings is reachable from home")
	for name in ["music", "sound"]:
		var was: bool = game.hud.switches[name]
		game.toggle(name)
		check(game.hud.switches[name] != was, name + " switches")
	check(not game.audio.music_on and AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "music has its own bus")
	game.toggle("sound")
	check(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Effects")) and not game.audio.music_on, "effects without music")
	game.hud.toast("Monsoon!")
	game.play()
	game.distance = 9000.0
	game.pause()
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(game.state == game.State.RUNNING, "back on pause resumes")
	game.pause()
	game.go_home()
	check(game.best == 9000, "a run left from pause is kept")
	game._save()
	var reloaded: Node = load("res://scripts/main.gd").new()
	reloaded._load()
	check(not reloaded.audio.music_on and reloaded.audio.sound_on, "switches are remembered")
	reloaded.free()
	FileAccess.open("user://save.cfg", FileAccess.WRITE).store_string("[player]\nbest=\"")
	reloaded = load("res://scripts/main.gd").new()
	reloaded._load()
	check(reloaded.best == 9000, "a damaged save falls back to the backup")
	reloaded.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.cfg.bak"))
	FileAccess.open("user://save.cfg", FileAccess.WRITE).store_string("[player]\nmuted=true\n")
	reloaded = load("res://scripts/main.gd").new()
	reloaded._load()
	check(not reloaded.audio.music_on and not reloaded.audio.sound_on, "a muted 0.1 save stays muted")
	reloaded.free()
	game.boosts.start("nitro")
	game.play()
	game.boosts.start("nitro")
	game.boosts.left["nitro"] = 0.001
	game._physics_process(0.05)
	check(game.safe_left > 0.5, "grace after nitro")
	var second := InputEventScreenDrag.new()
	second.index = 1
	second.position = Vector2(600, 600)
	var lane: int = game.lane
	game._unhandled_input(second)
	check(game.lane == lane, "a second finger does not steer")
	_test_pothole(game)
	_test_signals(game)
	_test_damage(game)
	await _test_screens(game)
	_test_garage(game)
	for file in ["user://save.cfg.bak", "user://save.cfg.tmp", "user://save.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func _fresh_run(game: Node) -> void:
	game.go_home()
	game.play()
	game.boosts.clear()
	game.next_event = 1e9
	game.track.clear()
	game.track.next_row = 1e9

# A pothole is a hole: it stays in the road, slows once and uses no shield.
func _test_pothole(game: Node) -> void:
	for held: String in ["", "shield", "nitro"]:
		_fresh_run(game)
		if held:
			game.boosts.start(held, 100.0)
		var hole: Node3D = game.track._place("pothole", Vector3(game.car.position.x, 0, -3), game.track.obstacles)
		var slows := 0
		for i in 30:
			var before: float = game.chase.stumble_left
			game.track.advance(1.0 / 60.0, 12.0, game.car.position, false)
			slows += int(game.chase.stumble_left > before)
		check(hole.position.x == game.car.position.x and hole.position.y == 0.0 and hole.rotation == Vector3.ZERO, "the pothole stays in the road " + held)
		check(game.state == game.State.RUNNING and slows == (0 if held == "nitro" else 1), "and slows once, shield or not; nitro flies over " + held)
		check(not held or game.boosts.has(held), "and uses up no " + held)

# Amber blinkers on a lane change, and a horn at a vehicle ahead.
func _test_signals(game: Node) -> void:
	_fresh_run(game)
	var left: Node3D = game.car.get_node("BlinkL")
	var right: Node3D = game.car.get_node("BlinkR")
	check(not left.visible and not right.visible, "indicators are off")
	game.move(1)
	var lit := 0
	var changes := 0
	var was := false
	for i in 90:
		game._drive(1.0 / 60.0)
		check(not left.visible, "only the side turned to blinks")
		lit += int(right.visible)
		changes += int(right.visible != was)
		was = right.visible
	check(lit > 15 and changes >= 4 and not right.visible, "the right indicator blinks, then stops")
	game.move(-1)
	game._drive(1.0 / 60.0)
	check(left.visible, "the left one too")
	game.crash()
	check(not left.visible, "a wreck stops signalling")
	_fresh_run(game)
	var horn: AudioStreamPlayer = game.audio.players["horn"]
	horn.stop()
	var taxi: Node3D = game.track._place("taxi", Vector3(game.Track.lane_x(0), 0, -10), game.track.obstacles)
	game._honk(0.1)
	check(not horn.playing, "no horn at another lane")
	taxi.position.x = game.car.position.x
	game._honk(0.1)
	check(horn.playing, "a horn at the vehicle ahead")
	horn.stop()
	game._honk(1.0)
	check(not horn.playing, "but not all the time")
	game._honk(game.HORN_GAP)
	check(horn.playing, "and again after a while")

# Wear comes from holes, barricades and smaller vehicles; a full bar is the police's catch.
func _test_damage(game: Node) -> void:
	check(Rules.wear("bike", 2) == Rules.RAM_WEAR and Rules.wear("rickshaw", 2) == Rules.FULL and Rules.wear("truck", 3) == Rules.FULL,
		"only a smaller vehicle can be rammed")
	check(Rules.wear("bike", 1) == Rules.FULL and Rules.wear("gate", 3) == Rules.FULL and Rules.wear("cone", 1) == 0, "the bike rams nothing")
	_fresh_run(game)
	game.vehicle = "Auto"
	var bike: Node3D = game.track._place("bike", game.car.position, game.track.obstacles)
	game._on_hit(bike)
	check(game.state == game.State.RUNNING and game.damage == 50.0 and bike.has_meta("flee"), "an auto knocks a bike away")
	check(game._smoke.emitting and game.chase.in_sight() and game.chase.close_left == 0.0, "it smokes and the police show, without a catch")
	for i in 3:
		game._on_hit(game.track._place("pothole", game.car.position, game.track.obstacles))
	check(game.state == game.State.CRASHED and game.caught and game.damage == 100.0, "potholes fill the bar and get you busted")
	_fresh_run(game)
	check(game.damage == 0.0, "a new run starts whole")
	for i in 3:
		game._on_hit(game.track._place("pothole", game.car.position, game.track.obstacles))
	check(game.damage == 75.0 and game.state == game.State.RUNNING, "three potholes are survived")
	game._on_coin()
	check(game.damage == 73.0, "a coin mends a little")
	game.pause()
	game._physics_process(20.0)
	check(game.damage == 73.0, "no repair while paused")
	game.resume()
	for i in int((game.REPAIR_AFTER - 0.5) * 60):
		game._physics_process(1.0 / 60.0)
	check(game.damage == 73.0, "no drain straight after a hit")
	for i in 16 * 60:
		game._physics_process(1.0 / 60.0)
	check(game.damage == 0.0 and not game._smoke.emitting, "then it drains away")
	game._damage(90)
	game.total_coins = game.REVIVE_COST
	game.crash()
	game.revive()
	check(game.damage == 0.0, "a continue starts whole")

# Rules move on 60 Hz ticks only; the engine draws between them, except across a jump.
func _test_fixed_step(game: Node) -> void:
	check(Engine.physics_ticks_per_second == 60 and root.get_tree().physics_interpolation, "60 Hz ticks, drawn smoothly")
	game.play()
	game.propagate_call("_process", [0.5])
	check(game.distance == 0.0, "a frame alone moves nothing")
	game._physics_process(1.0 / 60.0)
	check(game.distance > 0.0, "a tick drives")
	game.world._physics_process(0.0)
	var from: float = game.world.travel_at(0.0)
	game.world.scroll(1.0)
	check(is_equal_approx(game.world.travel_at(0.5), from + 0.5), "the road is drawn between ticks")
	# told only when a jump is to be drawn as a jump
	var script := GDScript.new()
	script.source_code = "extends Node3D\nvar resets := 0\nfunc _notification(what: int) -> void:\n\tif what == NOTIFICATION_RESET_PHYSICS_INTERPOLATION:\n\t\tresets += 1\n"
	script.reload()
	var probe: Node3D = script.new()
	game.add_child(probe)
	var jumps := {"a new run": game.play, "the home screen": game.go_home, "a continued run": func() -> void:
		game.play()
		game.total_coins = game.REVIVE_COST
		game.crash()
		probe.resets = 0
		game.revive()}
	for jump: String in jumps:
		probe.resets = 0
		jumps[jump].call()
		check(probe.resets > 0, jump + " does not smear")
	probe.free()

# Every material on the meshes under a node; shown_only skips hidden ones.
func _materials(node: Node, into: Dictionary, shown_only := false) -> void:
	if shown_only and node is Node3D and not node.visible:
		return
	var mesh: Mesh = null
	if node is MeshInstance3D or node is CPUParticles3D:
		mesh = node.mesh
	elif node is MultiMeshInstance3D:
		mesh = node.multimesh.mesh
	elif node is GPUParticles3D:
		mesh = node.draw_pass_1
		into[node.process_material] = true
	if mesh:
		for i in mesh.get_surface_count():
			into[mesh.surface_get_material(i)] = true
	for child in node.get_children():
		_materials(child, into, shown_only)

# Nothing a run can show may be a material the warm-up missed.
func _test_warm_up(game: Node, warmed: Dictionary) -> void:
	var used := {}
	game.play()
	for name: String in Rules.EVENTS:
		game.track.clear()
		game.start_event(name)
		for i in 20:
			game.track.spawn_row(-40.0 - i * 10.0, name)
		_materials(game.track, used)
	game._damage(50)
	game._on_coin()
	game.crash()
	game.world.set_tunnel(Rules.ZONE_LENGTH)
	for zone in Rules.ZONES.size():
		game.world.set_zone(zone)
		for i in 40:
			game.world.scroll(game.world.SEGMENT)
			_materials(game.world, used)
	_materials(game, used)
	var missed := used.keys().filter(func(m: Material) -> bool: return not warmed.has(m))
	check(missed.is_empty(), "%d materials are first seen mid-run" % missed.size())

# Swiping off the road, the police and mastery.
func _test_chase(game: Node) -> void:
	game.go_home()
	game.play()
	game.boosts.clear()
	game.next_event = 1e9
	game.move(1)
	game.move(1)
	check(game.lane == 2 and game.state == game.State.RUNNING and game.chase.pace() < 1.0, "swiping off the road stumbles")
	for i in 60:
		game._physics_process(0.02)
		game.track.clear()
	check(game.police.visible and game.police.position.z < game.POLICE_FAR_Z, "the police close in")
	game.move(1)
	check(game.state == game.State.CRASHED and game.caught, "twice gets you busted")
	for i in 100:
		game._physics_process(0.02)
	check(absf(game.police.position.z - 1.0) < 0.1, "they pull up alongside")
	check(game.mileage.get(game.vehicle, 0) > 0, "the run counts toward mastery")
	game.play()
	game.boosts.clear()
	game._on_hit(game.track._place("cone", game.car.position, game.track.obstacles))
	check(game.state == game.State.RUNNING and game.chase.pace() < 1.0, "a cone trips the player up")
	for i in 40:
		game.chase.tick(0.02)
	game._on_hit(game.track._place("pothole", game.car.position, game.track.obstacles))
	check(game.state == game.State.RUNNING and not game.caught, "potholes and cones only slow you")
	game.damage = 0.0
	var broken: Node3D = game.track._place("barricade", game.car.position, game.track.obstacles)
	game._on_hit(broken)
	check(game.state == game.State.RUNNING and game.damage == Rules.WEAR["barricade"], "a barricade only damages")
	check(not broken.visible, "and breaks into planks")
	for i in ceili(game.capacity() / Rules.WEAR["barricade"]) - 1:
		game._on_hit(game.track._place("barricade", game.car.position, game.track.obstacles))
	check(game.state == game.State.CRASHED, "more of them finish the vehicle")
	var clears := func(name: String) -> bool: return pow(game.Vehicles.ALL[name]["hop"], 2) / (2 * 27.0) > Rules.OBSTACLES["barricade"]["top"]
	check(clears.call("Bike") and clears.call("Auto") and not clears.call("Car"), "all but the car can hop a barricade")
	# auto hop clears what it jumps for, and the jump is the same at 20 and 60 frames a second
	for fps: int in [20, 60]:
		for name: String in ["Auto", "Car"]:
			var kind: String = "barricade" if name == "Auto" else "cone"
			var hop: float = game.Vehicles.ALL[name]["hop"]
			var rise := 0.0
			var height := 0.0
			var z := -12.0
			var velocity := 0.0
			var clean := true
			var dt := 1.0 / fps
			while z < 3.0:
				var half: float = Rules.OBSTACLES[kind]["half"]
				if velocity == 0.0 and height == 0.0 and (-z - half - 0.8) / Rules.START_SPEED < 0.18 and -z > half:
					velocity = hop
				if velocity != 0.0 or height > 0.0:
					velocity -= 27.0 * dt
					height = maxf(height + velocity * dt + 13.5 * dt * dt, 0.0)
				z += Rules.START_SPEED * dt
				if absf(z) < half + 0.8 and Rules.hits(kind, height):
					clean = false
				rise = maxf(rise, height)
			check(clean, "%s hops a %s at %d fps (rose %.2f)" % [name, kind, fps, rise])
	game.play()
	game.next_event = 1e9
	game.boosts.start("shield", 100.0)
	var held: float = game.boosts.left["shield"]
	game.boosts.start("shield")
	check(game.boosts.left["shield"] == held, "a pickup never shortens a shield")
	game.boosts.clear()
	var bank: int = game.total_coins
	game.run_coins = 0
	game._fine(20)
	check(game.total_coins == bank and game.chase.in_sight(), "a fine never takes savings")
	# a day on the road: 3.5 minutes, no jumps in the light, and every event can happen at some time
	check(Rules.CYCLE == 210.0 and Rules.time_of_day(10.0) == "day" and Rules.time_of_day(150.0) == "night", "a day takes three and a half minutes")
	var before := Rules.light_at(0.0)
	var smooth := true
	for i in 2200:
		var light := Rules.light_at(i * 0.1)
		smooth = smooth and light.distance_to(before) < 0.02
		before = light
	check(smooth, "light never jumps")
	var Stages: GDScript = load("res://scripts/stages.gd")
	for name: String in Rules.EVENTS:
		check(name == "bonus" or name in Stages.TABLE, name + " has a stage")
	var clock_fits := true
	for stage in range(1, 25):
		var hour: String = Rules.time_of_day((stage - 1) * Rules.STAGE_SECONDS + Stages.EVENT_AT)
		var due: String = Stages.event(stage)
		clock_fits = clock_fits and (due not in ["police", "checkpoint"] or hour == "night") and (due != "vip" or hour == "day")
	check(clock_fits, "police work nights, convoys drive by day")
	check(Stages.TABLE.size() * Rules.STAGE_SECONDS >= 600.0, "a run has ten minutes of stages")
	var mix := RandomNumberGenerator.new()
	mix.seed = 5
	var holes := {"": 0, "Basti": 0}
	var wheels := {"": 0, "Basti": 0}
	for district: String in holes:
		for i in 2000:
			for kind: String in Rules.make_row(mix, "", district).values():
				holes[district] += int(kind == "pothole")
				wheels[district] += int(kind in Rules.TRAFFIC)
	check(holes["Basti"] > holes[""] and wheels["Basti"] < wheels[""] / 2, "the basti has more potholes and less traffic")
	# fairness: from any lane to any other between two rows, for every vehicle, dry or wet
	var unfair := []
	for name: String in game.Vehicles.ALL:
		var stats: Dictionary = game.Vehicles.stats(name, 100000)
		for metres in [0, 600, 1200, 5000]:
			var base := Rules.speed_at(metres)
			var real := minf(base * stats["pace"] * Rules.NITRO, Rules.SPEED_CAP)
			var between: float = Rules.row_gap(base, stats["pace"]) / real
			# the longest thing in one lane has to pass before the vehicle can cross that lane
			var passing: float = (Rules.OBSTACLES["truck"]["half"] + 0.8) / (real * Rules.PACE[0])
			var crossing: float = 2 * Rules.LANE_WIDTH / stats["steer"]
			if between < Rules.MIN_REACT - 0.001 or between - 2 * passing < crossing - 0.1:
				unfair.append("%s at %d m" % [name, metres])
	check(unfair.is_empty(), "every row can be reached from the last: " + ", ".join(unfair))
	for kind: String in Rules.OBSTACLES:
		if kind == "pothole":
			continue
		var model: Node3D = game.Track.SCENES[kind].instantiate()
		var length := 0.0
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			length = maxf(length, (mesh.transform * mesh.get_aabb()).size.z)
		check(absf(length / 2 - Rules.OBSTACLES[kind]["half"]) < 0.2, "%s is hit where it is drawn (%.2f)" % [kind, length / 2])
		model.free()
	var lanes := 0
	for i in 100:
		lanes += int(game.world.is_gully(i * Rules.ZONE_LENGTH / 100.0))
	check(lanes > 10 and lanes < 50 and not game.world.is_gully(10.0), "part of each district is gully")
	for asked: String in ["signal", "portal", "crossing"]:
		game.play()
		game.track.clear()
		game.track.start_event(asked)
		var wanted: int = game.track._wanted_lane()
		var blocked := false
		for i in 60:
			blocked = blocked or game.track.spawn_row(-80.0, "police").has(wanted)
		check(wanted >= 0 and not blocked, "the lane a %s asks for stays clear" % asked)
	_test_nothing_vanishes(game)
	_test_crossing(game)
	var cached: int = 0
	game.track.start_event("signal")
	cached = game.Look._done.size()
	game.track.start_event("signal")
	check(game.Look._done.size() == cached, "another red light makes no new materials")
	game.play()
	game.world.set_time(150.0)
	game.audio.set_night(1.0)
	game.go_home()
	check(game.audio.players["night"].volume_db < -50.0, "no crickets on the home screen")
	game.play()
	game.pause()
	var goal_words: String = game.mission_lines()[0][0]
	check(game.hud.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == goal_words), "the pause screen lists the missions")
	game.go_home()
	game.play()
	game.start_event("bonus")
	game.event_left -= 1.0
	check(game.event_part() < 1.0, "the bonus road timer moves from the first second")
	game.run_coins = 5
	check(game._fine(20) == 5 and game._fine(20) == 0, "a fine says what it really took")
	game.go_home()
	var goals := {}
	var tiers := {}
	var reached: Array = game.Missions.check({"metres": 700, "coins": 5}, tiers, goals)
	check(reached == ["metres"] and tiers["metres"] == 1, "a mission pays once")
	check(game.Missions.check({"metres": 900}, tiers, goals).is_empty(), "and not twice in a run")
	game.play()
	game.total_coins = 500
	game.distance = 400.0
	var runs: int = game.scores.top().size()
	game.crash()
	check(game.can_revive(), "a crash can be continued")
	game.revive()
	check(game.state == game.State.RUNNING and game.total_coins == 400 and game.scores.top().size() == runs, "continuing costs coins and counts the run once")
	game.crash()
	check(not game.can_revive(), "only one continue a run")
	game.page = "home"
	game.go_home()
	game.play()
	game.day_clock = Stages.EVENT_AT
	game._update_event(0.02)
	check(game.event == "" and game.next_event == Stages.EVENT_AT + Rules.STAGE_SECONDS, "the first stage is for learning")
	game.day_clock = Rules.STAGE_SECONDS + Stages.EVENT_AT
	game._update_event(0.02)
	check(game.stage == 2 and game.event == "festival", "the second stage is a festival")
	game.start_event("portal")
	game._on_boost("portal")
	check(game.event == "bonus" and game.track.obstacles.is_empty() and game.event_left == game.BONUS_SECONDS, "a portal leads to the bonus road")
	game.play()
	game.boosts.clear()
	game.distance = game.CLEAN_METRES
	game._update_event(0.02)
	check(game.boosts.has("shield"), "clean driving earns a shield")
	var engines := {}
	for name: String in game.Vehicles.ALL:
		game.audio.set_engine(name)
		engines[game.audio.players["engine"].stream] = true
	check(engines.size() == game.Vehicles.ALL.size(), "every vehicle sounds different")
	game.audio.set_engine(game.vehicle)
	game.play()
	game.next_event = 1e9
	# swipes work all over the screen, also over the first-run guide
	for swipe: Array in [[Vector2(360, 1100), Vector2(-80, 0), 0], [Vector2(360, 1100), Vector2(80, 0), 1], [Vector2(150, 1100), Vector2(80, 0), 2]]:
		var press := InputEventScreenTouch.new()
		press.position = swipe[0]
		press.pressed = true
		root.push_input(press, true)
		var drag := InputEventScreenDrag.new()
		drag.position = swipe[0] + swipe[1]
		root.push_input(drag, true)
		press = InputEventScreenTouch.new()
		press.position = drag.position
		root.push_input(press, true)
		check(game.lane == swipe[2], "a swipe changes to lane %d" % swipe[2])
	for name: String in ["Auto", "E-rickshaw", "Bike"]:
		var body: Node3D = game.Vehicles.ALL[name]["scene"].instantiate()
		check(body.find_child("head", true, false) != null, name + " driver can look back")
		body.free()
	game.play()
	check(not game.caught and game.police.visible, "a new run starts with them behind again")

# A red light or portal appearing takes nothing off the road, and its lane is still clear on arrival.
func _test_nothing_vanishes(game: Node) -> void:
	for asked: String in ["signal", "portal", "crossing"]:
		game.track.clear()
		var ahead: Array = []
		for lane in Rules.LANES:
			ahead.append(game.track._place("taxi", Vector3(game.Track.lane_x(lane), 0, -60.0 - lane * 30.0), game.track.obstacles, Rules.PACE[lane]))
		game.track.start_event(asked)
		check(ahead.all(func(n: Node3D) -> bool: return n in game.track.obstacles), "nothing vanishes when a %s appears" % asked)
		var wanted: int = game.track._wanted_lane()
		var mark: Node3D = (game.track.items if asked == "portal" else game.track.signals_ahead).filter(func(n: Node3D) -> bool: return n.has_meta("lane"))[0]
		var clear := true
		var through := false
		while mark.position.z < 0.0:
			game.track.advance(0.05, Rules.MAX_SPEED, Vector3(100, 0, 0), false)
			for node: Node3D in ahead:
				if node in game.track.obstacles:
					var shut: bool = absf(node.position.x - game.Track.lane_x(wanted)) > 0.1
					through = through or (asked == "crossing" and shut and node.position.z < mark.position.z)
					clear = clear and not (not shut and mark.position.z > -12.0 and absf(node.position.z - mark.position.z) < 6.0)
		check(clear, "the lane a %s asks for is clear on arrival" % asked)
		check(not through, "no traffic drives through a shut gate")

# A shut crossing is passed by steering: the open lane is safe, the others end the run.
func _test_crossing(game: Node) -> void:
	for lane in Rules.LANES:
		game.go_home()
		game.play()
		game.boosts.clear()
		game.next_event = 1e9
		game.track.clear()
		game.start_event("crossing")
		var open: int = game.track._wanted_lane()
		var gates: Array = game.track.obstacles.filter(func(n: Node3D) -> bool: return n.get_meta("kind") == "gate")
		check(open >= 0 and gates.size() == Rules.LANES - 1, "a crossing leaves one lane open")
		check(game.track.spawn_row(-100.0, "crossing").is_empty(), "nothing comes from beyond a shut crossing")
		game.lane = lane
		game.car.position.x = game.Track.lane_x(lane)
		for i in 200:
			if game.state == game.State.RUNNING:
				game.track.advance(0.05, Rules.MAX_SPEED, game.car.position, false)
		check((game.state == game.State.RUNNING) == (lane == open), "crossing in lane %d, open lane %d" % [lane, open])
	game.go_home()
	game.play()
	game.next_event = 1e9

# Jump, slam and the car carrier.
func _test_moves(game: Node) -> void:
	game.go_home()
	game.play()
	# the car starts with a shield, which would hide a crash
	game.boosts.clear()
	game.next_event = 1e9
	game.jump()
	check(not game.grounded, "jumps")
	for i in 6:
		game._drive(0.02)
	game.slam()
	check(game.jump_velocity < 0.0, "swipe down in the air slams")
	game.jump()
	var bounced := false
	for i in 8:
		game._drive(0.02)
		bounced = bounced or game.jump_velocity > 0.0
	check(bounced, "a jump asked for just before landing happens on landing")
	for i in 60:
		game._drive(0.02)
	check(game.grounded and game.height == 0.0, "lands")
	# drive at a carrier at two frame rates and in both directions
	for step: float in [1.0 / 60.0, 1.0 / 20.0]:
		game.track.clear()
		game.safe_left = 0.0
		var truck: Node3D = game.track._place("carrier", Vector3(game.car.position.x, 0, -12), game.track.obstacles)
		var climbed := 0.0
		while truck.position.z < 6.0 and game.state == game.State.RUNNING:
			game._drive(step)
			climbed = maxf(climbed, game.height)
			game.track.advance(step, Rules.MAX_SPEED, game.car.position, false)
		check(game.state == game.State.RUNNING and climbed > Rules.DECK_HEIGHT - 0.05, "rides up the carrier at %d fps" % roundi(1.0 / step))
		for i in 60:
			game._drive(0.02)
		check(game.grounded and game.height == 0.0, "drops back to the road")
	# from the side, at road level, it is a wall
	game.track.clear()
	game.safe_left = 0.0
	game.track._place("carrier", Vector3(game.car.position.x, 0, 0), game.track.obstacles)
	game._drive(0.02)
	game.track.advance(0.02, Rules.START_SPEED, game.car.position, false)
	check(game.state == game.State.CRASHED, "hitting a carrier from the side crashes")
	game.play()

# Runs the game: states, input, the player's vehicle, scoring and events.
extends Node3D

const Rules := preload("res://scripts/rules.gd")
const Audio := preload("res://scripts/audio.gd")
const World := preload("res://scripts/world.gd")
const Quality := preload("res://scripts/quality.gd")
const Hud := preload("res://scripts/hud.gd")
const Track := preload("res://scripts/track.gd")
const Chase := preload("res://scripts/chase.gd")
const Boosts := preload("res://scripts/boosts.gd")
const Vehicles := preload("res://scripts/vehicles.gd")
const Look := preload("res://scripts/look.gd")
const Effects := preload("res://scripts/effects.gd")
const Scores := preload("res://scripts/scores.gd")
const Progression := preload("res://scripts/progression.gd")
const I18n := preload("res://scripts/i18n.gd")
const Update := preload("res://scripts/update.gd")
const HOME_Z := -4.0
const CAMERA_AT := Vector3(0, 4.7, 7.2)
const BONUS_EVERY := 500.0
const BONUS_COINS := 20
const UNTIL_HIT := 1e9
const SAVE_PATH := "user://save.cfg"
const EVENT_NAMES := {"monsoon": "Monsoon!", "coins": "Coin festival!", "police": "Police checkpoint", "vip": "VIP convoy",
	"signal": "Red light! Take the green lane", "diversion": "Road work: lane closed", "festival": "Festival!", "checkpoint": "Barricade checkpoint", "portal": "Portal ahead!", "bonus": "Bonus road!",
	"crossing": "Train! Take the open lane"}
const EVENT_SECONDS := 11.0

enum State { HOME, RUNNING, PAUSED, CRASHED }
# a jump asked for just before landing still happens
const JUMP_BUFFER := 0.15
const SLAM_SPEED := 14.0
const CRASH_TIME := 0.9
# radians a wreck rolls onto its side
const CRASH_ROLL := 1.45
# finger travel that turns a tap into a swipe
const SWIPE := 36.0
# where the police car rides: just in view behind, or left far back
const POLICE_CLOSE_Z := 5.0
const POLICE_FAR_Z := 16.0
const REVIVE_COST := 100
const Stages := preload("res://scripts/stages.gd")
# this far without a knock earns a shield
const CLEAN_METRES := 700.0
const BONUS_SECONDS := 15.0
# seconds without a hit until wear starts to drain, how fast it drains, and what a coin mends
const REPAIR_AFTER := 6.0
const REPAIR_RATE := 5.0
const COIN_REPAIR := 2.0
const SHAKE_FOR := 0.35
# share of its capacity from which a damaged vehicle smokes
const SMOKING := 0.5
const BLINK_FOR := 1.0
const BLINK_PERIOD := 0.3
# the automatic horn sounds no more often than this
const HORN_GAP := 4.0
const Missions := preload("res://scripts/missions.gd")
const POLICE := preload("res://models/police.glb")

var state := State.HOME
var audio := Audio.new()
var world := World.new()
var hud := Hud.new()
var track := Track.new()
var boosts := Boosts.new()
var chase := Chase.new()
# metres ever driven in each vehicle, which levels it up; together they open new vehicles
var mileage := {}
# vehicle -> {perk: level bought}
var upgrades := {}
var xp := 0
# the city level being played for; it opens the next one when its distance is driven
var city_level := 1
# the level this run started on
var run_level := 1
var level_done := false
# XP this run has earned so far
var run_xp := 0
var police: Node3D
var caught := false
# a barricade has been driven through: one more wrecks the vehicle
var damage := 0.0
var _shake_left := 0.0
var _repair_left := 0.0
var _blink_side := 0
var _blink_left := 0.0
var _horn_left := 0.0
# mission kind -> how often it has been finished (saved), and this run's counts
var tiers := {}
var progress := {}
var _done := {}
var revived := false
# what the board looked like before this crash, so a continued run is only counted once
var _before := {}
var effects := Effects.new()
var _crash_fov := 42.0
var _smoke: CPUParticles3D
var _skid := 0.0
var _level_before := 0
var _beacon: OmniLight3D
var car: Node3D
# the vehicle on screen; on the home screen it may be a locked one being looked at
var vehicle := "Auto"
var chosen := "Auto"
var owned: Array = ["Auto"]
# which menu is open: home, settings, legal or board
var page := "home"
# half way through each zone, so it does not fight with the zone announcement
var next_bonus := BONUS_EVERY / 2
var lane := 1
var height := 0.0
var jump_velocity := 0.0
var distance := 0.0
var clock := 0.0
# seconds driven in this run, which is what turns day into night
var day_clock := 0.0
var run_coins := 0
var total_coins := 0
var streak := 0
var streak_left := 0.0
# best score
var best := 0
var scores := Scores.new()
var last_rank := -1
var event := ""
var event_left := 0.0
# seconds into the run at which the next stage event starts
var next_event := Stages.EVENT_AT
var stage := 1
var _clean_from := 0.0
var safe_left := 0.0
var _lane_changed_at := -10.0
var _touch_start := Vector2.ZERO
var _swiped := false
var _finger := 0
var grounded := true
var _jump_wanted := 0.0
var _crash_left := 0.0
var _camera: Camera3D
var _sparks: CPUParticles3D

func _ready() -> void:
	I18n.install()
	_load()
	for node in [world, track, audio, hud, effects]:
		add_child(node)
	add_child(Quality.new(world))
	hud.updater = Update.new()
	add_child(hud.updater)
	# the screens animate every frame, not every tick
	hud.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	audio.apply_switches()
	for name: String in Vehicles.ALL:
		Look.apply(Vehicles.ALL[name]["scene"])
	_camera = Camera3D.new()
	_camera.position = CAMERA_AT
	_camera.rotation_degrees = Vector3(-21.5, 0, 0)
	# keep the three lanes in view on tall and wide phones alike
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 42
	add_child(_camera)
	_build_sparks()
	_build_smoke()
	_build_police()
	_set_vehicle(vehicle)
	hud.play_pressed.connect(play)
	hud.home_pressed.connect(go_home)
	hud.pause_pressed.connect(pause)
	hud.resume_pressed.connect(resume)
	hud.switch_pressed.connect(toggle)
	hud.page_pressed.connect(open_page)
	hud.back_pressed.connect(back)
	hud.unlock_pressed.connect(unlock_with_coins)
	hud.upgrade_pressed.connect(buy_perk)
	hud.revive_pressed.connect(revive)
	hud.vehicle_pressed.connect(next_vehicle)
	hud.language_pressed.connect(next_language)
	hud.tapped.connect(audio.play.bind("click"))
	track.obstacle_hit.connect(_on_hit)
	track.coin_taken.connect(_on_coin)
	track.boost_taken.connect(_on_boost)
	track.sound_wanted.connect(audio.play)
	track.signal_passed.connect(_on_signal)
	_tell_hud_switches()
	go_home()
	_warm_up()

# Draws one of everything behind a cover, so no shader compiles in the middle of a run.
func _warm_up() -> void:
	var all := Node3D.new()
	all.name = "WarmUp"
	all.position = Vector3(0, 0, -10)
	add_child(all)
	var cover := CanvasLayer.new()
	cover.layer = 100
	var blank := ColorRect.new()
	blank.color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	blank.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(blank)
	all.add_child(cover)
	world.warm_up(all)
	track.warm_up(all)
	all.add_child(Vehicles.blinker())
	for particles: CPUParticles3D in [_sparks, _smoke] + effects.get_children():
		var copy: CPUParticles3D = particles.duplicate()
		all.add_child(copy)
		copy.position = Vector3.ZERO
		copy.emitting = true
	var lamp := OmniLight3D.new()
	lamp.position.y = 2.0
	lamp.omni_range = 12.0
	all.add_child(lamp)
	# a lamp nearby needs its own variant of each shader, so draw with it and without
	for lit: bool in [true, false]:
		lamp.visible = lit
		for i in 3:
			await get_tree().process_frame
	all.queue_free()

func _load() -> void:
	var cfg := ConfigFile.new()
	var locale := OS.get_locale_language()
	# a damaged or missing save falls back to the one before it
	var loaded := cfg.load(SAVE_PATH) == OK
	if not loaded:
		cfg = ConfigFile.new()
		loaded = cfg.load(SAVE_PATH + ".bak") == OK
	if loaded:
		best = cfg.get_value("player", "best", 0)
		total_coins = cfg.get_value("player", "coins", 0)
		scores.load_boards(cfg.get_value("player", "boards", {Scores.ALL: cfg.get_value("player", "board", [])}))
		# an older save holds the best distance here, which its best run's score can only raise
		if not scores.top().is_empty():
			best = maxi(best, scores.top()[0]["score"])
		upgrades = cfg.get_value("player", "upgrades", upgrades)
		xp = cfg.get_value("player", "xp", xp)
		city_level = cfg.get_value("player", "level", city_level)
		# "muted" is the single switch of version 0.1
		var muted: bool = cfg.get_value("player", "muted", false)
		audio.music_on = cfg.get_value("player", "music", not muted)
		audio.sound_on = cfg.get_value("player", "sound", not muted)
		vehicle = cfg.get_value("player", "vehicle", vehicle)
		owned = cfg.get_value("player", "owned", owned)
		mileage = cfg.get_value("player", "mileage", mileage)
		tiers = cfg.get_value("player", "missions", tiers)
		locale = cfg.get_value("player", "locale", locale)
	if not Vehicles.ALL.has(vehicle) or vehicle not in owned:
		vehicle = "Auto"
	chosen = vehicle
	TranslationServer.set_locale(locale if locale in I18n.LOCALES else "en")

func _save() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "best", best)
	cfg.set_value("player", "coins", total_coins)
	cfg.set_value("player", "boards", scores.boards)
	cfg.set_value("player", "music", audio.music_on)
	cfg.set_value("player", "sound", audio.sound_on)
	cfg.set_value("player", "vehicle", chosen)
	cfg.set_value("player", "owned", owned)
	cfg.set_value("player", "mileage", mileage)
	cfg.set_value("player", "missions", tiers)
	cfg.set_value("player", "upgrades", upgrades)
	cfg.set_value("player", "xp", xp)
	cfg.set_value("player", "level", city_level)
	cfg.set_value("player", "locale", TranslationServer.get_locale().left(2))
	# written beside the save and swapped in, so a kill mid-write loses nothing
	var files := DirAccess.open("user://")
	if cfg.save(SAVE_PATH + ".tmp") != OK or not files:
		push_warning("could not save progress")
		return false
	var check := ConfigFile.new()
	if check.load(SAVE_PATH) == OK:
		files.rename(SAVE_PATH, SAVE_PATH + ".bak")
	return files.rename(SAVE_PATH + ".tmp", SAVE_PATH) == OK

func _set_vehicle(name: String) -> void:
	vehicle = name
	if car:
		car.queue_free()
	car = Vehicles.ALL[name]["scene"].instantiate()
	Vehicles.add_headlights(car)
	Vehicles.add_indicators(car, name)
	add_child(car)
	if state == State.HOME:
		car.position.z = HOME_Z
	car.reset_physics_interpolation()

func next_vehicle(step: int) -> void:
	if state != State.HOME:
		return
	var names: Array = Vehicles.ALL.keys()
	_set_vehicle(names[posmod(names.find(vehicle) + step, names.size())])
	if vehicle in owned:
		chosen = vehicle
		_save()
	_refresh()

func unlock(name: String) -> void:
	if name in owned:
		return
	owned.append(name)
	if name == vehicle:
		chosen = name
	_save()

func unlock_with_coins() -> void:
	if state != State.HOME or vehicle in owned or not Progression.can_unlock(vehicle, lifetime(), missions_done(), total_coins):
		return
	total_coins -= Progression.UNLOCK[vehicle]["coins"]
	unlock(vehicle)
	audio.play("record")
	_refresh()

func buy_perk(perk: String) -> void:
	var price := Progression.price(perk_level(perk))
	if state != State.HOME or vehicle not in owned or perk not in Progression.PERKS[vehicle] or price == 0 or xp < price:
		return
	xp -= price
	var levels: Dictionary = upgrades.get(vehicle, {})
	levels[perk] = perk_level(perk) + 1
	upgrades[vehicle] = levels
	_save()
	audio.play("record")
	_refresh()

func perk_level(perk: String) -> int:
	return upgrades.get(vehicle, {}).get(perk, 0)

# damage the vehicle takes before it is busted
func capacity() -> float:
	return Progression.CAPACITY[vehicle] + Progression.TOUGH * perk_level("tough")

func perk_levels() -> int:
	return upgrades.get(vehicle, {}).values().reduce(func(sum: int, level: int) -> int: return sum + level, 0)

# the score multiplier, in tenths
func tenths() -> int:
	return Progression.tenths(perk_levels(), Rules.stage_at(day_clock))

func run_score() -> int:
	return Progression.score(int(distance), run_coins, tenths())

# metres driven in all vehicles together
func lifetime() -> int:
	return mileage.values().reduce(func(sum: int, metres: int) -> int: return sum + metres, 0)

func missions_done() -> int:
	return tiers.values().reduce(func(sum: int, tier: int) -> int: return sum + tier, 0)

func open_page(name: String) -> void:
	if state == State.HOME:
		page = name
		_refresh()

# Back from a menu page to where it was opened from.
func back() -> void:
	page = "settings" if page in ["legal", "help"] else "home"
	_refresh()

# Redraws whichever menu is open.
func _refresh() -> void:
	if state == State.PAUSED:
		hud.show_pause(mission_lines())
	if state != State.HOME:
		return
	match page:
		"board":
			hud.show_board(scores, last_rank)
		"settings":
			hud.show_settings(TranslationServer.get_locale().left(2), build_name())
		"legal":
			hud.show_legal()
		"help":
			hud.show_help()
		"upgrade":
			var rows: Array = Progression.PERKS[vehicle].map(func(perk: String) -> Dictionary:
				return {"perk": perk, "name": Progression.PERK_NAMES[perk], "level": perk_level(perk), "price": Progression.price(perk_level(perk))})
			hud.show_upgrades(xp, vehicle, Progression.PRICES.size(), rows)
		_:
			var stats: Dictionary = Vehicles.ALL[vehicle]
			var metres: int = mileage.get(vehicle, 0)
			var level := Vehicles.level(metres)
			hud.show_home(best, total_coins, {"name": vehicle, "owned": vehicle in owned, "perk": stats["perk"],
				"level": level, "metres": metres, "next": Vehicles.LEVEL_AT[level] if level < Vehicles.LEVEL_AT.size() else 0,
				"gain": Vehicles.GAIN_TEXT[stats["upgrades"][level]] if level < Vehicles.LEVEL_AT.size() else "",
				"minus": stats["minus"], "bars": Vehicles.bars(_stats()), "needs": Progression.UNLOCK[vehicle],
					"driven": lifetime(), "done": missions_done(), "city": [city_level, Progression.level_goal(city_level)]})

# Version, then the date and commit that scripts/build-android.sh wrote.
func build_name() -> String:
	var built := FileAccess.get_file_as_string("res://build.txt").strip_edges()
	return (str(ProjectSettings.get_setting("application/config/version")) + "  " + built).strip_edges()

func next_language() -> void:
	TranslationServer.set_locale(I18n.next(TranslationServer.get_locale().left(2)))
	_save()
	_refresh()

func _reset() -> void:
	_camera.h_offset = 0.0
	_camera.v_offset = 0.0
	track.clear()
	boosts.clear()
	day_clock = 0.0
	world.reset()
	audio.set_night(0.0)
	audio.stop("rain")
	lane = 1
	height = 0.0
	jump_velocity = 0.0
	distance = 0.0
	run_coins = 0
	run_xp = 0
	run_level = city_level
	level_done = false
	streak = 0
	last_rank = -1
	grounded = true
	_jump_wanted = 0.0
	_crash_left = 0.0
	_skid = 0.0
	caught = false
	police.visible = false
	police.position = Vector3(0, 0, POLICE_FAR_Z)
	event = ""
	next_event = Stages.EVENT_AT
	stage = 1
	_clean_from = 0.0
	damage = 0.0
	_shake_left = 0.0
	revived = false
	progress = {}
	_done = {}
	if _smoke:
		_smoke.emitting = false
	safe_left = 0.0
	_horn_left = 0.0
	next_bonus = BONUS_EVERY / 2
	car.position = Vector3.ZERO
	_right_car()
	_camera.position = CAMERA_AT
	_camera.fov = 42

# Stands the vehicle up again with its springs at rest.
func _right_car() -> void:
	car.rotation = Vector3.ZERO
	car.scale = Vector3.ONE
	for meta in ["sway", "landed"]:
		car.remove_meta(meta)
	_stop_blinking()

func go_home() -> void:
	if state == State.PAUSED:
		_record_run()
	_reset()
	state = State.HOME
	audio.stop("engine")
	audio.stop("music")
	car.position.z = HOME_Z
	# a jump across the map, not a drive: draw nothing in between
	reset_physics_interpolation()
	page = "home"
	_refresh()

func play() -> void:
	if vehicle not in owned:
		return
	_reset()
	if vehicle == "Car":
		boosts.start("shield", UNTIL_HIT)
	for start: Array in [["magnet", Progression.MAGNET_SECONDS], ["nitro", Progression.NITRO_SECONDS]]:
		if perk_level(start[0]):
			boosts.start(start[0], start[1] * perk_level(start[0]) / Rules.BOOSTS[start[0]])
	chase.start()
	police.position.z = POLICE_CLOSE_Z
	police.visible = true
	_run()
	_start_sounds()
	audio.play("siren")

func _start_sounds() -> void:
	audio.set_engine(vehicle)
	audio.play("engine")
	audio.play("music")
	if event == "monsoon":
		audio.play("rain")

func _stop_sounds() -> void:
	for sound in ["engine", "music", "rain"]:
		audio.stop(sound)

func _run() -> void:
	state = State.RUNNING
	# a new or continued run moves things in one jump
	reset_physics_interpolation()
	_show_score()
	hud.show_run()

func _show_score() -> void:
	hud.set_score(run_score(), int(distance), tenths(), run_coins, Rules.multiplier(streak))

func pause() -> void:
	if state == State.RUNNING:
		state = State.PAUSED
		_save()
		_stop_sounds()
		hud.show_pause(mission_lines())

func resume() -> void:
	if state == State.PAUSED:
		_run()
		_start_sounds()

# The music and sound switches.
func toggle(name: String) -> void:
	match name:
		"music":
			audio.music_on = not audio.music_on
		"sound":
			audio.sound_on = not audio.sound_on
	audio.apply_switches()
	_tell_hud_switches()
	_save()
	_refresh()

func _tell_hud_switches() -> void:
	hud.switches = {"music": audio.music_on, "sound": audio.sound_on}

func move(step: int) -> void:
	if state != State.RUNNING:
		return
	var target := clampi(lane + step, 0, Rules.LANES - 1)
	if target == lane:
		_stumble(step)
		return
	_close_shave()
	lane = target
	_lane_changed_at = clock
	_blink_side = step
	_blink_left = BLINK_FOR
	# a loose grip carries the vehicle past the lane before it settles
	var grip: float = _stats()["grip"] * (0.6 if event == "monsoon" else 1.0)
	_skid = step * (1.0 - grip) * 0.7
	audio.play("swerve")

func _stats() -> Dictionary:
	return Vehicles.stats(vehicle, mileage.get(vehicle, 0))

# Clipping the kerb or something small: speed drops and the police close in.
func _stumble(side: int) -> void:
	if boosts.has("nitro") or chase.stumble_left > Chase.STUMBLE_FOR - Chase.FORGIVE:
		return
	_skid = side * 0.35
	audio.play("land")
	if chase.stumble():
		_busted()
		return
	audio.play("siren")
	hud.toast("Police behind you!")

func _busted() -> void:
	caught = true
	crash("police")

# Swerving away from a blocker at the last moment earns coins.
func _close_shave() -> void:
	for node in track.obstacles:
		var z: float = node.position.z
		if z > -5.0 and z < -1.0 and absf(node.position.x - car.position.x) < 1.0 and clock - _lane_changed_at > 0.3:
			_add_coins(4 if vehicle == "Auto" else 2)
			progress["shaves"] = progress.get("shaves", 0) + 1
			hud.toast("Close shave!")
			return

func jump() -> void:
	if state != State.RUNNING:
		return
	if not grounded:
		_jump_wanted = JUMP_BUFFER
		return
	jump_velocity = _stats()["hop"]
	grounded = false
	effects.dust(car.position)
	audio.play("jump")

# Swipe down from the air to get back to the road early. Speed is the game's business, not the player's.
func slam() -> void:
	if state == State.RUNNING and not grounded:
		jump_velocity = -SLAM_SPEED
		_jump_wanted = 0.0

func _notification(what: int) -> void:
	# the notification shade only takes focus, it does not pause the app
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		pause()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Android back: pause a run, leave a menu, quit from home
		if state == State.RUNNING:
			pause()
		elif state == State.PAUSED:
			resume()
		elif page != "home":
			back()
		elif state == State.HOME:
			get_tree().quit()
		else:
			go_home()

func _unhandled_input(input: InputEvent) -> void:
	if input.is_action_pressed("ui_left"):
		move(-1)
	elif input.is_action_pressed("ui_right"):
		move(1)
	elif input.is_action_pressed("ui_up"):
		jump()
	elif input.is_action_pressed("ui_down"):
		slam()
	elif input.is_action_pressed("ui_cancel"):
		pause()
	elif input is InputEventScreenTouch:
		# the newest finger steers, so a resting thumb blocks nothing
		if input.pressed:
			_finger = input.index
			_touch_start = input.position
			_swiped = false
		elif input.index == _finger and not input.canceled and not _swiped and input.position.distance_to(_touch_start) < SWIPE:
			jump()
	elif input is InputEventScreenDrag and input.index == _finger and not _swiped:
		# act as soon as the finger has moved far enough, not on release
		var swipe: Vector2 = input.position - _touch_start
		if swipe.length() >= SWIPE:
			_swiped = true
			if absf(swipe.x) > absf(swipe.y):
				move(int(signf(swipe.x)))
			elif swipe.y < 0:
				jump()
			else:
				slam()

func _physics_process(delta: float) -> void:
	clock += delta
	if state == State.HOME:
		world.scroll(4.0 * delta)
		Vehicles.animate(car, vehicle, 0.0, clock, 0.0, 0.0, false, delta)
		return
	if state == State.CRASHED:
		_tumble(delta)
		_police_act(delta)
	if state != State.RUNNING:
		return
	var boosting := boosts.has("nitro")
	boosts.tick(delta)
	if boosting and not boosts.has("nitro"):
		safe_left = 1.0
	safe_left -= delta
	streak_left -= delta
	if streak_left <= 0.0:
		streak = 0
	chase.tick(delta)
	if damage > 0.0:
		_repair_left -= delta
		if _repair_left <= 0.0:
			_mend(REPAIR_RATE * (1.0 + Progression.HEAL * perk_level("heal")) * delta)
	_shake_left = maxf(_shake_left - delta, 0.0)
	_camera.h_offset = sin(_shake_left * 90.0) * 0.3 * _shake_left
	var hard := maxf(Rules.hardness(Rules.stage_at(day_clock)), Progression.level_hard(run_level))
	track.swerve_chance = lerpf(Rules.SWERVE_CHANCE, Rules.HARD_SWERVE_CHANCE, hard)
	track.player_lane = lane
	var speed: float = Rules.speed_at(distance, hard) * _stats()["pace"] * chase.pace()
	if boosts.has("nitro"):
		speed *= Rules.NITRO
	speed = minf(speed, Rules.SPEED_CAP)
	distance += speed * delta
	day_clock += delta
	world.set_time(day_clock)
	audio.set_night(Rules.light_at(day_clock).x)
	world.scroll(speed * delta)
	world.set_tunnel(distance)
	audio.engine_pitch(speed)
	_check_rewards()
	_check_missions()
	_update_zone()
	_update_event(delta)
	if (boosts.has("autohop") or boosts.has("nitro")) and track.hop_due(car.position.x, speed):
		jump()
	_drive(delta)
	if distance + Track.SPAWN_AHEAD >= track.next_row:
		# the district the row will be met in
		var coins_only := Stages.is_calm(day_clock)
		var row := track.spawn_row(distance - track.next_row, "coins" if coins_only else event, Rules.ZONES[Rules.zone_at(track.next_row)], hard)
		track.next_row += Rules.row_gap(Rules.speed_at(distance, hard), _stats()["pace"], hard)
		if "carrier" in row.values():
			track.next_row += Rules.CARRIER_GAP
	track.advance(delta, speed, car.position, boosts.has("magnet"), _stats()["width"])
	Vehicles.roll_wheels(car, speed * delta)
	_honk(delta)
	_follow(delta, speed)
	_police_act(delta)
	_show_score()
	if _smoke:
		_smoke.position = car.position + Vector3(0, 1.0, 0.8)
	hud.set_timers(boosts.left, event, event_part())
	hud.set_damage(damage / capacity(), _camera.unproject_position(car.position + Vector3(0, 2.9, 0)))

func _drive(delta: float) -> void:
	var stats := _stats()
	var before := car.position.x
	var aim := Track.lane_x(lane) + _skid
	car.position.x = move_toward(before, aim, stats["steer"] * delta)
	if absf(car.position.x - aim) < 0.05:
		_skid = move_toward(_skid, 0.0, 2.0 * delta)
	_blink(delta)
	# the road, or the deck of a car carrier
	var floor_height := track.floor_at(car.position.x, height)
	jump_velocity -= 27.0 * delta
	_jump_wanted -= delta
	# exact for constant gravity, so the arc is the same at any frame rate
	height += jump_velocity * delta + 13.5 * delta * delta
	if height <= floor_height:
		height = floor_height
		jump_velocity = 0.0
		if not grounded:
			grounded = true
			audio.play("land")
			Vehicles.land(car, clock)
			effects.dust(car.position)
			if _jump_wanted > 0.0:
				jump()
	else:
		grounded = false
	# a quick look over the shoulder every couple of seconds while the police are close
	var glance := chase.in_sight() and fmod(clock, 2.4) < 1.0
	var wobble := sin(clock * 34.0) * 2.5 * chase.stumble_left
	Vehicles.animate(car, vehicle, (car.position.x - before) / maxf(delta, 0.001) + wobble, clock, height, jump_velocity, glance, delta)

# Amber on the side the vehicle is turning to.
func _blink(delta: float) -> void:
	_blink_left = maxf(_blink_left - delta, 0.0)
	var lit := _blink_left > 0.0 and fmod(BLINK_FOR - _blink_left, BLINK_PERIOD) < BLINK_PERIOD / 2
	car.get_node("BlinkL").visible = lit and _blink_side < 0
	car.get_node("BlinkR").visible = lit and _blink_side > 0

func _stop_blinking() -> void:
	_blink_left = 0.0
	_blink(0.0)

# The player has no horn button: it sounds by itself on closing on a vehicle in the same lane.
func _honk(delta: float) -> void:
	_horn_left -= delta
	if _horn_left > 0.0:
		return
	for node in track.obstacles:
		var kind: String = node.get_meta("kind")
		if (kind in Rules.TRAFFIC or kind in ["police", "vip"]) and not node.has_meta("flee") \
				and node.position.z > -14.0 and node.position.z < -4.0 and absf(node.position.x - car.position.x) < 1.0:
			audio.play("horn")
			_horn_left = HORN_GAP
			return

# The camera leans into lane changes, rises with a jump and widens with speed.
func _follow(delta: float, speed: float) -> void:
	var ease_in := 1.0 - exp(-8.0 * delta)
	_camera.position = _camera.position.lerp(CAMERA_AT + Vector3(car.position.x * 0.35, height * 0.55, 0), ease_in)
	var pace := inverse_lerp(Rules.START_SPEED, Rules.MAX_SPEED, speed)
	_camera.fov = lerpf(_camera.fov, 42.0 + 6.0 * clampf(pace, 0.0, 1.4), ease_in * 0.4)

# The wreck jumps, slews round and rolls onto its side; the camera is punched in and shakes.
func _tumble(delta: float) -> void:
	if _crash_left <= 0.0:
		return
	_crash_left = maxf(_crash_left - delta, 0.0)
	var done := 1.0 - _crash_left / CRASH_TIME
	var settle := 1.0 - pow(1.0 - done, 3.0)
	var side := 1.0 if car.position.x <= 0.0 else -1.0
	var roll := side * CRASH_ROLL * Vehicles.topple(done)
	car.scale = Vector3.ONE
	car.rotation = Vector3(-0.14 * settle, 0.8 * side * settle, roll)
	# rolled about its middle line, so lift it to lie on its flank and not in the road
	car.position.y = height * (1.0 - settle) + 0.5 * sin(PI * done) + Vehicles.ALL[vehicle]["flank"] * absf(sin(roll))
	if done >= 0.6 and done - delta / CRASH_TIME < 0.6:
		effects.dust(car.position * Vector3(1, 0, 1))
	_camera.fov = _crash_fov - 7.0 * sin(PI * minf(done * 2.5, 1.0)) - 2.0 * settle
	var shake := _crash_left / CRASH_TIME * 0.22
	_camera.h_offset = randf_range(-shake, shake)
	_camera.v_offset = randf_range(-shake, shake)

func _build_police() -> void:
	Look.apply(POLICE)
	police = POLICE.instantiate()
	police.visible = false
	add_child(police)
	_beacon = OmniLight3D.new()
	_beacon.position = Vector3(0, 2.2, 0)
	_beacon.omni_range = 6.0
	_beacon.light_energy = 3.0
	police.add_child(_beacon)

# Follows the player's lane a little late; when it has caught them it pulls up alongside.
func _police_act(delta: float) -> void:
	var z := POLICE_CLOSE_Z if chase.in_sight() else POLICE_FAR_Z
	var x := car.position.x
	if caught:
		z = 1.0
		x = car.position.x + (-2.2 if car.position.x > 0.0 else 2.2)
	elif state == State.CRASHED:
		return
	police.position.x = move_toward(police.position.x, x, 7.0 * delta)
	police.position.z = move_toward(police.position.z, z, 6.0 * delta)
	police.visible = police.position.z < POLICE_FAR_Z - 0.5
	_beacon.light_color = Color("ff2418") if fmod(clock, 0.4) < 0.2 else Color("2b5cff")
	Vehicles.roll_wheels(police, 14.0 * delta)

# A burst of gold where a coin was picked up.
func _build_sparks() -> void:
	var dot := SphereMesh.new()
	dot.radius = 0.05
	dot.height = 0.1
	dot.radial_segments = 6
	dot.rings = 3
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("ffd23f")
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.material = glow
	_sparks = CPUParticles3D.new()
	_sparks.mesh = dot
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.explosiveness = 1.0
	_sparks.amount = 8
	_sparks.lifetime = 0.35
	_sparks.direction = Vector3.UP
	_sparks.spread = 75.0
	_sparks.initial_velocity_min = 2.0
	_sparks.initial_velocity_max = 4.0
	add_child(_sparks)

# Bonus coins along the way, and the city level.
func _check_rewards() -> void:
	if not level_done and distance >= Progression.level_goal(run_level):
		level_done = true
		city_level = run_level + 1
		_add_coins(Progression.LEVEL_REWARD)
		_save()
		hud.toast(tr("Level %d complete! +%d coins") % [run_level, Progression.LEVEL_REWARD])
		audio.play("record")
	if distance >= next_bonus:
		next_bonus += BONUS_EVERY
		var bonus := BONUS_COINS + Progression.BONUS * perk_level("bonus")
		_add_coins(bonus)
		hud.toast(tr("Bonus +%d coins!") % bonus)
		audio.play("bell")

func _update_zone() -> void:
	var zone := Rules.zone_at(distance)
	if zone != world.zone:
		world.set_zone(zone)
		hud.toast(Rules.ZONES[zone])
		audio.play("bell")

func _update_event(delta: float) -> void:
	if stage != Rules.stage_at(day_clock):
		stage = Rules.stage_at(day_clock)
		hud.toast(tr("Stage %d") % stage)
		audio.play("record")
	if event:
		event_left -= delta
		if event_left <= 0.0:
			_end_event()
	elif day_clock >= next_event:
		next_event += Rules.STAGE_SECONDS
		var due := Stages.event(stage)
		if due:
			start_event(due)
	# staying out of trouble earns a shield
	if distance - _clean_from >= CLEAN_METRES:
		_clean_from = distance
		if not boosts.has("shield"):
			boosts.start("shield")
			hud.toast("Clean driving: shield")
			audio.play("shield")

func _end_event() -> void:
	if event == "monsoon":
		world.set_rain(false)
		audio.stop("rain")
	elif event == "bonus":
		world.set_bonus(false)
	event = ""

func _event_seconds() -> float:
	return BONUS_SECONDS if event == "bonus" else EVENT_SECONDS

# how much of the running event is left, 1 to 0
func event_part() -> float:
	return event_left / _event_seconds()

func start_event(name: String) -> void:
	event = name
	event_left = _event_seconds()
	track.start_event(name)
	hud.toast(EVENT_NAMES[name])
	audio.play("bell")
	if name == "bonus":
		world.set_bonus(true)
	if name == "monsoon":
		world.set_rain(true)
		audio.play("rain")

func _add_coins(amount: int) -> void:
	run_coins = maxi(run_coins + amount, 0)
	total_coins = maxi(total_coins + amount, 0)

# Fines come out of this run's coins, never the savings. With nothing to take, the police close in.
func _fine(amount: int) -> int:
	var paid := mini(amount, run_coins)
	_add_coins(-paid)
	if paid == 0:
		chase.close_left = Chase.CLOSE_FOR
	return paid

func _on_coin() -> void:
	progress["coins"] = progress.get("coins", 0) + 1
	streak += 1
	streak_left = Rules.COMBO_WINDOW
	var multiplier := Rules.multiplier(streak)
	_add_coins((multiplier + (1 if vehicle == "Bike" else 0)) * (2 if boosts.has("double") else 1))
	audio.coin(multiplier)
	_mend(COIN_REPAIR)
	_sparks.position = car.position + Vector3(0, 1.0, 0)
	_sparks.reset_physics_interpolation()
	_sparks.restart()

func _on_boost(kind: String) -> void:
	if kind == "portal":
		_end_event()
		start_event("bonus")
		return
	boosts.start(kind, (1.5 if vehicle == "E-rickshaw" else 1.0) * (1.0 + Progression.BOOST * perk_level("boost")))
	audio.play("power")
	hud.toast({"magnet": "Magnet", "shield": "Shield", "nitro": "Nitro", "double": "Double coins", "autohop": "Auto hop"}[kind])

func _on_signal() -> void:
	var obeyed := lane == track.green_lane
	if obeyed:
		_add_coins(10)
		hud.toast("Right lane! +10 coins")
	else:
		var paid := _fine(20)
		hud.toast(tr("Challan! -%d coins") % paid if paid else "Police behind you!")
	audio.play("coin" if obeyed else "siren")

func _on_hit(node: Node3D) -> void:
	if state != State.RUNNING or node.has_meta("flee"):
		return
	_clean_from = distance
	var kind: String = node.get_meta("kind")
	var protected := boosts.has("nitro") or safe_left > 0.0 or boosts.has("shield")
	var wear := Rules.wear(kind, Vehicles.ALL[vehicle]["size"])
	# a hole stays in the road: it counts once, and no shield covers it or is spent on it
	if kind == "pothole":
		if not node.has_meta("splashed"):
			node.set_meta("splashed", true)
			audio.play("splash")
			if not boosts.has("nitro") and safe_left <= 0.0:
				chase.slow()
				_damage(wear)
		return
	# nitro and the shield knock the obstacle off the road instead
	if protected:
		if boosts.has("shield") and not boosts.has("nitro") and safe_left <= 0.0:
			boosts.use("shield")
			safe_left = 1.0
			audio.play("shield")
		_knock_aside(node)
		return
	if wear >= Rules.FULL:
		crash(kind)
		return
	_knock_aside(node)
	chase.slow()
	audio.play("crash" if wear > 0 else "land")
	_damage(wear)

# A barricade breaks into planks; anything else tumbles off the road in one piece.
func _knock_aside(node: Node3D) -> void:
	node.set_meta("flee", 1.0 if node.position.x >= car.position.x else -1.0)
	if node.get_meta("kind") == "barricade":
		effects.planks(node.position)
		node.visible = false

# A full bar stops the vehicle where the police can take it.
func _damage(wear: int) -> void:
	if wear <= 0:
		return
	var before := damage
	damage = minf(damage + wear, capacity())
	_repair_left = REPAIR_AFTER
	_shake_left = SHAKE_FOR
	if damage >= capacity():
		_camera.h_offset = 0.0
		hud.set_damage(1.0, _camera.unproject_position(car.position + Vector3(0, 2.9, 0)))
		_busted()
	elif damage >= capacity() * SMOKING and before < capacity() * SMOKING:
		hud.toast("Damaged! Do not hit another")
		_start_smoke()

func _mend(amount: float) -> void:
	if damage <= 0.0:
		return
	damage = maxf(damage - amount, 0.0)
	if damage < capacity() * SMOKING and _smoke.emitting:
		_smoke.emitting = false
	if damage == 0.0:
		hud.toast("Repaired!")

func _start_smoke() -> void:
	_smoke.position = car.position + Vector3(0, 1.0, 0.8)
	_smoke.reset_physics_interpolation()
	_smoke.emitting = true

func _build_smoke() -> void:
	var puff := SphereMesh.new()
	puff.radius = 0.14
	puff.height = 0.28
	puff.radial_segments = 6
	puff.rings = 3
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.3, 0.3, 0.33, 0.5)
	grey.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grey.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = grey
	var smoke := CPUParticles3D.new()
	smoke.emitting = false
	smoke.mesh = puff
	smoke.amount = 10
	smoke.lifetime = 0.8
	smoke.direction = Vector3(0, 1, 1)
	smoke.spread = 20.0
	smoke.gravity = Vector3(0, 1.0, 4.0)
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 2.0
	smoke.position = Vector3(0, 1.0, 0.8)
	add_child(smoke)
	_smoke = smoke

func crash(kind := "truck") -> void:
	if state != State.RUNNING:
		return
	state = State.CRASHED
	page = "home"
	_crash_left = CRASH_TIME
	_stop_blinking()
	_before = {"xp": xp, "mileage": mileage.get(vehicle, 0), "best": best, "boards": scores.boards.duplicate()}
	_crash_fov = _camera.fov
	effects.wreck(car.position)
	_start_smoke()
	var record := _record_run()
	_stop_sounds()
	audio.play("crash")
	if record:
		audio.play("record")
	var levelled := Vehicles.level(mileage.get(vehicle, 0)) - _level_before
	var news: String = Vehicles.GAIN_TEXT[_stats()["upgrades"][Vehicles.level(mileage[vehicle]) - 1]] if levelled > 0 else ""
	hud.show_crash(run_score(), int(distance), tenths(), best, run_coins, run_xp + Progression.xp(int(distance)), last_rank, caught, news,
		REVIVE_COST if can_revive() else 0)

func can_revive() -> bool:
	return state == State.CRASHED and not revived and total_coins >= REVIVE_COST

# One continue per run: the wreck is set right, the road ahead is cleared and the run carries on.
func revive() -> void:
	if not can_revive():
		return
	revived = true
	total_coins -= REVIVE_COST
	mileage[vehicle] = _before["mileage"]
	xp = _before["xp"]
	best = _before["best"]
	scores.boards = _before["boards"]
	_save()
	track.clear()
	track.next_row = distance + Track.FIRST_ROW
	caught = false
	damage = 0.0
	_shake_left = 0.0
	if _smoke:
		_smoke.emitting = false
	chase.start()
	police.position = Vector3(0, 0, POLICE_CLOSE_Z)
	car.position = Vector3(Track.lane_x(lane), 0, 0)
	_right_car()
	_camera.h_offset = 0.0
	_camera.v_offset = 0.0
	_crash_left = 0.0
	_skid = 0.0
	height = 0.0
	jump_velocity = 0.0
	grounded = true
	safe_left = 2.0
	_run()
	_start_sounds()

func _check_missions() -> void:
	progress["metres"] = int(distance)
	for kind: String in Missions.check(progress, tiers, _done):
		_add_coins(Missions.REWARD)
		run_xp += Progression.MISSION_XP
		xp += Progression.MISSION_XP
		hud.toast("Mission done!")
		audio.play("record")

# The words for each mission and how far this run is, for the pause screen.
func mission_lines() -> Array:
	return Missions.ALL.keys().map(func(kind: String) -> Array:
		var goal := Missions.target(kind, tiers.get(kind, 0) - (1 if _done.has(kind) else 0))
		return [tr(Missions.ALL[kind][0]) % goal, float(progress.get(kind, 0)) / goal])

# Puts the run on the board and saves. True when it beats the best.
func _record_run() -> bool:
	_level_before = Vehicles.level(mileage.get(vehicle, 0))
	mileage[vehicle] = mileage.get(vehicle, 0) + int(distance)
	xp += Progression.xp(int(distance))
	var record := run_score() > best
	best = maxi(best, run_score())
	last_rank = scores.add(int(distance), run_coins, Time.get_date_string_from_system(), vehicle, Rules.stage_at(day_clock), perk_levels())
	_save()
	return record

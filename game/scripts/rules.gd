# Game rules with no scene code, so they can be tested headless.
extends RefCounted

const LANES := 3
const LANE_WIDTH := 2.2
const START_SPEED := 12.0
const MAX_SPEED := 24.0
# a run gets harder stage by stage, up to stage RAMP_STAGES + 1: faster, fuller and tighter
const RAMP_STAGES := 8
const EXTRA_SPEED := 2.0
# seconds of road between rows, at the first stage and at the hardest
const ROW_SECONDS := 1.1
const HARD_ROW_SECONDS := 0.9
# nothing, vehicle and nitro included, goes faster than this
const SPEED_CAP := 28.0
const NITRO := 1.35
# the least time between two rows, however fast the vehicle
const MIN_REACT := 0.9
# more room after a car carrier, which is long
const CARRIER_GAP := 5.0
const ZONE_LENGTH := 500.0
const ZONES: Array[String] = ["Neel Bay", "Qila Bazaar", "Basti"]
const EVENTS: Array[String] = ["monsoon", "coins", "police", "vip", "signal", "diversion", "festival", "checkpoint", "portal", "bonus", "crossing"]
const BOOSTS := {"magnet": 8.0, "shield": 15.0, "nitro": 5.0, "double": 10.0, "autohop": 9.0}
const COMBO_WINDOW := 2.0
# a stage lasts this long; the run counts them for the board
const STAGE_SECONDS := 70.0
# one day lasts this long on the road: day, dusk, night, dawn
const DAY := 80.0
const DUSK := 30.0
const NIGHT := 70.0
const DAWN := 30.0
const CYCLE := DAY + DUSK + NIGHT + DAWN
# half: half length along the road. top: hop higher than this to clear it.
const OBSTACLES := {
	"pothole": {"half": 0.7, "top": 0.35},
	"cone": {"half": 0.3, "top": 0.8},
	"barricade": {"half": 0.5, "top": 1.05},
	# a shut level crossing, train behind: steer to the open lane
	"gate": {"half": 0.3, "top": 9.0},
	"taxi": {"half": 1.4, "top": 9.0},
	"police": {"half": 1.4, "top": 9.0},
	"vip": {"half": 1.4, "top": 9.0},
	"truck": {"half": 1.6, "top": 9.0},
	"car": {"half": 1.4, "top": 9.0},
	"rickshaw": {"half": 1.3, "top": 9.0},
	"erickshaw": {"half": 1.3, "top": 9.0},
	"bike": {"half": 1.1, "top": 9.0},
	# a car carrier with its ramp down: drive up it and ride the deck
	"carrier": {"half": 4.5, "top": 9.0},
}
# Potholes, barricades and smaller vehicles wear the vehicle down; at FULL it stops and the police have you.
# A vehicle your size or bigger ends the run at once. Cones only slow you.
const WEAR := {"cone": 0, "pothole": 25, "barricade": 40}
const RAM_WEAR := 50
const FULL := 100
# traffic by size; anything not listed cannot be rammed
const SIZE := {"bike": 1, "rickshaw": 2, "erickshaw": 2, "car": 3, "taxi": 3, "police": 3, "vip": 3, "truck": 4}
const SOFT: Array[String] = ["cone", "pothole"]
const BREAKABLE: Array[String] = ["barricade"]
const RAMP_LENGTH := 4.0
const DECK_HEIGHT := 1.6
# how far below the deck a vehicle may be and still be carried up rather than crash
const DECK_REACH := 1.0
const CARRIER_CHANCE := 0.1
# anything with wheels: it drives
const TRAFFIC: Array[String] = ["taxi", "car", "rickshaw", "erickshaw", "bike", "truck", "police"]
# how often a vehicle going your way signals and changes lane, early and at the hardest
const SWERVE_CHANCE := 0.1
const HARD_SWERVE_CHANCE := 0.45
# How fast each lane closes on the player, against the road: two lanes drive your way, the right one comes at you.
# A row is placed that many times farther off, so it still arrives together and a lane is always open.
const PACE: Array[float] = [0.75, 0.75, 1.3]
const ONCOMING := 2
# what two lanes of a blockade are made of
const BLOCKADES := [["barricade", "barricade"], ["truck", "cone"], ["barricade", "cone"], ["car", "cone"]]
const BLOCKADE_CHANCE := 0.1
const HARD_BLOCKADE_CHANCE := 0.25
# otherwise one lane is blocked, sometimes two
const TWO_BLOCKED_CHANCE := 0.35
const HARD_TWO_BLOCKED_CHANCE := 0.65
const COMMON: Array[String] = ["pothole", "pothole", "pothole", "barricade", "truck", "taxi", "car", "rickshaw", "erickshaw", "bike"]
# In the basti the road is broken and traffic is thin: mostly potholes, small vehicles, rarely two lanes at once.
const BASTI: Array[String] = ["pothole", "pothole", "pothole", "pothole", "pothole", "pothole", "barricade", "rickshaw", "erickshaw", "bike"]

# What hitting `kind` does to a vehicle of this size: its wear, or FULL when the run ends at once.
static func wear(kind: String, size: int) -> int:
	if kind in WEAR:
		return WEAR[kind]
	return RAM_WEAR if SIZE.get(kind, FULL) < size else FULL

static func time_of_day(seconds: float) -> String:
	var t := fposmod(seconds, CYCLE)
	return "day" if t < DAY else ("dusk" if t < DAY + DUSK else ("night" if t < DAY + DUSK + NIGHT else "dawn"))

# Light at this moment: x is how dark it is, y how orange the sky is. Both change smoothly.
static func light_at(seconds: float) -> Vector2:
	var t := fposmod(seconds, CYCLE)
	if t < DAY:
		return Vector2.ZERO
	if t < DAY + DUSK:
		var dusk := (t - DAY) / DUSK
		return Vector2(smoothstep(0.3, 1.0, dusk), sin(PI * dusk))
	if t < DAY + DUSK + NIGHT:
		return Vector2(1.0, 0.0)
	var dawn := (t - DAY - DUSK - NIGHT) / DAWN
	return Vector2(1.0 - smoothstep(0.0, 0.7, dawn), sin(PI * dawn))

static func stage_at(seconds: float) -> int:
	return int(seconds / STAGE_SECONDS) + 1

# 0 in the first stage, 1 from the hardest one on
static func hardness(stage: int) -> float:
	return clampf((stage - 1.0) / RAMP_STAGES, 0.0, 1.0)

static func speed_at(distance: float, hard := 0.0) -> float:
	return minf(START_SPEED + distance * 0.01, MAX_SPEED + EXTRA_SPEED * hard)

static func zone_at(distance: float) -> int:
	return int(distance / ZONE_LENGTH) % ZONES.size()

# One row: lane -> obstacle kind. At least one lane is always left empty.
static func make_row(rng: RandomNumberGenerator, event := "", district := "", hard := 0.0) -> Dictionary:
	var rough := district == "Basti"
	if event in ["coins", "festival", "bonus"]:
		return {}
	var free := rng.randi_range(0, LANES - 1)
	var row := {}
	if event == "" and not rough and rng.randf() < lerpf(BLOCKADE_CHANCE, HARD_BLOCKADE_CHANCE, hard):
		var pair: Array = BLOCKADES[rng.randi_range(0, BLOCKADES.size() - 1)].duplicate()
		for lane in LANES:
			if lane != free:
				row[lane] = pair.pop_back()
		return row
	var others: Array = range(LANES).filter(func(i: int) -> bool: return i != free)
	var two := lerpf(TWO_BLOCKED_CHANCE, HARD_TWO_BLOCKED_CHANCE, hard)
	if event != "checkpoint" and rng.randf() >= (two / 3.0 if rough else two):
		others.remove_at(rng.randi_range(0, others.size() - 1))
	for lane: int in others:
		var pool: Array[String] = BASTI if rough else COMMON
		var kind: String = pool[rng.randi_range(0, pool.size() - 1)]
		if event == "monsoon" and rng.randf() < 0.7:
			kind = "pothole"
		elif event == "police":
			kind = "police" if rng.randf() < 0.5 else "cone"
		elif event == "checkpoint":
			kind = "barricade"
		elif event == "vip":
			kind = "vip"
		row[lane] = kind
	if event == "" and not rough and not row.is_empty() and rng.randf() < CARRIER_CHANCE:
		row[row.keys()[rng.randi_range(0, row.size() - 1)]] = "carrier"
	return row

# Time between rows stays roughly constant as speed rises.
# pace is the vehicle's; nitro may start after the row is placed, so room is left for it
static func row_gap(speed: float, pace := 1.0, hard := 0.0) -> float:
	return maxf(speed * lerpf(ROW_SECONDS, HARD_ROW_SECONDS, hard), minf(speed * pace * NITRO, SPEED_CAP) * MIN_REACT)

# Height of a carrier's surface, `along` metres from the foot of its ramp.
static func deck_height(along: float) -> float:
	return DECK_HEIGHT * clampf(along / RAMP_LENGTH, 0.0, 1.0)

# Is a vehicle of this hop height touching the obstacle?
static func hits(kind: String, height: float) -> bool:
	return height < OBSTACLES[kind]["top"]

static func multiplier(streak: int) -> int:
	return mini(1 + streak / 5, 5)

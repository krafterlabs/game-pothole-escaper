# How a player gets on: score, XP, vehicle perks and what opens a vehicle. All the numbers are here. No scene code.
extends RefCounted

const COIN_SCORE := 10
# the score multiplier in tenths: 1.0, plus 0.1 for each perk level on the vehicle and each stage after the first
const MAX_TENTHS := 30
# a run earns one XP for this many metres, and each mission adds its own
const XP_METRES := 10
const MISSION_XP := 50
# XP for the next level of a perk; their number is the top level
const PRICES: Array[int] = [100, 200, 350, 550, 800]
# coins buy a vehicle, after metres driven in all vehicles together and missions finished
const UNLOCK := {
	"Auto": {"coins": 0, "metres": 0, "missions": 0},
	"E-rickshaw": {"coins": 1500, "metres": 5000, "missions": 3},
	"Car": {"coins": 6000, "metres": 20000, "missions": 10},
	"Bike": {"coins": 15000, "metres": 50000, "missions": 20},
}
# damage a vehicle takes before it is busted
const CAPACITY := {"Auto": 100, "E-rickshaw": 125, "Car": 150, "Bike": 100}
const PERKS := {"Auto": ["magnet", "bonus", "heal"], "E-rickshaw": ["boost", "magnet", "tough"],
	"Car": ["tough", "heal", "boost"], "Bike": ["nitro", "bonus", "heal"]}
const PERK_NAMES := {"tough": "Toughness", "heal": "Quick repair", "boost": "Longer boosters",
	"bonus": "Bigger coin bonus", "magnet": "Magnet at start", "nitro": "Nitro at start"}
# what one level of each adds
const TOUGH := 10
const HEAL := 0.2
const BOOST := 0.1
const BONUS := 5
const MAGNET_SECONDS := 4.0
const NITRO_SECONDS := 1.0

# City levels: drive the level's distance in one run to open the next, harder one.
const LEVEL_REWARD := 100

static func level_goal(level: int) -> int:
	return 500 + 250 * (level - 1)

# 0 at level 1, 1 from level 11 on
static func level_hard(level: int) -> float:
	return clampf((level - 1) / 10.0, 0.0, 1.0)

# levels: all the perk levels on the vehicle driven
static func tenths(levels: int, stage: int) -> int:
	return mini(10 + levels + stage - 1, MAX_TENTHS)

static func score(distance: int, coins: int, multiplier_tenths := 10) -> int:
	return (distance + COIN_SCORE * coins) * multiplier_tenths / 10

static func xp(distance: int) -> int:
	return distance / XP_METRES

# The price of the next level, 0 when there is none.
static func price(level: int) -> int:
	return PRICES[level] if level < PRICES.size() else 0

static func can_unlock(vehicle: String, metres: int, missions: int, coins: int) -> bool:
	var needs: Dictionary = UNLOCK[vehicle]
	return metres >= needs["metres"] and missions >= needs["missions"] and coins >= needs["coins"]

---
title: Game design
description: The chase, the controls, scoring, progression and how vehicles differ.
updatedAt: 2026-12-25
---

# Game design

You are running from a police car through Neel Bay, Qila Bazaar and a basti. All places and number plates are made up. Keep the rules few and readable.

## Controls

| Input | Does |
| --- | --- |
| Swipe left or right | one lane over |
| Swipe off the road | stumble: speed drops and the police close in |
| Swipe up or tap | jump; asked just before landing, it happens on landing |
| Swipe down | slam down from the air; the game alone sets the speed |

## Traffic

Only vehicles move. The basti has more potholes and less traffic. The left and middle lanes drive your way; the right lane comes at you. A row blocks one lane, sometimes two, and arrives together whatever each lane's pace, so a lane is always open (`rules.gd`).

## A run

Twelve stages of 70 s, then round again (`stages.gd`). Each after the first opens with 6 s of coins; an event starts 20 s in and lasts 11 s (the bonus road 15 s). Police checkpoints and barricade checkpoints fall at night, the VIP convoy by day.

| Stages | Events |
| --- | --- |
| 1–3 | none, festival, police |
| 4–6 | red light, monsoon, barricade checkpoint |
| 7–9 | VIP convoy, road work, portal to a 15 s bonus road |
| 10–12 | coin festival, rail crossing, police |

- A day lasts 210 s (day 80, dusk 30, night 70, dawn 30): lamps, windows and headlights follow it.
- At a rail crossing, gates and a goods train shut two lanes: steer into the open one at the edge. A shut gate ends the run; a shield or nitro knocks it aside.
- At a red light, the green lane pays 10 coins; any other costs 20, from this run only. With no coins to take, the police close in.
- Rain makes every vehicle skid more.
- The portal is a ring in one lane: drive through it for the bonus road, which has coins and no traffic.
- 700 m without a knock earns a shield.
- Indicators blink on a lane change. The horn sounds by itself at a vehicle ahead in your lane, at most every 4 s.
- Coins and pothole rims glow at night.
- One continue per run, for 100 coins. It carries on from where you crashed.
- Three missions: metres, coins and close shaves. Each pays 50 coins and 50 XP, then asks for more. The pause screen shows them.
- City levels: drive the level's distance in one run (500 m, then 250 m more each level) for 100 coins and a harder next level.
- Some vehicles going your way signal and change lane while still far off, only into clear road. Police move towards your lane. More of them as it gets harder.
- Stages get harder up to stage 9: top speed rises from 24 to 26 m/s, two blocked lanes from 35% to 65% of rows, blockades from 10% to 25%, and the time between rows drops from 1.1 s to 0.9 s, never below the floor below. A lane is always open and there are always 0.9 s to react.

## Score

(metres + 10 x coins) x multiplier. The multiplier starts at 1.0, gains 0.1 for each perk level on the vehicle and for each stage after the first, and stops at 3.0. Coins are this run's, after fines. The score shows during the run and on the end screen, and ranks the leaderboard. Runs saved before there was a score count at x1.0.

## Coins and boosters

- Coins in quick succession raise a multiplier, up to x5.
- A close shave pays 2 coins (4 in the auto). Every 500 m pays 20.

| Booster | Lasts | Does |
| --- | --- | --- |
| Magnet | 8 s | pulls nearby coins |
| Shield | 15 s | takes one hit |
| Nitro | 5 s | 35% faster, jumps low obstacles, knocks the rest aside |
| Double | 10 s | double coins |
| Auto hop | 9 s | jumps low obstacles for you |

The e-rickshaw holds them half as long again.

## Screens and saving

Home, vehicle card, upgrades, leaderboard (top 10, overall and per vehicle), settings (music, sound, language, how to play, terms, version), pause and crash. Five languages: English, Hindi, Marathi, Bengali and Tamil (`i18n.gd`). Progress is saved on the phone only.

## Hits

| You hit | Result |
| --- | --- |
| Cone | slower for a moment |
| Pothole | 25 damage, a splash and slower for a moment; it stays in the road. A shield does not cover it; nitro flies over it |
| Barricade | 40 damage and slower. All but the car can jump it |
| Any vehicle or shut gate | the run ends |

Damage is a bar over the vehicle, full at the vehicle's capacity: auto and bike 100, e-rickshaw 125, car 150, plus 10 per Toughness level (`progression.gd`). Ramming a **smaller** vehicle adds 50: bike, then auto and e-rickshaw, then car, then truck. A vehicle your size or bigger ends the run at once. A full bar stops you and you are busted. Damage drains after 6 s without a hit, and each coin repairs 2. From half full the vehicle smokes. Whenever a knock slows you, the police show behind for a moment without catching you.

Swiping off the road twice within 8 seconds gets you busted (`chase.gd`). A shield or nitro knocks aside whatever it hits. Boosters and road events show a draining bar.

## Vehicles

Each trades something (`vehicles.gd`). Grip below 1 carries the vehicle past its lane before it settles, more in the rain.

| Vehicle | Good at | Gives up | Levels add |
| --- | --- | --- | --- |
| Auto | near misses pay double | nothing stands out | jump, grip, speed |
| E-rickshaw | long boosters, steady | slow | lane change, jump, speed |
| Car | fast, starts shielded | skids, slow to turn, cannot jump barricades | grip, lane change, speed |
| Bike | narrow, quick, jumps high, +1 per coin | skids | jump, grip, speed |

Real speed never passes 28 m/s, and rows are at least 0.9 s apart.

Mileage levels come from total metres driven in that vehicle: 1,500, 5,000 and 12,000. They are free.

## Progression

All the numbers are in `progression.gd`.

The auto is free. Each other vehicle needs all three, then a purchase:

| Vehicle | Metres driven, all vehicles | Missions finished | Coins |
| --- | --- | --- | --- |
| E-rickshaw | 5,000 | 3 | 1,500 |
| Car | 20,000 | 10 | 6,000 |
| Bike | 50,000 | 20 | 15,000 |

Nothing unlocks by itself, and vehicles already owned stay owned. Coins buy vehicles and the one continue, nothing else.

XP comes from each run (1 per 10 m) and each mission (50). It buys perk levels, per vehicle, 5 levels each at 100, 200, 350, 550 and 800 XP. Perks never change speed, turning, jump or grip.

| Vehicle | Perks |
| --- | --- |
| Auto | magnet at start, bigger coin bonus, quick repair |
| E-rickshaw | longer boosters, magnet at start, toughness |
| Car | toughness, quick repair, longer boosters |
| Bike | nitro at start, bigger coin bonus, quick repair |

| Perk | Each level |
| --- | --- |
| Toughness | +10 damage capacity |
| Quick repair | damage drains 20% faster |
| Longer boosters | +10% booster time |
| Bigger coin bonus | +5 coins every 500 m |
| Magnet at start | 4 s of magnet |
| Nitro at start | 1 s of nitro |

## Principles

- Every death is the player's mistake: one lane is always open and warnings come first.
- Upgrades help; they never make a vehicle unbeatable.
- A moving floor or a hit test must behave the same at 20 and 60 frames a second.

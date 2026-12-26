# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com) and versions follow [SemVer](https://semver.org).

## [Unreleased]

### Added

- City levels: reach each level's distance for coins and a harder next one.
- Some traffic signals and changes lane, and police move towards you.

## [0.7.0] - 2026-12-26

**Uninstall the old version first.** Each release is still signed with a new temporary key, so it will not install over an older version, and uninstalling loses your scores. This is a test build: the smaller engine has not been tried on a phone.

### Added

- How to play now covers swiping down and the rail crossing.
- Settings name the developer and link to harshitbargujar.in. The terms name the publisher.

### Changed

- Builds check the engine download against checksums kept in the repository.

### Fixed

- How to play and the terms screen no longer run off the side in Tamil.

## [0.6.1] - 2026-12-25

**Uninstall the old version first.** Each release is still signed with a new temporary key, so it will not install over an older version, and uninstalling loses your scores. This is a test build: the smaller engine has not been tried on a phone.

### Fixed

- The update button sits above the game's name and no longer hides the vehicle.
- The early stages no longer leave more room between obstacle rows than 0.5.0 did. Later stages close rows up further.

## [0.6.0] - 2026-12-25

**Uninstall the old version first.** Each release is still signed with a new temporary key, so neither installing over the old app nor the new in-game update button will work yet. Uninstalling loses your scores. This is a test build: the new, smaller engine has not been tried on a phone.

- A smaller download: about 52 MB instead of 68 MB.
- The home screen shows when a newer version is out. Tap to download it, check it and install it. It works only over a version signed with the same key; while releases use temporary keys, Android refuses the update, and uninstalling loses your scores.
- The downloaded APK now asks for internet access and permission to install updates. The game sends nothing about you.

### Changed

- Score is (metres + 10 x coins) x a multiplier that grows with perk levels and stages, up to x3. The leaderboard ranks by score; older runs get one at x1.
- A new vehicle now needs distance driven, missions finished and coins. Reaching a distance no longer unlocks it. Vehicles you own stay yours.
- Runs get harder stage by stage: faster, more blocked lanes and tighter rows.
- The car now takes 150 damage and the e-rickshaw 125 (was 100).

### Added

- XP from runs and missions, spent on perks: each vehicle has three, with five levels each.

## [0.5.0] - 2026-12-25

**Uninstall the old version first.** Each release is signed with a new temporary key, so it will not install over an older version, and uninstalling loses your scores.

- A damage bar over your vehicle. Potholes, barricades and ramming smaller vehicles fill it; full means busted.
- Ramming a smaller vehicle no longer ends the run. A vehicle your size or bigger still does.
- Damage drains after a few clean seconds, and coins repair it. The police show behind you when a knock slows you.
- A shield no longer protects against potholes.

## [0.4.0] - 2026-12-25

**Install**

- One APK for every phone (Android 7.0 or newer). No more choosing between two files.
- **Uninstall the old version first.** Each release is signed with a new temporary key, so it will not install over 0.3.0. Uninstalling loses your scores, coins and unlocked vehicles.
- This is a test build. It aims for 60 frames a second, but that has not been measured on a phone.

### Added

- A rail crossing: a goods train and gates shut two lanes. Steer into the open one.
- Turn indicators when you change lane, and a horn that sounds by itself behind a vehicle.
- Moving drivers, dust on jumps and landings, a vehicle that leans into turns and rolls over in a crash, and barricades that break into planks.
- A damaged vehicle repairs itself after 12 seconds of driving.

### Changed

- Lighter graphics for more speed. The 3D picture is a little softer, and the street scenery no longer casts shadows.
- On a phone that stays below 55 frames a second, the game lowers the 3D picture further, then turns shadows off.
- The game runs on a fixed 60 steps a second, with movement smoothed between them, and prepares its graphics at start to avoid stutters.
- Rounder vehicle panels and glossier paint.

### Fixed

- Potholes stay on the road. They slow you once and do not use up your shield.
- Coins and pothole rims glow, so you can see them at night.
- Traffic no longer vanishes when a red light or portal appears.

## [0.3.0] - 2026-12-24

**Install:** take the `arm64` APK; `armv7` is for old phones. Signed with a temporary key: uninstall 0.2.0 first, which loses its scores.

### Added

- A logo, a new interface with icons and switches, and a first-run swipe guide.
- Traffic that drives your way or comes at you.
- Bars showing how long each power-up and road event has left.
- Patched, cracked and dusty road whose colour changes along the way; old gully stretches; a taller skyline.
- Day turns to night every three and a half minutes; lamps, windows and headlights follow.
- A new sky, leaves that move in the wind, flowering trees and more buildings.
- One continue per run, three missions, tunnels between districts and zebra crossings at red lights.
- How to play, vehicle strengths and weaknesses, and a leaderboard for each vehicle.
- Twelve stages with festivals, checkpoints and a portal to a bonus road; shields for clean driving.
- A different engine sound for each vehicle, and night sounds.

### Changed

- Barricades can be jumped by all but the car. Hitting one damages you; a second ends the run. Potholes and cones only slow you.
- Rows block one or two lanes. Speed rises more gently, and events come less often.
- A crash skids instead of flipping.
- The game alone sets the speed: braking is gone, and a red light asks for the green lane instead.
- Lighter renderer with 4x anti-aliasing and vsync, capped at 60 frames a second, and one smaller APK per processor type.
- Places and number plates are made up.
- The basti has more potholes and less traffic.

### Fixed

- Auto hop, jump height on slow phones, brightness after rain, two-finger swipes, fines and accidental taps after a crash.

### Removed

- Cows, dogs, the bouncing barrier and the spoken voice.

## [0.2.0] - 2026-12-24

First release as **Gully Getaway**.

**Install:** download the APK on an Android 7.0 or newer phone, open it and allow installing from that source.

This is a test build signed with a temporary key: a later version will not install over it, and uninstalling loses scores and unlocks. It has not yet been tried on a real phone.

### Added

- A police chase: swiping off the road or clipping a cone or pothole stumbles you; a second mistake while the police are close gets you busted.
- Car carriers to drive up and ride, coin lines and arcs, mid-air slam, jump buffering.
- Four vehicles with their own speed, grip and jump, each with three mastery levels.
- A tall-tower skyline, following camera, crash tumble and a splash screen.
- Settings for language, music, sound, voice, top runs, terms and version.

- A SHA-256 checksum and a build provenance record with each release.

### Changed

- The game is now called Gully Getaway, with a new app ID.
- Simpler home screen and a clean blue sky.
- Smaller APK.

### Removed

- All ads, purchases and permissions.

## [0.1.0]

Internal prototype, never released: a three-lane runner through Mumbai, Delhi and a basti.

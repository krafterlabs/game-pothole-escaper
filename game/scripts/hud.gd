# All on-screen UI, styled after Indian highway signs and truck art. Reports taps as signals.
extends CanvasLayer

signal play_pressed
signal home_pressed
signal resume_pressed
signal pause_pressed
signal tapped
signal revive_pressed
signal unlock_pressed
signal upgrade_pressed(perk: String)
signal vehicle_pressed(step: int)
signal language_pressed
signal page_pressed(page: String)
signal back_pressed
signal switch_pressed(name: String)

const I18n := preload("res://scripts/i18n.gd")

const DISPLAY := preload("res://fonts/display.tres")
const BODY := preload("res://fonts/body.tres")
# truck paint: marigold, signal red, leaf green for "go", on warm white and tar
const INK := Color("1d1f2e")
const PAPER := Color("fff8ec")
const MARIGOLD := Color("ffc21c")
const RED := Color("e0392f")
const GO := Color("169a47")
const MUTED := Color("6b6f80")
const WIDTH := 620.0
const LEVELS := 3
const WEBSITE := "https://harshitbargujar.in"
const ICONS := {
	"gear": preload("res://art/icons/gear.svg"), "trophy": preload("res://art/icons/trophy.svg"),
	"flag": preload("res://art/icons/flag.svg"), "pause": preload("res://art/icons/pause.svg"),
	"play": preload("res://art/icons/play.svg"), "left": preload("res://art/icons/left.svg"),
	"right": preload("res://art/icons/right.svg"), "up": preload("res://art/icons/up.svg"),
	"down": preload("res://art/icons/down.svg"), "sides": preload("res://art/icons/sides.svg"),
	"close": preload("res://art/icons/close.svg"), "lock": preload("res://art/icons/lock.svg"),
	"music": preload("res://art/icons/music.svg"), "sound": preload("res://art/icons/sound.svg"),
	"globe": preload("res://art/icons/globe.svg"),
	"page": preload("res://art/icons/page.svg"), "home": preload("res://art/icons/home.svg"),
	"retry": preload("res://art/icons/retry.svg"), "coin": preload("res://art/icons/coin.svg"),
}

var _root: Control
var _scrim: ColorRect
var _screen: VBoxContainer
var _run: Control
var _score: Label
var _metres: Label
var _coins: Label
var _pause: Button
var _coach: Control
# true until the player has finished a first run: they get shown the swipes
var _newcomer := true
# "music", "sound" -> bool, kept by main
var switches := {"music": true, "sound": true}
var _timers: VBoxContainer
# timer name -> the most seconds it has had, which is a full bar
var _full := {}
var _toast: Label
var _toast_left := 0.0
var _damage_bar: ProgressBar
# update.gd: the home screen gives it a button, hidden until there is a newer version
var updater: Node

func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_scrim = ColorRect.new()
	_scrim.color = Color(INK, 0.55)
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.hide()
	_root.add_child(_scrim)
	_build_run_hud()
	_screen = VBoxContainer.new()
	_screen.anchor_left = 0.5
	_screen.anchor_right = 0.5
	_screen.anchor_bottom = 1.0
	_screen.offset_left = -WIDTH / 2
	_screen.offset_right = WIDTH / 2
	_screen.offset_top = 28
	_screen.offset_bottom = -36
	_screen.alignment = BoxContainer.ALIGNMENT_CENTER
	_screen.add_theme_constant_override("separation", 20)
	_root.add_child(_screen)
	_apply_safe_area()

# Pause sits under the left thumb, score and coins read at the top right.
func _build_run_hud() -> void:
	_run = Control.new()
	_run.set_anchors_preset(Control.PRESET_FULL_RECT)
	_run.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_run)
	_pause = _icon_button("pause", "Paused", func() -> void: pause_pressed.emit(), _run)
	_pause.position = Vector2(28, 28)
	var side := VBoxContainer.new()
	side.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side.position += Vector2(-28, 20)
	side.add_theme_constant_override("separation", 4)
	_run.add_child(side)
	_score = _outlined(side, "", 64, PAPER)
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_metres = _outlined(side, "", 30, PAPER)
	_metres.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_coins = _chip(side, "coin", "0")
	_coins.get_parent().get_parent().size_flags_horizontal = Control.SIZE_SHRINK_END
	_timers = VBoxContainer.new()
	_timers.size_flags_horizontal = Control.SIZE_SHRINK_END
	_timers.add_theme_constant_override("separation", 6)
	side.add_child(_timers)
	_toast = _outlined(_run, "", 52, PAPER)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toast.offset_top = 330
	_damage_bar = ProgressBar.new()
	_damage_bar.size = Vector2(120, 16)
	_damage_bar.show_percentage = false
	_damage_bar.max_value = 1.0
	_damage_bar.step = 0.0
	_damage_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_bar.add_theme_stylebox_override("background", _style(Color(INK, 0.8), 8, 0))
	_damage_bar.add_theme_stylebox_override("fill", _style(MARIGOLD, 8, 0))
	_damage_bar.hide()
	_run.add_child(_damage_bar)
	_build_coach()

# The first-run guide: three swipes, low on the screen where the thumb already is.
func _build_coach() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -250
	row.offset_left = 28
	row.offset_right = -28
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_run.add_child(row)
	for move: Array in [["sides", "Change lane"], ["up", "Jump"]]:
		var card := _panel(row, Color(INK, 0.82), 28, 18)
		card.custom_minimum_size = Vector2(200, 0)
		var rows := VBoxContainer.new()
		card.add_child(rows)
		_picture(rows, move[0], 76, MARIGOLD)
		_label(rows, move[1], 28, PAPER)
	_coach = row
	_coach.hide()

func _process(delta: float) -> void:
	_toast_left -= delta
	_toast.modulate.a = clampf(_toast_left * 3.0, 0.0, 1.0)

# The wear bar over the vehicle, shown only while there is wear. part is 0 to 1, at is on screen.
func set_damage(part: float, at: Vector2) -> void:
	_damage_bar.visible = part > 0.0
	_damage_bar.value = part
	_damage_bar.position = at - _damage_bar.size / 2
	_damage_bar.modulate = Color.WHITE if part < 0.5 else Color(1.0, 0.45, 0.35)

# A short announcement over the road, popping in.
func toast(text: String) -> void:
	_toast.text = tr(text)
	_toast_left = 2.2
	_toast.pivot_offset = _toast.size / 2
	_toast.scale = Vector2.ONE * 0.6
	create_tween().tween_property(_toast, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# What is running and how long it has left: one bar each, draining. part is the event's share still to go.
func set_timers(boosts: Dictionary, event: String, part: float) -> void:
	var names := {"magnet": "Magnet", "shield": "Shield", "nitro": "Nitro", "double": "Double coins", "autohop": "Auto hop",
		"monsoon": "Monsoon!", "coins": "Coin festival!", "police": "Police checkpoint", "vip": "VIP convoy",
		"signal": "Red light! Take the green lane", "diversion": "Road work: lane closed", "festival": "Festival!", "checkpoint": "Barricade checkpoint",
		"portal": "Portal ahead!", "bonus": "Bonus road!", "crossing": "Train! Take the open lane"}
	var running := {}
	for kind: String in boosts:
		_full[kind] = maxf(_full.get(kind, 0.0), boosts[kind])
		# a shield that lasts until it is hit stays full and shows no seconds
		var lasting: bool = boosts[kind] > 999.0
		running[kind] = [tr(names[kind]) + ("" if lasting else "  %d" % ceili(boosts[kind])), 1.0 if lasting else boosts[kind] / _full[kind]]
	if event:
		running[event] = [tr(names[event]), part]
	for kind: String in _full.keys():
		if not boosts.has(kind):
			_full.erase(kind)
	for chip in _timers.get_children():
		if not running.has(String(chip.name)):
			_timers.remove_child(chip)
			chip.queue_free()
	for kind: String in running:
		var chip := _timers.get_node_or_null(kind)
		if not chip:
			chip = _panel(_timers, Color(INK, 0.8), 18, 10)
			chip.name = kind
			var rows := VBoxContainer.new()
			chip.add_child(rows)
			_label(rows, "", 24, PAPER).custom_minimum_size.x = 210
			_bar(rows, 1.0)
			rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.get_child(0).get_child(0).text = running[kind][0]
		chip.get_child(0).get_child(1).value = running[kind][1]

# Keeps the score clear of notches and camera holes.
func _apply_safe_area() -> void:
	if not OS.has_feature("mobile"):
		return
	var window := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	_root.offset_top = safe.position.y * get_viewport().get_visible_rect().size.y / window.y

# --- pieces ---

func _style(fill: Color, radius: int, margin: int, lip := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	# the darker lower edge is what says "press me"
	style.border_color = fill.darkened(0.3)
	style.border_width_bottom = lip
	style.content_margin_bottom = margin + lip
	return style

func _panel(parent: Node, fill: Color, radius: int, margin: int) -> PanelContainer:
	var style := _style(fill, radius, margin)
	style.shadow_color = Color(0, 0, 0, 0.25)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 8)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel

func _label(parent: Node, text: String, size: int, color: Color, font: Font = DISPLAY) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label

# Text that sits straight on the 3D scene.
func _outlined(parent: Node, text: String, size: int, color: Color) -> Label:
	var label := _label(parent, text, size, color)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_constant_override("outline_size", maxi(10, size / 4))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	label.add_theme_constant_override("shadow_offset_y", 6)
	return label

# Small wrapping text in the body font.
func _note(parent: Node, text: String, size: int, color := MUTED) -> Label:
	var label := _label(parent, text, size, color, BODY)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _picture(parent: Node, icon: String, size: int, tint := Color.WHITE) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = ICONS[icon]
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(size, size)
	picture.modulate = tint
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)
	return picture

# An icon and a number in a dark pill. Returns the number.
func _chip(parent: Node, icon: String, text: String) -> Label:
	var pill := _panel(parent, Color(INK, 0.8), 40, 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	pill.add_child(row)
	_picture(row, icon, 44, Color.WHITE if icon == "coin" else MARIGOLD)
	var label := _label(row, text, 34, PAPER)
	label.custom_minimum_size = Vector2(56, 0)
	return label

# The one button shape: a solid key with a pressable lower edge, optional icon before the words.
func _button(text: String, action: Callable, parent: Node, fill := PAPER, icon := "", size := 36, height := 100) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(height, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	button.add_theme_font_override("font", DISPLAY)
	button.add_theme_font_size_override("font_size", size)
	var ink := PAPER if fill in [GO, RED, INK] else INK
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color",
			"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_disabled_color"]:
		button.add_theme_color_override(state, Color(ink, 0.5) if "disabled" in state else ink)
	# an icon alone fills the button; beside words it is drawn just before them, as one group
	var mark := int(size * 1.0)
	if icon and text.is_empty():
		button.icon = ICONS[icon]
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width", int(height * 0.48))
	elif icon:
		button.set_meta("mark", mark + 16)
		button.draw.connect(func() -> void:
			var font := button.get_theme_font("font")
			var words := font.get_string_size(tr(button.text), HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
			var x := (button.size.x + mark + 16 - words) / 2 - mark - 16
			button.draw_texture_rect(ICONS[icon], Rect2(x, (button.size.y - 8 - mark) / 2, mark, mark), false,
				Color(ink, 0.5) if button.disabled else ink))
	var radius := mini(34, height / 3)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var colour := fill.lerp(Color("9a9ca6"), 0.55) if state == "disabled" else (fill.darkened(0.1) if state == "pressed" else fill)
		var style := _style(colour, radius, 14, 3 if state == "pressed" else 10)
		style.content_margin_left += button.get_meta("mark", 0)
		button.add_theme_stylebox_override(state, style)
	var focus := _style(Color.TRANSPARENT, radius, 14)
	focus.draw_center = false
	focus.set_border_width_all(5)
	focus.border_color = Color.WHITE
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(func() -> void:
		tapped.emit()
		action.call())
	if text:
		button.resized.connect(_fit.bind(button), CONNECT_DEFERRED)
	parent.add_child(button)
	return button

# A square button with only an icon; the name is for screen readers.
func _icon_button(icon: String, spoken: String, action: Callable, parent: Node, fill := PAPER, height := 96) -> Button:
	var button := _button("", action, parent, fill, icon, 36, height)
	button.accessibility_name = tr(spoken)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return button

# Long translations shrink to stay inside their button.
func _fit(button: Button) -> void:
	var font := button.get_theme_font("font")
	if not button.has_meta("size"):
		button.set_meta("size", button.get_theme_font_size("font_size"))
	var font_size: int = button.get_meta("size")
	var room: float = button.size.x - 36 - button.get_meta("mark", 0)
	while font_size > 14 and font.get_string_size(tr(button.text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
		font_size -= 2
	button.add_theme_font_size_override("font_size", font_size)

func _row(parent: Node, separation := 16) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", separation)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)
	return row

func _spacer(parent: Node) -> void:
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(space)

func _clear(dim: bool) -> void:
	for child in _screen.get_children():
		_screen.remove_child(child)
		child.queue_free()
	_screen.modulate.a = 1.0
	_screen.show()
	_scrim.visible = dim
	_run.hide()

# A sheet of paper over the scene: title, optional close, then its rows.
func _sheet(title: String, closable := true) -> VBoxContainer:
	var panel := _panel(_screen, PAPER, 40, 28)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 18)
	panel.add_child(rows)
	var head := _row(rows)
	var name := _label(head, title, 52, INK)
	# a long title in another language wraps, so it cannot widen the sheet
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if closable:
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_icon_button("close", "Back", func() -> void: back_pressed.emit(), head, Color("e7e2d6"), 84)
	return rows

# --- screens ---

# vehicle: name, owned, perk, level, metres, next (metres for the next level, 0 at the top), gain,
# needs (coins, metres, missions to unlock), driven and done so far
func show_home(best: int, coins: int, vehicle: Dictionary) -> void:
	_clear(false)
	_newcomer = best == 0
	var top := _row(_screen)
	_chip(top, "coin", str(coins))
	_chip(top, "flag", str(best))
	_spacer(top)
	_icon_button("trophy", "Top runs", _page("board"), top).name = "Runs"
	_icon_button("gear", "Settings", _page("settings"), top).name = "Gear"

	# above the name, so it does not hide the vehicle
	var city: Array = vehicle["city"]
	if updater:
		updater.place(_button(updater.label(), updater.tap, _screen, MARIGOLD, "", 30, 72))

	# the name, painted like the back of a truck
	var logo := VBoxContainer.new()
	logo.add_theme_constant_override("separation", -46)
	_screen.add_child(logo)
	for line: Array in [["Gully", 96, PAPER], ["Getaway", 118, MARIGOLD]]:
		var word := _outlined(logo, line[0], line[1], line[2])
		word.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		word.add_theme_constant_override("outline_size", 30)
		word.add_theme_color_override("font_shadow_color", RED)
		word.add_theme_constant_override("shadow_offset_y", 12)
		word.add_theme_constant_override("shadow_outline_size", 30)
	var goal := _outlined(_screen, tr("City level %d: drive %d m") % city, 32, PAPER)
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spacer(_screen)

	var picker := _row(_screen, 14)
	_icon_button("left", "Previous vehicle", func() -> void: vehicle_pressed.emit(-1), picker)
	var card := _panel(picker, PAPER, 32, 18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var about := VBoxContainer.new()
	about.add_theme_constant_override("separation", 4)
	card.add_child(about)
	_label(about, vehicle["name"], 46, INK)
	if vehicle["owned"]:
		_note(about, "+ " + tr(vehicle["perk"]), 24, GO)
		_note(about, "− " + tr(vehicle["minus"]), 24, RED)
		_bars(about, vehicle["bars"])
		_mastery(about, vehicle)
		_button("Upgrades", _page("upgrade"), about, MARIGOLD, "up", 30, 72).name = "Upgrades"
	else:
		var needs: Dictionary = vehicle["needs"]
		for need: Array in [["Distance %d / %d m", vehicle["driven"], needs["metres"]],
				["Missions %d / %d", vehicle["done"], needs["missions"]], ["Coins %d / %d", coins, needs["coins"]]]:
			_note(about, tr(need[0]) % [mini(need[1], need[2]), need[2]], 24, GO if need[1] >= need[2] else INK)
			_bar(about, float(need[1]) / need[2])
	_icon_button("right", "Next vehicle", func() -> void: vehicle_pressed.emit(1), picker)

	if vehicle["owned"]:
		_button("Play", func() -> void: play_pressed.emit(), _screen, GO, "play", 62, 140)
	else:
		var needs: Dictionary = vehicle["needs"]
		var price := _button(tr("Unlock: %d coins") % needs["coins"], func() -> void: unlock_pressed.emit(), _screen, MARIGOLD, "lock", 44, 140)
		price.disabled = coins < needs["coins"] or vehicle["driven"] < needs["metres"] or vehicle["done"] < needs["missions"]

func _bars(parent: Node, bars: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 2)
	parent.add_child(grid)
	for bar: Array in bars:
		_label(grid, bar[0], 20, MUTED, BODY).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_bar(grid, bar[1])
		var made: ProgressBar = grid.get_child(grid.get_child_count() - 1)
		made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		made.size_flags_vertical = Control.SIZE_SHRINK_CENTER

# Level dots and a bar toward the next upgrade.
func _mastery(parent: Node, vehicle: Dictionary) -> void:
	var dots := _row(parent, 8)
	_label(dots, tr("Level %d") % (vehicle["level"] + 1), 24, INK, BODY)
	for i in LEVELS:
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(18, 18)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", _style(GO if i < vehicle["level"] else Color("d9d3c4"), 9, 0))
		dots.add_child(dot)
	if vehicle["next"]:
		var from: int = [0, 1500, 5000][vehicle["level"]]
		_bar(parent, float(vehicle["metres"] - from) / (vehicle["next"] - from))
		_note(parent, tr(vehicle["gain"]) + " " + (tr("in %d m") % (vehicle["next"] - vehicle["metres"])).replace(" m", "\u00a0m"), 22)

func _bar(parent: Node, part: float) -> void:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(0, 14)
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = clampf(part, 0.0, 1.0)
	bar.add_theme_stylebox_override("background", _style(Color("d9d3c4"), 7, 0))
	bar.add_theme_stylebox_override("fill", _style(GO, 7, 0))
	parent.add_child(bar)

# rows: perk, name, level, price in XP (0 at the top)
func show_upgrades(xp: int, vehicle: String, levels: int, rows: Array) -> void:
	_clear(true)
	var sheet := _sheet("Upgrades")
	_label(sheet, vehicle, 40, INK)
	_label(sheet, tr("%d XP") % xp, 48, GO).name = "Xp"
	_note(sheet, "Each level adds x0.1 to your score", 24)
	for entry: Dictionary in rows:
		var row := _row(sheet)
		var about := VBoxContainer.new()
		about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(about)
		_note(about, entry["name"], 30, INK).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var dots := HBoxContainer.new()
		dots.add_theme_constant_override("separation", 8)
		about.add_child(dots)
		for i in levels:
			var dot := Panel.new()
			dot.custom_minimum_size = Vector2(36, 18)
			dot.add_theme_stylebox_override("panel", _style(GO if i < entry["level"] else Color("d9d3c4"), 9, 0))
			dots.add_child(dot)
		var perk: String = entry["perk"]
		var words := tr("%d XP") % entry["price"] if entry["price"] else "Max"
		var buy := _button(words, func() -> void: upgrade_pressed.emit(perk), row, MARIGOLD, "", 30, 84)
		buy.name = "Buy_" + perk
		buy.disabled = not entry["price"] or xp < entry["price"]
		buy.size_flags_horizontal = Control.SIZE_SHRINK_END
		buy.custom_minimum_size.x = 210

func _page(name: String) -> Callable:
	return func() -> void: page_pressed.emit(name)

# A settings line: icon, words, then the control at the far end.
func _line(parent: Node, icon: String, text: String) -> HBoxContainer:
	var row := _row(parent)
	_picture(row, icon, 46, INK)
	var label := _label(row, text, 36, INK)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	return row

# An on/off switch: green with the knob right when on.
func _switch(parent: Node, name: String, spoken: String) -> void:
	var button := Button.new()
	button.custom_minimum_size = Vector2(132, 76)
	button.accessibility_name = tr(spoken)
	button.name = name
	var on: bool = switches[name]
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, _style(GO if on else Color("b9b4a6"), 38, 0))
	button.draw.connect(func() -> void:
		button.draw_circle(Vector2(button.size.x - 38 if on else 38.0, button.size.y / 2), 30, Color.WHITE))
	button.pressed.connect(func() -> void:
		tapped.emit()
		switch_pressed.emit(name))
	parent.add_child(button)

func show_settings(locale: String, build: String) -> void:
	_clear(true)
	var rows := _sheet("Settings")
	_note(rows, "Audio", 24)
	for entry: Array in [["music", "Music"], ["sound", "Sound"]]:
		_switch(_line(rows, entry[0], entry[1]), entry[0], entry[1])
	_note(rows, "Game", 24)
	var language := _button(I18n.NAMES.get(locale, "English"), func() -> void: language_pressed.emit(),
		_line(rows, "globe", "Language"), MARIGOLD, "", 32, 76)
	language.size_flags_horizontal = Control.SIZE_SHRINK_END
	language.custom_minimum_size.x = 220
	_button("How to play", _page("help"), rows, Color("e7e2d6"), "flag", 32, 84)
	_button("Terms and privacy", _page("legal"), rows, Color("e7e2d6"), "page", 32, 84)
	var site := _button(WEBSITE.trim_prefix("https://"), func() -> void: OS.shell_open(WEBSITE), rows, Color("e7e2d6"), "", 30, 72)
	site.name = "Website"
	site.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_note(rows, tr("Version %s") % build + "\nHarshit Bargujar • Krafter Labs", 22)

func show_help() -> void:
	_clear(true)
	var rows := _sheet("How to play")
	for move: Array in [["sides", "Swipe left or right to change lane"], ["up", "Swipe up or tap to jump"], ["down", "Swipe down in the air to land early"],
			["flag", "At a rail crossing, take the open lane"],
			["flag", "At a red light, be in the green lane"], ["flag", "Potholes and hits damage you. A full bar or a big vehicle ends the run"]]:
		var row := _row(rows)
		_picture(row, move[0], 56, INK)
		var words := _note(row, move[1], 28, INK)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

func show_legal() -> void:
	_clear(true)
	var rows := _sheet("Terms and privacy")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 860)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rows.add_child(scroll)
	var text := _label(scroll, FileAccess.get_file_as_string("res://legal.txt"), 25, INK, BODY)
	text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_PASS

func show_crash(score: int, distance: int, tenths: int, best: int, coins: int, xp: int, rank: int, caught := false, upgrade := "", revive_cost := 0) -> void:
	_clear(true)
	var card := _panel(_screen, PAPER, 40, 28)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	card.add_child(rows)
	_label(_panel(rows, RED, 24, 10), "Busted!" if caught else "Dhadaam!", 56, PAPER)
	_note(rows, "Score", 30)
	_label(rows, str(score), 110, INK)
	_label(rows, tr("%d m") % distance + "   x%.1f" % (tenths / 10.0), 40, INK)
	_note(rows, tr("New best run!") if rank == 0 else (tr("Number %d on your board") % (rank + 1) if rank > 0 else tr("Best %d") % best), 30)
	var won := _row(rows)
	_picture(won, "coin", 48)
	_label(won, "+%d" % coins, 44, INK)
	_label(won, "   +" + tr("%d XP") % xp, 44, GO)
	if upgrade:
		_note(rows, tr("Level up: %s") % tr(upgrade), 30, GO)
	var again := _button("Play again", func() -> void: play_pressed.emit(), _screen, GO, "retry", 52, 130)
	var more: Button
	if revive_cost:
		more = _button(tr("Continue: %d coins") % revive_cost, func() -> void: revive_pressed.emit(), _screen, MARIGOLD, "play")
		more.disabled = true
	var home := _button("Home", func() -> void: home_pressed.emit(), _screen, PAPER, "home")
	# nothing can be tapped while it cannot be seen
	again.disabled = true
	home.disabled = true
	_screen.modulate.a = 0.0
	# the wreck gets a moment before the panel covers it
	var fade := again.create_tween()
	fade.tween_property(_screen, "modulate:a", 1.0, 0.25).set_delay(1.1)
	fade.tween_callback(func() -> void:
		again.disabled = false
		if more:
			more.disabled = false
		home.disabled = false)

func show_pause(missions: Array = []) -> void:
	_clear(true)
	var rows := _sheet("Paused", false)
	_button("Keep driving", func() -> void: resume_pressed.emit(), rows, GO, "play", 48, 130)
	for mission: Array in missions:
		_note(rows, mission[0], 26, INK)
		_bar(rows, mission[1])
	for entry: Array in [["music", "Music"], ["sound", "Sound"]]:
		_switch(_line(rows, entry[0], entry[1]), entry[0], entry[1])
	_button("Home", func() -> void: home_pressed.emit(), rows, Color("e7e2d6"), "home")

func show_board(scores: RefCounted, highlight: int, vehicle := "") -> void:
	_clear(true)
	var rows := _sheet("Top runs")
	# one button steps through everyone, then each vehicle that has a run
	var keys: Array = [""] + scores.boards.keys().filter(func(k: String) -> bool: return k != "")
	var next: String = keys[(keys.find(vehicle) + 1) % keys.size()]
	_button(vehicle if vehicle else "All vehicles", func() -> void: show_board(scores, highlight, next), rows, MARIGOLD, "sides", 28, 72)
	var board: Array = scores.top(vehicle)
	if board.is_empty():
		_note(rows, "No runs yet. Drive one!", 32)
	for i in board.size():
		var mine: bool = vehicle == "" and i == highlight
		var plate := _panel(rows, MARIGOLD if mine else Color("f0ebde"), 18, 8)
		var row := _row(plate)
		_label(row, "%d" % (i + 1), 32, INK).custom_minimum_size.x = 54
		var points := _label(row, str(board[i]["score"]), 34, INK)
		points.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		points.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_label(row, tr("%d m") % board[i]["distance"], 24, INK, BODY)
		_picture(row, "coin", 30)
		_label(row, str(board[i]["coins"]), 26, INK, BODY).custom_minimum_size.x = 64
		_label(row, board[i]["date"], 22, INK, BODY)

func show_run() -> void:
	# everything over the road lets swipes through, except the pause button
	for control: Control in _run.find_children("*", "Container", true, false):
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.hide()
	_scrim.hide()
	_run.show()
	if _newcomer and not _coach.visible:
		_newcomer = false
		_coach.show()
		_coach.modulate.a = 1.0
		var fade := _coach.create_tween()
		fade.tween_property(_coach, "modulate:a", 0.0, 0.6).set_delay(4.0)
		fade.tween_callback(_coach.hide)

func is_open() -> bool:
	return _screen.visible

func set_score(score: int, distance: int, tenths: int, coins: int, multiplier: int) -> void:
	_score.text = str(score)
	_metres.text = tr("%d m") % distance + "   x%.1f" % (tenths / 10.0)
	_coins.text = str(coins) + ("  x%d" % multiplier if multiplier > 1 else "")

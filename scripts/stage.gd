class_name Stage
extends CanvasLayer
## Everything you see that isn't the player, a coin or a real shadow:
## the firelit cave wall, the closing rock, the HUD, pop-ups and the countdown.
##
## The idea is Plato's cave: the projector is the fire, the turntable is the
## procession of objects, the wall is the cave wall the shadows fall on.
##
## Design rules (the camera reads anything dark as a shadow):
##   - the wall is warm sandstone lit from below by the fire, with a gentle flicker
##   - violet is the colour of the shadow world: text, and the rock that closes in
##   - gold for sunbeams (pieces of daylight from outside the cave) and embers
##   - one typeface: Pixelify Sans, to match her blocky style
##   - nothing darker than the colours below, ever

const SCREEN := Vector2(1920, 1080)

const FIRE_NEAR := Color("fff6e6")   # wall right above the fire
const FIRE_MID := Color("fde8c8")
const FIRE_FAR := Color("f5d6ad")    # top corners, furthest from the fire
const VIOLET := Color("7b5cff")
const VIOLET_SOFT := Color("a690ff")
const VIOLET_DEEP := Color("5a3fd8")   # small text on the rock
const GOLD := Color("ffc53d")
const GOLD_LIGHT := Color("ffe38a")
const GOLD_DEEP := Color("f2a91f")
const ROCK := Color("b3a0ee")         # violet stone (bright enough for the camera)
const ROCK_LIGHT := Color("cbbdf6")
const ROCK_SHADE := Color("9f89e3")
const EMBER := Color("ffb547")        # firelight catching the rock's edge
const WHITE := Color("ffffff")

const JAG := 24.0    # height of one step of the rock's jagged edge
const RIM := 6.0     # ember rim on the rock's inner edge
const OVERLAP := 64.0  # closed walls overlap this much each way, so the seam is a jagged crack
# How far each step of the jagged edge sits back from the rock face (pixels).
const JAG_DEPTH := [0, 18, 36, 24, 12, 0, 42, 54, 36, 18, 24, 6, 0, 30, 60, 42, 18, 6, 24, 0,
	18, 42, 24, 6, 30, 48, 24, 0, 12, 36, 18, 42, 60, 30, 12, 0, 24, 6, 42, 18, 0, 30, 48, 24, 6]

var _stones: Array = []   # [dx from the inner edge, y, w, h] for the pixel-stone texture

## Inner edges of the two rock walls. 0 / 1920 = fully open, 960 / 960 = closed.
## (Called "curtains" in main.gd, since they open and close like stage curtains.)
var curtain_left := 0.0
var curtain_right := SCREEN.x
var show_curtains := false

var _lamp: TextureRect
var _embers: Array = []
var _title: Control
var _title_name: Label
var _title_sub: Label

var _bold: Font
var _medium: Font
var _canvas: Node2D
var _coins: Label
var _timer: Label
var _best: Label
var _status: Label
var _message: Label
var _big: Label
var _result: Control
var _result_score: Label
var _result_lines: Label
var _result_hint: Label
var _message_time := 0.0
var _big_time := 0.0
var _flash := 0.0
var _flash_color := WHITE
var _clock := 0.0
var _popups: Array = []    # {pos, text, t}
var _sparks: Array = []    # {pos, vel, t}
var show_coin_icon := true
## The day-one look: plain white wall, no fire, no rock, just a grey score.
var sketch := false
var _paper: ColorRect
var _sketch_score: Label


func _ready() -> void:
	layer = 10
	_bold = _load_font("res://fonts/PixelifySans-Bold.woff")
	_medium = _load_font("res://fonts/PixelifySans-Medium.woff")

	var lamp := CanvasLayer.new()
	lamp.layer = -10
	add_child(lamp)
	_lamp = _make_lamp()
	lamp.add_child(_lamp)
	_paper = ColorRect.new()
	_paper.color = WHITE
	_paper.size = SCREEN
	_paper.visible = false
	lamp.add_child(_paper)
	_make_stones()
	for i in 7:
		_embers.append(_new_ember(true))

	_canvas = Node2D.new()
	add_child(_canvas)
	_canvas.draw.connect(_draw_stage)

	_coins = _label(_bold, 56, VIOLET, Vector2(112, 22), Vector2(400, 80))
	_timer = _label(_bold, 56, VIOLET, Vector2(SCREEN.x - 448, 22), Vector2(400, 80), HORIZONTAL_ALIGNMENT_RIGHT)
	_best = _label(_medium, 28, VIOLET, Vector2(SCREEN.x - 448, 88), Vector2(400, 40), HORIZONTAL_ALIGNMENT_RIGHT)
	_status = _label(_medium, 28, VIOLET_SOFT, Vector2(48, SCREEN.y - 76), Vector2(1200, 40))
	_sketch_score = _label(ThemeDB.fallback_font, 44, Color("a3a3a3"), Vector2(48, 28), Vector2(400, 60))
	_sketch_score.label_settings.outline_size = 0
	_sketch_score.visible = false
	_message = _label(_bold, 72, VIOLET, Vector2(0, 150), Vector2(SCREEN.x, 100), HORIZONTAL_ALIGNMENT_CENTER)
	_message.modulate.a = 0.0
	# countdown sits in the empty upper stage, above the shadows
	_big = _label(_bold, 240, VIOLET, Vector2(0, 110), Vector2(SCREEN.x, 300), HORIZONTAL_ALIGNMENT_CENTER)
	_big.pivot_offset = _big.size / 2.0
	_big.modulate.a = 0.0

	_result = Control.new()
	_result.size = SCREEN
	_result.visible = false
	add_child(_result)
	_result_score = _label(_bold, 260, WHITE, Vector2(0, 250), Vector2(SCREEN.x, 300), HORIZONTAL_ALIGNMENT_CENTER, _result)
	_result_lines = _label(_bold, 56, VIOLET_DEEP, Vector2(0, 540), Vector2(SCREEN.x, 230), HORIZONTAL_ALIGNMENT_CENTER, _result)
	_result_hint = _label(_medium, 36, VIOLET_DEEP, Vector2(0, 850), Vector2(SCREEN.x, 60), HORIZONTAL_ALIGNMENT_CENTER, _result)
	for l in [_result_score, _result_lines, _result_hint]:
		l.label_settings.outline_size = 0

	_title = Control.new()
	_title.size = SCREEN
	_title.visible = false
	add_child(_title)
	_title_name = _label(_bold, 200, WHITE, Vector2(0, 300), Vector2(SCREEN.x, 260), HORIZONTAL_ALIGNMENT_CENTER, _title)
	_title_sub = _label(_bold, 56, VIOLET_DEEP, Vector2(0, 570), Vector2(SCREEN.x, 80), HORIZONTAL_ALIGNMENT_CENTER, _title)
	for l in [_title_name, _title_sub]:
		l.label_settings.outline_size = 0


func _process(delta: float) -> void:
	_clock += delta
	# firelight: a few layered wobbles, never more than a few percent
	var f := 0.985 + 0.01 * sin(_clock * 7.3) + 0.006 * sin(_clock * 13.1 + 1.7) + 0.004 * sin(_clock * 23.0)
	_lamp.modulate = Color(f, f, f)
	for e in _embers:
		e.t += delta
		e.pos += Vector2(sin(e.t * e.sway) * 14.0, -e.rise) * delta
		if e.pos.y < 120.0 or e.t > e.life:
			e.merge(_new_ember(false), true)
	if _message_time > 0.0:
		_message_time -= delta
		_message.modulate.a = clampf(_message_time * 2.0, 0.0, 1.0)
	if _big_time > 0.0:
		_big_time -= delta
		_big.modulate.a = clampf(_big_time * 1.6, 0.0, 1.0)
		_big.scale = Vector2.ONE * (1.0 + 0.18 * clampf(_big_time - 0.7, 0.0, 1.0) / 0.3)
	_flash = maxf(_flash - delta * 3.0, 0.0)
	for p in _popups:
		p.t += delta
	_popups = _popups.filter(func(p): return p.t < 0.7)
	for s in _sparks:
		s.t += delta
		s.pos += s.vel * delta
		s.vel *= 0.9
	_sparks = _sparks.filter(func(s): return s.t < 0.45)
	_canvas.queue_redraw()


# --- API used by main.gd --------------------------------------------------------

func set_hud(coins: String, timer: String, best: String) -> void:
	_coins.text = coins
	_timer.text = timer
	_best.text = best


## Switch between the day-one look and the cave.
func set_sketch(on: bool) -> void:
	sketch = on
	_paper.visible = on
	_lamp.visible = not on
	if on:
		show_curtains = false
		_title.visible = false
		_result.visible = false
		_message_time = 0.0
		_message.modulate.a = 0.0
		_big_time = 0.0
		_big.modulate.a = 0.0
	set_hud_visible(true)


func set_sketch_score(n: int) -> void:
	_sketch_score.text = str(n)


func set_status(text: String) -> void:
	_status.text = text


func message(text: String, seconds := 2.0) -> void:
	_message.text = text
	_message_time = seconds


func countdown(n: int) -> void:
	_big.text = str(n)
	_big_time = 1.0
	_message_time = 0.0
	_message.modulate.a = 0.0


func flash(color: Color, strength := 0.35) -> void:
	_flash_color = color
	_flash = strength


func popup(pos: Vector2, text: String) -> void:
	_popups.append({"pos": pos, "text": text, "t": 0.0})
	for i in 8:
		var a := TAU * i / 8.0 + randf_range(-0.2, 0.2)
		_sparks.append({"pos": pos, "vel": Vector2.from_angle(a) * randf_range(260.0, 420.0), "t": 0.0})


func show_result(score: int, lines: Array, hint: String) -> void:
	_result_score.text = str(score)
	_result_lines.text = "\n".join(lines)
	_result_hint.text = hint
	_result.visible = true
	set_hud_visible(false)


func show_title(name: String, sub: String) -> void:
	_title_name.text = name
	_title_sub.text = sub
	_title.visible = true
	set_hud_visible(false)


func hide_title() -> void:
	if _title.visible:
		set_hud_visible(true)
	_title.visible = false


func hide_result() -> void:
	if _result.visible:
		set_hud_visible(true)
	_result.visible = false


func set_hud_visible(on: bool) -> void:
	for l in [_coins, _timer, _best, _status]:
		l.visible = on and not sketch
	show_coin_icon = on and not sketch
	_sketch_score.visible = on and sketch


# --- Drawing ----------------------------------------------------------------------

func _draw_stage() -> void:
	if sketch:
		_canvas.draw_rect(Rect2(0, SCREEN.y - 4.0, SCREEN.x, 4.0), Color("d4d4d4"))  # the floor
		if _flash > 0.0:
			_canvas.draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(_flash_color, _flash))
		return
	for e in _embers:
		var a: float = clampf(minf(e.t / 0.8, (e.life - e.t) / 1.2), 0.0, 1.0) * 0.8
		var sz: float = e.size
		_canvas.draw_rect(Rect2(e.pos.snapped(Vector2(sz, sz)), Vector2(sz, sz)), Color(EMBER if e.hot else GOLD_LIGHT, a))
	if show_curtains:
		_draw_rock(0.0, curtain_left, 1.0)
		_draw_rock(curtain_right, SCREEN.x, -1.0)
	if show_coin_icon and _coins.visible:
		draw_pixel_sun(_canvas, Vector2(72, 62), 4.0, int(_clock * 4.0) % 2, 0.0)
	for s in _sparks:
		var a: float = 1.0 - s.t / 0.45
		var sz: float = 8.0 * a + 2.0
		_canvas.draw_rect(Rect2(s.pos - Vector2(sz, sz) / 2.0, Vector2(sz, sz)), Color(GOLD, a))
	for p in _popups:
		var a: float = 1.0 - p.t / 0.7
		var y: float = p.pos.y - 40.0 - 50.0 * p.t
		_canvas.draw_string(_bold, Vector2(p.pos.x - 40.0, y), p.text, HORIZONTAL_ALIGNMENT_CENTER, 80.0, 40, Color(VIOLET, a))
	if _flash > 0.0:
		_canvas.draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(_flash_color, _flash))


## One rock wall from x0 to x1. `side` +1 = left wall (inner edge at x1).
## The jagged edge and the stones are anchored to the inner edge, so the rock
## slides in as one piece. When the walls overlap (closed), the ember rim fades
## and the right wall's jagged edge reads as a crack in the rock.
func _draw_rock(x0: float, x1: float, side: float) -> void:
	if x1 - x0 < 1.0:
		return
	var inner := x1 if side > 0.0 else x0
	var outer := x0 if side > 0.0 else x1
	var open_amount := clampf((curtain_right - curtain_left + OVERLAP) / 120.0, 0.0, 1.0)
	var rows := int(ceilf(SCREEN.y / JAG))
	for r in rows:
		var depth: float = JAG_DEPTH[(r * 7 + (0 if side > 0.0 else 19)) % JAG_DEPTH.size()]
		var edge := inner - side * depth
		var a := minf(outer, edge)
		var b := maxf(outer, edge)
		if b - a < 0.5:
			continue
		var row := Rect2(a, r * JAG, b - a, JAG)
		_canvas.draw_rect(row, ROCK)
		# a shaded lip just behind the edge
		var lip := Rect2(minf(edge - side * 12.0, edge), r * JAG, 12.0, JAG).intersection(row)
		if lip.size.x > 0.0:
			_canvas.draw_rect(lip, ROCK_SHADE)
		if open_amount > 0.05:
			var rim := RIM * open_amount
			_canvas.draw_rect(Rect2(edge - (rim if side > 0.0 else 0.0), r * JAG, rim, JAG), EMBER)
	# bevelled pixel stones: light top-left face, shaded bottom-right
	var clip := Rect2(x0, 0, x1 - x0, SCREEN.y)
	for st in _stones:
		var sx: float = inner - side * float(st[0]) - (float(st[2]) if side > 0.0 else 0.0)
		var stone := Rect2(sx, st[1], st[2], st[3])
		if stone.end.x < x0 or stone.position.x > x1:
			continue
		var shade := Rect2(stone.position + Vector2(6, 6), stone.size).intersection(clip)
		var face := stone.intersection(clip)
		if shade.size.x > 0.0:
			_canvas.draw_rect(shade, ROCK_SHADE)
		if face.size.x > 0.0:
			_canvas.draw_rect(face, ROCK_LIGHT)
			var core := Rect2(face.position + Vector2(6, 6), face.size - Vector2(6, 6))
			if core.size.x > 0.0 and core.size.y > 0.0:
				_canvas.draw_rect(core, ROCK)


func _make_stones() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var y := -12.0
	while y < SCREEN.y:
		var dx := rng.randf_range(80.0, 200.0)
		while dx < SCREEN.x + 200.0:
			var w := snappedf(rng.randf_range(36.0, 96.0), 6.0)
			var h := snappedf(rng.randf_range(24.0, 48.0), 6.0)
			_stones.append([dx, y + snappedf(rng.randf_range(-12.0, 12.0), 6.0), w, h])
			dx += w + rng.randf_range(90.0, 260.0)
		y += rng.randf_range(54.0, 90.0)


## A pixel-art sunbeam: a little sun whose rays flicker between two shapes.
## `frame` 0/1 picks the ray shape, `pulse` 0..1 grows the rays slightly.
static func draw_pixel_sun(ci: CanvasItem, center: Vector2, px: float, frame: int, pulse: float) -> void:
	const DISC := [1.5, 2.5, 2.5, 2.5, 1.5]   # half widths of a 5x5 disc, in sun pixels
	var c := center - Vector2(0.5, 0.5) * px
	# straight and diagonal rays together; the two sets swap which is longer
	var long_len := 5 + int(roundf(pulse))
	var short_len := 4
	var straight := long_len if frame == 0 else short_len
	var diagonal := short_len if frame == 0 else long_len - 1
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		for k in range(3, straight + 1):
			ci.draw_rect(Rect2(c + d * k * px, Vector2(px, px)), EMBER if k == straight else GOLD)
	for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		for k in range(2, diagonal):
			ci.draw_rect(Rect2(c + d * k * px, Vector2(px, px)), EMBER if k == diagonal - 1 else GOLD)
	for r in DISC.size():
		var hw: float = DISC[r]
		ci.draw_rect(Rect2(c + Vector2(-hw + 0.5, r - 2) * px, Vector2(hw * 2.0, 1.0) * px), GOLD)
	# bright centre and a highlight
	ci.draw_rect(Rect2(c + Vector2(-1, -1) * px, Vector2(3, 3) * px), GOLD_LIGHT)
	ci.draw_rect(Rect2(c + Vector2(-1, -1) * px, Vector2(1, 1) * px), WHITE)


# --- Setup helpers ------------------------------------------------------------------

func _make_lamp() -> TextureRect:
	# The fire is below and behind the viewer: brightest low and in the middle.
	var g := Gradient.new()
	g.set_color(0, FIRE_NEAR)
	g.set_color(1, FIRE_FAR)
	g.add_point(0.5, FIRE_MID)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 1.05)
	tex.fill_to = Vector2(1.15, -0.1)
	tex.width = 480
	tex.height = 270
	var rect := TextureRect.new()
	rect.texture = tex
	rect.size = SCREEN
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	return rect


func _new_ember(anywhere: bool) -> Dictionary:
	return {
		"pos": Vector2(randf_range(200.0, SCREEN.x - 200.0), randf_range(300.0, SCREEN.y) if anywhere else SCREEN.y + 10.0),
		"rise": randf_range(30.0, 70.0),
		"sway": randf_range(0.6, 1.6),
		"t": 0.0,
		"life": randf_range(6.0, 12.0),
		"size": 6.0 if randf() < 0.7 else 9.0,
		"hot": randf() < 0.5,
	}


func _load_font(path: String) -> Font:
	var f = load(path)
	if f is FontFile:
		f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		f.hinting = TextServer.HINTING_NONE
		return f
	return ThemeDB.fallback_font


func _label(font: Font, size: int, color: Color, pos: Vector2, box: Vector2,
		align := HORIZONTAL_ALIGNMENT_LEFT, parent: Node = null) -> Label:
	var l := Label.new()
	var s := LabelSettings.new()
	s.font = font
	s.font_size = size
	s.font_color = color
	s.outline_size = maxi(6, size / 9)   # white outline: readable over curtains, bright for the camera
	s.outline_color = WHITE
	s.line_spacing = -size * 0.1
	l.label_settings = s
	l.position = pos
	l.size = box
	l.horizontal_alignment = align
	(parent if parent else self).add_child(l)
	return l

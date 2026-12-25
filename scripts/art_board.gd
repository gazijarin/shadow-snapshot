class_name ArtBoard
extends CanvasLayer
## The character sheet (key 4): the day-one capsule next to Gazi the cavewoman,
## her poses, the colours and the props. Made for filming the "arts and crafts"
## part of the video. Everything on it is live: she blinks, runs and sways.

const SCREEN := Vector2(1920, 1080)
const BG := Color("fff6e6")
const GRID_COLOR := Color(0.48, 0.36, 1.0, 0.06)

# name, colour
const SWATCHES := [
	["hair", "2b2340"], ["skin", "efd3bf"], ["hide", "e8a15a"], ["spots", "a8612b"],
	["bone", "f4efe6"], ["rock", "b3a0ee"], ["sunbeam", "ffc53d"], ["text", "7b5cff"],
]
const POSES := ["idle", "run", "jump", "fall"]

var _bold: Font
var _medium: Font
var _canvas: Node2D
var _clock := 0.0


func _ready() -> void:
	layer = 15
	visible = false
	_bold = _font("res://fonts/PixelifySans-Bold.woff")
	_medium = _font("res://fonts/PixelifySans-Medium.woff")

	var bg := ColorRect.new()
	bg.color = BG
	bg.size = SCREEN
	add_child(bg)
	_canvas = Node2D.new()
	add_child(_canvas)
	_canvas.draw.connect(_draw_board)

	# Before and after, big.
	_figure(Vector2(300, 820), 3.0, "idle", true)
	_figure(Vector2(700, 820), 4.2, "idle", false)
	# Her poses.
	for i in POSES.size():
		_figure(Vector2(1110 + i * 205, 530), 2.6, POSES[i], false)


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	_canvas.queue_redraw()


## A live preview of the player (no physics, no collisions).
func _figure(feet: Vector2, size: float, pose: String, day_one: bool) -> void:
	var p := Player.new()
	p.preview = pose
	p.sketch = day_one
	p.set_physics_process(false)
	p.collision_layer = 0
	p.collision_mask = 0
	p.scale = Vector2(size, size)
	p.position = feet - Vector2(0, Player.HALF_H * size)
	add_child(p)


func _draw_board() -> void:
	var c := _canvas
	# faint pixel grid, like a sprite editor
	for x in range(0, int(SCREEN.x) + 1, 40):
		c.draw_rect(Rect2(x, 0, 2, SCREEN.y), GRID_COLOR)
	for y in range(0, int(SCREEN.y) + 1, 40):
		c.draw_rect(Rect2(0, y, SCREEN.x, 2), GRID_COLOR)

	_text(_bold, "Gazi", Vector2(96, 170), 120, Stage.VIOLET)
	_text(_medium, "character sheet for Gazi's Cave", Vector2(100, 222), 34, Stage.VIOLET_SOFT)

	# before -> after
	_text(_medium, "day one", Vector2(300, 880), 32, Stage.VIOLET_SOFT, true)
	_text(_medium, "now", Vector2(700, 880), 32, Stage.VIOLET_SOFT, true)
	_pixel_arrow(Vector2(440, 700))

	# poses
	_text(_medium, "poses", Vector2(1000, 300), 30, Stage.VIOLET_SOFT)
	for i in POSES.size():
		_text(_medium, POSES[i], Vector2(1110 + i * 205, 585), 28, Stage.VIOLET, true)

	# colours
	_text(_medium, "colours", Vector2(1000, 660), 30, Stage.VIOLET_SOFT)
	for i in SWATCHES.size():
		var x := 1000.0 + i * 104.0
		var col := Color(SWATCHES[i][1])
		c.draw_rect(Rect2(x + 4, 694, 80, 80), Stage.ROCK_SHADE.lerp(BG, 0.55))   # pixel drop shadow
		c.draw_rect(Rect2(x, 690, 80, 80), col)
		_text(_medium, SWATCHES[i][0], Vector2(x + 40, 806), 22, Stage.VIOLET, true)
		_text(_medium, "#" + SWATCHES[i][1], Vector2(x + 40, 832), 18, Stage.VIOLET_SOFT, true)

	# props
	_text(_medium, "props", Vector2(1000, 900), 30, Stage.VIOLET_SOFT)
	Stage.draw_pixel_sun(c, Vector2(1070, 980), 5.0, int(_clock / 0.16) % 2, 0.5 + 0.5 * sin(_clock * 3.0))
	_text(_medium, "sunbeam", Vector2(1130, 992), 26, Stage.VIOLET)
	_rock_chunk(Rect2(1360, 935, 200, 96))
	_text(_medium, "cave rock", Vector2(1590, 992), 26, Stage.VIOLET)


func _pixel_arrow(at: Vector2) -> void:
	var px := 10.0
	for i in 8:
		_canvas.draw_rect(Rect2(at + Vector2(i * px, 0), Vector2(px, px)), Stage.VIOLET_SOFT)
	for k in range(1, 4):
		_canvas.draw_rect(Rect2(at + Vector2((7 - k) * px, -k * px), Vector2(px, px)), Stage.VIOLET_SOFT)
		_canvas.draw_rect(Rect2(at + Vector2((7 - k) * px, k * px), Vector2(px, px)), Stage.VIOLET_SOFT)


## A small piece of the closing rock: violet stone, a jagged right edge with an ember rim.
func _rock_chunk(r: Rect2) -> void:
	var rows := int(r.size.y / Stage.JAG)
	for i in rows:
		var depth: float = Stage.JAG_DEPTH[(i * 7) % Stage.JAG_DEPTH.size()]
		var w := r.size.x - depth
		_canvas.draw_rect(Rect2(r.position.x, r.position.y + i * Stage.JAG, w, Stage.JAG), Stage.ROCK)
		_canvas.draw_rect(Rect2(r.position.x + w - 12.0, r.position.y + i * Stage.JAG, 12.0, Stage.JAG), Stage.ROCK_SHADE)
		_canvas.draw_rect(Rect2(r.position.x + w, r.position.y + i * Stage.JAG, 6.0, Stage.JAG), Stage.EMBER)
	for st in [[20.0, 12.0, 54.0, 30.0], [96.0, 54.0, 42.0, 24.0]]:
		var stone := Rect2(r.position + Vector2(st[0], st[1]), Vector2(st[2], st[3]))
		_canvas.draw_rect(Rect2(stone.position + Vector2(6, 6), stone.size), Stage.ROCK_SHADE)
		_canvas.draw_rect(stone, Stage.ROCK_LIGHT)
		_canvas.draw_rect(Rect2(stone.position + Vector2(6, 6), stone.size - Vector2(6, 6)), Stage.ROCK)


func _text(font: Font, s: String, pos: Vector2, size: int, col: Color, centred := false) -> void:
	if centred:
		_canvas.draw_string(font, pos - Vector2(200, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 400, size, col)
	else:
		_canvas.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _font(path: String) -> Font:
	var f = load(path)
	if f is FontFile:
		f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		f.hinting = TextServer.HINTING_NONE
		return f
	return ThemeDB.fallback_font

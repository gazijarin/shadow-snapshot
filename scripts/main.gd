extends Node2D
## Shadow Snapshot: a platformer whose level is the real shadows on your wall.
## Press SNAPSHOT to freeze the current shadows into glowing platforms that stay
## after you take the object away. Each level gives you a few snapshots.
##
## Ride mode (no snapshots): the shadows on the spinning turntable are moving
## platforms that carry you along. Grab as many coins as you can in 60 seconds.
##
## Controls (controller / keyboard):
##   Levels      L / M   (toggles between Ride mode, where the game starts, and the Snapshot levels)
##   Move        left stick or d-pad / A D or arrows
##   Jump        A / Space, W, Up
##   Snapshot    X or RB / F
##   Reset snaps Y / R
##   Calibrate   Start / C
##   Debug view  Back (View) / Tab   (in debug view: left mouse paints fake shadows, right erases)
##   Next level  N        Full screen  F11
##
## Looks for filming the build story (keyboard):
##   1  day one, before the camera: plain white, a blue capsule, shadows ignored
##   2  day one with the camera on: same look, shadows are solid ground
##   3  the finished cave (Ride mode, title card included)
##   4  character sheet on / off

const GRID := Vector2i(160, 90)   # mask size coming from TouchDesigner
const CELL := 12.0                # screen pixels per mask cell (1920 / 160)
const SCREEN := Vector2(1920, 1080)
# Calibration markers (centres, game pixels) - calibrate.py uses the same numbers.
const CAL_MARKERS := [Vector2(180, 150), Vector2(1740, 150), Vector2(180, 690), Vector2(1740, 690)]
const CAL_MARKER_SIZE := 120.0

# Keep everything you draw BRIGHT. Anything dark looks like a shadow to the camera.
# Snapshot platforms: lavender glass with a violet edge (see stage.gd for the palette).
const FROZEN_FILL := Color("c9b8ff", 0.9)
const FROZEN_EDGE := Color("7b5cff")
const DEBUG_COLOR := Color(1.0, 0.25, 0.25, 0.4)

# Levels. Positions are screen pixels on a 1920x1080 canvas.
# snaps = snapshots you get. floor = an invisible floor along the bottom edge.
const LEVELS := [
	{"name": "Hello, shadow", "snaps": 3, "floor": true, "spawn": Vector2(120, 900),
		"coins": [Vector2(560, 1040), Vector2(960, 760), Vector2(1400, 1040)]},
	{"name": "One block, three steps", "snaps": 3, "floor": true, "spawn": Vector2(120, 900),
		"coins": [Vector2(700, 820), Vector2(1000, 620), Vector2(1300, 420)]},
	{"name": "Sky coin", "snaps": 2, "floor": true, "spawn": Vector2(120, 900),
		"coins": [Vector2(1720, 240)]},
	{"name": "No ground", "snaps": 4, "floor": false, "spawn": Vector2(160, 300),
		"coins": [Vector2(560, 520), Vector2(1000, 520), Vector2(1500, 520)]},
	{"name": "One shot", "snaps": 1, "floor": true, "spawn": Vector2(120, 900),
		"coins": [Vector2(420, 330), Vector2(1500, 330)]},
]
const FREE_PLAY_SNAPS := 5
const FREE_PLAY_SPAWN := Vector2(120, 900)
const RIDE_ROUND := 60.0      # seconds per Ride mode round
const RIDE_COINS := 3         # coins on screen at once
const RIDE_COIN_LIFE := 10.0  # seconds before an unreached coin moves somewhere else
# "The cave closes": in the last SQUEEZE_TIME seconds two rock walls slide in from
# the sides and close around the turntable, leaving SQUEEZE_GAP pixels at the end.
# (In code they're "curtains": they open and close like stage curtains.)
const SQUEEZE_TIME := 20.0
const SQUEEZE_GAP := 380.0
const ZAP_COST := 3           # coins lost when the rock pushes you into the dark
const UNTOUCHED_BONUS := 5    # "Saw the sun" bonus for never touching the rock
const CURTAIN_OPEN_TIME := 1.4
const CURTAIN_CLOSE_TIME := 1.0
const TITLE_TIME := 2.8       # how long the title card shows before the first round
const TITLE := "Gazi's Cave"
const SUBTITLE := "a shadow play"
enum Curtain { OPEN, OPENING, CLOSING, CLOSED, TITLE }

var link: ShadowLink
var live_terrain: Terrain
var frozen_terrain: Terrain
var player: Player
var sfx: Sfx

var live := BitMap.new()     # camera shadows + painted debug shadows
var _prev_live := BitMap.new()  # the previous frame's shadows, to see which way they moved
var frozen := BitMap.new()   # snapshot platforms
var _live_img: Image
var _frozen_img: Image
var _painted_img: Image      # fake shadows painted with the mouse in debug view
var _debug_tex: ImageTexture

var level_index := 0
var free_play := false
var ride := false
var ride_left := 0.0
var ride_best := 0
var ride_over := false
var squeeze_on := false
var squeeze_center := 960.0
var wall_left := 0.0
var wall_right := 1920.0
var zaps := 0
var _last_tick := -1
var snaps_left := 0
var coins_left := 0
var score := 0
var calibrating := false
var debug_view := false
var sketch := false   # the day-one look (keys 1 and 2)
var eyes := true      # false = ignore the camera (key 1)
var art: ArtBoard

var _floor_shape: CollisionShape2D
var _coins: Node2D
var _overlay: Node2D
var stage: Stage
var curtain := Curtain.OPEN
var _curtain_t := 0.0
var _close_from := Vector2(0, 1920)
var _result_lines: Array = []
var _title_shown := false
var _live_dirty := true
var _since_rebuild := 0.0
var _advance_in := -1.0
var _clock := 0.0
var _return_level := 0


func _ready() -> void:
	_setup_input()
	_setup_window()

	_live_img = Image.create_empty(GRID.x, GRID.y, false, Image.FORMAT_RGBA8)
	_frozen_img = Image.create_empty(GRID.x, GRID.y, false, Image.FORMAT_RGBA8)
	_painted_img = Image.create_empty(GRID.x, GRID.y, false, Image.FORMAT_RGBA8)
	_debug_tex = ImageTexture.create_from_image(_live_img)
	live.create(GRID)
	_prev_live.create(GRID)
	frozen.create(GRID)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	link = ShadowLink.new()
	add_child(link)
	link.mask_updated.connect(_on_mask_updated)

	live_terrain = Terrain.new()
	add_child(live_terrain)
	frozen_terrain = Terrain.new()
	frozen_terrain.fill_color = FROZEN_FILL
	frozen_terrain.outline_color = FROZEN_EDGE
	add_child(frozen_terrain)

	_make_bounds()
	_coins = Node2D.new()
	add_child(_coins)
	player = Player.new()
	add_child(player)
	sfx = Sfx.new()
	add_child(sfx)
	_make_ui()
	# The game starts in Ride mode. Press L / M for the Snapshot levels,
	# or launch with  -- --levels  to start there instead.
	if OS.get_cmdline_user_args().has("--levels"):
		load_level(0)
	else:
		start_ride()


func _process(delta: float) -> void:
	_handle_buttons()
	if debug_view:
		_handle_mouse_paint()

	_since_rebuild += delta
	if _live_dirty and _since_rebuild >= 1.0 / 30.0:
		_rebuild_live()

	_clock += delta
	if ride and not art.visible:
		_update_ride(delta)
	if _advance_in > 0.0:
		_advance_in -= delta
		if _advance_in <= 0.0:
			load_level(level_index + 1)

	_update_hud()
	_overlay.queue_redraw()
	if debug_view:
		queue_redraw()


# --- Shadows -----------------------------------------------------------------

func _on_mask_updated() -> void:
	_live_dirty = true


func _rebuild_live() -> void:
	_live_dirty = false
	_since_rebuild = 0.0
	# live = camera mask OR painted mask, all with fast built-in Image calls.
	_live_img.copy_from(link.image)
	_live_img.blend_rect(_painted_img, Rect2i(Vector2i.ZERO, GRID), Vector2i.ZERO)
	# Ignore the camera where the player is drawn: her black hair would
	# otherwise look like a shadow. Her feet and the ground below stay.
	_live_img.fill_rect(_player_drawn_cells(), Color(0, 0, 0, 0))
	if sketch and not eyes:
		_live_img.fill(Color(0, 0, 0, 0))   # day one: the game can't see yet
	# Keep last frame's mask so we can tell which way the shadows moved.
	var old := _prev_live
	_prev_live = live
	live = old
	live.create_from_image_alpha(_live_img, 0.5)
	live_terrain.rebuild(live)
	if debug_view:
		_debug_tex.update(_live_img)
	_carry_player()
	_unstick_player()
	if ride:
		player.spawn_point = _ride_spawn()


## Moving platforms: if the shadow under the player slid sideways since the
## last frame, slide the player with it (so a spinning turntable carries you).
func _carry_player() -> void:
	if not player.is_on_floor() or player._hover > 0.0:
		return
	var cx := clampi(int(player.position.x / CELL), 0, GRID.x - 1)
	var r0 := int((player.position.y + Player.HALF_H) / CELL)
	if r0 < 0 or r0 >= GRID.y - 1:
		return
	if not (_prev_live.get_bit(cx, r0) or _prev_live.get_bit(cx, r0 + 1)):
		return  # standing on a snapshot platform or the floor, not a live shadow
	var best_s := 0
	var best := -1
	var still := 0
	for s in range(-4, 5):
		var hits := 0
		for y in range(r0, mini(r0 + 3, GRID.y)):
			for x in range(maxi(cx - 8, 4), mini(cx + 9, GRID.x - 4)):
				if _prev_live.get_bit(x, y) and live.get_bit(x + s, y):
					hits += 1
		if s == 0:
			still = hits
		if hits > best:
			best = hits
			best_s = s
	if best_s != 0 and best >= 4 and best > still + 2:
		player.position.x += best_s * CELL


## The Snapshot: copy the current shadows into the permanent frozen layer.
func take_snapshot() -> void:
	if snaps_left <= 0:
		sfx.play("deny")
		stage.message("No snapshots left. Press Y to get them back.")
		return
	var shot := _live_img.duplicate() as Image
	# Never freeze a platform on top of the player.
	shot.fill_rect(_player_cells().grow(2), Color(0, 0, 0, 0))
	var before := frozen.get_true_bit_count()
	_frozen_img.blend_rect(shot, Rect2i(Vector2i.ZERO, GRID), Vector2i.ZERO)
	frozen.create_from_image_alpha(_frozen_img, 0.5)
	if frozen.get_true_bit_count() - before < 4:
		sfx.play("deny")
		stage.message("Nothing new to freeze. Cast a shadow first.")
		return
	snaps_left -= 1
	frozen_terrain.rebuild(frozen)
	stage.flash(FROZEN_FILL, 0.4)
	sfx.play("snap")


func reset_snapshots() -> void:
	_clear_frozen()
	snaps_left = FREE_PLAY_SNAPS if free_play else int(LEVELS[level_index]["snaps"])
	stage.message("Snapshots reset")


func _clear_frozen() -> void:
	_frozen_img.fill(Color(0, 0, 0, 0))
	frozen.create_from_image_alpha(_frozen_img, 0.5)
	frozen_terrain.rebuild(frozen)


## If a shadow moved onto the player, lift them out on top of it.
func _unstick_player() -> void:
	var knees := Vector2(0, Player.HALF_H - 8.0)
	for i in 40:
		if not _solid_at(player.position + knees):
			return
		player.position.y -= CELL
		player.velocity.y = minf(player.velocity.y, 0.0)
	player.respawn()


func _solid_at(pos: Vector2) -> bool:
	var c := Vector2i(floori(pos.x / CELL), floori(pos.y / CELL))
	if c.x < 0 or c.y < 0 or c.x >= GRID.x or c.y >= GRID.y:
		return false
	return live.get_bit(c.x, c.y) or frozen.get_bit(c.x, c.y)


## Cells covered by the drawn player (with a margin for camera lag), from above
## her head down to just above her feet.
func _player_drawn_cells() -> Rect2i:
	var m := 24.0
	var a := Vector2i(floori((player.position.x - Player.HALF_W - m) / CELL), floori((player.position.y - Player.HALF_H - m) / CELL))
	var b := Vector2i(floori((player.position.x + Player.HALF_W + m) / CELL), floori((player.position.y + Player.HALF_H - 14.0) / CELL))
	return Rect2i(a, b - a + Vector2i.ONE)


func _player_cells() -> Rect2i:
	var hw := Player.HALF_W
	var hh := Player.HALF_H
	var a := Vector2i(floori((player.position.x - hw) / CELL), floori((player.position.y - hh) / CELL))
	var b := Vector2i(floori((player.position.x + hw) / CELL), floori((player.position.y + hh) / CELL))
	return Rect2i(a, b - a + Vector2i.ONE)


func _handle_mouse_paint() -> void:
	var paint := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var erase := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if not (paint or erase):
		return
	var c := Vector2i(get_global_mouse_position() / CELL)
	_painted_img.fill_rect(Rect2i(c - Vector2i(2, 2), Vector2i(5, 5)), Color(1, 1, 1, 1 if paint else 0))
	_live_dirty = true


# --- Levels ------------------------------------------------------------------

func load_level(i: int) -> void:
	_leave_sketch()
	ride = false
	ride_over = false
	curtain = Curtain.OPEN
	stage.show_curtains = false
	stage.hide_result()
	stage.hide_title()
	player.set_physics_process(not calibrating)
	level_index = mini(i, LEVELS.size())
	free_play = level_index >= LEVELS.size()
	_advance_in = -1.0
	for c in _coins.get_children():
		c.queue_free()
	_clear_frozen()

	if free_play:
		snaps_left = FREE_PLAY_SNAPS
		_floor_shape.set_deferred("disabled", false)
		player.spawn_point = FREE_PLAY_SPAWN
		coins_left = 0
		for n in 3:
			_spawn_random_coin()
		stage.message("Free play")
	else:
		var lvl: Dictionary = LEVELS[level_index]
		snaps_left = int(lvl["snaps"])
		_floor_shape.set_deferred("disabled", not bool(lvl["floor"]))
		player.spawn_point = lvl["spawn"]
		for pos in lvl["coins"]:
			_spawn_coin(pos)
		coins_left = lvl["coins"].size()
		stage.message(lvl["name"])
	player.respawn()


func _spawn_coin(pos: Vector2) -> void:
	var coin := Coin.new()
	coin.plain = sketch
	coin.position = pos
	coin.set_meta("born", _clock)
	coin.collected.connect(_on_coin_collected)
	_coins.add_child(coin)


func _spawn_random_coin() -> void:
	var pos := Vector2.ZERO
	for attempt in 30:
		pos = Vector2(randf_range(200, SCREEN.x - 200), randf_range(220, SCREEN.y - 160))
		if not _solid_at(pos) and pos.distance_to(player.position) > 300.0:
			break
	_spawn_coin(pos)


func _on_coin_collected(coin: Coin) -> void:
	if sketch:
		sfx.play("coin")
		score += 1
		_spawn_random_coin.call_deferred()
		return
	if ride:
		if not ride_over:
			sfx.play("coin")
			score += 1
			stage.popup(coin.position, "+1")
		return  # _refresh_ride_coins puts a new one out
	sfx.play("coin")
	stage.popup(coin.position, "+1")
	if free_play:
		score += 1
		_spawn_random_coin.call_deferred()
		return
	coins_left -= 1
	if coins_left <= 0:
		sfx.play("clear")
		stage.message("Level clear")
		_advance_in = 1.6


# --- Ride mode ---------------------------------------------------------------

func start_ride() -> void:
	if sketch:
		_leave_sketch()
		_title_shown = false   # coming from day one: replay the title card as the reveal
	if not ride:
		_return_level = level_index
	ride = true
	ride_over = false
	free_play = false
	ride_left = RIDE_ROUND
	score = 0
	zaps = 0
	squeeze_on = false
	wall_left = 0.0
	wall_right = SCREEN.x
	_last_tick = -1
	snaps_left = 0
	_advance_in = -1.0
	for c in _coins.get_children():
		c.queue_free()
	_clear_frozen()
	_floor_shape.set_deferred("disabled", true)  # fall off a shadow and you start over
	player.set_physics_process(not calibrating)
	player.spawn_point = _ride_spawn()
	player.respawn()
	player._hover = CURTAIN_OPEN_TIME  # wait while the cave opens
	for n in RIDE_COINS:
		_spawn_ride_coin()
	# The round starts once the rock has parted. The very first time, the
	# title card shows on the closed rock first.
	curtain = Curtain.OPENING
	_curtain_t = 0.0
	if not _title_shown:
		_title_shown = true
		curtain = Curtain.TITLE
		player._hover = TITLE_TIME + CURTAIN_OPEN_TIME
		stage.show_title(TITLE, SUBTITLE)
	wall_left = SCREEN.x / 2.0 + Stage.OVERLAP
	wall_right = SCREEN.x / 2.0 - Stage.OVERLAP
	stage.show_curtains = true
	stage.hide_result()


func _update_ride(delta: float) -> void:
	match curtain:
		Curtain.TITLE:
			_curtain_t += delta
			if _curtain_t >= TITLE_TIME:
				stage.hide_title()
				curtain = Curtain.OPENING
				_curtain_t = 0.0
		Curtain.OPENING:
			_curtain_t += delta
			var k := _ease(_curtain_t / CURTAIN_OPEN_TIME)
			wall_left = lerpf(SCREEN.x / 2.0 + Stage.OVERLAP, 0.0, k)
			wall_right = lerpf(SCREEN.x / 2.0 - Stage.OVERLAP, SCREEN.x, k)
			if _curtain_t >= CURTAIN_OPEN_TIME:
				curtain = Curtain.OPEN
		Curtain.OPEN:
			ride_left -= delta
			_update_squeeze()
			_countdown()
			if ride_left <= 0.0:
				_end_ride()
			_refresh_ride_coins()
		Curtain.CLOSING:
			_curtain_t += delta
			var k := _ease(_curtain_t / CURTAIN_CLOSE_TIME)
			wall_left = lerpf(_close_from.x, SCREEN.x / 2.0 + Stage.OVERLAP, k)
			wall_right = lerpf(_close_from.y, SCREEN.x / 2.0 - Stage.OVERLAP, k)
			if _curtain_t >= CURTAIN_CLOSE_TIME:
				curtain = Curtain.CLOSED
				stage.show_result(score, _result_lines, "Jump to play again")
	stage.curtain_left = wall_left
	stage.curtain_right = wall_right


static func _ease(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _end_ride() -> void:
	ride_over = true
	ride_left = 0.0
	_result_lines = ["sunbeams"]
	if zaps == 0:
		score += UNTOUCHED_BONUS
		_result_lines.append("Saw the sun  +%d" % UNTOUCHED_BONUS)
	var record := score > ride_best and score > 0
	ride_best = maxi(ride_best, score)
	_result_lines.append("New best" if record else "Best %d" % ride_best)
	sfx.play("clear")
	# Curtains close over the stage, then the score appears on them.
	curtain = Curtain.CLOSING
	_curtain_t = 0.0
	_close_from = Vector2(wall_left, wall_right)


## The walls close in over the last SQUEEZE_TIME seconds; touching one zaps you.
func _update_squeeze() -> void:
	if ride_left > SQUEEZE_TIME:
		return
	if not squeeze_on:
		squeeze_on = true
		squeeze_center = clampf(_ride_spawn().x, SQUEEZE_GAP / 2.0 + 40.0, SCREEN.x - SQUEEZE_GAP / 2.0 - 40.0)
		sfx.play("zap")
		stage.message("The cave closes", 1.8)
	var t := clampf(1.0 - ride_left / SQUEEZE_TIME, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)  # ease in and out
	wall_left = lerpf(0.0, squeeze_center - SQUEEZE_GAP / 2.0, t)
	wall_right = lerpf(SCREEN.x, squeeze_center + SQUEEZE_GAP / 2.0, t)
	if player._hover > 0.0 or player.flicker > 0.0:
		return
	if player.position.x - Player.HALF_W < wall_left or player.position.x + Player.HALF_W > wall_right:
		_zap()


func _zap() -> void:
	zaps += 1
	score = maxi(score - ZAP_COST, 0)
	sfx.play("zap")
	stage.flash(Stage.ROCK, 0.3)
	player.spawn_point = _ride_spawn()
	player.respawn()
	player.flicker = 1.2
	stage.message("Into the dark  -%d" % ZAP_COST, 1.2)


## Ticks through the last 10 seconds, big numbers for the last 5.
func _countdown() -> void:
	var n := int(ceilf(ride_left))
	if n == _last_tick or n > 10 or n <= 0:
		return
	_last_tick = n
	sfx.play("tick")
	if n <= 5:
		stage.countdown(n)


func _refresh_ride_coins() -> void:
	var alive := 0
	for c in _coins.get_children():
		if c.is_queued_for_deletion():
			continue
		var outside: bool = c.position.x < wall_left + 30.0 or c.position.x > wall_right - 30.0
		if outside or _clock - float(c.get_meta("born", _clock)) > RIDE_COIN_LIFE:
			c.queue_free()  # out of reach now that the shadows or walls moved
		else:
			alive += 1
	for n in RIDE_COINS - alive:
		_spawn_ride_coin()


## A coin floating a jump's height above some shadow.
func _spawn_ride_coin() -> void:
	var pos := Vector2(randf_range(200, SCREEN.x - 200), randf_range(250, 700))
	var lo := maxi(8, int((wall_left + 40.0) / CELL))
	var hi := mini(GRID.x - 9, int((wall_right - 40.0) / CELL))
	pos.x = clampf(pos.x, wall_left + 60.0, wall_right - 60.0)
	for attempt in 40:
		var cx := randi_range(lo, maxi(lo, hi))
		var top := _surface_row(cx)
		if top < 0:
			continue
		var p := Vector2(cx * CELL + CELL / 2.0, top * CELL - randf_range(50.0, 230.0))
		if p.y < 140.0 or _solid_at(p) or p.distance_to(player.position) < 200.0:
			continue
		pos = p
		break
	_spawn_coin(pos)


## The first shadow cell from the top in a column, or -1 if the column is empty.
func _surface_row(cx: int) -> int:
	for y in range(4, GRID.y):
		if live.get_bit(cx, y):
			return y
	return -1


## Respawn above the biggest shadow, so you don't drop straight into nothing.
func _ride_spawn() -> Vector2:
	var best_area := 0.0
	var spot := Vector2(SCREEN.x / 2.0, 200.0)
	if squeeze_on:
		spot.x = squeeze_center
	for poly in live_terrain.polygons:
		var area := absf(Terrain._area(poly))
		if area > best_area:
			var box := Rect2(poly[0], Vector2.ZERO)
			for p in poly:
				box = box.expand(p)
			var cx := box.get_center().x
			if squeeze_on:
				cx = clampf(cx, wall_left + 60.0, wall_right - 60.0)
				if box.end.x < wall_left or box.position.x > wall_right:
					continue
			best_area = area
			spot = Vector2(cx, maxf(box.position.y - 90.0, 70.0))
	return spot


# --- Day-one look (for filming the build story) ----------------------------------

## Plain white wall, a blue capsule and yellow dots. with_eyes = false ignores
## the camera completely (she walks straight through shadows); true makes the
## shadows solid and drops her in above the biggest one.
func start_sketch(with_eyes: bool) -> void:
	sketch = true
	eyes = with_eyes
	ride = false
	ride_over = false
	free_play = false
	curtain = Curtain.OPEN
	squeeze_on = false
	wall_left = 0.0
	wall_right = SCREEN.x
	_advance_in = -1.0
	score = 0
	snaps_left = 0
	for c in _coins.get_children():
		c.queue_free()
	_clear_frozen()
	stage.set_sketch(true)
	player.sketch = true
	player.set_physics_process(not calibrating and not art.visible)
	_floor_shape.set_deferred("disabled", false)
	_rebuild_live()
	if with_eyes:
		player.spawn_point = _ride_spawn()
	else:
		player.spawn_point = Vector2(140, SCREEN.y - Player.HALF_H - 4.0)
	player.respawn()
	for n in 3:
		_spawn_random_coin()


func _leave_sketch() -> void:
	if not sketch:
		return
	sketch = false
	eyes = true
	player.sketch = false
	stage.set_sketch(false)
	for c in _coins.get_children():
		c.queue_free()
	_live_dirty = true


func _set_art(on: bool) -> void:
	art.visible = on
	player.set_physics_process(not on and not calibrating)


# --- World, input, window ----------------------------------------------------

func _make_bounds() -> void:
	var walls := StaticBody2D.new()
	add_child(walls)
	_add_boundary(walls, Vector2.RIGHT, Vector2(0, 0))         # left edge
	_add_boundary(walls, Vector2.LEFT, Vector2(SCREEN.x, 0))   # right edge
	_floor_shape = _add_boundary(walls, Vector2.UP, Vector2(0, SCREEN.y))


func _add_boundary(body: StaticBody2D, normal: Vector2, pos: Vector2) -> CollisionShape2D:
	var shape := WorldBoundaryShape2D.new()
	shape.normal = normal
	var col := CollisionShape2D.new()
	col.shape = shape
	col.position = pos
	body.add_child(col)
	return col


func _handle_buttons() -> void:
	if Input.is_action_just_pressed("calibrate"):
		_set_calibrating(not calibrating)
	if Input.is_action_just_pressed("debug"):
		_set_debug(not debug_view)
	if Input.is_action_just_pressed("fullscreen"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	if calibrating:
		return
	if Input.is_action_just_pressed("look_blind"):
		start_sketch(false)
		return
	if Input.is_action_just_pressed("look_eyes"):
		start_sketch(true)
		return
	if Input.is_action_just_pressed("look_cave"):
		start_ride()
		return
	if Input.is_action_just_pressed("art"):
		_set_art(not art.visible)
		return
	if sketch:
		return  # day one: just run, jump and collect
	if Input.is_action_just_pressed("ride"):
		if ride:
			load_level(_return_level)
		else:
			start_ride()
		return
	if ride:
		if curtain == Curtain.CLOSED and Input.is_action_just_pressed("jump"):
			start_ride()
		return  # no snapshots, resets or level skipping in Ride mode
	if Input.is_action_just_pressed("snapshot"):
		take_snapshot()
	if Input.is_action_just_pressed("reset"):
		reset_snapshots()
	if Input.is_action_just_pressed("skip"):
		load_level(level_index + 1)


func _set_calibrating(on: bool) -> void:
	calibrating = on
	player.set_physics_process(not on and not art.visible)
	stage.set_hud_visible(not on)


func _set_debug(on: bool) -> void:
	debug_view = on
	if on:
		_debug_tex.update(_live_img)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on or DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN else Input.MOUSE_MODE_HIDDEN
	queue_redraw()


func _setup_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# With a projector plugged in, go full screen on the last screen.
	# Override with:  godot --path . -- --screen=1   (or --fullscreen on one screen)
	var screens := DisplayServer.get_screen_count()
	var target := screens - 1
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--screen="):
			target = clampi(int(a.get_slice("=", 1)), 0, screens - 1)
	if screens > 1 or args.has("--fullscreen"):
		DisplayServer.window_set_current_screen(target)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _setup_input() -> void:
	_bind("left", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], JOY_AXIS_LEFT_X, -1.0)
	_bind("right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], JOY_AXIS_LEFT_X, 1.0)
	_bind("jump", [KEY_SPACE, KEY_W, KEY_UP], [JOY_BUTTON_A])
	_bind("snapshot", [KEY_F, KEY_J], [JOY_BUTTON_X, JOY_BUTTON_RIGHT_SHOULDER])
	_bind("reset", [KEY_R], [JOY_BUTTON_Y])
	_bind("calibrate", [KEY_C], [JOY_BUTTON_START])
	_bind("debug", [KEY_TAB], [JOY_BUTTON_BACK])
	_bind("skip", [KEY_N], [])
	_bind("ride", [KEY_M], [JOY_BUTTON_LEFT_SHOULDER])
	_bind("fullscreen", [KEY_F11], [])
	_bind("look_blind", [KEY_1], [])
	_bind("look_eyes", [KEY_2], [])
	_bind("look_cave", [KEY_3], [])
	_bind("art", [KEY_4], [])


func _bind(action: String, keys: Array, buttons: Array, axis: int = -1, axis_value: float = 0.0) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, 0.35)
	for k in keys:
		var key_event := InputEventKey.new()
		key_event.physical_keycode = k
		InputMap.action_add_event(action, key_event)
	for b in buttons:
		var button_event := InputEventJoypadButton.new()
		button_event.button_index = b
		InputMap.action_add_event(action, button_event)
	if axis >= 0:
		var motion := InputEventJoypadMotion.new()
		motion.axis = axis
		motion.axis_value = axis_value
		InputMap.action_add_event(action, motion)


# --- Drawing -----------------------------------------------------------------

func _make_ui() -> void:
	stage = Stage.new()
	add_child(stage)
	art = ArtBoard.new()
	add_child(art)
	# The calibration card sits above everything else.
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_overlay = Node2D.new()
	layer.add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)


func _update_hud() -> void:
	stage.set_status("" if link.connected else "No camera. Press Tab and paint shadows with the mouse.")
	if sketch:
		stage.set_sketch_score(score)
		return
	if ride:
		var secs := int(ceilf(ride_left))
		stage.set_hud(str(score), "%d:%02d" % [int(secs / 60.0), secs % 60], "Best %d" % ride_best)
		return
	if free_play:
		stage.set_hud(str(score), "Free play", _snaps_text())
	else:
		var total: int = LEVELS[level_index]["coins"].size()
		stage.set_hud("%d/%d" % [total - coins_left, total], "Level %d" % (level_index + 1), _snaps_text())


func _snaps_text() -> String:
	return "1 snapshot left" if snaps_left == 1 else "%d snapshots left" % snaps_left


func _draw() -> void:
	# Debug view: what the game thinks is solid, drawn in translucent red.
	if not debug_view:
		return
	draw_texture_rect(_debug_tex, Rect2(Vector2.ZERO, SCREEN), false, DEBUG_COLOR)
	for poly in live_terrain.polygons:
		draw_polyline(poly + PackedVector2Array([poly[0]]), Color(1, 0.2, 0.2), 2.0)


func _draw_overlay() -> void:
	if not calibrating:
		return
	# Calibration card: black, with four white markers in the upper part of the
	# picture (objects on the table can't hide them, and nothing else is lit).
	# touchdesigner/calibrate.py finds them and works out the perspective.
	_overlay.draw_rect(Rect2(Vector2.ZERO, SCREEN), Color.BLACK)
	for c in CAL_MARKERS:
		_overlay.draw_rect(Rect2(c - Vector2(CAL_MARKER_SIZE, CAL_MARKER_SIZE) / 2.0, Vector2(CAL_MARKER_SIZE, CAL_MARKER_SIZE)), Color.WHITE)
	var font := ThemeDB.fallback_font
	_overlay.draw_string(font, Vector2(0, SCREEN.y - 120.0), "Calibration screen. Run calibrate.py in TouchDesigner, then press Start.",
		HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x, 32, Color(0.3, 0.3, 0.3))

class_name Player
extends CharacterBody2D
## The player: Gazi the cavewoman, an original blocky pixel character with wild
## black hair (high ponytail, a bone through it), a one-shoulder spotted hide
## dress with a jagged hem and a cord belt, bare arms and hide-wrapped feet.
## She is drawn from rectangles in "pixel units" (see PX), so you can restyle
## her by editing the PALETTE and the rectangles in _draw_*().
## Her hair is black, which the camera would read as shadow; main.gd ignores
## the camera wherever she is drawn, so that's fine. Keep the rest bright.

const PX := 3.6              # screen pixels per character pixel
const HALF_W := 14.0         # collision half width  (screen px)
const HALF_H := 34.0         # collision half height (screen px), feet at +HALF_H
## Kept for older code that sized things by a radius.
const RADIUS := HALF_W

## The day-one placeholder: a plain blue capsule with a ponytail (programmer art).
const SKETCH_BODY := Color("3d8bff")
const SKETCH_TAIL := Color("2f74e6")
const SKETCH_PUPIL := Color("1d2b4f")

const PALETTE := {
	"hair": Color("2b2340"),
	"hair_dark": Color("1a1528"),
	"hair_shine": Color("4a3d6b"),
	"skin": Color("efd3bf"),   # light, neutral
	"skin_dark": Color("d6b7a2"),
	"blush": Color("ee9c97"),
	"mouth": Color("d6646f"),
	"eye_white": Color("ffffff"),
	"iris": Color("2b2340"),
	"hide": Color("e8a15a"),
	"hide_dark": Color("c97b3a"),
	"spot": Color("a8612b"),
	"belt": Color("8a5a2b"),
	"bone": Color("f4efe6"),
}

@export var move_speed := 360.0
@export var ground_accel := 3000.0
@export var air_accel := 1700.0
@export var gravity := 2300.0
@export var jump_velocity := -900.0
@export var max_fall := 1300.0
## Grace period to jump after walking off an edge.
@export var coyote_time := 0.1
## Grace period for a jump pressed just before landing.
@export var jump_buffer := 0.12

var spawn_point := Vector2(120, 860)
## true = draw the day-one capsule instead of the cavewoman.
var sketch := false
## Art board only: "idle", "run", "jump" or "fall" draws that pose without physics.
var preview := ""
## > 0 while blinking after a respawn or a zap (main.gd uses it for invulnerability).
var _hover := 0.0
var flicker := 0.0

var _coyote := 0.0
var _buffer := 0.0
var _facing := 1.0
var _run_t := 0.0
var _clock := 0.0
var _squash := 0.0
var _was_on_floor := true
var _next_blink := 2.0
var _tail := 0.0          # ponytail swing, follows velocity


func _ready() -> void:
	# A capsule slides over bumpy shadow edges far better than a box.
	var shape := CapsuleShape2D.new()
	shape.radius = HALF_W
	shape.height = HALF_H * 2.0
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)
	floor_snap_length = 16.0
	floor_max_angle = deg_to_rad(60.0)
	safe_margin = 1.0


func _process(delta: float) -> void:
	if preview == "":
		return
	_clock += delta
	if preview == "run":
		_run_t += delta * 9.5
		_tail = lerpf(_tail, -0.8, minf(1.0, delta * 8.0))
	else:
		_tail = lerpf(_tail, 0.15 * sin(_clock * 1.7), minf(1.0, delta * 4.0))
	queue_redraw()


func _physics_process(delta: float) -> void:
	if preview != "":
		return  # art board figure: no physics
	_clock += delta
	flicker = maxf(flicker - delta, 0.0)
	if _hover > 0.0:
		# Just respawned: float in place for a moment and blink.
		_hover -= delta
		velocity = Vector2.ZERO
		queue_redraw()
		return

	var dir := Input.get_axis("left", "right")
	if absf(dir) > 0.2:
		_facing = signf(dir)
	var accel := ground_accel if is_on_floor() else air_accel
	velocity.x = move_toward(velocity.x, dir * move_speed, accel * delta)

	if is_on_floor():
		_coyote = coyote_time
	else:
		_coyote -= delta
		velocity.y = minf(velocity.y + gravity * delta, max_fall)

	if Input.is_action_just_pressed("jump"):
		_buffer = jump_buffer
	else:
		_buffer -= delta
	if _buffer > 0.0 and _coyote > 0.0:
		velocity.y = jump_velocity
		_buffer = 0.0
		_coyote = 0.0
		_squash = -0.6  # stretch on take-off
	if Input.is_action_just_released("jump") and velocity.y < 0.0:
		velocity.y *= 0.45  # short hop when you let go early

	move_and_slide()

	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		_squash = 1.0  # squash on landing
	_was_on_floor = on_floor
	_squash = move_toward(_squash, 0.0, delta * 5.0)
	if on_floor and absf(velocity.x) > 20.0:
		_run_t += delta * absf(velocity.x) / 38.0
	else:
		_run_t = lerpf(_run_t, roundf(_run_t / PI) * PI, minf(1.0, delta * 12.0))
	_tail = lerpf(_tail, clampf(-velocity.x / 400.0 + velocity.y / 1400.0, -1.0, 1.0), minf(1.0, delta * 8.0))

	if position.y > 1080.0 + 200.0:
		respawn()
	queue_redraw()


func respawn() -> void:
	position = spawn_point
	velocity = Vector2.ZERO
	_hover = 0.6


# --- Drawing ------------------------------------------------------------------
# Coordinates below are in character pixels: x right, y down, (0, 0) at the
# middle of the body. Head y -9.5..-1.5, body -1.5..4.5, legs 4.5..9.5.

func _draw() -> void:
	var blinking_out := (_hover > 0.0 or flicker > 0.0) and int(_clock * 14.0) % 2 == 0
	if blinking_out:
		return
	var s := _squash
	var sx := 1.0 + 0.14 * s
	var sy := 1.0 - 0.14 * s
	var grounded := is_on_floor()
	var still := absf(velocity.x) < 20.0
	var rising := velocity.y < 0.0
	if preview != "":
		grounded = preview == "idle" or preview == "run"
		still = preview == "idle"
		rising = preview == "jump"
	if sketch:
		var b := 0.0
		if grounded and not still:
			b = -absf(sin(_run_t)) * 5.0
		draw_sketch(self, _facing, sx, sy, b, _blinking())
		return
	var base := Transform2D(0.0, Vector2(_facing * sx * PX, sy * PX), 0.0, Vector2(0.0, HALF_H * (1.0 - sy)))
	var bob := 0.0
	if grounded and still:
		bob = 0.25 * sin(_clock * 3.0)

	var air := not grounded and _hover <= 0.0
	var leg := sin(_run_t) * 0.55
	var arm := -sin(_run_t) * 0.6
	var arm_l := arm
	var arm_r := -arm
	var leg_l := leg
	var leg_r := -leg
	if air:
		leg_l = 0.35
		leg_r = -0.25
		if rising:
			arm_l = 2.7   # arms up on the way up
			arm_r = -2.7
		else:
			arm_l = 1.3   # arms out on the way down
			arm_r = -1.3

	# Back to front: ponytail, back arm, legs, body, head, front arm.
	_ponytail(base, bob)
	_limb(base, Vector2(-5.25, -1.0 + bob), arm_l, Rect2(-6.5, -1.5 + bob, 2.5, 6.0), "", 1.5)
	_limb(base, Vector2(-2.0, 4.5), leg_l, Rect2(-4.0, 4.5, 4.0, 5.0), "", 0.0, true)
	_limb(base, Vector2(2.0, 4.5), leg_r, Rect2(0.0, 4.5, 4.0, 5.0), "", 0.0, true)
	_body(base, bob)
	_head(base, bob)
	_limb(base, Vector2(5.25, -1.0 + bob), arm_r, Rect2(4.0, -1.5 + bob, 2.5, 6.0), "", 1.5)


func _box(xf: Transform2D, r: Rect2, key: String) -> void:
	var pts := PackedVector2Array([
		xf * r.position,
		xf * Vector2(r.end.x, r.position.y),
		xf * r.end,
		xf * Vector2(r.position.x, r.end.y),
	])
	draw_colored_polygon(pts, PALETTE[key])


## An arm or a leg that swings around `pivot` by `angle` radians.
func _limb(base: Transform2D, pivot: Vector2, angle: float, r: Rect2, _sleeve: String, hand: float, is_leg := false) -> void:
	var xf := base * Transform2D(angle, pivot) * Transform2D(0.0, -pivot)
	if is_leg:
		_box(xf, Rect2(r.position, Vector2(r.size.x, 3.5)), "skin")
		_box(xf, Rect2(r.position + Vector2(0, 3.5), Vector2(r.size.x, 1.5)), "hide_dark")   # foot wraps
		_box(xf, Rect2(r.position + Vector2(0, 3.5), Vector2(r.size.x, 0.4)), "belt")
	else:
		_box(xf, Rect2(r.position, Vector2(r.size.x, r.size.y)), "skin")
		_box(xf, Rect2(r.position + Vector2(r.size.x - 0.6, 0), Vector2(0.6, r.size.y)), "skin_dark")
		_box(xf, Rect2(r.position + Vector2(0, r.size.y - hand - 0.6), Vector2(r.size.x, 0.8)), "hide_dark")  # wrist cuff


func _body(base: Transform2D, bob: float) -> void:
	var y := -1.5 + bob
	# bare shoulder on the front side, hide strap over the back shoulder
	_box(base, Rect2(-4.0, y, 8.0, 1.2), "skin")
	_box(base, Rect2(-4.0, y, 3.0, 1.2), "hide")
	_box(base, Rect2(-1.0, y + 0.6, 2.0, 0.6), "hide")
	# dress: torso down over the hips, jagged hem
	_box(base, Rect2(-4.0, y + 1.2, 8.0, 6.8), "hide")
	_box(base, Rect2(-4.0, y + 8.0, 1.6, 0.8), "hide")
	_box(base, Rect2(-1.2, y + 8.0, 1.8, 0.8), "hide")
	_box(base, Rect2(2.0, y + 8.0, 1.5, 0.6), "hide")
	_box(base, Rect2(2.6, y + 1.2, 1.4, 6.8), "hide_dark")
	# spots
	for sp in [Vector2(-3.0, 2.0), Vector2(0.5, 1.6), Vector2(-1.5, 4.6), Vector2(1.6, 5.8), Vector2(-3.2, 6.4)]:
		_box(base, Rect2(sp.x, y + sp.y, 1.0, 0.8), "spot")
	# cord belt
	_box(base, Rect2(-4.0, y + 4.0, 8.0, 0.5), "belt")


func _head(base: Transform2D, bob: float) -> void:
	var y := -9.5 + bob
	_box(base, Rect2(-4.0, y, 8.0, 8.0), "skin")
	# wild black hair: messy top, tufts, side-swept fringe, longer at the back
	_box(base, Rect2(-4.5, y - 0.6, 9.0, 2.6), "hair")
	_box(base, Rect2(-3.5, y - 1.4, 1.5, 1.0), "hair")
	_box(base, Rect2(-0.5, y - 1.6, 1.4, 1.2), "hair")
	_box(base, Rect2(2.4, y - 1.2, 1.4, 0.8), "hair")
	_box(base, Rect2(-4.5, y + 2.0, 5.5, 1.2), "hair")
	_box(base, Rect2(-4.5, y + 2.0, 1.8, 6.0), "hair_dark")
	_box(base, Rect2(3.2, y + 2.0, 1.3, 2.0), "hair")
	_box(base, Rect2(-2.5, y - 0.2, 2.5, 0.5), "hair_shine")
	# the bone, stuck through the top of her hair
	_box(base, Rect2(-1.6, y - 2.1, 4.2, 0.7), "bone")
	_box(base, Rect2(-2.2, y - 2.6, 0.9, 0.8), "bone")
	_box(base, Rect2(-2.2, y - 1.6, 0.9, 0.8), "bone")
	_box(base, Rect2(2.3, y - 2.6, 0.9, 0.8), "bone")
	_box(base, Rect2(2.3, y - 1.6, 0.9, 0.8), "bone")
	# eyes: white + dark iris looking the way she faces, closed when blinking
	if _blinking():
		_box(base, Rect2(-2.5, y + 4.6, 2.0, 0.5), "iris")
		_box(base, Rect2(1.0, y + 4.6, 2.0, 0.5), "iris")
	else:
		_box(base, Rect2(-2.5, y + 3.8, 1.0, 1.6), "eye_white")
		_box(base, Rect2(-1.5, y + 3.8, 1.0, 1.6), "iris")
		_box(base, Rect2(1.0, y + 3.8, 1.0, 1.6), "eye_white")
		_box(base, Rect2(2.0, y + 3.8, 1.0, 1.6), "iris")
	_box(base, Rect2(-3.2, y + 5.8, 1.0, 0.6), "blush")
	_box(base, Rect2(2.6, y + 5.8, 1.0, 0.6), "blush")
	_box(base, Rect2(-0.4, y + 6.4, 1.6, 0.5), "mouth")


func _ponytail(base: Transform2D, bob: float) -> void:
	# a big high ponytail at the back of her head
	var pivot := Vector2(-4.0, -9.0 + bob)
	var xf := base * Transform2D(0.25 + 0.55 * _tail, pivot) * Transform2D(0.0, -pivot)
	_box(xf, Rect2(-5.5, -10.5 + bob, 2.5, 2.0), "hair")
	_box(xf, Rect2(-7.0, -9.0 + bob, 3.2, 3.5), "hair")
	_box(xf, Rect2(-7.4, -5.5 + bob, 2.8, 3.0), "hair_dark")
	_box(xf, Rect2(-7.0, -2.5 + bob, 1.8, 1.6), "hair")
	_box(xf, Rect2(-5.2, -10.2 + bob, 1.0, 1.0), "hide")   # hide tie


## True for the few frames of a blink (and schedules the next one).
func _blinking() -> bool:
	if _clock > _next_blink:
		if _clock > _next_blink + 0.12:
			_next_blink = _clock + randf_range(2.0, 4.5)
		return true
	return false


## The day-one placeholder: a blue capsule the size of her collider, two eyes
## looking the way she faces and a round ponytail. Drawn in the player's own
## space (feet at y = +HALF_H), so the art board can draw it anywhere.
static func draw_sketch(ci: CanvasItem, facing: float, sx: float, sy: float, bob: float, blink: bool) -> void:
	ci.draw_set_transform(Vector2(0.0, HALF_H * (1.0 - sy) + bob), 0.0, Vector2(sx, sy))
	var r := HALF_W
	ci.draw_circle(Vector2(-facing * (r + 2.0), -HALF_H + 12.0), 9.0, SKETCH_TAIL)
	ci.draw_circle(Vector2(0.0, -HALF_H + r), r, SKETCH_BODY)
	ci.draw_circle(Vector2(0.0, HALF_H - r), r, SKETCH_BODY)
	ci.draw_rect(Rect2(-r, -HALF_H + r, r * 2.0, HALF_H * 2.0 - r * 2.0), SKETCH_BODY)
	for ex in [-5.5, 5.5]:
		var e := Vector2(ex + facing * 3.0, -HALF_H + 15.0)
		if blink:
			ci.draw_rect(Rect2(e - Vector2(4.0, 1.0), Vector2(8.0, 2.5)), SKETCH_PUPIL)
		else:
			ci.draw_circle(e, 4.5, Color.WHITE)
			ci.draw_circle(e + Vector2(facing * 1.6, 0.0), 2.2, SKETCH_PUPIL)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

class_name Coin
extends Area2D
## A sunbeam: a little piece of daylight from outside the cave. Collect them.
## (Still called Coin in the code.) Emits `collected` when the player touches it.

signal collected(coin: Coin)

const RADIUS := 20.0
const PX := 4.0          # screen pixels per sun pixel
const FLICKER := 0.16    # seconds per ray frame

## true = a plain yellow dot (the day-one look) instead of a sunbeam.
var plain := false
var _t := 0.0
var _taken := false


func _ready() -> void:
	_t = position.x * 0.013  # so they don't all flicker in sync
	var shape := CircleShape2D.new()
	shape.radius = RADIUS
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	if plain:
		draw_circle(Vector2(0, sin(_t * 2.0) * 3.0), 13.0, Color("ffcc00"))
		return
	var frame := int(_t / FLICKER) % 2
	var pulse := 0.5 + 0.5 * sin(_t * 3.0)
	var bob := roundf(sin(_t * 2.0) * 1.5) * PX * 0.5
	Stage.draw_pixel_sun(self, Vector2(0, bob), PX, frame, pulse)


func _on_body_entered(body: Node2D) -> void:
	if _taken or not body is Player:
		return
	_taken = true
	collected.emit(self)
	queue_free()

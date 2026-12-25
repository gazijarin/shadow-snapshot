class_name Terrain
extends StaticBody2D
## Turns a 160x90 BitMap into collision polygons, and optionally draws them.
## Used twice: once for the live camera shadows (invisible, the real shadow is
## the visual) and once for frozen Snapshot platforms (drawn in neon).

## Screen pixels per mask cell (1920 / 160).
@export var cell_size := 12.0
## Ignore blobs smaller than this many cells: camera noise, dust, a stray finger.
@export var min_area_cells := 6.0
## How closely polygons hug the mask, in cells. Lower = more points.
@export var epsilon := 0.8
@export var fill_color := Color(0, 0, 0, 0)
@export var outline_color := Color(0, 0, 0, 0)
@export var outline_width := 5.0

## The polygons from the last rebuild, in screen pixels.
var polygons: Array[PackedVector2Array] = []


func rebuild(bitmap: BitMap) -> void:
	for child in get_children():
		child.queue_free()
	polygons.clear()

	var raw := bitmap.opaque_to_polygons(Rect2i(Vector2i.ZERO, bitmap.get_size()), epsilon)
	for poly in raw:
		if poly.size() < 3 or absf(_area(poly)) < min_area_cells:
			continue
		var scaled := PackedVector2Array()
		for p in poly:
			scaled.append(p * cell_size)
		polygons.append(scaled)

		var shape := CollisionPolygon2D.new()
		shape.polygon = scaled
		add_child(shape)

		if fill_color.a > 0.0:
			var fill := Polygon2D.new()
			fill.polygon = scaled
			fill.color = fill_color
			add_child(fill)
		if outline_color.a > 0.0:
			var line := Line2D.new()
			line.points = scaled
			line.closed = true
			line.width = outline_width
			line.default_color = outline_color
			line.joint_mode = Line2D.LINE_JOINT_ROUND
			add_child(line)


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	var n := poly.size()
	for i in n:
		var p := poly[i]
		var q := poly[(i + 1) % n]
		a += p.x * q.y - q.x * p.y
	return a * 0.5

extends SceneTree
## Headless smoke test. Start the mock sender first, then:
##   python3 tools/mock_shadows.py --seconds 20 &
##   godot --headless --path . --fixed-fps 60 -s tests/selftest.gd

var main: Node
var frame := 0
var failures := 0
var carry_x := 0.0


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _process(_delta: float) -> bool:
	# Headless frames run faster than real time: wait for the first UDP packets.
	if frame == 60 and main.link.packets < 3 and Time.get_ticks_msec() < 8000:
		OS.delay_msec(20)
		return false
	frame += 1
	match frame:
		1:
			check(main.ride, "game starts in Ride mode")
			main.load_level(0)
		90:
			check(main.link.packets > 0, "UDP packets arrive (%d)" % main.link.packets)
			check(main.live_terrain.polygons.size() > 0, "camera mask becomes collision polygons (%d)" % main.live_terrain.polygons.size())
			check(main.player.is_on_floor(), "player lands on something (y=%.0f)" % main.player.position.y)
		100:
			main.take_snapshot()
			check(main.frozen_terrain.polygons.size() > 0, "snapshot creates frozen platforms (%d)" % main.frozen_terrain.polygons.size())
			check(main.snaps_left == 2, "snapshot uses one charge (left=%d)" % main.snaps_left)
			var center_cell_free: bool = not main.frozen.get_bit(int(main.player.position.x / 12.0), int(main.player.position.y / 12.0))
			check(center_cell_free, "snapshot never freezes onto the player")
		101:
			main.take_snapshot()
			check(main.snaps_left == 2, "identical second snapshot is refused and costs nothing (left=%d)" % main.snaps_left)
		110:
			main.reset_snapshots()
			check(main.frozen_terrain.polygons.size() == 0 and main.snaps_left == 3, "reset clears platforms and refunds snaps")
		120:
			# Teleport into the tall mock block (cells x 64-74, y 50-82): it must push us out on top.
			main.player.position = Vector2(69 * 12 + 6, 70 * 12)
			main._unstick_player()
			check(main.player.position.y < 50 * 12, "player embedded in a shadow is lifted on top (y=%.0f)" % main.player.position.y)
		130:
			var coin = main._coins.get_child(0)
			main.player._hover = 0.0
			main.player.position = coin.position
			main.player.velocity = Vector2.ZERO
		140:
			check(main.coins_left == 2, "touching a coin collects it (left=%d)" % main.coins_left)
		150:
			main.load_level(3)
		152:
			check(main._floor_shape.disabled, "'No ground' level disables the floor")
			main.load_level(99)
		154:
			check(main.free_play and main._coins.get_child_count() == 3, "free play spawns 3 coins")
			_noise_test()
		156:
			main._set_debug(true)
			main._set_calibrating(true)
		158:
			main._set_calibrating(false)
			main._set_debug(false)
			check(not main.calibrating and main.player.is_physics_processing(), "calibration and debug views toggle cleanly")
		160:
			main.start_ride()
			main._curtain_t = 99.0   # skip the curtain opening
		163:
			check(main.ride and main._floor_shape.disabled and main.snaps_left == 0, "Ride mode starts: no floor, no snapshots")
			var alive := 0
			for c in main._coins.get_children():
				if not c.is_queued_for_deletion():
					alive += 1
			check(alive == 3, "Ride mode keeps 3 coins out (%d)" % alive)
			check(main.ride_left < 60.0 and main.ride_left > 59.0, "Ride timer counts down (%.2f)" % main.ride_left)
			# Carry test: a painted platform in clear space, player standing on it.
			main._painted_img.fill(Color(0, 0, 0, 0))
			main._painted_img.fill_rect(Rect2i(46, 40, 14, 4), Color.WHITE)
			main._rebuild_live()
			main.player._hover = 0.0
			main.player.position = Vector2(53 * 12, 40 * 12 - Player.HALF_H - 2)
			main.player.velocity = Vector2.ZERO
		180:
			check(main.player.is_on_floor(), "player stands on the painted platform (y=%.0f)" % main.player.position.y)
			carry_x = main.player.position.x
			main._painted_img.fill(Color(0, 0, 0, 0))
			main._painted_img.fill_rect(Rect2i(48, 40, 14, 4), Color.WHITE)
			main._rebuild_live()
			check(absf(main.player.position.x - carry_x - 24.0) < 0.5, "platform moving right 2 cells carries the player 24 px (moved %.0f)" % (main.player.position.x - carry_x))
		181:
			main.ride_left = 0.01
		184:
			check(main.ride_over and main.ride_best == main.score, "round ends and records best score")
			main.load_level(0)
		186:
			check(not main.ride and not main._floor_shape.disabled and main.snaps_left == 3, "leaving Ride mode restores level 1")
		190:
			main.start_ride()
			main._curtain_t = 99.0
			main.player._hover = 0.0
		192:
			main.score = 10
			main.ride_left = 10.0   # inside the Closing In window
		194:
			check(main.squeeze_on and main.wall_left > 100.0 and main.wall_right < 1820.0, "curtains close in during the last 20 s (%.0f..%.0f)" % [main.wall_left, main.wall_right])
			main.player._hover = 0.0
			main.player.flicker = 0.0
			main.player.position = Vector2(main.wall_left - 50.0, 300)
		196:
			check(main.zaps == 1 and main.score == 7, "touching a curtain costs 3 coins (zaps %d, score %d)" % [main.zaps, main.score])
			var px: float = main.player.spawn_point.x
			check(px > main.wall_left and px < main.wall_right, "after that you respawn between the curtains (x=%.0f)" % px)
			var outside := 0
			for c in main._coins.get_children():
				if not c.is_queued_for_deletion() and (c.position.x < main.wall_left or c.position.x > main.wall_right):
					outside += 1
			check(outside == 0, "no coins behind the curtains")
		197:
			main.ride_left = 3.5
		199:
			check(main.stage._big.text == "4" and main.stage._big_time > 0.0, "big countdown shows in the last 5 s (%s)" % main.stage._big.text)
			main.ride_left = 0.01
		201:
			check(main.ride_over and main.score == 7, "zapped run gets no Untouched bonus (score %d)" % main.score)
			main.start_ride()
			main._curtain_t = 99.0
			main.player._hover = 0.0
		203:
			main.score = 4
			main.ride_left = 0.01
		205:
			check(main.score == 9 and main.zaps == 0, "untouched run gets the +5 encore bonus (score %d)" % main.score)
		230:
			# Her black hair would look like shadow: the game ignores the camera where she's drawn.
			main.player._hover = 0.0
			main._painted_img.fill(Color(0, 0, 0, 0))
			main._painted_img.fill_rect(Rect2i(30, 20, 20, 10), Color.WHITE)   # a "hair" blob over her
			main.player.position = Vector2(40 * 12, 25 * 12 + 20)
			main._rebuild_live()
			check(not main.live.get_bit(40, 25), "camera ignored where the player is drawn")
			check(main.live.get_bit(30, 21) or main.live.get_bit(48, 21), "shadows away from the player still count")
			main._painted_img.fill(Color(0, 0, 0, 0))
		270:
			check(main.curtain == main.Curtain.CLOSED and main.stage._result.visible and main.stage._result_score.text == "9", "curtains close and show the score (%s)" % main.stage._result_score.text)
		272:
			main.start_sketch(false)
		276:
			check(main.sketch and main.player.sketch and main.stage._paper.visible and not main.stage._lamp.visible, "key 1: day-one look is on (white wall, capsule)")
			check(main.live_terrain.polygons.size() == 0, "key 1: camera shadows are ignored (%d polygons)" % main.live_terrain.polygons.size())
			var plain := 0
			for c in main._coins.get_children():
				if not c.is_queued_for_deletion() and c.plain:
					plain += 1
			check(plain == 3 and not main._floor_shape.disabled, "key 1: 3 plain dots and a floor (%d)" % plain)
		277:
			main.start_sketch(true)
		281:
			check(main.sketch and main.eyes and main.live_terrain.polygons.size() > 0, "key 2: shadows are solid in the day-one look (%d polygons)" % main.live_terrain.polygons.size())
			check(main.player.spawn_point.y < 1000.0, "key 2: she drops in above a shadow (y=%.0f)" % main.player.spawn_point.y)
		282:
			main._set_art(true)
		284:
			var figures := 0
			for c in main.art.get_children():
				if c is Player:
					figures += 1
			check(main.art.visible and figures == 6 and not main.player.is_physics_processing(), "key 4: character sheet shows 6 live figures and pauses play (%d)" % figures)
			main._set_art(false)
		286:
			main.start_ride()
		288:
			check(main.ride and not main.sketch and not main.player.sketch and main.stage._lamp.visible, "key 3: back to the cave")
			check(main.stage._title.visible, "key 3: the title card replays as the reveal")
			check(main.player.is_physics_processing(), "player moves again after the character sheet")
		290:
			print("DONE: %d failure(s)" % failures)
			quit(1 if failures > 0 else 0)
	return false


func _noise_test() -> void:
	# Random speckle plus blobs: rebuild must not crash or hang.
	var bm := BitMap.new()
	bm.create(Vector2i(160, 90))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in 90:
		for x in 160:
			var blob := (Vector2(x, y) - Vector2(80, 45)).length() < 20.0 + rng.randf() * 6.0
			bm.set_bit(x, y, blob or rng.randf() < 0.08)
	var t0 := Time.get_ticks_usec()
	main.live_terrain.rebuild(bm)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	check(main.live_terrain.polygons.size() >= 1, "noisy mask: %d polygons in %.1f ms" % [main.live_terrain.polygons.size(), ms])

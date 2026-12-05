extends SceneTree

var game: Node
var checks := 0
var record_path := "user://prototype2-test-%d.cfg" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("run_checks")

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error("FAIL: " + message)
		quit(1)
		assert(condition, message)
	checks += 1

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func fresh() -> void:
	if current_scene:
		await create_timer(0.7).timeout
		current_scene.queue_free()
		await process_frame
	game = load("res://prototype2.tscn").instantiate()
	game.record_path = record_path
	root.add_child(game)
	current_scene = game
	await frames(3)

# Fresh scene, build the given cells, then start defending with enemy fire held.
func defend(cells: Array) -> void:
	await fresh()
	game.start_build()
	for cell in cells:
		game.place_block(cell)
	game.start_run()
	game.fire_left = 999
	await frames(2)

func screen_of(world: Vector3) -> Vector2:
	return game.camera.unproject_position(world)

func click(button: MouseButton, at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.position = at
	game._unhandled_input(event)

func layout(screen: Control) -> void:
	var frame: Control = screen.get_node("Frame")
	var margin: Control = frame.get_node("Margin")
	check(margin.get_combined_minimum_size().x <= frame.size.x, "menu fits width")
	check(margin.get_combined_minimum_size().y <= frame.size.y, "menu fits height")

func run_checks() -> void:
	root.size = Vector2i(1152, 720)
	await fresh()
	check(get_nodes_in_group("defence_block").is_empty(), "no pre-placed defence before building")
	check(game.hud.start_screen.visible and not game.building, "game opens on the instructions screen")
	layout(game.hud.start_screen)
	check(game.best_time == 0, "missing record starts at zero")
	var ball = game.spawn_ball(Vector3(0, 1.5, -10), Vector3.ZERO)
	check(is_equal_approx(ball.get_node("CollisionShape3D").shape.radius, .09), "ball collider matches visual radius")
	game.remove_ball(ball)

	# Build phase: grid, budget, picking.
	game.start_build()
	check(game.building and game.grid.visible and game.hud.build.visible, "start enters build mode with the grid shown")
	check(game.hud.get_node("Build/Bottom/Defend").disabled, "DEFEND is locked until a block is placed")
	game.start_run()
	check(not game.started, "cannot defend with an empty grid")
	await frames(10)
	check(game.elapsed == 0 and game.projectiles.is_empty(), "no clock and no enemy fire while building")
	var picks_ok := true
	for x in game.GRID_COLS:
		for y in game.GRID_ROWS:
			var cell := Vector2i(x, y)
			picks_ok = picks_ok and game.cell_at(screen_of(game.wall.to_global(game.cell_center(cell)))) == cell
	check(picks_ok, "mouse picking maps every visible grid cell to itself")
	check(game.cell_at(Vector2(4, 4)) == game.NO_CELL, "clicking off the grid selects nothing")
	click(MOUSE_BUTTON_LEFT, screen_of(game.cell_center(Vector2i(0, 0))))
	check(game.placed_cells.has(Vector2i(0, 0)) and game.blocks.size() == 2, "left click places two independent bricks")
	check(not game.hud.get_node("Build/Bottom/Defend").disabled, "DEFEND unlocks after the first block")
	check(not game.place_block(Vector2i(0, 0)), "a cell holds only one block")
	for y in game.GRID_ROWS:
		game.place_block(Vector2i(1, y))
	var heights_ok := true
	for y in game.GRID_ROWS:
		var block: StaticBody3D = game.blocks[Vector2i(2, y)]
		var size: Vector3 = block.get_node("CollisionShape3D").shape.size
		heights_ok = heights_ok and is_equal_approx(block.position.y - size.y / 2, 0.0)
		heights_ok = heights_ok and block.position.y + size.y / 2 > game.BALL_Y + .09
		heights_ok = heights_ok and is_equal_approx(size.x, 0.44) and is_equal_approx(block.scale.x, 1.0)
		if y > 0:
			heights_ok = heights_ok and size.y > game.blocks[Vector2i(2, y - 1)].get_node("CollisionShape3D").shape.size.y
	check(heights_ok, "blocks sit on the floor, cover the ball lane, and get taller away from the camera")
	var left: StaticBody3D = game.blocks[Vector2i(2, 0)]
	var right: StaticBody3D = game.blocks[Vector2i(3, 0)]
	check(left.position.x < right.position.x and left.get_rid() != right.get_rid(), "each pair has side-by-side independent physics bodies")
	await frames(2)
	var tall: StaticBody3D = game.blocks[Vector2i(2, 3)]
	click(MOUSE_BUTTON_RIGHT, screen_of(tall.global_position + Vector3(0, .6, 0)))
	check(not game.placed_cells.has(Vector2i(1, 3)) and game.blocks.size() == 8, "right click removes the pair under the cursor")
	for x in range(2, game.GRID_COLS):
		game.place_block(Vector2i(x, 0))
	check(game.placed_cells.size() == game.BLOCK_BUDGET and game.blocks.size() == 16, "budget fills at 8 pairs / 16 bricks")
	check(not game.place_block(Vector2i(7, 3)), "cannot place past the 8-block budget")
	check(game.hud.get_node("Build/Count").text == "PAIRS  8 / 8", "build HUD shows pair budget use")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	game._unhandled_input(enter)
	check(game.started and not game.building and not game.grid.visible, "ENTER starts defending and hides the grid")
	check(game.placed_total == 16 and game.hud.get_node("Game/Blocks").text == "BLOCKS LEFT  016", "defend HUD counts independent bricks")
	click(MOUSE_BUTTON_LEFT, screen_of(game.cell_center(Vector2i(7, 3))))
	check(game.blocks.size() == 16, "no building once defending")

	var probe = game.spawn_ball(Vector3(0, 1.5, -10), Vector3(5, 12, 0))
	check(is_equal_approx(probe.position.y, game.BALL_Y) and is_equal_approx(probe.get_meta("velocity").y, 0.0), "balls spawn flat on the lane")
	check(is_equal_approx(probe.get_meta("velocity").length(), Vector3(5, 12, 0).length()), "flattening keeps ball speed")
	var confined := true
	game.set_physics_process(false)
	for i in 360:
		game.move_ball(probe, 1.0 / 60.0)
		confined = confined and is_equal_approx(probe.position.y, game.BALL_Y)
		confined = confined and absf(probe.position.x) <= game.BALL_MAX_X + .005
	check(confined, "repeated side rebounds never move the ball off its lane")
	var shot = game.fire_enemy_ball()
	check(is_equal_approx(shot.get_meta("velocity").y, 0.0) and is_equal_approx(shot.position.y, game.BALL_Y), "emitters fire flat shots")
	game.remove_ball(shot)
	game.remove_ball(probe)
	game.set_physics_process(true)

	# Far-row block at x -1.5, front face z -2.9.
	await defend([Vector2i(2, 3)])
	ball = game.spawn_ball(Vector3(-1.9, .65, -3.6), Vector3(2, 0, 8))
	await frames(6)
	check(game.intercepted == 1 and game.blocks.size() == 1 and game.blocks.has(Vector2i(5, 3)), "a frontal hit breaks only the left brick and preserves its partner")
	var v: Vector3 = ball.get_meta("velocity")
	check(v.is_equal_approx(Vector3(2, 0, -8)), "frontal bounce preserves tangential velocity and incident angle")
	check(ball.collision_mask == 7, "ball remains able to hit blocks after bouncing")
	check(ball.get_node("Trail/Dot1").visible, "ball retains readable trail")
	check(game.health == 3, "block impact does not hurt base")
	check(game.hud.get_node("Game/Blocks").text == "BLOCKS LEFT  001", "HUD counts the surviving half")
	game.set_process(false)
	game.remove_ball(ball)
	ball = game.spawn_ball(Vector3(-1.26, game.BALL_Y, -3.6), Vector3(0, 0, 8))
	await frames(6)
	check(game.intercepted == 2 and game.blocks.is_empty(), "a second shot independently breaks the right brick")
	check(game.respawn_queue.size() == 2, "both bricks have separate respawn timers")
	game.remove_ball(ball)
	await frames(1)
	game.respawn_queue[Vector2i(4, 3)] = 1.0
	game.respawn_queue[Vector2i(5, 3)] = 2.0
	game.update_respawns(1.1)
	check(game.blocks.has(Vector2i(4, 3)) and not game.blocks.has(Vector2i(5, 3)), "left brick respawns without restoring its partner")
	var restored: StaticBody3D = game.blocks[Vector2i(4, 3)]
	ball = game.spawn_ball(Vector3(-1.26, game.BALL_Y, -2.6), Vector3.ZERO)
	await frames(1)
	game.update_respawns(1.0)
	check(not game.blocks.has(Vector2i(5, 3)) and game.respawn_queue.has(Vector2i(5, 3)), "respawn waits while a ball occupies the missing brick")
	ball.position.z = -6
	game.update_respawns(0.0)
	check(game.blocks.size() == 2 and game.blocks[Vector2i(4, 3)] == restored, "right brick returns independently without replacing the left")
	check(game.respawn_queue.is_empty(), "both independent respawn timers clear")
	game.update_hud()
	check(game.hud.get_node("Game/Blocks").text == "BLOCKS LEFT  002", "restored bricks are counted even after previous interceptions")
	await defend([Vector2i(2, 3)])
	ball = game.spawn_ball(Vector3(-2.3, .65, -2.6), Vector3(8, 0, 1.2))
	await frames(4)
	v = ball.get_meta("velocity")
	check(v.is_equal_approx(Vector3(-8, 0, 1.2)), "side impact reverses x, without forcing z away from the base")
	await defend([Vector2i(2, 3)])
	ball = game.spawn_ball(Vector3(-1.5, game.BALL_Y, -3.6), Vector3(0, 0, 8))
	await frames(8)
	check(game.intercepted == 1 and game.blocks.size() == 1, "a shot at the seam does not destroy both bricks at once")
	# Ordinary-speed frontal shots now travel across nearby placements too.
	await defend([Vector2i(2, 3), Vector2i(4, 3)])
	ball = game.spawn_ball(Vector3(-1.26, game.BALL_Y, -3.6), Vector3(0, 0, 8))
	await frames(6)
	check(game.blocks.has(Vector2i(4, 3)) and not game.blocks.has(Vector2i(5, 3)), "guided return initially leaves the struck brick's partner alive")
	check(int(ball.get_meta("guided_ricochets")) == 1 and ball.get_meta("velocity").x > 0, "front impact redirects toward another nearby pair")
	await frames(36)
	check(game.intercepted >= 2, "normal-speed frontal shot chains into another placement")
	check(is_equal_approx(ball.get_meta("velocity").length(), 8.0), "guided ricochets preserve speed")
	check(int(ball.get_meta("guided_ricochets")) <= game.MAX_GUIDED_RICOCHETS, "guided chain is bounded")
	check(game.health == 3 and is_equal_approx(ball.position.y, game.BALL_Y), "chain stays on the lane without false base damage")
	# A distant pair must not attract a ball across the arena.
	await defend([Vector2i(0, 3), Vector2i(7, 3)])
	ball = game.spawn_ball(Vector3(-3.26, game.BALL_Y, -3.6), Vector3(0, 0, 8))
	await frames(6)
	check(ball.get_meta("velocity").is_equal_approx(Vector3(0, 0, -8)), "distant bricks retain ordinary physical reflection")
	# Empty cell 4 between blocks in cells 3 and 5.
	await defend([Vector2i(3, 1), Vector2i(5, 1)])
	ball = game.spawn_ball(Vector3(0.5, game.BALL_Y, -1.2), Vector3(90, 0, .8))
	await frames(2)
	check(game.intercepted >= 2, "one ball breaks independent bricks through successive side bounces")
	check(is_instance_valid(ball) and not ball.is_queued_for_deletion(), "ricocheting ball stays alive")
	check(game.health == 3, "ricochet channel does not falsely damage base")
	# Wall limits follow the outermost blocks, so a one-sided build can still cover the far side.
	await defend([Vector2i(6, 0), Vector2i(7, 2)])
	var right_side: StaticBody3D = game.blocks[Vector2i(12, 0)]
	game.wall.position.x = -99
	await frames(2)
	check(is_equal_approx(right_side.global_position.x - .22, -game.LANE_EDGE), "a right-side build slides until its leftmost brick meets the left rail")
	await frames(60)
	check(absf(game.camera.position.x - game.defence_center()) < .05, "camera follows the centre of the defence")
	game.wall.position.x = 99
	await frames(2)
	var far_right: StaticBody3D = game.blocks[Vector2i(15, 2)]
	check(is_equal_approx(far_right.global_position.x + .22, game.LANE_EDGE), "rightmost brick stops at the right rail")
	game.remove_block(Vector2i(7, 2))
	game.wall.position.x = 99
	await frames(2)
	var remaining_right: StaticBody3D = game.blocks[Vector2i(13, 0)]
	check(is_equal_approx(remaining_right.global_position.x + .22, game.LANE_EDGE), "losing the outermost pair extends the wall's reach")
	# Long-lived ricochets count toward the cap; emitters must wait for a free slot.
	await defend([Vector2i(0, 0)])
	for i in game.MAX_BALLS:
		game.spawn_ball(Vector3(i, 1.5, -15), Vector3.ZERO)
	game.fire_left = 0
	await frames(2)
	check(game.projectiles.size() == 3, "enemy fire never exceeds three simultaneous balls")
	game.remove_ball(game.projectiles[0])
	game.fire_left = 0
	await frames(2)
	check(game.projectiles.size() == 3, "enemy resumes fire when a ball slot opens")
	# Empty wall is a continuing survival state, never a victory.
	await defend([Vector2i(0, 0)])
	for cell in game.blocks:
		game.blocks[cell].queue_free()
	game.blocks.clear()
	game.intercepted = game.placed_total
	await frames(3)
	check(not game.finished and game.hud.game.visible, "using all blocks does not end survival")
	check(game.hud.get_node("Game/Blocks").text == "BLOCKS LEFT  000", "HUD reports depleted wall")
	game.fire_left = 0
	await frames(2)
	check(game.projectiles.size() == 1, "enemy fire continues with no blocks left")
	for live in game.projectiles.duplicate():
		game.remove_ball(live)
	# Previously bounced balls are still hostile when they reach the base.
	ball = game.spawn_ball(Vector3(6, 1.5, 3.1), Vector3(0, 0, 8))
	ball.set_meta("flash_left", .25)
	await frames(2)
	check(game.health == 2 and not game.finished, "a bounced ball reaching base still costs a life")
	game.fire_left = 999
	game.elapsed = 65.43
	game.spawn_ball(Vector3(6, 1.5, 3.1), Vector3(0, 0, 8))
	game.spawn_ball(Vector3(-6, 1.5, 3.1), Vector3(0, 0, 8))
	await frames(3)
	check(game.finished and game.health == 0, "only base destruction ends the run")
	check(game.new_record and game.best_time >= 65.43, "first survival run sets personal best")
	check(game.projectiles.is_empty(), "ending clears live balls")
	check(game.hud.get_node("EndScreen/Frame/Margin/Content/Title").text == "NEW PERSONAL BEST", "record gets distinct result heading")
	layout(game.hud.end_screen)
	var results: String = game.hud.get_node("EndScreen/Frame/Margin/Content/Results").text
	check(results.contains("01:05.4") and results.contains("BLOCKS BROKEN    002") and results.contains("STARTING BLOCKS  002"), "summary shows survival time and independent brick totals")
	var saved_best: float = game.best_time
	var stopped_time: float = game.elapsed
	await frames(8)
	check(game.elapsed == stopped_time, "clock stops on game over")
	var config := ConfigFile.new()
	check(config.load(record_path) == OK, "record persisted on disk")
	check(is_equal_approx(config.get_value("survival", "best_seconds"), saved_best), "persisted record matches run")
	# Play Again reloads straight into an empty build grid.
	set_meta("prototype2_start_playing", true)
	await fresh()
	check(game.building and game.blocks.is_empty() and game.hud.build.visible, "play again returns to an empty build grid")
	check(is_equal_approx(game.best_time, saved_best), "fresh scene reloads record")
	game.place_block(Vector2i(0, 0))
	game.start_run()
	game.elapsed = 10
	game.damage_base()
	game.damage_base()
	game.damage_base()
	check(not game.new_record and is_equal_approx(game.best_time, saved_best), "shorter run never overwrites best")
	config.load(record_path)
	check(is_equal_approx(config.get_value("survival", "best_seconds"), saved_best), "shorter run leaves stored record intact")
	await create_timer(0.7).timeout
	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(record_path)
	print("PASS: %d build-and-defend checks covering grid picking, budget, block heights, ricochets and records" % checks)
	quit()

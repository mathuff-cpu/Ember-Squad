extends SceneTree
## Drives the game with real mouse and keyboard events, and times the slow parts:
##   godot --path . -s tests/input.gd -- OUTPUT_FOLDER
## It uses its own save file, never the player's.

var game
var out := ""
var bad := 0


func _init() -> void:
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	print(("ok    " if ok else "WRONG ") + what)
	if not ok:
		bad += 1


func mouse(at: Vector2, down = null) -> void:
	var e: InputEventMouse
	if down == null:
		e = InputEventMouseMotion.new()
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
	e.position = at
	e.global_position = at
	root.push_input(e, true)
	await process_frame


func click(at: Vector2) -> void:
	await mouse(at)
	await mouse(at, true)
	await mouse(at, false)
	await process_frame


func drag(a: Vector2, b: Vector2, name_ := "") -> void:
	await mouse(a)
	await mouse(a, true)
	for i in 6:
		await mouse(a.lerp(b, (i + 1) / 6.0))
	if name_:
		await create_timer(0.3).timeout
		root.get_texture().get_image().save_png(out + "/" + name_ + ".png")
	await mouse(b, false)
	await process_frame
	await process_frame


func key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	root.push_input(e, true)
	await process_frame


func tile(x: int, y: int) -> Vector2:
	return game.board.global_position + (Vector2(x, y) + Vector2(0.5, 0.5)) * Board.T


func card_at(id: String) -> Vector2:
	for c in game._hand.get_children():
		if c.id == id:
			return c.global_position + c.size / 2
	return Vector2.ZERO


func lesson(i: int) -> void:
	game.teach(i)
	game.S.intro = false
	game.refresh()
	await process_frame


func _run() -> void:
	out = OS.get_cmdline_user_args()[0]
	Game.save_path = "user://test-input.json"
	if FileAccess.file_exists(Game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.save_path))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.store.d.speed = 2
	# the squad screen, by mouse
	var o: Control = game.screens._page.find_children("*", "Opt", true, false)[4]
	var team: Array = game.store.d.team.duplicate()
	await click(o.global_position + o.size / 2)
	await process_frame
	check("clicking a hero changes the squad", game.store.d.team != team)
	# lesson 1: drag the hero off the red
	await lesson(0)
	await drag(tile(3, 3), tile(2, 1), "drag_hero")
	check("dragging a hero moves it", game.S.units[0].x == 2 and game.S.units[0].y == 1)
	await key(KEY_U)
	check("U takes the move back", game.S.units[0].x == 3 and game.S.units[0].y == 3)
	await click(tile(2, 1))
	check("clicking a blue tile moves", game.S.units[0].x == 2)
	# lesson 2: drag a card on to an enemy that is out of range
	await lesson(1)
	await drag(card_at("strike"), tile(5, 3), "drag_card")
	while game.busy:
		await process_frame
	await create_timer(0.3).timeout
	check("dragging a card walks up and hits, and passes the lesson", game.S.get("end", "") == "pass")
	# lesson 3: click a card, then the enemy
	await lesson(2)
	await click(card_at("shove"))
	check("clicking a card holds it", game.kind() == "atk")
	await key(KEY_ESCAPE)
	check("Escape puts it back", game.kind() == "")
	await click(card_at("shove"))
	await click(tile(4, 3))
	while game.busy:
		await process_frame
	await create_timer(0.3).timeout
	check("shove into the sludge passes lesson 3", game.S.get("end", "") == "pass")
	# lesson 4: guard the archer, then end the turn by key
	await lesson(3)
	await drag(card_at("guard"), tile(2, 4))
	check("dragging Guard on to the Archer shields it", game.S.units[1].blk > 0)
	await key(KEY_E)
	while game.busy:
		await process_frame
	await process_frame
	check("the parry passes lesson 4", game.S.get("end", "") == "pass")
	# lesson 5: the whole combination
	await lesson(4)
	for q in [["sunder", 0], ["strike", 0], ["follow", 1], ["shoot", 1]]:
		game.sel = q[1]
		game.card = -1
		game.refresh()
		await process_frame
		await click(card_at(q[0]))
		await click(tile(4, 3))
		while game.busy:
			await process_frame
	await create_timer(0.3).timeout
	check("lesson 5 passes", game.S.get("end", "") == "pass")
	game.quit_lessons()
	await process_frame
	# Reset turn, and a saved run that comes back
	var R: Rules = game.R
	var r = R.new_run(0, ["paladin", "archer", "mage"]).run
	game.begin(R.new_fight(r))
	game.S.intro = false
	game._rev += 1
	game.mark()
	game.refresh()
	var start := str(game.S.units)
	var i: int = 0
	for u in R.crew(game.S):
		game.sel = u.id
		for k in game.hand().size():
			if game.selfish(game.hand()[k]) and R.ready(u, game.hand()[k]) and R.can_help(game.S, u, u, game.hand()[k]):
				game.card = k
				game.use(u.id)
				i = 1
				break
		if i:
			break
	if i == 0:
		var p = R.reach(game.S, game.S.units[0]).filter(func(q): return q != Vector2i(game.S.units[0].x, game.S.units[0].y))[0]
		game.sel = 0
		game.go(p.x, p.y)
		game.undo = []
	check("something changed", str(game.S.units) != start)
	game.take_back()
	check("Reset turn restores the turn", str(game.S.units) == start)
	var again = load("res://main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	check("a saved run is resumed", again.S.floor == game.S.floor and again.S == game.S and again.fighting())
	again.queue_free()
	# how long the slow parts take, late in a run with the biggest squad
	r = R.new_run(0, ["paladin", "archer", "mage"], [], [], true).run
	r.floor = 6
	r.squad.append(R.recruit("lancer"))
	game.begin(R.new_fight(r))
	game.S.intro = false
	game._rev += 1
	game.refresh()
	var worst := 0
	for u in R.crew(game.S):
		game.sel = u.id
		for k in game.hand().size():
			game.card = k
			game._rev += 1
			var t := Time.get_ticks_msec()
			game.refresh()
			worst = maxi(worst, Time.get_ticks_msec() - t)
	game.card = -1
	var t := Time.get_ticks_msec()
	game.end_turn()
	if not game.busy:
		t = Time.get_ticks_msec()
		game.end_turn()
	print("slowest picture with a card held: %d ms, working out an enemy turn: %d ms" % [worst, Time.get_ticks_msec() - t])
	print("INPUT DONE, wrong: %d" % bad)
	quit()

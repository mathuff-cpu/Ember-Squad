extends SceneTree
## Plays the real game through its own screens and input handlers, saving a picture of each kind of screen:
##   godot --path . -s tests/play.gd -- OUTPUT_FOLDER [fights]
## It uses its own save file, never the player's.

var game
var out := ""
var shots := {}


func _init() -> void:
	_run.call_deferred()


func shot(name_: String) -> void:
	if out == "" or shots.has(name_):
		return
	shots[name_] = true
	for i in 3:
		await process_frame
	await create_timer(0.15).timeout
	root.get_texture().get_image().save_png(out + "/" + name_ + ".png")


func press(text: String) -> bool:
	for b in game.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.disabled and b.text.begins_with(text):
			await create_timer(0.28, true, false, true).timeout
			b.pressed.emit()
			await process_frame
			await process_frame
			return true
	print("no button: ", text)
	return false


func options() -> Array:
	return game.screens._page.find_children("*", "Opt", true, false).filter(func(o): return o.live)


func choose(i := 0) -> void:
	await create_timer(0.28, true, false, true).timeout
	var o := options()
	if o.size():
		o[mini(i, o.size() - 1)].pressed.emit()
	await process_frame
	await process_frame


func settle() -> void:
	while game.busy:
		await process_frame


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0] if a.size() else ""
	var fights := int(a[1]) if a.size() > 1 else 3
	Game.save_path = "user://test-play.json"
	if FileAccess.file_exists(Game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.save_path))
	Engine.time_scale = 8.0
	seed(7)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.store.d.speed = 2
	await shot("01_chooser")
	# lessons: the first by moving off the red, then leave
	game.teach(0)
	await shot("02_lesson")
	await press("Try it")
	await shot("03_lesson_board")
	game.tap(2, 1)
	await press("End turn")
	await settle()
	await shot("04_lesson_done")
	assert(game.S.end == "pass", "lesson 1 should pass")
	await press("Leave")
	await press("Start run")
	await shot("05_relic")
	await choose()
	await shot("06_intro")
	await press("Fight")
	await shot("07_fight")
	game.board.tapped.emit(game.S.units[-1].x, game.S.units[-1].y)
	await shot("08_enemy")
	game.look = null
	var done := 0
	var guard := 0
	while done < fights and guard < 400:
		guard += 1
		if game.S.winner == "rats":
			await shot("20_defeat")
			break
		if game.fighting():
			await turn()
			continue
		await between()
		if game.S.intro and game.S.winner == "":
			done += 1
			await shot("06_intro_%d" % done)
			await press("Fight")
			await shot("07_fight_%d" % done)
	game.screens.toggle_menu()
	await shot("30_menu")
	game.screens._draw_menu("decks")
	await shot("31_decks")
	game.screens._draw_menu("help")
	await shot("32_help")
	game.screens.toggle_menu()
	# a saved game comes back the same
	var again := Store.new(Game.save_path)
	print("floor %d round %d winner '%s', save reads back: %s" % [game.S.floor + 1, game.S.round, game.S.winner, again.d.run.floor == game.S.floor and again.d.run.round == game.S.round])
	print("PLAYED")
	quit()


## a plain player: hit what can be hit, walking up if need be, block, then end the turn
func turn() -> void:
	var R: Rules = game.R
	for n in 24:
		await settle()
		if not game.fighting() or game.S.winner:
			return
		var S = game.S
		var did := false
		for u in R.crew(S):
			game.sel = u.id
			game.card = -1
			game.refresh()
			for i in game.hand().size():
				if i >= game.hand().size() or game.sel != u.id:
					break
				var id: String = game.hand()[i]
				if not R.ready(u, id):
					continue
				game._press(i)
				if game.card != i:
					did = true # a quick card played itself
					break
				var k: String = game.kind()
				if k == "atk" and game.shown.size():
					await shot("10_aim")
					var tid: int = game.shown.keys()[0]
					var t = S.units[tid]
					var before := str(S)
					game.tap(t.x, t.y)
					if str(game.S) == before and game.card >= 0:
						await shot("11_asks")
						game.tap(t.x, t.y)
					did = str(game.S) != before
				elif k == "ally" and game.board.view.ally.size():
					await shot("12_help")
					var o = S.units[game.board.view.ally[0]]
					game.tap(o.x, o.y)
					did = true
				elif k == "tile" and game.board.view.lay.size():
					game.tap(game.board.view.lay[0].x, game.board.view.lay[0].y)
					did = true
				if did:
					break
				game.card = -1
			if did:
				break
		if not did:
			break
	await settle()
	if not game.fighting() or game.S.winner:
		return
	# spare moves: out of the red
	for u in R.crew(game.S):
		if R.can_move(game.S, u):
			game.sel = u.id
			game.card = -1
			game.refresh()
			var best := Vector2i(-1, -1)
			var least: int = R.incoming(game.S)[u.id].lose
			for p in game.board.view.moves:
				var o = R.if_moved(game.S, u.id, p.x, p.y)
				if o != null and o.has(u.id) and o[u.id].lose < least:
					least = o[u.id].lose
					best = p
			if best.x >= 0:
				game.tap(best.x, best.y)
				await settle()
				if game.S.winner:
					return
	var was: int = game.S.round
	game.end_turn()
	if not game.busy:
		game.end_turn()
	await create_timer(0.6).timeout
	await shot("13_enemy_turn")
	await settle()
	assert(game.S.round > was or game.S.winner != "", "the round should move on")


func between() -> void:
	var S = game.S
	if S.done:
		await shot("21_done")
		await press("New run")
		await press("Start run")
	elif S.start:
		await choose()
	elif S.intro and S.winner == "":
		return
	elif S.event != null:
		await shot("16_event")
		if S.event.end:
			await press("Back to the map" if S.doors[S.through].has("stop") else "On to")
		else:
			await choose()
	elif game.screens.swap >= 0:
		await shot("14_replace")
		await choose()
	elif S.doors != null and S.doors[0].has("stop"):
		game.screens.map_sel = S.doors[randi() % S.doors.size()].stop
		game.refresh()
		await shot("15_map")
		await press("Go")
	elif S.doors != null:
		await shot("17_rift" if S.cleared and not S.crossed else "15_doors")
		await choose()
	elif S.offers[0].has("spec"):
		await shot("18_paths")
		if options().size() == 2 and game.screens.paths.size() < S.run.squad.size():
			await choose(randi() % 2)
		else:
			await press("Take these")
	elif S.offers[0].has("master"):
		await shot("19_mastery")
		await press("Continue")
	else:
		await shot("14_prize_" + ("gift" if S.prize == "gift" else S.offers[0].keys()[-1]))
		await choose()

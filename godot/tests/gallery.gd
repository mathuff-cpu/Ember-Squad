extends SceneTree
## Jumps straight to the parts of a run that take an hour to reach, and saves a picture of each:
##   godot --path . -s tests/gallery.gd -- OUTPUT_FOLDER fights
##   godot --path . -s tests/gallery.gd -- OUTPUT_FOLDER pages
## It uses its own save file, never the player's.

var game
var out := ""


func _init() -> void:
	_run.call_deferred()


func shot(name_: String) -> void:
	await create_timer(0.35).timeout
	root.get_texture().get_image().save_png(out + "/" + name_ + ".png")


func run_at(floor_: int, levels := 0) -> Dictionary:
	var R: Rules = game.R
	var r = R.new_run(1, ["paladin", "necromancer", "alchemist"], ["undead", "company", "elementals"], [], true).run
	r.floor = floor_
	r.relics = [R.RELICS.keys()[0]]
	for m in r.squad:
		if levels > 0:
			R.specialize(m, R.SPECS[m.t].keys()[0])
		if levels > 1:
			R.master(m)
	return r


func show_(s: Dictionary) -> void:
	game.R.load_state(s)
	game.begin(s)


## a fight that has just been won
func won(r: Dictionary) -> Dictionary:
	var s: Dictionary = game.R.new_fight(r)
	s.intro = false
	s.late = []
	s.stalk = 0
	s.round = 20 # past every reinforcement
	for u in s.units:
		if u.f == "rats":
			u.hp = 0
	game.R.check(s)
	assert(s.winner == "you", "the shortcut must really win the fight")
	return s


func _run() -> void:
	out = OS.get_cmdline_user_args()[0]
	Game.save_path = "user://test-gallery-%s.json" % OS.get_cmdline_user_args()[1]
	if FileAccess.file_exists(Game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.save_path))
	seed(3)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.store.d.speed = 2
	var R: Rules = game.R
	if OS.get_cmdline_user_args()[1] == "fights":
		await _fights(R)
	else:
		await _pages(R)
	print("GALLERY DONE")
	quit()


func _fights(R: Rules) -> void:
	for f in [1, 3, 5, 6, 8]:
		var s := R.new_fight(run_at(f, 1 if f < 4 else 2))
		show_(s)
		await shot("floor_%d_intro" % (f + 1))
		s.intro = false
		game.mark()
		game.refresh()
		await shot("floor_%d" % (f + 1))
		print("floor %d: winner '%s'" % [f + 1, s.winner])
		if f == 1:
			game.boss_enters()
			await shot("boss_enters")
		for i in 2:
			if game.S.winner == "":
				game.end_turn()
				if not game.busy:
					game.end_turn()
				while game.busy:
					await process_frame
		await shot("floor_%d_later" % (f + 1))
	# each act's first room, for its art
	for t in ["rats", "elementals", "undead", "company"]:
		var r := run_at(0)
		r.path = [t, "rats" if t != "rats" else "undead", "company" if t != "company" else "elementals"]
		var s := R.new_fight(r)
		s.intro = false
		show_(s)
		await shot("act_" + t)


func _pages(R: Rules) -> void:
	# prizes after bosses
	show_(won(run_at(1)))
	await shot("paths")
	game.screens.paths = {0: R.SPECS.paladin.keys()[0], 1: R.SPECS.necromancer.keys()[1], 2: R.SPECS.alchemist.keys()[0]}
	game.refresh()
	await shot("paths_all")
	show_(won(run_at(3, 1)))
	print("after floor 4 prize: ", game.S.prize)
	await shot("mastery")
	var s := won(run_at(5, 2))
	show_(s)
	game.bank()
	print("wins on record: ", game.store.d.file.wins)
	var guard := 0
	while game.S.doors == null and not game.S.done and guard < 9:
		guard += 1
		game.S = R.take(game.S, game.S.offers.size() - 1)
	game.refresh()
	print("after floor 6: cleared %s doors %s" % [game.S.cleared, game.S.doors != null])
	await shot("rift")
	game.S = R.cross(game.S)
	game.refresh()
	await shot("gifts")
	s = won(run_at(8, 2))
	show_(s)
	game.bank()
	game.refresh()
	print("after floor 9: done %s" % s.done)
	await shot("done")
	game.start()
	game.screens._open = {"unlocks": true, "past": true}
	game.refresh()
	game.screens._scroll.set_deferred("scroll_vertical", 700)
	await process_frame
	await process_frame
	game.screens._scroll.scroll_vertical = 700
	await shot("records")
	# events
	for id in R.EVENTS:
		var q := won(run_at(2, 1))
		q.offers = []
		q.queue = []
		q.doors = [R.door(q.run, q.floor + 1, {"event": id})]
		show_(R.enter(q, 0))
		if id == R.EVENTS.keys()[0]:
			await shot("event")
		else:
			await process_frame
	# the Choir
	game.start()
	game.call_choir()
	await process_frame
	game.S.intro = false
	game.mark()
	game.refresh()
	game.end_turn()
	if not game.busy:
		game.end_turn()
	while game.busy and not game._hush.get_meta("open", false):
		await process_frame
	await shot("choir_eyes")
	while game.busy:
		await process_frame
	await shot("choir")
	print("choir here: ", R.choir(game.S) != null)
	# every setting and lesson page
	for i in Lessons.LIST.size():
		game.teach(i)
		game.S.intro = false
		game.refresh()
		await shot("lesson_%d" % (i + 1))
		game.S.end = "pass"
		game.refresh()
		await process_frame

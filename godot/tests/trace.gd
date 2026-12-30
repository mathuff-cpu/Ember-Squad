extends SceneTree
## Plays random fights with a fixed seed and writes a hash of the whole state after every step to
## user://trace.txt. The original JavaScript rules, driven by the same bot and dice, give the same lines.
## godot --headless --path . -s tests/trace.gd -- FIRST LAST [full]

var R := Rules.new()


func canon(v, k := "") -> String:
	if v == null or (v is bool and not v) or (v is String and v == "") or ((v is int or v is float) and v == 0):
		return ""
	if (k == "lvl" or k == "picks") and v is int and v == 1:
		return ""
	if v is Array:
		return "[" + ",".join(v.map(func(e): return canon(e))) + "]" if v.size() else ""
	if v is Dictionary:
		var o := []
		var keys: Array = v.keys().map(func(q): return String(q))
		keys.sort()
		for q in keys:
			var c := canon(v[q], q)
			if c:
				o.append(q + ":" + c)
		return "{" + ",".join(o) + "}" if o.size() else ""
	return str(v)


func hash_of(t: String) -> int:
	var h := 7
	for i in t.length():
		h = (h * 31 + t.unicode_at(i)) % 2147483647
	return h


func forecast(f: Dictionary) -> Array:
	return f.values().map(func(v): return [v.lose, v.dead, v.parry])


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var file := FileAccess.open("user://trace.txt", FileAccess.WRITE)
	for i in range(int(a[0]), int(a[1]) + 1):
		file.store_string("\n".join(trace(i, a.size() > 2)) + "\n")
	file.close()
	print("trace written")
	quit()


func trace(seed_: int, full: bool) -> Array:
	var out := []
	var W := Rules.W
	R.seed_for_tests(seed_)
	var n := [0]
	var s := {}
	var put := func(state, tag, extra = null):
		var t := canon(state) + "|" + canon(extra)
		out.append("%d %d %s %s" % [seed_, n[0], tag, t if full else str(hash_of(t))])
		n[0] += 1
	var step: int = R.pick_one([0, 1, 2, 3, 4, 5])
	var squad := R.shuffle(R.RECRUITS.duplicate()).slice(0, 4)
	s = R.new_run(step, squad.slice(0, 3), [], "all")
	s.run.rift = true
	put.call(s, "new")
	var run := R.clone(s.run)
	run.floor = R.pick_one([0, 1, 2, 3, 4, 5, 6, 7, 8])
	if run.floor > 1:
		run.squad.append(R.recruit(squad[3]))
	for m in run.squad:
		if run.floor > 1:
			R.specialize(m, R.pick_one(R.SPECS[m.t].keys()))
		if run.floor > 3:
			R.master(m)
		for i in 3:
			var c: String = R.pick_one(R.BUILDS[m.t][R.pick_one(R.BUILDS[m.t].keys())])
			m.deck.append(R.pick_one([c, c + "+"]))
		if run.floor > 5:
			m.gift = R.pick_one(R.GIFTS.keys())
	run.relics = R.shuffle(R.RELICS.keys()).slice(0, 4)
	s = R.new_fight(run)
	put.call(s, "fight")
	var round_ := 0
	while round_ < 60 and not s.done and s.winner != "rats":
		round_ += 1
		if s.winner:
			var k := 0
			while not s.done and k < 20:
				k += 1
				if s.event != null:
					if s.event.end:
						s = R.onward(s)
						put.call(s, "onward")
						if s.winner:
							continue # back on the map
						break
					s = R.decide(s, int(R.rnd() * s.event.options.size()))
					put.call(s, "decide")
					continue
				if s.offers.size():
					var i := int(R.rnd() * s.offers.size())
					var o = s.offers[i]
					var rep = null
					if o.has("card") and R.rnd() < 0.5:
						rep = R.pick_one(s.run.squad[o.slot].deck)
					s = R.take(s, i, rep)
					put.call(s, "take")
					if s.crossed and s.offers.is_empty() and s.doors == null:
						break
					continue
				if s.doors != null:
					if s.cleared and not s.crossed:
						s = R.cross(s)
						put.call(s, "cross")
						continue
					s = R.enter(s, int(R.rnd() * s.doors.size()))
					put.call(s, "enter")
					if s.event == null:
						break
					continue
				break
			if s.winner:
				break
		for a in 14:
			if s.winner:
				break
			var acts := []
			for u in s.units:
				if not R.hero(u) or u.hp <= 0:
					continue
				if R.can_move(s, u):
					var tiles := R.reach(s, u).map(func(p): return p.y * W + p.x)
					tiles.sort()
					for p in tiles:
						if p != u.y * W + u.x:
							acts.append([0, u.id, p])
				for i in u.hand.size():
					var id: String = u.hand[i]
					if not R.ready(u, id):
						continue
					var c = R.CARDS[id]
					if c.kind == "tile":
						for p in 63:
							if R.can_lay(s, u, p, id):
								for q in 3:
									acts.append([1, u.id, i, p])
					else:
						for t in s.units:
							if t.hp > 0 and (R.can_hit(s, u, t, id) if c.kind == "atk" else R.can_help(s, u, t, id)):
								for q in 6:
									acts.append([1, u.id, i, t.id])
			if acts.is_empty():
				break
			var c: Array = R.pick_one(acts)
			var u = s.units[c[1]]
			var tag := ".".join(c)
			if c[0] == 0:
				if R.rnd() < 0.2:
					var f = R.if_moved(s, c[1], c[2] % W, c[2] / W)
					put.call(s, "ifmoved", forecast(f) if f != null else null)
				var log = R.move_unit(s, c[1], c[2] % W, c[2] / W)
				put.call(s, "move " + tag, log)
			else:
				var id: String = u.hand[c[2]]
				var ch = R.card_hit(s, u, id)
				if R.CARDS[id].kind == "atk":
					var p := R.preview(s, c[1], c[3], id)
					put.call(s, "preview " + id, [p.lose, p.dead, p.rises, p.lash, p.part, p.combo, p.friends, p.onto + 1, R.can_combo(s, u, id), ch])
				var log = R.play_card(s, c[1], c[2], c[3])
				put.call(s, "play %s %s" % [id, tag], log)
			if R.rnd() < 0.1:
				break
		if s.winner:
			continue
		put.call(s, "incoming", forecast(R.incoming(s)))
		put.call(s, "info", [R.turn_order(s), R.waiting(s), R.coming(s), s.units.map(func(u):
			var l = R.to_lash(u)
			return [0 if l == null else l + 1, R.hurts_at(s, u), R.harmless(s, u)])])
		var log := []
		R.discard(s)
		for e in R.alive(s, "rats"):
			if s.winner:
				break
			if e.hp <= 0 or not R.threatens(e, s):
				e.mark = null
				e.prey = null
				continue
			R.rat_attack(s, e.id, log)
		put.call(s, "attack", log)
		if not s.winner:
			var l := []
			R.end_round(s, l)
			put.call(s, "round", l)
		if not s.winner:
			var l := []
			R.arrive(s)
			for e in R.alive(s, "rats"):
				R.rat_plan(s, e.id, l)
			R.start_turn(s)
			put.call(s, "plan", l)
		if not s.winner:
			for u in R.crew(s):
				if R.rnd() < 0.8:
					u.hp = maxi(u.hp, R.STATS[u.t].hp - int(R.rnd() * 8))
	put.call(s, "end %s f%d" % [s.winner if s.winner else "-", s.floor])
	var p := R.tally(R.fresh_file(), R.clone(s))
	out.append("%d tally %d" % [seed_, hash_of(canon(p) + canon(R.earned(p)))])
	return out

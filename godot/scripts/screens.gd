class_name Screens
extends Control
## Everything that is not the board: choosing a squad, relics, prizes and doors, events, defeat, and the menu.
## Pages are rebuilt from the state of the run each time something is chosen.

const WIDE := 1080.0

var g # the Game
var paths := {} ## slot -> path picked so far, on the level 2 screen
var turn_of := -1
var swap := -1 ## the prize waiting for a card to replace
var map_sel := {} ## the stop being read about on the map
var _scroll := ScrollContainer.new()
var _page := VBoxContainer.new()
var _pin := HBoxContainer.new()
var _menu := Control.new()
var _open := {} ## folded sections that are open
var _since := 0
var _sure_new := false
var _news_told := false


func setup(game) -> void:
	g = game
	position = Vector2(0, 48)
	size = Game.VIEW - Vector2(0, 48)
	mouse_filter = MOUSE_FILTER_IGNORE
	_scroll.position = Vector2((Game.VIEW.x - WIDE) / 2 - 10, 0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_page.custom_minimum_size = Vector2(WIDE, 0)
	_page.add_theme_constant_override("separation", 8)
	_scroll.add_child(_page)
	_pin.position = Vector2((Game.VIEW.x - WIDE) / 2 - 10, size.y - 66)
	_pin.size = Vector2(WIDE, 56)
	_pin.add_theme_constant_override("separation", 10)
	add_child(_pin)
	_menu.position = Vector2(0, -48)
	_menu.size = Game.VIEW
	_menu.visible = false
	add_child(_menu)


func fresh() -> void:
	paths = {}
	turn_of = -1
	swap = -1
	map_sel = {}
	_news_told = false
	_scroll.scroll_vertical = 0


## is there something to show instead of the board?
func wanted() -> bool:
	var S = g.S
	return S.get("choose", false) or S.start or S.intro or S.get("end", "") != "" or (S.winner != "" and not g.busy and S.lesson == null)


# ---- small pieces ----
func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func _h(text: String, size_ := 28, c := Pix.INK) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", Game.bold(1.0))
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", c)
	_page.add_child(l)


func _h3(text: String) -> void:
	_h(text, 18, Pix.GOLD)


func _p(text: String, to: Control = null) -> void:
	(to if to != null else _page).add_child(Opt.rich(text))


func _grid(cols: int) -> GridContainer:
	var n := GridContainer.new()
	n.columns = cols
	n.add_theme_constant_override("h_separation", 8)
	n.add_theme_constant_override("v_separation", 8)
	n.size_flags_horizontal = SIZE_EXPAND_FILL
	_page.add_child(n)
	return n


func _add(o: Opt, cb: Callable, to: Control = null) -> Opt:
	(to if to != null else _page).add_child(o)
	if cb.is_valid():
		o.pressed.connect(_guard(cb), CONNECT_DEFERRED)
	return o


## one press, one choice: a second click that lands on the next page is ignored
func _guard(cb: Callable) -> Callable:
	return func():
		if g.busy or Time.get_ticks_msec() - _since < 250:
			return
		_since = Time.get_ticks_msec()
		cb.call()


func _btn(text: String, cb: Callable, main := false, to: Control = null) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 40)
	if main:
		Game.main_button(b)
		b.add_theme_font_size_override("font_size", 22)
	(to if to != null else _page).add_child(b)
	b.pressed.connect(_guard(cb), CONNECT_DEFERRED)
	return b


func _pinned(text: String, cb: Callable, main := true) -> Button:
	var b := _btn(text, cb, main, _pin)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	return b


## a heading that opens and closes what comes under it. True: draw the inside
func _fold(id: String, text: String) -> bool:
	var on: bool = _open.get(id, false)
	var b := _btn(("▾ " if on else "▸ ") + text, func():
		_open[id] = not on
		g.sound.play("tap")
		refresh())
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return on


func _squad() -> void:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 18)
	_page.add_child(f)
	for m in g.S.run.squad:
		var h := HBoxContainer.new()
		h.add_child(Opt.picture(g.pix.face(m), 40))
		var l := Label.new()
		l.text = "%s  %s" % [g.R.title_of(m), "%d/%d" % [m.hp, g.R.STATS[m.t].hp] if m.hp > 0 else "fallen"]
		h.add_child(l)
		if m.hp <= 0:
			h.modulate = Color(0.6, 0.5, 0.5)
		f.add_child(h)


# ---- which page ----
func refresh() -> void:
	visible = true
	var on := wanted()
	_scroll.visible = on
	_pin.visible = on
	if not on:
		return
	var S = g.S
	var at := _scroll.scroll_vertical
	_clear(_page)
	_clear(_pin)
	_since = maxi(_since, 0)
	if S.lesson != null:
		_lesson()
	elif S.winner == "rats":
		_defeat()
	elif S.get("choose", false):
		_chooser()
	else:
		if swap < 0:
			_trail()
		if S.start:
			_start_relic()
		elif S.event != null:
			_event()
		elif S.intro:
			_intro()
		elif S.done:
			_done()
		elif swap >= 0:
			_replace()
		elif S.doors != null and S.cleared and not S.crossed:
			_rift()
		elif S.doors != null and S.doors.size() and S.doors[0].has("stop"):
			_map()
		elif S.doors != null:
			_doors()
		elif S.offers.size() and S.offers[0].has("spec"):
			_paths()
		elif S.offers.size() and S.offers[0].has("master"):
			_mastery()
		elif S.prize == "gift" and S.offers.size():
			_gifts()
		else:
			_prizes()
		if swap < 0 and not S.done and (S.start or S.event != null or S.intro or (S.doors == null and S.offers.size())):
			_peek()
	_scroll.size = Vector2(WIDE + 20, size.y - (76 if _pin.get_child_count() else 8))
	_scroll.set_deferred("scroll_vertical", at)


## after a choice: save it and draw what comes next, from the top
func _next(sound_ := "lift") -> void:
	g.sound.play(sound_)
	_scroll.scroll_vertical = 0
	g._changed()
	g.refresh()


## the floors of this run, with a face on the bosses
func _trail() -> void:
	var S = g.S
	if S.done and S.run.practice:
		return
	var n: int = Rules.END + 1 if S.floor > Rules.LAST or S.crossed else Rules.LAST + 1
	var past: int = S.floor + 1 if S.winner == "you" or S.done else S.floor
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	_page.add_child(h)
	for i in n:
		var P: Dictionary = g.R.place(S.run, i)
		if i % 2 == 0 and i <= Rules.LAST or i == Rules.LAST + 1:
			var l := Label.new()
			l.text = ("   " if i else "") + P.act.trim_prefix("The ")
			l.add_theme_color_override("font_color", Pix.DIM)
			l.add_theme_font_size_override("font_size", 14)
			h.add_child(l)
		var c: Color = Pix.TINT[P.theme]
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(38, 38)
		box.add_theme_stylebox_override("panel", Pix.box(c.darkened(0.2) if i < past else (Color("3a2f1e") if i == past else Pix.PANEL), Pix.GOLD if i == past else c, 2, 2))
		if P.boss:
			box.add_child(Opt.picture(g.pix.unit_of(P.boss), 32))
			box.tooltip_text = "Boss: %s" % g.R.STATS[P.boss].name
		elif i <= Rules.LAST and g.R.has_map(S.run):
			box.add_child(Opt.picture(g.pix.icon("sword"), 24))
		else:
			var l := Label.new()
			l.text = str(i + 1)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(l)
		h.add_child(box)


# ---- choosing a squad ----
func _goal(id: String) -> Dictionary:
	for q in g.R.GOALS:
		if q.id == id:
			return q
	return {}


func _chooser() -> void:
	var d: Dictionary = g.store.d
	var R: Rules = g.R
	d.team = d.team.filter(g.may)
	var team: Array = d.team
	var begun: bool = d.file.get("taught", 0) or d.runs.size()
	_h("Choose your squad")
	_p("Pick three. Two of the others will offer to join you after the first fight.")
	if not begun:
		_add(Opt.make(g.pix.unit("paladin"), "New here? Play the lessons", "Five tiny boards, one idea each. You can leave at any time.", true, false, Pix.VIOLET), g.teach.bind(0))
	var sets := HFlowContainer.new()
	_page.add_child(sets)
	for q in g.pix.ui.SETS:
		if q[1].all(g.may):
			var b := _btn(q[0], func():
				g.sound.play("tap")
				d.team = q[1].duplicate()
				g.store.save()
				refresh(), false, sets)
			if q[1].all(func(t): return team.has(t)) and team.size() == 3:
				b.add_theme_stylebox_override("normal", Pix.box(Color("3a2f1e"), Pix.GOLD))
	var n := _grid(3)
	for t in R.RECRUITS:
		var s = R.STATS[t]
		if not g.may(t):
			var goal := _goal(t)
			var a: Array = R.goal_at(d.file, goal)
			_add(Opt.make(g.pix.unit(t), s.name, "Locked. %s%s." % [goal.text, " (%d of %d)" % [mini(a[0], a[1]), a[1]] if a[1] > 1 else ""], false), Callable(), n).modulate.a = 0.65
			continue
		_add(Opt.make(g.pix.unit(t), s.name, "%d HP, attack %d, move %d. %s" % [s.hp, s.atk, s.move, g.pix.ui.BLURB[t]], true, team.has(t)), func():
			g.sound.play("tap")
			if team.has(t):
				team.erase(t)
			else:
				if team.size() == 3:
					team.pop_front()
				team.append(t)
			g.store.save()
			refresh(), n)
	_h3("Difficulty step")
	var steps := HBoxContainer.new()
	_page.add_child(steps)
	for i in R.LADDER.size():
		var b := _btn(str(i), func():
			g.sound.play("tap")
			d.step = i
			g.store.save()
			refresh(), false, steps)
		b.custom_minimum_size.x = 48
		b.disabled = i > d.open
		if i == d.step:
			b.add_theme_stylebox_override("normal", Pix.box(Color("3a2f1e"), Pix.GOLD))
	_p((" ".join(R.LADDER.slice(1, d.step + 1)) if d.step else R.LADDER[0]) + (" The rift is open to you after the third boss." if d.open else "")
		+ (" Win on step %d to open step %d." % [d.open, d.open + 1] if d.open < 5 else ""))
	_unlocks()
	_past()
	if begun:
		_btn("Play the lessons", g.teach.bind(0))
	for i in 3:
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(56, 56)
		slot.add_theme_stylebox_override("panel", Pix.box(Pix.PANEL, Pix.GOLD if i < team.size() else Pix.LINE, 2, 3))
		if i < team.size():
			slot.add_child(Opt.picture(g.pix.unit(team[i]), 46))
		_pin.add_child(slot)
	var go := _pinned("Start run" if team.size() == 3 else "Pick %d more" % (3 - team.size()), func():
		g.sound.play("door")
		g.store.save()
		g.begin(R.new_run(d.step, team.duplicate(), [], g.pool())))
	go.disabled = team.size() != 3


func _goal_row(q: Dictionary, to: Control) -> void:
	var R: Rules = g.R
	var a: Array = R.goal_at(g.store.d.file, q)
	var yes: bool = a[0] >= a[1]
	var pic = "◆"
	var name_ := ""
	var what := ""
	match q.kind:
		"hero":
			pic = g.pix.unit(q.id)
			name_ = R.STATS[q.id].name
			what = R.STATS[q.id].trait
		"relic":
			name_ = R.RELICS[q.id].name
			what = R.RELICS[q.id].text
		_:
			pic = g.pix.unit(q.of)
			name_ = R.CARDS[q.id].name
			what = "%s card. %s" % [R.STATS[q.of].name, R.CARDS[q.id].text]
	var o := Opt.make(pic, name_ + ("  ✓" if yes else ("  %d/%d" % [a[0], a[1]] if a[1] > 1 else "")), what if yes else q.text + ".", false, false, Pix.OK.darkened(0.4) if yes and q.kind != "relic" else Pix.LINE, 38)
	if not yes:
		o.modulate.a = 0.75
	to.add_child(o)


func _unlocks() -> void:
	if not _fold("unlocks", "Unlocks: %d of %d" % [g.pool().size(), g.R.GOALS.size()]):
		return
	for q in [["Heroes", "hero"], ["Relics", "relic"], ["Cards", "card"]]:
		_h3(q[0])
		var n := _grid(2)
		for goal in g.R.GOALS:
			if goal.kind == q[1]:
				_goal_row(goal, n)


func _news() -> void:
	var S = g.S
	if not S.get("news", []).size() or _news_told or S.get("told", false):
		return
	var t := Words.gold("Unlocked")
	for id in S.news:
		var q := _goal(id)
		t += "\n" + Words.b(g.R.STATS[id].name if q.kind == "hero" else (g.R.RELICS[id].name if q.kind == "relic" else g.R.CARDS[id].name))
	t += "\n" + Words.dim("Ready from the next prize on, and in every run after this." if S.winner == "you" and not S.done else "Ready for your next run.")
	_page.add_child(Opt.make("★", "", t, false, false, Pix.GOLD.darkened(0.35)))


func _past() -> void:
	var runs: Array = g.store.d.runs
	if runs.is_empty():
		return
	var R: Rules = g.R
	if not _fold("past", "Your runs: %d won of %d" % [runs.filter(func(r): return r.won).size(), runs.size()]):
		return
	var by := {}
	for r in runs:
		if r.by:
			by[r.by] = by.get(r.by, 0) + 1
	if by.size():
		var worst: String = by.keys()[0]
		for k in by:
			if by[k] > by[worst]:
				worst = k
		_p("Most often beaten by %s." % worst)
	_h3("Wins by hero")
	var n := _grid(4)
	for t in R.RECRUITS:
		var had := runs.filter(func(r): return r.squad.any(func(q): return q[0] == t))
		if had.size():
			n.add_child(Opt.make(g.pix.unit(t), "", "%s\n%s" % [R.STATS[t].name, Words.b("%d/%d" % [had.filter(func(r): return r.won).size(), had.size()])], false, false, Pix.LINE, 36))
	_h3("Latest runs")
	for r in runs.slice(0, 12):
		var head: String = "Sealed the rift" if r.rift else (("Won, fell on floor %d" % r.floor if r.floor > Rules.LAST + 1 else "Won") if r.won else ("Fell " + r.where if r.get("where") else "Fell on floor %d" % r.floor))
		var t := "%s  Step %d · %s\n%s\n" % [Words.b(head), r.step, r.at, ", ".join(r.squad.map(func(q): return R.SPECS[q[0]][q[1]].title if q[1] else R.STATS[q[0]].name))]
		t += ", ".join(r.path.map(func(k): return R.THEMES[k].act)) + (". Beaten by %s" % r.by if r.by else "")
		t += (". Relics: %s" % ", ".join(r.relics.map(func(k): return R.RELICS[k].name)) if r.relics.size() else "") + "."
		_page.add_child(Opt.make(null, "", t, false, false, Pix.GOLD if r.won else Pix.LINE))


# ---- during a run ----
func _start_relic() -> void:
	var S = g.S
	var R: Rules = g.R
	_h("Choose a relic")
	_p("It changes the rules for your whole squad, for the whole run. This run goes through %s." % Words.and_(S.run.path.map(func(t): return R.THEMES[t].act)))
	_squad()
	for i in S.offers.size():
		var r = R.RELICS[S.offers[i].relic]
		_add(Opt.make("◆", r.name, r.text), func():
			g.sound.play("prize")
			g.begin(R.take(S, i)))


func _event() -> void:
	var S = g.S
	var R: Rules = g.R
	var E = R.EVENTS[S.event.id]
	_h(E.name)
	_p(S.event.end if S.event.end else E.text)
	_squad()
	if S.event.end:
		_pinned("Back to the map" if S.doors[S.through].has("stop") else "On to the fight", func():
			g.sound.play("door")
			var n := R.onward(S)
			if is_same(n, S):
				_next("door")
			else:
				g.begin(n))
		return
	for i in S.event.options.size():
		var o = S.event.options[i]
		_add(Opt.make(null, o.label, o.text), func():
			g.S = R.decide(S, i)
			_next("boost"))


func _intro() -> void:
	var S = g.S
	var R: Rules = g.R
	var F: Dictionary = g.here()
	_p("[color=#f6c445]%s, %s%s[/color]%s" % [F.act, g.spot(), " · Step %d" % S.run.step if S.run.step else "",
		" · " + Words.red("Elite") if S.elite else (" · [color=#8dffab][b]Rescue[/b][/color]" if S.rescue else "")])
	_h(F.name)
	_p(F.tip)
	for e in S.units:
		if e.elite:
			_p("%s %s Beat it for a relic and two card prizes. If it gets away, you get neither." % [Words.red("%s, %s." % [R.STATS[e.t].name, R.ELITES[e.elite].name]), R.ELITES[e.elite].text])
			break
	if S.twist:
		_p(Words.violet(R.TWISTS[S.twist].name + ":") + " " + g.words.twist_note(S.twist))
	if S.rescue:
		_p("A prisoner is caged on your side. Keep it alive to the end of round %d, or clear the room, and you take a relic as well as the usual prize. If it dies, clear the room for the usual prize alone." % Rules.RESCUE)
	var kin = R.KIN.get(F.theme)
	if kin != null:
		_page.add_child(Opt.make(null, "", "%s %s\n%s %s" % [Words.b(kin.name), kin.text, Words.b("Answer:"), kin.beat], false, false, Pix.TINT[F.theme]))
	var n := _grid(2)
	var had := []
	for u in R.alive(S, "rats"):
		if not had.has(u.t):
			had.append(u.t)
			var s = R.STATS[u.t]
			n.add_child(Opt.make(g.pix.unit_of(u.t), "", "%s %d HP, attack %d\n%s" % [Words.b(s.name), R.max_hp(u.t, "rats"), R.power(u.t), g.words.trait_of(s.trait)], false))
	_h3("Your squad")
	_squad()
	if S.run.relics.size():
		_h3("Relics")
		_p(g.words.relics())
	_pinned("Fight", func():
		g.sound.play("turn")
		S.intro = false
		g._rev += 1
		g.mark()
		g.refresh()
		if S.lesson == null:
			g.boss_enters())


func _opened() -> void:
	if g.S.get("opened"):
		_p(Words.gold("Step %d is open." % g.S.opened) + " " + g.R.LADDER[g.S.opened])


func _done() -> void:
	var S = g.S
	var end: bool = S.floor == Rules.END
	_h("The rift is sealed" if end else "You beat the run", 28, Pix.GOLD)
	_news()
	_p((S.why + " All three acts and the void are clear" if end else S.why.replace("The rest", "Its followers") + " All three acts are clear") + (" on step %d" % S.run.step if S.run.step else "") + ".")
	if S.floor == Rules.LAST and not S.run.rift:
		_p(Words.violet("Behind the throne, something tears.") + " On your next runs you can go through it after the third boss.")
	_opened()
	_h3("Survivors")
	_squad()
	if S.run.relics.size():
		_h3("Relics")
		_p(g.words.relics())
	_pinned("New run", func():
		g.sound.play("tap")
		g.start())


func _rift() -> void:
	var S = g.S
	_h("A rift opens", 28, Color("d0a4ff"))
	_news()
	var c := TextureRect.new()
	c.texture = g.pix.room("swirl", 4)
	c.texture_filter = TEXTURE_FILTER_LINEAR
	c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	c.custom_minimum_size = Vector2(0, 150)
	c.resized.connect(func(): c.pivot_offset = c.size / 2)
	_page.add_child(c)
	c.create_tween().set_loops().tween_property(c, "rotation", -TAU, 5.5).from(0.0)
	_p("You have won this run%s, and nothing past here can take that away. Beyond the rift are three more floors, harder than anything above, and whatever is asleep at the bottom." % (" on step %d" % S.run.step if S.run.step else ""))
	_opened()
	_squad()
	_add(Opt.make(null, "Step through", "Three floors of the void, with your squad, decks and relics as they are.", true, false, Pix.VIOLET), func():
		g.S = g.R.cross(S)
		_next("rift"))
	_add(Opt.make(null, "Leave with the win", "End the run here."), func():
		g.S = g.R.leave(S)
		_next("triumph"))


# ---- the map of an act ----
## kind -> name, icon, colour
const STOPK := {
	"fight": ["Fight", "sword", Color("ffcf5a")], "elite": ["Elite", "skull", Color("ff5a4d")],
	"camp": ["Camp", "flame", Color("ffb03a")], "event": ["Something odd", "ask", Color("c9a4ff")],
	"rescue": ["Rescue", "key", Color("8fe04a")], "boss": ["Boss", "skull", Color("ff5a4d")]}
const CHART := Vector2(560, 440)


static func _spot_on(p: Dictionary) -> Vector2:
	return Vector2(CHART.x * (1 + 2 * p.c) / 6, CHART.y - 44 - p.r * 87)


## the stops of one act and the ways between them. look: only to read, nothing to choose
func _chart(to: Control, look := false) -> void:
	var S = g.S
	var a: int = S.run.at.a if look else S.doors[0].stop.a
	var rows: Array = S.run.map[a]
	var next: Array = [] if look else S.doors.map(func(d): return d.stop)
	var been: Array = S.run.trail.filter(func(p): return p.a == a)
	var on := func(list: Array, r: int, i: int): return list.any(func(p): return p.r == r and p.i == i)
	var lines := []
	for r in rows.size():
		for i in rows[r].size():
			for j in rows[r][i].to:
				var here_: bool = been.size() > 0 and been[-1].r == r and been[-1].i == i
				var c := Color("6d6180")
				if on.call(been, r, i) and on.call(been, r + 1, j):
					c = Pix.GOLD
				elif here_ and on.call(next, r + 1, j):
					c = Color.WHITE
				lines.append([_spot_on({"c": rows[r][i].c, "r": r}), _spot_on({"c": rows[r + 1][j].c, "r": r + 1}), c])
	var chart := Control.new()
	chart.custom_minimum_size = CHART
	chart.draw.connect(func():
		for l in lines:
			if l[2] == Color("6d6180"):
				chart.draw_dashed_line(l[0], l[1], l[2], 3.0, 7.0)
			else:
				chart.draw_line(l[0], l[1], l[2], 3.0))
	to.add_child(chart)
	for r in rows.size():
		for i in rows[r].size():
			_stop(chart, a, r, i, on.call(been, r, i), on.call(next, r, i), look)


func _stop(chart: Control, a: int, r: int, i: int, was: bool, open_: bool, look: bool) -> void:
	var S = g.S
	var n: Dictionary = S.run.map[a][r][i]
	var boss: bool = n.k == "boss"
	var side := 74.0 if boss else 56.0
	var sel: bool = not look and map_sel.get("r") == r and map_sel.get("i") == i and map_sel.get("a") == a
	var edge: Color = Pix.GOLD if was or sel else (Color.WHITE if open_ else (Pix.RED if boss else Pix.LINE))
	var fill := Color("3a2f1e") if was or sel else Color("241d33")
	var b := Button.new()
	b.size = Vector2(side, side)
	b.position = _spot_on({"c": n.c, "r": r}) - b.size / 2
	for look_ in ["normal", "disabled"]:
		b.add_theme_stylebox_override(look_, Pix.box(fill, edge, 4 if sel else (3 if open_ else 2), 6))
	b.add_theme_stylebox_override("hover", Pix.box(Color("33293f"), Pix.GOLD, 3, 6))
	b.add_theme_stylebox_override("pressed", Pix.box(Color("3a2f1e"), Pix.GOLD, 3, 6))
	b.disabled = look
	if look:
		b.focus_mode = Control.FOCUS_NONE
	if not (was or open_ or boss or sel):
		b.modulate.a = 0.72
	b.tooltip_text = _stop_name(n, a)
	chart.add_child(b)
	var pic := Opt.picture(g.pix.unit_of(g.R.place(S.run, a * 2 + 1).boss) if boss else g.pix.icon(STOPK[n.k][1], STOPK[n.k][2]), int(side) - (12 if boss else 26))
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.position = (b.size - pic.custom_minimum_size) / 2
	pic.size = pic.custom_minimum_size
	b.add_child(pic)
	if n.has("d") and n.d.twist:
		var t := Label.new()
		t.text = "◆"
		t.position = Vector2(side - 13, -13)
		t.add_theme_color_override("font_color", Pix.VIOLET)
		t.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(t)
	if not look:
		b.pressed.connect(_guard(func():
			g.sound.play("tap")
			map_sel = {"a": a, "r": r, "i": i}
			refresh()), CONNECT_DEFERRED)


func _stop_name(n: Dictionary, a: int) -> String:
	if n.k == "boss":
		return g.R.STATS[g.R.place(g.S.run, a * 2 + 1).boss].name
	return g.R.TWISTS[n.d.twist].name if n.has("d") and n.d.twist else STOPK[n.k][0]


func _legend() -> void:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 16)
	_page.add_child(f)
	for k in ["fight", "elite", "camp", "event", "rescue"]:
		f.add_child(Opt.picture(g.pix.icon(STOPK[k][1], STOPK[k][2]), 18))
		var l := Label.new()
		l.text = STOPK[k][0]
		f.add_child(l)
	var t := Label.new()
	t.text = "◆ Twist"
	t.add_theme_color_override("font_color", Pix.VIOLET)
	f.add_child(t)


## what the chosen stop holds
func _about(p: Dictionary, to: Control) -> void:
	var S = g.S
	var R: Rules = g.R
	var n: Dictionary = R.stop_at(S.run, p)
	var text := ""
	match n.k:
		"camp":
			text = "Heal the squad, or train and upgrade two cards. No fight."
		"event":
			text = "You will not know until you get there. No fight."
		"rescue":
			text = "Keep a prisoner alive for %d rounds for a relic as well as the usual prize." % Rules.RESCUE
		"elite":
			text = "One more big enemy, and it is %s: %s Beat it for a relic and two card prizes." % [Words.b(R.ELITES[n.d.affix].name), R.ELITES[n.d.affix].text]
		"boss":
			text = R.BOSSTIP[R.place(S.run, p.a * 2 + 1).boss]
		_:
			text = g.words.twist_note(n.d.twist) if n.d.twist else "An ordinary fight, for a card, an upgrade or a rest."
	_h_in(_stop_name(n, p.a), to)
	_p(text, to)
	if not n.has("d"):
		return
	var tx: Dictionary = S.run.get("next", {})
	if tx.get("elite", false):
		_p(Words.gold("From your last stop:") + " an elite joins your next fight.", to)
	if tx.get("weak", false):
		_p(Words.gold("From your last stop:") + " the enemies in your next fight start with a quarter less HP.", to)
	var faces := HFlowContainer.new()
	to.add_child(faces)
	for t in R.door_foes(S.run, p.a * 2 + (1 if n.k == "boss" else 0), n.d):
		var f := Opt.picture(g.pix.unit_of(t), 48)
		f.tooltip_text = R.STATS[t].name
		faces.add_child(f)


func _h_in(text: String, to: Control) -> void:
	_h(text, 22, Pix.GOLD)
	_page.get_child(-1).reparent(to)


func _map() -> void:
	var S = g.S
	var R: Rules = g.R
	var a: int = S.doors[0].stop.a
	_h(R.place(S.run, a * 2).act)
	_news()
	_p("Act %d of 3. Pick a stop with a white border. You can read the others too." % (a + 1))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 24)
	_page.add_child(h)
	_chart(h)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 10)
	h.add_child(side)
	var way := -1
	for i in S.doors.size():
		if S.doors[i].stop == map_sel:
			way = i
	if map_sel.is_empty():
		_p("Where to?", side)
	else:
		_about(map_sel, side)
		if way < 0:
			_p(Words.dim("You cannot go there from here."), side)
	_legend()
	_squad()
	var go := _pinned("Go", func():
		map_sel = {}
		var n := R.enter(S, way)
		if is_same(n, S):
			_next("door")
		else:
			g.sound.play("door")
			g.begin(n))
	go.disabled = way < 0


## the map to look at from other screens
func _peek() -> void:
	if g.on_map() and not g.S.run.practice and _fold("map", "Map of this act"):
		_chart(_page, true)
		_legend()


func _doors() -> void:
	var S = g.S
	var R: Rules = g.R
	var N := R.place(S.run, S.floor + 1)
	_h("Choose a door")
	_news()
	_p("Floor %d of %d: %s.%s" % [S.floor + 2, g.deep(S.floor + 1), N.name, " The boss is the %s." % R.STATS[N.boss].name.trim_prefix("The ") if N.boss else ""])
	_squad()
	for i in S.doors.size():
		var d = S.doors[i]
		var name_ := "Plain room"
		var text := "The boss and its guards." if N.boss else "An ordinary fight."
		var tint := Pix.LINE
		if d.event:
			name_ = R.EVENTS[d.event].name
			text = "Something to decide before the fight."
			tint = Pix.VIOLET
		elif d.twist:
			name_ = R.TWISTS[d.twist].name
			text = g.words.twist_note(d.twist)
			tint = Pix.VIOLET
		elif d.rescue:
			name_ = "Rescue"
			text = "Keep a prisoner alive for %d rounds. Save it for a relic as well as the usual prize." % Rules.RESCUE
			tint = Pix.OK
		elif d.elite:
			name_ = "Elite room"
			text = "One more big enemy" + (", and it is %s: %s" % [Words.b(R.ELITES[d.affix].name), R.ELITES[d.affix].text] if d.affix else ".") + " Beat it for a relic and two card prizes instead of one. Winning the room heals twice as much."
			tint = Pix.RED
		var o := _add(Opt.make(null, name_, text, true, false, tint), func():
			var n := R.enter(S, i)
			if is_same(n, S):
				_next("door")
			else:
				g.sound.play("door")
				g.begin(n))
		var faces := HBoxContainer.new()
		faces.mouse_filter = MOUSE_FILTER_IGNORE
		o.get_child(0).add_child(faces)
		for t in R.door_foes(S.run, S.floor + 1, d):
			faces.add_child(Opt.picture(g.pix.unit_of(t), 40))


func _paths() -> void:
	var S = g.S
	var R: Rules = g.R
	var slots := range(S.run.squad.size()).filter(func(i): return S.run.squad[i].spec == "")
	var left := slots.filter(func(i): return not paths.has(i))
	var i: int = turn_of if turn_of >= 0 else (left[0] if left.size() else -1)
	var pic := func(j: int): return g.pix.unit("%s_%s" % [S.run.squad[j].t, paths[j]] if paths.has(j) else S.run.squad[j].t)
	var change := func(j: int):
		g.sound.play("tap")
		turn_of = j
		refresh()
	if i < 0:
		_h("Your new squad")
		_news()
		_p("Happy with these? Click one to change it.")
		for j in slots:
			var p = R.SPECS[S.run.squad[j].t][paths[j]]
			_add(Opt.make(pic.call(j), p.title, "%s. %s" % [R.STATS[S.run.squad[j].t].name, p.text[0]]), change.bind(j))
		_pinned("Take these paths", func():
			g.S = R.take(S, 0, range(S.run.squad.size()).map(func(j): return paths.get(j)))
			paths = {}
			_next("win"))
		return
	var m = S.run.squad[i]
	_h("Level 2: %s%s" % [R.STATS[m.t].name, "" if m.hp > 0 else " (fallen)"])
	_news()
	_p("Pick a path. It lasts the whole run, and steers this unit's card prizes. " + ("%d units to go." % left.size() if left.size() > 1 else ("Last one." if left.size() else "")))
	var who := HBoxContainer.new()
	_page.add_child(who)
	for j in slots:
		var b := _btn("", change.bind(j), false, who)
		b.icon = pic.call(j)
		b.expand_icon = true
		b.custom_minimum_size = Vector2(64, 64)
		if j == i:
			b.add_theme_stylebox_override("normal", Pix.box(Color("3a2f1e"), Pix.GOLD))
	var n := _grid(2)
	for k in R.SPECS[m.t]:
		var p = R.SPECS[m.t][k]
		var c = R.CARDS[p.card]
		_add(Opt.make(g.pix.unit("%s_%s" % [m.t, k]), p.title, "%s\n\n%s (costs %d)\n%s" % [p.text[0], Words.gold("New card: " + c.name), c.cost, c.text], true, paths.get(i) == k, Pix.LINE, 96), func():
			g.sound.play("lift")
			paths[i] = k
			turn_of = -1
			refresh(), n)


func _mastery() -> void:
	var S = g.S
	_h("Level 3: mastery")
	_news()
	_p("%s Every path in your squad grows stronger." % S.why)
	for m in S.run.squad:
		if m.spec:
			_page.add_child(Opt.make(g.pix.face(m), g.R.title_of(m), g.R.spec_of(m).text[1], false))
	_pinned("Continue", func():
		g.S = g.R.take(S, 0)
		_next("win"))


func _gifts() -> void:
	var S = g.S
	var R: Rules = g.R
	_h("Something offers", 28, Color("d0a4ff"))
	_p("In the space between, a voice that is not a voice. One of you may take a gift. It lasts the rest of the run, and so does its price.")
	_squad()
	for i in S.offers.size():
		var o = S.offers[i]
		var row: Opt
		if o.has("refuse"):
			row = Opt.make(null, "Refuse", "Take nothing, and pay nothing.")
		else:
			var m = S.run.squad[o.slot]
			row = Opt.make(g.pix.face(m), R.GIFTS[o.gift].name, "For the %s. %s" % [R.title_of(m), R.GIFTS[o.gift].text], true, false, Pix.VIOLET)
		_add(row, func():
			g.S = R.take(S, i)
			_next("prize"))


func _prizes() -> void:
	var S = g.S
	var R: Rules = g.R
	_h("%s cleared" % g.here().foes)
	_news()
	var cap = R.captive(S)
	_p("%s %s%s" % [S.why, "Everyone still standing healed up to %d HP." % S.healed if S.healed else "Nobody heals after this room.",
		"" if cap == null else (" The prisoner is safe." if cap.hp > 0 else " The prisoner did not make it.")])
	_squad()
	if S.offers.is_empty():
		return
	_h3("Someone wants to join you" if S.offers[0].has("recruit") else ("Choose a relic" if S.offers[0].has("relic") else ("Take two" if S.picks > 1 else "Take one")))
	if S.queue.size():
		_p(("%d more prizes come" % S.queue.size() if S.queue.size() > 1 else "Another prize comes") + " after this.")
	if S.offers.any(func(o): return o.has("recruit")):
		_p("Anyone who fell comes back with half their HP.")
	for i in S.offers.size():
		var o = S.offers[i]
		var m = S.run.squad[o.slot] if o.has("slot") else null
		var down := " It has fallen, so it needs a Rest first." if m != null and m.hp <= 0 else ""
		var row: Opt
		if o.has("card"):
			var c = R.CARDS[o.card]
			var path := R.build_of(m.t, o.card)
			row = Opt.make(g.pix.face(m), "New card: " + c.name, "For the %s%s. Costs %d. %s%s" % [R.STATS[m.t].name, ", %s path" % R.SPECS[m.t][path].title if path else "", c.cost, c.text, down])
		elif o.has("up"):
			var a = R.CARDS[o.up]
			var b = R.CARDS[o.up + "+"]
			row = Opt.make(g.pix.face(m), "Upgrade: " + b.name, "For the %s. Costs %d%s. %s%s" % [R.STATS[m.t].name, b.cost, " instead of %d" % a.cost if a.cost != b.cost else "", b.text, down])
		elif o.has("relic"):
			row = Opt.make("◆", R.RELICS[o.relic].name, R.RELICS[o.relic].text)
		elif o.has("recruit"):
			var u = R.STATS[o.recruit]
			var cards := []
			for c in R.DECKS[o.recruit]:
				if not cards.has(R.CARDS[c].name):
					cards.append(R.CARDS[c].name)
			row = Opt.make(g.pix.unit(o.recruit), "Recruit the " + u.name, "%d HP, attack %d, move %d. %s Cards: %s." % [u.hp, u.atk, u.move, u.trait, ", ".join(cards)], true, false, Pix.LINE, 64)
		else:
			row = Opt.make("+", "Rest", "Heal everyone fully." + (" The fallen come back with half their HP." if S.run.squad.any(func(q): return q.hp <= 0) else ""), true, false, Color("2f7a45"))
		_add(row, func():
			_news_told = true
			if o.has("card"):
				swap = i
				_scroll.scroll_vertical = 0
				g.sound.play("lift")
				refresh()
			else:
				_take(i))


func _take(i: int, out = null) -> void:
	var was: bool = g.S.cleared and not g.S.crossed and g.S.doors != null
	g.S = g.R.take(g.S, i, out)
	swap = -1
	_next("rift" if not was and g.S.cleared and not g.S.crossed and g.S.doors != null else "prize")


## a new card: which old one does it replace?
func _replace() -> void:
	var S = g.S
	var R: Rules = g.R
	var o = S.offers[swap]
	var m = S.run.squad[o.slot]
	var c = R.CARDS[o.card]
	_h(c.name)
	_p("%s Costs %d." % [c.text, c.cost])
	_h3("Which %s card should it replace?" % R.STATS[m.t].name)
	var n := _grid(2)
	var had := []
	for id in m.deck:
		if had.has(id):
			continue
		had.append(id)
		var many: int = m.deck.count(id)
		var q = R.CARDS[id]
		_add(Opt.make(str(q.cost), q.name + (" ×%d" % many if many > 1 else ""), q.text, true, false, Pix.CARD.eco if q.eco else Pix.CARD[q.kind]), _take.bind(swap, id), n)
	_add(Opt.make("+", "Keep them all", "Adds the new card without removing one. A bigger deck means you see each card less often.", true, false, Color("2f7a45")), _take.bind(swap), n)
	_pinned("Back", func():
		swap = -1
		g.sound.play("back")
		refresh(), false)


func _defeat() -> void:
	var S = g.S
	var R: Rules = g.R
	_h("Defeat", 32, Pix.RED)
	if S.floor > Rules.LAST:
		_p("The void keeps floor %d, but your win still counts." % (S.floor + 1))
	else:
		_p("You reached %s%s, and fell in round %d." % ["act %d, %s" % [S.floor / 2 + 1, g.spot()] if g.on_map() else g.spot(), " on step %d" % S.run.step if S.run.step else "", S.round])
	_news()
	_h3("How it ended")
	var n := _grid(2)
	for m in S.run.squad:
		var how := "Was already down when this fight began."
		for f in S.fell:
			if f[0] == m.t:
				how = "Felled by %s%s." % [g.words.who(f[1]), " in round %d" % f[2] if f[2] else ""]
				break
		n.add_child(Opt.make(g.pix.face(m), R.title_of(m), how, false))
	var toll := Rules.sort_by(S.toll.keys(), func(k): return [-S.toll[k]])
	var tip: String = g.words.advice(toll[0] if toll.size() else (S.fell[-1][1] if S.fell.size() else ""))
	if S.round > R.calm(S):
		tip += "\n%s from round %d every enemy hits 1 harder each round. This fight had reached +%d." % [Words.b("And be quicker:"), R.calm(S) + 1, R.rage(S)]
	_page.add_child(Opt.make(null, "", Words.gold("Next time") + " " + tip, false, false, Pix.GOLD))
	if toll.size() > 1:
		_h3("Where the damage came from")
		for k in toll.slice(0, 4):
			var h := HBoxContainer.new()
			_page.add_child(h)
			var l := Label.new()
			l.text = g.words.who(k).trim_prefix("the ").capitalize()
			l.custom_minimum_size.x = 220
			h.add_child(l)
			var bar := ColorRect.new()
			bar.color = Pix.RED
			bar.custom_minimum_size = Vector2(600.0 * S.toll[k] / S.toll[toll[0]], 14)
			bar.size_flags_vertical = SIZE_SHRINK_CENTER
			h.add_child(bar)
			var v := Label.new()
			v.text = str(S.toll[k])
			h.add_child(v)
	var near: Array = R.GOALS.filter(func(q):
		var a: Array = R.goal_at(g.store.d.file, q)
		return a[0] < a[1])
	near = Rules.sort_by(near, func(q):
		var a: Array = R.goal_at(g.store.d.file, q)
		return [-float(a[0]) / a[1]])
	if near.size():
		_h3("Closest unlocks")
		for q in near.slice(0, 3):
			_goal_row(q, _page)
	_pinned("Same squad", func():
		g.sound.play("door")
		var t: Array = S.run.squad.slice(0, 3).map(func(m): return m.t)
		g.store.d.team = t
		g.begin(R.new_run(S.run.step, t, [], g.pool())))
	_pinned("New squad", func():
		g.sound.play("tap")
		g.start(), false)


func _lesson() -> void:
	var S = g.S
	var i: int = S.lesson
	var L = Lessons.LIST[i]
	var last: bool = i == Lessons.LIST.size() - 1
	var leave := true
	if S.get("end", "") == "miss":
		_h("Not quite")
		_p(L.miss)
		_pinned("Try again", g.teach.bind(i))
	elif S.get("end", "") and last:
		_h("You are ready")
		_p(L.done)
		_h3("The rest, in short")
		_p("• Click any enemy to see what it does and who it is after.\n• Every act ends at a boss. Beating it makes your squad stronger.\n• Between fights you pick prizes and doors, and what they do is always written on them.\n• Losing is normal. You keep what you unlock.")
		_p("The Paladin, Archer and Mage are a good first squad.")
		_pinned("Done", g.quit_lessons)
		leave = false
	elif S.get("end", ""):
		_h("Got it")
		_p(L.done)
		_pinned("Next: " + Lessons.LIST[i + 1].t, g.teach.bind(i + 1))
	else:
		_h3("Lesson %d of %d" % [i + 1, Lessons.LIST.size()])
		_h(L.t)
		_p(L.p)
		_pinned("Try it", func():
			g.sound.play("turn")
			S.intro = false
			g._rev += 1
			g.refresh())
	if leave:
		_pinned("Leave the lessons", g.quit_lessons, false)


# ---- the menu ----
func toggle_menu() -> void:
	_menu.visible = not _menu.visible
	_sure_new = false
	if _menu.visible:
		_draw_menu("settings")


func _unhandled_key_input(e: InputEvent) -> void:
	if _menu.visible and e.is_action_pressed("ui_cancel"):
		_menu.visible = false
		get_viewport().set_input_as_handled()


func _draw_menu(tab: String) -> void:
	_clear(_menu)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.7)
	shade.size = Game.VIEW
	_menu.add_child(shade)
	var panel := PanelContainer.new()
	panel.position = Vector2(200, 40)
	panel.size = Vector2(880, 720)
	panel.add_theme_stylebox_override("panel", Pix.box(Pix.BG, Pix.LINE, 2, 16))
	_menu.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	for q in [["settings", "Settings"], ["decks", "Relics and decks"], ["help", "How to play"]]:
		if q[0] == "decks" and (g.S.get("choose", false) or g.S.lesson != null):
			continue
		var b := _btn(q[1], _draw_menu.bind(q[0]), false, top)
		if q[0] == tab:
			b.add_theme_stylebox_override("normal", Pix.box(Color("3a2f1e"), Pix.GOLD))
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(gap)
	_btn("Close", toggle_menu, false, top)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	sc.add_child(body)
	match tab:
		"settings":
			_settings(body)
		"decks":
			_decks(body)
		"help":
			_p(FileAccess.get_file_as_string("res://data/help.txt"), body)


func _settings(to: Control) -> void:
	var d: Dictionary = g.store.d
	var speed := HBoxContainer.new()
	_p(Words.b("Enemy turn speed"), to)
	to.add_child(speed)
	for i in 3:
		var b := _btn(["Slow", "Normal", "Fast"][i], func():
			d.speed = i
			g.store.save()
			_draw_menu("settings"), false, speed)
		b.custom_minimum_size.x = 110
		if d.speed == i:
			b.add_theme_stylebox_override("normal", Pix.box(Color("3a2f1e"), Pix.GOLD))
	_p(Words.b("Volume"), to)
	var s := HSlider.new()
	s.step = 5
	s.value = d.vol
	s.custom_minimum_size.y = 28
	to.add_child(s)
	s.value_changed.connect(func(x):
		d.vol = int(x)
		g._apply_settings()
		g.sound.ambient(g.act() if g.fighting() else -1)
		g.sound.play("tap"))
	s.drag_ended.connect(func(_c): g.store.save())
	_add(Opt.make(null, "Recorded sounds: %s" % ("on" if d.real else "off"), "Steel, footsteps, cards, doors and traps are recordings by Kenney (kenney.nl, CC0). Off brings back the generated ones.", true, d.real), func():
		d.real = not d.real
		g._apply_settings()
		g.store.save()
		g.sound.play("a_paladin")
		_draw_menu("settings"), to)
	for q in [["pat", "Danger patterns", "Stripes where a hit lands and dots where you can go, so nothing depends on red and blue alone."],
		["ask", "Always ask before walking up", "Every attack that makes a hero walk up first asks before it moves. When off, it only asks if the walk puts someone in more danger."],
		["shake", "Screen shake", "The board jolts on big hits."],
		["quick", "Quick cards", "Cards that only affect the unit itself play at once, after you have played each one twice."],
		["drift", "Marks travel with a shove", "An experiment. Pushing or pulling an enemy moves its marked tiles along with it, so you can aim its attack at its friends. Shoving no longer makes it miss."]]:
		_add(Opt.make(null, "%s: %s" % [q[1], "on" if d[q[0]] else "off"], q[2], true, d[q[0]]), func():
			d[q[0]] = not d[q[0]]
			if q[0] == "drift":
				g.S.drift = d.drift
				g.S.run.drift = d.drift
				g._changed()
			g.store.save()
			g.sound.play("tap")
			_draw_menu("settings")
			g.refresh(), to)
	if g.can_call():
		_add(Opt.make(null, "Test: call the Choir", "Brings the rare visitor into this fight at the end of the turn." if not g.S.get("choose", false) and not g.S.winner else "Starts a practice fight with your chosen squad. It is not recorded."), func():
			_menu.visible = false
			g.call_choir(), to)
	if not g.S.get("choose", false) and g.S.lesson == null:
		_btn("Click again to give up this run" if _sure_new else "New run", func():
			if not _sure_new:
				_sure_new = true
				_draw_menu("settings")
				return
			_menu.visible = false
			g.start(), false, to)


func _decks(to: Control) -> void:
	var R: Rules = g.R
	if g.S.run.relics.size():
		_p(g.words.relics(), to)
	for m in g.S.run.squad:
		var t: String = Words.gold(R.title_of(m)) + ("\n" + R.spec_of(m).text[m.lvl - 2] if m.spec else "")
		var had := []
		for id in m.deck:
			if had.has(id):
				continue
			had.append(id)
			var c = R.CARDS[id]
			t += "\n%s ×%d (%d)  %s" % [Words.b(c.name), m.deck.count(id), c.cost, Words.dim(c.text)]
		to.add_child(Opt.make(g.pix.face(m), "", t, false))

class_name Game
extends Control
## Runs the game: whose turn it is, what is selected, what a tap does, and how the enemy turn plays out.
## Rules decides what happens, Board draws it, Screens shows everything between fights.

const VIEW := Vector2(1280, 800)

static var save_path := Store.PATH ## tests point this somewhere else

var R := Rules.new()
var pix := Pix.new()
var store: Store
var sound := Sound.new()
var words: Words
var lessons: Lessons
var screens: Screens

var S := {} ## the fight on screen
var sel := 0 ## the selected hero's id
var card := -1 ## the card in hand being aimed, or -1
var look = null ## {id} for a unit or {k} for a kind of tile being read about
var note := "" ## a message that replaces the usual one until the next tap
var busy := false ## true while something is being played out
var undo := []
var back = null ## the start of this turn
var gen := 0 ## goes up whenever a different fight is put on screen, so old animations stop
var stash = null ## the run set aside while the lessons are played
var shown := {} ## enemy id -> what the held card would do to it

var _rev := 0 ## goes up whenever S changes, so forecasts can be remembered
var _walks := {"rev": -1, "quick": {}, "full": {}}
var _doom := {"key": "", "todo": [], "set": [], "inc": {}}
var _drag := {}
var _mouse := Vector2.ZERO
var _drag_over := Vector2i(-1, -1)
var _walk = null
var _blow = null
var _sure := ""
var _sworn := ""

var root := Control.new()
var board := Board.new()
var _title := Label.new()
var _stat := RichTextLabel.new()
var _fight := Control.new()
var _heroes := VBoxContainer.new()
var _msg := RichTextLabel.new()
var _hand := HBoxContainer.new()
var _points := Label.new()
var _undo_button := Button.new()
var _end_button := Button.new()
var _leave_button := Button.new()
var _sound_button := Button.new()
var _ghost := Panel.new()
var _hush := ColorRect.new()
var _enter := Control.new()


func _ready() -> void:
	store = Store.new(save_path)
	words = Words.new(self)
	lessons = Lessons.new(self)
	add_child(sound)
	sound.setup(pix.ui)
	_apply_settings()
	theme = _make_theme()
	set_anchors_preset(PRESET_FULL_RECT)
	_build()
	resized.connect(_center)
	_center()
	if store.d.file == null:
		store.d.file = R.fresh_file()
	if store.good_run(store.d.run):
		S = store.d.run
		back = store.d.back
		S.run.pool = pool()
		R.load_state(S)
		bank()
		refresh()
	else:
		start()


func _apply_settings() -> void:
	sound.on = store.d.sound
	sound.volume = pow(store.d.vol / 100.0, 1.5)
	sound.recorded = store.d.real


func _center() -> void:
	root.position = ((size - VIEW) / 2).max(Vector2.ZERO).floor()


# ---- building the screen, once ----
static func bold(amount := 0.8) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = amount
	return f


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	for c in ["Label", "Button", "CheckButton"]:
		t.set_color("font_color", c, Pix.INK)
	t.set_font("font", "Button", bold(0.5))
	for q in [["normal", Pix.PANEL, Pix.LINE], ["hover", Color("33293f"), Pix.GOLD], ["pressed", Color("3a2f1e"), Pix.GOLD], ["disabled", Color("1a1522"), Color("2e2740")]]:
		t.set_stylebox(q[0], "Button", Pix.box(q[1], q[2]))
	var focus := Pix.box(Color.TRANSPARENT, Color.WHITE)
	focus.draw_center = false
	t.set_stylebox("focus", "Button", focus)
	t.set_color("font_disabled_color", "Button", Color("6d647c"))
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_font("bold_font", "RichTextLabel", bold())
	t.set_color("default_color", "RichTextLabel", Pix.INK)
	for s in ["normal_font_size", "bold_font_size"]:
		t.set_font_size(s, "RichTextLabel", 16)
	return t


## a button in the colour of the one thing to do next
static func main_button(b: Button) -> Button:
	b.add_theme_stylebox_override("normal", Pix.box(Color("c8561f"), Color("ffb27a")))
	b.add_theme_stylebox_override("hover", Pix.box(Color("e56a2c"), Color.WHITE))
	b.add_theme_stylebox_override("pressed", Pix.box(Color("9c3f12"), Color.WHITE))
	b.add_theme_color_override("font_color", Color.WHITE)
	return b


func _button(b: Button, text: String, r: Rect2, parent: Control, cb: Callable) -> void:
	b.text = text
	b.position = r.position
	b.size = r.size
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	b.pressed.connect(cb)


func _build() -> void:
	add_child(root)
	root.size = VIEW
	_title.text = "Ember Squad"
	_title.add_theme_font_override("font", bold(1.0))
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_color", Pix.EMBER)
	_title.position = Vector2(24, 0)
	root.add_child(_title)
	_stat.bbcode_enabled = true
	_stat.scroll_active = false
	_stat.position = Vector2(212, 8)
	_stat.size = Vector2(700, 28)
	_stat.mouse_filter = MOUSE_FILTER_IGNORE
	root.add_child(_stat)
	_button(_leave_button, "Leave the lessons", Rect2(900, 6, 150, 36), root, quit_lessons)
	_button(_sound_button, "", Rect2(1062, 6, 104, 36), root, func():
		store.d.sound = not store.d.sound
		store.save()
		_apply_settings()
		refresh())
	_button(Button.new(), "Menu", Rect2(1174, 6, 82, 36), root, func():
		if not busy and _drag.is_empty():
			sound.play("tap")
			screens.toggle_menu())

	_fight.size = VIEW
	_fight.mouse_filter = MOUSE_FILTER_IGNORE
	root.add_child(_fight)
	board.g = self
	board.position = Vector2(26, 62)
	board.tapped.connect(tap)
	board.hero_dragged.connect(func(id): _start_drag({"hero": id}))
	_fight.add_child(board)
	_heroes.position = Vector2(734, 50)
	_heroes.size = Vector2(522, 0)
	_heroes.add_theme_constant_override("separation", 6)
	_fight.add_child(_heroes)
	_msg.bbcode_enabled = true
	_msg.add_theme_stylebox_override("normal", Pix.box(Pix.PANEL, Pix.LINE, 2, 10))
	_fight.add_child(_msg)
	_hand.position = Vector2(26, 602)
	_hand.size = Vector2(890, 190)
	_hand.add_theme_constant_override("separation", 7)
	_fight.add_child(_hand)
	_points.position = Vector2(1066, 604)
	_points.size = Vector2(190, 26)
	_points.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_points.add_theme_color_override("font_color", Pix.GOLD)
	_points.add_theme_font_override("font", bold())
	_fight.add_child(_points)
	_button(_undo_button, "Undo move", Rect2(1066, 636, 190, 44), _fight, take_back)
	_button(main_button(_end_button), "End turn", Rect2(1066, 690, 190, 98), _fight, end_turn)
	_end_button.add_theme_font_size_override("font_size", 24)

	screens = Screens.new()
	screens.setup(self)
	root.add_child(screens)

	_enter.size = Board.SIZE
	_enter.texture_filter = TEXTURE_FILTER_NEAREST
	_hush.texture_filter = TEXTURE_FILTER_NEAREST
	_enter.mouse_filter = MOUSE_FILTER_IGNORE
	board.add_child(_enter)
	_hush.color = Color("05030a")
	_hush.position = Vector2(-5, -32)
	_hush.size = Board.SIZE + Vector2(10, 37)
	_hush.visible = false
	_hush.draw.connect(_draw_eyes)
	board.add_child(_hush)
	_ghost.mouse_filter = MOUSE_FILTER_IGNORE
	_ghost.visible = false
	_ghost.draw.connect(_draw_ghost)
	_ghost.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	root.add_child(_ghost)


# ---- small questions ----
func act() -> int:
	return here().art


func here() -> Dictionary:
	return R.place(S.run, S.floor)


## how many floors this run is known to have
func deep(f: int) -> int:
	return Rules.END + 1 if f > Rules.LAST else Rules.LAST + 1


## is this fight a stop on an act's map? Not in the void, a practice fight, or a run from before the map
func on_map() -> bool:
	return S.floor <= Rules.LAST and R.has_map(S.run)


func spot() -> String:
	return "stop %d of %d" % [S.run.at.r + 1, Rules.STOPS] if on_map() else "floor %d of %d" % [S.floor + 1, deep(S.floor)]


func pool() -> Array:
	return R.earned(store.d.file)


## is this hero open to you yet?
func may(t: String) -> bool:
	return R.DECKS.has(t) and (not R.LOCKED.has(t) or pool().has(t))


func in_lesson() -> bool:
	return S.lesson != null


func hid(u: Dictionary) -> bool:
	return u.f == "rats" and not R.seen(S, u)


func hand() -> Array:
	var h = S.units[sel].hand
	return h if h != null else []


func held() -> String:
	return hand()[card]


## "atk", "ally" or "tile" while a card is being aimed, else ""
func kind() -> String:
	return R.CARDS[held()].kind if card >= 0 and card < hand().size() else ""


func can(u: Dictionary) -> bool:
	return R.busy_left(u, S)


func selfish(id: String) -> bool:
	return R.CARDS[id].kind == "ally" and R.CARDS[id].aid == 0


func fighting() -> bool:
	return not screens.wanted()


# ---- drawing what is true now ----
func refresh() -> void:
	R.load_state(S)
	var fight := fighting()
	_fight.visible = fight
	screens.refresh()
	_stat.text = _status()
	_leave_button.visible = in_lesson() and fight
	_sound_button.text = "Sound on" if store.d.sound else "Sound off"
	sound.ambient(act() if fight and not S.winner else -1)
	if not fight:
		return
	var me = S.units[sel] if sel < S.units.size() else null
	if me == null or me.hp <= 0 or not R.hero(me):
		var c := R.crew(S)
		if c.size():
			sel = c[0].id
			card = -1
		me = S.units[sel]
	if card >= hand().size():
		card = -1
	var inc := {} if S.winner else R.incoming(S)
	board.view = _look_at_board(me, inc)
	_show_heroes(inc)
	_show_hand(me)
	_msg.text = _message(me)
	var redo := undo.is_empty() and _can_reset()
	_undo_button.text = "Reset turn" if redo else "Undo move"
	_undo_button.disabled = busy or S.winner != "" or not (undo.size() or redo)
	_end_button.disabled = busy or S.winner != ""
	_end_button.text = "End turn ✓" if not busy and not S.winner and not R.crew(S).any(can) else "End turn"
	_points.text = "" if S.winner or busy or me.hp <= 0 else "%s %d point%s" % ["◆".repeat(mini(me.ap, 6)), me.ap, "" if me.ap == 1 else "s"]


func _status() -> String:
	if in_lesson():
		return "Lesson %s of %d" % [Words.gold(S.lesson + 1), Lessons.LIST.size()]
	if S.get("choose") or S.start:
		return ""
	var o := "Act %s/3 · Stop %s/%d" % [Words.gold(S.floor / 2 + 1), Words.gold(S.run.at.r + 1), Rules.STOPS] if on_map() else "Floor %s/%d" % [Words.gold(S.floor + 1), deep(S.floor)]
	o += " · Round %s · " % Words.gold(S.round)
	var more := R.coming(S).size()
	o += Words.gold("Cleared") if S.winner == "you" else "Foes " + Words.gold(str(R.alive(S, "rats").size()) + ("+%d" % more if more else ""))
	var c = R.captive(S)
	if not S.winner and c != null and c.hp > 0:
		o += " · Hold out %s more" % Words.gold(Rules.RESCUE - S.round + 1)
	if R.rage(S) and S.winner != "you":
		o += " · " + Words.red("Enraged +%d" % R.rage(S))
	elif S.round >= R.calm(S) - 1 and not S.winner:
		o += " · Enrages in %s" % Words.gold(R.calm(S) + 1 - S.round)
	if S.winner:
		return o
	var ch = R.choir(S)
	if ch != null:
		var left: int = ch.until - S.round
		o += " · " + Words.red("Choir: %d head%s, %s" % [R.heads(ch), "s" if R.heads(ch) > 1 else "", "%d rounds left" % (left + 1) if left else "last round"])
	elif S.stalk == S.round:
		o += " · " + Words.red("The torches gutter")
	elif S.twist:
		o += " · " + Words.violet(R.TWISTS[S.twist].name)
	return o


## tiles about to be hit, from every enemy you can see that marks tiles
func _hot() -> Array:
	var out := []
	for e in R.alive(S, "rats"):
		if not hid(e) and e.prey == null and R.threatens(e, S):
			for t in R.mark_tiles(e):
				if not out.has(Vector2i(t.x, t.y)):
					out.append(Vector2i(t.x, t.y))
	return out


func _look_at_board(me: Dictionary, inc: Dictionary) -> Dictionary:
	var W := Rules.W
	var k := kind()
	var free_: bool = not busy and not S.winner
	var id := held() if k else ""
	var c = R.CARDS[id] if k else null
	var all := R.alive(S, "rats")
	var rats := all.filter(func(u): return not hid(u))
	var hot := _hot()
	var v := {"act": act(), "dark": R.dark(S), "hot": hot, "moves": [], "lay": [], "vias": [], "doom": [], "hits": [], "focus": [], "unlit": [],
		"rot": S.rot if S.rot != null else [], "creep": S.creep if not S.winner else [], "soak": S.soak, "rocks": S.rocks, "fire": S.fire, "traps": S.traps,
		"bones": [], "links": [], "lines": [], "sel": [], "aim": [], "ally": [], "far": [], "spent": [], "idle": [], "threats": [], "guilty": [],
		"hidden": S.units.filter(hid).map(func(u): return u.id), "tags": {}, "cuts": {}, "stars": [], "icons": {}, "arrows": {}, "pips": {}, "walk": _walk}
	var next = R.coming(S)
	v.hole = next.size() > 0 and next[0][0] == S.round + 1 and all.size() < Rules.CROWD and not S.winner
	if free_ and k != "ally" and k != "tile" and me.hp > 0 and R.can_move(S, me):
		v.moves = R.reach(S, me).filter(func(p): return p.x != me.x or p.y != me.y)
	for t in hot:
		var u = R.at(S, t.x, t.y)
		if u != null and inc.has(u.id) and inc[u.id].lose:
			v.hits.append(t)
	if free_ and k == "tile":
		for p in 63:
			if R.can_lay(S, me, p, id):
				v.lay.append(R.cell(p))
	if R.dark(S):
		var mates := R.crew(S)
		for p in 63:
			if not mates.any(func(u): return R.dist(u, R.cell(p)) <= 3):
				v.unlit.append(R.cell(p))
	for g in S.graves:
		v.bones.append([g.x, g.y, false])
	for p in S.bones:
		v.bones.append([p % W, p / W, true])
	for e in rats:
		for o in R.line(S, e):
			if o.id > e.id and not hid(o):
				v.links.append([e.x, e.y, o.x, o.y])

	var order := R.turn_order(S).filter(func(i): return not hid(S.units[i])) if free_ else []
	var wait_ := R.waiting(S).filter(func(i): return not hid(S.units[i])) if free_ else []
	v.threats = R.turn_order(S) + wait_
	# the one enemy being read about: only its attack stands out
	var lk = null
	if k == "" and look != null and look.has("id") and S.units[look.id].f == "rats" and S.units[look.id].hp > 0:
		lk = S.units[look.id]
		if lk.prey == null and R.threatens(lk, S):
			v.focus = R.mark_tiles(lk).map(func(t): return Vector2i(t.x, t.y))
	# what the held card would do to each enemy
	shown = {}
	if free_ and k == "atk":
		for u in rats:
			if R.can_hit(S, me, u, id):
				shown[u.id] = R.preview(S, sel, u.id, id)
			else:
				var a = approach(me, u, id, hot, true)
				if a != null:
					shown[u.id] = a
	var lashed = null
	for i in shown:
		if shown[i].lash and lashed == null:
			lashed = shown[i]
	var cost := {}
	var lasher = null
	if lashed != null:
		for e in rats:
			if R.STATS[e.t].lash:
				lasher = e
		for f in lashed.friends:
			cost[f.id] = f
			v.lines.append({"a": lasher.id, "b": f.id, "color": Pix.RED, "dash": false})
	# red lines: from those that follow a unit rather than a tile, and from whoever else will hurt the selected hero
	for e in rats:
		var to = e.prey if e.prey != null else (e.hunt if R.hunted(S, e) != null else null)
		if to != null and (R.threatens(e, S) or wait_.has(e.id)) and (is_same(lk, e) if lk != null else to == sel):
			v.lines.append({"a": e.id, "b": to, "color": Pix.RED, "dash": true})
	if free_ and k == "" and lk == null and inc.has(sel) and inc[sel].lose:
		for q in inc[sel].by:
			if q.e >= 0 and not hid(S.units[q.e]):
				v.guilty.append(q.e)
				if S.units[q.e].prey == null:
					v.lines.append({"a": q.e, "b": sel, "color": Pix.RED, "dash": false})
	if busy and _blow != null:
		v.guilty.append(_blow.e)
		for i in _blow.to:
			v.lines.append({"a": _blow.e, "b": i, "color": Pix.RED, "dash": false})
	if free_ and c != null and c.turn:
		v.lines = []
		for i in shown:
			if shown[i].onto >= 0:
				v.lines.append({"a": i, "b": shown[i].onto, "color": Pix.GOLD, "dash": false})

	for u in S.units:
		if u.hp <= 0 or hid(u):
			continue
		var p = shown.get(u.id)
		var i = inc.get(u.id)
		var help: bool = free_ and k == "ally" and R.can_help(S, me, u, id)
		var burst: bool = R.STATS[u.t].burst
		if p != null:
			v.aim.append(u.id)
			if p.has("via"):
				v.far.append(u.id)
				v.vias.append(p.via)
			if p.combo:
				v.stars.append(u.id)
		elif help:
			v.ally.append(u.id)
		elif free_ and u.id == sel:
			v.sel.append(u.id)
		if u.f == "you" and R.hero(u) and not can(u):
			v.spent.append(u.id)
		if u.f == "rats" and free_ and p == null and not v.threats.has(u.id):
			v.idle.append(u.id)
		# the tag: what it would lose
		var red := Color("c8231b")
		if p != null:
			var t := "-%d" % p.lose
			if p.dead:
				t = "KO"
			elif p.rises:
				t = "Falls"
			elif not p.lose:
				t = "Taunt" if c.taunt else ("Swap" if c.swap else (("Turn" if p.onto >= 0 else "Cancel") if c.turn else ("Rig" if c.rig else t)))
			v.tags[u.id] = [t + (" !" if p.friends.size() else ""), red]
			v.cuts[u.id] = maxi(0, p.lose)
		elif cost.has(u.id):
			v.tags[u.id] = ["KO" if cost[u.id].dead else "-%d" % cost[u.id].lose, red]
		elif not busy and i != null:
			if i.lose and not burst:
				if k == "" or k == "tile":
					if u.f == "you":
						v.tags[u.id] = ["KO" if i.dead else "-%d" % i.lose, red]
					elif i.dead:
						v.tags[u.id] = ["KO", Color("8a5f10")]
				if k == "":
					v.cuts[u.id] = i.lose
			elif i.parry and k == "" and not S.winner:
				v.tags[u.id] = ["Parry", Color("1d5f8a")]
		# small pictures over it, the most urgent first
		var icons := []
		var ch = R.choir(S)
		if u.f == "you" and not busy and ch != null and R.threatens(ch, S) and is_same(R.hunted(S, ch), u):
			icons.append("eyes")
		if u.f == "you" and R.rooted(S, u):
			icons.append("net")
		if u.turned or u.rigged:
			icons.append("turned")
		if u.expo:
			icons.append("expo")
		if u.acid:
			icons.append("acid")
		if u.dot > 0:
			icons.append("poison" if u.f == "you" and act() == 0 else "burn")
		if u.buff or u.echo:
			icons.append("buff")
		if u.f == "rats" and R.on_rot(S, u):
			icons.append("rot")
		if u.champ or u.elite:
			icons.append("crown")
		v.icons[u.id] = icons
		var d = null if S.winner else R.drag(S, u)
		if d != null:
			v.arrows[u.id] = d
		var tl = R.to_lash(u)
		if lk != null and order.size() > 1 and order.has(u.id):
			v.pips[u.id] = [str(order.find(u.id) + 1), Color("8a1f18")]
		elif u.heat > 0:
			v.pips[u.id] = [str(u.heat), Color("c8561f")]
		elif lasher != null and is_same(lasher, u):
			v.pips[u.id] = ["Strikes back!", Color("c8231b")]
		elif not busy and not S.winner and tl != null:
			v.pips[u.id] = ["↩%d" % tl, Color("5a2a9c")]
	_doom_for(me, v.moves, inc)
	v.doom = _doom.set
	return v


# ---- tiles the selected unit should not walk to, because somebody would fall. Worked out a few at a time ----
func _doom_for(me: Dictionary, moves: Array, inc: Dictionary) -> void:
	if moves.is_empty():
		_doom = {"key": "", "todo": [], "set": [], "inc": {}}
		return
	var key := str([S.floor, me.id, _rev])
	if _doom.key != key:
		_doom = {"key": key, "todo": moves.duplicate(), "set": [], "inc": inc, "id": me.id}


func _process(_dt: float) -> void:
	if busy or not _drag.is_empty() or _doom.todo.is_empty() or S.winner or not _fight.visible:
		return
	var t := Time.get_ticks_msec()
	while _doom.todo.size() and Time.get_ticks_msec() - t < 6:
		var p: Vector2i = _doom.todo.pop_back()
		var o = R.if_moved(S, _doom.id, p.x, p.y)
		if o == null:
			continue
		for u in R.alive(S, "you"):
			if u.t != "thrall" and o.has(u.id) and o[u.id].dead and (u.id == _doom.id or not _doom.inc[u.id].dead):
				_doom.set.append(p)
				break


# ---- the panel beside the board ----
func _show_heroes(inc: Dictionary) -> void:
	for n in _heroes.get_children():
		_heroes.remove_child(n)
		n.queue_free()
	var mates := R.crew(S)
	for u in mates:
		var b := HeroButton.new()
		b.g = self
		b.u = u
		b.risk = inc.get(u.id)
		b.custom_minimum_size = Vector2(522, 58)
		b.disabled = busy
		b.focus_mode = FOCUS_NONE
		b.pressed.connect(func():
			sound.play("tap")
			sel = u.id
			card = -1
			look = null
			note = ""
			_walk = null
			refresh())
		_heroes.add_child(b)
	var top := 50 + mates.size() * 64 + 2
	_msg.position = Vector2(734, top)
	_msg.size = Vector2(522, 594 - top)


func _show_hand(me: Dictionary) -> void:
	var h := hand()
	for n in _hand.get_children():
		_hand.remove_child(n)
		n.queue_free()
	var wide := minf(172, (1030.0 - 7 * h.size()) / maxi(5, h.size()))
	for i in h.size():
		var v := CardView.new()
		v.g = self
		v.me = me
		v.id = h[i]
		v.held = i == card
		v.ready_ = not busy and not S.winner and R.ready(me, h[i])
		v.starred = v.ready_ and R.can_combo(S, me, h[i])
		v.custom_minimum_size = Vector2(wide, 190)
		v.picked.connect(func(): _press(i))
		v.dragged.connect(func(): _start_drag({"card": i}))
		_hand.add_child(v)


func _message(me: Dictionary) -> String:
	if busy:
		return note if note else "The enemy acts."
	if S.winner:
		return S.why
	if note:
		return note
	var k := kind()
	if k:
		return _card_message(me, k)
	if look == null and in_lesson():
		return Words.gold(Lessons.LIST[S.lesson].t + ".") + " " + lessons.say()
	if look != null:
		if look.has("id"):
			var u = S.units[look.id]
			return words.foe(u) if u.f == "rats" else words.facts(u)
		return words.place_text(look.k)
	var o := ""
	var due = R.incoming(S).get(me.id) if me.hp > 0 else null
	if due != null and due.lose:
		o += Words.red("Would fall:" if due.dead else "Would lose %d:" % due.lose) + " " + words.blame(due, S.units) + ".\n"
	o += words.facts(me) + "\n"
	if not can(me):
		var keep := mini(me.ap, R.save_of(me, S))
		o += "Done for this turn." + (" %d point%s over." % [keep, "s carry" if keep > 1 else " carries"] if me.ap else "")
	elif not me.moved and R.rooted(S, me):
		o += Words.b("Netted.") + " No free move until the Snarer is dead, stunned or out of range."
	elif me.moved:
		o += "Moved. It can still play cards."
	else:
		o += "Click a blue tile to move, or a card to play." if hand().any(func(id): return R.ready(me, id)) else "It can still move."
	if board.view.get("hole", false):
		o += " New enemy at the dark hole next round."
	if S.stalk == S.round and R.choir(S) == null:
		o += "\n" + Words.red("Something is singing in the dark.") + " It gets here when this turn ends."
	return o


func _card_message(me: Dictionary, k: String) -> String:
	var id := held()
	var c = R.CARDS[id]
	var head := "%s %s\n" % [Words.gold(c.name), c.text]
	if k == "tile":
		if board.view.lay.size():
			return head + "Click a green tile."
		if c.raise and R.thralls(S).size() >= R.keep(S):
			return head + "It can only keep %d Thralls." % R.keep(S)
		return head + ("No bones near enough. Fallen enemies and Thralls leave them." if c.raise or c.burst else "No empty tile near enough.")
	if k == "ally":
		if board.view.ally.size():
			return head + ("Click a green unit." if c.aid else "Click the card again to play it.")
		return head + ("Move first, then use this." if c.again else "Nobody in range needs it right now.")
	var near := R.alive(S, "rats").any(func(e): return R.can_hit(S, me, e, id))
	var walks := shown.values().any(func(p): return p.has("via"))
	var name_ := words.nm(me)
	for i in shown:
		if shown[i].lash:
			var by = R.alive(S, "rats").filter(func(e): return R.STATS[e.t].lash)[0]
			var toll := words.toll(shown[i])
			return "%s %s %s. %s" % [Words.gold(c.name), Words.red("The %s will strike back at once and fly off:" % words.bare(by)), Words.and_(toll) if toll.size() else "your block stops it", c.text]
	for i in shown:
		if shown[i].part:
			var u = S.units[i]
			return head + "%s the damage stops at the gold notch, and %s." % [Words.b("The %s:" % words.nm(u)), "it bursts into two Gnawers and scurries off" if u.t == "ratking" else "it wakes, blocks 12 and calls a Voidling"]
	for i in shown:
		if shown[i].friends.size():
			var r = shown[i].friends[0]
			if r.id == me.id:
				return head + Words.red("Careful: hitting a target marked ! costs the %s %d HP%s, because it strikes back." % [name_, r.lose, ", which kills it" if r.dead else ""])
			return head + Words.red("Careful: a target marked ! would crash into your %s for %d%s." % [words.nm(S.units[r.id]), r.lose, ", which kills them" if r.dead else ""])
	if near:
		if c.turn:
			return head + "Click a marked enemy. The gold line shows who it would hit instead. With no line, its attack is cancelled."
		if c.all:
			return head + "Click the card again to play it."
		return head + "Click a marked enemy." + (" A star means the bonus will trigger." if Rules.RISKY_CARDS.any(func(q): return c[q]) else "")
	if walks:
		return head + "Click a dashed enemy. The %s walks up first, to a gold dot." % name_
	var why := "No enemy in range from here."
	if c.turn:
		why = "No attack to turn from here: it needs an enemy that is about to strike."
	elif c.rig:
		why = "No attack in range to sabotage."
	return head + why + (" Click a blue tile to move closer." if R.can_move(S, me) else " Click the card again to put it back.")


# ---- walking up to an enemy that is out of range ----
## where me would stop to use this red card on e: off the red tiles if it can, then the shortest walk.
## quick: the first answer that works. Otherwise the one that puts your side in the least danger
func approach(me: Dictionary, e: Dictionary, id: String, hot: Array, quick: bool):
	if _walks.rev != _rev:
		_walks = {"rev": _rev, "quick": {}, "full": {}}
	var memo: Dictionary = _walks.quick if quick else _walks.full
	var key := "%d %d %s" % [me.id, e.id, id]
	if not memo.has(key):
		memo[key] = _find_walk(me, e, id, hot, quick)
	return memo[key]


func _find_walk(me: Dictionary, e: Dictionary, id: String, hot: Array, quick: bool):
	var c = R.CARDS[id]
	if not R.can_move(S, me) or c.swap or c.command:
		return null
	var x: int = me.x
	var y: int = me.y
	var all := []
	var fiery: Array = S.fire.filter(func(f): return not f.has("mine")).map(func(f): return f.p) + S.rocks
	for p in R.reach(S, me):
		if p.x == x and p.y == y:
			continue
		me.x = p.x
		me.y = p.y
		var ok := R.can_hit(S, me, e, id)
		me.x = x
		me.y = y
		if not ok:
			continue
		var gain := 0
		if c.push or c.pull or c.nudge or c.scatter or c.behind or c.wideHit: # from where does it do the most?
			var s := R.clone(S)
			s.units[me.id].x = p.x
			s.units[me.id].y = p.y
			var q := R.preview(s, me.id, e.id, id)
			gain = (200 if q.dead else 0) + q.lose * 3 - (60 if q.friends.any(func(f): return f.id != me.id) else 0)
		var v := -gain + (100 if hot.has(p) else 0) + (50 if fiery.has(p.y * Rules.W + p.x) else 0) + absi(p.x - x) + absi(p.y - y)
		all.append([v - (R.dist(p, e) * 0.5 if R.STATS[me.t].max > 1 else 0.0), p])
	var best = null
	var best_k := 0
	var now := {} if quick else R.incoming(S)
	for q in Rules.sort_by(all, func(a): return [a[0]]).slice(0, 5):
		var p: Vector2i = q[1]
		var s := R.clone(S)
		if R.move_unit(s, me.id, p.x, p.y) == null or s.winner or s.units[e.id].hp <= 0 or not R.can_hit(s, s.units[me.id], s.units[e.id], id):
			continue
		var pv := R.preview(s, me.id, e.id, id)
		pv.via = p
		pv.risk = []
		if quick:
			best = pv
			break
		pv.risk = _worse(s, me.id, e.id, id, now)
		var k := 0
		for r in pv.risk:
			k += r.lose + (50 if r.dead else 0)
		if best == null or k < best_k:
			best = pv
			best_k = k
		if k == 0:
			break
	R.load_state(S)
	return best


## who would be in more danger once this card has been played from here, and because of whom
func _worse(s: Dictionary, uid: int, tid: int, id: String, was: Dictionary) -> Array:
	var d := R.clone(s)
	var i: int = d.units[uid].hand.find(id)
	if i < 0 or R.play_card(d, uid, i, tid) == null or d.winner:
		R.load_state(S)
		return []
	var o := R.incoming(d)
	var out := []
	for u in R.alive(d, "you"):
		if u.t == "thrall" or not o.has(u.id):
			continue
		var w = was.get(u.id, {"lose": 0, "dead": false})
		if o[u.id].lose > w.lose or (o[u.id].dead and not w.dead):
			out.append({"id": u.id, "lose": o[u.id].lose, "dead": o[u.id].dead, "why": words.blame(o[u.id], d.units, false)})
	R.load_state(S)
	return out


## a card that costs one of your own their life, or makes a boss strike back, asks once before it is played
func _agree(tid: int, walk = null) -> bool:
	var id := held()
	var p = walk if walk != null else R.preview(S, sel, tid, id)
	var key := str([_rev, sel, tid, id])
	var swaps: bool = R.CARDS[id].swap
	var risk: Array = walk.risk if walk != null else _worse(S, sel, tid, id, R.incoming(S)).filter(func(q): return swaps or q.dead)
	var hits: bool = p.friends.any(func(f): return f.dead and S.units[f.id].t != "thrall") or (p.lash and p.friends.size() > 0)
	if _sworn == key or not (hits or risk.size() or (walk != null and store.d.ask)):
		_sworn = ""
		return true
	_sworn = key
	sound.play("back")
	if not hits:
		if walk != null:
			note = Words.b("The %s walks up first." % words.nm(S.units[sel])) + " " + (
				"After that, %s. Click the enemy again to go ahead, or move there yourself." % words.risky(risk) if risk.size() else "Nobody is in more danger. Click the enemy again to go ahead.")
		else:
			note = (Words.b("This moves the %s." % words.nm(S.units[sel])) + " " if swaps else "") + "After this, %s. Play it again to go ahead." % words.risky(risk)
		return false
	var toll := Words.and_(words.toll(p))
	if p.lash:
		var by = R.alive(S, "rats").filter(func(e): return R.STATS[e.t].lash)[0]
		note = "%s %s. %s %sPlay it again to go ahead, or block first." % [Words.red("The %s will strike back at once:" % words.bare(by)), toll,
			"It breathes along your row." if by.t == "dragon" else "It hits whoever plays the card.", "It also walks up first. " if walk != null else ""]
	else:
		note = Words.red("This would cost you: %s." % toll) + " Play it again to go ahead."
	if risk.size():
		note += " At the end of the turn, %s." % words.risky(risk)
	return false


# ---- what a tap does ----
func tap(x: int, y: int) -> void:
	if busy or S.winner:
		return
	note = ""
	_walk = null
	var o = R.at(S, x, y)
	var p := y * Rules.W + x
	if o != null and hid(o):
		o = null
		if kind() == "":
			note = "Something could be out there. Get within 3 tiles to see it."
			look = null
			refresh()
			return
	var k := kind()
	var me = S.units[sel]
	var was = look
	look = null
	if k == "atk":
		if o != null and o.f == "rats":
			_attack(me, o)
			return
		if o == null and go(x, y):
			return
		_drop_card(o)
		return
	if k == "tile":
		if R.can_lay(S, me, p, held()):
			use(p)
		else:
			_drop_card(o)
		return
	if k == "ally":
		if o != null and o.f == "you" and R.can_help(S, me, o, held()):
			use(o.id)
		else:
			_drop_card(o)
		return
	if o != null:
		if R.hero(o):
			sel = o.id
		else:
			look = null if was != null and was.get("id", -1) == o.id else {"id": o.id}
		refresh()
		return
	if go(x, y):
		return
	if S.rocks.has(p):
		note = Words.b("Falling rock") + " When the round ends, a rock hits whoever is standing here, friend or foe."
	elif S.soak.has(p):
		note = Words.b("Rising") + " When the round ends, this tile floods for the rest of the fight, unless somebody is standing on it."
	elif S.fire.any(func(f): return f.p == p):
		note = Words.b("Burning ground") + " Anyone of yours still standing here when it goes up takes 3. Blue fire is yours, and burns enemies instead."
	elif R.trap_at(S, x, y) != null:
		note = Words.b("Trap") + " It shuts on the first enemy to stop here, for %d damage, and it cannot move next turn." % R.trap_at(S, x, y).n
	elif R.dead(S, p):
		note = Words.b("Remains") + " The undead rise from these. End a turn standing on them to crush them. A Necromancer can use them too."
	elif S.creep.has(p):
		note = Words.b("Corruption spreads here") + " when the round ends, unless one of your units is standing on it."
	elif R.on_rot(S, Vector2i(x, y)):
		note = Words.b("Corruption") + " Enemies on it hit 2 harder and heal 2. End a turn on it to cleanse it."
	else:
		var t := R.terrain(x, y)
		if t != ".":
			look = null if was != null and was.get("k", "") == t else {"k": t}
	refresh()


func _drop_card(o) -> void:
	card = -1
	if o != null and R.hero(o):
		sel = o.id
	refresh()


func _attack(me: Dictionary, o: Dictionary) -> void:
	var id := held()
	if R.can_hit(S, me, o, id):
		use(o.id)
		return
	var walk = approach(me, o, id, _hot(), false)
	if walk == null:
		var c = R.CARDS[id]
		var n := words.nm(o)
		var near: bool = c.reach and R.dist(me, o) <= c.reach
		if near and (c.turn or c.rig):
			note = ("That %s is overheating. Only damage can stop it." if R.threatens(o, S) else "That %s is not about to attack anyone.") % n
		elif near and c.swap:
			note = "The %s is too heavy to switch with." % n
		else:
			note = "That %s is out of the %s's range." % [n, words.nm(me)]
		refresh()
		return
	if not _agree(o.id, walk):
		_walk = {"id": sel, "via": walk.via, "risk": walk.risk}
		refresh()
		return
	var c_ := card
	if not go(walk.via.x, walk.via.y) or S.winner:
		return
	# let the walk be seen before the hit lands
	var mine := gen
	busy = true
	note = "The %s walks up." % words.nm(me)
	refresh()
	await _wait(300)
	if mine != gen:
		return
	busy = false
	note = ""
	card = c_
	if R.can_hit(S, S.units[sel], S.units[o.id], held()):
		use(o.id, true)
	else:
		refresh()


## move the selected hero, if it can go there
func go(x: int, y: int) -> bool:
	var was := R.clone(S)
	var before := R.incoming(S)
	var mover := sel
	var saw := _sees() if R.dark(S) else []
	var in_dark := R.dark(S)
	var log = R.move_unit(S, sel, x, y)
	if log == null:
		return false
	undo.append([was, sel])
	if in_dark and _sees().any(func(i): return not saw.has(i)):
		undo = [] # no peeking into the dark for free
	var body := sound.body_of(S.units[sel].t)
	sound.play("step_metal" if body == "metal" else ("step_wing" if S.units[sel].t == "flyer" else "step"))
	_changed()
	_show_log(log)
	if S.winner:
		_finish()
		return true
	note = words.fallout(before, R.incoming(S), mover, undo.size() > 0)
	if note == "" or card >= 0:
		_jump()
	if in_lesson() and lessons.check():
		return true
	refresh()
	return true


func _sees() -> Array:
	return R.alive(S, "rats").filter(func(u): return R.seen(S, u)).map(func(u): return u.id)


## when a unit has nothing left to do, move on to the next one that has
func _jump() -> void:
	if not can(S.units[sel]):
		for u in R.crew(S):
			if can(u):
				sel = u.id
				card = -1
				return


## play the held card on unit (or tile) tid
func use(tid: int, sure := false) -> void:
	if not sure and kind() == "atk" and not _agree(tid):
		refresh()
		return
	var k := kind()
	var id := held()
	var log = R.play_card(S, sel, card, tid)
	if log == null:
		refresh()
		return
	if selfish(id):
		store.d.known[R.bare(id)] = store.d.known.get(R.bare(id), 0) + 1
	if k != "tile":
		sound.play("a_" + S.units[sel].t if k == "atk" else "help")
	card = -1
	undo = []
	_changed()
	_show_log(log, 130 if k == "atk" else 0)
	if S.winner:
		_finish()
		return
	if in_lesson() and lessons.check():
		return
	_jump()
	refresh()


func _finish() -> void:
	var mine := gen
	undo = []
	busy = true
	note = S.why
	refresh()
	await _wait(450)
	if mine != gen:
		return
	_end_sound()
	await _wait(650)
	if mine != gen:
		return
	busy = false
	note = ""
	if in_lesson() and lessons.check():
		return
	bank()
	refresh()


func _end_sound() -> void:
	sound.play("lose" if S.winner != "you" else ("triumph" if S.done or S.cleared else "win"))


## a second click plays cards that need no target; otherwise it puts the card back
func _press(i: int) -> void:
	if busy or S.winner or i >= hand().size():
		return
	var me = S.units[sel]
	var id: String = hand()[i]
	_walk = null
	if card != i and not R.ready(me, id):
		note = "%s %s\nCosts %d. The %s has %d." % [Words.gold(R.CARDS[id].name), R.CARDS[id].text, R.CARDS[id].cost, words.nm(me), me.ap]
		card = -1
		refresh()
		return
	if card != i and store.d.quick and not in_lesson() and selfish(id) and store.d.known.get(R.bare(id), 0) >= 2 and R.can_help(S, me, me, id):
		_pick(i)
		use(sel)
		return
	if card == i:
		if selfish(id) and R.can_help(S, me, me, id):
			use(sel)
			return
		if R.CARDS[id].all:
			for e in R.alive(S, "rats"):
				if R.can_hit(S, me, e, id):
					use(e.id)
					return
	_pick(i)
	refresh()


func _pick(i: int) -> void:
	sound.play("back" if card == i else "lift")
	card = -1 if card == i else i
	note = ""
	look = null


func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.echo or busy or not fighting() or S.winner or not _drag.is_empty():
		return
	if e.keycode == KEY_ESCAPE:
		card = -1
		look = null
		note = ""
		_walk = null
		refresh()
	elif e.keycode == KEY_E:
		end_turn()
	elif e.keycode == KEY_U:
		if not _undo_button.disabled:
			take_back()
	elif e.keycode == KEY_TAB:
		var c := R.crew(S).map(func(u): return u.id)
		sel = c[(c.find(sel) + 1) % c.size()]
		card = -1
		look = null
		note = ""
		refresh()
	elif e.keycode >= KEY_1 and e.keycode <= KEY_9:
		_press(e.keycode - KEY_1)
	else:
		return
	get_viewport().set_input_as_handled()


# ---- dragging: a card on to its target, or a hero on to a tile ----
func _start_drag(what: Dictionary) -> void:
	if busy or S.winner:
		return
	if what.has("card"):
		if what.card >= hand().size() or not R.ready(S.units[sel], hand()[what.card]):
			return
		if card != what.card:
			_pick(what.card)
	else:
		sound.play("tap")
		sel = what.hero
		card = -1
		look = null
		note = ""
	_walk = null
	_drag = what
	_drag_over = Vector2i(-1, -1)
	refresh()
	_ghost.visible = true
	_move_drag(_mouse)


## the tile this drop would act on: a unit on it, or one whose head reaches up into it
func _drop_target(at: Vector2) -> Vector2i:
	const NONE := Vector2i(-1, -1)
	var t := board.tile_at(at - board.global_position)
	if t.x < 0:
		return NONE
	if _drag.has("hero"):
		return t if board.view.moves.has(t) else NONE
	var me = S.units[sel]
	var k := kind()
	if k == "tile":
		return t if board.view.lay.has(t) else NONE
	if selfish(held()):
		return Vector2i(me.x, me.y) if R.can_help(S, me, me, held()) else NONE
	for q in [t, t + Vector2i.DOWN]:
		if R.inside(q.x, q.y):
			var o = R.at(S, q.x, q.y)
			if o != null and (board.view.aim.has(o.id) or board.view.ally.has(o.id)):
				return q
	return NONE


func _move_drag(at: Vector2) -> void:
	_ghost.global_position = at
	_ghost.queue_redraw()
	var t := _drop_target(at)
	board.drop = t
	if t == _drag_over:
		return
	_drag_over = t
	_walk = null
	var me = S.units[sel]
	if _drag.has("hero"):
		_drag.cost = ""
		if t.x >= 0:
			var o = R.if_moved(S, sel, t.x, t.y)
			if o != null:
				var now := R.incoming(S)
				var i = o.get(sel)
				var text := Words.b("Safe here.") + " Nothing hits the %s on this tile." % words.nm(me)
				if i != null and i.lose:
					_drag.cost = "KO" if i.dead else "-%d" % i.lose
					text = Words.red("Would fall here." if i.dead else "Would lose %d here." % i.lose) + " " + words.blame(i, S.units) + "."
				for u in R.alive(S, "you"):
					if u.id != sel and u.t != "thrall" and o.has(u.id) and o[u.id].lose > now[u.id].lose:
						text += "\n" + Words.red("Exposes your %s: %s." % [words.nm(u), "it would fall" if o[u.id].dead else "−%d" % o[u.id].lose]) + " " + words.blame(o[u.id], S.units) + "."
						if _drag.cost == "":
							_drag.cost = "%s %s" % [words.nm(u), "KO" if o[u.id].dead else "-%d" % o[u.id].lose]
				_msg.text = text
	else:
		_msg.text = _message(me)
		var o = R.at(S, t.x, t.y) if t.x >= 0 else null
		if o != null and shown.has(o.id) and shown[o.id].has("via"):
			var w = approach(me, o, held(), _hot(), false)
			if w != null:
				_walk = {"id": sel, "via": w.via, "risk": w.risk}
				_msg.text = Words.b("Walks up first.") + " " + ("After that, %s." % words.risky(w.risk) if w.risk.size() else "Nobody is in more danger.")
	board.view.walk = _walk


func _input(e: InputEvent) -> void:
	if e is InputEventMouse:
		_mouse = e.position
	if _drag.is_empty():
		return
	if e is InputEventMouseMotion:
		_move_drag(_mouse)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		var at := _mouse
		var t := _drop_target(at)
		var over := board.tile_at(at - board.global_position)
		var was := _drag
		_drag = {}
		_ghost.visible = false
		board.drop = Vector2i(-1, -1)
		_walk = null
		_land.call_deferred(was, t, over)


func _land(was: Dictionary, t: Vector2i, over: Vector2i) -> void:
	if busy:
		return
	if was.has("hero"):
		if t.x < 0 or not go(t.x, t.y):
			refresh()
		return
	if over.x < 0: # let go outside the board: back in the hand
		card = -1
		note = ""
		refresh()
		return
	var me = S.units[sel]
	var id := held()
	if t.x < 0 and R.CARDS[id].all:
		for e in R.alive(S, "rats"):
			if R.can_hit(S, me, e, id):
				use(e.id)
				return
	if t.x >= 0:
		if selfish(id):
			use(sel)
		else:
			tap(t.x, t.y)
		return
	var o = R.at(S, over.x, over.y)
	if o != null and o.f == "rats" and not hid(o):
		tap(over.x, over.y)
		return
	card = -1
	note = "That card would do nothing right now." if selfish(id) else "Drop it on something it can reach."
	refresh()


func _draw_ghost() -> void:
	if _drag.is_empty():
		return
	var f := bold()
	if _drag.has("hero"):
		_ghost.draw_texture_rect(pix.face(S.units[sel]), Rect2(-38, -52, 76, 76), false, Color(1, 1, 1, 0.85))
		if _drag.get("cost", ""):
			_ghost.draw_rect(Rect2(-34, 26, 74, 22), Color("c8231b"))
			_ghost.draw_string(f, Vector2(-30, 43), _drag.cost, HORIZONTAL_ALIGNMENT_LEFT, 68, 16)
	elif card >= 0:
		var c = R.CARDS[held()]
		var w := f.get_string_size(c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 20
		_ghost.draw_rect(Rect2(-w / 2, -44, w, 32), Pix.CARD.eco if c.eco else Pix.CARD[c.kind])
		_ghost.draw_rect(Rect2(-w / 2, -44, w, 32), Color.WHITE, false, 2)
		_ghost.draw_string(f, Vector2(-w / 2 + 10, -22), c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17)


# ---- taking things back ----
func _can_reset() -> bool:
	return back != null and not S.get("resetUsed", false) and back.floor == S.floor and back.round == S.round and back.units != S.units


func take_back() -> void:
	if busy:
		return
	sound.play("back")
	card = -1
	look = null
	note = ""
	_walk = null
	if undo.size():
		var u: Array = undo.pop_back()
		S = u[0]
		sel = u[1]
	elif _can_reset():
		S = back
		back = null
		S.resetUsed = true
		sel = R.crew(S)[0].id
		note = "Turn reset. That was the one for this fight."
	_changed()
	refresh()


## remember this moment as the start of the turn
func mark() -> void:
	back = null if S.get("resetUsed", false) or S.winner else R.clone(S)
	save()


func _changed() -> void:
	_rev += 1
	save()


func save() -> void:
	if S.lesson != null:
		return
	store.d.run = S
	store.d.back = back
	store.save()


# ---- the enemy turn ----
func _wait(ms: float) -> void:
	await get_tree().create_timer(ms / 1000.0 * [1.6, 1.0, 0.5][store.d.speed]).timeout


func end_turn() -> void:
	if busy or S.winner or not fighting():
		return
	var due := R.incoming(S)
	var gone := R.crew(S).filter(func(u): return due[u.id].dead)
	var key := "%d:%d" % [S.floor, S.round]
	if gone.size() and R.crew(S).any(can) and _sure != key:
		_sure = key
		sound.play("back")
		card = -1
		look = null
		note = "%s if you end the turn now: %s. You can still act. Press End turn again to end it anyway." % [
			Words.red(Words.and_(gone.map(words.nm)) + " will fall"), "; ".join(gone.map(func(u): return words.blame(due[u.id], S.units, false)))]
		refresh()
		return
	_sure = ""
	var mine := gen
	var frames := []
	var foes: String = here().foes.to_lower()
	var n := ["The %s attack." % foes]
	# work the whole turn out first, as a list of pictures to show, and save the end of it
	var frame := func(ms: int, log := [], extra := {}):
		var f := {"s": R.clone(S), "ms": ms, "log": log, "n": n[0], "cue": "", "blow": null, "scare": false}
		f.merge(extra, true)
		frames.append(f)
	busy = true
	card = -1
	look = null
	undo = []
	_walk = null
	sound.play("t_" + here().theme)
	R.discard(S)
	frame.call(250)
	for e in R.alive(S, "rats"):
		if S.winner:
			break
		if e.hp <= 0 or not R.threatens(e, S):
			e.mark = null
			e.prey = null
			continue
		var before := R.clone(S)
		var log := []
		var cue := "e_" + sound.body_of(e.t)
		R.rat_attack(S, e.id, log)
		var ran: bool = before.units[e.id].x != e.x or before.units[e.id].y != e.y
		var hits := log.filter(func(l): return l.get("n", 0) and S.units[l.id].f == "you")
		var to := []
		for l in hits:
			if not to.has(l.id):
				to.append(l.id)
		var down := to.filter(func(i): return S.units[i].hp <= 0 and before.units[i].hp > 0)
		var old: String = n[0]
		if to.size():
			var who := to.map(func(i):
				var sum := 0
				for l in hits:
					if l.id == i:
						sum += l.n
				return "your %s for %d" % [words.nm(S.units[i]), sum])
			n[0] = "%s %s %s%s." % [Words.red(words.bare(e)), "caught" if ran else "hit", Words.and_(who), ": it " + words.way(before.units[e.id]) if ran else ""]
			if down.size():
				n[0] += " " + Words.b("The %s %s." % [Words.and_(down.map(func(i): return words.nm(S.units[i]))), "fall" if down.size() > 1 else "falls"])
		elif log.any(func(l): return l.has("parry")):
			n[0] = "%s %s does nothing, and starts your turn Exposed." % [Words.b("Parried."), words.bare(e)]
		if ran:
			before.units[e.id].x = e.x
			before.units[e.id].y = e.y
			frames.append({"s": before, "ms": 240, "log": [], "n": n[0], "cue": cue, "blow": null, "scare": false})
		var touched := []
		for l in log:
			if S.units[l.id].f == "you" and not touched.has(l.id):
				touched.append(l.id)
		frame.call(1500 if down.size() else (800 if to.size() else (560 if log.size() else 200)), log, {"blow": {"e": e.id, "to": touched}, "cue": "" if ran else cue})
		n[0] = old
	if not S.winner:
		var log := []
		R.end_round(S, log)
		if log.size():
			var h := log.filter(func(l): return l.get("n", 0) and S.units[l.id].f == "you")
			n[0] = "The round ends." + "".join(h.map(func(l): return " Your %s loses %d from %s%s." % [words.nm(S.units[l.id]), l.n, Words.HOW.get(l.get("why", ""), "it"), " and falls" if S.units[l.id].hp <= 0 else ""]))
			frame.call(1500 if h.any(func(l): return S.units[l.id].hp <= 0) else (900 if h.size() else 650), log)
	if not S.winner:
		n[0] = "The %s move and pick new targets." % foes
		var lit: bool = not S.black
		R.arrive(S)
		if S.black and lit:
			n[0] = "The torches go out."
			frame.call(700, [], {"scare": true})
			n[0] = "Four voices, almost in tune."
		for e in R.alive(S, "rats"):
			if S.winner:
				break
			var log := []
			R.rat_plan(S, e.id, log)
			frame.call(620 if log.size() else (430 if e.sunk else 230), log, {"cue": "sink" if e.sunk else ""})
		R.start_turn(S)
	var end := S
	_rev += 1
	mark()
	for f in frames:
		S = f.s
		note = f.n
		_blow = f.blow
		_rev += 1
		if f.scare:
			await _scare()
			if mine != gen:
				return
		else:
			refresh()
		if f.cue:
			sound.play(f.cue)
		var lead: int = 150 if f.cue and f.log.size() else 0
		_show_log(f.log, lead)
		await _wait(f.ms + lead)
		if mine != gen:
			return
	S = end
	_rev += 1
	_blow = null
	busy = false
	note = ""
	if in_lesson() and lessons.check():
		return
	bank()
	refresh()
	if S.winner:
		_end_sound()
	else:
		sound.play("hush" if S.stalk == S.round else "yours")
		get_tree().create_timer(0.26).timeout.connect(sound.play.bind("hand"))


## pops, sounds and shakes for a list of things that happened, one after another on each tile
func _show_log(log: Array, lead := 0) -> void:
	var count := {}
	var mine := gen
	var s := S
	for l in log:
		if l.get("why", "") == "drown":
			board.drowned[l.id] = true
		var k := Vector2i(l.x, l.y)
		count[k] = count.get(k, -1) + 1
		var text := words.pop(l, log)
		var noises := words.noise(l)
		var wait: float = count[k] * 0.22 + lead / 1000.0
		var fell: bool = s.units[l.id].hp <= 0 and l.get("n", 0) > 0
		var show_ := func():
			if mine != gen:
				return
			for q in noises:
				sound.play(q, l.get("n", 0))
			if text.size():
				board.pop(l.x, l.y, text[0], text[1])
			if l.has("n"):
				board.hit[l.id] = 0.25
				if l.n >= 8 and store.d.shake:
					board.jolt = minf(9, 2 + l.n / 3.0)
				if fell:
					board.spark(l.x, l.y, Pix.RED if s.units[l.id].f == "you" else Color("ffcf5a"))
			if l.has("parry"):
				board.flash[l.id] = 0.4
				board.spark(l.x, l.y, Color("9fe4ff"), 10)
			if (l.has("lash") or l.has("bursts")) and store.d.shake:
				board.jolt = 7
		if wait <= 0:
			show_.call()
		else:
			get_tree().create_timer(wait).timeout.connect(show_)


## lights out, only the eyes, one low chord, then the board with it standing there
func _scare() -> void:
	var mine := gen
	_hush.visible = true
	_hush.modulate.a = 1
	_hush.set_meta("open", false)
	_hush.queue_redraw()
	_msg.text = "The torches go out."
	sound.ambient(-1)
	await _wait(450)
	if mine != gen:
		return
	_hush.set_meta("open", true)
	_hush.queue_redraw()
	sound.play("choir")
	await _wait(1500)
	if mine != gen:
		return
	refresh()
	var t := create_tween()
	t.tween_property(_hush, "modulate:a", 0.0, 0.45)
	t.tween_callback(func(): _hush.visible = false)


func _draw_eyes() -> void:
	if not _hush.get_meta("open", false):
		return
	var tall := _hush.size.y * 0.92
	_hush.draw_texture_rect(pix._art("eyes"), Rect2((_hush.size - Vector2(tall, tall)) / 2, Vector2(tall, tall)), false)


## a boss does not just start out standing there
func boss_enters() -> void:
	var boss = null
	for u in S.units:
		if u.t == here().boss and u.f == "rats" and u.hp > 0:
			boss = u
	if boss == null or S.round > 1:
		return
	for n in _enter.get_children():
		n.queue_free()
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.03, 0.08, 0.8)
	bg.position = Vector2(-5, 130)
	bg.size = Vector2(Board.SIZE.x + 10, 270)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	_enter.add_child(bg)
	var pic := TextureRect.new()
	pic.texture = pix.unit_of(boss.t)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.size = Vector2(190, 190)
	pic.position = Vector2(Board.SIZE.x / 2 - 90, 20)
	pic.mouse_filter = MOUSE_FILTER_IGNORE
	bg.add_child(pic)
	var name_ := Label.new()
	name_.text = R.STATS[boss.t].name
	name_.add_theme_font_override("font", bold(1.0))
	name_.add_theme_font_size_override("font_size", 38)
	name_.add_theme_color_override("font_color", Pix.RED)
	name_.size = Vector2(bg.size.x, 50)
	name_.position = Vector2(0, 208)
	name_.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bg.add_child(name_)
	sound.play("wake")
	var t := create_tween()
	t.tween_property(pic, "scale", Vector2.ONE, 0.35).from(Vector2(1.6, 1.6))
	t.tween_callback(func():
		sound.play("k_stone")
		if store.d.shake:
			board.jolt = 6)
	t.tween_interval(1.1)
	t.tween_property(bg, "modulate:a", 0.0, 0.3)
	t.tween_callback(bg.queue_free)


# ---- runs ----
## put a different fight on screen
func begin(s: Dictionary) -> void:
	gen += 1
	_rev += 1
	_hush.visible = false
	for n in _enter.get_children():
		n.queue_free()
	S = s
	S.drift = store.d.drift
	S.run.drift = store.d.drift
	S.run.rift = S.run.rift or store.d.open > 0
	back = null
	busy = false
	sel = 0
	card = -1
	look = null
	undo = []
	note = ""
	_walk = null
	_blow = null
	board.reset()
	screens.fresh()
	save()
	refresh()


func start() -> void:
	var s := R.new_run(0)
	s.choose = true
	begin(s)


## put a finished fight on the record once, and see what it unlocked
func bank() -> void:
	if not S.winner or S.tallied or S.lesson != null or S.run.practice:
		return
	var had := pool()
	R.tally(store.d.file, S)
	var now := pool()
	S.news = now.filter(func(i): return not had.has(i))
	S.run.pool = now
	if S.news.size():
		sound.play("unlock")
	_record()
	if (S.done or S.cleared) and not S.get("climbed", false):
		S.climbed = true
		var n: int = S.run.step + 1
		if n <= 5 and n > store.d.open:
			store.d.open = n
			store.d.step = n
			S.opened = n
	save()


## every finished run is kept, newest first. A run that wins and then goes on into the void is updated, not listed twice
func _record() -> void:
	var lost: bool = S.winner == "rats"
	if not (lost or S.done or S.cleared):
		return
	if not S.run.has("id"):
		S.run.id = int(Time.get_unix_time_from_system())
	var by := ""
	if lost and S.fell.size():
		by = words.who(S.fell[-1][1])
	var r := {"id": S.run.id, "at": Time.get_date_string_from_system(), "won": not lost or S.floor > Rules.LAST, "rift": S.floor == Rules.END and not lost,
		"step": S.run.step, "floor": S.floor + 1, "squad": S.run.squad.map(func(m): return [m.t, m.spec]), "relics": S.run.relics.duplicate(), "path": S.run.path, "by": by,
		"where": "in act %d, %s" % [S.floor / 2 + 1, spot()] if on_map() else ""}
	store.d.runs = ([r] + store.d.runs.filter(func(o): return o.id != r.id)).slice(0, 60)


func teach(i: int) -> void:
	if S.lesson == null:
		stash = store.d.run
	sound.play("door")
	begin(lessons.make(i))


func quit_lessons() -> void:
	sound.play("back")
	var s = stash
	stash = null
	if s != null and store.good_run(s) and not s.get("choose", false):
		begin(s)
	else:
		start()


## call the Choir: into the fight on screen, or into a practice fight when there is no run going
func can_call() -> bool:
	return not busy and not in_lesson() and (S.get("choose", false) or S.winner == "rats" or S.done
		or (not S.start and S.event == null and not S.winner and R.choir(S) == null and S.stalk != S.round))


func call_choir() -> void:
	if not can_call():
		return
	if not S.get("choose", false) and not S.winner:
		S.stalk = S.round
		if back != null:
			back.stalk = S.round
		sound.play("hush")
		_changed()
		refresh()
		return
	var team: Array = store.d.team
	var r = R.new_run(0, team).run
	r.floor = 2
	r.practice = true
	r.erase("map")
	r.squad.append(R.recruit(R.RECRUITS.filter(func(t): return not team.has(t) and may(t)).pick_random()))
	for m in r.squad:
		R.specialize(m, R.SPECS[m.t].keys().pick_random())
	r.relics = ["bell"]
	var s := R.new_fight(r)
	s.stalk = 1
	sound.play("door")
	begin(s)

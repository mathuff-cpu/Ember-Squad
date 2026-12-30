class_name Board
extends Control
## Draws the 9x7 room, everything standing in it, and what is about to happen to it.
## It decides nothing: the Game fills `view` after every change, and this reports taps and drags.

signal tapped(x: int, y: int)
signal hero_dragged(id: int)

const T := 76.0 ## tile size
const W := Rules.W
const H := Rules.H
const SIZE := Vector2(W * T, H * T)

## painted pictures are drawn smooth and pixel sprites, which are never wider than 64, stay sharp
const SHARP := "shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec2 n = 1.0 / TEXTURE_PIXEL_SIZE;
	if (n.x < 64.5 && n.y < 64.5) {
		COLOR = tint * texture(TEXTURE, (floor(UV * n) + 0.5) / n);
	}
}"

var g # the Game
var view := {} ## see Game._look_at_board()
var pos := {} ## unit id -> where it is drawn, in tiles, on its way to where it is
var fade := {} ## unit id -> how visible it is
var hit := {} ## unit id -> time left of its flinch
var flash := {}
var drowned := {}
var pops := []
var sparks := []
var jolt := 0.0
var hover := Vector2i(-1, -1)
var drop := Vector2i(-1, -1) ## the tile a drag would land on
var time := 0.0
var _press := Vector2.INF
var _press_hero := -1
var room := Room.new()
var _font: Font
var _bold: Font


func _ready() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = get_theme_default_font()
	var v := FontVariation.new()
	v.base_font = _font
	v.variation_embolden = 0.8
	_bold = v
	texture_filter = TEXTURE_FILTER_LINEAR
	material = Room._shader(SHARP)
	room.g = g
	add_child(room)
	move_child(room, 0)
	mouse_exited.connect(func(): hover = Vector2i(-1, -1))


func reset() -> void:
	for d in [pos, fade, hit, flash, drowned]:
		d.clear()
	pops.clear()
	sparks.clear()


func _process(dt: float) -> void:
	if not is_visible_in_tree() or view.is_empty():
		return
	time += dt
	jolt = maxf(0, jolt - dt * 30)
	room.look(view)
	room.position = Vector2(sin(time * 70), cos(time * 58)) * jolt
	for u in g.S.units:
		var to := Vector2(u.x, u.y)
		if not pos.has(u.id):
			pos[u.id] = to
			fade[u.id] = 0.0
		pos[u.id] = pos[u.id].move_toward(to, dt * maxf(6.0, pos[u.id].distance_to(to) * 9.0))
		fade[u.id] = move_toward(fade[u.id], 1.0 if u.hp > 0 else 0.0, dt * (5.0 if u.hp > 0 else 2.5))
	for d in [hit, flash]:
		for k in d.keys():
			d[k] -= dt
			if d[k] <= 0:
				d.erase(k)
	for p in pops:
		p.t += dt
	pops = pops.filter(func(p): return p.t < 1.0)
	for p in sparks:
		p.t += dt
		p.at += p.v * dt
	sparks = sparks.filter(func(p): return p.t < 0.5)
	queue_redraw()


func pop(x: int, y: int, text: String, good: bool) -> void:
	pops.append({"x": x, "y": y, "text": text, "good": good, "t": 0.0})


func spark(x: int, y: int, c: Color, n := 8) -> void:
	for i in n:
		sparks.append({"at": Vector2(x + 0.5, y + 0.45) * T, "v": Vector2.from_angle(i * TAU / n + 0.3) * (90 + i % 3 * 35), "c": c, "t": 0.0})


func tile_at(p: Vector2) -> Vector2i:
	var t := Vector2i((p / T).floor())
	return t if g.R.inside(t.x, t.y) else Vector2i(-1, -1)


# ---- input ----
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		hover = tile_at(e.position)
		if _press_hero >= 0 and e.position.distance_to(_press) > 12:
			hero_dragged.emit(_press_hero)
			_press_hero = -1
			_press = Vector2.INF
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var t := tile_at(e.position)
		if e.pressed:
			_press = e.position
			_press_hero = -1
			if t.x >= 0 and not g.busy and g.kind() == "":
				var o = g.R.at(g.S, t.x, t.y)
				if o != null and g.R.hero(o) and g.R.can_move(g.S, o):
					_press_hero = o.id
		elif _press != Vector2.INF:
			_press = Vector2.INF
			_press_hero = -1
			if t.x < 0:
				return
			# heads reach into the tile behind: a tap there means the unit, unless that tile is itself a choice
			if fposmod(e.position.y, T) > T * 0.85 and not view.moves.has(t) and g.R.at(g.S, t.x, t.y) == null and t.y + 1 < H and g.R.at(g.S, t.x, t.y + 1) != null:
				t.y += 1
			tapped.emit(t.x, t.y)


# ---- drawing ----
func _tile(x: float, y: float) -> Rect2:
	return Rect2(x * T, y * T, T, T)


func _draw() -> void:
	if view.is_empty():
		return
	if jolt > 0:
		draw_set_transform(Vector2(sin(time * 70), cos(time * 58)) * jolt)
	_ground()
	_dangers()
	_leftovers()
	_lines()
	for y in H:
		_props(y)
		for u in g.S.units:
			if roundi(pos.get(u.id, Vector2(u.x, u.y)).y) == y:
				_unit(u)
	for u in g.S.units:
		if u.hp > 0 and not view.hidden.has(u.id):
			_badges(u)
	_ghost_walk()
	if view.dark:
		draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.02, 0.01, 0.05, 0.28))
	for p in sparks:
		draw_rect(Rect2(p.at - Vector2(3, 3), Vector2(6, 6)), Color(p.c, 1.0 - p.t * 2))
	for p in pops:
		var c: Color = Pix.OK if p.good else Color("ffe08a")
		var a := clampf((1.0 - p.t) * 3, 0, 1)
		var size_ := 26 if p.t > 0.12 else 34
		var w := _bold.get_string_size(p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
		var at := Vector2(clampf((p.x + 0.5) * T - w / 2, 4, SIZE.x - w - 4), (p.y + 0.45) * T - maxf(0, p.t - 0.2) * 40)
		_text(at, p.text, size_, Color(c, a), 7)


func _text(at: Vector2, t: String, size_: int, c: Color, outline := 5) -> void:
	draw_string_outline(_bold, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, outline, Color(Pix.DARK, c.a))
	draw_string(_bold, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, c)


func _tag(at: Vector2, t: String, size_: int, fg: Color, bg: Color, right := false) -> float:
	var w := _bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x + 6
	if right:
		at.x -= w
	draw_rect(Rect2(at, Vector2(w, size_ + 3)), bg)
	draw_string(_bold, at + Vector2(3, size_ - 1), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, fg)
	return w


## what lies on the painted floor and is not dimmed by its light: vortexes and corrupted ground
func _ground() -> void:
	if view.act == 4:
		for y in H:
			for x in W:
				if g.R.terrain(x, y) == "W":
					draw_set_transform((Vector2(x, y) + Vector2(0.5, 0.5)) * T, -time * TAU / 5.5 - (x + y * W) % 7)
					draw_texture_rect(g.pix.room("swirl", 4), Rect2(Vector2(-0.59, -0.59) * T, Vector2(1.18, 1.18) * T), false)
		draw_set_transform(Vector2.ZERO)
	for p in view.rot:
		draw_texture_rect(g.pix.rot(p), Rect2(_tile(p % W, p / W).position - Vector2(4.5, 5), Vector2(85, 85)), false)
	draw_polygon([Vector2.ZERO, Vector2(SIZE.x, 0), Vector2(SIZE.x, SIZE.y * 0.07), Vector2(0, SIZE.y * 0.07)],
		[Color("0a061266"), Color("0a061266"), Color("0a061200"), Color("0a061200")])

func _dangers() -> void:
	for p in view.creep:
		draw_rect(_tile(p % W, p / W).grow(-7), Color(Pix.VIOLET, 0.35 + 0.25 * sin(time * 4)), false, 3)
	for p in view.soak:
		draw_rect(_tile(p % W, p / W).grow(-5), Color(Pix.TIDE, 0.3))
		_dashed_box(_tile(p % W, p / W).grow(-5), Pix.TIDE)
	for p in view.rocks:
		draw_rect(_tile(p % W, p / W).grow(-5), Color(1, 0.55, 0.15, 0.2))
		_dashed_box(_tile(p % W, p / W).grow(-5), Color("ff9a3a"))
	if view.hole:
		draw_rect(_tile(Rules.HOLE.x, Rules.HOLE.y).grow(-6), Color(Pix.DARK, 0.75 + 0.15 * sin(time * 3)))
	for t in view.moves:
		draw_rect(_tile(t.x, t.y), Color(0.29, 0.58, 1.0, 0.45 if hover == t else 0.24))
		_edges(t, view.moves, Color("8fc0ff"))
		if view.doom.has(t):
			_text(Vector2(t.x + 0.36, t.y + 0.62) * T, "✕", 24, Pix.RED)
	for t in view.lay:
		draw_rect(_tile(t.x, t.y).grow(-2), Color(0.24, 0.9, 0.43, 0.45 if hover == t else 0.25))
		draw_rect(_tile(t.x, t.y).grow(-3), Pix.OK, false, 2)
	var hot: Array = view.hot
	for t in hot:
		var strong: bool = view.hits.has(t) or view.focus.has(t)
		draw_rect(_tile(t.x, t.y), Color(1, 0.18, 0.18, 0.5 if strong else 0.24))
		if g.store.d.pat:
			for i in 5:
				var o := i * T / 5
				draw_line(_tile(t.x, t.y).position + Vector2(o, 0), _tile(t.x, t.y).position + Vector2(0, o), Color(1, 0.3, 0.3, 0.6), 2)
				draw_line(_tile(t.x, t.y).position + Vector2(T, o), _tile(t.x, t.y).position + Vector2(o, T), Color(1, 0.3, 0.3, 0.6), 2)
		_edges(t, hot, Pix.RED)
	if g.store.d.pat:
		for t in view.moves:
			draw_circle((Vector2(t) + Vector2(0.5, 0.5)) * T, 5, Color("bcd8ff"))
	for t in view.vias:
		draw_circle((Vector2(t) + Vector2(0.5, 0.5)) * T, 8, Pix.DARK)
		draw_circle((Vector2(t) + Vector2(0.5, 0.5)) * T, 6, Pix.GOLD)
	if drop.x >= 0:
		draw_rect(_tile(drop.x, drop.y).grow(-2), Color(1, 1, 1, 0.18))
		draw_rect(_tile(drop.x, drop.y).grow(-2), Color.WHITE, false, 3)
	for t in view.unlit:
		draw_rect(_tile(t.x, t.y), Color(0.02, 0.01, 0.05, 0.62))


## one outline round a whole area: an edge only where the neighbour is not part of it
func _edges(t: Vector2i, area: Array, c: Color) -> void:
	var r := _tile(t.x, t.y)
	if not area.has(t + Vector2i.UP):
		draw_rect(Rect2(r.position, Vector2(T, 3)), c)
	if not area.has(t + Vector2i.DOWN):
		draw_rect(Rect2(r.position + Vector2(0, T - 3), Vector2(T, 3)), c)
	if not area.has(t + Vector2i.LEFT):
		draw_rect(Rect2(r.position, Vector2(3, T)), c)
	if not area.has(t + Vector2i.RIGHT):
		draw_rect(Rect2(r.position + Vector2(T - 3, 0), Vector2(3, T)), c)


func _dashed_box(r: Rect2, c: Color) -> void:
	var a := r.position
	var d := r.end
	for l in [[a, Vector2(d.x, a.y)], [Vector2(d.x, a.y), d], [d, Vector2(a.x, d.y)], [Vector2(a.x, d.y), a]]:
		draw_dashed_line(l[0], l[1], c, 3, 9)


## what each group leaves behind: burning ground, remains, traps, and the bar that joins two locked shields
func _leftovers() -> void:
	for f in view.fire:
		var tex: Texture2D = g.pix.mark("blue" if f.has("mine") else "fire")
		var fresh: bool = f.r >= g.S.round and not f.has("mine")
		for i in 3:
			var o := Vector2([0.04, 0.5, 0.28][i], [0.12, 0.2, 0.5][i]) + Vector2(0, 0.03 * sin(time * 8 + i * 2))
			draw_texture_rect(tex, Rect2((Vector2(f.p % W, f.p / W) + o) * T, Vector2(0.46, 0.38) * T), false, Color(1, 1, 1, 0.55 if fresh else 0.95))
	for p in view.bones:
		draw_texture_rect(g.pix.mark("bone"), Rect2((Vector2(p[0], p[1]) + Vector2(0.2, 0.32)) * T, Vector2(0.6, 0.48) * T), false, Color(1, 1, 1, 0.75) if p[2] else Color.WHITE)
	for t in view.traps:
		draw_texture_rect(g.pix.mark("trap"), Rect2((Vector2(t.p % W, t.p / W) + Vector2(0.18, 0.3)) * T, Vector2(0.64, 0.51) * T), false)
	for l in view.links:
		var a := Vector2(l[0] + 0.5, l[1] + 0.5) * T
		var b := Vector2(l[2] + 0.5, l[3] + 0.5) * T
		draw_line(a, b, Pix.DARK, 13)
		draw_line(a, b, Color("8fa3d6"), 7)


func _lines() -> void:
	for l in view.lines: # {a, b, color, dash}: unit ids or tiles
		var a := _middle(l.a)
		var b := _middle(l.b)
		for q in [[Pix.DARK, 9.0], [l.color, 4.0]]:
			if l.dash:
				draw_dashed_line(a, b, q[0], q[1], 14)
			else:
				draw_line(a, b, q[0], q[1])
		if l.color == Pix.GOLD:
			draw_circle(b, 9, Pix.GOLD)


func _middle(v) -> Vector2:
	return (pos.get(v, Vector2.ZERO) if v is int else Vector2(v)) * T + Vector2(T, T) / 2


## pillars and pickups stand on their tiles; each row sits in front of the one behind it
func _props(y: int) -> void:
	for x in W:
		var k: String = g.R.terrain(x, y)
		var foot := (y + 0.97) * T
		if k == "M":
			var back := Vector2i(x, y - 1)
			var hides: bool = y > 0 and (g.R.terrain(x, y - 1) in ["W", "A", "S", "T"] or g.R.at(g.S, x, y - 1) != null or view.hot.has(back) or view.moves.has(back))
			var tex: Texture2D = g.pix.room("tall", view.act)
			# in the back row the top is cut short, so it does not cover the words above the board
			var cut := 0.0 if y else 0.31
			var tall := T * 1.75 * (1 - cut)
			_shadow(x + 0.57, y + 0.88, 0.55)
			draw_texture_rect_region(tex, Rect2(x * T, foot - tall, T, tall), Rect2(0, tex.get_height() * cut, tex.get_width(), tex.get_height() * (1 - cut)), Color(0.9, 0.9, 0.9, 0.55 if hides else 1.0))
		elif k in ["A", "S", "T"] and not g.S.taken.has(k) and g.R.at(g.S, x, y) == null:
			_shadow(x + 0.5, y + 0.88, 0.44)
			var tex: Texture2D = g.pix.room(k, 1)
			var frames := 6 if k == "A" else 1
			var one := Vector2(tex.get_width() / float(frames), tex.get_height())
			var tall := T * one.y / one.x
			draw_texture_rect_region(tex, Rect2(x * T, foot - tall, T, tall), Rect2(int(time / 0.14) % frames * one.x, 0, one.x, one.y))


func _shadow(x: float, y: float, wide: float) -> void:
	draw_set_transform(Vector2(x, y) * T, 0, Vector2(1, 0.12 / wide))
	draw_circle(Vector2.ZERO, wide * T, Color("0a061277"))
	draw_set_transform(Vector2.ZERO)

func _unit(u: Dictionary) -> void:
	var a: float = fade.get(u.id, 0.0)
	if a <= 0 or view.hidden.has(u.id):
		return
	var st = g.R.STATS[u.t]
	var p: Vector2 = pos[u.id] * T
	var you: bool = u.f == "you"
	var c := Color.WHITE
	if view.spent.has(u.id):
		c = Color(0.62, 0.62, 0.7)
	elif view.idle.has(u.id):
		c = Color(0.68, 0.68, 0.72)
	if hit.has(u.id):
		p.x += sin(time * 90) * 5
		c = Color(1.6, 1.1, 1.1)
	if flash.has(u.id):
		c = Color(1.5, 1.9, 2.2)
	c.a = a
	# a soft disc under each unit says whose side it is on
	var disc := Color("f6a044") if you else (Color("ff2d2d") if view.threats.has(u.id) else Color("55507a"))
	draw_set_transform(p + Vector2(T * 0.5, T * 0.84), 0, Vector2(1, 0.38))
	draw_circle(Vector2.ZERO, T * (0.55 if u.t in ["sleeper", "choir"] else 0.36), Color(disc, 0.6 * a))
	draw_set_transform(Vector2.ZERO)
	var box := Rect2(p, Vector2(T, T))
	for q in [["sel", Pix.GOLD, 0.0], ["aim", Color.WHITE, 0.33], ["ally", Pix.OK, 0.33]]:
		if view[q[0]].has(u.id):
			if q[2]:
				draw_rect(box.grow(-1), Color(Pix.RED if q[0] == "aim" else Pix.OK, 0.25))
			if view.far.has(u.id):
				_dashed_box(box.grow(-2), q[1])
			else:
				draw_rect(box.grow(-2), q[1], false, 3)
	if view.guilty.has(u.id):
		draw_rect(box.grow(-2), Color(Pix.RED, 0.8), false, 2)
	var r := Rect2(p + Vector2(0, -0.08 * T), Vector2(T, T))
	if u.t == "sleeper":
		r = Rect2(p + Vector2(-0.4, -0.85) * T, Vector2(T, T) * 1.8)
	elif u.t == "choir":
		r = Rect2(p + Vector2(-0.46, -0.97) * T, Vector2(T, T) * 1.92)
	elif st.fly and u.hp > 0:
		r.position.y -= 4 + 4 * sin(time * 3 + u.id)
	if u.hp <= 0 and drowned.has(u.id):
		r = Rect2(r.get_center() - r.size * a / 2, r.size * a)
	draw_texture_rect(g.pix.face(u), r, false, c)
	if you and u.lvl == 3:
		draw_rect(Rect2(p + Vector2(T * 0.4, T * 0.93), Vector2(T * 0.2, 3)), Color(Pix.GOLD, a))


func _badges(u: Dictionary) -> void:
	var p: Vector2 = pos.get(u.id, Vector2(u.x, u.y)) * T
	var you: bool = u.f == "you"
	var top: int = 3 if u.t == "captive" else maxi(g.R.max_hp(u.t, u.f), u.hp)
	var tag: Array = view.tags.get(u.id, [])
	var cut: int = clampi(view.cuts.get(u.id, 0), 0, u.hp)
	# health, with the part about to be lost in white
	var bar := Rect2(p + Vector2(T * 0.08, T * 0.92), Vector2(T * 0.84, 7))
	draw_rect(bar, Pix.DARK)
	bar = bar.grow(-1)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * (u.hp - cut) / top, bar.size.y)), Pix.EMBER if you else Pix.TIDE)
	if cut:
		draw_rect(Rect2(bar.position + Vector2(bar.size.x * (u.hp - cut) / top, 0), Vector2(bar.size.x * cut / top, bar.size.y)), Color(1, 1, 1, 0.6 + 0.4 * sin(time * 6)))
	var st = g.R.STATS[u.t]
	var parts: int = 3 if st.lash else st.parts
	if not you and parts:
		for i in range(1, parts):
			draw_rect(Rect2(bar.position + Vector2(bar.size.x * i / parts - 1, -1), Vector2(2, bar.size.y + 2)), Pix.GOLD)
	_tag(p + Vector2(T - 1, T * 0.66), str(u.hp), 16, Color.WHITE, Color(Pix.DARK, 0.85), true)
	if u.blk:
		_tag(p + Vector2(1, 1), str(u.blk), 15, Color.WHITE, Color("1f5f7d"))
	if tag.size():
		_tag(p + Vector2(1, T * 0.66), tag[0], 16, Color.WHITE, tag[1])
	if view.stars.has(u.id):
		_text(p + Vector2(T * 0.38, T * 0.86), "★", 22, Pix.GOLD)
	# the most urgent status, and a dot if there are more
	var icons: Array = view.icons.get(u.id, [])
	if icons.size():
		draw_texture_rect(g.pix.status(icons[0]), Rect2(p + Vector2(T - 21, 1), Vector2(20, 20)), false)
		if icons.size() > 1:
			draw_circle(p + Vector2(T - 25, 17), 3, Color.WHITE)
	if view.arrows.has(u.id):
		var d = view.arrows[u.id]
		var mid := p + Vector2(T * 0.5, T * 0.12)
		var dir := Vector2(d.a, d.b)
		draw_circle(mid, 11, Color("c8231b") if d.falls else Color("5a2a9c"))
		draw_colored_polygon(PackedVector2Array([mid + dir * 8, mid - dir * 5 + dir.orthogonal() * 7, mid - dir * 5 - dir.orthogonal() * 7]), Color.WHITE)
	if view.pips.has(u.id):
		var q: Array = view.pips[u.id]
		_tag(p + Vector2(1, 20 if u.blk else 1), q[0], 13, Color.WHITE, q[1])


## the walk drawn on the board before it happens: where the hero ends up, and what it would cost
func _ghost_walk() -> void:
	var w = view.walk
	if w == null:
		return
	var u = g.S.units[w.id]
	draw_dashed_line(_middle(u.id), _middle(w.via), Pix.GOLD, 4, 10)
	draw_texture_rect(g.pix.face(u), Rect2(Vector2(w.via) * T + Vector2(0, -0.08 * T), Vector2(T, T)), false, Color(1, 1, 1, 0.6))
	for q in w.risk:
		if q.id == w.id:
			_tag(Vector2(w.via) * T + Vector2(2, T * 0.66), "KO" if q.dead else "-%d" % q.lose, 16, Color.WHITE, Color("c8231b"))

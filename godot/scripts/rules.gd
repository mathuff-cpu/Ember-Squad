class_name Rules
extends RefCounted
## Every rule of Ember Squad, with no drawing or input in it.
##
## A fight is one Dictionary, `s`, made only of plain values, so it can be saved as JSON and
## copied with clone(). The forecast on the board works by playing the enemy turn on a copy.
## Call load_state(s) whenever you switch to a different fight: it sets what the room looks like.
##
## Dictionaries compare by content in Godot, so "is this the same unit?" is always is_same().

const W := 9
const H := 7
const HAND := 4
const AP := 3
const SAVE := 1
const LUNGE := 2
const WINBACK := 3
const LAST := 5 ## the last floor of the main run
const END := 8 ## the last floor of the void
const RESCUE := 4
const STOPS := 5 ## stops in an act, the boss included
const COMBAT := ["fight", "elite", "rescue"]
## how likely each kind of stop is in the three rows between the first fight and the boss
const STOPS_IN := {
	1: {"fight": 3.0, "event": 4.0, "elite": 2.0, "rescue": 1.5, "camp": 0.5},
	2: {"fight": 3.0, "event": 3.0, "elite": 2.5, "rescue": 1.0, "camp": 2.0},
	3: {"fight": 2.5, "event": 3.0, "elite": 1.5, "rescue": 0.5, "camp": 4.0}}
const MAXSQUAD := 4
const BREATHER := 2
const CROWD := 7
const CALM := 6
const TRAPS := 6
const HUNT := 6
const STAY := 4
const STALK := 0.12
const BITE := [3, 7, 9, 13]
const TOUGH := [1.15, 1.6, 1.9, 2.05]
const GUARDS := [3, 7, 9, 13]
const GROUPS := [0, 2, 3, 5]
const HEALS := [0, 1, 2, 3]
const SOON := [0, 1, 2, 2, 3, 3, 4]
const DIRS := [[1, 0], [-1, 0], [0, 1], [0, -1]]
const SPOTS := [[1, 3], [0, 2], [0, 4], [1, 2], [1, 4], [0, 3]]
const HOLE := Vector2i(8, 3)
const OLDPATH := ["rats", "elementals", "undead"]
const OLDBOSS := ["ratpriest", "prime", "lich"]
const LOOSE := ["trap", "burst", "bump", "burn", "fire", "rock", "edge", "drown", "rune", "thorn", "split", "panic"]
const RISKY_CARDS := ["follow", "combust", "vsExposed", "kill", "burnGain", "wallBonus", "lone", "cull", "vsIdle", "wallBehind", "react", "vsHobble", "vsFire", "desperate"]

# ---- data, read from data/game.json ----
var STATS: Dictionary
var KIN: Dictionary
var CARDS: Dictionary
var DECKS: Dictionary
var THEMES: Dictionary
var VOID: Dictionary
var BUILDS: Dictionary
var SPECS: Dictionary
var GIFTS: Dictionary
var RELICS: Dictionary
var TWISTS: Dictionary
var ELITES: Dictionary
var EVENTS: Dictionary
var BOSSTIP: Dictionary
var LADDER: Array
var RECRUITS: Array
var EARNED: Array
var GOALS: Array
var LOCKED := {}
var CLEAR := {}
var PLAIN := {}
var FRESH := {"back": 0, "planted": false, "tugged": false, "freed": false, "denounced": false, "thorn": 0, "healed": 0,
	"loose": false, "refunded": false, "played": 0, "steps": 0, "buff": 0, "echo": false}

# ---- the room being played; load_state(s) sets these ----
var MAP: Array = []
var DEEP := 0
var STEP := 0
var MOON := 0
var GLASS := 0
var INVOID := false
var BY := "" ## who is attacking right now, so a fallen unit knows what killed it
var grown := -1

# ---- dice. seed_for_tests(n) gives a repeatable sequence that the original JS can also produce ----
var _lcg := 0


func seed_for_tests(n: int) -> void:
	_lcg = n


func rnd() -> float:
	if _lcg:
		_lcg = (_lcg * 16807) % 2147483647
		return _lcg / 2147483647.0
	return randf()


func _init() -> void:
	var d: Dictionary = whole(JSON.parse_string(FileAccess.get_file_as_string("res://data/game.json")))
	STATS = d.STATS
	KIN = d.KIN
	CARDS = d.CARDS
	DECKS = d.DECKS
	THEMES = d.THEMES
	VOID = d.VOID
	BUILDS = d.BUILDS
	SPECS = d.SPECS
	GIFTS = d.GIFTS
	RELICS = d.RELICS
	TWISTS = d.TWISTS
	ELITES = d.ELITES
	EVENTS = d.EVENTS
	BOSSTIP = d.BOSSTIP
	LADDER = d.LADDER
	RECRUITS = d.RECRUITS
	EARNED = d.EARNED
	GOALS = d.GOALS
	_fill(STATS, {})
	# a missing reach on a helping card means it works at any distance; fixed 0 would be a real number
	_fill(CARDS, {"aid": 99, "fixed": -1})
	for g in GOALS:
		LOCKED[g.id] = true
	for p in SPOTS + [[8, 1], [8, 2], [8, 3], [8, 4], [8, 5], [7, 2], [7, 3], [7, 4], [7, 5]]:
		CLEAR[p[1] * W + p[0]] = true
	# the exported numbers are those of the first act
	for id in CARDS:
		var c = CARDS[id]
		if c.block or c.selfBlock or c.heal:
			PLAIN[id] = {"block": c.block, "selfBlock": c.selfBlock, "heal": c.heal, "text": c.text, "big": c.big}
	MAP = THEMES.rats.floors[0].maps[0]


## JSON has no whole numbers in Godot, so turn 3.0 back into 3
static func whole(v):
	if v is float and v == floorf(v):
		return int(v)
	if v is Array:
		for i in v.size():
			v[i] = whole(v[i])
	elif v is Dictionary:
		for k in v:
			v[k] = whole(v[k])
	return v


## give every entry of a table every key, so card.push works on cards that do not push
func _fill(table: Dictionary, special: Dictionary) -> void:
	var blank := {}
	for id in table:
		for k in table[id]:
			if blank.has(k):
				continue
			var v = table[id][k]
			blank[k] = false if v is bool else ("" if v is String else 0)
	blank.merge(special, true)
	for id in table:
		table[id].merge(blank)


# ---- small helpers ----
func shuffle(a: Array) -> Array:
	for i in range(a.size() - 1, 0, -1):
		var j := int(rnd() * (i + 1))
		var t = a[i]
		a[i] = a[j]
		a[j] = t
	return a


func pick_one(a: Array):
	var i := int(rnd() * a.size())
	return a[i] if a.size() else null


func span(a: int, b: int) -> int:
	return a + int(rnd() * (b - a + 1))


## a stable sort by a list of numbers per item, smallest first
static func sort_by(a: Array, key: Callable) -> Array:
	var rows := []
	for v in a:
		var k: Array = key.call(v)
		var i := rows.size()
		while i > 0 and _less(k, rows[i - 1][0]):
			i -= 1
		rows.insert(i, [k, v])
	var out := []
	for r in rows:
		out.append(r[1])
	return out


static func _less(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i] != b[i]:
			return a[i] < b[i]
	return false


static func first(a: Array):
	return a[0] if a.size() else null


static func clone(s: Dictionary) -> Dictionary:
	return s.duplicate(true)


func dist(a, b) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < W and y < H


func terrain(x: int, y: int) -> String:
	return MAP[y][x]


func is_wall(x: int, y: int) -> bool:
	var c: String = MAP[y][x]
	return c == "W" or c == "M"


func cell(p: int) -> Vector2i:
	return Vector2i(p % W, p / W)


func gap(p: int, q: int) -> int:
	return absi(p % W - q % W) + absi(p / W - q / W)


func alive(s: Dictionary, f := "") -> Array:
	var out := []
	for u in s.units:
		if u.hp > 0 and (f == "" or u.f == f):
			out.append(u)
	return out


func at(s: Dictionary, x: int, y: int):
	for u in s.units:
		if u.hp > 0 and u.x == x and u.y == y:
			return u
	return null


func rel(s: Dictionary, id: String) -> bool:
	return s.run.relics.has(id)


func tal(u: Dictionary, t: String) -> bool:
	return u.tal.has(t)


func hero(u: Dictionary) -> bool:
	return u.hand != null


func aimed(e: Dictionary) -> bool:
	return e.mark != null or e.prey != null


func missing(u: Dictionary) -> int:
	return STATS[u.t].hp - u.hp


func bare(id: String) -> String:
	return id.replace("+", "")


func max_hp(t: String, f: String) -> int:
	var st = STATS[t]
	if f == "you" or st.frail:
		return st.hp
	var by_floor: float = (1 + TOUGH[DEEP]) / 2 * (1.33 if STEP >= 5 else 1.0) if st.boss else TOUGH[DEEP]
	return int(floor(st.hp * (1.15 if STEP >= 1 else 1.0) * by_floor + 0.5))


func half(t: String) -> int:
	return int(ceil(max_hp(t, "rats") / 2.0))


# ---- the room ----
func place(run: Dictionary, f: int) -> Dictionary:
	var out: Dictionary
	if f > LAST:
		out = VOID.floors[f - LAST - 1].duplicate()
		var vb := "sleeper" if f == END else ""
		out.merge({"theme": "void", "art": VOID.art, "act": VOID.act, "elite": VOID.elite, "boss": vb, "depth": 3}, true)
		if vb:
			out.tip = "Final boss: the %s. %s" % [STATS[vb].name, BOSSTIP[vb]]
		return out
	var t: String = run.get("path", OLDPATH)[f >> 1]
	var th = THEMES[t]
	out = th.floors[f & 1].duplicate()
	var b: String = run.get("bosses", OLDBOSS)[f >> 1] if f & 1 else ""
	out.merge({"theme": t, "art": th.art, "act": th.act, "elite": th.elite, "boss": b, "depth": f >> 1}, true)
	if b:
		out.tip = "Boss: the %s. %s" % [STATS[b].name, BOSSTIP[b]]
	return out


## block and healing grow with depth, as enemy attacks do. The numbers and the words on the cards change together
func grow(d: int) -> void:
	if d == grown:
		return
	grown = d
	var blocks := RegEx.create_from_string("(?i)(blocks?(?: the next)? )(\\d+)")
	var heals := RegEx.create_from_string("(?i)(heals? )(\\d+)")
	for id in PLAIN:
		var c = CARDS[id]
		var o = PLAIN[id]
		var b: int = GROUPS[d] - GROUPS[0] if c.group else GUARDS[d] - GUARDS[0]
		var h: int = HEALS[d]
		if o.block:
			c.block = o.block + b
		if o.selfBlock:
			c.selfBlock = o.selfBlock + b
		if o.heal:
			c.heal = o.heal + h
		c.text = _raise(heals, _raise(blocks, o.text, b), h)
		c.big = _raise(heals, _raise(blocks, o.big, b), h)


func _raise(re: RegEx, text: String, by: int) -> String:
	var out := ""
	var from := 0
	for m in re.search_all(text):
		out += text.substr(from, m.get_start() - from) + m.get_string(1) + str(int(m.get_string(2)) + by)
		from = m.get_end()
	return out + text.substr(from)


func load_state(s: Dictionary) -> void:
	DEEP = mini(3, s.floor >> 1)
	grow(DEEP)
	INVOID = s.floor > LAST
	STEP = s.run.step
	MOON = 2 if s.twist == "moon" else (1 if s.twist == "shrine" else 0)
	GLASS = 1 if s.run.relics.has("glass") else 0
	if s.grid != null:
		MAP = s.grid
	else:
		MAP = place(s.run, s.floor).maps[s.map]
		if s.flip:
			MAP = MAP.duplicate()
			MAP.reverse()
	if s.wet.size():
		MAP = MAP.duplicate()
		for p in s.wet:
			var row: String = MAP[p / W]
			MAP[p / W] = row.substr(0, p % W) + "W" + row.substr(p % W + 1)


func spawn(s: Dictionary, t: String, x: int, y: int, f: String, extra := {}) -> Dictionary:
	var u := {"id": s.units.size(), "t": t, "x": x, "y": y, "f": f, "hp": max_hp(t, f),
		"blk": int(STATS[t].shieldup) if f == "rats" else 0, "moved": false, "mark": null, "prey": null,
		"acid": 0, "dot": 0, "expo": false, "open": false, "hobble": false, "hit": [], "hunt": null, "extra": [], "still": 0,
		"heat": 0, "beat": 0, "woke": false, "ph": 0, "done": 0, "cut": 0, "lash": false, "blink": false, "blinked": false,
		"rose": false, "gone": false, "fled": false, "slain": false, "struck": false, "scare": 0, "turned": false, "onto": null, "rigged": false,
		"elite": "", "champ": false, "sunk": false, "fed": 0, "raised": 0, "until": 0, "saved": false, "rang": false,
		"edge": 0, "debt": 0, "tal": [], "gift": "", "spec": "", "lvl": 0, "slot": null, "ap": 0,
		"draw": null, "hand": null, "disc": null, "used": null}
	u.merge(FRESH)
	u.merge(extra, true)
	s.units.append(u)
	return u


func open(s: Dictionary, x: int, y: int) -> bool:
	return inside(x, y) and (terrain(x, y) == "." or terrain(x, y) == "F") and at(s, x, y) == null


## your fighters, without a prisoner you are guarding
func crew(s: Dictionary) -> Array:
	return alive(s, "you").filter(func(u): return u.t != "captive" and u.t != "thrall")


func thralls(s: Dictionary) -> Array:
	return alive(s, "you").filter(func(u): return u.t == "thrall")


func captive(s: Dictionary):
	for u in s.units:
		if u.t == "captive":
			return u
	return null


func recruit(t: String) -> Dictionary:
	return {"t": t, "hp": STATS[t].hp, "deck": DECKS[t].duplicate(), "tal": [], "spec": "", "lvl": 1, "gift": ""}


# ---- rooms are drawn fresh: clumps of hazard, pillars and rubble, with the starting ground kept clear ----
func linked(g: Array) -> bool:
	var seen_ := {3 * W + 1: true}
	var q := [[1, 3]]
	while q.size():
		var p = q.pop_back()
		for d in DIRS:
			var x: int = p[0] + d[0]
			var y: int = p[1] + d[1]
			if inside(x, y) and g[y][x] != "W" and g[y][x] != "M" and not seen_.has(y * W + x):
				seen_[y * W + x] = true
				q.append([x, y])
	var n := 0
	for y in H:
		for x in W:
			if g[y][x] != "W" and g[y][x] != "M":
				n += 1
	return n == seen_.size()


func _blank_room() -> Array:
	var g := []
	for y in H:
		var row := []
		row.resize(W)
		row.fill(".")
		g.append(row)
	return g


func _rows(g: Array) -> Array:
	return g.map(func(r): return "".join(r))


func _count(g: Array, c: String) -> int:
	var n := 0
	for r in g:
		n += r.count(c)
	return n


func _put(g: Array, mirror: bool, x: int, y: int, c: String) -> void:
	for j in ([y, H - 1 - y] if mirror else [y]):
		if inside(x, j) and not CLEAR.has(j * W + x) and g[j][x] == ".":
			g[j][x] = c


func _clump(g: Array, mirror: bool, c: String, n: int, size: int) -> void:
	for i in n:
		var x := span(1, 8)
		var y := span(0, H - 1)
		for m in span(1, size):
			_put(g, mirror, x, y, c)
			var d = pick_one(DIRS)
			x += d[0]
			y += d[1]


func draw_room(boss: bool) -> Array:
	for k in 200:
		var g := _blank_room()
		var mirror := rnd() < 0.45
		_clump(g, mirror, "W", span(1 if mirror else 2, 2 if mirror else 3), 3)
		_clump(g, mirror, "M", span(1 if mirror else 2, 2 if mirror else 4), 1)
		_clump(g, mirror, "F", span(2, 3 if mirror else 5), 1)
		for c in "AST":
			var free_ := []
			for y in H:
				for x in range(3, 7):
					if g[y][x] == ".":
						free_.append([x, y])
			if free_.size():
				var p = pick_one(free_)
				g[p[1]][p[0]] = c
		var w := _count(g, "W")
		var m := _count(g, "M")
		if w >= 2 and w <= 9 and m >= 1 and m <= 7 and _count(g, "A") and _count(g, "S") and _count(g, "T") and linked(g):
			return _rows(g)
	return pick_one(THEMES.rats.floors[1 if boss else 0].maps)


## the void: single vortexes well apart, out in the middle, and fewer pillars
func draw_void() -> Array:
	while true:
		var g := _blank_room()
		var v := []
		var n := span(2, 3)
		var k := 0
		while v.size() < n and k < 40:
			var px := span(4, 6)
			var p := Vector2i(px, span(0, H - 1))
			if v.all(func(q): return dist(p, q) >= 3):
				v.append(p)
				g[p.y][p.x] = "W"
			k += 1
		for c in "AST":
			_void_put(g, v, c)
		for i in span(1, 3):
			_void_put(g, v, "M")
		for i in span(1, 3):
			_void_put(g, v, "F")
		if v.size() > 1 and _count(g, "A") and _count(g, "S") and _count(g, "T") and _count(g, "M") and linked(g):
			return _rows(g)
	return []


func _void_put(g: Array, v: Array, c: String) -> void:
	var free_ := []
	var gift := c in ["A", "S", "T"]
	for y in H:
		for x in range(2, 7):
			if g[y][x] == "." and not CLEAR.has(y * W + x) and not (gift and v.any(func(q): return dist(q, Vector2i(x, y)) == 1)):
				free_.append([x, y])
	if free_.size():
		var p = pick_one(free_)
		g[p[1]][p[0]] = c


# ---- doors ----
## a door is what waits behind it: line-up, room, and what is special about it
func door(run: Dictionary, floor_: int, x := {}, not_ := -1) -> Dictionary:
	var P := place(run, floor_)
	var old: bool = P.maps.size() > 0 and rnd() < 0.25
	var d := {"elite": false, "rescue": false, "twist": "", "event": "", "affix": "", "weak": false}
	d.flip = rnd() < 0.5
	d.map = int(rnd() * 2)
	d.grid = null
	if not old:
		d.grid = draw_void() if floor_ > LAST else draw_room(P.boss != "")
	d.group = pick_one([0, 1, 2].filter(func(g): return g != not_))
	d.merge(x, true)
	return d


func door_foes(run: Dictionary, floor_: int, d: Dictionary) -> Array:
	var P := place(run, floor_)
	var out: Array = P.groups[d.group].map(func(t): return P.boss if t == "BOSS" else t)
	if d.elite:
		out.append(P.elite)
	return out


## three doors: a plain fight, an elite, and something unusual
func roll_doors(s: Dictionary) -> Array:
	var r = s.run
	var f: int = s.floor + 1
	var a := door(r, f)
	if f == LAST or f == END:
		return [a, door(r, f, {"event": roll_event(r)}, a.group)]
	var odd: String = pick_one(["twist", "twist", "event", "twist" if f & 1 else "rescue"])
	var c: Dictionary
	if odd == "twist":
		c = {"twist": pick_one(TWISTS.keys().filter(func(t): return f <= LAST or t != "flood"))}
	elif odd == "event":
		c = {"event": roll_event(r)}
	else:
		c = {"rescue": true}
	var e := door(r, f, {"elite": true, "affix": pick_one(ELITES.keys())}, a.group)
	return [a, e, door(r, f, c)]


# ---- the map: each act is a first fight, three rows to choose a way through, and the boss ----
## one act's rows of stops. A stop: k is its kind, c its column (0-2), to the stops it leads to in the next
## row, d what waits there if it is a fight
func draw_map(run: Dictionary, a: int) -> Array:
	var f := a * 2
	var tries := 0
	while true:
		var rows := [[{"k": "fight", "c": 1, "to": []}]]
		for q in range(1, 4):
			var cols: Array = shuffle([[0, 1], [1, 2], [0, 2]])[0] if rnd() < 0.3 else [0, 1, 2]
			var row := []
			for c in cols:
				row.append({"k": _stop_kind(STOPS_IN[q]), "c": c, "to": []})
			rows.append(row)
		rows.append([{"k": "boss", "c": 1, "to": []}])
		rows[0][0].to = range(rows[1].size())
		for n in rows[3]:
			n.to = [0]
		# lines between rows only reach a neighbouring column and never cross
		for q in [1, 2]:
			var last := 0
			for i in rows[q].size():
				var near := []
				for j in rows[q + 1].size():
					if j >= last and absi(rows[q + 1][j].c - rows[q][i].c) <= 1:
						near.append(j)
				if near.is_empty():
					continue
				var most: int = near.size() if i == rows[q].size() - 1 else 1 + int(rnd() * mini(2, near.size()))
				rows[q][i].to = near.slice(0, most)
				last = rows[q][i].to[-1]
		tries += 1
		if tries <= 4000 and not _good_map(rows):
			continue
		var g := -1
		for q in rows.size():
			for n in rows[q]:
				if n.k == "event" or n.k == "camp":
					continue
				var x := {}
				if n.k == "elite":
					x = {"elite": true, "affix": pick_one(ELITES.keys())}
				elif n.k == "rescue":
					x = {"rescue": true}
				elif n.k == "fight" and q > 0 and rnd() < 0.45:
					x = {"twist": pick_one(TWISTS.keys())}
				n.d = door(run, f + 1 if n.k == "boss" else f, x, g)
				if n.k != "boss":
					g = n.d.group
		return rows
	return []


func _stop_kind(t: Dictionary) -> String:
	var sum := 0.0
	for k in t:
		sum += t[k]
	var n := rnd() * sum
	for k in t:
		n -= t[k]
		if n < 0:
			return k
	return "fight"


## every way through is different, and none is all fights, all camps or all elites
func _good_map(rows: Array) -> bool:
	var many := {"fight": 0, "elite": 0, "rescue": 0, "event": 0, "camp": 0}
	for q in range(1, 4):
		var led := []
		for n in rows[q - 1]:
			led.append_array(n.to)
		for i in rows[q].size():
			many[rows[q][i].k] += 1
			if rows[q][i].to.is_empty() or not led.has(i):
				return false
	if many.elite < 1 or many.camp < 1 or many.event < 1 or many.rescue > 1:
		return false
	for q in 3:
		for n in rows[q]:
			if n.to.size() > 1 and n.to.all(func(j): return rows[q + 1][j].k == rows[q + 1][n.to[0]].k):
				return false
	var ways := []
	_walk_map(rows, 1, rows[0][0].to, [], ways)
	var calm_ := false
	var hard := false
	for w in ways:
		var fights: int = w.filter(func(k): return COMBAT.has(k)).size()
		if fights > 2 or w.count("camp") > 1 or w.count("elite") > 1 or w.count("event") > 2:
			return false
		calm_ = calm_ or fights <= 1
		hard = hard or fights == 2
	return calm_ and hard


func _walk_map(rows: Array, q: int, to: Array, so_far: Array, out: Array) -> void:
	if q == 4:
		out.append(so_far)
		return
	for i in to:
		_walk_map(rows, q + 1, rows[q][i].to, so_far + [rows[q][i].k], out)


## a run from before the map, and a practice fight, have none and use doors
func has_map(run: Dictionary) -> bool:
	return run.get("map") is Array


func stop_at(run: Dictionary, p: Dictionary) -> Dictionary:
	return run.map[p.a][p.r][p.i]


## where you can go next. After a boss that is the first room of the next act
func ahead_on_map(run: Dictionary) -> Array:
	var p = run.at
	if p.r == 4:
		return [{"a": p.a + 1, "r": 0, "i": 0}] if p.a < 2 else []
	return stop_at(run, p).to.map(func(i): return {"a": p.a, "r": p.r + 1, "i": i})


func map_doors(run: Dictionary) -> Array:
	var out := []
	for p in ahead_on_map(run):
		var n := stop_at(run, p)
		var d: Dictionary = n.d.duplicate(true) if n.has("d") else {}
		d.stop = p
		d.k = n.k
		out.append(d)
	return out


func _arrive_at(run: Dictionary, p: Dictionary) -> void:
	run.at = p
	run.trail.append(p)


## rats never come last and the undead never come first
func roll_path() -> Array:
	while true:
		var p := shuffle(THEMES.keys()).slice(0, 3)
		if p[2] != "rats" and p[0] != "undead":
			return p
	return []


## a relic made for one group is only offered while that group is still ahead
func ahead(r: Dictionary, g: String) -> bool:
	if g == "":
		return true
	if g == "void":
		return r.get("rift", 0) and r.floor < END
	return r.floor < LAST and r.get("path", OLDPATH).slice((r.floor + 1) >> 1).has(g)


func new_relics(r: Dictionary, n: int) -> Array:
	var all := RELICS.keys().filter(func(k): return not RELICS[k].get("secret", false) and unlocked(r, k) and not r.relics.has(k) and ahead(r, RELICS[k].get("needs", "")))
	return shuffle(all).slice(0, n)


func unlocked(run: Dictionary, id: String) -> bool:
	return not LOCKED.has(bare(id)) or run.pool is String or run.pool.has(bare(id))


# ---- runs and fights ----
## a run opens with a choice of relic, before the first room
func new_run(step := 0, squad := ["paladin", "archer", "mage"], path := [], pool = [], rift := false) -> Dictionary:
	if path.is_empty():
		path = roll_path()
	var bosses := path.map(func(t): return pick_one(THEMES[t].bosses))
	var run := {"pool": pool, "step": step, "floor": 0, "relics": [], "path": path, "bosses": bosses,
		"squad": squad.map(recruit), "seen": [], "heard": false, "lost": false, "rift": rift, "drift": false, "practice": false}
	run.map = [0, 1, 2].map(func(a): return draw_map(run, a))
	run.at = {"a": 0, "r": 0, "i": 0}
	run.trail = [run.at]
	var s := new_fight(run, run.map[0][0][0].d)
	s.start = true
	s.offers = new_relics(run, 3).map(func(k): return {"relic": k})
	return s


func blank_fight(run: Dictionary) -> Dictionary:
	return {"v": 4, "run": run, "level": "hard" if run.step >= 2 else "normal", "floor": run.floor, "map": 0, "flip": false,
		"grid": null, "twist": "", "elite": false, "rescue": false, "drift": run.drift, "intro": true, "round": 1, "taken": {},
		"winner": "", "why": "", "units": [], "wet": [], "rot": null, "creep": [], "rocks": [], "soak": [], "fire": [], "graves": [],
		"bones": [], "traps": [], "late": [], "stalk": 0, "black": false, "once": {}, "toll": {}, "fell": [], "drowned": 0, "parried": 0,
		"from": null, "again": "", "casting": false, "sip": 0, "sung": false, "fed": false, "raised": false, "honed": false, "hooked": false,
		"coffin": false, "start": false, "offers": [], "queue": [], "picks": 1, "prize": "", "doors": null, "event": null, "through": 0,
		"beat": false, "double": false, "done": false, "cleared": false, "crossed": false, "healed": 0, "tallied": false, "lesson": null}


func new_fight(run: Dictionary, d = null) -> Dictionary:
	if d == null:
		d = door(run, run.floor)
	var P := place(run, run.floor)
	var s := blank_fight(run)
	s.map = d.map
	s.flip = d.grid == null and d.flip
	s.grid = d.grid
	s.twist = d.twist
	s.elite = d.elite
	s.rescue = d.rescue
	load_state(s)
	var n := 0
	for i in run.squad.size():
		var m = run.squad[i]
		if m.hp <= 0:
			continue
		var at_ = SPOTS[n]
		n += 1
		spawn(s, m.t, at_[0], at_[1], "you", {"hp": maxi(1, m.hp - 2) if rel(s, "pact") else m.hp,
			"blk": (6 if rel(s, "bell") else 0) + (3 if tal(m, "plated") else 0), "slot": i,
			"ap": ap_of(s) + (1 if m.gift == "hollow" else 0), "spec": m.spec, "lvl": m.lvl, "gift": m.gift,
			"draw": shuffle(m.deck.duplicate()), "hand": [], "disc": [], "used": [], "tal": m.tal.duplicate()})
	for i in P.groups[d.group].size():
		var t: String = P.groups[d.group][i]
		var q = P.at[i]
		spawn(s, P.boss if t == "BOSS" else t, q[0], H - 1 - q[1] if s.flip else q[1], "rats")
	# one enemy starts further forward, so round 1 already matters
	for e in s.units:
		if e.f == "rats" and not STATS[e.t].boss and not STATS[e.t].homing:
			for k in [2, 1]:
				if open(s, e.x - k, e.y):
					e.x -= k
					break
			break
	if s.rescue:
		for p in [[2, 3], [2, 4], [2, 2], [1, 1], [1, 5], [0, 3]]:
			if open(s, p[0], p[1]):
				spawn(s, "captive", p[0], p[1], "you")
				break
	for m in s.units: # the Necromancer never comes alone
		if m.t == "necromancer":
			for p in [[1, 0], [1, 1], [1, -1], [0, 1], [0, -1], [2, 0]]:
				if open(s, m.x + p[0], m.y + p[1]):
					spawn(s, "thrall", m.x + p[0], m.y + p[1], "you")
					break
			break
	if s.elite:
		var p = doorway(s)
		if p != null:
			var e := spawn(s, P.elite, p.x, p.y, "rats")
			e.elite = d.affix if d.affix else pick_one(ELITES.keys())
			if e.elite == "iron":
				e.blk = 5
	if STEP >= 3:
		var c = first(sort_by(alive(s, "rats").filter(func(e): return not STATS[e.t].boss), func(e): return [-e.hp, e.id]))
		if c != null:
			c.champ = true
			c.blk = maxi(c.blk, 3)
	if INVOID:
		s.rot = []
		var far := []
		for y in H:
			for x in range(4, W):
				if soil(x, y):
					far.append(y * W + x)
		while s.rot.size() < P.seed and far.size():
			var p = pick_one(far.filter(func(q): return s.rot.any(func(r): return gap(r, q) == 1)) if s.rot.size() > 1 else far)
			if p == null:
				break
			s.rot.append(p)
			far.erase(p)
	if d.weak:
		for e in alive(s, "rats"):
			e.hp = int(ceil(e.hp * 0.75))
	for u in crew(s):
		draw_cards(u, hand_for(s, u))
	for e in alive(s, "rats"):
		rat_plan(s, e.id, [])
	omens(s)
	if stalks(s):
		s.stalk = 2
	return s


# ---- the Choir: once a run at most, in an ordinary room after the first boss, something else comes in ----
func stalks(s: Dictionary) -> bool:
	return s.floor > 1 and s.floor < LAST and not (s.floor & 1) and not s.run.heard and s.twist == "" and not s.elite and not s.rescue and rnd() < STALK


func choir(s: Dictionary):
	for u in alive(s, "rats"):
		if u.t == "choir":
			return u
	return null


func heads(e: Dictionary) -> int:
	return int(ceil(e.hp * 4.0 / max_hp("choir", "rats")))


func dark(s: Dictionary) -> bool:
	return s.twist == "dark" or s.black


func hunted(s: Dictionary, e: Dictionary):
	if e.hunt == null:
		return null
	var u = s.units[e.hunt]
	return u if u.hp > 0 and dist(e, u) <= HUNT else null


## the hunting head's mark walks with its prey. Past HUNT tiles it loses the trail
func track(s: Dictionary, e: Dictionary) -> void:
	if e.mark == null:
		return
	var u = hunted(s, e)
	if u != null:
		e.mark = {"x": u.x, "y": u.y}


## losing an attack costs the Choir one voice; anyone else loses the whole thing
func quiet(o: Dictionary) -> void:
	if o.heat > 0:
		return
	o.hunt = null
	if o.t == "choir" and o.mark != null and o.extra.size() and heads(o) > 1:
		o.mark = o.extra.pop_front()
		o.still += 1
	else:
		o.mark = null
		o.prey = null


func nearest(you: Array, p) -> int:
	var n := 999
	for u in you:
		n = mini(n, dist(p, u))
	return n


## it is simply there when the light goes, about 4 tiles from your closest unit
func appear(s: Dictionary):
	var you := crew(s)
	var out := []
	for y in H:
		for x in W:
			if not is_wall(x, y) and at(s, x, y) == null:
				out.append(Vector2i(x, y))
	return first(sort_by(out, func(a): return [absi(nearest(you, a) - 4), -a.x, absi(a.y - 3)]))


func choir_plan(s: Dictionary, e: Dictionary) -> void:
	var you := crew(s)
	e.still = 0
	e.mark = null
	e.hunt = null
	e.extra = []
	if you.is_empty():
		return
	var now := nearest(you, e)
	if not e.hobble and now > 1:
		var steps := reach(s, e, 1).filter(func(p): return nearest(you, p) < now)
		var p = first(sort_by(steps, func(a): return [nearest(you, a), 1 if is_wall(a.x, a.y) else 0]))
		if p != null:
			e.x = p.x
			e.y = p.y
	e.hobble = false
	var on := shuffle(you.filter(func(u): return in_range(e, u)))
	if on.is_empty():
		on = shuffle(you.filter(func(u): return dist(e, u) <= HUNT))
	if on.is_empty():
		return
	var out := on.map(func(u): return {"x": u.x, "y": u.y})
	var beside := []
	for u in on:
		for d in DIRS:
			var t := {"x": u.x + d[0], "y": u.y + d[1]}
			if inside(t.x, t.y) and in_range(e, t) and terrain(t.x, t.y) != "M":
				beside.append(t)
	for t in shuffle(beside):
		if not out.has(t):
			out.append(t)
	out = out.slice(0, heads(e))
	e.mark = out[0]
	e.extra = out.slice(1)
	e.hunt = on[0].id


# ---- the void: corrupted ground (s.rot), where it goes next (s.creep), and vortexes that drag ----
func soil(x: int, y: int) -> bool:
	return inside(x, y) and not is_wall(x, y)


func on_rot(s: Dictionary, u) -> bool:
	return s.rot != null and s.rot.has(u.y * W + u.x)


func taint(s: Dictionary, x: int, y: int) -> void:
	if s.rot == null or not soil(x, y) or s.rot.has(y * W + x):
		return
	var o = at(s, x, y)
	if o == null or o.f != "you":
		s.rot.append(y * W + x)


func pull_of(s: Dictionary) -> int:
	if not INVOID:
		return 0
	return 2 + (1 if s.units.any(func(u): return STATS[u.t].dreams and u.woke) else 0)


## which way the nearest vortex would drag this unit when the round ends, or null
func drag(s: Dictionary, u: Dictionary):
	var st = STATS[u.t]
	var n := pull_of(s)
	if n == 0 or st.fly or st.heavy or u.t == "captive" or u.gift == "weightless" or u.hp <= 0:
		return null
	var v = null
	var vd := 99
	for y in H:
		for x in W:
			if terrain(x, y) == "W":
				var d := dist(u, Vector2i(x, y))
				if d <= n and d < vd:
					v = Vector2i(x, y)
					vd = d
	if v == null:
		return null
	var one := towards(u, v)
	var two := [0, signi(v.y - u.y)] if one[0] else [signi(v.x - u.x), 0]
	for d in [one, two]:
		if d[0] == 0 and d[1] == 0:
			continue
		var x: int = u.x + d[0]
		var y: int = u.y + d[1]
		if terrain(x, y) == "M" or at(s, x, y) != null:
			continue
		return {"a": d[0], "b": d[1], "x": x, "y": y, "d": vd, "falls": terrain(x, y) == "W"}
	return null


func swallow(s: Dictionary, u: Dictionary, x: int, y: int, log: Array) -> void:
	if clings(u):
		quiet(u)
		hurt(s, u, 8, log, "edge")
		return
	var from := [u.x, u.y]
	u.blk = 0
	u.x = x
	u.y = y
	u.gone = true
	hurt(s, u, 99, log, "drown")
	if u.hp > 0:
		u.x = from[0]
		u.y = from[1]
		u.gone = false


func void_round(s: Dictionary, log: Array) -> void:
	for e in alive(s, "rats"):
		if on_rot(s, e):
			heal(e, mini(2, max_hp(e.t, "rats") - e.hp), log)
	for u in crew(s):
		if u.gift == "blighted" and on_rot(s, u):
			heal(u, mini(4, missing(u)), log)
	for u in crew(s):
		if u.gift == "hollow" and u.hp > 1:
			u.hp -= 1
			log.append({"id": u.id, "x": u.x, "y": u.y, "n": 1, "blocked": 0, "why": "gift"})
	for u in crew(s):
		if u.gift != "blighted" and on_rot(s, u):
			var here: int = u.y * W + u.x
			var salt := rel(s, "salt")
			s.rot = s.rot.filter(func(p): return p != here and not (salt and gap(p, here) == 1))
			say(log, u, "cleanse")
	for p in s.creep:
		taint(s, p % W, p / W)
	s.creep = []
	for e in alive(s, "rats"):
		if STATS[e.t].trail:
			splat(s, e.x, e.y)
	var near := func(u):
		var d = drag(s, u)
		return 99 if d == null else d.d
	for u in sort_by(alive(s), func(u): return [near.call(u), u.id]):
		var d = drag(s, u)
		if d == null:
			continue
		if d.falls:
			swallow(s, u, d.x, d.y, log)
		else:
			u.x = d.x
			u.y = d.y
			say(log, u, "vortex")
			snap(s, u, log)
	check(s)


## corrupt a tile and the four around it
func splat(s: Dictionary, x: int, y: int) -> void:
	taint(s, x, y)
	for d in DIRS:
		taint(s, x + d[0], y + d[1])


func hand_for(s: Dictionary, u: Dictionary) -> int:
	return hand_of(s) - (1 if u.gift == "riven" else 0)


func ap_of(s: Dictionary) -> int:
	return AP + (1 if s.twist == "shrine" else 0) + (1 if rel(s, "pact") and s.round <= 3 else 0) + (2 if rel(s, "tincrown") and s.round < 2 else 0)


func hand_of(s: Dictionary) -> int:
	return HAND + (1 if rel(s, "lantern") else 0)


## what the room does next, always shown a turn ahead: rocks about to fall, tiles about to flood
func omens(s: Dictionary) -> void:
	s.rocks = []
	s.soak = []
	if s.twist == "cavein":
		var free_ := []
		for y in H:
			for x in W:
				if not is_wall(x, y):
					free_.append(y * W + x)
		var u = pick_one(crew(s))
		if u != null:
			s.rocks = [u.y * W + u.x]
			for p in shuffle(free_).slice(0, 4):
				if not s.rocks.has(p):
					s.rocks.append(p)
	if s.twist == "flood" and s.wet.size() < 10:
		var edge := []
		for y in H:
			for x in W:
				if (terrain(x, y) == "." or terrain(x, y) == "F") and Vector2i(x, y) != HOLE \
						and DIRS.any(func(d): return inside(x + d[0], y + d[1]) and terrain(x + d[0], y + d[1]) == "W") and _dry([y * W + x]):
					edge.append(y * W + x)
		if edge.size():
			var a: int = pick_one(edge)
			s.soak = [a]
			var two := edge.filter(func(p): return p != a and _dry([a, p]))
			if two.size():
				s.soak.append(pick_one(two))
	s.creep = []
	if s.rot != null:
		var P := place(s.run, s.floor)
		var all := []
		for y in H:
			for x in W:
				var p := y * W + x
				if soil(x, y) and not s.rot.has(p) and (s.rot.any(func(q): return gap(p, q) == 1) if s.rot.size() else x == W - 1):
					all.append(p)
		s.creep = shuffle(all).slice(0, maxi(0, mini(P.creep, P.cap - s.rot.size())))


## would the room still hang together with these tiles under water?
func _dry(tiles: Array) -> bool:
	var g := MAP.map(func(r): return Array(r.split("")))
	for q in tiles:
		g[q / W][q % W] = "W"
	return linked(g)


# ---- after a win: survivors catch their breath, then the prizes come one screen at a time ----
func settle(s: Dictionary) -> void:
	if s.lesson != null:
		return
	var r = s.run
	var h: int = 0 if s.twist == "shrine" else (2 if s.elite else 1) * BREATHER + (6 if rel(s, "cauldron") else 0)
	s.healed = h
	s.black = false
	for u in s.units:
		if u.slot != null:
			r.squad[u.slot].hp = mini(STATS[u.t].hp, u.hp + h) if u.hp > 0 else 0
	if s.floor == END or (s.floor == LAST and not r.rift):
		s.done = true
		return
	if s.floor == LAST:
		s.cleared = true # the win counts, whatever happens in the void
	var c0 = captive(s)
	var pays = TWISTS[s.twist].pays if s.twist else null
	s.queue = []
	if s.floor == 0 and r.squad.size() < MAXSQUAD:
		s.queue.append("recruit")
	if s.units.any(func(u): return STATS[u.t].boss) and s.floor < LAST:
		s.queue.append("spec" if r.squad.any(func(m): return m.spec == "") else "master")
	s.beat = s.elite and s.units.any(func(u): return u.elite != "" and u.hp <= 0 and not u.fled)
	if s.beat or (c0 != null and c0.hp > 0) or (pays != null and pays == "relic"):
		s.queue.append("relic")
	if s.units.any(func(u): return u.slain) and not rel(s, "voice"):
		s.queue.append("voice")
	s.queue.append("card")
	if pays != null and pays == "card":
		s.queue.append("card")
	next_prize(s)


func next_prize(s: Dictionary) -> void:
	var r = s.run
	s.picks = 1
	s.offers = []
	while s.queue.size() and s.offers.is_empty():
		var k: String = s.queue.pop_front()
		s.prize = k
		match k:
			"recruit":
				var able := RECRUITS.filter(func(t): return unlocked(r, t) and not r.squad.any(func(m): return m.t == t))
				s.offers = shuffle(able).slice(0, 2).map(func(t): return {"recruit": t})
			"spec":
				s.offers = [{"spec": true}]
			"master":
				if r.squad.any(func(m): return m.lvl < 3):
					s.offers = [{"master": true}]
			"voice":
				s.offers = [{"relic": "voice"}]
			"relic":
				s.offers = new_relics(r, 3).map(func(t): return {"relic": t})
			_:
				card_offers(s)
				if s.beat and not s.double:
					s.double = true
					s.picks = 2
	if s.offers.is_empty():
		s.doors = map_doors(s.run) if has_map(s.run) and s.floor < LAST else roll_doors(s)


## a new card for a unit, leaning towards the build it already has
func new_card(m: Dictionary, r: Dictionary) -> String:
	var b := {}
	for k in BUILDS[m.t]:
		b[k] = BUILDS[m.t][k].filter(func(c): return unlocked(r, c))
	var names := b.keys()
	var n := names.map(func(k):
		if m.spec:
			return 8 if k == m.spec else 2
		return 1 + 2 * m.deck.filter(func(c): return b[k].has(bare(c)) and not DECKS[m.t].has(bare(c))).size())
	var k: String = names[0] if rnd() * (n[0] + n[1]) < n[0] else names[1]
	var fresh: Array = b[k].filter(func(c): return not m.deck.has(c) and not m.deck.has(c + "+"))
	return pick_one(fresh if fresh.size() else b[k])


func card_offers(s: Dictionary) -> void:
	var r = s.run
	var x := 1 if rel(s, "dice") else 0
	var slots := shuffle(range(r.squad.size()))
	var seen_ := {}
	for i in 3 + x:
		var slot: int = slots[i % slots.size()]
		var c := new_card(r.squad[slot], r)
		if not seen_.has(str(slot) + c):
			seen_[str(slot) + c] = true
			s.offers.append({"slot": slot, "card": c})
	for i in 1 + x:
		var slot: int = slots[(slots.size() - 1 - i + slots.size()) % slots.size()]
		var c = pick_one(plain_cards(r.squad[slot]))
		if c != null:
			s.offers.append({"slot": slot, "up": c})
	s.offers.append({"rest": true})


func plain_cards(m: Dictionary) -> Array:
	return m.deck.filter(func(c): return not c.ends_with("+"))


## step through the rift
func cross(s: Dictionary) -> Dictionary:
	s.crossed = true
	s.doors = null
	s.queue = []
	s.prize = "gift"
	s.picks = 1
	var live := shuffle(range(s.run.squad.size()).filter(func(i): return s.run.squad[i].hp > 0))
	var g := shuffle(GIFTS.keys())
	s.offers = []
	for i in 3:
		s.offers.append({"slot": live[i % live.size()], "gift": g[i]})
	s.offers.append({"refuse": true})
	return s


## at the rift: take the win and go home
func leave(s: Dictionary) -> Dictionary:
	if s.cleared and s.doors != null:
		s.done = true
		s.doors = null
	return s


func patch(m: Dictionary) -> int:
	return int(ceil(STATS[m.t].hp / 2.0))


func spec_of(m: Dictionary):
	return SPECS[m.t][m.spec] if m.spec else null


func title_of(m: Dictionary) -> String:
	return SPECS[m.t][m.spec].title if m.spec else STATS[m.t].name


func specialize(m: Dictionary, b: String) -> void:
	m.spec = b
	m.lvl = 2
	for t in SPECS[m.t][b].gives[0]:
		if not m.tal.has(t):
			m.tal.append(t)
	m.deck.append(SPECS[m.t][b].card)


func master(m: Dictionary) -> void:
	m.lvl = 3
	for t in spec_of(m).gives[1]:
		if not m.tal.has(t):
			m.tal.append(t)


func build_of(t: String, id: String) -> String:
	for b in BUILDS[t]:
		if BUILDS[t][b].has(bare(id)) or SPECS[t][b].card == bare(id):
			return b
	return ""


## take prize i. out: which card the new one replaces (null = just add it), or for a boss prize one build per unit
func take(s: Dictionary, i: int, out = null) -> Dictionary:
	if i < 0 or i >= s.offers.size():
		return s
	var o = s.offers[i]
	var r = s.run
	var m = r.squad[o.slot] if o.has("slot") else null
	if s.start:
		r.relics.append(o.relic)
		var next := clone(r)
		return new_fight(next, next.map[0][0][0].d if has_map(next) else null)
	if o.has("card"):
		var k: int = m.deck.find(out) if out is String else -1
		if k >= 0:
			m.deck.remove_at(k)
		m.deck.append(o.card)
	elif o.has("up"):
		m.deck[m.deck.find(o.up)] += "+"
	elif o.has("spec"):
		for j in r.squad.size():
			var q = r.squad[j]
			if q.spec == "":
				var want = out[j] if out is Array and j < out.size() else null
				specialize(q, want if want != null and SPECS[q.t].has(want) else pick_one(SPECS[q.t].keys()))
	elif o.has("master"):
		for q in r.squad:
			if q.spec and q.lvl < 3:
				master(q)
	elif o.has("gift"):
		m.gift = o.gift
	elif o.has("refuse"):
		pass
	elif o.has("relic"):
		r.relics.append(o.relic)
	elif o.has("recruit"):
		r.squad.append(recruit(o.recruit))
		for q in r.squad:
			if q.hp <= 0:
				q.hp = patch(q)
	else:
		for q in r.squad:
			q.hp = STATS[q.t].hp if q.hp > 0 else patch(q)
	s.picks -= 1
	s.offers.remove_at(i)
	if not o.has("card") and not o.has("up") and not o.has("rest"):
		s.picks = 0
	if s.picks <= 0 or s.offers.is_empty():
		next_prize(s)
	return s


# ---- event rooms: a gamble on the way to an ordinary fight ----
func roll_event(r: Dictionary) -> String:
	var e = pick_one(EVENTS.keys().filter(func(k): return not r.seen.has(k) and (k != "camp" or not has_map(r))))
	return e if e != null else "camp"


func _unique(a: Array) -> Array:
	var out := []
	for v in a:
		if not out.has(v):
			out.append(v)
	return out


## builds the choices with everything spelled out, so nothing is hidden except the dice
func event_room(run: Dictionary, id: String) -> Dictionary:
	var live := []
	for i in run.squad.size():
		if run.squad[i].hp > 0:
			live.append({"m": run.squad[i], "slot": i})
	var o := []
	var relic = first(new_relics(run, 1))
	match id:
		"altar":
			if relic != null:
				o.append({"label": "Give blood", "text": "Everyone loses 5 HP (never the last). Gain a relic: %s. %s" % [RELICS[relic].name, RELICS[relic].text],
					"fx": [["hurtAll", 5], ["relic", relic]], "end": "The bowl fills, and the humming stops."})
		"trader":
			for v in shuffle(live).slice(0, 2):
				var m = v.m
				var b = pick_one(SPECS[m.t].keys().filter(func(k): return k != m.spec and not m.deck.has(SPECS[m.t][k].card) and not m.deck.has(SPECS[m.t][k].card + "+")))
				var own = spec_of(m).card if m.spec else ""
				var c = pick_one(m.deck.filter(func(k): return k != own))
				if b != null and m.deck.size() > 4:
					var t: String = SPECS[m.t][b].card
					o.append({"label": "Trade the %s's %s" % [STATS[m.t].name, CARDS[c].name],
						"text": "Lose the card for good. Learn %s, the signature card of the %s. %s" % [CARDS[t].name, SPECS[m.t][b].title, CARDS[t].text],
						"fx": [["lose", v.slot, c], ["add", v.slot, t]], "end": "The trader folds your card into a sleeve and is gone."})
		"forge":
			for v in shuffle(live).slice(0, 3):
				var c := shuffle(_unique(plain_cards(v.m))).slice(0, 2)
				if c.size() == 2 and v.m.hp > 5:
					o.append({"label": "Send the " + STATS[v.m.t].name, "text": "It loses 5 HP and upgrades %s and %s." % [CARDS[c[0]].name, CARDS[c[1]].name],
						"fx": [["hurt", v.slot, 5], ["up", v.slot, c[0]], ["up", v.slot, c[1]]], "end": "Burned hands, better steel."})
		"dice":
			o.append({"label": "Roll", "text": "Even odds: everyone heals fully, or everyone loses 4 HP (never the last).", "fx": [],
				"odds": [{"fx": [["healAll", 99]], "end": "Double sixes. The skeletons applaud and patch you up."},
					{"fx": [["hurtAll", 4]], "end": "Snake eyes. They take their winnings in blood."}]})
		"mirror":
			for v in shuffle(live).slice(0, 3):
				var c: String = pick_one(_unique(v.m.deck))
				o.append({"label": "Copy the %s's %s" % [STATS[v.m.t].name, CARDS[c].name], "text": "Add a second one to its deck. " + CARDS[c].text,
					"fx": [["add", v.slot, c]], "end": "The reflection hands it over and goes still."})
		"camp":
			o.append({"label": "Sleep", "text": "Everyone heals 10 HP." + (" The fallen come back with half their HP." if run.squad.any(func(m): return m.hp <= 0) else ""), "fx": [["mend", 10]], "end": "You wake to cold ashes and warm hands."})
			var words := []
			var fx := []
			for v in shuffle(live).slice(0, 2):
				var c = pick_one(plain_cards(v.m))
				if c != null:
					words.append("the %s's %s" % [STATS[v.m.t].name, CARDS[c].name])
					fx.append(["up", v.slot, c])
			if fx.size():
				o.append({"label": "Train", "text": "Upgrade " + " and ".join(words) + ".", "fx": fx, "end": "An hour of practice by firelight."})
		"library":
			for v in shuffle(live).slice(0, 3):
				var c := new_card(v.m, run)
				o.append({"label": "Teach the %s %s" % [STATS[v.m.t].name, CARDS[c].name], "text": "Adds it to its deck. Costs %d. %s" % [CARDS[c].cost, CARDS[c].text],
					"fx": [["add", v.slot, c]], "end": "An hour of reading by torchlight, and one good page."})
		"well":
			var have = pick_one(run.relics.filter(func(k): return not RELICS[k].get("secret", false)))
			var two := new_relics(run, 2)
			if have != null and two.size() == 2:
				o.append({"label": "Throw in the " + RELICS[have].name,
					"text": "Lose it, and 3 HP each (never the last). Gain two relics: " + " ".join(two.map(func(k): return "%s. %s" % [RELICS[k].name, RELICS[k].text])),
					"fx": [["toss", have], ["hurtAll", 3], ["relic", two[0]], ["relic", two[1]]], "end": "A long silence, then two splashes. Upwards."})
		"sleepers":
			o.append({"label": "Strike first", "text": "Everyone loses 3 HP rushing in (never the last). Every enemy in the next room starts with a quarter less HP.",
				"fx": [["hurtAll", 3], ["weak"]], "end": "Half of them never reach their weapons."})
		"chest":
			if relic != null:
				o.append({"label": "Open it", "text": "Gain a relic: %s. %s The noise makes the next fight an elite one." % [RELICS[relic].name, RELICS[relic].text],
					"fx": [["relic", relic], ["elite"]], "end": "The lid shrieks. Something large answers."})
	if id != "camp" or o.is_empty():
		o.append({"label": "Walk on", "text": "Nothing gained, nothing lost.", "fx": []})
	return {"id": id, "options": o, "end": ""}


func enter(s: Dictionary, i: int) -> Dictionary:
	if s.doors == null or i >= s.doors.size():
		return s
	var d = s.doors[i]
	var r := clone(s.run)
	if d.has("stop"):
		if d.k == "event" or d.k == "camp":
			s.event = event_room(s.run, "camp" if d.k == "camp" else roll_event(s.run))
			s.through = i
			return s
		var room: Dictionary = d.duplicate(true)
		room.erase("stop")
		room.erase("k")
		room.merge(r.get("next", {}), true) # what a chest or a sleeping patrol left behind
		r.erase("next")
		_arrive_at(r, d.stop.duplicate())
		r.floor = d.stop.a * 2 + (1 if d.k == "boss" else 0)
		return new_fight(r, room)
	r.floor = s.floor + 1
	if d.event:
		s.event = event_room(s.run, d.event)
		s.through = i
		return s
	return new_fight(r, d)


## choose option k of the event; the result is shown before the fight begins
func decide(s: Dictionary, k: int) -> Dictionary:
	if s.event == null or k >= s.event.options.size() or s.event.end:
		return s
	var o = s.event.options[k]
	var r = s.run
	var d = s.doors[s.through]
	var got = pick_one(o.odds) if o.has("odds") else o
	r.seen.append(s.event.id)
	for f in got.fx:
		match f[0]:
			"hurtAll":
				for m in r.squad:
					if m.hp > 0:
						m.hp = maxi(1, m.hp - f[1])
			"healAll":
				for m in r.squad:
					if m.hp > 0:
						m.hp = mini(STATS[m.t].hp, m.hp + f[1])
			"hurt":
				r.squad[f[1]].hp = maxi(1, r.squad[f[1]].hp - f[2])
			"relic":
				r.relics.append(f[1])
			"lose":
				r.squad[f[1]].deck.remove_at(r.squad[f[1]].deck.find(f[2]))
			"add":
				r.squad[f[1]].deck.append(f[2])
			"up":
				var deck = r.squad[f[1]].deck
				deck[deck.find(f[2])] += "+"
			"mend":
				for m in r.squad:
					m.hp = mini(STATS[m.t].hp, m.hp + f[1]) if m.hp > 0 else patch(m)
			"elite", "weak":
				if d.has("stop"):
					r.next = r.get("next", {})
					r.next[f[0]] = true
				else:
					d[f[0]] = true
			"toss":
				r.relics.erase(f[1])
	s.event.end = got.get("end", "You move on.")
	return s


## after an event: back to the map, or into the fight behind the door
func onward(s: Dictionary) -> Dictionary:
	if s.doors[s.through].has("stop"):
		_arrive_at(s.run, s.doors[s.through].stop.duplicate())
		s.event = null
		s.doors = map_doors(s.run)
		return s
	var d = s.doors[s.through].duplicate(true)
	var r := clone(s.run)
	r.floor = s.floor + 1
	d.event = ""
	return new_fight(r, d)


func draw_cards(u: Dictionary, n: int) -> void:
	for i in n:
		if u.draw.is_empty():
			if u.disc.is_empty():
				return
			u.draw = shuffle(u.disc)
			u.disc = []
		u.hand.append(u.draw.pop_back())


# ---- moving ----
func move_of(s: Dictionary, u: Dictionary) -> int:
	var n: int = STATS[u.t].move
	if hero(u):
		n += (1 if rel(s, "feather") else 0) + (1 if tal(u, "outrider") else 0) + (1 if tal(u, "outrider2") else 0) + (2 if u.gift == "weightless" else 0)
	return n


## tiles this unit can stop on; allies can be walked through, enemies only by flyers
func reach(s: Dictionary, u: Dictionary, mv := -1) -> Array:
	if mv < 0:
		mv = move_of(s, u)
	if u.hobble:
		mv = 0
	var st = STATS[u.t]
	if st.burrows and not u.hobble:
		var under := [Vector2i(u.x, u.y)]
		for p in s.rot if s.rot != null else []:
			if at(s, p % W, p / W) == null:
				under.append(cell(p))
		return under
	var who := {}
	for o in s.units:
		if o.hp > 0 and not who.has(o.y * W + o.x):
			who[o.y * W + o.x] = o
	var best := {u.y * W + u.x: 0}
	var q := [u.y * W + u.x]
	var head := 0
	while head < q.size():
		var here: int = q[head]
		head += 1
		for d in DIRS:
			var i: int = here % W + d[0]
			var j: int = here / W + d[1]
			if not inside(i, j):
				continue
			var k: String = MAP[j][i]
			if not st.fly and (k == "W" or (k == "M" and not st.hill)):
				continue
			var p := j * W + i
			var o = who.get(p)
			if o != null and o.f != u.f and not st.fly:
				continue
			var c: int = best[here] + (2 if not st.fly and (k == "F" or k == "M") else 1)
			if c <= mv and c < best.get(p, 99):
				best[p] = c
				q.append(p)
	var out := []
	for p in best:
		if not who.has(p) or is_same(who[p], u):
			out.append(cell(p))
	return out


## one-time pickups, for your side only; each stays lit until it can do something
func pick_up(s: Dictionary, u: Dictionary, log: Array) -> void:
	var c := terrain(u.x, u.y)
	if not c in ["A", "S", "T"] or s.taken.has(c):
		return
	if c == "A":
		u.buff += 4
		say(log, u, "buff", 4)
	elif c == "S":
		if missing(u) <= 0:
			return
		heal(u, mini(6, missing(u)), log)
	else:
		var near := alive(s, "rats").filter(func(e): return dist(e, u) <= 3)
		if near.is_empty():
			return
		for e in near:
			hurt(s, e, 3, log, "rune")
	if rel(s, "chalk") and not s.once.has(c):
		s.once[c] = true
	else:
		s.taken[c] = true
	if s.rot != null:
		var n: int = s.rot.size()
		s.rot = s.rot.filter(func(p): return dist(u, cell(p)) > 2)
		if s.rot.size() < n:
			say(log, u, "cleanse")
	check(s)


## a net holds while the Snarer is alive, aiming and in range; a card that grants a move slips it
func rooted(s: Dictionary, u: Dictionary) -> bool:
	if u.loose:
		return false
	for e in s.units:
		if e.hp > 0 and STATS[e.t].web and e.prey == u.id and threatens(e, s):
			return true
	return false


func can_move(s: Dictionary, u: Dictionary) -> bool:
	return u.t != "captive" and u.t != "thrall" and not u.moved and not rooted(s, u)


## returns the log, or null if it cannot go there
func move_unit(s: Dictionary, id: int, x: int, y: int):
	var u = s.units[id]
	if not can_move(s, u) or not reach(s, u).has(Vector2i(x, y)):
		return null
	u.steps += dist(u, Vector2i(x, y))
	u.x = x
	u.y = y
	u.moved = true
	var log := []
	pick_up(s, u, log)
	return log


# ---- the Necromancer's dead ----
func keep(s: Dictionary) -> int:
	var n := 3
	for u in s.units:
		if u.t == "necromancer" and hero(u):
			n = maxi(n, 5 if tal(u, "horde2") else (4 if tal(u, "horde") else 3))
	return n


func bite(s: Dictionary) -> int:
	var n := 0
	for u in crew(s):
		n = maxi(n, 2 if tal(u, "horde2") else (1 if tal(u, "horde") else 0))
	return 2 + DEEP + n


func dead(s: Dictionary, p: int) -> bool:
	return s.bones.has(p) or s.graves.any(func(g): return g.y * W + g.x == p and s.units[g.id].hp <= 0)


func all_dead(s: Dictionary) -> Array:
	var out: Array = s.bones.duplicate()
	for g in s.graves:
		if s.units[g.id].hp <= 0:
			out.append(g.y * W + g.x)
	return _unique(out)


func clear_dead(s: Dictionary, p: int) -> void:
	if s.bones.has(p):
		s.bones = s.bones.filter(func(q): return q != p)
		for u in s.units: # whoever lay here is used up, so the Lich cannot raise it as well
			if u.f == "rats" and u.hp <= 0 and u.y * W + u.x == p:
				u.gone = true
	for g in s.graves:
		if g.y * W + g.x == p:
			s.units[g.id].gone = true
	s.graves = s.graves.filter(func(g): return g.y * W + g.x != p)


func raise_at(s: Dictionary, p: int, log: Array) -> bool:
	if thralls(s).size() >= keep(s) or not open(s, p % W, p / W):
		return false
	clear_dead(s, p)
	say(log, spawn(s, "thrall", p % W, p / W, "you"), "raised")
	return true


## where a thrall would stand to hit e, or null if it cannot get there
func charge(s: Dictionary, t: Dictionary, e: Dictionary):
	if dist(t, e) == 1:
		return Vector2i(t.x, t.y)
	return first(sort_by(reach(s, t).filter(func(p): return dist(p, e) == 1), func(a): return [dist(a, t), a.x, a.y]))


func near_dead(s: Dictionary, u: Dictionary) -> Array:
	return sort_by(all_dead(s).filter(func(p): return dist(u, cell(p)) <= 4 and open(s, p % W, p / W)), func(p): return [dist(u, cell(p)), p])


# ---- damage ----
func say(log: Array, u: Dictionary, what: String, v = true) -> void:
	log.append({"id": u.id, "x": u.x, "y": u.y, what: v})


func heal(u: Dictionary, n: int, log: Array) -> void:
	if n > 0:
		u.hp += n
		say(log, u, "heal", n)


func cover(u) -> int:
	return 1 if not STATS[u.t].fly and terrain(u.x, u.y) == "F" else 0


func shield(s: Dictionary, u: Dictionary) -> int:
	for o in alive(s, u.f):
		if o.t == "paladin" and not is_same(o, u) and dist(o, u) == 1:
			return 3 if tal(o, "aegis") else (2 if tal(o, "ward2") else 1)
	return 0


func swarm(s: Dictionary, e: Dictionary, u: Dictionary) -> int:
	if not STATS[e.t].swarm:
		return 0
	var n := 0
	for o in alive(s, "rats"):
		if not is_same(o, e) and STATS[o.t].swarm and dist(o, u) == 1:
			n += 2 if o.t == "ratking" else 1
	return mini(3, n)


## comrades standing shoulder to shoulder
func line(s: Dictionary, u: Dictionary) -> Array:
	if u.f != "rats" or u.hp <= 0 or STATS[u.t].kin != "company":
		return []
	var foes := alive(s, "rats")
	var far := 2 if foes.any(func(m): return m.t == "courtmage") else 1
	return foes.filter(func(o): return not is_same(o, u) and STATS[o.t].kin == "company" and dist(o, u) <= far)


## a rat that panics loses its attack, unless a Rat Priest is near
func panic(s: Dictionary, o: Dictionary, log: Array) -> void:
	if o.hp <= 0 or STATS[o.t].kin != "rats" or STATS[o.t].boss or not aimed(o):
		return
	if alive(s, "rats").any(func(p): return p.t == "ratpriest" and dist(p, o) <= 2):
		return
	o.mark = null
	o.prey = null
	say(log, o, "panic")
	if rel(s, "terrier"):
		hurt(s, o, 3, log, "panic")


func escort(s: Dictionary, e: Dictionary) -> bool:
	return alive(s, "rats").filter(func(o): return not is_same(o, e) and o.t != "choir").size() > 1


## while two others stand, plain attacks on this boss do half
func guarded(s: Dictionary, e: Dictionary) -> bool:
	return STATS[e.t].guarded and not e.rose and escort(s, e)


## too strong to lose to a pit
func clings(e: Dictionary) -> bool:
	return e.f == "rats" and (STATS[e.t].boss or e.elite != "" or e.champ)


func beside_open(s: Dictionary, b: Dictionary):
	for d in DIRS:
		var x: int = b.x + d[0]
		var y: int = b.y + d[1]
		if soil(x, y) and at(s, x, y) == null:
			return Vector2i(x, y)
	return null


func call_in(s: Dictionary, b: Dictionary, t: String, log: Array):
	var p = beside_open(s, b)
	if p == null:
		return null
	var d := spawn(s, t, p.x, p.y, "rats")
	say(log, d, "call")
	return d


func flee(s: Dictionary, b: Dictionary, ok := Callable()) -> void:
	var you := alive(s, "you")
	if you.is_empty():
		return
	var spots := reach(s, b)
	if ok.is_valid():
		spots = spots.filter(ok)
	var p = first(sort_by(spots, func(q): return [-nearest(you, q), -q.x, q.y]))
	if p != null and nearest(you, p) > nearest(you, b):
		b.x = p.x
		b.y = p.y


## what a wounded boss does on the spot. u: whose card did it, or null when the round itself did
func rouse(s: Dictionary, u, log: Array) -> void:
	for b in alive(s, "rats").filter(func(o): return STATS[o.t].boss):
		var st = STATS[b.t]
		while b.done < b.ph:
			b.done += 1
			var x: int = b.x
			var y: int = b.y
			if b.t == "ratking":
				for i in 2:
					var d = call_in(s, b, "gnawer", log)
					if d != null and u != null:
						var near = first(sort_by(crew(s), func(p): return [dist(p, d), p.id]))
						if near != null:
							d.prey = near.id
				flee(s, b)
				if b.x != x or b.y != y:
					say(log, b, "flees")
			else:
				b.woke = true
				b.blk += 12
				say(log, b, "wakes")
				say(log, b, "block", 12)
				for o in crew(s):
					for d in DIRS:
						taint(s, o.x + d[0], o.y + d[1])
				if alive(s, "rats").size() < CROWD:
					call_in(s, b, st.calls, log)
		if b.blink:
			b.blink = false
			if u != null:
				var here := terrain(b.x, b.y)
				var can := alive(s, "rats").filter(func(o): return not is_same(o, b) and not STATS[o.t].heavy and (STATS[o.t].fly or (here != "M" and not (clings(o) and here == "W"))))
				var o = first(sort_by(can, func(p): return [-dist(p, u), p.id]))
				if o != null:
					var x: int = b.x
					var y: int = b.y
					b.x = o.x
					b.y = o.y
					o.x = x
					o.y = y
					if b.prey != null and u.hp > 0:
						b.prey = u.id
					say(log, b, "blinks")
					if terrain(o.x, o.y) == "W" and not STATS[o.t].fly:
						swallow(s, o, o.x, o.y, log)
		if b.lash:
			b.lash = false
			if u == null or not st.lash:
				continue
			say(log, b, "lash")
			var was := BY
			BY = st.name
			var row: int = u.y
			for o in (alive(s).filter(func(o): return not is_same(o, b) and o.y == row) if b.t == "dragon" else [u]):
				if o.hp > 0:
					var k: int = o.blk
					var d := hurt(s, o, foe_damage(s, b, o), log)
					parry(s, b, o, d, k, log)
					sting(s, b, o, d, log)
			BY = was
			if b.hp <= 0:
				continue
			var x: int = b.x
			var y: int = b.y
			flee(s, b, func(p):
				if b.mark == null or b.t == "dragon":
					return true
				var g = b.duplicate()
				g.x = p.x
				g.y = p.y
				return hits_tile(mark_tiles(g), b.mark))
			if b.x != x or b.y != y:
				say(log, b, "flees")


func hits_tile(tiles: Array, m) -> bool:
	for t in tiles:
		if t.x == m.x and t.y == m.y:
			return true
	return false


## which hits the Iron Marshal turns aside this round
func stance(s: Dictionary) -> String:
	return "near" if s.round % 2 else "far"


## a boss in parts stops a hit at each part: the HP it stops at next, or 0
func _part_stop(u: Dictionary) -> int:
	var k: int = STATS[u.t].parts if u.f == "rats" else 0
	if k == 0 or u.ph >= k - 1:
		return 0
	return max_hp(u.t, "rats") * (k - 1 - u.ph) / k


func hurt(s: Dictionary, u: Dictionary, n: int, log: Array, why := "", pierce := false) -> int:
	var st = STATS[u.t]
	var foe: bool = u.f == "rats"
	var lit: bool = foe and (u.dot > 0 or why == "burn")
	if st.armor and n < 90 and why != "burn":
		n = maxi(1, n - st.armor)
	if n > 1 and not LOOSE.has(why) and line(s, u).size():
		n = maxi(1, n - 2)
	if n > 1 and n < 90 and not LOOSE.has(why):
		if guarded(s, u) or (st.stance and s.from != null and stance(s) == ("near" if s.from <= 1 else "far")):
			n = int(ceil(n / 2.0))
	var b := 0 if pierce else mini(u.blk, n)
	u.blk -= b
	var d: int = mini(u.hp, (1 if n > b and not u.struck else 0) if u.t == "captive" else n - b)
	if hero(u) and d >= u.hp and rel(s, "coffin") and not s.coffin:
		s.coffin = true
		d = u.hp - 1
		say(log, u, "spared")
	if hero(u) and d >= u.hp and u.hp > 0 and tal(u, "undying") and not u.saved and n < 90:
		u.saved = true
		d = u.hp - 1
		say(log, u, "spared")
	while _part_stop(u) and u.hp <= _part_stop(u):
		u.ph += 1
		u.done = u.ph
	var stop := _part_stop(u)
	if stop and u.hp - d <= stop:
		d = maxi(0, u.hp - stop)
		u.ph += 1
	var sang := heads(u) if u.t == "choir" else 0
	u.hp -= d
	if foe and st.lash and u.hp > 0:
		var m := float(max_hp(u.t, "rats"))
		var k := 2 if u.hp <= m / 3 else (1 if u.hp <= m * 2 / 3 else 0)
		if k > u.cut:
			u.cut = k
			if s.casting:
				u.lash = true
	if d and u.t == "captive":
		u.struck = true
	log.append({"id": u.id, "x": u.x, "y": u.y, "n": d, "blocked": b, "why": why})
	if hero(u) and d:
		var k := BY if BY else (why if why else "riposte")
		s.toll[k] = s.toll.get(k, 0) + d
	if why == "drown" and foe and u.hp <= 0:
		s.drowned += 1
	if u.heat > 0 and d:
		u.heat -= d
		if u.heat <= 0 or u.hp <= 0:
			u.heat = 0
			u.mark = null
			u.prey = null
			if u.hp > 0:
				u.expo = true
				say(log, u, "cracks")
	if u.hp <= 0 and foe and u.acid and crew(s).any(func(m): return tal(m, "acidspill")):
		for o in alive(s, "rats"):
			if not is_same(o, u) and dist(o, u) == 1:
				o.acid = mini(4, o.acid + u.acid)
				say(log, o, "acid", o.acid)
	if sang:
		if u.hp <= 0:
			u.gone = true
			u.slain = true
		elif heads(u) < sang:
			say(log, u, "silence")
	if u.hp <= 0 and foe and BY == "" and not s.sung and s.casting and rel(s, "voice"):
		s.sung = true
		for o in alive(s, "rats"):
			if not is_same(o, u) and dist(o, u) <= 2 and not STATS[o.t].boss and aimed(o):
				quiet(o)
				say(log, o, "stun")
	if u.t == "ratking" and u.hp > 0:
		var m := float(max_hp("ratking", "rats"))
		var k := 2 if u.hp <= m / 3 else (1 if u.hp <= m * 2 / 3 else 0)
		if k > u.scare:
			u.scare = k
			for o in alive(s, "rats"):
				if not is_same(o, u):
					panic(s, o, log)
	if why == "bump" and foe and u.hp > 0 and not s.hooked and rel(s, "hook") and aimed(u):
		s.hooked = true
		quiet(u)
		say(log, u, "stun")
	if u.hp <= 0:
		u.mark = null
		u.prey = null
		u.dot = 0
		if hero(u):
			s.fell.append([u.t, BY if BY else (why if why else "riposte"), s.round])
		if st.kin == "rats":
			for o in alive(s, "rats"):
				if dist(o, u) == 1:
					panic(s, o, log)
		if st.remains and foe and not u.rose and why != "drown" and not is_wall(u.x, u.y):
			s.graves.append({"id": u.id, "x": u.x, "y": u.y, "r": s.round})
		if lit and crew(s).any(func(m): return tal(m, "wildspread")):
			for o in alive(s, "rats"):
				if not is_same(o, u) and dist(o, u) == 1 and not o.dot:
					o.dot = 2
					say(log, o, "burn")
		if st.spill and why != "drown":
			splat(s, u.x, u.y)
		if st.rises and not u.rose and why != "drown":
			u.rose = true
			u.hp = half(u.t)
			say(log, u, "rise")
	if u.hp <= 0 and foe and why != "drown" and u.t != "choir" and not st.burst and not s.graves.any(func(g): return g.id == u.id) \
			and soil(u.x, u.y) and crew(s).any(func(m): return m.t == "necromancer"):
		var p: int = u.y * W + u.x
		if not s.bones.has(p):
			s.bones = (s.bones + [p]).slice(-6)
	if u.hp <= 0 and u.t == "thrall" and u.f == "you" and why != "drown" and soil(u.x, u.y) and crew(s).any(func(m): return m.t == "necromancer"):
		var p: int = u.y * W + u.x
		if not s.bones.has(p):
			s.bones = (s.bones + [p]).slice(-6)
	if u.hp <= 0 and u.t == "thrall" and u.f == "you":
		var m = null
		for c in crew(s):
			if tal(c, "martyrs"):
				m = c
				break
		var k := 0 if m == null else (7 if tal(m, "martyrs2") else 4)
		if k:
			for e in alive(s, "rats"):
				if dist(e, u) == 1:
					hurt(s, e, k, log, "burst")
			if k > 4:
				heal(m, mini(2, missing(m)), log)
	return d


# ---- what a card can be aimed at ----
func max_range(u: Dictionary) -> int:
	return STATS[u.t].max + (1 if tal(u, "longbow") or tal(u, "reach") else 0)


func in_range(a: Dictionary, d, far := 0) -> bool:
	var n := dist(a, d)
	return n >= STATS[a.t].min and n <= max_range(a) + far


func save_of(u: Dictionary, s: Dictionary) -> int:
	return 3 if tal(u, "battery") else (2 if rel(s, "quicksilver") else SAVE)


## pushes and Pinning Shot work at arm's length, so the Archer has an answer to a foe in its face
func can_hit(s: Dictionary, u: Dictionary, e: Dictionary, id: String) -> bool:
	var c = CARDS[id]
	var n := dist(u, e)
	if e.f == u.f or e.hp <= 0 or (dark(s) and not seen(s, e)) or (c.pay and u.hp <= c.pay):
		return false
	if c.command:
		return n <= c.reach and thralls(s).any(func(t): return charge(s, t, e) != null)
	if c.swap:
		return n <= c.reach and not STATS[e.t].boss and not STATS[e.t].heavy and not (clings(e) and terrain(u.x, u.y) == "W") and terrain(u.x, u.y) != "M" and e.t != "captive"
	if c.turn:
		return n <= c.reach and threatens(e, s) and e.heat <= 0
	if c.rig:
		return n <= c.reach and threatens(e, s) and not e.rigged
	if c.reach:
		return n <= c.reach
	if c.all:
		return in_range(u, e)
	if c.pull:
		return n >= 2 and n <= 3 + (1 if tal(u, "longbow") else 0)
	if c.push or c.stun:
		return n <= max_range(u)
	return in_range(u, e, c.far)


## in the dark you only see what is within 3 tiles of a unit of yours
func seen(s: Dictionary, e: Dictionary) -> bool:
	return not dark(s) or e.t == "choir" or alive(s, "you").any(func(u): return dist(u, e) <= 3)


## could enemy e hit o if its attack were turned on its own side?
func reaches(s: Dictionary, e: Dictionary, o: Dictionary) -> bool:
	if is_same(o, e):
		return false
	if e.prey != null:
		if STATS[e.t].homing:
			return dist(e, o) <= STATS[e.t].max
		var g := e.duplicate()
		g.prey = o.id
		return lunge(s, g) != null
	return in_range(e, o) and hits_tile(mark_tiles(e, {"x": o.x, "y": o.y}), o)


func victim(s: Dictionary, e: Dictionary):
	if not threatens(e, s) or e.heat > 0:
		return null
	return first(sort_by(alive(s, "rats").filter(func(o): return reaches(s, e, o)), func(a): return [dist(a, e), a.id]))


## a turned attack follows its new target for as long as it can still reach it
func follow(s: Dictionary, e: Dictionary) -> void:
	if not e.turned or e.mark == null or e.get("onto") == null:
		return
	var o = s.units[e.onto]
	if o.hp > 0 and (o.x != e.mark.x or o.y != e.mark.y) and reaches(s, e, o):
		e.mark = {"x": o.x, "y": o.y}


func turn_on(e: Dictionary, o: Dictionary, log: Array) -> void:
	if e.prey != null:
		e.prey = o.id
	else:
		e.mark = {"x": o.x, "y": o.y}
	e.hunt = null
	e.turned = true
	e.onto = o.id
	say(log, e, "turned")


## is this enemy about to hurt nobody on your side?
func harmless(s: Dictionary, e: Dictionary) -> bool:
	if not threatens(e, s) or e.rigged:
		return true
	if e.prey != null:
		return s.units[e.prey].f == "rats"
	for t in mark_tiles(e):
		var o = at(s, t.x, t.y)
		if o != null and o.f == "you":
			return false
	return true


func towards(a, d) -> Array:
	var x: int = d.x - a.x
	var y: int = d.y - a.y
	return [signi(x), 0] if absi(x) >= absi(y) else [0, signi(y)]


func expose(e: Dictionary, log: Array) -> void:
	e.expo = true
	say(log, e, "expo")


func slide(s: Dictionary, e: Dictionary, d: Array, n: int, log: Array, bump := 0, to = null) -> void:
	var was := line(s, e) if rel(s, "wedge") else []
	var x: int = e.x
	var y: int = e.y
	shift(s, e, d, n, log, bump, to)
	var went: bool = e.x != x or e.y != y
	if e.f == "rats" and e.hp > 0 and not e.expo and went and rel(s, "lodestone"):
		expose(e, log)
	if was.size() and went:
		for o in [e] + was:
			if o.hp > 0 and not o.expo:
				expose(o, log)


func trap_at(s: Dictionary, x: int, y: int):
	for t in s.traps:
		if t.p == y * W + x:
			return t
	return null


func can_lay(s: Dictionary, u: Dictionary, p: int, id: String) -> bool:
	var q := cell(p)
	var c = CARDS[id]
	if dist(u, q) > c.aid:
		return false
	var o = at(s, q.x, q.y)
	if c.raise:
		return dead(s, p) and open(s, q.x, q.y) and thralls(s).size() < keep(s)
	if c.burst:
		return (dead(s, p) and o == null) or (o != null and o.t == "thrall")
	return c.kind == "tile" and soil(q.x, q.y) and o == null and trap_at(s, q.x, q.y) == null and (not dark(s) or crew(s).any(func(k): return dist(k, q) <= 3))


func snap(s: Dictionary, e: Dictionary, log: Array) -> bool:
	if e.f != "rats" or e.hp <= 0 or STATS[e.t].fly:
		return false
	var t = trap_at(s, e.x, e.y)
	if t == null:
		return false
	s.traps = s.traps.filter(func(o): return not is_same(o, t))
	hurt(s, e, t.n, log, "trap")
	say(log, e, "snap")
	if e.hp > 0:
		e.hobble = true
		if t.get("barb", false):
			e.expo = true
			e.open = true
	return true


## to: who is pulling; stop once another step would not bring it closer
func shift(s: Dictionary, e: Dictionary, d: Array, n: int, log: Array, bump: int, to) -> void:
	var fly: bool = STATS[e.t].fly
	if STATS[e.t].heavy or (STATS[e.t].kin == "company" and e.t != "captain" and alive(s, "rats").any(func(o): return o.t == "captain" and dist(o, e) == 1)):
		say(log, e, "heavy")
		return
	for i in n:
		var x: int = e.x + d[0]
		var y: int = e.y + d[1]
		var k := terrain(x, y) if inside(x, y) else "M"
		if to != null and dist(Vector2i(x, y), to) >= dist(e, to):
			return
		if not inside(x, y) or (k == "M" and not fly):
			if bump:
				hurt(s, e, bump, log, "bump")
			return
		var o = at(s, x, y)
		if o != null:
			if bump:
				hurt(s, e, bump, log, "bump")
				hurt(s, o, bump if o.f == "rats" else 2, log, "bump")
			return
		if k == "W" and clings(e) and not fly: # bosses, elites and champions cling to the edge
			quiet(e)
			hurt(s, e, 8, log, "edge")
			return
		if s.drift and e.mark != null: # its aim travels with it
			var m := {"x": e.mark.x + d[0], "y": e.mark.y + d[1]}
			e.mark = m if inside(m.x, m.y) else null
		if k == "W" and not fly:
			swallow(s, e, x, y, log)
			return
		e.x = x
		e.y = y
		if snap(s, e, log):
			return


# ---- bonuses ----
func aflame(s: Dictionary, e: Dictionary) -> bool:
	return e.dot > 0 or s.fire.any(func(f): return f.p == e.y * W + e.x)


func low(e: Dictionary) -> bool:
	return e.hp * 2 <= max_hp(e.t, e.f)


func ally_hit(u: Dictionary, e: Dictionary) -> bool:
	return e.hit.any(func(i): return i != u.id)


func solid(x: int, y: int) -> bool:
	return not inside(x, y) or terrain(x, y) == "M"


func by_wall(e: Dictionary) -> bool:
	return DIRS.any(func(d): return solid(e.x + d[0], e.y + d[1]))


func beside(s: Dictionary, e: Dictionary) -> Array:
	return alive(s, "rats").filter(func(o): return not is_same(o, e) and dist(o, e) == 1)


func alone(s: Dictionary, e: Dictionary) -> bool:
	return beside(s, e).is_empty()


func backed(s: Dictionary, u: Dictionary, e: Dictionary) -> bool:
	var d := towards(u, e)
	return solid(e.x + d[0], e.y + d[1]) or at(s, e.x + d[0], e.y + d[1]) != null


func on_low_hp(u: Dictionary) -> bool:
	return u.hp * 2 <= STATS[u.t].hp


## does this card's bonus trigger on this target right now? (drives the star on the board)
func combo(s: Dictionary, u: Dictionary, e: Dictionary, id: String) -> bool:
	var c = CARDS[id]
	return (c.follow and ally_hit(u, e) and u.back < WINBACK) or (c.opener and e.hit.is_empty()) or (c.combust and e.dot > 0) \
		or (c.vsExposed and e.expo) or (c.burnGain and e.dot > 0) or (c.wallBonus and by_wall(e)) or (c.lone and alone(s, e)) \
		or (c.cull and low(e)) or (c.react and e.acid > 0) or (c.vsHobble and e.hobble) or (c.vsFire and aflame(s, e)) \
		or (c.desperate and on_low_hp(u)) or (c.vsIdle and harmless(s, e)) or (c.wallBehind and backed(s, u, e))


## crew, the most hurt first
func by_wounds(s: Dictionary) -> Array:
	return sort_by(crew(s), func(u): return [-missing(u)])


func mend(s: Dictionary, log: Array, n := 3) -> void:
	var u = first(by_wounds(s))
	if u != null:
		heal(u, mini(n, missing(u)), log)


## the damage a card does whoever plays it, or -1 if it uses the unit's own attack
func flat_of(c: Dictionary) -> int:
	if c.fixed >= 0:
		return c.fixed
	return 1 if c.push or c.pull else (2 if c.stun else -1)


func core_hit(u: Dictionary, c: Dictionary) -> int:
	if c.slam:
		return mini(20, u.blk + c.extra)
	if c.flurry:
		return 1 + c.flurry * u.played
	var f := flat_of(c)
	return f if f >= 0 else STATS[u.t].atk + c.plus


func own_hit(s: Dictionary, u: Dictionary, c: Dictionary, buff := -1) -> int:
	var n: int = u.buff if buff < 0 else buff
	if c.steps:
		n += mini(5, u.steps)
	if c.healed:
		n += mini(8, u.healed)
	if rel(s, "glass"):
		n += 1
	if rel(s, "whetstone") and not s.honed:
		n += 3
	if u.t == "berserker":
		n += missing(u) / (3 if tal(u, "fury") else 4)
	if c.desperate and on_low_hp(u):
		n += c.desperate
	if rel(s, "bloodstone") and on_low_hp(u):
		n += 2
	if tal(u, "slipstream") and u.steps >= 3:
		n += 3
	if u.steps > 0 and tal(u, "outrider"):
		n += 2 if tal(u, "outrider2") else 1
	if u.gift == "riven":
		n += 3
	return n


## the number for a card's face, and whether something is lifting it. null: this card is not about damage
func card_hit(s: Dictionary, u: Dictionary, id: String):
	var c = CARDS[id]
	if c.command:
		return {"n": bite(s), "up": false}
	if c.kind != "atk" or c.turn or c.rig or c.swap:
		return null
	var own := own_hit(s, u, c)
	return {"n": maxi(1, core_hit(u, c)) + own, "up": own > 0}


func _expo_bonus(s: Dictionary) -> int:
	return 4 if rel(s, "mask") else 2


func _damage(s: Dictionary, u: Dictionary, e: Dictionary, c: Dictionary, t: Dictionary, calm_: Dictionary, pinned: bool, held: int) -> int:
	var n := core_hit(u, c) + own_hit(s, u, c, held)
	if not c.slam and not c.flurry and flat_of(c) < 0:
		n -= cover(t)
	var far := dist(u, t)
	if c.perTile:
		n += c.perTile * maxi(0, far - 2)
	if c.wallBonus and by_wall(t):
		n += c.wallBonus
	if c.lone and alone(s, t):
		n += c.lone
	if c.wallBehind and is_same(t, e) and pinned:
		n += c.wallBehind
	if rel(s, "tooth") and t.hp >= max_hp(t.t, "rats"):
		n += 2
	n += t.acid * (c.react if c.react else 1)
	if c.vsFire and aflame(s, t):
		n += c.vsFire
	if t.hobble:
		n += c.vsHobble + (4 if tal(u, "stalker2") else (2 if tal(u, "stalker") else 0))
	if c.crowd:
		n += c.crowd * mini(3, beside(s, t).size())
	if tal(u, "hunter") and alone(s, t):
		n += 4
	if tal(u, "farshot") and far >= 3:
		n += 2
	if calm_.has(t.id):
		n += c.vsIdle + (4 if tal(u, "pick2") else (2 if tal(u, "pick") else 0))
	if c.cull and low(t):
		n += c.cull
	if c.opener and t.hit.is_empty():
		n += c.opener
	if t.expo:
		n += _expo_bonus(s) + c.vsExposed
	return maxi(1, n)


func _strike(s: Dictionary, u: Dictionary, c: Dictionary, t: Dictionary, n: int, log: Array) -> void:
	var st = STATS[t.t]
	var bare_: bool = t.expo and st.sheds
	if s.again == "half":
		n = int(ceil(n / 2.0))
	s.from = dist(u, t)
	var d := hurt(s, t, n, log, "split" if c.split else "", c.split)
	s.from = null
	if c.leech and d and u.hp > 0:
		var k := mini(mini(int(ceil(d * float(c.leech))), 8 - s.sip), missing(u))
		if k > 0:
			s.sip += k
			heal(u, k, log)
	if c.react:
		t.acid = 0
	if t.hp > 0 and c.acid:
		var k := mini(4, t.acid + c.acid + (1 if tal(u, "strongacid") else 0))
		if k > t.acid:
			t.acid = k
			say(log, t, "acid", k)
	if t.hp > 0 and st.blinks and not t.blinked:
		t.blink = true
		t.blinked = true
	t.hit.append(u.id)
	if bare_:
		t.expo = false
		if t.hp > 0:
			say(log, t, "sheds")
	if t.hp > 0 and c.expose and not t.expo:
		expose(t, log)
	if tal(u, "denounce") and not u.denounced:
		u.denounced = true
		if t.hp > 0 and not t.expo:
			expose(t, log)
		if tal(u, "absolve"):
			mend(s, log)
	if t.hp > 0 and c.burn:
		t.dot = c.burn
		say(log, t, "burn")
	if t.hp > 0 and (st.riposte or t.elite == "barbed") and not c.push and not c.nudge and dist(u, t) == 1:
		hurt(s, u, 3 if t.elite == "barbed" else st.riposte, log, "riposte")


func _gain(s: Dictionary, u: Dictionary, n: int, log: Array) -> void:
	n = 0 if s.again else mini(n, WINBACK - u.back)
	if n <= 0:
		return
	u.back += n
	u.ap += n
	say(log, u, "ap", n)


func _thrall_hit(s: Dictionary, e: Dictionary, log: Array) -> void:
	s.from = 1
	hurt(s, e, int(ceil(bite(s) / (2.0 if s.again == "half" else 1.0))) + (_expo_bonus(s) if e.expo else 0), log, "thrall")
	s.from = null


func hit_with(s: Dictionary, u: Dictionary, e: Dictionary, id: String, log: Array) -> void:
	var c = CARDS[id]
	var calm_ := {} # judged before the hit lands
	if c.vsIdle or tal(u, "pick"):
		for o in alive(s, "rats"):
			if harmless(s, o):
				calm_[o.id] = true
	var pinned: bool = c.wallBehind and backed(s, u, e)
	var far := (1 if rel(s, "boots") else 0) + (1 if tal(u, "shover") else 0)
	var crash := (6 if tal(u, "breaker") else 2) + (3 if tal(u, "crusher") else 0) + (3 if rel(s, "spikes") else 0)
	var held: int = u.buff
	var dmg := func(t): return _damage(s, u, e, c, t, calm_, pinned, held)
	var strike := func(t, n): _strike(s, u, c, t, n, log)
	if c.selfBlock:
		u.blk += c.selfBlock
		say(log, u, "block", c.selfBlock)
	if c.turn:
		var o = victim(s, e)
		if o == null: # nobody it can reach, so the attack is lost
			quiet(e)
			say(log, e, "stun")
			return
		turn_on(e, o, log)
		if tal(u, "encore1") and not u.tugged:
			u.tugged = true
			_gain(s, u, 1, log)
		if c.both and threatens(o, s) and victim(s, o) != null and reaches(s, o, e):
			turn_on(o, e, log)
		if c.now:
			rat_attack(s, e.id, log)
		return
	if c.rig:
		e.rigged = true
		say(log, e, "rigged")
		return
	if c.command:
		for t in sort_by(thralls(s), func(a): return [dist(a, e), a.id]):
			if e.hp <= 0:
				break
			var p = charge(s, t, e)
			if p == null:
				continue
			if p.x != t.x or p.y != t.y:
				t.x = p.x
				t.y = p.y
				say(log, t, "walks")
			_thrall_hit(s, e, log)
		return
	if c.taunt: # turn its attack on u, or waste it
		if e.prey != null:
			e.prey = u.id
		elif e.t == "choir" and e.mark != null:
			e.hunt = u.id
		elif e.mark != null:
			e.mark = {"x": u.x, "y": u.y} if in_range(e, u) else null
		e.turned = false
		say(log, e, "taunt")
		return
	if c.swap:
		var x: int = e.x
		var y: int = e.y
		e.x = u.x
		e.y = u.y
		u.x = x
		u.y = y
		say(log, u, "swap")
		snap(s, e, log)
		if terrain(e.x, e.y) == "W" and not STATS[e.t].fly:
			e.blk = 0
			e.gone = true
			hurt(s, e, 99, log, "drown")
		return
	if c.all and c.push:
		var near := sort_by(alive(s, "rats").filter(func(o): return in_range(u, o)), func(a): return [-dist(a, u)])
		for o in near:
			if o.hp > 0:
				strike.call(o, dmg.call(o))
		for o in near:
			if o.hp > 0:
				slide(s, o, towards(u, o), c.push + far, log, crash)
		return
	if c.push or c.pull:
		var d := towards(u, e)
		strike.call(e, dmg.call(e))
		if e.hp > 0:
			if c.push:
				slide(s, e, d, c.push + far, log, crash)
			else:
				slide(s, e, [-d[0], -d[1]], c.pull + far, log, 0, u)
		return
	if c.gather:
		strike.call(e, dmg.call(e))
		for o in sort_by(alive(s, "rats").filter(func(o): return not is_same(o, e) and dist(o, e) <= 2), func(a): return [dist(a, e), a.id]):
			if o.hp > 0 and e.hp > 0:
				slide(s, o, towards(o, e), c.gather + far, log, crash, e)
		return
	if c.stun:
		strike.call(e, dmg.call(e))
		for o in [e] + (beside(s, e) if c.stunBeside else []):
			quiet(o)
			say(log, o, "stun")
		return
	if c.scatter:
		var by := beside(s, e)
		strike.call(e, dmg.call(e))
		for o in by:
			if o.hp > 0:
				slide(s, o, towards(e, o), c.scatter + far, log, crash)
		if e.hp > 0:
			slide(s, e, towards(u, e), c.scatter + far, log, crash)
		return
	if c.rout:
		var by := beside(s, e)
		var r: bool = e.rose
		strike.call(e, dmg.call(e))
		if e.hp <= 0 or (e.rose and not r):
			for o in by:
				if o.hp > 0 and aimed(o):
					quiet(o)
					say(log, o, "stun")
		return
	if c.soot:
		strike.call(e, dmg.call(e))
		for d in [[0, 0]] + DIRS:
			if soil(e.x + d[0], e.y + d[1]):
				light(s, (e.y + d[1]) * W + e.x + d[0], s.round - 1, 3 if tal(u, "longfire") else 2, c.soot + (2 if tal(u, "hotfire") else 0))
		return
	if c.all:
		for o in alive(s, "rats").filter(func(o): return in_range(u, o)):
			strike.call(o, dmg.call(o))
		if c.again:
			release(u)
		return
	var risen: bool = e.rose
	var lit: bool = c.combust and e.dot > 0
	var around := beside(s, e) if c.blast or lit else []
	var d := towards(u, e)
	var back = at(s, e.x + d[0], e.y + d[1]) if c.behind else null
	var two: bool = back != null and back.f == "rats"
	var refund: bool = c.follow and ally_hit(u, e)
	var heat: bool = c.burnGain and e.dot > 0
	strike.call(e, dmg.call(e) + (c.combust if lit else 0))
	if u.t == "necromancer": # every thrall beside the target joins in
		for i in 2 if c.frenzy else 1:
			for t in thralls(s):
				if e.hp > 0 and dist(t, e) == 1:
					_thrall_hit(s, e, log)
	if lit:
		e.dot = 0 # still burning when it falls, so its fire can spread
	if two:
		strike.call(back, dmg.call(back))
	if c.spread:
		for o in beside(s, e):
			strike.call(o, dmg.call(o))
	if c.wideHit:
		for k in [-1, 1]:
			var o = at(s, e.x + (0 if d[0] else k), e.y + (k if d[0] else 0))
			if o != null and o.f == "rats":
				strike.call(o, dmg.call(o))
	if c.chain:
		var o = first(sort_by(alive(s, "rats").filter(func(o): return not is_same(o, e) and dist(o, e) <= c.chain), func(a): return [dist(a, e), a.id]))
		if o != null:
			strike.call(o, dmg.call(o))
	if c.hobble and e.hp > 0:
		e.hobble = true
		say(log, e, "hobble")
	if pinned and e.hp > 0:
		quiet(e)
		say(log, e, "stun")
	if heat:
		_gain(s, u, c.burnGain, log)
	for o in around:
		s.from = dist(u, o)
		hurt(s, o, (3 if lit else maxi(1, 2 - cover(o))) + (_expo_bonus(s) if o.expo else 0) + o.acid, log, "blast")
		s.from = null
		if o.hp > 0 and STATS[o.t].blinks and not o.blinked:
			o.blinked = true
			o.blink = true
		o.hit.append(u.id)
	if refund:
		_gain(s, u, c.follow, log)
	if c.per:
		_gain(s, u, 2 * c.per if two else c.per, log)
	if c.kill and (e.hp <= 0 or (e.rose and not risen)): # a first fall counts, even if it gets back up
		_gain(s, u, c.kill, log)
		if c.killMove:
			release(u)
		if c.killHeal:
			heal(u, mini(c.killHeal, missing(u)), log)
	if c.nudge and e.hp > 0:
		slide(s, e, d, c.nudge + far, log, crash)
	if c.again:
		release(u)


## let a unit walk again, unless Steady Aim has it planted
func release(u: Dictionary) -> void:
	if not u.planted:
		u.moved = false
		u.loose = true


func _is_plain(c: Dictionary) -> bool:
	return not (c.taunt or c.swap or c.turn or c.rig or c.command)


## every enemy still standing, and whether it has already risen once
func standing(s: Dictionary) -> Array:
	return alive(s, "rats").map(func(e): return [e, e.rose])


## what relics pay for a kill, however your cards made it
func spoils(s: Dictionary, was: Array, log: Array) -> void:
	if rel(s, "vulture") and not s.fed and was.any(func(w): return w[0].hp <= 0 or (w[0].rose and not w[1])):
		s.fed = true
		mend(s, log)
	if rel(s, "bounty") and was.any(func(w): return (w[0].elite != "" or w[0].champ) and w[0].hp <= 0):
		for o in crew(s):
			heal(o, mini(5, missing(o)), log)


## a red card in full: Echo plays it again, unless a single target is already down
func resolve(s: Dictionary, u: Dictionary, t: Dictionary, id: String, log: Array) -> void:
	var c = CARDS[id]
	s.sip = 0
	var was := alive(s, "rats").map(func(e): return [e, e.rose])
	var fell := func(): return was.any(func(w): return w[0].hp <= 0 or (w[0].rose and not w[1]))
	hit_with(s, u, t, id, log)
	var plain := _is_plain(c)
	var twice: bool = plain and (u.echo or (rel(s, "echostone") and not u.rang))
	if plain:
		u.rang = true
	if twice and u.hp > 0 and (t.hp > 0 or (c.all and alive(s, "rats").any(func(o): return in_range(u, o)))):
		say(log, u, "echo")
		s.again = "full" if u.echo else "half"
		hit_with(s, u, t, id, log)
		s.again = ""
	if plain:
		s.honed = true
	if rel(s, "phial") and log.any(func(l): return l.get("why", "") == "drown" and s.units[l.id].f == "rats"):
		u.ap += 2
		say(log, u, "ap", 2)
	spoils(s, was, log)
	if tal(u, "bloodbath") and fell.call() and u.hp > 0:
		heal(u, mini(6 if tal(u, "bloodbath2") else 3, missing(u)), log)
	if tal(u, "opportunist") and not u.refunded and fell.call():
		u.refunded = true
		var k := 3 if tal(u, "quickhands") else 2
		u.ap += k
		if k > 2:
			draw_cards(u, 1)
		say(log, u, "ap", k)
	if tal(u, "freekill") and not u.freed and u.moved and fell.call():
		u.freed = true
		release(u)
	rouse(s, u, log)


## would this card's bonus trigger on something from here? (the star on a card in hand)
func can_combo(s: Dictionary, u: Dictionary, id: String) -> bool:
	var c = CARDS[id]
	if not ready(u, id) or c.kind != "atk" or not RISKY_CARDS.any(func(k): return c[k]):
		return false
	for e in alive(s, "rats"):
		if not can_hit(s, u, e, id):
			continue
		if c.kill:
			var p := preview(s, u.id, e.id, id)
			if p.dead or p.rises:
				return true
		elif combo(s, u, e, id):
			return true
	return false


func ready(u: Dictionary, id: String) -> bool:
	return u.hp > 0 and u.ap >= CARDS[id].cost


## who a group card reaches; it is played by tapping u itself
func group(s: Dictionary, u: Dictionary, c: Dictionary) -> Array:
	var from := thralls(s) if c.only else (alive(s, "you") if c.block else crew(s))
	return from.filter(func(o): return dist(o, u) <= c.group)


func can_help(s: Dictionary, u: Dictionary, t: Dictionary, id: String) -> bool:
	var c = CARDS[id]
	if t.f != "you" or t.hp <= 0 or dist(u, t) > c.aid or (t.t == "captive" and not c.block):
		return false
	if c.bargain:
		return t.t == "thrall"
	if t.t == "thrall" and not c.block and not c.heal:
		return false
	if c.only:
		return thralls(s).size() > 0
	if c.riseall:
		return thralls(s).size() < keep(s) and near_dead(s, u).size() > 0
	if is_same(t, u) and (c.give or c.others):
		return false
	if c.pay and u.hp <= c.pay:
		return false
	if c.still:
		return not u.moved and not u.steps
	if c.again and t.planted:
		return false
	if c.heal and c.block:
		return true
	if c.spring:
		return s.traps.any(func(p): return alive(s, "rats").any(func(e): return dist(e, cell(p.p)) <= 1))
	if c.again and (c.block or c.buff):
		return true
	if c.heal:
		return t.t != "captive"
	if c.again:
		return t.moved or rooted(s, t)
	return not t.echo if c.echo else true


## unit uid plays card i of its own hand on unit tid (on tile tid for a tile card). Returns the log, or null
func play_card(s: Dictionary, uid: int, i: int, tid: int):
	BY = ""
	var u = s.units[uid]
	if not hero(u) or i < 0 or i >= u.hand.size() or s.winner:
		return null
	var id: String = u.hand[i]
	var c = CARDS[id]
	var log := []
	if not ready(u, id):
		return null
	if c.kind == "tile":
		if not can_lay(s, u, tid, id):
			return null
		u.ap -= c.cost
		u.hand.remove_at(i)
		u.used.append(id)
		var x := tid % W
		var y := tid / W
		if c.raise:
			raise_at(s, tid, log)
			u.played += 1
			return log
		if c.burst:
			var t = at(s, x, y)
			var was := standing(s)
			s.casting = true
			log.append({"id": u.id, "x": x, "y": y, "bursts": true})
			if t != null:
				hurt(s, t, 99, log, "burst")
			else:
				clear_dead(s, tid)
			for e in alive(s, "rats"):
				if dist(e, Vector2i(x, y)) == 1:
					hurt(s, e, c.burst, log, "burst")
			s.casting = false
			spoils(s, was, log)
			rouse(s, u, log)
			u.played += 1
			check(s)
			return log
		var n: int = c.trap + (3 if tal(u, "ironjaw") else 0)
		for d in ([[0, 0]] + DIRS if c.cross else [[0, 0]]):
			var a: int = x + d[0]
			var b: int = y + d[1]
			if soil(a, b) and at(s, a, b) == null and trap_at(s, a, b) == null:
				var tr := {"p": b * W + a, "n": n}
				if tal(u, "barbs"):
					tr.barb = true
				s.traps.append(tr)
				log.append({"id": u.id, "x": a, "y": b, "lay": true})
		while s.traps.size() > TRAPS:
			s.traps.pop_front()
		u.played += 1
		return log
	if tid < 0 or tid >= s.units.size():
		return null
	var t = s.units[tid]
	if t.hp <= 0 or not (can_hit(s, u, t, id) if c.kind == "atk" else can_help(s, u, t, id)):
		return null
	u.ap -= c.cost
	if rel(s, "standard") and not s.raised and c.cost > 1:
		s.raised = true
		u.ap += 1
		say(log, u, "ap", 1)
	if c.pay:
		u.hp -= c.pay
		log.append({"id": u.id, "x": u.x, "y": u.y, "n": c.pay, "blocked": 0})
	u.hand.remove_at(i)
	u.used.append(id) # played cards sit out until the turn ends, so nothing loops
	if c.kind == "atk":
		s.casting = true
		resolve(s, u, t, id, log)
		s.casting = false
		if _is_plain(c): # the others do no damage, so a saved-up bonus waits
			u.buff = 0
			u.echo = false
	elif c.bargain:
		var was := standing(s)
		s.casting = true
		hurt(s, t, 99, log, "burst")
		s.casting = false
		spoils(s, was, log)
		u.ap += c.bargain
		say(log, u, "ap", c.bargain)
		rouse(s, u, log)
	elif c.riseall:
		for p in near_dead(s, u):
			if not raise_at(s, p, log):
				break
	elif c.surge:
		u.ap += int(c.surge)
		draw_cards(u, 1)
		say(log, u, "ap", int(c.surge))
	elif c.still:
		u.moved = true
		u.planted = true
		u.ap += c.still
		say(log, u, "ap", c.still)
	elif c.over:
		u.ap += c.over
		u.debt += 1
		say(log, u, "ap", c.over)
	elif c.give:
		t.ap += c.give
		if c.get("deal", 0):
			draw_cards(t, c.deal)
		say(log, t, "ap", c.give)
	elif c.fetch:
		draw_cards(u, c.fetch)
		say(log, u, "draw", c.fetch)
	elif c.spring:
		var was := standing(s)
		s.casting = true
		var all: Array = s.traps
		s.traps = []
		for p in all:
			log.append({"id": u.id, "x": p.p % W, "y": p.p / W, "sprung": true})
			for e in alive(s, "rats"):
				if dist(e, cell(p.p)) <= 1:
					hurt(s, e, p.n, log, "trap")
		s.casting = false
		spoils(s, was, log)
		rouse(s, u, log)
	elif c.buff and not c.heal and not c.block and not c.again and not c.group:
		t.buff += c.buff
		say(log, t, "buff", c.buff)
	elif c.echo:
		t.echo = true
		if not is_same(t, u):
			say(log, t, "echo")
	elif c.again and not c.block and not c.buff:
		t.moved = false
		t.loose = true
	else:
		if c.purify:
			var count := func(): return s.fire.size() + s.graves.size() + (s.rot.size() if s.rot != null else 0)
			var n: int = count.call()
			s.fire = s.fire.filter(func(f): return f.has("mine") or dist(u, cell(f.p)) > c.purify)
			s.graves = s.graves.filter(func(g): return dist(u, g) > c.purify)
			if s.rot != null:
				s.rot = s.rot.filter(func(p): return dist(u, cell(p)) > c.purify)
			if n > count.call():
				say(log, u, "cleanse")
		for o in (group(s, u, c) if c.group else [t]):
			if c.thorn:
				o.thorn += c.thorn
			if c.again:
				release(o)
			if c.buff and hero(o):
				o.buff += c.buff
				say(log, o, "buff", c.buff)
			if c.block:
				o.blk += c.block
				say(log, o, "block", c.block)
			if c.heal:
				var n: int = mini(c.heal, missing(o))
				var over: int = c.heal - n if hero(o) else 0
				if over:
					o.blk += over
					say(log, o, "block", over)
				if n:
					o.hp += n
					u.healed += n
					say(log, o, "heal", n)
					if tal(u, "radiance"):
						o.blk += n
						say(log, o, "block", n)
	u.played += 1
	for e in alive(s, "rats"):
		follow(s, e)
	check(s)
	return log


## does this unit still have a move, or a card it can pay for?
func busy_left(u: Dictionary, s: Dictionary) -> bool:
	return u.hp > 0 and (can_move(s, u) or (hero(u) and u.hand.any(func(id): return ready(u, id))))


# ---- enemies: carry out what they marked, then move and mark again ----
## every tile an attack covers. side: true on the tiles around the middle of a blast
func mark_tiles(e: Dictionary, m = null) -> Array:
	if m == null:
		m = e.mark
	if m == null:
		return []
	var out := []
	if e.heat > 0:
		for y in H:
			for x in W:
				if dist(e, Vector2i(x, y)) <= 2 and terrain(x, y) != "M" and (x != e.x or y != e.y):
					out.append({"x": x, "y": y, "side": false})
		return out
	out = [{"x": m.x, "y": m.y, "side": false}]
	match STATS[e.t].shape:
		"wide":
			var across := absi(m.x - e.x) >= absi(m.y - e.y)
			for k in [-1, 1]:
				_mark(out, m.x if across else m.x + k, m.y + k if across else m.y, false)
		"line":
			var dx := signi(m.x - e.x)
			var dy := signi(m.y - e.y)
			out = []
			if dx and dy:
				return out
			for i in range(1, STATS[e.t].max + 1):
				var x: int = e.x + dx * i
				var y: int = e.y + dy * i
				if not inside(x, y) or terrain(x, y) == "M":
					break
				_mark(out, x, y, false)
		"rows":
			out = []
			for y in ([m.y, m.y + 1 if m.y < H - 1 else m.y - 1] if e.woke else [m.y]):
				for x in W:
					_mark(out, x, y, false)
		"heads":
			var more: Array = e.extra.filter(func(t): return t.x != m.x or t.y != m.y)
			for t in more.slice(0, maxi(0, heads(e) - 1 - e.still)):
				_mark(out, t.x, t.y, false)
		"plus":
			for d in DIRS:
				_mark(out, m.x + d[0], m.y + d[1], true)
	return out


func _mark(out: Array, x: int, y: int, side: bool) -> void:
	if inside(x, y):
		out.append({"x": x, "y": y, "side": side})


## where a chaser would bite from, or null if it cannot get to its prey
func lunge(s: Dictionary, e: Dictionary):
	var u = s.units[e.prey]
	if u.hp <= 0:
		return null
	var leap: int = STATS[e.t].leap
	return first(sort_by(reach(s, e, leap if leap else LUNGE).filter(func(p): return dist(p, u) == 1), func(a): return [dist(a, e)]))


func threatens(e: Dictionary, s: Dictionary) -> bool:
	if e.hp <= 0:
		return false
	if e.heat > 0:
		return true
	if e.t == "choir":
		track(s, e)
		return e.mark != null
	if e.prey != null:
		if STATS[e.t].homing:
			var u = s.units[e.prey]
			return u.hp > 0 and dist(e, u) <= STATS[e.t].max
		return lunge(s, e) != null
	return e.mark != null and in_range(e, e.mark) # pushed out of reach, it misses


# enemies get stronger as you go deeper, and angrier the longer a fight drags on
func power(t: String) -> int:
	return STATS[t].atk + BITE[DEEP] + (2 if STEP >= 4 else 0) + MOON + GLASS


func calm(s: Dictionary) -> int:
	return CALM + (2 if rel(s, "hourglass") else 0)


func rage(s: Dictionary) -> int:
	return maxi(0, s.round - calm(s))


func blessed(s: Dictionary, e: Dictionary) -> int:
	return 1 if STATS[e.t].swarm and alive(s, "rats").any(func(o): return STATS[o.t].bless and dist(o, e) <= 2) else 0


func splash() -> int:
	return 2 + DEEP + (2 if STEP >= 4 else 0) + MOON + GLASS


## what this enemy hits for before the target is known
func hurts_at(s: Dictionary, e: Dictionary) -> int:
	return power(e.t) + rage(s) + (2 if on_rot(s, e) else 0) + (3 if e.champ else 0) + (3 if e.elite == "savage" else 0) + e.fed * 2 + (3 if e.heat > 0 else 0)


func foe_damage(s: Dictionary, e: Dictionary, u: Dictionary, side := false) -> int:
	var n := splash() if side else power(e.t) + blessed(s, e) + swarm(s, e, u)
	n += rage(s) + (3 if e.champ else 0) + (3 if e.elite == "savage" else 0)
	if e.elite != "warlord" and alive(s, "rats").any(func(o): return o.elite == "warlord"):
		n += 1
	if s.twist == "dark" and e.f == "rats" and not seen(s, e):
		n += 2
	if on_rot(s, e):
		n += 2
	if u.gift == "weightless":
		n += 2
	if e.turned and u.f == "rats" and crew(s).any(func(m): return tal(m, "master")):
		n += 3
	if tal(u, "windguard") and u.steps >= 3:
		n -= 2
	if hero(u) and rel(s, "splint") and on_low_hp(u):
		n -= 2
	n += e.fed * 2 + (3 if e.heat > 0 else 0)
	n -= cover(u)
	if u.f == "you":
		n -= shield(s, u)
	return maxi(1 if u.f == "you" else 0, n)


## a hit stopped completely is a parry: a point next turn (once a round), and the attacker starts that turn Exposed
func parry(s: Dictionary, e: Dictionary, u: Dictionary, d: int, b: int, log: Array) -> void:
	if d or not hero(u) or u.hp <= 0 or u.blk >= b:
		return
	if e.hp > 0:
		e.open = true
	s.parried += 1
	if not u.edge:
		u.edge = 1
		say(log, u, "parry")


## Reprisal, Set Spear and Thornmail bite back
func sting(s: Dictionary, e: Dictionary, u: Dictionary, d: int, log: Array) -> void:
	if u.f != "you" or e.hp <= 0:
		return
	var n: int = u.thorn + (3 if tal(u, "bristle") else 0) + (2 if d > 0 and hero(u) and rel(s, "thorns") else 0)
	if n:
		hurt(s, e, n, log, "thorn")


## ground set alight this round burns whoever ends the next one on it. mine: fire of yours, and its damage
func light(s: Dictionary, p: int, r: int, n: int, mine := 0) -> void:
	for f in s.fire:
		if f.p == p and f.has("mine") == (mine > 0):
			f.n = maxi(f.n if f.n else 1, (1 if f.r < r else 0) + n)
			if mine:
				f.mine = maxi(f.mine, mine)
			return
	var f := {"p": p, "r": r, "n": n}
	if mine:
		f.mine = mine
	s.fire.append(f)


func scorch(s: Dictionary, e: Dictionary, tiles: Array) -> void:
	if STATS[e.t].kin == "elementals":
		for t in tiles:
			if soil(t.x, t.y):
				light(s, t.y * W + t.x, s.round, 2 if e.t == "prime" else 1)


func wake(s: Dictionary, u: Dictionary, g: Dictionary, log: Array) -> void:
	var hp := max_hp(u.t, "rats") if alive(s, "rats").any(func(o): return o.t == "lich") else half(u.t)
	u.merge({"x": g.x, "y": g.y, "hp": hp, "rose": true, "blk": 0, "dot": 0, "acid": 0, "expo": false, "hobble": false, "mark": null, "prey": null}, true)
	say(log, u, "rise")


func kin_round(s: Dictionary, log: Array) -> void:
	for f in s.fire:
		if f.r >= s.round:
			continue
		var u = at(s, f.p % W, f.p / W)
		f.n = (f.n if f.n else 1) - 1
		if u == null or s.winner:
			continue
		if f.has("mine"):
			if u.f == "rats":
				hurt(s, u, f.mine, log, "fire")
		elif u.f == "you" and u.t != "captive":
			if rel(s, "cloak"):
				heal(u, mini(3, missing(u)), log)
			else:
				hurt(s, u, 3, log, "fire")
	s.fire = s.fire.filter(func(f): return f.r >= s.round or f.n > 0)
	check(s)
	if s.winner:
		return
	var wait := []
	var i := 0
	while i < s.graves.size(): # crushing one can add more
		var g = s.graves[i]
		i += 1
		var u = s.units[g.id]
		var o = at(s, g.x, g.y)
		if u.hp > 0 or terrain(g.x, g.y) == "W":
			continue
		if o != null and o.f == "you":
			log.append({"id": o.id, "x": g.x, "y": g.y, "crush": true})
			if rel(s, "gravedust"):
				for v in alive(s, "rats"):
					if dist(v, g) <= 2:
						hurt(s, v, 5, log, "blast")
			continue
		if g.r >= s.round or o != null:
			wait.append(g)
			continue
		wake(s, u, g, log)
	s.graves = wait
	check(s)


func _spent(e: Dictionary) -> void:
	e.mark = null
	e.prey = null


func rat_attack(s: Dictionary, id: int, log: Array) -> void:
	var e = s.units[id]
	var st = STATS[e.t]
	BY = st.name
	follow(s, e)
	if e.rigged and (threatens(e, s) or (e.prey != null and e.hp > 0)):
		var g = e.duplicate()
		g.turned = true
		hurt(s, e, maxi(1, foe_damage(s, g, e)), log)
		if st.burst and e.hp > 0:
			e.hp = 0
			e.gone = true
		e.rigged = false
		e.heat = 0
		_spent(e)
		check(s)
		return
	if threatens(e, s):
		if st.homing:
			var u = s.units[e.prey]
			scorch(s, e, [u])
			var b: int = u.blk
			var d := hurt(s, u, foe_damage(s, e, u), log)
			if not st.burst or b:
				parry(s, e, u, d, b, log)
			if st.hush and d and hero(u) and u.hp > 0:
				u.debt += 1
				say(log, u, "hush")
			if st.burst:
				e.hp = 0
				e.gone = true
				say(log, e, "fade")
			else:
				sting(s, e, u, d, log)
			e.prey = null
			check(s)
			return
		if e.prey != null:
			var u = s.units[e.prey]
			var p = lunge(s, e)
			e.x = p.x
			e.y = p.y
			if snap(s, e, log) and e.hp <= 0:
				_spent(e)
				check(s)
				return
			e.mark = {"x": u.x, "y": u.y}
		var tiles := mark_tiles(e)
		scorch(s, e, tiles)
		var lit := tiles if e.t == "dragon" else []
		var hits := []
		for p in tiles:
			var u = at(s, p.x, p.y)
			if u != null and not is_same(u, e):
				hits.append([u, foe_damage(s, e, u, p.side)])
		for h in hits:
			var u = h[0]
			var b: int = u.blk
			var d := hurt(s, u, h[1], log, "", st.pierce)
			if not e.turned:
				parry(s, e, u, d, b, log)
			sting(s, e, u, d, log)
			if st.dot and d and u.hp > 0 and u.t != "captive":
				u.dot = st.dot
				say(log, u, "burn")
			if st.grabs and u.f == "you" and u.hp > 0 and u.t != "captive":
				slide(s, u, towards(u, e), st.grabs, log, 0, e)
			var back := mini(mini(6 if e.elite == "hungry" else st.drain, d), max_hp(e.t, e.f) - e.hp)
			if back > 0 and e.hp > 0:
				heal(e, back, log)
		if lit.size():
			for g in s.graves.duplicate():
				if hits_tile(lit, g) and at(s, g.x, g.y) == null and s.units[g.id].hp <= 0 and terrain(g.x, g.y) != "W":
					s.graves = s.graves.filter(func(q): return not is_same(q, g))
					wake(s, s.units[g.id], g, log)
	e.heat = 0
	_spent(e)
	check(s)


func end_round(s: Dictionary, log: Array) -> void:
	BY = ""
	var c = choir(s)
	if c != null and s.round >= c.until:
		c.hp = 0
		c.gone = true
		c.mark = null
		say(log, c, "leaves")
		check(s)
		if s.winner:
			return
	if s.rocks.size():
		for p in s.rocks:
			var u = at(s, p % W, p / W)
			if u != null:
				hurt(s, u, 5 + mini(2, DEEP) * 2, log, "rock")
		s.rocks = []
		check(s)
		if s.winner:
			return
	if s.soak.size():
		var go: Array = s.soak.filter(func(p): return at(s, p % W, p / W) == null)
		if go.size():
			s.wet = s.wet + go
			load_state(s)
		s.soak = []
	for u in alive(s).filter(func(k): return k.dot > 0):
		if u.hp > 0:
			if not (u.f == "rats" and alive(s, "you").any(func(m): return tal(m, "pyre"))):
				u.dot -= 1
			hurt(s, u, 5 if u.f == "rats" and rel(s, "coal") else 2, log, "burn")
	check(s)
	if s.winner:
		return
	kin_round(s, log)
	if s.winner:
		return
	if crew(s).any(func(u): return tal(u, "vigil")):
		mend(s, log)
	hold_out(s)
	if s.winner:
		return
	if s.rot != null:
		void_round(s, log)
		if s.winner:
			return
	for m in alive(s, "rats").filter(func(e): return STATS[e.t].mends):
		var hurt_ := alive(s, "rats").filter(func(o): return not is_same(o, m) and dist(o, m) <= 3 and o.hp < max_hp(o.t, "rats"))
		var w = first(sort_by(hurt_, func(a): return [a.hp - max_hp(a.t, "rats")]))
		if w != null:
			heal(w, mini(STATS[m.t].mends, max_hp(w.t, "rats") - w.hp), log)
	_boss_round(s, log)


func _boss_round(s: Dictionary, log: Array) -> void:
	var boss = null
	for u in alive(s, "rats"):
		if STATS[u.t].boss:
			boss = u
			break
	if boss == null:
		return
	var st = STATS[boss.t]
	rouse(s, null, log)
	if (st.dreams or st.shape == "rows") and not boss.woke and boss.hp <= max_hp(boss.t, "rats") / (2.0 if st.dreams else 3.0):
		boss.woke = true
		say(log, boss, "wakes")
	if st.eats and s.round % 2:
		var o = first(sort_by(alive(s, "rats").filter(func(o): return not is_same(o, boss) and STATS[o.t].kin == "rats" and dist(o, boss) <= 2), func(a): return [dist(a, boss), a.id]))
		if o != null:
			o.hp = 0
			o.gone = true
			_spent(o)
			boss.fed += 1
			say(log, o, "eaten")
			heal(boss, mini(8, max_hp(boss.t, "rats") - boss.hp), log)
	if s.round % 2:
		return # the rest act every second round
	if boss.t == "tempest":
		for f in s.fire.duplicate():
			if not f.has("mine") and f.p % W and soil(f.p % W - 1, f.p / W):
				light(s, f.p - 1, s.round, 1)
		for u in sort_by(crew(s), func(a): return [dist(a, boss)]):
			var d := towards(u, boss)
			var x: int = u.x + d[0]
			var y: int = u.y + d[1]
			if dist(u, boss) > 1 and soil(x, y) and at(s, x, y) == null:
				u.x = x
				u.y = y
				say(log, u, "wind")
		return
	if st.dreams:
		for u in crew(s):
			for d in DIRS:
				taint(s, u.x + d[0], u.y + d[1])
	if alive(s, "rats").size() >= CROWD:
		return
	if boss.t == "lich":
		var p = beside_open(s, boss)
		var d = null
		for u in s.units:
			if u.f == "rats" and u.hp <= 0 and not u.gone:
				d = u
				break
		if p != null and d != null and boss.raised < 2 and boss.hp > 4:
			boss.raised += 1
			boss.hp -= 4
			s.graves = s.graves.filter(func(g): return g.id != d.id)
			var lay: int = d.y * W + d.x
			s.bones = s.bones.filter(func(q): return q != lay)
			log.append({"id": boss.id, "x": boss.x, "y": boss.y, "n": 4, "blocked": 0})
			d.merge({"x": p.x, "y": p.y, "hp": half(d.t), "rose": true, "blk": 0, "dot": 0, "expo": false}, true)
			say(log, d, "rise")
	elif st.calls:
		call_in(s, boss, st.calls, log)


## a horror on corrupted ground may rise from any other patch, instead of walking. The Sleeper is too vast
func sinks(s: Dictionary, e: Dictionary) -> bool:
	return STATS[e.t].kin == "void" and not STATS[e.t].boss and not e.hobble and (on_rot(s, e) or STATS[e.t].dives or alive(s, "rats").any(func(o): return o.woke and STATS[o.t].dreams))


func rat_plan(s: Dictionary, id: int, log: Array) -> void:
	plot(s, id)
	var e = s.units[id]
	if snap(s, e, log):
		if e.hp <= 0:
			_spent(e)
		check(s)


func _by_water(p: Vector2i) -> bool:
	return DIRS.any(func(d): return inside(p.x + d[0], p.y + d[1]) and terrain(p.x + d[0], p.y + d[1]) == "W")


## pick the best tile to stand on and what to mark
func plot(s: Dictionary, id: int) -> void:
	var e = s.units[id]
	if e.hp <= 0 or s.winner:
		return
	e.sunk = false
	if e.t == "choir":
		choir_plan(s, e)
		return
	var st = STATS[e.t]
	var you := alive(s, "you")
	var foes := alive(s, "rats")
	var boss: bool = st.shy and not rage(s) and not e.rose
	var back: bool = boss and st.aloof and escort(s, e)
	var taken := []
	for o in foes:
		if not is_same(o, e) and o.mark != null:
			for t in mark_tiles(o):
				taken.append(Vector2i(t.x, t.y))
	var spots := reach(s, e).map(func(p): return [p, false])
	if sinks(s, e):
		var near := spots.map(func(q): return q[0])
		for p in s.rot:
			if at(s, p % W, p / W) == null and not near.has(cell(p)):
				spots.append([cell(p), true])
	var best_v := -INF
	var best = null
	var best_mark = null
	if st.homing: # lock on first, then keep about 3 tiles away; two nets never pick the same unit
		var busy := []
		for o in s.units:
			if not is_same(o, e) and o.hp > 0 and STATS[o.t].web:
				busy.append(o.prey)
		var near := crew(s).filter(func(u): return not busy.has(u.id)) if st.web else you
		var able := near.filter(func(u): return u.t != "captive" and dist(e, u) <= st.max + st.move)
		var u = pick_one(able if able.size() else (near if near.size() else you))
		for q in spots:
			var p: Vector2i = q[0]
			var v := rnd() - absi(dist(p, u) - 3) * 2 - (9 if taken.has(p) else 0)
			if not st.fly and _by_water(p):
				v -= 25 if INVOID else 1
			if on_rot(s, p):
				v += 2
			if v > best_v:
				best_v = v
				best = q
		e.sunk = best[1]
		e.x = best[0].x
		e.y = best[0].y
		e.mark = null
		e.prey = u.id if dist(e, u) <= st.max and (not st.web or u.t != "captive") else null
		e.hobble = false
		return
	var g = e.duplicate()
	for q in spots:
		var p: Vector2i = q[0]
		g.x = p.x
		g.y = p.y
		var v := rnd() * 3 + cover(g)
		if taken.has(p):
			v -= 14
		if not st.fly and not st.heavy and _by_water(p):
			v -= 25 if INVOID else (12 if boss else 3)
		if on_rot(s, p):
			v += 3
		if q[1]:
			v += 7 if st.dives else 3
		var close := nearest(you, p)
		if back:
			v += mini(6, close) * 4 - (30 if close < 4 else 0) + (4 if foes.any(func(o): return not is_same(o, e) and nearest(you, o) < close) else 0)
		else:
			v += -close * (0.6 if boss else 2.0)
		if st.max > 1 and you.any(func(u): return dist(p, u) == 1):
			v -= 4
		var kin := foes.filter(func(o): return not is_same(o, e) and STATS[o.t].kin == st.kin and dist(o, p) == 1).size()
		if st.kin == "company" and kin:
			v += 5
		if st.kin == "elementals":
			v -= kin * 2
		if s.fire.any(func(f): return f.has("mine") and f.p == p.y * W + p.x):
			v -= 6
		var mark = null
		var mv := 0.0
		for u in you:
			var m := {"x": u.x, "y": u.y}
			if st.chase:
				if dist(g, u) > (st.leap if st.leap else LUNGE) + 1:
					continue
			elif not in_range(g, u):
				continue
			var tiles := mark_tiles(g, m)
			if not st.chase and st.shape == "line" and not hits_tile(tiles, u):
				continue
			var w := 0.0
			for t in tiles:
				if t.x == p.x and t.y == p.y:
					continue
				var h = null
				for o in s.units:
					if o.hp > 0 and not is_same(o, e) and o.x == t.x and o.y == t.y:
						h = o
						break
				if h == null:
					continue
				var n := maxi(1, (splash() if t.side else power(e.t)) - cover(h))
				if h.f == "you":
					w += 6 + n * 2 + swarm(s, e, h) * 5 + (10 if n >= h.hp else 0) + (17 - h.hp) * 0.3
				else:
					w -= 14
			w -= taken.count(Vector2i(m.x, m.y)) * 1.5
			if w > mv:
				mv = w
				mark = m
		v += mv
		if v > best_v:
			best_v = v
			best = q
			best_mark = mark
	e.sunk = best[1] or (st.burrows and (e.x != best[0].x or e.y != best[0].y))
	e.x = best[0].x
	e.y = best[0].y
	if st.chase and best_mark != null:
		e.prey = at(s, best_mark.x, best_mark.y).id
	else:
		e.mark = best_mark
	e.hobble = false
	if st.heats:
		e.beat += 1
		if e.beat % 2 == 0:
			e.heat = int(ceil(max_hp(e.t, "rats") * 0.24))
			e.mark = {"x": e.x, "y": e.y}
			e.prey = null


# ---- rounds ----
## reinforcements all come early, so a fight builds and then ends: [round, type]
func waves(s: Dictionary) -> Array:
	if s.lesson != null:
		return []
	var P := place(s.run, s.floor)
	var w: Array = P.waves[s.level]
	if w.size() > 3 or s.elite:
		w = w.slice(0, -1)
	var out := w.map(func(v): return [SOON[v[0]], v[1]])
	if s.elite:
		for t in P.groups[0]:
			if t != "BOSS":
				out.append([2, t])
				break
	return out


func doorway(s: Dictionary):
	for p in [HOLE, Vector2i(8, 2), Vector2i(8, 4), Vector2i(7, 3), Vector2i(7, 4), Vector2i(7, 2), Vector2i(8, 1), Vector2i(8, 5)]:
		if not is_wall(p.x, p.y) and at(s, p.x, p.y) == null:
			return p
	return null


func arrive(s: Dictionary) -> void:
	if s.stalk == s.round and choir(s) == null:
		var p = appear(s)
		if p != null:
			var c := spawn(s, "choir", p.x, p.y, "rats")
			c.until = s.round + STAY
			s.black = true
			s.run.heard = true
			s.stalk = 0
		else:
			s.stalk += 1
	var due: Array = s.late.duplicate()
	for w in waves(s):
		if w[0] == s.round + 1:
			due.append(w[1])
	s.late = []
	if s.twist == "haunted" and (s.round + 1) % 2 == 0:
		due.append("haunt")
	for t in due: # at most CROWD at once; the rest wait their turn
		var p = doorway(s) if alive(s, "rats").size() < CROWD else null
		if p != null:
			spawn(s, t, p.x, p.y, "rats")
		else:
			s.late.append(t)


func coming(s: Dictionary) -> Array:
	return s.late.map(func(t): return [s.round + 1, t]) + waves(s).filter(func(w): return w[0] > s.round)


## hold out long enough with the prisoner alive and the enemy gives up
func hold_out(s: Dictionary) -> void:
	var c = captive(s)
	if not s.winner and s.rescue and c != null and c.hp > 0 and s.round >= RESCUE:
		s.winner = "you"
		s.why = "You held out. The enemy withdraws and the prisoner is free."
		for u in alive(s, "rats"):
			u.hp = 0
			u.fled = true
		settle(s)


func start_turn(s: Dictionary) -> void:
	if s.winner:
		return
	for e in s.units:
		e.sunk = false
		e.blinked = false
	s.round += 1
	for k in ["sung", "fed", "raised", "honed", "hooked"]:
		s[k] = false
	var orders: bool = s.round % 2 == 0 and alive(s, "rats").any(func(e): return STATS[e.t].orders)
	for u in s.units:
		u.blk = mini(15, u.blk) if tal(u, "bulwark") else (mini(5, u.blk) if hero(u) and rel(s, "anvil") else 0)
		if tal(u, "plated") and u.hp > 0:
			u.blk += 3
		u.struck = false
		u.turned = false
		u.rigged = false
		u.moved = false
		u.expo = u.open
		u.open = false
		u.hit = []
		if u.f == "rats" and u.hp > 0:
			u.blk = maxi(maxi(STATS[u.t].shieldup, 3 if u.champ else 0), maxi(5 if u.elite == "iron" else 0, 4 if orders and not STATS[u.t].orders else 0))
		if hero(u) and u.hp > 0:
			u.merge(FRESH, true)
			u.ap = maxi(0, ap_of(s) + (1 if u.gift == "hollow" else 0) + mini(save_of(u, s), u.ap) + u.edge - u.debt)
			u.edge = 0
			u.debt = 0
			draw_cards(u, hand_for(s, u))
	omens(s)


func discard(s: Dictionary) -> void:
	for u in s.units:
		if hero(u):
			u.disc.append_array(u.hand)
			u.disc.append_array(u.used)
			u.hand = []
			u.used = []


func check(s: Dictionary) -> void:
	if s.black and choir(s) == null:
		s.black = false
	if s.winner:
		return
	var foes := alive(s, "rats")
	var boss = null
	for u in s.units:
		if STATS[u.t].boss:
			boss = u
			break
	if crew(s).is_empty():
		s.winner = "rats"
		s.why = "Your whole squad has fallen."
	elif boss != null and boss.hp <= 0:
		s.winner = "you"
		s.why = "The %s is destroyed. The rest flee into the dark%s." % [STATS[boss.t].name, ", and the elite takes its prize with it" if foes.any(func(u): return u.elite != "") else ""]
		for u in foes:
			u.hp = 0
			u.fled = true
	elif foes.is_empty() and coming(s).is_empty():
		s.winner = "you"
		if s.units.any(func(u): return u.t == "choir" and not u.slain):
			s.why = "The singing stops. Whatever it was, it has gone, and you are still here."
		elif s.units.any(func(u): return u.slain):
			s.why = "The Choir is silent, and nothing else is left standing."
		else:
			s.why = "No enemies left standing."
	if s.winner == "you":
		settle(s)


# ---- the forecast: play the enemy turn on a copy and see what is lost ----
## the order enemies will act in, for those with a live threat
func turn_order(s: Dictionary) -> Array:
	return alive(s, "rats").filter(func(e): return threatens(e, s)).map(func(e): return e.id)


## id -> {by, lose, dead, parry}. by: who takes how much from whom; e is the enemy, or -1 when the round itself does it
func incoming(s: Dictionary) -> Dictionary:
	var c := clone(s)
	var by := {}
	if dark(s): # no warning about what you cannot see
		for e in alive(c, "rats"):
			if not seen(s, s.units[e.id]):
				_spent(e)
	for e in alive(c, "rats"):
		if not c.winner:
			var log := []
			rat_attack(c, e.id, log)
			_note(c, by, log, e.id)
	if not c.winner:
		var log := []
		end_round(c, log)
		_note(c, by, log, -1)
	load_state(s)
	var out := {}
	for u in alive(s):
		var v = c.units[u.id]
		out[u.id] = {"by": by.get(u.id, []), "lose": maxi(0, u.hp - v.hp), "dead": v.hp <= 0, "parry": v.edge > 0}
	return out


func _note(c: Dictionary, by: Dictionary, log: Array, e: int) -> void:
	for l in log:
		if not l.get("n", 0) or c.units[l.id].f != "you":
			continue
		if not by.has(l.id):
			by[l.id] = []
		var why: String = l.get("why", "")
		var found := false
		for o in by[l.id]:
			if o.e == e and (e >= 0 or o.why == why):
				o.n += l.n
				found = true
				break
		if not found:
			by[l.id].append({"e": e, "why": why, "n": l.n})


## damage from cards that a boss can still take before it strikes back, or null
func to_lash(u: Dictionary):
	if not STATS[u.t].lash or u.hp <= 0 or u.cut > 1:
		return null
	return u.hp - max_hp(u.t, "rats") * (2 - u.cut) / 3


## the forecast if this unit stood there instead, or null if it cannot go
func if_moved(s: Dictionary, id: int, x: int, y: int):
	var c := clone(s)
	if move_unit(c, id, x, y) == null or c.winner:
		load_state(s)
		return null
	var o := incoming(c)
	load_state(s)
	return o


## chasers with no way through right now that could still get one once the others have acted
func waiting(s: Dictionary) -> Array:
	var stuck := alive(s, "rats").filter(func(e): return e.prey != null and not threatens(e, s) and STATS[e.t].chase).map(func(e): return e.id)
	if stuck.is_empty():
		return []
	var c := clone(s)
	var out := []
	for e in alive(c, "rats"):
		if c.winner:
			break
		if threatens(e, c) and stuck.has(e.id):
			out.append(e.id)
		rat_attack(c, e.id, [])
	load_state(s)
	return out


## what card id would do to unit tid, and to your own side
func preview(s: Dictionary, uid: int, tid: int, id: String) -> Dictionary:
	var c := clone(s)
	var log := []
	var pay: int = CARDS[id].pay
	c.casting = true
	BY = ""
	c.units[uid].hp -= pay
	resolve(c, c.units[uid], c.units[tid], id, log)
	var friends := []
	for u in alive(s, "you"):
		var v = c.units[u.id]
		var lose: int = u.hp - (pay if u.id == uid else 0) - v.hp
		if lose > 0:
			friends.append({"id": u.id, "lose": lose, "dead": v.hp <= 0})
	var lash := false
	if log.any(func(l): return l.has("lash")):
		for i in s.units.size():
			var o = c.units[i]
			if STATS[o.t].lash and o.hp > 0 and o.cut > s.units[i].cut:
				lash = true
	var a = s.units[tid]
	var b = c.units[tid]
	var onto = victim(s, a) if CARDS[id].turn else null
	return {"lash": lash, "part": b.ph > a.ph, "lose": a.hp - b.hp, "dead": b.hp <= 0, "rises": b.rose and not a.rose,
		"combo": combo(s, s.units[uid], a, id), "friends": friends, "onto": onto.id if onto != null else -1}


# ---- what runs earn. p is the record kept on this device ----
func fresh_file() -> Dictionary:
	return {"deep": 0, "wins": 0, "step": -1, "rift": 0, "bosses": [], "hero": {}, "elites": 0, "saves": 0, "pits": 0, "parries": 0, "clean": 0}


## how far along a goal is: [have, need]
func goal_at(p: Dictionary, g: Dictionary) -> Array:
	match g.id:
		"berserker":
			return [mini(1, p.bosses.size() if p.bosses.size() else (1 if p.deep >= 2 else 0)), 1]
		"alchemist":
			return [p.wins, 1]
		"trapper":
			return [p.pits, 10]
		"necromancer":
			return [1 if p.bosses.any(func(b): return THEMES.undead.bosses.has(b)) else 0, 1]
		"splint":
			return [p.saves, 1]
		"bounty":
			return [p.elites, 3]
		"anvil":
			return [p.parries, 15]
		"lodestone":
			return [p.pits, 25]
		"bloodstone":
			return [p.bosses.size(), 5]
		"hourglass":
			return [p.wins, 3]
		"tincrown":
			return [1 if p.step >= 2 else 0, 1]
		"quicksilver":
			return [p.clean, 1]
	var h: Array = p.hero.get(g.of, [0, 0])
	return [h[1], 1] if g.text.begins_with("Win a run") else [mini(4, h[0]), 4]


func earned(p: Dictionary) -> Array:
	var out := []
	for g in GOALS:
		var v := goal_at(p, g)
		if v[0] >= v[1]:
			out.append(g.id)
	return out


## a finished fight goes on the record once
func tally(p: Dictionary, s: Dictionary) -> Dictionary:
	if s.tallied or s.run.practice or not s.winner:
		return p
	s.tallied = true
	var f: int = s.floor + 1
	var b: String = place(s.run, s.floor).boss
	p.pits += s.drowned
	p.parries += s.parried
	if s.fell.size():
		s.run.lost = true
	if s.winner != "you":
		return p
	p.deep = maxi(p.deep, f)
	if b and not p.bosses.has(b):
		p.bosses.append(b)
	if s.beat:
		p.elites += 1
	var c = captive(s)
	if c != null and c.hp > 0:
		p.saves += 1
	for m in s.run.squad:
		if not p.hero.has(m.t):
			p.hero[m.t] = [0, 0]
		var h: Array = p.hero[m.t]
		h[0] = maxi(h[0], f)
		if s.floor == LAST:
			h[1] += 1
	if s.floor == LAST:
		p.wins += 1
		p.step = maxi(p.step, s.run.step)
		if not s.run.lost:
			p.clean += 1
	if s.floor == END:
		p.rift += 1
	return p

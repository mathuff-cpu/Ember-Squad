class_name Pix
extends RefCounted
## Every picture in the game. Sprites come from art/, small icons are grids of letters in data/ui.json.

const BG := Color("120e18")
const PANEL := Color("231c2e")
const INK := Color("f1ecdf")
const DIM := Color("b9b0c9")
const LINE := Color("4a3f60")
const GOLD := Color("f6c445")
const EMBER := Color("f0703a")
const RED := Color("ff5a4d")
const TIDE := Color("55b4e8")
const OK := Color("8dffab")
const DARK := Color("18121f")
const VIOLET := Color("c9a4ff")
const CARD := {"atk": Color("93291c"), "ally": Color("1f5f7d"), "tile": Color("4a5a2a"), "eco": Color("8a5f10")}
const TINT := {"rats": Color("6f8f3a"), "elementals": Color("c8562a"), "undead": Color("3f8f86"), "company": Color("6d7fa8"), "void": Color("7a35c8")}

var ui: Dictionary
var _made := {}


func _init() -> void:
	ui = Rules.whole(JSON.parse_string(FileAccess.get_file_as_string("res://data/ui.json")))


## kept once loaded: a picture used only while drawing would otherwise be freed before it reaches the screen
func _art(path: String) -> Texture2D:
	if not _made.has(path):
		_made[path] = load("res://art/%s.png" % path)
	return _made[path]


func unit(id: String) -> Texture2D:
	return _art("units/" + id)


## the sprite of a unit or squad member, in the colours of its path
func face(m: Dictionary) -> Texture2D:
	return unit("%s_%s" % [m.t, m.spec] if m.spec else m.t)


func unit_of(t: String) -> Texture2D:
	return unit(t)


## a painting for one act's rooms. The small ones are doubled, so the board knows to draw them smooth
func room(id: String, act: int) -> Texture2D:
	var path := "rooms/%s_%d" % [id, act]
	if not _made.has(path):
		var tex: Texture2D = load("res://art/%s.webp" % path)
		if tex.get_width() <= 64:
			var img := tex.get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_CUBIC)
			tex = ImageTexture.create_from_image(img)
		_made[path] = tex
	return _made[path]


## corrupted ground on tile p: its piece of one big painting, with ragged edges
func rot(p: int) -> Texture2D:
	var key := "rot%d" % p
	if not _made.has(key):
		var all := room("rot", 4).get_image()
		var edge := room("edge", 4).get_image()
		all.convert(Image.FORMAT_RGBA8)
		edge.convert(Image.FORMAT_RGBA8)
		var n := edge.get_size()
		var one := Vector2i(all.get_width() / Rules.W, all.get_height() / Rules.H)
		var img := all.get_region(Rect2i(Vector2i(p % Rules.W, p / Rules.W) * one, one))
		img.resize(n.x, n.y, Image.INTERPOLATE_CUBIC)
		for y in n.y:
			for x in n.x:
				img.set_pixel(x, y, Color(img.get_pixel(x, y), edge.get_pixel(x, y).a))
		_made[key] = ImageTexture.create_from_image(img)
	return _made[key]

func status(id: String) -> Texture2D:
	return _art("icons/" + id)


func icon(id: String, accent := Color("ffcf5a")) -> Texture2D:
	return _grid("i" + id + accent.to_html(), ui.GRID[id], {"w": Color.WHITE, "a": accent, "k": DARK})


## fire, blue fire, bones and traps
func mark(id: String) -> Texture2D:
	var ink := {}
	for k in ui.INK:
		ink[k] = Color(ui.INK[k])
	if id == "trap":
		ink.merge({"k": Color("dfe4f0"), "g": Color("8d95ab"), "w": Color("c9402a")}, true)
	return _grid("m" + id, ui.PIX[id], ink)


func _grid(key: String, rows: Array, ink: Dictionary) -> Texture2D:
	if _made.has(key):
		return _made[key]
	var img := Image.create_empty(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			if ink.has(rows[y][x]):
				img.set_pixel(x, y, ink[rows[y][x]])
	_made[key] = ImageTexture.create_from_image(img)
	return _made[key]


## the one picture that says what a card is for
func card_icon(R: Rules, unit_type: String, c: Dictionary) -> Texture2D:
	if c.kind == "tile":
		return icon("skull") if c.raise else (icon("burst", Color("ff8a5a")) if c.burst else icon("trap", Color("cfe67a")))
	if c.command:
		return icon("sword")
	if c.riseall:
		return icon("skull")
	if c.bargain:
		return icon("bolt")
	if c.kind == "ally":
		if c.heal:
			return icon("heart", Color("ff7a8a"))
		if c.thorn:
			return icon("thorns", TIDE)
		if c.block:
			return icon("shield", Color("3f9fd0"))
		if c.give or c.surge or c.over or c.still:
			return icon("bolt")
		if c.fetch:
			return icon("cards", Color("c99a2e"))
		if c.spring:
			return icon("trap", Color("cfe67a"))
		return icon("up") if c.buff or c.echo else icon("boot")
	if c.slam or c.taunt:
		return icon("shield", Color("3f9fd0"))
	if c.turn or c.rig:
		return icon("strings")
	if c.swap:
		return icon("swap")
	if c.pull or c.gather:
		return icon("pull")
	if c.push or c.nudge or c.scatter:
		return icon("push")
	if c.stun:
		return icon("stop", Color("c8231b"))
	if c.hobble or c.vsHobble:
		return icon("net")
	if c.acid or c.react:
		return icon("drop", Color("b8f03a"))
	if c.burn or c.soot or c.combust or c.vsFire or c.burnGain:
		return icon("flame", Color("ffb03a"))
	if c.leech or c.killHeal:
		return icon("heart", Color("ff7a8a"))
	if c.kill or c.cull or c.desperate or c.rout:
		return icon("skull")
	if c.expose or c.vsExposed:
		return icon("crack", RED)
	if c.all or c.spread or c.wideHit or c.chain or c.blast or c.crowd or c.behind:
		return icon("burst")
	return icon("arrow") if R.STATS[unit_type].max > 1 else icon("sword")


## the number on a card's face for this unit right now: [text, is it lifted above normal]
func card_number(R: Rules, S: Dictionary, me: Dictionary, id: String) -> Array:
	var c = R.CARDS[id]
	if c.kind == "atk":
		var hit = R.card_hit(S, me, id)
		return ["", false] if hit == null else [str(hit.n), hit.up]
	if c.kind == "tile":
		return [str(c.trap) if c.trap else (str(c.burst) if c.burst else ""), false]
	if c.bargain:
		return ["+%d" % c.bargain, false]
	if c.heal or c.block:
		return [str(c.heal if c.heal else c.block), false]
	for k in ["give", "surge", "over", "still", "buff"]:
		if c[k]:
			return ["+%d" % int(c[k]), false]
	for k in ["fetch", "thorn"]:
		if c[k]:
			return [str(c[k]), false]
	return ["", false]


static func box(bg: Color, border: Color, width := 2, pad := 8) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(width)
	b.set_content_margin_all(pad)
	return b

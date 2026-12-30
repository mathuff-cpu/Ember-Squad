class_name Room
extends Control
## The painted room under the board: moving lava, the floor with its holes, the torch wall, and the light.
## Paintings are in art/rooms, named by act: 0 sewer, 1 forge, 2 crypt, 3 keep, 4 void.

const T := Board.T
const W := Board.W
const H := Board.H
const WALL := Rect2(-5, -23, Board.SIZE.x + 10, 18)

## how deep the wall of a hole looks, in percent of a tile
const FACE := [32, 32, 88, 24, 0]
## t: torch colour. h: power and colour of the light a hazard gives off. a: light everywhere
const LIGHT := [
	{"t": [1, 0.6, 0.32], "h": [0.62, 0.3, 1, 0.35], "a": [0.33, 0.37, 0.36], "glow": true},
	{"t": [1, 0.55, 0.3], "h": [1.05, 1, 0.42, 0.12], "a": [0.36, 0.34, 0.45], "glow": true},
	{"t": [0.45, 0.72, 1], "h": [0, 0, 0, 0], "a": [0.34, 0.35, 0.5], "glow": true},
	{"t": [1, 0.62, 0.34], "h": [0.28, 0.2, 0.85, 0.9], "a": [0.36, 0.38, 0.44], "glow": true},
	{"t": [0.75, 0.46, 0.98], "h": [0.55, 0.62, 0.25, 1], "a": [0.38, 0.37, 0.47], "glow": false},
]
const PICKUP_LIGHT := {"A": [0.85, 1, 0.6, 0.28], "S": [0.6, 0.25, 0.95, 0.9], "T": [0.7, 0.72, 0.35, 1]}
const MOST_LIGHTS := 80 ## must match the shader
const MOST_PILLARS := 30

## two copies of the lava slide over each other, the brighter one winning
const LAVA := "shader_type canvas_item;
uniform sampler2D lava : filter_linear;
float sway(float seconds) { return smoothstep(0.0, 1.0, abs(fract(TIME / seconds / 2.0) * 2.0 - 1.0)) * 2.0 - 1.0; }
void fragment() {
	vec2 a = (UV + 0.04 - vec2(0.02, 0.015) * sway(19.0)) / 1.08;
	vec2 b = (UV + 0.04 + vec2(0.02, 0.015) * sway(13.0)) / 1.08;
	vec3 under = texture(lava, a).rgb;
	vec3 over = texture(lava, vec2(1.0 - b.x, b.y)).rgb;
	COLOR = vec4(mix(under, max(under, over), 0.525 + 0.225 * sin(TIME * TAU / 5.0)), 1.0);
}"

## worked out once for each room, small, then stretched. Pillars cast shadows
const SHINE := "shader_type canvas_item;
uniform vec4 place[80]; // x, y, power
uniform vec4 tint[80];
uniform vec4 pillar[30];
uniform int lights = 0;
uniform int pillars = 0;
uniform vec3 all_over;
uniform bool glow;
uniform sampler2D holes : filter_nearest;
void fragment() {
	vec2 p = UV * vec2(9.0, 7.0);
	vec3 sum = all_over;
	if (glow && texture(holes, UV).r > 0.5) {
		sum = vec3(9.0);
	} else {
		for (int i = 0; i < lights; i++) {
			vec2 d = (place[i].xy - p) * vec2(1.0, 0.95);
			float far = dot(d, d);
			if (far > 14.0 || (place[i].z < 0.4 && far > 4.0)) { continue; }
			float k = place[i].z / (0.55 + far * 1.15) * (1.0 - far / 14.0);
			for (int j = 0; j < pillars; j++) {
				float t = clamp(dot(pillar[j].xy - p, d) / max(far, 0.0001), 0.0, 1.0);
				float gap = length(p + d * t - pillar[j].xy);
				if (t > 0.02 && gap < 0.42) { k *= 0.25 + 0.75 * max(0.0, (gap - 0.2) / 0.22); }
			}
			sum += tint[i].rgb * k;
		}
	}
	COLOR = vec4(1.0 - exp(-1.25 * sum), 1.0);
}"

const MULTIPLY := "shader_type canvas_item;
render_mode blend_mul;
uniform float dim = 1.0;
void fragment() {
	float flicker = 0.97 + 0.02 * sin(TIME * 2.7) + 0.01 * sin(TIME * 7.1);
	COLOR = vec4(mix(vec3(1.0), texture(TEXTURE, UV).rgb, flicker) * dim, 1.0);
}"

var g # the Game
var _act := -1
var _key := ""
var _time := 0.0
var _flame := -1
var _lava := ColorRect.new()
var _floor := Control.new()
var _light := TextureRect.new()
var _small := SubViewport.new()
var _shine := ColorRect.new()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	show_behind_parent = true
	texture_filter = TEXTURE_FILTER_LINEAR
	size = Board.SIZE
	_small.size = Vector2i(W * 12, H * 12)
	_small.disable_3d = true
	_small.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_shine.size = _small.size
	_shine.material = _shader(SHINE)
	_small.add_child(_shine)
	add_child(_small)
	_lava.material = _shader(LAVA)
	_floor.draw.connect(_draw_floor)
	_light.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_light.texture = _small.get_texture()
	_light.material = _shader(MULTIPLY)
	for c in [_lava, _floor, _light]:
		c.size = Board.SIZE
		c.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(c)


static func _shader(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m


## called on every change; only does work when the room itself is different
func look(view: Dictionary) -> void:
	_act = view.act
	_light.material.set_shader_parameter("dim", 0.7 if view.dark else 1.0)
	var key := "%d" % _act
	for p in W * H:
		key += g.R.terrain(p % W, p / W)
	key += str(g.S.taken.keys(), view.rot)
	if key == _key:
		return
	_key = key
	_lava.visible = _act != 4
	if _act != 4:
		_lava.material.set_shader_parameter("lava", g.pix.room("lava", _act))
	_floor.queue_redraw()
	queue_redraw()
	_work_out_light(view.rot)


func _work_out_light(rot: Array) -> void:
	var l: Dictionary = LIGHT[_act]
	var place := PackedVector4Array()
	var tint := PackedVector4Array()
	var pillars := PackedVector4Array()
	var add := func(x: float, y: float, q: Array):
		if place.size() < MOST_LIGHTS:
			place.append(Vector4(x, y, q[0], 0))
			tint.append(Vector4(q[1], q[2], q[3], 0))
	for x in [1.5, 4.5, 7.5]:
		add.call(x, -0.25, [1.9] + l.t)
	var holes := Image.create_empty(W, H, false, Image.FORMAT_R8)
	for y in H:
		for x in W:
			var k: String = g.R.terrain(x, y)
			if k == "W":
				holes.set_pixel(x, y, Color.WHITE)
				if l.h[0]:
					add.call(x + 0.5, y + 0.5, l.h)
			elif k == "M" and pillars.size() < MOST_PILLARS:
				pillars.append(Vector4(x + 0.5, y + 0.62, 0, 0))
			elif PICKUP_LIGHT.has(k) and not g.S.taken.has(k):
				add.call(x + 0.5, y + 0.6, PICKUP_LIGHT[k])
	if _act == 4:
		for p in rot:
			add.call(p % W + 0.5, p / W + 0.5, [0.3, 0.72, 0.3, 1])
	var m: ShaderMaterial = _shine.material
	m.set_shader_parameter("lights", place.size())
	m.set_shader_parameter("pillars", pillars.size())
	place.resize(MOST_LIGHTS)
	tint.resize(MOST_LIGHTS)
	pillars.resize(MOST_PILLARS)
	m.set_shader_parameter("place", place)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("pillar", pillars)
	m.set_shader_parameter("all_over", Vector3(l.a[0], l.a[1], l.a[2]))
	m.set_shader_parameter("glow", l.glow)
	m.set_shader_parameter("holes", ImageTexture.create_from_image(holes))
	_small.render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(dt: float) -> void:
	_time += dt
	if _act >= 0 and int(_time / 0.12) != _flame:
		_flame = int(_time / 0.12)
		queue_redraw()


## the wall behind the room, with its three torches
func _draw() -> void:
	if _act < 0:
		return
	draw_rect(Rect2(Vector2(-5, -5), Board.SIZE + Vector2(10, 10)), Pix.LINE)
	draw_rect(WALL, Pix.LINE)
	var out: bool = g.board.view.dark
	draw_texture_rect(g.pix.room("wall", _act), WALL.grow_individual(-3, -3, -3, 0), false, Color(0.4, 0.4, 0.4) if out else Color.WHITE)
	if out:
		return
	var fire: Texture2D = g.pix.room("torch", _act if _act in [2, 4] else 1)
	var a := 1.0
	if g.S.stalk == g.S.round: # they gutter the turn before something comes
		a = 0.75 if _flame % 4 < 2 else 0.15
	for i in 3:
		var at := Vector2((i + 0.5) / 3.0 * Board.SIZE.x - 8, WALL.position.y - 8)
		draw_texture_rect_region(fire, Rect2(at, Vector2(16, 21)), Rect2((_flame + i * 2) % 6 * 24, 0, 24, 32), Color(1, 1, 1, a))


func _hole(x: int, y: int) -> bool:
	return g.R.inside(x, y) and g.R.terrain(x, y) == "W"


## everything but the holes, which show the lava behind, and the sides of the holes
func _draw_floor() -> void:
	if _act < 0:
		return
	var painting: Texture2D = g.pix.room("floor", _act)
	var piece := painting.get_size() / Vector2(W, H)
	for y in H:
		for x in W:
			var r := Rect2(x * T, y * T, T, T)
			if not _hole(x, y) or _act == 4:
				_floor.draw_texture_rect_region(painting, r, Rect2(Vector2(x, y) * piece, piece))
				if g.R.terrain(x, y) == "F":
					_floor.draw_texture_rect(g.pix.room("rubble", _act), Rect2(x * T, (y + 0.125) * T, T, T * 0.875), false)
				continue
			if not _hole(x - 1, y):
				_shade(Rect2(r.position, Vector2(T * 0.1, T)), Color("0a0408bb"), Color("0a040800"), true)
			if not _hole(x + 1, y):
				_shade(Rect2(r.position + Vector2(T * 0.92, 0), Vector2(T * 0.08, T)), Color("0a040800"), Color("0a040877"), true)
			if not _hole(x, y - 1):
				var deep: float = FACE[_act] / 100.0
				var face: Texture2D = g.pix.room("face", _act)
				var w := face.get_width() / float(W)
				_floor.draw_texture_rect_region(face, Rect2(r.position, Vector2(T, T * deep)), Rect2(x * w, 0, w, face.get_height()))
				if deep < 0.8:
					_shade(Rect2(r.position + Vector2(0, T * deep), Vector2(T, T * 0.14)), Color("050308aa"), Color("05030800"), false)


func _shade(r: Rect2, from: Color, to: Color, across: bool) -> void:
	_floor.draw_polygon([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)],
		[from, to, to, from] if across else [from, from, to, to])

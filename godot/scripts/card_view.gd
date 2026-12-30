class_name CardView
extends Control
## One card in the hand. Click to aim it, click again to put it back, or drag it on to its target.

signal picked
signal dragged

var g # the Game
var me: Dictionary
var id := ""
var held := false
var ready_ := true
var starred := false
var _press := Vector2.INF
var _over := false


func _ready() -> void:
	var c = g.R.CARDS[id]
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.text = c.text
	t.scroll_active = false
	t.mouse_filter = MOUSE_FILTER_IGNORE
	t.position = Vector2(8, 78)
	t.size = custom_minimum_size - Vector2(14, 82)
	# long rules get smaller letters rather than being cut off
	var f := 13
	while f > 9 and _height(c.text, f, t.size.x) > t.size.y:
		f -= 1
	t.add_theme_font_size_override("normal_font_size", f)
	t.add_theme_color_override("default_color", Color("f1ecdf") if ready_ else Color("a59db3"))
	add_child(t)
	mouse_entered.connect(func():
		_over = true
		queue_redraw())
	mouse_exited.connect(func():
		_over = false
		queue_redraw())


func _height(text: String, f: int, w: float) -> float:
	return get_theme_default_font().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, f).y


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press = e.position
		elif _press != Vector2.INF:
			_press = Vector2.INF
			picked.emit()
	elif e is InputEventMouseMotion and _press != Vector2.INF and e.position.distance_to(_press) > 12:
		_press = Vector2.INF
		dragged.emit()


func _draw() -> void:
	var c = g.R.CARDS[id]
	var bg: Color = Pix.CARD.eco if c.eco else Pix.CARD[c.kind]
	if not ready_:
		bg = bg.lerp(Color("1c1725"), 0.72)
	elif _over:
		bg = bg.lightened(0.08)
	var r := Rect2(Vector2(0, 0 if held else 6), size - Vector2(0, 6))
	draw_rect(r, bg)
	draw_rect(Rect2(r.position + Vector2(0, 70), Vector2(r.size.x, r.size.y - 70)), Color(0, 0, 0, 0.22))
	draw_rect(r.grow(-1), Pix.GOLD if held else (Color(1, 1, 1, 0.55) if _over and ready_ else Color(0, 0, 0, 0.5)), false, 4 if held else 2)
	var dim := 1.0 if ready_ else 0.5
	var f := Game.bold()
	draw_rect(Rect2(r.position + Vector2(5, 5), Vector2(24, 24)), Color(Pix.GOLD, dim))
	draw_string(f, r.position + Vector2(5, 23), str(c.cost), HORIZONTAL_ALIGNMENT_CENTER, 24, 18, Pix.DARK)
	var size_ := 16
	while size_ > 11 and f.get_string_size(c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x > size.x - 40:
		size_ -= 1
	draw_string(f, r.position + Vector2(34, 23), c.name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 38, size_, Color(1, 1, 1, dim))
	draw_texture_rect(g.pix.card_icon(g.R, me.t, c), Rect2(r.position + Vector2(10, 34), Vector2(32, 32)), false, Color(1, 1, 1, dim))
	var n: Array = g.pix.card_number(g.R, g.S, me, id)
	draw_string(f, r.position + Vector2(50, 60), n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(Pix.OK if n[1] else Color.WHITE, dim))
	if starred:
		draw_string_outline(f, r.position + Vector2(size.x - 34, 58), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 5, Pix.DARK)
		draw_string(f, r.position + Vector2(size.x - 34, 58), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Pix.GOLD)

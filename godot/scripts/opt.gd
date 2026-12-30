class_name Opt
extends PanelContainer
## A row that can be chosen: a picture, a name, and as much text as it needs. Works with mouse and keyboard.

signal pressed

var live := true
var chosen := false
var tint := Pix.LINE


## pic: a Texture2D, a String for a small coloured chip, or null
static func make(pic, name_: String, text: String, live_ := true, chosen_ := false, tint_ := Pix.LINE, big := 48) -> Opt:
	var o := Opt.new()
	o.live = live_
	o.chosen = chosen_
	o.tint = tint_
	o.size_flags_horizontal = SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = MOUSE_FILTER_IGNORE
	o.add_child(h)
	if pic is Texture2D:
		h.add_child(picture(pic, big))
	elif pic is String and pic:
		var l := Label.new()
		l.text = pic
		l.custom_minimum_size = Vector2(38, 38)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_vertical = SIZE_SHRINK_BEGIN
		l.add_theme_font_override("font", Game.bold())
		l.add_theme_font_size_override("font_size", 22)
		l.add_theme_stylebox_override("normal", Pix.box(tint_ if tint_ != Pix.LINE else Color("5a2a9c"), Pix.DARK, 1, 2))
		h.add_child(l)
	h.add_child(rich(("[b]%s[/b]\n" % name_ if name_ else "") + text))
	return o


static func picture(t: Texture2D, big := 48) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(big, big)
	r.size_flags_vertical = SIZE_SHRINK_BEGIN
	r.mouse_filter = MOUSE_FILTER_IGNORE
	return r


static func rich(text: String, size_ := 16) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.size_flags_horizontal = SIZE_EXPAND_FILL
	r.mouse_filter = MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", size_)
	r.add_theme_font_size_override("bold_font_size", size_)
	r.text = text
	return r


func _ready() -> void:
	if live:
		focus_mode = FOCUS_ALL
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for s in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
			s.connect(_paint)
	else:
		mouse_filter = MOUSE_FILTER_IGNORE
	_paint()


func _paint() -> void:
	var over := live and (has_focus() or Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position()))
	var bg := Color("3a2f1e") if chosen else (Color("33293f") if over else (Pix.PANEL if live else Color("1a1522")))
	add_theme_stylebox_override("panel", Pix.box(bg, Pix.GOLD if chosen or over else tint, 2, 10))


func _gui_input(e: InputEvent) -> void:
	if not live:
		return
	if (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and Rect2(Vector2.ZERO, size).has_point(e.position)) or e.is_action_pressed("ui_accept"):
		accept_event()
		pressed.emit()

class_name HeroButton
extends Button
## One of your units beside the board: health, block, what it has left to do, and what it stands to lose.

var g # the Game
var u: Dictionary
var risk = null ## its entry in the forecast


func _draw() -> void:
	var f := Game.bold()
	var on: bool = u.id == g.sel
	var done: bool = not g.can(u)
	var c := Color(1, 1, 1, 0.5 if done else 1.0)
	if on:
		draw_rect(Rect2(Vector2.ZERO, size), Color("3a2f1e"))
		draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Pix.GOLD, false, 2)
	draw_texture_rect(g.pix.face(u), Rect2(6, 5, 48, 48), false, c)
	draw_string(f, Vector2(64, 23), g.R.title_of(u), HORIZONTAL_ALIGNMENT_LEFT, 150, 17, Color(Pix.GOLD if on else Pix.INK, c.a))
	# what it has left: a blue square for its move, a gold one for each point
	var x := 64.0
	if g.R.can_move(g.S, u):
		draw_rect(Rect2(x, 34, 14, 14), Color("58a0ff"))
		x += 20
	for i in u.ap:
		draw_rect(Rect2(x, 34, 14, 14), Color(Pix.GOLD, c.a))
		x += 18
	var top: int = maxi(u.hp, g.R.max_hp(u.t, u.f))
	var lose: int = 0 if risk == null or g.busy else mini(u.hp, risk.lose)
	var bar := Rect2(222, 34, 190, 14)
	draw_string(f, Vector2(222, 24), "%d/%d" % [u.hp, g.R.max_hp(u.t, u.f)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Pix.INK)
	if u.blk:
		draw_string(f, Vector2(290, 24), "+%d block" % u.blk, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("9fdcf5"))
	draw_rect(bar, Pix.DARK)
	bar = bar.grow(-2)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * (u.hp - lose) / top, bar.size.y)), Pix.EMBER)
	if lose:
		draw_rect(Rect2(bar.position + Vector2(bar.size.x * (u.hp - lose) / top, 0), Vector2(bar.size.x * lose / top, bar.size.y)), Color("ffe9e0"))
		draw_rect(Rect2(size.x - 86, 14, 74, 30), Color("c8231b"))
		draw_string(f, Vector2(size.x - 86, 36), "KO" if risk.dead else "−%d" % risk.lose, HORIZONTAL_ALIGNMENT_CENTER, 74, 20, Color.WHITE)
	elif risk != null and risk.parry and not g.busy:
		draw_rect(Rect2(size.x - 86, 14, 74, 30), Color("1d5f8a"))
		draw_string(f, Vector2(size.x - 86, 35), "Parry", HORIZONTAL_ALIGNMENT_CENTER, 74, 18, Color.WHITE)

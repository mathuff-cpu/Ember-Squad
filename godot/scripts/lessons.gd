class_name Lessons
extends RefCounted
## Five small boards, each about one idea. They never touch a run in progress.

const LIST := [
	{"t": "Red tiles", "p": "You see every enemy attack before it lands. A red tile will be hit when you end your turn, and the red number on a hero is the HP it would lose.",
		"team": ["paladin"], "water": [], "foes": [["brute", 4, 3, 18, [3, 3], null]], "at": [[3, 3]], "hands": [[]],
		"done": "It hit empty floor. Dodging is free, and you will do it all the time.",
		"miss": "It was still standing on a red tile. Move it somewhere with no red outline first."},
	{"t": "Cards and points", "p": "Every turn a hero gets one free move, shown as a blue square, and 3 points to spend on cards, shown as gold squares. A card's cost is in its corner.",
		"team": ["paladin"], "water": [], "foes": [["gnawer", 5, 3, 5, null, null]], "at": [[2, 3]], "hands": [["strike", "guard"]],
		"done": "The number on an enemy is always exactly what it will lose. KO means it falls.",
		"miss": "Click Strike, then the Gnawer, before you end the turn."},
	{"t": "Shoving", "p": "Some enemies have too much HP to beat head on. The room can do it for you: sludge, lava and pits swallow almost anything you push in.",
		"team": ["paladin"], "water": [[5, 3], [5, 2], [6, 3]], "foes": [["brute", 4, 3, 18, [3, 3], null]], "at": [[2, 3]], "hands": [["strike", "shove", "guard"]],
		"done": "Gone, for 1 point. Shoving an enemy into a wall or another enemy hurts as well, and a shoved enemy often misses.",
		"miss": "Shove pushes straight away from the Paladin, so stand on the opposite side from the sludge."},
	{"t": "Block and Parry", "p": "Some attacks follow you wherever you go, like the Seeker Spark here. You cannot dodge those. You block them.",
		"team": ["paladin", "archer"], "water": [], "foes": [["spark", 7, 3, 5, null, 1]], "at": [[2, 3], [2, 4]], "hands": [["guard"], []],
		"done": "That was a Parry. Stop an attack completely and that hero has 1 more point next turn, and the attacker starts it Exposed.",
		"miss": "The Archer took the hit. Guard can go on any unit within 2 tiles: click Guard, then the Archer."},
	{"t": "Working together", "p": "Exposed enemies take 2 more damage from every hit for the rest of the turn. So the order you play things in matters more than any one card.",
		"team": ["paladin", "archer"], "water": [], "foes": [["brute", 4, 3, 18, [3, 3], null]], "at": [[3, 3], [2, 2]], "hands": [["strike", "sunder"], ["shoot", "follow"]],
		"done": "18 damage in one turn from cards that say 2, 5, 3 and 3. Follow-up even gave its points back, because the Paladin had already hit.",
		"miss": "Sunder first, then Strike. Then the Archer: Follow-up gives its points back, which pays for Shoot."},
]

var g # the Game


func _init(game) -> void:
	g = game


func make(i: int) -> Dictionary:
	var R: Rules = g.R
	var L = LIST[i]
	var run = R.new_run(0, L.team, ["rats", "elementals", "undead"]).run
	run.practice = true
	run.relics = []
	var grid := []
	for y in Rules.H:
		var row := ""
		for x in Rules.W:
			row += "W" if [x, y] in L.water else "."
		grid.append(row)
	var s := R.new_fight(run, {"group": 0, "map": 0, "flip": false, "grid": grid, "twist": "", "elite": false, "rescue": false, "weak": false, "affix": ""})
	s.lesson = i
	s.end = ""
	s.stalk = 0
	s.graves = []
	s.units = s.units.filter(func(u): return u.f == "you")
	for k in s.units.size():
		var u = s.units[k]
		u.x = L.at[k][0]
		u.y = L.at[k][1]
		u.draw = u.hand + u.draw + u.disc
		u.hand = L.hands[k].duplicate()
		u.ap = 3
	for f in L.foes:
		var e := R.spawn(s, f[0], f[1], f[2], "rats", {"hp": f[3], "blk": 0, "prey": f[5]})
		if f[4] != null:
			e.mark = {"x": f[4][0], "y": f[4][1]}
	return s


func say() -> String:
	var S = g.S
	match S.lesson:
		0:
			return "Off the red. Now press End turn and watch it miss." if S.units[0].moved else "Your Paladin is standing on a red tile. Click a blue tile outside the red ones, or drag the Paladin there."
		1:
			if g.kind() == "atk":
				return "Now click the Gnawer. The gold dot is where the Paladin will stop."
			return "Drag the red Strike card on to the Gnawer. Or click the card, then the Gnawer. It is out of range, but the Paladin walks up by itself."
		2:
			return "The Brute has 18 HP, and Strike only takes 5. But there is sludge right behind it. Click Shove, then the Brute."
		3:
			return "A blue Parry tag: the block will stop all of it. End the turn." if S.units[1].blk else "The Spark is locked on to your Archer. Pick the Paladin, click Guard, then click the Archer."
	return "Fell the Brute this turn. " + ("It is Exposed. Now hit it with everything. A star means a card's bonus is ready." if S.units[2].expo else "Start with Sunder to Expose it, then hit it with everything else.")


## true: passed. false: missed. null: still going
func _goal():
	var S = g.S
	match S.lesson:
		0:
			return S.units[0].hp >= 17 if S.round > 1 else null
		3:
			return S.parried > 0 if S.round > 1 or S.winner else null
	if g.R.alive(S, "rats").is_empty():
		return true
	return false if S.round > 1 else null


## has this lesson been passed or missed? Then its closing screen takes over
func check() -> bool:
	var S = g.S
	var v = _goal()
	if v == null and S.winner != "rats":
		return false
	var won: bool = v != null and v
	S.end = "pass" if won else "miss"
	g.gen += 1
	g.busy = false
	g.note = ""
	g.card = -1
	g.look = null
	g.sound.play("win" if won else "back")
	if won and S.lesson == LIST.size() - 1:
		g.store.d.file.taught = 1
		g.store.save()
	g.screens.fresh()
	g.refresh()
	return true

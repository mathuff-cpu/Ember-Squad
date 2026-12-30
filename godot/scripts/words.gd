class_name Words
extends RefCounted
## Turns the state of a fight into sentences: what a unit does, who will hurt whom, and what went wrong.
## Text uses BBCode, for RichTextLabel.

const HAZ := ["Sludge", "Lava", "Pit", "Deep water", "Vortex"]
const HOW := {"fire": "burning ground", "burn": "fire or poison on it", "rock": "a falling rock", "drown": "dragged into a vortex",
	"bump": "a collision", "thorn": "thorns", "rot": "corruption", "gift": "its gift"}
const CAUSE := {"fire": "burning ground", "burn": "fire or poison", "rock": "a falling rock", "drown": "a fall", "bump": "a collision",
	"riposte": "a counter-strike", "gift": "a gift from the void"}
const SPOTS := {"A": ["Forge", "Stop here and this unit's next red card deals 4 more."], "S": ["Healing font", "Stop here to heal 6 HP."],
	"T": ["Rune crystal", "Stop here to deal 3 to every enemy within 3 tiles."]}
const RED := "#ff5a4d"

var g # the Game: read for its rules (R) and current fight (S)


func _init(game) -> void:
	g = game


static func b(t) -> String:
	return "[b]%s[/b]" % t


static func red(t) -> String:
	return "[color=%s][b]%s[/b][/color]" % [RED, t]


static func dim(t) -> String:
	return "[color=#b9b0c9]%s[/color]" % t


static func gold(t) -> String:
	return "[color=#f6c445][b]%s[/b][/color]" % t


static func violet(t) -> String:
	return "[color=#c9a4ff][b]%s[/b][/color]" % t


static func and_(a: Array) -> String:
	if a.size() < 2:
		return a[0] if a.size() else ""
	return ", ".join(a.slice(0, -1)) + " and " + a[-1]


func nm(u: Dictionary) -> String:
	return g.R.STATS[u.t].name


func bare(u: Dictionary) -> String:
	return nm(u).trim_prefix("The ")


## blast damage depends on how deep you are
func trait_of(t: String) -> String:
	return t.replace("{splash}", str(g.R.splash()))


func relics() -> String:
	return "\n".join(g.S.run.relics.map(func(r): return violet(g.R.RELICS[r].name) + " " + g.R.RELICS[r].text))


func place_text(k: String) -> String:
	var act: int = g.act()
	if SPOTS.has(k):
		return "%s %s" % [b(SPOTS[k][0]), "Used up. It has gone dark for this fight." if g.S.taken.has(k) else SPOTS[k][1] + " Works once, and only for you."]
	if k == "F":
		return b("Rubble") + " Costs 2 movement. Normal attacks on a unit here deal 1 less."
	if k == "W" and act == 4:
		return b("Vortex") + " When the round ends it drags everyone within %d tiles 1 tile closer, friend and foe, and whoever goes in is gone. Arrows show who will move. It cannot take flyers or anything too heavy." % g.R.pull_of(g.S)
	if k == "W":
		return b(HAZ[act]) + " Only flyers can cross. Push an enemy in and it is gone for good, unless it flies. Bosses, elites and champions cling on, but lose 8 HP and their next attack."
	return b("Pillar") + " Only flyers and big elementals can enter. Shoving an enemy into it deals 2 extra damage."


## everything there is to know about one unit
func facts(u: Dictionary) -> String:
	var R: Rules = g.R
	var S = g.S
	var s = R.STATS[u.t]
	if u.t == "captive":
		return "%s %d of 3 hearts\n%s" % [b("Prisoner"), u.hp, s.trait]
	var you: bool = u.f == "you"
	var top: int = R.max_range(u)
	var far := "two rows" if s.max > 20 else (str(top) if s.min == top else "%d–%d" % [s.min, top])
	var o := "%s  %d/%d HP · Attack %d · Range %s · Move %d\n" % [gold(R.title_of(u) if you else s.name), u.hp, R.max_hp(u.t, u.f),
		s.atk if you else R.hurts_at(S, u), far, R.move_of(S, u)]
	o += R.spec_of(u).text[u.lvl - 2] if u.spec else trait_of(s.trait)
	var more := []
	if u.gift:
		more.append(b(R.GIFTS[u.gift].name + ".") + " " + R.GIFTS[u.gift].text)
	if u.champ:
		more.append(b("Champion:") + " hits 3 harder, blocks 3 every round.")
	if u.turned:
		more.append(b("Turned on its own side."))
	if u.rigged:
		more.append(b("Its attack will hit itself."))
	if not you and s.kin and not s.dreams:
		more.append(b(R.KIN[s.kin].name + ":") + " " + R.KIN[s.kin].text)
	if u.elite:
		more.append(b("Elite, %s:" % R.ELITES[u.elite].name) + " " + R.ELITES[u.elite].text)
	if R.line(S, u).size():
		more.append(b("Shields locked now."))
	if not you and R.on_rot(S, u):
		more.append(b("On corruption:") + " hits 2 harder, heals 2.")
	var d = R.drag(S, u)
	if d != null:
		if not d.falls:
			more.append(b("The vortex will drag it 1 tile."))
		elif R.clings(u):
			more.append(b("The vortex will cost it 8 HP and its attack when the round ends."))
		else:
			more.append(red("The vortex will take it when the round ends."))
	if u.expo:
		more.append(b("Exposed."))
	if u.acid:
		more.append(b("Acid %d:" % u.acid) + " red cards hit it %d harder." % u.acid)
	if u.fed:
		more.append(b("Fed %d:" % u.fed) + " hits %d harder." % (u.fed * 2))
	if u.dot > 0:
		more.append("%s for %d more round%s." % [b(burning(u)), u.dot, "s" if u.dot > 1 else ""])
	if u.buff:
		more.append(b("Next hit +%d." % u.buff))
	if u.echo:
		more.append(b("Next red card hits twice."))
	if u.hobble:
		more.append(b("Hobbled:") + " it cannot move next turn.")
	if u.thorn:
		more.append(b("Hits back for %d." % u.thorn))
	if u.debt:
		more.append("Starts next turn 1 point short.")
	return o + (" " + " ".join(more) if more.size() else "")


func burning(u: Dictionary) -> String:
	return "Poisoned" if u.f == "you" and g.act() == 0 else "Burning"


## what an enemy is about to do, put in front of its facts
func foe(u: Dictionary) -> String:
	var R: Rules = g.R
	var S = g.S
	var order := R.turn_order(S)
	var k := order.find(u.id)
	var does := ""
	if u.hp > 0:
		if k >= 0:
			does = "Attacks %s of %d." % [nth(k), order.size()] if order.size() > 1 else "The only one attacking."
		elif R.waiting(S).has(u.id):
			does = red("Waiting: its way opens after others act, then it bites your %s." % nm(S.units[u.prey]))
		elif u.prey != null and S.units[u.prey].hp > 0:
			does = "No way to reach its target right now."
		else:
			does = "No attack planned."
	var now := ""
	var tl = R.to_lash(u)
	if tl != null:
		now = red("Strikes back after %d more damage." % tl) + " "
	elif u.hp > 0 and u.heat > 0:
		now = red("Overheated: deal %d to crack it." % u.heat) + " "
	elif u.t == "marshal":
		now = red("Guarding " + ("up close: hit from 2+ tiles." if R.stance(S) == "near" else "against range: hit from beside him.")) + " "
	elif u.t == "countess" and u.blinked:
		now = b("She has already traded places this turn.") + " "
	if R.guarded(S, u):
		now += red("Guarded: attacks do half.") + " "
	return facts(u).replace("\n", "\n%s%s " % [now, b(does)]) if does else facts(u)


static func nth(k: int) -> String:
	return ["1st", "2nd", "3rd"][k] if k < 3 else "%dth" % (k + 1)


func way(e: Dictionary) -> String:
	var t = g.R.STATS[e.t]
	if e.t == "choir":
		return "sings at it"
	if t.homing:
		return "locked on, follows it"
	if t.chase and e.prey != null:
		return "chases up to %d tiles" % (t.leap if t.leap else 2)
	if e.heat > 0:
		return "overheated, hits within 2 tiles"
	return {"line": "shoots a whole line", "rows": "fills the row", "plus": "hits around its target", "wide": "swings 3 tiles wide"}.get(t.shape, "aims at this tile")


## one line for each thing that will hurt a unit. i: its entry in the forecast
func blame(i: Dictionary, units: Array, long := true) -> String:
	return ", ".join(i.by.map(func(q):
		if q.e >= 0:
			return b("%s %d" % [bare(units[q.e]), q.n]) + (" (%s)" % way(units[q.e]) if long else "")
		return b(q.n) + " from " + HOW.get(q.why, "the end of the round")))


## after a move: what it changed for the worse, for the unit that moved and for anyone it was covering
func fallout(was: Dictionary, now: Dictionary, id: int, can_undo: bool) -> String:
	var S = g.S
	var me = S.units[id]
	var out := []
	var mine = now.get(id)
	if mine != null and mine.lose:
		out.append(red("The %s would fall here." % nm(me) if mine.dead else "The %s would lose %d here." % [nm(me), mine.lose]) + " " + blame(mine, S.units) + ".")
	for u in g.R.alive(S, "you"):
		if u.id == id or u.t == "thrall" or not now.has(u.id):
			continue
		var a = was.get(u.id)
		var n = now[u.id]
		if n.lose <= (a.lose if a != null else 0):
			continue
		var more: Array = n.by.filter(func(o):
			if o.e < 0:
				return false
			var had := 0
			if a != null:
				for q in a.by:
					if q.e == o.e:
						had = q.n
			return o.n > had)
		out.append(red("That exposes your %s: %s." % [nm(u), "it would fall" if n.dead else "−%d" % n.lose]) + " " + (
			"The %s can reach it now that the %s has moved." % [and_(more.map(func(o): return bare(S.units[o.e]))), nm(me)] if more.size() else blame(n, S.units) + "."))
	if out.is_empty():
		return ""
	return "\n".join(out) + (dim(" Undo move takes it back.") if can_undo else "")


func toll(p: Dictionary) -> Array:
	return p.friends.map(func(x): return "%s %s" % [nm(g.S.units[x.id]), "falls" if x.dead else "−%d" % x.lose])


func risky(list: Array) -> String:
	return ", ".join(list.map(func(q): return "%s (%s)" % [red("%s would %s" % [nm(g.S.units[q.id]), "fall" if q.dead else "lose %d" % q.lose]), q.why]))


func who(k: String) -> String:
	return CAUSE.get(k, "the " + k.trim_prefix("The "))


func twist_note(t: String) -> String:
	var w = g.R.TWISTS[t]
	var pays: String = w.pays if w.pays != null else ""
	return w.text + {"relic": " Win for a relic as well as the usual prize.", "card": " Win for two prizes instead of one."}.get(pays, "")


## one thing to try next time, from what did the most damage
func advice(k: String) -> String:
	if g.pix.ui.CODE.has(k):
		return g.pix.ui.CODE[k]
	var t := ""
	for id in g.R.STATS:
		if g.R.STATS[id].name == k and id != "paladin":
			t = id
			break
	if t == "":
		return "Red outlines show where every attack will land. Before you end the turn, look for a red number on each unit."
	var s = g.R.STATS[t]
	var n: String = "The " + s.name.trim_prefix("The ")
	if g.R.BOSSTIP.has(t):
		return "%s: %s" % [n, g.R.BOSSTIP[t]]
	if t == "choir":
		return "The Choir leaves after 4 rounds. Keep more than 6 tiles from it, or block the head with the red line."
	if s.burst:
		return n + " never misses. It has very little HP, so kill it first, or put a block on whoever it is locked on to."
	if s.web:
		return n + " pins a unit in place for the others to hit. Kill it, stun it or shove it out of range before anything else."
	if s.homing:
		return "%s follows whoever it is locked on to. Get more than %d tiles away, block, or kill it first." % [n, s.max]
	if s.chase:
		return "%s chases up to %d tiles. Stand so another unit or a pillar blocks its way, or shove it back." % [n, s.leap if s.leap else 2]
	if s.pierce:
		return n + " goes straight through block, so do not try to parry it. Kill it or keep away."
	match s.shape:
		"line":
			return n + " hits everyone in a straight line. Step to the side rather than back."
		"plus":
			return n + " hits the tiles around its target too, so spread out."
		"wide":
			return n + " hits three tiles side by side. Stepping back is safer than stepping aside."
	return "%s only hits the tile it has marked. Step off it, or shove %s away." % [n, n.to_lower()]


## the pop-up over a unit for one line of a log: [text, is it good news]. Empty for nothing to show
func pop(l: Dictionary, log: Array) -> Array:
	var S = g.S
	var u = S.units[l.id]
	for k in {"walks": "", "raised": "Rises!", "bursts": "Burst!", "lay": "Set", "snap": "Caught!", "sprung": "Snap!"}:
		if l.has(k):
			return [] if k == "walks" else [{"raised": "Rises!", "bursts": "Burst!", "lay": "Set", "snap": "Caught!", "sprung": "Snap!"}[k], true]
	if l.has("acid"):
		return ["Acid %d" % l.acid, true]
	if l.has("draw"):
		return ["+%d cards" % l.draw, true]
	if l.has("fade"):
		return ["Burns out" if u.t == "spark" else "Fades", false]
	if l.has("burn"):
		return [burning(u), false]
	if l.has("ap"):
		return ["+%d point%s" % [l.ap, "s" if l.ap > 1 else ""], true]
	if l.has("buff"):
		return ["Next hit +%d" % l.buff, true]
	const GOOD := {"cracks": "Cracks!", "silence": "A head falls silent", "stun": "Stunned", "parry": "Parry!", "panic": "Panics!", "crush": "Crushed",
		"expo": "Exposed", "echo": "Again!", "taunt": "Taunted", "turned": "Turned!", "rigged": "Rigged", "swap": "Switch", "hobble": "Hobbled",
		"cleanse": "Cleansed", "spared": "Spared"}
	const PLAIN := {"eaten": "Eaten", "blinks": "Trades places", "leaves": "It leaves", "rise": "Rises", "heavy": "Too heavy", "call": "Called",
		"wind": "Dragged", "vortex": "Dragged", "hush": "-1 point", "lash": "Strikes back!", "flees": "Away!", "sheds": "Shakes it off", "wakes": "It wakes"}
	for k in l:
		if GOOD.has(k):
			return [GOOD[k], true]
		if PLAIN.has(k):
			return [PLAIN[k], false]
	if l.has("block"):
		return ["+%d block" % l.block, true]
	if l.has("heal"):
		return ["+%d" % l.heal, true]
	var n: int = l.get("n", 0)
	var i := log.find(l)
	if n == 0 and i + 1 < log.size() and log[i + 1].has("parry"):
		return []
	var why: String = l.get("why", "")
	if why == "edge":
		return ["Clings on -%d" % n, false]
	if why == "drown":
		return [["Sinks", "Burns up", "Falls", "Drowns", "Swallowed"][g.act()], false]
	return ["-%d" % n, false] if n else ["Blocked", true]


## the sound for one line of a log
func noise(l: Dictionary) -> Array:
	var u = g.S.units[l.id]
	var act: int = g.act()
	var why: String = l.get("why", "")
	if why == "drown":
		return ["dull" if u.hp > 0 else ("swallow" if act == 4 else ("drop" if act == 2 else "splash"))]
	const CUES := {"walks": "e_bone", "raised": "call", "bursts": "k_bone", "lay": "lay", "snap": "snap", "sprung": "snap", "acid": "acid",
		"eaten": "k_rat", "cracks": "crash", "blinks": "strings", "draw": "lift", "leaves": "choir", "lash": "wake", "flees": "drag", "sheds": "dull",
		"silence": "k_ghost", "wakes": "wake", "turned": "strings", "rigged": "strings", "rise": "call", "call": "call", "vortex": "drag", "wind": "drag",
		"swap": "drag", "cleanse": "cleanse", "panic": "panic", "parry": "boost", "crush": "k_bone", "hush": "hush", "burn": "burn", "heavy": "dull",
		"stun": "dull", "hobble": "dull", "taunt": "dull", "fade": "dull", "expo": "boost", "ap": "boost", "buff": "boost", "echo": "boost",
		"spared": "boost", "block": "block", "heal": "heal"}
	for k in l:
		if CUES.has(k):
			return [CUES[k]]
	if not l.get("n", 0):
		return ["block"]
	var body: String = g.sound.body_of(u.t)
	var out := ["crash"] if why in ["bump", "edge", "rock"] else (["burn"] if why in ["burn", "fire"] else ["h_" + body])
	if u.hp <= 0:
		out.append("k_" + body)
	return out

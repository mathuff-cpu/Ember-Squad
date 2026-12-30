class_name Sound
extends Node
## Plays sounds by name, such as "a_paladin", and the quiet bed under each act.
## sound/ holds the generated takes. sound/kenney/ holds takes layered from recordings, used instead where there are any.

const VOICES := 14
const BED_LEVEL := [0.5, 0.42, 0.34, 0.42, 0.42]

var trim: Dictionary
var kenney: Dictionary ## name -> [how many takes, loudness]
var body: Dictionary
var takes := {}
var recordings := {}
var recorded := true
var on := true
var volume := 0.6:
	set(v):
		volume = v
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var _was := {}
var _bed := AudioStreamPlayer.new()
var _bed_at := -1


func setup(ui: Dictionary) -> void:
	trim = ui.TRIM
	kenney = ui.KENNEY
	body = ui.BODY
	for id in ui.SND:
		takes[id] = []
		for i in ui.SND[id]:
			takes[id].append(load("res://sound/%s_%d.wav" % [id, i]))
	for id in kenney:
		recordings[id] = []
		for i in kenney[id][0]:
			recordings[id].append(load("res://sound/kenney/%s_%d.wav" % [id, i]))
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	add_child(_bed)
	_bed.finished.connect(func(): if _bed_at >= 0: _bed.play())
	# hard hits are far louder than the rest on purpose: this evens them out instead of letting them crackle
	if AudioServer.get_bus_effect_count(0) == 0:
		var c := AudioEffectCompressor.new()
		c.threshold = -12
		c.ratio = 5
		c.attack_us = 2000
		c.release_ms = 180
		c.gain = 4.4
		AudioServer.add_bus_effect(0, c)
		var l := AudioEffectHardLimiter.new()
		l.ceiling_db = -1
		AudioServer.add_bus_effect(0, l)


## strength: how much damage a hit did, so big hits are louder and lower
func play(id: String, strength := 0) -> void:
	if not on or volume <= 0 or not takes.has(id):
		return
	var now := Time.get_ticks_msec()
	if now - _last.get(id, -1000) < 45: # two of the same at once only add up to noise
		return
	_last[id] = now
	var p := _voices[_next]
	_next = (_next + 1) % VOICES
	var real: bool = recorded and recordings.has(id)
	var set_: Array = recordings[id] if real else takes[id]
	var i := randi() % set_.size()
	if set_.size() > 1 and i == _was.get(id, -1): # never the same take twice running
		i = (i + 1) % set_.size()
	_was[id] = i
	p.stream = set_[i]
	var hard := minf(1.0, strength / 14.0)
	var loud: float = kenney[id][1] if real else trim.get(id, 1.0)
	p.volume_db = linear_to_db(loud * (0.62 + hard * 0.75 if strength else 1.0))
	p.pitch_scale = randf_range(0.96, 1.04) * (1.14 - hard * 0.3 if strength else 1.0)
	p.play()


## what a unit is made of, for the sound of hitting it
func body_of(t: String) -> String:
	return body.get(t, "soft")


## the bed under act `place`, or silence for -1
func ambient(place: int) -> void:
	if not on or volume <= 0:
		place = -1
	if place != _bed_at:
		_bed_at = place
		_bed.stop()
		if place >= 0:
			_bed.stream = load("res://sound/bed_%d.wav" % place)
			_bed.play()
	if place >= 0:
		_bed.volume_db = linear_to_db(BED_LEVEL[place] * 0.3)

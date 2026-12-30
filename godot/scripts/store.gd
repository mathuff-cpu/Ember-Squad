class_name Store
extends RefCounted
## Everything kept between sessions, in one JSON file: the run in progress, the record of past runs,
## unlocks, and settings. On Windows it is in %APPDATA%/Godot/app_userdata/Ember Squad.

const PATH := "user://ember-squad.json"

var d := {
	"run": null, ## the fight in progress
	"back": null, ## the start of its current turn, for Reset turn
	"open": 0, ## how far the difficulty ladder is open
	"step": 0, ## the step chosen for the next run
	"team": ["paladin", "archer", "mage"],
	"runs": [], ## finished runs, newest first
	"file": null, ## what unlocks are counted from
	"known": {}, ## how often each self-only card has been played
	"speed": 1, "vol": 70, "shake": true, "pat": false, "ask": false, "quick": true, "drift": false, "sound": true, "real": true,
}
var path := PATH


func _init(at := PATH) -> void:
	path = at
	if FileAccess.file_exists(path):
		var got = JSON.parse_string(FileAccess.get_file_as_string(path))
		if got is Dictionary:
			d.merge(Rules.whole(got), true)


func save() -> void:
	# write beside the old file first, so a crash half-way cannot lose a run
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		push_warning("Could not save: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(d, "", false))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path))


## a saved run from another version is dropped rather than crashing the game
func good_run(s) -> bool:
	return s is Dictionary and s.get("v") == 4 and s.has("units") and s.has("run") and s.get("winner") != "rats" and s.get("lesson") == null

extends Node
## Headless compile check: loads every script and scene in the project.
## Usage: godot --headless --audio-driver Dummy res://tools/check.tscn

var failed := 0


func _ready() -> void:
	_walk("res://scripts")
	_walk("res://scenes")
	print("CHECK_DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _walk(dir_path: String) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for f in d.get_files():
		var p := dir_path + "/" + f
		if f.ends_with(".gd") or f.ends_with(".tscn"):
			var res = load(p)
			if res == null or (res is GDScript and not res.can_instantiate()):
				failed += 1
				print("FAILED: ", p)
	for sub in d.get_directories():
		_walk(dir_path + "/" + sub)

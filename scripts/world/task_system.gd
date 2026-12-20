class_name TaskSystem
extends RefCounted
## Task definitions and assignment based on the Common / Long / Short settings.
## A task instance is a Dictionary:
##   {def, name, steps: [station_index...], step, done, fake}

const DEFS := {
	"swipe_card": {"name": "Swipe Card", "kind": "common", "stations": ["swipe"], "bot_time": 4.0},
	"fix_wiring": {"name": "Fix Wiring", "kind": "common", "stations": ["wires"], "bot_time": 5.0},
	"fuel_engines": {"name": "Fuel Engines", "kind": "long", "stations": ["fuel"], "bot_time": 9.0},
	"download_data": {"name": "Download Data", "kind": "long", "stations": ["download", "upload"], "bot_time": 7.0},
	"clean_asteroids": {"name": "Clean Asteroids", "kind": "long", "stations": ["asteroids"], "bot_time": 10.0},
	"unlock_manifolds": {"name": "Unlock Manifolds", "kind": "short", "stations": ["manifolds"], "bot_time": 4.0},
	"empty_garbage": {"name": "Empty Garbage", "kind": "short", "stations": ["garbage"], "bot_time": 4.0},
	"clear_o2": {"name": "Clear O2 Filter", "kind": "short", "stations": ["o2filter"], "bot_time": 4.5},
	"calibrate": {"name": "Calibrate Distributor", "kind": "short", "stations": ["calibrate"], "bot_time": 5.0},
	"align_engine": {"name": "Align Engine Output", "kind": "short", "stations": ["align"], "bot_time": 3.5},
	"chart_course": {"name": "Chart Course", "kind": "short", "stations": ["chart"], "bot_time": 3.5},
	"submit_scan": {"name": "Submit Scan", "kind": "short", "stations": ["scan"], "bot_time": 9.0, "visual": true},
}

const COMMON := ["swipe_card", "fix_wiring"]
const LONG := ["fuel_engines", "download_data", "clean_asteroids"]
const SHORT := ["unlock_manifolds", "empty_garbage", "clear_o2", "calibrate", "align_engine", "chart_course", "submit_scan"]

## Mini-game scene for every task id (one scene per mini-game).
const SCENES := {
	"swipe_card": "res://scenes/minigames/swipe_card.tscn",
	"fix_wiring": "res://scenes/minigames/fix_wiring.tscn",
	"fuel_engines": "res://scenes/minigames/fuel_engines.tscn",
	"download_data": "res://scenes/minigames/download_data.tscn",
	"clean_asteroids": "res://scenes/minigames/clean_asteroids.tscn",
	"unlock_manifolds": "res://scenes/minigames/unlock_manifolds.tscn",
	"empty_garbage": "res://scenes/minigames/empty_garbage.tscn",
	"clear_o2": "res://scenes/minigames/clear_o2.tscn",
	"calibrate": "res://scenes/minigames/calibrate.tscn",
	"align_engine": "res://scenes/minigames/align_engine.tscn",
	"chart_course": "res://scenes/minigames/chart_course.tscn",
	"submit_scan": "res://scenes/minigames/submit_scan.tscn",
	"fix_lights": "res://scenes/minigames/fix_lights.tscn",
	"reactor": "res://scenes/minigames/reactor_scanner.tscn",
	"o2_keypad": "res://scenes/minigames/o2_keypad.tscn",
}

var map: WorldMap
var rng: RandomNumberGenerator
var common_ids: Array = []


func _init(p_map: WorldMap, p_rng: RandomNumberGenerator) -> void:
	map = p_map
	rng = p_rng


func _stations_of(type: String) -> Array:
	var out: Array = []
	for s in map.stations:
		if s["type"] == type:
			out.append(s["index"])
	return out


func make_task(def_id: String, fake := false) -> Dictionary:
	var d: Dictionary = DEFS[def_id]
	var steps: Array = []
	for st in d["stations"]:
		var options := _stations_of(st)
		if options.is_empty():
			continue
		steps.append(options[rng.randi() % options.size()])
	return {"def": def_id, "name": d["name"], "steps": steps, "step": 0, "done": false, "fake": fake}


func _pick(pool: Array, n: int) -> Array:
	var p := pool.duplicate()
	p.shuffle()
	return p.slice(0, clampi(n, 0, p.size()))


## Chooses the shared common tasks once per match.
func roll_common(n: int) -> void:
	common_ids = _pick(COMMON, n)


func assign(actor: Actor, n_long: int, n_short: int) -> void:
	actor.tasks.clear()
	var ids: Array = common_ids.duplicate()
	ids.append_array(_pick(LONG, n_long))
	ids.append_array(_pick(SHORT, n_short))
	for id in ids:
		var t := make_task(id, actor.is_impostor)
		if t["steps"].size() > 0:
			actor.tasks.append(t)


static func current_station(task: Dictionary) -> int:
	if task["done"] or task["step"] >= task["steps"].size():
		return -1
	return task["steps"][task["step"]]


static func step_label(task: Dictionary, map: WorldMap) -> String:
	var st := current_station(task)
	var room := ""
	if st >= 0:
		room = map.rooms[map.room_index[map.stations[st]["room"]]]["name"]
	var label := "%s: %s" % [room, task["name"]]
	if task["def"] == "download_data":
		label = "%s: %s" % [room, "Download Data" if task["step"] == 0 else "Upload Data"]
	if task["steps"].size() > 1:
		label += " (%d/%d)" % [task["step"], task["steps"].size()]
	return label

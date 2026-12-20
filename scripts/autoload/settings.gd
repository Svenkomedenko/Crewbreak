extends Node
## Settings autoload.
## Holds every match setting from the Match Setup screen plus user preferences
## (audio, API key, proxy URL, colour). Everything is persisted to
## user://settings.cfg, which the web export stores in the browser's IndexedDB.

signal changed(key: String)

const SAVE_PATH := "user://settings.cfg"

const BOT_SKILLS := ["Easy", "Normal", "Hard", "Expert"]
const MY_ROLES := ["Random", "Crew", "Impostor"]
const KILL_DISTANCES := ["Short", "Normal", "Long"]
const KILL_DISTANCE_PX := [80.0, 115.0, 155.0]
const TASKBAR_MODES := ["Always", "Meetings", "Never"]

## Default value for every match setting. RESET restores these.
const DEFAULTS := {
	"map": 0,
	"players": 10,
	"impostors": 2,
	"my_role": 0,
	"bot_skill": 1,
	"emergency_meetings": 1,
	"discussion_time": 45,
	"voting_time": 60,
	"kill_cooldown": 25,
	"kill_distance": 1,
	"impostor_vision": 1.5,
	"sabotage_cooldown": 30,
	"crew_vision": 1.0,
	"player_speed": 1.0,
	"confirm_ejects": true,
	"common_tasks": 1,
	"long_tasks": 1,
	"short_tasks": 2,
	"visual_tasks": true,
	"taskbar_updates": 0,
	"anonymous_votes": false,
	"music_volume": 60,
	"sound_volume": 80,
}

## Settings that are not part of the Match Setup reset.
const PREF_DEFAULTS := {
	"player_color": 0,
	"player_name": "",
	"api_key": "",
	"proxy_url": "",
	"use_llm": true,
}

var values: Dictionary = {}
var prefs: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	values = DEFAULTS.duplicate(true)
	prefs = PREF_DEFAULTS.duplicate(true)
	_setup_input_map()
	load_settings()


# ---------------------------------------------------------------------------
# Accessors
# ---------------------------------------------------------------------------

func get_value(key: String) -> Variant:
	if values.has(key):
		return values[key]
	if prefs.has(key):
		return prefs[key]
	return null


func set_value(key: String, v: Variant, save := true) -> void:
	if values.has(key) or DEFAULTS.has(key):
		values[key] = v
	else:
		prefs[key] = v
	if key == "players":
		clamp_impostors()
	changed.emit(key)
	if save:
		save_settings()


func i(key: String) -> int:
	return int(get_value(key))


func f(key: String) -> float:
	return float(get_value(key))


func b(key: String) -> bool:
	var v = get_value(key)
	if v is bool:
		return v
	if v is int or v is float:
		return v != 0
	return false


static func max_impostors_for(players: int) -> int:
	return clampi(int((players - 1) / 3), 1, 3)


func clamp_impostors() -> void:
	values["impostors"] = clampi(int(values["impostors"]), 1, max_impostors_for(int(values["players"])))


func reset_match_settings() -> void:
	# Audio volumes are kept, everything else goes back to the defaults.
	var music: int = values["music_volume"]
	var sound: int = values["sound_volume"]
	values = DEFAULTS.duplicate(true)
	values["music_volume"] = music
	values["sound_volume"] = sound
	save_settings()
	changed.emit("*")


func kill_distance_px() -> float:
	return KILL_DISTANCE_PX[clampi(i("kill_distance"), 0, 2)]


func has_llm() -> bool:
	return bool(prefs["use_llm"]) and (String(prefs["api_key"]).strip_edges() != "" or String(prefs["proxy_url"]).strip_edges() != "")


# ---------------------------------------------------------------------------
# Persistence
# ---------------------------------------------------------------------------

func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in values.keys():
		cfg.set_value("match", k, values[k])
	for k in prefs.keys():
		cfg.set_value("prefs", k, prefs[k])
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Could not save settings: %s" % err)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for k in DEFAULTS.keys():
		if cfg.has_section_key("match", k):
			var v: Variant = cfg.get_value("match", k)
			if typeof(v) == typeof(DEFAULTS[k]) or (typeof(DEFAULTS[k]) == TYPE_FLOAT and typeof(v) == TYPE_INT):
				values[k] = v
	for k in PREF_DEFAULTS.keys():
		if cfg.has_section_key("prefs", k):
			prefs[k] = cfg.get_value("prefs", k)
	clamp_impostors()


# ---------------------------------------------------------------------------
# Input map (registered in code so project.godot stays readable)
# ---------------------------------------------------------------------------

func _add_action(action: String, keys: Array, joy_buttons: Array = [], joy_axes: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.25)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
	for jb in joy_buttons:
		var ev := InputEventJoypadButton.new()
		ev.button_index = jb
		InputMap.action_add_event(action, ev)
	for ax in joy_axes:
		var ev := InputEventJoypadMotion.new()
		ev.axis = ax[0]
		ev.axis_value = ax[1]
		InputMap.action_add_event(action, ev)


func _setup_input_map() -> void:
	_add_action("move_up", [KEY_W, KEY_UP], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_LEFT_Y, -1.0]])
	_add_action("move_down", [KEY_S, KEY_DOWN], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_LEFT_Y, 1.0]])
	_add_action("move_left", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_add_action("move_right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_add_action("use", [KEY_E, KEY_SPACE], [JOY_BUTTON_A])
	_add_action("kill", [KEY_Q], [JOY_BUTTON_X])
	_add_action("report", [KEY_R], [JOY_BUTTON_Y])
	_add_action("task_list", [KEY_TAB], [JOY_BUTTON_BACK])
	_add_action("map", [KEY_M], [JOY_BUTTON_LEFT_SHOULDER])
	_add_action("sabotage", [KEY_F], [JOY_BUTTON_RIGHT_SHOULDER])
	_add_action("pause_menu", [KEY_ESCAPE], [JOY_BUTTON_START])

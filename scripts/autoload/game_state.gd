extends Node
## Game autoload: global constants (colours, names), scene switching with a
## fade transition and the results of the last match (for the end screen).

const COLORS := [
	Color("e8343f"), Color("2f5ff0"), Color("22a845"), Color("f06dc8"), Color("f58a1f"),
	Color("f5e04a"), Color("3d4552"), Color("e6ecf5"), Color("7b3fd1"), Color("8a5a35"),
	Color("3fe0e0"), Color("8af04a"), Color("8c1f3a"), Color("ff8b7a"), Color("cfb27e"),
]
const COLOR_NAMES := [
	"Red", "Blue", "Green", "Pink", "Orange", "Yellow", "Black", "White",
	"Purple", "Brown", "Cyan", "Lime", "Maroon", "Coral", "Tan",
]

const SCENE_BOOT := "res://scenes/boot.tscn"
const SCENE_MENU := "res://scenes/main_menu.tscn"
const SCENE_SETUP := "res://scenes/match_setup.tscn"
const SCENE_GAME := "res://scenes/game.tscn"
const SCENE_END := "res://scenes/end_screen.tscn"

## Filled by the match when it ends; read by the end screen.
var last_result: Dictionary = {}
## Persistent across meetings within one match (meeting transcripts etc.).
var match_seed := 0

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _switching := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.02, 0.03, 0.08, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade_rect)


static func color_of(idx: int) -> Color:
	return COLORS[clampi(idx, 0, COLORS.size() - 1)]


static func name_of(idx: int) -> String:
	return COLOR_NAMES[clampi(idx, 0, COLOR_NAMES.size() - 1)]


## Fades out, swaps scene, fades in.
func goto(scene_path: String) -> void:
	if _switching:
		return
	_switching = true
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var t := create_tween()
	t.tween_property(_fade_rect, "color:a", 1.0, 0.25)
	await t.finished
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path)
	await get_tree().process_frame
	await get_tree().process_frame
	var t2 := create_tween()
	t2.tween_property(_fade_rect, "color:a", 0.0, 0.3)
	await t2.finished
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_switching = false

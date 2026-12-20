class_name MapData
extends RefCounted
## Data-driven map definitions.
##
## Units are grid cells (see WorldMap.CELL for the pixel size of a cell).
## - rooms:   id, display name, rect [x, y, w, h]
## - halls:   polylines of axis-aligned points; each segment is carved 3 cells wide
## - stations: [task_type, room_id, anchor]  (anchor = c n s e w nw ne sw se or [dx, dy])
## - vents:   id -> [room_id, anchor]; vent_groups: vents inside a group are linked
## - button:  [room_id, anchor] emergency button
## - sabotage: reactor (two hand scanners), o2 (two keypads), lights (panel)
## To add a map, append a dictionary with the same keys to MAPS.

const MAPS := [
	{
		"name": "Halcyon Station",
		"desc": "Compact ring around a central hub.",
		"size": [84, 60],
		"spawn_room": "cafeteria",
		"palette": {
			"space": "060a1c", "floor": "4b5878", "floor2": "56648a", "hall": "3d4864",
			"wall": "1c2338", "wall_top": "2d3754", "trim": "7fb4ff", "accent": "ffd34a", "label": "cfe0ff",
		},
		"rooms": [
			["cafeteria", "Cafeteria", [34, 22, 16, 14]],
			["reactor", "Reactor", [4, 1, 12, 7]],
			["medbay", "Medbay", [36, 1, 12, 7]],
			["weapons", "Weapons", [66, 1, 12, 7]],
			["storage", "Storage", [4, 53, 12, 6]],
			["comms", "Communications", [36, 53, 12, 6]],
			["shields", "Shields", [66, 53, 12, 6]],
			["engine", "Engine", [1, 23, 8, 12]],
			["navigation", "Navigation", [76, 23, 7, 12]],
			["security", "Security", [17, 14, 10, 7]],
			["electrical", "Electrical", [17, 39, 10, 7]],
			["admin", "Admin", [57, 14, 10, 7]],
			["o2", "O2", [57, 39, 10, 7]],
		],
		"halls": [
			[[12, 10], [72, 10], [72, 50], [12, 50], [12, 10]],
			[[42, 4], [42, 56]],
			[[5, 29], [79, 29]],
			[[10, 4], [10, 10], [12, 10]],
			[[72, 4], [72, 10]],
			[[10, 56], [10, 50], [12, 50]],
			[[72, 56], [72, 50]],
			[[22, 17], [22, 10]],
			[[22, 42], [22, 50]],
			[[62, 17], [62, 10]],
			[[62, 42], [62, 50]],
		],
		"stations": [
			["wires", "electrical", "nw"], ["wires", "security", "ne"], ["wires", "navigation", "sw"],
			["swipe", "admin", "se"],
			["manifolds", "reactor", "nw"],
			["fuel", "engine", "nw"],
			["garbage", "storage", "sw"], ["garbage", "cafeteria", "ne"],
			["asteroids", "weapons", "ne"],
			["o2filter", "o2", "se"],
			["calibrate", "electrical", "se"],
			["align", "engine", "sw"],
			["chart", "navigation", "ne"],
			["download", "comms", "se"], ["download", "weapons", "sw"], ["download", "electrical", "ne"],
			["upload", "admin", "nw"],
			["scan", "medbay", "se"],
		],
		"button": ["cafeteria", "c"],
		"sabotage": {
			"reactor": [["reactor", "sw"], ["reactor", "se"]],
			"o2": [["o2", "ne"], ["admin", "sw"]],
			"lights": ["electrical", "sw"],
		},
		"vents": {
			"v_reactor": ["reactor", "w"], "v_engine": ["engine", "s"], "v_storage": ["storage", "e"],
			"v_security": ["security", "sw"], "v_medbay": ["medbay", "nw"], "v_cafe": ["cafeteria", "sw"],
			"v_elec": ["electrical", "e"], "v_o2": ["o2", "w"],
			"v_admin": ["admin", "e"], "v_weapons": ["weapons", "e"],
			"v_nav": ["navigation", "n"], "v_shields": ["shields", "e"],
		},
		"vent_groups": [
			["v_reactor", "v_engine", "v_storage"], ["v_security", "v_medbay", "v_cafe"],
			["v_elec", "v_o2"], ["v_admin", "v_weapons"], ["v_nav", "v_shields"],
		],
	},
	{
		"name": "Frostline Base",
		"desc": "Wide icy base with one long corridor.",
		"size": [110, 44],
		"spawn_room": "messhall",
		"palette": {
			"space": "0a1424", "floor": "a9c4d6", "floor2": "bcd5e4", "hall": "8fb0c6",
			"wall": "3a5568", "wall_top": "5d7d93", "trim": "e8fbff", "accent": "4fd6ff", "label": "13324a",
		},
		"rooms": [
			["dropship", "Dropship", [1, 17, 9, 11]],
			["reactor", "Reactor", [100, 16, 9, 12]],
			["comms", "Comms", [12, 4, 14, 10]],
			["lab", "Laboratory", [31, 4, 14, 10]],
			["messhall", "Mess Hall", [48, 2, 18, 12]],
			["greenhouse", "Greenhouse", [69, 4, 14, 10]],
			["weapons", "Weapons", [86, 4, 14, 10]],
			["electrical", "Electrical", [14, 31, 14, 10]],
			["storage", "Storage", [33, 31, 14, 10]],
			["medbay", "Medbay", [52, 31, 14, 10]],
			["engine", "Engine", [71, 31, 14, 10]],
			["admin", "Admin", [86, 31, 14, 10]],
		],
		"halls": [
			[[5, 22], [104, 22]],
			[[19, 9], [19, 22]], [[38, 9], [38, 22]], [[57, 8], [57, 22]], [[76, 9], [76, 22]], [[93, 9], [93, 22]],
			[[21, 36], [21, 22]], [[40, 36], [40, 22]], [[59, 36], [59, 22]], [[78, 36], [78, 22]], [[93, 36], [93, 22]],
			[[19, 9], [38, 9]], [[76, 9], [93, 9]],
			[[40, 36], [59, 36]], [[78, 36], [93, 36]],
		],
		"stations": [
			["wires", "electrical", "nw"], ["wires", "comms", "se"], ["wires", "admin", "sw"],
			["swipe", "admin", "se"],
			["manifolds", "reactor", "nw"],
			["fuel", "engine", "nw"],
			["garbage", "storage", "se"], ["garbage", "messhall", "sw"],
			["asteroids", "weapons", "ne"],
			["o2filter", "greenhouse", "nw"],
			["calibrate", "electrical", "se"],
			["align", "engine", "se"],
			["chart", "dropship", "nw"],
			["download", "lab", "ne"], ["download", "comms", "nw"], ["download", "medbay", "ne"],
			["upload", "admin", "ne"],
			["scan", "medbay", "sw"],
		],
		"button": ["messhall", "c"],
		"sabotage": {
			"reactor": [["reactor", "sw"], ["reactor", "se"]],
			"o2": [["greenhouse", "se"], ["lab", "sw"]],
			"lights": ["electrical", "sw"],
		},
		"vents": {
			"v_dropship": ["dropship", "s"], "v_elec": ["electrical", "e"], "v_storage": ["storage", "sw"],
			"v_comms": ["comms", "ne"], "v_lab": ["lab", "nw"], "v_mess": ["messhall", "se"],
			"v_medbay": ["medbay", "se"], "v_engine": ["engine", "sw"], "v_admin": ["admin", "e"],
			"v_green": ["greenhouse", "ne"], "v_weapons": ["weapons", "sw"], "v_reactor": ["reactor", "n"],
		},
		"vent_groups": [
			["v_dropship", "v_elec", "v_storage"], ["v_comms", "v_lab", "v_mess"],
			["v_medbay", "v_engine", "v_admin"], ["v_green", "v_weapons", "v_reactor"],
		],
	},
	{
		"name": "Ember Refinery",
		"desc": "Vertical refinery in three columns over lava.",
		"size": [64, 84],
		"spawn_room": "hub",
		"palette": {
			"space": "1a0806", "floor": "5a3a32", "floor2": "66443a", "hall": "4a2f29",
			"wall": "22100c", "wall_top": "3d1d15", "trim": "ff8a3d", "accent": "ffb347", "label": "ffd9b8",
		},
		"rooms": [
			["control", "Control Room", [3, 3, 14, 12]],
			["comms", "Comms", [25, 3, 14, 12]],
			["cooling", "Cooling Tower", [47, 3, 14, 12]],
			["security", "Security", [3, 25, 14, 12]],
			["hub", "Central Hub", [25, 25, 14, 12]],
			["storage", "Storage", [47, 25, 14, 12]],
			["electrical", "Electrical", [3, 47, 14, 12]],
			["medbay", "Medbay", [25, 47, 14, 12]],
			["pumps", "Pump Station", [47, 47, 14, 12]],
			["furnace", "Furnace", [3, 69, 14, 12]],
			["admin", "Admin", [25, 69, 14, 12]],
			["engine", "Engine Bay", [47, 69, 14, 12]],
		],
		"halls": [
			[[10, 9], [10, 75]], [[32, 9], [32, 75]], [[54, 9], [54, 75]],
			[[10, 20], [54, 20]], [[10, 42], [54, 42]], [[10, 64], [54, 64]],
		],
		"stations": [
			["wires", "electrical", "nw"], ["wires", "control", "se"], ["wires", "storage", "sw"],
			["swipe", "admin", "ne"],
			["manifolds", "furnace", "nw"],
			["fuel", "engine", "nw"],
			["garbage", "storage", "ne"], ["garbage", "hub", "sw"],
			["asteroids", "comms", "ne"],
			["o2filter", "cooling", "nw"],
			["calibrate", "electrical", "se"],
			["align", "engine", "se"],
			["chart", "control", "nw"],
			["download", "security", "ne"], ["download", "pumps", "ne"], ["download", "medbay", "nw"],
			["upload", "admin", "nw"],
			["scan", "medbay", "se"],
		],
		"button": ["hub", "c"],
		"sabotage": {
			"reactor": [["furnace", "sw"], ["furnace", "se"]],
			"o2": [["cooling", "se"], ["pumps", "sw"]],
			"lights": ["electrical", "sw"],
		},
		"vents": {
			"v_control": ["control", "e"], "v_security": ["security", "w"], "v_elec": ["electrical", "e"],
			"v_furnace": ["furnace", "e"], "v_admin": ["admin", "w"], "v_engine": ["engine", "e"],
			"v_comms": ["comms", "w"], "v_cooling": ["cooling", "e"], "v_hub": ["hub", "se"],
			"v_storage": ["storage", "e"], "v_pumps": ["pumps", "e"], "v_medbay": ["medbay", "w"],
		},
		"vent_groups": [
			["v_control", "v_security", "v_elec"], ["v_furnace", "v_admin", "v_engine"],
			["v_comms", "v_cooling", "v_hub"], ["v_storage", "v_pumps", "v_medbay"],
		],
	},
]


static func count() -> int:
	return MAPS.size()


static func get_map(idx: int) -> Dictionary:
	return MAPS[clampi(idx, 0, MAPS.size() - 1)]


## Converts a room rect + anchor into a cell coordinate.
static func anchor_cell(rect: Array, anchor: Variant) -> Vector2i:
	var x: int = rect[0]
	var y: int = rect[1]
	var w: int = rect[2]
	var h: int = rect[3]
	if anchor is Array:
		return Vector2i(x + int(anchor[0]), y + int(anchor[1]))
	match String(anchor):
		"n": return Vector2i(x + w / 2, y + 1)
		"s": return Vector2i(x + w / 2, y + h - 2)
		"w": return Vector2i(x + 1, y + h / 2)
		"e": return Vector2i(x + w - 2, y + h / 2)
		"nw": return Vector2i(x + 2, y + 1)
		"ne": return Vector2i(x + w - 3, y + 1)
		"sw": return Vector2i(x + 2, y + h - 2)
		"se": return Vector2i(x + w - 3, y + h - 2)
	return Vector2i(x + w / 2, y + h / 2)

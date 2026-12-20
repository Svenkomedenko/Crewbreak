class_name Fog
extends Node2D
## Fog of war / limited vision.
## Casts rays against the wall grid (fast DDA, no physics) to build a
## visibility polygon around the viewer, then darkens everything outside it
## with one triangle array (cheap on WebGL and mobile, no 2D lights needed).

const FAR := 4200.0
const DARK := Color(0.015, 0.02, 0.05, 0.94)

var map: WorldMap
var center := Vector2.ZERO
var radius := 300.0
var enabled := true
var rays := 128


func _ready() -> void:
	z_index = 50
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		rays = 96


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not enabled or map == null:
		return
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var clear := Color(DARK.r, DARK.g, DARK.b, 0.0)
	var n := rays
	var inner: Array[Vector2] = []
	var outer: Array[Vector2] = []
	var far: Array[Vector2] = []
	inner.resize(n)
	outer.resize(n)
	far.resize(n)
	for k in n:
		var a := TAU * float(k) / n
		var d := Vector2(cos(a), sin(a))
		var hit := map.raycast(center, d, radius)
		var open := hit >= radius - 1.0
		var hdist := minf(hit + 16.0, radius) if not open else radius * 0.82
		var soft := radius * 0.18 if open else 10.0
		inner[k] = center + d * hdist
		outer[k] = center + d * (hdist + soft)
		far[k] = center + d * FAR
	for k in n:
		var k2 := (k + 1) % n
		var base := pts.size()
		for v in [inner[k], inner[k2], outer[k2], outer[k], far[k2], far[k]]:
			pts.append(v)
		for c in [clear, clear, DARK, DARK, DARK, DARK]:
			cols.append(c)
		for o in [0, 1, 2, 0, 2, 3, 3, 2, 4, 3, 4, 5]:
			idx.append(base + o)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)

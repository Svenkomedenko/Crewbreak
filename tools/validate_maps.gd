extends SceneTree
## Headless check: builds every map, validates points of interest and
## reachability, and writes a PNG preview to the scratch folder given as arg.
func _init() -> void:
	var out_dir := OS.get_environment("MAP_PREVIEW_DIR")
	var ok := true
	for i in MapData.count():
		var m := WorldMap.new()
		m.build(MapData.get_map(i))
		var errs := m.validate()
		print("%s: %d rooms, %d stations, %d vents, errors=%d" % [m.def["name"], m.rooms.size(), m.stations.size(), m.vents.size(), errs.size()])
		for e in errs:
			print("   ", e)
			ok = false
		if out_dir != "":
			var img := Image.create(m.w * 6, m.h * 6, false, Image.FORMAT_RGB8)
			for y in m.h:
				for x in m.w:
					var col := Color(0.1, 0.1, 0.15)
					if m.get_cell(x, y) == WorldMap.FLOOR:
						col = Color(0.5, 0.55, 0.7) if m.room_of[y * m.w + x] >= 0 else Color(0.35, 0.38, 0.5)
					img.fill_rect(Rect2i(x * 6, y * 6, 6, 6), col)
			for r in m.rooms:
				for d in r["doors"]:
					img.fill_rect(Rect2i(d.x * 6 + 1, d.y * 6 + 1, 4, 4), Color(0.9, 0.5, 0.1))
			var mark := func(p: Vector2, c: Color):
				var cc := m.cell_of(p)
				img.fill_rect(Rect2i(cc.x * 6, cc.y * 6, 6, 6), c)
			for s in m.stations:
				mark.call(s["pos"], Color(1, 1, 0))
			for v in m.vents.values():
				mark.call(v["pos"], Color(0.2, 1, 0.3))
			mark.call(m.button_pos, Color(1, 0, 0))
			for p in m.reactor_points + m.o2_points:
				mark.call(p, Color(1, 0, 1))
			mark.call(m.lights_point, Color(0, 1, 1))
			img.save_png(out_dir + "/map_%d.png" % i)
	print("MAPS_OK" if ok else "MAPS_FAIL")
	quit()

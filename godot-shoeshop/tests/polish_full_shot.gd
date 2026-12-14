extends SceneTree
## 完整鞋图换图自查：6 款各截 开始/擦一半/叮/完成，校验污渍只在鞋面内。
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 780x1688 --fixed-fps 60 -s res://tests/polish_full_shot.gd -- /tmp/fshots 780 1688
const L := preload("res://logic.gd")
var m
var frames := 0
var out := "/tmp/shots"
var fails := 0
var sim_time := 0.0

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var w := int(args[1]) if args.size() > 1 else 780
	var h := int(args[2]) if args.size() > 2 else 1688
	DirAccess.make_dir_recursive_absolute(out)
	if FileAccess.file_exists("user://sweetshoe_save.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://sweetshoe_save.json"))
	root.size = Vector2i(w, h)
	m = load("res://main.tscn").instantiate()
	root.add_child(m)

func _process(_d):
	frames += 1
	if frames == 5:
		_run()
	return false

func _wait(n: int):
	for i in n:
		await process_frame

func _snap(name: String):
	m.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/polish_full_" + name + ".png")
	print("saved ", name)

func _check(what: String, ok: bool):
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _quiet():
	m.reactions = {}
	m.floaters = []
	m.banner = {}
	m.toast_t = 0
	m.mentor_t = 0
	m.mentor_line = ""
	m.last_input_ms = L.now_ms()

func _free_cells(b, n: int) -> Array:
	var r := []
	for i in L.SIZE:
		if b.cells[i] == null:
			r.append(i)
			if r.size() == n:
				break
	return r

## 来回擦：按行扫过鞋面（每帧 25px ≈ 1500px/s），frames_per_step 帧推进一次画面
var zz_t := 0.0
func _zig_points(ov, rows: int) -> Array:
	var r: Rect2 = ov.shoe_rect.grow(-ov.shoe_rect.size.x * 0.04)
	var pts := []
	for k in rows:
		var y: float = r.position.y + r.size.y * (0.12 + 0.8 * (float(k) + 0.5) / rows)
		var a := Vector2(r.position.x, y)
		var b := Vector2(r.end.x, y)
		if k % 2 == 1:
			var t = a; a = b; b = t
		pts.append(a)
		pts.append(b)
	return pts

func _rub(ov, until: Callable, max_steps := 4000, per_frame := 2, rows := 7) -> int:
	var pts := _zig_points(ov, rows)
	var seg := 0
	var pos: Vector2 = pts[0]
	ov.pressing = true
	ov.last_pos = pos
	var steps := 0
	while steps < max_steps and not until.call():
		var target: Vector2 = pts[(seg + 1) % pts.size()]
		var nxt := pos.move_toward(target, 25.0)
		ov._stroke(pos, nxt)
		ov.last_pos = nxt
		pos = nxt
		sim_time += 1.0 / 60.0
		if pos.distance_to(target) < 0.5:
			seg = (seg + 1) % pts.size()
			if seg == pts.size() - 1:
				rows += 2
				pts = _zig_points(ov, rows)
				seg = 0
				pos = pts[0]
		steps += 1
		if steps % per_frame == 0:
			await process_frame
	ov.pressing = false
	return steps


var rects := {}
func _run():
	m._activate(16)
	m._activate(23); m._activate(24); m._activate(30); m._activate(15); m._activate(24); m._activate(15)
	m._deliver(0)
	m._action("guide_finish", null)
	var s = m.state
	var b = s.atelier
	s.polish.intro = true
	for k in L.POLISH_SHOES.size():
		var name: String = L.POLISH_SHOES[k]
		var fc := _free_cells(b, 1)
		b.cells[fc[0]] = {"kind": "dirty", "shoe": k, "person": k % 6, "seed": 1234 + k * 17, "paid": false, "phase": 0, "clean": 0.0, "shine": 0.0}
		b.energy = 50
		b.energyAt = L.now_ms()
		_quiet()
		m._action("polish_start", fc[0])
		var ov = m.polish_ov
		_check(name + " 打开擦鞋层", ov != null)
		await _wait(40)
		rects[name] = ov.shoe_rect
		print("RECT ", name, " ", ov.shoe_rect)
		# 污渍只在鞋面：遮罩非零像素都落在鞋面区域内
		var outside := 0
		var total := 0
		for i in ov.MW * ov.MH:
			var dsum: int = ov.data[i * 4] + ov.data[i * 4 + 1] + ov.data[i * 4 + 2]
			if dsum > 0:
				total += 1
				if ov.alpha[i] < 40:
					outside += 1
		_check("%s 污渍在鞋面内（%d/%d 在外）" % [name, outside, total], total > 200 and outside == 0)
		await _snap(name + "_0start")
		await _rub(ov, func(): return ov.clean() >= 0.5)
		ov.pressing = true
		await _wait(1)
		await _snap(name + "_1half")
		ov.pressing = false
		await _rub(ov, func(): return ov.phase == 1, 4000, 3)
		await _wait(40)
		await _rub(ov, func(): return ov.phase == 2, 4000, 2, 3)
		await _wait(12)
		await _snap(name + "_2ding")
		ov.result = ov.result
		_check(name + " 完成", ov.phase == 2)
		await _wait(80)
		await _snap(name + "_3done")
		ov._action("collect")
		await _wait(5)
		_check(name + " 关闭", m.polish_ov == null)
	print("polish_full_shot fails=", fails)
	quit(1 if fails > 0 else 0)

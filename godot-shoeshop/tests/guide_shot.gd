extends SceneTree
## 新手引导大立绘自查：xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 780x1688 --fixed-fps 60 -s res://tests/guide_shot.gd -- /tmp/shots 780 1688 390x844
## 产出 guide_<tag>_upper.png（真实第 3/5 步，目标在棋盘上半区 → 引导在下方）、guide_<tag>_lower.png（模拟目标在下半区 → 引导移到上方）、
## guide_<tag>_anim.png（滑入中途）、guide_<tag>_bubble.png（引导外短气泡）。校验：对话框/立绘不盖高亮目标、盖住的格子点了无效、目标可点、按钮 ≥88。
const L := preload("res://logic.gd")
var m
var frames := 0
var out := "/tmp/shots"
var tag := "720x1280"
var fails := 0

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var w := int(args[1]) if args.size() > 1 else 720
	var h := int(args[2]) if args.size() > 2 else 1280
	if args.size() > 3:
		tag = args[3]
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
	root.get_texture().get_image().save_png(out + "/guide_" + tag + "_" + name + ".png")
	print("saved ", name)

func _check(what: String, ok: bool):
	print(("ok   " if ok else "FAIL ") + tag + " " + what)
	if not ok:
		fails += 1

func _covers(g: Dictionary, r: Rect2) -> bool:
	return r.grow(-14).intersects(g.box) or (g.fig.size.x > 0 and r.grow(-14).intersects(g.fig))

func _covered_free_cell(g: Dictionary, avoid: Array) -> int:
	for i in L.SIZE:
		if avoid.has(i):
			continue
		var cr: Rect2 = m.cell_rect(i)
		if cr.grow(-4).intersects(g.box) and L.kind(m.board().cells[i]) == "item":
			return i
	for i in L.SIZE:
		if not avoid.has(i) and m.cell_rect(i).grow(-4).intersects(g.box):
			return i
	return -1

func _run():
	await _wait(3)
	m._activate(16)
	m._activate(23); m._activate(24)
	_check("at step 3/5", m.state.mergeGuide == 2)
	await _wait(4)
	await _snap("anim")
	await _wait(30)
	m.last_input_ms = L.now_ms()
	await _snap("upper")
	var g: Dictionary = m.g_geom
	print("GEOM ", tag, " mode=", g.mode, " box=", g.box, " img=", g.img, " fig=", g.fig)
	var vs: Vector2 = m.get_viewport_rect().size
	_check("upper -> bottom mode", g.mode == "bottom")
	_check("box height %.0f = %.1f%% of screen" % [g.box.size.y, g.box.size.y / vs.y * 100], g.box.size.y / vs.y >= 0.21)
	_check("portrait height %.0f = %.1f%% of screen" % [g.hm, g.hm / vs.y * 100], g.hm / vs.y >= 0.30)
	for c in [30, 15]:
		_check("target %d not covered" % c, not _covers(g, m.cell_rect(c)))
	# 盖住的格子点了无效（命中 guide_panel）
	var cov := _covered_free_cell(g, [30, 15])
	if cov >= 0:
		var before := JSON.stringify(m.state)
		var sel = m.selected
		m._tap(m.cell_rect(cov).get_center())
		_check("tap covered cell %d ignored" % cov, JSON.stringify(m.state) == before and m.selected == sel)
	# 目标可点
	m._tap(m.cell_rect(30).get_center())
	_check("target 30 tappable (selected=%d)" % m.selected, m.selected == 30)
	m.selected = -1
	# 模拟目标在下半区
	m.guide_test_target = 51
	await _wait(2)
	await _wait(30)
	m.last_input_ms = L.now_ms()
	await _snap("lower")
	g = m.g_geom
	print("GEOM ", tag, " mode=", g.mode, " box=", g.box)
	_check("lower -> top mode", g.mode == "top")
	_check("target 51 not covered", not _covers(g, m.cell_rect(51)))
	_check("top box below screen top", g.box.position.y >= 0)
	var cov2 := -1
	for i in L.SIZE:
		if m.cell_rect(i).grow(-4).intersects(g.box):
			cov2 = i
			break
	var hit_id := ""
	for i in range(m.hits.size() - 1, -1, -1):
		var hh = m.hits[i]
		if hh.layer == "" and hh.rect.has_point(m.order_rect.get_center()):
			hit_id = hh.id
			break
	_check("order card under top panel blocked (hit=%s)" % hit_id, hit_id == "guide_panel")
	m.guide_test_target = -1
	# 走完引导 → 引导外短气泡
	m._activate(30); m._activate(15); m._activate(24); m._activate(15)
	m._deliver(0)
	await _wait(40)
	m.fx = []
	m.reactions = {}
	m._action("guide_finish", null)
	await _wait(24)
	m.fx = []
	m.banner = {}
	await _snap("bubble")
	_check("guide finished", not L.guide_active(m.state))
	print("GUIDE_SHOT ", tag, " fails=", fails)
	quit(1 if fails > 0 else 0)

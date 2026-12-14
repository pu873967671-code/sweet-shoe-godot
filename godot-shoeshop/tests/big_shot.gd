extends SceneTree
## 大棋盘自查：xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 780x1688 --fixed-fps 60 -s res://tests/big_shot.gd -- /tmp/shots 780 1688 390x844
## 窗口按手机竖屏比例（实际像素），逻辑视口由 canvas_items/expand 换算；产出 big_<tag>_*.png 并打印每个比例的格子尺寸。
## 校验：格子 ≥88、棋盘不出屏/不压到订单卡和底栏、开木箱前后格子尺寸不变。
const L := preload("res://logic.gd")
var m
var frames := 0
var out := "/tmp/shots"
var tag := "720x1280"
var full := true
var fails := 0

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var w := int(args[1]) if args.size() > 1 else 720
	var h := int(args[2]) if args.size() > 2 else 1280
	if args.size() > 3:
		tag = args[3]
	full = args.size() <= 4 or args[4] != "quick"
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
	root.get_texture().get_image().save_png(out + "/big_" + tag + "_" + name + ".png")
	print("saved ", name)

func _quiet():
	m.reactions = {}
	m.floaters = []
	m.banner = {}
	m.toast_t = 0
	m.mentor_t = 0
	m.mentor_line = ""
	m.last_input_ms = L.now_ms()

func _check(what: String, ok: bool):
	if not ok:
		fails += 1
		print("FAIL ", tag, " ", what)

func _geom(label: String) -> float:
	var vs: Vector2 = m.get_viewport_rect().size
	var bo: Vector2 = m.board_origin
	var bs: Vector2 = m.board_size
	print("GEOM %s %s viewport=%dx%d cell=%d board=%dx%d at (%d,%d) header=%s order=%s bar=%s" % [tag, label, vs.x, vs.y, m.cell_px, bs.x, bs.y, bo.x, bo.y, m.header_rect, m.order_rect, m.bar_rect])
	_check("cell>=88", m.cell_px >= 88)
	_check("board inside x", bo.x - 4 >= 0 and bo.x + bs.x + 4 <= vs.x)
	_check("order above board", m.order_rect.end.y <= bo.y - 4)
	_check("bar below board", m.bar_rect.position.y >= bo.y + bs.y + 4)
	_check("bar inside y", m.bar_rect.end.y <= vs.y)
	_check("header inside", m.header_rect.position.y >= 0)
	return m.cell_px

func _free_cells(b, n: int) -> Array:
	var r := []
	for i in L.SIZE:
		if b.cells[i] == null:
			r.append(i)
			if r.size() == n:
				break
	return r

func _run():
	await _wait(2)
	var c0 := _geom("guide")
	await _snap("01_guide")
	m._activate(16)
	m._activate(23); m._activate(24); m._activate(30); m._activate(15); m._activate(24); m._activate(15)
	m._deliver(0)
	m._action("guide_finish", null)
	var b = m.state.atelier
	seed(3)
	for step in 300:
		if step % 30 == 0:
			b.energy = 100
		var r := randi() % 10
		if r < 4:
			for i in L.SIZE:
				if L.kind(b.cells[i]) == "generator": m.selected = -1; m._activate(i); break
		elif r < 8:
			var hp = L.hint(b)
			if hp.size() == 2: m.selected = -1; m._activate(hp[0], true); m._activate(hp[1], true)
		else:
			for o in b.orders.duplicate():
				if L.indices(b, o) != null: m._deliver(o.id)
	m.modal = ""
	m.help = {}
	m.help_cells = []
	m.selected = -1
	m.fx = []
	m.appear = {}
	m.hold = {"coins": 0, "stars": 0}
	_quiet()
	await _wait(2)
	var c1 := _geom("main")
	await _snap("02_main")
	if full:
		var items = []
		for i in L.SIZE:
			if L.is_item(b.cells[i]): items.append(i)
		m.selected = items[0] if items.size() > 0 else -1
		_quiet()
		await _snap("03_selected")
		m.selected = -1
		# 交付：备齐顾客 0 的需求
		m.order_view = 0
		var o = b.orders[0]
		var cells := _free_cells(b, o.needs.size())
		for k in cells.size():
			b.cells[cells[k]] = L.item(o.needs[k].chain, o.needs[k].tier)
		_quiet()
		await _wait(2)
		await _snap("04_ready")
		m._deliver(o.id)
		await _wait(10)
		await _snap("05_deliver_fly")
		await _wait(16)
		await _snap("06_deliver_coins")
		await _wait(40)
		m.fx = []
		await _snap("07_deliver_thanks")
		_quiet()
	# 旧 bug：开木箱后棋盘缩小。打开全部木箱，格子尺寸必须不变
	for i in L.SIZE:
		if L.kind(b.cells[i]) == "crate": b.cells[i] = null
	m.selected = -1
	_quiet()
	await _wait(2)
	var c2 := _geom("crates_open")
	_check("fixed size guide=%d main=%d open=%d" % [c0, c1, c2], c0 == c1 and c1 == c2)
	if full:
		await _snap("08_crates_open")
	print("RESULT ", tag, " cell=", c1, " fails=", fails)
	quit(1 if fails > 0 else 0)

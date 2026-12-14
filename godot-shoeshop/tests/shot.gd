extends SceneTree
## 截图自查：xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 720x1280 -s res://tests/shot.gd -- /tmp/shots 1280
## 产出 redesign_*.png：引导、主界面、订单（第二位顾客/交付反馈）、选中物品、物品弹窗、工具抽屉、数据、图鉴、精品店、气泡
const L := preload("res://logic.gd")
var m
var frames := 0
var out := "/tmp/shots"
var tag := ""

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var h := int(args[1]) if args.size() > 1 else 1280
	tag = "" if h == 1280 else "_%d" % h
	DirAccess.make_dir_recursive_absolute(out)
	if FileAccess.file_exists("user://sweetshoe_save.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://sweetshoe_save.json"))
	root.size = Vector2i(720, h)
	m = load("res://main.tscn").instantiate()
	root.add_child(m)

func _snap(name: String):
	m.queue_redraw()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/redesign_" + name + tag + ".png")
	print("saved ", name)

func _process(_d):
	frames += 1
	if frames == 5:
		_run()
	return false

func _quiet():
	m.reactions = {}
	m.floaters = []
	m.banner = {}
	m.toast_t = 0
	m.mentor_t = 0
	m.mentor_line = ""
	m.last_input_ms = L.now_ms()

func _run():
	await _snap("01_guide")
	m._activate(16)
	m._activate(23); m._activate(24); m._activate(30); m._activate(15); m._activate(24); m._activate(15)
	m._deliver(0)
	await _snap("02_guide_done")
	m._action("guide_finish", null)
	var s = m.state
	var b = s.atelier
	seed(3)
	for step in 300:
		if step % 30 == 0:
			b.energy = 100
		var r := randi() % 10
		if r < 4:
			for i in L.SIZE:
				if L.kind(b.cells[i]) == "generator": m.selected = -1; m._activate(i); break
		elif r < 8:
			var h = L.hint(b)
			if h.size() == 2: m.selected = -1; m._activate(h[0], true); m._activate(h[1], true)
		else:
			for o in b.orders.duplicate():
				if L.indices(b, o) != null: m._deliver(o.id)
	m.modal = ""
	m.help = {}
	m.help_cells = []
	m.selected = -1
	_quiet()
	await _snap("03_main")
	m._switch_order(1.0)
	m.card_anim = 0
	await _snap("04_order2")
	var items = []
	for i in L.SIZE:
		if L.is_item(b.cells[i]): items.append(i)
	m.selected = items[0] if items.size() > 0 else -1
	_quiet()
	await _snap("05_selected")
	m._action("item_info", null)
	await _snap("06_item_popup")
	m.modal = ""
	m.selected = -1
	m._action("tools", null)
	await _snap("07_tools")
	m.modal = "stats"
	await _snap("08_stats")
	m.modal = "book"; m.modal_data = {"chain": "fab"}
	await _snap("09_book")
	m.modal = "boutique"
	await _snap("10_boutique")
	m.modal = ""
	# 惊喜气泡弹窗
	b.bubbles = [{"id": 99, "chain": "fab", "tier": 4, "expiresAt": L.now_ms() + 45000}]
	m._action("bubble", null)
	await _snap("11_bubble")
	m.modal = ""
	b.bubbles = []
	# 心愿求助（未备齐时点「怎么合成？」）
	m.order_view = 0
	var o = b.orders[0]
	if L.indices(b, o) == null:
		m._deliver(o.id)
	else:
		m._deliver(o.id)
	await _snap("12_order_help")
	# 后期：木箱全部打开（棋盘 9 行整格）
	m._clear_help()
	for i in L.SIZE:
		if L.kind(b.cells[i]) == "crate": b.cells[i] = null
	m.selected = -1
	_quiet()
	await _snap("13_late_board")
	quit()

extends SceneTree
## 特效截图：xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 720x1280 --fixed-fps 60 -s res://tests/fx_shot.gd -- /tmp/shots
## 产出 fx_*.png：高级合成（吸附 / 爆开 / 回弹+新发现+木箱碎裂）、工具篮产出、交付飞行、柔和模式、设置开关
const L := preload("res://logic.gd")
var m
var frames := 0
var out := "/tmp/shots"

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	if FileAccess.file_exists("user://sweetshoe_save.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://sweetshoe_save.json"))
	root.size = Vector2i(720, 1280)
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
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/fx_" + name + ".png")
	print("saved ", name)

func _quiet():
	m.reactions = {}
	m.floaters = []
	m.banner = {}
	m.toast_t = 0
	m.mentor_t = 0
	m.mentor_line = ""
	m.last_input_ms = L.now_ms()

func _free_cells(b, n: int, avoid := []) -> Array:
	var r := []
	for i in L.SIZE:
		if b.cells[i] == null and not avoid.has(i):
			r.append(i)
			if r.size() == n:
				break
	return r

func _run():
	m._activate(16)
	m._activate(23); m._activate(24); m._activate(30); m._activate(15); m._activate(24); m._activate(15)
	m._deliver(0)
	m._action("guide_finish", null)
	var b = m.state.atelier
	_quiet()
	await _wait(60)
	# 高级合成：目标格紧挨木箱
	var target := -1
	for i in L.SIZE:
		if b.cells[i] == null or L.kind(b.cells[i]) == "item":
			for nn in L.adjacent(i):
				if L.kind(b.cells[nn]) == "crate":
					target = i
			if target >= 0:
				break
	var src := -1
	for i in L.SIZE:
		if i != target and abs(i - target) > 8 and (b.cells[i] == null or L.kind(b.cells[i]) == "item"):
			src = i
			break
	b.cells[target] = L.item("fab", 6)
	b.cells[src] = L.item("fab", 6)
	m.queue_redraw()
	await _wait(3)
	m.drop_pos = m.cell_rect(src).get_center() + Vector2(0, -40)
	m._commit(L.move(b, src, target))
	m.drop_pos = Vector2(-1, -1)
	await _wait(4)
	await _snap("01_merge_pull")
	await _wait(5)
	await _snap("02_merge_burst")
	await _wait(6)
	await _snap("03_merge_pop")
	await _wait(10)
	await _snap("04_merge_discover")
	await _wait(150)
	_quiet()
	# 工具篮产出
	b.energy = 100
	for i in L.SIZE:
		if L.kind(b.cells[i]) == "generator":
			b.cells[i].charges = maxi(1, b.cells[i].charges)
			m.selected = -1
			m._activate(i)
			break
	await _wait(9)
	await _snap("05_spawn_fly")
	await _wait(60)
	_quiet()
	# 交付：备齐顾客 0 的需求
	m.order_view = 0
	var o = b.orders[0]
	var cells := _free_cells(b, o.needs.size())
	for k in cells.size():
		b.cells[cells[k]] = L.item(o.needs[k].chain, o.needs[k].tier)
	m.queue_redraw()
	await _wait(3)
	m._deliver(o.id)
	await _wait(10)
	await _snap("06_deliver_items")
	await _wait(14)
	await _snap("07_deliver_coins")
	await _wait(80)
	_quiet()
	# 设置开关 → 柔和
	m.modal = "stats"
	m.queue_redraw()
	await _wait(3)
	await _snap("08_settings")
	m._action("fx_mode", "gentle")
	m.modal = ""
	_quiet()
	var two := _free_cells(b, 2)
	b.cells[two[0]] = L.item("lea", 2)
	b.cells[two[1]] = L.item("lea", 2)
	await _wait(3)
	m._commit(L.move(b, two[0], two[1]))
	await _wait(5)
	await _snap("09_gentle_merge")
	assert(m.state.effects == "gentle")
	m._action("fx_mode", "full")
	quit()

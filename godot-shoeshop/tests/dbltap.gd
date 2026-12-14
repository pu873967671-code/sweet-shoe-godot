extends SceneTree
## 棋盘「双击开详情」校验（2026-12-08）：
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 780x1688 --fixed-fps 60 -s res://tests/dbltap.gd -- /tmp/shots 780 1688
## 单击选中不开详情 / 双击开详情 / 慢速两次点击不开且保持选中 / 位移 ≥20px 不算双击 / 合成后马上再点不开 /
## 底栏「详情」仍能开 / 生成器单击仍产出、双击 = 产出两次且不开详情 / 拖动合成不受影响。失败退出码 1。
const L := preload("res://logic.gd")
var m
var frames := 0
var out := "/tmp/shots"
var fails := 0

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

func _check(what: String, ok: bool):
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _click(p: Vector2):
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = p
	ev.pressed = true
	m._gui_input(ev)
	ev = ev.duplicate()
	ev.pressed = false
	m._gui_input(ev)

func _reset_tap():
	m.last_tap_cell = -1
	m.last_tap_ms = -100000

func _find(kind: String, b: Dictionary, avoid := []) -> int:
	for i in b.cells.size():
		if b.cells[i] != null and L.kind(b.cells[i]) == kind and not (i in avoid):
			return i
	return -1

func _empty(b: Dictionary, avoid := []) -> int:
	for i in b.cells.size():
		if b.cells[i] == null and not (i in avoid):
			return i
	return -1

# 工具篮只往相邻空格产出：保证相邻至少有 n 个空格
func _room(b: Dictionary, g: int, n: int):
	var free := 0
	for i in L.adjacent(g):
		if b.cells[i] == null:
			free += 1
	for i in L.adjacent(g):
		if free >= n:
			break
		if b.cells[i] != null and L.kind(b.cells[i]) == "item":
			b.cells[i] = null
			free += 1

func _count_items(b: Dictionary) -> int:
	var n := 0
	for c in b.cells:
		if c != null and L.kind(c) == "item":
			n += 1
	return n

func _run():
	var s: Dictionary = m.state
	s.mergeGuide = 6
	var b: Dictionary = m.board()
	b.energy = 100
	m.modal = ""
	m.selected = -1
	await _wait(2)
	# 放两件不同、不能合成的材料 + 一对能合成的
	var a := _empty(b)
	b.cells[a] = L.item("fab", 1)
	var c := _empty(b, [a])
	b.cells[c] = L.item("lea", 3)
	await _wait(2)
	var pa: Vector2 = m.cell_rect(a).get_center()
	# 1 单击选中，不开详情
	_reset_tap()
	_click(pa)
	_check("单击材料：选中（%d）、不开详情（modal=%s）" % [m.selected, m.modal], m.selected == a and m.modal == "")
	# 2 慢速再点（>0.35 秒）：保持选中、不开、不闪（中途 selected 不变 -1）
	await create_timer(0.45).timeout
	_click(pa)
	_check("慢速第二下（0.45 秒后）：不开详情、仍选中", m.modal == "" and m.selected == a)
	# 三下慢速都不开
	await create_timer(0.4).timeout
	_click(pa)
	_check("慢速第三下：仍不开", m.modal == "" and m.selected == a)
	# 3 双击（同一帧两下）→ 开详情
	await create_timer(0.4).timeout
	_click(pa)
	_click(pa + Vector2(6, 4))
	_check("双击（间隔 <0.35 秒、位移 7px）：打开详情卡（modal=%s，index=%s）" % [m.modal, str(m.modal_data.get("index", -1))], m.modal == "item" and int(m.modal_data.get("index", -1)) == a)
	m.modal = ""
	await _wait(2)
	# 4 未选中时快速双击：第一下选中，第二下开
	m.selected = -1
	_reset_tap()
	_click(pa)
	_click(pa)
	_check("未选中时双击：选中并打开详情", m.modal == "item" and m.selected == a)
	m.modal = ""
	await _wait(2)
	# 5 位移 ≥20px（同一格内）不算双击
	m.selected = -1
	_reset_tap()
	var r: Rect2 = m.cell_rect(a)
	_click(r.get_center() + Vector2(-14, 0))
	_click(r.get_center() + Vector2(14, 0))
	_check("两下位移 28px：不开详情（%s）" % m.modal, m.modal == "" and m.selected == a)
	await create_timer(0.4).timeout
	# 6 选中 A 再快速点另一件 B（不能合成）：换选中，不开
	_reset_tap()
	_click(pa)
	_click(m.cell_rect(c).get_center())
	_check("快速点另一格：改选另一格、不开详情", m.modal == "" and m.selected == c)
	await create_timer(0.4).timeout
	# 7 合成后马上再点合成结果：不开详情
	var x1 := _empty(b, [a, c])
	b.cells[x1] = L.item("fab", 1)
	await _wait(1)
	m.selected = -1
	_reset_tap()
	_click(pa)
	await create_timer(0.4).timeout
	_click(m.cell_rect(x1).get_center())
	var merged := b.cells[x1] != null and int(b.cells[x1].tier) == 2 and b.cells[a] == null
	_click(m.cell_rect(x1).get_center())
	_check("点选中 → 点同款合成后立刻再点结果：已合成、不开详情", merged and m.modal == "" and m.selected == x1)
	await create_timer(0.4).timeout
	# 8 底栏「详情」仍能打开
	m.selected = c
	m.queue_redraw()
	await _wait(2)
	var opened := false
	for i in range(m.hits.size() - 1, -1, -1):
		var h = m.hits[i]
		if h.id == "item_info" and h.layer == "":
			_click(h.rect.get_center())
			opened = m.modal == "item"
			break
	_check("底栏「详情」按钮：打开详情卡（≥88 高）", opened)
	m.modal = ""
	await _wait(2)
	# 9 生成器：单击仍产出；双击 = 每次点击都产出，且不开详情
	var g := _find("generator", b)
	_check("棋盘上有工具篮（%d）" % g, g >= 0)
	var pg: Vector2 = m.cell_rect(g).get_center()
	m.selected = -1
	_reset_tap()
	_room(b, g, 2)
	var n0 := _count_items(b)
	var e0: int = b.energy
	_click(pg)
	var n1 := _count_items(b)
	_check("生成器单击：产出 1 件（%d→%d，能量 %d→%d）、不开详情" % [n0, n1, e0, b.energy], n1 == n0 + 1 and m.modal == "")
	_click(pg)
	var n2 := _count_items(b)
	_check("生成器再点（已选中、紧接着 = 双击）：再产出 1 件（%d→%d）、仍不开详情" % [n1, n2], n2 == n1 + 1 and m.modal == "")
	await create_timer(0.4).timeout
	_room(b, g, 1)
	n2 = _count_items(b)
	_click(pg)
	_check("生成器慢速再点：照常产出（%d→%d）" % [n2, _count_items(b)], _count_items(b) == n2 + 1 and m.modal == "")
	# 10 拖动合成不受影响
	var d1 := _empty(b)
	b.cells[d1] = L.item("spk", 1)
	var d2 := _empty(b, [d1])
	b.cells[d2] = L.item("spk", 1)
	m.selected = -1
	await _wait(2)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = m.cell_rect(d1).get_center()
	ev.pressed = true
	m._gui_input(ev)
	var mv := InputEventMouseMotion.new()
	mv.position = m.cell_rect(d2).get_center()
	m._gui_input(mv)
	ev = ev.duplicate()
	ev.position = mv.position
	ev.pressed = false
	m._gui_input(ev)
	_check("拖动合成照常（2 级在 %d）" % d2, b.cells[d2] != null and int(b.cells[d2].tier) == 2 and b.cells[d1] == null and m.modal == "")
	print("dbltap fails=", fails)
	quit(1 if fails > 0 else 0)

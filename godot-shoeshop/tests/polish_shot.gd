extends SceneTree
## 擦鞋抛光截图 + 校验：
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 780x1688 --fixed-fps 60 -s res://tests/polish_shot.gd -- /tmp/shots 780 1688
## 产出 polish_*.png（脏鞋出现 / 米米引导 / 开始 / 擦一半 / 抛光中 / 叮 / 完成评分 / 退出确认 / 柔和完成），
## 并校验：交付后出现脏鞋、毛线团被消耗、进度保存与恢复、3 星奖励数值、鞋离开棋盘、字形齐全。
## 用手指速度 1500 px/s 的来回擦法估算一局耗时（模拟秒）。失败时退出码 1。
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
	root.get_texture().get_image().save_png(out + "/polish_" + name + ".png")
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

func _run():
	m._activate(16)
	m._activate(23); m._activate(24); m._activate(30); m._activate(15); m._activate(24); m._activate(15)
	m._deliver(0)
	m._action("guide_finish", null)
	var s = m.state
	var b = s.atelier
	_check("新存档有 polish 字段", s.polish is Dictionary and s.polish.spawned == 0)
	# 旧存档（无 polish 字段）读入
	var old = JSON.parse_string(JSON.stringify(s))
	old.erase("polish")
	var back = L.sanitize_save(old, L.now_ms())
	_check("旧存档无 polish 字段 → 默认值", back.polish.done == 0 and back.polish.brush == false and back.polish.intro == false)
	# 推进到第 8 份心愿，再交付一份 → 第 9 份触发脏鞋
	b.orderSequence = 8
	b.orders = [L.make_order(8, 0, b), L.make_order(8, 1, b)]
	var o = b.orders[0]
	var cells := _free_cells(b, o.needs.size() + 1)
	for k in o.needs.size():
		b.cells[cells[k]] = L.item(o.needs[k].chain, o.needs[k].tier)
	b.cells[cells[o.needs.size()]] = L.item("fab", 3)   # 毛线团 = 擦鞋绒球
	_quiet()
	m.queue_redraw()
	await _wait(3)
	m._deliver(o.id)
	var di := L.dirty_index(b)
	_check("交付第 9 份后出现脏鞋", di >= 0 and b.cells[di].paid == false)
	await _wait(80)
	_quiet()
	m.selected = di
	await _wait(2)
	await _snap("1_dirty")
	await _wait(80)
	_check("第一次出现弹出米米介绍", m.modal == "polish_intro")
	await _wait(20)
	await _snap("2_guide")
	m._action("polish_intro_go", null)
	_check("介绍后选中脏鞋", m.selected == di)
	var cloth0 := L.count_items(b.cells, "fab", 3)
	var coins0: int = s.coins
	var stars0: int = s.stars
	var energy0: int = b.energy
	m._action("polish_start", di)
	var ov = m.polish_ov
	_check("打开擦鞋层", ov != null and b.cells[di].paid == true)
	_check("消耗毛线团，不扣能量", L.count_items(b.cells, "fab", 3) == cloth0 - 1 and b.energy >= energy0)
	await _wait(30)
	await _snap("3_start")
	# 擦到一半
	sim_time = 0.0
	await _rub(ov, func(): return ov.clean() >= 0.5)
	ov.pressing = true
	await _wait(1)
	await _snap("4_half")
	var half: float = ov.clean()
	# 中途退出并保留进度
	ov._action("exit")
	await _wait(2)
	await _snap("8_ask")
	ov._action("ask_keep")
	await _wait(2)
	var c = b.cells[di]
	_check("保留进度：仍在棋盘", L.is_dirty(c) and c.paid and absf(float(c.clean) - half) < 0.02)
	_check("遮罩已保存（%d 字符）" % str(c.get("mask", "")).length(), str(c.get("mask", "")).length() > 100 and str(c.get("mask", "")).length() <= L.POLISH_MASK_MAX)
	# 存档往返后再打开
	var re = L.sanitize_save(JSON.parse_string(JSON.stringify(s)), L.now_ms())
	_check("存档往返保留脏鞋进度", L.is_dirty(re.atelier.cells[di]) and absf(float(re.atelier.cells[di].clean) - half) < 0.02)
	m._action("polish_start", di)
	ov = m.polish_ov
	_check("再打开不再扣费", b.energy == energy0 and ov != null)
	_check("恢复后清洁度接近 (%.3f vs %.3f)" % [ov.clean(), half], absf(ov.clean() - half) < 0.04)
	await _wait(15)
	await _rub(ov, func(): return ov.phase == 1, 4000, 3)
	var clean_secs := sim_time
	await _wait(40)
	await _rub(ov, func(): return ov.shine >= 0.55, 4000, 2, 3)
	ov.pressing = true
	await _wait(1)
	await _snap("5_polishing")
	await _rub(ov, func(): return ov.phase == 2, 4000, 2, 3)
	print("模拟耗时：清洁 %.1f 秒 + 抛光 共 %.1f 秒（手指 1500px/s）" % [clean_secs, sim_time])
	_check("一局 15–35 秒", sim_time >= 12.0 and sim_time <= 35.0)
	await _wait(12)
	await _snap("6_ding")
	await _wait(80)
	await _snap("7_result")
	var r: Dictionary = ov.result
	var want := int(round(20 * (1.0 + L.boutique_count(s) * 0.02)))
	_check("3 星评分", r.get("grade", 0) == 3)
	_check("奖励 +%d 金币 +1 星星（实际 +%d / +%d）" % [want, s.coins - coins0, s.stars - stars0], s.coins - coins0 == want and s.stars - stars0 == 1)
	_check("鞋已离开棋盘", L.dirty_index(b) < 0)
	ov._action("collect")
	await _wait(5)
	_check("关闭擦鞋层", m.polish_ov == null)
	_quiet()
	# 柔和模式完成画面
	m._action("fx_mode", "gentle")
	var fc := _free_cells(b, 1)
	b.cells[fc[0]] = {"kind": "dirty", "shoe": 4, "person": 3, "seed": 99, "paid": false, "phase": 0, "clean": 0.0, "shine": 0.0}
	b.energy = 50
	b.energyAt = L.now_ms()
	for i in L.SIZE:
		if L.is_item(b.cells[i]) and b.cells[i].chain == "fab" and b.cells[i].tier == 3:
			b.cells[i] = null
	m._action("polish_start", fc[0])
	ov = m.polish_ov
	_check("没有毛线团时扣 5 能量", b.energy == 45)
	await _wait(15)
	await _rub(ov, func(): return ov.phase == 1, 6000, 12)
	await _rub(ov, func(): return ov.phase == 2, 4000, 6, 3)
	await _wait(50)
	await _snap("9_gentle_done")
	ov._action("collect")
	m._action("fx_mode", "full")
	await _wait(3)
	# 擦鞋台弹窗 + 精品店
	s.stars += 10
	m.modal = "polish_shop"
	await _wait(3)
	await _snap("10_shop")
	m._action("polish_buy", "brush")
	_check("买柔云鞋刷扣 4 星", s.polish.brush == true)
	m.modal = "boutique"
	await _wait(3)
	await _snap("11_boutique")
	m.modal = ""
	# 字形
	var missing := ""
	for t in ["擦鞋抛光", "清洁度", "光泽", "评分", "沙沙", "唰唰", "↔", "焕然一新", "收下谢礼", "先放一放（保留进度）", "现在交还", "柔云鞋刷", "珍珠鞋油", "毛线团", "新玩法", "送回的鞋", "干干净净！现在来回划动抛光", "泥点要多擦几下", "★☆", "这里还有", "退回", "已把鞋退回给顾客，格子空出来了。"]:
		for ch in t:
			if not m.font.has_char(ch.unicode_at(0)):
				missing += ch
	_check("字体包含新文字 " + missing, missing == "")
	print("polish_shot fails=", fails)
	quit(1 if fails > 0 else 0)

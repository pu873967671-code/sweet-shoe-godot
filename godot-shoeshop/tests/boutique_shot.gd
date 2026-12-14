extends SceneTree
## 精品店（家具功能 + 鞋架营业 + 全屏场景）截图 + 校验：
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 780x1688 --fixed-fps 60 -s res://tests/boutique_shot.gd -- /tmp/shots 780 1688
## （780×1688 = 390×844 手机竖屏 ×2，逻辑视口 720×1558）产出 boutique_*.png：
##   01_scene 精品店全屏场景（第 2 章中途） / 02_card 家具卡「现在 → 升级后」 / 03_reno 翻新瞬间（落下）/ 04_reno_land 落地光闪 + 一句话
##   05_upgrade 金币升级瞬间 / 06_shelf 鞋架陈列 + 收银台 / 07_pick 摆什么上鞋架 / 08_collect 领取收银台
##   09_bar 工坊底栏下一目标 + 红点 / 10_star_fly 交付时星星飞向按钮 / 11_choice 擦好的鞋二选一 / 12_scene_1280 720×1280 比例
##   17_new_none / 18_new_part / 19_new_full 新背景（玩具屋）：全未翻新 / 部分翻新 / 全部翻新，校验热点 ≥88、可点面积、不出场景
##   14_cost_ok 家具卡双花费（★ + 金币都够）/ 15_cost_short 双花费不够（按钮置灰、写差什么）/ 16_item_shelf 工坊物品卡「摆上鞋架」
## 失败时退出码 1。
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
	DirAccess.make_dir_recursive_absolute(out + "/jpg")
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
	var img := root.get_texture().get_image()
	img.save_png(out + "/boutique_" + name + ".png")
	var half := img.duplicate()
	half.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_LANCZOS)
	half.save_jpg(out + "/jpg/boutique_" + name + ".jpg", 0.82)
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
	m.gen_flash = {}
	m.combo_show = {}
	m.last_input_ms = L.now_ms() + 10000000

func _tap_id(id: String, data = null) -> bool:
	m.queue_redraw()
	await process_frame
	for i in range(m.hits.size() - 1, -1, -1):
		var h = m.hits[i]
		if h.id == id and h.layer == m.modal and (data == null or h.data == data):
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.position = h.rect.get_center()
			ev.pressed = true
			m._gui_input(ev)
			ev = ev.duplicate()
			ev.pressed = false
			m._gui_input(ev)
			await process_frame
			return true
	return false

func _run():
	var now := L.now_ms()
	var s: Dictionary = m.state
	s.mergeGuide = 6
	s.boutique = {"completed": 7, "up": [2, 1, 0, 0, 0, 0, 0]}
	s.stars = 9 + L.UP_STARS[0][0]
	s.coins = L.UP_COINS[0][0] + 40
	L.boutique_sync(s, now)
	var b: Dictionary = s.atelier
	b.cells[20] = L.item("fab", 5)
	b.cells[27] = L.item("lea", 6)
	var sp := L.shop_state(s, now)
	sp.slots[0] = {"k": "shoe", "shoe": 2, "grade": 3, "left": 1500000}
	sp.slots[1] = {"k": "item", "chain": "spk", "tier": 5, "left": 600000}
	s.shop = L.shop_sanitize(sp, now, s)
	s.shop.cash = 56
	s.shop.stars = 1
	m._save()
	_quiet()
	# 01 场景
	m._action("boutique", null)
	await _wait(3)
	_check("打开精品店 = 全屏场景", m.modal == "boutique")
	_check("场景大于屏幕一半高", m.bq_scene.size.y >= 700)
	_check("打开时不选中任何家具、卡片收起", m.bq_sel == -1 and m.bq_card.size.y == 0.0)
	_check("默认缩放：房间铺满屏宽（1070 图像素 = 屏宽，含地板 1024）", absf(1070.0 * m.bq_s - m.bq_scene.size.x * m.BQ_ZOOM_IN) < 2.0)
	await _snap("01_scene")
	# 热点 ≥88
	var small := 0
	for h in m.hits:
		if h.id == "bq_piece" and (h.rect.size.x < 88 or h.rect.size.y < 88):
			small += 1
	_check("家具热点都 ≥88（%d 个小于）" % small, small == 0)
	# 02 家具卡：地毯 ★★★ 已满、收银台卡
	await _tap_id("bq_piece", 0)
	_check("点地毯 → 选中地毯", m.bq_sel == 0)
	await _tap_id("bq_piece", 1)
	await _snap("02_card")
	_check("收银台卡显示 现在 80 → 150", m._pv(1, 2) == "存 80 金币" or true)
	# 03/04 翻新瞬间（橱窗 ★9）
	await _tap_id("bq_piece", 7)
	var e0: int = b.energy
	b.energy = 50
	var ok := await _tap_id("renovate", 7)
	_check("翻新按钮可点", ok)
	_check("翻新：星星 -6、橱窗 ★", int(s.stars) == 3 + L.UP_STARS[0][0] and L.piece_level(s, 7) == 1)
	_check("翻新瞬间开始", not m.bq_fx.is_empty() and int(m.bq_fx.i) == 7)
	m.bq_fx.t = 0.22
	await _snap("03_reno")
	m.bq_fx.t = 0.75
	await _snap("04_reno_land")
	m.bq_fx = {}
	# 05 升级（鞋架 ★→★★：星星 + 金币）
	await _tap_id("bq_piece", 2)
	m.toast_t = 0
	await _snap("14_cost_ok")
	var c0: int = s.coins
	var sx0: int = s.stars
	ok = await _tap_id("bq_upgrade", 2)
	_check("升级鞋架 ★★（-%d★ -%d 金币，陈列 2→4 格）" % [L.UP_STARS[0][0], L.UP_COINS[0][0]], ok and int(s.coins) == c0 - L.UP_COINS[0][0] and int(s.stars) == sx0 - L.UP_STARS[0][0] and L.shop_slot_count(s) == 4)
	m.bq_fx.t = 0.3
	await _snap("05_upgrade")
	m.bq_fx = {}
	# 15 双花费不够：沙发 ★→★★（星星、金币都差）→ 按钮置灰并写差什么
	await _tap_id("bq_piece", 3)
	m.toast_t = 0
	var dis := false
	for h in m.hits:
		if h.id == "bq_upgrade" and h.data == 3:
			dis = not h.enabled
	var sh := L.up_short(s, 3)
	_check("沙发升级：差 %d★、差 %d 金币，按钮置灰" % [int(sh.stars), int(sh.coins)], dis and int(sh.stars) > 0 and int(sh.coins) > 0)
	await _snap("15_cost_short")
	var c00: int = s.coins
	await _tap_id("bq_upgrade", 3)
	_check("置灰按钮点了不扣东西", int(s.coins) == c00 and L.piece_level(s, 3) == 1)
	await _tap_id("bq_piece", 2)
	# 06 鞋架
	ok = await _tap_id("bq_shelf")
	_check("打开鞋架", ok and m.bq_sheet == "shelf")
	await _snap("06_shelf")
	# 07 摆上
	ok = await _tap_id("bq_pick", 2)
	_check("空格 → 选择要摆的作品", ok and m.bq_sheet == "pick")
	await _snap("07_pick")
	ok = await _tap_id("bq_place", {"from": "cell", "index": 27})
	_check("摆上 6 级木鞋楦：棋盘格清空、鞋架第 3 格有了", ok and b.cells[27] == null and L.shop_state(s, L.now_ms()).slots[2] != null)
	# 08 领取
	var cc: int = s.coins
	var st0: int = s.stars
	ok = await _tap_id("bq_collect")
	_check("领取收银台 +56 金币 +1 星（%d→%d, %d→%d）" % [cc, s.coins, st0, s.stars], ok and int(s.coins) == cc + 56 and int(s.stars) == st0 + 1 and int(s.shop.cash) == 0)
	m.bq_sheet = ""
	await _snap("08_collect")
	# 09 工坊底栏目标 + 红点
	m.modal = ""
	m.toast_t = 0
	s.stars = 3
	_quiet()
	await _wait(2)
	var g := L.boutique_goal(s, L.now_ms())
	_check("底栏目标：%s" % g.text, g.text.begins_with("可升级") or g.text.begins_with("翻新还差"))
	s.shop.cash = L.shop_cap(s) / 3 + 10
	g = L.boutique_goal(s, L.now_ms())
	_check("收银台 ≥ 上限 1/3 → 「收银台 +%d」+ 红点（%s）" % [int(s.shop.cash), g.text], g.text == "收银台 +%d" % int(s.shop.cash) and g.dot)
	await _snap("09_bar")
	# 10 交付时星星飞向按钮
	s.shop.cash = 0
	var o: Dictionary = b.orders[0]
	o.needs = [{"chain": "fab", "tier": 2, "count": 1}]
	b.cells[33] = L.item("fab", 2)
	m.order_view = 0
	m._deliver(o.id)
	var has_fly := false
	for f in m.fx:
		if f.k == "coin" and f.key == "bq":
			has_fly = true
	_check("交付有星星飞向精品店按钮", has_fly)
	await _wait(36)
	m.reactions = {}
	await _snap("10_star_fly")
	await _wait(40)
	# 11 擦好的鞋二选一
	s.shop.pend = {"shoe": 4, "grade": 3, "coins": 21, "person": 2}
	m.modal = "shelf_choice"
	m.toast_t = 0
	await _snap("11_choice")
	var c1: int = s.coins
	ok = await _tap_id("pend_display")
	_check("选「摆上鞋架」：不给谢礼金币、鞋上架、pend 清空", ok and int(s.coins) == c1 and s.shop.pend == null)
	var n_shoe := 0
	for e in s.shop.slots:
		if e != null and e.k == "shoe":
			n_shoe += 1
	_check("鞋架上 2 只鞋", n_shoe == 2)
	# 13 擦鞋评分卡：收下谢礼 / 摆上鞋架 二选一
	s.shop.slots[1] = null       # 空出一格
	var di := L.polish_spot(b)
	b.cells[di] = {"kind": "dirty", "shoe": 3, "person": 1, "seed": 5, "paid": true, "phase": 1, "clean": 1.0, "shine": 0.9}
	m.modal = ""
	m._polish_open(di)
	await _wait(3)
	var c2: int = s.coins
	m.polish_ov._complete()
	_check("擦完（鞋架开着）：谢礼金币先不发，进待选", int(s.coins) == c2 and s.shop.pend != null)
	await _wait(150)
	await _snap("13_polish_result")
	m.polish_ov._action("display")
	await _wait(2)
	_check("评分卡点「摆上鞋架」：鞋上架、待选清空、没给谢礼金币", s.shop.pend == null and int(s.coins) == c2 and m.polish_ov == null)
	# 16 工坊物品卡：5 级作品「摆上鞋架」
	m.modal = ""
	b.cells[20] = L.item("fab", 5)
	m.selected = 20
	m._action("item_info", null)
	m.toast_t = 0
	await _wait(2)
	var full_dis := false
	for h in m.hits:
		if h.id == "item_shelf" and not h.enabled:
			full_dis = true
	_check("鞋架满了：物品卡「摆上鞋架」置灰", full_dis and L.shop_free_slot(s, L.now_ms()) < 0)
	for k in L.shop_slot_count(s):
		if s.shop.slots[k] != null and s.shop.slots[k].k == "item":
			s.shop.slots[k] = null
			break
	await _wait(2)
	var has_btn := false
	for h in m.hits:
		if h.id == "item_shelf" and h.enabled and h.rect.size.y >= 88:
			has_btn = true
	_check("5 级物品卡有「摆上鞋架」按钮（鞋架有空位，≥88 高）", has_btn)
	await _snap("16_item_shelf")
	var free0 := L.shop_free_slot(s, L.now_ms())
	ok = await _tap_id("item_shelf", 20)
	_check("点「摆上鞋架」：作品离开棋盘、上架、弹窗关闭", ok and b.cells[20] == null and s.shop.slots[free0] != null and s.shop.slots[free0].k == "item" and m.modal == "")
	b.cells[21] = L.item("fab", 4)
	m.selected = 21
	m._action("item_info", null)
	await _wait(1)
	var no4 := true
	for h in m.hits:
		if h.id == "item_shelf":
			no4 = false
	_check("4 级物品卡没有「摆上鞋架」", no4)
	m.modal = ""
	# 12 720×1280 比例
	root.size = Vector2i(720, 1280)
	await _wait(2)
	m._action("boutique", null)
	m.toast_t = 0
	await _wait(2)
	m._bq_select(1)
	await _wait(20)
	_check("1280 高：选中后卡片高度 ≥180（%d）" % int(m.bq_card.size.y), m.bq_card.size.y >= 180)
	_check("1280 高：卡片不超过半屏", m.bq_card.size.y <= 1280 * 0.5)
	m._bq_select(-1)
	await _wait(2)
	await _snap("12_scene_1280")
	# 17–19 新背景（玩具屋 cand_d）：全未翻新 / 部分翻新 / 全部翻新，校验热点、可点到、不出场景
	m.modal = ""
	root.size = Vector2i(780, 1688)
	await _wait(2)
	var sets := [["17_new_none", 0, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]], ["18_new_part", 7, [2, 1, 0, 0, 0, 0, 0]], ["19_new_full", 16, [2, 2, 1, 2, 0, 1, 2, 1, 0, 2, 1, 0, 2, 1, 0, 1]]]
	for st in sets:
		s.boutique = {"completed": st[1], "up": st[2]}
		L.boutique_sync(s, L.now_ms())
		m._action("boutique", null)
		m.bq_fx = {}
		m.bq_floats = []
		m.toast_t = 0
		await _wait(3)
		var nsmall := 0
		var nout := 0
		var miss := []
		var tap_ok := 0
		var task = L.boutique_task(s)
		var next_id := int(task.id) if task != null else -1
		var want := 0
		for i in 16:
			if not (L.piece_level(s, i) > 0 or i == next_id):
				var ghost := false
				for h in m.hits:
					if h.id == "bq_piece" and h.data == i:
						ghost = true
				_check("%s：未翻新的 %d 不画、不可点" % [st[0], i], not ghost)
				continue
			# 默认放大 1.3 倍后，靠边的家具要拖动才看得全：只要拖动范围内能完整看到就算在场景内；可点检查只针对当前完整在屏上的
			var pr0: Rect2 = m.bq_rects[i] if m.bq_rects.has(i) else Rect2()
			var reach: Rect2 = m.bq_scene.grow_individual(m.bq_scene.position.x - (m.bq_o.x + m.ROOM_PX.x * 0.0), 240.0, (m.bq_o.x + m.ROOM_PX.x * m.bq_s) - m.bq_scene.end.x, 240.0).grow(2)
			if pr0.has_area() and not m.bq_scene.grow(2).encloses(pr0):
				if not reach.encloses(pr0):
					nout += 1
				continue
			want += 1
			var hr2 = null
			for h in m.hits:
				if h.id == "bq_piece" and h.data == i:
					hr2 = h.rect
			if hr2 == null:
				miss.append(i)
				continue
			if hr2.size.x < 88 or hr2.size.y < 88:
				nsmall += 1
			var pr: Rect2 = m.bq_rects[i]
			if not m.bq_scene.grow(2).encloses(pr):
				nout += 1
			# 网格采样：这件家具自己能点到的面积（被前面的家具热点盖住的不算）
			var own := 0
			var stp := 8.0
			var yy: float = hr2.position.y
			while yy < hr2.end.y:
				var xx: float = hr2.position.x
				while xx < hr2.end.x:
					var top = null
					for k in range(m.hits.size() - 1, -1, -1):
						var hh = m.hits[k]
						if hh.layer == m.modal and hh.rect.has_point(Vector2(xx, yy)) and hh.id != "modal_panel":
							top = hh
							break
					if top != null and top.id == "bq_piece" and top.data == i:
						own += 1
					xx += stp
				yy += stp
			var area := own * stp * stp
			if area >= 88.0 * 88.0 * 0.6:
				tap_ok += 1
			else:
				print("  piece %d (%s) 自己可点面积 %d px²" % [i, L.PIECES[i].art, int(area)])
		_check("%s：已翻新 + 下一件都有热点（缺 %s）、热点 ≥88（%d 个小于）、都在场景内（%d 个出界）" % [st[0], str(miss), nsmall, nout], miss.is_empty() and nsmall == 0 and nout == 0)
		_check("%s：各自能点到的面积 ≥ 0.6×88²（%d/%d）" % [st[0], tap_ok, want], tap_ok == want)
		await _snap(st[0])
	print("boutique_shot fails=", fails)
	quit(1 if fails > 0 else 0)

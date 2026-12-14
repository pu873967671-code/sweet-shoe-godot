extends SceneTree
## 持续合成循环截图 + 校验：
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 780x1688 --fixed-fps 60 -s res://tests/loop_shot.gd -- /tmp/shots 780 1688
## （780×1688 = 390×844 手机竖屏 ×2，逻辑视口 720×1558）产出 loop_*.png：
##   01_layout 新档布局 / 02_hint_pair 停手提示一对 / 03_hint_deliver 提示交付 / 04_need_check 打勾与「再合 1 次」
##   05_need_tap 点需求 → 生成器闪光 + 手指 / 06_crate_crack 礼盒裂纹 / 07_crate_open 礼盒打开
##   08_combo 连击 ×3 / 09_combo5 连击 ×5 + 小礼 / 10_lucky 幸运金光 / 11_today 今日进度条
##   12_wish 今日心愿小宝箱弹窗 / 13_wish_open 打开 / 14_gentle_hint 柔和模式静态描边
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
	root.get_texture().get_image().save_png(out + "/loop_" + name + ".png")
	print("saved ", name)

func _check(what: String, ok: bool):
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

## 不要提示：把「最后操作时间」放到未来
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

func _idle():
	m.last_input_ms = L.now_ms() - 4000

func _clear_items(b):
	for i in L.SIZE:
		if L.is_item(b.cells[i]) or L.kind(b.cells[i]) == "chest":
			b.cells[i] = null

func _set_order(b, needs: Array):
	var o: Dictionary = b.orders[0]
	o.needs = []
	for n in needs:
		o.needs.append({"chain": n[0], "tier": n[1], "count": 1})
	m.order_view = 0

func _lucky_seed() -> int:
	for sd in range(1, 100000):
		var p := {"seed": sd}
		L.loop_rand(p)
		L.loop_rand(p)
		if L.loop_rand(p) < L.LUCKY_RATE:
			return sd
	return 1

func _no_lucky_seed() -> int:
	for sd in range(1, 100000):
		var p := {"seed": sd}
		var a := L.loop_rand(p)
		L.loop_rand(p)
		if L.loop_rand(p) >= L.LUCKY_RATE * 3 and a > 0.6:
			return sd
	return 1

func _run():
	var s = m.state
	var b = s.atelier
	_check("新档：缝纫篮 16、制鞋工具箱 %d" % L.LEA_START, b.cells[16].chain == "fab" and b.cells[L.LEA_START].chain == "lea")
	m._activate(16)
	m._activate(23); m._activate(24); m._activate(30); m._activate(15); m._activate(24); m._activate(15)
	_check("引导第 4 步仍能开箱（原版规则）", s.mergeGuide == 4 and b.cells[14] == null)
	m._deliver(0)
	m._action("guide_finish", null)
	_check("引导完成", not L.guide_active(s))
	await _wait(150)
	m.fx = []
	_quiet()
	await _snap("01_layout")
	# ---- 02 停手 3 秒：心愿相关的一对轻跳 ----
	_clear_items(b)
	_set_order(b, [["fab", 2]])
	b.orders[1].needs = [{"chain": "lea", "tier": 3, "count": 1}]
	b.cells[31] = L.item("fab", 1)
	b.cells[33] = L.item("fab", 1)
	await _wait(2)
	_idle()
	await _wait(14)
	await _snap("02_hint_pair")
	_check("停手 3 秒提示一对（%s）" % str(m.nh), m.nh.get("kind", "") in ["merge", "crate"] and m.nh.cells.has(31) and m.nh.cells.has(33))
	m._activity()
	await _wait(1)
	m.queue_redraw()
	await _wait(1)
	_check("动作一开始提示消失", m.nh.is_empty())
	# ---- 03 可交付 → 交付键轻跳 ----
	b.cells[31] = L.item("fab", 2)
	b.cells[33] = null
	_idle()
	await _wait(10)
	await _snap("03_hint_deliver")
	_check("可交付时提示交付键（%s）" % str(m.nh.get("kind", "")), m.nh.get("kind", "") == "deliver")
	# ---- 04 需求格：打勾 + 再合 1 次 ----
	_quiet()
	_clear_items(b)
	_set_order(b, [["lea", 2], ["fab", 3]])
	b.cells[32] = L.item("lea", 2)
	b.cells[23] = L.item("fab", 2)
	b.cells[25] = L.item("fab", 2)
	await _wait(4)
	await _snap("04_need_check")
	_check("棋盘上的需求物打勾（check_cells=%s）" % str(m.check_cells), m.check_cells.has(32))
	# ---- 05 点需求图标 → 生成器闪光 + 手指 ----
	var nr: Rect2 = m.need_rects[1]
	m._tap(nr.get_center())
	await _wait(10)
	await _snap("05_need_tap")
	_check("点「毛线团」→ 缝纫篮闪光（gen_flash=%s）" % str(m.gen_flash), m.gen_flash.get("i", -1) == 16)
	m._need_tap({"chain": "spk", "tier": 2})
	_check("没有珠宝盒时说明怎么得到（%s）" % m.toast_text, m.toast_text.contains("精品店"))
	# ---- 06/07 礼盒裂纹与打开（第 0 行第 3 格：2 下）----
	_quiet()
	m.toast_t = 0
	_clear_items(b)
	_set_order(b, [["lea", 4]])
	s.loop.seed = _no_lucky_seed()
	var crate := 3
	_check("第 0 行中间的礼盒要 2 下", L.kind(b.cells[crate]) == "crate" and L.crate_need(crate) == 2)
	b.cells[10] = L.item("fab", 2)
	b.cells[24] = L.item("fab", 2)
	await _wait(2)
	m._commit(L.move(b, 24, 10))
	await _wait(8)
	m.floaters = []
	await _wait(14)
	await _snap("06_crate_crack")
	_check("敲了一下：裂纹 1/2", L.crate_hits(b.cells[crate]) == 1)
	b.cells[24] = L.item("fab", 3)
	await _wait(130)
	_quiet()
	m._commit(L.move(b, 24, 10))
	await _wait(9)
	await _snap("07_crate_open")
	_check("第二下打开", b.cells[crate] == null)
	await _wait(60)
	# ---- 08/09 连击 ----
	_quiet()
	_clear_items(b)
	s.loop.giftAt = 0
	s.loop.combo = 0
	s.loop.seed = _no_lucky_seed()
	var spots := [[22, 29], [26, 33], [36, 37], [43, 44], [45, 46]]
	for k in 3:
		b.cells[spots[k][0]] = L.item("lea", 1)
		b.cells[spots[k][1]] = L.item("lea", 1)
		m._commit(L.move(b, spots[k][0], spots[k][1]))
		await _wait(6)
	await _wait(20)
	m.floaters = []
	await _snap("08_combo")
	_check("连击 ×3（combo=%d）" % s.loop.combo, s.loop.combo == 3)
	for k in range(3, 5):
		b.cells[spots[k][0]] = L.item("lea", 1)
		b.cells[spots[k][1]] = L.item("lea", 1)
		m._commit(L.move(b, spots[k][0], spots[k][1]))
		await _wait(6)
	await _wait(14)
	await _snap("09_combo5")
	_check("连击 ×5 掉小礼（今日 %d 次）" % s.loop.gifts, s.loop.gifts == 1)
	await _wait(100)
	# ---- 10 幸运 ----
	_quiet()
	_clear_items(b)
	s.loop.combo = 0
	s.loop.seed = _lucky_seed()
	b.cells[30] = L.item("fab", 3)
	b.cells[31] = L.item("fab", 3)
	await _wait(2)
	var before := L.count_items(b.cells, "fab", 4)
	m._commit(L.move(b, 30, 31))
	await _wait(32)
	m.floaters = m.floaters.filter(func(f): return f.text.begins_with("幸运"))
	await _snap("10_lucky")
	_check("幸运：多得 1 件 4 级布料（%d → %d）" % [before, L.count_items(b.cells, "fab", 4)], L.count_items(b.cells, "fab", 4) == before + 2)
	await _wait(120)
	# ---- 11 今日进度 / 12 小宝箱 / 13 打开 ----
	_quiet()
	_clear_items(b)
	L.loop_state(s, L.now_ms()).done = 3
	_set_order(b, [["lea", 2]])
	b.cells[32] = L.item("lea", 2)
	await _wait(4)
	await _snap("11_today")
	L.loop_state(s, L.now_ms()).done = 4
	s.polish.intro = true    # 这一单若刚好送来脏鞋，不弹擦鞋介绍（只看宝箱）
	m._deliver(b.orders[0].id)
	_check("第 5 单：宝箱进队列", s.loop.pend == ["small"])
	var waited := 0
	while m.modal != "wish" and waited < 400:
		await _wait(1)
		waited += 1
	_quiet()
	await _wait(30)
	await _snap("12_wish")
	_check("交付特效后弹出今日宝箱（等了 %d 帧）" % waited, m.modal == "wish")
	var coins_before: int = s.coins
	m._action("wish_open", null)
	await _wait(12)
	await _snap("13_wish_open")
	_check("打开小宝箱 +%d 金币（%d → %d）" % [L.WISH_REWARDS.small.coins, coins_before, s.coins], s.coins - coins_before == L.WISH_REWARDS.small.coins and s.loop.pend.is_empty())
	await _wait(90)
	# ---- 14 柔和模式：静态描边 ----
	m._action("fx_mode", "gentle")
	_quiet()
	m.toast_t = 0
	_clear_items(b)
	_set_order(b, [["fab", 3]])
	b.cells[23] = L.item("fab", 2)
	b.cells[38] = L.item("fab", 2)
	_idle()
	await _wait(10)
	await _snap("14_gentle_hint")
	_check("柔和模式也有提示（静态）", not m.nh.is_empty())
	m._action("fx_mode", "full")
	# 存档往返
	m._save()
	var f := FileAccess.open("user://sweetshoe_save.json", FileAccess.READ)
	var back = L.sanitize_save(JSON.parse_string(f.get_as_text()), L.now_ms())
	_check("存档往返：cells 与 loop 一致", JSON.stringify(back.atelier.cells) == JSON.stringify(b.cells) and JSON.stringify(back.loop) == JSON.stringify(s.loop))
	# 字形
	var missing := ""
	for t in ["今日 3/10", "再合 1 次", "连击 ×5", "幸运！多 1 件", "合成敲礼盒", "合成这两个", "点这里获取布艺材料", "今日心愿宝箱", "打开宝箱", "小宝箱", "大宝箱", "连击小礼", "已敲", "重新计数", "精品店翻新满"]:
		for ch in t:
			if not m.font.has_char(ch.unicode_at(0)):
				missing += ch
	_check("字形齐全（缺：%s）" % missing, missing == "")
	print("LOOP_SHOT fails=", fails)
	quit(1 if fails > 0 else 0)

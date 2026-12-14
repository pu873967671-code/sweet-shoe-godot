extends SceneTree
## 冒烟测试：godot --headless --path . -s res://tests/smoke.gd
const L := preload("res://logic.gd")
var m
var frames := 0
var draws := 0

func _initialize():
	if FileAccess.file_exists("user://sweetshoe_save.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://sweetshoe_save.json"))
	m = load("res://main.tscn").instantiate()
	root.add_child(m)
	m.draw.connect(func(): draws += 1)

func _process(_d):
	frames += 1
	if frames == 3:
		_run()
	if frames == 40:
		print("draw calls: ", draws)
		quit()
	return false

func _run():
	var s = m.state
	# 引导五步
	m._activate(16)
	assert(s.mergeGuide == 1, "guide0")
	m._activate(23); m._activate(24)
	assert(s.mergeGuide == 2, "guide1")
	m._activate(30); m._activate(15)
	assert(s.mergeGuide == 3, "guide2")
	m._activate(24); m._activate(15)
	assert(s.mergeGuide == 4, "guide3 %d" % s.mergeGuide)
	m._deliver(0)
	assert(s.mergeGuide == 5 and s.gems == 5, "guide4")
	m._action("guide_finish", null)
	print("guide ok coins=", s.coins, " stars=", s.stars, " orders=", s.atelier.orders)
	# 随机游玩
	seed(7)
	var b = s.atelier
	var delivered := 0
	for step in 4000:
		if step % 40 == 0:
			b.energy = 100
			for c in b.cells:
				if L.kind(c) == "generator": c.charges = 12; c.readyAt = 0
		var r := randi() % 100
		if r < 30:
			var g = []
			for i in L.SIZE:
				if L.kind(b.cells[i]) == "generator": g.append(i)
			m.selected = -1
			m._activate(g.pick_random())
		elif r < 70:
			var h = L.hint(b)
			if h.size() == 2:
				m.selected = -1
				m._activate(h[0]); m._activate(h[1])
		elif r < 80:
			for o in b.orders.duplicate():
				if L.indices(b, o) != null:
					m._deliver(o.id); delivered += 1
				else:
					m._deliver(o.id)
					if not m.help.is_empty() and m.help.relief.get("available", false):
						m._action("relief", o.id)
		elif r < 84:
			m._action("claim_chest", null)
			for i in L.SIZE:
				if L.kind(b.cells[i]) == "chest":
					m.selected = -1; m._activate(i)
		elif r < 87:
			var t = L.boutique_task(s)
			if t != null and s.stars >= t.cost:
				m._action("renovate", t.id)
				m.modal = ""
		elif r < 90:
			m._action("sort", null)
		elif r < 93:
			if b.bubbles.size() > 0:
				s.gems += 10
				m._action("bubble", null); m._action("bubble_buy", b.bubbles[0].id if b.bubbles.size() > 0 else 0)
		elif r < 96:
			var items = []
			for i in L.SIZE:
				if L.is_item(b.cells[i]): items.append(i)
			if items.size() > 0 and randi() % 3 == 0:
				m.selected = items.pick_random(); m._action("sell", null)
			elif items.size() > 0:
				m.selected = items.pick_random(); m._action("storage", null); m._action("storage", null)
		else:
			# 拖动
			var items2 = []
			for i in L.SIZE:
				if L.is_item(b.cells[i]): items2.append(i)
			if items2.size() > 0:
				m._commit(L.move(b, items2.pick_random(), randi() % L.SIZE))
	print("delivered=", delivered, " seq=", b.orderSequence, " boutique=", L.boutique_count(s), " stars=", s.stars, " coins=", s.coins, " gems=", s.gems, " xp=", s.xp, " discovered=", b.discovered.size(), " merges=", b.merges)
	var gens = []
	for c in b.cells:
		if L.kind(c) == "generator": gens.append(c.chain + str(c.level))
	print("generators ", gens, " orders ", b.orders)
	# 存档往返
	m._save()
	var f := FileAccess.open("user://sweetshoe_save.json", FileAccess.READ)
	var back = L.sanitize_save(JSON.parse_string(f.get_as_text()), L.now_ms())
	assert(JSON.stringify(back.atelier.cells) == JSON.stringify(b.cells), "save cells")
	assert(back.atelier.orders.size() == 2 and back.atelier.orders[0].id == b.orders[0].id, "save orders")
	assert(back.coins == s.coins and back.stars == s.stars and back.boutique.completed == s.boutique.completed, "save totals")
	print("save roundtrip ok")
	# 特效开关存档往返（旧存档无此字段时默认完整）
	assert(s.effects == "full", "fx default")
	m._action("fx_mode", "gentle")
	var f2 := FileAccess.open("user://sweetshoe_save.json", FileAccess.READ)
	var raw2 = JSON.parse_string(f2.get_as_text())
	assert(raw2.effects == "gentle", "fx saved")
	m._load()
	assert(m.fx_mode == "gentle" and m.state.effects == "gentle", "fx loaded")
	m._action("fx_mode", "full")
	print("fx setting ok, fx entries=", m.fx.size(), " nodes=", m.fx_nodes)
	# 弹窗都画一遍
	# 订单生成对照数据
	var cases := []
	var bb = L.create(1000)
	for k in 300:
		var ss = L.fresh_save(1000)
		var board = ss.atelier
		for i in L.SIZE:
			var rr = randi() % 10
			if L.kind(board.cells[i]) == "generator": continue
			if rr < 3: board.cells[i] = null
			elif rr < 8: board.cells[i] = L.item(L.CHAINS[randi() % 4], 1 + randi() % 6)
		if randi() % 2: board.cells[0] = L.generator("spk")
		if randi() % 3 == 0: board.cells[1] = L.generator("rib")
		board.energy = randi() % 101
		for c in board.cells:
			if L.kind(c) == "generator": c.charges = randi() % 13; c.draws = randi() % 4; c.level = 1 + randi() % 2
		board.discovered = ["fab1","fab2","fab" + str(1 + randi() % 7),"lea" + str(1 + randi() % 7),"spk" + str(1 + randi()%7)]
		var seq = randi() % 60
		var slot = randi() % 2
		var avoid = [{"chain": "fab", "tier": 2, "count": 1}] if randi() % 2 else null
		cases.append({"board": board.duplicate(true), "seq": seq, "slot": slot, "avoid": avoid, "out": L.make_order(seq, slot, board, avoid), "relief": L.relief(board, L.make_order(seq, slot, board, avoid), 5000), "sup": L.supplied(board, [{"chain":"fab","tier":4,"count":1},{"chain":"lea","tier":3,"count":1}], 5000, board.energy)})
	var cf := FileAccess.open("res://tests/cases.json", FileAccess.WRITE)
	cf.store_string(JSON.stringify(cases))
	cf.close()
	for md in ["book", "boutique", "chapter", "reset", "bubble", "stats"]:
		m.modal = md
		m.queue_redraw()
		await process_frame
		await process_frame
	m.modal = ""
	m.queue_redraw()

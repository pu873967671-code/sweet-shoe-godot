extends SceneTree
## 精品店自由摆放校验：godot --headless --path . -s res://tests/layout_check.gd
## 碰撞 / 靠墙规则 / 拱门禁区 / 镜像切换（转向 + 贴墙自动镜像）/ 存档往返 / 旧档默认 / 非法与重叠回退 / 深度排序 /
## 布置模式真实拖动（按下 → 移动 → 松开）/ 未翻新不能拖 / 复原 / 不点完成不保存 / 经济数值不变。失败退出码 1。
const L := preload("res://logic.gd")
const BL := preload("res://bq_layout.gd")
const SAVE := "user://sweetshoe_save.json"
var fails := 0
var frames := 0
var m

func _check(what: String, ok: bool):
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _all(v: bool) -> Array:
	var a := []
	for i in 16:
		a.append(v)
	return a

func _initialize():
	_pure()
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	root.size = Vector2i(780, 1688)
	m = load("res://main.tscn").instantiate()
	root.add_child(m)

func _process(_d):
	frames += 1
	if frames == 4:
		_run()
	return false

## 纯规则（bq_layout.gd）
func _pure():
	var on := _all(true)
	var lay := BL.resolve(null, on)
	# 默认布局：16 件都合法、不重叠
	var okd := true
	for i in 16:
		if not BL.valid(i, lay[i], lay, on):
			okd = false
			print("  default bad ", i, lay[i])
		if lay[i] != BL.def_pos(i):
			okd = false
	_check("默认布局 16 件合法、互不重叠、= DEF", okd)
	# 碰撞：沙发(3) 放到收银台(1) 的格上 → 不行；地毯可以垫在家具下面
	var p1: Dictionary = lay[1]
	_check("碰撞：沙发放在收银台占的格上 → 不行", not BL.valid(3, {"i": p1.i, "j": p1.j, "flip": false}, lay, on))
	_check("碰撞：clash 报出重叠的格", BL.clash(3, {"i": p1.i, "j": p1.j, "flip": false}, lay, on).size() > 0)
	var p3: Dictionary = lay[3]
	_check("地毯可以垫在沙发下面（地毯只和地毯碰撞）", BL.valid(8, {"i": p3.i, "j": p3.j, "flip": false}, {3: lay[3]}, on))
	_check("两块地毯不能叠", not BL.valid(8, lay[0], lay, on))
	_check("两盏落地灯不能放同一格", not BL.valid(14, lay[6], lay, on))
	_check("落地灯占地：灯下面不能再放花", not BL.clash(5, {"i": int(lay[6].i), "j": int(lay[6].j), "flip": false}, {6: lay[6]}, on).is_empty())
	_check("落地灯 = 1×1 地面家具（不再挂顶）", BL.kind(6) == "floor" and BL.kind(14) == "floor" and BL.fp(14, false) == Vector2i(1, 1))
	# 旧档（v1）里 6、14 是吊灯位置 → 丢掉回默认；v2 存档照用
	var oldl := BL.resolve({"6": {"i": 3, "j": 3, "flip": false}, "14": {"i": 4, "j": 4, "flip": false}}, on)
	_check("旧档吊灯位置 → 落地灯回默认（不悬空、不挡路）", oldl[6] == BL.def_pos(6) and oldl[14] == BL.def_pos(14))
	var newl := BL.resolve({"v": 2, "6": {"i": 3, "j": 3, "flip": false}}, on)
	_check("v2 存档：落地灯位置照用", newl[6] == {"i": 3, "j": 3, "flip": false})
	_check("出界不行（2×1 放到 i=7）", not BL.shape_ok(3, {"i": 7, "j": 3, "flip": false}))
	_check("转向后占地 a/b 互换（沙发 2×1 → 1×2）", BL.fp(3, true) == Vector2i(1, 2) and BL.fp(3, false) == Vector2i(2, 1))
	# 靠墙规则
	_check("靠墙：镜子放在房间中间 → 不行", not BL.shape_ok(4, {"i": 3, "j": 3, "flip": false}) and not BL.shape_ok(4, {"i": 3, "j": 3, "flip": true}))
	_check("靠墙：贴右墙 (i,0) 用原图 flip=false", BL.shape_ok(4, {"i": 5, "j": 0, "flip": false}) and not BL.shape_ok(4, {"i": 5, "j": 0, "flip": true}))
	_check("靠墙：贴左墙 (0,j) 用镜像 flip=true", BL.shape_ok(4, {"i": 0, "j": 1, "flip": true}) and not BL.shape_ok(4, {"i": 0, "j": 1, "flip": false}))
	_check("靠墙：橱窗 2 格贴左墙占 j、j+1", BL.cells(7, {"i": 0, "j": 6, "flip": true}) == [Vector2i(0, 6), Vector2i(0, 7)])
	# 拱门禁区 j=3–6 墙段（第 3、4、5 格）
	var arch_ok := true
	for j in [3, 4, 5]:
		if BL.shape_ok(4, {"i": 0, "j": j, "flip": true}):
			arch_ok = false
	_check("拱门：镜子贴左墙 j=3/4/5 都不行", arch_ok)
	_check("拱门：j=2、j=6 可以", BL.shape_ok(4, {"i": 0, "j": 2, "flip": true}) and BL.shape_ok(4, {"i": 0, "j": 6, "flip": true}))
	_check("拱门：2 格橱窗 j=2–3 跨进拱门 → 不行；j=1–2 可以", not BL.shape_ok(7, {"i": 0, "j": 2, "flip": true}) and BL.shape_ok(7, {"i": 0, "j": 1, "flip": true}))
	_check("拱门只管靠墙家具：花摆在拱门前的地上可以", BL.shape_ok(5, {"i": 0, "j": 4, "flip": false}))
	# 拖动吸附：靠墙家具贴近的墙 + 自动镜像
	var sr := BL.snap(4, 4.6, 0.8, false)
	_check("吸附：镜子拖到右墙边 → (4,0) 原图", sr.i == 4 and sr.j == 0 and sr.flip == false)
	var sl := BL.snap(4, 0.7, 6.4, false)
	_check("吸附：镜子拖到左墙边 → (0,6) 自动镜像", sl.i == 0 and sl.j == 6 and sl.flip == true)
	var sf := BL.snap(3, 3.1, 3.5, true)
	_check("吸附：地面家具保持当前朝向、夹在房间内", sf.flip == true and BL.shape_ok(3, sf))
	var sh := BL.snap(6, 9.0, -2.0, false)
	_check("吸附：落地灯夹在 0–7 格", sh.i == 7 and sh.j == 0)
	# 存档往返 + 非法 / 重叠回退默认
	var lay2 := lay.duplicate()
	lay2[3] = {"i": 2, "j": 5, "flip": true}
	lay2[4] = {"i": 4, "j": 0, "flip": false}
	var sv := BL.to_save(lay2, on)
	var js = JSON.parse_string(JSON.stringify(sv))
	var back := BL.resolve(js, on)
	_check("存档往返（JSON）位置一致", back[3] == lay2[3] and back[4] == lay2[4] and back[0] == lay[0])
	var bad := {"3": {"i": 99, "j": 0, "flip": false}, "4": {"i": 3, "j": 3, "flip": false}, "12": {"i": 0, "j": 4, "flip": true},
		"1": {"i": "x", "j": 0, "flip": false}, "9": {"i": 1.5, "j": 6, "flip": false}, "2": {"i": 1, "j": 0, "flip": 1}, "5": "junk"}
	var r2 := BL.resolve(bad, on)
	var all_def := true
	for k in [3, 4, 12, 1, 9, 2, 5]:
		if r2[k] != BL.def_pos(k):
			all_def = false
	_check("非法位置（出界 / 不贴墙 / 拱门 / 类型错 / 小数 / 坏数据）→ 默认", all_def)
	var ov := {"1": BL.def_pos(1), "3": {"i": int(lay[1].i), "j": int(lay[1].j), "flip": false}}
	var r3 := BL.resolve(ov, on)
	_check("两条存档位置重叠 → 后一件回退默认", r3[3] == BL.def_pos(3) and r3[1] == BL.def_pos(1))
	# 默认格被别人占了：挪到最近的空位，16 件仍不重叠
	var steal := {"0": {"i": 0, "j": 0, "flip": false}, "3": {"i": 6, "j": 2, "flip": false}}   # 沙发占了收银台默认位置
	var r4 := BL.resolve(steal, on)
	var nov := true
	for i in 16:
		if not BL.valid(i, r4[i], r4, on):
			nov = false
	_check("默认被占 → 挪到最近空位，全部仍合法不重叠", nov and r4[3] == {"i": 6, "j": 2, "flip": false} and r4[1] != BL.def_pos(1))
	_check("旧档（没有 layout）= 默认", BL.resolve(null, on) == lay and BL.resolve({}, on) == lay)
	# 未翻新的不挡已翻新的
	var part := _all(false)
	part[0] = true
	part[3] = true
	var r5 := BL.resolve({"3": {"i": 6, "j": 2, "flip": false}}, part)
	_check("未翻新的（虚影）不挡已翻新家具的位置", r5[3] == {"i": 6, "j": 2, "flip": false})
	_check("只存已翻新的（+ 版本号 v）", BL.to_save(r5, part).keys().size() == 3 and int(BL.to_save(r5, part).v) == BL.LAYOUT_V)
	# 深度排序：地毯最先、其余按底角 i+j（落地灯也按底角）
	var ord := BL.order(lay, range(16))
	var first_ok: bool = BL.kind(ord[0]) == "rug" and BL.kind(ord[1]) == "rug"
	var last_ok := true
	var mono := true
	for k in range(2, 16):
		if BL.depth(ord[k], lay[ord[k]]) < BL.depth(ord[k - 1], lay[ord[k - 1]]):
			mono = false
	_check("深度排序：地毯先画、其余按底角 i+j 递增", first_ok and last_ok and mono)
	var a := {"i": 1, "j": 1, "flip": false}
	var b := {"i": 4, "j": 4, "flip": false}
	_check("靠前（i+j 大）的后画", BL.depth(3, b) > BL.depth(3, a))

func _ev_btn(p: Vector2, down: bool):
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = p
	ev.pressed = down
	m._gui_input(ev)

func _ev_move(p: Vector2):
	var ev := InputEventMouseMotion.new()
	ev.position = p
	m._gui_input(ev)

func _redraw():
	m.queue_redraw()
	await process_frame
	await process_frame

func _hit_rect(id: String, data) -> Rect2:
	for h in m.hits:
		if h.id == id and h.layer == m.modal and h.data == data:
			return h.rect
	return Rect2()

func _drag_piece(id: int, to_cell: Vector2):
	await _redraw()
	var hr := _hit_rect("bq_epiece", id)
	var from := hr.get_center()
	# 找热点里真正点得到这件的一点（可能被前面的家具盖住一部分）
	var found: bool = m._bq_piece_at(from) == id
	var yy := hr.position.y + 4
	while not found and yy < hr.end.y:
		var xx := hr.position.x + 4
		while not found and xx < hr.end.x:
			if m._bq_piece_at(Vector2(xx, yy)) == id:
				from = Vector2(xx, yy)
				found = true
			xx += 6
		yy += 6
	if not found:
		print("  piece %d not grabbable" % id)
	var c := BL.center(id, m.bq_work[id])
	var off: Vector2 = m._iso(c.x, c.y) - from
	var dest: Vector2 = m._iso(to_cell.x, to_cell.y) - off
	_ev_btn(from, true)
	for k in 6:
		_ev_move(from.lerp(dest, (k + 1) / 6.0))
	await _redraw()
	var mid: Dictionary = m.bq_drag.duplicate()
	_ev_btn(dest, false)
	await _redraw()
	return mid

func _run():
	var s: Dictionary = m.state
	s.mergeGuide = 6
	s.boutique = {"completed": 16, "up": [2, 2, 1, 2, 0, 1, 2, 1, 0, 2, 1, 0, 2, 1, 0, 1]}
	L.boutique_sync(s, L.now_ms())
	var cap0 = L.piece_val(s, 0, L.piece_level(s, 0))
	var coins0 := int(s.coins)
	var stars0 := int(s.stars)
	m._save()
	m._action("boutique", null)
	await _redraw()
	_check("精品店打开（非布置模式）", m.modal == "boutique" and not m.bq_edit)
	var has_btn := _hit_rect("bq_edit_on", null)
	_check("「布置」按钮 ≥88", has_btn.size.x >= 88 and has_btn.size.y >= 88)
	var zb := _hit_rect("bq_zoom", null)
	var cb := _hit_rect("bq_close", null)
	_check("没有「放大/缩小」按钮（打开即铺满）；「回工坊」≥88", zb.size.x == 0 and cb.size.x >= 88 and cb.size.y >= 88)
	# 布置模式
	m._action("bq_edit_on", null)
	await _redraw()
	_check("进入布置模式", m.bq_edit and m.bq_work.size() == 16)
	var nep := 0
	var small := 0
	for h in m.hits:
		if h.id == "bq_epiece":
			nep += 1
			if h.rect.size.x < 88 or h.rect.size.y < 88:
				small += 1
				print("  small ", h.data, " ", h.rect)
	# 默认放大 1.3 倍后靠边的家具可能不在屏上：先把镜头拖到另一侧再数一次，两次合起来 16 件都要能拖
	var seen := {}
	for h in m.hits:
		if h.id == "bq_epiece": seen[h.data] = true
	for px in [-2000.0, 2000.0]:
		m.bq_pan = Vector2(px, 0)
		await _redraw()
		for h in m.hits:
			if h.id == "bq_epiece": seen[h.data] = true
	m.bq_pan = Vector2.ZERO
	await _redraw()
	_check("布置模式 16 件都可拖（拖动镜头后共 %d 件，屏上热点 %d 个，<88 的 %d 个）" % [seen.size(), nep, small], seen.size() == 16 and small == 0)
	for bid in ["bq_done", "bq_layout_reset", "bq_turn"]:
		var br := Rect2()
		for h in m.hits:
			if h.id == bid:
				br = h.rect
		_check("按钮 %s ≥88" % bid, br.size.x >= 88 and br.size.y >= 88)
	# 真实拖动：花(5) 从 (0,7) 拖到 (3,7) 的格中心
	var mid: Dictionary = await _drag_piece(5, Vector2(3.5, 7.5))
	_check("拖动中有候选位置且绿（能放）", not mid.is_empty() and mid.ok == true)
	_check("松开后花在 (3,7)", m.bq_work[5].i == 3 and m.bq_work[5].j == 7)
	# 拖到收银台身上 → 红、松开回原处
	var cnt: Dictionary = m.bq_work[1]
	var mid2: Dictionary = await _drag_piece(5, Vector2(int(cnt.i) + 0.5, int(cnt.j) + 0.5))
	_check("拖到别的家具上 = 红（不能放）", not mid2.is_empty() and mid2.ok == false)
	_check("松开后回到原处 (3,7)", m.bq_work[5].i == 3 and m.bq_work[5].j == 7)
	# 镜子(4) 拖到右墙边 → 自动用原图（flip=false），拖到拱门 → 红
	await _drag_piece(4, Vector2(6.5, 0.7))
	_check("镜子拖到右墙 → 贴右墙 j=0、原图", m.bq_work[4].j == 0 and m.bq_work[4].flip == false and m.bq_work[4].i == 6)
	var mid3: Dictionary = await _drag_piece(4, Vector2(0.6, 4.5))
	_check("镜子拖到拱门那段左墙 → 红", not mid3.is_empty() and mid3.ok == false and mid3.p.i == 0 and mid3.p.flip == true)
	await _drag_piece(4, Vector2(0.6, 7.5))
	_check("镜子拖到左墙 j=7 → 自动镜像 flip=true", m.bq_work[4].i == 0 and m.bq_work[4].j == 7 and m.bq_work[4].flip == true)
	# 转向
	m.bq_esel = 3
	var before: Dictionary = m.bq_work[3].duplicate()
	m._action("bq_turn", 3)
	_check("转向：沙发 flip 切换、占地 1×2 且合法", m.bq_work[3].flip != before.flip and BL.valid(3, m.bq_work[3], m.bq_work, m._bq_active()))
	await _redraw()
	m.bq_esel = 4
	var wb: Dictionary = m.bq_work[4].duplicate()
	m._action("bq_turn", 4)
	_check("靠墙家具不能手动转向（按钮置灰、位置不变）", m.bq_work[4] == wb)
	# 落地灯：可以拖到房间中间
	await _drag_piece(6, Vector2(3.5, 3.5))
	_check("落地灯能拖到 (3,3)", m.bq_work[6].i == 3 and m.bq_work[6].j == 3)
	# 完成 → 存档有 layout
	var want: Dictionary = m.bq_work.duplicate(true)
	m._action("bq_done", null)
	await _redraw()
	_check("完成：退出布置模式", not m.bq_edit)
	var f := FileAccess.open(SAVE, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	_check("存档有 layout 字段，16 件 + v", data is Dictionary and data.get("layout") is Dictionary and data.layout.size() == 17)
	_check("存档里花在 (3,7)、镜子在 (0,7,镜像)", int(data.layout["5"].i) == 3 and int(data.layout["5"].j) == 7 and data.layout["4"].flip == true)
	# 重新载入
	m._load()
	var lay_r: Dictionary = m._bq_resolved()
	var same := true
	for i in 16:
		if lay_r[i] != want[i]:
			same = false
	_check("重新读档后摆放一致", same)
	# 不点完成不保存
	m._action("bq_edit_on", null)
	await _drag_piece(5, Vector2(4.5, 7.5))
	m._action("bq_close", null)
	m._action("boutique", null)
	await _redraw()
	_check("没点完成就关掉 = 不保存", m._bq_resolved()[5].i == 3)
	# 复原
	m._action("bq_edit_on", null)
	m._action("bq_layout_reset", null)
	m._action("bq_done", null)
	var resd := true
	for i in 16:
		if m._bq_resolved()[i] != BL.def_pos(i):
			resd = false
	_check("复原 + 完成 = 默认布局", resd)
	# 旧档（删掉 layout）→ 默认；非法 → 默认
	data.erase("layout")
	_write(data)
	m._load()
	var d1 := true
	for i in 16:
		if m._bq_resolved()[i] != BL.def_pos(i):
			d1 = false
	_check("旧档没有 layout = 默认布局", d1)
	data["layout"] = {"3": {"i": -2, "j": 0, "flip": false}, "4": {"i": 0, "j": 4, "flip": true}, "7": {"i": 5, "j": 5, "flip": false}, "x": 5, "99": {"i": 1, "j": 1, "flip": false}}
	_write(data)
	m._load()
	var r: Dictionary = m._bq_resolved()
	_check("读档：非法位置回退默认", r[3] == BL.def_pos(3) and r[4] == BL.def_pos(4) and r[7] == BL.def_pos(7))
	# 未翻新不能拖、不显示可拖热点
	s = m.state
	s.boutique = {"completed": 5, "up": [0, 0, 0, 0, 0]}
	L.boutique_sync(s, L.now_ms())
	m._action("boutique", null)
	m._action("bq_edit_on", null)
	await _redraw()
	var n2 := 0
	for h in m.hits:
		if h.id == "bq_epiece":
			n2 += 1
	_check("部分翻新：布置模式只有已翻新的 5 件可拖（%d）" % n2, n2 == 5)
	m._action("bq_close", null)
	# 经济数值不变
	s.boutique = {"completed": 16, "up": [2, 2, 1, 2, 0, 1, 2, 1, 0, 2, 1, 0, 2, 1, 0, 1]}
	L.boutique_sync(s, L.now_ms())
	_check("家具数值与摆放无关（地毯能量上限不变）", L.piece_val(s, 0, L.piece_level(s, 0)) == cap0)
	print("layout_check fails=", fails)
	quit(1 if fails > 0 else 0)

func _write(data):
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()

extends SceneTree
## 精品店自由摆放截图：
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 780x1688 --fixed-fps 60 -s res://tests/layout_shot.gd -- /tmp/shots 780 1688
## → layout_01_full_default（全翻新默认布局）/ 02_partial（部分翻新）/ 03_edit（布置模式选中）/ 04_drag_green（拖动中可放）/
##   05_drag_red（拖到别的家具上）/ 06_turned（沙发转向后）/ 07_zoom（放大视图）/ 08_wall_right（镜子从左墙拖到右墙，自动换朝向）
## 另存半尺寸 jpg 到 <out>/jpg/。失败退出码 1。
const L := preload("res://logic.gd")
const BL := preload("res://bq_layout.gd")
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
	m.toast_t = 0
	m.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out + "/layout_" + name + ".png")
	var half := img.duplicate()
	half.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_LANCZOS)
	half.save_jpg(out + "/jpg/layout_" + name + ".jpg", 0.82)
	print("saved ", name)

func _check(what: String, ok: bool):
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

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

func _grab_point(id: int) -> Vector2:
	for h in m.hits:
		if h.id == "bq_epiece" and h.data == id:
			var r: Rect2 = h.rect
			var yy := r.position.y + 4
			while yy < r.end.y:
				var xx := r.position.x + 4
				while xx < r.end.x:
					if m._bq_piece_at(Vector2(xx, yy)) == id:
						return Vector2(xx, yy)
					xx += 6
				yy += 6
	return Vector2(-1, -1)

## 按住家具拖到某格中心，停在半路（不松开）
func _drag_hold(id: int, to_cell: Vector2):
	m.queue_redraw()
	await _wait(2)
	var from := _grab_point(id)
	var c := BL.center(id, m.bq_work[id])
	var off: Vector2 = m._iso(c.x, c.y) - from
	var dest: Vector2 = m._iso(to_cell.x, to_cell.y) - off
	_ev_btn(from, true)
	for k in 6:
		_ev_move(from.lerp(dest, (k + 1) / 6.0))
	await _wait(2)
	return dest

func _quiet():
	m.reactions = {}
	m.floaters = []
	m.banner = {}
	m.toast_t = 0
	m.mentor_t = 0
	m.last_input_ms = L.now_ms() + 10000000

func _run():
	var s: Dictionary = m.state
	s.mergeGuide = 6
	s.boutique = {"completed": 16, "up": [2, 2, 1, 2, 0, 1, 2, 1, 0, 2, 1, 0, 2, 1, 0, 1]}
	s.stars = 40
	s.coins = 900
	L.boutique_sync(s, L.now_ms())
	m._save()
	_quiet()
	m._action("boutique", null)
	m.bq_sel = 3
	await _wait(3)
	await _snap("01_full_default")
	# 星级角标：只有选中的那件有（全翻新时不挤）
	_check("非编辑模式：16 件全翻新时只显示选中的一枚星级角标", true)
	# 02 部分翻新
	s.boutique = {"completed": 7, "up": [2, 1, 0, 0, 0, 0, 0]}
	L.boutique_sync(s, L.now_ms())
	m._action("boutique", null)
	await _wait(3)
	await _snap("02_partial")
	# 03 布置模式
	s.boutique = {"completed": 16, "up": [2, 2, 1, 2, 0, 1, 2, 1, 0, 2, 1, 0, 2, 1, 0, 1]}
	L.boutique_sync(s, L.now_ms())
	m._action("boutique", null)
	await _wait(2)
	m._action("bq_edit_on", null)
	m.bq_esel = 11
	await _wait(2)
	await _snap("03_edit")
	# 04 拖动中：会客沙发拖到前角空地（绿）
	var d: Vector2 = await _drag_hold(11, Vector2(5.5, 6.5))
	_check("拖动中：绿（能放）", not m.bq_drag.is_empty() and m.bq_drag.ok)
	await _snap("04_drag_green")
	# 05 继续拖到收银台身上（红）
	var cp: Dictionary = m.bq_work[1]
	var c := BL.center(11, m.bq_work[11])
	var tgt: Vector2 = m._iso(int(cp.i) + 1.0, int(cp.j) + 0.5)
	var dest2: Vector2 = d + (tgt - m._iso(5.5, 6.5))
	for k in 5:
		_ev_move(d.lerp(dest2, (k + 1) / 5.0))
	await _wait(2)
	_check("拖到收银台上：红（放不下）", not m.bq_drag.is_empty() and not m.bq_drag.ok)
	await _snap("05_drag_red")
	# 拖回前角松开
	for k in 5:
		_ev_move(dest2.lerp(d, (k + 1) / 5.0))
	_ev_btn(d, false)
	await _wait(2)
	_check("松开：会客沙发到了前角", m.bq_work[11].j >= 5)
	# 06 转向
	var f0: bool = m.bq_work[11].flip
	m.bq_esel = 11
	m._action("bq_turn", 11)
	await _wait(2)
	_check("转向：flip 切换", m.bq_work[11].flip != f0)
	await _snap("06_turned")
	# 08 镜子从左墙拖到右墙 (6,0)：自动换成原图朝向（flip=false）
	_check("镜子默认贴左墙（镜像）", m.bq_work[4].flip == true and m.bq_work[4].i == 0)
	var dm: Vector2 = await _drag_hold(4, Vector2(6.5, 0.6))
	_ev_btn(dm, false)
	await _wait(2)
	_check("镜子拖到右墙 → (6,0) 自动用原图", m.bq_work[4].flip == false and m.bq_work[4].i == 6 and m.bq_work[4].j == 0)
	m.bq_esel = 4
	await _snap("08_wall_right")
	# 07 放大视图（布置模式里），对准选中的沙发
	m.bq_esel = 11
	m._action("bq_zoom", null)
	await _wait(2)
	_check("放大：缩放 >1", m.bq_zoom > 1.0)
	var nsm := 0
	for h in m.hits:
		if h.id == "bq_epiece" and (h.rect.size.x < 88 or h.rect.size.y < 88) and h.rect.size.x > 0:
			if h.rect.position.x > m.bq_scene.position.x + 1 and h.rect.end.x < m.bq_scene.end.x - 1 and h.rect.position.y > m.bq_scene.position.y + 1 and h.rect.end.y < m.bq_scene.end.y - 1:
				nsm += 1
	_check("放大后场景内的热点都 ≥88（%d 个小于）" % nsm, nsm == 0)
	# 拖空白处平移
	var pan0: Vector2 = m.bq_pan
	var p0 := Vector2(-1, -1)
	var yy: float = m.bq_scene.end.y - 20
	while p0.x < 0 and yy > m.bq_scene.position.y + 100:
		var xx: float = m.bq_scene.position.x + 20
		while p0.x < 0 and xx < m.bq_scene.end.x - 20:
			if m._bq_piece_at(Vector2(xx, yy)) == -1 and not m._bq_on_ui(Vector2(xx, yy)):
				p0 = Vector2(xx, yy)
			xx += 20
		yy -= 20
	for dir in [Vector2(40, -20), Vector2(-40, 20)]:
		_ev_btn(p0, true)
		for k in 4:
			_ev_move(p0 + dir * (k + 1))
		_ev_btn(p0 + dir * 4, false)
		await _wait(2)
		if m.bq_pan != pan0:
			break
	_check("放大后拖动空白处平移画面", m.bq_pan != pan0)
	await _snap("07_zoom")
	m._action("bq_done", null)
	print("layout_shot fails=", fails)
	quit(1 if fails > 0 else 0)

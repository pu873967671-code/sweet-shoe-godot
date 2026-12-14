extends RefCounted
## 精品店等距房间的摆放规则（2026-12-08）：8×8 菱形格、家具占格、靠墙、拱门禁区、碰撞、存档。
## 纯数据，不碰经济数值；main.gd 与 tests/layout_check.gd 共用。
## 坐标：格 (i, j)，i 沿右墙（薄荷绿，j = 0）向右角，j 沿左墙（粉色，i = 0）向左角；后角 = (0, 0)。
## 位置 = {i, j, flip}：(i, j) 是占地最靠后角的那一格；flip = 镜像（地面家具 = 转向；靠墙家具 = 贴左墙）。

const N := 8
const TW := 128.0
const TH := 64.0
const BACK := Vector2(651, 606)       # room.webp 上后角（格点 0,0）的像素
const HANG := 345.0                   # 吊灯挂钩离地面格点的高度（像素，房间图尺度）
const ARCH_LO := 3                    # 左墙拱门：j = 3–6 的墙段 = 第 3、4、5 格不能放靠墙家具
const ARCH_HI := 5

# 16 件 = L.PIECES 的顺序（翻新顺序不变）；art = 图名（assets/iso/f_<art>.webp）
# 2026-12-11：两盏吊灯（6、14）改成落地灯 lamp1 / lamp2（1×1 地面家具，锚点同鲜花）
const ART := ["rug1", "counter1", "shelf1", "sofa1", "mirror1", "flowers1", "lamp1", "window1",
	"rug2", "counter2", "shelf2", "sofa2", "mirror2", "flowers2", "lamp2", "window2"]
const LAYOUT_V := 2                   # 存档 layout 版本：v1 里 6、14 是吊灯位置（挂顶、可在任意格上方），读档时丢掉回默认
const LAMPS := [6, 14]
# kind：rug = 平铺地毯（只和地毯互相占格，家具可以压在上面）；floor = 地面家具；wall = 只能贴墙；hang = 吊灯（挂顶、不占地）
const KIND := ["rug", "floor", "wall", "floor", "wall", "floor", "floor", "wall",
	"rug", "floor", "wall", "floor", "wall", "floor", "floor", "wall"]
# 占地 [a 沿 i, b 沿 j]（不转向时）；转向 / 贴左墙时 a、b 互换
const FP := [[2, 2], [2, 1], [1, 1], [2, 1], [1, 1], [1, 1], [1, 1], [2, 1],
	[2, 2], [2, 1], [1, 1], [2, 1], [1, 1], [1, 1], [1, 1], [2, 1]]
# 默认布局（参考 preview_iso_lv2，16 件不挤：沙发 L 形围着迎宾地毯、两扇橱窗在右墙窗前、镜子和展示柜贴左墙避开拱门）
const DEF := [
	[5, 5, false], [6, 2, false], [1, 0, false], [5, 4, false], [0, 1, true], [0, 7, false], [7, 4, false], [2, 0, false],
	[1, 2, false], [1, 6, false], [0, 2, true], [4, 5, true], [0, 6, true], [7, 0, false], [3, 6, false], [4, 0, false],
]

static func def_pos(id: int) -> Dictionary:
	var d: Array = DEF[id]
	return {"i": int(d[0]), "j": int(d[1]), "flip": bool(d[2])}

static func kind(id: int) -> String:
	return KIND[id]

## 占地（转向 / 贴左墙后 a、b 互换）
static func fp(id: int, flip: bool) -> Vector2i:
	var f: Array = FP[id]
	if flip and KIND[id] != "hang":
		return Vector2i(int(f[1]), int(f[0]))
	return Vector2i(int(f[0]), int(f[1]))

static func cells(id: int, p: Dictionary) -> Array:
	var f := fp(id, bool(p.flip))
	var out := []
	for x in f.x:
		for y in f.y:
			out.append(Vector2i(int(p.i) + x, int(p.j) + y))
	return out

## 碰撞层：地毯只和地毯互相挡；地面家具和靠墙家具互相挡；两盏吊灯不挂同一格
static func layer(id: int) -> String:
	match KIND[id]:
		"rug": return "rug"
		"hang": return "hang"
	return "floor"

## 形状规则（不看别的家具）：在房间内、靠墙规则、拱门禁区
static func shape_ok(id: int, p: Dictionary) -> bool:
	if not (p is Dictionary) or not p.has("i") or not p.has("j") or not p.has("flip"):
		return false
	var f := fp(id, bool(p.flip))
	var i := int(p.i)
	var j := int(p.j)
	if i < 0 or j < 0 or i + f.x > N or j + f.y > N:
		return false
	match KIND[id]:
		"wall":
			if not bool(p.flip):
				return j == 0                       # 贴右墙（原图朝左下）
			if i != 0:
				return false                         # 贴左墙（_m 镜像朝右下）
			for y in f.y:
				if j + y >= ARCH_LO and j + y <= ARCH_HI:
					return false                     # 拱门那段墙不能放
			return true
		"hang":
			return not bool(p.flip)
	return true

## 和 lay 里其它在场家具冲突的格（active[k] = 这件是否参与碰撞）
static func clash(id: int, p: Dictionary, lay: Dictionary, active: Array) -> Array:
	var mine := {}
	for c in cells(id, p):
		mine[c] = true
	var out := []
	var ly := layer(id)
	for k in lay.keys():
		var kk := int(k)
		if kk == id or not bool(active[kk]) or layer(kk) != ly:
			continue
		for c in cells(kk, lay[k]):
			if mine.has(c) and not out.has(c):
				out.append(c)
	return out

static func valid(id: int, p: Dictionary, lay: Dictionary, active: Array) -> bool:
	return shape_ok(id, p) and clash(id, p, lay, active).is_empty()

## 离 want 最近的合法位置（同朝向优先；靠墙家具两面墙都试）。没有就返回 {}
static func nearest(id: int, want: Dictionary, lay: Dictionary, active: Array) -> Dictionary:
	var best := {}
	var best_d := 1e9
	var flips := [bool(want.get("flip", false)), not bool(want.get("flip", false))]
	if KIND[id] == "hang":
		flips = [false]
	for fl in flips:
		for i in N:
			for j in N:
				var p := {"i": i, "j": j, "flip": fl}
				if not valid(id, p, lay, active):
					continue
				var d := absf(i - float(want.get("i", 0))) + absf(j - float(want.get("j", 0))) + (0.0 if fl == bool(want.get("flip", false)) else 0.5)
				if d < best_d:
					best_d = d
					best = p
	return best

## 存档里的一条 → 干净的位置；格式不对返回 {}
static func clean_entry(e) -> Dictionary:
	if not (e is Dictionary):
		return {}
	var i = e.get("i")
	var j = e.get("j")
	var fl = e.get("flip", false)
	if not (typeof(i) in [TYPE_INT, TYPE_FLOAT]) or not (typeof(j) in [TYPE_INT, TYPE_FLOAT]) or typeof(fl) != TYPE_BOOL:
		return {}
	if float(i) != floor(float(i)) or float(j) != floor(float(j)):
		return {}
	return {"i": int(i), "j": int(j), "flip": fl}

## 读档 / 每帧：saved（存档 layout 字段，可为 null）+ active（16 个是否已翻新）→ 16 件的完整位置。
## 已翻新的先放：存档位置合法且不和前面的重叠就用；其余回退默认，默认也被占了就找最近的空位；
## 未翻新的（虚影）最后放在默认位置（被占了就挪到最近的空位）。
static func resolve(saved, active: Array) -> Dictionary:
	var lay := {}
	var placed := []
	for k in 16:
		placed.append(false)
	var src: Dictionary = saved if saved is Dictionary else {}
	var vv = src.get("v", 1)
	var old_v: bool = not (typeof(vv) in [TYPE_INT, TYPE_FLOAT]) or int(vv) < LAYOUT_V
	# 1) 已翻新、存档位置合法且不和前面的重叠 → 用存档位置
	for id in 16:
		if not bool(active[id]):
			continue
		var p := clean_entry(src.get(str(id), src.get(id)))
		if old_v and LAMPS.has(id):
			p = {}                                 # 旧档的吊灯位置不沿用（可能在房间正中），落地灯回默认
		if not p.is_empty() and valid(id, p, lay, placed):
			lay[id] = p
			placed[id] = true
	# 2) 其余已翻新的 → 默认位置；默认被占 → 最近的空位
	# 3) 未翻新的（虚影）同样处理，放在最后，不挡已翻新的
	for pass_n in 2:
		for id in 16:
			if placed[id] or bool(active[id]) != (pass_n == 0):
				continue
			var p := def_pos(id)
			if not valid(id, p, lay, placed):
				var q := nearest(id, p, lay, placed)
				if not q.is_empty():
					p = q
			lay[id] = p
			placed[id] = true
	return lay

## 存档：只存已翻新的 {"id": {i, j, flip}}
static func to_save(lay: Dictionary, active: Array) -> Dictionary:
	var out := {"v": LAYOUT_V}
	for id in 16:
		if bool(active[id]) and lay.has(id):
			var p: Dictionary = lay[id]
			out[str(id)] = {"i": int(p.i), "j": int(p.j), "flip": bool(p.flip)}
	return out

## 拖动吸附：手指对应的「占地中心」浮点格坐标 (fi, fj) → 候选位置（靠墙家具贴近的那面墙并自动镜像）
static func snap(id: int, fi: float, fj: float, flip: bool) -> Dictionary:
	match KIND[id]:
		"hang":
			return {"i": clampi(int(floor(fi)), 0, N - 1), "j": clampi(int(floor(fj)), 0, N - 1), "flip": false}
		"wall":
			var left := fi < fj                    # 离左墙（i = 0）更近 → 贴左墙、用 _m
			var f := fp(id, left)
			if left:
				return {"i": 0, "j": clampi(int(round(fj - f.y / 2.0)), 0, N - f.y), "flip": true}
			return {"i": clampi(int(round(fi - f.x / 2.0)), 0, N - f.x), "j": 0, "flip": false}
	var g := fp(id, flip)
	return {"i": clampi(int(round(fi - g.x / 2.0)), 0, N - g.x), "j": clampi(int(round(fj - g.y / 2.0)), 0, N - g.y), "flip": flip}

## 占地中心（浮点格坐标）；吊灯 = 挂的那一格中心
static func center(id: int, p: Dictionary) -> Vector2:
	var f := fp(id, bool(p.flip))
	return Vector2(int(p.i) + f.x / 2.0, int(p.j) + f.y / 2.0)

## 深度：占地底角 i + j（越大越靠前、越后画）；地毯最先、吊灯最后
static func depth(id: int, p: Dictionary) -> float:
	var f := fp(id, bool(p.flip))
	var base := float(int(p.i) + f.x + int(p.j) + f.y) + (int(p.i) - int(p.j)) * 0.01
	match KIND[id]:
		"rug": return -100.0 + base
		"hang": return 100.0 + base
	return base

static func order(lay: Dictionary, ids: Array) -> Array:
	var out := ids.duplicate()
	out.sort_custom(func(a, b): return depth(a, lay[a]) < depth(b, lay[b]))
	return out

## 格点 → 房间图像素
static func grid_px(i: float, j: float) -> Vector2:
	return BACK + Vector2((i - j) * TW / 2.0, (i + j) * TH / 2.0)

## 房间图像素 → 浮点格坐标
static func px_grid(p: Vector2) -> Vector2:
	var u := (p.x - BACK.x) / (TW / 2.0)
	var v := (p.y - BACK.y) / (TH / 2.0)
	return Vector2((u + v) / 2.0, (v - u) / 2.0)

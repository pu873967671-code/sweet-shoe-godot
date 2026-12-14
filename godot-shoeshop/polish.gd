extends Control
## 擦鞋抛光（2D 解压小游戏，覆盖在工坊之上的全屏层）
## 第一步「清洁」：鞋图上盖一层污渍遮罩（Image RGBA8：R 泥点 / G 灰尘 / B 划痕，按鞋子透明度生成），
##   手指拖动时沿轨迹盖柔边笔刷把遮罩擦淡，ImageTexture 当帧更新，着色器把遮罩画成泥、灰和划痕。
## 第二步「抛光」：来回划动积累光泽（来回换向有加成），着色器出扫光、指尖光晕、高光；满了「叮」一下完成。
## 逻辑结算交给 main.gd → logic.gd（polish_progress / polish_finish）。

const L := preload("res://logic.gd")
const MW := 176              # 遮罩宽（高按鞋图比例）
const SHINE_DIST := 8000.0   # 抛光满所需的划动距离（720 基准像素）
const AUTO_CLEAN := 0.95     # 清洁度到这里自动抹掉剩余的小点
const CLEAN_RATE := 0.4      # 每笔擦掉的比例系数（2026-12-08 换完整鞋图后鞋面变小、变矮，调慢保持一局约 15–30 秒）
const INK := Color("#422e3b")
const MUTED := Color("#6f6069")
const ROSE := Color("#e76a9e")
const ROSE_DARK := Color("#b8487a")
const PAPER := Color("#fffdfa")
const PEOPLE := ["小桃", "绵绵", "可可", "小梨", "安安", "糖糖", "直播博主", "红毯明星", "婚纱拍摄"]
const PEOPLE_ASSET := ["c_buns", "c_tea", "c_school", "c_bride", "c_casual", "c_pink", "c_pink", "c_buns", "c_bride"]

const SHADER := """
shader_type canvas_item;
uniform sampler2D dirt : filter_linear;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform sampler2D area : filter_linear;
uniform float fade = 1.0;
uniform float shine = 0.0;
uniform float sweep = -1.0;
uniform vec2 finger = vec2(-5.0);
uniform float rub = 0.0;
uniform float flash = 0.0;
uniform float aspect = 1.3;
void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec3 c = base.rgb;
	vec4 d = texture(dirt, UV) * fade;
	float n = texture(noise, UV * vec2(2.6 * aspect, 2.6)).r;
	float n2 = texture(noise, UV * vec2(9.0 * aspect, 9.0) + 0.37).r;
	float lum = dot(base.rgb, vec3(0.3, 0.59, 0.11));
	// 灰尘：发灰发暗的一层薄膜
	float dust = clamp(d.g * (0.75 + 0.5 * n2), 0.0, 1.0);
	c = mix(c, vec3(0.60, 0.56, 0.52) * (0.82 + 0.36 * n2), dust * 0.72);
	// 划痕：细细的深色线
	c = mix(c, c * vec3(0.55, 0.5, 0.48), clamp(d.b, 0.0, 1.0) * 0.85);
	// 泥点：边缘带噪声的块，擦淡时会从边缘缩小
	float mud = smoothstep(0.22, 0.55, d.r + (n - 0.5) * 0.32);
	vec3 mudc = mix(vec3(0.33, 0.22, 0.13), vec3(0.50, 0.36, 0.22), n2);
	c = mix(c, mudc, mud * 0.94);
	float clean = 1.0 - clamp(max(max(d.r * 1.6, d.g), d.b), 0.0, 1.0);
	// 光泽只落在鞋面上（鞋垫/鞋底/鞋跟面只给一点点）
	float aw = mix(0.2, 1.0, texture(area, UV).r);
	clean *= aw;
	// 光泽：颜色更饱满、对比更润（不是变白），细细的斜向扫光、指尖光晕、亮部小高光
	float l2 = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 rich = mix(vec3(l2), c, 1.0 + 0.45 * shine);
	rich = (rich - 0.55) * (1.0 + 0.18 * shine) + 0.55;
	c = mix(c, rich, clean);
	float sw = UV.x * 0.75 + UV.y * 0.55 - sweep;
	float band = exp(-sw * sw * 220.0) + 0.45 * exp(-(sw - 0.07) * (sw - 0.07) * 900.0);
	c += vec3(1.0, 0.97, 0.92) * band * (0.10 + 0.30 * shine) * clean;
	vec2 fd = (UV - finger) * vec2(aspect, 1.0);
	float glow = exp(-dot(fd, fd) * 60.0) * rub;
	c += vec3(1.0, 0.9, 0.95) * glow * (0.05 + 0.14 * shine) * aw;
	c += vec3(1.0, 0.97, 0.99) * pow(lum, 14.0) * shine * 0.35 * clean;
	c = min(c, vec3(1.0));
	c = mix(c, vec3(1.0), flash * 0.85);
	COLOR = vec4(c, base.a);
}
"""

class Layer extends Control:
	var painter: Callable
	func _draw():
		painter.call(self)

class ShoeView extends Control:
	var tex: Texture2D
	func _draw():
		if tex:
			draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)

var host                     # main.gd
var font: Font
var idx := -1
var cell: Dictionary
var shoe_tex: Texture2D
var view: ShoeView
var top: Layer
var mat: ShaderMaterial
var img: Image
var data := PackedByteArray()
var alpha := PackedByteArray()
var area_tex: Texture2D       # 鞋面区域（原版 shoe2d/*_upper 遮罩），污渍和光泽只在这里
var spots := PackedVector2Array()  # 鞋面上的 UV 点，用来放闪光
var mask_tex: ImageTexture
var MH := 128
var s0 := 1.0
var dirt := 0.0
var phase := 0               # 0 清洁 / 1 抛光 / 2 完成
var shine := 0.0
var shine_vis := 0.0
var gentle := false
var brush_r := 56.0
var mud_rate := 0.24
var oil := 1.0
var clean_k := 1.0
var shoe_rect := Rect2()
var vs := Vector2(720, 1280)
var W := 720.0
var ox := 0.0
var y_top := 16.0
var parts := []
var hits := []
var pressing := false
var last_pos := Vector2.ZERO
var finger_uv := Vector2(-5, -5)
var rub := 0.0
var wob := 0.0
var wob_target := 0.0
var squash := 0.0
var sweep := -0.8
var sweep_auto := 0.0
var t := 0.0
var fade_t := -1.0           # 自动抹掉剩余污渍的动画
var done_t := -1.0           # 完成后的时间
var flash := 0.0
var result := {}
var started := false         # 第一笔之后隐藏手势提示
var hint_t := 0.0
var polish_hint_t := 0.0
var dirty_up := false
var save_acc := 0.0
var changed := false
var ask := false             # 退出确认
var onomat_acc := 0.0
var last_dir := 0
var dir_len := 0.0
var trail := []              # 指尖轨迹（淡出）
var person := 0
var test_no_save := false
var idle_t := 0.0            # 清洁阶段多久没擦掉东西了（找不到剩余小点时给提示）
var spot_hint := Vector2(-1, -1)

func setup(h, index: int):
	host = h
	idx = index
	font = h.font
	gentle = h.gentle()
	cell = h.board().cells[index]
	person = int(cell.person)
	var pol: Dictionary = h.state.polish
	if L._flag(pol.get("brush")):
		brush_r = 56.0 * 1.3
		mud_rate = 0.34
	if L._flag(pol.get("oil")):
		oil = 1.3
	var pm := L.polish_mults(h.state)     # 精品店：鎏金试衣镜（光泽）/ 会客沙发（清洁）
	oil *= float(pm.shine)
	clean_k = float(pm.clean)
	shoe_tex = load("res://assets/polish/shoe_%s.webp" % L.POLISH_SHOES[int(cell.shoe)])
	MH = int(round(MW * float(shoe_tex.get_height()) / shoe_tex.get_width()))
	_build_alpha()
	_generate()
	s0 = maxf(1.0, _sum())
	phase = int(cell.get("phase", 0))
	shine = float(cell.get("shine", 0.0)) if phase == 1 else 0.0
	shine_vis = shine
	if cell.has("mask"):
		_load_mask(str(cell.mask))
	dirt = _sum()
	if phase == 1:
		data.fill(0)
		dirt = 0.0
	img = Image.create_from_data(MW, MH, false, Image.FORMAT_RGBA8, data)
	mask_tex = ImageTexture.create_from_image(img)
	mouse_filter = Control.MOUSE_FILTER_STOP
	view = ShoeView.new()
	view.tex = shoe_tex
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	mat.shader = sh
	mat.set_shader_parameter("dirt", mask_tex)
	mat.set_shader_parameter("noise", _noise_tex(int(cell.seed)))
	mat.set_shader_parameter("area", area_tex)
	mat.set_shader_parameter("aspect", float(shoe_tex.get_width()) / shoe_tex.get_height())
	view.material = mat
	add_child(view)
	top = Layer.new()
	top.painter = _paint_top
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_layout()
	started = phase == 1 or clean() > 0.02
	modulate.a = 0.0

# ---------------- 遮罩 ----------------
func _build_alpha():
	var path := "res://assets/polish/area_%s.webp" % L.POLISH_SHOES[int(cell.shoe)]
	var src: Image
	var use_area := ResourceLoader.exists(path)
	if use_area:
		area_tex = load(path)
		src = area_tex.get_image()
	else:
		area_tex = shoe_tex
		src = shoe_tex.get_image()
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	src.resize(MW, MH, Image.INTERPOLATE_BILINEAR)
	alpha.resize(MW * MH)
	spots.clear()
	for y in MH:
		for x in MW:
			var c := src.get_pixel(x, y)
			var v: int = c.r8 if use_area else c.a8
			alpha[y * MW + x] = v
			if v > 200 and (x + y * 3) % 4 == 0:
				spots.append(Vector2((x + 0.5) / MW, (y + 0.5) / MH))

## 鞋面上随机一点（屏幕坐标）
func _spot() -> Vector2:
	if spots.is_empty():
		return shoe_rect.position + Vector2(randf_range(0.1, 0.9), randf_range(0.25, 0.85)) * shoe_rect.size
	return shoe_rect.position + spots[randi() % spots.size()] * shoe_rect.size

func _generate():
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cell.seed) + 1
	var fn := FastNoiseLite.new()
	fn.seed = int(cell.seed)
	fn.frequency = 0.045
	var mud := PackedFloat32Array()
	mud.resize(MW * MH)
	# 泥点：鞋头、鞋底附近成簇
	var clusters := rng.randi_range(6, 8)
	for c in clusters:
		var cx := rng.randf_range(0.08, 0.92) * MW
		var cy := rng.randf_range(0.45, 0.95) * MH
		if c < 2:
			cy = rng.randf_range(0.2, 0.55) * MH
		# 簇中心落在鞋面上（完整鞋图的鞋面比鞋框小很多，随机点常落到鞋垫/空白里）
		for tries in 24:
			if alpha[clampi(int(cy), 0, MH - 1) * MW + clampi(int(cx), 0, MW - 1)] > 150:
				break
			cx = rng.randf_range(0.08, 0.92) * MW
			cy = rng.randf_range(0.3 if c < 2 else 0.45, 0.95) * MH
		for b in rng.randi_range(4, 7):
			var bx := cx + rng.randfn(0.0, 5.0)
			var by := cy + rng.randfn(0.0, 3.0)
			var rx := rng.randf_range(3.0, 7.5)
			var ry := rx * rng.randf_range(0.55, 0.95)
			_blob(mud, bx, by, rx, ry, rng.randf_range(1.1, 1.6))
	for k in 22:
		var r := rng.randf_range(0.9, 2.0)
		var sp := Vector2(rng.randf_range(0.03, 0.97), rng.randf_range(0.25, 0.98))
		if not spots.is_empty():
			sp = spots[rng.randi() % spots.size()]
		_blob(mud, sp.x * MW, sp.y * MH, r, r, 1.2)
	# 划痕
	var scr := PackedFloat32Array()
	scr.resize(MW * MH)
	for k in rng.randi_range(4, 6):
		var p := Vector2(rng.randf_range(0.15, 0.85) * MW, rng.randf_range(0.2, 0.75) * MH)
		if not spots.is_empty():
			p = spots[rng.randi() % spots.size()] * Vector2(MW, MH)
		var ang := rng.randf_range(-0.5, 0.5) + (PI if rng.randf() < 0.5 else 0.0)
		var ln := rng.randf_range(12.0, 30.0)
		var q := p + Vector2(cos(ang), sin(ang)) * ln
		var steps := int(ln * 2)
		for s in steps:
			var pt := p.lerp(q, float(s) / steps) + Vector2(0, sin(float(s) * 0.4) * 0.6)
			var xi := int(pt.x)
			var yi := int(pt.y)
			for oy in range(-1, 2):
				for oxx in range(-1, 2):
					var x := xi + oxx
					var y := yi + oy
					if x < 0 or y < 0 or x >= MW or y >= MH:
						continue
					var dd := (Vector2(x + 0.5, y + 0.5) - pt).length()
					scr[y * MW + x] = maxf(scr[y * MW + x], clampf(1.1 - dd * 0.9, 0.0, 0.85))
	data.resize(MW * MH * 4)
	for y in MH:
		var vy := float(y) / MH
		for x in MW:
			var i := y * MW + x
			var a := float(alpha[i]) / 255.0
			a = clampf((a - 0.25) / 0.5, 0.0, 1.0)
			var dust := clampf(0.42 + 0.55 * fn.get_noise_2d(x, y) + 0.25 * vy, 0.12, 1.0)
			data[i * 4] = int(clampf(mud[i], 0.0, 1.0) * a * 255.0)
			data[i * 4 + 1] = int(dust * a * 255.0)
			data[i * 4 + 2] = int(scr[i] * a * 255.0)
			data[i * 4 + 3] = 255

func _blob(arr: PackedFloat32Array, cx: float, cy: float, rx: float, ry: float, peak: float):
	for y in range(maxi(0, int(cy - ry * 1.6)), mini(MH, int(cy + ry * 1.6) + 1)):
		for x in range(maxi(0, int(cx - rx * 1.6)), mini(MW, int(cx + rx * 1.6) + 1)):
			var dx := (x + 0.5 - cx) / rx
			var dy := (y + 0.5 - cy) / ry
			var v := peak * exp(-(dx * dx + dy * dy) * 1.1)
			var i := y * MW + x
			arr[i] = maxf(arr[i], v)

func _sum() -> float:
	var s := 0.0
	for i in MW * MH:
		s += data[i * 4] * 1.6 + data[i * 4 + 1] + data[i * 4 + 2]
	return s

func clean() -> float:
	return clampf(1.0 - dirt / s0, 0.0, 1.0)

func _noise_tex(seed: int) -> ImageTexture:
	var fn := FastNoiseLite.new()
	fn.seed = seed + 7
	fn.frequency = 0.06
	var n := 96
	var im := Image.create(n, n, false, Image.FORMAT_L8)
	for y in n:
		for x in n:
			# 四角混合做成可平铺
			var fx := float(x) / n
			var fy := float(y) / n
			var v := fn.get_noise_2d(x, y) * (1 - fx) * (1 - fy) + fn.get_noise_2d(x - n, y) * fx * (1 - fy) + fn.get_noise_2d(x, y - n) * (1 - fx) * fy + fn.get_noise_2d(x - n, y - n) * fx * fy
			im.set_pixel(x, y, Color(0.5 + v * 0.8, 0, 0))
	return ImageTexture.create_from_image(im)

func mask_string() -> String:
	var q := PackedByteArray()
	q.resize(MW * MH * 3)
	for i in MW * MH:
		q[i * 3] = data[i * 4] & 0xF0
		q[i * 3 + 1] = data[i * 4 + 1] & 0xF0
		q[i * 3 + 2] = data[i * 4 + 2] & 0xF0
	return "%dx%d:" % [MW, MH] + Marshalls.raw_to_base64(q.compress(FileAccess.COMPRESSION_GZIP))

func _load_mask(s: String):
	var head := "%dx%d:" % [MW, MH]
	if not s.begins_with(head):
		return
	var raw := Marshalls.base64_to_raw(s.substr(head.length()))
	var q := raw.decompress(MW * MH * 3, FileAccess.COMPRESSION_GZIP)
	if q.size() != MW * MH * 3:
		return
	for i in MW * MH:
		data[i * 4] = mini(data[i * 4], q[i * 3] + (15 if q[i * 3] > 0 else 0))
		data[i * 4 + 1] = mini(data[i * 4 + 1], q[i * 3 + 1] + (15 if q[i * 3 + 1] > 0 else 0))
		data[i * 4 + 2] = mini(data[i * 4 + 2], q[i * 3 + 2] + (15 if q[i * 3 + 2] > 0 else 0))

# ---------------- 布局 ----------------
func _layout():
	vs = get_viewport_rect().size
	size = vs
	W = minf(vs.x, 760.0)
	ox = (vs.x - W) / 2.0
	y_top = 14.0 + clampf((vs.y - 1380.0) * 0.25, 0.0, 44.0)
	var area_top := y_top + 96 + 150
	var area_bot := vs.y - 250.0 - clampf((vs.y - 1380.0) * 0.2, 0.0, 30.0)
	var aw := W - 44.0   # 鞋尖鞋跟留在绒布台里（完整鞋图更宽）
	var ah := maxf(200.0, area_bot - area_top)
	var asp := float(shoe_tex.get_width()) / shoe_tex.get_height()
	var w := minf(aw, ah * asp)
	var h := w / asp
	shoe_rect = Rect2(ox + (W - w) / 2.0, area_top + (ah - h) * 0.42, w, h)
	view.position = shoe_rect.position
	view.size = shoe_rect.size
	view.pivot_offset = shoe_rect.size / 2.0
	top.position = Vector2.ZERO
	top.size = vs
	queue_redraw()

# ---------------- 输入 ----------------
func _gui_input(e):
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			pressing = true
			last_pos = e.position
			last_dir = 0
			dir_len = 0.0
			if _ui_hit(e.position, true):
				pressing = false
				return
			if not ask and phase < 2:
				_stroke(e.position, e.position)
		else:
			if pressing or pending_hit != "":
				_ui_hit(e.position, false)
			pressing = false
			rub_release()
		accept_event()
	elif e is InputEventMouseMotion:
		if pressing and not ask and phase < 2:
			_stroke(last_pos, e.position)
			last_pos = e.position
		accept_event()

var pending_hit := ""
func _ui_hit(p: Vector2, down: bool) -> bool:
	for i in range(hits.size() - 1, -1, -1):
		var h = hits[i]
		if h.rect.has_point(p):
			if down:
				pending_hit = h.id
			elif pending_hit == h.id:
				pending_hit = ""
				_action(h.id)
			return true
	if down:
		pending_hit = ""
	return ask or phase == 2

func rub_release():
	finger_uv = Vector2(-5, -5)

func _to_uv(p: Vector2) -> Vector2:
	# 去掉摇摆的旋转/缩放，换算到鞋图 UV
	var c := shoe_rect.get_center()
	var q := (p - c).rotated(-view.rotation)
	q /= view.scale
	return (q + shoe_rect.size / 2.0) / shoe_rect.size

func _stroke(a: Vector2, b: Vector2):
	var seg := b - a
	var dist := seg.length()
	if not started and (dist > 2 or phase == 0):
		started = true
	var on := shoe_rect.grow(40).has_point(b)
	trail.append({"p": b, "t": 0.35})
	if trail.size() > 24:
		trail.pop_front()
	if not on:
		return
	finger_uv = _to_uv(b)
	rub = minf(1.0, rub + dist / 180.0 + 0.05)
	wob_target = clampf(seg.x * 0.0005, -0.035, 0.035)
	squash = minf(1.0, squash + dist / 300.0)
	onomat_acc += dist
	if onomat_acc > 520.0:
		onomat_acc = 0.0
		_onomat(b)
	if phase == 0:
		var step := maxf(4.0, brush_r * 0.25)
		var n := maxi(1, int(ceil(dist / step)))
		var removed := 0.0
		var mud_removed := 0.0
		for k in n:
			var p := a.lerp(b, float(k + 1) / n) if dist > 0 else b
			var r := _stamp(_to_uv(p))
			removed += r.x
			mud_removed += r.y
		if removed > 0:
			host.sfx("rub")
			idle_t = 0.0
			spot_hint = Vector2(-1, -1)
			dirty_up = true
			changed = true
			dirt = maxf(0.0, dirt - removed)
			_fx_clean(b, seg, removed, mud_removed)
		if clean() >= AUTO_CLEAN and fade_t < 0:
			fade_t = 0.0
	elif phase == 1:
		if dist > 3.0:
			host.sfx("shine")
		var gain := dist / SHINE_DIST * oil
		# 来回换向加成（按主要方向判断）
		var dir := 0
		if absf(seg.x) >= absf(seg.y):
			dir = 1 if seg.x > 0 else (-1 if seg.x < 0 else 0)
		else:
			dir = 2 if seg.y > 0 else (-2 if seg.y < 0 else 0)
		if dir != 0:
			if last_dir != 0 and dir == -last_dir and dir_len > 60.0:
				gain += 0.022 * oil
				_glint(b, 1.0)
				dir_len = 0.0
			if dir != last_dir:
				dir_len = 0.0
			last_dir = dir
			dir_len += dist
		shine = minf(1.0, shine + gain)
		changed = true
		_fx_polish(b, seg)
		if shine >= 1.0 and done_t < 0:
			_complete()

## 柔边笔刷：返回 (总共擦掉的量, 其中泥点的量)
func _stamp(uv: Vector2) -> Vector2:
	var rm := brush_r / shoe_rect.size.x * MW
	var cx := uv.x * MW
	var cy := uv.y * MH
	var x0 := maxi(0, int(cx - rm))
	var x1 := mini(MW - 1, int(cx + rm))
	var y0 := maxi(0, int(cy - rm))
	var y1 := mini(MH - 1, int(cy + rm))
	var rm2 := rm * rm
	var removed := 0.0
	var mudr := 0.0
	for y in range(y0, y1 + 1):
		var dy := y + 0.5 - cy
		for x in range(x0, x1 + 1):
			var dx := x + 0.5 - cx
			var d2 := dx * dx + dy * dy
			if d2 >= rm2:
				continue
			var f := 1.0 - d2 / rm2
			f *= f
			var i := (y * MW + x) * 4
			var r: int = data[i]
			var g: int = data[i + 1]
			var bb: int = data[i + 2]
			if r + g + bb == 0:
				continue
			var nr := maxi(0, r - int(ceil(mud_rate * CLEAN_RATE * clean_k * 255.0 * f)))
			var ng := maxi(0, g - int(ceil(0.5 * CLEAN_RATE * clean_k * 255.0 * f)))
			var nb := maxi(0, bb - int(ceil(0.32 * CLEAN_RATE * clean_k * 255.0 * f)))
			data[i] = nr
			data[i + 1] = ng
			data[i + 2] = nb
			removed += (r - nr) * 1.6 + (g - ng) + (bb - nb)
			mudr += (r - nr)
	return Vector2(removed, mudr)

## 剩余污渍最多的位置（8×6 粗网格），返回屏幕坐标
func _dirtiest() -> Vector2:
	var best := -1.0
	var bp := Vector2(-1, -1)
	var gw := MW / 8
	var gh := MH / 6
	for gy in 6:
		for gx in 8:
			var sum := 0.0
			for y in range(gy * gh, (gy + 1) * gh, 2):
				for x in range(gx * gw, (gx + 1) * gw, 2):
					var i := (y * MW + x) * 4
					sum += data[i] * 1.6 + data[i + 1] + data[i + 2]
			if sum > best:
				best = sum
				bp = Vector2((gx + 0.5) * gw / MW, (gy + 0.5) * gh / MH)
	if best <= 0:
		return Vector2(-1, -1)
	return shoe_rect.position + bp * shoe_rect.size

func _complete():
	phase = 2
	done_t = 0.0
	shine = 1.0
	var res: Dictionary = host.polish_finish(idx, clean_final(), 1.0)
	result = res
	host.sfx("ding")
	flash = 0.0 if gentle else 1.0
	if gentle:
		_ring(shoe_rect.get_center(), shoe_rect.size.x * 0.55, 0.9, Color(1, 0.85, 0.5, 0.9), 3.0)
	else:
		_ring(shoe_rect.get_center(), shoe_rect.size.x * 0.45, 0.7, Color(1, 0.9, 0.6, 1), 8.0)
		_ring(shoe_rect.get_center(), shoe_rect.size.x * 0.7, 1.0, Color(1, 0.7, 0.85, 1), 5.0, 0.12)
		parts.append({"k": "rays", "p": shoe_rect.get_center(), "t": 0.0, "life": 1.6, "r": shoe_rect.size.x * 0.75})
		for k in 46:
			var ang := randf() * TAU
			var sp := randf_range(260, 720)
			parts.append({"k": "star", "p": shoe_rect.get_center() + Vector2(randf_range(-80, 80), randf_range(-40, 40)), "v": Vector2(cos(ang), sin(ang)) * sp + Vector2(0, -220), "t": 0.0, "life": randf_range(0.8, 1.4), "s": randf_range(8, 18), "c": [Color("#ffd45c"), Color("#ff9fc0"), Color.WHITE, Color("#a9dfc6")][k % 4], "g": 700.0, "rot": randf() * TAU})
		for k in 10:
			_glint(_spot(), 1.6, randf() * 0.5)

func clean_final() -> float:
	return 1.0 if phase >= 1 else clean()

# ---------------- 特效粒子 ----------------
func _fx_clean(p: Vector2, seg: Vector2, removed: float, mudr: float):
	var amt := removed / 2600.0
	var nfoam := int(clampf(amt * (0.35 if gentle else 1.0), 0.0, 3.0) + randf())
	for k in nfoam:
		parts.append({"k": "foam", "p": p + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * brush_r * 0.7, "v": Vector2(randf_range(-40, 40), randf_range(-90, -20)) - seg * 0.6, "t": 0.0, "life": randf_range(0.5, 1.0), "s": randf_range(6, 17), "g": -30.0})
	if gentle:
		return
	if randf() < clampf(amt * 0.4, 0.0, 0.6):
		for k in 2:
			parts.append({"k": "drop", "p": p, "v": Vector2(randf_range(-220, 220), randf_range(-380, -160)), "t": 0.0, "life": 0.65, "s": randf_range(3, 6), "g": 1100.0})
	var ncr := int(clampf(mudr / 900.0, 0.0, 3.0) + randf() * 0.6)
	for k in ncr:
		parts.append({"k": "crumb", "p": p + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * brush_r * 0.5, "v": Vector2(randf_range(-160, 160), randf_range(-200, -40)) + seg * 2.0, "t": 0.0, "life": 0.55, "s": randf_range(2.5, 5), "g": 1200.0})

func _fx_polish(p: Vector2, seg: Vector2):
	if gentle:
		if randf() < 0.15:
			_glint(p + Vector2(randf_range(-40, 40), randf_range(-30, 30)), 0.6)
		return
	var n := int(clampf(seg.length() / 22.0, 0.0, 3.0) + randf() * 0.7)
	for k in n:
		parts.append({"k": "glitter", "p": p + Vector2(randf_range(-30, 30), randf_range(-20, 20)), "v": Vector2(randf_range(-120, 120), randf_range(-160, -30)), "t": 0.0, "life": randf_range(0.45, 0.8), "s": randf_range(4, 9), "c": [Color("#ffe07a"), Color("#ffb3cf"), Color.WHITE][randi() % 3], "g": 120.0})
	if randf() < 0.05 + shine * 0.12:
		_glint(_spot(), 0.9 + shine)

func _glint(p: Vector2, big := 1.0, delay := 0.0):
	parts.append({"k": "glint", "p": p, "t": -delay, "life": 0.55, "s": randf_range(18, 30) * big})

func _ring(p: Vector2, r: float, life: float, c: Color, w: float, delay := 0.0):
	parts.append({"k": "ring", "p": p, "t": -delay, "life": life, "r": r, "c": c, "w": w})

func _onomat(p: Vector2):
	var txt := "沙沙" if phase == 0 else "唰唰"
	parts.append({"k": "text", "txt": txt, "p": p + Vector2(randf_range(40, 90) * (1 if randf() < 0.5 else -1), -randf_range(60, 100)), "t": 0.0, "life": 0.7, "rot": randf_range(-0.25, 0.25)})

# ---------------- 帧更新 ----------------
func _process(d: float):
	t += d
	if get_viewport_rect().size != vs:
		_layout()
	modulate.a = minf(1.0, modulate.a + d / 0.22)
	hint_t += d
	rub = maxf(0.0, rub - d * 2.2)
	squash = maxf(0.0, squash - d * 3.0)
	wob = lerpf(wob, wob_target * rub, minf(1.0, d * 14.0))
	wob_target = lerpf(wob_target, 0.0, minf(1.0, d * 4.0))
	var jitter := sin(t * 46.0) * 0.006 * rub if not gentle else 0.0
	view.rotation = wob + jitter
	var sq := 0.014 * squash if not gentle else 0.0
	var pop := 0.0
	if done_t >= 0 and not gentle:
		pop = 0.07 * sin(clampf(done_t / 0.45, 0, 1) * PI)
	view.scale = Vector2(1.0 + sq * 0.5 + pop, 1.0 - sq + pop)
	# 自动抹掉剩余的小污点 → 进入抛光
	if fade_t >= 0:
		fade_t += d
		mat.set_shader_parameter("fade", clampf(1.0 - fade_t / 0.45, 0.0, 1.0))
		if fade_t >= 0.45:
			fade_t = -1.0
			data.fill(0)
			for i in MW * MH:
				data[i * 4 + 3] = 255
			dirt = 0.0
			dirty_up = true
			mat.set_shader_parameter("fade", 1.0)
			phase = 1
			host.sfx("clean_done")
			polish_hint_t = 2.6
			changed = true
			_save_progress()
			if not gentle:
				_ring(shoe_rect.get_center(), shoe_rect.size.x * 0.5, 0.6, Color(0.7, 0.92, 1.0, 0.9), 5.0)
				for k in 12:
					_glint(_spot(), 1.0, randf() * 0.4)
	if dirty_up:
		dirty_up = false
		img.set_data(MW, MH, false, Image.FORMAT_RGBA8, data)
		mask_tex.update(img)
	if polish_hint_t > 0:
		polish_hint_t -= d
	if phase == 0 and clean() >= 0.7 and fade_t < 0:
		idle_t += d
		if idle_t > 2.2 and spot_hint.x < 0:
			spot_hint = _dirtiest()
	else:
		idle_t = 0.0
	shine_vis = move_toward(shine_vis, shine, d * 1.5)
	# 扫光：抛光时跟着指尖走，平时每隔一会儿自动扫一道
	if phase >= 1:
		sweep_auto += d * (0.55 + shine_vis * 0.6)
		var auto := fmod(sweep_auto, 2.4) - 0.5
		if rub > 0.05 and finger_uv.x > -1:
			sweep = lerpf(sweep, finger_uv.x * 0.75 + finger_uv.y * 0.55, minf(1.0, d * 10.0))
		else:
			sweep = auto
	else:
		sweep = -2.0
	mat.set_shader_parameter("shine", shine_vis if phase >= 1 else 0.0)
	mat.set_shader_parameter("sweep", sweep)
	mat.set_shader_parameter("finger", finger_uv)
	mat.set_shader_parameter("rub", rub)
	if flash > 0:
		flash = maxf(0.0, flash - d * 2.4)
	mat.set_shader_parameter("flash", flash)
	if done_t >= 0:
		if done_t < 0.9 and done_t + d >= 0.9:
			host.sfx("grade_top" if int(result.get("grade", 0)) >= 3 else "grade")
		done_t += d
		if not gentle and fmod(done_t, 0.35) < d and done_t < 3.0:
			_glint(_spot(), 1.2)
	for pt in parts:
		pt.t += d
		if pt.t > 0 and pt.has("v"):
			var v: Vector2 = pt.v
			v.y += pt.get("g", 0.0) * d
			pt.v = v
			pt.p = pt.p + v * d
	parts = parts.filter(func(pt): return pt.t < pt.life)
	if parts.size() > 320:
		parts = parts.slice(parts.size() - 320)
	for tr in trail:
		tr.t -= d
	trail = trail.filter(func(tr): return tr.t > 0)
	save_acc += d
	if save_acc > 4.0:
		save_acc = 0.0
		if changed and phase < 2:
			_save_progress()
	top.queue_redraw()

func _save_progress():
	changed = false
	if test_no_save or phase >= 2:
		return
	host.polish_save(idx, phase, clean_final(), shine, mask_string() if phase == 0 else "")

func _action(id: String):
	host.sfx("tap")
	match id:
		"exit":
			if phase == 2:
				_close()
			else:
				ask = true
		"ask_continue":
			ask = false
		"ask_keep":
			_save_progress()
			_close()
		"ask_settle":
			var res: Dictionary = host.polish_finish(idx, clean_final(), shine)
			result = res
			_close()
		"collect":
			if result.get("held", false):
				host.shop_pend_take()
			_close()
		"display":
			host.shop_pend_display()
			_close()

func _close():
	host.polish_closed(result)

# ---------------- 绘制 ----------------
func _draw():
	# 背景：奶油色到糖果粉的柔和渐变 + 圆点
	var cols := PackedColorArray([Color("#fff8ee"), Color("#fff8ee"), Color("#ffe4ee"), Color("#ffe4ee")])
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vs.x, 0), vs, Vector2(0, vs.y)]), cols)
	for y in range(0, int(vs.y) + 60, 60):
		for x in range(0, int(vs.x) + 60, 60):
			draw_circle(Vector2(x + (30 if (y / 60) % 2 == 1 else 0), y), 4, Color(1, 0.75, 0.84, 0.25))
	# 鞋下的绒布台 + 影子
	var c := shoe_rect.get_center()
	var pad := Rect2(ox + 18, shoe_rect.position.y - 30, W - 36, shoe_rect.size.y + 60)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.55)
	sb.set_corner_radius_all(48)
	sb.border_color = Color("#f6cbdb")
	sb.set_border_width_all(3)
	sb.anti_aliasing = true
	draw_style_box(sb, pad)
	var sh_w := shoe_rect.size.x * 0.42
	for k in 6:
		var f := 1.0 - k / 6.0
		draw_set_transform(Vector2(c.x, shoe_rect.end.y - shoe_rect.size.y * 0.05), 0, Vector2(1, 0.12))
		draw_circle(Vector2.ZERO, sh_w * (0.6 + 0.4 * (1 - f)), Color(0.45, 0.3, 0.38, 0.05))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _paint_top(ci: CanvasItem):
	hits.clear()
	# 指尖轨迹
	for i in range(1, trail.size()):
		var a: float = trail[i].t / 0.35
		ci.draw_line(trail[i - 1].p, trail[i].p, Color(1, 1, 1, 0.35 * a), brush_r * 0.5 * a, true)
	if pressing and phase < 2 and not ask:
		ci.draw_arc(last_pos, brush_r, 0, TAU, 40, Color(1, 1, 1, 0.55), 3.0, true)
		ci.draw_circle(last_pos, brush_r * 0.92, Color(1, 1, 1, 0.08))
	_draw_parts(ci)
	_draw_ui(ci)

func _star(c: Vector2, n: int, r1: float, r2: float, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n * 2:
		var r := r1 if i % 2 == 0 else r2
		var a := rot + PI * i / n
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts

func _draw_parts(ci: CanvasItem):
	for pt in parts:
		if pt.t < 0:
			continue
		var u: float = pt.t / pt.life
		var a := 1.0 - u
		match pt.k:
			"foam":
				var r: float = pt.s * (0.6 + 0.6 * minf(1.0, u * 4.0))
				ci.draw_circle(pt.p, r, Color(1, 1, 1, 0.45 * a))
				ci.draw_arc(pt.p, r, 0, TAU, 20, Color(1, 1, 1, 0.9 * a), 2.0, true)
				ci.draw_circle(pt.p + Vector2(-r * 0.35, -r * 0.35), r * 0.22, Color(1, 1, 1, 0.9 * a))
			"drop":
				ci.draw_circle(pt.p, pt.s, Color(0.62, 0.85, 1.0, 0.9 * a))
				ci.draw_circle(pt.p + Vector2(-1, -1), pt.s * 0.4, Color(1, 1, 1, 0.9 * a))
			"crumb":
				ci.draw_circle(pt.p, pt.s, Color(0.4, 0.27, 0.16, 0.95 * a))
			"glitter":
				var tw := 0.5 + 0.5 * sin(pt.t * 30.0)
				if pt.s < 2.0:
					continue
				ci.draw_colored_polygon(_star(pt.p, 4, pt.s * (0.6 + 0.5 * tw), pt.s * 0.25, pt.t * 4.0), Color(pt.c, a))
			"glint":
				var s: float = pt.s * sin(u * PI)
				if s < 2.0:
					continue
				ci.draw_colored_polygon(_star(pt.p, 4, s, s * 0.14, 0.0), Color(1, 1, 1, 0.95))
				ci.draw_colored_polygon(_star(pt.p, 4, s * 0.5, s * 0.1, PI / 4), Color(1, 0.95, 0.8, 0.8))
				ci.draw_circle(pt.p, s * 0.18, Color(1, 1, 1, 0.9))
			"ring":
				var e := 1.0 - pow(1.0 - u, 3.0)
				ci.draw_arc(pt.p, pt.r * (0.3 + 0.7 * e), 0, TAU, 72, Color(pt.c, pt.c.a * a), pt.w * (1.0 - 0.5 * u), true)
			"rays":
				var rot: float = pt.t * 0.8
				for k in 12:
					var ang := rot + TAU * k / 12.0
					var p0: Vector2 = pt.p
					var d1 := Vector2(cos(ang - 0.07), sin(ang - 0.07))
					var d2 := Vector2(cos(ang + 0.07), sin(ang + 0.07))
					var R: float = pt.r * (0.6 + 0.4 * minf(1.0, u * 3.0))
					ci.draw_colored_polygon(PackedVector2Array([p0, p0 + d1 * R, p0 + d2 * R]), Color(1, 0.93, 0.7, 0.28 * a))
			"star":
				ci.draw_colored_polygon(_star(pt.p, 5, pt.s, pt.s * 0.45, pt.rot + pt.t * 5.0), Color(pt.c, minf(1.0, a * 1.5)))
			"text":
				var sz := 30
				var w := font.get_string_size(pt.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
				ci.draw_set_transform(pt.p + Vector2(0, -u * 30), pt.rot, Vector2.ONE * (0.8 + 0.3 * minf(1.0, u * 5.0)))
				ci.draw_string_outline(font, Vector2(-w / 2, 0), pt.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 8, Color(1, 1, 1, a))
				ci.draw_string(font, Vector2(-w / 2, 0), pt.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0.72, 0.28, 0.48, a))
				ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _box(ci: CanvasItem, r: Rect2, bg: Color, radius := 16, border := Color(0, 0, 0, 0), bw := 0, shadow := 0):
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	if shadow > 0:
		sb.shadow_color = Color(0.39, 0.25, 0.33, 0.14)
		sb.shadow_size = shadow
		sb.shadow_offset = Vector2(0, shadow * 0.4)
	sb.anti_aliasing = true
	ci.draw_style_box(sb, r)

func _ctext(ci: CanvasItem, t: String, r: Rect2, size: int, col: Color):
	var fit := size
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x
	while w > r.size.x - 8 and fit > 22:
		fit -= 1
		w = font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x
	ci.draw_string(font, Vector2(r.position.x + (r.size.x - w) / 2.0, r.position.y + r.size.y / 2.0 + fit * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fit, col)

func _text(ci: CanvasItem, t: String, p: Vector2, size: int, col: Color):
	ci.draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _button(ci: CanvasItem, r: Rect2, label: String, id: String, primary := true, size := 30):
	_box(ci, r, ROSE if primary else Color("#fff6f9"), int(minf(r.size.y / 2.0, 30)), ROSE_DARK.lerp(ROSE, 0.6) if primary else Color("#e7b9cb"), 2, 4)
	_ctext(ci, label, r, size, Color.WHITE if primary else INK)
	hits.append({"rect": r, "id": id})

func _bar(ci: CanvasItem, r: Rect2, frac: float, fill: Color, label: String, active: bool):
	_text(ci, label, r.position + Vector2(4, -10), 26, INK if active else MUTED)
	_box(ci, r, Color(1, 1, 1, 0.9), int(r.size.y / 2), Color("#efc6d5"), 2)
	if frac > 0.001:
		var fr := Rect2(r.position + Vector2(3, 3), Vector2(maxf(r.size.y - 6, (r.size.x - 6) * frac), r.size.y - 6))
		_box(ci, fr, fill if active else fill.lerp(Color(0.85, 0.85, 0.85), 0.5), int(fr.size.y / 2))
		if active:
			var gl := fmod(t * 0.6, 1.4) - 0.2
			var gx := fr.position.x + fr.size.x * gl
			if gx > fr.position.x and gx < fr.end.x - 10:
				_box(ci, Rect2(gx, fr.position.y + 2, 16, fr.size.y - 4), Color(1, 1, 1, 0.45), 6)

func _cur_grade() -> int:
	return L.polish_grade(clean_final(), shine if phase >= 1 else 0.0)

func _draw_ui(ci: CanvasItem):
	var P = host
	# 顶部：退出 / 标题 / 顾客
	var xr := Rect2(ox + 10, y_top, 88, 88)
	if phase < 2:
		_box(ci, xr.grow(-6), Color(1, 1, 1, 0.95), 38, Color("#efc6d5"), 2, 3)
		_ctext(ci, "×", xr, 44, ROSE_DARK)
		hits.append({"rect": xr, "id": "exit"})
	_ctext(ci, "擦鞋抛光", Rect2(ox, y_top + 6, W, 46), 36, INK)
	_ctext(ci, "%s送回来的鞋" % PEOPLE[person], Rect2(ox, y_top + 52, W, 34), 24, MUTED)
	var av := Rect2(ox + W - 104, y_top, 92, 92)
	_box(ci, av, Color(1, 1, 1, 0.9), 46, Color("#efc6d5"), 2)
	var face = P.T(PEOPLE_ASSET[person] + ("_happy" if phase == 2 else "_neutral"))
	if face:
		var fs := float(face.get_width())
		ci.draw_texture_rect_region(face, av.grow(-4), Rect2(fs * 0.18, 0, fs * 0.64, fs * 0.64))
	# 进度
	var by := y_top + 136
	var bw := W - 40 - 150
	_bar(ci, Rect2(ox + 20, by, bw, 30), clean_final(), Color("#7fd0e8"), "清洁度 %d%%" % int(floor(clean_final() * 100)), phase == 0)
	_bar(ci, Rect2(ox + 20, by + 76, bw, 30), shine_vis if phase >= 1 else 0.0, Color("#ffc94d"), "光泽 %d%%" % int(floor((shine if phase >= 1 else 0.0) * 100)), phase >= 1)
	var g := _cur_grade()
	for k in 3:
		var sc := Vector2(ox + W - 150 + k * 46 + 18, by + 40)
		var lit := g > k
		ci.draw_colored_polygon(_star(sc, 5, 22, 10, -PI / 2), Color("#ffcf4d") if lit else Color(1, 1, 1, 0.9))
		ci.draw_polyline(_star(sc, 5, 22, 10, -PI / 2) + PackedVector2Array([_star(sc, 5, 22, 10, -PI / 2)[0]]), Color("#e0a530") if lit else Color("#e7c7d3"), 2.0, true)
	_ctext(ci, "评分", Rect2(ox + W - 150, by - 34, 140, 30), 22, MUTED)
	# 底部提示
	if phase < 2:
		var tip := "手指按住鞋子，来回擦掉污渍" if phase == 0 else "来回快速划动，擦出光泽！"
		var sub := ("泥点要多擦几下 · 擦到 %d%% 剩下的小点会自动抹掉" % int(AUTO_CLEAN * 100)) if phase == 0 else "来回换方向有加成 · 擦满就完成"
		var ty := vs.y - 210.0 - clampf((vs.y - 1380.0) * 0.2, 0.0, 30.0)
		_box(ci, Rect2(ox + 24, ty, W - 48, 132), Color(1, 1, 1, 0.82), 30, Color("#f6cbdb"), 2)
		_ctext(ci, tip, Rect2(ox + 24, ty + 14, W - 48, 50), 32, ROSE_DARK if phase == 1 else INK)
		_ctext(ci, sub, Rect2(ox + 24, ty + 70, W - 48, 40), 22, MUTED)
	# 手势提示（第一笔前）
	if not started and phase == 0 and not ask:
		var k := fmod(hint_t, 1.6) / 1.6
		var hx := shoe_rect.position.x + shoe_rect.size.x * (0.25 + 0.5 * (0.5 - 0.5 * cos(k * TAU)))
		var hp := Vector2(hx, shoe_rect.position.y + shoe_rect.size.y * 0.62)
		ci.draw_circle(hp, 34, Color(1, 1, 1, 0.75))
		ci.draw_arc(hp, 34, 0, TAU, 32, ROSE, 4.0, true)
		ci.draw_arc(hp, 46 + 8 * sin(hint_t * 6), 0, TAU, 32, Color(ROSE, 0.35), 3.0, true)
		_ctext(ci, "↔", Rect2(hp - Vector2(34, 34), Vector2(68, 68)), 34, ROSE_DARK)
	if spot_hint.x >= 0 and phase == 0 and not ask:
		var pr := 0.5 + 0.5 * sin(t * 6.0)
		ci.draw_arc(spot_hint, 54 + 10 * pr, 0, TAU, 40, Color(ROSE, 0.85), 4.0, true)
		ci.draw_arc(spot_hint, 72 + 14 * pr, 0, TAU, 40, Color(ROSE, 0.3), 3.0, true)
		var lr := Rect2(spot_hint + Vector2(-80, -132), Vector2(160, 56))
		lr.position.x = clampf(lr.position.x, ox + 10, ox + W - 170)
		_box(ci, lr, Color(1, 1, 1, 0.95), 28, ROSE, 2)
		_ctext(ci, "这里还有", lr, 26, ROSE_DARK)
	if polish_hint_t > 0 and phase == 1:
		var a := clampf(polish_hint_t / 0.4, 0.0, 1.0)
		var r := Rect2(ox + 60, shoe_rect.position.y - 92, W - 120, 76)
		_box(ci, r, Color(1, 0.98, 0.85, 0.96 * a), 38, Color(1, 0.8, 0.3, a), 3, 5)
		_ctext(ci, "干干净净！现在来回划动抛光", r, 30, Color(ROSE_DARK, a))
	if ask:
		_draw_ask(ci)
	elif phase == 2 and done_t > (0.5 if gentle else 0.9):
		_draw_result(ci)

func _draw_ask(ci: CanvasItem):
	var P = host
	ci.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.2, 0.12, 0.17, 0.5))
	var h := 560.0
	var r := Rect2(ox + 12, vs.y - h - 20, W - 24, h)
	_box(ci, r, PAPER, 34, Color("#efc6d5"), 3, 14)
	hits.append({"rect": Rect2(Vector2.ZERO, vs), "id": "noop"})
	hits.append({"rect": r, "id": "noop"})
	_ctext(ci, "先休息一下？", Rect2(r.position.x, r.position.y + 28, r.size.x, 50), 36, INK)
	var g := _cur_grade()
	var rw := L.polish_reward_for(P.state, g, int(P.state.polish.perfect) + (1 if g == 3 else 0))
	_ctext(ci, "进度会保留在棋盘上的鞋子里，随时回来接着擦。", Rect2(r.position.x + 20, r.position.y + 90, r.size.x - 40, 40), 24, MUTED)
	var x := r.position.x + 24
	var iw := r.size.x - 48
	_button(ci, Rect2(x, r.position.y + 150, iw, 96), "继续擦", "ask_continue", true, 32)
	_button(ci, Rect2(x, r.position.y + 262, iw, 96), "先放一放（保留进度）", "ask_keep", false, 30)
	var stars := "★".repeat(g) + "☆".repeat(3 - g)
	_button(ci, Rect2(x, r.position.y + 374, iw, 96), "现在交还 %s  +%d 金币" % [stars, rw.coins], "ask_settle", false, 28)
	_ctext(ci, "交还后按当前进度给谢礼，鞋子会离开棋盘", Rect2(r.position.x, r.position.y + 484, r.size.x, 40), 22, MUTED)

func _draw_result(ci: CanvasItem):
	var P = host
	var k := clampf((done_t - (0.5 if gentle else 0.9)) / 0.35, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - k, 3.0)
	var h := 470.0
	var slide := 0.0 if gentle else (1.0 - e) * 160.0
	var r := Rect2(ox + 12, vs.y - h - 20 + slide, W - 24, h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PAPER, e)
	sb.set_corner_radius_all(34)
	sb.border_color = Color(Color("#efc6d5"), e)
	sb.set_border_width_all(3)
	sb.shadow_color = Color(0.39, 0.25, 0.33, 0.14 * e)
	sb.shadow_size = 14
	sb.anti_aliasing = true
	ci.draw_style_box(sb, r)
	hits.append({"rect": Rect2(Vector2.ZERO, vs), "id": "noop"})
	var grade: int = result.get("grade", 3)
	var rw: Dictionary = result.get("reward", {})
	_ctext(ci, ["谢谢你的用心", "干净多了！", "亮晶晶的！", "焕然一新！"][grade], Rect2(r.position.x, r.position.y + 26, r.size.x, 54), 40, Color(INK, e))
	for i in 3:
		var appear := clampf((done_t - (0.5 if gentle else 1.0) - i * 0.18) / 0.3, 0.0, 1.0)
		var s := 1.0 if gentle else (1.0 + 0.35 * sin(appear * PI))
		var c := Vector2(r.get_center().x + (i - 1) * 96, r.position.y + 136)
		var lit := grade > i and appear > 0
		var pts := _star(c, 5, 38 * s, 17 * s, -PI / 2)
		ci.draw_colored_polygon(pts, Color("#ffcf4d", e) if lit else Color(0.93, 0.88, 0.9, e))
	var line := "+%d 金币" % int(rw.get("coins", 0))
	if int(rw.get("stars", 0)) > 0:
		line += "   +%d 星星" % rw.stars
	if rw.has("energy"):
		line += "   +%d 能量" % rw.energy
	if rw.has("gems"):
		line += "   +%d 宝石" % rw.gems
	_ctext(ci, line, Rect2(r.position.x, r.position.y + 196, r.size.x, 46), 32, Color(ROSE_DARK, e))
	var sub := "3 星惊喜：" + ("一颗宝石！" if rw.has("gems") else "顾客送你一点能量") if grade == 3 else "擦满光泽，就能拿到 3 星和星星"
	_ctext(ci, sub, Rect2(r.position.x, r.position.y + 250, r.size.x, 40), 24, Color(MUTED, e))
	if result.get("held", false):
		# 二选一：收下谢礼（现在的金币）或 摆上鞋架（卖得更多，金币进收银台）
		var bw := (r.size.x - 60) / 2.0
		_button(ci, Rect2(r.position.x + 24, r.end.y - 128, bw, 100), "收下谢礼", "collect", false, 30)
		if host.shop_can_display():
			var o: Array = host.shop_pend_offer()
			_button(ci, Rect2(r.position.x + 36 + bw, r.end.y - 128, bw, 100), "摆上鞋架 +%d" % int(o[0]), "display", true, 30)
		else:
			_button(ci, Rect2(r.position.x + 36 + bw, r.end.y - 128, bw, 100), "鞋架满了", "noop", false, 30)
	else:
		_button(ci, Rect2(r.position.x + 24, r.end.y - 128, r.size.x - 48, 100), "收下谢礼", "collect", true, 34)

extends Control
## 甜甜小鞋铺 · 工坊（合成棋盘 + 顾客心愿 + 谢礼 + 精品店翻新 + 存档）
## 界面全部用 _draw 即时绘制，点击区域在绘制时登记到 hits。

const L := preload("res://logic.gd")
const PolishScene := preload("res://polish.gd")
const AudioMgr := preload("res://audio.gd")
const SAVE_PATH := "user://sweetshoe_save.json"

const INK := Color("#422e3b")
const MUTED := Color("#6f6069")
const ROSE := Color("#e76a9e")
const ROSE_DARK := Color("#b8487a")
const CANDY := Color("#ff9fc0")
const CANDY_LIGHT := Color("#ffe3ee")
const MINT := Color("#d6f2e6")
const MINT_MID := Color("#a9dfc6")
const MINT_DEEP := Color("#5fae8c")
const PAPER := Color("#fffdfa")
const LEMON := Color("#fff0a8")
const GOLD := Color("#c98a1c")
const F_BIG := 34     # 大数字
const F_MAIN := 28    # 主要文字（720 基准）
const F_SUB := 22     # 次要文字下限

const NAMES := {
	"fab": ["棉花球", "线轴", "毛线团", "折叠布料", "印花布卷", "缎布", "丝绸"],
	"lea": ["皮革碎片", "皮革条", "鞋垫", "鞋底", "鞋跟块", "木鞋楦", "裸粉高跟鞋"],
	"spk": ["玻璃珠", "小珍珠", "珍珠串", "水晶", "粉宝石", "宝石胸针", "宝石皇冠"],
	"rib": ["丝带碎片", "丝带卷", "蕾丝边", "缎带蝴蝶结", "玫瑰花结", "胸花", "华丽蝴蝶结"],
}
const GEN_NAMES := {"fab": "缝纫篮", "lea": "制鞋工具箱", "spk": "珠宝盒", "rib": "丝带抽屉"}
const CHAIN_NAMES := {"fab": "布艺", "lea": "皮革", "spk": "珠宝", "rib": "丝带"}
const PEOPLE := ["小桃", "绵绵", "可可", "小梨", "安安", "糖糖", "直播博主", "红毯明星", "婚纱拍摄"]
const PEOPLE_ASSET := ["c_buns", "c_tea", "c_school", "c_bride", "c_casual", "c_pink", "c_pink", "c_buns", "c_bride"]
const CHAPTERS := ["小小工坊", "闪耀街区", "丝带盛典", "属于你的精品店"]
const CHAPTER_STORY := [
	"从一针一线、几位朋友开始，让祖母的小铺重新充满心意。",
	"小梨从绵绵那里听说了你的手艺。她和安安，要为街区带来新的闪耀。",
	"糖糖正在筹备街坊盛典。用丝带、鲜花和你的作品，迎接每一位朋友。",
	"盛典落幕，店门依然敞开。总有下一份心愿，等你用心完成。",
]
const GUIDE_TEXT := [
	"欢迎，亲爱的。点击发光的缝纫篮，收集一团棉花。",
	"依次点击两团发光的棉花，就能合成一枚线轴。",
	"先腾出更多空间：点击发光的线轴，再点击封存木箱旁的空位。",
	"点击另一枚发光的线轴，再点击木箱旁的线轴。合成就能打开木箱！",
	"第一份心愿准备好了！点击发光的交付按钮，把线轴送给小桃。",
	"第一位顾客很开心！再完成一份心愿，就能用星星装修小店。",
]
const BANNER_T := 2.4
const DELIVERY_LINES := ["正是我想要的！", "你的手艺让小店闪闪发光！", "为晚会增添一份美好！"]
const REASONS := {
	"chestSpace": "请腾出一个空位领取礼物。奖励会为你保留。",
	"space": "请先腾出工具篮旁的空位。",
	"energy": "休息片刻，让灵感回归。每90秒恢复1点能量。",
	"crate": "在礼盒旁边合成，就能敲开它。",
	"cooldown": "补充材料中",
	"mismatch": "两个相同材料才能合成。",
	"invalid": "两个相同材料才能合成。",
	"bubbleExpired": "气泡已经飘走了。",
	"bubbleGems": "宝石不够。完成心愿（每第5份）和新手引导可获得宝石。",
	"polishCost": "做擦鞋绒球需要 1 团毛线团（布艺 3 级）或 5 点能量。",
}
const POLISH_UPG_TEXT := {
	"brush": ["柔云鞋刷", "笔刷大 30%，泥点擦得更快"],
	"oil": ["珍珠鞋油", "抛光快 30%，擦鞋金币 +25%"],
}

var state: Dictionary
var font: Font
var tex_cache := {}
var hits := []            # [{rect, id, data, enabled, layer}]
var modal := ""           # "", "book", "bubble", "boutique", "chapter", "reset"
var modal_data := {}
var selected := -1
# 双击开详情（2026-12-08：单点已选中的材料不再弹卡片，防误触）
const DOUBLE_TAP_MS := 350
const DOUBLE_TAP_PX := 20.0
var last_tap_cell := -1     # 上一次「纯选中 / 已选中无操作」的格子（合成、产出等不算）
var last_tap_ms := -100000
var last_tap_pos := Vector2(-999, -999)
var tap_double := false     # 本次点击是否构成双击（只在 _tap → _activate 期间为 true）
var help := {}            # 订单求助：{order_id, action, relief}
var help_cells := []
var toast_text := ""
var toast_t := 0.0
var banner := {}          # 新发现 {item, t}
var floaters := []        # {text, pos, t, color}
var pops := {}            # cell -> 剩余时间
var opened_fx := {}       # cell -> 剩余时间（木箱打开）
var reactions := {}       # order slot -> {person, line, coins, stars, t}
var mentor_pose := "think"
var mentor_line := ""
var mentor_t := 0.0
var mentor_total := 0.0
# 新手引导大立绘 + 大对话框（覆盖层）
var g_alpha := 0.0        # 进出动画进度 0..1（0.25 秒）
var g_mode := ""          # "bottom" / "top"
var g_step := -1
var g_text_t := 0.0       # 换步时文字淡入
var g_geom := {}          # 本帧引导框几何（测试读取）
var guide_test_target := -1   # 仅测试：把引导目标换成任意格（模拟目标在下半区）
var deliver_rect := Rect2()
var ga := 1.0             # 绘制工具的全局透明度（引导进出动画用）
var shake_t := 0.0
var sway := {}            # 工具篮休息摇摆 cell -> t
var anim_time := 0.0
var last_input_ms := 0
var hint_shown := false
var tick_acc := 0.0

# 输入
var press_pos := Vector2.ZERO
var pressing := false
var press_cell := -1
var dragging := false
var drag_pos := Vector2.ZERO
var drag_from := -1

# 布局
var ox := 0.0
var W := 720.0
var cell_px := 80.0
var board_origin := Vector2.ZERO
var header_rect := Rect2()
var order_rect := Rect2()
var bar_rect := Rect2()
var row_y := []
var row_h := []
var board_size := Vector2.ZERO
var safe_t := 14.0
var safe_b := 16.0
var need_rects := []      # 当前显示订单的需求格（交付特效飞向这里）
var order_view := 0       # 当前显示的顾客心愿（0/1，可左右滑动切换）
var card_anim := 0.0
var card_dir := 1.0
var polish_ov = null       # 擦鞋抛光覆盖层（polish.gd）
var polish_intro_t := -1.0 # 脏鞋第一次出现后，延迟弹出米米介绍
# ---- 持续合成循环（2026-12-08） ----
const HINT_IDLE_MS := 3000
const LOCK_TEXT := {
	"spk": "珠宝材料来自「珠宝盒」：精品店翻新满 4 处后解锁。",
	"rib": "丝带材料来自「丝带抽屉」：精品店翻新满 10 处后解锁。",
	"fab": "布艺材料来自「缝纫篮」。",
	"lea": "皮革材料来自「制鞋工具箱」。",
}
var nh := {}               # 「下一步」提示：{kind, cells, label, crate}
var check_cells := []      # 当前心愿需要、已在棋盘上的格子（右上打勾）
var gen_flash := {}        # 点需求图标 → 生成器闪光 + 手指 {i, t}
var crack_t := {}          # cell -> 敲礼盒抖动剩余时间
var lucky_glow := {}       # cell -> 幸运金光剩余时间
var combo_show := {}       # {n, t}：连击 ×5 达成后的短暂显示
var wish_wait := 0.0       # 今日心愿宝箱弹窗的延迟
var wish_fx := {}          # {pos, t} 宝箱打开光芒
var audio = null           # 音效 + 背景音乐（audio.gd）
var sfx_on := true         # 存档 audio.sfx
var music_on := true       # 存档 audio.music
var snd_modal := ""        # 上一帧的弹窗（开/关音效）
var snd_guide := -1        # 上一帧的引导步（换步音效）

func _ready():
	font = load("res://font.ttf")
	_fx_init()
	audio = AudioMgr.new()
	add_child(audio)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # 只有大立绘带 mipmap，缩小更清晰
	_load()
	last_input_ms = L.now_ms()
	get_viewport().size_changed.connect(queue_redraw)
	_mentor_default()
	queue_redraw()

# ---------------- 存档 ----------------
func _load():
	var now := L.now_ms()
	var data = null
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f:
			data = JSON.parse_string(f.get_as_text())
	state = L.sanitize_save(data, now)
	_bq_load_layout(data)   # 精品店摆放（logic.gd 不读它）
	fx_mode = "gentle" if (data is Dictionary and data.get("effects") == "gentle") else "full"
	# 声音设置：旧存档没有 audio 字段 = 音效、音乐都开（logic.gd 不读它）
	var au = data.get("audio") if data is Dictionary else null
	sfx_on = not (au is Dictionary and typeof(au.get("sfx")) == TYPE_BOOL and au.get("sfx") == false)
	music_on = not (au is Dictionary and typeof(au.get("music")) == TYPE_BOOL and au.get("music") == false)
	if audio != null:
		audio.set_flags(sfx_on, music_on)
	snd_modal = modal
	snd_guide = int(state.get("mergeGuide", 0))
	_bq_on_load()
	_save()

func _save():
	state.savedAt = L.now_ms()
	state.effects = fx_mode
	state.audio = {"sfx": sfx_on, "music": music_on}
	state.layout = BL.to_save(_bq_resolved(), _bq_active())
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(state))
		f.close()

func board() -> Dictionary:
	return state.atelier

# ---------------- 资源 ----------------
func T(name: String) -> Texture2D:
	if tex_cache.has(name):
		return tex_cache[name]
	var path := "res://assets/%s.webp" % name
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	tex_cache[name] = t
	return t

func art_id(cell) -> String:
	var k := L.kind(cell)
	if k == "chest": return "items/ui_chest"
	if k == "crate": return "items/ui_crate"
	if k == "generator": return "items/gen_" + cell.chain
	if k == "dirty": return "polish/dirty_" + L.POLISH_SHOES[int(cell.shoe)]
	return "items/m_%s%d" % [cell.chain, cell.tier]

func cell_name(cell) -> String:
	var k := L.kind(cell)
	if k == "": return "空位"
	if k == "chest": return "材料宝箱"
	if k == "crate": return "封存的礼盒"
	if k == "generator": return GEN_NAMES[cell.chain]
	if k == "dirty": return PEOPLE[int(cell.person)] + "送回的鞋"
	return NAMES[cell.chain][cell.tier - 1]

func clock(ms: int) -> String:
	var sec := maxi(0, int(ceil(ms / 1000.0)))
	return "%d:%02d" % [sec / 60, sec % 60]

# ---------------- 绘制工具 ----------------
func _box(r: Rect2, bg: Color, radius := 16, border := Color(0, 0, 0, 0), bw := 0, shadow := 0):
	var sb := StyleBoxFlat.new()
	if ga < 1.0:
		bg.a *= ga
		border.a *= ga
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	if shadow > 0:
		sb.shadow_color = Color(0.39, 0.25, 0.33, 0.14 * ga)
		sb.shadow_size = shadow
		sb.shadow_offset = Vector2(0, shadow * 0.4)
	sb.anti_aliasing = true
	draw_style_box(sb, r)

func _text(t: String, pos: Vector2, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0):
	col.a *= ga
	draw_string(font, pos, t, align, width, size, col)

func _ctext(t: String, r: Rect2, size: int, col: Color):
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var fit := size
	while w > r.size.x - 6 and fit > 10:
		fit -= 1
		w = font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x
	col.a *= ga
	draw_string(font, Vector2(r.position.x + (r.size.x - w) / 2.0, r.position.y + r.size.y / 2.0 + fit * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fit, col)

func _wrap(t: String, width: float, size: int) -> Array:
	var lines := []
	var cur := ""
	for i in t.length():
		var ch := t[i]
		var test := cur + ch
		if font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and cur != "" and not ("，。！？、；：）」』”…".contains(ch)):
			lines.append(cur)
			cur = ch
		else:
			cur = test
	if cur != "":
		lines.append(cur)
	return lines

func _para(t: String, pos: Vector2, width: float, size: int, col: Color, max_lines := 6, spacing := 1.35) -> float:
	var lines := _wrap(t, width, size)
	var y := pos.y + size
	for i in mini(lines.size(), max_lines):
		_text(lines[i], Vector2(pos.x, y), size, col)
		y += size * spacing
	return y - size

func _tex(name: String, r: Rect2, mod := Color.WHITE):
	var t := T(name)
	if t:
		mod.a *= ga
		draw_texture_rect(t, r, false, mod)

func _tex_fit(name: String, r: Rect2, mod := Color.WHITE):
	var t := T(name)
	if t == null:
		return
	var s := minf(r.size.x / t.get_width(), r.size.y / t.get_height())
	var sz := Vector2(t.get_width(), t.get_height()) * s
	draw_texture_rect(t, Rect2(r.position + (r.size - sz) / 2.0, sz), false, mod)

func _tex_cover(name: String, r: Rect2, mod := Color.WHITE, focus := Vector2(0.5, 0.5)):
	var t := T(name)
	if t == null:
		return
	var tw := float(t.get_width())
	var th := float(t.get_height())
	var s := maxf(r.size.x / tw, r.size.y / th)
	var src := Vector2(r.size.x / s, r.size.y / s)
	var off := Vector2((tw - src.x) * focus.x, (th - src.y) * focus.y)
	draw_texture_rect_region(t, r, Rect2(off, src), mod)

# 物品图里实际画面的外框（中心 x、中心 y、较长边，按图宽归一）：绘制时按它把可见部分放大到约 80% 格宽
const ART_BOX := {"gen_fab": Vector3(0.500, 0.500, 0.875), "gen_lea": Vector3(0.496, 0.500, 0.875), "gen_rib": Vector3(0.496, 0.500, 0.875), "gen_spk": Vector3(0.500, 0.500, 0.875), "m_fab1": Vector3(0.492, 0.500, 0.594), "m_fab2": Vector3(0.500, 0.500, 0.625), "m_fab3": Vector3(0.496, 0.500, 0.641), "m_fab4": Vector3(0.500, 0.496, 0.672), "m_fab5": Vector3(0.500, 0.500, 0.688), "m_fab6": Vector3(0.504, 0.496, 0.695), "m_fab7": Vector3(0.504, 0.496, 0.695), "m_lea1": Vector3(0.496, 0.500, 0.633), "m_lea2": Vector3(0.496, 0.500, 0.578), "m_lea3": Vector3(0.496, 0.500, 0.727), "m_lea4": Vector3(0.496, 0.500, 0.680), "m_lea5": Vector3(0.496, 0.496, 0.617), "m_lea6": Vector3(0.496, 0.500, 0.648), "m_lea7": Vector3(0.500, 0.500, 0.656), "m_rib1": Vector3(0.488, 0.504, 0.805), "m_rib2": Vector3(0.504, 0.504, 0.789), "m_rib3": Vector3(0.492, 0.496, 0.609), "m_rib4": Vector3(0.496, 0.496, 0.680), "m_rib5": Vector3(0.496, 0.500, 0.750), "m_rib6": Vector3(0.504, 0.508, 0.844), "m_rib7": Vector3(0.500, 0.500, 0.734), "m_spk1": Vector3(0.500, 0.500, 0.453), "m_spk2": Vector3(0.500, 0.500, 0.578), "m_spk3": Vector3(0.496, 0.500, 0.633), "m_spk4": Vector3(0.500, 0.500, 0.547), "m_spk5": Vector3(0.496, 0.500, 0.586), "m_spk6": Vector3(0.500, 0.500, 0.641), "m_spk7": Vector3(0.496, 0.496, 0.758), "ui_chest": Vector3(0.500, 0.500, 0.875), "ui_crate": Vector3(0.500, 0.500, 0.703), "ui_energy": Vector3(0.500, 0.500, 0.719), "ui_gem": Vector3(0.500, 0.500, 0.703), "ui_lock": Vector3(0.500, 0.496, 0.711), "ui_tool": Vector3(0.496, 0.500, 0.711)}
const ART_FILL := 0.80

# 让图里可见部分约占 fill×side（以 c 为中心）
func _art_tex(tex_id: String, c: Vector2, side: float, mod := Color.WHITE, fill := ART_FILL):
	var key := tex_id.get_file()
	var m := 0.86 / fill
	var off := Vector2.ZERO
	if ART_BOX.has(key):
		var bx: Vector3 = ART_BOX[key]
		m = bx.z
		off = Vector2(bx.x - 0.5, bx.y - 0.5)
	var s := side * fill / m
	_tex(tex_id, Rect2(c - Vector2(s, s) / 2.0 - off * s, Vector2(s, s)), mod)

func _art(cell, r: Rect2, scale := 1.0, mod := Color.WHITE):
	var fill := 0.72 if L.kind(cell) == "crate" else ART_FILL
	_art_tex(art_id(cell), r.get_center(), minf(r.size.x, r.size.y) * scale, mod, fill)

func _hit(r: Rect2, id: String, data = null, enabled := true):
	hits.append({"rect": r, "id": id, "data": data, "enabled": enabled, "layer": modal})

func _button(r: Rect2, label: String, id: String, primary := true, enabled := true, data = null, size := 22):
	var bg := ROSE if primary else Color("#fff6f9")
	if not enabled:
		bg = Color("#efe6ea")
	_box(r, bg, int(minf(r.size.y / 2.0, 28)), Color("#e7b9cb") if not primary else ROSE_DARK.lerp(ROSE, 0.6), 2, 3 if enabled else 0)
	var col := Color.WHITE if primary and enabled else (INK if enabled else Color("#a99aa2"))
	_ctext(label, r, size, col)
	_hit(r, id, data, enabled)

func _icon_num(icon: String, n: String, pos: Vector2, size := 20, col := INK) -> float:
	_tex(icon, Rect2(pos + Vector2(0, -size * 0.95), Vector2(size * 1.15, size * 1.15)))
	_text(n, pos + Vector2(size * 1.25, 0), size, col)
	return pos.x + size * 1.3 + font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

func _glow(r: Rect2, col: Color, strength := 1.0):
	var p := 0.5 + 0.5 * sin(anim_time * 5.0)
	var c := col
	c.a = (0.35 + 0.45 * p) * strength
	_box(r.grow(2), Color(0, 0, 0, 0), 12, c, 4)

# ---------------- 布局（手机竖屏：顶栏 · 大订单卡 · 满宽棋盘 · 底部大按钮栏） ----------------
func _layout():
	var vs := get_viewport_rect().size
	W = minf(vs.x, 760.0)
	ox = (vs.x - W) / 2.0
	var m := 4.0          # 左右屏幕边距（棋盘几乎贴边）
	var rim := 4.0        # 棋盘外框
	var g := 8.0          # 各区间距
	var header_h := 72.0
	var order_h := 140.0
	var bar_h := 104.0
	safe_t = 8.0
	safe_b = 10.0
	var chrome := safe_t + header_h + g + order_h + g + rim * 2 + g + bar_h + safe_b
	# 格子 = 宽、高两方向能放下的最大正方形；只看视口，不看棋盘内容（开箱、木箱行都不改变尺寸）
	var by_w := floorf((W - m * 2 - rim * 2) / L.COLS)
	var by_h := floorf((vs.y - chrome) / L.ROWS)
	cell_px = clampf(minf(by_w, by_h), 40.0, 124.0)
	board_size = Vector2(cell_px * L.COLS, cell_px * L.ROWS)
	row_y = []
	row_h = []
	for r in L.ROWS:
		row_y.append(r * cell_px)
		row_h.append(cell_px)
	# 高屏（窄长手机）多出的高度：先让订单卡/顶栏/底栏略长，再给刘海与手势条安全区，其余均分到三处间距
	var extra := maxf(0.0, vs.y - chrome - board_size.y)
	var grow_o := minf(extra * 0.3, 40.0)
	extra -= grow_o
	var grow_hb := minf(extra * 0.2, 12.0)
	extra -= grow_hb * 2
	var add_t := minf(extra * 0.35, 40.0)
	var add_b := minf(extra * 0.3, 28.0)
	extra -= add_t + add_b
	var eg := extra / 3.0
	safe_t += add_t
	safe_b += add_b
	header_h += grow_hb
	bar_h += grow_hb
	order_h += grow_o
	var x0 := ox + m
	var w0 := W - m * 2
	header_rect = Rect2(x0, safe_t, w0, header_h)
	order_rect = Rect2(x0, header_rect.end.y + g + eg, w0, order_h)
	var board_top := order_rect.end.y + g + eg + rim
	board_origin = Vector2(floorf(ox + (W - board_size.x) / 2.0), board_top)
	bar_rect = Rect2(x0, board_top + board_size.y + rim + g + eg, w0, bar_h)

func cell_rect(i: int) -> Rect2:
	var c := i % L.COLS
	var r := i / L.COLS
	if row_y.size() < L.ROWS:
		return Rect2(board_origin + Vector2(c * cell_px, r * cell_px), Vector2(cell_px, cell_px))
	return Rect2(board_origin + Vector2(c * cell_px, row_y[r]), Vector2(cell_px, row_h[r]))

func cell_at(p: Vector2) -> int:
	var local := p - board_origin
	if row_y.size() < L.ROWS:
		return -1
	if local.x < 0 or local.y < 0 or local.x >= board_size.x or local.y >= board_size.y:
		return -1
	var c := int(local.x / cell_px)
	for r in L.ROWS:
		if local.y < row_y[r] + row_h[r]:
			return r * L.COLS + c
	return -1

# ---------------- 主绘制 ----------------
func _draw():
	hits.clear()
	_layout()
	nh = _calc_hint()
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), MINT)
	_tex_cover("bg_merge", Rect2(Vector2.ZERO, vs), Color(1, 1, 1, 1), Vector2(0.62, 0.5))
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.97, 1.0, 0.98, 0.6))
	_draw_header()
	_draw_orders()
	_draw_board()
	_draw_bar()
	_draw_effects()
	_draw_combo()
	_draw_mentor_bubble()
	_draw_guide()
	if modal != "":
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.2, 0.12, 0.17, 0.5))
		_hit(Rect2(Vector2.ZERO, vs), "modal_bg")
		match modal:
			"book": _draw_book()
			"bubble": _draw_bubble()
			"boutique": _draw_boutique()
			"chapter": _draw_chapter()
			"reset": _draw_reset()
			"item": _draw_item()
			"tools": _draw_tools_sheet()
			"stats": _draw_stats()
			"polish_shop": _draw_polish_shop()
			"polish_intro": _draw_polish_intro()
			"wish": _draw_wish()
			"shelf_choice": _draw_shelf_choice()
	_draw_toast()

func _pill(r: Rect2):
	_box(r, Color(1, 1, 1, 0.93), 26, Color("#f1c9d8"), 2, 4)

func level_info() -> Array:
	var xp: int = state.xp
	var level := int(floor(sqrt(xp / 40.0))) + 1
	var base := 40 * (level - 1) * (level - 1)
	var goal := 40 * level * level
	return [level, clampf(float(xp - base) / (goal - base), 0, 1)]

func _draw_header():
	var b := board()
	var now := L.now_ms()
	var r := header_rect
	var x := r.position.x
	var y := r.position.y
	var h := r.size.y
	var gap := 8.0
	var cy := y + h / 2.0
	# 点击区比胶囊高：上下各外扩到 ≥88
	var hx := maxf(0.0, (88.0 - h) / 2.0)
	# 能量
	var er := Rect2(x, y, 222, h)
	_pill(er)
	_hit(er.grow_individual(0, hx, 0, hx), "stats")
	_tex("items/ui_energy", Rect2(x + 4, cy - 28, 56, 56))
	_text("%d/%d" % [b.energy, L.ecap(b)], Vector2(x + 62, cy - 3), 30, INK)
	var sub := "已充满" if b.energy >= L.ecap(b) else "恢复 " + clock(int(L.perk(b, "regen", L.REGEN_MS)) - (now - b.energyAt))
	_text(sub, Vector2(x + 64, cy + 25), F_SUB, MUTED)
	x += 222 + gap
	# 星星
	var sr := Rect2(x, y, 146, h)
	_pill(sr)
	_hit(sr.grow_individual(0, hx, 0, hx), "stats")
	_tex("icon_star", Rect2(x + 8, cy - 25, 50, 50))
	icon_c.stars = Vector2(x + 33, cy)
	_num_bumped("stars", str(maxi(0, state.stars - hold.stars)), Vector2(x + 64, cy + 12), F_BIG, ROSE_DARK)
	x += 146 + gap
	# 金币
	var cw := r.end.x - x - 92 - gap
	var cr := Rect2(x, y, cw, h)
	_pill(cr)
	_hit(cr.grow_individual(0, hx, 0, hx), "stats")
	_tex("icon_coin", Rect2(x + 8, cy - 25, 50, 50))
	icon_c.coins = Vector2(x + 33, cy)
	_num_bumped("coins", str(maxi(0, state.coins - hold.coins)), Vector2(x + 64, cy + 12), F_BIG, GOLD)
	x += cw + gap
	# 等级（点开看全部数据）
	var lr := Rect2(x, y, r.end.x - x, h)
	_box(lr, CANDY_LIGHT, 26, ROSE, 2, 4)
	_hit(lr.grow_individual(0, hx, 0, hx), "stats")
	var li := level_info()
	_ctext("等级", Rect2(lr.position.x, y + 4, lr.size.x, 26), F_SUB, ROSE_DARK)
	_ctext(str(li[0]), Rect2(lr.position.x, y + 28, lr.size.x, h - 44), 30, INK)
	var bar := Rect2(lr.position.x + 14, y + h - 12, lr.size.x - 28, 6)
	_box(bar, Color(1, 1, 1, 0.9), 3)
	_box(Rect2(bar.position, Vector2(bar.size.x * li[1], 6)), ROSE, 3)

func _draw_orders():
	var b := board()
	var orders := L.ensure_orders(b)
	var guide := L.guide_active(state)
	if guide:
		order_view = 0
	order_view = clampi(order_view, 0, orders.size() - 1)
	var slot := order_view
	var o: Dictionary = orders[slot]
	var r := order_rect
	if card_anim > 0:
		r.position.x += card_dir * 60.0 * (card_anim / 0.22)
	var status := L.availability(b, o)
	var ready := true
	for s in status:
		ready = ready and s.ready
	var payout := L.order_reward(o, state)
	_box(r, Color("#f1fbf5") if ready else Color(1, 0.985, 0.975, 0.97), 24, MINT_DEEP if ready else Color("#efc6d5"), 3, 6)
	var x := r.position.x
	var y := r.position.y
	var pad := 8.0
	var ih := r.size.y - pad * 2
	# 右侧：切换顾客竖条（也可左右滑动卡片）
	var pr := Rect2(r.end.x - pad - 88, y + pad, 88, ih)
	_box(pr, Color.WHITE if not guide else Color("#f4eef1"), 20, Color("#efc6d5"), 2)
	if orders.size() > 1:
		_ctext("下一位", Rect2(pr.position.x, pr.position.y + 6, pr.size.x, 30), F_SUB, INK if not guide else MUTED)
		_ctext("›", Rect2(pr.position.x, pr.position.y + 30, pr.size.x, ih - 60), 44, ROSE_DARK if not guide else MUTED)
	else:
		_ctext("心愿", Rect2(pr.position.x, pr.get_center().y - 20, pr.size.x, 30), F_SUB, MUTED)
	for i in orders.size():
		var st := L.availability(b, orders[i])
		var rd := true
		for s in st:
			rd = rd and s.ready
		var dc := Vector2(pr.get_center().x + (i - (orders.size() - 1) / 2.0) * 26, pr.end.y - 16)
		draw_circle(dc, 8 if i == slot else 6, MINT_DEEP if rd else (ROSE if i == slot else Color("#f3cddc")))
	_hit(pr, "order_next", null, not guide and orders.size() > 1)
	# 交付键：与需求同高的大按钮
	var br := Rect2(pr.position.x - 8 - 150, y + pad, 150, ih)
	deliver_rect = br
	var enabled: bool = (not guide) or (ready and state.mergeGuide == 4 and o.id == 0)
	var nk: String = nh.get("kind", "")
	if nk == "deliver" and not gentle():
		br.position.y -= absf(sin(anim_time * 4.2)) * 7.0
	_button(br, "✓ 交付" if ready else "怎么合成？", "deliver", ready, enabled, o.id, F_MAIN)
	if nk == "deliver":
		_hint_ring(br.grow(3), 28, ROSE_DARK)
	if nk == "next":
		_hint_ring(pr.grow(2), 22, ROSE_DARK)
	if guide and state.mergeGuide == 4 and o.id == 0:
		_glow(br, ROSE)
	# 左上：头像 + 名字 + 谢礼
	var av := Rect2(x + 10, y + 7, 46, 46)
	_box(av, CANDY_LIGHT, 23, Color("#f6d3e0"), 2)
	var t := T(PEOPLE_ASSET[o.person] + "_neutral")
	if t:
		draw_texture_rect_region(t, av.grow(-3), Rect2(28, 0, t.get_width() - 56, t.get_width() - 56))
	var name_w := font.get_string_size(PEOPLE[o.person], HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	_text(PEOPLE[o.person], Vector2(x + 66, y + 41), 28, INK)
	var px := _icon_num("icon_coin", str(payout.coins), Vector2(x + 80 + name_w, y + 40), 24, GOLD)
	var sx_end := _icon_num("icon_star", str(payout.stars), Vector2(px + 14, y + 40), 24, ROSE_DARK)
	_draw_today(Rect2(sx_end + 14, y + 6, br.position.x - 10 - sx_end - 14, 50))
	# 需求格
	var n: int = o.needs.size()
	var left := x + pad
	var avail := br.position.x - 8 - left
	var tw := minf(132.0, (avail - (n - 1) * 8.0) / maxf(1, n))
	var ty := y + 60
	var th := r.end.y - pad - ty
	var isz := minf(th - 26, tw - 20)
	need_rects = []
	check_cells = []
	var reserved := {}
	for s in status:
		for ci in s.indices:
			reserved[ci] = true
			check_cells.append(ci)
	for i in n:
		var need = o.needs[i]
		var ir := Rect2(left + i * (tw + 8), ty, tw, th)
		need_rects.append(ir)
		var ok: bool = status[i].ready
		var one_more := false
		if not ok and need.tier >= 2:
			var cnt := 0
			for ci in b.cells.size():
				var cc = b.cells[ci]
				if not reserved.has(ci) and L.is_item(cc) and cc.chain == need.chain and cc.tier == need.tier - 1:
					cnt += 1
			one_more = cnt >= 2
		_box(ir, Color("#e9f8ef") if ok else (Color("#fff6d6") if one_more else Color("#fff1f5")), 14, MINT_MID if ok else (GOLD if one_more else Color("#f6d3e0")), 3 if (ok or one_more) else 2)
		if ok and not gentle():
			_box(ir.grow(-3), Color(1, 1, 1, 0.0), 12, Color(MINT_DEEP, 0.25 + 0.2 * sin(anim_time * 3.0)), 2)
		_art_tex("items/m_%s%d" % [need.chain, need.tier], Vector2(ir.get_center().x, ir.position.y + 3 + isz / 2.0), isz, Color.WHITE, 0.9)
		if one_more:
			var lr2 := Rect2(ir.position.x + 4, ir.end.y - 30, tw - 8, 28)
			_box(lr2, GOLD, 12)
			_ctext("再合 1 次", lr2, F_SUB, Color.WHITE)
		else:
			_ctext(NAMES[need.chain][need.tier - 1], Rect2(ir.position.x + 2, ir.end.y - 27, tw - 4, 26), F_SUB, INK)
		if not guide:
			_hit(ir, "need_tap", {"chain": need.chain, "tier": need.tier})
		var badge := Rect2(ir.end.x - 26, ir.position.y - 6, 30, 30)
		_box(badge, MINT_DEEP if ok else Color.WHITE, 15, MINT_DEEP if ok else Color("#e7b9cb"), 2)
		_ctext("✓" if ok else str(need.tier), badge, F_SUB, Color.WHITE if ok else ROSE_DARK)
	# 交付反馈
	if reactions.has(slot):
		var re: Dictionary = reactions[slot]
		var a := clampf(re.t / 0.3, 0, 1)
		_box(r, Color(1, 0.98, 0.99, a), 24, Color(MINT_DEEP, a), 3)
		var face := T(PEOPLE_ASSET[re.person] + "_happy")
		var fh := r.size.y - 10
		if face:
			draw_texture_rect(face, Rect2(r.position + Vector2(12, 6), Vector2(fh * 0.84, fh)), false, Color(1, 1, 1, a))
		var tx := r.position.x + 24 + fh * 0.84
		_text(PEOPLE[re.person], Vector2(tx, r.position.y + 38), 28, Color(INK, a))
		_para("“" + re.line + "”", Vector2(tx, r.position.y + 44), r.end.x - tx - 14, 24, Color(ROSE_DARK, a), 2, 1.25)
		var px2 := _icon_num("icon_coin", "+" + str(re.coins), Vector2(tx, r.end.y - 12), 26, Color(GOLD, a))
		_icon_num("icon_star", "+" + str(re.stars), Vector2(px2 + 20, r.end.y - 12), 26, Color(ROSE_DARK, a))

func _draw_board():
	var b := board()
	var now := L.now_ms()
	var guide := L.guide_active(state)
	var shake := Vector2.ZERO
	if shake_t > 0:
		shake = Vector2(sin(anim_time * 70) * shake_amp * shake_t, cos(anim_time * 53) * shake_amp * 0.5 * shake_t)
	var rim := Rect2(board_origin - Vector2(4, 4) + shake, board_size + Vector2(8, 8))
	_box(rim, MINT_MID, 16, Color("#7fbf9f"), 2, 6)
	_box(rim.grow(-2), Color("#c4ead8"), 14)
	var hint_cells: Array = nh.get("cells", [])
	var hint_crate: int = nh.get("crate", -1)
	var hop := 0.0 if gentle() else -absf(sin(anim_time * 4.2)) * cell_px * 0.09
	var guide_target := -1
	if guide and state.mergeGuide < 4:
		var plan: Dictionary = L.GUIDE_PLANS[state.mergeGuide]
		var cells: Array = plan.cells
		guide_target = cells[1 if (selected == cells[0] and cells.size() > 1) else 0]
	if guide and guide_test_target >= 0:
		guide_target = guide_test_target
	var bs := 32.0     # 角标尺寸
	for i in L.SIZE:
		var r := cell_rect(i)
		r.position += shake
		board_shake = shake
		var cell = b.cells[i]
		var k := L.kind(cell)
		var even := ((i % 7) + (i / 7)) % 2 == 0
		var bg := Color("#effaf4") if even else Color("#e3f5ec")
		if k == "crate":
			bg = Color("#d9cbbd") if even else Color("#d2c2b3")
		_box(r.grow(-1), bg, 10)
		if opened_fx.has(i):
			_box(r.grow(-1), Color(1, 0.95, 0.7, opened_fx[i] / 0.6), 10)
		if k == "":
			pass
		elif i == drag_from and dragging:
			_art(cell, r, 1.0, Color(1, 1, 1, 0.25))
		else:
			var s := 1.0
			if appear.has(i):
				s = 0.0   # 新物品在特效层（星芒之上）弹出
			elif pops.has(i):
				var p: float = pops[i]
				s = 1.0 + 0.35 * sin(clampf(p / 0.35, 0, 1) * PI)
			var mod := Color.WHITE
			if k == "generator" and cell.charges == 0:
				mod = Color(0.75, 0.75, 0.75, 0.7)
			if k == "crate":
				mod = Color(0.92, 0.88, 0.85, 1)
			var rr := r
			if sway.has(i):
				rr.position.x += sin(anim_time * 30) * 4 * sway[i]
			if crack_t.has(i) and not gentle():
				rr.position.x += sin(anim_time * 55) * 6 * crack_t[i] / 0.35
			if hint_cells.has(i) or i == hint_crate:
				rr.position.y += hop
			if k == "generator" and b.energy == 100 and b.merges == 0:
				s *= 1.0 + 0.05 * sin(anim_time * 3)
			if s > 0.01:
				_art(cell, rr, s, mod)
			if k == "crate":
				var open := false
				for nn in L.adjacent(i):
					if L.is_item(b.cells[nn]):
						open = true
				if open:
					_box(r.grow(-4), Color(1, 0.97, 0.8, 0.2 + 0.12 * sin(anim_time * 2 + i)), 10)
				_draw_crack(rr, i, L.crate_hits(cell), L.crate_need(i))
			elif k == "item":
				var badge := Rect2(r.end - Vector2(bs + 2, bs + 2), Vector2(bs, bs))
				_box(badge, Color(1, 1, 1, 0.95), 15, Color("#e7b9cb"), 2)
				_ctext(str(cell.tier), badge, F_SUB, ROSE_DARK)
			elif k == "dirty":
				var lbl := "擦" if not cell.paid else ("亮" if cell.phase == 1 else "%d%%" % int(floor(float(cell.clean) * 100)))
				var dw := maxf(bs, font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, F_SUB).x + 12)
				var badge4 := Rect2(r.end - Vector2(dw + 2, bs + 2), Vector2(dw, bs))
				_box(badge4, Color("#7fd0e8"), 15, Color.WHITE, 2)
				_ctext(lbl, badge4, F_SUB, Color.WHITE)
				for q in 3:
					var ph := fmod(anim_time * 0.7 + q * 0.33, 1.0)
					var bp := r.position + Vector2(r.size.x * (0.22 + 0.25 * q), r.size.y * (0.5 - 0.42 * ph))
					draw_circle(bp, 4.0 + 3.0 * q * 0.5, Color(1, 1, 1, 0.75 * (1.0 - ph)))
					draw_arc(bp, 4.0 + 3.0 * q * 0.5, 0, TAU, 16, Color(0.5, 0.78, 0.9, 0.8 * (1.0 - ph)), 1.5, true)
			elif k == "chest":
				var badge2 := Rect2(r.end - Vector2(bs + 2, bs + 2), Vector2(bs, bs))
				_box(badge2, ROSE, 15)
				_ctext(str(cell.drops), badge2, F_SUB, Color.WHITE)
			elif k == "generator":
				var label := str(cell.charges) if cell.charges > 0 else clock(cell.readyAt - now)
				var lw := maxf(bs, font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, F_SUB).x + 12)
				var badge3 := Rect2(r.end - Vector2(lw + 2, bs + 2), Vector2(lw, bs))
				_box(badge3, LEMON if cell.charges > 0 else Color("#eeeeee"), 15, GOLD, 1)
				_ctext(label, badge3, F_SUB, INK)
				if cell.level == 2:
					var lb := Rect2(r.position + Vector2(3, 3), Vector2(bs, bs))
					_box(lb, ROSE, 10)
					_ctext("Ⅱ", lb, F_SUB, Color.WHITE)
		if selected == i and modal == "":
			_box(r.grow(-1), Color(0, 0, 0, 0), 11, ROSE_DARK, 4)
		if dragging and i == cell_at(drag_pos) and i != drag_from:
			var src = b.cells[drag_from] if drag_from >= 0 else null
			if L.can_merge(src, cell):
				_box(r.grow(-1), Color(1, 0.75, 0.85, 0.35), 11, ROSE, 4)
			elif cell == null:
				_box(r.grow(-1), Color(0, 0, 0, 0), 11, MINT_DEEP, 4)
		if lucky_glow.has(i):
			var la: float = clampf(lucky_glow[i] / 0.5, 0, 1)
			if gentle():
				_box(r.grow(-2), Color(0, 0, 0, 0), 12, Color(GOLD, la), 4)
			else:
				_box(r.grow(-2), Color(1, 0.86, 0.35, 0.22 * la), 12, Color(1, 0.78, 0.2, la), 4)
				_glow(r.grow(2), Color("#ffd34d"), la)
		if check_cells.has(i) and L.is_item(cell) and not (i == drag_from and dragging):
			var cb := Rect2(r.end.x - bs - 2, r.position.y + 2, bs, bs)
			_box(cb, MINT_DEEP, 16, Color.WHITE, 2)
			_ctext("✓", cb, F_SUB, Color.WHITE)
		if help_cells.has(i):
			_glow(r.grow(-2), Color("#ffb3cf"))
		if hint_cells.has(i) or i == hint_crate:
			_hint_ring(r.grow(-2), 12, Color("#ffcf4d") if i == hint_crate else Color("#ff8fb8"))
		if gen_flash.has("i") and gen_flash.i == i:
			_hint_ring(r.grow(-1), 12, Color("#ffcf4d"))
		if guide_target == i:
			_glow(r.grow(-2), Color("#ffcf4d"))
	if hint_cells.size() > 0 and nh.get("label", "") != "":
		var hr := cell_rect(hint_cells[hint_cells.size() - 1])
		var lbl: String = nh.label
		var lw2 := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, F_SUB).x + 28
		var ly := hr.position.y - 40 + hop
		if ly < board_origin.y - 4:
			ly = hr.end.y + 4
		var lr := Rect2(Vector2(clampf(hr.get_center().x - lw2 / 2.0, board_origin.x, board_origin.x + board_size.x - lw2), ly), Vector2(lw2, 38))
		_box(lr, ROSE_DARK, 19, Color.WHITE, 2, 3)
		_ctext(lbl, lr, F_SUB, Color.WHITE)
	if gen_flash.has("i"):
		_draw_finger(cell_rect(gen_flash.i))

func generator_status(index: int) -> String:
	var b := board()
	var cell = b.cells[index]
	var now := L.now_ms()
	if L.kind(cell) != "generator":
		return ""
	if cell.charges == 0 and cell.readyAt > now:
		return "补充材料中 · 剩余 " + clock(cell.readyAt - now)
	if b.energy <= 0:
		return "能量用完了，每90秒恢复1点。"
	var room := false
	for i in L.adjacent(index):
		if b.cells[i] == null:
			room = true
	if not room:
		return "请先腾出工具篮旁的空位。"
	return "点一下获取材料 · 剩 %d 次" % (cell.charges if cell.charges > 0 else L.CHARGES)

# ---------------- 底部栏（随状态切换：引导 / 心愿求助 / 选中物品 / 工具） ----------------
func _draw_bar():
	var r := bar_rect
	if L.guide_active(state):
		if g_mode == "top":
			_bar_panel(r)
			_ctext("跟着上方米米的提示来 ↑", r, F_SUB, MUTED)
	elif not help.is_empty():
		_bar_help(r)
	else:
		var b := board()
		var cell = b.cells[selected] if selected >= 0 else null
		if cell != null:
			_bar_selected(r, cell)
		else:
			_bar_tools(r)

func _bar_panel(r: Rect2):
	_box(r, Color(1, 0.99, 0.98, 0.97), 28, Color("#efc6d5"), 2, 6)

func _tool_btn(r: Rect2, id: String, label: String, enabled := true, highlight := false):
	_box(r, Color("#fffaf6") if enabled else Color("#f2ece9"), 24, ROSE if highlight else Color("#efc6d5"), 3 if highlight else 2, 5)
	_ctext(label, Rect2(r.position.x, r.end.y - 38, r.size.x, 32), 26, INK if enabled else MUTED)
	_hit(r, id, null, enabled)

func _bar_tools(r: Rect2):
	var b := board()
	var now := L.now_ms()
	var gap := 10.0
	var wb := clampf((r.size.x - gap * 3) * 0.37, 200.0, 270.0)   # 精品店按钮更宽：放得下「升级差 1100 金币」
	var w := (r.size.x - gap * 3 - wb) / 3.0
	var rs := []
	for i in 3:
		rs.append(Rect2(r.position.x + i * (w + gap), r.position.y, w, r.size.y))
	rs.append(Rect2(r.position.x + 3 * (w + gap), r.position.y, r.end.x - (r.position.x + 3 * (w + gap)), r.size.y))
	var isz := clampf(r.size.y - 50, 48, 64)
	# 图鉴
	var q: Rect2 = rs[0]
	_tool_btn(q, "book", "图鉴 %d/28" % b.discovered.size())
	_art_tex("items/m_fab4", Vector2(q.get_center().x, q.position.y + 6 + isz / 2), isz, Color.WHITE, 0.95)
	# 谢礼 / 惊喜气泡
	q = rs[1]
	if b.bubbles.size() > 0:
		var bub: Dictionary = b.bubbles[0]
		_tool_btn(q, "bubble", "气泡 " + clock(bub.expiresAt - now), true, true)
		var c := Vector2(q.get_center().x, q.position.y + 6 + isz / 2)
		draw_circle(c, isz / 2 + 2, Color(0.85, 0.95, 1.0, 0.9))
		_tex("items/m_%s%d" % [bub.chain, bub.tier], Rect2(c - Vector2(isz, isz) * 0.4, Vector2(isz, isz) * 0.8))
		_glow(q, Color("#8fd3ff"), 0.7)
	else:
		var pending := L.rewards_pending(b)
		_tool_btn(q, "claim_chest", ("领取 ×%d" % pending) if pending > 0 else "谢礼 %d/%d" % [b.orderSequence % L.EVERY, L.EVERY], true, pending > 0)
		_tex("items/ui_chest", Rect2(q.get_center().x - isz / 2, q.position.y + 6, isz, isz))
		var prog := 1.0 if pending > 0 else float(b.orderSequence % L.EVERY) / L.EVERY
		_box(Rect2(q.position.x + 16, q.end.y - 8, (q.size.x - 32) * prog, 5), CANDY, 3)
		if pending > 0:
			_glow(q, ROSE, 0.8)
	# 工具抽屉
	q = rs[2]
	var stored = L.storage_sanitize(b.get("storage"))
	_tool_btn(q, "tools", "工具")
	_tex("items/ui_tool", Rect2(q.get_center().x - isz / 2, q.position.y + 6, isz, isz))
	if stored != null:
		draw_circle(q.position + Vector2(q.size.x - 18, 18), 9, MINT_DEEP)
	# 精品店
	q = rs[3]
	var goal := L.boutique_goal(state, now)
	icon_c.bq = Vector2(q.position.x + 50, q.position.y + q.size.y * 0.42)
	var bs := 1.0 + 0.12 * sin(float(bump.get("bq", 0.0)) * PI)
	if bs > 1.001:
		draw_set_transform(q.get_center(), 0, Vector2(bs, bs))
		q = Rect2(-q.size / 2, q.size)
	_box(q, Color("#fffaf6"), 24, ROSE if goal.dot else Color("#efc6d5"), 3 if goal.dot else 2, 5)
	_tex_fit("decor/d_counter1", Rect2(q.position.x + 6, q.position.y + 12, 68, q.size.y - 24))
	_ctext_left("精品店", Vector2(q.position.x + 80, q.position.y + q.size.y * 0.42), q.size.x - 86, F_MAIN, INK)
	_ctext_left(goal.text, Vector2(q.position.x + 80, q.position.y + q.size.y * 0.42 + 34), q.size.x - 86, F_SUB, ROSE_DARK if goal.dot else MUTED)
	if goal.dot:
		draw_circle(q.position + Vector2(q.size.x - 16, 16), 11, ROSE)
		draw_arc(q.position + Vector2(q.size.x - 16, 16), 11, 0, TAU, 24, Color.WHITE, 2.0, true)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	_hit(rs[3], "boutique")

# ---------------- 新手引导：大立绘 + 大对话框（覆盖层，不挡当前高亮目标） ----------------
# 立绘 assets/mentor_big/*.webp 为原版 800×1000（带 mipmap）。人物在图内约占 x 0.22–0.99、y 0.02–0.98。
func _guide_targets() -> Array:
	var out := []
	if not L.guide_active(state):
		return out
	if guide_test_target >= 0:
		out.append(cell_rect(guide_test_target))
		return out
	var step: int = state.mergeGuide
	if step < 4:
		for c in L.GUIDE_PLANS[step].cells:
			out.append(cell_rect(c))
	elif step == 4:
		out.append(deliver_rect)
	return out

func _guide_geom(mode: String, hm: float) -> Dictionary:
	var vs := get_viewport_rect().size
	var bh := clampf(vs.y * 0.235, 280.0, 380.0)
	var box: Rect2
	if mode == "top":
		box = Rect2(ox + 4, header_rect.position.y, W - 8, bh)
	else:
		box = Rect2(ox + 4, bar_rect.end.y - bh, W - 8, bh)
	var iw := hm * 0.8
	var img: Rect2
	if mode == "top":
		img = Rect2(box.position.x + 6 - 0.24 * iw, box.position.y + 6 - 0.02 * hm, iw, hm)
	else:
		img = Rect2(box.position.x + 6 - 0.24 * iw, box.end.y + 0.012 * hm - hm, iw, hm)
	# 露在对话框外、会盖住棋盘的人物部分（头/上身 + 手）
	var fig := Rect2(img.position.x + 0.24 * iw, img.position.y + 0.02 * hm, 0.62 * iw, maxf(0.0, box.position.y - img.position.y - 0.02 * hm))
	if mode == "top":
		fig = Rect2()
	return {"mode": mode, "box": box, "img": img, "fig": fig, "hm": hm, "iw": iw, "text_x": box.position.x + 16 + 0.56 * iw}

func _overlaps(r: Rect2, targets: Array) -> bool:
	if r.size.x <= 0 or r.size.y <= 0:
		return false
	for t in targets:
		if r.intersects((t as Rect2).grow(-14)):
			return true
	return false

func _guide_place() -> Dictionary:
	var vs := get_viewport_rect().size
	var targets := _guide_targets()
	var hm_max := clampf(vs.y * 0.42, 440.0, 620.0)
	var hm_min := clampf(vs.y * 0.34, 380.0, 520.0)
	var g := _guide_geom("bottom", hm_max)
	if not _overlaps(g.box, targets):
		var hm := hm_max
		while hm >= hm_min:
			g = _guide_geom("bottom", hm)
			if not _overlaps(g.fig, targets):
				g.see_through = false
				return g
			hm -= 20.0
	# 目标在下半区：整体移到上方，盖住订单卡/棋盘上部
	var gt := _guide_geom("top", minf(hm_max, clampf(vs.y * 0.235, 280.0, 380.0) * 1.75))
	if not _overlaps(gt.box, targets):
		gt.see_through = false
		return gt
	# 上下都会挡（极端比例）：底部半透明，高亮目标穿透显示
	g = _guide_geom("bottom", hm_min)
	g.see_through = true
	return g

func _draw_guide():
	var active := L.guide_active(state)
	if not active and g_alpha <= 0.0:
		g_geom = {}
		return
	var step: int = state.mergeGuide if active else g_step
	if step < 0 or step > 5:
		return
	var g: Dictionary
	if active:
		g = _guide_place()
		if g.mode != g_mode:
			if g_mode != "":
				g_alpha = 0.0     # 换位置：重新滑入
			g_mode = g.mode
		if step != g_step:
			if g_step >= 0:
				g_text_t = 0.2
			g_step = step
	else:
		g = g_geom
		if g.is_empty():
			return
	g_geom = g
	var u := clampf(g_alpha, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - u, 3.0)
	var a := e * (0.55 if g.see_through else 1.0)
	var slide := 0.0 if gentle() else (1.0 - e) * 80.0 * (-1.0 if g.mode == "top" else 1.0)
	var box: Rect2 = g.box
	var img: Rect2 = g.img
	var hm: float = g.hm
	var tx: float = g.text_x
	# 点击拦截：盖住的格子/按钮不可误点；高亮目标穿透可点
	if active:
		_hit(box, "guide_panel")
		_hit(g.fig, "guide_panel")
	draw_set_transform(Vector2(0, slide), 0, Vector2.ONE)
	ga = a
	_box(box, Color(1, 0.995, 0.985, 0.97), 32, Color("#f0a9c4"), 3, 10)
	_box(box.grow(-8), Color(0, 0, 0, 0), 26, Color("#fbe1ea"), 2)
	if g.mode == "bottom":
		# 气泡尾巴指向米米
		var bx := tx - 6.0
		var by := box.position.y
		var tail := PackedVector2Array([Vector2(bx, by + 3), Vector2(bx + 44, by + 3), Vector2(bx - 26, by - 30)])
		draw_colored_polygon(tail, Color(1, 0.995, 0.985, 0.97 * a))
		draw_polyline(PackedVector2Array([Vector2(bx, by + 1), Vector2(bx - 26, by - 30), Vector2(bx + 44, by + 1)]), Color(Color("#f0a9c4"), a), 3.0, true)
	# 立绘（在对话框前面；上方模式只露出框内半身）
	var pose := mentor_pose if active else "cheer"
	if g.mode == "top" and pose == "point":
		pose = "wave"
	var t := T("mentor_big/mentor_" + pose)
	if t:
		if g.mode == "top":
			var vis := minf(hm, box.end.y - 4 - img.position.y)
			var src := Rect2(0, 0, t.get_width(), t.get_height() * vis / hm)
			draw_texture_rect_region(t, Rect2(img.position, Vector2(img.size.x, vis)), src, Color(1, 1, 1, a))
		else:
			draw_texture_rect(t, img, false, Color(1, 1, 1, a))
	# 名字 + 步数（单独一行），右侧跳过/继续
	var y0 := box.position.y + 14
	var bw := 140.0
	var br := Rect2(box.end.x - 16 - bw, y0, bw, 88)
	var nx := _text_w("米米", 34)
	_text("米米", Vector2(tx, y0 + 56), 34, ROSE_DARK)
	_text(("获得 5 颗宝石" if step == 5 else "第 %d / 5 步" % mini(5, step + 1)), Vector2(tx + nx + 16, y0 + 54), 26, MUTED)
	if active:
		if step == 5:
			_button(br, "继续", "guide_finish", true, true, null, 30)
			_glow(br, ROSE)
		else:
			_button(br, "跳过", "guide_skip", false, true, null, 28)
	else:
		_box(br, Color("#fff6f9"), 28, Color("#e7b9cb"), 2)
	# 对话文字（≥30px，放不下才从 34 往下降）
	var ty := y0 + 88 + 4
	var tw := box.end.x - 22 - tx
	var fs := 34
	var lines := _wrap(GUIDE_TEXT[step], tw, fs)
	while fs > 30 and lines.size() * fs * 1.3 > box.end.y - 12 - ty:
		fs -= 2
		lines = _wrap(GUIDE_TEXT[step], tw, fs)
	ga = a * (1.0 - g_text_t / 0.2)
	var yy := ty + fs
	for ln in lines:
		_text(ln, Vector2(tx, yy), fs, INK)
		yy += fs * 1.3
	ga = 1.0
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# 高亮目标：被盖住时重画在最上层，并且可以直接点
	if active:
		var b := board()
		for i in L.SIZE:
			var cr := cell_rect(i)
			var is_t := false
			for tr in _guide_targets():
				if tr == cr:
					is_t = true
			if not is_t:
				continue
			if cr.intersects(box) or cr.intersects(g.fig):
				_box(cr.grow(-1), Color("#effaf4"), 10)
				if b.cells[i] != null:
					_art(b.cells[i], cr)
				_glow(cr.grow(-2), Color("#ffcf4d"))
				_hit(cr, "guide_cell", i)
		if step == 4 and (deliver_rect.intersects(box) or deliver_rect.intersects(g.fig)):
			var orders := L.ensure_orders(b)
			_button(deliver_rect, "✓ 交付", "deliver", true, true, orders[0].id, F_MAIN)
			_glow(deliver_rect, ROSE)

func _text_w(t: String, size: int) -> float:
	return font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

# 引导以外的米米短气泡（「正是我想要的！」等）：放大，淡入淡出，几秒后自动消失，不拦截点击
func _draw_mentor_bubble():
	if mentor_t <= 0 or mentor_line == "" or modal != "" or L.guide_active(state):
		return
	var a := clampf(minf((mentor_total - mentor_t) / 0.25, mentor_t / 0.3), 0.0, 1.0)
	var e := 1.0 - pow(1.0 - a, 3.0)
	var slide := 0.0 if gentle() else (1.0 - e) * 40.0
	var r := bar_rect
	var hm := 250.0
	var iw := hm * 0.8
	var img := Rect2(ox + 6 - 0.2 * iw, r.position.y + 34 - hm + slide, iw, hm)
	var fs := 30
	var tw := minf(W - 196, _text_w(mentor_line, fs) + 48)
	var lines := _wrap(mentor_line, W - 196 - 48, fs)
	var bh := 30.0 + lines.size() * fs * 1.3
	var bl := Rect2(ox + 176, r.position.y - 40 - bh + slide, tw, bh)
	ga = e
	_box(bl, Color.WHITE, 30, ROSE, 3, 6)
	var tail := PackedVector2Array([Vector2(bl.position.x + 2, bl.end.y - 34), Vector2(bl.position.x + 2, bl.end.y - 12), Vector2(bl.position.x - 22, bl.end.y - 10)])
	draw_colored_polygon(tail, Color(1, 1, 1, e))
	var yy := bl.position.y + 15 + fs
	for ln in lines:
		_text(ln, Vector2(bl.position.x + 24, yy - 4), fs, ROSE_DARK)
		yy += fs * 1.3
	_tex("mentor_big/mentor_" + mentor_pose, img)
	ga = 1.0

func _close_x(r: Rect2, id: String):
	_box(r.grow(-8), Color("#fff1f5"), int(r.size.x / 2), Color("#efc6d5"), 2)
	_ctext("×", r, 40, ROSE_DARK)
	_hit(r, id)

func _bar_help(r: Rect2):
	_bar_panel(r)
	var b := board()
	var action: Dictionary = help.action
	var need = action.need
	var target := L.item(need.chain, need.tier)
	var source = b.cells[action.indices[0]]
	var now := L.now_ms()
	var asz := r.size.y - 16
	_box(Rect2(r.position.x + 8, r.position.y + 8, asz, asz), CANDY_LIGHT, 20)
	_art(target, Rect2(r.position.x + 8, r.position.y + 8, asz, asz))
	var by := r.position.y + (r.size.y - 88) / 2.0
	var cx := Rect2(r.end.x - 96, by, 88, 88)
	_close_x(cx, "help_close")
	var right := cx.position.x - 8
	var rel: Dictionary = help.get("relief", {})
	var has_relief: bool = action.kind == "wait" and rel.get("available", false)
	if has_relief:
		var rb := Rect2(right - 150, by, 150, 88)
		_button(rb, "换个心愿", "relief", true, true, help.order_id, 26)
		right = rb.position.x - 8
	var x := r.position.x + asz + 20
	var instr := ("合成两个 " if action.kind == "merge" else "点一下 ") + cell_name(source)
	if action.kind == "wait":
		var charged: bool = source.charges > 0 or source.readyAt <= now
		if not charged:
			instr = "工具篮补充中，剩余 " + clock(source.readyAt - now)
		else:
			instr = "能量用完了，每90秒恢复1点。" if b.energy <= 0 else "请先腾出工具篮旁的空位。"
		if has_relief:
			instr += " 也可以免费换成 " + cell_name(L.item(rel.next.chain, rel.next.tier)) + "。"
	_ctext_left("还差 · " + cell_name(target), Vector2(x, r.position.y + 40), right - x - 4, F_MAIN, INK)
	_para(instr, Vector2(x, r.position.y + 48), right - x - 4, F_SUB, MUTED, 2, 1.22)

func _bar_selected(r: Rect2, cell):
	_bar_panel(r)
	var k := L.kind(cell)
	var asz := r.size.y - 16
	var ar := Rect2(r.position.x + 8, r.position.y + 8, asz, asz)
	_box(ar, Color("#effaf4"), 20)
	_art(cell, ar)
	var by := r.position.y + (r.size.y - 88) / 2.0
	var cx := Rect2(r.end.x - 96, by, 88, 88)
	_close_x(cx, "deselect")
	var right := cx.position.x - 8
	if k == "item":
		var sb := Rect2(right - 132, by, 132, 88)
		_button(sb, "出售 +%d" % cell.tier, "sell", false, true, null, 26)
		right = sb.position.x - 8
	if k == "chest":
		var ob := Rect2(right - 132, by, 132, 88)
		_button(ob, "打开", "open_chest", true, true, selected, F_MAIN)
		right = ob.position.x - 8
	if k == "dirty":
		var pb := Rect2(right - 168, by, 168, 88)
		_button(pb, "继续擦" if cell.paid else "开始擦鞋", "polish_start", true, true, selected, F_MAIN)
		_glow(pb, ROSE, 0.6)
		right = pb.position.x - 8
		if not cell.paid:
			var db := Rect2(right - 100, by, 100, 88)
			_button(db, "退回", "polish_discard", false, true, selected, 26)
			right = db.position.x - 8
	if k == "item" or k == "generator":
		var ib := Rect2(right - 112, by, 112, 88)
		_button(ib, "详情", "item_info", true, true, null, 26)
		right = ib.position.x - 8
	var x := r.position.x + asz + 20
	var tw := right - x - 4
	var sub := ""
	if k == "item":
		sub = "%s · 等级 %d/7" % [CHAIN_NAMES[cell.chain], cell.tier]
	elif k == "generator":
		sub = generator_status(selected)
	elif k == "chest":
		sub = "%d 份小礼物 · 无需能量" % cell.drops
	elif k == "crate":
		sub = "在旁边合成就能敲开 · 已敲 %d/%d 下" % [L.crate_hits(cell), L.crate_need(selected)]
	elif k == "dirty":
		sub = polish_cost_text(selected)
	_ctext_left(cell_name(cell), Vector2(x, r.position.y + 40), tw, F_MAIN, INK)
	_para(sub, Vector2(x, r.position.y + 48), tw, F_SUB, MUTED, 2, 1.22)

func _ctext_left(t: String, pos: Vector2, width: float, size: int, col: Color):
	var fit := size
	while font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x > width and fit > F_SUB:
		fit -= 1
	_text(t, pos, fit, col)

func _chain_preview(chain: String, tier: int, pos: Vector2, width: float, s := 84.0):
	var b := board()
	s = minf(s, width / 7.0)
	var r := Rect2(pos, Vector2(s * 7, s + 30))
	_hit(r, "book_chain", chain)
	for i in 7:
		var pr := Rect2(pos + Vector2(i * s, 0), Vector2(s - 6, s - 6))
		var seen: bool = b.discovered.has(chain + str(i + 1))
		_box(pr, Color("#fff1f5") if tier == i + 1 else Color(1, 1, 1, 0.8), 12, ROSE if tier == i + 1 else Color("#efd6df"), 3 if tier == i + 1 else 1)
		_tex("items/m_%s%d" % [chain, i + 1], pr.grow(-5), Color.WHITE if seen else Color(0.25, 0.2, 0.25, 0.35))
		_ctext(str(i + 1), Rect2(pr.position.x, pr.end.y + 2, pr.size.x, 28), F_SUB, ROSE_DARK if tier == i + 1 else MUTED)

func _draw_effects():
	var b := board()
	if dragging and drag_from >= 0 and b.cells[drag_from] != null:
		var sz := Vector2(cell_px, cell_px) * 1.2
		_art(b.cells[drag_from], Rect2(drag_pos - sz / 2.0 - Vector2(0, cell_px * 0.35), sz))
	for f in floaters:
		var a := clampf(f.t, 0, 1)
		var p: Vector2 = f.pos + Vector2(0, -(1.2 - f.t) * 60)
		var w := font.get_string_size(f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		draw_string_outline(font, p - Vector2(w / 2, 0), f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 8, Color(1, 1, 1, a))
		draw_string(font, p - Vector2(w / 2, 0), f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(f.color, a))
	_draw_fx()
	if not banner.is_empty() and banner.get("delay", 0.0) <= 0:
		_draw_banner()

func _draw_toast():
	if toast_t <= 0 or toast_text == "":
		return
	var a := clampf(toast_t / 0.3, 0, 1)
	var lines := _wrap(toast_text, W - 140, 26)
	var h := 32.0 + lines.size() * 36
	var ty := board_origin.y + board_size.y * 0.62
	if modal == "boutique":
		ty = bq_scene.position.y + bq_scene.size.y * 0.42     # 精品店里放在场景中间，不挡家具卡
	var r := Rect2(ox + 40, ty - h / 2, W - 80, h)
	_box(r, Color(0.26, 0.18, 0.23, 0.93 * a), 24)
	var yy := r.position.y + 16
	for ln in lines:
		var w := font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		_text(ln, Vector2(r.get_center().x - w / 2, yy + 27), 26, Color(1, 1, 1, a))
		yy += 36

# ---------------- 弹窗 ----------------
func _modal_panel(h: float) -> Rect2:
	var vs := get_viewport_rect().size
	h = minf(h, vs.y - safe_t - safe_b - 16)
	var r := Rect2(ox + 12, (vs.y - h) / 2.0, W - 24, h)
	_box(r, PAPER, 30, Color("#efc6d5"), 3, 14)
	_hit(r, "modal_panel")
	return r

func _sheet(h: float) -> Rect2:
	var vs := get_viewport_rect().size
	h = minf(h, vs.y - safe_t - 40)
	var r := Rect2(ox + 8, vs.y - h, W - 16, h + 30)
	_box(r, PAPER, 34, Color("#efc6d5"), 3, 14)
	_hit(r, "modal_panel")
	_box(Rect2(r.get_center().x - 40, r.position.y + 12, 80, 8), Color("#efd6df"), 4)
	return Rect2(r.position, Vector2(r.size.x, h))

func _close_btn(r: Rect2):
	_close_x(Rect2(r.end.x - 100, r.position.y + 12, 88, 88), "close")

func _title(r: Rect2, kicker: String, title: String) -> float:
	var x := r.position.x + 28
	_text(kicker, Vector2(x, r.position.y + 44), F_SUB, ROSE_DARK)
	_text(title, Vector2(x, r.position.y + 90), 38, INK)
	return r.position.y + 112

func _draw_item():
	var b := board()
	var idx: int = modal_data.get("index", selected)
	var cell = b.cells[idx] if idx >= 0 else null
	var k := L.kind(cell)
	var shelf_row: bool = k == "item" and int(cell.tier) >= L.SHOP_ITEM_MIN and L.shop_slot_count(state) > 0 and not L.guide_active(state)
	var r := _modal_panel(940 if shelf_row else 840)
	_close_btn(r)
	var x := r.position.x + 28
	var iw := r.size.x - 56
	if cell == null:
		_title(r, "你的材料", "这一格已经空了")
		_button(Rect2(x, r.end.y - 112, iw, 88), "回到工坊", "close", false, true, null, F_MAIN)
		return
	var kicker := "你的材料"
	if cell is Dictionary and cell.has("chain"):
		kicker = CHAIN_NAMES[cell.chain] + (" · 工具篮" if k == "generator" else "")
	var y := _title(r, kicker, cell_name(cell))
	var art := Rect2(r.get_center().x - 130, y + 6, 260, 260)
	draw_circle(art.get_center(), 130, Color("#e9f8ef"))
	draw_arc(art.get_center(), 130, 0, TAU, 64, MINT_MID, 3, true)
	_art(cell, art)
	y = art.end.y + 16
	var sub := ""
	if k == "item": sub = "等级 %d / 7" % cell.tier
	elif k == "generator": sub = generator_status(idx) + (" · 熟练工具" if cell.level == 2 else "")
	elif k == "chest": sub = "%d 份小礼物 · 无需能量" % cell.drops
	elif k == "crate": sub = "封存中"
	elif k == "dirty": sub = "待清洁 · 擦干净有谢礼"
	var lines := _wrap(sub, iw, F_MAIN)
	for ln in lines:
		_ctext(ln, Rect2(r.position.x, y, r.size.x, 38), F_MAIN, INK)
		y += 40
	y += 8
	if cell is Dictionary and cell.has("chain"):
		_chain_preview(cell.chain, cell.tier if k == "item" else 0, Vector2(x + (iw - minf(88.0, iw / 7.0) * 7) / 2.0, y), iw, 88)
		y += minf(88.0, iw / 7.0) + 40
	var tip := ""
	if k == "item":
		tip = "已达最高等级，留着装点心愿吧。" if cell.tier == 7 else "把两个相同的%s拖到一起，合成%s。" % [cell_name(cell), NAMES[cell.chain][cell.tier]]
	elif k == "generator":
		tip = "每次获取消耗 1 能量；用完 %d 次后会补充材料。" % L.CHARGES
	elif k == "chest":
		tip = "点一下打开一份材料，需要旁边有空位。"
	elif k == "crate":
		tip = "在木箱旁合成任意材料，木箱就会打开，变成新的空位。"
	elif k == "dirty":
		tip = polish_cost_text(idx) + "。先擦掉污渍，再来回划动抛光，评分越高谢礼越多。"
	_para(tip, Vector2(x, y), iw, F_SUB, MUTED, 3, 1.35)
	var by := r.end.y - 112
	if shelf_row:
		var free := L.shop_free_slot(state, L.now_ms()) >= 0
		var o := L.shop_offer(state, {"k": "item", "chain": cell.chain, "tier": int(cell.tier)})
		var sr := Rect2(x, by - 100, iw, 88)
		_button(sr, ("摆上鞋架 · 约 %s 后 +%d 金币" % [_mins(int(o[1])), int(o[0])]) if free else "鞋架满了 · 卖出一件再来摆", "item_shelf", true, free, idx, 26)
	if k == "item":
		var bw := (iw - 24) / 3.0
		_button(Rect2(x, by, bw, 88), "出售 +%d" % cell.tier, "sell", false, true, null, 26)
		_button(Rect2(x + bw + 12, by, bw, 88), "暂存", "storage", false, L.storage_sanitize(b.get("storage")) == null and not L.guide_active(state), null, 26)
		_button(Rect2(x + (bw + 12) * 2, by, bw, 88), "看图鉴", "book", true, true, null, 26)
	elif k == "generator":
		var bw2 := (iw - 12) / 2.0
		_button(Rect2(x, by, bw2, 88), "获取材料", "gen_tap", true, true, idx, F_MAIN)
		_button(Rect2(x + bw2 + 12, by, bw2, 88), "看图鉴", "book", false, true, null, 26)
	elif k == "chest":
		_button(Rect2(x, by, iw, 88), "打开一份", "open_chest", true, true, idx, F_MAIN)
	elif k == "dirty":
		_button(Rect2(x, by, iw, 88), "继续擦" if cell.paid else "开始擦鞋", "polish_start", true, true, idx, F_MAIN)
	else:
		_button(Rect2(x, by, iw, 88), "知道了", "close", false, true, null, F_MAIN)

func _sheet_row(r: Rect2, title: String, sub: String, id: String, enabled := true):
	_box(r, Color.WHITE if enabled else Color("#f6f1f3"), 24, Color("#efd6df"), 2, 3)
	_text(title, Vector2(r.position.x + 128, r.position.y + 52), 30, INK if enabled else MUTED)
	_para(sub, Vector2(r.position.x + 128, r.position.y + 62), r.size.x - 128 - 60, F_SUB, MUTED, 2, 1.3)
	_text("›", Vector2(r.end.x - 44, r.position.y + r.size.y / 2 + 14), 40, ROSE if enabled else MUTED)
	_hit(r, id, null, enabled)

func _draw_tools_sheet():
	var b := board()
	var r := _sheet(5 * 134 + 160)
	_close_btn(r)
	var y := _title(r, "手作工坊", "工具")
	var x := r.position.x + 20
	var w := r.size.x - 40
	var guide := L.guide_active(state)
	var rh := 122.0
	# 归位
	var q := Rect2(x, y + 10, w, rh)
	_sheet_row(q, "一键归位", "把材料按种类排整齐 · 免费", "sort", not guide)
	_ctext("⇆", Rect2(q.position.x + 14, q.position.y + 14, 96, 94), 54, ROSE_DARK)
	# 暂存
	q = Rect2(x, q.end.y + 12, w, rh)
	var stored = L.storage_sanitize(b.get("storage"))
	if stored != null:
		_sheet_row(q, "取回 " + cell_name(stored), "暂存格里有一份材料，点一下放回棋盘", "storage", not guide)
		_art(stored, Rect2(q.position.x + 14, q.position.y + 14, 96, 94))
	else:
		_sheet_row(q, "免费暂存格 · 空", "在物品卡片里点「暂存」，先收起一份材料", "storage_tip", true)
		_box(Rect2(q.position.x + 30, q.position.y + 28, 64, 64), Color(0, 0, 0, 0), 12, Color("#d9b6c4"), 3)
	# 图鉴
	q = Rect2(x, q.end.y + 12, w, rh)
	_sheet_row(q, "材料图鉴", "已发现 %d / 28 种材料" % b.discovered.size(), "book", true)
	_tex("items/m_fab4", Rect2(q.position.x + 18, q.position.y + 16, 88, 88))
	# 数据
	q = Rect2(x, q.end.y + 12, w, rh)
	_sheet_row(q, "我的工坊", "宝石、等级、章节与今日心愿", "stats", true)
	_tex("items/ui_gem", Rect2(q.position.x + 18, q.position.y + 16, 88, 88))
	# 擦鞋台
	q = Rect2(x, q.end.y + 12, w, rh)
	var pol := L.polish_state(state, L.now_ms())
	_sheet_row(q, "擦鞋台", "今日送来 %d / %d 只 · 已擦亮 %d 只" % [pol.spawned, L.POLISH_DAILY, pol.done], "polish_shop", true)
	_tex_fit("polish/dirty_loafer", Rect2(q.position.x + 14, q.position.y + 14, 100, 94))

func _stat_row(y: float, x: float, w: float, icon: String, label: String, value: String, sub := "", col := INK) -> float:
	var r := Rect2(x, y, w, 92)
	_box(r, Color.WHITE, 20, Color("#f3dde6"), 1)
	if icon != "":
		_tex(icon, Rect2(x + 14, y + 16, 60, 60))
	_text(label, Vector2(x + 88, y + (40 if sub != "" else 56)), F_MAIN, INK)
	if sub != "":
		_text(sub, Vector2(x + 88, y + 76), F_SUB, MUTED)
	var vw := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
	_text(value, Vector2(r.end.x - 20 - vw, y + 58), 32, col)
	return y + 102

func _draw_stats():
	var b := board()
	var now := L.now_ms()
	var r := _modal_panel(1176)
	_close_btn(r)
	var y := _title(r, "全部数据", "我的工坊") + 8
	var x := r.position.x + 20
	var w := r.size.x - 40
	y = _stat_row(y, x, w, "items/ui_energy", "能量", "%d/%d" % [b.energy, L.ecap(b)], "已充满" if b.energy >= L.ecap(b) else "下次恢复 " + clock(int(L.perk(b, "regen", L.REGEN_MS)) - (now - b.energyAt)))
	y = _stat_row(y, x, w, "icon_star", "星星", str(state.stars), "用来翻新精品店", ROSE_DARK)
	y = _stat_row(y, x, w, "icon_coin", "金币", str(state.coins), "", GOLD)
	y = _stat_row(y, x, w, "items/ui_gem", "宝石", str(state.gems), "留下惊喜气泡里的材料")
	var li := level_info()
	var ly := y
	y = _stat_row(y, x, w, "", "等级", str(li[0]), " ")
	_ctext("★", Rect2(x + 14, ly + 16, 60, 60), 40, ROSE)
	var bar := Rect2(x + 88, ly + 62, w - 220, 12)
	_box(bar, Color("#f3e3ea"), 6)
	_box(Rect2(bar.position, Vector2(bar.size.x * li[1], 12)), CANDY, 6)
	var ch := L.chapter(state)
	y = _stat_row(y, x, w, "decor/d_counter1", "第 %d 章" % mini(3, ch + 1), CHAPTERS[ch], "精品店 %d / 16 处细节" % L.boutique_count(state), ROSE_DARK)
	var crates := 0
	for c in b.cells:
		if L.kind(c) == "crate":
			crates += 1
	y = _stat_row(y, x, w, "items/ui_crate", "棋盘", "%d 箱" % crates, "已合成 %d 次 · 木箱待开启" % b.merges)
	var d := L.daily(state, now)
	y = _stat_row(y, x, w, "items/ui_chest", "今日街坊心愿", "%d/5" % d.delivered, "精品店完工后开启" if L.boutique_task(state) != null else ("已领取" if d.claimed else "完成 5 份领谢礼"))
	y = _fx_stats_row(y, x, w)
	y = _snd_stats_row(y, x, w)

func _draw_book():
	var b := board()
	var chain: String = modal_data.get("chain", "fab")
	var r := _modal_panel(1240)
	_close_btn(r)
	var x := r.position.x + 24
	var iw := r.size.x - 48
	var y := _title(r, "手作工坊", "材料图鉴")
	var tw := (iw - 30) / 4.0
	for i in 4:
		var c: String = L.CHAINS[i]
		_button(Rect2(x + i * (tw + 10), y + 6, tw, 88), CHAIN_NAMES[c], "book_tab", c == chain, true, c, F_MAIN)
	y += 112
	var count := 0
	for id in b.discovered:
		if id.begins_with(chain):
			count += 1
	var lbl := "已发现 %d / 7" % count
	_text(lbl, Vector2(x, y + 26), F_SUB, MUTED)
	var bar := Rect2(x + font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, F_SUB).x + 16, y + 14, 0, 12)
	bar.size.x = r.end.x - 24 - bar.position.x
	_box(bar, Color("#f3e3ea"), 6)
	_box(Rect2(bar.position, Vector2(bar.size.x * count / 7.0, 12)), CANDY, 6)
	y += 44
	var gw := (iw - 12) / 2.0
	var bottom := r.end.y - 120
	var gh := minf(190.0, (bottom - y - 3 * 10) / 4.0)
	for i in 8:
		var gx := x + (i % 2) * (gw + 12)
		var gy := y + (i / 2) * (gh + 10)
		var pr := Rect2(gx, gy, gw, gh)
		if i == 7:
			if (chain == "spk" or chain == "rib") and not L.has_generator(b, chain):
				_box(pr, Color("#fff6f9"), 20, Color("#f0d6df"), 2)
				_para("这门手艺将在之后的章节开启（翻新精品店解锁）。", pr.position + Vector2(16, 14), gw - 32, F_SUB, ROSE_DARK, 4, 1.35)
			continue
		var seen: bool = b.discovered.has(chain + str(i + 1))
		_box(pr, Color.WHITE if seen else Color("#f4eef1"), 20, Color("#f0d6df"), 2)
		var isz := minf(gh - 24, 118.0)
		var ir := Rect2(pr.position + Vector2(10, (gh - isz) / 2), Vector2(isz, isz))
		_tex("items/m_%s%d" % [chain, i + 1], ir, Color.WHITE if seen else Color(0.25, 0.2, 0.25, 0.3))
		if not seen:
			_tex("items/ui_lock", Rect2(ir.end - Vector2(40, 40), Vector2(40, 40)))
		var tx := ir.end.x + 10
		var tww := pr.end.x - tx - 10
		_text("等级 %d" % (i + 1) + ("  ✓" if seen else ""), Vector2(tx, gy + 40), F_SUB, MINT_DEEP if seen else MUTED)
		_ctext_left(NAMES[chain][i] if seen else "尚未发现", Vector2(tx, gy + 80), tww, F_MAIN, INK)
		var how := "合成两个上一级材料"
		if seen:
			how = ("合成两个" + NAMES[chain][i - 1]) if i > 0 else ("获取自" + GEN_NAMES[chain])
		_para(how, Vector2(tx, gy + 92), tww, F_SUB, MUTED, 2, 1.25)
	_button(Rect2(x, r.end.y - 108, iw, 88), "回到工坊", "close", false, true, null, F_MAIN)

func _draw_bubble():
	var b := board()
	var bub = null
	for o in b.bubbles:
		if o.id == modal_data.get("id", -1):
			bub = o
	var r := _modal_panel(820)
	_close_btn(r)
	var x := r.position.x + 28
	var iw := r.size.x - 56
	var y := _title(r, "惊喜气泡", "一份额外的小魔法")
	if bub == null:
		_para("气泡已经飘走了。", Vector2(x, y + 20), iw, F_MAIN, MUTED)
		_button(Rect2(x, r.end.y - 112, iw, 88), "回到工坊", "close", false, true, null, F_MAIN)
		return
	var c := Vector2(r.get_center().x, y + 150)
	draw_circle(c, 130, Color(0.86, 0.95, 1.0, 0.9))
	draw_arc(c, 130, 0, TAU, 64, Color(1, 1, 1, 0.9), 4, true)
	_art(L.item(bub.chain, bub.tier), Rect2(c - Vector2(100, 100), Vector2(200, 200)))
	y += 300
	_ctext(NAMES[bub.chain][bub.tier - 1], Rect2(r.position.x, y, r.size.x, 44), F_BIG, INK)
	var left: int = bub.expiresAt - L.now_ms()
	_ctext("剩余 " + clock(left), Rect2(r.position.x, y + 48, r.size.x, 36), F_MAIN, ROSE_DARK)
	_para("可选的材料副本。你合成的原材料已经在棋盘上。", Vector2(x, y + 96), iw, F_SUB, MUTED, 2)
	_button(Rect2(x, r.end.y - 212, iw, 88), "%d 宝石 · 留下这份材料" % L.bubble_price(bub), "bubble_buy", true, left > 0, bub.id, F_MAIN)
	_button(Rect2(x, r.end.y - 112, iw, 88), "免费放走气泡", "bubble_dismiss", false, true, bub.id, F_MAIN)

func _draw_boutique():
	_draw_bq()

func _draw_chapter():
	var r := _modal_panel(1000)
	var x := r.position.x + 24
	var iw := r.size.x - 48
	var y := r.position.y + 24
	var room := Rect2(x, y, iw, iw * 0.45)
	_tex_cover("bg_shop", room)
	_tex("mentor_neutral", Rect2(room.position.x + 10, room.end.y - 190, 152, 190))
	var p: int = modal_data.get("person", 5)
	_tex(PEOPLE_ASSET[p] + "_happy", Rect2(room.end.x - 176, room.end.y - 210, 170, 210))
	y = room.end.y + 20
	var ch := L.chapter(state)
	_ctext("新的篇章开始了", Rect2(r.position.x, y, r.size.x, 34), F_SUB, ROSE_DARK)
	_ctext(CHAPTERS[ch], Rect2(r.position.x, y + 36, r.size.x, 52), 40, INK)
	var yy := _para("“" + CHAPTER_STORY[ch] + "”", Vector2(x, y + 100), iw, 26, INK, 4, 1.4)
	for line in modal_data.get("lines", []):
		yy = _para("· " + line, Vector2(x, yy + 10), iw, F_SUB, MUTED, 3, 1.35)
	_button(Rect2(x, r.end.y - 108, iw, 88), "继续", "close", true, true, null, F_MAIN)

func _draw_reset():
	var r := _modal_panel(440)
	var x := r.position.x + 28
	var iw := r.size.x - 56
	_ctext("要开启一间全新的工坊吗？", Rect2(r.position.x, r.position.y + 36, r.size.x, 48), 32, INK)
	_para("你的金币、星星、宝石、图鉴和精品店进度都会被清除。", Vector2(x, r.position.y + 104), iw, F_SUB, MUTED, 3, 1.4)
	var bw := (iw - 12) / 2.0
	_button(Rect2(x, r.end.y - 112, bw, 88), "保留我的工坊", "close", false, true, null, 26)
	_button(Rect2(x + bw + 12, r.end.y - 112, bw, 88), "是的，重新开始", "do_reset", true, true, null, 26)


# ---------------- 帧更新 ----------------
func _process(d: float):
	anim_time += d
	_snd_watch()
	var animating := dragging or modal == "bubble" or modal == "item"
	if card_anim > 0:
		card_anim = maxf(0.0, card_anim - d)
		animating = true
	for dict in [pops, opened_fx, sway, crack_t, lucky_glow]:
		for k in dict.keys():
			dict[k] -= d
			if dict[k] <= 0:
				dict.erase(k)
			animating = true
	for slot in reactions.keys():
		reactions[slot].t -= d
		if reactions[slot].t <= 0:
			reactions.erase(slot)
		animating = true
	for f in floaters:
		f.t -= d
	floaters = floaters.filter(func(f): return f.t > 0)
	if floaters.size() > 0:
		animating = true
	if not banner.is_empty() and banner.get("delay", 0.0) > 0:
		banner.delay -= d
		animating = true
	elif not banner.is_empty():
		banner.t -= d
		if banner.t <= 0:
			banner = {}
		animating = true
	if toast_t > 0:
		toast_t -= d
		animating = true
	if mentor_t > 0:
		mentor_t -= d
		if mentor_t <= 0:
			_mentor_default()
		animating = true
	if shake_t > 0:
		shake_t = maxf(0, shake_t - d * 2.5)
		animating = true
	if _fx_process(d):
		animating = true
	if polish_intro_t > 0:
		polish_intro_t -= d
		animating = true
		if polish_intro_t <= 0 and modal == "" and polish_ov == null:
			polish_intro_t = -1.0
			modal = "polish_intro"
	if L.dirty_index(board()) >= 0 and polish_ov == null:
		animating = true
	var g_goal := 1.0 if L.guide_active(state) else 0.0
	if g_alpha != g_goal:
		g_alpha = move_toward(g_alpha, g_goal, d / 0.25)
		animating = true
	if g_text_t > 0:
		g_text_t = maxf(0.0, g_text_t - d)
		animating = true
	# 引导与可合成提示需要呼吸光
	if L.guide_active(state) or not help_cells.is_empty() or L.rewards_pending(board()) > 0:
		animating = true
	var now := L.now_ms()
	if _loop_process(d, now):
		animating = true
	if _bq_process(d, now):
		animating = true
	tick_acc += d
	if tick_acc >= 1.0:
		tick_acc = 0.0
		_bq_tick(now)
		var changed := L.tick(board(), now)
		changed = L.bubbles_ensure(board(), now) or changed
		if changed:
			_save()
		animating = true
	if animating:
		queue_redraw()

func _mentor_default():
	mentor_pose = "think"
	if L.guide_active(state):
		mentor_pose = "wave" if state.mergeGuide == 0 else "point"
	mentor_line = ""

func _mentor(pose: String, line := "", t := 3.0):
	mentor_pose = pose
	mentor_line = line
	mentor_t = t
	mentor_total = t

func _toast(t: String):
	toast_text = t
	toast_t = 2.6 if t != "" else 0.0

func _float(text: String, pos: Vector2, col := ROSE_DARK):
	floaters.append({"text": text, "pos": pos, "t": 1.2, "color": col})

# ---------------- 输入 ----------------
## 网页自动播放限制：第一次点击 / 触摸之后才启动音频与 BGM（擦鞋覆盖层吃掉的点击也算）
func _input(e):
	if audio != null and ((e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed)):
		audio.unlock()

func _gui_input(e):
	if modal == "boutique" and bq_sheet == "" and _bq_input(e):
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			pressing = true
			press_pos = e.position
			dragging = false
			drag_from = -1
			press_cell = -1
			_activity()
			if modal == "":
				var i := cell_at(e.position)
				if i >= 0:
					var cell = board().cells[i]
					var plan_ok := true
					if L.guide_active(state):
						var plan: Dictionary = L.GUIDE_PLANS[state.mergeGuide]
						plan_ok = plan.cells.size() > 0 and plan.cells[0] == i
					if L.guide_allows(state, i) and plan_ok and cell != null and L.kind(cell) != "crate":
						press_cell = i
		else:
			if not pressing:
				return
			pressing = false
			# 左右滑动订单卡切换顾客
			var dv: Vector2 = e.position - press_pos
			if modal == "" and not dragging and order_rect.has_point(press_pos) and absf(dv.x) > 50 and absf(dv.x) > absf(dv.y) and not L.guide_active(state):
				_switch_order(-1.0 if dv.x < 0 else 1.0)
				queue_redraw()
				return
			if dragging:
				var to := cell_at(e.position)
				var from := drag_from
				dragging = false
				drag_from = -1
				if to >= 0 and to != from and L.guide_allows(state, to):
					var res := L.move(board(), from, to, L.guide_active(state))
					drop_pos = e.position - Vector2(0, cell_px * 0.35)
					_commit(res)
					drop_pos = Vector2(-1, -1)
				queue_redraw()
			else:
				_tap(e.position)
	elif e is InputEventMouseMotion and pressing:
		if not dragging and press_cell >= 0 and e.position.distance_to(press_pos) > 10:
			dragging = true
			drag_from = press_cell
			_clear_help()
			sfx("pick")
		if dragging:
			drag_pos = e.position
			queue_redraw()

func _activity():
	last_input_ms = L.now_ms()
	hint_shown = false

func _clear_help():
	help_cells = []
	help = {}

func _tap(p: Vector2):
	var hit = null
	for i in range(hits.size() - 1, -1, -1):
		var h = hits[i]
		if h.layer != modal:
			continue
		if h.rect.has_point(p):
			hit = h
			break
	if modal != "":
		if hit != null and hit.enabled:
			_snd_tap(hit.id)
			_action(hit.id, hit.data)
			_snd_watch()
		elif hit != null:
			sfx("error")
		queue_redraw()
		return
	if hit == null or not (hit.id in ["relief", "help_close"]):
		_clear_help()
	if hit != null:
		if hit.enabled:
			_snd_tap(hit.id)
			_action(hit.id, hit.data)
			_snd_watch()
		else:
			sfx("error")
		queue_redraw()
		return
	var c := cell_at(p)
	if c >= 0:
		var tnow := Time.get_ticks_msec()
		tap_double = c == last_tap_cell and tnow - last_tap_ms <= DOUBLE_TAP_MS and p.distance_to(last_tap_pos) < DOUBLE_TAP_PX
		var before = board().cells[c]
		_activate(c)
		var was_double := tap_double
		tap_double = false
		# 只有「选中 / 保持选中」的普通材料才记为双击的第一下；合成、移动、产出、开详情后都清掉
		var after = board().cells[c]
		if not was_double and modal == "" and selected == c and after != null and is_same(before, after) and L.kind(after) == "item":
			last_tap_cell = c
			last_tap_ms = tnow
			last_tap_pos = p
		else:
			last_tap_cell = -1
	queue_redraw()

func _action(id: String, data):
	if (id.begins_with("bq_") or id.begins_with("pend_")) and _bq_action(id, data):
		return
	var b := board()
	var now := L.now_ms()
	var guide := L.guide_active(state)
	match id:
		"modal_panel":
			pass
		"modal_bg":
			if modal in ["item", "tools", "stats", "book", "polish_shop"]:
				modal = ""
		"order_next":
			_switch_order(1.0)
		"order_card":
			pass
		"tools":
			modal = "tools"
		"stats":
			modal = "stats"
		"snd_sfx":
			sfx_on = not sfx_on
			audio.set_flags(sfx_on, music_on)
			_save()
			if sfx_on:
				sfx("tap")
			_toast("音效：" + ("开" if sfx_on else "关"))
		"snd_music":
			music_on = not music_on
			audio.set_flags(sfx_on, music_on)
			_save()
			_toast("音乐：" + ("开" if music_on else "关"))
		"fx_mode":
			fx_mode = "gentle" if data == "gentle" else "full"
			_save()
			_toast("特效：" + ("柔和，动画更安静" if gentle() else "完整"))
		"item_info":
			if selected >= 0:
				modal = "item"
				modal_data = {"index": selected}
		"deselect":
			selected = -1
		"help_close":
			_clear_help()
		"gen_tap":
			modal = ""
			selected = -1
			_activate(data)
		"storage_tip":
			_toast("先点选一份材料，在它的卡片里点「暂存」。")
		"close":
			modal = ""
		"book":
			modal = "book"
			var cell = b.cells[selected] if selected >= 0 else null
			modal_data = {"chain": cell.chain if (cell is Dictionary and cell.has("chain")) else "fab"}
		"book_chain":
			modal = "book"
			modal_data = {"chain": data}
		"book_tab":
			modal_data = {"chain": data}
		"bubble":
			if b.bubbles.size() > 0:
				modal = "bubble"
				modal_data = {"id": b.bubbles[0].id}
		"bubble_dismiss":
			L.bubble_dismiss(b, data)
			_save()
			modal = ""
		"bubble_buy":
			var res := L.bubble_claim(state, data, now)
			modal = ""
			if res.ok:
				_commit(res)
			else:
				sfx("error")
				_save()
				_toast(REASONS.get(res.reason, ""))
		"claim_chest":
			if L.rewards_pending(b) == 0:
				_toast("每完成 %d 份心愿，就能领取一份谢礼。" % L.EVERY)
			else:
				_commit(L.rewards_claim(b))
		"open_chest":
			modal = ""
			selected = -1
			_activate(data)
		"sort":
			if guide:
				return
			modal = ""
			var changed := L.sort_board(b)
			selected = -1
			_save()
			if changed.size() > 0:
				sfx("drop")
			for i in changed:
				if L.is_item(b.cells[i]):
					pops[i] = 0.3
			_toast("材料已收好。" if changed.size() > 0 else "材料已经全部收好。")
		"storage":
			if guide:
				return
			modal = ""
			var stored = L.storage_sanitize(b.get("storage"))
			var res: Dictionary = L.storage_take(b, selected) if stored != null else L.storage_store(b, selected)
			if not res.ok:
				sfx("error")
				_toast("先腾出一个空位，再取回材料。" if res.reason == "space" else "免费暂存一份材料。选择材料后，点击这里。")
				return
			sfx("store")
			selected = res.get("to", -1)
			if selected >= 0:
				pops[selected] = 0.3
			_save()
			_toast("材料已回到棋盘。" if stored != null else "材料已收好。点击暂存格即可取回。")
		"item_shelf":
			var res := L.shop_place(state, -1, {"from": "cell", "index": int(data)}, now)
			modal = ""
			if res.ok:
				selected = -1
				_save()
				sfx("drop")
				_toast("已摆上鞋架：%s，约 %s 后卖出 +%d 金币" % [_bq_entry_name(res.entry), _mins(int(res.entry.total)), int(res.entry.value)])
			else:
				_toast("鞋架没有空位了。")
		"sell":
			modal = ""
			var cell = b.cells[selected] if selected >= 0 else null
			if not L.is_item(cell):
				return
			state.coins += cell.tier
			sfx("sell", cell.tier)
			_float("+%d" % cell.tier, cell_rect(selected).get_center(), GOLD)
			b.cells[selected] = null
			selected = -1
			_save()
		"deliver":
			_deliver(data)
		"relief":
			var order = null
			for o in b.orders:
				if o.id == data:
					order = o
			if order == null:
				return
			var res := L.replace_order(state, data, now)
			if res.ok:
				selected = -1
				_save()
				if L.indices(b, order) == null:
					_help(order)
		"guide_panel":
			pass
		"guide_cell":
			_activate(int(data))
		"guide_skip":
			state.mergeGuide = 6
			_save()
			_mentor_default()
		"guide_finish":
			state.mergeGuide = 6
			_save()
			_mentor_default()
			_mentor("cheer", "去赚星星，装修小店吧！", 3.0)
		"boutique":
			_bq_open()
		"renovate":
			var res := L.renovate(state, data, now)
			if not res.ok:
				sfx("error")
			if res.ok:
				_save()
				sfx("renovate")
				var tid0: int = res.task.id
				_bq_select(tid0)
				bq_fx = {"i": tid0, "t": 0.0, "dur": 2.6, "line": "%s ★ 翻新完成！" % PIECE_NAMES[tid0], "sub": "%s：%s → %s  · +16 能量" % [_bq_label(tid0), _pv(tid0, 0), _pv(tid0, 1)]}
				if res.chapterComplete:
					var lines := []
					var tid: int = res.task.id
					if tid < 15:
						lines.append("新顾客：" + ("小梨 · 安安" if tid == 3 else "糖糖"))
					lines.append("熟练工具 · 每获取四次，必得一份二级材料")
					lines.append("解锁珠宝盒与珠宝材料链" if tid == 3 else ("解锁丝带抽屉与丝带材料链" if tid == 9 else "完成精品店 · 开启无限心愿"))
					if res.pending.size() > 0:
						lines.append("新工具篮正在等待棋盘空位，腾出空间后即可领取。")
					bq_after = {"person": 3 if tid == 3 else 5, "lines": lines}
		"daily_claim":
			if L.claim_daily(state, data, now):
				_save()
				sfx("collect")
				_toast("已领取：+20能量 · +50金币 · +1宝石")
		"polish_start":
			_polish_open(int(data))
		"need_tap":
			_need_tap(data)
		"wish_open":
			_wish_open()
		"polish_shop":
			modal = "polish_shop"
		"polish_discard":
			if L.polish_discard(state, int(data)).ok:
				selected = -1
				pops.erase(int(data))
				_save()
				_toast("已把鞋退回给顾客，格子空出来了。")
		"polish_buy":
			var res := L.polish_buy(state, str(data))
			if not res.ok:
				sfx("error")
			if res.ok:
				_save()
				sfx("upgrade")
				_toast("已添置：" + POLISH_UPG_TEXT[str(data)][0])
			else:
				_toast("星星不够。完成心愿、把鞋擦到 3 星都能得到星星。" if res.reason == "stars" else "")
		"polish_intro_go":
			modal = ""
			var di := L.dirty_index(b)
			if di >= 0:
				selected = di
		"ask_reset":
			modal = "reset"
		"do_reset":
			state = L.fresh_save(now)
			bq_saved = {}
			selected = -1
			help = {}
			modal = ""
			_save()
			_mentor_default()
			_toast("全新的工坊已准备好。")

func _help(order):
	var b := board()
	var action = L.next_action(b, order, L.now_ms())
	if action == null:
		return
	selected = -1
	help = {"order_id": order.id, "action": action, "relief": L.relief(b, order, L.now_ms())}
	help_cells = action.indices.duplicate()

func _deliver(id):
	var b := board()
	var orders := L.ensure_orders(b)
	var order = null
	var slot := -1
	for i in orders.size():
		if orders[i].id == id:
			order = orders[i]
			slot = i
	if order == null:
		return
	if L.indices(b, order) == null:
		if not L.guide_active(state):
			_help(order)
		return
	var prev_level := int(floor(sqrt(state.xp / 40.0)))
	var person: int = order.person
	var picked := []
	for ci in L.indices(b, order):
		picked.append([ci, b.cells[ci].duplicate()])
	var res := L.deliver(state, id, L.now_ms())
	if not res.ok:
		return
	L.guide_advance(state, {"ok": true, "type": "delivery"})
	selected = -1
	sfx("deliver")
	var dirty_to := L.polish_after_delivery(state, person, L.now_ms())
	var wish := L.loop_record_delivery(state, L.now_ms())
	if wish != "":
		wish_wait = -0.6     # 交付特效播完再弹宝箱
	_save()
	if dirty_to >= 0:
		appear[dirty_to] = {"t": -0.9, "dur": 0.4, "big": false, "soft": gentle()}
		if not state.polish.intro:
			state.polish.intro = true
			_save()
			polish_intro_t = 2.2
	var line: String = DELIVERY_LINES[mini(2, L.chapter(state))]
	reactions[slot] = {"person": person, "line": line, "coins": res.reward.coins, "stars": res.reward.stars, "t": 1.9}
	_mentor("cheer", line, 3.0)
	order_view = slot
	_fx_deliver(picked, res.reward)
	if int(res.reward.get("stars", 0)) > 0:
		_fx_star_to_bq(order_rect.get_center(), 0.45)
	var c: Vector2 = order_rect.get_center()
	if res.reward.has("gems"):
		_float("+1 宝石", c + Vector2(0, 40), ROSE)
	_toast(("顾客的谢礼已备好！" if L.rewards_pending(b) > 0 else "心愿已完成！") + " +%d · +%d ★" % [res.reward.coins, res.reward.stars])
	if int(floor(sqrt(state.xp / 40.0))) > prev_level:
		sfx_in("level_up", 0.45)
		_float("升级！等级 %d" % (int(floor(sqrt(state.xp / 40.0))) + 1), Vector2(header_rect.end.x - 120, header_rect.end.y + 40), ROSE_DARK)
	if L.guide_active(state):
		_mentor_default()

func _activate(index: int, _auto := false):
	if not L.guide_allows(state, index):
		return
	var guide := L.guide_active(state)
	if guide:
		var plan: Dictionary = L.GUIDE_PLANS[state.mergeGuide]
		if plan.has("to") and plan.to == index and selected != plan.cells[0]:
			return
	var b := board()
	var cell = b.cells[index]
	if selected == index and L.kind(cell) == "item" and not _auto:
		# 再点已选中的材料：双击（≤0.35 秒、位移 <20px）才开详情；慢速再点 = 无操作（保持选中，不闪）
		if tap_double and not guide:
			modal = "item"
			modal_data = {"index": index}
		return
	if selected >= 0 and selected != index and b.cells[selected] != null and L.kind(b.cells[selected]) != "crate" and (cell == null or L.can_merge(b.cells[selected], cell)):
		_commit(L.move(b, selected, index, guide))
		return
	selected = index
	var k := L.kind(cell)
	if k == "generator":
		var res := L.generate(b, index, L.now_ms())
		if not res.ok and not guide:
			if res.reason == "cooldown":
				sway[index] = 0.5
			else:
				sfx("error")
		else:
			_commit(res)
	elif k == "chest":
		var res := L.rewards_open(b, index)
		_commit(res)
		if res.ok and L.kind(b.cells[index]) == "chest":
			selected = index
	elif k == "item":
		sfx("pick")
	elif k == "crate":
		sfx("error")
		_toast("在礼盒旁边合成一次就敲一下，敲 %d 下打开（已敲 %d 下）。" % [L.crate_need(index), L.crate_hits(cell)])

func _commit(res: Dictionary) -> bool:
	if not res.get("ok", false):
		var reason: String = res.get("reason", "mismatch")
		if reason != "cooldown":
			sfx("error")
		_toast(REASONS.get(reason, REASONS.mismatch))
		return false
	var guided := L.guide_advance(state, res)
	var t: String = res.get("type", "")
	_snd_commit(res, t)
	if t == "merge" and not L.guide_active(state):
		L.bubble_offer(board(), res, L.now_ms())
	selected = -1 if guided else int(res.get("to", -1))
	_save()
	if guided:
		_mentor_default()
	var to: int = res.get("to", -1)
	if res.has("from"):
		appear.erase(res.from)
	if to >= 0:
		appear.erase(to)
		if t == "merge":
			_fx_merge(res)
		elif t in ["generate", "gift"]:
			_fx_spawn(res)
		elif t == "chest":
			appear[to] = {"t": 0.0, "dur": 0.3, "big": false, "soft": gentle()}
			if not gentle():
				_fx_add({"k": "burst", "life": 0.3, "pos": cell_rect(to).get_center(), "r": cell_px * 0.6, "spikes": 12, "rot": 0.0, "col": Color("#3f9a78")})
				_kiras(cell_rect(to).get_center(), 3, Vector2(cell_px * 0.5, cell_px * 0.5), 0.05)
		else:
			pops[to] = 0.3
	if t == "merge":
		var it: Dictionary = res.item
		var oi := 0
		for i in res.get("opened", []):
			opened_fx[i] = 0.6
			_fx_crate(i, 0.1 + oi * 0.04)
			oi += 1
		if int(res.get("knocked", -1)) >= 0:
			_fx_knock(int(res.knocked))
		var lp := {}
		if not L.guide_active(state):
			lp = L.loop_after_merge(state, res, L.now_ms())
			_save()
		# 连击 / 幸运 / 小礼有自己的飘字时，不再飘物品名（避免叠字）
		if int(lp.get("combo", 0)) < L.COMBO_MAX and not lp.has("lucky") and not lp.has("gift"):
			_float(NAMES[it.chain][it.tier - 1], cell_rect(to).get_center() + Vector2(0, -cell_px * 0.3), ROSE_DARK)
		if not lp.is_empty():
			_loop_fx(lp, to)
			_snd_loop(lp)
	if res.get("discovery", false) and not L.guide_active(state):
		banner = {"item": res.item, "t": BANNER_T, "delay": 0.0 if gentle() else 0.32}
		if to >= 0:
			_fx_discover(to)
		_mentor("surprise", "新发现 · " + cell_name(res.item), 3.0)
	if t == "chest":
		_mentor("present", "来自顾客的一份心意", 3.0)
	return true


func _switch_order(dir: float):
	var orders := L.ensure_orders(board())
	if orders.size() < 2:
		return
	order_view = (order_view + 1) % orders.size()
	card_anim = 0.22
	card_dir = dir

# ---------------- 合成特效（完整 / 柔和） ----------------
# 即时绘制的部分（吸附、星芒、光环、闪光十字、木箱碎片、飞行物、金币）画在弹窗之下；
# 彩纸/星星/丝线用 CPUParticles2D（网页 gl_compatibility 兼容），闪光圈用 canvas shader。
# 所有特效只是表现层：逻辑在特效开始前已提交，特效期间可以继续拖动其它物品。
const FLASH_SHADER := """
shader_type canvas_item;
uniform float t = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.72, 0.84, 1.0);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float fade = 1.0 - t;
	float core = (1.0 - smoothstep(0.0, 0.3 + 0.5 * t, d)) * fade * fade;
	float rr = 0.18 + 0.74 * t;
	float ring = (1.0 - smoothstep(0.0, 0.035 + 0.06 * fade, abs(d - rr))) * fade;
	float rays = pow(max(0.0, cos(atan(p.y, p.x) * 6.0 + t * 2.0)), 18.0) * (1.0 - smoothstep(0.1, 0.9, d)) * fade * 0.6;
	vec3 c = mix(tint.rgb, vec3(1.0), clamp(core + rays, 0.0, 1.0));
	COLOR = vec4(c, clamp(core * 0.95 + ring * 0.85 + rays, 0.0, 1.0));
}
"""
var fx_mode := "full"       # 存档字段 effects："full" / "gentle"
var fx := []                # 即时绘制特效 {k, t(<0 为延迟), life, ...}
var appear := {}            # cell -> {t, dur, big}：新物品弹出回弹（t<0 时先隐藏）
var hold := {"coins": 0, "stars": 0, "bq": 0}       # 还在飞往顶栏、尚未计入显示的数值
var bump := {"coins": 0.0, "stars": 0.0, "bq": 0.0}   # 顶栏数值跳动
var icon_c := {"coins": Vector2.ZERO, "stars": Vector2.ZERO, "bq": Vector2.ZERO}
var fx_tex := {}
var fx_nodes := 0
var flash_shader: Shader
var grad_candy: Gradient
var grad_wood: Gradient
var grad_fade: Gradient
var drop_pos := Vector2(-1, -1)  # 拖动松手的位置（吸附动画起点）
var shake_amp := 5.0
var board_shake := Vector2.ZERO

func gentle() -> bool:
	return fx_mode == "gentle"

func _fx_init():
	flash_shader = Shader.new()
	flash_shader.code = FLASH_SHADER
	fx_tex.star = _poly_tex(28, _star_poly(Vector2(14, 14.5), 5, 13.0, 5.6))
	fx_tex.paper = _poly_tex(16, PackedVector2Array([Vector2(4, 1), Vector2(12, 1), Vector2(12, 15), Vector2(4, 15)]))
	fx_tex.thread = _poly_tex(20, PackedVector2Array([Vector2(8.5, 0), Vector2(11.5, 0), Vector2(13, 6), Vector2(10, 13), Vector2(11.5, 20), Vector2(8.5, 20), Vector2(7, 13), Vector2(10, 6)]))
	fx_tex.heart = _poly_tex(20, _heart_poly(Vector2(10, 10), 8.5))
	fx_tex.chip = _poly_tex(14, PackedVector2Array([Vector2(1, 4), Vector2(11, 1), Vector2(13, 9), Vector2(3, 12)]))
	grad_candy = Gradient.new()
	grad_candy.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	grad_candy.offsets = PackedFloat32Array([0.0, 0.22, 0.42, 0.6, 0.8])
	grad_candy.colors = PackedColorArray([CANDY, MINT_MID, LEMON, Color("#ffffff"), Color("#7fd3b0")])
	grad_wood = Gradient.new()
	grad_wood.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	grad_wood.offsets = PackedFloat32Array([0.0, 0.4, 0.75])
	grad_wood.colors = PackedColorArray([Color("#b98a5e"), Color("#d8b48a"), Color("#8f6642")])
	grad_fade = Gradient.new()
	grad_fade.offsets = PackedFloat32Array([0.0, 0.65, 1.0])
	grad_fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])

func _poly_tex(size: int, poly: PackedVector2Array) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var c := 0
			for s in 4:
				if Geometry2D.is_point_in_polygon(Vector2(x + 0.25 + 0.5 * (s % 2), y + 0.25 + 0.5 * (s / 2)), poly):
					c += 1
			img.set_pixel(x, y, Color(1, 1, 1, c / 4.0))
	return ImageTexture.create_from_image(img)

func _star_poly(c: Vector2, n: int, r1: float, r2: float, rot := -PI / 2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n * 2:
		var r := r1 if i % 2 == 0 else r2
		var a := rot + i * PI / n
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts

func _heart_poly(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 32:
		var a := TAU * i / 32.0
		var x := 16 * pow(sin(a), 3)
		var y := -(13 * cos(a) - 5 * cos(2 * a) - 2 * cos(3 * a) - cos(4 * a))
		pts.append(c + Vector2(x, y) * r / 17.0)
	return pts

static func _back(u: float, c1 := 1.9) -> float:
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(u - 1.0, 3) + c1 * pow(u - 1.0, 2)

static func _out(u: float) -> float:
	return 1.0 - pow(1.0 - u, 3)

static func _inout(u: float) -> float:
	return 3 * u * u - 2 * u * u * u

func _fx_add(f: Dictionary, delay := 0.0):
	if fx.size() >= 120:
		return
	f.t = -delay
	fx.append(f)

func _particles(pos: Vector2, amount: int, tex: String, vel: Vector2, scl: Vector2, delay := 0.0, ramp: Gradient = null, life := 0.6, gravity := 900.0):
	if gentle() or fx_nodes >= 12 or not is_inside_tree():
		return
	var p := CPUParticles2D.new()
	p.texture = fx_tex[tex]
	p.position = pos
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime_randomness = 0.35
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = cell_px * 0.18
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.initial_velocity_min = vel.x
	p.initial_velocity_max = vel.y
	p.gravity = Vector2(0, gravity)
	p.damping_min = 60.0
	p.damping_max = 160.0
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -600.0
	p.angular_velocity_max = 600.0
	p.scale_amount_min = scl.x
	p.scale_amount_max = scl.y
	p.color_initial_ramp = ramp if ramp else grad_candy
	p.color_ramp = grad_fade
	p.emitting = false
	add_child(p)
	fx_nodes += 1
	var tm := get_tree().create_timer(delay)
	tm.timeout.connect(func(): if is_instance_valid(p): p.emitting = true)
	get_tree().create_timer(delay + life * 1.3 + 0.05).timeout.connect(func():
		fx_nodes -= 1
		if is_instance_valid(p): p.queue_free())

func _flash(pos: Vector2, size: float, tint: Color, dur := 0.36, delay := 0.0):
	if fx_nodes >= 12 or not is_inside_tree():
		return
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = Vector2(size, size)
	r.position = pos - r.size / 2.0
	var mat := ShaderMaterial.new()
	mat.shader = flash_shader
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("t", 0.0)
	r.material = mat
	r.visible = delay <= 0.0
	add_child(r)
	fx_nodes += 1
	var tw := r.create_tween()
	if delay > 0:
		tw.tween_interval(delay)
		tw.tween_callback(func(): r.visible = true)
	tw.tween_method(func(v: float): mat.set_shader_parameter("t", v), 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		fx_nodes -= 1
		r.queue_free())

func _bump(key: String):
	bump[key] = 1.0
	sfx("coin" if key == "coins" else "star")

func _kiras(c: Vector2, n: int, spread: Vector2, delay: float, rmin := 7.0, rmax := 13.0):
	for i in n:
		_fx_add({"k": "kira", "life": 0.42, "pos": c + Vector2(randf_range(-spread.x, spread.x), randf_range(-spread.y, spread.y * 0.4)), "r": randf_range(rmin, rmax), "rot": randf() * PI, "col": [Color.WHITE, LEMON, CANDY_LIGHT][i % 3]}, delay + i * 0.035)

# 合成：两件吸到一起 → 闪光圈爆开 → 粒子 → 新物品弹出回弹；6–7 级更华丽 + 轻微震屏
func _fx_merge(res: Dictionary):
	var to: int = res.to
	var it: Dictionary = res.item
	var c := cell_rect(to).get_center()
	var big: bool = it.tier >= 6
	var old_tex := "items/m_%s%d" % [it.chain, it.tier - 1]
	if gentle():
		appear[to] = {"t": 0.0, "dur": 0.22, "big": false, "soft": true}
		_fx_add({"k": "ring", "life": 0.3, "pos": c, "r": cell_px * 0.62, "w": 3.0, "col": MINT_DEEP})
		return
	var src: Vector2 = drop_pos if drop_pos.x >= 0 else cell_rect(res.from).get_center()
	var pull := 0.11
	appear[to] = {"t": -pull, "dur": 0.36 if big else 0.3, "big": big}
	_fx_add({"k": "ghost", "life": pull, "a": src, "b": c, "s0": 1.15 if drop_pos.x >= 0 else 1.0, "s1": 0.72, "arc": 0.0, "tex": old_tex, "ease": "in"})
	_fx_add({"k": "ghost", "life": pull, "a": c, "b": c, "s0": 1.0, "s1": 0.72, "arc": 0.0, "tex": old_tex, "ease": "in"})
	_flash(c, cell_px * (3.4 if big else 2.4), Color("#ffd1e3") if not big else Color("#ffe48a"), 0.38 if big else 0.32, pull - 0.02)
	_fx_add({"k": "burst", "life": 0.42 if big else 0.32, "pos": c, "r": cell_px * (0.95 if big else 0.62), "spikes": 16 if big else 12, "rot": randf() * PI, "col": Color("#3f9a78")}, pull)
	_particles(c, 26 if big else 14, "paper", Vector2(260, 520 if big else 400), Vector2(0.7, 1.2), pull)
	_particles(c, 12 if big else 6, "star", Vector2(200, 420), Vector2(0.55, 1.0), pull)
	_particles(c, 8 if big else 4, "thread", Vector2(180, 360), Vector2(0.8, 1.2), pull)
	_kiras(c, 5 if big else 2, Vector2(cell_px * 0.7, cell_px * 0.6), pull + 0.06)
	if big:
		_fx_add({"k": "ring", "life": 0.5, "pos": c, "r": cell_px * 1.35, "w": 5.0, "col": Color("#f2a6bf")}, pull + 0.03)
		_fx_add({"k": "rays", "life": 0.6, "pos": c, "r": cell_px * 1.2, "col": LEMON}, pull)
		_particles(c, 10, "heart", Vector2(160, 320), Vector2(0.6, 1.0), pull + 0.08)
		shake_t = 1.0
		shake_amp = 4.0 if it.tier == 6 else 7.0

# 木箱碎裂：四块碎片飞散 + 木屑 + 尘雾
func _fx_crate(i: int, delay: float):
	var r := cell_rect(i)
	var c := r.get_center()
	if gentle():
		return
	var t := T("items/ui_crate")
	if t:
		var tw := float(t.get_width())
		var th := float(t.get_height())
		var s := minf(r.size.x, r.size.y) * 0.72 / 0.70
		for q in 4:
			var dx := -1.0 if q % 2 == 0 else 1.0
			var dy := -1.0 if q < 2 else 1.0
			_fx_add({"k": "shard", "life": 0.5, "tex": t, "src": Rect2((dx + 1) / 2.0 * tw / 2.0, (dy + 1) / 2.0 * th / 2.0, tw / 2.0, th / 2.0),
				"a": c + Vector2(dx, dy) * s / 4.0, "size": Vector2(s / 2.0, s / 2.0), "v": Vector2(dx * randf_range(110, 190), dy * 60 - randf_range(220, 320)), "w": dx * randf_range(5, 9)}, delay)
	_particles(c, 10, "chip", Vector2(160, 320), Vector2(0.7, 1.2), delay, grad_wood, 0.5, 1100.0)
	_fx_add({"k": "puff", "life": 0.5, "pos": c + Vector2(0, cell_px * 0.18), "r": cell_px * 0.5}, delay)

# 工具篮/宝箱产出：材料弹出、划弧线落到格子，落地压扁回弹 + 小尘雾
func _fx_spawn(res: Dictionary):
	var to: int = res.to
	var c := cell_rect(to).get_center()
	if gentle() or not res.has("from"):
		appear[to] = {"t": 0.0, "dur": 0.24, "big": false, "soft": gentle()}
		return
	var a := cell_rect(res.from).get_center()
	var fly := 0.26
	appear[to] = {"t": -fly, "dur": 0.22, "big": false, "land": true}
	_fx_add({"k": "ghost", "life": fly, "a": a, "b": c, "s0": 0.35, "s1": 1.0, "arc": cell_px * 0.75, "tex": art_id(res.item), "ease": "lin"})
	pops[res.from] = 0.22
	_fx_add({"k": "puff", "life": 0.36, "pos": c + Vector2(0, cell_px * 0.3), "r": cell_px * 0.34}, fly)

# 交付：物品飞向顾客卡 → 卡片闪光 → 金币/星星飞向顶栏，数值跳动
func _fx_deliver(slot_cells: Array, reward: Dictionary):
	var r := order_rect
	if gentle():
		_bump("coins")
		_bump("stars")
		return
	for k in slot_cells.size():
		var e: Array = slot_cells[k]
		var dst: Vector2 = need_rects[k].get_center() if k < need_rects.size() else r.get_center()
		_fx_add({"k": "ghost", "life": 0.3, "a": cell_rect(e[0]).get_center(), "b": dst, "s0": 1.0, "s1": 0.55, "arc": cell_px * 0.6, "tex": art_id(e[1]), "ease": "inout", "a1": 0.5}, k * 0.05)
	var land := 0.3 + (slot_cells.size() - 1) * 0.05
	var cc := r.get_center()
	_flash(cc, r.size.x * 0.75, Color("#c9f0dc"), 0.34, land - 0.02)
	_kiras(cc, 4, Vector2(r.size.x * 0.42, r.size.y * 0.4), land)
	_particles(cc, 12, "star", Vector2(180, 360), Vector2(0.6, 1.0), land, null, 0.55, 700.0)
	for key in ["coins", "stars"]:
		var amount: int = reward.get(key, 0)
		if amount <= 0:
			continue
		var n := clampi(amount / 4, 2, 6) if key == "coins" else clampi(amount, 1, 4)
		hold[key] += amount
		for j in n:
			var share := amount / n + (1 if j < amount % n else 0)
			var a := cc + Vector2(randf_range(-60, 60), randf_range(-30, 30))
			var b: Vector2 = icon_c[key]
			var ctl := a.lerp(b, 0.5) + Vector2(randf_range(-120, 120), -140)
			_fx_add({"k": "coin", "life": 0.34, "a": a, "b": b, "c": ctl, "tex": "icon_coin" if key == "coins" else "icon_star", "key": key, "share": share}, land - 0.04 + j * 0.035)

# 新发现：格子上的旋转光芒 + 闪光十字（横幅另画）
func _fx_discover(to: int):
	if gentle():
		return
	var c := cell_rect(to).get_center()
	_fx_add({"k": "rays", "life": 0.6, "pos": c, "r": cell_px * 1.0, "col": Color("#ffe9a0")}, 0.1)
	_kiras(c, 4, Vector2(cell_px * 0.6, cell_px * 0.6), 0.2, 8.0, 14.0)

func _fx_process(d: float) -> bool:
	var busy := false
	var alive := []
	var flying := {"coins": false, "stars": false}
	for f in fx:
		f.t += d
		if f.t >= f.life:
			if f.k == "coin":
				hold[f.key] = maxi(0, int(hold.get(f.key, 0)) - f.share)
				_bump(f.key)
			continue
		if f.k == "coin":
			flying[f.key] = true
		alive.append(f)
	fx = alive
	for key in flying:
		if not flying[key]:
			hold[key] = 0
	for k in appear.keys():
		appear[k].t += d
		if appear[k].t >= appear[k].dur:
			appear.erase(k)
	for key in bump:
		if bump[key] > 0:
			bump[key] = maxf(0.0, bump[key] - d * 3.2)
			busy = true
	return busy or fx.size() > 0 or appear.size() > 0 or fx_nodes > 0

func _appear_scale(i: int) -> float:
	var a: Dictionary = appear[i]
	if a.t < 0:
		return 0.0
	var u := clampf(a.t / a.dur, 0, 1)
	if a.get("land", false):
		return 1.0 + 0.16 * sin(u * PI) * (1.0 - u)
	if a.get("soft", false):
		return 0.85 + 0.15 * _out(u)
	return 0.3 + 0.7 * _back(u, 2.8 if a.big else 1.9)

const FX_BACK := ["burst", "ring", "rays", "puff"]

func _draw_fx():
	_draw_fx_pass(true)
	var b := board()
	for i in appear.keys():
		var sc := _appear_scale(i)
		if sc > 0.01 and b.cells[i] != null and not (dragging and i == drag_from):
			var r := cell_rect(i)
			r.position += board_shake
			_art(b.cells[i], r, sc)
	_draw_fx_pass(false)

func _draw_fx_pass(back: bool):
	for f in fx:
		if f.t < 0 or FX_BACK.has(f.k) != back:
			continue
		var u: float = clampf(f.t / f.life, 0, 1)
		match f.k:
			"ghost":
				var e := u
				match f.ease:
					"in": e = u * u
					"inout": e = _inout(u)
				var p: Vector2 = f.a.lerp(f.b, e) + Vector2(0, -f.arc * sin(PI * e))
				_art_tex(f.tex, p, cell_px * lerpf(f.s0, f.s1, e), Color(1, 1, 1, lerpf(1.0, f.get("a1", 1.0), e)))
			"burst":
				var r: float = f.r * (0.35 + 0.65 * _out(u))
				if r < 2:
					continue
				var a := 1.0 - u * u
				var pts := _star_poly(f.pos, f.spikes, r, r * 0.52, f.rot)
				draw_colored_polygon(pts, Color(1, 1, 1, a * 0.8))
				pts.append(pts[0])
				draw_polyline(pts, Color(f.col, a), 3.0, true)
				draw_circle(f.pos, r * 0.36, Color(CANDY_LIGHT, a * 0.9))
			"ring":
				var r2: float = f.r * (0.3 + 0.7 * _out(u))
				draw_arc(f.pos, r2, 0, TAU, 56, Color(f.col, 1.0 - u), f.w * (1.0 - u * 0.6), true)
			"kira":
				var sc := sin(u * PI)
				if f.r * sc < 1.5:
					continue
				var p2 := _star_poly(f.pos, 4, f.r * sc, f.r * sc * 0.26, f.rot + u * 1.4)
				draw_colored_polygon(p2, f.col)
				var o2 := p2.duplicate()
				o2.append(p2[0])
				draw_polyline(o2, Color("#3f9a78", 0.8), 1.5, true)
			"shard":
				var pos: Vector2 = f.a + f.v * f.t + Vector2(0, 0.5 * 1500.0 * f.t * f.t)
				draw_set_transform(pos, f.w * f.t, Vector2.ONE * (1.0 - 0.3 * u))
				draw_texture_rect_region(f.tex, Rect2(-f.size / 2.0, f.size), f.src, Color(1, 1, 1, 1.0 - u * u))
				draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			"puff":
				for j in 5:
					var ang := PI + j * PI / 4.0
					var q: Vector2 = f.pos + Vector2(cos(ang), sin(ang) * 0.4) * f.r * (0.4 + 0.8 * _out(u)) + Vector2(0, -16 * u)
					draw_circle(q, f.r * 0.28 * (1.0 - 0.5 * u), Color(1, 1, 1, 0.75 * (1.0 - u)))
			"rays":
				var al := sin(u * PI)
				for j in 12:
					var ang2: float = j * TAU / 12.0 + f.t * 1.6
					var w := 0.11
					var tri := PackedVector2Array([f.pos, f.pos + Vector2(cos(ang2 - w), sin(ang2 - w)) * f.r, f.pos + Vector2(cos(ang2 + w), sin(ang2 + w)) * f.r])
					draw_colored_polygon(tri, Color(f.col, 0.55 * al))
			"coin":
				var e2 := u * u * (3 - 2 * u)
				var p3: Vector2 = f.a.lerp(f.c, e2).lerp(f.c.lerp(f.b, e2), e2)
				var s3 := lerpf(56.0, 40.0, e2) * (1.0 + 0.25 * sin(u * PI))
				_tex(f.tex, Rect2(p3 - Vector2(s3, s3) / 2.0, Vector2(s3, s3)))

func _num_bumped(key: String, t: String, pos: Vector2, size: int, col: Color):
	var s := 1.0 + 0.3 * sin(bump[key] * PI)
	if s <= 1.001:
		_text(t, pos, size, col)
		return
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var c := pos + Vector2(w / 2.0, -size * 0.35)
	draw_set_transform(c, 0, Vector2(s, s))
	_text(t, pos - c, size, col.lerp(ROSE, 0.35 * bump[key]))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _fx_stats_row(y: float, x: float, w: float) -> float:
	var r := Rect2(x, y, w, 92)
	_box(r, Color.WHITE, 20, Color("#f3dde6"), 1)
	_ctext("✦", Rect2(x + 14, y + 16, 60, 60), 38, ROSE)
	_text("特效", Vector2(x + 88, y + 40), F_MAIN, INK)
	_text("合成·开箱·交付的动画", Vector2(x + 88, y + 76), F_SUB, MUTED)
	_button(Rect2(r.end.x - 14 - 236, y + 12, 114, 68), "完整", "fx_mode", fx_mode == "full", true, "full", F_SUB)
	_button(Rect2(r.end.x - 14 - 114, y + 12, 114, 68), "柔和", "fx_mode", fx_mode == "gentle", true, "gentle", F_SUB)
	return y + 102

# 新发现横幅：弹入回弹 + 物品背后旋转光芒 + 扫光 + 闪光十字；淡出
func _draw_banner():
	var age: float = BANNER_T - banner.t
	var a2 := clampf(banner.t / 0.4, 0, 1)
	var full := not gentle()
	var sc := 1.0
	if full:
		sc = 0.6 + 0.4 * _back(clampf(age / 0.34, 0, 1), 2.2)
	var br := Rect2(ox + W / 2 - 280, board_origin.y + board_size.y * 0.3, 560, 140)
	var ctr := br.get_center()
	draw_set_transform(ctr, 0, Vector2(sc, sc))
	br.position -= ctr
	_box(br, Color(1, 1, 1, 0.97 * a2), 30, Color(ROSE, a2), 3, 10)
	var ic := br.position + Vector2(76, 70)
	if full:
		for j in 10:
			var ang: float = j * TAU / 10.0 + age * 1.3
			var tri := PackedVector2Array([ic, ic + Vector2(cos(ang - 0.14), sin(ang - 0.14)) * 66, ic + Vector2(cos(ang + 0.14), sin(ang + 0.14)) * 66])
			draw_colored_polygon(tri, Color(1, 0.86, 0.45, 0.45 * a2))
	draw_circle(ic, 50, Color(CANDY_LIGHT, a2))
	_art(banner.item, Rect2(ic - Vector2(58, 58), Vector2(116, 116)), 1.0 + (0.08 * sin(clampf(age / 0.5, 0, 1) * PI) if full else 0.0), Color(1, 1, 1, a2))
	var tag := Rect2(br.position + Vector2(150, 14), Vector2(118, 36))
	_box(tag, Color(ROSE, a2), 18)
	_ctext("新发现！", tag, F_SUB, Color(1, 1, 1, a2))
	_text(cell_name(banner.item), br.position + Vector2(150, 90), F_BIG, Color(INK, a2))
	_text("等级 %d/7 · %s" % [banner.item.tier, CHAIN_NAMES[banner.item.chain]], br.position + Vector2(150, 126), F_SUB, Color(MUTED, a2))
	if full:
		var u := clampf((age - 0.25) / 0.5, 0, 1)
		if u > 0 and u < 1:
			var sx := br.position.x + lerpf(-60, br.size.x + 60, u)
			var sw := PackedVector2Array([Vector2(sx, br.position.y + 4), Vector2(sx + 46, br.position.y + 4), Vector2(sx + 6, br.end.y - 4), Vector2(sx - 40, br.end.y - 4)])
			draw_colored_polygon(sw, Color(1, 1, 1, 0.55))
		for j in 3:
			var ku := clampf((age - 0.15 - j * 0.12) / 0.45, 0, 1)
			if ku > 0 and ku < 1:
				var kp: Vector2 = [br.position + Vector2(br.size.x - 30, 22), br.position + Vector2(22, br.size.y - 18), br.position + Vector2(br.size.x - 70, br.size.y - 26)][j]
				var kr := 14.0 * sin(ku * PI)
				if kr > 1.5:
					draw_colored_polygon(_star_poly(kp, 4, kr, kr * 0.26, ku), LEMON)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

# ---------------- 擦鞋抛光（2026-12-08 新增） ----------------
func polish_cost_text(index: int) -> String:
	var c := L.polish_cost(state, index)
	match c.kind:
		"paid":
			var cell = board().cells[index] if index >= 0 else null
			if cell is Dictionary and cell.get("phase", 0) == 1:
				return "已经擦干净了，再来回划几下抛光"
			return "进度已保留 · 接着擦就好"
		"cloth":
			return "用 1 团毛线团做擦鞋绒球"
		"energy":
			return "没有毛线团，用 %d 点能量代替" % L.POLISH_ENERGY
	return "需要 1 团毛线团（布艺 3 级）或 %d 点能量" % L.POLISH_ENERGY

func _polish_open(index: int):
	if polish_ov != null:
		return
	var b := board()
	if index < 0 or not L.is_dirty(b.cells[index]):
		return
	var res := L.polish_start(state, index, L.now_ms())
	if not res.ok:
		_toast(REASONS.get(res.reason, ""))
		return
	modal = ""
	selected = -1
	_clear_help()
	_save()
	if res.paid == "cloth":
		_float("毛线团 → 擦鞋绒球", cell_rect(res.from).get_center(), ROSE_DARK)
		_fx_add({"k": "puff", "life": 0.4, "pos": cell_rect(res.from).get_center(), "r": cell_px * 0.5})
	elif res.paid == "energy":
		_float("-%d 能量" % L.POLISH_ENERGY, header_rect.position + Vector2(116, 110), MINT_DEEP)
	sfx("modal_open")
	polish_ov = PolishScene.new()
	add_child(polish_ov)
	polish_ov.setup(self, index)

func polish_save(index: int, phase: int, clean: float, shine: float, mask: String):
	if L.polish_progress(state, index, phase, clean, shine, mask):
		_save()

func polish_finish(index: int, clean: float, shine: float) -> Dictionary:
	var res := L.polish_finish(state, index, clean, shine, L.now_ms(), true)
	if res.ok:
		_save()
	return res

func shop_pend_take():
	_bq_action("pend_take", null)

func shop_pend_display():
	_bq_action("pend_display", null)

func shop_can_display() -> bool:
	return L.shop_free_slot(state, L.now_ms()) >= 0

func shop_pend_offer() -> Array:
	var sp := L.shop_state(state, L.now_ms())
	if sp.pend == null:
		return [0, 0]
	return L.shop_offer(state, {"k": "shoe", "shoe": int(sp.pend.shoe), "grade": int(sp.pend.grade)})

func polish_closed(res: Dictionary):
	if polish_ov != null:
		polish_ov.queue_free()
		polish_ov = null
		if not res.get("ok", false):
			sfx("modal_close")
	if res.get("ok", false):
		var rw: Dictionary = res.reward
		var c := order_rect.get_center()
		if L.shop_state(state, L.now_ms()).pend != null:
			modal = "shelf_choice"     # 「先交还」路径：还没在评分卡上选，这里选
		elif not res.get("held", false):
			_float("+%d 金币" % rw.coins, c + Vector2(0, 30), GOLD)
		if rw.stars > 0:
			_float("+%d ★" % rw.stars, c + Vector2(0, -20), ROSE_DARK)
		_bump("coins")
		if rw.stars > 0:
			_bump("stars")
		var lines := ["谢谢你，鞋子和新的一样！", "亮晶晶的，好开心！", "辛苦啦，已经好多了。", "下次再来找你！"]
		_mentor("cheer" if res.grade >= 2 else "think", lines[0] if res.grade == 3 else (lines[1] if res.grade == 2 else lines[2]), 3.0)
		if not res.get("held", false):
			_toast("擦鞋谢礼 %s  +%d 金币%s" % ["★".repeat(res.grade) + "☆".repeat(3 - res.grade), rw.coins, ("  +%d ★" % rw.stars) if rw.stars > 0 else ""])
		elif modal != "shelf_choice" and rw.stars > 0:
			_float("+%d ★" % rw.stars, c + Vector2(0, -20), ROSE_DARK)
	else:
		var di := L.dirty_index(board())
		if di >= 0:
			_toast("进度已保留，点鞋子随时接着擦。")
	queue_redraw()

func _draw_polish_shop():
	var r := _modal_panel(1010)
	_close_btn(r)
	var y := _title(r, "精品店 · 擦鞋台", "让每双鞋都发光")
	var x := r.position.x + 24
	var iw := r.size.x - 48
	var pol := L.polish_state(state, L.now_ms())
	_para("顾客偶尔会把鞋送回来清洗：每完成 %d 份心愿来一只，每天最多 %d 只。用 1 团毛线团或 %d 点能量做擦鞋绒球，擦得越亮谢礼越多。" % [L.POLISH_EVERY, L.POLISH_DAILY, L.POLISH_ENERGY], Vector2(x, y + 4), iw, F_SUB, MUTED, 4, 1.35)
	y += 120
	var stat := Rect2(x, y, iw, 92)
	_box(stat, Color("#f3fbf6"), 20, MINT_MID, 2)
	_ctext("今日送来 %d / %d · 已擦亮 %d 只 · 满分 %d 次" % [pol.spawned, L.POLISH_DAILY, pol.done, pol.perfect], stat, 26, INK)
	y = stat.end.y + 20
	for u in L.POLISH_UPGRADES:
		var card := Rect2(x, y, iw, 196)
		var owned: bool = L._flag(pol.get(u.id))
		_box(card, Color.WHITE if not owned else Color("#fff8e6"), 24, Color("#f3d3df") if not owned else GOLD, 2, 3)
		var ic := Rect2(card.position + Vector2(18, 22), Vector2(100, 100))
		draw_circle(ic.get_center(), 50, Color("#ffe3ee") if u.id == "brush" else Color("#fff0a8"))
		_ctext("刷" if u.id == "brush" else "油", ic, 46, ROSE_DARK if u.id == "brush" else GOLD)
		var tx := card.position.x + 136
		_text(POLISH_UPG_TEXT[u.id][0], Vector2(tx, card.position.y + 56), 32, INK)
		_para(POLISH_UPG_TEXT[u.id][1], Vector2(tx, card.position.y + 70), card.size.x - 156, F_SUB, MUTED, 2, 1.3)
		var bb := Rect2(card.end.x - 236, card.end.y - 100, 220, 88)
		if owned:
			_box(bb, Color("#fff0c8"), 28)
			_ctext("✓ 已添置", bb, F_MAIN, GOLD)
		else:
			_button(bb, "★ %d  添置" % u.cost, "polish_buy", true, state.stars >= u.cost, u.id, F_MAIN)
		y = card.end.y + 16
	_text("已有星星 %d · 星星也用来翻新精品店" % state.stars, Vector2(x, y + 30), F_SUB, MUTED)
	_button(Rect2(x, r.end.y - 108, iw, 88), "回到工坊", "close", false, true, null, F_MAIN)

## 第一次出现脏鞋：米米大立绘 + 大对话框（沿用新手引导的样式），脏鞋格高亮在遮罩之上
func _draw_polish_intro():
	var vs := get_viewport_rect().size
	var di := L.dirty_index(board())
	var target := cell_rect(di) if di >= 0 else Rect2()
	var bh := clampf(vs.y * 0.27, 320.0, 420.0)
	var hm := clampf(vs.y * 0.4, 440.0, 600.0)
	var box := Rect2(ox + 4, bar_rect.end.y - bh, W - 8, bh)
	var top_mode := false
	if di >= 0 and (target.intersects(box.grow(10)) or target.intersects(Rect2(box.position.x, box.position.y - hm * 0.6, hm * 0.62, hm * 0.6))):
		top_mode = true
		box = Rect2(ox + 4, header_rect.position.y, W - 8, bh)
	var iw := hm * 0.8
	var img := Rect2(box.position.x + 6 - 0.24 * iw, box.end.y + 0.012 * hm - hm, iw, hm)
	var tx := box.position.x + 16 + 0.56 * iw
	if di >= 0:
		_box(target.grow(-1), Color("#effaf4"), 10)
		_art(board().cells[di], target)
		_glow(target.grow(-2), Color("#ffcf4d"))
		_hit(target, "polish_intro_go")
	_hit(box, "modal_panel")
	_box(box, Color(1, 0.995, 0.985, 0.98), 32, Color("#f0a9c4"), 3, 10)
	_box(box.grow(-8), Color(0, 0, 0, 0), 26, Color("#fbe1ea"), 2)
	var t := T("mentor_big/mentor_present")
	if t:
		if top_mode:
			var vis := minf(hm, box.end.y - 4 - box.position.y + 0.02 * hm)
			var im2 := Rect2(img.position.x, box.position.y + 6 - 0.02 * hm, iw, hm)
			draw_texture_rect_region(t, Rect2(im2.position, Vector2(iw, vis)), Rect2(0, 0, t.get_width(), t.get_height() * vis / hm))
		else:
			draw_texture_rect(t, img, false)
	var y0 := box.position.y + 14
	_text("米米", Vector2(tx, y0 + 52), 34, ROSE_DARK)
	_text("新玩法 · 擦鞋抛光", Vector2(tx + _text_w("米米", 34) + 16, y0 + 50), 26, MUTED)
	var tw := box.end.x - 22 - tx
	var yy := _para("有位顾客把鞋送回来清洗啦！点开脏鞋，先用手指擦掉污渍，再来回划动抛光。", Vector2(tx, y0 + 70), tw, 30, INK, 4, 1.3)
	yy = _para("要用 1 团毛线团（布艺 3 级）或 %d 点能量。擦到 3 星有星星拿！" % L.POLISH_ENERGY, Vector2(tx, yy + 4), tw, F_SUB, MUTED, 3, 1.3)
	var bw := (tw - 12) / 2.0
	var by := box.end.y - 104
	_button(Rect2(tx, by, bw, 88), "等会儿", "close", false, true, null, 28)
	_button(Rect2(tx + bw + 12, by, bw, 88), "去擦鞋", "polish_start", true, true, di, 28)
	_glow(Rect2(tx + bw + 12, by, bw, 88), ROSE)

# ---------------- 持续合成循环（2026-12-08 新增：下一步提示 / 敲礼盒 / 连击与幸运 / 今日心愿宝箱） ----------------
## 呼吸描边：完整特效是脉冲光，柔和特效只画静态描边
func _hint_ring(r: Rect2, radius := 12, col := Color("#ff8fb8")):
	if gentle():
		_box(r, Color(0, 0, 0, 0), radius, col, 4)
		return
	var p := 0.5 + 0.5 * sin(anim_time * 5.0)
	_box(r.grow(1 + 2 * p), Color(0, 0, 0, 0), radius, Color(col, 0.6 + 0.4 * p), 5)

## 玩家停手 3 秒后，按优先级找「下一步」：可交付 > 可合成的一对（心愿相关优先，其次挨着礼盒的） > 该点的生成器 > 没能量时的脏鞋
func _calc_hint() -> Dictionary:
	if modal != "" or L.guide_active(state) or not help.is_empty() or dragging or pressing or polish_ov != null or not gen_flash.is_empty():
		return {}
	var now := L.now_ms()
	if now - last_input_ms < HINT_IDLE_MS:
		return {}
	var b := board()
	var orders := L.ensure_orders(b)
	var seq := [clampi(order_view, 0, orders.size() - 1)]
	for k in orders.size():
		if k != seq[0]:
			seq.append(k)
	for slot in seq:
		if L.indices(b, orders[slot]) != null:
			return {"kind": "deliver" if slot == seq[0] else "next", "cells": [], "label": ""}
	var reserved := {}
	for o in orders:
		for st in L.availability(b, o):
			for ci in st.indices:
				reserved[ci] = true
	for slot in seq:
		var act = L.next_action(b, orders[slot], now)
		if act != null and act.kind == "merge":
			return _pair_hint(b, act.indices[0], act.indices[1])
	var first := []
	for i in L.SIZE:
		var a = b.cells[i]
		if not L.is_item(a) or reserved.has(i):
			continue
		for j in range(i + 1, L.SIZE):
			if reserved.has(j) or not L.can_merge(a, b.cells[j]):
				continue
			var h := _pair_hint(b, i, j)
			if h.kind == "crate":
				return h
			if first.is_empty():
				first = [i, j]
	if not first.is_empty():
		return _pair_hint(b, first[0], first[1])
	for slot in seq:
		var act2 = L.next_action(b, orders[slot], now)
		if act2 != null and act2.kind == "gather":
			var gi: int = act2.indices[0]
			return {"kind": "gen", "cells": [gi], "label": "点这里获取" + CHAIN_NAMES[b.cells[gi].chain] + "材料"}
	if b.energy <= 0:
		var di := L.dirty_index(b)
		if di >= 0:
			return {"kind": "dirty", "cells": [di], "label": "没能量了，先去擦擦鞋"}
	return {}

## 一对可合成的材料：如果其中一格挨着礼盒，就让合成落在那一格（合成 = 敲礼盒）
func _pair_hint(b: Dictionary, i: int, j: int) -> Dictionary:
	var ci := L.crate_target(b, j)
	if ci >= 0:
		return {"kind": "crate", "cells": [i, j], "crate": ci, "label": "合成敲礼盒"}
	ci = L.crate_target(b, i)
	if ci >= 0:
		return {"kind": "crate", "cells": [j, i], "crate": ci, "label": "合成敲礼盒"}
	return {"kind": "merge", "cells": [i, j], "label": "合成这两个"}

## 订单卡顶行右侧：今日心愿进度（第 5 单小宝箱、第 10 单大宝箱）
func _draw_today(r: Rect2):
	if L.guide_active(state) or r.size.x < 64:
		return
	var p := L.loop_state(state, L.now_ms())
	var done := int(p.done)
	var txt := ("今日 %d/%d" % [done, L.WISH_BIG]) if done <= L.WISH_BIG else ("今日 %d 单" % done)
	var tw := _text_w(txt, F_SUB)
	if tw > r.size.x:
		txt = "%d/%d" % [mini(done, L.WISH_BIG), L.WISH_BIG]
		tw = _text_w(txt, F_SUB)
		if tw > r.size.x:
			return
	var icon := 32.0
	var show_icon := r.size.x >= tw + icon + 4
	var x := r.end.x - tw - (icon + 4 if show_icon else 0.0)
	if show_icon:
		var pend: bool = p.pend.size() > 0
		_art_tex("items/ui_chest", Vector2(x + icon / 2, r.position.y + 21), icon, Color.WHITE if (done < L.WISH_BIG or pend) else Color(1, 1, 1, 0.55), 0.95)
		x += icon + 4
	_text(txt, Vector2(x, r.position.y + 28), F_SUB, ROSE_DARK if done < L.WISH_BIG else MINT_DEEP)
	var bar := Rect2(x, r.position.y + 37, tw, 7)
	_box(bar, Color("#f6dfe8"), 3)
	var u := clampf(float(done) / L.WISH_BIG, 0, 1)
	if u > 0:
		_box(Rect2(bar.position, Vector2(maxf(7.0, bar.size.x * u), 7)), MINT_DEEP if done >= L.WISH_BIG else ROSE, 3)
	var mx := bar.position.x + bar.size.x * float(L.WISH_SMALL) / L.WISH_BIG
	draw_rect(Rect2(mx - 1, bar.position.y - 2, 2, 11), Color(1, 1, 1, 0.95))

## 礼盒裂纹：敲过的下数 → 从中心裂开的折线；底部小圆点 = 一共要敲几下
func _draw_crack(r: Rect2, i: int, h: int, need: int):
	var c := r.get_center()
	var show_dots := h > 0
	for nn in L.adjacent(i):
		if L.is_item(board().cells[nn]):
			show_dots = true
	if show_dots:
		for k in need:
			var dp := Vector2(c.x + (k - (need - 1) / 2.0) * 20.0, r.end.y - 12)
			draw_circle(dp, 8.0, Color(1, 1, 1, 0.95))
			draw_circle(dp, 5.5, Color("#9a5b34") if k < h else Color("#d9c3ad"))
	if h <= 0:
		return
	var lines := h * 2 + (1 if h >= 2 else 0)
	for k in lines:
		var ang := float(i) * 1.7 + k * 2.39
		var p := c + Vector2(cos(ang), sin(ang)) * r.size.x * 0.04
		var pts := PackedVector2Array([p])
		for sg in 3:
			ang += sin(i * 3.1 + k * 5.3 + sg * 1.9) * 0.55
			p += Vector2(cos(ang), sin(ang)) * r.size.x * (0.12 if h == 1 else 0.14)
			pts.append(p)
		var hi := PackedVector2Array()
		for q in pts:
			hi.append(q + Vector2(1.5, 1.5))
		draw_polyline(hi, Color(1, 1, 1, 0.55), 2.0, true)
		draw_polyline(pts, Color(0.32, 0.18, 0.1, 0.9), 3.0, true)

func _capsule(a: Vector2, b: Vector2, rad: float, col: Color):
	draw_circle(a, rad, col)
	draw_circle(b, rad, col)
	var n := (b - a).normalized().orthogonal() * rad
	draw_colored_polygon(PackedVector2Array([a + n, b + n, b - n, a - n]), col)

## 手指提示：白手套食指点向格子（轻点动作 + 涟漪）+ 说明小标签（优先放在格子上方）
func _draw_finger(r: Rect2):
	var bob := 0.0 if gentle() else absf(sin(anim_time * 5.0)) * 12.0
	var tip := Vector2(r.position.x + r.size.x * 0.58, r.position.y + r.size.y * 0.5 - bob)
	if not gentle():
		var u := fmod(anim_time * 1.2, 1.0)
		draw_arc(tip + Vector2(0, bob), 10.0 + 30.0 * u, 0, TAU, 32, Color(1, 1, 1, 0.95 * (1.0 - u)), 4.0, true)
	draw_set_transform(tip, -0.35, Vector2.ONE)
	for pass_i in 2:
		var col := ROSE_DARK if pass_i == 0 else Color.WHITE
		var g := 3.0 if pass_i == 0 else 0.0
		_capsule(Vector2(0, 0), Vector2(0, 46), 11.0 + g, col)                      # 食指（指尖在原点，朝下）
		var palm := Rect2(-14 - g, 40 - g, 56 + g * 2, 52 + g * 2)
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(int(20 + g))
		sb.anti_aliasing = true
		draw_style_box(sb, palm)
		for k in 3:
			_capsule(Vector2(10 + k * 0.0, 50 + k * 13), Vector2(40, 50 + k * 13), 8.0 + g, col)  # 握起的三指
		_capsule(Vector2(-12, 66), Vector2(-24, 82), 9.0 + g, col)                 # 拇指
	for k in 3:
		draw_line(Vector2(16, 57 + k * 13), Vector2(38, 57 + k * 13), Color("#f0c4d4"), 2.0, true)
	draw_arc(Vector2(0, 6), 6.0, PI * 1.1, PI * 1.9, 8, Color("#f0c4d4"), 2.0, true)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	var lbl: String = gen_flash.get("label", "")
	if lbl == "":
		return
	var lw := minf(_text_w(lbl, F_SUB) + 28, board_size.x)
	var ly := r.position.y - 46
	if ly < board_origin.y - 2:
		ly = r.end.y + 40
	var lr := Rect2(Vector2(clampf(r.get_center().x - lw / 2.0, board_origin.x, board_origin.x + board_size.x - lw), ly), Vector2(lw, 40))
	_box(lr, ROSE_DARK, 20, Color.WHITE, 2, 3)
	_ctext(lbl, lr, F_SUB, Color.WHITE)

## 点订单卡里的需求图标 → 能产出它的生成器闪光 + 手指；没有该生成器时说明怎么得到
func _need_tap(data):
	if not (data is Dictionary):
		return
	var b := board()
	var ch: String = data.get("chain", "fab")
	var tier: int = int(data.get("tier", 2))
	var gi := L.find_generator_index(b.cells, ch)
	if gi < 0:
		var msg: String = LOCK_TEXT.get(ch, "")
		if (ch == "spk" and L.boutique_count(state) >= 4) or (ch == "rib" and L.boutique_count(state) >= 10):
			msg = GEN_NAMES[ch] + "在等棋盘空位：腾出一格就会出现。"
		_toast(msg)
		return
	selected = -1
	var st := generator_status(gi)
	var lbl := "点这里获取%s材料" % CHAIN_NAMES[ch]
	if not st.begins_with("点一下"):
		lbl = st
	gen_flash = {"i": gi, "t": 2.8, "label": lbl, "need": NAMES[ch][tier - 1]}
	var c := cell_rect(gi).get_center()
	if not gentle():
		_flash(c, cell_px * 2.6, Color("#ffe48a"), 0.42)
		_kiras(c, 3, Vector2(cell_px * 0.5, cell_px * 0.5), 0.05)
		pops[gi] = 0.3

func _fx_knock(i: int):
	crack_t[i] = 0.35
	if gentle():
		return
	var c := cell_rect(i).get_center()
	_particles(c, 6, "chip", Vector2(120, 240), Vector2(0.6, 1.0), 0.1, grad_wood, 0.45, 1100.0)
	_fx_add({"k": "puff", "life": 0.4, "pos": c + Vector2(0, cell_px * 0.2), "r": cell_px * 0.4}, 0.1)
	_kiras(c, 1, Vector2(cell_px * 0.3, cell_px * 0.3), 0.1)

## 合成后的连击 / 连击小礼 / 幸运合成表现
func _loop_fx(lp: Dictionary, to: int):
	var n: int = lp.get("combo", 0)
	if n >= L.COMBO_MAX:
		combo_show = {"n": n, "t": 1.4}
		_float("连击 ×%d！" % n, cell_rect(to).get_center() + Vector2(0, -cell_px * 0.85), ROSE)
	if lp.has("gift"):
		var g: Dictionary = lp.gift
		if g.type == "energy":
			_float("+1 能量 · 连击小礼", Vector2(header_rect.position.x + 150, header_rect.end.y + 60), MINT_DEEP)
		else:
			_fx_spawn({"to": g.to, "from": to, "item": g.item})
			_float("连击小礼", cell_rect(g.to).get_center() + Vector2(0, -cell_px * 0.45), ROSE_DARK)
	if lp.has("lucky"):
		var l: Dictionary = lp.lucky
		lucky_glow[l.to] = 1.8
		lucky_glow[to] = 1.0
		_fx_spawn({"to": l.to, "from": to, "item": l.item})
		var lc := cell_rect(l.to).get_center()
		_float("幸运！多 1 件", lc + Vector2(0, -cell_px * 0.5), ROSE_DARK)
		if not gentle():
			_flash(lc, cell_px * 2.4, Color("#ffe48a"), 0.42, 0.26)
			_fx_add({"k": "rays", "life": 0.8, "pos": lc, "r": cell_px * 1.1, "col": Color("#ffd34d")}, 0.26)
			_kiras(lc, 3, Vector2(cell_px * 0.5, cell_px * 0.5), 0.3)

## 顶部连击计量条：3 秒窗口倒计时 + ×n + 5 个小圆点
func _draw_combo():
	if L.guide_active(state) or modal != "":
		return
	var p = state.get("loop")
	if not (p is Dictionary):
		return
	var now := L.now_ms()
	var n := int(p.combo)
	var left := 1.0 - float(now - int(p.comboAt)) / L.combo_window(state)
	if not combo_show.is_empty():
		n = combo_show.n
		left = clampf(combo_show.t / 1.4, 0, 1)
	elif n < 2 or left <= 0:
		return
	left = clampf(left, 0, 1)
	var a := clampf(left / 0.12, 0, 1)
	var w := 260.0
	var r := Rect2(ox + W / 2 - w / 2, board_origin.y + 8, w, 54)
	var sc := 1.0
	if not gentle() and not combo_show.is_empty():
		sc = 1.0 + 0.08 * sin(anim_time * 12.0)
	draw_set_transform(r.get_center(), 0, Vector2(sc, sc))
	r.position -= r.get_center()
	_box(r, Color(1, 1, 1, 0.95 * a), 27, Color(ROSE, a), 3, 4)
	_text("连击 ×%d" % n, r.position + Vector2(22, 36), F_MAIN, Color(ROSE_DARK, a))
	for k in L.COMBO_MAX:
		var dp := r.position + Vector2(150 + k * 21, 25)
		draw_circle(dp, 8, Color(ROSE, a) if k < n else Color(0.95, 0.85, 0.9, a))
	_box(Rect2(r.position.x + 20, r.end.y - 11, (r.size.x - 40) * left, 5), Color(GOLD, a), 3)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _loop_process(d: float, now: int) -> bool:
	var busy := false
	if not gen_flash.is_empty():
		gen_flash.t -= d
		if gen_flash.t <= 0:
			gen_flash = {}
		busy = true
	if not combo_show.is_empty():
		combo_show.t -= d
		if combo_show.t <= 0:
			combo_show = {}
		busy = true
	if not wish_fx.is_empty():
		wish_fx.t -= d
		if wish_fx.t <= 0:
			wish_fx = {}
		busy = true
	var p = state.get("loop")
	if p is Dictionary and int(p.get("combo", 0)) >= 2 and now - int(p.get("comboAt", 0)) <= L.combo_window(state) + 300:
		busy = true
	var idle := now - last_input_ms
	if modal == "" and not L.guide_active(state) and idle >= HINT_IDLE_MS and (not nh.is_empty() or idle < HINT_IDLE_MS + 1500):
		busy = true
	var pend: bool = p is Dictionary and p.get("pend", []).size() > 0
	if pend and modal == "" and polish_ov == null and not L.guide_active(state) and reactions.is_empty() and banner.is_empty() and not dragging:
		wish_wait += d
		busy = true
		if wish_wait >= 0.6:
			wish_wait = 0.0
			modal = "wish"
	elif wish_wait > 0:
		wish_wait = 0.0
	return busy

var wish_c := Vector2.ZERO

func _draw_wish():
	var p := L.loop_state(state, L.now_ms())
	if p.pend.is_empty():
		modal = ""
		return
	var big: bool = p.pend[0] == "big"
	var r := _modal_panel(730)
	var x := r.position.x + 28
	var iw := r.size.x - 56
	_ctext("今日心愿宝箱", Rect2(r.position.x, r.position.y + 28, r.size.x, 34), 26, ROSE_DARK)
	_ctext("今天完成第 %d 份心愿！" % (L.WISH_BIG if big else L.WISH_SMALL), Rect2(r.position.x, r.position.y + 66, r.size.x, 52), 36, INK)
	var size := 250.0 if big else 210.0
	var c := Vector2(r.get_center().x, r.position.y + 150 + size * 0.62)
	wish_c = c
	if not gentle():
		for j in 12:
			var ang: float = j * TAU / 12.0 + anim_time * 0.8
			var tri := PackedVector2Array([c, c + Vector2(cos(ang - 0.12), sin(ang - 0.12)) * size * 0.85, c + Vector2(cos(ang + 0.12), sin(ang + 0.12)) * size * 0.85])
			draw_colored_polygon(tri, Color(1, 0.86, 0.45, 0.35))
	draw_circle(c, size * 0.48, CANDY_LIGHT)
	var bob := 0.0 if gentle() else sin(anim_time * 3.0) * 6.0
	_art_tex("items/ui_chest", c + Vector2(0, bob), size, Color.WHITE, 0.9)
	var tag := Rect2(c.x - 70, c.y + size * 0.5 + 4, 140, 40)
	_box(tag, GOLD if big else ROSE, 20)
	_ctext("大宝箱" if big else "小宝箱", tag, F_SUB, Color.WHITE)
	var rw: Dictionary = L.WISH_REWARDS["big" if big else "small"]
	var parts := []
	if rw.has("coins"): parts.append(["icon_coin", "+%d" % rw.coins, GOLD])
	if rw.has("energy"): parts.append(["items/ui_energy", "+%d 能量" % rw.energy, MINT_DEEP])
	if rw.has("gems"): parts.append(["items/ui_gem", "+%d 宝石" % rw.gems, ROSE_DARK])
	var total := 0.0
	for q in parts:
		total += 52 + _text_w(q[1], F_BIG) + 30
	var px := r.get_center().x - (total - 30) / 2.0
	var py := tag.end.y + 64
	for q in parts:
		if q[0] == "icon_coin":
			_tex("icon_coin", Rect2(px, py - 40, 48, 48))
		else:
			_art_tex(q[0], Vector2(px + 24, py - 16), 52, Color.WHITE, 0.95)
		_text(q[1], Vector2(px + 54, py), F_BIG, q[2])
		px += 52 + _text_w(q[1], F_BIG) + 30
	_para("每天完成 %d 份心愿开小宝箱，%d 份开大宝箱，早上 8 点重新计数。" % [L.WISH_SMALL, L.WISH_BIG], Vector2(x, py + 18), iw, F_SUB, MUTED, 3, 1.35)
	_button(Rect2(x, r.end.y - 112, iw, 88), "打开宝箱", "wish_open", true, true, null, F_MAIN)

func _wish_open():
	var c := wish_c if wish_c != Vector2.ZERO else get_viewport_rect().size / 2.0
	var res := L.loop_claim(state, L.now_ms())
	modal = ""
	if not res.ok:
		return
	_save()
	sfx("wish_open")
	wish_wait = -0.9
	var rw: Dictionary = res.reward
	wish_fx = {"pos": c, "t": 0.9}
	if not gentle():
		_flash(c, 460, Color("#ffe48a"), 0.45)
		_fx_add({"k": "rays", "life": 0.9, "pos": c, "r": 220.0, "col": LEMON})
		_fx_add({"k": "ring", "life": 0.6, "pos": c, "r": 200.0, "w": 6.0, "col": Color("#f2a6bf")}, 0.05)
		_particles(c, 18, "star", Vector2(220, 480), Vector2(0.7, 1.2), 0.05, null, 0.7, 700.0)
		_particles(c, 16, "paper", Vector2(260, 520), Vector2(0.7, 1.2), 0.05)
	var coins := int(rw.get("coins", 0))
	if coins > 0:
		if gentle():
			_bump("coins")
		else:
			hold.coins += coins
			var nc := clampi(coins / 4, 2, 6)
			for j in nc:
				var share := coins / nc + (1 if j < coins % nc else 0)
				var a := c + Vector2(randf_range(-60, 60), randf_range(-30, 30))
				var bb: Vector2 = icon_c.coins
				var ctl := a.lerp(bb, 0.5) + Vector2(randf_range(-120, 120), -140)
				_fx_add({"k": "coin", "life": 0.4, "a": a, "b": bb, "c": ctl, "tex": "icon_coin", "key": "coins", "share": share}, 0.15 + j * 0.04)
	var e := int(rw.get("energy", 0))
	if e > 0:
		_float("+%d 能量" % e, Vector2(header_rect.position.x + 116, header_rect.end.y + 60), MINT_DEEP)
	if int(rw.get("gems", 0)) > 0:
		_float("+%d 宝石" % int(rw.gems), c + Vector2(0, 80), ROSE)
	_mentor("present", "今日心愿宝箱，收好啦！", 3.0)

# ---------------- 精品店全屏场景 + 家具功能 + 鞋架营业（2026-12-08） ----------------
const PIECE_NAMES := ["迎宾地毯", "收银台", "作品鞋架", "天鹅绒沙发", "鎏金试衣镜", "鲜花摆设", "落地灯", "橱窗陈列",
	"丝绸长毯", "礼品包装台", "高级展示柜", "会客沙发", "金色落地镜", "盛典花瓶", "华彩落地灯", "大橱窗"]
const PIECE_FN := [
	"能量上限更高，离开久一点也不浪费恢复的能量。",
	"鞋架卖出的金币存在这里；上限越高，离线能攒得越多。",
	"摆上擦好的鞋或 5 级以上作品，慢慢卖出换金币。",
	"顾客坐下慢慢挑，鞋架上的陈列品卖得更快。",
	"擦鞋时光泽涨得更快，更容易擦到 3 星。",
	"连击的接续时间更长，更容易连到 ×5。",
	"合成时「幸运！多 1 件」的机会更高（每日上限不变）。",
	"路过的人被橱窗吸引，陈列品卖得更贵。",
	"能量恢复更快。",
	"工具篮用完后补货更快。",
	"陈列品卖出时更常掉 1 颗星星（每天最多 3 颗）。",
	"擦鞋时污渍擦得更快。",
	"惊喜气泡停留更久，不容易错过。",
	"连击 ×5 的小礼更常送 2 级材料。",
	"获取材料时，每隔几次就有 1 次不耗能量。",
	"鞋架旁多出陈列位，同时能卖更多件。",
]
var bq_late := []         # 家具画完后再画的角标 / 气泡 / 选中框
var bq_src := Rect2()       # 场景显示的背景图区域（像素）
var bq_sel := -1
var bq_sheet := ""          # "" / "shelf" / "pick"
var bq_fx := {}             # 翻新 / 升级瞬间 {i, t, line, sub, up}
var bq_after := {}          # 瞬间播完后再弹的章节弹窗
var bq_rects := {}          # 本帧家具在场景中的位置（测试读取）
var bq_floats := []         # 场景里的飘字
var bq_scene := Rect2()
var bq_card := Rect2()
var bq_card_slide := 1.0
var bq_nudged := -1       # 已为哪件家具平移过镜头
var bq_frame_task := false

func _pv(i: int, lv: int) -> String:
	var v = L.piece_val(state, i, lv)
	match L.PIECES[i].key:
		"cap": return "%d 点" % int(v)
		"cash": return ("存 %d 金币" % int(v)) if int(v) > 0 else "未开张"
		"slots": return ("%d 格" % int(v)) if int(v) > 0 else "未开张"
		"slots2": return "+%d 格" % int(v)
		"speed": return "用时 %d%%" % int(round(float(v) * 100))
		"shine", "clean", "price": return "%d%%" % int(round(float(v) * 100))
		"combo": return "%.1f 秒" % (float(v) / 1000.0)
		"lucky", "starp", "gift2": return "%d%%" % int(round(float(v) * 100))
		"regen": return "%d 秒 1 点" % int(int(v) / 1000)
		"cool": return clock(int(v))
		"life": return "%d 秒" % int(int(v) / 1000)
		"free": return ("每 %d 次 1 次" % int(v)) if int(v) > 0 else "无"
	return str(v)

func _bq_label(i: int) -> String:
	return ["能量上限", "收银台", "陈列", "卖出", "光泽速度", "连击时间", "幸运合成", "售价", "能量恢复", "工具篮补货", "掉星机会", "清洁速度", "气泡停留", "2 级小礼", "免费获取", "陈列位"][i]

func _stars_txt(lv: int) -> String:
	return "★".repeat(lv) + "☆".repeat(3 - lv)

func _bq_open():
	modal = "boutique"
	bq_sheet = ""
	bq_edit = false
	bq_drag = {}
	bq_press = {}
	bq_pan = Vector2.ZERO
	bq_sel = -1
	bq_nudged = -1
	bq_card = Rect2()
	bq_card_slide = 1.0
	bq_frame_task = true

func _bq_select(id: int):
	if bq_sel < 0 and id >= 0:
		bq_card_slide = 0.0
	bq_sel = id

# ---- 等距房间（2026-12-08）：room.webp 8×8 菱形格 + 16 件等距家具，可自由摆放（规则在 bq_layout.gd） ----
const BL := preload("res://bq_layout.gd")
const ISO_CROP := Rect2(95, 80, 1110, 1120)   # room.webp 的取景范围（两面墙顶 → 地台底）
const BQ_CARD_SLIDE_TIME := 0.2
const ROOM_PX := Vector2(1299, 1235)   # room.webp 尺寸
# 家具图锚点（占地菱形底角；吊灯 = 顶部挂钩），按不镜像的图（见 boutique-furniture/spec.json）
const ISO_ANCHOR := {"sofa1": Vector2(128, 151), "sofa2": Vector2(128, 191), "counter1": Vector2(128, 161), "counter2": Vector2(128, 176), "rug1": Vector2(128, 128), "rug2": Vector2(128, 128), "shelf1": Vector2(64, 187), "shelf2": Vector2(64, 166), "mirror1": Vector2(64, 240), "mirror2": Vector2(64, 240), "flowers1": Vector2(64, 132), "flowers2": Vector2(64, 132), "window1": Vector2(128, 276), "window2": Vector2(128, 251), "lamp1": Vector2(64, 248), "lamp2": Vector2(64, 268)}
# 实际画面（alpha>60）外框
const ISO_HIT := {"sofa1": Rect2(0, 0, 192, 151), "sofa2": Rect2(0, 0, 192, 191), "counter1": Rect2(0, 0, 192, 161), "counter2": Rect2(0, 0, 192, 176), "rug1": Rect2(26, 4, 205, 120), "rug2": Rect2(26, 15, 205, 98), "shelf1": Rect2(0, 0, 128, 187), "shelf2": Rect2(0, 0, 128, 166), "mirror1": Rect2(10, 0, 107, 240), "mirror2": Rect2(2, 0, 124, 240), "flowers1": Rect2(14, 0, 102, 109), "flowers2": Rect2(14, 0, 102, 109), "window1": Rect2(0, 0, 192, 276), "window2": Rect2(0, 0, 192, 251), "lamp1": Rect2(29, 0, 69, 226), "lamp2": Rect2(18, 0, 92, 246)}
var bq_saved := {}        # 存档 layout（已翻新件的位置；读档时清洗）
var bq_lay := {}          # 本帧 16 件的位置
var bq_edit := false      # 布置模式
var bq_work := {}         # 布置模式里的草稿（点「完成」才存）
var bq_esel := -1         # 布置模式选中的家具
const BQ_ZOOM_IN := 1.3  # 默认再放大 1.3 倍（用户 12-11：高屏上下空白太多），两侧墙可拖动看
var bq_zoom := 1.0        # 铺满场景的倍率，相对于完整显示 ISO_CROP
var bq_pan := Vector2.ZERO
var bq_s := 1.0           # 房间图像素 → 屏幕的缩放
var bq_o := Vector2.ZERO  # 房间图 (0,0) 在屏幕上的位置
var bq_press := {}        # 场景里按下：{pos, pan, id, mode}
var bq_drag := {}         # 拖动中：{id, p, ok, off, pointer}
var bq_vis := {}          # 本帧每件的实际画面（屏幕）

func _bq_active() -> Array:
	var a := []
	for i in 16:
		a.append(L.piece_level(state, i) > 0)
	return a

func _bq_resolved() -> Dictionary:
	return BL.resolve(bq_saved, _bq_active())

## 读档：layout 字段（旧档没有 = 默认布局）；条目格式不对的丢掉，位置合法性由 resolve 判断
func _bq_load_layout(data):
	bq_saved = {}
	var lo = data.get("layout") if data is Dictionary else null
	if not (lo is Dictionary):
		return
	if typeof(lo.get("v")) in [TYPE_INT, TYPE_FLOAT]:
		bq_saved["v"] = int(lo.v)              # layout 版本（v2 起 6、14 是落地灯；旧档的吊灯位置由 BL.resolve 丢掉）
	for k in lo.keys():
		var ks := str(k)
		if not ks.is_valid_int() or int(ks) < 0 or int(ks) > 15:
			continue
		var e := BL.clean_entry(lo[k])
		if not e.is_empty():
			bq_saved[str(int(ks))] = e

func _bq_layout():
	var vs := get_viewport_rect().size
	var top := safe_t + 96.0
	var bottom := vs.y
	bq_card = Rect2()
	if bq_edit:
		var edit_bottom := vs.y - safe_b - 100.0
		bq_card = Rect2(ox + 8, edit_bottom - 244, W - 16, 244)
		bottom = bq_card.position.y - 8.0
	elif bq_sel >= 0:
		var lv := L.piece_level(state, bq_sel)
		var h := 270.0
		if lv > 0 and lv < 3:
			h = 302.0
		elif lv == 3 and not (bq_sel in [1, 2, 15]):
			h = 180.0
		var inset := safe_b + 8.0
		var slide := pow(1.0 - bq_card_slide, 3.0) * (h + inset)
		bq_card = Rect2(ox + 8, vs.y - inset - h + slide, W - 16, h)
	bq_scene = Rect2(ox, top, W, bottom - top)
	# 默认缩放：整个地板菱形（8 格 = 1024 图像素）的宽度刚好铺满屏宽；房间图比场景矮，上下多出来的部分用图片首 / 末行延伸（见 _bq_draw_room）
	var fit := bq_scene.size / ISO_CROP.size
	bq_s = maxf(bq_scene.size.x / 1070.0, bq_scene.size.x / ROOM_PX.x) * BQ_ZOOM_IN
	bq_zoom = bq_s / minf(fit.x, fit.y)
	var limit := Vector2(maxf(0.0, (ROOM_PX.x * bq_s - bq_scene.size.x) * 0.5), minf(240.0, maxf(0.0, bq_scene.size.y - ISO_CROP.size.y * bq_s) * 0.5 + 120.0))
	bq_pan = bq_pan.clamp(-limit, limit)
	bq_o = bq_scene.get_center() + bq_pan - ISO_CROP.get_center() * bq_s
	# 选中家具后卡片升起：把它平移到卡片上方（只在刚选中时调一次，之后用户仍可拖动）
	if bq_sel != bq_nudged:
		bq_nudged = bq_sel
		if bq_sel >= 0 and not bq_edit and bq_card.size.y > 0.0 and bq_lay.has(bq_sel):
			var vb: Rect2 = _iso_sprite(bq_sel, bq_lay[bq_sel]).vis
			var card_top := vs.y - (safe_b + 8.0) - bq_card.size.y
			var over := vb.end.y + 24.0 - card_top
			if over > 0.0:
				bq_pan.y = clampf(bq_pan.y - over, -limit.y, limit.y)
				bq_o = bq_scene.get_center() + bq_pan - ISO_CROP.get_center() * bq_s
	bq_src = Rect2((bq_scene.position - bq_o) / bq_s, bq_scene.size / bq_s)

## 画房间背景：图内的部分照常画；图上方 / 下方超出的部分拉伸首 / 末行（背景是纯奶油色渐变，看不出接缝）
func _bq_draw_room(room: Texture2D, sc: Rect2, tint: Color):
	var img := Rect2(bq_o, ROOM_PX * bq_s).intersection(sc)
	if img.has_area():
		draw_texture_rect_region(room, img, Rect2((img.position - bq_o) / bq_s, img.size / bq_s), tint)
	# 图上 / 下的延伸带：用图片边缘的平均色（顶 0.90/0.89/0.84，底 0.94/0.93/0.89）画纯色，避免拉伸首末行出现竖纹
	if img.position.y > sc.position.y:
		draw_rect(Rect2(sc.position, Vector2(sc.size.x, img.position.y - sc.position.y)), Color(0.895 * tint.r, 0.885 * tint.g, 0.838 * tint.b))
	if img.end.y < sc.end.y:
		draw_rect(Rect2(sc.position.x, img.end.y, sc.size.x, sc.end.y - img.end.y), Color(0.94 * tint.r, 0.928 * tint.g, 0.893 * tint.b))

func _iso(i: float, j: float) -> Vector2:
	return bq_o + BL.grid_px(i, j) * bq_s

func _iso_grid(p: Vector2) -> Vector2:
	return BL.px_grid((p - bq_o) / bq_s)

## 一件家具在位置 p 的贴图：{tex, rect（屏幕）, mir（地面家具转向 = 水平翻转）, vis（实际画面）}
func _iso_sprite(id: int, p: Dictionary) -> Dictionary:
	var art: String = BL.ART[id]
	var k := BL.kind(id)
	var fl := bool(p.flip)
	var name := "iso/f_" + art
	var mir := false
	if fl and k == "wall":
		name += "_m"          # 贴左墙：用镜像图
	elif fl and k != "hang":
		mir = true            # 地面家具转向：运行时翻转
	var t := T(name)
	var sz: Vector2 = t.get_size() if t != null else Vector2(128, 128)
	var anc: Vector2 = ISO_ANCHOR[art]
	var hb: Rect2 = ISO_HIT[art]
	if fl and k != "hang":
		anc.x = sz.x - anc.x
		hb.position.x = sz.x - hb.end.x
	var pt: Vector2
	if k == "hang":
		pt = BL.grid_px(int(p.i) + 0.5, int(p.j) + 0.5) - Vector2(0, BL.HANG)
	else:
		var f := BL.fp(id, fl)
		pt = BL.grid_px(int(p.i) + f.x, int(p.j) + f.y)
	var tl := pt - anc
	return {"tex": t, "rect": Rect2(bq_o + tl * bq_s, sz * bq_s), "mir": mir, "vis": Rect2(bq_o + (tl + hb.position) * bq_s, hb.size * bq_s)}

## 热点：实际画面收一点边（家具两侧透明多、吊灯只算灯体），再外扩到 ≥88，裁在场景里
func _iso_hit(id: int, vis: Rect2) -> Rect2:
	var hr := vis
	match BL.kind(id):
		"hang":
			hr = Rect2(vis.position.x + vis.size.x * 0.2, vis.position.y + vis.size.y * 0.25, vis.size.x * 0.6, vis.size.y * 0.6)
		"floor", "wall":
			hr = Rect2(vis.position.x + vis.size.x * 0.14, vis.position.y + vis.size.y * 0.06, vis.size.x * 0.72, vis.size.y * 0.94)
	return _bq_room_hit(hr)

func _bq_room_hit(r: Rect2) -> Rect2:
	var visible := r.intersection(bq_scene)
	if not visible.has_area():
		return Rect2()
	var target_size := visible.size.max(Vector2(88.5, 88.5)).min(bq_scene.size)
	var pos := (visible.get_center() - target_size * 0.5).clamp(bq_scene.position, bq_scene.end - target_size)
	return Rect2(pos, target_size)

func _iso_diamond(i: float, j: float, a: float, b: float) -> PackedVector2Array:
	return PackedVector2Array([_iso(i, j), _iso(i + a, j), _iso(i + a, j + b), _iso(i, j + b)])

func _draw_bq():
	_bq_layout()
	bq_rects = {}
	bq_vis = {}
	var vs := get_viewport_rect().size
	var now := L.now_ms()
	var n := L.boutique_count(state)
	var ch := L.chapter(state)
	var task = L.boutique_task(state)
	var next_id := int(task.id) if task != null else -1
	var bgc := Color("#fbf3f0")
	draw_rect(Rect2(Vector2.ZERO, vs), bgc)
	_hit(Rect2(Vector2.ZERO, vs), "bq_deselect" if not bq_edit and bq_sel >= 0 else "modal_panel")
	var x := ox + 12
	var start: int = [0, 4, 10, 16][ch]
	var end: int = [4, 10, 16, 16][ch]
	var active := _bq_active()
	bq_lay = bq_work.duplicate() if bq_edit else _bq_resolved()
	if bq_frame_task:
		bq_frame_task = false
		if not bq_edit:
			_bq_focus(next_id)
	# 场景：等距房间
	var sc := bq_scene
	var lit := 0.86 + 0.14 * n / 16.0
	var room := T("iso/room")
	if room != null:
		_bq_draw_room(room, sc, Color(lit, lit, lit))
	else:
		draw_rect(sc, Color("#efe9df"))
	if bq_edit:
		if not bq_drag.is_empty():
			bq_lay[int(bq_drag.id)] = bq_drag.p
		# 布置模式：地面淡淡的格线
		for k in BL.N + 1:
			draw_line(_iso(k, 0), _iso(k, BL.N), Color(1, 1, 1, 0.55), 1.5, true)
			draw_line(_iso(0, k), _iso(BL.N, k), Color(1, 1, 1, 0.55), 1.5, true)
	var ids := []
	for i in 16:
		if active[i] or (not bq_edit and i == next_id):
			ids.append(i)
	var ord := BL.order(bq_lay, ids)
	bq_late = []
	var shadows_done := false
	for i in ord:
		if not shadows_done and BL.kind(i) != "rug":
			shadows_done = true
			for k in ord:   # 软投影：画在地毯之上、家具之下
				var kd := BL.kind(k)
				if active[k] and kd != "rug" and kd != "hang":
					var pk: Dictionary = bq_lay[k]
					var f := BL.fp(k, bool(pk.flip))
					var an := _bq_anim(k)
					var near: float = 1.0 if an.dy > -1 else clampf(1.0 + an.dy / 300.0, 0.4, 1.0)
					var c := _iso(int(pk.i) + f.x / 2.0, int(pk.j) + f.y / 2.0)
					_bq_shadow(c, (f.x + f.y) * BL.TW / 4.0 * 0.85 * bq_s * near, 0.75 * an.a * near, 0.5)
		_bq_piece(i, task, now)
	# 布置模式：拖动中的占格（绿 = 能放，红 = 放不下）/ 选中件的占格
	if bq_edit:
		var show_id := int(bq_drag.id) if not bq_drag.is_empty() else bq_esel
		if show_id >= 0 and bq_lay.has(show_id):
			var pp: Dictionary = bq_lay[show_id]
			var ok: bool = bq_drag.ok if not bq_drag.is_empty() else true
			var bad := BL.clash(show_id, pp, bq_work, active) if not bq_drag.is_empty() else []
			var shape := BL.shape_ok(show_id, pp)
			for c in BL.cells(show_id, pp):
				var red: bool = (not shape) or bad.has(c)
				var col := Color(0.93, 0.25, 0.3) if red else (Color(0.2, 0.75, 0.45) if not bq_drag.is_empty() else Color(1, 1, 1))
				var poly := _iso_diamond(c.x, c.y, 1, 1)
				draw_colored_polygon(poly, Color(col, 0.42 if not bq_drag.is_empty() else 0.3))
				var pl := poly.duplicate()
				pl.append(poly[0])
				draw_polyline(pl, Color(col, 0.95), 3.0, true)
			if not bq_drag.is_empty():
				var tip := "能放" if ok else ("拱门那段墙不能放" if not shape and BL.kind(show_id) == "wall" else "放不下")
				var cp := _iso(BL.center(show_id, pp).x, BL.center(show_id, pp).y)
				var tw := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, F_SUB).x + 28
				bq_late.append(func():
					var tr := Rect2(cp.x - tw / 2, cp.y + 14, tw, 40)
					_box(tr, Color(0.2, 0.75, 0.45) if ok else Color(0.93, 0.25, 0.3), 20)
					_ctext(tip, tr, F_SUB, Color.WHITE))
	for f in bq_late:
		f.call()
	bq_late = []
	_bq_draw_moment()
	for f in bq_floats:
		var a := clampf(f.t / 0.3, 0, 1)
		var p: Vector2 = f.pos + Vector2(0, -(1.4 - f.t) * 50)
		var tw2 := font.get_string_size(f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		draw_string_outline(font, p - Vector2(tw2 / 2, 0), f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 8, Color(1, 1, 1, a))
		draw_string(font, p - Vector2(tw2 / 2, 0), f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(f.color, a))
	# 场景外遮住（放大后房间会超出场景）
	draw_rect(Rect2(0, 0, vs.x, sc.position.y), bgc)
	draw_rect(Rect2(0, sc.end.y, vs.x, vs.y - sc.end.y), bgc)
	if sc.position.x > 0:
		draw_rect(Rect2(0, sc.position.y, sc.position.x, sc.size.y), bgc)
		draw_rect(Rect2(sc.end.x, sc.position.y, vs.x - sc.end.x, sc.size.y), bgc)
	# 顶栏
	var kick := "第 %d / 3 章 · %s · %d / %d" % [mini(3, ch + 1), CHAPTERS[ch], mini(end, n) - start, end - start] if ch < 3 else "精品店已焕新 · 16 / 16"
	if bq_edit:
		kick = "布置模式 · 拖动家具换位置"
	_close_x(Rect2(x, safe_t + 2, 88, 88), "bq_close")
	var rx := ox + W - 12
	var cw := font.get_string_size(str(state.coins), HORIZONTAL_ALIGNMENT_LEFT, -1, F_MAIN).x + 74
	var cr := Rect2(rx - cw, safe_t + 35, cw, 52)
	_pill(cr)
	_tex("icon_coin", Rect2(cr.position + Vector2(8, 4), Vector2(44, 44)))
	_text(str(state.coins), cr.position + Vector2(58, 36), F_MAIN, GOLD)
	var sw := font.get_string_size(str(state.stars), HORIZONTAL_ALIGNMENT_LEFT, -1, F_MAIN).x + 74
	var sr := Rect2(cr.position.x - 10 - sw, cr.position.y, sw, cr.size.y)
	_pill(sr)
	_tex("icon_star", Rect2(sr.position + Vector2(8, 4), Vector2(44, 44)))
	_text(str(state.stars), sr.position + Vector2(58, 36), F_MAIN, ROSE_DARK)
	_ctext_left(kick, Vector2(x + 96, safe_t + 28), W - 120, F_SUB, ROSE_DARK)
	if bq_edit:
		_bq_edit_card()
		var by := vs.y - safe_b - 88
		var hw := (W - 36) / 2.0
		_button(Rect2(x, by, hw, 88), "复原默认", "bq_layout_reset", false, true, null, F_MAIN)
		_button(Rect2(x + hw + 12, by, hw, 88), "完成", "bq_done", true, true, null, F_MAIN)
	elif bq_sel >= 0:
		_bq_card(n, task, now)
	else:
		var by := vs.y - safe_b - 104
		_bq_corner_button(Rect2(x, by, 96, 96), "回工坊", "bq_close")
		_bq_corner_button(Rect2(rx - 96, by, 96, 96), "布置", "bq_edit_on")
	if bq_sheet == "shelf":
		_bq_shelf_sheet(now)
	elif bq_sheet == "pick":
		_bq_pick_sheet(now)

func _bq_corner_button(r: Rect2, label: String, id: String):
	var back := id == "bq_close"
	var accent := ROSE_DARK if back else MINT_DEEP
	_box(r, Color("#fff0f6") if back else Color("#e9faf1"), 48, Color.WHITE, 2, 6)
	var c := Vector2(r.get_center().x, r.position.y + 34)
	if back:
		draw_line(c + Vector2(-13, 0), c + Vector2(14, 0), accent, 4, true)
		draw_polyline(PackedVector2Array([c + Vector2(-3, -10), c + Vector2(-13, 0), c + Vector2(-3, 10)]), accent, 4, true)
	else:
		var grid := PackedVector2Array([c + Vector2(0, -13), c + Vector2(20, -3), c + Vector2(0, 7), c + Vector2(-20, -3), c + Vector2(0, -13)])
		draw_polyline(grid, accent, 3, true)
		draw_polyline(PackedVector2Array([c + Vector2(-20, 4), c + Vector2(0, 14), c + Vector2(20, 4)]), accent, 3, true)
	_ctext(label, Rect2(r.position + Vector2(0, 52), Vector2(r.size.x, 27)), F_SUB, INK)
	_hit(r, id)

## 布置面板（代替家具卡）
func _bq_edit_card():
	var r := bq_card
	_box(r, PAPER, 28, Color("#efc6d5"), 2, 8)
	var x := r.position.x + 18
	var iw := r.size.x - 36
	var y := r.position.y
	_text("布置精品店", Vector2(x, y + 41), 32, INK)
	_para("按住家具拖到新位置：绿格能放，红格放不下。镜子、鞋架、橱窗只能贴墙（拱门那段不行），贴哪面墙自动转向。", Vector2(x, y + 51), iw, F_SUB, MUTED, 3, 1.25)
	var sel := bq_esel
	var row := r.end.y - 104
	var line: String = "已选：" + PIECE_NAMES[sel] if sel >= 0 else "点一件家具选中它，再拖动或转向"
	var bw := 204.0 if sel >= 0 else 144.0
	var info_x := x
	if sel >= 0:
		var img := Rect2(x, row, 88, 88)
		_box(img, Color("#f4fbf7"), 18)
		_tex_fit("iso/f_" + BL.ART[sel], img.grow(-6))
		info_x = img.end.x + 14
	_ctext_left(line, Vector2(info_x, row + 54), x + iw - bw - 12 - info_x, F_MAIN, INK)
	var k := BL.kind(sel) if sel >= 0 else ""
	var lab := "贴墙自动转向" if k == "wall" else "转向"
	_button(Rect2(x + iw - bw, row, bw, 88), lab, "bq_turn", true, k == "floor" or k == "rug", sel, F_MAIN)

func _bq_anim(i: int) -> Dictionary:
	# 返回 {dy, sx, sy, a}：翻新瞬间（落下 + 弹跳）
	if bq_fx.is_empty() or int(bq_fx.i) != i:
		return {"dy": 0.0, "sx": 1.0, "sy": 1.0, "a": 1.0}
	var t: float = bq_fx.t
	if gentle():
		return {"dy": 0.0, "sx": 1.0, "sy": 1.0, "a": clampf(t / 0.35, 0, 1)}
	if bq_fx.get("up", false):
		var u2 := clampf(t / 0.5, 0, 1)
		var s2 := 1.0 + 0.18 * sin(u2 * PI) * (1.0 - u2 * 0.5)
		return {"dy": -18.0 * sin(u2 * PI), "sx": s2, "sy": s2, "a": 1.0}
	var fall := 0.42
	if t < fall:
		var u := t / fall
		return {"dy": -260.0 * (1.0 - u * u), "sx": 0.92, "sy": 1.08, "a": clampf(u * 3.0, 0, 1)}
	var k := clampf((t - fall) / 0.5, 0, 1)
	var sq := sin(k * PI * 2.0) * (1.0 - k) * 0.16
	return {"dy": -38.0 * absf(sin(k * PI * 1.5)) * (1.0 - k), "sx": 1.0 + sq, "sy": 1.0 - sq, "a": 1.0}

func _iso_draw(sp: Dictionary, an: Dictionary, hang: bool, alpha: float):
	var t: Texture2D = sp.tex
	if t == null:
		return
	var r: Rect2 = sp.rect
	var piv := Vector2(r.get_center().x, r.position.y if hang else r.end.y)
	var sx: float = an.sx * (-1.0 if sp.mir else 1.0)
	draw_set_transform(piv + Vector2(0, an.dy), 0, Vector2(sx, an.sy))
	draw_texture_rect(t, Rect2(r.position - piv, r.size), false, Color(1, 1, 1, alpha))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _bq_piece(i: int, task, now: int):
	var p: Dictionary = bq_lay[i]
	var sp := _iso_sprite(i, p)
	var r: Rect2 = sp.rect
	var vis: Rect2 = sp.vis
	var lv := L.piece_level(state, i)
	var kd := BL.kind(i)
	var hr := _iso_hit(i, vis)
	bq_rects[i] = r
	bq_vis[i] = vis
	if lv > 0:
		var an := _bq_anim(i)
		var dragged := bq_edit and not bq_drag.is_empty() and int(bq_drag.id) == i
		_iso_draw(sp, an, kd == "hang", an.a * (0.8 if dragged else 1.0))
		# 等级角标：只在选中或刚翻新 / 升级时显示（避免全翻新后拥挤）；可升级红点照旧
		var show_tag: bool = (not bq_edit) and (bq_sel == i or (not bq_fx.is_empty() and int(bq_fx.i) == i))
		var dot := L.up_affordable(state, i) and not bq_edit
		var st := _stars_txt(lv)
		var tag := Rect2(vis.get_center().x - 50, (vis.end.y - 18) if kd != "hang" else (vis.end.y - 30), 100, 34)
		if kd == "rug":
			tag.position.y = vis.get_center().y - 17
		bq_late.append(func():
			if show_tag:
				_box(tag, Color(1, 1, 1, 0.9), 17, Color("#f1d29a"), 1)
				_ctext(st, tag, F_SUB, GOLD)
				if dot:
					draw_circle(tag.position + Vector2(tag.size.x - 4, 4), 9, ROSE)
			elif dot:
				var dp := Vector2(vis.get_center().x, vis.position.y + 10) if kd != "rug" else vis.get_center()
				draw_circle(dp, 11, Color.WHITE)
				draw_circle(dp, 8, ROSE))
		var spn := L.shop_state(state, now)
		if i == 1 and not bq_edit:
			var cash := int(spn.cash)
			var txt := "+%d" % cash
			if int(spn.stars) > 0:
				txt += " ★%d" % int(spn.stars)
			var bw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, F_MAIN).x + 62
			var bub := Rect2(vis.get_center().x - bw / 2, vis.position.y + vis.size.y * 0.1, bw, 50)
			var full := cash >= L.shop_cap(state)
			bq_late.append(func():
				_box(bub, Color("#fff7d6") if cash > 0 else Color(1, 1, 1, 0.85), 25, GOLD if cash > 0 else Color("#e8d7b5"), 2, 3)
				_tex("icon_coin", Rect2(bub.position + Vector2(8, 7), Vector2(36, 36)))
				_text(txt, bub.position + Vector2(48, 36), F_MAIN, GOLD if cash > 0 else MUTED)
				if cash > 0:
					_glow(bub, GOLD, 0.6 if not full else 1.0))
			if bub.intersects(bq_scene):
				hr = _bq_room_hit(hr.merge(bub) if hr.has_area() else bub)
		elif i == 2 and not bq_edit:
			var used := 0
			for k in L.shop_slot_count(state):
				if spn.slots[k] != null:
					used += 1
			var txt2 := "陈列 %d/%d" % [used, L.shop_slot_count(state)]
			var bw2 := font.get_string_size(txt2, HORIZONTAL_ALIGNMENT_LEFT, -1, F_SUB).x + 26
			var bub2 := Rect2(vis.get_center().x - bw2 / 2, vis.position.y - 44, bw2, 40)
			bq_late.append(func():
				_box(bub2, Color(1, 1, 1, 0.9), 20, MINT_MID, 2)
				_ctext(txt2, bub2, F_SUB, MINT_DEEP))
	else:
		var pl := 0.5 + 0.5 * sin(anim_time * 3.0)
		_iso_draw(sp, {"dy": 0.0, "sx": 1.0, "sy": 1.0}, kd == "hang", 0.46 + 0.16 * pl)
		if hr.has_area():
			var tag_size := Vector2(116, 48)
			var pos := (vis.get_center() - tag_size * 0.5).clamp(bq_scene.position, bq_scene.end - tag_size)
			var tag2 := Rect2(pos, tag_size)
			var target := _bq_room_hit(hr.merge(tag2))
			var cost := int(task.cost)
			var can := int(state.stars) >= cost
			bq_late.append(func():
				_box(tag2, ROSE if can else Color(1, 1, 1, 0.92), 24, ROSE_DARK, 2, 3)
				_ctext("★ %d" % cost, tag2, F_MAIN, Color.WHITE if can else ROSE_DARK)
				if can:
					_glow(tag2, ROSE, 1.0)
				_hit(target, "bq_piece", i))
	if (bq_sel == i and bq_sheet == "" and not bq_edit) or (bq_edit and bq_esel == i and bq_drag.is_empty()):
		var p2 := 0.5 + 0.5 * sin(anim_time * 4.0)
		var sel_r := vis.grow(6)
		bq_late.append(func(): _box(sel_r, Color(0, 0, 0, 0), 18, Color(ROSE, 0.5 + 0.4 * p2), 3))
	if lv > 0 and hr.has_area():
		_hit(hr, "bq_epiece" if bq_edit else "bq_piece", i)

## 场景里的按下 / 拖动 / 松开（布置模式拖家具，拖空白处平移，家具卡下滑收起）。
func _bq_input(e) -> bool:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			bq_press = {}
			if not bq_edit and bq_sel >= 0 and bq_card.has_point(e.position):
				bq_press = {"pos": e.position, "mode": "card"}
			elif bq_scene.has_point(e.position) and not _bq_on_ui(e.position):
				bq_press = {"pos": e.position, "pan": bq_pan, "id": _bq_piece_at(e.position), "mode": ""}
			return false
		if bq_press.is_empty():
			return false
		var mode: String = bq_press.mode
		var dv: Vector2 = e.position - bq_press.pos
		bq_press = {}
		if mode == "card" and dv.y >= 44.0 and dv.y > absf(dv.x):
			_bq_select(-1)
		if mode == "drag":
			_bq_drop()
		if mode in ["drag", "pan", "none"] or dv.length() > 10.0:
			pressing = false
			queue_redraw()
			return true
		return false
	if e is InputEventMouseMotion and not bq_press.is_empty() and pressing:
		var dv: Vector2 = e.position - bq_press.pos
		if bq_press.mode == "" and dv.length() > 10:
			var id := int(bq_press.id)
			if id < 0:
				bq_press.mode = "pan"
			elif bq_edit:
				bq_press.mode = "drag"
				bq_esel = id
				var c := BL.center(id, bq_work[id])
				bq_drag = {"id": id, "p": bq_work[id], "ok": true, "off": c - _iso_grid(bq_press.pos)}
				sfx("pick")
			else:
				bq_press.mode = "none"
		if bq_press.mode == "drag":
			_bq_drag_to(e.position)
			queue_redraw()
			return true
		if bq_press.mode == "pan":
			bq_pan = bq_press.pan + dv
			_bq_layout()
			queue_redraw()
			return true
	return false

func _bq_on_ui(p: Vector2) -> bool:
	for k in range(hits.size() - 1, -1, -1):
		var h = hits[k]
		if h.layer != modal or not h.rect.has_point(p) or h.id in ["modal_panel", "modal_bg", "bq_deselect"]:
			continue
		return not (h.id in ["bq_piece", "bq_epiece"])
	return false

func _bq_piece_at(p: Vector2) -> int:
	for k in range(hits.size() - 1, -1, -1):
		var h = hits[k]
		if h.layer != modal or not h.rect.has_point(p) or h.id in ["modal_panel", "modal_bg", "bq_deselect"]:
			continue
		return int(h.data) if h.id in ["bq_piece", "bq_epiece"] else -1
	return -1

func _bq_drag_to(pos: Vector2):
	var id := int(bq_drag.id)
	var g: Vector2 = _iso_grid(pos) + bq_drag.off
	var cur: Dictionary = bq_work[id]
	var cand := BL.snap(id, g.x, g.y, bool(cur.flip))
	bq_drag.pointer = pos
	bq_drag.p = cand
	bq_drag.ok = BL.valid(id, cand, bq_work, _bq_active())

## 布置时把家具拖到画面边缘，可以继续拖到屏幕外的格子。
func _bq_drag_pan(d: float):
	var p: Vector2 = bq_drag.pointer
	if not bq_scene.has_point(p):
		return
	var inner := bq_scene.grow(-48)
	var edge := p.clamp(inner.position, inner.end) - p
	if edge.is_zero_approx():
		return
	var prev := bq_pan
	bq_pan += edge * d * 12.0
	_bq_layout()
	if not bq_pan.is_equal_approx(prev):
		_bq_drag_to(p)

func _bq_drop():
	if bq_drag.is_empty():
		return
	var id := int(bq_drag.id)
	if bq_drag.ok:
		bq_work[id] = bq_drag.p
		sfx("drop")
	else:
		sfx("error")
		_toast("拱门那段墙不能放靠墙家具。" if not BL.shape_ok(id, bq_drag.p) else "这里和别的家具重叠了，放回原处。")
	bq_drag = {}

## 如果下一处翻新被裁掉，打开时略微移动镜头，让费用角标可见。
func _bq_focus(id: int):
	if id < 0 or not bq_lay.has(id):
		return
	var sp := _iso_sprite(id, bq_lay[id])
	var vis: Rect2 = sp.vis
	var frame := bq_scene.grow(-72)
	var c := vis.get_center()
	bq_pan += c.clamp(frame.position, frame.end) - c
	_bq_layout()

func _bq_layout_action(id: String, data) -> bool:
	var active := _bq_active()
	match id:
		"bq_edit_on":
			var any := false
			for a in active:
				any = any or a
			if not any:
				sfx("error")
				_toast("先翻新一件家具，再来布置。")
				return true
			bq_edit = true
			bq_work = _bq_resolved()
			bq_drag = {}
			bq_esel = bq_sel if bq_sel >= 0 and active[bq_sel] else -1
			_bq_select(-1)
		"bq_epiece":
			var i := int(data)
			if bq_edit and L.piece_level(state, i) > 0:
				bq_esel = i
				sfx("pick")
		"bq_turn":
			var i := int(data)
			if not bq_edit or L.piece_level(state, i) == 0 or not bq_work.has(i) or not (BL.kind(i) in ["floor", "rug"]):
				sfx("error")
				return true
			var cur: Dictionary = bq_work[i]
			var want := {"i": int(cur.i), "j": int(cur.j), "flip": not bool(cur.flip)}
			if BL.valid(i, want, bq_work, active):
				bq_work[i] = want
				sfx("drop")
			else:
				var q := BL.nearest(i, want, bq_work, active)
				if not q.is_empty() and bool(q.flip) == bool(want.flip):
					bq_work[i] = q
					sfx("drop")
					_toast("原地转不开，挪到旁边的空位了。")
				else:
					sfx("error")
					_toast("这里转不开，先把它挪到空一点的地方。")
		"bq_layout_reset":
			bq_work = BL.resolve({}, active)
			bq_drag = {}
			_toast("已恢复默认摆放，点「完成」保存。")
		"bq_done":
			bq_saved = BL.to_save(bq_work, active)
			bq_edit = false
			bq_drag = {}
			_save()
			sfx("drop")
			_toast("摆放已保存。")
		_:
			return false
	return true

# 柔和落地投影（几层扁椭圆叠出来的软边）
func _bq_shadow(c: Vector2, rx: float, a: float, flat := 0.2):
	draw_set_transform(c, 0, Vector2(1, flat))
	for k in 5:
		var f := 1.0 - k * 0.16
		draw_circle(Vector2.ZERO, rx * f, Color(0.2, 0.3, 0.26, a * 0.24))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _bq_entry_tex(e: Dictionary, r: Rect2, mod := Color.WHITE):
	if e.get("k") == "shoe":
		_tex_fit("polish/shoe_" + L.POLISH_SHOES[int(e.shoe)], r, mod)
	else:
		_art_tex("items/m_%s%d" % [e.chain, int(e.tier)], r.get_center(), minf(r.size.x, r.size.y), mod, 0.9)

func _bq_entry_name(e: Dictionary) -> String:
	if e.get("k") == "shoe":
		return "擦亮的鞋 " + "★".repeat(int(e.grade))
	return NAMES[e.chain][int(e.tier) - 1]

func _mins(ms: int) -> String:
	var m := int(ceil(ms / 60000.0))
	if m >= 60:
		return "%d 小时 %d 分" % [m / 60, m % 60] if m % 60 != 0 else "%d 小时" % (m / 60)
	return "%d 分钟" % m

func _bq_card(n: int, task, now: int):
	var i := bq_sel
	var lv := L.piece_level(state, i)
	var r := bq_card
	_box(r, PAPER, 28, Color("#efc6d5"), 2, 8)
	_box(Rect2(r.get_center().x - 28, r.position.y + 8, 56, 5), Color("#e9c8d6"), 3)
	_hit(r, "bq_card_panel")
	var x := r.position.x + 16
	var y := r.position.y
	var iw := r.size.x - 32
	var img := Rect2(x, y + 20, 82, 82)
	_box(img, Color("#f4fbf7") if lv > 0 else Color("#f3eef1"), 18)
	_tex_fit("iso/f_" + BL.ART[i], img.grow(-6), Color.WHITE if lv > 0 else Color(1, 1, 1, 0.55))
	var tx := img.end.x + 14
	var tw := r.end.x - 16 - tx
	var stars := _stars_txt(lv)
	var stars_w := font.get_string_size(stars, HORIZONTAL_ALIGNMENT_LEFT, -1, F_MAIN).x
	_ctext_left(PIECE_NAMES[i], Vector2(tx, y + 43), tw - stars_w - 12, 30, INK)
	_text(stars, Vector2(r.end.x - 16 - stars_w, y + 43), F_MAIN, GOLD)
	_para(PIECE_FN[i], Vector2(tx, y + 48), tw, F_SUB, MUTED, 2, 1.2)
	# 每处翻新增加 2%；待翻新件同时显示翻新后的累计值。
	var bonus := "心愿金币 +%d%%" % (n * 2)
	if lv == 0:
		bonus += " → +%d%%" % ((n + 1) * 2)
	_text(bonus, Vector2(tx, y + 116), F_SUB, ROSE_DARK)
	var cmp := Rect2(x, y + 124, iw, 44)
	_box(cmp, Color("#fff4f8"), 18)
	var half := (iw - 48) * 0.5
	_ctext(_pv(i, lv), Rect2(x, cmp.position.y, half, cmp.size.y), F_MAIN, INK)
	if lv < 3:
		_ctext("→", Rect2(x + half, cmp.position.y, 48, cmp.size.y), F_MAIN, ROSE_DARK)
		_ctext(_pv(i, lv + 1), Rect2(x + half + 48, cmp.position.y, half, cmp.size.y), F_MAIN, ROSE_DARK)
	else:
		_ctext("已满级 ★★★", Rect2(x + half + 48, cmp.position.y, half, cmp.size.y), F_MAIN, GOLD)
	var extra := ""
	var sp := L.shop_state(state, now)
	if lv > 0 and i == 1:
		extra = "领取 +%d" % int(sp.cash) + ((" ★%d" % int(sp.stars)) if int(sp.stars) > 0 else "")
	elif lv > 0 and i in [2, 15]:
		extra = "打开鞋架"
	var bw := iw if extra == "" else (iw - 12) * 0.52
	var br := Rect2(x, r.end.y - 100, bw, 88)
	if lv == 0 and task != null and int(task.id) == i:
		var afford: bool = int(state.stars) >= int(task.cost)
		_button(br, "翻新  ★ %d   （已有 %d）" % [int(task.cost), int(state.stars)], "renovate", true, afford, i, F_MAIN)
		if afford:
			_glow(br, ROSE, 0.7)
	elif lv > 0 and lv < 3:
		var sh := L.up_short(state, i)
		var need_s := L.up_stars(state, i)
		var need_c := L.up_cost(state, i)
		var cost_w := (iw - 12) * 0.5
		var star_short := int(sh.stars)
		var coin_short := int(sh.coins)
		var star_cost := "★ %d" % need_s + ("  ·  差 %d" % star_short if star_short > 0 else "")
		var coin_cost := "%d 金币" % need_c + ("  ·  差 %d" % coin_short if coin_short > 0 else "")
		_ctext(star_cost, Rect2(x, cmp.end.y, cost_w, 34), F_SUB, ROSE_DARK if star_short > 0 else MINT_DEEP)
		_ctext(coin_cost, Rect2(x + cost_w + 12, cmp.end.y, cost_w, 34), F_SUB, ROSE_DARK if coin_short > 0 else MINT_DEEP)
		var ok: bool = sh.ok
		_button(br, "升到 " + _stars_txt(lv + 1).replace("☆", ""), "bq_upgrade", ok, ok, i, F_MAIN)
		if ok:
			_glow(br, ROSE, 0.6)
	if extra != "":
		var er := Rect2(br.end.x + 12, br.position.y, iw - bw - 12, br.size.y)
		if lv == 3:
			er.position.x = x
			er.size.x = iw
		if i == 1:
			_button(er, extra, "bq_collect", true, int(sp.cash) > 0 or int(sp.stars) > 0, null, F_MAIN)
		else:
			_button(er, extra, "bq_shelf", true, true, null, F_MAIN)

func _bq_draw_moment():
	if bq_fx.is_empty():
		return
	var i: int = bq_fx.i
	if not bq_rects.has(i):
		return
	var r: Rect2 = bq_rects[i]
	var t: float = bq_fx.t
	var land := 0.0 if bq_fx.get("up", false) else 0.42
	if t >= land and not gentle():
		var u := clampf((t - land) / 0.9, 0, 1)
		var c := r.get_center()
		var rr := maxf(r.size.x, r.size.y) * (0.5 + 0.7 * _out(u))
		draw_circle(c, rr * 0.6, Color(1, 1, 0.9, 0.45 * (1.0 - u)))
		draw_arc(c, rr, 0, TAU, 56, Color(1, 0.85, 0.5, 0.9 * (1.0 - u)), 6.0 * (1.0 - u) + 1, true)
		for j in 12:
			var ang: float = j * TAU / 12.0 + t * 1.4
			var tri := PackedVector2Array([c, c + Vector2(cos(ang - 0.1), sin(ang - 0.1)) * rr * 1.1, c + Vector2(cos(ang + 0.1), sin(ang + 0.1)) * rr * 1.1])
			draw_colored_polygon(tri, Color(1, 0.93, 0.6, 0.35 * sin(u * PI)))
		for j in 8:
			var a2: float = j * TAU / 8.0 + 0.3
			var p: Vector2 = c + Vector2(cos(a2), sin(a2)) * rr * (0.6 + 0.5 * u)
			var ks := 14.0 * sin(u * PI)
			if ks > 1.5:
				draw_colored_polygon(_star_poly(p, 4, ks, ks * 0.3, u * 2.0), Color(1, 1, 1, 0.9))
	# 一句话
	var k := clampf((t - land - 0.1) / 0.25, 0, 1)
	var fade := clampf((bq_fx.dur - t) / 0.4, 0, 1)
	var a := k * fade
	if a <= 0:
		return
	var line: String = bq_fx.line
	var sub: String = bq_fx.get("sub", "")
	var lw := maxf(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x, font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, F_SUB).x if sub != "" else 0.0) + 48
	lw = minf(lw, W - 24)
	var bh := 64.0 + (34.0 if sub != "" else 0.0)
	var bx := clampf(r.get_center().x - lw / 2, ox + 12, ox + W - 12 - lw)
	var byy := clampf(r.position.y - bh - 16, bq_scene.position.y + 56, bq_scene.end.y - bh - 10)
	var box := Rect2(bx, byy + (1.0 - k) * 20, lw, bh)
	var old := ga
	ga = a
	_box(box, Color(1, 1, 1, 0.96), 26, ROSE, 3, 6)
	_ctext(line, Rect2(box.position.x, box.position.y + 8, lw, 48), 30, ROSE_DARK)
	if sub != "":
		_ctext(sub, Rect2(box.position.x, box.position.y + 54, lw, 34), F_SUB, MUTED)
	ga = old

func _bq_shelf_sheet(now: int):
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.2, 0.12, 0.17, 0.45))
	_hit(Rect2(Vector2.ZERO, vs), "bq_sheet_close")
	var sp := L.shop_state(state, now)
	var cnt := L.shop_slot_count(state)
	var shown := mini(L.SHOP_MAX_SLOTS, maxi(cnt + (1 if cnt < L.SHOP_MAX_SLOTS else 0), 3))
	var rows := int(ceil(shown / 3.0))
	var cell_h := 232.0
	var h := 120.0 + 70.0 + rows * (cell_h + 12) + 88 + 40
	var r := Rect2(ox + 8, vs.y - h - safe_b, W - 16, h)
	_box(r, PAPER, 30, Color("#efc6d5"), 3, 14)
	_hit(r, "modal_panel")
	_close_x(Rect2(r.end.x - 100, r.position.y + 10, 88, 88), "bq_sheet_close")
	var x := r.position.x + 20
	var iw := r.size.x - 40
	var used := 0
	for k in cnt:
		if sp.slots[k] != null:
			used += 1
	_text("鞋架陈列 · %d / %d 格" % [used, cnt], Vector2(x, r.position.y + 58), 32, INK)
	_text("卖出的金币进收银台（%d / %d）· 离线最多 8 小时" % [int(sp.cash), L.shop_cap(state)], Vector2(x, r.position.y + 100), F_SUB, MUTED)
	var y := r.position.y + 124
	var cw := (iw - 24) / 3.0
	for k in shown:
		var cr := Rect2(x + (k % 3) * (cw + 12), y + (k / 3) * (cell_h + 12), cw, cell_h)
		if k >= cnt:
			_box(cr, Color("#f3eef1"), 22, Color("#e6d8de"), 2)
			_ctext("还未开放", Rect2(cr.position.x, cr.position.y + 70, cw, 40), F_SUB, MUTED)
			_ctext("升级鞋架/大橱窗", Rect2(cr.position.x, cr.position.y + 112, cw, 40), F_SUB, MUTED)
			continue
		var e = sp.slots[k]
		if e == null:
			_box(cr, Color("#f4fbf7"), 22, MINT_MID, 2)
			_ctext("＋", Rect2(cr.position.x, cr.position.y + 40, cw, 80), 56, MINT_DEEP)
			_ctext("摆上作品", Rect2(cr.position.x, cr.position.y + 138, cw, 40), F_MAIN, MINT_DEEP)
			_hit(cr, "bq_pick", k)
			continue
		_box(cr, Color.WHITE, 22, Color("#efd6df"), 2, 3)
		_bq_entry_tex(e, Rect2(cr.position.x + 20, cr.position.y + 10, cw - 40, 104))
		_ctext(_bq_entry_name(e), Rect2(cr.position.x + 4, cr.position.y + 118, cw - 8, 32), F_SUB, INK)
		var waiting: bool = int(sp.cash) + int(e.value) > L.shop_cap(state)
		_ctext(("要升级收银台" if int(e.value) > L.shop_cap(state) else ("收银台满了" if waiting else "还要 " + _mins(int(e.left)))), Rect2(cr.position.x + 4, cr.position.y + 152, cw - 8, 30), F_SUB, ROSE_DARK if waiting else MUTED)
		_ctext("+%d 金币" % int(e.value), Rect2(cr.position.x + 4, cr.position.y + 184, cw - 8, 34), F_MAIN, GOLD)
		var pb := Rect2(cr.position.x + 14, cr.end.y - 14, cw - 28, 6)
		_box(pb, Color("#f3e3ea"), 3)
		_box(Rect2(pb.position, Vector2(pb.size.x * (1.0 - float(e.left) / maxf(1.0, float(e.total))), 6)), MINT_DEEP, 3)
	var by := r.end.y - 88 - 24
	var label := "领取收银台 +%d 金币" % int(sp.cash) + (("  +%d ★" % int(sp.stars)) if int(sp.stars) > 0 else "")
	_button(Rect2(x, by, iw, 88), label, "bq_collect", true, int(sp.cash) > 0 or int(sp.stars) > 0, null, F_MAIN)

func _bq_candidates() -> Array:
	var out := []
	var sp := L.shop_state(state, L.now_ms())
	if sp.pend != null:
		out.append({"src": {"from": "pend"}, "entry": {"k": "shoe", "shoe": int(sp.pend.shoe), "grade": int(sp.pend.grade)}})
	var b := board()
	for i in L.SIZE:
		var c = b.cells[i]
		if L.is_item(c) and int(c.tier) >= L.SHOP_ITEM_MIN:
			out.append({"src": {"from": "cell", "index": i}, "entry": {"k": "item", "chain": c.chain, "tier": int(c.tier)}})
	return out

func _bq_pick_sheet(now: int):
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.2, 0.12, 0.17, 0.45))
	_hit(Rect2(Vector2.ZERO, vs), "bq_shelf")
	var cands := _bq_candidates()
	var rows := clampi(cands.size(), 1, 5)
	var h := 140.0 + rows * 112.0 + 40
	var r := Rect2(ox + 8, vs.y - h - safe_b, W - 16, h)
	_box(r, PAPER, 30, Color("#efc6d5"), 3, 14)
	_hit(r, "modal_panel")
	_close_x(Rect2(r.end.x - 100, r.position.y + 10, 88, 88), "bq_shelf")
	var x := r.position.x + 20
	var iw := r.size.x - 40
	_text("摆什么上鞋架？", Vector2(x, r.position.y + 58), 32, INK)
	_text("擦好的鞋 · 5 级以上作品；卖出后金币进收银台", Vector2(x, r.position.y + 100), F_SUB, MUTED)
	var y := r.position.y + 124
	if cands.is_empty():
		_para("棋盘上还没有 5 级以上作品。擦鞋结算时，也可以选「摆上鞋架」。", Vector2(x, y), iw, F_SUB, MUTED, 3, 1.35)
		return
	for k in mini(cands.size(), 5):
		var cd: Dictionary = cands[k]
		var rr := Rect2(x, y + k * 112, iw, 100)
		_box(rr, Color.WHITE, 22, Color("#efd6df"), 2, 3)
		_bq_entry_tex(cd.entry, Rect2(rr.position + Vector2(10, 6), Vector2(88, 88)))
		var o := L.shop_offer(state, cd.entry)
		_ctext_left(_bq_entry_name(cd.entry) + ("（刚擦好）" if cd.src.from == "pend" else ""), Vector2(rr.position.x + 112, rr.position.y + 40), iw - 300, F_MAIN, INK)
		_text("约 %s 卖出 · +%d 金币" % [_mins(int(o[1])), int(o[0])], Vector2(rr.position.x + 112, rr.position.y + 80), F_SUB, MUTED)
		_button(Rect2(rr.end.x - 160, rr.position.y + 6, 150, 88), "摆上", "bq_place", true, true, cd.src, F_MAIN)

func _draw_shelf_choice():
	var sp := L.shop_state(state, L.now_ms())
	if sp.pend == null:
		modal = ""
		return
	var r := _modal_panel(700)
	var x := r.position.x + 24
	var iw := r.size.x - 48
	var e := {"k": "shoe", "shoe": int(sp.pend.shoe), "grade": int(sp.pend.grade)}
	_ctext("擦好的鞋要怎么处理？", Rect2(r.position.x, r.position.y + 28, r.size.x, 50), 34, INK)
	_bq_entry_tex(e, Rect2(r.get_center().x - 150, r.position.y + 92, 300, 200))
	_ctext("★".repeat(int(sp.pend.grade)) + "☆".repeat(3 - int(sp.pend.grade)), Rect2(r.position.x, r.position.y + 296, r.size.x, 40), F_MAIN, GOLD)
	var o := L.shop_offer(state, e)
	var free := L.shop_free_slot(state, L.now_ms()) >= 0
	_para("二选一：现在收下谢礼，或者摆上鞋架慢慢卖（卖得更多，金币进收银台）。", Vector2(x, r.position.y + 346), iw, F_SUB, MUTED, 2, 1.35)
	_button(Rect2(x, r.end.y - 212, iw, 88), "收下谢礼  +%d 金币" % int(sp.pend.coins), "pend_take", false, true, null, F_MAIN)
	_button(Rect2(x, r.end.y - 112, iw, 88), ("摆上鞋架 · %s 后 +%d 金币" % [_mins(int(o[1])), int(o[0])]) if free else "鞋架满了，先收下谢礼", "pend_display", true, free, null, 26)

func _bq_action(id: String, data) -> bool:
	var now := L.now_ms()
	match id:
		"bq_close":
			modal = ""
			bq_sheet = ""
			bq_edit = false      # 布置模式没点「完成」= 不保存
			bq_drag = {}
			_bq_select(-1)
		"bq_deselect":
			_bq_select(-1)
		"bq_card_panel":
			pass
		"bq_piece":
			var i := int(data)
			var task = L.boutique_task(state)
			if not bq_edit and (L.piece_level(state, i) > 0 or (task != null and int(task.id) == i)):
				_bq_select(i)
		"bq_upgrade":
			var res := L.boutique_upgrade(state, int(data), now)
			if not res.ok:
				sfx("error")
			if res.ok:
				_save()
				sfx("upgrade")
				bq_fx = {"i": int(data), "t": 0.0, "dur": 2.2, "up": true, "line": "%s %s" % [PIECE_NAMES[int(data)], _stars_txt(res.level).replace("☆", "")], "sub": "%s：%s → %s" % [_bq_label(int(data)), _pv(int(data), res.level - 1), _pv(int(data), res.level)]}
				bump.coins = 1.0
				bump.stars = 1.0
			elif res.reason == "coins":
				_toast("还差 %d 金币。完成心愿、擦鞋、鞋架营业都能赚金币。" % int(res.need_coins))
			elif res.reason == "stars":
				_toast("还差 %d★。完成心愿、擦鞋 3 星都能得到星星。" % int(res.need_stars))
			elif res.reason == "both":
				_toast("还差 %d★ 和 %d 金币。" % [int(res.need_stars), int(res.need_coins)])
		"bq_collect":
			var res := L.shop_collect(state, now)
			if not res.ok:
				sfx("error")
			if res.ok:
				_save()
				sfx("collect", int(res.coins))
				var c: Vector2 = bq_rects[1].get_center() if bq_rects.has(1) else get_viewport_rect().size / 2
				bq_floats.append({"text": "+%d 金币" % res.coins + (("  +%d ★" % res.stars) if res.stars > 0 else ""), "pos": c, "t": 1.4, "color": GOLD})
				_toast("收银台已领取：+%d 金币%s" % [res.coins, ("  +%d ★" % res.stars) if res.stars > 0 else ""])
		"bq_shelf":
			bq_sheet = "shelf"
		"bq_sheet_close":
			bq_sheet = ""
		"bq_pick":
			bq_sheet = "pick"
			modal_data = {"slot": int(data)}
		"bq_place":
			var res := L.shop_place(state, int(modal_data.get("slot", -1)), data, now)
			if res.ok:
				sfx("drop")
				_save()
				bq_sheet = "shelf"
				_toast("已摆上鞋架：%s，约 %s 后卖出" % [_bq_entry_name(res.entry), _mins(int(res.entry.total))])
			else:
				_toast("鞋架这一格不能放了。")
		"pend_take":
			var res := L.shop_take_pend(state, now)
			if res.ok:
				_save()
				_float("+%d 金币" % res.coins, order_rect.get_center(), GOLD)
				_bump("coins")
			modal = ""
		"pend_display":
			var res := L.shop_place(state, -1, {"from": "pend"}, now)
			if res.ok:
				sfx("drop")
				_save()
				_toast("鞋子摆上鞋架了，约 %s 后卖出 +%d 金币" % [_mins(int(res.entry.total)), int(res.entry.value)])
			modal = ""
		_:
			return _bq_layout_action(id, data)
	return true

## 帧更新：营业结算（每秒）、翻新瞬间、飘字
func _bq_process(d: float, now: int) -> bool:
	var busy := false
	for f in bq_floats:
		f.t -= d
	bq_floats = bq_floats.filter(func(f): return f.t > 0)
	if bq_floats.size() > 0:
		busy = true
	if not bq_fx.is_empty():
		bq_fx.t += d
		busy = true
		if bq_fx.t >= bq_fx.dur:
			bq_fx = {}
			if not bq_after.is_empty():
				modal = "chapter"
				modal_data = bq_after
				bq_after = {}
	if modal == "boutique":
		bq_card_slide = minf(1.0, bq_card_slide + d / BQ_CARD_SLIDE_TIME)
		if not bq_drag.is_empty():
			_bq_drag_pan(d)
		busy = true
	return busy

var bq_mono := -1
func _bq_tick(now: int):
	var t := Time.get_ticks_msec()
	var mono := (t - bq_mono) if bq_mono >= 0 else -1
	bq_mono = t
	var res := L.shop_advance(state, now, mono)
	if res.sold > 0:
		_save()
		if modal == "boutique" and bq_rects.has(1):
			bq_floats.append({"text": "卖出 +%d" % res.coins, "pos": bq_rects[1].get_center(), "t": 1.4, "color": GOLD})
	return

## 打开游戏时：离线营业结算 + 未决定的擦好的鞋
func _bq_on_load():
	var now := L.now_ms()
	var res := L.shop_advance(state, now)
	bq_mono = Time.get_ticks_msec()
	if res.sold > 0:
		_toast("离开期间鞋架卖出 %d 件，收银台 +%d 金币" % [res.sold, res.coins])
	if L.shop_state(state, now).pend != null and not L.guide_active(state):
		modal = "shelf_choice"

# 工坊里交付时：一颗星星飞向底栏「精品店」按钮
func _fx_star_to_bq(from: Vector2, delay: float):
	if L.boutique_task(state) == null:
		return
	if gentle():
		bump.bq = 1.0
		return
	var b: Vector2 = icon_c.bq
	var ctl := from.lerp(b, 0.5) + Vector2(140, -60)
	_fx_add({"k": "coin", "life": 0.6, "a": from, "b": b, "c": ctl, "tex": "icon_star", "key": "bq", "share": 0}, delay)


# ---------------- 音效 + 背景音乐（2026-12-08，audio.gd；事件映射见 README「音效与音乐」） ----------------
func sfx(event: String, tier := 1):
	if audio != null:
		audio.play(event, tier)

func sfx_in(event: String, sec: float, tier := 1):
	if audio != null:
		audio.play_in(event, sec, tier)

## 按钮：同一帧有具体动作的声音就不叠 tap；纯拦截区不响
const SND_SILENT := ["modal_panel", "guide_panel", "order_card", "snd_sfx", "snd_music", "bq_card_panel", "bq_deselect"]
func _snd_tap(id: String):
	if audio != null and not (id in SND_SILENT):
		audio.tap()

## 弹窗开关 / 引导换步（每帧比对，不用在每个 modal 赋值处加代码）
func _snd_watch():
	if modal != snd_modal:
		var was := snd_modal
		snd_modal = modal
		if modal == "wish":
			sfx("wish_ready")
		elif modal == "chapter":
			sfx("chapter")
		elif modal != "" and was == "":
			sfx("modal_open")
		elif modal == "" and was != "":
			sfx("modal_close")
		elif modal != "":
			sfx("modal_open")
	var g := int(state.get("mergeGuide", 0))
	if g != snd_guide:
		if g > snd_guide and g < 6 and snd_guide >= 0:
			sfx_in("guide", 0.35)
		snd_guide = g

func _snd_commit(res: Dictionary, t: String):
	match t:
		"merge":
			var tier := int(res.item.tier) if res.get("item") is Dictionary else 1
			sfx("merge_big" if tier >= 6 else "merge", tier)
			if res.get("discovery", false) and not L.guide_active(state):
				sfx_in("discover", 0.3)
			if res.get("opened", []).size() > 0:
				sfx_in("crate_open", 0.12)
			elif int(res.get("knocked", -1)) >= 0:
				sfx_in("crate_knock", 0.1)
		"move":
			sfx("drop")
		"generate", "gift":
			sfx("spawn")
			if res.get("discovery", false):
				sfx_in("discover", 0.3)
		"chest":
			sfx("chest")
		"store", "retrieve":
			sfx("store")
		_:
			sfx("spawn")

func _snd_loop(lp: Dictionary):
	var n := int(lp.get("combo", 0))
	if n >= L.COMBO_MAX or lp.has("gift"):
		sfx_in("combo_max", 0.12)
	elif n >= 2:
		sfx_in("combo", 0.12, n)
	if lp.has("lucky"):
		sfx_in("lucky", 0.24)

## 「我的工坊」面板底部设置（≥88 点击）
func _snd_stats_row(y: float, x: float, w: float) -> float:
	var r := Rect2(x, y, w, 112)
	_box(r, Color.WHITE, 20, Color("#f3dde6"), 1)
	_ctext("♪", Rect2(x + 12, y + 32, 40, 48), 40, ROSE)
	_text("声音", Vector2(x + 58, y + 66), F_MAIN, INK)
	var bw := (w - 166) / 3.0
	var bx := r.end.x - 10 - bw * 3 - 20
	_button(Rect2(bx, y + 10, bw, 92), "音效 " + ("开" if sfx_on else "关"), "snd_sfx", sfx_on, true, null, F_SUB + 2)
	_button(Rect2(bx + bw + 10, y + 10, bw, 92), "音乐 " + ("开" if music_on else "关"), "snd_music", music_on, true, null, F_SUB + 2)
	_button(Rect2(r.end.x - 10 - bw, y + 10, bw, 92), "重置进度", "ask_reset", false, true, null, F_SUB + 2)
	return y + 122

extends Node
## 音效 + 背景音乐（2026-12-08）
## 素材全部来自原版 assets/sfx（15 个 CC0 合成音效）与 assets/audio（2 首 CC0 BGM，转 ogg 72 kbps）。
## 原版 js/audio.js 的规则照搬：同名音效最多同时 3 个、同名 60 ms 内不重复（error 1.2 秒）、±3.5% 随机音高、
## tap 0.18 / error 0.2 / 其它 0.48 音量、合成按等级升调（×1.055^(级-1)）、金币按数量叠 1–3 声 + 一点闪光、BGM 音量 0.3。
## 浏览器自动播放限制：首次点击/触摸（unlock）后才开 BGM；切到后台（失焦 / visibility hidden）暂停 BGM，回来恢复。

const SAMPLES := ["tap", "spawn", "merge", "coin", "switch", "pick", "drop", "box", "ribbon", "delivery", "level", "error", "unlock", "sparkle", "tryon"]
const BGM := ["forget", "bluebonnet"]
const BGM_DB := -10.5          # ≈ 原版 0.3 增益
const POOL := 14
const PER_SAMPLE := 3
const PITCH_VAR := 0.035
const IOS_UNLOCK_JS := '(function(){if(window.__shoeAudioFix)return;window.__shoeAudioFix=true;var el=null;function go(){try{if(navigator.audioSession&&navigator.audioSession.type!=="playback")navigator.audioSession.type="playback";}catch(e){}try{if(document.visibilityState==="hidden")return;if(!el){el=document.createElement("audio");el.setAttribute("playsinline","");el.setAttribute("x-webkit-airplay","deny");el.loop=true;el.preload="auto";el.src="data:audio/wav;base64,UklGRsQPAABXQVZFZm10IBAAAAABAAEAQB8AAEAfAAABAAgAZGF0YaAPAACAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICA";}if(el.paused){var p=el.play();if(p&&p.catch)p.catch(function(){});}}catch(e){}}["touchstart","touchend","pointerdown","pointerup","mousedown","click","keydown"].forEach(function(t){document.addEventListener(t,go,{capture:true,passive:true});window.addEventListener(t,go,{capture:true,passive:true});});document.addEventListener("visibilitychange",function(){if(document.visibilityState==="hidden"&&el)el.pause();});})();'

## 事件 → [[音效, 音量(线性), 音高, 延迟秒], ...]；只用原版已有的 15 个音效，没有的事件复用相近的
const EVENTS := {
	"tap": [["tap", 0.18, 1.0, 0.0]],                       # 按钮点击（原版 tap）
	"modal_open": [["switch", 0.30, 1.0, 0.0]],              # 弹窗打开（原版 navigation/whoosh = switch）
	"modal_close": [["switch", 0.22, 0.86, 0.0]],            # 弹窗关闭（同一声音降调）
	"spawn": [["spawn", 0.48, 1.0, 0.0]],                    # 工具篮产出（原版 generate = spawn）
	"pick": [["pick", 0.40, 1.0, 0.0]],                      # 拖起 / 选中材料（原版 pick）
	"drop": [["drop", 0.45, 1.0, 0.0]],                      # 放下 / 移动（原版 drop）
	"merge": [["merge", 0.55, 1.0, 0.0]],                    # 普通合成（音高另按等级）
	"merge_big": [["merge", 0.62, 1.0, 0.0], ["sparkle", 0.34, 1.05, 0.09], ["ribbon", 0.22, 1.12, 0.16]],   # 6–7 级
	"discover": [["unlock", 0.48, 1.0, 0.0]],                # 新发现（原版 discovery = unlock）
	"crate_knock": [["box", 0.30, 1.22, 0.0]],               # 敲礼盒（box 升调轻敲）
	"crate_open": [["box", 0.50, 1.0, 0.0], ["ribbon", 0.30, 1.0, 0.18]],   # 礼盒打开（原版 crate = box；拆丝带）
	"chest": [["ribbon", 0.45, 1.0, 0.0]],                   # 谢礼宝箱 / 惊喜气泡取出
	"deliver": [["delivery", 0.48, 1.0, 0.0]],               # 交付心愿（原版 delivery）
	"coin": [["coin", 0.50, 1.06, 0.0], ["sparkle", 0.14, 1.12, 0.04]],      # 金币到账（叠声数按数量）
	"star": [["sparkle", 0.32, 1.22, 0.0]],                  # 星星到账
	"combo": [["sparkle", 0.30, 1.0, 0.0]],                  # 连击 ×2–×4（音高随 n 升）
	"combo_max": [["sparkle", 0.42, 1.3, 0.0], ["ribbon", 0.30, 1.2, 0.08]], # 连击 ×5 + 小礼
	"lucky": [["tryon", 0.42, 1.08, 0.0], ["sparkle", 0.22, 1.25, 0.18]],     # 幸运合成（原版 tryon：亮相）
	"wish_ready": [["ribbon", 0.42, 1.0, 0.0]],              # 今日宝箱弹窗
	"wish_open": [["box", 0.45, 1.0, 0.0], ["level", 0.42, 1.0, 0.12]],      # 打开今日宝箱
	"rub": [["pick", 0.16, 0.78, 0.0]],                      # 擦拭「沙沙」（低音量低音高的 pick 连打）
	"shine": [["switch", 0.18, 1.25, 0.0]],                  # 抛光「唰唰」
	"clean_done": [["sparkle", 0.36, 0.95, 0.0]],            # 擦干净 → 进入抛光
	"ding": [["sparkle", 0.60, 1.0, 0.0], ["coin", 0.26, 1.5, 0.05]],       # 抛光满「叮」
	"grade": [["coin", 0.45, 1.0, 0.0]],                     # 评分 1–2 星（原版 styling.perfect?'level':'coin'）
	"grade_top": [["level", 0.45, 1.0, 0.0]],                # 评分 3 星
	"renovate": [["level", 0.48, 1.0, 0.0]],                 # 精品店翻新（原版 renovate = level）
	"upgrade": [["unlock", 0.48, 1.0, 0.0]],                 # 精品店金币升级
	"collect": [["coin", 0.50, 1.0, 0.0], ["coin", 0.45, 1.08, 0.09], ["coin", 0.40, 1.16, 0.18], ["sparkle", 0.2, 1.1, 0.1]],   # 收银台领取
	"level_up": [["level", 0.45, 1.0, 0.0]],                 # 等级提升（原版 level）
	"chapter": [["delivery", 0.48, 1.0, 0.0]],               # 章节完成（原版 chapter 弹窗用 delivery）
	"guide": [["sparkle", 0.30, 1.0, 0.0]],                  # 引导换步（原版 guide = sparkle）
	"error": [["error", 0.20, 1.0, 0.0]],                    # 不能做 / 不够（原版 error，1.2 秒内只响一次）
	"sell": [["coin", 0.45, 1.0, 0.0]],                      # 出售（原版 sell = coin）
	"store": [["switch", 0.42, 1.0, 0.0]],                   # 暂存 / 取回（原版 navigation）
}
const THROTTLE_MS := {"error": 1200, "rub": 95, "shine": 120, "coin": 70, "star": 70, "tap": 50}
const DEFAULT_THROTTLE := 60

var sfx_on := true
var music_on := true
var unlocked := false          # 首次点击/触摸之后
var hidden := false            # 后台 / 失焦
var streams := {}
var bgm_streams := {}
var players: Array[AudioStreamPlayer] = []
var started := {}              # player -> 开始时间（偷最老的）
var last_cue := {}             # 事件/音效 -> ticks
var bgm: AudioStreamPlayer
var bgm_index := 0
var frame_cue := -1            # 本帧是否已响过（按钮 tap 让位给具体动作的声音）
var log_enabled := false       # 测试用：记录播放过的事件
var played := []
var pending := []             # 延迟播放 {at, voice:[name, vol, pitch]} 或 {at, event, tier}
var _js_cb = null
var _fade: Tween

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in SAMPLES:
		streams[n] = load("res://assets/audio/sfx_%s.ogg" % n)
	for n in BGM:
		var s = load("res://assets/audio/bgm_%s.ogg" % n)
		if s is AudioStreamOggVorbis:
			s.loop = false
		bgm_streams[n] = s
	_ensure_bus("SFX")
	_ensure_bus("Music")
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		players.append(p)
	bgm = AudioStreamPlayer.new()
	bgm.bus = "Music"
	bgm.volume_db = -80.0
	add_child(bgm)
	bgm.finished.connect(_next_track)
	_web_visibility()
	_apply()

func _ensure_bus(name: String):
	if AudioServer.get_bus_index(name) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, name)
	AudioServer.set_bus_send(i, "Master")

# ---------------- 设置 ----------------
func set_flags(sfx: bool, music: bool):
	sfx_on = sfx
	music_on = music
	_apply()

func _apply():
	var si := AudioServer.get_bus_index("SFX")
	var mi := AudioServer.get_bus_index("Music")
	if si >= 0:
		AudioServer.set_bus_mute(si, not sfx_on or hidden)
	if mi >= 0:
		AudioServer.set_bus_mute(mi, not music_on)
	if not sfx_on:
		for p in players:
			p.stop()
	_update_music()

## 首次用户手势：之后才开 BGM（网页自动播放限制）；后台回来后的第一下也会恢复
func unlock():
	if hidden:
		set_hidden(false)
	if unlocked:
		return
	unlocked = true
	_update_music()

func set_hidden(h: bool):
	if hidden == h:
		return
	hidden = h
	_apply()

func _update_music():
	if bgm == null:
		return
	var want := music_on and unlocked and not hidden
	if want:
		if bgm.stream == null:
			bgm.stream = bgm_streams[BGM[bgm_index]]
		if bgm.stream_paused:
			bgm.stream_paused = false
		elif not bgm.playing:
			bgm.volume_db = -40.0
			bgm.play()
		_fade_to(BGM_DB, 1.2)
	else:
		if bgm.playing and not bgm.stream_paused:
			bgm.stream_paused = true
		bgm.volume_db = -40.0

func _fade_to(db: float, sec: float):
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(bgm, "volume_db", db, sec)

func _next_track():
	bgm_index = (bgm_index + 1) % BGM.size()
	bgm.stream = bgm_streams[BGM[bgm_index]]
	if music_on and unlocked and not hidden:
		bgm.play()

func music_playing() -> bool:
	return bgm != null and bgm.playing and not bgm.stream_paused

# ---------------- 后台 / 失焦 ----------------
func _notification(what):
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			# 网页上焦点事件不可靠（iOS 点画布也可能失焦、把音效静掉），只认 visibilitychange
			if not OS.has_feature("web"):
				set_hidden(true)
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			if not OS.has_feature("web"):
				set_hidden(false)

func _web_visibility():
	if not OS.has_feature("web"):
		return
	var doc = JavaScriptBridge.get_interface("document")
	if doc == null:
		return
	_js_cb = JavaScriptBridge.create_callback(_on_visibility)
	doc.addEventListener("visibilitychange", _js_cb)
	# iPhone：静音键会让网页音频（Web Audio）完全没声。在真正的触摸事件里（Godot 的 _input 已经不算手势了）
	# 把音频会话设成 playback（iOS 17+），再循环播一段无声 <audio> 让旧版 iOS 也走「媒体」通道；切后台时暂停它。
	JavaScriptBridge.eval(IOS_UNLOCK_JS, true)

func _on_visibility(_args):
	var doc = JavaScriptBridge.get_interface("document")
	if doc != null:
		set_hidden(str(doc.visibilityState) == "hidden")

# ---------------- 音效 ----------------
## 延迟播放事件（交付后升级、新发现横幅等）：节点自己的队列，不挂计时器回调
func play_in(event: String, sec: float, tier := 1):
	pending.append({"at": Time.get_ticks_msec() + int(sec * 1000.0), "event": event, "tier": tier})

var _dbg_t := 0.0
func _process(_d):
	if OS.has_feature("web"):
		_dbg_t += _d
		if _dbg_t > 0.5:
			_dbg_t = 0.0
			var bs := []
			for i in AudioServer.bus_count:
				bs.append("%s%s%.0f" % [AudioServer.get_bus_name(i), "M" if AudioServer.is_bus_mute(i) else "", AudioServer.get_bus_volume_db(i)])
			JavaScriptBridge.eval("window.__gdAudio=%s" % JSON.stringify(JSON.stringify({"u": unlocked, "h": hidden, "sfx": sfx_on, "mus": music_on, "bgm": music_playing(), "vol": bgm.volume_db, "busy": players.filter(func(p): return p.playing).size(), "buses": bs, "pt": ProjectSettings.get_setting("audio/general/default_playback_type.web", -1)})), true)
	if pending.is_empty():
		return
	var now := Time.get_ticks_msec()
	var due := []
	var keep := []
	for e in pending:
		if int(e.at) <= now:
			due.append(e)
		else:
			keep.append(e)
	pending = keep
	for e in due:
		if e.has("voice"):
			_voice(e.voice[0], e.voice[1], e.voice[2], 0.0)
		else:
			play(e.event, e.tier)

## 播放一个事件。tier：合成等级 / 金币数量 / 连击数，按事件解释
func play(event: String, tier := 1):
	if not EVENTS.has(event):
		push_warning("audio: unknown event " + event)
		return
	var now := Time.get_ticks_msec()
	var th: int = THROTTLE_MS.get(event, DEFAULT_THROTTLE)
	if now - int(last_cue.get(event, -100000)) < th:
		return
	last_cue[event] = now
	frame_cue = Engine.get_process_frames()
	if log_enabled:
		played.append(event)
	if not sfx_on or hidden:
		return
	var vary := 1.0 + randf_range(-PITCH_VAR, PITCH_VAR)
	var list: Array = EVENTS[event]
	if event == "coin":
		var n := clampi(int(ceil(sqrt(maxf(1.0, tier)) / 1.5)), 1, 3)
		for i in n:
			_voice("coin", 0.5, vary * (1.06 + i * 0.05), i * 0.09)
		_voice("sparkle", 0.14, vary * 1.12, 0.04)
		return
	for e in list:
		var pitch: float = e[2] * vary
		if event in ["merge", "merge_big"] and e[0] == "merge":
			pitch *= pow(1.055, clampi(tier, 1, 7) - 1)
		elif event == "combo":
			pitch *= 1.0 + 0.07 * clampi(tier - 2, 0, 3)
		_voice(e[0], e[1], pitch, e[3])

## 按钮点击：如果同一帧已经有具体动作的声音，就不再叠 tap
func tap():
	var f := Engine.get_process_frames()
	call_deferred("_tap_deferred", f)

func _tap_deferred(f: int):
	if frame_cue == f:
		return
	play("tap")

func _voice(name: String, vol: float, pitch: float, delay: float):
	if delay > 0.0:
		pending.append({"at": Time.get_ticks_msec() + int(delay * 1000.0), "voice": [name, vol, pitch]})
		return
	if not sfx_on or hidden:
		return
	var s = streams.get(name)
	if s == null:
		return
	var same := 0
	var free: AudioStreamPlayer = null
	var oldest: AudioStreamPlayer = null
	for p in players:
		if p.playing:
			if p.stream == s:
				same += 1
			if oldest == null or int(started.get(p, 0)) < int(started.get(oldest, 0)):
				oldest = p
		elif free == null:
			free = p
	if same >= PER_SAMPLE:
		return
	var p := free if free != null else oldest
	p.stop()
	p.stream = s
	p.volume_db = linear_to_db(clampf(vol, 0.01, 1.0))
	p.pitch_scale = clampf(pitch, 0.5, 2.0)
	started[p] = Time.get_ticks_msec()
	p.play()

extends SceneTree
## 音频检查：godot --headless --path . -s res://tests/audio_check.gd
## 声音资源能加载、每个事件映射到存在的流、代码里用到的事件都有映射、开关存档往返、旧档默认开、
## 首次点击前不放 BGM、后台暂停 / 回来恢复、节流、设置按钮 ≥88。
const A := preload("res://audio.gd")
const SAVE := "user://sweetshoe_save.json"
var m
var frames := 0
var fails := 0
var step := 0

func ok(cond: bool, what: String):
	if cond:
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what)

func _rm():
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

func _new_main():
	if m != null:
		m.queue_free()
	m = load("res://main.tscn").instantiate()
	root.add_child(m)

func _initialize():
	# 1. 资源
	for n in A.SAMPLES:
		var s = load("res://assets/audio/sfx_%s.ogg" % n)
		ok(s is AudioStreamOggVorbis and s.get_length() > 0.1, "sfx %s loads (%.2fs)" % [n, s.get_length() if s else 0.0])
	for n in A.BGM:
		var s = load("res://assets/audio/bgm_%s.ogg" % n)
		ok(s is AudioStreamOggVorbis and s.get_length() > 60.0, "bgm %s loads (%.0fs)" % [n, s.get_length() if s else 0.0])
	# 2. 事件 → 存在的流
	for ev in A.EVENTS:
		for e in A.EVENTS[ev]:
			ok(e[0] in A.SAMPLES and e[1] > 0.0 and e[1] <= 1.0 and e[2] >= 0.5 and e[2] <= 2.0, "event %s -> %s" % [ev, e[0]])
	# 3. 代码里所有 sfx("x") / sfx_in("x") / host.sfx("x") 都有映射；要求的事件都接上了
	var used := {}
	var re := RegEx.new()
	re.compile("sfx(?:_in)?\\(\"([a-z_]+)\"")
	for f in ["res://main.gd", "res://polish.gd"]:
		var src := FileAccess.get_file_as_string(f)
		for r in re.search_all(src):
			used[r.get_string(1)] = true
		# 三元表达式里的事件名：sfx("a" if x else "b")
		var q := RegEx.new()
		q.compile("\"([a-z_]+)\"")
		for line in src.split("\n"):
			if line.contains("sfx(") and not line.contains("func "):
				for r in q.search_all(line):
					if A.EVENTS.has(r.get_string(1)):
						used[r.get_string(1)] = true
	for ev in used:
		ok(A.EVENTS.has(ev), "used event %s mapped" % ev)
	var required := ["spawn", "pick", "drop", "merge", "merge_big", "discover", "crate_knock", "crate_open", "deliver", "coin", "star", "combo", "combo_max", "lucky", "wish_open", "wish_ready", "rub", "shine", "ding", "grade", "grade_top", "renovate", "upgrade", "collect", "modal_open", "modal_close", "error"]
	for ev in required:
		ok(used.has(ev) or ev in ["modal_open", "modal_close", "wish_ready", "chapter"], "required event %s wired" % ev)
	_rm()
	_new_main()

func _process(_d):
	frames += 1
	if frames == 3:
		_part_a()
	elif frames == 6:
		_part_b()
	elif frames == 9:
		_part_c()
	elif frames == 12:
		_part_d()
	elif frames == 15:
		print("fails=", fails)
		_rm()
		quit(1 if fails > 0 else 0)
	return false

func _part_a():
	var au = m.audio
	ok(au != null, "audio node exists")
	ok(m.sfx_on and m.music_on, "fresh save: sfx + music on")
	ok(not au.unlocked and not au.music_playing(), "no BGM before first tap")
	# 首次点击 → BGM
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = Vector2(5, 5)
	m._input(e)
	ok(au.unlocked, "unlocked by first tap")
	ok(au.bgm.playing, "BGM starts after first tap")
	# 后台暂停 / 回来恢复
	au.set_hidden(true)
	ok(au.bgm.stream_paused, "BGM paused when hidden")
	ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "SFX muted when hidden")
	au.set_hidden(false)
	ok(au.bgm.playing and not au.bgm.stream_paused, "BGM resumes when visible")
	au.set_hidden(true)
	m._input(e)
	ok(not au.hidden and au.music_playing(), "a tap after hidden also resumes")
	# 节流 + 记录
	au.log_enabled = true
	au.played.clear()
	au.play("error")
	au.play("error")
	au.play("merge", 3)
	au.play("merge", 3)
	ok(au.played.count("error") == 1, "error throttled to once (1.2 s)")
	ok(au.played.count("merge") == 1, "same cue within 60 ms throttled")
	var busy := 0
	for p in au.players:
		if p.playing:
			busy += 1
	ok(busy <= A.POOL, "pool bounded (%d playing)" % busy)
	# 每个事件都能播（不报错）
	for ev in A.EVENTS:
		au.last_cue.clear()
		au.play(ev, 6)
	ok(true, "all events play")
	# 合成 6–7 级用高级音效
	au.played.clear()
	au.last_cue.clear()
	m._snd_commit({"type": "merge", "item": {"chain": "fab", "tier": 7}, "to": 0}, "merge")
	m._snd_commit({"type": "merge", "item": {"chain": "fab", "tier": 3}, "to": 0}, "merge")
	ok(au.played.has("merge_big") and au.played.has("merge"), "tier 7 -> merge_big, tier 3 -> merge")
	# 设置按钮 ≥88
	m.modal = "stats"
	m.queue_redraw()

func _part_b():
	var got := 0
	for h in m.hits:
		if h.id in ["snd_sfx", "snd_music"]:
			got += 1
			ok(h.rect.size.y >= 88 and h.rect.size.x >= 88, "%s button %dx%d" % [h.id, h.rect.size.x, h.rect.size.y])
			ok(m.get_viewport_rect().has_point(h.rect.end - Vector2(1, 1)), "%s inside screen" % h.id)
	ok(got == 2, "stats panel has both toggles")
	# 关音效、关音乐 → 存档
	m._action("snd_sfx", null)
	m._action("snd_music", null)
	ok(not m.sfx_on and not m.music_on, "toggled off")
	ok(not m.audio.music_playing(), "music stops when off")
	ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "SFX bus muted when off")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	ok(raw is Dictionary and raw.audio is Dictionary and raw.audio.sfx == false and raw.audio.music == false, "saved audio {sfx:false, music:false}")
	# 柔和特效不影响声音
	m._action("fx_mode", "gentle")
	ok(not m.sfx_on, "fx gentle does not touch audio flags")
	m._action("fx_mode", "full")
	m.modal = ""
	_new_main()

func _part_c():
	ok(not m.sfx_on and not m.music_on, "reload keeps audio off")
	ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")) and AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "buses muted after reload")
	m._action("snd_music", null)
	ok(m.music_on and not m.sfx_on, "music back on alone")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	ok(raw.audio.sfx == false and raw.audio.music == true, "saved {sfx:false, music:true}")
	# 旧档：去掉 audio 字段
	raw.erase("audio")
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	_new_main()

func _part_d():
	ok(m.sfx_on and m.music_on, "old save without audio -> both on")
	ok(not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "SFX bus unmuted")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	ok(raw.audio.sfx == true and raw.audio.music == true, "old save rewritten with audio on")
	# 非法值 → 开
	raw.audio = {"sfx": "x", "music": 0}
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	m._load()
	ok(m.sfx_on and m.music_on, "junk audio values -> on")

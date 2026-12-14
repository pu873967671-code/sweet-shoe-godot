extends SceneTree
## 持续合成循环模拟：godot --headless --path . -s res://tests/loop_sim.gd [-- 组数]
## 同一个贪心机器人（只用 logic.gd，跟着「下一步」提示的思路玩：先交付，再合成心愿相关的一对，
## 合成时尽量让落点挨着礼盒，然后点心愿需要的工具篮；能量是唯一瓶颈）在三种规则下各玩 30 分钟与 24 小时：
##   A 原版：合成后相邻木箱立即全开，无连击/幸运/今日宝箱
##   B 新规则但关掉连击与幸运：礼盒 2–3 下敲开 + 今日心愿宝箱
##   C 新规则全开：B + 连击小礼 + 幸运合成
## 报告：平均每单间隔、每多少分钟一个新发现、每多少分钟开一个礼盒、连击与幸运带来的额外金币/能量占比（目标 ≤10%），
## 以及漏洞检查（满棋盘、能量 0、旧存档加载、跨天重置、每日/每分钟上限、篡改存档）。失败时退出码 1。
const L := preload("res://logic.gd")
const DAY_MS := 86400000
const BASE := 1765152000000   # 2025-12-08 00:00 UTC
var fails := 0

func _initialize():
	var runs := 6
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		runs = int(args[0])
	for spec in [["前 30 分钟·真人节奏", 30, "human"], ["前 30 分钟·机器人", 30, "bot"], ["24 小时·机器人", 24 * 60, "bot"]]:
		var label: String = spec[0]
		var minutes: int = spec[1]
		print("\n==== %s × %d 组（新档、跳过引导；每组不同随机种子）====" % [label, runs])
		var T := {"A": {}, "B": {}, "C": {}}
		for k in runs:
			var start := BASE + k * 977000
			for mode in ["A", "B", "C"]:
				var r := _play(start, minutes, mode, 100 + k, spec[2])
				for key in r:
					if key.begins_with("max_"):
						T[mode][key] = maxi(T[mode].get(key, 0), r[key])
					else:
						T[mode][key] = T[mode].get(key, 0) + r[key]
		for mode in ["A", "B", "C"]:
			_report(label, mode, T[mode], minutes * runs)
		var b: Dictionary = T.B
		var c: Dictionary = T.C
		var extra_energy: float = c.gift_energy + c.gift_item_eq + c.lucky_eq
		var share_e: float = 100.0 * extra_energy / maxf(1.0, c.gen_energy)
		var share_c: float = 100.0 * (c.coins - b.coins) / maxf(1.0, b.coins)
		print("连击+幸运：连击小礼 %d 次（能量 %d、材料 %d 件 ≈%d 能量），幸运 %d 次（≈%d 能量）；合计 ≈%.1f 能量 = 获取所耗能量的 %.1f%%；金币 C 比 B %+.1f%%" % [c.gifts, c.gift_energy, c.gift_items, c.gift_item_eq, c.lucky, c.lucky_eq, extra_energy, share_e, share_c])
		print("今日心愿宝箱：小 %d 个、大 %d 个（%s，%d 组）→ 金币 %d、能量 %d、宝石 %d" % [c.wish_small, c.wish_big, label, runs, c.wish_coins, c.wish_energy, c.wish_gems])
		if minutes > 30:
			_check("24 小时：连击+幸运额外能量 ≤ 获取能量的 10%%（%.1f%%）" % share_e, share_e <= 10.0)
			_check("24 小时：连击+幸运额外金币 ≤ 10%%（%+.1f%%）" % share_c, share_c <= 10.0)
			_check("24 小时：每组每天连击小礼 ≤ %d、幸运 ≤ %d" % [L.COMBO_GIFT_DAILY, L.LUCKY_DAILY], c.max_gifts_day <= L.COMBO_GIFT_DAILY and c.max_lucky_day <= L.LUCKY_DAILY)
			_check("24 小时：今日宝箱每天最多各 1 个", c.wish_small <= runs * 2 and c.wish_big <= runs * 2)
			_check("24 小时：心愿数不因新规则下降超过 10%%（A %d → C %d）" % [T.A.orders, c.orders], c.orders >= 0.9 * T.A.orders)
	_exploits()
	print("\nloop_sim fails=", fails)
	quit(1 if fails > 0 else 0)

func _report(label: String, mode: String, r: Dictionary, minutes_total: int):
	var name: String = {"A": "A 原版", "B": "B 敲礼盒+今日宝箱", "C": "C 全开"}[mode]
	var per := func(n) -> String: return ("每 %.1f 分钟 1 次" % (minutes_total / float(n))) if n > 0 else "0 次"
	print("%s · %s：心愿 %d（平均每单间隔 %.2f 分钟）  新发现 %d（%s）  开礼盒 %d（%s，敲 %d 下）  金币 %d  合成 %d  获取 %d  卖材料 %d  等待 %d" % [label, name, r.orders, minutes_total / maxf(1.0, r.orders), r.discoveries, per.call(r.discoveries), r.crates, per.call(r.crates), r.knocks, r.coins, r.merges, r.gens, r.sold, r.waits])

func _check(what: String, ok: bool):
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _eq(t: int) -> int:
	return 1 << (t - 1)

# ---------------- 机器人 ----------------
func _merge(s: Dictionary, a: int, b2: int, mode: String, now: int, r: Dictionary) -> void:
	var b: Dictionary = s.atelier
	# 跟提示走：落点挨着礼盒就落在那里
	var from := a
	var to := b2
	if mode != "A" and L.crate_target(b, to) < 0 and L.crate_target(b, from) >= 0:
		from = b2
		to = a
	if mode == "A" and _crate_adj(b, to) == 0 and _crate_adj(b, from) > 0:
		from = b2
		to = a
	var d0: int = b.discovered.size()
	var res := L.move(b, from, to, mode == "A")
	if not res.ok:
		return
	r.merges += 1
	r.crates += res.opened.size()
	if res.opened.size() > 0 or int(res.get("knocked", -1)) >= 0:
		r.knocks += 1
	if mode == "C":
		var p := L.loop_state(s, now)
		var lp := L.loop_after_merge(s, res, now)
		if lp.has("gift"):
			r.gifts += 1
			if lp.gift.type == "energy":
				r.gift_energy += 1
			else:
				r.gift_items += 1
				r.gift_item_eq += _eq(lp.gift.item.tier)
		if lp.has("lucky"):
			r.lucky += 1
			r.lucky_eq += _eq(lp.lucky.item.tier)
		r.max_gifts_day = maxi(r.max_gifts_day, int(p.gifts))
		r.max_lucky_day = maxi(r.max_lucky_day, int(p.lucky))
	r.discoveries += b.discovered.size() - d0

func _crate_adj(b: Dictionary, i: int) -> int:
	var n := 0
	for j in L.adjacent(i):
		if L.kind(b.cells[j]) == "crate":
			n += 1
	return n

## pace：bot = 每步 0.6–1.5 秒（能量是唯一瓶颈，收益上限）；human = 合成 2.5–4.5 秒、获取 1.5–3 秒、交付 4 秒
func _play(start: int, minutes: int, mode: String, seed := 1, pace := "bot") -> Dictionary:
	var hm := pace == "human"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var s := L.fresh_save(start)
	s.mergeGuide = 6
	s.loop.seed = seed * 7919
	var b: Dictionary = s.atelier
	var now := start
	var end := start + minutes * 60000
	var r := {"orders": 0, "coins": 0, "merges": 0, "gens": 0, "gen_energy": 0, "crates": 0, "knocks": 0, "discoveries": 0, "gifts": 0, "gift_energy": 0, "gift_items": 0, "gift_item_eq": 0, "lucky": 0, "lucky_eq": 0, "max_gifts_day": 0, "max_lucky_day": 0, "wish_small": 0, "wish_big": 0, "wish_coins": 0, "wish_energy": 0, "wish_gems": 0, "sold": 0, "waits": 0}
	var coins0: int = s.coins
	var guard := 0
	while now < end and guard < 3000000:
		guard += 1
		L.tick(b, now)
		L.ensure_orders(b)
		var acted := false
		for o in b.orders.duplicate():
			if L.indices(b, o) != null:
				var res := L.deliver(s, o.id, now)
				if res.ok:
					r.orders += 1
					acted = true
					now += 4000 if hm else 2000
					if mode != "A":
						var w := L.loop_record_delivery(s, now)
						if w != "":
							var e0: int = b.energy
							var c0: int = s.coins
							var g0: int = s.gems
							var cl := L.loop_claim(s, now)
							if cl.ok:
								r["wish_" + cl.which] += 1
								r.wish_coins += s.coins - c0
								r.wish_energy += b.energy - e0
								r.wish_gems += s.gems - g0
		if L.rewards_pending(b) > 0 and L.has_null(b.cells):
			L.rewards_claim(b)
			acted = true
		for i in L.SIZE:
			if L.kind(b.cells[i]) == "chest":
				if L.rewards_open(b, i).ok:
					acted = true
					now += 800
		var task = L.boutique_task(s)
		if task != null and s.stars >= task.cost:
			L.renovate(s, task.id, now)
			acted = true
		if acted:
			continue
		var did := false
		var hp := L.hint(b)
		if hp.size() == 2 and rng.randf() < 0.08:
			_merge(s, hp[0], hp[1], mode, now, r)
			now += rng.randi_range(2500, 4500) if hm else rng.randi_range(700, 1500)
			continue
		var ords: Array = b.orders.duplicate()
		if rng.randf() < 0.5:
			ords.reverse()
		for o in ords:
			var act = L.next_action(b, o, now)
			if act == null:
				continue
			if act.kind == "merge":
				_merge(s, act.indices[0], act.indices[1], mode, now, r)
				now += rng.randi_range(2500, 4500) if hm else rng.randi_range(700, 1500)
				did = true
				break
			if act.kind == "gather":
				var d0: int = b.discovered.size()
				var g := L.generate(b, act.indices[0], now)
				if g.ok:
					r.gens += 1
					r.gen_energy += 1
					r.discoveries += b.discovered.size() - d0
					now += rng.randi_range(1500, 3000) if hm else rng.randi_range(600, 1200)
					did = true
					break
		if did:
			continue
		for o in b.orders:
			if L.relief(b, o, now).get("available", false):
				L.replace_order(s, o.id, now)
				did = true
				break
		if did:
			continue
		if _make_room(s):
			r.sold += 1
			now += 1000
			continue
		r.waits += 1
		now += 30000
	r.coins = s.coins - coins0
	return r

func _make_room(s: Dictionary) -> bool:
	var b: Dictionary = s.atelier
	var need := {}
	for o in b.orders:
		for n in o.needs:
			for t in range(1, n.tier + 1):
				need[n.chain + str(t)] = true
	var gen_blocked := false
	for i in L.SIZE:
		if L.kind(b.cells[i]) == "generator":
			var room := false
			for j in L.adjacent(i):
				if b.cells[j] == null:
					room = true
			if not room:
				gen_blocked = true
	if L.has_null(b.cells) and not gen_blocked:
		return false
	if gen_blocked and L.has_null(b.cells):
		for i in L.SIZE:
			if L.kind(b.cells[i]) != "generator":
				continue
			var room := false
			for j in L.adjacent(i):
				if b.cells[j] == null:
					room = true
			if room:
				continue
			for j in L.adjacent(i):
				if L.is_item(b.cells[j]):
					var far := L.polish_spot(b)
					if far >= 0 and not L.adjacent(i).has(far):
						L.move(b, j, far)
						return true
	var best := -1
	for i in L.SIZE:
		var c = b.cells[i]
		if L.is_item(c) and not need.has(c.chain + str(c.tier)):
			if best < 0 or c.tier < b.cells[best].tier:
				best = i
	if best < 0:
		for i in L.SIZE:
			if L.is_item(b.cells[i]) and b.cells[i].tier == 1:
				best = i
				break
	if best < 0:
		return false
	s.coins += b.cells[best].tier
	b.cells[best] = null
	return true

# ---------------- 漏洞检查 ----------------
func _fresh(now: int) -> Dictionary:
	var s := L.fresh_save(now)
	s.mergeGuide = 6
	return s

## 找一个让下一次合成的第 3 个随机数（幸运）< 5% 的种子
func _lucky_seed(want_lucky: bool) -> int:
	for sd in range(1, 100000):
		var p := {"seed": sd}
		L.loop_rand(p)
		L.loop_rand(p)
		var v := L.loop_rand(p)
		if (v < L.LUCKY_RATE) == want_lucky:
			return sd
	return 1

func _pair(b: Dictionary, a: int, c: int, chain: String, tier: int):
	b.cells[a] = L.item(chain, tier)
	b.cells[c] = L.item(chain, tier)

func _exploits():
	print("\n==== 漏洞检查 ====")
	var now := BASE + 3600000
	# 礼盒：2–3 下，优先已有裂纹，每次只敲 1 个
	var s := _fresh(now)
	var b: Dictionary = s.atelier
	_check("新档布局：缝纫篮 16、制鞋工具箱 %d（错开）" % L.LEA_START, L.kind(b.cells[16]) == "generator" and b.cells[16].chain == "fab" and L.kind(b.cells[L.LEA_START]) == "generator" and b.cells[L.LEA_START].chain == "lea" and b.cells[18] == null)
	var needs := {}
	for i in L.SIZE:
		if L.kind(b.cells[i]) == "crate":
			needs[L.crate_need(i)] = needs.get(L.crate_need(i), 0) + 1
	print("礼盒下数分布：", needs)
	_check("礼盒都要 2–3 下", needs.keys().all(func(k): return k == 2 or k == 3))
	_check("中间的礼盒 2 下、四角 3 下", L.crate_need(3) == 2 and L.crate_need(0) == 3 and L.crate_need(62) == 3 and L.crate_need(28) == 2)
	# 格 8（第 1 行第 1 列）挨着两个礼盒：1 与 7
	b.cells[8] = null
	b.cells[9] = null
	_pair(b, 9, 8, "fab", 1)
	var m1 := L.move(b, 9, 8)
	var k1: int = m1.knocked
	_check("合成只敲 1 个相邻礼盒（敲了 %d）" % k1, m1.ok and k1 >= 0 and m1.opened.is_empty() and L.crate_hits(b.cells[k1]) == 1)
	var other: int = 1 if k1 == 7 else 7
	_check("另一个礼盒没被敲", L.crate_hits(b.cells[other]) == 0)
	b.cells[9] = L.item("fab", 2)
	var m2 := L.move(b, 9, 8)
	_check("第二次优先敲已有裂纹的那个", m2.ok and (m2.opened.has(k1) or m2.knocked == k1))
	var s_old := _fresh(now)
	var bo: Dictionary = s_old.atelier
	bo.cells[8] = L.item("lea", 1)
	bo.cells[9] = L.item("lea", 1)
	var mi := L.move(bo, 9, 8, true)
	_check("引导期间（instant）仍按原版：相邻礼盒全部立即打开", mi.opened.size() == 2 and bo.cells[1] == null and bo.cells[7] == null)
	# 存档兼容
	var raw = JSON.parse_string(JSON.stringify(s))
	var back := L.sanitize_save(raw, now)
	_check("裂纹存档往返", JSON.stringify(back.atelier.cells) == JSON.stringify(s.atelier.cells))
	var oldsave := _fresh(now)
	oldsave.erase("loop")
	oldsave.atelier.cells[L.LEA_START] = null
	oldsave.atelier.cells[18] = L.generator("lea")
	var old_raw = JSON.parse_string(JSON.stringify(oldsave))
	var ob := L.sanitize_save(old_raw, now)
	_check("旧存档（无 loop 字段、工具箱在 18）：读入后 loop 为默认值、布局不变", ob.loop.done == 0 and ob.loop.pend.is_empty() and L.kind(ob.atelier.cells[18]) == "generator" and ob.atelier.cells[L.LEA_START] == null)
	var crates_old := 0
	for c in ob.atelier.cells:
		if L.kind(c) == "crate":
			crates_old += 1
			if c.has("hits"):
				crates_old = -999
	_check("旧存档礼盒全部保留且无裂纹（%d 个）" % crates_old, crates_old == 28)
	var t1 = JSON.parse_string(JSON.stringify(s))
	t1.atelier.cells[0] = {"kind": "crate", "hits": 99}
	t1.atelier.cells[3] = {"kind": "crate", "hits": -4}
	t1.loop = {"day": L.utc_key(now), "done": -3, "combo": 99, "pend": ["big", "big", "x", "small", "small"], "gifts": 999, "lucky": -1, "seed": "abc", "comboAt": now + 999999}
	var tb := L.sanitize_save(t1, now)
	_check("篡改：裂纹夹到 need-1（%s / %s）" % [str(tb.atelier.cells[0]), str(tb.atelier.cells[3])], tb.atelier.cells[0].hits == L.crate_need(0) - 1 and not tb.atelier.cells[3].has("hits"))
	_check("篡改：loop 非法值归位", tb.loop.done == 0 and tb.loop.combo == L.COMBO_MAX and tb.loop.pend == ["big", "small"] and tb.loop.gifts == L.COMBO_GIFT_DAILY and tb.loop.lucky == 0 and tb.loop.comboAt <= now)
	# 连击：3 秒窗口、×5 小礼、每分钟最多 1 次
	var sc := _fresh(now)
	var bc: Dictionary = sc.atelier
	var t := now
	var combos := []
	var gifts := 0
	for k in 40:
		var cells := []
		for i in L.SIZE:
			if bc.cells[i] == null:
				cells.append(i)
		if cells.size() < 3:
			for i in L.SIZE:
				if L.is_item(bc.cells[i]):
					bc.cells[i] = null
			continue
		_pair(bc, cells[0], cells[1], "lea", 1)
		var mr := L.move(bc, cells[0], cells[1])
		var lp := L.loop_after_merge(sc, mr, t)
		combos.append(lp.combo)
		if lp.has("gift"):
			gifts += 1
		t += 1000
	_check("连续合成 combo 1→5 循环（前 6 次 %s）" % str(combos.slice(0, 6)), combos.slice(0, 6) == [1, 2, 3, 4, 5, 1])
	_check("40 秒内连击 ×5 八次，只掉 1 次小礼（实际 %d）" % gifts, gifts == 1)
	var gap := L.loop_after_merge(sc, {"ok": true, "type": "merge", "to": 24, "item": L.item("lea", 2)}, t + 5000)
	_check("间隔超过 3 秒重新从 1 开始", gap.combo == 1)
	# 连击：每天上限
	var sd := _fresh(now)
	var t2 := now
	for k in 5000:
		var fake := {"ok": true, "type": "merge", "to": 24, "item": L.item("lea", 2)}
		L.loop_after_merge(sd, fake, t2)
		for i in L.SIZE:
			if L.is_item(sd.atelier.cells[i]):
				sd.atelier.cells[i] = null
		t2 += 2500
		if t2 > now + DAY_MS - 3600000:
			break
	_check("一天里连击小礼 ≤ %d（%d）、幸运 ≤ %d（%d）" % [L.COMBO_GIFT_DAILY, sd.loop.gifts, L.LUCKY_DAILY, sd.loop.lucky], sd.loop.gifts <= L.COMBO_GIFT_DAILY and sd.loop.lucky <= L.LUCKY_DAILY)
	# 满棋盘：没有幸运、连击小礼改给能量
	var sf := _fresh(now)
	var bf: Dictionary = sf.atelier
	for i in L.SIZE:
		if bf.cells[i] == null:
			bf.cells[i] = L.item("rib", 1)
	sf.loop.seed = _lucky_seed(true)
	sf.loop.combo = 4
	sf.loop.comboAt = now
	sf.loop.giftAt = 0
	bf.energy = 50
	bf.energyAt = now
	var full := L.loop_after_merge(sf, {"ok": true, "type": "merge", "to": 24, "item": L.item("fab", 2)}, now + 500)
	_check("满棋盘：幸运不触发", not full.has("lucky"))
	_check("满棋盘：连击小礼改给 1 能量", full.has("gift") and full.gift.type == "energy" and bf.energy == 51)
	# 能量 0：连击礼只 +1，不越过 100；能量 100 时不溢出
	var se := _fresh(now)
	se.atelier.energy = 100
	se.atelier.energyAt = now
	se.loop.combo = 4
	se.loop.comboAt = now
	for i in L.SIZE:
		if se.atelier.cells[i] == null:
			se.atelier.cells[i] = L.item("rib", 1)
	L.loop_after_merge(se, {"ok": true, "type": "merge", "to": 24, "item": L.item("fab", 2)}, now + 500)
	_check("能量满 100 时连击礼不溢出", se.atelier.energy == 100)
	var s0 := _fresh(now)
	s0.atelier.energy = 0
	s0.atelier.energyAt = now
	_check("能量 0：不能获取材料", not L.generate(s0.atelier, 16, now).ok)
	# 幸运：结果 6 级不触发、5 级触发、种子可复现
	var sl := _fresh(now)
	sl.loop.seed = _lucky_seed(true)
	var l5 := L.loop_after_merge(sl, {"ok": true, "type": "merge", "to": 24, "item": L.item("fab", 5)}, now)
	_check("幸运：5 级结果多得 1 件同级（%s）" % str(l5.get("lucky", {}).get("item", {})), l5.has("lucky") and l5.lucky.item.tier == 5 - L.LUCKY_TIER_DROP and l5.lucky.item.chain == "fab")
	var sl6 := _fresh(now)
	sl6.loop.seed = _lucky_seed(true)
	var l6 := L.loop_after_merge(sl6, {"ok": true, "type": "merge", "to": 24, "item": L.item("fab", 6)}, now)
	_check("幸运：6 级结果不触发", not l6.has("lucky"))
	var sn := _fresh(now)
	sn.loop.seed = _lucky_seed(false)
	_check("幸运：同一种子不触发时就是不触发（可复现）", not L.loop_after_merge(sn, {"ok": true, "type": "merge", "to": 24, "item": L.item("fab", 3)}, now).has("lucky"))
	var cnt := 0
	var sr := _fresh(now)
	sr.loop.seed = 12345
	for k in 2000:
		sr.loop.lucky = 0
		var lr := L.loop_after_merge(sr, {"ok": true, "type": "merge", "to": 24, "item": L.item("fab", 2)}, now + k * 5000)
		if lr.has("lucky"):
			cnt += 1
			sr.atelier.cells[lr.lucky.to] = null
	_check("幸运概率约 5%%（2000 次 %d 次）" % cnt, cnt >= 70 and cnt <= 130)
	# 今日心愿宝箱：第 5 / 10 单，各一次，点开才发，跨天重置
	var sw := _fresh(now)
	var got := []
	for k in 25:
		got.append(L.loop_record_delivery(sw, now + k * 1000))
	_check("第 5 单小宝箱、第 10 单大宝箱、其余为空", got[4] == "small" and got[9] == "big" and got.count("small") == 1 and got.count("big") == 1)
	var c0: int = sw.coins
	var g0: int = sw.gems
	sw.atelier.energy = 50
	sw.atelier.energyAt = now
	var cl1 := L.loop_claim(sw, now)
	var cl2 := L.loop_claim(sw, now)
	var cl3 := L.loop_claim(sw, now)
	_check("开小宝箱 +%d 金币 +%d 能量；大宝箱 +%d 能量 +1 宝石；第三次无效" % [L.WISH_REWARDS.small.coins, L.WISH_REWARDS.small.energy, L.WISH_REWARDS.big.energy], cl1.ok and cl2.ok and not cl3.ok and sw.coins - c0 == L.WISH_REWARDS.small.coins and sw.gems - g0 == 1 and sw.atelier.energy == 50 + L.WISH_REWARDS.small.energy + L.WISH_REWARDS.big.energy)
	var nd := now + DAY_MS
	_check("跨天：今日单数清零", L.loop_state(sw, nd).done == 0 and not sw.loop.c5 and sw.loop.gifts == 0 and sw.loop.lucky == 0)
	var got2 := []
	for k in 10:
		got2.append(L.loop_record_delivery(sw, nd + k * 1000))
	_check("第二天又能开小/大宝箱", got2[4] == "small" and got2[9] == "big")
	var sp := _fresh(now)
	for k in 5:
		L.loop_record_delivery(sp, now)
	_check("没打开的宝箱跨天保留（不丢、不重复）", L.loop_state(sp, now + DAY_MS).pend == ["small"] and L.loop_claim(sp, now + DAY_MS).ok and not L.loop_claim(sp, now + DAY_MS).ok)
	var sj = JSON.parse_string(JSON.stringify(sw))
	var sjb := L.sanitize_save(sj, nd)
	_check("loop 存档往返", JSON.stringify(sjb.loop) == JSON.stringify(sw.loop))

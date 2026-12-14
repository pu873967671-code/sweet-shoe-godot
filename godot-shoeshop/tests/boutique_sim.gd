extends SceneTree
## 精品店（家具功能 + 金币升级 + 鞋架营业）经济模拟：
## godot --headless --path . -s res://tests/boutique_sim.gd [-- 组数 [场景]]   场景：all（默认）/ human / bot / life / exploit
## 同一个贪心机器人（逻辑同 loop_sim：先交付 → 心愿相关合成 → 心愿需要的工具篮；连击/幸运/今日宝箱全开；
## 有脏鞋就擦到 3 星（新版：鞋架开着但满了就先留着等空位）；星星够就翻新；金币够就买最便宜的升级；鞋架有空就摆擦好的鞋和 5 级以上作品；定时领收银台）。
##   A 对照：家具没有功能（perks_off）、没有营业、擦鞋金币直接发
##   B 新版：★ 功能 + ★★/★★★（星星 + 金币）+ 鞋架营业
## 场景：前 2 小时·真人节奏（合成 2.5–4.5 s、获取 1.5–3 s，每 10 分钟看一次精品店）；
##       24 小时·机器人（能量瓶颈，收益上限，每 10 分钟看一次）；
##       24 小时·真人作息（玩 2 h → 离开 6 h → 玩 2 h → 离开 4 h → 玩 2 h → 睡 8 h，离线靠鞋架营业）；
##       6 天·真人作息（同上每天 6 小时，看星星 / 升级几天用完）。
## 报告：每小时金币余额、营业收入 / 心愿收入（目标 15–25%）、每单间隔、星星何时用完、升级进度；最后跑漏洞检查。失败时退出码 1。
const L := preload("res://logic.gd")
const BASE := 1765152000000   # 2025-12-08 00:00 UTC
var fails := 0

func _initialize():
	var runs := 6
	var only := "all"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		runs = int(args[0])
	if args.size() > 1:
		only = args[1]
	var specs := [["前 2 小时·真人节奏", 120, "human", "human"], ["24 小时·机器人", 24 * 60, "bot", "bot"], ["24 小时·真人作息", 24 * 60, "human", "life"], ["6 天·真人作息", 6 * 24 * 60, "human", "days"]]
	for spec in specs:
		if only != "all" and only != spec[3]:
			continue
		_scenario(spec[0], spec[1], spec[2], spec[3], runs)
	if only == "all" or only == "exploit":
		_exploits()
	print("\nboutique_sim fails=", fails)
	quit(1 if fails > 0 else 0)

func _scenario(label: String, minutes: int, pace: String, kind: String, runs: int):
	print("\n==== %s × %d 组（新档、跳过引导）====" % [label, runs])
	var hours := minutes / 60
	var T := {"A": {}, "B": {}}
	var bal := {"A": [], "B": []}
	for mode in ["A", "B"]:
		for h in hours + 1:
			bal[mode].append(0.0)
	for k in runs:
		var start := BASE + k * 977000
		for mode in ["A", "B"]:
			L.perks_off = mode == "A"
			var r := _play(start, minutes, mode, 100 + k, pace, kind)
			L.perks_off = false
			for key in r:
				if key == "bal":
					for h in r.bal.size():
						bal[mode][h] += r.bal[h] / float(runs)
				elif key.begins_with("day_"):
					if not T[mode].has(key):
						T[mode][key] = []
						for d in r[key].size():
							T[mode][key].append(0.0)
					for d in r[key].size():
						T[mode][key][d] += r[key][d] / float(runs)
				elif key == "done_up_list":
					if not T[mode].has(key):
						T[mode][key] = []
					T[mode][key].append(r[key])
				elif key.begins_with("max_"):
					T[mode][key] = maxi(T[mode].get(key, 0), r[key])
				elif key.begins_with("min_"):
					T[mode][key] = mini(T[mode].get(key, 1 << 40), r[key])
				else:
					T[mode][key] = T[mode].get(key, 0) + r[key]
	for mode in ["A", "B"]:
		var t: Dictionary = T[mode]
		var play_min: float = t.play_ms / 60000.0
		print("%s · %s：心愿 %d（每单间隔 %.2f 分钟·按在玩时间）  心愿金币 %d  擦鞋金币 %d  营业金币 %d（领取 %d 次，卖出 %d 件：鞋 %d / 作品 %d）  升级花费 %d（%d 次）  营业星星 %d  翻新 %d/16×%d  获取 %d（免费 %d）" % [label, "A 对照（家具无功能）" if mode == "A" else "B 新版", t.orders, play_min / maxf(1, t.orders), t.wish_coins, t.polish_coins, t.shop_coins, t.collects, t.shop_sold, t.shop_shoes, t.shop_items, t.up_spent, t.ups, t.shop_stars, t.reno / runs, runs, t.gens, t.free_gens])
		if hours <= 24:
			var line := "  每小时金币余额（%d 组平均）：" % runs
			for h in bal[mode].size():
				line += " %dh=%d" % [h, int(bal[mode][h])]
			print(line)
		if mode == "B" and t.has("day_coins"):
			for d in t.day_coins.size():
				print("  第 %d 天结束：金币余额 %d · 星星余额 %.0f · 升级 %.1f/32 级（当天买 %.1f 次）· 当天心愿金币 %d · 营业 %d" % [d + 1, int(t.day_coins[d]), t.day_stars[d], t.day_levels[d], t.day_ups[d], int(t.day_wish[d]), int(t.day_shop[d])])
			print("  升级全满（星星用完）时间（天，按日历）：", t.done_up_list)
	var b: Dictionary = T.B
	var a: Dictionary = T.A
	var share: float = 100.0 * b.shop_coins / maxf(1.0, b.wish_coins)
	print("营业收入 / 心愿收入 = %.1f%%（目标 15–25%%）；擦鞋选「摆上鞋架」%d 次、直接收下 %d 次" % [share, b.pend_display, b.pend_take])
	print("每单间隔：A %.2f → B %.2f 分钟（%+.1f%% 心愿数）" % [a.play_ms / 60000.0 / maxf(1, a.orders), b.play_ms / 60000.0 / maxf(1, b.orders), 100.0 * (b.orders - a.orders) / maxf(1, a.orders)])
	var stars_done := "未翻完" if b.get("min_done16", 1 << 40) >= (1 << 40) else "最早 %.1f 小时" % (b.min_done16 / 60.0)
	print("星星：16 处翻完 %s（翻完的组 %d/%d）；结束时星星余额平均 %.1f（A %.1f）；擦鞋台升级买了 %d 次" % [stars_done, b.done16, runs, b.end_stars / float(runs), a.end_stars / float(runs), b.polish_buys])
	print("★★/★★★ 升级：结束时平均 %.1f / 32 级（满级 %d 组）；结束时金币余额 A %d / B %d" % [b.up_levels / float(runs), b.up_full, int(a.end_coins / runs), int(b.end_coins / runs)])
	var cpe: float = float(a.wish_coins) / maxf(1.0, a.gens)
	var best_item := 0.0
	for tier in L.SHOP_ITEM:
		best_item = maxf(best_item, L.SHOP_ITEM[tier][0] * 1.3 / float(1 << (tier - 1)))
	print("每点能量换金币：心愿 %.2f；鞋架上 5 级作品 %.2f、6 级 %.2f、7 级 %.2f（满级橱窗 ×1.3 后最高 %.2f）" % [cpe, L.SHOP_ITEM[5][0] / 16.0, L.SHOP_ITEM[6][0] / 32.0, L.SHOP_ITEM[7][0] / 64.0, best_item])
	_check("%s：高级作品陈列（满级橱窗）每能量金币 %.2f < 心愿 %.2f" % [label, best_item, cpe], best_item < cpe)
	if kind == "human" or kind == "life":
		print(("ok   " if share >= 15.0 and share <= 25.0 else "MISS ") + "%s：营业收入占心愿收入 15–25%%（%.1f%%）" % [label, share])
	_check("%s：营业收入 ≤ 心愿收入的 30%%（%.1f%%）" % [label, share], share <= 30.0)
	_check("%s：心愿数不因家具功能下降（A %d → B %d）" % [label, a.orders, b.orders], b.orders >= a.orders * 0.98)
	_check("%s：收银台从未超过上限" % label, b.max_over == 0)
	_check("%s：能量从未超过上限" % label, b.max_eover == 0)

func _check(what: String, ok: bool):
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

# ---------------- 机器人 ----------------
func _merge(s: Dictionary, a: int, b2: int, now: int) -> void:
	var b: Dictionary = s.atelier
	var from := a
	var to := b2
	if L.crate_target(b, to) < 0 and L.crate_target(b, from) >= 0:
		from = b2
		to = a
	var res := L.move(b, from, to, false)
	if res.ok:
		L.loop_after_merge(s, res, now)

func _needed(b: Dictionary) -> Dictionary:
	var need := {}
	for o in b.orders:
		for n in o.needs:
			for t in range(1, n.tier + 1):
				need[n.chain + str(t)] = true
	return need

## 看一眼精品店：领收银台、摆鞋架、买升级
func _visit(s: Dictionary, mode: String, now: int, r: Dictionary) -> void:
	if mode != "B":
		return
	L.shop_advance(s, now)
	var sp := L.shop_state(s, now)
	r.max_over = maxi(r.max_over, maxi(0, int(sp.cash) - L.shop_cap(s)))
	var c0: int = s.coins
	var st0: int = s.stars
	var col := L.shop_collect(s, now)
	if col.ok:
		r.collects += 1
		r.shop_coins += s.coins - c0
		r.shop_stars += s.stars - st0
	# 摆上 5 级以上、心愿用不到的作品
	var need := _needed(s.atelier)
	for i in L.SIZE:
		var c = s.atelier.cells[i]
		if L.is_item(c) and int(c.tier) >= L.SHOP_ITEM_MIN and not need.has(c.chain + str(c.tier)) and L.shop_free_slot(s, now) >= 0:
			if L.shop_place(s, -1, {"from": "cell", "index": i}, now).ok:
				r.shop_items += 1
	# ★★/★★★ 升级（星星 + 金币）：先保证下一处 ★ 翻新的星星，再买星星价最低、两样都够的
	var guard := 0
	while guard < 40:
		guard += 1
		var task = L.boutique_task(s)
		var reserve: int = int(task.cost) if task != null else 0
		var best := -1
		for i in L.boutique_count(s):
			if L.up_affordable(s, i) and int(s.stars) - L.up_stars(s, i) >= reserve:
				if best < 0 or L.up_stars(s, i) < L.up_stars(s, best):
					best = i
		if best < 0:
			break
		var cost2 := L.up_cost(s, best)
		if L.boutique_upgrade(s, best, now).ok:
			r.up_spent += cost2
			r.ups += 1
			r.cur_ups += 1

## kind：human / bot（一直在玩）；life = 作息表（在玩的时段内真人节奏）
func _play(start: int, minutes: int, mode: String, seed := 1, pace := "bot", kind := "bot") -> Dictionary:
	var hm := pace == "human"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var s := L.fresh_save(start)
	s.mergeGuide = 6
	s.loop.seed = seed * 7919
	s.shop = L.shop_sanitize(null, start)
	var b: Dictionary = s.atelier
	var now := start
	var end := start + minutes * 60000
	# 作息：[开始分钟, 结束分钟] 在玩
	var sessions := [[0, minutes]]
	if kind == "life":
		sessions = [[0, 120], [480, 600], [840, 960]]
	if kind == "days":
		sessions = []
		for d in minutes / 1440:
			for ss in [[0, 120], [480, 600], [840, 960]]:
				sessions.append([d * 1440 + ss[0], d * 1440 + ss[1]])
	var r := {"orders": 0, "wish_coins": 0, "polish_coins": 0, "shop_coins": 0, "shop_stars": 0, "collects": 0, "shop_sold": 0, "shop_shoes": 0, "shop_items": 0, "up_spent": 0, "ups": 0, "reno": 0, "gens": 0, "free_gens": 0, "pend_display": 0, "pend_take": 0, "play_ms": 0, "end_stars": 0, "end_coins": 0, "done16": 0, "polish_buys": 0, "up_levels": 0, "up_full": 0, "max_over": 0, "max_eover": 0, "bal": [], "cur_ups": 0}
	var days := maxi(1, minutes / 1440)
	if kind == "days":
		for key in ["day_coins", "day_stars", "day_levels", "day_ups", "day_wish", "day_shop"]:
			r[key] = []
			for d in days:
				r[key].append(0.0)
		r.done_up_list = -1.0
	var day_i := 0
	var w0 := 0
	var sh0 := 0
	var next_visit := start
	var next_hour := start
	var sold0 := 0
	var guard := 0
	var sess := 0
	while now < end and guard < 3000000:
		guard += 1
		while now >= next_hour and r.bal.size() <= minutes / 60:
			r.bal.append(int(s.coins))
			next_hour += 3600000
		# 不在玩的时段：直接跳到下一段（离线），回来先看精品店
		var m := (now - start) / 60000
		if kind == "days" and r.done_up_list < 0 and _all_up(s):
			r.done_up_list = snappedf((now - start) / 86400000.0, 0.01)
		if m >= int(sessions[sess][1]):
			sess += 1
			if sess >= sessions.size():
				break
			if kind == "days" and int(sessions[sess][0]) / 1440 > day_i:
				_visit(s, mode, start + int(sessions[sess][0]) * 60000 - 60000, r)
				_snap(s, r, day_i, w0, sh0)
				w0 = r.wish_coins
				sh0 = r.shop_coins
				day_i += 1
			now = start + int(sessions[sess][0]) * 60000
			L.tick(b, now)
			_visit(s, mode, now, r)
			next_visit = now + 600000
			continue
		var t0 := now
		L.tick(b, now)
		r.max_eover = maxi(r.max_eover, maxi(0, int(b.energy) - L.ecap(b)))
		L.ensure_orders(b)
		if now >= next_visit:
			_visit(s, mode, now, r)
			next_visit = now + 600000
			if mode == "B":
				L.shop_advance(s, now)
		var acted := false
		for o in b.orders.duplicate():
			if L.indices(b, o) != null:
				var person: int = o.person
				var c0: int = s.coins
				var res := L.deliver(s, o.id, now)
				if res.ok:
					r.orders += 1
					r.wish_coins += s.coins - c0
					acted = true
					now += 4000 if hm else 2000
					L.polish_after_delivery(s, person, now)
					var w := L.loop_record_delivery(s, now)
					if w != "":
						L.loop_claim(s, now)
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
			r.reno += 1
			if L.boutique_count(s) == 16:
				r.done16 += 1
				r.min_done16 = (now - start) / 60000
			acted = true
		if L.boutique_count(s) == 16:
			L.claim_daily(s, L.daily(s, now).key, now)
			for u in ["brush", "oil"]:
				if L.polish_buy(s, u).ok:
					r.polish_buys += 1
		# 擦鞋：有就擦到 3 星（真人 25 秒，机器人 20 秒；家具让它快一点）
		var di := L.dirty_index(b)
		# 新版：鞋架开着但没空位时，先不擦（擦好的鞋陈列比谢礼值钱得多，留着等空位）
		if di >= 0 and mode == "B" and L.shop_slot_count(s) > 0 and L.shop_free_slot(s, now) < 0:
			di = -1
		if di >= 0:
			var cost := L.polish_cost(s, di)
			if cost.kind == "cloth" or (cost.kind == "energy" and b.energy >= L.POLISH_ENERGY + 10):
				if L.polish_start(s, di, now).ok:
					var pm := L.polish_mults(s)
					now += int((25000 if hm else 20000) / (0.5 * float(pm.shine) + 0.5 * float(pm.clean)))
					var c1: int = s.coins
					var fin := L.polish_finish(s, di, 1.0, 1.0, now, mode == "B")
					if fin.ok:
						if fin.held:
							if L.shop_free_slot(s, now) >= 0:
								L.shop_place(s, -1, {"from": "pend"}, now)
								r.pend_display += 1
								r.shop_shoes += 1
							else:
								L.shop_take_pend(s, now)
								r.pend_take += 1
						r.polish_coins += s.coins - c1
					acted = true
		if acted:
			r.play_ms += now - t0
			continue
		var did := false
		var hp := L.hint(b)
		if hp.size() == 2 and rng.randf() < 0.08:
			_merge(s, hp[0], hp[1], now)
			now += rng.randi_range(2500, 4500) if hm else rng.randi_range(700, 1500)
			r.play_ms += now - t0
			continue
		var ords: Array = b.orders.duplicate()
		if rng.randf() < 0.5:
			ords.reverse()
		for o in ords:
			var act = L.next_action(b, o, now)
			if act == null:
				continue
			if act.kind == "merge":
				_merge(s, act.indices[0], act.indices[1], now)
				now += rng.randi_range(2500, 4500) if hm else rng.randi_range(700, 1500)
				did = true
				break
			if act.kind == "gather":
				var g := L.generate(b, act.indices[0], now)
				if g.ok:
					r.gens += 1
					if g.get("free", false):
						r.free_gens += 1
					now += rng.randi_range(1500, 3000) if hm else rng.randi_range(600, 1200)
					did = true
					break
		if not did:
			for o in b.orders:
				if L.relief(b, o, now).get("available", false):
					L.replace_order(s, o.id, now)
					did = true
					break
		if not did and _make_room(s, mode, now, r):
			now += 1000
			did = true
		if not did:
			now += 30000
		r.play_ms += now - t0
	# 收尾：最后看一次（离线卖出的也算进营业）
	if mode == "B":
		_visit(s, mode, end, r)
	if kind == "days":
		_snap(s, r, mini(day_i, days - 1), w0, sh0)
		if r.done_up_list < 0 and _all_up(s):
			r.done_up_list = snappedf(minutes / 1440.0, 0.01)
	while r.bal.size() <= minutes / 60:
		r.bal.append(int(s.coins))
	r.shop_sold = int(s.shop.get("sold", 0))
	r.end_stars = int(s.stars)
	r.end_coins = int(s.coins)
	var lv := 0
	for i in L.boutique_count(s):
		lv += L.piece_level(s, i) - 1
	r.up_levels = lv
	r.up_full = 1 if lv == 32 else 0
	return r

func _all_up(s: Dictionary) -> bool:
	if L.boutique_count(s) < 16:
		return false
	for i in 16:
		if L.piece_level(s, i) < 3:
			return false
	return true

func _snap(s: Dictionary, r: Dictionary, d: int, w0: int, sh0: int) -> void:
	r.day_coins[d] = float(s.coins)
	r.day_stars[d] = float(s.stars)
	var lv := 0
	for i in L.boutique_count(s):
		lv += L.piece_level(s, i) - 1
	r.day_levels[d] = float(lv)
	r.day_ups[d] = float(r.cur_ups)
	r.cur_ups = 0
	r.day_wish[d] = float(r.wish_coins - w0)
	r.day_shop[d] = float(r.shop_coins - sh0)

func _make_room(s: Dictionary, mode: String, now: int, r: Dictionary) -> bool:
	var b: Dictionary = s.atelier
	var need := _needed(b)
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
	# 新版：先把 5 级以上用不到的作品摆上鞋架
	if mode == "B":
		for i in L.SIZE:
			var c = b.cells[i]
			if L.is_item(c) and int(c.tier) >= L.SHOP_ITEM_MIN and not need.has(c.chain + str(c.tier)) and L.shop_free_slot(s, now) >= 0:
				if L.shop_place(s, -1, {"from": "cell", "index": i}, now).ok:
					r.shop_items += 1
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
func _st(now: int, completed := 16, up := []) -> Dictionary:
	var s := L.fresh_save(now)
	s.mergeGuide = 6
	s.boutique = {"completed": completed, "up": up}
	L.boutique_sync(s, now)
	s.shop = L.shop_sanitize(null, now, s)
	return s

func _fill(s: Dictionary, now: int, n: int, tier := 7):
	var sp := L.shop_state(s, now)
	for i in n:
		var e := {"k": "item", "chain": "fab", "tier": tier}
		var o := L.shop_offer(s, e)
		e.value = o[0]
		e.total = o[1]
		e.left = o[1]
		sp.slots[i] = e

func _exploits():
	print("\n==== 漏洞检查 ====")
	var now := BASE + 3 * 3600000
	var H := 3600000
	# 1 旧存档：只有 completed，没有 up / shop
	var old := {"version": 3, "atelier": L.fresh_save(now).atelier, "boutique": {"completed": 7}, "coins": 500, "stars": 3, "mergeGuide": 6}
	var so := L.sanitize_save(JSON.parse_string(JSON.stringify(old)), now)
	_check("旧存档：已翻新 7 处都算 ★、第 8 处未翻新", L.piece_level(so, 0) == 1 and L.piece_level(so, 6) == 1 and L.piece_level(so, 7) == 0)
	_check("旧存档：地毯 ★ → 能量上限 110，鞋架 2 格，收银台 %d" % L.PIECES[1].vals[1], L.ecap(so.atelier) == 110 and L.shop_slot_count(so) == 2 and L.shop_cap(so) == L.PIECES[1].vals[1])
	_check("旧存档：鞋架空、收银台 0", int(so.shop.cash) == 0 and so.shop.slots.all(func(e): return e == null) and so.shop.pend == null)
	_check("旧存档：心愿金币加成照旧（+14%）", L.order_reward({"needs": [{"chain": "fab", "tier": 3, "count": 1}]}, so).coins == int(round((6 + 4 * 3) * 1.14)))
	var old2 := {"atelier": {"cells": old.atelier.cells, "energy": 125, "energyAt": now - 10 * H}, "boutique": {"completed": 16, "up": [2]}}
	var so2 := L.sanitize_save(JSON.parse_string(JSON.stringify(old2)), now)
	_check("读档时按自己的能量上限恢复（地毯 ★★★ = 130）", int(so2.atelier.energy) == 130)
	# 2 篡改
	var bad := {"atelier": old.atelier, "boutique": {"completed": 3, "up": [9, -2, 2, 2, 2, 2]}, "coins": 10,
		"shop": {"cash": 99999, "stars": 999, "at": now + 999 * H, "hi": now - H, "slots": [{"k": "item", "chain": "fab", "tier": 3, "left": 1}, {"k": "item", "chain": "spk", "tier": 7, "left": 99999999999, "value": 99999, "total": 1}, {"k": "shoe", "shoe": 99, "grade": 3}, "x"],
		"pend": {"shoe": 1, "grade": 3, "coins": 99999}}}
	var sb := L.sanitize_save(JSON.parse_string(JSON.stringify(bad)), now)
	_check("篡改：up 夹到 0–2，未翻新的不算", L.boutique_up(sb) == [2, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	_check("篡改：收银台夹到上限（收银台 ★ = %d）" % L.PIECES[1].vals[1], int(sb.shop.cash) == L.PIECES[1].vals[1] and int(sb.shop.stars) <= 9)
	var e1 = sb.shop.slots[1]
	_check("篡改：4 级以下 / 坏数据 / 未知鞋款移除；价值与时长按表重算", sb.shop.slots[0] == null and sb.shop.slots[2] == null and sb.shop.slots[3] == null and e1 != null and int(e1.value) == L.SHOP_ITEM[7][0] and int(e1.left) == int(e1.total) and int(e1.total) == 180 * 60000)
	_check("篡改：待选谢礼金币夹到 ≤60", sb.shop.pend != null and int(sb.shop.pend.coins) <= 60)
	_check("篡改：at 在未来 = 已算到未来，不会多算（at = hi）", int(sb.shop.at) == int(sb.shop.hi) and L.shop_advance(sb, now + H).sold == 0)
	# 3 收银台上限 + 离线 8 小时
	var s := _st(now, 16, [0, 0, 2])          # 收银台 ★ = 80，鞋架 ★★★ = 6 格 + 大橱窗 ★ 1 格
	_fill(s, now, 7, 5)
	var adv := L.shop_advance(s, now + 30 * 24 * H)
	_check("拨快 30 天：收银台 ≤ 上限（%d / %d）" % [s.shop.cash, L.shop_cap(s)], int(s.shop.cash) <= L.shop_cap(s))
	var left_items := 0
	for e in s.shop.slots:
		if e != null:
			left_items += 1
	_check("收银台满了就停：还有 %d 件没卖（卖出 %d）" % [left_items, adv.sold], left_items > 0 and adv.sold == L.shop_cap(s) / int(L.shop_offer(s, {"k": "item", "tier": 5})[0]))
	var s2 := _st(now, 16, [2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2])
	_fill(s2, now, 2, 5)
	s2.shop.slots[0].left = 9 * H            # 人为设成 9 小时才卖出
	s2.shop.slots[1].left = 7 * H
	var a1 := L.shop_advance(s2, now + 30 * 24 * H)
	_check("离线最多算 8 小时：拨快 30 天只算 8 小时（7 小时的卖出，9 小时的还剩 1 小时）", a1.sold == 1 and s2.shop.slots[0] != null and int(s2.shop.slots[0].left) == H)
	var s3 := _st(now, 16, [2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2])
	_fill(s3, now, 2, 5)
	var t := now
	var sold_small := 0
	for k in 600:
		t += 10000
		sold_small += L.shop_advance(s3, t).sold
	var s4 := _st(now, 16, [2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2])
	_fill(s4, now, 2, 5)
	var big: int = L.shop_advance(s4, now + 6000000).sold
	_check("在线每 10 秒结算 = 一次结算（%d = %d）" % [sold_small, big], sold_small == big and big == 2)
	# 4 回拨时钟
	var s5 := _st(now, 16)  # 收银台 ★★★ 1600
	_fill(s5, now, 2, 5)
	L.shop_advance(s5, now)
	var r1 := L.shop_advance(s5, now - 2 * H)
	_check("回拨 2 小时：不卖、不倒扣", r1.sold == 0 and int(s5.shop.cash) == 0 and int(s5.shop.slots[0].left) == int(s5.shop.slots[0].total))
	var r2 := L.shop_advance(s5, now + 10 * 60000)
	_check("拨回正常后：要等时间走过上次的记录点（只算 10 分钟）", r2.sold == 0 and int(s5.shop.slots[0].total) - int(s5.shop.slots[0].left) == 10 * 60000)
	var s6 := _st(now, 16)
	_fill(s6, now, 1, 5)
	L.shop_advance(s6, now + 30 * 24 * H)    # 拨快一个月（一次最多 8 小时）
	var cash_after := int(s6.shop.cash)
	_fill(s6, now, 1, 5)
	var r3 := L.shop_advance(s6, now + 60000)  # 再拨回现在
	_check("拨快再拨回：拨回时不卖（%d）" % r3.sold, r3.sold == 0 and int(s6.shop.cash) == cash_after)
	var r4 := L.shop_advance(s6, now + 25 * H)   # 拨回后再往前走 25 小时（旧版这里会再给 8 小时）
	_check("拨回后再往前 25 小时：仍在最大时间戳之前，一分不算（旧漏洞：可再拿 8 小时）", r4.sold == 0 and int(s6.shop.slots[0].left) == int(s6.shop.slots[0].total))
	var r5 := L.shop_advance(s6, now + 30 * 24 * H + 10 * 60000)
	_check("走过最大时间戳后只从它算起（10 分钟）", r5.sold == 0 and int(s6.shop.slots[0].total) - int(s6.shop.slots[0].left) == 10 * 60000)
	# 拨快 40 小时一次，再在「现在」和「40 小时后」之间反复拨 20 次：总共只算第一次的 8 小时
	var s6b := _st(now, 16, [0, 2])
	_fill(s6b, now, 1, 7)
	s6b.shop.slots[0].left = 30 * H
	L.shop_advance(s6b, now + 40 * H)
	for k in 20:
		L.shop_advance(s6b, now + k * 60000)
		L.shop_advance(s6b, now + 40 * H - k * 60000)
	_check("反复在现在 / 40 小时后之间拨 20 次：只算第一次的 8 小时（已用 %.1f 小时）" % ((30 * H - int(s6b.shop.slots[0].left)) / float(H)), 30 * H - int(s6b.shop.slots[0].left) == 8 * H)
	var s6c := _st(now, 16)
	_fill(s6c, now, 1, 5)
	s6c.shop.slots[0].left = 30 * H
	L.shop_advance(s6c, now + 5 * H)
	L.shop_advance(s6c, now + 5 * H + 60000)   # 拨快 5 小时又在线 1 分钟
	var l0 := int(s6c.shop.slots[0].left) if s6c.shop.slots[0] != null else -1
	var r6 := L.shop_advance(s6c, now + 60000, 60000)   # 时钟被拨回现在，在线单调计时 60 秒
	var l1 := int(s6c.shop.slots[0].left) if s6c.shop.slots[0] != null else -1
	_check("时钟在过去时在线照常营业（按单调计时）：60 秒 = 60 秒", l0 >= 0 and l0 - l1 == 60000)
	var r7 := L.shop_advance(s6c, now + 5 * H + 2 * 60000)
	var l2 := int(s6c.shop.slots[0].left) if s6c.shop.slots[0] != null else -1
	_check("之后时钟恢复：在线算过的 60 秒不再重复（只多算 0 秒）", l2 == l1)
	var s6d := _st(now, 16)
	_fill(s6d, now, 1, 5)
	L.shop_advance(s6d, now + 1000, 1000)
	var la := int(s6d.shop.slots[0].left)
	L.shop_advance(s6d, now + 2000, 50 * 60000)   # 单次在线增量夹到 2 分钟
	_check("在线单次增量最多 2 分钟", la - int(s6d.shop.slots[0].left) == 120000)
	# 5 陈列不可双吃
	var s7 := _st(now, 16)
	var di := L.polish_spot(s7.atelier)
	s7.atelier.cells[di] = {"kind": "dirty", "shoe": 1, "person": 2, "seed": 1, "paid": true, "phase": 1, "clean": 1.0, "shine": 1.0}
	var c0: int = s7.coins
	var f := L.polish_finish(s7, di, 1.0, 1.0, now, true)
	_check("擦鞋结算（鞋架已开）：谢礼金币先不发，记进待选", f.ok and f.held and int(s7.coins) == c0 and s7.shop.pend != null and int(s7.stars) >= 1)
	var p1 := L.shop_place(s7, -1, {"from": "pend"}, now)
	_check("选「摆上鞋架」：上架、待选清空、不给金币", p1.ok and s7.shop.pend == null and int(s7.coins) == c0)
	_check("摆上后不能再「收下谢礼」", not L.shop_take_pend(s7, now).ok and int(s7.coins) == c0)
	_check("也不能再摆一次", not L.shop_place(s7, -1, {"from": "pend"}, now).ok)
	var s8 := _st(now, 16)
	s8.atelier.cells[di] = {"kind": "dirty", "shoe": 1, "person": 2, "seed": 1, "paid": true, "phase": 1, "clean": 1.0, "shine": 1.0}
	var c8: int = s8.coins
	L.polish_finish(s8, di, 1.0, 1.0, now, true)
	var tk := L.shop_take_pend(s8, now)
	_check("选「收下谢礼」：金币到账一次，之后不能再摆", tk.ok and int(s8.coins) == c8 + tk.coins and tk.coins > 0 and not L.shop_place(s8, -1, {"from": "pend"}, now).ok and not L.shop_take_pend(s8, now).ok)
	var s9 := _st(now, 16)
	s9.shop.pend = {"shoe": 0, "grade": 3, "coins": 20, "person": 0}
	s9.atelier.cells[di] = {"kind": "dirty", "shoe": 1, "person": 2, "seed": 1, "paid": true, "phase": 1, "clean": 1.0, "shine": 1.0}
	var c9: int = s9.coins
	var f9 := L.polish_finish(s9, di, 1.0, 1.0, now, true)
	_check("已有一只待选时再擦完：这只直接发金币，不覆盖前一只", not f9.held and int(s9.coins) > c9 and int(s9.shop.pend.shoe) == 0)
	var s10 := _st(now, 2)              # 鞋架还没翻新
	s10.atelier.cells[di] = {"kind": "dirty", "shoe": 1, "person": 2, "seed": 1, "paid": true, "phase": 1, "clean": 1.0, "shine": 1.0}
	var c10: int = s10.coins
	var f10 := L.polish_finish(s10, di, 1.0, 1.0, now, true)
	_check("鞋架没解锁：照旧直接发谢礼", not f10.held and int(s10.coins) > c10)
	var bi := L.polish_spot(s7.atelier)
	s7.atelier.cells[bi] = L.item("fab", 4)
	_check("4 级作品不能上架", not L.shop_place(s7, -1, {"from": "cell", "index": bi}, now).ok and s7.atelier.cells[bi] != null)
	s7.atelier.cells[bi] = L.item("fab", 6)
	var pl := L.shop_place(s7, -1, {"from": "cell", "index": bi}, now)
	_check("6 级作品上架：离开棋盘", pl.ok and s7.atelier.cells[bi] == null)
	_check("同一格不能放两次", not L.shop_place(s7, int(pl.slot), {"from": "cell", "index": bi}, now).ok)
	var gi := L.find_generator_index(s7.atelier.cells, "fab")
	_check("工具篮不能上架", not L.shop_place(s7, -1, {"from": "cell", "index": gi}, now).ok)
	# 6 升级
	var su := _st(now, 4)
	su.coins = 5000
	su.stars = 100
	_check("未翻新的不能升级", not L.boutique_upgrade(su, 5, now).ok)
	var u1 := L.boutique_upgrade(su, 0, now)
	var u2 := L.boutique_upgrade(su, 0, now)
	var c1: int = L.UP_COINS[0][0] + L.UP_COINS[0][1]
	var st1: int = L.UP_STARS[0][0] + L.UP_STARS[0][1]
	_check("地毯 ★→★★→★★★：%d★ + %d 金币，能量上限 110→120→130" % [st1, c1], u1.ok and u2.ok and int(su.coins) == 5000 - c1 and int(su.stars) == 100 - st1 and L.ecap(su.atelier) == 130)
	_check("满级后不能再升", not L.boutique_upgrade(su, 0, now).ok and L.up_stars(su, 0) == -1)
	su.coins = 10
	su.stars = 100
	var nc := L.boutique_upgrade(su, 1, now)
	_check("金币不够不能升（不扣星星）", not nc.ok and nc.reason == "coins" and int(su.coins) == 10 and int(su.stars) == 100)
	su.coins = 5000
	su.stars = 1
	var ns := L.boutique_upgrade(su, 1, now)
	_check("星星不够不能升（不扣金币）", not ns.ok and ns.reason == "stars" and int(su.coins) == 5000 and int(su.stars) == 1 and int(ns.need_stars) == L.up_stars(su, 1) - 1)
	su.coins = 0
	var nb := L.boutique_upgrade(su, 1, now)
	var sh := L.up_short(su, 1)
	_check("两样都不够：reason=both，up_short 写明差几颗星、差多少金币", not nb.ok and nb.reason == "both" and int(sh.stars) > 0 and int(sh.coins) > 0)
	var sg := _st(now, 16)
	sg.coins = 0
	sg.stars = 0
	var gq := L.boutique_goal(sg, now)
	_check("底栏目标写缺什么（%s）" % gq.text, gq.text.find("差") >= 0 and gq.text.find("★") >= 0)
	sg.stars = 500
	var g2 := L.boutique_goal(sg, now)
	_check("星星够、金币不够时写差金币（%s）" % g2.text, g2.text.find("金币") >= 0)
	var saved := L.sanitize_save(JSON.parse_string(JSON.stringify(su)), now)
	_check("升级存档往返", L.piece_level(saved, 0) == 3 and L.ecap(saved.atelier) == 130)
	var olds := L.sanitize_save(JSON.parse_string(JSON.stringify({"atelier": L.fresh_save(now).atelier, "boutique": {"completed": 16, "up": [2, 1, 1, 0, 2]}, "coins": 3, "stars": 2})), now)
	_check("旧存档：已买的 ★★/★★★ 保留", L.piece_level(olds, 0) == 3 and L.piece_level(olds, 1) == 2 and L.piece_level(olds, 3) == 1 and L.piece_level(olds, 4) == 3)
	var ch_ok := true
	for c in 3:
		for k in 2:
			ch_ok = ch_ok and L.UP_STARS[c][k] > 0 and L.UP_COINS[c][k] > 0
	_check("每级都要星星 + 金币", ch_ok)
	# 7 能量上限 / 恢复 / 免费获取
	var se := _st(now, 16, [2, 0, 0, 0, 0, 0, 0, 0, 2])
	se.atelier.energy = 0
	se.atelier.energyAt = now
	L.tick(se.atelier, now + 80000 * 10)
	_check("长毯 ★★★：80 秒恢复 1 点（10 次 = 10 点）", int(se.atelier.energy) == 10)
	L.tick(se.atelier, now + 30 * 24 * H)
	_check("能量恢复到 130 就停", int(se.atelier.energy) == 130)
	var sf := _st(now, 16, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2])
	var bf: Dictionary = sf.atelier
	var gidx := L.find_generator_index(bf.cells, "fab")
	var free := 0
	var spent := 0
	for k in 100:
		for j in L.adjacent(gidx):
			if L.is_item(bf.cells[j]):
				bf.cells[j] = null
		bf.cells[gidx].charges = 12
		bf.energy = 50
		var g := L.generate(bf, gidx, now)
		if g.ok:
			if g.free:
				free += 1
			spent += 50 - int(bf.energy)
	_check("水晶灯 ★★★：100 次获取 7 次免费（每 14 次 1 次：%d），能量只扣 93（%d）" % [free, spent], free == 7 and spent == 93)
	var sl := _st(now, 16, [0, 0, 0, 0, 0, 0, 2])
	_check("落地灯 ★★★ 幸运 9%、鲜花 ★ 连击 3.5 秒", is_equal_approx(L.lucky_rate(sl), 0.09) and L.combo_window(sl) == 3500)
	var p := L.loop_state(sl, now)
	p.lucky = L.LUCKY_DAILY
	var bl: Dictionary = sl.atelier
	var luck := 0
	for k in 300:
		var res := {"ok": true, "type": "merge", "to": 24, "item": L.item("fab", 2)}
		if L.loop_after_merge(sl, res, now + k * 10000).has("lucky"):
			luck += 1
		for j in L.adjacent(24):
			if L.is_item(bl.cells[j]):
				bl.cells[j] = null
	_check("幸运每日上限仍在（已满 20 次后 0 次）", luck == 0)
	# 8 星星每日上限
	var ss := _st(now, 16, [0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 2])
	ss.shop.seed = 7
	var tt := now
	for k in 60:
		_fill(ss, tt, 1, 5)
		tt += 3 * H
		L.shop_advance(ss, tt)
		L.shop_collect(ss, tt)
	_check("营业掉星每天最多 3 颗（dstars=%d）" % int(ss.shop.dstars), int(ss.shop.dstars) <= L.SHOP_STAR_DAILY)
	# 9 重置进度
	var sr := L.fresh_save(now)
	_check("重置进度：家具 / 升级 / 鞋架全部清空", L.boutique_count(sr) == 0 and L.boutique_up(sr).all(func(v): return v == 0) and sr.shop.pend == null and int(sr.shop.cash) == 0 and L.ecap(sr.atelier) == 100)
	# 10 订单奖励数值不变（对照公式）
	var so3 := _st(now, 16, [2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2])
	_check("心愿奖励数值不变（满级家具也只按 +32%）", L.order_reward({"needs": [{"chain": "fab", "tier": 4, "count": 1}, {"chain": "lea", "tier": 2, "count": 1}]}, so3).coins == int(round((6 + 10 * 3 + 6) * 1.32)))

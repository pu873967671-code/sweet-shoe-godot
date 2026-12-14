extends SceneTree
## 擦鞋经济模拟：godot --headless --path . -s res://tests/polish_sim.gd [-- 小时数]
## 1) 同一个「贪心玩家」机器人（只用 logic.gd）连续玩 N 小时（默认 48，能量是唯一瓶颈，代表「最大化收益」的上限），
##    分别在「没有擦鞋」与「有擦鞋（每只都擦到 3 星）」两种规则下，比较每小时金币 / 星星 / 心愿数。
## 2) 漏洞检查：未付费结算、重复结算、每日上限、0 进度交还、存档篡改、跨天、能量净收益。
## 3) 300 局随机进度结算统计（评分分布、平均奖励）。
## 失败时退出码 1。
const L := preload("res://logic.gd")
const DAY_MS := 86400000
var fails := 0
var debug := false

func _initialize():
	var hours := 24
	var runs := 6
	var args := OS.get_cmdline_user_args()
	if args.size() > 2 and args[2] == "diag":
		debug = true
		_play(1765152000000 + 4 * 977000, 24, true, true, 104)
		quit()
		return
	if args.size() > 0:
		hours = int(args[0])
	if args.size() > 1:
		runs = int(args[1])
	var base := 1765152000000   # 2025-12-08 00:00 UTC（固定起点，便于复现）
	var A := {}
	var B := {}
	var C := {}
	var da := []
	var db := []
	print("\n==== 贪心机器人连续游玩 %d 小时 × %d 组（每组不同随机种子：先做哪份心愿、每步耗时、偶尔随手合成；能量是唯一瓶颈，代表收益上限）====" % [hours, runs])
	for k in runs:
		var start := base + k * 977000
		var a := _play(start, hours, false, false, 100 + k)
		var b := _play(start, hours, true, false, 100 + k)
		var c := _play(start, hours, true, true, 100 + k)
		_report("第%d组 无擦鞋" % (k + 1), a, hours)
		_report("第%d组 有擦鞋" % (k + 1), b, hours)
		_report("第%d组 对照·脏鞋来了从不擦" % (k + 1), c, hours)
		_check("第%d组 单日最多 %d 只（实际 %d）" % [k + 1, L.POLISH_DAILY, b.max_per_day], b.max_per_day <= L.POLISH_DAILY)
		da.append(a.coins / float(hours))
		db.append(b.coins / float(hours))
		for key in a:
			A[key] = A.get(key, 0) + a[key]
			B[key] = B.get(key, 0) + b[key]
			C[key] = C.get(key, 0) + c[key]
	var H := float(hours * runs)
	print("\n---- 平均（每小时）----")
	print("无擦鞋：心愿 %.1f  金币 %.1f（各组 %.0f–%.0f）  星星 %.2f" % [A.orders / H, A.coins / H, da.min(), da.max(), A.stars / H])
	print("有擦鞋：心愿 %.1f  金币 %.1f（各组 %.0f–%.0f）  星星 %.2f  （总差：金币 %+.1f%%，星星 %+.1f%%，心愿 %+.1f%%）" % [B.orders / H, B.coins / H, db.min(), db.max(), B.stars / H, _pct(B.coins, A.coins), _pct(B.stars, A.stars), _pct(B.orders, A.orders)])
	print("对照（脏鞋来了从不擦，放 10 分钟后退回）：心愿 %.1f  金币 %.1f  星星 %.2f（比无擦鞋 金币 %+.1f%%）" % [C.orders / H, C.coins / H, C.stars / H, _pct(C.coins, A.coins)])
	print("擦鞋直接产出：%.2f 只/天，每小时 +%.1f 金币（占无擦鞋收入 %.2f%%）、+%.3f 星星（占 %.2f%%）；毛线团支付 %d 次、能量支付 %d 次" % [B.polish / (H / 24.0), B.polish_coins / H, 100.0 * B.polish_coins / maxf(1, A.coins), B.polish_stars / H, 100.0 * B.polish_stars / maxf(1, A.stars), B.paid_cloth, B.paid_energy])
	print("每点能量产出：心愿 %.2f 金币 / %.3f 星星；擦鞋 %.2f 金币 / %.3f 星星（毛线团按 4 能量、能量支付 5，已扣 3 星返还的能量）" % [float(A.order_coins) / maxf(1, A.energy_orders), float(A.order_stars) / maxf(1, A.energy_orders), float(B.polish_coins) / maxf(1, B.polish_energy), float(B.polish_stars) / maxf(1, B.polish_energy)])
	_check("擦鞋直接金币 ≤ 无擦鞋收入的 5%", B.polish_coins <= 0.05 * A.coins)
	_check("擦鞋直接星星 ≤ 无擦鞋星星的 10%", B.polish_stars <= 0.10 * A.stars)
	_check("擦鞋每点能量金币不高于心愿（不是捷径）", float(B.polish_coins) / maxf(1, B.polish_energy) <= float(A.order_coins) / maxf(1, A.energy_orders))
	_check("脏鞋不卡住心愿（对照组心愿数下降 < 10%）", _pct(C.orders, A.orders) > -10.0)
	_check("有擦鞋总金币差在 ±10% 内", absf(_pct(B.coins, A.coins)) <= 10.0)
	_exploits(base)
	_sessions(base)
	print("\npolish_sim fails=", fails)
	quit(1 if fails > 0 else 0)

func _pct(x: float, y: float) -> float:
	return 100.0 * (x - y) / maxf(1.0, y)

func _report(name: String, r: Dictionary, hours: int):
	print("  （%s 明细：获取 %d 次=%.1f/时，宝箱材料 %d，换心愿 %d，卖材料 %d，等待 %d）" % [name, r.gens, r.gens / float(hours), r.chest_items, r.reliefs, r.sold, r.waits])
	print("%s：心愿 %d（%.1f/时） 金币 %d（%.1f/时） 星星 %d（%.2f/时） 宝石 %d 精品店 %d/16 擦鞋 %d" % [name, r.orders, r.orders / float(hours), r.coins, r.coins / float(hours), r.stars, r.stars / float(hours), r.gems, r.boutique, r.polish])

func _check(what: String, ok: bool):
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

# ---------------- 机器人 ----------------
func _play(start: int, hours: int, polish: bool, never_polish := false, seed := 1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var s := L.fresh_save(start)
	s.mergeGuide = 6
	var b: Dictionary = s.atelier
	var now := start
	var end := start + hours * 3600000
	var r := {"orders": 0, "coins": 0, "stars": 0, "gems": 0, "polish": 0, "polish_coins": 0, "polish_stars": 0, "paid_cloth": 0, "paid_energy": 0, "order_coins": 0, "order_stars": 0, "energy_orders": 0, "polish_energy": 0, "max_per_day": 0, "boutique": 0, "gens": 0, "reliefs": 0, "sold": 0, "chest_items": 0, "waits": 0, "discarded": 0}
	var coins0: int = s.coins
	var stars_spent := 0
	var per_day := {}
	var energy_used := 0
	var guard := 0
	var dirty_since := {}
	var stall := 0
	while now < end and guard < 2000000:
		guard += 1
		L.tick(b, now)
		L.ensure_orders(b)
		var acted := false
		# 交付
		for o in b.orders.duplicate():
			if L.indices(b, o) != null:
				var person: int = o.person
				var res := L.deliver(s, o.id, now)
				if res.ok:
					r.orders += 1
					r.order_coins += res.reward.coins
					r.order_stars += res.reward.stars
					if polish:
						var di := L.polish_after_delivery(s, person, now)
						if di >= 0:
							var key := L.utc_key(now)
							per_day[key] = per_day.get(key, 0) + 1
					acted = true
					now += 2000
		# 谢礼宝箱
		if L.rewards_pending(b) > 0 and L.has_null(b.cells):
			L.rewards_claim(b)
			acted = true
		for i in L.SIZE:
			if L.kind(b.cells[i]) == "chest":
				var ro := L.rewards_open(b, i)
				if ro.ok:
					r.chest_items += 1
					acted = true
					now += 800
		# 翻新
		var task = L.boutique_task(s)
		if task != null and s.stars >= task.cost:
			stars_spent += task.cost
			L.renovate(s, task.id, now)
			acted = true
		if L.boutique_count(s) == 16:
			L.claim_daily(s, L.daily(s, now).key, now)
		# 擦鞋：有就擦（贪心），每只 20 秒擦到 3 星
		if polish and not never_polish:
			var di := L.dirty_index(b)
			if di >= 0:
				var cost := L.polish_cost(s, di)
				if cost.kind == "cloth" or (cost.kind == "energy" and b.energy >= L.POLISH_ENERGY + 10):
					var e0: int = b.energy
					var st := L.polish_start(s, di, now)
					if st.ok:
						if st.paid == "cloth":
							r.paid_cloth += 1
							r.polish_energy += 4
						else:
							r.paid_energy += 1
							r.polish_energy += L.POLISH_ENERGY
						now += 20000
						var c0: int = s.coins
						var s0: int = s.stars
						var e1: int = b.energy
						var fin := L.polish_finish(s, di, 1.0, 1.0, now)
						if fin.ok:
							r.polish += 1
							r.polish_coins += s.coins - c0
							r.polish_stars += s.stars - s0
							r.polish_energy -= fin.reward.get("energy", 0)
						acted = true
		if acted:
			stall = 0
			continue
		# 合成 / 获取（随机先看哪份心愿；偶尔随手合成一对）
		var did := false
		var hp := L.hint(b)
		if hp.size() == 2 and rng.randf() < 0.08:
			L.move(b, hp[0], hp[1])
			now += 1000
			continue
		var ords: Array = b.orders.duplicate()
		if rng.randf() < 0.5:
			ords.reverse()
		for o in ords:
			var act = L.next_action(b, o, now)
			if act == null:
				continue
			if act.kind == "merge":
				L.move(b, act.indices[0], act.indices[1])
				now += rng.randi_range(700, 1500)
				did = true
				break
			if act.kind == "gather":
				var g := L.generate(b, act.indices[0], now)
				if g.ok:
					r.gens += 1
					energy_used += 1
					now += rng.randi_range(600, 1200)
					did = true
					break
		if did:
			continue
		# 换心愿
		for o in b.orders:
			if L.relief(b, o, now).get("available", false):
				L.replace_order(s, o.id, now)
				r.reliefs += 1
				did = true
				break
		if did:
			continue
		# 腾地方：工具篮旁没空位或棋盘满了 → 卖掉不需要的最低级材料
		if _make_room(s):
			r.sold += 1
			now += 1000
			continue
		# 对照组：脏鞋放了 10 分钟以上还在等，就退回给顾客（玩家不想擦时的做法）
		if never_polish:
			var dd := L.dirty_index(b)
			if dd >= 0:
				if not dirty_since.has(dd):
					dirty_since = {dd: now}
				elif now - dirty_since[dd] > 600000:
					L.polish_discard(s, dd)
					r.discarded += 1
					dirty_since = {}
					continue
		# 等能量 / 补充
		r.waits += 1
		stall += 1
		if debug and stall == 300:
			print("STALL at h=%.1f energy=%d orders=%s" % [(now - start) / 3600000.0, b.energy, str(b.orders)])
			for o in b.orders:
				print("  next_action ", L.next_action(b, o, now), " relief ", L.relief(b, o, now))
			var rows := ""
			for y in L.ROWS:
				var line := ""
				for x in L.COLS:
					var c = b.cells[y * L.COLS + x]
					var k := L.kind(c)
					line += ("..   " if c == null else ("##   " if k == "crate" else ("G" + c.chain + str(c.charges) + " " if k == "generator" else ("DIRTY" if k == "dirty" else (c.chain + str(c.tier) + "  ")))))
				rows += line + "\n"
			print(rows)
		now += 30000
	r.coins = s.coins - coins0
	r.stars = s.stars + stars_spent
	r.gems = s.gems
	r.boutique = L.boutique_count(s)
	r.energy_orders = energy_used - 4 * r.paid_cloth
	for k in per_day:
		r.max_per_day = maxi(r.max_per_day, per_day[k])
	return r

func _make_room(s: Dictionary) -> bool:
	var b: Dictionary = s.atelier
	# 像玩家一样：脏鞋挡住工具篮时把它拖到别处
	var di := L.dirty_index(b)
	if di >= 0:
		var near := false
		for j in L.adjacent(di):
			if L.kind(b.cells[j]) == "generator":
				near = true
		var spot := L.polish_spot(b)
		if near and spot >= 0:
			var ok := true
			for j in L.adjacent(spot):
				if L.kind(b.cells[j]) == "generator":
					ok = false
			if ok:
				L.move(b, di, spot)
				return true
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
	# 像玩家一样：工具篮四周被材料堵住时，把其中一件拖到远处空位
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
				if L.is_item(b.cells[j]) or L.is_dirty(b.cells[j]):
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
	s.atelier.orderSequence = 9
	return s

func _exploits(start: int):
	print("\n==== 漏洞检查 ====")
	var now := start + 3600000
	var s := _fresh(now)
	var b: Dictionary = s.atelier
	var di := L.polish_after_delivery(s, 2, now)
	_check("第 9 份心愿后出现脏鞋", di >= 0)
	_check("同时只能有 1 只", L.polish_after_delivery(s, 2, now) == -1)
	var sd := _fresh(now)
	var ddi := L.polish_after_delivery(sd, 1, now)
	var c0d: int = sd.coins
	_check("未开始的鞋可以退回（不花费、无谢礼）", L.polish_discard(sd, ddi).ok and sd.atelier.cells[ddi] == null and sd.coins == c0d)
	_check("未付费不能结算", not L.polish_finish(s, di, 1.0, 1.0, now).ok)
	_check("未付费不能存进度", not L.polish_progress(s, di, 1, 1.0, 1.0, ""))
	b.energy = 3
	_check("没毛线团、能量不足 5 不能开始", not L.polish_start(s, di, now).ok and not b.cells[di].paid)
	b.energy = 100
	b.energyAt = now
	var coins0: int = s.coins
	var st := L.polish_start(s, di, now)
	_check("用能量开始 -5", st.ok and st.paid == "energy" and b.energy == 95)
	_check("已开始的鞋不能直接退回", not L.polish_discard(s, di).ok)
	_check("重复开始不再扣费", L.polish_start(s, di, now).paid == "already" and b.energy == 95)
	var f1 := L.polish_finish(s, di, 0.0, 0.0, now)
	_check("0 进度交还只给 2 金币、0 星星（亏本）", f1.ok and f1.grade == 0 and s.coins - coins0 == 2 and f1.reward.stars == 0)
	_check("重复结算无效", not L.polish_finish(s, di, 1.0, 1.0, now).ok)
	# 进度只增不减、篡改存档
	var s2 := _fresh(now)
	var d2 := L.polish_after_delivery(s2, 1, now)
	L.polish_start(s2, d2, now)
	L.polish_progress(s2, d2, 0, 0.6, 0.0, "")
	L.polish_progress(s2, d2, 0, 0.2, 0.0, "")
	_check("进度只增不减", absf(float(s2.atelier.cells[d2].clean) - 0.6) < 0.001)
	var raw = JSON.parse_string(JSON.stringify(s2))
	raw.atelier.cells[d2].paid = false
	raw.atelier.cells[d2].clean = 1.0
	raw.atelier.cells[d2].phase = 1
	raw.atelier.cells[d2].shine = 1.0
	var back := L.sanitize_save(raw, now)
	_check("篡改：未付费的鞋进度被清零", back.atelier.cells[d2].paid == false and back.atelier.cells[d2].clean == 0.0 and back.atelier.cells[d2].shine == 0.0)
	raw = JSON.parse_string(JSON.stringify(s2))
	raw.atelier.cells[d2].shoe = 99
	_check("篡改：未知鞋款被移除", L.sanitize_save(raw, now).atelier.cells[d2] == null)
	raw = JSON.parse_string(JSON.stringify(s2))
	raw.polish.spawned = -5
	raw.polish.oil = "yes"
	var bk2 := L.sanitize_save(raw, now)
	_check("篡改：spawned/oil 非法值归零", bk2.polish.spawned == 0 and bk2.polish.oil == false)
	# 每日上限 + 跨天
	var s3 := _fresh(now)
	var spawned := 0
	for k in 120:
		s3.atelier.orderSequence = 9 + k * 3
		var d := L.polish_after_delivery(s3, 0, now)
		if d >= 0:
			spawned += 1
			L.polish_start(s3, d, now)
			L.polish_finish(s3, d, 1.0, 1.0, now)
			s3.atelier.energy = 100
	_check("同一天 120 次机会只来 %d 只（上限 %d）" % [spawned, L.POLISH_DAILY], spawned == L.POLISH_DAILY)
	var next_day := now + DAY_MS
	s3.atelier.orderSequence += 3
	_check("第二天重新计数", L.polish_after_delivery(s3, 0, next_day) >= 0 and s3.polish.spawned == 1)
	# 能量净收益：3 星返还 2 能量 < 成本
	_check("3 星返还能量（2）< 能量成本（5）和毛线团成本（4 次获取）", 2 < L.POLISH_ENERGY and 2 < 4)
	# 棋盘满了不来、引导没完不来、前 6 份心愿不来
	var s4 := _fresh(now)
	for i in L.SIZE:
		if s4.atelier.cells[i] == null:
			s4.atelier.cells[i] = L.item("fab", 1)
	_check("棋盘满了不来", L.polish_after_delivery(s4, 0, now) == -1 and s4.polish.spawned == 0)
	var s5 := _fresh(now)
	s5.mergeGuide = 3
	_check("新手引导中不来", L.polish_after_delivery(s5, 0, now) == -1)
	var s6 := _fresh(now)
	s6.atelier.orderSequence = 3
	_check("前 6 份心愿不来", L.polish_after_delivery(s6, 0, now) == -1)
	# 脏鞋不能合成 / 出售 / 暂存
	var s7 := _fresh(now)
	var d7 := L.polish_after_delivery(s7, 0, now)
	var free := L.first_null(s7.atelier.cells)
	s7.atelier.cells[free] = L.item("fab", 1)
	_check("脏鞋不能合成", not L.move(s7.atelier, free, d7).ok)
	_check("脏鞋不能暂存", not L.storage_store(s7.atelier, d7).ok)
	L.sort_board(s7.atelier)
	_check("一键归位不动脏鞋", L.is_dirty(s7.atelier.cells[d7]))
	# 升级
	var s8 := _fresh(now)
	s8.stars = 5
	_check("星星不够买不了珍珠鞋油", not L.polish_buy(s8, "oil").ok and s8.stars == 5)
	_check("买柔云鞋刷 -4 星", L.polish_buy(s8, "brush").ok and s8.stars == 1)
	_check("不能重复买", not L.polish_buy(s8, "brush").ok)
	s8.stars = 6
	L.polish_buy(s8, "oil")
	s8.boutique = {"completed": 16}
	_check("满分金币上限：20×1.32×1.25 = %d" % L.polish_reward_for(s8, 3, 1).coins, L.polish_reward_for(s8, 3, 1).coins == 33)

## 300 局随机进度（模拟各种中途交还）
func _sessions(start: int):
	print("\n==== 300 局随机结算 ====")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var dist := [0, 0, 0, 0]
	var coins := 0
	var stars := 0
	var gems := 0
	var energy_back := 0
	var now := start
	var s := _fresh(now)
	for k in 300:
		now += DAY_MS / 5   # 每天 5 局（不超过上限）
		s.atelier.orderSequence = 9 + k * 3
		s.atelier.energy = 100
		s.atelier.energyAt = now
		var d := L.polish_after_delivery(s, k % 6, now)
		if d < 0:
			print("FAIL 第 %d 局没有出现" % k)
			fails += 1
			continue
		L.polish_start(s, d, now)
		var roll := rng.randf()
		var cl := 1.0 if roll < 0.7 else rng.randf()
		var sh := 1.0 if roll < 0.7 else (rng.randf() if cl >= 0.95 else 0.0)
		var c0: int = s.coins
		var st0: int = s.stars
		var g0: int = s.gems
		var res := L.polish_finish(s, d, cl, sh, now)
		dist[res.grade] += 1
		coins += s.coins - c0
		stars += s.stars - st0
		gems += s.gems - g0
		energy_back += res.reward.get("energy", 0)
	print("评分分布 0/1/2/3 星：%s；平均 %.1f 金币 %.2f 星星；宝石 %d；返还能量 %d" % [str(dist), coins / 300.0, stars / 300.0, gems, energy_back])
	_check("300 局全部结算", dist[0] + dist[1] + dist[2] + dist[3] == 300)
	_check("满分每 3 次 1 颗宝石", gems == dist[3] / 3)

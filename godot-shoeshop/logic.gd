extends RefCounted
## 甜甜小鞋铺 合成核心逻辑：忠实移植自 js/merge-core.js、merge-orders.js、
## merge-rewards.js、merge-storage.js、merge-bubbles.js、boutique.js（数值部分）、
## guided.js（MergeGuide）与 save.js（合成相关存档字段）。
## 所有数据都是 Dictionary / Array，空格子为 null，时间为毫秒（Unix）。

const COLS := 7
const ROWS := 9
const SIZE := 63
const MAX_ENERGY := 100
const REGEN_MS := 90000
const CHARGES := 12
const COOLDOWN_MS := 240000
const CHAINS := ["fab", "lea", "spk", "rib"]
const LEA_START := 39

# ---------- 工具 ----------
static func now_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)

static func pow2(n: int) -> int:
	return 1 << n

static func kind(c) -> String:
	if c == null or not (c is Dictionary):
		return ""
	return str(c.get("kind", ""))

static func is_item(c) -> bool:
	return kind(c) == "item"

static func item(chain: String, tier: int = 1) -> Dictionary:
	return {"kind": "item", "chain": chain, "tier": tier}

static func generator(chain: String) -> Dictionary:
	return {"kind": "generator", "chain": chain, "charges": CHARGES, "readyAt": 0, "level": 1, "draws": 0}

static func adjacent(index: int) -> Array:
	var x := index % COLS
	var y := index / COLS
	var result := []
	if y > 0: result.append(index - COLS)
	if x < COLS - 1: result.append(index + 1)
	if y < ROWS - 1: result.append(index + COLS)
	if x > 0: result.append(index - 1)
	return result

static func find_generator(cells: Array, chain: String):
	for c in cells:
		if kind(c) == "generator" and c.chain == chain:
			return c
	return null

static func find_generator_index(cells: Array, chain: String) -> int:
	for i in cells.size():
		var c = cells[i]
		if kind(c) == "generator" and c.chain == chain:
			return i
	return -1

static func has_generator(board: Dictionary, chain: String) -> bool:
	return find_generator(board.cells, chain) != null

static func first_null(cells: Array) -> int:
	for i in cells.size():
		if cells[i] == null:
			return i
	return -1

static func has_null(cells: Array) -> bool:
	return first_null(cells) >= 0

static func discover(board: Dictionary, id: String) -> bool:
	if board.discovered.has(id):
		return false
	board.discovered.append(id)
	return true

# ---------- merge-core ----------
static func create(now: int) -> Dictionary:
	var cells := []
	cells.resize(SIZE)
	for i in SIZE:
		var x := i % COLS
		var y := i / COLS
		cells[i] = {"kind": "crate"} if (x == 0 or x == 6 or y == 0 or y == 8) else null
	cells[16] = generator("fab")
	cells[LEA_START] = generator("lea")   # 2026-12-08：原 18（挤在缝纫篮旁边），新档错开到中下部；旧档不动
	for t in [[23, "fab", 1], [24, "fab", 1], [25, "lea", 1], [30, "fab", 2], [31, "fab", 2], [32, "lea", 1], [37, "lea", 2], [38, "lea", 2]]:
		cells[t[0]] = item(t[1], t[2])
	return {"cells": cells, "storage": null, "energy": MAX_ENERGY, "energyAt": now, "merges": 0, "discovered": ["fab1", "lea1", "fab2", "lea2"]}

static func tick(board: Dictionary, now: int) -> bool:
	var changed := false
	var cap := ecap(board)
	var regen := int(perk(board, "regen", REGEN_MS))
	if board.energyAt > now:
		board.energyAt = now
	if board.energy >= cap:
		board.energyAt = now
	else:
		var amount := int(floor(float(now - board.energyAt) / regen))
		if amount > 0:
			board.energy = mini(cap, board.energy + amount)
			board.energyAt = now if board.energy == cap else board.energyAt + amount * regen
			changed = true
	for cell in board.cells:
		if kind(cell) == "generator" and cell.charges == 0 and cell.readyAt <= now:
			cell.charges = CHARGES
			cell.readyAt = 0
			changed = true
	return changed

static func _num(v, fallback):
	if v is float or v is int:
		if is_finite(float(v)):
			return v
	return fallback

static func _is_int(v) -> bool:
	return (v is int) or (v is float and is_finite(v) and floor(v) == v)

static func sanitize_board(input, now: int, perks := {}) -> Dictionary:
	if not (input is Dictionary) or not (input.get("cells") is Array) or input.cells.size() != SIZE:
		var c0 := create(now)
		if not perks.is_empty():
			c0.perk = perks.duplicate()
			c0.energy = ecap(c0)
		return c0
	var fresh := create(now)
	if not perks.is_empty():
		fresh.perk = perks.duplicate()
	var seen := {}
	var cells := []
	for cell in input.cells:
		var out = null
		if cell is Dictionary:
			var k := str(cell.get("kind", ""))
			if k == "crate":
				out = {"kind": "crate"}
				var hh = cell.get("hits")
				if _is_int(hh) and int(hh) >= 1:
					out.hits = mini(int(hh), crate_need(cells.size()) - 1)
					if out.hits < 1:
						out.erase("hits")
			elif k == "dirty":
				out = polish_sanitize_cell(cell)
			elif k == "chest" and _is_int(cell.get("drops")) and int(cell.drops) >= 1 and int(cell.drops) <= 4:
				var seed = cell.get("seed")
				out = {"kind": "chest", "drops": int(cell.drops), "seed": int(seed) if _is_int(seed) and seed >= 0 else 0}
			elif CHAINS.has(cell.get("chain")):
				if k == "item" and _is_int(cell.get("tier")) and int(cell.tier) >= 1 and int(cell.tier) <= 7:
					out = item(cell.chain, int(cell.tier))
				elif k == "generator" and not seen.has(cell.chain):
					seen[cell.chain] = true
					var charges := clampi(int(cell.charges), 0, CHARGES) if _is_int(cell.get("charges")) else CHARGES
					var ready := 0
					if charges == 0:
						ready = int(mini(now + COOLDOWN_MS, maxi(0, int(cell.readyAt)))) if _num(cell.get("readyAt"), null) != null else now
					var draws = cell.get("draws")
					out = {"kind": "generator", "chain": cell.chain, "charges": charges, "readyAt": ready, "level": 2 if _num(cell.get("level"), 1) == 2 else 1, "draws": (maxi(0, int(draws)) % 4) if _is_int(draws) else 0}
		cells.append(out)
	fresh.cells = cells
	for chain in ["fab", "lea"]:
		if not seen.has(chain):
			var free := first_null(cells)
			if free < 0:
				for i in cells.size():
					if kind(cells[i]) == "crate":
						free = i
						break
			if free < 0:
				for i in cells.size():
					if kind(cells[i]) != "generator":
						free = i
						break
			if free >= 0:
				cells[free] = generator(chain)
	fresh.energy = clampi(int(floor(input.energy)), 0, ecap(fresh)) if _num(input.get("energy"), null) != null else ecap(fresh)
	var gets = input.get("gets")
	fresh.gets = maxi(0, int(gets)) % 1000000 if _is_int(gets) else 0
	fresh.energyAt = clampi(int(input.energyAt), 0, now) if _num(input.get("energyAt"), null) != null else now
	fresh.merges = maxi(0, int(floor(input.merges))) if _num(input.get("merges"), null) != null else 0
	if input.get("discovered") is Array:
		var d := []
		var re := RegEx.create_from_string("^(fab|lea|spk|rib)[1-7]$")
		for x in input.discovered:
			if x is String and re.search(x) and not d.has(x):
				d.append(x)
		fresh.discovered = d
	for cell in fresh.cells:
		if is_item(cell):
			discover(fresh, cell.chain + str(cell.tier))
	tick(fresh, now)
	return fresh

static func valid_index(i) -> bool:
	return i is int and i >= 0 and i < SIZE

static func can_merge(a, b) -> bool:
	return is_item(a) and is_item(b) and a.chain == b.chain and a.tier == b.tier and a.tier < 7

## instant = true：原版规则（合成后相邻木箱全部立即打开），新手引导期间使用；
## 否则（2026-12-08）：每次合成只敲 1 个相邻礼盒（优先已有裂纹的），敲满 crate_need 下才打开。
static func move(board: Dictionary, from: int, to: int, instant := false) -> Dictionary:
	if not valid_index(from) or not valid_index(to) or from == to:
		return {"ok": false, "reason": "invalid"}
	var source = board.cells[from]
	var target = board.cells[to]
	if source == null or kind(source) == "crate":
		return {"ok": false, "reason": "invalid"}
	if target == null:
		board.cells[to] = source
		board.cells[from] = null
		return {"ok": true, "type": "move", "to": to}
	if not can_merge(source, target):
		return {"ok": false, "reason": "crate" if kind(target) == "crate" else "mismatch"}
	var next := item(source.chain, source.tier + 1)
	var id: String = next.chain + str(next.tier)
	board.cells[from] = null
	board.cells[to] = next
	board.merges += 1
	var opened := []
	var knocked := -1
	if instant:
		for i in adjacent(to):
			if kind(board.cells[i]) == "crate":
				opened.append(i)
		for i in opened:
			board.cells[i] = null
	else:
		var best := crate_target(board, to)
		if best >= 0:
			var c: Dictionary = board.cells[best]
			var h := int(c.get("hits", 0)) + 1
			if h >= crate_need(best):
				board.cells[best] = null
				opened.append(best)
			else:
				c.hits = h
				knocked = best
	var discovery := discover(board, id)
	return {"ok": true, "type": "merge", "to": to, "from": from, "opened": opened, "knocked": knocked, "discovery": discovery, "item": next}

static func generate(board: Dictionary, index: int, now: int) -> Dictionary:
	tick(board, now)
	if not valid_index(index) or kind(board.cells[index]) != "generator":
		return {"ok": false, "reason": "invalid"}
	var source = board.cells[index]
	if source.charges == 0:
		return {"ok": false, "reason": "cooldown"}
	if board.energy == 0:
		return {"ok": false, "reason": "energy"}
	var target := -1
	for i in adjacent(index):
		if board.cells[i] == null:
			target = i
			break
	if target < 0:
		return {"ok": false, "reason": "space"}
	source.charges -= 1
	board.gets = (int(board.get("gets", 0)) + 1) % 1000000
	var every := int(perk(board, "free", 0))
	var free := every > 0 and int(board.gets) % every == 0
	if not free:
		board.energy -= 1
	source.draws = (int(source.draws) + 1) % 4
	var tier := 2 if (source.level == 2 and source.draws == 0) else 1
	board.cells[target] = item(source.chain, tier)
	var discovery := discover(board, source.chain + str(tier))
	if source.charges == 0:
		source.readyAt = now + int(perk(board, "cool", COOLDOWN_MS))
	return {"ok": true, "type": "generate", "to": target, "from": index, "item": board.cells[target], "discovery": discovery, "free": free}

static func sort_board(board: Dictionary) -> Array:
	var slots := []
	var pieces := []
	var old: Array = board.cells.duplicate()
	var reserved := {}
	var spaces := 0
	for i in old.size():
		var cell = old[i]
		if cell == null or is_item(cell):
			slots.append(i)
			if cell != null:
				pieces.append(cell)
			else:
				spaces += 1
	for i in old.size():
		var cell = old[i]
		if kind(cell) != "generator" or reserved.size() >= spaces:
			continue
		var nearby := []
		for j in adjacent(i):
			if old[j] == null or is_item(old[j]):
				nearby.append(j)
		var clash := false
		for j in nearby:
			if reserved.has(j):
				clash = true
		if clash:
			continue
		if nearby.size() > 0:
			reserved[nearby[0]] = true
	# 竖屏阅读顺序即格子序号
	slots.sort()
	pieces.sort_custom(func(a, b):
		var ca := CHAINS.find(a.chain)
		var cb := CHAINS.find(b.chain)
		if ca != cb:
			return ca < cb
		return a.tier < b.tier)
	var next := 0
	for i in slots:
		if reserved.has(i):
			board.cells[i] = null
		else:
			board.cells[i] = pieces[next] if next < pieces.size() else null
			next += 1
	var changed := []
	for i in slots:
		var a = board.cells[i]
		var b = old[i]
		var ach = a.chain if a != null else null
		var bch = b.chain if b != null else null
		var at = a.tier if a != null else null
		var bt = b.tier if b != null else null
		if ach != bch or at != bt:
			changed.append(i)
	return changed

# ---------- merge-orders ----------
static func work(needs: Array) -> int:
	var total := 0
	for n in needs:
		total += pow2(n.tier - 1) * n.count
	return total

static func count_items(cells: Array, chain: String, tier: int) -> int:
	var n := 0
	for c in cells:
		if is_item(c) and c.chain == chain and c.tier == tier:
			n += 1
	return n

static func merges_needed(cells: Array, chain: String, tier: int) -> float:
	var missing := 1
	var merges := 0
	var level := tier
	while level >= 1:
		var available := count_items(cells, chain, level)
		missing = maxi(0, missing - available)
		if missing == 0:
			return merges
		if level == 1:
			return INF
		merges += missing
		missing *= 2
		if merges > 2:
			return INF
		level -= 1
	return INF

static func customer_pool(board) -> Array:
	if board == null:
		return [0, 1, 2]
	if has_generator(board, "rib"):
		return [0, 1, 2, 3, 4, 5]
	if has_generator(board, "spk"):
		return [0, 1, 2, 3, 4]
	return [0, 1, 2]

static func make_order(sequence: int, slot: int, board, avoid = null) -> Dictionary:
	if sequence == 0:
		return {"id": slot, "person": slot, "needs": [{"chain": "fab" if slot == 0 else "lea", "tier": 2, "count": 1}]}
	var rs := [(((sequence + 1) * 2654435761) + slot * 1013904223) & 0xFFFFFFFF]
	var random := func() -> float:
		rs[0] = (rs[0] * 1664525 + 1013904223) & 0xFFFFFFFF
		return float(rs[0]) / 4294967296.0
	var cells: Array = board.cells if board != null else []
	var discovered: Array = board.discovered if board != null else []
	var energy: float = INF
	if board != null and _num(board.get("energy"), null) != null:
		energy = maxf(0.0, floor(float(board.energy)))
	var simple := slot == 0 or sequence < 6
	var count := 1
	if not simple:
		count = 3 if random.call() < 0.35 else 2
	var budget := 4 if simple else mini(20, 8 + (sequence / 4) * 2)
	var needs := []
	for i in count:
		var remaining := budget - work(needs) - (count - i - 1) * 2
		var candidates := []
		for chain in CHAINS:
			if board != null and find_generator(cells, chain) == null:
				continue
			var known := 2
			for id in discovered:
				if id.begins_with(chain):
					known = maxi(known, int(id.substr(id.length() - 1)))
			var ceiling := 3 if simple else mini(mini(5, known + 1), 3 + sequence / 8)
			for tier in range(2, ceiling + 1):
				var cost := pow2(tier - 1)
				var dup := false
				for n in needs:
					if n.chain == chain and n.tier == tier:
						dup = true
				if cost > remaining or dup:
					continue
				var mass := 0
				var ready := false
				for c in cells:
					if is_item(c) and c.chain == chain:
						if c.tier <= tier:
							mass += pow2(c.tier - 1)
						if c.tier == tier:
							ready = true
				var gen = find_generator(cells, chain)
				var committed := 0
				for n in needs:
					if n.chain == chain:
						committed += pow2(n.tier - 1) * n.count
				var supply: float = INF
				if gen != null:
					var draws: float = minf(float(gen.charges), energy)
					supply = draws + floor((float(gen.draws) + draws) / 4.0) * (1.0 if gen.level == 2 else 0.0)
				var weight: float = (4.0 if ready else (2.5 if mass >= cost / 2.0 else 1.0)) * (1.3 if tier == 2 else 1.0)
				candidates.append({"chain": chain, "tier": tier, "merges": merges_needed(cells, chain, tier), "charged": cost + committed <= mass + supply, "weight": weight})
		var charged := candidates.filter(func(c): return c.charged)
		if charged.size() > 0:
			candidates = charged
		if simple:
			var close := candidates.filter(func(c): return c.merges <= 2)
			if close.size() > 0:
				candidates = close
			var distinct := candidates.filter(func(c):
				if avoid == null:
					return true
				for n in avoid:
					if n.chain == c.chain and n.tier == c.tier:
						return false
				return true)
			if distinct.size() > 0:
				candidates = distinct
		var total := 0.0
		for c in candidates:
			total += c.weight
		var roll: float = random.call() * total
		var chosen = null
		for c in candidates:
			roll -= c.weight
			if roll <= 0:
				chosen = c
				break
		if chosen == null and candidates.size() > 0:
			chosen = candidates[0]
		if chosen != null:
			needs.append({"chain": chosen.chain, "tier": chosen.tier, "count": 1})
	var pool := customer_pool(board)
	return {"id": sequence * 2 + slot, "person": pool[(sequence + slot) % pool.size()], "needs": needs}

static func valid_order(o) -> bool:
	if not (o is Dictionary):
		return false
	if not _is_int(o.get("id")) or o.id < 0 or not _is_int(o.get("person")) or o.person < 0 or o.person >= 9:
		return false
	if not (o.get("needs") is Array) or o.needs.size() < 1 or o.needs.size() > 3:
		return false
	for n in o.needs:
		if not (n is Dictionary) or not CHAINS.has(n.get("chain")) or not _is_int(n.get("tier")) or n.tier < 2 or n.tier > 5 or not _is_int(n.get("count")) or n.count != 1:
			return false
	return true

static func _clean_order(o: Dictionary) -> Dictionary:
	var needs := []
	for n in o.needs:
		needs.append({"chain": n.chain, "tier": int(n.tier), "count": 1})
	return {"id": int(o.id), "person": int(o.person), "needs": needs}

static func ensure_orders(board: Dictionary) -> Array:
	var seq = board.get("orderSequence")
	board.orderSequence = mini(int(seq), 10000000) if (_is_int(seq) and seq >= 0) else 0
	var ok: bool = board.get("orders") is Array and board.orders.size() == 2
	if ok:
		ok = valid_order(board.orders[0]) and valid_order(board.orders[1]) and board.orders[0].id != board.orders[1].id
	if ok:
		for o in board.orders:
			for n in o.needs:
				if not has_generator(board, n.chain):
					ok = false
	if ok:
		board.orders = [_clean_order(board.orders[0]), _clean_order(board.orders[1])]
	else:
		var first := make_order(board.orderSequence, 0, board)
		board.orders = [first, make_order(board.orderSequence, 1, board, first.needs)]
	return board.orders

static func availability(board: Dictionary, order: Dictionary) -> Array:
	var used := {}
	var out := []
	for need in order.needs:
		var found := []
		for n in need.count:
			var index := -1
			for i in board.cells.size():
				var c = board.cells[i]
				if not used.has(i) and is_item(c) and c.chain == need.chain and c.tier == need.tier:
					index = i
					break
			if index < 0:
				break
			used[index] = true
			found.append(index)
		out.append({"ready": found.size() == need.count, "indices": found})
	return out

static func indices(board: Dictionary, order: Dictionary):
	var found := availability(board, order)
	var all := []
	for f in found:
		if not f.ready:
			return null
		all.append_array(f.indices)
	return all

static func next_action(board: Dictionary, order, now: int):
	if not valid_order(order):
		return null
	var status := availability(board, order)
	var reserved := {}
	for s in status:
		for i in s.indices:
			reserved[i] = true
	var choices := []
	for n in order.needs.size():
		if status[n].ready:
			continue
		var need = order.needs[n]
		var pair := []
		var tier: int = need.tier - 1
		while tier >= 1 and pair.is_empty():
			var matches := []
			for i in board.cells.size():
				var c = board.cells[i]
				if not reserved.has(i) and is_item(c) and c.chain == need.chain and c.tier == tier:
					matches.append(i)
			if matches.size() >= 2:
				pair = matches.slice(0, 2)
			tier -= 1
		if not pair.is_empty():
			choices.append({"need": need, "indices": pair, "kind": "merge", "rank": 0})
			continue
		var index := find_generator_index(board.cells, need.chain)
		if index < 0:
			continue
		var source = board.cells[index]
		var charged: bool = source.charges > 0 or source.readyAt <= now
		var room := false
		for i in adjacent(index):
			if board.cells[i] == null:
				room = true
		var usable: bool = charged and board.energy > 0 and room
		var rank := 1 if usable else (2 if charged else 3)
		choices.append({"need": need, "indices": [index], "kind": "gather" if usable else "wait", "rank": rank})
	if choices.is_empty():
		return null
	choices.sort_custom(func(a, b): return a.rank < b.rank)
	return choices[0]

static func boutique_count(s: Dictionary) -> int:
	var b = s.get("boutique")
	if b is Dictionary and _is_int(b.get("completed")):
		return clampi(int(b.completed), 0, 16)
	return 0

static func order_reward(order: Dictionary, state) -> Dictionary:
	var effort := work(order.needs)
	var bonus := 1.0 + (boutique_count(state) if state != null else 0) * 0.02
	return {"coins": int(round((6 + effort * 3 + (order.needs.size() - 1) * 6) * bonus)), "stars": mini(3, maxi(1, int(ceil(effort / 8.0)))), "xp": effort * 2}

static func supplied(board: Dictionary, needs: Array, now: int, max_draws: float = INF) -> bool:
	var spent := 0.0
	var chains := []
	for n in needs:
		if not chains.has(n.chain):
			chains.append(n.chain)
	for chain in chains:
		var counts := [0, 0, 0, 0, 0, 0, 0, 0]
		var required := [0, 0, 0, 0, 0, 0, 0, 0]
		for cell in board.cells:
			if is_item(cell) and cell.chain == chain:
				counts[cell.tier] += 1
		for need in needs:
			if need.chain == chain:
				required[need.tier] += need.count
		var source = find_generator(board.cells, chain)
		var enough := func(cnt: Array) -> bool:
			var available := cnt.duplicate()
			for tier in range(1, 8):
				available[tier] -= required[tier]
				if available[tier] < 0:
					return false
				if tier < 7:
					available[tier + 1] += available[tier] / 2
			return true
		var charges: float = 0.0
		if source != null:
			var c: float = float(source.charges) if source.charges > 0 else (float(CHARGES) if source.readyAt <= now else 0.0)
			charges = minf(max_draws - spent, c)
		if enough.call(counts):
			continue
		var ok := false
		var draw := 1
		while draw <= charges:
			var t := 2 if (source.level == 2 and (int(source.draws) + draw) % 4 == 0) else 1
			counts[t] += 1
			if enough.call(counts):
				spent += draw
				ok = true
				break
			draw += 1
		if not ok:
			return false
	return true

static func relief(board: Dictionary, order, now: int) -> Dictionary:
	if not valid_order(order):
		return {"available": false, "reason": "invalid"}
	if indices(board, order) != null:
		return {"available": false, "reason": "ready"}
	var energy: float = maxf(0.0, floor(float(board.energy)))
	if supplied(board, order.needs, now, energy):
		return {"available": false, "reason": "supplied"}
	var candidates := []
	for chain in CHAINS:
		if not has_generator(board, chain):
			continue
		for tier in range(2, 4):
			if order.needs.size() == 1 and order.needs[0].chain == chain and order.needs[0].tier == tier:
				continue
			var need := {"chain": chain, "tier": tier, "count": 1}
			if supplied(board, [need], now, energy):
				candidates.append({"need": need, "merges": merges_needed(board.cells, chain, tier)})
	candidates.sort_custom(func(a, b):
		var ma: float = minf(a.merges, 3.0)
		var mb: float = minf(b.merges, 3.0)
		if ma != mb:
			return ma < mb
		if a.need.tier != b.need.tier:
			return a.need.tier < b.need.tier
		return CHAINS.find(a.need.chain) < CHAINS.find(b.need.chain))
	if candidates.is_empty():
		return {"available": false, "reason": "no-alternative"}
	return {"available": true, "reason": "cooldown", "next": candidates[0].need}

static func replace_order(state: Dictionary, id: int, now: int) -> Dictionary:
	var board: Dictionary = state.atelier
	var order = null
	for o in board.orders:
		if o.id == id:
			order = o
	var choice := relief(board, order, now)
	if not choice.available:
		return {"ok": false, "reason": choice.reason}
	order.needs = [choice.next.duplicate()]
	return {"ok": true, "nextId": order.id}

static func deliver(state: Dictionary, id: int, now: int) -> Dictionary:
	var board: Dictionary = state.atelier
	var orders := ensure_orders(board)
	var slot := -1
	for i in orders.size():
		if orders[i].id == id:
			slot = i
	if slot < 0:
		return {"ok": false}
	var order = orders[slot]
	var consumed = indices(board, order)
	if consumed == null:
		return {"ok": false}
	var payout := order_reward(order, state)
	if (board.orderSequence + 1) % 5 == 0:
		payout.gems = 1
	for i in consumed:
		board.cells[i] = null
	for key in payout:
		state[key] = int(state.get(key, 0)) + payout[key]
	boutique_sync(state, now)
	record_delivery(state, now)
	board.orderSequence += 1
	var other = orders[1 - slot]
	var next := make_order(board.orderSequence, slot, board, other.needs)
	if next.person == other.person:
		var pool := customer_pool(board)
		next.person = pool[(pool.find(next.person) + 1) % pool.size()]
	orders[slot] = next
	return {"ok": true, "consumed": consumed, "reward": payout, "nextId": next.id, "order": order}

# ---------- merge-rewards ----------
const EVERY := 5
const DROPS := 4

static func rewards_ensure(board: Dictionary) -> void:
	var earned: int = board.orderSequence / EVERY
	var c = board.get("chestsClaimed")
	board.chestsClaimed = clampi(int(c), 0, earned) if _is_int(c) else 0

static func rewards_pending(board: Dictionary) -> int:
	rewards_ensure(board)
	return board.orderSequence / EVERY - board.chestsClaimed

static func rewards_claim(board: Dictionary) -> Dictionary:
	if rewards_pending(board) == 0:
		return {"ok": false, "reason": "invalid"}
	var to := first_null(board.cells)
	if to < 0:
		return {"ok": false, "reason": "chestSpace"}
	board.cells[to] = {"kind": "chest", "drops": DROPS, "seed": board.chestsClaimed}
	board.chestsClaimed += 1
	return {"ok": true, "type": "chest", "to": to}

static func rewards_open(board: Dictionary, index: int) -> Dictionary:
	var chest = board.cells[index]
	if kind(chest) != "chest":
		return {"ok": false, "reason": "invalid"}
	var to := -1
	if chest.drops == 1:
		to = index
	else:
		for i in adjacent(index):
			if board.cells[i] == null:
				to = i
				break
		if to < 0:
			to = first_null(board.cells)
	if to < 0:
		return {"ok": false, "reason": "chestSpace"}
	var step: int = DROPS - chest.drops
	var it := item("lea" if (chest.seed + step / 2) % 2 == 1 else "fab", 1 + step % 2)
	chest.drops -= 1
	board.cells[to] = it
	var discovery := discover(board, it.chain + str(it.tier))
	return {"ok": true, "type": "gift", "to": to, "from": index, "item": it, "discovery": discovery, "remaining": chest.drops}

static func hint(board: Dictionary) -> Array:
	var cells: Array = board.cells
	for i in cells.size():
		if not is_item(cells[i]):
			continue
		for j in range(i + 1, cells.size()):
			if can_merge(cells[i], cells[j]):
				return [i, j]
	return []

# ---------- merge-storage ----------
static func storage_sanitize(v):
	if v is Dictionary and v.get("kind") == "item" and CHAINS.has(v.get("chain")) and _is_int(v.get("tier")) and v.tier >= 1 and v.tier <= 7:
		return item(v.chain, int(v.tier))
	return null

static func storage_store(board: Dictionary, index: int) -> Dictionary:
	board.storage = storage_sanitize(board.get("storage"))
	if board.storage != null:
		return {"ok": false, "reason": "occupied"}
	if index < 0 or index >= SIZE or not is_item(board.cells[index]):
		return {"ok": false, "reason": "select"}
	board.storage = board.cells[index]
	board.cells[index] = null
	return {"ok": true, "type": "store", "from": index}

static func storage_take(board: Dictionary, index: int) -> Dictionary:
	var piece = storage_sanitize(board.get("storage"))
	if piece == null:
		return {"ok": false, "reason": "empty"}
	var to := index if (index >= 0 and index < SIZE and board.cells[index] == null) else first_null(board.cells)
	if to < 0:
		return {"ok": false, "reason": "space"}
	board.cells[to] = piece
	board.storage = null
	return {"ok": true, "type": "retrieve", "to": to, "item": piece}

# ---------- merge-bubbles ----------
const BUBBLE_LIFE := 60000

static func bubble_price(b: Dictionary) -> int:
	return int(b.tier) + 1

static func bubbles_ensure(board: Dictionary, now: int) -> bool:
	var old := JSON.stringify(board.get("bubbles", []))
	var out := []
	if board.get("bubbles") is Array:
		for o in board.bubbles:
			if o is Dictionary and _is_int(o.get("id")) and o.id > 0 and CHAINS.has(o.get("chain")) and _is_int(o.get("tier")) and o.tier >= 2 and o.tier <= 7 and _num(o.get("expiresAt"), null) != null and o.expiresAt > now and o.expiresAt <= now + int(perk(board, "life", BUBBLE_LIFE)):
				out.append({"id": int(o.id), "chain": o.chain, "tier": int(o.tier), "expiresAt": int(o.expiresAt)})
	board.bubbles = out.slice(0, 1)
	return old != JSON.stringify(board.bubbles)

static func bubble_offer(board: Dictionary, result: Dictionary, now: int):
	bubbles_ensure(board, now)
	if result.get("type") != "merge" or not result.ok or board.merges % 9 != 0 or board.bubbles.size() > 0:
		return null
	var b := {"id": board.merges, "chain": result.item.chain, "tier": result.item.tier, "expiresAt": now + int(perk(board, "life", BUBBLE_LIFE))}
	board.bubbles.append(b)
	return b

static func bubble_dismiss(board: Dictionary, id: int) -> bool:
	for i in board.bubbles.size():
		if board.bubbles[i].id == id:
			board.bubbles.remove_at(i)
			return true
	return false

static func bubble_claim(state: Dictionary, id: int, now: int) -> Dictionary:
	var board: Dictionary = state.atelier
	bubbles_ensure(board, now)
	var bubble = null
	for o in board.bubbles:
		if o.id == id:
			bubble = o
	if bubble == null:
		return {"ok": false, "reason": "bubbleExpired"}
	var to := first_null(board.cells)
	if to < 0:
		return {"ok": false, "reason": "chestSpace"}
	if state.gems < bubble_price(bubble):
		return {"ok": false, "reason": "bubbleGems"}
	state.gems -= bubble_price(bubble)
	bubble_dismiss(board, id)
	var it := item(bubble.chain, bubble.tier)
	board.cells[to] = it
	var discovery := discover(board, it.chain + str(it.tier))
	return {"ok": true, "type": "gift", "to": to, "item": it, "discovery": discovery}

# ---------- boutique（精品店翻新：星星 → 解锁新材料链 / 熟练工具 / 新顾客） ----------
const SLOTS := ["rug", "counter", "shelf", "sofa", "mirror", "flowers", "chandelier", "window"]
const B_ORDER := ["rug", "counter", "shelf", "sofa", "mirror", "flowers", "chandelier", "window", "rug", "counter", "shelf", "sofa", "mirror", "flowers", "chandelier", "window"]
const COSTS := [2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 8]

static func chapter(s: Dictionary) -> int:
	var n := boutique_count(s)
	return 0 if n < 4 else (1 if n < 10 else (2 if n < 16 else 3))

static func levels(s: Dictionary) -> Dictionary:
	var r := {}
	for k in SLOTS:
		r[k] = 0
	for i in boutique_count(s):
		r[B_ORDER[i]] += 1
	return r

static func boutique_task(s: Dictionary):
	var i := boutique_count(s)
	if i >= 16:
		return null
	return {"id": i, "slot": B_ORDER[i], "level": 1 if i < 8 else 2, "cost": COSTS[i]}

static func boutique_sync(s: Dictionary, now: int) -> Array:
	var n := boutique_count(s)
	var up := boutique_up(s)
	if n == 16:
		var keep: Dictionary = s.boutique.duplicate()
		keep.completed = n
		keep.up = up
		s.boutique = keep
		daily(s, now)
	else:
		s.boutique = {"completed": n, "up": up}
	apply_perks(s)
	var missing := []
	var board: Dictionary = s.atelier
	for pair in [[4, "spk"], [10, "rib"]]:
		if n < pair[0] or has_generator(board, pair[1]):
			continue
		var index := first_null(board.cells)
		if index < 0:
			missing.append(pair[1])
			continue
		board.cells[index] = {"kind": "generator", "chain": pair[1], "charges": CHARGES, "readyAt": 0, "level": 1, "draws": 0}
		discover(board, pair[1] + "1")
	for cell in board.cells:
		if kind(cell) == "generator":
			var need := 4 if (cell.chain == "fab" or cell.chain == "lea") else (10 if cell.chain == "spk" else 14)
			if n >= need:
				cell.level = 2
	return missing

static func renovate(s: Dictionary, id: int, now: int) -> Dictionary:
	var next = boutique_task(s)
	if next == null or id != next.id:
		return {"ok": false, "reason": "stale"}
	if s.stars < next.cost:
		return {"ok": false, "reason": "stars"}
	var old_chapter := chapter(s)
	var old_daily = s.boutique.get("daily")
	s.stars -= next.cost
	var up := boutique_up(s)
	s.boutique = {"completed": next.id + 1, "up": up}
	if next.id == 15 and old_daily is Dictionary:
		s.boutique.daily = old_daily
	apply_perks(s)
	tick(s.atelier, now)
	s.atelier.energy = mini(ecap(s.atelier), s.atelier.energy + 16)
	var pending := boutique_sync(s, now)
	return {"ok": true, "task": next, "chapterComplete": chapter(s) != old_chapter, "pending": pending}

static func utc_key(now: int) -> String:
	return Time.get_datetime_string_from_unix_time(now / 1000).substr(0, 10)

static func daily(s: Dictionary, now: int) -> Dictionary:
	var key := utc_key(now)
	var old = s.boutique.get("daily")
	var valid: bool = old is Dictionary and old.get("key") is String and old.key.length() == 10
	if not valid or old.key < key:
		s.boutique.daily = {"key": key, "delivered": 0, "claimed": false}
	else:
		s.boutique.daily = {"key": old.key, "delivered": clampi(int(old.get("delivered", 0)), 0, 5), "claimed": old.get("claimed") == true}
	return s.boutique.daily

static func record_delivery(s: Dictionary, now: int) -> void:
	if boutique_count(s) == 16:
		var d := daily(s, now)
		d.delivered = mini(5, d.delivered + 1)

static func claim_daily(s: Dictionary, key: String, now: int) -> bool:
	if boutique_count(s) != 16:
		return false
	var d := daily(s, now)
	if d.key != key or d.claimed or d.delivered < 5:
		return false
	d.claimed = true
	tick(s.atelier, now)
	s.atelier.energy = mini(ecap(s.atelier), s.atelier.energy + 20)
	s.coins += 50
	s.gems += 1
	return true

# ---------- MergeGuide（新手五步引导） ----------
const GUIDE_PLANS := [
	{"cells": [16], "kind": "generate"},
	{"cells": [23, 24], "kind": "merge", "to": 24},
	{"cells": [30, 15], "kind": "move", "to": 15},
	{"cells": [24, 15], "kind": "merge", "to": 15},
	{"cells": [], "kind": "delivery"},
	{"cells": [], "kind": "finish"},
]

static func guide_active(s: Dictionary) -> bool:
	return s.mergeGuide < 6

static func guide_allows(s: Dictionary, index: int) -> bool:
	if s.mergeGuide >= 6:
		return true
	return GUIDE_PLANS[s.mergeGuide].cells.has(index)

static func guide_advance(s: Dictionary, event: Dictionary) -> bool:
	var step: int = s.mergeGuide
	if step >= GUIDE_PLANS.size():
		return false
	var plan: Dictionary = GUIDE_PLANS[step]
	if not event.get("ok", false) or event.get("type") != plan.kind:
		return false
	if plan.has("to") and event.get("to") != plan.to:
		return false
	if step == 3 and event.get("opened", []).is_empty():
		return false
	s.mergeGuide += 1
	if s.mergeGuide == 5:
		s.gems += 5
	return true

# ---------- 存档（save.js 中合成相关字段） ----------
static func fresh_save(now: int) -> Dictionary:
	var atelier := create(now)
	atelier.orderSequence = 0
	atelier.chestsClaimed = 0
	atelier.bubbles = []
	atelier.orders = [make_order(0, 0, null), make_order(0, 1, null)]
	return {"version": 3, "savedAt": 0, "atelier": atelier, "boutique": {"completed": 0}, "mergeGuide": 0, "stars": 0, "gems": 0, "xp": 0, "coins": 30, "polish": polish_sanitize(null, now), "loop": loop_sanitize(null, now), "shop": shop_sanitize(null, now)}

static func sanitize_save(input, now: int) -> Dictionary:
	var s := fresh_save(now)
	if not (input is Dictionary):
		return s
	for k in ["coins", "stars", "gems", "xp"]:
		var v = input.get(k)
		if _num(v, null) != null and v >= 0:
			s[k] = mini(10000000, int(floor(v)))
	var a = input.get("atelier")
	var bin0 = input.get("boutique")
	var pre := {"boutique": {"completed": 0}}
	if bin0 is Dictionary:
		pre.boutique = {"completed": bin0.get("completed"), "up": bin0.get("up")}
	pre.boutique.up = boutique_up(pre)
	s.atelier = sanitize_board(a, now, perks_for(pre))
	var ain: Dictionary = a if a is Dictionary else {}
	s.atelier.storage = storage_sanitize(ain.get("storage"))
	s.atelier.orderSequence = ain.get("orderSequence")
	s.atelier.orders = ain.get("orders")
	ensure_orders(s.atelier)
	s.atelier.chestsClaimed = ain.get("chestsClaimed")
	rewards_ensure(s.atelier)
	s.atelier.bubbles = ain.get("bubbles", [])
	bubbles_ensure(s.atelier, now)
	var mg = input.get("mergeGuide")
	s.mergeGuide = int(mg) if (_is_int(mg) and mg >= 0 and mg <= 6) else (6 if s.atelier.merges > 0 else 0)
	var sv = input.get("savedAt")
	s.savedAt = clampi(int(sv), 0, now) if _num(sv, null) != null else 0
	var bin = input.get("boutique")
	var completed := 0
	if bin is Dictionary and _is_int(bin.get("completed")):
		completed = clampi(int(bin.completed), 0, 16)
	s.boutique = {"completed": completed, "up": bin.get("up") if bin is Dictionary else null}
	s.boutique.up = boutique_up(s)
	if bin is Dictionary and bin.has("daily"):
		s.boutique.daily = bin.daily
	boutique_sync(s, now)
	s.polish = polish_sanitize(input.get("polish"), now)
	s.loop = loop_sanitize(input.get("loop"), now)
	s.shop = shop_sanitize(input.get("shop"), now, s)
	return s

# ---------- 擦鞋抛光（2026-12-08 新增；只新增，上面的规则与数值不变） ----------
# 来源：新手引导结束、完成第 6 份心愿之后，每完成 3 份心愿，刚收到鞋的那位顾客会把一只鞋送回来清洗，
#       作为棋盘上的特殊物品「待清洁的鞋」出现（同一时间最多 1 只，每天最多 6 只，没有空位就不来）。
# 消耗：开始擦鞋时用 1 团「毛线团」（布艺 3 级，相当于 4 次获取）做擦鞋绒球；没有时可改用 5 点能量。
# 产出：按清洁度 + 光泽评 0–3 星；3 星 = 20 金币 + 1 星星 + 小惊喜（+2 能量；每第 3 次满分改为 +1 宝石）。
#       金币和心愿一样享受精品店加成，「珍珠鞋油」再 +25%。
const POLISH_SHOES := ["block", "bowsling", "crystalpump", "loafer", "pearlpump", "wedge"]
const POLISH_EVERY := 3
const POLISH_DAILY := 6
const POLISH_MIN_SEQ := 6
const POLISH_CLOTH := {"chain": "fab", "tier": 3}
const POLISH_ENERGY := 5
const POLISH_COINS := [2, 8, 14, 20]
const POLISH_MASK_MAX := 60000
const POLISH_UPGRADES := [
	{"id": "brush", "cost": 4},   # 柔云鞋刷：笔刷大 30%，泥点擦得更快
	{"id": "oil", "cost": 6},     # 珍珠鞋油：抛光快 30%，擦鞋金币 +25%
]

static func polish_sanitize(p, now: int) -> Dictionary:
	var out := {"day": utc_key(now), "spawned": 0, "done": 0, "perfect": 0, "brush": false, "oil": false, "intro": false}
	if not (p is Dictionary):
		return out
	for k in ["done", "perfect"]:
		if _is_int(p.get(k)) and p[k] >= 0:
			out[k] = mini(10000000, int(p[k]))
	for k in ["brush", "oil", "intro"]:
		out[k] = _flag(p.get(k))
	if p.get("day") is String and p.day == out.day and _is_int(p.get("spawned")):
		out.spawned = clampi(int(p.spawned), 0, POLISH_DAILY)
	return out

static func _flag(v) -> bool:
	return v is bool and v

static func polish_state(s: Dictionary, now: int) -> Dictionary:
	if not (s.get("polish") is Dictionary) or s.polish.get("day") != utc_key(now):
		s.polish = polish_sanitize(s.get("polish"), now)
	return s.polish

static func polish_sanitize_cell(c: Dictionary):
	var shoe = c.get("shoe")
	if not _is_int(shoe) or shoe < 0 or shoe >= POLISH_SHOES.size():
		return null
	var out := {"kind": "dirty", "shoe": int(shoe), "person": 0, "seed": 0, "paid": _flag(c.get("paid")), "phase": 0, "clean": 0.0, "shine": 0.0}
	if _is_int(c.get("person")) and c.person >= 0 and c.person < 9:
		out.person = int(c.person)
	if _is_int(c.get("seed")) and c.seed >= 0:
		out.seed = int(c.seed)
	if out.paid:
		out.phase = 1 if _num(c.get("phase"), 0) == 1 else 0
		out.clean = clampf(float(_num(c.get("clean"), 0.0)), 0.0, 1.0)
		out.shine = clampf(float(_num(c.get("shine"), 0.0)), 0.0, 1.0) if out.phase == 1 else 0.0
		if c.get("mask") is String and c.mask.length() <= POLISH_MASK_MAX:
			out.mask = c.mask
	return out

static func is_dirty(c) -> bool:
	return kind(c) == "dirty"

static func dirty_index(board: Dictionary) -> int:
	for i in board.cells.size():
		if is_dirty(board.cells[i]):
			return i
	return -1

## 交付心愿之后调用：符合条件时在空位放一只待清洁的鞋，返回格子序号（-1 = 这次没来）。
static func polish_after_delivery(s: Dictionary, person: int, now: int) -> int:
	var board: Dictionary = s.atelier
	var p := polish_state(s, now)
	if s.mergeGuide < 6 or board.orderSequence < POLISH_MIN_SEQ or board.orderSequence % POLISH_EVERY != 0:
		return -1
	if p.spawned >= POLISH_DAILY or dirty_index(board) >= 0:
		return -1
	var to := polish_spot(board)
	if to < 0:
		return -1
	p.spawned += 1
	var seed: int = (int(board.orderSequence) * 7919 + person * 97 + 13) & 0x7FFFFFFF
	board.cells[to] = {"kind": "dirty", "shoe": (int(board.orderSequence) / POLISH_EVERY) % POLISH_SHOES.size(), "person": clampi(person, 0, 8), "seed": seed, "paid": false, "phase": 0, "clean": 0.0, "shine": 0.0}
	return to

## 放脏鞋的位置：优先不挨着工具篮的空位（不挡材料产出），没有再用第一个空位
static func polish_spot(board: Dictionary) -> int:
	for i in board.cells.size():
		if board.cells[i] != null:
			continue
		var near := false
		for j in adjacent(i):
			if kind(board.cells[j]) == "generator":
				near = true
		if not near:
			return i
	return first_null(board.cells)

## 拿什么做擦鞋绒球：{"kind":"cloth","index":i} / {"kind":"energy"} / {"kind":"none"}；已付过为 "paid"
static func polish_cost(s: Dictionary, index: int) -> Dictionary:
	var board: Dictionary = s.atelier
	if valid_index(index) and is_dirty(board.cells[index]) and _flag(board.cells[index].get("paid")):
		return {"kind": "paid"}
	for i in board.cells.size():
		var c = board.cells[i]
		if is_item(c) and c.chain == POLISH_CLOTH.chain and c.tier == POLISH_CLOTH.tier:
			return {"kind": "cloth", "index": i}
	if board.energy >= POLISH_ENERGY:
		return {"kind": "energy"}
	return {"kind": "none"}

static func polish_start(s: Dictionary, index: int, now: int) -> Dictionary:
	var board: Dictionary = s.atelier
	if not valid_index(index) or not is_dirty(board.cells[index]):
		return {"ok": false, "reason": "invalid"}
	var cell: Dictionary = board.cells[index]
	if cell.paid:
		return {"ok": true, "paid": "already", "from": -1}
	tick(board, now)
	var cost := polish_cost(s, index)
	if cost.kind == "cloth":
		board.cells[cost.index] = null
	elif cost.kind == "energy":
		board.energy -= POLISH_ENERGY
	else:
		return {"ok": false, "reason": "polishCost"}
	cell.paid = true
	return {"ok": true, "paid": cost.kind, "from": cost.get("index", -1)}

## 还没开始擦的鞋可以直接退回（不花费、没有谢礼），腾出格子；已开始的请用「按进度交还」
static func polish_discard(s: Dictionary, index: int) -> Dictionary:
	var board: Dictionary = s.atelier
	if not valid_index(index) or not is_dirty(board.cells[index]):
		return {"ok": false, "reason": "invalid"}
	if _flag(board.cells[index].get("paid")):
		return {"ok": false, "reason": "paid"}
	board.cells[index] = null
	return {"ok": true}

## 保存进度（只对已付费的鞋；清洁度 / 光泽只增不减）
static func polish_progress(s: Dictionary, index: int, phase: int, clean: float, shine: float, mask: String) -> bool:
	var board: Dictionary = s.atelier
	if not valid_index(index) or not is_dirty(board.cells[index]) or not board.cells[index].paid:
		return false
	var c: Dictionary = board.cells[index]
	c.phase = maxi(int(c.phase), 1 if phase == 1 else 0)
	c.clean = maxf(float(c.clean), clampf(clean, 0.0, 1.0))
	c.shine = maxf(float(c.shine), clampf(shine, 0.0, 1.0)) if c.phase == 1 else 0.0
	if mask.length() <= POLISH_MASK_MAX:
		c.mask = mask
	return true

static func polish_grade(clean: float, shine: float) -> int:
	if clean >= 0.95 and shine >= 0.999:
		return 3
	var p := clean * 0.6 + shine * 0.4
	if p >= 0.7:
		return 2
	if p >= 0.35:
		return 1
	return 0

static func polish_reward_for(s: Dictionary, grade: int, perfect_after: int) -> Dictionary:
	var oil: bool = s.get("polish") is Dictionary and _flag(s.polish.get("oil"))
	var bonus := (1.0 + boutique_count(s) * 0.02) * (1.25 if oil else 1.0)
	var r := {"coins": int(round(POLISH_COINS[clampi(grade, 0, 3)] * bonus)), "stars": 1 if grade == 3 else 0, "xp": grade * 2}
	if grade == 3:
		if perfect_after % 3 == 0:
			r.gems = 1
		else:
			r.energy = 2
	return r

## 结算（擦完，或中途按进度交还）：鞋从棋盘移除，奖励只发一次。
## hold = true 且鞋架已解锁、评分 ≥1：谢礼金币先不发，记进 shop.pend，由玩家选「收下谢礼」或「摆上鞋架」（二选一，只发一次）。
static func polish_finish(s: Dictionary, index: int, clean: float, shine: float, now: int, hold := false) -> Dictionary:
	var board: Dictionary = s.atelier
	if not valid_index(index) or not is_dirty(board.cells[index]) or not board.cells[index].paid:
		return {"ok": false, "reason": "invalid"}
	var c: Dictionary = board.cells[index]
	clean = maxf(clampf(clean, 0.0, 1.0), float(c.clean))
	shine = maxf(clampf(shine, 0.0, 1.0), float(c.shine))
	var grade := polish_grade(clean, shine)
	var p := polish_state(s, now)
	if grade == 3:
		p.perfect += 1
	p.done += 1
	var r := polish_reward_for(s, grade, p.perfect)
	tick(board, now)
	var held := false
	if hold and grade >= 1 and shop_slot_count(s) > 0:
		var sp := shop_state(s, now)
		if sp.pend == null:
			sp.pend = {"shoe": int(c.shoe), "grade": grade, "coins": int(r.coins), "person": int(c.person)}
			held = true
	if not held:
		s.coins = int(s.coins) + r.coins
	s.stars = int(s.stars) + r.stars
	s.xp = int(s.xp) + r.xp
	if r.has("gems"):
		s.gems = int(s.gems) + r.gems
	if r.has("energy"):
		board.energy = mini(ecap(board), board.energy + r.energy)
	board.cells[index] = null
	return {"ok": true, "type": "polish", "grade": grade, "reward": r, "held": held, "person": c.person, "shoe": c.shoe, "clean": clean, "shine": shine}

static func polish_buy(s: Dictionary, id: String) -> Dictionary:
	var p: Dictionary = s.polish
	for u in POLISH_UPGRADES:
		if u.id == id:
			if _flag(p.get(id)):
				return {"ok": false, "reason": "owned"}
			if s.stars < u.cost:
				return {"ok": false, "reason": "stars"}
			s.stars -= u.cost
			p[id] = true
			return {"ok": true, "id": id}
	return {"ok": false, "reason": "invalid"}

# ---------- 持续合成循环（2026-12-08 新增；订单生成 / 订单奖励数值不变，只新增） ----------
# 1) 礼盒（木箱）：在相邻格完成一次合成 = 敲一下；离中心近的 2 下、远的（四角附近）3 下打开。
#    新手引导期间仍按原版「相邻合成立即打开」（move 的 instant）。存档只在有裂纹时多一个 hits 字段。
# 2) 连击：3 秒内连续合成累计 ×2…×5；到 ×5 掉一个小礼（1 能量或 1 件 1–2 级材料），每分钟最多 1 次、每天最多 COMBO_GIFT_DAILY 次。
# 3) 幸运合成：每次合成 5% 额外多得一件同级物品（结果 ≤5 级、棋盘有空位、每天最多 LUCKY_DAILY 次）。
#    随机数用存档里的 loop.seed（LCG），可复现；测试可直接改 seed。
# 4) 今日心愿宝箱：每天（UTC，与擦鞋同一天）第 5 单开小宝箱（金币 + 能量），第 10 单开大宝箱（能量 + 1 宝石），
#    达成时进 pend 队列，玩家点「打开」才发奖（只发一次）。
const CRATE_NEAR := 2
const CRATE_FAR := 3
const COMBO_WINDOW_MS := 3000
const COMBO_MAX := 5
const COMBO_GIFT_GAP_MS := 60000
const COMBO_GIFT_DAILY := 20
const LUCKY_RATE := 0.05
const LUCKY_MAX_TIER := 5
const LUCKY_DAILY := 20
const LUCKY_TIER_DROP := 0     # 0 = 与合成结果同级
const WISH_SMALL := 5
const WISH_BIG := 10
const WISH_REWARDS := {"small": {"coins": 20, "energy": 5}, "big": {"energy": 10, "gems": 1}}

## 打开这个礼盒要敲几下（只看位置：离棋盘中心曼哈顿距离 ≤5 为 2 下，否则 3 下）
static func crate_need(index: int) -> int:
	var x := index % COLS
	var y := index / COLS
	var d := absi(x - COLS / 2) + absi(y - ROWS / 2)
	return CRATE_NEAR if d <= 5 else CRATE_FAR

static func crate_hits(c) -> int:
	if kind(c) != "crate":
		return 0
	return int(c.get("hits", 0))

## 在 to 合成时敲哪个相邻礼盒：已有裂纹的优先，其次剩余下数少的，再按格子序号
static func crate_target(board: Dictionary, to: int) -> int:
	var best := -1
	var best_key := Vector3i(0, 0, 0)
	for i in adjacent(to):
		var c = board.cells[i]
		if kind(c) != "crate":
			continue
		var h := crate_hits(c)
		var key := Vector3i(1 if h > 0 else 0, -(crate_need(i) - h), -i)
		if best < 0 or key > best_key:
			best = i
			best_key = key
	return best

static func loop_sanitize(p, now: int) -> Dictionary:
	var out := {"day": utc_key(now), "done": 0, "c5": false, "c10": false, "gifts": 0, "lucky": 0, "pend": [],
		"combo": 0, "comboAt": 0, "giftAt": 0, "seed": int(now / 1000) & 0x7FFFFFFF}
	if not (p is Dictionary):
		return out
	if _is_int(p.get("seed")) and p.seed >= 0:
		out.seed = int(p.seed) & 0xFFFFFFFF
	for k in ["comboAt", "giftAt"]:
		if _is_int(p.get(k)) and p[k] >= 0:
			out[k] = mini(int(p[k]), now)
	if _is_int(p.get("combo")):
		out.combo = clampi(int(p.combo), 0, COMBO_MAX)
	if p.get("pend") is Array:
		for x in p.pend:
			if (x == "small" or x == "big") and out.pend.size() < 2 and not out.pend.has(x):
				out.pend.append(x)
	if p.get("day") is String and p.day == out.day:
		if _is_int(p.get("done")) and p.done >= 0:
			out.done = mini(int(p.done), 100000)
		out.c5 = _flag(p.get("c5"))
		out.c10 = _flag(p.get("c10"))
		for k in [["gifts", COMBO_GIFT_DAILY], ["lucky", LUCKY_DAILY]]:
			if _is_int(p.get(k[0])):
				out[k[0]] = clampi(int(p[k[0]]), 0, k[1])
	return out

## 取当天的循环状态（跨天：今日单数、宝箱、连击礼 / 幸运次数清零；未领的宝箱 pend 保留）
static func loop_state(s: Dictionary, now: int) -> Dictionary:
	var p = s.get("loop")
	if not (p is Dictionary) or p.get("day") != utc_key(now):
		s.loop = loop_sanitize(p, now)
	return s.loop

static func loop_rand(p: Dictionary) -> float:
	p.seed = (int(p.seed) * 1664525 + 1013904223) & 0xFFFFFFFF
	return float(p.seed) / 4294967296.0

## 放额外物品的位置：合成格旁的空位，没有就第一个空位
static func _spot_near(board: Dictionary, at: int) -> int:
	if valid_index(at):
		for i in adjacent(at):
			if board.cells[i] == null:
				return i
	return first_null(board.cells)

## 每次（引导外）合成后调用：连击、连击小礼、幸运合成。返回 {combo, gift?, lucky?}
static func loop_after_merge(s: Dictionary, res: Dictionary, now: int) -> Dictionary:
	var out := {"combo": 0}
	if not res.get("ok", false) or res.get("type") != "merge":
		return out
	var p := loop_state(s, now)
	var board: Dictionary = s.atelier
	if int(p.combo) > 0 and now - int(p.comboAt) <= combo_window(s) and now >= int(p.comboAt):
		p.combo = mini(int(p.combo) + 1, COMBO_MAX)
	else:
		p.combo = 1
	p.comboAt = now
	out.combo = p.combo
	var roll_gift := loop_rand(p)
	var roll_kind := loop_rand(p)
	var roll_lucky := loop_rand(p)
	if p.combo >= COMBO_MAX:
		p.combo = 0      # 下一轮重新累计
		if now - int(p.giftAt) >= COMBO_GIFT_GAP_MS and int(p.gifts) < COMBO_GIFT_DAILY:
			p.giftAt = now
			p.gifts = int(p.gifts) + 1
			var to := _spot_near(board, res.get("to", -1))
			var chains := []
			for ch in CHAINS:
				if has_generator(board, ch):
					chains.append(ch)
			if roll_gift < 0.5 or to < 0 or chains.is_empty():
				tick(board, now)
				board.energy = mini(ecap(board), int(board.energy) + 1)
				out.gift = {"type": "energy", "amount": 1}
			else:
				var it := item(chains[int(roll_kind * chains.size()) % chains.size()], 1 if roll_kind * 10.0 - floor(roll_kind * 10.0) < 1.0 - gift_tier2(s) else 2)
				board.cells[to] = it
				out.gift = {"type": "item", "to": to, "item": it, "discovery": discover(board, it.chain + str(it.tier))}
	var tier := int(res.item.tier) - LUCKY_TIER_DROP
	if roll_lucky < lucky_rate(s) and int(res.item.tier) <= LUCKY_MAX_TIER and tier >= 1 and int(p.lucky) < LUCKY_DAILY:
		var to2 := _spot_near(board, res.get("to", -1))
		if to2 >= 0:
			p.lucky = int(p.lucky) + 1
			var it2 := item(res.item.chain, tier)
			board.cells[to2] = it2
			out.lucky = {"to": to2, "item": it2, "from": res.get("to", -1)}
	return out

## 交付后调用（引导外）：今日单数 +1，第 5 / 10 单把宝箱放进待开队列。返回 "small" / "big" / ""
static func loop_record_delivery(s: Dictionary, now: int) -> String:
	var p := loop_state(s, now)
	p.done = mini(int(p.done) + 1, 100000)
	if p.done >= WISH_SMALL and not p.c5:
		p.c5 = true
		if not p.pend.has("small"):
			p.pend.append("small")
		return "small"
	if p.done >= WISH_BIG and not p.c10:
		p.c10 = true
		if not p.pend.has("big"):
			p.pend.append("big")
		return "big"
	return ""

## 打开一个待开的今日心愿宝箱（每个只发一次）
static func loop_claim(s: Dictionary, now: int) -> Dictionary:
	var p := loop_state(s, now)
	if p.pend.is_empty():
		return {"ok": false, "reason": "invalid"}
	var which: String = p.pend[0]
	p.pend.remove_at(0)
	var r: Dictionary = WISH_REWARDS[which].duplicate()
	tick(s.atelier, now)
	s.coins = int(s.coins) + int(r.get("coins", 0))
	s.gems = int(s.gems) + int(r.get("gems", 0))
	s.atelier.energy = mini(ecap(s.atelier), int(s.atelier.energy) + int(r.get("energy", 0)))
	return {"ok": true, "which": which, "reward": r}

# ---------- 精品店家具功能 + 鞋架营业（2026-12-08 新增；订单生成与心愿奖励数值不变） ----------
# 16 处翻新 = 16 件家具（按原翻新顺序 B_ORDER；第 1 轮用 d_<slot>1 图，第 2 轮是第二件同类家具，用 d_<slot>2 图）。
# 等级：0 未翻新；★ = 用星星翻新（原翻新，价格 COSTS 不变；旧存档已翻新的 = ★）；★★ / ★★★ = 用金币升级（UP_COSTS）。
# 原「每处 +2% 心愿金币」保留（order_reward 未改），但不再是主要卖点。
# vals[等级]：0 = 未翻新时的基础值。
const PIECES := [
	{"slot": "rug", "art": "rug1", "short": "地毯", "key": "cap", "vals": [100, 110, 120, 130]},
	{"slot": "counter", "art": "counter1", "short": "收银台", "key": "cash", "vals": [0, 900, 1800, 3600]},
	{"slot": "shelf", "art": "shelf1", "short": "鞋架", "key": "slots", "vals": [0, 2, 4, 6]},
	{"slot": "sofa", "art": "sofa1", "short": "沙发", "key": "speed", "vals": [1.0, 0.85, 0.75, 0.65]},
	{"slot": "mirror", "art": "mirror1", "short": "试衣镜", "key": "shine", "vals": [1.0, 1.2, 1.35, 1.5]},
	{"slot": "flowers", "art": "flowers1", "short": "鲜花", "key": "combo", "vals": [3000, 3500, 4000, 4500]},
	{"slot": "chandelier", "art": "chandelier1", "short": "吊灯", "key": "lucky", "vals": [0.05, 0.07, 0.08, 0.09]},
	{"slot": "window", "art": "window1", "short": "橱窗", "key": "price", "vals": [1.0, 1.1, 1.2, 1.3]},
	{"slot": "rug", "art": "rug2", "short": "长毯", "key": "regen", "vals": [90000, 87000, 84000, 80000]},
	{"slot": "counter", "art": "counter2", "short": "包装台", "key": "cool", "vals": [240000, 210000, 180000, 150000]},
	{"slot": "shelf", "art": "shelf2", "short": "展示柜", "key": "starp", "vals": [0.08, 0.12, 0.16, 0.2]},
	{"slot": "sofa", "art": "sofa2", "short": "会客沙发", "key": "clean", "vals": [1.0, 1.15, 1.3, 1.45]},
	{"slot": "mirror", "art": "mirror2", "short": "落地镜", "key": "life", "vals": [60000, 90000, 120000, 180000]},
	{"slot": "flowers", "art": "flowers2", "short": "花瓶", "key": "gift2", "vals": [0.3, 0.5, 0.7, 0.9]},
	{"slot": "chandelier", "art": "chandelier2", "short": "水晶灯", "key": "free", "vals": [0, 30, 20, 14]},
	{"slot": "window", "art": "window2", "short": "大橱窗", "key": "slots2", "vals": [0, 1, 2, 3]},
]
## ★★ / ★★★ 升级价格 = 星星 + 金币（2026-12-08 调整：原纯金币 200/500…）。按章节（第 1 章 4 件 / 第 2 章 6 件 / 第 3 章 6 件），[★→★★, ★★→★★★]
const UP_STARS := [[30, 60], [55, 110], [90, 180]]
const UP_COINS := [[700, 1400], [1150, 2500], [2000, 4200]]
const UP_COSTS := UP_COINS   # 旧名字兼容

static func boutique_up(s) -> Array:
	var out := []
	var n := boutique_count(s)
	var b = s.get("boutique")
	var src = b.get("up") if b is Dictionary else null
	for i in 16:
		var v := 0
		if src is Array and i < src.size() and _is_int(src[i]) and i < n:
			v = clampi(int(src[i]), 0, 2)
		out.append(v)
	return out

static func piece_level(s, i: int) -> int:
	if i < 0 or i >= 16 or i >= boutique_count(s):
		return 0
	return 1 + int(boutique_up(s)[i])

static var perks_off := false   # 仅模拟测试：对照组「家具没有功能」

static func piece_val(s, i: int, level := -1):
	var lv := piece_level(s, i) if level < 0 else clampi(level, 0, 3)
	if perks_off:
		lv = 0
	return PIECES[i].vals[lv]

static func piece_chapter(i: int) -> int:
	return 0 if i < 4 else (1 if i < 10 else 2)

## 升级的金币价（-1 = 不能升级：未翻新或已满级）
static func up_cost(s, i: int) -> int:
	var lv := piece_level(s, i)
	if lv < 1 or lv >= 3:
		return -1
	return UP_COINS[piece_chapter(i)][lv - 1]

## 升级的星星价（-1 = 不能升级）
static func up_stars(s, i: int) -> int:
	var lv := piece_level(s, i)
	if lv < 1 or lv >= 3:
		return -1
	return UP_STARS[piece_chapter(i)][lv - 1]

## 升级还差什么：{"ok", "stars": 差几颗, "coins": 差多少金币}（ok=false 且两者都 0 = 不能升级）
static func up_short(s, i: int) -> Dictionary:
	var c := up_cost(s, i)
	var st := up_stars(s, i)
	if c < 0 or st < 0:
		return {"ok": false, "stars": 0, "coins": 0, "valid": false}
	var ds := maxi(0, st - int(s.stars))
	var dc := maxi(0, c - int(s.coins))
	return {"ok": ds == 0 and dc == 0, "stars": ds, "coins": dc, "valid": true}

static func up_affordable(s, i: int) -> bool:
	return bool(up_short(s, i).ok)

## 下一件最值得升级的家具：星星价最低（同价看金币），-1 = 没有可升级的
static func up_next(s) -> int:
	var best := -1
	for i in boutique_count(s):
		var c := up_cost(s, i)
		if c < 0:
			continue
		if best < 0 or up_stars(s, i) < up_stars(s, best) or (up_stars(s, i) == up_stars(s, best) and c < up_cost(s, best)):
			best = i
	return best

static func boutique_upgrade(s: Dictionary, i: int, now: int) -> Dictionary:
	var cost := up_cost(s, i)
	var scost := up_stars(s, i)
	if cost < 0 or scost < 0:
		return {"ok": false, "reason": "invalid"}
	var lack_s := int(s.stars) < scost
	var lack_c := int(s.coins) < cost
	if lack_s or lack_c:
		return {"ok": false, "reason": "both" if (lack_s and lack_c) else ("stars" if lack_s else "coins"), "need_stars": maxi(0, scost - int(s.stars)), "need_coins": maxi(0, cost - int(s.coins))}
	shop_advance(s, now)       # 先按旧数值结算营业，再换新数值
	tick(s.atelier, now)
	var up := boutique_up(s)
	var before = piece_val(s, i)
	s.coins = int(s.coins) - cost
	s.stars = int(s.stars) - scost
	up[i] += 1
	s.boutique.up = up
	apply_perks(s)
	return {"ok": true, "index": i, "level": piece_level(s, i), "cost": cost, "stars": scost, "before": before, "after": piece_val(s, i)}

static func perks_for(s) -> Dictionary:
	return {"cap": int(piece_val(s, 0)), "regen": int(piece_val(s, 8)), "cool": int(piece_val(s, 9)), "free": int(piece_val(s, 14)), "life": int(piece_val(s, 12))}

static func apply_perks(s: Dictionary) -> void:
	if not (s.get("atelier") is Dictionary):
		return
	var b: Dictionary = s.atelier
	b.perk = perks_for(s)
	if int(b.get("energy", 0)) > ecap(b):
		b.energy = ecap(b)

static func perk(board, key: String, dflt):
	if board is Dictionary:
		var p = board.get("perk")
		if p is Dictionary and p.has(key):
			return p[key]
	return dflt

static func ecap(board) -> int:
	return int(perk(board, "cap", MAX_ENERGY))

static func lucky_rate(s) -> float:
	return float(piece_val(s, 6)) if s is Dictionary else LUCKY_RATE

static func combo_window(s) -> int:
	return int(piece_val(s, 5)) if s is Dictionary else COMBO_WINDOW_MS

static func gift_tier2(s) -> float:
	return float(piece_val(s, 13)) if s is Dictionary else 0.3

static func polish_mults(s) -> Dictionary:
	return {"shine": float(piece_val(s, 4)), "clean": float(piece_val(s, 11))}

# ----- 鞋架陈列 = 离线营业 -----
# 鞋架格子（鞋架 2/4/6 + 大橱窗 +1/+2/+3）里放：擦好的鞋（擦鞋结算时选「摆上鞋架」，代替立刻收下谢礼金币，二选一）
# 或 5 级以上合成品。每件按自己的倒计时卖出（沙发让它更快），金币进收银台（橱窗让它更贵），收银台满就停；
# 每卖出一件 SHOP_STAR 概率多 1 颗星星（展示柜提高，每天最多 SHOP_STAR_DAILY 颗）。离线最多算 8 小时。
const SHOP_MAX_SLOTS := 9
const SHOP_OFFLINE_MS := 8 * 3600000
const SHOP_SHOE := [[0, 0], [110, 40], [220, 60], [380, 90]]     # 评分 → [金币, 分钟]（擦得越好越值钱：奖励擦鞋）
const SHOP_ITEM := {5: [160, 45], 6: [300, 90], 7: [600, 180]}   # 合成品等级 → [金币, 分钟]（≈9.4–10 金币/能量，心愿约 19）
const SHOP_ITEM_MIN := 5
const SHOP_STAR_DAILY := 3

static func shop_slot_count(s) -> int:
	return int(piece_val(s, 2)) + int(piece_val(s, 15))

static func shop_cap(s) -> int:
	return int(piece_val(s, 1))

## 一件陈列品的 [金币, 毫秒]（按当前家具数值）
static func shop_offer(s, e: Dictionary) -> Array:
	var base := [0, 0]
	if e.get("k") == "shoe":
		base = SHOP_SHOE[clampi(int(e.get("grade", 0)), 0, 3)]
	elif e.get("k") == "item":
		base = SHOP_ITEM.get(clampi(int(e.get("tier", 0)), 0, 7), [0, 0])
	return [int(round(base[0] * float(piece_val(s, 7)))), int(round(base[1] * 60000.0 * float(piece_val(s, 3))))]

static func _shop_entry_clean(s, e):
	if not (e is Dictionary):
		return null
	var out = null
	if e.get("k") == "shoe" and _is_int(e.get("shoe")) and e.shoe >= 0 and e.shoe < POLISH_SHOES.size() and _is_int(e.get("grade")) and e.grade >= 1 and e.grade <= 3:
		out = {"k": "shoe", "shoe": int(e.shoe), "grade": int(e.grade)}
	elif e.get("k") == "item" and CHAINS.has(e.get("chain")) and _is_int(e.get("tier")) and e.tier >= SHOP_ITEM_MIN and e.tier <= 7:
		out = {"k": "item", "chain": e.chain, "tier": int(e.tier)}
	if out == null:
		return null
	var o := shop_offer(s, out)
	out.value = int(o[0])
	out.total = int(o[1])
	var left = e.get("left")
	out.left = clampi(int(left), 0, out.total) if _is_int(left) else out.total
	return out

static func shop_sanitize(p, now: int, s = null) -> Dictionary:
	var out := {"cash": 0, "stars": 0, "at": now, "hi": now, "slots": [], "seed": int(now / 1000) & 0x7FFFFFFF, "day": utc_key(now), "dstars": 0, "pend": null, "sold": 0}
	out.slots.resize(SHOP_MAX_SLOTS)
	if not (p is Dictionary):
		return out
	var st = s if s is Dictionary else {"boutique": {"completed": 0}}
	var cap := shop_cap(st)
	if _is_int(p.get("cash")):
		out.cash = clampi(int(p.cash), 0, cap)
	if _is_int(p.get("stars")):
		out.stars = clampi(int(p.stars), 0, SHOP_STAR_DAILY * 3)
	if _is_int(p.get("seed")) and p.seed >= 0:
		out.seed = int(p.seed) & 0xFFFFFFFF
	if _is_int(p.get("sold")) and p.sold >= 0:
		out.sold = mini(int(p.sold), 10000000)
	for k in ["at", "hi"]:
		if _is_int(p.get(k)) and p[k] >= 0:
			out[k] = int(p[k])
	# hi = 已算过的最大时间点（只增不减）；at 只为旧存档兼容，等于 hi
	out.hi = maxi(out.hi, out.at) if _is_int(p.get("hi")) else out.at
	out.at = out.hi
	if p.get("day") is String and p.day == out.day and _is_int(p.get("dstars")):
		out.dstars = clampi(int(p.dstars), 0, SHOP_STAR_DAILY)
	if p.get("slots") is Array:
		for i in mini(p.slots.size(), SHOP_MAX_SLOTS):
			out.slots[i] = _shop_entry_clean(st, p.slots[i])
	var pd = p.get("pend")
	if pd is Dictionary and _is_int(pd.get("shoe")) and pd.shoe >= 0 and pd.shoe < POLISH_SHOES.size() and _is_int(pd.get("grade")) and pd.grade >= 1 and pd.grade <= 3 and _is_int(pd.get("coins")) and pd.coins >= 0:
		out.pend = {"shoe": int(pd.shoe), "grade": int(pd.grade), "coins": mini(int(pd.coins), 60), "person": clampi(int(pd.get("person", 0)) if _is_int(pd.get("person")) else 0, 0, 8)}
	return out

static func shop_state(s: Dictionary, now: int) -> Dictionary:
	var p = s.get("shop")
	if not (p is Dictionary) or not (p.get("slots") is Array) or p.slots.size() != SHOP_MAX_SLOTS:
		s.shop = shop_sanitize(p, now, s)
		p = s.shop
	if p.get("day") != utc_key(now):
		p.day = utc_key(now)
		p.dstars = 0
	return p

## 按经过的时间卖出陈列品。只认单调递增的累计时间：hi = 已经算过的最大时间点。
## 离线（mono < 0）：只算 now - hi（回拨 = 0，再往前走也只从 hi 算起），一次最多 SHOP_OFFLINE_MS；
## 在线（mono = 引擎单调时钟走过的毫秒）：算 max(mono, now - hi)，系统时钟被拨回也照常营业，hi 跟着往前走，不会重复。
static func shop_advance(s: Dictionary, now: int, mono := -1) -> Dictionary:
	var p := shop_state(s, now)
	var out := {"sold": 0, "coins": 0, "stars": 0, "items": []}
	var hi := int(p.hi)
	var gain := maxi(0, now - hi)
	if mono >= 0:
		gain = maxi(gain, mini(mono, 120000))   # 单次在线增量最多 2 分钟（后台挂起回来按离线算）
	var dt := mini(gain, SHOP_OFFLINE_MS)
	p.hi = maxi(hi + dt, now)
	p.at = p.hi
	var n := shop_slot_count(s)
	var cap := shop_cap(s)
	var guard := 0
	while dt > 0 and guard < 64:
		guard += 1
		# 下一件能卖的：倒计时最短、且收银台放得下它的金币
		var best := -1
		for i in n:
			var e = p.slots[i]
			if e != null and int(p.cash) + int(e.value) <= cap and (best < 0 or int(e.left) < int(p.slots[best].left)):
				best = i
		if best < 0:
			break
		var step := mini(dt, int(p.slots[best].left))
		for i in n:
			var e = p.slots[i]
			if e != null and int(p.cash) + int(e.value) <= cap:
				e.left = maxi(0, int(e.left) - step)
		dt -= step
		if int(p.slots[best].left) > 0:
			break
		var sold: Dictionary = p.slots[best]
		p.slots[best] = null
		p.cash = int(p.cash) + int(sold.value)
		p.sold = int(p.sold) + 1
		out.sold += 1
		out.coins += int(sold.value)
		out.items.append(sold)
		p.seed = (int(p.seed) * 1664525 + 1013904223) & 0xFFFFFFFF
		if float(p.seed) / 4294967296.0 < float(piece_val(s, 10)) and int(p.dstars) < SHOP_STAR_DAILY:
			p.dstars = int(p.dstars) + 1
			p.stars = int(p.stars) + 1
			out.stars += 1
	return out

## 领取收银台（金币 + 掉落的星星）
static func shop_collect(s: Dictionary, now: int) -> Dictionary:
	shop_advance(s, now)
	var p := shop_state(s, now)
	var c := int(p.cash)
	var st := int(p.stars)
	if c <= 0 and st <= 0:
		return {"ok": false, "reason": "empty"}
	s.coins = int(s.coins) + c
	s.stars = int(s.stars) + st
	p.cash = 0
	p.stars = 0
	return {"ok": true, "coins": c, "stars": st}

static func shop_free_slot(s: Dictionary, now: int) -> int:
	var p := shop_state(s, now)
	for i in shop_slot_count(s):
		if p.slots[i] == null:
			return i
	return -1

## 摆上鞋架。src = {"from": "pend"}（刚擦好的鞋）或 {"from": "cell", "index": i}（5 级以上合成品）
static func shop_place(s: Dictionary, slot: int, src: Dictionary, now: int) -> Dictionary:
	shop_advance(s, now)
	var p := shop_state(s, now)
	if slot < 0:
		slot = shop_free_slot(s, now)
	if slot < 0 or slot >= shop_slot_count(s) or p.slots[slot] != null:
		return {"ok": false, "reason": "slot"}
	var e = null
	if src.get("from") == "pend":
		if p.pend == null:
			return {"ok": false, "reason": "invalid"}
		e = {"k": "shoe", "shoe": int(p.pend.shoe), "grade": int(p.pend.grade)}
		p.pend = null
	elif src.get("from") == "cell":
		var i = src.get("index")
		if not valid_index(i):
			return {"ok": false, "reason": "invalid"}
		var c = s.atelier.cells[i]
		if not is_item(c) or int(c.tier) < SHOP_ITEM_MIN:
			return {"ok": false, "reason": "invalid"}
		e = {"k": "item", "chain": c.chain, "tier": int(c.tier)}
		s.atelier.cells[i] = null
	else:
		return {"ok": false, "reason": "invalid"}
	var o := shop_offer(s, e)
	e.value = int(o[0])
	e.total = int(o[1])
	e.left = int(o[1])
	p.slots[slot] = e
	return {"ok": true, "slot": slot, "entry": e}

## 擦好的鞋：选「收下谢礼」（立刻拿金币，不再能陈列）
static func shop_take_pend(s: Dictionary, now: int) -> Dictionary:
	var p := shop_state(s, now)
	if p.pend == null:
		return {"ok": false, "reason": "invalid"}
	var c := int(p.pend.coins)
	s.coins = int(s.coins) + c
	p.pend = null
	return {"ok": true, "coins": c}

## 工坊底栏「精品店」按钮的下一目标：{text, dot, kind}
static func boutique_goal(s: Dictionary, now: int) -> Dictionary:
	var p := shop_state(s, now)
	var task = boutique_task(s)
	if task != null and int(s.stars) >= int(task.cost):
		return {"text": "可翻新" + PIECES[task.id].short, "dot": true, "kind": "renovate"}
	var cap := shop_cap(s)
	if cap > 0 and (int(p.cash) >= maxi(1, cap / 3) or int(p.stars) > 0 or (int(p.cash) > 0 and shop_free_slot(s, now) < 0)):
		return {"text": "收银台 +%d" % int(p.cash), "dot": true, "kind": "cash"}
	var best := up_next(s)
	var can := -1
	for i in boutique_count(s):
		if up_affordable(s, i):
			can = i
			break
	if can >= 0:
		return {"text": "可升级" + PIECES[can].short, "dot": true, "kind": "upgrade"}
	if task != null:
		return {"text": "翻新还差%d★" % (int(task.cost) - int(s.stars)), "dot": false, "kind": "stars", "piece": int(task.id)}
	if int(p.cash) > 0:
		return {"text": "收银台 +%d" % int(p.cash), "dot": false, "kind": "cash"}
	if best >= 0:
		var sh := up_short(s, best)
		# 底栏按钮窄：只写缺的那一样（星星优先）；精品店里的家具卡会把两样都写清楚
		var lack := ""
		if int(sh.stars) > 0:
			lack = "%d★" % int(sh.stars)
		else:
			lack = "%d 金币" % int(sh.coins)
		return {"text": "升级差" + lack, "dot": false, "kind": "stars" if int(sh.stars) > 0 else "coins", "piece": best}
	return {"text": "精品店", "dot": false, "kind": "done"}

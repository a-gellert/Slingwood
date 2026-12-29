-- Бои, кубки, дорога, поход, дела, подарки за вход и лига.
local E, C, cards, arenas = require("src.data.economy_db"), require("src.data.campaign_db"), require("src.data.cards_db"), require("src.data.arenas_db").list
local P, clock, goods = require("src.meta.profile"), require("src.meta.clock"), require("src.meta.goods")
local R = require("src.sim.rng")
local M = {}

-- =================================================================== дела
local function choose(pool, n, seed)
	local q, out = {}, {}
	for i, t in ipairs(pool) do q[i] = t end
	R.new(seed):shuffle(q)
	for i = 1, n do out[i] = { id = q[i][1], need = q[i][2], n = 0 } end
	return out
end
--- Новый день или неделя: свежие дела.
function M.tasks()
	local t = P.data.tasks
	if t.day ~= clock.day() then t.day, t.daily, t.daily_all = clock.day(), choose(E.DAILY, 3, clock.day() * 31 + 7), false end
	if t.week ~= clock.week() then t.week, t.weekly, t.weekly_all = clock.week(), choose(E.WEEKLY, 3, clock.week() * 57 + 3), false end
	return t
end
function M.count(key, n)
	n = n or 1
	local c, t = P.data.count, M.tasks()
	c[key] = (c[key] or 0) + n
	for _, l in ipairs({ t.daily, t.weekly }) do for _, q in ipairs(l) do if q.id == key then q.n = math.min(q.need, q.n + n) end end end
end
goods.counter = M.count
--- kind: "daily" или "weekly", i: номер дела или "all".
function M.task_state(kind, i)
	local t = M.tasks()
	if i == "all" then
		if t[kind .. "_all"] then return "taken" end
		for _, q in ipairs(t[kind]) do if not q.taken then return "wait" end end
		return "ready"
	end
	local q = t[kind][i]
	return q.taken and "taken" or q.n >= q.need and "ready" or "wait"
end
function M.take_task(kind, i)
	if M.task_state(kind, i) ~= "ready" then return nil end
	local t = P.data.tasks
	if i == "all" then t[kind .. "_all"] = true return goods.give(kind == "daily" and E.DAILY_ALL or E.WEEKLY_ALL) end
	t[kind][i].taken = true
	return goods.give(kind == "daily" and E.DAILY_GIFT or E.WEEKLY_GIFT)
end
function M.tasks_ready()
	local n = 0
	for _, k in ipairs({ "daily", "weekly" }) do for _, i in ipairs({ 1, 2, 3, "all" }) do if M.task_state(k, i) == "ready" then n = n + 1 end end end
	return n
end

-- ======================================================== подарки за вход
--- Какой подарок ждёт сегодня (1..7) или nil.
function M.gift() local l = P.data.login if l.day ~= clock.day() then return l.n % #E.LOGIN + 1 end end
function M.take_gift()
	local i, l = M.gift(), P.data.login
	if not i then return nil end
	l.day, l.n = clock.day(), l.n + 1
	return goods.give(E.LOGIN[i])
end

-- ================================================================= дорога
function M.road_state(i) local q = E.ROAD[i] return P.data.road[tostring(q[1])] and "taken" or P.data.best >= q[1] and "ready" or "wait" end
function M.take_road(i)
	if M.road_state(i) ~= "ready" then return nil end
	P.data.road[tostring(E.ROAD[i][1])] = true
	return goods.give(E.ROAD[i][2])
end
function M.road_ready() local n = 0 for i = 1, #E.ROAD do if M.road_state(i) == "ready" then n = n + 1 end end return n end
--- Ближайшая незабранная ступень.
function M.road_next() for i = 1, #E.ROAD do if M.road_state(i) ~= "taken" then return i end end return #E.ROAD end

-- =================================================================== лига
--- Новая неделя: подъём, спуск или на месте. Возвращает итог прошлой недели, если он был.
function M.league()
	local l, w, res = P.data.league, clock.league(), nil
	if l.week ~= w then
		if l.week > 0 and l.points > 0 then
			local need, was = E.LEAGUE[l.rank], l.rank
			if l.points >= need then l.rank = math.min(#E.LEAGUE, l.rank + 1) elseif l.points < need * E.LEAGUE_STAY then l.rank = math.max(1, l.rank - 1) end
			res = { from = was, to = l.rank, points = l.points }
			l.top = math.max(l.top, l.rank)
		end
		l.week, l.points, l.steps = w, 0, {}
	end
	return l, res
end
function M.league_state(i)
	local l = M.league()
	return l.steps[tostring(i)] and "taken" or l.points >= math.ceil(E.LEAGUE[l.rank] * E.LEAGUE_STEPS[i][1]) and "ready" or "wait"
end
function M.take_league(i)
	if M.league_state(i) ~= "ready" then return nil end
	local l = P.data.league
	l.steps[tostring(i)] = true
	return goods.give(E.league_gift(i, l.rank))
end
function M.league_ready() local n = 0 for i = 1, #E.LEAGUE_STEPS do if M.league_state(i) == "ready" then n = n + 1 end end return n end

-- =============================================================== соперник
--- Соперник по кубкам и силе колоды. После двух поражений подряд попадается слабее.
function M.foe(seed)
	local d, r = P.data, R.new(seed)
	local arena, mercy = P.arena(), math.min(3, math.max(0, d.bad - 1))
	local want = 0.7 * P.average() + 0.3 * (1 + d.cups / 300)
	local lv = math.max(1, math.min(cards.MAX_LEVEL, want - 0.5 * mercy + r:range(-0.3, 0.3)))
	local skill = math.max(0.08, math.min(0.95, 0.1 + 0.8 * math.min(1, d.cups / 1700) - 0.12 * mercy + (d.streak >= 4 and 0.08 or 0)))
	local walk, rest, deck = {}, {}, {}
	for _, q in ipairs(cards.list) do if q.arena <= arena then table.insert((q.kind == "walk" or q.kind == "fly") and walk or rest, q.key) end end
	r:shuffle(walk) r:shuffle(rest)
	for i = 1, 4 do deck[i] = walk[i] or table.remove(rest) end
	for i = 5, 8 do deck[i] = rest[i - 4] end
	local tower = P.tower()
	return { arena = arena, skill = skill, deck = M.leveled(deck, lv, r), lv = math.floor(lv + 0.5), name = 1 + math.floor(r:range(0, 0.999) * 40), tower = math.max(1, math.min(12, math.floor(0.8 * tower + 0.2 * (1 + d.cups / 250) - 0.5 * mercy + 0.5))) }
end
--- Дробный уровень: часть карт на уровень выше.
function M.leveled(deck, lv, r)
	local out, base = {}, math.floor(lv)
	for i, k in ipairs(deck) do out[i] = { k, math.min(cards.MAX_LEVEL, base + (r:range(0, 1) < lv - base and 1 or 0)) } end
	return out
end
function M.my_deck() local q = {} for i, k in ipairs(P.data.deck) do q[i] = { k, P.data.lv[k] or 1 } end return q end

-- ============================================================= итоги боя
local function common(s)
	local d = P.data
	d.battles = d.battles + 1
	M.count("battle") M.count("floor", s.floors or 0) M.count("throw", s.throws or 0) M.count("damage", math.floor(s.damage or 0))
	if s.win then d.wins = d.wins + 1 M.count("win") end
end
--- Бой на кубки. s = { win, draw, floors, mine, throws, damage }. Возвращает, что изменилось.
function M.battle(s)
	local d = P.data
	local a0, out = P.arena(), { cups = 0, gold = 0 }
	common(s)
	local l = M.league()
	if s.win then
		d.streak, d.bad = d.streak + 1, 0
		out.cups = E.WIN + math.min(6, 2 * math.max(0, d.streak - 1))
		out.gold = E.WIN_GOLD + 4 * a0
		out.chest = goods.win_chest()
		if not out.chest then out.gold, out.full = out.gold + E.FULL_GOLD, true end
		out.points = 8 + a0 + (s.mine or 0)
	elseif not s.draw then
		d.streak, d.bad = 0, d.bad + 1
		local low = 0
		for _, q in ipairs(arenas) do if d.best >= q.cups then low = q.cups end end
		out.cups = -math.min(d.cups - math.min(d.cups, low), E.lose(d.cups)) -- ниже своей арены не падаем
		out.gold, out.points = 4, 2
	else out.gold, out.points = 6, 3 end
	l.points = l.points + out.points
	d.cups = d.cups + out.cups
	d.best = math.max(d.best, d.cups)
	d.gold = d.gold + out.gold
	local a1 = P.arena()
	if a1 > a0 then out.arena = a1 end
	return out
end
--- Реклама после поражения: кубки возвращаются.
function M.save_cups(out) if out.cups < 0 then P.data.cups, out.cups = P.data.cups - out.cups, 0 end end

function M.stage_open(i) return i == 1 or (P.data.stars[i - 1] or 0) > 0 end
function M.stage() for i = 1, #C.list do if not P.data.stars[i] or P.data.stars[i] == 0 then return i end end return #C.list end
--- Бой похода. Звёзды: победа, победа с двумя этажами, победа без потерь.
function M.campaign(i, s)
	local q, d, out = C.list[i], P.data, { cups = 0, gold = 0, rubies = 0, stars = 0 }
	common(s)
	if not s.win then out.gold = 3 d.gold = d.gold + 3 return out end
	local full = q.rule.mine or 3
	out.stars = (s.mine or 0) >= full and 3 or (s.mine or 0) >= full - 1 and 2 or 1
	local was = d.stars[i] or 0
	out.gold = was == 0 and q.gold or 8 + math.floor(i / 3)
	out.fresh = math.max(0, out.stars - was)
	out.rubies = out.fresh * q.rubies
	for k = 1, i - 1 do d.stars[k] = d.stars[k] or 0 end -- список без дыр: иначе json его не запишет
	d.stars[i] = math.max(was, out.stars)
	d.gold, d.rubies = d.gold + out.gold, d.rubies + out.rubies
	if was == 0 then M.count("stage") if q.card then out.gift = goods.give({ card = q.card, chest = 2 }) end end
	return out
end
return M

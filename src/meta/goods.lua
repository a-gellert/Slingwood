-- Карты, сундуки и выдача наград. Всё, что игрок получает, проходит через M.give.
local cards, E = require("src.data.cards_db"), require("src.data.economy_db")
local P, clock = require("src.meta.profile"), require("src.meta.clock")
local M = {}
M.counter = function() end -- сюда src/meta/progress.lua ставит счётчик дел
local function count(k, n) M.counter(k, n) end

-- ================================================================== карты
--- Копий есть, копий нужно, золота нужно; nil: уровень последний.
function M.need(key)
	local d, q = P.data, cards.by[key]
	local l = d.lv[key]
	if not l or l >= cards.MAX_LEVEL then return nil end
	return (d.n[key] or 0), E.COPIES[q.rar][l], math.floor(E.GOLD[l] * E.GOLD_K[q.rar] / 5 + 0.5) * 5
end
--- "ok", "cards", "gold", "max" или "none"; wild: сколько диких карт уйдёт на недостающие копии.
function M.can_upgrade(key)
	if not P.data.lv[key] then return "none", 0 end
	local have, need, gold = M.need(key)
	if not have then return "max", 0 end
	local wild = math.max(0, need - have)
	if wild > P.data.wild[cards.by[key].rar] then return "cards", 0 end
	return P.data.gold >= gold and "ok" or "gold", wild
end
function M.upgrade(key)
	local how, wild = M.can_upgrade(key)
	if how ~= "ok" then return false end
	local d, _, need, gold = P.data, M.need(key)
	local r, l = cards.by[key].rar, d.lv[key]
	d.gold, d.wild[r] = d.gold - gold, d.wild[r] - wild
	d.n[key] = d.n[key] + wild - need
	d.lv[key] = l + 1
	local before = P.tower()
	d.xp = d.xp + E.XP[l] * r
	count("upgrade")
	return true, P.tower() > before
end
--- Сколько карт можно улучшить прямо сейчас без диких карт.
function M.ready()
	local n = 0
	for k in pairs(P.data.lv) do local how, w = M.can_upgrade(k) if how == "ok" and w == 0 then n = n + 1 end end
	return n
end
function M.add_card(key, n)
	local d = P.data
	if not d.lv[key] then d.lv[key], d.n[key] = 1, 0 n = n - 1 if n <= 0 then return true end d.n[key] = n return true end
	if d.lv[key] >= cards.MAX_LEVEL then d.gold = d.gold + n * E.CARD_GOLD[cards.by[key].rar] else d.n[key] = d.n[key] + n end
	return false
end

-- ================================================================ сундуки
local function pool(rar, arena)
	local own, new = {}, {}
	for _, q in ipairs(cards.list) do if q.rar == rar and q.arena <= arena then table.insert(P.data.lv[q.key] and own or new, q.key) end end
	return own, new
end
--- Что лежит в сундуке: { gold, rubies, cards = { { ключ, сколько } } }. spec: строка из E.CHESTS или мешок.
function M.roll(spec, arena)
	local k = E.chest_k(arena)
	local n, rare, epic = math.floor(spec.n * k + 0.5), math.floor(spec.rare * k + 0.5), spec.epic
	if P.dice() < spec.luck then epic = epic + 1 end
	local out = { gold = math.floor(spec.gold * k * (0.85 + 0.3 * P.dice())), rubies = spec.rubies, cards = {} }
	local fresh = spec.fresh
	local function put(rar, total, kinds)
		if total <= 0 then return end
		local own, new = pool(rar, arena)
		local used = {}
		if #new > 0 and (fresh or P.dice() < (rar == 3 and 0.7 or 0.5) or #own == 0) then -- новая карта приходит одна-две штуки
			local key = P.pick(new)
			local m = #own == 0 and total or math.min(total, rar == 3 and 1 or 2)
			out.cards[#out.cards + 1] = { key, m }
			total, fresh = total - m, false
		end
		if #own == 0 then return end
		-- любимцам из колоды достаётся чаще
		local bag = {}
		for _, key in ipairs(own) do bag[#bag + 1] = key for _, z in ipairs(P.data.deck) do if z == key then bag[#bag + 1] = key end end end
		for i = 1, kinds do
			if total <= 0 then break end
			local key
			for _ = 1, 12 do key = P.pick(bag) if not used[key] then break end end
			local m = i == kinds and total or math.max(1, math.floor(total * (0.35 + 0.3 * P.dice())))
			if used[key] then used[key][2] = used[key][2] + m else used[key] = { key, m } out.cards[#out.cards + 1] = used[key] end
			total = total - m
		end
	end
	put(3, epic, 1)
	put(2, rare, spec.kinds > 3 and 2 or 1)
	put(1, n - rare - epic, math.max(1, spec.kinds - 1))
	table.sort(out.cards, function(a, b) local x, y = cards.by[a[1]], cards.by[b[1]] if x.rar ~= y.rar then return x.rar < y.rar end return x.id < y.id end)
	return out
end
function M.next_chest()
	local d = P.data
	return E.CYCLE[d.cycle % #E.CYCLE + 1]
end
--- После победы: вид сундука или nil, если места нет.
function M.win_chest()
	local d = P.data
	if #d.chests >= E.SLOTS then return nil end
	local k = M.next_chest()
	d.chests[#d.chests + 1] = { k = k, arena = P.arena(), quick = d.cycle < 2 or nil } -- первые два открываются сразу
	d.cycle = d.cycle + 1
	return k
end
--- "ready", "open" (идёт время), "wait" (можно начать), "busy" (идёт другой); сколько секунд осталось.
function M.chest_state(i)
	local c = P.data.chests[i]
	if not c then return "none", 0 end
	if c.quick then return "ready", 0 end
	if c.till then local left = c.till - clock.now() if left <= 0 then return "ready", 0 end return "open", left end
	for _, q in ipairs(P.data.chests) do if q.till and q.till > clock.now() then return "busy", E.CHESTS[c.k].time end end
	return "wait", E.CHESTS[c.k].time
end
function M.start_chest(i) local c = P.data.chests[i] if M.chest_state(i) == "wait" then c.till = clock.now() + E.CHESTS[c.k].time return true end end
function M.cut_chest(i, sec) local c = P.data.chests[i] if c and c.till then c.till = c.till - sec end end
--- Забрать содержимое: сундук уходит, награда уже начислена.
function M.open_chest(i, rubies)
	local st, left = M.chest_state(i)
	if st == "none" then return nil end
	if st ~= "ready" then
		local price = E.speed_price(left)
		if not rubies or P.data.rubies < price then return nil end
		P.data.rubies = P.data.rubies - price
	end
	local c = table.remove(P.data.chests, i)
	return M.give({ chest = c.k, arena = c.arena })
end
function M.sack_left() return math.max(0, P.data.sack_at - clock.now()) end
function M.take_sack()
	if M.sack_left() > 0 then return nil end
	P.data.sack_at = clock.now() + E.SACK_TIME
	local r = M.roll(E.SACK, P.arena())
	return M.give(r)
end
--- Просмотр рекламы сегодня ещё можно?
function M.ads_left()
	local a = P.data.ads
	if a.day ~= clock.day() then a.day, a.n = clock.day(), 0 end
	return E.ADS_A_DAY - a.n
end
function M.ad_seen() M.ads_left() P.data.ads.n = P.data.ads.n + 1 end

-- ================================================================ награды
--- Начисляет награду и возвращает, что показать: { gold, rubies, chest, wild, cards = { { ключ, сколько, новая } } }.
function M.give(g)
	local d = P.data
	local out = { gold = 0, rubies = 0, cards = {}, chest = g.chest, wild = g.wild }
	local function add(q)
		out.gold, out.rubies = out.gold + (q.gold or 0), out.rubies + (q.rubies or 0)
		for _, c in ipairs(q.cards or {}) do
			local from = { d.lv[c[1]], d.n[c[1]] or 0 }
			local new = M.add_card(c[1], c[2])
			out.cards[#out.cards + 1] = { c[1], c[2], new, from = from }
		end
	end
	add({ gold = g.gold, rubies = g.rubies, cards = g.cards })
	if g.card then add({ cards = { { g.card, 1 } } }) end
	if g.wild then d.wild[g.wild[1]] = d.wild[g.wild[1]] + g.wild[2] end
	if g.chest then add(M.roll(E.CHESTS[g.chest], g.arena or P.arena())) count("chest") end
	d.gold, d.rubies = d.gold + out.gold, d.rubies + out.rubies
	return out
end
return M

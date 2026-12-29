-- Лавка: карты дня, сундуки и золото за рубины, товары за деньги.
local cards, E = require("src.data.cards_db"), require("src.data.economy_db")
local P, clock, goods = require("src.meta.profile"), require("src.meta.clock"), require("src.meta.goods")
local R = require("src.sim.rng")
local M = {}

--- Карты дня: { ключ, сколько, цена, взято }.
function M.deals()
	local s = P.data.shop
	if s.day ~= clock.day() then
		s.day, s.got, s.free, s.list = clock.day(), {}, false, {}
		local r, arena = R.new(clock.day() * 77 + P.data.born % 9973), P.arena()
		for i, q in ipairs(E.DEALS) do
			local l = {}
			for _, c in ipairs(cards.list) do if c.rar == q[1] and c.arena <= math.max(2, arena) and (P.data.lv[c.key] or 0) < cards.MAX_LEVEL then l[#l + 1] = c.key end end
			r:shuffle(l)
			if l[1] then s.list[#s.list + 1] = { l[1], q[2], q[2] * E.CARD_GOLD[q[1]] } end
		end
	end
	return s
end
function M.buy_deal(i)
	local s = M.deals()
	local q = s.list[i]
	if not q or s.got[tostring(i)] or P.data.gold < q[3] then return nil end
	P.data.gold = P.data.gold - q[3]
	s.got[tostring(i)] = true
	return goods.give({ cards = { { q[1], q[2] } } })
end
--- Мешок карт за рекламу, раз в день.
function M.free_pack()
	local s = M.deals()
	if s.free then return nil end
	s.free = true
	return goods.give(goods.roll({ n = 8, gold = 0, rare = 2, epic = 0, luck = 0.1, kinds = 3 }, P.arena()))
end
function M.buy_chest(k)
	local price = E.CHEST_PRICE[k]
	if P.data.rubies < price then return nil end
	P.data.rubies = P.data.rubies - price
	return goods.give({ chest = k })
end
function M.buy_gold(i)
	local q = E.GOLD_PACKS[i]
	if P.data.rubies < q[2] then return nil end
	P.data.rubies = P.data.rubies - q[2]
	return goods.give({ gold = q[1] })
end
--- Купленное за деньги. nil: разовый товар уже выдан раньше.
function M.product(p)
	local d = P.data
	if p.once and d.bought[p.id] then return nil end
	d.bought[p.id] = true
	if p.noads then d.noads = true end
	return goods.give(p.give)
end
return M

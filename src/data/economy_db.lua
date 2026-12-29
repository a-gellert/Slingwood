-- Все числа прокачки в одном месте. Награда: { gold, rubies, chest = 1..4, wild = { редкость, сколько }, card = "ключ", cards = { { ключ, сколько } } }.
local M = {}

-- сколько копий нужно, чтобы поднять карту с уровня 1, 2, ... 9
M.COPIES = { { 2, 4, 8, 16, 30, 60, 110, 180, 300 }, { 2, 3, 5, 10, 18, 32, 55, 90, 140 }, { 1, 2, 3, 5, 8, 13, 20, 30, 45 } }
M.GOLD = { 15, 40, 100, 250, 550, 1100, 2200, 4000, 7000 }
M.GOLD_K = { 1, 1.4, 2 }
-- опыт башни за улучшения и сколько его нужно всего для уровней 2, 3, ... 12
M.XP = { 3, 5, 8, 14, 25, 45, 80, 140, 240 }
M.TOWER = { 8, 25, 60, 130, 260, 480, 850, 1400, 2200, 3400, 5200 }
function M.tower_hp(level) return 1.07 ^ (level - 1) end
M.CARD_GOLD = { 6, 25, 160 } -- цена карты в лавке и за лишнюю копию карты последнего уровня

-- ================================================================ сундуки
-- time: секунды, n: карт, rare и epic: сколько таких не меньше, luck: шанс ещё одной особой
M.CHESTS = {
	{ time = 180, n = 8, gold = 30, rare = 1, epic = 0, luck = 0.04, kinds = 2 },
	{ time = 1800, n = 18, gold = 90, rare = 3, epic = 0, luck = 0.18, kinds = 3 },
	{ time = 10800, n = 44, gold = 280, rare = 9, epic = 1, luck = 0.3, kinds = 4, fresh = true },
	{ time = 28800, n = 90, gold = 700, rare = 20, epic = 3, luck = 0.5, kinds = 5, fresh = true },
}
M.SACK = { n = 5, gold = 20, rare = 0, epic = 0, luck = 0.03, kinds = 2, rubies = 2 } -- мешок: раз в четыре часа даром
M.SACK_TIME, M.SLOTS = 14400, 4
M.CYCLE = { 1, 2, 1, 1, 2, 1, 3, 1, 2, 1, 1, 2, 1, 1, 2, 3, 1, 2, 1, 4 }
function M.chest_k(arena) return 1 + 0.22 * (arena - 1) end
function M.speed_price(left) return math.max(1, math.ceil(left / 480)) end
M.AD_CUT, M.ADS_A_DAY = 3600, 10
M.FULL_GOLD = 20 -- места под сундук нет

-- ================================================================ бои
M.WIN, M.WIN_GOLD = 30, 12
function M.lose(cups) return cups < 100 and 0 or cups < 300 and 8 or cups < 900 and 15 or cups < 1600 and 21 or 26 end
M.ROAD = {
	{ 30, { chest = 1 } }, { 60, { gold = 60 } }, { 100, { rubies = 10 } }, { 150, { wild = { 1, 10 } } }, { 200, { card = "pad" } }, { 260, { gold = 120 } }, { 320, { rubies = 15 } }, { 400, { chest = 2 } },
	{ 500, { card = "boomerang" } }, { 600, { gold = 200 } }, { 700, { wild = { 2, 8 } } }, { 800, { rubies = 20 } }, { 900, { card = "flyer" } }, { 1000, { chest = 3 } }, { 1150, { gold = 400 } }, { 1300, { wild = { 3, 3 } } },
	{ 1400, { card = "ram" } }, { 1550, { rubies = 30 } }, { 1700, { chest = 3 } }, { 1850, { gold = 700 } }, { 2000, { card = "magnet" } }, { 2200, { wild = { 2, 20 } } }, { 2400, { rubies = 50 } }, { 2600, { chest = 4 } },
	{ 2800, { wild = { 3, 6 } } }, { 3000, { gold = 2000, rubies = 100 } },
}

-- ================================================================ дела
M.DAILY = { { "win", 3 }, { "battle", 5 }, { "floor", 8 }, { "throw", 60 }, { "damage", 12000 }, { "chest", 2 }, { "stage", 1 }, { "upgrade", 1 } }
M.WEEKLY = { { "win", 20 }, { "floor", 60 }, { "damage", 90000 }, { "chest", 12 }, { "upgrade", 8 }, { "stage", 5 } }
M.DAILY_GIFT, M.DAILY_ALL = { gold = 30, rubies = 2 }, { chest = 2 }
M.WEEKLY_GIFT, M.WEEKLY_ALL = { gold = 150, rubies = 10 }, { chest = 3 }
M.LOGIN = { { gold = 60 }, { chest = 1 }, { rubies = 10 }, { wild = { 1, 10 } }, { chest = 2 }, { rubies = 15 }, { chest = 3 } }

-- ================================================================ лига
M.LEAGUE = { 60, 100, 150, 210, 280, 360 } -- очков за неделю, чтобы подняться
M.LEAGUE_STAY = 0.3
M.LEAGUE_STEPS = { { 0.2, { gold = 40 } }, { 0.4, { rubies = 3 } }, { 0.6, { gold = 80 } }, { 0.8, { chest = 2 } }, { 1, { rubies = 8 } } }
function M.league_gift(step, rank) -- чем выше ранг, тем больше
	local g = M.LEAGUE_STEPS[step][2]
	return { gold = g.gold and g.gold * rank, rubies = g.rubies and g.rubies + 2 * (rank - 1), chest = g.chest and (rank >= 4 and 3 or 2) }
end

-- ================================================================ лавка
M.DEALS = { { 1, 10 }, { 2, 4 }, { 3, 1 } } -- карты дня: редкость, сколько
M.CHEST_PRICE = { [2] = 25, [3] = 90, [4] = 220 }
M.GOLD_PACKS = { { 300, 30 }, { 1500, 120 } }
M.IAP = {
	{ id = "starter", once = true, give = { gold = 500, rubies = 150, chest = 3 }, icon = "i_gift" },
	{ id = "noads", once = true, noads = true, give = { rubies = 100 }, icon = "i_check" },
	{ id = "rubies_s", give = { rubies = 80 }, icon = "i_ruby" },
	{ id = "rubies_m", give = { rubies = 300 }, icon = "i_ruby" },
	{ id = "rubies_l", give = { rubies = 1000 }, icon = "i_ruby" },
}
M.iap_by = {}
for _, p in ipairs(M.IAP) do M.iap_by[p.id] = p end
return M

-- Прокачка без движка: правила наград, сохранение и месяц игры трёх разных игроков.
--   luajit tools/test_meta.lua            проверки и месяц по модели побед
--   luajit tools/test_meta.lua fights 60  настоящие бои: доля побед по мере роста кубков и в походе
package.path = "./?.lua;" .. package.path
local P, G, Q, S = require("src.meta.profile"), require("src.meta.goods"), require("src.meta.progress"), require("src.meta.shop")
local E, C, cards, clock = require("src.data.economy_db"), require("src.data.campaign_db"), require("src.data.cards_db"), require("src.meta.clock")
local arenas, battle, ai = require("src.data.arenas_db").list, require("src.sim.battle"), require("src.sim.ai")
local bad, n = 0, 0
local function ok(c, s) n = n + 1 if not c then bad = bad + 1 print("FAIL " .. s) end end
local NOW = 1798700000
clock.source = function() return NOW end
local function fresh(seed) P.data = P.defaults() P.data.seed, P.data.born = seed or 777, seed or 777 end

local function fight(i, me, foe, rule, arena, hp)
	local b = battle.new({ seed = i, arena = arena, decks = { me, foe.deck }, hp = hp, rule = rule })
	local p, q = ai.new(b, 1, ME or 0.7, i * 17 + 5), ai.new(b, 2, foe.skill, i * 31 + 9)
	local full, thrown = b.sides[2].discs, 0
	while not b.over do p:step(battle.DT) q:step(battle.DT) b:step() b.ev = {} end
	return { win = b.winner == 1, draw = b.winner == 0, floors = full - b.sides[2].discs, mine = b.sides[1].discs, throws = b.sides[1].thrown, damage = b.sides[1].dealt }
end

--- Игрок забирает всё, что готово, и улучшает карты из колоды.
local function collect(rub)
	for i = 1, #E.ROAD do Q.take_road(i) end
	Q.take_gift()
	for _, k in ipairs({ "daily", "weekly" }) do for _, i in ipairs({ 1, 2, 3, "all" }) do Q.take_task(k, i) end end
	for i = 1, #E.LEAGUE_STEPS do Q.take_league(i) end
	G.take_sack()
	for i = #P.data.chests, 1, -1 do if G.chest_state(i) == "ready" then G.open_chest(i) end end
	for i = 1, #P.data.chests do G.start_chest(i) end
	if rub then for i = 1, 3 do S.buy_deal(i) end end
	-- сильнейшие карты в колоду, пять бойцов не меньше четырёх
	local own = {}
	for k, l in pairs(P.data.lv) do own[#own + 1] = { k, l + (cards.by[k].rar - 1) * 0.6 + (cards.by[k].kind == "walk" and 0.4 or 0) } end
	table.sort(own, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
	for i = 1, 8 do P.data.deck[i] = own[i][1] end
	for _ = 1, 30 do
		local best
		for _, k in ipairs(P.data.deck) do if G.can_upgrade(k) == "ok" and (not best or P.data.lv[k] < P.data.lv[best]) then best = k end end
		if not best then for k in pairs(P.data.lv) do local h, w = G.can_upgrade(k) if h == "ok" and w == 0 and P.data.gold > 600 then best = k break end end end
		if not best then break end
		G.upgrade(best)
	end
end

if arg[1] == "fights" then
	local N = tonumber(arg[2]) or 60
	ME = tonumber(arg[3]) or 0.7
	fresh(tonumber(arg[4]) or 1)
	local line, won, stage_try = {}, 0, 0
	for i = 1, N do
		NOW = NOW + 86400 / 14
		local f = Q.foe(i * 7919 + P.data.born)
		local th = P.tower()
		local r = fight(i * 131 + P.data.born, Q.my_deck(), f, nil, f.arena, { E.tower_hp(th), E.tower_hp(f.tower) })
		won = won + (r.win and 1 or 0)
		Q.battle(r)
		-- раз в три боя пробует поход
		if i % 3 == 0 and Q.stage_open(Q.stage()) and (P.data.stars[Q.stage()] or 0) == 0 then
			local st = C.list[Q.stage()]
			local lv = math.max(1, st.lv)
			local rr = fight(i * 977, Q.my_deck(), { deck = Q.leveled(st.deck, lv, require("src.sim.rng").new(i)), skill = st.skill }, st.rule, st.arena, { E.tower_hp(th), E.tower_hp(math.floor(lv + 0.5)) })
			Q.campaign(st.n, rr)
			stage_try = stage_try + 1
		end
		collect(true)
		if i % 15 == 0 then line[#line + 1] = string.format("%d боёв: побед %d%%, кубки %d, карты %.1f, башня %d, поход %d", i, won / 15 * 100, P.data.cups, P.average(), (P.tower()), Q.stage()) won = 0 end
	end
	print("ум игрока " .. ME .. "\n" .. table.concat(line, "\n") .. "\nпопыток похода " .. stage_try)
	os.exit(0)
end

-- luajit tools/test_meta.lua stages 1 10 12 : бои похода с 1 по 10, по 12 раз, у игрока карты уровня боя
if arg[1] == "stages" then
	local R = require("src.sim.rng")
	fresh()
	for i = tonumber(arg[2]), tonumber(arg[3]) do
		local st, won, stars = C.list[i], 0, 0
		local N = tonumber(arg[4]) or 12
		for j = 1, N do
			local r, all, deck = R.new(i * 100 + j), {}, {}
			for _, q in ipairs(cards.list) do if q.arena <= st.arena then all[#all + 1] = q.key end end
			r:shuffle(all)
			for k = 1, 8 do deck[k] = all[k] end
			local lv = math.min(10, st.lv + 0.3)
			local x = fight(i * 1000 + j, Q.leveled(deck, lv, r), { deck = Q.leveled(st.deck, st.lv, r), skill = st.skill }, st.rule, st.arena, { E.tower_hp(math.floor(lv * 1.2 + 0.5)), E.tower_hp(math.floor(st.lv + 0.5)) })
			if x.win then won, stars = won + 1, stars + (x.mine >= (st.rule.mine or 3) and 3 or x.mine >= (st.rule.mine or 3) - 1 and 2 or 1) end
		end
		print(string.format("%2d %3.0f%% звёзд %.1f %s", i, won / N * 100, won > 0 and stars / won or 0, st.rule.boss and "главарь" or ""))
	end
	os.exit(0)
end

-- ============================================================== проверки
fresh()
ok(#P.data.deck == 8, "в начале колода из восьми карт")
ok(G.can_upgrade("brute") == "cards", "без копий улучшить нельзя")
P.data.n.brute, P.data.gold = 2, 100
local up = G.upgrade("brute")
ok(up and P.data.lv.brute == 2 and P.data.n.brute == 0 and P.data.gold == 85 and P.data.xp == 3, "улучшение тратит копии и золото, даёт опыт")
P.data.n.brute, P.data.wild[1] = 1, 5
ok(G.upgrade("brute") and P.data.wild[1] == 2, "дикие карты добирают недостающее")
P.data.gold = 0 P.data.n.brute = 100
ok(G.can_upgrade("brute") == "gold" and not G.upgrade("brute"), "без золота улучшить нельзя")
fresh()
local r = Q.battle({ win = true, mine = 3, floors = 3, throws = 20, damage = 3000 })
ok(r.cups == 30 and P.data.cups == 30 and r.chest == 1 and #P.data.chests == 1, "победа даёт кубки и сундук")
ok(G.chest_state(1) == "ready", "первый сундук открывается сразу")
local got = G.open_chest(1)
ok(got and got.gold > 0 and #got.cards >= 2 and #P.data.chests == 0, "в сундуке золото и карты")
Q.battle({ win = true, mine = 1 }) Q.battle({ win = true, mine = 1 }) Q.battle({ win = true, mine = 1 }) Q.battle({ win = true, mine = 1 })
r = Q.battle({ win = true, mine = 1 })
ok(#P.data.chests == 4 and r.full and not r.chest, "пятому сундуку нет места, вместо него золото")
ok(G.start_chest(2) and G.chest_state(2) == "open" and G.chest_state(3) == "busy", "открывается один сундук")
ok(not G.open_chest(2), "раньше времени даром не открыть")
P.data.rubies = 100
ok(G.open_chest(2, true) and P.data.rubies < 100, "за рубины открывается сразу")
P.data.cups, P.data.best = 205, 230
r = Q.battle({ win = false })
ok(P.data.cups == 200, "ниже своей арены кубки не падают")
Q.save_cups(r) ok(P.data.cups == 205, "реклама возвращает кубки")
for i = 1, #E.ROAD do ok(i == 1 or E.ROAD[i][1] > E.ROAD[i - 1][1], "дорога по возрастанию") if E.ROAD[i][2].card then ok(cards.by[E.ROAD[i][2].card], "карта дороги есть") end end
ok(Q.road_ready() > 0 and Q.take_road(1) and Q.road_state(1) == "taken" and not Q.take_road(1), "ступень дороги берётся один раз")
ok(Q.gift() == 1 and Q.take_gift() and not Q.gift() and not Q.take_gift(), "подарок за вход один в день")
NOW = NOW + 86400 ok(Q.gift() == 2, "завтра следующий подарок")
local t = Q.tasks() ok(#t.daily == 3 and #t.weekly == 3, "дела на день и неделю")
for _, q in ipairs(t.daily) do Q.count(q.id, 1e6) end
ok(Q.task_state("daily", 1) == "ready" and Q.task_state("daily", "all") == "wait", "дело готово")
for i = 1, 3 do Q.take_task("daily", i) end ok(Q.take_task("daily", "all") and not Q.take_task("daily", "all"), "общая награда один раз")
P.data.league.points = 500 Q.league() NOW = NOW + 7 * 86400
local l, res = Q.league() ok(res and l.rank == 2 and l.points == 0, "за неделю поднялся в лиге")
r = Q.campaign(1, { win = true, mine = 2 }) ok(r.stars == 2 and P.data.stars[1] == 2 and Q.stage_open(2) and not Q.stage_open(3), "поход открывается по порядку")
r = Q.campaign(1, { win = true, mine = 3 }) ok(r.fresh == 1 and r.gold < C.list[1].gold, "за повтор платят меньше, новая звезда засчитана")
r = Q.campaign(5, { win = true, mine = 3 }) ok(P.data.lv.splitter and r.gift, "главарь отдаёт карту")
for _, q in ipairs(C.list) do ok(#q.deck == 8, "в колоде похода восемь карт: " .. q.n) for _, k in ipairs(q.deck) do ok(cards.by[k], "карта " .. k) end end
P.data.rubies, P.data.gold = 1000, 9999
ok(S.buy_chest(3) and P.data.rubies == 910, "сундук за рубины") ok(#S.deals().list == 3 and S.buy_deal(1) and not S.buy_deal(1), "карта дня берётся один раз")
ok(S.product(E.iap_by.noads) and P.data.noads and not S.product(E.iap_by.noads), "разовый товар выдаётся один раз")
-- сохранение: туда и обратно, мусор не проходит
local copy = P.sane(P.data) ok(copy and copy.rubies == P.data.rubies and #copy.deck == 8, "сохранение читается")
ok(P.sane({ version = 1, gold = "много", deck = { "нет такой", "ball", "ball" }, lv = { ball = 99, x = 3 } }).lv.ball == 10, "сломанное сохранение чинится")
ok(P.sane({ version = 99 }) == nil, "чужая версия не читается")

-- ============================================================ месяц игры
local R = require("src.sim.rng")
for _, who in ipairs({ { "заходит на 5 боёв", 5, 0.52 }, { "играет 15 боёв", 15, 0.54 }, { "живёт в игре, 40 боёв", 40, 0.56 } }) do
	fresh(4242) NOW = 1798700000
	local rng, row = R.new(99), {}
	for day = 1, 30 do
		local left = who[2]
		for part = 1, 3 do -- три захода в день
			collect(true)
			for i = 1, math.ceil(who[2] / 3) do
				if left > 0 then
					left = left - 1
					local win = rng:chance(P.data.battles < 10 and 0.8 or who[3])
					Q.battle({ win = win, mine = 2, floors = win and 3 or 1, throws = 28, damage = win and 3000 or 1800 })
					if Q.stage_open(Q.stage()) and i == 1 and P.average() + 0.6 > C.list[Q.stage()].lv then Q.campaign(Q.stage(), { win = rng:chance(0.6), mine = 2, floors = 3, throws = 20, damage = 3000 }) end
				end
			end
			collect(true)
			NOW = NOW + 86400 / 3
		end
		if day == 1 or day == 3 or day == 7 or day == 14 or day == 30 then
			local own = 0 for _ in pairs(P.data.lv) do own = own + 1 end
			row[#row + 1] = string.format("  день %2d: кубки %4d, карт %2d, средний уровень %.1f, башня %2d, поход %2d, золото %5d, рубины %4d", day, P.data.cups, own, P.average(), (P.tower()), Q.stage(), P.data.gold, P.data.rubies)
		end
	end
	print(who[1] .. "\n" .. table.concat(row, "\n"))
	local own = 0 for _ in pairs(P.data.lv) do own = own + 1 end
	ok(own >= (who[2] >= 15 and 22 or 18), who[1] .. ": за месяц карт " .. own)
	ok(P.data.gold < 40000, who[1] .. ": золото не копится без дела")
end
print(string.format("%d проверок, ошибок %d", n, bad))
os.exit(bad == 0 and 0 or 1)

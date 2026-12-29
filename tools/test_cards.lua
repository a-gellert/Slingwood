-- Каждая карта делает то, что обещает её описание:  luajit tools/test_cards.lua
package.path = "./?.lua;" .. package.path
local battle, cards, arenas = require("src.sim.battle"), require("src.data.cards_db"), require("src.data.arenas_db")
local bad, n = 0, 0
local function ok(c, s) n = n + 1 if not c then bad = bad + 1 print("FAIL " .. s) end end
local D = {}
for i, k in ipairs(cards.START) do D[i] = { k, 1 } end
local function field(a)
	local b = battle.new({ seed = 5, arena = a or 1, decks = { D, D }, sandbox = true })
	b.next_event, b.sides[1].wind = 1e9, 10
	return b
end
local function put(b, key, side, x, y, vx) local d = cards.by[key] local u = b:add(d, side, 1, x, y or d.r, vx or 0, 0) u.age = 1 return u end
local function go(b, sec, fn) for _ = 1, math.floor(sec * 60) do b:step() if fn and fn() then return true end end end
local b, u, e

b = field() b.sides[1].queue[1] = { "brute", 1 } b:launch(1, 1, 0.5, 1)
ok(#b.units == 1 and b.units[1].key == "brute", "бросок создаёт бойца")
ok(b.sides[1].queue[8][1] == "brute", "брошенная карта уходит в конец колоды")
b = battle.new({ seed = 5, decks = { D, D } }) b.sides[1].wind = 0
ok(not b:launch(1, 1, 0.5, 1), "без энергии бросить нельзя")

for _, d in ipairs(cards.list) do
	if d.kind == "walk" or d.kind == "fly" then
		b = field() put(b, d.key, 1, 700)
		go(b, 28)
		ok(b.sides[2].hp < 1000 or b.sides[2].discs < 3, d.name .. " доходит до башни и бьёт её")
		ok(b.sides[1].hp == 1000, d.name .. " не трогает свою башню")
	end
	-- брошенное вперёд долетает хотя бы до середины
	if d.key ~= "ram" and d.key ~= "bank" then
		b = field() b.sides[1].queue[1] = { d.key, 1 } b:launch(1, 1, 0.6, 1)
		local far = 0
		go(b, 2.5, function() for _, q in ipairs(b.units) do far = math.max(far, q.x) end end)
		ok(far > 960, d.name .. ": бросок достаёт до середины, вышло " .. math.floor(far))
	end
end

b = field() u = put(b, "brute", 1, 900) e = put(b, "shooter", 2, 1010) local x = e.x go(b, 1.2) ok(e.x > x + 100 or e.dead, "Громила отбрасывает")
b = field() e = put(b, "shooter", 2, 1100) u = put(b, "ball", 1, 800, nil, 900) go(b, 0.6) ok(e.hp < e.full - 60, "Шар на скорости бьёт больно")
b = field() e = put(b, "shooter", 2, 860) u = put(b, "ball", 1, 800, nil, 60) go(b, 0.3) ok(e.hp > e.full - 30, "медленный Шар почти не вредит")
b = field() b.sides[1].queue[1] = { "scatter", 1 } b:launch(1, 1, 0.3, 1) ok(#b.units == 7, "Дробь: семь осколков")
b = field() b.sides[1].queue[1] = { "swarm", 1 } b:launch(1, 1, 0.3, 1) ok(#b.units == 4, "Рой: четверо")
b = field() u = put(b, "wall", 1, 960) e = put(b, "swarm", 2, 1200) go(b, 3) ok(e.x > 960, "Стена держит")
b = field() put(b, "ram", 1, 800) e = put(b, "brute", 2, 1000) go(b, 2) ok(e.x > 1030 or e.dead, "Таран толкает") go(b, 8) ok(b.sides[2].hp < 1000, "Таран доезжает до башни")
b = field() put(b, "trap", 1, 900) e = put(b, "brute", 2, 1090) x = 0 go(b, 3, function() x = math.max(x, e.x) end) ok(x > 1250, "Капкан отшвыривает, вышло " .. math.floor(x))
local function walk(glue) b = field() if glue then put(b, "glue", 1, 900) end e = put(b, "brute", 2, 1010) go(b, 2.4) return 1010 - e.x end
ok(walk(true) < walk(false) * 0.6, "Клей замедляет")
b = field() e = put(b, "guard", 2, 1200) b.sides[1].queue[1] = { "boomerang", 1 } x = 0 b:launch(1, 1, -0.36, 1) go(b, 3, function() for _, q in ipairs(b.ev) do if q.id == "dmg" then x = x + 1 end end b.ev = {} end) ok(x >= 2, "Бумеранг бьёт дважды, вышло " .. x)
b = field() put(b, "pad", 1, 900) e = put(b, "brute", 2, 1040) x = 0 go(b, 2, function() x = math.max(x, e.x) end) ok(x > 1150, "Батут отбрасывает, вышло " .. math.floor(x))
b = battle.new({ seed = 5, decks = { D, D } }) b.next_event = 1e9 put(b, "bank", 1, 500) local w0 = b.sides[1].wind go(b, 5.2) local w1 = b.sides[1].wind ok(w1 - w0 > 5.2 / 2.1 + 0.8, "Копилка даёт энергию")
local function shove(k) b = field() e = put(b, k, 2, 1000) b:push(e, 900, 300) go(b, 0.7) return e.x - 1000 end
ok(shove("guard") < 60 and shove("shooter") > 250, "Скалу не сдвинуть, Стрелка легко")
b = field() e = put(b, "splitter", 1, 900) b:kill(e) go(b, 0.1) ok(#b.units == 1 and b.units[1].size == 1, "Делёнок делится") b:kill(b.units[1]) go(b, 0.1) ok(#b.units == 1 and b.units[1].size == 2, "и ещё раз") b:kill(b.units[1]) go(b, 0.1) ok(#b.units == 0, "а потом всё")
b = field() e = put(b, "brute", 2, 1100) b:blast(1000, 40, 170, 200, 1000, 1) go(b, 0.6) ok(e.x > 1200 and e.hp < e.full, "взрыв ранит и отбрасывает")
b = field() put(b, "magnet", 1, 900) e = put(b, "shooter", 2, 1240) e.cd = 99 x = e.x go(b, 1.6) ok(e.x < x - 130, "Магнит тянет, вышло " .. math.floor(x - e.x))
b = field() put(b, "blower", 1, 700) e = put(b, "swarm", 2, 1000) go(b, 2.5) ok(e.x > 1000, "Ветродуй не пускает, вышло " .. math.floor(e.x))
b = field() e = put(b, "brute", 2, 1000) b:blast(1000, 40, 210, 90, 0, 1, 3) x = e.x go(b, 2.5) ok(math.abs(e.x - x) < 5, "Мороз держит")
-- бомба ничья: бьёт ту башню, что ближе
for s, at in ipairs({ 420, 1500 }) do b = field() put(b, "bomb", 1, at) go(b, 10) ok(b.sides[s].hp < 1000 and b.sides[3 - s].hp == 1000, "Бомба бьёт ближнюю башню " .. s) end
b = field() put(b, "bomb", 1, 960) go(b, 10) ok(b.sides[1].hp == 1000 and b.sides[2].hp == 1000, "Бомба посередине не достаёт никого")
b = field() u = put(b, "bomb", 2, 1000) put(b, "brute", 1, 900) go(b, 3) ok(u.x > 1150, "бомбу можно оттолкнуть, вышло " .. math.floor(u.x))
-- события арен
b = field(1) e = put(b, "brute", 2, 1300) u = put(b, "brute", 1, 700) b.next_event = 0.01 local moved = 0 go(b, 2.6, function() if e.stun > 0 or u.stun > 0 then moved = 1 end end) ok(moved == 1, "волна сметает")
b = field(2) b.next_event = 0.01 go(b, 0.5) ok(b.units[1] and b.units[1].big, "большая бомба падает")
b = field(2) u = put(b, "ball", 1, 960, 500) x = 0 go(b, 2, function() if b.t > 0.9 then x = math.max(x, u.y) end end) ok(x > 150, "желе пружинит")
b = field(4) e = put(b, "brute", 1, 900) b.next_event = 0.01 go(b, 1.5) ok(e.y > 90, "пузыри поднимают")
b = field(6) b.next_event = 0.01 go(b, 0.1) ok(b.g < 0.5, "притяжение слабеет")
-- правила матча
b = field() b:hit_tower(2, 5000) ok(b.sides[2].discs == 2 and b.sides[2].hp == 1000, "лишний урон не переходит на следующий этаж")
b:hit_tower(2, 1000) b:hit_tower(2, 1000) ok(b.over and b.winner == 1, "три этажа: победа")
b = battle.new({ seed = 5, decks = { D, D } }) b.next_event = 1e9 b.left = 0.01 b:step() ok(b.extra and not b.over, "поровну: дополнительное время") b:hit_tower(1, 1000) ok(b.winner == 2 and b.why == "extra", "в нём решает первый этаж")
b = battle.new({ seed = 5, decks = { D, D } }) b:hit_tower(1, 1000) b.left = 0.01 b:step() ok(b.winner == 2 and b.why == "time", "время вышло: больше этажей")
print(n .. " проверок, ошибок " .. bad)
os.exit(bad == 0 and 0 or 1)

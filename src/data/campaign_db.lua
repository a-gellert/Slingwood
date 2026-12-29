-- Поход: 30 боёв, по пять на арену, каждый пятый с главарём. lv: уровень карт и башни врага (дробный: часть карт выше), skill: ум.
-- rule: mana во сколько раз быстрее копится мана у обоих, events во сколько раз чаще случается беда арены, foe / mine этажей у башен,
-- start бойцы, которые уже на поле { ключ, x }, boss главарь, time секунды боя.
local M = { list = {
	{ arena = 1, skill = 0.12, deck = "swarm ball wall swarm glider wall ball swarm" },
	{ arena = 1, skill = 0.14, deck = "brute ball scatter wall glider brute swarm wall" },
	{ arena = 1, skill = 0.25, deck = "swarm swarm swarm glider glider scatter shooter wall", rule = { mana = 2 } },
	{ arena = 1, skill = 0.3, deck = "shooter wall shooter bomb glue brute wall ball", rule = { start = { { "wall", 1300 }, { "shooter", 1440 } } } },
	{ arena = 1, skill = 0.12, deck = "jumper swarm ball scatter jumper glider swarm glue", rule = { boss = "brute" }, card = "splitter" },
	{ arena = 2, skill = 0.35, deck = "jumper pad jumper swarm glider ball pad bomb" },
	{ arena = 2, skill = 0.4, deck = "spinner ball spinner ball jumper pad scatter wall", rule = { events = 2 } },
	{ arena = 2, skill = 0.42, deck = "splitter glue shooter wall scatter swarm bomb pad" },
	{ arena = 2, skill = 0.45, deck = "brute jumper glider ball spinner swarm scatter bomb", rule = { foe = 2, mine = 2, time = 75 } },
	{ arena = 2, skill = 0.24, deck = "splitter pad glue swarm scatter shooter ball jumper", rule = { boss = "splitter" }, card = "freezer" },
	{ arena = 3, skill = 0.44, deck = "ball spinner ball boomerang wall brute glider swarm" },
	{ arena = 3, skill = 0.46, deck = "freezer brute trap boomerang shooter wall swarm glider" },
	{ arena = 3, skill = 0.54, deck = "trap trap wall shooter shooter glue bomb boomerang", rule = { start = { { "trap", 1180 }, { "shooter", 1440 } } } },
	{ arena = 3, skill = 0.56, deck = "freezer splitter spinner boomerang jumper scatter swarm glider", rule = { mana = 2 } },
	{ arena = 3, skill = 0.36, deck = "freezer trap boomerang wall ball swarm shooter glue", rule = { boss = "jumper" }, card = "bank" },
	{ arena = 4, skill = 0.36, deck = "flyer flyer glider swarm scatter shooter pad bank" },
	{ arena = 4, skill = 0.62, deck = "blower ball ball spinner boomerang pad shooter bomb", rule = { events = 2 } },
	{ arena = 4, skill = 0.44, deck = "bank swarm freezer wall glue trap flyer swarm" },
	{ arena = 4, skill = 0.66, deck = "flyer boomerang jumper spinner scatter glider bank blower", rule = { foe = 2, mine = 2, time = 75 } },
	{ arena = 4, skill = 0.34, deck = "glue pad jumper swarm bank blower scatter shooter", rule = { boss = "flyer" }, card = "guard" },
	{ arena = 5, skill = 0.7, deck = "ram wall brute glider boomerang trap ball swarm" },
	{ arena = 5, skill = 0.72, deck = "rocket scatter rocket glider boomerang freezer wall bank" },
	{ arena = 5, skill = 0.3, deck = "guard shooter glue blower ball rocket swarm wall", rule = { start = { { "trap", 1240 } } } },
	{ arena = 5, skill = 0.76, deck = "ram ram ball spinner brute bomb rocket jumper", rule = { mana = 2 } },
	{ arena = 5, skill = 0.36, deck = "bank rocket shooter wall glue swarm boomerang ball", rule = { boss = "ram", tough = 1.1 }, card = "rocket" },
	{ arena = 6, skill = 0.8, deck = "magnet rocket scatter splitter glue brute swarm bank" },
	{ arena = 6, skill = 0.84, deck = "giant shooter blower guard bank glue boomerang pad" },
	{ arena = 6, skill = 0.76, deck = "flyer guard rocket freezer splitter swarm bank glider", rule = { events = 2 } },
	{ arena = 6, skill = 0.92, deck = "ram giant brute guard bank shooter rocket trap", rule = { foe = 2, mine = 2, time = 75 } },
	{ arena = 6, skill = 0.42, deck = "magnet rocket shooter splitter swarm blower bank freezer", rule = { boss = "giant", tough = 1.35 }, card = "giant" },
} }
for i, q in ipairs(M.list) do
	q.n, q.lv = i, 1 + (i - 1) * 0.2
	local d = {}
	for k in q.deck:gmatch("%S+") do d[#d + 1] = k end
	q.deck, q.rule = d, q.rule or {}
	q.gold = 20 + 10 * i -- за первую победу
	q.rubies = 2 -- за каждую новую звезду
end
return M

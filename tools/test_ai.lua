-- Чем умнее бот, тем чаще он побеждает:  luajit tools/test_ai.lua [боёв на пару]
package.path = "./?.lua;" .. package.path
local battle, ai, cards, R = require("src.sim.battle"), require("src.sim.ai"), require("src.data.cards_db"), require("src.sim.rng")
local N, bad, prev = tonumber(arg[1]) or 60, 0, nil
for _, p in ipairs({ { 0.7, 0.1 }, { 0.7, 0.3 }, { 0.7, 0.5 }, { 0.7, 0.9 } }) do
	local w = 0
	for i = 1, N do
		local r, d = R.new(i * 7919), {}
		for s = 1, 2 do
			local all = {}
			for j, t in ipairs(cards.list) do all[j] = { t.key, 1 } end
			r:shuffle(all) d[s] = {}
			for k = 1, 8 do d[s][k] = all[k] end
		end
		local b = battle.new({ seed = i, arena = i % 6 + 1, decks = d })
		local x, y = ai.new(b, 1, p[1], i * 3), ai.new(b, 2, p[2], i * 5)
		while not b.over do x:step(battle.DT) y:step(battle.DT) b:step() b.ev = {} end
		if b.winner == 1 then w = w + 1 end
	end
	print(string.format("ум %.1f против %.1f: побед %.0f%%", p[1], p[2], w / N * 100))
	if prev and w / N > prev + 0.08 then bad = 1 end
	prev = w / N
	if p[2] == 0.1 and w / N < 0.8 then bad = 1 end
end
print(bad == 0 and "OK" or "FAIL: ум соперника мало что решает")
os.exit(bad)

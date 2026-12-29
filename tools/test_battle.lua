-- Правила боя без движка:  luajit tools/test_battle.lua [сколько боёв на арену] [зерно]
package.path = "./?.lua;" .. package.path
local battle, ai, cards, arenas, R = require("src.sim.battle"), require("src.sim.ai"), require("src.data.cards_db"), require("src.data.arenas_db"), require("src.sim.rng")
local N, SEED, bad = tonumber(arg[1]) or 24, tonumber(arg[2]) or 0, 0
local function check(ok, s) if not ok then bad = bad + 1 print("FAIL " .. s) end end
local function deck(r)
	local all = {}
	for i, t in ipairs(cards.list) do all[i] = { t.key, 1 } end
	r:shuffle(all)
	local d = {}
	for i = 1, 8 do d[i] = all[i] end
	return d
end
local win, used, won, why, len, most, slow = { [0] = 0, 0, 0 }, {}, {}, {}, 0, 0, 0
for a = 1, #arenas.list do
	local w = { [0] = 0, 0, 0 }
	local evs = 0
	for i = 1, N do
		local r = R.new(a * 1000 + i * 7919 + SEED * 104729)
		local d1, d2 = deck(r), deck(r)
		local b = battle.new({ seed = i * 131 + a + SEED * 7, arena = a, decks = { d1, d2 } })
		local p, q = ai.new(b, 1, 0.75, i * 17 + 5), ai.new(b, 2, 0.75, i * 31 + 9)
		local steps = 0
		local t0 = os.clock()
		while not b.over and steps < 60 * 200 do
			if steps % 2 == 0 then p:step(battle.DT) q:step(battle.DT) else q:step(battle.DT) p:step(battle.DT) end
			b:step()
			steps = steps + 1
			most = math.max(most, #b.units)
			for _, u in ipairs(b.units) do if u.x ~= u.x or u.y ~= u.y or math.abs(u.vx) > 1e5 then check(false, "NaN " .. u.key .. " " .. b.arena.key) b.over = true break end end
			for _, e in ipairs(b.ev) do if e.id == b.arena.event then evs = evs + 1 end end
			b.ev = {}
		end
		slow = math.max(slow, (os.clock() - t0) / steps * 1000)
		check(b.over, "бой не кончился " .. b.arena.key .. " " .. i)
		w[b.winner or 0] = w[b.winner or 0] + 1
		why[b.why or "?"] = (why[b.why or "?"] or 0) + 1
		len = len + b.t
		for s, d in ipairs({ d1, d2 }) do for _, c in ipairs(d) do used[c[1]] = (used[c[1]] or 0) + 1 if b.winner == s then won[c[1]] = (won[c[1]] or 0) + 1 end end end
	end
	check(evs > 0, "событий не было " .. arenas.list[a].key)
	print(string.format("%-8s слева %d справа %d ничьих %d, событий на бой %.1f", arenas.list[a].key, w[1], w[2], w[0], evs / N))
	for k, v in pairs(w) do win[k] = win[k] + v end
end
local total = N * #arenas.list
print(string.format("всего %d: слева %.0f%% справа %.0f%%, бой %.0f с, на поле до %d, шаг до %.3f мс", total, win[1] / total * 100, win[2] / total * 100, len / total, most, slow))
local s = {}
for k, v in pairs(why) do s[#s + 1] = k .. " " .. v end
print("чем кончилось: " .. table.concat(s, ", "))
local l = {}
for k, v in pairs(used) do l[#l + 1] = { k, (won[k] or 0) / v * 100, v } end
table.sort(l, function(x, y) return x[2] > y[2] end)
for i, q in ipairs(l) do io.write(string.format("%s %.0f%%%s", q[1], q[2], i % 8 == 0 and "\n" or ", ")) end
print(bad == 0 and "\nOK" or "\nошибок " .. bad)
os.exit(bad == 0 and 0 or 1)

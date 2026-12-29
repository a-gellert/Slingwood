-- Соперник: выбирает карту по положению на поле, целится по той же дуге, что видит игрок, и ошибается тем больше, чем он слабее.
local cards = require("src.data.cards_db")
local battle = require("src.sim.battle")
local M = {}
local A = {}
A.__index = A

--- skill 0..1: точность, скорость и умение отвечать на угрозу.
function M.new(b, s, skill, seed)
	return setmetatable({ b = b, s = s, skill = skill, rng = require("src.sim.rng").new(seed or 77), wait = 1.5 }, A)
end

--- Угол и сила, чтобы упасть в точку x. hi: навесом.
function M.solve(b, s, key, x, y, hi)
	local best, bd
	for p = 4, 20 do
		local pow = p / 20
		for a = hi and 7 or -5, hi and 15 or 10 do
			local ang = a * 0.09
			local pts, hit = b:arc(s, key, ang, pow, 130)
			local e = pts[#pts]
			local d = math.abs(e[1] - x) + math.abs(e[2] - y) * 0.6 + (hit and 0 or 400)
			if not bd or d < bd then best, bd = { ang, pow }, d end
		end
	end
	return best[1], best[2], bd
end

local function look(b, s)
	local q = { near = nil, gap = 1e9, count = 0, mine = 0, crowd = 0 }
	local dir = s == 1 and 1 or -1
	for _, u in ipairs(b.units) do
		if u.side == 3 - s and u.kind ~= "shot" and u.kind ~= "spot" then
			q.count = q.count + 1
			local g = (u.x - battle.TX[s]) * dir
			if g < q.gap then q.gap, q.near = g, u end
		elseif u.side == s and u.kind ~= "shot" then
			q.mine = q.mine + 1
			if u.kind ~= "spot" then local g = (battle.TX[3 - s] - u.x) * dir if not q.lead or g < q.lead then q.lead = g end end
		elseif u.kind == "bomb" then q.clock = u end
	end
	if q.near then for _, u in ipairs(b.units) do if u.side == 3 - s and math.abs(u.x - q.near.x) < 170 then q.crowd = q.crowd + 1 end end end
	return q
end

--- Насколько карта сейчас к месту и куда её бросить.
local function rate(b, s, d, q, sk)
	local dir = s == 1 and 1 or -1
	local tx, foe = battle.TX[s], battle.TX[3 - s]
	local mid = 960
	local danger = q.near and q.gap < 640
	local x, y, v, hi = foe - dir * 260, d.r, 1, false
	if d.kind == "walk" then
		v = danger and 2.4 or 1.7
		x = danger and tx + dir * math.max(190, q.gap - 150) or mid + dir * 120
		if d.key == "shooter" then x = tx + dir * 330 elseif d.key == "bank" then x, v = tx + dir * 170, (danger and 0.4 or 2) end
		if d.key == "swarm" and danger and q.crowd < 2 then v = v + 0.5 end
	elseif d.kind == "roll" then v, x = danger and 1.9 or 1.6, danger and q.near.x - dir * 60 or mid
	elseif d.kind == "fly" then v, x, y = 1.8, mid + dir * 200, 300
	elseif d.kind == "bomb" then
		x = mid + dir * 330
		v = q.mine > 0 and 2 or danger and 0.4 or 1.2
	elseif d.kind == "spot" then
		if not danger then v = 0.3 else v = 2.2 end
		x = tx + dir * math.max(210, math.min(520, q.gap - 170))
		if d.flat then x = q.near and q.near.x or mid end
		if d.pull then v, x = q.crowd >= 2 and 2.6 or 0.5, q.near and q.near.x + dir * 150 or mid end
		if d.wind then x = tx + dir * 170 end
	else
		if danger and d.dmg > 60 or danger and q.crowd >= 2 then v, x, y = 2 + 0.3 * q.crowd, q.near.x + q.near.vx * 0.4, q.near.y
		else v, x, y = 1.1 + (b.sides[3 - s].hp < d.tower * d.n * 1.2 and 2.5 or 0), foe - dir * 80, 120 end
		if d.freeze and not danger then v = 0.3 end
	end
	-- свои уже у чужой башни: помочь им, а не начинать заново
	if q.lead and q.lead < 420 and not danger then
		if d.kind == "walk" or d.kind == "roll" then v, x = v + 0.5 * sk, math.max(420, math.min(1500, foe - dir * (q.lead + 170))) elseif d.kind == "shot" and not d.freeze then v = v + 0.6 * sk end
	end
	-- толпу бьют по площади, великана отбрасывают
	if danger and q.crowd >= 3 and (d.blast or d.n > 1 and d.kind == "shot" or d.spin or d.key == "brute" or d.key == "trap" or d.key == "giant") then v = v + 0.9 * sk end
	if danger and q.near.m > 6 and (d.key == "glider" or d.key == "scatter" or d.key == "swarm") then v = v - 0.7 * sk end
	if q.clock and (d.push or 0) > 350 then
		local g = (q.clock.x - tx) * dir
		if g < 900 then v = v + 1.2 * sk x = tx + dir * math.max(150, g - 120) end
	end
	return v, x, y, hi
end

function A:step(dt)
	local b, s = self.b, self.s
	self.wait = self.wait - dt
	if self.wait > 0 or b.over then return end
	local side, rng, sk = b.sides[s], self.rng, self.skill
	local q = look(b, s)
	local danger = q.near and q.gap < 560
	if danger and self.missed ~= q.near.id and rng:chance((1 - sk) * 0.5) then self.missed, self.wait = q.near.id, 1.2 + 2 * (1 - sk) return end -- слабый замечает угрозу не сразу
	-- вне опасности копит ману, чтобы бросить двоих подряд
	if not danger and side.wind < (self.combo and 2 or 6) and b.left > 8 then self.wait, self.combo = 0.25, nil return end
	local best, bv
	for i = 1, 4 do
		if b:can(s, i) then
			local d = cards.by[b:card(s, i)[1]]
			local v, x, y, hi = rate(b, s, d, q, sk)
			v = v + rng:range(-1, 1) * (1.6 - sk * 1.4)
			if v > 0.6 * sk and (not bv or v > bv) then best, bv = { i, d, x, y, hi }, v end
		end
	end
	if not best then self.wait = 0.4 return end
	local ang, pow = M.solve(b, s, best[2].key, best[3], best[4], best[5])
	local e = (1 - sk) * 0.34 + 0.01
	b:launch(s, best[1], ang + rng:range(-e, e), math.max(0, math.min(1, pow + rng:range(-e, e) * 0.8)))
	self.wait = (danger and 0.4 or 0.7) + (1 - sk) ^ 1.5 * rng:range(7, 17)
	self.combo = not danger and best[2].kind == "walk"
end
return M

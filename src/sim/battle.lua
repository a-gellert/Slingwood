-- Бой без движка: шаг 1/60 с, одинаковый в LuaJIT и в браузере. Картинка читает B.units и забирает события из B.ev.
-- Сторона 1 слева, 2 справа. Всё, что касается обеих сторон, считается без преимущества первой.
local R = require("src.sim.rng")
local cards = require("src.data.cards_db")
local arenas = require("src.data.arenas_db")
local M = {}
local B = {}
B.__index = B

M.W, M.DT, M.G = 1920, 1 / 60, 1500
M.TX, M.HALF, M.BASE, M.DISC, M.LAYER_HP = { 250, 1670 }, 78, 40, 112, 1000
M.TIME, M.EXTRA, M.CAP = 120, 60, 10
local DT, G, HALF = M.DT, M.G, M.HALF
local abs, min, max, sqrt, floor = math.abs, math.min, math.max, math.sqrt, math.floor

--- deck: список { key, level }, 8 штук.
local function side(rng, deck, hp, discs)
	local q = {}
	for i = 1, #deck do q[i] = deck[i] end
	rng:shuffle(q)
	return { queue = q, wind = 5, discs = discs or 3, hp = M.LAYER_HP * hp, full = M.LAYER_HP * hp, cool = 0, shown = 0, thrown = 0, dealt = 0 }
end

--- rule: особые условия боя похода, см. src/data/campaign_db.lua.
function M.new(o)
	local b, rule = setmetatable({}, B), o.rule or {}
	b.rng = R.new(o.seed or 1)
	b.arena, b.sandbox = arenas.list[o.arena or 1], o.sandbox
	b.sides = { side(b.rng, o.decks[1], o.hp and o.hp[1] or 1, rule.mine), side(b.rng, o.decks[2], o.hp and o.hp[2] or 1, rule.foe) }
	b.units, b.ev, b.zones, b.t, b.tick, b.n, b.left = {}, {}, {}, 0, 0, 0, rule.time or M.TIME
	b.every, b.mana = b.arena.every / (rule.events or 1), rule.mana or 1
	b.next_event, b.belt, b.gust, b.g = b.every * 0.75, 1, 0, 1
	for _, z in ipairs(b.arena.zones) do b.zones[#b.zones + 1] = { x0 = z[1], x1 = z[2], kind = z[3] } end
	local lv = o.decks[2][1] and o.decks[2][1][2] or 1
	for _, q in ipairs(rule.start or {}) do local d = cards.by[q[1]] local u = b:add(d, 2, lv, q[2], b:floor(q[2]) + d.r, 0, 0) u.age, u.life = 1, d.life and d.life * 2 end
	if rule.boss then b.chief = { key = rule.boss, level = lv, t = 8, tough = rule.tough or 1.7 } end
	return b
end

function B:emit(id, x, y, a, c) self.ev[#self.ev + 1] = { id = id, x = x, y = y, a = a, b = c } end
function B:top(s) return M.BASE + self.sides[s].discs * M.DISC end
--- Откуда летит бросок: рогатка на верхнем этаже.
function B:sling(s) return M.TX[s] + (s == 1 and 26 or -26), self:top(s) + 62 end

function B:floor(x)
	local g = self.arena.ground
	for i = 2, #g do
		local a, c = g[i - 1], g[i]
		if x <= c[1] then return a[2] + (c[2] - a[2]) * (x - a[1]) / (c[1] - a[1]), (c[2] - a[2]) / (c[1] - a[1]) end
	end
	return g[#g][2], 0
end
function B:zone(x)
	for _, z in ipairs(self.zones) do if x >= z.x0 and x <= z.x1 then return z.kind end end
end

-- ================================================================== БРОСОК
function B:add(d, s, level, x, y, vx, vy)
	self.n = self.n + 1
	local k = cards.power(level)
	local u = { id = self.n, d = d, key = d.key, kind = d.kind, side = s, dir = s == 1 and 1 or -1, level = level, k = k, x = x, y = y, vx = vx, vy = vy,
		r = d.r, m = d.m, hp = (d.hp or 1) * k, full = (d.hp or 1) * k, ang = 0, w = 0, cd = 0.25, stun = 0, froze = 0, bubble = 0, slow = 0, age = 0, atk = 9, hurt = 9, air = true, life = d.life }
	self.units[#self.units + 1] = u
	return u
end

function B:card(s, slot) return self.sides[s].queue[slot] end
function B:can(s, slot)
	local q, c = self.sides[s], self:card(s, slot)
	return c and not self.over and q.cool <= 0 and q.wind >= cards.by[c[1]].cost
end

--- ang: угол от линии «вперёд», радианы; pow: 0..1.
function B:launch(s, slot, ang, pow)
	if not self:can(s, slot) then return false end
	local q = self.sides[s]
	local c = q.queue[slot]
	local d = cards.by[c[1]]
	q.wind, q.cool, q.thrown = q.wind - d.cost, 0.3, q.thrown + 1
	q.queue[slot] = q.queue[5]
	for i = 5, #q.queue - 1 do q.queue[i] = q.queue[i + 1] end
	q.queue[#q.queue] = c
	local x, y = self:sling(s)
	local v = d.pow * (0.3 + 0.7 * max(0, min(1, pow)))
	local dir = s == 1 and 1 or -1
	for i = 1, d.n do
		local f = d.n > 1 and (i - 1) / (d.n - 1) - 0.5 or 0
		local a, vv = ang + f * (d.spread or 0.05), v * (1 + (d.spread and f * 0.1 or f * 0.14))
		local u = self:add(d, s, c[2] or 1, x, y, math.cos(a) * vv * dir, math.sin(a) * vv)
		u.w = -dir * (d.kind == "shot" and 0 or 5)
		u.x0 = x
	end
	self:emit("launch", x, y, d.key, s)
	return true
end

--- Точки дуги для прицела.
function B:arc(s, key, ang, pow, steps)
	local d = cards.by[key]
	local x, y = self:sling(s)
	local v = d.pow * (0.3 + 0.7 * max(0, min(1, pow)))
	local dir = s == 1 and 1 or -1
	local vx, vy, out = math.cos(ang) * v * dir, math.sin(ang) * v, {}
	local foe = 3 - s
	for i = 1, steps or 150 do
		vy = vy - G * d.gs * self.g * DT
		x, y = x + vx * DT, y + vy * DT
		local hit = y - d.r <= self:floor(x) or abs(x - M.TX[foe]) < HALF + d.r and y < self:top(foe) + d.r
		if i % 4 == 0 or hit then out[#out + 1] = { x, y } end
		if hit then return out, true end
		if x < -100 or x > M.W + 100 then break end
	end
	return out, false
end

-- ==================================================================== УРОН
function B:hurt(u, dmg, from)
	if u.dead or u.kind == "bomb" or u.kind == "shot" or dmg <= 0 then return end
	if u.froze > 0 then dmg = dmg * 1.25 end
	u.hp, u.hurt = u.hp - dmg, 0
	self:emit("dmg", u.x, u.y + u.r, floor(dmg + 0.5), u.side)
	if u.hp <= 0 then self:kill(u) end
end

function B:kill(u, quiet)
	if u.dead then return end
	u.dead = true
	if not quiet then self:emit("die", u.x, u.y, u.key, u.side) end
	if u.d.splitter and not quiet then
		local size = (u.size or 0) + 1
		if size <= u.d.splitter then
			local c = self:add(u.d, u.side, u.level, u.x, u.y, u.vx * 0.4 - u.dir * 60, 380)
			c.size, c.r, c.m = size, u.r * 0.74, u.m * 0.6
			c.hp, c.full, c.k, c.age = u.full * 0.62, u.full * 0.62, u.k * 0.72, 1
		end
	end
end

function B:push(u, vx, vy, stun)
	if u.dead then return end
	local k = 1 / (0.45 + 0.2 * u.m)
	if u.d.steady then k = k * 0.25 end
	u.vx, u.vy = u.vx + vx * k, max(u.vy, 0) + vy * k
	if vy * k > 40 then u.air = true end
	u.stun = max(u.stun, (stun or 0.35) * min(1.2, k))
end

function B:hit_tower(s, dmg, x, y)
	local q = self.sides[s]
	if self.over or dmg <= 0 or q.discs == 0 then return end
	local left = q.hp
	q.hp = q.hp - dmg
	self.sides[3 - s].dealt = self.sides[3 - s].dealt + min(left, dmg)
	self:emit("tower", x or M.TX[s], y or 80, floor(dmg + 0.5), s)
	if q.hp > 0 then return end
	q.discs, q.hp = q.discs - 1, q.discs > 1 and q.full or 0
	self:emit("disc", M.TX[s], M.BASE + 50, q.discs, s)
	-- этаж выбит: нападавших отбрасывает, у защиты есть передышка
	for _, u in ipairs(self.units) do
		if (u.side ~= s) and abs(u.x - M.TX[s]) < 420 then self:push(u, (s == 1 and 1 or -1) * 1150, 520, 0.9) end
	end
	if q.discs == 0 then self:finish(3 - s, "tower")
	elseif self.extra then self:finish(3 - s, "extra") end
end

function B:finish(winner, why)
	if self.over then return end
	self.over, self.winner, self.why = true, winner, why
	self:emit("over", M.W / 2, 300, winner)
end

--- Взрыв: урон спадает к краю. s: чей, nil — ничей и бьёт всех.
function B:blast(x, y, r, dmg, push, s, freeze)
	for _, u in ipairs(self.units) do
		if not u.dead and u.side ~= s and u.kind ~= "shot" then
			local dx, dy = u.x - x, u.y - y
			local dist = sqrt(dx * dx + dy * dy)
			if dist < r + u.r then
				local f = 1 - 0.55 * dist / (r + u.r)
				local nx = dist > 1 and dx / dist or 0
				if push > 0 then self:push(u, nx * push * f, push * 0.55 * f, 0.6) end
				if freeze then u.froze = max(u.froze, u.kind == "bomb" and 0 or freeze) end
				self:hurt(u, dmg * f)
			end
		end
	end
end

-- ================================================================== ФИЗИКА
local function ghost(a, b)
	if a.side == b.side then
		return a.kind == "spot" or b.kind == "spot" or a.kind == "shot" or b.kind == "shot" or a.kind == "fly" or b.kind == "fly" or a.age < 0.5 or b.age < 0.5
	end
	if a.kind == "shot" and b.kind == "shot" then return true end
	return a.d.flat or b.d.flat
end

function B:touch(a, b, v)
	if a.side == b.side then return end
	for i = 1, 2 do
		local p, q = i == 1 and a or b, i == 1 and b or a
		local d = p.d
		if p.kind == "shot" and not p.gone then
			p.land = q
		elseif p.kind == "roll" and q.kind ~= "bomb" and q.kind ~= "shot" and (p.bit or 0) <= 0 then
			p.bit = d.spin and 0.28 or 0.22
			local f = d.spin and 1 or d.drive and 1 or min(1.5, v / 620)
			self:hurt(q, d.dmg * p.k * f)
			self:push(q, (d.spin and (q.x > p.x and 1 or -1) or p.dir) * d.push * f, d.push * 0.45 * f, 0.4)
			self:emit("bump", (a.x + b.x) / 2, (a.y + b.y) / 2, p.key)
			if d.spin then self:hurt(p, 30) end
		elseif p.kind == "roll" and q.kind == "bomb" and d.spin and (p.bit or 0) <= 0 then
			p.bit = 0.4
			self:push(q, p.dir * d.push, 200, 0)
			self:emit("bump", q.x, q.y, p.key)
		elseif d.bounce and (q.kind ~= "spot") and p.side ~= q.side then
			q.vx, q.vy, q.air, q.stun = p.dir * d.push, 520, true, 0.5
			self:emit("boing", p.x, p.y + p.r, p.key)
			if q.kind ~= "bomb" then self:hurt(p, 45) end
		end
	end
	-- удар на скорости: свалиться врагу на голову полезно
	if v > 520 and a.kind ~= "shot" and b.kind ~= "shot" then
		local up, down = a, b
		if b.y > a.y then up, down = b, a end
		if up.y - down.y > (up.r + down.r) * 0.5 and up.side ~= 0 and down.side ~= 0 then
			self:hurt(down, (v - 380) * 0.07 * up.m * up.k)
			self:emit("stomp", down.x, down.y + down.r, up.key)
		end
	end
end

function B:pair(a, b)
	local dx, dy, rr = b.x - a.x, b.y - a.y, a.r + b.r
	if dx > rr or dx < -rr or dy > rr or dy < -rr then return end
	local d2 = dx * dx + dy * dy
	if d2 >= rr * rr or ghost(a, b) then return end
	local d = sqrt(d2)
	if d < 0.01 then dx, dy, d = b.id > a.id and 1 or -1, 0.2, 1 end
	local nx, ny = dx / d, dy / d
	local ia, ib = 1 / a.m, 1 / b.m
	if a.kind == "spot" then ia = ia * 0.15 end
	if b.kind == "spot" then ib = ib * 0.15 end
	local v = (a.vx - b.vx) * nx + (a.vy - b.vy) * ny
	local shot = a.kind == "shot" or b.kind == "shot"
	if not shot then
		local over = (rr - d) / (ia + ib) * 0.7
		a.x, a.y, b.x, b.y = a.x - nx * over * ia, a.y - ny * over * ia, b.x + nx * over * ib, b.y + ny * over * ib
		if v > 0 then
			local j = v * (1 + max(a.d.rest, b.d.rest) * 0.6) / (ia + ib)
			a.vx, a.vy, b.vx, b.vy = a.vx - nx * j * ia, a.vy - ny * j * ia, b.vx + nx * j * ib, b.vy + ny * j * ib
		end
	end
	if a.side ~= b.side then self:touch(a, b, v) end
end

--- Стены: башни (своя пропускает только что брошенное), земля, края.
function B:walls(u)
	local d = u.d
	for s = 1, 2 do
		local tx, top = M.TX[s], self:top(s)
		local dx = u.x - tx
		if abs(dx) < HALF + u.r and u.y - u.r * 0.6 < top and not (s == u.side and u.age < 0.55) and not (u.back and s == u.side) then
			if u.y > top - 10 and u.vy <= 0 and u.kind ~= "shot" then
				u.y, u.vy, u.vx = top + u.r * 0.6, 160, (s == 1 and 1 or -1) * 260 -- с верхушки соскальзывает к середине
			else
				local v = u.vx
				local n = s == 1 and 1 or -1
				u.x = tx + n * (HALF + u.r)
				if u.vx * n < 0 then u.vx = -u.vx * (0.25 + d.rest * 0.5) end
				if s ~= u.side and u.side ~= 0 then self:reach_tower(u, s, abs(v)) end
			end
		end
	end
	local h, slope = self:floor(u.x)
	local rest = d.rest
	local z = self:zone(u.x)
	if z == "water" and u.zone ~= "water" and u.y < 60 or z == "water" and u.vy < -260 and u.y - u.r < 0 and not u.wet then u.wet = true self:emit("splash", u.x, 0, sqrt(u.vx * u.vx + u.vy * u.vy)) end
	if u.y - u.r > 30 or z ~= "water" then u.wet = nil end
	u.zone = z
	if z == "water" and u.kind ~= "fly" and u.y - u.r < 0 then
		-- вода держит: лёгкое плывёт, тяжёлое идёт по дну
		u.vy = u.vy + (u.m < 3 and 2900 or 900) * DT * min(1, (u.r - u.y) / (u.r * 1.4))
		u.vx, u.vy = u.vx * 0.985, u.vy * 0.93
	end
	if u.y - u.r <= h then
		if u.kind == "shot" then u.land = u.land or "floor" u.y = h + u.r return end
		local vy = u.vy
		u.y = h + u.r
		if z == "jelly" and vy < -120 and u.kind ~= "spot" then
			u.vy = min(900, -vy * 0.8 + 90)
			self:emit("jelly", u.x, h, abs(vy))
		elseif vy < -140 then
			u.vy = -vy * rest
			self:emit("land", u.x, h, abs(vy) * min(3, u.m) / 3)
		else u.vy = 0 end
		if u.air and abs(u.vy) < 90 then u.air = false end
		if slope ~= 0 and not u.d.steady and u.kind ~= "spot" then u.vx = u.vx - slope * G * 0.55 * DT end
	elseif u.y - u.r > h + 6 then u.air = true end
	if u.x < -160 or u.x > M.W + 160 or u.y < -400 then self:kill(u, true) self:emit("lost", u.x, u.y, u.key) end
end

--- Чужая башня рядом: кто во что умеет.
function B:reach_tower(u, s, v)
	local d = u.d
	if u.kind == "shot" then u.land = "tower" return end
	if d.hop and u.cd <= 0.4 and u.stun <= 0 then -- прыгун бьёт башню всем телом
		u.cd, u.atk = d.cd, 0
		self:hit_tower(s, d.tower * u.k, u.x, u.y)
		self:emit("melee", u.x + u.dir * u.r, u.y, d.key)
	end
	if u.kind == "roll" and (u.rammed or 0) <= 0 then
		local f = d.drive and 1 or d.spin and 1 or min(1.4, v / 700)
		self:hit_tower(s, d.tower * u.k * f, u.x, u.y)
		u.rammed = d.drive and 2.2 or 0.5
		if d.drive then u.vx = -u.dir * 260 u.stun = 0.8
		elseif d.spin then u.vx = -u.dir * 330 self:hurt(u, 70)
		else u.hits = (u.hits or 0) + 1 if u.hits >= 2 then self:kill(u) end end
	end
end

-- =============================================================== ПОВЕДЕНИЕ
--- Ближайший враг впереди.
function B:front(u, reach, low, high)
	local best, gap = nil, 1e9
	for _, e in ipairs(self.units) do
		if not e.dead and e.side ~= 0 and e.side ~= u.side and e.kind ~= "shot" and not e.d.flat and not e.d.bounce and e.bubble <= 0 then
			local dx = (e.x - u.x) * u.dir
			local g = dx - e.r - u.r
			if dx > -u.r and g < reach and g < gap and e.y - u.y > (low or -90) and e.y - u.y < (high or 110) then best, gap = e, g end
		end
	end
	return best, gap
end

local ACT = {}
function ACT.walk(b, u)
	local d = u.d
	if u.air then return end
	local slow = u.slow > 0 and u.slowk or 1
	local s = 3 - u.side
	local gun = d.gun
	local gap = (M.TX[s] - u.x) * u.dir - HALF - u.r
	local foe, fg = b:front(u, d.reach, gun and -200 or nil, gun and 260 or nil)
	if foe or gap < d.reach then
		u.vx = u.vx * 0.82
		if u.cd <= 0 then
			u.cd, u.atk = d.cd / (slow < 1 and 0.6 or 1), 0
			if gun then b:emit("shoot", u.x, u.y, d.key) b:pea(u, foe, s)
			elseif foe then
				b:emit("melee", u.x + u.dir * (u.r + 10), u.y, d.key)
				for _, e in ipairs(b.units) do
					local dx = (e.x - u.x) * u.dir
					if e ~= u and e.side ~= u.side and e.kind ~= "shot" and dx > -4 and dx < u.r + e.r + d.reach and abs(e.y - u.y) < 110 then
						b:push(e, u.dir * d.push, d.push * 0.5)
						b:hurt(e, d.dmg * u.k)
						if d.key == "swarm" or d.key == "splitter" then break end
					end
				end
			else b:emit("melee", u.x + u.dir * (u.r + 10), u.y, d.key) b:hit_tower(s, d.tower * u.k, u.x + u.dir * u.r, u.y) end
		end
	else
		-- бомба на пути: толкать, а кто бьёт сильно — ещё и ударить
		local want = d.speed * slow * u.dir
		if d.hop then
			if u.cd <= 0.4 and not u.air then u.vy, u.vx, u.air = d.hop, want * 1.25, true b:emit("hop", u.x, u.y, d.key) end
		else
			local grip = (u.zone == "ice" and 0.018 or 0.14) * (u.t0 and b.t - u.t0 < 0.1 and 0.35 or 1) -- против ветра ноги скользят
			u.vx = u.vx + (want - u.vx) * grip
		end
		if d.push > 350 and u.cd <= 0 then
			for _, e in ipairs(b.units) do
				if e.kind == "bomb" and (e.x - u.x) * u.dir > 0 and abs(e.x - u.x) < u.r + e.r + d.reach * 0.6 and abs(e.y - u.y) < 100 then
					u.cd, u.atk = d.cd, 0
					b:push(e, u.dir * d.push * 1.1, d.push * 0.35)
					b:emit("melee", e.x - u.dir * e.r, e.y, d.key)
				end
			end
		end
	end
	if d.bank then
		u.save = (u.save or 0) + DT
		if u.save >= d.bank then
			u.save = 0
			local q = b.sides[u.side]
			q.wind = min(M.CAP, q.wind + 1)
			b:emit("bank", u.x, u.y + u.r, u.side)
		end
	end
end

function B:pea(u, foe, s)
	local tx, ty = foe and foe.x or M.TX[s], foe and foe.y or max(70, u.y)
	local v = 900
	local t = max(0.08, abs(tx - u.x) / v)
	self.pead = self.pead or { key = "pea", kind = "shot", r = 8, m = 0.1, gs = 0.35, rest = 0, n = 1 }
	local p = self:add(setmetatable({ dmg = u.d.dmg, tower = u.d.tower, push = u.d.push }, { __index = self.pead }), u.side, u.level, u.x + u.dir * u.r, u.y + 8, u.dir * v, (ty - u.y) / t + G * 0.35 * t / 2)
	p.age = 1
end

function ACT.roll(b, u)
	local d = u.d
	u.bit, u.rammed = (u.bit or 0) - DT, (u.rammed or 0) - DT
	if u.air then return end
	if d.speed and u.stun <= 0 then
		local slow = u.slow > 0 and u.slowk or 1
		u.vx = u.vx + (d.speed * u.dir * slow - u.vx) * (d.drive and 0.05 or 0.03)
	else u.vx = u.vx * (u.zone == "ice" and 0.999 or 0.9945) end
	if not d.drive and not d.spin and abs(u.vx) < 14 then u.life = min(u.life, 1.2) end
end

function ACT.fly(b, u)
	local d = u.d
	u.air = true
	if u.age < 0.5 and u.vy > 0 then return end
	local s = 3 - u.side
	local tgt = max(b:top(s) * 0.55, 210)
	local foe
	for _, e in ipairs(b.units) do
		if not e.dead and e.side == s and e.kind ~= "shot" and abs(e.x - u.x) < 70 and e.y < u.y - 40 then foe = e end
	end
	local gap = (M.TX[s] - u.x) * u.dir - HALF - u.r
	local want = gap > 200 and d.high or tgt
	u.vy = u.vy + ((want - u.y) * 5 - u.vy * 3.4) * DT
	local slow = u.slow > 0 and u.slowk or 1
	local go = gap > 26 and d.speed * slow * u.dir or 0
	u.vx = u.vx + (go - u.vx) * 0.045
	if u.cd <= 0 and (foe or gap < 60) then
		u.cd, u.atk = d.cd, 0
		if gap < 60 then b:hit_tower(s, d.tower * u.k, u.x + u.dir * u.r, u.y) b:emit("melee", u.x + u.dir * u.r, u.y, d.key)
		else b:emit("drop", u.x, u.y, d.key) b:hurt(foe, d.dmg * u.k) b:push(foe, u.dir * d.push, 80, 0.2) end
	end
end

function ACT.spot(b, u)
	local d = u.d
	if u.air then return end
	u.vx = u.vx * 0.8
	if d.flat then
		if not u.open then u.open = true b:emit("splat", u.x, u.y - u.r, d.key) end
		for _, e in ipairs(b.units) do
			if e.side == 3 - u.side and not e.air and abs(e.x - u.x) < d.reach / 2 + e.r then e.slow, e.slowk = 0.2, d.slow end
		end
	elseif d.key == "trap" then
		if u.cd > 0 then return end
		local foe = b:front(u, d.reach - u.r, -80, 160)
		if foe then
			u.cd, u.atk = d.cd, 0
			b:emit("trap", u.x, u.y, d.key)
			for _, e in ipairs(b.units) do
				if e.side ~= u.side and e.kind ~= "shot" and abs(e.x - u.x) < d.reach + e.r and abs(e.y - u.y) < 170 and (e.x - u.x) * u.dir > -20 then
					b:push(e, u.dir * d.push, d.push * 0.4, 0.8)
					b:hurt(e, d.dmg * u.k)
				end
			end
		end
	elseif d.pull then
		for _, e in ipairs(b.units) do
			local dx = u.x - e.x
			if e.side ~= u.side and e.kind ~= "spot" and abs(dx) < d.reach and not e.d.steady then
				local f = d.pull * (1 - abs(dx) / d.reach * 0.6) * DT
				e.vx = e.vx + (dx > 0 and f or -f) / (0.5 + e.m * 0.16)
				if u.cd <= 0 then b:hurt(e, d.dmg * u.k) end
			end
		end
		if u.cd <= 0 then u.cd = 0.5 end
	elseif d.wind then
		for _, e in ipairs(b.units) do
			local dx = (e.x - u.x) * u.dir
			if e.side ~= u.side and e.kind ~= "spot" and dx > 0 and dx < d.reach and e.y - u.y < 260 and not e.d.steady then
				e.t0 = b.t
				e.vx = e.vx + u.dir * d.wind * (1 - dx / d.reach * 0.7) * DT / (0.4 + e.m * 0.2)
			end
		end
	end
end

function ACT.bomb(b, u)
	if not u.air then u.vx = u.vx * (u.zone == "ice" and 0.996 or 0.962) end
	local sec = floor(u.life)
	if sec ~= u.sec then u.sec = sec if sec < 5 then b:emit("tick", u.x, u.y, sec) end end
end

--- Взрыв бомбы: достаётся ближайшей башне, чья бы она ни была. Точно посередине — никому.
function B:ring(u)
	local d = u.d
	local s = u.x < M.W / 2 and 1 or 2
	local gap = max(0, abs(u.x - M.TX[s]) - HALF - u.r)
	local f = max(0, 1 - gap / 560)
	self:emit("ring", u.x, u.y, u.big and 2 or 1, s)
	self:blast(u.x, u.y, 260, d.dmg * u.k, d.push, nil)
	if f > 0 then self:hit_tower(s, d.tower * u.k * (0.25 + 0.75 * f) * (u.big and 1.3 or 1), u.x, u.y) end
	self:kill(u, true)
end

function ACT.shot(b, u)
	local d = u.d
	if d.back then
		-- бумеранг: долетел до края и пошёл назад
		u.ang = u.ang + 0.5
		if not u.back and abs(u.x - u.x0) > 1180 then u.back, u.land, u.mem = true, nil, nil end
		if u.back then
			local x, y = b:sling(u.side)
			local dx, dy = x - u.x, y - u.y
			local q = max(1, sqrt(dx * dx + dy * dy))
			u.vx, u.vy = dx / q * 1300, dy / q * 1300
			if q < 60 then b:kill(u, true) return end
		end
	elseif d.key == "scatter" then u.ang = u.ang + 0.3 else u.ang = math.atan2(u.vy, u.vx * u.dir) end
	local t = u.land
	if not t then return end
	u.land = nil
	local foe = 3 - u.side
	if d.back then
		if t == "tower" then b:hit_tower(foe, d.tower * u.k, u.x, u.y) b:emit("bump", u.x, u.y, d.key) u.back, u.mem = true, nil
		elseif t == "floor" then u.vy = abs(u.vy) * 0.4 if abs(u.x - u.x0) > 300 then u.back, u.mem = true, nil end
		elseif t ~= u.mem then
			u.mem = t
			b:hurt(t, d.dmg * u.k) b:push(t, (u.back and -u.dir * 0.5 or u.dir) * d.push, 120)
			b:emit("bump", u.x, u.y, d.key)
		end
		return
	end
	if d.blast then
		b:emit(d.freeze and "freeze" or "boom", u.x, u.y, d.blast)
		b:blast(u.x, u.y, d.blast, d.dmg * u.k, d.push, u.side, d.freeze)
		local gap = abs(u.x - M.TX[foe]) - HALF
		if t == "tower" or gap < d.blast * 0.6 then b:hit_tower(foe, d.tower * u.k * (t == "tower" and 1 or 0.5), u.x, u.y) end
	elseif t == "tower" then b:hit_tower(foe, d.tower * u.k, u.x, u.y) b:emit("bump", u.x, u.y, d.key)
	elseif t == "floor" then b:emit("tap", u.x, u.y, d.key)
	else
		b:push(t, u.dir * d.push, d.push * 0.3, 0.25) b:hurt(t, d.dmg * u.k)
		b:emit("bump", u.x, u.y, d.key)
	end
	b:kill(u, true)
end

-- ============================================================ СОБЫТИЯ АРЕН
local EVENT = {}
--- Волна проходит по полю: сметает всех в одну сторону. Сторону выбирает жребий, о ней предупреждают за 1,6 с.
function EVENT.sweep(b) b.sweep = { t = 0, dir = b.rng:chance(0.5) and 1 or -1 } b:emit("sweep", M.W / 2, 0, b.sweep.dir) end
--- Падает большая бомба: ложится на середину и достанется тому, кто хуже толкает.
function EVENT.bigbomb(b)
	local u = b:add(cards.by.bomb, 0, 1, M.W / 2, 900, 0, 0)
	u.big, u.r, u.m, u.life, u.age = true, 56, 4.5, 11, 1
	b:emit("bigbomb", M.W / 2, 900)
end
function EVENT.wind(b) b.gust_t, b.gust = 4, b.rng:chance(0.5) and 1 or -1 b:emit("wind", M.W / 2, 300, b.gust) end
function EVENT.lift(b)
	b:emit("lift", M.W / 2, 0)
	for _, u in ipairs(b.units) do
		if (u.kind == "walk" or u.kind == "roll" or u.kind == "bomb") and u.x > 560 and u.x < 1360 then u.bubble = 3.2 end
	end
end
function EVENT.belt(b) b.belt = -b.belt b:emit("belt", M.W / 2, 0, b.belt) end
function EVENT.lowgrav(b) b.moon = 7 b:emit("lowgrav", M.W / 2, 500) end

function B:events()
	self.next_event = self.next_event - DT
	if self.next_event <= 0 then self.next_event = self.every EVENT[self.arena.event](self) end
	local c = self.sweep
	if c then
		c.t = c.t + DT
		if c.t > 1.6 then
			local x = M.W / 2 - c.dir * 480 + c.dir * (c.t - 1.6) * 1500
			c.x = x
			for _, u in ipairs(self.units) do
				if u.kind ~= "shot" and not u.swept and abs(u.x - x) < 70 and u.y < 330 then
					u.swept = self.t
					self:push(u, c.dir * 1250, 480, 0.8)
					self:hurt(u, 60)
				end
			end
			if c.t > 2.25 then self.sweep = nil for _, u in ipairs(self.units) do u.swept = nil end end
		end
	end
	-- главарь похода: крупнее, крепче, падает со своей стороны и возвращается, когда его выбьют
	local h = self.chief
	if h and not h.unit then
		h.t = h.t - DT
		if h.t <= 0 then
			local d = cards.by[h.key]
			local u = self:add(d, 2, h.level, M.TX[2] - 250, 820, 0, 0)
			u.boss, u.r, u.m, u.age = true, d.r * 1.4, d.m * 1.5, 1
			u.hp, u.k = u.hp * h.tough, u.k * 0.8
			u.full, u.life, h.unit = u.hp, nil, u
			self:emit("boss", u.x, u.y, h.key)
		end
	elseif h and h.unit.dead then h.unit, h.t = nil, 34 end
	if self.gust_t then self.gust_t = self.gust_t - DT if self.gust_t <= 0 then self.gust_t, self.gust = nil, 0 end end
	if self.moon then self.moon = self.moon - DT if self.moon <= 0 then self.moon = nil end end
	self.g = self.moon and 0.42 or 1
end

-- ===================================================================== ШАГ
function B:step()
	if self.over then self.after = (self.after or 0) + DT end
	self.t, self.tick = self.t + DT, self.tick + 1
	if not self.over then
		if not self.sandbox then self.left = self.left - DT end
		local rate = ((self.extra or self.left < 40) and 1 / 1.25 or 1 / 2.1) * self.mana
		for s = 1, 2 do
			local q = self.sides[s]
			q.wind = self.sandbox and M.CAP or min(M.CAP, q.wind + DT * rate)
			q.cool = max(0, q.cool - DT)
		end
		if self.left <= 0 then self:timeout() end
		self:events()
	end
	local U = self.units
	local n = #U
	local flip = self.tick % 2 == 0
	for k = 1, n do
		local u = U[flip and k or n + 1 - k]
		if not u.dead then
			u.age, u.atk, u.hurt = u.age + DT, u.atk + DT, u.hurt + DT
			u.cd, u.slow = u.cd - DT, u.slow - DT
			if u.life then
				u.life = u.life - DT
				if u.life <= 0 then if u.kind == "bomb" then self:ring(u) else self:kill(u) end end
			end
			if u.froze > 0 then u.froze = u.froze - DT
			elseif u.bubble > 0 then
				u.bubble = u.bubble - DT
				u.vx, u.vy = u.vx * 0.97, (150 - u.y) * 1.6
			elseif u.stun > 0 then u.stun = u.stun - DT if not u.air then u.vx = u.vx * 0.94 end if u.kind == "bomb" then ACT.bomb(self, u) end
			elseif not u.dead then ACT[u.kind](self, u) end
		end
	end
	for k = 1, n do
		local u = U[k]
		if not u.dead then
			local gs = u.air and u.d.gs or 1
			if u.kind ~= "fly" or u.stun > 0 or u.froze > 0 or u.age < 0.5 then if u.bubble <= 0 and not u.back then u.vy = u.vy - G * gs * self.g * DT end end
			if self.gust ~= 0 and u.air and u.kind ~= "spot" then u.vx = u.vx + self.gust * 420 * DT / (0.5 + u.m * 0.3) end
			if u.zone == "belt" and not u.air and u.kind ~= "fly" then u.x = u.x + self.belt * 62 * DT end
			u.vx = max(-2400, min(2400, u.vx))
			u.x, u.y = u.x + u.vx * DT, u.y + u.vy * DT
			if u.kind == "roll" or u.kind == "bomb" then u.ang = u.ang - u.vx * DT / u.r
			elseif u.air and u.kind == "walk" then u.ang = u.ang + u.w * DT
			else u.ang = u.ang * 0.8 end
		end
	end
	for i = 1, n - 1 do
		local a = U[i]
		if not a.dead then for j = i + 1, n do if not U[j].dead then self:pair(a, U[j]) end end end
	end
	for k = 1, n do if not U[k].dead then self:walls(U[k]) end end
	local w = 0
	for k = 1, #U do local u = U[k] if not u.dead then w = w + 1 U[w] = u end end
	for k = #U, w + 1, -1 do U[k] = nil end
end

--- Время вышло: больше этажей — победа, поровну — до первого выбитого, потом по здоровью башни.
function B:timeout()
	local a, c = self.sides[1], self.sides[2]
	if self.extra then
		local x, y = a.hp / a.full, c.hp / c.full
		self:finish(abs(x - y) < 0.01 and 0 or x > y and 1 or 2, "hp")
	elseif a.discs ~= c.discs then self:finish(a.discs > c.discs and 1 or 2, "time")
	else self.extra, self.left = true, M.EXTRA self:emit("extra", M.W / 2, 400) end
end

return M

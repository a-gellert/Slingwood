-- Жизнь за полем боя: у каждой арены свои обитатели. Избушка ходит, мельница крутится, дракон щёлкает челюстью.
-- Все видят бой: глаза следят за бойцами, от взрывов и выбитых этажей пугаются. На правила боя это не влияет.
local LP = require("app.life_parts")
local M = {}
local v3, v4 = vmath.vector3, vmath.vector4
local sin, cos, abs, min, max, rnd, pi = math.sin, math.cos, math.abs, math.min, math.max, math.random, math.pi
local K, back, art, night -- K: рисовальные приёмы из app/forest.lua
local live, jolts, t = {}, {}, 0
local heat, look, looky, seen = 0, 960, 200, nil -- heat: испуг 0..1, look: где идёт бой
local WHITE = v4(1, 1, 1, 1)

local function add(q) live[#live + 1] = q return q end
local function mul(c, k, a) return v4(c.x * k, c.y * k, c.z * k, a or c.w) end
local function ease(k) k = max(0, min(1, k)) return k * k * (3 - 2 * k) end
--- Часть снимка на своём месте. h: узел в точке, вокруг которой она крутится, n: сама картинка.
local function piece(name, parent, x, y, color)
	local q = LP[art][name]
	local h = K.hold(parent or back, x or q.px, y or q.py)
	return { h = h, n = K.img(h, "leaf", q.x - q.px, q.y - q.py, q.w, q.h, color or night, "life_" .. name), x = x or q.px, y = y or q.py, q = q }
end
local function spots(name) return LP[art].spots[name] or {} end
--- Прозрачное окно: всё, что внутри и ниже y, не видно (вода, могила).
local function window(x, y, w, h)
	local n = gui.new_box_node(v3(x, y + h / 2, 0), v3(w, h, 0))
	gui.set_clipping_mode(n, gui.CLIPPING_MODE_STENCIL)
	gui.set_clipping_visible(n, false)
	gui.set_parent(n, back, false)
	return K.hold(n, -x, -y - h / 2)
end
--- Качнуть всё, что стоит рядом с x.
local function jolt(x, k) jolts[#jolts + 1] = { x = x, k = k } end
--- Пружина: q.a угол, q.v скорость. Толчки берёт из jolts.
local function spring(q, dt, x, hard, damp, wide)
	for _, j in ipairs(jolts) do local d = x - j.x q.v = (q.v or 0) + j.k * (d < 0 and 1 or -1) * math.exp(-abs(d) / (wide or 420)) end
	q.v = (q.v or 0) + (-(hard or 60) * (q.a or 0) - (damp or 3) * (q.v or 0)) * dt
	q.a = (q.a or 0) + q.v * dt
	return q.a
end
--- Раз в a..b секунд; испуг ускоряет.
local function every(q, dt, a, b, hot) q.wait = (q.wait or a * rnd() + 1) - dt * (1 + (hot or 0) * heat) if q.wait <= 0 then q.wait = a + (b - a) * rnd() return true end end

-- ================================================================== ОБЩЕЕ
local function clouds(color, y0, y1, a)
	for i = 1, 4 do
		local n = K.img(back, "leaf", 0, 0, 1300 + i * 160, 150 + i * 22, K.hex(color, 0), "mist")
		add({ x = i * 800 - 900, v = 7 + i * 4, step = function(q, dt)
			q.x = q.x + q.v * (1 + 3 * heat) * dt
			if q.x > 2700 then q.x = -800 end
			gui.set_position(n, v3(q.x, y0 + (y1 - y0) * i / 4 + 8 * sin(t * 0.2 + i), 0))
			gui.set_alpha(n, a * max(0, min(1, (q.x + 200) / 500, (2100 - q.x) / 500)))
		end })
	end
end
--- Стая. o: { key, n, size, color, y, v, every = {a, b}, flap }. Пролетает через экран, от испуга поднимается сразу.
local function flock(o)
	local birds, gone = {}, true
	add({ step = function(q, dt)
		if gone then
			if not (every(q, dt, o.every[1], o.every[2], 3)) then return end
			gone, q.dir = false, rnd() < 0.5 and 1 or -1
			q.x, q.y = q.dir > 0 and -160 or 2080, o.y + (rnd() - 0.5) * 120
			for i = 1, o.n do
				local v = K.unit(back, o.key, 2)
				K.paint(v, o.color)
				if v.orb then gui.set_enabled(v.orb, false) end
				local z = o.size * (0.7 + 0.5 * rnd())
				gui.set_scale(v.root, v3(z * q.dir, z, 1))
				birds[i] = { v = v, dx = -i * (46 + 30 * rnd()) * o.size, dy = (i % 2 == 0 and 1 or -1) * i * 15 * o.size * (0.6 + rnd()), ph = rnd() * 6 }
			end
		end
		q.x = q.x + q.dir * o.v * (1 + 0.8 * heat) * dt
		local far = true
		for _, b in ipairs(birds) do
			local x, y = q.x + b.dx * q.dir, q.y + b.dy + 16 * sin(t * 1.3 + b.ph) + 40 * sin(q.x * 0.003)
			gui.set_position(b.v.root, v3(x, y, 0))
			local a = sin(t * o.flap + b.ph)
			K.rot(b.v.p.wing, 34 * a)
			if b.v.p.wingb then K.rot(b.v.p.wingb, 34 * a - 74) end
			if x > -200 and x < 2120 then far = false end
		end
		if far and (q.dir > 0 and q.x > 2100 or q.dir < 0 and q.x < -180) then for _, b in ipairs(birds) do gui.delete_node(b.v.root) end birds, gone = {}, true end
	end })
end
--- Кружат над одним местом. От взрыва разлетаются шире.
local function circling(key, n, cx, cy, rx, ry, size, color)
	for i = 1, n do
		local v = K.unit(back, key, 2)
		K.paint(v, color)
		local ph, k, r = i * 6.28 / n + rnd(), 0.32 + 0.16 * rnd(), 0.6 + 0.6 * rnd()
		add({ step = function(q, dt)
			q.p = (q.p or ph) + k * (1 + 1.5 * heat) * dt
			local wide = r * (1 + 0.9 * heat)
			local depth = 0.75 + 0.3 * sin(q.p)
			gui.set_position(v.root, v3(cx + rx * wide * cos(q.p), cy + ry * wide * sin(q.p) + 9 * sin(t * 1.7 + ph), 0))
			gui.set_scale(v.root, v3(size * depth * (sin(q.p) > 0 and -1 or 1), size * depth, 1))
			K.rot(v.p.wing, sin(t * 0.7 + ph) > 0.2 and 6 * sin(t * 2) or 34 * sin(t * 10 + ph))
		end })
	end
end
--- Дракон летит через небо раз в a..b секунд.
local function dragon(y, a, b, color, size)
	local d
	add({ wait = a * 0.45, step = function(q, dt)
		if not d then
			if not every(q, dt, a, b, 2) then return end
			d = K.unit(back, "flyer", 2)
			K.paint(d, color)
			q.k, q.dir = 0, rnd() < 0.5 and 1 or -1
		end
		q.k = q.k + dt * 0.075 * (1 + heat)
		local z = size * (1 + 0.26 * sin(q.k * pi))
		gui.set_position(d.root, v3(q.dir > 0 and -220 + 2360 * q.k or 2140 - 2360 * q.k, y + 90 * sin(q.k * 5), 0))
		gui.set_scale(d.root, v3(z * q.dir, z, 1))
		local w = sin(t * 4.2)
		K.rot(d.p.wing, w * 36) K.rot(d.p.wingb, w * 36 - 74) K.rot(d.root, 8 * cos(q.k * 5) * q.dir)
		if q.k >= 1 then gui.delete_node(d.root) d = nil end
	end })
end
--- Медуза плывёт по воздуху грота.
local function jelly(i, y, z)
	local j = piece("jelly", nil, (300 + i * 330) % 2100, y)
	local l = K.light(j.h, 0, 6, 90, K.hex("6ad8ff"), 0.3)
	add({ x = j.x, y = j.y, step = function(q, dt)
		local beat = sin(t * 2.2 + i * 1.7)
		for _, b in ipairs(jolts) do q.vy = min(150, (q.vy or 0) + b.k * 1.1) end
		q.vy = (q.vy or 0) + ((j.y - q.y) * 0.5 - (q.vy or 0) * 1.1 + max(0, beat) * 26 - 8) * dt
		q.y, q.x = min(y + 260, q.y + q.vy * dt), q.x + (9 + i % 5 * 3) * dt
		if q.x > 2080 then q.x = -160 end
		gui.set_position(j.h, v3(q.x, q.y, 0))
		gui.set_scale(j.h, v3(z * (1 + 0.1 * beat), z * (1 - 0.09 * beat), 1))
		K.rot(j.h, 7 * sin(t * 0.8 + i) - 5)
		gui.set_alpha(j.n, 0.85) gui.set_alpha(l, 0.24 + 0.12 * beat + 0.2 * heat)
	end })
end
--- Прохожий вдалеке: тень в тумане. o: { key, size, color, y, x0, x1, v, every, eyes = {dx, dy, gap, цвет} }
local function walker(o)
	local v
	add({ step = function(q, dt)
		if not v then
			if not every(q, dt, o.every[1], o.every[2]) then return end
			v = K.unit(back, o.key, 2)
			if v.orb then gui.set_enabled(v.orb, false) end
			q.dir, q.stop = rnd() < 0.5 and 1 or -1, 0
			q.x, q.pause = q.dir > 0 and o.x0 or o.x1, o.x0 + (o.x1 - o.x0) * (0.3 + 0.4 * rnd())
			gui.set_scale(v.root, v3(o.size * q.dir, o.size, 1))
			if o.eyes then q.eye = {} for i = 1, 2 do q.eye[i] = K.light(v.body, o.eyes[1] + (i - 1.5) * o.eyes[3], o.eyes[2], 9, K.hex(o.eyes[4]), 0) end end
		end
		-- посередине пути останавливается и смотрит на бой
		if (q.x - q.pause) * q.dir > 0 and q.stop < 3.4 then q.stop = q.stop + dt end
		local go = q.stop > 0 and q.stop < 3.4 and 0 or 1
		q.x = q.x + q.dir * o.v * go * (1 + heat) * dt
		local k = min(1, abs(q.x - (q.dir > 0 and o.x0 or o.x1)) / 130, abs((q.dir > 0 and o.x1 or o.x0) - q.x) / 130)
		K.paint(v, o.color, o.color.w * k)
		gui.set_position(v.root, v3(q.x, o.y, 0))
		K.animate(v, { vx = o.v * 2.2 * go, vy = 0, air = false, atk = 9, cd = 9, life = 9, ang = 0, dir = q.dir }, dt)
		if q.eye then for _, n in ipairs(q.eye) do gui.set_alpha(n, k * (go == 0 and 0.95 or 0.25)) end end
		if (q.dir > 0 and q.x >= o.x1) or (q.dir < 0 and q.x <= o.x0) then gui.delete_node(v.root) v = nil end
	end })
end
--- Глаз, который следит за боем и моргает. at(): где он сейчас, open(): насколько раскрыт.
local function eye(parent, x, y, r, color, reach)
	local halo, dot = K.light(parent, x, y, r * 3.4, K.hex(color), 0.35), K.light(parent, x, y, r, K.hex(color), 1)
	local core = K.light(parent, x, y, r * 0.5, WHITE, 1)
	return function(k, ax, ay)
		local dx, dy = max(-1, min(1, (look - ax) / 700)) * reach, max(-0.6, min(1, (looky - ay) / 500)) * reach * 0.6
		for i, n in ipairs({ halo, dot, core }) do
			if i > 1 then gui.set_position(n, v3(x + dx, y + dy, 0)) end
			gui.set_scale(n, v3(1, max(0.02, k), 1))
		end
		gui.set_alpha(halo, 0.35 * k * (0.9 + 0.15 * sin(t * 5)))
	end
end
local function blink(q, dt) q.lid = (q.lid or 2) - dt if q.lid < -0.14 then q.lid = 1.6 + 4 * rnd() end return q.lid < 0 and 0.05 or 1 end
local function puff(x, y, o) o.on = back K.part("puff", x, y, o) end
local function glow(x, y, o) o.on, o.add = back, true K.part("glow", x, y, o) end

local SCENE = {}
-- ============================================================= ТЁМНЫЙ ЛЕС
function SCENE.forest()
	clouds("a8c8b8", 590, 820, 0.2)
	walker({ key = "giant", size = 2.1, color = v4(0.22, 0.36, 0.37, 0.84), y = 178, x0 = 380, x1 = 1180, v = 34, every = { 9, 22 }, eyes = { 14, 64, 17, "ffd070" } })
	flock({ key = "glider", n = 6, size = 0.75, color = v4(0.1, 0.16, 0.18, 0.85), y = 640, v = 150, every = { 10, 24 }, flap = 11 })
	-- баба-яга летит мимо луны
	local yg = piece("yaga")
	gui.set_enabled(yg.h, false)
	add({ wait = 7, step = function(q, dt)
		if not q.dir then
			if not every(q, dt, 18, 34, 2) then return end
			q.dir, q.k, q.y, q.z = rnd() < 0.6 and 1 or -1, 0, 600 + 90 * rnd(), 0.5 + 0.25 * rnd()
			gui.set_enabled(yg.h, true)
		end
		q.k = q.k + dt * (0.1 + 0.05 * heat)
		local x = q.dir > 0 and -200 + 2320 * q.k or 2120 - 2320 * q.k
		local y = q.y + 70 * sin(q.k * pi) + 16 * sin(t * 2.1)
		gui.set_position(yg.h, v3(x, y, 0))
		gui.set_scale(yg.h, v3(q.z * q.dir, q.z, 1))
		K.rot(yg.h, 5 * sin(t * 2.1 + 1) * q.dir)
		if rnd() < dt * 26 then glow(x - q.dir * 88 * q.z, y - 40 * q.z, { v = 36, size = 13, life = 1.1, color = K.hex(rnd() < 0.5 and "8fffc8" or "ffd070", 0.9), g = -60 }) end
		if q.k >= 1 then q.dir = nil gui.set_enabled(yg.h, false) end
	end })
	-- глаза в темноте между деревьями
	for i, e in ipairs({ { 292, 330 }, { 1560, 230 }, { 1690, 420 }, { 1092, 118 }, { 168, 210 } }) do
		local a, b = K.light(back, e[1] - 9, e[2], 9, K.hex("ffe070"), 0), K.light(back, e[1] + 9, e[2], 9, K.hex("ffe070"), 0)
		add({ on = -i * 2, step = function(q, dt)
			q.on = q.on - dt
			if q.on < -5 - i then q.on = 2.5 + 3 * rnd() end
			local k = (heat > 0.5 and 1 or q.on > 0 and min(1, q.on * 3) or 0) * blink(q, dt)
			for _, n in ipairs({ a, b }) do gui.set_alpha(n, 0.95 * k) gui.set_scale(n, v3(1, max(0.1, k), 1)) end
		end })
	end
	-- руны на камнях вспыхивают по очереди
	for i, p in ipairs(spots("rune")) do
		local n = K.light(back, p[1], p[2], 74, K.hex("4fe0c0"), 0.2)
		add({ step = function() gui.set_alpha(n, 0.14 + 0.32 * max(0, sin(t * 1.1 - i * 1.3)) ^ 4 + 0.6 * heat) end })
	end
	-- избушка на курьих ножках
	local g = K.hold(back)
	local far, hut, near = piece("hutb", g), piece("hut", g), piece("hutf", g)
	gui.set_color(far.n, mul(night, 0.72))
	local W = {}
	for i, p in ipairs(spots("window")) do W[i] = K.light(hut.h, p[1] - hut.x, p[2] - hut.y, i == 1 and 190 or 60, K.hex("ff9a3a"), 0.3) end
	local ch = spots("chimney")[1]
	add({ x = 0, y = 0, vy = 0, to = 0, w = 0, step = function(q, dt)
		if abs(q.to - q.x) < 4 and every(q, dt, 5, 12, 2) then q.to = -290 + 400 * rnd() end
		for _, j in ipairs(jolts) do if j.k > 60 and q.y == 0 then q.vy = 250 + min(260, j.k * 1.6) end end
		q.vy = q.vy - 1300 * dt
		q.y = q.y + q.vy * dt
		if q.y <= 0 then
			if q.vy < -200 then q.sv = -5 for _ = 1, 5 do puff(hut.x + q.x + (rnd() - 0.5) * 150, 72, { v = 60, size = 70, life = 0.9, color = v4(0.42, 0.5, 0.44, 0.5), grow = 0.8 }) end end
			q.y, q.vy = 0, 0
		end
		local d = q.to - q.x
		local go = abs(d) > 4 and q.y == 0 and min(1, abs(d) / 60) or 0
		q.x = q.x + (d > 0 and 1 or -1) * 46 * go * dt
		q.w = q.w + dt * 5 * go
		q.sv = (q.sv or 0) + (-150 * (q.s or 0) - 9 * (q.sv or 0)) * dt
		q.s = (q.s or 0) + q.sv * dt
		local bob = abs(sin(q.w)) * 9 * go
		gui.set_position(g, v3(q.x, q.y, 0))
		gui.set_position(hut.h, v3(hut.x, hut.y + bob + 1.6 * sin(t * 1.3), 0))
		gui.set_scale(hut.h, v3(1 - q.s * 0.4, 1 + q.s * 0.6, 1))
		K.rot(hut.h, 2.6 * sin(q.w) * go + 0.8 * sin(t * 0.9) + (q.y > 0 and 3 * sin(t * 20) or 0))
		local a = 24 * sin(q.w) * go
		K.rot(near.h, q.y > 0 and 16 or a) K.rot(far.h, q.y > 0 and -16 or -a)
		gui.set_position(near.h, v3(near.x, near.y + max(0, cos(q.w)) * 9 * go, 0)) gui.set_position(far.h, v3(far.x, far.y + max(0, -cos(q.w)) * 9 * go, 0))
		for i, n in ipairs(W) do gui.set_alpha(n, 0.26 + 0.06 * sin(t * 8 + i) + 0.05 * sin(t * 19) + 0.2 * heat) end
		if rnd() < dt * (3 + 6 * heat) then puff(ch[1] + q.x, ch[2] + q.y + bob, { v = 34, size = 54, life = 2.6, color = v4(0.5, 0.6, 0.56, 0.4), dir = 1.9, arc = 0.5, grow = 1.3, spin = 40 }) end
	end })
end

-- =========================================================== ГРИБНОЙ ГРОТ
function SCENE.grotto()
	clouds("8ad0d0", 560, 760, 0.16)
	flock({ key = "flyer", n = 7, size = 0.42, color = v4(0.05, 0.1, 0.16, 0.95), y = 590, v = 190, every = { 8, 18 }, flap = 14 })
	local function cap(i)
		local p = piece("cap" .. i)
		local z = p.q.h / 700
		add({ a = 0, step = function(q, dt)
			local a = spring(q, dt, p.x, 34, 1.7, 700)
			q.pv = (q.pv or 0) + (-90 * (q.p or 0) - 5 * (q.pv or 0) - abs(q.v) * 0.05) * dt
			q.p = (q.p or 0) + q.pv * dt
			K.rot(p.h, 0.9 * sin(t * 0.7 + i * 1.9) + max(-9, min(9, a * 0.35)))
			local b = 0.012 * sin(t * 1.5 + i) + max(-0.08, min(0.08, q.p))
			gui.set_scale(p.h, v3(1 - b * 0.6, 1 + b, 1))
			if rnd() < dt * (0.5 + 3 * heat) then glow(p.q.x + (rnd() - 0.5) * p.q.w * 0.7, p.q.y + p.q.h * 0.28, { v = 26, size = 12 + 8 * z, life = 3.4, color = K.hex(({ "7ab8ff", "b088ff", "b088ff", "7affd8", "7ab8ff", "7affd8" })[i], 0.8), dir = -1.57, arc = 1.6, g = -8 }) end
		end })
	end
	cap(6) cap(5) cap(2) cap(4)
	-- каменный лик
	local f = piece("face", nil, nil, nil, mul(night, 1.7))
	local E = {}
	for i, p in ipairs(spots("eye")) do E[i] = eye(f.h, p[1] - f.x, p[2] - f.y, 17, "7affd8", 11) end
	add({ step = function(q, dt)
		for _, j in ipairs(jolts) do
			q.hit = min(1.4, (q.hit or 0) + j.k / 160)
			if j.k > 90 then for _ = 1, 9 do puff(f.x + (rnd() - 0.5) * 260, 460 + rnd() * 30, { v = 40, size = 52, life = 1.5, color = v4(0.3, 0.42, 0.46, 0.55), g = -260, grow = 0.6 }) end end
		end
		q.hit = max(0, (q.hit or 0) - dt * 1.5)
		local wide = seen and seen.next_event < 2.5 and 1.45 or 1 -- ждёт котёл: глаза раскрываются
		q.up = (q.up or 0) + ((wide > 1 and 26 or 0) - (q.up or 0)) * min(1, dt * 3)
		gui.set_position(f.h, v3(f.x + 7 * sin(t * 46) * q.hit, f.y + 5 * sin(t * 0.6) + q.up, 0))
		K.rot(f.h, 1.4 * sin(t * 0.43) - max(-1, min(1, (look - f.x) / 700)) * 2.2)
		local k = blink(q, dt) * (q.hit > 0.7 and 0.3 or wide)
		for i = 1, 2 do E[i](k, f.x, f.y + 200) end
	end })
	-- медузы плывут по воздуху
	for i = 1, 4 do jelly(i, 420 + (i % 2) * 130, 0.55 + 0.17 * i) end
	cap(1) cap(3)
	-- улитка ползёт вдоль грота, от грохота замирает
	local s = piece("snail", nil, 500)
	local sh = K.light(s.h, -20, 86, 90, K.hex("7affd8"), 0.3)
	add({ x = 500, still = 0, step = function(q, dt)
		if #jolts > 0 then q.still = 2.2 end
		q.still = max(0, q.still - dt)
		local go = q.still > 0 and 0 or 1
		q.x = q.x + 15 * go * dt
		if q.x > 2060 then q.x = -140 end
		q.sq = (q.sq or 0) + ((1 - go) - (q.sq or 0)) * min(1, dt * 9)
		local a = 0.05 * sin(t * 2.6) * go
		gui.set_position(s.h, v3(q.x, s.y, 0))
		gui.set_scale(s.h, v3((1 + a) * (1 - 0.14 * q.sq), (1 - a * 0.5) * (1 - 0.06 * q.sq), 1))
		gui.set_alpha(sh, 0.22 + 0.1 * sin(t * 1.9))
	end })
	-- капель со сталактитов
	add({ step = function(q, dt) if every(q, dt, 0.4, 1.3, 2) then K.part("drop", 150 + rnd() * 1620, 690, { on = back, v = 5, size = 11, life = 1.1, color = K.hex("a8f0f0", 0.8), g = -900, floor = false }) end end })
end

-- ========================================================= ЛЕДЯНОЙ ПЕРЕВАЛ
function SCENE.pass()
	for i = 1, 6 do -- сияние
		local n = K.img(back, "ray", 0, 760, 330, 620, K.hex(i % 3 == 0 and "a878ff" or i % 2 == 0 and "5affc0" or "4fd0ff", 0))
		gui.set_blend_mode(n, gui.BLEND_ADD)
		add({ step = function()
			gui.set_position(n, v3(160 + i * 260 + 90 * sin(t * 0.17 + i), 740 + 30 * sin(t * 0.3 + i * 2), 0))
			K.rot(n, 180 + 14 * sin(t * 0.23 + i * 1.3))
			gui.set_alpha(n, 0.1 + 0.09 * sin(t * 0.5 + i * 1.7) + 0.12 * heat)
		end })
	end
	clouds("c8dcf0", 600, 800, 0.2)
	add({ step = function(q, dt) -- падающая звезда
		if every(q, dt, 7, 16) then K.part("ray", 300 + rnd() * 1200, 830, { on = back, add = true, v = 900, size = 16, flat = 7, life = 0.7, color = v4(1, 1, 1, 0.9), dir = -0.5, arc = 0.3, lie = true }) end
	end })
	dragon(640, 20, 36, v4(0.13, 0.2, 0.32, 0.9), 1.15) -- облетает свои горы
	-- мамонты бредут через снега
	for i = 1, 2 do
		local g, z = K.hold(back), i == 1 and 1 or 0.62
		local tint = mul(night, 0.8)
		local L = {}
		for k, o in ipairs({ { "mamf", 22 }, { "mamr", 22 } }) do L[k] = piece(o[1], g, LP.pass[o[1]].px + o[2], nil, mul(night, 0.55)) end
		local b = piece("mamb", g, nil, nil, tint)
		for k, n in ipairs({ "mamf", "mamr" }) do L[k + 2] = piece(n, g, nil, nil, tint) end
		add({ x = i == 1 and -330 or -40, step = function(q, dt)
			local go = heat > 0.6 and 1.9 or 1
			q.x = q.x + 17 * go * dt
			if q.x > 1200 then q.x = -900 end
			q.w = (q.w or i * 2) + dt * 1.9 * go
			gui.set_position(g, v3(b.x * (1 - z) + q.x, 104 * (1 - z), 0))
			gui.set_scale(g, v3(z, z, 1))
			for k = 1, 4 do local a = q.w + ({ 0, pi, pi, 0 })[k] K.rot(L[k].h, 17 * sin(a)) gui.set_position(L[k].h, v3(L[k].x, L[k].y + 7 * max(0, cos(a)), 0)) end
			gui.set_position(b.h, v3(b.x, b.y + 3 * abs(sin(q.w)), 0))
			K.rot(b.h, 1.2 * sin(q.w))
			if rnd() < dt * 0.8 then puff(b.x + q.x + 190 * z, 250 * z, { v = 26, size = 40 * z, life = 1.6, color = v4(0.9, 0.95, 1, 0.4), dir = 0.2, arc = 0.5, grow = 1.2 }) end
		end })
	end
	-- окно заставы
	local w = spots("window")[1]
	local n = K.light(back, w[1], w[2], 110, K.hex("ffa040"), 0.3)
	add({ step = function() gui.set_alpha(n, 0.28 + 0.07 * sin(t * 7) + 0.05 * sin(t * 17)) end })
	-- череп дракона: дышит, щёлкает челюстью, в буран ревёт
	piece("jaw")
	local s = piece("skull")
	local e, m = spots("eye")[1], spots("mouth")[1]
	local see = eye(s.h, e[1] - s.x, e[2] - s.y, 20, "7ae0ff", 11)
	add({ a = 0, step = function(q, dt)
		local gust = seen and seen.gust or 0
		if every(q, dt, 9, 18, 3) then q.bite = 1 end
		if q.bite then q.bite = q.bite - dt * 1.1 if q.bite <= 0 then q.bite = nil end end
		local to = gust ~= 0 and -12 - 2 * sin(t * 26) or q.bite and q.bite > 0.25 and -11 or q.bite and 0.5 or -1.4 - 1.3 * sin(t * 1.1)
		local was = q.a
		q.a = q.a + (to - q.a) * min(1, dt * (q.bite and q.bite <= 0.25 and 34 or 6))
		if was < -4 and q.a >= -1.2 and q.bite then for i = 1, 6 do puff(950 + i * 40, 104, { v = 90, size = 60, life = 0.8, color = v4(0.9, 0.95, 1, 0.6), grow = 0.8, dir = 1.57, arc = 2.2 }) end end
		K.rot(s.h, q.a)
		see((gust ~= 0 and 1.3 or 1) * blink(q, dt), e[1], e[2])
		if gust ~= 0 or q.a < -7 then
			if rnd() < dt * 60 then puff(m[1] + 60, m[2] + 24, { v = 420, size = 74, life = 1, color = v4(0.8, 0.94, 1, 0.42), dir = 3.0, arc = 0.5, grow = 1.6, drag = 1.2 }) end
		elseif rnd() < dt * 3 then puff(m[1], m[2] + 10, { v = 50, size = 44, life = 1.5, color = v4(0.85, 0.95, 1, 0.35), dir = 2.8, arc = 0.6, grow = 1.4 }) end
	end })
end

-- ==================================================================== ТОПЬ
function SCENE.mire()
	clouds("c8c890", 580, 800, 0.18)
	flock({ key = "glider", n = 5, size = 0.7, color = v4(0.12, 0.16, 0.12, 0.85), y = 620, v = 120, every = { 9, 20 }, flap = 8 })
	walker({ key = "guard", size = 2.2, color = v4(0.26, 0.34, 0.22, 0.93), y = 210, x0 = 820, x1 = 1560, v = 22, every = { 12, 26 }, eyes = { 16, 30, 18, "c8ff7a" } })
	-- истукан всплывает посмотреть на бой
	local win = window(683, 44, 420, 460)
	local d = piece("idol", win)
	local E = {}
	for i, p in ipairs(spots("eye")) do E[i] = eye(d.h, p[1] - d.x, p[2] - d.y, 11, "c8ff7a", 7) end
	-- у воды туман и рябь: срез снизу не виден
	local fog = {}
	for i = 1, 4 do fog[i] = K.img(back, "leaf", 683, 66, 380 - i * 20, 74, K.hex(i % 2 == 0 and "5c6e4a" or "71825a", 0), "mist") end
	local wave = {}
	for i = 1, 3 do wave[i] = K.img(back, "glow", 683, 44 - i * 4, 300 + i * 60, 17, K.hex("d8e8a8", 0)) end
	add({ up = 0, to = 0, wait = 2.5, step = function(q, dt)
		if every(q, dt, 6, 13, 4) then q.to = q.to > 0.5 and 0 or 1 end
		if heat > 0.6 then q.to = 1 end
		local go = q.to - q.up
		q.up = q.up + max(-0.35, min(0.55, go * 2)) * dt
		gui.set_position(d.h, v3(d.x, d.y - 10 - 165 * (1 - ease(q.up)) + 4 * sin(t * 1.1), 0))
		K.rot(d.h, 2 * sin(t * 0.7))
		local k = q.up > 0.6 and blink(q, dt) or 0.02
		for i = 1, 2 do E[i](k, d.x, d.y + 110) end
		local wet = min(1, q.up * 4)
		for i, n in ipairs(fog) do gui.set_alpha(n, 0.95 * wet) gui.set_position(n, v3(683 + 26 * sin(t * 0.5 + i * 1.6), 46 + i * 4 + 2 * sin(t * 0.9 + i), 0)) end
		for i, n in ipairs(wave) do local z = (t * 0.35 + i / 3) % 1 gui.set_alpha(n, 0.5 * wet * (1 - z)) gui.set_scale(n, v3(0.75 + 0.6 * z, 0.8 + 0.4 * z, 1)) end
		if abs(go) > 0.1 and rnd() < dt * 16 then K.part("bubble", d.x + (rnd() - 0.5) * 200, 64, { on = back, v = 30, size = 20, life = 0.7, color = K.hex("c8e0a0", 0.7), dir = 1.57, arc = 1 }) end
	end })
	-- блуждающие огни
	for i = 1, 6 do
		local n = K.light(back, 0, 0, 26, K.hex(i % 2 == 0 and "8affc0" or "c8ff7a"), 0.8)
		add({ step = function()
			local c = 960 + 620 * sin(t * 0.09)
			gui.set_position(n, v3(c + 90 * sin(t * 0.7 + i * 1.05) + 40 * sin(t * 1.9 + i), 170 + 60 * sin(t * 1.1 + i * 2.1) + i * 12 + 60 * heat, 0))
			gui.set_alpha(n, 0.5 + 0.4 * sin(t * 3 + i * 2))
		end })
	end
	-- паромщик
	local b = piece("boat")
	local p = spots("boatlamp")[1]
	local l = K.light(b.h, p[1] - b.x, p[2] - b.y, 110, K.hex("ffb04a"), 0.5)
	local tail = K.img(b.h, "glow", 0, -4, 330, 12, K.hex("e8f0b0", 0.35))
	add({ x = 760, dir = 1, a = 0, step = function(q, dt)
		q.x = q.x + q.dir * 30 * dt
		if q.x > 2200 or q.x < -280 then q.dir = -q.dir end
		local a = spring(q, dt, q.x, 26, 1.1, 600)
		gui.set_position(b.h, v3(q.x, b.y - 2 + 4 * sin(t * 1.2), 0))
		gui.set_scale(b.h, v3(q.dir, 1, 1))
		K.rot(b.h, 2.4 * sin(t * 0.9) + max(-9, min(9, a * 0.3)))
		gui.set_alpha(l, 0.42 + 0.08 * sin(t * 9)) gui.set_alpha(tail, 0.25 + 0.12 * sin(t * 2))
		if rnd() < dt * 3 then glow(q.x + (rnd() - 0.5) * 240, b.y - 4, { v = 10, size = 46, flat = 0.16, life = 1.6, color = K.hex("e8f0b0", 0.4), grow = 1.4 }) end
	end })
	-- фонари на крюках
	for i, h in ipairs(spots("hook")) do
		local f = piece("lamp", nil, h[1], h[2])
		local g = K.light(f.h, 0, -40, 135, K.hex("ffb04a"), 0.3)
		add({ step = function(q, dt)
			local a = spring(q, dt, f.x, 22, 0.8, 500)
			K.rot(f.h, 5 * sin(t * 1.3 + i * 2) + max(-34, min(34, a)))
			gui.set_alpha(g, 0.27 + 0.05 * sin(t * 9 + i * 2) + 0.05 * sin(t * 21 + i))
		end })
	end
	-- из воды выпрыгивает жаба
	local toad
	add({ step = function(q, dt)
		if not toad then
			if not every(q, dt, 5, 12, 3) then return end
			toad = K.unit(window(960, 58, 1900, 700), "jumper", 2)
			K.paint(toad, v4(0.36, 0.42, 0.3, 1))
			q.x, q.y, q.vy, q.dir = 420 + rnd() * 1080, 30, 520 + 120 * rnd(), rnd() < 0.5 and 1 or -1
			q.splash = nil
			for _ = 1, 8 do K.part("drop", q.x, 62, { on = back, v = 230, size = 12, life = 0.8, color = K.hex("c8e0a0", 0.8), g = -900, dir = 1.57, arc = 1.6 }) end
		end
		q.vy, q.x = q.vy - 900 * dt, q.x + q.dir * 120 * dt
		q.y = q.y + q.vy * dt
		gui.set_position(toad.root, v3(q.x, q.y, 0))
		gui.set_scale(toad.root, v3(0.85 * q.dir, 0.85, 1))
		K.animate(toad, { vx = 120, vy = q.vy, air = true, atk = 9, cd = 9, life = 9, ang = 0, dir = q.dir }, dt)
		if q.y < 58 and q.vy < 0 and not q.splash then q.splash = true for _ = 1, 10 do K.part("drop", q.x, 62, { on = back, v = 260, size = 13, life = 0.8, color = K.hex("c8e0a0", 0.8), g = -900, dir = 1.57, arc = 1.8 }) end end
		if q.y < -40 then gui.delete_node(gui.get_parent(gui.get_parent(toad.root))) toad = nil end
	end })
end

-- ========================================================= СТАРАЯ МЕЛЬНИЦА
function SCENE.mill()
	clouds("e0b8a0", 590, 810, 0.2)
	circling("glider", 6, 1330, 700, 330, 60, 0.62, v4(0.13, 0.09, 0.13, 0.95))
	walker({ key = "brute", size = 1.75, color = v4(0.34, 0.23, 0.25, 0.93), y = 176, x0 = 860, x1 = 1230, v = 26, every = { 6, 15 }, eyes = { 14, 12, 14, "ffb060" } })
	walker({ key = "bank", size = 1.2, color = v4(0.34, 0.23, 0.25, 0.93), y = 130, x0 = 120, x1 = 560, v = 30, every = { 8, 18 } })
	local W = {}
	for i, p in ipairs(spots("window")) do W[i] = K.light(back, p[1], p[2], ({ 230, 120, 100 })[i], K.hex("ff8a2a"), 0.3) end
	-- тень мельника ходит за окном
	local p = spots("window")[1]
	local man = K.img(back, "shadow", p[1], p[2] - 6, 24, 62, v4(1, 1, 1, 0))
	add({ step = function(q, dt)
		if not q.k then if every(q, dt, 3, 8) then q.k, q.dir = 0, rnd() < 0.5 and 1 or -1 end return end
		q.k = q.k + dt * 0.4
		gui.set_position(man, v3(p[1] + q.dir * (q.k - 0.5) * 34, p[2] - 8 + 2 * abs(sin(q.k * 14)), 0))
		gui.set_alpha(man, 0.95 * min(1, 5 * q.k, 5 * (1 - q.k)))
		if q.k >= 1 then q.k = nil gui.set_alpha(man, 0) end
	end })
	-- шестерни сцеплены, крылья крутятся в ту же сторону, что и катки на поле
	local G = { { piece("gear2"), -8.6 / 6.6 }, { piece("gear3"), -8.6 / 5 }, { piece("gear1"), 1 } }
	local s = piece("sails")
	add({ v = 26, a = 0, step = function(q, dt)
		local dir = seen and seen.belt or 1
		q.v = q.v + (-dir * (24 + 70 * heat) - q.v) * min(1, dt * 1.3)
		q.a = q.a + q.v * dt
		K.rot(s.h, q.a)
		for _, g in ipairs(G) do K.rot(g[1].h, q.a * 1.5 * g[2]) end
		for i, n in ipairs(W) do gui.set_alpha(n, 0.26 + 0.07 * sin(t * 8 + i * 2) + 0.05 * sin(t * 19 + i) + 0.25 * heat) end
		if abs(q.v) > 45 and rnd() < dt * 30 then glow(560 + rnd() * 30, 290, { v = 220, size = 12, life = 0.6, color = K.hex("ffb050"), g = -500 }) end
	end })
end

-- =================================================================== КУРГАН
function SCENE.barrow()
	clouds("e0a0a0", 600, 830, 0.2)
	circling("glider", 11, 700, 560, 300, 130, 0.5, v4(0.11, 0.06, 0.1, 0.95))
	walker({ key = "giant", size = 2.3, color = v4(0.27, 0.13, 0.22, 0.93), y = 220, x0 = 900, x1 = 1560, v = 24, every = { 12, 24 }, eyes = { 14, 64, 17, "ff6a4a" } })
	-- зарницы: мягкие, не чаще раза в несколько секунд
	local bolt = K.light(back, 960, 760, 900, K.hex("d8b0ff"), 0)
	add({ wait = 8, step = function(q, dt)
		if every(q, dt, 12, 26, 1) then q.f = 1 gui.set_position(bolt, v3(300 + rnd() * 1300, 700, 0)) end
		q.f = max(0, (q.f or 0) - dt * 1.1)
		gui.set_alpha(bolt, 0.3 * q.f * (0.6 + 0.4 * sin(q.f * 11)))
	end })
	-- врата с огнём, оттуда выходят призраки
	local g = spots("gate")[1]
	local fire = K.light(back, g[1], g[2] + 78, 210, K.hex("ff5a3a"), 0.3)
	local whirl = {}
	for i = 1, 3 do whirl[i] = K.img(back, "puff", g[1], g[2] + 100, 150 + i * 26, 150 + i * 26, K.hex(i == 2 and "ffb060" or "ff4a2a", 0.3)) gui.set_blend_mode(whirl[i], gui.BLEND_ADD) end
	add({ step = function(_, dt)
		gui.set_alpha(fire, 0.27 + 0.07 * sin(t * 8) + 0.05 * sin(t * 19) + 0.3 * heat)
		for i, n in ipairs(whirl) do K.rot(n, t * (60 + 30 * i) * (i % 2 == 0 and -1 or 1)) gui.set_alpha(n, 0.2 + 0.08 * sin(t * 3 + i) + 0.2 * heat) end
		if rnd() < dt * (14 + 30 * heat) then glow(g[1] + (rnd() - 0.5) * 120, g[2] + 40 + rnd() * 60, { v = 90, size = 20, life = 1, color = K.hex(rnd() < 0.5 and "ff6a2a" or "ffb050", 0.8), dir = 1.57, arc = 0.8, grow = -0.5 }) end
	end })
	for i = 1, 3 do
		local h = piece("ghost", nil, nil, nil, v4(0.85, 0.95, 1, 0))
		local l = K.light(h.h, 0, 40, 130, K.hex("a0c8ff"), 0)
		add({ wait = i * 5, step = function(q, dt)
			if not q.k then
				if not every(q, dt, 6, 15, 4) then return end
				q.k, q.dir, q.top = 0, rnd() < 0.65 and 1 or -1, 380 + 240 * rnd()
			end
			q.k = q.k + dt * (0.085 + 0.05 * heat)
			local out = ease(q.k * 5)
			local x = g[1] + q.dir * (q.dir > 0 and 1250 or 620) * max(0, q.k - 0.06)
			local y = g[2] + 100 + (q.top - 100) * ease(q.k * 2.2) + 30 * sin(t * 1.4 + i * 2)
			local z = 0.2 + 0.55 * out
			gui.set_position(h.h, v3(x, y, 0))
			gui.set_scale(h.h, v3(z * q.dir * (1 + 0.04 * sin(t * 3)), z, 1))
			K.rot(h.h, (6 * sin(t * 1.1 + i) - 6) * q.dir)
			local a = min(1, q.k * 7, (1 - q.k) * 4)
			gui.set_alpha(h.n, 0.62 * a) gui.set_alpha(l, 0.22 * a)
			if q.k >= 1 then q.k = nil gui.set_alpha(h.n, 0) gui.set_alpha(l, 0) end
		end })
	end
	-- клетка на виселице
	local c = piece("cage")
	add({ step = function(q, dt) K.rot(c.h, 8 * sin(t * 1.25) + max(-40, min(40, spring(q, dt, c.x, 18, 0.7, 600)))) end })
	-- костяные руки лезут из могил
	local win = window(960, 62, 2300, 420)
	for i, x in ipairs({ 330, 930, 1195, 1480 }) do
		local h = piece("hand", win, x)
		local z, dir = 0.62 + 0.12 * (i % 3), i % 2 == 0 and -1 or 1
		add({ up = 0, to = 0, step = function(q, dt)
			if every(q, dt, 4, 11, 4) then q.to = q.to > 0.5 and 0 or 0.6 + 0.4 * rnd() end
			if heat > 0.7 then q.to = 1 end
			q.up = q.up + max(-0.9, min(0.7, (q.to - q.up) * 3)) * dt
			gui.set_position(h.h, v3(x, 62 - 190 * z * (1 - ease(q.up)), 0))
			gui.set_scale(h.h, v3(z * dir * (1 + 0.05 * sin(t * 5 + i)), z, 1))
			K.rot(h.h, (9 + 8 * heat) * sin(t * (1.7 + 5 * heat) + i * 2))
			if abs(q.to - q.up) > 0.15 and rnd() < dt * 14 then K.part("chip", x + (rnd() - 0.5) * 40, 64, { on = back, v = 120, size = 12, life = 0.7, color = v4(0.3, 0.22, 0.2, 1), g = -600, dir = 1.57, arc = 1.4, spin = 400 }) end
		end })
	end
end

-- ============================================================ НЕБО НАД ПОЛЕМ
-- На вертикальном экране над боем остаётся высокая полоса неба. Там звёзды, облака и свои летуны.
local DARK = v4(0.06, 0.08, 0.12, 0.85)
local SKY = {
	forest = { "d8fff0", "8fc0b0", function(y) flock({ key = "glider", n = 7, size = 1.5, color = DARK, y = y(0.3), v = 170, every = { 5, 14 }, flap = 9 }) dragon(y(0.62), 12, 26, DARK, 2.2) end },
	grotto = { "7affd8", "4a90a0", function(y) for i = 1, 7 do jelly(i, y(0.12 * i), 1 + 0.35 * (i % 4)) end flock({ key = "flyer", n = 9, size = 0.8, color = DARK, y = y(0.5), v = 230, every = { 5, 12 }, flap = 13 }) end },
	pass = { "ffffff", "c8dcf0", function(y)
		dragon(y(0.45), 9, 20, v4(0.13, 0.2, 0.32, 0.9), 2.4)
		for i = 1, 6 do
			local n = K.img(back, "ray", 0, 0, 520, 1500, K.hex(i % 3 == 0 and "a878ff" or i % 2 == 0 and "5affc0" or "4fd0ff", 0))
			gui.set_blend_mode(n, gui.BLEND_ADD)
			add({ step = function()
				gui.set_position(n, v3(i * 280 + 120 * sin(t * 0.13 + i), y(0.5) + 60 * sin(t * 0.23 + i * 2), 0))
				K.rot(n, 180 + 16 * sin(t * 0.19 + i * 1.3))
				gui.set_alpha(n, 0.13 + 0.09 * sin(t * 0.45 + i * 1.7) + 0.1 * heat)
			end })
		end
	end },
	mire = { "e8ffb0", "a8b88c", function(y) flock({ key = "glider", n = 6, size = 1.4, color = DARK, y = y(0.35), v = 130, every = { 5, 14 }, flap = 7 }) flock({ key = "flyer", n = 3, size = 1.5, color = DARK, y = y(0.65), v = 160, every = { 9, 20 }, flap = 6 }) end },
	mill = { "ffe0b0", "c0a0a0", function(y) circling("glider", 7, 1100, y(0.3), 620, 200, 1.2, v4(0.13, 0.09, 0.13, 0.95)) flock({ key = "glider", n = 8, size = 1.3, color = DARK, y = y(0.62), v = 190, every = { 6, 15 }, flap = 10 }) end },
	barrow = { "ffc0b0", "a8809a", function(y) circling("glider", 9, 900, y(0.35), 700, 260, 1.15, v4(0.11, 0.06, 0.1, 0.95)) dragon(y(0.66), 12, 26, v4(0.12, 0.05, 0.09, 0.9), 2.3) end },
}
--- top: где кончается экран, c: цвет неба над снимком.
function M.sky(top, c)
	local q = SKY[art]
	local function y(k) return 980 + (top - 1180) * k end
	for i = 1, 14 do -- выше темнее
		local a = 900 + (top - 900) * i / 15
		local n = gui.new_box_node(v3(960, (a + top + 600) / 2, 0), v3(9000, top + 600 - a, 0))
		gui.set_color(n, v4(c[1] * 0.2, c[2] * 0.2, c[3] * 0.25, 0.075)) gui.set_parent(n, back, false)
	end
	for i = 1, 48 do
		local k = (i * 0.618) % 1
		local n = K.light(back, 1920 * ((i * 0.7549) % 1), 960 + (top - 960) * k, 8 + 9 * ((i * 0.37) % 1), K.hex(q[1]), 0)
		add({ step = function() gui.set_alpha(n, (0.3 + 0.6 * k) * (0.6 + 0.4 * sin(t * (0.8 + i % 5 * 0.4) + i * 2.3))) end })
	end
	q[3](y)
	for i = 1, 7 do
		local h = 240 + (i * 97) % 170
		local n = K.img(back, "leaf", 0, 0, 1500 + (i * 231) % 900, h, K.hex(q[2], 0.26), "mist")
		add({ x = (i * 811) % 2600 - 300, step = function(p, dt)
			p.x = p.x + (8 + i % 3 * 6) * (1 + 2 * heat) * dt
			if p.x > 3000 then p.x = -1080 end
			gui.set_position(n, v3(p.x, y((i - 0.6) / 7) + 14 * sin(t * 0.2 + i), 0))
			gui.set_alpha(n, 0.3 * max(0, min(1, (p.x + 1080) / 600, (3000 - p.x) / 600)))
		end })
	end
end

-- ==================================================================== СВЯЗЬ
--- Имена отдельных картинок арены: их качают и загружают вместе с ней.
function M.parts(name) local out = {} for k in pairs(LP[name] or {}) do if k ~= "spots" then out[#out + 1] = k end end table.sort(out) return out end
function M.build(name, parent, tools, color)
	K, back, art, night = tools, parent, name, color
	live, jolts, t, heat, seen = {}, {}, 0, 0, nil
	SCENE[name]()
end
--- Возвращает, насколько даль сдвинута вбок: чуть отстаёт от боя, и видна глубина.
local shift = 0
function M.update(B, dt)
	t, seen = t + dt, B
	heat = max(0, heat - dt * 0.32)
	local x, y, n = 0, 0, 0
	for _, q in ipairs(B and B.units or {}) do x, y, n = x + q.x, y + q.y, n + 1 end
	local k = min(1, dt * 2.5)
	look, looky = look + ((n > 0 and x / n or 960) - look) * k, looky + ((n > 0 and y / n or 200) - looky) * k
	local list = jolts
	for _, q in ipairs(live) do q.step(q, dt) end
	if jolts == list then jolts = {} end
	shift = shift + ((960 - look) * 0.03 - shift) * min(1, dt * 1.2)
	return shift
end
local FEAR = { boom = { 0.35, 70 }, ring = { 0.6, 130 }, disc = { 1, 190 }, freeze = { 0.2, 30 }, stomp = { 0.08, 24 }, boss = { 0.8, 120 }, bigbomb = { 0.2, 0 }, lowgrav = { 0.7, 40 }, trap = { 0.05, 16 }, boing = { 0.05, 20 } }
function M.event(e)
	local f = FEAR[e.id]
	if not f then return end
	heat = min(1, heat + f[1])
	if f[2] > 0 then jolt(e.x or 960, f[2]) end
end
return M

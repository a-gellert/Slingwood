-- Сочность боя: волны и следы на земле, трава, что гнётся под ногами, трещины и огонь на башнях, отлетающие этажи,
-- звёзды над оглушёнными, гибель бойцов, салют. Правил не меняет. Инструменты рисования передаёт app/forest.lua.
local ui, P, battle = require("app.ui"), require("app.forest_parts"), require("src.sim.battle")
for k, q in pairs(require("app.fx_parts")) do P[k] = q end
local M = { calm = false }
local v3, v4 = vmath.vector3, vmath.vector4
local sin, cos, abs, min, max, rnd, pi = math.sin, math.cos, math.abs, math.min, math.max, math.random, math.pi
local K, world, B, clock = nil, {}, nil, 0
local waves, marks, tufts, wrecks, dead, later, glare, party = {}, {}, {}, {}, {}, {}, nil, nil
local FIRE, GOLD = ui.hex("ff8a2a"), ui.hex("ffd27a")
local TILE = { "tile_a", "tile_b" }
local SALUTE = { { "5ab8f0", "bfeeff", "8a7ae0" }, { "f0663c", "ffd27a", "ff5a6a" }, { "a4e070", "ffd27a", "5ab8f0" } }

--- Новый экран: все прежние узлы уже удалены вместе со слоями.
function M.fit(tools, w, W, H, parent)
	K, world, B = tools, w, nil
	waves, marks, tufts, wrecks, dead, later, party = {}, {}, {}, {}, {}, {}, nil
	glare = { n = gui.new_box_node(v3(W / 2, H / 2, 0), v3(W * 1.4, H * 1.4, 0)), a = 0 }
	gui.set_blend_mode(glare.n, gui.BLEND_ADD) gui.set_color(glare.n, v4(1, 1, 1, 0)) gui.set_parent(glare.n, parent, false)
end
--- Темнота или краснота по краям экрана. Возвращает функцию: задать силу.
function M.edge(parent, W, H, color)
	local q = {}
	for i = 1, 4 do
		local dx, dy = i % 2 == 0 and 1 or -1, i > 2 and 1 or -1
		q[i] = K.img(parent, "vignette", W / 2 + dx * W * 0.26, H / 2 + dy * H * 0.26, W * 0.52, H * 0.52, color)
		gui.set_scale(q[i], v3(dx, dy, 1))
	end
	return function(a) for _, n in ipairs(q) do gui.set_enabled(n, a > 0.004) gui.set_alpha(n, a) end end
end
local function wait(t, fn) later[#later + 1] = { t = t, fn = fn } end
M.wait = wait

-- ============================================================== ВОЛНЫ И СЛЕДЫ
--- Кольцо расходится от удара. flat: лежит на земле.
function M.wave(x, y, r, color, life, flat)
	if #waves > 24 then return end
	local n = K.img(world.fx, "wave", x, y, r * 2, r * 2 * (flat or 1), v4(color.x, color.y, color.z, 0))
	gui.set_blend_mode(n, gui.BLEND_ADD)
	waves[#waves + 1] = { n = n, t = 0, life = life or 0.35, a = color.w }
end
function M.glare(color, a) if not M.calm and a > glare.a then glare.a, glare.c = a, color end end
local function flat_at(x) local z = B and B:zone(x) return B and (not z or z == "ice") end
--- Подпалина, лужа или трещины. Держатся несколько секунд, самые старые уходят первыми.
function M.mark(id, x, y, color, life, k)
	if not flat_at(x) or not world.marks then return end
	local g = B:floor(x)
	if y - g > 90 then return end
	if #marks > 11 then marks[1].t = max(marks[1].t, marks[1].life - 0.4) end
	local n = K.img(world.marks, id, x, g - 7, P[id].w * k, P[id].h * k, color)
	K.rot(n, math.deg(math.atan2(B:floor(x + 30) - B:floor(x - 30), 60)))
	gui.set_scale(n, v3(0.3, 0.6, 1))
	marks[#marks + 1] = { n = n, t = 0, life = life, a = color and color.w or 1 }
end
--- Обломки: настоящие камни, черепица, доски, комья земли.
function M.chunks(ids, x, y, n, v, o)
	o = o or {}
	for i = 1, n do
		local id = ids[(i - 1) % #ids + 1]
		K.part(id, x + (rnd() - 0.5) * (o.wide or 40), y + (rnd() - 0.5) * (o.tall or 40), { v = v, size = P[id].w * (o.k or 1), flat = P[id].h / P[id].w, life = o.life or 1.5, g = -1500, spin = 620, dir = o.dir, arc = o.arc or 3.6, floor = true })
	end
end
local STONES = { "brick1", "brick2", "brick3" }
function M.rubble(x, y, side, n, v) M.chunks(STONES, x, y, n, v, { wide = 120, tall = 70 }) M.chunks({ TILE[side] }, x, y + 30, n, v * 1.1, { wide = 150, tall = 50 }) M.chunks({ "plank" }, x, y, math.floor(n / 2), v, { wide = 100, tall = 60 }) end

-- ====================================================================== ТРАВА
function M.plant(art, battle_)
	B, tufts = battle_, {}
	world.marks = K.hold(world.field)
	local back = K.hold(world.field)
	local x, i = -120, 0
	while x < 2040 do
		x, i = x + 26 + rnd() * 34, i + 1
		if flat_at(x) then
			local front = i % 2 == 0
			local id = "tuft_" .. art .. (rnd() < 0.68 and 1 or 2)
			local q = { x = x, a = 0, v = 0, ph = x * 0.011 + rnd(), n = K.hold(front and world.grass or back, x, B:floor(x) - (front and 17 or 4)) }
			local k = (front and 1.3 or 1.12) * (0.75 + rnd() * 0.55)
			if abs(x - battle.TX[1]) < 100 or abs(x - battle.TX[2]) < 100 then k = k * 0.62 end
			gui.set_scale(q.n, v3(rnd() < 0.5 and k or -k, k, 1))
			local c = (front and 0.92 or 1.12) * (0.88 + rnd() * 0.24)
			K.img(q.n, id, P[id].x, P[id].y, nil, nil, v4(c, c, c, 1))
			tufts[#tufts + 1] = q
		end
	end
end
--- Порыв от удара: траву кладёт в стороны.
function M.gale(x, power, r)
	for _, q in ipairs(tufts) do
		local d = q.x - x
		if abs(d) < r then q.v = q.v - (d > 0 and 1 or -1) * power * (1 - abs(d) / r) end
	end
end
local function sway(dt)
	local gust, us, h = B and B.gust or 0, B and B.units or {}, min(dt, 0.03)
	for _, q in ipairs(tufts) do
		local to = 3.4 * sin(clock * 1.25 + q.ph) + 1.6 * sin(clock * 3.1 + q.ph * 3) - gust * (30 + 7 * sin(clock * 13 + q.ph * 5))
		for _, z in ipairs(us) do
			local d = q.x - z.x
			if abs(d) < z.r + 20 and not z.air and z.y < 200 then to = to - (d > 0 and 1 or -1) * 34 * (1 - abs(d) / (z.r + 20)) - max(-22, min(22, z.vx * 0.06)) end
		end
		q.v = q.v + ((to - q.a) * 130 - q.v * 9) * h
		q.a = max(-78, min(78, q.a + q.v * h))
		K.rot(q.n, q.a)
	end
end

-- ====================================================================== БОЙЦЫ
--- След летящего: полоса по ходу движения.
function M.streak(x, y, vx, vy, r, c, k)
	local z = math.sqrt(vx * vx + vy * vy)
	K.streak(x, y, math.deg(math.atan2(vy, vx)), min(170, 40 + z * 0.075), r * 1.7, v4(c.x, c.y, c.z, (k or 1) * min(0.4, z / 3200)), 0.3)
end
--- Звёзды кружат над оглушённым, лёд держит замёрзшего.
function M.state(v, q, top)
	local stun = q.stun > 0.15 and q.froze <= 0 and q.kind ~= "bomb" and q.kind ~= "shot"
	if stun and not v.stars then
		v.stars = K.hold(world.units)
		v.star = {}
		for i = 1, 3 do v.star[i] = K.img(v.stars, "star", 0, 0) end
	elseif not stun and v.stars then gui.delete_node(v.stars) v.stars = nil end
	if v.stars then
		gui.set_position(v.stars, v3(q.x, q.y + top + 10, 0))
		for i, n in ipairs(v.star) do
			local a = clock * 6 + i * 2.094
			local z = 0.8 + 0.25 * sin(-a)
			gui.set_position(n, v3(cos(a) * (q.r * 0.75 + 6), sin(a) * 7, 0)) gui.set_scale(n, v3(z, z, 1)) gui.set_alpha(n, 0.75 + 0.25 * sin(-a))
		end
	end
	local cold = q.froze > 0
	if cold and not v.ice then
		v.ice = K.hold(world.units)
		for i = 1, 6 do
			local a = (i - 3.5) * 21
			local n = K.img(v.ice, "chip", (i - 3.5) * q.r * 0.42, -q.r * 0.72, q.r * (0.9 + (i % 3) * 0.2), q.r * 0.5, v4(0.72, 0.92, 1, 0.85))
			K.rot(n, 90 - a)
		end
	elseif not cold and v.ice then
		gui.delete_node(v.ice) v.ice = nil
		K.shards("chip", q.x, q.y, 10, v4(0.75, 0.94, 1, 1), 22, 420)
	end
	if v.ice then gui.set_position(v.ice, v3(q.x, q.y, 0)) end
end
function M.forget(v) if v.stars then gui.delete_node(v.stars) v.stars = nil end if v.ice then gui.delete_node(v.ice) v.ice = nil end end
--- Гибель: боец белеет, подлетает и схлопывается, а не пропадает.
function M.bury(v)
	local p, z = gui.get_position(v.root), gui.get_scale(v.root)
	dead[#dead + 1] = { n = v.root, v = v, x = p.x, y = p.y, z = z, t = 0, a = gui.get_euler(v.root).z, w = (z.x > 0 and 1 or -1) * (240 + rnd() * 260) }
end

-- ====================================================================== БАШНИ
--- Полоска здоровья в раме: за ней светлый хвост показывает, сколько только что сняли.
function M.bar(q, i)
	local tall = ui.tall -- на вертикальном экране поле мелкое, полоска крупнее
	local w, h, y = tall and 290 or 214, tall and 66 or 40, tall and -50 or -36
	local g = K.hold(world.front, q.x, y)
	ui.frame(g, "f_bar", 0, 0, w, h, h / 44)
	local iw, ih = w - h * 0.35, h * 0.62
	local function strip(color)
		local n = ui.frame(g, "f_fill", 0, 0, iw, ih, ih / 32, color)
		gui.set_pivot(n, gui.PIVOT_W) gui.set_position(n, v3(-iw / 2, 0, 0))
		return n
	end
	q.bar = { g = g, back = strip(ui.hex("ffe0a0")), fill = strip(i == 1 and ui.hex("3f9fe0") or ui.hex("e05a34")), txt = ui.text(g, 0, 1, "", tall and 46 or 23, ui.C.white), iw = iw, k = ih / 32, h = 32, was = 1, now = 1, hold = 0, jump = 0 }
end
local function draw_bar(q, side, dt)
	local b, left = q.bar, max(0, min(1, side.hp / side.full))
	if side.discs <= 0 then left = 0 gui.set_enabled(b.g, b.was > 0.02) end
	if left > b.now + 0.02 then b.was = left end -- новый этаж: полоска снова полная
	if left < b.now - 0.001 then b.hold, b.jump = 0.3, min(1, b.jump + 0.5) end
	b.now, b.hold = left, b.hold - dt
	if b.hold <= 0 then b.was = max(left, b.was - dt * 0.7) end
	b.jump = b.jump * math.exp(-dt * 9)
	for n, f in pairs({ [b.fill] = left, [b.back] = b.was }) do gui.set_enabled(n, f > 0.01) gui.set_size(n, v3(max(24, b.iw * f / b.k), b.h, 0)) end
	local low = left > 0 and left < 0.3 and 0.25 + 0.25 * sin(clock * 9) or 0
	local c = q.x < 960 and ui.hex("3f9fe0") or ui.hex("e05a34")
	gui.set_color(b.fill, v4(c.x + b.jump + low, c.y + b.jump + low, c.z + b.jump + low, 1))
	gui.set_scale(b.g, v3(1 + 0.05 * b.jump, 1 + 0.2 * b.jump, 1))
	local s = left > 0 and tostring(math.ceil(side.hp)) or ""
	if s ~= b.s then b.s = s gui.set_text(b.txt, s) end
end
--- Трещины по нижнему этажу, огонь из окон, качание от ударов.
function M.tower(q, i, side, dt)
	draw_bar(q, side, dt)
	local left, f = side.hp / side.full, q.floors[1]
	if f and q.cracked ~= f then
		q.cracked, q.c1, q.c2 = f, K.img(f.n, "crack1", 8, 40), K.img(f.n, "crack2", 0, 42)
		gui.set_alpha(q.c1, 0) gui.set_alpha(q.c2, 0) q.a1, q.a2 = 0, 0
	end
	if f then
		q.a1 = q.a1 + ((left < 0.72 and left >= 0.4 and 1 or 0) - q.a1) * min(1, dt * 14)
		q.a2 = q.a2 + ((left < 0.4 and 1 or 0) - q.a2) * min(1, dt * 14)
		gui.set_alpha(q.c1, q.a1) gui.set_alpha(q.c2, q.a2)
		if left < 0.34 and rnd() < dt * 26 then
			K.part("flame", q.x + (rnd() - 0.5) * 120, 74 + rnd() * 34, { v = 95, size = 44, flat = 1.5, life = 0.55, color = rnd() < 0.5 and v4(1, 0.42, 0.1, 0.8) or v4(1, 0.72, 0.25, 0.8), add = true, dir = 1.57, arc = 0.5, grow = -0.75, up = true })
		end
	end
	local h = min(dt, 0.03) -- при редких кадрах пружина иначе раскачивается сама
	q.tiltv = max(-90, min(90, (q.tiltv or 0) + (-230 * (q.tilt or 0) - 8 * (q.tiltv or 0)) * h))
	q.tilt = max(-5, min(5, (q.tilt or 0) + q.tiltv * h))
	K.rot(q.body, q.tilt)
end
--- Выбитый этаж отлетает целиком, кувыркается и разбивается о землю.
function M.wreck(q, i, f)
	local d = i == 1 and 1 or -1
	local n = K.hold(world.fx, q.x, f.y + 52)
	gui.set_scale(n, v3(d, 1, 1))
	local pic = K.img(n, f.id, P[f.id].x, P[f.id].y - 52)
	wrecks[#wrecks + 1] = { n = n, pic = pic, x = q.x, y = f.y + 52, vx = -d * (150 + rnd() * 60), vy = 760, a = 0, w = d * (190 + rnd() * 90), t = 0, side = i }
end
--- Рогатка слетает с упавшей башни.
function M.toss(q, i, y)
	gui.set_enabled(q.sling, false)
	local n, id = K.hold(world.fx, q.x, y), "sling_" .. (i == 1 and "a" or "b")
	wrecks[#wrecks + 1] = { n = n, pic = K.img(n, id, 0, 0), x = q.x, y = y + 60, vx = (i == 1 and 1 or -1) * 170, vy = 1050, a = 0, w = 560, t = 0, side = i, small = true }
end
local function crash(q)
	if q.small then K.dust(q.x, 24, 5, 70) M.chunks({ "plank" }, q.x, 40, 5, 420) gui.delete_node(q.n) return end
	M.rubble(q.x, 40, q.side, 9, 620)
	K.dust(q.x, 24, 9, 120) M.wave(q.x, 6, 190, v4(1, 0.85, 0.65, 0.5), 0.4, 0.22)
	M.gale(q.x, 900, 420) K.thud(1.2)
	gui.delete_node(q.n)
end
--- Башня падает: взрывы один за другим, потом столб света.
function M.fall(x, side)
	for i = 1, 5 do
		wait(0.1 * i, function()
			local px, py = x + (rnd() - 0.5) * 190, 40 + rnd() * 150
			K.flash(px, py, 210, FIRE, 0.4) K.burst("glow", px, py, 9, { v = 420, size = 46, life = 0.6, color = ui.hex("ff6a1a"), add = true, drag = 3, grow = -0.5 })
			M.wave(px, py, 150, v4(1, 0.7, 0.4, 0.7), 0.35) M.rubble(px, py, side, 4, 700) K.thud(0.9)
		end)
	end
end
--- Салют над полем: ракета, вспышка, осыпающиеся искры.
function M.party(kind) party = { kind = kind, t = 0.35, n = 0 } end
local function rocket()
	local c = SALUTE[party.kind]
	local color = ui.hex(c[rnd(#c)])
	local x, y = 380 + rnd() * 1160, 430 + rnd() * (ui.tall and 900 or 340)
	for i = 1, 8 do wait(i * 0.035, function() K.part("glow", x + (8 - i) * 5 * sin(i), y - (8 - i) * 50, { v = 20, size = 24, life = 0.4, color = GOLD, add = true, grow = -0.6 }) end) end
	wait(0.3, function()
		K.flash(x, y, 260, color, 0.5) M.wave(x, y, 170, v4(color.x, color.y, color.z, 0.6), 0.5)
		for i = 1, 22 do K.part("spark", x, y, { v = 430, size = 34, life = 1.3, color = i % 4 == 0 and v4(1, 1, 1, 1) or color, add = true, spin = 260, g = -260, drag = 1.7 }) end
		if K.pop then K.pop() end
	end)
end

-- ====================================================================== КАДР
function M.update(dt)
	clock = clock + dt
	for i = #later, 1, -1 do
		local q = later[i]
		q.t = q.t - dt
		if q.t <= 0 then table.remove(later, i) q.fn() end
	end
	if party then
		party.t = party.t - dt
		if party.t <= 0 and party.n < 22 then party.t, party.n = 0.2 + rnd() * 0.24, party.n + 1 rocket() end
	end
	for i = #waves, 1, -1 do
		local q = waves[i]
		q.t = q.t + dt
		local k = q.t / q.life
		if k >= 1 then gui.delete_node(q.n) table.remove(waves, i)
		else
			local z = 0.12 + 0.88 * (1 - (1 - k) ^ 3)
			gui.set_scale(q.n, v3(z, z, 1)) gui.set_alpha(q.n, q.a * (1 - k) ^ 1.3)
		end
	end
	for i = #marks, 1, -1 do
		local q = marks[i]
		q.t = q.t + dt
		if q.t >= q.life then gui.delete_node(q.n) table.remove(marks, i)
		else
			local z = min(1, 0.3 + q.t * 7)
			gui.set_scale(q.n, v3(z, min(1, 0.6 + q.t * 4), 1)) gui.set_alpha(q.n, q.a * min(1, (q.life - q.t) / 1.5))
		end
	end
	for i = #dead, 1, -1 do
		local q = dead[i]
		q.t = q.t + dt
		local k = q.t / 0.24
		if k >= 1 then gui.delete_node(q.n) table.remove(dead, i)
		else
			local z = k < 0.3 and 1 + k * 0.8 or 1.24 * (1 - (k - 0.3) / 0.7) ^ 0.7
			gui.set_position(q.n, v3(q.x, q.y + 90 * k, 0)) gui.set_scale(q.n, v3(q.z.x * z, q.z.y * z, 1)) K.rot(q.n, q.a + q.w * q.t)
			local c = 2.6 - k
			K.paint(q.v, v4(c, c, c * 0.92, 1))
		end
	end
	for i = #wrecks, 1, -1 do
		local q = wrecks[i]
		q.t, q.vy = q.t + dt, q.vy - 1700 * dt
		q.x, q.y, q.a = q.x + q.vx * dt, q.y + q.vy * dt, q.a + q.w * dt
		if q.y < 50 and q.vy < 0 then crash(q) table.remove(wrecks, i)
		else
			gui.set_position(q.n, v3(q.x, q.y, 0)) K.rot(q.n, q.a)
			local c = 1 + max(0, 1 - q.t * 7) * 2.2
			gui.set_color(q.pic, v4(c, c, c, 1))
			if rnd() < dt * 40 then K.part("puff", q.x + (rnd() - 0.5) * 120, q.y + (rnd() - 0.5) * 60, { v = 60, size = 90, life = 0.9, color = v4(0.3, 0.26, 0.3, 0.6), grow = 1, spin = 60 }) end
			if rnd() < dt * 40 then K.part("glow", q.x + (rnd() - 0.5) * 120, q.y + (rnd() - 0.5) * 60, { v = 90, size = 22, life = 0.7, color = FIRE, add = true, g = -200 }) end
		end
	end
	glare.a = glare.a * math.exp(-dt * 9)
	local c = glare.c
	gui.set_enabled(glare.n, glare.a > 0.01)
	if c then gui.set_color(glare.n, v4(c.x, c.y, c.z, glare.a)) end
	sway(dt)
end
return M

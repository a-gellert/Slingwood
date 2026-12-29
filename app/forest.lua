-- Как выглядит бой: бойцы, башни, арены, частицы, рогатка, карты. Правила в src/sim, здесь только показ.
-- Боец собран из частей с суставами, движение считается каждый кадр. Всё внутри мира меряется единицами поля.
local battle, cards = require("src.sim.battle"), require("src.data.cards_db")
local P, life, files, juice = require("app.forest_parts"), require("app.life"), require("src.platform.files"), require("app.juice")
local M = { thud = function() end } -- thud(сила): тяжёлое упало, экран игры отвечает дрожью и звуком
local v3, v4 = vmath.vector3, vmath.vector4
local sin, cos, abs, min, max, rnd = math.sin, math.cos, math.abs, math.min, math.max, math.random
local function hex(s, a) return v4(tonumber(s:sub(1, 2), 16) / 255, tonumber(s:sub(3, 4), 16) / 255, tonumber(s:sub(5, 6), 16) / 255, a or 1) end

-- Кто как собран: картинка, части от дальней к ближней { имя, картинка, сдвиг x, y, яркость }, повадка, из чего сыплются обломки.
local HEAVY = { { "legb", "legb", 0, 0, 0.6 }, { "body" }, { "legf" }, { "arm" } }
local ONE = { { "x" } }
local LOOK = {
	brute = { "robot", { { "armb", "arm", 34, 12, 0.5 }, { "legb", "legb", 0, 0, 0.6 }, { "body" }, { "legf" }, { "arm" } }, "heavy", "wood" },
	guard = { "golem", { { "armb", "arm", 44, 10, 0.5 }, { "legb", "legb", 0, 0, 0.6 }, { "body" }, { "legf" }, { "arm" } }, "heavy", "stone" },
	giant = { "ogre", HEAVY, "heavy", "leaf" },
	shooter = { "witch", { { "body" }, { "arm" } }, "witch", "smoke" },
	splitter = { "slime", { { "body" }, { "blink" }, { "bite" } }, "slime", "goo" },
	swarm = { "crow", { { "body" }, { "wing" } }, "hop", "feather" },
	jumper = { "toad", { { "body" }, { "leg" } }, "toad", "goo" },
	bank = { "mimic", { { "body" }, { "lid" } }, "mimic", "wood" },
	flyer = { "bat", { { "wingb", "wingb", 6, 0, 0.6 }, { "body" }, { "wing" } }, "bat", "feather" },
	ram = { "ram", { { "w1", "wheel", -22, 6, 0.5 }, { "w2", "wheel", 40, 6, 0.5 }, { "body" }, { "w3", "wheel", -30 }, { "w4", "wheel", 32 } }, "cart", "wood" },
	spinner = { "mortar", ONE, "mortar", "wood" },
	ball = { "boulder", ONE, "still", "stone", "roll" },
	bomb = { "cauldron", ONE, "cauldron", "goo" },
	wall = { "hedge", ONE, "still", "wood" },
	trap = { "sundew", { { "body" }, { "open" } }, "sundew", "leaf" },
	glue = { "bog", ONE, "bog", "goo" },
	pad = { "puffcap", ONE, "puff", "leaf" },
	magnet = { "idol", ONE, "idol", "stone" },
	blower = { "horn", ONE, "horn", "wood" },
	glider = { "raven", { { "body" }, { "wing" } }, "raven", "feather", "aim" },
	boomerang = { "sickle", ONE, "still", "stone", "spin" },
	rocket = { "fireskull", ONE, "still", "stone", "aim" },
	freezer = { "frostvial", ONE, "still", "stone", "tumble" },
	scatter = { "thorn", ONE, "still", "wood", "tumble" },
}
M.SHADE = v4(0.5, 0.5, 0.58, 1)
M.PALETTE = { card = hex("3d2f26"), on = hex("c98a3a"), dark = hex("14101a"), me = hex("5ab8f0"), foe = hex("f0663c"), none = hex("ffd27a"), text = hex("f4ead6"), dim = hex("b8a890") }
local TEAM = { "a", "b" }
local GLOW = { hex("4fc4ff"), hex("ff6a2e") }
local GOO = { hex("1f6f9c"), hex("9c2a1c") }
local BREW, FROST, PURPLE, FIRE = hex("6fd02e"), hex("bfeeff"), hex("b070ff"), hex("ff8a2a")
local STONE, EARTH, LEAF, SPLINT, SMOKE = hex("8c8894"), hex("6a5444"), hex("7d8a3a"), hex("9a7448"), hex("3a3640")
local WHITE = v4(1, 1, 1, 1)
-- Арены: снимок, приглушённость дали, воздух. fly: светлячки, air: что летает. Кто живёт на фоне: app/life.lua.
local PLACE = {
	flat = { art = "forest", night = v4(0.74, 0.8, 0.86, 1), moon = "ffd890", mist = "b8d8c8", rays = true, fly = { "8fe8ff", "ffe08a" } },
	jelly = { art = "grotto", night = v4(0.8, 0.84, 0.9, 1), moon = "a8ffe0", mist = "6fb0b8", rays = true, fly = { "7affd8", "a8a0ff" }, air = "spore" },
	ice = { art = "pass", night = v4(0.74, 0.8, 0.88, 1), moon = "d8f0ff", mist = "c8dcf0", fly = { "ffffff", "bfeeff" }, few = 8, air = "snow" },
	water = { art = "mire", night = v4(0.78, 0.82, 0.78, 1), moon = "ffe890", mist = "a8b88c", fly = { "c8ff7a", "ffe08a" } },
	belt = { art = "mill", night = v4(0.76, 0.76, 0.84, 1), moon = "ffd8a0", mist = "c0a0a0", rays = true, fly = { "ffb05a", "ffe08a" }, few = 12, air = "ember" },
	hill = { art = "barrow", night = v4(0.76, 0.74, 0.84, 1), moon = "ff9a70", mist = "a8809a", fly = { "ff7a4a", "ffb05a" }, few = 14, air = "ash" },
}
local SIZE = 1.14 -- боец на картинке чуть крупнее своего круга из физики

local W, H, s, u, fx, fy, here
local place
local world, parts, views, towers, ambient, sling, broom, clock = {}, {}, {}, {}, {}, nil, nil, 0

-- ================================================================= ЧАСТИ
local function hold(parent, x, y)
	local n = gui.new_box_node(v3(x or 0, y or 0, 0), v3())
	gui.set_visible(n, false)
	if parent then gui.set_parent(n, parent, false) end
	return n
end
local function img(parent, id, x, y, w, h, color, tex)
	local q = P[id]
	local n = gui.new_box_node(v3(x or 0, y or 0, 0), v3(1, 1, 0))
	gui.set_size_mode(n, gui.SIZE_MODE_MANUAL)
	gui.set_texture(n, tex or q and q.t or "forest")
	if not tex then gui.play_flipbook(n, id) end
	gui.set_size(n, v3(w or q.w, h or q.h, 0))
	if color then gui.set_color(n, color) end
	gui.set_parent(n, parent, false)
	return n
end
local function light(parent, x, y, r, color, a)
	local n = img(parent, "glow", x, y, r * 2, r * 2, v4(color.x, color.y, color.z, a or 1))
	gui.set_blend_mode(n, gui.BLEND_ADD)
	return n
end
local function plane(parent)
	local n = hold(parent, fx, fy)
	gui.set_scale(n, v3(s, s, 1))
	return n
end

--- Картинки арены лежат отдельно: в памяти только та, где идёт бой. Лес есть в игре сразу, остальные докачиваются.
local SHEET = { bg = "_bg.jpg", ground = "_ground.jpg", turf = "_turf.png", front = "_front.png" }
--- Все картинки арены: { имя в памяти = файл }. life_*: движущиеся части фона.
local function sheets(art)
	local q = {}
	for name, tail in pairs(SHEET) do q[name] = "arenas/" .. art .. tail end
	for _, name in ipairs(life.parts(art)) do q["life_" .. name] = "arenas/" .. art .. "_" .. name .. ".png" end
	return q
end
--- Скачать арену заранее. done(true), когда она готова; нет сети: done(false).
function M.need(key, done)
	local art, left, ok = PLACE[key].art, 0, true
	if art == "forest" then done(true) return end
	local list = sheets(art)
	for _ in pairs(list) do left = left + 1 end
	for _, file in pairs(list) do files.get(file, function(data) left, ok = left - 1, ok and data ~= nil if left == 0 then done(ok) end end) end
end
function M.has(key)
	if PLACE[key].art == "forest" then return true end
	for _, file in pairs(sheets(PLACE[key].art)) do if not files.ready[file] then return false end end
	return true
end
local function load_place(art)
	if here == art then return end
	local function put(name, data)
		local im = image.load(data, { premultiply_alpha = true })
		gui.new_texture(name, im.width, im.height, im.type, im.buffer, false)
	end
	if here then for name in pairs(sheets(here)) do gui.delete_texture(name) end else put("mist", sys.load_resource("/assets/arenas/mist.png")) end
	for name, file in pairs(sheets(art)) do put(name, files.ready[file] or sys.load_resource("/assets/" .. file)) end
	here = art
end

--- Новый размер экрана или новый бой. L — слои экрана.
function M.fit(L, w, h, k, ku, x, y)
	W, H, s, u, fx, fy = w, h, k, ku, x, y
	world = { back = plane(L.back), field = plane(L.field), shade = plane(L.units), units = plane(L.units), front = plane(L.front) }
	local dark = hold(L.fx)
	world.fx = plane(L.fx)
	juice.fit(M.tools, world, w, h, L.fx)
	juice.edge(dark, w, h, v4(0.02, 0.01, 0.05, 1))(0.5)
	parts, views, ambient, broom, sling = {}, {}, {}, nil, nil
end

-- ================================================================ ЧАСТИЦЫ
local function part(id, x, y, o)
	if #parts > (o.on and 190 or 330) then return end -- бою частицы нужнее, чем фону
	local z = o.size * (0.7 + 0.6 * rnd())
	local n = img(o.on or world.fx, id, x, y, z, z * (o.flat or 1), o.color)
	if o.add then gui.set_blend_mode(n, gui.BLEND_ADD) end
	local a, v = (o.dir or 1.57) + (rnd() - 0.5) * (o.arc or 6.28), o.v * (0.4 + 0.8 * rnd())
	parts[#parts + 1] = { n = n, x = x, y = y, vx = cos(a) * v + (o.wind or 0), vy = sin(a) * v, g = o.g or 0, a = rnd() * 360, w = (o.spin or 0) * (rnd() - 0.5) * 2, t = 0, life = o.life * (0.7 + 0.6 * rnd()), grow = o.grow or 0, alpha = o.color and o.color.w or 1, drag = o.drag or 0, floor = o.floor }
	if o.lie then parts[#parts].a = math.deg(a) - 90 elseif o.up then parts[#parts].a = (rnd() - 0.5) * 24 end
end
local function streak(x, y, a, w, h, color, life)
	if #parts > 300 then return end
	local n = img(world.fx, "streak", x, y, w, h, color)
	gui.set_blend_mode(n, gui.BLEND_ADD) gui.set_euler(n, v3(0, 0, a))
	parts[#parts + 1] = { n = n, x = x, y = y, vx = 0, vy = 0, g = 0, a = a, w = 0, t = 0, life = life, grow = -0.55, alpha = color.w, drag = 0 }
end
local function burst(id, x, y, n, o) for _ = 1, n do part(id, x + (rnd() - 0.5) * (o.wide or 0), y + (rnd() - 0.5) * (o.tall or o.wide or 0), o) end end
local function dust(x, y, n, z) burst("puff", x, y, n, { v = 70, size = z or 60, life = 0.7, color = v4(0.52, 0.47, 0.42, 0.55), grow = 0.9, spin = 60, drag = 2, wide = 30, dir = 1.57, arc = 3.4 }) end
local function shards(id, x, y, n, color, z, v) burst(id, x, y, n, { v = v or 420, size = z or 24, flat = id == "drop" and 1 or 0.5, life = 0.9, color = color, g = -1300, spin = 700, arc = 4, wide = 26, floor = true }) end
local function flash(x, y, r, color, life) parts[#parts + 1] = { n = light(world.fx, x, y, r, color, 0.9), x = x, y = y, vx = 0, vy = 0, g = 0, a = 0, w = 0, t = 0, life = life or 0.22, grow = 0.5, alpha = 0.9, drag = 0 } end

local function move_parts(dt)
	for i = #parts, 1, -1 do
		local q = parts[i]
		q.t = q.t + dt
		local k = q.t / q.life
		if k >= 1 then gui.delete_node(q.n) parts[i] = parts[#parts] parts[#parts] = nil
		else
			local d = max(0, 1 - q.drag * dt)
			q.vx, q.vy = q.vx * d, q.vy * d + q.g * dt
			q.x, q.y, q.a = q.x + q.vx * dt, q.y + q.vy * dt, q.a + q.w * dt
			if q.floor and q.y < 5 and q.vy < 0 then q.y, q.vy, q.vx, q.w = 5, -q.vy * 0.35, q.vx * 0.6, q.w * 0.5 end
			gui.set_position(q.n, v3(q.x, q.y, 0))
			gui.set_euler(q.n, v3(0, 0, q.a))
			local z = 1 + q.grow * k
			gui.set_scale(q.n, v3(z, z, 1))
			gui.set_alpha(q.n, q.alpha * min(1, 2.2 * (1 - k)))
		end
	end
end

-- =================================================================== БОЕЦ
local IDLE = { vx = 0, vy = 0, air = false, atk = 9, cd = 9, life = 9, ang = 0, idle = true }
local BOX = {}
--- Сколько места боец занимает на картинке, от середины круга из физики.
local function bounds(key)
	if BOX[key] then return BOX[key] end
	local q = LOOK[key]
	local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
	for _, p in ipairs(q[2]) do
		local id = q[1] .. (p[1] == "x" and "" or "_" .. (p[2] or p[1])) .. "_a"
		local r = P[id]
		local x, y = r.x + (p[3] or 0), r.y + (p[4] or 0)
		x0, x1, y0, y1 = min(x0, x - r.w / 2), max(x1, x + r.w / 2), min(y0, y - r.h / 2), max(y1, y + r.h / 2)
	end
	BOX[key] = { w = x1 - x0, h = y1 - y0, x = (x0 + x1) / 2, y = (y0 + y1) / 2, top = y1 }
	return BOX[key]
end

local function unit(parent, key, side)
	local q = LOOK[key]
	local kind, J = q[1], P.joints[q[1]]
	local f = cards.by[key].r
	local v = { key = key, kind = kind, style = q[3], turn = q[5], feet = f, p = {}, n = {}, tone = {}, ph = rnd() * 6, sq = 0, sqv = 0, tilt = 0, tiltv = 0, age = 0, arm = 0, spin = 0, air = true, blink = 1 + rnd() * 3 }
	v.root = hold(parent)
	v.body = hold(v.root, 0, -f)
	local team = kind == "cauldron" and "a" or TEAM[side] or "a"
	for i, p in ipairs(q[2]) do
		local name, real = p[1], p[2] or p[1]
		local j = J and J[real] or { 0, 0 }
		local id = kind .. (name == "x" and "" or "_" .. real) .. "_" .. team
		v.p[name] = hold(v.body, j[1] + (p[3] or 0), j[2] + f + (p[4] or 0))
		v.n[i] = img(v.p[name], id, P[id].x - j[1], P[id].y - j[2])
		v.tone[i] = p[5] or 1
		gui.set_color(v.n[i], v4(v.tone[i], v.tone[i], v.tone[i], 1))
	end
	local c = GLOW[side] or BREW
	if kind == "witch" then v.orb = light(v.p.arm, P.tips.witch[1] - J.arm[1], P.tips.witch[2] - J.arm[2], 46, c, 0.7)
	elseif kind == "robot" or kind == "golem" then v.orb = light(v.body, 16, f + 2, 44, c, 0.5)
	elseif kind == "cauldron" then v.orb = light(v.body, 0, f + 34, 62, BREW, 0.5)
	elseif kind == "idol" then v.orb = light(v.body, 0, f + 6, 80, PURPLE, 0.6)
	elseif kind == "fireskull" then v.orb = light(v.body, -26, f, 80, hex("ff5a12"), 0.45)
	elseif kind == "frostvial" then v.orb = light(v.body, 0, f - 6, 60, FROST, 0.5)
	elseif kind == "sickle" then v.orb = light(v.body, 0, f, 60, c, 0.35) end
	v.lum = v.orb and gui.get_alpha(v.orb)
	for _, k in ipairs({ "blink", "bite", "open" }) do if v.p[k] then gui.set_enabled(v.p[k], false) end end
	return v
end

local function rot(n, a) gui.set_euler(n, v3(0, 0, a)) end

-- Повадки: возвращают сдвиг, наклон и растяжение тела. w ход времени, step насколько боец идёт, wind замах.
local POSE = {}
function POSE.still() return 0, 0, 0, 1, 1 end
function POSE.heavy(v, q, dt, w, step, wind)
	local p, k = v.p, min(1, dt * 16)
	local a = q.air and 22 or sin(w * 1.5) * 24 * step
	rot(p.legf, a) rot(p.legb, -a)
	local to = q.air and 48 or wind and 78 or q.atk < 0.16 and -26 or sin(w * 1.5 + 0.6) * 7
	v.arm = v.arm + (to - v.arm) * (q.atk < 0.16 and min(1, dt * 40) or k * 0.7)
	rot(p.arm, v.arm)
	if p.armb then rot(p.armb, -v.arm * 0.4) end
	local y, lean = q.air and 0 or abs(cos(w * 1.5)) * 5 * step + sin(w * 0.9) * 0.8, q.air and 0 or sin(w * 1.5) * 2.5 * step
	if v.orb then gui.set_alpha(v.orb, 0.4 + 0.12 * sin(w * 2.3) + (wind and 0.4 or 0)) end
	if q.atk < 0.2 then return 5, y, lean - 7, 1, 1 elseif wind then return -4, y, lean + 6, 1, 1 end
	return 0, y, lean, 1, 1
end
function POSE.witch(v, q, dt, w, step, wind)
	local to = q.air and 30 or q.atk < 0.2 and -30 or wind and 16 or 3 * sin(w * 1.1)
	v.arm = v.arm + (to - v.arm) * (q.atk < 0.2 and min(1, dt * 34) or min(1, dt * 10))
	rot(v.p.arm, v.arm)
	gui.set_alpha(v.orb, q.atk < 0.12 and 1 or 0.55 + 0.15 * sin(w * 3.1) + (wind and 0.25 or 0))
	local z = q.atk < 0.12 and 1.7 or 1
	gui.set_scale(v.orb, v3(z, z, 1))
	local hit = q.atk < 0.2
	return hit and -5 or 0, 3 + 2.5 * sin(w * 1.4), (q.air and 0 or -5 * step + 1.5 * sin(w * 0.8)) + (hit and 5 or 0), 1 + 0.02 * sin(w * 1.4 + 1), 1
end
function POSE.slime(v, q, dt, w, step, wind)
	local p, a, x = v.p, sin(w * 1.7) * (0.025 + 0.085 * step), 0
	local sx, sy = 1 + a, 1 - a
	if q.air then local z = min(0.22, abs(q.vy) / 3200) sx, sy = sx * (1 - z), sy * (1 + z) end
	local bite = q.atk < 0.32 or wind or q.air and not q.idle
	if q.atk < 0.2 then sx, x = sx * 1.16, 9 elseif wind then sx, sy, x = sx * 0.88, sy * 1.1, -6 end
	v.blink = v.blink - dt
	if v.blink < -0.13 then v.blink = 2 + rnd() * 3 end
	local shut = v.blink < 0 and not bite
	gui.set_enabled(p.bite, bite) gui.set_enabled(p.blink, shut) gui.set_enabled(p.body, not bite and not shut)
	return x, 0, 0, sx, sy
end
function POSE.hop(v, q, dt, w, step)
	local h = abs(sin(w * 1.6)) * step
	rot(v.p.wing, q.air and 40 * sin(clock * 34) - 60 or -34 * h + 3 * sin(w))
	return q.atk < 0.15 and 6 or 0, h * 9, q.atk < 0.15 and -26 or q.air and 0 or -8 * h + 2 * sin(w * 0.7), 1, 1
end
function POSE.toad(v, q, dt, w)
	local to = q.air and (q.vy > 0 and 46 or -12) or 0
	v.arm = v.arm + (to - v.arm) * min(1, dt * 14)
	rot(v.p.leg, v.arm)
	local z = q.air and min(0.2, abs(q.vy) / 3600) or 0.022 * sin(w * 1.3)
	local wait = not q.air and q.cd < 0.6 and q.cd > 0 and not q.idle and 0.12 or 0
	return 0, 0, q.air and (q.vy > 0 and 12 or -10) or 0, 1 - z + wait, 1 + z - wait
end
function POSE.mimic(v, q, dt, w, step, wind)
	local to = q.atk < 0.2 and -4 or wind and 44 or 9 + 6 * sin(w * 1.2)
	v.arm = v.arm + (to - v.arm) * min(1, dt * 18)
	rot(v.p.lid, v.arm)
	return q.atk < 0.2 and 8 or 0, abs(sin(w * 1.8)) * 6 * step, sin(w * 1.8) * 6 * step + (q.air and 8 * sin(w * 4) or 0), 1, 1
end
function POSE.bat(v, q, dt, w)
	local a = sin(clock * 13 + v.ph)
	rot(v.p.wing, a * 34) rot(v.p.wingb, a * 34 - 74)
	return q.atk < 0.2 and 14 or 0, -a * 7, max(-14, min(14, -q.vx * 0.05 * (q.dir or 1))) - (q.atk < 0.2 and 16 or 0), 1, 1
end
function POSE.cart(v, q, dt, w, step)
	v.spin = v.spin - (q.vx or 0) * (q.dir or 1) * dt * 3.4
	for i = 1, 4 do rot(v.p["w" .. i], v.spin + i * 20) end
	return 0, abs(sin(w * 2.2)) * 2.5 * step, sin(w * 1.9) * 1.6 * step, 1, 1
end
function POSE.mortar(v, q, dt, w)
	local z = q.idle and 0 or min(1, abs(q.vx) / 160)
	return 0, 6 * z + 3 * sin(clock * 9) * z, 13 * sin(clock * 15) * z + 2 * sin(w), 1 - 0.1 * abs(sin(clock * 22)) * z, 1
end
function POSE.cauldron(v, q, dt, w)
	local late = q.life < 3 and not q.idle and (3 - q.life) / 3 or 0
	gui.set_alpha(v.orb, 0.45 + 0.12 * sin(w * 3) + late * (0.3 + 0.25 * sin(clock * (12 + 14 * late))))
	return (rnd() - 0.5) * 7 * late, 0, max(-26, min(26, -q.vx * 0.07)) + 5 * sin(clock * 24) * late, 1 + 0.05 * late * sin(clock * 20), 1 - 0.05 * late * sin(clock * 20)
end
function POSE.sundew(v, q, dt, w)
	local shut = q.atk < 0.45 or q.idle and sin(w * 0.8) < -0.4
	gui.set_enabled(v.p.open, not shut) gui.set_enabled(v.p.body, shut)
	return q.atk < 0.2 and 12 or 0, 0, 4 * sin(w * 1.1) - (q.atk < 0.2 and 16 or 0), 1, 1 + 0.02 * sin(w * 1.6)
end
function POSE.bog(v, q, dt, w) return 0, 0, 0, 1 + 0.012 * sin(w * 1.4), 1 + 0.06 * sin(w * 2.1) end
function POSE.puff(v, q, dt, w) return 0, 0, 0, 1 + 0.015 * sin(w * 1.5), 1 - 0.02 * sin(w * 1.5) end
function POSE.idol(v, q, dt, w) gui.set_alpha(v.orb, 0.5 + 0.25 * sin(w * 4)) return q.idle and 0 or (rnd() - 0.5) * 1.6, 0, 0, 1, 1 end
function POSE.horn(v, q, dt, w)
	if q.idle or q.air then return 0, 0, sin(w), 1, 1 end
	return -2 + 2 * sin(clock * 21), 0, 1.5 * sin(clock * 17), 1 + 0.03 * sin(clock * 21), 1 - 0.03 * sin(clock * 21)
end
function POSE.raven(v) rot(v.p.wing, 26 * sin(clock * 26 + v.ph) - 8) return 0, 0, 0, 1, 1 end

local SOFTNESS = { slime = 1, toad = 0.9, puffcap = 1.2, witch = 0.5, crow = 0.6, mimic = 0.5, bat = 0.4, sundew = 0.7, cauldron = 0.4 }
local function animate(v, q, dt)
	v.ph = v.ph + dt * (1.2 + min(12, abs(q.vx) * 0.05))
	v.sqv = v.sqv + (-260 * v.sq - 13 * v.sqv) * dt
	v.sq = max(-0.35, min(0.4, v.sq + v.sqv * dt))
	local h = min(dt, 0.03)
	v.tiltv = v.tiltv + (-340 * v.tilt - 13 * v.tiltv) * h
	v.tilt = max(-24, min(24, v.tilt + v.tiltv * h))
	local soft = SOFTNESS[v.kind] or 0.25
	local wind = not q.air and q.atk > 0.35 and q.cd < 0.3 and abs(q.vx) < 25
	local x, y, lean, sx, sy = POSE[v.style](v, q, dt, v.ph, min(1, abs(q.vx) / 60), wind)
	if q.air and not v.turn then local z = min(0.13, abs(q.vy) / 6500) sx, sy = sx * (1 - z), sy * (1 + z) end -- в полёте вытягивается
	gui.set_scale(v.body, v3(sx * (1 + v.sq * soft), sy * (1 - v.sq * soft), 1))
	gui.set_position(v.body, v3(x, y - v.feet, 0))
	rot(v.body, lean + v.tilt)
end
local function paint(v, c, a)
	for i, n in ipairs(v.n) do local t = v.tone[i] gui.set_color(n, v4(c.x * t, c.y * t, c.z * t, a or 1)) end
end

--- След и воздух вокруг бойца.
local function trail(v, q, g, dt)
	local k, c = v.kind, GLOW[q.side] or BREW
	if k == "slime" and not q.air and abs(q.vx) > 20 and rnd() < dt * 5 then part("drop", q.x - q.dir * q.r, g + 6, { v = 30, size = 12, life = 0.7, color = GOO[q.side], g = -200, floor = true })
	elseif (k == "robot" or k == "golem") and rnd() < dt * 2.5 then part("glow", q.x + (rnd() - 0.5) * 40, q.y + 20, { v = 30, size = 12, life = 1, color = c, add = true, dir = 1.57, arc = 1 })
	elseif k == "fireskull" then
		if rnd() < dt * 50 then part("glow", q.x - q.vx * 0.03, q.y - q.vy * 0.03, { v = 60, size = 50, life = 0.4, color = hex("ff5a12", 0.5), add = true, grow = -0.6 }) end
		if rnd() < dt * 30 then part("puff", q.x, q.y, { v = 40, size = 50, life = 0.8, color = v4(0.2, 0.17, 0.2, 0.5), grow = 1, spin = 90 }) end
	elseif k == "frostvial" and rnd() < dt * 40 then part("spark", q.x, q.y, { v = 40, size = 26, life = 0.5, color = FROST, add = true, spin = 200 })
	elseif (k == "sickle" or k == "raven") and rnd() < dt * 40 then part("glow", q.x, q.y, { v = 14, size = k == "sickle" and 44 or 26, life = 0.3, color = v4(c.x, c.y, c.z, 0.5), add = true, grow = -0.5 })
	elseif k == "cauldron" and rnd() < dt * (q.life < 3 and 26 or 9) then part("glow", q.x + (rnd() - 0.5) * 50, q.y + 36, { v = 60, size = 20, life = 0.9, color = BREW, add = true, dir = 1.57, arc = 0.9 })
	elseif k == "mortar" and not q.air and rnd() < dt * 26 then part("puff", q.x + (rnd() - 0.5) * 70, g + 10, { v = 130, size = 46, life = 0.5, color = v4(0.52, 0.47, 0.42, 0.5), grow = 1, spin = 200, dir = 1.57, arc = 2.8 })
	elseif k == "ram" and not q.air and abs(q.vx) > 60 and rnd() < dt * 14 then dust(q.x - q.dir * 40, g + 6, 1, 44)
	elseif k == "boulder" and not q.air and abs(q.vx) > 160 and rnd() < dt * 16 then dust(q.x, g + 4, 1, 34)
	elseif k == "bog" and not q.air and rnd() < dt * 7 then part("bubble", q.x + (rnd() - 0.5) * 210, g + 8, { v = 24, size = 16, life = 0.7, color = hex("a8d06a"), dir = 1.57, arc = 0.4 })
	elseif k == "idol" and not q.air and rnd() < dt * 60 then
		local a, r = rnd() * 6.28, 150 + rnd() * 220
		local x, y = q.x + cos(a) * r, q.y + abs(sin(a)) * r * 0.6
		part("glow", x, y, { v = r * 1.9, size = 18, life = 0.42, color = PURPLE, add = true, dir = math.atan2(q.y - y, q.x - x), arc = 0 })
	elseif k == "horn" and not q.air and rnd() < dt * 46 then
		part("ray", q.x + q.dir * 60, q.y + 24 + (rnd() - 0.5) * 60, { v = 900, size = 26, flat = 4, life = 0.5, color = v4(0.85, 0.92, 1, 0.35), dir = q.dir > 0 and 0.06 or 3.08, arc = 0.24, lie = true })
	elseif k == "mimic" and rnd() < dt * 2 then part("spark", q.x + (rnd() - 0.5) * 50, q.y + 10, { v = 20, size = 22, life = 0.6, color = hex("ffd27a"), add = true, spin = 200 }) end
end

local FLASH, HURT, COLD, STUN = v4(3, 3, 2.8, 1), v4(1.15, 0.5, 0.42, 1), v4(0.5, 0.8, 1, 1), v4(0.78, 0.74, 0.86, 1)
function M.units(B, dt)
	local seen = {}
	for _, q in ipairs(B.units) do
		local v = views[q.id]
		seen[q.id] = true
		if not v then
			if LOOK[q.key] then
				v = unit(world.units, q.key, q.side)
				v.size = q.d.flat and 1 or q.kind == "shot" and 1.25 or SIZE
				if q.boss then gui.move_below(light(v.root, 0, 0, 130, hex("ff3a1a"), 0.4), v.body) end
				v.shade = img(world.shade, "shadow", 0, 0, q.r * 3, q.r * 0.7)
				v.bar = hold(world.units)
				if q.d.flat then gui.set_enabled(v.shade, false) end
			else
				v = { root = hold(world.units), bolt = true }
				light(v.root, 0, 0, 34, GLOW[q.side] or WHITE, 0.9)
				light(v.root, 0, 0, 13, WHITE, 1)
			end
			views[q.id] = v
		end
		v.q = q
		gui.set_position(v.root, v3(q.x, q.y + (v.bolt and 0 or q.r * (v.size - 1)), 0))
		if v.bolt then
			part("glow", q.x, q.y, { v = 26, size = 26, life = 0.28, color = GLOW[q.side] and v4(GLOW[q.side].x, GLOW[q.side].y, GLOW[q.side].z, 0.6) or WHITE, add = true, grow = -0.6 })
		else
			local z = q.r / (q.d.r or q.r) * v.size
			v.age = v.age + dt
			local born = v.age < 0.16 and 0.55 + 0.45 * v.age / 0.16 or 1
			gui.set_scale(v.root, v3(z * q.dir * born, z * born, 1))
			local g = B:floor(q.x)
			local up = max(0, q.y - q.r - g)
			local a = math.deg(q.ang % 6.2832 > 3.1416 and q.ang % 6.2832 - 6.2832 or q.ang % 6.2832)
			if v.turn == "roll" then rot(v.root, a)
			elseif v.turn == "aim" then rot(v.root, a * q.dir)
			elseif v.turn then v.spin = v.spin - dt * (v.turn == "spin" and 1500 or 620) * q.dir rot(v.root, v.spin)
			elseif v.kind == "bat" or v.kind == "cauldron" or v.kind == "ram" then rot(v.root, 0)
			else rot(v.root, a * min(1, up / 110)) end -- у земли встаёт на ноги, чтобы шляпа не ушла в траву
			if v.air and not q.air then v.sqv = v.sqv + min(9, abs(v.vy or 0) / 110) end
			if q.hurt < 0.03 then v.sqv, v.tiltv = v.sqv + 1.6, v.tiltv + 75 end
			v.air, v.vy = q.air, q.vy
			local still = q.froze > 0
			animate(v, q, still and 0 or dt)
			if not still then
				trail(v, q, g, dt)
				v.lag = (v.lag or 0) - dt
				if q.air and v.lag <= 0 and v.kind ~= "bat" and q.vx * q.vx + q.vy * q.vy > 300000 then v.lag = 0.022 juice.streak(q.x, q.y, q.vx, q.vy, q.r, GLOW[q.side] or BREW) end
			end
			juice.state(v, q, min(q.r * 2.4, bounds(q.key).top * z))
			local c = q.hurt < 0.05 and FLASH or q.hurt < 0.14 and HURT or still and COLD or q.stun > 0 and q.kind ~= "bomb" and STUN or WHITE
			if v.c ~= c then v.c = c paint(v, c) end
			gui.set_position(v.shade, v3(q.x, g + 1, 0))
			local k = max(0.35, 1 - up / 700)
			gui.set_scale(v.shade, v3(k, k, 1)) gui.set_alpha(v.shade, 0.75 * k)
			-- пузырь поднимает бойца
			if q.bubble > 0 and not v.bub then v.bub = img(world.units, "bubble", 0, 0, q.r * 3.4, q.r * 3.4, hex("c8f0d8", 0.8))
			elseif q.bubble <= 0 and v.bub then gui.delete_node(v.bub) v.bub = nil burst("bubble", q.x, q.y, 7, { v = 160, size = 22, life = 0.5, color = hex("c8f0d8"), wide = 50 }) end
			if v.bub then gui.set_position(v.bub, v3(q.x + 3 * sin(clock * 3), q.y + 6, 0)) end
			-- полоска здоровья видна только у раненых
			if q.hp < q.full - 1 and q.hp > 0 and not v.fill and q.kind ~= "shot" and q.kind ~= "bomb" and not q.d.flat then
				local w = max(46, q.r * 1.5)
				v.w = w
				v.rim = gui.new_box_node(v3(), v3(w + 6, 13, 0)) gui.set_color(v.rim, v4(0.06, 0.04, 0.07, 0.9)) gui.set_parent(v.rim, v.bar, false)
				v.fill = gui.new_box_node(v3(-w / 2, 0, 0), v3(w, 7, 0)) gui.set_pivot(v.fill, gui.PIVOT_W) gui.set_color(v.fill, q.side == 1 and M.PALETTE.me or M.PALETTE.foe) gui.set_parent(v.fill, v.bar, false)
			end
			if v.fill then
				gui.set_position(v.bar, v3(q.x, q.y + min(q.r * 2.6, bounds(q.key).top * z) + 14, 0))
				gui.set_size(v.fill, v3(max(0.1, v.w * q.hp / q.full), 7, 0))
			end
		end
	end
	for id, v in pairs(views) do
		if not seen[id] then
			juice.forget(v)
			if v.dead then if v.orb then gui.set_enabled(v.orb, false) end juice.bury(v) else gui.delete_node(v.root) end
			if v.shade then gui.delete_node(v.shade) gui.delete_node(v.bar) end
			if v.bub then gui.delete_node(v.bub) end
			views[id] = nil
		end
	end
end

-- ==================================================================== ПОЛЕ
local function sheet(parent, name, y0, y1, color) return img(parent, "leaf", 960, (y0 + y1) / 2, 2560, y1 - y0, color, name) end
--- Даль, земля и воздух арены. Работает и без боя: этим же рисуется меню.
function M.place(key)
	local o = M.has(key) and PLACE[key] or PLACE.flat -- не скачалась: бой пройдёт на поляне, правила арены останутся
	load_place(o.art)
	local q, night = P.arenas[o.art], o.night
	place, clock = o, 0
	-- за краями снимка: небо и земля одним цветом
	local function fill(y, h, c) local n = gui.new_box_node(v3(960, y, 0), v3(9000, h, 0)) gui.set_color(n, v4(c[1], c[2], c[3], 1)) gui.set_parent(n, world.back, false) end
	fill(3910, 6000, { q.top[1] * night.x, q.top[2] * night.y, q.top[3] * night.z }) fill(-3370, 6000, q.low)
	sheet(world.back, "bg", -40, 920, night)
	ambient.moon = light(world.back, 700, 540, 480, hex(o.moon), 0.12)
	for i = 1, o.rays and 4 or 0 do
		local n = img(world.back, "ray", 460 + i * 110, 430, 150 + i * 24, 1000, hex(o.moon, 0.1))
		gui.set_blend_mode(n, gui.BLEND_ADD)
		rot(n, 28 - i * 11)
		ambient[#ambient + 1] = { ray = n, ph = i * 1.7 }
	end
	life.build(o.art, world.back, { hold = hold, img = img, light = light, part = part, rot = rot, hex = hex, unit = unit, paint = paint, animate = animate }, night)
	for i = 1, 3 do ambient[#ambient + 1] = { mist = sheet(world.back, "mist", 0, 190 + i * 30, hex(o.mist, 0.3)), x = i * 900, v = 14 + i * 7, y = 40 + i * 42 } end
	if H > W then -- ниже среза земля повторяется вверх ногами и темнеет: швов нет, пустоты тоже
		local deep = q.ground[2] - q.ground[1]
		for i = 1, 2 do
			local c = i == 1 and 0.3 or 0.2
			local n = sheet(world.field, "ground", q.ground[1] - i * deep + i * 2, q.ground[2] - i * deep + i * 2, v4(c, c, c * 1.06, 1))
			if i == 1 then gui.set_scale(n, v3(1, -1, 1)) end
		end
	end
	sheet(world.field, "ground", q.ground[1], q.ground[2])
	sheet(world.field, "turf", q.turf[1], q.turf[2])
	if H > W then -- вертикальный экран: снимок плавно уходит в цвет неба и земли
		local function fade(parent, y0, y1, c)
			for i = 0, 27 do -- полосы вложены одна в другую, поэтому стыков не видно
				local y = y0 + (y1 - y0) * i / 28
				local b = gui.new_box_node(v3(960, (y + y1) / 2, 0), v3(9000, abs(y1 - y), 0))
				gui.set_color(b, v4(c[1], c[2], c[3], 0.02 + 0.3 * i / 28)) gui.set_parent(b, parent, false)
			end
		end
		local top = { q.top[1] * night.x, q.top[2] * night.y, q.top[3] * night.z }
		fade(world.back, 520, 922, top)
		if (H - fy) / s > 1300 then life.sky((H - fy) / s, top) end
		local under = gui.new_box_node(v3(960, q.ground[1] - 2 * (q.ground[2] - q.ground[1]) - 2996, 0), v3(9000, 6000, 0))
		gui.set_color(under, v4(q.low[1], q.low[2], q.low[3], 1)) gui.set_parent(under, world.field, false)
		fade(world.field, q.ground[1] + 60, q.ground[1] - 2 * (q.ground[2] - q.ground[1]) + 2, q.low)
	end
	if key == "belt" then for i = 0, 15 do ambient[#ambient + 1] = { roll = img(world.field, "roller_a", 585 + i * 50, -25, 50, 50), a = i * 40 } end end
	if key == "water" then -- вода спереди полосами по откосу ямы
		for i = 0, 5 do
			local y = -70 + i * 11
			local n = gui.new_box_node(v3(960, y + 5.5, 0), v3(2 * (200 + (y + 75.5) * 120 / 70), 11, 0))
			gui.set_color(n, v4(0.2, 0.36 + i * 0.02, 0.26, 0.5)) gui.set_parent(n, world.front, false)
		end
		for i = 1, 7 do ambient[#ambient + 1] = { wave = img(world.front, "glow", 0, 0, 170, 9, hex("d8f0b0", 0.4)), ph = i } end
	end
	if key == "jelly" then ambient.jelly = light(world.field, 960, -6, 230, PURPLE, 0.3) end
	if key == "hill" then ambient.veil = gui.new_box_node(v3(960, 440, 0), v3(9000, 6000, 0)) gui.set_color(ambient.veil, v4(0.45, 0.2, 0.7, 0)) gui.set_parent(ambient.veil, world.back, false) end
	world.grass = hold(world.front)
	sheet(world.front, "front", q.front[1], q.front[2])
	ambient[#ambient + 1] = { mist = sheet(world.front, "mist", 0, 150, hex(o.mist, 0.2)), x = 300, v = -22, y = 34 }
	for i = 1, o.few or 26 do
		local col = hex(o.fly[i % 3 == 0 and 1 or 2])
		ambient[#ambient + 1] = { fly = light(i % 4 == 0 and world.front or world.back, 0, 0, 9 + rnd() * 9, col), x = rnd() * 2100 - 90, y = 40 + rnd() * 420, ph = rnd() * 6, k = 0.5 + rnd() }
	end
end

--- fresh: бой только начался, этажи падают на место с неба.
function M.field(L, B, fresh)
	M.place(B.arena.key)
	juice.plant(place.art, B)
	-- башни
	towers = {}
	for i = 1, 2 do
		local d = i == 1 and 1 or -1
		local q = { x = battle.TX[i], hit = 0, floors = {}, ember = 0 }
		q.root = hold(world.field, q.x, 0)
		gui.set_scale(q.root, v3(d, 1, 1))
		img(q.root, "shadow", 0, 0, 300, 50)
		img(q.root, "base_a", P.base_a.x, P.base_a.y)
		q.body = hold(q.root)
		for k = 1, 3 do
			local id = "floor" .. k .. "_" .. TEAM[i]
			local f = { n = hold(q.body), id = id, y = battle.BASE + (k - 1) * battle.DISC, v = 0 }
			if fresh then f.y, f.v = f.y + 560 + k * 300 + i * 70, -300 end
			f.sprite = img(f.n, id, P[id].x, P[id].y)
			local g = ({ { 43, 40, 60 }, { -27, 46, 74 }, { -2, 50, 62 } })[k]
			f.light = light(f.n, g[1], g[2], g[3], hex("ffa040"), 0.4)
			q.floors[k] = f
		end
		q.sling = hold(q.root, 26, 0)
		img(q.sling, "sling_" .. TEAM[i], P["sling_" .. TEAM[i]].x, P["sling_" .. TEAM[i]].y)
		q.kick, q.kickv = 0, 0
		if B.sides[i].discs < 3 then for _ = B.sides[i].discs + 1, 3 do gui.delete_node(table.remove(q.floors, 1).n) end end
		juice.bar(q, i)
		towers[i] = q
	end
	sling = nil
end
--- Место на экране, где стоит точка поля.
function M.spot(x, y) return fx + x * s, fy + y * s end

local function move_towers(B, dt)
	for i = 1, 2 do
		local q, side = towers[i], B.sides[i]
		q.hit = q.hit * math.exp(-dt * 11)
		gui.set_position(q.body, v3((rnd() - 0.5) * 9 * q.hit, 0, 0))
		local top = battle.BASE
		for k, f in ipairs(q.floors) do
			local to = battle.BASE + (k - 1) * battle.DISC
			if f.y > to or f.v ~= 0 then
				f.v = f.v - 2400 * dt
				f.y = f.y + f.v * dt
				if f.y <= to then
					f.y = to
					if f.v < -160 then
						if f.v < -500 then dust(q.x - 70, f.y + 6, 4, 80) dust(q.x + 70, f.y + 6, 4, 80) juice.chunks({ "brick2" }, q.x, f.y + 10, 3, 260, { wide = 160, tall = 10, k = 0.7 }) M.thud(k == 1 and 1 or 0.6) if k == 1 then juice.gale(q.x, 500, 300) end
						elseif k == 1 then dust(q.x, 44, 8, 90) end
						f.v, q.hit = -f.v * 0.2, 0.7
					else f.v = 0 end
				end
			end
			gui.set_position(f.n, v3(0, f.y, 0))
			gui.set_alpha(f.light, 0.34 + 0.08 * sin(clock * 9 + k * 2 + i) + 0.05 * sin(clock * 23 + k))
			top = f.y + battle.DISC
		end
		local h = min(dt, 0.03)
		q.kickv = q.kickv + (-420 * q.kick - 11 * q.kickv) * h
		q.kick = q.kick + q.kickv * h
		gui.set_position(q.sling, v3(26, top - 2, 0))
		rot(q.sling, q.kick)
		juice.tower(q, i, side, dt)
		local left = side.hp / side.full
		-- раненый этаж дымит
		if left < 0.5 and side.discs > 0 then
			q.ember = q.ember - dt
			if q.ember <= 0 then
				q.ember = 0.1 + left * 0.4
				part("puff", q.x + (rnd() - 0.5) * 90, 120, { v = 40, size = 60, life = 1.6, color = v4(SMOKE.x, SMOKE.y, SMOKE.z, 0.6), dir = 1.57, arc = 0.8, grow = 1, spin = 40 })
				part("glow", q.x + (rnd() - 0.5) * 130, 90, { v = 90, size = 13, life = 1.1, color = hex("ff9a3a"), add = true, dir = 1.57, arc = 1.2 })
			end
		end
	end
end

local function move_air(B, dt)
	gui.set_alpha(ambient.moon, 0.12 + 0.02 * sin(clock * 0.7))
	for _, q in ipairs(ambient) do
		if q.ray then gui.set_alpha(q.ray, 0.035 + 0.025 * sin(clock * 0.5 + q.ph))
		elseif q.roll then q.a = q.a - (B and B.belt or 1) * 156 * dt rot(q.roll, q.a)
		elseif q.wave then gui.set_position(q.wave, v3(960 + 210 * sin(clock * 0.35 + q.ph * 1.9), -7 - q.ph * 8 + 2 * sin(clock * 1.7 + q.ph), 0)) gui.set_alpha(q.wave, 0.18 + 0.14 * sin(clock * 1.3 + q.ph * 2))
		elseif q.mist then
			q.x = q.x + (q.v + (B and B.gust or 0) * 500) * dt
			if q.x > 3300 then q.x = -1300 elseif q.x < -1400 then q.x = 3200 end
			gui.set_position(q.mist, v3(q.x, q.y + 6 * sin(clock * 0.4 + q.v), 0))
		else
			gui.set_position(q.fly, v3(q.x + 60 * sin(clock * 0.3 * q.k + q.ph), q.y + 34 * sin(clock * 0.5 * q.k + q.ph * 2), 0))
			gui.set_alpha(q.fly, max(0, 0.45 + 0.6 * sin(clock * 1.6 * q.k + q.ph * 3)))
		end
	end
	local air, gust = place.air, B and B.gust or 0
	if air == "snow" and rnd() < dt * (gust ~= 0 and 90 or 26) then
		part("glow", gust == 0 and rnd() * 2100 - 90 or 960 - gust * (700 + rnd() * 500), gust == 0 and 900 or rnd() * 900, { v = gust == 0 and 70 or 1500, size = 12, life = gust == 0 and 7 or 1.2, flat = gust == 0 and 1 or 0.4, color = v4(1, 1, 1, 0.8), dir = gust == 0 and -1.57 or gust > 0 and -0.12 or 3.26, arc = gust == 0 and 1.2 or 0.2, g = gust == 0 and -14 or 0 })
	elseif air == "spore" and rnd() < dt * 7 then part("glow", rnd() * 1920, 20 + rnd() * 60, { v = 40, size = 11, life = 5, color = hex("8affd8", 0.8), add = true, dir = 1.57, arc = 1.4 })
	elseif air == "ember" and rnd() < dt * 9 then part("glow", 1180 + rnd() * 260, 120 + rnd() * 80, { v = 90, size = 10, life = 3, color = FIRE, add = true, dir = 1.9, arc = 1.2 })
	elseif air == "ash" and rnd() < dt * 7 then part("leaf", rnd() * 2000, 860, { v = 60, size = 9, flat = 0.6, life = 6, color = v4(0.32, 0.26, 0.32, 0.8), dir = -1.8, arc = 0.8, spin = 120 }) end
	if ambient.jelly then gui.set_alpha(ambient.jelly, 0.26 + 0.07 * sin(clock * 2)) end
	if ambient.veil then
		local on = B and B.moon and 1 or 0
		ambient.lift = (ambient.lift or 0) + (on - (ambient.lift or 0)) * min(1, dt * 3)
		gui.set_alpha(ambient.veil, 0.22 * ambient.lift)
		if on == 1 and rnd() < dt * 26 then part("chip", rnd() * 1920, 10 + rnd() * 60, { v = 50, size = 20, life = 2.6, color = STONE, dir = 1.57, arc = 0.6, g = 60, spin = 120 }) end
	end
	if not B then return end
	-- метла: слетает к краю, метёт, улетает
	local c = B.sweep
	if c and not broom then broom = { n = img(world.units, "broom_a", 0, 0), y = 900, dir = c.dir } end
	if broom then
		local w, y = broom, 0
		if c then
			w.x = c.x or battle.W / 2 - c.dir * 480
			w.y = c.t < 1 and 900 or c.t < 1.6 and 900 * (1 - (c.t - 1) / 0.6) ^ 2 or 0
			w.a = c.t < 1.6 and c.dir * -14 or c.dir * (18 * sin(c.t * 20) + 4)
			if c.t > 1.6 then
				burst("leaf", w.x + c.dir * 50, 20, 2, { v = 520, size = 26, flat = 0.5, life = 1, color = LEAF, dir = c.dir > 0 and 0.7 or 2.4, arc = 1.2, g = -500, spin = 500, wide = 60 })
				part("puff", w.x, 20, { v = 120, size = 90, life = 0.8, color = v4(0.52, 0.47, 0.42, 0.5), dir = c.dir > 0 and 0.5 or 2.6, arc = 1, grow = 1, spin = 80 })
			end
		else w.y, w.x = w.y + dt * 1500, w.x + w.dir * 300 * dt if w.y > 1000 then gui.delete_node(w.n) broom = nil return end end
		local r = math.rad(w.a or 0)
		gui.set_position(w.n, v3(w.x - sin(r) * P.broom_a.y, w.y + cos(r) * P.broom_a.y, 0))
		rot(w.n, w.a or 0)
	end
end

--- Каждый кадр: dt — время боя с учётом замедления.
function M.update(B, dt)
	clock = clock + dt
	if B then M.units(B, dt) move_towers(B, dt) end
	move_air(B, dt)
	gui.set_position(world.back, v3(fx + life.update(B, dt) * s, fy, 0))
	juice.update(dt)
	move_parts(dt)
end

-- ================================================================= СОБЫТИЯ
local EV = {}
local function goo(x, y, c, n, z, v) shards("drop", x, y, n, c, z, v) burst("puff", x, y, 3, { v = 60, size = 80, life = 0.6, color = v4(c.x, c.y, c.z, 0.6), grow = 0.8 }) end
local function smoke(x, y, n, z, k) burst("puff", x, y, n, { v = 150, size = z, life = 1.1, color = v4(0.3 * k, 0.26 * k, 0.32 * k, 0.75), grow = 1, spin = 80, drag = 1.6, wide = 60 }) end
--- Боец по имени рядом с этим местом: у события нет стороны и направления.
local function near(key, x, y)
	local best, d = nil, 170
	for _, v in pairs(views) do
		if v.key == key and v.q then local z = abs(v.q.x - x) + abs(v.q.y - y) if z < d then best, d = v, z end end
	end
	return best
end
--- Взмах: светлый серп по ходу удара.
local function slash(v, x, y, r, c)
	if not v then return end
	local n = img(world.fx, "slash", x, y, r * 2, r * 2, v4(c.x, c.y, c.z, 0.9))
	gui.set_blend_mode(n, gui.BLEND_ADD)
	local d = v.q.dir
	parts[#parts + 1] = { n = n, x = x, y = y, vx = d * 260, vy = 0, g = 0, a = d > 0 and 46 or 134, w = d * -420, t = 0, life = 0.2, grow = 0.35, alpha = 0.9, drag = 0 }
end
function EV.launch(e)
	local q = towers[e.b]
	q.kickv, q.tiltv = q.kickv - 520, (q.tiltv or 0) + (e.b == 1 and 26 or -26)
	burst("leaf", e.x, e.y, 7, { v = 260, size = 20, flat = 0.5, life = 0.9, color = LEAF, g = -400, spin = 500, wide = 30 })
	flash(e.x, e.y, 90, GLOW[e.b], 0.2) juice.wave(e.x, e.y, 95, v4(GLOW[e.b].x, GLOW[e.b].y, GLOW[e.b].z, 0.7), 0.28)
end
function EV.splash(e) shards("drop", e.x, 4, 6 + min(12, math.floor(e.a / 70)), hex("9ab88a"), 18, 160 + e.a * 0.35) end
function EV.boss(e) flash(e.x, e.y - 100, 420, hex("ff4a2a"), 0.7) smoke(e.x, e.y - 60, 8, 130, 1) end
function EV.shoot(e)
	local v = near(e.a, e.x, e.y)
	local d = v and v.q.dir or 1
	flash(e.x + d * 34, e.y + 24, 70, v and GLOW[v.q.side] or WHITE, 0.16) juice.wave(e.x + d * 34, e.y + 24, 46, v4(1, 1, 1, 0.5), 0.2)
	burst("spark", e.x + d * 34, e.y + 24, 4, { v = 240, size = 26, life = 0.3, color = v and GLOW[v.q.side] or WHITE, add = true, spin = 300, dir = d > 0 and 0 or 3.14, arc = 1.4 })
end
function EV.dmg(e)
	if e.a < 12 then return end
	local n = min(7, 2 + math.floor(e.a / 40))
	burst("spark", e.x, e.y - 20, n, { v = 220 + e.a, size = 28, life = 0.3, color = hex("fff0c8"), add = true, spin = 400, drag = 2 })
	if e.a >= 90 then juice.wave(e.x, e.y - 20, 60 + min(60, e.a * 0.2), v4(1, 0.9, 0.7, 0.6), 0.25) end
end
function EV.melee(e)
	local k = LOOK[e.a] and LOOK[e.a][3]
	local v = near(e.a, e.x, e.y)
	slash(v, e.x - (v and v.q.dir or 0) * 16, e.y + 4, k == "heavy" and 92 or 46, k == "heavy" and hex("ffe6b8") or v and GLOW[v.q.side] or WHITE)
	if k == "heavy" then juice.wave(e.x, max(20, e.y - 10), 90, v4(1, 0.88, 0.65, 0.6), 0.26) juice.gale(e.x, 380, 220) end
	if k == "heavy" then dust(e.x, max(14, e.y - 40), 4, 60) shards("chip", e.x, e.y, 5, e.a == "guard" and STONE or SPLINT, 22, 320) flash(e.x, e.y, 70, hex("ffe0b0"), 0.14)
	elseif k == "slime" then shards("drop", e.x, e.y, 5, hex("6a4a5a"), 13, 260)
	else flash(e.x, e.y, 34, hex("ffe0b0"), 0.12) burst("spark", e.x, e.y, 2, { v = 160, size = 26, life = 0.25, color = hex("ffe6b0"), add = true, spin = 300 }) end
end
function EV.boom(e)
	flash(e.x, e.y, e.a * 1.5, FIRE, 0.4) flash(e.x, e.y, e.a * 0.8, WHITE, 0.16)
	burst("glow", e.x, e.y, 22, { v = 520, size = 54, life = 0.6, color = hex("ff6a1a"), add = true, drag = 3, grow = -0.5 })
	smoke(e.x, e.y, 9, 110, 1)
	burst("flame", e.x, e.y, 9, { v = 330, size = 62, flat = 1.5, life = 0.5, color = hex("ff9a3a", 0.85), add = true, drag = 2.5, grow = -0.7, up = true })
	juice.wave(e.x, e.y, e.a * 1.5, v4(1, 0.78, 0.45, 0.85), 0.36)
	juice.chunks({ "clod1", "clod2" }, e.x, e.y, 7, 620, { dir = 1.57, arc = 2.4 })
	juice.mark("scorch", e.x, e.y, nil, 7, min(1.5, e.a / 95)) juice.gale(e.x, 1100, e.a * 3.2) juice.glare(FIRE, 0.16)
end
function EV.freeze(e)
	juice.wave(e.x, e.y, e.a * 1.4, v4(0.75, 0.94, 1, 0.9), 0.42) juice.mark("puddle", e.x, e.y, v4(0.8, 1.05, 1.3, 0.7), 5, min(1.9, e.a / 75)) juice.gale(e.x, 700, e.a * 3) juice.glare(FROST, 0.12)
	flash(e.x, e.y, e.a * 1.4, FROST, 0.45)
	shards("chip", e.x, e.y, 22, FROST, 26, 620)
	burst("spark", e.x, e.y, 14, { v = 380, size = 46, life = 0.7, color = FROST, add = true, spin = 300, drag = 2 })
	burst("puff", e.x, max(30, e.y - 20), 9, { v = 170, size = 120, life = 1.2, color = v4(0.75, 0.9, 1, 0.5), grow = 0.8, drag = 1.6, wide = 120 })
end
function EV.ring(e)
	local z = e.a == 2 and 1.35 or 1
	flash(e.x, e.y, 380 * z, BREW, 0.5) flash(e.x, e.y, 160 * z, WHITE, 0.18)
	juice.wave(e.x, e.y, 330 * z, v4(0.75, 1, 0.45, 1), 0.45) juice.wave(e.x, e.y, 210 * z, v4(1, 1, 0.9, 0.8), 0.3)
	juice.chunks({ "clod1", "clod2" }, e.x, e.y, 9, 760, { dir = 1.57, arc = 2.4 })
	juice.mark("scorch", e.x, e.y, nil, 9, 1.6 * z) juice.mark("puddle", e.x, e.y, v4(0.55, 1.2, 0.3, 0.8), 6, 1.3 * z) juice.gale(e.x, 1500, 700 * z) juice.glare(BREW, 0.22)
	shards("drop", e.x, e.y, 34, BREW, 30 * z, 820)
	shards("chip", e.x, e.y, 14, hex("34323c"), 34 * z, 760)
	burst("puff", e.x, e.y, 12, { v = 220, size = 140 * z, life = 1.2, color = v4(0.34, 0.6, 0.2, 0.65), grow = 1, spin = 60, drag = 1.6, wide = 100 })
end
function EV.boing(e)
	for _, v in pairs(views) do if v.kind == "puffcap" and abs(gui.get_position(v.root).x - e.x) < 60 then v.sqv = v.sqv + 9 end end
	burst("puff", e.x, e.y, 6, { v = 180, size = 60, life = 0.8, color = v4(0.7, 0.62, 0.5, 0.6), grow = 1, drag = 1.6, wide = 60, dir = 1.57, arc = 2.4 })
end
function EV.trap(e) shards("leaf", e.x, e.y, 10, hex("5c7a34"), 26, 420) flash(e.x, e.y, 90, hex("ff5a6a"), 0.2) end
function EV.bank(e) burst("spark", e.x, e.y, 6, { v = 150, size = 34, life = 0.6, color = hex("b088ff"), add = true, spin = 300, dir = 1.57, arc = 1.6 }) end
function EV.splat(e) goo(e.x, e.y + 10, hex("4e5e2a"), 14, 20, 360) juice.gale(e.x, 500, 260) end
function EV.hop(e) dust(e.x, e.y - 20, 3, 44) end
function EV.drop(e) burst("leaf", e.x, e.y - 20, 4, { v = 320, size = 22, flat = 0.4, life = 0.5, color = hex("2a2634"), dir = -1.57, arc = 0.6 }) flash(e.x, e.y - 40, 40, WHITE, 0.12) end
function EV.jelly(e) shards("drop", e.x, e.y + 6, min(9, 3 + math.floor(e.a / 130)), hex("8a4ac0"), 18, 200 + e.a * 0.3) flash(e.x, e.y, 60, PURPLE, 0.2) end
function EV.lift() burst("bubble", 960, -20, 40, { v = 190, size = 26, life = 1.8, color = hex("c8f0d8"), dir = 1.57, arc = 0.8, wide = 620, tall = 60 }) end
function EV.bigbomb(e) flash(960, 860, 200, BREW, 0.6) end
function EV.lowgrav() flash(960, 80, 420, PURPLE, 0.8) end
function EV.bump(e) flash(e.x, e.y, 60, GLOW[e.x > 960 and 1 or 2], 0.18) burst("glow", e.x, e.y, 6, { v = 240, size = 16, life = 0.4, color = hex("ffe0b0"), add = true }) end
function EV.tap(e) flash(e.x, e.y, 40, WHITE, 0.14) end
function EV.land(e)
	if e.a <= 180 then return end
	dust(e.x, e.y + 8, min(6, 2 + math.floor(e.a / 220)), 50 + e.a * 0.04) juice.gale(e.x, min(900, e.a), 90 + e.a * 0.2)
	if e.a > 330 then
		local k = min(1.25, e.a / 700)
		juice.wave(e.x, e.y + 4, 150 * k, v4(1, 0.92, 0.76, 0.55), 0.34, 0.24) juice.mark("quake", e.x, e.y, nil, 5, k)
		juice.chunks({ "clod1", "clod2" }, e.x, e.y + 6, 2 + math.floor(3 * k), 380 * k, { dir = 1.57, arc = 2, k = 0.7 })
	end
end
function EV.stomp(e) burst("spark", e.x, e.y, 5, { v = 260, size = 34, life = 0.35, color = hex("ffe6b0"), add = true, spin = 300 }) end
function EV.tower(e)
	local q = towers[e.b]
	q.hit = min(1.4, q.hit + 0.35 + e.a / 200)
	local d = e.b == 1 and 1 or -1 -- куда смотрит башня: оттуда и бьют
	q.tiltv = (q.tiltv or 0) + d * min(60, 6 + e.a * 0.22)
	local x, y = q.x + d * 74, max(60, e.y)
	flash(x, y, 50 + min(110, e.a * 0.5), hex("ffe0a8"), 0.18)
	burst("spark", x, y, min(9, 3 + math.floor(e.a / 30)), { v = 380, size = 32, life = 0.35, color = hex("ffe6b0"), add = true, spin = 400, dir = d > 0 and 0 or 3.14, arc = 2.4 })
	juice.chunks({ "brick2", "brick1" }, x, y, min(7, 1 + math.floor(e.a / 35)), 420, { dir = d > 0 and 0.7 or 2.44, arc = 1.8, k = 0.7 })
	if e.a > 40 then juice.wave(x, y, 60 + min(120, e.a * 0.5), v4(1, 0.86, 0.6, 0.7), 0.28) end
	dust(e.x, max(50, e.y), 2, 56)
end
function EV.disc(e)
	local q = towers[e.b]
	local f = table.remove(q.floors, 1)
	if f then juice.wreck(q, e.b, f) gui.delete_node(f.n) end
	q.cracked = nil
	for _, k in ipairs(q.floors) do k.v = 210 end
	flash(q.x, 100, 360, hex("ffc070"), 0.45) flash(q.x, 100, 170, WHITE, 0.16)
	juice.rubble(q.x, 100, e.b, 11, 780) juice.gale(q.x, 1500, 800) juice.glare(hex("ffd090"), 0.3)
	juice.wave(q.x, 100, 330, v4(1, 0.85, 0.6, 1), 0.45) juice.wave(q.x, 100, 190, v4(1, 1, 1, 0.9), 0.28)
	burst("puff", q.x, 90, 12, { v = 190, size = 130, life = 1.2, color = v4(0.5, 0.46, 0.44, 0.7), grow = 1, spin = 60, drag = 1.6, wide = 130, tall = 60 })
	burst("glow", q.x, 100, 16, { v = 420, size = 20, life = 1.1, color = hex("ff9a3a"), add = true, g = -300, wide = 80 })
	if e.a == 0 then juice.fall(q.x, e.b) juice.toss(q, e.b, 150) end
end
function EV.over(e) if e.a == 1 or e.a == 2 then juice.party(e.a == 1 and 3 or 2) end end
function EV.die(e)
	local how, x, y = LOOK[e.a] and LOOK[e.a][4], e.x, e.y
	local v = near(e.a, x, y)
	if v and v.q.kind ~= "shot" and not v.q.d.flat then
		v.dead = true
		juice.wave(x, y, 70 + v.q.r, v4(1, 0.95, 0.85, 0.7), 0.28)
		if how == "goo" and e.a ~= "bomb" then juice.mark("puddle", x, y, e.a == "splitter" and v4(GOO[e.b].x * 1.7, GOO[e.b].y * 1.7, GOO[e.b].z * 1.7, 0.85) or v4(0.62, 0.74, 0.3, 0.85), 6, v.q.r / 40) end
		if how == "wood" then juice.chunks({ "plank" }, x, y, 5, 480) elseif how == "stone" then juice.chunks({ "brick1", "brick2" }, x, y, 6, 480) end
	end
	local c, big = GLOW[e.b] or BREW, cards.by[e.a] and cards.by[e.a].r > 40
	if how == "goo" then goo(x, y, e.a == "splitter" and GOO[e.b] or e.a == "bomb" and BREW or hex("5a6a30"), 18, 24, 480)
	elseif how == "wood" or how == "stone" then shards("chip", x, y, big and 20 or 11, how == "wood" and SPLINT or STONE, big and 34 or 24, 560) dust(x, y, 6, 80) flash(x, y, big and 170 or 100, c, 0.4)
	elseif how == "leaf" then shards("leaf", x, y, 18, hex("6a7a3a"), 30, 480) smoke(x, y, 5, 80, 1.6) flash(x, y, 120, c, 0.35)
	elseif how == "smoke" then flash(x, y + 20, 150, c, 0.4) smoke(x, y + 20, 8, 80, 1.1) end
	if how == "feather" or how == "smoke" then burst("leaf", x, y + 10, how == "smoke" and 9 or 7, { v = 260, size = 28, flat = 0.4, life = 1.5, color = hex("1e1c28"), g = -160, spin = 300, drag = 1.6 }) flash(x, y, 70, c, 0.25) end
end
M.tools = { img = img, hold = hold, light = light, part = part, burst = burst, shards = shards, dust = dust, flash = flash, streak = streak, rot = rot, paint = paint, thud = function(k) M.thud(k) end, pop = function() if M.salute then M.salute() end end }
M.juice = juice
function M.event(e) life.event(e) if EV[e.id] then EV[e.id](e) end end

-- ================================================================= РОГАТКА
--- Выбранный боец сидит в рогатке, при натяжении уходит назад вместе с жилой.
function M.aim(B, key, aim)
	if sling and sling.key ~= key then
		gui.delete_node(sling.v.root)
		for _, n in ipairs(sling.band) do gui.delete_node(n) end
		sling = nil
	end
	if not key then return end
	if not sling then
		sling = { key = key, band = {} }
		local function band() local n = gui.new_box_node(v3(), v3(10, 7, 0)) gui.set_pivot(n, gui.PIVOT_W) gui.set_color(n, hex("4a3424")) gui.set_parent(n, world.units, false) return n end
		sling.band[1] = band()
		sling.v = unit(world.units, key, 1)
		sling.band[2] = band()
	end
	local x, y = B:sling(1)
	local pull = aim and aim.pow > 0.02 and aim.pow * 78 or 6
	local a = aim and aim.pow > 0.02 and aim.ang or 0
	local full = aim and aim.pow > 0.9 and (aim.pow - 0.9) * 22 or 0
	local bx, by = x - cos(a) * pull + (rnd() - 0.5) * full, y - sin(a) * pull + 2 + (rnd() - 0.5) * full
	towers[1].kickv = towers[1].kickv + (aim and aim.pow or 0) * 26
	gui.set_position(sling.v.root, v3(bx, by + 8, 0))
	local o = bounds(key)
	local z = 0.78 * min(1, 120 / max(o.w, o.h))
	gui.set_scale(sling.v.root, v3(z, z, 1))
	rot(sling.v.root, math.deg(a) * 0.35)
	animate(sling.v, IDLE, 1 / 60)
	for i, o in ipairs({ { -13, 6 }, { 14, 2 } }) do
		local px, py = x + o[1], y + o[2]
		local dx, dy = bx - 8 - px, by - 4 - py
		gui.set_position(sling.band[i], v3(px, py, 0))
		gui.set_size(sling.band[i], v3(math.sqrt(dx * dx + dy * dy), 9 - 4 * (aim and aim.pow or 0), 0))
		rot(sling.band[i], math.deg(math.atan2(dy, dx)))
	end
end

-- =============================================================== ИНТЕРФЕЙС
function M.plaque(parent, x, y, k) return img(parent, "plaque_a", x, y + 10 * k, P.plaque_a.w * k, P.plaque_a.h * k) end
function M.gem(parent, x, y, z, on) return img(parent, on and "gem_a" or "gem_b", x, y, z, z) end
function M.card(parent, x, y, w)
	local q = { n = hold(parent, x, y), x = x, y = y, k = w / P.card_a.w, up = 0 }
	gui.set_scale(q.n, v3(q.k, q.k, 1))
	q.glow = light(q.n, 0, 0, 170, hex("ffc060"), 0)
	q.frame = img(q.n, "card_a", 0, 0, P.card_a.w, P.card_a.h, nil, "ui")
	gui.play_flipbook(q.frame, "card1")
	q.halo = light(q.n, 0, 10, 80, hex("7a6a9a"), 0.4)
	return q
end
function M.draw_card(q, key, ok, on, dt)
	if q.key ~= key then
		if q.v then gui.delete_node(q.v.root) end
		q.key, q.v = key, unit(q.n, key, 1)
		gui.play_flipbook(q.frame, "card" .. cards.by[key].rar)
		local o = bounds(key)
		local z = min(2, 118 / o.w, 112 / o.h)
		local black = LOOK[key][4] == "feather" -- чёрных птиц подсвечивает сзади
		gui.set_color(q.halo, black and hex("9ab8d8", 0.75) or hex("7a6a9a", 0.4))
		gui.set_scale(q.halo, black and v3(1.15, 1.15, 1) or v3(1, 1, 1))
		gui.set_position(q.v.root, v3(-o.x * z, 12 - o.y * z, 0))
		gui.set_scale(q.v.root, v3(z, z, 1))
		q.lit = nil
	end
	animate(q.v, IDLE, ok and dt or 0)
	local hot = q.flash and q.flash > 0.02 and q.flash or 0
	if q.lit ~= ok or hot > 0 or q.hot then
		q.lit, q.hot = ok, hot > 0
		local c, l = ok and WHITE or q.dim or v4(0.38, 0.38, 0.46, 1), 1 + hot * 1.3
		paint(q.v, v4(c.x * l, c.y * l, c.z * l, 1))
		gui.set_color(q.frame, ok and v4(l, l, l, 1) or v4(0.6, 0.6, 0.66, 1))
		if q.v.orb then gui.set_enabled(q.v.orb, ok) end
	end
	q.up = q.up + ((on and 1 or 0) - q.up) * min(1, dt * 16)
	gui.set_alpha(q.glow, max(0.75 * q.up, hot * 0.9))
	local y = (q.lift or 22) * u * q.up
	gui.set_position(q.n, v3(q.x + (q.dx or 0), q.y + (q.dy or 0) + y, 0))
	if q.zoom then gui.set_scale(q.n, v3(q.k * q.zoom, q.k * q.zoom, 1)) rot(q.n, q.turn or 0) end
	return y
end
return M

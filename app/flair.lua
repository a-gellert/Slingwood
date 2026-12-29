-- Сочность меню: летящие в кошелёк монеты, лучи за наградой, искры, конфетти, блик на кнопке. Живёт на своём слое поверх окон.
local ui, forest, audio = require("app.ui"), require("app.forest"), require("src.platform.audio")
local M = {}
local v3, v4 = vmath.vector3, vmath.vector4
local sin, cos, rnd, max, min = math.sin, math.cos, math.random, math.max, math.min
local bits, late, layer = {}, {}, nil
local img = function(...) return forest.tools.img(...) end

--- Слой пересоздаётся вместе с окнами, но летящее не теряет: просто поднимается наверх.
function M.top()
	if not layer then layer = ui.layer("flair") end
	gui.move_above(layer, nil)
end
function M.reset() layer, bits, late = ui.layer("flair"), {}, {} end
function M.wait(t, fn) late[#late + 1] = { t = t, fn = fn } end
local function add(n, o)
	if #bits > 220 then gui.delete_node(n) return end
	o.n, o.t, o.a = n, 0, o.a or rnd() * 360
	bits[#bits + 1] = o
end
--- Искры и осколки из точки. o: { n, v, size, color, id, g, life, up }
function M.burst(x, y, o)
	M.top()
	for i = 1, o.n or 16 do
		local a, v, z = (o.dir or rnd() * 6.283) + (o.dir and (rnd() - 0.5) * (o.arc or 1) or 0), o.v * (0.35 + 0.8 * rnd()), (o.size or 40) * (0.6 + 0.8 * rnd())
		local c = o.colors and o.colors[rnd(#o.colors)] or o.color or ui.C.gold
		local n = img(layer, o.id or "spark", x, y, z, z * (o.flat or 1), c)
		if not o.solid then gui.set_blend_mode(n, gui.BLEND_ADD) end
		add(n, { x = x, y = y, vx = cos(a) * v, vy = sin(a) * v, g = o.g or -500, life = (o.life or 0.8) * (0.7 + 0.6 * rnd()), w = (rnd() - 0.5) * (o.spin or 500), drag = o.drag or 1.4, alpha = c.w })
	end
end
--- Кольцо от удара.
function M.wave(x, y, r, color, life)
	M.top()
	local n = img(layer, "wave", x, y, r * 2, r * 2, color)
	gui.set_blend_mode(n, gui.BLEND_ADD)
	add(n, { x = x, y = y, vx = 0, vy = 0, g = 0, a = 0, w = 0, drag = 0, life = life or 0.4, alpha = color.w, wave = true })
end
--- Вспышка на весь экран.
function M.glare(color, a)
	if forest.juice.calm then return end
	M.top()
	local n = ui.box(layer, 0, ui.VH / 2, ui.VW + 60, ui.VH + 60, "white", v4(color.x, color.y, color.z, a))
	gui.set_blend_mode(n, gui.BLEND_ADD)
	add(n, { x = 0, y = ui.VH / 2, vx = 0, vy = 0, g = 0, a = 0, w = 0, drag = 0, life = 0.35, alpha = a, still = true })
end
--- Лучи за наградой: кладутся на слой окна и крутятся, пока оно открыто.
function M.rays(parent, x, y, r, color, a)
	local g = ui.hold(parent, x, y)
	for i = 1, 10 do
		local h = r * (i % 2 == 0 and 1 or 0.72)
		local arm = ui.hold(g)
		gui.set_euler(arm, v3(0, 0, i * 36))
		local n = img(arm, "beam", 0, h / 2, r * 0.36, h, v4(color.x, color.y, color.z, (a or 0.4) * (i % 2 == 0 and 1 or 0.6)))
		gui.set_blend_mode(n, gui.BLEND_ADD)
	end
	local c = img(g, "glow", 0, 0, r * 1.5, r * 1.5, v4(color.x, color.y, color.z, (a or 0.4) * 0.9))
	gui.set_blend_mode(c, gui.BLEND_ADD)
	gui.animate(g, "euler.z", 360, gui.EASING_LINEAR, 26, 0, nil, gui.PLAYBACK_LOOP_FORWARD)
	return g
end
--- Блик пробегает по кнопке раз в несколько секунд. Обрезан по её краям.
function M.shine(parent, w, h)
	local clip = ui.box(parent, 0, 0, w - 26, h - 26, "white", v4(1, 1, 1, 1))
	gui.set_clipping_mode(clip, gui.CLIPPING_MODE_STENCIL) gui.set_clipping_visible(clip, false)
	local n = img(clip, "ray", -w * 0.8, 0, h * 0.7, h * 2.2, v4(1, 0.95, 0.75, 0.55))
	gui.set_blend_mode(n, gui.BLEND_ADD) gui.set_euler(n, v3(0, 0, -20))
	local function run()
		pcall(function()
			gui.set_position(n, v3(-w * 0.8, 0, 0))
			gui.animate(n, "position.x", w * 0.8, gui.EASING_INOUTSINE, 0.9, 2.4, run)
		end)
	end
	run()
end
--- Монеты вылетают горстью и по одной уходят в кошелёк. hit(доля долетевших) на каждую.
function M.fly(icon, n, x0, y0, x1, y1, hit)
	M.top()
	for i = 1, n do
		local a, r = i / n * 6.283 + rnd(), 60 + rnd() * 120
		local p = ui.pic(layer, icon, x0, y0, 54, true)
		gui.set_scale(p, v3(0.2, 0.2, 1))
		add(p, { path = { x0, y0, x0 + cos(a) * r * 1.4, y0 + sin(a) * r, x1, y1 }, life = 0.72 + i * 0.045, wait = i * 0.045, hit = hit and function() hit(i / n) end, alpha = 1 })
	end
end
--- Победное конфетти сыплется сверху.
function M.confetti(n)
	M.top()
	local c = { ui.C.gold, ui.C.me, ui.C.foe, ui.C.good, ui.C.ruby }
	for i = 1, n do
		M.wait(rnd() * 1.6, function()
			local z = 20 + rnd() * 16
			local x, y = (rnd() - 0.5) * ui.VW, ui.VH + 30
			add(img(layer, "chip", x, y, z, z * 0.6, c[rnd(#c)]), { x = x, y = y, vx = (rnd() - 0.5) * 160, vy = -160 - rnd() * 160, g = -90, life = 4.5, w = (rnd() - 0.5) * 900, drag = 0.3, alpha = 1, flip = 5 + rnd() * 6 })
		end)
	end
end

function M.update(dt)
	for i = #late, 1, -1 do
		local q = late[i]
		q.t = q.t - dt
		if q.t <= 0 then table.remove(late, i) q.fn() end
	end
	for i = #bits, 1, -1 do
		local q = bits[i]
		q.t = q.t + dt
		local k = q.t / q.life
		if k >= 1 then
			gui.delete_node(q.n)
			table.remove(bits, i)
			if q.hit then q.hit() end
		elseif q.path then
			local p, t = q.path, q.t - q.wait
			if t > 0 then
				local z = q.life - q.wait
				local f = t / z
				local e = f < 0.4 and 1 - (1 - f / 0.4) ^ 3 or 1
				local g = f < 0.4 and 0 or ((f - 0.4) / 0.6) ^ 2.4
				local x, y = p[1] + (p[3] - p[1]) * e, p[2] + (p[4] - p[2]) * e
				gui.set_position(q.n, v3(x + (p[5] - x) * g, y + (p[6] - y) * g, 0))
				local s = e * (1 - 0.25 * g)
				gui.set_scale(q.n, v3(s, s, 1)) gui.set_euler(q.n, v3(0, 0, q.a * 0.1 + 200 * f))
			end
		elseif q.wave then
			local z = 0.12 + 0.88 * (1 - (1 - k) ^ 3)
			gui.set_scale(q.n, v3(z, z, 1)) gui.set_alpha(q.n, q.alpha * (1 - k) ^ 1.3)
		elseif q.still then gui.set_alpha(q.n, q.alpha * (1 - k) ^ 2)
		else
			local d = max(0, 1 - q.drag * dt)
			q.vx, q.vy, q.a = q.vx * d, q.vy * d + q.g * dt, q.a + q.w * dt
			q.x, q.y = q.x + q.vx * dt, q.y + q.vy * dt
			gui.set_position(q.n, v3(q.x, q.y, 0)) gui.set_euler(q.n, v3(0, 0, q.a))
			if q.flip then gui.set_scale(q.n, v3(1, sin(q.t * q.flip), 1)) end
			gui.set_alpha(q.n, q.alpha * min(1, 2.4 * (1 - k)))
		end
	end
end
return M

-- Детали интерфейса: рамки, подписи, кнопки, полоски. Размеры даны в единицах интерфейса, M.u — сколько в них точек экрана.
local bridge, audio = require("src.platform.test_bridge"), require("src.platform.audio")
local parts = require("app.ui_parts")
local M = { W = 1280, H = 720, u = 1, buttons = {}, depth = 0 }
local v3, v4 = vmath.vector3, vmath.vector4
local function hex(s, a) return v4(tonumber(s:sub(1, 2), 16) / 255, tonumber(s:sub(3, 4), 16) / 255, tonumber(s:sub(5, 6), 16) / 255, a or 1) end
M.hex = hex
M.C = { text = hex("f4ead6"), dim = hex("b8a890"), dark = hex("14101a"), ink = hex("3a2a20"), gold = hex("ffd27a"), good = hex("a4e070"), bad = hex("ff7a68"), me = hex("5ab8f0"), foe = hex("f0663c"), white = hex("ffffff"), ruby = hex("ff8098"), rare = { hex("d8c8b0"), hex("8ad0ff"), hex("d0a0ff") } }
local C = M.C
local PIV = { w = gui.PIVOT_W, e = gui.PIVOT_E, n = gui.PIVOT_N, s = gui.PIVOT_S }
local layers = {}

function M.fit()
	M.W, M.H = window.get_size()
	if M.W < 10 or M.H < 10 then M.W, M.H = 1280, 720 end
	M.tall = M.H > M.W
	M.u = M.tall and math.min(M.W / 1080, M.H / 1640) or math.min(M.H / 1080, M.W / 1560)
	M.VW, M.VH = M.W / M.u, M.H / M.u -- размер экрана в единицах интерфейса
end
--- Пустой слой: прежний удаляется со всем, что на нём. Его дети меряются единицами интерфейса, ноль внизу посередине.
function M.layer(name, raw)
	if layers[name] then gui.delete_node(layers[name]) end
	local n = gui.new_box_node(raw and v3() or v3(M.W / 2, 0, 0), v3())
	gui.set_visible(n, false)
	if not raw then gui.set_scale(n, v3(M.u, M.u, 1)) end
	layers[name] = n
	return n
end
function M.hold(parent, x, y)
	local n = gui.new_box_node(v3(x or 0, y or 0, 0), v3())
	gui.set_visible(n, false)
	gui.set_parent(n, parent, false)
	return n
end
function M.box(parent, x, y, w, h, img, color, pivot)
	local n = gui.new_box_node(v3(x, y, 0), v3(w, h, 0))
	gui.set_size_mode(n, gui.SIZE_MODE_MANUAL)
	gui.set_texture(n, "ui")
	gui.play_flipbook(n, img or "white")
	gui.set_size(n, v3(w, h, 0))
	if color then gui.set_color(n, color) end
	if pivot then gui.set_pivot(n, PIV[pivot]) end
	gui.set_parent(n, parent, false)
	return n
end
--- Картинка высотой h, ширина по её пропорциям; fit: вписать в квадрат.
function M.pic(parent, id, x, y, h, fit)
	local q = parts[id]
	local w = h * q.w / q.h
	if fit and w > h then w, h = h, h * q.h / q.w end
	return M.box(parent, x, y, w, h, id)
end
--- Рамка тянется, а края остаются своей толщины; k: толщина краёв.
function M.frame(parent, id, x, y, w, h, k, color)
	local q = parts[id]
	k = k or 1
	k = math.min(k, w / (q.sx * 2 + 4), q.sy > 0 and h / (q.sy * 2 + 2) or 9)
	local n = M.box(parent, x, y, w / k, h / k, id, color)
	gui.set_slice9(n, v4(q.sx, q.sy, q.sx, q.sy))
	gui.set_scale(n, v3(k, k, 1))
	return n
end
local function width(str) return resource.get_text_metrics(gui.get_font_resource("main"), str).width end
--- w: не шире этого, иначе буквы мельче.
function M.text(parent, x, y, str, size, color, pivot, w)
	local n = gui.new_text_node(v3(x, y, 0), str)
	gui.set_font(n, "main")
	local k = size / 52
	if w then local m = width(str) if m * k > w then k = w / m end end
	gui.set_scale(n, v3(k, k, 1))
	gui.set_color(n, color or C.text)
	gui.set_outline(n, v4(0.05, 0.04, 0.07, color == C.ink and 0 or 1))
	if pivot then gui.set_pivot(n, PIV[pivot]) end
	gui.set_parent(n, parent, false)
	return n
end
function M.retext(n, str, size, w)
	gui.set_text(n, str)
	local k = size / 52
	if w then local m = width(str) if m * k > w then k = w / m end end
	gui.set_scale(n, v3(k, k, 1))
end
--- Подпись в несколько строк шириной w, не выше h.
function M.para(parent, x, y, str, size, color, w, h)
	local n = M.text(parent, x, y, str, size, color)
	local font = gui.get_font_resource("main")
	for _ = 1, 8 do
		local k = size / 52
		local m = resource.get_text_metrics(font, str, { width = w / k, line_break = true })
		if not h or m.height * k <= h then break end
		size = size * 0.92
	end
	local k = size / 52
	gui.set_size_mode(n, gui.SIZE_MODE_MANUAL)
	gui.set_line_break(n, true)
	gui.set_size(n, v3(w / k, 60, 0))
	gui.set_scale(n, v3(k, k, 1))
	return n
end
function M.bar(parent, x, y, w, h, f, color)
	M.frame(parent, "f_bar", x, y, w, h, h / 44)
	local iw, ih = w - h * 0.32, h * 0.62
	f = math.max(0, math.min(1, f))
	if f > 0 then
		local fw = math.max(ih * 1.25, iw * f)
		return M.frame(parent, "f_fill", x - iw / 2 + fw / 2, y, fw, ih, ih / 32, color or C.me)
	end
end
function M.dot(parent, x, y, n)
	local d = M.hold(parent, x, y)
	M.box(d, 0, 0, 40, 40, "round", hex("c8281e"))
	M.text(d, 0, 0, tostring(n or "!"), 27, C.white)
	gui.animate(d, "scale", v3(1.14, 1.14, 1), gui.EASING_INOUTSINE, 0.6, 0, nil, gui.PLAYBACK_LOOP_PINGPONG)
	return d
end

-- ================================================================= КНОПКИ
--- Невидимая область нажатия. node: что сжимается под пальцем. Координаты в единицах слоя.
function M.hot(id, x, y, w, h, fn, node, o)
	local b = { id = id, x = M.W / 2 + x * M.u, y = y * M.u, w = w * M.u, h = h * M.u, fn = fn, node = node, depth = M.depth }
	for k, v in pairs(o or {}) do b[k] = v end
	if node then b.scale = gui.get_scale(node) end
	M.buttons[#M.buttons + 1] = b
	bridge.set_button(id, b.x, M.H - b.y)
	return b
end
--- o: { label, icon, img, size, color, sub, off, sound, k }
function M.button(parent, id, x, y, w, h, o, fn)
	local n = M.hold(parent, x, y)
	local f = M.frame(n, o.img or "f_wood", 0, 0, w, h, o.k or h / 92)
	if o.off then gui.set_color(f, v4(0.5, 0.48, 0.52, 1)) end
	local size, ty = o.size or h * 0.36, o.sub and h * 0.14 or h * 0.02
	if o.icon then
		local ih = o.icon_h or h * 0.56
		if o.label then
			local room = w - 44 - ih
			local tw = math.min(room, width(o.label) * size / 52)
			local x0 = -(ih + 10 + tw) / 2
			M.pic(n, o.icon, x0 + ih / 2, ty, ih, true)
			M.text(n, x0 + ih + 10, ty, o.label, size, o.color, "w", room)
		else M.pic(n, o.icon, 0, h * 0.02, ih, true) end
	elseif o.label then M.text(n, 0, ty, o.label, size, o.color, nil, w - 36) end
	if o.sub then M.text(n, 0, -h * 0.24, o.sub, h * 0.19, C.text, nil, w - 36) end
	return n, M.hot(id, x, y, w, h, fn, n, { sound = o.sound, off = o.off })
end
function M.clear(depth)
	for i = #M.buttons, 1, -1 do if M.buttons[i].depth >= (depth or 0) then table.remove(M.buttons, i) end end
	bridge.clear_buttons()
	for _, b in ipairs(M.buttons) do bridge.set_button(b.id, b.x, M.H - b.y) end
end
--- Нажать можно только то, что сверху: под открытым окном кнопки спят.
function M.find(x, y)
	for i = #M.buttons, 1, -1 do
		local b = M.buttons[i]
		if b.depth == M.depth and math.abs(x - b.x) <= b.w / 2 and math.abs(y - b.y) <= b.h / 2 then return b end
	end
end
function M.press(b, on)
	if b.node and b.scale then pcall(gui.animate, b.node, "scale", b.scale * (on and 0.91 or 1), on and gui.EASING_OUTQUAD or gui.EASING_OUTBACK, on and 0.06 or 0.24) end
end
function M.click(b)
	if b.sound ~= false then audio.play(b.off and "deny" or b.sound or "click") end
	b.fn()
end
--- Окно или картинка появляется с лёгким прыжком.
function M.pop(n, from, delay)
	local s = gui.get_scale(n)
	gui.set_scale(n, s * (from or 0.8))
	gui.animate(n, "scale", s, gui.EASING_OUTBACK, 0.28, delay or 0)
end
function M.time(sec)
	sec = math.max(0, math.ceil(sec))
	local t = require("src.platform.i18n").t
	if sec >= 86400 then return t("t_day", math.floor(sec / 86400), math.floor(sec % 86400 / 3600)) end
	if sec >= 3600 then return t("t_hour", math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
	if sec >= 60 then return t("t_min", math.floor(sec / 60), sec % 60) end
	return t("t_sec", sec)
end
return M

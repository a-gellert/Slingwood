-- Меню: главная, карты, лавка, поход, лига и окна поверх них. Всё рисуется заново из данных игрока: M.redraw().
local ui, forest, tiles, flair = require("app.ui"), require("app.forest"), require("app.tiles"), require("app.flair")
local cards, arenas, E, CAMP = require("src.data.cards_db"), require("src.data.arenas_db").list, require("src.data.economy_db"), require("src.data.campaign_db")
local P, goods, prog, shop, clock = require("src.meta.profile"), require("src.meta.goods"), require("src.meta.progress"), require("src.meta.shop"), require("src.meta.clock")
local portal, iap, audio, i18n = require("src.platform.portal"), require("src.platform.iap"), require("src.platform.audio"), require("src.platform.i18n")
local C, T, hex, v3, v4 = ui.C, i18n.t, ui.hex, vmath.vector3, vmath.vector4
local M = { page = "home", pop = nil }
-- M.play(о чём бой), M.scene(арена): ставит app/game.gui_script
local L, tick, toasts, stage_at, chapter = {}, {}, {}, nil, nil
local boards = {}

local function save(quiet) P.save(quiet) end
local function every(fn) tick[#tick + 1] = { fn = fn, pop = ui.depth > 0 } end -- раз в четверть секунды, пока экран не сменится

-- ================================================================ СООБЩЕНИЯ
--- dx: сдвиг вбок, add: рядом с прошлым сообщением, а не вместо него.
function M.toast(str, color, icon, dx, add)
	if not L.top then return end
	if not add then for i = #toasts, 1, -1 do pcall(gui.delete_node, toasts[i]) toasts[i] = nil end end
	local ty = ui.VH * (not M.pop and 0.56 or ui.tall and 0.84 or 0.95)
	local n = ui.hold(L.top, dx or 0, ty)
	local t = ui.text(n, icon and 30 or 0, 0, str, 40, color or C.text, nil, ui.VW - 160)
	local w = resource.get_text_metrics(gui.get_font_resource("main"), str).width * gui.get_scale(t).x
	local back = ui.box(n, 0, 0, w + 120 + (icon and 60 or 0), 84, "soft", hex("14101a", 0.92))
	gui.move_below(back, t)
	if icon then ui.pic(n, icon, -w / 2 - 14, 0, 56, true) end
	toasts[#toasts + 1] = n
	ui.pop(n, 0.6)
	gui.animate(n, "position.y", ty + (M.pop and 12 or 60), gui.EASING_INQUAD, 0.5, 1.5)
	gui.animate(n, "color.w", 0, gui.EASING_INQUAD, 0.4, 1.6, function(_, node) pcall(gui.delete_node, node) end)
	for _, q in ipairs({ t, back }) do gui.animate(q, "color.w", 0, gui.EASING_INQUAD, 0.35, 1.6) gui.animate(q, "outline.w", 0, gui.EASING_INQUAD, 0.3, 1.6) end
end

--- Кошелёк показывает прежнее число, монеты летят в него, счёт догоняет.
local purses = {}
local function pour(got)
	local x, y = 0, ui.VH * 0.52
	local list = { { "i_coin", got.gold or 0 }, { "i_ruby", got.rubies or 0 }, { "i_cup", got.cups or 0 } }
	for i, q in ipairs(list) do
		local p = purses[q[1]]
		if q[2] > 0 and p then
			local from = p.v - q[2]
			gui.set_text(p.txt, i18n.num(from))
			flair.fly(q[1], math.min(14, 5 + math.floor(math.log(q[2] + 1) * 1.3)), x + (i - 2) * 130, y, p.x, p.y, function(f)
				if purses[q[1]] ~= p then return end
				gui.set_text(p.txt, i18n.num(math.floor(from + q[2] * f + 0.5)))
				gui.set_scale(p.n, v3(1.16, 1.16, 1)) gui.animate(p.n, "scale", v3(1, 1, 1), gui.EASING_OUTBACK, 0.22)
				flair.burst(p.x, p.y, { n = 2, v = 260, size = 30, life = 0.4 })
				audio.play("tick", 1 + f * 0.7, 0.5)
			end)
		end
	end
end

--- Показать полученное: монеты строкой, карты и сундуки по одной.
function M.reward(out, after)
	if not out then return end
	save()
	if out.chest or #out.cards > 0 or out.wild then M.open("loot", { out = out, after = after }) return end
	audio.play(out.rubies > 0 and "gems" or "coins")
	M.due = { gold = out.gold, rubies = out.rubies }
	M.redraw()
	local two = out.gold > 0 and out.rubies > 0
	if two or out.gold > 0 then M.toast("+" .. i18n.num(out.gold), C.gold, "i_coin", two and -120 or 0) end
	if out.rubies > 0 then M.toast("+" .. i18n.num(out.rubies), C.ruby, "i_ruby", two and 120 or 0, two) end
	if after then after() end
end

--- Кнопка с роликом: награда только после досмотра.
local function video(place, fn)
	if goods.ads_left() <= 0 then M.toast(T("ad_limit"), C.bad) audio.play("deny") return end
	portal.rewarded(place, function(ok)
		if ok then goods.ad_seen() fn() save() else M.toast(T("no_ad"), C.bad) end
	end)
end
local function poor(what) audio.play("deny") M.toast(T(what), C.bad) end

--- Награда картинкой и числом.
local function prize(parent, x, y, h, g, color)
	local id, s
	if g.card then
		local d = cards.by[g.card]
		ui.pic(parent, "i_wild" .. d.rar, x, y + h * 0.14, h * 0.74)
		ui.text(parent, x, y - h * 0.38, tiles.name(g.card), h * 0.19, C.rare[d.rar], nil, h * 1.5)
		return
	elseif g.chest then id, s = "i_chest" .. g.chest, nil
	elseif g.wild then id, s = "i_wild" .. g.wild[1], "x" .. g.wild[2]
	elseif g.rubies and g.gold then
		ui.pic(parent, "i_coin", x - h * 0.24, y + h * 0.16, h * 0.5) ui.pic(parent, "i_ruby", x + h * 0.24, y + h * 0.16, h * 0.5)
		ui.text(parent, x, y - h * 0.36, i18n.num(g.gold) .. " + " .. g.rubies, h * 0.2, color or C.text, nil, h * 1.4)
		return
	elseif g.rubies then id, s = "i_ruby", tostring(g.rubies)
	else id, s = "i_coin", i18n.num(g.gold or 0) end
	ui.pic(parent, id, x, y + (s and h * 0.12 or 0), h * (s and 0.66 or 0.8), true)
	if s then ui.text(parent, x, y - h * 0.38, s, h * 0.24, color or C.text, nil, h * 1.2) end
end

-- ================================================================= ГЛАВНАЯ
local function side_button(id, x, y, icon, label, n, fn, o)
	local g = ui.hold(L.menu, x, y)
	ui.frame(g, "f_slot", 0, 0, 128, 128, 0.62)
	ui.pic(g, icon, 0, 14, 76, true)
	ui.text(g, 0, -44, label, 22, C.text, nil, 118)
	if n and n ~= 0 then ui.dot(g, 54, 54, n ~= true and n or nil) end
	ui.hot(id, x, y, 128, 128, fn, g, o)
	return g
end
--- Дорога кубков одной строкой: сколько до следующей ступени и что за неё дают.
local function road_bar(parent, y, w)
	local best, i, far = P.data.best, prog.road_next(), nil
	for z = #E.ROAD, 1, -1 do if E.ROAD[z][1] > best then far = z end end
	local whole = prog.road_state(i) == "taken"
	ui.bar(parent, -30, y, w, 42, far and best / E.ROAD[far][1] or 1, hex("e0a030"))
	ui.text(parent, -30, y, whole and T("road_done") or far and i18n.num(best) .. " / " .. i18n.num(E.ROAD[far][1]) or i18n.num(best), 24)
	if whole then return end
	local n, g = prog.road_ready(), ui.hold(parent, w / 2 + 16, y + 8)
	ui.frame(g, "f_slot", 0, 0, 104, 104, 0.5)
	prize(g, 0, 0, 92, E.ROAD[i][2])
	if n > 0 then ui.dot(g, 44, 44, n) end
end
local PAGE = {}
function PAGE.home()
	local d, tall = P.data, ui.tall
	local at = P.arena()
	-- арена и дорога
	local ty = ui.VH - (tall and 236 or 158)
	local plate = ui.hold(L.menu, 0, ty)
	ui.text(plate, 0, 44, T("a_" .. arenas[at].key), 44, C.text, nil, 700)
	road_bar(plate, -14, 520)
	ui.hot("road", 0, ty - 6, 660, 120, function() M.open("road") end, plate)
	-- сундуки
	local w = tall and 244 or 196
	local cy = tall and 330 or 232
	local x0 = tall and 0 or -230
	for k = 1, E.SLOTS do
		local x = x0 + (k - 2.5) * (w + 12)
		local c = d.chests[k]
		local g = ui.hold(L.menu, x, cy)
		local bg = ui.frame(g, "f_slot", 0, 0, w, w * 0.94, 0.7)
		if c then
			local st, left = goods.chest_state(k)
			local pic = ui.pic(g, "i_chest" .. c.k, 0, w * 0.12, w * 0.56)
			local t = ui.text(g, 0, -w * 0.3, "", w * 0.13, C.text, nil, w - 30)
			local function show()
				local s, l = goods.chest_state(k)
				ui.retext(t, s == "ready" and T("tap_open") or s == "open" and ui.time(l) or s == "wait" and T("locked") .. ", " .. ui.time(l) or T("waits") .. ", " .. ui.time(l), w * 0.13, w - 30)
				gui.set_color(t, s == "ready" and C.good or s == "open" and C.gold or s == "wait" and C.text or C.dim)
				if s == "ready" and st ~= "ready" then M.redraw() end
			end
			show() every(show)
			if st == "ready" then
				gui.set_color(bg, v4(1.25, 1.2, 0.95, 1))
				gui.move_above(flair.rays(g, 0, w * 0.1, w * 0.62, C.gold, 0.3), bg)
				gui.animate(pic, "euler.z", 5, gui.EASING_INOUTSINE, 0.18, 0, nil, gui.PLAYBACK_LOOP_PINGPONG)
			elseif st == "open" then ui.pic(g, "i_clock", w * 0.36, w * 0.32, 46) end
			ui.hot("chest" .. k, x, cy, w, w * 0.94, function()
				if goods.chest_state(k) == "ready" then M.reward(goods.open_chest(k)) else M.open("chest", { i = k }) end
			end, g)
		else
			gui.set_color(bg, v4(0.8, 0.8, 0.85, 0.75))
			ui.para(g, 0, 0, T("slot"), w * 0.105, C.dim, w - 50)
		end
	end
	-- в бой
	local bx, by, bw, bh = tall and 0 or 452, tall and 580 or 214, tall and 560 or 410, tall and 176 or 150
	local fight = ui.button(L.menu, "fight", bx, by, bw, bh, { img = "f_gold", label = T("fight"), icon = "i_swords", size = bh * 0.42, icon_h = bh * 0.62 }, function() M.play({ kind = "cups" }) end)
	gui.animate(fight, "scale", v3(1.035, 1.035, 1), gui.EASING_INOUTSINE, 0.8, 0, nil, gui.PLAYBACK_LOOP_PINGPONG)
	flair.shine(fight, bw, bh)
	-- кнопки по краям
	local ex, ey = ui.VW / 2 - (tall and 84 or 92), ui.VH - (tall and 420 or 200)
	side_button("tasks", -ex, ey, "i_scroll", T("tasks"), prog.tasks_ready(), function() M.open("tasks") end)
	side_button("gift", -ex, ey - 148, "i_gift", T("gift"), prog.gift() and true, function() M.open("gift") end)
	side_button("practice", ex, ey - 148, "i_swords", T("practice"), nil, function() M.play({ kind = "practice" }) end)
	local ready = goods.sack_left() <= 0
	local g = side_button("sack", ex, ey, "i_sack", ready and T("free") or T("sack"), ready and true, function()
		if goods.sack_left() > 0 then M.toast(ui.time(goods.sack_left()), C.text, "i_clock") audio.play("deny") else M.reward(goods.take_sack()) end
	end, { sound = false })
	if not ready then local t = ui.text(g, 0, -84, "", 21, C.text) local function show() ui.retext(t, ui.time(goods.sack_left()), 21) if goods.sack_left() <= 0 then M.redraw() end end show() every(show) end
end

--- Рука показывает новичку, что дальше. Рисуется поверх нижних кнопок.
local function guide()
	local d, tall = P.data, ui.tall
	if M.page ~= "home" or M.pop then return end
	local x, y, key
	if d.tutorial == 1 and goods.chest_state(1) == "ready" then x, y, key = tall and -384 or -614, tall and 330 or 232, "tut_chest"
	elseif d.tutorial == 2 and goods.ready() > 0 then x, y, key = -math.min(230, (ui.VW - 16) / 5), tall and 84 or 60, "tut_cards"
	else return end
	local h = ui.pic(L.menu, "i_hand", x + 40, y - 50, 130)
	gui.set_euler(h, v3(0, 0, 18))
	gui.animate(h, "position", v3(x + 24, y - 20, 0), gui.EASING_INOUTSINE, 0.5, 0, nil, gui.PLAYBACK_LOOP_PINGPONG)
	local ty = tall and 740 or 400
	ui.box(L.menu, 0, ty, 860, 84, "soft", hex("14101a", 0.8))
	ui.text(L.menu, 0, ty, T(key), 38, C.gold, nil, 800)
end

-- =================================================================== КАРТЫ
local swap -- карта, которую ставят в колоду
local function in_deck(k) for i, q in ipairs(P.data.deck) do if q == k then return i end end end
function PAGE.cards()
	local d, tall = P.data, ui.tall
	local top, low = ui.VH - 116, tall and 176 or 132
	local cost = 0
	for _, k in ipairs(d.deck) do cost = cost + cards.by[k].cost / 8 end
	local dw, dh, cw, ch, dx, dy, gx, gy, cols, gap
	gap = 14
	if tall then
		local free = top - low - 130
		local k = math.min(1.15, free / 1540)
		dw, cw, cols = 218 * k, 148 * math.min(1.1, k * 1.04), 6
		dx, dy, gx = 0, top - 66, 0
		dh, ch = dw * 1.4, cw * 1.44
		gy = dy - 2 * (dh + gap) - 78
	else
		local free = top - low - 64
		cw = math.min(140, (free - 3 * gap) / 4 / 1.42) cols = 6
		dw = math.min(178, (free - 60 - gap) / 2 / 1.42)
		dh, ch = dw * 1.4, cw * 1.44
		local wide = 4 * (dw + gap) + 50 + 6 * (cw + gap)
		dx, gx = -wide / 2 + 2 * (dw + gap), wide / 2 - 3 * (cw + gap)
		dy, gy = top - 40, top - 40
	end
	local title = ui.text(L.menu, dx, dy, swap and T("pick") or T("deck") .. ", " .. T("deck_cost", cost), 32, swap and C.gold or C.text, nil, 4 * dw)
	for i, k in ipairs(d.deck) do
		local x, y = dx + ((i - 1) % 4 - 1.5) * (dw + gap), dy - 40 - dw * 0.59 - math.floor((i - 1) / 4) * (dh + gap)
		local n = tiles.card(L.menu, "menu", x, y, dw, k, { level = d.lv[k], progress = true, id = "deck" .. i, hot = function()
			if swap then d.deck[i], swap = swap, nil save() audio.play("take") M.redraw() else M.open("card", { key = k }) end
		end })
		if swap then gui.animate(n, "euler.z", i % 2 == 0 and 2 or -2, gui.EASING_INOUTSINE, 0.12, 0, nil, gui.PLAYBACK_LOOP_PINGPONG) end
	end
	if swap then
		local y = tall and gy + 6 or dy - 60 - 2 * (dh + gap)
		ui.button(L.menu, "cancel", dx, math.max(low + 46, y), 260, 76, { label = T("cancel") }, function() swap = nil M.redraw() end)
	end
	local own = 0
	for _ in pairs(d.lv) do own = own + 1 end
	if not (tall and swap) then ui.text(L.menu, gx, gy, T("collection") .. " " .. own .. "/" .. #cards.list, 32) end
	local list = {}
	for _, q in ipairs(cards.list) do list[#list + 1] = q end
	table.sort(list, function(a, b)
		local x, y = d.lv[a.key] and 1 or 0, d.lv[b.key] and 1 or 0
		if x ~= y then return x > y end
		if x == 0 and a.arena ~= b.arena then return a.arena < b.arena end
		return a.id < b.id
	end)
	for i, q in ipairs(list) do
		local x, y = gx + ((i - 1) % cols - (cols - 1) / 2) * (cw + gap), gy - 40 - cw * 0.59 - math.floor((i - 1) / cols) * (ch + gap)
		local have = d.lv[q.key]
		tiles.card(L.menu, "menu", x, y, cw, q.key, { owned = have ~= nil, level = have, progress = true, fresh = have and not d.seen[q.key], dim = have and in_deck(q.key), hot = function() d.seen[q.key] = have and true or nil M.open("card", { key = q.key }) end })
	end
end

-- ==================================================================== ЛАВКА
function PAGE.shop()
	local s, tall = shop.deals(), ui.tall
	local items = {}
	local function add(q) items[#items + 1] = q end
	add({ id = "pack", title = T("pack_free"), draw = function(n, w) ui.pic(n, "i_wild2", -w * 0.13, 22, w * 0.42) ui.pic(n, "i_wild1", w * 0.12, 14, w * 0.42) end, off = s.free, img = "f_green", label = s.free and T("taken") or T("ad"), icon = not s.free and "i_play" or nil,
		fn = function() if s.free then return end video("card", function() M.reward(shop.free_pack()) end) end, hide = not portal.rewarded_supported() })
	for i, q in ipairs(s.list) do
		local got = s.got[tostring(i)]
		add({ id = "deal" .. i, title = tiles.name(q[1]), draw = function(n, w) tiles.card(n, "menu", 0, 22, w * 0.5, q[1], { count = "x" .. q[2], dim = got }) end, off = got, label = got and T("bought") or tostring(q[3]), icon = not got and "i_coin" or nil,
			fn = function() if got then return end local r = shop.buy_deal(i) if r then audio.play("buy") M.reward(r) else poor("need_gold") end end })
	end
	for k = 2, 4 do add({ id = "sc" .. k, title = T("chest" .. k), draw = function(n, w) ui.pic(n, "i_chest" .. k, 0, 20, w * 0.52) end, label = tostring(E.CHEST_PRICE[k]), icon = "i_ruby", fn = function() local r = shop.buy_chest(k) if r then M.reward(r) else poor("no_rubies") end end }) end
	for i, q in ipairs(E.GOLD_PACKS) do add({ id = "gold" .. i, title = T("gold_n", q[1]), draw = function(n, w) ui.pic(n, i == 1 and "i_coin" or "i_sack", 0, 20, w * 0.44) end, label = tostring(q[2]), icon = "i_ruby", fn = function() local r = shop.buy_gold(i) if r then audio.play("buy") M.reward(r) else poor("no_rubies") end end }) end
	for _, p in ipairs(E.IAP) do
		local price = iap.price(p.id)
		if price and not (p.once and P.data.bought[p.id]) then
			local r = p.give.rubies
			add({ id = p.id, title = p.once and T("p_" .. p.id) or T("p_rubies", r), note = p.once and T("p_" .. p.id .. "_d"), draw = function(n, w) ui.pic(n, p.icon, 0, p.once and 48 or 20, w * (p.once and 0.3 or 0.34 + r / 6000)) end, img = "f_green", label = price, fn = function() M.buy(p.id) end })
		end
	end
	for i = #items, 1, -1 do if items[i].hide then table.remove(items, i) end end
	local top, low = ui.VH - (tall and 180 or 160), tall and 176 or 132
	local cols = tall and 3 or math.max(5, math.ceil(#items / 2))
	local rows = math.ceil(#items / cols)
	local gap = 16
	local w = math.min((ui.VW - 40) / cols - gap, 330)
	local h = math.min((top - low) / rows - gap, w * 1.36)
	w = math.min(w, h * 1.05)
	local t = ui.text(L.menu, 0, top + 30, "", 28, C.text)
	local function show() ui.retext(t, T("deals") .. ". " .. T("refresh", ui.time(clock.to_day())), 28, ui.VW - 60) end
	show() every(show)
	for i, q in ipairs(items) do
		local r = math.floor((i - 1) / cols)
		local n_row = math.min(cols, #items - r * cols)
		local x, y = ((i - 1) % cols - (n_row - 1) / 2) * (w + gap), top - h / 2 - r * (h + gap)
		local n = ui.hold(L.menu, x, y)
		ui.frame(n, "f_slot", 0, 0, w, h, 0.9)
		ui.text(n, 0, h / 2 - 34, q.title, math.min(27, w * 0.105), C.text, nil, w - 40)
		q.draw(n, math.min(w, h * 0.82))
		if q.note then ui.para(n, 0, -h * 0.13, q.note, 20, C.dim, w - 40, h * 0.22) end
		ui.button(L.menu, q.id, x, y - h / 2 + 50, w - 36, 68, { img = q.img or "f_wood", label = q.label, icon = q.icon, size = 28, off = q.off, k = 0.7 }, q.fn)
	end
end
function M.buy(id)
	if iap.busy() then return end
	iap.buy(id, function(p) local r = shop.product(p) save() M.bought = r return r end, function(how)
		if how == "ok" then portal.set_noads(P.data.noads) audio.play("buy") M.reward(M.bought) elseif how == "cancel" then M.toast(T("pay_fail"), C.bad) end
	end)
end

-- ==================================================================== ПОХОД
local function rules(q)
	local s, r = {}, q.rule
	if r.boss then s[#s + 1] = T("boss", tiles.name(r.boss)) end
	if r.mana then s[#s + 1] = T("r_mana") end
	if r.events then s[#s + 1] = T("r_events") end
	if r.foe then s[#s + 1] = T("r_short") end
	if r.start then s[#s + 1] = T("r_start") end
	return table.concat(s, ". ")
end
function PAGE.march()
	local now, tall = prog.stage(), ui.tall
	stage_at = stage_at or now
	chapter = chapter or math.ceil(stage_at / 5)
	local top = ui.VH - (tall and 190 or 150)
	ui.text(L.menu, 0, top, chapter .. ". " .. T("a_" .. arenas[chapter].key), 46, C.text, nil, 640)
	local got = 0
	for i = chapter * 5 - 4, chapter * 5 do got = got + (P.data.stars[i] or 0) end
	ui.pic(L.menu, "i_star", -34, top - 56, 40) ui.text(L.menu, -4, top - 56, got .. "/15", 30, C.gold, "w")
	local ax = math.min(ui.VW / 2 - 70, 460)
	for _, s in ipairs({ -1, 1 }) do
		if chapter + s >= 1 and chapter + s <= #arenas then
			local n = ui.hold(L.menu, s * ax, top - 10)
			ui.frame(n, "f_slot", 0, 0, 100, 100, 0.5)
			local a = ui.pic(n, "i_arrow", 0, 0, 52)
			if s == 1 then gui.set_scale(a, v3(-1, 1, 1)) end
			ui.hot(s < 0 and "prev" or "nextc", s * ax, top - 10, 120, 120, function() chapter = chapter + s stage_at = math.min(math.max(chapter * 5 - 4, math.min(now, chapter * 5)), 30) M.scene(chapter) M.redraw() end, n, { sound = "page" })
			if s == 1 and math.ceil(now / 5) > chapter then ui.dot(n, 44, 44) end
		end
	end
	-- тропа
	local y0, step, wave = tall and ui.VH * 0.7 or ui.VH * 0.6, tall and 200 or 250, tall and { 90, -110 } or { 60, -20 }
	local px, py
	for k = 1, 5 do
		local i = (chapter - 1) * 5 + k
		local x, y = (k - 3) * step, y0 + wave[k % 2 + 1]
		if px then for j = 1, 5 do local f = j / 6 ui.box(L.menu, px + (x - px) * f, py + (y - py) * f, 15, 15, "round", prog.stage_open(i) and C.gold or hex("5a5060")) end end
		px, py = x, y
	end
	for k = 1, 5 do
		local i = (chapter - 1) * 5 + k
		local x, y = (k - 3) * step, y0 + wave[k % 2 + 1]
		local open, stars, boss = prog.stage_open(i), P.data.stars[i] or 0, CAMP.list[i].rule.boss
		local n, z = ui.hold(L.menu, x, y), (boss and 164 or 132) * (tall and 1.16 or 1)
		if stage_at == i then local g = ui.box(n, 0, 0, z * 1.3, z * 1.3, "round", hex("ffc860", 0.35)) gui.animate(g, "scale", v3(1.1, 1.1, 1), gui.EASING_INOUTSINE, 0.7, 0, nil, gui.PLAYBACK_LOOP_PINGPONG) end
		ui.frame(n, "f_slot", 0, 0, z, z, 0.6, open and v4(1.3, 1.15, 0.95, 1) or v4(0.75, 0.75, 0.8, 1))
		if boss then ui.pic(n, "i_boss", 0, 8, z * 0.62, true) elseif open then ui.text(n, 0, 6, tostring(i), 54, stars > 0 and C.gold or C.text) end
		if not open then ui.pic(n, "i_lock", 0, 4, 58) end
		if stars > 0 or i == now then for j = 1, 3 do ui.pic(n, j <= stars and "i_star" or "i_star0", (j - 2) * 42, -z / 2 - 6 + (j == 2 and -8 or 0), 42) end end
		ui.hot("stage" .. i, x, y, z, z + 20, function() if open then stage_at = i M.redraw() else poor("stage_locked") end end, n)
	end
	-- о бое
	local q = CAMP.list[stage_at]
	local w, h = math.min(ui.VW - 40, tall and 1000 or 1120), tall and 460 or 300
	local y = (tall and 190 or 140) + h / 2
	local n = ui.hold(L.menu, 0, y)
	ui.frame(n, "f_panel", 0, 0, w, h, 0.8)
	local left = -w / 2 + 48
	ui.text(n, left, h / 2 - 58, T("stage", stage_at) .. ". " .. T("stage_lv", math.floor(q.lv + 0.5)), 36, C.text, "w", w - (tall and 90 or 480))
	local r = rules(q)
	local tw = tall and w - 96 or w - 470
	local info = ui.para(n, left + tw / 2, tall and h / 2 - 118 or h / 2 - 120, r ~= "" and r or T("ai_" .. arenas[q.arena].key), 27, r ~= "" and C.gold or C.text, tw, 60)
	ui.para(n, left + tw / 2, tall and h / 2 - 196 or h / 2 - 190, q.rule.mine and T("stage_star2") or T("stage_star"), 23, C.dim, tw, 60)
	local first = (P.data.stars[stage_at] or 0) == 0
	local gx = tall and -w / 2 + 190 or w / 2 - 212
	local gy = tall and -h / 2 + 100 or 60
	if first then prize(n, gx - 70, gy, 104, { gold = q.gold }) prize(n, gx + 70, gy, 104, q.card and { card = q.card } or { rubies = 3 * q.rubies })
	else ui.pic(n, "i_check", gx - 70, gy, 54, true) ui.text(n, gx - 30, gy, T("done"), 30, C.good, "w", 200) end
	local bx, by = tall and w / 2 - 250 or w / 2 - 212, tall and -h / 2 + 100 or -h / 2 + 78
	ui.button(L.menu, "march", bx, y + by, 340, 116, { img = "f_gold", label = T("fight"), icon = "i_swords", size = 44, off = not prog.stage_open(stage_at) }, function()
		if prog.stage_open(stage_at) then M.play({ kind = "march", stage = stage_at }) end
	end)
end

-- ===================================================================== ЛИГА
function PAGE.league()
	local l, tall = prog.league(), ui.tall
	local need = E.LEAGUE[l.rank]
	local top = ui.VH - (tall and 150 or 120)
	local cx = tall and 0 or -ui.VW / 4 + 10
	local cw = math.min(tall and ui.VW - 60 or ui.VW / 2 - 60, 900)
	local k = tall and 1 or math.min(1, (top - 140) / 800)
	local y = top - 130 * k
	ui.pic(L.menu, "i_lg" .. l.rank, cx, y, 220 * k)
	y = y - 150 * k
	ui.text(L.menu, cx, y, T("lg" .. l.rank), 50 * k, C.gold, nil, cw)
	y = y - 62 * k
	ui.bar(L.menu, cx, y, cw - 60, 52 * k, l.points / need, hex("e0a030"))
	ui.text(L.menu, cx, y, T("lg_points", l.points, need), 28 * k)
	y = y - 124 * k
	local step = (cw - 60) / 5
	for i, q in ipairs(E.LEAGUE_STEPS) do
		local x, st = cx + (i - 3) * step, prog.league_state(i)
		local w = math.min(step - 14, 150)
		local n = ui.hold(L.menu, x, y)
		ui.frame(n, "f_slot", 0, 0, w, 150 * k, 0.6, st == "ready" and v4(1.4, 1.3, 0.9, 1) or nil)
		prize(n, 0, 10, 100 * k, E.league_gift(i, l.rank))
		if st == "taken" then ui.box(n, 0, 0, w - 12, 150 * k - 12, "soft", hex("14101a", 0.6)) ui.pic(n, "i_check", 0, 0, 60, true)
		elseif st == "wait" then ui.text(n, 0, -62 * k, tostring(math.ceil(need * q[1])), 20 * k, C.dim) else ui.dot(n, w / 2 - 8, 62 * k) end
		ui.hot("step" .. i, x, y, w, 150 * k, function() if st == "ready" then M.reward(prog.take_league(i)) end end, n, { sound = st ~= "ready" and "deny" or false })
	end
	y = y - 126 * k
	ui.para(L.menu, cx, y, l.rank < #E.LEAGUE and T("lg_info", need) or T("lg_top"), 26 * k, C.text, cw - 60, 70 * k)
	y = y - 62 * k
	local t = ui.text(L.menu, cx, y, "", 26 * k, C.dim)
	local function show() ui.retext(t, T("lg_left", ui.time(clock.to_league())), 26 * k) end
	show() every(show)
	-- таблица площадки
	local bw, by1 = cw, tall and y - 50 or top + 10
	local by0 = tall and 190 or 140
	local bx = tall and 0 or ui.VW / 4 - 10
	local bh = by1 - by0
	if bh < 180 then return end
	local n = ui.hold(L.menu, bx, by0 + bh / 2)
	ui.frame(n, "f_panel", 0, 0, bw, bh, 0.8)
	ui.text(n, 0, bh / 2 - 56, T("lg_table"), 34, C.text, nil, bw - 80)
	local kind = portal.board_type()
	local rows = boards.league
	if kind ~= "in_game" then
		ui.para(n, 0, 0, T("lg_none"), 26, C.dim, bw - 120)
		if kind == "native" then ui.button(L.menu, "native", bx, by0 + 90, 300, 84, { label = T("open") }, function() portal.board_native("league") end) end
	elseif not rows then
		ui.text(n, 0, 0, T("lg_wait"), 26, C.dim)
		if not boards.asked then
			boards.asked = true
			portal.board_entries("league", function(list)
				boards.league, boards.asked = list or {}, nil
				if M.page == "league" and not M.pop then M.redraw() end
			end)
		end
	elseif #rows == 0 then ui.para(n, 0, 0, T("lg_empty"), 26, C.dim, bw - 120)
	else
		local login = portal.can_authorize()
		local rh = 50
		local fit = math.floor((bh - 130 - (login and 90 or 0)) / rh)
		local shown, mine = {}, nil
		for _, q in ipairs(rows) do if q.me then mine = q end end
		for i = 1, math.min(#rows, fit) do shown[i] = rows[i] end
		if mine and #shown > 0 then local there for _, q in ipairs(shown) do there = there or q.me end if not there then shown[#shown] = mine end end
		for i, q in ipairs(shown) do
			local yy = bh / 2 - 110 - (i - 1) * rh
			if q.me then ui.box(n, 0, yy, bw - 80, rh - 4, "soft", hex("c98a3a", 0.5)) end
			ui.text(n, -bw / 2 + 84, yy, tostring(q.rank), 26, q.rank <= 3 and C.gold or C.dim)
			ui.text(n, -bw / 2 + 124, yy, q.name ~= "" and q.name or q.me and T("me") or T("player"), 26, C.text, "w", bw - 300)
			ui.text(n, bw / 2 - 60, yy, i18n.num(q.score % 100000), 26, C.gold, "e")
		end
		if login then ui.button(L.menu, "login", bx, by0 + 74, bw - 160, 78, { img = "f_green", label = T("lg_login"), size = 26 }, function() portal.authorize(function(ok) if ok then boards.league = nil M.on_login() end M.redraw() end) end) end
	end
end

-- ===================================================================== ОКНА
local POP = {}
--- Рамка окна с крестиком. Возвращает узел окна.
local function window(w, h, title, o)
	o = o or {}
	w, h = math.min(w, ui.VW - 24), math.min(h, ui.VH - 40)
	local cy = o.y or ui.VH / 2
	local n = ui.hold(L.pop, 0, cy)
	ui.frame(n, "f_panel", 0, 0, w, h, 1)
	if title then
		ui.frame(n, "f_ribbon", 0, h / 2 - 8, math.min(w * 0.86, 640), 96, 1.6)
		ui.text(n, 0, h / 2 - 2, title, 38, C.text, nil, math.min(w * 0.86, 640) - 200)
	end
	if not o.lock then
		ui.hot("shade", 0, ui.VH / 2, 9000, 9000, M.close, nil, { sound = "back" })
		ui.hot("inside", 0, cy, w, h, function() end, nil, { sound = false })
		local x = ui.hold(n, w / 2 - 40, h / 2 - 40)
		ui.frame(x, "f_red", 0, 0, 78, 78, 0.66) ui.pic(x, "i_cross", 0, 1, 40)
		ui.hot("close", w / 2 - 40, cy + h / 2 - 40, 96, 96, M.close, x, { sound = "back" })
	end
	if M.fresh_pop then ui.pop(n, 0.86) end
	return n, w, h, cy
end

function POP.card(a)
	local key, d = a.key, P.data
	local q, lv = cards.by[key], d.lv[a.key]
	local tall = ui.tall
	local n, w, h, cy = window(tall and 960 or 1120, tall and 1120 or 700, tiles.name(key))
	local cw = 300
	local cx, ty = tall and -w / 2 + 210 or -w / 2 + 220, tall and h / 2 - 270 or h / 2 - 262
	local card = tiles.card(n, "pop", cx, ty, cw, key, { owned = lv ~= nil, level = lv, progress = true })
	local rx = cx + cw / 2 + 50
	local rw = w / 2 - rx - 50
	ui.text(n, rx, ty + 190, T("rar" .. q.rar) .. (lv and ", " .. T("lvl", lv) or ""), 30, C.rare[q.rar], "w", rw - 60)
	ui.para(n, rx + rw / 2, ty + 116, tiles.info(key), 29, C.text, rw, 96)
	-- числа, зелёным: что даст следующий уровень
	local k = cards.power(lv or 1)
	local up = lv and lv < cards.MAX_LEVEL and cards.power(lv + 1) / k - 1
	local rows = { { "s_cost", q.cost } }
	if q.hp and q.hp > 1 then rows[#rows + 1] = { "s_hp", q.hp * k, true } end
	if q.dmg then rows[#rows + 1] = { "s_dmg", q.dmg * k, true, q.n } end
	if q.tower then rows[#rows + 1] = { "s_tower", q.tower * k, true, q.n } end
	if q.push and q.push > 0 then rows[#rows + 1] = { "s_push", q.push / 10 } end
	if q.life then rows[#rows + 1] = { "s_time", q.life, sec = true } end
	for i, r in ipairs(rows) do
		local y = ty + 30 - (i - 1) * 48
		if i % 2 == 1 then ui.box(n, rx + rw / 2, y, rw + 16, 46, "soft", hex("ffffff", 0.06)) end
		ui.text(n, rx, y, T(r[1]), 27, C.dim, "w", rw * 0.5)
		local v = math.floor(r[2] + 0.5) .. (r[4] and r[4] > 1 and " x" .. r[4] or "")
		local plus = up and r[3] and "+" .. math.max(1, math.floor(r[2] * up + 0.5)) or nil
		ui.text(n, rx + rw - (plus and 86 or 0), y, r.sec and T("t_sec", r[2]) or v, 29, C.text, "e")
		if plus then ui.text(n, rx + rw, y, plus, 26, C.good, "e") end
	end
	local by = -h / 2 + (tall and 210 or 96)
	if not lv then
		ui.para(n, 0, by + (tall and -60 or 0), T("not_found", T("a_" .. arenas[q.arena].key)), 32, C.gold, w - 120)
		return
	end
	local how, wild = goods.can_upgrade(key)
	local bw = tall and w - 120 or w / 2 - 70
	local ux, uy = tall and 0 or -bw / 2 - 12, by
	if how == "max" then ui.text(n, ux, uy, T("max"), 40, C.gold)
	else
		local _, _, gold = goods.need(key)
		ui.button(L.pop, "upgrade", ux, cy + uy, bw, 124, { img = "f_green", label = T("up") .. "  " .. gold, icon = "i_coin", size = 42, off = how ~= "ok", sub = how == "cards" and T("need_cards") or how == "gold" and T("need_gold") or wild > 0 and T("with_wild", wild) or nil, sound = false }, function()
			if how ~= "ok" then poor(how == "cards" and "need_cards" or "need_gold") return end
			local _, tower = goods.upgrade(key)
			if d.tutorial == 2 then d.tutorial = 3 end
			save()
			audio.play("upgrade")
			M.redraw()
			local col = C.rare[q.rar]
			flair.glare(col, 0.22) flair.wave(cx, cy + ty, 330, v4(col.x, col.y, col.z, 0.9), 0.5) flair.wave(cx, cy + ty, 210, v4(1, 1, 1, 0.8), 0.35)
			flair.burst(cx, cy + ty, { n = 26, v = 760, size = 54, colors = { col, C.gold, C.white }, life = 0.9 })
			flair.burst(cx, cy + ty - 120, { n = 12, v = 520, size = 22, color = C.gold, id = "glow", g = 340, dir = 1.57, arc = 1.6, life = 1.1 })
			M.toast(tower and T("tower_up", (P.tower())) or tiles.name(key) .. ". " .. T("upgraded", d.lv[key]), tower and C.gold or C.good, tower and "i_lg4" or nil)
			if tower then audio.play("new_card") end
		end)
	end
	local dx, dy = tall and 0 or bw / 2 + 12, tall and by - 126 or by
	if in_deck(key) then ui.pic(n, "i_check", dx - 110, dy, 48, true) ui.text(n, dx - 66, dy, T("in_deck"), 34, C.good, "w", bw - 120)
	else ui.button(L.pop, "put", dx, cy + dy, bw, tall and 104 or 124, { label = T("put"), size = 40 }, function() swap = key M.close() M.show("cards") end) end
end

function POP.chest(a)
	local c = P.data.chests[a.i]
	if not c then M.close() return end
	local q, k = E.CHESTS[c.k], E.chest_k(c.arena)
	local n, w, h, cy = window(780, 800, T("chest" .. c.k))
	ui.pic(n, "i_chest" .. c.k, 0, h / 2 - 210, 230)
	ui.text(n, 0, h / 2 - 368, T("chest_in", math.floor(q.n * k + 0.5), math.floor(q.rare * k + 0.5)), 31, C.text, nil, w - 90)
	if q.epic > 0 then ui.text(n, 0, h / 2 - 412, T("chest_epic", q.epic), 29, C.rare[3], nil, w - 90) end
	ui.text(n, 0, h / 2 - (q.epic > 0 and 456 or 412), T("chest_gold", math.floor(q.gold * k)), 29, C.gold, nil, w - 90)
	local st, left = goods.chest_state(a.i)
	local y = -h / 2 + 220
	if st == "wait" then ui.button(L.pop, "start", 0, cy + y, w - 140, 112, { img = "f_green", label = T("chest_start", ui.time(left)), icon = "i_clock", size = 36 }, function() goods.start_chest(a.i) save() M.close() end)
	elseif st == "busy" then ui.para(n, 0, y, T("chest_busy"), 30, C.dim, w - 120)
	else
		local t = ui.text(n, 0, y + (portal.rewarded_supported() and 76 or 20), "", 40, C.gold)
		local function show() local s, l = goods.chest_state(a.i) if s == "ready" then M.close() return end ui.retext(t, ui.time(l), 40) end
		show() every(show)
		if portal.rewarded_supported() then ui.button(L.pop, "cut", 0, cy + y - 16, w - 140, 104, { img = "f_green", label = left <= E.AD_CUT and T("chest_ad1") or T("chest_ad"), icon = "i_play", size = 36 }, function()
			video("chest", function()
				goods.cut_chest(a.i, E.AD_CUT)
				if goods.chest_state(a.i) == "ready" then M.pop = nil M.reward(goods.open_chest(a.i)) else M.redraw() end
			end)
		end) end
	end
	local price = E.speed_price(left)
	ui.button(L.pop, "now", 0, cy - h / 2 + 90, w - 140, 104, { label = T("chest_now") .. "  " .. price, icon = "i_ruby", size = 34, sound = false }, function()
		if P.data.rubies < price then poor("no_rubies") return end
		M.pop = nil
		M.reward(goods.open_chest(a.i, true))
	end)
end

--- Добыча: сундук, потом по одной вещи на нажатие, в конце всё вместе.
function POP.loot(a)
	local out = a.out
	if not a.items then
		a.items, a.step = {}, out.chest and 0 or 1
		if out.gold > 0 then a.items[#a.items + 1] = { gold = out.gold } end
		if out.rubies > 0 then a.items[#a.items + 1] = { rubies = out.rubies } end
		if out.wild then a.items[#a.items + 1] = { wild = out.wild } end
		for _, c in ipairs(out.cards) do a.items[#a.items + 1] = { c = c } end
	end
	ui.box(L.pop, 0, ui.VH / 2, ui.VW + 40, ui.VH + 40, "white", hex("0c0812", 0.6))
	local cy, tall = ui.VH * 0.56, ui.tall
	local q = a.items[a.step]
	local function go()
		if a.wait and socket.gettime() < a.wait then return end
		a.step = a.step + 1
		if a.step > #a.items + (#a.items > 1 and 1 or 0) then
			if P.data.tutorial == 1 then P.data.tutorial = 2 save() end
			local after = a.after
			M.due = { gold = out.gold, rubies = out.rubies }
			M.close()
			if after then after() end
			return
		end
		a.wait = socket.gettime() + 0.16
		M.redraw()
	end
	ui.hot("shade", 0, ui.VH / 2, 9000, 9000, go, nil, { sound = false })
	local chest = out.chest or a.chest
	if a.step == 0 then
		flair.rays(L.pop, 0, cy, 520, ({ C.text, C.me, C.rare[3], C.gold })[chest] or C.gold, 0.3)
		local g = ui.pic(L.pop, "i_chest" .. chest, 0, cy + 500, 380)
		gui.animate(g, "position.y", cy, gui.EASING_OUTBOUNCE, 0.6)
		gui.animate(g, "scale", v3(1.06, 0.95, 1), gui.EASING_INOUTSINE, 0.27, 0.7, nil, gui.PLAYBACK_LOOP_PINGPONG)
		if a.said ~= 0 then flair.wait(0.24, function() flair.burst(0, cy - 150, { n = 14, v = 480, size = 120, id = "puff", solid = true, color = v4(0.55, 0.5, 0.46, 0.5), g = 0, drag = 3, dir = 0, arc = 0.5 }) flair.burst(0, cy - 150, { n = 14, v = 480, size = 120, id = "puff", solid = true, color = v4(0.55, 0.5, 0.46, 0.5), g = 0, drag = 3, dir = 3.14, arc = 0.5 }) end) end
		gui.animate(g, "euler.z", 4, gui.EASING_INOUTSINE, 0.09, 0.7, nil, gui.PLAYBACK_LOOP_PINGPONG)
		ui.text(L.pop, 0, cy + 320, T("chest" .. chest), 52, C.gold)
		ui.text(L.pop, 0, cy - 300, T("tap_open"), 44, C.good)
		if a.said ~= 0 then a.said = 0 audio.play("land_big") end
		return
	end
	local fresh = a.said ~= a.step
	a.said = a.step
	if q then
		if chest then
			local g = ui.pic(L.pop, "i_open" .. chest, 0, cy - (tall and 480 or 352), tall and 290 or 212)
			if fresh then ui.pop(g, a.step == 1 and 0.7 or 0.88) end
			if fresh and a.step == 1 then
				audio.play("chest") flair.glare(C.gold, 0.35)
				flair.wave(0, cy - 200, 520, v4(1, 0.85, 0.5, 0.9), 0.5)
			end
			local left = #a.items - a.step
			if left > 0 then ui.text(L.pop, 190, cy - (tall and 480 or 340), "x" .. left, 46, C.text) end
		end
		local rar = q.c and cards.by[q.c[1]].rar or q.wild and q.wild[1] or 0
		local col = rar > 0 and C.rare[rar] or C.gold
		local big = q.c and q.c[3] or rar == 3
		flair.rays(L.pop, 0, cy + 30, big and 760 or 540, col, big and 0.5 or 0.3)
		local n = ui.hold(L.pop, 0, cy)
		if q.c then
			tiles.card(n, "pop", 0, 40, 330, q.c[1], { count = "x" .. q.c[2], progress = not q.c[3] })
			if q.c[3] then
				ui.text(n, 0, 300, T("new_card"), 58, C.gold)
				ui.para(n, 0, -205, tiles.info(q.c[1]), 32, C.text, math.min(800, ui.VW - 80))
			else ui.text(n, 0, 290, T("rar" .. rar), 38, C.rare[rar]) end
		else prize(n, 0, 0, 340, q, C.gold) end
		if fresh then
			gui.set_position(n, v3(0, cy - (chest and tall and 420 or chest and 300 or 260), 0)) gui.set_scale(n, v3(0.02, 0.35, 1)) gui.set_euler(n, v3(0, 0, -10))
			gui.animate(n, "position", v3(0, cy, 0), gui.EASING_OUTBACK, 0.36) gui.animate(n, "scale.y", 1, gui.EASING_OUTBACK, 0.36) gui.animate(n, "scale.x", 1, gui.EASING_OUTBACK, 0.3, 0.1) gui.animate(n, "euler.z", 0, gui.EASING_OUTBACK, 0.4)
			if chest then flair.burst(0, cy - (tall and 420 or 280), { n = 12, v = 900, size = 44, colors = { col, C.gold }, dir = 1.57, arc = 1.3, life = 0.8 }) end
			flair.wait(0.2, function()
				flair.wave(0, cy + 30, big and 460 or 300, v4(col.x, col.y, col.z, 0.8), 0.45)
				flair.burst(0, cy + 30, { n = big and 30 or 14, v = big and 900 or 560, size = big and 60 or 40, colors = { col, C.gold, C.white }, life = big and 1.1 or 0.7 })
				if big then flair.glare(col, 0.2) end
			end)
			audio.play(q.c and (q.c[3] and "new_card" or "card" .. rar) or q.gold and "coins" or q.rubies and "gems" or "card2")
		end
	else
		ui.text(L.pop, 0, ui.VH - (tall and 420 or 130), T("loot"), 60, C.gold)
		local cols = math.min(tall and 3 or 6, #a.items)
		local w = math.min(230, (ui.VW - 60) / cols - 24)
		local rows = math.ceil(#a.items / cols)
		for i, z in ipairs(a.items) do
			local r = math.floor((i - 1) / cols)
			local inrow = math.min(cols, #a.items - r * cols)
			local x, y = ((i - 1) % cols - (inrow - 1) / 2) * (w + 24), ui.VH * 0.52 + ((rows - 1) / 2 - r) * (w * 1.5)
			local n = ui.hold(L.pop, x, y)
			if z.c then tiles.card(n, "pop", 0, 0, w, z.c[1], { count = "x" .. z.c[2], fresh = z.c[3], progress = true }) else ui.frame(n, "f_slot", 0, 0, w, w * 1.17, 0.8) prize(n, 0, 0, w * 0.8, z, C.gold) end
			if fresh then ui.pop(n, 0.4, i * 0.04) end
		end
		if fresh then audio.play("take") end
	end
	ui.text(L.pop, 0, tall and 150 or 46, T("tap_next"), 28, C.dim)
end

function POP.gift()
	local now, tall = prog.gift(), ui.tall
	local n, w, h, cy = window(tall and 960 or 1240, tall and 1060 or 680, T("gift_title"))
	local at = now or (P.data.login.n - 1) % #E.LOGIN + 1
	for i, g in ipairs(E.LOGIN) do
		local cols = tall and 3 or 4
		local r, c = math.floor((i - 1) / cols), (i - 1) % cols
		local last = i == 7
		local cw, ch = tall and 270 or 268, tall and 236 or 206
		local x = (c - (cols - 1) / 2) * (cw + 14)
		if last then x = tall and 0 or (cw + 14) end
		if not tall and r == 1 then x = (c - 1.5) * (cw + 14) if last then x = 1.0 * (cw + 14) end end
		local y = h / 2 - 190 - (tall and 20 or 0) - r * (ch + 14)
		local gone = i < at or i == at and not now
		local q = ui.hold(n, x, y)
		local fw = last and (tall and w - 90 or cw * 2 + 14) or cw
		ui.frame(q, "f_slot", 0, 0, fw, ch, 0.8, i == now and v4(1.5, 1.3, 0.8, 1) or nil)
		ui.text(q, 0, ch / 2 - 32, T("day", i), 25, i == now and C.gold or C.dim)
		prize(q, 0, -14, ch * 0.62, g)
		if gone then ui.box(q, 0, 0, fw - 12, ch - 12, "soft", hex("14101a", 0.6)) ui.pic(q, "i_check", 0, 0, 70, true) end
	end
	if now then ui.button(L.pop, "take", 0, cy - h / 2 + 76, 420, 104, { img = "f_green", label = T("take"), size = 42, sound = false }, function() M.pop = nil M.reward(prog.take_gift()) end)
	else ui.text(n, 0, -h / 2 + 70, T("gift_info"), 27, C.dim, nil, w - 100) end
end

function POP.tasks()
	local t, tall = prog.tasks(), ui.tall
	local n, w, h, cy = window(tall and 1000 or 1320, tall and 1380 or 760, T("tasks"))
	for b, kind in ipairs({ "daily", "weekly" }) do
		local bw = tall and w - 80 or w / 2 - 60
		local x, y = tall and 0 or (b * 2 - 3) * (bw / 2 + 16), tall and h / 2 - 116 - (b - 1) * 620 or h / 2 - 116
		local head = ui.text(n, x, y, "", 32, C.text)
		local function show() ui.retext(head, T(kind == "daily" and "today" or "week") .. ", " .. ui.time(kind == "daily" and clock.to_day() or clock.to_week()), 30, bw) end
		show() every(show)
		local rh = 126
		for i = 1, 4 do
			local yy = y - 100 - (i - 1) * (rh + 8)
			local id = i == 4 and "all" or i
			local q, st = t[kind][i], prog.task_state(kind, id)
			local g = ui.hold(n, x, yy)
			ui.frame(g, "f_slot", 0, 0, bw, rh, 0.7, st == "ready" and v4(1.45, 1.3, 0.85, 1) or i == 4 and v4(1.1, 0.95, 1.3, 1) or nil)
			local tw = bw - 230
			local n1, need = q and q.n or 0, q and q.need or 3
			if i == 4 then n1 = 0 for _, z in ipairs(t[kind]) do if z.taken then n1 = n1 + 1 end end end
			ui.text(g, -bw / 2 + 30, 24, q and T("t_" .. q.id, q.need) or T("all_done"), 27, C.text, "w", tw)
			ui.bar(g, -bw / 2 + 30 + tw / 2, -24, tw, 36, n1 / need, st ~= "wait" and hex("6ec040") or nil)
			ui.text(g, -bw / 2 + 30 + tw / 2, -24, i18n.num(n1) .. " / " .. i18n.num(need), 21)
			local gift = i == 4 and (kind == "daily" and E.DAILY_ALL or E.WEEKLY_ALL) or kind == "daily" and E.DAILY_GIFT or E.WEEKLY_GIFT
			if st == "taken" then ui.pic(g, "i_check", bw / 2 - 96, 0, 56, true)
			else prize(g, bw / 2 - 98, st == "ready" and 4 or 2, 108, gift) end
			ui.hot(kind .. i, x, cy + yy, bw, rh, function() if st == "ready" then local r = prog.take_task(kind, id) M.reward(r, r.chest and function() M.open("tasks") end or nil) end end, st == "ready" and g or nil, { sound = false })
			if st == "ready" then ui.dot(g, bw / 2 - 14, rh / 2 - 14) end
		end
	end
end

function POP.road(a)
	local tall = ui.tall
	local per = tall and 6 or 5
	local last = math.ceil(#E.ROAD / per)
	a.p = a.p or math.ceil(prog.road_next() / per)
	local n, w, h, cy = window(tall and 960 or 1360, tall and 1240 or 640, T("road_title"))
	for k = 1, per do
		local i = (a.p - 1) * per + k
		local q = E.ROAD[i]
		if q then
			local st = prog.road_state(i)
			local x, y, bw, bh
			if tall then bw, bh = w - 90, 150 x, y = 0, h / 2 - 170 - (k - 1) * (bh + 10) else bw, bh = 236, 330 x, y = (k - 3) * (bw + 12), 10 end
			local g = ui.hold(n, x, y)
			ui.frame(g, "f_slot", 0, 0, bw, bh, 0.8, st == "ready" and v4(1.5, 1.3, 0.8, 1) or nil)
			local arena
			for z, m in ipairs(arenas) do if m.cups == q[1] then arena = z end end
			local cx, cyy = tall and -bw / 2 + 110 or 0, tall and 0 or bh / 2 - 50
			ui.pic(g, "i_cup", cx - 34, cyy, 50, true) ui.text(g, cx + 2, cyy, tostring(q[1]), 34, st == "wait" and C.dim or C.gold, "w")
			prize(g, tall and 40 or 0, tall and 0 or 6, tall and 124 or 160, q[2])
			if arena and tall then ui.text(g, 0, -bh / 2 + 18, T("a_" .. arenas[arena].key), 20, C.dim) end
			if st == "taken" then ui.pic(g, "i_check", tall and bw / 2 - 90 or 0, tall and 0 or -bh / 2 + 50, 54, true)
			elseif st == "ready" then ui.button(L.pop, "road" .. i, x + (tall and bw / 2 - 120 or 0), cy + y - (tall and 0 or bh / 2 - 48), 190, 76, { img = "f_green", label = T("take"), size = 28, sound = false }, function() M.reward(prog.take_road(i), function() M.open("road", { p = a.p }) end) end) end
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		if a.p + s >= 1 and a.p + s <= last then
			local x, y = s * 160, -h / 2 + (tall and 80 or 66)
			local z = ui.hold(n, x, y)
			ui.frame(z, "f_wood", 0, 0, 150, 84, 0.8)
			local ar = ui.pic(z, "i_arrow", 0, 2, 44) if s == 1 then gui.set_scale(ar, v3(-1, 1, 1)) end
			ui.hot(s < 0 and "less" or "more", x, cy + y, 160, 96, function() a.p = a.p + s M.redraw() end, z, { sound = "page" })
		end
	end
	ui.text(n, 0, -h / 2 + (tall and 80 or 66), a.p .. "/" .. last, 30, C.dim)
end

function POP.settings(a)
	local s = P.data.settings
	local n, w, h, cy = window(760, a.battle and 700 or 780, a.battle and T("pause") or T("settings"), a.battle and { lock = true })
	local y = h / 2 - 150
	for _, id in ipairs({ "sound", "music", "shake" }) do
		local on = s[id] ~= false
		ui.text(n, -w / 2 + 80, y, T(id), 36, C.text, "w", 340)
		ui.button(L.pop, id, w / 2 - 170, cy + y, 220, 86, { img = on and "f_green" or "f_wood", label = on and T("on") or T("off"), size = 34 }, function() s[id] = not on audio.configure(s) save(true) M.redraw() end)
		y = y - 108
	end
	if a.battle then
		ui.button(L.pop, "resume", 0, cy + y - 6, w - 150, 104, { img = "f_gold", label = T("resume"), size = 42 }, M.close)
		ui.button(L.pop, "giveup", 0, cy + y - 122, w - 150, 92, { img = "f_red", label = a.sure and T("surrender_q") or a.practice and T("menu") or T("surrender"), size = 32 }, function() if a.sure or a.practice then M.pop = nil M.redraw() a.quit() else a.sure = true M.redraw() end end)
		return
	end
	ui.text(n, -w / 2 + 80, y, T("lang"), 36, C.text, "w", 340)
	ui.button(L.pop, "lang", w / 2 - 170, cy + y, 220, 86, { label = i18n.lang == "ru" and "Русский" or "English", size = 32 }, function() i18n.set(i18n.lang == "ru" and "en" or "ru") s.lang = i18n.lang save(true) M.redraw() end)
	ui.text(n, 0, -h / 2 + 118, T("authors"), 22, C.dim, nil, w - 100)
	ui.text(n, 0, -h / 2 + 80, T("title") .. " " .. sys.get_config_string("project.version", ""), 20, C.dim)
end

function POP.week(a)
	local r = a.res
	local n, w, h, cy = window(760, 760, T(r.to > r.from and "lg_up" or r.to < r.from and "lg_down" or "lg_same"))
	ui.pic(n, "i_lg" .. r.to, 0, 90, 300)
	ui.text(n, 0, -110, T("lg" .. r.to), 46, C.gold, nil, w - 80)
	ui.text(n, 0, -170, T("lg_week", r.points), 30, C.text, nil, w - 80)
	ui.button(L.pop, "take", 0, cy - h / 2 + 90, 380, 104, { img = "f_green", label = T("ok"), size = 40 }, M.close)
end

function POP.arena(a)
	local tall = ui.tall
	ui.box(L.pop, 0, ui.VH / 2, ui.VW + 40, ui.VH + 40, "white", hex("0c0812", 0.35))
	ui.hot("shade", 0, ui.VH / 2, 9000, 9000, M.close, nil, { sound = "take" })
	local n = ui.hold(L.pop, 0, ui.VH * 0.66)
	ui.text(n, 0, 150, T("arena_new"), 46, C.text)
	ui.text(n, 0, 70, T("a_" .. arenas[a.n].key), 84, C.gold, nil, ui.VW - 60)
	ui.para(n, 0, -10, T("ai_" .. arenas[a.n].key), 32, C.text, math.min(900, ui.VW - 80))
	local list = {}
	for _, q in ipairs(cards.list) do if q.arena == a.n then list[#list + 1] = q.key end end
	ui.text(n, 0, -100, T("arena_cards"), 30, C.gold, nil, ui.VW - 60)
	for i, k in ipairs(list) do tiles.card(n, "pop", (i - (#list + 1) / 2) * 220, -260, 190, k, {}) end
	ui.text(L.pop, 0, tall and 150 or 46, T("tap_next"), 28, C.dim)
	if M.fresh_pop then ui.pop(n, 0.6) audio.play("new_card") flair.glare(C.gold, 0.25) flair.wave(0, ui.VH * 0.7, 620, v4(1, 0.85, 0.5, 0.8), 0.6) flair.confetti(50) end
end

--- Итог боя. a: { kind, win, draw, r (что начислено), floors, stage, again }
function POP.result(a)
	local r, tall = a.r, ui.tall
	local n, w, h, cy = window(tall and 940 or 1040, tall and 1080 or 760, nil, { lock = true })
	local col = a.win and C.gold or a.draw and C.text or C.bad
	if a.win then gui.move_below(flair.rays(L.pop, 0, cy + h / 2 - 20, tall and 760 or 820, C.gold, 0.42), n) end
	local head = ui.hold(n, 0, 0)
	ui.frame(head, "f_ribbon", 0, h / 2 + 4, w * 0.8, 130, 2.1)
	if M.fresh_pop then
		gui.set_position(head, v3(0, 160, 0)) gui.animate(head, "position.y", 0, gui.EASING_OUTBOUNCE, 0.55, 0.1)
		if a.win then
			flair.confetti(80)
			flair.wait(0.3, function() flair.wave(0, cy + h / 2, 560, v4(1, 0.85, 0.5, 0.8), 0.5) for i = -1, 1, 2 do flair.burst(i * w * 0.36, cy + h / 2, { n = 16, v = 760, size = 50, colors = { C.gold, C.white }, dir = 1.57 + i * -0.5, arc = 1.4 }) end end)
		end
	end
	ui.text(head, 0, h / 2 + 10, T(a.win and "win" or a.draw and "draw" or "lose"), 64, col, nil, w * 0.55)
	local y = h / 2 - 130
	if a.kind == "march" then
		for i = 1, 3 do
			local s = ui.pic(n, i <= r.stars and "i_star" or "i_star0", (i - 2) * 170, y - (i == 2 and -14 or 14), i == 2 and 150 or 124)
			if M.fresh_pop and i <= r.stars then
				local sy = cy + y - (i == 2 and -14 or 14)
				ui.pop(s, 0.1, 0.25 + i * 0.3)
				flair.wait(0.42 + i * 0.3, function() audio.play("star", 0.9 + i * 0.12) flair.wave((i - 2) * 170, sy, 170, v4(1, 0.85, 0.5, 0.9), 0.4) flair.burst((i - 2) * 170, sy, { n = 14, v = 620, size = 42, colors = { C.gold, C.white } }) end)
			end
		end
		y = y - 130
	end
	ui.text(n, 0, y, T("floors", a.floors, a.lost), 40, C.text)
	y = y - 100
	local cells = {}
	if a.kind == "cups" then cells[#cells + 1] = { icon = "i_cup", s = (r.cups > 0 and "+" or "") .. r.cups + 0, c = r.cups > 0 and C.good or r.cups < 0 and C.bad or C.text } end
	if r.gold > 0 then cells[#cells + 1] = { icon = "i_coin", s = "+" .. r.gold, c = C.gold } end
	if (r.rubies or 0) > 0 then cells[#cells + 1] = { icon = "i_ruby", s = "+" .. r.rubies, c = C.ruby } end
	if r.chest then cells[#cells + 1] = { icon = "i_chest" .. r.chest } end
	for i, q in ipairs(cells) do
		local g = ui.hold(n, (i - (#cells + 1) / 2) * 226, y - 40)
		ui.frame(g, "f_slot", 0, 0, 212, 190, 0.8)
		ui.pic(g, q.icon, 0, q.s and 22 or 0, q.s and 90 or 120, true)
		if q.s then
			local t = ui.text(g, 0, -58, q.s, 40, q.c)
			local num = tonumber((q.s:gsub("+", "")))
			if M.fresh_pop and num and num > 2 then -- число набегает
				gui.set_text(t, "+0")
				for j = 1, 12 do flair.wait(0.3 + i * 0.15 + j * 0.045, function() pcall(gui.set_text, t, j == 12 and q.s or "+" .. math.floor(num * j / 12)) if j % 3 == 0 then audio.play("tick", 1 + j * 0.04, 0.4) end end) end
			end
		end
		if M.fresh_pop then ui.pop(g, 0.3, 0.15 * i) end
	end
	y = y - 160
	if r.full then ui.text(n, 0, y, T("chest_full"), 26, C.dim, nil, w - 80) y = y - 20 end
	if a.kind == "cups" then road_bar(n, y - (tall and 90 or 56), 560) y = y - (tall and 200 or 130) end
	if not a.win then
		local tips = {}
		for s in T("tips"):gmatch("[^|]+") do tips[#tips + 1] = s end
		ui.para(n, 0, y - (tall and 60 or 14), tips[P.data.battles % #tips + 1], 27, C.dim, w - 130, 64)
	end
	local by = cy - h / 2 + 92
	local ad = portal.rewarded_supported() and goods.ads_left() > 0 and not a.used
	local bw = tall and w - 120 or w / 2 - 60
	local function leave() local gift = r.gift M.pop = nil M.due = { gold = r.gold, rubies = r.rubies, cups = a.kind == "cups" and r.cups or 0 } a.done(gift) end
	local extra
	if ad and a.kind == "cups" and r.cups < 0 then extra = { "cups_back", "cups", function() prog.save_cups(r) end }
	elseif ad and a.win and r.gold >= 10 then extra = { "gold3", "gold", function() P.data.gold = P.data.gold + r.gold * 2 r.gold = r.gold * 3 audio.play("coins") end } end
	if extra then ui.button(L.pop, "bonus", tall and 0 or -bw / 2 - 12, tall and by + 122 or by, bw, 108, { img = "f_green", label = T(extra[1]), icon = "i_play", size = 36 }, function() video(extra[2], function() a.used = true extra[3]() M.redraw() end) end)
	elseif not a.win and a.again then ui.button(L.pop, "again", tall and 0 or -bw / 2 - 12, tall and by + 122 or by, bw, 108, { label = T("again"), size = 38 }, a.again) end
	local two = extra or not a.win and a.again
	ui.button(L.pop, "next", (tall or not two) and 0 or bw / 2 + 12, by, bw, 108, { img = "f_gold", label = T("next"), size = 42 }, leave)
end

-- ==================================================================== СБОРКА
local NAV = { { "shop", "i_sack" }, { "cards", "i_cards" }, { "home", "i_swords" }, { "march", "i_map" }, { "league", "i_cup" } }
local function chrome()
	local d, tall = P.data, ui.tall
	-- верх: башня, кубки, деньги
	local y = ui.VH - 52
	local left, right = -ui.VW / 2 + 14, ui.VW / 2 - 14
	local lv, x, need = P.tower()
	local g = ui.hold(L.menu, left, y)
	ui.bar(g, 160, -6, 190, 40, need and x / need or 1, hex("4f9ad0")) ui.text(g, 172, -6, need and x .. "/" .. need or T("max"), 21)
	ui.pic(g, "i_lg3", 48, 0, 92) ui.text(g, 48, 4, tostring(lv), 38, C.white)
	local function purse(px, w, icon, v, color)
		local q = ui.hold(L.menu, px, y)
		ui.frame(q, "f_bar", 0, 0, w, 58, 1.2) ui.pic(q, icon, -w / 2 + 16, 0, 60, true)
		purses[icon] = { n = q, x = px, y = y, v = v, txt = ui.text(q, w / 2 - 20, 0, i18n.num(v), 29, color, "e", w - 74) }
		return q
	end
	local cup = purse(left + 360, 170, "i_cup", d.cups, C.gold)
	ui.pic(L.menu, "i_gear", right - 42, y, 76)
	ui.hot("settings", right - 42, y, 96, 96, function() M.open("settings") end)
	purse(right - 180, 170, "i_ruby", d.rubies, C.ruby) purse(right - 374, 188, "i_coin", d.gold, C.gold)
	ui.hot("to_shop", right - 270, y, 370, 80, function() M.show("shop") end)
	-- низ: страницы
	local w, h = math.min(230, (ui.VW - 16) / 5), tall and 150 or 112
	ui.box(L.menu, 0, h / 2 - 20, ui.VW + 40, h + 40, "white", hex("120e16", 0.86))
	ui.box(L.menu, 0, h, ui.VW + 40, 4, "white", hex("6a4a30"))
	local badge = { cards = goods.ready(), league = prog.league_ready(), shop = not shop.deals().free and portal.rewarded_supported() and true or 0, march = 0, home = 0 }
	for k in pairs(d.lv) do if not d.seen[k] then badge.cards = badge.cards + 1 end end
	for i, q in ipairs(NAV) do
		local on = M.page == q[1]
		local px, py = (i - 3) * w, h / 2 + (on and 10 or 0)
		local n = ui.hold(L.menu, px, py)
		ui.frame(n, on and "f_gold" or "f_wood", 0, 0, w - 10, h - 14 + (on and 18 or 0), 0.8)
		ui.pic(n, q[2], 0, h * 0.13, h * (on and 0.52 or 0.46), true)
		ui.text(n, 0, -h * 0.27, T("nav_" .. q[1]), tall and 28 or 22, C.text, nil, w - 40)
		if badge[q[1]] and badge[q[1]] ~= 0 then ui.dot(n, w / 2 - 26, h / 2 - 16, badge[q[1]] ~= true and badge[q[1]] or nil) end
		ui.hot("nav_" .. q[1], px, py, w - 4, h, function() M.show(q[1]) end, n, { sound = "page" })
	end
end

function M.redraw()
	tick = {}
	ui.depth = 0
	ui.clear()
	tiles.drop()
	if not M.fight then
		L.menu = ui.layer("menu")
		if M.page ~= "home" then ui.box(L.menu, 0, ui.VH / 2, ui.VW + 40, ui.VH + 40, "white", hex("100c14", M.page == "march" and 0.35 or 0.74)) end
		local base = L.menu
		L.menu = ui.hold(base) -- страница въезжает, верх и низ стоят на месте
		PAGE[M.page]()
		if M.slide then
			gui.set_position(L.menu, v3(M.slide * 130, 0, 0)) gui.animate(L.menu, "position.x", 0, gui.EASING_OUTCUBIC, 0.26)
			M.slide = nil
		end
		L.menu = base
		chrome()
		guide()
	else L.menu = ui.layer("menu") if M.hud_buttons then M.hud_buttons() end end
	L.pop = ui.layer("pop")
	if M.pop then
		ui.depth = 1
		ui.box(L.pop, 0, ui.VH / 2, ui.VW + 40, ui.VH + 40, "white", hex("0c0812", 0.55))
		POP[M.pop.id](M.pop.a)
		M.fresh_pop = false
	end
	L.top = ui.layer("top") toasts = {}
	flair.top()
	if M.due and not M.fight and not M.pop then local q = M.due M.due = nil pour(q) end
end
function M.show(page)
	if page ~= "cards" then swap = nil end
	if page == "league" then boards.league = nil end
	if page ~= "march" then chapter, stage_at = nil, nil end
	if page ~= M.page then
		local at = {}
		for i, q in ipairs(NAV) do at[q[1]] = i end
		M.slide = (at[page] or 3) > (at[M.page] or 3) and 1 or -1
	end
	M.page, M.pop = page, nil
	M.scene(page == "march" and math.ceil(prog.stage() / 5) or P.arena())
	M.redraw()
end
function M.open(id, a) M.pop, M.fresh_pop = { id = id, a = a or {} }, true M.redraw() end
function M.close() M.pop = nil M.redraw() if M.on_close then M.on_close() end end
local wait = 0
function M.update(dt)
	tiles.update(dt)
	flair.update(dt)
	wait = wait - dt
	if wait <= 0 then wait = 0.25 local list = tick for _, q in ipairs(list) do if list ~= tick then break end q.fn() end end
end
--- Что само открывается при входе в меню: итог недели, подарок.
function M.greet()
	local _, res = prog.league()
	if res then save() M.open("week", { res = res }) return end
	if P.data.battles >= 2 and prog.gift() then M.open("gift") end
end
return M

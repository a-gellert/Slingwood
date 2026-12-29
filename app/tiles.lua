-- Карта с рамкой, ценой, уровнем и копиями: одна и та же в колоде, в сундуке и в лавке.
local ui, forest = require("app.ui"), require("app.forest")
local cards, P, goods, i18n = require("src.data.cards_db"), require("src.meta.profile"), require("src.meta.goods"), require("src.platform.i18n")
local M = { live = {} }
local C, T = ui.C, i18n.t
function M.name(key) return i18n.lang == "ru" and cards.by[key].name or T("c_" .. key) end
function M.info(key) return i18n.lang == "ru" and cards.by[key].info or T("ci_" .. key) end

--- o: { owned, count = "x5", progress, level, fresh, dim, hot = функция, id }. Возвращает узел, внутри которого всё лежит.
function M.card(parent, group, x, y, w, key, o)
	local d, h = cards.by[key], w * 224 / 191
	local n = ui.hold(parent, x, y)
	local owned = o.owned ~= false
	local art = forest.card(n, 0, 0, w)
	art.lift, art.dim = 0, forest.SHADE
	M.live[#M.live + 1] = { art = art, key = key, lit = owned and not o.dim, group = group }
	ui.box(n, 0, -h * 0.335, w * 0.8, h * 0.15, "white", ui.hex("0c0a10", 0.62))
	ui.text(n, 0, -h * 0.335, M.name(key), w * 0.13, owned and C.text or C.dim, nil, w * 0.76)
	forest.gem(n, -w * 0.41, h * 0.41, w * 0.3, true)
	ui.text(n, -w * 0.41, h * 0.41, tostring(d.cost), w * 0.18, C.white)
	if o.level then
		ui.box(n, w * 0.3, h * 0.4, w * 0.36, w * 0.17, "soft", ui.hex("14101a", 0.9))
		ui.text(n, w * 0.3, h * 0.4, T("lvl", o.level), w * 0.105, C.rare[d.rar], nil, w * 0.32)
	end
	if o.progress and owned then
		local have, need = goods.need(key)
		local how, wild = goods.can_upgrade(key)
		local up = how == "ok" and wild == 0
		local by = -h * 0.5 - w * 0.11
		ui.bar(n, 0, by, w, w * 0.2, have and have / need or 1, up and ui.hex("6ec040") or not have and ui.hex("c8963c") or ui.hex("3f86b8"))
		ui.text(n, 0, by, have and have .. "/" .. need or T("max"), w * 0.115, C.text)
		if up then local a = ui.pic(n, "i_play", w * 0.44, by, w * 0.26) gui.set_euler(a, vmath.vector3(0, 0, 90)) gui.animate(a, "position.y", by + w * 0.05, gui.EASING_INOUTSINE, 0.45, 0, nil, gui.PLAYBACK_LOOP_PINGPONG) end
	end
	if o.count then ui.text(n, w * 0.36, -h * 0.17, o.count, w * 0.21, C.gold, "e") end
	if not owned then ui.pic(n, "i_lock", 0, h * 0.04, w * 0.42) end
	if o.fresh then ui.dot(n, w * 0.42, h * 0.42) end
	if o.hot then ui.hot(o.id or "card_" .. key, x, y - (o.progress and w * 0.1 or 0), w, h + (o.progress and w * 0.2 or 0), o.hot, n, { sound = "card" }) end
	return n, art
end
function M.drop(group) for i = #M.live, 1, -1 do if M.live[i].group == group or not group then table.remove(M.live, i) end end end
function M.update(dt) for _, q in ipairs(M.live) do forest.draw_card(q.art, q.key, q.lit, false, dt) end end
return M

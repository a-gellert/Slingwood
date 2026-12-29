-- Звук. Молчит, если так велят игрок, площадка, реклама или свёрнутая вкладка: причины считаются отдельно.
-- Записи лежат рядом со страницей и приходят по ходу игры, к проигрывателям их подключает app/audio.script.
local M = { tunes = {}, have = {}, asked = {} } -- tunes: мелодия = проигрыватель, have: какие звуки уже пришли
local reasons, last, users = {}, {}, { sound = true, music = true }
local track, vol, amb, amb_vol, ducked = nil, 0, nil, 0, 0
local MUSIC, AMB = 0.34, 0.2

-- имя = { громкость, разброс высоты, самый короткий перерыв }
local SFX = {
	pull = { 0.35, 0.05, 0.2 }, fling = { 0.75, 0.05 }, hit = { 0.5, 0.08 }, hit_big = { 0.8, 0.06 }, stone = { 0.75, 0.06 }, peck = { 0.35, 0.12, 0.07 }, slash = { 0.45, 0.07 }, tower = { 0.65, 0.07, 0.07 }, floor = { 1, 0.02 },
	bump = { 0.6, 0.07 }, tap = { 0.4, 0.08 }, land = { 0.4, 0.1, 0.06 }, land_big = { 0.7, 0.07 },
	caw = { 0.4, 0.1, 0.3 }, caws = { 0.5, 0.05 }, croak = { 0.6, 0.07, 0.25 }, cackle = { 0.45, 0.05 }, growl = { 0.6, 0.06 }, rumble = { 0.7, 0.05 }, creak = { 0.5, 0.06 }, slime = { 0.55, 0.08 }, mimic = { 0.55, 0.05 }, bat = { 0.45, 0.07 },
	spell = { 0.4, 0.08, 0.08 }, boom = { 0.9, 0.05 }, brew = { 1, 0.03 }, drip = { 0.6, 0.02 }, freeze = { 0.7, 0.04 }, snap = { 0.7, 0.05 }, boing = { 0.6, 0.06 }, jelly = { 0.45, 0.1, 0.07 }, splash = { 0.6, 0.07 }, splat = { 0.6, 0.06 }, mana = { 0.45, 0.02 }, hum = { 0.4, 0.05 },
	sweep = { 0.8, 0.03 }, gust = { 0.7, 0.03 }, bubbles = { 0.7, 0.03 }, gears = { 0.6, 0.03 }, light = { 0.6, 0.02 }, horn = { 0.6, 0 }, drum = { 0.7, 0.02 }, alarm = { 0.5, 0 },
	die_wood = { 0.6, 0.07 }, die_stone = { 0.7, 0.06 }, die_goo = { 0.6, 0.07 }, die_bird = { 0.4, 0.1, 0.07 }, die_leaf = { 0.6, 0.06 }, die_smoke = { 0.55, 0.05 },
	click = { 0.6, 0.03 }, back = { 0.6, 0.03 }, deny = { 0.5, 0.02 }, page = { 0.5, 0.04 }, card = { 0.45, 0.05 }, take = { 0.6, 0.02 }, tick = { 0.35, 0.02 }, coins = { 0.6, 0.03 }, gems = { 0.6, 0.03 }, chest = { 0.85, 0 },
	card1 = { 0.55, 0.04 }, card2 = { 0.6, 0.03 }, card3 = { 0.75, 0 }, new_card = { 0.75, 0 }, upgrade = { 0.75, 0.02 }, buy = { 0.65, 0 }, star = { 0.65, 0 }, win = { 0.8, 0 }, lose = { 0.65, 0 },
}
local PLACE = { flat = "forest", jelly = "cave", ice = "wind", water = "swamp", belt = "fire", hill = "tomb" }
local TUNE = { menu = "music_menu", flat = "music_battle", jelly = "music_dark", ice = "music_battle", water = "music_dark", belt = "music_battle", hill = "music_dark" }

local function silent() return next(reasons) ~= nil end
local function apply()
	if not sound then return end
	for _, g in ipairs({ "master", "music" }) do pcall(sound.set_group_gain, hash(g), silent() and 0 or 1) end
end
local function set(why, on) reasons[why] = on or nil apply() end
function M.set_host_paused(v) set("host", v) end
function M.set_host_muted(v) set("muted", v) end
function M.set_ad_paused(v) set("ad", v) end
function M.set_hidden(v) set("hidden", v) end
function M.why() local q = {} for k in pairs(reasons) do q[#q + 1] = k end return q end
function M.configure(s) users.sound, users.music = s.sound ~= false, s.music ~= false end

local urls = {}
local function url(n)
	urls[n] = urls[n] or msg.url("main", "/audio", n)
	return urls[n]
end

--- speed: выше или ниже, gain: громче или тише обычного.
function M.play(name, speed, gain)
	local d = SFX[name]
	if not d or not M.have[name] or not users.sound or silent() then return end
	local now = socket.gettime()
	if last[name] and now - last[name] < (d[3] or 0.045) then return end
	last[name] = now
	M.count = (M.count or 0) + 1
	pcall(sound.play, url(name), { gain = d[1] * math.min(1.3, gain or 1), speed = (speed or 1) * (1 + (math.random() * 2 - 1) * d[2]) })
end

--- Где игрок: "menu" или ключ арены. Меняются мелодия и голос места.
function M.place(key, fight)
	M.want, M.want_amb = TUNE[fight and key or "menu"], PLACE[key]
end
--- Музыка на несколько секунд отступает: играет фанфара.
function M.duck(t) ducked = t end
--- Конец боя близко: музыка быстрее.
function M.hurry(on) M.rate = on and 1.12 or 1 end

local function ask(name)
	if not M.asked[name] and M.packed then M.asked[name] = true msg.post(msg.url("main", "/audio", "audio"), "load", { name = name }) end
end
function M.update(dt)
	local want = users.music and M.want or nil
	if want and not M.tunes[want] then ask(want) want = nil end
	if track ~= want then
		vol = vol - dt * 1.6
		if vol <= 0 or not track then
			if track then pcall(sound.stop, url(M.tunes[track])) end
			track, vol, M.rate = want, 0, 1
			if track then pcall(sound.play, url(M.tunes[track]), { gain = 0.001 }) end
		end
	elseif vol < 1 then vol = math.min(1, vol + dt * 0.9) end
	ducked = math.max(0, ducked - dt)
	M.level = (M.level or 1) + ((ducked > 0 and 0.2 or 1) - (M.level or 1)) * math.min(1, dt * 5)
	if track then pcall(sound.set_gain, url(M.tunes[track]), math.max(0.001, MUSIC * vol * vol * M.level)) end
	M.now = track
	local wa = users.sound and M.want_amb or nil
	if wa and not M.have["amb_" .. wa] then ask("amb_" .. wa) wa = nil end
	if amb ~= wa then
		amb_vol = amb_vol - dt * 1.5
		if amb_vol <= 0 or not amb then
			if amb then pcall(sound.stop, url("amb_" .. amb)) end
			amb, amb_vol = wa, 0
			if amb then pcall(sound.play, url("amb_" .. amb), { gain = 0.001 }) end
		end
	elseif amb_vol < 1 then amb_vol = math.min(1, amb_vol + dt * 0.6) end
	if amb then pcall(sound.set_gain, url("amb_" .. amb), math.max(0.001, AMB * amb_vol)) end
end

-- ============================================================ ЗВУКИ БОЯ
-- Чем бьёт и как подаёт голос каждый боец: { удар, голос при броске, гибель }.
local WHO = {
	brute = { "hit_big", "creak", "die_wood" }, guard = { "stone", "rumble", "die_stone" }, giant = { "hit_big", "growl", "die_leaf" }, shooter = { "spell", "cackle", "die_smoke" }, splitter = { "slime", "slime", "die_goo" },
	swarm = { "peck", "caws", "die_bird" }, jumper = { "hit", "croak", "die_goo" }, bank = { "mimic", "mimic", "die_wood" }, flyer = { "peck", "bat", "die_bird" }, ram = { "bump", "gears", "die_wood" }, spinner = { "bump", "creak", "die_wood" },
	ball = { "stone", nil, "die_stone" }, bomb = { nil, "drip", "die_goo" }, wall = { nil, "creak", "die_wood" }, trap = { "snap", nil, "die_leaf" }, glue = { nil, "slime", "die_goo" }, pad = { "boing", nil, "die_leaf" }, magnet = { nil, "hum", "die_stone" },
	blower = { nil, "gust", "die_wood" }, glider = { "hit", "caw", nil }, boomerang = { "slash", "slash", nil }, rocket = { nil, "spell", nil }, freezer = { nil, "hum", nil }, scatter = { "peck", nil, nil },
}
local EV = {
	launch = function(e) M.play("fling", e.b == 1 and 1 or 0.92) local w = WHO[e.a] if w and w[2] then M.play(w[2], 1, 0.9) end end,
	melee = function(e) local w = WHO[e.a] if w and w[1] then M.play(w[1]) end end,
	shoot = function() M.play("spell") end,
	tower = function(e) M.play(e.a > 14 and "tower" or "tap", 1, 0.5 + math.min(0.7, e.a / 200)) end,
	disc = function() M.play("floor") M.duck(0.8) end,
	die = function(e) local w = WHO[e.a] if w and w[3] then M.play(w[3]) end end,
	boom = function() M.play("boom") end, ring = function() M.play("brew") end, freeze = function() M.play("freeze") end, trap = function() M.play("snap") end,
	bump = function() M.play("bump") end, tap = function() M.play("tap") end, boing = function() M.play("boing") end, stomp = function() M.play("hit") end,
	jelly = function(e) M.play("jelly", 1.15 - math.min(0.4, e.a / 2500)) end,
	land = function(e) if e.a > 700 then M.play("land_big") elseif e.a > 200 then M.play("land", 1.1 - math.min(0.3, e.a / 2500), 0.4 + e.a / 1000) end end,
	hop = function() M.play("croak") end, drop = function() M.play("bat", 1.3) end, splat = function() M.play("splat") end,
	bank = function(e) if e.a == 1 then M.play("mana") end end,
	tick = function(e) M.play("drip", 1 + (3 - e.a) * 0.12) end,
	sweep = function() M.play("sweep") end, bigbomb = function() M.play("alarm") end, wind = function() M.play("gust") end, lift = function() M.play("bubbles") end, belt = function() M.play("gears") end, lowgrav = function() M.play("light") end,
	extra = function() M.play("alarm") end, splash = function(e) M.play("splash", 1, math.min(1, e.a / 700)) end, boss = function() M.play("rumble", 0.8, 1.3) M.play("horn") end,
}
function M.event(e) local f = EV[e.id] if f then f(e) end end
return M

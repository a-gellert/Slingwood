-- Всё, что есть у игрока. Хранится на устройстве и в облаке площадки. Движок нужен только загрузке и сохранению.
local cards, E, arenas, C = require("src.data.cards_db"), require("src.data.economy_db"), require("src.data.arenas_db").list, require("src.data.campaign_db")
local M = {}
local VERSION, FILE = 1, "sling"
local storage

function M.defaults()
	local d = {
		version = VERSION, saves = 0, born = 0, seed = 1, gold = 60, rubies = 20, cups = 0, best = 0, xp = 0,
		lv = {}, n = {}, wild = { 0, 0, 0 }, deck = {}, seen = {}, -- lv.brute = 3; n.brute = лишние копии
		chests = {}, cycle = 0, sack_at = 0, ads = { day = 0, n = 0 },
		road = {}, stars = {}, -- road["100"] = true; stars[5] = 2
		league = { week = 0, points = 0, rank = 1, steps = {}, top = 1 },
		tasks = { day = 0, week = 0, daily = {}, weekly = {} }, login = { day = 0, n = 0 }, shop = { day = 0, got = {} },
		count = {}, battles = 0, wins = 0, streak = 0, bad = 0, tutorial = 0, bought = {}, noads = false,
		settings = { sound = true, music = true, shake = true },
	}
	for i, k in ipairs(cards.START) do d.lv[k], d.n[k], d.deck[i], d.seen[k] = 1, 0, k, true end
	return d
end
M.data = M.defaults()

local function merge(a, b)
	for k, v in pairs(b) do
		if type(v) == "table" and type(a[k]) == "table" then merge(a[k], v)
		elseif a[k] == nil or type(a[k]) == type(v) then a[k] = v end
	end
	return a
end
local function int(v, a, b) v = tonumber(v) or a if v ~= v then v = a end return math.max(a, math.min(b, math.floor(v))) end

--- Сохранение из файла или облака: чего нет, берётся из начального, лишнее и сломанное отбрасывается.
function M.sane(raw)
	if type(raw) ~= "table" or raw.version ~= VERSION then return nil end
	local base = M.defaults()
	if type(raw.deck) == "table" then base.deck = {} end
	if type(raw.stars) == "table" then -- из json номера приходят строками
		local s = {}
		for k, v in pairs(raw.stars) do if C.list[tonumber(k) or 0] then s[tonumber(k)] = int(v, 0, 3) end end
		local top = 0
		for k in pairs(s) do top = math.max(top, k) end
		for k = 1, top do s[k] = s[k] or 0 end
		raw.stars = s
	end
	local d = merge(base, raw)
	d.gold, d.rubies, d.xp = int(d.gold, 0, 99999999), int(d.rubies, 0, 9999999), int(d.xp, 0, 9999999)
	d.cups = int(d.cups, 0, 99999)
	d.best = math.max(int(d.best, 0, 99999), d.cups)
	for k, v in pairs(d.lv) do d.lv[k] = cards.by[k] and int(v, 1, cards.MAX_LEVEL) or nil end
	for k, v in pairs(d.n) do d.n[k] = d.lv[k] and int(v, 0, 99999) or nil end
	for i = 1, 3 do d.wild[i] = int(d.wild[i], 0, 99999) end
	local deck, seen = {}, {}
	for i = 1, 8 do local k = d.deck[i] if k and d.lv[k] and not seen[k] then seen[k] = true deck[#deck + 1] = k end end
	for _, q in ipairs(cards.list) do if #deck < 8 and d.lv[q.key] and not seen[q.key] then seen[q.key] = true deck[#deck + 1] = q.key end end
	d.deck = deck
	local list = {}
	for i = 1, E.SLOTS do
		local c = d.chests[i] or d.chests[tostring(i)]
		if type(c) == "table" and E.CHESTS[c.k] then list[#list + 1] = { k = c.k, arena = int(c.arena, 1, #arenas), till = tonumber(c.till), quick = c.quick and true or nil } end
	end
	d.chests = list
	d.league.rank, d.league.points = int(d.league.rank, 1, #E.LEAGUE), int(d.league.points, 0, 99999)
	return d
end

local function path() return sys.get_save_file("sling_duel", FILE) end
function M.load(now)
	local ok, raw = pcall(function() return sys.load(path()) end)
	local d = ok and M.sane(raw) or M.defaults()
	if d.born == 0 then d.born = now or os.time() d.seed = d.born % 1000003 + 1 end
	M.data = d
	return d
end

--- Какое сохранение главнее: где дальше поход и кубки, потом где больше боёв. Покупки остаются из обоих.
local function ahead(a, b)
	local function score(d) local s = d.best for _, v in pairs(d.stars) do s = s + v * 30 end return s end
	local x, y = score(a), score(b)
	if x ~= y then return x > y end
	if a.battles ~= b.battles then return a.battles > b.battles end
	return a.saves > b.saves
end

--- Пока облако не прочитано, туда ничего не пишется: иначе можно стереть чужой прогресс.
function M.sync(platform, done)
	storage, M.cloud_ok = platform, false
	platform.load_cloud(FILE, function(text, status)
		local changed = false
		if status == "ok" then
			local ok, raw = pcall(function() return type(text) == "string" and json.decode(text) or text end)
			local cloud = ok and M.sane(raw)
			if cloud then
				local win, other = M.data, cloud
				if ahead(cloud, M.data) then win, other, changed = cloud, M.data, true end
				win.noads = win.noads or other.noads
				for k in pairs(other.bought) do win.bought[k] = true end
				M.data = win
			end
		end
		M.cloud_ok = status == "ok" or status == "empty"
		if done then done(changed) end
	end)
end

--- quiet: только на устройстве, у облака есть предел числа записей.
function M.save(quiet)
	M.data.saves = M.data.saves + 1
	if not sys then return end
	pcall(function() sys.save(path(), M.data) end)
	if storage and M.cloud_ok and not quiet then
		local ok, text = pcall(json.encode, M.data)
		if ok then storage.save_cloud(FILE, text) end
	end
end

-- ============================================================== мелочи
--- Свои кости игрока: сундук после перезагрузки тот же.
function M.dice()
	local d = M.data
	d.seed = (d.seed * 48271) % 2147483647
	if d.seed <= 0 then d.seed = 12345 end
	return d.seed / 2147483647
end
function M.pick(list) return list[1 + math.floor(M.dice() * #list) % #list] end
function M.arena()
	local a = 1
	for i, q in ipairs(arenas) do if M.data.best >= q.cups then a = i end end
	return a
end
--- Уровень башни, опыта сверх него и сколько нужно до следующего (nil: уровень последний).
function M.tower()
	local x, prev = M.data.xp, 0
	for i, need in ipairs(E.TOWER) do
		if x < need then return i, x - prev, need - prev end
		prev = need
	end
	return #E.TOWER + 1, 0, nil
end
function M.average()
	local s = 0
	for _, k in ipairs(M.data.deck) do s = s + (M.data.lv[k] or 1) end
	return s / math.max(1, #M.data.deck)
end
function M.stars() local s = 0 for _, v in pairs(M.data.stars) do s = s + v end return s end
return M

-- Картинки арен. В браузере их качает, раскрывает и отдаёт видеокарте сама страница (slingArt в webres/web/engine_template.html):
-- игра только называет файл. Поэтому они лежат в WebP и не занимают память движка. Вне браузера берутся исходники из art/arenas.
local M = {}
local num = 0

local function web(file) return "arenas/" .. file:gsub("%.%a+$", ".webp") end
local function names(list)
	local q = {}
	for _, file in pairs(list) do q[#q + 1] = web(file) end
	return table.concat(q, ",")
end
local function state(list) return html5 and html5.run("slingArt.state('" .. names(list) .. "')") or "1" end

--- Все ли картинки из списка раскрыты и ждут показа.
function M.ready(list) return state(list) == "1" end

--- Скачать и раскрыть. done(true), когда готовы все; сети нет: done(false).
function M.need(list, done)
	if M.ready(list) then done(true) return end
	html5.run("slingArt.need('" .. names(list) .. "')")
	timer.delay(0.05, true, function(_, id)
		local s = state(list)
		if s ~= "0" then timer.cancel(id) done(s == "1") end
	end)
end

--- Текстура интерфейса name с картинкой из файла.
function M.texture(name, file)
	if html5 then -- игра создаёт полоску в одну точку высотой, страница узнаёт её по ширине и кладёт на её место картинку
		num = num % 1500 + 1
		local w = 400 + num
		html5.run("slingArt.bind('" .. w .. "x1','" .. web(file) .. "')")
		gui.new_texture(name, w, 1, "rgba", string.rep("\0", w * 4), false)
	else
		local im = image.load(sys.load_resource("/art/arenas/" .. file), { premultiply_alpha = true })
		gui.new_texture(name, im.width, im.height, im.type, im.buffer, false)
	end
end
return M

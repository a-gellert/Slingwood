-- Файлы, которые лежат рядом со страницей и качаются по ходу игры: арены и музыка. Один файл просится один раз.
local M = { ready = {} }
local wait, tries = {}, {}

--- done(данные или nil). Нет сети: две повторные попытки, потом nil, и в следующий раз попробует снова.
function M.get(path, done)
	if M.ready[path] then done(M.ready[path]) return end
	if wait[path] then table.insert(wait[path], done) return end
	wait[path] = { done }
	local function finish(data)
		local q = wait[path]
		wait[path], M.ready[path] = nil, data
		for _, f in ipairs(q) do f(data) end
	end
	if not html5 then finish(nil) return end
	local function ask(n)
		http.request("./" .. path, "GET", function(_, _, r)
			if r.status >= 200 and r.status < 300 and r.response and #r.response > 500 then finish(r.response)
			elseif n < 3 then timer.delay(n * 0.8, false, function() ask(n + 1) end)
			else finish(nil) end
		end, nil, nil, { timeout = 30 })
	end
	ask(1)
end
return M

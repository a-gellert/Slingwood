-- Карты. Длины в единицах поля: оно 1920 в ширину, земля на высоте 0. Сила и здоровье даны для первого уровня.
-- kind: walk идёт сам, roll катится, fly летит, shot снаряд, spot стоит на месте, bomb ничья бомба.
-- hp здоровье, dmg урон бойцам, tower урон башне, push отброс, speed скорость, reach длина руки, cd пауза между ударами,
-- arena: с какой арены карта попадается в сундуках, pow скорость броска, gs доля тяжести в полёте, r размер, m масса, n сколько штук, life сколько секунд живёт.
local L = {
	-- обычные
	{ key = "brute", name = "Страж", info = "Бьёт бревном по площади и далеко отбрасывает", rar = 1, arena = 1, cost = 4, kind = "walk", hp = 620, dmg = 95, tower = 85, push = 620, speed = 95, reach = 62, cd = 1.25, pow = 1250, r = 44, m = 4 },
	{ key = "swarm", name = "Вороньё", info = "Четыре вороны: быстрые, но слабые", rar = 1, arena = 1, cost = 2, kind = "walk", n = 4, hp = 70, dmg = 22, tower = 18, push = 60, speed = 230, reach = 26, cd = 0.6, pow = 1350, r = 18, m = 0.6 },
	{ key = "ball", name = "Валун", info = "Чем быстрее катится, тем больнее бьёт", rar = 1, arena = 1, cost = 1, kind = "roll", hp = 160, dmg = 110, tower = 120, push = 380, pow = 1650, r = 24, m = 2.2, rest = 0.45, life = 7 },
	{ key = "glider", name = "Ворон", info = "Летит по прямой и бьёт первого встречного", rar = 1, arena = 1, cost = 2, kind = "shot", dmg = 130, tower = 105, push = 260, pow = 1500, gs = 0.28, r = 20, m = 0.5 },
	{ key = "shooter", name = "Ведьма", info = "Бьёт издалека пойманным огнём", rar = 1, arena = 1, cost = 3, kind = "walk", hp = 230, dmg = 42, tower = 34, push = 70, speed = 85, reach = 430, cd = 0.9, pow = 1300, r = 27, m = 1.4, gun = "pea" },
	{ key = "bomb", name = "Котёл", info = "Ничей. Через 9 секунд бьёт ближайшую башню", rar = 1, arena = 1, cost = 3, kind = "bomb", tower = 760, push = 1100, dmg = 180, pow = 1050, r = 40, m = 3, rest = 0.35, life = 9 },
	{ key = "scatter", name = "Колючки", info = "Семь шипов веером", rar = 1, arena = 1, cost = 2, kind = "shot", n = 7, dmg = 34, tower = 15, push = 150, pow = 1600, r = 13, m = 0.3, spread = 0.13 },
	{ key = "wall", name = "Частокол", info = "Стоит на пути у врага", rar = 1, arena = 1, cost = 2, kind = "spot", hp = 720, pow = 1300, r = 52, m = 9, life = 14 },
	-- редкие
	{ key = "jumper", name = "Жаба", info = "Скачет вперёд и давит сверху", rar = 2, arena = 1, cost = 3, kind = "walk", hp = 380, dmg = 90, tower = 62, push = 420, speed = 190, reach = 34, cd = 1, pow = 1450, r = 34, m = 1.8, rest = 0.55, hop = 620 },
	{ key = "spinner", name = "Ступа", info = "Раскидывает всех, кого заденет", rar = 2, arena = 2, cost = 3, kind = "roll", hp = 420, dmg = 48, tower = 55, push = 760, speed = 210, pow = 1350, r = 32, m = 2.4, rest = 0.3, life = 8, spin = true },
	{ key = "ram", name = "Таран", info = "Толкает всё перед собой до башни", rar = 2, arena = 5, cost = 5, kind = "roll", hp = 820, dmg = 60, tower = 260, push = 300, speed = 250, pow = 700, r = 46, m = 11, life = 12, drive = true },
	{ key = "trap", name = "Росянка", info = "Ждёт врага и отшвыривает назад", rar = 2, arena = 3, cost = 3, kind = "spot", hp = 340, dmg = 210, push = 1500, reach = 170, cd = 2.4, pow = 1350, r = 38, m = 6, life = 18 },
	{ key = "glue", name = "Трясина", info = "Замедляет врагов на участке", rar = 2, arena = 1, cost = 2, kind = "spot", hp = 1, pow = 1500, r = 26, m = 1, life = 11, reach = 260, slow = 0.28, flat = true },
	{ key = "boomerang", name = "Серп", info = "Бьёт на пути туда и обратно", rar = 2, arena = 3, cost = 3, kind = "shot", dmg = 120, tower = 115, push = 460, pow = 1500, gs = 0.12, r = 26, m = 1.4, back = true },
	{ key = "flyer", name = "Нетопырь", info = "Летит над землёй прямо к башне", rar = 2, arena = 4, cost = 4, kind = "fly", hp = 300, dmg = 88, tower = 88, push = 200, speed = 130, high = 430, cd = 1.3, pow = 1200, r = 32, m = 1.2 },
	{ key = "pad", name = "Поганка", info = "Отбрасывает врага, который наступил", rar = 2, arena = 2, cost = 2, kind = "spot", hp = 400, pow = 1300, r = 46, m = 8, life = 14, push = 980, bounce = true },
	{ key = "bank", name = "Мимик", info = "Пока жив, даёт ману", rar = 2, arena = 4, cost = 3, kind = "walk", hp = 420, dmg = 25, tower = 25, push = 100, speed = 40, reach = 40, cd = 1.2, pow = 900, r = 34, m = 3, bank = 5 },
	-- особые
	{ key = "guard", name = "Голем", info = "Почти не сдвинуть с места", rar = 3, arena = 5, cost = 5, kind = "walk", hp = 1150, dmg = 80, tower = 95, push = 420, speed = 72, reach = 56, cd = 1.5, pow = 1050, r = 50, m = 9, steady = true },
	{ key = "splitter", name = "Слизь", info = "Погибая, распадается на слизь поменьше, и так дважды", rar = 3, arena = 2, cost = 5, kind = "walk", hp = 420, dmg = 72, tower = 70, push = 300, speed = 105, reach = 46, cd = 1.1, pow = 1200, r = 44, m = 3.4, splitter = 2 },
	{ key = "rocket", name = "Огнечереп", info = "Взрыв с сильным отбросом", rar = 3, arena = 5, cost = 4, kind = "shot", dmg = 270, tower = 260, push = 1150, pow = 1750, gs = 0.5, r = 24, m = 1, blast = 170 },
	{ key = "magnet", name = "Идол", info = "Стягивает врагов к себе", rar = 3, arena = 6, cost = 4, kind = "spot", hp = 260, dmg = 18, pow = 1350, r = 34, m = 6, life = 4.5, reach = 430, pull = 1500 },
	{ key = "blower", name = "Рог бури", info = "Дует врагам навстречу", rar = 3, arena = 4, cost = 4, kind = "spot", hp = 480, pow = 1000, r = 40, m = 8, life = 9, reach = 560, wind = 700 },
	{ key = "freezer", name = "Стужа", info = "Замораживает на 3 секунды", rar = 3, arena = 3, cost = 4, kind = "shot", dmg = 90, tower = 80, push = 0, pow = 1450, r = 28, m = 1.6, blast = 210, freeze = 3 },
	{ key = "giant", name = "Мухомор", info = "Медленный, но удар сносит", rar = 3, arena = 6, cost = 6, kind = "walk", hp = 900, dmg = 155, tower = 160, push = 900, speed = 68, reach = 74, cd = 1.6, pow = 1000, r = 54, m = 8 },
}
local M = { list = L, by = {} }
for i, t in ipairs(L) do
	t.id, t.n, t.gs, t.rest = i, t.n or 1, t.gs or 1, t.rest or 0.15
	M.by[t.key] = t
end
M.START = { "brute", "swarm", "ball", "glider", "shooter", "bomb", "scatter", "wall" }
M.MAX_LEVEL = 10
--- Во сколько раз карта сильнее на этом уровне.
function M.power(level) return 1.09 ^ ((level or 1) - 1) end
return M

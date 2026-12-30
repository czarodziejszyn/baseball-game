-- Shared fake globals for the map builder copies: one DataModel, and a seeded Random.
-- (Lune has no Random. This one is deterministic, but not Roblox's sequence: randomly scattered
-- props end up in other spots than in the game. Shapes, colours and layout are the real thing.)
local roblox = require("@lune/roblox")

local RT = {}
RT.game = roblox.Instance.new("DataModel")
RT.workspace = RT.game:GetService("Workspace")

local Random = {}
Random.__index = Random
function Random.new(seed)
	return setmetatable({ s = (math.floor(seed or 1) % 2147483646) + 1 }, Random)
end
function Random:_next()
	self.s = (self.s * 48271) % 2147483647
	return self.s / 2147483647
end
function Random:NextNumber(a, b)
	a, b = a or 0, b or 1
	return a + (b - a) * self:_next()
end
function Random:NextInteger(a, b)
	return math.floor(a + (b - a + 1) * self:_next())
end
RT.Random = Random

return RT

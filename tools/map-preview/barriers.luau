-- Audit: along every edge of each world's play area, is there a solid barrier a player can't jump over?
local roblox = require("@lune/roblox")
local RT = require("./rt")
local Worlds = require("./Worlds")
local MapBuilder = require("./MapBuilder")
MapBuilder.Build()
local JUMP = 7.5
for _, world in RT.workspace.Map:GetChildren() do
	local def = Worlds.ById[tonumber(string.match(world.Name, "^(%d+)"))]
	local o = Worlds.GetOrigin(def.Id)
	local x0, x1, z0, z1 = Worlds.GetPlayArea(def)
	local solids = {}
	for _, p in world:GetDescendants() do
		if p:IsA("BasePart") and p.CanCollide and p.Size.Magnitude > 1 then
			table.insert(solids, p)
		end
	end
	-- does some solid part (near the edge being checked) contain this point?
	local near = solids
	local function solidAt(pos)
		for _, p in near do
			local rel = p.CFrame:PointToObjectSpace(pos)
			local h = p.Size / 2
			if math.abs(rel.X) <= h.X + 0.3 and math.abs(rel.Y) <= h.Y and math.abs(rel.Z) <= h.Z + 0.3 then
				return true
			end
		end
		return false
	end
	-- needs something solid at knee, waist and above-jump height, each somewhere between 1 stud outside
	-- and 2 studs inside the edge (ix, iz = the inward direction): a padded wall with a net on top counts
	local function blocked(x, z, ix, iz)
		for _, y in { 1.5, 4, JUMP + 0.5 } do
			local found = false
			for step = -4, 8 do
				local d = step * 0.25
				if solidAt(o + roblox.Vector3.new(x + ix * d, y, z + iz * d)) then
					found = true
					break
				end
			end
			if not found then
				return false
			end
		end
		return true
	end
	local gaps = {}
	local function edge(name, fx, fz, from, to, ix, iz)
		-- only parts whose bounds reach within a few studs of this edge line
		near = {}
		local ax, az, bx, bz = fx(from), fz(from), fx(to), fz(to)
		for _, p in solids do
			local c = p.CFrame.Position - o
			local r = p.Size.Magnitude / 2 + 3
			local inX = c.X >= math.min(ax, bx) - r and c.X <= math.max(ax, bx) + r
			local inZ = c.Z >= math.min(az, bz) - r and c.Z <= math.max(az, bz) + r
			if inX and inZ then
				table.insert(near, p)
			end
		end
		local run = nil
		for t = from, to, 3 do
			local x, z = fx(t), fz(t)
			if not blocked(x, z, ix, iz) then
				run = run or t
			elseif run then
				table.insert(gaps, ("%s %d..%d"):format(name, run, t))
				run = nil
			end
		end
		if run then
			table.insert(gaps, ("%s %d..%d"):format(name, run, to))
		end
	end
	local zEnd = z1 - 2 -- the outfield wall itself
	edge("left side z", function() return x0 end, function(t) return t end, z0, zEnd, 1, 0)
	edge("right side z", function() return x1 end, function(t) return t end, z0, zEnd, -1, 0)
	edge("back x", function(t) return t end, function() return z0 end, x0, x1, 0, 1)
	edge("front (outfield wall) x", function(t) return t end, function() return z1 end, x0, x1, 0, -1)
	print(world.Name, if #gaps == 0 then "closed all the way round" else "GAPS: " .. table.concat(gaps, "; "))
end

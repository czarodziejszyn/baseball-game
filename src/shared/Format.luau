--[[
	Format
	Big-number formatting: 1234 -> "1.23K", 5600000 -> "5.6M", etc.
]]

local Format = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

local function trimZeros(s: string): string
	if string.find(s, "%.") then
		s = (string.gsub(s, "0+$", ""))
		s = (string.gsub(s, "%.$", ""))
	end
	return s
end

function Format.Number(n: number): string
	n = tonumber(n) or 0
	if n ~= n then
		return "0"
	end
	local negative = n < 0
	n = math.abs(n)

	local text
	if n < 1000 then
		if n == math.floor(n) then
			text = tostring(n)
		else
			text = trimZeros(string.format("%.1f", n))
		end
	else
		local i = 1
		while n >= 1000 and i < #SUFFIXES do
			n /= 1000
			i += 1
		end
		-- Round DOWN (1999 -> "1.99K", not "2K"), so a player is never shown a number they haven't reached.
		local s
		if n >= 100 then
			s = string.format("%d", math.floor(n + 1e-9))
		elseif n >= 10 then
			s = string.format("%.1f", math.floor(n * 10 + 1e-9) / 10)
		else
			s = string.format("%.2f", math.floor(n * 100 + 1e-9) / 100)
		end
		text = trimZeros(s) .. SUFFIXES[i]
	end

	return (negative and "-" or "") .. text
end

function Format.Cash(n: number): string
	return "$" .. Format.Number(n)
end

function Format.Distance(n: number): string
	return Format.Number(math.floor(n)) .. " ft"
end

function Format.Percent(fraction: number): string
	local p = fraction * 100
	if p >= 10 then
		return string.format("%.0f%%", p)
	elseif p >= 1 then
		return trimZeros(string.format("%.1f", p)) .. "%"
	else
		return trimZeros(string.format("%.2f", p)) .. "%"
	end
end

return Format

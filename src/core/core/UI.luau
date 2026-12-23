--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/UI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: roundAmount, formatIcons and formatTime only.

-- The game's user interface. Rodustry's own UI replaces it (src/view and the Roblox layer).
--
-- Partial (port/status.json): only the static helpers the simulation uses, roundAmount (Block's research costs),
-- formatIcons (a world processor's mission text) and formatTime (what is left of a delay). The rest is the client's interface, which comes with Rodustry's own.
local Iconc = require("../gen/Iconc")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")

local f32 = Num.f32

local UI = {}

-- An int amount rounded down to a step that suits its size: 100 for 100 to 9,999, 1,000 for 10,000 up, and so on.
function UI.roundAmount(number: number): number
	if number >= 1000000000 then
		return Mathf.roundInt(number, 100000000)
	elseif number >= 1000000 then
		return Mathf.roundInt(number, 100000)
	elseif number >= 10000 then
		return Mathf.roundInt(number, 1000)
	elseif number >= 1000 then
		return Mathf.roundInt(number, 100)
	elseif number >= 100 then
		return Mathf.roundInt(number, 100)
	elseif number >= 10 then
		return Mathf.roundInt(number, 10)
	else
		return number
	end
end

-- s with the icon font's character in place of each :name: that names one. (Upstream also looks the name up among the
-- content's icons, which a headless game has none of.)
function UI.formatIcons(s: string): string
	if string.find(s, ":", 1, true) == nil then
		return s
	end

	local out: { string } = {}
	local changed = false

	local checkIcon = false
	-- Java's split drops the empty strings at the end.
	local tokens = string.split(s, ":")
	while tokens[#tokens] == "" do
		table.remove(tokens)
	end
	for _, token in tokens do
		if checkIcon then
			local code = Iconc.codes[token]
			if code ~= nil then
				table.insert(out, utf8.char(code))
				changed = true
				checkIcon = false
			else
				table.insert(out, ":" .. token)
			end
		else
			table.insert(out, token)
			checkIcon = true
		end
	end

	return if changed then table.concat(out) else s
end

-- A time in ticks as "minutes:seconds", with the hours before it once there are any.
function UI.formatTime(ticks: number): string
	local seconds = Num.toInt(f32(f32(ticks) / 60))
	if seconds < 60 then
		return "0:" .. (if seconds < 10 then "0" else "") .. seconds
	end

	local minutes = Num.idiv(seconds, 60)
	local modSec = Num.imod(seconds, 60)
	if minutes < 60 then
		return minutes .. ":" .. (if modSec < 10 then "0" else "") .. modSec
	end

	local hours = Num.idiv(minutes, 60)
	local modMinute = Num.imod(minutes, 60)

	return hours
		.. ":"
		.. (if modMinute < 10 then "0" else "")
		.. modMinute
		.. ":"
		.. (if modSec < 10 then "0" else "")
		.. modSec
end

return table.freeze(UI)

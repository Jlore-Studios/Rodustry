--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/UI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: roundAmount, formatAmount, formatTime and formatIcons only.

-- The game's user interface. Rodustry's own UI replaces it (src/view and the Roblox layer).
--
-- Partial (port/status.json): only the static helpers. The rest is the client's interface, whose dialogs and fragments the
-- ui lane is porting.
local Core = require("../arc/Core")
local Iconc = require("../gen/Iconc")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Strings = require("../arc/util/Strings")

local f32 = Num.f32

local UI = {}

-- The units' letters, from the bundle: loadUnits sets them.
UI.billions, UI.millions, UI.thousands = nil :: string?, nil :: string?, nil :: string?

-- The part of upstream's init that formatAmount needs.
function UI.loadUnits()
	local bundle = Core.bundle :: any
	UI.billions = bundle:get("unit.billions")
	UI.millions = bundle:get("unit.millions")
	UI.thousands = bundle:get("unit.thousands")
end

function UI.formatTime(ticks: number): string
	local seconds = Num.toInt(f32(ticks / 60))
	if seconds < 60 then
		return string.format("0:%s%d", if seconds < 10 then "0" else "", seconds)
	end

	local minutes = Num.idiv(seconds, 60)
	local modSec = seconds % 60
	if minutes < 60 then
		return string.format("%d:%02d", minutes, modSec)
	end

	return string.format("%d:%02d:%02d", Num.idiv(minutes, 60), minutes % 60, modSec)
end

-- number: a whole one. Java's is a long, whose least and greatest, 2^63 either way here, are the infinities.
function UI.formatAmount(number: number): string
	-- Prevent things like bars displaying erroneous representations of casted infinities.
	if number >= 0x8000000000000000 then
		return "∞"
	elseif number <= -0x8000000000000000 then
		return "-∞"
	end

	local mag = math.abs(number)
	local sign = if number < 0 then "-" else ""
	if mag >= 1000000000 then
		return `{sign}{Strings.fixed(f32(f32(mag) / 1000000000), 1)}[gray]{UI.billions or "null"}[]`
	elseif mag >= 1000000 then
		return `{sign}{Strings.fixed(f32(f32(mag) / 1000000), 1)}[gray]{UI.millions or "null"}[]`
	elseif mag >= 10000 then
		return string.format("%d[gray]%s[]", Num.idiv(number, 1000), UI.thousands or "null")
	elseif mag >= 1000 then
		return `{sign}{Strings.fixed(f32(f32(mag) / 1000), 1)}[gray]{UI.thousands or "null"}[]`
	else
		return string.format("%d", number)
	end
end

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

-- s with the icon font's character in place of each :name: that names one, or a content whose icon Fonts has loaded.
function UI.formatIcons(s: string): string
	if string.find(s, ":", 1, true) == nil then
		return s
	end

	-- Required here, since Fonts' own requires need the content's, which need this module.
	local Fonts = (require :: any)("../ui/Fonts")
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
			elseif Fonts.hasUnicodeStr(token) then
				table.insert(out, Fonts.getUnicodeStr(token))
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

return UI

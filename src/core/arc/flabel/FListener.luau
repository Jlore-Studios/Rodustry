--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/FListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: end() is end_().

-- Simple listener for fancy label events. A listener copies what it doesn't define: event = FListener.event.
local FListener = {}

export type FListener = any

-- Called each time an EVENT token is processed, with the event's name in the token: {EVENT=player_name} gives player_name.
function FListener.event(_self: FListener, _event: string) end

-- Called when the char progression reaches the end.
function FListener.end_(_self: FListener) end

-- Called when variable tokens are replaced in text. This is an alternative method to deal with variables, other than
-- directly assigning replacement values to the label. Replacements returned by this method have priority over direct values,
-- unless nil is returned.
function FListener.replaceVariable(_self: FListener, variable: string): string?
	return variable
end

-- Called when a new character, a number, is displayed. May be called many times per frame depending on the label
-- configurations and text speed. Useful to do a certain action each time a character is displayed, like playing a sound
-- effect.
function FListener.onChar(_self: FListener, _ch: number) end

return table.freeze(FListener) :: any

--!strict
-- Rodustry: original file (GPL-3.0).
-- What upstream's annotation processor (AssetsProcess.java) generates as mindustry.gen.Icon: the icon font's characters as
-- drawables.
--
-- Icon.power is a character of Fonts.icon and Icon.powerSmall one of Fonts.def, for each name of Iconc. Each is nil until
-- load(), which needs both fonts.
local Fonts = require("../ui/Fonts")
local Iconc = require("./Iconc")
local ObjectMap = require("../arc/struct/ObjectMap")

local Icon = {} :: any

-- All of them, by name.
Icon.icons = ObjectMap.new()

function Icon.load()
	for _, name in Iconc.NAMES do
		local code = Iconc.codes[name]
		local small = Fonts.getGlyph(Fonts.def, code)
		local icon = Fonts.getGlyph(Fonts.icon, code)
		Icon[name .. "Small"], Icon[name] = small, icon
		Icon.icons:put(name, icon)
		Icon.icons:put(name .. "Small", small)
	end
end

return Icon

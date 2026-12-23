--!strict
-- Rodustry: original file (GPL-3.0).

-- The interface's icons, which upstream generates as mindustry.gen.Icon: a TextureRegionDrawable by each of Iconc's names
-- (Icon.warning), and a small one by the name and Small (Icon.warningSmall). As in Java, each is nil until load gives it.
local Fonts = require("../ui/Fonts")
local Iconc = require("./Iconc")
local ObjectMap = require("../arc/struct/ObjectMap")

local Icon: { [string]: any } = {}

-- All of them, by name.
Icon.icons = ObjectMap.new()

function Icon.load()
	for _, code in utf8.codes(Iconc.all) do
		local name = Iconc.codeToName[code]
		Icon[name .. "Small"] = Fonts.getGlyph(Fonts.def, code)
		Icon[name] = Fonts.getGlyph(Fonts.icon, code)
		Icon.icons:put(name, Icon[name])
		Icon.icons:put(name .. "Small", Icon[name .. "Small"])
	end
end

-- The port's: as before load. A test puts things back with it.
function Icon.unload()
	for _, name in Icon.icons:keys() do
		Icon[name] = nil
	end
	Icon.icons:clear()
end

return Icon

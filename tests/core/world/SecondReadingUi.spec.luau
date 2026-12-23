--!strict
-- Rodustry: original file (GPL-3.0).
-- What the second reading of world/ found that a player sees, against data/upstream/vectors/saves-reading-ui.json
-- (tools/extract/VectorsSavesReadingUi.java): the config of a processor in the table that the game gives it, and the
-- stats of thermal generators whose numbers a float rounds at every step.
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local screens = require("../../screens")
local Core = require("../../../src/core/arc/Core")
local Fonts: any = require("../../../src/core/ui/Fonts")
local GameState = require("../../../src/core/core/GameState")
local Liquids = require("../../../src/core/content/Liquids")
local LiquidStack = require("../../../src/core/type/LiquidStack")
local LogicBlock = require("../../../src/core/world/blocks/logic/LogicBlock")
local Num = require("../../../src/core/java/Num")
local Stat = require("../../../src/core/world/meta/Stat")
local Team: any = require("../../../src/core/game/Team")
local ThermalGenerator = require("../../../src/core/world/blocks/power/ThermalGenerator")
local Vars: any = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/saves-reading-ui.json"))
local f32 = Num.f32

-- Runs as the recorder's cases do, then puts back the liquids' icons and names.
local function hosted(run: () -> ())
	screens.hosted(vectors, function()
		for _, font in { Fonts.def, Fonts.outline } do
			local data = font:getData()
			for _, ch in utf8.codes("0123456789.-/") do
				data:setGlyph(ch, data:getGlyph(string.byte(if ch % 2 == 0 then "b" else "a")))
			end
		end
		Vars.state = GameState.new()
		local had: { [any]: any } = {}
		for _, liquid in Vars.content:liquids() do
			had[liquid] = { liquid.uiIcon, liquid.localizedName }
			liquid.uiIcon = Core.atlas:find("liquid-" .. liquid.name)
			liquid.localizedName = liquid.name
		end
		local ok, err = pcall(run)
		for liquid, was in had do
			liquid.uiIcon, liquid.localizedName = was[1], was[2]
		end
		if not ok then
			error(err, 0)
		end
	end, vectors.texts)
end

return keep({ Core, Vars }, {
	["a processor's config is a pencil that opens its editor"] = function()
		hosted(function()
			local told: { string } = {}
			local block: any = LogicBlock.new("reading-processor")
			local build = block:newBuilding()
			build.block, build.team = block, Team.sharded
			build.showEditDialog = function()
				table.insert(told, "edit")
			end
			screens.play(vectors.cases.processor, function(root)
				build:buildConfiguration(root)
			end, {}, told)
		end)
	end,

	["a thermal generator's stats round as Java's do"] = function()
		hosted(function()
			local thermals = {
				{ f32(0.01), f32(0.01), f32(7 / 60), 3 },
				{ f32(0.02), f32(0.01), f32(7 / 60), 5 },
				{ f32(1.8), 1, f32(f32(5 / 9) / 60), 3 },
				{ f32(0.3), f32(0.7), f32(0.1), 2 },
			}
			screens.play(vectors.cases.stats, function(root)
				for i, of in thermals do
					local block: any = ThermalGenerator.new(`reading-thermal-{i - 1}`)
					block.powerProduction, block.displayEfficiencyScale = of[1], of[2]
					block.outputLiquid = LiquidStack.new(Liquids.water, of[3])
					block.size = of[4]
					block:setStats()
					for _, stat: any in { block.generationType, Stat.output } do
						for _, value in block.stats:toMap():get(stat.category):get(stat) do
							root:tableCons(function(t)
								value(t)
							end)
						end
					end
					root:row()
				end
			end, {})
		end)
	end,
})

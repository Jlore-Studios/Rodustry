--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/BuildingCacheLayer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: translated to Luau.

-- The layers cached buildings draw on. A JavaEnum whose constants also carry their layer (Layer's float); all is
-- values(), in ordinal order: iterate that.
local JavaEnum = require("../java/JavaEnum")
local Layer = require("./Layer")
local Num = require("../java/Num")

export type BuildingCacheLayer = JavaEnum.Value & { layer: number }

local function value(name: string, ordinal: number, layer: number): BuildingCacheLayer
	return table.freeze({ name = name, ordinal = ordinal, layer = layer })
end

local BuildingCacheLayer: { [string]: any } = {
	under = value("under", 0, Num.f32(Layer.block - 0.5)),
	normal = value("normal", 1, Layer.block),
}

-- values(): computed before the all field joins the table, which JavaEnum.values would trip on.
local all = JavaEnum.values(BuildingCacheLayer :: any)
BuildingCacheLayer.all = table.freeze(all)
BuildingCacheLayer.amount = #all

local layers = table.create(#all, 0)
for i = 0, BuildingCacheLayer.amount - 1 do
	layers[i + 1] = (all[i + 1] :: any).layer
end
BuildingCacheLayer.layers = layers

return table.freeze(BuildingCacheLayer)

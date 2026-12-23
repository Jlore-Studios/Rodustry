--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save12.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Changes data patches to be read before content, and adds support for more complex data patch IO.
local ImageAsset = require("../../mod/data/ImageAsset")
local JavaString = require("../../java/JavaString")
local PatchAsset = require("../../mod/data/PatchAsset")
local SaveVersion = require("../SaveVersion")
local Seq = require("../../arc/struct/Seq")
local Vars = require("../../Vars")

local Save12 = setmetatable({}, SaveVersion)
Save12.__index = Save12

export type Save12 = any

function Save12.new(): Save12
	local self = setmetatable({}, Save12)
	SaveVersion.construct(self, 12)
	return self
end

function Save12.readDataPatches(_self: Save12, stream: any, _saveState: any)
	stream:readInt() -- version - ignored for now

	local assets = Seq.new()

	local patchAmount = stream:readInt()
	for _ = 1, patchAmount do
		local len = stream:readInt()
		local bytes = buffer.create(len)
		stream:readFully(bytes)
		assets:add(PatchAsset.new(JavaString.fromBytes(buffer.tostring(bytes))))
	end

	local imageAmount = stream:readInt()
	for _ = 1, imageAmount do
		local name = stream:readUTF()
		-- width/height ignored
		stream:readShort()
		stream:readShort()
		local bytes = buffer.create(stream:readInt())
		stream:readFully(bytes)
		assets:add(ImageAsset.new(name, Vars.assetCache:add(bytes)))
	end

	SaveVersion.loadAssets(assets)
end

return Save12

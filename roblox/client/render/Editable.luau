--!strict
-- Rodustry: original file (GPL-3.0).
-- The empty images that the game draws into as it runs (EditableImage). There may be none, for one of two reasons: a client has
-- 80 MB for all of them, and a published game may have none at all until its owner allows it (docs/API.md, "allow the game to
-- make images"). Studio allows them for any file. In the second case Roblox gives an image all the same, and errors
-- whenever it is used, which would fail every frame. So the first one is tried, and if it is such a one, the log says
-- what to do, once, and nobody gets any: then the game shows what it can without.
local AssetService = game:GetService("AssetService")

local Editable = {}

-- What Roblox's error says of an image that may not be used.
local REFUSED = "not accessible"

-- Whether they may be used, once one was tried.
local may: boolean? = nil

-- An image of so many pixels, all clear, or nil if there can't be one.
function Editable.new(width: number, height: number): EditableImage?
	if may == false then
		return nil
	end
	local ok, made = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(width, height) })
	end)
	if not ok or made == nil then
		return nil
	end
	if may == nil then
		local used, why: any = pcall(function()
			made:ReadPixelsBuffer(Vector2.zero, Vector2.one)
		end)
		may = used or string.find(tostring(why), REFUSED, 1, true) == nil
		if not may then
			warn(
				"Rodustry: this game may make no images, so much of it looks plain. Its owner can allow it: "
					.. "Experience Settings, Security, Allow Mesh / Image APIs."
			)
			return nil
		end
	end
	return made
end

-- Whether Roblox has refused them.
function Editable.refused(): boolean
	return may == false
end

return Editable

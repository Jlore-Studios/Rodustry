--!strict
-- Rodustry: original file (GPL-3.0).
-- The two images that show a disc whose color changes from its middle to its edge (arc's Fill.light), which a part can't:
-- rim is clear in the middle and solid at the edge, core the other way around. Both are white, to be tinted.
local AssetService = game:GetService("AssetService")

local Discs = {}
Discs.__index = Discs

-- Pixels to a side.
local SIZE = 128

type Kept = { image: EditableImage? }

export type Discs = typeof(setmetatable({} :: { kept: { rim: Kept?, core: Kept? } }, Discs))

function Discs.new(): Discs
	return setmetatable({ kept = {} }, Discs)
end

local function make(rim: boolean): EditableImage?
	local size = Vector2.new(SIZE, SIZE)
	local ok, image = pcall(function()
		return AssetService:CreateEditableImage({ Size = size })
	end)
	if not ok or image == nil then
		return nil
	end
	local pixels = buffer.create(SIZE * SIZE * 4)
	buffer.fill(pixels, 0, 255)
	for y = 0, SIZE - 1 do
		for x = 0, SIZE - 1 do
			local dx, dy = (x + 0.5) * 2 / SIZE - 1, (y + 0.5) * 2 / SIZE - 1
			local far = math.sqrt(dx * dx + dy * dy)
			local alpha = if far > 1 then 0 elseif rim then far else 1 - far
			buffer.writeu8(pixels, (y * SIZE + x) * 4 + 3, math.round(alpha * 255))
		end
	end
	image:WritePixelsBuffer(Vector2.zero, size, pixels)
	return image
end

-- An image, made when it is first asked for. Nil if Roblox gave none.
function Discs.get(self: Discs, name: "rim" | "core"): any?
	local kept = self.kept[name]
	if kept == nil then
		kept = { image = make(name == "rim") }
		self.kept[name] = kept
	end
	return (kept :: Kept).image
end

return Discs

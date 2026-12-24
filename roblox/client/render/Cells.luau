--!strict
-- Rodustry: original file (GPL-3.0).
-- The images of sheets (src/view/Bursts, src/view/Sheets), from their pixels, and the pixels of sprites for
-- them. A client has 80 MB for all the images it can edit, so none stays one of those: Roblox makes content of it that can't be edited, which is free. Until then there is no sheet, and where it can't be, never.
local AssetService = game:GetService("AssetService")

local Trials = require("./Trials")

local Cells = {}

-- What a texture's object is (Backend's object).
export type Object = { Size: Vector2, content: Content }

local function settled(image: EditableImage): Content?
	local ok, result, content = pcall(function(): (any, any)
		return AssetService:CreateDataModelContentAsync(Content.fromObject(image))
	end)
	return if ok and result == Enum.CreateContentResult.Success then content else nil
end

-- Makes an image of pixels, four bytes each from its top left, and tells ready.
function Cells.make(width: number, height: number, pixels: buffer, ready: (object: any) -> ())
	task.spawn(function()
		local size = Vector2.new(width, height)
		local ok, image = pcall(function()
			return AssetService:CreateEditableImage({ Size = size })
		end)
		if not ok or image == nil then
			return
		end
		Trials.wrote(size)
		image:WritePixelsBuffer(Vector2.zero, size, pixels)
		local content = settled(image)
		image:Destroy()
		if content ~= nil then
			ready({ Size = size, content = content } :: Object)
		end
	end)
end

-- What gives the pixels of a region (Sheets.Read), by what reads sprites.
function Cells.reader(sources: any): (region: any, ready: (pixels: any?) -> ()) -> ()
	return function(region: any, ready: (pixels: any?) -> ())
		sources:ask(region.texture.name, region.u, region.v, region.u2, region.v2, function(image: EditableImage?)
			if image == nil then
				ready(nil)
				return
			end
			local size = image.Size
			ready({ data = image:ReadPixelsBuffer(Vector2.zero, size), width = size.X, height = size.Y })
		end)
	end
end

return Cells

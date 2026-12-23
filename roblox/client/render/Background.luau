--!strict
-- Rodustry: original file (GPL-3.0).
-- A planet behind a map (Rules.planetBackground), which upstream draws into a buffer once, when a world is there. A
-- scene (Scene) can't be drawn into an image, and its meshes take a while, so it stands where that buffer's picture is,
-- and works on until it is as the buffer would have it.
--
--   background:begin(buffer)     whether what goes into this buffer is its own: then the steps that follow go to step
--   background:step(source)      a "gl" or "mesh" step
--   background:find(texture)     what stands for that buffer's texture, a Frame, or nil. Once each frame that shows it
--   background:next()            each frame of the screen ends with this
local Assets = require("./Assets")
local Scene = require("./Scene")

local Background = {}
Background.__index = Background

export type Background = typeof(setmetatable(
	{} :: {
		scene: Scene.Scene,
		-- The renderer's buffer, or nil while it has none.
		own: () -> any,
		holder: Frame,
		texture: any,
		width: number,
		height: number,
		airs: { ImageLabel },
	},
	Background
))

-- own gives the buffer now. pause lets a frame go by (task.wait).
function Background.new(assets: Assets.Assets, own: () -> any, pause: () -> ()): Background
	local scene = Scene.new(assets, pause)
	local holder = Instance.new("Frame")
	holder.Name = "Background"
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.ClipsDescendants = true
	holder.Size = UDim2.fromScale(1, 1)
	scene.frame.Size = UDim2.fromScale(1, 1)
	scene.frame.Parent = holder
	return setmetatable({
		scene = scene,
		own = own,
		holder = holder,
		texture = nil :: any,
		width = 1,
		height = 1,
		airs = {},
	}, Background)
end

function Background.begin(self: Background, buffer: any): boolean
	if buffer == nil or buffer ~= self.own() then
		return false
	end
	self.texture = buffer:getTexture()
	self.width, self.height = buffer:getWidth(), buffer:getHeight()
	return true
end

local function show(self: Background, shown: Scene.Shown)
	for i, air in shown.airs do
		if i > #self.airs then
			local new = Instance.new("ImageLabel")
			new.BackgroundTransparency = 1
			new.BorderSizePixel = 0
			new.ScaleType = Enum.ScaleType.Stretch
			new.ZIndex = 2
			new.Parent = self.holder
			self.airs[i] = new
		end
		local label = self.airs[i]
		label.ImageContent = Content.fromObject(air.image)
		label.Size = UDim2.fromScale(air.width / self.width, air.height / self.height)
		label.Position =
			UDim2.fromScale((air.x - air.width / 2) / self.width, 1 - (air.y + air.height / 2) / self.height)
	end
	for i = #self.airs, #shown.airs + 1, -1 do
		self.airs[i]:Destroy()
		self.airs[i] = nil
	end
end

function Background.step(self: Background, source: any)
	local shown = self.scene:step(source, 0, 0, self.width, self.height)
	if shown ~= nil then
		show(self, shown)
	end
end

function Background.find(self: Background, texture: any): Frame?
	if texture == nil or texture ~= self.texture then
		return nil
	end
	if not self.scene:settled() then
		local shown = self.scene:again()
		if shown ~= nil then
			show(self, shown)
		end
	end
	return self.holder
end

function Background.next(self: Background)
	self.scene:next()
end

return Background

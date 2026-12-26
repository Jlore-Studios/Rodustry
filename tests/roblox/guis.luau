--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface as one tree, for what reads the screen: its ScreenGui, and those of its layers beside it (ScreenBackend.layer), each as if it were a frame
-- in the first one, named Layer, that is seen while it is on, as high as its DisplayOrder says.
local roblox = require("@lune/roblox")

local guis = {}

-- Higher than any sprite.
local FRONT = 1000000

local function layer(gui: any): any
	local own: any = {
		ClassName = "Frame",
		Name = "Layer",
		gui = gui,
		Visible = gui.Enabled,
		ZIndex = FRONT + gui.DisplayOrder,
		Position = roblox.UDim2.new(),
		Size = roblox.UDim2.fromScale(1, 1),
		Rotation = 0,
		AnchorPoint = roblox.Vector2.zero,
		ClipsDescendants = false,
		BackgroundColor3 = roblox.Color3.new(),
		BackgroundTransparency = 1,
	}
	function own.IsA(_self: any, class: string): boolean
		return class == "Frame" or class == "GuiObject" or class == "Instance"
	end
	function own.GetChildren(_self: any): { any }
		return gui:GetChildren()
	end
	function own.GetDescendants(_self: any): { any }
		return gui:GetDescendants()
	end
	function own.FindFirstChildOfClass(_self: any, class: string): any
		return gui:FindFirstChildOfClass(class)
	end
	return own
end

-- parent: the player's PlayerGui. nil before there is an interface.
function guis.of(parent: any): any
	local gui = parent:FindFirstChild("Rodustry")
	if gui == nil then
		return nil
	end
	local own: any = { ClassName = "ScreenGui", Name = gui.Name, gui = gui }
	function own.IsA(_self: any, class: string): boolean
		return gui:IsA(class)
	end
	function own.GetChildren(_self: any): { any }
		local children = gui:GetChildren()
		for _, beside in parent:GetChildren() do
			if beside.Name == "RodustryLayer" then
				table.insert(children, layer(beside))
			end
		end
		return children
	end
	function own.GetDescendants(self: any): { any }
		local all = {}
		for _, child in self:GetChildren() do
			table.insert(all, child)
			for _, object in child:GetDescendants() do
				table.insert(all, object)
			end
		end
		return all
	end
	function own.FindFirstChildOfClass(_self: any, class: string): any
		return gui:FindFirstChildOfClass(class)
	end
	return own
end

return guis

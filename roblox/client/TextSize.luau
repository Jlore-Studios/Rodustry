--!strict
-- Rodustry: original file (GPL-3.0).
-- Roblox draws every text larger for a player who has chosen so in its settings (Text Size), also the game's. Each of the game's
-- letters is an object of its own with a place that the game has worked out, so larger ones would run into each other. This says which
-- size to give Roblox for a letter to come out as the game wants it. Players make the game's texts larger with its own setting,
-- UI Scaling, which moves the rest along.
--
--   TextSize.of(size)          the size to give Roblox; size itself, as long as the player has chosen nothing
--   TextSize.shown(size)       how large Roblox shows that one
--   TextSize.follow(...)       from now on the game's letters in these parents change with the setting
local GuiService = game:GetService("GuiService")

local TextSize = {}

-- The largest TextSize there is.
TextSize.MOST = 100
-- What ScreenBackend and PartBackend call that in which all their objects are.
local ROOTS: { [string]: boolean } = { Rodustry = true, RodustryLayer = true, Sprites = true }

local ENDLESS = Vector2.new(1e5, 1e5)

-- How large each whole size is shown, or nil while each is as large as it says.
local heights: { number }? = nil

-- A line is as high as its size, and what the player has chosen on top of that. Roblox tells it in no other way.
local function measure(): { number }?
	local preferred: any = GuiService.PreferredTextSize
	if preferred == nil or preferred.Name == "Medium" then
		return nil
	end
	local TextService = game:GetService("TextService")
	local out = {}
	for size = 1, TextSize.MOST do
		local before = out[size - 1] or 0
		-- Never smaller than a smaller one's, so that it can be turned around.
		out[size] = math.max(before, TextService:GetTextSize("", size, Enum.Font.BuilderSans, ENDLESS).Y)
	end
	return if out[TextSize.MOST] > 0 then out else nil
end

heights = measure()

function TextSize.shown(size: number): number
	local all = heights
	if all == nil then
		return size
	end
	local low = math.clamp(math.floor(size), 0, TextSize.MOST)
	local from = if low == 0 then 0 else all[low]
	if low == TextSize.MOST then
		return from
	end
	return from + (all[low + 1] - from) * (size - low)
end

function TextSize.of(size: number): number
	local all = heights
	if all == nil then
		return size
	end
	if size >= all[TextSize.MOST] then
		return TextSize.MOST
	end
	local low, high = 0, TextSize.MOST
	-- The largest whole size that is shown no larger, and as much of the next as is left.
	while high - low > 1 do
		local middle = (low + high) // 2
		if all[middle] <= size then
			low = middle
		else
			high = middle
		end
	end
	local from = if low == 0 then 0 else all[low]
	return low + (size - from) / (all[low + 1] - from)
end

function TextSize.follow(...: Instance)
	local parents = { ... }
	GuiService:GetPropertyChangedSignal("PreferredTextSize"):Connect(function()
		local labels: { [TextLabel]: number } = {}
		for _, parent in parents do
			for _, root in parent:GetChildren() do
				if not ROOTS[root.Name] then
					continue
				end
				for _, object in root:GetDescendants() do
					if object:IsA("TextLabel") then
						labels[object] = TextSize.shown(object.TextSize)
					end
				end
			end
		end
		heights = measure()
		for label, size in labels do
			label.TextSize = TextSize.of(size)
		end
	end)
end

return TextSize

--!strict
-- Rodustry: original file (GPL-3.0).
-- PartBackend's groups (Backend.createGroup): images that move as one are ImageLabels on one part. In Studio, 720 units of 8 images
-- took 11.5 ms of script and 8 of Roblox's to move as a part for each image, and 1.9 and nothing as a part for each unit.
--
-- A label that changes within its part costs Roblox about as much as a part that moves, so only what stays as it is belongs in one. A
-- group that is done with waits for the next, with its labels, switched off: a SurfaceGui that is only out of sight is drawn all the same.
local Assets = require("./Assets")
local Backend = require("./Backend")
local TopFace = require("./TopFace")

local Groups = {}
Groups.__index = Groups

-- The canvas's pixels to a unit, so that a label is off its place by a 32nd of one at most, and the most it has to a side.
local FINE, MOST = 16, 2048
-- How many groups that are done with may wait.
local WAITING = 128
-- The color of an image that isn't there, as PartBackend has it.
local MISSING = Color3.new(1, 0, 1)

-- What a label was told.
type Member = {
	label: ImageLabel,
	look: Backend.Look?,
	-- Whether it is one color: its own background.
	plain: boolean,
	missing: boolean,
	flipX: boolean,
	flipY: boolean,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	color: number,
	alpha: number,
}

export type Group = {
	-- What PartBackend.move and hide read of a sprite.
	part: BasePart,
	form: number,
	turn: number,
	look: Backend.Look,
	gui: SurfaceGui,
	members: { Member },
	count: number,
	width: number,
	height: number,
}

export type Groups = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		-- PartBackend's: a new part, a new gui for one, its size by the picture's, what a sprite with a gui is, and where to wait.
		tools: Tools,
		waiting: { Group },
	},
	Groups
))

export type Tools = {
	part: () -> BasePart,
	surface: () -> SurfaceGui,
	size: (part: BasePart, width: number, height: number) -> (),
	form: number,
	away: CFrame,
}

local LOOK: Backend.Look = table.freeze({ kind = "rect" :: "rect", u = 0, v = 0, u2 = 1, v2 = 1 })

function Groups.new(assets: Assets.Assets, tools: Tools): Groups
	return setmetatable({ assets = assets, tools = tools, waiting = {} }, Groups)
end

function Groups.create(self: Groups): Group
	local group = table.remove(self.waiting)
	if group ~= nil then
		group.gui.Enabled = true
		return group
	end
	local part, gui = self.tools.part(), self.tools.surface()
	part.Transparency = 1
	gui.Parent = part
	return {
		part = part,
		form = self.tools.form,
		turn = TopFace.GUI_TURN,
		look = LOOK,
		gui = gui,
		members = {},
		count = 0,
		width = 0,
		height = 0,
	}
end

function Groups.size(self: Groups, group: Group, width: number, height: number, count: number)
	if group.width ~= width or group.height ~= height then
		group.width, group.height = width, height
		self.tools.size(group.part, width, height)
		local fine = math.min(FINE, MOST / math.max(width, height))
		group.gui.CanvasSize = Vector2.new(math.max(1, math.ceil(width * fine)), math.max(1, math.ceil(height * fine)))
		-- They are placed by the box.
		for _, member in group.members do
			member.width = -1
		end
	end
	for n = count + 1, group.count do
		group.members[n].label.Visible = false
	end
	for n = group.count + 1, math.min(count, #group.members) do
		group.members[n].label.Visible = true
	end
	group.count = count
end

local function newMember(group: Group, n: number): Member
	local label = Instance.new("ImageLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.ScaleType = Enum.ScaleType.Stretch
	label.ZIndex = n
	label.Parent = group.gui
	local member: Member = {
		label = label,
		look = nil,
		plain = false,
		missing = false,
		flipX = false,
		flipY = false,
		x = 0,
		y = 0,
		width = -1,
		height = -1,
		rotation = 0,
		color = -1,
		alpha = -1,
	}
	group.members[n] = member
	return member
end

-- Has a label show a look, mirrored or not.
local function dress(self: Groups, member: Member, look: Backend.Look, flipX: boolean, flipY: boolean)
	local label = member.label
	local object, asset = look.object, if look.image ~= nil then self.assets:get(look.image) else nil
	local before = member.look
	member.look, member.flipX, member.flipY = look, flipX, flipY
	member.plain, member.missing = object == nil and asset == nil, look.image ~= nil and asset == nil
	member.color = -1
	if member.plain then
		label.ImageTransparency = 1
		return
	end
	label.BackgroundTransparency = 1
	local left, top, wide, high = 0, 0, 0, 0
	if object ~= nil then
		-- Image and ImageContent are two names of one thing on Roblox, but not in Lune, where the last one told has to win too.
		if before == nil or before.object == nil then
			label.Image = ""
		end
		label.ImageContent = Content.fromObject(object)
		wide, high = object.Size.X, object.Size.Y
	else
		local its = asset :: Assets.Asset
		if before ~= nil and before.object ~= nil then
			label.ImageContent = Content.none
		end
		label.Image = its.image
		left, top, wide, high = its.left or 0, its.top or 0, its.width, its.height
	end
	local x, y = left + look.u * wide, top + look.v * high
	local width, height = (look.u2 - look.u) * wide, (look.v2 - look.v) * high
	if flipX then
		x, width = x + width, -width
	end
	if flipY then
		y, height = y + height, -height
	end
	label.ImageRectOffset, label.ImageRectSize = Vector2.new(x, y), Vector2.new(width, height)
end

function Groups.set(
	self: Groups,
	group: Group,
	n: number,
	look: Backend.Look,
	x: number,
	y: number,
	rotation: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean
)
	local member = group.members[n] or newMember(group, n)
	local label = member.label
	if member.look ~= look or member.flipX ~= flipX or member.flipY ~= flipY then
		dress(self, member, look, flipX, flipY)
	end
	if member.rotation ~= rotation then
		member.rotation = rotation
		-- A gui's goes clockwise.
		label.Rotation = -rotation
	end
	local sized = member.width ~= width or member.height ~= height
	-- A width below 0 is after the group's own size changed.
	if member.x ~= x or member.y ~= y or member.width < 0 then
		member.x, member.y = x, y
		label.Position = UDim2.fromScale(0.5 + x / group.width, 0.5 - y / group.height)
	end
	if sized then
		member.width, member.height = width, height
		label.Size = UDim2.fromScale(width / group.width, height / group.height)
	end
end

function Groups.color(_self: Groups, group: Group, n: number, color: number, alpha: number)
	local member = group.members[n] or newMember(group, n)
	if member.color == color and member.alpha == alpha then
		return
	end
	member.color, member.alpha = color, alpha
	local label = member.label
	local seen = Color3.new(
		bit32.extract(color, 0, 8) / 255,
		bit32.extract(color, 8, 8) / 255,
		bit32.extract(color, 16, 8) / 255
	)
	if member.plain then
		label.BackgroundColor3 = if member.missing then MISSING else seen
		label.BackgroundTransparency = 1 - alpha
	else
		label.ImageColor3 = seen
		label.ImageTransparency = 1 - alpha
	end
end

function Groups.drop(self: Groups, group: Group)
	if #self.waiting >= WAITING then
		group.part:Destroy()
		return
	end
	group.gui.Enabled = false
	group.part.CFrame = self.tools.away
	for _, member in group.members do
		-- An image made as the game runs isn't held on to.
		if member.look ~= nil and member.look.object ~= nil then
			member.label.ImageContent = Content.none
			member.look = nil
		end
	end
	table.insert(self.waiting, group)
end

function Groups.clear(self: Groups)
	for _, group in self.waiting do
		group.part:Destroy()
	end
	table.clear(self.waiting)
end

return Groups

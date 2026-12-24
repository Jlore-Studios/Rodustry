--!strict
-- Rodustry: original file (GPL-3.0).
-- A gamepad plays as a computer's mouse and keyboard do, for who has nothing else, as on a console: upstream has no way to play
-- with one. The right stick moves a pointer of the game's own, and the rest are the keys and the buttons that upstream begins with.
--
--   Gamepad.new(input, parent)    once one is used (HostInput). input: the HostInput. parent: the player's PlayerGui
--   pad:began(name)               a button, by its name in Enum.KeyCode; pad:ended(name), and pad:stick(name, x, y)
--   pad:update(seconds)           as a frame begins
--   pad:rest()                    the player took the mouse
--   pad:release()                 lets go of everything
--
-- Where there is no unit to steer, in the menus and with a dialog open, the left stick moves the pointer too, and B goes back. Over the tree
-- of the research it moves the view.
-- There the D-pad takes the pointer to the next button (Buttons), and in the world it chooses the block to build, with upstream's keys for
-- that. The pointer is drawn a little to a button that it comes to slowly, and rests in the middle of a tile that can be built on or mined.
-- Start is Roblox's own. For who only watches WatchPad has the gamepad, but for the way into the menu.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core = rodustry:WaitForChild("core")
local Buttons = require("./Buttons")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any
local Watching = require(rodustry:WaitForChild("view"):WaitForChild("Watching")) :: any

local Gamepad = {}
Gamepad.__index = Gamepad

-- How far a stick leans before it counts, and how far to one side before it is that way too.
Gamepad.DEAD, Gamepad.ASIDE = 0.2, 0.38
-- The pointer's speed with the stick all the way over, in heights of the screen a second. It is slow near the middle, to aim.
Gamepad.SPEED = 1.3
-- How fast the left stick moves the view over the tree of the research, in the same.
Gamepad.TREE = 1.2
-- How far from a button the pointer is drawn to it, in pixels, and how fast: the part of the way in a second. So it goes where
-- the D-pad sends it too, only faster. With the stick all the way over it is drawn to nothing.
Gamepad.NEAR, Gamepad.PULL, Gamepad.GLIDE = 24, 5, 20
-- A bumper that is held turns the wheel again after so many seconds, and then this often.
Gamepad.FIRST, Gamepad.AGAIN = 0.4, 0.12

local MOUSE: { [string]: string } = {
	ButtonA = "MouseButton1",
	ButtonR2 = "MouseButton1",
	ButtonB = "MouseButton2",
	ButtonL2 = "MouseButton2",
	ButtonX = "MouseButton3",
}
local KEYS: { [string]: string } = {
	ButtonY = "LeftControl",
	ButtonL3 = "LeftShift",
	ButtonR3 = "R",
	ButtonSelect = "Escape",
}
type Way = { x: number, y: number, key: string, other: string }
-- The D-pad: where it goes in a menu, its key in the world, and the one with Y held.
local WAYS: { [string]: Way } = {
	DPadUp = { x = 0, y = 1, key = "Comma", other = "M" },
	DPadDown = { x = 0, y = -1, key = "Period", other = "Space" },
	DPadLeft = { x = -1, y = 0, key = "Left", other = "Q" },
	DPadRight = { x = 1, y = 0, key = "Right", other = "E" },
}
local WHEEL: { [string]: number } = { ButtonR1 = -1, ButtonL1 = 1 }

type Stick = { x: number, y: number }

export type Gamepad = typeof(setmetatable(
	{} :: {
		input: any,
		gui: ScreenGui,
		pointer: Frame,
		shown: boolean,
		-- The buttons that are down, and what each is for the game.
		down: { [string]: { key: string?, mouse: string? } },
		left: Stick,
		right: Stick,
		-- The keys that the left stick holds.
		steers: { [string]: boolean },
		-- The bumper or the way of the D-pad that is held, and the seconds until it counts again.
		wheel: string?,
		wait: number,
		-- What of a pixel the pointer still has to go.
		restX: number,
		restY: number,
		-- The button that the pointer is on its way to, or the place, and the seconds it has been there.
		goal: { button: any?, x: number, y: number, been: number }?,
		moving: boolean,
		-- Called once, when the game is there and the player uses it. One that lies there may be connected too.
		told: boolean,
		tell: () -> (),
	},
	Gamepad
))

function Gamepad.new(input: any, parent: Instance, tell: () -> ()): Gamepad
	-- Or its buttons would go from one letter of the game's to the next, each a thing of its own to Roblox.
	GuiService.GuiNavigationEnabled = false
	local gui = Instance.new("ScreenGui")
	gui.Name = "RodustryPointer"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = 100
	gui.Enabled = false
	gui.Parent = parent
	local pointer = Instance.new("Frame")
	pointer.AnchorPoint = Vector2.new(0.5, 0.5)
	pointer.Size = UDim2.fromOffset(18, 18)
	pointer.BackgroundTransparency = 1
	pointer.Parent = gui
	-- A dark ring in a light one, to be seen on anything, and a dot where it points.
	for i, size in { 18, 14, 4 } do
		local ring = Instance.new("Frame")
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromOffset(size, size)
		ring.BackgroundColor3 = Color3.new(1, 1, 1)
		ring.BackgroundTransparency = if i == 3 then 0 else 1
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = ring
		if i < 3 then
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = 2
			stroke.Color = if i == 1 then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
			stroke.Parent = ring
		end
		ring.Parent = pointer
	end
	return setmetatable({
		input = input,
		gui = gui,
		pointer = pointer,
		shown = false,
		down = {},
		left = { x = 0, y = 0 },
		right = { x = 0, y = 0 },
		steers = {},
		wheel = nil :: string?,
		wait = 0,
		restX = 0,
		restY = 0,
		goal = nil :: any,
		moving = false,
		told = false,
		tell = tell,
	}, Gamepad)
end

local function inMenus(): boolean
	return Vars.state == nil or Vars.state:isMenu() or (Core.scene ~= nil and Core.scene:hasDialog())
end

local function watches(): boolean
	return Watching.now() ~= nil and not inMenus()
end

local function place(self: Gamepad)
	self.pointer.Position = UDim2.fromOffset(self.input.x, Core.graphics:getHeight() - self.input.y)
end

-- The player has the gamepad in their hands: its pointer is there, from where the mouse was, or the middle of the screen.
local function take(self: Gamepad)
	if self.shown then
		return
	end
	self.shown = true
	self.gui.Enabled = true
	UserInputService.MouseIconEnabled = false
	local input = self.input
	if not UserInputService.MouseEnabled and input.x == 0 and input.y == 0 then
		local x, y = Core.graphics:getWidth() // 2, Core.graphics:getHeight() // 2
		input:push(function()
			input:mouseAt(x, y)
		end)
	end
end

function Gamepad.rest(self: Gamepad)
	if self.shown then
		self.shown, self.goal, self.moving = false, nil, false
		self.gui.Enabled = false
		UserInputService.MouseIconEnabled = true
	end
end

-- The block that the menu has next that way, or the kind of blocks. With none in hand it is the one that was in hand last.
local function choose(self: Gamepad, way: Way)
	local input = self.input
	input:press(function()
		local hud = if Vars.ui ~= nil then Vars.ui.hudfrag else nil
		if way.x ~= 0 and hud ~= nil and hud:shown() then
			local control = Vars.control.input
			if control.block == nil and not control.commandMode then
				control.block = hud.blockfrag:getSelectedBlock(hud.blockfrag.currentCategory)
				return
			end
		end
		input:keyBegan(way.key)
		input:keyEnded(way.key)
	end)
end

local function turn(self: Gamepad, name: string)
	local input, way = self.input, WAYS[name]
	if way == nil then
		local by = WHEEL[name]
		input:press(function()
			input.inputMultiplexer:scrolled(0, by)
		end)
	elseif inMenus() then
		local goal = self.goal
		local x, y = input.x, input.y
		if goal ~= nil and goal.button ~= nil and Buttons.isThere(goal.button) then
			x, y = goal.x, goal.y
		end
		local button = Buttons.beside(x, y, way.x, way.y)
		if button ~= nil then
			self.goal = { button = button, x = x, y = y, been = 0 }
		end
	else
		choose(self, way)
	end
end

-- Moves the pointer by a part of what is left to where it is to be. There it stays for a moment, as what it is on may still move.
local function go(self: Gamepad, part: number, seconds: number)
	local goal, input, graphics = self.goal, self.input, Core.graphics
	if goal == nil then
		return
	end
	if goal.button ~= nil then
		if not Buttons.isThere(goal.button) then
			self.goal = nil
			return
		end
		Buttons.bring(goal.button, part)
		goal.x, goal.y = Buttons.middle(goal.button)
	end
	local toX = math.clamp(math.round(goal.x), 0, graphics:getWidth() - 1)
	local toY = math.clamp(math.round(goal.y), 0, graphics:getHeight() - 1)
	local dx, dy = toX - input.x, toY - input.y
	if math.abs(dx) + math.abs(dy) > 2 then
		toX, toY = math.round(input.x + dx * part), math.round(input.y + dy * part)
		goal.been = 0
	else
		goal.been += seconds
		if goal.been > 0.3 or goal.button == nil then
			self.goal = nil
		end
	end
	input:push(function()
		input:mouseAt(toX, toY)
	end)
end

-- Whether the pointer may be drawn to what it is near: not while a button of the mouse's is down.
local function loose(self: Gamepad): boolean
	for _, one in self.down do
		if one.mouse ~= nil then
			return false
		end
	end
	return true
end

-- The button that the pointer is drawn to. In the world only one that it is on, or else it would be drawn away from there.
local function drawnTo(self: Gamepad): any?
	if Core.scene == nil then
		return nil
	end
	return Buttons.near(self.input.x, self.input.y, if inMenus() then Gamepad.NEAR else 0)
end

-- The stick was let go: the pointer settles in the button it is at, or in the middle of a tile that can be built on or mined.
local function settle(self: Gamepad)
	local input = self.input
	if Core.scene == nil then
		return
	end
	local button = if loose(self) then drawnTo(self) else nil
	if button ~= nil then
		local x, y = Buttons.inside(button, input.x, input.y)
		self.goal = { button = nil, x = x, y = y, been = 0 }
	elseif not inMenus() and not Core.scene:hasMouse(input.x, input.y) then
		local control = Vars.control.input
		local x, y = control:tileX(input.x), control:tileY(input.y)
		local tile = Vars.world:tile(x, y)
		if tile ~= nil and (control:isPlacing() or control:canMine(tile)) then
			local offset = if control:isPlacing() then control.block.offset else 0
			local middle = Core.camera:project(x * Vars.tilesize + offset, y * Vars.tilesize + offset)
			self.goal = { button = nil, x = middle.x, y = middle.y, been = 0 }
		end
	end
end

function Gamepad.began(self: Gamepad, name: string)
	local watching, forMenu = watches(), KEYS[name] == "Escape"
	if self.down[name] ~= nil or (watching and not forMenu) then
		return
	end
	if not watching then
		take(self)
	end
	local input = self.input
	local way = WAYS[name]
	-- With Y, and on the map, the D-pad has its other keys.
	local other = way ~= nil
		and not inMenus()
		and (self.down.ButtonY ~= nil or (Vars.ui ~= nil and Vars.ui.minimapfrag:shown()))
	if WHEEL[name] ~= nil or (way ~= nil and not other) then
		self.wheel, self.wait = name, Gamepad.FIRST
		turn(self, name)
		return
	end
	local key: string?, mouse: string? = if other then way.other else KEYS[name], MOUSE[name]
	if name == "ButtonB" and inMenus() then
		key, mouse = "Escape", nil
	end
	if key == nil and mouse == nil then
		return
	end
	if mouse ~= nil then
		-- Whoever presses before the pointer is there means where it goes.
		go(self, 1, 0)
	end
	self.down[name] = { key = key, mouse = mouse }
	input:press(function()
		if key ~= nil then
			input:keyBegan(key)
		else
			input:buttonBegan(mouse, input.x, input.y)
		end
	end)
end

function Gamepad.ended(self: Gamepad, name: string)
	if self.wheel == name then
		self.wheel = nil
	end
	local was = self.down[name]
	if was == nil then
		return
	end
	self.down[name] = nil
	-- Another button may be the same to the game.
	for _, other in self.down do
		if other.key == was.key and other.mouse == was.mouse then
			return
		end
	end
	local input = self.input
	input:press(function()
		if was.key ~= nil then
			input:keyEnded(was.key)
		else
			input:buttonEnded(was.mouse)
		end
	end)
end

-- y is up, as Roblox has it.
function Gamepad.stick(self: Gamepad, name: string, x: number, y: number)
	local stick = if name == "Thumbstick1" then self.left else self.right
	stick.x, stick.y = x, y
	if x * x + y * y > Gamepad.DEAD ^ 2 and not watches() then
		take(self)
	end
end

-- Which way a stick leans, and how far beyond what doesn't count, from 0 to 1.
local function lean(stick: Stick): (number, number, number)
	local far = math.sqrt(stick.x * stick.x + stick.y * stick.y)
	if far <= Gamepad.DEAD then
		return 0, 0, 0
	end
	return stick.x / far, stick.y / far, math.min(1, (far - Gamepad.DEAD) / (1 - Gamepad.DEAD))
end

local function steer(self: Gamepad, key: string, on: boolean)
	if (self.steers[key] == true) == on then
		return
	end
	self.steers[key] = on
	local input = self.input
	input:press(function()
		if on then
			input:keyBegan(key)
		else
			input:keyEnded(key)
		end
	end)
end

function Gamepad.update(self: Gamepad, seconds: number)
	local watching = watches()
	if watching then
		self:rest()
	end
	if not self.told and self.shown and Vars.clientLoaded and Watching.now() == nil then
		self.told = true
		self.tell()
	end
	local menus = inMenus()
	local x, y = 0, 0
	if not menus and not watching then
		x, y = lean(self.left)
	end
	steer(self, "D", x > Gamepad.ASIDE)
	steer(self, "A", x < -Gamepad.ASIDE)
	steer(self, "W", y > Gamepad.ASIDE)
	steer(self, "S", y < -Gamepad.ASIDE)

	local input, graphics = self.input, Core.graphics
	local toX, toY, far = 0, 0, 0
	if not watching then
		toX, toY, far = lean(self.right)
		if menus then
			local alongX, alongY, much = lean(self.left)
			if much > 0 and Vars.ui ~= nil and Vars.ui.research ~= nil and Vars.ui.research:isShown() then
				-- The tree goes the other way, as when the view moves.
				local by = much * Gamepad.TREE * graphics:getHeight() * seconds
				Buttons.move(Vars.ui.research.view, -alongX * by, -alongY * by)
				self.goal = nil
			elseif far == 0 then
				toX, toY, far = alongX, alongY, much
			end
		end
	end
	if far > 0 then
		self.goal, self.moving = nil, true
		local by = far * far * Gamepad.SPEED * graphics:getHeight() * seconds
		self.restX += toX * by
		self.restY += toY * by
		local button = if far < 1 and loose(self) then drawnTo(self) else nil
		if button ~= nil then
			local intoX, intoY = Buttons.inside(button, input.x, input.y)
			intoX -= input.x
			intoY -= input.y
			-- Not back to what it is leaving.
			if intoX * toX + intoY * toY > 0 then
				local part = math.min(1, Gamepad.PULL * seconds)
				self.restX += intoX * part
				self.restY += intoY * part
			end
		end
		-- Whole pixels, as a mouse's.
		local dx, dy = math.round(self.restX), math.round(self.restY)
		self.restX -= dx
		self.restY -= dy
		input:push(function()
			input:mouseAt(
				math.clamp(input.x + dx, 0, graphics:getWidth() - 1),
				math.clamp(input.y + dy, 0, graphics:getHeight() - 1)
			)
		end)
	end
	if far == 0 and not watching then
		if self.moving then
			self.moving = false
			settle(self)
		end
		go(self, math.min(1, Gamepad.GLIDE * seconds), seconds)
	end
	if self.wheel ~= nil then
		self.wait -= seconds
		if self.wait <= 0 then
			self.wait += Gamepad.AGAIN
			turn(self, self.wheel)
		end
	end
	if self.shown then
		input:push(function()
			place(self)
		end)
	end
end

-- HostInput lets go of the keys and the buttons that these were.
function Gamepad.release(self: Gamepad)
	table.clear(self.down)
	table.clear(self.steers)
	self.wheel, self.goal, self.moving = nil, nil, false
	self.left.x, self.left.y, self.right.x, self.right.y = 0, 0, 0, 0
end

return Gamepad

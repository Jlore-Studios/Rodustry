--!strict
-- Rodustry: original file (GPL-3.0).
-- Core.input on Roblox: the keyboard, the mouse and touches, as upstream's desktop and Android backends tell of them
-- (SdlInput, AndroidInput). Roblox's events wait in a queue until the frame begins, so that nothing changes within one.
--
--   input:process()      as a frame begins: tells the game what happened
--   input:postUpdate()   as it ends
--
-- What Roblox's own interface took (a click on its menu, say) the game doesn't hear of. Positions are in pixels from the
-- bottom left of the window, as the game's screen is.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Gamepad = require("./Gamepad")
local Keys = require("./Keys")
local Notices = require("../Notices")
local Typing = require("./Typing")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local Core = require(arc:WaitForChild("Core")) :: any
local Input = require(arc:WaitForChild("Input")) :: any
local KeyCode = require(arc:WaitForChild("input"):WaitForChild("KeyCode")) :: any
local Time = require(arc:WaitForChild("util"):WaitForChild("Time")) :: any

local HostInput = setmetatable({}, Input)
HostInput.__index = HostInput

export type HostInput = any

local BUTTONS: { [string]: string } = {
	MouseButton1 = "mouseLeft",
	MouseButton2 = "mouseRight",
	MouseButton3 = "mouseMiddle",
}
-- The most fingers a scene follows.
local POINTERS = 20
-- What upstream's desktop types for keys that write no letter.
local TYPED: { [string]: number } = { tab = 9, enter = 13, del = 127 }

-- parent: the player's PlayerGui.
function HostInput.new(parent: Instance): HostInput
	local self: any = setmetatable({}, HostInput)
	Input.construct(self)
	self.queue = {} :: { () -> () }
	-- The host's: what the player sees now, or nil if that is where the game's camera is, and what runs an event with what they
	-- saw as it came (Stage). By the event's number in the queue.
	self.sees = nil :: (() -> any)?
	self.through = nil :: ((seen: any, event: () -> ()) -> ())?
	self.seen = {} :: { [number]: any }
	-- The host's: something was pressed or let go, and is to be heard soon (Pace).
	self.hurry = nil :: (() -> ())?
	-- Whether a finger or a button of the mouse went down or up in this frame.
	self.pointed = false
	self.x, self.y = 0, 0
	self.dx, self.dy = 0, 0
	-- The mouse's buttons that are down, and the keys, by Roblox's name: what the game was told each is.
	self.buttons = {} :: { [string]: any }
	self.buttonCount = 0
	self.keys = {} :: { [string]: any }
	-- The fingers, by their InputObject and by pointer from 0.
	self.fingers = {} :: { [any]: any }
	self.pointers = {} :: { [number]: any }
	self.touched = false
	-- The gamepad, once the player has used one, and where its pointer is to be.
	self.pad = nil :: any
	self.parent = parent
	-- Asks for a text, where fields can't be typed into (TextPrompt).
	self.prompt = nil :: any
	-- Whether text that the game itself copied is what Ctrl+V means, rather than what the box pastes.
	self.pasteOwn = nil :: (() -> boolean)?
	self.dropPaste = false
	self.connections = {}
	self.typing = Typing.new(parent, function(character: number)
		self:push(function()
			if self.dropPaste then
				return
			end
			self.inputMultiplexer:keyTyped(character)
		end)
	end)
	return self
end

function HostInput.push(self: HostInput, event: () -> ())
	table.insert(self.queue, event)
	if self.sees ~= nil then
		self.seen[#self.queue] = self.sees()
	end
end

-- The same for what the player means to do something with: a key, a button, a finger or the wheel, and not a mouse that moves.
function HostInput.press(self: HostInput, event: () -> ())
	self:push(event)
	if self.hurry ~= nil then
		self.hurry()
	end
end

-- Whether a button of the mouse or a finger is down.
function HostInput.held(self: HostInput): boolean
	return next(self.buttons) ~= nil or next(self.fingers) ~= nil
end

-- Starts to listen.
function HostInput.connect(self: HostInput)
	local connections = self.connections
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			self:began(input, processed)
		end)
	)
	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
			self:moved(input, processed)
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			self:ended(input)
		end)
	)
	-- Keys let go of in another window are never heard of, nor may be a finger that a call or Roblox's menu took away. One
	-- that stayed would keep on shooting, and the next finger would be the second, which only pinches.
	for _, signal in { UserInputService.WindowFocusReleased, GuiService.MenuOpened } :: { RBXScriptSignal } do
		table.insert(
			connections,
			signal:Connect(function()
				self:release()
			end)
		)
	end
	-- What is held as a window over the game takes the gamepad would never be let go of either.
	table.insert(
		connections,
		GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
			if GuiService.SelectedObject ~= nil then
				self:release()
			end
		end)
	)
end

function HostInput.disconnect(self: HostInput)
	for _, connection in self.connections do
		connection:Disconnect()
	end
	table.clear(self.connections)
end

-- A position from the top of the window as the game counts it.
local function place(x: number, y: number): (number, number)
	return math.floor(x), Core.graphics:getHeight() - math.floor(y)
end

local function mouse(): (number, number)
	local at = UserInputService:GetMouseLocation()
	return place(at.X, at.Y)
end

-- A finger's. Roblox tells it from the corner of the part that nothing covers: below its top bar, and beside a notch.
local function touch(input: InputObject): (number, number)
	local insets = Core.graphics:getSafeInsets()
	return place(input.Position.X + insets[1], input.Position.Y + insets[3])
end

-- Whether a text field takes the keys, and they are typed in it.
local function writing(self: HostInput): boolean
	local scene = Core.scene
	return scene ~= nil and scene:hasField() and (not Core.app:isMobile() or self:useKeyboard())
end

-- The gamepad, if what happened is of one. A game for fingers has no pointer, and Roblox's menu has it for itself. So has a
-- window that a game built on this one puts over it: the game's own buttons are never what Roblox has selected.
local function gamepad(self: HostInput, kind: string): any
	if
		string.sub(kind, 1, 7) ~= "Gamepad"
		or Core.app:isMobile()
		or GuiService.MenuIsOpen
		or GuiService.SelectedObject ~= nil
	then
		return nil
	end
	if self.pad == nil then
		self.pad = Gamepad.new(self, self.parent, Notices.gamepad)
	end
	return self.pad
end

function HostInput.began(self: HostInput, input: InputObject, processed: boolean)
	local kind, name = input.UserInputType.Name, input.KeyCode.Name
	if kind ~= "Keyboard" and self:isShowingTextInput() then
		-- Nothing beside Android's dialog can be touched either.
		return
	end
	if kind == "Keyboard" then
		-- While the box has the focus, every key is its own.
		local open = self.typing:isOpen()
		if processed and not open then
			return
		end
		-- What is pressed while Roblox's menu is open is for that, and so is the Escape that opens and closes it, whether Roblox
		-- says so or not. In a text field Escape is the game's: there Roblox only takes the focus away with it.
		if GuiService.MenuIsOpen or (name == "Escape" and not open) then
			return
		end
		self:press(function()
			self:keyBegan(name)
		end)
	elseif BUTTONS[kind] ~= nil then
		if processed then
			return
		end
		local x, y = mouse()
		self:press(function()
			self:buttonBegan(kind, x, y)
		end)
	elseif kind == "Touch" then
		if processed then
			return
		end
		local x, y = touch(input)
		self:press(function()
			self:fingerBegan(input, x, y)
		end)
	else
		local pad = gamepad(self, kind)
		if pad ~= nil then
			pad:began(name)
		end
	end
end

function HostInput.moved(self: HostInput, input: InputObject, processed: boolean)
	local kind = input.UserInputType.Name
	if kind == "MouseMovement" then
		if self.pad ~= nil then
			self.pad:rest()
		end
		local x, y = mouse()
		self:push(function()
			self:mouseAt(x, y)
		end)
	elseif kind == "MouseWheel" then
		if processed then
			return
		end
		local turn = input.Position.Z
		self:press(function()
			self.inputMultiplexer:scrolled(0, -turn)
		end)
	elseif kind == "Touch" then
		local x, y = touch(input)
		self:push(function()
			self:fingerMoved(input, x, y)
		end)
	elseif input.KeyCode.Name == "Thumbstick1" or input.KeyCode.Name == "Thumbstick2" then
		local pad = gamepad(self, kind)
		if pad ~= nil then
			pad:stick(input.KeyCode.Name, input.Position.X, input.Position.Y)
		end
	end
end

function HostInput.ended(self: HostInput, input: InputObject)
	local kind, name = input.UserInputType.Name, input.KeyCode.Name
	if kind == "Keyboard" then
		self:press(function()
			self:keyEnded(name)
		end)
	elseif BUTTONS[kind] ~= nil then
		local x, y = mouse()
		self:press(function()
			if self.buttons[kind] ~= nil then
				self:mouseAt(x, y)
				self:buttonEnded(kind)
			end
		end)
	elseif kind == "Touch" then
		local x, y = touch(input)
		self:press(function()
			self:fingerEnded(input, x, y)
		end)
	elseif self.pad ~= nil then
		self.pad:ended(name)
	end
end

-- Lets go of everything.
function HostInput.release(self: HostInput)
	if self.pad ~= nil then
		self.pad:release()
	end
	self:push(function()
		local names = {}
		for name in self.keys do
			table.insert(names, name)
		end
		table.sort(names)
		for _, name in names do
			self:keyEnded(name)
		end
		for _, kind in { "MouseButton1", "MouseButton2", "MouseButton3" } do
			self:buttonEnded(kind)
		end
		local fingers = {}
		for input, finger in self.fingers do
			table.insert(fingers, { input = input, finger = finger })
		end
		table.sort(fingers, function(a, b): boolean
			return a.finger.pointer < b.finger.pointer
		end)
		for _, one in fingers do
			self:fingerEnded(one.input, one.finger.x, one.finger.y)
		end
	end)
end

function HostInput.keyBegan(self: HostInput, name: string)
	if self.keys[name] ~= nil then
		return
	end
	local typing = writing(self)
	local code = KeyCode[Keys[name] or "unknown"]
	if (code == KeyCode.backspace or code == KeyCode.backtick) and not typing then
		-- Escape is Roblox's own.
		code = KeyCode.escape
	end
	self.keys[name] = code
	if typing and code == KeyCode.v and self:ctrl() then
		-- The box pastes what the system's clipboard has, which a game can't read. What the game copied last is newer.
		local own = self.pasteOwn ~= nil and self.pasteOwn()
		self.dropPaste = own
		if not own then
			return
		end
	end
	self.inputMultiplexer:keyDown(code)
	local character = TYPED[code.name]
	if character ~= nil then
		self.inputMultiplexer:keyTyped(character)
	end
end

function HostInput.keyEnded(self: HostInput, name: string)
	local code = self.keys[name]
	if code == nil then
		return
	end
	self.keys[name] = nil
	if code == KeyCode.v then
		self.dropPaste = false
	end
	self.inputMultiplexer:keyUp(code)
end

function HostInput.mouseAt(self: HostInput, x: number, y: number)
	if x == self.x and y == self.y then
		return
	end
	self.dx += x - self.x
	self.dy += y - self.y
	self.x, self.y = x, y
	if self.buttonCount > 0 then
		self.inputMultiplexer:touchDragged(x, y, 0)
	else
		self.inputMultiplexer:mouseMoved(x, y)
	end
end

function HostInput.buttonBegan(self: HostInput, kind: string, x: number, y: number)
	self.pointed = true
	self:mouseAt(x, y)
	if self.buttons[kind] == nil then
		local button = KeyCode[BUTTONS[kind]]
		self.buttons[kind] = button
		self.buttonCount += 1
		self.inputMultiplexer:touchDown(x, y, 0, button)
	end
end

function HostInput.buttonEnded(self: HostInput, kind: string)
	local button = self.buttons[kind]
	if button == nil then
		return
	end
	self.pointed = true
	self.buttons[kind] = nil
	self.buttonCount -= 1
	self.inputMultiplexer:touchUp(self.x, self.y, 0, button)
end

function HostInput.fingerBegan(self: HostInput, input: any, x: number, y: number)
	local pointer = 0
	while self.pointers[pointer] ~= nil do
		pointer += 1
	end
	if pointer >= POINTERS then
		return
	end
	local finger = { pointer = pointer, x = x, y = y, dx = 0, dy = 0 }
	self.pointed = true
	self.pointers[pointer] = finger
	self.fingers[input] = finger
	if pointer == 0 then
		self.x, self.y = x, y
	end
	self.touched = true
	self.inputMultiplexer:touchDown(x, y, pointer, KeyCode.mouseLeft)
	-- Only a move tells the scene where the mouse is, and with it what the finger is over. A finger on Android's glass
	-- always moves, if by nothing. Roblox says nothing of one that keeps still, which would stay over the last button.
	self.inputMultiplexer:touchDragged(x, y, pointer)
end

function HostInput.fingerMoved(self: HostInput, input: any, x: number, y: number)
	local finger = self.fingers[input]
	if finger == nil or (x == finger.x and y == finger.y) then
		return
	end
	local dx, dy = x - finger.x, y - finger.y
	finger.x, finger.y = x, y
	finger.dx += dx
	finger.dy += dy
	if finger.pointer == 0 then
		self.x, self.y = x, y
		self.dx += dx
		self.dy += dy
	end
	self.inputMultiplexer:touchDragged(x, y, finger.pointer)
end

function HostInput.fingerEnded(self: HostInput, input: any, x: number, y: number)
	self:fingerMoved(input, x, y)
	local finger = self.fingers[input]
	if finger == nil then
		return
	end
	self.pointed = true
	self.fingers[input] = nil
	self.pointers[finger.pointer] = nil
	self.inputMultiplexer:touchUp(x, y, finger.pointer, KeyCode.mouseLeft)
end

-- Tells the game what happened since the last frame.
function HostInput.process(self: HostInput)
	if self.pad ~= nil then
		self.pad:update(Core.graphics:getDeltaTime())
	end
	local queue, seen = self.queue, self.seen
	self.queue, self.seen = {}, {}
	self.pointed = false
	for i, event in queue do
		if seen[i] ~= nil and self.through ~= nil then
			self.through(seen[i], event)
		else
			event()
		end
	end
	-- Roblox's menu has the keyboard for itself. The field has it again after.
	self.typing:setOpen(writing(self) and not GuiService.MenuIsOpen)
end

-- Called after a frame's update.
function HostInput.postUpdate(self: HostInput)
	self.keyboard:postUpdate()
	self.dx, self.dy = 0, 0
	for _, finger in self.pointers do
		finger.dx, finger.dy = 0, 0
	end
	self.touched = false
end

-- The mouse, or the first finger, is where it last was. Another finger is at 0 when it's gone.
function HostInput.mouseX(self: HostInput, pointer: number?): number
	if pointer == nil or pointer == 0 then
		return self.x
	end
	local finger = self.pointers[pointer]
	return if finger ~= nil then finger.x else 0
end

function HostInput.mouseY(self: HostInput, pointer: number?): number
	if pointer == nil or pointer == 0 then
		return self.y
	end
	local finger = self.pointers[pointer]
	return if finger ~= nil then finger.y else 0
end

function HostInput.deltaX(self: HostInput, pointer: number?): number
	if pointer == nil or pointer == 0 then
		return self.dx
	end
	local finger = self.pointers[pointer]
	return if finger ~= nil then finger.dx else 0
end

function HostInput.deltaY(self: HostInput, pointer: number?): number
	if pointer == nil or pointer == 0 then
		return self.dy
	end
	local finger = self.pointers[pointer]
	return if finger ~= nil then finger.dy else 0
end

-- With a pointer, as Android's: a finger. Without one, any finger or either button of the mouse.
function HostInput.isTouched(self: HostInput, pointer: number?): boolean
	if pointer ~= nil then
		return self.pointers[pointer] ~= nil
	end
	return next(self.pointers) ~= nil or self:keyDown(KeyCode.mouseLeft) or self:keyDown(KeyCode.mouseRight)
end

function HostInput.justTouched(self: HostInput): boolean
	return self.touched or self:keyTap(KeyCode.mouseLeft) or self:keyTap(KeyCode.mouseRight)
end

function HostInput.getCurrentEventTime(_self: HostInput): number
	return Time.nanos()
end

function HostInput.isShowingTextInput(self: HostInput): boolean
	return self.prompt ~= nil and self.prompt:isOpen()
end

function HostInput.getTextInput(self: HostInput, input: any)
	if self.prompt ~= nil then
		self.prompt:ask(input)
	end
end

return HostInput

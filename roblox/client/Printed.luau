--!strict
-- Rodustry: original file (GPL-3.0).
-- What this player may see of the texts that processors print, on message blocks and displays. Each player's machine runs
-- the processors itself, and only the server can ask Roblox's text filter, so a printed text shows once the server has
-- returned it.
--
--   local printed = Printed.new(os.clock, task.spawn)
--   printed:get(text)     what to draw now: "" until the answer comes. Ask each frame.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Printed = {}
Printed.__index = Printed

-- How many texts are kept. A processor that counts prints a new one each time.
Printed.MOST = 300
-- Seconds until a text that got no answer is asked for again.
Printed.AGAIN = 5

export type Printed = typeof(setmetatable(
	{} :: {
		clock: () -> number,
		spawn: (run: () -> ()) -> (),
		-- What came back for each text, or when it was asked for.
		texts: { [string]: string | number },
		count: number,
		-- What is asked for now: one at a time.
		asking: boolean,
	},
	Printed
))

-- spawn runs a function that yields.
function Printed.new(clock: () -> number, spawn: (run: () -> ()) -> ()): Printed
	return setmetatable({ clock = clock, spawn = spawn, texts = {}, count = 0, asking = false }, Printed)
end

function Printed.get(self: Printed, text: string): string
	-- Numbers alone say nothing, and are what changes most.
	if string.find(text, "[^%s%d%.%-:/%%]") == nil and #string.gsub(text, "%D", "") < 7 then
		return text
	end
	local shown = self.texts[text]
	if type(shown) == "string" then
		return shown
	end
	local now = self.clock()
	if self.asking or (shown ~= nil and now - shown < Printed.AGAIN) then
		return ""
	end
	if shown == nil then
		if self.count >= Printed.MOST then
			self.texts, self.count = {}, 0
		end
		self.count += 1
	end
	self.texts[text] = now
	self.asking = true
	self.spawn(function()
		local ok, answer = pcall(function(): any
			local remote = ReplicatedStorage:WaitForChild("RodustryPrinted") :: RemoteFunction
			return remote:InvokeServer(text)
		end)
		self.asking = false
		if ok and type(answer) == "string" then
			self.texts[text] = answer
		end
	end)
	-- The answer may be here already.
	local answer = self.texts[text]
	return if type(answer) == "string" then answer else ""
end

return Printed

--!strict
-- Rodustry: original file (GPL-3.0).
-- BlockModule (src/core/world/modules/BlockModule.luau): write is abstract, and the one read routes as
-- upstream's pair does: read(read) is read(read, false), and read(read, legacy) is read(read). Luau has one read
-- slot, so each test calls the base explicitly, as Java's base method runs it: a subclass that overrides one form
-- handles both arities through its own function (ItemModule reads a nil legacy as false; PowerModule ignores it).

local assert = require("../../../assert")
local BlockModule = require("../../../../src/core/world/modules/BlockModule")

-- A subclass overriding read(read, legacy), as ItemModule does, recording each call.
local function twoArgSub(): (any, { { read: any, legacy: any } })
	local class = setmetatable({}, BlockModule)
	class.__index = class
	local calls = {}
	function class.read(_self: any, read: any, legacy: boolean?)
		table.insert(calls, { read = read, legacy = legacy })
	end
	return setmetatable({}, class), calls
end

-- A subclass overriding read(read), as PowerModule does, recording each call.
local function oneArgSub(): (any, { { read: any } })
	local class = setmetatable({}, BlockModule)
	class.__index = class
	local calls = {}
	function class.read(_self: any, read: any)
		table.insert(calls, { read = read })
	end
	return setmetatable({}, class), calls
end

return {
	["write is abstract, a subclass's replacing it"] = function()
		local class = setmetatable({}, BlockModule)
		class.__index = class
		local sub = setmetatable({}, class)
		assert.errors(function()
			sub:write("W")
		end, "BlockModule.write is abstract")
		local written = {}
		function sub.write(_self: any, write: any)
			table.insert(written, write)
		end
		sub:write("W")
		assert.equal(written, { "W" })
	end,

	["read(read) is read(read, false)"] = function()
		local sub, calls = twoArgSub()
		BlockModule.read(sub, "R")
		assert.equal(#calls, 1)
		assert.equal(calls[1].read, "R")
		assert.equal(calls[1].legacy, false)
	end,

	["read(read, legacy) is read(read)"] = function()
		local sub, calls = oneArgSub()
		BlockModule.read(sub, "R", true)
		assert.equal(calls, { { read = "R" } }, "the legacy flag is dropped")
		BlockModule.read(sub, "R", false)
		assert.equal(#calls, 2)
		assert.equal(calls[2], { read = "R" })
	end,

	["without an override it recurses, as Java's does"] = function()
		local class = setmetatable({}, BlockModule)
		class.__index = class
		local sub = setmetatable({}, class)
		assert.errors(function()
			BlockModule.read(sub, "R")
		end, "overflow")
		assert.errors(function()
			BlockModule.read(sub, "R", true)
		end, "overflow")
	end,
}

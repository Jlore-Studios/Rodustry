--!strict
-- Rodustry: original file (GPL-3.0).
-- ValidateException is a RuntimeException with the player who sent what is invalid.
local assert = require("../../assert")
local Obj = require("../../../src/core/java/Obj")
local Throwable = require("../../../src/core/java/Throwable")
local ValidateException = require("../../../src/core/net/ValidateException")

local tests: { [string]: () -> () } = {}

tests["it is thrown and caught with its player and message"] = function()
	local player = { name = "Ann" }
	local ok, thrown: any = pcall(function()
		error(ValidateException.new(player, "too far"), 0)
	end)
	assert.truthy(not ok)
	assert.truthy(Obj.instanceOf(thrown, ValidateException) and Obj.instanceOf(thrown, Throwable))
	assert.truthy(thrown.player == player)
	assert.equal(thrown:getMessage(), "too far")
	assert.equal(tostring(thrown), "mindustry.net.ValidateException: too far")
	assert.truthy(not Throwable.isIOException(thrown))
end

tests["any other exception isn't one"] = function()
	assert.truthy(not Obj.instanceOf(Throwable.new("java.lang.RuntimeException", "too far"), ValidateException))
end

return tests

--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.CommandHandler against Java's (data/upstream/vectors/commandhandler.json): each parameter syntax, and every
-- message to a command with each, under three prefixes. Then what the vectors don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local CommandHandler = require("../../../../src/core/arc/util/CommandHandler")

local vectors = json.decode(fs.readFile("data/upstream/vectors/commandhandler.json"))

local function nothing() end

return {
	["a command's parameters are read as Java reads them"] = function()
		for _, case in vectors.commands do
			local ok, result = pcall(function()
				return CommandHandler.new("/"):register("x", case.params, "d", nothing)
			end)
			if case.error then
				assert.equal(ok, false, case.params)
				assert.equal(result, `IllegalArgumentException: {case.message}`)
			else
				assert.truthy(ok, case.params)
				local params = {}
				for i, param in result.params do
					params[i] = { param.name, param.optional, param.variadic }
				end
				assert.equal(params, case.out, case.params)
				assert.equal(result.paramText, case.params)
			end
		end
	end,

	["messages run commands as Java's do"] = function()
		local failures = {}
		for _, run in vectors.runs do
			local handler = CommandHandler.new(run.prefix)
			local ran = {}
			handler:register("x", run.params, "d", function(args, extra)
				table.insert(ran, { args, extra } :: { any })
			end)
			local response = handler:handleMessage(run.message, "extra")
			local got = { response.type.name, response.command ~= nil, response.runCommand } :: { any }
			local same = pcall(function()
				assert.equal(got, run.out)
				assert.equal(ran, run.ran)
			end)
			if not same then
				table.insert(failures, `"{run.message}" to {run.prefix}x {run.params}`)
			end
		end
		assert.none(failures, "messages")
	end,

	["commands are listed in order, and one replaces another of its name"] = function()
		local handler = CommandHandler.new("/")
		handler:register("a", "first", nothing)
		handler:register("b", "second", nothing)
		local c = handler:register("a", "<x>", "third", nothing)
		local list = handler:getCommandList()
		assert.equal(list.size, 2)
		assert.equal(list:get(0).description, "second")
		assert.truthy(list:get(1) == c)

		handler:removeCommand("nothing")
		handler:removeCommand("b")
		assert.equal(list.size, 1)
		assert.equal(handler:handleMessage("/b").type.name, "unknownCommand")
	end,

	["the prefix can change, and nil is no command"] = function()
		local handler = CommandHandler.new("/")
		local count = 0
		handler:register("a", "", function()
			count += 1
		end)
		handler:setPrefix("!")
		assert.equal(handler:getPrefix(), "!")
		assert.equal(handler:handleMessage("/a").type.name, "noCommand")
		assert.equal(handler:handleMessage("!a").type.name, "valid")
		assert.equal(handler:handleMessage(nil).type.name, "noCommand")
		assert.equal(count, 1)
	end,
}

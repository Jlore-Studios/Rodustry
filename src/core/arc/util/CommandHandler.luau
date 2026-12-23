--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/CommandHandler.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a command's arguments are a Luau array.

-- Parses command syntax.
--
-- The translation: register(text, description, runner) and register(text, params, description, runner) are told apart by
-- how many arguments there are. A runner, Java's CommandRunner or Cons<String[]>, is a function of the arguments, a Luau
-- array of strings, and handleMessage's second parameter. The nested classes are CommandHandler.Command, CommandParam,
-- CommandResponse and the enum ResponseType. A command's params are a Luau array.
local JavaEnum = require("../../java/JavaEnum")
local ObjectMap = require("../struct/ObjectMap")
local Seq = require("../struct/Seq")

local CommandHandler = {}
CommandHandler.__index = CommandHandler

export type CommandRunner = (args: { string }, parameter: any) -> ()
export type CommandParam = { name: string, optional: boolean, variadic: boolean }
export type Command = {
	text: string,
	paramText: string,
	description: string,
	params: { CommandParam },
	runner: CommandRunner,
}
export type CommandResponse = { type: JavaEnum.Value, command: Command?, runCommand: string? }
export type CommandHandler = typeof(setmetatable(
	{} :: { prefix: string, commands: ObjectMap.ObjectMap, orderedCommands: Seq.Seq },
	CommandHandler
))

local ResponseType = table.freeze({
	noCommand = JavaEnum.value("noCommand", 0),
	unknownCommand = JavaEnum.value("unknownCommand", 1),
	fewArguments = JavaEnum.value("fewArguments", 2),
	manyArguments = JavaEnum.value("manyArguments", 3),
	valid = JavaEnum.value("valid", 4),
})
CommandHandler.ResponseType = ResponseType

local Command = {}
CommandHandler.Command = Command

local CommandParam = {}
CommandHandler.CommandParam = CommandParam

local CommandResponse = {}
CommandHandler.CommandResponse = CommandResponse

function CommandParam.new(name: string, optional: boolean, variadic: boolean): CommandParam
	return { name = name, optional = optional, variadic = variadic }
end

function CommandResponse.new(type_: JavaEnum.Value, command: Command?, runCommand: string?): CommandResponse
	return { type = type_, command = command, runCommand = runCommand }
end

-- Java's text.split(" "), which drops empty strings at the end.
local function split(text: string): { string }
	local parts = string.split(text, " ")
	while #parts > 0 and parts[#parts] == "" do
		parts[#parts] = nil
	end
	return parts
end

function Command.new(text: string, paramText: string, description: string, runner: CommandRunner): Command
	local params: { CommandParam } = {}
	if paramText ~= "" then
		local psplit = split(paramText)
		local hadOptional = false

		for i, param in psplit do
			-- Java counts chars, not bytes: a short one with more bytes than chars is malformed below just the same
			if #param <= 2 then
				error(`IllegalArgumentException: Malformed param '{param}'`, 0)
			end

			local l, r = string.sub(param, 1, 1), string.sub(param, -1)
			local optional
			local variadic = false

			if l == "<" and r == ">" then
				if hadOptional then
					error("IllegalArgumentException: Can't have non-optional param after optional param!", 0)
				end
				optional = false
			elseif l == "[" and r == "]" then
				optional = true
			else
				error(`IllegalArgumentException: Malformed param '{param}'`, 0)
			end

			if optional then
				hadOptional = true
			end

			local fname = string.sub(param, 2, -2)
			if string.sub(fname, -3) == "..." then
				if i ~= #psplit then
					error("IllegalArgumentException: A variadic parameter should be the last parameter!", 0)
				end

				fname = string.sub(fname, 1, -4)
				variadic = true
			end

			params[i] = CommandParam.new(fname, optional, variadic)
		end
	end
	return { text = text, paramText = paramText, description = description, params = params, runner = runner }
end

-- Creates a command handler with a specific command prefix.
function CommandHandler.new(prefix: string): CommandHandler
	return setmetatable({
		prefix = prefix,
		commands = ObjectMap.new(),
		orderedCommands = Seq.new(),
	}, CommandHandler)
end

function CommandHandler.setPrefix(self: CommandHandler, prefix: string)
	self.prefix = prefix
end

function CommandHandler.getPrefix(self: CommandHandler): string
	return self.prefix
end

-- Handles a message with optional extra parameters. Runs the command if successful. Returns a response detailing whether
-- or not the command was handled, and what went wrong, if applicable.
function CommandHandler.handleMessage(self: CommandHandler, message: string?, params: any?): CommandResponse
	local prefix = self.prefix
	if message == nil or string.sub(message, 1, #prefix) ~= prefix then
		return CommandResponse.new(ResponseType.noCommand, nil, nil)
	end

	message = string.sub(message, #prefix + 1)

	local space = string.find(message, " ", 1, true)
	local commandstr = if space then string.sub(message, 1, space - 1) else message
	local argstr = if space then string.sub(message, space + 1) else ""

	local result: { string } = {}

	local command: Command? = self.commands:get(commandstr)

	if command == nil then
		return CommandResponse.new(ResponseType.unknownCommand, nil, commandstr)
	end

	local commandParams = command.params
	local index = 0
	local satisfied = false

	while true do
		if index >= #commandParams and argstr ~= "" then
			return CommandResponse.new(ResponseType.manyArguments, command, commandstr)
		elseif argstr == "" then
			break
		end

		local param = commandParams[index + 1]
		if param.optional or index >= #commandParams - 1 or commandParams[index + 2].optional then
			satisfied = true
		end

		if param.variadic then
			table.insert(result, argstr)
			break
		end

		local next_ = string.find(argstr, " ", 1, true)
		if next_ == nil then
			if not satisfied then
				return CommandResponse.new(ResponseType.fewArguments, command, commandstr)
			end
			table.insert(result, argstr)
			break
		else
			table.insert(result, string.sub(argstr, 1, next_ - 1))
			argstr = string.sub(argstr, next_ + 1)
		end

		index += 1
	end

	if not satisfied and #commandParams > 0 and not commandParams[1].optional then
		return CommandResponse.new(ResponseType.fewArguments, command, commandstr)
	end

	command.runner(result, params)

	return CommandResponse.new(ResponseType.valid, command, commandstr)
end

function CommandHandler.removeCommand(self: CommandHandler, text: string)
	local c = self.commands:get(text)
	if c == nil then
		return
	end
	self.commands:remove(text)
	self.orderedCommands:remove(c)
end

-- Register a command which handles a list of arguments and one handler-specific parameter: register(text, description,
-- runner) or register(text, params, description, runner).
-- Parameter syntax is as follows: <mandatory-arg-1> <mandatory-arg-2> ... <mandatory-arg-n> [optional-arg-1]
-- [optional-arg-2]. Angle brackets indicate mandatory arguments, square brackets optional ones. All mandatory arguments
-- must come before optional arguments. Arg names must not have spaces in them. You may also use the ... syntax after the
-- arg name to designate that everything after it will not be split into extra arguments. There may only be one such
-- argument, and it must be at the end. For example, the syntax <arg1> [arg2...] will require a first argument, and then
-- take any text after that and put it in the second argument, optionally.
function CommandHandler.register(self: CommandHandler, text: string, a: string, b: any, c: CommandRunner?): Command
	local params, description, runner
	if c == nil then
		params, description, runner = "", a, b :: CommandRunner
	else
		params, description, runner = a, b :: string, c
	end
	-- remove previously registered commands
	self.orderedCommands:removeBoolf(function(o: Command): boolean
		return o.text == text
	end)

	local cmd = Command.new(text, params, description, runner)
	self.commands:put(text, cmd)
	self.orderedCommands:add(cmd)
	return cmd
end

function CommandHandler.getCommandList(self: CommandHandler): Seq.Seq
	return self.orderedCommands
end

return CommandHandler

--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/LogicFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language's.

-- A map's script, run over the world once it's made.
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Vars = require("../../Vars")

local LogicFilter = setmetatable({}, GenerateFilter)
LogicFilter.__index = LogicFilter
LogicFilter.className = "LogicFilter"

function LogicFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.code = nil
	self.loop = false
end

function LogicFilter.new(): any
	local self = setmetatable({}, LogicFilter)
	LogicFilter.construct(self)
	return self
end

-- max available execution for logic filter
LogicFilter.maxInstructionsExecution = 500 * 500 * 25

local CodeOption = setmetatable({}, FilterOption)
CodeOption.__index = CodeOption

-- Upstream's anonymous option: a button that opens the logic dialog on the filter's code.
function CodeOption.build(self: any, parent: any)
	local Icon = (require :: any)("../../gen/Icon")
	local filter = self.filter
	parent
		:buttonCons(function(b: any)
			b:image(Icon.pencil):size(Vars.iconSmall)
		end, function()
			Vars.ui.logic:show(filter.code, nil, true, function(code: string)
				filter.code = code
			end)
		end)
		:pad(4)
		:margin(12)

	parent:add("@filter.option.code")
end

function LogicFilter.options(self: any): { any }
	local code: any = setmetatable({}, CodeOption)
	FilterOption.construct(code)
	code.filter = self
	return {
		code,
		FilterOption.ToggleOption.new("loop", function(): boolean
			return self.loop
		end, function(f: boolean)
			self.loop = f
		end),
	}
end

function LogicFilter.apply(self: any, _tiles: any, _input: any)
	-- this updates map width/height global variables
	Vars.logicVars:update()

	local LExecutor = (require :: any)("../../logic/LExecutor")
	LExecutor.runLogicScript(self.code, LogicFilter.maxInstructionsExecution, self.loop)
end

-- Iconc.blockMicroProcessor.
function LogicFilter.icon(_self: any): string
	return utf8.char(63460)
end

function LogicFilter.isPost(_self: any): boolean
	return true
end

return LogicFilter

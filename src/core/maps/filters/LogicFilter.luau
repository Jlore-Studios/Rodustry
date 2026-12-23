--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/LogicFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the fields, options and flags; running a script needs LExecutor.

-- Partial (port/status.json): apply needs LExecutor.runLogicScript and Vars.logicVars, which the logic processors
-- bring, and the code option's button needs the UI. Both error "not yet ported".
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")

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
function CodeOption.build(_self: any, _table: any)
	error("LogicFilter: not yet ported (UI)", 2)
end

function LogicFilter.options(self: any): { any }
	local code = setmetatable({}, CodeOption)
	FilterOption.construct(code)
	return {
		code,
		FilterOption.ToggleOption.new("loop", function(): boolean
			return self.loop
		end, function(f: boolean)
			self.loop = f
		end),
	}
end

function LogicFilter.apply(_self: any, _tiles: any, _input: any)
	-- Vars.logicVars.update(), which updates the map width and height variables, then LExecutor.runLogicScript(code,
	-- maxInstructionsExecution, loop).
	error("LogicFilter: not yet ported (LExecutor)", 2)
end

-- Iconc.blockMicroProcessor.
function LogicFilter.icon(_self: any): string
	return utf8.char(63460)
end

function LogicFilter.isPost(_self: any): boolean
	return true
end

return LogicFilter

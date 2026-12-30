--!strict
-- Rodustry: original file (GPL-3.0).
-- A type of content in the dump, as each module in ./data gives one: `type`, its name, and `entries`, its constructed entries. Their
-- tables take 16 MB, and once the content is made of them nobody reads them again, but what a module gives stays for good. So they are
-- made when they are asked for, 20 ms for all types, and stay until release().
--
-- A large type has its entries in modules of their own, in ../parts, for a client takes tens of milliseconds to load a megabyte of them
-- in one piece. What most entries of a type have alike is written once, in its `base`. load(rest) makes the entries with a rest after each
-- part, and has to come before `entries`, for a module can't be loaded while a field is read.

-- Some of a type's entries in order, or, with entry and field, what a list in that field of one of them holds (a planet's sectors).
export type Group = {
	entry: number?,
	field: string?,
	-- The fields that most have, for those that don't say otherwise.
	base: () -> { [string]: any },
	-- Each loads a module that makes some of them.
	parts: { () -> () -> { any } },
}

export type DataType = {
	type: string,
	entries: { any },
	load: (rest: () -> ()) -> (),
	release: () -> (),
}

-- What an entry lists of the base's fields that it has not.
local WITHOUT = "$without"

local function none() end

local function build(groups: { Group }, rest: () -> ()): { any }
	local entries: { any } = {}
	for _, group in groups do
		local list = if group.entry ~= nil then entries[group.entry][group.field] else entries
		local base = group.base()
		for _, part in group.parts do
			for _, own in part()() do
				local entry: { [string]: any } = table.clone(base)
				for name, value in own do
					entry[name] = value
				end
				if own[WITHOUT] ~= nil then
					for _, name in own[WITHOUT] do
						entry[name] = nil
					end
					entry[WITHOUT] = nil
				end
				table.insert(list, entry)
			end
			rest()
		end
	end
	return entries
end

return function(name: string, make: (() -> { any }) | { Group }): DataType
	local entries: { any }? = nil
	local function load(rest: () -> ()): { any }
		local made = entries
		if made == nil then
			made = if type(make) == "function" then make() else build(make, rest)
			entries = made
		end
		return made :: { any }
	end
	local self: any = {
		type = name,
		load = function(rest: () -> ())
			load(rest)
		end,
		release = function()
			entries = nil
		end,
	}
	return table.freeze(setmetatable(self, {
		__index = function(_, key: any): any
			if key ~= "entries" then
				return nil
			elseif entries == nil and type(make) == "table" then
				error(`DataType: {name} isn't loaded`, 2)
			end
			return load(none)
		end,
	})) :: any
end

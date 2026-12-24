--!strict
-- Rodustry: original file (GPL-3.0).
-- A type of content in the dump, as each module in ./data gives one: `type`, its name, and `entries`, its constructed entries. Their
-- tables take 16 MB, and once the content is made of them nobody reads them again, but what a module gives stays for good. So they are
-- made when they are asked for, 20 ms for all types, and stay until release().

export type DataType = {
	type: string,
	entries: { any },
	release: () -> (),
}

return function(name: string, make: () -> { any }): DataType
	local entries: { any }? = nil
	local self: any = {
		type = name,
		release = function()
			entries = nil
		end,
	}
	return table.freeze(setmetatable(self, {
		__index = function(_, key: any): any
			if key ~= "entries" then
				return nil
			end
			local made = entries
			if made == nil then
				made = make()
				entries = made
			end
			return made
		end,
	})) :: any
end

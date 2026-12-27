--!strict
-- Rodustry: original file (GPL-3.0).
-- Finds the calls of Roblox's methods in a module of the client. In Studio's profile they are one row (namecall). Roblox's methods begin with a
-- capital and the game's own don't, so the source is enough to tell them apart: `at:Method(` becomes a call of a function that is handed `at`, the
-- method's name and the line it is in, and makes it.
--
-- What begins with a parenthesis or an index is missed: `f(x):Method()`, `list[i]:Method()`. None of those is in every frame.
local NAME = "RODUSTRY_CALL"

return {
	NAME = NAME,
	rewrite = function(path: string, source: string): string
		local file = string.match(path, "([^/]+)%.luau$") or string.match(path, "[^/]+$") or path
		local lines = string.split(source, "\n")
		for i, line in lines do
			if string.match(line, "^%s*%-%-") ~= nil then
				continue
			end
			lines[i] = string.gsub(
				line,
				"([%a_][%w_%.]*):(%u%w*)(%(%)?)",
				function(at: string, method: string, open: string): string
					local head = `{NAME}({at}, "{method}", "{file}:{i}"`
					return if open == "()" then `{head})` else `{head}, `
				end
			)
		end
		return table.concat(lines, "\n")
	end,
	-- What a call hands over, and how much of it.
	carries = function(method: string, first: any, second: any, third: any): (string?, number)
		if method == "BulkMoveTo" then
			return "parts", #first
		elseif method == "WritePixelsBuffer" and third ~= nil then
			return "pixels", second.X * second.Y
		end
		return nil, 0
	end,
}

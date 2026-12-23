--!strict
-- Rodustry: original file (GPL-3.0).
-- Reading the repository's own Luau for the scans (Purity, Headers): listing files and blanking comments and string
-- literals so a scan sees only code.

local fs = require("@lune/fs")

local source = {}

-- Every .luau file under `dir` (relative to the repository root), sorted.
function source.files(dir: string): { string }
	local found: { string } = {}
	local function scan(path: string)
		if not fs.isDir(path) then
			return
		end
		for _, entry in fs.readDir(path) do
			local child = `{path}/{entry}`
			if fs.isDir(child) then
				scan(child)
			elseif string.match(entry, "%.luau$") then
				table.insert(found, child)
			end
		end
	end
	scan(dir)
	table.sort(found)
	return found
end

-- `text` with every comment and string literal replaced by spaces, newlines kept, so line numbers still match.
function source.codeOnly(text: string): string
	local out = table.create(#text)
	local i, n = 1, #text
	local function blank(from: number, to: number)
		for k = from, to do
			local c = string.sub(text, k, k)
			table.insert(out, if c == "\n" then "\n" else " ")
		end
	end
	while i <= n do
		local c = string.sub(text, i, i)
		local two = string.sub(text, i, i + 1)
		if two == "--" then
			local level = string.match(text, "^%[(=*)%[", i + 2)
			local stop
			if level then
				local _, close = string.find(text, "]" .. level .. "]", i + 2, true)
				stop = close or n
			else
				stop = (string.find(text, "\n", i, true) or (n + 1)) - 1
			end
			blank(i, stop)
			i = stop + 1
		elseif c == "[" and string.match(text, "^%[=*%[", i) then
			local level = string.match(text, "^%[(=*)%[", i) :: string
			local _, close = string.find(text, "]" .. level .. "]", i, true)
			local stop = close or n
			blank(i, stop)
			i = stop + 1
		elseif c == '"' or c == "'" or c == "`" then
			local j = i + 1
			while j <= n do
				local d = string.sub(text, j, j)
				if d == "\\" then
					j += 2
				elseif d == c or (d == "\n" and c ~= "`") then
					break
				else
					j += 1
				end
			end
			blank(i, math.min(j, n))
			i = j + 1
		else
			table.insert(out, c)
			i += 1
		end
	end
	return table.concat(out)
end

-- The 1-based line number of position `at` in `text`.
function source.lineAt(text: string, at: number): number
	local _, count = string.gsub(string.sub(text, 1, at), "\n", "")
	return count + 1
end

-- How many times `code` reads a player's unit or team as Java does, through a method.
function source.playerMethods(code: string): number
	local count = 0
	for _, name in { "unit", "team" } do
		local _, found = string.gsub(code, `[pP]layer%s*:{name}%(%)`, "")
		count += found
	end
	return count
end

return source

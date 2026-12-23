--!strict
-- Rodustry: original file (GPL-3.0).
-- Finds modules of src/ that require each other as they load. Lune never comes back from such a pair, and says nothing,
-- so the runner (tests/run.luau) looks for one before it loads a spec. Java's classes may use each other: here, the one
-- that needs the other only inside a function requires it there (CLAUDE.md, rule 3).
--
-- It reads the text, without loading anything: a require counts unless it is inside a function, in a comment, or in
-- typeof(), which doesn't run. It leans on stylua's layout, which CI holds every file to: a function that goes past its
-- line ends with an `end` as far in as the line it began on.
local fs = require("@lune/fs")

local requires = {}

-- What a module requires as it loads, in order, as it writes it: { "./Mathf", "@self/World" }.
function requires.topLevel(source: string): { string }
	local out: { string } = {}
	if not string.find(source, "require", 1, true) then
		return out
	end
	-- Long comments and long strings, then a line's comment. A "--" in a string is cut too, and no path has one.
	if string.find(source, "%[=*%[") then
		source = string.gsub(source, "%-%-%[(=*)%[.-%]%1%]", "")
		source = string.gsub(source, "%[(=*)%[.-%]%1%]", '""')
	end
	-- How far in the line is that began the function we are in.
	local inside: string?, closing = nil, ""
	for line in string.gmatch(source, "[^\r\n]+") do
		if inside ~= nil then
			if string.sub(line, 1, #inside + 3) == closing and not string.find(line, "^[%w_]", #inside + 4) then
				inside = nil
			end
			continue
		elseif not string.find(line, "require", 1, true) and not string.find(line, "function", 1, true) then
			continue
		end
		line = string.gsub(line, "%-%-.*$", "")
		local code = string.gsub(line, "typeof%b()", "")
		-- A function on one line is `function(...) ... end`.
		local before = string.match(code, "^(.-)%f[%w_]function%f[^%w_]")
		if before ~= nil then
			local rest = string.sub(code, #before + 1)
			local after = string.match(rest, ".*%f[%w_]end%f[^%w_](.*)$")
			if after == nil then
				local indent = string.match(line, "^%s*") :: string
				inside, closing = indent, `{indent}end`
			end
			code = before .. (after or "")
		end
		for path in string.gmatch(code, "%f[%w_]require[%s:%a]*%)?%s*%(?%s*[\"']([^\"']+)[\"']") do
			table.insert(out, path)
		end
	end
	return out
end

-- The file that `path` names in the module `from`, or nil if there is none: "@lune/fs", or one that isn't there.
function requires.resolve(from: string, path: string, isFile: (string) -> boolean): string?
	local folder = string.match(from, "^(.*)/[^/]+$") or "."
	local parts: { string } = string.split(folder, "/")
	local rest = string.match(path, "^@self/(.+)$")
	if rest == nil then
		if string.sub(path, 1, 1) ~= "." then
			return nil
		end
		rest = path
		if string.match(from, "/init%.luau$") then
			-- A folder's init stands where its folder does.
			table.remove(parts)
		end
	end
	for _, part in string.split(rest :: string, "/") do
		if part == ".." then
			table.remove(parts)
		elseif part ~= "." then
			table.insert(parts, part)
		end
	end
	local base = table.concat(parts, "/")
	for _, file in { `{base}.luau`, `{base}/init.luau` } do
		if isFile(file) then
			return file
		end
	end
	return nil
end

-- The first cycle among the modules `sources` (their texts by path), as the paths around it, or nil:
-- { "src/a.luau", "src/b.luau", "src/a.luau" }.
function requires.cycle(sources: { [string]: string }): { string }?
	local files: { string } = {}
	for file in sources do
		table.insert(files, file)
	end
	table.sort(files)
	local function isFile(file: string): boolean
		return sources[file] ~= nil
	end

	local state: { [string]: "open" | "done" } = {}
	local stack: { string } = {}
	local function visit(file: string): { string }?
		if state[file] == "done" then
			return nil
		elseif state[file] == "open" then
			local cycle = table.move(stack, table.find(stack, file) :: number, #stack, 1, {} :: { string })
			table.insert(cycle, file)
			return cycle
		end
		state[file] = "open"
		table.insert(stack, file)
		for _, path in requires.topLevel(sources[file]) do
			local target = requires.resolve(file, path, isFile)
			local cycle = if target ~= nil then visit(target) else nil
			if cycle ~= nil then
				return cycle
			end
		end
		table.remove(stack)
		state[file] = "done"
		return nil
	end
	for _, file in files do
		local cycle = visit(file)
		if cycle ~= nil then
			return cycle
		end
	end
	return nil
end

-- The texts of the .luau files under a folder, by path.
function requires.read(folder: string): { [string]: string }
	local sources = {}
	local function scan(dir: string)
		for _, entry in fs.readDir(dir) do
			local path = `{dir}/{entry}`
			if fs.isDir(path) then
				scan(path)
			elseif string.match(entry, "%.luau$") then
				sources[path] = fs.readFile(path)
			end
		end
	end
	scan(folder)
	return sources
end

return requires

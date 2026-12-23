--!strict
-- Rodustry: original file (GPL-3.0).
-- Counts the work that src/ does, for the specs that say how much of it there may be at a time: the same on every machine,
-- where seconds aren't. It loads the modules of src/ apart from everyone else's, with one more step counted each time the
-- body of a loop runs.
--
--   local counted = steps.new()
--   local Api = counted.require("src/api/init")
--   counted.steps()            how many there have been since it was made

local fs = require("@lune/fs")
local luau = require("@lune/luau") :: any

local steps = {}

export type Steps = {
	-- A module by its path from the repository's root, without .luau.
	require: (path: string) -> any,
	steps: () -> number,
}

-- The content's data, which has no loops and is large: everyone's.
local DATA = "^src/core/content/data/"

-- "src/core/arc" and "../java/Num" are "src/core/java/Num".
local function join(folder: string, path: string): string
	local parts = string.split(folder, "/")
	for _, part in string.split(path, "/") do
		if part == ".." then
			table.remove(parts)
		elseif part ~= "." then
			table.insert(parts, part)
		end
	end
	return table.concat(parts, "/")
end

-- StyLua ends the line that begins a loop with its `do`, or has the `do` on a line of its own. The lines stay the same.
local function counting(source: string): string
	local lines = string.split(source, "\n")
	for i, line in lines do
		if string.find(line, "^%s*%-%-") ~= nil then
			continue
		elseif
			string.find(line, "^%s*do$") ~= nil
			or string.find(line, " do$") ~= nil
			or string.find(line, "^%s*repeat$") ~= nil
		then
			lines[i] = line .. " __step();"
		end
	end
	return table.concat(lines, "\n")
end

function steps.new(): Steps
	local count = 0
	local loaded: { [string]: { value: any } } = {}
	local load
	local function step()
		count += 1
		if count % 5000 == 0 and _G.sample then
			_G.sample(count)
		end
	end
	function load(path: string): any
		if fs.isDir(path) then
			path ..= "/init"
		end
		local had = loaded[path]
		if had ~= nil then
			return had.value
		end
		local value
		if string.find(path, DATA) ~= nil then
			value = (require :: any)("../" .. path)
		else
			-- An init's own folder is that of its children (@self), and "./" is where the folder lies.
			local folder = string.match(path, "^(.*)/[^/]+$") :: string
			local beside = if string.find(path, "/init$") ~= nil
				then string.match(folder, "^(.*)/[^/]+$") :: string
				else folder
			local function from(name: string): any
				if string.sub(name, 1, 6) == "@self/" then
					return load(join(folder, string.sub(name, 7)))
				elseif string.sub(name, 1, 1) == "@" then
					return (require :: any)(name)
				end
				return load(join(beside, name))
			end
			if not fs.isFile(path .. ".luau") then
				-- As Lune says it: Class tells by it which of Java's classes are none here.
				local name = string.match(path, "[^/]+$")
				error(`error requiring "{path}": could not resolve child component "{name}"`, 0)
			end
			value = luau.load(counting(fs.readFile(path .. ".luau")), {
				debugName = path,
				environment = { require = from, __step = step },
				codegenEnabled = true,
			})()
		end
		loaded[path] = { value = value }
		return value
	end
	return {
		require = load,
		steps = function(): number
			return count
		end,
	}
end

return steps

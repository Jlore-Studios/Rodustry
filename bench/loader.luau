--!strict
-- Rodustry: original file (GPL-3.0).
-- Loads the port's modules as a Roblox server runs them, so that a bench under Lune says something about one.
--
-- `lune run` compiles every module to native code, and one with --!native at optimization level 2 on top. A Roblox server
-- compiles all of them at level 2, and only one that says --!native to native code, or in one that doesn't the functions with @native
-- before them: the rest is interpreted. So this has a require of its own, which reads a module's file, compiles it at level 2 and asks
-- for native code where the file does. `kind` says otherwise: "native" compiles every module so, and "none" no module, as on a player's computer.
--
-- A module gets its require as the chunk's argument, on the first line, so that line numbers stay the file's own.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

export type Kind = "server" | "native" | "none"

local loader = {}

-- What reads the modules' files: Lune's lets others run meanwhile, and Roblox's require doesn't (tools/arrive).
loader.fs = fs :: { isFile: (path: string) -> boolean, readFile: (path: string) -> string }

-- "a/b/../c" as "a/c". Paths are from the repository's root.
local function tidy(path: string): string
	local parts: { string } = {}
	for _, part in string.split(path, "/") do
		if part == ".." then
			if #parts == 0 then
				error(`{path} leaves the repository`, 0)
			end
			table.remove(parts)
		elseif part ~= "." and part ~= "" then
			table.insert(parts, part)
		end
	end
	return table.concat(parts, "/")
end

-- The file of a module, "x.luau" or "x/init.luau", and the folder its "./" means.
local function resolve(path: string): (string, string)
	if loader.fs.isFile(`{path}.luau`) then
		return `{path}.luau`, string.match(path, "^(.*)/[^/]+$") or ""
	elseif loader.fs.isFile(`{path}/init.luau`) then
		-- An init.luau's "./" is its folder's parent.
		return `{path}/init.luau`, string.match(path, "^(.*)/[^/]+$") or ""
	end
	-- In Lune's words, which the port's Class reads: it looks for modules that may not be there.
	error(`error requiring module "{path}": could not resolve child component`, 0)
end

-- Whether the --! directives at the top of a file have --!native among them.
local function asksForNative(text: string): boolean
	for _, line in string.split(text, "\n") do
		if string.sub(line, 1, 3) ~= "--!" then
			return false
		elseif string.match(line, "^%-%-!native%s*$") then
			return true
		end
	end
	return false
end

-- Whether some of its functions have @native before them.
local function hasNativeFunctions(text: string): boolean
	return string.find(text, "\n%s*@native\n") ~= nil or string.find(text, "@native function(", 1, true) ~= nil
end

-- What was compiled, by file, for who loads the same modules more than once (tools/soak).
local compiled: { [string]: { source: string, bytecode: string } } = {}
-- Who measures memory sets this to false: they are some 30 MB, which the game doesn't have.
loader.keeps = true

-- Who measures the time says what to do about what Roblox does before a game starts: reading and compiling a module (tools/frame/clock).
loader.outside = function(run: (...any) -> ...any, ...: any): ...any
	return run(...)
end

-- Runs a module's source as Roblox does, with these names in front of its own, and returns what it does.
-- `native` is for the whole module. Without it the functions that say @native are, as long as `marked`.
function loader.run(
	file: string,
	text: string,
	native: boolean,
	names: { string },
	values: { any },
	marked: boolean?
): any
	local source = `{if native then "--!native\n" else "--!strict\n"}local {table.concat(names, ", ")} = ...; {text}`
	local known = compiled[file]
	if known == nil or known.source ~= source then
		known = {
			source = source,
			bytecode = loader.outside(luau.compile, source, { optimizationLevel = 2, debugLevel = 1 }),
		}
		if loader.keeps then
			compiled[file] = known
		end
	end
	local chunk: any =
		loader.outside(luau.load, known.bytecode, { debugName = file, codegenEnabled = native or marked == true })
	return chunk(table.unpack(values, 1, #names))
end

-- A require for modules by their path from the root: loader.new("server")("bench/scenarios/hex"). `watch` sees each
-- module's value before anything else does (Profiler). `given` is what the modules get for one of Lune's, by its name.
function loader.new(
	kind: Kind,
	watch: ((file: string, value: any) -> ())?,
	given: { [string]: any }?
): (path: string) -> any
	local loaded: { [string]: { value: any } } = {}
	local loading: { [string]: boolean } = {}

	local function load(path: string): any
		local file, folder = loader.outside(resolve, path)
		local before = loaded[file]
		if before ~= nil then
			return before.value
		elseif loading[file] then
			error(`{file} requires itself, through others`, 0)
		end
		loading[file] = true

		local text = loader.outside(loader.fs.readFile, file)
		if watch ~= nil and string.find(file, "/java/", 1, true) == nil then
			-- A frozen class can't be given clocks. src/core/java's functions are too small for one.
			text = string.gsub(text, "\nreturn table%.freeze%((%a[%w_]*)%)", "\nreturn %1")
		end
		local native = kind == "native" or (kind == "server" and asksForNative(text))
		-- Lune finds modules anew at each call, in 15 us or more, where Roblox's require looks up an Instance. This keeps
		-- what each module asked for by its string, which is nearer to Roblox's.
		local known: { [string]: { value: any } } = {}
		local function requireFrom(name: string): any
			local found = known[name]
			if found == nil then
				local value
				if given ~= nil and given[name] ~= nil then
					value = given[name]
				elseif string.sub(name, 1, 6) == "@lune/" then
					value = (require :: any)(name)
				elseif string.sub(name, 1, 6) == "@self/" then
					value = load(tidy(`{string.match(file, "^(.*)/")}/{string.sub(name, 7)}`))
				else
					value = load(tidy(`{folder}/{name}`))
				end
				found = { value = value }
				known[name] = found
			end
			return found.value
		end

		-- With one marked, Luau compiles those alone.
		local marked = kind == "server" and not native and hasNativeFunctions(text)
		local value = loader.run(file, text, native, { "require" }, { requireFrom }, marked)
		if watch ~= nil then
			loader.outside(watch, file, value)
		end
		loading[file] = nil
		loaded[file] = { value = value }
		return value
	end

	return function(path: string): any
		return load(tidy(path))
	end
end

return loader

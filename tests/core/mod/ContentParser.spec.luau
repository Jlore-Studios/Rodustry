--!strict
-- Rodustry: original file (GPL-3.0).
-- The content parser, held to Java's: each pack of data/upstream/vectors/mod-parser.json (tools/extract/VectorsMod.java)
-- is files a mod could have, with what upstream's parser made of them. The port must log the same warnings, tell its
-- listeners of the same types, throw the same errors, and set the same fields to the same values.
local Icon = require("../../../src/core/gen/Icon")
local Scl = require("../../../src/core/arc/scene/ui/layout/Scl")
local assert = require("../../assert")
local json = require("../../../tools/json")
local patches = require("../../patches")
local parity = require("../../../tools/content/parity")
local lib = require("../../../tools/content/lib")
local fs = require("@lune/fs")
local Class = require("../../../src/core/java/Class")
local ContentLoader = require("../../../src/core/core/ContentLoader")
local ContentParser = require("../../../src/core/mod/ContentParser")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local DrawPart = require("../../../src/core/entities/part/DrawPart") :: any
local ErrorContent = require("../../../src/core/type/ErrorContent")
local Jval = require("../../../src/core/arc/util/serialization/Jval") :: any
local Log = require("../../../src/core/arc/util/Log")
local Fi = require("../../../src/core/arc/files/Fi")
local Num = require("../../../src/core/java/Num")
local Seq = require("../../../src/core/arc/struct/Seq")
local FileSystem = require("../../../src/core/java/FileSystem")
local FileTree = require("../../../src/core/core/FileTree")
local Maps = require("../../../src/core/maps/Maps")
local MockFiles = require("../../../src/core/arc/mock/MockFiles")
local Sounds = require("../../../src/core/gen/Sounds")
local TechTree = require("../../../src/core/content/TechTree") :: any
local Throwable = require("../../../src/core/java/Throwable")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars") :: any

local PATH = "data/upstream/vectors/mod-parser.json"
local PROGRESS_PATH = "data/upstream/vectors/mod-progress.json"

-- The mismatches that wait for something another lane hasn't ported yet: by pack, a text in each. Every one must still be
-- there, and nothing else, so when it is ported this fails: take it out.
local PENDING: { [string]: { string } } = {}

local function chain(thrown: any): { string }
	local out = {}
	local e = thrown
	while e ~= nil do
		local text = `{e.className}: {e:getMessage() or "null"}`
		table.insert(out, (string.gsub(text, "@%x+", "@")))
		e = e:getCause()
	end
	return out
end

local function refOf(content: any): string
	local kind = content:getContentType().name
	return if content.name ~= nil and kind ~= "bullet" then `{kind}/{content.name}` else `{kind}#{content.id}`
end

local function techOf(content: any): any
	local node: any = TechTree.all:find(function(n: any): boolean
		return n.content == content
	end)
	if node == nil then
		return nil
	end
	local costs, objectives = {}, {}
	for _, stack in node.requirements do
		table.insert(costs, `{stack.item.name}/{stack.amount}`)
	end
	for _, o in node.objectives do
		table.insert(objectives, (Class.of(o) :: any).name)
	end
	return {
		parent = if node.parent ~= nil then node.parent.content.name else nil,
		child = node.parent ~= nil and node.parent.children:contains(node),
		name = node.name,
		planet = if node.planet ~= nil then node.planet.name else nil,
		requiresUnlock = node.requiresUnlock,
		root = TechTree.roots:contains(node),
		requirements = costs,
		objectives = objectives,
	}
end

-- The classes of the unit a type's constructor makes, of its controller for one, and of its AI.
local function makesOf(type: any): { string }
	local unit = type.constructor()
	local out = {}
	for i, made in { unit, type.controller(unit), type.aiController() } do
		out[i] = (Class.of(made) :: any).name
	end
	return out
end

-- Where a differs from b, or nil. Functions are taken as equal, and content by its identity.
local function difference(a: any, b: any, path: string, seen: { [any]: any }): string?
	if a == b or (a ~= a and b ~= b) or (type(a) == "function" and type(b) == "function") then
		return nil
	elseif type(a) ~= "table" or type(b) ~= "table" or getmetatable(a) ~= getmetatable(b) then
		return `{path} is {tostring(a)}, not {tostring(b)}`
	elseif seen[a] ~= nil then
		return nil
	end
	seen[a] = b
	for _, side in { a, b } do
		for key in side do
			local why = difference(rawget(a, key), rawget(b, key), `{path}.{tostring(key)}`, seen)
			if why ~= nil then
				return why
			end
		end
	end
	return nil
end

-- Fields Java's side of the comparison leaves out (VectorsMod's SKIPPED).
local SKIPPED = { minfo = true, techNode = true, techNodes = true, id = true }

-- Every field a pack's content has otherwise than its constructor alone leaves it. Java lists the ones it changes: any
-- other is a change of the port's own.
local function changed(content: any): { [string]: string }
	local kind: any = Class.of(content)
	local take = kind.data.make or ""
	local out: { [string]: string } = {}
	if take == "" then
		return out
	end
	local old = Vars.content
	Vars.content = ContentLoader.new()
	local ok, made: any = pcall(kind.newInstance, kind, if string.find(take, "s", 1, true) then content.name else nil)
	Vars.content = old
	assert.truthy(ok, tostring(made))
	for _, side in { content, made } do
		for key in side do
			if not SKIPPED[key] and out[key] == nil then
				out[key] = difference(rawget(content, key), rawget(made, key), "", { [content] = made }) :: any
			end
		end
	end
	return out
end

local function run(pack: any, decoded: any, problems: { string })
	local function same(actual: any, expected: any, what: string)
		local ok, why = pcall(assert.equal, actual, expected, what)
		if not ok then
			table.insert(problems, tostring(why))
		end
	end
	local log, heard = {}, {}
	local parser = ContentParser.new()
	parser.listeners:add(function(type: any)
		table.insert(heard, if type == nil then "null" else type.name)
	end)
	parser.allowPatching = string.sub(pack.options, 1, 1) ~= "p"
	parser.allowClassResolution = string.sub(pack.options, 1, 1) ~= "c"
	Log.logger = function(level: any, text: string)
		if level == Log.LogLevel.warn then
			table.insert(log, text)
		end
	end
	local mod = { name = "pack", erroredContent = Seq.new() }
	local waves = Vars.waves:get().size

	for _, input in pack.files do
		local last = Vars.content:getLastAdded()
		local file = Fi.new(input.name .. ".hjson")
		local ok, result = pcall(parser.parse, parser, mod, input.name, input.text, file, ContentType[input.type])
		if ok then
			same(refOf(result), input.made, input.name)
			same(nil, input.thrown, `{input.name} throws`)
		else
			local e = ContentParser.caught(result)
			same(chain(e), input.thrown, `{input.name} throws`)
			local now = Vars.content:getLastAdded()
			parser:markError(if last ~= now and now ~= nil then now else ErrorContent.new(), mod, file, e)
		end
	end
	parser:finishParsing()

	same(log, pack.log, "the warnings")
	for i, expected in pack.results do
		local ref = expected.ref
		local kind = string.match(ref, "^%w+") :: string
		local content: any = Vars.content:getByID(ContentType[kind], expected.id)
		assert.truthy(content, `{ref} is made`)
		same(refOf(content), ref, "the content")
		same(chain(content.minfo.baseError), expected.thrown, `{ref}'s errors`)
		local shown = content.minfo.error
		same(if shown ~= nil then (string.gsub(shown, "@%x+", "@")) else nil, expected.error, `{ref}'s error`)
		same(content.minfo.mod ~= nil, expected.mod, `{ref} is a mod's`)
		local source = content.minfo.sourceFile
		same(if source ~= nil then source:name() else nil, expected.file, `{ref}'s file`)
		same(techOf(content), expected.tech, `{ref}'s tech node`)
		if string.find(ref, "/pack-", 1, true) and not string.find(ref, "^bullet") then
			for key, why in changed(content) do
				if expected.fields[key] == nil then
					table.insert(problems, `{ref}.{key} changed, as in Java it doesn't: {why}`)
				end
			end
		end
		if expected.makes ~= nil then
			same(makesOf(content), expected.makes, `what {ref}'s constructor and controllers make`)
		end
		for key, value in decoded.results[i].fields do
			-- The packs are read before any init.
			local why = parity.compare(value, content[key], true)
			if why ~= nil then
				table.insert(problems, `{ref}.{key}{why}`)
			end
		end
	end
	same(heard, pack.heard, "what the listeners heard")
	local groups = Vars.waves:get()
	same(groups.size - waves, #pack.waves, "the waves added")
	for i, expected in decoded.waves do
		same(parity.compare(expected, groups:get(waves + i - 1)), nil, `wave {i - 1}`)
	end
end

local tests: { [string]: () -> () } = {}

-- Every pack in one test, since each builds on the tech tree and the attributes the ones before it changed.
tests["a pack's files become what Java's parser makes of them"] = function()
	local text = fs.readFile(PATH)
	local packs, decoded = json.decode(text), lib.decode(text)
	-- What this returns takes out the packs' attributes and tech nodes, and makes the content they edited new.
	local restore = patches.launch()
	Log.useColors = false
	local base = Vars.content
	-- The game has its maps when a pack loads, so a preset's generator asks them for its file, which isn't there.
	local maps, tree, files, system = Vars.maps, Vars.tree, Core.files, FileSystem.current
	FileSystem.current = FileSystem.memory()
	Core.files = MockFiles.new()
	-- Maps.new listens for events, which would outlive the test.
	Vars.maps, Vars.tree = setmetatable({}, Maps) :: any, FileTree.new()
	local failures = {}
	for i, pack in packs do
		Vars.content = base:copy()
		local problems = {}
		local ok, thrown = pcall(run, pack, decoded[i], problems)
		if not ok then
			table.insert(problems, Throwable.of(thrown):printStackTrace())
		end
		local pending = PENDING[pack.name] or {}
		local hit: { [string]: boolean } = {}
		for _, problem in problems do
			local known = false
			for _, cause in pending do
				if string.find(problem, cause, 1, true) then
					hit[cause] = true
					known = true
				end
			end
			if not known then
				table.insert(failures, `{pack.name}: {problem}`)
			end
		end
		for _, cause in pending do
			if not hit[cause] then
				table.insert(failures, `{pack.name}: it no longer says "{cause}", so take that out of PENDING`)
			end
		end
	end
	restore()
	Vars.maps, Vars.tree, Core.files, FileSystem.current = maps, tree, files, system
	assert.equal(table.concat(failures, "\n"), "")
end

tests["a part's progress is what Java's is, for each operation"] = function()
	local f32 = Num.f32
	patches.base()
	-- sin and absin read the time, 0 in the vectors' run.
	Time.time = 0
	local reader = ContentParser.new():getJson()
	local type = Class.forName("mindustry.entities.part.DrawPart$PartProgress")
	for _, case in json.decode(fs.readFile(PROGRESS_PATH)) do
		local text, expected = case[1], case[2]
		local ok, progress = pcall(function(): any
			return reader:fromJson(type, Jval.read(text):toString(Jval.Jformat.plain))
		end)
		if not ok then
			local e = ContentParser.caught(progress)
			assert.equal(`{e.className}: {e:getMessage()}`, expected, text)
			continue
		end
		for i = 0, 7 do
			local params = DrawPart.params
			params:set(
				f32(i / 7),
				f32(1 - f32(i / 9)),
				f32(i / 8),
				f32(f32(0.1) + f32(i / 10)),
				f32(f32(0.9) - f32(i / 8)),
				f32(i * i / 49),
				0,
				0,
				0
			)
			params.life = f32(i / 6)
			assert.equal(Num.floatToString(progress(params)), expected[i + 1], `{text}, {i}`)
		end
	end
end

tests["with a client, a region comes from the atlas"] = function()
	local atlas, headless, logger = Core.atlas, Vars.headless, Log.logger
	local lines = {}
	Log.logger = function(_, text: string)
		table.insert(lines, Log.removeColors(text))
	end
	Core.atlas = {
		find = function(_self: any, name: string): any
			return {
				name = name,
				found = function(): boolean
					return name == "duo"
				end,
			}
		end,
	}
	Vars.headless = false
	-- An earlier spec may have loaded them.
	Icon.unload()
	local ok, thrown = pcall(function()
		local reader = ContentParser.new():getJson()
		local region, sound = Class.forName("arc.graphics.g2d.TextureRegion"), Class.forName("arc.audio.Sound")
		assert.equal(reader:fromJson(region, '"duo"').name, "duo")
		assert.equal(#lines, 0)
		assert.equal(reader:fromJson(region, '"nothing"').name, "nothing")
		assert.equal(lines, { "Sprite not found: 'nothing'" })
		assert.equal(reader:fromJson(region, '"icon-units"').name, "icon-units", "no icons are loaded")
		local units: any = { name = "units", scale = 1 }
		Icon.icons:put("units", {
			getRegion = function(): any
				return units
			end,
		})
		Scl.setProduct(2)
		local got = reader:fromJson(region, '"icon-units"')
		Scl.setProduct(1)
		Icon.unload()
		assert.equal(got, units)
		assert.equal(units.scale, 0.5)
		Core.atlas = nil
		assert.equal(reader:fromJson(region, '"duo"'), nil, "no atlas")
		Vars.headless = true
		assert.truthy(rawequal(reader:fromJson(sound, '"shoot"'), Sounds.none), "no sounds without a client")
	end)
	Core.atlas, Vars.headless, Log.logger = atlas, headless, logger
	if not ok then
		error(thrown, 0)
	end
end

return tests

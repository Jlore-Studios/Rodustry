--!strict
-- Rodustry: original file (GPL-3.0).
-- The content parser, held to Java's: each pack of data/upstream/vectors/mod-parser.json (tools/extract/VectorsMod.java)
-- is files a mod could have, with what upstream's parser made of them. The port must log the same warnings, tell its
-- listeners of the same types, throw the same errors, and set the same fields to the same values.
local assert = require("../../assert")
local json = require("../../../tools/json")
local parity = require("../../../tools/content/parity")
local lib = require("../../../tools/content/lib")
local fs = require("@lune/fs")
local Attribute = require("../../../src/core/world/meta/Attribute")
local Class = require("../../../src/core/java/Class")
local ContentParser = require("../../../src/core/mod/ContentParser")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local DrawPart = require("../../../src/core/entities/part/DrawPart") :: any
local ErrorContent = require("../../../src/core/type/ErrorContent")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Jval = require("../../../src/core/arc/util/serialization/Jval") :: any
local Log = require("../../../src/core/arc/util/Log")
local MemoryFi = require("../../../src/core/mod/data/MemoryFi")
local Num = require("../../../src/core/java/Num")
local Seq = require("../../../src/core/arc/struct/Seq")
local TechTree = require("../../../src/core/content/TechTree") :: any
local Throwable = require("../../../src/core/java/Throwable")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars") :: any

local PATH = "data/upstream/vectors/mod-parser.json"
local PROGRESS_PATH = "data/upstream/vectors/mod-progress.json"

-- The mismatches that wait for something another lane hasn't ported yet: by pack, a text in each. Every one must still be
-- there, and nothing else, so when it is ported this fails: take it out.
local PENDING: { [string]: { string } } = {
	-- MassDriver makes no bolt yet (its header says why), so the ids after it are one less.
	driver = { "block/pack-thrower.bullet", "bullet#203 is made" },
	-- SpawnGroup.read (the game and saves lanes).
	["unit waves"] = { "SpawnGroup: not yet ported (LegacyIO)" },
	-- FileMapGenerator and AsteroidGenerator (the maps lane).
	sector = { "SectorPreset: not yet ported (map generators)" },
	generator = { "not yet ported (mindustry.maps.planet.AsteroidGenerator)" },
}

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
		local file = MemoryFi.new(input.name .. ".hjson")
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
		for key, value in decoded.results[i].fields do
			local why = parity.compare(value, content[key])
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
	local old = { Vars.headless, Core.bundle, Log.logger, Log.useColors } :: { any }
	local attributes = Attribute.all
	-- A tree of its own: another spec's nodes may still be in the shared one.
	local nodes, roots = TechTree.all:copy(), TechTree.roots:copy()
	TechTree.all:clear()
	TechTree.roots:clear()
	Vars.headless = true
	Core.bundle = I18NBundle.createEmptyBundle()
	Log.useColors = false
	-- Java's run starts without a tech node. Another spec's would be found, and need not have a name.
	TechTree.all:clear()
	TechTree.roots:clear()
	Vars.init()
	Vars.content:createBaseContent()
	local base = Vars.content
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
	Vars.headless, Core.bundle, Log.logger, Log.useColors = table.unpack(old, 1, 4)
	-- The packs added attributes of their own.
	for i = #attributes + 1, #Attribute.all do
		Attribute.map:remove(Attribute.all[i].name)
	end
	Attribute.all = attributes
	TechTree.all:clear():addAll(nodes)
	TechTree.roots:clear():addAll(roots)
	-- The packs edited the base game's content: later specs get it new.
	Vars.init()
	Vars.content:createBaseContent()
	assert.equal(table.concat(failures, "\n"), "")
end

tests["a part's progress is what Java's is, for each operation"] = function()
	local f32 = Num.f32
	Vars.init()
	Vars.content:createBaseContent()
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

tests["with a client, a region comes from the atlas, and a sound errors until it is ported"] = function()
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
	local ok, thrown = pcall(function()
		local reader = ContentParser.new():getJson()
		local region, sound = Class.forName("arc.graphics.g2d.TextureRegion"), Class.forName("arc.audio.Sound")
		assert.equal(reader:fromJson(region, '"duo"').name, "duo")
		assert.equal(#lines, 0)
		assert.equal(reader:fromJson(region, '"nothing"').name, "nothing")
		assert.equal(lines, { "Sprite not found: 'nothing'" })
		assert.errors(function()
			reader:fromJson(region, '"icon-units"')
		end, "not yet ported (Icon)")
		assert.errors(function()
			reader:fromJson(sound, '"shoot"')
		end, "not yet ported (Sounds)")
		Core.atlas = nil
		assert.equal(reader:fromJson(region, '"duo"'), nil, "no atlas")
		Vars.headless = true
		assert.equal(reader:fromJson(sound, '"shoot"'), nil, "no sounds without a client")
	end)
	Core.atlas, Vars.headless, Log.logger = atlas, headless, logger
	if not ok then
		error(thrown, 0)
	end
end

return tests

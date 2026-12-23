--!strict
-- Rodustry: original file (GPL-3.0).
-- A whole mod in a zip, from the mods folder to a unit of it in the world. In place of upstream's GenericModTest and
-- ModTestAllure, which download a mod of a third party that has no license and whose repository is gone. This pack is
-- shaped as that one is, a zip such as GitHub makes with nothing but (H)JSON content, and asserts what ModTestAllure
-- does. Its map is empty ground rather than groundZero.
local assert = require("../../assert")
local keep = require("../../keep")
local patches = require("../../patches")
local Core = require("../../../src/core/arc/Core")
local CRC32 = require("../../../src/core/java/CRC32")
local Fi = require("../../../src/core/arc/files/Fi")
local FileSystem = require("../../../src/core/java/FileSystem")
local Groups = require("../../../src/core/gen/Groups")
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local Settings = require("../../../src/core/arc/Settings")
local Team = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars") :: any

-- A zip of texts, each stored as it is.
local function zip(files: { { string } }): buffer
	local parts, directory, at = {}, {}, 0
	for _, file in files do
		local name, text = file[1], file[2]
		local shared =
			string.pack("<I2I2I2I2I4I4I4I2I2", 0, 0, 0, 33, CRC32.of(buffer.fromstring(text)), #text, #text, #name, 0)
		local entry = "PK\3\4" .. string.pack("<I2", 20) .. shared .. name .. text
		table.insert(parts, entry)
		table.insert(
			directory,
			"PK\1\2" .. string.pack("<I2I2", 20, 20) .. shared .. string.pack("<I2I2I2I4I4", 0, 0, 0, 0, at) .. name
		)
		at += #entry
	end
	local list = table.concat(directory)
	return buffer.fromstring(
		table.concat(parts) .. list .. "PK\5\6" .. string.pack("<I2I2I2I2I4I4I2", 0, 0, #files, #files, #list, at, 0)
	)
end

local ROOT = "EmberMod-0123abc/"
local PACK = {
	{
		"mod.hjson",
		'name: "ember"\ndisplayName: "[orange]Ember"\nauthor: "Jlore Studios"\nversion: 1.2\nminGameVersion: 160\n',
	},
	{ "README.md", "Not content." },
	{ "content/items/slag-glass.hjson", 'color: "ff8800"\nhardness: 3\ncost: 1.5\nflammability: 0.2\n' },
	{ "content/liquids/tar-mist.hjson", 'color: "332211"\ntemperature: 0.7\ngas: true\n' },
	{ "content/statuses/singed.json", '{"color": "ffaa00", "damage": 0.1, "speedMultiplier": 0.8}' },
	{ "content/blocks/walls/glass-wall.hjson", "type: Wall\nhealth: 400\nrequirements: [ember-slag-glass/6]\n" },
	{
		"content/blocks/crafting/glassworks.hjson",
		"type: GenericCrafter\nsize: 2\ncraftTime: 40\nrequirements: [copper/60, lead/30]\n"
			.. "consumes: {items: [sand/2, coal/1], power: 0.5}\noutputItem: slag-glass/1\n",
	},
	{
		"content/blocks/turrets/kiln.hjson",
		"type: ItemTurret\nsize: 2\nreload: 20\nrange: 140\nrequirements: [copper/40, slag-glass/20]\nammoTypes: {\n"
			.. 'slag-glass: {speed: 3, damage: 14, lifetime: 60, status: "singed", fragBullets: 3, fragBullet: {damage: 4}}\n}\n',
	},
	{
		"content/units/0b11-cinder.hjson",
		"type: flying\nhealth: 340\nspeed: 2.2\nflying: true\nhitSize: 12\nweapons: [\n{\nname: ember-torch\nreload: 15\n"
			.. 'x: 5\nbullet: {type: "BasicBulletType", damage: 9, speed: 4, lifetime: 40, status: "singed"}\n}\n]\n'
			.. 'abilities: [{type: "RepairFieldAbility", amount: 5, reload: 60, range: 40}]\n',
	},
	{ "bundles/bundle.properties", "item.ember-slag-glass.name = Slag Glass\n" },
}

local function launched(test: () -> ()): () -> ()
	return function()
		local files, settings = FileSystem.current, Core.settings
		FileSystem.current = FileSystem.memory()
		Core.settings = Settings.new()
		Core.settings:setDataDirectory(Fi.new("data"))
		local entries = {}
		for _, file in PACK do
			table.insert(entries, { ROOT .. file[1], file[2] })
		end
		Fi.new("data/mods/test_mod.zip"):writeBytes(zip(entries))
		Core.app = MockApplication.new() :: any
		local restore = patches.launch()
		local ok, thrown = pcall(function()
			Vars.mods:loadContent()
			Vars.content:init()
			test()
		end)
		Groups.clear()
		FileSystem.current, Core.settings = files, settings
		restore()
		if not ok then
			error(thrown, 0)
		end
	end
end

return keep({ Core, Vars }, {
	-- GenericModTest.checkExistence.
	["the mod is loaded, without errors"] = launched(function()
		assert.equal(Vars.mods:list().size, 1)
		local mod = Vars.mods:list():first()
		assert.equal({ mod.name, mod.meta.displayName, mod.meta.version }, { "ember", "Ember", "1.2" })
		for _, content in mod.erroredContent do
			error(`error in file: {content.minfo.sourceFile:path()}: {content.minfo.error}`)
		end
		assert.equal(Vars.mods:hasContentErrors(), false)
	end),

	["its content is the game's, and refers to the rest of it"] = launched(function()
		local glass = Vars.content:item("ember-slag-glass")
		assert.equal(glass.localizedName, "Slag Glass")
		assert.equal({ glass.hardness, glass.cost }, { 3, 1.5 })
		assert.truthy(Vars.content:liquid("ember-tar-mist").gas)
		local wall = Vars.content:block("ember-glass-wall")
		assert.equal(wall.requirements[1].item, glass)
		assert.equal(Vars.content:block("ember-glassworks").outputItem.item, glass)
		local bullet = Vars.content:block("ember-kiln").ammoTypes:get(glass)
		assert.equal(bullet.status, Vars.content:statusEffect("ember-singed"))
		assert.equal(bullet.fragBullet.damage, 4)
	end),

	["mods imported from files of one name each keep their own"] = launched(function()
		Vars.ui = nil
		for _, name in { "ash", "brick", "cinder" } do
			local file = Fi.new(`downloads/{name}/mod pack.zip`)
			file:writeBytes(zip({ { "mod.json", `\{"name": "{name}", "minGameVersion": "160"\}` } }))
			Vars.mods:importMod(file)
		end
		local files = {}
		for _, mod in Vars.mods:list() do
			table.insert(files, `{mod.name} {mod.file:name()}`)
		end
		assert.equal(files, { "ash mod_pack.zip", "brick mod_pack1.zip", "cinder mod_pack2.zip", "ember test_mod.zip" })
	end),

	-- ModTestAllure.begin.
	["a unit of it is in the world, and alive"] = launched(function()
		local kind = Vars.content:unit("ember-0b11-cinder")
		assert.truthy(kind ~= nil, "A mod unit must be loaded.")
		assert.truthy(kind.weapons.size > 0, "A mod unit must have a weapon.")

		Vars.initWorld()
		Vars.world:loadGenerator(20, 20, function(tiles: any)
			tiles:fill()
		end)
		-- Without a core a team may have no units.
		Vars.world:tile(10, 10):setBlock(Vars.content:block("core-shard"), Team.sharded)
		local unit = kind:spawn(Team.sharded, 0, 0)
		-- check for crash
		for _ = 1, 90 do
			unit:update()
		end
		assert.truthy(unit.health > 0, "Unit must be spawned and alive.")
		assert.truthy(Groups.unit:size() > 0, "Unit must be spawned and alive.")
	end),
})

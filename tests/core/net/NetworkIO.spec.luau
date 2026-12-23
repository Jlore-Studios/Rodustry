--!strict
-- Rodustry: original file (GPL-3.0).
-- NetworkIO's worlds against Java's: what a server writes for a player who joins, and what a client makes of it, on the
-- worlds tests/savefiles.luau makes from a seed. data/upstream/vectors/save-worlds.json, from
-- tools/extract/VectorsSavesWorlds.java. What it sends of the assets is NetServer.spec's.
local serde = require("@lune/serde")
local assert = require("../../assert")
local savefiles = require("../../savefiles")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local GlobalVars = require("../../../src/core/logic/GlobalVars")
local Groups: any = require("../../../src/core/gen/Groups")
local JavaString = require("../../../src/core/java/JavaString")
local Long = require("../../../src/core/java/Long")
local NetClient = require("../../../src/core/core/NetClient") :: any
local NetworkIO = require("../../../src/core/net/NetworkIO")
local Num = require("../../../src/core/java/Num")
local Planets = require("../../../src/core/content/Planets") :: any
local Player = require("../../../src/core/entities/Player") :: any
local SaveIO = require("../../../src/core/io/SaveIO")
local Team = require("../../../src/core/game/Team") :: any
local Vars: any = require("../../../src/core/Vars")

local same = savefiles.same

local function sent(player: any): buffer
	local bytes = ByteArrayOutputStream.new()
	NetworkIO.writeWorld(player, bytes)
	return bytes:toByteArray()
end

local function digest(bytes: buffer): { any }
	return { buffer.len(bytes), serde.hash("sha256", bytes) } :: { any }
end

-- The data patches, the rules and the rest, each as its size and SHA-256.
local function parts(world: buffer): { any }
	local patches = ByteArrayOutputStream.new();
	(SaveIO.getSaveWriter() :: any):writeDataPatches(DataOutputStream.new(patches), false)
	local input = DataInputStream.new(ByteArrayInputStream.new(world))
	local first = buffer.create(patches:size())
	input:readFully(first)
	local rules = savefiles.ordered(input:readUTF())
	local rest = buffer.create(input:available())
	input:readFully(rest)
	return {
		digest(first),
		digest(buffer.fromstring(JavaString.getBytes(rules))),
		digest(rest),
	}
end

-- A scene, with a player in it for whom the world is written.
local function scene(seed: number): any
	savefiles.scene(seed)
	-- a sector's world has the campaign's research with it
	if seed % 5 == 1 then
		Vars.state.rules.sector = Planets.serpulo.sectors:get(15)
	end
	local hi, lo = Long.fromNumber(seed * 1234567890123)
	local hi1, lo1 = Long.fromNumber(-seed - 1)
	GlobalVars.rand:setState(hi, lo, hi1, lo1)
	local player = Player.create()
	player.name = "Player é " .. seed
	player.color:set(seed / 31, 0.5, 0.25, 1)
	player.admin = seed % 3 == 0
	player:setTeam(Team.all[1 + seed % 4 + 1])
	player.mouseX = Num.f32(seed * Num.f32(1.7))
	player.shooting = seed % 2 == 1
	player:add()
	if seed % 4 < 2 then
		player:setUnit(Groups.unit:index(seed % Groups.unit:size()))
	end
	return player
end

local function load(seed: number, world: buffer)
	savefiles.begin(seed)
	Vars.netClient = NetClient.new()
	Vars.player = Player.create()
	NetworkIO.loadWorld(ByteArrayInputStream.new(world))
end

return savefiles.inGame({
	["a server sends a world as Java does, and a client loads it as Java's does"] = function()
		local vectors = savefiles.vectors("worlds").worlds
		assert.equal(#vectors, 24)
		for i, row in vectors do
			local seed = i - 1
			local world = sent(scene(seed))
			assert.equal(parts(world), row.sent, `world {seed}: sent`)
			load(seed, world)
			-- Saving a sector's world keeps the sector's info in the settings, which isn't ported.
			local sector = Vars.state.rules.sector
			assert.equal(sector ~= nil, seed % 5 == 1, `world {seed}: its sector`)
			Vars.state.rules.sector = nil
			same(savefiles.written(), row.loaded, `world {seed}: loaded`)
			Vars.state.rules.sector = sector
			local p = Vars.player
			local unit = p.unit
			local bits = buffer.create(4)
			buffer.writef32(bits, 0, p.mouseX)
			assert.equal(
				table.concat({
					p.id,
					p.name,
					p.color:toString(),
					tostring(p.admin),
					p.team.id,
					tostring(p.shooting),
					buffer.readi32(bits, 0),
					if unit == nil then "none" else `{unit.id} {unit.type:toString()}`,
					tostring(p:isAdded()),
				}, " "),
				row.player,
				`world {seed}: the player`
			)
			local used = 0
			for id = 0, 1999 do
				if Vars.netClient:isEntityUsed(id) then
					used += 1
				end
			end
			assert.equal(used, row.used, `world {seed}: the ids that are used`)
			assert.equal(parts(sent(p)), row.again, `world {seed}: sent again`)
			Vars.netClient, Vars.player = nil, nil
		end
	end,

	["a world that is cut short throws as in Java"] = function()
		local vectors = savefiles.vectors("worlds").cut
		assert.equal(#vectors, 40)
		for i, row in vectors do
			local world = sent(scene(row[1]))
			local short = buffer.create(row[2])
			buffer.copy(short, 0, world, 0, row[2])
			local ok, thrown = pcall(load, row[1], short)
			assert.equal(if ok then "null" else savefiles.causes(thrown), row[3], `{i}: world {row[1]}, {row[2]} bytes`)
			assert.equal(Vars.content.temporaryMapper, nil, `{i}: the mapper is gone`)
			Vars.netClient, Vars.player = nil, nil
		end
	end,
})

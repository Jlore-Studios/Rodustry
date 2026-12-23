--!strict
-- Rodustry: original file (GPL-3.0).
-- Every save revision of the payload, unit and campaign blocks, against Java (data/upstream/vectors/payloadrevisions.json,
-- tools/extract/VectorsPayloads.java): a block's version is Java's, and a building that reads a save at any revision up to
-- it holds what Java's then writes, with as many bytes left. The saves of a running world are PayloadSaves', UnitSaves' and
-- CampaignSaves'.

local Building = require("../../../../../src/core/entities/Building")
local ByteArrayInputStream = require("../../../../../src/core/java/ByteArrayInputStream")
local DataInputStream = require("../../../../../src/core/java/DataInputStream")
local Reads = require("../../../../../src/core/arc/util/io/Reads")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Team = require("../../../../../src/core/game/Team")
local UnitAssembler = require("../../../../../src/core/world/blocks/units/UnitAssembler")
local assert = require("../../../../assert")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local longhex = require("../../../../longhex")
local payloadreplay = require("../../../../payloadreplay")

local tests: { [string]: () -> () } = {}
for _, case in json.decode(fs.readFile("data/upstream/vectors/payloadrevisions.json"), { null = "null" }).blocks do
	local name, version, bytes, reads = case[1], case[2], case[3], case[4]
	tests[`{name} reads every revision up to {version}`] = function()
		payloadreplay.launchedFor(function()
			local kind = payloadreplay.block(name)
			for i, java in reads do
				local build = kind:newBuilding():create(kind, Team.sharded)
				assert.equal(build:version(), version)
				local input = ByteArrayInputStream.new(longhex.hexToBytes(bytes))
				build:readAll(Reads.new(DataInputStream.new(input)), i - 1)
				assert.equal(input:available(), java[2], `bytes left at revision {i - 1}`)
				assert.equal(payloadreplay.hexOf(build), java[1], `revision {i - 1}`)
				if Building.instanceOf(build, UnitAssembler.UnitAssemblerBuild) then
					-- The ids are looked up once it updates. With the drones there, it saves what Java's did.
					assert.equal(build.readUnits.size, #java[3])
					for j, id in java[3] do
						assert.equal(build.readUnits:get(j - 1), id)
					end
					if i - 1 == version then
						build.units = Seq.with({ id = java[3][1] })
						assert.equal(payloadreplay.hexOf(build), bytes)
					end
				end
			end
		end)
	end
end
return tests

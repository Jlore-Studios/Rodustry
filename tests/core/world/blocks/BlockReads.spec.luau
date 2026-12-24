--!strict
-- Rodustry: original file (GPL-3.0).
-- What every block with a building reads of a save, at every revision up to its own, against Java
-- (data/upstream/vectors/blockreads.json, tools/extract/VectorsBlockcheck.java): the same made-up bytes for both. Either both
-- read as many of them and write the same afterwards, or both refuse them. PayloadRevisions.spec and LogicBuilds.spec have
-- real saves of theirs, and LogicBuilds.spec has the processors, which aren't among these.
local ByteArrayInputStream = require("../../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../../src/core/java/ByteArrayOutputStream")
local DataInputStream = require("../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../src/core/java/DataOutputStream")
local Reads = require("../../../../src/core/arc/util/io/Reads")
local Team = require("../../../../src/core/game/Team")
local Writes = require("../../../../src/core/arc/util/io/Writes")
local assert = require("../../../assert")
local fs = require("@lune/fs")
local json = require("../../../../tools/json")
local longhex = require("../../../longhex")
local payloadreplay = require("../../../payloadreplay")

-- VectorsBlockcheck's.
local LENGTH, TRIES = 400, 6
local function made(seed: number): buffer
	local out = buffer.create(LENGTH)
	for i = 0, LENGTH - 1 do
		seed = seed * 16807 % 2147483647
		local kind, rest = seed % 100, seed // 100
		buffer.writeu8(
			out,
			i,
			if kind < 55 then 0 elseif kind < 85 then rest % 5 elseif kind < 90 then 255 else rest % 256
		)
	end
	return out
end

-- Java keeps a plan that lies outside of the map as a null among the others, and throws once it writes it. Here it is left
-- out. (There is no map here at all.)
local LEAVES_OUT = { ["build-tower"] = true }

return {
	["every block reads every revision of its saves as Java does"] = function()
		local blocks = json.decode(fs.readFile("data/upstream/vectors/blockreads.json"), { null = false })
		assert.equal(#blocks > 250, true)
		payloadreplay.launchedFor(function()
			local differ = {}
			for _, row in blocks do
				local name, version, rows = row[1], row[2], row[3]
				local kind = payloadreplay.block(name)
				assert.equal(#rows, (version + 1) * TRIES)
				for i, java in rows do
					local revision, n = (i - 1) // TRIES, (i - 1) % TRIES
					local build: any = kind:newBuilding():create(kind, Team.sharded)
					assert.equal(build:version(), version, name)
					local input = ByteArrayInputStream.new(made(kind.id * 1000 + revision * 10 + n + 1))
					local ok, ours = pcall(function(): string
						build:read(Reads.new(DataInputStream.new(input)), revision)
						local output = ByteArrayOutputStream.new()
						build:write(Writes.new(DataOutputStream.new(output)))
						return `{input:available()} {longhex.bytesToHex(output:toByteArray())}`
					end)
					local theirs = if java then `{java[1]} {java[2]}` else nil
					if (if ok then ours else nil) ~= theirs and not (theirs == nil and LEAVES_OUT[name]) then
						table.insert(differ, `{name}, revision {revision}: {theirs or "refused"} in Java, {ours}`)
					end
				end
			end
			assert.equal(table.concat(differ, "\n"), "")
		end)
	end,
}

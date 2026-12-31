--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign that is written beside the game (World.captureCampaign with true) is of one tick, sector, research and every other sector: to the byte
-- what saveCampaign() gives in the tick in which its writing ends. core/io/SaveMoment.spec has a base at work, for the sector alone.
local Api = require("../../src/api")
local ContentType: any = require("../../src/core/ctype/ContentType")
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local Vars: any = require("../../src/core/Vars")
local Zlib = require("../../src/core/java/Zlib")
local assert = require("../assert")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")

local closing = hostcampaign.closing

return keep({ Core, Vars, FileSystem }, {
	["a campaign with a sector that was left just before is of one tick, too, and nothing rests while that is taken"] = closing(
		function()
			local world = hostcampaign.twoBases()
			local other = Vars.content:getByName(ContentType.sector, "groundZero").sector.save
			assert.truthy(other ~= nil, "the sector that isn't played")
			-- As a launch leaves it: its file is still the one before, and what it is now isn't deflated yet.
			local left = Zlib.inflate(other.file:readBytes())
			-- Lune can't load a module in a thread of the spec's own.
			world:captureCampaign(true)()

			-- when: how many long steps come before the sector is left (0: it was already).
			for _, when in { 0, 1, 2 } do
				other.raw = if when == 0 then left else nil
				local finish: any = nil
				local longs, rests, late = 0, 0, false
				local thread = coroutine.create(function()
					finish = world:captureCampaign(true)
				end)
				Api.setRest(function(long: boolean?)
					if coroutine.running() == thread then
						longs += if long then 1 else 0
						late = late or (long == true and longs == when)
						coroutine.yield()
					end
				end)
				local ok, err = true, nil :: any
				while ok and coroutine.status(thread) ~= "dead" do
					ok, err = coroutine.resume(thread)
					if coroutine.status(thread) ~= "dead" then
						rests += 1
						if late then
							late, other.raw = false, left
						end
						world:step(1)
					end
				end
				Api.setRest(nil)
				assert.truthy(ok, tostring(err))
				assert.truthy(rests > 5, `{rests}`)
				assert.equal(other.raw, nil, "it is in its file")
				local now = world:saveCampaign()
				assert.truthy(buffer.tostring(finish()) == buffer.tostring(now), `left after {when} steps`)
			end
		end
	),
})

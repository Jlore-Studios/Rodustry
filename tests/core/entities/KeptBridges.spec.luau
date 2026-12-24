--!strict
-- Rodustry: original file (GPL-3.0).
-- What a bridge keeps of its links (ItemBridge's checkLinks) is never out of date: a world whose bridges come, go, are replaced, are
-- linked elsewhere, change their team, are read from a save or a server and are patched goes as one does whose bridges look again
-- in each update, as upstream's do.
local assert = require("../../assert")
local keep = require("../../keep")
local Api = require("../../../src/api")
local ByteArrayInputStream: any = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream: any = require("../../../src/core/java/ByteArrayOutputStream")
local DataInputStream: any = require("../../../src/core/java/DataInputStream")
local DataOutputStream: any = require("../../../src/core/java/DataOutputStream")
local DataPatcher: any = require("../../../src/core/mod/DataPatcher")
local Groups: any = require("../../../src/core/gen/Groups")
local ItemBridge: any = require("../../../src/core/world/blocks/distribution/ItemBridge")
local Reads: any = require("../../../src/core/arc/util/io/Reads")
local PatchAsset: any = require("../../../src/core/mod/data/PatchAsset")
local Seq: any = require("../../../src/core/arc/struct/Seq")
local Team: any = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")
local Writes: any = require("../../../src/core/arc/util/io/Writes")

-- A patch as a world has it while it runs. It gives what takes it back.
local function patch(text: string): () -> ()
	local patcher, asset = DataPatcher.new(), PatchAsset.new(text)
	patcher:apply(Seq.with(asset), Seq.new(), false)
	assert.equal(asset.warnings.size, 0, asset.warnings:toString())
	return function()
		patcher:unapply(false)
	end
end

-- With `ends`, the last is of that kind, which the others lead to as theirs links to any: it strikes them off each time, and they put
-- themselves back.
local function play(name: string, keeps: boolean, ends: string?): { string }
	local liquid = name == "bridge-conduit"
	local source, store = if liquid then "liquid-source" else "item-source", if liquid then "liquid-tank" else "vault"
	local blocks: { any } = { { block = "core-shard", x = 40, y = 40, team = "sharded" } }
	local function place(block: string, x: number, y: number)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded" })
	end
	place(source, 9, 10)
	place(name, 10, 10)
	place(name, 13, 10)
	place(ends or name, 16, 10)
	-- the last gives them nothing while a bridge leads there from their side
	local side = if liquid then "liquid-void" else "item-void"
	place(side, 15, 10)
	place(side, 16, 11)
	-- a second way into the last
	place(source, 16, 14)
	place(name, 16, 13)
	place(store, 18, 10)
	place(store, 13, 7)
	place("power-source", 20, 13)
	local world = Api.createWorld({
		map = { width = 50, height = 50, blocks = blocks } :: any,
		mode = "sandbox",
		seed = 5,
	})
	local lines = {}
	local block = Vars.content:block(name)
	local sameType = block.linkSameType
	local back: any = nil
	block.linkSameType = ends == nil
	-- Each class may have a copy of its own.
	local own: { [any]: any } = {}
	local function without()
		for _, build in Groups.build do
			local class = getmetatable(build)
			if own[class] == nil and ItemBridge.instanceOf(build.block) then
				own[class] = rawget(class, "updateTile") or false
				local update = class.updateTile
				class.updateTile = function(self: any)
					self.linksAt = -1
					self:proximityChanged()
					update(self)
				end
			end
		end
	end
	local ok, err = pcall(function()
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		local function set(what: string, x: number, y: number)
			Vars.world:tile(x, y):setNet(Vars.content:block(what), Team.sharded, 0)
		end
		local function link(x: number, y: number, tox: number, toy: number)
			at(x, y):configured(nil, at(tox, toy):pos())
		end
		local what = if liquid then Vars.content:liquid("water") else Vars.content:item("copper")
		at(9, 10):configured(nil, what)
		at(16, 14):configured(nil, what)
		local alone: any, fed: any = nil, nil
		local function bytes(build: any): any
			local stream = ByteArrayOutputStream.new()
			build:writeSync(Writes.new(DataOutputStream.new(stream)))
			return stream:toByteArray()
		end
		local function receive(build: any, sent: any)
			build.incoming:clear()
			build:readSync(Reads.new(DataInputStream.new(ByteArrayInputStream.new(sent))), build:version())
		end
		for tick = 1, 420 do
			if tick == 5 then
				-- a server's bytes of the last, before anything led there
				alone = bytes(at(16, 10))
				link(10, 10, 13, 10)
				link(13, 10, 16, 10)
				link(16, 13, 16, 10)
			elseif tick == 50 then
				fed = bytes(at(16, 10))
			elseif tick == 60 then
				at(13, 10).tile:remove()
			elseif tick == 80 then
				-- the first still leads there, and it leads nowhere
				set(name, 13, 10)
			elseif tick == 110 then
				link(13, 10, 16, 10)
			elseif tick == 130 then
				set("copper-wall", 13, 10)
			elseif tick == 150 then
				set(name, 13, 10)
				link(13, 10, 16, 10)
			elseif tick == 180 then
				at(16, 10):changeTeam(Team.crux)
			elseif tick == 200 then
				at(16, 10):changeTeam(Team.sharded)
			elseif tick == 220 then
				-- two that lead to each other
				link(16, 10, 13, 10)
			elseif tick == 230 or tick == 320 then
				at(13, 10):configured(nil, -1)
			elseif tick == 250 then
				at(16, 10):configured(nil, -1)
				link(13, 10, 16, 10)
			elseif tick == 280 then
				local saved = world:save()
				world:close()
				world = Api.loadWorld(saved, { seed = 5 })
				block = Vars.content:block(name)
			elseif tick == 310 then
				receive(at(16, 10), alone)
			elseif tick == 330 then
				-- a server tells of a link before the bridge itself could
				link(13, 10, 16, 10)
				receive(at(16, 10), fed)
			elseif tick == 340 then
				-- they are too far from each other
				back = patch(`\{"block": \{"{name}": \{"range": 2}}}`)
			elseif tick == 360 then
				back()
				back = nil
			elseif tick == 390 then
				at(18, 10).tile:remove()
				set(store, 16, 8)
			end
			-- power for each that needs it
			local power = at(20, 13)
			for _, build in Groups.build do
				if build.block.consumesPower and not power.power.links:contains(build:pos()) then
					power:configured(nil, build:pos())
				end
			end
			if not keeps then
				without()
			end
			world:step()
			local line = { if tick % 10 == 0 then world:hash() else "" }
			for _, build in Groups.build do
				if ItemBridge.instanceOf(build.block) then
					local incoming = {}
					for i = 0, build.incoming.size - 1 do
						incoming[i + 1] = tostring(build.incoming:get(i))
					end
					local held = if liquid then build.liquids:get(build.liquids:current()) else build.items:total()
					table.insert(
						line,
						`{build.tile.x} {build.tile.y} {build.hadValidLink} {build.link} from {table.concat(
							incoming,
							" "
						)}: {held} {build.cdump}`
					)
				end
			end
			lines[tick] = table.concat(line, "\n")
		end
	end)
	for class, method in own do
		class.updateTile = method or nil
	end
	if back ~= nil then
		back()
	end
	block.linkSameType = sameType
	world:close()
	assert.truthy(ok, err)
	return lines
end

local tests: { [string]: () -> () } = {}
local function held(name: string, ends: string?)
	tests[`{name}s lead {if ends then `to a {ends}` else "on"} as they would if they looked in each update`] = function()
		local asked, kept = play(name, false, ends), play(name, true, ends)
		for tick, line in asked do
			assert.equal(kept[tick], line, `after {tick} ticks`)
		end
	end
end
held("bridge-conveyor")
held("phase-conveyor")
held("bridge-conduit")
held("phase-conveyor", "bridge-conveyor")
return keep({ ItemBridge, Vars }, tests)

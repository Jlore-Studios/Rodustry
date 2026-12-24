--!strict
-- Rodustry: original file (GPL-3.0).
-- What a campaign's owner asks of the server besides building (docs/API.md, "The campaign"), at random: they research, launch and go
-- elsewhere, now and then with a loadout and cargo of their own, send what their launch pads take, set the planet's rules, name sectors,
-- give some up, and look at the map. Much of it can't be, and is refused. It goes over the wire as the client's screens send it.
local owner = {}

local DIFFICULTIES = { "easy", "normal", "hard", "eradication" }
local RULES = { "fog", "hideSpawns", "sectorInvasion", "randomWaveAI", "rtsAI", "clearSectorOnLose", "pauseDisabled" }
local ICONS: { any } = { "star", "none of them", { block = "duo" }, { item = "copper" }, { unit = "dagger" } }

-- Asks for one thing. Returns what it was, or nil if it made no sense.
function owner.act(self: any): string?
	local seat = self.seats[1]
	if not seat.client.playing() then
		return nil
	end
	local server = self.server
	local Vars = server.Vars
	local here = Vars.state:getSector()
	if here == nil then
		return nil
	end
	local function part(most: number): number
		return self:part(most)
	end
	local function plain(sector: any): any
		return { planet = sector.planet.name, id = sector.id }
	end
	-- One that has been played, a neighbor, a preset's, or any.
	local function sector(): any
		local how, all = part(4), here.planet.sectors
		if how == 0 then
			local played = {}
			for _, one in all do
				if one.save ~= nil then
					table.insert(played, one)
				end
			end
			return plain(if #played == 0 then here else played[1 + part(#played)])
		elseif how == 1 then
			local near = here:near()
			return plain(if near.size == 0 then here else near:get(part(near.size)))
		elseif how == 2 then
			local presets = Vars.content:sectors()
			return presets:get(part(presets.size)).name
		end
		return plain(all:get(part(all.size)))
	end
	-- One of the team's buildings of a kind, by its tile. If there's none, the server puts one down by a core, with what it needs
	-- to work: an accelerator would take hours to charge.
	local function building(...: string): any
		local core = Vars.state.rules.defaultTeam:core()
		if core ~= nil and part(4) == 0 then
			local names = { ... }
			local block = Vars.content:block(names[1 + part(#names)])
			for _ = 1, 300 do
				local x, y = core.tile.x + part(80) - 40, core.tile.y + part(80) - 40
				if self.load("src/core/world/Build").validPlace(block, core.team, x, y, 0, false) then
					local tile = Vars.world:tile(x, y)
					tile:setNet(block, core.team, 0)
					local build = tile.build
					if block.name == "interplanetary-accelerator" then
						build.canLaunch = function(): boolean
							return true
						end
					elseif block.name ~= "launch-pad" then
						build:configureAny(Vars.content:items():get(part(Vars.content:items().size)))
					end
					break
				end
			end
		end
		local found = {}
		for _, build in server.Groups.build do
			if build.team == Vars.state.rules.defaultTeam and table.find({ ... }, build.block.name) ~= nil then
				table.insert(found, { x = build.tile.x, y = build.tile.y })
			end
		end
		return if #found == 0 then nil else found[1 + part(#found)]
	end

	local intent: any
	local which = part(40)
	if which < 12 then
		local blocks = Vars.content:blocks()
		local block = blocks:get(part(blocks.size))
		for _ = 1, 20 do
			if block.techNode ~= nil and block:locked() then
				break
			end
			block = blocks:get(part(blocks.size))
		end
		intent = { type = "research", content = block.name }
	elseif which < 14 then
		intent = { type = "playSector", sector = sector() }
		if part(2) == 0 then
			intent.loadout = if part(2) == 0 then "core-foundation" else "core-shard"
			intent.items = { copper = part(3000), lead = part(500) }
		end
	elseif which < 19 then
		intent = {
			type = "launchPadDestination",
			build = building("launch-pad", "advanced-launch-pad"),
			sector = sector(),
		}
	elseif which < 22 then
		intent = { type = "redirectExports", build = building("landing-pad") }
	elseif which < 25 then
		intent = { type = "accelerate", build = building("interplanetary-accelerator"), sector = sector() }
	elseif which < 26 then
		intent = { type = "abandonSector", sector = sector() }
	elseif which < 28 then
		intent = { type = "renameSector", sector = sector(), name = `Base {part(100)}` }
	elseif which < 31 then
		intent = { type = "sectorIcon", sector = sector(), icon = ICONS[part(#ICONS + 1) + 1] }
	elseif which < 33 then
		intent = { type = "lookAtMap" }
	elseif which < 35 then
		intent = { type = "skipWave" }
	else
		intent = { type = "campaignRules", difficulty = if part(2) == 0 then DIFFICULTIES[1 + part(4)] else nil }
		intent[RULES[1 + part(#RULES)]] = part(2) == 0
	end
	seat.machine.link:send(intent)
	return intent.type
end

return owner

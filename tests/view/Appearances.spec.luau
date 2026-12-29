--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's end of the appearances (src/view/Appearances) in a game that the port's own renderer draws: what each unit,
-- building and name of a player's is marked with in the draw list.
local Appearances = require("../../src/view/Appearances")
local Core: any = require("../../src/core/arc/Core")
local Color = require("../../src/core/arc/graphics/Color")
local DrawList = require("../../src/view/DrawList")
local EventType = require("../../src/core/game/EventType")
local Events = require("../../src/core/arc/Events")
local Fonts: any = require("../../src/core/ui/Fonts")
local Icon: any = require("../../src/core/gen/Icon")
local Layer = require("../../src/core/graphics/Layer")
local NameStyles = require("../../src/net/NameStyles")
local Paints = require("../../src/view/Paints")
local Skins = require("../../src/net/Skins")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local gamefonts = require("../gamefonts")
local keep = require("../keep")

type Scene = {
	appearances: Appearances.Appearances,
	say: (text: string) -> (),
	-- A frame, by the skin or name style of its draws, the names of their sprites, the kept lists' too.
	frame: () -> { [string]: { [string]: boolean } },
	-- A frame, by the names of the sprites that a paint shows.
	painted: () -> { [string]: boolean },
	letters: () -> { [string]: number },
	-- And the colors of the letters, in their order.
	colors: () -> { string },
	-- And where each begins and ends, after colors().
	lefts: { number },
	rights: { number },
}

local function with(fn: (scene: Scene) -> (), styles: any?, paints: any?)
	local busy = busyworld.new(0, 1280, 720)
	local outline = Fonts.outline
	local ok, why = pcall(function()
		Fonts.outline = gamefonts.font("outline", gamefonts.world())
		-- As the game's interface has it.
		Fonts.outline:getData().markupEnabled = true
		local handler: any = nil
		local appearances = Appearances.listen({
			addPacketHandler = function(_: any, _type: string, given: any)
				handler = given
			end,
		}, styles, paints)
		local function gather(list: any, each: (list: any, i: number) -> ())
			for i = 0, list.count - 1 do
				local kind = list:kind(i)
				if kind == list.CALL and list:source(i).name == "list" then
					gather(list:source(i).list, each)
				elseif kind == list.SPRITE or kind == list.QUAD then
					each(list, i)
				end
			end
		end
		local function draw(each: (list: any, i: number) -> ())
			busy.list:begin()
			appearances:update()
			busyworld.frame(busy, 56 * 8, 30 * 8, 4)
			gather(busy.list, each)
			assert.equal(DrawList.who, nil)
		end
		local lefts: { number }, rights: { number } = {}, {}
		fn({
			lefts = lefts,
			rights = rights,
			appearances = appearances,
			say = handler,
			frame = function()
				local out: { [string]: { [string]: boolean } } = {}
				draw(function(list, i)
					local look = list:look(i)
					if look ~= nil and look.skin ~= nil then
						out[look.skin] = out[look.skin] or {}
						out[look.skin][list:source(i).name] = true
					end
				end)
				return out
			end,
			painted = function()
				local out: { [string]: boolean } = {}
				draw(function(list, i)
					local texture = list:source(i)
					if texture ~= nil and texture.object ~= nil then
						out[texture.name] = true
					end
				end)
				return out
			end,
			colors = function()
				local out: { string } = {}
				table.clear(lefts)
				table.clear(rights)
				draw(function(list, i)
					if list:layer(i) >= Layer.playerName and list:source(i) == Fonts.outline:getRegion().texture then
						local x, _, color = list:corner(i, 0)
						table.insert(lefts, x)
						table.insert(rights, (list:corner(i, 2)))
						table.insert(
							out,
							string.format(
								"%02x%02x%02x",
								bit32.band(color, 255),
								bit32.extract(color, 8, 8),
								bit32.extract(color, 16, 8)
							)
						)
					end
				end)
				return out
			end,
			letters = function()
				local out = {}
				draw(function(list, i)
					local look = list:look(i)
					if list:layer(i) >= Layer.playerName and list:source(i) == Fonts.outline:getRegion().texture then
						local style = if look ~= nil then look.nameStyle or "none" else "none"
						out[style] = (out[style] or 0) + 1
					end
				end)
				return out
			end,
		} :: any)
	end)
	Fonts.outline = outline
	busy.close()
	if not ok then
		error(why, 0)
	end
end

return keep({ Core, Vars, Fonts }, {
	["a unit's and a building's sprites have their looks, those drawn once and kept too"] = function()
		with(function(scene)
			assert.equal(scene.frame(), {})
			local unit = Vars.content:unit("dagger"):spawn(Team.sharded, 52 * 8, 30 * 8)
			-- A turret, and a wall, whose chunk is kept.
			local wall = Vars.world:build(60, 30)
			assert.truthy(wall.block.drawCached and not Vars.world:build(57, 32).block.drawCached)
			scene.frame()
			scene.say(`U {unit.id}\tgold\t\nB 57 32\twood\t\nB 60 30\tstone\t`)
			local seen = scene.frame()
			assert.truthy(seen.gold["dagger"] and seen.gold["dagger-base"] and seen.gold["dagger-leg"])
			assert.equal(seen.gold["duo"], nil)
			assert.truthy(seen.wood["duo"])
			assert.truthy(seen.stone["titanium-wall"])
			assert.equal(seen.stone["copper-wall"], nil)
			assert.equal(scene.frame(), seen)
			-- Another, none, and one that is gone.
			scene.say(`B 57 32\t\t\nB 60 30\tmoss\t`)
			unit:remove()
			seen = scene.frame()
			assert.equal({ seen.gold, seen.wood, seen.stone }, {})
			assert.truthy(seen.moss["titanium-wall"])
			assert.equal(rawget(unit, "draw"), nil)
			-- What is said before it is there waits for it.
			scene.say(`U {unit.id + 1000}\tlater\t`)
			assert.equal(scene.frame().later, nil)
			Events.fire(EventType.ResetEvent.new())
			assert.equal(scene.frame(), {})
			assert.equal(rawget(wall, "drawCached"), nil)
		end)
	end,

	["a skin that the client paints is on a unit's and a building's own sprites, as soon as it is painted"] = function()
		local waits: { () -> () } = {}
		local paints = Paints.new(
			Skins.check({ red = { colors = { "400000", "ff0000" } } }),
			function(_region: any, ready: (any) -> ())
				table.insert(waits, function()
					ready({ data = buffer.create(4), width = 1, height = 1 })
				end)
			end,
			function(_width: number, _height: number, _data: buffer, ready: (any) -> ())
				ready({})
			end
		)
		with(function(scene)
			local unit = Vars.content:unit("dagger"):spawn(Team.sharded, 52 * 8, 30 * 8)
			local wall = Vars.world:build(60, 30)
			scene.frame()
			scene.say(`U {unit.id}\tred\t\nB 57 32\tred\t\nB 60 30\tred\t`)
			assert.equal(scene.painted(), {})
			assert.truthy(unit.paint ~= nil and rawget(unit, "draw") == nil)
			while #waits > 0 do
				(table.remove(waits) :: any)()
			end
			local seen = scene.painted()
			for _, name in { "dagger", "dagger-base", "dagger-leg", "duo", "titanium-wall" } do
				assert.truthy(seen[name], name)
			end
			assert.equal(seen["dagger-cell"], nil)
			-- No renderer hears of it.
			assert.equal(scene.frame(), {})
			scene.say(`U {unit.id}\t\t\nB 57 32\t\t\nB 60 30\t\t`)
			assert.equal(scene.painted(), {})
			assert.equal({ unit.paint, rawget(wall, "drawCached") }, {})
			-- A player's own skin is on the unit that they are, and a skin that nobody paints is the renderer's.
			scene.say(`U {unit.id}\tgold\t`)
			assert.truthy(scene.frame().gold["dagger"])
			assert.equal(unit.paint, nil)
			scene.say(`U {unit.id}\tred\t`)
			assert.truthy(scene.painted()["dagger"])
			assert.equal(scene.frame(), {})
		end, nil, paints)
	end,

	["a name is in its player's style, and what they say isn't"] = function()
		with(function(scene)
			local Player: any = require("../../src/core/entities/Player")
			local player = Player.create()
			player.name, player.color = "Ana", Color.new(1, 0, 0, 1)
			player:setTeam(Team.sharded)
			player:add()
			local unit = Vars.content:unit("dagger"):spawn(Team.sharded, 52 * 8, 30 * 8)
			player:setUnit(unit)
			player:set(unit.x, unit.y)
			assert.equal(scene.letters(), { none = 3 })
			scene.say(`P {player.id}\tgold\troyal`)
			assert.equal(scene.letters(), { royal = 3 })
			player.lastText, player.textFadeTime = "Ana", 1
			local settings = Core.settings
			Core.settings = setmetatable({
				getBool = function(_: any, name: string, default: any): any
					return name == "playerchat" or settings:getBool(name, default)
				end,
			}, { __index = settings }) :: any
			local letters = scene.letters()
			Core.settings = settings
			assert.equal(letters, { royal = 3, none = 3 })
			assert.equal(rawget(Fonts.outline, "draw"), nil)

			-- Their unit has their skin, unless it has its own. Their name has its style, unless they have theirs.
			assert.truthy(scene.frame().gold["dagger"])
			scene.say(`U {unit.id}\twood\tplain`)
			local seen = scene.frame()
			assert.truthy(seen.wood["dagger"])
			assert.truthy(seen.gold == nil or not seen.gold["dagger"])
			assert.equal(scene.letters().royal, 3)
			scene.say(`P {player.id}\tgold\t`)
			assert.equal(scene.letters().plain, 3)
			player:remove()
			scene.frame()
			assert.equal(scene.appearances:of(player), nil)
		end)
	end,

	["a name in a style that the server has said is in its colors"] = function()
		local styles = NameStyles.check({
			fire = { colors = { "ff0000", "ffff00" } },
			wave = { colors = { "ff0000", "ffff00", "00ffff" }, moves = 3 },
		})
		with(function(scene)
			local Player: any = require("../../src/core/entities/Player")
			local player = Player.create()
			player.name, player.color = "Ana", Color.new(0, 1, 0, 1)
			player:setTeam(Team.sharded)
			player:add()
			local unit = Vars.content:unit("dagger"):spawn(Team.sharded, 52 * 8, 30 * 8)
			player:setUnit(unit)
			player:set(unit.x, unit.y)
			assert.equal(scene.colors(), { "00ff00", "00ff00", "00ff00" })
			assert.equal(scene.appearances:named(player), nil)
			scene.say(`P {player.id}\tgold\tfire`)
			assert.equal(scene.colors(), NameStyles.colors(styles.fire, 3))
			assert.equal((scene.appearances:named(player) :: any)(), NameStyles.markup("Ana", styles.fire))
			-- What they say is in no style.
			player.lastText, player.textFadeTime = "Hi", 1
			local settings = Core.settings
			Core.settings = setmetatable({
				getBool = function(_: any, name: string, default: any): any
					return name == "playerchat" or settings:getBool(name, default)
				end,
			}, { __index = settings }) :: any
			local said = scene.colors()
			Core.settings = settings
			player.textFadeTime = 0
			assert.equal({ #said, said[4], said[5] } :: { any }, { 5, "ffffff", "ffffff" } :: { any })
			assert.equal(rawget(Fonts.outline, "draw"), nil)
			-- Another name.
			player.name = "Bo"
			assert.equal(scene.colors(), NameStyles.colors(styles.fire, 2))
			player.name = "Ana"

			-- One that moves is where the time has it.
			local before = Time.globalTime
			scene.say(`P {player.id}\tgold\twave`)
			for _, seconds in { 0, 1, 1.5, 3 } do
				Time.globalTime = seconds * 60
				assert.equal(scene.colors(), NameStyles.colors(styles.wave, 3, seconds))
			end
			Time.globalTime = before
			-- A style that there isn't, and none.
			scene.say(`P {player.id}\tgold\tother`)
			assert.equal(scene.colors(), { "00ff00", "00ff00", "00ff00" })
			assert.equal(scene.appearances:named(player), nil)
			scene.say(`P {player.id}\t\t`)
			assert.equal(scene.colors(), { "00ff00", "00ff00", "00ff00" })
			assert.equal(rawget(player, "drawName"), nil)
			-- Their unit's.
			scene.say(`U {unit.id}\t\tfire`)
			assert.equal(scene.colors(), NameStyles.colors(styles.fire, 3))
			-- One who only watches has no unit, and their name in the list has it all the same.
			scene.say(`P {player.id}\t\twave`)
			player:clearUnit()
			player:setTeam(Team.derelict)
			assert.equal(scene.colors(), {})
			assert.equal((scene.appearances:named(player) :: any)(), NameStyles.markup("Ana", styles.wave, before / 60))
		end, styles)
	end,

	["a title is behind the name, where there is room"] = function()
		with(function(scene)
			local Player: any = require("../../src/core/entities/Player")
			local function enter(name: string, x: number): any
				local player = Player.create()
				player.name, player.color = name, Color.new(0, 1, 0, 1)
				player:setTeam(Team.sharded)
				player:add()
				local unit = Vars.content:unit("dagger"):spawn(Team.sharded, x, 30 * 8)
				player:setUnit(unit)
				player:set(unit.x, unit.y)
				return player
			end
			local function move(player: any, x: number, y: number?)
				player.unit:set(x, y or 30 * 8)
				player:set(x, y or 30 * 8)
			end
			local G, T = "00ff00", "bfbfbf"
			local ana = enter("Ana", 52 * 8)
			assert.equal(scene.colors(), { G, G, G })
			local plain = table.clone(scene.lefts)
			assert.equal(scene.appearances:titled(ana), nil)
			scene.say(`P {ana.id}\t\t\tVIP`)
			assert.equal(scene.colors(), { G, G, G, T, T, T })
			assert.equal(scene.appearances:titled(ana), "[#bfbfbf]VIP[]")
			-- The name is where it was, and an admin's sign is between the two.
			assert.equal({ table.unpack(scene.lefts, 1, 3) }, plain)
			local from = scene.lefts[4]
			local gap = from - scene.rights[3]
			assert.truthy(gap > 0 and gap < 5, `{gap}`)
			-- How far it goes to the right of the unit.
			local need = scene.rights[6] - 52 * 8
			local sign = Icon.adminSmall
			Icon.adminSmall = {
				getRegion = function(): any
					return Core.atlas:white()
				end,
			}
			ana.admin = true
			scene.colors()
			Icon.adminSmall, ana.admin = sign, false
			assert.near(scene.lefts[4], from + 3.5, 1e-3)
			-- Another one, whose brackets are no color.
			scene.say(`P {ana.id}\t\t\t[red]`)
			assert.equal(scene.colors(), { G, G, G, T, T, T, T, T })

			-- The view goes to 56 * 8 + 160.
			scene.say(`P {ana.id}\t\t\tVIP`)
			move(ana, 56 * 8 + 160 - need - 3)
			assert.equal(#scene.colors(), 6)
			assert.truthy(scene.rights[6] > 56 * 8 + 160 - 4)
			move(ana, 56 * 8 + 160 - need + 1)
			assert.equal(#scene.colors(), 3)

			-- Another name in its place, below it, and to the left.
			move(ana, 52 * 8)
			local bo = enter("Bo", 52 * 8 + need)
			scene.say(`P {bo.id}\t\t\tX`)
			local function shown(): string
				return table.concat(scene.colors(), " ")
			end
			local boAlone, both = `{G} {G} {T}`, `{G} {G} {G} {T} {T} {T}`
			local seen = shown()
			assert.truthy(seen == `{G} {G} {G} {boAlone}` or seen == `{boAlone} {G} {G} {G}`, seen)
			-- One in the fog, whose name isn't drawn either, isn't told of by it.
			bo.unit.inFogTo = function(): boolean
				return true
			end
			assert.equal(scene.colors(), { G, G, G, T, T, T })
			bo.unit.inFogTo = nil
			move(bo, 52 * 8 + need, 30 * 8 + 12)
			seen = shown()
			assert.truthy(seen == `{both} {boAlone}` or seen == `{boAlone} {both}`, seen)
			move(bo, 52 * 8 - 40)
			seen = shown()
			assert.truthy(seen == `{both} {boAlone}` or seen == `{boAlone} {both}`, seen)
			scene.say(`P {ana.id}\t\t\nP {bo.id}\t\t`)
			assert.equal(#scene.colors(), 5)
			assert.equal(rawget(ana, "drawName"), nil)
		end)
	end,
})

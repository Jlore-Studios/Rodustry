--!strict
-- Rodustry: original file (GPL-3.0).
-- The players' names on the screen of a client, as the place has them (docs/API.md, "Name styles").

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local NameStyles = require("../../src/net/NameStyles")
local players = require("./players")
local roblox = require("@lune/roblox") :: any
local rounds = require("../../roblox/server/Rounds")
local serving = require("./serving")
local Time = require("../../src/core/arc/util/Time") :: any
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any

-- A color, but for a little.
local function nearly(color: any): string
	return `({math.round(color.R * 50)} {math.round(color.G * 50)} {math.round(color.B * 50)})`
end

local tests = {}

tests["a player's name is in the style of the place, over their unit and in the list"] = function()
	local styles = NameStyles.check({
		fire = { colors = { "ff0000", "ffff00" } },
		wave = { colors = { "ff69b4", "00ffff", "ffffff" }, moves = 3 },
	})
	local by = table.unpack(serving.play(rounds, function(served: serving.Served): any
		local bo, cy = served.it.machine("bo", "BoB"), served.it.machine("cy", "CyC")
		local di = served.it.machine("di", "DiD" .. string.rep("wm", 8))
		for _, machine in { bo, cy, di } do
			machine.link:enter({ color = "00ff00" })
			machine.link:send({ type = "connectConfirm" })
		end
		served.game:setAppearance({ player = bo.player }, { nameStyle = "fire" })
		served.ana.link:send({ type = "connectConfirm" })
		-- What is for Ana's client.
		local function hers(all: { serving.Fired }): { serving.Fired }
			local out = {}
			for _, one in all do
				if one.player == served.ana.player then
					table.insert(out, one)
				end
			end
			return out
		end
		local fired = { hers(served.take()) }
		for i = 1, 60 do
			fired[i + 1] = hers(served.tick())
		end
		-- One title that has room in the list, and one whose name takes it.
		served.game:setAppearance({ player = cy.player }, { nameStyle = "wave", title = "Zz" })
		served.game:setAppearance({ player = di.player }, { title = "Qqqqqqqqqqqqqqqq" })
		table.insert(fired, hers(served.tick()))
		return { fired }
	end, nil, styles))
	clients.playing(false, function(shown: clients.Shown)
		shown.load()
		shown.frame(30)
		Vars.ui.join:connect("roblox", Vars.port)
		shown.frame(5)
		serving.fire(shown.player, by[1])
		shown.frame(5)
		for i = 2, #by do
			serving.fire(shown.player, by[i])
			shown.frame(1)
		end
		-- Whether a line on the screen has these letters in these colors.
		local function has(letters: string, colors: { string }): boolean
			local lines: { [number]: { any } } = {}
			for _, object in shown.player.parent:FindFirstChild("Rodustry"):GetChildren() do
				if object.Visible and object.ClassName == "TextLabel" then
					local y = object.Position.Y.Offset
					lines[y] = lines[y] or {}
					table.insert(lines[y], object)
				end
			end
			local wanted = ""
			for i, color in colors do
				wanted ..= string.sub(letters, i, i) .. nearly(roblox.Color3.fromHex(color))
			end
			for _, line in lines do
				table.sort(line, function(a, b)
					return a.Position.X.Offset < b.Position.X.Offset
				end)
				local read = ""
				for _, object in line do
					read ..= object.Text .. nearly(object.TextColor3)
				end
				if string.find(read, wanted, 1, true) ~= nil then
					return true
				end
			end
			return false
		end
		local fire = NameStyles.colors(styles.fire, 3)
		assert.equal(has("BoB", fire), false)
		Vars.ui.listfrag:toggle()
		shown.frame(30)
		assert.truthy(has("BoB", fire))
		-- One that moves is on its way with the time, a tenth of a second at a time.
		local seen = 0
		for _ = 1, 60 do
			shown.frame(1)
			local moment = NameStyles.moment(Time.globalTime / 60)
			seen += if has("CyC", NameStyles.colors(styles.wave, 3, moment)) then 1 else 0
		end
		assert.truthy(seen > 40, `{seen}`)
		local gray = "bfbfbf"
		assert.truthy(has("Zz", { gray, gray }))
		assert.truthy(has("DiD", { "00ff00", "00ff00", "00ff00" }))
		assert.equal(has("Qq", { gray, gray }), false)
		-- Ana has none, and the color that she chose.
		assert.truthy(has("Ana", { "ff8000", "ff8000", "ff8000" }))
		Vars.ui.listfrag:toggle()
		shown.frame(5)
		assert.equal(has("BoB", fire), false)
	end, function(player: players.Player)
		player.said = table.clone(player.said)
		player.said.nameStyles = NameStyles.write(styles)
	end)()
end

return keep({ Core, Vars, UI, FileSystem }, tests)

--!strict
-- Rodustry: original file (GPL-3.0).
-- The base that falls in tools/captures and in the spec of it: so many buildings of one team, in fields of thirty. Eighteen belts, six
-- walls, two turrets, and a power node with a solar panel, a battery and a mender, whose neighbors' nodes are in its reach: so all
-- of the base is one power network, as a player's is.
local Canvas = require("../../bench/Canvas")
local base = require("../../bench/base")

local ground = {}

local WIDE, HIGH = 6, 5
local ROWS: { { string } } = {
	{ "conveyor", "conveyor", "conveyor", "conveyor", "conveyor", "conveyor" },
	{
		"titanium-conveyor",
		"titanium-conveyor",
		"titanium-conveyor",
		"titanium-conveyor",
		"titanium-conveyor",
		"titanium-conveyor",
	},
	{ "power-node", "solar-panel", "battery", "mender", "duo", "duo" },
	{ "copper-wall", "copper-wall", "copper-wall", "copper-wall", "copper-wall", "copper-wall" },
	{ "conveyor", "conveyor", "conveyor", "conveyor", "conveyor", "conveyor" },
}

-- createWorld's options for a world with that many buildings of `team`, and what is to be done once they stand.
function ground.draw(count: number, team: string): (any, () -> ())
	local across = math.ceil(math.sqrt(count / 30 * HIGH / WIDE))
	local width = math.max(across * WIDE, 20) + 20
	local height = math.ceil(count / 30 / across) * HIGH + 30
	local canvas = Canvas.new(width, height)
	canvas:put("sharded", "core-shard", 2, 2)
	local put = 0
	local function field(fx: number, fy: number)
		for row, blocks in ROWS do
			for column, block in blocks do
				if put == count then
					return
				end
				put += 1
				canvas:put(
					team,
					block,
					10 + fx * WIDE + column - 1,
					15 + fy * HIGH + row - 1,
					if row == 2 then 2 else 0,
					if block == "power-node"
						then base.link
						elseif block == "battery" then base.charge
						elseif row == 1 then base.carry("copper")
						else nil
				)
			end
		end
	end
	local at = 0
	while put < count do
		field(at % across, at // across)
		at += 1
	end
	-- A core of the team's own, apart from the rest.
	canvas:put(team, "core-shard", width - 5, height - 5)
	return {
		map = { width = width, height = height, floor = "stone", blocks = canvas.blocks },
		mode = "attack",
		rules = { waves = false, canGameOver = false },
		seed = 11,
	}, function()
		canvas:finish()
	end
end

return table.freeze(ground)

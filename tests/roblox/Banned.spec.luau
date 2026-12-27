--!strict
-- Rodustry: original file (GPL-3.0).
-- A place's bannedBlocks on a client: its building menu, its schematics and its tech tree are without them.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local players = require("./players")
local ResearchDialog = require("../../src/core/ui/dialogs/ResearchDialog") :: any
local Seq = require("../../src/core/arc/struct/Seq") :: any
local Vars = require("../../src/core/Vars") :: any

local tests = {}

tests["a client has none of what its place bans"] = clients.playing(false, function(shown: clients.Shown)
	shown.load()
	local content = Vars.content
	assert.equal({ content:block("logic-display"):isVisible(), content:block("message"):isVisible() }, { false, true })
	-- The tree as the dialog makes it, whole but for that branch.
	local seen: { [string]: boolean } = {}
	local dialog: any = { nodes = Seq.new(), nodeSize = 60 }
	ResearchDialog.TechTreeNode.new(dialog, content:planet("serpulo").techTree, nil)
	for _, node in dialog.nodes do
		seen[node.node.content.name] = true
	end
	for name, there in
		{
			message = true,
			["memory-cell"] = true,
			["logic-display"] = false,
			["large-logic-display"] = false,
			["tile-logic-display"] = false,
		}
	do
		assert.equal(seen[name] == true, there, name)
	end
end, function(player: players.Player)
	player.said = table.clone(player.said)
	player.said.bannedBlocks = { "logic-display", "large-logic-display", "tile-logic-display" }
end)

return keep({ Core, Vars, FileSystem }, tests)

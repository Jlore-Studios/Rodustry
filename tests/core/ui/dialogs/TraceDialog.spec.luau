--!strict
-- Rodustry: original file (GPL-3.0).
-- TraceDialog, what a server knows of a player,
-- against Java's: data/upstream/vectors/net-dialogs.json, whose cases tests/netdialogs.luau replays. After every step the
-- whole scene is compared, and what the dialog asked of the net, the web, the interface and the game.
local netdialogs = require("../../../netdialogs")

return {
	["it shows and copies what Java's does"] = netdialogs.case("trace"),
}

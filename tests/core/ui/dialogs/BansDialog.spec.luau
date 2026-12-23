--!strict
-- Rodustry: original file (GPL-3.0).
-- BansDialog, a server's bans,
-- against Java's: data/upstream/vectors/net-dialogs.json, whose cases tests/netdialogs.luau replays. After every step the
-- whole scene is compared, and what the dialog asked of the net, the web, the interface and the game.
local netdialogs = require("../../../netdialogs")

return {
	["it lets players in again as Java's does"] = netdialogs.case("bans"),
}

--!strict
-- Rodustry: original file (GPL-3.0).
-- LegacyIO's servers, from versions before settings kept objects,
-- against Java's: data/upstream/vectors/net-dialogs.json, whose cases tests/netdialogs.luau replays. After every step the
-- whole scene is compared, and what the dialog asked of the net, the web, the interface and the game.
local netdialogs = require("../../../netdialogs")

return {
	["a list of old is read as Java's is, as far as it goes"] = netdialogs.case("legacy"),
}

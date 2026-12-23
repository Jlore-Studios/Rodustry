--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Http, over a transport that answers as the recorder's connection does,
-- against Java's: data/upstream/vectors/net-dialogs.json, whose cases tests/netdialogs.luau replays. After every step the
-- whole scene is compared, and what the dialog asked of the net, the web, the interface and the game.
local netdialogs = require("../../../netdialogs")

return {
	["requests, answers and errors are Java's"] = netdialogs.case("http"),
}

--!strict
-- Rodustry: original file (GPL-3.0).
-- JoinDialog, which finds servers and joins them,
-- against Java's: data/upstream/vectors/net-dialogs.json, whose cases tests/netdialogs.luau replays. After every step the
-- whole scene is compared, and what the dialog asked of the net, the web, the interface and the game.
local netdialogs = require("../../../netdialogs")

return {
	["servers nearby are shown and joined as Java's are"] = netdialogs.case("join"),
	["servers are added, moved, edited, deleted and kept as Java's are"] = netdialogs.case("added"),
	["the community's servers are grouped, hidden, sorted and searched as Java's are"] = netdialogs.case("community"),
	["a community's server asks before the first of them is joined, as in Java"] = netdialogs.case("disclaimer"),
	["sections close, and servers go in as many columns as Java's"] = netdialogs.case("sections"),
	["without the community's servers it is as Java's"] = netdialogs.case("alone"),
	["the community's list comes from the cache until the web has one, as in Java"] = netdialogs.case("cached"),
	["a cache that can't be read or written is told of as in Java"] = netdialogs.case("broken"),
	["a list that isn't one is passed over, and other builds have their own, as in Java"] = netdialogs.case(
		"wrongcache"
	),
	["it tries to join again as Java's does"] = netdialogs.case("reconnect"),
	["an address whose port is missing throws, as Java's does"] = netdialogs.case("colon"),
}

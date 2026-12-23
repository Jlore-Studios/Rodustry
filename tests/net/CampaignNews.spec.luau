--!strict
-- Rodustry: original file (GPL-3.0).
local assert = require("../assert")
local CampaignNews = require("../../src/net/CampaignNews")

return {
	["a campaign's settings come as they were sent, in as many packets as they take"] = function()
		local long = buffer.create(70000)
		for i = 0, 69999 do
			buffer.writeu8(long, i, i * 7 % 251)
		end
		local news = {
			whole = true,
			planets = { "serpulo", "erekir" },
			saves = { { planet = "serpulo", id = 15, played = 123456789012 } },
			settings = {
				{ key = "duo-unlocked", value = true },
				{ key = "conveyor-unlocked", value = false },
				{ key = "req-duo-copper", value = 35, number = 1 },
				{ key = "name", value = "päivä" },
				{ key = "serpulo-s-15-info", value = long },
			} :: { any },
			removed = { "req-duo-lead" },
		}
		local packets = CampaignNews.write(news)
		assert.equal(#packets, 3)
		local read = CampaignNews.reader()
		for _ = 1, 2 do
			assert.equal({ read(packets[1]), read(packets[2]) }, {})
			local out: any = read(packets[3])
			assert.equal(buffer.tostring(out.settings[5].value), buffer.tostring(long))
			out.settings[5].value = long
			assert.equal(out, news)
		end
	end,
}

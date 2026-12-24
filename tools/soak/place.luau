--!strict
-- Rodustry: original file (GPL-3.0).
-- What the owner of a place has their server do over the hours (docs/API.md, "The server"): ends a round early, goes on from a
-- save, lets somebody out, has an admin kick them, gives them another look, and starts the next server with the campaign and the
-- files that the last one kept.
local loader = require("../../bench/loader")

local place = {}

-- How long who was kicked stays away: upstream keeps them out for 30 seconds.
local KICKED = 60 * 45

-- Holds a world that was loaded to the one that was saved. A tick may have passed since.
local function same(self: any, how: string, before: any, after: any)
	local function wrong(what: string)
		self:problem(`{how}, the world isn't what it was: {what}`)
	end
	local function at(pos: number): string
		return `{bit32.arshift(pos, 16)}, {bit32.band(pos, 0xffff)}`
	end
	for i, tile in before.tiles do
		if after.tiles[i] ~= tile then
			wrong(`tile {i % before.state.width}, {i // before.state.width} was {tile} and is {after.tiles[i]}`)
			return
		end
	end
	for pos, build in before.builds do
		local other = after.builds[pos]
		if other == nil then
			wrong(`no {build.block} at {at(pos)}`)
			continue
		end
		for _, field in { "block", "team", "rotation", "config", "links" } do
			if build[field] ~= other[field] then
				wrong(
					`{field} of a {build.block} at {at(pos)} was {tostring(build[field])} and is {tostring(other[field])}`
				)
			end
		end
		if math.abs(build.health - other.health) > 1 + build.most * 0.05 then
			wrong(`health of a {build.block} at {at(pos)} was {build.health} and is {other.health}`)
		end
		for _, sides in { { build.items or {}, other.items or {} }, { other.items or {}, build.items or {} } } do
			for item, amount in sides[1] do
				if math.abs(amount - (sides[2][item] or 0)) > 3 + amount * 0.02 then
					wrong(
						`a {build.block} at {at(pos)} has {amount} {item} on one side, and {sides[2][item] or 0} on the other`
					)
				end
			end
		end
	end
	for id, unit in before.units do
		local other = after.units[id]
		if unit.player or unit.dead then
			continue
		elseif other == nil then
			wrong(`no {unit.type} {id}`)
		elseif other.type ~= unit.type or other.team ~= unit.team or other.payloads ~= unit.payloads then
			wrong(
				`{unit.type} {id} is a {other.type}, team {unit.team} is {other.team}, with {unit.payloads} is {other.payloads}`
			)
		end
	end
	for id, unit in after.units do
		if before.units[id] == nil and not unit.player then
			wrong(`a {unit.type} {id} that wasn't there`)
		end
	end
	for field, value in before.rules do
		if after.rules[field] ~= value then
			wrong(
				`the rule {field} was {string.sub(value, 1, 200)} and is {string.sub(
					after.rules[field] or "nothing",
					1,
					200
				)}`
			)
		end
	end
	for _, field in { "wave", "width", "height" } do
		if before.state[field] ~= after.state[field] then
			wrong(`{field} was {before.state[field]} and is {after.state[field]}`)
		end
	end
end

-- One that is in the world, not the admin if somebody else is.
local function someone(self: any): any
	local seat = self.seats[if #self.seats > 1 then 2 + self:part(#self.seats - 1) else 1]
	return if seat.client.playing() then seat else nil
end

local function skip(self: any, server: any)
	assert(server:nextRound())
	self:did("nextRound")
end

-- Whether the campaign's sector is lost: whatever comes next begins it anew, or where the campaign begins.
local function lost(server: any): boolean
	local status = server:campaignStatus()
	return status ~= nil and status.lost
end

local function again(self: any, server: any)
	if self.overAt ~= nil or lost(server) then
		return
	end
	local save, before = nil, self.look()
	if self.options.mode ~= "campaign" then
		save = server:save()
		if save == nil then
			return
		end
	end
	local ok, why = server:nextRound(if save ~= nil then { save = save } else nil, if save ~= nil then "again" else nil)
	if not ok then
		self:problem(`a round can't go on from a save: {why}`)
		return
	end
	same(self, if save ~= nil then "From a save" else "In a campaign's next round", before, self.look())
	self:did("goOn")
end

local function letOut(self: any, server: any)
	local seat = someone(self)
	if seat ~= nil then
		seat.sent = { at = self.ticks, away = 60 * 10 }
		if not server:letOut(seat.machine.player, "Come back in a moment.") then
			self:problem(`{seat.name} is in the world and isn't let out`)
		end
		self:did("letOut")
	end
end

local function kick(self: any)
	local admin, seat = self.seats[1], someone(self)
	if seat == nil or seat == admin or not admin.client.playing() then
		return
	end
	for _, player in admin.client.Groups.player do
		if player.name == seat.name then
			local Packets = admin.load("src/core/net/Packets")
			admin.load("src/core/gen/Call").adminRequest(player, Packets.AdminAction.kick, nil)
			seat.sent = { at = self.ticks, away = KICKED }
			self:did("kick")
		end
	end
end

local function dress(self: any, server: any)
	local seat = someone(self)
	if seat ~= nil then
		local look: any = if self:part(3) == 0 then {} else { nameStyle = "gold" }
		assert(server:setAppearance({ player = seat.machine.player }, look))
		self:did("dress")
	end
end

local ACTS = { skip, again, again, letOut, kick, dress }

-- Does one of these, by chance. They yield, so what comes of it comes in the next updates.
function place.act(self: any)
	local act: any = ACTS[1 + self:part(#ACTS)]
	local server = self.server.started
	self.server.spawn(function()
		-- A place asks these whenever it likes.
		local status = server:status()
		if status == nil then
			self:problem("the server has no status")
			return
		end
		server:players()
		server:campaignStatus()
		act(self, server)
	end)
end

-- This server closes, and the next one begins with what is in the data stores.
function place.restart(self: any)
	for _, seat in self.seats do
		if seat.back == nil then
			self:go(seat, "place", 60 * (5 + self:part(20)))
		elseif seat.machine ~= nil then
			self.server.gone(seat.machine)
			seat.machine = nil
		end
	end
	for _ = 1, 30 do
		self:step(true)
	end
	-- Nobody is there, so it stands still.
	local before, over = self.look(), lost(self.server.started)
	self.server.close()
	self:collect(self.server.problems)
	self:serve(loader.new(self.options.as or "native"), self.server.stores)
	if self.options.mode == "campaign" and not over then
		same(self, "On the next server", before, self.look())
	end
	self:did("restart")
end

return place

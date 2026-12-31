--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's end of a game on Roblox's server: Vars.net's provider, in place of upstream's sockets (ArcNetProvider). A
-- place has one server, which a player is on from the start: it is the one server nearby, and joining it is entering its
-- world.
--
--   local provider = HostNet.new(link)     link:enter(as), link:leave() and link:send(intent) reach the server (Link),
--                                        and link:about() is what it says of itself
--   Vars.net = Net.new(provider)
--   Vars.net:connect(HostNet.ADDRESS, Vars.port, function() end)
--   provider:ahead()                       before the connection: asks for the world already, which then waits for it
--   provider:receive(data)                 what the server sent: the bytes of a packet of the game's
--   provider:quit()                        the player is done with the place's server (Place)
--   provider:lost("closed")                the server is gone
--
-- As upstream's, it hands what comes to the game between two frames. The snapshots of entities come as what has changed
-- since those that the server knows to have arrived (docs/API.md, packetReader), so it says what has.
--
-- A crowd's snapshot takes longer to read than a frame has, so it is read over the frames until about half of the time to the next one has
-- passed (src/net/Intake). A call that isn't about units goes ahead of what waits, and any other after it, as they came.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Breaks = require("../Breaks")
local Outbox = require("./Outbox")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Marks = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Marks")) :: any
local Api = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local ByteBuffer = require(core:WaitForChild("java"):WaitForChild("ByteBuffer")) :: any
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local Dialog = require(core:WaitForChild("arc"):WaitForChild("scene"):WaitForChild("ui"):WaitForChild("Dialog")) :: any
local EntityDeltas =
	require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("net"):WaitForChild("EntityDeltas")) :: any
local Intake = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("net"):WaitForChild("Intake")) :: any
local EntityIO = require(core:WaitForChild("entities"):WaitForChild("EntityIO")) :: any
local Gamemode = require(core:WaitForChild("game"):WaitForChild("Gamemode")) :: any
local net = core:WaitForChild("net")
local Host = require(net:WaitForChild("Host")) :: any
local Net = require(net:WaitForChild("Net")) :: any
local NetworkIO = require(net:WaitForChild("NetworkIO")) :: any
local Packets = require(net:WaitForChild("Packets")) :: any
local Obj = require(core:WaitForChild("java"):WaitForChild("Obj")) :: any
local Throwable = require(core:WaitForChild("java"):WaitForChild("Throwable")) :: any
local Time = require(core:WaitForChild("arc"):WaitForChild("util"):WaitForChild("Time")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any
local Version = require(core:WaitForChild("core"):WaitForChild("Version")) :: any

local HostNet = setmetatable({}, Net.NetProvider)
HostNet.__index = HostNet

export type HostNet = any
-- What a client says of itself as it enters: whether it is a phone, and its player's color, "rrggbb".
export type Enter = { mobile: boolean?, color: string? }
export type Link = {
	enter: (self: any, as: Enter) -> (),
	leave: (self: any) -> (),
	send: (self: any, intent: { [string]: any }) -> (),
	about: (self: any) -> buffer?,
	interval: (self: any) -> number,
	making: (self: any) -> boolean,
}

-- The address of the place's own server, the only one there is.
HostNet.ADDRESS = "roblox"
HostNet.NAME = "Rodustry"
-- Of the time between two snapshots, the part in which one is read.
HostNet.SHARE = 0.5
-- The calls that don't wait for the units that came before them. They are about blocks, or only shown, or say that a unit is gone by its id, which
-- NetClient keeps, so that a snapshot doesn't bring it back. The place of the player's own unit isn't a snapshot's to say.
HostNet.APART = table.freeze({
	beginBreak = true,
	beginPlace = true,
	blockSnapshot = true,
	buildDestroyed = true,
	buildHealthUpdate = true,
	clientPlanSnapshotReceived = true,
	constructFinish = true,
	createBullet = true,
	deconstructFinish = true,
	effect = true,
	effectReliable = true,
	sendMessage = true,
	setPosition = true,
	sound = true,
	soundAt = true,
	stateSnapshot = true,
	unitDeath = true,
	unitDestroy = true,
}) :: { [string]: boolean }

function HostNet.new(link: Link): HostNet
	return setmetatable({
		link = link,
		outbox = Outbox.new(function(intent)
			link:send(intent)
		end),
		-- Which connection this is: what an earlier one still had to hand over is not for this one.
		number = 0,
		connected = false,
		-- The server's notices that may still be open.
		notices = {},
		-- What reads this connection's packets, and whether it is about to say which came.
		reader = nil,
		confirming = false,
		-- The snapshots of entities that came, how many packets of them this frame has yet to put there, and whether the next frame goes on with them.
		intake = Intake.new(os.clock),
		coming = 0,
		reading = false,
		-- What came before there was a connection, for one that has asked ahead.
		early = nil,
	}, HostNet)
end

local function post(self: HostNet, run: () -> ())
	local number = self.number
	Core.app:post(function()
		if self.number == number then
			run()
		end
	end)
end

local function hand(self: HostNet, packet: any)
	post(self, function()
		Vars.net:handleClientReceived(packet)
	end)
end

-- What the place's server says of itself. In the first moment it hasn't yet, and its map isn't known.
local function here(self: HostNet): any
	local ping = math.round(Players.LocalPlayer:GetNetworkPing() * 1000)
	local about = self.link:about()
	if about ~= nil then
		return NetworkIO.readServerData(ping, HostNet.ADDRESS, ByteBuffer.wrap(about))
	end
	return Host.new(
		ping,
		HostNet.NAME,
		HostNet.ADDRESS,
		Vars.port,
		Core.bundle:get("unknown"),
		0,
		#Players:GetPlayers(),
		Version.build,
		Version.type,
		Gamemode.survival,
		Players.MaxPlayers,
		""
	)
end

function HostNet.discoverServers(self: HostNet, callback: (any) -> (), done: () -> ())
	Core.app:post(function()
		callback(here(self))
		done()
	end)
end

function HostNet.pingHost(self: HostNet, address: string, _port: number, valid: (any) -> (), failed: (any) -> ())
	Core.app:post(function()
		if address == HostNet.ADDRESS then
			valid(here(self))
		else
			failed(Throwable.new("java.net.UnknownHostException", address))
		end
	end)
end

-- Each frame. NetClient gives up if a world doesn't come for 30 seconds, and takes the player out. A server that is making
-- one takes as long as it takes, and so does one that waits for the place's word or for the end of an advertisement. The loading
-- screen has a button for whoever won't wait.
function HostNet.update(self: HostNet)
	if self.connected and (self.link:making() or self.link:held()) then
		Vars.netClient:resetTimeout()
	end
end

-- An rgba int's three first bytes are the player's color.
local function enter(self: HostNet, mobile: boolean, color: number)
	local rgb = bit32.rshift(bit32.band(color, 0xffffffff), 8)
	self.link:enter({ mobile = mobile, color = string.format("%06x", rgb), names = self.reader.names })
end

-- For a player who goes into the world as soon as the game is up: the server asks its place, reads and packs meanwhile, and the world is on its
-- way. It needs the content and the player. The next connection has what came by then, in its order, and doesn't ask again.
function HostNet.ahead(self: HostNet)
	if self.connected or self.early ~= nil then
		return
	end
	self.reader, self.early = Api.packetReader(), {}
	enter(self, Vars.mobile, Vars.player.color:rgba())
end

function HostNet.connectClient(self: HostNet, ip: string, _port: number, success: () -> ())
	self.number += 1
	self.connected = true
	Breaks.loads(true)
	Marks.say("joins the server's world")
	self.confirming = false
	self.intake, self.coming, self.reading = Intake.new(os.clock), 0, false
	if self.early == nil then
		self.reader = Api.packetReader()
	end
	local packet = Packets.Connect.new()
	packet.addressTCP = ip
	success()
	hand(self, packet)
end

function HostNet.sendClient(self: HostNet, object: any, _reliable: boolean)
	if not self.connected then
		return
	elseif getmetatable(object) == Packets.ConnectPacket then
		-- The server has the name and the language from Roblox.
		local early = self.early
		if early == nil then
			enter(self, object.mobile, object.color)
			return
		end
		self.early = nil
		for _, data in early do
			self:receive(data)
		end
	elseif object.call == "ping" then
		-- Roblox knows how long the way there and back takes. The game's own ping would wait for the next frame too.
		Vars.netClient.pingField = math.round(Players.LocalPlayer:GetNetworkPing() * 1000)
	else
		self.outbox:put(object)
	end
end

-- What the server is to know of what came.
local function tell(self: HostNet)
	local intent = self.reader:received()
	if intent ~= nil then
		self.link:send(intent)
	end
end

-- Tells the server once all of a batch are read, which come one after another and are handled from the next frame on.
local function confirm(self: HostNet)
	if self.confirming then
		return
	end
	self.confirming = true
	post(self, function()
		post(self, function()
			self.confirming = false
			if not self.intake:busy() then
				tell(self)
			end
		end)
	end)
end

-- What a snapshot of changes has before its first entity. A shorter one is cut off, and not late.
local DELTA_HEAD = 5

-- The dialogs that are open.
local function dialogs(): { [any]: boolean }
	local open = {}
	local shown = Core.scene.root:getChildren()
	for i = 0, shown.size - 1 do
		local one = shown:get(i)
		if Obj.instanceOf(one, Dialog) then
			open[one] = true
		end
	end
	return open
end

-- Hands a packet to the game. A notice of the server's that waits for an OK is about the world it came in, as the one that says
-- when the next game begins: it closes as another world comes. Upstream leaves it over the next round.
local function handle(self: HostNet, packet: any, hurried: boolean?)
	if packet.call == "worldDataBegin" then
		-- Another world is on its way. Until it has been on the screen for some frames nobody plays (Launcher).
		Breaks.loads(true)
		Marks.say("the world begins to come")
	elseif packet.call == "infoMessage" then
		local before = dialogs()
		Vars.net:handleClientReceived(packet)
		for notice in dialogs() do
			if not before[notice] then
				table.insert(self.notices, notice)
			end
		end
		return
	elseif packet.kind == Packets.WorldStream then
		for _, notice in self.notices do
			notice:hide()
		end
		table.clear(self.notices)
	elseif packet.call == "entitySnapshot" then
		-- They don't come as evenly as they were sent, and two of them often in one frame.
		EntityIO.leastSpacing = self.link:interval()
		-- Of a server that doesn't tell of each unit each time (src/net/Steady).
		EntityIO.spacing = packet.spacing
		EntityIO.hurried = hurried == true
	elseif packet.call == "stateSnapshot" then
		-- NetClient takes it that the server is gone once no entities come, of which upstream's always has the player's own. A client that only
		-- looks may look where there are none: behind a menu whose page hides the battles, which rest (Show).
		Vars.netClient.lastSnapshotTimestamp = Time.millis()
	end
	Vars.net:handleClientReceived(packet)
	EntityIO.spacing, EntityIO.hurried = nil, false
end

-- A packet that can't be read or handled is shown, and ends the connection, as ArcNetProvider's listener has it.
local function try(run: () -> ())
	local ok, thrown: any = xpcall(run, function(raised: any): any
		-- One of the port's own faults, whose trace is all there is to find it by.
		return if type(raised) == "string" then `{raised}\n{debug.traceback()}` else raised
	end)
	if not ok then
		Vars.net:showError(Throwable.of(thrown))
	end
end

-- Reads a packet of a snapshot of entities, and hands it to the game.
local function takes(self: HostNet): (data: buffer, hurried: boolean) -> ()
	return function(data: buffer, hurried: boolean)
		try(function()
			local packet = self.reader:read(data, true)
			-- nil is one that came so late that newer ones have replaced it.
			if packet ~= nil then
				handle(self, packet, hurried)
			end
		end)
	end
end

-- Reads what this frame has room for, and has the next go on if that wasn't all. The server hears of it once the newest snapshot is read, and
-- once all are.
local function read(self: HostNet)
	local intake = self.intake
	intake:run(takes(self))
	if self.reading or intake:empty() then
		return
	end
	self.reading = true
	post(self, function()
		self.reading = false
		local busy = intake:busy()
		read(self)
		if busy and not intake:busy() or intake:empty() then
			tell(self)
		end
	end)
end

function HostNet.receive(self: HostNet, data: buffer)
	if self.early ~= nil then
		table.insert(self.early, data)
		return
	elseif not self.connected then
		return
	end
	local delta = EntityDeltas.is(data)
	if delta and buffer.len(data) >= DELTA_HEAD and EntityDeltas.ofEntities(data) then
		self.coming += 1
		post(self, function()
			-- The frames until a part of the time to the next snapshot has passed.
			local ticks = self.link:interval() * HostNet.SHARE * 60 / 1000
			self.intake:put(data, math.floor(ticks / math.max(Time.delta, 0.1)))
			self.coming -= 1
			if self.coming == 0 then
				read(self)
			end
		end)
		confirm(self)
		return
	end
	post(self, function()
		try(function()
			local packet = if delta and buffer.len(data) < DELTA_HEAD then nil else self.reader:read(data)
			if packet == nil then
				if delta and buffer.len(data) >= DELTA_HEAD then
					-- One that came so late that newer ones have replaced it.
					return
				end
				error(Throwable.new("java.io.IOException", "mismatch"), 0)
			end
			if packet.kind == Packets.WorldStream then
				-- What waits is of the world before.
				self.intake:clear()
			elseif packet.call == nil or not HostNet.APART[packet.call] then
				self.intake:flush(takes(self))
			end
			handle(self, packet)
		end)
	end)
	if delta then
		confirm(self)
	end
end

function HostNet.lost(self: HostNet, reason: string)
	if not self.connected then
		return
	end
	Breaks.loads(false)
	self.connected = false
	self.intake:clear()
	local packet = Packets.Disconnect.new()
	packet.reason = reason
	hand(self, packet)
end

function HostNet.disconnectClient(self: HostNet)
	if self.connected then
		Breaks.loads(false)
		self.early = nil
		self.link:leave()
		self:lost("closed")
	end
end

-- Tells the server that the player is done with it, for the place to send them elsewhere.
function HostNet.quit(self: HostNet)
	self.link:send({ type = "quit" })
end

-- Tells the server that the player pressed an entry of the place's own in the menu.
function HostNet.pressed(self: HostNet, id: string)
	self.link:send({ type = "pressed", id = id })
end

-- A player's game hosts nobody.
HostNet.canHost = false

function HostNet.getConnections(_self: HostNet): { any }
	return {}
end

function HostNet.closeServer(_self: HostNet) end

return HostNet

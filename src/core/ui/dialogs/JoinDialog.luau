--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/JoinDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no Steam, whose lobbies are the platform's.

-- Picks a server to join: those nearby, those the player added, and the community's, whose list comes from the web.
--
-- What answers is the host's: Vars.net's provider finds the servers nearby and asks each what it says of itself, and
-- Http.transport fetches the community's list. Vars.steam is always false here, so its texts and its lobbies' bans aren't.
-- Java also keeps the fonts' textures from being uploaded for a while (FreeTypeFontData.ignoreDirty). There are none here.
--
-- The fields add and style are addField and styleField: Group has a method add, and Dialog a style of its own. columns()
-- is columnCount(), as Table has a field of that name.
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Collapser = require("../../arc/scene/ui/layout/Collapser")
local Color = require("../../arc/graphics/Color")
local Core: any = require("../../arc/Core")
local Align = require("../../arc/util/Align")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local Fonts: any = require("../Fonts")
local Http = require("../../arc/util/Http")
local Icon: any = require("../../gen/Icon")
local Iconc: any = require("../../gen/Iconc")
local ImageButton = require("../../arc/scene/ui/ImageButton")
local Integer = require("../../java/Integer")
local JavaString = require("../../java/JavaString")
local Jval = require("../../arc/util/serialization/Jval")
local KeyCode = require("../../arc/input/KeyCode")
local Log = require("../../arc/util/Log")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Packets = require("../../net/Packets")
local Pal: any = require("../../graphics/Pal")
local PaletteDialog = require("./PaletteDialog")
local Scl = require("../../arc/scene/ui/layout/Scl")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Seq = require("../../arc/struct/Seq")
local ServerGroup = require("../../net/ServerGroup")
local Strings = require("../../arc/util/Strings")
local Styles: any = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex: any = require("../../gen/Tex")
local TextButton = require("../../arc/scene/ui/TextButton")
local Throwable = require("../../java/Throwable")
local Time = require("../../arc/util/Time")
local Timer = require("../../arc/util/Timer")
local Tooltip = require("../../arc/scene/ui/Tooltip")
local Vars: any = require("../../Vars")
local Version: any = require("../../core/Version")

local f32 = Num.f32
local KickReason = Packets.KickReason

local JoinDialog: any = setmetatable({}, BaseDialog)
JoinDialog.__index = JoinDialog
JoinDialog.__newindex = (BaseDialog :: any).__newindex

export type JoinDialog = any

-- A server the player added.
local Server = {}
Server.__index = Server
JoinDialog.Server = Server

export type Server = typeof(setmetatable(
	{} :: {
		ip: string,
		port: number,
		-- transient
		content: any,
		lastHost: any,
	},
	Server
))

local tmpElements = Seq.new()
local favoriteCountOffset = 9_999_999

local COLON = string.byte(":")

local function find(text: string, part: string): boolean
	return string.find(text, part, 1, true) ~= nil
end

-- Where part is first and last in text, from 0, or -1.
local function indexOf(text: string, part: string): number
	return (string.find(text, part, 1, true) or 0) - 1
end

local function lastIndexOf(text: string, part: string): number
	for at = #text - #part + 1, 1, -1 do
		if string.sub(text, at, at + #part - 1) == part then
			return at - 1
		end
	end
	return -1
end

function Server.new(): Server
	return setmetatable({ port = 0 } :: any, Server)
end

function Server.setIP(self: Server, ip: string)
	local ok = pcall(function()
		local isIpv6 = Strings.countChar(ip, COLON) > 1
		local ending = lastIndexOf(ip, "]:")
		if isIpv6 and ending ~= -1 and ending ~= #ip - 1 then
			local idx = indexOf(ip, "]:")
			self.ip = string.sub(ip, 2, idx)
			self.port = Integer.parseInt(string.sub(ip, idx + 3))
		elseif not isIpv6 and lastIndexOf(ip, ":") ~= -1 and lastIndexOf(ip, ":") ~= #ip - 1 then
			local idx = lastIndexOf(ip, ":")
			self.ip = string.sub(ip, 1, idx)
			self.port = Integer.parseInt(string.sub(ip, idx + 2))
		else
			self.ip = ip
			self.port = Vars.port
		end
	end)
	if not ok then
		self.ip = ip
		self.port = Vars.port
	end
end

function Server.displayIP(self: Server): string
	if Strings.countChar(self.ip, COLON) > 1 then
		return if self.port ~= Vars.port then `[{self.ip}]:{self.port}` else self.ip
	else
		return self.ip .. (if self.port ~= Vars.port then `:{self.port}` else "")
	end
end

local function getVersionString(host: any): string
	local bundle, version = Core.bundle, host.version
	if version == -1 then
		return bundle:format("server.version", { bundle:get("server.custombuild"), "" })
	elseif version == 0 then
		return bundle:get("server.outdated")
	elseif version < Version.build and Version.build ~= -1 then
		return `\n{bundle:format("server.version", { version, host.versionType })} {bundle:get("server.outdated")}`
	elseif version > Version.build and Version.build ~= -1 then
		return `\n{bundle:format("server.version", { version, host.versionType })} {bundle:get("server.outdated.client")}`
	elseif version == Version.build and Version.type == host.versionType then
		--not important
		return ""
	else
		return bundle:format("server.version", {
			version,
			if host.versionType == "official" then "" else host.versionType,
		})
	end
end

local function parseServerString(str: string): any
	local val: any = Jval.read(str)
	local servers = Seq.new()
	val:asArray():each(function(child: any)
		local name = child:getString("name", "")
		local prioritized = child:getBool("prioritized", false)
		local addresses: { string } = {}
		if child:has("addresses") or (child:has("address") and child:get("address"):isArray()) then
			local list = if child:has("addresses") then child:get("addresses") else child:get("address")
			list:asArray():each(function(address: any)
				table.insert(addresses, address:asString())
			end)
		else
			addresses = { child:getString("address", "<invalid>") }
		end
		servers:add(ServerGroup.new(name, addresses, prioritized))
	end)
	servers:shuffle()
	return servers
end

local function fetchFrom(urls: { string }, index: number)
	if index >= #urls then
		return
	end

	Http.get(urls[index + 1])
		:error(function(t: any)
			if Vars.fetchedServers then
				return
			end

			if index < #urls - 1 then
				--attempt fetching from the next URL upon failure
				fetchFrom(urls, index + 1)
			else
				Log.errThrowable("Failed to fetch community servers", t)
			end
		end)
		:submit(function(result: any)
			if Vars.fetchedServers then
				return
			end

			local text = result:getResultAsString()
			local servers = parseServerString(text)
			--modify default servers on main thread
			Core.app:post(function()
				if Vars.fetchedServers then
					return
				end

				--cache the server list to a file, so it can be loaded in case of an outage later
				local ok, thrown = pcall(function()
					Vars.serverCacheFile:writeString(text)
				end)
				if not ok then
					Log.errThrowable("Failed to write server cache", Throwable.of(thrown))
				end
				local defaultServers = Vars.defaultServers
				defaultServers:addAll(servers)
				Vars.fetchedServers = true
				Log.info("Fetched @ community servers.", {
					defaultServers:sum(function(s: any): number
						return #s.addresses
					end),
				})
			end)
		end)
end

function JoinDialog.fetchServers()
	local urls = if Version.type == "bleeding-edge" or Vars.forceBeServers
		then Vars.serverJsonBeURLs
		else Vars.serverJsonURLs

	if Core.settings:getBool("communityservers", true) then
		local ok, thrown = pcall(function()
			if not Vars.loadedServerCache and Vars.serverCacheFile:exists() then
				Vars.loadedServerCache = true
				Vars.cachedServers:addAll(parseServerString(Vars.serverCacheFile:readString()))
			end
		end)
		if not ok then
			Log.errThrowable("Failed to load cached server file", Throwable.of(thrown))
		end

		fetchFrom(urls, 0)
	end
end

function JoinDialog.construct(self: any)
	BaseDialog.construct(self, "@joingame")
	self.tmpServers = Seq.new()
	self.servers = Seq.new()
	self.renaming = nil :: Server?
	self["local"] = Table.new()
	self.remote = Table.new()
	self.global = Table.new()
	self.hosts = Table.new()
	self.totalHosts = 0
	self.refreshes = 0
	self.showHidden = false
	self.lastIp = nil :: string?
	self.lastPort = 0
	self.lastColumns = -1
	self.ping = nil
	self.serverSearch = ""
	self.sortPing = true

	local mobile, settings, buttons = Vars.mobile, Core.settings, self.buttons

	self:makeButtonOverlay()

	local style = TextButton.TextButtonStyle.new()
	style.over = Styles.flatOver
	style.font = Fonts.def
	style.fontColor = Color.white
	style.disabledFontColor = Color.gray
	style.down = Styles.flatOver
	style.up = Styles.black5
	self.styleField = style

	self:loadServers()

	--mobile players don't get information >:(
	local infoButton = not mobile

	local function showInfo()
		Vars.ui:showInfo("@join.info")
	end

	if infoButton then
		buttons:add():width(60)
	end
	buttons:add():growX():width(-1)

	self:addCloseButton(if mobile then 190 else 210)

	local add: any
	buttons:button("@server.add", Icon.add, function()
		self.renaming = nil
		add:show()
	end)

	buttons:add():growX():width(-1)
	if infoButton then
		buttons:button("?", showInfo):size(60, 64)
	end

	add = BaseDialog.new("@joingame.title")
	self.addField = add
	add.cont:add("@joingame.ip"):padRight(5):left()

	local field = add.cont
		:field(settings:getString("ip"), function(text: string)
			settings:put("ip", text)
		end)
		:size(320, 54)
		:maxTextLength(100)
		:get()

	add.cont:row()
	add.buttons:defaults():size(140, 60):pad(4)
	add.buttons:button("@cancel", function()
		add:hide()
	end)
	add.buttons
		:button("@ok", function()
			if self.renaming == nil then
				local server = Server.new()
				server:setIP(settings:getString("ip"))
				self.servers:add(server)
			else
				self.renaming:setIP(settings:getString("ip"))
			end
			self:saveServers()
			self:setupRemote()
			self:refreshRemote()
			add:hide()
		end)
		:disabledBoolf(function(): boolean
			return settings:getString("ip") == "" or Vars.net:active()
		end)

	add:shown(function()
		add.title:setText(if self.renaming ~= nil then "@server.edit" else "@server.add")
		if self.renaming ~= nil then
			field:setText(self.renaming:displayIP())
		end
	end)

	self:keyDown(KeyCode.f5, function()
		self:refreshAll()
	end)

	self:shown(function()
		self:setup()
		self:refreshAll()

		Core.app:post(function()
			settings:getBoolOnce("joininfo", showInfo)
		end)
	end)

	self:onResize(function()
		--only refresh on resize when the minimum dimension is smaller than the maximum preferred width
		--this means that refreshes on resize will only happen for small phones that need the list to fit in portrait mode
		--also resize if number of cols changes
		local least = math.min(Core.graphics:getWidth(), Core.graphics:getHeight())
		if f32(f32(least / Scl.scl()) * f32(0.9)) < 500 or self.lastColumns ~= self:columnCount() then
			self:setup()
			self:refreshAll()
		end

		self.lastColumns = self:columnCount()
	end)
end

function JoinDialog.refreshAll(self: any)
	self.refreshes += 1

	self:refreshLocal()
	self:refreshRemote()
	if Core.settings:getBool("communityservers", true) then
		self:refreshCommunity()
	end
end

function JoinDialog.setupRemote(self: any)
	local remote = self.remote
	remote:clear()

	for _, server in self.servers do
		local button: any
		button = remote
			:buttonCons(function() end, self.styleField, function()
				if not button:childrenPressed() then
					local host = server.lastHost
					if host ~= nil then
						Events.fire(EventType.ClientPreConnectEvent.new(host))
						self:safeConnect(host.address, host.port, host.version)
					else
						self:connect(server.ip, server.port)
					end
				end
			end)
			:width(self:targetWidth())
			:growY()
			:top()
			:left()
			:pad(4)
			:get()

		if remote:getChildren().size % self:columnCount() == 0 then
			remote:row()
		end

		local inner = Table.new(Tex.whiteui)
		inner:setColor(Pal.gray)

		button:clearChildren()
		button:add(inner):growX()

		inner:add("[accent]" .. server:displayIP()):left():padLeft(10):wrap():style(Styles.outlineLabel):growX()

		inner
			:button(Icon.upOpen, Styles.emptyi, function()
				self:moveRemote(server, -1)
			end)
			:margin(3)
			:padTop(6)
			:top()
			:right()

		inner
			:button(Icon.downOpen, Styles.emptyi, function()
				self:moveRemote(server, 1)
			end)
			:margin(3)
			:pad(2)
			:padTop(6)
			:top()
			:right()

		inner
			:button(Icon.refresh, Styles.emptyi, function()
				self:refreshServer(server)
			end)
			:margin(3)
			:pad(2)
			:padTop(6)
			:top()
			:right()

		inner
			:button(Icon.pencil, Styles.emptyi, function()
				self.renaming = server
				self.addField:show()
			end)
			:margin(3)
			:pad(2)
			:padTop(6)
			:top()
			:right()

		inner
			:button(Icon.trash, Styles.emptyi, function()
				Vars.ui:showConfirm("@confirm", "@server.delete", function()
					self.servers:remove(server, true)
					self:saveServers()
					self:setupRemote()
					self:refreshRemote()
				end)
			end)
			:margin(3)
			:pad(2)
			:pad(6)
			:top()
			:right()

		button:row()

		server.content = button:tableCons(function() end):grow():get()
	end
end

function JoinDialog.moveRemote(self: any, server: Server, sign: number)
	local servers = self.servers
	local index = servers:indexOf(server)

	if index + sign < 0 then
		return
	end
	if index + sign > servers.size - 1 then
		return
	end

	servers:removeInt(index)
	servers:insert(index + sign, server)

	self:saveServers()
	self:setupRemote()
	for _, other in servers do
		if other.lastHost ~= nil then
			self:setupServer(other, other.lastHost)
		else
			self:refreshServer(other)
		end
	end
end

function JoinDialog.refreshRemote(self: any)
	for _, server in self.servers do
		self:refreshServer(server)
	end
end

function JoinDialog.refreshServer(self: any, server: Server)
	server.content:clear()

	server.content:background(Tex.whitePane):setColor(Pal.gray)

	server.content
		:label(function(): string
			return Core.bundle:get("server.refreshing") .. Strings.animated(Time.time, 4, 11, ".")
		end)
		:grow()
		:center()
		:labelAlign(Align.center)
		:padBottom(4)

	Vars.net:pingHost(server.ip, server.port, function(host: any)
		self:setupServer(server, host)
	end, function(_e: any)
		server.content:clear()

		server.content:background(Tex.whitePane):setColor(Pal.gray)
		server.content:add("@host.invalid"):grow():center():labelAlign(Align.center)
	end)
end

function JoinDialog.setupServer(self: any, server: Server, host: any)
	server.lastHost = host
	server.content:clear()
	self:buildServer(host, server.content, false, true)
end

function JoinDialog.buildServer(self: any, host: any, content: any, _local: boolean, addName: boolean)
	content:top():left()
	local versionString = getVersionString(host)

	local twidth = f32(self:targetWidth() - 40)

	content:background(nil)

	local color = Pal.gray

	if addName then
		content
			:table(Tex.whiteui, function(t: any)
				t:left()
				t:setColor(color)

				t:add((string.gsub(`{host.name}   {versionString}`, "\n", " ")))
					:style(Styles.outlineLabel)
					:padLeft(10)
					:width(twidth)
					:left()
					:ellipsis(true)
			end)
			:growX()
			:height(36)
			:row()
	end

	content
		:table(Tex.whitePane, function(t: any)
			t:top():left()
			t:setColor(color)
			t:left()

			if host.description ~= "" then
				--limit newlines.
				local count = 0
				local result = string.gsub(host.description, "\n", function(): string
					count += 1
					return if count < 3 then "\n" else ""
				end)
				t:add("[gray]" .. result):width(twidth):left():wrap()
				t:row()
			end

			local players = (if host.players == 0 then "[lightgray]" else "[accent]")
				.. host.players
				.. (if host.playerLimit > 0 then `[lightgray]/[accent]{host.playerLimit}` else "")
				.. "[lightgray]"
			local key = if host.players == 1 and host.playerLimit <= 0 then "players.single" else "players"
			t:add("[lightgray]" .. Core.bundle:format(key, { players })):left():row()

			local map = Core.bundle:format("save.map", { host.mapname })
			local mode = if host.modeName == nil then host.mode:toString() else host.modeName
			t:add((string.gsub(`[lightgray]{map}[lightgray] / {mode}`, "\n", " ")))
				:width(twidth)
				:left()
				:ellipsis(true)
				:row()

			if host.ping > 0 then
				t:add(`{utf8.char(Iconc.chartBar)} {host.ping}ms`):style(Styles.outlineLabel):color(Pal.gray):left()
			end
		end)
		:growY()
		:growX()
		:left()
		:bottom()
end

function JoinDialog.setup(self: any)
	local hosts, cont = self.hosts, self.cont
	self["local"]:clear()
	self.remote:clear()
	self.global:clear()
	local w = self:targetWidth()

	hosts:clear()
	--since the buttons are an overlay, make room for that
	hosts:marginBottom(70)

	self:section("@servers.local", self["local"], false)
	self:section("@servers.remote", self.remote, false)
	if Core.settings:getBool("communityservers", true) then
		self:section("@servers.global", self.global, true)
	end

	local pane = ScrollPane.new(hosts)
	pane:setFadeScrollBars(false)
	pane:setScrollingDisabled(true, false)

	self:setupRemote()

	cont:clear()
	cont:tableCons(function(t: any)
		t:add("@name"):padRight(10)
		t:field(Core.settings:getString("name"), function(text: string)
			Vars.player.name = text
			Core.settings:put("name", text)
		end)
			:grow()
			:pad(8)
			:maxTextLength(Vars.maxNameLength)

		local button = t:button(Tex.whiteui, Styles.squarei, 40, function()
			PaletteDialog.new():showCons(function(color: any)
				Vars.player.color:set(color)
				Core.settings:put("color-0", color:rgba8888())
			end)
		end)
			:size(54)
			:get()
		button:update(function()
			button:getStyle().imageUpColor = Vars.player.color
		end)
	end)
		:width(w)
		:height(70)
		:pad(4)
	cont:row()
	cont:add(pane):width(f32(f32(f32(w + 5) * self:columnCount()) + 33)):pad(0)
	cont:row()
end

function JoinDialog.section(self: any, label: string, servers: any, eye: boolean)
	local hosts, settings = self.hosts, Core.settings
	local coll = Collapser.new(servers, settings:getBool("collapsed-" .. label, false))
	coll:setDuration(f32(0.1))

	hosts
		:tableCons(function(name: any)
			name:add(label):pad(10):growX():left():color(Pal.accent)

			if eye then
				name:button(Icon.chartBar, Styles.emptyi, function()
					self.sortPing = not self.sortPing
					settings:put("sort-servers-ping", self.sortPing)
					self:refreshCommunity()
				end)
					:update(function(i: any)
						i:getStyle().imageUp = if self.sortPing then Icon.chartBar else Icon.players
					end)
					:size(40)
					:right()
					:padRight(3)
					:tooltipCons(true, function(t: any)
						t:background(Styles.black8):margin(4):label(function(): string
							return if self.sortPing then "@servers.sortping" else "@servers.sortplayers"
						end)
					end)

				name:button(Icon.eyeSmall, Styles.emptyi, function()
					self.showHidden = not self.showHidden
					self:refreshCommunity()
				end)
					:update(function(i: any)
						i:getStyle().imageUp = if self.showHidden then Icon.eyeSmall else Icon.eyeOffSmall
					end)
					:size(40)
					:right()
					:padRight(3)
					:tooltip("@servers.showhidden")
			end

			name:button(Icon.downOpen, Styles.emptyi, function()
				coll:toggle(false)
				settings:put("collapsed-" .. label, coll:isCollapsed())
			end)
				:update(function(i: any)
					i:getStyle().imageUp = if not coll:isCollapsed() then Icon.upOpen else Icon.downOpen
				end)
				:size(40)
				:right()
				:padRight(10)
		end)
		:growX()
	hosts:row()
	hosts:image():growX():pad(5):padLeft(10):padRight(10):height(3):color(Pal.accent)
	hosts:row()
	local width = f32(f32(self:targetWidth() + 5) * self:columnCount())
	if eye then
		hosts
			:tableCons(function(t: any)
				local function refresh()
					self:refreshCommunity()
				end
				t:add("@search"):padRight(10)
				t:field(self.serverSearch, function(text: string)
					self.serverSearch = JavaString.toLowerCase((string.gsub(JavaString.trim(text), " +", " ")))
				end)
					:grow()
					:pad(8)
					:get()
					:keyDown(KeyCode.enter, refresh)
				t:button(Icon.zoom, Styles.emptyi, refresh):size(54)
			end)
			:width(width)
			:height(70)
			:pad(4)
			:row()
	end
	hosts:add(coll):width(width)
	hosts:row()
end

function JoinDialog.refreshLocal(self: any)
	self.totalHosts = 0

	local list = self["local"]
	list:clear()
	list:background(nil)
	list:table(Tex.button, function(t: any)
		t:label(function(): string
			return `[accent]{Core.bundle:get("hosts.discovering.any")}{Strings.animated(Time.time, 4, 10, ".")}`
		end):pad(10)
	end):growX()
	Vars.net:discoverServers(function(host: any)
		self:addLocalHost(host)
	end, function()
		self:finishLocalHosts()
	end)
end

-- address.split(":"): the address and the port, for a string that has a colon. Java's split drops what is empty at the
-- end, and reading past what is left throws.
local function parts(address: string): (string, string)
	local split = string.split(address, ":")
	while split[#split] == "" do
		table.remove(split)
	end
	if #split < 2 then
		error(
			Throwable.new(
				"java.lang.ArrayIndexOutOfBoundsException",
				`Index {#split} out of bounds for length {#split}`
			),
			0
		)
	end
	return split[1], split[2]
end

-- Java's x instanceof Integer, of what a header counts.
local function counted(element: any): number?
	return if type(element.userObject) == "number" then element.userObject else nil
end

function JoinDialog.refreshCommunity(self: any)
	local cur = self.refreshes
	local global = self.global

	global:clear()
	global:background(nil)

	if not Vars.fetchedServers then
		JoinDialog.fetchServers()
	end

	--if the servers have been fetched, use the fetched list
	--otherwise use the cached list + the extra servers that may have been included by mods
	local servers = Vars.defaultServers
	if not Vars.fetchedServers then
		servers = self.tmpServers
		servers:clear()
		servers:addAll(Vars.cachedServers):addAll(Vars.defaultServers)
	end

	for i = 0, servers.size - 1 do
		local group = servers:get((i + servers.size // 2) % servers.size)
		local hidden = group:hidden()
		if hidden and not self.showHidden then
			continue
		end

		local groupTable: { any } = {}

		local favorite = group:favorite()
		if group.prioritized then
			self:addHeader(groupTable, group, hidden, favorite, false)
		elseif favorite then
			self:addHeader(groupTable, group, hidden, true, true) --weird behaviour if false?
		end
		--table containing all groups
		for _, address in group.addresses do
			local resaddress, resport = address, Vars.port
			if find(address, ":") then
				local from, to = parts(address)
				resaddress, resport = from, Strings.parseInt(to)
			end
			Vars.net:pingHost(resaddress, resport, function(res: any)
				if self.refreshes ~= cur then
					return
				end

				local serverSearch = self.serverSearch
				local function matches(text: string): boolean
					return find(Strings.stripColors(JavaString.toLowerCase(text)), serverSearch)
				end
				if
					serverSearch ~= ""
					and not (
						find(JavaString.toLowerCase(group.name), serverSearch)
						or matches(res.name)
						or matches(res.description)
						or matches(res.mapname)
						or (res.modeName ~= nil and matches(res.modeName))
					)
				then
					return
				end

				if groupTable[1] == nil or not groupTable[1].visibleField then
					self:addHeader(groupTable, group, hidden, favorite, true)
				end

				local needsSort = false
				local sortPing = self.sortPing

				--hub servers are ignored
				local count = counted(groupTable[1])
				if
					not sortPing
					and not find(JavaString.toLowerCase(Strings.stripColors(res.name)), "hub")
					and count ~= nil
				then
					--hack: apply large numerical offset to favorite servers
					local actualCount = if count >= favoriteCountOffset
						then res.players + favoriteCountOffset
						else res.players
					needsSort = actualCount > count
					groupTable[1].userObject = math.max(count, actualCount)
				end

				self:addCommunityHost(res, groupTable[2])

				if needsSort and not sortPing then
					--when the count changes, sort by player count, descending
					local oldChildren = tmpElements
					tmpElements:set(global:getChildren())
					oldChildren:sortFloatf(function(c: any): number
						local playerCount = counted(c)
						return if Obj.instanceOf(c, Table) and playerCount ~= nil then f32(-playerCount) else 0
					end)
					global:clearChildren()
					for _, child in oldChildren do
						global:add(child)
						global:row()
					end
				end

				groupTable[1]:margin(5)
				groupTable[1]:pack()
			end, function(_e: any) end)
		end
	end
end

-- groupTable is upstream's array of two: the group's own table, and the one of its servers.
function JoinDialog.addHeader(
	self: any,
	groupTable: { any },
	group: any,
	hidden: boolean,
	favorite: boolean,
	doInit: boolean
) -- outlined separately
	if groupTable[1] == nil then
		self.global
			:tableCons(function(t: any)
				groupTable[1] = t
			end)
			:with(function(t: any)
				t.userObject = if favorite then favoriteCountOffset else 0
			end)
			:fillX()
			:left()
			:row()
	end
	local outer = groupTable[1]
	outer:visible(function(): boolean
		return doInit
	end)
	if not doInit then
		return
	end

	outer
		:tableCons(function(head: any)
			local col = if group.prioritized then Pal.accent else Color.lightGray
			if group.name ~= "" then
				head:add(group.name):color(col):padRight(4)
			end
			head:image():height(3):growX():color(col)

			--button for showing/hiding servers
			local starred = ImageButton.ImageButtonStyle.new()
			starred.imageUpColor = if favorite then Pal.accent else Color.lightGray
			starred.imageDownColor = Color.white
			local star: any
			star = head
				:button(Icon.star, starred, function()
					group:setFavorite(not group:favorite())
					star:getStyle().imageUpColor = if group:favorite() then Pal.accent else Pal.lightishGray
				end)
				:size(40)
				:get()
			star:getStyle().imageUpColor = if favorite then Pal.accent else Pal.lightishGray

			--button for showing/hiding servers
			local eye: any
			eye = head:button(if hidden then Icon.eyeOffSmall else Icon.eyeSmall, Styles.grayi, function()
				group:setHidden(not group:hidden())
				eye:getStyle().imageUp = if group:hidden() then Icon.eyeOffSmall else Icon.eyeSmall
				if group:hidden() and not self.showHidden then
					outer:remove()
				end
			end)
				:size(40)
				:get()
			eye:addListener(Tooltip.new(function(t: any)
				t:background(Styles.black6):margin(4):label(function(): string
					return if not group:hidden() then "@server.shown" else "@server.hidden"
				end)
			end))
		end)
		:width(f32(self:targetWidth() * self:columnCount()))
		:padBottom(-2)
		:row()

	groupTable[2] = outer:row():table():top():left():grow():get()
end

function JoinDialog.columnCount(self: any): number
	local width = f32(f32(Core.graphics:getWidth() / Scl.scl()) * f32(0.9))
	return Mathf.clampInt(Num.toInt(f32(width / self:targetWidth())), 1, 4)
end

function JoinDialog.addCommunityHost(self: any, host: any, container: any)
	self.global:background(nil)
	local versionString = getVersionString(host)
	local w = self:targetWidth()

	container:left():top()

	local function connect()
		self:safeConnect(host.address, host.port, host.version)
	end
	local button: any
	button = container
		:buttonCons(function() end, self.styleField, function()
			if button:childrenPressed() then
				return
			end

			Events.fire(EventType.ClientPreConnectEvent.new(host))
			if not Core.settings:getBool("server-disclaimer", false) then
				Vars.ui:showCustomConfirm("@warning", "@servers.disclaimer", "@ok", "@back", function()
					Core.settings:put("server-disclaimer", true)
					connect()
				end, function()
					Core.settings:put("server-disclaimer", false)
				end)
			else
				connect()
			end
		end)
		:width(w)
		:padBottom(7)
		:padRight(4)
		:top()
		:left()
		:growY()
		:uniformY()
		:get()

	local inner = Table.new(Tex.whiteui)
	inner:setColor(Pal.gray)

	button:clearChildren()
	button:add(inner):height(45):growX()

	inner:add(`{host.name}   {versionString}`):left():padLeft(10):wrap():style(Styles.outlineLabel):growX()

	inner
		:button(Icon.add, Styles.emptyi, function()
			local server = Server.new()
			server:setIP(`{host.address}:{host.port}`)
			self.servers:add(server)
			self:saveServers()
			self:setupRemote()
			self:refreshRemote()
		end)
		:margin(3)
		:pad(8)
		:padRight(4)
		:top()
		:right()

	button:row()

	self:buildServer(host, button:tableCons(function() end):grow():get(), false, false)

	if container:getChildren().size % self:columnCount() == 0 then
		container:row()
	end
end

function JoinDialog.finishLocalHosts(self: any)
	local list = self["local"]
	if self.totalHosts == 0 then
		list:clear()
		list:background(Tex.button)
		list:add("@hosts.none"):pad(10)
		list:add():growX()
		list:button(Icon.refresh, function()
			self:refreshLocal()
		end)
			:pad(-12)
			:padLeft(0)
			:size(70)
	else
		list:background(nil)
	end
end

function JoinDialog.addLocalHost(self: any, host: any)
	local list = self["local"]
	if self.totalHosts == 0 then
		list:clear()
	end
	list:background(nil)
	self.totalHosts += 1
	local w = self:targetWidth()

	if list:getChildren().size % self:columnCount() == 0 then
		list:row()
	end

	list:buttonCons(
		function(b: any)
			self:buildServer(host, b, true, true)
		end,
		self.styleField,
		function()
			Events.fire(EventType.ClientPreConnectEvent.new(host))
			self:safeConnect(host.address, host.port, host.version)
		end
	)
		:width(w)
		:top()
		:left()
		:pad(2)
		:growY()
end

function JoinDialog.connect(self: any, ip: string, port: number)
	local ui = Vars.ui
	if JavaString.trim(Vars.player.name) == "" then
		ui:showInfo("@noname")
		return
	end

	ui.loadfrag:show("@connecting")

	ui.loadfrag:setButton(function()
		ui.loadfrag:hide()
		Vars.netClient:disconnectQuietly()
	end)

	ui.editor:hide()

	Time.runTask(2, function()
		Vars.logic:reset()
		Vars.net:reset()
		Vars.netClient:beginConnecting()
		self.lastIp, self.lastPort = ip, port
		Vars.net:connect(ip, port, function()
			if Vars.net:client() then
				self:hide()
				self.addField:hide()
			end
		end)
	end)
end

function JoinDialog.reconnect(self: any)
	local loadfrag = Vars.ui.loadfrag
	if self.lastIp == nil or self.lastIp == "" then
		return
	end
	loadfrag:show("@reconnecting")

	-- Whether there was a ping to stop.
	local function stop(): boolean
		if self.ping == nil then
			return false
		end
		self.ping:cancel()
		self.ping = nil
		return true
	end

	self.ping = Timer.schedule(function()
		Vars.net:pingHost(self.lastIp, self.lastPort, function(_host: any)
			if stop() then
				self:connect(self.lastIp, self.lastPort)
			end
		end, function(_exception: any) end)
	end, 1, 1)

	loadfrag:setButton(function()
		loadfrag:hide()
		stop()
	end)
end

function JoinDialog.safeConnect(self: any, ip: string, port: number, version: number)
	if version ~= Version.build and Version.build ~= -1 and version ~= -1 then
		local reason: any = if version > Version.build then KickReason.clientOutdated else KickReason.serverOutdated
		Vars.ui:showInfo(
			`[scarlet]{reason:toString()}\n[]{Core.bundle:format("server.versions", { Version.build, version })}`
		)
	else
		self:connect(ip, port)
	end
end

function JoinDialog.targetWidth(_self: any): number
	return math.min(f32(f32(Core.graphics:getWidth() / Scl.scl()) * f32(0.9)), 550)
end

-- Private.
function JoinDialog.loadServers(self: any)
	local settings = Core.settings
	self.sortPing = settings:getBool("sort-servers-ping", true)
	self.servers = settings:getJson("servers", Seq, Server, Seq.new)

	--load imported legacy data
	if settings:has("server-list") then
		self.servers = (require :: any)("../../io/versions/LegacyIO").readServers()
		settings:remove("server-list")
	end

	JoinDialog.fetchServers()
end

-- Private.
function JoinDialog.saveServers(self: any)
	Core.settings:putJson("servers", Server, self.servers)
end

function JoinDialog.new(): JoinDialog
	local self = setmetatable({}, JoinDialog)
	JoinDialog.construct(self)
	return self
end

Class.define(JoinDialog, {
	name = "mindustry.ui.dialogs.JoinDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})
Class.define(Server, {
	name = "mindustry.ui.dialogs.JoinDialog$Server",
	kind = "class",
	make = "0",
	nulls = { "ip" },
	fields = { "ip:java.lang.String", "port:int" },
})

return table.freeze(JoinDialog) :: any

--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/LogicBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the overloads that take a type of their own have its name, links are looked at when one may have changed, and the deflated program is kept for the next save.

-- A logic processor: its building holds program text and named links to
-- nearby buildings and runs instructionsPerTick of them a tick within
-- range. A privileged processor (a world processor) runs anywhere, at
-- up to maxInstructionsPerTick, and can only be edited in the editor,
-- over a playtesting map or where the rules allow. The program and its
-- links travel as one deflated config: a version byte, the code's
-- bytes, then each link's name and position (compress, pointConfig).
--
-- The translation: byte[].class, String.class, Character.class and
-- Integer.class, the config keys, are Block.BYTE_ARRAY, Block.STRING,
-- Block.CHARACTER and Block.INTEGER (Block's header). A byte array is a
-- buffer, as the stream modules hold one, code is its UTF-8 bytes
-- (Vars' charset upstream), a character config is its code unit held
-- as a number, and compress of a string and of bytes are one function
-- told apart by the argument, as Vec2's class overloads are. Links are
-- LogicBlock.LogicLink, upstream's nested class, and Tmp.p1, the
-- transformed point, is a Point2 this module keeps. LogicBuild's
-- read(LVar, LVar) and write(LVar, LVar) are readLVar and writeLVar,
-- and executor.links is a Luau array of the valid links' buildings,
-- with false for one that is gone since its link was last checked (null
-- upstream), so the rest keep their places.
-- What Java catches and ignores stays ignored, but not a path the port
-- lacks: that error goes on.
local Block = require("../../Block")
local Bits = require("../../../arc/struct/Bits")
local Align = require("../../../arc/util/Align")
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fonts = require("../../../ui/Fonts")
local GlyphLayout = require("../../../arc/graphics/g2d/GlyphLayout")
local Pools = require("../../../arc/util/pooling/Pools")
local Scl = require("../../../arc/scene/ui/layout/Scl")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local ByteArrayInputStream = require("../../../java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../java/ByteArrayOutputStream")
local Core = require("../../../arc/Core")
local DataInputStream = require("../../../java/DataInputStream")
local DataOutputStream = require("../../../java/DataOutputStream")
local DeflaterOutputStream = require("../../../java/DeflaterOutputStream")
local Drawf = require("../../../graphics/Drawf")
local Env = require("../../meta/Env")
local InflaterInputStream = require("../../../java/InflaterInputStream")
local FloatSeq = require("../../../arc/struct/FloatSeq")
local Graphics = require("../../../arc/Graphics")
local Groups: any = require("../../../gen/Groups")
local Icon: any = require("../../../gen/Icon")
local Idle = require("../../../entities/Idle")
local Integer = require("../../../java/Integer")
local IntSeq = require("../../../arc/struct/IntSeq")
local IntSet = require("../../../arc/struct/IntSet")
local JavaNumber = require("../../../java/JavaNumber")
local JavaString = require("../../../java/JavaString")
local LAssembler: any = require("../../../logic/LAssembler")
local LExecutor: any = require("../../../logic/LExecutor")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local ObjectIntMap = require("../../../arc/struct/ObjectIntMap")
local Pal = require("../../../graphics/Pal")
local Point2 = require("../../../arc/math/geom/Point2")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Strings = require("../../../arc/util/Strings")
local Structs = require("../../../arc/util/Structs")
local Styles: any = require("../../../ui/Styles")
local TypeIO: any = require("../../../io/TypeIO")
local Vars = require("../../../Vars")
local lazy = require("../../../java/lazy")
local World = require("../../../core/World")

local logicAI = lazy(function(): any
	return (require :: any)("../../../ai/types/LogicAI")
end)

-- Num.f32, inlined here.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local LogicBlock = setmetatable({}, Block)
LogicBlock.__index = LogicBlock

export type LogicBlock = any

local maxByteLen = 1024 * 100
local maxCompressedLen = 16000
local maxLinks = 6000
LogicBlock.maxNameLength = 32

local usedBuildings = IntSet.new()
local waitIndices = IntSeq.new()
local waitValues = FloatSeq.new()

local LogicLink = {}
LogicLink.__index = LogicLink
LogicBlock.LogicLink = LogicLink

export type LogicLink = any

function LogicLink.new(x: number, y: number, name: string, valid: boolean): LogicLink
	local self = setmetatable({}, LogicLink)
	self.x = x
	self.y = y
	self.name = name
	self.valid = valid
	self.lastBuild = nil
	self.logicVar = nil
	-- The building that validLink was last true for, or nil, and the tile that the link is to (linked).
	self.held = nil
	self.tile = nil
	return self
end

function LogicLink.trySet(self: LogicLink, exec: any, value: any)
	if self.logicVar ~= nil then
		self.logicVar:setlink(value)
	else
		self.logicVar = exec:optionalVar(self.name)
		if self.logicVar ~= nil then
			self.logicVar:setlink(value)
		end
	end
end

function LogicLink.copy(self: LogicLink): LogicLink
	return LogicLink.new(self.x, self.y, self.name, self.valid)
end

local tmpPoint = Point2.new(0, 0)

function LogicBlock.construct(self: LogicBlock, name: string)
	Block.construct(self, name)
	self.maxInstructionScale = 5
	self.instructionsPerTick = 1
	--privileged only
	self.maxInstructionsPerTick = 40
	self.range = 8 * 10

	self.update = true
	self.solid = true
	self.configurable = true
	self.group = BlockGroup.logic
	self.schematicPriority = 5
	self.ignoreResizeConfig = true
	self.drawCached = true
	self.drawDynamic = false

	--universal, no real requirements
	self.envEnabled = Env.any

	self:config(Block.BYTE_ARRAY, function(build: any, data: buffer)
		if not self:accessible() then
			return
		end

		build:readCompressed(data, true)
	end)

	self:config(Block.STRING, function(build: any, data: string?)
		if not self:accessible() or not self.privileged then
			return
		end

		if data ~= nil and JavaString.length(data) < LogicBlock.maxNameLength then
			build.tag = data
		end
	end)

	self:config(Block.CHARACTER, function(build: any, data: number)
		if not self:accessible() or not self.privileged then
			return
		end

		build.iconTag = data
	end)

	self:config(Block.INTEGER, function(entity: any, pos: number)
		if not self:accessible() then
			return
		end

		--if there is no valid link in the first place, nobody cares
		local world: any = Vars.world
		if not entity:validLink(world:build(pos)) then
			return
		end
		local lbuild = world:build(pos)
		local x, y = lbuild:tileX(), lbuild:tileY()
		local oldSize = entity.links.size

		entity.links:removeAll(function(l: any): boolean
			local remove = world:build(l.x, l.y) == lbuild
			if remove then
				l:trySet(entity.executor, nil)
			end
			return remove
		end)

		if oldSize > entity.links.size then --check whether any were removed
			--re-enable the target when unlinking
			if lbuild.block.autoResetEnabled and lbuild.lastDisabler == entity then
				Idle.changed(lbuild)
				lbuild.enabled = true
			end
		else
			local link = LogicLink.new(x, y, entity:findLinkName(lbuild.block), true)
			link:trySet(entity.executor, lbuild)
			entity.links:add(link)
		end

		entity:updateLinks()
	end)
end

function LogicBlock.new(name: string): LogicBlock
	local self = setmetatable({}, LogicBlock)
	LogicBlock.construct(self, name)
	return self
end

function LogicBlock.checkForceDark(self: LogicBlock, _tile: any): boolean
	return not self:accessible()
end

function LogicBlock.accessible(self: LogicBlock): boolean
	return not self.privileged
		or Vars.state.rules.editor
		or (Vars.state :: any).playtestingMap ~= nil
		or Vars.state.rules.allowEditWorldProcessors
end

function LogicBlock.canBreak(self: LogicBlock, _tile: any): boolean
	return self:accessible()
end

function LogicBlock.getLinkName(block: any): string
	local name: string = block.name
	if string.find(name, "-", 1, true) ~= nil then
		-- Java's split drops trailing empty pieces.
		local split: { string } = {}
		local at = 1
		while true do
			local found = string.find(name, "-", at, true)
			if found == nil then
				table.insert(split, string.sub(name, at))
				break
			end
			table.insert(split, string.sub(name, at, found - 1))
			at = found + 1
		end
		while #split > 0 and split[#split] == "" do
			table.remove(split)
		end
		--filter out 'large' at the end of block names
		if #split >= 2 and (split[#split] == "large" or Strings.canParseFloat(split[#split])) then
			name = split[#split - 1]
		else
			name = split[#split]
		end
	end
	return name
end

-- compress(String code, links) and compress(byte[] bytes, links): one function, told apart by the argument.
function LogicBlock.compress(codeOrBytes: string | buffer, links: any): buffer
	local bytes: buffer = if type(codeOrBytes) == "string"
		then buffer.fromstring(codeOrBytes)
		else codeOrBytes :: buffer
	local baos = ByteArrayOutputStream.new()
	local stream = DataOutputStream.new(DeflaterOutputStream.new(baos))

	--current version of config format
	stream:write(1)

	--write string data
	stream:writeInt(buffer.len(bytes))
	stream:write(bytes)

	stream:writeInt(links.size)
	for _, link in links do
		stream:writeUTF(link.name)
		stream:writeShort(link.x)
		stream:writeShort(link.y)
	end

	stream:close()

	return baos:toByteArray()
end

function LogicBlock.setStats(self: LogicBlock)
	Block.setStats(self)

	if not self.privileged then
		self.stats:add(Stat.linkRange, f32(self.range / 8), StatUnit.blocks)
		self.stats:add(Stat.instructions, self.instructionsPerTick * 60, StatUnit.perSecond)
	end
end

function LogicBlock.drawPlace(self: LogicBlock, x: number, y: number, _rotation: number, _valid: boolean)
	if self.privileged then
		return
	end

	Drawf.circles(f32(x * Vars.tilesize + self.offset), f32(y * Vars.tilesize + self.offset), self.range)
end

-- Whether an error is a java.io.IOException: what a stream that is cut short or malformed throws.
local function isIOException(err: any): boolean
	local name = string.match(tostring(err), "^(%a+Exception)")
	return name == "EOFException" or name == "IOException" or name == "UTFDataFormatException" or name == "ZipException"
end

function LogicBlock.pointConfig(_self: LogicBlock, config: any, transformer: (any) -> ()): any
	if type(config) == "buffer" and buffer.len(config) <= maxCompressedLen then
		local ok, result = pcall(function(): buffer
			local stream = DataInputStream.new(InflaterInputStream.new(ByteArrayInputStream.new(config)))
			--discard version for now
			stream:read()

			local bytelen = stream:readInt()

			if bytelen > maxByteLen then
				error(`Logic data too long or malformed! Length: {bytelen}`, 0)
			end

			local bytes = buffer.create(bytelen)
			stream:readFully(bytes)

			local total = math.min(stream:readInt(), maxLinks)

			local links = Seq.new()

			for _ = 1, total do
				local linkName = DataInputStream.readUTF(stream)
				local x, y = stream:readShort(), stream:readShort()

				tmpPoint:set(x, y)
				transformer(tmpPoint)
				links:add(LogicLink.new(tmpPoint.x, tmpPoint.y, linkName, true))
			end

			return LogicBlock.compress(bytes, links)
		end)
		if ok then
			return result
		elseif not isIOException(result) then
			error(result, 0)
		end
		--error should not be logged
	end
	return config
end

-- Runs what Java wraps in a try that ignores the exception: whether it finished. What the port lacks isn't ignored.
local function try(fn: () -> ()): boolean
	local ok, err = pcall(fn :: any)
	if not ok and string.find(tostring(err), "not yet ported", 1, true) ~= nil then
		error(err, 0)
	end
	return ok
end

local constructBlock = lazy(function(): any
	return (require :: any)("../../../world/blocks/ConstructBlock")
end)

-- Java's `other instanceof ConstructBuild`, kept by the building's class: every link asks it every tick.
local constructClasses: { [any]: boolean } = {}
local function isConstructBuild(other: any): boolean
	local class = getmetatable(other)
	local known = constructClasses[class]
	if known == nil then
		known = Building.instanceOf(other, constructBlock().ConstructBuild)
		constructClasses[class] = known
	end
	return known
end

-- Java's `x instanceof Unit`, as LExecutor tells one.
local function isUnit(x: any): boolean
	return type(x) == "table" and type(x.resetController) == "function"
end

-- Java's LogicBlock.LogicBuild.
local LogicBuild: any = setmetatable({}, Building)
LogicBuild.__index = LogicBuild
LogicBlock.LogicBuild = LogicBuild
LogicBlock.buildClass = LogicBuild

function LogicBuild.construct(self: any, block: any)
	Building.construct(self, block)
	-- logic "source code" as list of asm statements
	self.code = ""
	self.executor = LExecutor.new()
	self.accumulator = 0
	self.links = Seq.new()
	self.linkMap = nil
	self.checkedDuplicates = false

	self.ipt = block.instructionsPerTick
	-- Display name, for convenience. This is currently only available for world processors.
	self.tag = nil
	self.iconTag = 0
	self.linksVar = nil

	-- Block of code to run after load.
	self.loadBlock = nil
	-- What packed() made last, or false.
	self.packed = false

	self.executor.privileged = block.privileged
	self.executor.build = self
end

function LogicBuild.readCompressed(self: any, data: buffer, relative: boolean)
	--invalid logic doesn't matter here
	try(function()
		local stream = DataInputStream.new(InflaterInputStream.new(ByteArrayInputStream.new(data)))
		local version = stream:read()

		local bytelen = stream:readInt()
		if bytelen > maxByteLen then
			error(`Malformed logic data! Length: {bytelen}`, 0)
		end
		local bytes = buffer.create(bytelen)
		stream:readFully(bytes)

		self.links:clear()

		local total = math.min(stream:readInt(), maxLinks)

		if version == 0 then
			--old version just had links, ignore those

			for _ = 1, total do
				stream:readInt()
			end
		else
			usedBuildings:clear()
			for _ = 1, total do
				local name = DataInputStream.readUTF(stream)
				local x, y = stream:readShort(), stream:readShort()

				if relative then
					x = Num.int16(x + self:tileX())
					y = Num.int16(y + self:tileY())
				end

				local build = (Vars.world :: any):build(x, y)

				if build ~= nil then
					if not usedBuildings:add(build.id) then
						continue
					end
					local bestName = LogicBlock.getLinkName(build.block)
					if string.sub(name, 1, #bestName) ~= bestName then
						name = self:findLinkName(build.block)
					end
				end

				self.links:add(LogicLink.new(x, y, name, false))
			end
		end

		self:updateCode(JavaString.fromBytes(buffer.tostring(bytes)))
	end)
end

function LogicBuild.findLinkName(self: any, block: any): string
	local bname = LogicBlock.getLinkName(block)
	local taken = Bits.new(self.links.size)
	local max = 1

	for _, others in self.links do
		if string.sub(others.name, 1, #bname) == bname then
			local num = string.sub(others.name, #bname + 1)
			--ignore failed parsing, it isn't relevant
			local ok, val = pcall(Integer.parseInt, num)
			if ok then
				taken:set(val)
				max = math.max(val, max)
			end
		end
	end

	local outnum = 0

	for i = 1, max + 1 do
		if not taken:get(i) then
			outnum = i
			break
		end
	end

	return bname .. outnum
end

function LogicBuild.updateCode(self: any, str: string?, keep: boolean?, assemble: ((any) -> ())?)
	self.linkMap = nil
	if str == nil then
		return
	end
	self.code = str

	local world: any, executor = Vars.world, self.executor
	local ok = try(function()
		--create assembler to store extra variables
		local asm = LAssembler.assemble(str, self.block.privileged)

		--store connections
		for _, link in self.links do
			link.valid = self:validLink(world:build(link.x, link.y))
			if link.valid then
				link.logicVar = asm:putConst(link.name, world:build(link.x, link.y))
			end
		end

		--store link objects
		self:storeLinks()

		self.linksVar = asm:putConst("@links", #executor.links)
		asm:putConst("@ipt", self.block.instructionsPerTick)

		local oldUnit: any = nil

		if keep then
			oldUnit = executor.unit.objval
			--store any older variables
			for _, var in executor.vars do
				if not var.constant then
					local dest = asm:getVar(var.name)
					if dest ~= nil and not dest.constant then
						dest:set(var)
					end
				end
			end
		end

		--inject any extra variables
		if assemble ~= nil then
			assemble(asm)

			local unit = asm:getVar("@unit")
			if oldUnit == nil and unit ~= nil and isUnit(unit.objval) then
				oldUnit = unit.objval
			end
		end

		asm:getVar("@this"):setconst(self)
		asm:putConst("@thisx", World.conv(self.x))
		asm:putConst("@thisy", World.conv(self.y))

		executor:load(asm)
		executor.unit.objval = oldUnit
		executor.unit.isobj = true
	end)
	if not ok then
		--handle malformed code and replace it with nothing
		self.code = ""
		executor:load(LAssembler.assemble(self.code, self.block.privileged))
	end
end

-- The executor's links and their ids, from the valid ones here: a loop upstream writes out in updateCode and updateLinks.
function LogicBuild.storeLinks(self: any)
	local executor = self.executor
	local links: { any } = {}
	executor.linkIds:clear()

	for _, link in self.links do
		if link.valid then
			local build = (Vars.world :: any):build(link.x, link.y)
			table.insert(links, build or false)
			if build ~= nil then
				executor.linkIds:add(build.id)
			end
		end
	end
	executor.links = links
end

--editor-only processors cannot be damaged or destroyed
function LogicBuild.collide(self: any, _other: any): boolean
	return not self.block.privileged or self.block.destructible
end

function LogicBuild.displayable(self: any): boolean
	return self.block:accessible()
end

function LogicBuild.damage(self: any, amount: number)
	if not self.block.privileged or self.block.destructible then
		Building.damage(self, amount)
	end
end

function LogicBuild.removeFromProximity(self: any)
	Building.removeFromProximity(self)

	for _, link in self.executor.links do
		if not link.enabled and link.lastDisabler == self then
			Idle.changed(link)
			link.enabled = true
		end
	end
end

function LogicBuild.getCursor(self: any): any
	return if not self.block:accessible() then Graphics.Cursor.SystemCursor.arrow else Building.getCursor(self)
end

--logic blocks cause write problems when picked up
function LogicBuild.canPickup(_self: any): boolean
	return false
end

function LogicBuild.range(self: any): number
	return self.block.range
end

-- Whether all that validLink goes by is still as it was when it last held for each link: nothing else of a building in its place changes.
local function linked(self: any): boolean
	local links, team, block = self.links, self.team, self.block
	local items: { any } = links.items
	local other = nil
	if block.privileged then
		-- it links to any team, but for one that a rule may forbid
		local rules = Vars.state.rules
		team, other = nil, if rules.worldProcessorPlayerLink then nil else rules.defaultTeam
	end
	for i = 1, links.size do
		local l = items[i]
		local held = l.held
		if held == nil then
			-- Nothing was there, and nothing is.
			if l.valid or l.lastBuild ~= nil or l.tile == nil or l.tile.build ~= nil then
				return false
			end
		elseif l.tile.build ~= held or l.lastBuild ~= held or not l.valid or held.dead then
			return false
		elseif held.team ~= team and (team ~= nil or held.team == other) then
			return false
		end
	end
	return true
end

function LogicBuild.updateTile(self: any)
	self:checkReadCode()

	local world: any, executor, links = Vars.world, self.executor, self.links
	executor.team = self.team

	if not self.checkedDuplicates then
		self.checkedDuplicates = true
		local removal = IntSet.new()
		local removeLinks = Seq.new()
		for _, link in links do
			local build = world:build(link.x, link.y)
			if build ~= nil then
				if not removal:add(build.id) then
					removeLinks:add(link)
				end
			end
		end
		links:removeAll(removeLinks)
	end

	--check for previously invalid links to add after configuration
	local changed, updates = false, not linked(self)

	while updates do
		updates = false

		for i = 0, links.size - 1 do
			local l = links:get(i)
			l.held, l.tile = nil, nil

			local cur = world:build(l.x, l.y)

			local valid = self:validLink(cur)
			local lastBlock = if l.lastBuild == nil then nil else l.lastBuild.block
			if l.lastBuild == nil then
				l.lastBuild = cur
			end
			if valid == l.valid and l.lastBuild == cur then
				l.held, l.tile = if valid then cur else nil, world:tile(l.x, l.y)
			end
			if valid ~= l.valid or l.lastBuild ~= cur then
				l.lastBuild = cur
				changed = true
				l.valid = valid

				l:trySet(executor, nil) --always clear old variable, it may get a new name

				if valid then
					local linkName = LogicBlock.getLinkName(cur.block)
					if
						(lastBlock ~= nil and cur.block ~= lastBlock)
						--links don't store the type of block they used to be in saves, so when a link becomes valid, the only way to make sure the name is correct is an expensive string startsWith check
						or (lastBlock == nil and string.sub(l.name, 1, #linkName) ~= linkName)
					then
						l.logicVar = nil --name was reassigned because block type changed, the old cached logic var is no longer relevant
						l.name = ""
						l.name = self:findLinkName(cur.block)
					end

					--remove redundant links
					links:removeAll(function(o: any): boolean
						local remove = world:build(o.x, o.y) == cur and o ~= l
						if remove then
							o:trySet(executor, nil) --clear value when removing the link
						end
						return remove
					end)

					--set the newly assigned building value
					l:trySet(executor, cur)

					--break to prevent concurrent modification
					updates = true
					break
				end
			end
		end
	end

	if changed then
		self:updateLinks()
	end

	if Vars.state.rules.disableWorldProcessors and self.block.privileged then
		return
	end

	if self.enabled and executor:initialized() then
		local most = self.block.maxInstructionScale * self.ipt
		if self.accumulator > most then
			self.accumulator = most
		end

		-- upstream's loop over runOnce
		self.accumulator = executor:runWhile(self.accumulator)

		-- Do not move in front of the loop, otherwise the curTime accumulated in WaitI
		-- may get out of sync with the accumulator increase.
		self.accumulator = f32(self.accumulator + f32(self:edelta() * self.ipt))
	end
end

function LogicBuild.updateLinks(self: any)
	if self.linksVar == nil then
		return
	end

	self:storeLinks()

	self.linksVar.numval = #self.executor.links
end

function LogicBuild.readable(self: any, exec: any): boolean
	return self:isValid() and (exec.privileged or (self.team == exec.team and not self.block.privileged))
end

function LogicBuild.readLVar(self: any, position: any, output: any)
	if position.isobj and type(position.objval) == "string" then
		local varName = position.objval
		local ret = self.executor:optionalVar(varName)
		if ret == nil then
			output:setobj(self:optionalLink(varName))
			return
		end
		if output.constant then
			return
		end
		output:set(ret)
	else
		-- An index off either end is nil, as upstream's bounds check makes it.
		output:setobj(self.executor.links[position:numi() + 1] or nil)
	end
end

function LogicBuild.optionalLink(self: any, name: string?): any
	if name == nil or name == "" then
		return nil
	end
	-- Quick check the name can even be a link to avoid building/using the map needlessly
	if string.match(name :: string, "%d$") == nil then
		return nil
	end

	if self.linkMap == nil then
		self.linkMap = ObjectIntMap.new()
		for i = 0, self.links.size - 1 do
			self.linkMap:put(self.links:get(i).name, i)
		end
	end
	local index = self.linkMap:get(name, -1)
	return if index >= 0
			and index < self.links.size
			and self.links:get(index).valid
		then self.links:get(index).lastBuild
		else nil
end

function LogicBuild.writable(self: any, exec: any): boolean
	return self:readable(exec)
end

function LogicBuild.writeLVar(self: any, position: any, value: any)
	if position.isobj and type(position.objval) == "string" then
		local at = self.executor:optionalVar(position.objval)
		if at == nil or at.constant then
			return
		end
		at:set(value)
	end
end

function LogicBuild.config(self: any): buffer
	return LogicBlock.compress(self.code, self:relativeConnections())
end

function LogicBuild.relativeConnections(self: any): any
	local copy = Seq.new(self.links.size)
	for _, l in self.links do
		local c = l:copy()
		c.x -= self:tileX()
		c.y -= self:tileY()
		copy:add(c)
	end
	return copy
end

function LogicBuild.drawConfigure(self: any)
	Building.drawConfigure(self)

	if not self.block.privileged then
		Drawf.circles(self.x, self.y, self.block.range)
	end

	for _, l in self.links do
		local build = Vars.world:build(l.x, l.y)
		if self:validLink(build) then
			Drawf.square(build.x, build.y, f32(f32(build.block.size * Vars.tilesize / 2) + 1), Pal.place)
		end
	end

	--draw top text on separate layer
	for _, l in self.links do
		local build = Vars.world:build(l.x, l.y)
		if self:validLink(build) then
			build.block:drawPlaceText(l.name, build:tileX(), build:tileY(), true)
		end
	end
end

function LogicBuild.drawSelect(self: any)
	if not self.block:accessible() then
		return
	end

	Groups.unit:each(function(u: any): boolean
		local ai = u.controller
		return logicAI().instanceOf(ai) and ai.controller == self
	end, function(unit: any)
		Drawf.square(unit.x, unit.y, unit.hitSize, f32(unit.rotation + 45))
	end)

	--draw tag over processor (world processor only)
	local renderer: any = Vars.renderer
	if not (renderer.pixelate or not self.block.privileged or self.tag == nil or self.tag == "") then
		local font = Fonts.outline
		local l = Pools.obtain(GlyphLayout, GlyphLayout.new :: any)
		local ints = font:usesIntegerPositions()
		font:getData():setScale(f32(0.25 / Scl.scl(1)))
		font:setUseIntegerPositions(false)

		l:setText(font, self.tag, Color.white, 90, Align.left, true)
		local offset = 1

		Draw.color()
		font:setColor(1, 1, 1, 0.5)
		font:draw(
			self.tag,
			f32(self.x - f32(l.width / 2)),
			f32(f32(f32(self.y + Vars.tilesize) + 2) - offset),
			90,
			Align.left,
			true
		)
		font:setUseIntegerPositions(ints)

		font:getData():setScale(1)

		Pools.free(l)
	end

	if self.iconTag ~= 0 then
		local icon = Fonts.getLargeIcon(Fonts.unicodeToName(self.iconTag) :: any)
		if icon:found() then
			Draw.alpha(0.5)

			Draw.rect(icon, self.x, self.y, Vars.tilesize, f32(Vars.tilesize / icon:ratio()))

			Draw.color()
		end
	end
end

function LogicBuild.validLink(self: any, other: any): boolean
	if other == nil or not other:isValid() then
		return false
	end
	local block, target = self.block, other.block
	if block.privileged then
		local rules = Vars.state.rules
		if not rules.worldProcessorPlayerLink and other.team == rules.defaultTeam then
			return false
		end
	else
		if target.privileged or other.team ~= self.team then
			return false
		end
		-- other.within(this, range + other.block.size * tilesize / 2f), without its six calls.
		local range = f32(block.range + f32(f32(target.size * Vars.tilesize) / 2))
		local xd, yd = f32(self.x - other.x), f32(self.y - other.y)
		if not (f32(f32(xd * xd) + f32(yd * yd)) < f32(range * range)) then
			return false
		end
	end
	return not isConstructBuild(other)
end

function LogicBuild.shouldShowConfigure(self: any, _player: any): boolean
	return self.block:accessible()
end

function LogicBuild.buildConfiguration(self: any, table: any)
	table
		:button(Icon.pencil, Styles.cleari, function()
			self:showEditDialog()
		end)
		:size(40)
end

function LogicBuild.showEditDialog(self: any, forceEditor: boolean?)
	Vars.ui.logic:show(self.code, self.executor, self.block.privileged, function(code: string)
		local prev = Vars.state.rules.editor
		--this is a hack to allow configuration to work correctly in the editor for privileged processors
		if forceEditor then
			Vars.state.rules.editor = true
		end
		local bytes = LogicBlock.compress(code, self:relativeConnections())
		if buffer.len(bytes) > maxCompressedLen then
			Vars.ui:showErrorMessage(
				Core.bundle:format("logic.error.toolong", { maxCompressedLen, buffer.len(bytes) } :: { any })
			)
		else
			self:configure(bytes)
			Vars.state.rules.editor = prev
		end
	end)
end

function LogicBuild.onConfigureBuildTapped(self: any, other: any): boolean
	if self == other or not self.block:accessible() then
		self:deselect()
		return false
	end

	if self:validLink(other) then
		self:configure(other:pos())
		return false
	end

	return Building.onConfigureBuildTapped(self, other)
end

function LogicBuild.version(_self: any): number
	return 5
end

-- Not upstream's: compress(code, links) as it was made last, if neither has changed since. It takes a millisecond or two for a map's program, and
-- each save and each player who joins has it written.
local function packed(self: any): buffer
	local names = {}
	for _, link in self.links do
		table.insert(names, `{link.name} {link.x} {link.y}`)
	end
	local links = table.concat(names, ",")
	local kept = self.packed
	if not kept or kept.code ~= self.code or kept.links ~= links then
		kept = { code = self.code, links = links, bytes = LogicBlock.compress(self.code, self.links) }
		self.packed = kept
	end
	return kept.bytes
end

function LogicBuild.write(self: any, write: any)
	Building.write(self, write)

	local block, executor = self.block, self.executor
	local compressed = packed(self)
	write:i(buffer.len(compressed))
	write:b(compressed)

	local writeUnit = executor.unit ~= nil and executor.unit.objval ~= nil

	--only write non-null values; constants cannot be contained in executor.vars
	local count = Structs.count(executor.vars, function(v: any): boolean
		return not (v.isobj and v.objval == nil)
	end) + (if writeUnit then 1 else 0)

	write:i(count)

	--the unit is technically a constant that isn't the variable pool, so write that separately
	if writeUnit then
		write:str("@unit")
		TypeIO.writeObject(write, executor.unit.objval)
	end

	for _, v in executor.vars do
		--null is the default variable value, so waste no time serializing that
		if v.isobj and v.objval == nil then
			continue
		end

		--write the name and the object value
		write:str(v.name)

		if v.isobj then
			TypeIO.writeObject(write, v.objval)
		else
			TypeIO.writeObjectDouble(write, v.numval)
		end
	end

	--no memory
	write:i(0)

	if block.privileged then
		write:s(Mathf.clampInt(self.ipt, 1, block.maxInstructionsPerTick))
	else
		write:s(
			if self.ipt == block.instructionsPerTick then 0 else Mathf.clampInt(self.ipt, 1, block.instructionsPerTick)
		)
	end

	TypeIO.writeString(write, self.tag)
	write:s(self.iconTag)

	waitIndices:clear()
	waitValues:clear()
	for i, instruction in executor.instructions do
		if getmetatable(instruction) == LExecutor.WaitI then
			waitValues:add(instruction.curTime)
			waitIndices:add(i - 1)
		end
	end

	write:s(waitIndices.size)
	for i = 0, waitIndices.size - 1 do
		write:s(waitIndices:get(i))
		write:f(waitValues:get(i))
	end

	write:f(self.accumulator)
end

function LogicBuild.checkReadCode(self: any)
	if self.loadBlock ~= nil then
		self.loadBlock()
		self.loadBlock = nil
	end
end

function LogicBuild.afterReadAll(self: any)
	self:checkReadCode()
end

function LogicBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)

	local block = self.block
	if revision >= 1 then
		local bytes = buffer.create(read:i())
		read:b(bytes)
		self:readCompressed(bytes, false)
	else
		self.code = read:str()
		self.links:clear()
		local total = read:s()
		for _ = 1, total do
			read:i()
		end
	end

	local varcount = read:i()

	--variables need to be temporarily stored in an array until they can be used
	local names: { string } = {}
	local values: { any } = {}

	for i = 1, varcount do
		names[i] = read:str()
		values[i] = TypeIO.readObjectBoxed(read, true)
	end

	local memory = read:i()
	--skip memory, it isn't used anymore
	read:skip(memory * 8)

	if block.privileged and revision >= 2 then
		self.ipt = Mathf.clampInt(read:s(), 1, block.maxInstructionsPerTick)
	end

	if not block.privileged and revision >= 5 then
		local iptR = read:s()
		if iptR ~= 0 then
			self.ipt = Mathf.clampInt(iptR, 1, block.instructionsPerTick)
		end
	end

	if revision >= 3 then
		self.tag = TypeIO.readString(read)
		self.iconTag = read:us()
	end

	local readIndices = IntSeq.new()
	local readValues = FloatSeq.new()

	--read wait times into list for processing once the asm is loaded
	if revision >= 4 then
		local waits = read:us()
		for _ = 1, waits do
			readIndices:add(read:us())
			readValues:add(read:f())
		end

		self.accumulator = read:f()
	end

	self.loadBlock = function()
		self:updateCode(self.code, false, function(asm: any)
			--load up the variables that were stored
			for i = 1, varcount do
				local var = asm:getVar(names[i])
				if var ~= nil and (not var.constant or var.name == "@unit") then
					local value = values[i]
					if type(value) == "table" and type(value.unbox) == "function" then -- a TypeIO.Boxed
						value = value:unbox()
					end

					if JavaNumber.instanceOf(value) then
						var.numval = JavaNumber.toDouble(value)
						var.isobj = false
					else
						var.objval = value
						var.isobj = true
					end
				end
			end

			--wait times can only be applied once the instructions are loaded and exist
			for i = 0, readIndices.size - 1 do
				local instruction = asm.instructions[readIndices:get(i) + 1]
				if instruction ~= nil and getmetatable(instruction) == LExecutor.WaitI then
					instruction.curTime = readValues:get(i)
				end
			end
		end)
	end
end

-- Whether x is a LogicBlock: its class, or a superclass of its class, is LogicBlock.
function LogicBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LogicBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LogicBlock

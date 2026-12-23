--!strict
-- Rodustry: original file (GPL-3.0).
-- The methods upstream's annotation processor writes for an entity's state (annotations/src/main/java/mindustry/
-- annotations/entity/EntityIO.java; docs/ENTITY_COMPONENTS.md): EntityProcess gives them to every entity that has
-- SyncComp or is saved.
--
-- A synced field (@SyncField) has three values: the field itself, which the entity uses, and the last and target states
-- it moves between, x_LAST_ and x_TARGET_. Each is Mathf.lerp's or, for an angle, Mathf.slerp's.
--
-- Java times the moves by the clock (Time.millis()). The core reads no clock (CLAUDE.md, rule 2), so millis() is the
-- game's own time, which passes while a game is paused too. It starts at 1, since Java takes 0 for "never updated".
--
-- Not yet ported: read, write, readSync and writeSync, which go through TypeIO.
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Time = require("../arc/util/Time")

local f32 = Num.f32

local EntityIO = {}

export type SyncField = {
	name: string,
	-- An angle in degrees moves by slerp.
	angle: boolean,
}

local function notPorted(what: string): never
	error(`EntityIO: not yet ported ({what})`, 3)
end

function EntityIO.millis(): number
	return 1 + math.floor(Time.globalTime * 1000 / 60)
end

-- Adds the generated methods to a class. fields are its synced fields in name order. Any body the components gave a
-- method runs after the generated one, as Java's does; those are all empty but afterSync, which readSync calls.
function EntityIO.define(class: any, fields: { SyncField })
	local names: { string } = {}
	local targets: { string } = {}
	local lasts: { string } = {}
	for i, field in fields do
		names[i] = field.name
		targets[i] = `{field.name}_TARGET_`
		lasts[i] = `{field.name}_LAST_`
	end

	function class.read(_self: any, _read: any)
		notPorted("TypeIO")
	end

	function class.write(_self: any, _write: any)
		notPorted("TypeIO")
	end

	if class.interpolate == nil then
		return
	end

	function class.readSync(_self: any, _read: any)
		notPorted("TypeIO")
	end

	function class.writeSync(_self: any, _write: any)
		notPorted("TypeIO")
	end

	function class.readSyncManual(self: any, buf: any)
		if self.lastUpdated ~= 0 then
			self.updateSpacing = EntityIO.millis() - self.lastUpdated
		end
		self.lastUpdated = EntityIO.millis()
		for i, name in names do
			self[lasts[i]] = self[name]
			self[targets[i]] = buf:get()
		end
	end

	function class.writeSyncManual(self: any, buf: any)
		for _, name in names do
			buf:put(self[name])
		end
	end

	function class.interpolate(self: any)
		if self.lastUpdated ~= 0 and self.updateSpacing ~= 0 then
			local timeSinceUpdate = f32(EntityIO.millis() - self.lastUpdated)
			local alpha = Num.min(f32(timeSinceUpdate / f32(self.updateSpacing)), 2)
			for i, field in fields do
				local move: any = if field.angle then Mathf.slerp else Mathf.lerp
				self[field.name] = move(self[lasts[i]], self[targets[i]], alpha)
			end
		elseif self.lastUpdated ~= 0 then
			-- no meaningful data has arrived yet
			for i, name in names do
				self[name] = self[targets[i]]
			end
		end
	end

	-- Snaps to the target position after being read for the first time.
	function class.snapSync(self: any)
		self.updateSpacing = 16
		self.lastUpdated = EntityIO.millis()
		for i, name in names do
			self[lasts[i]] = self[targets[i]]
			self[name] = self[targets[i]]
		end
	end

	-- Snaps to the current position so interpolation doesn't go wild.
	function class.snapInterpolation(self: any)
		self.updateSpacing = 16
		self.lastUpdated = EntityIO.millis()
		for i, name in names do
			self[lasts[i]] = self[name]
			self[targets[i]] = self[name]
		end
	end
end

return EntityIO

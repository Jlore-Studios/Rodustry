--!strict
-- Rodustry: original file (GPL-3.0).
-- Who shows a picture that several things have at once, as all mechs of a type that are as far in their stride have the same legs
-- (src/view/Strides.luau). SpriteFrame has a sprite or a group for each time that a picture is seen, a shot. A mech has another
-- picture with each step, and a shot that shows something else than before costs far more than one that only goes elsewhere. So a shot
-- isn't its mech's: whoever comes first takes one that shows its picture already, and only those that find none get one that nobody has,
-- which then has to change. So there are never more than were seen at once in the last KEEP frames.
--
--   casts:begin(frame)            a frame begins: nobody has a shot
--   casts:of(picture)             what is known of a picture
--   casts:take(cast)              a shot that shows it, or nil. Then, once all have asked:
--   casts:free(cast)              one of its family that nobody took. It shows something else, and is this one's from now on. Or nil:
--   casts:add(cast, shot)         a new one, taken
--   Casts.label(family, ...)      which of a shot's labels something in a picture has
--   casts:drop(shot)              it isn't there any more
--
-- A family is picture.family, a table of its own for those that are alike enough to take each other's shots: a type of mech.
local Casts = {}
Casts.__index = Casts

-- How many frames a shot waits for somebody.
Casts.KEEP = 120

export type Cast = {
	picture: any,
	family: Family,
	-- What SpriteFrame reads out of it, and in which frame it did.
	read: any,
	readAt: number,
	-- Those that show it. The first `taken` of them have somebody, if frame is this one.
	shots: { any },
	taken: number,
	frame: number,
}

export type Family = {
	casts: { Cast },
	-- The cast that had one to spare last.
	at: number,
	-- How many there are of all its pictures.
	shots: number,
	-- The box that all its pictures are within, from their places, so that a shot keeps its size whichever it shows: SpriteFrame's.
	left: number,
	bottom: number,
	right: number,
	top: number,
	-- What its pictures are made of, in their order, one label for each: some of a mech's legs are shaded, and others not.
	labels: { Label },
}

export type Label = { look: any, flipX: boolean, flipY: boolean }

export type Casts = typeof(setmetatable(
	{} :: {
		frame: number,
		-- By picture and by family.
		casts: { [any]: Cast },
		families: { [any]: Family },
		-- Whose a shot is.
		owner: { [any]: Cast },
	},
	Casts
))

function Casts.new(): Casts
	return setmetatable({ frame = 0, casts = {}, families = {}, owner = {} }, Casts)
end

function Casts.begin(self: Casts, frame: number)
	self.frame = frame
end

function Casts.of(self: Casts, picture: any): Cast
	local cast = self.casts[picture]
	if cast == nil then
		local family = self.families[picture.family]
		if family == nil then
			family = {
				casts = {},
				at = 1,
				shots = 0,
				left = math.huge,
				bottom = math.huge,
				right = -math.huge,
				top = -math.huge,
				labels = {},
			}
			self.families[picture.family] = family
		end
		cast = { picture = picture, family = family, read = nil, readAt = 0, shots = {}, taken = 0, frame = 0 }
		self.casts[picture] = cast
		table.insert(family.casts, cast)
	end
	if cast.frame ~= self.frame then
		cast.frame, cast.taken = self.frame, 0
	end
	return cast
end

function Casts.take(_self: Casts, cast: Cast): any
	local shot = cast.shots[cast.taken + 1]
	if shot ~= nil then
		cast.taken += 1
	end
	return shot
end

function Casts.add(self: Casts, cast: Cast, shot: any)
	local shots = cast.shots
	-- After those that are taken.
	cast.taken += 1
	table.insert(shots, cast.taken, shot)
	self.owner[shot] = cast
	cast.family.shots += 1
end

function Casts.free(self: Casts, cast: Cast): any
	local family = cast.family
	local casts = family.casts
	for _ = 1, #casts do
		local other = casts[family.at]
		local shots = other.shots
		if #shots > (if other.frame == self.frame then other.taken else 0) then
			local shot = table.remove(shots)
			family.shots -= 1
			Casts.add(self, cast, shot)
			return shot
		end
		family.at = family.at % #casts + 1
	end
	return nil
end

-- The label for something in a picture, if the one before it has the label `after`. A new one goes in between.
function Casts.label(family: Family, after: number, look: any, flipX: boolean, flipY: boolean): number
	local labels = family.labels
	for n = after + 1, #labels do
		local label = labels[n]
		if label.look == look and label.flipX == flipX and label.flipY == flipY then
			return n
		end
	end
	table.insert(labels, after + 1, { look = look, flipX = flipX, flipY = flipY })
	return after + 1
end

function Casts.drop(self: Casts, shot: any)
	local cast = self.owner[shot]
	local family, shots = cast.family, cast.shots
	self.owner[shot] = nil
	table.remove(shots, table.find(shots, shot) :: number)
	family.shots -= 1
	if family.shots == 0 then
		-- Its pictures may be of an atlas that is gone.
		for _, one in family.casts do
			self.casts[one.picture] = nil
		end
		self.families[cast.picture.family] = nil
	end
end

return Casts

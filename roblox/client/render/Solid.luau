--!strict
-- Rodustry: original file (GPL-3.0).
-- Parts for a ViewportFrame out of meshes that are made as the game runs: the planets' bodies (Scene) and what lies on them (Surface).
--
-- Each part is in a model of its own with a Humanoid, as a character's are. Roblox puts all the other parts of a ViewportFrame
-- together into one shape, and does that again whenever one of them moves: 35 ms for these, in each frame, as a planet always
-- turns. The parts of a character are moved without that.
local AssetService = game:GetService("AssetService")

local Solid = {}

export type Solid = { mesh: EditableMesh, part: MeshPart, model: Model }

function Solid.plain(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
end

-- Puts a part into a model that lets it move by itself.
function Solid.alone(part: BasePart): Model
	local model = Instance.new("Model")
	local humanoid = Instance.new("Humanoid")
	-- It is nobody, and has nothing to work out.
	humanoid.EvaluateStateMachine = false
	humanoid.Parent = model
	part.Parent = model
	return model
end

-- A mesh that can grow, which takes 10 MB until make has made another of it.
function Solid.mesh(): EditableMesh
	local mesh = AssetService:CreateEditableMesh()
	if mesh == nil then
		error("no memory for a mesh")
	end
	return mesh
end

-- The part of a mesh that is whole, none of which is further from the middle than reach. What is in it has the same numbers in the mesh
-- that it gives, whose places and colors can still be set. It waits, and gives nil if gone says so meanwhile.
function Solid.make(mesh: EditableMesh, reach: number, gone: () -> boolean): Solid?
	-- A part is as large as its mesh, around the mesh's middle. Two specks that don't show put that at the body's.
	local clear = mesh:AddColor(Color3.new(), 0)
	for _, side in { -1, 1 } do
		local tip = Vector3.new(reach, reach, reach) * side
		local speck = mesh:AddTriangle(
			mesh:AddVertex(tip),
			mesh:AddVertex(tip - Vector3.new(side * 1e-3, 0, 0)),
			mesh:AddVertex(tip - Vector3.new(0, side * 1e-3, 0))
		)
		mesh:SetFaceColors(speck, { clear, clear, clear })
	end
	-- Each vertex came with a color of its own.
	mesh:RemoveUnused()
	local fixed = AssetService:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	if gone() then
		fixed:Destroy()
		return nil
	end
	mesh:Destroy()
	-- Nothing touches it.
	local part =
		AssetService:CreateMeshPartAsync(Content.fromObject(fixed), { CollisionFidelity = Enum.CollisionFidelity.Box })
	if gone() then
		part:Destroy()
		fixed:Destroy()
		return nil
	end
	Solid.plain(part)
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.new(1, 1, 1)
	return { mesh = fixed, part = part, model = Solid.alone(part) }
end

return Solid

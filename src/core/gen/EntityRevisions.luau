--!strict
-- Rodustry: original file (GPL-3.0).
-- Written by tools/entity-io.luau from upstream's revision files
-- (annotations/src/main/resources/revisions): what each entity's saved state holds, by its save id. A revision
-- is its fields in the order they are written, each with its Java type; the oldest, 0, is first.
-- stylua: ignore
local revisions: { [number]: { name: string, revisions: { string } } } = {
	[0] = {
		name = "alpha",
		revisions = {
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[2] = {
		name = "block",
		revisions = {
			"ammo:float armor:float controller:UnitController deactivated:boolean elevation:float health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[3] = {
		name = "flare",
		revisions = {
			"ammo:float armor:float controller:UnitController deactivated:boolean elevation:float health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[4] = {
		name = "mace",
		revisions = {
			"ammo:float armor:float baseRotation:float controller:UnitController deactivated:boolean elevation:float health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[5] = {
		name = "mega",
		revisions = {
			"ammo:float armor:float controller:UnitController deactivated:boolean elevation:float health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[6] = {
		name = "BuildingComp",
		revisions = {
			"cons:ConsumeModule health:float items:ItemModule liquids:LiquidModule power:PowerModule team:Team x:float y:float",
			"health:float items:ItemModule liquids:LiquidModule power:PowerModule team:Team x:float y:float",
		},
	},
	[7] = {
		name = "BulletComp",
		revisions = {
			"collided:IntSeq damage:float data:Object fdata:float lifetime:float owner:Entityc team:Team time:float type:BulletType x:float y:float",
			"collided:IntSeq damage:float data:Object fdata:float lifetime:float owner:Entityc rotation:float team:Team time:float type:BulletType x:float y:float",
			"collided:IntSeq damage:float data:Object fdata:float lifetime:float owner:Entityc rotation:float team:Team time:float type:BulletType vel:Vec2 x:float y:float",
		},
	},
	[8] = {
		name = "DecalComp",
		revisions = {
			"color:Color lifetime:float region:TextureRegion rotation:float time:float x:float y:float",
		},
	},
	[9] = {
		name = "EffectStateComp",
		revisions = {
			"color:Color data:Object effect:Effect lifetime:float offsetX:float offsetY:float parent:Posc rotation:float time:float x:float y:float",
			"color:Color data:Object effect:Effect lifetime:float offsetX:float offsetY:float parent:Posc rotation:float time:float x:float y:float",
			"color:Color data:Object effect:Effect lifetime:float offsetX:float offsetY:float parent:Posc rotation:float time:float x:float y:float",
			"color:Color data:Object effect:Effect lifetime:float offsetX:float offsetY:float parent:Posc rotation:float time:float x:float y:float",
			"color:Color data:Object effect:Effect lifetime:float offsetX:float offsetY:float parent:Posc rotation:float time:float x:float y:float",
			"color:Color data:Object effect:Effect lifetime:float offsetX:float offsetY:float parent:Posc rotation:float time:float x:float y:float",
			"color:Color data:Object effect:Effect lifetime:float offsetPos:float offsetRot:float offsetX:float offsetY:float parent:Posc rotWithParent:boolean rotation:float time:float x:float y:float",
		},
	},
	[10] = {
		name = "FireComp",
		revisions = {
			"baseFlammability:float block:Block lifetime:float puddleFlammability:float tile:Tile time:float x:float y:float",
			"lifetime:float tile:Tile time:float x:float y:float",
		},
	},
	[11] = {
		name = "LaunchCoreComp",
		revisions = {
			"block:Block lifetime:float time:float x:float y:float",
		},
	},
	[12] = {
		name = "PlayerComp",
		revisions = {
			"admin:boolean boosting:boolean color:Color mouseX:float mouseY:float name:String shooting:boolean team:Team typing:boolean unit:Unit x:float y:float",
			"admin:boolean boosting:boolean color:Color lastCommand:UnitCommand mouseX:float mouseY:float name:String shooting:boolean team:Team typing:boolean unit:Unit x:float y:float",
			"admin:boolean boosting:boolean color:Color lastCommand:UnitCommand mouseX:float mouseY:float name:String selectedBlock:Block selectedRotation:int shooting:boolean team:Team typing:boolean unit:Unit x:float y:float",
		},
	},
	[13] = {
		name = "PuddleComp",
		revisions = {
			"amount:float generation:int liquid:Liquid tile:Tile x:float y:float",
			"amount:float liquid:Liquid tile:Tile x:float y:float",
		},
	},
	[14] = {
		name = "WeatherStateComp",
		revisions = {
			"intensity:float life:float opacity:float weather:Weather x:float y:float",
			"effectTimer:float intensity:float life:float opacity:float weather:Weather x:float y:float",
			"effectTimer:float intensity:float life:float opacity:float weather:Weather windVector:Vec2 x:float y:float",
		},
	},
	[15] = {
		name = "LaunchPayloadComp",
		revisions = {
			"lifetime:float stacks:Seq<ItemStack> team:Team time:float x:float y:float",
		},
	},
	[16] = {
		name = "mono",
		revisions = {
			"ammo:float armor:float controller:UnitController deactivated:boolean elevation:float health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[17] = {
		name = "nova",
		revisions = {
			"ammo:float armor:float baseRotation:float controller:UnitController deactivated:boolean elevation:float health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[18] = {
		name = "poly",
		revisions = {
			"ammo:float armor:float controller:UnitController deactivated:boolean elevation:float health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[19] = {
		name = "pulsar",
		revisions = {
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[20] = {
		name = "risso",
		revisions = {
			"ammo:float armor:float controller:UnitController deactivated:boolean elevation:float health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[21] = {
		name = "spiroct",
		revisions = {
			"ammo:float armor:float controller:UnitController deactivated:boolean elevation:float health:float isShooting:boolean mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float health:float isShooting:boolean mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[22] = {
		name = "ForceDrawComp",
		revisions = {
			"x:float y:float",
		},
	},
	[23] = {
		name = "quad",
		revisions = {
			"ammo:float armor:float controller:UnitController deactivated:boolean elevation:float health:float isShooting:boolean mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float health:float isShooting:boolean mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[24] = {
		name = "corvus",
		revisions = {
			"ammo:float armor:float controller:UnitController deactivated:boolean elevation:float health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[26] = {
		name = "oct",
		revisions = {
			"ammo:float armor:float controller:UnitController elevation:float health:float isShooting:boolean mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[28] = {
		name = "PosTeamDef",
		revisions = {
			"team:Team x:float y:float",
		},
	},
	[29] = {
		name = "arkyid",
		revisions = {
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[30] = {
		name = "beta",
		revisions = {
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[31] = {
		name = "gamma",
		revisions = {
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[32] = {
		name = "quasar",
		revisions = {
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float baseRotation:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[33] = {
		name = "toxopid",
		revisions = {
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType x:float y:float",
			"ammo:float armor:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean x:float y:float",
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[34] = {
		name = "LargeLaunchPayloadComp",
		revisions = {
			"lifetime:float payload:Payload team:Team time:float x:float y:float",
		},
	},
	[35] = {
		name = "WorldLabelComp",
		revisions = {
			"flags:byte fontSize:float text:String x:float y:float z:float",
			"flags:byte fontSize:float parent:Posc text:String x:float y:float z:float",
		},
	},
	[36] = {
		name = "manifold",
		revisions = {
			"ammo:float building:Building controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float building:Building controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float building:Building controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float building:Building controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] payloads:Seq<Payload> plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[39] = {
		name = "missile",
		revisions = {
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean lifetime:float mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team time:float type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean lifetime:float mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team time:float type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean lifetime:float mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team time:float type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean lifetime:float mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team time:float type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[40] = {
		name = "vanquish",
		revisions = {
			"ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[42] = {
		name = "PowerGraphUpdaterComp",
		revisions = {
			"",
		},
	},
	[43] = {
		name = "stell",
		revisions = {
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[44] = {
		name = "osc",
		revisions = {
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[45] = {
		name = "elude",
		revisions = {
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[46] = {
		name = "latum",
		revisions = {
			"abilities:Ability[] ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float ammo:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
			"abilities:Ability[] aimX:float aimY:float controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
	[49] = {
		name = "dummy",
		revisions = {
			"abilities:Ability[] aimX:float aimY:float building:Building controller:UnitController elevation:float flag:double health:float isShooting:boolean mineTile:Tile mounts:WeaponMount[] plans:Queue<BuildPlan> rotation:float shield:float spawnedByCore:boolean stack:ItemStack statuses:Seq<StatusEntry> team:Team type:UnitType updateBuilding:boolean vel:Vec2 x:float y:float",
		},
	},
}

return revisions

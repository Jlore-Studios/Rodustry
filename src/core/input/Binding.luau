--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/input/Binding.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- The game's key bindings. Requiring this makes them, in upstream's order, which is KeyBind.all's: init() only says so.
local KeyBind = require("../arc/input/KeyBind")
local KeyCode = require("../arc/input/KeyCode")
local Vars = require("../Vars")

local Axis = KeyBind.Axis

local Binding = {}

Binding.moveX = KeyBind.add("move_x", Axis.new(KeyCode.a, KeyCode.d), "general")
Binding.moveY = KeyBind.add("move_y", Axis.new(KeyCode.s, KeyCode.w))
Binding.mouseMove = KeyBind.add("mouse_move", KeyCode.mouseBack)
Binding.pan = KeyBind.add("pan", KeyCode.mouseForward)

Binding.boost = KeyBind.add("boost", KeyCode.shiftLeft)
Binding.respawn = KeyBind.add("respawn", KeyCode.v)
Binding.control = KeyBind.add("control", KeyCode.controlLeft)
Binding.select = KeyBind.add("select", KeyCode.mouseLeft)
Binding.deselect = KeyBind.add("deselect", KeyCode.mouseRight)
Binding.breakBlock = KeyBind.add("break_block", KeyCode.mouseRight)

Binding.pickupCargo = KeyBind.add("pickupCargo", KeyCode.leftBracket)
Binding.dropCargo = KeyBind.add("dropCargo", KeyCode.rightBracket)

Binding.clearBuilding = KeyBind.add("clear_building", KeyCode.q)
Binding.pauseBuilding = KeyBind.add("pause_building", KeyCode.e)
Binding.rotate = KeyBind.add("rotate", Axis.new(KeyCode.scroll))
Binding.rotatePlaced = KeyBind.add("rotateplaced", KeyCode.r)
Binding.diagonalPlacement = KeyBind.add("diagonal_placement", KeyCode.controlLeft)
Binding.pick = KeyBind.add("pick", KeyCode.mouseMiddle)
Binding.ping = KeyBind.add("ping", KeyCode.p)

Binding.rebuildSelect = KeyBind.add("rebuild_select", KeyCode.b)
Binding.schematicSelect = KeyBind.add("schematic_select", KeyCode.f)
Binding.schematicFlipX = KeyBind.add("schematic_flip_x", KeyCode.z)
Binding.schematicFlipY = KeyBind.add("schematic_flip_y", KeyCode.x)
Binding.schematicMenu = KeyBind.add("schematic_menu", KeyCode.t)

Binding.commandMode = KeyBind.add("command_mode", KeyCode.shiftLeft, "command")
Binding.commandQueue = KeyBind.add("command_queue", KeyCode.mouseMiddle)
Binding.createControlGroup = KeyBind.add("create_control_group", KeyCode.controlLeft)

Binding.selectAllUnits = KeyBind.add("select_all_units", KeyCode.g)
Binding.selectAllUnitFactories = KeyBind.add("select_all_unit_factories", KeyCode.h)
Binding.selectAllUnitTransport = KeyBind.add("select_all_unit_transport", KeyCode.unset)
Binding.selectAcrossScreen = KeyBind.add("select_across_screen", KeyCode.altLeft)

Binding.cancelOrders = KeyBind.add("cancel_orders", KeyCode.unset)

Binding.unitStanceHoldFire = KeyBind.add("unit_stance_hold_fire", KeyCode.unset)
Binding.unitStancePursueTarget = KeyBind.add("unit_stance_pursue_target", KeyCode.unset)
Binding.unitStancePatrol = KeyBind.add("unit_stance_patrol", KeyCode.unset)
Binding.unitStanceRam = KeyBind.add("unit_stance_ram", KeyCode.unset)
Binding.unitStanceBoost = KeyBind.add("unit_stance_boost", KeyCode.unset)
Binding.unitStanceHoldPosition = KeyBind.add("unit_stance_hold_position", KeyCode.unset)

Binding.unitCommandMove = KeyBind.add("unit_command_move", KeyCode.unset)
Binding.unitCommandRepair = KeyBind.add("unit_command_repair", KeyCode.unset)
Binding.unitCommandRebuild = KeyBind.add("unit_command_rebuild", KeyCode.unset)
Binding.unitCommandAssist = KeyBind.add("unit_command_assist", KeyCode.unset)
Binding.unitCommandMine = KeyBind.add("unit_command_mine", KeyCode.unset)
Binding.unitCommandEnterPayload = KeyBind.add("unit_command_enter_payload", KeyCode.unset)
Binding.unitCommandLoadUnits = KeyBind.add("unit_command_load_units", KeyCode.unset)
Binding.unitCommandLoadBlocks = KeyBind.add("unit_command_load_blocks", KeyCode.unset)
Binding.unitCommandUnloadPayload = KeyBind.add("unit_command_unload_payload", KeyCode.unset)
Binding.unitCommandLoopPayload = KeyBind.add("unit_command_loop_payload", KeyCode.unset)

Binding.categoryPrev = KeyBind.add("category_prev", KeyCode.comma, "blocks")
Binding.categoryNext = KeyBind.add("category_next", KeyCode.period)

Binding.blockSelectLeft = KeyBind.add("block_select_left", KeyCode.left)
Binding.blockSelectRight = KeyBind.add("block_select_right", KeyCode.right)
Binding.blockSelectUp = KeyBind.add("block_select_up", KeyCode.up)
Binding.blockSelectDown = KeyBind.add("block_select_down", KeyCode.down)
Binding.blockSelect01 = KeyBind.add("block_select_01", KeyCode.num1)
Binding.blockSelect02 = KeyBind.add("block_select_02", KeyCode.num2)
Binding.blockSelect03 = KeyBind.add("block_select_03", KeyCode.num3)
Binding.blockSelect04 = KeyBind.add("block_select_04", KeyCode.num4)
Binding.blockSelect05 = KeyBind.add("block_select_05", KeyCode.num5)
Binding.blockSelect06 = KeyBind.add("block_select_06", KeyCode.num6)
Binding.blockSelect07 = KeyBind.add("block_select_07", KeyCode.num7)
Binding.blockSelect08 = KeyBind.add("block_select_08", KeyCode.num8)
Binding.blockSelect09 = KeyBind.add("block_select_09", KeyCode.num9)
Binding.blockSelect10 = KeyBind.add("block_select_10", KeyCode.num0)

Binding.zoom = KeyBind.add("zoom", Axis.new(KeyCode.scroll), "view")
Binding.detachCamera = KeyBind.add("detach_camera", KeyCode.unset)
Binding.teleportCursor = KeyBind.add("teleport_cursor", KeyCode.unset)
Binding.menu = KeyBind.add("menu", if Vars.android then KeyCode.back else KeyCode.escape)
Binding.fullscreen = KeyBind.add("fullscreen", KeyCode.f11)
Binding.pause = KeyBind.add("pause", KeyCode.space)
Binding.skipWave = KeyBind.add("skip_wave", KeyCode.unset)
Binding.minimap = KeyBind.add("minimap", KeyCode.m)
Binding.research = KeyBind.add("research", KeyCode.j)
Binding.planetMap = KeyBind.add("planet_map", KeyCode.n)
Binding.blockInfo = KeyBind.add("block_info", KeyCode.f1)
Binding.toggleMenus = KeyBind.add("toggle_menus", KeyCode.c)
Binding.screenshot = KeyBind.add("screenshot", KeyCode.f12)
Binding.togglePowerLines = KeyBind.add("toggle_power_lines", KeyCode.f5)
Binding.toggleBlockStatus = KeyBind.add("toggle_block_status", KeyCode.f6)
Binding.playerList = KeyBind.add("player_list", KeyCode.tab, "multiplayer")
Binding.chat = KeyBind.add("chat", KeyCode.enter)
Binding.chatHistoryPrev = KeyBind.add("chat_history_prev", KeyCode.up)
Binding.chatHistoryNext = KeyBind.add("chat_history_next", KeyCode.down)
Binding.chatScroll = KeyBind.add("chat_scroll", Axis.new(KeyCode.scroll))
Binding.chatMode = KeyBind.add("chat_mode", KeyCode.tab)
Binding.console = KeyBind.add("console", KeyCode.f8)
Binding.debugHitboxes = KeyBind.add("debug_hitboxes", KeyCode.unset)
Binding.performanceMetrics = KeyBind.add("performance_metrics", KeyCode.unset)

-- Makes the bindings, as Java's dummy static class initializer.
function Binding.init() end

return Binding

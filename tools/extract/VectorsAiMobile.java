// Rodustry: original file (GPL-3.0).
// The ai lane's test vectors for a touch screen's input: what upstream's MobileInput does with its gestures, and what it
// draws, written to RODUSTRY_OUT/vectors/ai-input-mobile.json for tests/core/input/MobileInput.spec.luau. The worlds, the
// probes and the log are VectorsAiInput's:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsAiInput.java tools/extract/VectorsAiMobile.java
//
// Each of the 40 worlds has 50 steps. A step puts the handler in some state, makes one gesture, updates it and draws it,
// all by the same draws from a seeded Rand as the spec makes.
package rodustry;

import arc.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.entities.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.ui.*;
import mindustry.world.*;
import mindustry.world.blocks.payloads.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.util.*;
import rodustry.VectorsAiInput.Log;

import static rodustry.VectorsAiInput.*;

public class VectorsAiMobile{
    static final int MOBILES = 40, MOBILE_STEPS = 50;

    @Test
    public void write() throws Throwable{
        // InputHandler works out a phone's reach as it loads. Each class of vectors has a JVM of its own.
        Vars.mobile = true;
        Class.forName("mindustry.input.InputHandler");
        Vars.mobile = false;
        inGame(dir -> {
            // these make the probes and the atlas
            input();
            draws();
            java.nio.file.Files.write(dir.resolve("ai-input-mobile.json"), mobile().getBytes(StandardCharsets.UTF_8));
        });
    }

    static class Mobile extends MobileInput{
        void line(int x, int y, int x2, int y2){ updateLine(x, y, x2, y2); }
        void edges(){ autoPan(); }
        void plan(BuildPlan plan, boolean valid){ drawPlan(plan, valid); }
        void plan(int x, int y, Block block, int rotation){ drawPlan(x, y, block, rotation); }
    }

    static class Touch extends Keys{
        int touches;
        @Override public boolean isTouched(){ return touches > 0; }
        @Override public boolean isTouched(int pointer){ return pointer < touches; }
    }

    /** One of MobileInput's own methods. */
    static Object own(Mobile on, String name, Class<?>[] types, Object... args){
        try{
            Method method = MobileInput.class.getDeclaredMethod(name, types);
            method.setAccessible(true);
            return method.invoke(on, args);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static final String[] flags = {"keyboard", "autotarget", "autotarget", "doubletapmine", "swapdiagonal", "blockreplace", "conveyorpathfinding", "buildautopause", "distinctcontrolgroups"};
    static final String[] touchKeys = {"select", "diagonalPlacement", "rotatePlaced", "deselect", "boost"};

    static void press(Rand rand, Touch keys){
        for(int i = rand.random(2); i > 0; i--){
            String name = pick(rand, touchKeys);
            keys.press(name, rand.random(2));
        }
        if(one(rand, 2)){
            float x = rand.random(-1, 1), y = rand.random(-1, 1);
            keys.axes.put(key("moveX"), x);
            keys.axes.put(key("moveY"), y);
        }
        if(one(rand, 2)) keys.axes.put(key("zoom"), rand.random(-2, 2) * 0.75f);
        keys.touches = rand.random(2);
    }

    static BuildPlan plan(Rand rand, int x, int y){
        Block block = block(rand, placed);
        int rotation = rand.random(3);
        BuildPlan plan = one(rand, 3) ? new BuildPlan(Mathf.clamp(x, 0, W - 1), Mathf.clamp(y, 0, H - 1)) : new BuildPlan(x, y, rotation, block, plannedConfig(rand, block));
        plan.animScale = rand.random(1f);
        return plan;
    }

    static void damage(Building build, float to){
        build.health = to;
        Vars.indexer.notifyHealthChanged(build);
    }

    /** The gesture that suits what was prepared, or -1. */
    static int wantedOp;

    static final int TOUCH_UP = 2, LONG_PRESS = 5, TAP = 7, PAN = 11, OVERLAP = 21;

    /** Something for a gesture to act on. */
    static void prepare(Rand rand, Mobile on){
        int x = Mathf.clamp(World.toTile(Core.input.mouseWorldX()), 0, W - 1), y = Mathf.clamp(World.toTile(Core.input.mouseWorldY()), 0, H - 1);
        wantedOp = -1;
        switch(rand.random(30)){
            case 0, 1 -> {
                on.block = block(rand, placed);
                on.rotation = rand.random(3);
                on.mode = PlaceMode.placing;
                if(one(rand, 2)) on.block.lastConfig = plannedConfig(rand, on.block);
                if(one(rand, 1)) on.lastBlock = on.block;
                if(one(rand, 1)) on.selectPlans.clear();
            }
            case 2, 3, 4 -> {
                // plans, the last of them under the finger
                if(one(rand, 1)) on.block = null;
                for(int i = rand.random(3); i >= 0; i--){
                    int px = x(rand), py = y(rand);
                    int nearX = x + rand.random(-1, 1), nearY = y + rand.random(-1, 1);
                    BuildPlan plan = plan(rand, i == 0 ? nearX : px, i == 0 ? nearY : py);
                    on.selectPlans.add(plan);
                    if(one(rand, 1)) on.lastPlaced = plan;
                    if(one(rand, 3)) player.of.plans.addLast(plan(rand, px, py));
                }
                on.selecting = one(rand, 1);
                on.down = true;
                on.shiftDeltaX = rand.range(10f);
                on.shiftDeltaY = rand.range(10f);
                if(one(rand, 1)) wantedOp = pick(rand, new Integer[]{TAP, PAN, OVERLAP, OVERLAP});
            }
            case 5 -> {
                for(int i = rand.random(3); i >= 0; i--){
                    int px = x(rand), py = y(rand);
                    BuildPlan plan = plan(rand, px, py);
                    if(one(rand, 1)) plan.animScale = one(rand, 1) ? 0f : 0.0001f;
                    on.removals.add(plan);
                }
            }
            case 6, 7 -> {
                // a line, or an area to break
                on.mode = one(rand, 1) ? PlaceMode.placing : PlaceMode.breaking;
                on.block = on.mode == PlaceMode.placing || one(rand, 3) ? block(rand, placed) : null;
                on.lastBlock = one(rand, 1) ? on.block : null;
                on.commandMode = false;
                on.lineMode = true;
                on.lineStartX = x + rand.random(-6, 6);
                on.lineStartY = y + rand.random(-6, 6);
                on.lastLineX = one(rand, 1) ? x : on.lineStartX;
                on.lastLineY = one(rand, 1) ? y : on.lineStartY;
                if(on.mode == PlaceMode.placing && one(rand, 1)) on.line(on.lineStartX, on.lineStartY, x, y);
                if(one(rand, 1)) wantedOp = pick(rand, new Integer[]{TOUCH_UP, LONG_PRESS});
            }
            case 8, 9 -> {
                // what to copy, or to build again
                on.block = null;
                on.commandMode = on.lineMode = false;
                on.schematicMode = !one(rand, 5);
                on.rebuildMode = one(rand, 1);
                on.mode = on.rebuildMode && !one(rand, 5) ? PlaceMode.rebuildSelect : PlaceMode.schematicSelect;
                if(one(rand, 5)) on.mode = PlaceMode.rebuildSelect;
                on.lineStartX = x + rand.random(-6, 6);
                on.lineStartY = y + rand.random(-6, 6);
                on.lastLineX = x;
                on.lastLineY = y;
                if(on.rebuildMode){
                    for(int i = rand.random(3); i >= 0; i--){
                        int px = Mathf.clamp(x + rand.random(-6, 6), 0, W - 1), py = Mathf.clamp(y + rand.random(-6, 6), 0, H - 1), rotation = rand.random(3);
                        Vars.state.teams.get(Team.sharded).plans.addLast(new Teams.BlockPlan(px, py, (short)rotation, block(rand, placed), null));
                    }
                }
            }
            case 10, 11 -> {
                idle(on);
                for(int i = rand.random(3); i > 0; i--) on.selectedUnits.add(units[rand.random(1, 7)]);
                for(int i = rand.random(2); i > 0; i--) on.commandBuildings.add(builds.get(rand.random(builds.size - 1)));
                on.commandMode = !one(rand, 5);
                on.queueCommandMode = one(rand, 1);
                if(one(rand, 1)) on.mode = PlaceMode.breaking;
                if(one(rand, 1)){
                    // one that isn't in the world
                    Unit gone = UnitTypes.dagger.create(Team.sharded);
                    gone.id = FIRST + 50;
                    on.selectedUnits.add(gone);
                }
                if(one(rand, 1)){
                    on.commandRect = true;
                    on.commandRectX = rand.random(W * 8f);
                    on.commandRectY = rand.random(H * 8f);
                    on.tappedOne = one(rand, 3);
                }
            }
            case 12 -> {
                on.block = null;
                player.of.stack.set(Vars.content.item(rand.random(5)), rand.random(12));
                on.droppingItem = one(rand, 1);
                if(one(rand, 1)) player.of.mineTile = Vars.world.tile(x, y);
            }
            case 13 -> {
                // what is left of another team's, or of none, under the finger
                idle(on);
                Tile tile = Vars.world.tile(x, y);
                if(tile.build == null) tile.setBlock(block(rand, new String[]{"copper-wall", "router", "duo"}), pick(rand, new Team[]{Team.crux, Team.derelict, Team.sharded}), rand.random(3));
                if(tile.build != null && one(rand, 1)) damage(tile.build, 5f);
                Vars.state.rules.coreCapture = one(rand, 1);
            }
            case 14, 15 -> {
                idle(on);
                on.manualShooting = one(rand, 3);
                player.of.mineTile = null;
                Building build = builds.get(rand.random(builds.size - 1));
                if(one(rand, 1)) damage(build, 7f);
                on.target = one(rand, 1) ? units[rand.random(1, 8)] : build;
                if(one(rand, 1)) on.lastTarget = on.target;
                on.crosshairScale = rand.random(1f);
                Teamc near = one(rand, 1) ? on.target : units[rand.random(6, 8)];
                if(one(rand, 1)) player.of.set(near.getX() + rand.range(30f), near.getY() + rand.range(30f));
                if(one(rand, 2)) wantedOp = LONG_PRESS;
            }
            case 16, 17 -> {
                // something to take, or a place to leave it at
                idle(on);
                int what = rand.random(3);
                on.payloadTarget = what == 0 ? units[rand.random(1, 8)] : what <= 2 ? builds.get(rand.random(builds.size - 1)) : new Vec2(rand.random(W * 8f), rand.random(H * 8f));
                if(what == 0 && one(rand, 5)) on.payloadTarget = UnitTypes.dagger.create(Team.sharded);
                if(!one(rand, 2)){
                    player.of.set(on.payloadTarget.getX(), on.payloadTarget.getY());
                    player.set(on.payloadTarget.getX(), on.payloadTarget.getY());
                }
                if(player.of instanceof Payloadc pay && one(rand, 1)) pay.addPayload(new BuildPayload(Blocks.copperWall, Team.sharded));
                if(one(rand, 3)) wantedOp = LONG_PRESS;
            }
            case 18 -> {
                idle(on);
                if(one(rand, 1)) on.unitTapped = units[rand.random(1, 8)];
                if(one(rand, 1)) on.buildingTapped = builds.get(rand.random(builds.size - 1));
                Vars.state.rules.possessionAllowed = !one(rand, 3);
                if(one(rand, 1)) wantedOp = TAP;
            }
            case 19 -> {
                on.lastSchematic = schematic(3, "it");
                int px = x(rand), py = y(rand);
                on.selectPlans.add(plan(rand, px, py));
                on.selectPlans.add(new BuildPlan(x, y, rand.random(3), block(rand, placed)));
            }
            case 20 -> {
                // the edges of the screen
                pointer.x = pick(rand, new Integer[]{0, 30, 60, 740, 770, 800});
                pointer.y = pick(rand, new Integer[]{0, 30, 60, 540, 570, 600});
            }
            case 21 -> {
                // taps on what to break, or presses there
                idle(on);
                on.mode = PlaceMode.breaking;
                wantedOp = pick(rand, new Integer[]{TAP, TAP, LONG_PRESS});
            }
            case 22 -> {
                // a payload over what takes it, or another team's
                idle(on);
                Tile tile = Vars.world.tile(Mathf.clamp(x, 2, W - 3), Mathf.clamp(y, 2, H - 3));
                tile.setBlock(Blocks.payloadConveyor, one(rand, 2) ? Team.crux : Team.sharded, rand.random(3));
                on.payloadTarget = tile.build;
                player.of.set(tile.build);
                player.set(tile.build);
                if(player.of instanceof Payloadc pay && !one(rand, 3)) pay.addPayload(new BuildPayload(Blocks.copperWall, Team.sharded));
            }
            case 23 -> {
                // as a turret, or a router, which has no target of its own
                idle(on);
                Tile tile = Vars.world.tile(x, y);
                tile.setBlock(one(rand, 1) ? Blocks.duo : Blocks.router, Team.sharded, 0);
                player.of = ((mindustry.world.blocks.ControlBlock)tile.build).unit();
                on.target = null;
            }
            case 24 -> {
                // damaged buildings, near or out of reach
                idle(on);
                on.target = null;
                if(one(rand, 1)) player.of = units[1]; // which heals
                player.of.mineTile = null;
                player.of.plans.clear();
                Core.settings.put("autotarget", true);
                Building build = builds.get(rand.random(builds.size - 1));
                if(build.isValid()) damage(build, 7f);
                if(one(rand, 1)){
                    player.of.set(-900f, -900f);
                    // and maybe one of them there too, with nothing to shoot around
                    if(one(rand, 1)){
                        player.of = units[1];
                        player.of.mineTile = null;
                        player.of.plans.clear();
                        player.of.set(-900f, -900f);
                        for(Building b : builds){
                            if(!b.isValid() || b.team != Team.sharded) continue;
                            damage(b, 7f);
                            b.set(-800f, -900f);
                            break;
                        }
                    }
                }else player.of.set(build);
            }
            case 25 -> {
                // the last plan placed: a turret among others, or a bridge
                on.block = null;
                BuildPlan plan = one(rand, 1) ? new BuildPlan(x, y, 0, Blocks.duo) : new BuildPlan(x, y, 0, Blocks.itemBridge, new Point2(2, 0));
                on.selectPlans.add(plan, new BuildPlan(x + 2, y, 0, Blocks.itemBridge));
                on.lastPlaced = plan;
                Vars.state.rules.placeRangeCheck = true;
                for(Building b : builds) b.wasVisible = true;
            }
            case 26, 27 -> {
                // ore under the finger, in the unit's reach
                idle(on);
                Tile tile = Vars.world.tile(x, y);
                if(tile.build == null){
                    tile.setBlock(Blocks.air);
                    tile.setFloor((mindustry.world.blocks.environment.Floor)Blocks.stone);
                    tile.setOverlay(Blocks.oreLead);
                }
                player.of.set(tile);
                player.of.stack.amount = 0;
                player.of.mineTile = one(rand, 4) ? tile : null;
                if(one(rand, 5)) on.mode = PlaceMode.breaking;
                wantedOp = TAP;
            }
            case 28 -> {
                // a unit to pick up
                idle(on);
                player.of = units[1];
                if(player.of instanceof Payloadc pay) pay.payloads().clear();
                Unit near = units[rand.random(2, 4)];
                near.set(player.of);
                on.payloadTarget = near;
            }
            case 29 -> {
                // a unit under the finger
                idle(on);
                player.of = units[1];
                if(player.of instanceof Payloadc pay) pay.payloads().clear();
                units[2].set(Core.input.mouseWorldX(), Core.input.mouseWorldY());
                updateTeams();
                wantedOp = LONG_PRESS;
            }
            default -> idle(on);
        }
    }

    static void idle(Mobile on){
        on.block = null;
        on.selectPlans.clear();
        on.mode = PlaceMode.none;
        on.lineMode = on.schematicMode = on.rebuildMode = on.commandMode = false;
        on.lastSchematic = null;
        player.of.plans.clear();
    }

    /** What a finger does, by one of a listener's methods. */
    static void gesture(Rand rand, Mobile on, int op){
        int x = pointer.x, y = pointer.y;
        switch(op){
            case 0, 1 -> log.row(RESULT, on.touchDown(x, y, one(rand, 3) ? 1 : 0, KeyCode.mouseLeft));
            case 2, 3, 4 -> log.row(RESULT, on.touchUp(x, y, 0, KeyCode.mouseLeft));
            case 5, 6 -> {
                Vars.headless = false; // for the effects
                boolean result = on.longPress((float)x, (float)y);
                Vars.headless = true;
                log.row(RESULT, result);
                Seq<EffectState> made = new Seq<>();
                for(Entityc e : Groups.effect) if(e instanceof EffectState state) made.add(state);
                for(EffectState e : made){
                    log.row(FOUND, 30, e.effect == Fx.select ? 0 : e.effect == Fx.tapBlock ? 1 : 2, e.x, e.y, e.rotation);
                    e.remove();
                }
            }
            case 7, 8, 9, 10 -> log.row(RESULT, on.tap((float)x, (float)y, rand.random(1, 3), KeyCode.mouseLeft));
            case 11, 12 -> {
                float dx = rand.range(60f), dy = rand.range(60f);
                if(one(rand, 1)) on.down = true;
                if(one(rand, 3)) Core.camera.position.set(rand.range(900f), rand.range(900f));
                log.row(RESULT, on.pan((float)x, (float)y, dx, dy));
            }
            case 13 -> {
                log.row(RESULT, on.panStop(x, y, 0, KeyCode.mouseLeft));
                float from = rand.random(20f, 200f), to = rand.random(20f, 200f);
                if(one(rand, 1)) on.lastZoom = rand.random(1f, 5f);
                if(one(rand, 3)) on.lastZoom = 0f;
                log.row(RESULT, on.zoom(from, to));
            }
            case 14 -> {
                Schematic cut = Vars.schematics.create(rand.random(W - 1), rand.random(H - 1), rand.random(W - 1), rand.random(H - 1));
                cut.tiles.add(new Schematic.Stile(Blocks.itemSource, 0, 0, null, (byte)0));
                int how = rand.random(2);
                if(how == 2) on.useSchematic(cut);
                else on.useSchematic(cut, how == 1);
            }
            case 15, 16 -> {
                if(one(rand, 1)) on.rotatePlans(on.selectPlans, one(rand, 1) ? 1 : -1);
                else on.flipPlans(on.selectPlans, one(rand, 1));
            }
            case 17 -> {
                if(one(rand, 1)) Vars.state.set(State.menu);
                on.updateState();
            }
            case 18 -> {
                if(one(rand, 2)) on.reset();
                on.edges();
            }
            case 19 -> {
                Seq<BuildPlan> out = new Seq<>();
                on.getSyncedPlans(out);
                plans(6, out);
            }
            case 20 -> Events.fire(new UnitDestroyEvent(player.of));
            default -> {
                int px = x(rand), py = y(rand);
                Seq<BuildPlan> all = new Seq<>();
                all.addAll(on.selectPlans);
                for(BuildPlan plan : player.of.plans) all.add(plan);
                if(all.size > 0){
                    BuildPlan near = all.get(rand.random(all.size - 1));
                    px = near.x + rand.random(-2, 2);
                    py = near.y + rand.random(-2, 2);
                }
                log.row(RESULT, (Boolean)own(on, "checkOverlapPlacement", new Class<?>[]{int.class, int.class, Block.class}, px, py, block(rand, new String[]{"copper-wall-large", "ground-factory", "container", "conveyor"})));
            }
        }
    }

    static Object at(Position p, boolean y){ return p == null ? (Object)(-1) : y ? (Object)p.getY() : (Object)p.getX(); }

    static void mobileOwn(Mobile on){
        Schematic last = on.lastSchematic;
        log.row(STATE, on.mode.ordinal(), on.lineStartX, on.lineStartY, on.lastLineX, on.lastLineY, on.lineScale, on.crosshairScale, code(on.lastTarget), on.shiftDeltaX, on.shiftDeltaY, on.selecting, on.lineMode, on.schematicMode,
            on.rebuildMode, on.queueCommandMode, id(on.lastBlock), code(on.lastPlaced), on.down, on.manualShooting, code(on.target), at(on.payloadTarget, false), at(on.payloadTarget, true), code(on.unitTapped),
            code(on.buildingTapped), on.vector.x, on.vector.y, on.movement.x, on.movement.y, on.targetPos.x, on.targetPos.y, on.lastZoom, on.edgePan, on.tappedOne, on.commandRectX, on.commandRectY,
            last == null ? -1 : last.tiles.size, last == null ? -1 : last.width, last == null ? -1 : last.height, on.bplan.animScale);
        plans(5, on.removals);
    }

    static void mobileState(Mobile on){
        state(on);
        mobileOwn(on);
        Unit unit = player.of;
        int shoot = 0, targets = 0;
        for(WeaponMount mount : unit.mounts){
            if(mount.target != null) targets++;
            shoot = shoot * 4 + (mount.shoot ? 1 : 0) + (mount.rotate ? 2 : 0);
        }
        log.row(PLAYER, unit.x, unit.y, unit.rotation, unit.vel.x, unit.vel.y, unit.aimX, unit.aimY, unit.isShooting, shoot, player.boosting, player.mouseX, player.mouseY,
            unit instanceof Payloadc pay ? pay.payloads().size : -1, targets);
    }

    static String mobile() throws Exception{
        shown = 3;
        Vars.mobile = true;
        Touch keys = new Touch();
        Core.input = pointer = keys;
        ConsoleFrag console = allocate(ConsoleFrag.class);
        Vars.ui.consolefrag = console;
        if(Vars.schematics == null) Vars.schematics = new Schematics();
        VectorsAiInput.set(renderer, "lights", allocate(Dark.class));
        VectorsAiInput.set(renderer, "enableEffects", true);
        Events.on(LineConfirmEvent.class, e -> log.row(EVENT, 4));
        Events.on(TapEvent.class, e -> log.row(EVENT, 5, code(e.tile)));

        // what a new one has
        log = new Log();
        mobileOwn(new Mobile());
        String fresh = log.json();

        List<String> cases = new ArrayList<>();
        for(int number = 0; number < MOBILES; number++){
            int caseSeed = seed + 3000 + number;
            Rand rand = new Rand(caseSeed);
            log = new Log();
            Time.clear();
            Time.setInternalTime(1000);
            Time.time = 1000f;
            Mathf.rand.setSeed(caseSeed + 2);
            Mobile on = new Mobile();
            Vars.control.input = on;
            VectorsAiInput.set(on, "inv", new Inventory());
            VectorsAiInput.set(on, "config", config);
            VectorsAiInput.set(on, "planConfig", new PlanConfig());
            keys.clear();
            player.boosting = false;
            player.mouseX = player.mouseY = 0f;
            for(String flag : flags) Core.settings.put(flag, one(rand, 1));
            makeCase(rand);
            clearHandler(rand, on);
            log = new Log();
            Mathf.rand.setSeed(caseSeed + 1);
            StringJoiner drawn = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 0; i < MOBILE_STEPS; i++){
                aim(rand);
                prepare(rand, on);
                keys.clear();
                press(rand, keys);
                String flag = pick(rand, flags);
                if(one(rand, 2)) Core.settings.put(flag, !Core.settings.getBool(flag));
                scene.over = one(rand, 11);
                scene.field = one(rand, 11);
                scene.dialog = one(rand, 11);
                scene.keyboard = one(rand, 9);
                scene.scroll = one(rand, 5);
                console.open = one(rand, 5);
                renderer.cutscene = one(rand, 15);
                float scale = rand.random(1f, 6f);
                VectorsAiInput.set(renderer, "targetscale", scale);
                player.gone = one(rand, 9);
                player.shooting = one(rand, 2);
                quiet[0].host = one(rand, 4);
                quiet[0].client = one(rand, 7) && !quiet[0].host;
                boolean editor = Vars.state.rules.editor;
                if(one(rand, 9)) Vars.state.rules.editor = true;
                Vars.state.rules.infiniteResources = one(rand, 5);
                int mode = rand.random(15);
                Vars.state.set(mode == 0 ? State.menu : mode <= 2 ? State.paused : State.playing);
                if(one(rand, 5)) on.spectating = units[rand.random(units.length - 1)];
                for(WeaponMount mount : player.of.mounts) mount.target = units[6];
                delta(rand);
                int op = rand.random(21);
                if(wantedOp != -1) op = wantedOp;
                log.row(OP, i, op);
                try{
                    gesture(rand, on, op);
                }catch(mindustry.net.ValidateException e){
                    log.row(RESULT, 9999);
                }
                updateTeams();
                mobileState(on);
                Class<?>[] none = {};
                log.row(RESULT, on.showCancel(), on.hasSchematic(), on.isPlacing(), on.isBreaking(), on.isRebuildSelecting(), on.selectedBlock(), (Boolean)own(on, "isLinePlacing", none), (Boolean)own(on, "isAreaBreaking", none), on.getMouseX(), on.getMouseY());
                try{
                    on.update();
                }catch(mindustry.net.ValidateException e){
                    log.row(RESULT, 9999);
                }
                Vars.state.set(State.playing);
                player.gone = false;
                quiet[0].host = quiet[0].client = false;
                updateTeams();
                mobileState(on);
                Time.globalTime = rand.random(200f);
                Time.time = rand.random(200f);
                VectorsAiInput.set(renderer, "camerascale", one(rand, 1) ? 1f : rand.random(1.5f, 6f));
                // at 2/3 a crosshair has no size, and which way it points is all rounding
                if(Math.abs(Mathf.lerpDelta(on.crosshairScale, 1f, 0.2f) - 2f / 3f) < 0.01f) on.crosshairScale = 0.9f;
                Core.camera.update();
                if(one(rand, 2)) Draw.mixcol(mindustry.graphics.Pal.sap, 0.5f);
                Lines.stroke(3f);
                on.drawBottom();
                on.drawTop();
                if(one(rand, 1)) Draw.mixcol(mindustry.graphics.Pal.sap, 0.5f);
                on.drawOverSelect();
                on.plan(new BuildPlan(4, 5, 1, Blocks.router), one(rand, 1));
                on.plan(6, 7, Blocks.conveyor, 1);
                drawn.add("[0, " + take() + "]");
                plans(7, on.selectPlans);
                plans(8, on.removals);
                log.row(RESULT, on.crosshairScale, code(on.lastTarget), on.bplan.animScale);
                Vars.state.rules.editor = editor;
                player.of = units[0];
                Time.time = 1000f;
                Time.delta = 1f;
            }
            log.row(LAST, Mathf.rand.nextInt(), rand.nextInt());
            Time.clear();
            cases.add("{\"seed\": " + caseSeed + ", \"log\": " + log.json() + ", \"drawn\": " + drawn + "}");
        }
        shown = SHOWN;
        Vars.mobile = false;
        return "{\"steps\": " + MOBILE_STEPS + ", \"fresh\": " + fresh + ", \"font\": \"" + FONT.replace("\"", "\\\"").replace("\n", "\\n") + "\", \"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }
}

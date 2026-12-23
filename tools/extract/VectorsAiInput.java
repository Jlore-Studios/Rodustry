// Rodustry: original file (GPL-3.0).
// The ai lane's test vectors for a player's input (docs/LANES.md): what upstream's InputHandler does with the plans, the
// buildings and the units of real worlds, written to RODUSTRY_OUT/vectors/ai-input.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsAiInput.java
//
// A case is one world: random ground, ores, buildings of three teams and units. Its operations and their arguments are
// drawn from a seeded Rand (tests/core/input/InputHandler.spec.luau draws the same), and after each one the handler's
// plans, selections and fields are logged. The world, the units and the handler are upstream's. The player, the pointer,
// the renderer's cutscene and the three fragments are probes.
//
// Floats are written as their bits, so the spec compares them exactly.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.input.KeyBind;
import arc.input.GestureDetector.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.style.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.ai.types.*;
import mindustry.audio.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.Teams.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.input.*;
import mindustry.net.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.fragments.*;
import mindustry.world.*;
import mindustry.world.blocks.ConstructBlock.*;
import mindustry.world.blocks.payloads.*;
import mindustry.world.blocks.storage.CoreBlock.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsAiInput{
    static final int seed = 20261223, W = 26, H = 20, CASES = 120, OPS = 70, FIRST = 10000000;

    interface Making{ void write(java.nio.file.Path dir) throws Throwable; }

    @Test
    public void write() throws Throwable{
        inGame(dir -> {
            java.nio.file.Files.write(dir.resolve("ai-input.json"), input().getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("ai-input-draws.json"), draws().getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("ai-input-desktop.json"), desktop().getBytes(StandardCharsets.UTF_8));
        });
    }

    /** Writes vectors in a headless game: these, and VectorsAiMobile's. */
    static void inGame(Making making) throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        boolean[] done = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-input").toFile()));
                    Vars.headless = true;
                    Vars.net = new Quiet();
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();
                    making.write(dir);
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw error[0];
    }

    static int bits(Object v){
        if(v instanceof Float f) return Float.floatToIntBits(f);
        if(v instanceof Boolean b) return b ? 1 : 0;
        return ((Number)v).intValue();
    }

    /** A log of ints. Every value goes into an FNV-1a hash; the first rows, one in STEP and the last are kept to read. */
    static class Log{
        static final int KEEP = 4, STEP = 48;
        int hash = 0x811c9dc5, rows = 0;
        boolean all;
        List<String> kept = new ArrayList<>();

        void row(Object... values){
            StringJoiner join = new StringJoiner(",", "[", "]");
            for(Object v : values){
                int b = bits(v);
                for(int i = 0; i < 4; i++) hash = (hash ^ ((b >>> (i * 8)) & 255)) * 0x01000193;
                join.add(Integer.toString(b));
            }
            // [its index, the hash after it, its values]
            if(all || rows < KEEP || rows % STEP == 0 || Integer.valueOf(LAST).equals(values[0])) kept.add("[" + rows + "," + hash + "," + join + "]");
            rows++;
        }

        String json(){
            return "{\"rows\": " + rows + ", \"hash\": " + hash + ", \"kept\": [" + String.join(",", kept) + "]}";
        }
    }

    // What a row is: its first value.
    static final int OP = 1, RESULT = 2, STATE = 3, PLANS = 4, CALLED = 5, PLAYER = 6, LINE = 7, EVENT = 8, LAST = 9, FOUND = 10;

    static Log log;

    static Field field(Class<?> type, String name){
        for(Class<?> c = type; c != null; c = c.getSuperclass()){
            try{
                Field f = c.getDeclaredField(name);
                f.setAccessible(true);
                return f;
            }catch(NoSuchFieldException e){
                // the parent's, then
            }
        }
        throw new IllegalArgumentException(type + " has no " + name);
    }

    static Object get(Object on, String name){
        try{
            return field(on.getClass(), name).get(on);
        }catch(IllegalAccessException e){
            throw new RuntimeException(e);
        }
    }

    static void set(Object on, String name, Object value){
        try{
            field(on.getClass(), name).set(on, value);
        }catch(IllegalAccessException e){
            throw new RuntimeException(e);
        }
    }

    @SuppressWarnings("unchecked")
    static <T> T allocate(Class<T> type) throws Exception{
        Field unsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafe.setAccessible(true);
        return (T)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(type);
    }

    static void callOn(InputHandler on, String name) throws Exception{
        Method m = InputHandler.class.getDeclaredMethod(name);
        m.setAccessible(true);
        m.invoke(on);
    }

    /** Calls a method of InputHandler that only its package sees, by its name and how many arguments it takes. */
    static Object call(String name, Object... args){
        for(Method m : InputHandler.class.getDeclaredMethods()){
            if(!m.getName().equals(name) || m.getParameterCount() != args.length) continue;
            m.setAccessible(true);
            try{
                return m.invoke(handler, args);
            }catch(InvocationTargetException e){
                if(e.getCause() instanceof RuntimeException r) throw r;
                throw new RuntimeException(e.getCause());
            }catch(IllegalAccessException e){
                throw new RuntimeException(e);
            }
        }
        throw new IllegalArgumentException(name);
    }

    /** A network that says it is a host's, when a case says so, and sends nothing. */
    static class Quiet extends Net{
        boolean host, client;
        Quiet(){ super(null); }
        @Override public boolean server(){ return host; }
        @Override public boolean active(){ return host || client; }
        @Override public boolean client(){ return client; }
        @Override public void send(Object object, boolean reliable){}
        @Override public void send(Object object, Iterable<NetConnection> connections, boolean reliable){}
        @Override public void sendExcept(NetConnection except, Object object, boolean reliable){}
    }

    static class PlayerProbe extends Player{
        Unit of;
        boolean gone;
        final Seq<BuildPlan> previews = new Seq<>();
        @Override public Seq<BuildPlan> getPreviewPlans(){ return previews; }
        @Override public Unit unit(){ return of; }
        @Override public boolean dead(){ return gone; }
        @Override public boolean isBuilder(){ return !gone && of.canBuild(); }
        @Override public boolean isLocal(){ return true; }
        @Override public void unit(Unit unit){ if(of == unit) return; log.row(CALLED, 1, code(unit)); of = unit; }
        @Override public void clearUnit(){ log.row(CALLED, 2); }
        @Override public void checkSpawn(){ log.row(CALLED, 3); }
        @Override public CoreBuild bestCore(){ return team().core(); }
        @Override public String coloredName(){ return "player"; }
    }

    static class Pointer extends MockInput{
        int x, y;
        boolean diagonal, rebuild;
        @Override public int mouseX(){ return x; }
        @Override public int mouseY(){ return y; }
        @Override public int mouseX(int pointer){ return x; }
        @Override public int mouseY(int pointer){ return y; }
        @Override public boolean keyDown(KeyBind key){ return key == Binding.diagonalPlacement ? diagonal : key == Binding.rebuildSelect && rebuild; }
    }

    static class SceneProbe extends Scene{
        boolean over, field, dialog, keyboard, scroll;
        Element focus;
        @Override public boolean hasMouse(){ return over; }
        @Override public boolean hasMouse(float x, float y){ return over; }
        @Override public boolean hasField(){ return field; }
        @Override public boolean hasDialog(){ return dialog; }
        @Override public boolean hasKeyboard(){ return keyboard; }
        @Override public boolean hasScroll(){ return scroll; }
        @Override public Element getKeyboardFocus(){ return focus; }
    }

    static class RendererProbe extends Renderer{
        boolean cutscene;
        @Override public boolean isCutscene(){ return cutscene; }
        @Override public void scaleCamera(float by){ log.row(CALLED, 40, by); }
        @Override public void setScale(float to){ log.row(CALLED, 48, to); }
    }

    static class ChatProbe extends ChatFragment{
        boolean open;
        @Override public boolean shown(){ return open; }
    }

    static class Inventory extends BlockInventoryFragment{
        @Override public void build(Group parent){ log.row(CALLED, 16); }
        @Override public void showFor(Building b){ log.row(CALLED, 10, code(b)); }
        @Override public void hide(){ if(log != null) log.row(CALLED, 11); }
    }

    static class Config extends BlockConfigFragment{
        boolean shown, mouse;
        Building on;
        @Override public void build(Group parent){ log.row(CALLED, 17); }
        @Override public void forceHide(){ log.row(CALLED, 12); shown = false; on = null; }
        @Override public boolean isShown(){ return shown; }
        @Override public Building getSelected(){ return on; }
        @Override public void showConfig(Building b){ log.row(CALLED, 13, code(b)); shown = true; on = b; }
        @Override public boolean hasConfigMouse(){ return mouse; }
        @Override public void hideConfig(){ log.row(CALLED, 14); shown = false; }
    }

    static class PlanConfig extends PlanConfigFragment{
        @Override public void build(Group parent){ log.row(CALLED, 18); }
        @Override public void hide(){ log.row(CALLED, 15); }
        @Override public void showConfig(BuildPlan plan){ log.row(CALLED, 19, code(plan)); }
    }

    static class Handler extends InputHandler{
        boolean multi;
        @Override public void useSchematic(Schematic schem, boolean checkHidden){}
        @Override public boolean multiUnitSelect(){ return multi; }

        void updateLines(int x, int y, int x2, int y2){ updateLine(x, y, x2, y2); }
        void updateLines(int x, int y){ updateLine(x, y); }
        void flush(int how, Seq<BuildPlan> plans){
            if(how == 0) flushPlans(plans);
            else if(how == 1) flushPlansReverse(plans);
            else flushSelectPlans(plans);
        }
        void unselect(int x, int y, int x2, int y2){ removeSelection(x, y, x2, y2); }
        void unselect(int x, int y, int x2, int y2, int max){ removeSelection(x, y, x2, y2, max); }
        void unselect(int x, int y, int x2, int y2, boolean flush){ removeSelection(x, y, x2, y2, flush); }
        void unselect(int x, int y, int x2, int y2, boolean flush, int max){ removeSelection(x, y, x2, y2, flush, max); }
        BuildPlan planAt(int x, int y){ return getPlan(x, y); }
        BuildPlan planAt(int x, int y, int size, BuildPlan skip){ return getPlan(x, y, size, skip); }
    }

    static final Quiet[] quiet = {null};
    static Handler handler;
    static PlayerProbe player;
    static Pointer pointer;
    static RendererProbe renderer;
    static SceneProbe scene;
    static ChatProbe chat;
    static Config config;
    static Unit[] units;
    static Seq<Building> builds;

    static int code(Object v){
        if(v == null) return -1;
        if(v instanceof Unit u) return id(u);
        if(v instanceof Building b) return b.pos();
        if(v instanceof Tile t) return t.pos();
        if(v instanceof BuildPlan p) return Point2.pack(p.x, p.y);
        return 1;
    }

    /** The units a case makes have ids of its own. One the game makes, a turret's or a core's, goes by its type. */
    static int id(Unit u){ return u.id >= FIRST ? u.id : -10 - u.type.id; }

    static int id(UnlockableContent c){ return c == null ? -1 : c.id; }

    static int setting(Object v){
        if(v == null) return -1;
        if(v instanceof Point2 p) return p.pack() ^ 0x5000000;
        if(v instanceof Point2[] all){
            int hash = 7;
            for(Point2 p : all) hash = hash * 31 + p.pack();
            return hash;
        }
        if(v instanceof Integer i) return i;
        if(v instanceof Boolean b) return b ? -3 : -2;
        if(v instanceof UnlockableContent c) return 100000 * (c.getContentType().ordinal() + 1) + c.id;
        return 7777;
    }

    static final String[] ground = {"stone", "stone", "stone", "stone", "stone", "stone", "sand-floor", "darksand", "shallow-water", "deep-water"};
    static final String[] ores = {"ore-copper", "ore-lead", "ore-coal", "ore-titanium", "ore-scrap"};
    static final String[] built = {
        "conveyor", "conveyor", "titanium-conveyor", "junction", "router", "sorter", "bridge-conveyor", "conduit", "copper-wall", "copper-wall-large", "duo", "hail", "mender", "container",
        "ground-factory", "silicon-smelter", "door", "power-node", "battery", "liquid-router", "mechanical-drill", "unloader", "illuminator", "additive-reconstructor", "payload-router"
    };
    static final String[] placed = {
        "conveyor", "conveyor", "titanium-conveyor", "junction", "router", "sorter", "bridge-conveyor", "conduit", "pulse-conduit", "copper-wall", "copper-wall-large", "thorium-wall-large", "duo", "mender",
        "power-node", "power-node-large", "duct", "duct-bridge", "plastanium-conveyor", "bridge-conduit", "phase-conveyor", "container", "ground-factory", "mechanical-drill", "illuminator", "item-source",
        "tile-logic-display", "beam-node", "surge-tower", "payload-conveyor", "armored-conveyor"
    };
    static final String[] unitTypes = {"dagger", "nova", "mega", "quad", "flare", "poly", "alpha", "horizon", "mace"};
    static final String[] playerTypes = {"alpha", "poly", "mega", "nova", "quad", "dagger", "beta", "gamma", "crawler"};
    static final float[] deltas = {1f, 1f, 0.5f, 1.75f, 3f, 5f, 40f};

    static <T> T pick(Rand rand, T[] from){ return from[rand.random(from.length - 1)]; }
    static boolean one(Rand rand, int odds){ return rand.random(odds) == 0; }

    static Block block(Rand rand, String[] from){
        String name = pick(rand, from);
        Block block = Vars.content.block(name);
        if(block == null) throw new IllegalArgumentException(name);
        return block;
    }

    static Team team(Rand rand){ int n = rand.random(5); return n < 4 ? Team.sharded : n == 4 ? Team.crux : Team.derelict; }

    /** Whether a block fits on open ground here. */
    static boolean fits(Block block, int x, int y){
        int off = block.sizeOffset;
        for(int dx = 0; dx < block.size; dx++){
            for(int dy = 0; dy < block.size; dy++){
                Tile tile = Vars.world.tile(x + dx + off, y + dy + off);
                if(tile == null || tile.build != null) return false;
            }
        }
        return true;
    }

    static Object plannedConfig(Rand rand, Block block){
        return switch(rand.random(5)){
            case 0 -> new Point2(rand.random(-4, 4), rand.random(-4, 4));
            case 1 -> new Point2[]{new Point2(rand.random(-4, 4), rand.random(-4, 4)), new Point2(rand.random(-4, 4), rand.random(-4, 4))};
            case 2 -> Vars.content.item(rand.random(5));
            default -> null;
        };
    }

    static final int BELT = 8;
    static int beltX, beltY;
    static int beltX(int i){ return beltX + Math.min(i, 4); }
    static int beltY(int i){ return beltY + Math.max(i - 4, 0); }

    static void makeCase(Rand rand){
        Groups.clear();
        Vars.state.set(State.playing);
        Vars.state.teams = new Teams();
        Vars.state.rules = new Rules();
        Vars.state.rules.placeRangeCheck = one(rand, 4);
        Vars.state.rules.itemDepositCooldown = rand.random(2f);
        Vars.state.rules.derelictRepair = !one(rand, 5);
        Vars.state.rules.editor = one(rand, 12);
        // a small world, which the default radius of a core would close to the other team
        Vars.state.rules.enemyCoreBuildRadius = rand.random(80f);
        if(one(rand, 1)) Vars.state.rules.planet = Planets.sun; // where every planet's blocks can be built
        Vars.state.rules.possessionAllowed = !one(rand, 5);
        Vars.world.loadGenerator(W, H, tiles -> {
            for(int y = 0; y < H; y++){
                for(int x = 0; x < W; x++){
                    Block floor = block(rand, ground);
                    Block ore = one(rand, 5) ? block(rand, ores) : Blocks.air;
                    tiles.set(x, y, new Tile(x, y, floor, ore, one(rand, 14) ? Blocks.stoneWall : Blocks.air));
                }
            }
        });
        for(int i = 0; i < 30; i++){
            Block block = i < 2 ? Blocks.coreShard : i < 5 ? Blocks.groundFactory : block(rand, built);
            Team team = i == 0 || (i > 1 && i < 5) ? Team.sharded : i == 1 ? Team.crux : team(rand);
            int x = rand.random(W - 1), y = rand.random(H - 1), rotation = rand.random(3);
            if(i < 2) x = 4 + i * 16;
            if(i < 2) y = 4 + i * 10;
            if(!fits(block, x, y)) continue;
            if(i >= 26){
                // a site, not yet built
                if(Build.validPlace(block, team, x, y, rotation)) Build.beginPlace(null, block, team, x, y, rotation, null);
                continue;
            }
            Vars.world.tile(x, y).setBlock(block, team, rotation);
            Building b = Vars.world.build(x, y);
            if(b.items != null && one(rand, 1)) b.items.set(Vars.content.item(rand.random(5)), rand.random(1, 20));
        }
        // a belt that turns
        beltX = rand.random(1, W - 8);
        beltY = rand.random(1, H - 5);
        for(int i = 0; i < BELT; i++){
            int x = beltX(i), y = beltY(i);
            if(fits(Blocks.conveyor, x, y)) Vars.world.tile(x, y).setBlock(Blocks.conveyor, Team.sharded, i < 4 ? 0 : 1);
        }
        builds = new Seq<>();
        for(Tile tile : Vars.world.tiles) if(tile.build != null && tile.build.tile == tile) builds.add(tile.build);

        units = new Unit[9];
        for(int i = 0; i < units.length; i++){
            UnitType type = Vars.content.unit(i == 1 ? (one(rand, 1) ? "mega" : "quad") : pick(rand, i == 0 ? playerTypes : unitTypes));
            Unit unit = type.create(i == 0 ? Team.sharded : i < 6 ? Team.sharded : Team.crux);
            unit.id = FIRST + i;
            unit.set(rand.random(W * 8f), rand.random(H * 8f));
            unit.rotation = rand.random(360f);
            if(type.canBoost) unit.elevation = rand.random(1);
            unit.add();
            units[i] = unit;
        }
        player.team(Team.sharded);
        player.of = units[0];
        player.gone = false;
        player.set(units[0].x, units[0].y);
        units[0].controller(player);
        updateTeams();
    }

    static void updateTeams(){
        Vars.state.teams.updateTeamStats();
        Groups.unit.updatePhysics();
    }

    static void clearHandler(Rand rand){ clearHandler(rand, handler); }

    static void clearHandler(Rand rand, InputHandler handler){
        handler.reset();
        handler.block = null;
        handler.overrideLineRotation = false;
        handler.rotation = rand.random(3);
        handler.droppingItem = false;
        handler.isBuilding = true;
        handler.controlledType = null;
        handler.recentRespawnTimer = 0f;
        handler.controlInterval.clear();
        handler.spectating = null;
        handler.commandMode = handler.commandRect = handler.tappedOne = false;
        handler.linePlans.clear();
        handler.selectPlans.clear();
        handler.updateSelectQuadtree();
        config.shown = config.mouse = false;
        config.on = null;
        handler.wasShooting = false;
        set(get(handler, "line"), "rotation", 0);
        handler.logicCutsceneZoom = -1f;
        player.justSwitchFrom = null;
        player.typing = false;
        player.selectedBlock = null;
        player.selectedRotation = 0;
        renderer.cutscene = scene.over = chat.open = VectorsAiInput.handler.multi = false;
        quiet[0].host = false;
        Tmp.v1.setZero(); // canDropPayload goes by what it last held
        for(Block block : Vars.content.blocks()) block.lastConfig = null;
        Vars.state.set(State.playing);
    }

    /** Puts the mouse on something, or anywhere. */
    static void aim(Rand rand){
        pointer.x = rand.random(800);
        pointer.y = rand.random(600);
        float x = rand.random(W * 8f), y = rand.random(H * 8f);
        int at = rand.random(4);
        if(at <= 2){
            pointer.x = 400;
            pointer.y = 300;
            Position on = at == 0 ? units[rand.random(units.length - 1)] : builds.get(rand.random(builds.size - 1));
            x = on.getX() + rand.range(5f);
            y = on.getY() + rand.range(5f);
        }
        Core.camera.position.set(x, y);
        Core.camera.update();
    }

    static void plans(int which, Iterable<BuildPlan> plans){
        for(BuildPlan p : plans) log.row(PLANS, which, p.x, p.y, p.rotation, id(p.block), p.breaking, setting(p.config), p.animScale);
    }

    static void state(){ state(handler); }

    static void state(InputHandler handler){
        log.row(STATE, id(handler.block), handler.rotation, handler.overrideLineRotation, handler.droppingItem, handler.itemDepositCooldown, handler.commandMode, handler.commandRect, id(handler.controlledType), handler.logicHideHud,
            handler.recentRespawnTimer, handler.logicCutscene, handler.logicCutsceneZoom, handler.wasShooting, handler.isBuilding, code(handler.lastUnit), code(handler.spectating), handler.isUsingSchematic(),
            Core.camera.position.x, Core.camera.position.y);
        plans(1, handler.linePlans);
        plans(2, handler.selectPlans);
        plans(3, player.of.plans);
        plans(4, handler.lastPlans);
        for(Unit u : handler.selectedUnits) log.row(FOUND, 1, id(u));
        for(Building b : handler.commandBuildings) log.row(FOUND, 2, b.pos());
        log.row(PLAYER, player.gone, code(player.of), code(player.of.mineTile), player.of.stack.amount, player.of.updateBuilding, player.typing, id(player.selectedBlock), player.selectedRotation, player.shooting,
            Vars.state.teams.get(Team.sharded).plans.size, (int)Mathf.rand.getState(0));
    }

    static int x(Rand rand){ return rand.random(-1, W); }
    static int y(Rand rand){ return rand.random(-1, H); }

    static void operate(Rand rand, int op){
        switch(op){
            case 0 -> {
                handler.block = one(rand, 4) ? null : block(rand, placed);
                handler.overrideLineRotation = one(rand, 3);
                handler.rotation = rand.random(3);
                pointer.diagonal = one(rand, 1);
                Core.settings.put("blockreplace", !one(rand, 3));
                Core.settings.put("conveyorpathfinding", !one(rand, 3));
                Core.settings.put("swapdiagonal", one(rand, 1));
                Core.settings.put("doubletapmine", one(rand, 1));
            }
            case 1, 2, 3, 4 -> {
                if(handler.block == null) handler.block = block(rand, placed);
                if(op == 4){
                    int x = x(rand), y = y(rand);
                    handler.updateLines(x, y);
                }else if(op == 3){
                    int from = rand.random(BELT - 1), to = rand.random(BELT - 1);
                    if(one(rand, 1)) handler.block = one(rand, 2) ? Blocks.armoredConveyor : Blocks.titaniumConveyor;
                    pointer.diagonal = !one(rand, 3);
                    handler.updateLines(beltX(from), beltY(from), beltX(to) + (one(rand, 5) ? 1 : 0), beltY(to));
                }else{
                    int x = x(rand), y = y(rand), span = op == 1 ? 4 : 14, x2 = x + rand.random(-span, span), y2 = one(rand, 2) ? y : y + rand.random(-span, span);
                    handler.updateLines(x, y, x2, y2);
                }
                if(handler.linePlans.size > 0 && one(rand, 1)){
                    // a unit in the way
                    BuildPlan on = handler.linePlans.get(rand.random(handler.linePlans.size - 1));
                    units[rand.random(1, 5)].set(on.drawx(), on.drawy());
                    updateTeams();
                }
                int how = rand.random(4);
                if(how < 3) handler.flush(how, handler.linePlans);
            }
            case 5 -> {
                int x = x(rand), y = y(rand), x2 = x + rand.random(-8, 8), y2 = y + rand.random(-8, 8), max = rand.random(6);
                boolean flush = one(rand, 1);
                quiet[0].host = one(rand, 2);
                switch(rand.random(3)){
                    case 0 -> handler.unselect(x, y, x2, y2);
                    case 1 -> handler.unselect(x, y, x2, y2, max);
                    case 2 -> handler.unselect(x, y, x2, y2, flush);
                    default -> handler.unselect(x, y, x2, y2, flush, max);
                }
                quiet[0].host = false;
            }
            case 6, 7 -> {
                for(int i = rand.random(3); i >= 0; i--){
                    Block block = block(rand, placed);
                    int x = x(rand), y = y(rand), rotation = rand.random(3);
                    handler.selectPlans.add(new BuildPlan(x, y, rotation, block, plannedConfig(rand, block)));
                }
                if(one(rand, 1)) handler.rotatePlans(handler.selectPlans, rand.random(-1, 1));
                else handler.flipPlans(handler.selectPlans, one(rand, 1));
                if(one(rand, 1)) handler.updateSelectQuadtree();
            }
            case 8 -> {
                for(int i = 0; i < 6; i++){
                    int x = x(rand), y = y(rand), size = rand.random(1, 4);
                    BuildPlan found = handler.planAt(x, y);
                    log.row(FOUND, 3, found == null ? -1 : found.x, found == null ? -1 : found.y);
                    BuildPlan other = handler.planAt(x, y, size, found);
                    log.row(FOUND, 4, other == null ? -1 : other.x, other == null ? -1 : other.y);
                    Block want = block(rand, placed);
                    BuildPlan next = ((InputHandler.QueryEachable)handler.allPlans()).find(x, y, size, p -> p.block != want);
                    log.row(FOUND, 5, next == null ? -1 : next.x, next == null ? -1 : next.y);
                    next = ((InputHandler.QueryEachable)handler.allPlans()).find(x, y, p -> p.block != want);
                    log.row(FOUND, 6, next == null ? -1 : next.x, next == null ? -1 : next.y);
                }
                for(int i = 0; i < 6; i++){
                    int x = x(rand), y = y(rand), size = rand.random(1, 3);
                    log.row(FOUND, 10, code(Block.findPlan(handler.allPlans(), x, y, size, p -> true)), code(Block.findPlan(handler.selectPlans, x, y, size, p -> true)));
                }
                Seq<BuildPlan> out = new Seq<>();
                handler.getSyncedPlans(out);
                log.row(RESULT, out.size);
            }
            case 9 -> {
                for(int i = 0; i < 12; i++){
                    int x = x(rand), y = y(rand), rotation = rand.random(3);
                    Block block = block(rand, placed);
                    BuildPlan ignore = player.of.plans.size > 0 && one(rand, 1) ? player.of.plans.get(rand.random(player.of.plans.size - 1)) : null;
                    if(player.of.plans.size > 0 && one(rand, 1)){
                        BuildPlan near = ignore != null && one(rand, 1) ? ignore : player.of.plans.get(rand.random(player.of.plans.size - 1));
                        x = near.x + rand.random(-2, 2);
                        y = near.y + rand.random(-2, 2);
                    }else if(one(rand, 3)){
                        Building on = builds.get(rand.random(builds.size - 1));
                        x = on.tile.x;
                        y = on.tile.y;
                        block = on instanceof ConstructBuild c ? c.current : on.block;
                    }
                    log.row(RESULT, handler.validPlace(x, y, block, rotation), handler.validPlace(x, y, block, rotation, ignore), handler.validPlace(x, y, block, rotation, ignore, true),
                        handler.planMatches(new BuildPlan(x, y, rotation, block)));
                }
            }
            case 10 -> {
                for(int i = 0; i < 4; i++){
                    int x = x(rand), y = y(rand);
                    log.row(RESULT, handler.validBreak(x, y));
                    handler.tryBreakBlock(x, y);
                }
            }
            case 11, 12 -> {
                config.mouse = one(rand, 3);
                handler.buildWasAutoPaused = one(rand, 1);
                for(int i = 0; i < 3; i++){
                    Building build = one(rand, 6) ? null : builds.get(rand.random(builds.size - 1));
                    if(build != null && !build.isValid()) build = null;
                    log.row(RESULT, (Boolean)call("tileTapped", build));
                }
                log.row(RESULT, config.on != null && (Boolean)call("checkConfigTap"));
            }
            case 13, 14, 15, 16 -> {
                delta(rand);
                renderer.cutscene = one(rand, 6);
                handler.logicCutscene = one(rand, 5);
                handler.logicCamPan.set(rand.random(100f), rand.random(100f));
                chat.open = one(rand, 3);
                player.shooting = one(rand, 1);
                handler.isBuilding = !one(rand, 3);
                player.justSwitchFrom = one(rand, 5) ? player.of : null;
                log.row(RESULT, handler.locked());
                handler.update();
            }
            case 17 -> {
                scene.over = one(rand, 5);
                for(int i = 0; i < 8; i++){
                    // near the player's unit, so that it reaches some
                    Tile tile = Vars.world.tileWorld(player.of.x + rand.range(60f), player.of.y + rand.range(60f));
                    if(tile == null) continue;
                    log.row(RESULT, (Boolean)call("canMine", tile), (Boolean)call("tryBeginMine", tile), code(player.of.mineTile));
                    if(one(rand, 1)) log.row(RESULT, stopMine(one(rand, 1) ? tile : null));
                    else if(one(rand, 1)) log.row(RESULT, (Boolean)call("tryStopMine"));
                }
            }
            case 18 -> {
                for(int i = 0; i < 6; i++){
                    Building build = builds.get(rand.random(builds.size - 1));
                    Tile tile = build.tile;
                    log.row(RESULT, (Boolean)call("canRepairDerelict", tile), one(rand, 1) && (Boolean)call("tryRepairDerelict", tile));
                }
                log.row(RESULT, (Boolean)call("canRepairDerelict", (Object)null));
            }
            case 19 -> {
                int x = x(rand), y = y(rand);
                handler.rebuildArea(x, y, x + rand.random(-12, 12), y + rand.random(-12, 12));
            }
            case 20, 21 -> {
                player.of.stack.set(Vars.content.item(rand.random(5)), rand.random(12));
                float x = player.x + rand.range(30f), y = player.y + rand.range(30f);
                log.row(RESULT, (Boolean)call("canTapPlayer", x, y), (Boolean)call("tryTapPlayer", x, y), handler.canDropItem(), handler.isDroppingItem());
                handler.droppingItem = !one(rand, 4);
                if(one(rand, 5)) Vars.state.set(State.paused);
                if(one(rand, 1)) handler.itemDepositCooldown = rand.range(2f);
                Building build = one(rand, 4) ? null : builds.get(rand.random(builds.size - 1));
                float depositCooldown = 0f;
                if(build != null){
                    if(one(rand, 1)) build = player.team().core();
                    log.row(RESULT, handler.canDepositItem(build));
                    depositCooldown = build.block.depositCooldown;
                    build.block.depositCooldown = one(rand, 2) ? rand.random(2f) : -1f;
                    log.row(RESULT, handler.canDepositItem(build));
                }
                handler.tryDropItems(build, x, y);
                if(build != null) build.block.depositCooldown = depositCooldown;
                Vars.state.set(State.playing);
            }
            case 22, 23, 24 -> {
                handler.commandMode = !one(rand, 5);
                handler.commandRect = !one(rand, 5);
                handler.tappedOne = one(rand, 5);
                handler.multi = one(rand, 3);
                handler.commandRectX = rand.random(W * 8f);
                handler.commandRectY = rand.random(H * 8f);
                if(op == 22) handler.selectUnitsRect();
                else if(op == 23) for(int i = rand.random(2); i >= 0; i--) handler.tapCommandUnit();
                else handler.selectTypedUnits();
            }
            case 25 -> {
                handler.commandMode = !one(rand, 5);
                if(one(rand, 3)) for(int i = one(rand, 2) ? 399 : rand.random(190, 410); i >= 0; i--) handler.selectedUnits.add(units[i >= 200 ? i % 2 : i % 3 + 2]);
                float x = rand.random(800f), y = rand.random(600f);
                if(one(rand, 1)){
                    x = 400f;
                    y = 300f;
                }
                if(one(rand, 1)) handler.commandTap(x, y);
                else handler.commandTap(x, y, one(rand, 1));
                if(handler.selectedUnits.size > 20) handler.selectedUnits.clear();
                for(Unit u : units){
                    if(u.controller() instanceof CommandAI ai) log.row(FOUND, 7, id(u), ai.targetPos == null ? (Object)(-1) : ai.targetPos.x, code(ai.attackTarget), ai.commandQueue.size, ai.groupIndex, ai.group == null ? -1 : ai.group.units.size);
                }
            }
            case 26 -> {
                log.row(RESULT, code(handler.selectedUnit()), code(handler.selectedControlBuild()), handler.mouseAngle(player.x, player.y), handler.canShoot(), handler.isPlacing(), handler.selectedBlock(),
                    handler.isBreaking(), handler.onConfigurable(), handler.getMouseX(), handler.getMouseY());
                pointer.rebuild = one(rand, 1);
                log.row(RESULT, handler.isRebuildSelecting(), code(call("tileAt", rand.random(800f), rand.random(600f))), (Integer)call("rawTileX"), (Integer)call("rawTileY"));
                float x = Core.input.mouseWorldX(), y = Core.input.mouseWorldY();
                log.row(RESULT, code(handler.selectedCommandUnit(x, y)), code(handler.selectedEnemyUnit(x, y)));
                for(Unit u : handler.selectedCommandUnits(x, y, rand.range(100f), rand.range(100f))) log.row(FOUND, 8, id(u));
                for(Building b : handler.selectedCommandBuildings(x, y, rand.range(100f), rand.range(100f))) log.row(FOUND, 9, b.pos());
            }
            case 27, 28 -> {
                if(!one(rand, 3)) player.of = units[1]; // which carries payloads
                if(player.of instanceof Payloadc pay){
                    Building near = builds.get(rand.random(builds.size - 1));
                    if(near.isValid() && one(rand, 1)) player.of.set(near.x, near.y);
                    if(one(rand, 2)) player.of.set(units[rand.random(1, 5)].x + 2f, units[1].y);
                    updateTeams();
                    if(op == 27) handler.tryPickupPayload();
                    log.row(RESULT, pay.payloads().size);
                    if(op == 28) handler.tryDropPayload();
                    log.row(RESULT, pay.payloads().size);
                }else{
                    handler.tryPickupPayload();
                    handler.tryDropPayload();
                }
                // what it took is gone from the world
                builds.removeAll(b -> b.tile.build != b);
            }
            case 29 -> {
                handler.controlledType = one(rand, 4) ? null : one(rand, 3) ? UnitTypes.block : Vars.content.unit(pick(rand, unitTypes));
                Building on = builds.get(rand.random(builds.size - 1));
                player.set(on.x, on.y);
                handler.checkUnit();
            }
            case 30 -> {
                handler.logicCutscene = one(rand, 1);
                if(one(rand, 1)) Vars.state.set(State.menu);
                handler.updateState();
                Vars.state.set(State.playing);
                log.row(RESULT, handler.logicCutscene);
                handler.spectate(one(rand, 1) ? units[rand.random(units.length - 1)] : null == handler.spectating ? units[3] : handler.spectating);
                log.row(RESULT, Core.camera.position.x);
                handler.logicCutscene = one(rand, 1);
                handler.panCamera(Tmp.v6.set(rand.random(200f), rand.random(200f)));
                handler.logicCutscene = false;
                handler.logicHideHud = one(rand, 1);
                if(one(rand, 1)){
                    player.shooting = true;
                    Events.fire(new UnitDestroyEvent(units[one(rand, 2) ? 3 : 0]));
                    log.row(RESULT, player.shooting);
                }
                if(one(rand, 5)) handler.reset();
            }
            case 31, 32 -> {
                // what the world does: blocks to rebuild, a plan from elsewhere, a player who dies or comes back
                for(int i = rand.random(3); i >= 0; i--){
                    Block block = block(rand, placed);
                    int x = rand.random(W - 1), y = rand.random(H - 1), rotation = rand.random(3);
                    Vars.state.teams.get(Team.sharded).plans.addLast(new BlockPlan(x, y, (short)rotation, block, plannedConfig(rand, block)));
                }
                if(one(rand, 2)) player.of.addBuild(new BuildPlan(rand.random(W - 1), rand.random(H - 1)));
                // some that take no commands, which the next update lets go
                if(one(rand, 1)) for(int i = 0; i < 4; i++) handler.commandBuildings.add(builds.get(rand.random(builds.size - 1)));
                player.gone = one(rand, 3);
                if(one(rand, 1)) player.set(player.of.x, player.of.y);
                if(one(rand, 5)) player.of = units[rand.random(5)];
            }
            default -> throw new IllegalArgumentException();
        }
    }

    static boolean stopMine(Tile tile){
        try{
            Method m = InputHandler.class.getDeclaredMethod("tryStopMine", Tile.class);
            m.setAccessible(true);
            return (Boolean)m.invoke(handler, tile);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static void delta(Rand rand){
        float delta = deltas[rand.random(deltas.length - 1)];
        Time.setDeltaProvider(() -> delta);
        Time.update();
    }

    static String input() throws Exception{
        quiet[0] = (Quiet)Vars.net;
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return 800; }
            @Override public int getHeight(){ return 600; }
            @Override public void cursor(Cursor cursor){ log.row(CALLED, 41, VectorsAiInput.cursor(cursor)); }
        };
        Core.input = pointer = new Pointer();
        Core.scene = scene = allocate(SceneProbe.class);
        Core.camera = new Camera();
        Core.camera.width = 160f;
        Core.camera.height = 120f;
        Vars.renderer = renderer = allocate(RendererProbe.class);
        Vars.ui = allocate(UI.class);
        Vars.ui.chatfrag = chat = allocate(ChatProbe.class);
        Vars.player = player = new PlayerProbe();
        player.id = 300;
        Vars.control = allocate(Control.class);
        Vars.control.sound = allocate(SoundControl.class);
        Vars.netServer.admins.actionFilters.clear();
        Vars.netServer.admins.addActionFilter(a -> {
            log.row(EVENT, 1, a.type.ordinal(), a.plans == null ? -1 : Arrays.hashCode(a.plans));
            return true;
        });
        // a formation is done when it is asked for
        Vars.mainExecutor = new java.util.concurrent.AbstractExecutorService(){
            @Override public void execute(Runnable r){ r.run(); }
            @Override public void shutdown(){}
            @Override public List<Runnable> shutdownNow(){ return List.of(); }
            @Override public boolean isShutdown(){ return false; }
            @Override public boolean isTerminated(){ return false; }
            @Override public boolean awaitTermination(long time, java.util.concurrent.TimeUnit unit){ return true; }
        };
        Vars.control.input = handler = new Handler();
        config = new Config();
        set(handler, "inv", new Inventory());
        set(handler, "config", config);
        set(handler, "planConfig", new PlanConfig());
        Events.run(Trigger.unitCommandChange, () -> log.row(EVENT, 2));
        Events.on(UnitControlEvent.class, e -> log.row(EVENT, 3, code(e.unit)));

        // no ore is, upstream
        Blocks.oreCopper.playerUnmineable = true;
        // what a new handler has
        log = new Log();
        log.row(RESULT, handler.logicHideHud, handler.logicCamPan.x, handler.logicCamSpeed, handler.itemDepositCooldown, handler.isBuilding, handler.buildWasAutoPaused, handler.commandMode, handler.commandRect,
            handler.tappedOne, handler.commandRectX, handler.commandRectY, handler.controlGroups.length, handler.lastSchematic == null, handler.detector == null, handler.uiGroup == null, handler.overrideLineRotation,
            handler.rotation, handler.droppingItem, handler.logicCutscene, handler.logicCutsceneZoom, handler.wasShooting, handler.recentRespawnTimer, (Integer)get(get(handler, "line"), "rotation"),
            (Boolean)get(get(handler, "line"), "last"), handler.bplan.block == null);
        String fresh = log.json();

        List<String> cases = new ArrayList<>();
        for(int number = 0; number < CASES; number++){
            int caseSeed = seed + number;
            Rand rand = new Rand(caseSeed);
            log = new Log();
            Time.clear();
            Time.setInternalTime(1000);
            Time.time = 1000f;
            Mathf.rand.setSeed(caseSeed + 2);
            makeCase(rand);
            clearHandler(rand);
            log = new Log(); // what the fragments did as the world loaded isn't the handler's
            Mathf.rand.setSeed(caseSeed + 1);
            for(int i = 0; i < OPS; i++){
                aim(rand);
                int op = i == 0 ? 0 : rand.random(32);
                log.row(OP, i, op);
                operate(rand, op);
                updateTeams();
                state();
            }
            log.row(LAST, Mathf.rand.nextInt(), rand.nextInt());
            Time.clear();
            cases.add("{\"seed\": " + caseSeed + ", \"log\": " + log.json() + "}");
        }
        return "{\"w\": " + W + ", \"h\": " + H + ", \"ops\": " + OPS + ", \"fresh\": " + fresh + ", \"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    // What the handler draws.

    static final class Tex extends Texture{
        final String name;

        Tex(String name, int width, int height){
            this.name = name;
            this.width = width;
            this.height = height;
        }

        @Override public boolean isDisposed(){ return false; }
        @Override public String toString(){ return name; }
    }

    /** Has a region for every name, but for some that end in "-full", so that content's icons differ. Its size is the name's. */
    static final class Atlas extends TextureAtlas{
        final Set<String> asked = new HashSet<>();

        void ask(String name){
            if(name.isEmpty() || !asked.add(name)) return;
            int hash = 0;
            for(char c : name.toCharArray()) hash = (hash * 31 + c) & 0xffff;
            if(name.endsWith("-full") && hash % 3 != 0) return;
            // Not square, so that a width can't pass for a height.
            int w = 5 + hash % 36, h = w + 1 + hash % 9;
            addRegion(name, new Tex(name, w, h), 0, 0, w, h);
        }

        @Override public AtlasRegion find(String name){ ask(name); return super.find(name); }
        @Override public TextureRegion find(String name, String def){ ask(name); return super.find(name, def); }
        @Override public TextureRegion find(String name, TextureRegion def){ ask(name); return super.find(name, def); }
        @Override public boolean has(String name){ return name.equals("error"); }
    }

    /** Writes down every call that reaches the batch, in the form tests/drawn.luau reads. */
    static final class Recorder extends Batch{
        final Seq<String> out = new Seq<>();
        /** Of what matches exactly, the names and the colors: a place matches within a tolerance. */
        int hash = 0x811c9dc5;
        /** Of every command, its place and size, added up: x and y, then width and height. A quad has only corners. */
        final double[] sums = new double[4];

        void note(String name, float... colors){
            for(char c : name.toCharArray()) hash = (hash ^ c) * 0x01000193;
            for(float color : colors){
                int bits = Float.floatToRawIntBits(color);
                for(int i = 0; i < 4; i++) hash = (hash ^ ((bits >>> (i * 8)) & 255)) * 0x01000193;
            }
        }

        @Override
        protected void draw(Texture texture, float[] v, int offset, int count){
            for(int i = offset; i < offset + count; i += 24){
                StringBuilder s = new StringBuilder("[\"q\", \"" + texture + "\", " + z + ", " + blend(blending) + ", " + packed(v[i + 5]));
                for(int c = i; c < i + 24; c += 6){
                    s.append(", ").append(f(v[c])).append(", ").append(f(v[c + 1])).append(", ").append(packed(v[c + 2]))
                        .append(", ").append(f(v[c + 3])).append(", ").append(f(v[c + 4]));
                }
                out.add(s.append("]").toString());
                for(int c = i; c < i + 24; c += 6){
                    sums[0] += v[c];
                    sums[1] += v[c + 1];
                }
                note(texture.toString(), v[i + 5], v[i + 2], v[i + 8], v[i + 14], v[i + 20]);
            }
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float ox, float oy, float w, float h, float rot){
            String name = region instanceof TextureAtlas.AtlasRegion a ? a.name : region.texture.toString();
            sums[0] += x;
            sums[1] += y;
            sums[2] += w;
            sums[3] += h;
            note(name, colorPacked, mixColorPacked);
            out.add("[\"r\", \"" + name + "\", " + f(x) + ", " + f(y) + ", " + f(ox) + ", " + f(oy) + ", " + f(w) + ", " + f(h)
                + ", " + f(rot) + ", " + packed(colorPacked) + ", " + packed(mixColorPacked) + ", " + z + ", " + blend(blending)
                + (region.u == 0f && region.v == 0f && region.u2 == 1f && region.v2 == 1f ? "" : ", " + region.u + ", " + region.v + ", " + region.u2 + ", " + region.v2) + "]");
        }

        @Override
        protected void flush(){
        }
    }

    /** Places, to four decimals: the spec compares them within a tolerance. */
    static String f(float value){
        if(Float.isNaN(value) || Float.isInfinite(value)) return "\"" + value + "\"";
        return new java.math.BigDecimal(value).setScale(4, java.math.RoundingMode.HALF_EVEN).stripTrailingZeros().toPlainString();
    }

    static String packed(float color){
        return Integer.toUnsignedString(Float.floatToRawIntBits(color));
    }

    static String blend(Blending b){
        return b == Blending.normal ? "\"normal\"" : b == Blending.additive ? "\"additive\"" : "\"other\"";
    }

    static final int SHOWN = 5;

    /** What was drawn since the last take: all of it, or how much there is and an even few. A last sprite and a line show what state it left. */
    static final String FONT = fontFile();

    /** The characters drawSelection writes, each of its own size and place. */
    static String fontFile(){
        StringBuilder b = new StringBuilder("info face=\"F\" size=20 padding=0,0,0,0 spacing=1,1\ncommon lineHeight=23 base=19 scaleW=256 scaleH=256 pages=1 packed=0\npage id=0 file=\"f.png\"\nchars count=14\n");
        int i = 0;
        for(char ch : " 0123456789x()".toCharArray()){
            b.append("char id=").append((int)ch).append(" x=").append(i * 17).append(" y=").append(i * 11).append(" width=").append(4 + i % 5).append(" height=").append(9 + i % 4)
                .append(" xoffset=").append(i % 3 - 1).append(" yoffset=").append(i % 6).append(" xadvance=").append(6 + i % 7).append(" page=0\n");
            i++;
        }
        return b.toString();
    }

    static Font font(){
        return new Font(new Font.FontData(new Fi(new java.io.File("fonts/f.fnt")){
            @Override public java.io.InputStream read(){ return new java.io.ByteArrayInputStream(FONT.getBytes(StandardCharsets.UTF_8)); }
        }, false), new TextureRegion(new Tex("font", 256, 256)), true);
    }

    static int shown = SHOWN;

    static String take(){
        Draw.rect("probe", 1f, 2f);
        Lines.line(3f, 4f, 5f, 6f);
        Recorder recorder = (Recorder)Core.batch;
        Seq<String> out = recorder.out;
        String text;
        if(out.size <= shown){
            text = "[" + out.toString(", ") + "]";
        }else{
            int every = (out.size - 1) / (shown - 1);
            StringJoiner some = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < out.size; i += every) some.add(out.get(i));
            text = "{\"count\": " + out.size + ", \"every\": " + every + ", \"some\": " + some + "}";
        }
        text += ", " + recorder.hash;
        for(int i = 0; i < 4; i++) text += ", " + f((float)recorder.sums[i]);
        Arrays.fill(recorder.sums, 0);
        recorder.hash = 0x811c9dc5;
        out.clear();
        Draw.reset();
        Draw.z(0f);
        return text;
    }

    static final int DRAWS = 40, STEPS = 30, KINDS = 12;
    static PlayerProbe[] others;

    static Position spot(Rand rand){
        int at = rand.random(3);
        return at == 0 ? units[rand.random(units.length - 1)] : at == 1 ? builds.get(rand.random(builds.size - 1)) : null;
    }

    /** Orders for the units and buildings that are selected. */
    static void orders(Rand rand){
        handler.commandMode = !one(rand, 5);
        handler.selectedUnits.clear();
        for(int i = 0; i < 6; i++){
            Unit unit = units[i];
            if(one(rand, 3)) continue;
            handler.selectedUnits.add(unit);
            if(!(unit.controller() instanceof CommandAI ai)) continue;
            int command = rand.random(4);
            ai.command(command == 0 ? UnitCommand.enterPayloadCommand : command == 1 ? UnitCommand.repairCommand : command == 2 ? UnitCommand.loopPayloadCommand : UnitCommand.moveCommand);
            if(command == 2 && unit instanceof Payloadc pay && !pay.hasPayload() && one(rand, 1)) pay.addPayload(new BuildPayload(Blocks.router, unit.team));
            Position on = spot(rand);
            float x = rand.random(W * 8f), y = rand.random(H * 8f);
            ai.targetPos = one(rand, 3) ? null : on != null ? new Vec2(on.getX(), on.getY()) : new Vec2(x, y);
            if(command == 0 && one(rand, 1)){
                // into a building that takes units, or may
                Seq<Building> take = builds.select(b -> b.block.acceptsUnitPayloads);
                if(take.size > 0){
                    Building into = take.get(rand.random(take.size - 1));
                    ai.targetPos = new Vec2(into.x, into.y);
                }
            }
            Position attack = one(rand, 1) ? spot(rand) : null;
            ai.attackTarget = (Teamc)attack;
            ai.commandQueue.clear();
            for(int j = rand.random(3); j > 0; j--){
                Position next = spot(rand);
                x = rand.random(W * 8f);
                y = rand.random(H * 8f);
                ai.commandQueue.add(next != null ? next : new Vec2(x, y));
            }
        }
        handler.commandBuildings.clear();
        for(Building build : builds){
            if(!build.isCommandable() || one(rand, 2)) continue;
            float x = rand.random(W * 8f), y = rand.random(H * 8f);
            if(!one(rand, 2)) build.onCommand(new Vec2(x, y));
            handler.commandBuildings.add(build);
        }
    }

    static BuildPlan drawnPlan(Rand rand){
        Block block = block(rand, placed);
        int x = rand.random(W - 1), y = rand.random(H - 1), rotation = rand.random(3);
        BuildPlan plan = one(rand, 5) ? new BuildPlan(x, y) : new BuildPlan(x, y, rotation, block, plannedConfig(rand, block));
        plan.animScale = rand.random(1f);
        if(one(rand, 5)) plan.progress = rand.random(1f);
        plan.initialized = one(rand, 1);
        return plan;
    }

    /** Plans that draw by each other: a bridge and its end, or belts side by side, where the camera looks. */
    static BuildPlan[] linked(Rand rand){
        int x = Mathf.clamp((int)(Core.camera.position.x / 8f), 1, W - 6), y = Mathf.clamp((int)(Core.camera.position.y / 8f), 1, H - 2);
        if(one(rand, 1)){
            int to = rand.random(1, 3);
            return new BuildPlan[]{new BuildPlan(x, y, 0, Blocks.itemBridge, new Point2(to, 0)), new BuildPlan(x + to, y, 0, Blocks.itemBridge)};
        }
        return new BuildPlan[]{new BuildPlan(x, y, 0, Blocks.conveyor), new BuildPlan(x + 1, y, 1, Blocks.conveyor), new BuildPlan(x + 1, y - 1, 1, Blocks.conveyor)};
    }

    static void sprite(Rand rand, int kind){
        if(one(rand, 2)){
            // after something that left its colors and stroke
            Draw.color(Pal.heal);
            Draw.mixcol(Pal.sap, 0.5f);
            Lines.stroke(3f);
        }
        int x = rand.random(W - 1), y = rand.random(H - 1), x2 = x + rand.random(-12, 12), y2 = y + rand.random(-12, 12), rotation = rand.random(3);
        Block block = block(rand, placed);
        boolean valid = one(rand, 1);
        switch(kind){
            case 0 -> {
                handler.drawCommand(units[rand.random(units.length - 1)]);
                handler.drawCommand(builds.get(rand.random(builds.size - 1)));
            }
            case 1 -> {
                orders(rand);
                handler.drawCommanded();
            }
            case 2 -> {
                orders(rand);
                handler.commandRect = one(rand, 1);
                handler.multi = one(rand, 1);
                handler.commandRectX = rand.random(W * 8f);
                handler.commandRectY = rand.random(H * 8f);
                handler.drawUnitSelection();
            }
            case 3 -> {
                for(int i = 0; i < others.length; i++){
                    PlayerProbe other = others[i];
                    other.team(one(rand, 5) ? Team.crux : Team.sharded);
                    other.of = units[rand.random(1, 5)];
                    other.set(rand.random(W * 8f), rand.random(H * 8f));
                    if(other.of.canBuild() && one(rand, 1)){
                        // Upstream compares a player's place with the tile's, so this is where nothing is drawn.
                        BuildPlan own = new BuildPlan(rand.random(1, W - 1), rand.random(1, H - 1), 0, Blocks.copperWall);
                        other.of.plans.addFirst(own);
                        other.of.updateBuilding = true;
                        other.set(own.x + (one(rand, 3) ? 1 : 0), own.y + (one(rand, 3) ? 1 : 0));
                        if(one(rand, 1)) other.of.set(own.drawx(), own.drawy());
                    }
                    if(!one(rand, 2)){
                        other.previewPlansDirty = true;
                        if(one(rand, 1)) other.previews.clear();
                        // the same plan again, new to this player
                        for(int j = 0; j < other.previews.size; j++){
                            if(!one(rand, 1)) continue;
                            BuildPlan again = other.previews.get(j).copy();
                            again.animScale = rand.random(1f);
                            other.previews.set(j, again);
                        }
                        for(int j = rand.random(5); j > 0; j--) other.previews.add(drawnPlan(rand));
                        if(one(rand, 1)) other.previews.addAll(linked(rand));
                    }
                }
                Seq<BuildPlan> plans = others[rand.random(others.length - 1)].previews;
                if(plans.size > 0 && !one(rand, 2)){
                    BuildPlan on = plans.get(rand.random(plans.size - 1));
                    pointer.x = 400;
                    pointer.y = 300;
                    Core.camera.position.set(on.drawx(), on.drawy());
                    Core.camera.update();
                }
                handler.drawOtherBuildPlans();
                Player over = (Player)get(handler, "overlappingPlayer");
                log.row(RESULT, code(get(handler, "overlappingPlan")), over == null ? -1 : over.id, others[0].previewPlansDirty, others[1].previewPlansDirty);
                for(PlayerProbe other : others) plans(5, other.previews);
            }
            case 4 -> {
                if(player.of.canBuild()) for(int j = rand.random(5); j > 0; j--) player.of.plans.addLast(drawnPlan(rand));
                if(player.of.canBuild() && one(rand, 1)) for(BuildPlan plan : linked(rand)){
                    // some begun, some to break, which draw no links of their own
                    if(one(rand, 3)) plan.progress = rand.random(0.02f);
                    if(one(rand, 3)) plan.breaking = true;
                    player.of.plans.addLast(plan);
                }
                @SuppressWarnings("unchecked")
                QuadTree<BuildPlan> tree = (QuadTree<BuildPlan>)get(handler, "playerPlanTree");
                tree.clear();
                for(BuildPlan plan : player.of.plans) tree.insert(plan);
                handler.drawBuildPlans();
                plans(6, player.of.plans);
            }
            case 5 -> {
                handler.drawBreaking(drawnPlan(rand));
                handler.drawBreaking(x2, y2);
                handler.drawSelected(x, y, block, Pal.accent);
            }
            case 6 -> {
                for(Building build : builds) build.wasVisible = one(rand, 1);
                if(one(rand, 2)) Vars.state.rules.placeRangeCheck = true;
                handler.drawOverlapCheck(block, x, y, one(rand, 5));
            }
            case 7 -> {
                for(int j = rand.random(3); j > 0; j--) handler.selectPlans.add(drawnPlan(rand));
                if(valid) call("drawBreakSelection", x, y, x2, y2);
                else if(rotation == 0) call("drawBreakSelection", x, y, x2, y2, rand.random(8));
                else call("drawBreakSelection", x, y, x2, y2, rand.random(40), one(rand, 1));
            }
            case 8 -> call("drawRebuildSelection", x, y, x2, y2);
            case 9 -> call("drawSelection", x, y, x2, y2, rand.random(12), Pal.heal, Pal.sap, one(rand, 1));
            case 10 -> {
                BuildPlan plan = drawnPlan(rand);
                if(plan.block == null) plan.block = block;
                if(one(rand, 1)){
                    // one that draws where it links to
                    plan.block = one(rand, 1) ? Blocks.itemBridge : Blocks.powerNode;
                    Point2 to = new Point2(rand.random(1, 3), 0);
                    plan.config = plan.block == Blocks.itemBridge ? to : new Point2[]{to};
                    handler.selectPlans.add(new BuildPlan(plan.x + to.x, plan.y, 0, plan.block));
                    handler.updateSelectQuadtree();
                }
                call("drawPlan", plan);
                log.row(RESULT, plan.cachedValid);
                call("drawPlan", plan, valid);
                call("drawOverPlan", plan);
                call("drawOverPlan", plan, valid);
                block.lastConfig = plannedConfig(rand, block);
                call("drawPlan", x2, y2, block, rotation);
            }
            case 11 -> {
                handler.drawArrow(block, x, y, rotation);
                handler.drawArrow(block, x2, y2, rotation, valid);
            }
        }
    }

    // The handler's place in the scene and among the processors.

    /** Says what is asked of it, and claims nothing. */
    static class Told extends Handler{
        @Override public void buildPlacementUI(Table table){ log.row(CALLED, 20, table.getChildren().size); table.addChild(named("placement")); }
        @Override public void buildUI(Group group){ log.row(CALLED, 21, group.parent == null ? -1 : group.parent.getChildren().indexOf(group)); }
        @Override public boolean keyDown(KeyCode key){ log.row(CALLED, 22, key.ordinal()); return false; }
        @Override public boolean touchDown(int x, int y, int pointer, KeyCode button){ log.row(CALLED, 23, x, y, pointer, button.ordinal()); return false; }
        @Override public boolean touchDown(float x, float y, int pointer, KeyCode button){ log.row(CALLED, 24, x, y, pointer, button.ordinal()); return false; }
        @Override public boolean touchUp(int x, int y, int pointer, KeyCode button){ log.row(CALLED, 25, x, y, pointer, button.ordinal()); return false; }
        @Override public boolean tap(float x, float y, int count, KeyCode button){ log.row(CALLED, 26, x, y, count, button.ordinal()); return false; }
        @Override public boolean pan(float x, float y, float dx, float dy){ log.row(CALLED, 27, x, y, dx, dy); return false; }
        @Override public boolean panStop(float x, float y, int pointer, KeyCode button){ log.row(CALLED, 28, x, y, pointer, button.ordinal()); return false; }
        @Override public boolean zoom(float from, float to){ log.row(CALLED, 29, from, to); return false; }
        @Override public boolean pinch(Vec2 a, Vec2 b, Vec2 c, Vec2 d){ log.row(CALLED, 30, a.x, b.x, c.x, d.x); return false; }
        @Override public void pinchStop(){ log.row(CALLED, 31); }
    }

    static Element named(String name){
        Element element = new Element();
        element.name = name;
        return element;
    }

    static int kind(Object o, Handler of){
        return o == of ? 1 : o instanceof GestureDetector d ? d.getListener() == of ? 2 : 3 : 4;
    }

    static void scenery(Handler of, Group hud, Table table){
        for(InputProcessor p : Core.input.getInputProcessors()) log.row(RESULT, 1, kind(p, of));
        log.row(RESULT, 2, of.detector == null, of.uiGroup == null);
        if(of.detector != null){
            log.row(RESULT, 6, get(of.detector, "tapRectangleWidth"), get(of.detector, "tapRectangleHeight"), get(of.detector, "longPressSeconds"),
                (int)(long)(Long)get(of.detector, "tapCountInterval"), (int)(long)(Long)get(of.detector, "maxFlingDelay"));
        }
        // the trees are new, and empty
        QuadTree<?> plans = (QuadTree<?>)get(of, "playerPlanTree"), select = (QuadTree<?>)get(of, "selectPlanTree");
        log.row(RESULT, 7, plans.bounds.width, plans.bounds.height, select.bounds.width, plans.totalObjects, select.totalObjects);
        of.selectPlans.clear();
        of.selectPlans.add(new BuildPlan(1, 1, 0, Blocks.router));
        of.updateSelectQuadtree();
        if(hud == null) return;
        Group group = (Group)get(of, "group");
        for(Element e : hud.getChildren()){
            log.row(RESULT, 3, e == group ? 1 : e == of.uiGroup ? 2 : e == table ? 3 : "overlaymarker".equals(e.name) ? 4 : 5, e.touchable.ordinal(), e.fillParent);
        }
        for(Element e : table.getChildren()) log.row(RESULT, 4, "placement".equals(e.name));
        log.row(RESULT, 5, group.parent == hud, group.getChildren().size);
    }

    static void touches(){
        InputMultiplexer all = Core.input.getInputMultiplexer();
        all.keyDown(KeyCode.a);
        // a tap, a drag, and two fingers
        all.touchDown(100, 50, 0, KeyCode.mouseLeft);
        all.touchUp(100, 50, 0, KeyCode.mouseLeft);
        all.touchDown(100, 50, 0, KeyCode.mouseRight);
        all.touchDragged(150, 60, 0);
        all.touchDragged(170, 90, 0);
        all.touchUp(170, 90, 0, KeyCode.mouseRight);
        all.touchDown(10, 20, 0, KeyCode.mouseLeft);
        all.touchDown(60, 20, 1, KeyCode.mouseLeft);
        all.touchDragged(90, 20, 1);
        all.touchUp(90, 20, 1, KeyCode.mouseLeft);
        all.touchUp(10, 20, 0, KeyCode.mouseLeft);
    }

    static String placed() throws Exception{
        Scene was = Core.scene;
        log = new Log();
        log.all = true;
        Told told = new Told();
        set(told, "inv", new Inventory());
        set(told, "config", new Config());
        set(told, "planConfig", new PlanConfig());
        Core.input.getInputProcessors().clear();
        InputProcessor other = new InputProcessor(){};
        Core.input.addProcessor(other);
        Vars.world.resize(23, 17);
        // detectors of something else, and of nothing
        Core.input.addProcessor(new GestureDetector(new GestureListener(){}));
        Core.input.addProcessor(new GestureDetector(null));
        // without a scene
        Core.scene = null;
        told.add();
        scenery(told, null, null);
        // one with no listener can't be touched
        Core.input.getInputProcessors().remove(p -> p instanceof GestureDetector d && d.getListener() == null);
        touches();
        told.add();
        scenery(told, null, null);
        told.remove();
        scenery(told, null, null);
        // with one, and a table of the last handler's
        Core.gl = Core.gl20 = new MockGL20();
        Core.scene = new Scene();
        Core.gl = Core.gl20 = null;
        WidgetGroup hud = new WidgetGroup();
        Core.scene.root.addChild(hud);
        Vars.ui.hudGroup = hud;
        Table table = new Table();
        table.name = "inputTable";
        table.addChild(named("old"));
        hud.addChild(named("first"));
        hud.addChild(table);
        hud.addChild(named("overlaymarker"));
        hud.addChild(named("last"));
        told.add();
        scenery(told, hud, table);
        // another handler, as a game that turns from touch to mouse makes
        Told next = new Told();
        set(next, "inv", new Inventory());
        set(next, "config", new Config());
        set(next, "planConfig", new PlanConfig());
        next.add();
        scenery(told, hud, table);
        scenery(next, hud, table);
        told.remove();
        scenery(told, hud, table);
        next.remove();
        scenery(next, hud, table);
        next.remove();
        scenery(next, hud, table);
        // without the table
        table.remove();
        told.add();
        scenery(told, hud, table);
        told.remove();
        scenery(told, hud, table);
        Core.input.removeProcessor(other);
        String text = log.json();
        Core.scene = was;
        return text;
    }

    // Saving a schematic: what is asked of the interface and of the list, in order.
    static final List<String> asked = new ArrayList<>();
    static Cons<String> typed;
    static Runnable confirmed;

    static String named(Schematic s){
        return s.width + " " + s.tags.get("name", "-") + " " + s.tags.get("description", "-");
    }

    static class UiProbe extends UI{
        @Override public void showTextInput(String title, String text, int length, String def, Cons<String> then){
            asked.add("text " + title + " " + text + " " + length + " <" + def + ">");
            typed = then;
        }
        @Override public void showConfirm(String title, String text, Runnable then){
            asked.add("confirm " + title + " " + text);
            confirmed = then;
        }
        @Override public void showInfoFade(String info){ asked.add("fade " + info); }
    }
    static class ShownProbe extends mindustry.ui.dialogs.SchematicsDialog{
        @Override public void showInfo(Schematic s){ asked.add("info " + named(s)); }
    }
    static class ListProbe extends Schematics{
        Seq<Schematic> list;
        @Override public Seq<Schematic> all(){ return list; }
        @Override public void add(Schematic s){ asked.add("add " + named(s)); list.add(s); }
        @Override public void overwrite(Schematic target, Schematic with){ asked.add("overwrite " + named(target) + " with " + named(with)); }
    }

    static Schematic schematic(int width, String name){
        return new Schematic(new Seq<>(), name == null ? new StringMap() : StringMap.of("name", name), width, 1);
    }

    static String saved() throws Exception{
        UI uiWas = Vars.ui;
        Schematics was = Vars.schematics;
        Vars.ui = allocate(UiProbe.class);
        Vars.ui.schematics = allocate(ShownProbe.class);
        ListProbe list = allocate(ListProbe.class);
        list.list = new Seq<>();
        Vars.schematics = list;
        list.list.add(schematic(1, "one"), schematic(2, "two"), schematic(3, "two"));
        Events.on(SchematicCreateEvent.class, e -> asked.add("event " + named(e.schematic)));
        Told told = new Told();
        // nothing to save
        told.lastSchematic = null;
        callOn(told, "showSchematicSave");
        asked.add("then");
        // a new name, no name, a name that two have, and again
        int width = 10;
        for(String name : new String[]{"new", "", "two", "new", "one"}){
            told.lastSchematic = schematic(width++, null);
            confirmed = null;
            callOn(told, "showSchematicSave");
            // what is saved is what was there as the question came up
            told.lastSchematic = schematic(99, "later");
            typed.get(name);
            asked.add("then");
            if(confirmed != null && !name.equals("one")) confirmed.run();
        }
        Vars.ui = uiWas;
        Vars.schematics = was;
        StringJoiner text = new StringJoiner("\", \"", "[\"", "\"]");
        for(String s : asked) text.add(s);
        return text.toString();
    }

    static String draws() throws Exception{
        Core.batch = new Recorder();
        Core.atlas = new Atlas();
        Core.atlas.find("error");
        Core.atlas.setErrorRegion("error");
        // drawSelection's text, and the icons of loopPayloadCommand
        Fonts.outline = font();
        Icon.download = new TextureRegionDrawable(Core.atlas.find("icon-download"));
        Icon.upload = new TextureRegionDrawable(Core.atlas.find("icon-upload"));
        renderer.pixelate = true; // the names of players need fonts, unless this is on
        for(String[] names : new String[][]{ground, ores, built, placed, {"core-shard", "air", "stone-wall"}}){
            for(String name : names){
                Block block = Vars.content.block(name);
                block.load();
                block.loadIcon();
            }
        }
        for(ContentType type : new ContentType[]{ContentType.item, ContentType.liquid, ContentType.unit}){
            for(Content content : Vars.content.getBy(type)) ((UnlockableContent)content).loadIcon();
        }
        for(Block block : Vars.content.blocks()){
            // a plan to break something has the block that stands there
            if(block instanceof mindustry.world.blocks.ConstructBlock){
                block.load();
                block.loadIcon();
            }
        }
        others = new PlayerProbe[]{new PlayerProbe(), new PlayerProbe()};
        for(int i = 0; i < others.length; i++){
            others[i].id = 301 + i;
            others[i].name = "other";
            others[i].color.set(0.25f + i * 0.5f, 0.5f, 0.75f, 1f);
        }

        List<String> cases = new ArrayList<>();
        for(int number = 0; number < DRAWS; number++){
            int caseSeed = seed + 1000 + number;
            Rand rand = new Rand(caseSeed);
            log = new Log();
            Time.clear();
            Time.setInternalTime(1000);
            Time.time = 1000f;
            Mathf.rand.setSeed(caseSeed + 2);
            makeCase(rand);
            clearHandler(rand);
            log = new Log();
            Mathf.rand.setSeed(caseSeed + 1);
            for(PlayerProbe other : others){
                other.previews.clear();
                set(other, "previewPlanTree", null);
                set(other, "planEachable", null);
                other.previewPlansDirty = false;
            }
            StringJoiner drawn = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 0; i < STEPS; i++){
                aim(rand);
                operate(rand, i == 0 ? 0 : rand.random(32));
                updateTeams();
                aim(rand);
                Time.globalTime = rand.random(200f);
                Time.time = rand.random(200f);
                Time.delta = one(rand, 1) ? 1f : 2.5f;
                Groups.player.add(player);
                for(PlayerProbe other : others) Groups.player.add(other);
                int kind = rand.random(KINDS - 1);
                set(renderer, "camerascale", one(rand, 1) ? 1f : rand.random(1.5f, 6f));
                Fonts.outline.setUseIntegerPositions(one(rand, 1));
                sprite(rand, kind);
                Groups.player.remove(player);
                for(PlayerProbe other : others) Groups.player.remove(other);
                drawn.add("[" + kind + ", " + take() + "]");
                Font font = Fonts.outline;
                log.row(RESULT, 8, font.usesIntegerPositions(), font.getData().scaleX, font.getData().scaleY, font.getColor().toFloatBits());
                Time.delta = 1f;
                Time.time = 1000f;
                state();
            }
            log.row(LAST, Mathf.rand.nextInt(), rand.nextInt());
            Time.clear();
            cases.add("{\"seed\": " + caseSeed + ", \"log\": " + log.json() + ", \"drawn\": " + drawn + "}");
        }
        return "{\"steps\": " + STEPS + ", \"font\": \"" + FONT.replace("\"", "\\\"").replace("\n", "\\n") + "\", \"scene\": " + placed() + ", \"saved\": " + saved() + ", \"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    // DesktopInput: the keys, the mouse, the scene and the interface are a stream's, and each step is one update.

    static class Desktop extends DesktopInput{
        boolean hint(){ return showsHint(this); }
    }

    static boolean showsHint(DesktopInput on){
        try{
            Method m = DesktopInput.class.getDeclaredMethod("showHint");
            m.setAccessible(true);
            return (Boolean)m.invoke(on);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static class Keys extends Pointer{
        final Set<KeyBind> down = new HashSet<>(), tapped = new HashSet<>(), released = new HashSet<>();
        final Map<KeyBind, Float> axes = new HashMap<>();
        boolean control;
        @Override public boolean keyDown(KeyBind key){ return down.contains(key); }
        @Override public boolean keyTap(KeyBind key){ return tapped.contains(key); }
        @Override public boolean keyRelease(KeyBind key){ return released.contains(key); }
        @Override public float axis(KeyBind key){ return axes.getOrDefault(key, 0f); }
        @Override public float axisTap(KeyBind key){ return axes.getOrDefault(key, 0f); }
        @Override public boolean ctrl(){ return control; }

        void clear(){
            down.clear();
            tapped.clear();
            released.clear();
            axes.clear();
            control = false;
        }
        /** 0 held, 1 pressed, 2 let go. */
        void press(String name, int how){
            KeyBind key = key(name);
            if(how == 2) released.add(key);
            else down.add(key);
            if(how == 1) tapped.add(key);
        }
    }

    static KeyBind key(String name){
        try{
            return (KeyBind)Binding.class.getField(name).get(null);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }

    static class ListFrag extends PlayerListFragment{ @Override public void toggle(){ log.row(CALLED, 42); } }
    static class MiniFrag extends MinimapFragment{
        boolean open;
        @Override public void toggle(){ log.row(CALLED, 43); }
        @Override public boolean shown(){ return open; }
    }
    static class HudFrag extends HudFragment{
        boolean open;
        @Override public boolean shown(){ return open; }
    }
    static class ConsoleFrag extends ConsoleFragment{
        boolean open;
        @Override public boolean shown(){ return open; }
    }
    static class PlanetProbe extends mindustry.ui.dialogs.PlanetDialog{ @Override public void toggle(){ log.row(CALLED, 44); } }
    static class ResearchProbe extends mindustry.ui.dialogs.ResearchDialog{ @Override public void toggle(){ log.row(CALLED, 45); } }
    static class SchematicsProbe extends mindustry.ui.dialogs.SchematicsDialog{ @Override public void toggle(){ log.row(CALLED, 46); } }
    static class DesktopUI extends UI{
        @Override public void showTextInput(String title, String text, int length, String def, Cons<String> then){
            log.row(CALLED, 47, title.length(), text.length(), length, def.length());
            then.get("here");
        }
    }

    /** What a block's own drawing lights is its own lane's to check. */
    static class Dark extends mindustry.graphics.LightRenderer{
        @Override public void add(Runnable run){}
        @Override public void add(float x, float y, float radius, Color color, float opacity){}
        @Override public void add(float x, float y, TextureRegion region, Color color, float opacity){}
        @Override public void add(float x, float y, TextureRegion region, float rotation, Color color, float opacity){}
        @Override public void line(float x, float y, float x2, float y2, float stroke, Color tint, float alpha){}
    }

    static Graphics.Cursor[] cursors;

    static int cursor(Graphics.Cursor cursor){
        for(int i = 0; i < 4; i++) if(cursors[i] == cursor) return 100 + i;
        return ((Graphics.Cursor.SystemCursor)cursor).ordinal();
    }

    static final String[] anyKeys = {
        "boost", "respawn", "control", "select", "deselect", "breakBlock", "clearBuilding", "pauseBuilding", "schematicSelect", "rebuildSelect", "schematicFlipX", "schematicFlipY", "diagonalPlacement", "rotatePlaced",
        "commandMode", "commandQueue", "createControlGroup", "selectAcrossScreen", "pan", "mouseMove", "detachCamera", "teleportCursor", "ping", "pickupCargo", "dropCargo"
    };
    static final String[] commandKeys = {"selectAllUnits", "selectAllUnitTransport", "selectAllUnitFactories", "blockSelect01", "blockSelect01", "blockSelect02", "blockSelect02", "blockSelect10"};
    static final String[] uiKeys = {"minimap", "planetMap", "research", "schematicMenu", "toggleBlockStatus", "togglePowerLines", "playerList", "debugHitboxes"};
    static final String[] flags = {"hints", "buildautopause", "smoothcamera", "commandmodehold", "distinctcontrolgroups", "doubletapmine", "blockreplace", "conveyorpathfinding", "swapdiagonal"};
    static final PlaceMode[] modes = {null, PlaceMode.none, PlaceMode.breaking, PlaceMode.placing};

    static void press(Rand rand, Keys keys){
        switch(rand.random(8)){
            case 0, 1 -> keys.press("select", rand.random(2));
            case 2 -> keys.press("breakBlock", rand.random(2));
            case 3 -> {
                String name = one(rand, 1) ? "schematicSelect" : "rebuildSelect";
                keys.press(name, rand.random(2));
                if(one(rand, 1)) keys.press("breakBlock", rand.random(2));
            }
            case 4 -> {
                keys.press("commandMode", rand.random(1));
                keys.press(pick(rand, commandKeys), 1);
                if(one(rand, 2)) keys.press("selectAcrossScreen", 0);
                if(one(rand, 1)) keys.press("createControlGroup", 0);
            }
            case 5 -> {
                String name = one(rand, 1) ? "pickupCargo" : "dropCargo";
                keys.press(name, rand.random(1));
            }
            case 6 -> keys.press(pick(rand, uiKeys), 1);
            case 7 -> {
                keys.press("control", 0);
                keys.press("select", 1);
            }
            default -> {
            }
        }
        for(int i = rand.random(2); i > 0; i--){
            String name = pick(rand, anyKeys);
            keys.press(name, rand.random(2));
        }
        if(one(rand, 1)){
            float x = rand.random(-1, 1), y = rand.random(-1, 1);
            keys.axes.put(key("moveX"), x);
            keys.axes.put(key("moveY"), y);
        }
        if(one(rand, 3)) keys.axes.put(key("rotate"), rand.random(-2, 2) * 0.75f);
        if(one(rand, 3)) keys.axes.put(key("zoom"), rand.random(-2, 2) * 0.75f);
        keys.control = one(rand, 3);
    }

    /** What the last thing prepared needs of the keys, let go or pressed: a name for each, or null. */
    static String[] wanted;
    static int wantedHow;

    /** Something for the keys to act on. */
    static void prepare(Rand rand, Desktop on){
        int x = Mathf.clamp(World.toTile(Core.input.mouseWorldX()), 0, W - 1), y = Mathf.clamp(World.toTile(Core.input.mouseWorldY()), 0, H - 1);
        wanted = null;
        switch(rand.random(24)){
            case 0, 1 -> {
                on.block = one(rand, 3) ? null : block(rand, placed);
                on.rotation = rand.random(3);
                if(on.block != null && one(rand, 2)) on.block.lastConfig = plannedConfig(rand, on.block);
            }
            case 2, 3 -> {
                // a plan under the mouse
                on.block = null;
                BuildPlan plan = one(rand, 2) ? new BuildPlan(x, y) : new BuildPlan(x, y, rand.random(3), block(rand, placed));
                plan.initialized = one(rand, 3);
                if(one(rand, 3)) plan.progress = rand.random(1f);
                player.of.plans.addLast(plan);
                if(one(rand, 1)) player.of.plans.addLast(new BuildPlan(rand.random(W - 1), rand.random(H - 1), rand.random(3), block(rand, placed)));
                if(one(rand, 2)) on.splan = plan;
                on.mode = PlaceMode.none;
            }
            case 4 -> {
                on.block = null;
                for(int i = rand.random(2); i >= 0; i--){
                    Block block = block(rand, placed);
                    int px = x(rand), py = y(rand), rotation = rand.random(3);
                    on.selectPlans.add(new BuildPlan(px, py, rotation, block, plannedConfig(rand, block)));
                }
                if(one(rand, 1)) on.selectPlans.add(new BuildPlan(x, y, 0, Blocks.itemBridge, new Point2(2, 0)), new BuildPlan(x + 2, y, 0, Blocks.itemBridge));
                on.schematicX = x + rand.random(-1, 1);
                on.schematicY = y;
                if(one(rand, 1)) on.lastSchematic = schematic(3, "it");
                if(one(rand, 2)) press("deselect", 1);
            }
            case 5, 6 -> {
                on.mode = pick(rand, modes);
                if(on.mode == PlaceMode.placing) on.block = block(rand, placed);
                on.selectX = one(rand, 2) ? -1 : x + rand.random(-6, 6);
                on.selectY = one(rand, 4) ? -1 : y + rand.random(-6, 6);
                on.schemX = one(rand, 3) ? -1 : x + rand.random(-6, 6);
                on.schemY = one(rand, 4) ? -1 : y + rand.random(-6, 6);
                on.deleting = one(rand, 1);
                if(one(rand, 2)){
                    on.lastLineX = x;
                    on.lastLineY = y - rand.random(1);
                    press("diagonalPlacement", rand.random(1, 2));
                }
            }
            case 7 -> {
                on.block = null;
                for(int i = rand.random(3); i > 0; i--) on.selectedUnits.add(units[rand.random(1, 7)]);
                for(int i = rand.random(2); i > 0; i--) on.commandBuildings.add(builds.get(rand.random(builds.size - 1)));
                on.commandMode = true;
                if(one(rand, 1)){
                    // one that isn't in the world
                    Unit gone = UnitTypes.dagger.create(Team.sharded);
                    gone.id = FIRST + 50;
                    on.selectedUnits.add(gone);
                }
            }
            case 8 -> {
                on.block = null;
                player.of.stack.set(Vars.content.item(rand.random(5)), rand.random(12));
                on.droppingItem = one(rand, 1);
                if(one(rand, 1)) player.of.mineTile = Vars.world.tile(x, y);
                on.prevSelected = Vars.world.tile(x, y);
                if(one(rand, 1)){
                    player.of.plans.clear();
                    press("deselect", 1);
                }
            }
            case 9 -> {
                // what is left of another team's, or of none, under the mouse
                on.block = null;
                on.selectPlans.clear();
                Tile tile = Vars.world.tile(x, y);
                if(tile.build == null) tile.setBlock(block(rand, new String[]{"copper-wall", "router", "conveyor"}), one(rand, 3) ? Team.crux : Team.derelict, rand.random(3));
                if(one(rand, 1)) press("select", 1);
            }
            case 10 -> {
                // what was destroyed around the mouse
                on.block = null;
                on.selectX = on.selectY = -1;
                on.mode = PlaceMode.none;
                on.schemX = x + rand.random(-6, 0);
                on.schemY = y + rand.random(-6, 0);
                for(int i = rand.random(3); i >= 0; i--){
                    int px = Mathf.clamp(x + rand.random(-6, 6), 0, W - 1), py = Mathf.clamp(y + rand.random(-6, 6), 0, H - 1), rotation = rand.random(3);
                    Vars.state.teams.get(Team.sharded).plans.addLast(new Teams.BlockPlan(px, py, (short)rotation, block(rand, placed), null));
                }
                press("rebuildSelect", 2);
            }
            case 11 -> {
                Core.settings.put("detach-camera", one(rand, 1));
                on.panning = true;
                press("detachCamera", 1);
            }
            case 12 -> {
                // the player's plans, the last of them under the mouse
                on.block = null;
                on.selectPlans.clear();
                on.mode = PlaceMode.none;
                on.movedPlan = one(rand, 3);
                for(int i = rand.random(2); i >= 0; i--) player.of.plans.addLast(new BuildPlan(rand.random(W - 1), rand.random(H - 1), rand.random(3), block(rand, placed)));
                player.of.plans.addLast(new BuildPlan(x, y, rand.random(3), block(rand, placed)));
                press("select", 2);
            }
            case 13 -> {
                on.block = null;
                on.commandMode = true;
                for(int i = rand.random(2); i >= 0; i--) on.selectedUnits.add(units[rand.random(1, 7)]);
                for(int i = rand.random(2); i >= 0; i--) on.commandBuildings.add(builds.get(rand.random(builds.size - 1)));
                if(one(rand, 1)) press("commandQueue", 1, "commandMode");
                else press(pick(rand, commandKeys), 1, "commandMode");
            }
            case 14, 15 -> {
                // over something to take, or to leave it on
                Position over = one(rand, 1) ? units[rand.random(units.length - 1)] : builds.get(rand.random(builds.size - 1));
                player.of.set(over.getX(), over.getY());
                player.set(over.getX(), over.getY());
                if(player.of instanceof Payloadc pay && one(rand, 1)) pay.addPayload(new BuildPayload(Blocks.copperWall, Team.sharded));
                press(one(rand, 1) ? "dropCargo" : "pickupCargo", rand.random(1));
            }
            case 16 -> {
                // a block that would shoot where others do, or has a config
                if(one(rand, 1)){
                    on.block = Blocks.duo;
                    Vars.state.rules.placeRangeCheck = true;
                    for(Building b : builds) b.wasVisible = true;
                }else{
                    on.block = Blocks.sorter;
                    on.block.lastConfig = Vars.content.item(rand.random(5));
                }
                on.mode = PlaceMode.none;
            }
            case 18, 19 -> {
                // breaks what it copies, or places a line from its end, or breaks from far away
                int how = rand.random(3);
                on.selectPlans.clear();
                on.block = null;
                on.mode = PlaceMode.breaking;
                on.selectX = on.schemX = x + rand.random(-6, 6);
                on.selectY = on.schemY = y + rand.random(-6, 6);
                if(how <= 1){
                    press("breakBlock", 2, "schematicSelect");
                }else if(how == 2){
                    on.mode = PlaceMode.placing;
                    on.block = Blocks.conveyor;
                    press("select", 2, "boost");
                }else{
                    on.selectX = x - rand.random(50, 120);
                    if(one(rand, 1)) press("breakBlock", 0, "schematicSelect");
                    else press("breakBlock", 0);
                    if(one(rand, 2)) on.schemX = -1;
                }
            }
            case 20 -> {
                Tile tile = Vars.world.tile(x, y);
                if(tile.build == null) tile.setBlock(Blocks.duo, Team.sharded, 0);
                on.recentRespawnTimer = 0f;
                press("select", 1, "control");
            }
            case 21, 22 -> press("teleportCursor", 1);
            case 23 -> {
                // mines what is under the mouse, or no longer does
                on.block = null;
                on.selectPlans.clear();
                on.mode = PlaceMode.none;
                player.of.plans.clear();
                Tile tile = Vars.world.tile(x, y);
                if(one(rand, 1)) player.of.mineTile = tile;
                on.prevSelected = one(rand, 1) ? tile : null;
                press("select", 1);
            }
            case 17 -> {
                // a control group with units that are gone
                on.block = null;
                on.commandMode = true;
                on.controlGroups[0] = IntSeq.with(units[rand.random(1, 5)].id, 5, 6, units[rand.random(1, 5)].id, 7);
                press("blockSelect01", 1, "commandMode");
            }
            default -> {
                on.block = null;
                on.selectPlans.clear();
                on.mode = PlaceMode.none;
                player.of.plans.clear();
                on.isBuilding = one(rand, 1);
                player.shooting = true;
                press("pauseBuilding", 1);
            }
        }
    }

    static void press(String name, int how, String... held){
        wantedHow = how;
        wanted = new String[held.length + 1];
        wanted[0] = name;
        System.arraycopy(held, 0, wanted, 1, held.length);
    }

    static String desktop() throws Exception{
        shown = 3;
        Keys keys = new Keys();
        Core.input = pointer = keys;
        DesktopUI ui = allocate(DesktopUI.class);
        ui.chatfrag = chat;
        ui.listfrag = allocate(ListFrag.class);
        MiniFrag mini = allocate(MiniFrag.class);
        ui.minimapfrag = mini;
        HudFrag hud = allocate(HudFrag.class);
        ui.hudfrag = hud;
        ConsoleFrag console = allocate(ConsoleFrag.class);
        ui.consolefrag = console;
        ui.planet = allocate(PlanetProbe.class);
        ui.research = allocate(ResearchProbe.class);
        ui.schematics = allocate(SchematicsProbe.class);
        Element[] focuses = {null, new Element(), new Table(), new Element()};
        set(ui.listfrag, "content", focuses[2]);
        set(ui.minimapfrag, "elem", focuses[3]);
        cursors = new Graphics.Cursor[4];
        for(int i = 0; i < 4; i++) cursors[i] = new Graphics.Cursor(){ @Override public void dispose(){} };
        ui.repairCursor = cursors[0];
        ui.drillCursor = cursors[1];
        ui.targetCursor = cursors[2];
        ui.unloadCursor = cursors[3];
        Vars.ui = ui;
        if(Vars.schematics == null) Vars.schematics = new Schematics();
        Core.scene = scene;
        set(renderer, "lights", allocate(Dark.class));
        Fonts.outline = font();
        Events.on(LineConfirmEvent.class, e -> log.row(EVENT, 4));
        Events.on(TapEvent.class, e -> log.row(EVENT, 5, code(e.tile)));

        // what a new one has
        log = new Log();
        Desktop made = new Desktop();
        for(long at : clocks(made)) log.row(RESULT, at);
        log.row(RESULT, made.panScale, made.panSpeed, made.panBoostSpeed, made.movement.x);
        desktopOwn(made);
        String fresh = log.json();

        List<String> cases = new ArrayList<>();
        for(int number = 0; number < DESKTOPS; number++){
            int caseSeed = seed + 2000 + number;
            Rand rand = new Rand(caseSeed);
            log = new Log();
            Time.clear();
            Time.setInternalTime(1000);
            Time.time = 1000f;
            Mathf.rand.setSeed(caseSeed + 2);
            Desktop on = new Desktop();
            Vars.control.input = on;
            set(on, "inv", new Inventory());
            set(on, "config", config);
            set(on, "planConfig", new PlanConfig());
            keys.clear();
            player.boosting = false;
            player.mouseX = player.mouseY = 0f;
            for(String flag : flags) Core.settings.put(flag, one(rand, 1));
            Core.settings.put("detach-camera", false);
            Core.settings.put("drawhitboxes", false);
            Core.settings.put("blockstatus", false);
            Core.settings.put("lasersopacity", 60);
            Core.settings.put("preferredlaseropacity", 100);
            makeCase(rand);
            clearHandler(rand, on);
            log = new Log();
            Mathf.rand.setSeed(caseSeed + 1);
            StringJoiner drawn = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 0; i < DESKTOP_STEPS; i++){
                aim(rand);
                prepare(rand, on);
                keys.clear();
                press(rand, keys);
                if(wanted != null) for(int j = 0; j < wanted.length; j++) keys.press(wanted[j], j == 0 ? wantedHow : 0);
                Binding.commandQueue.value = new KeyBind.Axis(one(rand, 1) ? KeyCode.c : KeyCode.mouseMiddle);
                if(one(rand, 5)){
                    String flag = pick(rand, flags);
                    Core.settings.put(flag, !Core.settings.getBool(flag));
                }
                if(Core.settings.getBool("detach-camera") && one(rand, 2)) Core.settings.put("detach-camera", false);
                scene.over = one(rand, 7);
                scene.field = one(rand, 15);
                scene.dialog = one(rand, 15);
                scene.keyboard = one(rand, 9);
                scene.scroll = one(rand, 5);
                scene.focus = pick(rand, focuses);
                chat.open = one(rand, 11);
                mini.open = one(rand, 11);
                hud.open = !one(rand, 5);
                console.open = one(rand, 11);
                renderer.cutscene = one(rand, 15);
                player.gone = one(rand, 9);
                player.shooting = one(rand, 2);
                quiet[0].host = one(rand, 5);
                quiet[0].client = one(rand, 11) && !quiet[0].host;
                boolean editor = Vars.state.rules.editor;
                if(one(rand, 9)) Vars.state.rules.editor = true;
                Vars.state.rules.infiniteResources = one(rand, 5);
                Vars.state.rules.sector = one(rand, 5) ? Planets.serpulo.sectors.get(15) : null;
                Vars.state.gameOver = one(rand, 7);
                Vars.state.won = one(rand, 1);
                Vars.state.rules.pvp = one(rand, 3);
                int mode = rand.random(15);
                Vars.state.set(mode == 0 ? State.menu : mode <= 2 ? State.paused : State.playing);
                if(one(rand, 5)) on.spectating = units[rand.random(units.length - 1)];
                // Java's clock can't be set, so a time is either ahead of it or long gone.
                long soon = Time.millis() + 1000000;
                on.selectMillis = one(rand, 1) ? soon : 0;
                on.lastCtrlGroupSelectMillis = one(rand, 1) ? soon : 0;
                on.lastPayloadKeyTapMillis = one(rand, 3) ? soon : 0;
                on.lastPayloadKeyHoldMillis = one(rand, 3) ? soon : 0;
                long[] set = clocks(on);
                if(one(rand, 5)) Core.settings.remove("distinctcontrolgroups");
                for(WeaponMount mount : player.of.mounts) mount.target = units[6];
                delta(rand);
                log.row(OP, i);
                log.row(RESULT, on.hint());
                try{
                        on.update();
                }catch(mindustry.net.ValidateException e){
                    log.row(RESULT, 9999);
                }
                for(int j = 0; j < set.length; j++) log.row(RESULT, j, set[j] != clocks(on)[j]);
                switch(rand.random(7)){
                    case 0 -> {
                        KeyCode button = pick(rand, new KeyCode[]{KeyCode.mouseLeft, KeyCode.mouseRight, KeyCode.mouseMiddle});
                        on.commandMode = !one(rand, 3);
                        if(one(rand, 1)) on.selectedUnits.add(units[rand.random(1, 5)]);
                        log.row(RESULT, on.tap(pointer.x, pointer.y, rand.random(1, 2), button), on.touchDown((float)pointer.x, (float)pointer.y, 0, button));
                    }
                    case 1 -> {
                        Schematic cut = Vars.schematics.create(rand.random(W - 1), rand.random(H - 1), rand.random(W - 1), rand.random(H - 1));
                        cut.tiles.add(new Schematic.Stile(Blocks.itemSource, 0, 0, null, (byte)0));
                        int how = rand.random(2);
                        if(how == 2) on.useSchematic(cut);
                        else on.useSchematic(cut, how == 1);
                    }
                    case 2 -> on.panCamera(new Vec2(rand.random(100f), rand.random(100f)));
                    case 3 -> {
                        if(one(rand, 1)) Vars.state.set(State.menu);
                        on.updateState();
                    }
                    case 4 -> {
                        if(one(rand, 5)) on.reset();
                    }
                    default -> {
                    }
                }
                log.row(RESULT, on.isBreaking(), on.selectedBlock(), on.isPlacing(), on.getMouseX(), on.getMouseY());
                Vars.state.set(State.playing);
                Vars.state.rules.sector = null;
                Vars.state.rules.editor = editor;
                Vars.state.gameOver = false;
                player.gone = false;
                quiet[0].host = quiet[0].client = false;
                updateTeams();
                desktopState(on);
                Time.globalTime = rand.random(200f);
                Time.time = rand.random(200f);
                set(renderer, "camerascale", one(rand, 1) ? 1f : rand.random(1.5f, 6f));
                Core.camera.update();
                on.drawBottom();
                Lines.stroke(3f);
                on.drawTop();
                drawn.add("[0, " + take() + "]");
                Time.time = 1000f;
                Time.delta = 1f;
            }
            for(String flag : new String[]{"detach-camera", "drawhitboxes", "blockstatus"}) log.row(RESULT, Core.settings.getBool(flag));
            log.row(RESULT, Core.settings.getInt("lasersopacity"), Core.settings.getInt("preferredlaseropacity"));
            log.row(LAST, Mathf.rand.nextInt(), rand.nextInt());
            Time.clear();
            cases.add("{\"seed\": " + caseSeed + ", \"log\": " + log.json() + ", \"drawn\": " + drawn + "}");
        }
        shown = SHOWN;
        Binding.commandQueue.value = Binding.commandQueue.defaultValue instanceof KeyBind.Axis a ? a : new KeyBind.Axis((KeyCode)Binding.commandQueue.defaultValue);
        return "{\"steps\": " + DESKTOP_STEPS + ", \"fresh\": " + fresh + ", \"font\": \"" + FONT.replace("\"", "\\\"").replace("\n", "\\n") + "\", \"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    static long[] clocks(DesktopInput on){
        return new long[]{on.selectMillis, on.lastCtrlGroupSelectMillis, on.lastPayloadKeyTapMillis, on.lastPayloadKeyHoldMillis};
    }

    static final int DESKTOPS = 40, DESKTOP_STEPS = 50;

    static void desktopOwn(Desktop on){
        Schematic last = on.lastSchematic;
        log.row(STATE, on.mode == null ? -1 : on.mode.ordinal(), cursor(on.cursorType), on.selectX, on.selectY, on.schemX, on.schemY, on.lastLineX, on.lastLineY, on.schematicX, on.schematicY, on.selectScale, code(on.splan),
            on.deleting, on.shouldShoot, on.panning, on.movedPlan, code(on.prevSelected), on.lastCtrlGroup, get(on, "changedCursor"), get(on, "buildPlanMouseOffsetX"), get(on, "buildPlanMouseOffsetY"), on.tappedOne,
            on.commandRectX, on.commandRectY, on.buildWasAutoPaused, on.recentRespawnTimer, last == null ? -1 : last.tiles.size, last == null ? -1 : last.width, last == null ? -1 : last.height, on.bplan.config == null);
        for(int i = 0; i < on.controlGroups.length; i++){
            IntSeq group = on.controlGroups[i];
            if(group == null) continue;
            log.row(FOUND, 20, i, group.size);
            for(int j = 0; j < group.size; j++) log.row(FOUND, 21, group.get(j));
        }
    }

    static void desktopState(Desktop on){
        state(on);
        desktopOwn(on);
        Unit unit = player.of;
        int shoot = 0;
        int targets = 0;
        for(WeaponMount mount : unit.mounts) if(mount.target != null) targets++;
        for(Unit u : units) if(u.controller() instanceof CommandAI ai) log.row(FOUND, 22, id(u), ai.targetPos == null ? (Object)(-1) : ai.targetPos.x, code(ai.attackTarget), ai.commandQueue.size);
        for(WeaponMount mount : unit.mounts) shoot = shoot * 4 + (mount.shoot ? 1 : 0) + (mount.rotate ? 2 : 0);
        log.row(PLAYER, unit.x, unit.y, unit.rotation, unit.vel.x, unit.vel.y, unit.aimX, unit.aimY, unit.isShooting, shoot, on.movement.x, on.movement.y, player.boosting, player.mouseX, player.mouseY,
            unit instanceof Payloadc pay ? pay.payloads().size : -1, targets);
    }
}

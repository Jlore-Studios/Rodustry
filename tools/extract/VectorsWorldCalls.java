// Rodustry: original file (GPL-3.0).
// The world lane's vectors for what a game sends: blocks, the wave spawner, objectives and logic's instructions, each
// run in a game of its own, on a server and on a client, with every packet that Call sends written down with its
// arguments, and what became of the game. Then what logic's rules ask of a client's screen, and the pictures an
// objective's marker takes from a display or a canvas. Written to RODUSTRY_OUT/vectors/world-calls.json for
// tests/core/world/Calls.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsWorldCalls.java
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.graphics.gl.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.ai.types.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.game.*;
import mindustry.game.MapObjectives.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.logic.*;
import mindustry.net.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.ui.fragments.*;
import mindustry.world.*;
import mindustry.world.blocks.campaign.LandingPad.*;
import mindustry.world.blocks.defense.AutoDoor.*;
import mindustry.world.blocks.defense.TargetDummy.*;
import mindustry.world.blocks.logic.*;
import mindustry.world.blocks.payloads.*;
import mindustry.world.blocks.payloads.PayloadConveyor.*;
import mindustry.world.blocks.storage.CoreBlock.*;
import mindustry.world.blocks.units.UnitAssembler.*;
import mindustry.world.blocks.units.UnitCargoLoader.*;
import mindustry.world.blocks.units.UnitFactory.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Files;
import java.nio.file.*;
import java.util.StringJoiner;

import static mindustry.Vars.*;

public class VectorsWorldCalls{
    /** A net that says what it's told to be, and writes down what is sent. */
    static class Told extends Net{
        final String role;
        StringJoiner sent = new StringJoiner(",\n  ", "[", "]");

        Told(String role){
            super(null);
            this.role = role;
        }

        @Override public boolean client(){ return role.equals("client"); }
        @Override public boolean server(){ return role.equals("server"); }
        @Override public boolean active(){ return !role.equals("alone"); }
        @Override public void send(Object packet, boolean reliable){ sent.add(packet(packet, reliable)); }
    }

    /** A client's, that keeps no list of what is gone. */
    public static class Forgetful extends NetClient{
        @Override public void addRemovedEntity(int id){}
        @Override public void clearRemovedEntity(int id){}
    }

    static String quote(Object text){
        return "\"" + text.toString().replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", "\\t") + "\"";
    }

    static String number(double d){
        return Double.isNaN(d) || Double.isInfinite(d) ? quote("" + d) : "" + d;
    }

    static String value(String field, Object x){
        if(x == null) return "\"null\"";
        // a unit's id: which unit
        if(field.equals("id") && x instanceof Integer i && Groups.unit.getByID(i) != null) return quote("id of " + Groups.unit.getByID(i).type);
        if(x instanceof Float f) return number(f);
        if(x instanceof Number n) return number(n.doubleValue());
        if(x instanceof Boolean) return x.toString();
        if(x instanceof String) return quote("'" + x);
        if(x instanceof Tile t) return quote("tile " + t.x + " " + t.y);
        if(x instanceof Building b) return quote("building " + b.tile.x + " " + b.tile.y);
        if(x instanceof Unit u) return quote("unit " + u.type);
        if(x instanceof Units.UnitSyncContainer c) return quote("whole " + c.unit.type);
        if(x instanceof Player) return quote("player");
        if(x instanceof Team t) return quote("team " + t.id);
        if(x instanceof MappableContent c) return quote("content " + c.name);
        if(x instanceof mindustry.entities.bullet.BulletType t) return quote("bullet " + (t == Bullets.fireball ? "fireball" : "other"));
        if(x instanceof byte[] bytes){
            StringBuilder hex = new StringBuilder("bytes ");
            for(byte b : bytes) hex.append(String.format("%02x", b & 0xff));
            return quote(hex);
        }
        throw new RuntimeException("no text for " + field + ": " + x.getClass());
    }

    static String packet(Object packet, boolean reliable){
        try{
            String name = packet.getClass().getSimpleName().replaceAll("CallPacket\\d*$", "");
            StringJoiner out = new StringJoiner(",", "[" + quote(name.substring(0, 1).toLowerCase() + name.substring(1)) + "," + reliable + ",{", "}]");
            for(Field field : packet.getClass().getFields()){
                if(field.getDeclaringClass() != packet.getClass() || field.get(packet) == null) continue;
                out.add(quote(field.getName()) + ":" + value(field.getName(), field.get(packet)));
            }
            return out.toString();
        }catch(IllegalAccessException e){
            throw new RuntimeException(e);
        }
    }

    static <T> T blank(Class<T> type) throws Exception{
        Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        field.setAccessible(true);
        return type.cast(((sun.misc.Unsafe)field.get(null)).allocateInstance(type));
    }

    @Test
    public void write() throws Throwable{
        Path dir = Paths.get(System.getenv("RODUSTRY_OUT"), "vectors");
        Files.createDirectories(dir);
        launch();
        netClient = blank(Forgetful.class);
        StringJoiner blocks = new StringJoiner(",\n", "[\n", "\n]"), logic = new StringJoiner(",\n", "[\n", "\n]");
        for(var entry : blocks()){
            for(String role : new String[]{"alone", "server", "client"}) blocks.add(run(entry.key, role, entry.value));
        }
        for(var entry : programs()){
            for(String role : new String[]{"alone", "server", "client"}) logic.add(program(entry.key, entry.value, role));
        }
        String text = "{\"blocks\":" + blocks + ",\n\"logic\":" + logic + ",\n\"screen\":" + screen() + ",\n\"command\":" + command() + ",\n\"pictures\":" + pictures() + "}\n";
        Files.write(dir.resolve("world-calls.json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static void launch() throws Throwable{
        boolean[] begins = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(Files.createTempDirectory("rodustry-vectors").toFile()));
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                headless = true;
                net = new Net(null);
                tree = new FileTree();
                Vars.init();
                content.createBaseContent();
                add(Vars.logic = new Logic());
                add(netServer = new NetServer());
                content.init();
            }

            @Override
            public void init(){
                super.init();
                begins[0] = true;
                Thread.currentThread().interrupt();
            }
        };

        new HeadlessApplication(core, t -> {
            if(!begins[0]) error[0] = t;
        });

        while(!begins[0]){
            if(error[0] != null) throw error[0];
            Thread.sleep(10);
        }
        Thread.sleep(100);
    }

    // Blocks

    interface Act{
        /** Runs in a new world, and says what became of it. */
        Object[] run() throws Exception;
    }

    /** A 40x40 map of stone, played, without power needs. */
    static void game(String role){
        Vars.net = new Told("alone");
        Groups.clear();
        Time.clear();
        logic.reset();
        world.loadGenerator(40, 40, tiles -> {
            for(int x = 0; x < 40; x++){
                for(int y = 0; y < 40; y++) tiles.set(x, y, new Tile(x, y, Blocks.stone, Blocks.air, Blocks.air));
            }
        });
        state.rules = new Rules();
        state.rules.waves = false;
        state.rules.unitCap = 100;
        state.rules.allowLogicData = true;
        state.set(GameState.State.playing);
        Time.time = 1000f;
        Time.delta = 1f;
        Mathf.rand.setSeed(17);
        Vars.net = new Told(role);
    }

    static Building put(Block block, int x, int y, Team team, int rotation){
        world.tile(x, y).setBlock(block, team, rotation);
        Building build = world.build(x, y);
        build.updateProximity();
        build.efficiency = build.optionalEfficiency = build.potentialEfficiency = 1f;
        return build;
    }

    static Unit unit(UnitType type, Team team, float x, float y){
        Unit unit = type.create(team);
        unit.set(x, y);
        unit.add();
        return unit;
    }

    static String run(String name, String role, Act act) throws Exception{
        game(role);
        StringJoiner after = new StringJoiner(",", "[", "]");
        for(Object x : act.run()) after.add(value("", x));
        after.add("" + Groups.unit.size()).add("" + Groups.bullet.size()).add("" + Mathf.rand.nextInt());
        return "{\"name\":" + quote(name) + ",\"role\":" + quote(role) + ",\"after\":" + after + ",\n \"sent\":" + ((Told)net).sent + "}";
    }

    static ObjectMap.Entry<String, Act> entry(String name, Act act){
        ObjectMap.Entry<String, Act> entry = new ObjectMap.Entry<>();
        entry.key = name;
        entry.value = act;
        return entry;
    }

    static Seq<ObjectMap.Entry<String, Act>> blocks(){
        return Seq.with(
        entry("spawnEffect", () -> {
            Unit unit = unit(UnitTypes.dagger, Team.crux, 80f, 96f);
            unit.rotation = 37f;
            spawner.spawnEffect(unit);
            return new Object[]{unit.hasEffect(StatusEffects.unmoving), unit.hasEffect(StatusEffects.invincible)};
        }),
        entry("landing", () -> {
            state.rules.sector = Planets.serpulo.sectors.get(3);
            LandingPadBuild pad = (LandingPadBuild)put(Blocks.landingPad, 12, 12, Team.crux, 0);
            pad.config = Items.titanium;
            pad.updateTile();
            Object[] out = {pad.isFake(), pad.cooldown, pad.arriving};
            state.rules.sector = null;
            return out;
        }),
        entry("door", () -> {
            AutoDoorBuild door = (AutoDoorBuild)put(Blocks.blastDoor, 12, 12, Team.sharded, 0);
            Unit unit = unit(UnitTypes.dagger, Team.sharded, door.x, door.y);
            Groups.update();
            state.teams.updateTeamStats();
            Time.time = 2000f;
            door.updateTile();
            boolean first = door.open;
            unit.remove();
            state.teams.updateTeamStats();
            Time.time = 3000f;
            door.updateTile();
            return new Object[]{first, door.open};
        }),
        entry("dummy", () -> {
            TargetDummyBuild dummy = (TargetDummyBuild)put(Blocks.targetDummy, 12, 12, Team.sharded, 0);
            dummy.updateTile();
            return new Object[]{dummy.unit};
        }),
        entry("core", () -> {
            CoreBuild core = (CoreBuild)put(Blocks.coreShard, 12, 12, Team.sharded, 0);
            Player player = Player.create();
            player.team(Team.sharded);
            core.requestSpawn(player);
            Unit unit = player.unit();
            return new Object[]{player.dead() ? null : unit, player.x, player.y};
        }),
        entry("drone", () -> {
            UnitAssemblerBuild assembler = (UnitAssemblerBuild)put(Blocks.tankAssembler, 12, 12, Team.sharded, 0);
            assembler.droneProgress = 1f;
            assembler.updateTile();
            return new Object[]{assembler.droneProgress, assembler.units.size};
        }),
        entry("assembled", () -> {
            UnitAssemblerBuild assembler = (UnitAssemblerBuild)put(Blocks.tankAssembler, 12, 12, Team.sharded, 0);
            assembler.progress = 1f;
            assembler.updateTile();
            return new Object[]{assembler.progress};
        }),
        entry("factory", () -> {
            UnitFactoryBuild factory = (UnitFactoryBuild)put(Blocks.groundFactory, 12, 12, Team.sharded, 0);
            Unit unit = UnitTypes.dagger.create(Team.sharded);
            unit.set(200f, 200f);
            factory.payload = new UnitPayload(unit);
            factory.progress = 5f;
            factory.dumpPayload();
            return new Object[]{factory.progress, factory.payload == null};
        }),
        entry("cargo", () -> {
            UnitTransportSourceBuild loader = (UnitTransportSourceBuild)put(Blocks.unitCargoLoader, 12, 12, Team.sharded, 0);
            loader.buildProgress = 1f;
            loader.updateTile();
            return new Object[]{loader.unit, loader.buildProgress};
        }),
        entry("conveyor", () -> {
            PayloadConveyorBuild conveyor = (PayloadConveyorBuild)put(Blocks.payloadConveyor, 12, 12, Team.sharded, 0);
            Unit unit = UnitTypes.flare.create(Team.sharded);
            unit.set(200f, 200f);
            conveyor.item = new UnitPayload(unit);
            conveyor.step = 1;
            conveyor.updateTile();
            return new Object[]{conveyor.item == null, conveyor.step};
        }),
        entry("fire", () -> {
            Damage.dynamicExplosion(160f, 160f, 21f, 0f, 0f, 8f, true);
            Time.delta = 2f;
            for(int i = 0; i < 4; i++) Time.update();
            return new Object[]{};
        }),
        entry("node", () -> {
            put(Blocks.battery, 12, 12, Team.sharded, 0);
            put(Blocks.battery, 12, 16, Team.sharded, 0);
            Building node = put(Blocks.powerNode, 14, 14, Team.sharded, 0);
            node.placed();
            Object[] linked = {node.power.links.size};
            node.placed();
            return new Object[]{linked[0], node.power.links.size};
        }),
        entry("objective", () -> {
            FlagObjective waits = new FlagObjective("nothing", "waits"), met = new FlagObjective("told", "met");
            state.rules.objectives.add(waits, met);
            state.rules.objectiveFlags.add("told");
            state.rules.objectives.update();
            return new Object[]{waits.isCompleted(), met.isCompleted()};
        }));
    }

    // Logic

    static Seq<ObjectMap.Entry<String, String[]>> programs(){
        Seq<ObjectMap.Entry<String, String[]>> out = new Seq<>();
        String[][] all = {
            {"map area", "setrule mapArea 0 5 6 20 21", "setrule mapArea 0 5 6 20 21", "setrule mapArea 0 -3 -4 9 90", "setrule mapArea 0 0 0 40 40", "setrule mapArea 0 0 0 40 40"},
            {"flags", "setflag \"a\" true", "setflag \"a\" true", "setflag \"b\" false", "setflag \"a\" false", "setflag 3 true"},
            {"explosion", "explosion @crux 10 11 5 20 true true false true", "explosion @crux 10 11 500 20.5 false true true false", "explosion @derelict 1 1 5 -4 false true true false"},
            {"sync", "set v 4.5", "sync v", "sync v", "set v \"text\"", "set w @copper", "sync w", "set n null", "sync n", "sync @pi"},
            {"client data", "clientdata \"channel\" 5.25 true", "clientdata \"channel\" 5.25 false", "clientdata \"other\" @lead 1", "clientdata \"other\" null 0", "clientdata 4 5 true"},
            {"weather", "weatherset @rain true", "weatherset @rain true", "weathersense r @rain", "weatherset @rain false", "weatherset @copper true"},
            {"spawn", "spawn @dagger 10 10 90 @sharded made false", "spawn @flare 12 10 0 @crux other true", "spawn @copper 12 10 0 @crux third true"},
            {"status", "spawnedBefore", "status false burning u 12", "status false wet u 5", "status true burning u 0"},
            {"wave", "spawnwave 8 8 false", "spawnwave 0 0 true"},
            {"drop", "spawnedBefore", "ubind @mono", "ucontrol itemDrop @air 0 0 0 0"},
            {"block", "setblock block @router 5 5 @sharded 0", "setblock block @router 5 5 @sharded 0", "setblock block @conveyor 5 5 @crux 7", "setblock floor @grass 5 5 @sharded 0", "setblock floor @grass 5 5 @sharded 0", "setblock ore @ore-copper 5 5 @sharded 0", "setblock block @air 5 5 @derelict 0", "setblock block @router 99 5 @sharded 0"},
            {"ban", "setrule ban @router", "setrule ban @router", "setrule ban @dagger", "setrule unban @router", "setrule unban @router", "setrule unban @dagger"},
        };
        for(String[] one : all){
            ObjectMap.Entry<String, String[]> entry = new ObjectMap.Entry<>();
            entry.key = one[0];
            entry.value = java.util.Arrays.copyOfRange(one, 1, one.length);
            out.add(entry);
        }
        return out;
    }

    static LExecutor executor(String[] lines, Unit unit){
        LExecutor exec = new LExecutor();
        exec.privileged = true;
        exec.team = Team.sharded;
        LogicBlock.LogicBuild build = (LogicBlock.LogicBuild)put(Blocks.worldProcessor, 3, 3, Team.sharded, 0);
        exec.build = build;
        exec.load(LAssembler.assemble(String.join("\n", lines).replace("spawnedBefore\n", "") + "\nend\nset u 0\n", true));
        exec.optionalVar("u").setobj(unit);
        return exec;
    }

    static String program(String name, String[] lines, String role) throws Exception{
        game(role);
        // sync's milliseconds are the machine's in Java: each sync here comes after a long pause, or right away
        Unit unit = null;
        if(lines[0].equals("spawnedBefore")){
            unit = unit(UnitTypes.mono, Team.sharded, 100f, 100f);
            unit.addItem(Items.copper, 5);
            unit.apply(StatusEffects.burning, 50f);
            state.teams.updateTeamStats();
        }
        state.rules.spawns = Seq.with(new SpawnGroup(UnitTypes.dagger){{ end = 10; unitAmount = 2; max = 5; }});
        LExecutor exec = executor(lines, unit);
        StringJoiner steps = new StringJoiner(",\n ", "[", "]");
        int count = 0;
        for(String line : lines) count += line.equals("spawnedBefore") ? 0 : 1;
        for(int i = 0; i < count; i++){
            Told told = (Told)net;
            told.sent = new StringJoiner(",\n  ", "[", "]");
            exec.runOnce();
            steps.add("{\"sent\":" + told.sent + ",\"after\":" + after(unit) + "}");
        }
        return "{\"name\":" + quote(name) + ",\"role\":" + quote(role) + ",\"lines\":" + new Seq<>(lines).map(VectorsWorldCalls::quote) + ",\n \"steps\":" + steps + "}";
    }

    static String after(Unit unit){
        Rules r = state.rules;
        StringJoiner out = new StringJoiner(",", "[", "]");
        out.add("" + r.limitMapArea).add("" + r.limitX).add("" + r.limitY).add("" + r.limitWidth).add("" + r.limitHeight);
        out.add("" + r.objectiveFlags.contains("a")).add("" + r.bannedBlocks.contains(Blocks.router)).add("" + r.bannedUnits.contains(UnitTypes.dagger));
        out.add("" + Groups.unit.size()).add("" + Groups.weather.size()).add("" + state.wave);
        Tile tile = world.tile(5, 5);
        out.add(quote(tile.block() + " " + tile.floor() + " " + tile.overlay() + " " + tile.team().id + " " + (tile.build == null ? 0 : tile.build.rotation)));
        if(unit != null) out.add("" + unit.stack.amount).add("" + unit.getDuration(StatusEffects.burning)).add("" + unit.getDuration(StatusEffects.wet));
        return out.toString();
    }

    // What a client's screen is asked: its darkness after the map's area changed, its build menu after a ban.

    static int darkened, rebuilt;

    public static class Dark extends Renderer{
        @Override public void updateAllDarkness(){ darkened++; }
    }

    public static class Menu extends PlacementFragment{
        @Override public void rebuild(){ rebuilt++; }
    }

    static String screen() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(boolean server : new boolean[]{true, false}){
            for(var entry : programs()){
                if(!entry.key.equals("map area") && !entry.key.equals("ban")) continue;
                game("alone");
                LExecutor exec = executor(entry.value, null);
                Vars.renderer = blank(Dark.class);
                Vars.ui = blank(UI.class);
                Vars.ui.hudfrag = blank(HudFragment.class);
                Vars.ui.hudfrag.blockfrag = blank(Menu.class);
                darkened = rebuilt = 0;
                headless = server;
                StringJoiner steps = new StringJoiner(",", "[", "]");
                for(int i = 0; i < entry.value.length; i++){
                    exec.runOnce();
                    steps.add("[" + darkened + "," + rebuilt + "]");
                }
                headless = true;
                Vars.renderer = null;
                Vars.ui = null;
                out.add("{\"name\":" + quote(entry.key) + ",\"headless\":" + server + ",\"steps\":" + steps + "}");
            }
        }
        return out.toString();
    }

    static String command() throws Exception{
        StringJoiner out = new StringJoiner(",", "[", "]");
        game("alone");
        CommandModeObjective objective = new CommandModeObjective();
        out.add("" + objective.update());
        headless = false;
        Vars.control = blank(Control.class);
        Vars.control.input = blank(DesktopInput.class);
        Field selected = InputHandler.class.getField("selectedUnits");
        selected.setAccessible(true);
        selected.set(Vars.control.input, new Seq<Unit>());
        out.add("" + objective.update());
        Unit idle = UnitTypes.dagger.create(Team.sharded), wave = UnitTypes.dagger.create(Team.sharded), told = UnitTypes.dagger.create(Team.sharded);
        idle.controller(new CommandAI());
        wave.controller(new GroundAI());
        CommandAI ai = new CommandAI();
        told.controller(ai);
        Vars.control.input.selectedUnits.add(wave, idle, told);
        out.add("" + objective.update());
        ai.commandPosition(new arc.math.geom.Vec2(50f, 60f));
        out.add("" + objective.update());
        headless = true;
        Vars.control = null;
        return out.toString();
    }

    // Pictures

    static StringJoiner asked;

    static class Display extends LogicDisplay{
        Display(){ super("calls-display"); }

        class DisplayBuild extends LogicDisplayBuild{
            boolean here;
            TextureRegion shown;
            @Override public boolean isAdded(){ return here; }
            @Override public void ensureBuffer(){ asked.add(quote("ensureBuffer")); }
            @Override public void processCommands(){ asked.add(quote("processCommands")); }
            @Override public void getBufferRegion(TextureRegion out){ asked.add(quote("getBufferRegion")); out.set(shown); }
        }
    }

    static class Canvas extends CanvasBlock{
        Canvas(){ super("calls-canvas"); }

        class PictureBuild extends CanvasBuild{
            boolean here;
            Texture made;
            @Override public boolean isAdded(){ return here; }
            @Override public void updateTexture(){ asked.add(quote("updateTexture")); if(made != null) texture = made; }
        }
    }

    public static class Paper extends Texture{
        boolean gone;
        Paper(){ super((TextureData)null); }
        @Override public boolean isDisposed(){ return gone; }
    }

    static Paper paper(int size) throws Exception{
        Paper paper = blank(Paper.class);
        paper.width = paper.height = size;
        return paper;
    }

    static String pictures() throws Exception{
        game("alone");
        headless = false;
        TextureAtlas atlas = Core.atlas;
        Core.atlas = new TextureAtlas();
        Core.atlas.addRegion("error", new TextureRegion(paper(16), 0, 0, 16, 16));
        Method lookup = MapObjectives.class.getDeclaredMethod("lookupRegion", Object.class, TextureRegion.class);
        lookup.setAccessible(true);
        Method prepare = MapObjectives.class.getDeclaredMethod("prepareTexture", ObjectiveMarker.class, Object.class);
        prepare.setAccessible(true);
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Display display = new Display();
        Canvas canvas = new Canvas();
        for(String kind : new String[]{"display", "part", "canvas", "building"}){
            for(boolean here : new boolean[]{true, false}){
                for(String has : new String[]{"nothing", "a picture", "a disposed one"}){
                    asked = new StringJoiner(",", "[", "]");
                    Paper paper = paper(32);
                    paper.gone = has.equals("a disposed one");
                    Building build;
                    if(kind.equals("canvas")){
                        Canvas.PictureBuild made = canvas.new PictureBuild();
                        made.here = here;
                        made.made = has.equals("nothing") ? null : paper;
                        if(!has.equals("nothing")) made.texture = paper;
                        build = made;
                    }else if(kind.equals("building")){
                        build = Blocks.router.newBuilding();
                    }else{
                        Display.DisplayBuild made = display.new DisplayBuild(), root = kind.equals("part") ? display.new DisplayBuild() : made;
                        made.here = here;
                        root.shown = new TextureRegion(paper, 4, 6, 8, 10);
                        made.rootDisplay = root;
                        root.buffer = has.equals("nothing") ? null : blank(FrameBuffer.class);
                        build = made;
                    }
                    TextureRegion region = new TextureRegion(paper(7), 1, 1, 1, 1);
                    lookup.invoke(null, build, region);
                    asked.add("[" + region.texture.width + "," + region.getX() + "," + region.getY() + "," + region.width + "," + region.height + "]");
                    TextureMarker marker = new TextureMarker(){
                        @Override public void setTexture(Object texture){ asked.add(quote("set " + texture)); }
                    };
                    prepare.invoke(null, marker, build);
                    out.add("{\"kind\":" + quote(kind) + ",\"here\":" + here + ",\"has\":" + quote(has) + ",\"asked\":" + asked + "}");
                }
            }
        }
        headless = true;
        Core.atlas = atlas;
        return out.toString();
    }
}

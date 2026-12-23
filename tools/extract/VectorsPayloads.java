// Rodustry: original file (GPL-3.0).
// Test vectors for the payloads lane: what upstream's payload, unit and campaign blocks do in a small headless world,
// written to RODUSTRY_OUT/vectors/payloadblocks.json, unitblocks.json and campaignblocks.json. tests/worldreplay.luau
// replays each scenario in the port and holds it to these numbers bit for bit.
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsPayloads.java
//
// A scenario is a list of ops, run here as they are listed (Scenario's methods) and again by the replay. "step" runs n
// ticks of a fixed delta and samples every so many: each sample is every building in Groups.build's order as
// [x, y, block, bytes, watched], where bytes are what writeAll writes (so a carried payload's whole state is in them) and
// watched are the values of the fields the scenario names for that block, which a save doesn't hold. A float is its bits
// as an unsigned int, a Building its [tile x, tile y], a Payload its content's name, content its name, an enum its
// name, a Unit its id. A scenario that watches units also samples each unit in Groups.unit's order as [id, type, x, y,
// rotation, health, team]. "id" is the entity id a scenario starts from, the same in the replay.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.logic.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.environment.*;
import mindustry.world.blocks.payloads.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

import static mindustry.Vars.*;

public class VectorsPayloads{
    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        launch();
        java.nio.file.Files.write(dir.resolve("payloadblocks.json"), payloadBlocks().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("unitblocks.json"), unitBlocks().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("campaignblocks.json"), campaignBlocks().getBytes(StandardCharsets.UTF_8));
    }

    /** Starts Mindustry headless, as ParityRun does, then stops its loop so this thread steps it. */
    static void launch() throws Throwable{
        boolean[] begins = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-vectors").toFile()));
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                headless = true;
                net = new Net(null);
                tree = new FileTree();
                Vars.init();
                world = new World();
                content.createBaseContent();
                add(logic = new Logic());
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

    static String quote(String s){
        return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"") + "\"";
    }

    static String bits(float f){
        return Long.toString(Float.floatToIntBits(f) & 0xffffffffL);
    }

    static Block block(String name){
        Block found = content.block(name);
        if(found == null || !found.name.equals(name)) throw new IllegalArgumentException("no block " + name);
        return found;
    }

    static UnlockableContent named(ContentType type, String name){
        UnlockableContent found = content.getByName(type, name);
        if(found == null) throw new IllegalArgumentException("no " + type + " " + name);
        return found;
    }

    static class Scenario{
        final StringBuilder json = new StringBuilder();
        final Map<String, String[]> watch = new LinkedHashMap<>();
        boolean first = true;
        int tick = 0;
        boolean units = false;
        static int count = 0;

        Scenario(String name, int w, int h){
            logic.reset();
            Groups.clear();
            Time.setInternalTime(0);
            Time.time = 0f;
            Time.delta = 1f;
            Mathf.rand.setSeed(20261223L);
            int id = ++count * 1000000;
            EntityGroup.checkNextId(id - 1);
            Tiles tiles = world.resize(w, h);
            world.beginMapLoad();
            tiles.fill();
            for(Tile tile : tiles) tile.setFloor(block("stone").asFloor());
            world.endMapLoad();
            state.set(GameState.State.playing);
            json.append("{\"name\": ").append(quote(name)).append(", \"w\": ").append(w).append(", \"h\": ").append(h)
                .append(", \"id\": ").append(id)
                .append(", \"ops\": [\n");
        }

        /** The fields of a block's buildings that each sample holds beside their save bytes. */
        Scenario watch(String block, String... fields){
            watch.put(block, fields);
            StringJoiner names = new StringJoiner(", ", "[", "]");
            for(String f : fields) names.add(quote(f));
            op("watch", "\"block\": " + quote(block) + ", \"fields\": " + names);
            return this;
        }

        Scenario watchUnits(){
            units = true;
            op("watchUnits", "");
            return this;
        }

        void op(String name, String args){
            if(!first) json.append(",\n");
            first = false;
            json.append("{\"op\": ").append(quote(name)).append(args.isEmpty() ? "" : ", " + args).append("}");
        }

        static String at(int x, int y){
            return "\"x\": " + x + ", \"y\": " + y;
        }

        static Building build(int x, int y){
            Building b = world.build(x, y);
            if(b == null) throw new IllegalArgumentException("no building at " + x + ", " + y);
            return b;
        }

        /** A rule, by its field's name. */
        void rule(String name, Object value) throws Exception{
            Rules.class.getField(name).set(state.rules, value);
            op("rule", "\"name\": " + quote(name) + ", \"value\": " + (value instanceof Float f ? "{\"f\": " + bits(f) + "}" : value));
        }

        /** Everything consumed is free for this team, so its blocks run at full efficiency. */
        void cheat(Team team){
            state.rules.teams.get(team).cheat = true;
            op("cheat", "\"team\": " + team.id);
        }

        void place(String name, int x, int y, int rotation, Team team){
            world.tile(x, y).setBlock(block(name), team, rotation);
            op("place", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"rot\": " + rotation + ", \"team\": " + team.id);
        }

        void place(String name, int x, int y, int rotation){
            place(name, x, y, rotation, Team.sharded);
        }

        void remove(int x, int y){
            world.tile(x, y).remove();
            op("remove", at(x, y));
        }

        void config(int x, int y, Object value){
            build(x, y).configured(null, value);
            String text;
            if(value == null) text = "null";
            else if(value instanceof Block b) text = "{\"block\": " + quote(b.name) + "}";
            else if(value instanceof UnitType u) text = "{\"unit\": " + quote(u.name) + "}";
            else if(value instanceof Item i) text = "{\"item\": " + quote(i.name) + "}";
            else if(value instanceof Point2 p) text = "{\"point\": [" + p.x + ", " + p.y + "]}";
            else if(value instanceof Integer i) text = "{\"int\": " + i + "}";
            else if(value instanceof UnitCommand c) text = "{\"command\": " + quote(c.name) + "}";
            else throw new IllegalArgumentException("config " + value);
            op("config", at(x, y) + ", \"value\": " + text);
        }

        void enabled(int x, int y, boolean on){
            build(x, y).enabled = on;
            op("enabled", at(x, y) + ", \"value\": " + on);
        }

        /** What a logic processor's control instruction does. */
        void control(int x, int y, LAccess type, double p1){
            build(x, y).control(type, p1, 0, 0, 0);
            op("control", at(x, y) + ", \"type\": " + quote(type.name()) + ", \"p1\": " + p1);
        }

        void items(int x, int y, String item, int amount){
            build(x, y).items.add((Item)named(ContentType.item, item), amount);
            op("items", at(x, y) + ", \"item\": " + quote(item) + ", \"amount\": " + amount);
        }

        void liquid(int x, int y, String liquid, float amount){
            build(x, y).liquids.add((Liquid)named(ContentType.liquid, liquid), amount);
            op("liquid", at(x, y) + ", \"liquid\": " + quote(liquid) + ", \"amount\": " + bits(amount));
        }

        /** Whether a building takes an item, a liquid or a payload from itself, which neither side changes. */
        void accepts(int x, int y, String kind, String name){
            Building b = build(x, y);
            boolean result = switch(kind){
                case "item" -> b.acceptItem(b, (Item)named(ContentType.item, name));
                case "liquid" -> b.acceptLiquid(b, (Liquid)named(ContentType.liquid, name));
                default -> b.acceptPayload(b, new BuildPayload(block(name), b.team));
            };
            op("accepts", at(x, y) + ", \"kind\": " + quote(kind) + ", \"name\": " + quote(name) + ", \"out\": " + result);
        }

        /** Hands a building a new block as a payload, from another building (or itself), if it accepts it. */
        void payload(int x, int y, int sx, int sy, String name, Object... fill){
            Building to = build(x, y), from = build(sx, sy);
            BuildPayload pay = new BuildPayload(block(name), to.team);
            StringJoiner filled = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < fill.length; i += 2){
                if(fill[i].equals("power")){
                    pay.build.power.status = (Float)fill[i + 1];
                    filled.add("{\"power\": " + bits((Float)fill[i + 1]) + "}");
                }else if(fill[i + 1] instanceof Float amount){
                    pay.build.liquids.add((Liquid)named(ContentType.liquid, (String)fill[i]), amount);
                    filled.add("{\"liquid\": " + quote((String)fill[i]) + ", \"amount\": " + bits(amount) + "}");
                }else{
                    pay.build.items.add((Item)named(ContentType.item, (String)fill[i]), (Integer)fill[i + 1]);
                    filled.add("{\"item\": " + quote((String)fill[i]) + ", \"amount\": " + fill[i + 1] + "}");
                }
            }
            boolean accepted = to.acceptPayload(from, pay);
            if(accepted) to.handlePayload(from, pay);
            op("payload", at(x, y) + ", \"sx\": " + sx + ", \"sy\": " + sy + ", \"block\": " + quote(name)
                + ", \"fill\": " + filled + ", \"out\": " + accepted);
        }

        /** Adds a unit to the world. */
        void unit(String name, float x, float y, float rotation, float health, Team team){
            Unit u = ((UnitType)named(ContentType.unit, name)).create(team);
            u.set(x, y);
            u.rotation = rotation;
            u.health = health;
            u.add();
            op("unit", "\"type\": " + quote(name) + ", \"x\": " + bits(x) + ", \"y\": " + bits(y) + ", \"rot\": " + bits(rotation)
                + ", \"health\": " + bits(health) + ", \"team\": " + team.id);
        }

        /** Removes every unit. */
        void removeUnits(){
            while(Groups.unit.size() > 0) Groups.unit.index(0).remove();
            op("removeUnits", "");
        }

        /** Hands a building a new unit as a payload, from another building (or itself), if it accepts it. */
        void unitPayload(int x, int y, int sx, int sy, String name){
            Building to = build(x, y), from = build(sx, sy);
            UnitPayload pay = new UnitPayload(((UnitType)named(ContentType.unit, name)).create(to.team));
            boolean accepted = to.acceptPayload(from, pay);
            if(accepted) to.handlePayload(from, pay);
            op("unitPayload", at(x, y) + ", \"sx\": " + sx + ", \"sy\": " + sy + ", \"type\": " + quote(name) + ", \"out\": " + accepted);
        }

        /** Where a player tells a building's units to go. */
        void command(int x, int y, float tx, float ty){
            build(x, y).onCommand(new Vec2(tx, ty));
            op("command", at(x, y) + ", \"tx\": " + bits(tx) + ", \"ty\": " + bits(ty));
        }

        /** What a logic processor reads off a building. */
        void sense(int x, int y, LAccess type){
            op("sense", at(x, y) + ", \"type\": " + quote(type.name()) + ", \"out\": " + quote(Long.toHexString(Double.doubleToLongBits(build(x, y).sense(type)))));
        }

        /** Makes this a sector of Serpulo's campaign that exports to another, and imports one item at a rate a second. */
        void campaign(int sector, int destination, String item, float rate){
            Sector current = Planets.serpulo.sectors.get(sector);
            current.info = new SectorInfo();
            current.info.destination = Planets.serpulo.sectors.get(destination);
            current.info.destination.info = new SectorInfo();
            current.info.importRateCache = new float[content.items().size];
            current.info.importRateCache[named(ContentType.item, item).id] = rate;
            state.rules.sector = current;
            op("campaign", "\"sector\": " + sector + ", \"destination\": " + destination + ", \"item\": " + quote(item) + ", \"rate\": " + bits(rate));
        }

        /** The campaign's counts that the pads change: an item's cooldown timer, and what was exported and imported. */
        void sectorInfo(String item) throws Exception{
            SectorInfo info = state.rules.sector.info;
            Item of = (Item)named(ContentType.item, item);
            op("sectorInfo", "\"item\": " + quote(item) + ", \"timer\": " + bits(info.importCooldownTimers.get(of, -1f))
                + ", \"exported\": " + counter(info.export, of) + ", \"imported\": " + counter(info.imports, of));
        }

        static String counter(ObjectMap<Item, SectorInfo.ExportStat> stats, Item item) throws Exception{
            SectorInfo.ExportStat stat = stats.get(item);
            return stat == null ? "null" : bits((Float)field(stat, "counter"));
        }

        /** Logic.updateEntities: the order the game updates its groups in, which isn't Groups.update()'s. */
        static void updateEntities(){
            Groups.updatePooling();
            Groups.bullet.updatePhysics();
            Groups.unit.updatePhysics();
            Groups.player.update();
            Groups.effect.update();
            Groups.all.update();
            Groups.unit.update();
            Groups.powerGraph.update();
            Groups.build.update();
            Groups.bullet.update();
            Groups.bullet.collide();
        }

        /** Runs n ticks of the given delta, sampling every so many (and at the last). */
        void step(int n, int every, float delta) throws Exception{
            Time.setDeltaProvider(() -> delta);
            StringJoiner samples = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 1; i <= n; i++){
                tick++;
                state.tick += delta;
                state.updateId++;
                state.teams.updateTeamStats();
                Time.update();
                updateEntities();
                if(i % every == 0 || i == n) samples.add("{\"tick\": " + tick + ", \"builds\": " + sample() + (units ? ", \"units\": " + unitSample() : "") + "}");
            }
            op("step", "\"n\": " + n + ", \"every\": " + every + ", \"delta\": " + bits(delta) + ", \"samples\": " + samples);
        }

        String sample() throws Exception{
            StringJoiner builds = new StringJoiner(", ", "[", "]");
            for(Building b : Groups.build){
                StringJoiner watched = new StringJoiner(", ", "[", "]");
                for(String f : watch.getOrDefault(b.block.name, new String[0])) watched.add(value(field(b, f)));
                builds.add("[" + b.tile.x + ", " + b.tile.y + ", " + quote(b.block.name) + ", " + quote(bytes(b)) + ", " + watched + "]");
            }
            return builds.toString();
        }

        static String unitSample(){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(Unit u : Groups.unit){
                out.add("[" + u.id + ", " + quote(u.type.name) + ", " + bits(u.x) + ", " + bits(u.y) + ", " + bits(u.rotation) + ", "
                    + bits(u.health) + ", " + u.team.id + "]");
            }
            return out.toString();
        }

        static String bytes(Building b){
            ByteArrayOutputStream stream = new ByteArrayOutputStream();
            b.writeAll(new Writes(new DataOutputStream(stream)));
            StringBuilder hex = new StringBuilder();
            for(byte v : stream.toByteArray()) hex.append(Character.forDigit((v >> 4) & 15, 16)).append(Character.forDigit(v & 15, 16));
            return hex.toString();
        }

        static Object field(Object of, String name) throws Exception{
            for(Class<?> c = of.getClass(); c != null; c = c.getSuperclass()){
                try{
                    Field f = c.getDeclaredField(name);
                    f.setAccessible(true);
                    return f.get(of);
                }catch(NoSuchFieldException ignored){
                }
            }
            throw new NoSuchFieldException(of.getClass() + "." + name);
        }

        static String value(Object v){
            if(v == null) return "null";
            if(v instanceof Float f) return bits(f);
            if(v instanceof Boolean || v instanceof Integer) return v.toString();
            if(v instanceof Building b) return "[" + b.tile.x + ", " + b.tile.y + "]";
            if(v instanceof Payload p) return quote(p.content().name);
            if(v instanceof UnlockableContent c) return quote(c.name);
            if(v instanceof Enum<?> e) return quote(e.name());
            if(v instanceof Vec2 vec) return "[" + bits(vec.x) + ", " + bits(vec.y) + "]";
            if(v instanceof float[] a){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(float x : a) out.add(bits(x));
                return out.toString();
            }
            if(v instanceof Unit u) return Integer.toString(u.id);
            if(v instanceof Seq<?> q){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(Object x : q) out.add(value(x));
                return out.toString();
            }
            if(v instanceof arc.struct.Queue<?> q){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(Object x : q) out.add(value(x));
                return out.toString();
            }
            throw new IllegalArgumentException("can't write a " + v.getClass());
        }

        /** Each building's bytes read into a new building of its block and written again. */
        void reread(){
            StringJoiner builds = new StringJoiner(", ", "[", "]");
            for(Building b : Groups.build){
                ByteArrayOutputStream stream = new ByteArrayOutputStream();
                b.writeAll(new Writes(new DataOutputStream(stream)));
                Building other = b.block.newBuilding().create(b.block, b.team);
                other.tile = b.tile;
                other.readAll(new Reads(new DataInputStream(new ByteArrayInputStream(stream.toByteArray()))), b.version());
                builds.add(quote(bytes(other)));
            }
            op("reread", "\"out\": " + builds);
        }

        /** The scenario's JSON, with where its random numbers ended. */
        String end(){
            return json + "\n], \"rand\": [\"" + Long.toHexString(Mathf.rand.getState(0)) + "\", \""
                + Long.toHexString(Mathf.rand.getState(1)) + "\"]}";
        }
    }

    static final String[] conveyorFields = {"rotation", "step", "stepAccepted", "animation", "curInterp", "lastInterp", "blocked", "next", "item"};
    static final String[] routerFields = {"rotation", "step", "stepAccepted", "animation", "curInterp", "lastInterp", "blocked", "next", "item",
        "matches", "smoothRot", "controlTime"};
    static final String[] payloadFields = {"rotation", "efficiency", "payload"};
    static final String[] driverFields = {"rotation", "efficiency", "payload", "targetSize", "curSize", "payLength", "effectDelayTimer", "lastOther",
        "waitingShooters", "recPayload"};
    static final String[] deconstructorFields = {"rotation", "efficiency", "payload", "deconstructing", "accum", "time", "speedScl", "overlayTime"};
    static final String[] producerFields = {"rotation", "efficiency", "payload", "time", "heat"};
    static final String[] loaderFields = {"rotation", "efficiency", "payload", "exporting"};
    static final String[] unloaderFields = {"rotation", "efficiency", "payload", "exporting", "lastOutputPower"};

    static String payloadBlocks() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        Scenario s;

        // A source feeding a belt that turns a corner into a void.
        s = new Scenario("belt to void", 30, 20);
        s.watch("payload-conveyor", conveyorFields).watch("payload-source", "rotation", "scl", "payload").watch("payload-void", payloadFields);
        s.place("payload-source", 4, 5, 0);
        s.place("payload-conveyor", 8, 5, 0);
        s.place("payload-conveyor", 11, 5, 1);
        s.place("payload-conveyor", 11, 8, 0);
        s.place("payload-void", 15, 8, 0);
        s.config(4, 5, block("repair-point"));
        s.step(400, 9, 1f);
        s.config(4, 5, block("payload-conveyor"));
        s.accepts(11, 8, "payload", "payload-conveyor");
        s.accepts(11, 8, "payload", "payload-source");
        s.step(150, 10, 0.5f);
        s.config(4, 5, null);
        s.step(200, 25, 2.75f);
        s.reread();
        out.add(s.end());

        // Belts that end at nothing, at a wall and at a bigger and a misaligned block, one of them disabled for a while.
        s = new Scenario("belt ends", 40, 40);
        s.watch("payload-conveyor", conveyorFields).watch("reinforced-payload-conveyor", conveyorFields).watch("payload-void", payloadFields);
        s.place("payload-conveyor", 5, 5, 0);
        s.place("payload-conveyor", 5, 10, 0);
        s.place("repair-point", 7, 10, 0);
        s.place("reinforced-payload-conveyor", 5, 20, 1);
        s.place("payload-void", 6, 24, 0);
        s.place("reinforced-payload-conveyor", 20, 20, 2);
        s.place("payload-void", 16, 22, 0);
        s.place("payload-conveyor", 30, 5, 0);
        s.place("payload-conveyor", 33, 5, 2);
        s.payload(5, 5, 5, 5, "repair-point");
        s.payload(5, 10, 5, 10, "repair-point");
        s.payload(5, 20, 5, 20, "payload-router");
        s.payload(20, 20, 20, 20, "payload-router");
        s.payload(30, 5, 33, 5, "repair-point");
        s.step(100, 7, 1f);
        s.enabled(5, 20, false);
        s.payload(5, 20, 5, 20, "repair-point");
        s.step(50, 10, 1f);
        s.enabled(5, 20, true);
        s.remove(7, 10);
        s.remove(33, 5);
        s.step(200, 13, 1f);
        s.reread();
        out.add(s.end());

        // Routers: unsorted, sorted, inverted by content, and turned by logic.
        s = new Scenario("routers", 40, 40);
        s.watch("payload-conveyor", conveyorFields).watch("payload-router", routerFields).watch("reinforced-payload-router", routerFields)
            .watch("payload-source", "rotation", "scl", "payload").watch("payload-void", payloadFields);
        s.place("payload-source", 6, 12, 0);
        s.place("payload-router", 10, 12, 0);
        s.place("payload-conveyor", 13, 12, 0);
        s.place("payload-conveyor", 10, 15, 1);
        s.place("payload-conveyor", 10, 9, 3);
        s.place("payload-void", 17, 12, 0);
        s.place("payload-void", 10, 19, 0);
        s.place("reinforced-payload-router", 10, 6, 0);
        s.place("payload-void", 14, 6, 0);
        s.config(6, 12, block("repair-point"));
        s.step(500, 11, 1f);
        s.config(10, 12, block("repair-point"));
        s.step(300, 17, 1f);
        s.config(10, 12, block("payload-conveyor"));
        s.step(500, 17, 1f);
        s.control(10, 12, LAccess.config, 3);
        s.step(120, 10, 1f);
        s.control(10, 12, LAccess.config, -2);
        s.step(400, 20, 1.25f);
        s.config(10, 12, null);
        s.step(100, 20, 1f);
        s.reread();
        out.add(s.end());

        // A constructor building onto a belt, fed by hand, then blocked, then given another recipe.
        s = new Scenario("constructor", 40, 20);
        s.cheat(Team.sharded);
        s.watch("payload-conveyor", conveyorFields).watch("large-constructor", producerFields);
        s.place("large-constructor", 6, 6, 0);
        s.place("payload-conveyor", 10, 6, 0);
        s.accepts(6, 6, "item", "graphite");
        s.step(5, 1, 1f);
        s.config(6, 6, block("payload-conveyor"));
        s.accepts(6, 6, "item", "graphite");
        s.accepts(6, 6, "item", "lead");
        s.accepts(6, 6, "payload", "repair-point");
        s.items(6, 6, "graphite", 20);
        s.accepts(6, 6, "item", "graphite");
        s.items(6, 6, "copper", 20);
        s.step(250, 10, 1f);
        s.config(6, 6, block("payload-router"));
        s.step(60, 20, 1f);
        s.config(6, 6, block("repair-point"));
        s.step(60, 20, 0.75f);
        s.config(6, 6, null);
        s.step(20, 10, 1f);
        s.reread();
        out.add(s.end());

        // Deconstructors, small and large: items out of a belt's payloads, then full.
        s = new Scenario("deconstructor", 40, 20);
        s.cheat(Team.sharded);
        s.watch("small-deconstructor", deconstructorFields).watch("deconstructor", deconstructorFields).watch("payload-conveyor", conveyorFields);
        s.place("small-deconstructor", 8, 6, 0);
        s.place("payload-conveyor", 5, 6, 0);
        s.place("deconstructor", 20, 8, 0);
        s.payload(5, 6, 5, 6, "payload-conveyor");
        s.payload(20, 8, 20, 8, "payload-mass-driver", "power", 0.5f);
        s.step(300, 9, 1f);
        s.payload(5, 6, 5, 6, "payload-mass-driver");
        s.payload(20, 8, 20, 8, "large-constructor");
        s.payload(20, 8, 20, 8, "launch-pad");
        s.step(300, 20, 1f);
        s.payload(8, 6, 5, 6, "payload-mass-driver");
        s.payload(8, 6, 8, 6, "payload-mass-driver");
        s.payload(8, 6, 5, 6, "payload-router");
        s.step(300, 20, 1.5f);
        s.reread();
        out.add(s.end());

        // Loaders and unloaders over blocks with items, liquids and charge.
        s = new Scenario("loader", 40, 30);
        s.cheat(Team.sharded);
        s.watch("payload-loader", loaderFields).watch("payload-unloader", unloaderFields).watch("payload-conveyor", conveyorFields);
        s.place("payload-loader", 6, 6, 0);
        s.place("payload-conveyor", 9, 6, 0);
        s.place("payload-unloader", 12, 6, 0);
        s.place("payload-conveyor", 15, 6, 0);
        s.items(6, 6, "copper", 35);
        s.items(6, 6, "lead", 9);
        s.liquid(6, 6, "water", 63.5f);
        s.accepts(6, 6, "item", "copper");
        s.accepts(6, 6, "liquid", "water");
        s.accepts(6, 6, "liquid", "oil");
        s.accepts(6, 6, "payload", "repair-point");
        s.accepts(6, 6, "payload", "payload-loader");
        s.accepts(12, 6, "item", "copper");
        s.accepts(12, 6, "liquid", "water");
        s.payload(6, 6, 9, 6, "payload-loader");
        s.payload(12, 6, 9, 6, "payload-loader", "titanium", 41, "cryofluid", 77.25f);
        s.step(120, 5, 1f);
        s.items(6, 6, "graphite", 60);
        s.step(200, 15, 1f);
        s.payload(6, 6, 9, 6, "unit-cargo-unload-point");
        s.step(300, 20, 0.6f);
        s.reread();
        out.add(s.end());

        // Mass drivers: linked by a relative point and by a position, two shooters to one receiver, and an unlinked one.
        s = new Scenario("mass drivers", 60, 40);
        s.cheat(Team.sharded);
        s.watch("payload-mass-driver", driverFields).watch("payload-conveyor", conveyorFields).watch("payload-void", payloadFields);
        s.place("payload-mass-driver", 6, 6, 0);
        s.place("payload-mass-driver", 30, 14, 1);
        s.place("payload-mass-driver", 9, 28, 2);
        s.place("payload-void", 30, 18, 0);
        s.config(6, 6, new Point2(24, 8));
        s.config(9, 28, Point2.pack(30, 14));
        s.accepts(6, 6, "payload", "repair-point");
        s.accepts(6, 6, "payload", "payload-conveyor");
        s.payload(6, 6, 6, 6, "repair-point");
        s.payload(9, 28, 9, 28, "unit-cargo-unload-point");
        s.step(260, 6, 1f);
        s.payload(6, 6, 30, 14, "unit-cargo-unload-point");
        s.step(400, 15, 1f);
        s.payload(9, 28, 30, 14, "repair-point");
        s.step(60, 15, 1f);
        s.remove(30, 14);
        s.step(200, 25, 1.4f);
        s.config(6, 6, -1);
        s.step(30, 10, 1f);
        s.reread();
        out.add(s.end());

        return out.toString();
    }

    static final String[] factoryFields = {"rotation", "efficiency", "payload", "progress", "currentPlan", "time", "speedScl", "commandPos"};
    static final String[] reconstructorFields = {"rotation", "efficiency", "payload", "progress", "constructing", "time", "speedScl", "commandPos"};
    static final String[] repairFields = {"efficiency", "target", "offset", "strength", "rotation"};
    static final String[] towerFields = {"efficiency", "refresh", "warmup", "totalProgress", "targets"};
    static final String[] cargoFields = {"efficiency", "buildProgress", "totalProgress", "warmup", "readyness", "unit"};
    static final String[] pointFields = {"item", "staleTimer", "stale"};
    static final String[] assemblerFields = {"efficiency", "payload", "units", "modules", "progress", "warmup", "droneWarmup", "powerWarmup",
        "sameTypeWarmup", "invalidWarmup", "currentTier", "lastTier", "wasOccupied", "droneProgress", "totalDroneProgress"};
    static final String[] moduleFields = {"efficiency", "payload", "link", "lastChange"};

    static String unitBlocks() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        Scenario s;

        // Factories: a plan changed halfway, a unit walking out, one onto a belt, and one that nothing powers.
        s = new Scenario("factories", 50, 40);
        s.cheat(Team.sharded);
        s.rule("unitCap", 20);
        s.rule("unitBuildSpeedMultiplier", 6f);
        s.watchUnits().watch("ground-factory", factoryFields).watch("air-factory", factoryFields).watch("payload-conveyor", conveyorFields);
        s.place("ground-factory", 8, 8, 0);
        s.place("air-factory", 8, 20, 1);
        s.place("payload-conveyor", 8, 23, 1);
        s.place("ground-factory", 30, 8, 2, Team.crux);
        s.accepts(8, 8, "item", "silicon");
        s.accepts(8, 8, "item", "titanium");
        s.items(8, 8, "silicon", 20);
        s.accepts(8, 8, "item", "silicon");
        s.step(100, 10, 1f);
        s.sense(8, 8, LAccess.progress);
        s.sense(8, 8, LAccess.itemCapacity);
        s.config(8, 8, 1);
        s.accepts(8, 8, "item", "coal");
        s.step(180, 9, 1f);
        s.config(8, 20, named(ContentType.unit, "mono"));
        s.step(200, 20, 1.5f);
        s.config(8, 20, -1);
        s.step(40, 20, 1f);
        s.reread();
        out.add(s.end());

        // Reconstructors: fed by a factory, given what they take and don't, and told where units go.
        s = new Scenario("reconstructors", 50, 40);
        s.cheat(Team.sharded);
        s.rule("unitCap", 20);
        s.rule("unitBuildSpeedMultiplier", 6f);
        s.watchUnits().watch("air-factory", factoryFields).watch("additive-reconstructor", reconstructorFields)
            .watch("multiplicative-reconstructor", reconstructorFields);
        s.place("air-factory", 8, 8, 0);
        s.place("additive-reconstructor", 11, 8, 0);
        s.place("multiplicative-reconstructor", 20, 20, 1);
        s.accepts(11, 8, "item", "silicon");
        s.accepts(11, 8, "item", "copper");
        s.accepts(11, 8, "payload", "repair-point");
        s.unitPayload(11, 8, 8, 8, "zenith");
        s.unitPayload(20, 20, 20, 20, "horizon");
        s.command(20, 20, 300f, 300f);
        s.config(11, 8, UnitCommand.moveCommand);
        s.command(11, 8, 240f, 80f);
        s.step(260, 10, 1f);
        s.sense(11, 8, LAccess.progress);
        s.sense(20, 20, LAccess.itemCapacity);
        s.step(200, 20, 1f);
        s.enabled(11, 8, false);
        s.step(100, 20, 1f);
        s.reread();
        out.add(s.end());

        // Repair points, a repair turret with coolant and a tower, over damaged units in and out of reach.
        s = new Scenario("repair", 60, 40);
        s.cheat(Team.sharded);
        s.rule("unitCap", 20);
        s.watchUnits().watch("repair-point", repairFields).watch("repair-turret", repairFields).watch("unit-repair-tower", towerFields);
        s.place("repair-point", 8, 8, 0);
        s.place("repair-turret", 20, 20, 0);
        s.place("unit-repair-tower", 40, 20, 0);
        s.liquid(20, 20, "cryofluid", 10f);
        s.unit("dagger", 100f, 70f, 0f, 50f, Team.sharded);
        s.unit("mace", 200f, 200f, 90f, 100f, Team.sharded);
        s.unit("dagger", 340f, 190f, 90f, 30f, Team.sharded);
        s.unit("dagger", 320f, 100f, 90f, 30f, Team.crux);
        s.step(200, 10, 1f);
        s.removeUnits();
        s.unit("fortress", 60f, 90f, 0f, 200f, Team.sharded);
        s.step(100, 10, 1.3f);
        s.reread();
        out.add(s.end());

        // The point cargo is taken to, dumping what it holds, and going stale once full with nowhere to dump.
        s = new Scenario("unload points", 30, 20);
        s.watch("unit-cargo-unload-point", pointFields);
        s.place("unit-cargo-unload-point", 5, 5, 0);
        s.place("container", 7, 5, 0);
        s.place("unit-cargo-unload-point", 15, 5, 0);
        s.config(5, 5, named(ContentType.item, "copper"));
        s.config(15, 5, named(ContentType.item, "lead"));
        s.items(5, 5, "copper", 60);
        s.items(15, 5, "lead", 100);
        s.accepts(15, 5, "item", "lead");
        s.step(400, 25, 1f);
        s.config(15, 5, null);
        s.step(20, 10, 1f);
        s.reread();
        out.add(s.end());

        // The cargo loader's drone, made and flying items to a point; then made again once it is lost.
        s = new Scenario("cargo loader", 40, 30);
        s.cheat(Team.sharded);
        s.rule("unitCap", 20);
        s.watchUnits().watch("unit-cargo-loader", cargoFields).watch("unit-cargo-unload-point", pointFields);
        s.place("unit-cargo-loader", 6, 6, 0);
        s.place("unit-cargo-unload-point", 24, 14, 0);
        s.config(24, 14, named(ContentType.item, "copper"));
        s.accepts(6, 6, "item", "copper");
        s.items(6, 6, "copper", 200);
        s.accepts(6, 6, "item", "copper");
        s.step(1400, 40, 1f);
        s.removeUnits();
        s.step(100, 20, 1f);
        s.reread();
        out.add(s.end());

        // An assembler and its module: drones, what it needs handed in, the unit it makes, and a gap when both go.
        s = new Scenario("assembler", 60, 50);
        s.cheat(Team.sharded);
        s.rule("unitCap", 40);
        s.rule("unitBuildSpeedMultiplier", 10f);
        s.watchUnits().watch("tank-assembler", assemblerFields).watch("basic-assembler-module", moduleFields);
        s.place("tank-assembler", 12, 20, 0);
        s.place("power-source", 9, 20, 0);
        s.accepts(12, 20, "payload", "tungsten-wall-large");
        s.accepts(12, 20, "payload", "carbide-wall-large");
        s.accepts(12, 20, "payload", "repair-point");
        s.step(200, 10, 1f);
        for(int i = 0; i < 10; i++){
            s.payload(12, 20, 12, 20, "tungsten-wall-large");
            s.step(40, 40, 1f);
        }
        for(int i = 0; i < 5; i++){
            s.unitPayload(12, 20, 12, 20, "stell");
            s.step(100, 50, 1f);
        }
        s.sense(12, 20, LAccess.progress);
        s.command(12, 20, 400f, 350f);
        s.step(500, 20, 1f);
        s.place("basic-assembler-module", 21, 11, 1);
        s.step(60, 10, 1f);
        s.accepts(21, 11, "payload", "carbide-wall-large");
        s.payload(21, 11, 21, 11, "carbide-wall-large");
        s.step(60, 10, 1f);
        s.remove(21, 11);
        s.step(40, 10, 1f);
        s.reread();
        out.add(s.end());

        return out.toString();
    }

    static final String[] launchFields = {"efficiency", "launchCounter"};
    static final String[] landingFields = {"efficiency", "config", "priority", "cooldown", "landParticleTimer", "arrivingTimer", "arriving", "liquidRemoved"};
    static final String[] acceleratorFields = {"efficiency", "heat", "statusLerp", "progress", "time", "launchHeat", "launching", "launchTime"};

    static String campaignBlocks() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        Scenario s;

        // Outside the campaign: a launch pad's pod carries its items nowhere, and a landing pad makes its own.
        s = new Scenario("custom game", 50, 40);
        s.cheat(Team.sharded);
        s.watch("launch-pad", launchFields).watch("advanced-launch-pad", launchFields).watch("landing-pad", landingFields)
            .watch("interplanetary-accelerator", acceleratorFields);
        s.place("launch-pad", 6, 6, 0);
        s.place("advanced-launch-pad", 14, 6, 0);
        s.cheat(Team.crux);
        s.place("landing-pad", 24, 6, 0);
        s.place("landing-pad", 34, 6, 0, Team.crux);
        s.place("container", 37, 6, 0, Team.crux);
        s.place("interplanetary-accelerator", 12, 24, 0);
        s.items(6, 6, "copper", 60);
        s.items(6, 6, "lead", 40);
        s.items(14, 6, "copper", 50);
        s.accepts(6, 6, "item", "lead");
        s.accepts(14, 6, "item", "copper");
        s.accepts(14, 6, "item", "lead");
        s.accepts(24, 6, "item", "lead");
        s.accepts(12, 24, "item", "silicon");
        s.accepts(12, 24, "item", "sand");
        s.config(24, 6, named(ContentType.item, "lead"));
        s.config(34, 6, named(ContentType.item, "lead"));
        s.liquid(34, 6, "water", 3000f);
        s.step(600, 20, 1f);
        s.sense(6, 6, LAccess.progress);
        s.config(34, 6, null);
        s.step(800, 40, 1f);
        s.reread();
        out.add(s.end());

        // In a sector: the pod's items are exported, and two landing pads take turns at what arrives.
        s = new Scenario("campaign", 50, 40);
        s.campaign(15, 20, "copper", 90f);
        s.cheat(Team.sharded);
        s.watch("launch-pad", launchFields).watch("landing-pad", landingFields);
        s.place("launch-pad", 6, 6, 0);
        s.place("landing-pad", 14, 6, 0);
        s.place("landing-pad", 24, 6, 0);
        s.place("container", 17, 6, 0);
        s.place("container", 27, 6, 0);
        s.items(6, 6, "lead", 100);
        s.config(14, 6, named(ContentType.item, "copper"));
        s.config(24, 6, named(ContentType.item, "copper"));
        s.liquid(14, 6, "water", 3000f);
        s.liquid(24, 6, "water", 3000f);
        s.step(500, 20, 1f);
        s.sectorInfo("copper");
        s.config(24, 6, named(ContentType.item, "lead"));
        s.step(1000, 40, 1f);
        s.sectorInfo("copper");
        s.sectorInfo("lead");
        s.reread();
        out.add(s.end());

        return out.toString();
    }
}

// Rodustry: original file (GPL-3.0).
// Test vectors for the payloads lane: what upstream's payload, unit and campaign blocks do in a small headless world,
// written to RODUSTRY_OUT/vectors/payloadblocks.json. tests/worldreplay.luau replays each scenario in the port and
// holds it to these numbers bit for bit.
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsPayloads.java
//
// A scenario is a list of ops, run here as they are listed (Scenario's methods) and again by the replay. "step" runs n
// ticks of a fixed delta and samples every so many: each sample is every building in Groups.build's order as
// [x, y, block, bytes, watched], where bytes are what writeAll writes (so a carried payload's whole state is in them) and
// watched are the values of the fields the scenario names for that block, which a save doesn't hold. A float is its bits
// as an unsigned int, a Building its [tile x, tile y], a Payload its content's name, content its name, an enum its
// name.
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
import mindustry.core.*;
import mindustry.ctype.*;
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

        Scenario(String name, int w, int h){
            logic.reset();
            Groups.clear();
            Time.setInternalTime(0);
            Time.time = 0f;
            Time.delta = 1f;
            Mathf.rand.setSeed(20261223L);
            Tiles tiles = world.resize(w, h);
            world.beginMapLoad();
            tiles.fill();
            for(Tile tile : tiles) tile.setFloor(block("stone").asFloor());
            world.endMapLoad();
            state.set(GameState.State.playing);
            json.append("{\"name\": ").append(quote(name)).append(", \"w\": ").append(w).append(", \"h\": ").append(h)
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

        /** Runs n ticks of the given delta, sampling every so many (and at the last). */
        void step(int n, int every, float delta) throws Exception{
            Time.setDeltaProvider(() -> delta);
            StringJoiner samples = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 1; i <= n; i++){
                tick++;
                state.tick += delta;
                state.updateId++;
                Time.update();
                Groups.update();
                if(i % every == 0 || i == n) samples.add("{\"tick\": " + tick + ", \"builds\": " + sample() + "}");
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
}

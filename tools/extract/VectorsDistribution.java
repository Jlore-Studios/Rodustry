// Rodustry: original file (GPL-3.0).
// Test vectors for the distribution lane: what upstream's transport, sandbox and storage blocks do in a small headless
// world, written to RODUSTRY_OUT/vectors: distributionitems.json (conveyors, junctions, routers, sorters, gates, ducts
// and stack conveyors), distributionbridges.json (bridges and mass drivers) and distributionstorage.json (unloaders,
// containers and cores). tests/distributionreplay.luau replays each scenario in the port, bit for bit.
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsDistribution.java
//
// The log is VectorsPayloads.java's, whose Scenario this file repeats, since each class runs on its own: a scenario is a
// list of ops, run here as they are listed (Scenario's methods) and again by the replay. "step" runs n ticks of a fixed
// delta and samples every so many: each sample is every building in Groups.build's order as [x, y, block, bytes,
// watched], where bytes are what writeAll writes and watched are the values of the fields the scenario names for that
// block, which a save doesn't hold. A float is its bits as an unsigned int, a Building or a Tile its [tile x, tile y],
// content its name, an enum its name.
//
// Java keeps a building's neighbors in the order an ObjectSet of them iterates, which is their identity hashes'. That
// differs from one machine to the next, and a port has no such hashes. So after every op that changes neighbors, here
// and in the replay ("settle"), settle() puts each building's in the order of their tiles and tells it that they changed. A sleeping building joins Groups.build
// again when a neighbor changes, in that same order, so wake() wakes every one in the order of the tiles before the op.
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
import mindustry.entities.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.logic.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

import static mindustry.Vars.*;

public class VectorsDistribution{
    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        launch();
        save(dir, "distributionitems.json", items());
        save(dir, "distributionbridges.json", bridges());
        save(dir, "distributionstorage.json", storage());
    }

    static void save(java.nio.file.Path dir, String name, List<String> scenarios) throws IOException{
        String text = "{\"scenarios\": [\n" + String.join(",\n", scenarios) + "\n]}\n";
        java.nio.file.Files.write(dir.resolve(name), text.getBytes(StandardCharsets.UTF_8));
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
                .append(", \"id\": ").append(id).append(", \"settle\": true, \"ops\": [\n");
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

        /** Wakes every building, in the order of its tiles. */
        void wake(){
            for(Tile tile : world.tiles) if(tile.build != null && tile.isCenter()) tile.build.noSleep();
        }

        /** Puts every building's proximity in the order of its tiles, then has it look at them again. */
        void settle(){
            for(Tile tile : world.tiles) if(tile.build != null && tile.isCenter()) tile.build.proximity.sort(Structs.comparingInt(b -> b.tile.array()));
            for(Tile tile : world.tiles) if(tile.build != null && tile.isCenter()) tile.build.onProximityUpdate();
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
            wake();
            world.tile(x, y).setBlock(block(name), team, rotation);
            settle();
            op("place", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"rot\": " + rotation + ", \"team\": " + team.id);
        }

        void place(String name, int x, int y, int rotation){
            place(name, x, y, rotation, Team.sharded);
        }

        void remove(int x, int y){
            wake();
            world.tile(x, y).remove();
            settle();
            op("remove", at(x, y));
        }

        void config(int x, int y, Object value){
            build(x, y).configured(null, value);
            String text;
            if(value == null) text = "null";
            else if(value instanceof Block b) text = "{\"block\": " + quote(b.name) + "}";
            else if(value instanceof UnitType u) text = "{\"unit\": " + quote(u.name) + "}";
            else if(value instanceof Item i) text = "{\"item\": " + quote(i.name) + "}";
            else if(value instanceof Liquid l) text = "{\"liquid\": " + quote(l.name) + "}";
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

        /** Whether a building takes an item or a liquid from itself, which neither side changes. */
        void accepts(int x, int y, String kind, String name){
            Building b = build(x, y);
            boolean result = switch(kind){
                case "item" -> b.acceptItem(b, (Item)named(ContentType.item, name));
                case "liquid" -> b.acceptLiquid(b, (Liquid)named(ContentType.liquid, name));
                default -> throw new IllegalArgumentException(kind);
            };
            op("accepts", at(x, y) + ", \"kind\": " + quote(kind) + ", \"name\": " + quote(name) + ", \"out\": " + result);
        }

        /** Offers one item from a building to another as a conveyor does: if it accepts it, it handles it. */
        void offer(int sx, int sy, int x, int y, String item, int times){
            Building from = build(sx, sy), to = build(x, y);
            Item i = (Item)named(ContentType.item, item);
            StringJoiner results = new StringJoiner(", ", "[", "]");
            for(int n = 0; n < times; n++){
                boolean accepted = to.acceptItem(from, i);
                if(accepted) to.handleItem(from, i);
                results.add(accepted + "");
            }
            op("offer", "\"sx\": " + sx + ", \"sy\": " + sy + ", " + at(x, y) + ", \"item\": " + quote(item) + ", \"out\": " + results);
        }

        /** What a unit drops into a building: as much of a stack as it takes. */
        void stack(int x, int y, String item, int amount){
            Building b = build(x, y);
            Item i = (Item)named(ContentType.item, item);
            int accepted = b.acceptStack(i, amount, null);
            if(accepted > 0) b.handleStack(i, accepted, null);
            op("stack", at(x, y) + ", \"item\": " + quote(item) + ", \"amount\": " + amount + ", \"out\": " + accepted);
        }

        /** What a unit takes out of a building. */
        void unstack(int x, int y, String item, int amount){
            int removed = build(x, y).removeStack((Item)named(ContentType.item, item), amount);
            op("unstack", at(x, y) + ", \"item\": " + quote(item) + ", \"amount\": " + amount + ", \"out\": " + removed);
        }

        /** What an overdrive projector does. */
        void boost(int x, int y, float intensity, float duration){
            build(x, y).applyBoost(intensity, duration);
            op("boost", at(x, y) + ", \"intensity\": " + bits(intensity) + ", \"duration\": " + bits(duration));
        }

        void team(int x, int y, Team team){
            wake();
            build(x, y).changeTeam(team);
            settle();
            op("team", at(x, y) + ", \"team\": " + team.id);
        }

        /** What logic reads of a building; a double is its bits. */
        void sense(int x, int y, LAccess... sensors){
            StringJoiner names = new StringJoiner(", ", "[", "]"), values = new StringJoiner(", ", "[", "]");
            for(LAccess sensor : sensors){
                names.add(quote(sensor.name()));
                values.add(quote(String.format("%016x", Double.doubleToLongBits(build(x, y).sense(sensor)))));
            }
            op("sense", at(x, y) + ", \"sensors\": " + names + ", \"out\": " + values);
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

        static String value(Object v) throws Exception{
            if(v == null) return "null";
            if(v instanceof Float f) return bits(f);
            if(v instanceof Boolean || v instanceof Integer) return v.toString();
            if(v instanceof Building b) return "[" + b.tile.x + ", " + b.tile.y + "]";
            if(v instanceof Tile t) return "[" + t.x + ", " + t.y + "]";
            if(v instanceof UnlockableContent c) return quote(c.name);
            if(v instanceof Enum<?> e) return quote(e.name());
            if(v instanceof Vec2 vec) return "[" + bits(vec.x) + ", " + bits(vec.y) + "]";
            if(v instanceof float[] a){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(float x : a) out.add(bits(x));
                return out.toString();
            }
            if(v instanceof IntSeq a){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < a.size; i++) out.add(a.get(i) + "");
                return out.toString();
            }
            if(v instanceof Building[] a){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(Building x : a) out.add(value(x));
                return out.toString();
            }
            // An unloader's possibleBlocks and a mass driver's waitingShooters.
            if(v instanceof Iterable<?> a){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(Object x : a){
                    out.add(x instanceof Building ? value(x) : "[" + value(field(x, "building")) + ", " + value(field(x, "loadFactor")) + ", "
                        + value(field(x, "canLoad")) + ", " + value(field(x, "canUnload")) + ", " + value(field(x, "lastUsed")) + "]");
                }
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

    /** The fields each block's samples watch. */
    static Scenario start(String name, int w, int h){
        Scenario s = new Scenario(name, w, h);
        for(String b : new String[]{"conveyor", "titanium-conveyor", "armored-conveyor"}){
            s.watch(b, "xs", "ys", "len", "next", "aligned", "lastInserted", "mid", "minitem", "blendbits", "blending", "blendsclx", "blendscly", "clogHeat");
        }
        for(String b : new String[]{"router", "distributor"}) s.watch(b, "lastItem", "lastInput", "time", "cdump");
        for(String b : new String[]{"duct", "armored-duct"}){
            s.watch(b, "progress", "current", "blendbits", "xscl", "yscl", "blending", "next", "prev", "nextc", "capped", "backCapped");
        }
        for(String b : new String[]{"duct-router", "overflow-duct", "underflow-duct"}) s.watch(b, "progress", "current", "cdump");
        for(String b : new String[]{"plastanium-conveyor", "surge-conveyor"}) s.watch(b, "state", "blendprox", "lastItem", "efficiency", "cdump");
        s.watch("surge-router", "progress", "current", "unloading", "cdump", "efficiency");
        s.watch("item-source", "counter", "cdump");
        return s;
    }

    static final String[] mixed = {"copper", "lead", "graphite", "sand", "titanium", "scrap"};

    static List<String> items() throws Exception{
        List<String> out = new ArrayList<>();
        Scenario s;

        // A belt with a side feed, a corner, a clog and a break.
        s = start("belts", 24, 12);
        s.place("item-source", 2, 4, 0);
        s.config(2, 4, content.item("copper"));
        for(int x = 3; x <= 9; x++) s.place("conveyor", x, 4, 0);
        s.place("conveyor", 10, 4, 1);
        for(int y = 5; y <= 7; y++) s.place("titanium-conveyor", 10, y, 1);
        s.place("titanium-conveyor", 10, 8, 0);
        s.place("armored-conveyor", 11, 8, 0);
        s.place("armored-conveyor", 12, 8, 0);
        s.place("item-void", 13, 8, 0);
        s.place("item-source", 6, 2, 0);
        s.config(6, 2, content.item("lead"));
        s.place("conveyor", 6, 3, 1);
        s.place("item-source", 12, 9, 0);
        s.config(12, 9, content.item("sand"));
        s.step(240, 8, 1f);
        s.sense(6, 4, LAccess.totalItems, LAccess.itemCapacity, LAccess.enabled, LAccess.x, LAccess.rotation);
        s.unstack(8, 4, "copper", 2);
        s.stack(10, 6, "titanium", 5);
        s.stack(9, 4, "graphite", 1);
        s.enabled(7, 4, false);
        s.step(40, 8, 1f);
        s.enabled(7, 4, true);
        s.remove(13, 8);
        s.step(90, 15, 1.5f);
        s.boost(5, 4, 2.5f, 60f);
        s.place("conveyor", 13, 8, 3);
        s.place("conveyor", 13, 7, 3);
        s.step(120, 15, 0.7f);
        s.place("conveyor", 8, 4, 2);
        s.step(60, 15, 3.3f);
        s.reread();
        out.add(s.end());

        // Items offered from each side of a belt, and to a full one.
        s = start("offers", 12, 12);
        s.place("conveyor", 5, 5, 0);
        s.place("conveyor", 6, 5, 0);
        s.place("router", 5, 6, 0);
        s.place("router", 5, 4, 0);
        s.place("router", 4, 5, 0);
        s.place("duct", 5, 8, 1);
        s.place("duct", 4, 8, 0);
        s.place("router", 6, 8, 0);
        s.place("overflow-duct", 8, 5, 1);
        s.place("duct", 8, 4, 1);
        s.offer(5, 6, 5, 5, "copper", 2);
        s.offer(5, 4, 5, 5, "lead", 2);
        s.step(3, 1, 1f);
        s.offer(4, 5, 5, 5, "sand", 2);
        s.offer(6, 5, 5, 5, "scrap", 1);
        s.offer(4, 8, 5, 8, "copper", 2);
        s.offer(6, 8, 5, 8, "lead", 1);
        s.offer(8, 4, 8, 5, "sand", 2);
        s.step(12, 1, 1f);
        s.offer(5, 6, 5, 5, "titanium", 3);
        s.offer(4, 5, 5, 5, "graphite", 3);
        s.step(40, 2, 1f);
        s.reread();
        out.add(s.end());

        // Two belts through a junction, a router tree, sorters both ways and the gates.
        s = start("junctions, routers and gates", 30, 20);
        s.place("item-source", 2, 5, 0);
        s.config(2, 5, content.item("copper"));
        s.place("item-source", 5, 2, 0);
        s.config(5, 2, content.item("lead"));
        for(int x = 3; x <= 4; x++) s.place("conveyor", x, 5, 0);
        for(int y = 3; y <= 4; y++) s.place("titanium-conveyor", 5, y, 1);
        s.place("junction", 5, 5, 0);
        s.place("junction", 6, 5, 0);
        s.place("conveyor", 7, 5, 0);
        s.place("router", 8, 5, 0);
        s.place("sorter", 9, 5, 0);
        s.config(9, 5, content.item("copper"));
        s.place("conveyor", 10, 5, 0);
        s.place("item-void", 11, 5, 0);
        s.place("conveyor", 5, 6, 1);
        s.place("distributor", 5, 7, 0);
        s.place("conveyor", 7, 7, 0);
        s.place("inverted-sorter", 8, 7, 0);
        s.config(8, 7, content.item("copper"));
        s.place("conveyor", 9, 7, 0);
        s.place("overflow-gate", 10, 7, 0);
        s.place("conveyor", 11, 7, 0);
        s.place("conveyor", 10, 8, 1);
        s.place("underflow-gate", 10, 9, 0);
        s.place("conveyor", 11, 9, 0);
        s.place("conveyor", 9, 9, 2);
        s.place("conveyor", 10, 10, 1);
        s.place("item-void", 10, 11, 0);
        s.place("conveyor", 8, 8, 1);
        s.place("router", 8, 9, 0);
        s.step(200, 10, 1f);
        s.config(9, 5, content.item("lead"));
        s.config(8, 7, null);
        s.accepts(5, 5, "item", "copper");
        s.accepts(9, 5, "item", "copper");
        s.stack(6, 5, "sand", 3);
        s.unstack(5, 5, "lead", 4);
        s.sense(5, 5, LAccess.totalItems, LAccess.itemCapacity);
        s.step(150, 25, 1.7f);
        s.remove(10, 11);
        s.place("item-void", 12, 7, 0);
        s.boost(8, 5, 1.5f, 40f);
        s.step(200, 25, 0.6f);
        s.reread();
        out.add(s.end());

        // Ducts, their router both ways, and the overflow and underflow ducts.
        s = start("ducts", 26, 20);
        s.place("item-source", 2, 8, 0);
        s.config(2, 8, content.item("beryllium"));
        s.place("duct", 3, 8, 0);
        s.place("duct", 4, 8, 0);
        s.place("item-source", 4, 6, 0);
        s.config(4, 6, content.item("tungsten"));
        s.place("duct", 4, 7, 1);
        s.place("duct-router", 5, 8, 0);
        s.place("duct", 6, 8, 0);
        s.place("overflow-duct", 7, 8, 0);
        s.place("armored-duct", 8, 8, 0);
        s.place("duct", 8, 9, 3);
        s.place("item-source", 8, 10, 0);
        s.config(8, 10, content.item("sand"));
        s.place("duct", 7, 9, 1);
        s.place("duct", 7, 7, 3);
        s.place("item-void", 7, 10, 0);
        s.place("duct", 5, 9, 1);
        s.place("underflow-duct", 5, 10, 1);
        s.place("duct", 4, 10, 2);
        s.place("duct", 6, 10, 0);
        s.place("duct", 5, 11, 1);
        s.place("item-void", 5, 12, 0);
        s.place("item-void", 3, 10, 0);
        s.step(160, 4, 1f);
        s.config(5, 8, content.item("beryllium"));
        s.step(80, 8, 1f);
        s.sense(4, 8, LAccess.progress, LAccess.totalItems);
        s.unstack(6, 8, "beryllium", 1);
        s.unstack(3, 8, "beryllium", 1);
        s.unstack(4, 8, "tungsten", 1);
        s.unstack(5, 8, "tungsten", 1);
        s.unstack(5, 8, "beryllium", 1);
        s.stack(6, 8, "tungsten", 3);
        s.unstack(7, 8, "tungsten", 1);
        s.stack(5, 8, "sand", 1);
        s.place("item-void", 9, 8, 0);
        s.boost(5, 8, 2f, 50f);
        s.step(100, 10, 2.3f);
        s.remove(3, 10);
        s.config(5, 8, null);
        s.step(100, 10, 0.4f);
        s.reread();
        out.add(s.end());

        // Stack conveyors: load, move and unload, with the unloading end's router off, and ends that change.
        s = start("stack conveyors", 30, 20);
        s.cheat(Team.sharded);
        for(String b : new String[]{"plastanium-conveyor", "surge-conveyor"}){
            int y = b.startsWith("p") ? 5 : 12;
            s.place("item-source", 3, y, 0);
            s.config(3, y, content.item("copper"));
            for(int x = 4; x <= 9; x++) s.place(b, x, y, 0);
            s.place("conveyor", 10, y, 0);
            s.place("conveyor", 11, y, 0);
            s.place("item-void", 12, y, 0);
            s.place("conveyor", 9, y + 1, 1);
        }
        s.step(200, 10, 1f);
        s.stack(6, 5, "copper", 4);
        s.stack(6, 12, "lead", 4);
        s.stack(4, 12, "copper", 3);
        s.unstack(4, 5, "copper", 20);
        s.place("plastanium-conveyor", 9, 5, 1);
        s.place("plastanium-conveyor", 9, 6, 1);
        s.place("surge-router", 10, 12, 0);
        s.place("conveyor", 11, 12, 0);
        s.place("conveyor", 10, 13, 1);
        s.step(150, 15, 1f);
        s.config(3, 5, content.item("lead"));
        s.enabled(6, 5, false);
        s.step(40, 10, 1f);
        s.enabled(6, 5, true);
        s.config(10, 12, content.item("copper"));
        s.boost(7, 12, 2f, 30f);
        s.step(150, 15, 1.9f);
        s.remove(4, 12);
        s.step(60, 15, 0.8f);
        s.reread();
        out.add(s.end());

        String[] belts = {"conveyor", "conveyor", "titanium-conveyor", "armored-conveyor", "junction", "router", "sorter", "inverted-sorter",
            "overflow-gate", "underflow-gate", "item-source", "item-void", "plastanium-conveyor"};
        String[] ducts = {"duct", "duct", "duct", "armored-duct", "duct-router", "overflow-duct", "underflow-duct", "item-source", "item-void", "surge-conveyor",
            "surge-router", "router", "conveyor"};
        for(int seed = 1; seed <= 3; seed++) out.add(random("random belts " + seed, seed, 8, belts));
        for(int seed = 1; seed <= 3; seed++) out.add(random("random ducts " + seed, 100 + seed, 8, ducts));
        return out;
    }

    /** A field of random blocks that random edits keep changing. */
    static String random(String name, long seed, int size, String... blocks) throws Exception{
        java.util.Random rand = new java.util.Random(seed);
        Scenario s = start(name, size + 2, size + 2);
        s.cheat(Team.sharded);
        for(int x = 1; x <= size; x++){
            for(int y = 1; y <= size; y++) if(rand.nextInt(10) < 8) one(s, rand, x, y, blocks);
        }
        for(int round = 0; round < 5; round++){
            s.step(60, 20, round % 2 == 0 ? 1f : 0.5f + rand.nextInt(30) / 10f);
            for(int i = 0; i < 6; i++){
                int x = 1 + rand.nextInt(size), y = 1 + rand.nextInt(size);
                if(world.build(x, y) != null && rand.nextInt(4) == 0){
                    s.remove(x, y);
                }else{
                    one(s, rand, x, y, blocks);
                }
            }
        }
        s.step(60, 20, 1f);
        s.reread();
        return s.end();
    }

    static void one(Scenario s, java.util.Random rand, int x, int y, String... blocks){
        String b = blocks[rand.nextInt(blocks.length)];
        s.place(b, x, y, block(b).rotate ? rand.nextInt(4) : 0);
        if(b.equals("item-source") || (block(b).configurable && rand.nextBoolean() && !block(b).name.contains("bridge"))){
            s.config(x, y, content.item(mixed[rand.nextInt(mixed.length)]));
        }
    }

    static List<String> bridges() throws Exception{
        List<String> out = new ArrayList<>();
        Scenario s;
        String[] itemBridge = {"time", "timeSpeed", "wasMoved", "moved", "hadValidLink", "transportCounter", "efficiency", "incoming", "cdump"};

        // Buffered and phase bridges in chains, with a side input, relinked, and cut.
        s = start("item bridges", 40, 20);
        s.watch("bridge-conveyor", itemBridge).watch("phase-conveyor", itemBridge);
        s.cheat(Team.sharded);
        for(String b : new String[]{"bridge-conveyor", "phase-conveyor"}){
            int y = b.startsWith("b") ? 4 : 12, reach = b.startsWith("b") ? 3 : 10;
            s.place("item-source", 2, y, 0);
            s.config(2, y, content.item("copper"));
            s.place("conveyor", 3, y, 0);
            s.place(b, 4, y, 0);
            s.place(b, 4 + reach, y, 0);
            s.place(b, 4 + reach, y + 3, 0);
            s.config(4, y, new Point2(reach, 0));
            s.config(4 + reach, y, Point2.pack(4 + reach, y + 3));
            s.place("conveyor", 5 + reach, y + 3, 0);
            s.place("conveyor", 4 + reach, y + 4, 1);
            s.place("conveyor", 3 + reach, y, 0);
            s.place("item-source", 2 + reach, y, 0);
            s.config(2 + reach, y, content.item("lead"));
        }
        s.step(260, 10, 1f);
        s.boost(4, 4, 2f, 60f);
        s.boost(14, 12, 2f, 60f);
        s.step(100, 20, 1.6f);
        s.config(7, 4, -1);
        s.config(14, 12, -1);
        s.step(100, 20, 1f);
        s.remove(7, 4);
        s.remove(14, 15);
        s.enabled(4, 12, false);
        s.step(80, 20, 0.7f);
        s.reread();
        out.add(s.end());

        // Duct bridges: chained, crossing, fed from the side and overfull; and the liquid ones.
        s = start("direction bridges", 30, 20);
        s.watch("duct-bridge", "progress", "lastLink", "occupied").watch("reinforced-bridge-conduit", "lastLink", "occupied");
        s.place("item-source", 2, 5, 0);
        s.config(2, 5, content.item("beryllium"));
        s.place("duct", 3, 5, 0);
        s.place("duct-bridge", 4, 5, 0);
        s.place("duct-bridge", 7, 5, 0);
        s.place("duct-bridge", 10, 5, 1);
        s.place("duct-bridge", 10, 8, 1);
        s.place("duct", 10, 9, 1);
        s.place("item-void", 10, 10, 0);
        s.place("item-source", 7, 3, 0);
        s.config(7, 3, content.item("tungsten"));
        s.place("duct", 7, 4, 1);
        s.place("liquid-source", 2, 14, 0);
        s.config(2, 14, content.liquid("water"));
        s.place("reinforced-bridge-conduit", 3, 14, 0);
        s.place("reinforced-bridge-conduit", 6, 14, 0);
        s.place("reinforced-bridge-conduit", 9, 14, 3);
        s.place("reinforced-bridge-conduit", 9, 11, 3);
        s.place("liquid-void", 9, 10, 0);
        s.step(150, 5, 1f);
        s.remove(10, 10);
        s.place("duct-bridge", 7, 5, 3);
        s.place("reinforced-bridge-conduit", 6, 14, 1);
        s.accepts(6, 14, "liquid", "water");
        s.accepts(4, 5, "item", "copper");
        s.step(120, 10, 1.4f);
        s.remove(10, 5);
        s.config(2, 14, content.liquid("cryofluid"));
        s.step(100, 10, 0.8f);
        s.reread();
        out.add(s.end());

        // Mass drivers: two shooters into one, which shoots on, then a cut link and lost power.
        s = start("mass drivers", 90, 40);
        s.watch("mass-driver", "rotation", "reloadCounter", "state", "waitingShooters", "efficiency", "cdump");
        s.cheat(Team.sharded);
        s.place("mass-driver", 10, 10, 0);
        s.place("mass-driver", 10, 30, 0);
        s.place("mass-driver", 45, 20, 0);
        s.place("mass-driver", 80, 22, 0);
        s.items(10, 10, "copper", 100);
        s.items(10, 30, "lead", 60);
        s.items(10, 30, "sand", 30);
        s.config(10, 10, new Point2(35, 10));
        s.config(10, 30, Point2.pack(45, 20));
        s.config(45, 20, new Point2(35, 2));
        s.place("conveyor", 82, 22, 0);
        s.step(400, 10, 1f);
        s.sense(10, 10, LAccess.progress);
        s.items(10, 10, "titanium", 50);
        s.accepts(10, 10, "item", "copper");
        s.accepts(80, 22, "item", "copper");
        s.config(45, 20, -1);
        s.step(300, 20, 1.5f);
        s.remove(45, 20);
        s.step(60, 20, 1f);
        s.reread();
        out.add(s.end());

        // Mass drivers that aim but never shoot, since their target is off: turning, waiting, relinking and unlinking.
        s = start("mass drivers aiming", 90, 40);
        s.watch("mass-driver", "rotation", "reloadCounter", "state", "waitingShooters", "efficiency", "cdump");
        s.cheat(Team.sharded);
        s.place("mass-driver", 10, 10, 0);
        s.place("mass-driver", 10, 30, 0);
        s.place("mass-driver", 45, 20, 0);
        s.place("conveyor", 47, 20, 0);
        s.enabled(45, 20, false);
        s.items(10, 10, "copper", 100);
        s.items(10, 30, "lead", 9);
        s.items(45, 20, "sand", 30);
        s.config(10, 10, new Point2(35, 10));
        s.config(10, 30, Point2.pack(45, 20));
        s.step(30, 2, 1f);
        s.accepts(10, 10, "item", "copper");
        s.accepts(45, 20, "item", "copper");
        s.items(10, 30, "lead", 40);
        s.step(30, 2, 0.6f);
        s.sense(10, 30, LAccess.progress);
        s.config(10, 10, new Point2(80, 0));
        s.step(20, 5, 1f);
        s.config(10, 10, Point2.pack(10, 30));
        s.config(10, 30, -1);
        s.enabled(10, 30, false);
        s.step(40, 4, 1.7f);
        s.enabled(45, 20, true);
        s.step(60, 10, 1f);
        s.remove(10, 30);
        s.step(30, 5, 1f);
        s.reread();
        out.add(s.end());
        return out;
    }

    static List<String> storage() throws Exception{
        List<String> out = new ArrayList<>();
        Scenario s;
        String[] unloader = {"unloadTimer", "rotations", "possibleBlocks"};
        String[] core = {"storageCapacity", "noEffect", "iframes", "thrusterTime"};

        // Unloaders between containers and belts, set to an item and not, and the ducts' own.
        s = start("unloaders", 30, 24);
        s.watch("unloader", unloader).watch("duct-unloader", "unloadTimer").watch("container", "linkedCore");
        s.place("container", 5, 5, 0);
        s.items(5, 5, "copper", 120);
        s.items(5, 5, "lead", 40);
        s.items(5, 5, "sand", 7);
        s.place("unloader", 7, 5, 0);
        s.place("container", 8, 5, 0);
        s.place("unloader", 5, 7, 0);
        s.config(5, 7, content.item("lead"));
        s.place("conveyor", 5, 8, 1);
        s.place("conveyor", 4, 7, 2);
        s.place("unloader", 7, 6, 0);
        s.place("conveyor", 7, 7, 0);
        s.place("container", 5, 15, 0);
        s.items(5, 15, "tungsten", 50);
        s.items(5, 15, "beryllium", 30);
        s.place("duct-unloader", 7, 15, 0);
        s.place("duct", 8, 15, 0);
        s.place("item-void", 9, 15, 0);
        s.place("duct-unloader", 5, 17, 1);
        s.config(5, 17, content.item("beryllium"));
        s.place("duct", 5, 18, 1);
        s.step(120, 5, 1f);
        s.config(5, 7, null);
        s.items(8, 5, "titanium", 90);
        s.boost(7, 5, 2f, 60f);
        s.step(120, 10, 1.3f);
        s.unstack(8, 5, "copper", 50);
        s.stack(8, 5, "copper", 1000);
        s.sense(8, 5, LAccess.itemCapacity, LAccess.totalItems);
        s.remove(5, 5);
        s.step(60, 10, 1f);
        s.reread();
        out.add(s.end());

        // A core with vaults and unloaders, a second core sharing them, incineration, and a core that changes team.
        s = start("cores", 50, 40);
        s.watch("unloader", unloader).watch("container", "linkedCore").watch("vault", "linkedCore").watch("core-shard", core)
            .watch("core-foundation", core).watch("duct-unloader", "unloadTimer");
        s.place("core-shard", 10, 10, 0);
        s.items(10, 10, "copper", 3000);
        s.items(10, 10, "lead", 500);
        s.place("container", 12, 10, 0);
        s.place("vault", 10, 13, 0);
        s.place("unloader", 8, 10, 0);
        s.config(8, 10, content.item("copper"));
        s.place("conveyor", 7, 10, 2);
        s.place("item-source", 10, 7, 0);
        s.config(10, 7, content.item("sand"));
        s.place("conveyor", 10, 8, 1);
        s.place("duct-unloader", 14, 10, 0);
        s.place("duct", 15, 10, 0);
        s.step(120, 20, 1f);
        s.place("core-foundation", 30, 20, 0);
        s.place("container", 33, 20, 0);
        s.step(60, 20, 1f);
        s.sense(10, 10, LAccess.itemCapacity, LAccess.totalItems);
        s.sense(12, 10, LAccess.itemCapacity);
        s.rule("allowCoreUnloaders", false);
        s.step(40, 20, 1f);
        s.rule("allowCoreUnloaders", true);
        s.stack(10, 10, "copper", 20000);
        s.unstack(30, 20, "lead", 100);
        s.step(60, 20, 1.5f);
        s.team(30, 20, Team.crux);
        s.step(40, 20, 1f);
        s.remove(12, 10);
        s.remove(10, 10);
        s.step(40, 20, 1f);
        s.reread();
        out.add(s.end());

        String[] stores = {"conveyor", "conveyor", "titanium-conveyor", "router", "unloader", "unloader", "sorter", "item-source", "item-void", "duct-unloader",
            "duct", "bridge-conveyor", "duct-bridge", "container"};
        for(int seed = 1; seed <= 4; seed++) out.add(random("random stores " + seed, 200 + seed, 9, stores));
        return out;
    }
}

// Rodustry: original file (GPL-3.0).
// Test vectors for the distribution lane: what upstream's transport, sandbox and storage blocks do in a small headless
// world, written to RODUSTRY_OUT/vectors: distributionitems.json (conveyors, junctions, routers, sorters, gates, ducts
// and stack conveyors), distributionbridges.json (bridges and mass drivers) and distributionstorage.json (unloaders,
// containers and cores). sectordamage.json has worlds that maps/SectorDamage damages, and
// mirrorguides.json the lines maps/filters/MirrorFilter draws over a map's preview. tests/distributionreplay.luau replays each scenario in the port, bit for bit.
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsDistribution.java
//
// The log is VectorsPayloads.java's, whose Scenario this file repeats, since each class runs on its own: a scenario is a
// list of ops, run here as they are listed (Scenario's methods) and again by the replay. "step" runs n ticks of a fixed
// delta and samples every so many. Each sample is every building, those that update first in Groups.build's order and
// then the rest by tile, as [x, y, block, bytes, watched], where bytes are what writeAll writes and watched are the
// values of the fields the scenario names for that block, which a save doesn't hold. A float is its bits as an unsigned
// int, a Building or a Tile its [tile x, tile y], content its name, an enum its name.
//
// Java keeps a building's neighbors in the order an ObjectSet of them iterates, which is their identity hashes'. That
// differs from one machine to the next, and a port has no such hashes. So after every op that changes neighbors, here
// and in the replay ("settle"), settle() puts each building's in the order of their tiles and tells it that they
// changed. A sleeping building joins Groups.build again when a neighbor changes, in that same order, and an unloader's
// stats come from a pool that keeps what they last held. So settle() empties that pool too, and wake() wakes every
// building in the order of the tiles before the op.
//
// After each step, "draws" is what this lane's buildings draw, and what a player who places one of the blocks sees
// (View). A building is left out if one of its block and rotation has drawn the same sprites before, wherever that was.
// The draws are VectorsView.java's lists, each with what is drawn next (View.probe), so that a color or a layer a method
// leaves behind shows.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import arc.util.pooling.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.logic.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.distribution.*;
import mindustry.world.blocks.sandbox.*;
import mindustry.world.blocks.storage.*;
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
        save(dir, "distributionmixed.json", mixed());
        save(dir, "sectordamage.json", sectorDamage());
        save(dir, "previewguards.json", previewGuards());
        save(dir, "mirrorguides.json", mirrorGuides());
        // Last, as it gives the content icons and the client's styles.
        save(dir, "distributionmenus.json", Menus.all());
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
                // No upstream block is a DuctJunction, so the harness and the replay each make one.
                new DuctJunction("duct-junction");
                add(logic = new Logic());
                add(netServer = new NetServer());
                content.init();
                View.load();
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

    /** What the lane's blocks draw, by a batch that writes down what it is told, with the game's sprites. */
    static class View{
        static final Set<String> seen = new HashSet<>();
        static final Map<String, Integer> counts = new HashMap<>();
        static final String[] placed = {"bridge-conveyor", "phase-conveyor", "duct-bridge", "reinforced-bridge-conduit", "mass-driver"};
        static final java.util.Random rand = new java.util.Random(5);
        static Renderer view;
        static Player viewer;

        /** A texture with a size and no image. */
        static final class Tex extends Texture{
            final String name;

            Tex(String name, int width, int height){
                this.name = name;
                this.width = width;
                this.height = height;
            }

            @Override
            public boolean isDisposed(){
                return false;
            }

            @Override
            public String toString(){
                return name;
            }
        }

        static final class Recorder extends Batch{
            final Seq<String> out = new Seq<>();
            final StringBuilder names = new StringBuilder();

            String blend(){
                return blending == Blending.normal ? "\"normal\"" : blending == Blending.additive ? "\"additive\"" : "\"other\"";
            }

            @Override
            protected void draw(Texture texture, float[] v, int offset, int count){
                for(int i = offset; i < offset + count; i += 24){
                    StringBuilder s = new StringBuilder("[\"q\", \"" + texture + "\", " + z + ", " + blend() + ", " + bits(v[i + 5]));
                    for(int c = i; c < i + 24; c += 6){
                        s.append(", ").append(f(v[c])).append(", ").append(f(v[c + 1])).append(", ").append(bits(v[c + 2])).append(", ").append(f(v[c + 3])).append(", ").append(f(v[c + 4]));
                    }
                    out.add(s.append("]").toString());
                    names.append(texture).append(' ');
                }
            }

            @Override
            protected void draw(TextureRegion r, float x, float y, float originX, float originY, float width, float height, float rotation){
                String name = r instanceof TextureAtlas.AtlasRegion a ? a.name : r.texture.toString();
                out.add("[\"r\", \"" + name + "\", " + f(x) + ", " + f(y) + ", " + f(originX) + ", " + f(originY) + ", " + f(width) + ", " + f(height) + ", " + f(rotation)
                    + ", " + bits(colorPacked) + ", " + bits(mixColorPacked) + ", " + z + ", " + blend()
                    + (r.u == 0f && r.v == 0f && r.u2 == 1f && r.v2 == 1f ? "" : ", " + f(r.u) + ", " + f(r.v) + ", " + f(r.u2) + ", " + f(r.v2)) + "]");
                names.append(name).append(' ');
            }

            @Override
            protected void flush(){
            }
        }

        /** Shows each light where it is added. */
        static class Lights extends LightRenderer{
            @Override
            public void add(float x, float y, float radius, Color color, float opacity){
                Draw.color(color, opacity);
                Draw.rect("circle-shadow", x, y, radius, radius);
            }
        }

        static String f(float value){
            if(Float.isNaN(value) || Float.isInfinite(value)) return "\"" + value + "\"";
            return new java.math.BigDecimal(value).setScale(4, java.math.RoundingMode.HALF_EVEN).stripTrailingZeros().toPlainString();
        }

        static Object unsafe(Class<?> type) throws Exception{
            Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
            field.setAccessible(true);
            return ((sun.misc.Unsafe)field.get(null)).allocateInstance(type);
        }

        static void set(Object object, String name, Object value) throws Exception{
            for(Class<?> c = object.getClass(); c != null; c = c.getSuperclass()){
                try{
                    Field f = c.getDeclaredField(name);
                    f.setAccessible(true);
                    f.set(object, value);
                    return;
                }catch(NoSuchFieldException ignored){
                }
            }
            throw new NoSuchFieldException(name);
        }

        /** Whether the block's class is this lane's. The game's blocks are anonymous classes of it. */
        static boolean mine(Block block){
            Class<?> type = block.getClass();
            while(type.isAnonymousClass()) type = type.getSuperclass();
            String name = type.getName();
            // A power source is a power node, whose drawing is the power lane's.
            if(block instanceof mindustry.world.blocks.power.PowerNode) return false;
            return name.contains(".blocks.distribution.") || name.contains(".blocks.storage.") || name.contains(".blocks.sandbox.");
        }

        /** The atlas, as the sprite manifest has it (data/upstream/sprites.json), and the regions of what draws. */
        static void load(){
            try{
                java.io.File folder = new java.io.File("").getAbsoluteFile();
                while(!new java.io.File(folder, "data/upstream/sprites.json").exists()) folder = folder.getParentFile();
                Core.atlas = new TextureAtlas();
                for(arc.util.serialization.JsonValue s : new arc.util.serialization.JsonReader().parse(new Fi(new java.io.File(folder, "data/upstream/sprites.json")))){
                    int w = s.getInt(2), h = s.getInt(3);
                    arc.util.serialization.JsonValue crop = s.size > 4 ? s.get(4) : null;
                    Core.atlas.addRegion(s.getString(0), new Tex(s.getString(0), w, h), crop == null ? 0 : crop.getInt(0), crop == null ? 0 : crop.getInt(1), crop == null ? w : crop.getInt(2), crop == null ? h : crop.getInt(3));
                }
                Core.atlas.setErrorRegion("error");
                Core.batch = new Recorder();
                view = (Renderer)unsafe(Renderer.class);
                set(view, "lights", unsafe(Lights.class));
                set(view, "blocks", unsafe(mindustry.graphics.BlockRenderer.class));
                view.loadFluidFrames();
                viewer = Player.create();
                set(viewer, "team", Team.sharded);
                for(Item item : content.items()) item.loadIcon();
                for(Liquid liquid : content.liquids()) liquid.loadIcon();
                for(Block b : content.blocks()){
                    if(!mine(b)) continue;
                    b.loadIcon();
                    b.load();
                    // It has no sprites of its own.
                    if(b instanceof DuctJunction junction){
                        junction.bottomRegion = Core.atlas.find("duct-router");
                        junction.topRegion = Core.atlas.find("duct-router-top");
                    }
                }
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        }

        interface Job{ void run() throws Exception; }

        /** What a job draws, and then a sprite and a line, which show the color, layer, scale and stroke that it left. */
        static String drawn(Job job) throws Exception{
            Recorder batch = (Recorder)Core.batch;
            Draw.reset();
            Draw.blend();
            Draw.scl = 0.25f;
            Draw.z(Layer.block);
            batch.out.clear();
            job.run();
            Draw.rect("router", 1f, 2f);
            Lines.line(3f, 4f, 5f, 6f);
            return "[" + batch.out.toString(", ") + "]";
        }

        static String call(Building b, String name) throws Exception{
            return "[" + quote(name) + ", " + drawn(() -> {
                switch(name){
                    case "draw" -> b.draw();
                    case "drawCached" -> b.drawCached();
                    case "drawSelect" -> b.drawSelect();
                    case "drawConfigure" -> b.drawConfigure();
                    case "payloadDraw" -> b.payloadDraw();
                    case "drawCracks" -> b.drawCracks();
                    case "drawLight" -> b.drawLight();
                    case "landed" -> {
                        CoreBlock.CoreBuild core = (CoreBlock.CoreBuild)b;
                        Object was = Scenario.field(core, "thrusterTime");
                        set(core, "thrusterTime", 0.45f);
                        core.draw();
                        set(core, "thrusterTime", was);
                    }
                    case "drawLandingThrusters" -> {
                        java.lang.reflect.Method m = CoreBlock.CoreBuild.class.getDeclaredMethod(name, float.class, float.class, float.class, float.class);
                        m.setAccessible(true);
                        Draw.alpha(0.8f);
                        m.invoke(b, 13f, -4f, 200.5f, 0.35f);
                    }
                }
            }) + "]";
        }

        static void show(boolean on, Building selected) throws Exception{
            renderer = on ? view : null;
            player = on ? viewer : null;
            control = null;
            if(!on) return;
            control = (Control)unsafe(Control.class);
            control.input = (mindustry.input.InputHandler)unsafe(mindustry.input.DesktopInput.class);
            Object config = unsafe(mindustry.ui.fragments.BlockConfigFragment.class), table = unsafe(arc.scene.ui.layout.Table.class);
            set(table, "visible", selected != null);
            set(config, "table", table);
            set(config, "selected", selected);
            set(control.input, "config", config);
        }

        static boolean fresh(String block, String key){
            if(counts.getOrDefault(block, 0) >= 60 || !seen.add(block + "|" + key + "|" + ((Recorder)Core.batch).names)) return false;
            counts.merge(block, 1, Integer::sum);
            return true;
        }

        static final String[] planned = {"conveyor", "titanium-conveyor", "armored-conveyor", "plastanium-conveyor", "surge-conveyor", "duct", "armored-duct",
            "bridge-conveyor", "phase-conveyor", "duct-bridge", "reinforced-bridge-conduit", "duct-router", "overflow-duct", "duct-unloader", "sorter", "unloader",
            "item-source", "liquid-source", "surge-router", "mass-driver", "router", "junction", "container"};

        /** What n plans at random draw, near each other and on what is built, each with those it finds around it. */
        static void plans(Scenario s, int n) throws Exception{
            float scl = Draw.scl, layer = Draw.z();
            show(true, null);
            Seq<mindustry.entities.units.BuildPlan> all = new Seq<>();
            StringJoiner plans = new StringJoiner(", ", "[", "]"), draws = new StringJoiner(",\n", "[", "]");
            for(int i = 0; i < n; i++){
                // Runs of the same few blocks, so that they join.
                Block block = block(planned[rand.nextInt(3) > 0 ? (n + rand.nextInt(4)) % planned.length : rand.nextInt(planned.length)]);
                mindustry.entities.units.BuildPlan plan = new mindustry.entities.units.BuildPlan(rand.nextInt(9) + 1, rand.nextInt(6) + 1, rand.nextInt(4), block);
                plan.worldContext = rand.nextInt(4) > 0;
                String config = "0";
                if(block instanceof ItemBridge && all.size > 0){
                    var other = all.get(rand.nextInt(all.size));
                    var same = all.select(o -> o.block == plan.block);
                    if(same.size > 0 && rand.nextInt(3) > 0){
                        // In line with one of its kind, in reach or not.
                        other = same.get(rand.nextInt(same.size));
                        if(rand.nextBoolean()) plan.x = other.x; else plan.y = other.y;
                    }
                    plan.config = new Point2(other.x - plan.x, other.y - plan.y);
                    config = "{\"point\": [" + (other.x - plan.x) + ", " + (other.y - plan.y) + "]}";
                }else if(rand.nextInt(3) > 0 && (block instanceof Sorter || block instanceof Unloader || block instanceof ItemSource || block instanceof DirectionalUnloader)){
                    plan.config = content.item(rand.nextInt(6));
                    config = "{\"item\": " + quote(((Item)plan.config).name) + "}";
                }else if(rand.nextInt(3) > 0 && block instanceof LiquidSource){
                    plan.config = content.liquid(rand.nextInt(4));
                    config = "{\"liquid\": " + quote(((Liquid)plan.config).name) + "}";
                }
                all.add(plan);
                plans.add("[" + quote(block.name) + ", " + plan.x + ", " + plan.y + ", " + plan.rotation + ", " + plan.worldContext + ", " + config + "]");
            }
            draw(s, all, plans, draws, n % 2 == 0, scl, layer);
        }

        /** What plans at these places draw, x, y and rotation for each, with or without a tree. */
        static void plans(Scenario s, boolean trees, String name, int... at) throws Exception{
            float scl = Draw.scl, layer = Draw.z();
            show(true, null);
            Seq<mindustry.entities.units.BuildPlan> all = new Seq<>();
            StringJoiner plans = new StringJoiner(", ", "[", "]"), draws = new StringJoiner(",\n", "[", "]");
            for(int i = 0; i < at.length; i += 3){
                var plan = new mindustry.entities.units.BuildPlan(at[i], at[i + 1], at[i + 2], block(name));
                plan.worldContext = true;
                all.add(plan);
                plans.add("[" + quote(name) + ", " + plan.x + ", " + plan.y + ", " + plan.rotation + ", true, 0]");
            }
            draw(s, all, plans, draws, trees, scl, layer);
        }

        static void draw(Scenario s, Seq<mindustry.entities.units.BuildPlan> all, StringJoiner plans, StringJoiner draws, boolean trees, float scl, float layer) throws Exception{
            // As the input handler's: a tree of the plans, which finds by place, or a list, which looks at all.
            var tree = new arc.math.geom.QuadTree<mindustry.entities.units.BuildPlan>(new arc.math.geom.Rect(0, 0, world.unitWidth(), world.unitHeight()));
            for(var plan : all) tree.insert(plan);
            var list = trees ? new mindustry.input.InputHandler.QueryEachable(tree) : new mindustry.input.InputHandler.QueryEachable(null, all);
            for(var plan : all) draws.add(drawn(() -> {
                plan.block.drawPlanRegion(plan, list);
                plan.block.drawPlanConfigTop(plan, list);
            }));
            show(false, null);
            Draw.reset();
            Draw.scl = scl;
            Draw.z(layer);
            s.op("plans", "\"tree\": " + trees + ", \"plans\": " + plans + ", \"draws\": " + draws);
        }

        /** Whether each building is kept, even one that draws the sprites another did. */
        static boolean every = false;

        /** What placing a block at some tiles shows, with a building's settings open or none's. */
        static void placing(Scenario s, String name, Building selected, int[]... tiles) throws Exception{
            float scl = Draw.scl, layer = Draw.z();
            StringJoiner places = new StringJoiner(",\n", "[", "]");
            Block block = block(name);
            show(true, selected);
            for(int[] at : tiles) places.add("[" + quote(name) + ", " + at[0] + ", " + at[1] + ", 0, " + (selected == null ? "0, 0, false, " : selected.tile.x + ", " + selected.tile.y + ", true, ") + drawn(() -> block.drawPlace(at[0], at[1], 0, true)) + "]");
            show(false, null);
            Draw.reset();
            Draw.scl = scl;
            Draw.z(layer);
            s.op("draws", "\"builds\": [], \"places\": " + places);
        }

        /** The op after a step, or null when nothing in it is new. */
        static String draws(Scenario s) throws Exception{
            float scl = Draw.scl, layer = Draw.z();
            StringBuilder names = ((Recorder)Core.batch).names;
            StringJoiner builds = new StringJoiner(",\n", "[", "]"), places = new StringJoiner(",\n", "[", "]");
            show(true, null);
            boolean nodes = false;
            for(Building b : Scenario.all()) nodes |= b.block instanceof mindustry.world.blocks.power.PowerNode;
            for(Building b : Scenario.all()){
                if(!mine(b.block)) continue;
                boolean belt = b instanceof Conveyor.ConveyorBuild || b instanceof StackConveyor.StackConveyorBuild;
                names.setLength(0);
                StringJoiner calls = new StringJoiner(", ", "[", "]");
                if(b.block.drawCached) calls.add(call(b, "drawCached"));
                calls.add(call(b, "draw")).add(call(b, "drawSelect"));
                if(b instanceof ItemBridge.ItemBridgeBuild || b instanceof MassDriver.MassDriverBuild) calls.add(call(b, "drawConfigure"));
                if(belt || b instanceof Duct.DuctBuild) calls.add(call(b, "payloadDraw"));
                // A damaged one's cracks are the block renderer's.
                if(belt && !b.damaged()) calls.add(call(b, "drawCracks"));
                if(b instanceof CoreBlock.CoreBuild) calls.add(call(b, "drawLight")).add(call(b, "landed")).add(call(b, "drawLandingThrusters"));
                if(every || fresh(b.block.name, "" + b.rotation)) builds.add("[" + b.tile.x + ", " + b.tile.y + ", " + calls + "]");
            }
            for(String name : placed){
                Block block = block(name);
                Building one = null;
                for(Building b : Scenario.all()) if(b.block == block && (one == null || rand.nextInt(3) == 0)) one = b;
                // Placing a block that uses power also shows the lasers of the nodes near it.
                if(one == null || (nodes && block.consumesPower)) continue;
                for(int i = 0; i < 4; i++){
                    int x = one.tile.x + (i == 0 ? 0 : rand.nextInt(7) - 3), y = one.tile.y + (i == 1 ? 0 : rand.nextInt(7) - 3), rotation = rand.nextInt(4);
                    Building selected = rand.nextInt(3) > 0 ? one : null;
                    show(true, selected);
                    names.setLength(0);
                    String text = drawn(() -> block.drawPlace(x, y, rotation, true));
                    // Its dashes are all one sprite, so by all that is drawn.
                    if(counts.getOrDefault(name + " placed", 0) < 12 && fresh(name + " placed", text)){
                        places.add("[" + quote(name) + ", " + x + ", " + y + ", " + rotation + ", " + (selected == null ? "0, 0" : selected.tile.x + ", " + selected.tile.y) + ", " + (selected != null) + ", " + text + "]");
                    }
                }
            }
            show(false, null);
            Draw.reset();
            Draw.scl = scl;
            Draw.z(layer);
            return builds.length() + places.length() == 4 ? null : "\"builds\": " + builds + ", \"places\": " + places;
        }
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
            // A puddle or a fire from the pool drew its random timers when it was freed, and a new one draws them now.
            Groups.updatePooling();
            // The pools must be there first, with the suppliers create() gives them.
            Puddle.create();
            Fire.create();
            Pools.get(Puddle.class, Puddle::create).clear();
            Pools.get(Fire.class, Fire::create).clear();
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
            for(Block b : content.blocks()) if(b instanceof ItemBridge bridge) bridge.lastBuild = null;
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

        /** Whether a step logs nothing that is drawn. */
        boolean plain;
        /** Whether operations run as a client's, which makes effects. */
        boolean seen;
        /** Whether the client has a player, of team sharded. */
        boolean own;
        static StringJoiner alarms;
        static boolean alarmed;
        final StringJoiner shown(){
            return new StringJoiner(", ", "[", "]");
        }

        /** The parts of a client that a world tells what changed: these don't listen. Made without their constructors. */
        static class NoBlocks extends BlockRenderer{
            @Override public void recacheBuilding(BuildingCacheLayer layer, Tile tile){}
            @Override public void invalidateTile(Tile tile){}
            @Override public void updateShadow(Building build){}
            @Override public void updateShadowTile(Tile tile){}
            @Override public void recacheWall(Tile tile){}
            @Override public void removeFloorIndex(Tile tile){}
            @Override public void addFloorIndex(Tile tile){}
            @Override public void removeOverlayIndex(Tile tile){}
            @Override public void addOverlayIndex(Tile tile){}
        }

        static class NoMinimap extends MinimapRenderer{
            @Override public void update(Tile tile){}
        }

        static class NoSound extends mindustry.audio.SoundControl{
            @Override public void addAmbientSource(mindustry.audio.AmbientSource source){}
            @Override public void loop(arc.audio.Sound sound, Position pos, float volume){}
            @Override public void loop(arc.audio.Sound sound, Position pos, float volume, float pitch){}
        }

        interface Body{
            void run() throws Exception;
        }

        static final Map<Effect, String> effectNames = new IdentityHashMap<>();

        /** Runs the body as a client that sees everything would, if this scenario is seen, and logs in out the effects it
         * made and what buildings sounded as they died. The effects are gone after it. */
        void look(StringJoiner out, Body body) throws Exception{
            if(!seen){
                body.run();
                return;
            }
            if(effectNames.isEmpty()) for(Field f : mindustry.content.Fx.class.getFields()) if(f.get(null) instanceof Effect e) effectNames.put(e, f.getName());
            arc.graphics.Camera camera = Core.camera;
            Map<Block, arc.audio.Sound> sounds = new IdentityHashMap<>();
            for(Building b : all()){
                if(sounds.containsKey(b.block)) continue;
                sounds.put(b.block, b.block.destroySound);
                b.block.destroySound = new arc.audio.Sound(){
                    @Override
                    public int at(float x, float y, float pitch, float volume){
                        out.add("[\"destroyed\", " + bits(x) + ", " + bits(y) + ", " + bits(pitch) + ", " + bits(volume) + "]");
                        return 0;
                    }
                };
            }
            View.show(true, null);
            if(!own) player = null;
            View.set(View.view, "enableEffects", true);
            View.set(View.view, "blocks", View.unsafe(NoBlocks.class));
            View.set(View.view, "minimap", View.unsafe(NoMinimap.class));
            View.set(control, "sound", View.unsafe(NoSound.class));
            View.set(View.view, "shakeIntensity", 0f);
            View.set(View.view, "shakeTime", 0f);
            Core.camera = new arc.graphics.Camera();
            Core.camera.width = Core.camera.height = 10000f;
            headless = false;
            alarms = out;
            if(!alarmed) Events.run(EventType.Trigger.teamCoreDamage, () -> alarms.add("[\"teamCoreDamage\"]"));
            alarmed = true;
            try{
                body.run();
            }finally{
                headless = true;
                Core.camera = camera;
                sounds.forEach((block, sound) -> block.destroySound = sound);
                View.show(false, null);
            }
            for(EffectState e : Groups.effect.copy(new Seq<>())){
                out.add("[" + quote(effectNames.get(e.effect)) + ", " + bits(e.x) + ", " + bits(e.y) + ", " + bits(e.rotation) + ", " + (e.color.rgba() & 0xffffffffL) + ", " + bits(e.lifetime) + "]");
                e.remove();
            }
            float shook = (Float)field(View.view, "shakeIntensity");
            if(shook != 0f) out.add("[\"shake\", " + bits(shook) + ", " + bits((Float)field(View.view, "shakeTime")) + "]");
        }

        /** Whether operations run as a client's from here on. Not where anything dies for good: its decal draws from the
         * world's random numbers, which the port's don't. */
        void seen(boolean on){
            seen = on;
            for(Building b : all()) b.wasVisible = on;
            op("seen", "\"on\": " + on);
        }

        /** How many of each item the game's statistics say the cores took. */
        void counted(String... items){
            StringJoiner names = shown(), counts = shown();
            for(String item : items){
                names.add(quote(item));
                counts.add("" + state.stats.coreItemCount.get((Item)named(ContentType.item, item)));
            }
            op("counted", "\"items\": " + names + ", \"out\": " + counts);
        }

        void own(boolean on){
            own = on;
            op("own", "\"on\": " + on);
        }

        /** What the game is: "server", "client", or "local". Nothing is sent, and the server's own part isn't there. */
        void online(String as){
            net = new Net(null){
                @Override public boolean active(){ return !as.equals("local"); }
                @Override public boolean server(){ return as.equals("server"); }
                @Override public boolean client(){ return as.equals("client"); }
                @Override public void send(Object object, boolean reliable){}
            };
            op("online", "\"as\": " + quote(as));
        }

        /** A core's afterDestroyed, as if this team had just broken it. */
        void fallen(int x, int y, Team team) throws Exception{
            CoreBlock.CoreBuild core = (CoreBlock.CoreBuild)build(x, y);
            View.set(core, "lastDamage", team);
            wake();
            core.afterDestroyed();
            settle();
            op("fallen", at(x, y) + ", \"team\": " + team.id);
        }

        /** What lies over a tile, and how many spawns waves have. */
        void overlay(int x, int y){
            op("overlay", at(x, y) + ", \"overlay\": " + quote(world.tile(x, y).overlay().name) + ", \"spawns\": " + spawner.getSpawns().size);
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
            for(Tile tile : world.tiles) if(tile.build instanceof Unloader.UnloaderBuild u && tile.isCenter()) u.possibleBlocks.clear();
            Pools.get(Unloader.ContainerStat.class, Unloader.ContainerStat::new).clear();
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
        void offer(int sx, int sy, int x, int y, String item, int times) throws Exception{
            Building from = build(sx, sy), to = build(x, y);
            Item i = (Item)named(ContentType.item, item);
            StringJoiner results = new StringJoiner(", ", "[", "]"), fx = shown();
            look(fx, () -> {
                for(int n = 0; n < times; n++){
                    boolean accepted = to.acceptItem(from, i);
                    if(accepted) to.handleItem(from, i);
                    results.add(accepted + "");
                }
            });
            op("offer", "\"fx\": " + fx + ", " + "\"sx\": " + sx + ", \"sy\": " + sy + ", " + at(x, y) + ", \"item\": " + quote(item) + ", \"out\": " + results);
        }

        /** What a unit drops into a building: as much of a stack as it takes. */
        void stack(int x, int y, String item, int amount) throws Exception{
            Building b = build(x, y);
            Item i = (Item)named(ContentType.item, item);
            int accepted = b.acceptStack(i, amount, null);
            StringJoiner fx = shown();
            look(fx, () -> {
                if(accepted > 0) b.handleStack(i, accepted, null);
            });
            op("stack", "\"fx\": " + fx + ", " + at(x, y) + ", \"item\": " + quote(item) + ", \"amount\": " + amount + ", \"out\": " + accepted);
        }

        /** What logic's setprop does with an item. */
        void set(int x, int y, String item, double amount){
            build(x, y).setProp(named(ContentType.item, item), amount);
            op("set", at(x, y) + ", \"item\": " + quote(item) + ", \"amount\": " + amount);
        }

        /** What a conduit does: hands a building liquid, if it takes it. */
        void pour(int sx, int sy, int x, int y, String liquid, float amount){
            Building from = build(sx, sy), to = build(x, y);
            Liquid l = (Liquid)named(ContentType.liquid, liquid);
            boolean accepted = to.acceptLiquid(from, l);
            if(accepted) to.handleLiquid(from, l, amount);
            op("pour", "\"sx\": " + sx + ", \"sy\": " + sy + ", " + at(x, y) + ", \"liquid\": " + quote(liquid) + ", \"amount\": " + bits(amount) + ", \"out\": " + accepted);
        }

        /** What a building does as an unloader takes one of its items. */
        void taken(int x, int y, String item){
            build(x, y).itemTaken((Item)named(ContentType.item, item));
            op("taken", at(x, y) + ", \"item\": " + quote(item));
        }

        /** A player with a building's configuration open taps another. */
        void tap(int x, int y, int ox, int oy){
            boolean result = build(x, y).onConfigureBuildTapped(build(ox, oy));
            op("tap", at(x, y) + ", \"ox\": " + ox + ", \"oy\": " + oy + ", \"out\": " + result);
        }

        /** The player who controls a router, once one does. */
        Player pilot;

        /** A player takes a router, or has it, and aims at a point, shooting or not. */
        void steer(int x, int y, float tx, float ty, boolean shoot){
            if(pilot == null){
                pilot = Player.create();
                pilot.team(Team.sharded);
            }
            var router = (mindustry.world.blocks.ControlBlock)build(x, y);
            Unit unit = router.unit();
            pilot.unit(unit);
            unit.aim(tx, ty);
            unit.isShooting(shoot);
            op("steer", at(x, y) + ", \"tx\": " + bits(tx) + ", \"ty\": " + bits(ty) + ", \"shoot\": " + shoot + ", \"out\": [" + router.isControlled() + ", " + router.canControl() + ", "
                + router.shouldAutoTarget() + "]");
        }

        /** The unit of a router: its health, ammo, team, and where it is and aims. */
        void steered(int x, int y){
            Unit unit = ((mindustry.world.blocks.ControlBlock)build(x, y)).unit();
            op("steered", at(x, y) + ", \"out\": [" + bits(unit.health) + ", " + bits(((mindustry.gen.BlockUnitc)unit).ammo()) + ", " + unit.team.id + ", " + bits(unit.x) + ", " + bits(unit.y) + ", " + bits(unit.aimX) + ", " + bits(unit.aimY) + "]");
        }

        void letGo(){
            pilot.clearUnit();
            op("letGo", "\"y\": 0");
        }

        /** What a building does once a player placed it. */
        void placed(int x, int y){
            build(x, y).playerPlaced(null);
            op("placed", at(x, y));
        }

        void command(int x, int y, float tx, float ty){
            build(x, y).onCommand(new Vec2(tx, ty));
            op("command", at(x, y) + ", \"tx\": " + bits(tx) + ", \"ty\": " + bits(ty));
        }

        /** A mass driver's bolt lands: how many of each item, by id, and what it couldn't take. */
        void receive(int x, int y, int... amounts){
            MassDriver.DriverBulletData data = new MassDriver.DriverBulletData();
            System.arraycopy(amounts, 0, data.items, 0, amounts.length);
            ((MassDriver.MassDriverBuild)build(x, y)).handlePayload(Bullet.create(), data);
            op("receive", at(x, y) + ", \"items\": " + Arrays.toString(amounts) + ", \"out\": " + Arrays.toString(Arrays.copyOf(data.items, amounts.length)));
        }

        /** Plays in a sector, whose info counts what the cores take and give. */
        void campaign(int sector){
            Sector current = mindustry.content.Planets.serpulo.sectors.get(sector);
            current.info = new SectorInfo();
            state.rules.sector = current;
            op("campaign", "\"sector\": " + sector);
        }

        /** What the sector's cores took less what they gave, by item id. */
        void coreDeltas() throws Exception{
            op("coreDeltas", "\"out\": " + Arrays.toString((int[])field(state.rules.sector.info, "coreDeltas")));
        }

        /** What a unit that sets a building down tells it. */
        void dropped(int x, int y) throws Exception{
            build(x, y).dropped();
            op("dropped", at(x, y) + ", \"builds\": " + sample());
        }

        /** What a building answers about itself, and its config. */
        void ask(int x, int y) throws Exception{
            Building b = build(x, y);
            Object config = b.config();
            String text = config instanceof Point2 p ? "[" + p.x + ", " + p.y + "]" : config == null ? quote("null") : value(config);
            op("ask", at(x, y) + ", \"out\": [" + b.allowDeposit() + ", " + b.canPickup() + ", " + b.canUnload() + ", " + b.isCommandable() + ", "
                + b.shouldConsume() + ", " + b.explosionItemCap() + ", " + text + "]");
        }

        /** A new building over old ones: it hears which ones it replaced. */
        void overwrote(int x, int y, int... others){
            Seq<Building> previous = new Seq<>();
            for(int i = 0; i < others.length; i += 2) previous.add(build(others[i], others[i + 1]));
            build(x, y).overwrote(previous);
            op("overwrote", at(x, y) + ", \"others\": " + Arrays.toString(others));
        }

        /** What a unit takes out of a building. */
        void unstack(int x, int y, String item, int amount){
            int removed = build(x, y).removeStack((Item)named(ContentType.item, item), amount);
            op("unstack", at(x, y) + ", \"item\": " + quote(item) + ", \"amount\": " + amount + ", \"out\": " + removed);
        }

        /** What a block becomes among the plans around it: runs of belts that cross and turn, some of them built. */
        void swaps(java.util.Random rand, int cases, String... palette){
            StringJoiner out = new StringJoiner(",\n", "[", "]");
            // Upstream has no duct junction to put in a duct's place, so a duct here gets the harness's.
            Duct duct = (Duct)block("duct");
            Block none = duct.junctionReplacement;
            duct.junctionReplacement = block("duct-junction");
            state.rules.revealedBlocks.add(block("duct-junction"));
            for(int i = 0; i < cases; i++){
                Block block = block(palette[rand.nextInt(palette.length)]);
                int x = rand.nextInt(world.width()), y = rand.nextInt(world.height()), rot = rand.nextInt(4);
                Seq<mindustry.entities.units.BuildPlan> plans = new Seq<>();
                StringJoiner list = new StringJoiner(", ", "[", "]");
                for(int j = 0; j < 4; j++){
                    int side = j == 0 ? rot : j == 1 ? rot + 2 : rand.nextInt(4), far = j < 2 && rand.nextInt(8) > 0 ? 1 : rand.nextInt(3);
                    if(rand.nextInt(7) == 0) continue;
                    var plan = new mindustry.entities.units.BuildPlan(x + Geometry.d4x(side) * far, y + Geometry.d4y(side) * far, rand.nextInt(4), block(palette[rand.nextInt(palette.length)]));
                    plans.add(plan);
                    list.add("[" + quote(plan.block.name) + ", " + plan.x + ", " + plan.y + ", " + plan.rotation + "]");
                }
                Block swapped = block.getReplacement(new mindustry.entities.units.BuildPlan(x, y, rot, block), plans);
                out.add("[" + quote(block.name) + ", " + x + ", " + y + ", " + rot + ", " + list + ", " + quote(swapped.name) + "]");
            }
            duct.junctionReplacement = none;
            op("swaps", "\"cases\": " + out);
        }

        /** Which blocks may take the place of which, a row of digits for each, and what the blocks' init makes of them. */
        void pairs(String... names){
            StringJoiner rows = new StringJoiner(", ", "[", "]"), made = new StringJoiner(", ", "[", "]");
            for(String a : names){
                StringBuilder row = new StringBuilder();
                for(String b : names) row.append(block(a).canReplace(block(b)) ? '1' : '0');
                rows.add(quote(row.toString()));
                Block block = block(a);
                made.add("[" + bits(block.clipSize) + ", " + bits(block.lightRadius) + ", " + block.fogRadius + ", " + block.emitLight + ", " + block.isAccessible() + ", " + block.outputsItems() + "]");
            }
            op("pairs", "\"names\": [" + String.join(", ", Arrays.stream(names).map(VectorsDistribution::quote).toArray(String[]::new)) + "], \"rows\": " + rows + ", \"made\": " + made);
        }

        /** Which of the world's buildings a bridge may link to, with the look back at a link that is there and without. */
        void links(){
            StringJoiner rows = new StringJoiner(",\n", "[", "]");
            for(Tile tile : world.tiles) if(tile.build != null && tile.isCenter() && tile.block() instanceof ItemBridge bridge){
                StringBuilder row = new StringBuilder();
                for(Tile other : world.tiles) if(other.build != null && other.isCenter()) row.append((bridge.linkValid(tile, other) ? 1 : 0) + (bridge.linkValid(tile, other, false) ? 2 : 0));
                rows.add("[" + tile.x + ", " + tile.y + ", " + quote(row.toString()) + "]");
            }
            op("links", "\"rows\": " + rows);
        }

        /** The color of every building on the minimap, for the blocks that choose one. */
        void colors(){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(Tile tile : world.tiles) if(tile.build != null && tile.isCenter() && View.mine(tile.block())) out.add("" + tile.block().minimapColor(tile));
            op("colors", "\"out\": " + out);
        }

        /** How far a bridge reaches from a place, by its own range and by another. */
        void reach(String name, int around, int base){
            ItemBridge bridge = (ItemBridge)block(name);
            StringBuilder out = new StringBuilder();
            for(int dx = -around; dx <= around; dx++) for(int dy = -around; dy <= around; dy++){
                out.append((bridge.positionsValid(20, 21, 20 + dx, 21 + dy) ? 1 : 0) + (bridge.positionsValid(20, 21, 20 + dx, 21 + dy, base) ? 2 : 0));
            }
            op("reach", "\"block\": " + quote(name) + ", \"around\": " + around + ", \"base\": " + base + ", \"out\": " + quote(out.toString()));
        }

        /** The same of a duct bridge. */
        void reachAhead(String name, int around){
            DirectionBridge bridge = (DirectionBridge)block(name);
            StringBuilder out = new StringBuilder();
            for(int dx = -around; dx <= around; dx++) for(int dy = -around; dy <= around; dy++) out.append(bridge.positionsValid(20, 21, 20 + dx, 21 + dy) ? 1 : 0);
            op("reach", "\"block\": " + quote(name) + ", \"around\": " + around + ", \"out\": " + quote(out.toString()));
        }

        /** The points a dragged path keeps, and what its plans are set to. */
        void path(String name, int rotation, int... at) throws Exception{
            Block block = block(name);
            Seq<Point2> points = new Seq<>();
            for(int i = 0; i < at.length; i += 2) points.add(new Point2(at[i], at[i + 1]));
            // On the block's own planet, or it can't be placed and only the path's ends are kept.
            state.rules.planet = (name.startsWith("duct") || name.startsWith("reinforced")) ? mindustry.content.Planets.erekir : mindustry.content.Planets.serpulo;
            // As the player's, of team sharded.
            View.show(true, null);
            block.changePlacementPath(points, rotation, false);
            Seq<mindustry.entities.units.BuildPlan> plans = new Seq<>();
            for(Point2 p : points) plans.add(new mindustry.entities.units.BuildPlan(p.x, p.y, rotation, block));
            block.handlePlacementLine(plans);
            View.show(false, null);
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(var plan : plans) out.add("[" + plan.x + ", " + plan.y + ", " + quote(plan.block.name) + ", " + (plan.config instanceof Point2 p ? "[" + p.x + ", " + p.y + "]" : quote("none")) + "]");
            op("path", "\"block\": " + quote(name) + ", \"rot\": " + rotation + ", \"points\": " + Arrays.toString(at) + ", \"out\": " + out);
        }

        /** Where the cores can go, and which can be broken: a digit for each tile. */
        void cores(int team, String... names){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(String name : names){
                StringBuilder row = new StringBuilder();
                for(Tile tile : world.tiles) row.append((block(name).canPlaceOn(tile, Team.get(team), 0) ? 1 : 0) + (tile.build != null && block(name).canBreak(tile) ? 2 : 0));
                out.add(quote(row.toString()));
            }
            op("cores", "\"team\": " + team + ", \"names\": [" + String.join(", ", Arrays.stream(names).map(VectorsDistribution::quote).toArray(String[]::new)) + "], \"out\": " + out);
        }

        /** A unit begins to build this here. */
        void begin(String name, int x, int y, int rotation, Team team) throws Exception{
            wake();
            StringJoiner fx = shown();
            look(fx, () -> Build.beginPlace(null, block(name), team, x, y, rotation, null));
            settle();
            op("begin", "\"fx\": " + fx + ", \"block\": " + quote(name) + ", " + at(x, y) + ", \"rot\": " + rotation + ", \"team\": " + team.id + ", \"builds\": " + sample());
        }

        /** Units that stand on a building at offsets from its middle, how each then moves. */
        void ride(int x, int y, String type, float... offsets) throws Exception{
            StringJoiner out = new StringJoiner(", ", "[", "]"), at = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < offsets.length; i += 2){
                Building b = build(x, y);
                Unit unit = ((UnitType)named(ContentType.unit, type)).create(Team.sharded);
                unit.set(b.x + offsets[i], b.y + offsets[i + 1]);
                b.unitOn(unit);
                b.unitOn(unit);
                at.add("" + bits(offsets[i])).add("" + bits(offsets[i + 1]));
                out.add("" + bits(unit.vel.x)).add("" + bits(unit.vel.y));
            }
            op("ride", at(x, y) + ", \"unit\": " + quote(type) + ", \"offsets\": " + at + ", \"out\": " + out);
        }

        /** The unit a router is. */
        void being(int x, int y){
            Router.RouterBuild b = (Router.RouterBuild)build(x, y);
            Unit unit = b.unit();
            op("being", at(x, y) + ", \"out\": [" + quote(unit.type.name) + ", " + unit.team.id + ", " + (unit == b.unit()) + ", " + b.canControl() + ", " + b.isControlled() + ", "
                + (((BlockUnitc)unit).tile() == b) + ", " + b.shouldAutoTarget() + "]");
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

        /** The bolts in flight. */
        void bolts(){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(Bullet b : Groups.bullet){
                out.add("[" + bits(b.x) + ", " + bits(b.y) + ", " + bits(b.vel.x) + ", " + bits(b.vel.y) + ", " + bits(b.rotation()) + ", " + bits(b.lifetime) + ", " + bits(b.time) + ", " + bits(b.damage) + ", " + b.team.id + "]");
            }
            op("bolts", "\"out\": " + out);
        }

        /** What logic reads of a building that isn't a number: content, or nothing. */
        void senseObject(int x, int y, LAccess... sensors){
            StringJoiner names = new StringJoiner(", ", "[", "]"), values = new StringJoiner(", ", "[", "]");
            for(LAccess sensor : sensors){
                names.add(quote(sensor.name()));
                Object read = build(x, y).senseObject(sensor);
                values.add(quote(read instanceof MappableContent c ? c.name : read == Senseable.noSensed ? "none" : read + ""));
            }
            op("senseObject", at(x, y) + ", \"sensors\": " + names + ", \"out\": " + values);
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
            StringJoiner samples = new StringJoiner(",\n", "[\n", "\n]"), fx = shown();
            for(int i = 1; i <= n; i++){
                tick++;
                state.tick += delta;
                state.updateId++;
                look(fx, () -> {
                    Time.update();
                    updateEntities();
                });
                if(i % every == 0 || i == n) samples.add("{\"tick\": " + tick + ", \"builds\": " + sample() + "}");
            }
            op("step", "\"fx\": " + fx + ", \"n\": " + n + ", \"every\": " + every + ", \"delta\": " + bits(delta) + ", \"samples\": " + samples);
            if(plain) op("random", "\"state\": " + quote(Long.toHexString(Mathf.rand.getState(0))));
            String draws = plain ? null : View.draws(this);
            if(draws != null) op("draws", draws);
        }

        /** The buildings that update, in Groups.build's order, then the rest (a container, a sorter, a sleeping belt) by tile. */
        static Seq<Building> all(){
            Seq<Building> out = new Seq<>();
            for(Building b : Groups.build) out.add(b);
            for(Tile tile : world.tiles) if(tile.build != null && tile.isCenter() && !tile.build.isAdded()) out.add(tile.build);
            return out;
        }

        String sample() throws Exception{
            StringJoiner builds = new StringJoiner(", ", "[", "]");
            for(Building b : all()){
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

        /** The map's own: a floor, an overlay or a block no one builds. */
        void terrain(int x, int y, String kind, String name){
            Tile tile = world.tile(x, y);
            switch(kind){
                case "floor" -> tile.setFloor((mindustry.world.blocks.environment.Floor)block(name));
                case "overlay" -> tile.setOverlay(block(name));
                default -> tile.setBlock(block(name));
            }
            op("terrain", at(x, y) + ", \"kind\": " + quote(kind) + ", \"name\": " + quote(name));
        }

        void health(int x, int y, float health){
            build(x, y).health = health;
            op("health", at(x, y) + ", \"health\": " + bits(health));
        }

        /** An attack while no one plays the sector, what it leaves and what the team may rebuild. */
        void sectorDamage(float fraction) throws Exception{
            wake();
            mindustry.maps.SectorDamage.apply(fraction);
            settle();
            StringJoiner plans = shown();
            for(mindustry.game.Teams.BlockPlan plan : state.rules.defaultTeam.data().plans){
                plans.add("[" + plan.x + ", " + plan.y + ", " + plan.rotation + ", " + quote(plan.block.name) + "]");
            }
            op("sectorDamage", "\"fraction\": " + bits(fraction) + ", \"plans\": " + plans + ", \"builds\": " + sample());
        }

        /** A blow from a team: a building it breaks is gone, or a captured core the team's. */
        void hit(int x, int y, Team team, float amount) throws Exception{
            wake();
            StringJoiner fx = shown();
            look(fx, () -> build(x, y).damage(team, amount));
            settle();
            op("hit", "\"fx\": " + fx + ", " + at(x, y) + ", \"team\": " + (team == null ? -1 : team.id) + ", \"amount\": " + bits(amount));
        }

        /** What a core draws at points of its launch and landing, where the camera goes, and the dust it throws up. */
        void launch(int x, int y) throws Exception{
            CoreBlock.CoreBuild core = (CoreBlock.CoreBuild)build(x, y);
            arc.graphics.Camera camera = Core.camera;
            arc.assets.AssetManager assets = Core.assets;
            float scl = Draw.scl, layer = Draw.z(), duration = core.launchDuration();
            View.show(true, null);
            Core.camera = new arc.graphics.Camera();
            Core.camera.width = 480f;
            Core.camera.height = 270f;
            Core.assets = new arc.assets.AssetManager(){
                @Override
                @SuppressWarnings("unchecked")
                public synchronized <T> T get(String name, Class<T> type){
                    return (T)new View.Tex(name, 256, 256);
                }
            };
            View.set(View.view, "launchAnimator", core);
            StringJoiner shows = new StringJoiner(",\n", "[", "]"), timers = shown(), fx = shown();
            int[] colors = {0, 0xffffff80, 0x4a6b8cff};
            for(int i = 0; i < 16; i++){
                boolean launching = i % 2 == 0;
                // From the start to the end, and close to either.
                float time = new float[]{1f, 0.98f, 0.93f, 0.8f, 0.55f, 0.3f, 0.12f, 0.02f}[i / 2] * duration, display = 1.5f + i % 3 * 1.25f, seed = i * 0.0625f;
                View.set(View.view, "launching", launching);
                View.set(View.view, "landTime", time);
                View.set(View.view, "camerascale", display);
                View.set(core, "cloudSeed", seed);
                state.rules.cloudColor.set(colors[i % 3]);
                Core.camera.position.set(x * 8f - 5f, y * 8f + 11f);
                String drawn = View.drawn(core::drawLaunch);
                float zoom = core.zoomLaunch();
                shows.add("[" + launching + ", " + bits(time) + ", " + bits(display) + ", " + bits(seed) + ", " + (colors[i % 3] & 0xffffffffL) + ", " + bits(zoom)
                    + ", " + bits(Core.camera.position.x) + ", " + bits(Core.camera.position.y) + ", " + drawn + "]");
            }
            View.set(View.view, "launching", false);
            Time.delta = 1.3f;
            // The dust has the floor's color.
            Color floor = mindustry.content.Blocks.stone.mapColor, was = floor.cpy();
            floor.set(0x4a5a6cff);
            for(float time = duration; time > 0f; time -= 4f){
                View.set(View.view, "landTime", time);
                look(fx, () -> {
                    renderer = View.view;
                    core.updateLaunch();
                });
                renderer = View.view;
                timers.add(bits(((Float)field(core, "landParticleTimer"))));
            }
            Time.delta = 1f;
            floor.set(was);
            state.rules.cloudColor.set(0);
            View.set(View.view, "launchAnimator", null);
            Core.camera = camera;
            Core.assets = assets;
            View.show(false, null);
            Draw.reset();
            Draw.scl = scl;
            Draw.z(layer);
            op("launch", "\"fx\": " + fx + ", " + at(x, y) + ", \"shows\": " + shows + ", \"timers\": " + timers);
        }

        /** The belts look at their neighbors as a client's do, and power is short; then what every building draws. */
        void client() throws Exception{
            View.show(true, null);
            headless = false;
            for(Building b : all()){
                if(b instanceof StackConveyor.StackConveyorBuild) b.onProximityUpdate();
                if(b.power != null) b.power.status = 0.4f;
            }
            headless = true;
            View.show(false, null);
            op("client", "\"status\": " + bits(0.4f));
            View.every = true;
            op("draws", View.draws(this));
            View.every = false;
        }

        /** Whether blocks' sprites are square, which a client reads off their map color: belts reach under one that isn't. */
        void square(boolean square, String... blocks){
            StringJoiner names = new StringJoiner(", ", "[", "]");
            for(String b : blocks){
                block(b).squareSprite = square;
                names.add(quote(b));
            }
            op("square", "\"value\": " + square + ", \"blocks\": " + names);
        }

        /** Each building's bytes read into a new building of its block and written again. */
        /** What a building becomes from an older save: its bytes, and then made-up ones, read as each earlier revision. */
        void readOld(){
            StringJoiner builds = new StringJoiner(",\n", "[", "]");
            for(Building b : all()) for(int revision = 0; revision < b.version(); revision++){
                ByteArrayOutputStream stream = new ByteArrayOutputStream();
                b.writeAll(new Writes(new DataOutputStream(stream)));
                for(int i = 0; i < 9000; i++) stream.write(i * i * 7 + i * 3 & 0x3f);
                Building other = b.block.newBuilding().create(b.block, b.team);
                other.tile = b.tile;
                String read;
                try{
                    other.readAll(new Reads(new DataInputStream(new ByteArrayInputStream(stream.toByteArray()))), (byte)revision);
                    read = bytes(other);
                }catch(RuntimeException e){
                    read = "fails";
                }
                builds.add("[" + b.tile.x + ", " + b.tile.y + ", " + revision + ", " + quote(read) + "]");
            }
            op("readOld", "\"out\": " + builds);
        }

        void reread(){
            StringJoiner builds = new StringJoiner(", ", "[", "]");
            for(Building b : all()){
                ByteArrayOutputStream stream = new ByteArrayOutputStream();
                b.writeAll(new Writes(new DataOutputStream(stream)));
                Building other = b.block.newBuilding().create(b.block, b.team);
                other.tile = b.tile;
                other.readAll(new Reads(new DataInputStream(new ByteArrayInputStream(stream.toByteArray()))), b.version());
                builds.add("[" + b.version() + ", " + quote(bytes(other)) + "]");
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
        String[] itemBridge = {"time", "timeSpeed", "wasMoved", "moved", "hadValidLink", "transportCounter", "efficiency", "incoming", "cdump", "warmup"};
        s.watch("bridge-conveyor", itemBridge).watch("phase-conveyor", itemBridge);
        s.watch("duct-bridge", "progress", "lastLink", "occupied").watch("reinforced-bridge-conduit", "lastLink", "occupied");
        String[] core = {"storageCapacity", "noEffect", "iframes", "thrusterTime"};
        for(String b : new String[]{"core-shard", "core-foundation", "core-bastion"}) s.watch(b, core);
        s.watch("unloader", "unloadTimer", "rotations", "possibleBlocks").watch("duct-unloader", "unloadTimer");
        for(String b : new String[]{"container", "vault", "reinforced-container"}) s.watch(b, "linkedCore");
        for(String b : new String[]{"router", "distributor"}) s.watch(b, "lastItem", "lastInput", "time", "cdump");
        for(String b : new String[]{"duct", "armored-duct"}){
            s.watch(b, "progress", "current", "blendbits", "xscl", "yscl", "blending", "next", "prev", "nextc", "capped", "backCapped");
        }
        for(String b : new String[]{"duct-router", "overflow-duct", "underflow-duct"}) s.watch(b, "progress", "current", "cdump");
        for(String b : new String[]{"plastanium-conveyor", "surge-conveyor"}) s.watch(b, "state", "blendprox", "lastItem", "efficiency", "cdump");
        s.watch("duct-junction", "times");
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
        s.seen(true);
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
        String[] ducts = {"duct", "duct", "duct", "armored-duct", "duct-router", "overflow-duct", "underflow-duct", "duct-junction", "item-source", "item-void", "surge-conveyor",
            "surge-router", "router", "conveyor"};
        for(int seed = 1; seed <= 4; seed++) out.add(random("random belts " + seed, seed, 8, belts));
        for(int seed = 1; seed <= 4; seed++) out.add(random("random ducts " + seed, 100 + seed, 8, ducts));
        String[] splits = {"duct", "duct", "overflow-duct", "overflow-duct", "underflow-duct", "underflow-duct", "duct-router", "duct-router", "item-source", "item-void", "item-void"};
        for(int seed = 1; seed <= 2; seed++) out.add(random("random splits " + seed, 700 + seed, 7, splits));
        String[] sorts = {"conveyor", "conveyor", "sorter", "sorter", "inverted-sorter", "overflow-gate", "underflow-gate", "item-source", "item-source", "item-void"};
        for(int seed = 1; seed <= 2; seed++) out.add(random("random sorts " + seed, 720 + seed, 7, sorts));
        String[] stacks = {"plastanium-conveyor", "plastanium-conveyor", "surge-conveyor", "surge-conveyor", "surge-router", "item-source", "duct", "item-void"};
        for(int seed = 1; seed <= 2; seed++) out.add(random("random stacks " + seed, 740 + seed, 7, stacks));

        // Overflow and underflow ducts, sorters and gates with every way out open, then one closed after another.
        s = start("ways out", 40, 30);
        String[] splitters = {"overflow-duct", "underflow-duct", "sorter", "inverted-sorter", "overflow-gate", "underflow-gate", "duct-router"};
        for(int i = 0; i < splitters.length; i++){
            int x = 4 + i * 5, y = 6;
            boolean ducts2 = splitters[i].contains("duct");
            for(int d = 0; d < 3; d++) s.place(ducts2 ? "duct" : "conveyor", x + Geometry.d4x(d), y + Geometry.d4y(d), d);
            s.place(splitters[i], x, y, 1);
            s.place("item-source", x, y - 1, 0);
            s.config(x, y - 1, content.item("copper"));
            for(int d = 0; d < 3; d++) s.place("item-void", x + Geometry.d4x(d) * 2, y + Geometry.d4y(d) * 2, 0);
            if(splitters[i].contains("sorter")) s.config(x, y, content.item(i == 2 ? "lead" : "copper"));
        }
        s.step(60, 3, 1f);
        for(int gone = 0; gone < 3; gone++){
            for(int i = 0; i < splitters.length; i++){
                int x = 4 + i * 5;
                s.unstack(x, 6, "lead", 1);
                s.unstack(x, 6, "copper", 1);
                int d = (gone + 1) % 3; // ahead, then left, then right
                s.remove(x + Geometry.d4x(d), 6 + Geometry.d4y(d));
                s.offer(x, 5, x, 6, "copper", 2);
            }
            s.step(40, 4, 1.4f);
        }
        // With nowhere to go each holds what it has, until that is taken.
        for(int i = 0; i < splitters.length; i++) s.unstack(4 + i * 5, 6, "copper", 1);
        s.step(8, 1, 1f);
        s.place("duct", 35, 6, 0);
        s.unstack(34, 6, "copper", 1);
        s.step(8, 1, 1f);
        // Logic empties a conveyor of one item and leaves the other.
        s.place("conveyor", 6, 20, 0);
        s.stack(6, 20, "lead", 1);
        s.stack(6, 20, "copper", 2);
        s.set(6, 20, "copper", 0);
        s.set(6, 20, "titanium", -1);
        s.step(4, 2, 1f);
        s.reread();
        out.add(s.end());

        // Stack conveyors joined, cut and turned, which changes what each end does, and handed items by themselves.
        s = start("stack conveyors joined", 30, 24);
        for(String name : new String[]{"plastanium-conveyor", "surge-conveyor"}){
            int y = name.startsWith("p") ? 5 : 15;
            s.place("item-source", 3, y, 0);
            s.config(3, y, content.item("copper"));
            for(int x = 4; x < 9; x++) s.place(name, x, y, 0);
            for(int x = 10; x < 14; x++) s.place(name, x, y, 0);
            s.seen(true);
        s.step(20, 4, 1f);
            s.place(name, 9, y, 0);
            s.step(40, 4, 1f);
            s.place(name, 14, y, 1);
            s.place(name, 14, y + 1, 1);
            s.place("item-void", 14, y + 2, 0);
            s.step(60, 6, 1f);
            s.offer(6, y, 6, y, "copper", 3);
            s.offer(6, y, 6, y, "lead", 2);
            s.offer(14, y + 1, 14, y + 1, "lead", 12);
            s.remove(7, y);
            s.step(20, 4, 1f);
            s.place(name, 7, y, 2);
            s.step(20, 4, 1f);
            s.place(name, 7, y, 0);
            s.place(name, 7, y + 1, 3);
            s.step(40, 4, 1.5f);
        }
        s.reread();
        out.add(s.end());
        // Beside blocks whose sprites aren't square, which only shows in what is drawn.
        for(long seed = 1; seed <= 3; seed++){
            java.util.Random rand = new java.util.Random(seed + 900);
            s = start("round neighbors " + seed, 14, 14);
            String[] round = {"router", "duct-router", "junction", "surge-router", "item-source"};
            s.square(false, round);
            String[] lines = seed == 1 ? new String[]{"conveyor", "titanium-conveyor", "armored-conveyor"} : seed == 2 ? new String[]{"duct", "armored-duct"} : new String[]{"plastanium-conveyor", "surge-conveyor"};
            for(int i = 0; i < 150; i++){
                int x = rand.nextInt(12) + 1, y = rand.nextInt(12) + 1;
                if(world.build(x, y) != null) continue;
                String name = rand.nextInt(5) < 3 ? lines[rand.nextInt(lines.length)] : round[rand.nextInt(round.length)];
                s.place(name, x, y, rand.nextInt(4));
                if(name.equals("item-source")) s.config(x, y, content.item(rand.nextInt(4)));
            }
            s.step(3, 3, 1f);
            // Some sped up, whose frames run faster.
            Seq<Building> sped = Scenario.all();
            for(int i = 0; i < sped.size; i += 3) s.boost(sped.get(i).tile.x, sped.get(i).tile.y, 2.5f, 600f);
            s.step(5, 5, 1f);
            s.client();
            s.step(40, 20, 1f);
            s.square(true, round);
            out.add(s.end());
        }
        // Stack conveyors each way, that load from every side and unload into the front.
        s = start("round neighbors of stacks", 16, 16);
        s.square(false, "router");
        for(int r = 0; r < 4; r++){
            Point2 d = Geometry.d4[r], side = Geometry.d4[(r + 1) % 4];
            int x = r % 2 * 8 + 3, y = r / 2 * 8 + 3;
            for(int i = -1; i <= 1; i++) s.place(r < 2 ? "plastanium-conveyor" : "surge-conveyor", x + d.x * i, y + d.y * i, r);
            s.place("router", x + d.x * 2, y + d.y * 2, 0);
            s.place("router", x - d.x * 2, y - d.y * 2, 0);
            s.place("router", x - d.x + side.x, y - d.y + side.y, 0);
            s.place("router", x - d.x - side.x, y - d.y - side.y, 0);
        }
        s.step(3, 3, 1f);
        s.client();
        s.square(true, "router");
        out.add(s.end());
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
            for(int i = 0; i < 24; i++){
                int x = 1 + rand.nextInt(size), y = 1 + rand.nextInt(size);
                if(world.build(x, y) != null){
                    poke(s, rand, x, y);
                    s.ask(x, y);
                }
                if(i % 8 == 7) s.step(3, 3, 1f);
            }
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

    /** Something a unit, a neighbor, an overdrive projector or logic does to a building. */
    static void poke(Scenario s, java.util.Random rand, int x, int y) throws Exception{
        Building b = world.build(x, y);
        String item = mixed[rand.nextInt(mixed.length)];
        // Half the time an item it already holds.
        if(b.items != null && b.items.any() && rand.nextBoolean()) item = b.items.first().name;
        int amount = 1 + rand.nextInt(12);
        if(b instanceof StorageBlock.StorageBuild) amount *= 40;
        switch(rand.nextInt(b instanceof ItemBridge.ItemBridgeBuild ? 12 : 9)){
            case 0, 1 -> s.stack(x, y, item, amount);
            case 2 -> s.unstack(x, y, item, amount);
            case 3 -> s.enabled(x, y, rand.nextInt(3) != 0);
            case 4 -> s.boost(x, y, 1f + rand.nextInt(4) / 2f, 5f + rand.nextInt(40));
            case 5 -> {
                if(b.items != null) s.set(x, y, item, rand.nextInt(6));
            }
            case 8 -> {
                if(rand.nextInt(4) == 0) s.team(b.tile.x, b.tile.y, b.team == Team.sharded ? Team.crux : Team.sharded);
                Building from = world.build(x, y) == null ? null : world.build(x, y).nearby(rand.nextInt(4));
                if(from != null && world.build(x, y).liquids != null){
                    s.pour(from.tileX(), from.tileY(), x, y, rand.nextInt(3) == 0 ? "cryofluid" : "water", rand.nextInt(30) / 10f);
                }
            }
            case 9, 10 -> {
                int d = rand.nextInt(4), reach = 1 + rand.nextInt(4);
                Building other = world.build(x + Geometry.d4x(d) * reach, y + Geometry.d4y(d) * reach);
                if(other != null) s.tap(x, y, other.tileX(), other.tileY());
            }
            case 11 -> s.placed(x, y);
            default -> {
                Building from = b.nearby(rand.nextInt(4));
                if(from != null) s.offer(from.tileX(), from.tileY(), x, y, item, 1 + rand.nextInt(3));
            }
        }
    }

    static void one(Scenario s, java.util.Random rand, int x, int y, String... blocks){
        String b = blocks[rand.nextInt(blocks.length)];
        s.place(b, x, y, block(b).rotate ? rand.nextInt(4) : 0);
        if(block(b) instanceof ItemBridge){
            int d = rand.nextInt(4), reach = 1 + rand.nextInt(4);
            s.config(x, y, rand.nextBoolean() ? new Point2(Geometry.d4x(d) * reach, Geometry.d4y(d) * reach) : Point2.pack(x + Geometry.d4x(d) * reach, y + Geometry.d4y(d) * reach));
            if(rand.nextBoolean()) s.placed(x, y);
            return;
        }
        if(b.equals("liquid-source")){
            s.config(x, y, rand.nextInt(6) == 0 ? null : content.liquid(rand.nextInt(3) == 0 ? "cryofluid" : "water"));
            return;
        }
        if(b.equals("item-source") || (block(b).configurable && rand.nextBoolean())){
            s.config(x, y, content.item(mixed[rand.nextInt(mixed.length)]));
        }
    }

    static List<String> bridges() throws Exception{
        List<String> out = new ArrayList<>();
        Scenario s;
        // Buffered and phase bridges in chains, with a side input, relinked, and cut.
        s = start("item bridges", 40, 20);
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
        // Loads that land in a mass driver, up to and past the most it holds, and links at and past its range.
        s = start("mass driver loads and range", 90, 40);
        s.watch("mass-driver", "rotation", "reloadCounter", "state", "waitingShooters", "efficiency", "cdump");
        s.cheat(Team.sharded);
        s.place("mass-driver", 10, 10, 0);
        s.place("mass-driver", 65, 10, 0);
        s.place("mass-driver", 66, 20, 0);
        s.place("mass-driver", 30, 20, 0, Team.crux);
        s.config(10, 10, new Point2(55, 0));
        s.accepts(10, 10, "item", "copper");
        s.config(10, 10, new Point2(56, 10));
        s.accepts(10, 10, "item", "copper");
        s.config(10, 10, new Point2(20, 10));
        s.accepts(10, 10, "item", "copper");
        // Placing one with the second's settings open: near and far, in line and not, and out of its reach.
        View.placing(s, "mass-driver", Scenario.build(65, 10), new int[][]{{65, 15}, {58, 10}, {44, 22}, {68, 30}, {66, 11}, {5, 10}});
        s.tap(10, 10, 66, 20);
        s.tap(10, 10, 30, 20);
        s.tap(10, 10, 65, 10);
        s.step(5, 1, 1f);
        s.tap(10, 10, 65, 10);
        s.tap(10, 10, 65, 10);
        s.tap(10, 10, 10, 10);
        s.receive(65, 10, 40, 0, 30, 50);
        s.step(20, 5, 1f);
        s.receive(65, 10, 0, 60, 100, 7, 9);
        s.step(20, 5, 1.3f);
        s.receive(65, 10, 1, 2, 3);
        s.boost(65, 10, 2f, 100f);
        s.step(250, 25, 1f);
        // A driver with exactly the least it shoots, one below and one above, into one that is off, then on and nearly full.
        for(int i = 0; i < 3; i++){
            s.place("mass-driver", 20 + i * 8, 34, 0);
            s.items(20 + i * 8, 34, "copper", 9 + i);
            s.config(20 + i * 8, 34, Point2.pack(65, 10));
        }
        s.enabled(65, 10, false);
        s.unstack(65, 10, "copper", 1000);
        s.unstack(65, 10, "lead", 1000);
        s.unstack(65, 10, "graphite", 1000);
        s.step(10, 1, 1f);
        for(int i = 0; i < 3; i++) s.enabled(20 + i * 8, 34, false);
        s.enabled(65, 10, true);
        s.step(8, 1, 1f);
        s.set(65, 10, "sand", 110);
        s.step(4, 1, 1f);
        s.stack(65, 10, "sand", 1);
        s.step(4, 1, 1f);
        s.reread();
        out.add(s.end());

        // Drivers that wait on each other: each shooter has just been hit by a load, so it reloads and never shoots here.
        // The target has more than room for the least load, just that, one less, then links on itself.
        s = start("mass drivers waiting", 90, 40);
        s.watch("mass-driver", "rotation", "reloadCounter", "state", "waitingShooters", "efficiency", "cdump");
        s.cheat(Team.sharded);
        s.place("mass-driver", 10, 10, 0);
        s.place("mass-driver", 40, 12, 0);
        s.place("mass-driver", 60, 30, 0);
        s.place("mass-driver", 12, 30, 0);
        s.receive(10, 10, 40);
        s.receive(12, 30, 0, 60, 60);
        s.receive(40, 12, 100);
        s.config(10, 10, Point2.pack(40, 12));
        s.config(12, 30, Point2.pack(40, 12));
        s.step(20, 2, 1f);
        s.set(40, 12, "copper", 110);
        s.step(8, 1, 1f);
        s.set(40, 12, "copper", 111);
        s.step(8, 1, 1f);
        s.accepts(40, 12, "item", "copper");
        s.config(40, 12, Point2.pack(60, 30));
        s.accepts(40, 12, "item", "copper");
        s.step(8, 1, 1f);
        s.set(40, 12, "copper", 120);
        s.accepts(40, 12, "item", "copper");
        s.set(40, 12, "copper", 119);
        s.accepts(40, 12, "item", "copper");
        s.set(40, 12, "copper", 110);
        s.step(8, 1, 1f);
        s.set(60, 30, "lead", 111);
        s.step(8, 1, 1f);
        s.set(60, 30, "lead", 110);
        s.step(8, 1, 1f);
        s.remove(10, 10);
        s.step(8, 1, 1f);
        s.enabled(12, 30, false);
        s.step(8, 1, 1f);
        // One whose target has just enough room from the start, and then too little as it gets a target of its own.
        s.place("mass-driver", 70, 10, 0);
        s.place("mass-driver", 80, 30, 0);
        s.receive(70, 10, 0, 50);
        s.items(80, 30, "sand", 110);
        s.config(70, 10, Point2.pack(80, 30));
        s.step(4, 1, 1f);
        s.items(80, 30, "sand", 5);
        s.step(4, 1, 1f);
        s.config(80, 30, Point2.pack(60, 30));
        s.step(4, 1, 1f);
        s.reread();
        out.add(s.end());

        // Bridges a player places side by side and apart, and duct bridges that run full or end on a duct.
        s = start("bridges side by side", 30, 24);
        int[][] placed = {{4, 4}, {5, 4}, {8, 4}, {8, 5}, {8, 8}, {9, 8}, {12, 8}, {12, 9}, {12, 12}, {15, 12}};
        for(int[] at : placed){
            s.place("bridge-conveyor", at[0], at[1], 0);
            s.placed(at[0], at[1]);
        }
        // Placing the next one: linked with the last on each side of it, too near, out of reach and not in line.
        View.placing(s, "bridge-conveyor", null, new int[][]{{18, 12}, {11, 12}, {15, 15}, {15, 10}, {16, 12}, {15, 12}, {20, 12}, {17, 14}});
        s.items(4, 4, "copper", 8);
        s.items(8, 8, "lead", 8);
        // As their arrows come up.
        View.every = true;
        s.step(12, 3, 1f);
        View.every = false;
        s.step(18, 3, 1f);
        s.place("duct-bridge", 4, 16, 0);
        s.place("duct-bridge", 7, 16, 0);
        s.place("duct", 8, 16, 0);
        s.place("item-void", 9, 16, 0);
        s.items(4, 16, "tungsten", 4);
        s.items(7, 16, "beryllium", 3);
        s.step(12, 1, 1f);
        s.items(4, 16, "tungsten", 4);
        s.items(7, 16, "beryllium", 3);
        s.boost(4, 16, 12f, 60f);
        s.step(30, 1, 1f);
        s.items(4, 16, "tungsten", 4);
        s.step(20, 2, 4f);
        s.reread();
        out.add(s.end());

        // Phase conveyors as they warm up, which their ends and arrows show.
        s = start("phase conveyors warming up", 20, 20);
        s.cheat(Team.sharded);
        s.place("phase-conveyor", 4, 4, 0);
        s.place("phase-conveyor", 12, 4, 0);
        s.place("phase-conveyor", 12, 15, 0);
        s.config(4, 4, new Point2(8, 0));
        s.config(12, 4, new Point2(0, 11));
        s.items(4, 4, "copper", 8);
        View.every = true;
        s.step(5, 5, 1f);
        s.step(14, 7, 1f);
        View.every = false;
        s.reread();
        out.add(s.end());

        String[] net = {"bridge-conveyor", "bridge-conveyor", "bridge-conveyor", "phase-conveyor", "phase-conveyor", "conveyor", "router", "item-source", "item-void"};
        String[] dirs = {"duct-bridge", "duct-bridge", "duct-bridge", "duct", "duct", "duct-router", "item-source", "item-void"};
        String[] liquids = {"reinforced-bridge-conduit", "reinforced-bridge-conduit", "reinforced-bridge-conduit", "liquid-source", "liquid-void"};
        for(int seed = 1; seed <= 4; seed++) out.add(random("random bridges " + seed, 300 + seed, 8, net));
        for(int seed = 1; seed <= 3; seed++) out.add(random("random duct bridges " + seed, 400 + seed, 8, dirs));
        for(int seed = 1; seed <= 2; seed++) out.add(random("random liquid bridges " + seed, 500 + seed, 7, liquids));
        // Plans, beside belts that are built and on them.
        s = start("plans", 20, 14);
        for(int i = 0; i < 12; i++){
            int x = 1 + i % 6, y = 1 + i / 6 * 3;
            s.place(new String[]{"conveyor", "duct", "plastanium-conveyor", "router"}[i % 4], x, y, i * 3 % 4);
        }
        for(int i = 0; i < 23; i++) View.plans(s, 23 + i);
        out.add(s.end());
        return out;
    }

    /** MirrorFilter's guide over previews of many shapes, and the rectangle a preview's map takes. */
    static List<String> mirrorGuides() throws Exception{
        List<String> out = new ArrayList<>();
        java.util.Random rand = new java.util.Random(12);
        View.show(true, null);
        for(int i = 0; i < 48; i++){
            mindustry.maps.filters.MirrorFilter filter = new mindustry.maps.filters.MirrorFilter();
            filter.angle = i < 25 ? i * 15 : rand.nextInt(361);
            filter.axisX = i % 5 == 0 ? 0.5f : rand.nextFloat() * 1.4f - 0.2f;
            filter.axisY = i % 5 == 0 ? 0.5f : rand.nextFloat() * 1.4f - 0.2f;
            arc.scene.style.BaseDrawable drawable = new arc.scene.style.BaseDrawable();
            drawable.setMinWidth(40 + rand.nextInt(400));
            drawable.setMinHeight(40 + rand.nextInt(400));
            arc.scene.ui.Image image = new arc.scene.ui.Image(drawable);
            float x = rand.nextInt(90) * 0.5f, y = rand.nextInt(90) * 0.5f, w = i % 11 == 10 ? 0f : 100 + rand.nextInt(500), h = 100 + rand.nextInt(500);
            image.x = x;
            image.y = y;
            image.setSize(w, h);
            arc.math.geom.Rect rect = new arc.math.geom.Rect();
            mindustry.maps.filters.MirrorFilter.getDrawRect(image, rect);
            String drawn = View.drawn(() -> filter.draw(image));
            out.add("{\"angle\": " + filter.angle + ", \"axis\": [" + bits(filter.axisX) + ", " + bits(filter.axisY) + "], \"min\": [" + bits(drawable.getMinWidth()) + ", " + bits(drawable.getMinHeight())
                + "], \"image\": [" + bits(x) + ", " + bits(y) + ", " + bits(w) + ", " + bits(h) + "], \"rect\": [" + bits(rect.x) + ", " + bits(rect.y) + ", " + bits(rect.width) + ", " + bits(rect.height)
                + "], \"drawn\": " + drawn + "}");
        }
        View.show(false, null);
        return out;
    }

    /** What MapPreviewLoader's listeners make of three rules, as a client, a host and alone. Only its listeners hear it. */
    static List<String> previewGuards() throws Exception{
        List<String> out = new ArrayList<>();
        arc.struct.ObjectMap<Object, Object> events = Reflect.get(arc.Events.class, "events");
        arc.struct.ObjectMap<Object, Object> kept = events.copy();
        events.clear();
        java.util.Random rand = new java.util.Random(8);
        boolean[] joined = {false};
        mindustry.net.Net known = net;
        net = new mindustry.net.Net(null){
            @Override public boolean client(){ return joined[0]; }
        };
        String[] names = {"check", "load", "reset", "update", "fog", "schematicsAllowed", "staticFog", "client"};
        int[] often = {0, 1, 2, 3, 3, 3, 4, 4, 4, 5, 5, 5, 6, 6, 6, 7, 1, 0, 0, 3};
        StringJoiner ops = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < 1200; i++){
            // Set up, and updated before any map has loaded.
            int kind = i == 0 ? 0 : i == 1 ? -1 : i == 2 ? 6 : i == 3 ? 3 : often[rand.nextInt(often.length)];
            boolean value = i != 2 && rand.nextBoolean();
            if(kind == -1) mindustry.maps.MapPreviewLoader.setupLoaders();
            else if(kind == 0) mindustry.maps.MapPreviewLoader.checkPreviews();
            else if(kind == 1) arc.Events.fire(new mindustry.game.EventType.WorldLoadEvent());
            else if(kind == 2) arc.Events.fire(new mindustry.game.EventType.ResetEvent());
            else if(kind == 3) arc.Events.fire(mindustry.game.EventType.Trigger.update);
            else if(kind == 7){
                joined[0] = rand.nextInt(4) != 0;
            }else Rules.class.getField(names[kind]).set(state.rules, value);
            ops.add("[" + quote(kind == -1 ? "setup" : names[kind]) + ", " + (kind == 7 ? net.client() : value) + ", " + state.rules.fog + ", " + state.rules.schematicsAllowed + ", " + state.rules.staticFog + "]");
        }
        out.add(ops.toString());
        net = known;
        state.rules = new Rules();
        events.clear();
        events.putAll(kept);
        return out;
    }

    /** A base among cliffs, water and ruins, attacked over and over. */
    static String attacked(String name, long seed, int size, int spawns, boolean core, boolean enemyCore, float... fractions) throws Exception{
        java.util.Random rand = new java.util.Random(seed);
        Scenario s = start(name, size, size);
        int home = size / 2;
        for(int i = 0; i < size * size / 5; i++){
            int x = rand.nextInt(size), y = rand.nextInt(size), kind = rand.nextInt(10);
            if(Math.abs(x - home) < 4 && Math.abs(y - home) < 4) continue;
            if(kind < 5) s.terrain(x, y, "block", "stone-wall");
            else if(kind < 6) s.terrain(x, y, "block", "boulder");
            else if(kind < 8) s.terrain(x, y, "floor", "shallow-water");
            else if(kind < 9) s.terrain(x, y, "floor", "deep-water");
            else s.terrain(x, y, "floor", "space");
        }
        if(core) s.place("core-shard", home, home, 0);
        String[] blocks = {"copper-wall", "copper-wall", "titanium-wall-large", "conveyor", "conveyor", "router", "container", "thorium-wall", "vault", "junction"};
        for(int i = 0; i < size * size / 6; i++){
            Block block = block(blocks[rand.nextInt(blocks.length)]);
            int x = 2 + rand.nextInt(size - 4), y = 2 + rand.nextInt(size - 4), rotation = rand.nextInt(4), of = rand.nextInt(12);
            boolean free = true;
            for(int dx = 0; dx < block.size; dx++) for(int dy = 0; dy < block.size; dy++){
                Tile tile = world.tile(x + dx + block.sizeOffset, y + dy + block.sizeOffset);
                free &= tile.block() == mindustry.content.Blocks.air && !tile.floor().isDeep();
            }
            if(!free) continue;
            s.place(block.name, x, y, block.rotate ? rotation : 0, of == 0 ? Team.derelict : of == 1 ? Team.crux : Team.sharded);
            if(rand.nextInt(3) == 0) s.health(x, y, world.build(x, y).health * (rand.nextInt(64) + 1) / 64f);
        }
        for(int i = 0; i < spawns; i++){
            int x = rand.nextInt(size), y = i % 2 == 0 ? 0 : size - 1;
            s.terrain(x, y, "overlay", "spawn");
        }
        if(enemyCore){
            for(int x = 1; x <= 3; x++) for(int y = 1; y <= 3; y++) if(world.tile(x, y).build != null) s.remove(world.tile(x, y).build.tile.x, world.tile(x, y).build.tile.y);
            s.place("core-shard", 2, 2, 0, Team.crux);
        }
        for(float fraction : fractions) s.sectorDamage(fraction);
        return s.end();
    }

    /** A base against the edges of a map that isn't square, of any health, rebuilt where it fell and attacked again. */
    static String besieged(String name, long seed, int w, int h, float... fractions) throws Exception{
        java.util.Random rand = new java.util.Random(seed);
        Scenario s = start(name, w, h);
        boolean left = rand.nextBoolean(), low = rand.nextBoolean();
        s.place("core-shard", left ? 1 : w - 2, low ? 1 : h - 2, 0);
        for(int i = 0; i < w * h / 12; i++){
            int x = rand.nextInt(w), y = rand.nextInt(h);
            boolean wet = rand.nextInt(3) == 0;
            if(world.build(x, y) == null) s.terrain(x, y, wet ? "floor" : "block", wet ? "shallow-water" : "stone-wall");
        }
        String[] blocks = {"copper-wall", "copper-wall", "copper-wall", "titanium-wall", "router", "conveyor", "copper-wall-large"};
        for(int i = 0; i < w * h / 3; i++) wall(s, rand, blocks[rand.nextInt(blocks.length)], w, h);
        for(int i = 0; i < 1 + seed % 3; i++) s.terrain(left ? w - 1 - i : i, low ? h - 1 : 0, "overlay", "spawn");
        for(float fraction : fractions){
            s.sectorDamage(fraction);
            List<mindustry.game.Teams.BlockPlan> plans = new ArrayList<>();
            for(mindustry.game.Teams.BlockPlan plan : state.rules.defaultTeam.data().plans) plans.add(plan);
            for(int i = 0; i < plans.size(); i += 2){
                if(world.build(plans.get(i).x, plans.get(i).y) == null && plans.get(i).block.size == 1) s.place(plans.get(i).block.name, plans.get(i).x, plans.get(i).y, plans.get(i).rotation);
            }
        }
        return s.end();
    }

    static void wall(Scenario s, java.util.Random rand, String name, int w, int h) throws Exception{
        Block block = block(name);
        int x = rand.nextInt(w - block.size + 1), y = rand.nextInt(h - block.size + 1);
        for(int dx = 0; dx < block.size; dx++) for(int dy = 0; dy < block.size; dy++){
            if(world.tile(x + dx, y + dy).block() != mindustry.content.Blocks.air) return;
        }
        s.place(name, x, y, 0);
        if(rand.nextInt(4) != 0) s.health(x, y, world.build(x, y).health * (0.02f + rand.nextFloat()));
    }

    static List<String> sectorDamage() throws Exception{
        List<String> out = new ArrayList<>();
        out.add(attacked("a base with one spawn", 1, 26, 1, true, false, 0.05f, 0.1f, 0.15f, 0.3f, 0.6f));
        out.add(attacked("a base with three spawns", 2, 32, 3, true, false, 0.02f, 0.2f, 0.2f, 0.4f, 1f));
        out.add(attacked("a base by an enemy core", 3, 30, 0, true, true, 0.01f, 0.12f, 0.16f, 0.5f, 0.9995f));
        out.add(attacked("a base by a core and spawns", 4, 34, 2, true, true, 0.35f, 0.8f, 2f));
        out.add(attacked("a base with no way in", 5, 28, 0, true, false, 0.1f, 0.9f, 1f));
        out.add(attacked("walls without a core", 6, 28, 2, false, false, 0.1f, 0.5f, 1f));
        for(int seed = 0; seed < 6; seed++) out.add(attacked("a base at random " + seed, 70 + seed, 24 + seed * 3, 1 + seed % 3, true, seed % 2 == 1, 0.04f + seed * 0.03f, 0.1f + seed * 0.1f, 0.05f, 0.95f));
        for(int seed = 0; seed < 8; seed++){
            float f = 0.03f + seed * 0.043f;
            out.add(besieged("a base at the edge " + seed, 90 + seed, 12 + seed % 3 * 7, 26 - seed % 4 * 5, f, 0.16f + f, f * 0.7f, 0.3f + f, seed % 2 == 0 ? 0.998f : 1f));
        }
        return out;
    }

    static final String[] mixedItems = {"copper", "lead", "sand", "coal", "titanium"};

    /** Blocks of a palette thrown together, which run while they are set, filled, boosted, switched off and torn down. */
    static String jumble(String name, long seed, int size, int count, String... palette) throws Exception{
        java.util.Random rand = new java.util.Random(seed);
        Scenario s = start(name, size, size);
        s.plain = true;
        s.cheat(Team.sharded);
        List<int[]> spots = new ArrayList<>();
        for(int i = 0; i < count * 4 && spots.size() < count; i++) toss(s, rand, spots, size, palette);
        for(int round = 0; round < 6; round++){
            s.step(36, 12, new float[]{1f, 1.3f, 0.7f, 2.1f}[rand.nextInt(4)]);
            for(int i = 0; i < 12; i++){
                int at = rand.nextInt(spots.size()), x = spots.get(at)[0], y = spots.get(at)[1];
                Building b = world.build(x, y);
                if(b == null) continue;
                String item = mixedItems[rand.nextInt(mixedItems.length)];
                switch(rand.nextInt(10)){
                    case 0, 1 -> s.enabled(x, y, !b.enabled);
                    case 2 -> s.boost(x, y, 1f + rand.nextInt(4) * 0.5f, 20f + rand.nextInt(60));
                    case 3, 4, 5 -> {
                        if(b.block.hasItems && b.acceptItem(b, content.item(item)) || b instanceof StorageBlock.StorageBuild) s.stack(x, y, item, 1 + rand.nextInt(30));
                    }
                    case 6 -> {
                        if(b.block.hasItems && b.items.any()) s.unstack(x, y, b.items.first().name, 1 + rand.nextInt(4));
                    }
                    case 7, 8 -> setUp(s, rand, spots, x, y);
                    default -> {
                        s.remove(x, y);
                        spots.remove(at);
                        toss(s, rand, spots, size, palette);
                    }
                }
            }
        }
        return s.end();
    }

    /** One block of the palette where there is room for it. */
    static void toss(Scenario s, java.util.Random rand, List<int[]> spots, int size, String... palette) throws Exception{
        Block block = block(palette[rand.nextInt(palette.length)]);
        int x = 2 + rand.nextInt(size - 4), y = 2 + rand.nextInt(size - 4);
        for(int dx = 0; dx < block.size; dx++) for(int dy = 0; dy < block.size; dy++){
            if(world.build(x + dx + block.sizeOffset, y + dy + block.sizeOffset) != null) return;
        }
        s.place(block.name, x, y, block.rotate ? rand.nextInt(4) : 0, rand.nextInt(16) == 0 ? Team.crux : Team.sharded);
        spots.add(new int[]{x, y});
        setUp(s, rand, spots, x, y);
        if(world.build(x, y) instanceof StorageBlock.StorageBuild){
            for(int i = 0; i < 3; i++) s.items(x, y, mixedItems[rand.nextInt(mixedItems.length)], rand.nextInt(60));
        }
    }

    /** An item for what is set to one, and another bridge for a bridge. */
    static void setUp(Scenario s, java.util.Random rand, List<int[]> spots, int x, int y){
        Building b = world.build(x, y);
        if(b.block instanceof ItemBridge bridge){
            for(int i = 0; i < 40; i++){
                int[] to = spots.get(rand.nextInt(spots.size()));
                if(bridge.linkValid(b.tile, world.tile(to[0], to[1]))){
                    s.config(x, y, new Point2(to[0] - x, to[1] - y));
                    return;
                }
            }
        }else if(b.block instanceof mindustry.world.blocks.sandbox.LiquidSource){
            s.config(x, y, content.liquid(rand.nextInt(3) == 0 ? "oil" : rand.nextInt(2) == 0 ? "cryofluid" : "water"));
        }else if(b.block.configurable && b.block.configurations.containsKey(Item.class)){
            s.config(x, y, rand.nextInt(4) == 0 && !(b.block instanceof mindustry.world.blocks.sandbox.ItemSource) ? null : content.item(mixedItems[rand.nextInt(mixedItems.length)]));
        }
    }

    static List<String> mixed() throws Exception{
        List<String> out = new ArrayList<>();
        String[] belts = {"conveyor", "conveyor", "titanium-conveyor", "titanium-conveyor", "armored-conveyor", "junction", "junction", "router", "distributor", "sorter", "inverted-sorter", "overflow-gate",
            "underflow-gate", "bridge-conveyor", "bridge-conveyor", "phase-conveyor", "item-source", "item-source", "item-void", "container"};
        String[] ducts = {"duct", "duct", "duct", "armored-duct", "duct-router", "overflow-duct", "underflow-duct", "duct-bridge", "duct-bridge", "duct-unloader", "duct-unloader", "duct-junction",
            "surge-conveyor", "surge-conveyor", "surge-router", "item-source", "item-source", "reinforced-container", "item-void"};
        String[] stacks = {"plastanium-conveyor", "plastanium-conveyor", "plastanium-conveyor", "surge-conveyor", "surge-conveyor", "surge-router", "conveyor", "router", "item-source", "container", "item-void"};
        String[] stores = {"unloader", "unloader", "unloader", "container", "vault", "conveyor", "router", "graphite-press", "silicon-smelter", "kiln", "bridge-conveyor", "item-source", "sorter"};
        out.add(ridden());
        out.add(placed(1, "conveyor", "titanium-conveyor", "armored-conveyor", "junction", "bridge-conveyor", "router"));
        out.add(placed(2, "duct", "duct", "duct", "armored-duct", "duct-router", "duct-bridge", "surge-conveyor"));
        out.add(helpers());
        out.add(cored());
        out.add(left());
        out.add(oldSaves());
        out.add(steeredRouters());
        String[] liquids = {"bridge-conduit", "bridge-conduit", "phase-conduit", "phase-conduit", "reinforced-bridge-conduit", "liquid-source", "liquid-source", "liquid-router", "liquid-void", "conduit"};
        for(int i = 0; i < 3; i++) out.add(jumble("belts " + i, 100 + i, 13, 64, belts));
        for(int i = 0; i < 3; i++) out.add(jumble("ducts " + i, 200 + i, 13, 64, ducts));
        for(int i = 0; i < 2; i++) out.add(jumble("stacks " + i, 300 + i, 13, 64, stacks));
        for(int i = 0; i < 3; i++) out.add(jumble("stores " + i, 400 + i, 16, 60, stores));
        for(int i = 0; i < 2; i++) out.add(jumble("bridged liquids " + i, 500 + i, 13, 50, liquids));
        return out;
    }

    /** Belts that carry units: every way, empty and full, clogged, off, sped up, and the kinds that don't push. */
    static String ridden() throws Exception{
        Scenario s = start("units on belts", 40, 24);
        s.plain = true;
        s.cheat(Team.sharded);
        String[] belts = {"conveyor", "titanium-conveyor", "armored-conveyor", "conveyor"};
        java.util.Random rand = new java.util.Random(31);
        for(int row = 0; row < 4; row++) for(int rot = 0; rot < 4; rot++){
            int x = 3 + rot * 8, y = 3 + row * 5;
            s.place(belts[row], x, y, rot);
            if(row > 0) s.place(belts[row], x + Geometry.d4x(rot), y + Geometry.d4y(rot), rot);
            if(row == 3) s.place("item-void", x + 2 * Geometry.d4x(rot), y + 2 * Geometry.d4y(rot), 0);
        }
        s.place("plastanium-conveyor", 36, 4, 0);
        s.place("duct", 36, 8, 1);
        s.place("router", 36, 12, 0);
        s.place("distributor", 36, 16, 0);
        for(int round = 0; round < 7; round++){
            for(int row = 0; row < 4; row++) for(int rot = 0; rot < 4; rot++){
                int x = 3 + rot * 8, y = 3 + row * 5;
                s.ride(x, y, rand.nextBoolean() ? "dagger" : "fortress", 0f, 0f, 1f, -1f, -1f, 1f, 0.99f, 0.3f, 0.2f, -0.98f, rand.nextFloat() * 8f - 4f, rand.nextFloat() * 8f - 4f, rand.nextFloat() - 0.5f, rand.nextFloat() - 0.5f);
                if(round < 5 && world.build(x, y).acceptItem(world.build(x, y), content.item("copper")) || round % 2 == 0) s.stack(x, y, "copper", 1 + rand.nextInt(2));
                if(round == 3 && row == 1) s.boost(x, y, 1.5f + rot, 90f);
                if(round == 4 && row == 2) s.enabled(x, y, false);
            }
            s.step(rand.nextInt(3) == 0 ? 60 : 9, 60, new float[]{1f, 0.6f, 1.7f}[rand.nextInt(3)]);
        }
        s.ride(36, 4, "dagger", 1f, 2f);
        s.ride(36, 8, "dagger", 1f, 2f);
        s.ride(36, 12, "dagger", 1f, 2f);
        s.being(36, 12);
        s.being(36, 16);
        s.reread();
        return s.end();
    }

    /** Routers that a player steers: to each side, by the angles between them, at nothing, at a full one, and let go. */
    static String steeredRouters() throws Exception{
        Scenario s = start("steered routers", 24, 24);
        java.util.Random rand = new java.util.Random(77);
        int[][] routers = {{6, 6}, {16, 6}, {6, 16}, {16, 16}};
        for(int i = 0; i < routers.length; i++){
            int x = routers[i][0], y = routers[i][1];
            s.place(i == 3 ? "distributor" : "router", x, y, 0);
            int far = i == 3 ? 2 : 1;
            for(int side = 0; side < 4; side++){
                Point2 d = Geometry.d4[side];
                int nx = x + d.x * (d.x > 0 ? far : 1), ny = y + d.y * (d.y > 0 ? far : 1);
                if(i == 1 && side == 0) s.place("router", nx, ny, 0);
                else if(i == 2 && side == 1) s.place("copper-wall", nx, ny, 0);
                else s.place(side % 2 == 0 ? "conveyor" : "container", nx + (side % 2 == 1 && d.y < 0 ? 0 : 0), ny - (side == 3 ? 1 : 0), side);
            }
        }
        for(int round = 0; round < 60; round++){
            int[] at = routers[rand.nextInt(3)];
            float x = at[0] * 8f, y = at[1] * 8f, angle = round % 3 == 0 ? 45f + 90f * rand.nextInt(4) + rand.nextInt(3) - 1 : rand.nextInt(361), far = 3 + rand.nextInt(60);
            if(rand.nextInt(6) == 0) s.health(at[0], at[1], world.build(at[0], at[1]).health * 0.75f);
            s.steer(at[0], at[1], x + arc.math.Angles.trnsx(angle, far), y + arc.math.Angles.trnsy(angle, far), rand.nextInt(5) != 0);
            for(int[] each : routers) if(world.build(each[0], each[1]).items.total() == 0) s.offer(each[0], each[1] - 1, each[0], each[1], rand.nextBoolean() ? "sand" : "coal", 1);
            s.step(rand.nextInt(14) + 1, 7, 1f);
            s.steered(at[0], at[1]);
            if(round % 9 == 8){
                s.letGo();
                s.step(12, 6, 1f);
            }
        }
        return s.end();
    }

    /** Every block that has written itself another way before, empty and with things in it. */
    static String oldSaves() throws Exception{
        Scenario s = start("old saves", 60, 24);
        s.cheat(Team.sharded);
        s.plain = true;
        String[] names = {"conveyor", "titanium-conveyor", "duct", "junction", "duct-router", "bridge-conveyor", "phase-conveyor", "bridge-conduit", "overflow-gate", "underflow-gate", "sorter", "inverted-sorter", "unloader", "liquid-source", "core-shard"};
        for(int i = 0; i < names.length; i++) for(int j = 0; j < 3; j++){
            int x = 3 + i * 3 + (i == names.length - 1 ? 2 : 0), y = 3 + j * 6;
            s.place(names[i], x, y, block(names[i]).rotate ? j + 1 : 0);
            if(j == 0) continue;
            if(names[i].contains("sorter") || names[i].equals("unloader") || names[i].equals("duct-router")) s.config(x, y, content.item(j * 3));
            if(names[i].equals("liquid-source")) s.config(x, y, content.liquid(j));
            if(names[i].contains("bridge") || names[i].equals("phase-conveyor")) s.config(x, y, new Point2(0, j));
            if(names[i].contains("conveyor") && !names[i].contains("bridge") && !names[i].startsWith("phase")) s.stack(x, y, "coal", 1 + j);
            else if(block(names[i]).hasItems) s.items(x, y, "sand", j);
        }
        s.readOld();
        s.step(3, 3, 1f);
        s.readOld();
        s.reread();
        return s.end();
    }

    /** What the other worlds left out, one row of the map for each. */
    static String left() throws Exception{
        Scenario s = start("what was left", 100, 60);
        s.cheat(Team.sharded);
        s.watch("mass-driver", "rotation", "reloadCounter", "state", "waitingShooters", "efficiency");
        s.watch("unloader", "unloadTimer", "rotations");
        s.watch("conveyor", "clogHeat");
        // Drivers whose target is too full from the start, by one, and one whose target has just the room.
        for(int i = 0; i < 3; i++){
            s.place("mass-driver", 5, 5 + i * 8, 0);
            s.place("mass-driver", 30 + i * 3, 7 + i * 8, 0);
            s.items(5, 5 + i * 8, "copper", 40);
            s.items(30 + i * 3, 7 + i * 8, "lead", 112 - i);
            s.config(5, 5 + i * 8, Point2.pack(30 + i * 3, 7 + i * 8));
            s.ask(5, 5 + i * 8);
            s.ask(30 + i * 3, 7 + i * 8);
        }
        s.step(12, 3, 1f);
        // A driver's progress as it reloads, and what logic reads of the others that hold an item.
        s.receive(30, 7, 40);
        s.step(20, 20, 1f);
        s.sense(30, 7, LAccess.progress);
        String[] holders = {"duct", "junction", "router", "sorter", "plastanium-conveyor", "unloader", "duct-router", "duct-unloader", "item-source", "bridge-conveyor", "container"};
        for(int i = 0; i < holders.length; i++){
            s.place(holders[i], 5 + i * 3, 28, 0);
            if(i > 7 || i == 3 || i == 5 || i == 6) s.config(5 + i * 3, 28, i == 9 ? Point2.pack(90, 28) : i == 10 ? null : content.item("lead"));
            if(i != 1 && i != 3 && i != 8) s.items(5 + i * 3, 28, "titanium", 1);
            s.sense(5 + i * 3, 28, LAccess.progress, LAccess.totalItems, LAccess.itemCapacity);
            s.senseObject(5 + i * 3, 28, LAccess.firstItem, LAccess.config, LAccess.type);
        }
        // A bolt's start, which isn't in line with either axis, from a driver that is sped up.
        s.place("mass-driver", 5, 36, 0);
        s.place("mass-driver", 20, 46, 0);
        s.items(5, 36, "sand", 60);
        s.boost(5, 36, 2f, 400f);
        s.config(5, 36, Point2.pack(20, 46));
        s.step(20, 20, 1f);
        for(int i = 0; i < 12; i++){
            s.step(5, 5, 1f);
            s.bolts();
        }
        // Junctions that are sped up, sorters in a row, and a store that is a core's.
        for(int i = 0; i < 3; i++){
            s.place("conveyor", 50, 40 + i * 2, 0);
            s.place("junction", 51, 40 + i * 2, 0);
            s.place("item-void", 52, 40 + i * 2, 0);
            if(i > 0) s.boost(51, 40 + i * 2, 1f + i, 300f);
            s.offer(50, 40 + i * 2, 51, 40 + i * 2, "copper", 3);
        }
        for(int i = 0; i < 12; i++) s.step(2, 2, 1f);
        String[] row = {"conveyor", "sorter", "inverted-sorter", "sorter", "overflow-gate", "sorter", "container"};
        for(int i = 0; i < row.length; i++) s.place(row[i], 60 + i, 40, 0);
        for(int i = 0; i < row.length - 1; i++) for(String item : new String[]{"copper", "lead"}) s.offer(60 + i, 40, 61 + i, 40, item, 1);
        for(int i = 1; i < 4; i++) s.config(60 + i, 40, content.item("lead"));
        for(int i = 0; i < row.length - 1; i++) for(String item : new String[]{"copper", "lead"}) s.offer(60 + i, 40, 61 + i, 40, item, 1);
        String[] two = {"conveyor", "sorter", "sorter", "container"};
        for(int i = 0; i < two.length; i++) s.place(two[i], 60 + i, 44, 0);
        for(int i = 0; i < 4; i++){
            if(i > 0) s.config(60 + (i + 1) / 2, 44, i == 2 ? null : content.item("lead"));
            for(int j = 0; j < 3; j++) for(String item : new String[]{"copper", "lead"}) s.offer(60 + j, 44, 61 + j, 44, item, 1);
        }
        // A driver with a trickle of power, which turns slowly.
        s.place("mass-driver", 70, 52, 0, Team.crux);
        s.place("mass-driver", 85, 42, 0, Team.crux);
        s.place("power-node", 73, 52, 0, Team.crux);
        s.place("solar-panel-large", 76, 54, 0, Team.crux);
        s.config(73, 52, Point2.pack(70, 52));
        s.config(73, 52, Point2.pack(76, 54));
        s.items(70, 52, "sand", 60);
        s.config(70, 52, Point2.pack(85, 42));
        s.step(30, 10, 1f);
        // What a router takes from another team, and with an item it was given.
        s.place("router", 90, 30, 0);
        s.place("conveyor", 89, 30, 0, Team.crux);
        s.place("conveyor", 91, 30, 2);
        s.offer(89, 30, 90, 30, "copper", 1);
        s.items(90, 30, "lead", 1);
        s.offer(91, 30, 90, 30, "copper", 1);
        // An unloader between two that can only take from each other, as full as each other.
        s.place("graphite-press", 80, 27, 0);
        s.place("unloader", 82, 27, 0);
        s.place("graphite-press", 83, 27, 0);
        s.config(82, 27, content.item("coal"));
        s.items(80, 27, "coal", 5);
        s.items(83, 27, "coal", 5);
        s.step(3, 1, 13f);
        // A stack conveyor over a belt with something on it and over one without.
        for(int i = 0; i < 2; i++){
            s.place("plastanium-conveyor", 90, 34 + i * 2, 0);
            s.place("conveyor", 93, 34 + i * 2, 0);
            if(i == 0) s.stack(93, 34, "coal", 2);
            s.overwrote(90, 34 + i * 2, 93, 34 + i * 2);
        }
        s.step(4, 2, 1f);
        // Three sorters in a row that would all let it straight on, which no item may do, and two, which it may.
        for(int n = 2; n < 4; n++){
            s.place("conveyor", 70, 40 + n * 2, 0);
            for(int i = 0; i < n; i++){
                s.place("sorter", 71 + i, 40 + n * 2, 0);
                s.config(71 + i, 40 + n * 2, content.item("lead"));
            }
            s.place("container", 71 + n, 40 + n * 2, 0);
            for(int i = 0; i <= n; i++) s.offer(70 + i, 40 + n * 2, 71 + i, 40 + n * 2, "lead", 1);
        }
        s.place("core-shard", 60, 50, 0);
        s.place("container", 62, 50, 0);
        s.items(60, 50, "copper", 500);
        s.unstack(62, 50, "copper", 40);
        s.stack(62, 50, "lead", 70);
        // Units on belts that are clogged, moving, empty and off.
        String[] belts = {"conveyor", "titanium-conveyor", "armored-conveyor"};
        for(int i = 0; i < 3; i++) for(int j = 0; j < 4; j++) s.place(belts[i], 50 + j * 3, 5 + i * 3, j);
        for(int i = 0; i < 3; i++) for(int j = 0; j < 3; j++) s.stack(50 + j * 3, 5 + i * 3, "copper", 4 - j);
        for(int i = 0; i < 3; i++) s.set(56, 5 + i * 3, "copper", 3 - i);
        for(int i = 0; i < 3; i++){
            s.stack(59, 5 + i * 3, "lead", 1);
            s.set(59, 5 + i * 3, "lead", 2);
        }
        for(int round = 0; round < 4; round++){
            for(int i = 0; i < 3; i++) for(int j = 0; j < 4; j++){
                if(j < 2) s.stack(50 + j * 3, 5 + i * 3, "copper", 4);
                s.ride(50 + j * 3, 5 + i * 3, "dagger", 0f, 0f, 1f, 2f, -2f, -1f);
                s.sense(50 + j * 3, 5 + i * 3, LAccess.progress);
                s.senseObject(50 + j * 3, 5 + i * 3, LAccess.firstItem, LAccess.config, LAccess.type);
                if(round == 2 && j != 1) s.enabled(50 + j * 3, 5 + i * 3, false);
            }
            s.step(round == 0 ? 3 : 100, 50, 1f);
        }
        // Armored belts and ducts of every rotation, with a block before them, behind them and at each side.
        for(int i = 0; i < 2; i++) for(int rot = 0; rot < 4; rot++) for(int side = 0; side < 4; side++){
            int x = 50 + side * 5 + i * 22, y = 20 + rot * 5;
            s.place(new String[]{"armored-conveyor", "armored-duct"}[i], x, y, rot);
            if(side == 1) s.boost(x, y, 1.5f + rot, 600f);
            s.place(new String[]{"router", "duct-router"}[i], x + Geometry.d4x(side), y + Geometry.d4y(side), rot);
        }
        // Stack conveyors set down again, with a load and without one.
        for(int rot = 0; rot < 4; rot++) for(int i = 0; i < 2; i++){
            int x = 5 + rot * 4, y = 32 + i * 4;
            s.place("plastanium-conveyor", x, y, rot);
            if(i == 0) s.items(x, y, "titanium", 3);
            s.dropped(x, y);
        }
        View.every = true;
        s.step(2, 1, 1f);
        View.every = false;
        // An unloader that a long frame owes more trades than there are items, from one store or two.
        for(int i = 0; i < 3; i++){
            s.place("container", 80, 5 + i * 5, 0);
            s.place("unloader", 82, 5 + i * 5, 0);
            s.place("item-void", 83, 5 + i * 5, 0);
            if(i == 2) s.place("container", 82, 13, 0);
            s.config(82, 5 + i * 5, i == 1 ? null : content.item("copper"));
            s.items(80, 5 + i * 5, "copper", 2 + i);
            if(i == 2) s.items(82, 13, "copper", 4);
        }
        s.step(3, 1, 40f);
        for(int i = 0; i < 3; i++) s.items(80, 5 + i * 5, "copper", 1);
        s.step(3, 1, 25f);
        // One whose store is as full as what it fills, over a frame exactly as long as a trade takes.
        s.place("container", 80, 22, 0);
        s.place("unloader", 82, 22, 0);
        s.place("graphite-press", 83, 22, 0);
        s.config(82, 22, content.item("coal"));
        s.items(80, 22, "coal", 150);
        s.items(83, 22, "coal", 5);
        s.step(2, 1, 60f / 11f);
        // Duct bridges as far apart as they reach, one less and one more, in each direction.
        for(int trees = 0; trees < 2; trees++) for(String name : new String[]{"duct-bridge", "reinforced-bridge-conduit"}) for(int far = 3; far <= 5; far++) for(int rot = 0; rot < 4; rot++){
            int dx = Geometry.d4x(rot) * far, dy = Geometry.d4y(rot) * far;
            View.plans(s, trees == 0, name, 30, 45, rot, 30 + dx, 45 + dy, rot, 30 - dx, 45 - dy, (rot + 1) % 4, 30 + dy, 45 + dx, rot);
        }
        for(String name : new String[]{"duct-unloader", "duct-router", "surge-router", "duct", "bridge-conveyor", "mass-driver"}) View.plans(s, true, name, 40, 45, 1, 44, 46, 2, 40, 50, 3);
        s.reread();
        return s.end();
    }

    /** Belts on the map, and what plans over them become. */
    static String placed(long seed, String... palette) throws Exception{
        java.util.Random rand = new java.util.Random(seed);
        Scenario s = start("plans over " + palette[0] + "s", 14, 14);
        s.plain = true;
        for(int x = 0; x < 14; x++) for(int y = 0; y < 14; y++) if(rand.nextInt(3) > 0) s.place(palette[rand.nextInt(4) > 0 ? rand.nextInt(3) : rand.nextInt(palette.length)], x, y, rand.nextInt(4));
        s.swaps(rand, 800, palette);
        return s.end();
    }

    static final String[] owned = {"conveyor", "titanium-conveyor", "plastanium-conveyor", "armored-conveyor", "junction", "bridge-conveyor", "phase-conveyor", "sorter", "inverted-sorter", "router",
        "distributor", "overflow-gate", "underflow-gate", "mass-driver", "duct", "armored-duct", "duct-router", "overflow-duct", "underflow-duct", "duct-bridge", "duct-unloader", "surge-conveyor", "surge-router",
        "unit-cargo-loader", "core-shard", "core-foundation", "core-nucleus", "core-bastion", "core-citadel", "core-acropolis", "container", "vault", "reinforced-container", "reinforced-vault", "unloader",
        "item-source", "item-void", "liquid-source", "liquid-void", "bridge-conduit", "phase-conduit", "reinforced-bridge-conduit", "copper-wall", "conduit"};

    /** What placing asks of the lane's blocks: which take whose place, how far a bridge reaches, the points of a path. */
    static String helpers() throws Exception{
        Scenario s = start("placing", 40, 40);
        s.plain = true;
        s.pairs(owned);
        s.reach("bridge-conveyor", 6, 2);
        s.reach("phase-conveyor", 14, 5);
        s.reachAhead("duct-bridge", 6);
        s.reachAhead("reinforced-bridge-conduit", 6);
        for(String name : new String[]{"bridge-conveyor", "phase-conveyor", "duct-bridge", "conveyor", "duct", "router", "reinforced-bridge-conduit"}){
            for(int rot = 0; rot < 4; rot++){
                int n = 9 + rot * 4, dx = Geometry.d4x(rot), dy = Geometry.d4y(rot);
                int[] line = new int[n * 2], slant = new int[n * 2];
                for(int i = 0; i < n; i++){
                    line[i * 2] = 20 + i * dx / 2;
                    line[i * 2 + 1] = 18 + i * dy / 2;
                    slant[i * 2] = 20 + (i + 1) / 2 * (rot < 2 ? 1 : -1);
                    slant[i * 2 + 1] = 18 + i / 2 * (rot % 2 == 0 ? 1 : -1);
                }
                int[] straight = new int[n * 2];
                for(int i = 0; i < n; i++){
                    straight[i * 2] = 20 + i * dx;
                    straight[i * 2 + 1] = 18 + i * dy;
                }
                s.path(name, rot, straight);
                if(name.contains("bridge") || name.contains("phase")) s.path(name, rot, slant);
            }
        }
        // Bridges of every kind, some linked, and the colors of what is set to an item.
        java.util.Random rand = new java.util.Random(6);
        String[] palette = {"bridge-conveyor", "bridge-conveyor", "phase-conveyor", "bridge-conduit", "phase-conduit", "sorter", "inverted-sorter", "duct-router", "duct-unloader", "unloader", "item-source", "surge-router"};
        List<int[]> spots = new ArrayList<>();
        for(int i = 0; i < 160; i++) toss(s, rand, spots, 16, palette);
        s.links();
        s.colors();
        return s.end();
    }

    /** Cores set down, upgraded and broken, by the rules that let them. */
    static String cored() throws Exception{
        Scenario s = start("cores placed", 34, 24);
        s.plain = true;
        for(int x = 18; x < 28; x++) for(int y = 2; y < 9; y++) s.terrain(x, y, "floor", "core-zone");
        s.place("core-shard", 6, 6, 0);
        s.place("core-bastion", 7, 16, 0);
        s.place("core-foundation", 26, 17, 0, Team.crux);
        String[] cores = {"core-shard", "core-foundation", "core-nucleus", "core-bastion", "core-citadel", "core-acropolis"};
        s.cores(Team.sharded.id, cores);
        s.items(6, 6, "copper", 3900);
        s.items(6, 6, "lead", 3900);
        s.items(6, 6, "silicon", 3900);
        s.items(6, 6, "titanium", 500);
        s.cores(Team.sharded.id, cores);
        s.cores(Team.crux.id, cores);
        s.cores(Team.green.id, cores);
        s.rule("buildCostMultiplier", 0.1f);
        s.rule("enemyCoreBuildRadius", 8f);
        s.cores(Team.sharded.id, cores);
        s.begin("core-foundation", 6, 6, 0, Team.sharded);
        s.step(3, 1, 1f);
        s.rule("infiniteResources", true);
        s.cores(Team.sharded.id, cores);
        s.begin("core-citadel", 7, 16, 0, Team.sharded);
        s.begin("core-nucleus", 26, 17, 0, Team.crux);
        s.begin("core-bastion", 22, 5, 0, Team.sharded);
        s.step(3, 1, 1f);
        s.rule("infiniteResources", false);
        s.rule("coreBuildAndConfig", true);
        s.cores(Team.sharded.id, cores);
        s.reread();
        return s.end();
    }

    static List<String> storage() throws Exception{
        List<String> out = new ArrayList<>();
        Scenario s;

        // Unloaders between containers and belts, set to an item and not, and the ducts' own.
        s = start("unloaders", 30, 24);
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

        // An unloader between two buildings that both give and take, which it evens out: mass drivers whose target is off.
        s = start("unloaders between drivers", 60, 30);
        s.watch("mass-driver", "rotation", "reloadCounter", "state", "waitingShooters", "efficiency", "cdump");
        s.cheat(Team.sharded);
        s.place("mass-driver", 10, 10, 0);
        s.place("mass-driver", 14, 10, 0);
        s.place("mass-driver", 40, 10, 0);
        s.enabled(40, 10, false);
        s.config(10, 10, new Point2(30, 0));
        s.config(14, 10, new Point2(26, 0));
        s.place("unloader", 12, 10, 0);
        s.items(10, 10, "copper", 60);
        s.items(14, 10, "copper", 21);
        s.items(14, 10, "lead", 9);
        s.step(120, 6, 1f);
        s.place("conveyor", 12, 11, 1);
        s.place("container", 12, 8, 0);
        s.items(12, 8, "sand", 30);
        s.step(120, 6, 1.3f);
        s.config(12, 10, content.item("lead"));
        s.step(90, 6, 0.7f);
        s.reread();
        out.add(s.end());

        // A core with vaults and unloaders, a second core sharing them, incineration, and a core that changes team.
        s = start("cores", 50, 40);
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

        // The same as a server and as a client: a captured core is sent again, and a client only shows what burns.
        s = start("cores online", 40, 24);
        s.rule("coreCapture", true);
        s.place("core-shard", 10, 9, 0);
        s.place("router", 12, 9, 0);
        s.place("core-bastion", 28, 12, 0);
        s.place("router", 31, 12, 0);
        s.items(10, 9, "copper", 5990);
        s.seen(true);
        for(String as : new String[]{"server", "client"}){
            for(boolean burns : new boolean[]{false, true}){
                s.online(as);
                s.rule("coreIncinerates", burns);
                s.offer(12, 9, 10, 9, "copper", 30);
                s.offer(12, 9, 10, 9, "lead", 3);
                s.offer(31, 12, 28, 12, "beryllium", 3);
                s.offer(31, 12, 28, 12, "sand", 12);
                s.step(3, 1, 1f);
            }
        }
        s.counted("copper", "lead", "beryllium", "sand");
        s.fallen(10, 9, Team.crux);
        s.step(3, 1, 1f);
        s.online("server");
        s.fallen(10, 9, Team.crux);
        s.step(3, 1, 1f);
        s.online("local");
        s.fallen(28, 12, Team.crux);
        s.step(3, 1, 1f);
        s.reread();
        out.add(s.end());

        // A client whose own core is hit.
        s = start("own cores hit", 40, 24);
        s.place("core-shard", 10, 9, 0);
        s.place("core-shard", 20, 12, 0, Team.crux);
        s.place("core-shard", 10, 18, 0);
        s.place("router", 22, 12, 0, Team.crux);
        s.offer(22, 12, 20, 12, "copper", 4);
        s.counted("copper");
        s.rule("coreCapture", true);
        s.seen(true);
        s.hit(10, 9, Team.crux, 300f);
        s.own(true);
        s.hit(10, 9, Team.crux, 300f);
        s.hit(20, 12, Team.sharded, 300f);
        s.hit(10, 9, null, 40f);
        s.step(3, 1, 1f);
        // They fall: to whoever last hit them, which no side of one's own and no one is. The last core of the player's own
        // would sound a game over.
        s.hit(20, 12, Team.sharded, 100000f);
        s.hit(10, 9, Team.sharded, 40f);
        s.hit(10, 9, null, 100000f);
        s.step(20, 10, 1f);
        s.rule("canGameOver", false);
        s.hit(10, 18, Team.crux, 100000f);
        s.step(3, 1, 1f);
        out.add(s.end());

        // Cores of each size that launch and land.
        s = start("cores launching", 40, 20);
        s.place("core-shard", 5, 5, 0);
        s.place("core-foundation", 14, 9, 0, Team.crux);
        s.place("core-nucleus", 28, 9, 0);
        s.step(7, 7, 1.3f);
        s.seen(true);
        s.launch(5, 5);
        s.launch(14, 9);
        s.launch(28, 9);
        s.step(2, 1, 1f);
        out.add(s.end());

        // A core that changes sides as it falls, then can't be hurt for a while; and one that is just gone.
        s = start("cores falling", 40, 24);
        s.rule("coreCapture", true);
        s.place("core-shard", 10, 9, 0);
        s.items(10, 9, "copper", 900);
        s.items(10, 9, "coal", 300);
        s.place("container", 12, 9, 0);
        s.place("conveyor", 10, 12, 3);
        s.place("conveyor", 7, 9, 0);
        s.place("core-foundation", 28, 12, 0, Team.crux);
        s.items(28, 12, "lead", 700);
        s.sense(10, 9, LAccess.maxUnits, LAccess.itemCapacity);
        s.sense(28, 12, LAccess.maxUnits);
        s.seen(true);
        s.step(4, 2, 1f);
        s.hit(10, 9, Team.crux, 300f);
        s.step(2, 1, 1f);
        s.hit(10, 9, Team.crux, 100000f);
        s.sense(10, 9, LAccess.maxUnits, LAccess.itemCapacity);
        s.step(40, 10, 1f);
        s.hit(10, 9, Team.sharded, 100000f);
        s.step(4, 2, 1f);
        s.seen(false);
        s.rule("coreCapture", false);
        s.rule("damageExplosions", false);
        s.hit(28, 12, Team.sharded, 100000f);
        s.step(40, 10, 1f);
        s.reread();
        out.add(s.end());

        // The wave team's last core of a sector leaves a spawn, but not its last but one, nor a core of the player's.
        s = start("sector cores falling", 40, 24);
        s.campaign(10);
        s.place("core-shard", 6, 9, 0);
        s.place("core-shard", 14, 11, 0);
        s.place("core-shard", 22, 9, 0, Team.crux);
        s.place("core-foundation", 32, 12, 0, Team.crux);
        int[][] fall = {{14, 11}, {22, 9}, {32, 12}, {6, 9}};
        for(int[] at : fall){
            s.hit(at[0], at[1], Team.derelict, 100000f);
            s.overlay(at[0], at[1]);
            s.step(3, 3, 1f);
        }
        s.place("core-shard", 22, 9, 0, Team.crux);
        s.hit(22, 9, Team.derelict, 100000f);
        s.overlay(22, 9);
        s.step(30, 10, 1f);
        s.reread();
        out.add(s.end());

        String[] stores = {"conveyor", "conveyor", "titanium-conveyor", "router", "unloader", "unloader", "sorter", "item-source", "item-void", "duct-unloader",
            "duct", "bridge-conveyor", "duct-bridge", "container"};
        for(int seed = 1; seed <= 4; seed++) out.add(random("random stores " + seed, 200 + seed, 9, stores));
        // The same with cores, which share what the storage by them holds, and burn what they can't.
        String[] cored = {"conveyor", "conveyor", "router", "unloader", "unloader", "unloader", "item-source", "duct-unloader", "container", "container",
            "vault", "core-shard", "reinforced-container"};
        for(int seed = 1; seed <= 3; seed++) out.add(random("random cores " + seed, 600 + seed, 11, cored));

        // Cores with room and without, burning and not, on the wave team's side and with what can't be built with.
        s = start("full cores", 40, 30);
        s.place("core-shard", 8, 8, 0);
        s.place("core-bastion", 24, 8, 0);
        s.place("core-shard", 8, 20, 0, Team.crux);
        s.place("router", 10, 8, 0);
        s.place("router", 6, 8, 0);
        s.place("router", 8, 22, 0, Team.crux);
        s.place("container", 8, 10, 0);
        s.place("container", 24, 12, 0);
        s.command(8, 8, 120f, 33.5f);
        s.rule("coreIncinerates", false);
        s.items(8, 8, "copper", 4290);
        for(int i = 0; i < 2; i++){
            s.offer(10, 8, 8, 8, "copper", 15);
            s.offer(10, 8, 8, 8, "spore-pod", 3);
            s.offer(8, 22, 8, 20, "lead", 3);
            s.offer(10, 8, 24, 8, "spore-pod", 3);
            s.offer(10, 8, 24, 8, "beryllium", 3);
            s.offer(8, 8, 8, 10, "copper", 2);
            s.stack(8, 8, "copper", 5000);
            s.stack(8, 8, "coal", 5000);
            s.stack(24, 8, "coal", 50);
            s.stack(8, 10, "lead", 5000);
            s.stack(8, 20, "titanium", 5000);
            s.seen(true);
        s.step(10, 5, 1f);
            s.rule("coreIncinerates", true);
        }
        s.rule("onlyDepositCore", true);
        for(int[] at : new int[][]{{8, 8}, {8, 10}, {24, 8}, {24, 12}, {8, 20}, {10, 8}}) s.ask(at[0], at[1]);
        s.rule("onlyDepositCore", false);
        s.rule("allowCoreUnloaders", false);
        s.ask(8, 8);
        s.rule("allowCoreUnloaders", true);
        s.place("container", 32, 20, 0);
        s.place("container", 34, 20, 0);
        s.place("vault", 33, 24, 0);
        s.items(32, 20, "copper", 200);
        s.items(34, 20, "copper", 150);
        s.items(34, 20, "lead", 299);
        s.items(33, 24, "lead", 3);
        s.overwrote(32, 20, 34, 20, 8, 10, 10, 8, 32, 20);
        s.overwrote(33, 24, 34, 20, 32, 20);
        s.overwrote(8, 10, 34, 20);
        s.set(8, 8, "copper", 20);
        s.set(8, 10, "graphite", 77);
        s.sense(8, 8, LAccess.itemCapacity, LAccess.totalItems);
        s.place("vault", 11, 8, 0);
        s.place("core-foundation", 8, 8, 0);
        s.step(30, 10, 1f);
        s.team(8, 20, Team.sharded);
        s.remove(24, 8);
        s.step(20, 10, 1f);
        s.team(8, 20, Team.crux);
        s.remove(8, 8);
        s.remove(8, 20);
        s.step(20, 10, 1f);
        s.reread();
        out.add(s.end());
        // Cores placed by storage that holds items already, filled to the last item, commanded, and given to other teams.
        s = start("cores by full storage", 40, 30);
        s.rule("coreIncinerates", false);
        s.place("container", 8, 10, 0);
        s.items(8, 10, "copper", 299);
        s.items(8, 10, "lead", 20);
        s.place("vault", 11, 8, 0);
        s.items(11, 8, "copper", 40);
        s.place("container", 11, 13, 0);
        s.items(11, 13, "sand", 5);
        s.place("core-shard", 8, 8, 0);
        s.place("router", 6, 8, 0);
        s.stack(8, 8, "copper", 4957);
        s.offer(6, 8, 8, 8, "copper", 8);
        s.offer(6, 8, 8, 8, "lead", 2);
        s.step(4, 2, 1f);
        s.place("container", 8, 5, 0);
        s.items(8, 5, "titanium", 33);
        s.place("core-foundation", 24, 20, 0);
        s.items(24, 20, "coal", 9);
        s.command(8, 8, 120f, 33.5f);
        s.command(24, 20, -4f, 0f);
        s.reread();
        s.config(24, 20, Team.crux.id);
        s.rule("coreBuildAndConfig", true);
        s.config(24, 20, null);
        s.step(4, 2, 1f);
        s.config(24, 20, Team.crux.id);
        s.step(4, 2, 1f);
        s.remove(8, 8);
        s.step(4, 2, 1f);
        s.reread();
        out.add(s.end());

        // What a sector counts of its cores' items: handled, stacked, taken out by unloaders and units, and burnt.
        s = start("campaign cores", 40, 30);
        s.campaign(10);
        s.place("core-shard", 8, 8, 0);
        s.place("container", 8, 10, 0);
        s.place("core-bastion", 24, 8, 0);
        s.place("core-shard", 8, 20, 0, Team.crux);
        s.place("core-shard", 24, 20, 0, Team.crux);
        s.place("router", 10, 8, 0);
        s.place("router", 10, 20, 0, Team.crux);
        s.place("router", 27, 8, 0);
        s.seen(true);
        s.offer(10, 8, 8, 8, "copper", 5);
        s.offer(10, 20, 8, 20, "titanium", 5);
        s.offer(27, 8, 24, 8, "spore-pod", 3);
        s.offer(27, 8, 24, 8, "beryllium", 2);
        s.stack(8, 8, "lead", 100);
        s.stack(24, 8, "coal", 30);
        s.stack(8, 20, "scrap", 70);
        s.coreDeltas();
        s.unstack(8, 8, "lead", 13);
        s.unstack(8, 10, "lead", 9);
        s.unstack(8, 20, "scrap", 3);
        s.stack(8, 8, "copper", 100000);
        s.stack(8, 10, "graphite", 40);
        s.coreDeltas();
        s.place("unloader", 6, 8, 0);
        s.place("conveyor", 5, 8, 2);
        s.place("unloader", 6, 20, 0, Team.crux);
        s.place("conveyor", 5, 20, 2, Team.crux);
        s.place("duct-unloader", 8, 6, 3);
        s.place("duct", 8, 5, 3);
        s.place("duct-unloader", 8, 18, 3, Team.crux);
        s.place("duct", 8, 17, 3, Team.crux);
        s.taken(8, 8, "copper");
        s.taken(8, 10, "graphite");
        s.taken(8, 20, "titanium");
        s.step(40, 10, 1f);
        s.coreDeltas();
        s.reread();
        out.add(s.end());

        // A power source feeds what it links to until it's turned off; a derelict one may never update, so it gives nothing.
        s = start("power sources", 40, 24);
        s.watch("power-source", "enabled");
        s.watch("mass-driver", "efficiency", "enabled");
        s.watch("power-node", "enabled");
        s.place("power-source", 6, 6, 0);
        s.place("mass-driver", 10, 6, 0);
        s.place("battery", 6, 9, 0);
        s.place("battery", 14, 14, 0);
        s.place("power-node", 12, 10, 0);
        s.place("power-source", 24, 6, 0, Team.derelict);
        s.place("mass-driver", 28, 6, 0, Team.derelict);
        s.place("power-source", 24, 16, 0);
        s.place("mass-driver", 28, 16, 0);
        s.place("power-void", 24, 13, 0);
        s.step(3, 1, 1f);
        s.config(6, 6, Point2.pack(10, 6));
        s.config(6, 6, Point2.pack(12, 10));
        s.config(24, 16, Point2.pack(28, 16));
        s.step(3, 1, 1f);
        s.config(12, 10, Point2.pack(14, 14));
        s.config(6, 6, Point2.pack(6, 9));
        s.step(4, 2, 1f);
        s.enabled(6, 6, false);
        s.step(40, 10, 1f);
        s.config(24, 16, Point2.pack(24, 13));
        s.step(4, 2, 1f);
        s.enabled(6, 6, true);
        s.remove(12, 10);
        s.step(4, 2, 1f);
        s.team(24, 16, Team.derelict);
        s.reread();
        s.step(4, 2, 1f);
        out.add(s.end());
        return out;
    }

    /** distributionmenus.json: what a client's player sees of the lane's blocks, by way of VectorsPayloads' MenuScenario. */
    static class Menus{
        static final List<String> log = new ArrayList<>();

        static class Shown extends UI{
            @Override
            public void announce(String text, float duration){
                log.add(text + " for " + duration);
            }
        }

        static class Info extends mindustry.ui.dialogs.ContentInfoDialog{
            @Override
            public void show(UnlockableContent content){
                log.add("show " + content.name);
            }
        }

        /** Says which tiles are drawn again. */
        static class Redrawn extends BlockRenderer{
            @Override
            public void recacheBuilding(BuildingCacheLayer layer, Tile tile){
                VectorsPayloads.Menus.log.add("redraw " + layer + " " + tile.x + " " + tile.y);
            }
        }

        static class Mapped extends MinimapRenderer{
            @Override
            public void update(Tile tile){
                VectorsPayloads.Menus.log.add("map " + tile.x + " " + tile.y);
            }
        }

        static class World extends VectorsPayloads.MenuScenario{
            World(String name, int w, int h){
                super(name, w, h);
            }

            @Override
            void menu(int x, int y, String... acts) throws Exception{
                renderer = (Renderer)VectorsPayloads.unmade(Renderer.class);
                VectorsPayloads.field(Renderer.class, renderer, "blocks", VectorsPayloads.unmade(Redrawn.class));
                VectorsPayloads.field(Renderer.class, renderer, "minimap", VectorsPayloads.unmade(Mapped.class));
                super.menu(x, y, acts);
                renderer = null;
            }

            static CoreBlock.CoreBuild core(int x, int y){
                return (CoreBlock.CoreBuild)world.build(x, y);
            }

            /** The table of a core's unit in its stats, as it is and once "?" is clicked. */
            void unitStat(String name, String unitName, boolean console, boolean unlocked) throws Exception{
                CoreBlock block = (CoreBlock)content.block(name);
                block.unitType.localizedName = unitName;
                Core.settings.put("console", console);
                VectorsPayloads.field(UnlockableContent.class, block.unitType, "unlocked", unlocked);
                ui = (UI)VectorsPayloads.unmade(Shown.class);
                ui.content = (Info)VectorsPayloads.unmade(Info.class);
                log.clear();
                var table = new arc.scene.ui.layout.Table();
                Core.scene.add(table);
                block.checkStats();
                for(var in : block.stats.toMap().values()){
                    if(in.containsKey(mindustry.world.meta.Stat.unitType)) in.get(mindustry.world.meta.Stat.unitType).first().display(table);
                }
                table.pack();
                Core.scene.act(1f / 60f);
                var button = VectorsPayloads.Menus.all(table, arc.scene.ui.TextButton.class).first();
                button.fireClick();
                op("unitStat", "\"block\": " + quote(name) + ", \"name\": " + quote(unitName) + ", \"console\": " + console + ", \"unlocked\": " + unlocked
                    + ", \"out\": [" + quote(VectorsPayloads.Menus.tree(table)) + ", " + button.visible + ", " + quote(log.toString()) + "]");
                table.remove();
                Core.settings.remove("console");
            }

            /** The color of each button of a core's teams, and whether the configuration hides. */
            void teams(int x, int y) throws Exception{
                var table = new arc.scene.ui.layout.Table();
                core(x, y).buildConfiguration(table);
                StringJoiner colors = new StringJoiner(", ", "[", "]");
                for(var button : VectorsPayloads.Menus.all(table, arc.scene.ui.ImageButton.class)) colors.add("" + (button.getStyle().imageUpColor.rgba() & 0xffffffffL));
                op("teams", at(x, y) + ", \"out\": [" + colors + ", " + core(x, y).shouldHideConfigure(player) + "]");
            }

            /**
             * A core as a launch or a landing begins: its sound, and each tick the image over the screen (its alpha, null once
             * it's gone, and whether it is over the loading screen), the effects, the shake, the thrusters and the text told.
             */
            void fade(int x, int y, boolean launching, boolean leaving, int sector, String preset, boolean info, int menuAt, String... resources) throws Exception{
                var b = core(x, y);
                CoreBlock block = (CoreBlock)b.block;
                Object[] was = {Core.camera, renderer, ui, block.landSound, block.launchSound, showSectorLandInfo};
                log.clear();
                for(int i = 0; i < 2; i++){
                    String name = i == 0 ? "land" : "launch";
                    var sound = new arc.audio.Sound(){
                        @Override
                        public int at(float x, float y, float pitch, float volume){
                            log.add(name + " " + bits(x) + " " + bits(y) + " " + bits(pitch) + " " + bits(volume));
                            return 0;
                        }
                    };
                    if(i == 0) block.landSound = sound;
                    else block.launchSound = sound;
                }
                Core.camera = new arc.graphics.Camera();
                Core.camera.width = Core.camera.height = 10000f;
                Core.camera.position.set(100f, 50f);
                renderer = (Renderer)VectorsPayloads.unmade(VectorsPayloads.Scenario.Show.class);
                renderer.enableEffects = true;
                VectorsPayloads.field(Renderer.class, renderer, "launching", leaving);
                ui = (UI)VectorsPayloads.unmade(Shown.class);
                ui.loadfrag = (mindustry.ui.fragments.LoadingFragment)VectorsPayloads.unmade(VectorsPayloads.Scenario.NoLoad.class);
                var over = new arc.scene.ui.layout.Table();
                VectorsPayloads.field(mindustry.ui.fragments.LoadingFragment.class, ui.loadfrag, "table", over);
                Core.scene.add(over);
                showSectorLandInfo = info;
                Sector at = sector == -1 ? null : mindustry.content.Planets.serpulo.sectors.get(sector);
                state.rules.sector = at;
                SectorInfo own = at == null ? null : at.info;
                SectorPreset of = at == null ? null : at.preset;
                if(at != null){
                    at.info = new SectorInfo();
                    at.info.name = "Landing " + sector;
                    for(String name : resources) at.info.resources.add(content.item(name));
                    at.preset = null;
                    if(!preset.isEmpty()){
                        at.preset = (SectorPreset)VectorsPayloads.unmade(SectorPreset.class);
                        at.preset.showSectorLandInfo = preset.equals("tells");
                    }
                }
                Map<Effect, String> effects = new IdentityHashMap<>();
                for(Field f : mindustry.content.Fx.class.getFields()) if(f.get(null) instanceof Effect e) effects.put(e, f.getName());
                Time.setDeltaProvider(() -> 1f);
                b.thrusterTime = 0f;
                headless = false;
                b.beginLaunch(launching);
                var image = (arc.scene.ui.Image)Core.scene.root.getChildren().peek();
                Core.scene.add(new arc.scene.Element());
                String begun = "[" + quote(image.touchable.name()) + ", " + image.fillParent + ", " + bits(image.color.a) + ", " + quote("" + log) + ", " + bits((Float)VectorsPayloads.Draws.field(b.getClass(), "cloudSeed").get(b)) + "]";
                log.clear();
                StringJoiner ticks = new StringJoiner(",\n", "[\n", "\n]");
                for(int i = 0; i < 175; i++){
                    if(i == menuAt) state.set(GameState.State.menu);
                    Time.update();
                    Core.scene.act(1f / 60f);
                    for(EffectState e : Groups.effect.copy(new Seq<>())){
                        log.add(effects.get(e.effect) + " " + bits(e.x) + " " + bits(e.y) + " " + bits(e.rotation));
                        e.remove();
                    }
                    float shook = (Float)VectorsPayloads.Draws.field(Renderer.class, "shakeIntensity").get(renderer);
                    if(shook != 0f) log.add("shake " + bits(shook) + " " + bits((Float)VectorsPayloads.Draws.field(Renderer.class, "shakeTime").get(renderer)));
                    VectorsPayloads.field(Renderer.class, renderer, "shakeIntensity", 0f);
                    VectorsPayloads.field(Renderer.class, renderer, "shakeTime", 0f);
                    ticks.add("[" + (image.parent == null ? "null" : bits(image.color.a)) + ", " + (image.getZIndex() - over.getZIndex()) + ", " + bits(b.thrusterTime) + ", " + quote("" + log) + "]");
                    log.clear();
                }
                state.set(GameState.State.playing);
                headless = true;
                image.remove();
                over.remove();
                Time.clear();
                if(at != null){
                    at.info = own;
                    at.preset = of;
                }
                state.rules.sector = null;
                Core.camera = (arc.graphics.Camera)was[0];
                renderer = (Renderer)was[1];
                ui = (UI)was[2];
                block.landSound = (arc.audio.Sound)was[3];
                block.launchSound = (arc.audio.Sound)was[4];
                showSectorLandInfo = (Boolean)was[5];
                StringJoiner names = new StringJoiner(", ", "[", "]");
                for(String name : resources) names.add(quote(name));
                op("fade", at(x, y) + ", \"launching\": " + launching + ", \"leaving\": " + leaving + ", \"sector\": " + sector + ", \"preset\": " + quote(preset) + ", \"info\": " + info
                    + ", \"menuAt\": " + menuAt + ", \"resources\": " + names + ", \"begun\": " + begun + ", \"ticks\": " + ticks);
            }
        }

        static List<String> all() throws Exception{
            VectorsPayloads.Menus.setup();
            mindustry.ui.Styles.clearTogglei = VectorsPayloads.Menus.button("clearTogglei");
            mindustry.ui.Styles.grayPanel = VectorsPower.Trees.drawable("panel");
            mindustry.ui.Styles.flatBordert = new arc.scene.ui.TextButton.TextButtonStyle();
            mindustry.ui.Styles.flatBordert.font = VectorsPayloads.Menus.font();
            mindustry.ui.Styles.flatBordert.up = VectorsPower.Trees.drawable("bordered");
            Core.bundle.getProperties().put("bar.capacity", "holds {0}");
            Core.bundle.getProperties().put("sectors.resources", "Has:");
            UI.thousands = "k";
            UI.millions = "m";
            UI.billions = "b";
            @SuppressWarnings("unchecked")
            var icons = (ObjectMap<String, String>)VectorsPayloads.Draws.field(mindustry.ui.Fonts.class, "stringIcons").get(null);
            icons.put("copper", "<copper>");
            icons.put("titanium", "<titanium>");

            List<String> out = new ArrayList<>();
            String[] pickers = {"sorter", "inverted-sorter", "unloader", "item-source", "liquid-source", "duct-unloader", "duct-router"};
            World s = new World("the pickers", 60, 20);
            for(int i = 0; i < pickers.length; i++){
                String planet = pickers[i].startsWith("duct") ? "erekir" : "serpulo";
                s.planet(planet);
                s.place(pickers[i], 4 + i * 7, 8, 0);
                s.menu(4 + i * 7, 8, "wait", "click 2", "wait", "click 3", "wait", "click 3", "wait");
                s.planet(planet.equals("serpulo") ? "erekir" : "serpulo");
                s.menu(4 + i * 7, 8, "click 1", "wait");
            }
            // One picked before, and a planet that shows everything, whose items take a scroll.
            s.planet("sun");
            s.config(4, 8, content.item("titanium"));
            s.menu(4, 8, "scroll 40", "wait", "click 17", "leave");
            s.menu(4, 8, "wait", "pass");
            out.add(s.end());

            s = new World("a core's teams", 60, 40);
            s.place("core-shard", 8, 8, 0);
            s.menu(8, 8);
            s.teams(8, 8);
            s.rule("coreBuildAndConfig", true);
            // The only core of the players' team keeps it.
            s.menu(8, 8);
            s.teams(8, 8);
            s.place("core-foundation", 20, 8, 0);
            s.place("core-nucleus", 34, 8, 0, Team.crux);
            s.place("core-shard", 48, 8, 0);
            s.teams(8, 8);
            s.menu(8, 8, "wait", "click 2", "wait", "click 2", "wait", "click 5", "wait");
            s.menu(20, 8, "wait", "click 3", "wait");
            s.menu(34, 8, "wait", "click 0", "scroll 10", "wait", "click 1", "wait");
            s.teams(34, 8);
            out.add(s.end());

            s = new World("the bars", 90, 60);
            String[] names = {"conveyor", "titanium-conveyor", "armored-conveyor", "plastanium-conveyor", "junction", "bridge-conveyor", "phase-conveyor", "sorter", "inverted-sorter", "router", "distributor", "overflow-gate", "underflow-gate",
                "mass-driver", "duct", "armored-duct", "duct-router", "overflow-duct", "underflow-duct", "duct-bridge", "duct-unloader", "surge-conveyor", "surge-router", "container", "vault", "unloader", "reinforced-container", "reinforced-vault",
                "item-source", "item-void", "liquid-source", "liquid-void", "power-source", "power-void", "reinforced-bridge-conduit"};
            for(int i = 0; i < names.length; i++){
                int x = 5 + i % 10 * 8, y = 5 + i / 10 * 8;
                s.place(names[i], x, y, 0);
                s.bars(x, y);
            }
            String[] cores = {"core-shard", "core-foundation", "core-nucleus", "core-bastion", "core-citadel", "core-acropolis"};
            for(int i = 0; i < cores.length; i++){
                int x = 8 + i * 13, y = 50;
                s.place(cores[i], x, y, 0, Team.get(i + 1));
                s.bars(x, y);
                s.items(x, y, "copper", 1234 * (i + 1));
                s.items(x, y, "lead", 77);
                s.bars(x, y);
            }
            // A container by the core is more room.
            s.place("container", 11, 50, 0, Team.get(1));
            s.bars(8, 50);
            // In a campaign only what's unlocked counts.
            s.campaign(20, 21, "copper", 0f);
            for(String name : new String[]{"copper", "lead", "sand"}) s.unlock("item", name, true);
            s.bars(8, 50);
            out.add(s.end());

            s = new World("a core's unit in its stats", 20, 20);
            s.unitStat("core-shard", "Alpha", false, true);
            s.unitStat("core-foundation", "Beta", true, false);
            s.unitStat("core-bastion", "Evoke", true, true);
            s.campaign(20, 21, "copper", 0f);
            s.unitStat("core-foundation", "Beta", false, false);
            s.unitStat("core-foundation", "Beta", false, true);
            out.add(s.end());

            s = new World("a core lands and launches", 30, 30);
            s.place("core-shard", 12, 12, 0);
            s.place("core-citadel", 20, 20, 0);
            s.fade(12, 12, false, false, -1, "", true, -1);
            s.fade(12, 12, true, true, -1, "", true, -1);
            s.fade(20, 20, true, false, 20, "", true, -1);
            s.fade(20, 20, false, false, 20, "", true, -1, "copper", "titanium", "sand");
            s.fade(12, 12, false, false, 20, "tells", true, -1, "titanium");
            s.fade(12, 12, false, false, 20, "keeps", true, -1, "titanium");
            s.fade(12, 12, false, false, 20, "", false, -1, "titanium");
            s.fade(12, 12, false, false, -1, "", true, 10);
            s.fade(12, 12, true, true, 20, "", true, 150);
            out.add(s.end());
            return out;
        }
    }
}

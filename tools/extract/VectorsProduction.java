// Rodustry: original file (GPL-3.0).
// Test vectors for the production lane: what upstream's crafters, drills, separators, incinerators, heat and legacy
// blocks do in small headless worlds, written to RODUSTRY_OUT/vectors/productionworld.json. tests/productionreplay.luau
// replays each scenario in the port and holds it to these numbers bit for bit.
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsProduction.java
//
// A scenario is a list of ops, run here as they are listed (Scenario's methods) and again by the replay. "step" runs n
// ticks of a fixed delta and samples every so many. A tick updates every building once, by position, and nothing else:
// no power graph runs, so a building's power satisfaction stays what the "power" op set. A sample holds the buildings,
// by position, as [pos, bytes, watched], where bytes are what writeAll writes and watched are the fields WATCHED names
// for its class, which a save doesn't hold; the effects and sounds the blocks made since the last one, as
// [block, field, x, y, rotation, rgba] and [block, "drillSound", x, y, pitch, volume]; and the random state, which
// proves the draws and their order. A float is its bits as an unsigned int, a tile or a building its position.
//
// The environment blocks get a file of their own, RODUSTRY_OUT/vectors/environment.json (environment()): a map of floors,
// overlays and walls, and what every block on it answers about every tile, for tests/environmentreplay.luau.
//
// What the drills, incinerators and environment blocks draw gets one too, RODUSTRY_OUT/vectors/productiondraws.json (Draws).
//
// Upstream walks its neighbors through an ObjectSet of buildings, which orders by identity hash and so differs from
// run to run. Before every tick, both sides sort each building's proximity by position.
package rodustry;

import arc.*;
import arc.audio.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.logic.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.environment.*;
import mindustry.world.blocks.heat.*;
import mindustry.world.blocks.legacy.*;
import mindustry.world.blocks.payloads.*;
import mindustry.world.blocks.production.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Files;
import java.nio.file.*;
import java.util.*;

import static mindustry.Vars.*;

public class VectorsProduction{
    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);
        launch();
        try{
            Files.write(dir.resolve("productionworld.json"), scenarios().getBytes(StandardCharsets.UTF_8));
            Files.write(dir.resolve("environment.json"), environment().getBytes(StandardCharsets.UTF_8));
            Files.write(dir.resolve("productiondraws.json"), Draws.write().getBytes(StandardCharsets.UTF_8));
        }finally{
            Time.setDeltaProvider(() -> Math.min(Core.graphics.getDeltaTime() * 60f, 3f));
        }
    }

    /** Starts Mindustry headless, as ParityRun does, then stops its loop so this thread steps it. */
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
                world = new World();
                content.createBaseContent();
                testBlocks();
                add(logic = new Logic());
                add(netServer = new NetServer());
                content.init();
                try{
                    for(Block block : content.blocks()) record(block);
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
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

    /** What the blocks' effects and sounds did since the last sample. */
    static final Seq<String> made = new Seq<>();

    /** Puts recorders in a block's effect and sound fields. An effect that isn't in Effect.all leaves the content dump,
     * which may run in this process too, as it was. */
    static void record(Block block) throws Exception{
        if(!(block instanceof GenericCrafter || block instanceof Drill || block instanceof WallCrafter || block instanceof Incinerator || block instanceof ItemIncinerator || block instanceof SteamVent)) return;
        for(String name : new String[]{"craftEffect", "updateEffect", "drillEffect", "effect"}){
            Field field;
            try{
                field = Scenario.findField(block.getClass(), name);
            }catch(NoSuchFieldException e){
                continue;
            }
            field.set(block, new Effect(){
                @Override
                public void create(float x, float y, float rotation, Color color, Object data){
                    made.add("[" + quote(block.name) + ", " + quote(name) + ", " + bits(x) + ", " + bits(y) + ", " + bits(rotation) + ", " + (color.rgba() & 0xffffffffL) + "]");
                }
            });
            Effect.all.pop();
        }
        if(block instanceof BurstDrill drill){
            drill.drillSound = new Sound(){
                @Override
                public int at(float x, float y, float pitch, float volume){
                    made.add("[" + quote(block.name) + ", \"drillSound\", " + bits(x) + ", " + bits(y) + ", " + bits(pitch) + ", " + bits(volume) + "]");
                    return 0;
                }
            };
        }
    }

    /** Takes any item up to its capacity. */
    public static class TestSink extends Block{
        public TestSink(String name){
            super(name);
            update = hasItems = true;
        }

        public class TestSinkBuild extends Building{
            @Override
            public boolean acceptItem(Building source, Item item){
                return items.get(item) < getMaximumAccepted(item);
            }
        }
    }

    /** Takes any liquid up to its capacity. */
    public static class TestTank extends Block{
        public TestTank(String name){
            super(name);
            update = hasLiquids = true;
        }

        public class TestTankBuild extends Building{
            @Override
            public boolean acceptLiquid(Building source, Liquid liquid){
                return true;
            }
        }
    }

    /** The blocks around the ones under test, and settings no content block has. The replay makes the same ones, in this
     * order. */
    static void testBlocks(){
        new TestSink("test-sink"){{
            itemCapacity = 5;
        }};
        new TestSink("test-chest"){{
            itemCapacity = 1000;
        }};
        new TestTank("test-tank"){{
            liquidCapacity = 9f;
        }};
        // two liquids, and full means either of them is
        new GenericCrafter("test-strict"){{
            size = 2;
            hasLiquids = true;
            liquidCapacity = 6f;
            craftTime = 7f;
            dumpExtraLiquid = false;
            outputLiquids = LiquidStack.with(Liquids.water, 0.3f, Liquids.slag, 0.11f);
            liquidOutputDirections = new int[]{0};
        }};
        // two liquids, and full means both are
        new GenericCrafter("test-extra"){{
            size = 2;
            hasLiquids = true;
            liquidCapacity = 6f;
            craftTime = 7f;
            outputLiquids = LiquidStack.with(Liquids.water, 0.3f, Liquids.slag, 0.11f);
            liquidOutputDirections = new int[]{0, 2};
        }};
        // runs on past a full tank, and makes three items a craft
        new GenericCrafter("test-spill"){{
            liquidCapacity = 2f;
            itemCapacity = 8;
            craftTime = 5f;
            ignoreLiquidFullness = true;
            outputLiquid = new LiquidStack(Liquids.oil, 0.07f);
            outputItems = ItemStack.with(Items.copper, 2, Items.lead, 1);
            updateEffectChance = 0.3f;
            updateEffectSpread = 3f;
        }};
        // speed and yield both follow the floor, and so does what it drinks
        new AttributeCrafter("test-yield"){{
            size = 2;
            craftTime = 11f;
            hasLiquids = true;
            liquidCapacity = 20f;
            attribute = Attribute.spores;
            baseEfficiency = 0.4f;
            boostScale = 0.3f;
            maxBoost = 1.7f;
            outputScale = 0.45f;
            minEfficiency = 0.9f;
            scaleLiquidConsumption = true;
            outputItems = ItemStack.with(Items.sand, 1, Items.coal, 2);
            consumeLiquid(Liquids.water, 0.05f);
        }};
        new HeatCrafter("test-overheat"){{
            size = 2;
            craftTime = 13f;
            heatRequirement = 3f;
            overheatScale = 0.4f;
            maxEfficiency = 1.9f;
            outputItem = new ItemStack(Items.silicon, 1);
        }};
        // needs no heat at all
        new HeatCrafter("test-coldheat"){{
            craftTime = 9f;
            heatRequirement = 0f;
            outputItem = new ItemStack(Items.silicon, 1);
        }};
        new Drill("test-drill"){{
            size = 2;
            tier = 2;
            drillTime = 40f;
            hardnessDrillMultiplier = 3f;
            itemCapacity = 6;
            blockedItem = Items.sand;
            updateEffectChance = 0.4f;
            drillEffectChance = 0.7f;
            drillMultipliers.put(Items.lead, 1.7f);
            consumeLiquid(Liquids.water, 0.03f).boost();
        }};
        new BurstDrill("test-burst"){{
            size = 2;
            tier = 3;
            drillTime = 35f;
            itemCapacity = 9;
            shake = 0f;
            drillEffectRnd = 2f;
            liquidBoostIntensity = 1.75f;
            drillMultipliers.put(Items.copper, 0.8f);
            consumeLiquid(Liquids.water, 0.03f).boost();
        }};
        new BeamDrill("test-beam"){{
            size = 3;
            tier = 4;
            range = 4;
            drillTime = 23f;
            itemCapacity = 7;
            blockedItem = Items.beryllium;
            drillMultipliers.put(Items.graphite, 1.3f);
            consumeLiquid(Liquids.water, 0.03f).boost();
        }};
        new WallCrafter("test-grinder"){{
            size = 2;
            drillTime = 17f;
            itemCapacity = 6;
            updateEffectChance = 0.5f;
            boostItemUseTime = 19f;
            itemConsumer = consumeItem(Items.graphite).boost();
        }};
        // for environment(): no content block is tiled
        new TiledFloor("test-tiles", 2, 4).mapColor.set(0.31f, 0.52f, 0.93f);
        new TiledFloor("test-tiles-small");
        new TiledWall("test-tiled-wall", 0, 5);
        // content's own factories are replaced by blocks that need units
        new LegacyUnitFactory("test-legacy-factory"){{
            size = 2;
            replacement = Blocks.graphitePress;
        }};
        // over its need with little heat, and short of it with none
        new HeatCrafter("test-warm"){{
            craftTime = 9f;
            heatRequirement = 1f;
            overheatScale = 0.5f;
            maxEfficiency = 3f;
            outputItem = new ItemStack(Items.silicon, 1);
        }};
        // for Draws: no content floor is parts of a large texture
        new Floor("test-tiling"){{
            tilingVariants = 2;
        }};
        new Floor("test-tiling-uneven", 0){{
            tilingVariants = 2;
        }};
        // no content block is one
        new WobbleProp("test-wobble"){{
            variants = 2;
            wscl = 17f;
            wmag = 0.7f;
            wtscl = 1.3f;
            wmag2 = 1.9f;
        }};
        // no content block has these variants
        new TreeBlock("test-tree").variants = 3;
        new TallBlock("test-tall").variants = 1;
        new TallBlock("test-tall-plain").variants = 0;
        new StaticWall("test-wall-plain").variants = 0;
        new StaticWall("test-wall-one").variants = 1;
        new Prop("test-prop").variants = 0;
        new Prop("test-prop-one").variants = 1;
        new Seaweed("test-weed").variants = 0;
        new Seaweed("test-weed-one").variants = 1;
        new StaticTree("test-pine").variants = 1;
        new WobbleProp("test-wobble-plain").variants = 0;
        new WobbleProp("test-wobble-one").variants = 1;
        new OverlayFloor("test-overlay").variants = 1;
        new TiledWall("test-tiled-wall-two", 2, 3);
        // no content block makes only one block
        new SingleBlockProducer("test-single"){{
            buildSpeed = 0.7f;
            hasPower = true;
        }};
    }

    /** The fields each building class adds to what a save holds, by the class that declares them. */
    static final Object[][] WATCHED = {
        {Building.class, "efficiency", "optionalEfficiency", "potentialEfficiency", "shouldConsumePower", "timeScale", "cdump"},
        {GenericCrafter.GenericCrafterBuild.class, "totalProgress", "outputAccumulator"},
        {AttributeCrafter.AttributeCrafterBuild.class, "attrsum"},
        {HeatCrafter.HeatCrafterBuild.class, "sideHeat", "heat"},
        {HeatConductor.HeatConductorBuild.class, "sideHeat", "heat"},
        {Drill.DrillBuild.class, "timeDrilled", "lastDrillSpeed", "dominantItems", "dominantItem"},
        {BurstDrill.BurstDrillBuild.class, "smoothProgress", "invertTime"},
        {BeamDrill.BeamDrillBuild.class, "facing", "lasers", "lastItem", "boostWarmup", "lastDrillSpeed", "facingAmount"},
        {Incinerator.IncineratorBuild.class, "heat"},
        {Separator.SeparatorBuild.class, "totalProgress"},
        {WallCrafter.WallCrafterBuild.class, "time", "warmup", "totalTime", "lastEfficiency"},
        {BlockProducer.BlockProducerBuild.class, "progress", "time", "heat"},
    };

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

    static class Scenario{
        final StringBuilder json = new StringBuilder();
        boolean first = true;
        int tick = 0;

        Scenario(String name, int w, int h){
            logic.reset();
            Groups.clear();
            Time.clear();
            // Time's own clock, timeRaw, is private and outlives a scenario, and buildings' timers read it: update() sets
            // it back to 0 when it isn't finite
            Time.delta = Float.POSITIVE_INFINITY;
            Time.update();
            Time.delta = 1f;
            state.envAttrs.clear();
            made.clear();
            Mathf.rand.setSeed(20261223L);
            Tiles tiles = world.resize(w, h);
            world.beginMapLoad();
            tiles.fill();
            for(Tile tile : tiles) tile.setFloor(Blocks.stone.asFloor());
            world.endMapLoad();
            state.set(GameState.State.playing);
            json.append("{\"name\": ").append(quote(name)).append(", \"w\": ").append(w).append(", \"h\": ").append(h);
        }

        void op(String name, String args){
            json.append(first ? ", \"ops\": [\n" : ",\n");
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

        /** Every building, by position. */
        static Seq<Building> buildings(){
            Seq<Building> all = new Seq<>();
            for(Tile tile : world.tiles){
                if(tile.build != null && tile.isCenter()) all.add(tile.build);
            }
            all.sort(Building::pos);
            return all;
        }

        /** Sets the floor, the overlay or the wall of a rectangle of tiles, before any building stands on it. */
        void tiles(String layer, String name, int x, int y, int x2, int y2){
            for(int cy = y; cy <= y2; cy++){
                for(int cx = x; cx <= x2; cx++){
                    Tile tile = world.tile(cx, cy);
                    switch(layer){
                        case "floor" -> tile.setFloor(block(name).asFloor());
                        case "overlay" -> tile.setOverlay(block(name));
                        case "wall" -> tile.setBlock(block(name));
                        default -> throw new IllegalArgumentException(layer);
                    }
                }
            }
            op("tiles", "\"layer\": " + quote(layer) + ", \"block\": " + quote(name) + ", " + at(x, y) + ", \"x2\": " + x2 + ", \"y2\": " + y2);
        }

        void envAttr(String name, float value){
            state.envAttrs.set(Attribute.get(name), value);
            op("envAttr", "\"name\": " + quote(name) + ", \"value\": " + bits(value));
        }

        void cheat(Team team){
            state.rules.teams.get(team).cheat = true;
            op("cheat", "\"team\": " + team.id);
        }

        void put(String name, int x, int y, int rotation, Team team){
            world.tile(x, y).setBlock(block(name), team, rotation);
            op("put", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"rot\": " + rotation + ", \"team\": " + team.id);
        }

        void put(String name, int x, int y, int rotation){
            put(name, x, y, rotation, Team.sharded);
        }

        void put(String name, int x, int y){
            put(name, x, y, 0);
        }

        void remove(int x, int y){
            world.tile(x, y).remove();
            op("remove", at(x, y));
        }

        void enabled(int x, int y, boolean on){
            build(x, y).enabled = on;
            op("enabled", at(x, y) + ", \"value\": " + on);
        }

        /** Whether a client would see it, which the effects ask. */
        void visible(int x, int y){
            build(x, y).wasVisible = true;
            op("visible", at(x, y));
        }

        void power(int x, int y, float value){
            build(x, y).power.status = value;
            op("power", at(x, y) + ", \"value\": " + bits(value));
        }

        void items(int x, int y, Item item, int amount){
            build(x, y).items.add(item, amount);
            op("items", at(x, y) + ", \"item\": " + quote(item.name) + ", \"amount\": " + amount);
        }

        void liquid(int x, int y, Liquid liquid, float amount){
            build(x, y).liquids.add(liquid, amount);
            op("liquid", at(x, y) + ", \"liquid\": " + quote(liquid.name) + ", \"amount\": " + bits(amount));
        }

        void boost(int x, int y, float intensity, float duration){
            build(x, y).applyBoost(intensity, duration);
            op("boost", at(x, y) + ", \"intensity\": " + bits(intensity) + ", \"duration\": " + bits(duration));
        }

        void pickedUp(int x, int y){
            build(x, y).pickedUp();
            op("pickedUp", at(x, y));
        }

        /** Offers an item as a neighbor does, and hands it over if it's taken. */
        void offer(int x, int y, Item item, int times){
            Building b = build(x, y);
            int taken = 0;
            for(int i = 0; i < times; i++){
                if(b.acceptItem(b, item)){
                    b.handleItem(b, item);
                    taken++;
                }
            }
            op("offer", at(x, y) + ", \"item\": " + quote(item.name) + ", \"times\": " + times + ", \"out\": " + taken);
        }

        void offerLiquid(int x, int y, Liquid liquid, float amount, int times){
            Building b = build(x, y);
            int taken = 0;
            for(int i = 0; i < times; i++){
                if(b.acceptLiquid(b, liquid)){
                    b.handleLiquid(b, liquid, amount);
                    taken++;
                }
            }
            op("offerLiquid", at(x, y) + ", \"liquid\": " + quote(liquid.name) + ", \"amount\": " + bits(amount) + ", \"times\": " + times + ", \"out\": " + taken);
        }

        /** Reads a class's own save bytes at a revision; out is how many of them it left. */
        void read(int x, int y, int revision, int... data) throws IOException{
            byte[] bytes = new byte[data.length * 4];
            for(int i = 0; i < bytes.length; i++) bytes[i] = (byte)(data[i / 4] >> (24 - i % 4 * 8));
            ByteArrayInputStream stream = new ByteArrayInputStream(bytes);
            build(x, y).read(new Reads(new DataInputStream(stream)), (byte)revision);
            op("read", at(x, y) + ", \"revision\": " + revision + ", \"data\": " + quote(hex(bytes)) + ", \"left\": " + stream.available());
        }

        /** Reads a class's own save bytes at a revision, and writes the class's own bytes again. */
        void save(int x, int y, int revision, int... data) throws IOException{
            byte[] bytes = new byte[data.length * 4];
            for(int i = 0; i < bytes.length; i++) bytes[i] = (byte)(data[i / 4] >> (24 - i % 4 * 8));
            ByteArrayInputStream in = new ByteArrayInputStream(bytes);
            build(x, y).read(new Reads(new DataInputStream(in)), (byte)revision);
            ByteArrayOutputStream stream = new ByteArrayOutputStream();
            build(x, y).write(new Writes(new DataOutputStream(stream)));
            op("save", at(x, y) + ", \"revision\": " + revision + ", \"data\": " + quote(hex(bytes)) + ", \"left\": " + in.available()
                + ", \"version\": " + build(x, y).version() + ", \"wrote\": " + quote(hex(stream.toByteArray())));
        }

        /** Where a block may stand, over every tile and rotation: a string of 0s and 1s, by rotation, y and x. */
        void canPlace(String name){
            Block block = block(name);
            StringBuilder out = new StringBuilder();
            for(int rotation = 0; rotation < 4; rotation++){
                for(int y = 1; y < world.height() - 2; y++){
                    for(int x = 1; x < world.width() - 2; x++) out.append(block.canPlaceOn(world.tile(x, y), Team.sharded, rotation) ? '1' : '0');
                }
            }
            op("canPlace", "\"block\": " + quote(name) + ", \"out\": " + quote(out.toString()));
        }

        /** WallCrafter.getEfficiency, with the tiles it walks and those it takes from. */
        void wallEfficiency(String name, int x, int y) throws Exception{
            Method method = WallCrafter.class.getDeclaredMethod("getEfficiency", int.class, int.class, int.class, Cons.class, Intc2.class);
            method.setAccessible(true);
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(int rotation = 0; rotation < 4; rotation++){
                StringJoiner walked = new StringJoiner(", ", "[", "]");
                float result = (float)method.invoke(block(name), x, y, rotation, (Cons<Tile>)t -> walked.add("[" + t.x + ", " + t.y + "]"), (Intc2)(cx, cy) -> walked.add("[" + cx + ", " + cy + ", 0]"));
                out.add("[" + bits(result) + ", " + walked + "]");
            }
            op("wallEfficiency", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"out\": " + out);
        }

        /** Whether a crafter's sides turn a conduit away, for each tile that holds one. */
        void rotatedOutput(int x, int y){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(Tile tile : world.tiles) out.add(build(x, y).block.rotatedOutput(x, y, tile) ? "1" : "0");
            op("rotatedOutput", at(x, y) + ", \"out\": " + out + ", \"plain\": " + build(x, y).block.rotatedOutput(x, y));
        }

        /** Every tile that isn't bare stone. */
        String tiles(){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(Tile tile : world.tiles){
                if(tile.block() == Blocks.air && tile.overlay() == Blocks.air && tile.floor() == Blocks.stone) continue;
                out.add("[" + tile.x + ", " + tile.y + ", " + quote(tile.floor().name) + ", " + quote(tile.overlay().name) + ", " + quote(tile.block().name) + ", " + tile.getTeamID()
                    + ", " + (tile.build == null ? -1 : tile.build.rotation) + "]");
            }
            return out.toString();
        }

        void removeSelf(int x, int y){
            ((LegacyBlock)world.tile(x, y).block()).removeSelf(world.tile(x, y));
            op("removeSelf", at(x, y) + ", \"out\": " + tiles());
        }

        void placeEnded(String name, int x, int y){
            Block block = block(name);
            boolean can = block.canPlaceOn(world.tile(x, y), Team.sharded, 0);
            block.placeEnded(world.tile(x, y), null, 0, null);
            op("placeEnded", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"can\": " + can + ", \"out\": " + tiles());
        }

        void step(int n, int every, float delta) throws Exception{
            Time.setDeltaProvider(() -> delta);
            StringJoiner samples = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 1; i <= n; i++){
                tick++;
                state.tick += delta;
                state.updateId++;
                Time.update();
                Seq<Building> all = buildings();
                for(Building b : all) b.proximity.sort(Building::pos);
                for(Building b : all) b.update();
                if(i % every == 0 || i == n) samples.add(sample());
            }
            op("step", "\"n\": " + n + ", \"every\": " + every + ", \"delta\": " + bits(delta) + ", \"samples\": " + samples);
        }

        String sample() throws Exception{
            StringJoiner builds = new StringJoiner(", ", "[", "]");
            for(Building b : buildings()){
                StringJoiner watched = new StringJoiner(", ", "[", "]");
                for(Object[] entry : WATCHED){
                    if(!((Class<?>)entry[0]).isInstance(b)) continue;
                    for(int i = 1; i < entry.length; i++) watched.add(value(findField((Class<?>)entry[0], (String)entry[i]).get(b)));
                }
                builds.add("[" + b.pos() + ", " + quote(bytes(b)) + ", " + watched + "]");
            }
            String effects = "[" + made.toString(", ") + "]";
            made.clear();
            return "{\"tick\": " + tick + ", \"builds\": " + builds + ", \"made\": " + effects + ", \"rand\": " + rand() + "}";
        }

        static String rand(){
            return "[\"" + Long.toHexString(Mathf.rand.getState(0)) + "\", \"" + Long.toHexString(Mathf.rand.getState(1)) + "\"]";
        }

        static String hex(byte[] bytes){
            StringBuilder hex = new StringBuilder();
            for(byte v : bytes) hex.append(Character.forDigit((v >> 4) & 15, 16)).append(Character.forDigit(v & 15, 16));
            return hex.toString();
        }

        static byte[] raw(Building b){
            ByteArrayOutputStream stream = new ByteArrayOutputStream();
            b.writeAll(new Writes(new DataOutputStream(stream)));
            return stream.toByteArray();
        }

        static String bytes(Building b){
            return hex(raw(b));
        }

        static Field findField(Class<?> of, String name) throws NoSuchFieldException{
            for(Class<?> c = of; c != null; c = c.getSuperclass()){
                try{
                    Field f = c.getDeclaredField(name);
                    f.setAccessible(true);
                    return f;
                }catch(NoSuchFieldException ignored){
                }
            }
            throw new NoSuchFieldException(of + "." + name);
        }

        static String value(Object v){
            if(v == null) return "null";
            if(v instanceof Float f) return bits(f);
            if(v instanceof Double d) return bits(d.floatValue());
            if(v instanceof Boolean || v instanceof Integer) return v.toString();
            if(v instanceof Tile t) return t.pos() + "";
            if(v instanceof Item i) return quote(i.name);
            if(v instanceof Block b) return quote(b.name);
            if(v instanceof Enum<?> e) return quote(e.name());
            if(v instanceof Point2 p) return "[" + p.x + ", " + p.y + "]";
            StringJoiner out = new StringJoiner(", ", "[", "]");
            if(v instanceof float[] a){
                for(float x : a) out.add(bits(x));
            }else if(v instanceof Object[] a){
                for(Object x : a) out.add(value(x));
            }else{
                throw new IllegalArgumentException("can't write a " + v.getClass());
            }
            return out.toString();
        }

        /** What every building answers. */
        void ask(){
            StringJoiner builds = new StringJoiner(",\n", "[\n", "\n]");
            for(Building b : buildings()){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(float f : new float[]{b.warmup(), b.totalProgress(), b.progress(), b.ambientVolume(), b.efficiencyScale(), b.getProgressIncrease(60f), b.getProgressIncrease(1f)}) out.add(bits(f));
                out.add(value(b.status())).add(b.shouldConsume() + "").add(b.shouldAmbientSound() + "").add(b.getMaximumAccepted(Items.copper) + "").add(b.version() + "");
                for(LAccess sensor : new LAccess[]{LAccess.progress, LAccess.totalLiquids, LAccess.heat, LAccess.efficiency}) out.add(value(b.sense(sensor)));
                Object item = b.senseObject(LAccess.firstItem);
                out.add(item == Senseable.noSensed ? "\"none\"" : value(item));
                if(b.items != null){
                    for(Item i : new Item[]{Items.copper, Items.coal, Items.scrap}) out.add(b.acceptItem(b, i) + "").add(b.canDump(b, i) + "");
                }
                if(b instanceof HeatBlock h) out.add(bits(h.heat())).add(bits(h.heatFrac()));
                if(b instanceof HeatConsumer h) out.add(value(h.sideHeat())).add(bits(h.heatRequirement()));
                if(b instanceof GenericCrafter.GenericCrafterBuild c) out.add(bits(c.warmupTarget())).add(bits(c.scaleOutput(3f)));
                if(b instanceof AttributeCrafter.AttributeCrafterBuild c) out.add(bits(c.outputMultiplier())).add(bits(c.efficiencyMultiplier()));
                builds.add("[" + b.pos() + ", " + out + "]");
            }
            op("ask", "\"out\": " + builds);
        }

        /** Each building's bytes read into a new building of its block and written again. */
        void reread(){
            StringJoiner builds = new StringJoiner(", ", "[", "]");
            for(Building b : buildings()){
                Building other = b.block.newBuilding().create(b.block, b.team);
                other.tile = b.tile;
                other.readAll(new Reads(new DataInputStream(new ByteArrayInputStream(raw(b)))), b.version());
                builds.add(quote(bytes(other)));
            }
            op("reread", "\"out\": " + builds);
        }

        String end(){
            ask();
            reread();
            return json + "\n], \"rand\": " + rand() + "}";
        }
    }

    static String scenarios() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        Scenario s;

        // One item in, one out: it starves, fills its neighbor and then itself, and speeds up.
        s = new Scenario("press", 14, 14);
        s.put("graphite-press", 5, 5);
        s.put("test-sink", 7, 5);
        s.items(5, 5, Items.coal, 9);
        s.step(40, 7, 1f);
        s.ask();
        s.step(400, 37, 1f);
        s.items(5, 5, Items.coal, 30);
        s.boost(5, 5, 1.7f, 200f);
        s.step(300, 41, 1.3f);
        s.enabled(5, 5, false);
        s.step(20, 6, 1f);
        s.enabled(5, 5, true);
        s.visible(5, 5);
        s.remove(7, 5);
        s.put("test-chest", 5, 7);
        s.put("test-chest", 4, 5);
        s.step(700, 53, 0.9f);
        out.add(s.end());

        // Powered, with a liquid and two items, at part of its power; a neighbor of another team takes nothing.
        s = new Scenario("compressor", 16, 14);
        s.put("plastanium-compressor", 5, 5);
        s.put("silicon-smelter", 9, 5);
        s.put("test-chest", 7, 5, 0, Team.crux);
        s.power(5, 5, 0.63f);
        s.power(9, 5, 1f);
        s.items(5, 5, Items.titanium, 8);
        s.items(9, 5, Items.coal, 4);
        s.items(9, 5, Items.sand, 8);
        s.liquid(5, 5, Liquids.oil, 30f);
        s.visible(5, 5);
        s.visible(9, 5);
        s.step(120, 11, 1f);
        s.power(5, 5, 0f);
        s.ask();
        s.step(60, 13, 1f);
        s.power(5, 5, 1f);
        s.liquid(5, 5, Liquids.oil, 12f);
        s.step(200, 23, 1.1f);
        out.add(s.end());

        // A team that cheats needs nothing.
        s = new Scenario("cheat", 12, 12);
        s.cheat(Team.sharded);
        s.put("kiln", 5, 5);
        s.put("melter", 8, 5);
        s.step(150, 17, 1f);
        out.add(s.end());

        // Liquids out: into tanks, by direction, until one or both are full.
        s = new Scenario("liquid outputs", 24, 14);
        s.put("cryofluid-mixer", 4, 4);
        s.power(4, 4, 0.8f);
        s.items(4, 4, Items.titanium, 5);
        s.liquid(4, 4, Liquids.water, 20f);
        s.put("test-tank", 6, 4);
        s.put("test-strict", 10, 4, 0);
        s.put("test-tank", 12, 4);
        s.put("test-tank", 9, 4);
        s.put("test-extra", 16, 4, 1);
        s.put("test-tank", 16, 6);
        s.put("test-tank", 16, 3);
        s.put("test-tank", 18, 4);
        s.put("melter", 20, 9);
        s.power(20, 9, 1f);
        s.items(20, 9, Items.scrap, 9);
        s.step(12, 3, 1f);
        s.ask();
        s.step(200, 19, 1f);
        s.ask();
        s.liquid(20, 9, Liquids.slag, 3f);
        s.step(80, 9, 2.3f);
        out.add(s.end());

        s = new Scenario("electrolyzer", 14, 14);
        for(int rotation = 0; rotation < 2; rotation++){
            s.put("electrolyzer", 5, 3 + rotation * 6, rotation);
            s.power(5, 3 + rotation * 6, 1f);
            s.liquid(5, 3 + rotation * 6, Liquids.water, 45f);
        }
        s.put("test-tank", 5, 5);
        s.put("test-tank", 5, 1);
        s.put("test-tank", 7, 9);
        s.put("test-tank", 3, 9);
        s.step(150, 15, 1f);
        s.ask();
        out.add(s.end());

        // It goes on past a full tank, with two outputs that run out of room apart.
        s = new Scenario("spill", 12, 12);
        s.put("test-spill", 5, 5);
        s.visible(5, 5);
        s.step(40, 4, 1f);
        s.put("test-sink", 6, 5);
        s.put("test-tank", 4, 5);
        s.step(60, 6, 0.7f);
        out.add(s.end());

        // The floor's attribute, the yield it gives, and an environment's.
        s = new Scenario("attributes", 24, 14);
        s.tiles("floor", "moss", 2, 2, 8, 8);
        s.tiles("floor", "spore-moss", 4, 4, 5, 6);
        s.tiles("floor", "hotrock", 14, 2, 17, 5);
        s.tiles("floor", "magmarock", 15, 3, 15, 4);
        s.canPlace("test-yield");
        s.canPlace("silicon-crucible");
        s.canPlace("vent-condenser");
        s.put("test-yield", 4, 4);
        s.put("test-chest", 6, 4);
        s.liquid(4, 4, Liquids.water, 20f);
        s.put("cultivator", 4, 8);
        s.power(4, 8, 1f);
        s.liquid(4, 8, Liquids.water, 80f);
        s.put("silicon-crucible", 15, 4);
        s.power(15, 4, 0.9f);
        s.items(15, 4, Items.coal, 8);
        s.items(15, 4, Items.sand, 12);
        s.items(15, 4, Items.pyratite, 2);
        s.visible(4, 8);
        s.step(100, 9, 1f);
        s.ask();
        s.envAttr("spores", 0.21f);
        s.step(100, 11, 1f);
        s.ask();
        s.pickedUp(4, 4);
        s.step(30, 7, 1f);
        s.read(4, 8, 0, 0x3f000000, 0x3e800000, 0x42000000);
        out.add(s.end());

        // Heat, from a heater through conductors to a crafter, over its need and short of it.
        s = new Scenario("heat", 32, 20);
        s.put("electric-heater", 3, 4, 0);
        s.power(3, 4, 1f);
        s.put("heat-redirector", 6, 4, 0);
        s.put("heat-router", 9, 4, 0);
        s.put("atmospheric-concentrator", 12, 4, 0);
        s.power(12, 4, 1f);
        s.put("test-tank", 12, 6);
        s.put("small-heat-redirector", 9, 6, 1);
        s.put("test-overheat", 9, 8, 0);
        s.put("test-coldheat", 20, 9);
        s.put("slag-heater", 20, 4, 1);
        s.liquid(20, 4, Liquids.slag, 100f);
        s.put("oxidation-chamber", 25, 4, 2);
        s.power(25, 4, 0.7f);
        s.items(25, 4, Items.beryllium, 4);
        s.liquid(25, 4, Liquids.ozone, 20f);
        s.put("test-overheat", 22, 4, 0);
        s.put("test-sink", 25, 6);
        s.step(60, 5, 1f);
        s.ask();
        s.enabled(6, 4, false);
        s.step(40, 6, 1f);
        s.enabled(6, 4, true);
        s.power(3, 4, 0.31f);
        s.step(200, 21, 1.2f);
        s.ask();
        out.add(s.end());

        // Conductors in a ring, which must not feed themselves, and the chain left when one goes.
        s = new Scenario("heat ring", 20, 20);
        s.put("heat-source", 4, 9, 0);
        s.put("heat-redirector", 6, 9, 0);
        s.put("heat-redirector", 9, 9, 1);
        s.put("heat-redirector", 9, 12, 2);
        s.put("heat-redirector", 6, 12, 3);
        s.put("heat-router", 9, 6, 3);
        s.put("test-overheat", 9, 14, 0);
        s.step(40, 3, 1f);
        s.ask();
        s.remove(6, 12);
        s.put("heat-redirector", 9, 12, 1);
        s.step(40, 3, 1f);
        s.ask();
        s.enabled(6, 9, false);
        s.step(40, 7, 1f);
        out.add(s.end());

        // Ores under drills: the most tiles win, then the higher id, and sand and coal come last.
        s = new Scenario("drills", 30, 20);
        s.tiles("overlay", "ore-copper", 2, 2, 3, 3);
        s.tiles("overlay", "ore-lead", 6, 2, 7, 2);
        s.tiles("overlay", "ore-copper", 6, 3, 7, 3);
        s.tiles("floor", "sand-floor", 10, 2, 12, 4);
        s.tiles("overlay", "ore-titanium", 10, 2, 10, 4);
        s.tiles("overlay", "ore-thorium", 16, 2, 20, 6);
        s.tiles("floor", "darksand", 2, 8, 8, 12);
        s.tiles("overlay", "ore-lead", 3, 9, 3, 9);
        for(String name : new String[]{"mechanical-drill", "laser-drill", "test-drill", "test-burst", "impact-drill"}) s.canPlace(name);
        s.put("mechanical-drill", 2, 2);
        s.put("pneumatic-drill", 6, 2);
        s.put("laser-drill", 11, 3);
        s.power(11, 3, 0.9f);
        s.liquid(11, 3, Liquids.water, 4f);
        s.put("blast-drill", 17, 3);
        s.power(17, 3, 1f);
        s.put("test-drill", 3, 9);
        s.put("mechanical-drill", 6, 9);
        s.put("test-chest", 4, 2);
        s.put("test-sink", 5, 9);
        s.visible(3, 9);
        s.visible(17, 3);
        s.step(120, 10, 1f);
        s.ask();
        s.liquid(3, 9, Liquids.water, 5f);
        s.liquid(2, 2, Liquids.water, 5f);
        s.boost(3, 9, 2.2f, 90f);
        s.step(600, 43, 1f);
        s.ask();
        s.enabled(11, 3, false);
        s.pickedUp(2, 2);
        s.step(40, 9, 0.6f);
        s.read(3, 9, 0);
        s.read(6, 2, 1, 0x41f00000, 0x3f000000);
        out.add(s.end());

        s = new Scenario("burst drills", 24, 16);
        s.tiles("overlay", "ore-copper", 2, 2, 3, 3);
        s.tiles("overlay", "ore-titanium", 8, 2, 11, 5);
        s.tiles("floor", "sand-floor", 3, 3, 3, 3);
        s.put("test-burst", 2, 2);
        s.put("test-burst", 5, 9);
        s.put("impact-drill", 9, 3);
        s.power(9, 3, 1f);
        s.liquid(9, 3, Liquids.water, 10f);
        s.put("test-chest", 4, 2);
        s.visible(2, 2);
        s.step(130, 9, 1f);
        s.ask();
        s.liquid(2, 2, Liquids.water, 5f);
        s.step(300, 29, 1.1f);
        s.remove(4, 2);
        s.step(200, 31, 1f);
        s.step(420, 47, 1.9f);
        out.add(s.end());

        // Walls ahead of beam drills: near, far, out of range, too hard, blocked and mixed.
        s = new Scenario("beam drills", 34, 22);
        s.tiles("wall", "stone-wall", 9, 2, 9, 5);
        s.tiles("overlay", "ore-wall-beryllium", 9, 3, 9, 4);
        s.tiles("wall", "stone-wall", 18, 2, 18, 4);
        s.tiles("overlay", "ore-wall-thorium", 18, 2, 18, 4);
        s.tiles("wall", "stone-wall", 17, 3, 17, 3);
        s.tiles("overlay", "ore-wall-graphite", 17, 3, 17, 3);
        s.tiles("wall", "stone-wall", 26, 2, 26, 5);
        s.tiles("overlay", "ore-wall-graphite", 26, 2, 26, 2);
        s.tiles("wall", "sand-wall", 26, 3, 26, 3);
        s.tiles("overlay", "ore-wall-tungsten", 26, 4, 26, 4);
        s.tiles("wall", "stone-wall", 3, 14, 6, 14);
        s.tiles("overlay", "ore-wall-graphite", 3, 14, 6, 14);
        for(String name : new String[]{"plasma-bore", "large-plasma-bore", "test-beam"}) s.canPlace(name);
        s.put("plasma-bore", 4, 3, 0);
        s.power(4, 3, 1f);
        s.put("test-beam", 14, 3, 0);
        s.put("test-beam", 23, 3, 0);
        s.put("large-plasma-bore", 30, 3, 2);
        s.power(30, 3, 0.8f);
        s.liquid(30, 3, Liquids.hydrogen, 5f);
        s.put("test-beam", 5, 11, 1);
        s.put("test-chest", 12, 3);
        s.step(30, 4, 1f);
        s.ask();
        s.liquid(14, 3, Liquids.water, 5f);
        s.step(200, 17, 1f);
        s.boost(5, 11, 1.6f, 100f);
        s.step(160, 19, 1.4f);
        s.ask();
        s.read(14, 3, 0);
        s.read(4, 3, 1, 0x42480000, 0x3f400000);
        out.add(s.end());

        s = new Scenario("wall crafters", 26, 20);
        s.tiles("wall", "sand-wall", 8, 2, 8, 3);
        s.tiles("wall", "dune-wall", 8, 4, 8, 6);
        s.tiles("wall", "ice-wall", 14, 2, 14, 4);
        s.tiles("wall", "sand-wall", 3, 12, 6, 12);
        s.tiles("wall", "sand-wall", 14, 9, 16, 9);
        for(String name : new String[]{"cliff-crusher", "test-grinder", "large-cliff-crusher"}) s.canPlace(name);
        s.wallEfficiency("cliff-crusher", 6, 3);
        s.wallEfficiency("test-grinder", 6, 3);
        s.tiles("wall", "stone-wall", 8, 7, 8, 7);
        s.wallEfficiency("test-grinder", 6, 6);
        s.wallEfficiency("test-grinder", 12, 3);
        s.wallEfficiency("large-cliff-crusher", 15, 11);
        s.wallEfficiency("cliff-crusher", 25, 19);
        s.put("cliff-crusher", 6, 3, 0);
        s.power(6, 3, 1f);
        s.put("test-grinder", 4, 10, 1);
        s.put("test-grinder", 12, 3, 0);
        s.put("large-cliff-crusher", 15, 11, 3);
        s.power(15, 11, 0.75f);
        s.liquid(15, 11, Liquids.hydrogen, 5f);
        s.put("test-chest", 5, 3);
        s.visible(4, 10);
        s.visible(6, 3);
        s.step(60, 7, 1f);
        s.ask();
        s.items(4, 10, Items.graphite, 3);
        s.items(15, 11, Items.graphite, 3);
        s.step(200, 13, 1f);
        s.boost(4, 10, 1.4f, 50f);
        s.enabled(6, 3, false);
        s.step(120, 15, 0.8f);
        out.add(s.end());

        // The seeded pick, and an output it has no room for.
        s = new Scenario("separators", 18, 12);
        s.put("separator", 4, 4);
        s.power(4, 4, 1f);
        s.liquid(4, 4, Liquids.slag, 30f);
        s.put("test-chest", 6, 4);
        s.put("disassembler", 11, 5);
        s.power(11, 5, 0.9f);
        s.items(11, 5, Items.scrap, 10);
        s.liquid(11, 5, Liquids.slag, 60f);
        s.step(200, 21, 1f);
        s.ask();
        s.liquid(4, 4, Liquids.slag, 20f);
        s.step(500, 33, 1.5f);
        s.items(11, 5, Items.sand, 9);
        s.liquid(11, 5, Liquids.slag, 40f);
        s.step(150, 17, 1f);
        s.read(4, 4, 0, 0x3f000000, 0x3e800000);
        s.read(11, 5, 1, 0x3f000000, 0x3e800000, 0x7fffffff);
        s.step(1, 1, 60f);
        out.add(s.end());

        s = new Scenario("incinerators", 14, 10);
        s.put("incinerator", 4, 4);
        s.put("slag-incinerator", 7, 4);
        s.offer(4, 4, Items.copper, 3);
        s.offerLiquid(4, 4, Liquids.water, 1f, 3);
        s.offer(7, 4, Items.copper, 3);
        s.power(4, 4, 0.9f);
        s.liquid(7, 4, Liquids.slag, 5f);
        s.step(13, 1, 1f);
        s.ask();
        s.offer(4, 4, Items.copper, 40);
        s.offerLiquid(4, 4, Liquids.water, 1f, 90);
        s.offerLiquid(4, 4, Liquids.slag, 1f, 5);
        s.offer(7, 4, Items.copper, 40);
        s.step(12, 3, 1f);
        s.enabled(4, 4, false);
        s.enabled(7, 4, false);
        s.ask();
        s.offer(4, 4, Items.copper, 4);
        s.step(10, 3, 1f);
        out.add(s.end());

        // Which conduits a crafter's directed outputs turn away.
        s = new Scenario("rotated output", 16, 16);
        s.put("electrolyzer", 7, 7, 1);
        s.put("test-strict", 3, 12, 0);
        for(int i = 5; i <= 9; i++){
            s.put("conduit", i, 9);
            s.put("conduit", i, 5);
        }
        for(int i = 6; i <= 8; i++){
            s.put("conduit", 5, i);
            s.put("conduit", 9, i);
        }
        s.put("test-sink", 5, 12);
        s.put("conduit", 5, 13);
        s.rotatedOutput(7, 7);
        s.rotatedOutput(3, 12);
        out.add(json(s));

        s = new Scenario("legacy", 14, 10);
        s.put("command-center", 3, 3);
        s.put("legacy-mech-pad", 6, 3);
        s.put("legacy-unit-factory", 9, 3);
        s.read(3, 3, 0, 0x01020304);
        s.read(6, 3, 0, 1, 2, 3, 4);
        s.read(9, 3, 0, 1, 2, 3);
        s.read(9, 3, 1, 1, 2, 3);
        s.step(2, 1, 1f);
        out.add(json(s));

        // Buildings with nowhere to put what they make until the end, some that have nothing to work on, and walls at the first and last
        // tiles a beam reaches and one past it.
        s = new Scenario("full", 32, 22);
        s.tiles("overlay", "ore-copper", 2, 2, 3, 3);
        s.tiles("overlay", "ore-copper", 8, 2, 9, 2);
        s.tiles("overlay", "ore-copper", 8, 3, 8, 3);
        s.tiles("overlay", "ore-copper", 13, 2, 13, 2);
        int[][] walls = {{10, 10}, {11, 11}, {7, 12}, {16, 16}, {17, 17}, {18, 13}};
        for(int[] at : walls){
            s.tiles("wall", "stone-wall", at[0], at[1], at[0], at[1]);
            s.tiles("overlay", "ore-wall-graphite", at[0], at[1], at[0], at[1]);
        }
        s.put("test-drill", 2, 2);
        s.put("test-burst", 8, 2);
        s.put("test-burst", 13, 2);
        s.put("separator", 18, 2);
        s.power(18, 2, 1f);
        s.liquid(18, 2, Liquids.slag, 80f);
        s.put("separator", 22, 2);
        s.enabled(22, 2, false);
        s.put("slag-incinerator", 26, 2);
        s.put("graphite-press", 2, 6);
        s.items(2, 6, Items.coal, 20);
        s.tiles("wall", "sand-wall", 12, 8, 13, 8);
        s.put("test-grinder", 12, 6, 1);
        s.put("test-beam", 5, 11, 0);
        s.put("test-beam", 17, 11, 1);
        s.put("test-beam", 26, 11, 0);
        s.visible(2, 2);
        s.visible(8, 2);
        s.step(40, 3, 1f);
        s.ask();
        s.step(300, 11, 1f);
        s.ask();
        s.step(400, 37, 1f);
        s.ask();
        // then somewhere to put it: one item at each turn of the timer, which goes faster when sped up
        int[][] late = {{2, 2}, {8, 2}, {18, 2}, {2, 6}, {12, 6}};
        for(int[] at : late){
            s.put("test-chest", at[0] + 2, at[1]);
            s.boost(at[0], at[1], 2.2f, 100000f);
        }
        s.step(24, 1, 1f);
        s.ask();
        out.add(json(s));

        // Buildings sped up, each beside a chest: the timers for dumping and for the booster item run faster too.
        s = new Scenario("boosted", 42, 22);
        s.tiles("overlay", "ore-copper", 2, 2, 3, 3);
        s.tiles("overlay", "ore-copper", 8, 2, 9, 3);
        s.tiles("wall", "stone-wall", 8, 10, 8, 12);
        s.tiles("overlay", "ore-wall-graphite", 8, 10, 8, 12);
        s.tiles("wall", "regolith-wall", 16, 10, 16, 10);
        s.tiles("wall", "regolith-wall", 16, 15, 16, 15);
        s.tiles("wall", "carbon-wall", 24, 11, 24, 11);
        s.put("test-drill", 2, 2);
        s.put("test-burst", 8, 2);
        s.put("test-beam", 5, 11, 0);
        s.put("graphite-press", 14, 2);
        s.items(14, 2, Items.coal, 10);
        s.put("separator", 20, 2);
        s.power(20, 2, 1f);
        s.liquid(20, 2, Liquids.slag, 80f);
        s.put("test-grinder", 14, 10, 0);
        s.items(14, 10, Items.graphite, 2);
        s.put("test-grinder", 14, 15, 0);
        s.put("large-cliff-crusher", 22, 11, 0);
        s.power(22, 11, 0.5f);
        s.items(22, 11, Items.graphite, 5);
        s.liquid(22, 11, Liquids.hydrogen, 5f);
        s.put("electric-heater", 28, 4, 0);
        s.power(28, 4, 1f);
        s.put("electric-heater", 30, 2, 1);
        s.power(30, 2, 0.5f);
        s.put("test-overheat", 30, 4);
        s.put("electric-heater", 35, 4, 0);
        s.put("test-warm", 37, 4);
        int[][] chests = {{4, 2}, {10, 2}, {5, 9}, {16, 2}, {22, 2}, {13, 10}, {22, 9}, {32, 4}, {38, 4}};
        for(int[] at : chests) s.put("test-chest", at[0], at[1]);
        s.step(20, 3, 1f);
        s.ask();
        s.power(35, 4, 0.6f);
        int[][] fast = {{2, 2}, {8, 2}, {5, 11}, {14, 2}, {20, 2}, {14, 10}, {22, 11}, {30, 4}, {37, 4}};
        for(int[] at : fast) s.boost(at[0], at[1], 2.2f, 100000f);
        s.step(60, 1, 1f);
        s.ask();
        s.step(390, 13, 1f);
        s.ask();
        out.add(json(s));

        // What the legacy blocks leave behind, and the editor's two removers.
        s = new Scenario("removals", 20, 12);
        s.put("command-center", 3, 3);
        s.put("legacy-mech-pad", 7, 3);
        s.put("test-legacy-factory", 11, 3, 3);
        s.put("test-legacy-factory", 14, 3, 1);
        s.removeSelf(3, 3);
        s.removeSelf(7, 3);
        s.removeSelf(11, 3);
        s.tiles("wall", "stone-wall", 2, 8, 5, 8);
        s.tiles("overlay", "ore-wall-graphite", 3, 8, 3, 8);
        s.tiles("overlay", "ore-copper", 4, 8, 4, 8);
        s.tiles("overlay", "ore-copper", 7, 8, 8, 8);
        s.put("graphite-press", 10, 8);
        for(int x : new int[]{2, 3, 4, 6, 7, 11}) s.placeEnded("remove-wall", x, 8);
        for(int x : new int[]{4, 5, 6, 7}) s.placeEnded("remove-ore", x, 8);
        out.add(json(s));

        // A block that makes routers: one with an exit, one whose exit is shut, one short of items.
        s = new Scenario("single producer", 24, 14);
        s.put("test-single", 4, 6);
        s.put("test-single", 12, 6, 1);
        s.tiles("wall", "stone-wall", 11, 8, 13, 8);
        s.put("test-single", 19, 6, 2);
        s.offer(4, 6, Items.copper, 40);
        s.offer(12, 6, Items.copper, 4);
        s.offer(12, 6, Items.lead, 2);
        s.items(19, 6, Items.copper, 1);
        s.step(30, 7, 1f);
        s.ask();
        s.step(60, 11, 1.4f);
        s.offer(19, 6, Items.copper, 5);
        s.boost(4, 6, 1.6f, 50f);
        s.enabled(12, 6, false);
        s.step(80, 13, 1f);
        s.enabled(12, 6, true);
        s.step(200, 37, 0.8f);
        out.add(s.end());

        // Each class's own save bytes, at each revision it reads.
        s = new Scenario("save pairs", 44, 16);
        String[] saved = {"graphite-press", "cultivator", "atmospheric-concentrator", "electric-heater", "heat-redirector", "mechanical-drill", "test-burst",
            "plasma-bore", "cliff-crusher", "separator", "incinerator", "slag-incinerator", "command-center", "legacy-mech-pad", "legacy-unit-factory"};
        for(int i = 0; i < saved.length; i++){
            int x = 3 + i % 10 * 4, y = 4 + i / 10 * 6;
            s.put(saved[i], x, y);
            s.save(x, y, 1, 0x3f0ccccd, 0x3e99999a, 0x41200001, 0x7ffffffe, 5);
            s.save(x, y, 0, 0x3dcccccd, 0x3f7fffff, 0xc1200001, 0x80000001, 6);
        }
        out.add(json(s));

        return out.toString();
    }

    /** A scenario's end without the questions, which a block of another lane or a changed save can't answer. */
    static String json(Scenario s){
        return s.json + "\n], \"rand\": " + Scenario.rand() + "}";
    }

    static void set(Tile tile, String field, Object value) throws Exception{
        Field f = Tile.class.getDeclaredField(field);
        f.setAccessible(true);
        f.set(tile, value);
    }

    /** Calls a method that isn't public, looked up by its name and its number of arguments. */
    static Object call(Object on, String name, Object... args) throws Exception{
        for(Class<?> c = on.getClass(); c != null; c = c.getSuperclass()){
            for(Method m : c.getDeclaredMethods()){
                if(!m.getName().equals(name) || m.getParameterCount() != args.length || m.isBridge()) continue;
                m.setAccessible(true);
                return m.invoke(on, args);
            }
        }
        throw new NoSuchMethodException(on.getClass() + "." + name);
    }

    /** A value with its Java type, for the ones that are the port's to keep apart. */
    static String typed(Object v){
        return v == null ? "null" : "[" + quote(v.getClass().getSimpleName()) + ", " + (v instanceof String s ? quote(s) : v.toString()) + "]";
    }

    static String environment() throws Exception{
        int w = 26, h = 22;
        logic.reset();
        Tiles tiles = world.resize(w, h);
        tiles.fill();
        Rand rand = new Rand(20261223L);
        String[] floors = {"stone", "crater-stone", "basalt", "dacite", "deep-water", "sand-water", "tar", "colored-floor", "colored-floor", "stone-vent", "test-tiles", "space", "metal-floor"};
        String[] overlays = {"air", "air", "air", "ore-copper", "ore-wall-beryllium", "character-overlay", "rune-overlay", "spawn", "test-tiles"};
        String[] walls = {"air", "air", "air", "stone-wall", "colored-wall", "sand-wall", "cliff", "boulder", "test-tiled-wall", "copper-wall"};
        int[] extras = {0, 1, 2, 0xff000001, 0x336699ff, 0x336699ff, 0x80aa5502, -1, 0x12345601};
        for(Tile tile : tiles){
            set(tile, "floor", block(floors[rand.random(floors.length - 1)]).asFloor());
            set(tile, "overlay", block(overlays[rand.random(overlays.length - 1)]).asFloor());
            set(tile, "block", block(walls[rand.random(walls.length - 1)]));
            tile.extraData = extras[rand.random(extras.length - 1)];
            tile.overlayData = (byte)rand.random(-128, 127);
        }
        // patches, for what takes several tiles: vents (a whole one, one short of a tile, one in a corner, one cut off by the edge), tiled areas, a wall
        Object[][] patches = {{"floor", "stone-vent", 2, 2, 4, 4}, {"floor", "stone-vent", 7, 2, 9, 4}, {"floor", "basalt", 7, 2, 7, 2}, {"floor", "arkyic-vent", 23, 19, 25, 21},
            {"floor", "test-tiles", 11, 1, 17, 6}, {"overlay", "test-tiles", 19, 1, 24, 5}, {"floor", "test-tiles-small", 1, 7, 8, 11}, {"block", "test-tiled-wall", 10, 8, 18, 14},
            {"block", "stone-wall", 1, 14, 6, 19}, {"floor", "colored-floor", 9, 16, 15, 20}, {"block", "colored-wall", 17, 16, 21, 20},
            {"floor", "arkyic-vent", 0, 19, 1, 21}, {"block", "stone-wall", 24, 8, 25, 9}};
        for(Object[] patch : patches){
            for(int y = (int)patch[3]; y <= (int)patch[5]; y++){
                for(int x = (int)patch[2]; x <= (int)patch[4]; x++) set(tiles.get(x, y), (String)patch[0], block((String)patch[1]));
            }
        }

        StringJoiner map = new StringJoiner(",\n", "[\n", "\n]");
        for(Tile tile : tiles){
            map.add("[" + quote(tile.floor().name) + ", " + quote(tile.overlay().name) + ", " + quote(tile.block().name) + ", " + tile.extraData + ", " + tile.overlayData + "]");
        }

        // what each block answers about each tile
        StringJoiner answers = new StringJoiner(",\n", "[\n", "\n]");
        for(Tile tile : tiles){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(String name : new String[]{"stone-vent", "arkyic-vent"}){
                SteamVent vent = (SteamVent)block(name);
                out.add(vent.checkAdjacent(tile) + "").add(vent.isCenterVent(tile) + "").add(vent.shouldIndex(tile) + "").add(vent.updateRender(tile) + "");
            }
            for(String name : new String[]{"remove-wall", "remove-ore", "ore-copper", "ore-wall-beryllium"}) out.add(block(name).canPlaceOn(tile, Team.sharded, 0) + "");
            for(String name : new String[]{"cliff", "colored-floor", "colored-wall", "stone"}) out.add(block(name).minimapColor(tile) + "");
            for(String name : new String[]{"colored-floor", "colored-wall", "character-overlay", "rune-overlay", "stone"}) out.add(typed(block(name).getConfig(tile)));
            for(String name : new String[]{"colored-wall", "stone-wall"}) out.add(block(name).isDarkened(tile) + "");
            for(String name : new String[]{"stone-wall", "test-tiled-wall"}) out.add(call(block(name), "eq", (int)tile.x, (int)tile.y) + "");
            out.add(tile.floor().realBlendId(tile) + "").add(tile.overlay().realBlendId(tile) + "");
            int floorSame = 0, overlaySame = 0, wallSame = 0, edges = 0, coloredWallSame = 0, coloredFloorSame = 0;
            for(int i = 0; i < 8; i++){
                Tile other = tile.nearby(Geometry.d8[i]);
                if(tile.floor().checkAutotileSame(tile, other)) floorSame |= 1 << i;
                if(tile.overlay().checkAutotileSame(tile, other)) overlaySame |= 1 << i;
                if(tile.block() instanceof StaticWall wall && wall.checkAutotileSame(tile, other)) wallSame |= 1 << i;
                if(((StaticWall)block("colored-wall")).checkAutotileSame(tile, other)) coloredWallSame |= 1 << i;
                if(((Floor)block("colored-floor")).checkAutotileSame(tile, other)) coloredFloorSame |= 1 << i;
                if(other != null && other.floor().realBlendId(other) > tile.floor().realBlendId(tile)) edges |= 1 << i;
            }
            out.add(floorSame + "").add(overlaySame + "").add(wallSame + "").add(coloredWallSame + "").add(coloredFloorSame + "").add(edges + "");
            Method sample = ColoredFloor.class.getDeclaredMethod("sample", Block.class, int.class, int.class, int.class, int.class, int.class, int.class, int.class, int.class);
            sample.setAccessible(true);
            int x = tile.x, y = tile.y;
            out.add(bits((float)sample.invoke(null, block("colored-floor"), x, y, x - 1, y - 1, x, y - 1, x - 1, y)));
            answers.add(out.toString());
        }

        // the packers
        StringJoiner packers = new StringJoiner(", ", "[", "]");
        for(int i = -3; i < 70; i += 3){
            byte packed = mindustry.gen.CharOverlayData.get((byte)i, (byte)(i / 5));
            packers.add("[" + i + ", " + (i / 5) + ", " + packed + ", " + mindustry.gen.CharOverlayData.character(packed) + ", " + mindustry.gen.CharOverlayData.rotation(packed) + "]");
        }
        StringJoiner states = new StringJoiner(", ", "[", "]");
        for(int[] v : new int[][]{{0, 0, 1, 1}, {3, 2, 4, 70000}, {15, 15, 255, -1}, {17, 18, 257, Integer.MIN_VALUE}, {1, 2, 3, 0x12345678}}){
            long packed = mindustry.gen.TiledState.get(v[0], v[1], v[2], v[3]);
            states.add("[" + v[0] + ", " + v[1] + ", " + v[2] + ", " + v[3] + ", " + quote(String.format("%016x", packed)) + ", " + mindustry.gen.TiledState.x(packed) + ", "
                + mindustry.gen.TiledState.y(packed) + ", " + mindustry.gen.TiledState.size(packed) + ", " + mindustry.gen.TiledState.changes(packed) + "]");
        }

        // what a placed, changed or picked block writes, over data that is and isn't there
        StringJoiner writes = new StringJoiner(",\n", "[\n", "\n]");
        Object[] configs = {null, 0, 5, 0x336699ff, -7, 300, 1.5f, "text", (byte)9};
        Tile spot = tiles.get(0, 0);
        for(String name : new String[]{"colored-floor", "colored-wall", "character-overlay", "rune-overlay"}){
            Block block = block(name);
            for(int extra : new int[]{0, 0x11223344}){
                for(int c = 0; c < configs.length; c++){
                    spot.extraData = extra;
                    spot.overlayData = (byte)-90;
                    Object before = block.lastConfig;
                    if(block instanceof Floor floor) floor.floorChanged(spot);
                    else block.blockChanged(spot);
                    int changed = spot.extraData;
                    block.placeEnded(spot, null, c, configs[c]);
                    int placed = spot.extraData, overlay = spot.overlayData;
                    block.editorPicked(spot);
                    Object picked = block.lastConfig;
                    // the picked config, used to place again
                    spot.overlayData = 77;
                    block.placeEnded(spot, null, 2, picked);
                    writes.add("[" + quote(name) + ", " + extra + ", " + c + ", " + typed(configs[c]) + ", " + changed + ", " + placed + ", " + overlay + ", " + typed(picked) + ", "
                        + spot.extraData + ", " + spot.overlayData + "]");
                    block.lastConfig = before;
                }
            }
        }

        // the player's rotation a picked letter sets
        StringJoiner rotations = new StringJoiner(", ", "[", "]");
        control = (Control)allocate(Control.class);
        control.input = (mindustry.input.InputHandler)allocate(mindustry.input.DesktopInput.class);
        for(String name : new String[]{"character-overlay", "rune-overlay"}){
            for(int data : new int[]{-128, -65, -1, 0, 63, 64, 127}){
                spot.overlayData = (byte)data;
                block(name).onPicked(spot);
                rotations.add("[" + quote(name) + ", " + data + ", " + control.input.rotation + "]");
            }
        }
        control = null;

        // the packed squares, scanned from tile after tile, then again once the world has changed, with the tiles a client
        // is told to draw anew, by position
        Application app = Core.app;
        Core.app = (Application)java.lang.reflect.Proxy.newProxyInstance(Application.class.getClassLoader(), new Class<?>[]{Application.class}, (proxy, method, args) -> {
            if(method.getName().equals("post")) posted.add((Runnable)args[0]);
            else throw new IllegalStateException(method.getName());
            return null;
        });
        renderer = (Renderer)allocate(Renderer.class);
        BlockRenderer blocks = (BlockRenderer)allocate(BlockRenderer.class);
        setFinal(renderer, Renderer.class, "blocks", blocks);
        setFinal(blocks, BlockRenderer.class, "floor", allocate(FloorNotes.class));
        headless = false;
        StringJoiner scans = new StringJoiner(",\n", "[\n", "\n]");
        for(int pass = 0; pass < 3; pass++){
            int changes = new int[]{1, 2, 70001}[pass];
            world.floorChanges = world.tileChanges = changes;
            for(Tile tile : tiles){
                // some tiles only, in the later passes, so a square can start anywhere
                if(pass > 0 && rand.random(2) != 0) continue;
                String what = null;
                if(tile.floor() instanceof TiledFloor f){
                    if(mindustry.gen.TiledState.changes((long)call(f, "state", tile)) != changes){
                        call(f, "scan", tile);
                        what = "floor";
                    }
                }else if(tile.overlay() instanceof TiledFloor f){
                    if(mindustry.gen.TiledState.changes((long)call(f, "state", tile)) != changes){
                        call(f, "scan", tile);
                        what = "overlay";
                    }
                }
                if(what != null) scans.add("[" + changes + ", " + quote(what) + ", " + tile.x + ", " + tile.y + ", " + states(tiles, true) + ", " + recached() + "]");
                if(tile.block() instanceof TiledWall wall && mindustry.gen.TiledState.changes((long)call(wall, "state", tile)) != changes){
                    call(wall, "scan", tile);
                    scans.add("[" + changes + ", \"block\", " + tile.x + ", " + tile.y + ", " + states(tiles, false) + ", " + recached() + "]");
                }
            }
        }
        headless = true;
        renderer = null;
        Core.app = app;
        return "{\"w\": " + w + ", \"h\": " + h + ", \"rotations\": " + rotations + ", \"map\": " + map + ", \"answers\": " + answers + ",\n\"characters\": " + packers + ",\n\"states\": " + states
            + ",\n\"writes\": " + writes + ",\n\"scans\": " + scans + "}\n";
    }

    static final Seq<Runnable> posted = new Seq<>();
    static final StringJoiner[] told = {null};

    /** A floor renderer that only writes down what it is told. */
    static class FloorNotes extends FloorRenderer{
        @Override
        public void recacheTile(Tile tile){
            told[0].add(tile.pos() + "");
        }
    }

    /** The tiles recached by what was posted since the last call. */
    static String recached(){
        told[0] = new StringJoiner(", ", "[", "]");
        for(Runnable run : posted) run.run();
        posted.clear();
        return told[0].toString();
    }

    static sun.misc.Unsafe unsafe() throws Exception{
        Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        field.setAccessible(true);
        return (sun.misc.Unsafe)field.get(null);
    }

    /** An object whose constructor, which needs a screen, didn't run. */
    static Object allocate(Class<?> type) throws Exception{
        return unsafe().allocateInstance(type);
    }

    static void setFinal(Object object, Class<?> type, String name, Object value) throws Exception{
        unsafe().putObject(object, unsafe().objectFieldOffset(type.getDeclaredField(name)), value);
    }

    /** A hash of every tile's packed state, and how many are set. */
    static String states(Tiles tiles, boolean floor){
        int hash = 1, count = 0;
        for(Tile tile : tiles){
            long state = floor ? tiles.getTmpFloorState(tile.array()) : tiles.getTmpBlockState(tile.array());
            if(state != 0) count++;
            hash = 31 * hash + (int)state;
            hash = 31 * hash + (int)(state >>> 32);
        }
        return count + ", " + hash;
    }

    // Drawing, in productiondraws.json, which tests/productiondraws.luau replays. The atlas is upstream's own sprites, from
    // the view lane's manifest (data/upstream/sprites.json), and a few more for the test blocks ("extra": [name, w, h]).
    // Core.batch writes down every call that reaches it, as VectorsView.java's does (tests/drawn.luau says how to read it).
    //
    //   regions: what load() leaves in each block's region fields. A region is its sprite's name, or for a part of one
    //     [sprite, u, v, u2, v2, width, height, scale].
    //   icons: what icons() answers, and fulls the content's fullIcon.
    //   maps: a map's floors, overlays and walls ([floor, overlay, block, data, extraData, overlayData] by tile), the time,
    //     and what each tile's floor and block draw: [what, x, y, sprites, the color and the layer they leave].
    //   plans: [block, x, y, rotation, config, method, sprites, color, layer].
    //   builds: a building on a map, with fields set by hand (floats as bits) and what it draws.
    //   places: [block, x, y, rotation, valid, the texts, sprites, color, layer] of drawPlace, where a text is
    //     [text, x, y, valid] and is 24.5 wide.
    //   crafters (in builds): every crafter, separator and heat block, with fields and liquids set by hand, and what it draws.
    //   vents: what renderUpdate leaves in a vent's data, and the effects it makes.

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

        static String f(float value){
            if(Float.isNaN(value) || Float.isInfinite(value)) return "\"" + value + "\"";
            return Float.toString(value);
        }

        String blend(){
            return blending == Blending.normal ? "\"normal\"" : blending == Blending.additive ? "\"additive\"" : "\"other\"";
        }

        @Override
        protected void draw(Texture texture, float[] v, int offset, int count){
            // ColoredFloor's are the floor renderer's: a vertex has no mix color. It is written as 0.
            if(count == 20){
                float[] full = new float[24];
                for(int i = 0; i < 20; i++) full[i / 5 * 6 + i % 5] = v[offset + i];
                draw(texture, full, 0, 24);
                return;
            }
            for(int i = offset; i < offset + count; i += 24){
                StringBuilder s = new StringBuilder("[\"q\", \"" + texture + "\", " + f(z) + ", " + blend() + ", " + bits(v[i + 5]));
                for(int c = i; c < i + 24; c += 6){
                    s.append(", ").append(f(v[c])).append(", ").append(f(v[c + 1])).append(", ").append(bits(v[c + 2]))
                        .append(", ").append(f(v[c + 3])).append(", ").append(f(v[c + 4]));
                }
                out.add(s.append("]").toString());
            }
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            out.add("[\"r\", \"" + region.texture + "\", " + f(x) + ", " + f(y) + ", " + f(originX) + ", " + f(originY) + ", " + f(width) + ", " + f(height)
                + ", " + f(rotation) + ", " + bits(colorPacked) + ", " + bits(mixColorPacked) + ", " + f(z) + ", " + blend()
                + (region.u == 0f && region.v == 0f && region.u2 == 1f && region.v2 == 1f ? "" : ", " + f(region.u) + ", " + f(region.v) + ", " + f(region.u2) + ", " + f(region.v2)) + "]");
        }

        @Override
        protected void flush(){
        }

        /** What was drawn since the last call, then the color and the layer that are set. */
        String take(){
            String text = "[" + out.toString(", ") + "], " + bits(colorPacked) + ", " + f(Draw.z());
            out.clear();
            return text;
        }
    }

    static final class Draws{
        static Recorder batch;
        static final Rand rand = new Rand(20261223L);

        static void start(){
            Draw.reset();
            Draw.blend();
            Draw.z(Layer.block);
        }

        static Object[][] extra = {{"test-fluid-0-0", 32, 32}, {"test-fluid-0-1", 32, 32}, {"test-fluid-0-2", 32, 32}, {"test-fluid-0-3", 32, 32}, {"test-fluid-0-4", 32, 32},
            {"test-fluid-1-0", 32, 32}, {"test-fluid-1-1", 32, 32}, {"test-fluid-1-2", 32, 32}, {"test-fluid-1-3", 32, 32}, {"test-fluid-1-4", 32, 32}, {"test-tiling-tile1", 128, 128}, {"test-tiling-tile2", 128, 128}, {"test-tiling1", 32, 32}, {"test-tiling-edge", 96, 96},
            {"test-tiling-uneven-tile1", 128, 128}, {"test-tiling-uneven-tile2", 128, 96}, {"test-tiling-uneven", 32, 32}, {"test-tiling-uneven-edge", 64, 96},
            {"test-tall-plain", 64, 80}, {"test-tall-plain-shadow", 80, 64}, {"test-wall-plain", 32, 32}, {"test-wall-one1", 32, 32}, {"test-prop", 40, 32}, {"test-prop-one1", 32, 40}, {"test-weed", 40, 32}, {"test-weed-one1", 32, 40}, {"test-pine1", 64, 64},
            {"test-wobble-plain", 40, 32}, {"test-wobble-one1", 32, 40}, {"test-overlay1", 32, 32}, {"test-tiled-wall-two1", 32, 32}, {"test-tiled-wall-two2", 32, 32}, {"test-tiled-wall-two-2-0", 64, 64},
            {"test-tiled-wall-two-2-1", 64, 64}, {"test-tiled-wall-two-3-0", 96, 96}, {"test-tiled-wall-two-3-1", 96, 96}, {"test-wobble1", 48, 40}, {"test-wobble2", 40, 48},
            {"test-tree1", 160, 160}, {"test-tree2", 128, 160}, {"test-tree3", 160, 128}, {"test-tree-shadow", 64, 64}, {"test-tree-shadow1", 160, 160}, {"test-tree-shadow2", 128, 160}, {"test-tree-shadow3", 160, 128},
            {"test-tall1", 96, 96}, {"test-tall-shadow1", 64, 96}, {"test-tiles1", 32, 32}, {"test-tiles2", 32, 32}, {"test-tiles-1-0", 32, 32}, {"test-tiles-1-1", 32, 32}, {"test-tiles-2-0", 64, 64}, {"test-tiles-2", 64, 64}, {"test-tiles-3", 96, 96},
            {"test-tiles-small1", 32, 32}, {"test-tiles-small2", 32, 32}, {"test-tiles-small3", 32, 32}, {"test-tiles-small-3-1", 96, 96},
            {"test-tiled-wall", 32, 32}, {"test-tiled-wall-2", 64, 64}, {"test-tiled-wall-3-0", 96, 96}, {"test-tiled-wall-5", 160, 160}};

        static void atlas() throws IOException{
            File at = new File(System.getProperty("user.dir")).getAbsoluteFile();
            while(at != null && !new File(at, "data/upstream/sprites.json").exists()) at = at.getParentFile();
            if(at == null) throw new IllegalStateException("no data/upstream/sprites.json above " + System.getProperty("user.dir"));
            Core.atlas = new TextureAtlas();
            for(JsonValue v : new JsonReader().parse(new Fi(new File(at, "data/upstream/sprites.json")))){
                String name = v.getString(0);
                int w = v.getInt(2), h = v.getInt(3);
                JsonValue crop = v.size > 4 ? v.get(4) : null;
                Tex tex = new Tex(name, w, h);
                if(crop == null) Core.atlas.addRegion(name, tex, 0, 0, w, h);
                else Core.atlas.addRegion(name, tex, crop.getInt(0), crop.getInt(1), crop.getInt(2), crop.getInt(3));
            }
            for(Object[] e : extra) Core.atlas.addRegion((String)e[0], new Tex((String)e[0], (int)e[1], (int)e[2]), 0, 0, (int)e[1], (int)e[2]);
            Core.atlas.setErrorRegion("error");
        }

        static String region(TextureRegion r){
            if(r == null) return "null";
            if(r instanceof TextureAtlas.AtlasRegion a) return quote(a.name);
            return "[" + quote(r.texture.toString()) + ", " + r.u + ", " + r.v + ", " + r.u2 + ", " + r.v2 + ", " + r.width + ", " + r.height + ", " + r.scale + "]";
        }

        static String regions(Object value){
            if(value == null) return "null";
            if(value instanceof TextureRegion r) return region(r);
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(Object v : (Object[])value) out.add(regions(v));
            return out.toString();
        }

        static boolean holdsRegions(Class<?> type){
            while(type.isArray()) type = type.getComponentType();
            return type == TextureRegion.class;
        }

        /** The blocks whose drawing is this lane's own. */
        static boolean drawn(Block b){
            if(b instanceof RemoveWall) return false;
            return b instanceof Floor || b instanceof Prop || b instanceof TallBlock || b instanceof TreeBlock || b instanceof Cliff || b instanceof Drill || b instanceof BeamDrill
                || b instanceof WallCrafter || b instanceof Incinerator || b instanceof ItemIncinerator;
        }

        static String loaded() throws Exception{
            StringJoiner blocks = new StringJoiner(",\n", "{\n", "\n}"), icons = new StringJoiner(",\n", "{\n", "\n}");
            headless = false;
            try{
                for(Block b : content.blocks()) if(drawn(b) || crafts(b)) b.load();
            }finally{
                headless = true;
            }
            for(Block b : content.blocks()){
                if(!drawn(b)) continue;
                StringJoiner fields = new StringJoiner(", ", "{", "}");
                for(Class<?> c = b.getClass(); c != Object.class; c = c.getSuperclass()){
                    for(Field field : c.getDeclaredFields()){
                        if(Modifier.isStatic(field.getModifiers()) || !holdsRegions(field.getType()) || field.getName().equals("teamRegions")) continue;
                        field.setAccessible(true);
                        Object value = field.get(b);
                        if(value != null) fields.add(quote(field.getName()) + ": " + regions(value));
                    }
                }
                blocks.add(quote(b.name) + ": " + fields);
                if(b != Blocks.air){
                    icons.add(quote(b.name) + ": " + regions(call(b, "icons")));
                }
            }
            StringJoiner fulls = new StringJoiner(", ", "[", "]");
            for(Item item : content.items()){
                item.loadIcon();
                fulls.add("[\"item\", " + quote(item.name) + ", " + region(item.fullIcon) + "]");
            }
            for(Liquid liquid : content.liquids()){
                liquid.loadIcon();
                fulls.add("[\"liquid\", " + quote(liquid.name) + ", " + region(liquid.fullIcon) + "]");
            }
            for(String name : new String[]{"colored-floor", "colored-wall", "remove-wall", "remove-ore"}){
                block(name).loadIcon();
                fulls.add("[\"block\", " + quote(name) + ", " + region(block(name).fullIcon) + "]");
            }
            return "\"regions\": " + blocks + ",\n\"icons\": " + icons + ",\n\"fulls\": " + fulls;
        }

        static Tiles resize(int w, int h){
            logic.reset();
            Tiles tiles = world.resize(w, h);
            tiles.fill();
            world.floorChanges = world.tileChanges = 1;
            return tiles;
        }

        static String map(Tiles tiles){
            StringJoiner map = new StringJoiner(",\n", "[\n", "\n]");
            for(Tile tile : tiles){
                map.add("[" + quote(tile.floor().name) + ", " + quote(tile.overlay().name) + ", " + quote(tile.block().name) + ", " + tile.data + ", " + tile.extraData + ", " + tile.overlayData + "]");
            }
            return map.toString();
        }

        /** Maps of patches, which together hold every floor, overlay and wall, with single tiles strewn over them. */
        static String maps() throws Exception{
            int w = 24, h = 20, cell = 4;
            Seq<Block> floors = new Seq<>(), overlays = new Seq<>(), walls = new Seq<>();
            for(Block b : content.blocks()){
                if(!drawn(b) || b == Blocks.air || b instanceof RemoveOre) continue;
                if(b instanceof OverlayFloor) overlays.add(b);
                else if(b instanceof Floor) floors.add(b);
                else if(!b.hasBuilding() && b.size == 1 || b instanceof Cliff) walls.add(b);
            }
            overlays.add(block("test-tiles"));
            // in an order of its own, so that floors far apart in the content meet
            rand.setSeed(77);
            for(Seq<Block> list : new Seq[]{floors, overlays, walls}){
                for(int i = list.size - 1; i > 0; i--) list.swap(i, rand.random(i));
            }
            int[] extras = {0, 1, 2, 0x336699ff, 0x33669902, 0x80aa5502, 0x12345602, -1};
            int f = 0, o = 0, b = 0;
            StringJoiner out = new StringJoiner(",\n", "[", "]");
            while(f < floors.size || o < overlays.size || b < walls.size){
                Tiles tiles = resize(w, h);
                for(int cy = 0; cy < h / cell; cy++){
                    for(int cx = 0; cx < w / cell; cx++){
                        Block floor = floors.get(f++ % floors.size);
                        Block overlay = rand.chance(0.5) ? overlays.get(o++ % overlays.size) : Blocks.air;
                        Block wall = rand.chance(0.6) ? walls.get(b++ % walls.size) : Blocks.air;
                        int extra = extras[rand.random(extras.length - 1)];
                        for(int i = 0; i < cell * cell; i++){
                            int x = i % cell, y = i / cell;
                            Tile tile = tiles.get(cx * cell + x, cy * cell + y);
                            set(tile, "floor", floor.asFloor());
                            if(x > 0 || y > 1) set(tile, "overlay", overlay.asFloor());
                            if(x < 3 && y < 3) set(tile, "block", wall);
                            tile.extraData = rand.chance(0.7) ? extra : extras[rand.random(extras.length - 1)];
                            tile.data = (byte)rand.random(-128, 127);
                            tile.overlayData = (byte)rand.random(-128, 127);
                        }
                    }
                }
                for(int i = 0; i < 40; i++){
                    Tile tile = tiles.get(rand.random(w - 1), rand.random(h - 1));
                    Tile from = tiles.get(rand.random(w - 1), rand.random(h - 1));
                    set(tile, "floor", from.floor());
                }
                out.add(draw(tiles, w, h));
            }
            // what takes many tiles at once: tilings, tiled squares and a wall's quarters, each over a wide area
            Tiles tiles = resize(w, h);
            Object[][] areas = {{"floor", "test-tiling", 0, 0, 17, 13}, {"floor", "test-tiles", 0, 14, 11, 19}, {"overlay", "test-tiles", 12, 14, 23, 19}, {"floor", "test-tiles-small", 18, 0, 23, 6}, {"block", "test-tiled-wall", 0, 0, 10, 8},
                {"block", "sand-wall", 12, 0, 17, 9}, {"block", "test-tiled-wall-two", 10, 10, 17, 19}, {"block", "test-tree", 18, 0, 20, 3}, {"block", "test-tall", 21, 0, 23, 3}, {"block", "test-wobble", 18, 5, 23, 7}, {"block", "stone-wall", 0, 10, 9, 13}};
            for(Tile tile : tiles) set(tile, "floor", block("stone").asFloor());
            for(Object[] area : areas){
                for(int y = (int)area[3]; y <= (int)area[5]; y++){
                    for(int x = (int)area[2]; x <= (int)area[4]; x++) set(tiles.get(x, y), (String)area[0], block((String)area[1]));
                }
            }
            out.add(draw(tiles, w, h));
            return out.toString();
        }

        /** The map, and what each of its tiles draws. */
        static String draw(Tiles tiles, int w, int h){
            Time.time = rand.random(0f, 5000f);
            StringJoiner draws = new StringJoiner(",\n", "[\n", "\n]");
            String map = map(tiles);
            for(Tile tile : tiles){
                start();
                tile.floor().drawBase(tile);
                draws.add("[\"floor\", " + tile.x + ", " + tile.y + ", " + batch.take() + "]");
                if(tile.block() != Blocks.air){
                    start();
                    tile.block().drawBase(tile);
                    draws.add("[\"block\", " + tile.x + ", " + tile.y + ", " + batch.take() + "]");
                }
                for(CacheLayer layer : new CacheLayer[]{CacheLayer.water, CacheLayer.normal}){
                    if(rand.random(3) != 0) continue;
                    start();
                    tile.floor().drawNonLayer(tile, layer);
                    draws.add("[" + quote(layer == CacheLayer.water ? "water" : "normal") + ", " + tile.x + ", " + tile.y + ", " + batch.take() + "]");
                }
            }
            return "{\"w\": " + w + ", \"h\": " + h + ", \"time\": " + bits(Time.time) + ", \"map\": " + map + ",\n\"draws\": " + draws + "}";
        }

        static String vents() throws Exception{
            Tiles tiles = resize(8, 8);
            for(Tile tile : tiles) set(tile, "floor", block("stone-vent").asFloor());
            set(tiles.get(2, 3), "block", block("boulder"));
            StringJoiner out = new StringJoiner(", ", "[", "]");
            made.clear();
            for(int[] at : new int[][]{{0, 4}, {3, 4}, {4, 5}}){
                Floor.UpdateRenderState state = new Floor.UpdateRenderState(tiles.get(at[0], at[1]), tiles.get(at[0], at[1]).floor());
                for(float delta : new float[]{6.5f, 8.5f, 0.1f, 1f, 15f}){
                    Time.delta = delta;
                    state.floor.renderUpdate(state);
                    out.add("[" + at[0] + ", " + at[1] + ", " + bits(delta) + ", " + bits(state.data) + ", [" + made.toString(", ") + "]]");
                    made.clear();
                }
            }
            return out.toString();
        }

        static String plans() throws Exception{
            resize(8, 8);
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            Object[] configs = {null, 0, 5, 108, 109, 200, 0x336699ff, "text"};
            for(String name : new String[]{"rune-overlay", "character-overlay", "colored-floor", "colored-wall", "remove-wall", "remove-ore", "plasma-bore", "large-cliff-crusher"}){
                Block b = block(name);
                for(int i = 0; i < configs.length; i++){
                    if(b instanceof BeamDrill || b instanceof WallCrafter ? i > 3 : false) break;
                    for(String method : new String[]{"region", "valid", "invalid"}){
                        if(!method.equals("region") && !(b instanceof RemoveWall || b instanceof RemoveOre)) continue;
                        BuildPlan plan = new BuildPlan(i % 3 + 2, i % 5 + 1, i % 4, b, configs[i]);
                        plan.animScale = 0.3f + i * 0.1f;
                        start();
                        Draw.alpha(0.6f);
                        if(method.equals("region")) b.drawPlanRegion(plan, new Seq<BuildPlan>());
                        else b.drawPlan(plan, new Seq<BuildPlan>(), method.equals("valid"), 0.7f);
                        out.add("[" + quote(name) + ", " + plan.x + ", " + plan.y + ", " + plan.rotation + ", " + typed(configs[i]) + ", " + quote(method) + ", " + bits(plan.animScale) + ", " + batch.take() + "]");
                    }
                }
            }
            return out.toString();
        }

        static final int spacing = 14, spots = 4;

        /** Ground to build on: a clear square at every spot, a small one in every second column, over ore, with walls and wall ore strewn between. */
        static Tiles ground() throws Exception{
            Tiles tiles = resize(spacing * spots, spacing * spots);
            String[] floors = {"stone", "sand-floor", "moss", "darksand"};
            String[] ores = {"air", "ore-copper", "ore-copper", "ore-lead", "ore-titanium", "ore-thorium", "ore-tungsten"};
            String[] walls = {"stone-wall", "sand-wall", "beryllic-stone-wall", "graphitic-wall"};
            String[] wallOres = {"air", "ore-wall-beryllium", "ore-wall-tungsten", "ore-wall-thorium"};
            for(Tile tile : tiles){
                int x = tile.x % spacing - spacing / 2, y = tile.y % spacing - spacing / 2;
                boolean clear = Math.max(Math.abs(x), Math.abs(y)) <= (tile.x / spacing % 2 == 0 ? 3 : 1);
                set(tile, "floor", block(floors[rand.random(floors.length - 1)]).asFloor());
                if(clear || !rand.chance(0.4)){
                    set(tile, "overlay", block(ores[rand.random(ores.length - 1)]).asFloor());
                }else{
                    set(tile, "block", block(walls[rand.random(walls.length - 1)]));
                    set(tile, "overlay", block(wallOres[rand.random(wallOres.length - 1)]).asFloor());
                }
            }
            // nothing but sand, which test-drill may not mine
            for(int x = 0; x < 6; x++){
                for(int y = 0; y < 3; y++){
                    set(tiles.get(x, y), "floor", block("sand-floor").asFloor());
                    set(tiles.get(x, y), "overlay", Blocks.air);
                    set(tiles.get(x, y), "block", Blocks.air);
                }
            }
            return tiles;
        }

        static String builds() throws Exception{
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            Tiles tiles = ground();
            String map = map(tiles);
            String[] names = {"mechanical-drill", "laser-drill", "blast-drill", "impact-drill", "eruption-drill", "test-burst", "plasma-bore", "large-plasma-bore", "test-beam", "cliff-crusher", "large-cliff-crusher",
                "incinerator", "slag-incinerator"};
            int spot = 0;
            for(String name : names){
                for(int i = 0; i < 8; i++){
                    Block b = block(name);
                    int at = (b.size > 3 ? spot++ * 2 : spot++) % (spots * spots), x = at % spots * spacing + spacing / 2, y = at / spots * spacing + spacing / 2;
                    int rotation = i % 4;
                    tiles.get(x, y).setBlock(b, Team.sharded, rotation);
                    Building build = tiles.get(x, y).build;
                    build.updateProximity();
                    build.id = i == 0 ? 0 : rand.random(1, 100000);
                    Time.time = rand.random(0f, 20000f);
                    StringJoiner fields = new StringJoiner(", ", "{", "}");
                    for(String field : new String[]{"warmup", "timeDrilled", "smoothProgress", "invertTime", "boostWarmup", "totalTime", "heat"}){
                        Field to;
                        try{
                            to = Scenario.findField(build.getClass(), field);
                        }catch(NoSuchFieldException e){
                            continue;
                        }
                        float value = i == 1 ? 1f : i == 2 ? 0f : rand.random(0f, 1f);
                        if(i > 2 && (field.equals("timeDrilled") || field.equals("totalTime"))) value *= 3000f;
                        to.set(build, value);
                        fields.add(quote(field) + ": " + bits(value));
                    }
                    String liquid = "null";
                    if(build instanceof ItemIncinerator.ItemIncineratorBuild){
                        float amount = i == 2 ? 0f : i == 3 ? 0.001f : rand.random(0f, b.liquidCapacity);
                        if(amount > 0f) build.liquids.set(Liquids.slag, amount);
                        liquid = bits(amount) + "";
                    }
                    boolean payload = i == 4 && build instanceof BeamDrill.BeamDrillBuild;
                    if(payload) build.tile = emptyTile;
                    Lod.l2 = i != 5;
                    Lod.alpha2 = i == 6 ? 0.4f : 1f;
                    // the drawing options no content block turns on or off
                    boolean spin = b instanceof Drill d && i == 7, mine = b instanceof Drill && i == 6;
                    if(spin) ((Drill)b).drawSpinSprite = false;
                    if(mine) ((Drill)b).drawMineItem = false;
                    String seed = "[\"" + String.format("%016x", Mathf.rand.getState(0)) + "\", \"" + String.format("%016x", Mathf.rand.getState(1)) + "\"]";
                    start();
                    build.draw();
                    String drew = batch.take();
                    if(spin) ((Drill)b).drawSpinSprite = true;
                    if(mine) ((Drill)b).drawMineItem = true;
                    if(payload) build.tile = tiles.get(x, y);
                    tiles.get(x, y).setBlock(Blocks.air);
                    out.add("{\"block\": " + quote(name) + ", \"x\": " + x + ", \"y\": " + y + ", \"rotation\": " + rotation + ", \"id\": " + build.id + ", \"time\": " + bits(Time.time)
                        + ", \"fields\": " + fields + ", \"liquid\": " + liquid + ", \"payload\": " + payload + ", \"l2\": " + Lod.l2 + ", \"alpha2\": " + bits(Lod.alpha2)
                        + ", \"spin\": " + !spin + ", \"mine\": " + !mine + ", \"rand\": " + seed + ", \"after\": " + Scenario.rand() + ",\n\"drawn\": [" + drew + "]}");
                }
            }
            Lod.l2 = true;
            Lod.alpha2 = 1f;
            return "{\"side\": " + spacing * spots + ", \"map\": " + map + ",\n\"cases\": " + out + ",\n\"places\": " + places(tiles) + ",\n\"crafters\": " + crafters(tiles) + "}";
        }

        static boolean crafts(Block b){
            return (b instanceof GenericCrafter || b instanceof Separator || b instanceof HeatConductor) && !b.name.startsWith("test-");
        }

        /** Every crafter, separator and heat block of the game, drawn whole by its drawer. */
        static String crafters(Tiles tiles) throws Exception{
            // only what a drawer reads: a liquid's frames, and the lights
            renderer = (Renderer)allocate(Renderer.class);
            LightRenderer lights = (LightRenderer)allocate(LightRenderer.class);
            Class<?> circle = Class.forName("mindustry.graphics.LightRenderer$CircleLight");
            setFinal(lights, LightRenderer.class, "vertices", new float[24]);
            setFinal(lights, LightRenderer.class, "lights", new Seq<Runnable>());
            setFinal(lights, LightRenderer.class, "circles", new Seq<>(circle));
            setFinal(renderer, Renderer.class, "lights", lights);
            renderer.drawLight = true;
            state.rules.lighting = true;
            state.rules.ambientLight = new Color(0f, 0f, 0f, 0.5f);
            renderer.fluidFrames = new TextureRegion[2][Liquid.animationFrames];
            for(int gas = 0; gas < 2; gas++){
                for(int i = 0; i < Liquid.animationFrames; i++) renderer.fluidFrames[gas][i] = Core.atlas.find("test-fluid-" + gas + "-" + i % 5);
            }
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            int x = spacing / 2, y = spacing / 2;
            for(Block b : content.blocks()){
                // not places()'s copies, which have the first's name
                if(!crafts(b) || block(b.name) != b) continue;
                for(int i = 0; i < 4; i++){
                    int rotation = (i + b.id) % 4;
                    tiles.get(x, y).setBlock(b, Team.sharded, rotation);
                    Building build = tiles.get(x, y).build;
                    build.updateProximity();
                    build.id = rand.random(1, 100000);
                    Time.time = rand.random(0f, 20000f);
                    // a liquid's light warms up as it is drawn
                    Time.delta = rand.random(0.5f, 14f);
                    StringJoiner fields = new StringJoiner(", ", "{", "}"), liquids = new StringJoiner(", ", "[", "]");
                    for(String field : new String[]{"progress", "totalProgress", "warmup", "heat"}){
                        Field to;
                        try{
                            to = Scenario.findField(build.getClass(), field);
                        }catch(NoSuchFieldException e){
                            continue;
                        }
                        float value = i == 1 ? 1f : i == 2 ? 0f : rand.random(0f, 1f);
                        if(i != 2 && field.equals("totalProgress")) value *= 3000f;
                        if(i != 2 && field.equals("heat")) value *= 20f;
                        to.set(build, value);
                        fields.add(quote(field) + ": " + bits(value));
                    }
                    if(build.liquids != null && i != 2){
                        for(Liquid l : content.liquids()){
                            if(!b.consumesLiquid(l) && !(b instanceof GenericCrafter c && c.outputLiquids != null && Structs.contains(c.outputLiquids, s -> s.liquid == l))) continue;
                            float amount = i == 1 ? b.liquidCapacity : rand.random(0f, b.liquidCapacity);
                            build.liquids.set(l, amount);
                            liquids.add("[" + quote(l.name) + ", " + bits(amount) + "]");
                        }
                    }
                    float power = i == 1 ? 1f : i == 2 ? 0f : rand.random(0f, 1f);
                    if(build.power != null) build.power.status = power;
                    String seed = "[\"" + String.format("%016x", Mathf.rand.getState(0)) + "\", \"" + String.format("%016x", Mathf.rand.getState(1)) + "\"]";
                    start();
                    build.draw();
                    String entry = ("{\"block\": " + quote(b.name) + ", \"x\": " + x + ", \"y\": " + y + ", \"rotation\": " + rotation + ", \"id\": " + build.id + ", \"time\": " + bits(Time.time)
                        + ", \"delta\": " + bits(Time.delta) + ", \"fields\": " + fields + ", \"liquids\": " + liquids + ", \"power\": " + bits(power) + ", \"rand\": " + seed + ", \"after\": " + Scenario.rand()
                        + ",\n\"drawn\": [" + batch.take() + "]");
                    // the lights: circles as [x, y, color, radius], then what the others draw
                    ((Seq<?>)Scenario.findField(LightRenderer.class, "lights").get(lights)).clear();
                    Scenario.findField(LightRenderer.class, "circleIndex").setInt(lights, 0);
                    start();
                    build.drawLight();
                    StringJoiner lit = new StringJoiner(", ", "[", "]");
                    for(int c = 0; c < Scenario.findField(LightRenderer.class, "circleIndex").getInt(lights); c++){
                        Object light = ((Seq<?>)Scenario.findField(LightRenderer.class, "circles").get(lights)).get(c);
                        StringJoiner one = new StringJoiner(", ", "[", "]");
                        for(String field : new String[]{"x", "y", "color", "radius"}) one.add(bits(Scenario.findField(circle, field).getFloat(light)));
                        lit.add(one.toString());
                    }
                    for(Object run : (Seq<?>)Scenario.findField(LightRenderer.class, "lights").get(lights)) ((Runnable)run).run();
                    out.add(entry + ", \"circles\": " + lit + ", \"lit\": [" + batch.take() + "]}");
                    tiles.get(x, y).setBlock(Blocks.air);
                }
            }
            renderer = null;
            state.rules.lighting = false;
            Time.delta = 1f;
            return out.toString();
        }

        static final Seq<String> texts = new Seq<>();

        static float text(String text, int x, int y, boolean valid){
            texts.add("[" + quote(text.replace("\n", "\\n")) + ", " + x + ", " + y + ", " + valid + "]");
            return 24.5f;
        }

        /** A block of the same class with every field of the first's, but whose texts are written down, since fonts need a screen. */
        static Block texted(Block from) throws Exception{
            Block to;
            if(from instanceof BurstDrill) to = new BurstDrill(from.name + "-text"){
                @Override
                public float drawPlaceText(String s, int x, int y, boolean valid){
                    return text(s, x, y, valid);
                }
            };
            else if(from instanceof Drill) to = new Drill(from.name + "-text"){
                @Override
                public float drawPlaceText(String s, int x, int y, boolean valid){
                    return text(s, x, y, valid);
                }
            };
            else if(from instanceof BeamDrill) to = new BeamDrill(from.name + "-text"){
                @Override
                public float drawPlaceText(String s, int x, int y, boolean valid){
                    return text(s, x, y, valid);
                }
            };
            else if(from instanceof WallCrafter) to = new WallCrafter(from.name + "-text"){
                @Override
                public float drawPlaceText(String s, int x, int y, boolean valid){
                    return text(s, x, y, valid);
                }
            };
            else to = new AttributeCrafter(from.name + "-text"){
                @Override
                public float drawPlaceText(String s, int x, int y, boolean valid){
                    return text(s, x, y, valid);
                }
            };
            for(Class<?> c = from.getClass(); c != Object.class; c = c.getSuperclass()){
                if(!c.isInstance(to)) continue;
                for(Field field : c.getDeclaredFields()){
                    if(Modifier.isStatic(field.getModifiers())) continue;
                    field.setAccessible(true);
                    field.set(to, field.get(from));
                }
            }
            // a power block asks what it would link to, which needs a player
            to.connectedPower = false;
            return to;
        }

        static String places(Tiles tiles) throws Exception{
            Core.bundle.getProperties().put("bar.drillspeed", "speed {0}");
            Core.bundle.getProperties().put("bar.drilltierreq", "tier");
            Core.bundle.getProperties().put("bar.efficiency", "efficiency {0}");
            Core.bundle.getProperties().put("bar.yield", "yield {0}");
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            for(String name : new String[]{"mechanical-drill", "laser-drill", "test-drill", "impact-drill", "plasma-bore", "large-plasma-bore", "test-beam", "cliff-crusher", "large-cliff-crusher", "cultivator", "test-yield"}){
                Block b = texted(block(name));
                for(int i = 0; i < 12; i++){
                    int at = i % (spots * spots), x = at % spots * spacing + spacing / 2, y = at / spots * spacing + spacing / 2, rotation = i % 4;
                    if(i > 7){
                        x += rand.random(-6, 6);
                        y += rand.random(-6, 6);
                    }
                    if(i == 11) x = -3;
                    if(i == 10){
                        x = 2;
                        y = 1;
                    }
                    if(b instanceof AttributeCrafter a && name.equals("test-yield")){
                        a.displayEfficiency = i % 2 == 0;
                        a.displayScaledOutput = i / 2 % 2 == 0;
                        a.boostScale = i / 4 == 1 ? 0f : 0.3f;
                        a.outputScale = i / 4 == 2 ? 0f : 0.45f;
                    }
                    boolean valid = i % 3 != 0;
                    start();
                    b.drawPlace(x, y, rotation, valid);
                    String[] both = {batch.take(), ""};
                    if(b instanceof Drill){
                        BuildPlan plan = new BuildPlan(x, y, rotation, b);
                        plan.worldContext = i != 6;
                        start();
                        Draw.alpha(0.6f);
                        b.drawPlanConfig(plan, new Seq<BuildPlan>());
                        both[1] = batch.take();
                    }
                    out.add("[" + quote(name) + ", " + x + ", " + y + ", " + rotation + ", " + valid + ", [" + texts.toString(", ") + "], [" + both[0] + "], [" + both[1] + "]]");
                    texts.clear();
                }
            }
            return out.toString();
        }

        /** Where a crafter's liquids come out. */
        static String overlays(){
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            for(String name : new String[]{"electrolyzer", "test-strict", "test-extra", "graphite-press"}){
                for(int rotation = 0; rotation < 4; rotation++){
                    start();
                    block(name).drawOverlay(33.5f, -7f, rotation);
                    out.add("[" + quote(name) + ", " + rotation + ", " + batch.take() + "]");
                }
            }
            return out.toString();
        }

        static String write() throws Exception{
            float scl = Draw.scl;
            Core.batch = batch = new Recorder();
            atlas();
            // a sprite's pixel is a quarter of a unit, as the client sets it
            Draw.scl = 0.25f;
            // the indexer isn't told of these maps, and so must not hear of what changes on them
            world.setGenerating(true);
            try{
                StringJoiner more = new StringJoiner(", ", "[", "]");
                for(Object[] e : extra) more.add("[" + quote((String)e[0]) + ", " + e[1] + ", " + e[2] + "]");
                return "{\"extra\": " + more + ",\n" + loaded() + ",\n\"maps\": " + maps() + ",\n\"vents\": " + vents() + ",\n\"plans\": " + plans() + ",\n\"overlays\": " + overlays()
                    + ",\n\"builds\": " + builds() + "}\n";
            }finally{
                world.setGenerating(false);
                Draw.scl = scl;
                Core.atlas = null;
                Core.batch = null;
            }
        }
    }
}

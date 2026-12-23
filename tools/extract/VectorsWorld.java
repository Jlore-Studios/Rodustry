// Rodustry: original file (GPL-3.0).
// The world lane's test vectors (docs/LANES.md): what upstream's buildings and tiles do under three long runs of random
// operations, written to RODUSTRY_OUT/vectors: world-buildings.json (setting blocks, items, liquids, power, damage),
// world-construct.json (placing, building up and breaking) and world-ruin.json (dying, leaking and splashing). Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsWorld.java
//
// The blocks are made here (testBlocks), and tests/worldreplay.luau makes the same ones. "ops" holds the operations with
// every argument, so the replay draws nothing itself. "out" holds, for each, a line of text: what it returned, the
// events it fired in order, who heard of a changed proximity, each building it changed, whole (Run.describe), and what
// the block indexer and the teams know, if that changed (Run.registry; every eighth time in world-buildings.json). A float is its bits as an unsigned int.
//
// Upstream collects neighbors and linked buildings in ObjectSets of buildings, whose order (identity hashes) differs from
// run to run. keepOrder() puts an OrderedSet in their place, so they come in the order they were added in, as they do in
// the parity runner and the port. A building that dies in
// the first two runs skips onDestroyed; in world-ruin.json it explodes. What burns or holds power there dies only in a
// "fuse", which writes the delays of what the explosion set to run and drops it, since the port has no fireballs or
// lightning yet; what the rest set to run runs in "wait". "overlap" there holds units, and where they stop a block. No build sound may play, since when one does is the wall
// clock's to say and its pitch is drawn from Mathf.rand; "pitch" holds the pitches alone.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.entities.bullet.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.logic.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.*;
import mindustry.world.blocks.storage.*;
import mindustry.world.meta.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.nio.file.Files;
import java.nio.file.*;
import java.util.StringJoiner;

import static mindustry.Vars.*;

public class VectorsWorld{
    static final int W = 13, H = 11, OPS = 4000;

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);
        launch();
        keepOrder(Building.class, "tmpTiles");
        keepOrder(Tile.class, "tileSet");
        try{
            Files.write(dir.resolve("world-buildings.json"), new Run().run(BUILDING_OPS, OPS).getBytes(StandardCharsets.UTF_8));
            Files.write(dir.resolve("world-construct.json"), new Run().run(CONSTRUCT_OPS, OPS).getBytes(StandardCharsets.UTF_8));
            Files.write(dir.resolve("world-ruin.json"), new Run().run(RUIN_OPS, 2500).getBytes(StandardCharsets.UTF_8));
        }finally{
            Time.setDeltaProvider(() -> Math.min(Core.graphics.getDeltaTime() * 60f, 3f));
        }
    }

    /** Replaces a class's static ObjectSet of buildings with one that keeps its order, as ParityRun does. */
    static void keepOrder(Class<?> type, String name) throws Exception{
        // Its own initializer first, or it would overwrite this. Reflection alone can't set a static final field.
        Class.forName(type.getName(), true, type.getClassLoader());
        java.lang.reflect.Field field = type.getDeclaredField(name);
        Class<?> unsafeType = Class.forName("sun.misc.Unsafe");
        Object unsafe = field(unsafeType, "theUnsafe").get(null);
        Object base = unsafeType.getMethod("staticFieldBase", java.lang.reflect.Field.class).invoke(unsafe, field);
        long offset = (long)unsafeType.getMethod("staticFieldOffset", java.lang.reflect.Field.class).invoke(unsafe, field);
        unsafeType.getMethod("putObjectVolatile", Object.class, long.class, Object.class).invoke(unsafe, base, offset, new OrderedSet<Building>());
        field.setAccessible(true);
        if(!(field.get(null) instanceof OrderedSet)) throw new IllegalStateException(name + " is still upstream's set");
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

    /** How often each building heard that its proximity changed. */
    static final IntIntMap told = new IntIntMap();

    /** Takes what it is given, and dies without an explosion. */
    static class QuietBuild extends Building{
        @Override
        public void onProximityUpdate(){
            super.onProximityUpdate();
            told.increment(pos());
        }

        @Override
        public void onDestroyed(){
        }

        @Override
        public boolean acceptItem(Building source, Item item){
            return block.hasItems && items.get(item) < getMaximumAccepted(item);
        }

        @Override
        public boolean acceptLiquid(Building source, Liquid liquid){
            return block.hasLiquids;
        }
    }

    /** Says what its building was told of the blocks that came and went. */
    static final Seq<String> events = new Seq<>();

    static class PlaceBuild extends ConfigBuild{
        @Override
        public void overwrote(Seq<Building> previous){
            events.add("overwrote" + previous.toString(",", b -> b.pos() + b.block.name));
        }

        @Override
        public void onDeconstructed(@Nullable Unit builder){
            super.onDeconstructed(builder);
            events.add("deconstructed" + pos());
        }

        @Override
        public void placed(){
            super.placed();
            events.add("placed" + pos());
        }

        @Override
        public void onRepaired(){
            super.onRepaired();
            events.add("repaired" + pos());
        }
    }

    static class PlaceBlock extends Block{
        PlaceBlock(String name){
            super(name);
            configurable = true;
            health = 60;
            config(Integer.class, (ConfigBuild b, Integer v) -> b.last = v);
            configClear((ConfigBuild b) -> b.last = null);
            buildType = PlaceBuild::new;
        }

        @Override
        public void beforePlaceBegan(Tile tile, Block previous){
            events.add("before" + tile.pos() + previous.name);
        }

        @Override
        public void placeBegan(Tile tile, Block previous, @Nullable Unit builder){
            events.add("began" + tile.pos() + previous.name);
        }

        @Override
        public void placeEnded(Tile tile, @Nullable Unit builder, int rotation, @Nullable Object config){
            events.add("ended" + tile.pos() + "r" + rotation + config);
        }
    }

    /** A builder that isn't in the world. */
    static class Builder extends UnitEntity{
        final String name;
        final boolean player;

        Builder(String name, boolean player){
            this.name = name;
            this.player = player;
        }

        @Override
        public boolean isPlayer(){
            return player;
        }

        @Override
        public Player getPlayer(){
            Player made = Player.create();
            made.name = name;
            return made;
        }

        @Override
        public String getControllerName(){
            return name;
        }
    }

    /** Keeps the last value a handler was given. */
    static class ConfigBuild extends QuietBuild{
        Object last;

        @Override
        public Object config(){
            return last;
        }

        @Override
        public boolean checkSolid(){
            return last instanceof String;
        }
    }

    static final String[] BLOCKS = {"w-wall", "w-box", "w-big", "w-huge", "w-tank", "w-batt", "w-cond", "w-node", "w-config"};

    static void testBlocks(){
        new Block("w-wall"){{
            size = 1;
            health = 80;
            solid = true;
            destructible = true;
            armor = 3f;
            buildType = QuietBuild::new;
        }};
        new Block("w-box"){{
            update = true;
            hasItems = true;
            itemCapacity = 7;
            rotate = true;
            buildType = QuietBuild::new;
        }};
        new Block("w-big"){{
            size = 2;
            update = true;
            solid = true;
            hasItems = hasLiquids = true;
            itemCapacity = 12;
            liquidCapacity = 30f;
            health = 333;
            rotate = true;
            consumeItem(Items.copper, 2);
            consumeLiquid(Liquids.water, 0.7f);
            consumeItem(Items.coal).boost();
            buildType = QuietBuild::new;
        }};
        new Block("w-huge"){{
            size = 3;
            update = true;
            hasLiquids = hasPower = true;
            liquidCapacity = 47f;
            armor = 1.5f;
            consumePower(0.9f);
            buildType = QuietBuild::new;
        }};
        new Block("w-tank"){{
            update = true;
            hasLiquids = true;
            liquidCapacity = 13f;
            rotate = true;
            buildType = QuietBuild::new;
        }};
        new Block("w-batt"){{
            update = true;
            hasPower = true;
            consumePowerBuffered(55f);
            buildType = QuietBuild::new;
        }};
        new Block("w-cond"){{
            destructible = true;
            hasPower = conductivePower = true;
            consumesPower = false;
            buildType = QuietBuild::new;
        }};
        new Block("w-node"){{
            destructible = true;
            hasPower = true;
            consumesPower = connectedPower = false;
            buildType = QuietBuild::new;
        }};
        new Block("w-config"){{
            update = true;
            configurable = logicConfigurable = true;
            config(Integer.class, (ConfigBuild b, Integer v) -> b.last = v);
            config(String.class, (ConfigBuild b, String v) -> b.last = v);
            config(Item.class, (ConfigBuild b, Item v) -> b.last = v);
            config(Point2[].class, (ConfigBuild b, Point2[] v) -> b.last = v.length);
            configClear((ConfigBuild b) -> b.last = null);
            buildType = ConfigBuild::new;
        }};
        new PlaceBlock("c-belt"){{
            update = rotate = true;
            group = BlockGroup.transportation;
            requirements(Category.distribution, ItemStack.with(Items.copper, 3, Items.lead, 1));
        }};
        new PlaceBlock("c-gate"){{
            destructible = true;
            group = BlockGroup.transportation;
            requirements(Category.distribution, ItemStack.with(Items.titanium, 7));
            deconstructThreshold = 0.3f;
        }};
        new PlaceBlock("c-mill"){{
            size = 2;
            update = true;
            health = 211;
            group = BlockGroup.transportation;
            buildCostMultiplier = 1.4f;
            flags = EnumSet.of(BlockFlag.factory);
            requirements(Category.crafting, ItemStack.with(Items.copper, 41, Items.titanium, 25, Items.coal, 6));
        }};
        new PlaceBlock("c-hall"){{
            size = 3;
            update = rotate = true;
            quickRotate = false;
            allowDerelictRepair = false;
            requirements(Category.crafting, ItemStack.with(Items.lead, 100));
        }};
        // connectedPower is off, or placed() links it to the power nodes around
        new PlaceBlock("c-cell"){{
            update = true;
            hasPower = true;
            connectedPower = false;
            consumePowerBuffered(20f);
            requirements(Category.power, ItemStack.with(Items.copper, 2));
        }};
        new PlaceBlock("c-gift"){{
            update = true;
            instantBuild = instantDeconstruct = true;
            requirements(Category.effect, ItemStack.empty);
        }};
        new Block("c-prop"){{
            breakable = alwaysReplace = instantDeconstruct = true;
        }};

        // these die as upstream's do
        new Block("d-post"){{
            solid = destructible = true;
            health = 25;
            baseExplosiveness = 6f;
        }};
        new Block("d-pipe"){{
            update = rotate = true;
            hasLiquids = true;
            liquidCapacity = 30f;
            health = 12;
        }};
        new Block("d-vault"){{
            size = 2;
            update = solid = true;
            hasItems = hasLiquids = true;
            itemCapacity = 40;
            liquidCapacity = 120f;
            health = 70;
            baseExplosiveness = 14f;
            flammabilityScale = 1.3f;
            explosivenessScale = 0.7f;
        }};
        new Block("d-tank"){{
            size = 3;
            update = true;
            hasLiquids = true;
            liquidCapacity = 200f;
            health = 110;
            deconstructDropAllLiquid = true;
        }};
        // init unbuffers one that doesn't output power
        new Block("d-cell"){{
            update = outputsPower = true;
            hasItems = hasPower = true;
            itemCapacity = 9;
            health = 15;
            baseExplosiveness = 9f;
            consumePowerBuffered(4300f);
        }};
    }

    static final String[] BUILDING_OPS = {
        "put", "put", "put", "put", "put", "put", "remove", "floor", "overlay", "fill", "teams", "health",
        "ask", "ask", "ask", "damage", "damage", "damage", "heal", "kill", "team", "team", "link", "link", "link", "graph",
        "stack", "stack", "items", "items", "items", "items", "liquids", "liquids", "liquids", "liquids", "update", "update",
        "consume", "scale", "prop", "prop", "prop", "prop", "config", "config", "config",
    }, CONSTRUCT_OPS = {
        "place", "place", "place", "place", "place", "place", "place", "place", "place", "place", "break", "break", "build",
        "build", "build", "build", "build", "build", "build", "build", "build", "build", "build", "build", "build", "unbuild", "unbuild",
        "unbuild", "unbuild", "unbuild", "stock", "stock", "rules", "finish", "finish", "clear", "save", "update", "damage", "kill", "team", "team", "link", "link", "link",
    }, RUIN_OPS = {
        "raise", "raise", "raise", "raise", "raise", "floor", "fill-up", "fill-up", "fill-up", "fill-up", "pour", "pour", "pour",
        "leak", "leak", "leak", "drop", "die", "fuse", "wait", "wait", "wait", "wait", "wait", "dry", "dry", "explosions",
    };

    /** Reads or writes a private field. */
    static java.lang.reflect.Field field(Class<?> type, String name){
        try{
            java.lang.reflect.Field field = type.getDeclaredField(name);
            field.setAccessible(true);
            return field;
        }catch(NoSuchFieldException e){
            throw new RuntimeException(e);
        }
    }

    static class Run{
        final java.util.Random random = new java.util.Random(20261224L);
        final StringJoiner ops = new StringJoiner(",\n", "[\n", "\n]"), outs = new StringJoiner(",\n", "[\n", "\n]");
        final CoreBlock.CoreBuild core = ((CoreBlock)Blocks.coreShard).new CoreBuild();
        final Builder[] builders = {null, new Builder(null, false), new Builder("ann", false), new Builder("bo", true)};
        final IntMap<String> known = new IntMap<>();
        StringJoiner args;
        String registered = "";

        static String bits(float f){
            return Long.toString(Float.floatToIntBits(f) & 0xffffffffL);
        }

        static String quote(String s){
            return "\"" + s + "\"";
        }

        static Block block(String name){
            Block found = content.block(name);
            if(found == null || !found.name.equals(name)) throw new IllegalArgumentException("no block " + name);
            return found;
        }

        int rand(int n){
            return random.nextInt(n);
        }

        float real(float max){
            return random.nextInt(3) == 0 ? random.nextInt((int)max + 1) : random.nextFloat() * max;
        }

        int arg(int value){
            args.add(Integer.toString(value));
            return value;
        }

        float arg(float value){
            args.add(bits(value));
            return value;
        }

        boolean arg(boolean value){
            args.add(value ? "true" : "false");
            return value;
        }

        String arg(String value){
            args.add(quote(value));
            return value;
        }

        Building arg(Building value){
            arg(value.pos());
            return value;
        }

        <T> T pick(T[] of){
            return of[rand(of.length)];
        }

        Item item(){
            return content.item(arg(pick(new String[]{"copper", "coal", "titanium"})));
        }

        Liquid liquid(){
            return content.liquid(arg(pick(new String[]{"water", "slag", "oil", "cryofluid"})));
        }

        Team team(){
            return Team.get(arg(new int[]{0, 1, 1, 1, 1, 2, 2}[rand(7)]));
        }

        static Seq<Building> buildings(){
            Seq<Building> all = new Seq<>();
            for(Tile tile : world.tiles){
                if(tile.build != null && tile.isCenter()) all.add(tile.build);
            }
            all.sort(Building::pos);
            return all;
        }

        static String pos(@Nullable Building b){
            return b == null ? "-" : Integer.toString(b.pos());
        }

        static String pos(@Nullable Tile t){
            return t == null ? "-" : Integer.toString(t.pos());
        }

        static String object(Object o){
            if(o == null) return "null";
            if(o == Senseable.noSensed) return "none";
            if(o instanceof MappableContent c) return c.name;
            return o.toString();
        }

        static String real(double d){
            return Double.isNaN(d) ? "nan" : String.format("%016x", Double.doubleToRawLongBits(d));
        }

        static final java.lang.reflect.Field DURATION = field(Building.class, "timeScaleDuration"),
            DUE = field(ConstructBlock.ConstructBuild.class, "accumulator"),
            TOTAL = field(ConstructBlock.ConstructBuild.class, "totalAccumulator"),
            LEFT = field(ConstructBlock.ConstructBuild.class, "itemsLeft");

        static float duration(Building b){
            try{
                return DURATION.getFloat(b);
            }catch(IllegalAccessException e){
                throw new RuntimeException(e);
            }
        }

        /** A building as text: everything an operation can change. */
        static String describe(Building b){
            StringJoiner s = new StringJoiner(" ");
            s.add(b.block.name).add("t" + b.team.id).add("r" + b.rotation).add("h" + bits(b.health)).add(bits(b.hitTime));
            s.add((b.enabled ? "e" : "") + (b.dead ? "d" : "") + (b.isAdded() ? "a" : "") + (b.tile.build == b ? "v" : ""));
            s.add("x" + bits(b.x)).add("y" + bits(b.y)).add("c" + b.cdump);
            s.add("f" + bits(b.efficiency)).add(bits(b.optionalEfficiency)).add(bits(b.potentialEfficiency)).add(b.shouldConsumePower ? "p" : "-");
            s.add("s" + bits(b.timeScale())).add(bits(duration(b)));
            if(b.items != null){
                StringJoiner i = new StringJoiner(",", "i", "");
                b.items.each((item, amount) -> i.add(item.name + amount));
                s.add(i.toString()).add("n" + b.items.total());
            }
            if(b.liquids != null){
                StringJoiner l = new StringJoiner(",", "l", "");
                b.liquids.each((liquid, amount) -> l.add(liquid.name + bits(amount)));
                s.add(l.toString()).add("u" + b.liquids.current().name);
            }
            if(b.power != null){
                int first = Integer.MAX_VALUE;
                for(Building other : b.power.graph.all) first = Math.min(first, other.pos());
                s.add("g" + first + "*" + b.power.graph.all.size).add("w" + bits(b.power.status));
                IntSeq links = new IntSeq(b.power.links);
                links.sort();
                s.add("k" + links.toString(","));
            }
            IntSeq near = new IntSeq();
            for(Building other : b.proximity) near.add(other.pos());
            s.add("q" + near.toString(","));
            if(b instanceof ConfigBuild c) s.add("o" + object(c.last));
            if(b.lastAccessed != null) s.add("by" + b.lastAccessed);
            if(b instanceof ConstructBlock.ConstructBuild c) s.add(describeConstruct(c));
            return s.toString();
        }

        static String describeConstruct(ConstructBlock.ConstructBuild c){
            StringJoiner s = new StringJoiner(" ");
            s.add(c.current.name).add(c.previous.name).add(bits(c.progress)).add(bits(c.buildCost)).add(bits(c.constructColor));
            s.add((c.wasConstructing ? "w" : "-") + (c.activeDeconstruct ? "a" : "-") + object(c.lastConfig));
            s.add(c.lastBuilder == null ? "-" : "" + c.lastBuilder.getControllerName());
            s.add(c.prevBuild == null ? "-" : "[" + c.prevBuild.toString(",", b -> b.pos() + b.block.name) + "]");
            s.add(real(c.sense(LAccess.progress))).add(real(c.sense(LAccess.breaking))).add(object(c.senseObject(LAccess.building)));
            s.add(bits(c.progress())).add("" + c.checkSolid());
            try{
                float[] due = (float[])DUE.get(c), total = (float[])TOTAL.get(c);
                int[] left = (int[])LEFT.get(c);
                if(due == null) return s.add("none").toString();
                for(int i = 0; i < due.length; i++) s.add(bits(due[i]) + "/" + bits(total[i]) + "/" + left[i]);
            }catch(IllegalAccessException e){
                throw new RuntimeException(e);
            }
            return s.toString();
        }

        @Nullable Builder builder(int from, Team team){
            Builder builder = builders[arg(from + rand(4 - from))];
            if(builder != null) builder.team = team;
            return builder;
        }

        static String positions(Iterable<Building> of, boolean sort){
            IntSeq all = new IntSeq();
            for(Building b : of) all.add(b.pos());
            if(sort) all.sort();
            return all.toString(",");
        }

        /** What the indexer and the teams know of the buildings. A set of buildings has no order, so those are sorted. */
        static String registry(){
            StringJoiner s = new StringJoiner(" ");
            Seq<Block> blocks = content.blocks().select(b -> b.name.startsWith("w-") || b.name.startsWith("c-") || b.name.startsWith("d-") || b.name.matches("build[123]"));
            StringBuilder present = new StringBuilder();
            for(Block block : blocks) present.append(indexer.isBlockPresent(block) ? 1 : 0);
            s.add(present);
            for(int id = 0; id < 3; id++){
                Team team = Team.get(id);
                var data = team.data();
                s.add("T" + id + ":" + positions(data.buildings, false));
                for(Block block : blocks){
                    if(data.getCount(block) > 0) s.add(block.name + ":" + positions(data.getBuildings(block), false));
                }
                s.add("damaged" + positions(indexer.getDamaged(team), true));
                s.add("factory" + positions(indexer.getFlagged(team, BlockFlag.factory), false));
                Seq<Building> near = new Seq<>();
                indexer.eachBlock(team, 48f, 40f, 30f, b -> true, near::add);
                s.add("near" + positions(near, true));
                StringJoiner plans = new StringJoiner(",", "plans", "");
                for(var plan : data.plans) plans.add(plan.x + "/" + plan.y + "/" + plan.rotation + "/" + plan.block.name + "/" + object(plan.config));
                s.add(plans.toString());
            }
            return s.toString();
        }

        /** What the core holds. */
        String stock(){
            StringJoiner s = new StringJoiner(",", "core", "");
            core.items.each((item, amount) -> s.add(item.name + amount));
            return s.toString();
        }

        static String hex(Building b) throws IOException{
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            b.writeAll(new arc.util.io.Writes(new DataOutputStream(out)));
            StringBuilder text = new StringBuilder();
            for(byte value : out.toByteArray()) text.append(String.format("%02x", value & 0xff));
            return text.toString();
        }

        void listen(){
            Events.on(TilePreChangeEvent.class, e -> events.add("pre" + e.tile.pos()));
            Events.on(TileChangeEvent.class, e -> events.add("tile" + e.tile.pos()));
            Events.on(TileFloorChangeEvent.class, e -> events.add("floor" + e.tile.pos() + e.previous.name + e.floor.name));
            Events.on(TileOverlayChangeEvent.class, e -> events.add("overlay" + e.tile.pos() + e.previous.name + e.overlay.name));
            Events.on(BuildTeamChangeEvent.class, e -> events.add("team" + e.build.pos() + "," + e.previous.id));
            Events.on(BuildDamageEvent.class, e -> events.add("hit" + e.build.pos()));
            Events.on(BlockDestroyEvent.class, e -> events.add("destroy" + e.tile.pos()));
            Events.on(BuildingBulletDestroyEvent.class, e -> events.add("shot" + e.build.pos()));
            Events.on(ConfigEvent.class, e -> events.add("config" + e.tile.pos()));
            Events.on(BlockBuildBeginEvent.class, e -> events.add("begin" + e.tile.pos() + "t" + e.team.id + e.breaking));
            Events.on(BlockBuildEndEvent.class, e -> events.add("end" + e.tile.pos() + "t" + e.team.id + e.breaking + e.config));
            Events.on(BuildRotateEvent.class, e -> events.add("rotate" + e.build.pos() + "r" + e.previous));
        }

        /** What a building and its tile answer. */
        String ask(Building b, Building other, Item item, Liquid liquid, Team team){
            StringJoiner s = new StringJoiner(" ");
            Tile tile = b.tile;
            s.add(b.status().name()).add(pos(b.front())).add(pos(b.back())).add(pos(b.left())).add(pos(b.right()));
            for(int i = 0; i < 4; i++) s.add(pos(b.nearby(i))).add(pos(tile.nearby(i))).add(pos(tile.nearbyBuild(i)));
            s.add(pos(b.nearby(1, -2))).add(pos(tile.nearby(-1, 2)));
            s.add("" + b.relativeTo(other)).add("" + b.relativeTo(other.tile)).add("" + b.relativeToEdge(other.tile));
            s.add("" + b.acceptStack(item, 5, null)).add("" + b.getMaximumAccepted(item));
            s.add("" + b.acceptItem(other, item)).add("" + b.acceptLiquid(other, liquid));
            s.add("" + b.canUnload()).add("" + b.canWithdraw()).add("" + b.interactable(team)).add("" + b.isValid());
            s.add("" + b.canConsume()).add("" + b.shouldConsume()).add("" + b.allowUpdate()).add("" + b.conductsTo(other));
            s.add("" + b.isHealSuppressed()).add("" + b.wasRecentlyHealed(9f)).add("" + b.wasRecentlyDamaged());
            s.add("" + b.damaged()).add(bits(b.healthf())).add(bits(b.hitSize())).add(bits(b.edelta())).add(bits(b.getProgressIncrease(70f)));
            s.add("" + tile.solid()).add("" + tile.passable()).add("" + tile.breakable()).add(bits(tile.getFlammability()));
            StringJoiner linked = new StringJoiner(",");
            tile.getLinkedTiles(t -> linked.add("" + t.pos()));
            s.add(linked.toString()).add(bits(block("w-huge").percentSolid(tile.x, tile.y)));
            for(LAccess sensor : new LAccess[]{LAccess.x, LAccess.y, LAccess.color, LAccess.dead, LAccess.solid, LAccess.team, LAccess.health,
                LAccess.maxHealth, LAccess.efficiency, LAccess.timescale, LAccess.range, LAccess.rotation, LAccess.totalItems, LAccess.totalLiquids,
                LAccess.totalPower, LAccess.itemCapacity, LAccess.liquidCapacity, LAccess.powerCapacity, LAccess.powerNetIn, LAccess.powerNetOut,
                LAccess.powerNetStored, LAccess.powerNetCapacity, LAccess.armor, LAccess.enabled, LAccess.controlled, LAccess.payloadCount,
                LAccess.size, LAccess.shooting, LAccess.cameraX}){
                s.add(real(b.sense(sensor)));
            }
            s.add(real(b.sense(item))).add(real(b.sense(liquid))).add(real(b.sense(block("w-box"))));
            for(LAccess sensor : new LAccess[]{LAccess.type, LAccess.firstItem, LAccess.config, LAccess.payloadType, LAccess.name}){
                s.add(object(b.senseObject(sensor)));
            }
            return s.toString();
        }

        /** The delays of what is set to run, in order. */
        static String pending() throws Exception{
            StringJoiner s = new StringJoiner(",");
            for(Time.DelayRun run : Time.getRuns()) s.add(bits(field(Time.DelayRun.class, "delay").getFloat(run)));
            return s.toString();
        }

        final IntMap<String> wet = new IntMap<>();

        /** The puddles that changed since the last time, "-" for one that is gone. */
        String puddles(){
            StringJoiner s = new StringJoiner(",");
            for(Tile tile : world.tiles){
                Puddle p = Puddles.get(tile);
                String now = p == null ? "-" : ( p.liquid.name + "/" + bits(p.amount) + "/" + bits(p.accepting) + "/" + bits(p.lastRipple) + "/" + bits(p.x) + "/" + bits(p.y));
                if(!now.equals(wet.get(tile.pos(), "-"))) s.add(tile.pos() + "/" + now);
                wet.put(tile.pos(), now);
            }
            return s.toString();
        }

        /** Units, and whether each of many blocks could be placed among them. */
        static String overlap(){
            java.util.Random random = new java.util.Random(9L);
            StringJoiner units = new StringJoiner(", ", "[", "]"), checks = new StringJoiner(",\n", "[", "]");
            UnitType[] types = {UnitTypes.dagger, UnitTypes.fortress, UnitTypes.atrax, UnitTypes.flare};
            for(int i = 0; i < 9; i++){
                UnitType type = types[i % 4];
                Unit unit = type.create(Team.get(1 + i % 2));
                unit.set(random.nextFloat() * W * 8, random.nextFloat() * H * 8);
                unit.elevation = type.flying || i == 5 ? 1f : 0f;
                unit.add();
                units.add("[" + quote(type.name) + ", " + bits(unit.x) + ", " + bits(unit.y) + ", " + bits(unit.elevation) + ", " + bits(unit.hitSize) + "]");
            }
            Groups.unit.updatePhysics();
            for(String name : new String[]{"w-wall", "d-vault", "c-hall", "w-huge", "d-post"}){
                Block block = block(name);
                boolean solidifies = name.equals("w-huge");
                block.solidifes = solidifies;
                StringBuilder at = new StringBuilder();
                for(int y = 0; y < H; y++) for(int x = 0; x < W; x++) at.append(Build.checkNoUnitOverlap(block, x, y) ? 1 : 0);
                block.solidifes = false;
                checks.add("[" + quote(name) + ", " + solidifies + ", " + quote(at.toString()) + "]");
            }
            Groups.unit.clear();
            return "{\"units\": " + units + ", \"checks\": " + checks + "}";
        }

        /** Runs one operation, writing its arguments, and returns what it returned. */
        String step(String op, Seq<Building> all) throws Exception{
            switch(op){
                case "put" -> {
                    Block block = block(arg(pick(BLOCKS)));
                    Tile tile = world.tile(arg(rand(W)), arg(rand(H)));
                    tile.setBlock(block, team(), arg(rand(7) - 1));
                    return "";
                }
                case "remove" -> {
                    // any tile of the building, not only its center
                    Seq<Tile> tiles = all.random(new Rand(rand(1000))).tile.getLinkedTiles(new Seq<>());
                    Tile tile = tiles.get(rand(tiles.size));
                    world.tile(arg(tile.pos())).remove();
                    return "";
                }
                case "floor" -> {
                    world.tile(arg(rand(W)), arg(rand(H))).setFloor(block(arg(pick(new String[]{"stone", "salt", "shallow-water", "deep-water"}))).asFloor());
                    return "";
                }
                case "overlay" -> {
                    world.tile(arg(rand(W)), arg(rand(H))).setOverlay(block(arg(pick(new String[]{"air", "ore-copper", "ore-lead"}))));
                    return "";
                }
                case "fill" -> {
                    int x = arg(rand(W)), y = arg(rand(H));
                    Tile.fillTileBlocks(x, y, x + arg(rand(3)), y + arg(rand(3)), block(arg(pick(new String[]{"air", "w-wall", "w-box", "w-big", "w-cond"}))), team());
                    return "";
                }
                case "health" -> {
                    // the damage a team's blocks take is divided by both, and 0 kills at the first hit
                    state.rules.blockHealthMultiplier = arg((float)pick(new Float[]{1f, 1f, 1.3f}));
                    Team team = team();
                    state.rules.teams.get(team).blockHealthMultiplier = arg((float)pick(new Float[]{1f, 1f, 0.7f, 0f}));
                    return "";
                }
                case "teams" -> {
                    int[] positions = new int[1 + rand(5)];
                    arg(positions.length);
                    for(int i = 0; i < positions.length; i++) positions[i] = arg(all.get(rand(all.size)).pos());
                    Tile.setTeams(positions, team());
                    return "";
                }
            }

            // what dies
            switch(op){
                case "raise" -> {
                    Block block = block(arg(pick(new String[]{"d-post", "d-pipe", "d-pipe", "d-vault", "d-vault", "d-tank", "d-cell", "d-cell", "stone-wall", "stone-wall"})));
                    world.tile(arg(rand(W)), arg(rand(H))).setBlock(block, team(), arg(rand(4)));
                    return "";
                }
                case "explosions" -> {
                    state.rules.damageExplosions = arg(rand(4) != 0);
                    return "";
                }
                case "wait" -> {
                    // a wait too short for a whole explosion leaves some of it for the next
                    for(int i = arg(1 + rand(12)); i > 0; i--) Time.update();
                    return bits(Time.time) + " " + pending();
                }
                case "dry" -> {
                    for(int i = arg(rand(3)); i >= 0; i--){
                        Puddle p = Puddles.get(world.tile(arg(rand(W)), arg(rand(H))));
                        if(p != null) p.remove();
                    }
                    return "";
                }
                case "fill-up", "pour", "leak", "drop", "die", "fuse" -> {
                    Building b = arg(all.get(rand(all.size)));
                    Liquid liquid = b.liquids == null ? null : content.liquid(arg(pick(new String[]{"water", "slag", "cryofluid"})));
                    switch(op){
                        case "fill-up" -> {
                            if(b.items != null) b.items.set(content.item(arg(pick(new String[]{"thorium", "copper"}))), arg(rand(60)));
                            if(liquid != null) b.liquids.add(liquid, arg(real(150f)));
                        }
                        case "pour" -> {
                            if(liquid != null) b.splashLiquid(liquid, arg(real(170f)));
                        }
                        case "leak" -> {
                            if(liquid != null) return bits(b.moveLiquidForward(arg(rand(6) != 0), liquid));
                        }
                        case "drop" -> b.onDeconstructed(null);
                        case "die" -> {
                            b.kill();
                            return pending();
                        }
                        default -> {
                            if(b.items != null) for(int i = 0; i < 2; i++){
                                b.items.set(content.item(arg(pick(new String[]{"coal", "surge-alloy", "blast-compound", "pyratite", "spore-pod"}))), arg(rand(30)));
                            }
                            if(liquid != null) b.liquids.add(Liquids.oil, arg(real(60f)));
                            if(b.power != null) b.power.status = arg(random.nextFloat());
                            b.kill();
                            String left = pending();
                            Time.clear();
                            return left;
                        }
                    }
                    return "";
                }
            }

            // what is placed, broken and built
            String[] placed = {"c-belt", "c-belt", "c-gate", "c-mill", "c-mill", "c-hall", "c-gift", "c-prop", "c-cell", "c-cell"};
            switch(op){
                case "place" -> {
                    // often onto a building, to replace, rotate or repair it
                    Building on = all.any() && rand(3) != 0 ? all.get(rand(all.size)) : null;
                    Block on2 = on instanceof ConstructBlock.ConstructBuild c ? c.current : on == null ? null : on.block;
                    Block block = block(arg(on2 != null && on2.name.startsWith("c-") && rand(2) == 0 ? on2.name : pick(placed)));
                    int x = arg(on != null ? on.tile.x : rand(W)), y = arg(on != null ? on.tile.y : rand(H)), rotation = arg(rand(4));
                    Team team = on != null && rand(3) != 0 ? Team.get(arg(on.team == Team.derelict ? 1 : on.team.id)) : team();
                    Builder builder = builder(0, team);
                    Object config = arg(rand(2) == 0) ? (Object)arg(rand(50)) : null;
                    if(builder != null && builder.player) config = null;
                    boolean valid = Build.validPlace(block, team, x, y, rotation);
                    Call.beginPlace(builder, block, team, x, y, rotation, config);
                    return "" + valid;
                }
                case "break" -> {
                    Building on = all.any() && rand(5) != 0 ? all.get(rand(all.size)) : null;
                    int x = arg(on != null ? on.tile.x : rand(W)), y = arg(on != null ? on.tile.y : rand(H));
                    Team team = on != null && rand(4) != 0 ? Team.get(arg(on.team.id)) : team();
                    boolean valid = Build.validBreak(team, x, y);
                    Call.beginBreak(builder(0, team), team, x, y);
                    return "" + valid;
                }
                case "stock" -> {
                    for(Item item : new Item[]{Items.copper, Items.lead, Items.titanium, Items.coal}){
                        core.items.set(item, arg(rand(3) == 0 ? 0 : rand(80)));
                    }
                    return stock();
                }
                case "rules" -> {
                    state.rules.infiniteResources = arg(rand(6) == 0);
                    state.rules.buildCostMultiplier = arg((float)pick(new Float[]{1f, 1f, 0.5f, 1.7f, 0f}));
                    state.rules.deconstructRefundMultiplier = arg((float)pick(new Float[]{0.5f, 0.5f, 1f, 0.33f, 0f}));
                    state.rules.derelictRepair = arg(rand(4) != 0);
                    Team team = team();
                    state.rules.teams.get(team).infiniteResources = arg(rand(4) == 0);
                    state.rules.blockLimits.put(block("c-gate"), arg(rand(3)));
                    state.rules.ghostBlocks = arg(rand(3) != 0);
                    return "";
                }
                case "finish" -> {
                    Tile tile = world.tile(arg(rand(W)), arg(rand(H)));
                    Block block = block(arg(rand(2) == 0 ? pick(placed) : pick(new String[]{"salt", "stone", "stone", "ore-copper", "ore-lead", "shallow-water"})));
                    int rotation = arg(rand(4));
                    Team team = team();
                    Builder builder = builder(0, team);
                    ConstructBlock.constructed(tile, block, builder, (byte)rotation, team, builder == null || !builder.player ? arg(rand(50)) : null);
                    return tile.floor().name + tile.overlay().name;
                }
                case "clear" -> {
                    Tile tile = world.tile(arg(rand(W)), arg(rand(H)));
                    ConstructBlock.deconstructFinish(tile, tile.block(), null);
                    return "";
                }
                case "build", "unbuild", "save" -> {
                    Seq<Building> sites = all.select(b -> b instanceof ConstructBlock.ConstructBuild);
                    if(sites.isEmpty()) return "none";
                    var site = (ConstructBlock.ConstructBuild)arg(sites.get(rand(sites.size)));
                    if(op.equals("save")){
                        String bytes = hex(site);
                        // the second revision, then the first, which kept no items left
                        String text = bytes;
                        for(byte revision = 1; revision >= 0; revision--){
                            var read = (ConstructBlock.ConstructBuild)site.block.newBuilding().create(site.block, site.team);
                            ByteArrayOutputStream out = new ByteArrayOutputStream();
                            site.write(new arc.util.io.Writes(new DataOutputStream(out)));
                            read.tile = site.tile;
                            read.read(new arc.util.io.Reads(new DataInputStream(new ByteArrayInputStream(out.toByteArray()))), revision);
                            text += " " + describeConstruct(read);
                        }
                        return text;
                    }
                    CoreBlock.CoreBuild from = arg(rand(5) != 0) ? core : null;
                    float amount = arg(rand(6) == 0 ? 1f : rand(8) == 0 ? 0f : random.nextFloat() * 0.45f);
                    Builder builder = builder(1, site.team);
                    if(op.equals("unbuild")){
                        site.deconstruct(builder, from, amount);
                    }else{
                        site.construct(builder, from, amount, !builder.player && arg(rand(3) == 0) ? (Object)arg(rand(50)) : null);
                    }
                    return stock();
                }
            }
            if(all.isEmpty()) return "none";

            Building b = arg(all.get(rand(all.size)));
            Building powered = op.equals("link") ? all.find(o -> o != b && o.power != null && rand(2) == 0) : null;
            Building other = powered != null ? powered : b.proximity.any() && rand(4) != 0 ? b.proximity.get(rand(b.proximity.size)) : all.get(rand(all.size));
            switch(op){
                case "ask" -> {
                    return ask(b, arg(other), item(), liquid(), team());
                }
                case "damage" -> {
                    float amount = arg(real(b.maxHealth * 0.4f));
                    switch(arg(rand(9))){
                        case 0 -> b.damage(amount, arg(rand(2) == 0));
                        case 1 -> b.damagePierce(amount);
                        case 2 -> b.damageContinuous(amount);
                        case 3 -> b.damageContinuousPierce(amount);
                        case 4 -> b.damage(team(), amount);
                        case 5 -> b.damageArmorMult(amount, 0.5f);
                        case 6, 7 -> {
                            Bullet bullet = Bullet.create();
                            BulletType type = new BulletType();
                            type.pierceArmor = arg(rand(3) == 0);
                            type.armorMultiplier = arg(real(2f));
                            type.blockArmorMultiplier = arg(real(2f));
                            bullet.buildingDamageMultiplier = 1f;
                            bullet.type = type;
                            bullet.damage = amount;
                            bullet.team = team();
                            return "" + b.collision(bullet);
                        }
                        default -> b.damage(amount);
                    }
                    return "";
                }
                case "heal" -> {
                    switch(arg(rand(4))){
                        case 0 -> b.heal();
                        case 1 -> b.healFract(arg(random.nextFloat() * 0.3f));
                        case 2 -> b.recentlyHealed();
                        default -> b.heal(arg(real(30f)));
                    }
                    return "";
                }
                case "kill" -> {
                    b.kill();
                    return "" + b.isValid();
                }
                case "team" -> {
                    switch(arg(rand(3))){
                        case 0 -> b.changeTeam(team());
                        case 1 -> b.changeTeam(team(), arg(rand(2) == 0));
                        default -> Tile.setTeam(b, team());
                    }
                    return "";
                }
                case "link" -> {
                    arg(other);
                    if(b.power == null || other.power == null || b == other || b.power.links.contains(other.pos())) return "no";
                    b.power.links.add(other.pos());
                    if(b.team == other.team) other.power.links.add(b.pos());
                    b.power.graph.addGraph(other.power.graph);
                    return "yes";
                }
                case "graph" -> {
                    if(b.power == null) return "no";
                    switch(arg(rand(2))){
                        case 0 -> b.updatePowerGraph();
                        default -> b.powerGraphRemoved();
                    }
                    return "yes";
                }
                case "stack" -> {
                    if(b.items == null) return "no";
                    Item item = item();
                    int amount = arg(rand(9));
                    if(arg(rand(3) == 0)) return "" + b.removeStack(item, amount);
                    int accepted = b.acceptStack(item, amount, null);
                    b.handleStack(item, accepted, null);
                    return "" + accepted;
                }
                case "items" -> {
                    if(b.items == null) return "no";
                    Item item = item();
                    int kind = arg(rand(7));
                    return "" + switch(kind){
                        case 0 -> b.put(item);
                        case 1 -> {
                            b.offload(item);
                            yield true;
                        }
                        case 2 -> b.dump();
                        case 3 -> b.dump(item);
                        case 4 -> b.dumpAccumulate(item);
                        case 5 -> b.items.has(item) && b.moveForward(item);
                        default -> {
                            boolean can = b.acceptItem(other, item);
                            if(can) b.handleItem(other, item);
                            yield can;
                        }
                    };
                }
                case "liquids" -> {
                    if(b.liquids == null) return "no";
                    Liquid liquid = liquid();
                    switch(arg(rand(6))){
                        case 0 -> b.dumpLiquid(liquid);
                        case 1 -> b.dumpLiquid(liquid, arg(1f + real(3f)), arg(rand(5) - 1));
                        case 2 -> {
                            return bits(b.moveLiquid(arg(other), liquid));
                        }
                        case 3 -> {
                            return bits(b.moveLiquidForward(false, liquid));
                        }
                        case 4 -> {
                            arg(other);
                            if(other.liquids == null) return "no";
                            b.transferLiquid(other, arg(real(6f)), liquid);
                        }
                        default -> b.handleLiquid(b, liquid, arg(real(9f)));
                    }
                    return "";
                }
                case "update" -> {
                    // Time.time passes too
                    Time.update();
                    b.update();
                    return bits(Time.time);
                }
                case "consume" -> {
                    b.updateConsumption();
                    if(b.efficiency > 0) b.consume();
                    return bits(b.efficiencyScale());
                }
                case "scale" -> {
                    float amount = arg(random.nextFloat() * 3f), duration = arg(real(8f));
                    switch(arg(rand(3))){
                        case 0 -> b.applyBoost(amount, duration);
                        case 1 -> b.applySlowdown(amount, duration);
                        default -> b.applyHealSuppression(duration);
                    }
                    return "";
                }
                case "prop" -> {
                    switch(arg(rand(8))){
                        case 0 -> b.setProp(LAccess.health, arg(real(b.maxHealth * 1.2f)) - (double)arg(rand(12) == 0 ? 1000f : 0f));
                        case 1 -> b.setProp(LAccess.team, arg(rand(3)));
                        case 2 -> b.setProp(LAccess.team, (Object)team());
                        case 3 -> b.setProp(LAccess.totalPower, arg(real(70f)));
                        case 4 -> b.setProp(item(), arg(rand(12) - 1));
                        case 5 -> b.setProp(liquid(), arg(real(20f)));
                        case 6 -> b.control(LAccess.enabled, arg(rand(3)), 0, 0, 0);
                        default -> {
                            b.enabled = true;
                            b.checkAllowUpdate();
                        }
                    }
                    return "";
                }
                case "config" -> {
                    Object value = switch(arg(rand(8))){
                        case 0 -> null;
                        case 1 -> arg(rand(100));
                        case 2 -> arg(pick(new String[]{"one", "two"}));
                        case 3 -> item();
                        case 4 -> {
                            Point2[] points = new Point2[1 + arg(rand(3))];
                            for(int i = 0; i < points.length; i++) points[i] = new Point2(i, 2);
                            yield points;
                        }
                        case 5 -> new int[]{4, 5};
                        case 6 -> true;
                        default -> arg(other);
                    };
                    switch(arg(rand(3))){
                        case 0 -> b.configured(null, value);
                        case 1 -> b.control(LAccess.config, value, 0, 0, 0);
                        default -> Call.tileConfig(null, b, value);
                    }
                    return "";
                }
            }
            throw new IllegalArgumentException(op);
        }

        /** 40 pitches up and 40 down, with one after a pause before each. */
        static String pitches() throws Exception{
            var pitch = ConstructBlock.class.getDeclaredMethod("calcPitch", boolean.class);
            pitch.setAccessible(true);
            Mathf.rand.setSeed(77L);
            StringJoiner s = new StringJoiner(", ", "[", "]");
            for(boolean up : new boolean[]{true, false}){
                field(ConstructBlock.class, "lastTime").setLong(null, 0L);
                for(int i = 0; i < 41; i++) s.add(bits((float)pitch.invoke(null, up)));
            }
            return s.toString();
        }

        String run(String[] names, int count) throws Exception{
            core.items = new ItemModule();
            core.storageCapacity = 70;
            // no build sound is due before the end of time
            field(ConstructBlock.class, "lastPlayed").setLong(null, Long.MAX_VALUE);
            logic.reset();
            state.rules = new Rules();
            Groups.clear();
            Time.clear();
            Tiles tiles = world.resize(W, H);
            world.beginMapLoad();
            tiles.fill();
            for(Tile tile : tiles) tile.setFloor(Blocks.stone.asFloor());
            world.endMapLoad();
            state.set(GameState.State.playing);
            // an infinite time is reset to 0
            Time.setDeltaProvider(() -> Float.POSITIVE_INFINITY);
            Time.update();
            Time.setDeltaProvider(() -> 1.25f);
            Mathf.rand.setSeed(20261224L);
            if(names == BUILDING_OPS) listen();

            for(int i = 0; i < count; i++){
                Seq<Building> all = buildings();
                String op = names == BUILDING_OPS && all.size < 6 ? "put" : names == CONSTRUCT_OPS && all.size < 3 ? "place"
                    : names == RUIN_OPS && all.size < 6 ? "raise" : pick(names);
                args = new StringJoiner(", ", "[", "]");
                arg(op);
                events.clear();
                told.clear();
                String result = step(op, all);
                StringBuilder line = new StringBuilder(result).append(" | ").append(events.toString(" ")).append(" |");
                IntSeq heard = new IntSeq();
                for(IntIntMap.Entry entry : told.entries()) heard.add(entry.key);
                heard.sort();
                for(int j = 0; j < heard.size; j++) line.append(" ").append(heard.get(j)).append("*").append(told.get(heard.get(j)));
                IntSet seen = new IntSet();
                for(Building b : buildings()){
                    String now = describe(b);
                    seen.add(b.pos());
                    if(now.equals(known.get(b.pos()))) continue;
                    known.put(b.pos(), now);
                    line.append(" | ").append(b.pos()).append(": ").append(now);
                }
                IntSeq gone = new IntSeq();
                for(IntMap.Entry<String> entry : known.entries()) if(!seen.contains(entry.key)) gone.add(entry.key);
                gone.sort();
                for(int j = 0; j < gone.size; j++){
                    known.remove(gone.get(j));
                    line.append(" | -").append(gone.get(j));
                }
                String registry = names == CONSTRUCT_OPS || i % 8 == 7 ? registry() : registered;
                if(!registry.equals(registered)) line.append(" | ").append(registry);
                registered = registry;
                if(names == RUIN_OPS){
                    String now = puddles();
                    if(!now.isEmpty()) line.append(" | puddles").append(now);
                }
                ops.add(args.toString());
                outs.add(quote(line.toString()));
            }
            return "{\"w\": " + W + ", \"h\": " + H + ", \"rand\": [" + quote(Long.toHexString(Mathf.rand.getState(0))) + ", "
                + quote(Long.toHexString(Mathf.rand.getState(1))) + "], \"groups\": " + Groups.build.size() + ",\n" + (names == RUIN_OPS ? "\"overlap\": " + overlap() : "\"pitch\": " + pitches()) + ",\n\"ops\": " + ops + ",\n\"out\": " + outs + "}\n";
        }
    }
}

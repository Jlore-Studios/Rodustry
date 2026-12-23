// Rodustry: original file (GPL-3.0).
// Test vectors for the power lane, written to RODUSTRY_OUT/vectors: buildvisibility.json is what each BuildVisibility
// answers in every state, powerbars.json what the power blocks' bars show (bars says how), powerdraws.json what the power blocks draw (Draws says how), stattexts.json and statelements.json
// what stats show (statTexts and Trees), and powerworld.json what
// upstream's power blocks and graphs do in small headless worlds. A replay runs each of those scenarios in the port and holds it to these numbers bit for bit.
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsPower.java
//
// A scenario is a list of ops, run here as they are listed (Scenario's methods) and again by the replay. "step" runs n
// ticks of a fixed delta and samples every so many. A sample holds every building, by position, as
// [pos, bytes, watched], where bytes are what writeAll writes and watched are the fields WATCHED names for its class,
// which a save doesn't hold; every power graph as [its buildings' positions, its numbers]; and the random state, which
// proves the draws and their order. A float is its bits as an unsigned int, a building its position.
//
// Upstream walks its neighbors through an ObjectSet of buildings, which orders by identity hash and so differs from
// run to run. Before every op and every tick, both sides sort each building's proximity and each graph's lists by
// position. Which of two equal graphs survives a merge can still differ, so nothing here names a graph by its id, and
// only the "balance" scenarios, which merge no graph that has run, sample its balance.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.scene.event.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import arc.util.pooling.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.input.*;
import mindustry.logic.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.heat.*;
import mindustry.world.blocks.power.*;
import mindustry.world.draw.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Files;
import java.nio.file.*;
import java.util.*;

import static mindustry.Vars.*;

public class VectorsPower{
    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);
        launch();
        Files.write(dir.resolve("powerworld.json"), scenarios().getBytes(StandardCharsets.UTF_8));
        Files.write(dir.resolve("powerbars.json"), bars().getBytes(StandardCharsets.UTF_8));
        Files.write(dir.resolve("buildvisibility.json"), visibility().getBytes(StandardCharsets.UTF_8));
        Files.write(dir.resolve("stattexts.json"), statTexts().getBytes(StandardCharsets.UTF_8));
        // last, since it puts an atlas and a player in, and loads the blocks
        Files.write(dir.resolve("powerdraws.json"), Draws.write().getBytes(StandardCharsets.UTF_8));
        Files.write(dir.resolve("statelements.json"), Trees.write().getBytes(StandardCharsets.UTF_8));
    }

    /** A table that keeps the text put in it, and whether each cell was set to the left. */
    static class TextTable extends arc.scene.ui.layout.Table{
        final Seq<String> texts = new Seq<>();
        final Seq<String> tips = new Seq<>();
        final Seq<arc.scene.ui.layout.Cell<?>> cells = new Seq<>();

        @Override
        @SuppressWarnings({"unchecked", "rawtypes"})
        public arc.scene.ui.layout.Cell<arc.scene.ui.Label> add(CharSequence text){
            texts.add(text.toString());
            super.add(new arc.scene.Element());
            tips.add((String)null);
            int index = tips.size - 1;
            arc.scene.ui.layout.Cell cell = new arc.scene.ui.layout.Cell(){
                @Override
                public arc.scene.ui.layout.Cell tooltip(String text){
                    tips.set(index, text);
                    return this;
                }
            };
            cells.add(cell);
            return cell;
        }

        String shown() throws Exception{
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < texts.size; i++){
                boolean left = (Scenario.findField(arc.scene.ui.layout.Cell.class, "align").getInt(cells.get(i)) & arc.util.Align.left) != 0;
                out.add("[" + quote(texts.get(i)) + ", " + left + (tips.get(i) == null ? "" : ", " + quote(tips.get(i))) + "]");
            }
            return out.toString();
        }
    }

    static String shown(StatValue value) throws Exception{
        TextTable table = new TextTable();
        value.display(table);
        return table.shown();
    }

    /**
     * What setStats gives every content: [type, name, time period, stats], each of its stats [category, stat, values],
     * and each value the text it shows, or null when it puts anything else in its table (or needs a client).
     */
    static String contentStats() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(ContentType type : ContentType.all){
            for(Content c : content.getBy(type)){
                if(!(c instanceof UnlockableContent) || c.minfo.mod != null || ((UnlockableContent)c).name.startsWith("test-")) continue;
                UnlockableContent one = (UnlockableContent)c;
                one.stats = new Stats();
                one.setStats();
                StringJoiner list = new StringJoiner(", ", "[", "]");
                for(var cat : one.stats.toMap()){
                    for(var stat : cat.value){
                        StringJoiner values = new StringJoiner(", ", "[", "]");
                        for(StatValue value : stat.value){
                            TextTable table = new TextTable();
                            String text = null;
                            try{
                                value.display(table);
                                if(table.getChildren().size == table.texts.size) text = table.shown();
                            }catch(NullPointerException | ExceptionInInitializerError | NoClassDefFoundError | IllegalArgumentException ignored){
                            }
                            values.add(String.valueOf(text));
                        }
                        list.add("[" + quote(cat.key.name) + ", " + quote(stat.key.name) + ", " + values + "]");
                    }
                }
                out.add("[" + quote(type.name()) + ", " + quote(one.name) + ", " + bits(one.stats.timePeriod) + ", " + list + "]");
            }
        }
        return out.toString();
    }

    static StatValue only(Block block, Stat stat){
        block.stats = new Stats();
        block.setStats();
        for(var cat : block.stats.toMap()){
            for(var entry : cat.value){
                if(entry.key == stat) return entry.value.first();
            }
        }
        throw new RuntimeException(block.name + " has no " + stat.name);
    }

    /**
     * What the reactors say of other numbers than their own: [itemDuration, heating, itemCapacity, heatConsumeRate, text]
     * of a thorium reactor's meltdown time, and [warmupSpeed, power use, power production, text] of an impact reactor's
     * warmup.
     */
    static String reactorTexts() throws Exception{
        StringJoiner nuclear = new StringJoiner(",\n", "[\n", "\n]"), impact = new StringJoiner(",\n", "[\n", "\n]");
        NuclearReactor thorium = (NuclearReactor)Blocks.thoriumReactor;
        float duration = thorium.itemDuration, heating = thorium.heating, rate = thorium.heatConsumeRate;
        int capacity = thorium.itemCapacity;
        // The random ones reach the numbers where the order Java rounds in shows.
        Rand rand = new Rand(20261223);
        Seq<float[]> melts = Seq.with(new float[][]{{360, 0.02f, 30, 0.8f}, {60, 0.02f, 30, 0f}, {120, 0.013f, 7, 0.3f}, {60, 0.01f, 3, 1f}, {77, 0.1f, 11, 2.7f},
            {60, 1f / 30f, 1, 0f}, {60, 0.034f, 1, 0f}, {1000, 0.5f, 200, 0.1f}, {33, 0.0101f, 13, 0.45f},
            {120, 0.01f, 10, 10}});
        for(int i = 0; i < 200; i++) melts.add(new float[]{rand.random(20f, 2000f), rand.random(0.001f, 1f), rand.random(1, 1000), rand.random(0f, 10f)});
        for(float[] m : melts){
            thorium.itemDuration = m[0]; thorium.heating = m[1]; thorium.itemCapacity = (int)m[2]; thorium.heatConsumeRate = m[3];
            nuclear.add("[" + bits(m[0]) + ", " + bits(m[1]) + ", " + (int)m[2] + ", " + bits(m[3]) + ", " + shown(only(thorium, Stat.meltdownTime)) + "]");
        }
        thorium.itemDuration = duration; thorium.heating = heating; thorium.itemCapacity = capacity; thorium.heatConsumeRate = rate;

        ImpactReactor reactor = (ImpactReactor)Blocks.impactReactor;
        float speed = reactor.warmupSpeed, production = reactor.powerProduction, usage = reactor.consPower.usage;
        float[][] warms = {{0.001f, 25f, 130f}, {0.0037f, 1f, 7f}, {0.05f, 3.3f, 3.4f}, {0.0002f, 0.1f, 900f}, {0.01f, 0f, 1f}, {0.013f, 5f, 5f},
            {0.001f, 2f, 65f}};
        for(float[] w : warms){
            reactor.warmupSpeed = w[0]; reactor.consPower.usage = w[1]; reactor.powerProduction = w[2];
            impact.add("[" + bits(w[0]) + ", " + bits(w[1]) + ", " + bits(w[2]) + ", " + shown(only(reactor, Stat.warmupTime)) + "]");
        }
        reactor.warmupSpeed = speed; reactor.powerProduction = production; reactor.consPower.usage = usage;
        return "{\"nuclear\": " + nuclear + ", \"impact\": " + impact + "}";
    }

    /**
     * The text of stats. The bundle is an empty one, which answers "???key???", so a text shows the key it came from.
     * Lists of [field, text] for each Stat, StatCat and StatUnit, the tooltip Stats.statInfo gives each Stat when only
     * every other one has an info text, what the values that are plain text show, contentStats() and
     * reactorTexts().
     */
    static String statTexts() throws Throwable{
        I18NBundle old = Core.bundle;
        Core.bundle = I18NBundle.createEmptyBundle();
        ObjectMap<String, String> texts = Core.bundle.getProperties();
        StringBuilder out = new StringBuilder("{");
        for(Class<?> type : new Class<?>[]{Stat.class, StatCat.class, StatUnit.class}){
            StringJoiner list = new StringJoiner(",\n", "[\n", "\n]");
            for(Field field : type.getFields()){
                if(!Modifier.isStatic(field.getModifiers()) || field.getType() != type) continue;
                list.add("[" + quote(field.getName()) + ", " + quote((String)type.getMethod("localized").invoke(field.get(null))) + "]");
            }
            out.append(out.length() > 1 ? ",\n" : "").append(quote(type.getSimpleName())).append(": ").append(list);
        }

        StringJoiner tips = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < Stat.all.size; i++){
            Stat stat = Stat.all.get(i);
            if(i % 2 == 0) texts.put("stat." + stat.name.toLowerCase(Locale.ROOT) + ".info", "text");
            String[] tip = {null};
            new Stats().statInfo(new arc.scene.ui.layout.Cell<arc.scene.Element>(){
                @Override
                public arc.scene.ui.layout.Cell<arc.scene.Element> tooltip(String text){
                    tip[0] = text;
                    return this;
                }
            }, stat);
            tips.add("[" + quote(stat.name) + ", " + (tip[0] == null ? "null" : quote(tip[0])) + "]");
        }
        texts.clear();
        out.append(",\n\"statInfo\": ").append(tips);

        StringJoiner values = new StringJoiner(",\n", "[\n", "\n]");
        values.add("[\"string\", " + shown(StatValues.string("@x@", 3, 4)) + "]");
        values.add("[\"bool\", true, " + shown(StatValues.bool(true)) + "]");
        values.add("[\"bool\", false, " + shown(StatValues.bool(false)) + "]");
        StatUnit[] units = {StatUnit.none, StatUnit.powerSecond, StatUnit.blocks, StatUnit.percent, StatUnit.heatUnits};
        for(float value : new float[]{0f, 1f, -1f, 0.5f, 1.5f, 0.999f, 1.0004f, 0.1f, 12.3456f, 1.255f, -3.75f, 60f / 7f, 1234567f, 0.0004f}){
            values.add("[\"multiplierModifier\", " + bits(value) + ", null, null, " + shown(StatValues.multiplierModifier(value)) + "]");
            values.add("[\"percentModifier\", " + bits(value) + ", null, null, " + shown(StatValues.percentModifier(value)) + "]");
            for(StatUnit unit : units){
                String args = "\", " + bits(value) + ", " + quote(unit.name) + ", ";
                values.add("[\"squared" + args + "null, " + shown(StatValues.squared(value, unit)) + "]");
                values.add("[\"number" + args + "null, " + shown(StatValues.number(value, unit)) + "]");
                values.add("[\"number" + args + "true, " + shown(StatValues.number(value, unit, true)) + "]");
                values.add("[\"multiplierModifier" + args + "null, " + shown(StatValues.multiplierModifier(value, unit)) + "]");
                values.add("[\"multiplierModifier" + args + "false, " + shown(StatValues.multiplierModifier(value, unit, false)) + "]");
                values.add("[\"percentModifier" + args + "null, " + shown(StatValues.percentModifier(value, unit)) + "]");
                values.add("[\"percentModifier" + args + "false, " + shown(StatValues.percentModifier(value, unit, false)) + "]");
            }
        }
        Rand rand = new Rand(20261223);
        for(int i = 0; i < 100; i++){
            float value = rand.random(0f, i % 2 == 0 ? 3f : 100000f);
            values.add("[\"percentModifier\", " + bits(value) + ", null, null, " + shown(StatValues.percentModifier(value)) + "]");
        }
        out.append(",\n\"values\": ").append(values);

        texts.put("stat.chance", "<{0}>");
        StringJoiner statuses = new StringJoiner(",\n", "[\n", "\n]");
        for(StatusEffect status : content.statusEffects()){
            for(float duration : new float[]{0f, 60f, 200f, 12345.6f}){
                for(float chance : new float[]{1f, 0.5f, 0.12345f}){
                    statuses.add("[" + quote(status.name) + ", " + bits(duration) + ", " + bits(chance) + ", " + quote(StatValues.statusText(status, duration, chance)) + "]");
                }
            }
        }
        for(int i = 0; i < 100; i++){
            float duration = rand.random(0f, 100000f), chance = rand.random(1f);
            statuses.add("[\"burning\", " + bits(duration) + ", " + bits(chance) + ", " + quote(StatValues.statusText(StatusEffects.burning, duration, chance)) + "]");
        }
        out.append(",\n\"statusText\": ").append(statuses);
        texts.clear();
        // The texts that take arguments, so the vectors show what they are given.
        String[][] formats = {{"bar.lerpwarmuptime", "<{0}|{1}>"}, {"bar.upto", "<{0}>"}, {"bullet.lightning", "[stat]<{0}|{1}>"},
            {"bullet.splashdamage", "[stat]<{0}|{1}>"}};
        StringJoiner given = new StringJoiner(", ", "[", "]");
        for(String[] format : formats){
            texts.put(format[0], format[1]);
            given.add("[" + quote(format[0]) + ", " + quote(format[1]) + "]");
        }
        out.append(",\n\"formats\": ").append(given);
        out.append(",\n\"content\": ").append(contentStats());
        out.append(",\n\"reactors\": ").append(reactorTexts());
        Core.bundle = old;
        return out.append("\n}\n").toString();
    }

    /**
     * What each BuildVisibility answers in every combination of the conditions they read. A case is the bits of its
     * index: playing, in a sector, legacy launch pads, the advanced launch pad unlocked, then the rules editor,
     * infiniteResources, lighting, fog and allowEditWorldProcessors. A string holds a case per character, 1 for visible.
     */
    static String visibility() throws Throwable{
        Vars.state = new GameState();
        Field unlocked = UnlockableContent.class.getDeclaredField("unlocked");
        unlocked.setAccessible(true);
        CampaignRules campaign = Planets.serpulo.campaignRules;
        StringBuilder out = new StringBuilder("{");
        for(Field field : BuildVisibility.class.getFields()){
            if(!Modifier.isStatic(field.getModifiers())) continue;
            BuildVisibility one = (BuildVisibility)field.get(null);
            out.append(out.length() > 1 ? "," : "").append("\n\"").append(field.getName()).append("\": \"");
            for(int i = 0; i < 1 << 9; i++){
                Reflect.set(state, "state", (i & 1) != 0 ? GameState.State.playing : GameState.State.menu);
                state.rules.sector = (i & 2) != 0 ? Planets.serpulo.sectors.first() : null;
                campaign.legacyLaunchPads = (i & 4) != 0;
                unlocked.setBoolean(Blocks.advancedLaunchPad, (i & 8) != 0);
                state.rules.editor = (i & 16) != 0;
                state.rules.infiniteResources = (i & 32) != 0;
                state.rules.lighting = (i & 64) != 0;
                state.rules.fog = (i & 128) != 0;
                state.rules.allowEditWorldProcessors = (i & 256) != 0;
                out.append(one.visible() ? '1' : '0');
            }
            out.append('"');
        }
        return out.append("\n}\n").toString();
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

    /** A block that makes heat from the copper in it, for the reactors that take heat. */
    public static class TestHeater extends Block{
        public TestHeater(String name){
            super(name);
            update = hasItems = true;
            itemCapacity = 100;
        }

        public class TestHeaterBuild extends Building implements HeatBlock{
            @Override
            public float heat(){
                return items.get(Items.copper) * 2.5f;
            }

            @Override
            public float heatFrac(){
                return 1f;
            }
        }
    }

    /** The blocks around the power blocks: what a graph's other ends do, without another lane's buildings. The replay
     * makes the same ones, in this order. */
    static void testBlocks(){
        new Block("test-consumer"){{
            update = true;
            consumePower(0.7f);
        }};
        // needs an item, so without one it is a consumer that asks for nothing
        new Block("test-picky"){{
            update = true;
            size = 2;
            hasItems = true;
            consumePower(1.3f);
            consumeItem(Items.copper);
        }};
        new Block("test-buffer"){{
            update = true;
            consumePowerBuffered(90f);
        }};
        new Block("test-dynamic"){{
            update = true;
            hasItems = true;
            itemCapacity = 100;
            consumePowerDynamic(b -> b.items.get(Items.copper) * 0.3f);
        }};
        new Block("test-conductor"){{
            update = true;
            hasPower = true;
            conductivePower = true;
        }};
        new Block("test-insulator"){{
            update = true;
            insulated = true;
        }};
        new Block("test-drinker"){{
            update = true;
            hasLiquids = true;
            liquidCapacity = 7f;
            consumeLiquid(Liquids.water, 0.02f);
        }};
        // GeneratorBuild itself, whose production a scenario sets
        new PowerGenerator("test-generator"){{
            powerProduction = 3f;
        }};
        new TestHeater("test-heater");
    }

    /** The fields each building class adds to what a save holds, by the class that declares them. */
    static final Object[][] WATCHED = {
        {Building.class, "efficiency", "optionalEfficiency", "potentialEfficiency", "shouldConsumePower", "timeScale"},
        {PowerGenerator.GeneratorBuild.class, "generateTime"},
        {ConsumeGenerator.ConsumeGeneratorBuild.class, "warmup", "totalTime", "efficiencyMultiplier", "itemDurationMultiplier"},
        {ThermalGenerator.ThermalGeneratorBuild.class, "sum"},
        {NuclearReactor.NuclearReactorBuild.class, "heatLastFrame", "heatProgress"},
        {ImpactReactor.ImpactReactorBuild.class, "totalProgress"},
        {VariableReactor.VariableReactorBuild.class, "sideHeat", "totalProgress"},
        {LightBlock.LightBuild.class, "smoothTime"},
        {LongPowerNode.LongPowerNodeBuild.class, "warmup"},
        {BeamNode.BeamNodeBuild.class, "links", "dests"},
    };

    static String quote(String s){
        return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n") + "\"";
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
        final String name;
        boolean first = true, balance;
        int tick = 0;
        /** What end() puts back. */
        final Seq<Runnable> restore = new Seq<>();
        /** How often each event fired since the scenario began. */
        static final int[] fired = new int[2];
        static final EventType.Trigger[] TRIGGERS = {EventType.Trigger.impactPower, EventType.Trigger.thoriumReactorOverheat};

        static{
            for(int i = 0; i < TRIGGERS.length; i++){
                int index = i;
                Events.run(TRIGGERS[i], () -> fired[index]++);
            }
        }

        Scenario(String name, int w, int h) throws Exception{
            this.name = name;
            logic.reset();
            Arrays.fill(fired, 0);
            Groups.clear();
            // A new fire or puddle asks for random numbers that one from its pool doesn't, so the pools start empty.
            Groups.updatePooling();
            Fire.create();
            Pools.get(Fire.class, null).clear();
            Puddle.create();
            Pools.get(Puddle.class, null).clear();
            Bullet.create();
            Pools.get(Bullet.class, null).clear();
            Time.clear();
            Time.setInternalTime(0);
            Time.time = 0f;
            Time.delta = 1f;
            findField(PowerNode.class, "maxRange").setFloat(null, 0f);
            state.envAttrs.clear();
            Mathf.rand.setSeed(20261223L);
            Tiles tiles = world.resize(w, h);
            world.beginMapLoad();
            tiles.fill();
            for(Tile tile : tiles) tile.setFloor(Blocks.stone.asFloor());
            world.endMapLoad();
            state.set(GameState.State.playing);
            json.append("{\"name\": ").append(quote(name)).append(", \"w\": ").append(w).append(", \"h\": ").append(h);
        }

        /** Samples hold each graph's balance too. */
        Scenario balance(){
            balance = true;
            return this;
        }

        void op(String name, String args){
            json.append(first ? ", \"balance\": " + balance + ", \"ops\": [\n" : ",\n");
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

        /** Every building, by position: Groups.build only holds those that update. */
        static Seq<Building> buildings(){
            Seq<Building> all = new Seq<>();
            for(Tile tile : world.tiles){
                if(tile.build != null && tile.isCenter()) all.add(tile.build);
            }
            all.sort(Building::pos);
            return all;
        }

        static void sort(){
            for(Building b : buildings()){
                b.proximity.sort(Building::pos);
                if(b.power != null) sort(b.power.graph);
            }
        }

        static void sort(PowerGraph graph){
            graph.all.sort(Building::pos);
            graph.producers.sort(Building::pos);
            graph.consumers.sort(Building::pos);
            graph.batteries.sort(Building::pos);
        }

        void floor(String name, int x, int y, int x2, int y2){
            for(int cy = y; cy <= y2; cy++){
                for(int cx = x; cx <= x2; cx++) world.tile(cx, cy).setFloor(block(name).asFloor());
            }
            op("floor", "\"floor\": " + quote(name) + ", " + at(x, y) + ", \"x2\": " + x2 + ", \"y2\": " + y2);
        }

        /** A rule, by its field's name. */
        void rule(String name, Object value) throws Exception{
            Rules.class.getField(name).set(state.rules, value);
            op("rule", "\"name\": " + quote(name) + ", \"value\": " + (value instanceof Float f ? "{\"f\": " + bits(f) + "}" : value));
        }

        void ambient(float a){
            state.rules.ambientLight.a = a;
            op("ambient", "\"a\": " + bits(a));
        }

        void envAttr(String name, float value){
            state.envAttrs.set(Attribute.get(name), value);
            op("envAttr", "\"name\": " + quote(name) + ", \"value\": " + bits(value));
        }

        void cheat(Team team){
            state.rules.teams.get(team).cheat = true;
            op("cheat", "\"team\": " + team.id);
        }

        /** Puts a block down as a map does: no placed(). */
        void put(String name, int x, int y, int rotation, Team team){
            sort();
            world.tile(x, y).setBlock(block(name), team, rotation);
            op("put", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"rot\": " + rotation + ", \"team\": " + team.id);
        }

        void put(String name, int x, int y){
            put(name, x, y, 0, Team.sharded);
        }

        /** Puts a block down as a builder does, so nodes link themselves. */
        void place(String name, int x, int y, Team team){
            sort();
            world.tile(x, y).setBlock(block(name), team, 0);
            sort();
            build(x, y).placed();
            op("place", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"team\": " + team.id);
        }

        void place(String name, int x, int y){
            place(name, x, y, Team.sharded);
        }

        void remove(int x, int y){
            sort();
            world.tile(x, y).remove();
            op("remove", at(x, y));
        }

        /** Carries a building somewhere else, as a unit does with BuildPayload. */
        void move(int x, int y, int x2, int y2){
            sort();
            Building b = build(x, y);
            b.pickedUp();
            b.tile.remove();
            b.afterPickedUp();
            world.tile(x2, y2).setBlock(b.block, b.team, b.rotation, () -> b);
            b.dropped();
            op("move", at(x, y) + ", \"x2\": " + x2 + ", \"y2\": " + y2);
        }

        /** What each building's bars show. */
        @SuppressWarnings("unchecked")
        void bars() throws Exception{
            sort();
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            for(Building b : buildings()){
                StringJoiner bars = new StringJoiner(", ", "[", "]");
                var map = (OrderedMap<String, Func<Building, mindustry.ui.Bar>>)findField(b.block.getClass(), "barMap").get(b.block);
                for(String key : map.keys()){
                    mindustry.ui.Bar bar = map.get(key).get(b);
                    float value = field(bar, "value"), last = field(bar, "lastValue");
                    bar.act(0f);
                    bars.add("[" + quote(key) + ", " + quote(findField(bar.getClass(), "name").get(bar).toString()) + ", " + quote(bar.color.toString()) + ", "
                        + quote(findField(bar.getClass(), "blinkColor").get(bar).toString()) + ", " + bits(value) + ", " + bits(last) + ", "
                        + bits(((Floatp)findField(bar.getClass(), "fraction").get(bar)).get()) + "]");
                }
                out.add("[" + b.pos() + ", " + bars + "]");
            }
            op("bars", "\"out\": " + out);
        }

        static float field(Object of, String name) throws Exception{
            return findField(of.getClass(), name).getFloat(of);
        }

        /** Tells a building it was built over others, which then go. */
        void overwrote(int x, int y, int... over){
            sort();
            Seq<Building> previous = new Seq<>();
            StringJoiner positions = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < over.length; i += 2){
                previous.add(build(over[i], over[i + 1]));
                positions.add("[" + over[i] + ", " + over[i + 1] + "]");
            }
            build(x, y).overwrote(previous);
            op("overwrote", at(x, y) + ", \"over\": " + positions);
        }

        void link(int x, int y, int x2, int y2){
            sort();
            build(x, y).configured(null, Point2.pack(x2, y2));
            op("link", at(x, y) + ", \"x2\": " + x2 + ", \"y2\": " + y2);
        }

        void links(int x, int y, int... points){
            sort();
            Point2[] value = new Point2[points.length / 2];
            StringJoiner text = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < value.length; i++){
                value[i] = new Point2(points[i * 2], points[i * 2 + 1]);
                text.add("[" + value[i].x + ", " + value[i].y + "]");
            }
            build(x, y).configured(null, value);
            op("links", at(x, y) + ", \"points\": " + text);
        }

        void configInt(int x, int y, int value){
            build(x, y).configured(null, value);
            op("configInt", at(x, y) + ", \"value\": " + value);
        }

        /** A player tapping one building with another selected. */
        void tap(int x, int y, int x2, int y2){
            sort();
            boolean result = build(x, y).onConfigureBuildTapped(build(x2, y2));
            op("tap", at(x, y) + ", \"x2\": " + x2 + ", \"y2\": " + y2 + ", \"out\": " + result);
        }

        /** A generator's own explosion, without its building being destroyed. */
        void explode(int x, int y){
            sort();
            ((PowerGenerator.GeneratorBuild)build(x, y)).onExplosion();
            op("explode", at(x, y));
        }

        void kill(int x, int y){
            sort();
            build(x, y).kill();
            op("kill", at(x, y));
        }

        void enabled(int x, int y, boolean on){
            build(x, y).enabled = on;
            op("enabled", at(x, y) + ", \"value\": " + on);
        }

        void status(int x, int y, float value){
            build(x, y).power.status = value;
            op("status", at(x, y) + ", \"value\": " + bits(value));
        }

        /** Sets a building's own float. */
        void set(int x, int y, String field, float value) throws Exception{
            Building b = build(x, y);
            findField(b.getClass(), field).setFloat(b, value);
            op("set", at(x, y) + ", \"field\": " + quote(field) + ", \"value\": " + bits(value));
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

        void team(int x, int y, Team team){
            sort();
            build(x, y).changeTeam(team);
            op("team", at(x, y) + ", \"team\": " + team.id);
        }

        /** What a logic processor's control instruction does to a light. */
        void color(int x, int y, double packed){
            build(x, y).control(LAccess.color, packed, 0, 0, 0);
            op("color", at(x, y) + ", \"value\": " + quote(Long.toHexString(Double.doubleToLongBits(packed))));
        }

        /** Sets a number of a block's class for the scenario, or a boolean, as 1 or 0. */
        void blockField(String name, String field, float value) throws Exception{
            Field f = findField(block(name).getClass(), field);
            float before = f.getType() == boolean.class ? (f.getBoolean(block(name)) ? 1 : 0) : f.getType() == int.class ? f.getInt(block(name)) : f.getFloat(block(name));
            restore.add(() -> setNumber(f, block(name), before));
            setNumber(f, block(name), value);
            op("blockField", "\"block\": " + quote(name) + ", \"field\": " + quote(field) + ", \"value\": " + bits(value));
        }

        static void setNumber(Field f, Object of, float value){
            if(f.getType() == int.class && value != (int)value) throw new IllegalArgumentException(f.getName() + " is an int");
            try{
                if(f.getType() == boolean.class) f.setBoolean(of, value != 0); else if(f.getType() == int.class) f.setInt(of, (int)value); else f.setFloat(of, value);
            }catch(IllegalAccessException e){
                throw new RuntimeException(e);
            }
        }

        /** Puts a block with no building down over an area, on every so many tiles. */
        void props(String name, int x, int y, int x2, int y2, int every){
            for(int cy = y; cy <= y2; cy += every){
                for(int cx = x; cx <= x2; cx += every){
                    if(world.tile(cx, cy).build == null) world.tile(cx, cy).setBlock(block(name));
                }
            }
            op("props", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"x2\": " + x2 + ", \"y2\": " + y2 + ", \"every\": " + every);
        }

        /** What an explosion leaves: fires [tile, lifetime], puddles [tile, liquid, amount, accepting] and blocks with no building [tile, block]. */
        void left(){
            StringJoiner fires = new StringJoiner(", ", "[", "]"), puddles = new StringJoiner(", ", "[", "]"), props = new StringJoiner(", ", "[", "]");
            for(Tile tile : world.tiles){
                Fire fire = Fires.get(tile);
                if(fire != null) fires.add("[" + tile.pos() + ", " + bits(fire.lifetime) + "]");
                Puddle puddle = Puddles.get(tile);
                if(puddle != null) puddles.add("[" + tile.pos() + ", " + quote(puddle.liquid.name) + ", " + bits(puddle.amount) + ", " + bits(puddle.accepting) + "]");
                if(tile.build == null && tile.block() != Blocks.air) props.add("[" + tile.pos() + ", " + quote(tile.block().name) + "]");
            }
            op("left", "\"fires\": " + fires + ", \"puddles\": " + puddles + ", \"props\": " + props + ", \"rand\": " + rand() + bullets());
        }

        /** Whether one node could link to a building. */
        void linkValid(int x, int y, int x2, int y2){
            PowerNode node = (PowerNode)build(x, y).block;
            op("linkValid", at(x, y) + ", \"x2\": " + x2 + ", \"y2\": " + y2 + ", \"out\": ["
                + node.linkValid(build(x, y), build(x2, y2)) + ", " + node.linkValid(build(x, y), build(x2, y2), false) + ", "
                + node.overlaps(world.tile(x, y), world.tile(x2, y2)) + ", " + PowerNode.insulated(build(x, y), build(x2, y2)) + "]");
        }

        /** The links a node would make, and those the nodes around a block would, if it were placed here. */
        void potential(String name, int x, int y, Team team) throws Exception{
            sort();
            Block found = block(name);
            StringJoiner own = new StringJoiner(", ", "[", "]"), nodes = new StringJoiner(", ", "[", "]"), beams = new StringJoiner(", ", "[", "]");
            Tile tile = world.tile(x, y);
            if(found instanceof PowerNode){
                Method links = PowerNode.class.getDeclaredMethod("getPotentialLinks", Tile.class, Team.class, Cons.class);
                links.setAccessible(true);
                links.invoke(found, tile, team, (Cons<Building>)b -> own.add(b.pos() + ""));
            }
            PowerNode.getNodeLinks(tile, found, team, b -> nodes.add(b.pos() + ""));
            BeamNode.getNodeLinks(tile, found, team, b -> beams.add(b.pos() + ""));
            op("potential", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"team\": " + team.id + ", \"own\": " + own
                + ", \"nodes\": " + nodes + ", \"beams\": " + beams);
        }

        /** potential, on every tile of a rectangle. */
        void potentials(String name, int x, int y, int x2, int y2) throws Exception{
            for(int cy = y; cy <= y2; cy++){
                for(int cx = x; cx <= x2; cx++) potential(name, cx, cy, Team.sharded);
            }
        }

        /** The tiles a node at x, y reaches, row by row: 1 by its own size, 2 by a 2x2 block there, 4 by a 3x3 one. */
        void reach(String name, int x, int y) throws Exception{
            PowerNode node = (PowerNode)block(name);
            Method overlaps = PowerNode.class.getDeclaredMethod("overlaps", float.class, float.class, Tile.class, Block.class, float.class);
            overlaps.setAccessible(true);
            Tile src = world.tile(x, y);
            float fx = src.worldx() + node.offset, fy = src.worldy() + node.offset, range = node.laserRange * tilesize;
            StringBuilder found = new StringBuilder();
            for(int cy = 0; cy < world.height(); cy++){
                for(int cx = 0; cx < world.width(); cx++){
                    Tile other = world.tile(cx, cy);
                    found.append((node.overlaps(src, other) ? 1 : 0)
                        + ((boolean)overlaps.invoke(node, fx, fy, other, block("test-picky"), range) ? 2 : 0)
                        + ((boolean)overlaps.invoke(node, fx, fy, other, block("battery-large"), range) ? 4 : 0));
                }
            }
            op("reach", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"out\": " + quote(found.toString()));
        }

        /** Updates one building by itself, since upstream never updates a laser node. */
        void update(int x, int y, int times, float delta){
            Time.setDeltaProvider(() -> delta);
            Time.update();
            for(int i = 0; i < times; i++) build(x, y).update();
            op("update", at(x, y) + ", \"times\": " + times + ", \"delta\": " + bits(delta));
        }

        void canPlaceOn(String name, int x, int y){
            op("canPlaceOn", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"out\": " + block(name).canPlaceOn(world.tile(x, y), Team.sharded, 0));
        }

        /** Runs n ticks of the given delta, sampling every so many (and at the last). */
        void step(int n, int every, float delta) throws Exception{
            Time.setDeltaProvider(() -> delta);
            StringJoiner samples = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 1; i <= n; i++){
                tick++;
                state.tick += delta;
                state.updateId++;
                sort();
                Time.update();
                Groups.powerGraph.update();
                Groups.build.update();
                Groups.bullet.update();
                if(i % every == 0 || i == n) samples.add(sample());
            }
            op("step", "\"n\": " + n + ", \"every\": " + every + ", \"delta\": " + bits(delta) + ", \"samples\": " + samples);
        }

        /** The bullets there are, if any: fireballs, and the lightning of a battery that dies charged. */
        String bullets(){
            if(Groups.bullet.isEmpty()) return "";
            StringJoiner out = new StringJoiner(", ", ", \"bullets\": [", "]");
            for(Bullet b : Groups.bullet){
                StringJoiner one = new StringJoiner(", ", "[", "]").add(b.type.id + "").add(b.team.id + "");
                for(float f : new float[]{b.x, b.y, b.vel.x, b.vel.y, b.rotation(), b.damage, b.time, b.lifetime}) one.add(bits(f));
                out.add(one.toString());
            }
            return out.toString();
        }

        String sample() throws Exception{
            sort();
            StringJoiner builds = new StringJoiner(", ", "[", "]"), graphs = new StringJoiner(", ", "[", "]");
            Seq<PowerGraph> seen = new Seq<>();
            for(Building b : buildings()){
                StringJoiner watched = new StringJoiner(", ", "[", "]");
                for(Object[] entry : WATCHED){
                    if(!((Class<?>)entry[0]).isInstance(b)) continue;
                    for(int i = 1; i < entry.length; i++) watched.add(value(findField((Class<?>)entry[0], (String)entry[i]).get(b)));
                }
                builds.add("[" + b.pos() + ", " + quote(bytes(b)) + ", " + watched + "]");
                if(b.power != null && !seen.contains(b.power.graph, true)) seen.add(b.power.graph);
            }
            seen.sort(g -> g.all.first().pos());
            int listed = 0;
            for(PowerGraph g : seen){
                StringJoiner all = new StringJoiner(", ", "[", "]");
                for(Building b : g.all) all.add(b.pos() + "");
                StringJoiner numbers = new StringJoiner(", ", "[", "]");
                for(float f : new float[]{g.getLastPowerProduced(), g.getLastPowerNeeded(), g.getLastPowerStored(), g.getLastScaledPowerIn(),
                    g.getLastScaledPowerOut(), g.getLastCapacity(), g.getSatisfaction(), g.getBatteryStored(), g.getBatteryCapacity(), g.getTotalBatteryCapacity()}){
                    numbers.add(bits(f));
                }
                if(balance) numbers.add(bits(g.getPowerBalance())).add(g.hasPowerBalanceSamples() + "");
                graphs.add("[" + all + ", " + numbers + "]");
                listed += g.all.size;
            }
            return "{\"tick\": " + tick + ", \"builds\": " + builds + ", \"graphs\": " + graphs + ", \"updaters\": " + Groups.powerGraph.size()
                + ", \"rand\": " + rand() + bullets() + "}";
        }

        static String rand(){
            return "[\"" + Long.toHexString(Mathf.rand.getState(0)) + "\", \"" + Long.toHexString(Mathf.rand.getState(1)) + "\"]";
        }

        static String bytes(Building b){
            ByteArrayOutputStream stream = new ByteArrayOutputStream();
            b.writeAll(new Writes(new DataOutputStream(stream)));
            StringBuilder hex = new StringBuilder();
            for(byte v : stream.toByteArray()) hex.append(Character.forDigit((v >> 4) & 15, 16)).append(Character.forDigit(v & 15, 16));
            return hex.toString();
        }

        static Field findField(Class<?> of, String name) throws Exception{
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
            if(v instanceof Double d) return quote(Long.toHexString(Double.doubleToLongBits(d)));
            if(v instanceof Boolean || v instanceof Integer) return v.toString();
            if(v instanceof Building b) return b.pos() + "";
            if(v instanceof Tile t) return t.pos() + "";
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

        /** What every building answers: warmup, progress, production, status, sound, heat, config and senses. */
        void ask() throws Exception{
            StringJoiner builds = new StringJoiner(", ", "[\n", "\n]");
            for(Building b : buildings()){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(float f : new float[]{b.warmup(), b.totalProgress(), b.getPowerProduction(), b.ambientVolume()}) out.add(bits(f));
                out.add(value(b.status()));
                if(b.block instanceof PowerNode || b.block instanceof LightBlock) out.add(value(b.config()));
                if(b instanceof HeatBlock h) out.add(bits(h.heat())).add(bits(h.heatFrac()));
                if(b instanceof HeatConsumer h) out.add(value(h.sideHeat())).add(bits(h.heatRequirement()));
                if(b instanceof PowerGenerator.GeneratorBuild g) out.add(g.shouldExplode() + "").add(b.consumeTriggerValid() + "");
                for(LAccess sensor : new LAccess[]{LAccess.heat, LAccess.color, LAccess.efficiency, LAccess.powerNetStored, LAccess.powerNetCapacity,
                    LAccess.powerNetIn, LAccess.powerNetOut, LAccess.powerCapacity, LAccess.totalPower}){
                    out.add(value(b.sense(sensor)));
                }
                builds.add("[" + b.pos() + ", " + out + "]");
            }
            StringJoiner updating = new StringJoiner(", ", "[", "]");
            for(Building b : Groups.build) updating.add(b.pos() + "");
            StringJoiner events = new StringJoiner(", ", "[", "]");
            for(int count : fired) events.add(count + "");
            op("ask", "\"updating\": " + updating + ", \"fired\": " + events + ", \"maxRange\": " + bits(findField(PowerNode.class, "maxRange").getFloat(null)) + ", \"out\": " + builds);
        }

        /** Each building's bytes read into a new building of its block and written again. */
        void reread(){
            StringJoiner builds = new StringJoiner(", ", "[", "]");
            for(Building b : buildings()){
                ByteArrayOutputStream stream = new ByteArrayOutputStream();
                b.writeAll(new Writes(new DataOutputStream(stream)));
                Building other = b.block.newBuilding().create(b.block, b.team);
                other.tile = b.tile;
                other.readAll(new Reads(new DataInputStream(new ByteArrayInputStream(stream.toByteArray()))), b.version());
                builds.add(quote(bytes(other)));
            }
            op("reread", "\"out\": " + builds);
        }

        String end() throws Exception{
            ask();
            reread();
            for(Runnable r : restore) r.run();
            return json + "\n], \"rand\": " + rand() + "}";
        }
    }

    /** What each bar's text is made of, by its key. */
    static final String[][] BARS = {{"bar.poweroutput", "makes {0}"}, {"bar.powerbalance", "balance {0}"}, {"bar.powerstored", "{0} of {1}"},
        {"bar.powerlines", "{0} / {1} lines"}, {"bar.heatpercent", "{0} heat, {1}%"}, {"bar.poweramount", "holds {0}"}, {"bar.items", "{0} items"},
        {"bar.heat", "Heat"}, {"bar.input", "In"}, {"bar.output", "Out"}, {"bar.instability", "Instability"}};

    /**
     * What every building's bars show, in worlds with powerworld.json's ops and one more, "bars": for each building, by
     * position, [position, [[name, text, color, the color it blinks, value, last value, fraction]...]], after the first update.
     * A bar with no text yet has none.
     */
    static String bars() throws Exception{
        I18NBundle old = Core.bundle;
        Core.bundle = I18NBundle.createEmptyBundle();
        Scenario.findField(I18NBundle.class, "formatter").set(Core.bundle, new TextFormatter(Locale.ROOT, true));
        StringJoiner texts = new StringJoiner(", ", "{", "}");
        for(String[] bar : BARS){
            Core.bundle.getProperties().put(bar[0], bar[1]);
            texts.add(quote(bar[0]) + ": " + quote(bar[1]));
        }
        String billions = UI.billions, millions = UI.millions, thousands = UI.thousands;
        UI.billions = "B";
        UI.millions = "M";
        UI.thousands = "K";
        StringJoiner out = new StringJoiner(",\n", "{\"texts\": " + texts + ",\n\"scenarios\": [\n", "\n]}\n");

        // Graphs with and without batteries, production and need, from none of each to more than a thousand a second.
        Scenario s = new Scenario("balance", 40, 24).balance();
        s.put("test-generator", 4, 4);
        s.put("battery", 5, 4);
        s.put("test-consumer", 6, 4);
        s.put("test-buffer", 7, 4);
        s.put("power-node", 5, 5);
        s.put("power-node-large", 10, 6);
        s.put("diode", 9, 10);
        s.put("battery", 8, 10);
        s.put("battery-large", 11, 10);
        s.put("diode", 20, 10, 1, Team.sharded);
        s.put("power-node", 20, 11);
        s.put("beam-node", 26, 4);
        s.put("beam-node", 30, 4);
        s.put("beam-tower", 26, 12);
        s.put("surge-tower", 34, 18);
        s.put("illuminator", 30, 10);
        s.put("test-dynamic", 26, 5);
        s.bars();
        s.step(3, 3, 1f);
        s.bars();
        s.link(5, 5, 10, 6);
        s.set(4, 4, "productionEfficiency", 1f);
        s.step(9, 9, 1f);
        s.bars();
        s.set(4, 4, "productionEfficiency", 77.7f);
        s.status(8, 10, 0.37f);
        s.status(11, 10, 0.81f);
        s.boost(4, 4, 1.75f, 200f);
        s.items(26, 5, Items.copper, 13);
        s.step(70, 70, 1f);
        s.bars();
        s.set(4, 4, "productionEfficiency", -31000f);
        s.items(26, 5, Items.copper, 80);
        s.step(70, 70, 1.3f);
        s.bars();
        for(float made : new float[]{0.4f, 2f, 9f, 1.2e4f, 0.1f, 3.3e7f, 7e14f, Float.POSITIVE_INFINITY, Float.NaN}){
            s.set(4, 4, "productionEfficiency", made);
            s.step(70, 70, 1f);
            s.bars();
            // What the graph last saw, not what is so now.
            s.enabled(6, 4, false);
            s.enabled(4, 4, false);
            s.bars();
            s.enabled(6, 4, true);
            s.enabled(4, 4, true);
            s.boost(6, 4, 3f, 1f);
            s.bars();
        }
        out.add(s.end());

        // Diodes, each way around, between batteries that hold more behind than in front, less, as much, and none.
        s = new Scenario("diodes", 40, 12);
        float[][] held = {{0.9f, 0.1f}, {0.2f, 0.6f}, {0.5f, 0.5f}, {1f, 0f}};
        for(int i = 0; i < held.length; i++){
            s.put("battery", 3 + i * 8, 4);
            s.put("diode", 4 + i * 8, 4, i % 2 * 2, Team.sharded);
            s.put("battery", 5 + i * 8, 4);
            // A graph of nothing but batteries never updates its numbers.
            s.put("test-generator", 2 + i * 8, 4);
            s.put("test-consumer", 6 + i * 8, 4);
            s.status(3 + i * 8, 4, held[i][0]);
            s.status(5 + i * 8, 4, held[i][1]);
        }
        s.put("diode", 20, 9, 1, Team.sharded);
        s.put("battery", 20, 10);
        s.bars();
        s.step(1, 1, 1f);
        s.bars();
        s.step(5, 5, 1f);
        s.bars();
        out.add(s.end());

        // Every generator and reactor, from cold to past its limits, some of them sped up.
        s = new Scenario("reactors", 60, 40);
        Seq<Block> blocks = content.blocks().select(b -> b instanceof PowerGenerator && !b.name.startsWith("test-"));
        IntSeq places = new IntSeq();
        int x = 4, y = 4;
        for(Block block : blocks){
            s.put(block.name, x, y);
            places.add(Point2.pack(x, y));
            x += 7;
            if(x > 54){
                x = 4;
                y += 7;
            }
        }
        s.bars();
        Rand rand = new Rand(77);
        for(int round = 0; round < 12; round++){
            for(int i = 0; i < blocks.size; i++){
                Block block = blocks.get(i);
                int px = Point2.x(places.get(i)), py = Point2.y(places.get(i));
                s.set(px, py, "productionEfficiency", round == 0 ? 1f : rand.random(-0.2f, 2f));
                if(round % 3 == 1) s.boost(px, py, rand.random(1f, 3f), 1000f);
                if(block instanceof NuclearReactor) s.set(px, py, "heat", rand.random(-0.1f, 1.2f));
                if(block instanceof HeaterGenerator) s.set(px, py, "heat", round == 1 ? 0f : rand.random(0f, 20f));
                if(block instanceof VariableReactor){
                    s.set(px, py, "heat", round == 1 ? 0f : round == 2 ? -3.7f : rand.random(0f, 200f));
                    s.set(px, py, "instability", rand.random(-0.1f, 1.2f));
                }
            }
            s.bars();
        }
        out.add(s.end());

        UI.billions = billions;
        UI.millions = millions;
        UI.thousands = thousands;
        Core.bundle = old;
        return out.toString();
    }

    static String scenarios() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        Scenario s;

        // One graph of touching blocks: production against need, a battery's charge, consumers that ask for nothing.
        s = new Scenario("graph", 24, 12).balance();
        s.put("test-generator", 4, 4);
        s.put("battery", 5, 4);
        s.put("test-consumer", 6, 4);
        s.put("test-conductor", 7, 4);
        s.put("test-buffer", 8, 4);
        s.put("battery", 9, 4);
        s.put("test-dynamic", 10, 4);
        s.put("test-picky", 11, 4);
        s.put("battery-large", 5, 6);
        s.step(3, 1, 1f);
        s.set(4, 4, "productionEfficiency", 1f);
        s.step(20, 3, 1f);
        s.items(10, 4, Items.copper, 7);
        s.step(30, 6, 1f);
        s.items(11, 4, Items.copper, 2);
        s.step(40, 7, 1f);
        s.set(4, 4, "productionEfficiency", 0.3f);
        s.items(10, 4, Items.copper, 60);
        s.step(40, 5, 0.37f);
        s.enabled(9, 4, false);
        s.enabled(6, 4, false);
        s.step(20, 5, 2.6f);
        s.enabled(9, 4, true);
        s.status(5, 6, 0.0004f);
        s.step(20, 4, 1f);
        s.ask();
        s.boost(4, 4, 2.5f, 12f);
        s.boost(10, 4, 1.5f, 30f);
        s.step(40, 6, 1f);
        s.enabled(4, 4, false);
        s.step(80, 9, 1f);
        out.add(s.end());

        // Consumers side by side share no graph; a conductor or a battery between them joins them. Removal splits.
        s = new Scenario("proximity", 24, 14);
        s.put("test-generator", 3, 3);
        s.put("test-consumer", 4, 3);
        s.put("test-consumer", 5, 3);
        s.put("test-consumer", 5, 4);
        s.put("test-insulator", 3, 4);
        s.put("test-consumer", 3, 5);
        s.set(3, 3, "productionEfficiency", 0.45f);
        s.step(4, 1, 1f);
        s.put("test-conductor", 4, 4);
        s.step(4, 1, 1f);
        s.put("battery", 4, 5);
        s.status(4, 5, 0.75f);
        s.put("battery", 6, 3);
        s.status(6, 3, 0.25f);
        s.put("test-generator", 7, 3);
        s.step(10, 2, 1f);
        s.put("test-consumer", 8, 3, 0, Team.crux);
        s.put("battery", 7, 4, 0, Team.crux);
        s.step(5, 1, 1f);
        s.remove(4, 4);
        s.step(10, 3, 1f);
        s.remove(6, 3);
        s.step(5, 1, 1f);
        s.remove(3, 3);
        s.step(5, 1, 1f);
        s.team(7, 3, Team.crux);
        s.step(5, 1, 1f);
        s.team(7, 4, Team.sharded);
        s.team(4, 5, Team.crux);
        s.step(5, 1, 1f);
        s.cheat(Team.crux);
        s.step(3, 1, 1f);
        out.add(s.end());

        // Nodes that link themselves as they are placed, by range, distance, fullness and insulation.
        s = new Scenario("node placement", 60, 40);
        s.place("test-generator", 10, 10);
        s.place("power-node", 13, 10);
        s.place("battery", 17, 12);
        s.place("test-consumer", 19, 10);
        s.place("test-consumer", 14, 10);
        s.place("power-node-large", 22, 14);
        s.place("test-buffer", 30, 14);
        s.place("test-insulator", 27, 20);
        s.place("test-insulator", 28, 20);
        s.place("test-insulator", 26, 20);
        s.place("test-consumer", 27, 24);
        s.place("power-node", 33, 14);
        s.place("test-consumer", 34, 18, Team.crux);
        s.place("power-node", 35, 19, Team.crux);
        s.place("surge-tower", 40, 30);
        s.place("surge-tower", 44, 8);
        s.place("test-picky", 38, 14);
        s.place("test-conductor", 11, 13);
        s.set(10, 10, "productionEfficiency", 1f);
        s.status(17, 12, 0.5f);
        s.step(10, 3, 1f);
        s.potential("power-node", 16, 16, Team.sharded);
        s.potential("power-node-large", 25, 17, Team.sharded);
        s.potential("power-node", 34, 16, Team.crux);
        s.potential("test-consumer", 24, 10, Team.sharded);
        s.potential("battery-large", 30, 18, Team.sharded);
        s.potential("solar-panel", 9, 10, Team.sharded);
        s.potential("surge-tower", 42, 20, Team.sharded);
        s.linkValid(13, 10, 19, 10);
        s.linkValid(13, 10, 27, 24);
        s.linkValid(22, 14, 27, 24);
        s.linkValid(33, 14, 34, 18);
        s.linkValid(33, 14, 40, 30);
        s.linkValid(44, 8, 22, 14);
        s.remove(22, 14);
        s.step(10, 3, 1f);
        s.place("power-node-large", 22, 14);
        s.step(10, 3, 1f);
        s.team(33, 14, Team.crux);
        s.step(10, 3, 1f);
        s.remove(10, 10);
        s.step(10, 3, 1f);
        out.add(s.end());

        // Links by config: made, unmade, replaced, refused, cut by a removal, and carried away with a node.
        s = new Scenario("node config", 50, 30);
        s.put("test-generator", 5, 5);
        s.put("power-node", 6, 5);
        s.put("power-node", 11, 5);
        s.put("power-node", 16, 5);
        s.put("power-node", 11, 10);
        s.put("test-consumer", 17, 5);
        s.put("battery", 11, 11);
        s.put("surge-tower", 25, 15);
        s.put("surge-tower", 40, 20);
        s.put("surge-tower", 30, 5);
        s.set(5, 5, "productionEfficiency", 1f);
        s.status(11, 11, 0.5f);
        s.step(3, 1, 1f);
        s.link(6, 5, 11, 5);
        s.link(16, 5, 11, 5);
        s.step(3, 1, 1f);
        s.link(11, 5, 11, 10);
        s.link(6, 5, 11, 10);
        s.link(6, 5, 17, 5);
        s.link(6, 5, 1, 1);
        s.step(5, 2, 1f);
        s.link(25, 15, 40, 20);
        s.link(25, 15, 30, 5);
        s.link(25, 15, 16, 5);
        s.link(40, 20, 30, 5);
        s.step(5, 2, 1f);
        s.link(6, 5, 11, 5);
        s.step(5, 2, 1f);
        s.link(6, 5, 11, 10);
        s.step(5, 2, 1f);
        s.links(11, 5, 0, 5, -5, 0);
        s.step(5, 2, 1f);
        s.links(11, 5);
        s.step(3, 1, 1f);
        s.links(11, 5, 0, 5, 5, 0, -5, 0, 20, 20);
        s.step(3, 1, 1f);
        s.ask();
        s.tap(6, 5, 17, 5);
        s.tap(6, 5, 6, 5);
        s.step(3, 1, 1f);
        s.tap(6, 5, 6, 5);
        s.step(3, 1, 1f);
        s.tap(6, 5, 30, 5);
        s.move(11, 5, 12, 7);
        s.step(3, 1, 1f);
        s.tap(12, 7, 12, 7);
        s.step(3, 1, 1f);
        s.move(11, 11, 6, 6);
        s.step(3, 1, 1f);
        s.remove(12, 7);
        s.step(5, 2, 1f);
        out.add(s.end());

        // Beam links: found down the four directions, through nothing insulated, remade as tiles change.
        s = new Scenario("beam nodes", 60, 40);
        s.put("beam-node", 10, 10);
        s.put("test-generator", 15, 10);
        s.put("test-consumer", 10, 16);
        s.put("beam-node", 20, 10);
        s.put("beam-tower", 20, 25);
        s.put("test-picky", 4, 10);
        s.put("power-node", 10, 4);
        s.set(15, 10, "productionEfficiency", 1f);
        s.step(20, 3, 1f);
        s.put("beam-tower", 40, 26);
        s.put("beam-node", 40, 11);
        s.step(20, 4, 1f);
        s.put("test-insulator", 20, 15);
        s.step(20, 4, 1f);
        s.potential("beam-node", 10, 20, Team.sharded);
        s.potential("test-generator", 26, 25, Team.sharded);
        s.potential("battery-large", 30, 10, Team.sharded);
        s.potential("beam-tower", 40, 18, Team.sharded);
        s.remove(20, 15);
        s.put("battery", 12, 10, 0, Team.crux);
        s.put("battery", 13, 10);
        s.step(20, 4, 1f);
        s.remove(15, 10);
        s.step(20, 4, 1f);
        s.team(20, 10, Team.crux);
        s.step(20, 4, 1f);
        s.move(10, 10, 30, 25);
        s.step(20, 4, 1f);
        s.remove(20, 25);
        s.step(20, 4, 1f);
        s.ask();
        out.add(s.end());

        // The longest link, only to its own kind.
        s = new Scenario("beam link", 90, 20);
        s.put("beam-link", 5, 5);
        s.put("beam-link", 80, 12);
        s.put("beam-link", 40, 5);
        s.put("power-node", 9, 5);
        s.put("test-generator", 7, 5);
        s.put("test-consumer", 82, 12);
        s.set(7, 5, "productionEfficiency", 0.2f);
        s.linkValid(5, 5, 80, 12);
        s.linkValid(5, 5, 9, 5);
        s.link(5, 5, 80, 12);
        s.linkValid(40, 5, 80, 12);
        s.link(40, 5, 80, 12);
        s.step(30, 4, 1f);
        s.link(80, 12, 5, 5);
        s.step(30, 4, 1.8f);
        s.update(5, 5, 6, 1.4f);
        s.update(9, 5, 2, 1f);
        s.update(80, 12, 40, 1f);
        s.step(3, 1, 1f);
        s.link(5, 5, 80, 12);
        s.update(5, 5, 3, 1f);
        s.step(1, 1, 1f);
        out.add(s.end());

        // Diodes: from the fuller side by share, one way, never past what the front holds.
        s = new Scenario("diodes", 30, 16).balance();
        s.put("battery", 4, 4);
        s.put("diode", 5, 4, 0, Team.sharded);
        s.put("battery", 6, 4);
        s.put("battery-large", 12, 4);
        s.put("diode", 14, 4, 2, Team.sharded);
        s.put("battery", 15, 4);
        s.put("battery", 4, 10);
        s.put("diode", 4, 11, 1, Team.sharded);
        s.put("battery", 4, 12, 0, Team.crux);
        s.put("test-generator", 10, 10);
        s.put("diode", 11, 10, 0, Team.sharded);
        s.put("test-consumer", 12, 10);
        s.put("diode", 20, 10, 3, Team.sharded);
        s.put("battery", 20, 11);
        s.put("test-insulator", 20, 9);
        s.status(4, 4, 0.9f);
        s.status(6, 4, 0.2f);
        s.status(15, 4, 0.6f);
        s.status(4, 10, 1f);
        s.status(20, 11, 1f);
        s.step(40, 4, 1f);
        s.status(6, 4, 0.95f);
        s.step(10, 2, 1f);
        s.set(10, 10, "productionEfficiency", 1f);
        s.put("battery", 13, 10);
        s.put("battery", 9, 10);
        s.step(40, 8, 1.5f);
        s.enabled(5, 4, false);
        s.status(4, 4, 1f);
        s.status(6, 4, 0f);
        s.step(5, 1, 1f);
        s.enabled(6, 4, false);
        s.enabled(5, 4, true);
        s.step(5, 1, 1f);
        // a large battery holds more at a smaller fraction, so nothing flows; then it does
        s.put("battery-large", 24, 4);
        s.put("diode", 26, 4, 0, Team.sharded);
        s.put("battery", 27, 4);
        s.status(24, 4, 0.1f);
        s.status(27, 4, 0.5f);
        s.step(5, 2, 1f);
        s.status(24, 4, 0.9f);
        s.step(8, 1, 1f);
        out.add(s.end());

        // Batteries that remember what they were built over.
        s = new Scenario("batteries", 20, 12);
        s.put("battery", 3, 3);
        s.put("battery", 5, 3);
        s.put("test-buffer", 7, 3);
        s.put("test-consumer", 9, 3);
        s.put("battery-large", 12, 6);
        s.put("battery", 16, 6);
        s.status(3, 3, 0.8f);
        s.status(5, 3, 0.35f);
        s.status(7, 3, 1f);
        s.status(9, 3, 1f);
        s.overwrote(12, 6, 3, 3, 5, 3, 7, 3, 9, 3);
        s.ask();
        s.step(2, 1, 1f);
        s.overwrote(16, 6, 12, 6);
        s.ask();
        s.move(3, 3, 3, 8);
        s.move(9, 3, 9, 8);
        s.step(2, 1, 1f);
        // Block.init turns off the buffer of a consumer that gives no power: this one asks for nothing, so it is covered
        s.put("test-generator", 14, 2);
        s.put("test-buffer", 15, 2);
        s.put("test-consumer", 16, 2);
        s.set(14, 2, "productionEfficiency", 0.4f);
        s.step(3, 1, 1f);
        s.status(15, 2, 0.1f);
        s.step(12, 3, 1f);
        s.set(14, 2, "productionEfficiency", 1f);
        s.step(40, 8, 1.5f);
        // an empty battery takes all there is, and a consumer that asks for nothing still counts as powered
        s.put("test-generator", 2, 6);
        s.put("battery", 3, 6);
        s.put("test-dynamic", 2, 7);
        s.set(2, 6, "productionEfficiency", 0.1f);
        s.step(2, 1, 1f);
        s.status(3, 6, 0f);
        s.step(2, 1, 1f);
        out.add(s.end());

        // Light alone: the rules' multiplier, the ambient light and the map's attribute.
        s = new Scenario("solar", 16, 10);
        s.put("solar-panel", 3, 3);
        s.put("solar-panel-large", 6, 3);
        s.put("battery", 4, 3);
        s.step(3, 1, 1f);
        s.rule("solarMultiplier", 1.7f);
        s.step(3, 1, 1f);
        s.envAttr("light", -0.4f);
        s.step(3, 1, 1f);
        s.rule("lighting", true);
        s.ambient(0.35f);
        s.step(3, 1, 0.8f);
        s.envAttr("light", -2f);
        s.step(3, 1, 1f);
        s.envAttr("light", 0.25f);
        s.enabled(3, 3, false);
        s.step(3, 1, 1f);
        out.add(s.end());

        // The ground's heat and steam, and the water a condenser hands on.
        s = new Scenario("thermal", 40, 20);
        s.floor("hotrock", 4, 4, 5, 4);
        s.floor("magmarock", 4, 5, 4, 5);
        s.floor("magmarock", 8, 4, 12, 8);
        s.floor("rhyolite-vent", 20, 5, 22, 7);
        s.floor("rhyolite-vent", 30, 5, 31, 7);
        s.canPlaceOn("thermal-generator", 4, 4);
        s.canPlaceOn("thermal-generator", 14, 12);
        s.canPlaceOn("turbine-condenser", 21, 6);
        s.canPlaceOn("turbine-condenser", 31, 6);
        s.put("thermal-generator", 4, 4);
        s.put("thermal-generator", 8, 4);
        s.put("thermal-generator", 14, 12);
        s.put("turbine-condenser", 21, 6);
        s.put("turbine-condenser", 31, 6);
        s.put("test-drinker", 23, 6);
        s.put("test-drinker", 23, 5);
        s.put("test-drinker", 19, 7);
        s.put("battery", 6, 4);
        s.step(150, 11, 1f);
        s.envAttr("heat", 0.33f);
        s.step(100, 13, 1.4f);
        s.enabled(8, 4, false);
        s.step(20, 7, 1f);
        s.enabled(8, 4, true);
        s.move(8, 4, 30, 14);
        s.step(20, 7, 1f);
        s.move(4, 4, 9, 6);
        s.step(20, 7, 1f);
        s.enabled(23, 6, false);
        s.enabled(23, 5, false);
        s.enabled(19, 7, false);
        s.step(200, 25, 3f);
        // barely past the efficiency that starts its effects, which draws
        s.floor("stone", 0, 0, 39, 19);
        s.envAttr("heat", 0.1004f);
        s.step(12, 3, 1f);
        out.add(s.end());

        // Burning: which item, how well, how long, and with its water.
        s = new Scenario("burners", 40, 20);
        s.put("combustion-generator", 3, 3);
        s.put("combustion-generator", 5, 3);
        s.put("combustion-generator", 7, 3);
        s.put("steam-generator", 10, 3);
        s.put("steam-generator", 14, 3);
        s.put("differential-generator", 20, 4);
        s.put("rtg-generator", 26, 4);
        s.put("rtg-generator", 30, 4);
        s.put("battery", 32, 10);
        s.step(5, 2, 1f);
        s.items(3, 3, Items.coal, 2);
        s.items(5, 3, Items.sporePod, 3);
        s.items(7, 3, Items.copper, 3);
        s.items(10, 3, Items.coal, 5);
        s.items(14, 3, Items.pyratite, 2);
        s.liquid(14, 3, Liquids.water, 9f);
        s.items(20, 4, Items.pyratite, 1);
        s.liquid(20, 4, Liquids.cryofluid, 6f);
        s.items(26, 4, Items.thorium, 1);
        s.items(30, 4, Items.phaseFabric, 1);
        s.step(150, 9, 1f);
        s.liquid(10, 3, Liquids.water, 3f);
        s.items(3, 3, Items.sporePod, 1);
        s.boost(5, 3, 2f, 50f);
        s.step(200, 17, 1f);
        s.ask();
        s.liquid(20, 4, Liquids.cryofluid, 0.4f);
        s.items(20, 4, Items.pyratite, 3);
        s.enabled(26, 4, false);
        s.step(100, 14, 1.6f);
        s.enabled(26, 4, true);
        s.step(700, 60, 1.6f);
        out.add(s.end());

        // The fluid burners: two liquids, one of them scarce, and water out of one.
        s = new Scenario("chambers", 40, 20);
        s.put("chemical-combustion-chamber", 5, 5);
        s.put("chemical-combustion-chamber", 11, 5);
        s.put("pyrolysis-generator", 20, 5);
        s.put("pyrolysis-generator", 28, 5);
        s.put("test-drinker", 22, 5);
        s.liquid(5, 5, Liquids.ozone, 4f);
        s.liquid(5, 5, Liquids.arkycite, 60f);
        s.liquid(11, 5, Liquids.ozone, 0.01f);
        s.liquid(11, 5, Liquids.arkycite, 60f);
        s.liquid(20, 5, Liquids.slag, 40f);
        s.liquid(20, 5, Liquids.arkycite, 90f);
        s.liquid(28, 5, Liquids.slag, 20f);
        s.liquid(28, 5, Liquids.arkycite, 100f);
        s.liquid(28, 5, Liquids.water, 145f);
        s.step(200, 13, 1f);
        s.liquid(11, 5, Liquids.ozone, 0.5f);
        s.step(80, 9, 0.7f);
        out.add(s.end());

        // Thorium: cooled, running warm, smoking, disabled and run dry, short of melting down.
        s = new Scenario("thorium reactor", 40, 20);
        s.put("thorium-reactor", 5, 5);
        s.put("thorium-reactor", 11, 5);
        s.put("thorium-reactor", 17, 5);
        s.put("battery", 7, 5);
        s.items(5, 5, Items.thorium, 30);
        s.liquid(5, 5, Liquids.cryofluid, 29f);
        s.items(11, 5, Items.thorium, 7);
        s.step(150, 10, 1f);
        s.set(11, 5, "heat", 0.5f);
        s.step(100, 7, 1f);
        s.ask();
        s.enabled(11, 5, false);
        s.boost(5, 5, 1.5f, 300f);
        s.liquid(5, 5, Liquids.cryofluid, 20f);
        s.step(150, 15, 1f);
        s.enabled(11, 5, true);
        s.liquid(11, 5, Liquids.water, 4f);
        s.step(300, 30, 1f);
        // at the edges of what makes it explode, and hot with no fuel
        s.put("thorium-reactor", 24, 5);
        s.put("thorium-reactor", 30, 5);
        s.items(24, 5, Items.thorium, 5);
        s.set(24, 5, "productionEfficiency", 1f);
        s.set(30, 5, "productionEfficiency", 1f);
        s.set(30, 5, "heat", 0.5f);
        s.set(17, 5, "heat", 0.9f);
        s.ask();
        s.step(20, 3, 2.5f);
        // heat handed on at a rate that ticks shorter than one slow
        s.set(24, 5, "heat", 0.6f);
        s.step(6, 1, 0.3f);
        out.add(s.end());

        // Impact: warm up on borrowed power, past break-even, then starve.
        s = new Scenario("impact reactor", 30, 20);
        s.put("impact-reactor", 6, 6);
        s.put("battery-large", 10, 6);
        s.put("test-generator", 6, 9);
        s.status(10, 6, 1f);
        s.items(6, 6, Items.blastCompound, 8);
        s.liquid(6, 6, Liquids.cryofluid, 80f);
        s.step(200, 14, 1f);
        s.liquid(6, 6, Liquids.cryofluid, 70f);
        s.step(120, 11, 2f);
        s.set(6, 6, "warmup", 0.9985f);
        s.liquid(6, 6, Liquids.cryofluid, 60f);
        s.step(20, 3, 1f);
        s.ask();
        s.boost(6, 6, 1.5f, 40f);
        s.step(200, 14, 1f);
        s.step(300, 40, 1f);
        // past the power it takes, which fires an event, with its items burning faster; then fully warm
        s.items(6, 6, Items.blastCompound, 10);
        s.liquid(6, 6, Liquids.cryofluid, 60f);
        s.status(10, 6, 1f);
        s.set(6, 6, "warmup", 0.7f);
        s.step(150, 10, 1f);
        s.ask();
        s.boost(6, 6, 2f, 400f);
        s.liquid(6, 6, Liquids.cryofluid, 60f);
        s.step(60, 6, 1f);
        s.liquid(6, 6, Liquids.cryofluid, 70f);
        s.set(6, 6, "warmup", 0.9992f);
        s.status(10, 6, 1f);
        s.step(12, 1, 1f);
        s.ask();
        out.add(s.end());

        // Flux: heat in from the sides, coolant met, short and gone, but never to the end.
        s = new Scenario("flux reactor", 40, 30);
        s.put("flux-reactor", 10, 10);
        s.put("test-heater", 13, 10);
        s.put("test-heater", 10, 13);
        s.put("test-heater", 9, 13);
        s.put("test-heater", 7, 8);
        s.put("test-heater", 10, 7, 0, Team.crux);
        s.put("battery-large", 10, 15);
        s.items(13, 10, Items.copper, 10);
        s.items(10, 13, Items.copper, 7);
        s.items(9, 13, Items.copper, 3);
        s.items(10, 7, Items.copper, 30);
        s.liquid(10, 10, Liquids.cyanogen, 30f);
        s.step(60, 5, 1f);
        s.items(7, 8, Items.copper, 60);
        s.step(60, 5, 1f);
        s.ask();
        s.step(180, 12, 1f);
        s.liquid(10, 10, Liquids.cyanogen, 0.05f);
        s.step(20, 2, 1f);
        s.liquid(10, 10, Liquids.cyanogen, 20f);
        s.step(100, 9, 1.3f);
        s.enabled(10, 10, false);
        s.step(20, 6, 1f);
        out.add(s.end());

        // Neoplasia: heat out toward its full rate, neoplasm building up, into a flux reactor beside it.
        s = new Scenario("neoplasia reactor", 40, 30);
        s.put("neoplasia-reactor", 10, 10);
        s.put("flux-reactor", 15, 10);
        s.liquid(15, 10, Liquids.cyanogen, 30f);
        s.items(10, 10, Items.phaseFabric, 3);
        s.liquid(10, 10, Liquids.arkycite, 80f);
        s.liquid(10, 10, Liquids.water, 80f);
        s.step(50, 4, 1f);
        s.liquid(10, 10, Liquids.arkycite, 70f);
        s.step(60, 7, 1f);
        s.ask();
        s.enabled(10, 10, false);
        s.step(50, 7, 1f);
        s.enabled(10, 10, true);
        s.liquid(10, 10, Liquids.arkycite, 30f);
        s.step(40, 7, 1.5f);
        out.add(s.end());

        // Node reach: each node's range against its own size and against larger blocks, near and at the edge.
        s = new Scenario("node reach", 100, 90);
        s.reach("power-node", 50, 45);
        s.reach("power-node-large", 50, 45);
        s.reach("surge-tower", 50, 45);
        s.put("battery-large", 20, 20);
        s.put("test-picky", 32, 20);
        s.put("test-consumer", 26, 27);
        s.put("power-node-large", 40, 40);
        s.put("power-node", 60, 40);
        s.put("beam-link", 90, 80);
        s.potentials("power-node-large", 4, 19, 6, 21);
        s.potentials("power-node-large", 34, 18, 37, 20);
        s.potentials("power-node", 11, 18, 14, 20);
        s.potentials("power-node", 25, 20, 27, 20);
        s.potentials("test-picky", 22, 39, 24, 41);
        s.potentials("battery-large", 56, 45, 58, 48);
        s.potentials("test-consumer", 51, 40, 54, 41);
        s.potentials("test-picky", 65, 38, 68, 40);
        s.ask();
        // over and under a consumer, where an even-sized node touches it on one side only, and at the edge of its range
        s.potentials("power-node-large", 25, 24, 27, 29);
        s.potentials("power-node-large", 26, 10, 26, 13);
        s.potentials("power-node-large", 26, 40, 26, 43);
        s.potentials("test-picky", 59, 37, 61, 42);
        out.add(s.end());

        // Full nodes, and the graphs a new link would double.
        s = new Scenario("node limits", 40, 30);
        for(int i = 0; i < 13; i++) s.put("test-consumer", 10 + i % 4 * 2 + i / 4 % 2, 10 + i / 4 * 2);
        s.place("power-node", 13, 13);
        s.potential("power-node", 13, 13, Team.sharded);
        s.potential("test-consumer", 9, 13, Team.sharded);
        s.potential("power-node", 8, 13, Team.sharded);
        s.place("test-consumer", 9, 14);
        s.place("power-node", 8, 12);
        s.potential("power-node", 7, 15, Team.sharded);
        s.step(2, 1, 1f);
        // beside a consumer that has a link, a consumer still takes its own; a battery doesn't
        s.put("test-consumer", 28, 10);
        s.place("power-node", 28, 14);
        s.potential("test-consumer", 29, 10, Team.sharded);
        s.potential("battery", 29, 10, Team.sharded);
        s.potential("test-consumer", 28, 10, Team.sharded);
        s.potential("power-node", 28, 14, Team.sharded);
        s.place("test-consumer", 29, 10);
        // a tapped link, then a double tap to clear and one to link again
        s.put("battery", 32, 14);
        s.put("test-picky", 30, 18);
        s.tap(28, 14, 32, 14);
        s.step(2, 1, 1f);
        s.tap(28, 14, 28, 14);
        s.step(2, 1, 1f);
        s.tap(28, 14, 28, 14);
        s.step(2, 1, 1f);
        s.tap(13, 13, 13, 13);
        s.tap(13, 13, 13, 13);
        s.step(2, 1, 1f);
        // the graph a tile's building is linked into, and the ones beside an empty tile
        s.put("battery", 33, 24);
        s.put("test-conductor", 34, 24);
        s.put("battery", 35, 24);
        s.potential("power-node", 32, 24, Team.sharded);
        s.potential("power-node", 31, 24, Team.sharded);
        s.move(28, 14, 27, 20);
        s.step(2, 1, 1f);
        // more in reach than a node can link
        for(int i = 0; i < 16; i++) s.put("test-consumer", 13 + i % 4 * 2, 21 + i / 4 * 2);
        s.potential("power-node", 14, 24, Team.sharded);
        s.place("power-node", 16, 24);
        s.step(2, 1, 1f);
        s.tap(16, 24, 16, 24);
        s.tap(16, 24, 16, 24);
        s.step(2, 1, 1f);
        // beside a building with no power
        s.put("test-insulator", 5, 20);
        s.put("test-consumer", 5, 23);
        s.potential("power-node", 6, 20, Team.sharded);
        s.potential("test-consumer", 6, 20, Team.sharded);
        out.add(s.end());

        // Beam reach: blocks of every size at the edge of a beam node's and a tower's range, and what stops a beam.
        s = new Scenario("beam reach", 70, 60);
        s.put("beam-node", 30, 30);
        s.potentials("test-consumer", 18, 30, 21, 30);
        s.potentials("test-picky", 17, 28, 20, 32);
        s.potentials("battery-large", 38, 28, 43, 32);
        s.potentials("test-picky", 29, 18, 31, 21);
        s.potentials("battery-large", 29, 38, 31, 43);
        s.put("beam-tower", 50, 30);
        s.potentials("test-consumer", 48, 5, 52, 8);
        s.potentials("battery-large", 47, 52, 53, 56);
        s.potentials("test-picky", 48, 53, 52, 56);
        // the farthest it reaches, and one more
        s.put("test-generator", 50, 6);
        s.put("test-generator", 30, 20);
        s.put("test-generator", 19, 30);
        s.step(3, 1, 1f);
        s.remove(50, 6);
        s.put("test-generator", 50, 7);
        s.put("test-generator", 40, 31);
        s.step(3, 1, 1f);
        s.remove(50, 7);
        s.put("test-generator", 50, 4);
        s.put("battery", 30, 34, 0, Team.crux);
        s.put("diode", 25, 30, 0, Team.sharded);
        s.step(3, 1, 1f);
        s.potentials("test-consumer", 30, 36, 30, 38);
        s.potentials("test-consumer", 21, 30, 23, 30);
        // short of power with nothing stored
        s.put("beam-node", 5, 50);
        s.put("test-consumer", 5, 53);
        s.step(6, 2, 1f);
        s.ask();
        // blocks three and more tiles wide, all around a node
        s.put("beam-node", 60, 48);
        s.potentials("battery-large", 55, 43, 65, 53);
        s.potentials("impact-reactor", 55, 43, 65, 53);
        out.add(s.end());

        // Lights: their color from a config and from logic, and their brightness catching up with their time scale.
        s = new Scenario("lights", 20, 10);
        s.put("illuminator", 3, 3);
        s.put("illuminator", 5, 3);
        s.put("test-generator", 4, 3);
        s.set(4, 3, "productionEfficiency", 0.01f);
        s.configInt(3, 3, 0x12345678);
        s.color(5, 3, Color.valueOf("a0b1c2d3").toDoubleBits());
        s.step(5, 1, 1f);
        s.configInt(3, 3, -2);
        s.boost(3, 3, 2.5f, 10f);
        s.step(40, 5, 1f);
        s.tap(3, 3, 3, 3);
        s.tap(3, 3, 5, 3);
        out.add(s.end());

        // Every explosion on its own, too weak to destroy anything: damage by distance and through what is in the way,
        // fires as they spread, puddles and broken boulders.
        for(String name : new String[]{"thorium-reactor", "flux-reactor", "neoplasia-reactor", "impact-reactor"}){
            s = new Scenario("explosion, " + name, 60, 60);
            s.blockField(name, "explosionDamage", 41);
            s.floor("deep-water", 0, 0, 59, 22);
            s.floor("sand-floor", 0, 40, 59, 59);
            s.props("boulder", 1, 1, 58, 58, 3);
            s.put(name, 30, 30);
            s.put("battery-large", 36, 30);
            s.put("battery-large", 24, 31);
            s.put("battery", 30, 36);
            s.put("battery", 30, 39);
            s.put("thorium-reactor", 38, 38, 0, Team.crux);
            s.put("battery", 34, 34);
            s.explode(30, 30);
            s.left();
            s.step(1, 1, 1f);
            s.left();
            s.step(70, 10, 0.7f);
            s.left();
            s.explode(30, 30);
            s.step(2, 1, 1f);
            s.left();
            out.add(s.end());
        }

        // At its least and at fields no upstream block has: fire at an even chance, over all of it at once.
        s = new Scenario("explosion, odd", 50, 50);
        s.blockField("solar-panel", "explosionIgnitionChance", 0.3f);
        s.blockField("solar-panel", "explosionSpeed", 0.07f);
        s.blockField("solar-panel", "explosionRadius", 7);
        s.blockField("solar-panel-large", "explosionIgnitionChance", 0.5f);
        s.rule("fire", false);
        s.props("boulder", 5, 5, 45, 45, 2);
        s.put("solar-panel", 20, 20);
        s.put("solar-panel-large", 32, 32);
        s.explode(32, 32);
        s.step(40, 40, 1f);
        s.rule("fire", true);
        s.explode(20, 20);
        for(int i = 0; i < 6; i++){
            s.step(20, 20, 1f);
            s.left();
        }
        // off the edge of the world
        s.put("solar-panel", 1, 48);
        s.explode(1, 48);
        s.step(120, 120, 1f);
        s.left();
        out.add(s.end());

        // The same chance of fire everywhere, and boulders left alone; then neither, which does nothing at all.
        s = new Scenario("explosion, even", 50, 50);
        s.blockField("solar-panel-large", "explosionIgnitionChance", 0.4f);
        s.blockField("solar-panel-large", "explosionScaleIgnitionChance", 0);
        s.blockField("solar-panel-large", "explosionBreaksProps", 0);
        s.blockField("solar-panel", "explosionBreaksProps", 0);
        s.props("boulder", 5, 5, 45, 45, 2);
        s.put("solar-panel-large", 24, 24);
        s.put("solar-panel", 34, 34);
        s.explode(34, 34);
        s.left();
        s.explode(24, 24);
        s.step(40, 40, 1f);
        s.left();
        out.add(s.end());

        // A thorium reactor with no coolant melts down, between walls of batteries, boulders and another reactor.
        s = new Scenario("meltdown", 70, 60);
        s.floor("sand-floor", 0, 0, 69, 20);
        s.props("boulder", 2, 2, 66, 56, 3);
        s.put("thorium-reactor", 30, 30);
        s.put("thorium-reactor", 44, 30);
        s.put("battery", 33, 30);
        s.put("battery-large", 25, 30);
        s.put("battery-large", 30, 36, 0, Team.crux);
        s.put("test-generator", 30, 27);
        s.put("combustion-generator", 12, 30);
        s.items(30, 30, Items.thorium, 30);
        s.items(44, 30, Items.thorium, 11);
        s.step(220, 40, 1f);
        s.left();
        s.step(120, 10, 1f);
        s.left();
        s.ask();
        out.add(s.end());

        // The rules an explosion reads: no reactor explosions, no fire, no damage from explosions.
        for(int i = 0; i < 3; i++){
            s = new Scenario("meltdown, rule " + i, 50, 50);
            s.rule(new String[]{"reactorExplosions", "fire", "damageExplosions"}[i], false);
            s.props("boulder", 5, 5, 45, 45, 4);
            s.put("thorium-reactor", 25, 25);
            s.put("battery-large", 25, 29);
            s.put("neoplasia-reactor", 34, 25);
            s.items(25, 25, Items.thorium, 30);
            s.items(34, 25, Items.phaseFabric, 8);
            s.liquid(34, 25, Liquids.arkycite, 60f);
            s.step(300, 60, 1.3f);
            s.left();
            out.add(s.end());
        }

        // The fields only a mod's generator sets together: an even chance of fire, no broken boulders, puddles of oil.
        s = new Scenario("odd explosion", 50, 50);
        s.blockField("thorium-reactor", "explosionIgnitionChance", 0.3f);
        s.blockField("thorium-reactor", "explosionDamage", 0f);
        s.blockField("thorium-reactor", "explosionSpeed", 0.07f);
        s.blockField("thorium-reactor", "explosionRadius", 7);
        s.props("boulder", 5, 5, 45, 45, 2);
        s.put("thorium-reactor", 25, 25);
        s.put("battery", 29, 25);
        s.items(25, 25, Items.thorium, 30);
        s.step(260, 13, 1f);
        s.left();
        s.step(100, 20, 1f);
        s.left();
        out.add(s.end());

        // A flux reactor with heat and no cyanogen goes unstable, over slag's own reactions with what is on the ground.
        s = new Scenario("flux instability", 60, 60);
        s.floor("deep-water", 0, 0, 24, 59);
        s.props("boulder", 26, 5, 55, 55, 3);
        s.put("flux-reactor", 30, 30);
        s.put("battery-large", 36, 30);
        s.put("test-heater", 30, 33);
        s.liquid(30, 30, Liquids.cyanogen, 30f);
        s.items(30, 33, Items.copper, 60);
        s.step(700, 50, 1f);
        s.left();
        s.step(60, 10, 1f);
        s.left();
        s.ask();
        out.add(s.end());

        // Broken before it is warm enough, a reactor doesn't go off; warm, it does. A flux reactor goes by its heat.
        s = new Scenario("broken", 90, 80);
        s.put("neoplasia-reactor", 15, 20);
        s.put("neoplasia-reactor", 55, 20);
        s.put("flux-reactor", 15, 60);
        s.put("flux-reactor", 55, 60);
        s.set(15, 20, "warmup", 0.49f);
        s.set(55, 20, "warmup", 0.5f);
        s.set(55, 60, "heat", 1f);
        s.kill(15, 20);
        s.kill(15, 60);
        s.left();
        s.kill(55, 20);
        s.kill(55, 60);
        s.step(3, 1, 1f);
        s.left();
        out.add(s.end());

        // A neoplasia reactor with nowhere to put its neoplasm fills up and bursts.
        s = new Scenario("neoplasia", 50, 50);
        s.props("boulder", 5, 5, 45, 45, 3);
        s.put("neoplasia-reactor", 25, 25);
        s.put("battery", 28, 25);
        s.items(25, 25, Items.phaseFabric, 10);
        s.liquid(25, 25, Liquids.arkycite, 80f);
        s.liquid(25, 25, Liquids.water, 80f);
        s.liquid(25, 25, Liquids.neoplasm, 70f);
        s.step(80, 10, 1f);
        s.left();
        s.step(40, 10, 1f);
        s.left();
        s.ask();
        out.add(s.end());

        return out.toString();
    }

    // Drawing, in powerdraws.json, which tests/powerdraws.luau replays: worlds as in powerworld.json, with more ops, on
    // upstream's own sprites (the view lane's data/upstream/sprites.json). Core.batch writes down every call that reaches
    // it, as VectorsView.java's does (tests/drawn.luau says how to read it). What a call drew is [sprites, the color, the
    // layer and the blending it leaves, the sprites of the lights it added].
    //
    //   look: the lasers' opacity, how far the camera is zoomed out (Lod's alphas), the clock and its delta.
    //   flame: a drawer with a light of its own for a block. paused: whether the game is.
    //   seen: whether a building was seen.
    //   draw: a method of every power building, by position, while their ids count from 1. shape: the same of one, without a tile, as a payload.
    //   place: drawPlace, with the texts it shows, [text, x, y, valid]. links: drawPotentialLinks.
    //   path: what changePlacementPath leaves of a line of points.
    //   plans: drawPlanRegion, then drawPlanConfigTop, of each of a list of plans, [block, x, y, rotation, config].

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

        /** What was drawn since the last call. */
        String commands(){
            String text = "[" + out.toString(", ") + "]";
            out.clear();
            return text;
        }

        /** What was drawn since the last call, then the color, the layer and the blending that are set. */
        String take(){
            String text = commands() + ", " + bits(colorPacked) + ", " + f(Draw.z()) + ", " + blend();
            return text;
        }
    }

    /** Notes the text that a place shows, where a font would draw it. */
    static final class TextThermal extends ThermalGenerator{
        final Seq<String> texts = new Seq<>();

        TextThermal(){
            super(null);
        }

        @Override
        public float drawPlaceText(String text, int x, int y, boolean valid){
            texts.add("[" + quote(text) + ", " + x + ", " + y + ", " + valid + "]");
            return 0f;
        }
    }

    static final class Draws extends Scenario{
        static Recorder batch;
        static LightRenderer lights;

        Draws(String name, int w, int h) throws Exception{
            super(name, w, h);
            rule("lighting", true);
        }

        static Object unsafe(Class<?> type) throws Exception{
            Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
            field.setAccessible(true);
            return ((sun.misc.Unsafe)field.get(null)).allocateInstance(type);
        }

        /** Whether a block is one of this lane's. */
        static boolean powers(Block block){
            for(Class<?> c = block.getClass(); c != null; c = c.getSuperclass()){
                if(c.getName().startsWith("mindustry.world.blocks.power.")) return true;
            }
            return false;
        }

        static void setup() throws Exception{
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
            Core.atlas.setErrorRegion("error");
            headless = false;
            try{
                for(Block b : content.blocks()){
                    if(!powers(b)) continue;
                    b.loadIcon();
                    b.load();
                }
            }finally{
                headless = true;
            }
            Core.batch = batch = new Recorder();
            // a sprite's pixel is a quarter of a unit, as the client sets it
            Draw.scl = 0.25f;
            Core.bundle.getProperties().put("bar.efficiency", "efficiency {0}");
            Vars.player = Player.create();
            Vars.player.team(Team.sharded);
            lights = (LightRenderer)unsafe(LightRenderer.class);
            findField(LightRenderer.class, "vertices").set(lights, new float[24]);
            findField(LightRenderer.class, "lights").set(lights, new Seq<Runnable>());
            findField(LightRenderer.class, "circles").set(lights, new Seq<>(Class.forName("mindustry.graphics.LightRenderer$CircleLight")));
        }

        /** The renderer is only there while something draws, so that the worlds run as a server's do. */
        static void start() throws Exception{
            Renderer r = (Renderer)unsafe(Renderer.class);
            findField(Renderer.class, "lights").set(r, lights);
            r.drawLight = true;
            r.fluidFrames = new TextureRegion[2][Liquid.animationFrames];
            for(int i = 0; i < 2; i++) Arrays.fill(r.fluidFrames[i], Core.atlas.find(i == 0 ? "white" : "circle"));
            renderer = r;
            Draw.reset();
            Draw.blend();
            Draw.z(Layer.block);
        }

        /** What was drawn since start(), and the lights it added, as LightRenderer.draw draws them between its buffer's begin and end. */
        @SuppressWarnings("unchecked")
        static String take() throws Exception{
            String drawn = batch.take();
            Seq<Runnable> added = (Seq<Runnable>)findField(LightRenderer.class, "lights").get(lights);
            Seq<?> circles = (Seq<?>)findField(LightRenderer.class, "circles").get(lights);
            Field index = findField(LightRenderer.class, "circleIndex");
            for(Runnable run : added) run.run();
            for(int i = 0; i < index.getInt(lights); i++){
                Object c = circles.get(i);
                Draw.color(findField(c.getClass(), "color").getFloat(c));
                float radius = findField(c.getClass(), "radius").getFloat(c);
                Draw.rect(Core.atlas.find("circle-shadow"), findField(c.getClass(), "x").getFloat(c), findField(c.getClass(), "y").getFloat(c), radius * 2, radius * 2);
            }
            added.clear();
            index.setInt(lights, 0);
            renderer = null;
            return drawn + ", " + batch.commands();
        }

        void look(float laser, float alpha1, float alpha2, float time, float delta){
            Renderer.laserOpacity = laser;
            Lod.alpha1 = alpha1;
            Lod.alpha2 = alpha2;
            Lod.l1 = alpha1 >= 1f / 255f;
            Lod.l2 = alpha2 >= 1f / 255f;
            Time.time = Time.globalTime = time;
            Time.delta = delta;
            op("look", "\"out\": [" + bits(laser) + ", " + bits(alpha1) + ", " + bits(alpha2) + ", " + bits(time) + ", " + bits(delta) + "]");
        }

        /** Gives a block a drawer that shines, which none of upstream's power blocks has. */
        void flame(String name) throws Exception{
            Block block = block(name);
            Field drawer = findField(block.getClass(), "drawer");
            Object before = drawer.get(block);
            restore.add(() -> {
                try{
                    drawer.set(block, before);
                }catch(IllegalAccessException e){
                    throw new RuntimeException(e);
                }
            });
            drawer.set(block, new DrawFlame());
            op("flame", "\"block\": " + quote(name));
        }

        void paused(boolean on){
            state.set(on ? GameState.State.paused : GameState.State.playing);
            op("paused", "\"value\": " + on);
        }

        void seen(int x, int y, boolean on){
            build(x, y).wasVisible = on;
            op("seen", at(x, y) + ", \"value\": " + on);
        }

        static void draw(Building b, String method){
            switch(method){
                case "draw" -> b.draw();
                case "drawCached" -> b.drawCached();
                case "drawLight" -> b.drawLight();
                case "drawSelect" -> b.drawSelect();
                case "drawConfigure" -> b.drawConfigure();
                default -> throw new IllegalArgumentException(method);
            }
        }

        /**
         * Numbers the buildings from 1 in the order they were made. A drawer takes its random numbers from a building's id,
         * which goes on counting from whatever ran before.
         */
        static void number(){
            Seq<Building> all = buildings();
            all.sort(b -> b.id);
            for(int i = 0; i < all.size; i++) all.get(i).id = i + 1;
        }

        void draw(String method) throws Exception{
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            Seq<Building> all = buildings();
            int[] ids = all.mapInt(b -> b.id).toArray();
            number();
            for(Building b : all){
                if(!powers(b.block)) continue;
                start();
                draw(b, method);
                out.add("[" + b.pos() + ", " + take() + "]");
            }
            for(int i = 0; i < ids.length; i++) all.get(i).id = ids[i];
            op("draw", "\"method\": " + quote(method) + ", \"out\": " + out);
        }

        void shape(int x, int y) throws Exception{
            Building b = build(x, y);
            Tile tile = b.tile;
            b.tile = emptyTile;
            start();
            b.draw();
            b.tile = tile;
            op("shape", at(x, y) + ", \"out\": [" + take() + "]");
        }

        void place(String name, int x, int y, int rotation, boolean valid) throws Exception{
            sort();
            Block block = block(name);
            TextThermal texted = null;
            if(block instanceof ThermalGenerator){
                texted = (TextThermal)unsafe(TextThermal.class);
                for(Class<?> c = ThermalGenerator.class; c != Object.class; c = c.getSuperclass()){
                    for(Field field : c.getDeclaredFields()){
                        if(Modifier.isStatic(field.getModifiers())) continue;
                        field.setAccessible(true);
                        field.set(texted, field.get(block));
                    }
                }
                findField(TextThermal.class, "texts").set(texted, new Seq<String>());
                block = texted;
            }
            start();
            block.drawPlace(x, y, rotation, valid);
            op("place", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"rot\": " + rotation + ", \"valid\": " + valid + ", \"texts\": ["
                + (texted == null ? "" : texted.texts.toString(", ")) + "], \"out\": [" + take() + "]");
        }

        void links(String name, int x, int y) throws Exception{
            sort();
            start();
            block(name).drawPotentialLinks(x, y);
            op("potentialLinks", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"out\": [" + take() + "]");
        }

        /** A line of points from one tile, each a step from the last. */
        void path(String name, int x, int y, int dx, int dy, int count, int rotation, boolean diagonal){
            Seq<Point2> points = new Seq<>();
            for(int i = 0; i < count; i++) points.add(new Point2(x + dx * i, y + dy * i));
            block(name).changePlacementPath(points, rotation, diagonal);
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(Point2 p : points) out.add("[" + p.x + ", " + p.y + "]");
            op("path", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"dx\": " + dx + ", \"dy\": " + dy + ", \"count\": " + count
                + ", \"rot\": " + rotation + ", \"diagonal\": " + diagonal + ", \"out\": " + out);
        }

        @SuppressWarnings("unchecked")
        void plans(BuildPlan... all) throws Exception{
            Seq<BuildPlan> list = Seq.with(all);
            InputHandler.QueryEachable each = new InputHandler.QueryEachable(null, list);
            StringJoiner written = new StringJoiner(", ", "[", "]"), out = new StringJoiner(",\n", "[\n", "\n]");
            for(BuildPlan plan : list){
                written.add("[" + (plan.block == null ? "null" : quote(plan.block.name)) + ", " + plan.x + ", " + plan.y + ", " + plan.rotation + ", " + value(plan.config) + "]");
                if(plan.block == null || !powers(plan.block)){
                    out.add("null");
                    continue;
                }
                start();
                plan.block.drawPlanRegion(plan, each);
                String region = take();
                start();
                plan.block.drawPlanConfigTop(plan, each);
                out.add("[[" + region + "], [" + take() + "]]");
            }
            op("plans", "\"plans\": " + written + ", \"out\": " + out);
        }

        static BuildPlan plan(String name, int x, int y, int rotation, Object config){
            return new BuildPlan(x, y, rotation, name == null ? null : block(name), config);
        }

        static Point2[] points(int... at){
            Point2[] out = new Point2[at.length / 2];
            for(int i = 0; i < out.length; i++) out[i] = new Point2(at[i * 2], at[i * 2 + 1]);
            return out;
        }

        static String write() throws Exception{
            float scl = Draw.scl;
            setup();
            try{
                StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
                worlds(out);
                return out.toString();
            }finally{
                Draw.scl = scl;
                Core.atlas = null;
                Core.batch = null;
                Vars.player = null;
                renderer = null;
                Renderer.laserOpacity = 0.5f;
                Lod.alpha1 = Lod.alpha2 = 1f;
                Lod.l1 = Lod.l2 = true;
            }
        }

        static void worlds(StringJoiner out) throws Exception{
            Draws s;

            // Lasers between nodes of every size and what they power, by how well it is powered, how opaque lasers are
            // and how far the camera is.
            s = new Draws("node lasers", 40, 30);
            s.put("power-node", 5, 5);
            s.put("power-node", 10, 5);
            s.put("power-node-large", 7, 10);
            s.put("surge-tower", 20, 10);
            s.put("surge-tower", 34, 20);
            s.put("battery-large", 12, 9);
            s.put("test-generator", 3, 8);
            s.put("test-consumer", 9, 8);
            s.put("power-node", 5, 20, 0, Team.crux);
            s.put("battery", 9, 21, 0, Team.crux);
            s.put("battery", 5, 0);
            s.link(5, 5, 10, 5);
            s.link(5, 5, 7, 10);
            s.link(5, 5, 3, 8);
            s.link(5, 5, 5, 0);
            s.link(7, 10, 12, 9);
            s.link(7, 10, 9, 8);
            s.link(20, 10, 34, 20);
            s.link(5, 20, 9, 21);
            s.look(0.5f, 1f, 1f, 3f, 1f);
            for(String method : new String[]{"draw", "drawCached", "drawSelect", "drawConfigure", "drawLight"}) s.draw(method);
            s.set(3, 8, "productionEfficiency", 0.08f);
            s.step(4, 4, 1f);
            s.look(1f, 0.4f, 0.7f, 41.5f, 0.6f);
            s.draw("draw");
            s.draw("drawConfigure");
            s.shape(5, 5);
            s.shape(20, 10);
            s.look(0.3f, 0f, 0f, 77f, 1f);
            s.draw("draw");
            s.blockField("power-node-large", "useLod", 0);
            s.blockField("power-node-large", "powerLayer", 71.5f);
            s.blockField("power-node", "laserScale", 0.7f);
            s.look(0.8f, 0.2f, 0.5f, 90f, 1f);
            s.draw("draw");
            s.blockField("power-node", "drawRange", 0);
            s.draw("drawSelect");
            s.draw("drawConfigure");
            s.look(0f, 1f, 1f, 5f, 1f);
            s.draw("draw");
            s.look(0.0000009f, 1f, 1f, 5f, 1f);
            s.draw("draw");
            s.look(0.6f, 1f, 1f, 5f, 1f);
            s.team(5, 20, Team.derelict);
            s.draw("draw");
            s.draw("drawCached");
            // what a node is linked to goes, or moves out of its reach
            s.remove(10, 5);
            s.blockField("surge-tower", "laserRange", 3);
            s.blockField("surge-tower", "drawRange", 0);
            s.draw("draw");
            s.draw("drawConfigure");
            // nodes with more links than they may have still show them
            for(String name : new String[]{"power-node", "power-node-large"}) s.blockField(name, "maxNodes", 1);
            for(int range = 0; range < 2; range++){
                s.blockField("power-node", "drawRange", range);
                s.blockField("power-node-large", "drawRange", range);
                s.draw("draw");
                s.draw("drawConfigure");
            }
            out.add(s.end());

            // What a node or a consumer would link to where it is held.
            s = new Draws("node places", 40, 30);
            s.put("power-node", 5, 5);
            s.put("power-node-large", 15, 5);
            s.put("battery", 8, 9);
            s.put("battery-large", 12, 12);
            s.put("solar-panel-large", 5, 14);
            s.put("test-generator", 17, 14);
            s.put("plastanium-wall", 10, 8);
            s.put("battery", 3, 9, 0, Team.crux);
            s.put("beam-node", 25, 10);
            s.put("beam-tower", 25, 20);
            s.put("beam-node", 34, 10);
            s.look(0.5f, 1f, 1f, 3f, 1f);
            for(String name : new String[]{"power-node", "power-node-large", "surge-tower", "beam-link"}){
                s.place(name, 9, 6, 0, true);
                s.place(name, 12, 9, 1, false);
                s.place(name, 30, 25, 2, true);
                s.place(name, -1, 6, 0, false);
            }
            s.look(0.9f, 0.6f, 0.8f, 3f, 1f);
            s.place("power-node", 11, 7, 0, true);
            s.blockField("power-node-large", "autolink", 0);
            s.place("power-node-large", 9, 6, 0, true);
            for(String name : new String[]{"battery", "battery-large", "solar-panel", "illuminator", "test-consumer", "test-picky", "thorium-reactor", "beam-node", "diode", "copper-wall"}){
                s.links(name, 9, 6);
                s.links(name, 28, 10);
                s.links(name, 25, 15);
                s.links(name, 26, 13);
                s.links(name, 40, 6);
            }
            // beside a beam node and a tower, from touching them to the end of their reach
            for(String name : new String[]{"battery", "battery-large", "test-picky"}){
                for(int i = 1; i <= 9; i++){
                    s.links(name, 25 + i, 20);
                    s.links(name, 25, 20 - i);
                    if(i < 8) s.links(name, 34 - i, 10);
                }
            }
            for(String name : new String[]{"battery", "solar-panel-large", "diode", "illuminator", "flux-reactor", "combustion-generator"}){
                s.place(name, 9, 6, 1, true);
                s.place(name, 28, 11, 2, false);
            }
            out.add(s.end());

            // Beams, by what stands in their way, who is seen and which of two nodes draws.
            s = new Draws("beams", 70, 50);
            s.put("beam-node", 10, 10);
            s.put("beam-node", 16, 10);
            s.put("beam-node", 10, 16);
            s.put("beam-tower", 25, 10);
            s.put("beam-tower", 25, 25);
            s.put("battery", 11, 10);
            s.put("battery-large", 10, 5);
            s.put("test-generator", 20, 25);
            s.put("test-consumer", 30, 25);
            s.put("beam-tower", 40, 10);
            s.put("battery", 42, 10);
            s.put("battery", 43, 11);
            s.put("beam-tower", 40, 20);
            s.put("beam-node", 40, 27);
            s.put("beam-node", 47, 20);
            s.put("beam-node", 47, 26);
            s.put("beam-link", 55, 10);
            s.put("beam-link", 55, 40);
            s.put("battery", 58, 10);
            s.link(55, 10, 55, 40);
            s.link(55, 10, 58, 10);
            s.put("beam-node", 10, 30, 0, Team.crux);
            s.put("battery", 14, 30, 0, Team.crux);
            // each a tile further from its node or its tower than the last
            for(int i = 0; i < 4; i++){
                s.put("beam-node", 5 + i * 12, 45);
                s.put("battery", 6 + i * 13, 45);
                s.put("beam-tower", 5 + i * 14, 36);
                s.put("battery", 7 + i * 15, 36);
            }
            s.step(2, 2, 1f);
            s.look(0.5f, 1f, 1f, 3f, 1f);
            s.draw("draw");
            for(Building b : buildings()) s.seen(b.tile.x, b.tile.y, true);
            s.draw("draw");
            s.seen(16, 10, false);
            s.look(1f, 0.3f, 0.6f, 13f, 1f);
            // a beam link glows as it warms up
            s.set(55, 10, "warmup", 0.35f);
            s.set(55, 40, "warmup", 0.001f);
            s.draw("draw");
            s.set(55, 40, "warmup", 1f);
            s.set(20, 25, "productionEfficiency", 0.1f);
            s.step(30, 30, 1f);
            s.look(0.4f, 0f, 0f, 53f, 1f);
            for(String method : new String[]{"draw", "drawCached", "drawSelect", "drawConfigure", "drawLight"}) s.draw(method);
            s.team(10, 30, Team.derelict);
            s.look(0.7f, 1f, 1f, 71f, 1f);
            s.draw("draw");
            s.blockField("beam-node", "range", 4);
            s.blockField("beam-node", "laserWidth", 0.9f);
            s.blockField("beam-node", "pulseMag", 0.3f);
            s.blockField("beam-link", "glowMag", 0.25f);
            s.draw("draw");
            s.look(0f, 1f, 1f, 71f, 1f);
            s.draw("draw");
            out.add(s.end());

            s = new Draws("beam places", 70, 50);
            s.put("beam-node", 10, 10);
            s.put("battery", 20, 10);
            s.put("battery-large", 15, 17);
            s.put("plastanium-wall", 15, 7);
            s.put("battery", 15, 5);
            s.put("power-node", 30, 14);
            s.put("battery", 30, 18);
            s.put("battery", 34, 10, 0, Team.crux);
            s.put("copper-wall", 28, 10);
            s.put("test-consumer", 25, 10);
            for(int i = 0; i < 4; i++) s.put("battery", 16 + i * 14 + i, 30);
            s.put("battery", 35, 45);
            s.look(0.5f, 1f, 1f, 3f, 1f);
            for(String name : new String[]{"beam-node", "beam-tower"}){
                for(int[] at : new int[][]{{15, 10}, {13, 12}, {30, 10}, {0, 0}, {-2, 10}, {69, 49}, {16, 18}, {5, 30}, {21, 30}, {34, 30}, {54, 30}, {25, 45}, {35, 34}, {35, 35}, {35, 20}, {35, 21}, {35, 22}, {40, 45}, {41, 45}}) s.place(name, at[0], at[1], 0, at[0] > 13);
            }
            out.add(s.end());

            // Every generator as it warms up, runs and overheats.
            s = new Draws("generators", 60, 60);
            Seq<Block> generators = content.blocks().select(b -> powers(b) && b instanceof PowerGenerator && !b.name.startsWith("test-"));
            int[] spots = new int[generators.size * 2];
            for(int i = 0; i < generators.size; i++){
                int x = spots[i * 2] = 5 + i % 5 * 11, y = spots[i * 2 + 1] = 5 + i / 5 * 11;
                Block block = generators.get(i);
                s.put(block.name, x, y, i % 4, i % 3 == 0 ? Team.crux : Team.sharded);
                if(block.hasLiquids){
                    Liquid drink = block == Blocks.neoplasiaReactor ? Liquids.neoplasm : block == Blocks.fluxReactor ? Liquids.cyanogen : block == Blocks.differentialGenerator ? Liquids.cryofluid : Liquids.water;
                    s.liquid(x, y, drink, block.liquidCapacity * 0.7f);
                }
            }
            for(int at = 0; at < 4; at++){
                s.look(0.5f, 1f - at * 0.3f, 1f - at * 0.2f, 17.25f + at * 61.5f, 0.75f + at * 0.5f);
                for(int i = 0; i < generators.size; i++){
                    int x = spots[i * 2], y = spots[i * 2 + 1];
                    Building b = build(x, y);
                    s.set(x, y, "productionEfficiency", at * 0.9f);
                    if(b instanceof ConsumeGenerator.ConsumeGeneratorBuild){
                        s.set(x, y, "warmup", at / 3f);
                        s.set(x, y, "totalTime", at * 47.5f);
                    }else if(b instanceof ImpactReactor.ImpactReactorBuild || b instanceof VariableReactor.VariableReactorBuild){
                        s.set(x, y, "warmup", at / 3f);
                        s.set(x, y, "totalProgress", at * 47.5f);
                    }
                    if(b instanceof VariableReactor.VariableReactorBuild){
                        s.set(x, y, "heat", at * 40f);
                        s.set(x, y, "instability", new float[]{0f, 0.01f, 0.1f, 0.8f}[at]);
                    }
                    if(b instanceof HeaterGenerator.HeaterGeneratorBuild) s.set(x, y, "heat", at * 15f);
                    if(b instanceof NuclearReactor.NuclearReactorBuild) s.set(x, y, "heat", new float[]{0f, 0.46f, 0.6f, 0.97f}[at]);
                }
                for(String method : new String[]{"draw", "draw", "drawLight", "drawLight"}) s.draw(method);
            }
            // a paused game's lights hold still, but a thorium reactor's don't
            s.paused(true);
            s.look(0.5f, 1f, 1f, 211f, 1.5f);
            s.draw("draw");
            s.draw("draw");
            s.paused(false);
            s.draw("draw");
            s.draw("drawSelect");
            out.add(s.end());

            // Batteries by their charge, diodes by their rotation and lights by their color.
            s = new Draws("batteries, diodes and lights", 40, 30);
            for(int i = 0; i < 4; i++){
                s.put("battery", 3 + i * 4, 3, 0, i == 2 ? Team.crux : Team.sharded);
                s.put("battery-large", 3 + i * 4, 7, i, Team.sharded);
                s.put("diode", 3 + i * 4, 11, i, Team.sharded);
                s.put("illuminator", 3 + i * 4, 15);
                s.status(3 + i * 4, 3, i / 3f);
                s.status(3 + i * 4, 7, 0.9f - i * 0.25f);
                s.configInt(3 + i * 4, 15, new int[]{-1, 0x12345678, 0xff3300ff, 0x80c0ff00}[i]);
                s.set(3 + i * 4, 15, "smoothTime", i * 0.9f);
                s.set(3 + i * 4, 15, "efficiency", 1f - i * 0.3f);
            }
            s.look(0.5f, 1f, 1f, 3f, 1f);
            for(String method : new String[]{"draw", "drawCached", "drawLight", "drawSelect", "drawConfigure"}) s.draw(method);
            s.blockField("diode", "rotate", 0);
            s.blockField("battery", "size", 2);
            s.look(0.5f, 0.2f, 0.4f, 33f, 1f);
            s.draw("draw");
            for(String name : new String[]{"combustion-generator", "solar-panel", "thermal-generator"}) s.put(name, name.length(), 25);
            s.set(20, 25, "warmup", 0.8f);
            for(String name : new String[]{"battery", "combustion-generator", "solar-panel", "thermal-generator"}) s.flame(name);
            s.draw("drawLight");
            s.plans(plan("diode", 4, 5, 1, null), plan("battery", 7, 5, 2, null), plan("illuminator", 9, 5, 2, 0x336699ff));
            for(int i = 0; i < 4; i++) s.place("illuminator", 5 + i * 7, 20 + i, i, i % 2 == 0);
            s.place("illuminator", -4, 90, 0, false);
            s.blockField("illuminator", "offset", 4f);
            s.place("illuminator", 5, 7, 0, true);
            out.add(s.end());

            // What a thermal generator says it would make: over heat, in part over it, and over vents.
            s = new Draws("thermal places", 40, 30);
            s.floor("magmarock", 5, 5, 6, 5);
            s.floor("hotrock", 5, 6, 10, 9);
            s.floor("rhyolite-vent", 20, 10, 26, 16);
            s.look(0.5f, 1f, 1f, 3f, 1f);
            for(String name : new String[]{"thermal-generator", "turbine-condenser"}){
                for(int[] at : new int[][]{{5, 5}, {7, 7}, {10, 9}, {15, 15}, {23, 13}, {20, 10}, {0, 0}, {-3, 4}}) s.place(name, at[0], at[1], 0, at[0] % 2 == 1);
            }
            s.blockField("thermal-generator", "displayEfficiencyScale", 0.37f);
            s.place("thermal-generator", 7, 7, 1, false);
            s.blockField("thermal-generator", "displayEfficiency", 0);
            s.place("thermal-generator", 7, 7, 1, true);
            out.add(s.end());

            // The links of planned nodes: to nodes, to whatever has power, over a plan's whole size, and to nothing.
            s = new Draws("node plans", 40, 30);
            for(float time : new float[]{3f, 40f}){
                s.look(time == 3f ? 0.5f : 0.9f, 1f, time == 3f ? 1f : 0.6f, time, 1f);
                s.plans(
                    plan("power-node", 5, 5, 0, points(5, 0, 0, 6, 2, 2, 8, 8, 0, 0)),
                    plan("power-node", 10, 5, 0, points(-5, 0)),
                    plan("power-node-large", 5, 11, 0, points(1, -6, 0, 0, 1, 1, 7, 2)),
                    plan("battery-large", 12, 13, 1, null),
                    plan("copper-wall", 7, 7, 0, null),
                    plan(null, 13, 13, 0, null),
                    plan("diode", 14, 5, 3, null),
                    plan("surge-tower", 20, 5, 0, points(-6, 0, -7, 9, -8, 7, -9, 7, -9, 9, -7, 7, -6, 8)),
                    plan("surge-tower", 28, 5, 0, points()),
                    plan("power-node", 30, 9, 0, 12),
                    plan("power-node", 30, 12, 0, null),
                    plan("beam-link", 25, 20, 0, points(-5, -15, 3, -14, 4, -15)),
                    plan("beam-node", 16, 18, 0, null)
                );
            }
            // onto every tile of a plan three wide and one two wide, and the tiles around them
            Seq<Point2> around = new Seq<>();
            for(int i = -3; i <= 3; i++){
                around.add(new Point2(-3 + i, -5), new Point2(-3, -5 + i));
                around.add(new Point2(5 + i, -5), new Point2(5, -5 + i));
            }
            s.plans(plan("power-node", 13, 15, 0, around.toArray(Point2.class)), plan("battery-large", 10, 10, 0, null), plan("thermal-generator", 18, 10, 0, null));
            out.add(s.end());

            // Which of a line of tiles each block keeps when it is dragged out, over free ground and past what is built.
            s = new Draws("paths", 80, 60);
            s.put("copper-wall", 20, 10);
            s.put("copper-wall-large", 24, 10);
            s.put("battery", 31, 10);
            s.floor("deep-water", 40, 9, 43, 12);
            // by a game's rules, which leave out what belongs to another planet, and by the editor's
            for(int editor = 0; editor < 2; editor++) for(String name : new String[]{"power-node", "power-node-large", "surge-tower", "beam-link", "beam-node", "beam-tower", "illuminator", "battery", "diode"}){
                if(name.equals("power-node")) s.rule("editor", editor == 1);
                for(boolean diagonal : new boolean[]{false, true}){
                    s.path(name, 5, 10, 1, 0, 60, 0, diagonal);
                    s.path(name, 50, 50, 0, -1, 45, 3, diagonal);
                }
                s.path(name, 10, 5, 1, 1, 45, 1, false);
                s.path(name, 60, 20, -2, 1, 20, 2, true);
                s.path(name, 5, 10, 1, 0, 1, 0, false);
                s.path(name, 5, 10, 1, 0, 2, 0, false);
                s.path(name, 5, 10, 1, 0, 0, 0, false);
            }
            s.blockField("illuminator", "radius", 77);
            s.path("illuminator", 5, 10, 1, 0, 60, 0, false);
            s.blockField("power-node", "laserRange", 2.5f);
            s.path("power-node", 5, 10, 1, 0, 60, 0, false);
            out.add(s.end());
        }
    }

    /**
     * What the StatValues put in a table, statelements.json: every element, as text (Trees.tree says how).
     *
     * - "texts" and "formats" are the bundle, whose other keys are missing.
     * - "amounts" are UI.formatAmount's: [a long, text].
     * - "heats" are a thorium reactor's line of heat: [has a UI, the planet its dialog shows, in a game, the game's planet, the
     *   heat's bits, tree or null].
     * - "content" is every content's stats that aren't plain text, nor have a widget Trees doesn't know: [type, name,
     *   [[stat, [tree or null for each value]]]].
     * - "lights" are an illuminator's button, and what the color it picks does (lights says how).
     * - "bare" are [name, tree, tree] of a value in a table of no cells, and of one.
     * - "calls" are [name, arguments..., tree] of each factory with arguments of its own. A float is ["f", bits].
     * - "maps" are [attribute, the other arguments, steps] of lists of floors. A step is [playing, map, every how many blocks
     *   are present, tree], as the game and its map change.
     * - "bullets" are [[content, bullet] of a map, the other arguments of ammo, whether headless, tree]. Some also have the
     *   tree once its buttons are clicked, and once half are again. A bullet is its class, its fields and the bullets in it.
     */
    static final class Trees{
        static final Seq<String> shows = new Seq<>();
        static UI clicks;
        static final arc.scene.ui.layout.Cell<?> plain = arc.scene.ui.layout.Cell.defaults();
        static final String[] CELL = {"minWidth", "minHeight", "maxWidth", "maxHeight", "padTop", "padLeft", "padBottom", "padRight",
            "fillX", "fillY", "align", "expandX", "expandY", "colspan", "uniformX", "uniformY", "endRow"};
        static final String[][] FORMATS = {{"stat.chance", "1"}, {"stat.efficiency", "1"}, {"bullet.damage", "1"},
            {"bullet.splashdamage", "2"}, {"bullet.armorweakness", "1"}, {"bullet.partialarmorpierce", "1"}, {"bullet.antiarmor", "1"},
            {"bullet.blockarmorweakness", "1"}, {"bullet.blockpartialarmorpierce", "1"}, {"bullet.blockantiarmor", "1"},
            {"bullet.maxdamagefraction", "1"}, {"bullet.suppression", "2"}, {"bullet.empradius", "1"}, {"bullet.empboost", "2"},
            {"bullet.empdamage", "1"}, {"bullet.empslowdown", "2"}, {"bullet.empunitdamage", "1"}, {"bullet.interval", "1"},
            {"bullet.frags", "1"}, {"bullet.lightning", "2"}, {"bullet.lightninginterval", "2"}, {"bullet.buildingdamage", "1"},
            {"bullet.spawnBullets", "1"}, {"bullet.shielddamage", "1"}, {"bullet.knockback", "1"}, {"bullet.pierce", "1"},
            {"bullet.healpercent", "1"}, {"bullet.healamount", "1"}, {"bullet.multiplier", "1"}, {"bullet.reload", "1"},
            {"bullet.range", "1"}, {"bar.upto", "1"}};
        static final String[] TEXTS = {"none", "bullet.homing", "block.duo.graphite.info", "block.ripple.plastanium.info",
            "block.trees.copper.info", "block.wave.water.info", "unit.dagger.weapon.0.info", "unit.trees.weapon.2.info"};

        /** A content dialog that only tells what it's asked to show. */
        static class Shows extends mindustry.ui.dialogs.ContentInfoDialog{
            @Override
            public void show(UnlockableContent content){
                shows.add(content.name);
            }
        }

        /** A planet dialog that is shown, or not. */
        static class Planets extends mindustry.ui.dialogs.PlanetDialog{
            boolean shown;

            @Override
            public boolean isShown(){
                return shown;
            }
        }

        /** What a thorium reactor says of its heat: [has a UI, the dialog's planet or "", in a game, its planet, text or null]. */
        static String heats() throws Exception{
            StringJoiner out = new StringJoiner(",\n", "[", "]");
            var planets = new mindustry.type.Planet[]{null, mindustry.content.Planets.serpulo, mindustry.content.Planets.erekir};
            for(int ui = 0; ui < 2; ui++) for(var dialog : planets) for(int game = 0; game < 2; game++) for(var planet : planets){
                if(planet == null) continue;
                for(float heat : new float[]{0f, 14.6f}){
                    Planets shows = allocate(Planets.class);
                    shows.shown = dialog != null;
                    shows.state = allocate(mindustry.graphics.g3d.PlanetParams.class);
                    shows.state.planet = dialog;
                    UI made = allocate(UI.class);
                    made.planet = shows;
                    Vars.ui = ui == 1 ? made : null;
                    Vars.state.set(game == 1 ? GameState.State.playing : GameState.State.menu);
                    Vars.state.rules.planet = planet;
                    NuclearReactor reactor = (NuclearReactor)Blocks.thoriumReactor;
                    float had = reactor.heatOutput;
                    Stats stats = reactor.stats;
                    reactor.heatOutput = heat;
                    reactor.stats = new Stats();
                    reactor.setStats();
                    var category = reactor.stats.toMap().get(StatCat.crafting);
                    var values = category == null ? null : category.get(Stat.output);
                    // The line reads the heat as it's shown.
                    String text = values == null ? "null" : quote(tree(table(values.first())));
                    reactor.heatOutput = had;
                    reactor.stats = stats;
                    Vars.ui = null;
                    out.add("[" + (ui == 1) + ", " + quote(dialog == null ? "" : dialog.name) + ", " + (game == 1) + ", " + quote(planet.name) + ", "
                        + bits(heat) + ", " + text + "]");
                }
            }
            Vars.state.set(GameState.State.menu);
            Vars.state.rules.planet = mindustry.content.Planets.serpulo;
            return out.toString();
        }

        /** A color picker that tells what it was given, and gives a color back. */
        static class Picks extends mindustry.ui.dialogs.ColorPicker{
            String given;
            int back;

            @Override
            public void show(Color color, boolean alpha, Cons<Color> consumer){
                given = quote(color.toString()) + ", " + alpha;
                consumer.get(new Color(back));
            }
        }

        /** A light's button: [its color, the color picked, tree, the color the picker is given, whether it has alpha, the light's color after]. */
        static String lights() throws Exception{
            mindustry.ui.Styles.cleari = new arc.scene.ui.ImageButton.ImageButtonStyle();
            mindustry.ui.Styles.cleari.imageDown = drawable("clear-down");
            Icon.pencil = (arc.scene.style.TextureRegionDrawable)drawable("icon-pencil");
            var light = Blocks.illuminator;
            Player had = Vars.player;
            StringJoiner out = new StringJoiner(",\n", "[", "]");
            for(int[] colors : new int[][]{{0xffffffff, 0x12345678}, {0x80a0c0ff, 0xff0000ff}, {0x01020304, 0x00000000}}){
                var build = (LightBlock.LightBuild)light.newBuilding().create(light, Team.sharded);
                build.tile = new Tile(3, 3);
                build.color = colors[0];
                arc.scene.ui.layout.Table table = new arc.scene.ui.layout.Table();
                build.buildConfiguration(table);
                Picks picks = allocate(Picks.class);
                picks.back = colors[1];
                UI made = allocate(UI.class);
                made.picker = picks;
                String tree = tree(table);
                Seq<arc.scene.ui.ImageButton> found = new Seq<>();
                buttons(table, found);
                Vars.headless = true;
                Vars.player = null;
                Vars.ui = made;
                found.first().fireClick();
                Vars.ui = null;
                Vars.player = had;
                Vars.headless = false;
                out.add("[" + colors[0] + ", " + colors[1] + ", " + quote(tree) + ", " + picks.given + ", " + build.color + "]");
            }
            return out.toString();
        }

        static class MadeAbility extends mindustry.entities.abilities.Ability{
            final String text;

            MadeAbility(String text, boolean display){
                this.text = text;
                this.display = display;
            }

            @Override
            public void display(arc.scene.ui.layout.Table t){
                t.add(text);
            }
        }

        static class MadeWeapon extends Weapon{
            boolean stats = true;

            MadeWeapon(String name){
                super(name);
            }

            @Override
            public boolean hasStats(UnitType u){
                return stats;
            }

            @Override
            public void addStats(UnitType u, arc.scene.ui.layout.Table t){
                t.add(u.name + " has " + name);
            }
        }

        @SuppressWarnings("unchecked")
        static <T> T allocate(Class<T> type) throws Exception{
            Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
            field.setAccessible(true);
            return (T)((sun.misc.Unsafe)field.get(null)).allocateInstance(type);
        }

        static Object get(Object of, String name) throws Exception{
            return Scenario.findField(of.getClass(), name).get(of);
        }

        static TextureAtlas.AtlasRegion region(String name){
            return Core.atlas.addRegion(name, new Tex(name, 32, 32), 0, 0, 32, 32);
        }

        static arc.scene.style.Drawable drawable(String name){
            return new arc.scene.style.TextureRegionDrawable(region(name));
        }

        static void setup() throws Exception{
            Core.atlas = new TextureAtlas();
            region("error");
            Core.atlas.setErrorRegion("error");
            region("white");
            region("whiteui");
            // One content in seven has no icon.
            for(ContentType type : ContentType.all){
                for(Content c : content.getBy(type)){
                    if(c instanceof UnlockableContent){
                        UnlockableContent one = (UnlockableContent)c;
                        one.uiIcon = c.id % 7 == 3 ? Core.atlas.find("error") : region("icon-" + one.name);
                    }
                }
            }
            // Half the weapons have a preview, and some of the rest a region of their own.
            int i = 0;
            for(UnitType unit : content.units()){
                for(Weapon weapon : unit.weapons){
                    weapon.region = i % 3 == 0 ? Core.atlas.find("error") : region(weapon.name.isEmpty() ? "noname" : weapon.name);
                    if(i++ % 2 == 0 && !weapon.name.isEmpty()) region(weapon.name + "-preview");
                }
            }

            var data = new Font.FontData();
            data.capHeight = 13f;
            var font = new Font(data, new TextureRegion(new Tex("font", 32, 32)), false);
            Core.scene = allocate(arc.scene.Scene.class);
            Scenario.findField(arc.scene.Scene.class, "styleDefaults").set(Core.scene, new ObjectMap<>());
            Core.scene.addStyle(arc.scene.ui.Label.LabelStyle.class, new arc.scene.ui.Label.LabelStyle(font, Color.white));
            Core.scene.addStyle(arc.scene.ui.Button.ButtonStyle.class, new arc.scene.ui.Button.ButtonStyle());
            mindustry.ui.Styles.outlineLabel = new arc.scene.ui.Label.LabelStyle(font, Color.red);
            mindustry.ui.Styles.grayPanel = drawable("panel");
            mindustry.ui.Styles.emptyi = new arc.scene.ui.ImageButton.ImageButtonStyle();
            mindustry.ui.Styles.emptyi.imageDown = drawable("empty-down");
            Icon.downOpen = (arc.scene.style.TextureRegionDrawable)drawable("icon-down-open");
            Icon.upOpen = (arc.scene.style.TextureRegionDrawable)drawable("icon-up-open");
            Icon.info = (arc.scene.style.TextureRegionDrawable)drawable("icon-info");
            Icon.arrowNoteSmall = (arc.scene.style.TextureRegionDrawable)drawable("icon-note");
            UI.billions = "B";
            UI.millions = "M";
            UI.thousands = "K";
            clicks = allocate(UI.class);
            clicks.content = allocate(Shows.class);

            Core.bundle = I18NBundle.createEmptyBundle();
            Scenario.findField(I18NBundle.class, "formatter").set(Core.bundle, new TextFormatter(Locale.ROOT, true));
            for(String[] format : FORMATS) Core.bundle.getProperties().put(format[0], pattern(format));
            for(String text : TEXTS) Core.bundle.getProperties().put(text, "(" + text + ")");
        }

        static String pattern(String[] format){
            return format[0].substring(format[0].indexOf('.') + 1) + (format[1].equals("2") ? "<{0}|{1}>" : "<{0}>");
        }

        /** A whole number as it is, and any other's bits. */
        static String number(Object value){
            if(value instanceof Boolean) return (Boolean)value ? "1" : "0";
            if(value instanceof Integer) return value.toString();
            float f = (Float)value;
            return f == (int)f ? Integer.toString((int)f) : String.format("%08x", Float.floatToIntBits(f));
        }

        static String icon(arc.scene.style.Drawable drawable){
            return drawable == null ? "none" : String.valueOf(((arc.scene.style.TextureRegionDrawable)drawable).getRegion());
        }

        /**
         * An element, and those in it. A table is T, its background, margins and alignment, then its cells: what is in each
         * and how it differs from a plain one. S is a stack, C a collapser with its state, B an image button, I an image, L a
         * label with an "o" for the outlined style. After it, its name, its color, whether something updates it, and its
         * listeners: h for the hand cursor and whether it shows, t for a tooltip, c for a click and the content it shows.
         */
        static String tree(arc.scene.Element e) throws Exception{
            StringBuilder out = new StringBuilder();
            boolean button = e instanceof arc.scene.ui.ImageButton;
            if(e == null) return "-";
            if(button){
                var style = ((arc.scene.ui.ImageButton)e).getStyle();
                out.append("B ").append(icon(style.imageUp)).append(" ").append(icon(style.imageDown));
            }else if(e instanceof arc.scene.ui.layout.Table && !(e instanceof arc.scene.ui.Button)){
                var table = (arc.scene.ui.layout.Table)e;
                out.append("T ").append(icon(table.getBackground()));
                for(float margin : new float[]{table.getMarginTop(), table.getMarginLeft(), table.getMarginBottom(), table.getMarginRight()}){
                    out.append(" ").append(number(margin));
                }
                out.append(" ").append(table.getAlign()).append(" [");
                for(int i = 0; i < table.getCells().size; i++){
                    var cell = table.getCells().get(i);
                    if(i > 0) out.append(", ");
                    out.append(tree(cell.get()));
                    for(String name : CELL){
                        String value = number(get(cell, name));
                        if(!value.equals(number(get(plain, name)))) out.append(" ").append(name).append("=").append(value);
                    }
                }
                out.append("]");
            }else if(e instanceof arc.scene.ui.layout.Collapser){
                out.append("C ").append(number(get(e, "collapsed"))).append(" ").append(number(get(e, "seconds")))
                    .append(" ").append(e.touchable).append(" [").append(tree((arc.scene.Element)get(e, "table"))).append("]");
            }else if(e instanceof arc.scene.ui.layout.Stack){
                out.append("S [");
                var children = ((arc.scene.Group)e).getChildren();
                for(int i = 0; i < children.size; i++) out.append(i > 0 ? ", " : "").append(tree(children.get(i)));
                out.append("]");
            }else if(e instanceof arc.scene.ui.Image){
                out.append("I ").append(icon(((arc.scene.ui.Image)e).getDrawable())).append(" ").append(get(e, "scaling"));
            }else if(e instanceof arc.scene.ui.Label){
                var label = (arc.scene.ui.Label)e;
                out.append("L").append(label.getStyle().fontColor.equals(Color.red) ? "o" : "").append(" '").append(label.getText()).append("'");
            }else{
                throw new IllegalArgumentException(e.getClass().getName());
            }
            if(e.name != null) out.append(" #").append(e.name);
            if(!e.color.equals(Color.white)) out.append(" *").append(e.color);
            if(get(e, "update") != null) out.append(" u");
            // A fold that is still moving.
            if(e.hasActions()) out.append(" a");
            if(!button){
                for(var listener : e.getListeners()){
                    if(listener instanceof arc.scene.ui.Tooltip){
                        out.append(" t").append(((arc.scene.ui.Tooltip)listener).allowMobile ? "m" : "").append(tree(((arc.scene.ui.Tooltip)listener).getContainer()));
                    }else if(listener instanceof HandCursorListener){
                        out.append(" h").append(number(((Boolp)get(listener, "enabled")).get())).append(number(get(listener, "checkEnabled")));
                    }else if(listener instanceof ClickListener){
                        shows.clear();
                        // Only a click has a UI: some stats ask whether there is one.
                        Vars.ui = clicks;
                        ((ClickListener)listener).clicked(null, 0f, 0f);
                        Vars.ui = null;
                        out.append(" c(").append(shows.toString(" ")).append(")");
                    }else{
                        throw new IllegalArgumentException(listener.getClass().getName());
                    }
                }
            }
            return out.toString();
        }

        /** What the value puts in a table that holds a cell already, as a stat's does its name. */
        static arc.scene.ui.layout.Table table(StatValue value){
            var table = new arc.scene.ui.layout.Table();
            table.add("name");
            table.add("wide").colspan(2);
            table.row();
            table.add("name");
            value.display(table);
            return table;
        }

        static String contents() throws Exception{
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            for(ContentType type : ContentType.all){
                for(Content c : content.getBy(type)){
                    if(!(c instanceof UnlockableContent) || c.minfo.mod != null || ((UnlockableContent)c).name.startsWith("test-")) continue;
                    UnlockableContent one = (UnlockableContent)c;
                    one.stats = new Stats();
                    one.setStats();
                    StringJoiner list = new StringJoiner(", ", "[", "]");
                    boolean any = false;
                    for(var cat : one.stats.toMap()){
                        for(var stat : cat.value){
                            StringJoiner values = new StringJoiner(", ", "[", "]");
                            boolean some = false;
                            for(StatValue value : stat.value){
                                String tree;
                                try{
                                    tree = tree(table(value));
                                }catch(IllegalArgumentException | NullPointerException e){
                                    // Another kind of element, or a style that isn't set: the cores' unit types have both.
                                    values.add("null");
                                    continue;
                                }
                                boolean text = !tree.contains("[T") && !tree.contains(", T") && !tree.contains("S [") && !tree.contains("I ");
                                values.add(text ? "null" : quote(tree));
                                some |= !text;
                            }
                            if(some) list.add("[" + quote(stat.key.name) + ", " + values + "]");
                            any |= some;
                        }
                    }
                    if(any) out.add("[" + quote(type.name()) + ", " + quote(one.name) + ", " + list + "]");
                }
            }
            return out.toString();
        }

        static StringJoiner calls;

        static void call(String name, StatValue value, Object... args) throws Exception{
            calls.add("[" + quote(name) + args(args) + ", " + quote(tree(table(value))) + "]");
        }

        /** What some values put in a table of no cells, then of one: [name, tree, tree]. */
        static String bare() throws Exception{
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            Object[][] values = {
                {"blocks", StatValues.blocks(Attribute.heat, false, 0.5f, 1f, ItemStack.list(Items.sand, 3), 60f, true)},
                {"drillables", StatValues.drillables(600f, 50f, 4f, null, b -> b instanceof mindustry.world.blocks.environment.OreBlock)},
                {"boosters", StatValues.boosters(60f, 0.2f, 1.5f, true, l -> l.temperature <= 0.5f)},
                {"ammo", StatValues.ammo(ObjectMap.of(Items.copper, new mindustry.entities.bullet.BulletType(1f, 9f)))},
                {"itemEffMultiplier", StatValues.itemEffMultiplier(i -> i.flammability, 60f, i -> i.flammability > 0.1f)},
                {"liquidEffMultiplier", StatValues.liquidEffMultiplier(l -> l.heatCapacity, 0.1f, l -> l.temperature <= 0.5f)},
                {"speedBoosters", StatValues.speedBoosters("", 0.1f, 1.5f, true, l -> l.temperature <= 0.5f)},
                {"itemBoosters", StatValues.itemBoosters("", 60f, 1.5f, 8f, new ItemStack[]{new ItemStack(Items.silicon, 1)})}};
            for(Object[] value : values){
                StringJoiner trees = new StringJoiner(", ");
                for(int cells = 0; cells < 2; cells++){
                    arc.scene.ui.layout.Table t = new arc.scene.ui.layout.Table();
                    if(cells == 1) t.add("name");
                    ((StatValue)value[1]).display(t);
                    trees.add(quote(tree(t)));
                }
                out.add("[" + quote((String)value[0]) + ", " + trees + "]");
            }
            return out.toString();
        }

        static void element(String name, arc.scene.Element made, Object... args) throws Exception{
            calls.add("[" + quote(name) + args(args) + ", " + quote(tree(made)) + "]");
        }

        static String args(Object... args){
            StringBuilder out = new StringBuilder();
            for(Object arg : args) out.append(", ").append(arg(arg));
            return out.toString();
        }

        static String arg(Object arg){
            if(arg == null) return "null";
            if(arg instanceof Float) return "[\"f\", " + bits((Float)arg) + "]";
            if(arg instanceof ItemStack) return "[" + quote(((ItemStack)arg).item.name) + ", " + ((ItemStack)arg).amount + "]";
            if(arg instanceof LiquidStack) return "[" + quote(((LiquidStack)arg).liquid.name) + ", " + arg(((LiquidStack)arg).amount) + "]";
            if(arg instanceof UnlockableContent) return quote(((UnlockableContent)arg).name);
            if(arg instanceof Object[]){
                StringJoiner list = new StringJoiner(", ", "[", "]");
                for(Object one : (Object[])arg) list.add(arg(one));
                return list.toString();
            }
            return arg instanceof String ? quote((String)arg) : arg.toString();
        }

        static String values() throws Exception{
            calls = new StringJoiner(",\n", "[\n", "\n]");
            float[] amounts = {0f, 0.5f, 12.3456f, 100f, 1f / 3f, 0.0004f, 12345.678f};
            for(float amount : amounts){
                for(boolean perSecond : new boolean[]{true, false}){
                    call("liquid", StatValues.liquid(Liquids.water, amount, perSecond), "water", amount, perSecond);
                    call("liquidFilter", StatValues.liquids(l -> l.flammability > 0.1f, amount, perSecond), amount, perSecond);
                }
            }
            LiquidStack[] liquids = LiquidStack.with(Liquids.oil, 0.1f, Liquids.neoplasm, 3f, Liquids.cryofluid, 1f / 7f);
            for(float period : new float[]{1f, 60f, 33.3f}){
                call("liquids", StatValues.liquids(period, liquids), period, null, liquids);
                call("liquids", StatValues.liquids(period, false, liquids), period, false, liquids);
                call("liquids", StatValues.liquids(period, true, liquids), period, true, liquids);
            }
            ItemStack[] items = ItemStack.with(Items.copper, 0, Items.lead, 95, Items.graphite, 96, Items.titanium, 999, Items.silicon, 1000,
                Items.thorium, 12345, Items.plastanium, 2500000, Items.phaseFabric, -3, Items.surgeAlloy, 1);
            call("items", StatValues.items(items), null, items);
            call("items", StatValues.items(false, items), false, items);
            for(float period : new float[]{60f, 100f, 33.3f, 0.7f}){
                call("items", StatValues.items(period, items), period, items);
                call("itemFilter", StatValues.items(period, i -> i.flammability > 0.1f), period);
            }
            call("itemFilter", StatValues.items(i -> i.flammability > 0.1f), (Object)null);
            call("itemFilter", StatValues.items(0f, i -> i.flammability > 0.1f), 0f);
            for(float amount : new float[]{0f, 1.5f, 3f, 999.5f, 1000.4f, 12345.6f, 0.0000005f, 2e9f, 1e8f / 3f, 16777217f / 7f, 0.1f}){
                for(boolean name : new boolean[]{true, false}){
                    element("displayItem", StatValues.displayItem(Items.beryllium, amount, 77f, name), "beryllium", amount, 77f, name);
                    element("stack", StatValues.stack(Blocks.router, amount, name), "router", amount, name);
                }
            }
            for(boolean name : new boolean[]{true, false}){
                element("displayItemInt", StatValues.displayItem(Items.beryllium, 7, 77f, name), "beryllium", 7, 77f, name);
                element("displayItemPercent", StatValues.displayItemPercent(Items.beryllium, 45, name), "beryllium", 45, name);
            }
            element("stackOf", StatValues.stack(new ItemStack(Items.sand, 12)), "sand", 12);
            element("stackOf", StatValues.stack(new PayloadStack(UnitTypes.dagger, 3)), "dagger", 3);
            element("stackOf", StatValues.stack(Items.sand), "sand", null);
            element("stackOf", StatValues.stack(Items.sand, 4), "sand", 4, 0);
            element("stackOf", StatValues.stack(Items.sand, 4, false), "sand", 4, false);

            call("content", StatValues.content(Items.scrap), "scrap");
            call("contentList", StatValues.content(content.items().as()), "items", false, null);
            call("contentList", StatValues.content(content.items(), i -> i.id % 2 == 0), "items", true, null);
            call("contentList", StatValues.content(content.items(), i -> i.id > 1000, "@none"), "items", 1000, "@none");
            call("contentList", StatValues.content(content.items(), i -> i.id > 1000), "items", 1000, null);
            call("blocks", StatValues.blocks(b -> b.id % 40 == 0), "fortieth");
            call("blocks", StatValues.blocks(Seq.with(Blocks.router, Blocks.duo)), "list");
            call("statusEffects", StatValues.statusEffects(Seq.with(StatusEffects.wet, StatusEffects.burning)), true);
            call("statusEffects", StatValues.statusEffects(new Seq<>()), false);
            for(float multiplier : new float[]{0f, 1f, -0.5f, 0.29f, 1.15f, 0.005f}){
                call("blockEfficiency", StatValues.blockEfficiency(Blocks.grass, multiplier, true), "grass", multiplier, true);
                call("blockEfficiency", StatValues.blockEfficiency(Blocks.grass, multiplier, false), "grass", multiplier, false);
            }

            ObjectFloatMap<Item> multipliers = new ObjectFloatMap<>();
            multipliers.put(Items.copper, 1.7f);
            multipliers.put(Items.titanium, 0.3f);
            for(float[] n : new float[][]{{600f, 50f, 4f}, {33.3f, -7.7f, 9f}, {100f, 0f, 1f}}){
                call("drillables", StatValues.drillables(n[0], n[1], n[2], multipliers, b -> b instanceof mindustry.world.blocks.environment.OreBlock), n[0], n[1], n[2], true);
            }
            call("drillables", StatValues.drillables(1f, 1f, 1f, null, b -> b instanceof mindustry.world.blocks.environment.OreBlock), 1f, 1f, 1f, false);
            for(float period : new float[]{0f, 0.5f, 1f}){
                call("itemEffMultiplier", StatValues.itemEffMultiplier(it -> it.flammability, period, it -> it.flammability > 0.1f), period, false);
                call("itemBoosters", StatValues.itemBoosters("+{0}", period, 1.5f, 8f, ItemStack.with(Items.silicon, 2)), "+{0}", period, 1.5f, 8f,
                    ItemStack.with(Items.silicon, 2));
            }
            Rand rand = new Rand(20261223);
            for(int i = 0; i < 12; i++){
                float reload = rand.random(1f, 200f), used = rand.random(0.01f, 1f), multiplier = rand.random(0.1f, 5f);
                call("boosters", StatValues.boosters(reload, used, multiplier, i % 2 == 0, l -> l.temperature <= 0.5f), reload, used, multiplier, i % 2 == 0);
                float period = i == 0 ? 0f : i == 1 ? -1f : i == 2 ? 6000f : i == 3 ? 6100f : rand.random(1f, 10000f);
                call("itemEffMultiplier", StatValues.itemEffMultiplier(item -> item.flammability, period, item -> item.flammability > 0.1f), period, false);
                call("itemEffMultiplier", StatValues.itemEffMultiplier(item -> item.flammability, period, item -> item.cost < 1f, multipliers), period, true);
                call("liquidEffMultiplier", StatValues.liquidEffMultiplier(l -> l.heatCapacity, used, l -> l.temperature <= 0.5f), used);
                float speed = i == 0 ? Float.MAX_VALUE : multiplier;
                call("speedBoosters", StatValues.speedBoosters("{0}x and {0}", used, speed, i % 2 == 0, l -> l.temperature <= 0.5f), "{0}x and {0}", used, speed, i % 2 == 0);
                float boost = i % 3 == 0 ? 0f : multiplier, range = i % 4 == 0 ? 0f : reload;
                ItemStack[] some = ItemStack.with(Items.phaseFabric, i, Items.silicon, 100);
                call("itemBoosters", StatValues.itemBoosters("+{0}", i % 5 == 0 ? -1f : reload, boost, range, some), "+{0}", i % 5 == 0 ? -1f : reload, boost, range, some);
            }

            for(boolean headless : new boolean[]{false, true}){
                Vars.headless = headless;
                call("weapons", StatValues.weapons(tree, weapons), headless);
                call("abilities", StatValues.abilities(Seq.with(new MadeAbility("a", true), new MadeAbility("b", false), new MadeAbility("c", true),
                    new MadeAbility("d", true), new MadeAbility("e", true), new MadeAbility("f", true))), headless);
            }
            Vars.headless = false;
            return calls.toString();
        }

        static UnitType tree;
        static Seq<Weapon> weapons;

        /** The unit and its weapons the "weapons" calls show. */
        static void weapons() throws Exception{
            tree = allocate(UnitType.class);
            Scenario.findField(UnitType.class, "name").set(tree, "trees");
            weapons = new Seq<>();
            for(int i = 0; i < 8; i++){
                MadeWeapon weapon = new MadeWeapon(i == 3 ? "" : "made-" + i);
                weapon.region = i == 4 ? Core.atlas.find("error") : region("made-" + i);
                weapon.flipSprite = i == 1;
                weapon.stats = i != 5;
                weapon.showStatSprite = i != 6;
                if(i == 0) region("made-0-preview");
                weapons.add(weapon);
            }
        }

        /** Two lists of blocks as the game and its map change: [state, map, which blocks are present, the tree after an act]. */
        static String maps() throws Exception{
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            GameState old = Vars.state;
            var oldIndexer = Vars.indexer;
            mindustry.maps.Map[] maps = {null, new mindustry.maps.Map(new StringMap()), new mindustry.maps.Map(new StringMap())};
            int[] present = {1};
            Vars.state = new GameState();
            Vars.indexer = new mindustry.ai.BlockIndexer(){
                @Override
                public boolean isBlockPresent(Block block){
                    return present[0] != 0 && block.id % present[0] == 0;
                }
            };
            Object[][] steps = {{false, 0, 1}, {true, 0, 1}, {true, 1, 1}, {true, 1, 2}, {true, 2, 2}, {true, 1, 0}, {false, 1, 1}};
            Seq<ItemStack> outputs = ItemStack.list(Items.sand, 3, Items.scrap, 1);
            Object[][] lists = {
                {"heat", StatValues.blocks(Attribute.heat, false, 0.3f, true), arg(new Object[]{false, 0.3f, true})},
                {"spores", StatValues.blocks(Attribute.spores, true, 1.7f, false), arg(new Object[]{true, 1.7f, false})},
                {"sand", StatValues.blocks(Attribute.sand, false, 1f, false, false), arg(new Object[]{false, 1f, false, false})},
                {"water", StatValues.blocks(Attribute.water, true, 1f, true, true), arg(new Object[]{true, 1f, true, true})},
                {"sand", StatValues.blocks(Attribute.sand, true, 0.7f, 0.9f, outputs, 77f, true), arg(new Object[]{true, 0.7f, 0.9f, true, 77f, true})},
                {"sand", StatValues.blocks(Attribute.sand, true, -0.4f, 1.3f, outputs, 60f, false, false), arg(new Object[]{true, -0.4f, 1.3f, true, 60f, false, false})},
                {"oil", StatValues.blocks(Attribute.oil, false, 1.1f, 1f, null, 60f, true, true), arg(new Object[]{false, 1.1f, 1f, false, 60f, true, true})},
                {"oil", StatValues.blocks(Attribute.oil, false, 1.1f, 1f, new Seq<>(), 60f, true), arg(new Object[]{false, 1.1f, 1f, false, 60f, true})},
                {"heat", StatValues.blocks(Attribute.heat, false, 0f, 0.35f, outputs, 45f, false), arg(new Object[]{false, 0f, 0.35f, true, 45f, false})},
            };
            for(Object[] list : lists){
                StringJoiner trees = new StringJoiner(", ", "[", "]");
                arc.scene.ui.layout.Table table = null;
                for(Object[] step : steps){
                    Reflect.set(Vars.state, "state", (Boolean)step[0] ? GameState.State.playing : GameState.State.menu);
                    Vars.state.map = maps[(Integer)step[1]];
                    present[0] = (Integer)step[2];
                    if(table == null) table = table((StatValue)list[1]);
                    else table.act(0f);
                    trees.add("[" + step[0] + ", " + step[1] + ", " + step[2] + ", " + quote(tree(table)) + "]");
                }
                // A table that is made while the game runs.
                Reflect.set(Vars.state, "state", GameState.State.playing);
                present[0] = 3;
                trees.add("[true, 1, 3, " + quote(tree(table((StatValue)list[1]))) + "]");
                out.add("[" + quote((String)list[0]) + ", " + list[2] + ", " + trees + "]");
            }
            Vars.state = old;
            Vars.indexer = oldIndexer;
            return out.toString();
        }

        static final String[] FLOATS = {"damage", "splashDamage", "splashDamageRadius", "buildingDamageMultiplier", "shieldDamageMultiplier",
            "rangeChange", "ammoMultiplier", "reloadMultiplier", "knockback", "healPercent", "healAmount", "homingPower", "lightningDamage",
            "armorMultiplier", "blockArmorMultiplier", "maxDamageFraction", "suppressionRange", "suppressionDuration", "statusChance",
            "statusDuration", "bulletInterval", "statLiquidConsumed"};
        static final String[] LASER = {"length", "lightningSpacing"};
        static final String[] EMP = {"radius", "timeIncrease", "timeDuration", "powerDamageScl", "powerSclDecrease", "unitDamageScl"};
        static final String[] INTS = {"pierceCap", "incendAmount", "lightning", "lightningLength", "lightningLengthRand", "fragBullets", "intervalBullets"};
        static final String[] BOOLS = {"collides", "displayAmmoMultiplier", "pierce", "pierceArmor", "targetMissiles", "targetBlocks", "showStats"};

        /** Sets the bullet's fields, most of them a third of the time, and says what it set. */
        static mindustry.entities.bullet.BulletType bullet(Rand rand, int depth, StringBuilder said) throws Exception{
            int kind = rand.random(4);
            var made = kind == 0 ? new mindustry.entities.bullet.LaserBulletType() : kind == 1 ? new mindustry.entities.bullet.EmpBulletType() :
                kind == 2 ? new mindustry.entities.bullet.ContinuousLaserBulletType() : new mindustry.entities.bullet.BulletType();
            said.append("{\"class\": ").append(quote(made.getClass().getSimpleName())).append(", \"fields\": {");
            StringJoiner fields = new StringJoiner(", ");
            Seq<String> floats = Seq.with(FLOATS);
            if(kind == 0) floats.addAll(LASER);
            if(kind == 1) floats.addAll(EMP);
            for(String name : floats){
                if(!rand.chance(0.35f)) continue;
                float value = name.endsWith("Multiplier") || name.endsWith("Scl") || name.endsWith("Decrease") || name.endsWith("Increase") || name.endsWith("Chance") || name.endsWith("Fraction") ?
                    new float[]{0f, 1f, 1.5f, 0.29f, -0.35f, rand.random(-2f, 3f), rand.random(0f, 1f)}[rand.random(6)] :
                    new float[]{0f, 1f, 0.01f, 60f, 37.5f, rand.random(0f, 500f), rand.random(-5f, 1f)}[rand.random(6)];
                if(name.equals("bulletInterval")) value = Math.abs(value) + 1f;
                if(name.equals("lightningSpacing") && value > 1f) value += 5f;
                Scenario.findField(made.getClass(), name).setFloat(made, value);
                fields.add(quote(name) + ": [\"f\", " + bits(value) + "]");
            }
            for(String name : INTS){
                if(!rand.chance(0.35f)) continue;
                int value = rand.random(-1, 12);
                Scenario.findField(made.getClass(), name).setInt(made, value);
                fields.add(quote(name) + ": " + value);
            }
            for(String name : BOOLS){
                if(!rand.chance(0.35f)) continue;
                boolean value = rand.chance(0.5f);
                Scenario.findField(made.getClass(), name).setBoolean(made, value);
                fields.add(quote(name) + ": " + value);
            }
            if(kind == 1 && rand.chance(0.5f)){
                ((mindustry.entities.bullet.EmpBulletType)made).hitUnits = false;
                fields.add("\"hitUnits\": false");
            }
            said.append(fields).append("}");
            if(rand.chance(0.4f)){
                made.status = content.statusEffects().get(rand.random(content.statusEffects().size - 1));
                said.append(", \"status\": ").append(quote(made.status.name));
            }
            if(depth < 2){
                if(rand.chance(0.25f)){
                    said.append(", \"intervalBullet\": ");
                    made.intervalBullet = bullet(rand, depth + 1, said);
                }
                if(rand.chance(0.25f)){
                    said.append(", \"fragBullet\": ");
                    made.fragBullet = bullet(rand, depth + 1, said);
                }
                if(rand.chance(0.25f)){
                    made.spawnBullets = new Seq<>();
                    said.append(", \"spawnBullets\": [");
                    int count = rand.random(3);
                    for(int i = 0; i < count; i++){
                        said.append(i > 0 ? ", " : "");
                        made.spawnBullets.add(bullet(rand, depth + 1, said));
                    }
                    said.append("]");
                }
                if(rand.chance(0.1f)){
                    // A unit with no weapon, or with one whose bullet is shown in its place.
                    made.spawnUnit = allocate(UnitType.class);
                    made.spawnUnit.weapons = new Seq<>();
                    said.append(", \"spawnUnit\": ");
                    if(rand.chance(0.7f)){
                        Weapon weapon = new Weapon("spawned");
                        weapon.bullet = bullet(rand, depth + 1, said);
                        made.spawnUnit.weapons.add(weapon);
                    }else{
                        said.append("false");
                    }
                }
            }
            said.append("}");
            return made;
        }

        static void buttons(arc.scene.Element e, Seq<arc.scene.ui.ImageButton> into){
            if(e instanceof arc.scene.ui.ImageButton) into.add((arc.scene.ui.ImageButton)e);
            else if(e instanceof arc.scene.Group) for(var child : ((arc.scene.Group)e).getChildren()) buttons(child, into);
        }

        /** What a table shows once its buttons, but for every nth, are clicked. */
        static String clicked(arc.scene.ui.layout.Table table, int nth) throws Exception{
            Seq<arc.scene.ui.ImageButton> buttons = new Seq<>();
            buttons(table, buttons);
            if(buttons.isEmpty()) return "null";
            for(int i = 0; i < buttons.size; i++) if(i % nth != nth - 1) buttons.get(i).fireClick();
            table.act(0f);
            return quote(tree(table));
        }

        /** Every overload of ammo in turn, of one to three contents each with a bullet. */
        static String bullets() throws Exception{
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            Rand rand = new Rand(1606);
            UnlockableContent[] keys = {Items.copper, Items.graphite, Liquids.water, UnitTypes.dagger, Blocks.duo, Blocks.wave, Blocks.lancer, Blocks.router};
            for(int i = 0; i < 200; i++){
                ObjectMap<UnlockableContent, mindustry.entities.bullet.BulletType> map = new ObjectMap<>();
                StringBuilder said = new StringBuilder();
                int count = rand.random(1, 3);
                for(int j = 0; j < count; j++){
                    UnlockableContent key = keys[rand.random(keys.length - 1)];
                    // Two of one id would come in the order of their hashes.
                    boolean same = false;
                    for(UnlockableContent other : map.keys()) same |= other.id == key.id;
                    if(same) continue;
                    said.append(said.length() > 0 ? ", " : "").append("[").append(quote(key.name)).append(", ");
                    map.put(key, bullet(rand, 0, said));
                    said.append("]");
                }
                Vars.headless = i % 11 == 0;
                boolean show = rand.chance(0.5f), nested = rand.chance(0.3f);
                StatValue value;
                String args;
                switch(i % 6){
                    case 0: value = StatValues.ammo(map); args = "[]"; break;
                    case 1: value = StatValues.ammo(map, show); args = "[" + show + "]"; break;
                    case 2: value = StatValues.ammo(map, "trees"); args = "[\"trees\"]"; break;
                    case 3: value = StatValues.ammo(map, show, "trees"); args = "[" + show + ", \"trees\"]"; break;
                    case 4: value = StatValues.ammo(map, nested, show); args = "[" + nested + ", " + show + "]"; break;
                    default: value = StatValues.ammo(map, nested, show, "trees"); args = "[" + nested + ", " + show + ", \"trees\"]";
                }
                var table = table(value);
                out.add("[[" + said + "], " + args + ", " + Vars.headless + ", " + quote(tree(table)) + (i % 4 == 0 ? ", " + clicked(table, 1000) + ", " + clicked(table, 2) : "") + "]");
            }
            Vars.headless = false;
            // An EMP's figures, all of them at once.
            for(int i = 0; i < 12; i++){
                var emp = new mindustry.entities.bullet.EmpBulletType();
                StringJoiner fields = new StringJoiner(", ");
                for(String name : EMP){
                    float value = name.equals("radius") || name.equals("timeDuration") ? rand.random(1f, 1000f) : name.equals("timeIncrease") ? rand.random(1f, 3f) : rand.random(0f, 2f);
                    Scenario.findField(emp.getClass(), name).setFloat(emp, value);
                    fields.add(quote(name) + ": [\"f\", " + bits(value) + "]");
                }
                out.add("[[[\"copper\", {\"class\": \"EmpBulletType\", \"fields\": {" + fields + "}}]], [], false, "
                    + quote(tree(table(StatValues.ammo(ObjectMap.of(Items.copper, emp))))) + "]");
            }
            return out.toString();
        }

        static String write() throws Exception{
            I18NBundle old = Core.bundle;
            GameState oldState = Vars.state;
            var oldIndexer = Vars.indexer;
            Vars.state = new GameState();
            Vars.indexer = new mindustry.ai.BlockIndexer(){
                @Override
                public boolean isBlockPresent(Block block){
                    return false;
                }
            };
            setup();
            Vars.headless = false;
            try{
                StringBuilder out = new StringBuilder("{\"texts\": ");
                StringJoiner texts = new StringJoiner(", ", "[", "]"), formats = new StringJoiner(", ", "[", "]");
                for(String text : TEXTS) texts.add(quote(text));
                for(String[] format : FORMATS) formats.add("[" + quote(format[0]) + ", " + quote(pattern(format)) + "]");
                out.append(texts).append(",\n\"formats\": ").append(formats);
                StringJoiner amounts = new StringJoiner(", ", "[", "]");
                Rand rand = new Rand(57);
                LongSeq longs = LongSeq.with(0, 999, -999, 1000, -1500, 9999, 10000, -12999, 999999, 1000000, 999999999, 1000000000, Integer.MIN_VALUE,
                    1234567890123L, Long.MAX_VALUE, Long.MIN_VALUE);
                for(int i = 0; i < 60; i++) longs.add((long)(Math.pow(10, rand.random(2f, 12f))) * (i % 2 == 0 ? 1 : -1));
                for(int i = 0; i < longs.size; i++) amounts.add("[" + quote(longs.get(i) + "") + ", " + quote(UI.formatAmount(longs.get(i))) + "]");
                out.append(",\n\"amounts\": ").append(amounts);
                out.append(",\n\"heats\": ").append(heats());
                out.append(",\n\"lights\": ").append(lights());
                out.append(",\n\"bare\": ").append(bare());
                out.append(",\n\"content\": ").append(contents());
                weapons();
                out.append(",\n\"calls\": ").append(values());
                out.append(",\n\"maps\": ").append(maps());
                out.append(",\n\"bullets\": ").append(bullets());
                return out.append("\n}\n").toString();
            }finally{
                Vars.headless = true;
                Vars.state = oldState;
                Vars.indexer = oldIndexer;
                Core.bundle = old;
                Core.atlas = null;
                Core.scene = null;
            }
        }
    }
}

// Rodustry: original file (GPL-3.0).
// The saves lane's vectors for its second reading of world/: what no other vector reached. Item counts by a
// multiplier, sums and flow rates that a float rounds, a processor whose links lost their building or whose config is
// broken, the configs that a power node sends, the icons of a DrawBlockParts, and drawers at the ticks where their
// phase wraps. Written to RODUSTRY_OUT/vectors/saves-reading.json for tests/core/world/SecondReading.spec.luau. Run it
// with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/Vectors.java tools/extract/VectorsView.java \
//     tools/extract/VectorsSystems.java tools/extract/VectorsSavesReading.java
package rodustry;

import arc.*;
import arc.func.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.io.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.logic.*;
import mindustry.world.blocks.logic.LogicBlock.*;
import mindustry.world.blocks.units.UnitFactory.*;
import mindustry.world.consumers.*;
import mindustry.world.draw.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.util.StringJoiner;
import java.util.zip.*;

import static rodustry.VectorsSystems.*;

public class VectorsSavesReading{
    static String b(float x){
        return "" + Float.floatToIntBits(x);
    }

    /** The fewest of an item that has(stacks, multiplier) takes, by the multiplier and the stack's amount. */
    static String has(){
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        for(float multiplier : new float[]{0f, 0.1f, 0.35f, 0.45f, 0.5f, 0.65f, 0.7f, 0.9f, 0.95f, 1f, 1.15f, 1.3f, 1.9f, 2.1f, 2.3f}){
            StringJoiner fewest = new StringJoiner(", ", "[", "]");
            StringJoiner none = new StringJoiner(", ", "[", "]");
            for(int amount = 1; amount <= 60; amount++){
                ItemStack[] stacks = {new ItemStack(Items.silicon, amount)};
                ItemModule items = new ItemModule();
                while(!items.has(stacks, multiplier)) items.add(Items.silicon, 1);
                fewest.add("" + items.get(Items.silicon));
                none.add("" + ItemModule.empty.has(stacks, multiplier));
            }
            out.add("{\"multiplier\": " + b(multiplier) + ", \"fewest\": " + fewest + ", \"empty\": " + none + "}");
        }
        return out.toString();
    }

    /** How efficient an air factory that builds a flare is, by the silicon it has, when units cost 0.7 of what they do. */
    static String factory(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        float cost = Vars.state.rules.unitCostMultiplier;
        Vars.state.rules.unitCostMultiplier = 0.7f;
        UnitFactoryBuild build = (UnitFactoryBuild)Blocks.airFactory.newBuilding().create(Blocks.airFactory, Team.sharded);
        build.currentPlan = 0;
        Consume consume = Structs.find(Blocks.airFactory.consumers, c -> c instanceof ConsumeItemDynamic);
        for(int i = 0; i <= 16; i++){
            out.add(b(consume.efficiency(build)));
            build.items.add(Items.silicon, 1);
        }
        Vars.state.rules.unitCostMultiplier = cost;
        return out.toString();
    }

    /** ItemModule.sum of how flammable what it holds is. */
    static String sums(){
        Rand rand = new Rand(9);
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        for(int i = 0; i < 40; i++){
            ItemModule items = new ItemModule();
            if(i == 0){
                items.add(Items.coal, 1);
                items.add(Items.sporePod, 1);
                items.add(Items.pyratite, 1);
            }else{
                for(Item item : Vars.content.items()) if(rand.chance(0.6)) items.add(item, rand.random(1, 300));
            }
            StringJoiner held = new StringJoiner(", ", "[", "]");
            for(Item item : Vars.content.items()) held.add("" + items.get(item));
            out.add("{\"items\": " + held + ", \"sum\": " + b(items.sum((item, amount) -> item.flammability * amount)) + "}");
        }
        return out.toString();
    }

    /** The rates that a module shows, tick by tick, as so much flows in at each. */
    static String flows(){
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        Time.time = 1000f;
        for(float amount : new float[]{22.2f, 7.77f, 0.13f, 100.3f}){
            LiquidModule liquids = new LiquidModule();
            StringJoiner rates = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < 12; i++){
                Time.time += 20f;
                liquids.updateFlow();
                rates.add(b(liquids.getFlowRate(Liquids.water)));
                liquids.handleFlow(Liquids.water, amount);
            }
            liquids.stopFlow();
            out.add("{\"liquid\": " + b(amount) + ", \"rates\": " + rates + "}");
        }
        for(int[] amounts : new int[][]{{43, 43, 44}, {520, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, {7}, {1, 2}}){
            ItemModule items = new ItemModule();
            StringJoiner rates = new StringJoiner(", ", "[", "]"), each = new StringJoiner(", ", "[", "]");
            for(int a : amounts) each.add("" + a);
            for(int i = 0; i < 24; i++){
                Time.time += 20f;
                items.updateFlow();
                rates.add(b(items.getFlowRate(Items.copper)));
                items.handleFlow(Items.copper, amounts[i % amounts.length]);
            }
            items.stopFlow();
            out.add("{\"items\": " + each + ", \"rates\": " + rates + "}");
        }
        return out.toString();
    }

    static Building place(Block block, int x, int y){
        Tile tile = Vars.world.tile(x, y);
        tile.setBlock(block, Team.sharded, 0);
        return tile.build;
    }

    static void plains(){
        Groups.clear();
        Vars.world.loadGenerator(30, 30, tiles -> {
            for(int x = 0; x < 30; x++) for(int y = 0; y < 30; y++) tiles.set(x, y, new Tile(x, y, Blocks.stone, Blocks.air, Blocks.air));
        });
    }

    static String links(LogicBuild build){
        StringJoiner links = new StringJoiner(", ", "[", "]");
        for(Building link : build.executor.links) links.add(link == null ? "false" : "" + link.pos());
        StringJoiner got = new StringJoiner(", ", "[", "]");
        for(int i = -1; i <= build.executor.links.length; i++){
            mindustry.logic.LVar at = new mindustry.logic.LVar("at"), to = new mindustry.logic.LVar("to");
            at.setnum(i);
            build.read(at, to);
            got.add(to.objval instanceof Building link ? "" + link.pos() : "false");
        }
        return "{\"links\": " + links + ", \"got\": " + got + ", \"ids\": " + build.executor.linkIds.size
            + ", \"count\": " + (int)build.linksVar.numval + "}";
    }

    /** A processor linked to three buildings, whose links change between the loss of one and its next update. */
    static String lost(){
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        int[][] at = {{12, 10}, {10, 12}, {8, 10}, {10, 8}};
        for(int gone = 0; gone < 3; gone++){
            for(int then = 0; then < 4; then++){
                if(then == gone) continue;
                plains();
                LogicBuild build = (LogicBuild)place(Blocks.microProcessor, 10, 10);
                for(int[] a : at) place(Blocks.router, a[0], a[1]);
                build.updateCode("print \"a\"");
                for(int i = 0; i < 3; i++) build.configured(null, Point2.pack(at[i][0], at[i][1]));
                build.updateTile();
                String before = links(build);
                Vars.world.tile(at[gone][0], at[gone][1]).remove();
                build.configured(null, Point2.pack(at[then][0], at[then][1]));
                String after = links(build);
                build.updateTile();
                out.add("{\"gone\": " + gone + ", \"then\": " + then + ", \"before\": " + before + ", \"after\": " + after + ", \"next\": " + links(build) + "}");
            }
        }
        return out.toString();
    }

    static byte[] config(int length, byte[] code, int links) throws IOException{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        DataOutputStream stream = new DataOutputStream(new DeflaterOutputStream(bytes));
        stream.write(1);
        stream.writeInt(length);
        stream.write(code);
        stream.writeInt(links);
        for(int i = 0; i < links; i++){
            stream.writeUTF("router" + (i + 1));
            stream.writeShort(2);
            stream.writeShort(i);
        }
        stream.close();
        return bytes.toByteArray();
    }

    /** What a processor makes of code that isn't UTF-8, and what it sends on. */
    static String codes() throws IOException{
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        int[][] codes = {
            {'p', 'r', 'i', 'n', 't', ' ', '"', 0xff, '"'}, {'#', ' ', 0xc3, 0x28, '\n', 'e', 'n', 'd'}, {'#', 0xe2, 0x82}, {'#', 0xed, 0xa0, 0x80, 'x'},
            {'#', 0xf0, 0x9f, 0x98, 0x80}, {'#', 0xc3, 0xa9}, {'#', 0x80, 0x80}, {'#', 0xc0, 0x80, '\n'}};
        for(int[] code : codes){
            byte[] bytes = new byte[code.length];
            for(int i = 0; i < bytes.length; i++) bytes[i] = (byte)code[i];
            plains();
            LogicBuild build = (LogicBuild)place(Blocks.microProcessor, 10, 10);
            byte[] config = config(bytes.length, bytes, 0);
            build.configured(null, config);
            out.add("{\"config\": " + quote(hex(config)) + ", \"code\": " + quote(hex(build.code.getBytes(StandardCharsets.UTF_8))) + "}");
        }
        return out.toString();
    }

    /** What pointConfig gives or throws: a config that is cut short stays as it is, and any other error goes on. */
    static String points() throws IOException{
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        byte[] code = "end".getBytes(StandardCharsets.UTF_8);
        byte[] good = config(3, code, 2);
        byte[][] configs = {good, config(-1, code, 0), config(-5000, code, 1), config(5, code, 0), config(1024 * 100 + 1, code, 0), config(300, code, 0), java.util.Arrays.copyOf(good, 9), {1, 2, 3}, {}};
        for(int i = 0; i <= configs.length; i++){
            boolean throwing = i == configs.length;
            byte[] config = throwing ? good : configs[i];
            String result;
            try{
                Object made = Blocks.microProcessor.pointConfig(config, p -> {
                    if(throwing) throw new IllegalStateException("the transformer's own");
                    p.set(-p.y, p.x);
                });
                result = made == config ? "\"same\"" : "\"made\"";
            }catch(RuntimeException e){
                result = "\"throws\"";
            }
            out.add("{\"config\": " + quote(hex(config)) + ", \"throwing\": " + throwing + ", \"result\": " + result + "}");
        }
        return out.toString();
    }

    /** What a power node is set to when it's tapped twice, with links and with none, and the bytes that are sent. */
    static String taps(){
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        Seq<Object> told = new Seq<>();
        Cons<ConfigEvent> listener = e -> told.add(e.value);
        Events.on(ConfigEvent.class, listener);
        for(int near = 0; near < 2; near++){
            plains();
            Building node = place(Blocks.powerNode, 10, 10);
            if(near == 1) place(Blocks.battery, 13, 10);
            node.power.links.clear();
            for(int i = 0; i < 3; i++){
                told.clear();
                node.onConfigureBuildTapped(node);
                ByteArrayOutputStream bytes = new ByteArrayOutputStream();
                TypeIO.writeObject(new Writes(new DataOutputStream(bytes)), told.first());
                out.add("{\"near\": " + near + ", \"bytes\": " + quote(hex(bytes.toByteArray())) + ", \"links\": " + node.power.links.size + "}");
            }
        }
        Events.remove(ConfigEvent.class, listener);
        return out.toString();
    }

    static String names(TextureRegion[] regions){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(TextureRegion region : regions) out.add(quote(VectorsView.name(region)));
        return out.toString();
    }

    /** What a drawer with parts gives for icons, alone and beside another, with its preview and without. */
    static String icons(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(String name : new String[]{"reading-none", "reading-some"}){
            Block block = new Block(name);
            DrawBlock parts = new DrawBlockParts();
            DrawMulti both = new DrawMulti(new DrawRegion("-top"), new DrawBlockParts());
            parts.load(block);
            both.load(block);
            out.add("{\"block\": " + quote(name) + ", \"alone\": " + names(parts.icons(block)) + ", \"beside\": " + names(both.icons(block)) + "}");
        }
        return out.toString();
    }

    /**
     * The first seed whose particles have one that wraps as a float and not as a double: a phase, random up to range and
     * plus base, that is a whole number of turns. Each particle takes before numbers ahead of its phase and after behind.
     */
    static int wraps(Intf<Integer> seeds, float base, float range, float turn, int particles, int before, int after){
        Rand rand = new Rand();
        for(int i = 1; i < 2000000; i++){
            rand.setSeed(seeds.get(i));
            for(int p = 0; p < particles; p++){
                for(int n = 0; n < before; n++) rand.random(1f);
                float random = rand.random(range);
                for(int n = 0; n < after; n++) rand.random(1f);
                if((random + base) % turn == 0f && ((double)random + (double)base) % turn > turn / 2) return i;
            }
        }
        throw new IllegalStateException("no seed wraps");
    }

    /** VectorsView.drawerCase, at a time and with an id and a tile of the case's own. */
    static String drawer(DrawBlock drawer, float time, int id, int x, int y) throws Exception{
        Block block = Blocks.siliconSmelter;
        drawer.load(block);
        Time.time = time;
        StringBuilder out = new StringBuilder();
        Building b = VectorsView.building(block, out);
        String made = out.toString().replace("\"id\": " + b.id + ",", "\"id\": " + id + ",").replace("\"pos\": " + b.pos() + ",", "\"pos\": " + Point2.pack(x, y) + ",");
        b.id = id;
        b.tile = new Tile(x, y);
        out = new StringBuilder("{\"class\": \"" + drawer.getClass().getSimpleName() + "\", \"case\": {" + made + ", \"time\": " + time + ", \"seed\": 1");
        Mathf.rand.setSeed(1);
        Draw.z(30f);
        out.append(",\n\"drawn\": ").append(VectorsView.drawn(() -> drawer.draw(b)));
        out.append(", \"z\": ").append(VectorsView.f(Draw.z()));
        Draw.reset();
        out.append(",\n\"lights\": ").append(VectorsView.drawn(() -> {
            drawer.drawLight(b);
            VectorsView.lights();
        }));
        BuildPlan plan = new BuildPlan(3, 4, 0, block);
        out.append(",\n\"plan\": [3, 4, 0, ").append(VectorsView.drawn(() -> drawer.drawPlan(block, plan, null))).append("]}}");
        Draw.reset();
        return out.toString();
    }

    static String drawers() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        for(float time : new float[]{224f, 225f, 160f, 0f}) out.add(drawer(new DrawCircles(), time, 1, 0, 0));
        float time = 86400f;
        Intf<Integer> ids = i -> i;
        DrawArcSmelt smelt = new DrawArcSmelt();
        out.add(drawer(smelt, time, wraps(ids, time / smelt.particleLife, 1f, 1f, smelt.particles, 0, 1), 0, 0));
        DrawParticles particles = new DrawParticles();
        out.add(drawer(particles, time, wraps(ids, time / particles.particleLife, 2f, 1f, particles.particles, 0, 1), 0, 0));
        DrawSoftParticles soft = new DrawSoftParticles();
        out.add(drawer(soft, time, wraps(ids, time / soft.particleLife, 1f, 1f, soft.particles, 0, 2), 0, 0));
        DrawBubbles bubbles = new DrawBubbles(arc.graphics.Color.valueOf("7457ce"));
        out.add(drawer(bubbles, time, wraps(ids, time / bubbles.timeScl, bubbles.recurrence, bubbles.recurrence, bubbles.amount, 2, 0), 0, 0));
        DrawCultivator cultivator = new DrawCultivator();
        int at = wraps(i -> Point2.pack(i % 1000, i / 1000), time / cultivator.timeScl, cultivator.recurrence, cultivator.recurrence, cultivator.bubbles, 2, 0);
        out.add(drawer(cultivator, time, 1, at % 1000, at / 1000));
        return out.toString();
    }

    /** What a reinforced bridge conduit draws with so little in it. */
    static String bridges() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        Block block = Blocks.reinforcedBridgeConduit;
        block.load();
        Vars.renderer.fluidFrames = new TextureRegion[2][Liquid.animationFrames];
        for(int i = 0; i < 2; i++) java.util.Arrays.fill(Vars.renderer.fluidFrames[i], Core.atlas.find(i == 0 ? "plain" : "wide"));
        Time.time = 0f;
        for(float amount : new float[]{0f, Math.nextDown(0.001f), 0.001f, Math.nextUp(0.001f), 5f}){
            Building build = block.newBuilding().create(block, Team.sharded);
            build.tile = new Tile(3, 4);
            build.set(24f, 32f);
            build.liquids.set(Liquids.water, amount);
            Draw.z(30f);
            out.add("{\"amount\": " + b(amount) + ", \"drawn\": " + VectorsView.drawn(build::draw) + "}");
            Draw.reset();
        }
        return out.toString();
    }

    @Test
    public void write() throws Exception{
        String folder = System.getenv("RODUSTRY_OUT");
        if(folder == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = java.nio.file.Paths.get(folder, "vectors");
        java.nio.file.Files.createDirectories(dir);
        String made = boot(() -> {
            StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
            out.add("\"has\": " + has());
            out.add("\"factory\": " + factory());
            out.add("\"sums\": " + sums());
            out.add("\"flows\": " + flows());
            out.add("\"lost\": " + lost());
            out.add("\"codes\": " + codes());
            out.add("\"points\": " + points());
            out.add("\"taps\": " + taps());
            // From here on, what draws.
            VectorsView.setup();
            VectorsView.renderer();
            for(String name : new String[]{"reading-some-preview", "reading-some-top", "reading-none-top"})
                Core.atlas.addRegion(name, new VectorsView.Tex(name, 32, 32), 0, 0, 32, 32);
            out.add("\"icons\": " + icons());
            out.add("\"drawers\": " + drawers());
            out.add("\"bridges\": " + bridges());
            return out.toString();
        });
        java.nio.file.Files.write(dir.resolve("saves-reading.json"), made.getBytes(StandardCharsets.UTF_8));
    }
}

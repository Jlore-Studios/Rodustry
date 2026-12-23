// Rodustry: original file (GPL-3.0).
// What the liquids lane's blocks draw (docs/LANES.md), written to RODUSTRY_OUT/vectors/liquids-draws.json: by VectorsView's
// batch, renderer and sprites, and VectorsLiquids' JSON. A class of its own, since the game VectorsLiquids starts goes on
// moving the clock in its process. Run it with both:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsLiquidsDraws.java tools/extract/VectorsLiquids.java tools/extract/VectorsView.java
//
// What a case is given is written as floats' bits, and what is drawn as VectorsView writes it.
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.liquid.*;
import mindustry.world.blocks.production.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsLiquidsDraws{
    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        VectorsView.withContent(() -> {
            VectorsView.sprites();
            java.nio.file.Files.write(dir.resolve("liquids-draws.json"), draws().getBytes(StandardCharsets.UTF_8));
        });
    }

    /** What a job draws, and then a sprite that shows the color, the scale and the layer it leaves. */
    static String drawn(VectorsView.Job job) throws Exception{
        Draw.reset();
        Draw.z(30f);
        String out = VectorsView.drawn(() -> {
            job.run();
            Draw.rect(Core.atlas.find("router"), 1f, 2f);
        });
        Draw.reset();
        Draw.scl();
        return out;
    }

    /** An empty world of 16 by 16, whose floors are one of these at random. Its tiles tell nobody when they change. */
    static List<String> world(Rand rand, Block... floors) throws Exception{
        // As in a map's making, so that no tile tells the indexer of itself.
        Vars.world.setGenerating(true);
        Vars.world.resize(16, 16);
        List<String> out = new ArrayList<>();
        for(int i = 0; i < 256; i++){
            Block floor = floors[rand.random(floors.length - 1)];
            Vars.world.tiles.seti(i, new Tile(i % 16, i / 16, floor, Blocks.air, Blocks.air));
            out.add(VectorsLiquids.json(floor.name));
        }
        return out;
    }

    static String plans(Seq<BuildPlan> plans){
        List<String> out = new ArrayList<>();
        for(BuildPlan p : plans){
            out.add(p.config instanceof arc.math.geom.Point2 c ? VectorsLiquids.row(p.x, p.y, p.rotation, p.block.name, c.x, c.y) : VectorsLiquids.row(p.x, p.y, p.rotation, p.block.name));
        }
        return out.toString();
    }

    static String draws() throws Exception{
        Rand rand = new Rand(VectorsLiquids.seed + 2);
        Seq<Liquid> liquids = Vars.content.liquids();
        // BlockRenderer.cracks, which it finds as the client loads.
        BlockRenderer blocks = (BlockRenderer)VectorsView.unsafe(BlockRenderer.class);
        blocks.cracks = new TextureRegion[BlockRenderer.maxCrackSize][BlockRenderer.crackRegions];
        for(int size = 1; size <= BlockRenderer.maxCrackSize; size++){
            for(int i = 0; i < BlockRenderer.crackRegions; i++) blocks.cracks[size - 1][i] = Core.atlas.find("cracks-" + size + "-" + i);
        }
        VectorsView.set(Vars.renderer, "blocks", blocks);

        LiquidBlock base = new LiquidBlock("rodustry-liquid");
        base.bottomRegion = Core.atlas.find("liquid-tank-bottom");
        base.liquidRegion = Core.atlas.find("mechanical-pump-liquid");
        base.topRegion = Core.atlas.find("liquid-router");
        base.liquidCapacity = 10f;
        Seq<Block> all = Vars.content.blocks().select(b -> b instanceof LiquidBlock);
        for(Block block : all) if(block != base){
            block.loadIcon();
            block.load();
        }

        List<String> builds = new ArrayList<>();
        for(Block block : all){
            for(int n = 0; n < (block instanceof Conduit ? 40 : 30); n++){
                if(block == base) block.rotate = n % 2 == 0;
                int size = block.size;
                // Cracks, which these draw as part of themselves, come in seven sizes.
                if(block instanceof SolidPump && n % 2 == 0) block.size = n % 3 == 0 ? rand.random(1, 6) : n % 3 + 6;
                Building b = block.newBuilding();
                b.create(block, Team.sharded);
                b.tile = new Tile(rand.random(0, 200), rand.random(0, 200));
                b.x = rand.random(-40, 40) * 4f;
                b.y = rand.random(-40, 40) * 4f;
                b.rotation = block.rotate ? rand.random(0, 3) : 0;
                // Near an edge between two cracks too.
                b.health = rand.chance(0.2) ? b.maxHealth : rand.chance(0.1) ? 0f : rand.chance(0.3) ? b.maxHealth * rand.random(0, 8) / 8f : rand.random(0f, b.maxHealth);
                Liquid liquid = block instanceof SolidPump p ? p.result : liquids.random(rand);
                float amount = rand.chance(0.15) ? 0f : rand.chance(0.15) ? VectorsLiquids.beside(rand, 0.001f) : rand.chance(0.15) ? rand.random(0.002f, 1f) : rand.random(0f, block.liquidCapacity);
                if(b.liquids != null) b.liquids.add(liquid, amount);
                Time.time = rand.random(0f, 2000f);
                List<Object> own = new ArrayList<>();
                if(b instanceof Conduit.ConduitBuild c){
                    c.smoothLiquid = rand.chance(0.1) ? 0f : rand.random(1f);
                    c.blendbits = rand.random(0, 4);
                    c.xscl = rand.chance(0.5) ? 1 : -1;
                    c.yscl = rand.chance(0.5) ? 1 : -1;
                    c.blending = rand.random(0, 15);
                    c.capped = rand.chance(0.5);
                    c.backCapped = rand.chance(0.5);
                    ((Conduit)block).padCorners = rand.chance(0.8);
                    own.addAll(Arrays.asList("smoothLiquid", c.smoothLiquid, "blendbits", c.blendbits, "xscl", c.xscl, "yscl", c.yscl,
                        "blending", c.blending, "capped", c.capped, "backCapped", c.backCapped));
                }
                if(b instanceof Pump.PumpBuild p){
                    p.liquidDrop = rand.chance(0.2) ? null : liquid;
                    own.addAll(Arrays.asList("liquidDrop", VectorsLiquids.liquidId(p.liquidDrop)));
                }
                if(b instanceof SolidPump.SolidPumpBuild p){
                    p.pumpTime = rand.random(0f, 900f);
                    own.addAll(Arrays.asList("pumpTime", p.pumpTime));
                }
                builds.add(VectorsLiquids.object("block", block.name, "rotate", block.rotate, "size", block.size, "pad", block instanceof Conduit c && c.padCorners,
                    "at", VectorsLiquids.row((int)b.tile.x, (int)b.tile.y, b.x, b.y, b.rotation), "health", b.health, "time", Time.time,
                    "liquid", (int)liquid.id, "amount", amount, "own", VectorsLiquids.object(own.toArray()),
                    "draw", drawn(b::draw), "cached", block instanceof Conduit ? drawn(b::drawCached) : "[]"));
                if(block instanceof Conduit c) c.padCorners = true;
                block.size = size;
            }
        }

        // A conduit's plan, by the plans around it.
        world(rand, Blocks.stone);
        Block[] around = {Blocks.conduit, Blocks.pulseConduit, Blocks.platedConduit, Blocks.reinforcedConduit, Blocks.liquidRouter, Blocks.liquidJunction, Blocks.liquidTank, Blocks.bridgeConduit, Blocks.conveyor};
        List<String> planned = new ArrayList<>();
        for(Block block : all.select(b -> b instanceof Conduit)){
            for(int n = 0; n < 40; n++){
                // At times outside the world, where nothing is drawn.
                BuildPlan plan = new BuildPlan(n % 10 == 9 ? 20 : rand.random(3, 12), rand.random(3, 12), rand.random(0, 3), block);
                Seq<BuildPlan> list = new Seq<>();
                list.add(plan);
                for(int i = 0, count = rand.random(1, 7); i < count; i++){
                    list.add(new BuildPlan(plan.x + rand.random(-1, 1), plan.y + rand.random(-1, 1), rand.random(0, 3), around[rand.random(around.length - 1)]));
                    if(list.peek().x == plan.x && list.peek().y == plan.y) list.pop();
                }
                float alpha = rand.random(0.1f, 1f);
                // As the plans of a player are found by a tree, those of a selection in a list, and a list alone finds none.
                String by = n % 5 == 0 ? "none" : n % 2 == 0 ? "tree" : "list";
                arc.math.geom.QuadTree<BuildPlan> tree = new arc.math.geom.QuadTree<>(new arc.math.geom.Rect(0f, 0f, 128f, 128f));
                if(by.equals("tree")) list.each(tree::insert);
                Eachable<BuildPlan> from = by.equals("none") ? list : by.equals("tree") ? new mindustry.input.InputHandler.QueryEachable(tree) : new mindustry.input.InputHandler.QueryEachable(null, new Seq<BuildPlan>(), list);
                planned.add(VectorsLiquids.object("plans", plans(list), "by", by, "alpha", alpha, "draw", drawn(() -> {
                    Draw.alpha(alpha);
                    block.drawPlanRegion(plan, from);
                })));
            }
        }

        // The plan that a square of tiles finds, in a tree and then in lists.
        List<String> finds = new ArrayList<>();
        Block[] sizes = {Blocks.conduit, Blocks.liquidContainer, Blocks.liquidTank, Blocks.mechanicalPump, Blocks.rotaryPump};
        for(int n = 0; n < 80; n++){
            Seq<BuildPlan> list = new Seq<>(), other = new Seq<>();
            for(int i = 0; i < 12; i++) (i < 10 ? list : other).add(new BuildPlan(rand.random(1, 14), rand.random(1, 14), 0, sizes[rand.random(sizes.length - 1)]));
            arc.math.geom.QuadTree<BuildPlan> tree = new arc.math.geom.QuadTree<>(new arc.math.geom.Rect(0f, 0f, 128f, 128f));
            list.each(tree::insert);
            int x = rand.random(1, 14), y = rand.random(1, 14), size = rand.random(1, 4), rest = rand.random(2);
            mindustry.input.InputHandler.QueryEachable from = new mindustry.input.InputHandler.QueryEachable(tree, other);
            // Of the plans that the square touches, those whose place has this remainder.
            arc.func.Boolf<BuildPlan> check = p -> (p.x + p.y) % 3 == rest;
            BuildPlan found = n % 4 == 0 ? from.find(x, y, check) : from.find(x, y, size, check);
            finds.add(VectorsLiquids.object("plans", plans(list), "other", plans(other), "x", x, "y", y, "size", n % 4 == 0 ? 0 : size, "rest", rest,
                "found", found == null ? -1 : list.contains(found, true) ? list.indexOf(found, true) : 10 + other.indexOf(found, true)));
        }

        // The lines of plans that bridges take over, past walls that can't be built on.
        Vars.player = Player.create();
        Vars.player.team(Team.sharded);
        List<String> lines = new ArrayList<>();
        for(Block block : all.select(b -> b instanceof Conduit)){
            for(int n = 0; n < 24; n++){
                world(rand, Blocks.stone);
                List<String> walls = new ArrayList<>();
                int y = rand.random(1, 14);
                Seq<BuildPlan> list = new Seq<>();
                for(int x = 1; x < 14; x++){
                    if(x > 1 && x < 13 && rand.chance(0.3)){
                        Vars.world.tile(x, y).setBlock(Blocks.stoneWall);
                        walls.add(VectorsLiquids.row(x, y, "stone-wall"));
                    }else if(x > 1 && x < 13 && n % 3 == 2 && rand.chance(0.3)){
                        // Another team's conduit, which a junction crosses.
                        Vars.world.tile(x, y).setBlock(Blocks.conduit, Team.crux, 1);
                        walls.add(VectorsLiquids.row(x, y, "conduit"));
                    }
                    list.add(new BuildPlan(x, y, 0, block));
                }
                String before = plans(list);
                Block bridge = ((Conduit)block).bridgeReplacement;
                if(n == 0) ((Conduit)block).bridgeReplacement = null;
                block.handlePlacementLine(list);
                ((Conduit)block).bridgeReplacement = bridge;
                lines.add(VectorsLiquids.object("bridge", n != 0, "walls", walls.toString(), "before", before, "after", plans(list)));
            }
        }

        // What a pump shows where it is placed. Text needs a font, so the text and its place are written instead.
        List<String> places = new ArrayList<>(), text = new ArrayList<>();
        Core.bundle.getProperties().put("bar.pumpspeed", "pumps {0}");
        Core.bundle.getProperties().put("bar.efficiency", "makes {0}%");
        Pump pump = new Pump("rodustry-placed"){
            @Override public void drawPotentialLinks(int x, int y){ text.add(VectorsLiquids.row("links", x, y)); }
            @Override public float drawPlaceText(String s, int x, int y, boolean valid){ text.add(VectorsLiquids.row("text", s, x, y, valid)); return 24.5f; }
        };
        SolidPump solid = new SolidPump("rodustry-placedsolid"){
            @Override public void drawPotentialLinks(int x, int y){ text.add(VectorsLiquids.row("links", x, y)); }
            @Override public float drawPlaceText(String s, int x, int y, boolean valid){ text.add(VectorsLiquids.row("text", s, x, y, valid)); return 24.5f; }
        };
        Attribute[] attributes = {null, Attribute.water, Attribute.oil, Attribute.heat};
        for(Liquid liquid : liquids) liquid.loadIcon();
        List<String> maps = new ArrayList<>();
        Block[][] floors = {{Blocks.water, Blocks.deepwater, Blocks.sandWater, Blocks.taintedWater}, {Blocks.tar, Blocks.water, Blocks.stone}, {Blocks.stone, Blocks.sand, Blocks.shale, Blocks.ice, Blocks.hotrock, Blocks.water, Blocks.slag, Blocks.deepwater}, {Blocks.tar, Blocks.stone}};
        for(int m = 0; m < floors.length; m++){
            maps.add(world(rand, floors[m]).toString());
            for(int n = 0; n < 60; n++){
                Pump placed = n % 2 == 0 ? pump : solid;
                placed.size = rand.random(1, 4);
                placed.offset = ((placed.size + 1) % 2) * Vars.tilesize / 2f;
                placed.pumpAmount = rand.random(0.01f, 2f);
                solid.baseEfficiency = rand.chance(0.3) ? 0f : rand.random(0f, 2f);
                int attribute = rand.random(0, 3);
                solid.attribute = attributes[attribute];
                int x = n % 20 == 18 ? 30 : rand.random(2, 13), y = rand.random(2, 13);
                boolean valid = rand.chance(0.8);
                text.clear();
                String draw = drawn(() -> placed.drawPlace(x, y, 0, valid));
                places.add(VectorsLiquids.object("map", m, "solid", placed == solid, "size", placed.size, "pumpAmount", placed.pumpAmount, "base", solid.baseEfficiency,
                    "attribute", attribute, "x", x, "y", y, "valid", valid, "text", text.toString(), "draw", draw));
            }
        }
        return "{\"builds\": " + VectorsLiquids.rows(builds) + ", \"plans\": " + VectorsLiquids.rows(planned) + ", \"finds\": " + VectorsLiquids.rows(finds) + ", \"lines\": " + VectorsLiquids.rows(lines) + ", \"maps\": " + VectorsLiquids.rows(maps) + ", \"places\": " + VectorsLiquids.rows(places) + "}\n";
    }
}

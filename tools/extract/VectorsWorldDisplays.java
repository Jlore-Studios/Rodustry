// Rodustry: original file (GPL-3.0).
// The world lane's vectors for what a block, a building and a tile show a player: Block's bars, BuildingComp's display
// and displayConsumption, and Tile's display. Each case is one of VectorsUiScreens', whose host this uses. Written to
// RODUSTRY_OUT/vectors/world-displays.json for tests/core/world/Displays.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java \
//     tools/extract/VectorsUiScreens.java tools/extract/VectorsWorldDisplays.java
package rodustry;

import arc.*;
import arc.graphics.g2d.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.world.*;
import mindustry.world.blocks.power.*;
import mindustry.world.consumers.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsWorldDisplays{
    static final String[] texts = {
        "stat.health", "abc", "bar.power", "cab", "bar.poweramount", "a {0} b", "bar.items", "b {0} c", "bar.liquid", "bacca",
        "unit.persecond", "ba", "lastaccessed", "cc {0} aa bb cc", "block.derelict", "ccc",
        "unit.billions", "b", "unit.millions", "m", "unit.thousands", "k"};

    static Building made(Block block, Team team){
        Building build = block.newBuilding();
        build.block = block;
        build.team = team;
        build.tile = new Tile(0, 0);
        build.tile.build = build;
        return build;
    }

    /** A graph that makes and stores what it's told. */
    static class Graph extends PowerGraph{
        float produced, stored;
        @Override public float getPowerProduced(){ return produced; }
        @Override public float getBatteryStored(){ return stored; }
    }

    static Block liquids(String name){
        Block block = new Block(name);
        block.hasItems = block.configurable = block.hasLiquids = true;
        block.itemCapacity = 37;
        block.liquidCapacity = 23f;
        block.consPower = new ConsumePower(3.7f, 0f, false);
        block.consumers = new Consume[]{new ConsumeLiquid(Liquids.water, 0.1f), new ConsumeLiquids(LiquidStack.with(Liquids.oil, 1, Liquids.cryofluid, 2))};
        return block;
    }

    static Case bars(){
        Case c = new Case();
        Block[] blocks = {liquids("world-bars-all"), liquids("world-bars-locked"), new Block("world-bars-buffered"), new Block("world-bars-chosen")};
        blocks[2].consPower = new ConsumePower(0f, 12345.6f, true);
        blocks[2].hasLiquids = true;
        blocks[2].liquidCapacity = 7f;
        // items that can't be configured, and liquids with no room, have no bar
        blocks[2].hasItems = true;
        blocks[3].hasLiquids = true;
        blocks[3].liquidCapacity = 0f;
        blocks[3].configurable = true;
        Liquid[] chosen = {null};
        Building[] builds = new Building[4];
        Graph graph = new Graph();
        for(int i = 0; i < 4; i++){
            blocks[i].setBars();
            builds[i] = made(blocks[i], Team.sharded);
            builds[i].maxHealth = 340f;
            builds[i].health = 340f;
            builds[i].items = new ItemModule();
            builds[i].liquids = new LiquidModule();
            builds[i].power = new PowerModule();
            builds[i].power.graph = graph;
        }
        blocks[3].addLiquidBar(b -> chosen[0]);
        blocks[3].addBar("gone", b -> new Bar("abc", mindustry.graphics.Pal.accent, () -> 1f));
        blocks[3].removeBar("gone");
        c.build = root -> {
            for(int i = 0; i < 4; i++){
                Vars.state.rules.sector = i == 1 ? Planets.serpulo.sectors.first() : null;
                Building build = builds[i];
                root.table(t -> {
                    t.defaults().growX().height(18f).pad(4f);
                    build.displayBars(t);
                    t.add("ab");
                }).width(300f);
                if(i % 2 == 1) root.row();
            }
            Vars.state.rules.sector = null;
            // its bar reads the block's now, and the power bar what it was when the bars were set
            blocks[3].liquidCapacity = 11f;
        };
        c.ops.put("health", v -> { for(var b : builds) b.health = v; });
        c.ops.put("status", v -> { for(var b : builds) b.power.status = v; });
        c.ops.put("nan", v -> { for(var b : builds) b.power.status = Float.NaN; });
        c.ops.put("produced", v -> graph.produced = v);
        c.ops.put("stored", v -> graph.stored = v);
        c.ops.put("enabled", v -> { for(var b : builds) b.enabled = v > 0; });
        c.ops.put("copper", v -> { for(var b : builds) b.items.set(Items.copper, (int)v); });
        c.ops.put("water", v -> { for(var b : builds) b.liquids.set(Liquids.water, v); });
        c.ops.put("oil", v -> { for(var b : builds) b.liquids.set(Liquids.oil, v); });
        c.ops.put("chosen", v -> chosen[0] = v < 0 ? null : Vars.content.liquid((int)v));
        c.ops.put("capacity", v -> { for(var b : blocks) b.liquidCapacity = v; });
        c.ops.put("room", v -> { for(var b : blocks) b.itemCapacity = (int)v; });
        c.ops.put("battery", v -> blocks[2].consPower = new ConsumePower(0f, v, true));
        c.steps = new Object[]{"act", 0.1, "draw", 0, "draw", 0, "health", 123.4, "status", 0.37, "copper", 11, "water", 0.0009, "act", 0.1, "draw", 0, "draw", 0,
            "water", 0.001, "oil", 3.3, "chosen", 0, "act", 0.1, "draw", 0, "water", 0.0011, "act", 0.1, "draw", 0, "water", 5.7, "chosen", 2, "act", 0.1, "draw", 0, "draw", 0,
            "enabled", 0, "act", 0.1, "draw", 0, "produced", 2.5, "act", 0.1, "draw", 0, "draw", 0, "produced", 0, "stored", 0.1, "act", 0.1, "draw", 0, "draw", 0, "produced", -0.1, "act", 0.1, "draw", 0, "draw", 0,
            "status", 1, "stored", 0, "act", 0.1, "draw", 0, "stored", 5, "enabled", 1, "status", 0.05, "act", 0.1, "draw", 0, "nan", 0, "act", 0.1, "draw", 0, "status", 0, "act", 0.1, "draw", 0,
            "capacity", 51, "room", 13, "battery", 100, "status", 0.7, "chosen", -1, "act", 0.1, "draw", 0, "draw", 0, "health", 0, "copper", 0, "act", 0.1, "draw", 0, "draw", 0};
        return c;
    }

    static class Items2 extends ItemModule{
        final float[] rates = new float[64];
        final boolean[] has = new boolean[64];
        @Override public float getFlowRate(Item item){ return rates[item.id]; }
        @Override public boolean hasFlowItem(Item item){ return has[item.id]; }
    }

    static class Liquids2 extends LiquidModule{
        final float[] rates = new float[64];
        final boolean[] has = new boolean[64];
        @Override public float getFlowRate(Liquid liquid){ return rates[liquid.id]; }
        @Override public boolean hasFlowLiquid(Liquid liquid){ return has[liquid.id]; }
    }

    static Consume says(String text, boolean optional, boolean booster){
        Consume cons = new Consume(){
            @Override public void build(Building build, Table table){ table.add(text + build.block.localizedName); }
        };
        cons.optional = optional;
        cons.booster = booster;
        return cons;
    }

    static Case building(){
        Case c = new Case();
        boolean[] active = {false};
        Vars.net = new mindustry.net.Net(null){
            @Override public boolean active(){ return active[0]; }
        };
        Vars.player = Player.create();
        Vars.player.team(Team.sharded);
        Items2 items = new Items2();
        Liquids2 liquids = new Liquids2();
        Category[] categories = {Category.distribution, Category.liquid, Category.production, Category.distribution, Category.distribution, Category.liquid};
        Building[] builds = new Building[categories.length];
        for(int i = 0; i < builds.length; i++){
            Block block = new Block("world-shows-" + i);
            block.localizedName = "ab ca".substring(0, 1 + i % 5);
            block.uiIcon = Core.atlas.find("item-" + Vars.content.item(i).name);
            block.category = categories[i];
            block.displayFlow = i != 4;
            block.consumers = new Consume[]{says("a", false, false), says("b", true, true), says("c", true, false), says("bb", false, true)};
            block.setBars();
            // the fourth is another team's
            builds[i] = made(block, i == 3 ? Team.crux : Team.sharded);
            builds[i].maxHealth = 100f;
            builds[i].health = 77f;
            if(i != 1) builds[i].items = items;
            if(i != 5) builds[i].liquids = liquids;
            if(i != 2) builds[i].lastAccessed = "bab";
        }
        Table[] shown = {null};
        c.build = root -> {
            root.add("abc").row();
            root.table(t -> shown[0] = t).width(330f);
            root.add("cab");
        };
        c.ops.put("show", v -> { shown[0].clear(); builds[(int)v].display(shown[0]); });
        c.ops.put("active", v -> active[0] = v > 0);
        c.ops.put("item", v -> items.has[(int)v] = true);
        c.ops.put("noitem", v -> items.has[(int)v] = false);
        c.ops.put("liquid", v -> liquids.has[(int)v] = true);
        c.ops.put("rates", v -> { for(int i = 0; i < 64; i++){ items.rates[i] = v * (i + 1); liquids.rates[i] = v / (i + 1); } });
        Seq<Object> steps = Seq.with("act", 0.1, "draw", 0, "rates", -1);
        for(int i = 0; i < builds.length; i++) steps.addAll("show", i, "act", 0.1, "draw", 0);
        steps.addAll("active", 1, "item", 2, "liquid", 1);
        for(int i = 0; i < builds.length; i++) steps.addAll("show", i, "act", 0.1, "draw", 0, "act", 0.1, "draw", 0);
        steps.addAll("show", 0, "act", 0.1, "item", 0, "act", 0.1, "act", 0.1, "draw", 0, "rates", 1.26, "act", 0.1, "draw", 0, "liquid", 3, "act", 0.1, "act", 0.1, "draw", 0, "rates", 0, "act", 0.1, "draw", 0,
            // what stopped flowing stays until something new flows
            "noitem", 2, "act", 0.1, "act", 0.1, "item", 5, "act", 0.1, "act", 0.1, "draw", 0, "rates", 1234.56, "act", 0.1, "draw", 0);
        c.steps = steps.toArray(Object.class);
        return c;
    }

    /** A tile that no world has, so nothing hears of its blocks. */
    static Tile tile(Block floor, Block overlay, Block block) throws Exception{
        Tile tile = new Tile(0, 0);
        String[] names = {"floor", "overlay", "block"};
        Block[] blocks = {floor, overlay, block};
        for(int i = 0; i < 3; i++){
            var field = Tile.class.getDeclaredField(names[i]);
            field.setAccessible(true);
            field.set(tile, blocks[i]);
        }
        return tile;
    }

    static Case tile() throws Exception{
        Case c = new Case();
        Block[] shown = {Blocks.stone, Blocks.sand, Blocks.oreCopper, Blocks.graphiticWall, Blocks.stoneWall, Blocks.wallOreBeryllium, Blocks.air};
        for(int i = 0; i < shown.length; i++){
            shown[i].uiIcon = Core.atlas.find("item-" + Vars.content.item(i).name);
            shown[i].localizedName = "abc cab".substring(0, 1 + i);
        }
        Tile[] tiles = {
            tile(Blocks.stone, Blocks.air, Blocks.air), tile(Blocks.sand, Blocks.air, Blocks.air), tile(Blocks.stone, Blocks.oreCopper, Blocks.air),
            tile(Blocks.sand, Blocks.oreCopper, Blocks.graphiticWall), tile(Blocks.stone, Blocks.wallOreBeryllium, Blocks.stoneWall), tile(Blocks.stone, Blocks.air, Blocks.stoneWall),
            tile(Blocks.stone, Blocks.air, Blocks.air)};
        // a tile with a building shows the building's icon and name
        Block block = new Block("world-shows-tile");
        block.localizedName = "bbb";
        block.uiIcon = Core.atlas.find("item-lead");
        tiles[6].build = made(block, Team.sharded);
        c.build = root -> {
            for(Tile tile : tiles){
                root.table(tile::display).width(330f);
                root.add("c").row();
            }
        };
        c.steps = new Object[]{"act", 0.1, "draw", 0};
        return c;
    }

    @Test
    public void write() throws Exception{
        ObjectMap<String, String> bundle = new ObjectMap<>();
        for(int i = 0; i < texts.length; i += 2) bundle.put(texts[i], texts[i + 1]);
        record("world-displays", bundle, VectorsWorldDisplays::cases);
    }

    static void cases(StringJoiner out) throws Exception{
        // the fonts are the harness's, which have no digits
        for(Font font : new Font[]{Fonts.def, Fonts.outline}) for(char ch : "0123456789.-".toCharArray()) font.getData().setGlyph(ch, font.getData().getGlyph(ch % 2 == 0 ? 'b' : 'a'));
        Vars.state = new GameState();
        Vars.player = Player.create();
        Vars.player.team(Team.sharded);
        for(Liquid liquid : Vars.content.liquids()){
            liquid.uiIcon = Core.atlas.find("liquid-" + liquid.name);
            liquid.localizedName = liquid.name;
        }
        StringJoiner words = new StringJoiner(", ", "{", "}");
        for(int i = 0; i < texts.length; i += 2) words.add(str(texts[i]) + ": " + str(texts[i + 1]));
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        cases.add("\"bars\": " + play(bars()));
        cases.add("\"building\": " + play(building()));
        cases.add("\"tile\": " + play(tile()));
        out.add("\"cases\": " + cases).add("\"texts\": " + words);
    }
}

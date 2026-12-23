// Rodustry: original file (GPL-3.0).
// What a building's consumers show of themselves, written to RODUSTRY_OUT/vectors/liquids-tables.json for
// tests/core/world/consumers/ConsumeTables.spec.luau. VectorsUiStyles makes the fonts and the atlas, and VectorsUiScreens
// takes the steps:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java tools/extract/VectorsLiquids.java tools/extract/VectorsLiquidsTables.java
//
// Every case is a consumer of one building's, whose items, liquids and payloads are none at first. Its own steps, whose
// number is amount + 1000 * what: item, liquid and payload set how much of the item, the liquid or the block with that id
// there is. multiplier sets the consumer's. stacks picks which of its lists a dynamic consumer names, and copies the list
// where the number is negative. lost takes the building's items and liquids away. pumped, warm and efficient are a
// SolidPump's lastPump, warmup and efficiency.
package rodustry;

import arc.*;
import arc.graphics.g2d.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.world.*;
import mindustry.world.blocks.production.*;
import mindustry.world.consumers.*;
import mindustry.world.meta.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.util.*;

import static rodustry.VectorsUiScreens.*;

public class VectorsLiquidsTables{
    /** What the consumer multiplies by now, and as its table is built. */
    static float multiplier, start = 1f;
    static int which;

    static Case table(Consume consumer, Object... steps){
        Case c = new Case();
        VectorsLiquids.Probe build = new VectorsLiquids.Probe();
        build.items = new ItemModule();
        build.liquids = new LiquidModule();
        consumer.multiplier = b -> multiplier;
        float first = start;
        start = 1f;
        c.build = root -> {
            multiplier = first;
            which = 0;
            consumer.build(build, root);
            root.add("after");
        };
        c.ops.put("item", v -> build.items.set(Vars.content.item((int)v / 1000), (int)v % 1000));
        c.ops.put("liquid", v -> build.liquids.set(Vars.content.liquid((int)v / 1000), v % 1000));
        c.ops.put("payload", v -> {
            Block block = Vars.content.block((int)v / 1000);
            build.payloads.remove(block, build.payloads.get(block));
            build.payloads.add(block, (int)v % 1000);
        });
        c.ops.put("multiplier", v -> multiplier = v);
        c.ops.put("stacks", v -> which = (int)v);
        c.ops.put("lost", v -> { build.items = null; build.liquids = null; });
        c.steps = steps;
        return c;
    }

    static float of(mindustry.ctype.Content content, float amount){
        return content.id * 1000 + amount;
    }

    static Case dynamicItems(){
        ItemStack[][] lists = {ItemStack.with(Items.copper, 2, Items.lead, 3), ItemStack.with(Items.sand, 1, Items.coal, 2, Items.titanium, 3, Items.thorium, 4, Items.scrap, 5), {}};
        return table(new ConsumeItemDynamic(b -> which < 0 ? lists[-which].clone() : lists[which]), "act", 0.1, "draw", 0,
            "item", of(Items.copper, 2), "act", 0.1, "multiplier", 1.5, "act", 0.1, "stacks", 1, "act", 0.1, "draw", 0, "item", of(Items.scrap, 7), "act", 0.1, "item", of(Items.scrap, 8), "act", 0.1,
            "stacks", 2, "act", 0.1, "stacks", 0, "act", 0.1, "act", 0.1, "stacks", -1, "act", 0.1, "act", 0.1, "lost", 0, "act", 0.1, "draw", 0);
    }

    static Case dynamicLiquids(){
        LiquidStack[][] lists = {LiquidStack.with(Liquids.water, 0.5f), LiquidStack.with(Liquids.slag, 1f, Liquids.oil, 1f, Liquids.cryofluid, 1f, Liquids.arkycite, 1f, Liquids.ozone, 1f), {}};
        return table(new ConsumeLiquidsDynamic(b -> which < 0 ? lists[-which].clone() : lists[which]), "act", 0.1, "draw", 0,
            "liquid", of(Liquids.water, 0.25f), "act", 0.1, "draw", 0, "stacks", 1, "act", 0.1, "liquid", of(Liquids.arkycite, 3f), "act", 0.1, "draw", 0, "stacks", 2, "act", 0.1, "stacks", -1, "act", 0.1, "act", 0.1, "lost", 0, "act", 0.1);
    }

    static Case dynamicPayloads(){
        Seq<Seq<PayloadStack>> lists = Seq.with(PayloadStack.list(Blocks.router, 2), PayloadStack.list(Blocks.duo, 1, Blocks.junction, 2, Blocks.conveyor, 3, Blocks.copperWall, 4, UnitTypes.dagger, 5), new Seq<PayloadStack>());
        return table(new ConsumePayloadDynamic(b -> which < 0 ? lists.get(-which).copy() : lists.get(which)), "act", 0.1, "draw", 0,
            "payload", of(Blocks.router, 2), "act", 0.1, "multiplier", 1.25, "act", 0.1, "payload", of(Blocks.router, 3), "act", 0.1, "stacks", 1, "act", 0.1, "draw", 0, "payload", of(Blocks.copperWall, 5), "act", 0.1, "stacks", 2, "act", 0.1, "stacks", -1, "act", 0.1, "act", 0.1);
    }

    /** The stats that a ConsumePayloads and a ConsumeLiquidFilter add, each a row. */
    static Case displayed(){
        Case c = new Case();
        c.build = root -> {
            Stats stats = new Stats();
            new ConsumePayloads(PayloadStack.list(Blocks.router, 2, UnitTypes.dagger, 13)).display(stats);
            new ConsumeLiquidFilter(l -> l.temperature <= 0.5f && !l.gas, 0.125f).display(stats);
            for(var category : stats.toMap()) for(var stat : category.value) for(StatValue value : stat.value){
                value.display(root);
                root.row();
            }
        };
        c.steps = new Object[]{"act", 0.1, "draw", 0, "hover", 2, "act", 1, "draw", 0};
        return c;
    }

    /** A water extractor's bar of its own. */
    static Case bar(){
        Case c = new Case();
        SolidPump pump = (SolidPump)Blocks.waterExtractor;
        SolidPump.SolidPumpBuild build = pump.new SolidPumpBuild();
        c.build = root -> {
            pump.setBars();
            build.create(pump, Team.sharded);
            try{
                java.lang.reflect.Field bars = Block.class.getDeclaredField("barMap");
                bars.setAccessible(true);
                @SuppressWarnings("unchecked") var made = ((OrderedMap<String, arc.func.Func<Building, Bar>>)bars.get(pump)).get("efficiency");
                root.add(made.get(build)).size(200f, 18f).pad(4f).row();
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
        };
        c.ops.put("pumped", v -> build.lastPump = v);
        c.ops.put("warm", v -> {
            try{
                // Its own, which hides a pump's.
                SolidPump.SolidPumpBuild.class.getField("warmup").setFloat(build, v);
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
        });
        c.ops.put("efficient", v -> build.efficiency = v);
        c.steps = new Object[]{"act", 0.1, "draw", 0, "pumped", 0.125, "warm", 0.5, "efficient", 0.75, "act", 0.1, "draw", 0, "act", 1, "draw", 0, "efficient", 2, "act", 0.1, "draw", 0, "warm", 0, "act", 0.1, "draw", 0};
        return c;
    }

    @Test
    public void write() throws Exception{
        record("liquids-tables", ObjectMap.of("bar.pumpspeed", "abc {0}", "unit.thousands", "k", "unit.millions", "m", "unit.billions", "b"), out -> {
            // The fonts are the harness's, which have no digits.
            for(Font font : new Font[]{Fonts.def, Fonts.outline}) for(char ch : "0123456789.-".toCharArray()) font.getData().setGlyph(ch, font.getData().getGlyph(ch % 2 == 0 ? 'b' : 'a'));
            Vars.state = new mindustry.core.GameState();
            for(Liquid liquid : Vars.content.liquids()) icon(liquid);
            for(Block block : Vars.content.blocks()) icon(block);
            for(UnitType type : Vars.content.units()) icon(type);

            StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
            cases.add("\"items\": " + play(table(new ConsumeItems(ItemStack.with(Items.copper, 2, Items.lead, 3, Items.sand, 1, Items.coal, 1200, Items.titanium, 1)), "act", 0.1, "draw", 0,
                "item", of(Items.copper, 2), "item", of(Items.sand, 1), "act", 0.1, "draw", 0, "multiplier", 1.25, "act", 0.1, "item", of(Items.copper, 3), "item", of(Items.lead, 4), "act", 0.1, "draw", 0, "hover", 2, "act", 1)));
            start = 1.4f;
            cases.add("\"manyItems\": " + play(table(new ConsumeItems(ItemStack.with(Items.copper, 2, Items.lead, 15, Items.titanium, 40)), "act", 0.1, "draw", 0, "item", of(Items.copper, 3), "item", of(Items.lead, 20), "act", 0.1, "item", of(Items.lead, 21), "act", 0.1, "draw", 0)));
            start = 2.6f;
            cases.add("\"manyPayloads\": " + play(table(new ConsumePayloads(PayloadStack.list(Blocks.router, 2, Blocks.duo, 4)), "act", 0.1, "draw", 0, "payload", of(Blocks.router, 4), "act", 0.1, "payload", of(Blocks.router, 5), "act", 0.1, "draw", 0)));
            cases.add("\"none\": " + play(table(new ConsumeItems(ItemStack.empty), "act", 0.1)));
            cases.add("\"liquid\": " + play(table(new ConsumeLiquid(Liquids.oil, 0.5f), "act", 0.1, "draw", 0, "liquid", of(Liquids.oil, 0.001f), "act", 0.1, "draw", 0)));
            cases.add("\"liquids\": " + play(table(new ConsumeLiquids(LiquidStack.with(Liquids.water, 0.5f, Liquids.slag, 1f, Liquids.oil, 1f, Liquids.cryofluid, 1f, Liquids.ozone, 2f)), "act", 0.1, "draw", 0,
                "liquid", of(Liquids.water, 0.25f), "liquid", of(Liquids.ozone, 4), "act", 0.1, "draw", 0)));
            // One of them is hidden.
            Items.coal.hidden = Liquids.oil.hidden = true;
            cases.add("\"itemFilter\": " + play(table(new ConsumeItemFilter(i -> i.flammability > 0.2f), "act", 0.1, "draw", 0, "act", 1, "act", 1, "item", of(Items.coal, 1), "act", 1,
                "item", of(Items.pyratite, 1), "act", 1, "draw", 0, "item", of(Items.sporePod, 1), "act", 1)));
            cases.add("\"liquidFilter\": " + play(table(new ConsumeLiquidFilter(l -> l.temperature <= 0.5f && !l.gas, 0.5f), "act", 0.1, "draw", 0, "act", 1, "act", 1, "liquid", of(Liquids.cryofluid, 1), "act", 1, "draw", 0, "liquid", of(Liquids.water, 1), "act", 1)));
            Items.coal.hidden = Liquids.oil.hidden = false;
            cases.add("\"dynamicItems\": " + play(dynamicItems()));
            cases.add("\"dynamicLiquids\": " + play(dynamicLiquids()));
            cases.add("\"payloads\": " + play(table(new ConsumePayloads(PayloadStack.list(Blocks.router, 2, Blocks.duo, 1, Blocks.junction, 2, UnitTypes.dagger, 1, Blocks.conveyor, 6)), "act", 0.1, "draw", 0,
                "payload", of(Blocks.router, 2), "payload", of(Blocks.conveyor, 5), "act", 0.1, "draw", 0, "multiplier", 0.75, "act", 0.1, "payload", of(Blocks.conveyor, 4), "act", 0.1, "draw", 0)));
            cases.add("\"payloadFilter\": " + play(table(new ConsumePayloadFilter(u -> u == Blocks.router || u == Blocks.duo || u == UnitTypes.dagger), "act", 0.1, "draw", 0, "act", 1, "act", 1, "payload", of(Blocks.router, 1), "act", 1, "draw", 0)));
            cases.add("\"dynamicPayloads\": " + play(dynamicPayloads()));
            cases.add("\"displayed\": " + play(displayed()));
            cases.add("\"bar\": " + play(bar()));
            out.add("\"cases\": " + cases);
        });
    }

    static void icon(mindustry.ctype.UnlockableContent content){
        content.uiIcon = Core.atlas.find("made-" + content.name);
        content.localizedName = content.name;
    }
}

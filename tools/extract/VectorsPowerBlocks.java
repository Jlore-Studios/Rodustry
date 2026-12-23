// Rodustry: original file (GPL-3.0).
// The power lane's vectors for what the environment, heat and production blocks show of themselves: the editor's color,
// letter and number, a separator's results, and every bar. The screens are VectorsUiScreens' cases, whose host this uses.
// Written to RODUSTRY_OUT/vectors/block-displays.json for tests/core/world/blocks/BlockDisplays.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java \
//     tools/extract/VectorsUiScreens.java tools/extract/VectorsPowerBlocks.java
package rodustry;

import arc.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.scene.ui.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import mindustry.world.*;
import mindustry.world.blocks.environment.*;
import mindustry.world.blocks.heat.*;
import mindustry.world.blocks.production.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.util.*;

import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsPowerBlocks{
    static final String[] texts = {"color", "cab", "bar.heatamount", "a {0}", "bar.heat", "bac", "bar.efficiency", "b {0} c", "bar.yield", "c {0}",
        "bar.drillspeed", "{0} a", "bar.heatpercent", "a {0} b {1}", "bar.items", "ab {0}", "bar.liquid", "abc", "bar.power", "cba", "stat.health", "aa",
        "wallore", "bca"};
    /** What an editor's block may have for its last config; null is none, and a text no Integer. */
    static final Object[] configs = {0x12345678, 0xff000000, 0x80a0c001, 0, -1, 37, 63, 64, 108, 109, 255, 70000, -200, null, "abc"};

    static Field findField(Class<?> of, String name) throws Exception{
        for(Class<?> c = of; c != null; c = c.getSuperclass()){
            try{
                Field field = c.getDeclaredField(name);
                field.setAccessible(true);
                return field;
            }catch(NoSuchFieldException ignored){
            }
        }
        throw new NoSuchFieldException(of + "." + name);
    }

    @SuppressWarnings("unchecked")
    static <T> T allocate(Class<T> type) throws Exception{
        Field field = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        field.setAccessible(true);
        return (T)((sun.misc.Unsafe)field.get(null)).allocateInstance(type);
    }

    /** A color picker that tells what it's given, and gives a color back. */
    static class Picks extends ColorPicker{
        StringBuilder told;
        int back;

        @Override
        public void show(Color color, boolean alpha, Cons<Color> consumer){
            told.append(color).append(' ').append(alpha).append(' ');
            consumer.get(new Color(back));
        }
    }

    static String config(Block block){
        return block.lastConfig == null ? "none" : block.lastConfig.toString();
    }

    /** A colored floor's button and a colored wall's: "configN" gives the block one of configs, "pick" is the next color picked. */
    static Case colors() throws Exception{
        Case c = new Case();
        ColoredFloor floor = new ColoredFloor("shown-floor");
        floor.defaultColor = Color.valueOf("4a5b6c7d");
        ColoredWall wall = new ColoredWall("shown-wall");
        Block[] blocks = {floor, wall};
        floor.lastConfig = floor.defaultColor.rgba();
        wall.lastConfig = wall.defaultColor.rgba();
        Picks picks = allocate(Picks.class);
        picks.told = c.told;
        UI ui = allocate(UI.class);
        ui.picker = picks;
        Vars.ui = ui;
        c.build = root -> { for(Block block : blocks) block.buildEditorConfig(root); };
        for(int i = 0; i < 2; i++){
            Block block = blocks[i];
            int at = i;
            c.ops.put("config" + i, v -> block.lastConfig = configs[(int)v]);
            c.ops.put("press" + i, v -> {
                picks.back = (int)configs[(int)v];
                Seq<Button> found = new Seq<>();
                Core.scene.root.forEach(e -> { if(e instanceof Button b) found.add(b); });
                found.get(at).fireClick();
                c.told.append(config(block));
            });
        }
        Seq<Object> steps = Seq.with("act", 0.1, "draw", 0, "hover", 1, "act", 0.1, "draw", 0, "leave", 1);
        for(int i = 0; i < configs.length; i++) for(int b = 0; b < 2; b++) steps.addAll("config" + b, i, "act", 0.1, "draw", 0, "press" + b, (i * 5 + b) % 13, "act", 0.1);
        c.steps = steps.toArray(Object.class);
        c.after = () -> Vars.ui = null;
        return c;
    }

    /** What is typed into the letters' and the runes' fields. */
    static final String[] typed(){
        Seq<String> all = Seq.with("", "ab", "a", "z", "\u0131", "\u017f", "\u00b5", "\u00e9", "\u00ff", " ", "'", "0", "7", "12", "108", "109", "110", "999", "1000", "-1", "1.5", "2147483647", "2147483648", "-0", "+5", "007", "1a");
        for(char ch : CharacterOverlay.chars.toCharArray()) all.add(ch + "");
        return all.toArray(String.class);
    }

    /** A field for each of configs, then one that everything is typed into. */
    static Case field(OverlayFloor block){
        Case c = new Case();
        String[] typed = typed();
        c.build = root -> {
            for(Object config : configs){
                block.lastConfig = config;
                block.buildEditorConfig(root);
                root.row();
            }
        };
        c.ops.put("type", v -> {
            Seq<TextField> found = new Seq<>();
            Core.scene.root.forEach(e -> { if(e instanceof TextField f) found.add(f); });
            TextField f = found.get(3);
            f.setProgrammaticChangeEvents(true);
            block.lastConfig = -7;
            f.setText(typed[(int)v]);
            c.told.append(f.isValid()).append(' ').append(f.getText()).append(' ').append(config(block));
        });
        Seq<Object> steps = Seq.with("act", 0.1, "draw", 0);
        for(int i = 0; i < typed.length; i++) steps.addAll("type", i);
        steps.addAll("act", 0.1, "draw", 0);
        c.steps = steps.toArray(Object.class);
        return c;
    }

    static Case separators(){
        Case c = new Case();
        Separator made = new Separator("shown-separator");
        made.results = ItemStack.with(Items.copper, 1, Items.sand, 2, Items.lead, 3, Items.sporePod, 1000, Items.titanium, 7);
        Separator one = new Separator("shown-one");
        one.results = ItemStack.with(Items.scrap, 3);
        Separator hundred = new Separator("shown-hundred");
        hundred.results = ItemStack.with(Items.copper, 29, Items.lead, 57, Items.scrap, 14);
        c.build = root -> {
            for(Block block : new Block[]{Blocks.separator, Blocks.disassembler, made, one, hundred}){
                block.stats = new Stats();
                block.setStats();
                root.table(t -> block.stats.toMap().get(Stat.output.category).get(Stat.output).peek().display(t)).row();
            }
        };
        c.steps = new Object[]{"act", 0.1, "draw", 0};
        return c;
    }

    /** The numbers that are products of a block's size: [the class, its size, its number]. */
    static final Object[][] sized = new Object[60][];

    static{
        String[] names = {"Pump", "Drill", "BeamDrill", "WallCrafter", "AttributeCrafter"};
        Rand sizes = new Rand(17);
        for(int i = 0; i < sized.length; i++) sized[i] = new Object[]{names[i % 5], sizes.random(1, 7), i % 5 == 0 ? sizes.random(0.5f) : i % 5 == 4 ? sizes.random(0.1f, 2f) : sizes.random(20f, 700f)};
        // Where one rounding of the whole product shows another number than a rounding at each step.
        Object[][] shown = {{"Pump", 3, 0.22f}, {"Drill", 6, 62.5f}, {"BeamDrill", 3, 30005f}, {"WallCrafter", 6, 60010f}, {"AttributeCrafter", 3, 0.11f}, {"AttributeCrafter", 3, 0.71f}};
        System.arraycopy(shown, 0, sized, 0, shown.length);
    }

    /** An indexer of a map with one kind of vent, for the attribute's list, which shows in a game alone. */
    static class Vents extends mindustry.ai.BlockIndexer{
        @Override
        public boolean isBlockPresent(Block block){
            return block == Blocks.redStoneVent;
        }
    }

    static Case products() throws Exception{
        Case c = new Case();
        Vars.indexer = allocate(Vents.class);
        Blocks.redStoneVent.uiIcon = Core.atlas.find("vent-shown");
        Vars.state.set(GameState.State.playing);
        c.after = () -> {
            Vars.indexer = null;
            Vars.state.set(GameState.State.menu);
        };
        c.build = root -> {
            for(Object[] made : sized){
                String name = (String)made[0], id = "shown-sized-" + Structs.indexOf(sized, made);
                float number = (Float)made[2];
                Block block;
                Stat stat = Stat.drillSpeed;
                switch(name){
                    case "Pump" -> { Pump b = new Pump(id); b.pumpAmount = number; block = b; stat = Stat.output; }
                    case "Drill" -> { Drill b = new Drill(id); b.drillTime = number; block = b; }
                    case "BeamDrill" -> { BeamDrill b = new BeamDrill(id); b.drillTime = number; block = b; }
                    case "WallCrafter" -> { WallCrafter b = new WallCrafter(id); b.drillTime = number; block = b; }
                    default -> { AttributeCrafter b = new AttributeCrafter(id); b.boostScale = number; b.baseEfficiency = 0f; b.attribute = Attribute.steam; block = b; stat = Stat.tiles; }
                }
                block.size = (Integer)made[1];
                block.stats = new Stats();
                block.setStats();
                Stat shown = stat;
                root.table(t -> block.stats.toMap().get(shown.category).get(shown).peek().display(t)).row();
            }
        };
        c.steps = new Object[]{"act", 0.1};
        return c;
    }

    static final Rand rand = new Rand(81);

    /** A made block's fields and a building's, as {"name": a float's bits or a boolean}. */
    static String set(Object of, Object... values) throws Exception{
        StringJoiner out = new StringJoiner(", ", "{", "}");
        for(int i = 0; i < values.length; i += 2){
            Object value = values[i + 1];
            findField(of.getClass(), (String)values[i]).set(of, value);
            out.add(str((String)values[i]) + ": " + (value instanceof Boolean ? value.toString() : "" + Float.floatToIntBits((Float)value)));
        }
        return out.toString();
    }

    static float value(float max){
        return switch(rand.random(0, 11)){
            case 0 -> 0f;
            case 1 -> Float.NaN;
            case 2 -> Float.POSITIVE_INFINITY;
            case 3 -> -rand.random(max);
            case 4 -> rand.random(max * 1e7f);
            default -> rand.random(max);
        };
    }

    /**
     * What a building's bars show: [the block, or the class of a made one, the made one's fields, the building's, its liquids,
     * [[name, text, color, value, fraction]...]].
     */
    @SuppressWarnings("unchecked")
    static String bars(Block block, String name, String fields, Object... given) throws Exception{
        Building b = block.newBuilding().create(block, Team.sharded);
        String builds;
        if(given.length > 0) builds = set(b, given);
        else if(block instanceof HeatConductor || block instanceof HeatProducer || block instanceof HeatCrafter) builds = set(b, "heat", value(20f), "health", rand.random(900f));
        else if(block instanceof AttributeCrafter) builds = set(b, "attrsum", value(4f), "health", rand.random(900f));
        else if(block instanceof Drill || block instanceof BeamDrill) builds = set(b, "lastDrillSpeed", value(0.2f), "warmup", value(1f), "timeScale", rand.random(0.5f, 3f));
        else if(block instanceof WallCrafter) builds = set(b, "lastEfficiency", value(5f), "warmup", value(1f));
        else builds = set(b, "health", rand.random(900f));
        StringJoiner liquids = new StringJoiner(", ", "{", "}");
        if(b.liquids != null) for(Liquid liquid : Vars.content.liquids()) if(rand.chance(0.6)){
            float amount = rand.random(block.liquidCapacity);
            b.liquids.set(liquid, amount);
            liquids.add(str(liquid.name) + ": " + Float.floatToIntBits(amount));
        }
        StringJoiner out = new StringJoiner(", ", "[", "]");
        var map = (OrderedMap<String, Func<Building, Bar>>)findField(Block.class, "barMap").get(block);
        for(String key : map.keys()){
            Bar bar = map.get(key).get(b);
            float value = findField(Bar.class, "value").getFloat(bar);
            bar.act(0f);
            out.add("[" + str(key) + ", " + str(findField(Bar.class, "name").get(bar).toString()) + ", " + str(bar.color.toString()) + ", "
                + Float.floatToIntBits(value) + ", " + Float.floatToIntBits(((Floatp)findField(Bar.class, "fraction").get(bar)).get()) + "]");
        }
        return "[" + str(name) + ", " + fields + ", " + builds + ", " + liquids + ", " + out + "]";
    }

    static String bars() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(Liquid liquid : Vars.content.liquids()) liquid.localizedName = liquid.name;
        for(Block block : Vars.content.blocks().copy()){
            if(block.name.startsWith("shown-") || !(block instanceof HeatConductor || block instanceof GenericCrafter || block instanceof BeamDrill || block instanceof Drill
                || block instanceof WallCrafter || block instanceof Separator)) continue;
            block.init();
            for(int i = 0; i < 12; i++) out.add(bars(block, block.name, "null"));
        }
        for(int i = 0; i < 80; i++){
            Block block = switch(i % 5){
                case 0 -> new HeatConductor("made-" + i);
                case 1 -> new HeatProducer("made-" + i);
                case 2 -> new HeatCrafter("made-" + i);
                case 3 -> new WallCrafter("made-" + i);
                default -> new AttributeCrafter("made-" + i);
            };
            String fields = switch(i % 5){
                case 0 -> set(block, "visualMaxHeat", value(30f));
                case 1 -> set(block, "heatOutput", value(30f));
                case 2 -> set(block, "heatRequirement", value(20f), "overheatScale", rand.random(3f), "maxEfficiency", rand.random(5f));
                case 3 -> set(block, "drillTime", value(200f));
                default -> set(block, "displayEfficiency", rand.chance(0.7), "boostScale", rand.random(-0.5f, 2f), "displayScaledOutput", rand.chance(0.7),
                    "outputScale", rand.random(-0.5f, 2f), "maxBoost", rand.random(3f), "minEfficiency", rand.random(-1f, 1f), "baseEfficiency", rand.random(2f));
            };
            block.setBars();
            for(int j = 0; j < 4; j++) out.add(bars(block, block.getClass().getSimpleName(), fields));
        }
        // Where a step of the sum that isn't rounded to a float would show another number.
        HeatConductor conductor = new HeatConductor("made-conductor");
        HeatCrafter crafter = new HeatCrafter("made-crafter");
        conductor.setBars();
        String crafters = set(crafter, "heatRequirement", 100f);
        crafter.setBars();
        for(float heat : new float[]{1.999f, 8.999f, 4.99f, 5.99f, 7.99f, 12.99f, 32.99f}){
            out.add(bars(conductor, "HeatConductor", "{}", "heat", heat));
            out.add(bars(crafter, "HeatCrafter", crafters, "heat", heat));
        }
        for(float scale : new float[]{0f, 1f}) for(float base : new float[]{0.01f, 0.02f, 0.03f, 0.06f, 0.29f}){
            AttributeCrafter attribute = new AttributeCrafter("made-attribute-" + scale + base);
            String fields = set(attribute, "displayEfficiency", true, "boostScale", scale, "displayScaledOutput", true, "outputScale", 1f - scale + base, "baseEfficiency", base);
            attribute.setBars();
            out.add(bars(attribute, "AttributeCrafter", fields, "attrsum", 0f));
        }
        for(float speed : new float[]{0.283499986f, 0.302833319f, 0.312666655f, 0.222333327f, 0.267333329f, 0.275666654f, 0.293333322f}) for(float scale : new float[]{1f, 1.5f})
            for(Block block : new Block[]{Blocks.mechanicalDrill, Blocks.plasmaBore}) out.add(bars(block, block.name, "null", "lastDrillSpeed", speed, "timeScale", scale));
        return out.toString();
    }

    /** What a wall ore and a floor's are called: [item, wall ore, name]. */
    static String ores(){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(boolean wall : new boolean[]{false, true}) for(Item item : new Item[]{Items.copper, Items.beryllium}){
            OreBlock ore = new OreBlock("shown-ore-" + wall + item.name, item);
            ore.wallOre = wall;
            ore.setup(item);
            out.add("[" + str(item.name) + ", " + wall + ", " + str(ore.localizedName) + "]");
        }
        return out.toString();
    }

    @Test
    public void write() throws Exception{
        ObjectMap<String, String> bundle = new ObjectMap<>();
        for(int i = 0; i < texts.length; i += 2) bundle.put(texts[i], texts[i + 1]);
        record("block-displays", bundle, VectorsPowerBlocks::cases);
    }

    static void cases(StringJoiner out) throws Exception{
        // the fonts are the harness's, which have few letters: a field drops what its font can't show
        for(Font font : new Font[]{Fonts.def, Fonts.outline}) for(char ch : (CharacterOverlay.chars + "z\u0131\u017f\u00b5\u00e9\u00ff'").toCharArray())
            if(font.getData().getGlyph(ch) == null || ch != 'a' && ch != 'b' && ch != 'c') font.getData().setGlyph(ch, font.getData().getGlyph(ch % 2 == 0 ? 'b' : 'a'));
        Vars.state = new GameState();
        StringJoiner words = new StringJoiner(", ", "{", "}"), typed = new StringJoiner(", ", "[", "]"), config = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < texts.length; i += 2) words.add(str(texts[i]) + ": " + str(texts[i + 1]));
        for(String text : typed()) typed.add(str(text));
        for(Object value : configs) config.add(value == null ? "false" : value instanceof String s ? str(s) : value.toString());
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}");
        cases.add("\"colors\": " + play(colors()));
        cases.add("\"letters\": " + play(field(new CharacterOverlay("shown-letters"))));
        cases.add("\"runes\": " + play(field(new RuneOverlay("shown-runes"))));
        cases.add("\"separators\": " + play(separators()));
        cases.add("\"products\": " + play(products()));
        StringJoiner products = new StringJoiner(", ", "[", "]");
        for(Object[] made : sized) products.add("[" + str((String)made[0]) + ", " + made[1] + ", " + Float.floatToIntBits((Float)made[2]) + "]");
        out.add("\"products\": " + products);
        out.add("\"cases\": " + cases).add("\"texts\": " + words).add("\"typed\": " + typed).add("\"configs\": " + config).add("\"ores\": " + ores()).add("\"bars\": " + bars());
    }
}

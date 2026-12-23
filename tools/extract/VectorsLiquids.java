// Rodustry: original file (GPL-3.0).
// The liquids lane's test vectors (docs/LANES.md): what upstream's consumers do to a building for generated inputs,
// written to RODUSTRY_OUT/vectors/liquids-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsLiquids.java
//
// Floats are written as their bits (Float.floatToRawIntBits), so the specs compare them exactly. Content is written as
// its id within its type.
package rodustry;

import arc.*;
import arc.func.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.consumers.*;
import mindustry.world.meta.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsLiquids{
    static final int seed = 20261223;

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        headless(() -> {
            save(dir, "consumers", consumers());
        });
    }

    static void save(java.nio.file.Path dir, String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve("liquids-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    interface Run{
        void run() throws Exception;
    }

    /** Boots the game headless, as upstream's ApplicationTests do, and runs this once its content is loaded. */
    static void headless(Run run) throws Exception{
        Throwable[] error = {null};
        boolean[] done = {false};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new arc.files.Fi(
                        java.nio.file.Files.createTempDirectory("rodustry-vectors").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new mindustry.core.FileTree();
                    Vars.init();
                    Vars.world = new mindustry.core.World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new mindustry.core.Logic());
                    add(Vars.netServer = new mindustry.core.NetServer());
                    Vars.content.init();
                    run.run();
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new arc.backend.headless.HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new Exception(error[0]);
    }

    /** A JSON array: floats as bits, booleans as true or false, strings quoted, nested rows as they are. */
    static String row(Object... values){
        StringJoiner join = new StringJoiner(", ", "[", "]");
        for(Object v : values) join.add(json(v));
        return join.toString();
    }

    static String json(Object v){
        if(v instanceof Float f) return Integer.toString(Float.floatToRawIntBits(f));
        if(v instanceof float[] a){
            StringJoiner join = new StringJoiner(", ", "[", "]");
            for(float f : a) join.add(json(f));
            return join.toString();
        }
        if(v instanceof int[] a) return Arrays.toString(a);
        if(v instanceof String s) return s.startsWith("[") || s.startsWith("{") ? s : "\"" + s + "\"";
        return String.valueOf(v);
    }

    /** A JSON object from its keys and values. */
    static String object(Object... pairs){
        StringJoiner join = new StringJoiner(", ", "{", "}");
        for(int i = 0; i < pairs.length; i += 2) join.add("\"" + pairs[i] + "\": " + json(pairs[i + 1]));
        return join.toString();
    }

    static String rows(List<String> rows){
        return "[\n" + String.join(",\n", rows) + "\n]\n";
    }

    // ---- consumers ----

    /** A building whose time, efficiency and trigger state are given, and that logs its damage. */
    static class Probe extends Building{
        float edelta, delta, scale;
        boolean trigger, consumes;
        PayloadSeq payloads = new PayloadSeq();
        List<String> log = new ArrayList<>();

        @Override public float edelta(){ return edelta; }
        @Override public float delta(){ return delta; }
        @Override public float efficiencyScale(){ return scale; }
        @Override public boolean consumeTriggerValid(){ return trigger; }
        @Override public boolean shouldConsume(){ return consumes; }
        @Override public PayloadSeq getPayloads(){ return payloads; }
        @Override public void damage(float amount){ log.add(row("damage", amount)); }
    }

    /** A multiplier that gives its values in turn, so a call more or less changes what follows. */
    static class Turns implements Floatf<Building>{
        float[] values;
        int at;

        @Override public float get(Building b){ return values[at++ % values.length]; }
    }

    static String state(Probe p){
        List<String> liquids = new ArrayList<>(), items = new ArrayList<>(), payloads = new ArrayList<>();
        for(Liquid l : Vars.content.liquids()) if(p.liquids.get(l) != 0) liquids.add(row((int)l.id, p.liquids.get(l)));
        for(Item i : Vars.content.items()) if(p.items.get(i) != 0) items.add(row((int)i.id, p.items.get(i)));
        for(ContentType type : new ContentType[]{ContentType.block, ContentType.unit}){
            for(Content c : Vars.content.getBy(type)){
                int count = p.payloads.get((UnlockableContent)c);
                if(count != 0) payloads.add(row(type.name(), (int)c.id, count));
            }
        }
        return row((int)p.liquids.current().id, liquids.toString(), p.items.total(), items.toString(),
            p.payloads.total(), payloads.toString());
    }

    /** Stats that log the calls that carry numbers instead of keeping what they show. */
    static class Shown extends Stats{
        List<String> log = new ArrayList<>();

        @Override public void add(Stat stat, float value, StatUnit unit){ log.add(row(stat.name, value, unit.name)); }
        @Override public void add(Stat stat, Liquid liquid, float amount, boolean perSecond){ log.add(row(stat.name, (int)liquid.id, amount, perSecond)); }
        @Override public void add(Stat stat, StatValue value){ log.add(row(stat.name)); }
    }

    static int[] ids(Seq<? extends Content> all, Boolf<Content> pred){
        IntSeq out = new IntSeq();
        for(Content c : all) if(pred.get(c)) out.add(c.id);
        return out.toArray();
    }

    static int[] marked(boolean[] filter){
        IntSeq out = new IntSeq();
        for(int i = 0; i < filter.length; i++) if(filter[i]) out.add(i);
        return out.toArray();
    }

    static float pick(Rand rand, float... from){
        return from[rand.random(from.length - 1)];
    }

    /** A rate or an amount a tick: a round number, a repeating fraction, a tiny one or any float. */
    static float amount(Rand rand){
        return switch(rand.random(3)){
            case 0 -> pick(rand, 0.1f, 0.2f, 0.25f, 0.5f, 1f, 2f);
            case 1 -> rand.random(1, 60) / 60f;
            case 2 -> rand.random(0.0001f, 0.01f);
            default -> rand.random(0.001f, 3f);
        };
    }

    static String consumers(){
        Rand rand = new Rand(seed);
        List<String> cases = new ArrayList<>();
        Seq<Item> items = Vars.content.items();
        Seq<Liquid> liquids = Vars.content.liquids();
        // the game's own, without the probe
        Seq<Block> blocks = Vars.content.blocks().copy();
        // without the unit types BuildTurret's init makes, which the port doesn't make yet
        Seq<UnitType> units = Vars.content.units().select(u -> !u.name.startsWith("turret-unit-"));
        Block block = new Block("rodustry-probe"){};
        String[] kinds = {"liquid", "liquidFilter", "coolant", "liquidFlammable", "liquids", "liquidsDynamic", "items",
            "itemDynamic", "itemFilter", "itemList", "charged", "explosive", "flammable", "radioactive", "explode",
            "payloads", "payloadDynamic", "payloadFilter", "power", "powerCondition", "powerDynamic", "base"};

        for(String kind : kinds){
            // the liquid consumers and power round at every step, which takes more cases to see
            for(int n = 0; n < (kind.startsWith("liquid") || kind.equals("power") ? 160 : 40); n++){
                Probe p = new Probe();
                p.liquids = new LiquidModule();
                p.items = new ItemModule();
                p.power = new PowerModule();
                p.edelta = rand.chance(0.1) ? 0f : rand.chance(0.1) ? 0.00000001f : rand.chance(0.05) ? 0.00000002f : rand.chance(0.3) ? 1f : rand.random(0.01f, 4f);
                p.delta = rand.chance(0.3) ? 1f : rand.random(0.1f, 20f);
                p.scale = rand.chance(0.5) ? 1f : rand.random(0f, 3f);
                p.trigger = rand.chance(0.15);
                p.consumes = rand.chance(0.5);
                p.power.status = rand.chance(0.3) ? 1f : rand.random(1f);
                p.x = rand.range(1000f);
                p.y = rand.range(1000f);

                Turns turns = new Turns();
                turns.values = new float[rand.random(1, 3)];
                for(int i = 0; i < turns.values.length; i++){
                    turns.values[i] = switch(rand.random(4)){
                        case 0 -> 0.5f;
                        case 1 -> rand.random(1, 9) / (float)rand.random(1, 9);
                        // an amount of 1 to 8 times this is a half once it is a float, and just off it as a double
                        case 2 -> (rand.random(0, 6) + 0.5f) / rand.random(1, 8);
                        case 3 -> rand.random(0.1f, 4f);
                        default -> 1f;
                    };
                }

                Item[] someItems = new Item[rand.random(1, 4)];
                for(int i = 0; i < someItems.length; i++) someItems[i] = items.random(rand);
                Liquid[] someLiquids = new Liquid[rand.random(1, 3)];
                for(int i = 0; i < someLiquids.length; i++) someLiquids[i] = liquids.random(rand);
                boolean usesLiquids = kind.startsWith("liquid") || kind.equals("coolant");
                boolean usesItems = !usesLiquids && !kind.startsWith("payload") && !kind.startsWith("power");

                // what it holds: mostly what is asked for, so consumers meet more than an empty building
                List<String> gives = new ArrayList<>();
                for(int i = usesLiquids || rand.chance(0.2) ? rand.random(0, 5) : 0; i > 0; i--){
                    Liquid liquid = rand.chance(0.6) ? someLiquids[rand.random(someLiquids.length - 1)] : liquids.random(rand);
                    float amount = rand.chance(0.2) ? 0f : rand.chance(0.4) ? amount(rand) : rand.random(0f, 60f);
                    if(rand.chance(0.7)){
                        p.liquids.add(liquid, amount);
                        gives.add(row("add", (int)liquid.id, amount));
                    }else{
                        p.liquids.set(liquid, amount);
                        gives.add(row("set", (int)liquid.id, amount));
                    }
                }
                for(int i = usesItems || rand.chance(0.2) ? rand.random(0, 5) : 0; i > 0; i--){
                    Item item = rand.chance(0.7) ? someItems[rand.random(someItems.length - 1)] : items.random(rand);
                    int amount = rand.random(1, 20);
                    p.items.add(item, amount);
                    gives.add(row("item", (int)item.id, amount));
                }

                Seq<UnlockableContent> goods = new Seq<>();
                for(int i = rand.random(1, 4); i > 0; i--){
                    goods.add(rand.chance(0.5) ? blocks.random(rand) : units.random(rand));
                }
                if(kind.startsWith("payload")){
                    for(int i = rand.random(0, 5); i > 0; i--){
                        UnlockableContent content = goods.random(rand);
                        int amount = rand.random(1, 9);
                        p.payloads.add(content, amount);
                        gives.add(row("payload", content.getContentType().name(), (int)content.id, amount));
                    }
                }

                float a = amount(rand), min = pick(rand, 0.1f, 0.2f, 0.25f, 0.5f, 1f);
                LiquidStack[] liquidStacks = new LiquidStack[someLiquids.length];
                List<String> liquidRows = new ArrayList<>();
                for(int i = 0; i < liquidStacks.length; i++){
                    liquidStacks[i] = new LiquidStack(someLiquids[i], amount(rand));
                    liquidRows.add(row((int)someLiquids[i].id, liquidStacks[i].amount));
                }
                ItemStack[] itemStacks = new ItemStack[someItems.length];
                List<String> itemRows = new ArrayList<>();
                for(int i = 0; i < itemStacks.length; i++){
                    itemStacks[i] = new ItemStack(someItems[i], rand.random(1, 8));
                    itemRows.add(row((int)someItems[i].id, itemStacks[i].amount));
                }
                Seq<PayloadStack> payloadStacks = new Seq<>();
                List<String> payloadRows = new ArrayList<>();
                for(UnlockableContent c : goods){
                    int amount = rand.random(1, 4);
                    payloadStacks.add(new PayloadStack(c, amount));
                    payloadRows.add(row(c.getContentType().name(), (int)c.id, amount));
                }

                String args;
                Consume consume;
                switch(kind){
                    case "liquid" -> {
                        consume = new ConsumeLiquid(someLiquids[0], a);
                        args = row((int)someLiquids[0].id, a);
                    }
                    case "liquidFilter" -> {
                        ObjectSet<Liquid> set = ObjectSet.with(someLiquids);
                        consume = new ConsumeLiquidFilter(set::contains, a);
                        args = row(ids(liquids, l -> set.contains((Liquid)l)), a);
                    }
                    case "coolant" -> {
                        boolean allowLiquid = rand.chance(0.7), allowGas = rand.chance(0.5);
                        var coolant = new ConsumeCoolant(a, allowLiquid, allowGas);
                        coolant.maxTemp = pick(rand, 0.5f, 0.4f, 0.25f, 1f);
                        coolant.maxFlammability = pick(rand, 0.1f, 0.3f, 2f);
                        consume = coolant;
                        args = row(a, allowLiquid, allowGas, coolant.maxTemp, coolant.maxFlammability);
                    }
                    case "liquidFlammable" -> {
                        consume = new ConsumeLiquidFlammable(min, a);
                        args = row(min, a);
                    }
                    case "liquids" -> {
                        consume = new ConsumeLiquids(liquidStacks);
                        args = liquidRows.toString();
                    }
                    case "liquidsDynamic" -> {
                        consume = new ConsumeLiquidsDynamic(b -> liquidStacks);
                        args = liquidRows.toString();
                    }
                    case "items" -> {
                        consume = new ConsumeItems(itemStacks);
                        args = itemRows.toString();
                    }
                    case "itemDynamic" -> {
                        consume = new ConsumeItemDynamic(b -> itemStacks);
                        args = itemRows.toString();
                    }
                    case "itemFilter" -> {
                        ObjectSet<Item> set = ObjectSet.with(someItems);
                        consume = new ConsumeItemFilter(set::contains);
                        args = json(ids(items, i -> set.contains((Item)i)));
                    }
                    case "itemList" -> {
                        var list = new ConsumeItemList(someItems);
                        Object[] mults = new Object[someItems.length / 2 * 2];
                        List<String> multRows = new ArrayList<>();
                        for(int i = 0; i < mults.length; i += 2){
                            float mult = rand.random(0.1f, 3f);
                            mults[i] = someItems[i / 2];
                            mults[i + 1] = mult;
                            multRows.add(row((int)someItems[i / 2].id, mult));
                        }
                        list.setMultipliers(mults);
                        consume = list;
                        args = row(ids(items, i -> Structs.contains(someItems, (Item)i)), multRows.toString());
                    }
                    case "charged" -> { consume = new ConsumeItemCharged(min); args = row(min); }
                    case "explosive" -> { consume = new ConsumeItemExplosive(min); args = row(min); }
                    case "flammable" -> { consume = new ConsumeItemFlammable(min); args = row(min); }
                    case "radioactive" -> { consume = new ConsumeItemRadioactive(min); args = row(min); }
                    case "explode" -> {
                        var explode = new ConsumeItemExplode(min / 5f);
                        explode.baseChance = pick(rand, 0.06f, 0.5f, 5f);
                        explode.damage = pick(rand, 4f, 7.5f);
                        explode.explodeEffect = new Effect(){
                            @Override
                            public void at(float x, float y){
                                p.log.add(row("effect", x, y));
                            }
                        };
                        p.block = blocks.random(rand);
                        consume = explode;
                        args = row(min / 5f, explode.baseChance, explode.damage, (int)p.block.id);
                    }
                    case "payloads" -> {
                        consume = new ConsumePayloads(payloadStacks);
                        args = payloadRows.toString();
                    }
                    case "payloadDynamic" -> {
                        consume = new ConsumePayloadDynamic(b -> payloadStacks);
                        args = payloadRows.toString();
                    }
                    case "payloadFilter" -> {
                        consume = new ConsumePayloadFilter(goods::contains);
                        args = payloadRows.toString();
                    }
                    case "power" -> {
                        float usage = amount(rand), capacity = rand.random(1f, 5000f);
                        boolean buffered = rand.chance(0.5);
                        consume = new ConsumePower(usage, capacity, buffered);
                        args = row(usage, capacity, buffered);
                    }
                    case "powerCondition" -> {
                        consume = new ConsumePowerCondition(a, b -> ((Probe)b).consumes);
                        args = row(a);
                    }
                    case "powerDynamic" -> {
                        float displayed = rand.chance(0.3) ? 0f : amount(rand);
                        consume = new ConsumePowerDynamic(displayed, b -> b.power.status * a);
                        args = row(displayed, a);
                    }
                    default -> {
                        consume = new Consume(){};
                        args = "[]";
                    }
                }
                consume.multiplier = turns;

                String before = state(p);
                block.hasItems = block.acceptsItems = block.hasLiquids = block.hasPower = false;
                block.itemFilter = new boolean[items.size];
                block.liquidFilter = new boolean[liquids.size];
                consume.apply(block);
                String applied = row(block.hasItems, block.acceptsItems, block.hasLiquids, block.hasPower,
                    marked(block.itemFilter), marked(block.liquidFilter));

                // each step's result, and what the building holds after it
                List<String> steps = new ArrayList<>();
                int randSeed = rand.random(1, 1000000);
                Mathf.rand.setSeed(randSeed);
                for(int step = 0; step < 3; step++){
                    float efficiency = consume.efficiency(p), multiplier = consume.efficiencyMultiplier(p);
                    consume.update(p);
                    String updated = state(p);
                    float again = consume.efficiency(p);
                    consume.trigger(p);
                    float power = consume instanceof ConsumePower c ? c.requestedPower(p) : 0f;
                    steps.add(row(efficiency, multiplier, updated, again, state(p), power, turns.at));
                }
                Shown shown = new Shown();
                if(rand.chance(0.3)) consume.boost();
                consume.display(shown);
                int[] consumed = consume instanceof ConsumeLiquidBase base ? ids(liquids, l -> base.consumes((Liquid)l)) : new int[0];

                cases.add(object("kind", kind, "args", args, "edelta", p.edelta, "delta", p.delta, "scale", p.scale,
                    "trigger", p.trigger, "shouldConsume", p.consumes, "status", p.power.status, "x", p.x, "y", p.y,
                    "multiplier", turns.values, "gives", gives.toString(), "seed", randSeed, "before", before,
                    "applied", applied, "ignore", consume.ignore(), "booster", consume.booster, "display", shown.log.toString(), "consumes", consumed, "steps", steps.toString(),
                    "log", p.log.toString()));
            }
        }
        return rows(cases);
    }
}

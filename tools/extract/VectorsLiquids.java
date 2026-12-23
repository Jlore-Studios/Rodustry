// Rodustry: original file (GPL-3.0).
// The liquids lane's test vectors (docs/LANES.md): what upstream's consumers do to a building for generated inputs, and
// what each method of the liquid and pump buildings does with what it calls given, written to RODUSTRY_OUT/vectors/liquids-<name>.json. Run it as Vectors.java is run:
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
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.distribution.*;
import mindustry.world.blocks.liquid.*;
import mindustry.world.blocks.production.*;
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
            save(dir, "buildings", buildings());
            save(dir, "techtree", techtree());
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

    /** What a tech node keeps in the settings of what has been paid for it, and each sector's submission. */
    static String techtree(){
        Rand rand = new Rand(seed + 3);
        Seq<TechTree.TechNode> nodes = TechTree.all.select(n -> n.requirements.length > 0);
        List<String> settings = new ArrayList<>();
        for(int n = 0; n < 60; n++){
            TechTree.TechNode node = nodes.random(rand);
            List<String> before = new ArrayList<>(), read = new ArrayList<>(), paid = new ArrayList<>(), saved = new ArrayList<>(), reset = new ArrayList<>();
            for(ItemStack stack : node.requirements){
                String key = "req-" + node.content.name + "-" + stack.item.name;
                Core.settings.remove(key);
                int amount = rand.chance(0.4) ? -1 : rand.random(0, stack.amount);
                if(amount >= 0) Core.settings.put(key, amount);
                before.add(amount + "");
            }
            node.setupRequirements(node.requirements);
            for(ItemStack stack : node.finishedRequirements){
                read.add(stack.amount + "");
                stack.amount = rand.chance(0.3) ? 0 : rand.chance(0.3) ? stack.amount : rand.random(1, 5000);
                paid.add(stack.amount + "");
            }
            node.save();
            // A key that isn't there is -1.
            for(ItemStack stack : node.finishedRequirements) saved.add(Core.settings.getInt("req-" + node.content.name + "-" + stack.item.name, -1) + "");
            node.reset();
            for(ItemStack stack : node.finishedRequirements) reset.add(Core.settings.getInt("req-" + node.content.name + "-" + stack.item.name, -1) + "");
            settings.add(object("node", TechTree.all.indexOf(node, true), "before", before.toString(), "read", read.toString(), "paid", paid.toString(),
                "saved", saved.toString(), "reset", reset.toString()));
            for(ItemStack stack : node.requirements) Core.settings.remove("req-" + node.content.name + "-" + stack.item.name);
            node.setupRequirements(node.requirements);
        }

        List<String> threads = new ArrayList<>();
        for(Planet planet : new Planet[]{Planets.serpulo, Planets.erekir}){
            for(Sector sector : planet.sectors){
                boolean base = sector.generateEnemyBase;
                String as = mindustry.maps.SectorSubmissions.getSectorThread(sector);
                sector.generateEnemyBase = !base;
                String other = mindustry.maps.SectorSubmissions.getSectorThread(sector);
                sector.generateEnemyBase = base;
                threads.add(object("planet", planet.name, "id", sector.id, "base", base, "thread", as == null ? "" : as, "other", other == null ? "" : other));
            }
        }
        return "{\"settings\": " + rows(settings) + ", \"threads\": " + rows(threads) + "}\n";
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

    // ---- the buildings of world/blocks/liquid, Pump, SolidPump and Fracker ----

    /** What a building under test is given for the methods it calls, and what it called. */
    static class Given{
        float edelta, delta;
        boolean timer;
        List<String> log = new ArrayList<>();

        void step(Rand rand){
            delta = rand.chance(0.3) ? 1f : rand.random(0.05f, 6f);
            edelta = rand.chance(0.1) ? 0f : rand.chance(0.3) ? delta : rand.random(0.01f, 6f);
            timer = rand.chance(0.7);
            Time.delta = rand.chance(0.4) ? 1f : rand.random(0.1f, 5f);
        }

        String take(){
            String all = "[" + String.join(", ", log) + "]";
            log.clear();
            return all;
        }
    }

    static String liquidId(Liquid liquid){
        return liquid == null ? "-1" : Integer.toString(liquid.id);
    }

    static float held(Rand rand, float capacity){
        return switch(rand.random(11)){
            case 0 -> 0f;
            case 1 -> capacity;
            case 2 -> capacity - rand.random(0f, 0.02f);
            case 3 -> rand.random(0f, 0.0002f);
            case 4 -> rand.random(0.19f, 0.21f);
            case 5 -> 0.2f;
            // on a threshold, or the next float to it
            case 6 -> beside(rand, 0.0001f);
            case 7 -> beside(rand, capacity - 0.01f);
            case 8 -> beside(rand, capacity - 0.001f);
            default -> rand.random(capacity);
        };
    }

    static float beside(Rand rand, float value){
        int to = rand.random(2);
        return to == 0 ? value : to == 1 ? Math.nextUp(value) : Math.nextDown(value);
    }

    static float efficiency(Rand rand){
        return rand.chance(0.25) ? 0f : rand.chance(0.4) ? 1f : rand.random(0.01f, 2.5f);
    }

    static String buildings(){
        Rand rand = new Rand(seed + 1);
        Seq<Liquid> liquids = Vars.content.liquids();
        Conduit conduit = new Conduit("rodustry-conduit");
        LiquidRouter router = new LiquidRouter("rodustry-router");
        Pump pump = new Pump("rodustry-pump");
        SolidPump solid = new SolidPump("rodustry-solid");
        Fracker fracker = new Fracker("rodustry-fracker");
        ArmoredConduit armored = new ArmoredConduit("rodustry-armored");
        LiquidJunction junction = new LiquidJunction("rodustry-junction");
        List<String> cases = new ArrayList<>();

        for(int n = 0; n < 80; n++){
            Given given = new Given();
            Conduit.ConduitBuild b = conduit.new ConduitBuild(){
                @Override public boolean timer(int index, float ticks){
                    given.log.add(row("timer", index == conduit.timerFlow, ticks));
                    return given.timer;
                }
                @Override public float moveLiquidForward(boolean leaks, Liquid liquid){
                    given.log.add(row("moveLiquidForward", leaks, (int)liquid.id));
                    return 0f;
                }
                @Override public void noSleep(){ given.log.add(row("noSleep")); }
                @Override public void sleep(){ given.log.add(row("sleep")); }
            };
            conduit.liquidCapacity = rand.random(5f, 60f);
            conduit.leaks = rand.chance(0.5);
            b.liquids = new LiquidModule();
            b.smoothLiquid = rand.random(1f);
            float smooth = b.smoothLiquid;
            List<String> steps = new ArrayList<>();
            for(int i = 0; i < 4; i++){
                given.step(rand);
                Liquid liquid = liquids.random(rand);
                float amount = held(rand, conduit.liquidCapacity);
                b.liquids.reset(liquid, amount);
                b.updateTile();
                steps.add(row(Time.delta, given.timer, (int)liquid.id, amount, b.smoothLiquid, given.take()));
            }
            cases.add(object("kind", "conduit", "capacity", conduit.liquidCapacity, "leaks", conduit.leaks, "smooth", smooth,
                "steps", steps.toString()));
        }

        for(int n = 0; n < 6; n++){
            Given given = new Given();
            LiquidRouter.LiquidRouterBuild b = router.new LiquidRouterBuild(){
                @Override public void dumpLiquid(Liquid liquid){ given.log.add(row("dumpLiquid", (int)liquid.id)); }
            };
            b.liquids = new LiquidModule();
            Liquid liquid = liquids.random(rand);
            b.liquids.add(liquid, 3f);
            b.updateTile();
            cases.add(object("kind", "router", "liquid", (int)liquid.id, "log", given.take()));
        }

        for(int n = 0; n < 160; n++){
            Given given = new Given();
            Liquid drop = rand.chance(0.12) ? null : liquids.random(rand);
            pump.liquidCapacity = rand.random(5f, 200f);
            pump.pumpAmount = rand.random(0.05f, 1.5f);
            pump.consumeTime = rand.chance(0.4) ? rand.random(1, 3) : rand.random(1f, 20f);
            pump.warmupSpeed = rand.random(0.005f, 0.3f);
            Pump.PumpBuild b = pump.new PumpBuild(){
                @Override public void dumpLiquid(Liquid liquid){ given.log.add(row("dumpLiquid", (int)liquid.id)); }
                @Override public void consume(){ given.log.add(row("consume")); }
                @Override public float delta(){ return given.delta; }
                @Override public float edelta(){ return given.edelta; }
            };
            b.liquids = new LiquidModule();
            b.liquidDrop = drop;
            b.amount = rand.chance(0.1) ? 0f : rand.random(1, 9) * (rand.chance(0.5) ? 1f : rand.random(0.5f, 1.5f));
            float amount = b.amount;
            List<String> steps = new ArrayList<>();
            for(int i = 0; i < 6; i++){
                given.step(rand);
                b.efficiency = efficiency(rand);
                b.enabled = rand.chance(0.8);
                float set = rand.chance(0.4) && drop != null ? held(rand, pump.liquidCapacity) : -1f;
                if(set >= 0f) b.liquids.set(drop, set);
                b.updateTile();
                steps.add(row(Time.delta, given.delta, given.edelta, b.efficiency, b.enabled, set, b.warmup, b.totalProgress,
                    b.consTimer, drop == null ? 0f : b.liquids.get(drop), b.warmup(), b.progress(), b.totalProgress(),
                    b.shouldConsume(), (float)b.sense(mindustry.logic.LAccess.efficiency),
                    (float)b.sense(mindustry.logic.LAccess.totalLiquids), given.take()));
            }
            b.pickedUp();
            cases.add(object("kind", "pump", "drop", liquidId(drop), "capacity", pump.liquidCapacity, "pumpAmount", pump.pumpAmount,
                "consumeTime", pump.consumeTime, "warmupSpeed", pump.warmupSpeed, "amount", amount, "steps", steps.toString(),
                "picked", b.amount));
        }

        for(int n = 0; n < 240; n++){
            boolean fracks = n % 2 == 1;
            Given given = new Given();
            SolidPump block = fracks ? fracker : solid;
            // the environment's value of an attribute, which env() reads
            Attribute attribute = rand.chance(0.3) ? null : Attribute.water;
            float env = attribute == null ? 0f : rand.chance(0.3) ? 0f : rand.range(1.5f);
            Vars.state.envAttrs.set(Attribute.water, env);
            block.size = rand.random(1, 5);
            block.attribute = attribute;
            block.result = liquids.random(rand);
            block.liquidCapacity = rand.random(5f, 100f);
            block.pumpAmount = rand.random(0.05f, 1.5f);
            block.updateEffectChance = rand.chance(0.3) ? 0f : rand.random(0.02f, 0.6f);
            block.updateEffect = new Effect(){
                @Override public void at(float x, float y){ given.log.add(row("effect", x, y)); }
            };
            fracker.itemUseTime = rand.chance(0.4) ? rand.random(1, 3) : rand.random(1f, 12f);
            SolidPump.SolidPumpBuild b;
            if(fracks){
                b = fracker.new FrackerBuild(){
                    @Override public void dumpLiquid(Liquid liquid){ given.log.add(row("dumpLiquid", (int)liquid.id)); }
                    @Override public void consume(){ given.log.add(row("consume")); }
                    @Override public float delta(){ return given.delta; }
                    @Override public float edelta(){ return given.edelta; }
                };
            }else{
                b = solid.new SolidPumpBuild(){
                    @Override public void dumpLiquid(Liquid liquid){ given.log.add(row("dumpLiquid", (int)liquid.id)); }
                    @Override public float delta(){ return given.delta; }
                    @Override public float edelta(){ return given.edelta; }
                };
            }
            b.liquids = new LiquidModule();
            b.x = rand.range(2000f);
            b.y = rand.range(2000f);
            b.boost = rand.range(2f);
            b.validTiles = rand.random(1.2f);
            float boost = b.boost, valid = b.validTiles;
            int randSeed = rand.random(1, 1000000);
            Mathf.rand.setSeed(randSeed);
            List<String> steps = new ArrayList<>();
            for(int i = 0; i < 8; i++){
                given.step(rand);
                b.efficiency = efficiency(rand);
                float set = rand.chance(0.3) ? held(rand, block.liquidCapacity) : -1f;
                if(set >= 0f) b.liquids.set(block.result, set);
                b.updateTile();
                steps.add(row(Time.delta, given.delta, given.edelta, b.efficiency, set, b.warmup, b.pumpTime, b.lastPump,
                    b.typeLiquid(), liquidId(b.liquidDrop), b.warmup(), b.totalProgress(), b.shouldConsume(),
                    (float)b.sense(mindustry.logic.LAccess.efficiency), (float)b.sense(mindustry.logic.LAccess.totalLiquids),
                    b instanceof Fracker.FrackerBuild f ? f.accumulator : 0f, given.take()));
            }
            b.pickedUp();
            cases.add(object("kind", fracks ? "fracker" : "solidPump", "size", block.size, "hasAttribute", attribute != null, "env", env,
                "result", (int)block.result.id, "capacity", block.liquidCapacity, "pumpAmount", block.pumpAmount,
                "chance", block.updateEffectChance, "itemUseTime", fracker.itemUseTime, "x", b.x, "y", b.y, "boost", boost,
                "validTiles", valid, "seed", randSeed, "steps", steps.toString(), "picked", row(b.boost, b.validTiles)));
        }
        Vars.state.envAttrs.clear();
        Time.delta = 1f;

        // who may pour into a building: the source's block, its place around the building, and its proximity
        Block[] sources = {Blocks.conduit, Blocks.platedConduit, Blocks.reinforcedBridgeConduit, Blocks.liquidJunction,
            Blocks.liquidRouter, Blocks.bridgeConduit, Blocks.mechanicalPump};
        for(int n = 0; n < 600; n++){
            Given given = new Given();
            String kind = new String[]{"conduit", "armored", "router"}[n % 3];
            Building b = switch(kind){
                case "conduit" -> conduit.new ConduitBuild(){
                    @Override public void noSleep(){ given.log.add(row("noSleep")); }
                };
                case "armored" -> armored.new ArmoredConduitBuild(){
                    @Override public void noSleep(){ given.log.add(row("noSleep")); }
                };
                default -> router.new LiquidRouterBuild();
            };
            b.block = switch(kind){ case "conduit" -> conduit; case "armored" -> armored; default -> router; };
            b.tile = rand.chance(0.06) ? null : new Tile(20, 20);
            b.rotation = rand.random(3);
            b.liquids = new LiquidModule();
            Liquid has = liquids.random(rand), asks = rand.chance(0.6) ? has : liquids.random(rand);
            float amount = held(rand, 20f);
            b.liquids.reset(has, amount);
            Building source = Building.create();
            source.block = sources[rand.random(sources.length - 1)];
            // beside it, or somewhere a bridge or a junction could send from
            int dir = rand.random(3), length = rand.chance(0.8) ? 1 : rand.random(2, 4), across = rand.chance(0.85) ? 0 : 1;
            source.tile = new Tile(20 + arc.math.geom.Geometry.d4x(dir) * length + across, 20 + arc.math.geom.Geometry.d4y(dir) * length);
            boolean near = rand.chance(0.6), itself = rand.chance(0.05);
            if(near) source.proximity.add(b);
            boolean accepts = b.acceptLiquid(itself ? b : source, asks);
            cases.add(object("kind", "accept", "block", kind, "placed", b.tile != null, "rotation", b.rotation, "has", (int)has.id,
                "asks", (int)asks.id, "amount", amount, "source", source.block.name, "sourceX", (int)source.tile.x,
                "sourceY", (int)source.tile.y, "near", near, "itself", itself, "accepts", accepts, "log", given.take()));
        }

        // where a junction sends what comes in
        for(int n = 0; n < 60; n++){
            Given given = new Given();
            boolean exists = rand.chance(0.85), accepts = rand.chance(0.5), isJunction = rand.chance(0.4);
            Building next = new Building(){
                @Override public boolean acceptLiquid(Building source, Liquid liquid){ return accepts; }
                @Override public Building getLiquidDestination(Building from, Liquid liquid){
                    given.log.add(row("destination", from.block == junction, (int)liquid.id));
                    return this;
                }
            };
            next.block = isJunction ? Blocks.reinforcedLiquidJunction : Blocks.liquidRouter;
            LiquidJunction.LiquidJunctionBuild b = junction.new LiquidJunctionBuild(){
                @Override public Building nearby(int rotation){
                    given.log.add(row("nearby", rotation));
                    return exists ? next : null;
                }
            };
            b.block = junction;
            b.tile = new Tile(20, 20);
            b.enabled = rand.chance(0.85);
            Building source = Building.create();
            int dir = rand.random(3);
            source.tile = new Tile(20 + arc.math.geom.Geometry.d4x(dir), 20 + arc.math.geom.Geometry.d4y(dir) + (rand.chance(0.1) ? 5 : 0));
            Liquid liquid = liquids.random(rand);
            Building to = b.getLiquidDestination(source, liquid);
            cases.add(object("kind", "junction", "exists", exists, "accepts", accepts, "isJunction", isJunction, "enabled", b.enabled,
                "sourceX", (int)source.tile.x, "sourceY", (int)source.tile.y, "liquid", (int)liquid.id, "passes", to == next,
                "log", given.take()));
        }

        // what a dragged conduit becomes where it crosses another
        Block[] planned = {Blocks.conduit, Blocks.reinforcedConduit, Blocks.liquidJunction, Blocks.liquidRouter};
        Block[] standing = {Blocks.conduit, Blocks.platedConduit, Blocks.liquidRouter, Blocks.air};
        for(int n = 0; n < 160; n++){
            Conduit asked = (Conduit)(rand.chance(0.7) ? Blocks.conduit : Blocks.reinforcedConduit);
            Block on = standing[rand.chance(0.7) ? 0 : rand.random(standing.length - 1)];
            Building there = Building.create();
            there.rotation = rand.random(3);
            Tile tile = rand.chance(0.05) ? null : new Tile(10, 10){
                @Override public Block block(){ return on; }
            };
            mindustry.entities.units.BuildPlan plan = new mindustry.entities.units.BuildPlan(10, 10, rand.random(-1, 4),
                planned[rand.chance(0.7) ? 0 : rand.random(planned.length - 1)]){
                @Override public Tile tile(){ return tile; }
                @Override public Building build(){ return there; }
            };
            Seq<mindustry.entities.units.BuildPlan> plans = new Seq<>();
            List<String> around = new ArrayList<>();
            for(int dir = 0; dir < 4; dir++){
                if(rand.chance(0.2)) continue;
                var point = arc.math.geom.Geometry.d4(dir);
                Block block = planned[rand.random(planned.length - 1)];
                plans.add(new mindustry.entities.units.BuildPlan(10 + point.x, 10 + point.y, 0, block));
                around.add(row(10 + point.x, 10 + point.y, block.name));
            }
            Block becomes = asked.getReplacement(plan, plans);
            cases.add(object("kind", "replacement", "asked", asked.name, "plan", plan.block.name, "rotation", plan.rotation,
                "exists", tile != null, "on", on.name, "onRotation", there.rotation, "plans", around.toString(),
                "becomes", becomes.name));
        }

        // what a building finds when what is around it changes
        Seq<mindustry.world.blocks.environment.Floor> floors = Vars.content.blocks().select(f ->
            f instanceof mindustry.world.blocks.environment.Floor && (f.asFloor().liquidDrop != null || f.asFloor().isLiquid)).as();
        for(int n = 0; n < 60; n++){
            boolean isSolid = n % 2 == 1;
            Given given = new Given();
            float sum = rand.chance(0.2) ? 0f : rand.range(9f);
            Attribute attribute = rand.chance(0.3) ? null : Attribute.oil;
            int size = rand.random(1, 5);
            List<String> under = new ArrayList<>();
            Seq<Tile> linked = new Seq<>();
            for(int i = 0; i < size * size; i++){
                var ground = rand.chance(0.4) ? Blocks.stone.asFloor() : floors.random(rand);
                under.add(row(ground.name));
                linked.add(new Tile(i, 0){
                    @Override public mindustry.world.blocks.environment.Floor floor(){ return ground; }
                });
            }
            Tile tile = new Tile(20, 30){
                @Override public Seq<Tile> getLinkedTiles(Seq<Tile> out){ return linked; }
            };
            if(isSolid){
                SolidPump block = new SolidPump("rodustry-proximity" + n){
                    @Override public float sumAttribute(Attribute attr, int x, int y){
                        given.log.add(row("sumAttribute", attr == attribute, x, y));
                        return sum;
                    }
                };
                block.size = size;
                block.attribute = attribute;
                block.baseEfficiency = rand.chance(0.5) ? 1f : rand.random(0.1f, 2f);
                SolidPump.SolidPumpBuild b = block.new SolidPumpBuild(){
                    @Override public void noSleep(){ given.log.add(row("noSleep")); }
                };
                b.tile = tile;
                String made = row(b.warmup, b.pumpTime, b.boost, b.validTiles, b.lastPump, b.amount, liquidId(b.liquidDrop));
                b.validTiles = 5f;
                b.onProximityUpdate();
                cases.add(object("kind", "solidProximity", "size", size, "hasAttribute", attribute != null, "sum", sum,
                    "baseEfficiency", block.baseEfficiency, "under", under.toString(), "made", made,
                    "found", row(b.boost, b.validTiles, b.amount, liquidId(b.liquidDrop)), "log", given.take()));
            }else{
                pump.size = size;
                Pump.PumpBuild b = pump.new PumpBuild(){
                    @Override public void noSleep(){ given.log.add(row("noSleep")); }
                };
                b.tile = tile;
                String made = row(b.warmup, b.totalProgress, b.consTimer, b.amount, liquidId(b.liquidDrop));
                b.amount = 7f;
                b.liquidDrop = Liquids.arkycite;
                b.onProximityUpdate();
                cases.add(object("kind", "pumpProximity", "size", size, "under", under.toString(), "made", made,
                    "found", row(b.amount, liquidId(b.liquidDrop)), "log", given.take()));
            }
        }

        Building[] beside = {null, Building.create(), Building.create(), Building.create()};
        String[] besides = {"none", "ours", "theirs", "dry"};
        for(int i = 1; i < 4; i++){
            beside[i].team = i == 2 ? Team.crux : Team.sharded;
            beside[i].block = i == 3 ? Blocks.router : Blocks.liquidRouter;
        }
        for(int n = 0; n < 60; n++){
            Given given = new Given();
            int[] blend = {rand.random(4), rand.chance(0.5) ? 1 : -1, rand.chance(0.5) ? 1 : -1, rand.random(15), rand.random(15)};
            int front = rand.random(3), back = rand.random(3);
            Tile tile = new Tile(20, 20);
            Conduit block = new Conduit("rodustry-blend" + n){
                @Override public int[] buildBlending(Tile on, int rotation, mindustry.entities.units.BuildPlan[] directional, boolean world){
                    given.log.add(row("buildBlending", on == tile, rotation, directional == null, world));
                    return blend;
                }
            };
            Conduit.ConduitBuild b = block.new ConduitBuild(){
                @Override public void noSleep(){ given.log.add(row("noSleep")); }
                @Override public void recache(){ given.log.add(row("recache")); }
                @Override public Building front(){ return beside[front]; }
                @Override public Building back(){ return beside[back]; }
            };
            b.tile = tile;
            b.team = Team.sharded;
            b.rotation = rand.random(3);
            String made = row(b.smoothLiquid, b.blendbits, b.xscl, b.yscl, b.blending, b.capped, b.backCapped);
            b.onProximityUpdate();
            cases.add(object("kind", "conduitProximity", "blend", blend, "front", besides[front], "back", besides[back],
                "rotation", b.rotation, "made", made,
                "found", row(b.blendbits, b.xscl, b.yscl, b.blending, b.capped, b.backCapped), "log", given.take()));
        }

        // what a liquid bridge moves to the bridge it links to, and what it dumps without one
        LiquidBridge bridge = new LiquidBridge("rodustry-bridge");
        for(int n = 0; n < 60; n++){
            Given given = new Given();
            float flow = rand.chance(0.2) ? 0f : rand.chance(0.5) ? beside(rand, 0.05f) : rand.random(3f);
            Building other = Building.create();
            LiquidBridge.LiquidBridgeBuild b = bridge.new LiquidBridgeBuild(){
                @Override public float moveLiquid(Building next, Liquid liquid){
                    given.log.add(row("moveLiquid", next == other, (int)liquid.id));
                    return flow;
                }
                @Override public void dumpLiquid(Liquid liquid, float scaling){
                    given.log.add(row("dumpLiquid", (int)liquid.id, scaling));
                }
            };
            b.liquids = new LiquidModule();
            Liquid liquid = rand.chance(0.1) ? null : liquids.random(rand);
            if(liquid != null) b.liquids.add(liquid, 3f);
            b.warmup = rand.chance(0.5) ? beside(rand, 0.25f) : rand.random(1f);
            b.moved = rand.chance(0.4);
            boolean before = b.moved;
            b.updateTransport(other);
            String moves = given.take();
            b.doDump();
            cases.add(object("kind", "bridge", "liquid", liquidId(liquid), "warmup", b.warmup, "flow", flow, "before", before,
                "moved", b.moved, "moves", moves, "dumps", given.take()));
        }
        return rows(cases);
    }
}

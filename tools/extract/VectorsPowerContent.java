// Rodustry: original file (GPL-3.0).
// The power lane's vectors for ItemSeq and UnlockableContent. Written to RODUSTRY_OUT/vectors/content-methods.json for
// tests/core/type/ContentMethods.spec.luau:
//   "seqs"      ops on four ItemSeqs, picked at random: [op, which one, the item, the amount, the other one, what it
//               answered, what the one is afterwards: toString() and its total]
//   "icons"     [a content's type, its fullOverride, the regions of the atlas, fullIcon, uiIcon]
//   "names"     [the bundle's texts for a content, whether the settings have it unlocked, then its localizedName,
//               description, details, credit and unlocked]
//   "described" [the mod: none, "patch" or its displayed name, the description, displayDescription()]
//   "tabs"      [databaseCategory, databaseTag, shownPlanets, databaseTabs, then the first two and the tabs after
//               postInit(), and isOnPlanet() of each planet and of none]
//   "plain"     [a content's type, whether it is hidden, unlocked and always unlocked, then isBanned(), isHidden(),
//               showUnlock(), logicVisible(), locked(), inlineDescription, hideDetails, hideDatabase, generateIcons,
//               allDatabaseTabs, selectionSize and the length of researchRequirements()]
//   "unlocks"   what an unlock does with settings and without: [op, unlocked, alwaysUnlocked, whether there are settings,
//               what is told and saved, whether it throws, unlocked afterwards]
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsPowerContent.java tools/extract/VectorsView.java
package rodustry;

import arc.*;
import arc.files.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.ctype.*;
import mindustry.game.EventType.*;
import mindustry.mod.*;
import mindustry.mod.Mods.*;
import mindustry.io.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.Paths;
import java.util.*;

public class VectorsPowerContent{
    static final Rand rand = new Rand(909);

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        VectorsView.withContent(() -> {
            var bundle = Core.bundle;
            TextureAtlas atlas = Core.atlas;
            try{
                java.nio.file.Files.write(dir.resolve("content-methods.json"), json().getBytes(StandardCharsets.UTF_8));
            }finally{
                Core.bundle = bundle;
                Core.atlas = atlas;
            }
        });
    }

    static String str(String s){
        if(s == null) return "false";
        StringBuilder b = new StringBuilder("\"");
        for(char ch : s.toCharArray()){
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static String row(Object... values){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(Object value : values) out.add(String.valueOf(value));
        return out.toString();
    }

    static String rows(List<String> rows){
        return "[\n" + String.join(",\n", rows) + "\n]";
    }

    static String strings(Iterable<String> values){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(String value : values) out.add(str(value));
        return out.toString();
    }

    static String json() throws Exception{
        return "{\n\"seqs\": " + seqs() + ",\n\"icons\": " + icons() + ",\n\"names\": " + names() + ",\n\"described\": " + described()
            + ",\n\"tabs\": " + tabs() + ",\n\"plain\": " + plain() + ",\n\"unlocks\": " + unlocks() + "\n}\n";
    }

    static final int[] amounts = {0, 1, 2, 10, 300, -1, -5, 100000, Integer.MAX_VALUE, Integer.MIN_VALUE, Integer.MAX_VALUE - 3};

    static String seqs(){
        List<String> out = new ArrayList<>();
        ItemSeq[] all = {new ItemSeq(), new ItemSeq(), new ItemSeq(), new ItemSeq()};
        String[] ops = {"add", "addOne", "addStack", "addStacks", "addSeq", "addModule", "remove", "removeOne", "removeStack", "set", "set", "min", "clear", "checkNegative",
            "copy", "stacks", "read", "has", "hasAmount", "hasSeq", "get", "each", "iterator", "array", "print"};
        for(int i = 0; i < 700; i++){
            String op = ops[rand.random(ops.length - 1)];
            // Now and then all start anew, or the extremes would be all there is.
            if(i % 50 == 0) for(ItemSeq seq : all) seq.clear();
            int at = rand.random(3), other = rand.random(3);
            Item item = Vars.content.item(rand.random(5));
            int amount = i % 50 < 25 ? rand.random(-20, 400) : amounts[rand.random(amounts.length - 1)];
            ItemSeq seq = all[at], by = all[other];
            StringJoiner told = new StringJoiner(" ");
            switch(op){
                case "add" -> seq.add(item, amount);
                case "addOne" -> seq.add(item);
                case "addStack" -> seq.add(new ItemStack(item, amount));
                case "addStacks" -> seq.add(ItemStack.with(item, amount, Items.lead, 3, item, 2));
                case "addSeq" -> { if(by != seq) seq.add(by); }
                case "addModule" -> {
                    ItemModule module = new ItemModule();
                    module.set(item, amount);
                    module.set(Items.scrap, 7);
                    seq.add(module);
                }
                case "remove" -> seq.remove(item, amount);
                case "removeOne" -> seq.remove(item);
                case "removeStack" -> seq.remove(new ItemStack(item, amount));
                case "set" -> seq.set(item, amount);
                case "min" -> seq.min(amount);
                case "clear" -> seq.clear();
                case "checkNegative" -> seq.checkNegative();
                case "copy" -> all[at] = by.copy();
                case "stacks" -> all[at] = new ItemSeq(by.toSeq());
                case "read" -> all[at] = JsonIO.read(ItemSeq.class, JsonIO.write(by));
                case "has" -> told.add("" + seq.has(item));
                case "hasAmount" -> told.add("" + seq.has(item, amount));
                case "hasSeq" -> told.add("" + seq.has(by));
                case "get" -> told.add("" + seq.get(item));
                case "each" -> seq.each((of, count) -> told.add(of.name).add("" + count));
                case "iterator" -> { for(ItemStack stack : seq) told.add(stack.item.name).add("" + stack.amount); }
                case "array" -> { for(ItemStack stack : seq.toArray()) told.add(stack.item.name).add("" + stack.amount); }
                default -> told.add(String.valueOf(seq));
            }
            out.add(row(str(op), at, str(item.name), amount, other, str(told.toString()), str(all[at].toString()), all[at].total));
        }
        return rows(out);
    }

    static int made;

    /** A content of its own of a type. */
    static UnlockableContent content(String type, String name){
        return switch(type){
            case "item" -> new Item(name);
            case "liquid" -> new Liquid(name);
            case "status" -> new StatusEffect(name);
            default -> new Block(name);
        };
    }

    static String icons(){
        List<String> out = new ArrayList<>();
        // A block's loadIcon does more than this class's.
        String[] types = {"item", "liquid", "status"};
        for(int i = 0; i < 80; i++){
            String type = types[i % 3], name = "content-icon-" + i;
            UnlockableContent of = content(type, name);
            of.fullOverride = rand.chance(0.2) ? null : rand.chance(0.6) ? "" : "override";
            Seq<String> there = new Seq<>();
            for(String region : new String[]{"override", type + "-" + name + "-full", name + "-full", name, type + "-" + name, name + "1", type + "-" + name + "-ui"}) if(rand.chance(0.35)) there.add(region);
            Core.atlas = new TextureAtlas();
            Core.atlas.addRegion("error", new VectorsView.Tex("error", 4, 4), 0, 0, 4, 4);
            for(String region : there) Core.atlas.addRegion(region, new VectorsView.Tex(region, 4, 4), 0, 0, 4, 4);
            Core.atlas.setErrorRegion("error");
            of.loadIcon();
            out.add(row(str(type), str(of.fullOverride), strings(there), str(((TextureAtlas.AtlasRegion)of.fullIcon).name), str(((TextureAtlas.AtlasRegion)of.uiIcon).name)));
        }
        return rows(out);
    }

    static void bundle(ObjectMap<String, String> texts){
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.setProperties(texts);
    }

    static String names(){
        List<String> out = new ArrayList<>();
        String[] types = {"item", "liquid", "status", "block"};
        for(int i = 0; i < 32; i++){
            String type = types[i % 4], name = "content-name-" + i;
            ObjectMap<String, String> texts = new ObjectMap<>();
            Seq<String> there = new Seq<>();
            for(String key : new String[]{"name", "description", "details", "credit"}) if(rand.chance(0.5)){
                texts.put(type + "." + name + "." + key, key + " of it");
                there.add(key);
            }
            bundle(texts);
            boolean unlocked = rand.chance(0.5);
            if(unlocked) Core.settings.put(name + "-unlocked", true);
            UnlockableContent of = content(type, name);
            out.add(row(str(type), strings(there), unlocked, str(of.localizedName), str(of.description), str(of.details), str(of.credit), of.unlockedHost()));
        }
        return rows(out);
    }

    static String described(){
        List<String> out = new ArrayList<>();
        bundle(ObjectMap.of("mod.display", "from {0}!"));
        for(String mod : new String[]{null, "patch", "A mod", "[red]{0}"}) for(String description : new String[]{null, "", "What it is.", "a\nb"}){
            UnlockableContent of = new Item("content-described-" + made++);
            of.description = description;
            if(mod != null){
                ModMeta meta = new ModMeta();
                meta.name = "a-mod";
                meta.displayName = mod;
                of.minfo.mod = mod.equals("patch") ? DataPatcher.dpMod : new LoadedMod(new Fi("a"), new Fi(""), null, null, meta);
            }
            out.add(row(str(mod), str(description), str(of.displayDescription())));
        }
        return rows(out);
    }

    static String planets(ObjectSet<UnlockableContent> of){
        return strings(of.toSeq().map(p -> p.name).sort());
    }

    static String tabs(){
        List<String> out = new ArrayList<>();
        Planet[] some = {Planets.sun, Planets.serpulo, Planets.erekir, Planets.tantros};
        String[] given = {null, "", "turret"};
        for(int i = 0; i < 36; i++){
            UnlockableContent of = content(i % 2 == 0 ? "item" : "liquid", "content-tabs-" + i);
            of.databaseCategory = given[i % 3];
            of.databaseTag = given[i / 3 % 3];
            for(Planet planet : some){
                if(rand.chance(0.3)) of.shownPlanets.add(planet);
                if(rand.chance(0.2)) of.databaseTabs.add(planet);
            }
            String before = str(of.databaseCategory) + ", " + str(of.databaseTag) + ", " + strings(of.shownPlanets.toSeq().map(p -> p.name).sort()) + ", " + planets(of.databaseTabs);
            of.postInit();
            StringJoiner on = new StringJoiner(", ", "[", "]");
            for(Planet planet : some) on.add("" + of.isOnPlanet(planet));
            on.add("" + of.isOnPlanet(null));
            out.add(row(str(of.getContentType().name()), before, str(of.databaseCategory), str(of.databaseTag), planets(of.databaseTabs), on));
        }
        return rows(out);
    }

    static String plain(){
        List<String> out = new ArrayList<>();
        for(int i = 0; i < 16; i++){
            boolean hides = (i & 1) != 0, unlocked = (i & 2) != 0, always = (i & 4) != 0;
            String name = "content-plain-" + i;
            if(unlocked) Core.settings.put(name + "-unlocked", true);
            UnlockableContent of = i < 8 ? new Item(name){
                @Override public boolean isHidden(){ return hides || super.isHidden(); }
            } : new Liquid(name){
                @Override public boolean isHidden(){ return hides || super.isHidden(); }
            };
            of.alwaysUnlocked = always;
            out.add(row(str(i < 8 ? "item" : "liquid"), hides, unlocked, always, of.isBanned(), of.isHidden(), of.showUnlock(), of.logicVisible(), of.locked(), of.inlineDescription,
                of.hideDetails, of.hideDatabase, of.generateIcons, of.allDatabaseTabs, of.selectionSize, of.researchRequirements().length));
        }
        return rows(out);
    }

    static final StringJoiner[] told = {null};

    static class Telling extends Item{
        Telling(String name, boolean unlocked, boolean always){
            super(name);
            this.unlocked = unlocked;
            this.alwaysUnlocked = always;
        }

        @Override
        public void onUnlock(){
            told[0].add("itself " + unlocked);
        }

        boolean now(){
            return unlocked;
        }
    }

    static String unlocks(){
        List<String> out = new ArrayList<>();
        Events.on(UnlockEvent.class, e -> { if(e.content instanceof Telling t) told[0].add("event " + t.now()); });
        Settings settings = Core.settings;
        for(String op : new String[]{"unlock", "quietUnlock", "clearUnlock"}) for(int i = 0; i < 8; i++){
            boolean unlocked = (i & 1) != 0, always = (i & 2) != 0, has = (i & 4) != 0;
            Telling of = new Telling("content-unlock-" + made++, unlocked, always);
            told[0] = new StringJoiner(", ");
            boolean threw = false;
            Core.settings = has ? settings : null;
            try{
                switch(op){
                    case "unlock" -> of.unlock();
                    case "quietUnlock" -> of.quietUnlock();
                    default -> of.clearUnlock();
                }
            }catch(NullPointerException e){
                threw = true;
            }finally{
                Core.settings = settings;
            }
            if(settings.has(of.name + "-unlocked")) told[0].add("saved " + settings.getBool(of.name + "-unlocked"));
            out.add(row(str(op), unlocked, always, has, str(told[0].toString()), threw, of.now()));
        }
        return rows(out);
    }
}

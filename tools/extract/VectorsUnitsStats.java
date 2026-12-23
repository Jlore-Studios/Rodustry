// Rodustry: original file (GPL-3.0).
// What upstream's abilities, weapons and unit types tell the table their stats are shown in, written to
// RODUSTRY_OUT/vectors/units-stats.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUnitsStats.java
//
// The table writes down each call: "+<text>" for add(text), "row", and what its cell is told: "wrap", "width <n>" and
// "with". A weapon's last line is StatValues.ammo's, which isn't the weapon's own: the list ends there with "ammo".
//
// The texts come from two bundles made here: one has every key, the other lacks some. A case says which it has.
// A field the spec sets is {"f": bits}, {"i": int}, {"b": boolean}, {"n": [content type, name]}, or {"e": type} for a
// content with an emoji, which headless content never has.
//
// "mining" has the blocks that a type's stats say it can mine, for each tier, by what else the type can do.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.func.*;
import arc.math.*;
import arc.scene.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.abilities.*;
import mindustry.entities.bullet.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.type.weapons.*;
import mindustry.world.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsUnitsStats{
    static final int seed = 20261225;
    static final Class<?>[] KINDS = {ArmorPlateAbility.class, EmptyDataAbility.class, EnergyFieldAbility.class, ForceFieldAbility.class,
        LiquidExplodeAbility.class, LiquidRegenAbility.class, MoveEffectAbility.class, MoveLightningAbility.class, RegenAbility.class,
        RepairFieldAbility.class, ShieldArcAbility.class, ShieldRegenFieldAbility.class, SpawnDeathAbility.class, StatusFieldAbility.class,
        SuppressionFieldAbility.class, UnitSpawnAbility.class};
    static final Rand rand = new Rand(seed);
    static I18NBundle[] bundles = new I18NBundle[2];
    static Liquid emojiLiquid;
    static StatusEffect emojiStatus;
    static UnitType emojiUnit;

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        boolean[] done = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    java.nio.file.Path data = java.nio.file.Files.createTempDirectory("rodustry-units-stats");
                    Core.settings.setDataDirectory(new Fi(data.toFile()));
                    Vars.headless = true;
                    Vars.net = new Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();

                    String texts = bundles(data);
                    String types = types();
                    // Made last: they are content too.
                    emojiLiquid = new Liquid("emoji-liquid"){
                        @Override public boolean hasEmoji(){ return true; }
                        @Override public String emoji(){ return "<L>"; }
                    };
                    emojiStatus = new StatusEffect("emoji-status"){
                        @Override public boolean hasEmoji(){ return true; }
                        @Override public String emoji(){ return "<S>"; }
                    };
                    emojiUnit = new UnitType("emoji-unit"){
                        @Override public boolean hasEmoji(){ return true; }
                        @Override public String emoji(){ return "<U>"; }
                    };
                    String abilities = abilities(), weapons = weapons(), splashes = splashes(), mining = mining();
                    java.nio.file.Files.write(dir.resolve("units-stats.json"), ("{\"bundles\": " + texts + ",\n\"types\": [\n" + types
                        + "\n],\n\"abilities\": [\n" + abilities + "\n],\n\"weapons\": [\n" + weapons + "\n],\n\"splashes\": [\n" + splashes + "\n],\n\"mining\": [\n" + mining + "\n]}\n").getBytes(StandardCharsets.UTF_8));
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw error[0];
    }

    static String quote(String s){
        return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n") + "\"";
    }

    // The table.

    static final class AmmoReached extends RuntimeException{}

    static final class Told extends Table{
        final List<String> log = new ArrayList<>();

        void say(String what){
            if(StackWalker.getInstance().walk(s -> s.anyMatch(f -> f.getClassName().startsWith("mindustry.world.meta.StatValues")))) throw new AmmoReached();
            log.add(quote(what));
        }

        @Override
        public Cell<Label> add(CharSequence text){
            say("+" + text);
            return new Cell<Label>(){
                @Override public Cell<Label> wrap(){ say("wrap"); return this; }
                @Override public Cell<Label> width(float width){ say("width " + (int)width); return this; }
                @Override public Cell<Label> with(arc.func.Cons<Label> c){ say("with"); return this; }
            };
        }

        @Override
        public Table row(){
            say("row");
            return this;
        }
    }

    interface Show{ void to(Table table); }

    static String told(Show show){
        Told table = new Told();
        try{
            show.to(table);
        }catch(AmmoReached e){
            table.log.add("\"ammo\"");
        }
        return "[" + String.join(", ", table.log) + "]";
    }

    // The bundles.

    static String bundles(java.nio.file.Path data) throws Exception{
        List<String> keys = new ArrayList<>(), texts = new ArrayList<>();
        for(Class<?> kind : KINDS){
            String name = "ability." + kind.getSimpleName().replace("Ability", "").toLowerCase();
            keys.add(name);
            texts.add(kind == UnitSpawnAbility.class ? "Makes {0}" : "The " + name);
            keys.add(name + ".description");
            texts.add("What " + name + " does");
        }
        keys.add("ability.energyfield.healdescription");
        texts.add("What a healing field does");
        for(String s : new String[]{"firingrate", "regen", "pulseregen", "shield", "repairspeed", "deflectchance", "slurpheal", "cooldown", "maxtargets",
            "sametypehealmultiplier", "damagereduction", "minspeed", "duration", "buildtime"}){
            keys.add("ability.stat." + s);
            texts.add("[stat]{0}[lightgray] " + s);
        }
        for(String s : new String[]{"damage", "healpercent", "healamount", "range"}){
            keys.add("bullet." + s);
            texts.add("[stat]{0}[lightgray] " + s);
        }
        keys.add("bullet.splashdamage");
        texts.add("[stat]{0}[lightgray] area ~ [stat]{1}[lightgray] tiles");
        keys.add("weapon.pointdefense");
        texts.add("[stat]Point Defense");
        for(Stat s : new Stat[]{Stat.inaccuracy, Stat.reload, Stat.repairSpeed}){
            keys.add("stat." + s.name.toLowerCase(Locale.ROOT));
            texts.add("Stat " + s.name);
        }
        for(StatUnit s : new StatUnit[]{StatUnit.degrees, StatUnit.perSecond, StatUnit.perLeg}){
            keys.add("unit." + s.name.toLowerCase(Locale.ROOT));
            texts.add("unit " + s.name);
        }
        StringJoiner json = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 2; i++){
            StringBuilder file = new StringBuilder();
            StringJoiner pairs = new StringJoiner(", ", "{", "}");
            for(int k = 0; k < keys.size(); k++){
                if(i == 1 && (keys.get(k).endsWith(".description") ? k % 4 == 1 : rand.random(9) == 0)) continue;
                file.append(keys.get(k)).append(" = ").append(texts.get(k)).append("\n");
                pairs.add(quote(keys.get(k)) + ": " + quote(texts.get(k)));
            }
            java.nio.file.Files.createDirectories(data.resolve("b" + i));
            java.nio.file.Files.write(data.resolve("b" + i).resolve("bundle.properties"), file.toString().getBytes(StandardCharsets.UTF_8));
            bundles[i] = I18NBundle.createBundle(new Fi(data.resolve("b" + i).resolve("bundle").toFile()), Locale.ENGLISH);
            json.add(pairs.toString());
        }
        return json.toString();
    }

    static int bundle(int i){
        Core.bundle = bundles[i % 2];
        return i % 2;
    }

    // Random fields.

    static String number(Object on, Field f) throws Exception{
        if(f.getType() == float.class){
            float v = switch(rand.random(4)){
                case 0 -> f.getName().equals("reload") ? 1f : 0f;
                case 1 -> 1f;
                case 2 -> rand.random(0.0005f, 0.02f);
                case 3 -> rand.random(0.2f, 3f);
                default -> rand.random(3f, 4000f);
            };
            f.setFloat(on, v);
            return "{\"f\": " + Float.floatToRawIntBits(v) + "}";
        }else if(f.getType() == int.class){
            int v = rand.random(2) == 0 ? 0 : rand.random(1, rand.random(1) == 0 ? 5 : 4000);
            f.setInt(on, v);
            return "{\"i\": " + v + "}";
        }else{
            boolean v = rand.random(1) == 0;
            f.setBoolean(on, v);
            return "{\"b\": " + v + "}";
        }
    }

    static String set(Object on, String name, Class<?> of) throws Exception{
        Field f = of.getDeclaredField(name);
        f.setAccessible(true);
        return quote(name) + ": " + number(on, f);
    }

    static String content(Object on, Field f, ContentType type, UnlockableContent emoji) throws Exception{
        f.setAccessible(true);
        if(rand.random(2) == 0){
            f.set(on, emoji);
            return "{\"e\": " + quote(type.name()) + "}";
        }
        Seq<UnlockableContent> all = Vars.content.getBy(type);
        UnlockableContent c = rand.random(3) == 0 ? all.first() : all.get(rand.random(Math.min(all.size - 1, 15)));
        f.set(on, c);
        return "{\"n\": [" + quote(type.name()) + ", " + quote(c.name) + "]}";
    }

    static String abilities() throws Exception{
        StringJoiner out = new StringJoiner(",\n");
        int i = 0;
        for(Class<?> kind : KINDS){
            for(int n = 0; n < 24; n++, i++){
                Constructor<?> make = kind.getDeclaredConstructor();
                make.setAccessible(true);
                Ability a = (Ability)make.newInstance();
                StringJoiner fields = new StringJoiner(", ", "{", "}");
                for(Field f : kind.getDeclaredFields()){
                    if(Modifier.isStatic(f.getModifiers()) || Modifier.isFinal(f.getModifiers())) continue;
                    f.setAccessible(true);
                    String value = null;
                    if(f.getType() == float.class || f.getType() == int.class || f.getType() == boolean.class) value = number(a, f);
                    if(f.getType() == Liquid.class) value = content(a, f, ContentType.liquid, emojiLiquid);
                    if(f.getType() == StatusEffect.class) value = content(a, f, ContentType.status, emojiStatus);
                    if(f.getType() == UnitType.class) value = content(a, f, ContentType.unit, emojiUnit);
                    if(value != null) fields.add(quote(f.getName()) + ": " + value);
                }
                int b = bundle(i);
                out.add("{\"kind\": " + quote(kind.getSimpleName()) + ", \"bundle\": " + b + ", \"fields\": " + fields + ", \"name\": " + quote(a.localized())
                    + ", \"key\": " + quote(a.getBundle()) + ", \"told\": " + told(a::addStats) + "}");
            }
        }
        return out.toString();
    }

    static String weapons() throws Exception{
        StringJoiner out = new StringJoiner(",\n");
        Weapon[] kinds = {new Weapon(), new PointDefenseWeapon(), new RepairBeamWeapon()};
        for(int i = 0; i < 90; i++){
            Weapon w = kinds[i % 3].getClass().getDeclaredConstructor().newInstance();
            w.bullet = new BulletType();
            StringJoiner fields = new StringJoiner(", ", "{", "}");
            for(String name : new String[]{"inaccuracy", "reload", "alwaysContinuous", "mirror"}) fields.add(set(w, name, Weapon.class));
            // Off for half of them at least, so that the reload's row shows.
            if(i % 2 == 0) w.alwaysContinuous = false;
            if(w instanceof RepairBeamWeapon) fields.add(set(w, "repairSpeed", RepairBeamWeapon.class));
            String shots = set(w.shoot, "shots", w.shoot.getClass()), kill = set(w.bullet, "killShooter", BulletType.class);
            int b = bundle(i / 3);
            out.add("{\"kind\": " + quote(w.getClass().getSimpleName()) + ", \"bundle\": " + b + ", \"fields\": " + fields + ", \"continuous\": " + w.alwaysContinuous
                + ", \"shoot\": {" + shots + "}, \"bullet\": {" + kill + "}, \"told\": " + told(t -> w.addStats(UnitTypes.dagger, t)) + "}");
        }
        return out.toString();
    }

    static String splash(UnitType type){
        type.checkStats();
        for(var cat : type.stats.toMap().values()){
            var values = cat.get(Stat.legSplashDamage);
            if(values != null) return told(t -> values.first().display(t));
        }
        return "null";
    }

    // The content's own splashes are round numbers.
    static String splashes() throws Exception{
        StringJoiner out = new StringJoiner(",\n");
        for(int i = 0; i < 20; i++){
            StringJoiner fields = new StringJoiner(", ", "{", "}");
            fields.add(set(UnitTypes.toxopid, "legSplashDamage", UnitType.class));
            fields.add(set(UnitTypes.toxopid, "legSplashRange", UnitType.class));
            int b = bundle(i);
            out.add("{\"bundle\": " + b + ", \"fields\": " + fields + ", \"told\": " + splash(UnitTypes.toxopid) + "}");
        }
        return out.toString();
    }

    /** What the stat's display asks of a block: the filter its lambda holds. */
    @SuppressWarnings("unchecked")
    static Boolf<Block> filter(StatValue value) throws Exception{
        for(Field f : value.getClass().getDeclaredFields()){
            f.setAccessible(true);
            if(f.get(value) instanceof Boolf<?> filter) return (Boolf<Block>)filter;
        }
        throw new IllegalStateException("no filter");
    }

    static String mining() throws Exception{
        StringJoiner out = new StringJoiner(",\n");
        UnitType type = UnitTypes.mono;
        int was = type.mineTier;
        boolean floor = type.mineFloor, walls = type.mineWalls;
        for(int i = 0; i < 48; i++){
            type.mineTier = i / 8;
            type.mineFloor = (i & 1) != 0;
            type.mineWalls = (i & 2) != 0;
            boolean doubletap = (i & 4) != 0;
            Core.settings.put("doubletapmine", doubletap);
            type.checkStats();
            String blocks = "null";
            for(var cat : type.stats.toMap().values()){
                var values = cat.get(Stat.mineTier);
                if(values == null) continue;
                StringJoiner names = new StringJoiner(", ", "[", "]");
                Boolf<Block> filter = filter(values.first());
                for(Block block : Vars.content.blocks()) if(filter.get(block)) names.add(quote(block.name));
                blocks = names.toString();
            }
            out.add("{\"tier\": " + type.mineTier + ", \"floor\": " + type.mineFloor + ", \"walls\": " + type.mineWalls + ", \"doubletap\": " + doubletap + ", \"blocks\": " + blocks + "}");
        }
        Core.settings.remove("doubletapmine");
        type.mineTier = was;
        type.mineFloor = floor;
        type.mineWalls = walls;
        return out.toString();
    }

    static String types(){
        StringJoiner out = new StringJoiner(",\n");
        int i = 0;
        for(UnitType type : Vars.content.units()){
            int b = bundle(i++);
            StringJoiner abilities = new StringJoiner(", ", "[", "]"), weapons = new StringJoiner(", ", "[", "]");
            for(Ability a : type.abilities) abilities.add("{\"name\": " + quote(a.localized()) + ", \"told\": " + told(a::addStats) + "}");
            for(Weapon w : type.weapons) weapons.add(told(t -> w.addStats(type, t)));
            String splash = splash(type);
            out.add("{\"type\": " + quote(type.name) + ", \"bundle\": " + b + ", \"abilities\": " + abilities + ", \"weapons\": " + weapons + ", \"splash\": " + splash + "}");
        }
        return out.toString();
    }
}

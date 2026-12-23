// Rodustry: original file (GPL-3.0).
// The game lane's test vectors (docs/LANES.md): what upstream's game classes hold and return for fixed inputs, written
// to RODUSTRY_OUT/vectors/game-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsGame.java
//
// Floats are written as their bits (Float.floatToRawIntBits, unsigned) and longs as 16 hex digits, so the specs
// compare them exactly. Content is written by name and a team by id.
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.world.blocks.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsGame{
    static sun.misc.Unsafe unsafe;

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        Field theUnsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        theUnsafe.setAccessible(true);
        unsafe = (sun.misc.Unsafe)theUnsafe.get(null);

        boot(() -> {
            save(dir, "events", events());
            save(dir, "rules", rules());
            save(dir, "waves", waves());
            save(dir, "indicators", indicators());
        });
    }

    interface Job{
        void run() throws Exception;
    }

    /** Starts the game headless, as upstream's ApplicationTests does, and runs the job on its thread. */
    static void boot(Job job) throws Exception{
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
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();
                    job.run();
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

    static void save(java.nio.file.Path dir, String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve("game-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static String str(String s){
        StringBuilder b = new StringBuilder("\"");
        for(char c : s.toCharArray()){
            if(c == '"' || c == '\\') b.append('\\').append(c);
            else if(c == '\n') b.append("\\n");
            else if(c < 32) b.append(String.format("\\u%04x", (int)c));
            else b.append(c);
        }
        return b.append('"').toString();
    }

    /**
     * A field's value: a float's bits, a boolean or an int as itself, a string, content by name, a team by id, a color
     * by its channels' bits, a collection by its size (a Seq by its items) and an Attributes by its values' bits.
     */
    static String enc(Object v) throws Exception{
        if(v == null) return "null";
        if(v instanceof Float f) return Integer.toUnsignedString(Float.floatToRawIntBits(f));
        if(v instanceof Boolean || v instanceof Integer) return v.toString();
        if(v instanceof Long l) return str(String.format("%016x", l));
        if(v instanceof String s) return str(s);
        if(v instanceof MappableContent c) return str(c.name);
        if(v instanceof Team t) return Integer.toString(t.id);
        if(v instanceof Enum<?> e) return str(e.name());
        if(v instanceof ItemStack s) return "[" + enc(s.item) + ", " + s.amount + "]";
        if(v instanceof Color c) return "[" + enc(c.r) + ", " + enc(c.g) + ", " + enc(c.b) + ", " + enc(c.a) + "]";
        if(v instanceof SpawnGroup g) return group(g);
        if(v instanceof Seq<?> s){
            StringJoiner join = new StringJoiner(", ", "[", "]");
            for(Object o : s) join.add(enc(o));
            return join.toString();
        }
        if(v instanceof ObjectSet<?> s) return "{\"size\": " + s.size + "}";
        if(v instanceof ObjectIntMap<?> m) return "{\"size\": " + m.size + "}";
        if(v instanceof ObjectMap<?, ?> m) return "{\"size\": " + m.size + "}";
        if(v instanceof Attributes a){
            StringJoiner join = new StringJoiner(", ", "[", "]");
            for(mindustry.world.meta.Attribute at : mindustry.world.meta.Attribute.all) join.add(enc(a.get(at)));
            return join.toString();
        }
        return str("<" + v.getClass().getSimpleName() + ">");
    }

    /** A class's instance fields, in its own order. */
    static List<Field> fieldsOf(Class<?> c){
        List<Field> fields = new ArrayList<>();
        for(Field f : c.getDeclaredFields()){
            if(Modifier.isStatic(f.getModifiers()) || f.isSynthetic()) continue;
            f.setAccessible(true);
            fields.add(f);
        }
        return fields;
    }

    static String fields(Object o) throws Exception{
        StringJoiner join = new StringJoiner(",\n", "[\n", "\n]");
        for(Field f : fieldsOf(o.getClass())){
            join.add("{\"name\": " + str(f.getName()) + ", \"type\": " + str(f.getType().getSimpleName()) + ", \"value\": "
                + enc(f.get(o)) + "}");
        }
        return join.toString();
    }

    /** The fields whose values differ between two instances of a class, as a JSON object of b's. */
    static String changed(Object a, Object b) throws Exception{
        StringJoiner join = new StringJoiner(", ", "{", "}");
        for(Field f : fieldsOf(a.getClass())){
            String was = enc(f.get(a)), is = enc(f.get(b));
            if(!was.equals(is)) join.add(str(f.getName()) + ": " + is);
        }
        return join.toString();
    }

    // ---- EventType

    static abstract class FakeConnection extends mindustry.net.NetConnection{
        FakeConnection(){
            super("");
        }
    }

    static class FakeConnectionImpl extends FakeConnection{
        @Override
        public void send(Object object, boolean reliable){
        }

        @Override
        public void close(){
        }
    }

    /** A distinct value of a parameter's type: primitives and strings count up, objects are blank instances. */
    static Object sentinel(Class<?> type, int n) throws Exception{
        if(type == int.class) return 1000 + n;
        if(type == boolean.class) return true;
        if(type == String.class) return "s" + n;
        if(type == Object.class) return new Object();
        if(type == Unit.class) type = UnitEntity.class;
        if(type == UnlockableContent.class) type = Item.class;
        if(type == mindustry.net.NetConnection.class) type = FakeConnectionImpl.class;
        return unsafe.allocateInstance(type);
    }

    /** Which argument each field of an event holds after a call: an index, "null", or a constant. */
    static String mapping(Object event, Object[] args) throws Exception{
        StringJoiner join = new StringJoiner(", ", "{", "}");
        for(Field f : fieldsOf(event.getClass())){
            Object v = f.get(event);
            String at = v == null ? "null" : v instanceof Boolean b && !b ? "false" : null;
            for(int i = 0; i < args.length && at == null; i++){
                if(args[i] == v || (args[i].getClass() == v.getClass() && v instanceof Number && args[i].equals(v))
                    || (v instanceof Boolean && args[i].equals(v))) at = Integer.toString(i);
            }
            if(at == null) throw new IllegalStateException(event.getClass() + "." + f.getName());
            join.add(str(f.getName()) + ": " + at);
        }
        return join.toString();
    }

    static String events() throws Exception{
        StringJoiner triggers = new StringJoiner(", ", "[", "]");
        for(EventType.Trigger t : EventType.Trigger.values()) triggers.add(str(t.name()));
        Class<?>[] classes = EventType.class.getDeclaredClasses();
        Arrays.sort(classes, Comparator.comparing(Class::getSimpleName));
        StringJoiner list = new StringJoiner(",\n", "[\n", "\n]");
        for(Class<?> c : classes){
            if(c.isEnum()) continue;
            StringJoiner calls = new StringJoiner(", ", "[", "]");
            Constructor<?>[] constructors = c.getDeclaredConstructors();
            Arrays.sort(constructors, Comparator.comparing(Constructor::toString));
            for(Constructor<?> k : constructors){
                k.setAccessible(true);
                Object[] args = args(k.getParameterTypes());
                calls.add("{\"via\": \"new\", \"params\": " + params(k.getParameterTypes()) + ", \"fields\": "
                    + mapping(k.newInstance(args), args) + "}");
            }
            for(Method m : c.getDeclaredMethods()){
                if(!m.getName().equals("set")) throw new IllegalStateException(m.toString());
                Object[] args = args(m.getParameterTypes());
                Object event = c.getDeclaredConstructor().newInstance();
                if(m.invoke(event, args) != event) throw new IllegalStateException(m.toString());
                calls.add("{\"via\": \"set\", \"params\": " + params(m.getParameterTypes()) + ", \"fields\": "
                    + mapping(event, args) + "}");
            }
            boolean frozen = true;
            for(Field f : fieldsOf(c)) frozen &= Modifier.isFinal(f.getModifiers());
            list.add("{\"name\": " + str(c.getSimpleName()) + ", \"final\": " + frozen + ", \"calls\": " + calls + "}");
        }
        return "{\"triggers\": " + triggers + ",\n\"events\": " + list + "}\n";
    }

    static Object[] args(Class<?>[] types) throws Exception{
        Object[] args = new Object[types.length];
        for(int i = 0; i < types.length; i++) args[i] = sentinel(types[i], i);
        return args;
    }

    static String params(Class<?>[] types){
        StringJoiner join = new StringJoiner(", ", "[", "]");
        for(Class<?> t : types) join.add(str(t.getSimpleName()));
        return join.toString();
    }

    // ---- Rules, its presets, and the game's other records

    static final Team[] someTeams = {Team.derelict, Team.sharded, Team.crux, Team.all[77]};

    static String rules() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
        out.add("\"rules\": " + fields(new Rules()));
        out.add("\"teamRule\": " + fields(new Rules.TeamRule()));
        out.add("\"derelictRule\": " + changed(new Rules.TeamRule(), new Rules.TeamRule(Team.derelict)));
        out.add("\"gameStats\": " + fields(new GameStats()));
        out.add("\"campaignStats\": " + fields(new CampaignStats()));
        out.add("\"campaignRules\": " + fields(new CampaignRules()));

        // Each multiplier method, over random multipliers.
        Rand r = new Rand(61);
        String[] methods = {"buildRadius", "unitBuildSpeed", "unitCost", "unitDamage", "unitHealth", "unitCrashDamage",
            "unitMineSpeed", "blockHealth", "blockDamage", "buildSpeed", "unitActivationDelay", "isInfiniteResources"};
        StringJoiner cases = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 60; i++){
            Rules rules = new Rules();
            Team team = someTeams[i % someTeams.length];
            StringJoiner set = new StringJoiner(", ", "{", "}"), teamSet = new StringJoiner(", ", "{", "}");
            randomize(rules, r, set);
            randomize(rules.teams.get(team), r, teamSet);
            StringJoiner results = new StringJoiner(", ", "{", "}");
            for(String m : methods) results.add(str(m) + ": " + enc(Rules.class.getMethod(m, Team.class).invoke(rules, team)));
            results.add("\"mode\": " + enc(rules.mode()));
            cases.add("{\"team\": " + team.id + ", \"rules\": " + set + ", \"teamRule\": " + teamSet + ", \"results\": "
                + results + "}");
        }
        out.add("\"methods\": " + cases);

        StringJoiner modes = new StringJoiner(",\n", "[\n", "\n]");
        for(Gamemode mode : Gamemode.all){
            Rules rules = new Rules();
            Vars.state.rules = rules;
            if(mode.apply(rules) != rules) throw new IllegalStateException();
            StringJoiner valid = new StringJoiner(", ", "[", "]");
            for(int spawns = 0; spawns < 3; spawns++){
                for(int teams = 0; teams < 4; teams++){
                    mindustry.maps.Map map = new mindustry.maps.Map(new StringMap());
                    map.spawns = spawns;
                    for(int t = 0; t < teams; t++) map.teams.add(t);
                    valid.add("[" + spawns + ", " + teams + ", " + mode.valid(map) + "]");
                }
            }
            modes.add("{\"name\": " + str(mode.name()) + ", \"hidden\": " + mode.hidden + ", \"changed\": "
                + changed(new Rules(), rules) + ", \"waveTeam\": "
                + changed(new Rules.TeamRule(), rules.teams.get(rules.waveTeam)) + ", \"valid\": " + valid
                + ", \"mode\": " + enc(rules.mode()) + "}");
        }
        out.add("\"modes\": " + modes);
        Vars.state.rules = new Rules();

        StringJoiner difficulties = new StringJoiner(",\n", "[\n", "\n]");
        for(Difficulty d : Difficulty.all){
            difficulties.add("{\"name\": " + str(d.name()) + ", \"enemyHealthMultiplier\": " + enc(d.enemyHealthMultiplier)
                + ", \"enemySpawnMultiplier\": " + enc(d.enemySpawnMultiplier) + ", \"waveTimeMultiplier\": "
                + enc(d.waveTimeMultiplier) + "}");
        }
        out.add("\"difficulties\": " + difficulties);
        Method stat = Difficulty.class.getDeclaredMethod("percentStat", float.class);
        Method statNeg = Difficulty.class.getDeclaredMethod("percentStatNeg", float.class);
        stat.setAccessible(true);
        statNeg.setAccessible(true);
        StringJoiner stats = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 60; i++){
            float v = i < 31 ? i / 10f : i == 31 ? 1.005f : i == 32 ? 0.995f : i == 33 ? 1.01f : r.random(0f, 3f);
            stats.add("[" + enc(v) + ", " + enc(stat.invoke(null, v)) + ", " + enc(statNeg.invoke(null, v)) + "]");
        }
        out.add("\"percentStats\": " + stats);

        // CampaignRules.apply, outside a game (no unit to reset).
        StringJoiner campaign = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 40; i++){
            CampaignRules c = new CampaignRules();
            c.difficulty = Difficulty.all[i % 5];
            c.fog = r.chance(0.5);
            c.hideSpawns = r.chance(0.5);
            c.randomWaveAI = r.chance(0.5);
            c.pauseDisabled = r.chance(0.5);
            c.rtsAI = r.chance(0.7);
            Planet planet = i % 3 == 0 ? Planets.erekir : Planets.serpulo;
            Rules rules = new Rules();
            rules.attackMode = r.chance(0.6);
            rules.teams.get(rules.waveTeam).rtsAi = r.chance(0.5);
            Rules before = new Rules();
            before.attackMode = rules.attackMode;
            Rules.TeamRule teamBefore = new Rules.TeamRule();
            teamBefore.rtsAi = rules.teams.get(rules.waveTeam).rtsAi;
            String in = "{\"rules\": " + changed(new CampaignRules(), c) + ", \"planet\": " + enc(planet)
                + ", \"showRtsAIRule\": " + planet.showRtsAIRule + ", \"attackMode\": " + rules.attackMode
                + ", \"rtsAi\": " + teamBefore.rtsAi;
            c.apply(planet, rules);
            campaign.add(in + ", \"changed\": " + changed(before, rules) + ", \"waveTeam\": "
                + changed(teamBefore, rules.teams.get(rules.waveTeam)) + "}");
        }
        out.add("\"campaign\": " + campaign);
        return out.toString();
    }

    /** Gives every float and boolean field a random value, now and then an edge one, and lists them. */
    static void randomize(Object o, Rand r, StringJoiner set) throws Exception{
        for(Field f : fieldsOf(o.getClass())){
            if(f.getType() == float.class){
                float v = r.chance(0.1) ? 0f : r.chance(0.1) ? 1e-4f : r.random(0f, 5f);
                f.setFloat(o, v);
                set.add(str(f.getName()) + ": " + enc(v));
            }else if(f.getType() == boolean.class){
                boolean v = r.chance(0.4);
                f.setBoolean(o, v);
                set.add(str(f.getName()) + ": " + v);
            }
        }
    }

    // ---- SpawnGroup and Waves

    /** [type, end, begin, spacing, max, unitScaling, shields, shieldScaling, unitAmount, spawn, effect, items]. */
    static String group(SpawnGroup g) throws Exception{
        return "[" + enc(g.type) + ", " + g.end + ", " + g.begin + ", " + g.spacing + ", " + g.max + ", "
            + enc(g.unitScaling) + ", " + enc(g.shields) + ", " + enc(g.shieldScaling) + ", " + g.unitAmount + ", "
            + g.spawn + ", " + enc(g.effect == null ? "" : g.effect.name) + ", " + (g.items == null ? "[]" : enc(g.items))
            + "]";
    }

    static String waves() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
        out.add("\"waveVersion\": " + Waves.waveVersion);
        out.add("\"spawnGroup\": " + fields(new SpawnGroup()));
        Seq<SpawnGroup> base = new Waves().get();
        StringJoiner def = new StringJoiner(",\n", "[\n", "\n]");
        for(SpawnGroup g : base) def.add(group(g));
        out.add("\"default\": " + def);

        // What each default group spawns, and its shields, wave by wave.
        StringJoiner spawned = new StringJoiner(",\n", "[\n", "\n]");
        for(SpawnGroup g : base){
            StringJoiner row = new StringJoiner(", ", "[", "]");
            for(int wave = 0; wave < 260; wave += wave < 60 ? 1 : 7) row.add("[" + wave + ", " + g.getSpawned(wave) + ", " + enc(g.getShield(wave)) + "]");
            spawned.add(row.toString());
        }
        out.add("\"spawned\": " + spawned);

        // The same for random groups, with odd values, plus their text and JSON.
        Rand r = new Rand(62);
        StringJoiner random = new StringJoiner(",\n", "[\n", "\n]");
        UnitType[] types = {UnitTypes.dagger, UnitTypes.flare, UnitTypes.mega, UnitTypes.risso, UnitTypes.elude};
        for(int i = 0; i < 80; i++){
            SpawnGroup g = new SpawnGroup(types[i % types.length]);
            g.begin = r.random(-5, 30);
            if(r.chance(0.6)) g.end = g.begin + r.random(0, 60);
            g.spacing = r.random(0, 5);
            if(r.chance(0.7)) g.max = r.random(1, 60);
            if(r.chance(0.8)) g.unitScaling = r.chance(0.2) ? r.random(1, 4) : r.random(0.1f, 6f);
            g.shields = r.chance(0.3) ? 0f : r.random(-50f, 300f);
            g.shieldScaling = r.chance(0.3) ? 0f : r.random(-10f, 40f);
            g.unitAmount = r.random(0, 7);
            if(r.chance(0.3)) g.spawn = r.nextInt();
            if(r.chance(0.3)) g.effect = r.chance(0.5) ? StatusEffects.boss : StatusEffects.overdrive;
            if(r.chance(0.3)) g.team = Team.all[r.random(0, 255)];
            if(r.chance(0.2)) g.payloads = Seq.with(UnitTypes.dagger, UnitTypes.nova);
            String in = group(g), json = mindustry.io.JsonIO.write(g), text = g.toString();
            StringJoiner row = new StringJoiner(", ", "[", "]");
            for(int k = 0; k < 12; k++){
                int wave = r.random(-8, 120);
                row.add("[" + wave + ", " + g.getSpawned(wave) + ", " + enc(g.getShield(wave)) + "]");
            }
            random.add("{\"group\": " + in + ", \"team\": " + (g.team == null ? -1 : g.team.id) + ", \"payloads\": "
                + (g.payloads != null) + ", \"json\": " + str(json) + ", \"text\": " + str(text) + ", \"spacing\": "
                + g.spacing + ", \"waves\": " + row + "}");
        }
        out.add("\"random\": " + random);

        // Far waves, where the int to float casts and the float division round, and the hash of a group without
        // content, whose own hashes are identities.
        StringJoiner far = new StringJoiner(",\n", "[\n", "\n]");
        for(int i = 0; i < 40; i++){
            SpawnGroup g = new SpawnGroup(null);
            g.begin = r.random(-100, 100);
            g.max = Integer.MAX_VALUE;
            g.unitAmount = r.random(0, 7);
            g.unitScaling = i % 4 == 0 ? r.random(1, 9) : r.random(0.1f, 9f);
            g.shields = r.random(-50f, 300f);
            g.shieldScaling = r.random(-10f, 40f);
            StringJoiner row = new StringJoiner(", ", "[", "]");
            for(int k = 0; k < 20; k++){
                int wave = r.random(16777216, 2000000000);
                row.add("[" + wave + ", " + g.getSpawned(wave) + ", " + enc(g.getShield(wave)) + "]");
            }
            far.add("{\"begin\": " + g.begin + ", \"unitAmount\": " + g.unitAmount + ", \"unitScaling\": " + enc(g.unitScaling)
                + ", \"shields\": " + enc(g.shields) + ", \"shieldScaling\": " + enc(g.shieldScaling)
                + ", \"hash\": " + g.hashCode() + ", \"waves\": " + row + "}");
        }
        out.add("\"far\": " + far);

        // equals over the floats Float.compare tells apart, or doesn't.
        float[] odd = {0f, -0f, Float.NaN, 1f};
        StringJoiner equal = new StringJoiner(", ", "[", "]");
        for(float a : odd) for(float b : odd){
            SpawnGroup x = new SpawnGroup(null), y = new SpawnGroup(null);
            x.shields = a;
            y.shields = b;
            equal.add("[" + enc(a) + ", " + enc(b) + ", " + x.equals(y) + "]");
        }
        out.add("\"equal\": " + equal);

        // Generated waves, and where each leaves its Rand.
        StringJoiner generated = new StringJoiner(",\n", "[\n", "\n]");
        float[] difficulties = {0f, 0.1f, 0.25f, 0.4f, 0.5f, 0.6f, 0.75f, 0.8f, 0.81f, 0.9f, 1f, 1.3f};
        // The last rows' difficulties are ones where every rounding on the way shows.
        for(int i = 0; i < 72; i++){
            float difficulty = i < 60 ? difficulties[i % difficulties.length] : (i * 7 % 60 + 31) / 100f;
            boolean attack = (i / 12) % 2 == 1, air = i % 7 == 3, naval = i % 5 == 2;
            Rand rand = new Rand(1000 + i);
            Seq<SpawnGroup> groups = Waves.generate(difficulty, rand, attack, air, naval);
            StringJoiner join = new StringJoiner(",\n", "[\n", "\n]");
            for(SpawnGroup g : groups) join.add(group(g));
            generated.add("{\"difficulty\": " + enc(difficulty) + ", \"seed\": " + (1000 + i) + ", \"attack\": " + attack
                + ", \"airOnly\": " + air + ", \"naval\": " + naval + ", \"next\": " + enc(rand.nextLong())
                + ", \"groups\": " + join + "}");
        }
        out.add("\"generated\": " + generated);
        return out.toString();
    }

    // ---- AttackIndicators

    static String indicators() throws Exception{
        AttackIndicators ind = new AttackIndicators();
        Field map = AttackIndicators.class.getDeclaredField("posToIndex");
        map.setAccessible(true);
        Rand r = new Rand(63);
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]\n");
        float was = Time.delta;
        for(int i = 0; i < 400; i++){
            String op;
            int kind = r.random(0, 99);
            if(kind == 99){
                ind.clear();
                op = "\"clear\"";
            }else if(kind < 40){
                int x = r.random(-2, 5), y = r.random(0, 3);
                ind.add(x, y);
                op = "[" + x + ", " + y + "]";
            }else{
                Time.delta = r.chance(0.2) ? r.random(300f, 950f) : r.random(0.5f, 90f);
                op = enc(Time.delta);
                ind.update();
            }
            StringJoiner list = new StringJoiner(", ", "[", "]"), index = new StringJoiner(", ", "[", "]");
            for(int k = 0; k < ind.list().size; k++){
                long l = ind.list().get(k);
                list.add(enc(l));
                index.add(Integer.toString(((IntIntMap)map.get(ind)).get((int)l, -1)));
            }
            out.add("{\"op\": " + op + ", \"list\": " + list + ", \"index\": " + index + "}");
        }
        Time.delta = was;
        return out.toString();
    }
}

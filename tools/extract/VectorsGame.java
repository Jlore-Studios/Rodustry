// Rodustry: original file (GPL-3.0).
// The game lane's test vectors (docs/LANES.md): what upstream's game classes hold and return for fixed inputs, written
// to RODUSTRY_OUT/vectors/game-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsGame.java tools/extract/VectorsView.java
// (VectorsView has the batch that writes down what is drawn.)
//
// Floats are written as their bits (Float.floatToRawIntBits, unsigned) and longs as 16 hex digits, so the specs
// compare them exactly. Content is written by name and a team by id.
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.logic.*;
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
            save(dir, "objectives", objectives());
            save(dir, "markers", markers());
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
        if(v instanceof Byte) return v.toString();
        if(v instanceof Vec2 p) return "[" + enc(p.x) + ", " + enc(p.y) + "]";
        if(v instanceof Point2 p) return "[" + p.x + ", " + p.y + "]";
        if(v instanceof MapObjectives.TextureHolder h) return enc(h.value);
        if(v instanceof float[] all){
            StringJoiner join = new StringJoiner(", ", "[", "]");
            for(float f : all) join.add(enc(f));
            return join.toString();
        }
        if(v instanceof Object[] all){
            StringJoiner join = new StringJoiner(", ", "[", "]");
            for(Object o : all) join.add(enc(o));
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

    // ---- MapObjectives and MapMarkers

    /**
     * A bundle that shows what it is asked for: format's key and arguments, and get's
     * key and default.
     */
    static final class Shown extends I18NBundle{
        Shown() throws Exception{
            // As empty as an empty one, with its formatter.
            I18NBundle empty = I18NBundle.createEmptyBundle();
            for(Field f : I18NBundle.class.getDeclaredFields()){
                if(Modifier.isStatic(f.getModifiers())) continue;
                f.setAccessible(true);
                f.set(this, f.get(empty));
            }
        }

        @Override
        public String format(String key, Object... args){
            StringJoiner join = new StringJoiner("|", key + "(", ")");
            for(Object arg : args) join.add(String.valueOf(arg));
            return join.toString();
        }

        @Override
        public String get(String key, String def){
            return "<" + key + "/" + def + ">";
        }
    }

    /** All of an object's fields but the regions, its parents' first: { name: [type, value] }. */
    static LinkedHashMap<String, String> stateOf(Object o) throws Exception{
        ArrayDeque<Class<?>> chain = new ArrayDeque<>();
        for(Class<?> c = o.getClass(); c != Object.class; c = c.getSuperclass()) chain.push(c);
        LinkedHashMap<String, String> out = new LinkedHashMap<>();
        for(Class<?> c : chain) for(Field f : fieldsOf(c)){
            if(f.getType() == arc.graphics.g2d.TextureRegion.class) continue;
            out.put(f.getName(), "[" + str(f.getType().getSimpleName()) + ", " + enc(f.get(o)) + "]");
        }
        return out;
    }

    static String object(Map<String, String> fields){
        StringJoiner join = new StringJoiner(", ", "{", "}");
        fields.forEach((name, value) -> join.add(str(name) + ": " + value));
        return join.toString();
    }

    /** The fields that changed since before, which becomes what they are now. */
    static String changes(LinkedHashMap<String, String> before, Object o) throws Exception{
        LinkedHashMap<String, String> now = stateOf(o), changed = new LinkedHashMap<>();
        now.forEach((name, value) -> {
            if(!value.equals(before.get(name))) changed.put(name, value);
        });
        before.putAll(now);
        return object(changed);
    }

    static final String[] textures = {"white", "plain", "wide", "half", "circle", "missing"};

    /** A random value for a constructor's parameter. */
    static Object param(Class<?> type, Rand r){
        if(type == int.class) return r.random(-20, 40);
        if(type == byte.class) return (byte)r.random(0, 3);
        if(type == float.class) return r.random(-90f, 200f);
        if(type == String.class) return new String[]{"plain text", "take {0} now", "@some.key", "", "bad {", "it''s {0}{0}", "[red]a"}[r.random(6)];
        if(type == Item.class || type == UnlockableContent.class) return new Item[]{Items.lead, Items.copper, Items.titanium}[r.random(2)];
        if(type == mindustry.world.Block.class) return new mindustry.world.Block[]{Blocks.router, Blocks.conveyor, Blocks.duo}[r.random(2)];
        if(type == UnitType.class) return new UnitType[]{UnitTypes.dagger, UnitTypes.flare}[r.random(1)];
        if(type == Team.class) return new Team[]{Team.sharded, Team.crux, Team.derelict}[r.random(2)];
        if(type == Color.class) return new Color(r.random(1f), r.random(1f), r.random(1f), r.random(1f));
        if(type == Object.class) return textures[r.random(textures.length - 1)];
        if(type == Point2[].class){
            Point2[] all = new Point2[r.random(0, 4)];
            for(int i = 0; i < all.length; i++) all[i] = new Point2(r.random(0, 5), r.random(0, 2));
            return all;
        }
        throw new IllegalArgumentException(type.toString());
    }

    static Seq<Constructor<?>> constructors(Class<?> type){
        Seq<Constructor<?>> all = Seq.with(type.getConstructors());
        all.sort(Structs.comps(Structs.comparingInt(Constructor::getParameterCount), Structs.comparing(Constructor::toString)));
        return all;
    }

    static String args(Class<?>[] types, Object[] values) throws Exception{
        StringJoiner join = new StringJoiner(", ", "[", "]");
        for(int i = 0; i < values.length; i++) join.add("[" + str(types[i].getSimpleName()) + ", " + enc(values[i]) + "]");
        return join.toString();
    }

    static String bits(float f){
        return Integer.toUnsignedString(Float.floatToRawIntBits(f));
    }

    static String bits(Color c){
        return "[" + bits(c.r) + ", " + bits(c.g) + ", " + bits(c.b) + ", " + bits(c.a) + "]";
    }

    static String quote(String s){
        return s == null ? "null" : str(s);
    }

    static String objectives() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
        I18NBundle bundle = Core.bundle;
        GameState state = Vars.state;
        World world = Vars.world;
        Core.bundle = new Shown();
        Vars.state = new GameState();
        Vars.world = new World();
        try{
            StringJoiner types = new StringJoiner(", ", "[", "]");
            for(var prov : MapObjectives.allObjectiveTypes) types.add(str(prov.get().getClass().getSimpleName()));
            out.add("\"types\": " + types);

            // A few buildings, for the objectives that look for them, and the stats the others read.
            Vars.world.resize(6, 3).fill();
            Vars.world.tile(1, 1).setBlock(Blocks.router, Team.crux);
            Vars.world.tile(2, 1).setBlock(Blocks.router, Team.sharded);
            Vars.world.tile(3, 1).setBlock(Blocks.conveyor, Team.crux);
            Vars.world.tile(4, 1).setBlock(Blocks.router, Team.crux);
            Vars.state.stats.placedBlockCount.put(Blocks.router, 7);
            Vars.state.stats.placedBlockCount.put(Blocks.duo, 30);
            Vars.state.stats.coreItemCount.put(Items.lead, 12);
            Vars.state.stats.coreItemCount.put(Items.copper, 2);
            Vars.state.stats.enemyUnitsDestroyed = 9;
            Vars.state.teams.get(Team.sharded).updateCount(UnitTypes.flare, 5);
            Vars.state.teams.get(Team.sharded).updateCount(UnitTypes.dagger, 1);
            Vars.state.rules.objectiveTimerMultiplier = 0.7f;
            Vars.state.rules.objectiveFlags.add("set");

            Rand r = new Rand(64);
            StringJoiner made = new StringJoiner(",\n", "[\n", "\n]");
            for(var prov : MapObjectives.allObjectiveTypes){
                Class<?> type = prov.get().getClass();
                for(var constructor : constructors(type)){
                    Class<?>[] params = constructor.getParameterTypes();
                    for(int i = 0; i < (params.length == 0 ? 1 : 10); i++){
                        Object[] values = new Object[params.length];
                        for(int k = 0; k < values.length; k++) values[k] = param(params[k], r);
                        // Durations of minutes, and texts the bundle has no say in, but for the ones it does.
                        if(type == MapObjectives.TimerObjective.class && values.length > 0){
                            values[1] = r.random(-200f, 9000f);
                        }
                        if(values.length > 0 && values[values.length - 1] instanceof String s && s.startsWith("@")) values[values.length - 1] = "x";
                        if(values.length > 0 && values[0] instanceof String s && s.startsWith("@")) values[0] = "@objective.enemyescelating";
                        MapObjectives.MapObjective o = (MapObjectives.MapObjective)constructor.newInstance(values);
                        String line = "{\"type\": " + str(type.getSimpleName()) + ", \"args\": " + args(params, values)
                            + ", \"state\": " + object(stateOf(o)) + ", \"string\": " + str(o.toString())
                            + ", \"typeName\": " + str(o.typeName());
                        // The content objects' unlocked() reads the settings; the port's spec sets it apart.
                        boolean content = o instanceof MapObjectives.ResearchObjective || o instanceof MapObjectives.ProduceObjective;
                        Time.delta = r.random(0.2f, 3f);
                        line += ", \"delta\": " + enc(Time.delta) + ", \"text\": " + quote(o.text())
                            + ", \"update\": " + (content ? "null" : Boolean.toString(o.update())) + ", \"after\": " + quote(o.text())
                            + ", \"end\": " + object(stateOf(o)) + "}";
                        made.add(line);
                    }
                }
            }
            out.add("\"made\": " + made);

            // The blocks above, each looked for by its place, and by the block and the team that are really there.
            StringJoiner destroyed = new StringJoiner(", ", "[", "]");
            for(int x = 0; x < 6; x++) for(mindustry.world.Block block : new mindustry.world.Block[]{Blocks.router, Blocks.conveyor}) for(Team team : new Team[]{Team.sharded, Team.crux}){
                var one = new MapObjectives.DestroyBlockObjective(block, x, 1, team);
                var two = new MapObjectives.DestroyBlocksObjective(block, team, new Point2(x, 1), new Point2(4, 1));
                destroyed.add("[" + x + ", " + str(block.name) + ", " + team.id + ", " + one.update() + ", " + two.progress() + ", " + two.update() + "]");
            }
            out.add("\"destroyed\": " + destroyed);

            // A timer's text around every whole second.
            StringJoiner timers = new StringJoiner(", ", "[", "]");
            for(int second = -3; second < 135; second++) for(float off : new float[]{-0.01f, 0f, 0.01f}){
                var timer = new MapObjectives.TimerObjective("{0}", (second + off) * 60f / 0.7f);
                timers.add("[" + enc(timer.duration) + ", " + str(timer.text()) + "]");
            }
            out.add("\"timers\": " + timers);

            // Whether a timer is up when its count is its time, and one float to either side.
            StringJoiner ends = new StringJoiner(", ", "[", "]");
            float multiplier = Vars.state.rules.objectiveTimerMultiplier, delta = Time.delta;
            Rand er = new Rand(17);
            for(int i = 0; i < 60; i++){
                float duration = i == 0 ? 60f : er.random(0.1f, 4000f);
                Vars.state.rules.objectiveTimerMultiplier = i == 0 ? 1f : er.random(0.1f, 3f);
                float end = duration * Vars.state.rules.objectiveTimerMultiplier;
                for(float count : new float[]{Math.nextDown(end), end, Math.nextUp(end)}){
                    Time.delta = count;
                    ends.add("[" + enc(duration) + ", " + enc(Vars.state.rules.objectiveTimerMultiplier) + ", " + enc(count) + ", " + new MapObjectives.TimerObjective(null, duration).update() + "]");
                }
            }
            // A timer's count after many short frames, and its text one float below each whole second.
            StringJoiner counts = new StringJoiner(", ", "[", "]"), below = new StringJoiner(", ", "[", "]");
            var counting = new MapObjectives.TimerObjective(null, 60f);
            for(int i = 0; i < 100; i++){
                Time.delta = er.random(0.3f, 2.7f);
                counting.update();
                counts.add("[" + enc(Time.delta) + ", " + enc(arc.util.Reflect.get(MapObjectives.TimerObjective.class, counting, "countup")) + "]");
            }
            for(int i = 1; i <= 100; i++){
                Vars.state.rules.objectiveTimerMultiplier = i <= 50 ? 1f : er.random(0.1f, 3f);
                float duration = i <= 50 ? Math.nextDown(i * 60f) : i * 60f / Vars.state.rules.objectiveTimerMultiplier;
                var timer = new MapObjectives.TimerObjective("{0}", duration);
                below.add("[" + enc(duration) + ", " + enc(Vars.state.rules.objectiveTimerMultiplier) + ", " + str(timer.text()) + "]");
            }
            out.add("\"timerCounts\": " + counts);
            out.add("\"timersBelow\": " + below);
            Vars.state.rules.objectiveTimerMultiplier = multiplier;
            Time.delta = delta;
            out.add("\"timerEnds\": " + ends);

            // Its parents done, then one that isn't any more.
            var before = new MapObjectives.FlagObjective("a", "a");
            var after = new MapObjectives.FlagObjective("b", "b").parent(before);
            StringJoiner parents = new StringJoiner(", ", "[", "]");
            parents.add("" + after.dependencyFinished());
            arc.util.Reflect.set(MapObjectives.MapObjective.class, before, "completed", true);
            parents.add("" + after.dependencyFinished());
            arc.util.Reflect.set(MapObjectives.MapObjective.class, before, "completed", false);
            parents.add("" + after.dependencyFinished());
            out.add("\"parents\": " + parents);

            out.add("\"runs\": " + runs());
            out.add("\"tree\": " + tree());

            // The texts of the modes, the difficulties and the teams.
            StringJoiner modes = new StringJoiner(", ", "[", "]"), difficulties = new StringJoiner(", ", "[", "]"), teams = new StringJoiner(", ", "[", "]");
            for(Gamemode m : Gamemode.all) modes.add("[" + str(m.name()) + ", " + str(m.description()) + ", " + str(m.toString()) + "]");
            for(Difficulty d : Difficulty.all) difficulties.add("[" + str(d.name()) + ", " + str(d.info()) + ", " + str(d.localized()) + "]");
            for(int i = 0; i < 10; i++) teams.add("[" + str(Team.all[i].localized()) + ", " + str(Team.all[i].coloredName()) + "]");
            out.add("\"modes\": " + modes);
            out.add("\"difficulties\": " + difficulties);
            out.add("\"teams\": " + teams);
        }finally{
            Core.bundle = bundle;
            Vars.state = state;
            Vars.world = world;
            Time.delta = 1f;
        }
        return out.toString();
    }

    /** The tech tree's objectives, with their content and what leads to it unlocked or not. */
    static String tree() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        // One with a parent in the tree, a root, and one in no tree.
        UnlockableContent[] all = {Items.lead, UnitTypes.dagger, Blocks.coreShard, Blocks.spawn};
        for(UnlockableContent content : all) for(int i = 0; i < 4; i++){
            var node = content.techNode;
            UnlockableContent parent = node == null || node.parent == null ? null : node.parent.content;
            boolean was = content.alwaysUnlocked, parentWas = parent != null && parent.alwaysUnlocked;
            content.alwaysUnlocked = i % 2 == 1;
            if(parent != null) parent.alwaysUnlocked = i >= 2;
            var research = new Objectives.Research(content);
            var produce = new Objectives.Produce(content);
            out.add("{\"content\": [" + str(content.getContentType().name()) + ", " + str(content.name) + "], \"parent\": " + (parent == null ? "null"
                : "[" + str(parent.getContentType().name()) + ", " + str(parent.name) + "]") + ", \"unlocked\": " + (i % 2 == 1) + ", \"parentUnlocked\": " + (i >= 2)
                + ", \"research\": [" + research.complete() + ", " + str(research.display()) + ", " + str(research.toString()) + "]"
                + ", \"produce\": [" + produce.complete() + ", " + str(produce.display()) + ", " + str(produce.toString()) + "]}");
            content.alwaysUnlocked = was;
            if(parent != null) parent.alwaysUnlocked = parentWas;
        }
        SectorPreset preset = SectorPresets.groundZero;
        for(var o : new Objectives.Objective[]{new Objectives.SectorComplete(preset), new Objectives.OnSector(preset), new Objectives.OnPlanet(Planets.erekir)}){
            out.add("{\"sector\": " + str(o.getClass().getSimpleName()) + ", \"display\": " + str(o.display()) + ", \"string\": " + str(o.toString()) + "}");
        }
        return out.toString();
    }

    /**
     * Trees of timers and flags run to their end. Each run is its objectives, by the place they are added in, and what
     * every update left: which are done, which run, the flags and the timers' counts.
     */
    static String runs() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Rand r = new Rand(65);
        String[] flags = {"a", "b", "c", "d"};
        for(int run = 0; run < 30; run++){
            Vars.state = new GameState();
            MapObjectives all = Vars.state.rules.objectives;
            Vars.state.rules.objectiveTimerMultiplier = r.random(0.5f, 2f);
            int count = r.random(1, 9);
            MapObjectives.MapObjective[] list = new MapObjectives.MapObjective[count];
            StringJoiner made = new StringJoiner(", ", "[", "]");
            Seq<MapObjectives.MapObjective> roots = new Seq<>();
            for(int i = 0; i < count; i++){
                boolean timer = r.chance(0.5);
                float duration = r.random(1f, 12f);
                String flag = flags[r.random(3)];
                list[i] = timer ? new MapObjectives.TimerObjective(null, duration) : new MapObjectives.FlagObjective(flag, null);
                String[] added = r.chance(0.6) ? new String[]{flags[r.random(3)], flags[r.random(3)]} : new String[0];
                String[] removed = r.chance(0.4) ? new String[]{flags[r.random(3)]} : new String[0];
                list[i].flagsAdded(added).flagsRemoved(removed);
                // A child of an earlier one (in its tree), or a root; and perhaps one more parent.
                int parent = i > 0 && r.chance(0.6) ? r.random(0, i - 1) : -1, second = i > 0 && r.chance(0.3) ? r.random(0, i - 1) : -1;
                if(parent != -1) list[parent].child(list[i]);
                else roots.add(list[i]);
                if(second != -1) list[i].parent(list[second]);
                made.add("{\"timer\": " + (timer ? enc(duration) : "null") + ", \"flag\": " + str(flag) + ", \"added\": " + enc(added)
                    + ", \"removed\": " + enc(removed) + ", \"parent\": " + parent + ", \"second\": " + second + "}");
            }
            all.add(roots.toArray(MapObjectives.MapObjective.class));
            Seq<MapObjectives.MapObjective> place = Seq.with(list);
            StringJoiner order = new StringJoiner(", ", "[", "]");
            for(var o : all) order.add(Integer.toString(place.indexOf(o, true)));

            StringJoiner steps = new StringJoiner(", ", "[", "]");
            for(int tick = 0; tick < 25; tick++){
                Time.delta = r.random(0.2f, 3f);
                String set = r.chance(0.2) ? flags[r.random(3)] : null;
                if(set != null) Vars.state.rules.objectiveFlags.add(set);
                boolean reset = r.chance(0.05);
                if(reset) all.each(MapObjectives.MapObjective::reset);
                all.update();
                StringJoiner done = new StringJoiner(", ", "[", "]"), running = new StringJoiner(", ", "[", "]"),
                    timers = new StringJoiner(", ", "[", "]"), has = new StringJoiner(", ", "[", "]");
                for(int i = 0; i < count; i++) if(list[i].isCompleted()) done.add(Integer.toString(i));
                all.eachRunning(o -> running.add(Integer.toString(place.indexOf(o, true))));
                all.eachRunning(o -> o instanceof MapObjectives.TimerObjective, o -> timers.add(Integer.toString(place.indexOf(o, true))));
                for(String flag : flags) if(Vars.state.rules.objectiveFlags.contains(flag)) has.add(str(flag));
                steps.add("{\"delta\": " + enc(Time.delta) + ", \"set\": " + quote(set) + ", \"reset\": " + reset + ", \"done\": " + done
                    + ", \"running\": " + running + ", \"timers\": " + timers + ", \"flags\": " + has + ", \"any\": " + all.any() + "}");
            }
            out.add("{\"multiplier\": " + enc(Vars.state.rules.objectiveTimerMultiplier) + ", \"objectives\": " + made + ", \"order\": " + order
                + ", \"steps\": " + steps + "}");
        }
        return out.toString();
    }

    static String hex(double d){
        return str(String.format("%016x", Double.doubleToRawLongBits(d)));
    }

    /** A number a world processor could pass. */
    static double number(Rand r, LMarkerControl type, int index){
        if(r.chance(0.12)) return Double.NaN;
        boolean indexed = type == LMarkerControl.posi || type == LMarkerControl.uvi || type == LMarkerControl.colori;
        if(indexed && index == 0) return r.chance(0.1) ? 1.9 : r.random(-1, 4);
        if(type == LMarkerControl.color || type == LMarkerControl.colori){
            return new Color(r.random(1f), r.random(1f), r.random(1f), r.random(1f)).toDoubleBits();
        }
        if(type == LMarkerControl.uvi) return r.random(-1f, 2f) + 0.1;
        switch(r.random(0, 7)){
            case 0: return 0;
            case 1: return 1;
            case 2: return -0.0;
            case 3: return 0.0000005;
            case 4: return r.random(-5, 5);
            case 5: return r.random(-1, 1) * 1e10 + 0.3;
            default: return r.random(-60f, 60f) / 7.0;
        }
    }

    static String markers() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
        I18NBundle bundle = Core.bundle;
        GameState state = Vars.state;
        var batch = Core.batch;
        var camera = Core.camera;
        var atlas = Core.atlas;
        var assets = Core.assets;
        Renderer renderer = Vars.renderer;
        Vars.state = new GameState();
        Vars.headless = false;
        VectorsView.setup();
        Core.bundle = new Shown();
        if(Core.assets == null) Core.assets = new arc.assets.AssetManager();
        // One texture that repeats, for the quads' coordinates.
        for(String name : new String[]{"uWrap", "vWrap"}){
            Field f = GLTexture.class.getDeclaredField(name);
            f.setAccessible(true);
            f.set(Core.atlas.find("wide").texture, name.equals("uWrap") ? Texture.TextureWrap.repeat : Texture.TextureWrap.mirroredRepeat);
        }
        StringJoiner lights = new StringJoiner(", ", "[", "]");
        StringJoiner[] lit = {lights};
        Vars.renderer = (Renderer)unsafe.allocateInstance(Renderer.class);
        class Lights extends LightRenderer{
            @Override
            public void add(float x, float y, float radius, Color color, float opacity){
                lit[0].add("[\"add\", " + bits(x) + ", " + bits(y) + ", " + bits(radius) + ", " + bits(color) + ", " + bits(opacity) + "]");
            }

            @Override
            public void line(float x, float y, float x2, float y2, float stroke, Color tint, float alpha){
                lit[0].add("[\"line\", " + bits(x) + ", " + bits(y) + ", " + bits(x2) + ", " + bits(y2) + ", " + bits(stroke) + ", " + bits(tint) + ", " + bits(alpha) + "]");
            }
        }
        Lights recorder = (Lights)unsafe.allocateInstance(Lights.class);
        for(Field f : Lights.class.getDeclaredFields()) if(f.getType() == StringJoiner[].class){
            unsafe.putObject(recorder, unsafe.objectFieldOffset(f), lit);
        }
        Field held = Renderer.class.getDeclaredField("lights");
        unsafe.putObject(Vars.renderer, unsafe.objectFieldOffset(held), recorder);

        try{
            StringJoiner types = new StringJoiner(", ", "[", "]"), names = new StringJoiner(", ", "[", "]"), known = new StringJoiner(", ", "[", "]");
            for(var prov : MapObjectives.allMarkerTypes) types.add(str(prov.get().getClass().getSimpleName()));
            for(String name : MapObjectives.allMarkerTypeNames) names.add(str(name));
            for(var entry : MapObjectives.markerNameToType) known.add("[" + str(entry.key) + ", " + str(entry.value.get().getClass().getSimpleName()) + "]");
            out.add("\"types\": " + types);
            out.add("\"names\": " + names);
            out.add("\"nameToType\": " + known);

            Rand r = new Rand(66);
            StringJoiner made = new StringJoiner(",\n", "[\n", "\n]");
            for(var prov : MapObjectives.allMarkerTypes){
                Class<?> type = prov.get().getClass();
                for(var constructor : constructors(type)){
                    Class<?>[] params = constructor.getParameterTypes();
                    Object[] values = new Object[params.length];
                    for(int k = 0; k < values.length; k++) values[k] = param(params[k], r);
                    MapObjectives.ObjectiveMarker m = (MapObjectives.ObjectiveMarker)constructor.newInstance(values);
                    made.add("{\"type\": " + str(type.getSimpleName()) + ", \"args\": " + args(params, values) + ", \"typeName\": " + str(m.typeName())
                        + ", \"state\": " + object(stateOf(m)) + "}");
                }
            }
            out.add("\"made\": " + made);

            // Every control over every marker, many times, with a new texture and a drawing now and then.
            StringJoiner controlled = new StringJoiner(",\n", "[\n", "\n]");
            int controlledIds = 0;
            for(var prov : MapObjectives.allMarkerTypes){
                MapObjectives.ObjectiveMarker m = prov.get();
                Vars.state.markers.add(controlledIds++, m);
                LinkedHashMap<String, String> before = stateOf(m);
                String start = object(before);
                StringJoiner steps = new StringJoiner(",\n", "[\n", "\n]");
                for(int i = 0; i < 26 * 14; i++){
                    LMarkerControl type = LMarkerControl.all[i % 26];
                    double p1 = number(r, type, 0), p2 = number(r, type, 1), p3 = number(r, type, 2);
                    m.control(type, p1, p2, p3);
                    steps.add("{\"control\": " + str(type.name()) + ", \"p\": [" + hex(p1) + ", " + hex(p2) + ", " + hex(p3)
                        + "], \"changed\": " + changes(before, m) + "}");
                    if(i % 9 == 4){
                        String texture = textures[r.random(textures.length - 1)];
                        m.setTexture(texture);
                        steps.add("{\"texture\": " + str(texture) + ", \"changed\": " + changes(before, m) + "}");
                    }
                    if(i % 40 == 13){
                        String text = new String[]{"@a.key", "words", "[red]b", ""}[r.random(1, 3)];
                        boolean fetch = r.chance(0.5);
                        m.setText(text, fetch);
                        steps.add("{\"text\": " + str(text) + ", \"fetch\": " + fetch + ", \"changed\": " + changes(before, m) + "}");
                    }
                    if(i % 26 == 25){
                        // What it writes, and what that reads as.
                        String json = new Json().toJson(m, (Class<?>)m.getClass());
                        Object back = new Json().fromJson(m.getClass(), json);
                        steps.add("{\"json\": " + str(json) + ", \"back\": " + object(stateOf(back)) + "}");
                    }
                }
                controlled.add("{\"type\": " + str(m.getClass().getSimpleName()) + ", \"start\": " + start + ", \"steps\": " + steps + "}");
            }
            out.add("\"controlled\": " + controlled);

            // Drawing. A text's label needs fonts, so the texts here have no size.
            StringJoiner drawn = new StringJoiner(",\n", "[\n", "\n]");
            VectorsView.take();
            for(var prov : MapObjectives.allMarkerTypes){
                for(int i = 0; i < 16; i++){
                    MapObjectives.ObjectiveMarker m = prov.get();
                    StringJoiner steps = new StringJoiner(", ", "[", "]");
                    for(LMarkerControl type : LMarkerControl.all){
                        if(type == LMarkerControl.world || type == LMarkerControl.minimap || type == LMarkerControl.light || !(r.chance(0.7) || (i == 0 && type == LMarkerControl.shape))) continue;
                        double[] p = {r.random(-30f, 30f), r.random(-30f, 30f), r.random(0, 1)};
                        if(type == LMarkerControl.radius || type == LMarkerControl.stroke) p[0] = r.random(0f, 9f);
                        if(type == LMarkerControl.shape) p = new double[]{i == 0 ? 9999999 : r.random(3, 12), r.random(0, 1), r.random(0, 1)};
                        if(type == LMarkerControl.arc) p = new double[]{r.random(-90f, 300f), r.random(-90f, 300f), 0};
                        if(type == LMarkerControl.textureSize) p = new double[]{r.chance(0.3) ? 0 : r.random(1f, 9f), r.chance(0.3) ? 0 : r.random(1f, 9f), 0};
                        if(type == LMarkerControl.posi || type == LMarkerControl.uvi || type == LMarkerControl.colori) p[0] = r.random(0, 3);
                        if(type == LMarkerControl.uvi){
                            p[1] = r.random(1f);
                            p[2] = r.random(1f);
                        }
                        if(type == LMarkerControl.color) p[0] = number(new Rand(i + 7), type, 0);
                        if(type == LMarkerControl.colori) p[1] = number(new Rand(i + 9), type, 1);
                        if(Double.isNaN(p[0]) || Double.isNaN(p[1])) continue;
                        m.control(type, p[0], p[1], p[2]);
                        steps.add("[" + str(type.name()) + ", " + hex(p[0]) + ", " + hex(p[1]) + ", " + hex(p[2]) + "]");
                    }
                    m.control(LMarkerControl.fontSize, 0, 0, 0);
                    String texture = r.chance(0.7) ? textures[r.random(textures.length - 1)] : null;
                    if(texture != null) m.setTexture(texture);
                    // A texture of its own size, drawn at a scale of Draw's.
                    boolean scaled = i % 5 == 2;
                    if(scaled){
                        m.setTexture(texture = i % 2 == 0 ? "half" : "wide");
                        m.control(LMarkerControl.textureSize, 0, 0, 0);
                        steps.add("[\"textureSize\", " + hex(0) + ", " + hex(0) + ", " + hex(0) + "]");
                        arc.graphics.g2d.Draw.xscl = 1.5f;
                        arc.graphics.g2d.Draw.yscl = -2f;
                    }
                    // One drawn as it was made.
                    if(i == 9){
                        m = prov.get();
                        m.control(LMarkerControl.fontSize, 0, 0, 0);
                        steps = new StringJoiner(", ", "[", "]");
                        texture = null;
                    }
                    // A circle's outline, of more sides than a marker may have.
                    if(m instanceof MapObjectives.ShapeMarker && i == 10){
                        m.control(LMarkerControl.shape, 9999999, 0, 1);
                        m.control(LMarkerControl.arc, 0, 360, 0);
                        steps.add("[\"shape\", " + hex(9999999) + ", " + hex(0) + ", " + hex(1) + "]");
                        steps.add("[\"arc\", " + hex(0) + ", " + hex(360) + ", " + hex(0) + "]");
                    }
                    // Filled arcs, forward, backward and empty.
                    if(m instanceof MapObjectives.ShapeMarker && i >= 11){
                        double[][] arcs = {{30, 200}, {200, 30}, {-45, 90}, {270, -60}, {75, 75}};
                        double[] arc = arcs[i - 11];
                        m.control(LMarkerControl.shape, 7, 1, 0);
                        m.control(LMarkerControl.arc, arc[0], arc[1], 0);
                        steps.add("[\"shape\", " + hex(7) + ", " + hex(1) + ", " + hex(0) + "]");
                        steps.add("[\"arc\", " + hex(arc[0]) + ", " + hex(arc[1]) + ", " + hex(0) + "]");
                    }
                    float scale = i % 3 == 0 ? 1f : r.random(0.2f, 4f);
                    Time.globalTime = r.random(0f, 5000f);
                    m.draw(scale);
                    String quads = VectorsView.take();
                    lit[0] = new StringJoiner(", ", "[", "]");
                    m.drawLight(scale);
                    String lightQuads = VectorsView.take();
                    drawn.add("{\"type\": " + str(m.getClass().getSimpleName()) + ", \"controls\": " + steps + ", \"texture\": " + quote(texture) + ", \"scaled\": " + scaled
                        + ", \"scale\": " + enc(scale) + ", \"time\": " + enc(Time.globalTime) + ", \"drawn\": " + quads
                        + ", \"lit\": " + (lightQuads.equals(quads) ? "null" : lightQuads) + ", \"lights\": " + lit[0] + "}");
                    arc.graphics.g2d.Draw.xscl = arc.graphics.g2d.Draw.yscl = 1f;
                    arc.graphics.g2d.Draw.reset();
                }
            }
            out.add("\"drawn\": " + drawn);

            // A quad's coordinates in each texture, one of which repeats, inside it and past it.
            StringJoiner uv = new StringJoiner(",\n", "[\n", "\n]");
            for(String texture : textures){
                var quad = new MapObjectives.QuadMarker();
                quad.setTexture(texture);
                double[] values = {-0.7, 0, 0.1, 1 / 3.0, 0.75, 1, 1.6, 2.3, Double.NaN};
                for(int i = -1; i < 5; i++) for(int k = 0; k < values.length; k++){
                    double u = values[k], v = values[(k * 4 + i + 1) % values.length];
                    quad.control(LMarkerControl.uvi, i, u, v);
                    uv.add("[" + str(texture) + ", " + i + ", " + hex(u) + ", " + hex(v) + ", " + enc(quad.vertices) + "]");
                }
            }
            out.add("\"uv\": " + uv);

            // JSON from before the lists' places were numbers, and textures by the old name.
            StringJoiner old = new StringJoiner(",\n", "[\n", "\n]");
            String[] texts = {
                "{world:true,minimap:false,light:true,radius:3}", "{world:false,minimap:true}", "{world:1.5,minimap:0,light:-4}",
                "{world:\"true\",minimap:\"no\"}", "{textureName:plain,texture:{string:wide}}", "{texture:{content:router}}", "{texture:{}}",
                "{textureName:gone}", "{}",
                "{vertices:[1,2,0,0.1,0.2,0,3,4,0,0.3,1.4,0,5,6,0,-0.5,0.6,0,7,8,0,0.7,0.8,0]}",
                "{mapRegion:false,vertices:[1,2,0,0.1,0.2,0,3,4,0,0.3,1.4,0,5,6,0,-0.5,0.6,0,7,8,0,0.7,0.8,0]}"
            };
            for(var prov : MapObjectives.allMarkerTypes) for(String text : texts){
                if(text.contains("vertices") && !(prov.get() instanceof MapObjectives.QuadMarker)) continue;
                if(text.contains("exture") && !(prov.get() instanceof MapObjectives.TextureMarker) && !(prov.get() instanceof MapObjectives.QuadMarker)) continue;
                Json json = new Json();
                json.setIgnoreUnknownFields(true);
                Object back = json.fromJson(prov.get().getClass(), text);
                String line = "{\"type\": " + str(back.getClass().getSimpleName()) + ", \"json\": " + str(text) + ", \"state\": " + object(stateOf(back));
                // Its first texture, and another: a quad keeps its coordinates' places in them.
                String then = "";
                for(String texture : new String[]{"wide", "half"}){
                    ((MapObjectives.ObjectiveMarker)back).setTexture(texture);
                    then += ", \"" + texture + "\": " + object(stateOf(back));
                }
                old.add(line + then + "}");
            }
            out.add("\"old\": " + old);
            out.add("\"lists\": " + lists());
        }finally{
            Vars.headless = true;
            Vars.renderer = renderer;
            Vars.state = state;
            Core.bundle = bundle;
            Core.batch = batch;
            Core.camera = camera;
            Core.atlas = atlas;
            Core.assets = assets;
            Time.globalTime = 0f;
        }
        return out.toString();
    }

    /** MapMarkers over random adds, removals and controls: the lists after each, by the number each marker was made in. */
    static String lists() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Rand r = new Rand(67);
        MapMarkers all = Vars.state.markers = new MapMarkers();
        Seq<MapObjectives.ObjectiveMarker> made = new Seq<>();
        for(int i = 0; i < 700; i++){
            int kind = r.random(0, 99), id = r.random(-2, 9);
            String op;
            if(kind == 0){
                all.clear();
                op = "[\"clear\"]";
            }else if(kind == 1){
                all.add(id, null);
                op = "[\"nothing\", " + id + "]";
            }else if(kind < 40){
                MapObjectives.ObjectiveMarker m = new MapObjectives.PointMarker();
                m.world = r.chance(0.5) ? 1 : -1;
                m.minimap = r.chance(0.5) ? 1 : -1;
                m.light = r.chance(0.5) ? 1 : -1;
                op = "[\"add\", " + id + ", " + m.world + ", " + m.minimap + ", " + m.light + "]";
                made.add(m);
                all.add(id, m);
            }else if(kind < 55){
                all.remove(id);
                op = "[\"remove\", " + id + "]";
            }else{
                LMarkerControl type = new LMarkerControl[]{LMarkerControl.world, LMarkerControl.minimap, LMarkerControl.light}[r.random(2)];
                double p = r.chance(0.1) ? Double.NaN : r.random(0, 1);
                if(all.has(id)) all.get(id).control(type, p, 0, 0);
                op = "[\"control\", " + id + ", " + str(type.name()) + ", " + hex(p) + "]";
            }
            StringJoiner lists = new StringJoiner(", ", "[", "]");
            for(var list : Seq.with(all.worldMarkers, all.mapMarkers, all.lightMarkers)){
                StringJoiner row = new StringJoiner(", ", "[", "]");
                for(var m : list) row.add(Integer.toString(made.indexOf(m, true)));
                lists.add(row.toString());
            }
            StringJoiner places = new StringJoiner(", ", "[", "]");
            for(int k = -2; k < 10; k++){
                var m = all.get(k);
                places.add(m == null ? "null" : "[" + m.world + ", " + m.minimap + ", " + m.light + "]");
            }
            out.add("{\"op\": " + op + ", \"lists\": " + lists + ", \"places\": " + places + ", \"size\": " + all.size() + "}");
        }
        return out.toString();
    }
}

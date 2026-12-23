package rodustry;

// Rodustry: original file (GPL-3.0).
// What a new instance of each class has that a content pack can name (tools/extract/run.sh runs it, with ContentDump.java,
// whose values these are, and VectorsMod.java, whose classes). A pack's new content starts from those values, and
// upstream's own content, which ContentDump has, shows few of them. It writes RODUSTRY_OUT/vectors/mod-defaults.json,
// for tests/core/mod/Defaults.spec.luau: by class name, sorted,
//   "from"    the nearest superclass that is here too. "new" has only what differs from it.
//   "named"   true if it was made with a name, "made". Otherwise it was made with nothing.
//   "new"     the fields of the instance, but for its id
//   "init"    for content, the fields that init() and postInit() changed. "throws" says instead which of Java's
//             exceptions they threw.
// Content and effects that aren't the base game's, but were made by the constructor or init(), are written in full,
// without their ids. Mathf's random numbers start over from SEED before each instance is made.
// The classes left out are the game's own systems, collections, and those without a field.

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.net.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

import static mindustry.Vars.*;

public class VectorsModDefaults{
    static final long SEED = 1;

    /** The game's systems, and a graph and what holds one, which have an id: no content has any of them. */
    static final Set<String> SYSTEMS = Set.of("mindustry.game.AttackIndicators", "mindustry.game.EventType",
        "mindustry.game.FogControl", "mindustry.game.FogControl$FogData", "mindustry.game.MapMarkers",
        "mindustry.game.Schematics", "mindustry.game.Teams", "mindustry.game.Universe", "mindustry.game.Waves",
        "mindustry.world.blocks.power.PowerGraph", "mindustry.world.modules.PowerModule");

    /** How many effects, and how much content of each type, the base game has. */
    static int effects;
    static int[] contents;

    static class Whole extends ContentDump.Writer{
        @Override
        void value(Object v, String path, int depth){
            boolean own = v instanceof Effect e && e.id >= effects
                || v instanceof Content c && c.id >= contents[c.getContentType().ordinal()];
            if(!own || seen.containsKey(v)){
                super.value(v, path, depth);
                return;
            }
            seen.put(v, path);
            out.append("{\"$class\": ").append(ContentDump.quote(v.getClass().getName()));
            try{
                for(ContentDump.Slot slot : ContentDump.fields(v.getClass())){
                    if(slot.key().equals("id")) continue;
                    slot.field().setAccessible(true);
                    out.append(", ").append(ContentDump.quote(slot.key())).append(": ");
                    value(slot.field().get(v), path + "." + slot.key(), depth + 1);
                }
            }catch(IllegalAccessException e){
                throw new IllegalStateException(e);
            }
            out.append('}');
        }
    }
    static final Map<Class<?>, TreeMap<String, String>> NEW = new HashMap<>();
    static final TreeMap<String, String> OUT = new TreeMap<>();

    @Test
    public void write() throws Throwable{
        Path dir = Paths.get(System.getenv("RODUSTRY_OUT"), "vectors");
        java.nio.file.Files.createDirectories(dir);
        boolean[] done = {false};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-defaults").toFile()));
                    headless = true;
                    net = new Net(null);
                    tree = new FileTree();
                    Vars.init();
                    world = new World();
                    content.createBaseContent();
                    add(logic = new Logic());
                    add(netServer = new NetServer());
                    content.init();
                    ContentDump.findFields();
                    ContentDump.findFunctions();
                    ContentLoader base = content;
                    effects = Effect.all.size;
                    contents = Arrays.stream(ContentType.all).mapToInt(t -> base.getBy(t).size).toArray();
                    // a superclass before its subclasses
                    ArrayList<Class<?>> all = new ArrayList<>(VectorsMod.allClasses().values());
                    all.sort(Comparator.comparingInt(VectorsModDefaults::depth));
                    for(Class<?> c : all){
                        if(Arrays.stream(VectorsMod.MADE).noneMatch(p -> c.getName().startsWith(p + "."))) continue;
                        if(c.getName().startsWith("mindustry.mod.") || c.getName().matches("mindustry\\.ai\\.[A-Z].*") || SYSTEMS.contains(c.getName())) continue;
                        if(ContentDump.fields(c).isEmpty()) continue;
                        content = base.copy();
                        one(c);
                    }
                    content = base;
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw error[0];
        StringJoiner lines = new StringJoiner(",\n", "{\n", "\n}\n");
        OUT.forEach((name, text) -> lines.add(ContentDump.quote(name) + ": " + text));
        java.nio.file.Files.write(dir.resolve("mod-defaults.json"), lines.toString().getBytes(StandardCharsets.UTF_8));
    }

    static int depth(Class<?> c){
        int n = 0;
        for(Class<?> k = c; k != null; k = k.getSuperclass()) n++;
        return n;
    }

    static TreeMap<String, String> fields(Object made) throws Exception{
        TreeMap<String, String> out = new TreeMap<>();
        Whole writer = new Whole();
        writer.seen.put(made, ".");
        for(ContentDump.Slot slot : ContentDump.fields(made.getClass())){
            if(slot.key().equals("id")) continue;
            slot.field().setAccessible(true);
            writer.out.setLength(0);
            writer.value(slot.field().get(made), "." + slot.key(), 1);
            out.put(slot.key(), writer.out.toString());
        }
        return out;
    }

    static String differing(TreeMap<String, String> all, TreeMap<String, String> from){
        StringJoiner out = new StringJoiner(", ", "{", "}");
        all.forEach((key, text) -> {
            if(from == null || !text.equals(from.get(key))) out.add(ContentDump.quote(key) + ": " + text);
        });
        return out.toString();
    }

    static void one(Class<?> c) throws Exception{
        arc.math.Mathf.rand.setSeed(SEED);
        Object made = VectorsMod.made(c);
        if(made == null || !ContentDump.isPlainObject(made)) return;
        TreeMap<String, String> all = fields(made);
        NEW.put(c, all);
        Class<?> from = c.getSuperclass();
        while(from != null && !NEW.containsKey(from)) from = from.getSuperclass();
        StringJoiner out = new StringJoiner(", ", "{", "}");
        if(from != null) out.add("\"from\": " + ContentDump.quote(from.getName()));
        boolean named = false;
        for(Constructor<?> k : c.getDeclaredConstructors()){
            if(k.getParameterCount() > 1 || k.getParameterCount() == 1 && k.getParameterTypes()[0] != String.class) continue;
            named = k.getParameterCount() == 1;
            break;
        }
        if(named) out.add("\"named\": true");
        out.add("\"new\": " + differing(all, from == null ? null : NEW.get(from)));
        if(made instanceof Content content){
            try{
                content.init();
                content.postInit();
                out.add("\"init\": " + differing(fields(made), all));
            }catch(Throwable t){
                out.add("\"throws\": " + ContentDump.quote(t.getClass().getName()));
            }
        }
        OUT.put(c.getName(), out.toString());
    }
}

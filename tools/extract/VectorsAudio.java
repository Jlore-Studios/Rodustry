// Rodustry: original file (GPL-3.0).
// The systems lane's vectors for sound (docs/LANES.md): what upstream's Sounds, Musics and mindustry.audio do, for
// tests/core/audio/Audio.spec.luau. tools/extract/run.sh copies this into upstream Mindustry's tests module and runs it there.
//
// data/upstream/vectors/sounds.json:
//   ids       each field of Sounds and its id (none and unset have none, -1), and Musics' fields
//   priority  each sound's settings after SoundPriority.init: "name priority maxConcurrent group interrupt fraction falloff bus"
//   scripts   SoundControl, and SoundLoops, step by step: what each step does (ops, below), then the calls it made to the
//             sound engine and what SoundControl holds. Floats are their bits.
//
// Upstream's audio classes call Soloud's native methods, which need a sound engine. So the scripts run in classes loaded
// again, by a class loader whose Soloud calls a function instead (as VectorsArc.java's audio does).
package rodustry;

import arc.*;
import arc.audio.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.math.*;
import arc.math.geom.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.audio.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.gen.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.util.*;

public class VectorsAudio{
    @Test
    public void write() throws Exception{
        byte[] soloud = soloud();
        ClassLoader loader = new ClassLoader(VectorsAudio.class.getClassLoader()){
            @Override protected Class<?> loadClass(String name, boolean resolve) throws ClassNotFoundException{
                if(!name.startsWith("arc.") && !name.startsWith("mindustry.") && !name.startsWith("rodustry.")) return super.loadClass(name, resolve);
                synchronized(getClassLoadingLock(name)){
                    Class<?> c = findLoadedClass(name);
                    if(c != null) return c;
                    try(InputStream in = getParent().getResourceAsStream(name.replace('.', '/') + ".class")){
                        if(in == null) throw new ClassNotFoundException(name);
                        byte[] data = name.equals("arc.audio.Soloud") ? soloud : in.readAllBytes();
                        return defineClass(name, data, 0, data.length);
                    }catch(IOException e){
                        throw new ClassNotFoundException(name, e);
                    }
                }
            }
        };
        Method run = Class.forName("rodustry.VectorsAudio$Scripts", true, loader).getDeclaredMethod("run");
        run.setAccessible(true);
        String out;
        try{
            out = (String)run.invoke(null);
        }catch(InvocationTargetException e){
            throw new RuntimeException(e.getCause());
        }
        File file = new File(System.getenv("RODUSTRY_OUT"), "vectors/sounds.json");
        file.getParentFile().mkdirs();
        java.nio.file.Files.write(file.toPath(), out.getBytes(StandardCharsets.UTF_8));
    }

    /** Soloud with each native method a call of engine. */
    static byte[] soloud() throws Exception{
        java.nio.file.Path work = java.nio.file.Files.createTempDirectory("audio");
        StringBuilder b = new StringBuilder("package arc.audio;\npublic class Soloud{\npublic static java.util.function.Function<Object[], Object> engine;\n");
        for(Method m : Class.forName("arc.audio.Soloud", false, VectorsAudio.class.getClassLoader()).getDeclaredMethods()){
            if(!Modifier.isNative(m.getModifiers())) continue;
            StringJoiner params = new StringJoiner(", ", "(", ")"), args = new StringJoiner(", ", "new Object[]{", "}");
            args.add("\"" + m.getName() + "\"");
            for(int i = 0; i < m.getParameterCount(); i++){
                params.add(m.getParameterTypes()[i].getSimpleName() + " p" + i);
                args.add("p" + i);
            }
            Class<?> type = m.getReturnType();
            b.append("static ").append(type.getSimpleName()).append(" ").append(m.getName()).append(params).append("{ ")
                .append(type == void.class ? "" : "return (" + type.getSimpleName() + ")").append("engine.apply(").append(args).append("); }\n");
        }
        java.nio.file.Path source = work.resolve("Soloud.java");
        java.nio.file.Files.write(source, b.append("}\n").toString().getBytes(StandardCharsets.UTF_8));
        int result = javax.tools.ToolProvider.getSystemJavaCompiler().run(null, null, null, "-d", work.toString(), source.toString());
        if(result != 0) throw new IllegalStateException("Soloud's stand-in doesn't compile");
        byte[] out = java.nio.file.Files.readAllBytes(work.resolve("arc/audio/Soloud.class"));
        new Fi(work.toFile()).deleteDirectory();
        return out;
    }

    static class Scripts{
        static final java.util.List<String> calls = new ArrayList<>();
        static final Set<Integer> valid = new HashSet<>();
        static final java.util.List<Runnable> posted = new ArrayList<>();
        static final java.util.List<String> steps = new ArrayList<>();
        static final IdentityHashMap<Object, String> names = new IdentityHashMap<>();
        static int handles, voices;
        static SoundControl control;

        static String quote(String s){
            return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"") + "\"";
        }

        static String list(Collection<String> items, String separator){
            return "[" + String.join(separator, items) + "]";
        }

        static String f(float x){
            return Float.isNaN(x) ? "nan" : String.format("%08x", Float.floatToRawIntBits(x));
        }

        /** The engine: it notes each call, and its handles and voices count up. */
        static Object engine(Object[] call){
            String name = (String)call[0];
            if(name.equals("idValid")) return valid.contains(call[1]);
            // What only asks isn't noted.
            if(name.equals("idGetPause") || name.equals("idGetLooping")) return false;
            StringBuilder line = new StringBuilder(name);
            for(int i = 1; i < call.length; i++) line.append(' ').append(call[i] instanceof Float x ? f(x) : call[i] instanceof byte[] x ? x.length + " bytes" : call[i].toString());
            if(name.equals("sourcePlay") || name.equals("sourcePlayBus")){
                valid.add(++voices);
                calls.add(line + " -> " + voices);
                return voices;
            }
            calls.add(line.toString());
            if(name.equals("idStop")) valid.remove(call[1]);
            if(name.equals("backendString")) return "engine";
            if(name.equals("idPosition")) return 0f;
            if(name.equals("streamLength") || name.equals("wavLength")) return 2d;
            if(name.equals("sourceCount")) return 0;
            if(name.startsWith("backend") || name.equals("version") || name.equals("activeVoiceCount")) return 1;
            if(name.equals("busNew") || name.contains("Load") || (name.startsWith("filter") && !name.equals("filterFade") && !name.equals("filterSet"))) return (long)++handles;
            return null;
        }

        static Field field(Class<?> c, String name) throws Exception{
            for(; c != null; c = c.getSuperclass()){
                try{
                    Field f = c.getDeclaredField(name);
                    f.setAccessible(true);
                    return f;
                }catch(NoSuchFieldException e){
                    //its superclass's, then
                }
            }
            throw new NoSuchFieldException(name);
        }

        static Object get(Object of, String name) throws Exception{
            return field(of instanceof Class<?> c ? c : of.getClass(), name).get(of instanceof Class<?> ? null : of);
        }

        static void set(Object of, String name, Object value) throws Exception{
            field(of.getClass(), name).set(of, value);
        }

        /** An object without its constructor run, for the dialogs and the scene, whose constructors need a client. */
        @SuppressWarnings("unchecked")
        static <T> T bare(Class<T> type) throws Exception{
            Field f = Class.forName("sun.misc.Unsafe").getDeclaredField("theUnsafe");
            f.setAccessible(true);
            return (T)Class.forName("sun.misc.Unsafe").getMethod("allocateInstance", Class.class).invoke(f.get(null), type);
        }

        static String name(Object o){
            return o == null ? "null" : names.getOrDefault(o, "?");
        }

        static class Source implements AmbientSource{
            float x, y, volume;
            boolean valid = true, on = true;
            Sound sound;
            @Override public boolean isValid(){ return valid; }
            @Override public boolean shouldAmbientSound(){ return on; }
            @Override public float getAmbientVolume(){ return volume; }
            @Override public Sound getAmbientSound(){ return sound; }
            @Override public float getX(){ return x; }
            @Override public float getY(){ return y; }
        }

        /**
         * SoundControl's loops, taken by their sounds' names. A plain map takes them by identity hash, which differs from
         * one machine to the next: when two start in one frame, it would decide which gets the first voice.
         */
        static class ByName extends ObjectMap<Sound, Object>{
            @Override public void each(Cons2<Sound, Object> cons){
                for(Sound s : keys().toSeq().sort(Structs.comparing(Scripts::name))) cons.get(s, get(s));
            }
        }

        static class NoMods extends mindustry.mod.Mods{
            @Override public Seq<LoadedMod> orderedMods(){ return new Seq<>(); }
        }

        static String data(Object d) throws Exception{
            StringJoiner out = new StringJoiner(" ");
            for(String n : new String[]{"volume", "pitch", "total", "sumX", "sumY", "curVolume", "totalVolume"}) out.add(f((float)get(d, n)));
            return out + " " + get(d, "soundID");
        }

        static void step(String op, Object... args) throws Exception{
            StringBuilder line = new StringBuilder(op);
            for(Object a : args) line.append(' ').append(a instanceof Float x ? f(x) : a.toString());
            // A map of sounds by identity has no order: neither do the calls for its loops.
            Collections.sort(calls);
            StringBuilder held = new StringBuilder(name(control.getCurrent())).append(' ').append(f((float)get(control, "fade"))).append(' ').append(get(control, "silenced")).append(' ').append(name(get(control, "lastRandomPlayed")))
                .append(' ').append(control.isPlaying()).append(String.format(" %08x", (int)Mathf.rand.getState(0)));
            java.util.List<String> loops = new ArrayList<>();
            ((ObjectMap<?, ?>)get(control, "sounds")).each((sound, d) -> {
                try{
                    loops.add(name(sound) + " " + data(d));
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
            });
            Collections.sort(loops);
            java.util.List<String> all = new ArrayList<>();
            for(int i = 0, n; i < calls.size(); i += n){
                n = Collections.frequency(calls, calls.get(i));
                all.add(quote(calls.get(i) + (n > 1 ? " x" + n : "")));
            }
            for(String l : loops) all.add(quote(l));
            steps.add("[" + quote(line.toString()) + ", " + quote(held.toString()) + (all.isEmpty() ? "" : ", ") + String.join(", ", all) + "]");
            calls.clear();
        }

        /** Loads every sound and all music, a byte each, as a client does. */
        static void loadAll() throws Exception{
            for(Class<?> c : new Class<?>[]{Sounds.class, Musics.class}){
                Field[] fields = c.getDeclaredFields();
                Arrays.sort(fields, Comparator.comparing(Field::getName));
                for(Field f : fields){
                    if(!Modifier.isPublic(f.getModifiers())) continue;
                    Object o = f.get(null);
                    names.put(o, f.getName());
                    if(f.getName().equals("none") || f.getName().equals("unset")) continue;
                    set(o, "handle", (long)++handles);
                    if(o instanceof Sound s){
                        s.setBus(Core.audio.soundBus);
                        // How soon one can sound again goes by the machine's clock.
                        s.setMinInterval(-1);
                    }
                }
            }
        }

        static String run() throws Exception{
            java.util.function.Function<Object[], Object> engine = Scripts::engine;
            Class.forName("arc.audio.Soloud").getField("engine").set(null, engine);
            Vars.headless = false;
            Core.settings = new MockSettings(){
                @Override public void autosave(){}
            };
            Core.app = new MockApplication(){
                @Override public ApplicationType getType(){ return ApplicationType.desktop; }
                @Override public void post(Runnable r){ posted.add(r); }
            };
            Core.settings.put("musicvol", 60);
            Core.settings.put("sfxvol", 80);
            Core.settings.put("ambientvol", 70);
            Core.camera = new Camera();
            Core.camera.width = 400f;
            Core.camera.height = 300f;
            Core.audio = new Audio(true);
            Core.audio.sfxVolume = 0.8f;
            float[] frame = {1f};
            Time.setDeltaProvider(() -> frame[0]);

            // The ids, by the statics' own names.
            java.util.List<String> ids = new ArrayList<>(), musics = new ArrayList<>(), priority = new ArrayList<>();
            java.util.List<Field> sounds = new ArrayList<>();
            for(Field f : Sounds.class.getDeclaredFields()) if(Modifier.isPublic(f.getModifiers())) sounds.add(f);
            sounds.sort(Comparator.comparing(Field::getName));
            for(Field f : sounds) ids.add(quote(f.getName() + " " + Sounds.getSoundId((Sound)f.get(null))));
            for(Field f : Musics.class.getDeclaredFields()) if(Modifier.isPublic(f.getModifiers())) musics.add(quote(f.getName()));
            Collections.sort(musics);

            loadAll();
            Seq<Sound> all = new Seq<>();
            IdentityHashMap<Object, String> paths = new IdentityHashMap<>();
            Fi folder = new Fi("sounds");
            // What the asset manager would hold: every file, by path.
            java.util.Map<String, String> files = new HashMap<>();
            java.nio.file.Path assets = new File(System.getProperty("user.dir")).toPath();
            while(!java.nio.file.Files.isDirectory(assets.resolve("core/assets/sounds")) && !java.nio.file.Files.isDirectory(assets.resolve("sounds"))) assets = assets.getParent();
            java.nio.file.Path root = java.nio.file.Files.isDirectory(assets.resolve("sounds")) ? assets : assets.resolve("core/assets");
            try(var walk = java.nio.file.Files.walk(root.resolve("sounds"))){
                walk.filter(java.nio.file.Files::isRegularFile).forEach(p -> files.put(p.getFileName().toString().replaceAll("\\.[^.]*$", ""), root.relativize(p).toString().replace('\\', '/')));
            }
            for(Field f : sounds){
                if(!files.containsKey(f.getName())) continue;
                all.add((Sound)f.get(null));
                paths.put(f.get(null), files.get(f.getName()));
            }
            Core.assets = new arc.assets.AssetManager(Fi::new){
                @SuppressWarnings("unchecked")
                @Override public synchronized <T> Seq<T> getAll(Class<T> type, Seq<T> out){ return out.addAll((Seq<T>)(Seq<?>)all); }
                @Override public synchronized <T> String getAssetFileName(T asset){ return paths.get(asset); }
                @SuppressWarnings("unchecked")
                @Override public synchronized <T> T getOrNull(String fileName, Class<T> type){
                    return fileName.equals("music/game4.ogg") ? (T)Musics.game4 : fileName.equals("land.mp3") ? (T)Musics.land : fileName.equals("fine") ? (T)Musics.fine : null;
                }
            };

            Vars.content = new ContentLoader();
            StatusEffects.load();
            Vars.state = new GameState();
            Vars.state.rules = new Rules();
            Vars.ui = bare(UI.class);
            Vars.ui.planet = bare(mindustry.ui.dialogs.PlanetDialog.class);
            Vars.ui.editor = bare(mindustry.editor.MapEditorDialog.class);
            var params = bare(mindustry.graphics.g3d.PlanetParams.class);
            params.planet = bare(mindustry.type.Planet.class);
            params.planet.launchMusic = Musics.launch;
            set(Vars.ui.planet, "state", params);
            Core.scene = bare(arc.scene.Scene.class);
            Vars.player = bare(Player.class);
            Vars.player.team(Team.sharded);
            Vars.control = bare(Control.class);
            Vars.mods = bare(NoMods.class);

            Mathf.rand = new Rand(21);
            control = new SoundControl();
            set(control, "sounds", new ByName());
            set(Vars.control, "sound", control);
            SoundPriority.init();
            for(Field f : sounds){
                Object s = f.get(null);
                priority.add(quote(f.getName() + " " + f((float)get(s, "priority")) + " " + get(s, "maxConcurrent") + " " + get(s, "concurrentGroup") + " " + f((float)get(s, "minInterruptAbsolute")) + " " + f((float)get(s, "minInterruptFraction"))
                    + " " + f((float)get(s, "falloffOffset")) + " " + (get(s, "bus") == control.uiBus ? "ui" : get(s, "bus") == Core.audio.soundBus ? "sound" : "none")));
            }
            calls.clear();
            step("new");

            Events.fire(new EventType.ClientLoadEvent());
            step("clientLoad");
            java.util.List<String> ui = new ArrayList<>();
            for(Field f : sounds) if(get(f.get(null), "bus") == control.uiBus) ui.add(quote(f.getName()));

            Rand r = new Rand(77);
            Sound[] some = {Sounds.loopDrill, Sounds.loopHum, Sounds.loopSmelter, Sounds.none, Sounds.beamHeal};
            Music[] music = {Musics.menu, Musics.land, Musics.game1, Musics.launch};
            java.util.List<Source> sources = new ArrayList<>();
            SoundLoop[] loops = {new SoundLoop(Sounds.loopSpray, 0.8f), new SoundLoop(Sounds.beamMeltdown, 1f), new SoundLoop(Sounds.loopHum, 0f)};
            Unit boss = bare(UnitEntity.class);
            for(int i = 0; i < 1500; i++){
                switch(r.random(0, 27)){
                    case 0 -> {
                        GameState.State s = GameState.State.values()[r.chance(0.65) ? 2 : r.random(0, 2)];
                        set(Vars.state, "state", s);
                        step("state", s.name());
                    }
                    case 1 -> {
                        boolean on = r.chance(0.25);
                        set(Core.scene, "scrollFocus", on ? bare(mindustry.ui.dialogs.BaseDialog.class) : null);
                        step("dialog", on);
                    }
                    case 2 -> {
                        boolean planet = r.chance(0.3), editor = r.chance(0.3);
                        set(Vars.ui.planet, "stage", planet ? Core.scene : null);
                        set(Vars.ui.editor, "stage", editor ? Core.scene : null);
                        step("ui", planet, editor);
                    }
                    case 3 -> {
                        String rule = new String[]{"editor", "disableMusic", "alwaysPlayMusic"}[r.random(0, 2)];
                        boolean on = r.chance(0.25);
                        Rules.class.getField(rule).set(Vars.state.rules, on);
                        step("rule", rule, on);
                    }
                    case 4 -> {
                        Vars.state.rules.musicVolume = r.random(-0.2f, 1.4f);
                        step("musicVolume", Vars.state.rules.musicVolume);
                    }
                    case 5 -> {
                        String key = new String[]{"musicvol", "ambientvol"}[r.random(0, 1)];
                        int volume = r.chance(0.2) ? 0 : r.random(1, 100);
                        Core.settings.put(key, volume);
                        step("setting", key, volume);
                    }
                    case 6 -> {
                        boolean on = r.chance(0.3);
                        Core.settings.put("alwaysmusic", on);
                        step("alwaysmusic", on);
                    }
                    case 7 -> {
                        if(control.getCurrent() != null) valid.remove(get(control.getCurrent(), "voice"));
                        step("finished");
                    }
                    case 8 -> {
                        control.keepSilent();
                        step("keepSilent");
                    }
                    case 9 -> {
                        Music m = music[r.random(0, 3)];
                        boolean interrupt = r.chance(0.5);
                        control.playMusic(m, interrupt);
                        step("playMusic", name(m), interrupt);
                    }
                    case 10 -> {
                        if(!r.chance(0.3)) continue;
                        control.stop();
                        step("stop");
                    }
                    case 11 -> {
                        if(!r.chance(0.2)) continue;
                        Events.fire(new EventType.ResetEvent());
                        sources.clear();
                        posted.clear();
                        step("reset");
                    }
                    case 12 -> {
                        Vars.state.wave = r.random(0, 60);
                        Vars.state.enemies = r.random(0, 40);
                        step("wave", Vars.state.wave, Vars.state.enemies);
                    }
                    case 13 -> {
                        boolean on = r.chance(0.3);
                        Vars.state.teams.bosses.clear();
                        if(on) Vars.state.teams.bosses.add(boss);
                        step("boss", on);
                    }
                    case 14 -> {
                        // A wave, whose music starts 8 to 15 seconds later: with no units, a boss or others.
                        int with = r.random(0, 2);
                        Vars.state.rules.spawns.clear();
                        if(with > 0){
                            var group = new SpawnGroup();
                            group.effect = with == 1 ? StatusEffects.boss : StatusEffects.none;
                            group.begin = 0;
                            group.unitScaling = SpawnGroup.never;
                            Vars.state.rules.spawns.add(group);
                        }
                        Events.fire(new EventType.WaveEvent());
                        for(int t = 0; t < 901; t++) Time.update();
                        step("waveEvent", with);
                    }
                    case 15 -> {
                        int which = r.random(0, 3);
                        var kept = which == 0 ? null : Seq.with(new MusicContainer("game4"), new MusicContainer("nothing"), new MusicContainer("land"), new MusicContainer("fine"), new MusicContainer());
                        if(kept != null) kept.truncate(which + 1);
                        if(r.chance(0.5)){
                            Vars.state.rules.ambientMusic = kept;
                            step("ambientMusic", which);
                        }else{
                            Vars.state.rules.darkMusic = kept;
                            step("darkMusic", which);
                        }
                    }
                    case 16 -> {
                        // How long since the last piece: the clock is the machine's.
                        long ago = new long[]{1_000_000_000L, -1_000_000_000L, 170_000L, 190_000L}[r.random(0, 3)];
                        set(control, "lastPlayed", Time.millis() - ago);
                        step("lastPlayed", ago);
                    }
                    case 26 -> {
                        // The rules' planet: none, or one with or without music of its own that may always play.
                        int which = r.random(0, 3);
                        mindustry.type.Planet planet = which == 0 ? null : bare(mindustry.type.Planet.class);
                        if(which > 0) planet.alwaysPlayMusic = which == 3;
                        if(which > 1){
                            planet.ambientMusic = Seq.with(Musics.game2, Musics.game3);
                            planet.darkMusic = Seq.with(Musics.game5, Musics.game6);
                        }
                        Vars.state.rules.planet = planet;
                        step("planet", which);
                    }
                    case 27 -> {
                        // How long the frames are from here on.
                        frame[0] = r.chance(0.5) ? 1f : r.random(0.25f, 2f);
                        step("delta", frame[0]);
                    }
                    case 17 -> {
                        Core.camera.position.set(r.random(0f, 400f), r.random(0f, 400f));
                        step("camera", Core.camera.position.x, Core.camera.position.y);
                    }
                    case 18 -> {
                        Sound s = some[r.random(0, 4)];
                        float volume = r.random(0f, 0.6f);
                        control.loop(s, volume);
                        step("loop", name(s), volume);
                    }
                    case 19 -> {
                        Sound s = some[r.random(0, 4)];
                        float x = r.random(0f, 500f), y = r.random(0f, 500f), volume = r.random(0f, 1f), pitch = r.chance(0.5) ? 1f : r.random(0.5f, 1.5f);
                        control.loop(s, new Vec2(x, y), volume, pitch);
                        step("loopAt", name(s), x, y, volume, pitch);
                    }
                    case 20 -> {
                        Source s = new Source();
                        s.x = r.random(0f, 500f);
                        s.y = r.random(0f, 500f);
                        s.volume = r.random(0f, 0.8f);
                        s.sound = some[r.random(0, 2)];
                        sources.add(s);
                        control.addAmbientSource(s);
                        step("source", name(s.sound), s.x, s.y, s.volume);
                    }
                    case 21 -> {
                        if(sources.isEmpty()) continue;
                        int n = r.random(0, sources.size() - 1);
                        Source s = sources.get(n);
                        s.on = r.chance(0.7);
                        s.valid = r.chance(0.7);
                        step("change", n, s.on, s.valid);
                    }
                    case 22 -> {
                        // The thread's start is posted; its turns are taken by hand.
                        Object thread = get(control, "ambientThread");
                        if(thread == null) continue;
                        if(!posted.isEmpty()){
                            posted.clear();
                            set(control, "launchingAmbientThread", false);
                        }
                        Method pass = thread.getClass().getDeclaredMethod("doLoop");
                        pass.setAccessible(true);
                        pass.invoke(thread);
                        step("pass");
                    }
                    case 23 -> {
                        int n = r.random(0, 2);
                        float x = r.random(0f, 500f), y = r.random(0f, 500f), scale = r.random(0f, 1.2f);
                        boolean on = r.chance(0.6), scaled = r.chance(0.5);
                        int times = r.random(1, 25);
                        for(int t = 0; t < times; t++){
                            if(scaled) loops[n].update(x, y, on, scale);
                            else loops[n].update(x, y, on);
                        }
                        step("soundLoop", n, x, y, on, scaled ? scale : -1f, times);
                    }
                    case 24 -> {
                        if(!r.chance(0.3)) continue;
                        int n = r.random(0, 2);
                        loops[n].stop();
                        step("soundLoopStop", n);
                    }
                    default -> {}
                }
                int frames = r.chance(0.2) ? r.random(20, 140) : r.random(0, 3);
                for(int t = 0; t < frames; t++){
                    Time.update();
                    control.update();
                }
                if(frames > 0) step("frames", frames);
            }
            return "{\"ids\": " + list(ids, ", ") + ",\n\"musics\": " + list(musics, ", ") + ",\n\"ui\": " + list(ui, ", ") + ",\n\"priority\": " + list(priority, ",\n") + ",\n\"steps\": " + list(steps, ",\n") + "}\n";
        }
    }
}

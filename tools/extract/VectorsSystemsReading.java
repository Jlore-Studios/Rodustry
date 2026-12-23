// Rodustry: original file (GPL-3.0).
// The systems lane's vectors for its second reading of io/, core/ and async/: what no other vector reached. The texts of
// a version, the content that ContentLoader's short methods find, what writeObject says of what it can't write, what a
// game does whose events reset it, and which PerfCounters an update times. Written to
// RODUSTRY_OUT/vectors/systems-reading.json for tests/core/core/SecondReading.spec.luau. Run it with:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/Vectors.java tools/extract/VectorsView.java \
//     tools/extract/VectorsSystems.java tools/extract/VectorsSystemsReading.java
package rodustry;

import arc.*;
import arc.func.*;
import arc.graphics.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.io.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.core.GameState.*;
import mindustry.entities.bullet.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.io.*;
import mindustry.maps.*;
import mindustry.type.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.util.StringJoiner;

import static rodustry.VectorsSystems.*;

public class VectorsSystemsReading{
    static String versions(){
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        String type = Version.type, modifier = Version.modifier, hash = Version.commitHash;
        int build = Version.build, revision = Version.revision;
        for(String t : new String[]{"official", "bleeding-edge"}){
            for(int b : new int[]{-5, -1, 0, 146}){
                for(int r : new int[]{0, 3}){
                    for(String h : new String[]{"unknown", "abc"}){
                        Version.type = t;
                        Version.modifier = "release";
                        Version.build = b;
                        Version.revision = r;
                        Version.commitHash = h;
                        out.add("[" + quote(t) + ", " + b + ", " + r + ", " + quote(h) + ", " + quote(Version.combined()) + ", " + quote(Version.buildString()) + "]");
                    }
                }
            }
        }
        Version.type = type;
        Version.modifier = modifier;
        Version.commitHash = hash;
        Version.build = build;
        Version.revision = revision;
        return out.toString();
    }

    static String content(){
        int size = Vars.content.bullets().size;
        StringJoiner bullets = new StringJoiner(", ", "[", "]");
        for(int id : new int[]{-1, 0, 7, size - 1, size}){
            BulletType bullet = Vars.content.bullet(id);
            bullets.add("[" + id + ", " + (bullet == null ? "null, null" : bullet.id + ", " + Float.floatToIntBits(bullet.damage)) + "]");
        }
        StringJoiner weathers = new StringJoiner(", ", "[", "]");
        for(String name : new String[]{"snowing", "rain", "sporestorm", "suspend-particles", "copper", "nothing"}){
            Weather weather = Vars.content.weather(name);
            weathers.add("[" + quote(name) + ", " + (weather == null ? "null" : weather.id) + "]");
        }
        return "{\"size\": " + size + ", \"bullets\": " + bullets + ", \"weathers\": " + weathers + "}";
    }

    static String unknown(String name, Object object){
        try{
            TypeIO.writeObject(new Writes(new DataOutputStream(new ByteArrayOutputStream())), object);
            return "[" + quote(name) + ", null]";
        }catch(Exception e){
            return "[" + quote(name) + ", " + quote(e.getClass().getSimpleName() + ": " + e.getMessage()) + "]";
        }
    }

    static String unknowns(){
        StringJoiner out = new StringJoiner(",\n", "[", "]");
        out.add(unknown("short", new short[]{1, 2}));
        out.add(unknown("long", new long[]{1, 2}));
        out.add(unknown("float", new float[]{1, 2}));
        out.add(unknown("double", new double[]{1, 2}));
        out.add(unknown("char", new char[]{1, 2}));
        out.add(unknown("String", new String[]{"a", "b"}));
        out.add(unknown("Rect", new Rect()));
        out.add(unknown("Color", new Color()));
        out.add(unknown("ObjectMap", new ObjectMap<>()));
        out.add(unknown("Rules", new Rules()));
        return out.toString();
    }

    static String state(){
        GameState state = Vars.state;
        return "{\"state\": " + quote(state.getState().name()) + ", \"sector\": " + (state.rules.sector != null) + ", \"attackMode\": " + state.rules.attackMode +
            ", \"waves\": " + state.rules.waves + ", \"gameOver\": " + state.gameOver + ", \"wave\": " + state.wave +
            ", \"wavetime\": " + Float.floatToIntBits(state.wavetime) + ", \"enemies\": " + state.enemies + "}";
    }

    static void begin(){
        Vars.logic.reset();
        Vars.world.resize(20, 20).fill();
    }

    /** Runs the job with a listener that resets the game on the event, if it is to. */
    static <T> void hearing(Class<T> event, boolean resets, Runnable job){
        arc.func.Cons<T> listener = e -> {
            if(resets) Vars.logic.reset();
        };
        Events.on(event, listener);
        job.run();
        Events.remove(event, listener);
    }

    /** A sector whose last wave is over, and that is to be attacked next. */
    static void lastWave(SectorPreset preset){
        Vars.state.rules.sector = preset.sector;
        Vars.state.rules.waves = true;
        Vars.state.rules.winWave = 5;
        Vars.state.wave = 6;
    }

    static String resets(){
        StringJoiner out = new StringJoiner(",\n", "{", "}");
        for(boolean resets : new boolean[]{false, true}){
            // Its last core falls with the last wave.
            begin();
            SectorPreset preset = SectorPresets.groundZero;
            boolean was = preset.attackAfterWaves;
            preset.attackAfterWaves = true;
            lastWave(preset);
            Vars.spawner.getSpawns().add(Vars.world.tile(3, 3));
            Vars.state.set(State.paused);
            hearing(GameOverEvent.class, resets, () -> Vars.logic.update());
            out.add("\"over " + resets + "\": " + state());
            if(resets){
                // What hears of it starts the next game, which is as far.
                begin();
                lastWave(preset);
                Vars.state.set(State.paused);
                Cons<GameOverEvent> next = e -> {
                    Vars.logic.reset();
                    lastWave(preset);
                };
                Events.on(GameOverEvent.class, next);
                Vars.logic.update();
                Events.remove(GameOverEvent.class, next);
                out.add("\"over next\": " + state());
            }
            preset.attackAfterWaves = was;
            Vars.spawner.getSpawns().clear();

            begin();
            Vars.state.set(State.playing);
            hearing(WaveEvent.class, resets, () -> NetClient.stateSnapshot(120f, 7, 3, true, true, 0, (byte)60, 1L, 2L, new byte[]{0}));
            out.add("\"snapshot " + resets + "\": " + state());

            begin();
            Vars.state.wave = 4;
            WaveSpawner spawner = Vars.spawner;
            Vars.spawner = new WaveSpawner(){
                @Override
                public void spawnEnemies(){
                    if(resets) Vars.logic.reset();
                }
            };
            Vars.logic.runWave();
            Vars.spawner = spawner;
            out.add("\"wave " + resets + "\": " + state());
        }
        begin();
        return out.toString();
    }

    static int count(PerfCounter counter) throws Exception{
        var mean = PerfCounter.class.getDeclaredField("mean");
        mean.setAccessible(true);
        return ((WindowedMean)mean.get(counter)).getCount();
    }

    /** How many times each counter was given a time, by what ran three times. */
    static String times(Runnable job) throws Exception{
        int[] before = new int[PerfCounter.all.length];
        for(PerfCounter c : PerfCounter.all) before[c.ordinal()] = count(c);
        for(int i = 0; i < 3; i++) job.run();
        StringJoiner out = new StringJoiner(", ", "{", "}");
        for(PerfCounter c : PerfCounter.all) out.add(quote(c.name()) + ": " + (count(c) - before[c.ordinal()]));
        return out.toString();
    }

    static String counters() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{", "}");
        begin();
        Vars.logic.update();
        out.add("\"menu\": " + times(() -> Vars.logic.update()));
        Vars.state.rules.canGameOver = false;
        Vars.state.set(State.playing);
        out.add("\"playing\": " + times(() -> Vars.logic.update()));
        Vars.state.rules.editor = true;
        out.add("\"editor\": " + times(() -> Vars.logic.update()));
        Vars.state.rules.editor = false;
        Vars.state.set(State.paused);
        out.add("\"paused\": " + times(() -> Vars.logic.update()));
        mindustry.async.PhysicsProcess physics = new mindustry.async.PhysicsProcess();
        out.add("\"no physics\": " + times(physics::begin));
        physics.init();
        out.add("\"physics\": " + times(physics::begin));
        begin();
        return out.toString();
    }

    /** Whether a client's game that loses its server's fog as an update begins has it back as the update ends. */
    static String guard(){
        begin();
        MapPreviewLoader.setupLoaders();
        mindustry.net.Net net = Vars.net;
        Vars.net = new mindustry.net.Net(null){
            @Override
            public boolean client(){
                return true;
            }
        };
        Vars.state.rules.fog = true;
        Events.fire(new WorldLoadEvent());
        Vars.state.set(State.playing);
        Runnable clear = () -> Vars.state.rules.fog = false;
        Events.run(Trigger.beforeGameUpdate, clear);
        Vars.logic.update();
        Vars.net = net;
        return "" + Vars.state.rules.fog;
    }

    @Test
    public void write() throws Exception{
        String folder = System.getenv("RODUSTRY_OUT");
        if(folder == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = java.nio.file.Paths.get(folder, "vectors");
        java.nio.file.Files.createDirectories(dir);
        String made = boot(() -> {
            Vars.netClient = new NetClient();
            StringJoiner out = new StringJoiner(",\n", "{\n", "\n}\n");
            out.add("\"versions\": " + versions());
            out.add("\"content\": " + content());
            out.add("\"unknowns\": " + unknowns());
            out.add("\"resets\": " + resets());
            out.add("\"counters\": " + counters());
            // Last, since what it listens for stays.
            out.add("\"guard\": " + guard());
            return out.toString();
        });
        java.nio.file.Files.write(dir.resolve("systems-reading.json"), made.getBytes(StandardCharsets.UTF_8));
    }
}

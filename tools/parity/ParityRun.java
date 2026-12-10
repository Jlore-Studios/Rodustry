// Rodustry: original file (GPL-3.0).
// The Java side of the parity harness (docs/PLAN.md, M2). tools/parity/run.sh copies this into upstream Mindustry's
// own tests module and runs it there, so it starts Mindustry headless the way Mindustry's tests do. It runs every
// scenario in RODUSTRY_SCENARIOS (parity/scenarios/*.json) in real Mindustry and writes each one's digest to
// RODUSTRY_OUT/<name>.json, which tools/parity compares with the Luau port's digest of the same scenario.
//
// A scenario (parity/README.md has the format):
//   map       {"width": w, "height": h, "floor": "<block name>"}: a generated map, every tile that floor
//   rules     {"<Rules field>": value}: booleans and numbers, set on a new Rules
//   ticks     how many updates to run; each is one logic.update() with Time.delta fixed at 1
//   sample    a digest every this many ticks, and one at tick 0 (after logic.play())
//   metrics   the names of the values each digest holds (METRICS below)
//
// The digest: {"scenario": name, "samples": [{"tick": t, <metric>: value, ...}, ...]}. Floats are written with
// Float.toString, the shortest text that reads back to the same 32-bit value.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.util.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.net.*;
import mindustry.world.*;
import mindustry.world.blocks.environment.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;
import java.util.function.*;

import static mindustry.Vars.*;

public class ParityRun{
    static final Map<String, Supplier<Object>> METRICS = new LinkedHashMap<>();

    static{
        METRICS.put("wave", () -> state.wave);
        METRICS.put("wavetime", () -> state.wavetime);
        METRICS.put("enemies", () -> state.enemies);
        METRICS.put("updateId", () -> state.updateId);
        METRICS.put("gameOver", () -> state.gameOver);
        METRICS.put("time", () -> Time.time);
        METRICS.put("units", () -> Groups.unit.size());
        METRICS.put("buildings", () -> Groups.build.size());
        METRICS.put("bullets", () -> Groups.bullet.size());
    }

    @Test
    public void run() throws Throwable{
        String scenarios = System.getenv("RODUSTRY_SCENARIOS");
        String out = System.getenv("RODUSTRY_OUT");
        if(scenarios == null || out == null) throw new IllegalStateException("set RODUSTRY_SCENARIOS and RODUSTRY_OUT");

        launch();

        Path outDir = Paths.get(out);
        java.nio.file.Files.createDirectories(outDir);
        List<Path> files = new ArrayList<>();
        try(var stream = java.nio.file.Files.list(Paths.get(scenarios))){
            stream.filter(p -> p.toString().endsWith(".json")).forEach(files::add);
        }
        Collections.sort(files);
        if(files.isEmpty()) throw new IllegalStateException("no scenarios in " + scenarios);

        for(Path file : files){
            String name = file.getFileName().toString().replaceAll("\\.json$", "");
            Jval scenario = Jval.read(new String(java.nio.file.Files.readAllBytes(file), StandardCharsets.UTF_8));
            String digest = runScenario(name, scenario);
            java.nio.file.Files.write(outDir.resolve(name + ".json"), digest.getBytes(StandardCharsets.UTF_8));
        }
    }

    /** Starts Mindustry headless, as upstream's ApplicationTests does, then stops its loop so this thread steps it. */
    static void launch() throws Throwable{
        boolean[] begins = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-parity").toFile()));
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                headless = true;
                net = new Net(null);
                tree = new FileTree();
                Vars.init();
                world = new World();
                content.createBaseContent();
                add(logic = new Logic());
                add(netServer = new NetServer());
                content.init();
            }

            @Override
            public void init(){
                super.init();
                begins[0] = true;
                // Ends the headless loop at its next sleep, so it never updates the game on its own thread.
                Thread.currentThread().interrupt();
            }
        };

        new HeadlessApplication(core, t -> {
            if(!begins[0]) error[0] = t;
        });

        while(!begins[0]){
            if(error[0] != null) throw error[0];
            Thread.sleep(10);
        }
        // Let the loop thread reach its sleep and stop.
        Thread.sleep(100);
    }

    static String runScenario(String name, Jval scenario) throws Exception{
        Jval map = scenario.get("map");
        int ticks = scenario.getInt("ticks", 0);
        int sample = scenario.getInt("sample", 0);
        if(map == null || ticks <= 0 || sample <= 0) throw new IllegalArgumentException(name + ": needs map, ticks and sample");
        List<String> metrics = new ArrayList<>();
        for(Jval m : scenario.get("metrics").asArray()){
            if(!METRICS.containsKey(m.asString())) throw new IllegalArgumentException(name + ": unknown metric " + m.asString());
            metrics.add(m.asString());
        }

        logic.reset();
        // Each scenario starts at game time 0, whatever ran before it in this JVM.
        Time.setInternalTime(0);
        Time.setDeltaProvider(() -> 1f);

        Rules rules = new Rules();
        Jval ruleValues = scenario.get("rules");
        if(ruleValues != null){
            Jval.JsonMap values = ruleValues.asObject();
            for(int i = 0; i < values.size; i++){
                setRule(rules, values.getKeyAt(i), values.getValueAt(i));
            }
        }
        state.rules = rules;

        Block floor = content.block(map.getString("floor", "stone"));
        if(!(floor instanceof Floor f)) throw new IllegalArgumentException(name + ": " + map.getString("floor", "") + " is not a floor");
        Tiles tiles = world.resize(map.getInt("width", 0), map.getInt("height", 0));
        world.beginMapLoad();
        tiles.fill();
        for(Tile tile : tiles){
            tile.setFloor(f);
        }
        world.endMapLoad();

        logic.play();

        StringBuilder out = new StringBuilder();
        out.append("{\"scenario\": ").append(quote(name)).append(", \"samples\": [\n");
        sample(out, 0, metrics);
        for(int tick = 1; tick <= ticks; tick++){
            logic.update();
            if(tick % sample == 0){
                out.append(",\n");
                sample(out, tick, metrics);
            }
        }
        out.append("\n]}\n");
        return out.toString();
    }

    static void setRule(Rules rules, String key, Jval value) throws Exception{
        Field field = Rules.class.getField(key);
        Class<?> type = field.getType();
        if(type == boolean.class) field.setBoolean(rules, value.asBool());
        else if(type == int.class) field.setInt(rules, value.asInt());
        else if(type == float.class) field.setFloat(rules, value.asFloat());
        else throw new IllegalArgumentException("rule " + key + " is a " + type.getName() + ", which scenarios can't set yet");
    }

    static void sample(StringBuilder out, int tick, List<String> metrics){
        out.append("{\"tick\": ").append(tick);
        for(String metric : metrics){
            out.append(", ").append(quote(metric)).append(": ").append(json(METRICS.get(metric).get()));
        }
        out.append('}');
    }

    static String json(Object v){
        if(v instanceof Float f){
            if(f.isNaN() || f.isInfinite()) throw new IllegalStateException("metric is " + f);
            return Float.toString(f);
        }
        return String.valueOf(v);
    }

    static String quote(String s){
        return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"") + "\"";
    }
}

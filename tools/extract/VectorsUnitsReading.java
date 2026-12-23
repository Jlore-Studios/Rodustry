// Rodustry: original file (GPL-3.0).
// What a second reading of src/core/{ai,game,maps,type} and entities/abilities next to upstream's Java found to differ,
// written to RODUSTRY_OUT/vectors/units-reading.json: one named case for each. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUnitsReading.java
//
// tests/core/Reading.spec.luau does the same in the port. A float is written as its bits.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.net.Net;
import mindustry.type.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsUnitsReading{
    static final Map<String, String> cases = new LinkedHashMap<>();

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
                    java.nio.file.Path data = java.nio.file.Files.createTempDirectory("rodustry-units-reading");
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

                    types();

                    StringBuilder json = new StringBuilder("{");
                    for(var entry : cases.entrySet()){
                        json.append(json.length() == 1 ? "\n" : ",\n").append(quote(entry.getKey())).append(": ").append(entry.getValue());
                    }
                    java.nio.file.Files.write(dir.resolve("units-reading.json"), json.append("\n}\n").toString().getBytes(StandardCharsets.UTF_8));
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

    /** The characters' codes. */
    static String codes(String s){
        StringBuilder out = new StringBuilder("[");
        for(int i = 0; i < s.length(); i++) out.append(i == 0 ? "" : ", ").append((int)s.charAt(i));
        return out.append("]").toString();
    }

    static String names(Seq<Item> items){
        StringBuilder out = new StringBuilder("[");
        for(int i = 0; i < items.size; i++) out.append(i == 0 ? "" : ", ").append(quote(items.get(i).name));
        return out.append("]").toString();
    }

    static void types(){
        Sector sector = Planets.serpulo.sectors.get(3);
        sector.info.icon = "power";
        cases.put("sector icon", codes(sector.iconChar()));
        // An icon that this version doesn't have, as a mod's or a later version's save can name.
        sector.info.icon = "no-such-icon";
        cases.put("sector icon unknown", codes(sector.iconChar()));
        cases.put("item ores", names(Item.getAllOres()));
    }
}

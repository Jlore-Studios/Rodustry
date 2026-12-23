// Rodustry: original file (GPL-3.0).
// The liquids lane's test vectors for the loadouts a universe remembers and launches (docs/LANES.md), written to
// RODUSTRY_OUT/vectors/liquids-loadouts.json: what upstream's Universe and Schematics.placeLaunchLoadout do, step by step.
// tests/core/game/Schematics.spec.luau makes the same steps.
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsLiquidsLoadouts.java tools/extract/VectorsLiquidsSchematics.java tools/extract/VectorsLiquids.java
package rodustry;

import arc.*;
import arc.math.*;
import arc.struct.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.storage.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.*;

import static rodustry.VectorsLiquidsSchematics.*;

public class VectorsLiquidsLoadouts{
    static final Rand rand = new Rand(VectorsLiquids.seed + 6);

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        List<String> parts = new ArrayList<>();
        VectorsLiquids.headless(() -> parts.add("\"launch\": " + launch()));
        java.nio.file.Files.write(dir.resolve("liquids-loadouts.json"), ("{\n" + String.join(",\n", parts) + "\n}\n").getBytes(StandardCharsets.UTF_8));
    }

    static <T> T pick(T... of){
        return of[rand.random(of.length - 1)];
    }

    // ---- the loadouts ----

    static String who(Schematic s){
        return s == null ? "null" : text((s.file == null ? "-" : s.file.nameWithoutExtension()) + " " + s.width + "x" + s.height + " " + s.tiles.size + " " + s.tiles.first().block.name + " " + s.tiles.first().rotation);
    }

    /** What a universe remembers to launch, and what launching places. */
    static String launch() throws Exception{
        Vars.universe = new Universe();
        Core.settings.setJson(mindustry.io.JsonIO.json);
        Block[] cores = {Blocks.coreShard, Blocks.coreFoundation, Blocks.coreNucleus, Blocks.coreBastion};
        Schematics before = Vars.schematics;
        List<String> steps = new ArrayList<>();
        for(int n = 0; n < 120; n++){
            if(n % 40 == 0){
                Vars.universe.clearLoadoutInfo();
                Vars.schematicDirectory.deleteDirectory();
                Vars.schematicDirectory.mkdirs();
                Vars.schematics = new Schematics();
                Vars.schematics.load();
                for(int i = 0; i < 3; i++){
                    Schematic s = new Schematic(Seq.with(new Schematic.Stile(cores[i % 2], 2, 2, null, (byte)i), new Schematic.Stile(Blocks.router, 5, 5, null, (byte)0)), StringMap.of("name", "mine " + i), 8, 8);
                    Vars.schematics.add(s);
                }
            }
            CoreBlock core = (CoreBlock)pick(cores);
            String op = pick("alone", "update", "loadout", "last", "resources", "place", "place"), arg = "null", result = "null";
            Sector sector = rand.chance(0.5) ? null : rand.chance(0.5) ? SectorPresets.groundZero.sector : SectorPresets.onset.sector;
            Vars.state.rules.sector = sector;
            boolean none = n == 7;
            Schematics has = Vars.schematics;
            if(none) Vars.schematics = null;
            if(none) op = "loadout";
            switch(op){
                case "alone": Vars.universe.updateLoadout(core); break;
                case "update":
                    Seq<Schematic> all = Vars.schematics.getLoadouts(core);
                    int i = rand.random(all.size - 1);
                    arg = who(all.get(i));
                    Vars.universe.updateLoadout(core, all.get(i));
                    break;
                case "loadout": result = who(Vars.universe.getLoadout(core)); break;
                case "last":
                    if(rand.chance(0.3)){
                        Vars.universe.clearLoadoutInfo();
                        arg = text("clear");
                    }
                    result = who(Vars.universe.getLastLoadout());
                    break;
                case "resources":
                    ItemSeq items = new ItemSeq();
                    StringJoiner list = new StringJoiner(", ", "[", "]");
                    for(int k = rand.random(0, 4); k > 0; k--){
                        Item item = Vars.content.items().random(rand);
                        int amount = rand.random(1, 6000);
                        items.add(item, amount);
                        list.add(row(item.id, amount));
                    }
                    arg = list.toString();
                    Vars.universe.updateLaunchResources(items);
                    break;
                default:
                    world();
                    int x = rand.random(-2, size + 1), y = rand.random(-2, size + 1);
                    arg = row(x, y);
                    try{
                        Schematics.placeLaunchLoadout(x, y);
                        Tile tile = Vars.world.tile(x, y);
                        StringJoiner held = new StringJoiner(", ", "[", "]");
                        tile.build.items.each((item, amount) -> held.add(row(item.id, amount)));
                        result = row(text(tile.build.block.name), tile.build.team.id, held);
                    }catch(RuntimeException e){
                        result = text(e.getClass().getSimpleName());
                    }
            }
            Vars.schematics = has;
            steps.add(row(text(op), text(core.name), sector == null ? "null" : text(sector.preset.name), none, arg, result, text(Core.settings.getString("lastloadout-" + core.name, "none"))));
        }
        Vars.schematics = before;
        Vars.universe = null;
        Vars.state.rules.sector = null;
        Groups.clear();
        return rows(steps);
    }
}

// Rodustry: original file (GPL-3.0).
// Upstream's maps and old saves from end to end, as a server plays them and a player joins, written to
// RODUSTRY_OUT/vectors/save-played.json:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsSavesMaps.java tools/extract/VectorsSavesWorlds.java \
//     tools/extract/VectorsSaves.java
//
// One row a file, in VectorsSaves.filePaths' order, each as the server's host command starts a map, in the mode of its place:
//   "path"
//   "thrown": what starting it throws, and then nothing more; or
//   "sent": what a server sends a player who joins, as VectorsSavesWorlds.parts gives it
//   "loaded": what a save of the player's world has, as VectorsSaves.written gives it
//   "used": how many ids the client knows for used, of the first 20000
package rodustry;

import arc.*;
import arc.files.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.io.*;
import mindustry.maps.*;
import mindustry.maps.Map;
import org.junit.jupiter.api.*;

import java.nio.file.*;
import java.util.*;

import static rodustry.VectorsSaves.*;

public class VectorsSavesMaps{

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        inGame(() -> {
            Core.settings.setJson(JsonIO.json);
            Vars.assetCacheDirectory = new Fi(java.nio.file.Files.createTempDirectory("rodustry-maps").toFile());
            Vars.assetCache = new mindustry.mod.DataAssetCache();
            save(dir, "played", played());
        });
    }

    static String played() throws Exception{
        List<String> rows = new ArrayList<>();
        java.lang.reflect.Field posted = arc.backend.headless.HeadlessApplication.class.getDeclaredField("runnables");
        posted.setAccessible(true);
        for(String path : filePaths()){
            int place = rows.size();
            StringJoiner row = new StringJoiner(", ", "{", "}");
            row.add("\"path\": " + quote(path));
            Map map = MapIO.createMap(new Fi("../../" + path), false);
            Gamemode mode = Gamemode.all[place % 4];
            String thrown = null;
            Vars.logic.reset();
            begin(place);
            try{
                Vars.world.loadMap(map, map.applyRules(mode));
                Vars.state.rules = map.applyRules(mode);
                Events.fire(new RulesLoadEvent(Vars.state.rules));
                Vars.logic.play();
            }catch(MapException e){
                thrown = causes(e);
            }
            if(thrown != null){
                row.add("\"thrown\": " + quote(thrown));
            }else{
                mindustry.logic.GlobalVars.rand.setState(place * 1234567890123L, ~place);
                Player player = Player.create();
                player.name = "Player " + place;
                player.team(Vars.state.rules.defaultTeam);
                player.add();
                byte[] world = VectorsSavesWorlds.sent(player);
                row.add("\"sent\": " + VectorsSavesWorlds.parts(world));
                Vars.logic.reset();
                VectorsSavesWorlds.load(place, world);
                row.add("\"loaded\": " + written());
                int used = 0;
                for(int i = 0; i < 20000; i++) if(Vars.netClient.isEntityUsed(i)) used++;
                row.add("\"used\": " + used);
            }
            rows.add(row.toString());
            Vars.netClient = null;
            Vars.player = null;
            // What the game posted for its next frame, which never comes here, holds on to each world.
            ((TaskQueue)posted.get(Core.app)).clear();
        }
        Vars.logic.reset();
        return rows(rows);
    }
}

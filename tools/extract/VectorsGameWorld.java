// Rodustry: original file (GPL-3.0).
// Test vectors for the game lane (docs/LANES.md) that need a running headless game: what upstream's FogControl shows on
// small worlds, written to RODUSTRY_OUT/vectors/game-fog.json. tests/core/game/FogControl.spec.luau checks the port
// against it. Run it with VectorsPathfinding.java, whose worlds it uses:
// RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsGameWorld.java tools/extract/VectorsPathfinding.java
//
// FogControl's threads never start here: their work is done on this thread as update() wakes them, since a thread's
// timing would make the output differ from run to run. Its clock is replaced by saying which teams' updates are due.
package rodustry;

import arc.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import mindustry.content.*;
import mindustry.game.EventType.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.type.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

import static mindustry.Vars.*;
import static rodustry.VectorsPathfinding.*;

public class VectorsGameWorld{

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        launch();
        java.nio.file.Files.write(dir.resolve("game-fog.json"),
            ("{\n\"events\": " + events() + ",\n\"circles\": " + circles() + ",\n\"worlds\": " + worlds() + "\n}\n").getBytes(StandardCharsets.UTF_8));
    }

    /** The bits up to length as the lengths of their runs, the first of them of unset ones. */
    static String runs(Bits bits, int length){
        StringJoiner out = new StringJoiner(",", "[", "]");
        boolean on = false;
        int run = 0;
        for(int i = 0; i < length; i++){
            if(bits.get(i) != on){
                out.add("" + run);
                on = !on;
                run = 0;
            }
            run ++;
        }
        return out.add("" + run).toString();
    }

    /** FogEvent's packing, of numbers that fit their fields and of some that don't. */
    static String events(){
        Rand rand = new Rand(5);
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(int i = 0; i < 60; i++){
            int max = i < 30 ? 300 : 70000, min = i < 30 ? 0 : -40000;
            int x = rand.random(min, max), y = rand.random(min, max), radius = rand.random(min, max), team = rand.random(min, i < 30 ? 255 : 600);
            long e = FogEvent.get(x, y, radius, team);
            out.add("[" + x + "," + y + "," + radius + "," + team + "," + (e >>> 32) + "," + (e & 0xffffffffL) + ","
                + FogEvent.x(e) + "," + FogEvent.y(e) + "," + FogEvent.radius(e) + "," + FogEvent.team(e) + "]");
        }
        return out.toString();
    }

    /** Circles inside a world, over its edges and outside it. */
    static String circles() throws Exception{
        Rand rand = new Rand(6);
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Method circle = FogControl.class.getDeclaredMethod("circle", Bits.class, int.class, int.class, int.class);
        circle.setAccessible(true);
        for(int i = 0; i < 70; i++){
            int w = rand.random(1, 70), h = rand.random(1, 70);
            int x = rand.random(-12, w + 12), y = rand.random(-12, h + 12), radius = i < 8 ? i : rand.random(0, 40);
            field(FogControl.class, "ww").setInt(null, w);
            field(FogControl.class, "wh").setInt(null, h);
            Bits bits = new Bits(w * h);
            circle.invoke(null, bits, x, y, radius);
            out.add("[" + w + "," + h + "," + x + "," + y + "," + radius + "," + runs(bits, w * h) + "]");
        }
        return out.toString();
    }

    static Object[] fogs() throws Exception{
        return (Object[])get(fogControl, "fog");
    }

    /** What each team sees, and what the game is told of random places. */
    static String snapshot(Rand rand) throws Exception{
        StringJoiner teams = new StringJoiner(",", "[", "]");
        Object[] fog = fogs();
        int length = world.width() * world.height();
        if(fog != null) for(int i = 0; i < 256; i++){
            if(fog[i] == null) continue;
            teams.add("{\"team\":" + i + ",\"static\":" + runs((Bits)get(fog[i], "staticData"), length) + ",\"read\":" + runs((Bits)get(fog[i], "read"), length)
                + ",\"write\":" + runs((Bits)get(fog[i], "write"), length) + ",\"due\":" + get(fog[i], "dynamicUpdated") + "}");
        }
        StringJoiner asks = new StringJoiner(",", "[", "]");
        for(int i = 0; i < 38; i++){
            Team team = i == 0 ? null : i < 30 ? Team.get(rand.random(0, 3)) : Team.sharded;
            int x = rand.random(-4, world.width() + 4), y = rand.random(-4, world.height() + 4);
            // Each side of each edge.
            if(i >= 30) x = new int[]{-1, 0, world.width() - 1, world.width()}[i % 4];
            if(i >= 34) y = new int[]{-1, 0, world.height() - 1, world.height()}[i % 4];
            float wx = x * 8f + rand.random(-5f, 5f), wy = y * 8f + rand.random(-5f, 5f);
            asks.add("[" + (team == null ? -1 : team.id) + "," + x + "," + y + "," + bits(wx) + "," + bits(wy) + "," + fogControl.isDiscovered(team, x, y) + ","
                + fogControl.isVisibleTile(team, x, y) + "," + fogControl.isVisible(team, wx, wy) + "]");
        }
        return "{\"teams\":" + teams + ",\"asks\":" + asks + ",\"events\":" + ((LongSeq)get(fogControl, "staticEvents")).size + "}";
    }

    /** update(), then what the threads it wakes do. */
    static void update() throws Exception{
        field(FogControl.class, "staticFogThread").set(fogControl, new Thread());
        field(FogControl.class, "dynamicFogThread").set(fogControl, new Thread());
        fogControl.update();
        if(((LongSeq)get(fogControl, "dynamicEvents")).size > 0) call(fogControl, "updateDynamic", new Class<?>[]{Bits.class}, new Bits(256));
        if(state.rules.staticFog && ((LongSeq)get(fogControl, "staticEvents")).size > 0) call(fogControl, "updateStatic", new Class<?>[0]);
    }

    static String worlds() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        boolean[] rules = new boolean[3]; // fog, staticFog, pvp
        Events.on(WorldLoadBeginEvent.class, e -> {
            state.rules.fog = rules[0];
            state.rules.staticFog = rules[1];
            state.rules.pvp = rules[2];
        });
        for(int c = 0; c < 7; c++){
            Rand rand = new Rand(40 + c);
            rules[0] = c != 3;
            rules[1] = c != 2;
            rules[2] = c != 0;
            W w = new W("fog " + c, 61, 47, "stone", "sand-floor").noise(c, 4, 5).spawn(30, 40)
                .build("core-shard", 9, 8, 1).build("core-foundation", 48, 36, 2).build("duo", 20, 12, 1).build("lancer", 40, 30, 2).build("scrap-wall", 25, 25, 1);
            // Buildings of the first team and the last, and turrets that see past every edge.
            if(c >= 4) w.build("duo", 1, 23, 0).build("duo", 30, 45, 255).build("duo", 59, 20, 1).build("duo", 30, 1, 1).build("duo", 1, 45, 1);
            w.load();
            StringJoiner steps = new StringJoiner(",\n", "[\n", "\n]");
            steps.add("{\"op\":[\"loaded\"],\"after\":" + snapshot(rand) + "}");
            // A chunk is read back into the world it came from, at the end.
            Seq<Unit> units = new Seq<>();
            for(int i = 0; i < 26; i++){
                String op;
                // Fog that comes after the world does.
                if(c == 3 && i == 12) state.rules.fog = true;
                if(c == 5 && i == 0) state.rules.staticFog = false;
                if(c == 5 && i == 9) state.rules.staticFog = true;
                int kind = i < 2 ? 0 : rand.random(0, 9);
                int x = rand.random(2, w.w - 3), y = rand.random(2, w.h - 3);
                if(kind <= 1){
                    UnitType type = new UnitType[]{UnitTypes.dagger, UnitTypes.flare, UnitTypes.mono, UnitTypes.fortress}[rand.random(3)];
                    Unit unit = type.create(Team.get(rand.random(1, 2)));
                    unit.set(x * 8f, y * 8f);
                    unit.add();
                    units.add(unit);
                    op = "[\"unit\"," + quote(type.name) + "," + unit.team.id + "," + x + "," + y + "," + bits(type.fogRadius) + "]";
                }else if(kind <= 4 && units.any()){
                    int at = rand.random(units.size - 1);
                    units.get(at).set(x * 8f, y * 8f);
                    op = "[\"move\"," + at + "," + x + "," + y + "]";
                }else if(kind == 5 && units.size > 1 && fogs() != null){
                    int at = rand.random(units.size - 1);
                    Unit unit = units.remove(at);
                    Events.fire(new UnitDestroyEvent(unit));
                    unit.remove();
                    op = "[\"kill\"," + at + "]";
                }else if(kind == 6 && fogs() != null && world.build(20, 12) != null && world.build(20, 12).block == Blocks.duo){
                    fogControl.forceUpdate(world.build(20, 12).team, world.build(20, 12));
                    op = "[\"force\",20,12]";
                }else if(kind == 7){
                    op = "[\"nothing\"]";
                }else{
                    // The cores stay.
                    while(Math.abs(x - 9) < 5 && Math.abs(y - 8) < 5 || Math.abs(x - 48) < 6 && Math.abs(y - 36) < 6){
                        x = rand.random(2, w.w - 3);
                        y = rand.random(2, w.h - 3);
                    }
                    Object[] put = {"block", new String[]{"duo", "hail", "air", "ripple", "copper-wall"}[rand.random(4)], x, y, rand.random(1, 2)};
                    if(i % 5 == 0) put = new Object[]{"block", "air", 20, 12, 0};
                    if(i % 5 == 1) put = new Object[]{"block", "duo", 20, 12, 1};
                    apply(put);
                    op = opJson(put);
                }
                runPosted();
                state.teams.updateTeamStats();
                boolean due = i == 0 || rand.chance(0.7);
                Object[] fog = fogs();
                if(fog != null) for(Object data : fog){
                    if(data != null) field(data.getClass(), "lastDynamicMs").setLong(data, due ? 0L : Long.MAX_VALUE);
                }
                update();
                StringJoiner present = new StringJoiner(",", "[", "]"), of = new StringJoiner(",", "[", "]");
                for(Teams.TeamData data : state.teams.present){
                    StringJoiner list = new StringJoiner(",", "[", "]");
                    for(Unit unit : data.units) list.add("" + units.indexOf(unit, true));
                    present.add("[" + data.team.id + "," + list + "]");
                }
                steps.add("{\"op\":" + op + ",\"rules\":[" + state.rules.fog + "," + state.rules.staticFog + "],\"due\":" + due + ",\"present\":" + present + ",\"after\":" + snapshot(rand) + "}");
            }
            // The save chunk, and what it reads as.
            ByteArrayOutputStream bytes = new ByteArrayOutputStream();
            fogControl.write(new DataOutputStream(bytes));
            boolean should = fogControl.shouldWrite();
            fogControl.resetFog();
            boolean without = fogControl.shouldWrite();
            fogControl.read(new DataInputStream(new ByteArrayInputStream(bytes.toByteArray())));
            out.add("{" + w.json() + ",\"rules\":[" + rules[0] + "," + rules[1] + "," + rules[2] + "],\"steps\":" + steps + ",\"should\":[" + should + "," + without
                + "],\"bytes\":" + quote(Base64.getEncoder().encodeToString(bytes.toByteArray())) + ",\"back\":" + snapshot(rand) + "}");
        }
        return out.toString();
    }
}

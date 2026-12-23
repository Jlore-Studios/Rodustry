// Rodustry: original file (GPL-3.0).
// Test vectors for the game lane (docs/LANES.md) that need a running headless game: what upstream's FogControl shows on
// small worlds, and what its Universe does to the campaign's sectors, written to RODUSTRY_OUT/vectors/game-fog.json and
// game-universe.json. tests/core/game/FogControl.spec.luau and Universe.spec.luau check the port against them. Run it with VectorsPathfinding.java, whose worlds it uses:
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
        // As Vars.loadSettings does: this JSON knows a sector by its name.
        Core.settings.setJson(mindustry.io.JsonIO.json);
        java.nio.file.Files.write(dir.resolve("game-universe.json"),
            ("{\n\"clock\": " + clock() + ",\n\"light\": " + light() + ",\n\"turns\": " + turns() + "\n}\n").getBytes(StandardCharsets.UTF_8));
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

    // Universe.

    /** Its seconds and turns over frames of many lengths, with nothing captured. */
    static String clock() throws Exception{
        StringJoiner out = new StringJoiner(",", "[", "]");
        Core.settings.put("utimei", 1234567);
        Core.settings.put("turn", 41);
        Universe u = new Universe();
        Rand rand = new Rand(3);
        float delta = Time.delta;
        for(int i = 0; i < 400; i++){
            Time.delta = i % 40 == 39 ? rand.random(3000f, 9000f) : i % 3 == 0 ? 1f : rand.random(0.2f, 70f);
            if(i == 200) u.setSeconds(98765.43f);
            if(i == 300) u.setSeconds(16777216f * 3f);
            u.update();
            float mod = rand.random(1f, 400f), scale = rand.random(0.5f, 9f);
            out.add("[" + bits(Time.delta) + "," + u.seconds() + "," + bits(u.secondsf()) + "," + u.turn() + "," + bits(mod) + "," + bits(scale) + "," + bits(u.secondsMod(mod, scale)) + ","
                + Core.settings.getInt("utimei") + "," + Core.settings.getInt("turn") + "]");
        }
        Time.delta = delta;
        return out.toString();
    }

    /** The rules' light on sectors of each planet, by the light that falls on them. */
    static String light() throws Exception{
        StringJoiner out = new StringJoiner(",", "[", "]");
        Rand rand = new Rand(9);
        logic.reset();
        for(int i = 0; i < 90; i++){
            Planet planet = i % 3 == 0 ? Planets.erekir : Planets.serpulo;
            Sector sector = planet.sectors.get(i % 9 == 1 ? 15 : rand.random(planet.sectors.size - 1));
            universe.setSeconds(rand.random(0f, 100000f));
            universe.updateGlobal();
            state.rules = new Rules();
            state.rules.sector = sector;
            float light = sector.getLight(), clock = universe.secondsf();
            Time.delta = 0f;
            universe.update();
            out.add("[" + quote(planet.name) + "," + sector.id + "," + bits(clock) + "," + bits(light) + "," + bits(state.rules.ambientLight.a) + "," + state.rules.lighting + "]");
        }
        // Where every planet is.
        StringJoiner planets = new StringJoiner(",", "[", "]");
        for(Planet planet : content.planets()){
            planets.add("[" + quote(planet.name) + "," + bits(planet.getOrbitAngle()) + "," + bits(planet.getRotation()) + "," + bits(planet.position.x) + "," + bits(planet.position.y) + "," + bits(planet.position.z) + "]");
        }
        Time.delta = 1f;
        logic.reset();
        return "{\"sectors\":" + out + ",\"planets\":" + planets + "}";
    }

    static String stats(ObjectMap<Item, SectorInfo.ExportStat> map){
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(Item item : content.items()) if(map.containsKey(item)) out.add("[" + item.id + "," + bits(map.get(item).mean) + "]");
        return out.toString();
    }

    static String items(ItemSeq seq){
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(Item item : content.items()) if(seq.get(item) != 0) out.add("[" + item.id + "," + seq.get(item) + "]");
        return out.toString();
    }

    static String info(Sector sector){
        SectorInfo info = sector.info;
        StringJoiner rates = new StringJoiner(",", "[", "]");
        if(info.importRateCache != null) for(float f : info.importRateCache) rates.add("" + bits(f));
        return "{\"id\":" + sector.id + ",\"base\":" + sector.generateEnemyBase + ",\"save\":" + (sector.save != null) + ",\"hasCore\":" + info.hasCore + ",\"waves\":" + info.waves + ",\"attack\":" + info.attack
            + ",\"hasSpawns\":" + info.hasSpawns + ",\"capacity\":" + info.storageCapacity + ",\"minutes\":" + bits(info.minutesCaptured) + ",\"wave\":" + info.wave + ",\"winWave\":" + info.winWave
            + ",\"destination\":" + (info.destination == null ? -1 : info.destination.id) + ",\"items\":" + items(info.items) + ",\"imported\":" + items(info.lastImported)
            + ",\"production\":" + stats(info.production) + ",\"export\":" + stats(info.export) + ",\"rates\":" + (info.importRateCache == null ? "null" : rates.toString()) + "}";
    }

    static void fill(Rand rand, ObjectMap<Item, SectorInfo.ExportStat> map, float min, float max){
        for(int i = 0; i < 5; i++){
            var stat = new SectorInfo.ExportStat();
            stat.mean = rand.random(min, max);
            map.put(content.items().get(rand.random(0, 9)), stat);
        }
    }

    /** Turns over a group of sectors beside each other, some captured, with every rule that turns read. */
    static String turns() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        Seq<Sector> invaded = new Seq<>();
        int[] ended = {0};
        Events.on(SectorInvasionEvent.class, e -> invaded.add(e.sector));
        Events.on(TurnEvent.class, e -> ended[0] ++);
        // A save, which only has to be there: a real one needs the client's assets.
        Field unsafe = field(Class.forName("sun.misc.Unsafe"), "theUnsafe");
        Saves.SaveSlot save = (Saves.SaveSlot)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(Saves.SaveSlot.class);
        for(int c = 0; c < 24; c++){
            Rand rand = new Rand(200 + c);
            logic.reset();
            Planet planet = c % 8 == 7 ? Planets.erekir : Planets.serpulo;
            Seq<Sector> group = Seq.with(planet.sectors.get(rand.random(planet.sectors.size - 1)));
            for(int i = 0; group.size < 14; i++) for(Sector near : group.get(i).near()) if(group.size < 14) group.addUnique(near);
            CampaignRules rules = planet.campaignRules;
            boolean pads = rules.legacyLaunchPads, invasion = rules.sectorInvasion;
            rules.legacyLaunchPads = c % 3 != 0;
            rules.sectorInvasion = c % 4 != 0;
            StringJoiner before = new StringJoiner(",", "[", "]");
            boolean[] bases = new boolean[group.size];
            for(int i = 0; i < group.size; i++){
                Sector sector = group.get(i);
                bases[i] = sector.generateEnemyBase;
                sector.generateEnemyBase = rand.chance(0.4);
                sector.info = new SectorInfo();
                SectorInfo info = sector.info;
                if(rand.chance(0.65)) sector.save = save;
                info.hasCore = rand.chance(0.9);
                info.waves = rand.chance(0.2);
                info.attack = rand.chance(0.1);
                info.hasSpawns = rand.chance(0.85);
                info.storageCapacity = rand.random(100, 4000);
                info.minutesCaptured = rand.random(0f, 60f);
                info.wave = rand.random(1, 60);
                info.winWave = rand.random(-1, 40);
                if(rand.chance(0.7)) info.destination = group.get(rand.random(group.size - 1));
                for(int k = 0; k < 4; k++) info.items.set(content.items().get(rand.random(0, 9)), rand.random(0, info.storageCapacity));
                fill(rand, info.production, -4f, 9f);
                fill(rand, info.export, 0f, 3f);
                if(rand.chance(0.5)) info.importRateCache = new float[content.items().size];
                before.add(info(sector));
            }
            int played = c % 4 == 1 ? -1 : 0;
            state.rules = new Rules();
            if(played >= 0){
                state.rules.sector = group.get(played);
                state.rules.waves = c % 4 == 2;
                state.rules.winWave = 3;
                state.set(mindustry.core.GameState.State.playing);
                state.wave = 17;
            }
            StringJoiner turns = new StringJoiner(",\n", "[\n", "\n]");
            for(int t = 0; t < 12; t++){
                Mathf.rand.setSeed(c * 100 + t);
                invaded.clear();
                ended[0] = 0;
                universe.runTurn();
                StringJoiner after = new StringJoiner(",", "[", "]"), who = new StringJoiner(",", "[", "]");
                if(t % 4 == 3) for(Sector sector : group) after.add(info(sector));
                for(Sector sector : invaded) who.add("" + sector.id);
                turns.add("{\"after\":" + after + ",\"invaded\":" + who + ",\"ended\":" + ended[0] + ",\"next\":" + bits(Mathf.rand.nextFloat())
                    + ",\"rules\":[" + state.rules.winWave + "," + state.rules.waves + "," + state.rules.attackMode + "]}");
            }
            out.add("{\"planet\":" + quote(planet.name) + ",\"pads\":" + rules.legacyLaunchPads + ",\"invasion\":" + rules.sectorInvasion + ",\"played\":" + played + ",\"waves\":" + (c % 4 == 2)
                + ",\"before\":" + before + ",\"turns\":" + turns + "}");
            state.set(mindustry.core.GameState.State.menu);
            state.rules = new Rules();
            for(int i = 0; i < group.size; i++){
                group.get(i).save = null;
                group.get(i).info = new SectorInfo();
                group.get(i).generateEnemyBase = bases[i];
            }
            rules.legacyLaunchPads = pads;
            rules.sectorInvasion = invasion;
        }
        logic.reset();
        return out.toString();
    }
}

// Rodustry: original file (GPL-3.0).
// Test vectors for the game lane (docs/LANES.md) that need a running headless game: what upstream's FogControl shows on
// small worlds, and what its Universe does to the campaign's sectors, written to RODUSTRY_OUT/vectors/game-fog.json and
// game-universe.json, and what Teams and SectorInfo make of worlds with buildings and units, into game-teams.json.
// tests/core/game/{FogControl,Universe,TeamWorlds}.spec.luau check the port against them. Run it with
// VectorsPathfinding.java, whose worlds it uses:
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
import mindustry.world.*;
import mindustry.world.blocks.storage.CoreBlock.*;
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
        java.nio.file.Files.write(dir.resolve("game-teams.json"), ("[\n" + teams() + "\n]\n").getBytes(StandardCharsets.UTF_8));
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

    // Teams and SectorInfo.

    static final String[] builds = {"sorter", "graphite-press", "router", "container", "illuminator", "battery", "conveyor", "world-processor", "launch-pad", "junction", "core-shard", "core-foundation"};
    static final Team[] sides = {Team.sharded, Team.crux, Team.malis, Team.derelict};

    static boolean fits(Block block, int x, int y, int width, int height){
        int offset = (block.size - 1) / 2;
        for(int dx = 0; dx < block.size; dx++){
            for(int dy = 0; dy < block.size; dy++){
                int wx = x + dx - offset, wy = y + dy - offset;
                if(wx < 0 || wy < 0 || wx >= width || wy >= height || world.build(wx, wy) != null) return false;
            }
        }
        return true;
    }

    /** Every building: where it is, its team and its health. */
    static String standing(){
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(Tile tile : world.tiles) if(tile.build != null && tile.build.tile == tile) out.add("[" + tile.pos() + "," + tile.build.team.id + "," + bits(tile.build.health) + "]");
        return out.toString();
    }

    static String floors(){
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(Tile tile : world.tiles) out.add("" + tile.floor().id);
        return out.toString();
    }

    static String stats() throws Exception{
        StringJoiner present = new StringJoiner(",", "[", "]"), bosses = new StringJoiner(",", "[", "]"), teams = new StringJoiner(",", "[", "]");
        for(Teams.TeamData data : state.teams.present) present.add("" + data.team.id);
        for(Unit unit : state.teams.bosses) bosses.add("" + units.indexOf(unit));
        for(Team team : sides){
            Teams.TeamData data = team.data();
            StringJoiner in = new StringJoiner(",", "[", "]"), counts = new StringJoiner(",", "[", "]"), types = new StringJoiner(",", "[", "]"), near = new StringJoiner(",", "[", "]");
            for(Unit unit : data.units) in.add("" + units.indexOf(unit));
            if(data.typeCounts != null) for(int i = 0; i < data.typeCounts.length; i++) if(data.typeCounts[i] != 0) counts.add("[" + i + "," + data.typeCounts[i] + "]");
            if(data.unitsByType != null) for(int i = 0; i < data.unitsByType.length; i++){
                if(data.unitsByType[i] == null) continue;
                StringJoiner of = new StringJoiner(",", "[", "]");
                for(Unit unit : data.unitsByType[i]) of.add("" + units.indexOf(unit));
                types.add("[" + i + "," + of + "]");
            }
            Seq<Unit> found = new Seq<>();
            data.tree().intersect(300f, 0f, 100f, 100f, found);
            for(Unit unit : found) near.add("" + units.indexOf(unit));
            teams.add("{\"team\":" + team.id + ",\"units\":" + in + ",\"count\":" + data.unitCount + ",\"counts\":" + counts + ",\"types\":" + types + ",\"near\":" + near
                + ",\"lastCore\":" + (data.lastCore == null ? -1 : data.lastCore.pos()) + ",\"buildings\":" + data.buildings.size + "}");
        }
        return "{\"present\":" + present + ",\"bosses\":" + bosses + ",\"teams\":" + teams + "}";
    }

    static String plans(){
        StringJoiner out = new StringJoiner(",", "[", "]");
        for(Team team : sides) for(Teams.BlockPlan plan : team.data().plans) out.add("[" + team.id + "," + plan.x + "," + plan.y + "," + plan.rotation + "," + plan.block.id + "]");
        return out.toString();
    }

    static final Seq<Unit> units = new Seq<>();

    static String teams() throws Exception{
        StringJoiner out = new StringJoiner(",\n");
        int width = 60, height = 26;
        Field unsafe = field(Class.forName("sun.misc.Unsafe"), "theUnsafe");
        Saves.SaveSlot save = (Saves.SaveSlot)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(Saves.SaveSlot.class);
        for(int c = 0; c < 12; c++){
            Rand rand = new Rand(700 + c);
            logic.reset();
            Groups.clear();
            units.clear();
            Time.clear();
            Time.delta = 1f;
            // Its clock says when a sector's stats are next due.
            Time.setInternalTime(c * 100.0);
            // Serpulo has floors that change when a sector is captured.
            Planet planet = c % 4 == 2 ? Planets.erekir : Planets.serpulo;
            Sector sector = planet.sectors.get(new int[]{40, 15, 40, 0}[c % 4]);
            state.rules = new Rules();
            state.rules.sector = sector;
            state.rules.waves = c % 3 == 0;
            state.rules.attackMode = c % 5 == 1;
            // So that nothing falls or is planned but what Teams picks: with ghost blocks, Logic plans what is destroyed.
            state.rules.damageExplosions = false;
            state.rules.ghostBlocks = false;
            state.rules.waveSpacing = 1000f + c;
            state.rules.winWave = c * 4;
            state.wave = 5 + c;
            Seq<Block> kinds = Seq.with(Blocks.stone, Blocks.sand);
            // By id: the map's own order is that of its blocks' identity hashes, another one in every process.
            if(c != 4) kinds.addAll(Planets.serpulo.sectorCaptureReplacements.keys().toSeq().sort(b -> b.id));
            world.loadGenerator(width, height, tiles -> {
                tiles.fill();
                for(Tile tile : tiles) tile.setFloor(kinds.random(rand).asFloor());
            });
            // The generator's end removes nothing it finds, so what is there is what was drawn.
            String floors = floors();
            StringJoiner placed = new StringJoiner(",", "[", "]");
            int cores = c % 5 == 0 ? 3 : c % 5 % 3;
            for(int i = 0; i < 90; i++){
                int kind = i < cores ? 10 + i % 2 : rand.random(0, builds.length - 3);
                Block block = content.block(builds[kind]);
                int x = rand.random(0, 34), y = rand.random(0, height - 1), rotation = rand.random(0, 3);
                Team team = i < cores ? sides[(i + c) % 3] : rand.chance(0.6) ? Team.sharded : sides[rand.random(0, c % 4 == 3 ? 1 : 3)];
                if(!fits(block, x, y, 36, height)) continue;
                world.tile(x, y).setBlock(block, team, rotation);
                placed.add("[" + block.id + "," + x + "," + y + "," + team.id + "," + rotation + "]");
            }
            StringJoiner made = new StringJoiner(",", "[", "]");
            UnitType[] types = {UnitTypes.dagger, UnitTypes.flare, UnitTypes.mega, UnitTypes.nova, UnitTypes.quad};
            for(int i = 0; i < 14; i++){
                UnitType type = types[rand.random(types.length - 1)];
                Team team = sides[rand.random(0, c % 4 == 3 ? 1 : 2)];
                Unit unit = type.create(team);
                unit.set((40 + i % 4 * 5) * tilesize, (2 + i / 4 * 6) * tilesize);
                boolean boss = rand.chance(0.3);
                if(boss) unit.apply(StatusEffects.boss, 99999f);
                StringJoiner cargo = new StringJoiner(",", "[", "]");
                if(unit instanceof Payloadc payloads){
                    for(int k = rand.random(0, 2); k > 0; k--){
                        UnitType in = types[rand.random(types.length - 1)];
                        Unit carried = in.create(team);
                        payloads.addPayload(new mindustry.world.blocks.payloads.UnitPayload(carried));
                        int inner = -1;
                        if(carried instanceof Payloadc deep && rand.chance(0.6)){
                            deep.addPayload(new mindustry.world.blocks.payloads.UnitPayload(UnitTypes.dagger.create(team)));
                            inner = UnitTypes.dagger.id;
                        }
                        cargo.add("[" + in.id + "," + inner + "]");
                    }
                    if(rand.chance(0.5)){
                        payloads.addPayload(new mindustry.world.blocks.payloads.BuildPayload(Blocks.router, team));
                        cargo.add("[-1,-1]");
                    }
                }
                unit.add();
                units.add(unit);
                made.add("[" + type.id + "," + team.id + "," + bits(unit.x) + "," + bits(unit.y) + "," + bits(unit.hitSize) + "," + boss + "," + cargo + "]");
            }
            state.teams.updateTeamStats();
            String stats = stats();

            // The sector's info, over frames of trade with a sector that exports to it.
            SectorInfo info = sector.info = new SectorInfo();
            Sector from = sector.near().first();
            from.save = save;
            from.info = new SectorInfo();
            from.info.destination = sector;
            fill(rand, from.info.export, 0f, 3f);
            info.winWave = c - 3;
            StringJoiner trade = new StringJoiner(",", "[", "]"), means = new StringJoiner(",\n", "[", "]");
            fill(rand, info.export, 0f, 3f);
            String began = stats(info.export);
            for(int f = 0; f < 400; f++){
                Time.update();
                if(rand.chance(0.4)){
                    int what = rand.random(0, 3), item = rand.random(0, 9), amount = rand.random(what == 2 ? -300 : 1, 600);
                    if(what == 0) info.handleItemExport(content.item(item), amount);
                    if(what == 1) info.handleItemImport(content.item(item), amount);
                    if(what == 2) info.handleCoreItem(content.item(item), amount);
                    if(what == 3) info.handleProduction(content.item(item), amount);
                    trade.add("[" + f + "," + what + "," + item + "," + amount + "]");
                }
                info.update();
                if(f % 57 == 56) means.add("{\"production\":" + stats(info.production) + ",\"raw\":" + stats(info.rawProduction) + ",\"export\":" + stats(info.export) + ",\"imports\":" + stats(info.imports) + "}");
            }
            String partner = stats(from.info.export);
            from.save = null;
            from.info = new SectorInfo();

            // Written to the rules, then read back from the world.
            info.wave = 30 + c;
            info.waves = c % 2 == 1;
            info.attack = c % 4 == 2;
            info.waveSpacing = 555f + c;
            StringJoiner held = new StringJoiner(",", "[", "]");
            for(int k = 0; k < 5; k++) info.items.set(content.item(rand.random(0, 9)), rand.random(1, 9000));
            held.add(items(info.items));
            info.write();
            CoreBuild core = state.rules.defaultTeam.core();
            StringJoiner inside = new StringJoiner(",", "[", "]");
            if(core != null) for(Item item : content.items()) if(core.items.get(item) != 0) inside.add("[" + item.id + "," + core.items.get(item) + "]");
            String wrote = "{\"wave\":" + state.wave + ",\"waves\":" + state.rules.waves + ",\"spacing\":" + bits(state.rules.waveSpacing) + ",\"winWave\":" + state.rules.winWave + ",\"attack\":" + state.rules.attackMode + ",\"core\":" + inside + "}";
            for(Building build : Team.sharded.data().buildings) build.efficiency = c % 3 == 1 ? 0f : rand.random(1f);
            StringJoiner powers = new StringJoiner(",", "[", "]");
            for(Building build : Team.sharded.data().buildings) powers.add("[" + build.pos() + "," + bits(build.efficiency) + "]");
            if(c % 4 == 3) info.spawnPosition = 77;
            info.prepare(sector);
            String read = "{\"info\":" + info(sector) + ",\"spacing\":" + bits(info.waveSpacing) + ",\"core\":" + info.bestCoreType.id + ",\"preset\":" + (info.lastPresetName == null ? "null" : quote(info.lastPresetName))
                + ",\"size\":[" + info.lastWidth + "," + info.lastHeight + "],\"light\":" + bits(info.lightCoverage) + ",\"spawn\":" + info.spawnPosition + "}";
            sector.info = new SectorInfo();

            // What falls when a team does.
            Time.clear();
            Mathf.rand.setSeed(c);
            // Java's unit cap has killed some already.
            Seq<Unit> lost = units.select(u -> u.dead);
            StringJoiner dead = new StringJoiner(",", "[", "]");
            for(Unit unit : lost) dead.add("" + units.indexOf(unit));
            float x = rand.random(0f, 270f), y = rand.random(0f, 200f), range = rand.random(40f, 160f);
            boolean all = c % 3 == 2;
            Teams.TeamData data = (c % 4 == 1 ? Team.crux : Team.sharded).data();
            if(all) data.destroyToDerelict(); else data.timeDestroy(x, y, range);
            float next = Mathf.rand.nextFloat();
            String after = "{\"standing\":" + standing() + ",\"floors\":" + floors() + ",\"plans\":" + plans() + ",\"next\":" + bits(next) + "}";
            StringJoiner fell = new StringJoiner(",", "[", "]");
            Seq<Building> alive = new Seq<>();
            Seq<Unit> living = units.select(u -> !lost.contains(u));
            for(Tile tile : world.tiles) if(tile.build != null && tile.build.tile == tile) alive.add(tile.build);
            for(int f = 0; f < 370; f++){
                Time.update();
                for(Building build : alive.copy()) if(build.dead){ alive.remove(build); fell.add("[" + f + ",0," + build.pos() + "]"); }
                for(Unit unit : living.copy()) if(unit.dead){ living.remove(unit); fell.add("[" + f + ",1," + units.indexOf(unit) + "]"); }
            }
            out.add("{\"planet\":" + quote(planet.name) + ",\"sector\":" + sector.id + ",\"from\":" + from.id + ",\"floors\":" + floors + ",\"placed\":" + placed + ",\"units\":" + made + ",\n\"stats\":" + stats
                + ",\n\"partner\":" + partner + ",\"began\":" + began + ",\"trade\":" + trade + ",\n\"means\":" + means + ",\n\"held\":" + held + ",\"wrote\":" + wrote + ",\"powers\":" + powers + ",\"read\":" + read
                + ",\n\"team\":" + data.team.id + ",\"all\":" + all + ",\"at\":[" + bits(x) + "," + bits(y) + "," + bits(range) + "],\"after\":" + after + ",\"dead\":" + dead + ",\"fell\":" + fell + ",\"ends\":" + standing() + "}");
        }
        logic.reset();
        Groups.clear();
        Time.clear();
        return out.toString();
    }
}

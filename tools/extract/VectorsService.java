// Rodustry: original file (GPL-3.0). Runs inside upstream's tests module (tools/upstream-test.sh), never in the port.
//
// Writes data/upstream/vectors/service.json, for tests/core/service/GameService.spec.luau: random games on Java's own
// GameService, Achievement and SStat, with real blocks, sectors and content.
//   "achievements": [[name, stat or null, goal], ...], "stats": [name, ...],
//   "boulders": the blocks whose break sound is Sounds.rockBreak, "alpha": Iconc.alphaaaa,
//   "transports", "blocks": the blocks each planet's achievements want, [serpulo's, erekir's],
//   "pool": [[block, team, x, y], ...], the buildings every run starts with, named by their index,
//   "runs": [[config, steps], ...]. A step is [operation, its arguments, what the service was told]. What it is told is
//     "+name" for an achievement completed, "-name" for one cleared, "name=n" for a stat; and "saved" when the sets
//     of what has been built are, with their sizes.
//
// A unit is null or [type, team, who (0 nobody, 1 the player, 2 another player), whether a boss, x, y, elevation, the
// building it is a turret's or router's unit of, or -1]; a bullet [whether a mass driver's, team, its owner: a building, a
// unit or null]; a sector [planet, id] or null; a team is its id.
package rodustry;

import arc.*;
import arc.func.*;
import arc.math.*;
import arc.mock.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.SectorInfo.*;
import mindustry.gen.*;
import mindustry.net.Host;
import mindustry.service.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.power.*;
import arc.util.Timer;
import java.nio.file.Files;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;
import java.util.stream.*;

public class VectorsService{
    static final int SIZE = 50;
    static final List<String> happened = new ArrayList<>();
    static Random random;
    static List<Runnable> posted = new ArrayList<>();
    static long frame;
    static GameService service;

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);

        String[] result = {null};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new arc.files.Fi(Files.createTempDirectory("rodustry-service").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    Vars.logic = new Logic();
                    Vars.content.init();
                    result[0] = service();
                }catch(Throwable t){
                    error[0] = t;
                }
            }
        };
        new arc.backend.headless.HeadlessApplication(core, t -> error[0] = t);
        while(result[0] == null && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw error[0];
        Files.write(dir.resolve("service.json"), result[0].getBytes(StandardCharsets.UTF_8));
    }

    // JSON ---------------------------------------------------------------------------------------------------------------

    static String json(Object v){
        if(v == null || v instanceof Boolean || v instanceof Number) return String.valueOf(v);
        if(v instanceof Object[] a) return json(Arrays.asList(a));
        if(v instanceof Collection<?> c) return c.stream().map(VectorsService::json).collect(Collectors.joining(", ", "[", "]"));
        StringBuilder b = new StringBuilder("\"");
        for(char ch : v.toString().toCharArray()){
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static String lines(List<Object> rows){
        return rows.stream().map(VectorsService::json).collect(Collectors.joining(",\n", "[\n", "\n]"));
    }

    static Object[] row(Object... values){
        return values;
    }

    // The service ----------------------------------------------------------------------------------------------------------

    static class Recorder extends GameService{
        final TreeSet<String> achieved = new TreeSet<>();
        final TreeMap<String, Integer> stats = new TreeMap<>();

        public void completeAchievement(String name){
            achieved.add(name);
            happened.add("+" + name);
        }

        public void clearAchievement(String name){
            achieved.remove(name);
            happened.add("-" + name);
        }

        public boolean isAchieved(String name){
            return achieved.contains(name);
        }

        public int getStat(String name, int def){
            return stats.getOrDefault(name, def);
        }

        public void setStat(String name, int amount){
            stats.put(name, amount);
            happened.add(name + "=" + amount);
        }
    }

    static Field field(Class<?> type, String name) throws Exception{
        Field f = type.getDeclaredField(name);
        f.setAccessible(true);
        return f;
    }

    /** Sets an entity's field, declared by its class or a parent of it. */
    static void put(Object entity, String name, Object value){
        for(Class<?> type = entity.getClass(); type != null; type = type.getSuperclass()){
            try{
                field(type, name).set(entity, value);
                return;
            }catch(NoSuchFieldException e){
                // a parent's
            }catch(Exception e){
                throw new RuntimeException(e);
            }
        }
        throw new IllegalArgumentException(name);
    }

    static ObjectSet<?> set(String name) throws Exception{
        return (ObjectSet<?>)field(GameService.class, name).get(service);
    }

    static List<String> blocks(String name) throws Exception{
        List<String> names = new ArrayList<>();
        for(Block b : (Block[])field(GameService.class, name).get(service)) names.add(b.name);
        return names;
    }

    // What the operations take -----------------------------------------------------------------------------------------

    static final Object[][] POOL = {{"scatter", 2, 3, 3}, {"scatter", 1, 7, 3}, {"neoplasia-reactor", 1, 12, 4}, {"impact-reactor", 1, 18, 4}, {"router", 1, 23, 3}, {"duo", 1, 25, 3}, {"duo", 2, 27, 3}, {"phase-wall", 1, 29, 3}, {"battery-large", 1, 32, 3}, {"battery-large", 2, 36, 3}, {"battery", 1, 39, 3}, {"core-shard", 1, 5, 12}, {"core-shard", 2, 12, 12}, {"core-foundation", 1, 20, 12}, {"core-bastion", 1, 27, 12}, {"wave", 1, 33, 12}, {"thorium-wall", 1, 36, 12}, {"core-shard", 5, 42, 12}};
    static final int[] CORES = {11, 12, 13, 14, 17}, TEAMS = {1, 1, 1, 2, 2, 5};
    static final Building[] pool = new Building[POOL.length];
    static final String[] UNITS = {"flare", "elude", "poly", "dagger", "nova", "omura", "reign", "toxopid", "eclipse", "oct", "corvus", "mono", "stell", "alpha", "latum"};

    static <T> T pick(T[] array){
        return array[random.nextInt(array.length)];
    }

    static boolean chance(int n){
        return random.nextInt(n) == 0;
    }

    static Object[] aUnit(boolean building){
        int who = chance(2) ? 1 : random.nextInt(3);
        if(building && chance(2)) return row("block", pick(new Integer[]{1, 2}), who, false, 0, 0, 0, pick(new Integer[]{0, 4, 5, 6, 7, 15}));
        // over water, stone or a building
        int[] at = {16 + random.nextInt(10) * 8, 40 + random.nextInt(2) * 160};
        return row(pick(UNITS), TEAMS[random.nextInt(6)], who, chance(3), at[0], at[1], pick(new Object[]{0, 0.2, 0.25, 0.5, 1}), -1);
    }

    static Unit unit(Object arg){
        if(arg == null) return null;
        Object[] a = (Object[])arg;
        Unit unit = Vars.content.unit((String)a[0]).create(Team.get((Integer)a[1]));
        // the field alone: controller(player) would hand the unit over, and change its team and the player's unit
        if((Integer)a[2] != 0) put(unit, "controller", (Integer)a[2] == 1 ? Vars.player : other);
        if((Boolean)a[3]) unit.apply(StatusEffects.boss);
        unit.set((Integer)a[4], (Integer)a[5]);
        unit.elevation = ((Number)a[6]).floatValue();
        if((Integer)a[7] >= 0) ((BlockUnitc)unit).tile(pool[(Integer)a[7]]);
        return unit;
    }

    static Player other;

    static Object[] aBullet(){
        Object owner = switch(random.nextInt(4)){
            case 0 -> null;
            case 1 -> aUnit(false);
            default -> pick(new Integer[]{5, 5, 6, 7, 7, 15, 16});
        };
        if(chance(6)) owner = row("flare", pick(new Integer[]{1, 1, 2}), 0, false, 0, 0, 0, -1);
        return row(chance(3), pick(new Integer[]{1, 1, 2}), owner);
    }

    static Bullet bullet(Object arg){
        Object[] a = (Object[])arg;
        Bullet bullet = Bullet.create();
        bullet.type = (Boolean)a[0] ? ((mindustry.world.blocks.distribution.MassDriver)Blocks.massDriver).bullet : Bullets.damageLightning;
        bullet.team = Team.get((Integer)a[1]);
        bullet.owner = a[2] instanceof Integer i ? pool[i] : unit(a[2]);
        return bullet;
    }

    static Object[] aSector(){
        if(chance(12)) return row("gier", 0);
        return chance(4) ? row("erekir", chance(2) ? SectorPresets.origin.sector.id : pick(new Integer[]{10, 12, 14, 30})) : row("serpulo", chance(3) ? pick(new Integer[]{SectorPresets.groundZero.sector.id, SectorPresets.planetaryTerminal.sector.id}) : pick(new Integer[]{20, 180, 263, 263, 264}));
    }

    static Sector sector(Object arg){
        if(arg == null) return null;
        Object[] a = (Object[])arg;
        return Vars.content.planet((String)a[0]).sectors.get((Integer)a[1]);
    }

    static Saves.SaveSlot slot;

    static void base(Sector sector, boolean save, boolean core, boolean waves, boolean attack){
        sector.save = save ? slot : null;
        sector.info.hasCore = core;
        sector.info.waves = waves;
        sector.info.attack = attack;
    }

    static final List<String> TRIGGERS = List.of("openConsole", "unitCommandAttack", "unitCommandBoost", "update", "update", "newGame", "openWiki", "importMod", "exclusionDeath", "impactPower", "flameAmmo", "turretCool", "suicideBomb", "blastGenerator", "forceProjectorBreak", "neoplasmReact", "shockwaveTowerUse", "enablePixelation", "thoriumReactorOverheat", "shock", "blastFreeze", "fireCreate");

    static final String[] BUILT = {"router", "router", "ground-factory", "cultivator", "vent-condenser", "water-extractor", "water-extractor", "mend-projector", "overdrive-projector", "meltdown", "spectre", "foreshadow", "core-nucleus", "conveyor", "copper-wall", "boulder", "sand-boulder", "spore-cluster", "red-stone-vent", "white-tree", "stone-wall", "tendrils", "arkyic-boulder", "pur-bush", "crystal-cluster"};

    // The operations -------------------------------------------------------------------------------------------------------

    static final ArrayDeque<Object[]> scene = new ArrayDeque<>();

    /** A campaign on a sector, played with its first settings. */
    static Object[] on(Object sector){
        return row("state", sector, true, false, 12, true, chance(2), false, 0, 0, 1, 2);
    }

    /** Operations that only earn something one after another, each with something wrong now and then. */
    static void aScene(){
        Object[] mine = row("dagger", 1, 0, false, 0, 0, 0, -1);
        Object at = chance(5) ? null : aSector();
        switch(random.nextInt(14)){
            case 0 -> scene.addAll(List.of(on(chance(4) ? at : row("serpulo", SectorPresets.groundZero.sector.id)), row("place", "core-nucleus", 16, 36, 0, 1, mine, false)));
            case 1 -> scene.addAll(List.of(on(at), row("player", 1, null), row("core", pick(new Integer[]{11, 13, 14}), random.nextInt(4)), row("check"), row("trigger", "newGame", 0), row("posts")));
            case 2 -> scene.addAll(List.of(on(at), row("Unit", "UnitDestroyEvent", row("reign", pick(new Integer[]{1, 2}), 0, !chance(3), 0, 0, 0, -1)), row("check")));
            case 3 -> scene.addAll(List.of(on(at), row("BuildingBullet", chance(6) ? 5 : random.nextInt(2), row(false, 1, row(chance(5) ? "poly" : "flare", chance(5) ? 2 : 1, 0, false, 0, 0, 0, -1)))));
            case 4 -> scene.addAll(List.of(on(aSector()), row("place", "router", 16, 36, 0, 1, mine, false), row("place", "mend-projector", 16, 36, 0, 1, mine, false)));
            case 5 -> scene.addAll(List.of(on(at), row("graph", 8, chance(4) ? 1 : 2, chance(4) ? 59 : 60, pick(new Object[]{-170, -166.5, 1700, 1666.5}), 0, 1, false), row("check")));
            case 6 -> scene.addAll(List.of(on(at), row("units", Collections.singletonList(row("elude", chance(4) ? 2 : 1, 0, false, 24, pick(new Integer[]{200, 200, 300}), 0, -1)), "mono", 1, 0), row("trigger", "update", chance(4) ? 10 : 20)));
            case 7 -> scene.addAll(List.of(on(at), row("player", chance(4) ? 2 : 1, null), row("Build", "BlockDestroyEvent", 0), row("check")));
            case 8 -> scene.addAll(List.of(on(row("erekir", 12)), row("place", "vent-condenser", 24, 36, 0, 1, mine, false), row("place", "router", 24, 36, 0, 1, mine, false)));
            case 9 -> scene.addAll(List.of(row("state", chance(2) ? null : row("serpulo", 20), true, chance(5), pick(new Integer[]{4, 5, 6}), true, !chance(3), true, 0, random.nextInt(2), 1, 2), row("Sector", "SectorCaptureEvent", row("serpulo", 20)), row("Plain", "WinEvent", 1), row("check")));
            case 10 -> scene.addAll(List.of(row("state", at, true, false, chance(3) ? 99 : 100, true, false, false, random.nextInt(2), 0, 1, 2), row("Plain", "WaveEvent", 1)));
            case 11 -> scene.addAll(List.of(on(at), row("place", pick(new String[]{"cultivator", "water-extractor"}), pick(new Integer[]{8, 16, 24}), pick(new Integer[]{27, 36}), 0, 1, mine, false)));
            case 12 -> scene.addAll(List.of(row("unlock", pick(new String[]{"thorium", "titanium"})), row("place", pick(new String[]{"boulder", "sand-boulder", "white-tree"}), 16, 36, 0, 1, row("alpha", 1, 1, false, 0, 0, 0, -1), true), row("check")));
            default -> scene.addAll(List.of(on(at), row("Drop", row("mega", chance(4) ? 2 : 1, 0, false, 0, 0, 0, -1), row("dagger", 1, 0, false, pick(new Integer[]{0, 340, 390, 450, 600, 690, 700, 1200}), 100, 0, -1))));
        }
    }

    /** Picks an operation and its arguments. */
    static Object[] next(){
        if(scene.isEmpty() && chance(12)) aScene();
        if(!scene.isEmpty()) return scene.poll();
        switch(random.nextInt(35)){
            case 0, 1 -> {
                return row("state", chance(5) ? null : aSector(), !chance(6), chance(6), pick(new Integer[]{1, 5, 6, 9, 10, 11, 30, 100}), chance(2), chance(2), chance(3), pick(new Integer[]{0, 0, 3}), pick(new Integer[]{0, 0, 2}), chance(8) ? 5 : 1, chance(8) ? 1 : 2);
            }
            case 2 -> {
                return row("player", chance(4) ? 2 : 1, chance(5) ? null : pick(new Object[][]{row("nova", 1, 1, false, 0, 0, pick(new Object[]{0, 0.2, 0.25, 1}), -1), row("alpha", 1, 1, false, 0, 0, 1, -1), row("dagger", 1, 1, false, 0, 0, 0.5, -1)}));
            }
            case 3 -> {
                List<Object> units = new ArrayList<>();
                for(int i = random.nextInt(4); i > 0; i--) units.add(aUnit(false));
                return row("units", units, pick(new String[]{"poly", "elude", "dagger", "reign"}), pick(new Integer[]{1, 1, 2}), pick(new Integer[]{0, 0, 1, 9, 10, 11, 60, 101}));
            }
            case 4, 5, 6 -> {
                return row("trigger", pick(TRIGGERS.toArray()), random.nextInt(3) * 10);
            }
            case 7, 8, 9 -> {
                return row("place", pick(BUILT), pick(new Integer[]{8, 12, 16, 20, 24}), pick(new Integer[]{24, 30, 36}), random.nextInt(4), 1, chance(5) ? null : aUnit(false), chance(4));
            }
            case 10 -> {
                // four conveyors around, some of them turned the wrong way
                List<Object> turns = new ArrayList<>();
                // or two that face each other, which lead back too
                boolean two = chance(4);
                for(int i = 0; i < 4; i++) turns.add(chance(12) ? random.nextInt(4) : two ? i * 2 % 4 : i);
                return row("circle", pick(new String[]{"conveyor", "titanium-conveyor", "plastanium-conveyor"}), turns, chance(6), random.nextInt(4), aUnit(false));
            }
            case 11 -> {
                return row("beside", pick(new String[]{"router", "router", "sorter"}), aUnit(false));
            }
            case 12 -> {
                return row("own", chance(2) ? "serpulo" : "erekir", pick(new Integer[]{0, 0, 1}), chance(5) ? 5 : 1);
            }
            case 13 -> {
                return row("base", aSector(), !chance(4), !chance(4), chance(3), chance(3), pick(new Object[]{0, 1.5, 83.4, 900.25, -4}), pick(new Integer[]{0, 100, 40000, 9000000}));
            }
            case 14 -> {
                return row("bases", chance(2) ? "serpulo" : "erekir", !chance(3), chance(5), pick(new Integer[]{0, 0, 1}));
            }
            case 15 -> {
                return row("unlock", pick(new String[]{"thorium", "titanium", "copper", "router", "microProcessor", "all", "all but one"}));
            }
            case 16 -> {
                return row("core", pick(new Integer[]{11, 13, 14, 12}), pick(new Integer[]{0, 1, 2, 3, 3}));
            }
            case 17 -> {
                return row("graph", pick(new Integer[]{8, 8, 9}), random.nextInt(3), pick(new Integer[]{0, 59, 60, 61}), pick(new Object[]{0, -170, -166.5, 1700, 1666.5, 5}), pick(new Integer[]{0, 39, 41, 100}), pick(new Object[]{1, 1, 0.5}), chance(5));
            }
            case 18, 19 -> {
                return row("check");
            }
            case 20 -> {
                return row("posts");
            }
            case 21 -> {
                return row("uncomplete", Achievement.all[random.nextInt(Achievement.all.length)].name());
            }
            case 22, 23 -> {
                return row("Unit", pick(new String[]{"UnitDestroyEvent", "UnitCreateEvent", "UnitCreateEvent", "UnitControlEvent", "UnitDrownEvent"}), aUnit(true));
            }
            case 24, 25 -> {
                return chance(3) ? row("BuildingBullet", random.nextInt(6), aBullet()) : row("UnitBullet", chance(2) ? row("eclipse", 2, 0, false, 0, 0, 0, -1) : aUnit(false), aBullet());
            }
            case 26 -> {
                return row("Build", pick(new String[]{"BlockDestroyEvent", "GeneratorPressureExplodeEvent"}), random.nextInt(7));
            }
            case 27, 28 -> {
                return row("Plain", pick(new String[]{"SchematicCreateEvent", "MapMakeEvent", "MapPublishEvent", "WinEvent", "TurnEvent", "TurnEvent", "WaveEvent", "WaveEvent", "SaveLoadEvent", "ResearchEvent"}), pick(new Integer[]{1, 1, 5, 10}));
            }
            case 29 -> {
                return row("Sector", pick(new String[]{"SectorCaptureEvent", "SectorCaptureEvent", "SectorCaptureEvent", "SectorLaunchEvent"}), aSector());
            }
            case 30 -> {
                return row("Loadout", aSector(), chance(2));
            }
            case 31 -> {
                return row("Launch", pick(new Integer[]{1, 500, 60000}));
            }
            case 32 -> {
                return chance(3) ? row("DropBuilding", aUnit(false)) : row(chance(2) ? "Drop" : "Pickup", aUnit(false), chance(5) ? null : aUnit(false));
            }
            case 33 -> {
                return row("Host", chance(6) ? null : pick(new String[]{"steam:1", "192.168.0.1", "192", "1.192.0.1", "mindustry.example", "steam"}));
            }
            default -> {
                return row("Chat", pick(new String[]{"hi", "", Iconc.alphaaaa + "", "a" + Iconc.alphaaaa + "b", Iconc.ok + ""}));
            }
        }
    }

    static void run(Object[] op) throws Exception{
        switch((String)op[0]){
            case "state" -> {
                Vars.state.rules.sector = sector(op[1]);
                Vars.state.set((Boolean)op[2] ? GameState.State.playing : GameState.State.menu);
                Vars.state.gameOver = (Boolean)op[3];
                Vars.state.wave = (Integer)op[4];
                Vars.state.rules.waves = (Boolean)op[5];
                Vars.state.rules.attackMode = (Boolean)op[6];
                Vars.state.rules.pvp = (Boolean)op[7];
                Vars.state.stats.buildingsBuilt = (Integer)op[8];
                Vars.state.stats.buildingsDestroyed = (Integer)op[9];
                Vars.state.rules.defaultTeam = Team.get((Integer)op[10]);
                Vars.state.rules.waveTeam = Team.get((Integer)op[11]);
            }
            case "player" -> {
                Vars.player.team(Team.get((Integer)op[1]));
                Unit unit = unit(op[2]);
                if(unit != null) put(unit, "added", true);
                put(Vars.player, "unit", unit);
            }
            case "units" -> {
                Groups.unit.clear();
                List<Unit> units = new ArrayList<>();
                for(Object u : (List<?>)op[1]) units.add(unit(u));
                for(int i = 0; i < (Integer)op[4]; i++) units.add(unit(row(op[2], op[3], 0, false, 24, 200, 0, -1)));
                for(Team team : new Team[]{Team.sharded, Team.crux, Team.get(5)}) team.data().unitsByType = null;
                for(Unit unit : units){
                    Groups.unit.add(unit);
                    TeamData(unit).add(unit);
                }
            }
            case "trigger" -> {
                frame = (Integer)op[2];
                Events.fire(Trigger.valueOf((String)op[1]));
            }
            case "place" -> {
                Tile tile = Vars.world.tile((Integer)op[2], (Integer)op[3]);
                Block block = Vars.content.block((String)op[1]);
                tile.setBlock(block, Team.get((Integer)op[5]), (Integer)op[4]);
                Events.fire(new BlockBuildEndEvent(tile, unit(op[6]), Team.sharded, (Boolean)op[7], null));
                tile.setBlock(Blocks.air);
            }
            case "circle" -> {
                Block block = Vars.content.block((String)op[1]);
                int[][] at = {{30, 30}, {31, 30}, {31, 31}, {30, 31}};
                List<?> turns = (List<?>)op[2];
                for(int i = 0; i < 4; i++){
                    if(i == 2 && (Boolean)op[3]) continue;
                    Vars.world.tile(at[i][0], at[i][1]).setBlock(block, Team.sharded, (Integer)turns.get(i));
                }
                int[] last = at[(Integer)op[4]];
                Events.fire(new BlockBuildEndEvent(Vars.world.tile(last[0], last[1]), unit(op[5]), Team.sharded, false, null));
                for(int[] one : at) Vars.world.tile(one[0], one[1]).setBlock(Blocks.air);
            }
            case "beside" -> {
                Vars.world.tile(35, 30).setBlock(Vars.content.block((String)op[1]), Team.sharded, 0);
                Vars.world.tile(36, 30).setBlock(Blocks.router, Team.sharded, 0);
                Events.fire(new BlockBuildEndEvent(Vars.world.tile(36, 30), unit(op[2]), Team.sharded, false, null));
                Vars.world.tile(35, 30).setBlock(Blocks.air);
                Vars.world.tile(36, 30).setBlock(Blocks.air);
            }
            case "own" -> {
                // the team has one of every transport block of a planet, or all but its last
                var data = Team.get((Integer)op[3]).data();
                Block[] blocks = (Block[])field(GameService.class, op[1].equals("erekir") ? "allTransportErekir" : "allTransportSerpulo").get(service);
                for(int i = 0; i < blocks.length; i++){
                    data.getBuildings(blocks[i]).clear();
                    if(i < blocks.length - (Integer)op[2]) data.getBuildings(blocks[i]).add(pool[4]);
                }
            }
            case "base" -> {
                Sector sector = sector(op[1]);
                base(sector, (Boolean)op[2], (Boolean)op[3], (Boolean)op[4], (Boolean)op[5]);
                sector.info.production.clear();
                for(int i = 0; i < 2; i++){
                    ExportStat stat = new ExportStat();
                    stat.mean = ((Number)op[6]).floatValue() / (i * 3 + 1);
                    sector.info.production.put(Vars.content.item(i), stat);
                }
                sector.info.items.clear();
                sector.info.items.add(Items.copper, (Integer)op[7]);
                sector.info.items.add(Items.lead, 7);
            }
            case "bases" -> {
                Seq<Sector> sectors = Vars.content.planet((String)op[1]).sectors;
                for(int i = 0; i < sectors.size; i++) base(sectors.get(i), i >= (Integer)op[4] && (Boolean)op[2], true, (Boolean)op[3], false);
            }
            case "unlock" -> {
                switch((String)op[1]){
                    case "router" -> Blocks.router.unlock();
                    case "microProcessor" -> Blocks.microProcessor.unlock();
                    case "all", "all but one" -> {
                        // without the events, which "ResearchEvent" makes up for
                        for(var node : TechTree.all) field(UnlockableContent.class, "unlocked").set(node.content, true);
                        if(!op[1].equals("all")) field(UnlockableContent.class, "unlocked").set(Items.plastanium, false);
                    }
                    default -> Vars.content.item((String)op[1]).unlock();
                }
            }
            case "core" -> {
                Building core = pool[(Integer)op[1]];
                core.items.clear();
                int full = (Integer)op[2];
                for(Item item : Vars.content.items()) if(full > 1 || (full == 1 && item == Items.copper)) core.items.set(item, core.block.itemCapacity);
                if(full == 2) core.items.set(Items.beryllium, core.block.itemCapacity - 1);
                if(full == 2) core.items.set(Items.copper, core.block.itemCapacity - 1);
            }
            case "graph" -> {
                PowerGraph graph = new PowerGraph(true);
                for(int i = 0; i < (Integer)op[2]; i++) graph.all.add(pool[i == 0 ? (Integer)op[1] : 10]);
                WindowedMean balance = (WindowedMean)field(PowerGraph.class, "powerBalance").get(graph);
                for(int i = 0; i < (Integer)op[3]; i++) balance.add(((Number)op[4]).floatValue());
                Building battery = pool[8];
                battery.power.status = ((Number)op[6]).floatValue();
                battery.enabled = !(Boolean)op[7];
                for(int i = 0; i < (Integer)op[5]; i++) graph.batteries.add(battery);
                PowerGraphUpdater updater = PowerGraphUpdater.create();
                updater.graph(graph);
                Groups.powerGraph.clear();
                Groups.powerGraph.add(updater);
            }
            case "check" -> {
                Method check = GameService.class.getDeclaredMethod("checkUpdate");
                check.setAccessible(true);
                check.invoke(service);
            }
            case "posts" -> posts();
            case "uncomplete" -> Achievement.valueOf((String)op[1]).uncomplete();
            case "Unit" -> {
                Unit unit = unit(op[2]);
                Events.fire(switch((String)op[1]){
                    case "UnitDestroyEvent" -> new UnitDestroyEvent(unit);
                    case "UnitCreateEvent" -> new UnitCreateEvent(unit, null);
                    case "UnitControlEvent" -> new UnitControlEvent(Vars.player, unit);
                    default -> new UnitDrownEvent(unit);
                });
            }
            case "BuildingBullet" -> Events.fire(new BuildingBulletDestroyEvent(pool[(Integer)op[1]], bullet(op[2])));
            case "UnitBullet" -> Events.fire(new UnitBulletDestroyEvent(unit(op[1]), bullet(op[2])));
            case "Build" -> {
                Building build = pool[(Integer)op[2]];
                Events.fire(op[1].equals("BlockDestroyEvent") ? new BlockDestroyEvent(build.tile) : new GeneratorPressureExplodeEvent(build));
            }
            case "Plain" -> {
                for(int i = 0; i < (Integer)op[2]; i++) Events.fire(switch((String)op[1]){
                    case "SchematicCreateEvent" -> new SchematicCreateEvent(null);
                    case "MapMakeEvent" -> new MapMakeEvent();
                    case "MapPublishEvent" -> new MapPublishEvent();
                    case "WinEvent" -> new WinEvent();
                    case "TurnEvent" -> new TurnEvent();
                    case "WaveEvent" -> new WaveEvent();
                    case "SaveLoadEvent" -> new SaveLoadEvent(false);
                    default -> new ResearchEvent(Items.copper);
                });
            }
            case "Sector" -> Events.fire(op[1].equals("SectorLaunchEvent") ? new SectorLaunchEvent(sector(op[2])) : new SectorCaptureEvent(sector(op[2]), true));
            case "Loadout" -> {
                standard = (Boolean)op[2];
                Events.fire(new SectorLaunchLoadoutEvent(sector(op[1]), null, null));
            }
            case "Launch" -> Events.fire(new LaunchItemEvent(new ItemStack(Items.copper, (Integer)op[1])));
            case "DropBuilding" -> Events.fire(new PayloadDropEvent(unit(op[1]), pool[4]));
            case "Drop" -> Events.fire(new PayloadDropEvent(unit(op[1]), unit(op[2])));
            case "Pickup" -> Events.fire(new PickupEvent(unit(op[1]), unit(op[2])));
            case "Host" -> Events.fire(new ClientPreConnectEvent(op[1] == null ? null : new Host(0, "", (String)op[1], "", 0, 0, 0, "", Gamemode.survival, 0, "", null)));
            case "Chat" -> Events.fire(new ClientChatEvent((String)op[1]));
            default -> throw new IllegalArgumentException((String)op[0]);
        }
    }

    static boolean standard;

    /** A unit's place in its team's list of its type, as Teams.updateTeamStats makes it. */
    @SuppressWarnings("unchecked")
    static Seq<Unit> TeamData(Unit unit){
        var data = unit.team.data();
        if(data.unitsByType == null) data.unitsByType = new Seq[Vars.content.units().size];
        if(data.unitsByType[unit.type.id] == null) data.unitsByType[unit.type.id] = new Seq<>();
        return data.unitsByType[unit.type.id];
    }

    /** What the last frame posted. */
    static void posts(){
        List<Runnable> now = posted;
        posted = new ArrayList<>();
        for(Runnable r : now) r.run();
    }

    // The runs ----------------------------------------------------------------------------------------------------------

    static String service() throws Throwable{
        Application app = Core.app;
        Core.app = (Application)Proxy.newProxyInstance(VectorsService.class.getClassLoader(), new Class<?>[]{Application.class}, (proxy, method, args) -> {
            if(method.getName().equals("post")){
                posted.add((Runnable)args[0]);
                return null;
            }
            return method.invoke(app, args);
        });
        Core.graphics = new MockGraphics(){
            @Override
            public long getFrameId(){
                return frame;
            }
        };
        Core.assets = new arc.assets.AssetManager();
        slot = new Saves().new SaveSlot(null);
        Vars.schematics = new Schematics(){
            @Override
            public boolean isDefaultLoadout(Schematic schem){
                return standard;
            }
        };
        Events.clear();
        Vars.player = Player.create();
        other = Player.create();
        Vars.player.team(Team.sharded);

        // stone, with water under one part, moss under another and vents
        Vars.world.resize(SIZE, SIZE).fill();
        for(Tile tile : Vars.world.tiles) tile.setFloor((tile.y >= 24 && tile.y <= 32 && tile.x < 14 ? Blocks.deepwater : tile.y >= 24 && tile.x < 22 ? Blocks.moss : Blocks.stone).asFloor());
        List<Object> pools = new ArrayList<>();
        for(int i = 0; i < POOL.length; i++){
            Object[] p = POOL[i];
            pools.add(p);
            Tile tile = Vars.world.tile((Integer)p[2], (Integer)p[3]);
            tile.setBlock(Vars.content.block((String)p[0]), Team.get((Integer)p[1]), 0);
            pool[i] = tile.build;
        }

        List<Object> achievements = new ArrayList<>(), stats = new ArrayList<>(), boulders = new ArrayList<>(), runs = new ArrayList<>();
        for(Achievement a : Achievement.all) achievements.add(row(a.name(), a.stat() == null ? null : a.stat().name(), field(Achievement.class, "statGoal").get(a)));
        for(SStat s : SStat.all) stats.add(s.name());
        for(Block b : Vars.content.blocks()) if(b.breakSound == Sounds.rockBreak) boulders.add(b.name);

        Field unlocked = field(UnlockableContent.class, "unlocked");
        List<Object> transports = null, blocks = null;
        random = new Random(11);
        for(int r = 0; r < 16; r++){
            // each run is a game of its own
            Events.clear();
            Core.settings.clear();
            posted.clear();
            Groups.clear();
            happened.clear();
            Vars.state = new GameState();
            for(Achievement a : Achievement.all) field(Achievement.class, "completed").set(a, false);
            for(SStat s : SStat.all) field(SStat.class, "pending").set(s, 0);
            for(var node : TechTree.all) unlocked.set(node.content, false);
            for(Planet planet : Vars.content.planets()) for(Sector sector : planet.sectors){
                base(sector, false, true, false, false);
                sector.info.production.clear();
                sector.info.items.clear();
            }
            for(int team : new int[]{1, 2, 5}) Team.get(team).data().unitsByType = null;
            for(int team : new int[]{1, 5}) for(Block b : Vars.content.blocks()) if(b.category == Category.distribution) Team.get(team).data().getBuildings(b).clear();
            for(int core : CORES){
                pool[core].items.clear();
                Vars.state.teams.registerCore((mindustry.world.blocks.storage.CoreBlock.CoreBuild)pool[core]);
            }
            scene.clear();
            Vars.player.team(Team.sharded);
            put(Vars.player, "unit", null);

            Recorder recorder = new Recorder();
            // what an earlier game left: unlocked items, captured sectors, achievements, stats and what was built
            List<String> had = new ArrayList<>(), built = new ArrayList<>(), units = new ArrayList<>(), open = new ArrayList<>();
            List<Object> before = new ArrayList<>(), captured = new ArrayList<>();
            if(r > 0){
                for(Achievement a : Achievement.all) if(chance(r % 3 == 0 ? 3 : 10)) had.add(a.name());
                for(SStat s : SStat.all) if(chance(3)){
                    int most = 0;
                    for(Achievement a : Achievement.all) if(a.stat() == s) most = (Integer)field(Achievement.class, "statGoal").get(a);
                    before.add(row(s.name(), Math.max(0, most - 1 - random.nextInt(3))));
                }
                if(chance(2)) for(UnitType u : Vars.content.units()) if(!u.isHidden() && !chance(12)) units.add(u.name);
                for(String item : new String[]{"thorium", "titanium", "router", "micro-processor"}) if(chance(3)) open.add(item);
                for(Object s : new Object[]{row("erekir", SectorPresets.origin.sector.id), row("serpulo", SectorPresets.planetaryTerminal.sector.id)}) if(chance(3)) captured.add(s);
                if(r % 4 == 1) for(Sector s : Planets.serpulo.sectors) if(r != 9 || s.id != 100) captured.add(row("serpulo", s.id));
            }
            if(r % 3 == 2){
                // all of a planet's blocks, but for one in two of these runs
                for(String name : r % 2 == 0 ? (List<String>)blocks.get(0) : (List<String>)blocks.get(1)) if(!List.of("router", "mend-projector", "vent-condenser").contains(name)) built.add(name);
                if(r == 8) built.addAll(List.of("router", "mend-projector", "vent-condenser"));
                if(r == 11) built.addAll((List<String>)blocks.get(0));
            }
            recorder.achieved.addAll(had);
            for(Object s : before) recorder.stats.put((String)((Object[])s)[0], (Integer)((Object[])s)[1]);
            if(!built.isEmpty()) Core.settings.putJson("blocks-built", String.class, ObjectSet.with(built.toArray(new String[0])));
            if(!units.isEmpty()) Core.settings.putJson("units-built", String.class, ObjectSet.with(units.toArray(new String[0])));
            for(String name : open) unlocked.set(Vars.content.item(name) != null ? Vars.content.item(name) : Vars.content.block(name), true);
            for(Object s : captured) base(sector(s), true, true, false, false);

            // a game service starts now, or once the client has loaded
            Vars.clientLoaded = r % 2 == 0;
            Vars.service = service = recorder;
            service.init();
            if(!Vars.clientLoaded) Events.fire(new ClientLoadEvent());
            Timer.instance().clear();
            if(r == 0){
                transports = List.of(blocks("allTransportSerpulo"), blocks("allTransportErekir"));
                blocks = List.of(blocks("allSerpuloBlocks"), blocks("allErekirBlocks"));
            }
            Object[] config = row(Vars.clientLoaded, had, before, built, units, open, captured, new ArrayList<>(happened));

            List<Object> steps = new ArrayList<>();
            for(int i = 0; i < 700; i++){
                Object[] op = i == 0 ? row("state", row("serpulo", 20), true, false, 1, true, false, false, 0, 0, 1, 2) : next();
                happened.clear();
                int blocksBuilt = set("blocksBuilt").size, unitsBuilt = set("unitsBuilt").size;
                run(op);
                if(set("blocksBuilt").size != blocksBuilt || set("unitsBuilt").size != unitsBuilt){
                    happened.add("saved " + Core.settings.getJson("units-built", ObjectSet.class, String.class, ObjectSet::new).size + " " + Core.settings.getJson("blocks-built", ObjectSet.class, String.class, ObjectSet::new).size);
                }
                steps.add(row(op[0], Arrays.asList(op).subList(1, op.length), new ArrayList<>(happened)));
            }
            runs.add(row(config, steps));
        }

        List<String> written = new ArrayList<>();
        for(Object run : runs){
            Object[] pair = (Object[])run;
            @SuppressWarnings("unchecked") List<Object> steps = (List<Object>)pair[1];
            written.add("[" + json(pair[0]) + ", " + lines(steps) + "]");
        }
        Core.app = app;
        return "{\n\"achievements\": " + lines(achievements) + ",\n\"stats\": " + json(stats) + ",\n\"boulders\": " + json(boulders) + ",\n\"alpha\": " + (int)Iconc.alphaaaa + ",\n\"transports\": " + json(transports) + ",\n\"blocks\": " + json(blocks) + ",\n\"pool\": " + lines(pools) + ",\n\"runs\": [\n" + String.join(",\n", written) + "\n]\n}\n";
    }
}

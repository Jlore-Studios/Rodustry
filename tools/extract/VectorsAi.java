// Rodustry: original file (GPL-3.0).
// The ai lane's test vectors (docs/LANES.md): what upstream's AI controllers do with a unit for a while, written to
// RODUSTRY_OUT/vectors/ai-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsAi.java
//
// A case is one controller on one unit type, on a small map with a few buildings and other units. Each tick draws the
// world's changes from a seeded Rand (tests/core/ai/ControllerVectors.spec.luau draws the same), runs the controller and
// logs what it called and every field it has. The units and buildings are upstream's, but for the methods that aren't
// ported yet: those log the call or answer from the draw. Units, Predict and Call are upstream's own. The indexer, the
// pathfinders and the spawner answer by a rule both sides share.
//
// Floats are written as their bits, so the spec compares them exactly.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.func.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.ai.types.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.Teams.*;
import mindustry.gen.*;
import mindustry.logic.*;
import mindustry.net.*;
import mindustry.net.Administration.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.*;
import mindustry.world.blocks.defense.turrets.*;
import mindustry.world.blocks.environment.*;
import mindustry.world.blocks.payloads.*;
import mindustry.world.blocks.storage.*;
import mindustry.world.blocks.storage.CoreBlock.*;
import mindustry.world.blocks.units.*;
import mindustry.world.meta.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsAi{
    static final int seed = 20261223, size = 40, ticks = 90;

    /** Every command's and stance's text, with a bundle that has some of them, and the icon font's character of each. */
    static String texts(){
        I18NBundle before = Core.bundle;
        Core.bundle = I18NBundle.createEmptyBundle();
        Core.bundle.getProperties().put("command.move", "Move");
        Core.bundle.getProperties().put("stance.patrol", "Patrol");
        StringJoiner all = new StringJoiner(",\n", "[", "]\n");
        for(UnitCommand c : Vars.content.unitCommands()) all.add("[" + quote("command") + ", " + quote(c.name) + ", " + quote(c.localized()) + ", " + (int)c.getEmoji() + "]");
        for(UnitStance s : Vars.content.unitStances()){
            // an item's stance has its item's name, which isn't ported
            all.add(s instanceof ItemUnitStance ? "[" + quote("item") + ", " + quote(s.name) + ", " + quote("") + ", " + (int)s.getEmoji() + "]" : "[" + quote("stance") + ", " + quote(s.name) + ", " + quote(s.localized()) + ", " + (int)s.getEmoji() + "]");
        }
        all.add("[" + quote("none") + ", " + quote("probe") + ", " + quote("") + ", " + (int)new UnitCommand("rodustry-probe", "no-such-icon", null).getEmoji() + "]");
        Core.bundle = before;
        return all.toString();
    }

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
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-ai").toFile()));
                    Vars.headless = true;
                    Vars.net = new Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();

                    save(dir, "controllers", controllers());
                    save(dir, "rts", rts());
                    save(dir, "remotes", remotes());
                    save(dir, "text", texts()); // last: it adds a command to the content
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

    static void save(java.nio.file.Path dir, String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve("ai-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static int bits(Object v){
        // floatToIntBits, which has one NaN
        if(v instanceof Float f) return Float.floatToIntBits(f);
        if(v instanceof Boolean b) return b ? 1 : 0;
        return ((Number)v).intValue();
    }

    static String quote(String s){
        return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"") + "\"";
    }

    /** A log of ints. Every value goes into an FNV-1a hash; the first rows, one in STEP and the last are kept to read. */
    static class Log{
        static final int KEEP = 4, STEP = 48;
        int hash = 0x811c9dc5, rows = 0;
        List<String> kept = new ArrayList<>();

        void row(Object... values){
            StringJoiner join = new StringJoiner(",", "[", "]");
            for(Object v : values){
                int b = bits(v);
                for(int i = 0; i < 4; i++) hash = (hash ^ ((b >>> (i * 8)) & 255)) * 0x01000193;
                join.add(Integer.toString(b));
            }
            // [its index, the hash after it, its values]
            if(rows < KEEP || rows % STEP == 0 || Integer.valueOf(DRAWS).equals(values[0])) kept.add("[" + rows + "," + hash + "," + join + "]");
            rows++;
        }

        String json(){
            return "{\"rows\": " + rows + ", \"hash\": " + hash + ", \"kept\": [" + String.join(",", kept) + "]}";
        }
    }

    // What a row is: its first value.
    static final int MOVE = 1, MOVEAT = 2, LOOK = 3, CALL = 4, UNIT = 5, MOUNT = 6, FIELDS = 7, OTHER = 8, DRAWS = 9, EVENT = 10, EFFECT = 11, REMOTE = 12, STATE = 13, HOST = 14;

    static Log log;

    /** What a unit's replaced methods answer. */
    static class S{
        int index, pass;
        float speed = 1f, pref;
        boolean added = true, targetable = true, solid, land, mines, builds, pick;
        Floor floor = (Floor)Blocks.stone;
        Building on;
        CoreBuild core, enemyCore;
    }

    /** What a building's replaced methods answer. */
    static class B{
        int index, accept;
        boolean valid = true, pick, select, acceptPay, packed;
        float range, dps;
        BlockStatus status = BlockStatus.active;
        Payload payload;
        Tile edge;
    }

    static class PlayerProbe extends Player{
        Unit of;
        boolean gone;
        int index;
        @Override public Unit unit(){ return of; }
        @Override public boolean dead(){ return gone; }
        @Override public boolean isBuilder(){ return of.canBuild(); }
        @Override public void unit(Unit unit){ log.row(CALL, 17, index, code(unit)); of = unit; }
        @Override public void clearUnit(){ log.row(CALL, 18, index); }
        @Override public void checkSpawn(){ log.row(CALL, 19, index); }
        @Override public CoreBuild bestCore(){ return pass % 3 == 0 ? null : (CoreBuild)builds[pass % 2]; }
        @Override public String coloredName(){ return "player " + index; }
    }

    interface UnitProbe{ S s(); }
    interface BuildProbe{ B b(); }

    static void moved(Unit unit, int code, Vec2 v){
        log.row(code, v.x, v.y);
        float x = unit.x + v.x, y = unit.y + v.y;
        unit.vel.set(v);
        unit.set(x, y);
    }

    static class PlainProbe extends UnitEntity implements UnitProbe{
        final S s = new S();
        @Override public S s(){ return s; }
        @Override public float speed(){ return s.speed; }
        @Override public float prefRotation(){ return s.pref; }
        @Override public void movePref(Vec2 v){ moved(this, MOVE, v); }
        @Override public void moveAt(Vec2 v){ moved(this, MOVEAT, v); }
        @Override public void lookAt(float angle){ log.row(LOOK, s.index, angle); rotation = Angles.moveToward(rotation, angle, 20f); }
        @Override public void wobble(){ log.row(CALL, 1); }
        @Override public void updateBoosting(boolean boost, boolean event){ log.row(CALL, 2, boost, event); }
        @Override public void kill(){ log.row(CALL, 3); }
        @Override public void aim(float x, float y){ log.row(CALL, 4, x, y); aimX = x; aimY = y; }
        @Override public void controlWeapons(boolean rotate, boolean shoot){ log.row(CALL, 5, rotate, shoot); }
        @Override public void resetController(){ log.row(CALL, 6); }
        @Override public void clearBuilding(){ log.row(CALL, 7); plans.clear(); }
        @Override public void addBuild(BuildPlan p, boolean tail){ log.row(CALL, 8, p.x, p.y, p.rotation, p.block.id); plans.addLast(p); }
        @Override public void remove(){ log.row(CALL, 9); }
        @Override public boolean isAdded(){ return s.added; }
        @Override public boolean isValid(){ return s.added && !dead; }
        @Override public boolean targetable(Team targeter){ return s.targetable; }
        @Override public boolean onSolid(){ return s.solid; }
        @Override public boolean canLand(){ return s.land; }
        @Override public boolean canPass(int x, int y){ return (x * 7 + y * 13 + s.pass) % 4 != 0; }
        @Override public boolean isPathImpassable(int x, int y){ return (x * 5 + y * 3 + s.pass) % 5 == 0; }
        @Override public boolean validMine(Tile tile, boolean dst){ return tile != null && (tile.x + tile.y + s.pass) % 3 != 0; }
        @Override public boolean canMine(){ return s.mines; }
        @Override public boolean canBuild(){ return s.builds; }
        @Override public boolean activelyBuilding(){ return s.builds && plans.size > 0; }
        @Override public Floor floorOn(){ return s.floor; }
        @Override public Building buildOn(){ return s.on; }
        @Override public CoreBuild core(){ return s.core; }
        @Override public CoreBuild closestCore(){ return s.core; }
        @Override public CoreBuild closestEnemyCore(){ return s.enemyCore; }
        @Override public void removeBuild(int x, int y, boolean breaking){ log.row(CALL, 14, s.index, x, y, breaking); }
        @Override public void add(){ log.row(CALL, 15, s.index, x, y, rotation, spawnedByCore, team.id); }
    }

    static class MechProbe extends MechUnit implements UnitProbe{
        final S s = new S();
        @Override public S s(){ return s; }
        @Override public float speed(){ return s.speed; }
        @Override public float prefRotation(){ return s.pref; }
        @Override public void movePref(Vec2 v){ moved(this, MOVE, v); }
        @Override public void moveAt(Vec2 v){ moved(this, MOVEAT, v); }
        @Override public void lookAt(float angle){ log.row(LOOK, s.index, angle); rotation = Angles.moveToward(rotation, angle, 20f); }
        @Override public void wobble(){ log.row(CALL, 1); }
        @Override public void updateBoosting(boolean boost, boolean event){ log.row(CALL, 2, boost, event); }
        @Override public void kill(){ log.row(CALL, 3); }
        @Override public void aim(float x, float y){ log.row(CALL, 4, x, y); aimX = x; aimY = y; }
        @Override public void controlWeapons(boolean rotate, boolean shoot){ log.row(CALL, 5, rotate, shoot); }
        @Override public void resetController(){ log.row(CALL, 6); }
        @Override public void clearBuilding(){ log.row(CALL, 7); plans.clear(); }
        @Override public void addBuild(BuildPlan p, boolean tail){ log.row(CALL, 8, p.x, p.y, p.rotation, p.block.id); plans.addLast(p); }
        @Override public void remove(){ log.row(CALL, 9); }
        @Override public boolean isAdded(){ return s.added; }
        @Override public boolean isValid(){ return s.added && !dead; }
        @Override public boolean targetable(Team targeter){ return s.targetable; }
        @Override public boolean onSolid(){ return s.solid; }
        @Override public boolean canLand(){ return s.land; }
        @Override public boolean canPass(int x, int y){ return (x * 7 + y * 13 + s.pass) % 4 != 0; }
        @Override public boolean isPathImpassable(int x, int y){ return (x * 5 + y * 3 + s.pass) % 5 == 0; }
        @Override public boolean validMine(Tile tile, boolean dst){ return tile != null && (tile.x + tile.y + s.pass) % 3 != 0; }
        @Override public boolean canMine(){ return s.mines; }
        @Override public boolean canBuild(){ return s.builds; }
        @Override public boolean activelyBuilding(){ return s.builds && plans.size > 0; }
        @Override public Floor floorOn(){ return s.floor; }
        @Override public Building buildOn(){ return s.on; }
        @Override public CoreBuild core(){ return s.core; }
        @Override public CoreBuild closestCore(){ return s.core; }
        @Override public CoreBuild closestEnemyCore(){ return s.enemyCore; }
        @Override public void removeBuild(int x, int y, boolean breaking){ log.row(CALL, 14, s.index, x, y, breaking); }
        @Override public void add(){ log.row(CALL, 15, s.index, x, y, rotation, spawnedByCore, team.id); }
    }

    static class TimedProbe extends TimedKillUnit implements UnitProbe{
        final S s = new S();
        @Override public S s(){ return s; }
        @Override public float speed(){ return s.speed; }
        @Override public float prefRotation(){ return s.pref; }
        @Override public void movePref(Vec2 v){ moved(this, MOVE, v); }
        @Override public void moveAt(Vec2 v){ moved(this, MOVEAT, v); }
        @Override public void lookAt(float angle){ log.row(LOOK, s.index, angle); rotation = Angles.moveToward(rotation, angle, 20f); }
        @Override public void wobble(){ log.row(CALL, 1); }
        @Override public void updateBoosting(boolean boost, boolean event){ log.row(CALL, 2, boost, event); }
        @Override public void kill(){ log.row(CALL, 3); }
        @Override public void aim(float x, float y){ log.row(CALL, 4, x, y); aimX = x; aimY = y; }
        @Override public void controlWeapons(boolean rotate, boolean shoot){ log.row(CALL, 5, rotate, shoot); }
        @Override public void resetController(){ log.row(CALL, 6); }
        @Override public void clearBuilding(){ log.row(CALL, 7); plans.clear(); }
        @Override public void addBuild(BuildPlan p, boolean tail){ log.row(CALL, 8, p.x, p.y, p.rotation, p.block.id); plans.addLast(p); }
        @Override public void remove(){ log.row(CALL, 9); }
        @Override public boolean isAdded(){ return s.added; }
        @Override public boolean isValid(){ return s.added && !dead; }
        @Override public boolean targetable(Team targeter){ return s.targetable; }
        @Override public boolean onSolid(){ return s.solid; }
        @Override public boolean canLand(){ return s.land; }
        @Override public boolean canPass(int x, int y){ return (x * 7 + y * 13 + s.pass) % 4 != 0; }
        @Override public boolean isPathImpassable(int x, int y){ return (x * 5 + y * 3 + s.pass) % 5 == 0; }
        @Override public boolean validMine(Tile tile, boolean dst){ return tile != null && (tile.x + tile.y + s.pass) % 3 != 0; }
        @Override public boolean canMine(){ return s.mines; }
        @Override public boolean canBuild(){ return s.builds; }
        @Override public boolean activelyBuilding(){ return s.builds && plans.size > 0; }
        @Override public Floor floorOn(){ return s.floor; }
        @Override public Building buildOn(){ return s.on; }
        @Override public CoreBuild core(){ return s.core; }
        @Override public CoreBuild closestCore(){ return s.core; }
        @Override public CoreBuild closestEnemyCore(){ return s.enemyCore; }
        @Override public void removeBuild(int x, int y, boolean breaking){ log.row(CALL, 14, s.index, x, y, breaking); }
        @Override public void add(){ log.row(CALL, 15, s.index, x, y, rotation, spawnedByCore, team.id); }
    }

    static class TetherProbe extends BuildingTetherPayloadUnit implements UnitProbe{
        final S s = new S();
        @Override public S s(){ return s; }
        @Override public float speed(){ return s.speed; }
        @Override public float prefRotation(){ return s.pref; }
        @Override public void movePref(Vec2 v){ moved(this, MOVE, v); }
        @Override public void moveAt(Vec2 v){ moved(this, MOVEAT, v); }
        @Override public void lookAt(float angle){ log.row(LOOK, s.index, angle); rotation = Angles.moveToward(rotation, angle, 20f); }
        @Override public void wobble(){ log.row(CALL, 1); }
        @Override public void updateBoosting(boolean boost, boolean event){ log.row(CALL, 2, boost, event); }
        @Override public void kill(){ log.row(CALL, 3); }
        @Override public void aim(float x, float y){ log.row(CALL, 4, x, y); aimX = x; aimY = y; }
        @Override public void controlWeapons(boolean rotate, boolean shoot){ log.row(CALL, 5, rotate, shoot); }
        @Override public void resetController(){ log.row(CALL, 6); }
        @Override public void clearBuilding(){ log.row(CALL, 7); plans.clear(); }
        @Override public void addBuild(BuildPlan p, boolean tail){ log.row(CALL, 8, p.x, p.y, p.rotation, p.block.id); plans.addLast(p); }
        @Override public void remove(){ log.row(CALL, 9); }
        @Override public boolean isAdded(){ return s.added; }
        @Override public boolean isValid(){ return s.added && !dead; }
        @Override public boolean targetable(Team targeter){ return s.targetable; }
        @Override public boolean onSolid(){ return s.solid; }
        @Override public boolean canLand(){ return s.land; }
        @Override public boolean canPass(int x, int y){ return (x * 7 + y * 13 + s.pass) % 4 != 0; }
        @Override public boolean isPathImpassable(int x, int y){ return (x * 5 + y * 3 + s.pass) % 5 == 0; }
        @Override public boolean validMine(Tile tile, boolean dst){ return tile != null && (tile.x + tile.y + s.pass) % 3 != 0; }
        @Override public boolean canMine(){ return s.mines; }
        @Override public boolean canBuild(){ return s.builds; }
        @Override public boolean activelyBuilding(){ return s.builds && plans.size > 0; }
        @Override public Floor floorOn(){ return s.floor; }
        @Override public Building buildOn(){ return s.on; }
        @Override public CoreBuild core(){ return s.core; }
        @Override public CoreBuild closestCore(){ return s.core; }
        @Override public CoreBuild closestEnemyCore(){ return s.enemyCore; }
        @Override public void removeBuild(int x, int y, boolean breaking){ log.row(CALL, 14, s.index, x, y, breaking); }
        @Override public void add(){ log.row(CALL, 15, s.index, x, y, rotation, spawnedByCore, team.id); }
        @Override public boolean dropLastPayload(){ log.row(CALL, 10, x, y); if(s.land && payloads.any()) payloads.pop(); return true; }
        @Override public boolean canPickup(Unit u){ return s.pick && payloads.size < 3; }
        @Override public boolean canPickup(Building b){ return s.pick; }
        @Override public boolean canPickupPayload(Payload p){ return s.pick; }
        @Override public void pickup(Unit u){ log.row(CALL, 11, code(u)); payloads.add(new UnitPayload(u)); }
        @Override public void pickup(Building b){ log.row(CALL, 12, code(b)); }
        @Override public void addPayload(Payload p){ log.row(CALL, 13); payloads.add(p); }
    }

    static class WaterProbe extends UnitWaterMove implements UnitProbe{
        final S s = new S();
        @Override public S s(){ return s; }
        @Override public float speed(){ return s.speed; }
        @Override public float prefRotation(){ return s.pref; }
        @Override public void movePref(Vec2 v){ moved(this, MOVE, v); }
        @Override public void moveAt(Vec2 v){ moved(this, MOVEAT, v); }
        @Override public void lookAt(float angle){ log.row(LOOK, s.index, angle); rotation = Angles.moveToward(rotation, angle, 20f); }
        @Override public void wobble(){ log.row(CALL, 1); }
        @Override public void updateBoosting(boolean boost, boolean event){ log.row(CALL, 2, boost, event); }
        @Override public void kill(){ log.row(CALL, 3); }
        @Override public void aim(float x, float y){ log.row(CALL, 4, x, y); aimX = x; aimY = y; }
        @Override public void controlWeapons(boolean rotate, boolean shoot){ log.row(CALL, 5, rotate, shoot); }
        @Override public void resetController(){ log.row(CALL, 6); }
        @Override public void clearBuilding(){ log.row(CALL, 7); plans.clear(); }
        @Override public void addBuild(BuildPlan p, boolean tail){ log.row(CALL, 8, p.x, p.y, p.rotation, p.block.id); plans.addLast(p); }
        @Override public void remove(){ log.row(CALL, 9); }
        @Override public boolean isAdded(){ return s.added; }
        @Override public boolean isValid(){ return s.added && !dead; }
        @Override public boolean targetable(Team targeter){ return s.targetable; }
        @Override public boolean onSolid(){ return s.solid; }
        @Override public boolean canLand(){ return s.land; }
        @Override public boolean canPass(int x, int y){ return (x * 7 + y * 13 + s.pass) % 4 != 0; }
        @Override public boolean isPathImpassable(int x, int y){ return (x * 5 + y * 3 + s.pass) % 5 == 0; }
        @Override public boolean validMine(Tile tile, boolean dst){ return tile != null && (tile.x + tile.y + s.pass) % 3 != 0; }
        @Override public boolean canMine(){ return s.mines; }
        @Override public boolean canBuild(){ return s.builds; }
        @Override public boolean activelyBuilding(){ return s.builds && plans.size > 0; }
        @Override public Floor floorOn(){ return s.floor; }
        @Override public Building buildOn(){ return s.on; }
        @Override public CoreBuild core(){ return s.core; }
        @Override public CoreBuild closestCore(){ return s.core; }
        @Override public CoreBuild closestEnemyCore(){ return s.enemyCore; }
        @Override public void removeBuild(int x, int y, boolean breaking){ log.row(CALL, 14, s.index, x, y, breaking); }
        @Override public void add(){ log.row(CALL, 15, s.index, x, y, rotation, spawnedByCore, team.id); }
    }

    static class BlockProbe extends Building implements BuildProbe{
        final B b = new B();
        @Override public B b(){ return b; }
        @Override public boolean isValid(){ return b.valid; }
        @Override public float hitSize(){ return block.size * 8f; }
        @Override public BlockStatus status(){ return b.status; }
        @Override public int acceptStack(Item item, int amount, Teamc source){ return Math.min(amount, b.accept); }
        @Override public void handleStack(Item item, int amount, Teamc source){ log.row(CALL, 20, b.index, item.id, amount); }
        @Override public int removeStack(Item item, int amount){ log.row(CALL, 21, b.index, item.id, amount); return amount; }
        @Override public Payload getPayload(){ return b.payload; }
        @Override public Payload takePayload(){ log.row(CALL, 22, b.index); return b.payload; }
        @Override public boolean canPickup(){ return b.pick; }
        @Override public boolean canControlSelect(Unit u){ return b.select; }
        @Override public boolean acceptPayload(Building source, Payload p){ return b.acceptPay; }
        @Override public void handlePayload(Building source, Payload p){ log.row(CALL, 23, b.index); }
        @Override public Tile findClosestEdge(Position to, Boolf<Tile> solid){ return b.edge; }
        @Override public boolean isPayload(){ return b.packed; }
        @Override public boolean checkSolid(){ return false; }
        @Override public void updateLastAccess(Player player){ log.row(CALL, 24, b.index, code(player)); }
        @Override public void configured(Unit u, Object value){ log.row(CALL, 25, b.index, code(u), value == null ? -1 : (Integer)value); }
        @Override public void updateProximity(){ log.row(CALL, 26, b.index); }
        @Override public void noSleep(){ log.row(CALL, 27, b.index); }
        @Override public void onControlSelect(Unit u){ log.row(CALL, 28, b.index, code(u)); }
        @Override public void onCommand(Vec2 v){ log.row(CALL, 29, b.index, v.x, v.y); }
        @Override public boolean isCommandable(){ return b.select; }
    }

    static class CoreProbe extends CoreBuild implements BuildProbe{
        CoreProbe(CoreBlock outer){ outer.super(); }
        final B b = new B();
        @Override public B b(){ return b; }
        @Override public boolean isValid(){ return b.valid; }
        @Override public float hitSize(){ return block.size * 8f; }
        @Override public BlockStatus status(){ return b.status; }
        @Override public int acceptStack(Item item, int amount, Teamc source){ return Math.min(amount, b.accept); }
        @Override public void handleStack(Item item, int amount, Teamc source){ log.row(CALL, 20, b.index, item.id, amount); }
        @Override public int removeStack(Item item, int amount){ log.row(CALL, 21, b.index, item.id, amount); return amount; }
        @Override public Payload getPayload(){ return b.payload; }
        @Override public Payload takePayload(){ log.row(CALL, 22, b.index); return b.payload; }
        @Override public boolean canPickup(){ return b.pick; }
        @Override public boolean canControlSelect(Unit u){ return b.select; }
        @Override public boolean acceptPayload(Building source, Payload p){ return b.acceptPay; }
        @Override public void handlePayload(Building source, Payload p){ log.row(CALL, 23, b.index); }
        @Override public Tile findClosestEdge(Position to, Boolf<Tile> solid){ return b.edge; }
        @Override public boolean isPayload(){ return b.packed; }
        @Override public boolean checkSolid(){ return false; }
        @Override public void updateLastAccess(Player player){ log.row(CALL, 24, b.index, code(player)); }
        @Override public void configured(Unit u, Object value){ log.row(CALL, 25, b.index, code(u), value == null ? -1 : (Integer)value); }
        @Override public void updateProximity(){ log.row(CALL, 26, b.index); }
        @Override public void noSleep(){ log.row(CALL, 27, b.index); }
        @Override public void onControlSelect(Unit u){ log.row(CALL, 28, b.index, code(u)); }
        @Override public void onCommand(Vec2 v){ log.row(CALL, 29, b.index, v.x, v.y); }
        @Override public boolean isCommandable(){ return b.select; }
    }

    static class TurretProbe extends ItemTurret.ItemTurretBuild implements BuildProbe{
        TurretProbe(ItemTurret outer){ outer.super(); }
        final B b = new B();
        @Override public B b(){ return b; }
        @Override public boolean isValid(){ return b.valid; }
        @Override public float hitSize(){ return block.size * 8f; }
        @Override public BlockStatus status(){ return b.status; }
        @Override public int acceptStack(Item item, int amount, Teamc source){ return Math.min(amount, b.accept); }
        @Override public void handleStack(Item item, int amount, Teamc source){ log.row(CALL, 20, b.index, item.id, amount); }
        @Override public int removeStack(Item item, int amount){ log.row(CALL, 21, b.index, item.id, amount); return amount; }
        @Override public Payload getPayload(){ return b.payload; }
        @Override public Payload takePayload(){ log.row(CALL, 22, b.index); return b.payload; }
        @Override public boolean canPickup(){ return b.pick; }
        @Override public boolean canControlSelect(Unit u){ return b.select; }
        @Override public boolean acceptPayload(Building source, Payload p){ return b.acceptPay; }
        @Override public void handlePayload(Building source, Payload p){ log.row(CALL, 23, b.index); }
        @Override public Tile findClosestEdge(Position to, Boolf<Tile> solid){ return b.edge; }
        @Override public boolean isPayload(){ return b.packed; }
        @Override public boolean checkSolid(){ return false; }
        @Override public void updateLastAccess(Player player){ log.row(CALL, 24, b.index, code(player)); }
        @Override public void configured(Unit u, Object value){ log.row(CALL, 25, b.index, code(u), value == null ? -1 : (Integer)value); }
        @Override public void updateProximity(){ log.row(CALL, 26, b.index); }
        @Override public void noSleep(){ log.row(CALL, 27, b.index); }
        @Override public void onControlSelect(Unit u){ log.row(CALL, 28, b.index, code(u)); }
        @Override public void onCommand(Vec2 v){ log.row(CALL, 29, b.index, v.x, v.y); }
        @Override public boolean isCommandable(){ return b.select; }
        @Override public float range(){ return b.range; }
        @Override public float estimateDps(){ return b.dps; }
    }

    static class PointProbe extends UnitCargoUnloadPoint.UnitCargoUnloadPointBuild implements BuildProbe{
        PointProbe(UnitCargoUnloadPoint outer){ outer.super(); }
        final B b = new B();
        @Override public B b(){ return b; }
        @Override public boolean isValid(){ return b.valid; }
        @Override public float hitSize(){ return block.size * 8f; }
        @Override public BlockStatus status(){ return b.status; }
        @Override public int acceptStack(Item item, int amount, Teamc source){ return Math.min(amount, b.accept); }
        @Override public void handleStack(Item item, int amount, Teamc source){ log.row(CALL, 20, b.index, item.id, amount); }
        @Override public int removeStack(Item item, int amount){ log.row(CALL, 21, b.index, item.id, amount); return amount; }
        @Override public Payload getPayload(){ return b.payload; }
        @Override public Payload takePayload(){ log.row(CALL, 22, b.index); return b.payload; }
        @Override public boolean canPickup(){ return b.pick; }
        @Override public boolean canControlSelect(Unit u){ return b.select; }
        @Override public boolean acceptPayload(Building source, Payload p){ return b.acceptPay; }
        @Override public void handlePayload(Building source, Payload p){ log.row(CALL, 23, b.index); }
        @Override public Tile findClosestEdge(Position to, Boolf<Tile> solid){ return b.edge; }
        @Override public boolean isPayload(){ return b.packed; }
        @Override public boolean checkSolid(){ return false; }
        @Override public void updateLastAccess(Player player){ log.row(CALL, 24, b.index, code(player)); }
        @Override public void configured(Unit u, Object value){ log.row(CALL, 25, b.index, code(u), value == null ? -1 : (Integer)value); }
        @Override public void updateProximity(){ log.row(CALL, 26, b.index); }
        @Override public void noSleep(){ log.row(CALL, 27, b.index); }
        @Override public void onControlSelect(Unit u){ log.row(CALL, 28, b.index, code(u)); }
        @Override public void onCommand(Vec2 v){ log.row(CALL, 29, b.index, v.x, v.y); }
        @Override public boolean isCommandable(){ return b.select; }
    }

    static class ConstructProbe extends ConstructBlock.ConstructBuild implements BuildProbe{
        ConstructProbe(ConstructBlock outer){ outer.super(); }
        final B b = new B();
        @Override public B b(){ return b; }
        @Override public boolean isValid(){ return b.valid; }
        @Override public float hitSize(){ return block.size * 8f; }
        @Override public BlockStatus status(){ return b.status; }
        @Override public int acceptStack(Item item, int amount, Teamc source){ return Math.min(amount, b.accept); }
        @Override public void handleStack(Item item, int amount, Teamc source){ log.row(CALL, 20, b.index, item.id, amount); }
        @Override public int removeStack(Item item, int amount){ log.row(CALL, 21, b.index, item.id, amount); return amount; }
        @Override public Payload getPayload(){ return b.payload; }
        @Override public Payload takePayload(){ log.row(CALL, 22, b.index); return b.payload; }
        @Override public boolean canPickup(){ return b.pick; }
        @Override public boolean canControlSelect(Unit u){ return b.select; }
        @Override public boolean acceptPayload(Building source, Payload p){ return b.acceptPay; }
        @Override public void handlePayload(Building source, Payload p){ log.row(CALL, 23, b.index); }
        @Override public Tile findClosestEdge(Position to, Boolf<Tile> solid){ return b.edge; }
        @Override public boolean isPayload(){ return b.packed; }
        @Override public boolean checkSolid(){ return false; }
        @Override public void updateLastAccess(Player player){ log.row(CALL, 24, b.index, code(player)); }
        @Override public void configured(Unit u, Object value){ log.row(CALL, 25, b.index, code(u), value == null ? -1 : (Integer)value); }
        @Override public void updateProximity(){ log.row(CALL, 26, b.index); }
        @Override public void noSleep(){ log.row(CALL, 27, b.index); }
        @Override public void onControlSelect(Unit u){ log.row(CALL, 28, b.index, code(u)); }
        @Override public void onCommand(Vec2 v){ log.row(CALL, 29, b.index, v.x, v.y); }
        @Override public boolean isCommandable(){ return b.select; }
    }
    static int code(Object v){
        if(v == null) return -1;
        if(v instanceof UnitProbe u) return 100 + u.s().index;
        if(v instanceof BuildProbe b) return 200 + b.b().index;
        if(v instanceof Tile t) return t.pos();
        if(v instanceof Item i) return 1000 + i.id;
        if(v instanceof Block b) return 2000 + b.id;
        if(v instanceof UnitCommand c) return 3000 + c.id;
        if(v instanceof BlockPlan p) return 4000 + p.x;
        if(v instanceof PlayerProbe p) return 300 + p.index;
        return 1;
    }

    static Field field(Class<?> type, String name){
        for(Class<?> c = type; c != null; c = c.getSuperclass()){
            try{
                Field f = c.getDeclaredField(name);
                f.setAccessible(true);
                return f;
            }catch(NoSuchFieldException e){
                // the parent's, then
            }
        }
        throw new IllegalArgumentException(type + " has no " + name);
    }

    static Object get(Object on, String name){
        try{
            return field(on.getClass(), name).get(on);
        }catch(IllegalAccessException e){
            throw new RuntimeException(e);
        }
    }

    static void set(Object on, String name, Object value){
        try{
            field(on.getClass(), name).set(on, value);
        }catch(IllegalAccessException e){
            throw new RuntimeException(e);
        }
    }

    /** Logs fields named "<kind>:<name>": a float, an int, a boolean, a vector or any object. */
    static void logFields(int about, Object on, String[] names){
        List<Object> out = new ArrayList<>();
        out.add(FIELDS);
        out.add(about);
        for(String name : names){
            Object v = get(on, name.substring(2));
            switch(name.charAt(0)){
                case 'v' -> {
                    out.add(v == null ? (Object)(-1) : ((Vec2)v).x);
                    out.add(v == null ? (Object)(-1) : ((Vec2)v).y);
                }
                case 'o' -> out.add(code(v));
                default -> out.add(v);
            }
        }
        log.row(out.toArray());
    }

    static final String[] baseFields = {"o:target", "o:bomberTarget", "f:noTargetTime", "b:turningAway", "o:fallback"};

    static final String[][] ais = {
        {"AssemblerAI", "v:targetPos", "f:targetAngle"},
        {"BoostAI"},
        {"BuilderAI", "o:assistFollowing", "o:following", "o:enemy", "o:lastPlan", "f:fleeRange", "f:rebuildPeriod", "b:alwaysFlee", "b:onlyAssist", "b:found", "f:retreatTimer"},
        {"CargoAI", "o:unloadTarget", "o:itemTarget", "f:noDestTimer", "i:targetIndex"},
        {"CommandAI", "v:targetPos", "o:targetBuild", "o:attackTarget", "o:group", "i:groupIndex", "b:stopAtTarget", "b:stopWhenInRange", "v:lastTargetPos", "b:blockingUnit", "f:timeSpentBlocked", "f:payloadPickupCooldown", "i:transferState", "o:command", "o:commandController", "o:lastCommand"},
        {"DefenderAI"},
        {"FlyingAI"},
        {"FlyingFollowAI", "o:following"},
        {"GroundAI", "f:stuckTime", "f:stuckX", "f:stuckY"},
        {"HugAI"},
        {"LogicAI", "f:controlTimer", "f:targetTimer"},
        {"MinerAI", "b:mining", "o:targetItem", "o:ore"},
        {"MissileAI", "o:shooter"},
        {"PrebuildAI", "o:lastPlan", "o:collectBlock", "b:collectingItems", "b:mining", "o:lastTargetItem", "o:ore"},
        {"RepairAI", "o:avoid", "f:retreatTimer", "o:damagedTarget"},
        {"SuicideAI", "f:stuckTime"},
    };

    static AIController make(String name, Rand rand){
        return switch(name){
            case "AssemblerAI" -> new AssemblerAI();
            case "BoostAI" -> new BoostAI();
            case "BuilderAI" -> {
                BuilderAI ai = rand.random(2) == 0 ? new BuilderAI(true, 200f) : new BuilderAI();
                ai.onlyAssist = rand.random(3) == 0;
                yield ai;
            }
            case "CargoAI" -> new CargoAI();
            case "CommandAI" -> new CommandAI();
            case "DefenderAI" -> new DefenderAI();
            case "FlyingAI" -> new FlyingAI();
            case "FlyingFollowAI" -> new FlyingFollowAI();
            case "GroundAI" -> new GroundAI();
            case "HugAI" -> new HugAI();
            case "LogicAI" -> new LogicAI();
            case "MinerAI" -> new MinerAI();
            case "MissileAI" -> new MissileAI();
            case "PrebuildAI" -> new PrebuildAI();
            case "RepairAI" -> new RepairAI();
            case "SuicideAI" -> new SuicideAI();
            default -> throw new IllegalArgumentException(name);
        };
    }

    static final String[] types = {"dagger", "fortress", "nova", "quasar", "crawler", "atrax", "flare", "horizon", "zenith", "mono", "poly", "mega", "quad", "risso", "retusa", "alpha", "stell", "elude", "avert", "evoke", "disrupt-missile", "scathe-missile"};
    static final String[] typeFlips = {"omniMovement", "rotateMoveFirst", "faceTarget", "circleTarget", "singleTarget", "autoDropBombs", "canBoost", "flying", "targetAir", "targetGround", "targetUnderBlocks", "wobble", "mineWalls", "mineFloor", "boostWhenMining", "boostWhenBuilding", "naval", "autoFindTarget", "allowedInPayloads"};
    static final String[] typeGiven = {"allowLegStep", "legPhysicsLayer", "hovering", "flowfieldPathType", "pathCostId"};
    static final String[] weaponFlips = {"controllable", "aiControllable", "noAttack"};
    static final float[] deltas = {1f, 1f, 0.5f, 1.75f, 3f, 5f};
    static final Team[] teams = {Team.sharded, Team.crux, Team.crux, Team.sharded, Team.derelict};
    static final String[] planned = {"conveyor", "conduit", "junction", "titanium-conveyor", "liquid-router", "cultivator"};

    // The case at hand.
    static int pass;
    static Unit[] units;
    static Building[] builds;
    static PlayerProbe[] players;
    /** What each building's tile had before it. */
    static final Block[] under = new Block[16];

    static int mod(int a, int b){ return Math.floorMod(a, b); }

    static class Indexer extends BlockIndexer{
        Seq<Building> pick(Boolf<Team> of, int ordinal){
            Seq<Building> out = new Seq<>();
            for(int i = 0; i < builds.length; i++){
                if(of.get(builds[i].team) && (i + ordinal + pass) % 3 == 0) out.add(builds[i]);
            }
            return out;
        }

        @Override public Seq<Building> getEnemy(Team team, BlockFlag flag){ return flag == BlockFlag.turret ? turrets(team) : pick(t -> t != team, flag.ordinal()); }
        @Override public Seq<Building> getFlagged(Team team, BlockFlag flag){
            if(flag != BlockFlag.unitCargoUnloadPoint) return pick(t -> t == team, flag.ordinal());
            return pass % 5 == 0 ? new Seq<>() : Seq.with(builds[10], builds[11]);
        }
        Seq<Building> turrets(Team team){
            Seq<Building> out = new Seq<>();
            for(int i = 2; i < 4; i++) if(builds[i].team != team) out.add(builds[i]);
            return out;
        }
        @Override public Seq<Building> getDamaged(Team team){ return pick(t -> t == team, 1); }
        @Override public Building findEnemyTile(Team team, float x, float y, float range, Units.BuildingPriorityf priority, Boolf<Building> pred, Team source){
            Building best = null;
            for(Building b : builds){
                if(b.team == team || !b.within(x, y, range) || !b.isValid() || !pred.get(b)) continue;
                if(best == null || b.dst2(x, y) < best.dst2(x, y)) best = b;
            }
            return best;
        }
        @Override public Seq<Item> getAllPresentOres(){ return Vars.content.items().select(i -> i.id < 7); }
        @Override public boolean hasOre(Item item){ return (item.id + pass) % 2 == 0; }
        @Override public boolean hasWallOre(Item item){ return (item.id + pass) % 3 == 0; }
        @Override public Tile findClosestOre(float x, float y, Item item){ return (item.id + pass) % 4 == 0 ? null : Vars.world.tile(mod((int)(x / 8f) + pass, size), mod((int)(y / 8f) + item.id, size)); }
        @Override public Tile findClosestWallOre(float x, float y, Item item){ return (item.id + pass) % 5 == 0 ? null : Vars.world.tile(mod((int)(x / 8f) - pass, size), mod((int)(y / 8f) - item.id, size)); }
    }

    static class Field2 extends Pathfinder.Flowfield{
        int salt;
        @Override protected void getPositions(IntSeq out){}
        @Override public Tile getNextTile(Tile from, int avoidance){
            log.row(CALL, 30, salt, avoidance == 0 ? 0 : 1);
            Point2 p = Geometry.d8[mod(from.x * 3 + from.y * 5 + pass + (avoidance == 0 ? 0 : 1), 8)];
            Tile to = (from.x + from.y + pass) % 7 == 0 ? null : Vars.world.tile(from.x + p.x, from.y + p.y);
            return to == null ? from : to;
        }
    }

    static class Finder extends Pathfinder{
        @Override public Flowfield getField(Team team, int cost, int type){
            Field2 out = new Field2();
            out.salt = team.id * 100 + cost * 10 + type;
            return out;
        }
    }

    static class Control extends ControlPathfinder{
        @Override public PathfindResult getPathPosition(Unit unit, Vec2 to, Vec2 main){
            log.row(CALL, 31, to.x, to.y, main.x, main.y);
            PathfindResult out = new PathfindResult();
            out.unreachable = pass == 3;
            out.move = pass % 4 != 0;
            out.next = pass % 3 == 0 ? null : Vars.world.tile(mod(unit.tileX() + 1, size), mod(unit.tileY(), size));
            if(pass % 2 == 0){
                out.dest.set(to);
            }else{
                out.dest.set((unit.tileX() + (pass % 5 == 0 ? 0 : 1)) * 8f, unit.tileY() * 8f);
            }
            return out;
        }
    }

    static class Spawner extends WaveSpawner{
        @Override public Seq<Tile> getSpawns(){
            return pass % 4 == 0 ? new Seq<>() : Seq.with(Vars.world.tile(5, 5), Vars.world.tile(30, 20));
        }
    }

    static class Group extends UnitGroup{
        @Override public void updateRaycast(int index, Vec2 dest){ log.row(CALL, 32, index, dest.x, dest.y); }
    }

    static Tile at(Rand rand){
        int x = rand.random(size - 1), y = rand.random(size - 1);
        return Vars.world.tile(x, y);
    }

    static void makeWorld(){
        Rand rand = new Rand(seed);
        Tiles tiles = Vars.world.resize(size, size);
        for(int y = 0; y < size; y++){
            for(int x = 0; x < size; x++){
                tiles.set(x, y, new Tile(x, y, Blocks.stone, Blocks.air, rand.random(9) == 0 ? Blocks.stoneWall : Blocks.air));
            }
        }
        Vars.indexer = new Indexer();
        Vars.pathfinder = new Finder();
        Vars.controlPath = new Control();
        Vars.spawner = new Spawner();
        // as World.endMapLoad does: a unit that moved since the tree was built is found by the part of it that holds it
        Groups.resize(-Vars.finalWorldBounds, -Vars.finalWorldBounds, size * 8 + Vars.finalWorldBounds * 2, size * 8 + Vars.finalWorldBounds * 2);
        // isNearObstacle's map: every tile is open to every path cost, or there is no map, where it answers true
        set(Vars.pathfinder, "tiles", new int[size * size]);
    }

    static void obstacles(boolean near){
        try{
            field(Pathfinder.class, "wwidth").setInt(null, near ? 0 : size);
            field(Pathfinder.class, "wheight").setInt(null, near ? 0 : size);
        }catch(IllegalAccessException e){
            throw new RuntimeException(e);
        }
    }

    static final String[] blocks = {"core-shard", "core-shard", "duo", "duo", "copper-wall", "conveyor", "combustion-generator", "silicon-smelter", "conduit", "build1", "unit-cargo-unload-point", "unit-cargo-unload-point", "battery", "additive-reconstructor"};

    static void makeBuilds(Rand rand, Team own){
        builds = new Building[blocks.length];
        for(int i = 0; i < blocks.length; i++){
            Block block = Vars.content.block(blocks[i]);
            Building b = i < 2 ? new CoreProbe((CoreBlock)block) : i < 4 ? new TurretProbe((ItemTurret)block) : i == 9 ? new ConstructProbe((ConstructBlock)block) : i == 10 || i == 11 ? new PointProbe((UnitCargoUnloadPoint)block) : new BlockProbe();
            B s = ((BuildProbe)b).b();
            s.index = i;
            Tile tile;
            do{
                tile = at(rand);
            }while(tile.build != null);
            b.block = block;
            b.tile = tile;
            b.team = i == 0 ? Team.sharded : i == 1 ? Team.crux : i == 10 || i == 11 ? own : rand.random(1) == 0 ? Team.sharded : Team.crux;
            b.set(tile.worldx() + block.offset, tile.worldy() + block.offset);
            b.maxHealth = b.health = rand.random(50f, 900f);
            b.id = 500 + i;
            s.range = rand.random(60f, 200f);
            s.dps = rand.random(30f);
            if(i < 2 || i == 6 || i == 7) b.items = new ItemModule();
            if(b instanceof ConstructBlock.ConstructBuild c){
                c.current = Blocks.conveyor;
                c.buildCost = rand.random(10f, 400f);
            }
            tile.build = b;
            under[i] = tile.block();
            set(tile, "block", block);
            builds[i] = b;
        }
    }

    static void clearBuilds(){
        for(int i = 0; i < builds.length; i++){
            builds[i].tile.build = null;
            set(builds[i].tile, "block", under[i]);
        }
    }

    static Unit makeUnit(int kind){
        return switch(kind){
            case 1 -> new MechProbe();
            case 2 -> new TimedProbe();
            case 3 -> new TetherProbe();
            case 4 -> new WaterProbe();
            default -> new PlainProbe();
        };
    }

    static void setupUnit(Unit unit, int index, UnitType type, Team team, Rand rand){
        ((UnitProbe)unit).s().index = index;
        unit.id = 1000 + index;
        unit.type = type;
        unit.team = team;
        unit.hitSize = type.hitSize;
        unit.maxHealth = rand.random(20f, 2000f);
        unit.health = unit.maxHealth;
        unit.setupWeapons(type);
        unit.set(rand.random(size * 8f), rand.random(size * 8f));
        unit.rotation = rand.random(360f);
        unit.elevation = rand.random(1);
        Groups.unit.add(unit);
    }

    static void rules(Rand rand){
        Rules rules = new Rules();
        rules.waves = rand.random(1) == 0;
        rules.randomWaveAI = rand.random(2) == 0;
        rules.pvp = rand.random(5) == 0;
        rules.dropZoneRadius = rand.random(20f, 120f);
        rules.infiniteResources = rand.random(1) == 0;
        rules.buildCostMultiplier = rand.random(0.5f, 2f);
        rules.unitCap = rand.random(20);
        Rules.TeamRule crux = rules.teams.get(Team.crux);
        crux.prebuildAi = rand.random(3) == 0;
        crux.buildAi = rand.random(3) == 0;
        crux.rtsAi = rand.random(3) == 0;
        Vars.state.rules = rules;
        Vars.state.wave = rand.random(1, 30);
        Vars.state.teams = new Teams();
    }

    /** Flips some of an object's boolean fields; the same call undoes it. */
    static void flip(Object on, List<String> names){
        for(String name : names) set(on, name, !(Boolean)get(on, name));
    }

    static List<String> choose(Rand rand, String[] from, int odds){
        List<String> out = new ArrayList<>();
        for(String name : from) if(rand.random(odds) == 0) out.add(name);
        return out;
    }

    static Teamc someone(Rand rand){
        int i = rand.random(1, units.length + builds.length - 1);
        return i < units.length ? units[i] : builds[i - units.length];
    }

    static void delta(Rand rand, float scale){
        float delta = deltas[rand.random(deltas.length - 1)] * scale;
        Time.setDeltaProvider(() -> delta);
        Time.update();
    }

    /** The world's changes in one tick. */
    static void step(Rand rand){
        delta(rand, 1f);
        pass = rand.random(11);
        Unit unit = units[0];
        for(Building b : builds){
            B s = ((BuildProbe)b).b();
            if(rand.random(5) != 0) continue;
            s.valid = rand.random(6) != 0;
            s.status = BlockStatus.values()[rand.random(3)];
            s.accept = rand.random(3) == 0 ? 0 : rand.random(1, 40);
            s.pick = rand.random(1) == 0;
            s.select = rand.random(1) == 0;
            s.acceptPay = rand.random(1) == 0;
            s.packed = rand.random(7) == 0;
            s.edge = rand.random(2) == 0 ? null : at(rand);
            s.payload = rand.random(1) == 0 ? null : new UnitPayload(units[2]);
            if(b.items != null) b.items.set(Vars.content.item(rand.random(6)), rand.random(3) == 0 ? 0 : rand.random(400));
        }
        for(int i = 0; i < units.length; i++){
            Unit u = units[i];
            S s = ((UnitProbe)u).s();
            if(i > 0 && rand.random(3) == 0) u.set(unit.x + rand.range(120f), unit.y + rand.range(120f));
            if(rand.random(5) != 0) continue;
            s.pass = rand.random(11);
            s.added = i == 0 || rand.random(8) != 0;
            s.targetable = rand.random(8) != 0;
            s.solid = rand.random(3) == 0;
            s.land = rand.random(1) == 0;
            s.mines = rand.random(8) != 0;
            s.builds = (i == 0 || i > 3) && rand.random(3) != 0;
            s.pick = rand.random(2) != 0;
            s.speed = rand.random(0.2f, 3f);
            s.pref = rand.random(360f);
            s.core = rand.random(4) == 0 ? null : (CoreBuild)builds[0];
            s.enemyCore = rand.random(3) == 0 ? null : (CoreBuild)builds[1];
            s.floor = (Floor)(rand.random(3) == 0 ? Blocks.deepwater : rand.random(3) == 0 ? Blocks.slag : Blocks.stone);
            s.on = rand.random(2) == 0 ? builds[rand.random(builds.length - 1)] : null;
            u.dead = i > 0 && rand.random(9) == 0;
            u.elevation = rand.random(2) * 0.5f;
            u.aimX = rand.random(size * 8f);
            u.aimY = rand.random(size * 8f);
            if(rand.random(2) == 0) u.rotation = rand.random(360f);
            float vx = rand.range(2f), vy = rand.range(2f);
            if(rand.random(1) == 0) u.vel.set(vx, vy); else u.vel.setZero();
        }
        int where = rand.random(11);
        if(where == 0){
            float x = rand.random(size * 8f), y = rand.random(size * 8f);
            unit.set(x, y);
        }else if(where < 3){
            Building b = builds[rand.random(builds.length - 1)];
            float dx = rand.range(60f), dy = rand.range(60f);
            unit.set(b.x + dx, b.y + dy);
        }
        if(where == 3){
            // right on top of someone
            Teamc on = someone(rand);
            unit.set(on.x(), on.y());
        }
        for(PlayerProbe p : players){
            if(rand.random(5) != 0) continue;
            p.gone = rand.random(3) == 0;
            float x = rand.random(size * 8f), y = rand.random(size * 8f);
            p.set(x, y);
        }
        // back onto the map
        unit.set(Mathf.clamp(unit.x, 0f, size * 8f - 8f), Mathf.clamp(unit.y, 0f, size * 8f - 8f));
        if(rand.random(9) == 0){
            unit.stack.item = Vars.content.item(rand.random(6));
            unit.stack.amount = rand.random(2) == 0 ? 0 : rand.random(1, 60);
        }
        if(rand.random(7) == 0) unit.mineTile = rand.random(1) == 0 ? null : at(rand);
        if(unit instanceof BuildingTetherPayloadUnit t && rand.random(9) == 0){
            if(t.payloads.size < 3) t.payloads.add(rand.random(3) == 0 ? new BuildPayload(builds[4]) : new UnitPayload(units[1]));
        }
        for(WeaponMount m : unit.mounts) if(rand.random(9) == 0) m.rotation = rand.range(90f);
        if(rand.random(19) == 0) for(int i = 1; i < units.length; i++) units[i].dead = true;
        Unit builder = units[4 + rand.random(1)];
        if(rand.random(9) == 0 && builder.plans.size < 3){
            // someone else's plan: the block being built, or anywhere
            Tile tile = rand.random(1) == 0 ? builds[9].tile : at(rand);
            builder.plans.addLast(new BuildPlan(tile.x, tile.y, 0, Blocks.conveyor));
        }
        obstacles(rand.random(2) == 0);
        Vars.state.teams.updateTeamStats();
        // the tree nearbyCheck searches, and how far each unit moved, for Predict
        Groups.unit.updatePhysics();
    }

    static UnitCommand command(Rand rand){ return Vars.content.unitCommands().get(rand.random(Vars.content.unitCommands().size - 1)); }

    static void stance(Rand rand, CommandAI ai){
        UnitStance stance = Vars.content.unitStances().get(rand.random(12));
        ai.setStance(stance, rand.random(2) != 0);
    }

    /** What a player, a processor or the rest of the game does to this controller, now and then. */
    static void poke(Rand rand, AIController ai, CommandAI parent){
        Unit unit = units[0];
        arc.struct.Queue<BlockPlan> plans = unit.team.data().plans;
        if(parent != null && rand.random(5) == 0) stance(rand, parent);
        if(parent != null && rand.random(7) == 0) parent.commandTarget(someone(rand));
        // what no controller here calls, or only at times that seldom come
        int extra = rand.random(29);
        Teamc other = someone(rand);
        float length = rand.random(100f);
        switch(extra){
            case 0 -> ai.faceMovement();
            case 1 -> ai.stopShooting();
            case 2 -> ai.moveTo(other, length, 50f, length > 50f, new Vec2(3f, length), length > 30f);
            case 3 -> ai.circle(other, length, 1.5f);
            case 4 -> ai.circle(null, length);
            case 5 -> ai.moveTo(null, length);
            case 6, 7 -> set(ai, "noTargetTime", 299f);
            case 8 -> set(ai, "target", null);
            case 9, 10, 11 -> {
                // an attack run, near another unit or not
                Unit on = units[rand.random(1, 5)];
                float dx = rand.range(50f), dy = rand.range(50f);
                unit.set(on.x + dx, on.y + dy);
                set(ai, "target", on);
                set(ai, "turningAway", rand.random(1) == 0);
                ai.circleAttack(length);
            }
            case 12 -> {
                for(Building b : builds) ((BuildProbe)b).b().status = BlockStatus.noInput;
            }
            default -> {}
        }
        if(ai instanceof GroundAI a && rand.random(9) == 0){
            // about to count as stuck, with another next to it
            set(a, "stuckX", unit.x);
            set(a, "stuckY", unit.y);
            set(a, "stuckTime", Math.max(1f, 24f / unit.type.speed) - 0.25f);
            units[1].set(unit.x + 5f, unit.y);
            Vars.state.teams.updateTeamStats();
        }
        if(ai instanceof DefenderAI && rand.random(3) == 0) ((UnitProbe)unit).s().core = null;
        if(ai instanceof FlyingAI && rand.random(3) == 0){
            for(Building b : builds) ((BuildProbe)b).b().status = BlockStatus.noInput;
            float dx = rand.range(30f);
            unit.set(units[1].x + dx, units[1].y);
        }
        if(ai instanceof MinerAI && rand.random(3) == 0 && get(ai, "ore") != null){
            Tile ore = (Tile)get(ai, "ore");
            unit.set(ore.worldx(), ore.worldy());
        }
        if(ai instanceof RepairAI a){
            if(rand.random(7) == 0) set(a, "retreatTimer", 200f);
        }else if(ai instanceof AssemblerAI a && rand.random(9) == 0){
            float x = unit.x + rand.range(20f), y = unit.y + rand.range(20f);
            a.targetPos.set(x, y);
            a.targetAngle = rand.random(360f);
        }else if(ai instanceof MissileAI a){
            if(rand.random(9) == 0) a.shooter = rand.random(2) == 0 ? null : units[rand.random(1, 5)];
            if(unit instanceof TimedKillUnit t) t.time = rand.random(90f);
        }else if(ai instanceof BuilderAI || ai instanceof PrebuildAI){
            if(rand.random(3) == 0 && plans.size < 6){
                boolean there = rand.random(5) == 0;
                Tile tile = there ? builds[5].tile : at(rand);
                int rotation = rand.random(3);
                plans.addLast(new BlockPlan(tile.x, tile.y, (short)rotation, Vars.content.block(planned[there ? 0 : rand.random(planned.length - 1)]), null));
            }
            if(rand.random(9) == 0) PrebuildAI.sortPlans(plans);
            if(rand.random(9) == 0){
                Tile tile = at(rand);
                unit.plans.addLast(rand.random(2) == 0 ? new BuildPlan(tile.x, tile.y) : new BuildPlan(tile.x, tile.y, 1, Blocks.conduit));
            }
            if(rand.random(9) == 0 && unit.plans.size > 0) unit.plans.removeFirst();
            if(unit.plans.size > 0 && rand.random(5) == 0) units[5].plans.addFirst(new BuildPlan(unit.plans.first().x, unit.plans.first().y));
            if(unit.plans.size > 0 && rand.random(3) == 0){
                // the team's own plans in the same place, and beside it
                BuildPlan at = unit.plans.first();
                plans.addLast(new BlockPlan(at.x + 1, at.y, (short)0, Blocks.conduit, null));
                plans.addLast(new BlockPlan(at.x, at.y, (short)0, Blocks.conduit, null));
            }
            if(ai instanceof PrebuildAI a){
                if(rand.random(5) == 0) for(int i = 0; i < 7; i++) builds[0].items.set(Vars.content.item(i), 0);
                if(rand.random(9) == 0){
                    set(a, "collectingItems", true);
                    set(a, "mining", rand.random(3) != 0);
                    set(a, "collectBlock", Vars.content.block(planned[rand.random(planned.length - 1)]));
                }
            }
            if(ai instanceof BuilderAI a){
                if(rand.random(9) == 0) a.assistFollowing = units[5];
                if(rand.random(9) == 0) a.following = units[5];
                if(a.lastPlan != null && rand.random(9) == 0) a.lastPlan.removed = true;
            }
        }else if(ai instanceof CargoAI){
            Building loader = ((BuildingTetherPayloadUnit)unit).building;
            int where = rand.random(5);
            float dx = rand.range(12f), dy = rand.range(12f);
            if(where < 2) unit.set(loader.x + dx, loader.y + dy);
            if(where == 2 || where == 3) unit.set(builds[8 + where].x + dx, builds[8 + where].y + dy);
            if(rand.random(2) == 0) loader.items.set(Vars.content.item(rand.random(2)), rand.random(50));
            if(rand.random(9) == 0) set(ai, "noDestTimer", 179f);
            for(int i = 10; i < 12; i++){
                UnitCargoUnloadPoint.UnitCargoUnloadPointBuild p = (UnitCargoUnloadPoint.UnitCargoUnloadPointBuild)builds[i];
                if(rand.random(9) == 0) p.item = Vars.content.item(rand.random(2));
                if(rand.random(9) == 0) p.stale = rand.random(1) == 0;
            }
        }else if(ai instanceof LogicAI a){
            if(rand.random(3) == 0){
                a.control = LUnitControl.all[rand.random(LUnitControl.all.length - 1)];
                // mostly the ones that move
                if(rand.random(2) != 0) a.control = LUnitControl.all[rand.random(6)];
                a.moveX = rand.random(size * 8f);
                a.moveY = rand.random(size * 8f);
                a.moveRad = rand.random(80f);
                a.boost = rand.random(1) == 0;
                a.shoot = rand.random(1) == 0;
                a.aimControl = rand.random(1) == 0 ? LUnitControl.target : rand.random(1) == 0 ? LUnitControl.targetp : LUnitControl.stop;
                a.mainTarget = rand.random(3) == 0 ? null : someone(rand);
                float x = rand.random(size * 8f), y = rand.random(size * 8f);
                a.posTarget.set(x, y);
                a.controller = rand.random(7) == 0 ? null : builds[4];
                a.controlTimer = rand.random(7) == 0 ? 0f : 600f;
            }
            log.row(CALL, 40, a.checkTargetTimer(builds[rand.random(3)]));
        }else if(ai instanceof CommandAI a){
            int what = rand.random(35);
            float x = unit.x + rand.range(90f), y = unit.y + rand.range(90f);
            Vec2 pos = new Vec2(x, y);
            switch(what){
                case 0 -> a.command(command(rand));
                case 1 -> a.command = command(rand);
                case 2 -> a.commandPosition(pos);
                case 3 -> a.commandPosition(pos, rand.random(1) == 0);
                case 4 -> a.commandTarget(someone(rand));
                case 5 -> a.commandTarget(someone(rand), rand.random(1) == 0);
                case 6 -> a.commandQueue(pos);
                case 7 -> a.commandQueue(someone(rand));
                case 8, 9, 10 -> stance(rand, a);
                case 11 -> { if(rand.random(3) == 0) a.clearCommands(); }
                case 12 -> {
                    Group group = new Group();
                    group.units.add(units[1], units[0]);
                    group.positions = new float[]{4f, 5f, rand.range(30f), rand.range(30f)};
                    group.valid = rand.random(3) != 0;
                    a.group = group;
                    a.groupIndex = 1;
                }
                case 13, 14 -> {
                    Bullet bullet = Bullet.create();
                    bullet.owner = (Entityc)someone(rand);
                    a.hit(bullet);
                }
                case 15 -> set(a, "blockingUnit", true);
                case 16 -> a.targetPos = null;
                case 17 -> a.command = null;
                case 18 -> {
                    set(a, "timeSpentBlocked", 599f);
                    set(a, "blockingUnit", true);
                }
                case 19 -> a.commandPosition(null);
                // the payload commands
                case 20, 21, 22, 23 -> {
                    a.command = Vars.content.unitCommands().get(rand.random(5, 9));
                    Building to = builds[rand.random(builds.length - 1)];
                    a.commandPosition(new Vec2(to.x, to.y));
                }
                // to a building that takes units
                case 24, 25 -> {
                    a.command = rand.random(1) == 0 ? UnitCommand.enterPayloadCommand : UnitCommand.moveCommand;
                    a.commandPosition(new Vec2(builds[13].x, builds[13].y));
                }
                case 28 -> a.setupLastPos();
                case 29 -> a.removed(unit);
                // others going to the same place, side by side
                case 32, 33, 34 -> {
                    if(a.targetPos != null) for(int i = 2; i < 6; i += 3){
                        float dx = rand.range(12f), dy = rand.range(12f);
                        units[i].set(unit.x + dx, unit.y + dy);
                        ((CommandAI)units[i].controller()).targetPos = a.targetPos.cpy();
                    }
                    Vars.state.teams.updateTeamStats();
                }
                // a building's payload, from above it
                case 35 -> {
                    Building from = builds[rand.random(builds.length - 1)];
                    ((BuildProbe)from).b().payload = new UnitPayload(units[2]);
                    a.command = UnitCommand.loadBlocksCommand;
                    a.commandPosition(new Vec2(from.x, from.y));
                    unit.set(from.x, from.y);
                }
                // others to pick up, right here
                case 30, 31 -> {
                    a.command = UnitCommand.loadUnitsCommand;
                    a.commandPosition(new Vec2(unit.x, unit.y));
                    for(int i = 1; i < 5; i++) units[i].set(unit.x + i, unit.y);
                    Vars.state.teams.updateTeamStats();
                }
                case 26, 27 -> {
                    if(a.targetPos != null) unit.set(a.targetPos.x, a.targetPos.y);
                }
                default -> {}
            }
        }
    }

    static void logUnit(Unit unit){
        log.row(UNIT, unit.x, unit.y, unit.rotation, unit.vel.x, unit.vel.y, unit.elevation, unit.isShooting, unit.aimX, unit.aimY,
            unit.hasTarget, unit.stack.item.id, unit.stack.amount, code(unit.mineTile), unit.updateBuilding, unit.plans.size,
            unit.plans.size == 0 ? -1 : unit.plans.first().x, unit instanceof Payloadc p ? p.payloads().size : 0);
        for(WeaponMount m : unit.mounts) log.row(MOUNT, m.shoot, m.rotate, m.aimX, m.aimY, code(m.target));
    }

    static String controllers() throws Exception{
        makeWorld();
        List<String> cases = new ArrayList<>(), names = new ArrayList<>();
        int number = 0;
        for(String[] entry : ais){
            String[] own = Arrays.copyOfRange(entry, 1, entry.length);
            StringJoiner join = new StringJoiner(", ", "[", "]");
            for(String f : own) join.add(quote(f));
            names.add(quote(entry[0]) + ": " + join);
            int count = entry[0].equals("CommandAI") ? 100 : entry[0].equals("BuilderAI") || entry[0].equals("LogicAI") || entry[0].equals("PrebuildAI") || entry[0].equals("CargoAI") ? 30 : 18;
            for(int i = 0; i < count; i++) cases.add(controller(entry[0], own, seed + number++));
        }
        StringJoiner base = new StringJoiner(", ", "[", "]");
        for(String f : baseFields) base.add(quote(f));
        // what UnitType.init reads off a unit's entity class, which the spec sets on its own types
        StringJoiner given = new StringJoiner(",\n", "{", "}");
        for(String name : types){
            UnitType type = Vars.content.unit(name);
            StringJoiner fields = new StringJoiner(", ", "{", "}");
            for(String f : typeFlips) fields.add(quote(f) + ": " + get(type, f));
            for(String f : typeGiven) fields.add(quote(f) + ": " + get(type, f));
            StringJoiner commands = new StringJoiner(", ", "[", "]");
            for(UnitCommand c : type.commands) commands.add(Integer.toString(c.id));
            fields.add("\"commands\": " + commands);
            given.add(quote(name) + ": " + fields);
        }
        return "{\"ticks\": " + ticks + ",\n\"types\": " + given + ",\n\"size\": " + size + ", \"seed\": " + seed + ",\n\"base\": " + base + ",\n\"fields\": {" + String.join(",\n", names) + "},\n\"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    static String controller(String name, String[] own, int caseSeed){
        Rand rand = new Rand(caseSeed);
        log = new Log();
        Time.clear();
        Time.setInternalTime(1000);
        Time.time = 1000f;
        pass = 0;
        rules(rand);
        Team team = teams[rand.random(teams.length - 1)];
        makeBuilds(rand, team);

        UnitType type = Vars.content.unit(types[rand.random(types.length - 1)]);
        int kind = name.equals("CargoAI") || name.equals("CommandAI") && caseSeed % 2 == 0 ? 3 : name.equals("MissileAI") ? 2 : rand.random(3);
        List<String> flips = choose(rand, typeFlips, 4);
        flip(type, flips);
        List<List<String>> weapons = new ArrayList<>();
        for(Weapon w : type.weapons){
            List<String> chosen = choose(rand, weaponFlips, 9);
            flip(w, chosen);
            weapons.add(chosen);
        }

        units = new Unit[6];
        for(int i = 0; i < units.length; i++){
            units[i] = makeUnit(i == 0 ? kind : 0);
            // the last one is an ally that builds
            Team of = i == 0 || i == 5 ? team : teams[rand.random(teams.length - 1)];
            setupUnit(units[i], i, i == 0 ? type : Vars.content.unit(types[rand.random(types.length - 1)]), of, rand);
        }
        players = new PlayerProbe[2];
        for(int i = 0; i < players.length; i++){
            players[i] = new PlayerProbe();
            players[i].of = units[5 - i];
            players[i].team(units[5 - i].team);
            Groups.player.add(players[i]);
        }
        if(units[0] instanceof BuildingTetherPayloadUnit t) t.building = builds[6 + rand.random(1)];
        QuadTree<Building> tree = new QuadTree<>(Vars.world.getQuadBounds(new Rect()));
        for(Building b : builds) if(rand.random(2) == 0) tree.insert(b);
        if(rand.random(3) != 0) team.data().buildingTree = tree;

        // after making the units, whose fields draw from Mathf.rand
        Mathf.rand.setSeed(caseSeed + 1);
        units[1].controller(new GroundAI());
        units[2].controller(new CommandAI());
        units[3].controller(new FlyingFollowAI());
        units[4].controller(new GroundAI());
        units[5].controller(new CommandAI());

        AIController ai = make(name, rand);
        CommandAI parent = null;
        if(!name.equals("CommandAI") && rand.random(1) == 0){
            parent = new CommandAI();
            units[0].controller(parent);
            ai.unit(units[0]);
        }else{
            units[0].controller(ai);
        }

        for(int tick = 0; tick < ticks; tick++){
            try{
                step(rand);
                poke(rand, ai, parent);
                ai.updateUnit();
            }catch(Throwable t){
                throw new RuntimeException(name + " " + caseSeed + " (" + type.name + ", " + kind + ") tick " + tick, t);
            }
            logUnit(units[0]);
            logFields(0, ai, baseFields);
            logFields(1, ai, own);
            if(ai instanceof CommandAI a) log.row(FIELDS, 2, a.commandQueue.size, a.unreachableBuildings.size, bitsOf(a.stances));
            if(ai instanceof CommandAI a) log.row(FIELDS, 3, a.currentCommand().id, a.isLogicControllable(), a.keepState(), a.hasStance(UnitStance.patrol));
            if(ai instanceof AssemblerAI a) log.row(FIELDS, 4, a.inPosition());
            if(units[1].controller() instanceof GroundAI a) log.row(OTHER, (Float)get(a, "stuckTime"), (Float)get(a, "stuckX"));
            if(units[2].controller() instanceof CommandAI a) log.row(OTHER, code(a.targetPos), code(a.attackTarget));
            log.row(OTHER, unitPlans(), units[0].team.data().plans.size);
        }
        log.row(DRAWS, Mathf.rand.nextInt(), rand.nextInt());

        flip(type, flips);
        for(int i = 0; i < weapons.size(); i++) flip(type.weapons.get(i), weapons.get(i));
        for(Unit u : units) Groups.unit.remove(u);
        for(PlayerProbe p : players) Groups.player.remove(p);
        clearBuilds();
        Time.clear();
        return "{\"ai\": " + quote(name) + ", \"seed\": " + caseSeed + ", \"type\": " + quote(type.name) + ", \"log\": " + log.json() + "}";
    }

    static int unitPlans(){ return units[5].plans.size; }

    static int bitsOf(Bits b){
        int out = 0;
        for(int i = 0; i < 30; i++) if(b.get(i)) out |= 1 << i;
        return out;
    }

    /** RtsAI, over a team of ten that take its commands. */
    static String rts() throws Exception{
        makeWorld();
        List<String> cases = new ArrayList<>();
        for(int number = 0; number < 40; number++){
            int caseSeed = seed + 5000 + number;
            Rand rand = new Rand(caseSeed);
            log = new Log();
            Time.clear();
            Time.setInternalTime(1000);
            Time.time = 1000f;
            pass = 0;
            rules(rand);
            makeBuilds(rand, Team.crux);
            Rules.TeamRule rule = Vars.state.rules.teams.get(Team.crux);
            rule.rtsAi = true;
            rule.rtsMinSquad = rand.random(1, 4);
            rule.rtsMaxSquad = rand.random(3, 12);
            rule.rtsMinWeight = rand.random(2f);
            boolean naval = rand.random(4) == 0;
            List<String> noGround = choose(rand, types, 3);
            for(String name : noGround) flip(Vars.content.unit(name), List.of("targetGround"));
            units = new Unit[14];
            for(int i = 0; i < units.length; i++){
                units[i] = makeUnit(naval && i < 10 ? 4 : 0);
                setupUnit(units[i], i, Vars.content.unit(types[rand.random(types.length - 1)]), i < 10 ? Team.crux : Team.sharded, rand);
            }
            Mathf.rand.setSeed(caseSeed + 1);
            for(Unit u : units){
                CommandAI ai = new CommandAI();
                u.controller(ai);
            }
            TeamData data = Team.crux.data();
            RtsAI ai = new RtsAI(data);
            data.rtsAi = ai;
            for(int tick = 0; tick < 50; tick++){
                delta(rand, 20f);
                pass = rand.random(11);
                for(int i = 0; i < units.length; i++){
                    Unit u = units[i];
                    if(rand.random(6) == 0){
                        float x = rand.random(size * 8f), y = rand.random(size * 8f);
                        u.set(x, y);
                    }else if(i > 0 && rand.random(6) == 0){
                        float dx = rand.range(30f), dy = rand.range(30f);
                        u.set(units[i - 1].x + dx, units[i - 1].y + dy);
                    }
                    ((UnitProbe)u).s().pass = rand.random(11);
                    CommandAI c = (CommandAI)u.controller();
                    if(rand.random(2) == 0) c.clearCommands();
                    if(rand.random(9) == 0) c.unreachableBuildings.add(builds[rand.random(builds.length - 1)].pos());
                    if(rand.random(12) == 0) u.flag = 0;
                    set(c, "target", rand.random(9) == 0 ? someone(rand) : null);
                }
                if(rand.random(4) == 0) Events.fire(new BuildDamageEvent().set(builds[rand.random(builds.length - 1)], null));
                Vars.state.teams.updateTeamStats();
                Groups.unit.updatePhysics();
                ai.update();
                for(Unit u : units){
                    CommandAI c = (CommandAI)u.controller();
                    log.row(OTHER, u.flag, c.targetPos == null ? (Object)(-1) : c.targetPos.x, code(c.attackTarget), (Boolean)get(c, "stopAtTarget"), (Boolean)get(c, "stopWhenInRange"));
                }
            }
            log.row(DRAWS, Mathf.rand.nextInt(), rand.nextInt());
            for(Unit u : units) Groups.unit.remove(u);
            for(String name : noGround) flip(Vars.content.unit(name), List.of("targetGround"));
            clearBuilds();
            Time.clear();
            cases.add("{\"seed\": " + caseSeed + ", \"log\": " + log.json() + "}");
        }
        return "{\"ticks\": 50, \"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    /** A tile that says when it is told to go. */
    static class TileProbe extends Tile{
        TileProbe(Tile of){ super(of.x, of.y, of.floor(), of.overlay(), Blocks.air); }
        @Override public void remove(){ log.row(CALL, 16, pos()); }
    }

    /** A core's unit that others dock to. */
    static class DockType extends UnitType{
        DockType(){
            super("rodustry-dock");
            coreUnitDock = true;
            flying = true;
            constructor = PlainProbe::new;
            itemCapacity = 30;
        }

        @Override public Unit create(Team team){
            // whose fields draw from Mathf.rand
            long first = Mathf.rand.getState(0), second = Mathf.rand.getState(1);
            PlainProbe unit = new PlainProbe();
            Mathf.rand.setState(first, second);
            unit.s().index = 90;
            unit.type = this;
            unit.team = team;
            unit.hitSize = 12f;
            return unit;
        }
    }

    static final String[] pings = {null, "", "here", "x".repeat(41), "y".repeat(39) + "\uD83D\uDE00z"};
    static final int remoteTicks = 60;
    // commandUnits, transferInventory, requestUnitPayload and requestBuildPayload, which do most
    static final int[] often = {14, 21, 23, 24};

    /** InputHandler's remote methods, called through Call on units, buildings and players in every state. */
    static String remotes() throws Exception{
        makeWorld();
        // effects show, in a game that isn't headless, wherever they are
        Field unsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafe.setAccessible(true);
        Vars.renderer = (Renderer)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(Renderer.class);
        Vars.renderer.enableEffects = true;
        Vars.headless = false;
        Core.camera = new arc.graphics.Camera();
        Core.camera.width = Core.camera.height = 100000f;
        // a formation is done when it is asked for
        Vars.mainExecutor = new java.util.concurrent.AbstractExecutorService(){
            @Override public void execute(Runnable r){ r.run(); }
            @Override public void shutdown(){}
            @Override public List<Runnable> shutdownNow(){ return List.of(); }
            @Override public boolean isShutdown(){ return false; }
            @Override public boolean isTerminated(){ return false; }
            @Override public boolean awaitTermination(long time, java.util.concurrent.TimeUnit unit){ return true; }
        };
        CoreBlock shard = (CoreBlock)Blocks.coreShard;
        UnitType alpha = shard.unitType, dock = new DockType();
        ObjectMap<?, ?> queued = (ObjectMap<?, ?>)field(mindustry.input.InputHandler.class, "queuedCommands").get(null);

        Events.on(BuildingCommandEvent.class, e -> log.row(EVENT, 1, code(e.player), code(e.building), e.position.x));
        Events.on(WithdrawEvent.class, e -> log.row(EVENT, 2, code(e.tile), code(e.player), e.item.id, e.amount));
        Events.on(DepositEvent.class, e -> log.row(EVENT, 3, code(e.tile), code(e.player), e.item.id, e.amount));
        Events.on(ConfigEvent.class, e -> log.row(EVENT, 4, code(e.tile), code(e.player), e.value == null ? -1 : (Integer)e.value));
        Events.on(TapEvent.class, e -> log.row(EVENT, 5, code(e.player), code(e.tile)));
        Events.on(UnitControlEvent.class, e -> log.row(EVENT, 6, code(e.player), code(e.unit)));
        Events.on(BuildRotateEvent.class, e -> log.row(EVENT, 7, code(e.build), code(e.unit), e.previous));
        Events.run(Trigger.unitCommandAttack, () -> log.row(EVENT, 8));
        Events.run(Trigger.unitCommandPosition, () -> log.row(EVENT, 9));

        // the admins of a hosted game, who refuse some of what players do
        Net quiet = Vars.net;
        Vars.netServer = (NetServer)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(NetServer.class);
        Administration admins = new Administration();
        set(Vars.netServer, "admins", admins);
        admins.actionFilters.clear();
        admins.addActionFilter(a -> {
            log.row(HOST, 1, code(a.player), a.type.ordinal(), code(a.tile), a.rotation, a.config == null ? -1 : (Integer)a.config, code(a.item), a.itemAmount, code(a.unit),
                a.payload == null ? -1 : a.payload instanceof UnitPayload p ? code(p.unit) : code(((BuildPayload)a.payload).build),
                hash(a.plans), hash(a.unitIDs), code(a.unitCommand), hash(a.buildingPositions), a.pingText == null ? -1 : a.pingText.length(), a.pingX, a.pingY);
            return (pass + a.type.ordinal()) % 3 != 0;
        });

        List<String> cases = new ArrayList<>();
        for(int number = 0; number < 112; number++){
            int caseSeed = seed + 9000 + number;
            Rand rand = new Rand(caseSeed);
            log = new Log();
            Time.clear();
            Time.setInternalTime(1000);
            Time.time = 1000f;
            pass = 0;
            queued.clear();
            rules(rand);
            Vars.state.rules.onlyDepositCore = rand.random(2) == 0;
            Team team = teams[rand.random(teams.length - 1)];
            makeBuilds(rand, team);
            Tile[] real = new Tile[builds.length];
            // a new tile wakes its neighbors, which isn't the case's doing
            Log kept = log;
            log = new Log();
            for(int i = 0; i < builds.length; i++){
                real[i] = builds[i].tile;
                builds[i].tile = new TileProbe(real[i]);
            }
            log = kept;
            // and tells the pathfinder, whose tiles stay empty here as in the controllers' cases
            set(Vars.pathfinder, "tiles", new int[size * size]);
            builds[6].liquids = new LiquidModule();
            builds[8].liquids = new LiquidModule();
            units = new Unit[6];
            for(int i = 0; i < units.length; i++){
                units[i] = makeUnit(i % 3 == 0 ? 3 * rand.random(1) : 0);
                UnitType type = Vars.content.unit(types[rand.random(types.length - 1)]);
                Team of = rand.random(2) == 0 ? teams[rand.random(teams.length - 1)] : team;
                setupUnit(units[i], i, type, of, rand);
                if(units[i] instanceof BuildingTetherPayloadUnit t) t.building = builds[6];
            }
            players = new PlayerProbe[2];
            for(int i = 0; i < players.length; i++){
                players[i] = new PlayerProbe();
                players[i].index = i;
                players[i].of = units[i * 3];
                players[i].team(units[i * 3].team);
            }
            Vars.player = rand.random(3) == 0 ? null : players[0];
            boolean hosted = number >= 80;
            Vars.net = hosted ? new HostNet() : quiet;
            if(hosted){
                Vars.state.rules.possessionAllowed = rand.random(3) != 0;
                Vars.state.rules.itemDepositCooldown = rand.random(5f);
                for(PlayerProbe p : players) p.itemDepositRate = new HostRate();
                players[1].con = new HostConnection();
                // a used action keeps some of its fields
                arc.util.pooling.Pools.get(PlayerAction.class, PlayerAction::new).clear();
            }
            Mathf.rand.setSeed(caseSeed + 1);
            for(int i = 0; i < units.length; i++){
                boolean played = rand.random(1) == 0, ground = rand.random(4) == 0;
                units[i].controller(i == 4 && played ? players[1] : ground ? new GroundAI() : new CommandAI());
            }
            shard.unitType = rand.random(1) == 0 ? dock : alpha;

            for(int tick = 0; tick < remoteTicks; tick++){
                int call = -1;
                try{
                    step(rand);
                    Vars.state.set(rand.random(5) == 0 ? GameState.State.paused : GameState.State.playing);
                    for(Unit u : units){
                        if(rand.random(4) != 0) continue;
                        u.spawnedByCore = rand.random(1) == 0;
                        int docked = rand.random(2);
                        u.dockedType = docked == 0 ? null : docked == 1 ? dock : alpha;
                    }
                    if(rand.random(4) == 0){
                        units[3].stack.item = Vars.content.item(rand.random(6));
                        units[3].stack.amount = rand.random(60);
                    }
                    call = rand.random(3) == 0 ? often[rand.random(often.length - 1)] : rand.random(37);
                    try{
                        remote(rand, call, team);
                    }catch(ValidateException e){
                        if(!hosted) throw e;
                        log.row(HOST, 3, code(e.player), e.getMessage().length(), e.getMessage().hashCode());
                    }
                }catch(Throwable t){
                    throw new RuntimeException("remote " + call + " in " + caseSeed + ", tick " + tick, t);
                }
                logState(dock);
            }
            log.row(DRAWS, Mathf.rand.nextInt(), rand.nextInt());

            for(Unit u : units) Groups.unit.remove(u);
            for(int i = 0; i < builds.length; i++) builds[i].tile = real[i];
            clearBuilds();
            Time.clear();
            cases.add("{\"seed\": " + caseSeed + ", \"log\": " + log.json() + "}");
        }
        shard.unitType = alpha;
        Vars.net = quiet;
        return "{\"ticks\": " + remoteTicks + ", \"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    static int hash(int[] values){ return values == null ? -1 : Arrays.hashCode(values); }

    /** A hosted game's network, which sends nothing. */
    static class HostNet extends Net{
        HostNet(){ super(null); }
        @Override public boolean server(){ return true; }
        @Override public boolean active(){ return true; }
        @Override public boolean client(){ return false; }
        @Override public void send(Object object, boolean reliable){}
        @Override public void send(Object object, Iterable<NetConnection> connections, boolean reliable){}
        @Override public void sendExcept(NetConnection except, Object object, boolean reliable){}
    }

    /** A limit that goes by the tick, not the clock. */
    static class HostRate extends Ratekeeper{
        @Override public boolean allow(long spacing, int cap){
            log.row(HOST, 4, (int)spacing, cap);
            return pass % 4 != 0;
        }
    }

    /** A remote player's connection. */
    static class HostConnection extends NetConnection{
        HostConnection(){ super("nowhere"); }
        @Override public void close(){}
        @Override public void send(Object object, boolean reliable){
            TileConfigCallPacket p = (TileConfigCallPacket)object;
            log.row(HOST, 2, code(p.player), code(p.build), code(p.value), reliable);
        }
    }

    static int[] positions(Rand rand){
        int[] out = new int[rand.random(3)];
        for(int i = 0; i < out.length; i++) out[i] = rand.random(1) == 0 ? builds[rand.random(builds.length - 1)].tile.pos() : at(rand).pos();
        return out;
    }

    static int[] ids(Rand rand){
        // the last id is nobody's
        int[] out = new int[rand.random(4)];
        for(int i = 0; i < out.length; i++) out[i] = 1000 + rand.random(units.length);
        for(int id : out) log.row(OTHER, id);
        return out;
    }

    static void remote(Rand rand, int call, Team team){
        PlayerProbe player = rand.random(8) == 0 ? null : players[rand.random(1)];
        Building build = rand.random(8) == 0 ? null : builds[rand.random(builds.length - 1)];
        Unit unit = rand.random(8) == 0 ? null : units[rand.random(units.length - 1)];
        Unit target = rand.random(8) == 0 ? null : units[rand.random(units.length - 1)];
        Item item = Vars.content.item(rand.random(6));
        Liquid liquid = Vars.content.liquid(rand.random(3));
        int amount = rand.random(40);
        float x = rand.random(size * 8f), y = rand.random(size * 8f);
        boolean flag = rand.random(1) == 0, other = rand.random(1) == 0;
        Vec2 pos = new Vec2(x, y);
        // a player with items next to a building that holds some
        if((call == 20 || call == 21) && flag && player != null){
            build = builds[6 * rand.random(1) + rand.random(1)];
            player.of.stack.item = item;
            player.of.stack.amount = amount;
            player.set(build.x + 20f, build.y);
        }
        // now and then, a player next to what they ask about
        if(player != null && build != null && rand.random(1) == 0){
            player.set(build.x + 20f, build.y);
            player.of.set(build.x + rand.random(90f), build.y);
        }
        // or a unit about as far as they can pick it up from
        if(player != null && target != null && rand.random(1) == 0) target.set(player.of.x + rand.random(90f), player.of.y);
        // who can carry it, half the time
        if((call == 23 || call == 24) && flag && player != null && player.of instanceof Payloadc pay){
            pay.payloads().clear();
            ((UnitProbe)player.of).s().pick = true;
            if(target != null) target.elevation = 0f;
            if(build != null && other) ((BuildProbe)build).b().payload = new UnitPayload(units[2]);
        }
        // and orders to cancel, with stances the next command may not allow
        for(Unit u : units){
            if(!(u.controller() instanceof CommandAI ai) || rand.random(2) != 0) continue;
            ai.targetPos = new Vec2(y, x);
            if(rand.random(1) == 0) ai.commandQueue.add(new Vec2(x, y));
            ai.stances.set(rand.random(7));
            if(rand.random(2) == 0) ai.command = UnitCommand.enterPayloadCommand;
        }
        log.row(REMOTE, call, code(player), code(build), code(unit), code(target));
        switch(call){
            case 0 -> Call.transferItemEffect(item, x, y, unit);
            case 1 -> Call.takeItems(build, item, amount, unit);
            case 2 -> Call.transferItemToUnit(item, x, y, unit);
            case 3 -> Call.setItem(build, item, amount);
            case 4 -> Call.setItems(build, ItemStack.with(item, amount, Items.copper, 3));
            case 5 -> Call.setTileItems(item, amount, positions(rand));
            case 6 -> Call.clearItems(build);
            case 7 -> Call.setLiquid(build, liquid, x);
            case 8 -> Call.setLiquids(build, LiquidStack.with(liquid, x, Liquids.water, y));
            case 9 -> Call.setTileLiquids(liquid, x, positions(rand));
            case 10 -> Call.clearLiquids(build);
            case 11 -> Call.transferItemTo(unit, item, amount, x, y, build);
            case 12 -> {
                arc.struct.Queue<BlockPlan> plans = (player == null ? team : player.team()).data().plans;
                int[] positions = positions(rand);
                List<BlockPlan> held = new ArrayList<>();
                for(int p : positions) if(rand.random(3) != 0) held.add(new BlockPlan(Point2.x(p), Point2.y(p), (short)0, Blocks.conveyor, null));
                held.add(new BlockPlan(amount, amount, (short)0, Blocks.conveyor, null));
                for(BlockPlan p : held) plans.addLast(p);
                Call.deletePlans(player, positions);
                for(BlockPlan p : held) log.row(OTHER, p.x, p.y, p.removed);
                for(BlockPlan p : plans) log.row(OTHER, p.x, p.y);
            }
            case 13 -> Call.pingLocation(player, x, y, pings[rand.random(pings.length - 1)]);
            case 14 -> {
                Building buildTarget = rand.random(2) == 0 ? build : null;
                Unit unitTarget = rand.random(2) == 0 ? target : null;
                if(other) Call.commandUnits(player, ids(rand), buildTarget, unitTarget, pos, flag, false);
                Call.commandUnits(player, ids(rand), buildTarget, unitTarget, pos, flag, true);
            }
            case 15 -> Call.setUnitCommand(player, ids(rand), rand.random(9) == 0 ? null : command(rand));
            case 16 -> Call.setUnitStance(player, ids(rand), stanceOf(rand), flag);
            case 17 -> mindustry.input.InputHandler.setUnitStanceChunked(IntSeq.with(ids(rand)), stanceOf(rand), flag);
            case 18 -> mindustry.input.InputHandler.setUnitCommandChunked(IntSeq.with(ids(rand)), command(rand));
            case 19 -> Call.commandBuilding(player, positions(rand), flag && other ? null : pos);
            case 20 -> Call.requestItem(player, build, item, amount);
            case 21 -> Call.transferInventory(player, build);
            case 22 -> { if(Vars.player != null) mindustry.input.InputHandler.removeQueueBlock(amount, amount + 1, flag); }
            case 23 -> Call.requestUnitPayload(player, carried(player == null ? null : player.unit(), target));
            case 24 -> Call.requestBuildPayload(player, build);
            case 25 -> Call.pickedUnitPayload(unit, carried(unit, target));
            case 26 -> Call.pickedBuildPayload(unit == null ? units[1] : unit, build, flag); // the sound needs a place
            case 27 -> { if(player == null || player.unit() instanceof Payloadc) Call.requestDropPayload(player, x, y); }
            case 28 -> Call.payloadDropped(unit, x, y);
            case 29 -> Call.unitEnteredPayload(unit, build);
            case 30 -> Call.dropItem(x);
            case 31 -> Call.rotateBlock(player, build, flag);
            case 32 -> Call.tileConfig(player, build, flag ? null : amount);
            case 33 -> Call.tileTap(player, flag && other ? null : at(rand));
            case 34 -> Call.buildingControlSelect(player, build);
            case 35 -> Call.unitBuildingControlSelect(unit, build == null ? builds[0] : build);
            case 36 -> Call.unitControl(player, unit);
            case 37 -> Call.unitClear(player);
        }
    }

    /** The unit to pick up, unless units would carry each other in a ring, which no game gets to. */
    static Unit carried(Unit by, Unit unit){
        return unit == by || (unit instanceof Payloadc p && p.payloads().any()) ? null : unit;
    }

    static UnitStance stanceOf(Rand rand){
        var all = Vars.content.unitStances();
        return rand.random(3) == 0 ? UnitStance.stop : all.get(rand.random(rand.random(1) == 0 ? 7 : all.size - 1));
    }

    static void logState(UnitType dock){
        log.row(STATE, 99, (int)Mathf.rand.getState(0));
        for(int i = 0; i < units.length; i++){
            Unit u = units[i];
            int docked = u.dockedType == null ? 0 : u.dockedType == dock ? 1 : 2;
            int by = u.lastCommanded == null ? -1 : u.lastCommanded.charAt(u.lastCommanded.length() - 1) - '0';
            log.row(STATE, i, u.x, u.y, u.rotation, u.stack.item.id, u.stack.amount, by, docked, u.spawnedByCore, u instanceof Payloadc p ? p.payloads().size : 0);
            if(!(u.controller() instanceof CommandAI ai)) continue;
            UnitGroup group = ai.group;
            log.row(STATE, 10 + i, code(ai.command), bitsOf(ai.stances), ai.commandQueue.size, ai.targetPos == null ? (Object)(-1) : ai.targetPos.x,
                ai.targetPos == null ? (Object)(-1) : ai.targetPos.y, code(ai.attackTarget), group == null ? -1 : group.units.size, group != null && group.valid);
            if(group != null && group.positions != null) for(float f : group.positions) log.row(STATE, 30, f);
        }
        for(int i = 0; i < builds.length; i++){
            Building b = builds[i];
            int held = 0;
            if(b.items != null) for(int id = 0; id < 7; id++) held = held * 31 + b.items.get(id);
            log.row(STATE, 50 + i, b.items == null ? -1 : b.items.total(), held, b.rotation);
            if(b.liquids != null) for(int id = 0; id < 4; id++) log.row(STATE, 80, b.liquids.get(Vars.content.liquid(id)));
        }
        for(PlayerProbe p : players){
            int text = p.pingText == null ? -1 : p.pingText.length();
            int chars = 0;
            if(p.pingText != null) for(char c : p.pingText.toCharArray()) chars = chars * 31 + c;
            log.row(STATE, 90 + p.index, p.x, p.y, code(p.of), p.pingX, p.pingY, p.pingTime, text, chars, p.deathTimer);
        }
        for(EffectState s : Groups.effect.copy(new Seq<>())){
            log.row(EFFECT, s.effect.id, s.x, s.y, s.rotation, s.color.rgba(), code(s.data), s.lifetime);
            s.remove();
        }
    }
}

// Rodustry: original file (GPL-3.0).
// The defense lane's test vectors (docs/LANES.md): what the buildings of upstream's defense blocks do for fixed inputs,
// written to RODUSTRY_OUT/vectors/defense-buildings.json. VectorsDefenseTurrets.java has the turrets'. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsDefense.java
//
// Each scenario drives one block's real building class, step by step, with inputs drawn from a Rand of its own, and
// logs rows of ints, a float as its bits. What a building calls that another package owns (its consumers, the indexer,
// the bullet group, effects) is a probe that logs the call or answers from a list, so the rows are this package's
// behavior alone. tests/core/world/blocks/defense/DefenseVectors.spec.luau has the same scenarios, in the same order.
package rodustry;

import arc.*;
import arc.audio.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.entities.bullet.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.logic.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.defense.*;
import mindustry.world.consumers.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsDefense{

    interface Dump{ String get() throws Throwable; }

    @Test
    public void write() throws Throwable{
        launch("defense-buildings", VectorsDefense::buildings);
    }

    /** Starts Mindustry headless and writes what dump gives to RODUSTRY_OUT/vectors/<name>.json. */
    static void launch(String name, Dump dump) throws Throwable{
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
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-defense").toFile()));
                    Vars.headless = true;
                    Vars.net = new Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();

                    java.nio.file.Files.write(dir.resolve(name + ".json"), dump.get().getBytes(StandardCharsets.UTF_8));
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

    // What a row is: its first value.
    static final int STATE = 1, CALL = 2, EFFECT = 3, CREATE = 4, BYTES = 5, RAND = 6, SOUND = 7;
    // What a CALL row's call is: its second value.
    static final int CONSUME = 1, RECACHE = 2, DAMAGE = 3, BOOST = 4, ABSORB = 5, REMOVE = 6, INDEXER = 7, INTERSECT = 8, FOG = 9,
        PATH = 10, TRIGGER = 11, HEALED = 12, COOLANT = 13, KILL = 14, MOVE = 15, BOOSTING = 16, LOOK = 17, CONFIGURE = 18, ADD = 19, SPAWNED = 20,
        LOOP = 21, VOICE = 22, STOP = 23, BEAM = 24;

    static StringJoiner rows;
    /** The inputs' random numbers, apart from the game's. */
    static Rand in;

    static int bits(Object v){
        if(v instanceof Float f) return Float.floatToRawIntBits(f);
        if(v instanceof Double d) return Float.floatToRawIntBits((float)(double)d);
        if(v instanceof Boolean b) return b ? 1 : 0;
        return ((Number)v).intValue();
    }

    static void row(Object... values){
        StringJoiner join = new StringJoiner(",", "[", "]");
        for(Object v : values) join.add(Integer.toString(bits(v)));
        rows.add(join.toString());
    }

    static StringJoiner file;

    interface Body{ void run() throws Throwable; }

    static void scenario(String name, int seed, Body body) throws Throwable{
        rows = new StringJoiner(",\n", "[\n", "\n]");
        in = new Rand(seed);
        Mathf.rand.setSeed(seed + 1000);
        Time.time = 0f;
        Time.delta = 1f;
        body.run();
        rand();
        file.add("\"" + name + "\": " + rows);
    }

    /** Draws one of the game's random numbers, so a draw too many or too few shows. */
    static void rand(){
        row(RAND, Mathf.rand.nextInt());
    }

    static void step(){
        Time.delta = in.random(0.5f, 2f);
        Time.time += Time.delta;
    }

    static <T extends Building> T put(T build, Block block, Team team, float x, float y){
        build.create(block, team);
        build.x = x;
        build.y = y;
        Tile tile = Vars.world.tile((int)(x / 8f), (int)(y / 8f));
        build.tile = tile;
        tile.build = build;
        return build;
    }

    static void saved(Building build) throws IOException{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        build.write(new Writes(new DataOutputStream(bytes)));
        byte[] all = bytes.toByteArray();
        Object[] values = new Object[all.length + 2];
        values[0] = BYTES;
        values[1] = build.version();
        for(int i = 0; i < all.length; i++) values[i + 2] = all[i] & 0xff;
        row(values);
    }

    static void load(Building from, Building to, int revision) throws IOException{
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        from.write(new Writes(new DataOutputStream(bytes)));
        to.read(new Reads(new DataInputStream(new ByteArrayInputStream(bytes.toByteArray()))), (byte)revision);
    }

    static class ProbeEffect extends Effect{
        final int code;
        ProbeEffect(int code){ this.code = code; }

        @Override
        public void create(float x, float y, float rotation, Color color, Object data){
            row(EFFECT, code, x, y, rotation, color.rgba8888(), data != null);
        }
    }

    /** Logs where, how high and how loud it plays. */
    static class ProbeSound extends Sound{
        @Override public int at(float x, float y, float pitch, float volume){ row(SOUND, x, y, pitch, volume); return 0; }
        @Override public int at(float x, float y, float pitch){ return at(x, y, pitch, 1f); }
        @Override public int at(float x, float y){ return at(x, y, 1f, 1f); }
        @Override public int at(Position pos){ return at(pos.getX(), pos.getY(), 1f, 1f); }
        @Override public int at(Position pos, float pitch){ return at(pos.getX(), pos.getY(), pitch, 1f); }
        @Override public int at(Position pos, float pitch, float volume){ return at(pos.getX(), pos.getY(), pitch, volume); }
        // What a looping one does. How loud it is and where from only says that the place is passed on.
        @Override public float calcVolume(float x, float y){ return x / 400f + y / 1600f; }
        @Override public float calcPan(float x, float y){ return x / 500f - y / 1000f; }
        @Override public int loop(float volume, float pitch, float pan){ row(CALL, LOOP, volume, pitch, pan); return 5; }
    }

    static class ProbeBullet extends Bullet{
        ProbeBullet(BulletType type, Team team, float x, float y, float damage){
            this.type = type;
            this.team = team;
            this.x = x;
            this.y = y;
            this.damage = damage;
            this.buildingDamageMultiplier = 0.8f;
        }
        @Override public void absorb(){ absorbed = true; row(CALL, ABSORB); }
        @Override public void remove(){ row(CALL, REMOVE); }
    }

    static class ProbeBulletType extends BulletType{
        /** Which of a lightning's creates to log: its first, and one in this many after. */
        int every = 1, count = 0;

        @Override
        public Bullet create(Entityc owner, Entityc shooter, Team team, float x, float y, float angle, float damage, float velocityScl,
            float lifetimeScl, Object data, Mover mover, float aimX, float aimY, Teamc target){
            if(count++ % every == 0){
                row(CREATE, owner != null, shooter != null, team.id, x, y, angle, damage, velocityScl, lifetimeScl, data != null, aimX, aimY, target != null);
            }
            return null;
        }
    }

    /** A group that hands back a fixed list, and logs where it was asked. */
    static class ProbeGroup<T extends Entityc> extends EntityGroup<T>{
        final Seq<T> list = new Seq<>();
        ProbeGroup(Class<T> type){ super(type, true, true); }

        @Override
        public void intersect(float x, float y, float width, float height, Cons<? super T> out){
            row(CALL, INTERSECT, x, y, width, height);
            for(T item : list.copy()) out.get(item);
        }
    }

    static Seq<Building> indexed = new Seq<>();

    static class ProbeIndexer extends BlockIndexer{
        @Override
        public boolean eachBlock(Team team, float wx, float wy, float range, Boolf<Building> pred, Cons<Building> cons){
            row(CALL, INDEXER, team.id, wx, wy, range);
            Seq<Building> found = indexed.select(b -> b.within(wx, wy, range) && pred.get(b));
            found.each(cons);
            return found.size > 0;
        }

        @Override
        public boolean eachBlock(Team team, Rect rect, Boolf<Building> pred, Cons<Building> cons){
            row(CALL, INDEXER, team.id, rect.x, rect.y, rect.width, rect.height);
            Seq<Building> found = indexed.select(b -> rect.contains(b.x, b.y) && pred.get(b));
            found.each(cons);
            return found.size > 0;
        }

        @Override
        public Building findEnemyTile(Team team, float x, float y, float range, Boolf<Building> pred){
            row(CALL, INDEXER, team.id, x, y, range);
            return indexed.find(b -> b.team != team && b.within(x, y, range + b.hitSize() / 2f) && pred.get(b));
        }

        @Override
        public Building findTile(Team team, float x, float y, float range, Boolf<Building> pred){
            row(CALL, INDEXER, team.id, x, y, range);
            return indexed.find(b -> b.team == team && b.within(x, y, range + b.hitSize() / 2f) && pred.get(b));
        }

        @Override public void notifyHealthChanged(Building build){}
    }

    static Object get(Class<?> type, String name, Object from) throws Exception{
        Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        return field.get(from);
    }

    static void set(Class<?> type, String name, Object to, Object value) throws Exception{
        Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        field.set(to, value);
    }

    static void call(Class<?> type, String name, Object on) throws Exception{
        Method method = type.getDeclaredMethod(name);
        method.setAccessible(true);
        method.invoke(on);
    }

    /** A plain building of a small wall that logs its boosts. */
    static Building target(float x, float y, float health){
        Building b = put(((Wall)Blocks.copperWall).new WallBuild(){
            @Override public void applyBoost(float intensity, float duration){ row(CALL, BOOST, tile.x, intensity, duration); }
            @Override public void recentlyHealed(){ super.recentlyHealed(); row(CALL, HEALED, tile.x); }
        }, Blocks.copperWall, Team.sharded, x, y);
        b.health = health;
        return b;
    }

    /** An empty file, and a world of stone with the probes in place. */
    static void open(){
        file = new StringJoiner(",\n", "{\n", "\n}\n");
        Vars.world.resize(40, 40);
        for(int x = 0; x < 40; x++) for(int y = 0; y < 40; y++) Vars.world.tiles.set(x, y, new Tile(x, y, Blocks.stone, Blocks.air, Blocks.air));
        Vars.indexer = new ProbeIndexer();
        Vars.pathfinder = new Pathfinder(){
            @Override public void updateTile(Tile tile){ row(CALL, PATH, tile.x, tile.y); }
        };
    }

    static String buildings() throws Throwable{
        open();
        for(Trigger trigger : new Trigger[]{Trigger.shockwaveTowerUse, Trigger.forceProjectorBreak}){
            Events.run(trigger, () -> row(CALL, TRIGGER, trigger == Trigger.shockwaveTowerUse));
        }
        ProbeGroup<Bullet> bullets = new ProbeGroup<>(Bullet.class);
        Groups.bullet = bullets;

        walls();
        wallHooks();
        shieldWall();
        doors();
        shockMine();
        radar();
        mender();
        overdrive();
        regen();
        shockwave(bullets);
        baseShield(bullets);
        forceProjector(bullets);
        targetDummy();
        return file.toString();
    }

    static ProbeBulletType lightning(int length){
        ProbeBulletType type = new ProbeBulletType();
        type.every = Math.max(length / 2, 1);
        return type;
    }

    static void walls() throws Throwable{
        for(int kind = 0; kind < 4; kind++){
            Wall wall = (Wall)new Block[]{Blocks.copperWall, Blocks.surgeWall, Blocks.phaseWall, Blocks.surgeWallLarge}[kind];
            if(kind == 1) wall.lightningChance = 0.5f;
            if(kind == 3){
                wall.lightningChance = 0.4f;
                wall.chanceDeflect = 9f;
            }
            wall.lightningSound = new ProbeSound();
            wall.deflectSound = new ProbeSound();
            scenario("wall-" + kind, 10 + kind, () -> {
                Bullets.damageLightning = lightning(wall.lightningLength);
                var build = put(wall.new WallBuild(){
                    @Override public void damage(Bullet bullet, Team source, float damage){ row(CALL, DAMAGE, source.id, damage); }
                }, wall, Team.sharded, 100f, 100f);
                BulletType type = new BulletType(), solid = new BulletType();
                solid.reflectable = false;
                for(int i = 0; i < 60; i++){
                    ProbeBullet b = new ProbeBullet(i % 7 == 3 ? solid : type, Team.crux, build.x + in.range(8f), build.y + in.range(8f), in.random(1f, 40f));
                    b.vel.set(in.range(4f), in.range(4f));
                    if(i % 9 == 4) b.vel.set(0.05f, 0.05f);
                    b.time = in.random(20f);
                    set(Wall.WallBuild.class, "hit", build, 0f);
                    boolean hit = build.collision(b);
                    row(STATE, hit, get(Wall.WallBuild.class, "hit", build), b.x, b.y, b.vel.x, b.vel.y, b.time, b.team.id, b.owner == build);
                    rand();
                }
            });
        }

        // The autotile bits: whole blocks around, some of another block or team.
        scenario("wall-autotile", 15, () -> {
            Wall wall = (Wall)Blocks.titaniumWall;
            for(int round = 0; round < 12; round++){
                Wall.WallBuild[] grid = new Wall.WallBuild[9];
                for(int i = 0; i < 9; i++){
                    int code = i == 4 ? 0 : in.random(3);
                    float x = (10 + i % 3) * 8f, y = (10 + i / 3) * 8f;
                    Vars.world.tile(10 + i % 3, 10 + i / 3).build = null;
                    if(code == 3) continue;
                    Wall block = code == 1 ? (Wall)Blocks.copperWall : wall;
                    grid[i] = put(block.new WallBuild(){
                        @Override public void recache(){ row(CALL, RECACHE, tile.x, tile.y); }
                    }, block, code == 2 ? Team.crux : Team.sharded, x, y);
                }
                call(Wall.WallBuild.class, "updateAutotileBits", grid[4]);
                row(STATE, get(Wall.WallBuild.class, "autotileBits", grid[4]));
                call(Wall.WallBuild.class, "updateAutotileBits", grid[4]);
                call(Wall.WallBuild.class, "updateOtherBits", grid[4]);
                for(int i = 0; i < 9; i++) if(grid[i] != null) row(STATE, i, get(Wall.WallBuild.class, "autotileBits", grid[i]));
            }
            for(int i = 0; i < 9; i++) Vars.world.tile(10 + i % 3, 10 + i / 3).build = null;
        });
    }

    /** What a wall next to others does as it is placed and taken away, on a client and on a server. */
    static void wallHooks() throws Throwable{
        scenario("wall-hooks", 16, () -> {
            for(int round = 0; round < 16; round++){
                Wall wall = (Wall)(round % 2 == 0 ? Blocks.titaniumWall : Blocks.titaniumWallLarge);
                wall.autotile = round % 8 < 6;
                Wall.WallBuild[] pair = new Wall.WallBuild[2];
                for(int i = 0; i < 2; i++){
                    pair[i] = put(wall.new WallBuild(){
                        @Override public void recache(){ row(CALL, RECACHE, tile.x, tile.y); }
                    }, wall, Team.sharded, (10 + i * wall.size) * 8f, 80f);
                }
                Vars.headless = round % 4 == 3;
                set(World.class, "generating", Vars.world, round % 3 == 2);
                pair[0].onProximityUpdate();
                row(STATE, get(Wall.WallBuild.class, "autotileBits", pair[0]), get(Wall.WallBuild.class, "autotileBits", pair[1]));
                pair[0].onProximityAdded();
                row(STATE, get(Wall.WallBuild.class, "autotileBits", pair[0]), get(Wall.WallBuild.class, "autotileBits", pair[1]));
                pair[0].tile.build = null;
                pair[0].onProximityRemoved();
                row(STATE, get(Wall.WallBuild.class, "autotileBits", pair[0]), get(Wall.WallBuild.class, "autotileBits", pair[1]));
                pair[1].tile.build = null;
                Vars.headless = true;
                set(World.class, "generating", Vars.world, false);
            }
        });
    }

    static void shieldWall() throws Throwable{
        for(int kind = 0; kind < 3; kind++){
            int which = kind;
            scenario("shield-wall-" + kind, 20 + kind, () -> {
                ShieldWall wall = (ShieldWall)Blocks.shieldedWall;
                boolean[] can = {true};
                var build = put(wall.new ShieldWallBuild(){
                    @Override public boolean canConsume(){ return can[0]; }
                }, wall, Team.sharded, 100f, 100f);
                build.health = 1000000f;
                build.maxHealth = 1000000f;
                row(STATE, build.shield, build.shieldRadius, build.breakTimer);
                for(int i = 0; i < 90; i++){
                    step();
                    build.efficiency = in.random(1f);
                    set(Building.class, "timeScale", build, in.random(1f, 3f));
                    can[0] = which != 2 || in.chance(0.7);
                    if(in.chance(0.4)) build.damage(in.random(which == 0 ? 60f : 1200f));
                    if(which == 1 && i % 20 == 7) build.damage(in.random(300f), i % 40 == 7);
                    build.updateTile();
                    if(i == 60) build.breakTimer = 3f;
                    row(STATE, build.shield, build.shieldRadius, build.breakTimer, get(Wall.WallBuild.class, "hit", build), get(Building.class, "lastDamageTime", build), build.health, build.broken());
                    if(i % 30 == 29) saved(build);
                }
                var other = put(wall.new ShieldWallBuild(), wall, Team.sharded, 100f, 100f);
                build.shield = 0.75f;
                load(build, other, 0);
                row(STATE, other.shield, other.shieldRadius);
                build.shield = 0f;
                other.shieldRadius = 0f;
                load(build, other, 0);
                row(STATE, other.shield, other.shieldRadius);
                build.shieldRadius = 0.7f;
                build.pickedUp();
                row(STATE, build.shieldRadius);
            });
        }
    }

    static void doors() throws Throwable{
        EntityGroup<Unit> before = Groups.unit;
        // What Units.anyEntities asks: a unit on the ground, over the first door, when there is one.
        Seq<Unit> over = new Seq<>();
        Groups.unit = new EntityGroup<>(Unit.class, true, true){
            @Override
            public boolean intersect(float x, float y, float width, float height, Boolf<? super Unit> out){
                for(Unit u : over) if(new Rect(x, y, width, height).contains(u.x, u.y) && out.get(u)) return true;
                return false;
            }
        };
        Unit walker = UnitTypes.dagger.create(Team.sharded);

        for(int kind = 0; kind < 2; kind++){
            boolean chain = kind == 1;
            scenario("door-" + kind, 30 + kind, () -> {
                Door door = (Door)Blocks.door;
                door.openfx = new ProbeEffect(1);
                door.closefx = new ProbeEffect(2);
                door.chainEffect = chain;
                door.doorSound = new ProbeSound();
                Door.DoorBuild[] all = new Door.DoorBuild[8];
                for(int i = 0; i < all.length; i++){
                    all[i] = put(door.new DoorBuild(){
                        @Override public void recache(){ row(CALL, RECACHE, tile.x); }
                        @Override public void configure(Object value){ row(CALL, CONFIGURE, tile.x, (Boolean)value); configured(null, value); }
                        @Override public void configureAny(Object value){ row(CALL, CONFIGURE, tile.x, (Boolean)value); configured(null, value); }
                    }, door, Team.sharded, (10 + i) * 8f, 80f);
                }
                Building wall = target(200f, 80f, 10f);
                // A line of five with a branch, and a pair apart from it.
                int[][] links = {{0, 1}, {1, 2}, {2, 3}, {3, 4}, {1, 5}, {6, 7}};
                for(int[] link : links){
                    all[link[0]].proximity.add(all[link[1]]);
                    all[link[1]].proximity.add(all[link[0]]);
                }
                all[2].proximity.add(wall);
                // Before it knows its chain, a door is its own.
                all[4].configured(null, true);
                all[4].configured(null, false);
                row(STATE, all[4].origin() == all[4], all[4].chained.size);
                for(int i : new int[]{2, 6, 0}){
                    all[i].onProximityAdded();
                    for(Door.DoorBuild b : all){
                        Object[] values = new Object[b.chained.size + 3];
                        values[0] = STATE;
                        values[1] = b.tile.x;
                        values[2] = b.origin().tile.x;
                        for(int j = 0; j < b.chained.size; j++) values[j + 3] = b.chained.get(j).tile.x;
                        row(values);
                    }
                }
                for(int i = 0; i < 80; i++){
                    Time.time += in.random(50f);
                    Door.DoorBuild b = all[in.random(all.length - 1)];
                    over.clear();
                    if(in.chance(0.3)){
                        Door.DoorBuild at = in.chance(0.6) ? b : all[in.random(all.length - 1)];
                        walker.set(at.x, at.y);
                        over.add(walker);
                    }
                    double value = in.chance(0.5) ? 0.0 : in.chance(0.2) ? 0.0000005 : 1.0;
                    int op = in.random(3);
                    if(op == 0) b.tapped();
                    if(op == 1) b.control(LAccess.enabled, value, 0, 0, 0);
                    if(op == 2) b.configured(null, value != 0.0);
                    if(op == 3) b.control(LAccess.shoot, value, 0, 0, 0);
                    row(STATE, op, b.tile.x, b.sense(LAccess.enabled), b.checkSolid(), (Boolean)b.config());
                    int open = 0;
                    for(int j = 0; j < all.length; j++) if(all[j].open) open |= 1 << j;
                    row(STATE, open);
                }
                all[1].open = true;
                saved(all[1]);
                all[2].open = false;
                load(all[1], all[2], 0);
                row(STATE, all[2].open, all[2].sense(LAccess.health));
                // Taking the middle door away parts the line.
                for(Building near : all[2].proximity) near.proximity.remove(all[2]);
                all[2].onProximityRemoved();
                for(Door.DoorBuild b : all) row(STATE, b.tile.x, b.chained.size, b.chained.first().tile.x);
            });
        }
        Groups.unit = before;

        // Made before the scenario, since making a unit draws from the game's random numbers.
        Unit[] units = {UnitTypes.dagger.create(Team.sharded), UnitTypes.flare.create(Team.sharded), UnitTypes.atrax.create(Team.sharded), UnitTypes.mace.create(Team.sharded)};
        units[1].elevation = 1f;
        scenario("auto-door", 35, () -> {
            AutoDoor door = (AutoDoor)Blocks.blastDoor;
            door.openfx = new ProbeEffect(1);
            door.closefx = new ProbeEffect(2);
            door.doorSound = new ProbeSound();
            Mathf.rand.setSeed(3535);
            var build = put(door.new AutoDoorBuild(){
                @Override public void recache(){ row(CALL, RECACHE, tile.x); }
            }, door, Team.sharded, 100f, 100f);
            rand();
            for(int i = 0; i < 120; i++){
                step();
                Time.time += 8f;
                Team.sharded.data().unitTree = new QuadTree<>(new Rect(0, 0, 320, 320));
                for(int j = 0; j < units.length; j++){
                    units[j].set(100f + in.range(45f), 100f + in.range(45f));
                    if(in.chance(0.4)) Team.sharded.data().unitTree.insert(units[j]);
                }
                build.wasVisible = i > 40;
                build.updateTile();
                row(STATE, build.open, build.checkSolid(), build.sense(LAccess.enabled));
            }
            saved(build);
            var other = put(door.new AutoDoorBuild(), door, Team.sharded, 100f, 100f);
            other.open = !build.open;
            load(build, other, 0);
            row(STATE, other.open, other.sense(LAccess.health));
            Team.sharded.data().unitTree = null;
        });
    }

    static void shockMine() throws Throwable{
        Unit[] units = {UnitTypes.dagger.create(Team.crux), UnitTypes.dagger.create(Team.sharded)};
        for(int kind = 0; kind < 2; kind++){
            boolean shoots = kind == 1;
            scenario("shock-mine-" + kind, 40 + kind, () -> {
                ShockMine mine = (ShockMine)Blocks.shockMine;
                Bullets.damageLightningGround = lightning(mine.length);
                mine.bullet = shoots ? new ProbeBulletType() : null;
                mine.shots = 7;
                mine.inaccuracy = 11f;
                var build = put(mine.new ShockMineBuild(){
                    @Override public void damage(float damage){ row(CALL, DAMAGE, damage); }
                }, mine, Team.sharded, 100f, 100f);
                for(int i = 0; i < 60; i++){
                    Time.time += in.random(30f);
                    build.enabled = in.chance(0.8);
                    Unit unit = units[in.random(1)];
                    row(STATE, build.enabled, unit.team.id);
                    build.unitOn(unit);
                    rand();
                }
            });
        }
    }

    static void radar() throws Throwable{
        scenario("radar", 45, () -> {
            Radar radar = (Radar)Blocks.radar;
            radar.discoveryTime = 60f;
            var build = put(radar.new RadarBuild(), radar, Team.sharded, 100f, 100f);
            for(int i = 0; i < 100; i++){
                step();
                build.efficiency = i % 30 < 20 ? 1f : in.random(1f);
                set(Building.class, "timeScale", build, in.random(1f, 2f));
                float last = build.lastRadius;
                build.updateTile();
                // FogControl is final, so its forceUpdate can't be a probe: the radius the building sent it is lastRadius.
                if(build.lastRadius != last) row(CALL, FOG, build.team.id, build.lastRadius);
                row(STATE, build.progress, build.progress(), build.lastRadius, build.smoothEfficiency, build.totalProgress, build.fogRadius(), build.canPickup());
                if(i % 40 == 10) saved(build);
            }
            var other = put(radar.new RadarBuild(), radar, Team.sharded, 100f, 100f);
            load(build, other, 0);
            row(STATE, other.progress);
        });
    }

    static void mender() throws Throwable{
        for(int kind = 0; kind < 2; kind++){
            MendProjector mender = (MendProjector)(kind == 0 ? Blocks.mender : Blocks.mendProjector);
            scenario("mender-" + kind, 50 + kind, () -> {
                mender.reload = 25f;
                mender.useTime = 40f;
                mender.mendSound = new ProbeSound();
                indexed.clear();
                for(int i = 0; i < 6; i++) indexed.add(target((10 + i * 2) * 8f, 100f, in.random(1f, 80f * 4f)));
                var build = put(mender.new MendBuild(){
                    @Override public void consume(){ row(CALL, CONSUME); }
                }, mender, Team.sharded, 100f, 100f);
                row(STATE, build.charge, build.range());
                for(int i = 0; i < 160; i++){
                    step();
                    build.efficiency = i % 40 < 30 ? 1f : in.random(1f);
                    if(i % 70 > 65) build.efficiency = 0f;
                    build.optionalEfficiency = i > 60 ? in.random(1f) : 0f;
                    set(Building.class, "timeScale", build, in.random(1f, 2f));
                    if(i == 90) build.applyHealSuppression(20f);
                    if(i == 40) indexed.get(1).applyHealSuppression(60f);
                    if(i % 25 == 24) for(Building b : indexed) b.health = in.random(1f, 80f * 4f);
                    build.updateTile();
                    row(STATE, build.heat, build.charge, build.phaseHeat, build.smoothEfficiency, build.sense(LAccess.progress), build.sense(LAccess.health));
                    if(i % 10 == 9) for(Building b : indexed) row(STATE, b.tile.x, b.health);
                    rand();
                }
                saved(build);
                var other = put(mender.new MendBuild(), mender, Team.sharded, 100f, 100f);
                load(build, other, 0);
                row(STATE, other.heat, other.phaseHeat);
            });
        }
    }

    static void overdrive() throws Throwable{
        for(int kind = 0; kind < 2; kind++){
            OverdriveProjector block = (OverdriveProjector)(kind == 0 ? Blocks.overdriveProjector : Blocks.overdriveDome);
            scenario("overdrive-" + kind, 55 + kind, () -> {
                block.reload = 20f;
                block.useTime = 35f;
                indexed.clear();
                Blocks.copperWall.canOverdrive = true;
                for(int i = 0; i < 4; i++) indexed.add(target((10 + i * 4) * 8f, 100f, 100f));
                Building off = put(((Radar)Blocks.radar).new RadarBuild(){
                    @Override public void applyBoost(float intensity, float duration){ row(CALL, BOOST, -1); }
                }, Blocks.radar, Team.sharded, 108f, 100f);
                indexed.add(off);
                Blocks.radar.canOverdrive = false;
                var build = put(block.new OverdriveBuild(){
                    @Override public void consume(){ row(CALL, CONSUME); }
                }, block, Team.sharded, 100f, 100f);
                row(STATE, build.charge, build.range());
                for(int i = 0; i < 120; i++){
                    step();
                    build.efficiency = i % 40 < 30 ? 1f : in.random(1f);
                    if(i % 50 > 42) build.efficiency = 0f;
                    build.optionalEfficiency = i > 40 ? in.random(1f) : 0f;
                    set(Building.class, "timeScale", build, in.random(1f, 2f));
                    build.updateTile();
                    row(STATE, build.heat, build.charge, build.phaseHeat, build.smoothEfficiency, build.useProgress, build.realBoost());
                }
                saved(build);
                var other = put(block.new OverdriveBuild(), block, Team.sharded, 100f, 100f);
                load(build, other, 0);
                row(STATE, other.heat, other.phaseHeat);
            });
        }
    }

    static void regen() throws Throwable{
        scenario("regen", 60, () -> {
            RegenProjector block = (RegenProjector)Blocks.regenProjector;
            block.effect = new ProbeEffect(1);
            block.effectChance = 0.2f;
            block.optionalUseTime = 30f;
            block.healPercent = 3f;
            indexed.clear();
            for(int i = 0; i < 7; i++) indexed.add(target((8 + i) * 8f, 100f, in.random(1f, 80f * 4f)));
            // A bigger one: how often the effect shows goes by size.
            Building large = put(((Wall)Blocks.copperWallLarge).new WallBuild(), Blocks.copperWallLarge, Team.sharded, 120f, 120f);
            indexed.add(large);
            RegenProjector.RegenProjectorBuild[] builds = new RegenProjector.RegenProjectorBuild[2];
            for(int i = 0; i < 2; i++){
                builds[i] = put(block.new RegenProjectorBuild(){
                    @Override public void consume(){ row(CALL, CONSUME); }
                }, block, Team.sharded, 100f + i * 16f, 140f);
            }
            for(int i = 0; i < 100; i++){
                step();
                Vars.state.updateId++;
                if(i % 30 == 29) Vars.world.tileChanges++;
                if(i % 20 == 19) for(Building b : indexed) b.health = in.random(1f, 80f * 4f);
                if(i == 35) indexed.get(2).applyHealSuppression(30f);
                if(i == 50) builds[0].applyHealSuppression(15f);
                // Nothing left to heal, and then suppressed.
                if(i > 84 && i < 92) for(Building b : indexed) b.health = b.maxHealth;
                if(i == 90) builds[1].applyHealSuppression(15f);
                if(i == 70) Vars.world.tile(11, 12).build = null;
                for(var build : builds){
                    build.efficiency = in.chance(0.8) ? 1f : in.random(1f);
                    if(i % 40 > 36) build.efficiency = 0f;
                    build.optionalEfficiency = i > 25 ? in.random(1f) : 0f;
                    build.updateTile();
                    row(STATE, build.warmup, build.warmup(), build.totalTime, build.totalProgress(), build.optionalTimer, build.anyTargets, build.didRegen, build.shouldConsume(), build.targets.size);
                }
                if(i % 5 == 4) for(Building b : indexed) row(STATE, b.tile.x, b.health);
                rand();
            }
        });
    }

    static void bullets(ProbeGroup<Bullet> group, float x, float y, float spread, int amount){
        group.list.clear();
        BulletType plain = new BulletType(), tough = new BulletType();
        tough.absorbable = false;
        tough.hittable = false;
        plain.shieldDamageMultiplier = 1.5f;
        for(int i = 0; i < amount; i++){
            group.list.add(new ProbeBullet(in.chance(0.2) ? tough : plain, in.chance(0.2) ? Team.sharded : Team.crux, x + in.range(spread), y + in.range(spread), in.random(1f, 200f)));
        }
    }

    static void shockwave(ProbeGroup<Bullet> group) throws Throwable{
        scenario("shockwave", 65, () -> {
            ShockwaveTower block = (ShockwaveTower)Blocks.shockwaveTower;
            block.reload = 30f;
            block.falloffCount = 3;
            block.shootSound = new ProbeSound();
            block.waveEffect = new ProbeEffect(1);
            block.hitEffect = new ProbeEffect(2);
            var build = put(block.new ShockwaveTowerBuild(), block, Team.sharded, 100f, 100f);
            row(STATE, build.reloadCounter);
            for(int i = 0; i < 150; i++){
                step();
                build.efficiency = i % 40 < 30 ? 1f : in.random(1f);
                build.potentialEfficiency = i % 60 > 50 ? 0f : 1f;
                set(Building.class, "timeScale", build, in.random(1f, 2f));
                bullets(group, 100f, 100f, 160f, i % 3 == 0 ? 0 : in.random(i % 4 == 1 ? 40 : 3));
                build.updateTile();
                row(STATE, build.reloadCounter, build.heat, build.warmup(), build.shouldConsume(), build.sense(LAccess.progress), build.sense(LAccess.heat), build.sense(LAccess.health));
                if(build.targets.size > 0) for(Bullet b : group.list) row(STATE, b.damage);
                rand();
            }
            group.list.clear();
        });
    }

    static class ProbeUnit extends UnitEntity{
        ProbeUnit(UnitType type, Team team, float x, float y){
            this.type = type;
            this.team = team;
            this.x = x;
            this.y = y;
            this.hitSize = type.hitSize;
        }
        @Override public void kill(){ row(CALL, KILL); }
        @Override public void move(Vec2 v){ x += v.x; y += v.y; row(CALL, MOVE, v.x, v.y); }
    }

    @SuppressWarnings("unchecked")
    static void baseShield(ProbeGroup<Bullet> group) throws Throwable{
        // Made before the scenario, since making a unit draws from the game's random numbers.
        Unit[] made = {new ProbeUnit(UnitTypes.dagger, Team.crux, 0f, 0f), new ProbeUnit(UnitTypes.fortress, Team.crux, 0f, 0f)};
        scenario("base-shield", 70, () -> {
            BaseShield block = (BaseShield)Blocks.shieldProjector;
            Vars.state.teams.getActive().clear();
            var build = put(block.new BaseShieldBuild(), block, Team.sharded, 160f, 160f);
            row(STATE, build.inFogTo(Team.crux));
            for(int i = 0; i < 60; i++){
                step();
                build.efficiency = i % 30 < 25 ? 1f : 0f;
                bullets(group, 160f, 160f, 200f, 3);
                build.updateTile();
                row(STATE, build.smoothRadius, build.radius());
            }
            group.list.clear();
            Cons<Unit> units = (Cons<Unit>)get(BaseShield.class, "unitConsumer", null);
            set(BaseShield.class, "paramBuild", null, build);
            for(int i = 0; i < 80; i++){
                step();
                Unit unit = made[i % 2];
                Tmp.v2.trns(in.random(360f), build.radius() + in.range(unit.hitSize * 1.4f));
                unit.set(build.x + Tmp.v2.x, build.y + Tmp.v2.y);
                unit.vel.set(1f, 2f);
                units.get(unit);
                row(STATE, unit.x, unit.y, unit.vel.x, unit.vel.y);
                rand();
            }
            build.broken = true;
            saved(build);
            var other = put(block.new BaseShieldBuild(), block, Team.sharded, 160f, 160f);
            load(build, other, 0);
            row(STATE, other.smoothRadius, other.broken);
            load(build, other, 1);
            row(STATE, other.smoothRadius, other.broken);
        });
    }

    static class ProbeConsume extends Consume{
        float value;
        final boolean coolant;
        ProbeConsume(boolean coolant){ this.coolant = coolant; }
        @Override public float efficiency(Building build){ return value; }
        @Override public void update(Building build){ row(CALL, COOLANT, coolant); }
    }

    static void forceProjector(ProbeGroup<Bullet> group) throws Throwable{
        for(int kind = 0; kind < 3; kind++){
            int which = kind;
            scenario("force-projector-" + kind, 75 + kind, () -> {
                ForceProjector block = (ForceProjector)Blocks.forceProjector;
                block.absorbEffect = new ProbeEffect(1);
                block.shieldBreakEffect = new ProbeEffect(2);
                block.forceShrinkEffect = new ProbeEffect(3);
                block.phaseUseTime = 40f;
                block.hitSound = new ProbeSound();
                block.breakSound = new ProbeSound();
                block.shieldHealth = 300f;
                ProbeConsume item = new ProbeConsume(false), coolant = new ProbeConsume(true);
                block.itemConsumer = which == 0 ? null : item;
                block.coolantConsumer = which == 0 ? null : coolant;
                Team team = which == 2 ? Team.crux : Team.sharded;
                var build = put(block.new ForceBuild(){
                    @Override public void consume(){ row(CALL, CONSUME); }
                }, block, team, 160f, 160f);
                build.liquids.add(which == 1 ? Liquids.cryofluid : Liquids.water, 5f);
                row(STATE, build.broken, build.inFogTo(Team.crux));
                for(int i = 0; i < 160; i++){
                    step();
                    build.efficiency = i % 50 < 40 ? 1f : in.random(1f);
                    set(Building.class, "timeScale", build, in.random(1f, 2f));
                    item.value = i > 40 && i % 60 < 45 ? 1f : 0f;
                    coolant.value = i % 30 < 15 ? 1f : 0f;
                    bullets(group, 160f, 160f, 130f, in.random(i % 50 < 25 ? 4 : 0));
                    build.updateTile();
                    if(i % 13 == 5) row(STATE, build.absorbExplosion(160f + in.range(120f), 160f + in.range(120f), in.random(60f)));
                    if(i == 100) build.setProp(LAccess.shield, 120.5);
                    if(i == 101) build.setProp(LAccess.shield, 100000.0);
                    if(i == 102) build.setProp(LAccess.shoot, 5.0);
                    row(STATE, build.broken, build.buildup, build.radscl, build.hit, build.warmup, build.phaseHeat, build.realRadius(), build.range(),
                        build.sense(LAccess.heat), build.sense(LAccess.shield), build.sense(LAccess.health), build.shouldAmbientSound(), build.warmup());
                    if(i % 40 == 39){
                        saved(build);
                        build.onRemoved();
                    }
                    rand();
                }
                group.list.clear();
                var other = put(block.new ForceBuild(), block, team, 160f, 160f);
                load(build, other, 0);
                row(STATE, other.broken, other.buildup, other.radscl, other.warmup, other.phaseHeat);
                other.pickedUp();
                row(STATE, other.radscl, other.warmup);
                var third = put(block.new ForceBuild(), block, team, 160f, 160f);
                build.broken = false;
                build.buildup = 77f;
                third.overwrote(new Seq<>());
                row(STATE, third.broken, third.buildup);
                third.overwrote(Seq.with(target(40f, 40f, 5f)));
                row(STATE, third.broken, third.buildup);
                third.overwrote(Seq.with(build));
                row(STATE, third.broken, third.buildup);
            });
        }
    }

    static class ProbeDummy extends TargetDummyUnit{
        boolean remote, here = true;
        @Override public void add(){ row(CALL, ADD); here = true; }
        @Override public boolean isAdded(){ return here; }
        @Override public boolean isRemote(){ return remote; }
        @Override public void move(Vec2 v){ x += v.x; y += v.y; row(CALL, MOVE, v.x, v.y); }
        @Override public void updateBoosting(boolean boost){ row(CALL, BOOSTING, boost); }
        @Override public void lookAt(float angle){ row(CALL, LOOK, angle); }
    }

    static void targetDummy() throws Throwable{
        ProbeDummy unit = new ProbeDummy();
        scenario("target-dummy", 80, () -> {
            TargetDummy block = (TargetDummy)Blocks.targetDummy;
            var build = put(block.new TargetDummyBuild(){
                @Override public void configure(Object value){ configured(null, value); }
            }, block, Team.sharded, 100f, 100f);
            unit.type = UnitTypes.dummy;
            unit.team = Team.sharded;
            unit.set(100f, 100f);
            build.unit = unit;
            row(STATE, build.unitTeam.id, build.resetTime, build.dummySize, build.reset, build.canPickup(), build.collide(null), build.collision(null));
            for(int i = 0; i < 140; i++){
                step();
                unit.remote = i > 100;
                if(i % 30 < 12) build.dummyHit(in.random(50f));
                if(i % 15 == 3) unit.set(100f + in.range(30f), 100f + in.range(30f));
                if(i % 4 == 0) unit.vel.scl(0.5f);
                if(i % 20 == 8) unit.vel.setZero();
                if(i % 25 == 6) build.configured(null, new int[]{in.random(1), in.random(1), in.random(-5, 200), in.random(-5, 400), Float.floatToIntBits(in.random(0.5f, 40f))});
                if(i == 50) build.configureInt(1, 1);
                if(i == 51) build.configured(null, new int[]{1, 2});
                if(i == 60) build.configureInt(0, build.dummyTeam());
                build.updateTile();
                row(STATE, build.time, build.reset, build.total, build.hits, build.dps, build.totalDisplay, build.timeDisplay, build.hitsDisplay);
                row(STATE, unit.x, unit.y, unit.vel.x, unit.vel.y, unit.armor, unit.team.id, unit.hitSize);
                if(i % 25 == 6){
                    Object[] values = new Object[6];
                    values[0] = STATE;
                    int[] config = (int[])build.config();
                    for(int j = 0; j < 5; j++) values[j + 1] = config[j];
                    row(values);
                    row(STATE, build.dummyTeam(), build.unitTeam.id);
                }
            }
            build.damage(50f);
            build.damage(50f, true);
            row(STATE, build.health);
            build.unit = null;
            saved(build);
            var other = put(block.new TargetDummyBuild(), block, Team.sharded, 100f, 100f);
            load(build, other, 0);
            row(STATE, (Integer)get(TargetDummy.TargetDummyBuild.class, "readUnitId", other), other.boosting, other.unitArmor, other.resetTime, other.dummySize, other.unitTeam.id);
        });

        // Its unit made, lost, and found again by the id it was saved with.
        ProbeDummy[] made = new ProbeDummy[4];
        for(int i = 0; i < made.length; i++){
            made[i] = new ProbeDummy();
            made[i].id = 9000 + i;
            made[i].here = false;
        }
        int[] next = {0};
        var constructor = UnitTypes.dummy.constructor;
        UnitTypes.dummy.constructor = () -> made[next[0]++];
        scenario("target-dummy-unit", 81, () -> {
            TargetDummy block = (TargetDummy)Blocks.targetDummy;
            var build = put(block.new TargetDummyBuild(){
                @Override public void configure(Object value){ configured(null, value); }
                @Override public void spawned(int id){ row(CALL, SPAWNED, id); super.spawned(id); }
            }, block, Team.crux, 100f, 100f);
            for(int i = 0; i < 24; i++){
                step();
                if(i == 4) build.unitTeam = Team.derelict;
                if(i == 6) build.unit.dead = true;
                if(i == 10) ((ProbeDummy)build.unit).here = false;
                // An id nothing has: a new unit is made.
                if(i == 14){ build.unit = null; build.readUnitId = 12345; }
                // One that is there: it is taken as it is.
                if(i == 18){
                    Groups.unit.add(made[1]);
                    made[1].here = true;
                    made[1].dead = false;
                    build.readUnitId = 9001;
                }
                int before = next[0];
                build.updateTile();
                Unit now = build.unit;
                row(STATE, next[0] - before, now.id, build.readUnitId, now.x, now.y, now.rotation, now.team.id, build.unitTeam.id,
                    ((TargetDummyUnit)now).building == build);
                if(i == 8) saved(build);
            }
            Groups.unit.remove(made[1]);
            // Each value set by its place in the config, and whose team its unit goes to.
            for(Team team : new Team[]{Team.crux, Team.sharded, Team.derelict, Team.all[255], Team.all[254]}){
                build.team = build.unitTeam = team;
                row(STATE, build.dummyTeam());
                build.configureInt(0, build.dummyTeam());
                row(STATE, build.unitTeam.id, build.dummyTeam());
            }
            build.team = build.unitTeam = Team.derelict;
            build.created();
            row(STATE, build.unitTeam.id);
            build.team = Team.crux;
            build.created();
            row(STATE, build.unitTeam.id);
            build.configureInt(1, 1);
            build.configureInt(2, 7);
            build.configureInt(3, 30);
            build.configureInt(4, Float.floatToIntBits(20f));
            row(STATE, build.boosting, build.unitArmor, build.resetTime, build.dummySize);
            // Hit a few times, and then left alone for longer than it remembers.
            for(int i = 0; i < 70; i++){
                step();
                if(i < 6) build.dummyHit(10f + i);
                build.updateTile();
                row(STATE, build.time, build.reset, build.total, build.hits, build.dps, build.totalDisplay, build.timeDisplay, build.hitsDisplay);
            }
        });
        UnitTypes.dummy.constructor = constructor;
    }
}

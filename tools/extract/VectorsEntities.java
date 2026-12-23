// Rodustry: original file (GPL-3.0).
// The entities lane's test vectors (docs/LANES.md): what upstream's entity code returns for fixed inputs, written to
// RODUSTRY_OUT/vectors/entity-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsEntities.java
//
// Floats are written as their bits (Float.floatToRawIntBits), so the specs compare them exactly.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import arc.util.pooling.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.async.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.entities.abilities.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.ai.*;
import mindustry.ai.types.*;
import mindustry.io.*;
import mindustry.entities.units.*;
import mindustry.logic.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.payloads.*;
import mindustry.world.meta.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsEntities{
    static final int seed = 20261223;

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);

        Vars.headless = true;
        Vars.net = new mindustry.net.Net(null);
        Vars.state = new GameState();
        Vars.content = new ContentLoader();
        Vars.content.createBaseContent();
        Vars.collisions = new EntityCollisions();
        Groups.init();

        save(dir, "collisions", collisions());
        save(dir, "groups", groups());
        save(dir, "base", base());
        save(dir, "async", async());

        launch();
        logEvents();
        try{
            if(wanted("units")) save(dir, "units", units());
            if(wanted("mapping")) save(dir, "mapping", mapping());
            if(wanted("blockunit")) save(dir, "blockunit", blockUnit());
            if(wanted("waves")) save(dir, "waves", waves());
            if(wanted("moments")) save(dir, "moments", moments());
            if(wanted("io")) save(dir, "io", io());
            if(wanted("players")) save(dir, "players", players());
            if(wanted("draws")) save(dir, "draws", draws());
            if(wanted("gaps")) save(dir, "gaps", gaps());
            if(wanted("looks")) save(dir, "looks", looks());
        }finally{
            Time.setDeltaProvider(() -> Math.min(Core.graphics.getDeltaTime() * 60f, 3f));
        }
    }

    /** RODUSTRY_ONLY=<name> writes one of the runs in a launched game, which is quicker while it is being written. */
    static boolean wanted(String name){
        String only = System.getenv("RODUSTRY_ONLY");
        return only == null || only.equals(name);
    }

    /** What happens to units is logged as it does. */
    static void logEvents(){
        Events.on(EventType.UnitDestroyEvent.class, e -> { if(log != null) log.row(EVENT, 0, e.unit.id); });
        Events.on(EventType.UnitDrownEvent.class, e -> { if(log != null) log.row(EVENT, 1, e.unit.id); });
        Events.on(EventType.PickupEvent.class, e -> { if(log != null) log.row(EVENT, 2, e.carrier.id, e.unit == null ? -1 : e.unit.id, e.build == null ? -1 : e.build.block.id); });
        Events.on(EventType.PayloadDropEvent.class, e -> { if(log != null) log.row(EVENT, 3, e.carrier.id, e.unit == null ? -1 : e.unit.id, e.build == null ? -1 : e.build.pos()); });
        Events.on(EventType.BlockBuildEndEvent.class, e -> { if(log != null) log.row(EVENT, 4, e.tile.pos(), e.breaking, e.tile.block().id); });
        Events.on(EventType.UnitChangeEvent.class, e -> { if(log != null) log.row(EVENT, 6, e.player.id, idOf(e.unit)); });
        Events.on(EventType.BuildSelectEvent.class, e -> { if(log != null) log.row(EVENT, 5, e.tile.pos(), e.breaking); });
    }

    static void save(java.nio.file.Path dir, String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve("entity-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    /** A JSON array of the values: floats as bits, booleans as 0 or 1. */
    static String row(Object... values){
        StringJoiner join = new StringJoiner(",", "[", "]");
        for(Object v : values){
            if(v instanceof Float f) join.add(Integer.toString(Float.floatToRawIntBits(f)));
            else if(v instanceof Boolean b) join.add(b ? "1" : "0");
            else join.add(String.valueOf(v));
        }
        return join.toString();
    }

    static String rows(Iterable<String> rows){
        return "[\n" + String.join(",\n", rows) + "\n]";
    }

    /** A bullet that logs what it hits instead of asking its type. */
    static class Probe extends Bullet{
        int name;
        boolean alive = true, once;
        Seq<Probe> targets;
        QuadTree<Probe> tree;
        List<String> log;

        @Override public void getCollisions(Cons<QuadTree> consumer){ consumer.get(tree); }
        @Override public boolean collides(Hitboxc other){ return ((Probe)other).name % 7 != name % 7; }
        @Override public boolean isAdded(){ return alive; }
        @Override public void collision(Hitboxc other, float x, float y){
            log.add(row(name, ((Probe)other).name, x, y));
            if(once) alive = false;
        }
    }

    static String collisions(){
        Rand rand = new Rand(seed);
        List<String> collide = new ArrayList<>(), moves = new ArrayList<>(), overlaps = new ArrayList<>(), hits = new ArrayList<>();

        Vec2 at = new Vec2();
        for(int i = 0; i < 400; i++){
            float[] a = new float[12];
            for(int j = 0; j < 12; j++){
                boolean size = j % 6 == 2 || j % 6 == 3, vel = j % 6 >= 4;
                a[j] = size ? rand.random(0.5f, 12f) : vel ? (rand.random(5) == 0 ? 0f : rand.range(30f)) : rand.range(20f);
            }
            at.set(-1f, -2f);
            boolean hit = EntityCollisions.collide(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], at);
            collide.add(row(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], hit, at.x, at.y));
        }

        // a 24x24 grid, solid outside it too; the spec makes it from the same bits
        int size = 24;
        boolean[] solid = new boolean[size * size];
        StringBuilder grid = new StringBuilder();
        for(int i = 0; i < solid.length; i++){
            solid[i] = rand.chance(0.18);
            grid.append(solid[i] ? '1' : '0');
        }
        EntityCollisions.SolidPred check = (x, y) -> x < 0 || y < 0 || x >= size || y >= size || solid[x + y * size];
        EntityCollisions collisions = new EntityCollisions();
        for(int i = 0; i < 40; i++){
            Bullet b = Bullet.create();
            b.hitSize = rand.random(1f, 30f);
            b.set(rand.random(0f, size * 8f), rand.random(0f, size * 8f));
            StringJoiner steps = new StringJoiner(",");
            steps.add(row(b.hitSize, b.x, b.y));
            for(int j = 0; j < 14; j++){
                float dx = rand.range(j % 3 == 0 ? 0.9f : 9f), dy = j % 5 == 0 ? 0f : rand.range(j % 4 == 0 ? 0.00005f : 14f);
                if(j == 13) dx = Float.NaN;
                boolean checked = j % 6 == 5;
                if(checked) collisions.moveCheck(b, dx, dy, check);
                else collisions.move(b, dx, dy, check);
                Rect rect = new Rect(rand.random(0f, size * 8f), rand.random(0f, size * 8f), rand.random(1f, 9f), rand.random(1f, 9f));
                steps.add(row(dx, dy, checked, b.x, b.y, rect.x, rect.y, rect.width, rect.height, collisions.overlapsTile(rect, check)));
            }
            moves.add("[" + steps + "]");
        }

        // entities that hit each other through a group's collide()
        for(int round = 0; round < 6; round++){
            List<String> log = new ArrayList<>(), made = new ArrayList<>();
            EntityGroup<Probe> group = new EntityGroup<>(Probe.class, true, false);
            group.resize(-50f, -50f, 300f, 300f);
            for(int i = 0; i < 40; i++){
                Probe p = new Probe();
                p.name = i;
                p.log = log;
                p.once = rand.chance(0.3);
                p.hitSize = rand.random(2f, 14f);
                p.lastX = rand.random(0f, round < 3 ? 200f : 50f); // the last rounds are crowded: several hits each
                p.lastY = rand.random(0f, round < 3 ? 200f : 50f);
                p.x = p.lastX + rand.range(40f);
                p.y = p.lastY + rand.range(40f);
                made.add(row(p.once, p.hitSize, p.lastX, p.lastY, p.x, p.y));
                group.add(p);
            }
            group.tree().fill(group.rawSeq());
            group.each(p -> p.tree = group.tree());
            collisions.collide(group);
            Vars.collisions.updatePhysics(group);
            List<String> after = new ArrayList<>();
            group.each(p -> after.add(row(p.deltaX, p.deltaY, p.lastX, p.lastY, p.deltaLen(), p.deltaAngle())));
            hits.add("{\"made\":" + rows(made) + ",\"log\":" + rows(log) + ",\"after\":" + rows(after) + "}");
        }

        return "{\"collide\":" + rows(collide) + ",\n\"grid\":\"" + grid + "\",\n\"moves\":" + rows(moves) + ",\n\"hits\":" + rows(hits) + "}\n";
    }

    static String ids(EntityGroup<? extends Entityc> group){
        StringJoiner join = new StringJoiner(",", "[", "]");
        for(int i = 0; i < group.size(); i++) join.add(Integer.toString(group.index(i).id()));
        return join.toString();
    }

    static String groups(){
        Rand rand = new Rand(seed + 1);
        List<String> steps = new ArrayList<>();
        List<String> changes = new ArrayList<>();
        EntityGroup<EffectState> group = new EntityGroup<>(EffectState.class, false, true, (e, i) -> changes.add(row(e.id(), i)));
        EffectState[] made = new EffectState[30];
        for(int i = 0; i < made.length; i++){
            made[i] = EffectState.create();
            made[i].id = i;
        }
        for(int i = 0; i < 400; i++){
            changes.clear();
            int op = rand.random(7), which = rand.random(made.length - 1), arg = 0;
            EffectState e = made[which];
            boolean in = group.contains(o -> o == e);
            String result = "0";
            switch(op){
                case 0, 1, 2 -> { if(!in) result = Integer.toString(group.addIndex(e)); }
                case 3 -> group.remove(e);
                case 4 -> { // its own index, or a wrong one
                    int own = group.rawSeq().indexOf(e);
                    arg = rand.chance(0.6) ? own : rand.random(-1, 32);
                    if(in) group.removeIndex(e, arg);
                }
                case 5 -> { // removes an entity while visiting
                    arg = rand.chance(0.4) ? which : rand.random(made.length - 1);
                    EffectState other = made[arg];
                    StringJoiner seen = new StringJoiner(",", "[", "]");
                    group.each(o -> {
                        seen.add(Integer.toString(o.id));
                        if(o == e){
                            int at = group.rawSeq().indexOf(other);
                            if(which % 2 == 0 && at != -1) group.removeIndex(other, at);
                            else group.remove(other);
                        }
                    });
                    result = seen.toString();
                }
                case 6 -> { // filtered
                    StringJoiner seen = new StringJoiner(",", "[", "]");
                    group.each(o -> o.id % 3 != 0, o -> seen.add(Integer.toString(o.id)));
                    result = seen.toString();
                }
                case 7 -> result = (group.getByID(which) == null ? 0 : 1) + "";
            }
            steps.add("[" + op + "," + which + "," + arg + "," + result + "," + ids(group) + "," + "[" + String.join(",", changes) + "]]");
        }

        // a quadtree's answers, in order
        EntityGroup<Bullet> spatial = new EntityGroup<>(Bullet.class, true, false);
        spatial.resize(0f, 0f, 400f, 400f);
        List<String> boxes = new ArrayList<>(), queries = new ArrayList<>();
        for(int i = 0; i < 60; i++){
            Bullet b = Bullet.create();
            b.id = i;
            b.hitSize = rand.random(1f, 20f);
            b.set(rand.random(-20f, 420f), rand.random(-20f, 420f));
            boxes.add(row(b.hitSize, b.x, b.y));
            spatial.add(b);
        }
        Vars.collisions.updatePhysics(spatial);
        for(int i = 0; i < 40; i++){
            float x = rand.random(0f, 400f), y = rand.random(0f, 400f), w = rand.random(1f, 200f), h = rand.random(1f, 200f);
            StringJoiner found = new StringJoiner(",", "[", "]");
            spatial.intersect(x, y, w, h).each(b -> found.add(Integer.toString(b.id)));
            queries.add("[" + Float.floatToRawIntBits(x) + "," + Float.floatToRawIntBits(y) + "," + Float.floatToRawIntBits(w) + "," + Float.floatToRawIntBits(h) + "," + found + "]");
        }

        return "{\"steps\":" + rows(steps) + ",\n\"boxes\":" + rows(boxes) + ",\n\"queries\":" + rows(queries) + "}\n";
    }

    static String state(EffectState e){
        return row(e.x, e.y, e.rotation, e.offsetX, e.offsetY, e.offsetPos, e.offsetRot, e.time, e.fin(), e.fout(), e.fout(0.3f),
            e.fslope(), e.finpow(), e.foutpow(), e.finpowdown(), e.foutpowdown(), e.isAdded(), Groups.draw.size(), Groups.effect.size());
    }

    /** A unit without a type: its merged update runs velocity, building and health, then stops where it needs one. */
    static class Body extends UnitEntity{
        @Override public EntityCollisions.SolidPred solidity(){ return null; }
        @Override public void validatePlans(){}
        @Override public void updateBuildLogic(){}
        @Override public int itemCapacity(){ return 30; }
    }

    /** Runs a merged update up to where it needs a unit type. */
    static void updateUntilType(Unit u){
        float before = u.hitTime;
        try{
            u.update();
        }catch(NullPointerException e){
            if(u.hitTime == before) throw new IllegalStateException("the update stopped before health", e);
            return;
        }
        throw new IllegalStateException("a unit without a type updated");
    }

    static String base(){
        Rand rand = new Rand(seed + 2);
        List<String> children = new ArrayList<>(), bodies = new ArrayList<>();

        for(int i = 0; i < 12; i++){
            // a unit has a rotation, and a position with a team doesn't
            Posc parent = i % 4 == 3 ? PosTeam.create() : UnitEntity.create();
            parent.set(rand.range(500f), rand.range(500f));
            float parentRotation = rand.random(360f);
            if(parent instanceof Rotc r) r.rotation(parentRotation);
            EffectState e = EffectState.create();
            e.set(parent.x() + rand.range(20f), parent.y() + rand.range(20f));
            e.rotation = rand.random(360f);
            e.lifetime = rand.random(3f, 12f);
            e.rotWithParent = i % 2 == 0;
            e.parent = i == 1 ? null : parent;
            StringJoiner steps = new StringJoiner(",");
            steps.add(row(parent instanceof Rotc, e.parent != null, parent.x(), parent.y(), parentRotation, e.x, e.y, e.rotation, e.lifetime, e.rotWithParent));
            e.add();
            e.add();
            steps.add(state(e));
            for(int j = 0; j < 14 && e.isAdded(); j++){
                Time.delta = rand.random(0.2f, 2.5f);
                parent.trns(rand.range(9f), rand.range(9f));
                float turn = rand.range(40f);
                if(parent instanceof Rotc r) r.rotation(r.rotation() + turn);
                e.update();
                steps.add("[" + row(Time.delta, parent.x(), parent.y(), turn) + "," + state(e) + "]");
            }
            if(e.isAdded()) e.remove();
            children.add("[" + steps + "]");
        }
        Time.delta = 1f;

        // health, velocity and mass, on a unit's own components
        for(int i = 0; i < 60; i++){
            UnitEntity u = UnitEntity.create();
            u.health = rand.range(200f);
            u.maxHealth = rand.random(1f, 200f);
            u.hitSize = rand.random(1f, 40f);
            u.vel.set(rand.range(3f), rand.range(3f));
            u.set(rand.range(300f), rand.range(300f));
            float a = rand.range(50f), b = rand.range(50f), amount = rand.range(90f);
            String in = row(u.health, u.maxHealth, u.hitSize, u.vel.x, u.vel.y, u.x, u.y, a, b, amount);
            StringJoiner steps = new StringJoiner(",");
            steps.add(in);
            steps.add(row(u.healthf(), u.damaged(), u.mass(), u.moving()));
            u.heal(amount);
            float healed = u.health;
            u.healFract(a / 100f);
            float fraction = u.health;
            u.impulse(a, b);
            float ix = u.vel.x, iy = u.vel.y;
            u.impulseNet(Tmp.v1.set(b, a));
            float nx = u.vel.x, ny = u.vel.y;
            u.velAddNet(a, b);
            u.move(a / 7f, b / 7f);
            Rect tile = new Rect(), box = new Rect();
            u.hitboxTile(tile);
            u.hitbox(box);
            steps.add(row(healed, fraction, ix, iy, nx, ny, u.vel.x, u.vel.y, u.x, u.y, tile.x, tile.y, tile.width, box.x, box.y, box.width,
                u.dst(a, b), u.angleTo(a, b), u.within(a, b, 250f), u.dst2(a, b), World.toTile(u.x), u.tileX(), u.tileY()));
            u.heal();
            steps.add(row(u.health));
            bodies.add("[" + steps + "]");
        }

        // velocity's and health's updates, in the merged one
        List<String> updates = new ArrayList<>();
        for(int i = 0; i < 40; i++){
            Body u = new Body();
            u.hitTime = i == 0 ? 9f : rand.random(1f);
            u.drag = rand.random(0.5f);
            u.vel.set(i % 5 == 0 ? 0.0000001f : rand.range(4f), i % 7 == 0 ? 0.0000001f : rand.range(4f));
            u.set(rand.range(300f), rand.range(300f));
            Time.delta = i == 0 ? 1f : rand.random(0.1f, 3f);
            String in = row(Time.delta, u.hitTime, u.drag, u.vel.x, u.vel.y, u.x, u.y);
            updateUntilType(u);
            updates.add("[" + in + "," + row(u.hitTime, u.vel.x, u.vel.y, u.x, u.y) + "]");
        }
        Time.delta = 1f;

        // the stack a unit carries: { op, item, amount, delta, result } and then what it holds
        List<String> stacks = new ArrayList<>();
        Body carrier = new Body();
        Seq<mindustry.type.Item> items = Vars.content.items();
        for(int i = 0; i < 160; i++){
            int op = rand.random(5), amount = rand.random(-5, 40);
            mindustry.type.Item item = items.get(rand.random(2));
            Time.delta = rand.random(0.1f, 3f);
            int result = 0;
            switch(op){
                case 0 -> carrier.addItem(item, amount);
                case 1 -> carrier.addItem(item);
                case 2 -> result = carrier.acceptsItem(item) ? 1 : 0;
                case 3 -> result = carrier.maxAccepted(item);
                case 4 -> {
                    if(amount < 5) carrier.clearItem();
                    else carrier.stack.amount = amount;
                }
                case 5 -> {}
            }
            updateUntilType(carrier);
            stacks.add(row(op, item.id, amount, Time.delta, result, carrier.item().id, carrier.stack.amount, carrier.hasItem(), carrier.itemTime));
        }
        Time.delta = 1f;

        // synced fields: where a unit goes with no spacing yet, long after an update, and after each snap
        List<String> sync = new ArrayList<>();
        for(int i = 0; i < 30; i++){
            UnitEntity u = UnitEntity.create();
            u.x = rand.range(400f);
            u.y = rand.range(400f);
            u.rotation = rand.random(360f);
            java.nio.FloatBuffer buffer = java.nio.FloatBuffer.allocate(3);
            float rotation = rand.random(360f), x = rand.range(400f), y = rand.range(400f);
            buffer.put(rotation).put(x).put(y).flip();
            StringJoiner steps = new StringJoiner(",");
            steps.add(row(u.rotation, u.x, u.y, rotation, x, y));
            u.readSyncManual(buffer);
            steps.add(row(u.rotation, u.x, u.y));
            u.lastUpdated = 1; // decades before the clock's time: as far as interpolation goes
            u.updateSpacing = 16;
            u.interpolate();
            steps.add(row(u.rotation, u.x, u.y));
            if(i % 2 == 0) u.snapSync(); else u.snapInterpolation();
            u.lastUpdated = 1;
            u.interpolate();
            steps.add(row(u.rotation, u.x, u.y));
            buffer.clear();
            u.writeSyncManual(buffer);
            steps.add(row(buffer.get(0), buffer.get(1), buffer.get(2)));
            u.updateSpacing = 0;
            buffer.clear();
            buffer.put(rotation + 1f).put(x + 1f).put(y + 1f).flip();
            u.lastUpdated = 0;
            u.readSyncManual(buffer);
            u.interpolate();
            steps.add(row(u.rotation, u.x, u.y));
            sync.add("[" + steps + "]");
        }
        return "{\"children\":" + rows(children) + ",\n\"bodies\":" + rows(bodies) + ",\n\"updates\":" + rows(updates)
            + ",\n\"stacks\":" + rows(stacks) + ",\n\"sync\":" + rows(sync) + "}\n";
    }

    /** A unit whose place in the world and layer the script sets. */
    static class Walker extends UnitEntity{
        boolean alive = true;
        int layer;
        @Override public boolean isAdded(){ return alive; }
        @Override public int collisionLayer(){ return layer; }
    }

    static Object field(Object of, String name) throws Exception{
        var field = of.getClass().getDeclaredField(name);
        field.setAccessible(true);
        return field.get(of);
    }

    static String async() throws Exception{
        Rand rand = new Rand(seed + 3);
        Vars.world = new World();
        Vars.world.resize(30, 20);
        Core.graphics = new arc.mock.MockGraphics(); // the physics' timings ask it for the frame
        Vars.mainExecutor = java.util.concurrent.Executors.newFixedThreadPool(2);

        // one layer's world: { x, y, radius, mass, local } for each body, then their places after each update
        List<String> worlds = new ArrayList<>();
        for(int i = 0; i < 8; i++){
            PhysicsProcess.PhysicsWorld world = new PhysicsProcess.PhysicsWorld(Vars.world.getQuadBounds(new Rect()));
            ((Rand)field(world, "rand")).setSeed(i);
            Seq<PhysicsProcess.PhysicsWorld.PhysicsBody> bodies = new Seq<>();
            StringJoiner made = new StringJoiner(",", "[", "]");
            float spread = i % 2 == 0 ? 60f : 25f;
            for(int j = 0; j < 24; j++){
                var body = new PhysicsProcess.PhysicsWorld.PhysicsBody();
                // some stand exactly on the one before
                boolean stacked = j > 0 && rand.chance(0.2);
                body.x = stacked ? bodies.peek().x : rand.random(spread);
                body.y = stacked ? bodies.peek().y : rand.random(spread);
                body.radius = rand.random(1f, 10f);
                body.mass = rand.random(1f, 500f);
                body.local = i < 6 || rand.chance(0.5);
                bodies.add(body);
                world.add(body);
                made.add(row(body.x, body.y, body.radius, body.mass, body.local));
            }
            StringJoiner steps = new StringJoiner(",", "[", "]");
            for(int step = 0; step < 8; step++){
                if(step == 5){
                    world.remove(bodies.get(3));
                }
                world.update();
                List<Object> places = new ArrayList<>();
                for(var body : bodies){
                    places.add(body.x);
                    places.add(body.y);
                }
                steps.add(row(places.toArray()));
            }
            worlds.add("{\"made\":" + made + ",\"steps\":" + steps + "}");
        }

        // the whole process: units that walk, change layer, leave and join
        List<String> frames = new ArrayList<>();
        PhysicsProcess physics = new PhysicsProcess();
        physics.init();
        Object[] layers = (Object[])field(physics, "physics");
        for(int i = 0; i < layers.length; i++) ((Rand)field(layers[i], "rand")).setSeed(i);
        List<Walker> walkers = new ArrayList<>();
        for(int frame = 0; frame < 60; frame++){
            StringJoiner did = new StringJoiner(",", "[", "]");
            if(frame < 20 || frame % 4 == 0){
                Walker w = new Walker();
                w.hitSize = rand.random(4f, 30f);
                w.x = rand.random(80f);
                w.y = rand.random(80f);
                w.layer = rand.random(3);
                if(!walkers.isEmpty() && rand.chance(0.3)){ // exactly on the last one
                    Walker last = walkers.get(walkers.size() - 1);
                    w.x = last.x;
                    w.y = last.y;
                    w.layer = last.layer;
                }
                walkers.add(w);
                physics.add(w);
                physics.add(w); // a second time does nothing
                did.add("[0," + row(w.hitSize, w.x, w.y, w.layer) + "]");
            }
            for(int i = 0; i < walkers.size(); i++){
                Walker w = walkers.get(i);
                if(rand.chance(0.2)){
                    float dx = rand.range(5f), dy = rand.range(5f);
                    w.x += dx;
                    w.y += dy;
                    did.add("[1," + i + "," + row(w.x, w.y) + "]");
                }
                if(rand.chance(0.05)){
                    w.layer = rand.random(3);
                    did.add("[2," + i + "," + w.layer + "]");
                }
                if(frame > 15 && rand.chance(0.02)){
                    w.alive = false;
                    did.add("[3," + i + "]");
                }
            }
            physics.begin();
            List<Object> places = new ArrayList<>();
            for(Walker w : walkers){
                places.add(w.x);
                places.add(w.y);
                places.add(w.hasPhysicsRef);
            }
            frames.add("[" + did + "," + row(places.toArray()) + "]");
        }
        Vars.mainExecutor.shutdown();

        // avoidance: the units of an AI team, then the tiles marked in the buffer the pathfinder reads that frame
        List<String> avoided = new ArrayList<>();
        Vars.state.rules.waves = true;
        Teams.TeamData data = Vars.state.teams.get(Vars.state.rules.waveTeam);
        Vars.state.teams.present.add(data);
        AvoidanceProcess avoidance = new AvoidanceProcess();
        avoidance.init();
        for(int frame = 0; frame < 24; frame++){
            data.units.clear();
            StringJoiner units = new StringJoiner(",", "[", "]");
            int count = frame % 8 >= 6 ? 0 : rand.random(1, 8);
            for(int i = 0; i < count; i++){
                Walker w = new Walker();
                w.id = rand.random(1, 100000);
                w.hitSize = rand.random(1f, 60f);
                w.x = rand.random(-20f, 260f);
                w.y = rand.random(-20f, 180f);
                w.layer = rand.chance(0.8) ? 0 : rand.random(1, 3);
                data.units.add(w);
                units.add(row(w.id, w.hitSize, w.x, w.y, w.layer));
            }
            int[] marks;
            boolean ran = avoidance.shouldProcess();
            avoidance.begin();
            if(ran) avoidance.process();
            marks = avoidance.getAvoidance();
            StringJoiner marked = new StringJoiner(",", "[", "]");
            if(marks != null){
                for(int i = 0; i < marks.length; i++){
                    if(marks[i] != 0) marked.add(i + "," + marks[i]);
                }
            }
            avoided.add("[" + units + "," + (marks == null ? 0 : 1) + "," + marked + "]");
        }
        return "{\"worlds\":" + rows(worlds) + ",\n\"frames\":" + rows(frames) + ",\n\"avoidance\":" + rows(avoided) + "}\n";
    }

    /** Starts Mindustry headless, then stops its loop so this thread steps it (VectorsWorld.launch). */
    static void launch() throws Exception{
        boolean[] begins = {false};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-entities").toFile()));
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                Vars.headless = true;
                Vars.net = new mindustry.net.Net(null);
                Vars.tree = new FileTree();
                Vars.init();
                Vars.world = new World();
                Vars.content.createBaseContent();
                add(Vars.logic = new Logic());
                add(Vars.netServer = new NetServer());
                Vars.content.init();
            }

            @Override
            public void init(){
                super.init();
                begins[0] = true;
                Thread.currentThread().interrupt();
            }
        };
        new HeadlessApplication(core, t -> {
            if(!begins[0]) error[0] = t;
        });
        while(!begins[0]){
            if(error[0] != null) throw new RuntimeException(error[0]);
            Thread.sleep(10);
        }
        Thread.sleep(100);
        // the loop's end shut this down
        Vars.mainExecutor = Threads.executor("Main Executor", OS.cores);
    }

    static int bits(Object v){
        if(v instanceof Float f) return Float.floatToRawIntBits(f);
        if(v instanceof Boolean b) return b ? 1 : 0;
        return ((Number)v).intValue();
    }

    /** A log of ints. Every value goes into an FNV-1a hash; the first rows and one in step are kept to read. */
    static class Log{
        final int step;
        int hash = 0x811c9dc5, rows = 0;
        List<String> kept = new ArrayList<>();

        Log(int step){ this.step = step; }

        void row(Object... values){
            StringJoiner join = new StringJoiner(",", "[", "]");
            for(Object v : values){
                int b = bits(v);
                for(int i = 0; i < 4; i++) hash = (hash ^ ((b >>> (i * 8)) & 255)) * 0x01000193;
                join.add(Integer.toString(b));
            }
            // [its index, the hash after it, its values]
            if(rows < 6 || rows % step == 0) kept.add("[" + rows + "," + hash + "," + join + "]");
            rows++;
        }

        String json(){
            return "{\"rows\": " + rows + ", \"hash\": " + hash + ", \"kept\": [" + String.join(",", kept) + "]}";
        }
    }

    // What a row is: its first value.
    static final int OP = 1, UNIT = 2, COMP = 3, LEG = 4, EVENT = 5, ASK = 6, SENSE = 7, TILE = 8, END = 9;

    static Log log;

    static final int MAP = 50, TICKS = 260;
    static final LAccess[] SENSORS = {LAccess.totalItems, LAccess.itemCapacity, LAccess.rotation, LAccess.health, LAccess.shield, LAccess.maxHealth,
        LAccess.flying, LAccess.x, LAccess.y, LAccess.velocityX, LAccess.velocityY, LAccess.dead, LAccess.team, LAccess.shooting, LAccess.boosting,
        LAccess.range, LAccess.shootX, LAccess.shootY, LAccess.mining, LAccess.mineX, LAccess.mineY, LAccess.buildX, LAccess.buildY, LAccess.armor,
        LAccess.flag, LAccess.speed, LAccess.controlled, LAccess.payloadCount, LAccess.totalPayload, LAccess.payloadCapacity, LAccess.size,
        LAccess.selectedRotation, LAccess.cameraX, LAccess.ammo, LAccess.heat};

    /** Seeds what pushes units on one spot apart, as the port does (PhysicsProcess.luau): upstream leaves it unseeded. */
    static void seedPhysics() throws Exception{
        var worlds = PhysicsProcess.class.getDeclaredField("physics");
        worlds.setAccessible(true);
        Object[] physics = (Object[])worlds.get(Vars.unitPhysics);
        // upstream's reset() keeps these: a unit an earlier run added, and never ran, would be a body in this one's world
        ((Seq<?>)field(Vars.unitPhysics, "pendingAdds")).clear();
        for(int i = 0; i < physics.length; i++) ((Rand)field(physics[i], "rand")).setSeed(i);
    }

    /** A map with ponds, tar, slag, ore, walls of stone, both teams' cores and some buildings. */
    static void makeMap(Rand rand) throws Exception{
        Vars.logic.reset();
        Groups.clear();
        Time.clear();
        Tiles tiles = Vars.world.resize(MAP, MAP);
        Vars.world.beginMapLoad();
        tiles.fill();
        for(Tile tile : tiles) tile.setFloor(Blocks.stone.asFloor());
        Block[] floors = {Blocks.deepwater, Blocks.deepwater, Blocks.water, Blocks.sandWater, Blocks.tar, Blocks.slag, Blocks.ice, Blocks.sand, Blocks.deepTaintedWater};
        for(int i = 0; i < 27; i++){
            Block floor = floors[i % floors.length];
            int cx = rand.random(MAP - 1), cy = rand.random(MAP - 1), r = rand.random(2, 5);
            for(int x = cx - r; x <= cx + r; x++){
                for(int y = cy - r; y <= cy + r; y++){
                    Tile tile = Vars.world.tile(x, y);
                    if(tile != null && (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r) tile.setFloor(floor.asFloor());
                }
            }
        }
        Block[] overlays = {Blocks.oreCopper, Blocks.oreLead, Blocks.oreTitanium, Blocks.oreCoal};
        for(int i = 0; i < 260; i++){
            Tile tile = Vars.world.tile(rand.random(MAP - 1), rand.random(MAP - 1));
            if(!tile.floor().isLiquid) tile.setOverlay(overlays[i % overlays.length]);
        }
        Vars.world.tile(3, MAP - 4).setOverlay(Blocks.spawn);
        Block[] walls = {Blocks.stoneWall, Blocks.stoneWall, Blocks.boulder, Blocks.sandWall};
        for(int i = 0; i < 200; i++) Vars.world.tile(rand.random(MAP - 1), rand.random(MAP - 1)).setBlock(walls[i % walls.length]);
        Vars.world.tile(12, 12).setBlock(Blocks.coreShard, Team.sharded, 0);
        Vars.world.tile(37, 36).setBlock(Blocks.coreShard, Team.crux, 0);
        for(int i = 0; i < 90; i++){
            Tile tile = Vars.world.tile(rand.random(1, MAP - 3), rand.random(1, MAP - 3));
            Block block = i % 5 == 0 ? Blocks.titaniumWallLarge : i % 5 == 1 ? Blocks.copperWall : i % 5 == 2 ? Blocks.thoriumWall : i % 5 == 3 ? Blocks.copperWallLarge : Blocks.titaniumWall;
            Team team = Team.get(rand.random(1, 2));
            boolean free = true;
            for(int x = 0; x < block.size; x++) for(int y = 0; y < block.size; y++) free &= tile.nearby(x, y).build == null;
            if(free) tile.setBlock(block, team, 0);
        }
        Vars.world.endMapLoad();
        seedPhysics();
        for(Team team : new Team[]{Team.sharded, Team.crux}){
            for(Item item : Vars.content.items()) team.core().items.set(item, 500);
        }
        Vars.state.set(GameState.State.playing);
    }

    /** An AI that leaves its unit to the run. Carriers take only units that have one. */
    static class IdleAI extends AIController{
        @Override public void updateUnit(){}
    }

    /** Takes a unit's AI away, and the weapons that shoot by themselves or at death: bullets have vectors of their own. */
    static void tame(Unit u){
        if(!(u.controller() instanceof IdleAI)) u.controller(new IdleAI());
        List<WeaponMount> kept = new ArrayList<>();
        for(WeaponMount m : u.mounts) if(m.weapon.controllable && !m.weapon.alwaysShooting && !m.weapon.shootOnDeath) kept.add(m);
        if(kept.size() != u.mounts.length) u.mounts = kept.toArray(new WeaponMount[0]);
    }

    static Unit make(UnitType type, Team team, float x, float y, Rand rand){
        Unit u = type.create(team);
        tame(u);
        u.set(x, y);
        u.rotation = rand.random(360f);
        if(u instanceof BuildingTetherc t) t.building(team.core());
        if(u instanceof TargetDummyUnit t) t.building = team.core();
        u.add();
        return u;
    }

    static void logUnit(Unit u){
        log.row(UNIT, u.id, u.type.id, u.x, u.y, u.rotation, u.vel.x, u.vel.y, u.health, u.shield, u.elevation, u.drownTime, u.drag, u.hitTime, u.healTime,
            u.speedMultiplier, u.healthMultiplier, u.armor, u.stack.item.id, u.stack.amount, u.splashTimer, u.mineTimer, u.mineTile == null ? -1 : u.mineTile.pos(),
            u.plans.size, u.buildAlpha, u.dead, u.statusBits().length(), u.team.id, u.isShooting, u.deltaX, u.deltaY, u.shieldAlpha, u.disarmed);
        if(u instanceof Mechc m) log.row(COMP, 0, m.baseRotation(), m.walkTime(), m.walkExtension());
        if(u instanceof Legsc l){
            log.row(COMP, 1, l.baseRotation(), l.totalLength(), l.moveSpace(), l.curMoveOffset().x, l.curMoveOffset().y, l.lastDeepFloor() == null);
            for(Leg leg : l.legs()) log.row(LEG, leg.joint.x, leg.joint.y, leg.base.x, leg.base.y, leg.group, leg.moving, leg.stage);
        }
        if(u instanceof Tankc t) log.row(COMP, 2, t.treadTime(), t.walked(), t.lastDeepFloor() == null);
        if(u instanceof Crawlc c) log.row(COMP, 3, c.segmentRot(), c.crawlTime(), c.lastCrawlSlowdown(), c.lastDeepFloor() == null);
        if(u instanceof TimedKillc t) log.row(COMP, 4, t.time(), t.lifetime());
        if(u instanceof Payloadc p){
            log.row(COMP, 5, p.payloads().size, p.payloadUsed());
            for(Payload pay : p.payloads()) log.row(COMP, 6, pay.x(), pay.y(), pay.rotation(), pay.size(), pay instanceof UnitPayload up ? up.unit.health : ((BuildPayload)pay).build.health);
        }
        if(u.plans.size > 0){
            BuildPlan plan = u.plans.first();
            log.row(COMP, 7, plan.x, plan.y, plan.breaking, plan.progress, plan.stuck, plan.initialized);
        }
    }

    /** What a unit answers. */
    static void ask(Unit u, Rand rand){
        Tile on = u.tileOn();
        log.row(ASK, u.speed(), u.floorSpeedMultiplier(), u.canDrown(), u.canShoot(), u.isFlying(), u.isGrounded(), u.physicSize(), u.isBuilding() ? -1f : u.clipSize(), u.prefRotation(),
            u.bounds(), u.collisionLayer(), u.solidity() == null, u.canPassOn(), u.canLand(), u.range(), u.moving(), u.isAI(), u.isCommandable(), u.allowCommand(),
            u.count(), u.cap(), u.isValid(), u.killable(), u.hittable(), u.targetable(Team.crux), u.playerControllable(), u.isMissile(), u.hasWeapons(),
            u.isEnemy(), u.itemCapacity(), u.canMine(), u.offloadImmediately(), u.mining(), u.canBuild(), u.activelyBuilding(), u.isBuilding(),
            u.floorOn().id, on == null ? -1 : on.pos(), u.onSolid(), u.isPathImpassable(rand.random(MAP), rand.random(MAP)), u.damaged(), u.healthf(),
            u.canMine(Items.titanium), u.drownFloor() == null ? -1 : u.drownFloor().id, u.closestCore() == null ? -1 : u.closestCore().pos(),
            u.closestEnemyCore() == null ? -1 : u.closestEnemyCore().pos(), u.checkTarget(true, false), u.checkTarget(false, true), u.ammof());
        for(int i = 0; i < 4; i++){
            LAccess sensor = SENSORS[rand.random(SENSORS.length - 1)];
            log.row(SENSE, sensor.ordinal(), (float)u.sense(sensor));
        }
        Item item = Vars.content.item(rand.random(6));
        log.row(SENSE, (float)u.sense(item), (float)u.sense(StatusEffects.wet), (float)u.sense(UnitTypes.dagger), (float)u.sense(Blocks.copperWall),
            u.senseObject(LAccess.type) == u.type, u.senseObject(LAccess.firstItem) == null, u.senseObject(LAccess.payloadType) == null);
    }

    static final StatusEffect[] statuses(){
        return new StatusEffect[]{StatusEffects.wet, StatusEffects.burning, StatusEffects.freezing, StatusEffects.overdrive, StatusEffects.slow,
            StatusEffects.electrified, StatusEffects.boss, StatusEffects.tarred, StatusEffects.disarmed, StatusEffects.unmoving};
    }

    static int spot(Rand rand){ return rand.random(MAP * 8); }

    /** What is done to a unit on a job, by act's numbers: anything, building, mining and carrying. */
    static final int[][] JOBS = {{}, {13, 13, 13, 14, 15, 16, 0}, {11, 11, 31, 31, 10, 0}, {17, 17, 18, 18, 19, 19, 20, 0, 23}};

    /** One thing done to a unit, by the player, an enemy or its AI. */
    static void act(Unit u, Rand rand, int job){
        int[] jobs = JOBS[job];
        int op = job == 0 ? rand.random(30) : jobs[rand.random(jobs.length - 1)];
        log.row(OP, op);
        Team other = u.team == Team.sharded ? Team.crux : Team.sharded;
        switch(op){
            case 0 -> u.impulse(rand.range(400f), rand.range(400f));
            case 1 -> u.damage(rand.random(u.maxHealth * 0.4f));
            case 2 -> u.damagePierce(rand.random(u.maxHealth * 0.2f));
            case 3 -> u.heal(rand.random(u.maxHealth * 0.5f));
            case 4 -> u.healFract(rand.random(0.3f));
            case 5 -> u.damageContinuous(rand.random(20f));
            case 6, 7 -> u.apply(statuses()[rand.random(statuses().length - 1)], rand.random(200f));
            case 8 -> u.unapply(statuses()[rand.random(statuses().length - 1)]);
            case 9 -> {
                Item item = Vars.content.item(rand.random(3));
                if(u.acceptsItem(item)) u.addItem(item, Math.min(rand.random(1, 20), u.maxAccepted(item)));
            }
            case 10 -> u.clearItem();
            case 11, 12 -> {
                int tx = u.tileX(), ty = u.tileY();
                Tile best = null;
                for(int i = 0; i < 40 && best == null; i++){
                    Tile tile = Vars.world.tile(tx + rand.random(-7, 7), ty + rand.random(-7, 7));
                    if(tile != null && u.validMine(tile)) best = tile;
                }
                u.mineTile = best;
                log.row(TILE, best == null ? -1 : best.pos());
            }
            case 13, 14, 15 -> {
                Block[] blocks = {Blocks.copperWall, Blocks.titaniumWall, Blocks.copperWallLarge, Blocks.thoriumWall};
                int bx = u.tileX() + rand.random(-6, 6), by = u.tileY() + rand.random(-6, 6);
                Tile tile = Vars.world.tile(bx, by);
                BuildPlan plan = rand.random(2) == 0 && tile != null && tile.build != null ? new BuildPlan(tile.build.tileX(), tile.build.tileY())
                    : new BuildPlan(bx, by, rand.random(3), blocks[rand.random(3)]);
                u.addBuild(plan, rand.random(1) == 0);
                log.row(TILE, plan.x, plan.y, plan.breaking);
            }
            case 16 -> { if(rand.random(3) == 0) u.clearBuilding(); else u.updateBuilding = !u.updateBuilding; }
            case 17 -> {
                if(u instanceof Payloadc p){
                    Unit target = Units.closest(u.team, u.x, u.y, 60f, o -> o != u && p.canPickup(o));
                    log.row(TILE, target == null ? -1 : target.id);
                    if(target != null) Call.pickedUnitPayload(u, target);
                }
            }
            case 18 -> {
                if(u instanceof Payloadc p){
                    Building near = null;
                    for(int i = 0; i < 40 && near == null; i++){
                        Building b = Vars.world.build(u.tileX() + rand.random(-5, 5), u.tileY() + rand.random(-5, 5));
                        if(b != null && p.canPickup(b)) near = b;
                    }
                    log.row(TILE, near == null ? -1 : near.pos());
                    if(near != null) Call.pickedBuildPayload(u, near, true);
                }
            }
            case 19, 20 -> {
                if(u instanceof Payloadc p){
                    log.row(TILE, p.canDropPayload());
                    if(rand.random(1) == 0) log.row(TILE, p.dropLastPayload());
                    else Call.payloadDropped(u, u.x + rand.range(20f), u.y + rand.range(20f));
                }
            }
            case 21, 22 -> { u.set(spot(rand), spot(rand)); }
            case 23 -> u.elevation = rand.random(1f);
            case 24 -> u.shield = rand.random(60f);
            case 25 -> u.setProp(LAccess.health, rand.random(u.maxHealth) + 0.3);
            case 26 -> { u.setProp(LAccess.velocityX, rand.range(20f)); u.setProp(LAccess.speed, rand.random(2f)); u.setProp(LAccess.armor, rand.random(9f)); }
            case 27 -> { u.setProp(Items.lead, rand.random(30f)); u.setProp(StatusEffects.wet, rand.random(3f)); u.setProp(LAccess.flag, 1.5); }
            case 28 -> { if(rand.random(2) == 0) u.kill(); }
            case 29 -> u.set(rand.random(1) == 0 ? -rand.random(400f) : MAP * 8 + rand.random(400f), spot(rand));
            case 31 -> {
                // as if it had mined for a while
                Item item = u.getMineResult(u.mineTile);
                if(item != null && u.acceptsItem(item)) u.addItem(item, rand.random(1, u.maxAccepted(item)));
            }
            default -> { u.setProp(LAccess.team, other.id); if(u instanceof BuildingTetherc t) t.building(other.core()); if(u instanceof TargetDummyUnit t) t.building = other.core(); }
        }
    }

    /** How a unit is told to move for a while. */
    static void steer(Unit u, int mode, Vec2 vec, float angle){
        switch(mode){
            case 0 -> u.moveAt(vec);
            case 1, 2 -> u.movePref(vec);
            case 3 -> u.approach(vec);
            case 4 -> { u.rotateMove(vec); u.updateBoosting(true); }
            case 5 -> { u.movePref(vec); u.lookAt(angle); u.updateBoosting(false); }
            case 6 -> { u.moveAt(vec, 0.2f); u.lookAt(vec.x * 1000f, vec.y * 1000f); }
            default -> {}
        }
    }

    static String unitCase(UnitType type, int job, int caseSeed, float delta) throws Exception{
        Rand rand = new Rand(caseSeed);
        log = new Log(37);
        Mathf.rand.setSeed(caseSeed);
        Time.clear();
        Time.time = 0f;
        // PayloadComp.canDropPayload reads what this was last used for
        Tmp.v1.setZero();
        Time.setDeltaProvider(() -> delta);
        Groups.unit.each(Unit::remove);
        Groups.unit.clear();
        var last = EntityGroup.class.getDeclaredField("lastId");
        last.setAccessible(true);
        last.setInt(null, 5000);
        Vars.state.rules = new Rules();
        Rules rules = Vars.state.rules;
        rules.unitCap = 1000;
        rules.waves = rand.random(1) == 0;
        rules.infiniteResources = rand.random(4) == 0;
        rules.unitPayloadsExplode = rand.random(2) == 0;
        rules.unitCrashDamageMultiplier = rand.random(1f);
        rules.teams.get(Team.sharded).unitDamageMultiplier = 1.5f;
        rules.dragMultiplier = rand.random(3) == 0 ? 0.5f : 1f;
        rules.dropZoneRadius = 80f;
        // the usual radius would cover the map
        rules.enemyCoreBuildRadius = 60f;
        if(rand.random(4) == 0){
            rules.limitMapArea = true;
            rules.limitX = 3; rules.limitY = 4; rules.limitWidth = 40; rules.limitHeight = 38;
        }

        Unit u = null;
        int mode = 0, left = 0;
        Vec2 vec = new Vec2();
        float angle = 0f;
        for(int tick = 0; tick < TICKS; tick++){
            Time.update();
            for(Unit o : Groups.unit) tame(o);
            if(u == null || !u.isAdded()){
                if(tick > TICKS - 40) break;
                Team team = Team.get(rand.random(1, 2));
                // a worker starts by its core
                u = job == 0 ? make(type, team, spot(rand), spot(rand), rand)
                    : make(type, team, team.core().x + rand.range(60f), team.core().y + rand.range(60f), rand);
                // company: something to carry, to push and to crash on
                for(int i = 0; i < (job == 3 ? 7 : 3); i++){
                    Unit near = make(rand.random(1) == 0 ? UnitTypes.dagger : UnitTypes.flare, rand.random(3) == 0 ? Team.crux : team, u.x + rand.range(40f), u.y + rand.range(40f), rand);
                    logUnit(near);
                }
                ask(u, rand);
                left = 0;
            }
            if(left-- <= 0){
                mode = job == 0 ? rand.random(7) : rand.random(1) == 0 ? 7 : rand.random(3);
                left = rand.random(5, 40);
                vec.trns(rand.random(360f), rand.random(1) == 0 ? u.speed() : rand.random(4f));
                angle = rand.random(360f);
                log.row(OP, 100 + mode);
            }
            if(!u.dead) steer(u, mode, vec, angle);
            if(rand.random(job == 0 ? 5 : 12) == 0 && !u.dead) act(u, rand, job);
            Groups.unit.updatePhysics();
            Vars.state.teams.updateTeamStats();
            Vars.asyncCore.begin();
            Groups.unit.update();
            Vars.asyncCore.end();
            if(tick % 16 == 0) ask(u, rand);
            logUnit(u);
            if(tick % 20 == 0) for(Unit o : Groups.unit) if(o != u) logUnit(o);
        }
        // what the runs did to the map
        for(Tile tile : Vars.world.tiles) if(tile.build != null && tile.isCenter()) log.row(TILE, tile.pos(), tile.block().id, tile.build.team.id, tile.build.health, tile.build.rotation);
        for(Team team : new Team[]{Team.sharded, Team.crux}) for(Item item : Vars.content.items()) log.row(TILE, team.core().items.get(item));
        log.row(END, Groups.unit.size(), Groups.all.size(), (int)Mathf.rand.getState(0), (int)Mathf.rand.getState(1));
        return "{\"unit\": \"" + type.name + "\", \"class\": \"" + type.constructor.get().getClass().getSimpleName() + "\", \"job\": " + job + ", \"seed\": " + caseSeed
            + ", \"delta\": " + Float.floatToRawIntBits(delta) + ", \"log\": " + log.json() + "}";
    }

    /** A build sound's pitch goes by the real clock: none is due before the end of time. */
    static void muteBuilding() throws Exception{
        var played = mindustry.world.blocks.ConstructBlock.class.getDeclaredField("lastPlayed");
        played.setAccessible(true);
        played.setLong(null, Long.MAX_VALUE);
    }

    /** Every unit type of the base game, moved, hurt, healed, drowned, loaded and killed at random, then each builder, miner and carrier at its job. */
    static String units() throws Exception{
        List<String> cases = new ArrayList<>();
        muteBuilding();
        int count = 0;
        float[] deltas = {1f, 1.25f, 0.6f, 2.5f};
        for(int job = 0; job < JOBS.length; job++){
            for(UnitType type : Vars.content.units()){
                Unit made = type.constructor.get();
                // a block's own unit is never in the game's groups
                if(made instanceof BlockUnitc) continue;
                if(job == 1 && type.buildSpeed <= 0 || job == 2 && type.mineTier < 0 || job == 3 && !(made instanceof Payloadc)) continue;
                if(count % 10 == 0){
                    log = null;
                    makeMap(new Rand(seed + 1000 + count / 10));
                }
                cases.add(unitCase(type, job, seed + count, deltas[count % deltas.length]));
                count++;
            }
        }
        log = null;
        return "[\n" + String.join(",\n", cases) + "\n]\n";
    }

    /** Which class each entity id and name makes. */
    static String mapping(){
        List<String> ids = new ArrayList<>(), names = new ArrayList<>();
        for(int i = 0; i < EntityMapping.idMap.length; i++){
            if(EntityMapping.idMap[i] != null) ids.add("[" + i + ",\"" + EntityMapping.idMap[i].get().getClass().getSimpleName() + "\"]");
        }
        for(String name : EntityMapping.nameMap.keys().toSeq().sort()){
            names.add("[\"" + name + "\",\"" + EntityMapping.nameMap.get(name).get().getClass().getSimpleName() + "\"]");
        }
        return "{\"ids\": [" + String.join(",", ids) + "],\n\"names\": [" + String.join(",\n", names) + "]}\n";
    }

    /** The unit a block lends its controller: it stands where its building does, and is hurt, killed and turned with it. */
    static String blockUnit() throws Exception{
        makeMap(new Rand(seed + 5000));
        Vars.state.rules = new Rules();
        Mathf.rand.setSeed(seed);
        Rand rand = new Rand(seed + 5001);
        log = new Log(5);
        Building build = Vars.world.tile(37, 36).build;
        for(int i = 0; i < 40; i++){
            BlockUnitUnit u = (BlockUnitUnit)UnitTypes.block.create(Team.derelict);
            log.row(ASK, u.dead(), u.isValid(), u.isAdded(), u.x, u.y);
            Block block = i % 3 == 0 ? Blocks.thoriumWall : i % 3 == 1 ? Blocks.copperWallLarge : Blocks.titaniumWall;
            Tile tile = Vars.world.tile(rand.random(1, MAP - 3), rand.random(1, MAP - 3));
            tile.setBlock(block, Team.crux, 0);
            build = tile.build;
            build.health = rand.random(1f, build.maxHealth);
            u.tile(build);
            log.row(UNIT, u.x, u.y, u.health, u.maxHealth, u.hitSize, u.team.id, u.dead(), u.isValid(), u.isAdded(), u.tile() == build);
            for(int j = 0; j < 6; j++){
                int op = rand.random(5);
                log.row(OP, op);
                switch(op){
                    case 0 -> u.damage(rand.random(30f), rand.random(1) == 0);
                    case 1 -> u.team(Team.get(rand.random(1, 2)));
                    case 2 -> u.update();
                    case 3 -> { u.ammo(rand.random(9f)); u.rotation(rand.random(360f)); }
                    case 4 -> { if(rand.random(3) == 0) u.killed(); }
                    default -> build.damage(rand.random(50f));
                }
                log.row(UNIT, u.x, u.y, u.rotation, u.health, u.team.id, u.dead(), u.dead, u.isValid(), u.isAdded(), u.ammof(), build.health, build.team.id, build.dead);
            }
        }
        log.row(END, (int)Mathf.rand.getState(0), (int)Mathf.rand.getState(1));
        String out = log.json();
        log = null;
        return out + "\n";
    }

    /**
     * Units that wave groups make, with their effects, items, shields and payloads, under caps and in environments that
     * kill them: what the game posts to the application runs after each tick.
     */
    static String waves() throws Exception{
        makeMap(new Rand(seed + 6000));
        Rand rand = new Rand(seed + 6001);
        Mathf.rand.setSeed(seed + 6002);
        log = new Log(5);
        Application app = Core.app;
        List<Runnable> posted = new ArrayList<>();
        Core.app = new arc.mock.MockApplication(){
            @Override
            public void post(Runnable runnable){
                posted.add(runnable);
            }
        };
        List<UnitType> types = new ArrayList<>(), carriers = new ArrayList<>();
        for(UnitType type : Vars.content.units()){
            Unit made = type.constructor.get();
            if(!(made instanceof BlockUnitc || made instanceof BuildingTetherc || made instanceof TargetDummyUnit)) types.add(type);
            if(made instanceof Payloadc && !(made instanceof BuildingTetherc)) carriers.add(type);
        }
        int[] envs = {1 | 8 | 32 | 64 | 128, 1 | 16, 2, 4 | 8};
        Time.clear();
        Time.time = 0f;
        Time.setDeltaProvider(() -> 1f);
        for(int i = 0; i < 40; i++){
            Groups.unit.each(Unit::remove);
            Groups.unit.clear();
            var last = EntityGroup.class.getDeclaredField("lastId");
            last.setAccessible(true);
            last.setInt(null, 5000);
            Tmp.v1.setZero();
            Vars.state.rules = new Rules();
            Vars.state.rules.unitCap = rand.random(0, 3);
            Vars.state.rules.unitCapVariable = false;
            Vars.state.rules.enemyCoreBuildRadius = 60f;
            Vars.state.rules.env = envs[rand.random(5) < 4 ? 0 : rand.random(1, 3)];
            for(int j = 0; j < 3; j++){
                SpawnGroup group = new SpawnGroup(rand.random(2) == 0 ? carriers.get(rand.random(carriers.size() - 1)) : types.get(rand.random(types.size() - 1)));
                group.shields = rand.random(3) * 10f;
                group.shieldScaling = rand.random(5f);
                if(rand.random(2) == 0) group.effect = statuses()[rand.random(9)];
                if(rand.random(2) == 0) group.items = new ItemStack(Vars.content.item(rand.random(5)), rand.random(1, 40));
                if(rand.random(1) == 0) group.payloads = Seq.with(types.get(rand.random(types.size() - 1)), null, UnitTypes.dagger);
                Team team = Team.get(rand.random(1, 2));
                Vars.state.rules.waveTeam = Team.get(rand.random(1, 2));
                int wave = rand.random(30), count = rand.random(1, 3);
                for(int k = 0; k < count; k++){
                    float x = rand.random(20f, 300f), y = rand.random(20f, 300f), rotation = rand.random(360f);
                    log.row(OP, wave, team.id);
                    logUnit(rand.random(4) == 0 ? group.createUnit(team, wave) : group.createUnit(team, x, y, rotation, wave, u -> log.row(ASK, u.id, u.isAdded())));
                }
            }
            for(int tick = 0; tick < 8; tick++){
                Time.update();
                for(Unit o : Groups.unit) tame(o);
                Groups.unit.updatePhysics();
                Vars.state.teams.updateTeamStats();
                Groups.unit.update();
                log.row(SENSE, posted.size(), Groups.unit.size(), Team.sharded.data().unitCount, Team.crux.data().unitCount);
                for(Unit o : Groups.unit) logUnit(o);
                List<Runnable> run = new ArrayList<>(posted);
                posted.clear();
                for(Runnable r : run) r.run();
                log.row(SENSE, posted.size(), Groups.unit.size(), Team.sharded.data().unitCount, Team.crux.data().unitCount);
            }
        }
        log.row(END, (int)Mathf.rand.getState(0), (int)Mathf.rand.getState(1));
        Core.app = app;
        String out = log.json();
        log = null;
        return out + "\n";
    }

    /** Puts a block where none stands, in up to 30 tries. */
    static Building put(Block block, Team team, int rotation, Rand rand){
        for(int i = 0; i < 30; i++){
            int x = rand.random(4, MAP - 5), y = rand.random(4, MAP - 5);
            boolean free = true;
            for(int dx = -3; dx <= 3; dx++) for(int dy = -3; dy <= 3; dy++) free &= Vars.world.tile(x + dx, y + dy).build == null;
            if(!free) continue;
            Vars.world.tile(x, y).setBlock(block, team, rotation);
            return Vars.world.tile(x, y).build;
        }
        return null;
    }

    /** What a carrier can take and put down, what a builder skips when items are short, how a mech strides and what a miner may mine. */
    static String moments() throws Exception{
        Rand rand = new Rand(seed + 7000);
        makeMap(rand);
        Mathf.rand.setSeed(seed + 7001);
        log = new Log(5);
        Time.clear();
        Time.time = 0f;
        Time.setDeltaProvider(() -> 1f);
        List<UnitType> carriers = new ArrayList<>(), builders = new ArrayList<>(), mechs = new ArrayList<>(), miners = new ArrayList<>();
        for(UnitType type : Vars.content.units()){
            Unit made = type.constructor.get();
            if(made instanceof BlockUnitc || made instanceof BuildingTetherc) continue;
            if(made instanceof Payloadc) carriers.add(type);
            if(type.buildSpeed > 0) builders.add(type);
            if(made instanceof Mechc) mechs.add(type);
            if(type.mineTier >= 0) miners.add(type);
        }
        Block[] takers = {Blocks.payloadConveyor, Blocks.payloadVoid, Blocks.payloadRouter, Blocks.additiveReconstructor, Blocks.payloadVoid};
        List<Building> spots = new ArrayList<>();
        for(int i = 0; i < 15; i++){
            Building build = put(takers[i % takers.length], Team.get(rand.random(1, 2)), rand.random(3), rand);
            if(build != null) spots.add(build);
        }
        mindustry.ctype.UnlockableContent[] loads = {Blocks.copperWall, Blocks.titaniumWallLarge, Blocks.thoriumWall, Blocks.coreShard, Blocks.air, UnitTypes.dagger, UnitTypes.fortress,
            UnitTypes.flare, UnitTypes.nova, UnitTypes.scepter, UnitTypes.crawler, UnitTypes.risso};
        UnitType[] crowd = {UnitTypes.dagger, UnitTypes.fortress, UnitTypes.scepter, UnitTypes.flare, UnitTypes.fortress};
        Item[] costs = {Items.copper, Items.lead, Items.titanium, Items.thorium};
        for(int i = 0; i < 200; i++){
            log.row(OP, i);
            Time.clear();
            Groups.unit.each(Unit::remove);
            Groups.unit.clear();
            var last = EntityGroup.class.getDeclaredField("lastId");
            last.setAccessible(true);
            last.setInt(null, 5000);
            Tmp.v1.setZero();
            Rules rules = Vars.state.rules = new Rules();
            rules.unitCap = 1000;
            rules.enemyCoreBuildRadius = 60f;
            Team team = Team.get(rand.random(1, 2));
            Building spot = spots.get(rand.random(spots.size() - 1));
            Unit u = make(carriers.get(rand.random(carriers.size() - 1)), team, spot.x + rand.range(14f), spot.y + rand.range(14f), rand);
            Payloadc pay = (Payloadc)u;
            if(spot.block instanceof mindustry.world.blocks.payloads.PayloadVoid) ((mindustry.world.blocks.payloads.PayloadBlock.PayloadBlockBuild)spot).payload = null;
            int count = rand.random(1, 6);
            for(int j = 0; j < count; j++){
                u.setProp(LAccess.payloadType, loads[rand.random(loads.length - 1)]);
                log.row(COMP, pay.payloads().size, pay.payloadUsed(), pay.hasPayload());
            }
            int near = rand.random(4);
            for(int j = 0; j < near; j++) make(crowd[rand.random(crowd.length - 1)], team, u.x + rand.range(8f), u.y + rand.range(8f), rand);
            Groups.unit.updatePhysics();
            Unit other = make(Vars.content.unit(rand.random(30)), Team.get(rand.random(1, 2)), 20f, 20f, rand);
            log.row(ASK, pay.canPickup(other), pay.canPickupPayload(new UnitPayload(other)), u.canTarget(other), other.canTarget(u), u.canTarget(null));
            for(int j = 0; j < 6; j++){
                Building b = Vars.world.build(rand.random(MAP - 1), rand.random(MAP - 1));
                if(b != null) log.row(ASK, b.pos(), pay.canPickup(b), pay.canPickupPayload(new BuildPayload(b)));
            }
            for(int j = 0; j < 2; j++){
                log.row(ASK, pay.canDropPayload(), pay.dropLastPayload(), pay.payloads().size, spot.getPayload() != null, Groups.unit.size());
            }
            u.setProp(LAccess.payloadType, (Object)null);
            u.setProp(LAccess.team, rand.random(1) == 0 ? (Object)Team.get(rand.random(1, 2)) : Items.copper);
            logUnit(u);

            Unit mech = make(mechs.get(rand.random(mechs.size() - 1)), team, 200f, 200f, rand);
            for(int j = 0; j < 4; j++){
                ((Mechc)mech).walkTime(rand.random(400f));
                log.row(ASK, ((Mechc)mech).walkExtend(true), ((Mechc)mech).walkExtend(false));
            }

            Unit miner = make(miners.get(rand.random(miners.size() - 1)), team, rand.random(400f), rand.random(400f), rand);
            rules.unitMineSpeedMultiplier = rand.random(2);
            log.row(ASK, miner.canMine(), miner.canMine(Items.copper), miner.canMine(Items.titanium), miner.canMine(Items.coal));
            for(int j = 0; j < 8; j++){
                Tile tile = Vars.world.tile(rand.random(-1, MAP), rand.random(-1, MAP));
                Item result = miner.getMineResult(tile);
                log.row(TILE, tile == null ? -1 : tile.pos(), result == null ? -1 : result.id, miner.validMine(tile, false), miner.validMine(tile, true), miner.validMine(tile));
            }

            // the drop zone pushes the other team out, and fog hides what no one sees
            rules.waves = rand.random(4) != 0;
            rules.spawns = Seq.with(new SpawnGroup(UnitTypes.dagger));
            rules.dropZoneRadius = 80f;
            Unit pushed = make(Vars.content.unit(rand.random(30)), Team.get(rand.random(1, 2)), 3 * 8 + rand.range(90f), (MAP - 4) * 8 + rand.range(30f), rand);
            for(int j = 0; j < 3; j++) pushed.update();
            logUnit(pushed);
            rules.waves = false;
            rules.fog = rand.random(3) != 0;
            log.row(ASK, pushed.inFogTo(Team.sharded), pushed.inFogTo(Team.crux), u.inFogTo(Team.sharded), u.inFogTo(Team.crux));
            rules.fog = false;

            // a unit takes another type, and a dummy goes with its building
            Unit swapped = make(Vars.content.unit(rand.random(30)), team, 100f, 100f, rand);
            swapped.setType(Vars.content.unit(rand.random(30)));
            log.row(ASK, swapped.type.id, swapped.mounts.length, swapped.abilities.length, swapped.maxHealth, swapped.armor, swapped.hitSize, swapped.drag, swapped.health);
            TargetDummyUnit dummy = (TargetDummyUnit)make(UnitTypes.dummy, team, 100f, 100f, rand);
            int kind = rand.random(3);
            dummy.building = kind == 0 ? null : kind == 1 ? spot : new BuildPayload(Blocks.copperWall, team).build;
            if(kind == 3){
                Building gone = put(Blocks.copperWall, team, 0, rand);
                if(gone != null) gone.tile.remove();
                dummy.building = gone;
            }
            dummy.update();
            log.row(ASK, kind, dummy.isAdded(), dummy.canLand());

            if(i % 3 != 0) continue;
            Groups.unit.each(Unit::remove);
            Groups.unit.clear();
            mindustry.world.blocks.storage.CoreBlock.CoreBuild core = team.core();
            for(Item item : costs) core.items.set(item, rand.random(1) == 0 ? rand.random(30) : 200);
            rules.buildCostMultiplier = rand.random(4) == 0 ? 0f : 1f;
            rules.infiniteResources = rand.random(9) == 0;
            Unit builder = make(builders.get(rand.random(builders.size() - 1)), team, core.x + rand.range(50f), core.y + rand.range(50f), rand);
            Block[] blocks = {Blocks.copperWall, Blocks.titaniumWall, Blocks.copperWallLarge, Blocks.thoriumWall, Blocks.conveyor, Blocks.titaniumConveyor};
            for(int j = 0; j < 5; j++){
                int bx = Mathf.clamp(builder.tileX() + rand.random(-30, 30) / (j % 2 + 1), 0, MAP - 1), by = Mathf.clamp(builder.tileY() + rand.random(-8, 8), 0, MAP - 1);
                builder.addBuild(rand.random(5) == 0 ? new BuildPlan(bx, by) : new BuildPlan(bx, by, rand.random(3), blocks[rand.random(blocks.length - 1)]), rand.random(1) == 0);
            }
            BuildPlan drop = builder.plans.get(rand.random(builder.plans.size - 1));
            builder.removeBuild(drop.x, drop.y + rand.random(1), drop.breaking);
            log.row(TILE, builder.plans.size);
            for(int tick = 0; tick < 40; tick++){
                Time.update();
                for(Unit o : Groups.unit) tame(o);
                Groups.unit.updatePhysics();
                Vars.state.teams.updateTeamStats();
                Groups.unit.update();
                BuildPlan plan = builder.buildPlan();
                log.row(TILE, builder.plans.size, plan == null ? -1 : plan.x, plan == null ? -1 : plan.y, plan != null && plan.stuck, plan != null && plan.initialized, plan == null ? -1f : plan.progress, builder.activelyBuilding());
            }
            log.row(COMP, core.items.get(Items.copper), core.items.get(Items.lead), core.items.get(Items.titanium), core.items.get(Items.thorium));
        }
        log.row(END, (int)Mathf.rand.getState(0), (int)Mathf.rand.getState(1));
        String out = log.json();
        log = null;
        return out + "\n";
    }

    /** What a write made. */
    static byte[] bytesOf(Cons<Writes> cons){
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        cons.get(new Writes(new DataOutputStream(out)));
        return out.toByteArray();
    }

    static Reads readsOf(byte[] bytes){
        return new Reads(new DataInputStream(new ByteArrayInputStream(bytes)));
    }

    /** Logs bytes, four to a value. */
    static void logBytes(byte[] bytes){
        Object[] row = new Object[(bytes.length + 3) / 4 + 2];
        row[0] = BYTES;
        row[1] = bytes.length;
        for(int i = 2; i < row.length; i++){
            int value = 0;
            for(int j = 0; j < 4; j++){
                int at = (i - 2) * 4 + j;
                value = (value << 8) | (at < bytes.length ? bytes[at] & 255 : 0);
            }
            row[i] = value;
        }
        log.row(row);
    }

    static final int BYTES = 10;

    static Tile anyTile(Rand rand){ return Vars.world.tile(rand.random(MAP - 1), rand.random(MAP - 1)); }

    static BuildPlan anyPlan(Rand rand){
        Block[] blocks = {Blocks.copperWall, Blocks.conveyor, Blocks.sorter, Blocks.thoriumWall};
        int x = rand.random(MAP - 1), y = rand.random(MAP - 1);
        if(rand.random(3) == 0) return new BuildPlan(x, y);
        Block block = blocks[rand.random(3)];
        return new BuildPlan(x, y, rand.random(3), block, block == Blocks.sorter ? Items.lead : null);
    }

    static void writeAnyPayload(Writes write, Rand rand){
        int kind = rand.random(2);
        if(kind == 0){
            mindustry.world.blocks.payloads.Payload.write(null, write);
        }else if(kind == 1){
            mindustry.world.blocks.payloads.Payload.write(new BuildPayload(Blocks.titaniumWallLarge, Team.crux), write);
        }else{
            Unit unit = UnitTypes.dagger.create(Team.sharded);
            unit.health = rand.random(100f);
            mindustry.world.blocks.payloads.Payload.write(new UnitPayload(unit), write);
        }
    }

    /** A controller in any form one was ever written in. */
    static void writeAnyController(Writes write, Rand rand){
        int type = rand.random(9);
        write.b(type);
        if(type == 0 || type == 1) write.i(rand.random(100000, 200000));
        if(type == 3) write.i(rand.random(1) == 0 ? Team.sharded.core().pos() : 0);
        if(type != 4 && type < 6) return;
        boolean attack = rand.random(1) == 0, pos = rand.random(1) == 0;
        write.bool(attack);
        write.bool(pos);
        if(pos){
            write.f(rand.random(400f));
            write.f(rand.random(400f));
        }
        if(attack){
            boolean build = rand.random(1) == 0;
            write.b(build ? 1 : 0);
            write.i(build ? Team.crux.core().pos() : rand.random(5000, 5030));
        }
        if(type >= 6) write.b(rand.random(-1, Vars.content.unitCommands().size - 1));
        if(type >= 7){
            int count = rand.random(4);
            write.b(count);
            for(int i = 0; i < count; i++){
                int kind = rand.random(3);
                write.b(kind);
                if(kind == 0) write.i(rand.random(1) == 0 ? Team.crux.core().pos() : anyTile(rand).pos());
                if(kind == 1) write.i(rand.random(5000, 5030));
                if(kind == 2){
                    write.f(rand.random(400f));
                    write.f(rand.random(400f));
                }
            }
        }
        if(type >= 8){
            int count = type == 8 ? 1 : rand.random(3);
            if(type == 9) write.b(count);
            for(int i = 0; i < count; i++) write.b(rand.random(5) == 0 ? 255 : rand.random(Vars.content.unitStances().size - 1));
        }
    }

    /** A value of a Java type, as the revision files name it, in the form saves have it in. */
    static void writeAny(Writes write, String type, Rand rand, UnitType unit){
        type = type.replaceAll("[a-z0-9_]+\\.", "");
        switch(type){
            case "float" -> write.f(rand.random(400f));
            case "double" -> write.d(rand.random(400f));
            case "boolean" -> write.bool(rand.random(1) == 0);
            case "byte" -> write.b(rand.random(3));
            case "int" -> write.i(rand.random(1000));
            case "Block" -> write.s(rand.random(4) == 0 ? -1 : Blocks.copperWall.id);
            case "Liquid" -> write.s(rand.random(3));
            case "UnitType" -> write.s(unit.id);
            case "Weather" -> write.s(rand.random(2));
            case "Ability[]" -> {
                int count = rand.random(2) == 0 ? rand.random(3) : unit.abilities.size;
                write.b(count);
                for(int i = 0; i < count; i++) write.f(rand.random(50f));
            }
            case "Building" -> TypeIO.writeBuilding(write, rand.random(2) == 0 ? null : Team.sharded.core());
            case "Color" -> write.i(rand.random(1000000));
            case "ItemStack" -> TypeIO.writeItems(write, new ItemStack(Vars.content.item(rand.random(8)), rand.random(20)));
            case "Posc", "Unit" -> {
                if(type.equals("Unit")) write.b(rand.random(1) * 2);
                write.i(rand.random(4999, 5030));
            }
            case "Queue<BuildPlan>" -> {
                int count = rand.random(3);
                write.i(count);
                for(int i = 0; i < count; i++) TypeIO.writePlan(write, anyPlan(rand));
            }
            case "Seq<ItemStack>" -> {
                int count = rand.random(3);
                write.i(count);
                for(int i = 0; i < count; i++) TypeIO.writeItems(write, new ItemStack(Vars.content.item(rand.random(8)), rand.random(20)));
            }
            case "Seq<Payload>" -> {
                int count = rand.random(3);
                write.i(count);
                for(int i = 0; i < count; i++) writeAnyPayload(write, rand);
            }
            case "Seq<StatusEntry>" -> {
                int count = rand.random(3);
                write.i(count);
                for(int i = 0; i < count; i++) TypeIO.writeStatus(write, new StatusEntry().set(statuses()[rand.random(statuses().length - 1)], rand.random(200f)));
            }
            case "String" -> TypeIO.writeString(write, rand.random(3) == 0 ? null : "label " + rand.random(99));
            case "Team" -> TypeIO.writeTeam(write, Team.get(rand.random(1, 2)));
            case "Tile" -> TypeIO.writeTile(write, unit != null && rand.random(1) == 0 ? null : anyTile(rand));
            case "UnitCommand" -> write.b(rand.random(-1, Vars.content.unitCommands().size - 1));
            case "UnitController" -> writeAnyController(write, rand);
            case "Vec2" -> {
                write.f(rand.range(5f));
                write.f(rand.range(5f));
            }
            case "WeaponMount[]" -> {
                int count = rand.random(3) == 0 ? rand.random(4) : unit.weapons.size;
                write.b(count);
                for(int i = 0; i < count; i++){
                    write.b(rand.random(3));
                    write.f(rand.random(400f));
                    write.f(rand.random(400f));
                }
            }
            default -> throw new IllegalArgumentException(type);
        }
    }

    /** Gives a unit a controller with orders. */
    static void order(Unit u, Rand rand){
        int kind = rand.random(6);
        if(kind == 0){
            LogicAI ai = new LogicAI();
            u.controller(ai);
            if(rand.random(2) != 0) ai.controller = Team.crux.core();
        }else if(kind == 1){
            u.controller(new AssemblerAI());
        }else if(kind == 2){
            u.controller(new GroundAI());
        }else if(kind > 3){
            CommandAI ai = new CommandAI();
            u.controller(ai);
            if(rand.random(1) == 0) ai.targetPos = new Vec2(rand.random(400f), rand.random(400f));
            int target = rand.random(2);
            if(target > 0) ai.attackTarget = target == 1 ? Team.crux.core() : u;
            if(rand.random(3) != 0) ai.command = Vars.content.unitCommand(rand.random(Vars.content.unitCommands().size - 1));
            int count = rand.random(3);
            for(int i = 0; i < count; i++){
                int what = rand.random(2);
                ai.commandQueue.add(what == 0 ? Team.crux.core() : what == 1 ? u : new Vec2(rand.random(400f), rand.random(400f)));
            }
            count = rand.random(2);
            for(int i = 0; i < count; i++) ai.setStance(Vars.content.unitStances().get(rand.random(Vars.content.unitStances().size - 1)));
        }
    }

    static int controllerKind(UnitController ai){
        return ai instanceof CommandAI ? 1 : ai instanceof LogicAI ? 2 : ai instanceof AssemblerAI ? 3 : ai instanceof GroundAI ? 4 : ai instanceof AIController ? 5 : 0;
    }

    static void logController(UnitController ai){
        log.row(ASK, controllerKind(ai));
        if(ai instanceof CommandAI c) log.row(ASK, c.commandQueue.size, c.attackTarget == null, c.targetPos == null, c.command == null ? -1 : c.command.id, c.readAttackTarget);
        if(ai instanceof LogicAI l) log.row(ASK, l.controlTimer, l.controller == null ? -1 : l.controller.pos());
    }

    static final String[] SYNCED = {"x", "y", "rotation", "baseRotation"};

    static Object inherited(Object of, String name) throws Exception{
        Class<?> type = of.getClass();
        while(Arrays.stream(type.getDeclaredFields()).noneMatch(f -> f.getName().equals(name))) type = type.getSuperclass();
        var field = type.getDeclaredField(name);
        field.setAccessible(true);
        return field.get(of);
    }

    /** What a synced entity moves between. */
    static void logSynced(Object of) throws Exception{
        for(String name : SYNCED){
            if(name.equals("baseRotation") && !(of instanceof Mechc) || name.equals("rotation") && !(of instanceof Rotc)) continue;
            log.row(COMP, 8, inherited(of, name + "_LAST_"), inherited(of, name + "_TARGET_"));
        }
    }

    /** Units written and read as a save and as a snapshot have them, and every revision of every entity's saves. */
    static String io() throws Exception{
        Rand rand = new Rand(seed + 8000);
        makeMap(rand);
        Mathf.rand.setSeed(seed + 8001);
        log = new Log(7);
        Time.clear();
        Time.time = 0f;
        Time.setDeltaProvider(() -> 1f);
        Groups.unit.each(Unit::remove);
        Groups.unit.clear();
        var last = EntityGroup.class.getDeclaredField("lastId");
        last.setAccessible(true);
        last.setInt(null, 5000);
        Rules rules = Vars.state.rules = new Rules();
        rules.unitCap = 1000;
        for(int round = 0; round < 3; round++){
            for(UnitType type : Vars.content.units()){
                if(type.constructor.get() instanceof BlockUnitc) continue;
                log.row(OP, type.id);
                Tmp.v1.setZero();
                Unit u = make(type, Team.get(rand.random(1, 2)), rand.random(400f), rand.random(400f), rand);
                for(int i = 0; i < 6; i++) act(u, rand, 0);
                if(u instanceof Payloadc pay){
                    int count = rand.random(2);
                    for(int i = 0; i < count; i++) pay.addPayload(rand.random(1) == 0 ? new BuildPayload(Blocks.copperWall, u.team) : new UnitPayload(UnitTypes.flare.create(u.team)));
                }
                u.flag = rand.random(100f);
                u.mineTile = rand.random(1) == 0 ? null : anyTile(rand);
                u.isShooting = rand.random(1) == 0;
                u.spawnedByCore = rand.random(1) == 0;
                u.updateBuilding = rand.random(1) == 0;
                u.aimX = rand.random(400f);
                u.aimY = rand.random(400f);
                u.vel.set(rand.range(4f), rand.range(4f));
                // Java can't read past a plan that is off the map: it leaves the rest of the plan in the stream
                u.plans.clear();
                int plans = rand.random(3);
                for(int i = 0; i < plans; i++) u.plans.addLast(anyPlan(rand));
                for(var m : u.mounts){
                    m.shoot = rand.random(1) == 0;
                    m.rotate = rand.random(1) == 0;
                    m.aimX = rand.random(400f);
                    m.aimY = rand.random(400f);
                }
                for(var a : u.abilities) a.data = rand.random(100f);
                order(u, rand);

                byte[] saved = bytesOf(u::write);
                logBytes(saved);
                Unit back = (Unit)EntityMapping.map(u.classId()).get();
                Reads read = readsOf(saved);
                back.read(read);
                back.afterReadAll();
                logUnit(back);
                logController(back.controller());
                logBytes(bytesOf(back::write));

                u.beforeWrite();
                byte[] synced = bytesOf(u::writeSync);
                logBytes(synced);
                Unit seen = (Unit)EntityMapping.map(u.classId()).get();
                seen.x = 10f;
                seen.rotation = 20f;
                seen.readSync(readsOf(synced));
                logSynced(seen);
                logController(seen.controller());
                log.row(ASK, seen.aimX, seen.aimY, seen.mounts.length, seen.abilities.length);
                seen.snapSync();
                logUnit(seen);
                logSynced(seen);
                logBytes(bytesOf(seen::writeSync));

                // a snapshot of a unit that is there
                byte[] sent = bytesOf(w -> TypeIO.writeUnitContainer(w, new Units.UnitSyncContainer(u)));
                logBytes(sent);
                if(Groups.unit.getByID(u.id) == u){
                    u.set(5f, 6f);
                    TypeIO.readUnitContainer(readsOf(sent));
                    logSynced(u);
                    logUnit(u);
                }
                if(rand.random(1) == 0) u.remove();
            }
        }

        // every form of a controller
        for(int i = 0; i < 400; i++){
            byte[] made = bytesOf(w -> writeAnyController(w, rand));
            int kind = rand.random(4);
            UnitController prev = kind == 0 ? new LogicAI() : kind == 1 ? new CommandAI() : kind == 2 ? new GroundAI() : kind == 3 ? new AssemblerAI() : null;
            Reads read = readsOf(made);
            log.row(OP, made[0], kind);
            UnitController out = TypeIO.readController(read, prev);
            log.row(ASK, out == prev);
            logController(out);
            logBytes(bytesOf(w -> TypeIO.writeController(w, out)));
        }

        // every revision of every entity: the bytes read are kept in the file
        StringJoiner cases = new StringJoiner(",\n", "[", "]");
        Properties ids = new Properties();
        try(var in = new FileInputStream("../../annotations/src/main/resources/classids.properties")){ ids.load(in); }
        List<String> names = new ArrayList<>();
        for(Fi dir : new Fi("../../annotations/src/main/resources/revisions").list()) names.add(dir.name());
        Collections.sort(names);
        for(String name : names){
            String key = ids.containsKey(name) ? name : "mindustry.entities.comp." + name;
            if(!ids.containsKey(key) || SKIPPED.contains(name)) continue;
            int id = Integer.parseInt(ids.getProperty(key).trim());
            // an entity that is gone, whose id stays
            if(EntityMapping.map(id) == null) continue;
            List<UnitType> types = new ArrayList<>();
            for(UnitType type : Vars.content.units()) if(type.constructor.get().classId() == id) types.add(type);
            if(types.isEmpty()) types.addAll(List.of(UnitTypes.dagger, UnitTypes.nova, UnitTypes.mono, UnitTypes.quad));
            Fi[] files = new Fi("../../annotations/src/main/resources/revisions/" + name).list();
            for(int version = 0; version <= files.length; version++){
                for(int again = 0; again < (version == files.length ? 1 : 3); again++){
                    UnitType type = types.get(rand.random(types.size() - 1));
                    int revision = version;
                    JsonValue fields = version == files.length ? null : new JsonReader().parse(new Fi("../../annotations/src/main/resources/revisions/" + name + "/" + version + ".json")).get("fields");
                    byte[] made = bytesOf(w -> {
                        w.s(revision);
                        // a puddle or a fire is always on a tile
                        boolean isUnit = EntityMapping.map(id).get() instanceof Unit;
                        // aimX and aimY are in the revisions, and @NoSerialize leaves them out of the saves
                        if(fields != null) for(JsonValue f : fields) if(!f.getString("name").startsWith("aim")) writeAny(w, f.getString("type"), rand, isUnit ? type : null);
                    });
                    log.row(OP, id, version);
                    StringBuilder hex = new StringBuilder();
                    for(byte b : made) hex.append(String.format("%02x", b));
                    cases.add("[" + id + "," + version + ",\"" + hex + "\"]");
                    // the units made to look at took ids and random numbers
                    last.setInt(null, 5000);
                    Mathf.rand.setSeed(seed + version);
                    Syncc entity = (Syncc)EntityMapping.map(id).get();
                    DataInputStream in = new DataInputStream(new ByteArrayInputStream(made));
                    try{
                        entity.read(new Reads(in));
                        log.row(ASK, 1, in.available());
                    }catch(IllegalArgumentException e){
                        log.row(ASK, 0, e.getMessage().hashCode());
                        continue;
                    }catch(RuntimeException e){
                        throw new RuntimeException(name + ", revision " + version + ": " + hex, e);
                    }
                    if(entity instanceof Unit unit){
                        logUnit(unit);
                        logController(unit.controller());
                    }
                    logBytes(bytesOf(entity::write));
                }
            }
        }
        log.row(END, (int)Mathf.rand.getState(0), (int)Mathf.rand.getState(1));
        String out = "{\"log\": " + log.json() + ",\n\"saves\": " + cases + "}\n";
        log = null;
        return out;
    }

    /** The entities whose saves the build generates nothing for: they write their own, or none. */
    static final Set<String> SKIPPED = Set.of("BuildingComp", "BulletComp", "DecalComp", "EffectStateComp", "ForceDrawComp", "LargeLaunchPayloadComp",
        "LaunchCoreComp", "PosTeamDef", "PowerGraphUpdaterComp", "block");

    /** A square of bare stone in the middle of the map. */
    static void clearing(){
        for(int x = 17; x <= 33; x++){
            for(int y = 17; y <= 33; y++){
                Tile tile = Vars.world.tile(x, y);
                if(tile.build != null || tile.block() != Blocks.air) tile.setBlock(Blocks.air);
                tile.setFloor(Blocks.stone.asFloor());
                tile.setOverlay(Blocks.air);
            }
        }
    }

    static void logClearing(){
        for(int x = 17; x <= 33; x++){
            for(int y = 17; y <= 33; y++){
                Building b = Vars.world.build(x, y);
                if(b != null && b.tile.x == x && b.tile.y == y) log.row(TILE, b.pos(), b.block.id, b.team.id, b.health);
            }
        }
    }

    static void logBullets(){
        log.row(COMP, 20, Groups.bullet.size());
        for(Bullet b : Groups.bullet) log.row(COMP, 21, b.type.id, b.x, b.y, b.rotation(), b.vel.x, b.vel.y, b.damage, b.lifetime, b.team.id);
    }

    /** Has a unit of any state its owner sends. */
    static void anyState(Unit u, Rand rand){
        u.set(rand.random(400f), rand.random(400f));
        u.rotation = rand.random(360f);
        u.vel.set(rand.range(3f), rand.range(3f));
        u.elevation = rand.random(1f);
        u.health = rand.random(1f, u.maxHealth);
        u.shield = rand.random(50f);
        if(u instanceof Mechc m) m.baseRotation(rand.random(360f));
        u.updateBuilding = rand.random(1) == 0;
        u.plans.clear();
        int plans = rand.random(2);
        for(int i = 0; i < plans; i++) u.plans.addLast(new BuildPlan(rand.random(MAP - 1), rand.random(MAP - 1), rand.random(3), Blocks.copperWall));
        u.mineTile = rand.random(1) == 0 ? null : anyTile(rand);
        for(WeaponMount m : u.mounts){
            m.shoot = rand.random(1) == 0;
            m.rotate = rand.random(1) == 0;
            m.aimX = rand.random(400f);
            m.aimY = rand.random(400f);
        }
    }

    static void logState(Unit u) throws Exception{
        logUnit(u);
        logSynced(u);
        log.row(ASK, u.updateBuilding, u.mounts.length, u.isLocal(), u.controller() instanceof Player);
        for(WeaponMount m : u.mounts) log.row(ASK, m.shoot, m.rotate, m.aimX, m.aimY);
        for(BuildPlan plan : u.plans) log.row(ASK, plan.x, plan.y, plan.rotation);
    }

    /** What the other runs were shown not to reach, by faults put in the port on purpose: one kind of case after another. */
    static String gaps() throws Exception{
        Rand rand = new Rand(seed + 11000);
        makeMap(rand);
        Mathf.rand.setSeed(seed + 11001);
        log = new Log(5);
        Time.clear();
        Time.time = 0f;
        Time.setInternalTime(0);
        Time.setDeltaProvider(() -> 1f);
        List<UnitType> tanks = new ArrayList<>(), legged = new ArrayList<>(), carriers = new ArrayList<>(), ground = new ArrayList<>(), deadly = new ArrayList<>(), owned = new ArrayList<>();
        for(UnitType type : Vars.content.units()){
            Unit made = type.constructor.get();
            if(made instanceof BlockUnitc || made instanceof BuildingTetherc) continue;
            if(made instanceof Tankc) tanks.add(type);
            if(made instanceof Legsc) legged.add(type);
            if(made instanceof Payloadc) carriers.add(type);
            if(!type.flying && type.allowedInPayloads) ground.add(type);
            if(type.weapons.contains(w -> w.shootOnDeath)) deadly.add(type);
            if(type.playerControllable) owned.add(type);
        }
        List<Block> fragile = new ArrayList<>();
        for(Block block : Vars.content.blocks()) if(block.crushFragile && block.size == 1) fragile.add(block);
        log.row(END, tanks.size(), legged.size(), carriers.size(), ground.size(), deadly.size(), owned.size(), fragile.size());
        UnitType[] crowd = {UnitTypes.dagger, UnitTypes.fortress, UnitTypes.flare, UnitTypes.nova};
        Block[] walls = {Blocks.titaniumWall, Blocks.copperWall, Blocks.thoriumWall};
        Block[] sizes = {Blocks.copperWall, Blocks.copperWallLarge, Blocks.vault, Blocks.coreFoundation, Blocks.coreNucleus, Blocks.container, Blocks.router};
        for(int i = 0; i < 420; i++){
            int kind = i % 7;
            log.row(OP, i);
            Time.clear();
            Groups.unit.each(Unit::remove);
            Groups.unit.clear();
            Groups.bullet.each(Bullet::remove);
            List<Entityc> burning = new ArrayList<>();
            for(Entityc e : Groups.all) if(e instanceof Fire || e instanceof Puddle) burning.add(e);
            for(Entityc e : burning) e.remove();
            var last = EntityGroup.class.getDeclaredField("lastId");
            last.setAccessible(true);
            last.setInt(null, 5000);
            Tmp.v1.setZero();
            Rules rules = Vars.state.rules = new Rules();
            rules.unitCap = 1000;
            clearing();
            Team team = Team.get(rand.random(1, 2)), other = team == Team.sharded ? Team.crux : Team.sharded;
            if(kind == 0){
                // a tank over what it breaks
                Unit u = make(tanks.get(rand.random(tanks.size() - 1)), team, 200f + rand.range(6f), 200f + rand.range(6f), rand);
                for(int j = 0; j < 24; j++){
                    Tile tile = Vars.world.tile(rand.random(21, 29), rand.random(21, 29));
                    Block block = rand.random(4) == 0 ? walls[rand.random(walls.length - 1)] : fragile.get(rand.random(fragile.size() - 1));
                    Team of = rand.random(3) == 0 ? team : other;
                    if(tile.build == null) tile.setBlock(block, of, 0);
                }
                if(rand.random(4) == 0) u.apply(StatusEffects.disarmed, 600f);
                Vec2 vec = new Vec2().trns(rand.random(360f), rand.random(2f));
                for(int j = 0; j < 6; j++){
                    Time.update();
                    u.moveAt(vec);
                    u.update();
                    logUnit(u);
                }
                logClearing();
            }else if(kind == 1 || kind == 3){
                // how far a legged unit's end reaches, and what others do as they die
                List<UnitType> of = kind == 1 ? legged : deadly;
                Unit u = of.get(rand.random(of.size() - 1)).create(team);
                u.controller(new IdleAI());
                u.set(200f, 200f);
                u.rotation = rand.random(360f);
                u.add();
                u.stack.set(rand.random(1) == 0 ? Items.blastCompound : Items.pyratite, rand.random(kind == 1 ? 60 : 5));
                rules.damageExplosions = rand.random(4) != 0;
                for(int j = 0; j < 8; j++) make(crowd[rand.random(crowd.length - 1)], rand.random(3) == 0 ? team : other, 200f + rand.range(70f), 200f + rand.range(70f), rand);
                for(int j = 0; j < 12; j++){
                    Tile tile = Vars.world.tile(rand.random(18, 32), rand.random(18, 32));
                    Team side = rand.random(3) == 0 ? team : other;
                    if(tile.build == null) tile.setBlock(walls[rand.random(walls.length - 1)], side, 0);
                }
                Groups.unit.updatePhysics();
                for(WeaponMount m : u.mounts){
                    m.totalShots = rand.random(2);
                    log.row(ASK, m.weapon.shootOnDeath, m.totalShots, m.weapon.bullet.killShooter);
                }
                u.hasTarget = rand.random(1) == 0;
                u.destroy();
                log.row(ASK, u.isAdded(), Groups.unit.size());
                logBullets();
                for(int j = 0; j < 3; j++){
                    Time.update();
                    Groups.bullet.update();
                }
                logBullets();
                for(Unit o : Groups.unit) logUnit(o);
                logClearing();
            }else if(kind == 2){
                // a unit put down between walls
                Unit u = make(carriers.get(rand.random(carriers.size() - 1)), team, 200f + rand.range(8f), 200f + rand.range(8f), rand);
                Payloadc pay = (Payloadc)u;
                int count = rand.random(1, 3);
                for(int j = 0; j < count; j++) pay.addPayload(new UnitPayload(ground.get(rand.random(ground.size() - 1)).create(team)));
                int full = rand.random(1, 4);
                for(int x = 22; x <= 28; x++){
                    for(int y = 22; y <= 28; y++){
                        if(rand.random(4) < full) Vars.world.tile(x, y).setBlock(walls[rand.random(walls.length - 1)], rand.random(1) == 0 ? team : other, 0);
                    }
                }
                Groups.unit.updatePhysics();
                for(int j = 0; j < 8; j++){
                    log.row(ASK, pay.canDropPayload(), pay.dropLastPayload(), pay.payloads().size, Groups.unit.size());
                    Groups.unit.updatePhysics();
                }
                for(Unit o : Groups.unit) logUnit(o);
            }else if(kind == 4){
                // how much a carrier takes
                Unit u = make(carriers.get(rand.random(carriers.size() - 1)), team, 200f, 200f, rand);
                Payloadc pay = (Payloadc)u;
                for(int j = 0; j < 10; j++){
                    Payload load = rand.random(2) == 0 ? new UnitPayload(ground.get(rand.random(ground.size() - 1)).create(team))
                        : new BuildPayload(sizes[rand.random(sizes.length - 1)], rand.random(3) == 0 ? other : team);
                    boolean can = pay.canPickupPayload(load);
                    log.row(ASK, load.size(), pay.payloadUsed(), can, load instanceof UnitPayload up ? pay.canPickup(up.unit) : pay.canPickup(((BuildPayload)load).build));
                    if(can && rand.random(1) == 0) pay.addPayload(load);
                }
            }else if(kind == 5){
                // a snapshot of a player's own unit, and of someone else's
                Player p = Player.create();
                p.team(team);
                p.add();
                Unit u = make(owned.get(rand.random(owned.size() - 1)), team, 200f, 200f, rand);
                p.unit(u);
                anyState(u, rand);
                byte[] sent = bytesOf(u::writeSync);
                logBytes(sent);
                anyState(u, rand);
                if(rand.random(2) != 0) Vars.player = p;
                try{
                    for(int j = 0; j < 2; j++){
                        u.readSync(readsOf(sent));
                        logState(u);
                        if(rand.random(1) == 0) u.snapInterpolation();
                        else u.snapSync();
                        logState(u);
                        anyState(u, rand);
                    }
                }finally{
                    Vars.player = null;
                }
                p.remove();
            }else{
                // a dummy's hits are its block's, and a read unit's abilities are made again with their data
                mindustry.world.blocks.defense.TargetDummy.TargetDummyBuild build = null;
                Vars.world.tile(25, 25).setBlock(Blocks.targetDummy, team, 0);
                build = (mindustry.world.blocks.defense.TargetDummy.TargetDummyBuild)Vars.world.build(25, 25);
                TargetDummyUnit dummy = (TargetDummyUnit)make(UnitTypes.dummy, team, 200f, 200f, rand);
                dummy.building = rand.random(3) == 0 ? team.core() : build;
                for(int j = 0; j < 4; j++){
                    dummy.armor = rand.random(6f);
                    dummy.damage(rand.random(40f));
                    log.row(ASK, dummy.health, build.total, build.hits, build.reset, build.time, dummy.hitTime);
                }
                Unit u = make(Vars.content.unit(rand.random(30)), team, 100f, 100f, rand);
                boolean empty = rand.random(3) != 0;
                Ability[] of = new Ability[empty ? u.type.abilities.size : u.abilities.length];
                for(int j = 0; j < of.length; j++){
                    of[j] = empty ? new EmptyDataAbility() : u.abilities[j];
                    of[j].data = rand.random(50f);
                }
                u.abilities = of;
                u.setType(rand.random(1) == 0 ? u.type : Vars.content.unit(rand.random(30)));
                log.row(ASK, u.type.id, u.abilities.length, u.mounts.length);
                for(Ability a : u.abilities) log.row(ASK, a.data, a instanceof EmptyDataAbility);
            }
        }
        clearing();
        log.row(END, (int)Mathf.rand.getState(0));
        return log.json();
    }

    /** Marks on the ground and cores on their way up, and what each draws (VectorsView). */
    static String draws() throws Exception{
        Rand rand = new Rand(seed + 10000);
        makeMap(rand);
        Mathf.rand.setSeed(seed + 10001);
        Time.clear();
        Time.setInternalTime(0);
        Time.setDeltaProvider(() -> 1f);
        Time.update();
        VectorsView.setup();
        var last = EntityGroup.class.getDeclaredField("lastId");
        last.setAccessible(true);
        last.setInt(null, 5000);
        String[] names = {"plain", "wide", "half"};
        List<String> decals = new ArrayList<>(), cores = new ArrayList<>(), made = new ArrayList<>();
        for(int i = 0; i < 40; i++){
            Decal d = Decal.create();
            int region = rand.random(2);
            d.set(rand.random(400f), rand.random(400f));
            d.rotation = rand.random(360f);
            d.lifetime = rand.random(1f, 3600f);
            d.time = d.lifetime * (rand.random(1) == 0 ? rand.random(1f) : rand.random(0.97f, 1f));
            d.color.set(rand.random(1f), rand.random(1f), rand.random(1f), rand.random(1f));
            d.region = Core.atlas.find(names[region]);
            d.draw();
            decals.add("{\"in\": " + row(region, d.x, d.y, d.rotation, d.lifetime, d.time, d.color.r, d.color.g, d.color.b, d.color.a) + ", \"clip\": " + bits(d.clipSize())
                + ", \"draws\": " + VectorsView.take() + "}");
        }
        Block[] blocks = {Blocks.coreShard, Blocks.coreFoundation, Blocks.coreNucleus};
        for(int i = 0; i < 40; i++){
            LaunchCore c = LaunchCore.create();
            int block = rand.random(2), region = rand.random(2);
            c.set(rand.random(400f), rand.random(400f));
            c.lifetime = rand.random(1f, 300f);
            c.time = c.lifetime * rand.random(1f);
            c.block = blocks[block];
            c.block.fullIcon = Core.atlas.find(names[region]);
            float x = c.x, y = c.y, time = c.time;
            c.draw();
            String drew = VectorsView.take();
            for(int j = 0; j < 12; j++){
                Time.update();
                c.update();
            }
            cores.add("{\"in\": " + row(c.id, block, region, x, y, c.lifetime, time) + ", \"after\": " + row(c.time, (int)Mathf.rand.getState(0)) + ", \"draws\": " + drew + "}");
            c.block.fullIcon = null;
        }
        // where a mark is left
        Groups.clear();
        Vars.headless = false;
        try{
            for(int i = 0; i < 60; i++){
                Tile tile = anyTile(rand);
                Groups.draw.clear();
                int region = rand.random(3);
                TextureRegion of = region == 3 ? new TextureRegion() : Core.atlas.find(names[region]);
                float x = tile.worldx() + (rand.random(9) == 0 ? 1000f : 0f), y = tile.worldy(), rotation = rand.random(360f);
                if(rand.random(1) == 0) Effect.decal(of, x, y, rotation);
                else Effect.decal(of, x, y, rotation, 77f, Color.scarlet);
                Decal d = Groups.draw.size() == 0 ? null : (Decal)Groups.draw.index(0);
                made.add(d == null ? row(region, x, y, rotation) : row(region, d.x, d.y, d.rotation, d.lifetime, d.color.r, d.color.g, d.color.b, d.color.a, d.region == of, d.id));
            }
        }finally{
            Vars.headless = true;
            Groups.clear();
            Core.batch = null;
            Core.camera = null;
            Core.atlas = null;
        }
        return "{\"decals\": " + rows(decals) + ",\n\"cores\": " + rows(cores) + ",\n\"made\": " + rows(made) + "}\n";
    }

    static final int PLAYER = 11, PLAYER_TICKS = 1500;

    /** A connection that sends nothing. */
    static class Con extends mindustry.net.NetConnection{
        Con(String address){ super(address); }
        @Override public void send(Object object, boolean reliable){}
        @Override public void close(){}
    }

    static int idOf(Entityc of){ return of == null ? -1 : of.id(); }

    static void logPlayer(Player p) throws Exception{
        log.row(PLAYER, p.id, idOf(p.unit()), p.team().id, p.x, p.y, p.deathTimer, p.textFadeTime, p.dead(), p.lastCommand == null ? -1 : p.lastCommand.id,
            idOf(p.justSwitchFrom), idOf(p.justSwitchTo), idOf((Unit)inherited(p, "lastReadUnit")), inherited(p, "wrongReadUnits"), p.isAdded(), p.typing, p.shooting,
            p.boosting, p.selectedBlock == null ? -1 : p.selectedBlock.id, p.selectedRotation, p.mouseX, p.mouseY, p.admin, p.isValidController());
    }

    static void askPlayer(Player p){
        log.row(ASK, p.isBuilder(), p.displayAmmo(), p.isPinging(), p.isLogicControllable(), p.clipSize(), p.isLocal(), p.isRemote(), p.closestCore() == null ? -1 : p.closestCore().pos(),
            p.core() == null ? -1 : p.core().pos(), p.bestCore() == null ? -1 : p.bestCore().pos(), p.ip().hashCode(), p.uuid().hashCode(), p.usid().hashCode(),
            p.coloredName().hashCode(), p.plainName().hashCode());
        Unit u = p.unit();
        if(u == null) return;
        log.row(SENSE, u.isPlayer(), u.isLocal(), u.isRemote(), u.isAI(), idOf(u.getPlayer()), (float)u.sense(LAccess.controlled), (float)u.sense(LAccess.pingX), (float)u.sense(LAccess.pingY),
            u.senseObject(LAccess.controller) == p, u.offloadImmediately(), u.getControllerName() == null ? 0 : u.getControllerName().hashCode(), u.isCommandable(), u.clipSize(), u.mounts.length == 0 ? 0f : u.mounts[0].reload);
        if(!(u.controller() instanceof Player owner) || owner.con != null){
            log.row(SENSE, (float)u.sense(LAccess.cameraX), (float)u.sense(LAccess.cameraY), (float)u.sense(LAccess.cameraWidth), (float)u.sense(LAccess.cameraHeight));
        }
    }

    static Unit anyUnit(Rand rand){ return Groups.unit.size() == 0 ? null : Groups.unit.index(rand.random(Groups.unit.size() - 1)); }

    static void playerAct(Player p, Player[] all, Rand rand) throws Exception{
        int op = rand.random(24);
        log.row(OP, 200 + op, p.id);
        Unit has = p.unit();
        switch(op){
            case 0 -> p.clearUnit();
            case 1, 2, 3, 4 -> {
                Unit u = anyUnit(rand);
                if(u != null && u.type.playerControllable){
                    if(rand.random(1) == 0 && !u.isPlayer()){
                        u.resetController();
                        if(u.controller() instanceof CommandAI ai && u.type.commands.size > 0) ai.command(u.type.commands.get(rand.random(u.type.commands.size - 1)));
                    }
                    p.unit(u);
                    if(has != null){
                        logController(has.controller());
                    }
                }
            }
            case 5 -> p.team(Team.get(rand.random(1, 2)));
            case 6 -> { if(has != null && rand.random(1) == 0) has.kill(); }
            case 7 -> p.boosting = !p.boosting;
            case 8 -> {
                p.shooting = !p.shooting;
                p.typing = rand.random(1) == 0;
                p.selectedBlock = rand.random(1) == 0 ? null : Blocks.copperWall;
                p.selectedRotation = rand.random(3);
                p.mouseX = rand.random(400f);
                p.mouseY = rand.random(400f);
                p.admin = rand.random(1) == 0;
            }
            case 24 -> {
                // its player's update gives it the player's team back
                Team to = Team.get(rand.random(1, 2));
                if(!p.dead()) p.unit().team(to);
            }
            case 9, 21, 22, 23 -> {
                Unit to = anyUnit(rand);
                if(to != null && to != has){
                    byte[] before = bytesOf(p::writeSync);
                    p.unit(to);
                    p.justSwitchFrom = has;
                    p.justSwitchTo = to;
                    if(rand.random(1) == 0) p.unit(has);
                    // snapshots from before the server knew
                    int late = rand.random(4);
                    for(int i = 0; i < late; i++){
                        p.readSync(readsOf(before));
                        logPlayer(p);
                    }
                }
            }
            case 10, 11, 12 -> {
                // a snapshot, of this player as they were or of another
                byte[] sent = bytesOf(all[rand.random(all.length - 1)]::writeSync);
                logBytes(sent);
                p.readSync(readsOf(sent));
                logSynced(p);
            }
            case 13 -> { if(rand.random(1) == 0) p.checkSpawn(); }
            case 14 -> { if(has != null && p.bestCore() != null) p.bestCore().onControlSelect(has); }
            case 15 -> { if(rand.random(3) == 0) p.reset(); }
            case 16 -> { if(p.isAdded()) p.remove(); else p.add(); }
            case 17 -> {
                p.pingX = rand.random(400f);
                p.pingY = rand.random(400f);
                p.pingTime = rand.random(1) == 0 ? 0f : rand.random(1f);
                if(p.con != null){
                    p.con.viewX = rand.random(400f);
                    p.con.viewY = rand.random(400f);
                    p.con.viewWidth = rand.random(400f);
                    p.con.viewHeight = rand.random(400f);
                }
            }
            case 18, 19 -> {
                if(has != null && p.core() != null && has.canMine()){
                    has.set(p.core().x + rand.range(50f), p.core().y + rand.range(50f));
                    Tile best = null;
                    for(int i = 0; i < 80 && best == null; i++){
                        Tile tile = Vars.world.tile(has.tileX() + rand.random(-7, 7), has.tileY() + rand.random(-7, 7));
                        if(tile != null && has.validMine(tile)) best = tile;
                    }
                    has.mineTile = best;
                    log.row(TILE, best == null ? -1 : best.pos());
                }
            }
            default -> {
                p.textFadeTime = rand.random(1f);
                if(has != null) has.damage(rand.random(has.maxHealth * 0.6f));
            }
        }
        logPlayer(p);
        askPlayer(p);
    }

    /** Players who take units and leave them, die, spawn at cores, change sides and are sent snapshots; their plans to show; and labels. */
    static String players() throws Exception{
        Rand rand = new Rand(seed + 9000);
        makeMap(rand);
        Mathf.rand.setSeed(seed + 9001);
        log = new Log(17);
        Time.clear();
        Time.time = 0f;
        Time.setInternalTime(0);
        Time.setDeltaProvider(() -> 1f);
        Tmp.v1.setZero();
        Groups.unit.each(Unit::remove);
        Groups.unit.clear();
        var last = EntityGroup.class.getDeclaredField("lastId");
        last.setAccessible(true);
        last.setInt(null, 5000);
        Rules rules = Vars.state.rules = new Rules();
        rules.unitCap = 1000;
        Building second = put(Blocks.coreFoundation, Team.sharded, 0, rand);
        // its unit can live where the others' can't
        Building third = put(Blocks.coreBastion, Team.sharded, 0, rand);
        log.row(TILE, second == null ? -1 : second.pos(), third == null ? -1 : third.pos());
        UnitType[] types = {UnitTypes.dagger, UnitTypes.nova, UnitTypes.pulsar, UnitTypes.mono, UnitTypes.poly, UnitTypes.mega, UnitTypes.flare, UnitTypes.atrax, UnitTypes.quasar};
        Player[] all = new Player[4];
        for(int i = 0; i < all.length; i++){
            Player p = all[i] = Player.create();
            p.name = "[red]p" + i;
            p.color.set(rand.random(1f), rand.random(1f), rand.random(1f), 1f);
            p.team(Team.get(1 + i % 2));
            if(i > 0) p.con = new Con("1.2.3." + i);
            p.add();
        }
        Vars.player = all[0];
        Application app = Core.app;
        List<Runnable> posted = new ArrayList<>();
        Core.app = new arc.mock.MockApplication(){
            @Override
            public void post(Runnable runnable){
                posted.add(runnable);
            }
        };
        try{
            for(int tick = 0; tick < PLAYER_TICKS; tick++){
                Time.update();
                rules.env = tick / 300 % 3 == 1 ? Env.terrestrial | Env.scorching : Env.terrestrial;
                if(tick % 25 == 0 && Groups.unit.size() < 14) logUnit(make(types[rand.random(types.length - 1)], Team.get(rand.random(1, 2)), spot(rand), spot(rand), rand));
                for(Player p : all) if(rand.random(15) == 0) playerAct(p, all, rand);
                for(Player p : all) if(p.isAdded()) p.update();
                // a unit left to its AI would follow a flow field, which another thread makes when it can
                for(Unit o : Groups.unit) if(!(o.controller() instanceof Player)) tame(o);
                Groups.unit.updatePhysics();
                Vars.state.teams.updateTeamStats();
                Vars.asyncCore.begin();
                Groups.unit.update();
                Vars.asyncCore.end();
                List<Runnable> run = new ArrayList<>(posted);
                posted.clear();
                for(Runnable r : run) r.run();
                for(Player p : all) logPlayer(p);
                if(tick % 10 == 0) for(Player p : all) askPlayer(p);
                if(tick % 12 == 0) for(Unit o : Groups.unit) logUnit(o);
            }
            for(Player p : all) p.remove();
        }finally{
            Core.app = app;
            Vars.player = null;
        }
        for(Team team : new Team[]{Team.sharded, Team.crux}) for(Item item : Vars.content.items()) log.row(TILE, team.core().items.get(item));

        // the plans another player shows
        Player shows = Player.create();
        for(int i = 0; i < 120; i++){
            int group = rand.random(i / 8, i / 8 + 1), count = rand.random(3) == 0 ? 600 : rand.random(4);
            Seq<BuildPlan> plans = new Seq<>(BuildPlan.class);
            for(int j = 0; j < count; j++) plans.add(new BuildPlan(j, i, 0, Blocks.copperWall));
            shows.handlePreviewPlans(group, rand.random(9) == 0 ? null : plans);
            shows.lastPreviewPlanTimestamp = Time.millis() + (rand.random(3) == 0 ? -5000 : 500000);
            Seq<BuildPlan> now = shows.getPreviewPlans();
            log.row(ASK, group, now.size, now.isEmpty() ? -1 : now.first().y, now.isEmpty() ? -1 : now.peek().x, shows.previewPlansAssembling.size, shows.lastPreviewPlanGroup,
                shows.receivingNewPlanGroup, shows.previewPlansDirty);
            if(i % 40 == 39) shows.reset();
        }

        Player reader = Player.create();
        reader.con = new Con("5.6.7.8");
        for(int i = 0; i < 40; i++){
            WorldLabel label = WorldLabel.create();
            label.set(rand.random(400f), rand.random(400f));
            label.text = rand.random(5) == 0 ? null : "label é " + rand.random(1000);
            label.fontSize = rand.random(3f);
            label.z = rand.random(100f);
            label.flags = (byte)rand.random(31);
            label.duration = rand.random(2) == 0 ? -1f : rand.random(1f);
            if(rand.random(2) == 0) label.parent = make(UnitTypes.flare, Team.sharded, spot(rand), spot(rand), rand);
            label.expired = rand.random(3) == 0 ? null : () -> log.row(EVENT, 7, label.id);
            log.row(ASK, label.id, label.clipSize());
            byte[] sent = bytesOf(label::writeSync);
            logBytes(sent);
            WorldLabel seen = WorldLabel.create();
            seen.readSync(readsOf(sent));
            logSynced(seen);
            log.row(ASK, seen.id, seen.clipSize(), seen.fontSize, seen.z, seen.flags, idOf(seen.parent), seen.text == null ? 0 : seen.text.hashCode());
            if(rand.random(2) == 0){
                Player to = rand.random(1) == 0 ? reader : shows;
                label.show(to);
                log.row(ASK, label.isAdded(), reader.con.localEntities.size);
                if(rand.random(1) == 0) label.show(to);
                if(rand.random(1) == 0) label.hide(to);
                log.row(ASK, label.isAdded(), reader.con.localEntities.size);
            }else{
                label.add();
                for(int j = 0; j < 70 && label.isAdded(); j++){
                    Time.update();
                    label.update();
                    log.row(ASK, label.isAdded(), label.duration);
                }
                if(label.isAdded()) label.hide();
            }
            log.row(ASK, Groups.sync.size(), Groups.all.size());
        }
        log.row(END, (int)Mathf.rand.getState(0), (int)Mathf.rand.getState(1));
        String out = "{\"log\": " + log.json() + "}\n";
        log = null;
        return out;
    }

    // What only a client sees.

    static <T> T unmade(Class<T> type) throws Exception{
        var unsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafe.setAccessible(true);
        return type.cast(((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(type));
    }

    static final int SEEN = 12, HEARD = 13, SHAKE = 14, LOOP = 15;

    /** A sound that logs where it plays. */
    static class Heard extends arc.audio.Sound{
        final int id;

        Heard(int id){ this.id = id; }

        @Override public int at(float x, float y, float pitch, float volume){
            log.row(HEARD, id, x, y, pitch, volume);
            return -1;
        }
    }

    static class Shaker extends Renderer{
        @Override public void shake(float intensity, float duration){ log.row(SHAKE, intensity, duration); }
        @Override public float getDisplayScale(){ return 2.5f; }
    }

    /** What is told of a changed tile, and draws none. */
    static class NoBlocks extends mindustry.graphics.BlockRenderer{
        @Override public void recacheWall(Tile tile){}
        @Override public void recacheBuilding(mindustry.graphics.BuildingCacheLayer layer, Tile tile){}
        @Override public void invalidateTile(Tile tile){}
        @Override public void addFloorIndex(Tile tile){}
        @Override public void removeFloorIndex(Tile tile){}
        @Override public void addOverlayIndex(Tile tile){}
        @Override public void removeOverlayIndex(Tile tile){}
        @Override public void updateShadow(Building build){}
        @Override public void updateShadowTile(Tile tile){}
    }

    static class NoFloors extends mindustry.graphics.FloorRenderer{
        @Override public void recacheTile(Tile tile){}
    }

    static class NoMinimap extends mindustry.graphics.MinimapRenderer{
        @Override public void update(Tile tile){}
    }

    static class Loops extends mindustry.audio.SoundControl{
        @Override public void loop(arc.audio.Sound sound, Position pos, float volume, float pitch){
            log.row(LOOP, sound instanceof Heard h ? h.id : -1, pos.getX(), pos.getY(), volume, pitch);
        }
    }

    static void put(Object of, String name, Object value) throws Exception{
        Class<?> c = of.getClass();
        while(true){
            try{
                var field = c.getDeclaredField(name);
                field.setAccessible(true);
                field.set(of, value);
                return;
            }catch(NoSuchFieldException e){
                c = c.getSuperclass();
            }
        }
    }

    /** With an empty array, no team has seen anything. */
    static void darken(boolean dark) throws Exception{
        var fog = FogControl.class.getDeclaredField("fog");
        fog.setAccessible(true);
        fog.set(Vars.fogControl, dark ? java.lang.reflect.Array.newInstance(fog.getType().getComponentType(), 256) : null);
    }

    static class Hand extends mindustry.input.InputHandler{
        Seq<BuildPlan> all;
        boolean matches;

        @Override public Eachable<BuildPlan> allPlans(){ return all; }
        @Override public boolean planMatches(BuildPlan plan){ return matches; }
        @Override public void useSchematic(Schematic schem, boolean checkHidden){}
        @Override public void drawBreaking(BuildPlan plan){ log.row(EVENT, 8, plan.x, plan.y, plan.animScale); }
    }

    /** Logs the effects there are, and ends them. */
    static void logEffects(UnitType type){
        Seq<EffectState> found = new Seq<>();
        for(Drawc d : Groups.draw) if(d instanceof EffectState e) found.add(e);
        for(EffectState e : found){
            log.row(SEEN, e.effect == type.treadEffect ? -1 : e.effect.id, e.x, e.y, e.rotation, e.lifetime, e.color.r, e.color.g, e.color.b, e.color.a);
            if(e.data instanceof LegDestroyData d) log.row(SEEN, d.a.x, d.a.y, d.b.x, d.b.y, d.region == type.legRegion, d.region == type.legBaseRegion);
            e.remove();
        }
    }

    static String looks() throws Exception{
        muteBuilding();
        // an effect takes its next ID as it goes into a pool
        var pools = Pools.class.getDeclaredField("typePools");
        pools.setAccessible(true);
        ((ObjectMap<?, ?>)pools.get(null)).clear();
        Rand rand = new Rand(seed + 13000);
        makeMap(rand);
        Mathf.rand.setSeed(seed + 13001);
        Time.clear();
        Time.setInternalTime(0);
        Time.setDeltaProvider(() -> 1f);
        Time.update();
        Time.globalTime = 0f;
        VectorsView.setup();
        Core.camera.position.set(200f, 200f);
        Core.camera.resize(700f, 700f);
        var last = EntityGroup.class.getDeclaredField("lastId");
        last.setAccessible(true);
        last.setInt(null, 5000);

        TextureRegion plain = Core.atlas.find("plain"), wide = Core.atlas.find("wide"), half = Core.atlas.find("half");
        Shaker renderer = unmade(Shaker.class);
        renderer.enableEffects = renderer.showPings = true;
        NoBlocks noBlocks = unmade(NoBlocks.class);
        put(noBlocks, "floor", unmade(NoFloors.class));
        put(renderer, "blocks", noBlocks);
        put(renderer, "minimap", unmade(NoMinimap.class));
        Loops loops = unmade(Loops.class);
        Hand hand = unmade(Hand.class);
        Renderer oldRenderer = Vars.renderer;
        Control oldControl = Vars.control;
        Player oldPlayer = Vars.player;
        Graphics oldGraphics = Core.graphics;
        Font oldFont = mindustry.ui.Fonts.outline;
        Rand oldRand = VectorsView.rand;
        boolean chat = Core.settings.getBool("playerchat");
        float opacity = Renderer.bridgeOpacity;

        Seq<Runnable> undo = new Seq<>();
        log = new Log(400);
        List<String> wakes = new ArrayList<>(), beams = new ArrayList<>(), names = new ArrayList<>();
        String font;
        try{
            Vars.headless = false;
            Vars.renderer = renderer;
            Vars.control = unmade(Control.class);
            Vars.control.sound = loops;
            Vars.control.input = hand;
            darken(true);
            Vars.state.rules.unitCap = 1000;
            Player own = Player.create();
            own.team(Team.sharded);
            Vars.player = own;

            // steps, treads, wakes, and the end of legs
            int sounds = 0;
            for(Block block : Vars.content.blocks()) if(block instanceof mindustry.world.blocks.environment.Floor f && f.walkSound != Sounds.none){
                var old = f.walkSound;
                undo.add(() -> f.walkSound = old);
                f.walkSound = new Heard(++sounds);
            }
            // the port draws the look of rubble and scorches from a source of its own (Effect.luau)
            Seq<Block> rubble = Vars.content.blocks().select(b -> b.createRubble);
            rubble.each(b -> b.createRubble = false);
            undo.add(() -> rubble.each(b -> b.createRubble = true));
            // a floor's colour comes from its sprite: one in four has none here, and gives water's
            for(Block block : Vars.content.blocks()){
                if(block instanceof mindustry.world.blocks.environment.Floor f && f != Blocks.air && (f == Blocks.water || f.id % 4 != 0)){
                    var old = f.mapColor;
                    undo.add(() -> f.mapColor = old);
                    f.mapColor = new Color(f.id * 37 % 100 / 100f, f.id * 53 % 100 / 100f, f.id * 71 % 100 / 100f);
                }
            }
            UnitType[] types = {UnitTypes.dagger, UnitTypes.fortress, UnitTypes.scepter, UnitTypes.reign, UnitTypes.vela, UnitTypes.atrax, UnitTypes.spiroct, UnitTypes.arkyid, UnitTypes.toxopid,
                UnitTypes.merui, UnitTypes.anthicus, UnitTypes.tecta, UnitTypes.stell, UnitTypes.precept, UnitTypes.conquer, UnitTypes.risso, UnitTypes.sei, UnitTypes.aegires};
            for(UnitType type : types){
                var step = type.stepSound;
                var move = type.tankMoveSound;
                boolean scorch = type.createScorch;
                undo.add(() -> {
                    type.stepSound = step;
                    type.tankMoveSound = move;
                    type.createScorch = scorch;
                    type.legRegion = type.legBaseRegion = null;
                });
                type.stepSound = new Heard(++sounds);
                type.tankMoveSound = new Heard(++sounds);
                type.legRegion = plain;
                type.legBaseRegion = wide;
                type.createScorch = false;
            }
            for(int i = 0; i < types.length * 6; i++){
                UnitType type = types[i % types.length];
                clearing();
                Vars.state.rules.fog = i % 5 == 0;
                Team team = rand.random(2) == 0 ? Team.sharded : Team.crux;
                Unit u = make(type, team, rand.random(60f, 340f), rand.random(60f, 340f), rand);
                Vec2 way = new Vec2().trns(rand.random(360f), type.speed);
                log.row(OP, i, type.id, u.id, team.id, u.x, u.y);
                logEffects(type);
                for(int j = 0; j < 90 && u.isAdded(); j++){
                    if(j % 30 == 29) way.setAngle(rand.random(360f));
                    if(rand.random(5) > 0) u.moveAt(way);
                    if(u instanceof WaterMovec){
                        // one that flies leaves no wake, and one that is added again starts a new one
                        if(i / types.length % 3 == 1 && j >= 30 && j < 60) u.elevation = 1f;
                        if(i / types.length % 3 == 2 && j == 40){
                            u.remove();
                            u.add();
                        }
                    }
                    Time.update();
                    u.update();
                    if(u.isAdded() && j % 2 == 0) u.move(way.x, way.y);
                    logEffects(type);
                    log.row(TILE, j, (int)Mathf.rand.getState(0));
                    if(u instanceof WaterMovec && j % 15 == 14){
                        // in fog the type draws nothing, and the wake is there still
                        boolean fog = Vars.state.rules.fog;
                        float x = u.x;
                        Vars.state.rules.fog = true;
                        Team was = u.team;
                        u.team = Team.crux;
                        u.x = j % 30 == 29 ? -100f : 100f;
                        Draw.reset();
                        Draw.z(5f);
                        String drew = VectorsView.drawn(u::draw);
                        wakes.add("{\"at\": " + row(i, j, Draw.z()) + ", \"draws\": " + drew + "}");
                        u.x = x;
                        u.team = was;
                        Vars.state.rules.fog = fog;
                    }
                }
                log.row(OP, u.isAdded(), u.x, u.y, u.health, (int)Mathf.rand.getState(0));
                Vars.state.rules.damageExplosions = rand.random(1) == 0;
                if(u.isAdded()) u.destroy();
                logEffects(type);
                log.row(OP, u.isAdded(), Groups.all.size(), (int)Mathf.rand.getState(0));
            }
            Vars.state.rules.fog = false;
            Vars.state.rules.damageExplosions = true;

            // what a builder draws
            Renderer.bridgeOpacity = 0.75f;
            Block[] blocks = {Blocks.copperWall, Blocks.titaniumWallLarge, Blocks.itemBridge, Blocks.copperWallLarge, Blocks.thoriumWall};
            var bridge = (mindustry.world.blocks.distribution.ItemBridge)Blocks.itemBridge;
            undo.add(() -> {
                for(Block block : blocks) block.fullIcon = null;
                bridge.bridgeRegion = bridge.arrowRegion = null;
            });
            for(Block block : blocks) block.fullIcon = half;
            bridge.bridgeRegion = plain;
            bridge.arrowRegion = wide;
            UnitType[] builders = {UnitTypes.poly, UnitTypes.alpha, UnitTypes.nova, UnitTypes.mega};
            // the cores went with the units' ends
            Vars.world.tile(12, 12).setBlock(Blocks.coreShard, Team.sharded, 0);
            Vars.world.tile(37, 36).setBlock(Blocks.coreShard, Team.crux, 0);
            for(int i = 0; i < 160; i++){
                clearing();
                Unit u = make(builders[i % builders.length], rand.random(3) == 0 ? Team.crux : Team.sharded, rand.random(100f, 300f), rand.random(100f, 300f), rand);
                if(rand.random(3) == 0) u.controller(own);
                Vars.state.rules.infiniteResources = rand.random(4) == 0;
                Vars.state.set(rand.random(6) == 0 ? GameState.State.paused : GameState.State.playing);
                hand.matches = rand.random(2) == 0;
                hand.all = new Seq<>();
                Time.time = rand.random(1000f);
                Time.globalTime = rand.random(1000f);
                int count = rand.random(3);
                for(int j = 0; j < count; j++){
                    Block block = blocks[rand.random(blocks.length - 1)];
                    int x = u.tileX() + rand.random(-6, 6), y = u.tileY() + rand.random(-6, 6);
                    BuildPlan plan = rand.random(3) == 0 ? new BuildPlan(x, y) : new BuildPlan(x, y, rand.random(3), block);
                    int away = rand.random(12);
                    if(away == 0) plan.x += 60;
                    if(away == 1 || away == 2){
                        // on the map, and mostly too far
                        plan.x = u.tileX() < 25 ? 48 : 1;
                        plan.y = u.tileY() < 25 ? 48 : 1;
                    }
                    u.plans.addLast(plan);
                    if(plan.block == Blocks.itemBridge){
                        BuildPlan other = new BuildPlan(x + 2, y, 0, Blocks.itemBridge);
                        plan.config = new Point2(2, 0);
                        u.plans.addLast(other);
                    }
                }
                // a site that is being built, under the first plan or the last one worked on
                BuildPlan first = u.plans.size == 0 ? null : u.plans.first();
                boolean site = first != null && !first.breaking && rand.random(2) == 0 && Build.validPlace(first.block, u.team, first.x, first.y, first.rotation);
                if(site) Build.beginPlace(u, first.block, u.team, first.x, first.y, first.rotation, null);
                u.updateBuilding = rand.random(3) > 0;
                u.buildAlpha = rand.random(1f);
                BuildPlan done = rand.random(2) == 0 ? null : rand.random(1) == 0 && first != null ? first : new BuildPlan(u.tileX() + rand.random(-3, 3), u.tileY() + rand.random(-3, 3), 0, Blocks.copperWall);
                if(done != null && done != first && rand.random(2) == 0) done.breaking = true;
                put(u, "lastActive", done);
                put(u, "lastSize", rand.random(1, 4));
                log.row(OP, i, u.id, u.plans.size, site, u.activelyBuilding(), done == null);
                Draw.reset();
                Draw.z(5f);
                String drew = VectorsView.drawn(u::drawBuilding);
                beams.add("{\"at\": " + row(i, Draw.z(), (int)Mathf.rand.getState(0)) + ", \"draws\": " + drew + "}");
            }
            Vars.state.rules.infiniteResources = false;
            Vars.state.set(GameState.State.playing);
            clearing();

            // names, chat and pings
            VectorsView.rand = new Rand(seed + 13002);
            font = VectorsView.fnt("", false);
            mindustry.ui.Fonts.outline = VectorsView.font("outline", font);
            Icon.adminSmall = new arc.scene.style.TextureRegionDrawable(half);
            String[] texts = {"Hello, world!", "two\nlines", "a [red]marked[] word and enough others to be wrapped at a hundred", "x", ""};
            for(int i = 0; i < 120; i++){
                clearing();
                Player p = Player.create();
                p.team(rand.random(2) == 0 ? Team.crux : Team.sharded);
                p.name = i % 20 == 19 ? null : texts[rand.random(texts.length - 1)];
                p.color.set(rand.random(1f), rand.random(1f), rand.random(1f), 1f);
                p.admin = rand.random(1) == 0;
                Unit u = make(builders[i % builders.length], p.team(), rand.random(0f, 400f), rand.random(0f, 400f), rand);
                if(rand.random(9) > 0) p.unit(u);
                p.set(u.x + (rand.random(9) == 0 ? 1000f : rand.random(5f)), u.y);
                p.lastText = rand.random(3) == 0 ? null : texts[rand.random(texts.length - 1)];
                p.textFadeTime = rand.random(2) == 0 ? 0f : rand.random(1f);
                p.typing = rand.random(1) == 0;
                p.pingTime = rand.random(2) > 0 ? 0f : rand.random(1) == 0 ? rand.random(1f) : rand.random(0.95f, 1f);
                p.pingX = rand.random(400f);
                p.pingY = rand.random(400f);
                p.pingText = rand.random(1) == 0 ? null : texts[rand.random(texts.length - 1)];
                Vars.player = rand.random(4) == 0 ? p : own;
                Vars.state.rules.fog = rand.random(3) == 0;
                Vars.state.rules.showOtherTeamPings = rand.random(1) == 0;
                Core.settings.put("playerchat", rand.random(3) > 0);
                mindustry.ui.Fonts.outline.setUseIntegerPositions(rand.random(1) == 0);
                float scale = rand.random(1) == 0 ? 1f : 1.5f;
                arc.scene.ui.layout.Scl.setProduct(scale);
                Time.time = rand.random(1000f);
                Draw.reset();
                Draw.z(5f);
                String drew = VectorsView.drawn(p::draw);
                names.add("{\"at\": " + row(i, Draw.z(), p.pingTime, mindustry.ui.Fonts.outline.usesIntegerPositions(), mindustry.ui.Fonts.outline.getData().scaleX, (int)Mathf.rand.getState(0)) + ", \"draws\": " + drew + "}");
                Vars.player = own;
            }
            Vars.state.rules.fog = false;
            Vars.state.rules.showOtherTeamPings = false;
            clearing();

            // a group that draws what the camera shows, and one that updates at its own rate
            EntityGroup<Decal> marks = new EntityGroup<>(Decal.class, false, false);
            for(int i = 0; i < 60; i++){
                Decal d = Decal.create();
                d.region = wide;
                d.set(rand.random(-300f, 700f), rand.random(-300f, 700f));
                marks.add(d);
            }
            for(int i = 0; i < 20; i++){
                Core.camera.position.set(rand.random(400f), rand.random(400f));
                Core.camera.resize(rand.random(500f), rand.random(500f));
                log.row(OP, i);
                marks.draw(d -> log.row(ASK, d.id));
            }
            var graphics = new arc.mock.MockGraphics(){
                long frame = 3;
                float took;
                @Override public long getFrameId(){ return frame; }
                @Override public float getDeltaTime(){ return took; }
            };
            Core.graphics = graphics;
            Time.setInternalTime(0);
            Time.update();
            int[] fired = {0};
            class Ticker extends Decal{
                @Override public void update(){
                    log.row(ASK, Time.delta, Time.time, fired[0]);
                    if(fired[0] % 3 == 0) Time.run(4f, () -> log.row(EVENT, 9, Time.time));
                    fired[0]++;
                }
            }
            EntityGroup<Ticker> ticking = new EntityGroup<>(Ticker.class, false, false);
            ticking.add(new Ticker());
            Time.setDeltaProvider(() -> 1.25f);
            for(int i = 0; i < 80; i++){
                graphics.took = rand.random(6) == 0 ? rand.random(0.5f) : rand.random(0.04f);
                if(rand.random(5) > 0) graphics.frame++;
                Time.update();
                if(rand.random(4) == 0) Time.run(3f, () -> log.row(EVENT, 10, Time.time));
                if(i % 4 < 3) ticking.fixedUpdate(i < 40 ? 60 : 25);
                else ticking.fixedUpdate(100, 3);
                log.row(OP, i, Time.delta, Time.time);
            }
            log.row(END, (int)Mathf.rand.getState(0));
        }finally{
            Vars.headless = true;
            Vars.renderer = oldRenderer;
            Vars.control = oldControl;
            darken(false);
            undo.each(Runnable::run);
            Vars.player = oldPlayer;
            Core.graphics = oldGraphics;
            mindustry.ui.Fonts.outline = oldFont;
            Icon.adminSmall = null;
            VectorsView.rand = oldRand;
            Renderer.bridgeOpacity = opacity;
            Core.settings.put("playerchat", chat);
            arc.scene.ui.layout.Scl.setProduct(1f);
            Vars.state.rules.fog = Vars.state.rules.infiniteResources = false;
            Time.setDeltaProvider(() -> 1f);
            Time.clear();
            Groups.clear();
            Core.batch = null;
            Core.camera = null;
            Core.atlas = null;
        }
        String out = "{\"log\": " + log.json() + ",\n\"wakes\": " + rows(wakes) + ",\n\"beams\": " + rows(beams) + ",\n\"names\": " + rows(names) + ",\n\"font\": " + VectorsView.quote(font) + "}\n";
        log = null;
        return out;
    }
}

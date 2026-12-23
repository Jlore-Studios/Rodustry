// Rodustry: original file (GPL-3.0).
// The entities lane's test vectors (docs/LANES.md): what upstream's entity code returns for fixed inputs, written to
// RODUSTRY_OUT/vectors/entity-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsEntities.java
//
// Floats are written as their bits (Float.floatToRawIntBits), so the specs compare them exactly.
package rodustry;

import arc.*;
import arc.func.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.pooling.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.game.*;
import mindustry.gen.*;
import org.junit.jupiter.api.*;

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
}

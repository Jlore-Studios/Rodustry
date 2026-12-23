// Rodustry: original file (GPL-3.0).
// The bullets lane's test vectors (docs/LANES.md): what upstream's status effects, damage and bullets do for fixed
// inputs, written to RODUSTRY_OUT/vectors/bullets-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsBullets.java
//
// Floats are written as their bits (Float.floatToRawIntBits), so the specs compare them exactly.
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.pooling.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.entities.bullet.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.environment.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsBullets{
    static final int seed = 20261223;

    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);

        Throwable[] error = {null};
        boolean[] done = {false};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    boot(this);
                    save(dir, "status", status());
                    save(dir, "armor", armor());
                    save(dir, "area", area());
                    save(dir, "caps", caps());
                    save(dir, "predict", predict());
                    save(dir, "spill", spill());
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new arc.backend.headless.HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new Exception(error[0]);
    }

    /** Boots the whole game headless, as Vectors.java's build() does. */
    static void boot(ApplicationCore core) throws Exception{
        Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-vectors").toFile()));
        Vars.headless = true;
        Vars.net = new mindustry.net.Net(null);
        Vars.tree = new FileTree();
        Vars.init();
        Vars.world = new World();
        Vars.content.createBaseContent();
        core.add(Vars.logic = new Logic());
        core.add(Vars.netServer = new NetServer());
        Vars.content.init();
    }

    static void save(java.nio.file.Path dir, String name, String text) throws Exception{
        java.nio.file.Files.write(dir.resolve("bullets-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    /** A JSON array of the values: floats as bits, booleans as 0 or 1, strings quoted, a Raw as it is. */
    static String row(Object... values){
        StringJoiner join = new StringJoiner(",", "[", "]");
        for(Object v : values){
            if(v instanceof Float f) join.add(Integer.toString(Float.floatToRawIntBits(f)));
            else if(v instanceof Boolean b) join.add(b ? "1" : "0");
            else if(v instanceof String s) join.add("\"" + s + "\"");
            else if(v instanceof Raw r) join.add(r.text);
            else join.add(String.valueOf(v));
        }
        return join.toString();
    }

    record Raw(String text){}

    static String rows(Iterable<String> rows){
        return "[\n" + String.join(",\n", rows) + "\n]";
    }

    static Object field(Class<?> type, Object on, String name) throws Exception{
        Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        return field.get(on);
    }

    // ---- status effects, shields and armor ----

    /** Empties the pool of status entries: an entry keeps its multipliers when it's freed, so each case starts clean. */
    static void clearEntries(){
        Pools.get(StatusEntry.class, StatusEntry::new).clear();
    }

    static int kills;

    /** Counts what asks it to die, which upstream's own kill would look up by an id no group has. */
    static class CountedUnit extends MechUnit{
        @Override
        public void kill(){
            kills++;
        }

        /** So that update asks for no other reason: space, a floor here, is solid. */
        @Override
        public boolean canPassOn(){
            return true;
        }
    }

    /** Damage.applyArmor: damage, armor, result, then a multiplier and ShieldComp.damageArmorMult's armor with it. */
    static String armor(){
        Rand rand = new Rand(seed);
        List<String> rows = new ArrayList<>();
        for(int i = 0; i < 300; i++){
            float damage = rand.random(60f), armor = rand.random(3) == 0 ? damage : rand.random(90f);
            float mult = rand.random(1f);
            rows.add(row(damage, armor, Damage.applyArmor(damage, armor), mult, Damage.applyArmor(damage, armor * mult)));
        }
        return rows(rows);
    }

    @SuppressWarnings("unchecked")
    static String unitState(MechUnit u, int triggers) throws Exception{
        Seq<StatusEntry> statuses = (Seq<StatusEntry>)field(MechUnit.class, u, "statuses");
        StringJoiner entries = new StringJoiner(",", "[", "]");
        for(StatusEntry e : statuses) entries.add(row(e.effect.id, e.time, e.damageTime));
        StringJoiner bits = new StringJoiner(",", "[", "]");
        for(int i = u.statusBits().nextSetBit(0); i >= 0; i = u.statusBits().nextSetBit(i + 1)) bits.add("" + i);
        var color = u.statusColor();
        return row(u.health, u.shield, u.hitTime, u.shieldAlpha, u.dead, u.speedMultiplier, u.damageMultiplier,
            u.healthMultiplier, u.reloadMultiplier, u.buildSpeedMultiplier, u.dragMultiplier, u.armorOverride, u.disarmed,
            new Raw(entries.toString()), new Raw(bits.toString()), color.r, color.g, color.b, triggers, kills);
    }

    static String status() throws Exception{
        Rand rand = new Rand(seed);
        List<String> cases = new ArrayList<>();
        int[] triggers = {0};
        Events.run(Trigger.blastFreeze, () -> triggers[0]++);
        Events.run(Trigger.shock, () -> triggers[0]++);

        UnitType type = UnitTypes.dagger;
        type.canDrown = false;
        Seq<StatusEffect> effects = Vars.content.statusEffects();
        String[] floors = {"stone", "shallow-water", "tar", "pooled-cryofluid", "molten-slag", "deep-water", "space"};
        float[] deltas = {1f, 1f, 0.5f, 2.3f, 0.9871f};
        // the effects that react, so pairs that meet come up often
        Seq<StatusEffect> reacting = effects.select(e -> e.opposites.size + e.affinities.size > 0);

        var constructor = type.constructor;
        float speed = type.speed, drag = type.drag, buildSpeed = type.buildSpeed;
        type.constructor = CountedUnit::new;

        Vars.world.resize(3, 3);
        for(int c = 0; c < 120; c++){
            clearEntries();
            Time.delta = 1f;
            Vars.state.rules = new Rules();
            Team team = c % 3 == 0 ? Vars.state.rules.waveTeam : Team.sharded;
            if(c % 4 == 1){
                Vars.state.rules.unitHealthMultiplier = 1.7f;
                Vars.state.rules.teams.get(team).unitHealthMultiplier = 0.45f;
            }
            type.killable = c % 10 != 9;
            type.hovering = c % 8 == 7;
            type.immunities.clear();
            if(c % 5 == 4) for(int i = 0; i < 4; i++) type.immunities.add(effects.random(rand));

            type.speed = rand.random(0.1f, 3f);
            type.drag = c % 9 == 2 ? 0f : rand.random(0.01f, 0.9f);
            type.buildSpeed = rand.random(0.1f, 4f);
            // an effect that does what few of the base ones do: damage at intervals, or healing
            StatusEffect changed = StatusEffects.wet;
            float[] before = {changed.damage, changed.intervalDamageTime, changed.intervalDamage};
            boolean change = c % 3 == 1;
            if(change){
                changed.damage = c % 2 == 0 ? -rand.random(0.7f) : 0f;
                changed.intervalDamageTime = c % 4 == 0 ? 3f : rand.random(0.5f, 6f);
                changed.intervalDamage = rand.random(9f);
                changed.intervalDamagePierce = rand.chance(0.5);
            }

            MechUnit unit = (MechUnit)type.create(team);
            unit.controller(new UnitController(){
                Unit on = unit;
                @Override public void unit(Unit u){ on = u; }
                @Override public Unit unit(){ return on; }
                @Override public void updateUnit(){}
                @Override public boolean isValidController(){ return true; }
            });
            unit.set(8f, 8f);
            unit.elevation = c % 6 == 5 ? 1f : 0f;
            unit.health = unit.maxHealth = rand.random(20f, 900f);
            unit.armor = rand.random(3) == 0 ? 0f : rand.random(12f);
            triggers[0] = 0;
            kills = 0;
            Mathf.rand.setSeed(c);
            Floor floor = Blocks.stone.asFloor();
            Tile tile = new Tile(1, 1, floor, Blocks.air, Blocks.air);
            Vars.world.tiles.set(1, 1, tile);

            List<String> ops = new ArrayList<>();
            String start = row(team.id, unit.health, unit.armor, unit.elevation, type.killable, type.hovering,
                Vars.state.rules.unitHealthMultiplier, Vars.state.rules.teams.get(team).unitHealthMultiplier,
                new Raw(ids(type.immunities)), type.speed, type.drag, type.buildSpeed,
                changed.damage, changed.intervalDamageTime, changed.intervalDamage, changed.intervalDamagePierce);
            for(int i = 0; i < 45 && unit.health > 0f; i++){
                int pick = rand.random(23);
                StatusEffect effect = change && rand.chance(0.25) ? changed : (rand.chance(0.7) ? reacting : effects).random(rand);
                float duration = rand.random(4) == 0 ? rand.random(3f) : rand.random(4f, 400f);
                String op;
                switch(pick){
                    case 0, 1, 2, 3, 4, 5 -> {
                        unit.apply(effect, duration);
                        op = row("apply", effect.id, duration);
                    }
                    case 6 -> {
                        unit.apply(effect);
                        op = row("apply1", effect.id);
                    }
                    case 7 -> {
                        if(rand.chance(0.3)) duration = 0f;
                        unit.setDuration(effect, duration);
                        op = row("setDuration", effect.id, duration, unit.getDuration(effect));
                    }
                    case 8 -> {
                        unit.unapply(effect);
                        op = row("unapply", effect.id, unit.hasEffect(effect), unit.isBoss(), unit.isImmune(effect));
                    }
                    case 9 -> {
                        if(rand.chance(0.8)) continue;
                        unit.clearStatuses();
                        op = row("clear");
                    }
                    case 10, 11 -> {
                        float value = rand.chance(0.2) ? 1f : rand.random(0.1f, 9f);
                        int which = rand.random(6);
                        switch(which){
                            case 0 -> unit.statusSpeed(value);
                            case 1 -> unit.statusDamageMultiplier(value);
                            case 2 -> unit.statusReloadMultiplier(value);
                            case 3 -> unit.statusMaxHealth(value * 100f);
                            case 4 -> unit.statusBuildSpeed(value);
                            case 5 -> unit.statusDrag(value);
                            default -> unit.statusArmor(value - 1f);
                        }
                        op = row("dynamic", which, value);
                    }
                    case 12 -> {
                        unit.shield = rand.chance(0.2) ? 0.0001f : rand.random(60f);
                        op = row("shield", unit.shield);
                    }
                    case 13, 14 -> {
                        float amount = rand.random(30f);
                        int which = rand.random(9);
                        float mult = rand.random(2f);
                        boolean effectful = rand.chance(0.5);
                        switch(which){
                            case 0, 1 -> unit.damage(amount);
                            case 2 -> unit.damage(amount, effectful);
                            case 3 -> unit.damagePierce(amount);
                            case 4 -> unit.damagePierce(amount, effectful);
                            case 5 -> unit.damageArmorMult(amount, mult, effectful);
                            case 6 -> unit.damageContinuous(amount);
                            case 7 -> unit.damageContinuousPierce(amount);
                            case 8 -> unit.heal(amount);
                            default -> {
                                // a broken health, once in a while
                                if(rand.chance(0.9)) continue;
                                unit.health = Float.NaN;
                                unit.damagePierce(amount);
                            }
                        }
                        op = row("damage", which, amount, effectful, mult);
                    }
                    case 15 -> {
                        String name = floors[rand.random(floors.length - 1)];
                        floor = Vars.content.block(name).asFloor();
                        tile = new Tile(1, 1, floor, Blocks.air, Blocks.air);
                        Vars.world.tiles.set(1, 1, tile);
                        op = row("floor", name);
                    }
                    case 16 -> {
                        Time.delta = deltas[rand.random(deltas.length - 1)];
                        op = row("delta", Time.delta);
                    }
                    default -> {
                        unit.update();
                        op = row("update");
                    }
                }
                ops.add("[" + op + "," + unitState(unit, triggers[0]) + "]");
            }
            cases.add("{\"start\":" + start + ",\"rand\":" + Float.floatToRawIntBits(Mathf.random()) + ",\"ops\":[\n" + String.join(",\n", ops) + "]}");
            changed.damage = before[0];
            changed.intervalDamageTime = before[1];
            changed.intervalDamage = before[2];
            changed.intervalDamagePierce = false;
        }
        type.constructor = constructor;
        type.speed = speed;
        type.drag = drag;
        type.buildSpeed = buildSpeed;
        Time.delta = 1f;
        type.killable = true;
        type.hovering = false;
        type.immunities.clear();
        return rows(cases);
    }

    static String ids(ObjectSet<StatusEffect> set){
        StringJoiner join = new StringJoiner(",", "[", "]");
        for(StatusEffect e : set.toSeq().sort(e -> e.id)) join.add("" + e.id);
        return join.toString();
    }

    // ---- area damage, unit queries, fires and puddles ----

    static List<String> log = new ArrayList<>();

    /** A unit that says what happens to it, and dies in place. */
    static class LoggedUnit extends MechUnit{
        int index;

        @Override
        public void kill(){
            dead = true;
            log.add(row("kill", index));
        }
    }

    /** A building that says what damage it is dealt. */
    static class LoggedBuild extends Building{
        int index;

        @Override
        public void damage(float amount){
            log.add(row("hit", index, amount));
            health -= amount;
        }

        @Override
        public void damage(Team source, float amount){
            log.add(row("team", index, source == null ? -1 : source.id, amount));
            health -= amount;
        }

        @Override
        public void damage(Bullet bullet, Team source, float amount){
            log.add(row("bullet", index, source == null ? -1 : source.id, amount));
            health -= amount;
        }

        /** Upstream's asks the tile's block, which these tiles don't have. */
        @Override
        public float hitSize(){
            return block.size * 8f;
        }

        @Override
        public void puddleOn(Puddle puddle){
            log.add(row("puddleOn", index, puddle.liquid.id));
        }
    }

    /** A tile whose building burns as well as it is told to. */
    static class BurningTile extends Tile{
        float burn;

        BurningTile(int x, int y, Block floor, Block overlay, Block wall){
            super(x, y, floor, overlay, wall);
        }

        @Override
        public float getFlammability(){
            return burn;
        }
    }

    static final Team[] teams = {Team.sharded, Team.crux, Team.derelict, Team.malis};
    static List<LoggedUnit> units = new ArrayList<>();
    static List<LoggedBuild> placed = new ArrayList<>();

    static void emptyWorld(int width, int height){
        Groups.clear();
        Vars.state.rules = new Rules();
        // adding a unit over the cap kills it
        Vars.state.rules.disableUnitCap = true;
        Vars.state.teams = new Teams();
        Vars.state.envAttrs.clear();
        Vars.world.resize(width, height);
        for(int y = 0; y < height; y++){
            for(int x = 0; x < width; x++){
                Vars.world.tiles.set(x, y, new Tile(x, y, Blocks.stone, Blocks.air, Blocks.air));
            }
        }
        Groups.resize(-250f, -250f, width * 8 + 500f, height * 8 + 500f);
        units.clear();
        placed.clear();
        log.clear();
        Time.time = 0f;
        Time.delta = 1f;
        Time.clear();
    }

    static LoggedUnit addUnit(UnitType type, Team team, float x, float y, float elevation, float hitSize, float health){
        var constructor = type.constructor;
        type.constructor = LoggedUnit::new;
        LoggedUnit unit = (LoggedUnit)type.create(team);
        type.constructor = constructor;
        unit.index = units.size();
        unit.controller(new UnitController(){
            Unit on = unit;
            @Override public void unit(Unit u){ on = u; }
            @Override public Unit unit(){ return on; }
            @Override public void hit(Bullet bullet){ log.add(row("heard", unit.index)); }
        });
        unit.set(x, y);
        unit.elevation = elevation;
        unit.hitSize = hitSize;
        unit.health = unit.maxHealth = health;
        unit.armor = 0f;
        unit.vel.setZero();
        unit.add();
        units.add(unit);
        return unit;
    }

    static LoggedBuild addBuild(Block block, Team team, int x, int y, float health){
        LoggedBuild build = new LoggedBuild();
        build.index = placed.size();
        build.block = block;
        build.team = team;
        build.health = health;
        build.tile = Vars.world.tile(x, y);
        build.x = x * 8 + block.offset;
        build.y = y * 8 + block.offset;
        int offset = (block.size - 1) / 2;
        for(int dx = 0; dx < block.size; dx++){
            for(int dy = 0; dy < block.size; dy++){
                Tile tile = Vars.world.tile(x + dx - offset, y + dy - offset);
                if(tile != null) tile.build = build;
            }
        }
        placed.add(build);
        return build;
    }

    static int indexOf(Object o){
        return o instanceof LoggedUnit u ? u.index : o instanceof LoggedBuild b ? 1000 + b.index : -1;
    }

    static Raw takeLog(){
        Raw out = new Raw("[" + String.join(",", log) + "]");
        log.clear();
        return out;
    }

    static Raw unitsAndBuilds(){
        StringJoiner join = new StringJoiner(",", "[", "]");
        for(LoggedUnit u : units){
            int bits = 0;
            for(int i = u.statusBits().nextSetBit(0); i >= 0; i = u.statusBits().nextSetBit(i + 1)) bits += i + 1;
            join.add(row(u.health, u.vel.x, u.vel.y, u.dead, bits, u.getDuration(StatusEffects.burning)));
        }
        for(LoggedBuild b : placed) join.add(row(b.health));
        return new Raw(join.toString());
    }

    static String area() throws Exception{
        Rand rand = new Rand(seed + 1);
        List<String> cases = new ArrayList<>();
        UnitType[] types = {UnitTypes.dagger, UnitTypes.flare, UnitTypes.fortress, UnitTypes.crawler, UnitTypes.atrax};
        Block[] blocks = {Blocks.copperWall, Blocks.copperWallLarge, Blocks.thoriumReactor, Blocks.plastaniumWall};
        BulletType type = UnitTypes.dagger.weapons.first().bullet;
        float multiplier = type.buildingDamageMultiplier;
        type.buildingDamageMultiplier = 0.3f;
        BulletType fireball = Bullets.fireball;
        Bullets.fireball = new BulletType(){
            @Override
            public Bullet create(Entityc owner, Team team, float x, float y, float angle, float damage, float velocityScl, float lifetimeScl, Object data){
                log.add(row("fireball", team.id, x, y, angle, damage, velocityScl, lifetimeScl));
                return null;
            }
        };
        Bullets.fireball.damage = fireball.damage;
        Events.on(UnitDamageEvent.class, e -> log.add(row("damaged", indexOf(e.unit))));
        Events.on(UnitBulletDestroyEvent.class, e -> log.add(row("destroyed", indexOf(e.unit))));

        for(int c = 0; c < 90; c++){
            emptyWorld(26, 22);
            List<String> start = new ArrayList<>();
            int count = rand.random(1, 14);
            for(int i = 0; i < count; i++){
                int t = rand.random(types.length - 1);
                Team team = teams[rand.random(teams.length - 1)];
                float x = rand.random(208f), y = rand.random(176f), hitSize = rand.random(4f, 30f), health = rand.random(5) == 0 ? rand.random(30f) : rand.random(3000f, 9000f);
                float elevation = rand.chance(0.35) ? 1f : rand.chance(0.1) ? 0.05f : 0f;
                addUnit(types[t], team, x, y, elevation, hitSize, health);
                start.add(row("unit", types[t].name, team.id, x, y, elevation, hitSize, health));
            }
            count = rand.random(16);
            for(int i = 0; i < count; i++){
                Block block = blocks[rand.random(blocks.length - 1)];
                Team team = teams[rand.random(teams.length - 1)];
                int x = rand.random(25), y = rand.random(21);
                float health = rand.chance(0.3) ? rand.random(1000f, 4000f) : rand.random(5f, 120f);
                addBuild(block, team, x, y, health);
                start.add(row("build", block.name, team.id, x, y, health));
            }
            Groups.unit.updatePhysics();
            Vars.state.teams.updateTeamStats();
            // the buildings' own tree, which upstream fills as they are added
            for(Team team : teams){
                var tree = new QuadTree<Building>(Vars.world.getQuadBounds(new Rect()));
                for(LoggedBuild b : placed) if(b.team == team) tree.insert(b);
                if(!(team == Team.malis && c % 2 == 0)) team.data().buildingTree = tree;
            }
            // and turrets' ranges, which is only asked whether it holds anything
            if(c % 5 == 0) Team.crux.data().turretTree = null;

            Mathf.rand.setSeed(c);
            List<String> ops = new ArrayList<>();
            for(int i = 0; i < 14; i++){
                Team team = teams[rand.random(teams.length - 1)];
                float x = rand.random(208f), y = rand.random(176f), radius = rand.chance(0.1) ? 0f : rand.random(4f, 90f), damage = rand.random(1f, 70f);
                if(rand.chance(0.3) && placed.size() > 0){
                    var on = placed.get(rand.random(placed.size() - 1));
                    x = on.x;
                    y = on.y;
                }
                boolean air = rand.chance(0.6), ground = rand.chance(0.7), complete = rand.chance(0.4), scaled = rand.chance(0.5);
                int kind = rand.random(13);
                Bullet source = Bullet.create();
                source.type = type;
                source.team = team;
                int updates = 1;
                switch(kind){
                    case 0 -> Damage.damage(x, y, radius, damage);
                    case 1 -> Damage.damage(team, x, y, radius, damage);
                    case 2 -> Damage.damage(team, x, y, radius, damage, air, ground);
                    case 3 -> Damage.damage(team, x, y, radius, damage, complete);
                    case 4 -> Damage.damage(team, x, y, radius, damage, complete, air, ground);
                    case 5 -> Damage.damage(complete ? null : team, x, y, radius, damage, complete, air, ground, scaled, null);
                    case 6 -> Damage.damage(team, x, y, radius, damage, complete, air, ground, scaled, source, 0.5f);
                    case 7 -> Damage.status(complete ? null : team, x, y, radius, StatusEffects.burning, damage, air, ground);
                    case 8 -> Damage.status(team, x, y, radius, StatusEffects.wet, damage, air, ground, 0.4f);
                    case 9 -> Damage.damageUnits(complete ? null : team, x, y, radius, damage, u -> scaled || u.isGrounded(), u -> log.add(row("accepted", indexOf(u))));
                    case 10 -> Damage.tileDamage(complete ? null : team, Math.round(x / 8f), Math.round(y / 8f), radius / 8f, damage);
                    case 11 -> {
                        Damage.dynamicExplosion(x, y, 0f, damage, 0f, radius, air);
                        updates = 60;
                    }
                    case 12 -> {
                        Damage.dynamicExplosion(x, y, damage, damage, 0f, radius, true, air, complete ? team : null);
                        updates = 60;
                    }
                    default -> {
                        Damage.dynamicExplosion(x, y, 80f, damage, 900f, radius, false, Fx.dynamicExplosion, 4f);
                        updates = 60;
                    }
                }
                for(int u = 0; u < updates; u++) Time.update();
                ops.add(row(kind, team.id, x, y, radius, damage, air, ground, complete, scaled, takeLog(), unitsAndBuilds()));
            }

            List<String> asks = new ArrayList<>();
            for(int i = 0; i < 16; i++){
                Team team = teams[rand.random(teams.length - 1)];
                float x = rand.random(208f), y = rand.random(176f), range = rand.random(5f, 160f), w = rand.random(1f, 90f), h = rand.random(1f, 90f), angle = rand.random(360f);
                boolean air = rand.chance(0.6), ground = rand.chance(0.7);
                Boolf<Unit> odd = u -> indexOf(u) % 3 != 0;
                Boolf<Building> oddBuild = b -> indexOf(b) % 3 != 0;
                boolean wasAir = type.collidesAir, wasGround = type.collidesGround;
                type.collidesAir = air;
                type.collidesGround = ground;
                Bullet hitter = Bullet.create();
                hitter.type = type;
                hitter.team = team;
                Object cast = Damage.linecast(hitter, x, y, angle, range);
                type.collidesAir = wasAir;
                type.collidesGround = wasGround;
                List<Integer> found = new ArrayList<>();
                Units.nearby(team, x, y, w, h, u -> found.add(indexOf(u)));
                found.add(-1);
                Units.nearby((Team)null, x, y, w, h, u -> found.add(indexOf(u)));
                found.add(-1);
                Units.nearby(team, x, y, range, u -> found.add(indexOf(u)));
                found.add(-1);
                Units.nearby(x, y, w, h, u -> found.add(indexOf(u)));
                found.add(-1);
                Units.nearby(new Rect(x, y, w, h), u -> found.add(indexOf(u)));
                found.add(-1);
                Units.nearbyEnemies(team, x, y, w, h, u -> found.add(indexOf(u)));
                found.add(-1);
                Units.nearbyEnemies(team, x, y, range, u -> found.add(indexOf(u)));
                found.add(-1);
                Units.nearbyEnemies(team, new Rect(x, y, w, h), u -> found.add(indexOf(u)));
                Posc target = rand.chance(0.5) || placed.isEmpty() ? units.get(rand.random(units.size() - 1)) : placed.get(rand.random(placed.size() - 1));
                Teamc targetTeam = (Teamc)target;
                asks.add(row(team.id, x, y, range, w, h, angle, air, ground,
                    indexOf(cast),
                    indexOf(Damage.findAbsorber(team, x, y, x + w * 2f, y - h)),
                    indexOf(Units.closestEnemy(team, x, y, range, odd)),
                    indexOf(Units.bestEnemy(team, x, y, range, odd, UnitSorts.weakest)),
                    indexOf(Units.closest(team, x, y, odd)),
                    indexOf(Units.closest(team, x, y, range, odd)),
                    indexOf(Units.closest(team, x, y, range, odd, UnitSorts.strongest)),
                    indexOf(Units.closestOverlap(team, x, y, range, odd)),
                    indexOf(Units.closestBuilding(team, x, y, range, oddBuild)),
                    Units.count(x, y, w, odd),
                    Units.count(x, y, w, h, odd),
                    Units.any(x, y, w, h, odd),
                    Units.nearEnemy(team, x, y, w, h),
                    Units.anyEntities(x, y, w),
                    Units.anyEntities(x, y, w, h),
                    Units.anyEntities(x, y, w, h, ground),
                    Units.anyEntities(x, y, w, h, odd),
                    Units.anyEntities(Vars.world.tile(i, i)),
                    Units.anyEntities(Vars.world.tile(i, i), false),
                    indexOf(target),
                    Units.isHittable(target, air, ground),
                    Units.invalidateTarget(target, team, x, y),
                    Units.invalidateTarget(target, team, x, y, range),
                    Units.invalidateTarget(targetTeam, units.get(0), range),
                    new Raw(found.toString())));
            }
            cases.add("{\"start\":[" + String.join(",", start) + "],\"ops\":[\n" + String.join(",\n", ops) + "],\"asks\":[\n"
                + String.join(",\n", asks) + "],\"rand\":" + Float.floatToRawIntBits(Mathf.random()) + "}");
        }
        type.buildingDamageMultiplier = multiplier;
        Bullets.fireball = fireball;
        Groups.clear();
        return rows(cases);
    }

    /** Units.getCap, getStringCap and canCreate: the rules, then what they come to. */
    static String caps(){
        List<String> rows = new ArrayList<>();
        Rand rand = new Rand(seed + 2);
        UnitType type = UnitTypes.dagger;
        for(int i = 0; i < 60; i++){
            emptyWorld(3, 3);
            Rules rules = Vars.state.rules;
            Team team = teams[rand.random(teams.length - 1)];
            rules.waveTeam = rand.chance(0.7) ? Team.crux : Team.sharded;
            rules.pvp = rand.chance(0.5);
            rules.disableUnitCap = rand.chance(0.1);
            rules.unitCapVariable = rand.chance(0.6);
            rules.unitCap = rand.random(-6, 6);
            type.useUnitCap = rand.chance(0.9);
            team.data().unitCap = rand.random(8);
            int amount = rand.random(8);
            team.data().updateCount(type, amount);
            rows.add(row(team.id, rules.waveTeam.id, rules.pvp, rules.disableUnitCap, rules.unitCapVariable, rules.unitCap,
                type.useUnitCap, team.data().unitCap, amount, Units.getCap(team), Units.getStringCap(team), Units.canCreate(team, type)));
        }
        type.useUnitCap = true;
        return rows(rows);
    }

    /** Predict: the numbers, then each overload's result. */
    static String predict(){
        List<String> rows = new ArrayList<>();
        Rand rand = new Rand(seed + 3);
        emptyWorld(3, 3);
        BulletType type = UnitTypes.dagger.weapons.first().bullet;
        float speed = type.speed;
        boolean keep = type.keepVelocity;
        for(int i = 0; i < 700; i++){
            Time.delta = i % 3 == 0 ? rand.random(0.3f, 2.5f) : 1f;
            float sx = rand.random(200f), sy = rand.random(200f), tx = rand.random(200f), ty = rand.random(200f), v = rand.random(0.2f, 9f);
            float vx = rand.range(4f), vy = rand.range(4f);
            // as fast as the bullet, still, or on top of it
            if(i % 10 == 1){
                vx = v * Time.delta;
                vy = 0f;
            }else if(i % 10 == 2){
                vx = vy = 0f;
                if(i % 20 == 2) v = 0f;
            }else if(i % 10 == 3){
                tx = sx;
                ty = sy;
            }
            // just one time to meet: the equation's discriminant is 0
            if(i % 50 == 4){
                float scale = rand.random(1, 6);
                Time.delta = 1f;
                sx = sy = 0f;
                tx = -4f * scale;
                ty = 3f * scale;
                vx = 5f;
                vy = 0f;
                v = 3f;
            }
            float ox = rand.range(9f), oy = rand.range(9f), sdx = rand.range(3f), sdy = rand.range(3f);
            LoggedUnit src = addUnit(UnitTypes.dagger, Team.sharded, sx, sy, 0f, 8f, 100f), dst = addUnit(UnitTypes.dagger, Team.crux, tx, ty, 0f, 8f, 100f);
            src.deltaX = sdx;
            src.deltaY = sdy;
            dst.deltaX = vx;
            dst.deltaY = vy;
            type.speed = v;
            type.keepVelocity = i % 2 == 0;
            Vec2[] out = {
                Predict.intercept(sx, sy, tx, ty, vx, vy, v).cpy(),
                Predict.intercept((Position)src, dst, v).cpy(),
                Predict.intercept(src, dst, type).cpy(),
                Predict.intercept(src, dst, ox, oy, v).cpy(),
                Predict.intercept(src, dst, ox, oy, false, v).cpy(),
                Predict.intercept(new Vec2(sx, sy), new Vec2(tx, ty), v).cpy(),
                Predict.intercept((Hitboxc)src, (Hitboxc)dst, v).cpy()
            };
            List<Object> values = new ArrayList<>(Arrays.asList(Time.delta, sx, sy, tx, ty, vx, vy, v, ox, oy, sdx, sdy, type.keepVelocity));
            for(Vec2 p : out){
                values.add(p.x);
                values.add(p.y);
            }
            rows.add(row(values.toArray()));
        }
        type.speed = speed;
        type.keepVelocity = keep;
        emptyWorld(3, 3);
        return rows(rows);
    }

    static Raw spills() throws Exception{
        StringJoiner join = new StringJoiner(",", "[", "]");
        for(Tile tile : Vars.world.tiles){
            Puddle p = Puddles.get(tile);
            if(p != null){
                join.add(row(tile.array(), p.liquid.id, p.x, p.y, p.amount, p.isAdded(), field(Puddle.class, p, "accepting"), field(Puddle.class, p, "updateTime"),
                    field(Puddle.class, p, "lastRipple"), field(Puddle.class, p, "effectTime")));
            }
            Fire f = Fires.get(tile);
            if(f != null){
                join.add(row(1000 + tile.array(), f.time, f.lifetime, field(Fire.class, f, "damageTimer"), field(Fire.class, f, "spreadTimer"),
                    field(Fire.class, f, "fireballTimer"), field(Fire.class, f, "puddleFlammability"), field(Fire.class, f, "warmup"), field(Fire.class, f, "animation")));
            }
        }
        return new Raw(join.toString());
    }

    static String spill() throws Exception{
        Rand rand = new Rand(seed + 4);
        List<String> cases = new ArrayList<>();
        for(Trigger trigger : new Trigger[]{Trigger.fireCreate, Trigger.fireExtinguish, Trigger.neoplasmReact}){
            Events.run(trigger, () -> log.add(row("trigger", trigger.ordinal())));
        }
        BulletType fireball = Bullets.fireball, spaceLiquid = Bullets.spaceLiquid;
        Bullets.fireball = new BulletType(){
            @Override
            public void createNet(Team team, float x, float y, float angle, float damage, float velocityScl, float lifetimeScl){
                log.add(row("fireball", team.id, x, y, angle, damage, velocityScl, lifetimeScl));
            }
        };
        Bullets.spaceLiquid = new BulletType(){
            @Override
            public Bullet create(Entityc owner, Team team, float x, float y, float angle, float damage, float velocityScl, float lifetimeScl, Object data){
                log.add(row("spaceLiquid", team.id, x, y, angle, damage, velocityScl, lifetimeScl, ((Liquid)data).id));
                return null;
            }
        };
        String[] floors = {"stone", "stone", "stone", "shallow-water", "tar", "molten-slag", "pooled-cryofluid", "space"};
        Liquid[] liquids = {Liquids.water, Liquids.slag, Liquids.oil, Liquids.cryofluid, Liquids.neoplasm, Liquids.arkycite, Liquids.hydrogen};
        Fires.create(null);
        for(int c = 0; c < 60; c++){
            emptyWorld(6, 5);
            // pools keep what earlier cases left, so each starts with none
            Fire.create();
            Pools.get(Fire.class, null).clear();
            Puddle.create();
            Pools.get(Puddle.class, null).clear();
            Rules rules = Vars.state.rules;
            if(c % 12 == 11) rules.env |= mindustry.world.meta.Env.space;
            if(c % 12 == 10) rules.fire = false;
            if(c % 12 == 9) rules.env &= ~mindustry.world.meta.Env.oxygen;
            if(c % 6 == 5) Vars.state.envAttrs.set(mindustry.world.meta.Attribute.water, rand.random(0.5f));
            if(c % 6 == 4) Vars.state.envAttrs.set(mindustry.world.meta.Attribute.water, rand.random(-0.5f, -0.1f));
            Liquid main = liquids[c % liquids.length];
            StringJoiner tiles = new StringJoiner(",", "[", "]");
            for(int y = 0; y < 5; y++){
                for(int x = 0; x < 6; x++){
                    String floor = floors[rand.chance(c % 4 == 0 ? 0.2 : 0.6) ? 0 : rand.random(floors.length - 1)];
                    Block wall = rand.chance(0.12) ? Blocks.stoneWall : Blocks.air;
                    Tile tile = new Tile(x, y, Vars.content.block(floor), Blocks.air, wall);
                    Vars.world.tiles.set(x, y, tile);
                    float water = -1f, burn = 0f;
                    if(wall == Blocks.air && rand.chance(0.15)){
                        // the water in a building is what neoplasm eats
                        BurningTile burning = new BurningTile(x, y, Vars.content.block(floor), Blocks.air, Blocks.copperWall);
                        Vars.world.tiles.set(x, y, burning);
                        burning.burn = burn = rand.chance(0.7) ? rand.random(14f) : 0f;
                        LoggedBuild build = addBuild(Blocks.copperWall, Team.sharded, x, y, 1000f);
                        water = 0f;
                        if(rand.chance(0.6)){
                            water = rand.random(1f, 40f);
                            build.liquids = new mindustry.world.modules.LiquidModule();
                            build.liquids.add(Liquids.water, water);
                        }
                    }
                    tiles.add(row(floor, wall.name, water, burn));
                }
            }
            StringJoiner on = new StringJoiner(",", "[", "]");
            for(int i = 0; i < 4; i++){
                float x = rand.random(44f), y = rand.random(36f), elevation = i == 3 ? 1f : 0f;
                addUnit(UnitTypes.dagger, teams[i % 2], x, y, elevation, 8f, 5000f);
                on.add(row(teams[i % 2].id, x, y, elevation));
            }
            Groups.unit.updatePhysics();
            Vars.state.teams.updateTeamStats();

            Mathf.rand.setSeed(c);
            List<String> ops = new ArrayList<>();
            for(int i = 0; i < 40; i++){
                Tile tile = Vars.world.tile(rand.random(5), rand.random(4)), source = Vars.world.tile(rand.random(5), rand.random(4));
                Liquid liquid = rand.chance(0.6) ? main : liquids[rand.random(liquids.length - 1)];
                float amount = rand.chance(0.4) ? rand.random(60f, 90f) : rand.random(0.1f, 50f);
                boolean initial = rand.chance(0.5), cap = rand.chance(0.5);
                int kind = rand.random(11);
                float result = 0f;
                // a ripple shows at most every 40 ticks
                Time.time += i % 3 == 0 ? 40f : rand.random(30f);
                float now = Time.time;
                switch(kind){
                    case 0, 1 -> Puddles.deposit(tile, source, liquid, amount, initial, cap);
                    case 2 -> Puddles.deposit(tile, source, liquid, amount);
                    case 3 -> Puddles.deposit(tile, liquid, amount);
                    case 4 -> Fires.create(tile);
                    case 5 -> {
                        Fires.extinguish(tile, amount * 20f);
                        result = Fires.has(tile.x, tile.y) ? 1f : 0f;
                    }
                    case 6 -> result = Puddles.hasLiquid(tile, liquid) ? 1f : 0f;
                    default -> {
                        Time.delta = i % 4 == 0 ? rand.random(0.3f, 1f) : cap ? 1f : rand.random(2f, 8f);
                        for(int u = 0; u < 5; u++){
                            Groups.updatePooling();
                            Time.time += Time.delta;
                            Groups.all.update(e -> e instanceof Firec || e instanceof Puddlec);
                        }
                    }
                }
                ops.add(row(kind, tile.array(), source.array(), liquid.id, amount, initial, cap, Time.delta, now, result, takeLog(), spills(), unitsAndBuilds()));
            }
            cases.add("{\"tiles\":" + tiles + ",\"units\":" + on + ",\"env\":" + rules.env + ",\"fire\":" + rules.fire + ",\"water\":"
                + Float.floatToRawIntBits(Vars.state.envAttrs.get(mindustry.world.meta.Attribute.water)) + ",\"ops\":[\n"
                + String.join(",\n", ops) + "],\"rand\":" + Float.floatToRawIntBits(Mathf.random()) + "}");
        }
        Bullets.fireball = fireball;
        Bullets.spaceLiquid = spaceLiquid;
        emptyWorld(3, 3);
        return rows(cases);
    }
}

// Rodustry: original file (GPL-3.0).
// The bullets lane's test vectors (docs/LANES.md): what upstream's status effects, damage and bullets do for fixed
// inputs, written to RODUSTRY_OUT/vectors/bullets-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsBullets.java tools/extract/VectorsView.java
// VectorsView is there for what it draws into.
//
// Floats are written as their bits (Float.floatToRawIntBits), so the specs compare them exactly.
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.g2d.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.pooling.*;
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.entities.bullet.*;
import mindustry.entities.part.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.graphics.*;
import mindustry.logic.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.distribution.*;
import mindustry.world.blocks.environment.*;
import mindustry.world.meta.*;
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
                    save(dir, "flight", flight());
                    save(dir, "lines", lines());
                    save(dir, "kinds", kinds());
                    save(dir, "strikes", strikes());
                    save(dir, "aimed", aimed());
                    save(dir, "bolts", bolts());
                    save(dir, "spawns", spawns());
                    save(dir, "drawn", drawn());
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

        @Override
        public void kill(){
            dead = true;
            log.add(row("killed", index));
        }

        /** Upstream's, without its event. */
        @Override
        public boolean collision(Bullet other){
            float damage = other.type.buildingDamage(other);
            log.add(row("collision", index, damage));
            health -= damage;
            return block != Blocks.thoriumReactor;
        }

        @Override
        public void heal(float amount){
            log.add(row("heal", index, amount));
            health = Math.min(health + amount, maxHealth);
        }

        @Override
        public void applyHealSuppression(float amount, arc.graphics.Color color){
            log.add(row("suppress", index, amount));
        }

        @Override
        public boolean wasRecentlyHealed(float duration){
            return false;
        }

        void scale(float to){
            timeScale = to;
        }

        @Override
        public void applyBoost(float intensity, float duration){
            log.add(row("boost", index, intensity, duration));
            super.applyBoost(intensity, duration);
        }

        @Override
        public void applySlowdown(float intensity, float duration){
            log.add(row("slowdown", index, intensity, duration));
            super.applySlowdown(intensity, duration);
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
        Time.setInternalTime(0);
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
        build.health = build.maxHealth = health;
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

    // ---- bullets in flight ----

    /** The buildings a search finds, by a plain look at each: the real indexer is the pathfinding lane's. */
    static class PlainIndexer extends BlockIndexer{
        @Override
        public Building findEnemyTile(Team team, float x, float y, float range, Units.BuildingPriorityf priority, Boolf<Building> pred, Team source){
            LoggedBuild best = null;
            for(LoggedBuild b : placed){
                if(b.team != team && b.team != Team.derelict && b.within(x, y, range) && pred.get(b)
                    && (best == null || b.dst2(x, y) < best.dst2(x, y))) best = b;
            }
            return best;
        }

        @Override
        public boolean eachBlock(Team team, float x, float y, float range, Boolf<Building> pred, Cons<Building> cons){
            boolean any = false;
            for(LoggedBuild b : placed){
                if((team == null || b.team == team) && b.within(x, y, range) && pred.get(b)){
                    any = true;
                    cons.get(b);
                }
            }
            return any;
        }

        @Override
        public void allBuildings(float x, float y, float range, Cons<Building> cons){
            for(LoggedBuild b : placed) if(b.within(x, y, range + b.hitSize() / 2f)) cons.get(b);
        }
    }

    /** Sets a field and records it, as [kind, name, value]. */
    static void put(BulletType type, List<String> out, String name, Object value) throws Exception{
        Field field = type.getClass().getField(name);
        String kind;
        Object shown = value;
        if(value instanceof Float) kind = "f";
        else if(value instanceof Integer) kind = "i";
        else if(value instanceof Boolean) kind = "b";
        else if(value instanceof StatusEffect e){ kind = "status"; shown = e.name; }
        else if(value instanceof Liquid l){ kind = "liquid"; shown = l.name; }
        else throw new IllegalArgumentException(name);
        field.set(type, value);
        out.add(row(kind, name, shown));
    }

    /** One of each kind of thing a bullet type can do, each by its own chance. sub is how deep in other types it is. */
    static Raw randomType(BulletType t, Rand rand, int sub) throws Exception{
        List<String> f = new ArrayList<>();
        put(t, f, "speed", rand.chance(0.1) ? 0f : rand.random(0.5f, 9f));
        put(t, f, "damage", rand.random(1f, 60f));
        put(t, f, "lifetime", sub > 0 ? rand.random(3f, 15f) : rand.random(8f, 50f));
        put(t, f, "hitSize", rand.random(1f, 14f));
        if(rand.chance(0.25)) put(t, f, "drag", rand.random(0.2f));
        if(rand.chance(0.15)) put(t, f, "accel", rand.range(0.2f));
        if(rand.chance(0.4)){
            put(t, f, "pierce", true);
            put(t, f, "pierceBuilding", rand.chance(0.6));
            if(rand.chance(0.6)) put(t, f, "pierceCap", rand.random(1, 4));
            if(rand.chance(0.4)) put(t, f, "pierceDamageFactor", rand.random(0.02f));
            if(rand.chance(0.2)) put(t, f, "removeAfterPierce", false);
            if(rand.chance(0.3)) put(t, f, "pierceFragCap", rand.random(2));
        }
        if(rand.chance(0.1)) put(t, f, "collides", false);
        if(rand.chance(0.15)) put(t, f, "collidesAir", false);
        if(rand.chance(0.15)) put(t, f, "collidesGround", false);
        if(rand.chance(0.1)) put(t, f, "collidesTiles", false);
        if(rand.chance(0.2)) put(t, f, "collidesTeam", true);
        if(rand.chance(0.12)){
            put(t, f, "sticky", true);
            put(t, f, "stickyExtraLifetime", rand.random(20f));
        }
        if(rand.chance(0.3)) put(t, f, "hitUnder", true);
        if(rand.chance(0.1)) put(t, f, "collideFloor", true);
        if(rand.chance(0.2)) put(t, f, "collideTerrain", true);
        if(rand.chance(0.15)) put(t, f, "laserBullet", true);
        if(rand.chance(0.4)) put(t, f, "knockback", rand.range(4f));
        if(rand.chance(0.3)) put(t, f, "impact", true);
        if(rand.chance(0.4)){
            put(t, f, "status", rand.chance(0.5) ? StatusEffects.burning : StatusEffects.wet);
            put(t, f, "statusDuration", rand.random(5f, 300f));
            put(t, f, "statusChance", rand.random(0.3f, 1f));
        }
        if(rand.chance(0.3)){
            put(t, f, "splashDamage", rand.random(40f));
            put(t, f, "splashDamageRadius", rand.random(4f, 50f));
            put(t, f, "splashDamagePierce", rand.chance(0.3));
            put(t, f, "scaledSplashDamage", rand.chance(0.5));
        }
        if(rand.chance(0.35)){
            put(t, f, "homingPower", rand.random(0.3f));
            put(t, f, "homingRange", rand.random(20f, 140f));
            put(t, f, "homingDelay", rand.random(-5f, 8f));
        }
        if(rand.chance(0.12)) put(t, f, "followAimSpeed", rand.random(8f));
        if(rand.chance(0.2)){
            put(t, f, "weaveMag", rand.random(4f));
            put(t, f, "weaveScale", rand.random(1f, 9f));
            put(t, f, "weaveRandom", rand.chance(0.6));
        }
        if(rand.chance(0.1)) put(t, f, "rotateSpeed", rand.range(6f));
        if(rand.chance(0.12)){
            put(t, f, "circleShooter", true);
            put(t, f, "circleShooterRadius", rand.random(5f, 40f));
            put(t, f, "circleShooterRadiusSmooth", rand.random(2f, 20f));
            put(t, f, "circleShooterRotateSpeed", rand.random(1f));
        }
        if(rand.chance(0.12)){
            put(t, f, "lightning", rand.random(1, 2));
            put(t, f, "lightningDamage", rand.chance(0.5) ? -1f : rand.random(20f));
            put(t, f, "lightningLength", rand.random(3, 9));
            put(t, f, "lightningLengthRand", rand.random(4));
            put(t, f, "lightningCone", rand.random(360f));
            put(t, f, "lightningAngle", rand.random(40f));
        }
        if(rand.chance(0.15)){
            put(t, f, "puddles", rand.random(1, 3));
            put(t, f, "puddleRange", rand.random(12f));
            put(t, f, "puddleAmount", rand.random(2f, 30f));
            put(t, f, "puddleLiquid", rand.chance(0.5) ? Liquids.water : Liquids.oil);
        }
        if(rand.chance(0.12)){
            put(t, f, "incendAmount", rand.random(1, 3));
            put(t, f, "incendSpread", rand.random(4f, 20f));
            put(t, f, "incendChance", rand.random(0.4f, 1f));
        }
        if(rand.chance(0.12)) put(t, f, "makeFire", true);
        if(rand.chance(0.25)){
            if(rand.chance(0.7)) put(t, f, "healPercent", rand.random(20f));
            if(rand.chance(0.5)) put(t, f, "healAmount", rand.random(20f));
            put(t, f, "collidesTeam", rand.chance(0.9));
        }
        if(rand.chance(0.2)) put(t, f, "lifesteal", rand.random(1f));
        if(rand.chance(0.15)) put(t, f, "pierceArmor", true);
        if(rand.chance(0.2)) put(t, f, "armorMultiplier", rand.random(2f));
        if(rand.chance(0.15)) put(t, f, "maxDamageFraction", rand.random(0.3f));
        if(rand.chance(0.3)) put(t, f, "buildingDamageMultiplier", rand.random(2f));
        if(rand.chance(0.05)) put(t, f, "killShooter", true);
        if(rand.chance(0.05)) put(t, f, "instantDisappear", true);
        if(rand.chance(0.3)) put(t, f, "keepVelocity", false);
        if(rand.chance(0.3)) put(t, f, "scaleKeepVelocity", true);
        if(rand.chance(0.2)){
            put(t, f, "velocityScaleRandMin", rand.random(0.5f, 1f));
            put(t, f, "velocityScaleRandMax", rand.random(1f, 1.5f));
        }
        if(rand.chance(0.2)){
            put(t, f, "lifeScaleRandMin", rand.random(0.5f, 1f));
            put(t, f, "lifeScaleRandMax", rand.random(1f, 1.5f));
        }
        if(rand.chance(0.1)) put(t, f, "createChance", rand.random(0.4f, 1f));
        if(rand.chance(0.05)) put(t, f, "ignoreSpawnAngle", true);
        if(rand.chance(0.2)) put(t, f, "randomAngleOffset", rand.random(20f));
        if(rand.chance(0.2)) put(t, f, "angleOffset", rand.range(30f));
        if(rand.chance(0.15)) put(t, f, "setDefaults", false);
        if(rand.chance(0.15)) put(t, f, "despawnHit", true);
        if(rand.chance(0.1)){
            put(t, f, "suppressionRange", rand.random(20f, 90f));
            put(t, f, "suppressionDuration", rand.random(200f));
        }
        if(rand.chance(0.2)){
            put(t, f, "trailChance", rand.random(1f));
            put(t, f, "trailSpread", rand.random(4f));
            put(t, f, "trailMinVelocity", rand.random(4f));
        }
        if(rand.chance(0.2)){
            put(t, f, "trailInterval", rand.random(1f, 6f));
            put(t, f, "trailSpread", rand.random(4f));
        }
        if(sub < 2){
            if(rand.chance(0.3)){
                put(t, f, "fragBullets", rand.random(1, 4));
                put(t, f, "fragRandomSpread", rand.random(360f));
                put(t, f, "fragSpread", rand.random(40f));
                put(t, f, "fragAngle", rand.random(40f));
                put(t, f, "fragVelocityMin", rand.random(0.2f, 1f));
                put(t, f, "fragVelocityMax", rand.random(1f, 2f));
                put(t, f, "fragLifeMin", rand.random(0.2f, 1f));
                put(t, f, "fragLifeMax", rand.random(1f, 2f));
                put(t, f, "fragOffsetMin", rand.random(4f));
                put(t, f, "fragOffsetMax", rand.random(4f, 9f));
                put(t, f, "fragOnHit", rand.chance(0.8));
                put(t, f, "fragOnDespawn", rand.chance(0.8));
                put(t, f, "fragOnAbsorb", rand.chance(0.6));
                put(t, f, "delayFrags", rand.chance(0.4));
                f.add(row("bullet", "fragBullet", randomType(t.fragBullet = new BulletType(), rand, sub + 1)));
            }
            if(rand.chance(0.12)){
                put(t, f, "bulletInterval", rand.random(2f, 12f));
                put(t, f, "intervalBullets", rand.random(1, 3));
                put(t, f, "intervalRandomSpread", rand.random(360f));
                put(t, f, "intervalSpread", rand.random(40f));
                put(t, f, "intervalAngle", rand.random(40f));
                put(t, f, "intervalDelay", rand.random(-4f, 9f));
                f.add(row("bullet", "intervalBullet", randomType(t.intervalBullet = new BulletType(), rand, 2)));
            }
            if(rand.chance(0.1)){
                put(t, f, "spawnBulletRandomSpread", rand.random(60f));
                BulletType spawned = new BulletType();
                f.add(row("spawn", "spawnBullets", randomType(spawned, rand, 2)));
                t.spawnBullets.add(spawned);
            }
            if(rand.chance(0.3) && t.lightning > 0){
                f.add(row("bullet", "lightningType", randomType(t.lightningType = new BulletType(), rand, 2)));
            }
        }
        t.init();
        return new Raw("[" + String.join(",", f) + "]");
    }

    static int bulletId;
    /** How many bullets a step of the vectors shows. */
    static int bulletsShown = 6;

    /** Every bullet that flies; past the first few, only how many. */
    static Raw bulletState() throws Exception{
        StringJoiner join = new StringJoiner(",", "[", "]");
        join.add("" + Groups.bullet.size());
        int i = 0;
        for(Bullet b : Groups.bullet){
            if(i++ >= bulletsShown) break;
            join.add(row(b.id - bulletId, b.team.id, b.x, b.y, b.vel.x, b.vel.y, b.rotation(), b.time, b.lifetime, b.damage,
                b.hit, b.absorbed, b.frags, b.collided.size, indexOf(b.stickyTarget), indexOf(b.owner), indexOf(b.shooter)));
        }
        return new Raw(join.toString());
    }

    static Raw spilled(){
        float amount = 0f;
        int puddles = 0, fires = 0;
        for(Tile tile : Vars.world.tiles){
            Puddle p = Puddles.get(tile);
            if(p != null){
                puddles++;
                amount += p.amount;
            }
            if(Fires.get(tile) != null) fires++;
        }
        return new Raw(row(puddles, amount, fires));
    }

    static List<String> furnish(Rand rand, int maxUnits, int maxBuilds){
        UnitType[] types = {UnitTypes.dagger, UnitTypes.flare, UnitTypes.fortress, UnitTypes.crawler};
        Block[] blocks = {Blocks.copperWall, Blocks.copperWallLarge, Blocks.thoriumReactor, Blocks.plastaniumWall, Blocks.conveyor};
        Team[] sides = {Team.sharded, Team.crux, Team.crux, Team.malis};
        List<String> start = new ArrayList<>();
        int count = rand.random(1, maxUnits);
        for(int i = 0; i < count; i++){
            UnitType t = types[rand.random(types.length - 1)];
            Team team = sides[i < 2 ? i : rand.random(3)];
            float x = rand.random(128f), y = rand.random(128f), hitSize = rand.random(5f, 24f);
            float health = rand.chance(0.3) ? rand.random(60f) : rand.random(200f, 2000f), elevation = rand.chance(0.3) ? 1f : 0f;
            LoggedUnit u = addUnit(t, team, x, y, elevation, hitSize, health);
            u.vel.set(rand.range(2f), rand.range(2f));
            u.armor = rand.chance(0.5) ? 0f : rand.random(12f);
            u.shield = rand.chance(0.7) ? 0f : rand.random(50f);
            u.rotation = rand.random(360f);
            u.aimX = rand.random(128f);
            u.aimY = rand.random(128f);
            u.maxHealth = health * rand.random(1f, 2f);
            u.damageMultiplier = rand.chance(0.7) ? 1f : rand.random(0.5f, 2f);
            start.add(row("unit", t.name, team.id, x, y, elevation, hitSize, health, u.vel.x, u.vel.y, u.armor, u.shield, u.rotation,
                u.aimX, u.aimY, u.maxHealth, u.damageMultiplier));
        }
        count = rand.random(maxBuilds);
        for(int i = 0; i < count; i++){
            Block block = blocks[rand.random(blocks.length - 1)];
            Team team = sides[rand.random(3)];
            int x = rand.random(15), y = rand.random(15);
            float health = rand.random(5f, 400f), maxHealth = rand.chance(0.5) ? health : health * 1.5f;
            addBuild(block, team, x, y, health).maxHealth = maxHealth;
            start.add(row("build", block.name, team.id, x, y, health, maxHealth));
        }
        for(int i = rand.random(4); i > 0; i--){
            int x = rand.random(15), y = rand.random(15);
            if(Vars.world.tile(x, y).build != null) continue;
            boolean wall = rand.chance(0.6);
            Vars.world.tiles.set(x, y, new Tile(x, y, wall ? Blocks.stone : Blocks.space, Blocks.air, wall ? Blocks.stoneWall : Blocks.air));
            start.add(row("tile", x, y, wall));
        }
        return start;
    }

    static void buildingTrees(){
        for(Team team : teams){
            var tree = new QuadTree<Building>(Vars.world.getQuadBounds(new Rect()));
            for(LoggedBuild b : placed) if(b.team == team) tree.insert(b);
            team.data().buildingTree = tree;
        }
    }

    /** Each case its own ids and its own lightning, whatever the ones before made. */
    static void freshIds(int c) throws Exception{
        Groups.updatePooling();
        // each pool exists once one was made, so the supplier here is never kept
        Bullet.create();
        Puddle.create();
        Fire.create();
        Pools.get(Bullet.class, Bullet::create).clear();
        Pools.get(Puddle.class, Puddle::create).clear();
        Pools.get(Fire.class, Fire::create).clear();
        Field last = EntityGroup.class.getDeclaredField("lastId");
        last.setAccessible(true);
        last.set(null, bulletId = (c + 1) * 100000);
        Field seeds = Lightning.class.getDeclaredField("lastSeed");
        seeds.setAccessible(true);
        seeds.set(null, 0);
        Mathf.rand.setSeed(c);
    }

    static Object owner(Rand rand){
        int kind = rand.random(5);
        if(kind == 0) return null;
        if(kind == 1 && !placed.isEmpty()) return placed.get(rand.random(placed.size() - 1));
        return units.get(rand.random(units.size() - 1));
    }

    static Bullet shoot(BulletType type, Rand rand, List<String> out) throws Exception{
        Object from = owner(rand);
        Entityc owner = (Entityc)from;
        Team team = teams[rand.random(1)];
        float x = rand.random(128f), y = rand.random(128f), angle = rand.random(-90f, 400f), damage = rand.chance(0.3) ? -1f : rand.random(40f);
        float velocity = rand.random(0.5f, 1.5f), life = rand.random(0.5f, 1.5f);
        float aimX = rand.random(128f), aimY = rand.random(128f);
        int form = rand.random(9);
        if(form == 0 && from == null) form = 1;
        Object target = rand.chance(0.4) && !placed.isEmpty() ? placed.get(rand.random(placed.size() - 1)) : null;
        Mover mover = b -> b.moveRelative(0.25f, 0.5f);
        Bullet made = switch(form){
            case 0 -> type.create((Teamc)from, x, y, angle);
            case 1 -> type.create(owner, team, x, y, angle);
            case 2 -> type.create(owner, team, x, y, angle, velocity);
            case 3 -> type.create(owner, team, x, y, angle, velocity, life);
            case 4 -> type.create(owner, team, x, y, angle, velocity, life, mover);
            case 5 -> type.create(owner, team, x, y, angle, damage, velocity, life, null);
            case 6 -> type.create(owner, team, x, y, angle, damage, velocity, life, null, mover);
            case 7 -> type.create(owner, team, x, y, angle, damage, velocity, life, null, null, aimX, aimY);
            case 8 -> type.create(owner, units.get(0), team, x, y, angle, damage, velocity, life, null, null, aimX, aimY);
            default -> type.create(owner, null, team, x, y, angle, damage, velocity, life, null, mover, aimX, aimY, (Teamc)target);
        };
        out.add(row("shoot", form, indexOf(from), team.id, x, y, angle, damage, velocity, life, aimX, aimY, indexOf(target), made != null));
        return made;
    }

    static String flight() throws Exception{
        Rand rand = new Rand(seed + 5);
        List<String> cases = new ArrayList<>();
        BlockIndexer indexer = Vars.indexer;
        Vars.indexer = new PlainIndexer();
        LAccess[] sensed = {LAccess.rotation, LAccess.health, LAccess.maxHealth, LAccess.x, LAccess.y, LAccess.velocityX, LAccess.velocityY,
            LAccess.dead, LAccess.team, LAccess.range, LAccess.shootX, LAccess.shootY, LAccess.speed, LAccess.size, LAccess.bulletLifetime,
            LAccess.bulletTime, LAccess.color, LAccess.ammo};
        LAccess[] set = {LAccess.health, LAccess.x, LAccess.y, LAccess.velocityX, LAccess.velocityY, LAccess.rotation, LAccess.team,
            LAccess.speed, LAccess.bulletLifetime, LAccess.bulletTime, LAccess.ammo};
        Events.on(BulletCreateEvent.class, e -> log.add(row("created", e.bullet == null ? -1 : e.bullet.team.id)));
        for(int c = 0; c < 130; c++){
            emptyWorld(16, 16);
            if(c % 4 == 1){
                Vars.state.rules.unitDamageMultiplier = 1.3f;
                Vars.state.rules.blockDamageMultiplier = 0.7f;
            }
            List<String> start = furnish(rand, 7, 14);
            Groups.unit.updatePhysics();
            Vars.state.teams.updateTeamStats();
            buildingTrees();
            BulletType type = new BulletType();
            Raw fields = randomType(type, rand, 0);
            Raw multi = new Raw("[]");
            BulletType shot = type;
            if(c % 9 == 5){
                BulletType other = new BulletType();
                Raw otherFields = randomType(other, rand, 1);
                MultiBulletType both = new MultiBulletType(rand.random(1, 2), type, other);
                both.angleOffset = rand.range(50f);
                both.init();
                multi = new Raw(row(both.repeat, both.angleOffset, otherFields));
                shot = both;
            }
            freshIds(c);
            List<String> ops = new ArrayList<>();
            int steps = rand.random(14, 30);
            for(int i = 0; i < steps; i++){
                List<String> did = new ArrayList<>();
                Time.delta = c % 3 == 0 ? rand.random(0.4f, 2.5f) : 1f;
                if(i < 2 || rand.chance(0.12)) shoot(shot, rand, did);
                if(rand.chance(0.06)){
                    int what = rand.random(3), length = rand.random(2, 16);
                    float x = rand.random(128f), y = rand.random(128f), angle = rand.random(360f), amount = rand.random(1f, 20f);
                    Team team = teams[rand.random(1)];
                    switch(what){
                        case 0 -> Lightning.create(team, Pal.power, amount, x, y, angle, length);
                        case 1 -> Lightning.create(type, team, Pal.power, amount, x, y, angle, length);
                        case 2 -> Damage.dynamicExplosion(x, y, 0f, 0f, amount * 400f, 10f, true, false, team);
                        default -> type.createNet(team, x, y, angle, amount, 1.25f, 0.75f);
                    }
                    did.add(row("strike", what, team.id, x, y, angle, amount, length));
                }
                if(rand.chance(0.12) && Groups.bullet.size() > 0){
                    Bullet b = Groups.bullet.index(rand.random(Math.min(Groups.bullet.size(), 10) - 1));
                    int at = -1, n = 0;
                    for(Bullet other : Groups.bullet){ if(other == b) at = n; n++; }
                    int what = rand.random(9);
                    float value = rand.random(1f, 30f);
                    switch(what){
                        case 0 -> b.absorb();
                        case 1 -> b.remove();
                        case 2 -> b.keepAlive = true;
                        case 3 -> b.turn(value / 40f, -value / 60f);
                        case 4 -> b.rotation(value * 9f);
                        case 5 -> b.setProp(LAccess.team, (Object)Team.crux);
                        default -> {
                            what = 6;
                            int which = rand.random(set.length - 1);
                            did.add(row("set", which, at, (float)(int)value));
                            b.setProp(set[which], (double)(int)value);
                        }
                    }
                    StringJoiner sense = new StringJoiner(",", "[", "]");
                    for(LAccess l : sensed) sense.add("\"" + Long.toHexString(Double.doubleToRawLongBits(b.sense(l))) + "\"");
                    if(what != 6) did.add(row("do", what, at, value));
                    did.add(row("sense", new Raw(sense.toString())));
                }
                for(LoggedUnit u : units){
                    u.set(u.x + u.vel.x * Time.delta, u.y + u.vel.y * Time.delta);
                    u.rotation += 2f;
                }
                // Groups.update(), without what the units and puddles do by themselves
                Groups.updatePooling();
                Groups.bullet.updatePhysics();
                Groups.unit.updatePhysics();
                Vars.state.teams.updateTeamStats();
                Groups.bullet.update();
                Groups.bullet.collide();
                Time.update();
                ops.add(row(Time.delta, new Raw("[" + String.join(",", did) + "]"), takeLog(), bulletState(), unitsAndBuilds(), spilled(), (int)(Mathf.rand.seed0 ^ Mathf.rand.seed1)));
            }
            cases.add("{\"start\":[" + String.join(",", start) + "],\"type\":" + fields.text + ",\"multi\":" + multi.text + ",\"ops\":[\n" + String.join(",\n", ops) + "]}");
        }
        Vars.indexer = indexer;
        Groups.clear();
        return rows(cases);
    }

    /** Damage's lines: what a laser reaches, and what it hits on the way. */
    static String lines() throws Exception{
        Rand rand = new Rand(seed + 6);
        bulletsShown = 4;
        List<String> cases = new ArrayList<>();
        BlockIndexer indexer = Vars.indexer;
        Vars.indexer = new PlainIndexer();
        for(int c = 0; c < 80; c++){
            emptyWorld(16, 16);
            List<String> start = furnish(rand, 9, 24);
            Groups.unit.updatePhysics();
            Vars.state.teams.updateTeamStats();
            buildingTrees();
            BulletType type = new BulletType();
            Raw fields = randomType(type, rand, 1);
            type.laserAbsorb = c % 4 != 3;
            freshIds(c + 1000);
            List<String> ops = new ArrayList<>();
            for(int i = 0; i < 12; i++){
                List<String> did = new ArrayList<>();
                Bullet b = shoot(type, rand, did);
                float x = rand.random(128f), y = rand.random(128f), angle = rand.random(360f), length = rand.random(4f, 150f);
                boolean large = rand.chance(0.5), laser = rand.chance(0.6);
                int cap = rand.chance(0.4) ? -1 : rand.random(1, 5), kind = rand.random(9);
                float result = 0f;
                if(b != null){
                    if(kind < 6){
                        b.set(x, y);
                        b.rotation(angle);
                    }
                    switch(kind){
                        case 0 -> result = Damage.findLaserLength(b, length);
                        case 1 -> result = Damage.findLength(b, length, laser, cap);
                        case 2 -> result = Damage.findPierceLength(b, cap, length);
                        case 3 -> result = Damage.findPierceLength(b, cap, laser, length);
                        case 4 -> result = Damage.collideLaser(b, length, large, laser, -1);
                        case 5 -> result = Damage.collideLaser(b, length, large, laser, cap);
                        case 6 -> Damage.collideLine(b, b.team, x, y, angle, length);
                        case 7 -> {
                            if(large) Damage.collideLine(b, b.team, x, y, angle, length, large);
                            else Damage.collideLine(b, b.team, x, y, angle, length, true, laser);
                        }
                        case 8 -> Damage.collideLine(b, b.team, x, y, angle, length, large, laser, cap);
                        default -> Damage.collidePoint(b, b.team, Fx.none, x, y);
                    }
                }
                Groups.updatePooling();
                Time.update();
                ops.add(row(kind, x, y, angle, length, large, laser, cap, result, b == null ? 0f : b.fdata, new Raw("[" + String.join(",", did) + "]"), takeLog(), bulletState(), unitsAndBuilds(), spilled(), (int)(Mathf.rand.seed0 ^ Mathf.rand.seed1)));
            }
            cases.add("{\"start\":[" + String.join(",", start) + "],\"type\":" + fields.text + ",\"laserAbsorb\":" + (type.laserAbsorb ? 1 : 0) + ",\"ops\":[\n" + String.join(",\n", ops) + "]}");
        }
        bulletsShown = 6;
        Vars.indexer = indexer;
        Groups.clear();
        return rows(cases);
    }

    /** An effect that says where it was asked for. */
    static class LoggedEffect extends Effect{
        final String name;

        LoggedEffect(String name){
            super(1f, e -> {});
            this.name = name;
        }

        @Override
        public void create(float x, float y, float rotation, arc.graphics.Color color, Object data){
            log.add(row("effect", name, x, y, rotation, color.rgba8888(), indexOf(data)));
            if(data instanceof Vec2 v) log.add(row("to", v.x, v.y));
            if(data instanceof Float f) log.add(row("to", f));
        }
    }

    /** A mass driver that says when a bolt arrives. */
    static MassDriver.MassDriverBuild driver(float x, float y, boolean dead){
        MassDriver block = (MassDriver)Blocks.massDriver;
        MassDriver.MassDriverBuild build = block.new MassDriverBuild(){
            @Override
            public void handlePayload(Bullet bullet, MassDriver.DriverBulletData data){
                log.add(row("payload", bullet.id - bulletId, bullet.x, bullet.y));
                bullet.remove();
            }
        };
        build.block = block;
        build.x = x;
        build.y = y;
        build.dead = dead;
        return build;
    }

    static final Class<?>[] kinds = {ArtilleryBulletType.class, ContinuousBulletType.class, ContinuousFlameBulletType.class,
        ContinuousLaserBulletType.class, EmpBulletType.class, FireBulletType.class, FlakBulletType.class, InterceptorBulletType.class,
        LaserBulletType.class, LightningBulletType.class, LiquidBulletType.class, MassDriverBolt.class, PointBulletType.class,
        PointLaserBulletType.class, RailBulletType.class, SapBulletType.class, ShrapnelBulletType.class};

    /** The fields a kind of bullet adds, and the ones of BulletType it leans on. */
    static void special(BulletType t, Rand rand, List<String> f) throws Exception{
        String[] floats = switch(t.getClass().getSimpleName()){
            case "ArtilleryBulletType" -> new String[]{"trailMult", "trailSize"};
            case "ContinuousBulletType", "ContinuousFlameBulletType" -> new String[]{"length", "damageInterval"};
            case "ContinuousLaserBulletType" -> new String[]{"length", "damageInterval", "fadeTime"};
            case "EmpBulletType" -> new String[]{"radius", "timeIncrease", "timeDuration", "powerDamageScl", "powerSclDecrease", "unitDamageScl"};
            case "FireBulletType" -> new String[]{"velMin", "velMax"};
            case "FlakBulletType" -> new String[]{"explodeRange", "explodeDelay", "flakDelay", "flakInterval"};
            case "LaserBulletType" -> new String[]{"length", "lightningSpacing", "lightningDelay", "lightningAngleRand"};
            case "LiquidBulletType" -> new String[]{"puddleSize", "boilTime"};
            case "PointBulletType" -> new String[]{"trailSpacing"};
            case "PointLaserBulletType" -> new String[]{"beamEffectInterval", "beamEffectSize", "damageInterval"};
            case "RailBulletType" -> new String[]{"length", "pointEffectSpace", "pierceDamageFactor"};
            case "SapBulletType" -> new String[]{"length", "lengthRand", "sapStrength"};
            case "ShrapnelBulletType" -> new String[]{"length"};
            default -> new String[0];
        };
        for(String name : floats){
            // around its own value, or a plain number where that is no number to go by
            float base = t.getClass().getField(name).getFloat(t);
            if(name.equals("length")) put(t, f, name, rand.random(20f, 140f));
            else if(name.equals("radius") || name.equals("explodeRange")) put(t, f, name, rand.random(20f, 90f));
            else if(name.equals("lightningSpacing")){ if(rand.chance(0.6)) put(t, f, name, rand.random(14f, 50f)); }
            else if(name.equals("pierceDamageFactor")) put(t, f, name, rand.random(0.1f));
            else if(base <= 0f) put(t, f, name, rand.random(12f));
            else if(rand.chance(0.6)) put(t, f, name, base * rand.random(0.4f, 1.5f));
        }
        switch(t.getClass().getSimpleName()){
            case "ContinuousBulletType", "ContinuousFlameBulletType", "ContinuousLaserBulletType" -> {
                put(t, f, "continuous", rand.chance(0.75));
                put(t, f, "timescaleDamage", rand.chance(0.6));
                put(t, f, "largeHit", rand.chance(0.5));
            }
            case "EmpBulletType" -> {
                put(t, f, "hitUnits", rand.chance(0.8));
                put(t, f, "healPercent", rand.random(20f));
                put(t, f, "healAmount", rand.random(9f));
                put(t, f, "speed", rand.random(1f, 5f));
                put(t, f, "lifetime", rand.random(4f, 20f));
            }
            case "FireBulletType" -> {
                put(t, f, "fireTrailChance", rand.random(0.4f));
                put(t, f, "fireEffectChance", rand.random(0.6f));
                put(t, f, "fireEffectChance2", rand.random(0.6f));
                put(t, f, "lifetime", rand.random(10f, 30f));
            }
            case "LaserBulletType" -> {
                put(t, f, "largeHit", rand.chance(0.5));
                put(t, f, "lightningLength", rand.random(2, 7));
                put(t, f, "lightningLengthRand", rand.random(3));
                put(t, f, "lightningDamage", rand.chance(0.5) ? -1f : rand.random(20f));
            }
            case "ShrapnelBulletType" -> put(t, f, "hitLarge", rand.chance(0.5));
            case "LightningBulletType" -> {
                put(t, f, "lightningLength", rand.random(4, 25));
                put(t, f, "lightningLengthRand", rand.random(5));
            }
            case "MassDriverBolt", "InterceptorBulletType", "FlakBulletType", "ArtilleryBulletType" -> {
                put(t, f, "speed", rand.random(1f, 6f));
                put(t, f, "lifetime", rand.random(20f, 40f));
                if(rand.chance(0.4)) put(t, f, "collidesGround", true);
            }
            case "PointBulletType" -> {
                put(t, f, "speed", rand.random(0.3f, 2f));
                if(rand.chance(0.3)) put(t, f, "collidesGround", false);
            }
            default -> {}
        }
        if(rand.chance(0.4)) put(t, f, "damage", rand.random(1f, 60f));
        if(rand.chance(0.3)) put(t, f, "knockback", rand.range(4f));
        if(rand.chance(0.3)) put(t, f, "pierceCap", rand.random(1, 5));
        if(rand.chance(0.3)) put(t, f, "laserAbsorb", rand.chance(0.5));
        if(rand.chance(0.3)) put(t, f, "collidesAir", rand.chance(0.7));
        if(rand.chance(0.2)) put(t, f, "buildingDamageMultiplier", rand.random(2f));
        if(rand.chance(0.3)){
            put(t, f, "status", rand.chance(0.5) ? StatusEffects.burning : StatusEffects.wet);
            put(t, f, "statusDuration", rand.random(5f, 300f));
            put(t, f, "statusChance", rand.random(0.3f, 1f));
        }
        if(rand.chance(0.25)) put(t, f, "trailRotation", true);
        if(rand.chance(0.3)) put(t, f, "trailInterval", rand.random(1f, 5f));
        if(rand.chance(0.3)) put(t, f, "trailChance", rand.random(1f));
        if(rand.chance(0.25)) put(t, f, "splashDamageRadius", rand.random(4f, 40f));
        if(rand.chance(0.3)){
            put(t, f, "bulletInterval", rand.random(2f, 7f));
            put(t, f, "intervalBullets", rand.random(1, 3));
            put(t, f, "intervalRandomSpread", rand.random(360f));
            put(t, f, "intervalSpread", rand.random(40f));
            put(t, f, "intervalAngle", rand.random(40f));
            put(t, f, "intervalDelay", rand.random(-4f, 9f));
            f.add(row("bullet", "intervalBullet", randomType(t.intervalBullet = new BulletType(), rand, 2)));
        }
        if(rand.chance(0.25)){
            put(t, f, "fragBullets", rand.random(1, 3));
            f.add(row("bullet", "fragBullet", randomType(t.fragBullet = new BulletType(), rand, 2)));
        }
        // upstream's bolt hits when it despawns and despawns when it hits, so one with despawnHit never ends
        if(t instanceof MassDriverBolt) put(t, f, "setDefaults", false);
        for(Field field : t.getClass().getFields()){
            if(field.getType() != Effect.class || rand.chance(0.15)) continue;
            field.set(t, new LoggedEffect(field.getName()));
            f.add(row("effect", field.getName(), field.getName()));
        }
    }

    /** What each kind's constructor sets: its numbers, booleans, strings, effects and colors. */
    static Raw constructed() throws Exception{
        Class<?>[] more = {BulletType.class, BasicBulletType.class, BombBulletType.class, EmptyBulletType.class, ExplosionBulletType.class,
            LaserBoltBulletType.class, MissileBulletType.class, MultiBulletType.class, SpaceLiquidBulletType.class};
        List<Class<?>> all = new ArrayList<>(Arrays.asList(kinds));
        all.addAll(Arrays.asList(more));
        List<String> out = new ArrayList<>();
        for(Class<?> type : all){
            Object made = type.getConstructor().newInstance();
            List<String> values = new ArrayList<>();
            // a field that hides its parent's comes first
            Set<String> seen = new HashSet<>();
            for(Field field : type.getFields()){
                if(!seen.add(field.getName()) || Modifier.isStatic(field.getModifiers()) || field.getName().equals("id")) continue;
                Object value = field.get(made);
                String name = field.getName();
                if(value instanceof Float x) values.add(row("f", name, x));
                else if(value instanceof Integer x) values.add(row("i", name, x));
                else if(value instanceof Boolean x) values.add(row("b", name, x));
                else if(value instanceof String x) values.add(row("s", name, x));
                else if(value instanceof Effect x) values.add(row("e", name, x.id));
                else if(value instanceof StatusEffect x) values.add(row("status", name, x.name));
                else if(value instanceof arc.graphics.Color x) values.add(row("c", name, x.rgba8888()));
                else if(value instanceof Liquid x) values.add(row("liquid", name, x.name));
                else if(value instanceof Interp x) values.add(row("interp", name, new Raw(row(x.apply(0.15f), x.apply(0.4f), x.apply(0.85f)))));
                else if(value instanceof arc.graphics.Color[] x){
                    List<Object> colors = new ArrayList<>();
                    for(arc.graphics.Color color : x) colors.add(color.rgba8888());
                    values.add(row("colors", name, new Raw(row(colors.toArray()))));
                }
                else if(value == null) values.add(row("null", name, 0));
            }
            out.add(row(type.getSimpleName(), new Raw("[" + String.join(",", values) + "]")));
        }
        return new Raw("[" + String.join(",\n", out) + "]");
    }

    /** What each kind says of itself once random numbers are in its own fields and init has run. */
    static Raw says() throws Exception{
        Rand rand = new Rand(seed + 13);
        List<String> out = new ArrayList<>();
        for(Class<?> kind : kinds){
            for(int i = 0; i < 6; i++){
                BulletType type = (BulletType)kind.getConstructor().newInstance();
                List<String> f = new ArrayList<>();
                put(type, f, "damage", rand.random(1f, 60f));
                if(rand.chance(0.6)) put(type, f, "speed", rand.random(8f));
                if(rand.chance(0.6)) put(type, f, "lifetime", rand.random(5f, 120f));
                if(rand.chance(0.3)) put(type, f, "maxRange", rand.random(300f));
                if(rand.chance(0.3)) put(type, f, "splashDamage", rand.random(60f));
                if(rand.chance(0.3)) put(type, f, "splashDamageRadius", rand.random(60f));
                if(rand.chance(0.3)) put(type, f, "pierce", rand.chance(0.5));
                if(rand.chance(0.3)) put(type, f, "hitSize", rand.random(12f));
                if(rand.chance(0.3)) put(type, f, "trailLength", rand.random(1, 30));
                if(rand.chance(0.4)) put(type, f, "lightningLength", rand.random(1, 40));
                for(Field field : kind.getDeclaredFields()){
                    // the fields that are the kind's own
                    if(Modifier.isStatic(field.getModifiers()) || !Modifier.isPublic(field.getModifiers()) || rand.chance(0.4)) continue;
                    if(field.getType() == float.class) put(type, f, field.getName(), rand.random(0.5f, 90f));
                    else if(field.getType() == boolean.class) put(type, f, field.getName(), rand.chance(0.5));
                }
                type.init();
                out.add(row(kind.getSimpleName(), new Raw("[" + String.join(",", f) + "]"), type.estimateDPS(), type.continuousDamage(),
                    type.range, type.drawSize, type.lightRadius, type.pierce, type.despawnHit));
            }
        }
        return new Raw("[" + String.join(",\n", out) + "]");
    }

    /** Each kind of bullet, shot at random worlds, with what it carries and what it is aimed at. */
    static String kinds() throws Exception{
        Rand rand = new Rand(seed + 7);
        List<String> cases = new ArrayList<>();
        BlockIndexer indexer = Vars.indexer;
        Vars.indexer = new PlainIndexer();
        Liquid[] liquids = {Liquids.water, Liquids.oil, Liquids.slag, Liquids.cryofluid, Liquids.hydrogen, Liquids.arkycite};
        cases.add("{\"constructed\":" + constructed().text + ",\"says\":" + says().text + "}");
        for(int c = 0; c < kinds.length * 7; c++){
            emptyWorld(16, 16);
            Class<?> kind = kinds[c % kinds.length];
            List<String> start = furnish(rand, 7, kind == PointBulletType.class ? 60 : 16);
            // a point or a flak shell seldom finds a small unit
            float big = kind == PointBulletType.class || kind == FlakBulletType.class ? 2.5f : 1f;
            for(LoggedUnit u : units) u.hitSize *= big;
            float heat = rand.chance(0.3) ? rand.random(1f) : 0f;
            Vars.state.envAttrs.set(Attribute.heat, heat);
            List<String> powered = new ArrayList<>();
            for(LoggedBuild b : placed){
                b.scale(rand.chance(0.5) ? 1f : rand.random(0.3f, 3f));
                int produced = rand.random(-1, 2);
                if(kind == EmpBulletType.class && produced >= 0){
                    b.block = produced == 1 ? Blocks.battery : Blocks.laserDrill;
                    b.power = new mindustry.world.modules.PowerModule();
                    b.power.graph = new mindustry.world.blocks.power.PowerGraph(){
                        @Override
                        public float getLastPowerProduced(){
                            return produced;
                        }
                    };
                    if(rand.chance(0.5)) b.health = b.maxHealth * 0.5f;
                }
                powered.add(row(produced, b.timeScale(), b.health));
            }
            Groups.unit.updatePhysics();
            Vars.state.teams.updateTeamStats();
            buildingTrees();
            Liquid liquid = liquids[rand.random(liquids.length - 1)];
            BulletType type = kind == LiquidBulletType.class ? new LiquidBulletType(liquid) : (BulletType)kind.getConstructor().newInstance();
            List<String> fields = new ArrayList<>();
            special(type, rand, fields);
            type.init();
            BulletType plain = new BulletType(2f, 9f);
            plain.lifetime = 60f;
            plain.init();
            freshIds(c + 2000);
            List<String> ops = new ArrayList<>();
            int steps = rand.random(12, 20);
            for(int i = 0; i < steps; i++){
                List<String> did = new ArrayList<>();
                Time.delta = c % 3 == 0 ? rand.random(0.4f, 2.5f) : 1f;
                if(rand.chance(0.3)){
                    int x = rand.random(15), y = rand.random(15);
                    Fires.create(Vars.world.tile(x, y));
                    did.add(row("fire", x, y));
                }
                if(i < 3 || rand.chance(0.2)){
                    Bullet b = shoot(type, rand, did);
                    if(b != null && b.isAdded()){
                        float x = rand.random(128f), y = rand.random(128f);
                        if(kind == PointLaserBulletType.class){
                            if(rand.chance(0.6) && !placed.isEmpty()){
                                LoggedBuild at = placed.get(rand.random(placed.size() - 1));
                                x = at.x;
                                y = at.y;
                            }
                            b.aimX = x;
                            b.aimY = y;
                            did.add(row("aim", x, y));
                        }else if(kind == InterceptorBulletType.class && rand.chance(0.8)){
                            // one that comes at it, or one that is gone
                            float ahead = rand.random(5f, 40f), damage = rand.random(1f, 30f);
                            Bullet other = plain.create(null, Team.malis, b.x + Angles.trnsx(b.rotation(), ahead), b.y + Angles.trnsy(b.rotation(), ahead), b.rotation() + 180f);
                            other.damage = damage;
                            boolean gone = rand.chance(0.15);
                            if(gone) other.remove();
                            b.data = other;
                            did.add(row("intercept", ahead, damage, gone));
                        }else if(kind == MassDriverBolt.class && rand.chance(0.85)){
                            MassDriver.DriverBulletData data = new MassDriver.DriverBulletData();
                            float ahead = rand.random(20f, 90f), aside = rand.range(6f);
                            boolean dead = rand.chance(0.2);
                            data.from = driver(b.x, b.y, false);
                            data.to = driver(b.x + Angles.trnsx(b.rotation() + aside, ahead), b.y + Angles.trnsy(b.rotation() + aside, ahead), dead);
                            List<String> items = new ArrayList<>();
                            for(int n = 0; n < 3; n++){
                                int item = rand.random(data.items.length - 1), amount = rand.random(40);
                                data.items[item] = amount;
                                items.add(row(item, amount));
                            }
                            b.data = data;
                            did.add(row("carry", ahead, aside, dead, new Raw("[" + String.join(",", items) + "]")));
                        }
                    }
                }
                for(LoggedUnit u : units){
                    u.set(u.x + u.vel.x * Time.delta, u.y + u.vel.y * Time.delta);
                    u.rotation += 2f;
                }
                Groups.updatePooling();
                Groups.bullet.updatePhysics();
                Groups.unit.updatePhysics();
                Vars.state.teams.updateTeamStats();
                Groups.bullet.update();
                Groups.bullet.collide();
                Time.update();
                float sum = 0f;
                for(Bullet b : Groups.bullet) sum += b.fdata;
                ops.add(row(Time.delta, new Raw("[" + String.join(",", did) + "]"), takeLog(), bulletState(), unitsAndBuilds(), spilled(), (int)(Mathf.rand.seed0 ^ Mathf.rand.seed1), sum));
            }
            cases.add("{\"kind\":\"" + kind.getSimpleName() + "\",\"heat\":" + Float.floatToRawIntBits(heat) + ",\"big\":" + Float.floatToRawIntBits(big) + ",\"liquid\":\"" + liquid.name + "\",\"start\":[" + String.join(",", start)
                + "],\"power\":[" + String.join(",", powered) + "],\"type\":[" + String.join(",", fields) + "],\"range\":" + row(type.range, type.drawSize) + ",\"ops\":[\n" + String.join(",\n", ops) + "]}");
        }
        Vars.indexer = indexer;
        Vars.state.envAttrs.clear();
        Groups.clear();
        return rows(cases);
    }

    /** What one bullet does to one unit with a shield and armor, and what a type says it does. */
    static String strikes() throws Exception{
        Rand rand = new Rand(seed + 12);
        List<String> cases = new ArrayList<>();
        for(int c = 0; c < 200; c++){
            emptyWorld(16, 16);
            float max = rand.random(20f, 300f);
            LoggedUnit unit = addUnit(UnitTypes.dagger, Team.crux, 64f, 64f, 0f, 8f, max);
            LoggedUnit owner = addUnit(UnitTypes.dagger, Team.sharded, 20f, 20f, 0f, 8f, 1000f);
            unit.health = rand.random(1f, max);
            unit.shield = rand.chance(0.3) ? 0f : rand.random(60f);
            unit.armor = rand.chance(0.5) ? 0f : rand.random(12f);
            owner.health = 100f;
            BulletType type = new BulletType();
            List<String> f = new ArrayList<>();
            put(type, f, "speed", rand.random(0.5f, 9f));
            put(type, f, "lifetime", rand.random(8f, 90f));
            put(type, f, "drag", rand.chance(0.5) ? 0f : rand.random(0.1f));
            put(type, f, "damage", rand.random(1f, 90f));
            put(type, f, "splashDamage", rand.chance(0.5) ? 0f : rand.random(50f));
            put(type, f, "rangeOverride", rand.chance(0.7) ? 0f : rand.random(200f));
            put(type, f, "maxRange", rand.chance(0.7) ? -1f : rand.random(200f));
            put(type, f, "pierce", rand.chance(0.6));
            put(type, f, "pierceCap", rand.chance(0.4) ? -1 : rand.random(1, 4));
            put(type, f, "pierceDamageFactor", rand.chance(0.3) ? 0f : rand.random(1f));
            put(type, f, "maxDamageFraction", rand.chance(0.5) ? -1f : rand.random(0.6f));
            put(type, f, "lifesteal", rand.chance(0.5) ? 0f : rand.random(1f));
            put(type, f, "pierceArmor", rand.chance(0.3));
            put(type, f, "armorMultiplier", rand.chance(0.4) ? 1f : rand.random(3f));
            put(type, f, "knockback", rand.range(4f));
            put(type, f, "impact", rand.chance(0.5));
            boolean frags = rand.chance(0.4), others = rand.chance(0.4);
            if(frags){
                put(type, f, "fragBullets", rand.random(1, 7));
                type.fragBullet = new BulletType(2f, 7.3f);
            }
            if(others) type.spawnBullets.add(new BulletType(2f, 5.1f), new BulletType(2f, 3.7f));
            type.init();
            float estimate = type.estimateDPS();
            Bullet b = Bullet.create();
            b.type = type;
            b.team = Team.sharded;
            b.owner = owner;
            b.damage = rand.random(1f, 120f);
            b.set(60f + rand.random(3f), 60f + rand.random(3f));
            b.initVel(rand.random(360f), 2f);
            float given = b.damage, angle = b.rotation(), x = b.x, y = b.y, health = unit.health, shield = unit.shield;
            Mathf.rand.setSeed(c);
            log.clear();
            type.hitEntity(b, unit, unit.health);
            cases.add("{\"type\":[" + String.join(",", f) + "],\"with\":" + row(frags, others, max, health, shield, unit.armor, given, angle, x, y)
                + ",\"says\":" + row(estimate, type.estimateDPS(), type.range) + ",\"does\":"
                + row(b.damage, b.isAdded(), b.hit, unit.health, unit.shield, unit.vel.x, unit.vel.y, unit.dead, owner.health, takeLog()) + "}");
        }
        return rows(cases);
    }

    /** A point bullet among units that overlap, a rail through a row of them, and liquids that land by fires. */
    static String aimed() throws Exception{
        Rand rand = new Rand(seed + 14);
        List<String> cases = new ArrayList<>();
        Liquid[] liquids = {Liquids.water, Liquids.cryofluid, Liquids.oil, Liquids.slag, Liquids.hydrogen, Liquids.arkycite};
        for(int c = 0; c < 240; c++){
            emptyWorld(16, 16);
            List<String> start = new ArrayList<>(), f = new ArrayList<>();
            BulletType type = c % 3 == 0 ? new PointBulletType() : c % 3 == 1 ? new RailBulletType() : new LiquidBulletType(liquids[c / 3 % liquids.length]);
            int count = c % 3 == 2 ? 0 : rand.random(2, 7);
            for(int i = 0; i < count; i++){
                float x = c % 3 == 0 ? 64f + rand.range(7f) : 20f + i * 14f, y = c % 3 == 0 ? 64f + rand.range(7f) : 64f + rand.range(3f);
                boolean flies = rand.chance(0.3), dead = rand.chance(0.15);
                float size = rand.random(4f, 24f), health = rand.random(10f, 90f);
                Team team = rand.chance(0.2) ? Team.sharded : Team.crux;
                LoggedUnit u = addUnit(flies ? UnitTypes.flare : UnitTypes.dagger, team, x, y, flies ? 1f : 0f, size, health);
                u.dead = dead;
                start.add(row("unit", flies, team.id, x, y, size, health, dead));
            }
            if(c % 3 == 0 && rand.chance(0.5)){
                Team team = rand.chance(0.3) ? Team.sharded : Team.crux;
                addBuild(Blocks.copperWall, team, 8, 8, 200f);
                start.add(row("build", team.id));
            }
            if(c % 3 == 1 && rand.chance(0.6)){
                // walls in the rail's way and beside it, in pairs
                int ty = 0;
                for(int i = 0; i < 6; i++){
                    int tx = 3 + i / 2 * 4;
                    ty = i % 2 == 0 ? rand.random(6, 9) : ty + 1;
                    addBuild(Blocks.copperWall, Team.crux, tx, ty, 60f);
                    start.add(row("wall", tx, ty));
                }
            }
            put(type, f, "damage", rand.random(5f, 80f));
            if(rand.chance(0.3)) put(type, f, "collidesAir", false);
            if(rand.chance(0.3)) put(type, f, "collidesGround", false);
            if(c % 3 == 1){
                put(type, f, "length", rand.random(40f, 110f));
                put(type, f, "pierceDamageFactor", rand.random(1f));
                put(type, f, "pointEffectSpace", rand.random(8f, 30f));
                if(rand.chance(0.3)) put(type, f, "pierceCap", rand.random(1, 3));
            }
            if(c % 3 == 2) put(type, f, "puddleSize", rand.random(2f, 14f));
            for(String name : new String[]{"hitEffect", "despawnEffect", "trailEffect", "pointEffect", "pierceEffect"}){
                Field field;
                try{ field = type.getClass().getField(name); }catch(NoSuchFieldException e){ continue; }
                field.set(type, new LoggedEffect(name));
                f.add(row("effect", name, name));
            }
            Groups.unit.updatePhysics();
            Vars.state.teams.updateTeamStats();
            buildingTrees();
            freshIds(c);
            float x = c % 3 == 0 ? rand.random(10f, 40f) : c % 3 == 1 ? 10f : rand.random(50f, 70f), y = 64f + rand.range(6f);
            float aimX = 64f + rand.range(3f), aimY = 64f + rand.range(3f);
            // a point flies its speed times its life, so one speed lands it there
            if(c % 3 == 0) put(type, f, "speed", Mathf.dst(x, y, aimX, aimY) / type.lifetime);
            type.init();
            float angle = c % 3 == 0 ? Angles.angle(x, y, aimX, aimY) : rand.range(5f);
            List<Fire> fires = new ArrayList<>();
            if(c % 3 == 2){
                Tile on = Vars.world.tileWorld(x, y);
                for(Point2 near : new Point2[]{new Point2(0, 0), new Point2(1, 0), new Point2(0, 1), new Point2(-1, 0), new Point2(0, -1), new Point2(1, 1)}){
                    Tile tile = Vars.world.tile(on.x + near.x, on.y + near.y);
                    if(rand.chance(0.2)) continue;
                    Fires.create(tile);
                    fires.add(Fires.get(tile));
                    start.add(row("fire", tile.x, tile.y));
                }
            }
            log.clear();
            Bullet b = type.create(null, Team.sharded, x, y, angle, type.damage, 1f, 1f, null, null, aimX, aimY);
            float far = b.fdata;
            if(c % 3 == 2) type.hit(b, b.x, b.y);
            Raw did = takeLog();
            StringJoiner burned = new StringJoiner(",", "[", "]");
            for(Fire fire : fires) burned.add(row(fire.time, fire.lifetime));
            cases.add("{\"kind\":" + (c % 3) + ",\"liquid\":\"" + liquids[c / 3 % liquids.length].name + "\",\"start\":[" + String.join(",", start)
                + "],\"type\":[" + String.join(",", f) + "],\"shot\":" + row(x, y, angle, aimX, aimY) + ",\"does\":"
                + row(b.x, b.y, b.vel.x, b.vel.y, Groups.bullet.size(), b.isAdded(), b.hit, b.damage, far, unitsAndBuilds(), new Raw(burned.toString()), did,
                    (int)(Mathf.rand.seed0 ^ Mathf.rand.seed1)) + "}");
        }
        return rows(cases);
    }

    /** A mass driver's bolt around the edge of arriving, then one that bursts among units with what it carries. */
    static String bolts() throws Exception{
        Rand rand = new Rand(seed + 15);
        List<String> cases = new ArrayList<>();
        BulletType type = Blocks.massDriver instanceof MassDriver m ? m.bullet : null;
        for(int c = 0; c < 240; c++){
            emptyWorld(16, 16);
            Vars.state.rules.damageExplosions = rand.chance(0.85);
            boolean damages = Vars.state.rules.damageExplosions;
            List<String> start = new ArrayList<>(), items = new ArrayList<>();
            for(int i = 0; i < 4; i++){
                float x = 64f + rand.range(30f), y = 64f + rand.range(30f);
                addUnit(UnitTypes.dagger, Team.crux, x, y, 0f, 8f, 500f);
                start.add(row(x, y));
            }
            Groups.unit.updatePhysics();
            Vars.state.teams.updateTeamStats();
            buildingTrees();
            Time.delta = rand.random(0.5f, 2f);
            float delta = Time.delta;
            freshIds(c);
            float base = rand.random(10f, 60f), angle = rand.random(360f);
            float along = base + rand.range(14f), aside = rand.chance(0.5) ? rand.range(0.6f) : rand.range(7f);
            boolean dead = rand.chance(0.1);
            Bullet b = type.create(null, Team.sharded, 64f, 64f, angle);
            MassDriver.DriverBulletData data = new MassDriver.DriverBulletData();
            float fromX = 64f - Angles.trnsx(angle, along, aside), fromY = 64f - Angles.trnsy(angle, along, aside);
            float toX = fromX + Angles.trnsx(angle, base), toY = fromY + Angles.trnsy(angle, base);
            data.from = driver(fromX, fromY, false);
            data.to = driver(toX, toY, dead);
            // few kinds and many of each: what burns, what blasts, what carries a charge; the first and the last too
            for(int n = 0; n < 4; n++){
                int item = rand.chance(0.25) ? Items.blastCompound.id : rand.chance(0.2) ? Items.pyratite.id : rand.chance(0.15) ? 0 : rand.chance(0.15) ? data.items.length - 1 : rand.random(data.items.length - 1), amount = rand.random(1, 120);
                data.items[item] = amount;
                items.add(row(item, amount));
            }
            b.data = data;
            log.clear();
            type.update(b);
            Raw first = takeLog();
            float x = b.x, y = b.y;
            type.hit(b, b.x, b.y, true);
            List<String> after = new ArrayList<>();
            after.add(row((int)(Mathf.rand.seed0 ^ Mathf.rand.seed1), unitsAndBuilds(), Groups.bullet.size()));
            for(int t = 0; t < 16; t++){
                Time.update();
                after.add(row((int)(Mathf.rand.seed0 ^ Mathf.rand.seed1), unitsAndBuilds(), Groups.bullet.size()));
            }
            log.clear();
            Time.clear();
            Time.delta = 1f;
            cases.add("{\"units\":[" + String.join(",", start) + "],\"delta\":" + Float.floatToRawIntBits(delta) + ",\"rules\":" + row(damages) + ",\"drivers\":" + row(angle, fromX, fromY, toX, toY, dead)
                + ",\"items\":[" + String.join(",", items) + "],\"does\":" + row(x, y, first) + ",\"after\":[" + String.join(",", after) + "]}");
        }
        Vars.state.rules.damageExplosions = true;
        return rows(cases);
    }

    /** A controller that leaves its unit alone. */
    static class Still implements UnitController{
        Unit unit;
        @Override public void unit(Unit u){ unit = u; }
        @Override public Unit unit(){ return unit; }
    }

    static Raw unitNow(Unit u, @Nullable Unit first, @Nullable Unit block){
        int shooter = -2;
        if(u.controller() instanceof mindustry.ai.types.MissileAI ai){
            shooter = ai.shooter == null ? -1 : ai.shooter == first ? 0 : ai.shooter == block ? 1 : 2;
        }
        return new Raw(row(u.id - bulletId, u.type.id, u.team.id, u.x, u.y, u.rotation, u.vel.x, u.vel.y, u.health, u.elevation, u.dead, u.isAdded(), shooter));
    }

    /** Bullets that are units, from the shot to the end of their flight, and bullets that leave units behind. */
    static String spawns() throws Exception{
        Rand rand = new Rand(seed + 16);
        List<String> cases = new ArrayList<>();
        BlockIndexer indexer = Vars.indexer;
        Vars.indexer = new PlainIndexer();
        Seq<UnitType> missiles = Vars.content.units().select(u -> u instanceof mindustry.type.unit.MissileUnitType);
        UnitType[] others = {UnitTypes.flare, UnitTypes.dagger, UnitTypes.crawler, UnitTypes.horizon};
        for(int c = 0; c < 180; c++){
            emptyWorld(32, 32);
            List<String> f = new ArrayList<>(), ops = new ArrayList<>();
            boolean leaves = c % 3 == 2;
            BulletType type = new BulletType();
            UnitType spawn = rand.chance(leaves ? 0.3 : 0.8) ? missiles.random(rand) : others[rand.random(others.length - 1)];
            put(type, f, "speed", rand.random(6f));
            put(type, f, "damage", rand.random(30f));
            if(rand.chance(0.5)) put(type, f, "angleOffset", rand.range(90f));
            if(rand.chance(0.5)) put(type, f, "randomAngleOffset", rand.random(40f));
            if(rand.chance(0.2)) put(type, f, "createChance", rand.random(0.3f, 1f));
            if(rand.chance(0.2)) put(type, f, "ignoreSpawnAngle", true);
            if(rand.chance(0.3)) put(type, f, "killShooter", true);
            if(leaves){
                type.despawnUnit = spawn;
                if(rand.chance(0.5)) put(type, f, "despawnUnitChance", rand.random(0.3f, 1f));
                put(type, f, "despawnUnitCount", rand.random(1, 4));
                put(type, f, "despawnUnitRadius", rand.random(20f));
                put(type, f, "faceOutwards", rand.chance(0.5));
                put(type, f, "despawnHit", rand.chance(0.5));
            }else{
                type.spawnUnit = spawn;
            }
            if(c % 10 == 0) put(type, f, "rangeOverride", 0.5f);
            type.init();
            float estimate = type.estimateDPS(), reach = type.range;
            freshIds(c);
            // who shoots, a turret, and someone to hit; none of them moves
            Unit first = UnitTypes.dagger.create(Team.sharded);
            first.controller(new Still());
            first.set(rand.random(60f, 100f), rand.random(60f, 100f));
            first.add();
            Unit enemy = (rand.chance(0.5) ? UnitTypes.dagger : UnitTypes.flare).create(Team.crux);
            enemy.controller(new Still());
            enemy.set(rand.random(100f, 180f), rand.random(100f, 180f));
            enemy.add();
            mindustry.world.blocks.defense.turrets.Turret.TurretBuild turret = (mindustry.world.blocks.defense.turrets.Turret.TurretBuild)Blocks.duo.newBuilding().create(Blocks.duo, Team.sharded);
            turret.set(first.x + 10f, first.y);
            Unit block = turret.unit();
            for(Unit u : new Unit[]{first, block}){
                u.aimX = enemy.x + rand.range(40f);
                u.aimY = enemy.y + rand.range(40f);
            }
            List<String> start = new ArrayList<>();
            for(Unit u : new Unit[]{first, enemy, block}) start.add(row(u.type.id, u.x, u.y, u.aimX, u.aimY));
            int by = rand.random(3);
            Entityc shooter = by == 0 ? null : by == 1 ? first : by == 2 ? turret : enemy;
            boolean owned = rand.chance(0.7);
            float x = first.x, y = first.y, angle = rand.random(360f);
            Vars.state.teams.updateTeamStats();
            Bullet b = type.create(owned ? first : null, shooter, Team.sharded, x, y, angle, -1f, 1f, 1f, null, null, -1f, -1f);
            boolean made = b != null;
            int ends = !leaves || !made ? 0 : rand.random(1, 2);
            if(ends == 1) type.despawned(b);
            if(ends == 2) type.hit(b, x + 5f, y);
            Seq<Unit> flying = new Seq<>();
            for(int t = 0; t < 140; t++){
                boolean fell = flying.contains(u -> !u.isAdded());
                if(t < 3 || t % 12 == 0 || fell){
                    List<String> now = new ArrayList<>();
                    for(Unit u : Groups.unit) now.add(unitNow(u, first, block).text);
                    for(Unit u : flying) if(!u.isAdded()) now.add(unitNow(u, first, block).text);
                    ops.add(row(t, new Raw("[" + String.join(",", now) + "]"), Groups.bullet.size(), (int)(Mathf.rand.seed0 ^ Mathf.rand.seed1)));
                }
                flying.clear();
                for(Unit u : Groups.unit) if(u.controller() instanceof mindustry.ai.types.MissileAI) flying.add(u);
                if(flying.isEmpty()) break;
                Groups.unit.updatePhysics();
                Vars.state.teams.updateTeamStats();
                Time.update();
                // only the missiles: the others would go where they find a way to
                for(Unit u : flying) u.update();
            }
            log.clear();
            Time.clear();
            cases.add("{\"unit\":\"" + spawn.name + "\",\"type\":[" + String.join(",", f) + "],\"leaves\":" + leaves + ",\"units\":[" + String.join(",", start)
                + "],\"shot\":" + row(by, owned, x, y, angle, estimate, made, ends, reach) + ",\"ops\":[\n" + String.join(",\n", ops) + "]}");
        }
        Vars.indexer = indexer;
        Groups.clear();
        return rows(cases);
    }

    // ---- drawing ----

    /** A part that draws what it is told. */
    static class ShownPart extends DrawPart{
        int loads;

        @Override
        public void draw(PartParams params){
            Fill.square(params.x + params.life, params.y + params.warmup, 1f + params.warmup + params.reload + params.smoothReload + params.heat + params.recoil + params.charge, params.rotation);
        }

        @Override
        public void load(String name){
            loads++;
        }
    }

    static final Interp[] interps = {Interp.linear, Interp.slope, Interp.pow2In, Interp.pow3Out, Interp.one};
    static final String[] interpNames = {"linear", "slope", "pow2In", "pow3Out", "one"};

    static arc.graphics.Color randomColor(Rand rand){
        return new arc.graphics.Color(rand.random(1f), rand.random(1f), rand.random(1f), rand.chance(0.5) ? 1f : rand.random(0.2f, 1f));
    }

    static Raw colorBits(arc.graphics.Color c){
        return new Raw(row(c.r, c.g, c.b, c.a));
    }

    /** Changes about half of the fields a class declares, by their types. */
    static void vary(BulletType t, Class<?> type, Rand rand, List<String> f) throws Exception{
        for(Field field : type.getDeclaredFields()){
            if(!java.lang.reflect.Modifier.isPublic(field.getModifiers()) || java.lang.reflect.Modifier.isStatic(field.getModifiers()) || rand.chance(0.5)) continue;
            String name = field.getName();
            Object is = field.get(t);
            // a whole layer, since the draws are written with four decimals
            if(name.equals("flareLayer")) put(t, f, name, (float)rand.random(80, 120));
            // what is 0 by default does nothing until it isn't
            else if(field.getType() == float.class && (float)is == 0f) put(t, f, name, rand.random(1f));
            else if(field.getType() == float.class) put(t, f, name, (float)is * rand.random(0.4f, 1.8f) + (rand.chance(0.3) ? rand.random(0.5f) : 0f));
            else if(field.getType() == boolean.class) put(t, f, name, rand.chance(0.5));
            else if(name.equals("divisions")) put(t, f, name, rand.random(4, 9));
            else if(name.equals("serrations")) put(t, f, name, rand.random(3, 10));
            else if(field.getType() == arc.graphics.Color.class){
                arc.graphics.Color c = randomColor(rand);
                field.set(t, c);
                f.add(row("color", name, colorBits(c)));
            }else if(field.getType() == arc.graphics.Color[].class){
                arc.graphics.Color[] colors = new arc.graphics.Color[rand.random(2, 4)];
                List<String> shown = new ArrayList<>();
                for(int i = 0; i < colors.length; i++){
                    colors[i] = randomColor(rand);
                    shown.add(colorBits(colors[i]).text);
                }
                field.set(t, colors);
                f.add(row("colors", name, new Raw("[" + String.join(",", shown) + "]")));
            }else if(field.getType() == Interp.class){
                int i = rand.random(interps.length - 1);
                field.set(t, interps[i]);
                f.add(row("interp", name, interpNames[i]));
            }else if(name.equals("sprite") || name.equals("backSprite")){
                String sprite = name.equals("sprite") ? "shot" : "wide";
                field.set(t, sprite);
                f.add(row("s", name, sprite));
            }
        }
    }

    /** The sprites these draw: name, width and height. */
    static final Object[][] sprites = {{"shot", 20, 26}, {"shot-back", 24, 30}, {"shot-end", 18, 22}, {"laser", 1, 48}, {"laser-end", 72, 72}};

    static final Class<?>[] drawnKinds = {BulletType.class, BasicBulletType.class, LaserBoltBulletType.class, LaserBulletType.class,
        FireBulletType.class, SpaceLiquidBulletType.class, LiquidBulletType.class, ContinuousLaserBulletType.class,
        ContinuousFlameBulletType.class, ShrapnelBulletType.class, SapBulletType.class, PointLaserBulletType.class};

    static void addSprite(String name, int width, int height){
        Core.atlas.addRegion(name, new VectorsView.Tex(name, width, height), 0, 0, width, height);
    }

    /** What was drawn and lit since the last call, in VectorsView's words. */
    static String seen() throws Exception{
        // the colors and the stroke it leaves the next one with
        String left = row(Draw.getColor().rgba8888(), Draw.getMixColor().rgba8888(), Lines.getStroke());
        Draw.reset();
        String drawn = VectorsView.take();
        VectorsView.lights();
        return "\"left\":" + left + ",\"drawn\":" + drawn + ",\"lights\":" + VectorsView.take();
    }

    static String drawn() throws Exception{
        var batch = Core.batch;
        var camera = Core.camera;
        var atlas = Core.atlas;
        var renderer = Vars.renderer;
        var player = Vars.player;
        float time = Time.time;
        VectorsView.setup();
        try{
            VectorsView.renderer();
            for(Object[] s : sprites) addSprite((String)s[0], (int)s[1], (int)s[2]);
            for(int i = 0; i < Fire.frames; i++) addSprite("fire" + i, 8 + i, 9);
            Arrays.fill(Fire.regions, null);
            VectorsView.brief = true;
            return "{\"bullets\":" + drawnBullets() + ",\n\"fires\":" + drawnFires() + ",\n\"puddles\":" + drawnPuddles() + ",\n\"statuses\":" + shownStatuses() + "}";
        }finally{
            VectorsView.brief = false;
            Arrays.fill(Fire.regions, null);
            Core.batch = batch;
            Core.camera = camera;
            Core.atlas = atlas;
            Vars.renderer = renderer;
            Vars.player = player;
            Vars.headless = true;
            Time.time = time;
            Groups.clear();
        }
    }

    /** A new world, still lit. */
    static void litWorld(){
        emptyWorld(16, 16);
        Vars.state.rules.lighting = true;
        Vars.state.rules.ambientLight = new arc.graphics.Color(0f, 0f, 0f, 0.5f);
    }

    /** Each kind of bullet that draws, with random fields, at three moments of its life. */
    static String drawnBullets() throws Exception{
        Rand rand = new Rand(seed + 8);
        List<String> cases = new ArrayList<>();
        Liquid[] liquids = {Liquids.water, Liquids.oil, Liquids.slag, Liquids.hydrogen};
        for(int c = 0; c < drawnKinds.length * 10; c++){
            Class<?> kind = drawnKinds[c % drawnKinds.length];
            litWorld();
            float heat = rand.chance(0.5) ? 1f : 0f;
            Vars.state.envAttrs.set(Attribute.heat, heat);
            Liquid liquid = liquids[rand.random(liquids.length - 1)];
            BulletType type = kind == LiquidBulletType.class ? new LiquidBulletType(liquid) : (BulletType)kind.getConstructor().newInstance();
            List<String> f = new ArrayList<>();
            // the first of each kind is as it was made
            if(c >= drawnKinds.length){
                for(Class<?> k = kind; k != BulletType.class; k = k.getSuperclass()) vary(type, k, rand, f);
                put(type, f, "layer", (float)rand.random(80, 120));
            }
            put(type, f, "lightRadius", rand.chance(0.2) ? 0f : rand.random(10f, 60f));
            put(type, f, "lightOpacity", rand.chance(0.2) ? 0f : rand.random(0.1f, 1f));
            if(kind == PointLaserBulletType.class || rand.chance(0.6)){
                put(type, f, "trailLength", rand.random(2, 6));
                put(type, f, "trailWidth", rand.random(1f, 4f));
                if(rand.chance(0.7)){
                    put(type, f, "trailSinMag", rand.random(0.1f, 0.6f));
                    put(type, f, "trailSinScl", rand.random(1f, 5f));
                }
                int i = rand.random(interps.length - 1);
                type.trailInterp = interps[i];
                f.add(row("interp", "trailInterp", interpNames[i]));
            }
            ShownPart part = new ShownPart();
            part.turretShading = true;
            boolean parts = rand.chance(0.4);
            if(parts) type.parts.add(part);
            type.load();
            if(part.loads != (parts ? 1 : 0) || parts && part.turretShading) throw new IllegalStateException("load");
            boolean wall = rand.chance(0.4);
            if(wall) addBuild(Blocks.plastaniumWall, Team.crux, 12, 8, 100f);
            float x = 64f + rand.range(3f), y = 64f + rand.range(3f), angle = rand.random(-6f, 6f), life = rand.random(20f, 60f);
            if(rand.chance(0.5)) angle += 180f;
            freshIds(c + 4000);
            Bullet b = Bullet.create();
            b.type = type;
            b.id = rand.random(100000);
            b.team = Team.sharded;
            b.lifetime = life;
            type.lifetime = rand.chance(0.5) ? life : life + 5f;
            b.set(x, y);
            b.initVel(angle, 1f);
            b.fdata = rand.random(20f, 120f);
            b.aimX = x + rand.range(50f);
            b.aimY = y + rand.range(50f);
            int data = rand.random(3);
            if(data == 1) b.data = new Vec2(b.aimX, b.aimY);
            if(data == 2) b.data = liquid;
            if(kind == SapBulletType.class && data != 0) b.data = new Vec2(b.aimX, b.aimY);
            if(kind == SpaceLiquidBulletType.class && data != 0) b.data = liquid;
            int given = b.data instanceof Vec2 ? 1 : b.data instanceof Liquid ? 2 : 0;
            List<String> moments = new ArrayList<>();
            Time.delta = 1.25f;
            for(int m = 0; m < 3; m++){
                b.time = life * (m == 0 ? rand.random(0.02f, 0.2f) : m == 1 ? rand.random(0.3f, 0.6f) : rand.random(0.75f, 0.98f));
                float at = Time.time = rand.random(500f);
                Vars.headless = false;
                for(int i = 0; i < 4; i++){
                    b.set(b.x + 2.5f, b.y + 1.5f);
                    b.aimX += 1.5f;
                    type.updateTrail(b);
                }
                Vars.headless = true;
                VectorsView.take();
                b.draw();
                moments.add("{\"at\":" + row(b.time, at) + "," + seen() + "}");
            }
            cases.add("{\"kind\":\"" + kind.getSimpleName() + "\",\"liquid\":\"" + liquid.name + "\",\"heat\":" + row(heat) + ",\"type\":" + "[" + String.join(",", f) + "],\"with\":"
                + row(parts, wall, b.id, x, y, angle, life, type.lifetime, b.fdata, b.aimX - 18f, b.aimY, given) + ",\"moments\":[" + String.join(",\n", moments) + "]}");
        }
        return rows(cases);
    }

    static String drawnFires() throws Exception{
        Rand rand = new Rand(seed + 9);
        List<String> cases = new ArrayList<>();
        litWorld();
        for(int c = 0; c < 12; c++){
            Fire fire = Fire.create();
            // the last one is past its last frame
            float animation = c == 11 ? 40.5f : rand.random(39.9f), warmup = rand.random(30f);
            VectorsView.set(fire, "animation", animation);
            VectorsView.set(fire, "warmup", warmup);
            fire.set(rand.random(128f), rand.random(128f));
            Time.time = rand.random(500f);
            Draw.z(3f);
            fire.draw();
            cases.add("{\"with\":" + row(animation, warmup, fire.x, fire.y, Time.time) + "," + seen() + "}");
        }
        return rows(cases);
    }

    static String drawnPuddles() throws Exception{
        Rand rand = new Rand(seed + 10);
        List<String> cases = new ArrayList<>();
        Liquid[] liquids = {Liquids.water, Liquids.oil, Liquids.slag, Liquids.cryofluid, Liquids.neoplasm, Liquids.arkycite};
        for(int c = 0; c < 30; c++){
            litWorld();
            // in full: a cell's layer is a fraction of its id
            VectorsView.brief = false;
            Liquid liquid = c % 3 == 0 ? Liquids.neoplasm : liquids[rand.random(liquids.length - 1)];
            boolean wet = rand.chance(0.5);
            int on = rand.random(2);
            Tile tile = new Tile(5, 6, wet ? Blocks.water : Blocks.stone, Blocks.air, on == 1 ? Blocks.stoneWall : Blocks.air);
            Vars.world.tiles.set(5, 6, tile);
            if(on == 2) addBuild(Blocks.copperWall, Team.crux, 5, 6, 100f);
            Puddle puddle = Puddle.create();
            puddle.id = rand.random(100000);
            puddle.liquid = liquid;
            puddle.tile = tile;
            puddle.amount = c == 1 ? 0f : rand.random(70f);
            puddle.set(rand.random(128f), rand.random(128f));
            Time.time = rand.random(500f);
            puddle.draw();
            cases.add("{\"with\":" + row(liquid.name, wet, on, puddle.id, puddle.amount, puddle.x, puddle.y, Time.time) + "," + seen() + "}");
        }
        return rows(cases);
    }

    /** The effect a client shows around a unit that has a status. */
    static String shownStatuses() throws Exception{
        Rand rand = new Rand(seed + 11);
        List<String> cases = new ArrayList<>();
        for(int c = 0; c < 20; c++){
            emptyWorld(16, 16);
            LoggedUnit unit = addUnit(UnitTypes.dagger, Team.crux, rand.random(128f), rand.random(128f), 0f, 8f, 1000f);
            unit.type = c % 2 == 0 ? UnitTypes.dagger : UnitTypes.fortress;
            Vars.player = Player.create();
            Vars.player.team(c % 4 == 3 ? Team.crux : Team.sharded);
            // upstream asks the fog, which hides nothing while it is off
            Vars.state.rules.fog = false;
            StatusEffect effect = new StatusEffect("shown-" + c);
            effect.effect = c == 5 ? Fx.none : new LoggedEffect("shown");
            effect.effectChance = rand.random(0.2f, 1f);
            effect.parentizeEffect = rand.chance(0.5);
            effect.color = randomColor(rand);
            StatusEntry entry = new StatusEntry().set(effect, 100f);
            Mathf.rand.setSeed(c);
            Time.delta = 1f;
            Vars.headless = false;
            for(int i = 0; i < 6; i++) effect.update(unit, entry);
            Vars.headless = true;
            cases.add(row(unit.type.name, unit.x, unit.y, effect.effect == Fx.none, effect.effectChance, effect.parentizeEffect, colorBits(effect.color), takeLog(), (int)(Mathf.rand.seed0 ^ Mathf.rand.seed1)));
        }
        return rows(cases);
    }
}

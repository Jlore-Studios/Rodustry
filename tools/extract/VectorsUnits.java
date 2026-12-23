// Rodustry: original file (GPL-3.0).
// The units lane's test vectors (docs/LANES.md): what upstream's weapons, mounts, build plans,
// abilities, weather and unit types do for fixed inputs, written to RODUSTRY_OUT/vectors/units-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUnits.java
//
// Floats are written as their bits (Float.floatToRawIntBits), so the specs compare them exactly.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.pooling.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ai.*;
import mindustry.ai.types.*;
import mindustry.entities.*;
import mindustry.entities.abilities.*;
import mindustry.entities.bullet.*;
import mindustry.entities.pattern.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.type.weapons.*;
import mindustry.type.weather.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsUnits{
    static final int seed = 20261223;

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
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-units").toFile()));
                    Vars.headless = true;
                    Vars.net = new Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();

                    save(dir, "weapons", contentWeapons());
                    save(dir, "synthetic", syntheticWeapons());
                    save(dir, "plans", plans());
                    save(dir, "abilities", abilities());
                    save(dir, "weather", weather());
                    save(dir, "mounts", mounts());
                    save(dir, "types", types());
                    save(dir, "targeting", targeting());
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
        java.nio.file.Files.write(dir.resolve("units-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static int bits(Object v){
        if(v instanceof Float f) return Float.floatToRawIntBits(f);
        if(v instanceof Boolean b) return b ? 1 : 0;
        return ((Number)v).intValue();
    }

    static String quote(String s){
        return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n") + "\"";
    }

    /** A log of ints. Every value goes into an FNV-1a hash; the first rows, one in step and the last are kept to read. */
    static class Log{
        static final int KEEP = 6;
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
            if(rows < KEEP || rows % step == 0 || Integer.valueOf(DRAWS).equals(values[0])) kept.add("[" + rows + "," + hash + "," + join + "]");
            rows++;
        }

        String json(){
            return "{\"rows\": " + rows + ", \"hash\": " + hash + ", \"kept\": [" + String.join(",", kept) + "]}";
        }
    }

    // What a row is: its first value.
    static final int CREATE = 1, EFFECT = 2, APPLY = 3, MOUNT = 4, UNIT = 5, BULLET = 6, HEAL = 7, REMOVE = 8, DRAWS = 9;

    static Log log;
    static Unit owner;

    /** What an effect's data is. */
    static int kind(Object data){
        return data == null ? 0 : data == owner ? 1 : data instanceof Vec2 ? 2 : data instanceof Target t ? 10 + t.index()
            : data instanceof Ability ? 4 : data instanceof Integer i ? 100 + i : 3;
    }

    /** One of the things around an ability's unit. */
    interface Target{ int index(); }

    static class ProbeEffect extends Effect{
        final int code;
        ProbeEffect(int code){ this.code = code; }

        @Override
        public void create(float x, float y, float rotation, Color color, Object data){
            log.row(EFFECT, code, x, y, rotation, color.rgba8888(), kind(data));
            if(data instanceof Vec2 v) log.row(EFFECT, v.x, v.y);
        }
    }

    static class ProbeBullet extends Bullet{
        @Override public boolean isAdded(){ return true; }
        @Override public void remove(){ log.row(REMOVE, id()); }
        @Override public int id(){ return 0; }
    }

    static class ProbeBulletType extends BulletType{
        public float life;

        static ProbeBulletType of(BulletType from, float life) throws Exception{
            ProbeBulletType out = new ProbeBulletType();
            for(Field f : BulletType.class.getFields()){
                if(!Modifier.isStatic(f.getModifiers()) && !Modifier.isFinal(f.getModifiers())) f.set(out, f.get(from));
            }
            out.shootEffect = new ProbeEffect(1);
            out.smokeEffect = new ProbeEffect(2);
            out.chargeEffect = new ProbeEffect(3);
            out.hitEffect = new ProbeEffect(4);
            out.life = life;
            return out;
        }

        @Override
        public Bullet create(Entityc owner, Entityc shooter, Team team, float x, float y, float angle, float damage, float velocityScl, float lifetimeScl, Object data, Mover mover, float aimX, float aimY, Teamc target){
            log.row(CREATE, x, y, angle, damage, velocityScl, lifetimeScl, mover != null, aimX, aimY, target != null, shooter == owner, team.id);
            Bullet b = new ProbeBullet();
            b.type = this;
            b.lifetime = life;
            b.set(x, y);
            b.rotation(angle);
            b.aimX = aimX;
            b.aimY = aimY;
            return b;
        }
    }

    static class ProbeUnit extends UnitEntity{
        boolean can = true, isAdded = true, mines, builds, steady;
        float mult = 1f;
        BuildPlan plan;

        @Override public boolean canShoot(){ return can; }
        @Override public boolean isAdded(){ return isAdded; }
        @Override public boolean isRemote(){ return false; }
        @Override public float damageMultiplier(){ return mult; }
        @Override public boolean mining(){ return mines; }
        @Override public boolean activelyBuilding(){ return builds; }
        @Override public BuildPlan buildPlan(){ return plan; }
        @Override public void apply(StatusEffect effect, float duration){ log.row(APPLY, effect.id, duration); }
        @Override public void heal(float amount){ log.row(HEAL, amount); }
        @Override public boolean isValid(){ return true; }
        @Override public boolean damaged(){ return true; }
    }

    static class ProbeBuilding extends Building{
        boolean recent;
        @Override public boolean wasRecentlyDamaged(){ return recent; }
        @Override public float hitSize(){ return block.size * 8f; }
        @Override public boolean damaged(){ return true; }
        @Override public boolean isValid(){ return true; }
        @Override public void heal(float amount){ log.row(HEAL, amount); }
    }

    static void logMounts(ProbeUnit unit){
        for(int i = 0; i < unit.mounts.length; i++){
            WeaponMount m = unit.mounts[i];
            log.row(MOUNT, i, m.reload, m.rotation, m.recoil, m.targetRotation, m.heat, m.warmup, m.charging, m.charge,
                m.smoothReload, m.aimX, m.aimY, m.shoot, m.rotate, m.side, m.totalShots, m.barrelCounter, m.lastLength,
                m.retarget, m.target != null);
            if(m instanceof RepairBeamWeapon.HealBeamMount h) log.row(MOUNT, h.lastEnd.x, h.lastEnd.y, h.strength, h.effectTimer);
            if(m.recoils != null) for(float r : m.recoils) log.row(MOUNT, r);
            if(m.bullet != null) log.row(BULLET, m.bullet.x, m.bullet.y, m.bullet.rotation(), m.bullet.aimX, m.bullet.aimY, m.bullet.time, m.bullet.keepAlive);
        }
        log.row(UNIT, unit.vel.x, unit.vel.y);
    }

    static final float[] deltas = {1f, 1f, 0.5f, 1.75f, 3f, 5f};

    /** The next tick's inputs, drawn from rand; the spec draws the same ones from the same Rand. */
    static void step(Rand rand, ProbeUnit unit, int tick){
        float drawn = deltas[rand.random(deltas.length - 1)], delta = unit.steady ? 1f : drawn;
        Time.setDeltaProvider(() -> delta);
        Time.update();
        unit.rotation = rand.random(360f);
        unit.set(rand.range(200f), rand.range(200f));
        unit.deltaX = rand.range(3f);
        unit.deltaY = rand.range(3f);
        unit.reloadMultiplier = rand.random(1) == 0 ? 1f : rand.random(0.5f, 3f);
        // steady, so a reload passes exactly half
        if(unit.steady) unit.reloadMultiplier = 1f;
        unit.isAdded = rand.random(8) != 0;
        unit.mult = rand.random(1) == 0 ? 1f : rand.random(0.5f, 2f);
        boolean effects = rand.random(4) != 0;
        unit.can = rand.random(12) != 0;
        unit.mines = rand.random(2) == 0;
        unit.builds = rand.random(2) == 0;
        boolean shoot = rand.random(6) != 0, rotate = shoot || rand.random(1) == 0, near = rand.random(2) == 0;
        // mostly ahead of the unit, so the weapons that don't rotate have it in their cone
        float angle = unit.rotation + rand.range(near ? 180f : 6f), len = rand.random(4f, 240f);
        float aimX = unit.x + Angles.trnsx(angle, len), aimY = unit.y + Angles.trnsy(angle, len);
        for(WeaponMount m : unit.mounts){
            m.allowShootEffects = effects;
            if(m.weapon.controllable){
                m.shoot = shoot;
                m.rotate = rotate;
                m.aimX = aimX;
                m.aimY = aimY;
            }
        }
        if(tick % 40 == 19){
            // a bullet of another type
            for(WeaponMount m : unit.mounts){
                if(m.bullet != null) m.bullet.type = Bullets.placeholder;
            }
        }else if(tick % 40 == 39){
            // a bullet that runs out
            for(WeaponMount m : unit.mounts){
                if(m.bullet != null) m.bullet.time = m.bullet.lifetime;
            }
        }else{
            for(WeaponMount m : unit.mounts){
                if(m.bullet != null) m.bullet.time += delta;
            }
        }
    }

    static ProbeUnit probe(Rand rand, Seq<Weapon> weapons){
        ProbeUnit unit = new ProbeUnit();
        unit.team = Team.sharded;
        unit.hitSize = 60f;
        unit.plan = new BuildPlan(7, -3, 1, Blocks.duo);
        unit.mineTile = new Tile(5, 9);
        unit.mounts = new WeaponMount[weapons.size];
        for(int i = 0; i < weapons.size; i++) unit.mounts[i] = weapons.get(i).mountType.get(weapons.get(i));
        owner = unit;
        return unit;
    }

    static String run(int caseSeed, Seq<Weapon> weapons, int ticks, Cons2<ProbeUnit, Integer> each){
        Rand rand = new Rand(caseSeed);
        Time.clear();
        log = new Log(16);
        ProbeUnit unit = probe(rand, weapons);
        unit.steady = caseSeed % 3 == 0;
        // after making the unit, whose fields draw from Mathf.rand
        Mathf.rand.setSeed(caseSeed + 1);
        for(int i = 0; i < ticks; i++){
            step(rand, unit, i);
            if(each != null) each.get(unit, i);
            for(WeaponMount m : unit.mounts) m.weapon.update(unit, m);
            logMounts(unit);
        }
        log.row(DRAWS, Mathf.rand.nextInt());
        Time.clear();
        return log.json();
    }

    interface Cons2<A, B>{ void get(A a, B b); }

    /** Every unit type's own weapons, but for the ones that find their own targets, whose groups need a world. */
    static String contentWeapons() throws Exception{
        List<String> cases = new ArrayList<>();
        for(UnitType type : Vars.content.units()){
            Seq<Weapon> weapons = new Seq<>();
            boolean skip = false;
            for(Weapon w : type.weapons){
                if(!w.controllable && w.autoTarget) skip = true;
                Weapon copy = w.copy();
                copy.bullet = ProbeBulletType.of(w.bullet, 60f);
                copy.ejectEffect = new ProbeEffect(5);
                weapons.add(copy);
            }
            if(skip || weapons.isEmpty()) continue;
            cases.add("{\"unit\": " + quote(type.name) + ", \"seed\": " + (seed + type.id) + ", \"weapons\": " + weapons.size
                + ", \"log\": " + run(seed + type.id, weapons, 90, null) + "}");
        }
        return "{\"ticks\": 90, \"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    /** Sets a weapon's (or its bullet's or pattern's) field and notes it for the spec. */
    static void set(StringJoiner note, Object on, String name, Object value) throws Exception{
        on.getClass().getField(name).set(on, value);
        note.add(quote(name) + ": " + (value instanceof Boolean ? value.toString() : "[" + (value instanceof Float ? 1 : 0) + "," + bits(value) + "]"));
    }

    static class TargetWeapon extends Weapon{
        Teamc found;
        @Override protected Teamc findTarget(Unit unit, float x, float y, float range, boolean air, boolean ground){ return found; }
        @Override protected boolean checkTarget(Unit unit, Teamc target, float x, float y, float range){ return !target.within(x, y, range * 1.5f); }
    }

    static class TargetDefense extends PointDefenseWeapon{
        Teamc found;
        @Override protected Teamc findTarget(Unit unit, float x, float y, float range, boolean air, boolean ground){ return found; }
    }

    static class TargetDefenseBullet extends PointDefenseBulletWeapon{
        Teamc found;
        @Override protected Teamc findTarget(Unit unit, float x, float y, float range, boolean air, boolean ground){ return found; }
    }

    static class TargetRepair extends RepairBeamWeapon{
        Teamc found;
        @Override protected Teamc findTarget(Unit unit, float x, float y, float range, boolean air, boolean ground){ return found; }
    }

    static final String[] kinds = {"plain", "auto", "defense", "defenseBullet", "repair", "repairAimed", "build", "mine"};

    static String syntheticWeapons() throws Exception{
        List<String> cases = new ArrayList<>();
        Rand rand = new Rand(seed);
        for(int i = 0; i < 240; i++){
            int kind = i % 3 == 0 ? 0 : i % kinds.length;
            boolean targets = kind >= 1 && kind <= 4;
            Weapon w = switch(kind){
                case 1 -> new TargetWeapon();
                case 2 -> new TargetDefense();
                case 3 -> new TargetDefenseBullet();
                case 4 -> new TargetRepair();
                case 5 -> new RepairBeamWeapon();
                case 6 -> new BuildWeapon();
                case 7 -> new MineWeapon();
                default -> new Weapon();
            };
            BulletType base = new BulletType(rand.random(1f, 6f), rand.random(1f, 40f));
            ProbeBulletType b = ProbeBulletType.of(base, rand.random(5f, 50f));
            StringJoiner bn = new StringJoiner(", ", "{", "}"), wn = new StringJoiner(", ", "{", "}"), sn = new StringJoiner(", ", "{", "}");
            set(bn, b, "life", b.life);
            set(bn, b, "speed", b.speed);
            set(bn, b, "damage", b.damage);
            set(bn, b, "range", rand.random(40f, 300f));
            set(bn, b, "recoil", rand.random(0f, 4f));
            set(bn, b, "inaccuracy", rand.random(1) == 0 ? 0f : rand.random(8f));
            set(bn, b, "scaleLife", rand.random(2) == 0);
            set(bn, b, "keepVelocity", rand.random(1) == 0);
            set(bn, b, "killShooter", rand.random(9) == 0);
            set(bn, b, "optimalLifeFract", rand.random(0f, 1f));
            w.bullet = b;
            w.ejectEffect = new ProbeEffect(5);

            set(wn, w, "x", rand.range(12f));
            set(wn, w, "y", rand.range(12f));
            set(wn, w, "shootX", rand.random(1) == 0 ? 0f : rand.range(4f));
            set(wn, w, "shootY", rand.range(9f));
            set(wn, w, "xRand", rand.random(1) == 0 ? 0f : rand.random(4f));
            set(wn, w, "yRand", rand.random(1) == 0 ? 0f : rand.random(4f));
            set(wn, w, "reload", rand.random(2) == 0 ? 1f : rand.random(1) == 0 ? rand.random(1, 10) * 2f : rand.random(2f, 40f));
            set(wn, w, "inaccuracy", rand.random(1) == 0 ? 0f : rand.random(20f));
            set(wn, w, "shake", rand.random(3f));
            set(wn, w, "recoilTime", rand.random(2f, 40f));
            set(wn, w, "recoils", rand.random(2) == 0 ? rand.random(1, 3) : -1);
            set(wn, w, "cooldownTime", rand.random(5f, 40f));
            set(wn, w, "velocityRnd", rand.random(1) == 0 ? 0f : rand.random(0.5f));
            set(wn, w, "extraVelocity", rand.random(0.3f));
            set(wn, w, "lifeRnd", rand.random(1) == 0 ? 0f : rand.random(0.5f));
            set(wn, w, "extraLife", rand.random(0.3f));
            set(wn, w, "shootCone", rand.random(5f, 120f));
            set(wn, w, "baseRotation", rand.random(2) == 0 ? rand.range(90f) : 0f);
            set(wn, w, "rotateSpeed", rand.random(1f, 60f));
            set(wn, w, "rotationLimit", rand.random(1) == 0 ? 361f : rand.random(20f, 340f));
            set(wn, w, "minWarmup", rand.random(2) == 0 ? rand.random(0.6f) : 0f);
            set(wn, w, "shootWarmupSpeed", rand.random(0.05f, 0.5f));
            set(wn, w, "smoothReloadSpeed", rand.random(0.05f, 0.5f));
            set(wn, w, "linearWarmup", rand.random(1) == 0);
            set(wn, w, "parentizeEffects", rand.random(1) == 0);
            set(wn, w, "alternate", rand.random(3) == 0);
            // itself, or one past the unit's only mount
            set(wn, w, "otherSide", rand.random(-1, 1));
            set(wn, w, "aimChangeSpeed", rand.random(1) == 0 ? Float.POSITIVE_INFINITY : rand.random(1f, 12f));
            set(wn, w, "shootStatusDuration", rand.random(1f, 90f));
            if(kind == 0 || kind == 1){
                set(wn, w, "rotate", rand.random(1) == 0);
                set(wn, w, "continuous", rand.random(2) == 0);
                set(wn, w, "alwaysContinuous", rand.random(4) == 0);
                set(wn, w, "alwaysShooting", rand.random(5) == 0);
                set(wn, w, "minShootVelocity", rand.random(4) == 0 ? rand.random(1.5f) : -1f);
                set(wn, w, "maxShootVelocity", rand.random(4) == 0 ? rand.random(1f, 4f) : -1f);
            }
            if(kind == 1){
                set(wn, w, "autoTarget", true);
                set(wn, w, "controllable", false);
                set(wn, w, "predictTarget", false);
                set(wn, w, "targetInterval", rand.random(1f, 12f));
                set(wn, w, "targetSwitchInterval", rand.random(1f, 12f));
            }
            // aiming ahead is Predict's, the bullets lane's
            if(kind == 3) set(wn, w, "predictTarget", false);
            if(kind == 4 || kind == 5){
                set(wn, w, "repairSpeed", rand.random(2f));
                set(wn, w, "fractionRepairSpeed", rand.random(1) == 0 ? 0f : rand.random(2f));
                set(wn, w, "recentDamageMultiplier", rand.random(1f));
            }
            if(kind == 5){
                // aimed by hand, with nothing in the world to snap to
                set(wn, w, "autoTarget", false);
                set(wn, w, "controllable", true);
                set(wn, w, "rotate", rand.random(1) == 0);
            }
            w.shoot = new ShootAlternate(rand.random(6f));
            set(sn, w.shoot, "spread", ((ShootAlternate)w.shoot).spread);
            set(sn, w.shoot, "barrels", rand.random(1, 4));
            set(sn, w.shoot, "shots", rand.random(1, 3));
            set(sn, w.shoot, "firstShotDelay", rand.random(1) == 0 ? 0f : rand.random(12f));
            set(sn, w.shoot, "shotDelay", rand.random(1) == 0 ? 0f : rand.random(5f));
            w.init();

            int fromSeed = seed + 1000 + i;
            Rand at = new Rand(fromSeed + 7);
            Weapon weapon = w;
            float hitSize = rand.random(4f, 40f), maxHealth = rand.random(50f, 9000f), damage = rand.random(1) == 0 ? b.damage : rand.random(1f, 80f), rulesDamage = rand.random(1) == 0 ? 1f : rand.random(0.5f, 2f);
            base.hittable = rand.random(2) != 0;
            Vars.state.rules.unitDamageMultiplier = rulesDamage;
            boolean building = kind == 4 && rand.random(1) == 0;
            // one target, which moves and changes sides, made before run seeds Mathf.rand
            Teamc made;
            if(kind == 2 || kind == 3){
                ProbeBullet other = new ProbeBullet();
                other.type = base;
                other.damage = damage;
                made = other;
            }else if(building){
                ProbeBuilding other = new ProbeBuilding();
                other.block = Blocks.duo;
                other.maxHealth = maxHealth;
                made = other;
            }else{
                ProbeUnit other = new ProbeUnit();
                other.hitSize = hitSize;
                other.maxHealth = maxHealth;
                made = other;
            }
            boolean enemies = kind == 2 || kind == 3;
            if(weapon instanceof TargetDefense t) t.beamEffect = new ProbeEffect(6);
            if(weapon instanceof TargetRepair t) t.healEffect = new ProbeEffect(6);
            String text = run(fromSeed, Seq.with(w), 60, !targets ? null : (unit, tick) -> {
                boolean none = at.random(5) == 0, recent = at.random(1) == 0;
                float tx = unit.x + at.range(150f), ty = unit.y + at.range(150f);
                boolean usual = at.random(3) != 0;
                made.team(usual == enemies ? Team.crux : Team.sharded);
                made.set(tx, ty);
                if(made instanceof ProbeBuilding other) other.recent = recent;
                Teamc target = none ? null : made;
                if(weapon instanceof TargetWeapon t) t.found = target;
                if(weapon instanceof TargetDefense t) t.found = target;
                if(weapon instanceof TargetDefenseBullet t) t.found = target;
                if(weapon instanceof TargetRepair t) t.found = target;
            });
            cases.add("{\"kind\": " + quote(kinds[kind]) + ", \"seed\": " + fromSeed + ", \"bullet\": " + bn + ", \"weapon\": " + wn + ", \"shoot\": " + sn
                + ", \"hitSize\": " + bits(hitSize) + ", \"maxHealth\": " + bits(maxHealth) + ", \"damage\": " + bits(damage) + ", \"rulesDamage\": " + bits(rulesDamage) + ", \"hittable\": " + base.hittable + ", \"building\": " + building
                + ",\n\"log\": " + text + "}");
        }
        Vars.state.rules.unitDamageMultiplier = 1f;
        return "{\"ticks\": 60, \"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    static String rect(Rect r){
        return "[" + bits(r.x) + "," + bits(r.y) + "," + bits(r.width) + "," + bits(r.height) + "]";
    }

    static String plans(){
        List<String> out = new ArrayList<>();
        Rand rand = new Rand(seed + 5);
        for(Block block : Vars.content.blocks()){
            if(block.id % 5 != 0) continue;
            int x = rand.random(-40, 600), y = rand.random(-40, 600), rotation = rand.random(3);
            BuildPlan plan = new BuildPlan(x, y, rotation, block, rand.random(1) == 0 ? new Point2(x, -y) : null);
            plan.progress = rand.random(1f);
            plan.stuck = true;
            BuildPlan copy = plan.copy();
            copy.pointConfig(p -> p.set(-p.y, p.x));
            out.add("{\"in\": [" + x + "," + y + "," + rotation + "," + (plan.config != null) + "," + bits(plan.progress) + "], \"block\": " + quote(block.name)
                + ", \"rotation\": " + plan.rotation + ", \"draw\": [" + bits(plan.drawx()) + "," + bits(plan.drawy()) + "," + bits(plan.dst(3f, 4f)) + "], \"bounds\": " + rect(plan.bounds(new Rect()))
                + ", \"hitbox\": " + rect(hitbox(plan)) + ", \"text\": " + quote(plan.toString()) + ", \"copy\": " + quote(copy.toString()) + ", \"stuck\": " + copy.stuck + "}");
        }
        BuildPlan empty = new BuildPlan();
        empty.x = 11;
        empty.y = -2;
        return "{\"plans\": [\n" + String.join(",\n", out) + "\n],\n\"empty\": {\"draw\": [" + bits(empty.drawx()) + "," + bits(empty.drawy()) + "], \"hitbox\": " + rect(hitbox(empty)) + ", \"text\": " + quote(empty.toString()) + "}}\n";
    }

    static Rect hitbox(BuildPlan plan){
        Rect out = new Rect();
        plan.hitbox(out);
        return out;
    }

    // More of what a row's first value says, for the abilities.
    static final int DAMAGE = 11, STATE = 12, RAND = 13, BUILD = 14, SPAWN = 15, EVENT = 16, LIGHTNING = 17, SUPPRESS = 18, PUDDLE = 19;

    static class AbilityUnit extends UnitEntity implements Target{
        final int index;
        boolean missile, targetable = true, fog;
        AbilityUnit(int index){ this.index = index; }

        @Override public int index(){ return index; }
        @Override public boolean isMissile(){ return missile; }
        @Override public boolean targetable(Team targeter){ return targetable; }
        @Override public boolean inFogTo(Team viewer){ return fog; }
        @Override public EntityCollisions.SolidPred solidity(){ return null; }
        @Override public void add(){ log.row(EVENT, 1, index); }
        @Override public void remove(){ log.row(REMOVE, index); }
        @Override public void apply(StatusEffect effect, float duration){ log.row(APPLY, index, effect.id, duration); }
        @Override public void damage(float amount){ log.row(DAMAGE, index, amount); health -= amount; }
        @Override public void heal(float amount){
            log.row(HEAL, index, amount);
            health += amount;
            clampHealth();
        }
    }

    static class AbilityBuilding extends Building implements Target{
        final int index;
        AbilityBuilding(int index){ this.index = index; }

        @Override public int index(){ return index; }
        @Override public float hitSize(){ return block.size * 8f; }
        @Override public void damage(Team source, float amount){ log.row(DAMAGE, index, source.id, amount); health -= amount; }
        @Override public void heal(float amount){ log.row(HEAL, index, amount); health += amount; clampHealth(); }
        @Override public void applyHealSuppression(float amount, Color color){ log.row(SUPPRESS, index, amount, color.rgba8888()); }
    }

    static class AbilityBullet extends Bullet{
        final int index;
        AbilityBullet(int index){ this.index = index; }
        @Override public void remove(){ log.row(REMOVE, 200 + index); }
    }

    /** What Lightning makes its bullets of: the first is logged, the others, which its own search moves, are counted. */
    static class LightningType extends BulletType{
        static int count;
        @Override
        public Bullet create(Entityc owner, Entityc shooter, Team team, float x, float y, float angle, float damage, float velocityScl, float lifetimeScl, Object data, Mover mover, float aimX, float aimY, Teamc target){
            if(count++ == 0) log.row(LIGHTNING, x, y, angle, damage, team.id);
            return null;
        }
    }

    /** What the abilities that make units make: ones built ahead, since a new unit draws from Mathf.rand. */
    static class SpawnType extends UnitType{
        final AbilityUnit[] ready = new AbilityUnit[16];
        int made;

        SpawnType(){
            super("rodustry-spawned");
            for(int i = 0; i < ready.length; i++) ready[i] = new AbilityUnit(50 + i);
        }

        @Override
        public Unit create(Team team){
            log.row(SPAWN, made, team.id);
            return ready[made++];
        }

        @Override
        public Unit spawn(Team team, float x, float y){
            log.row(SPAWN, made, team.id, x, y);
            return ready[made++];
        }
    }

    static final int WORLD = 60, UNITS = 9, BUILDS = 5, WALLS = 6, BULLETS = 8;
    static final String[] unitTypes = {"dagger", "mace", "tecta", "flare"};
    static final String[] effectFields = {"healEffect", "activeEffect", "applyEffect", "damageEffect", "hitEffect", "spawnEffect", "slurpEffect", "shootEffect", "pushEffect", "effect"};
    static final String[] stateFields = {"timer", "data", "alpha", "widthScale", "radiusScale", "wasBroken", "healTimer", "downTimer", "healthMissing",
        "sumMaxHealth", "sumTypeMult", "healthChange", "hasHealed", "healNow", "applied", "curStroke", "anyNearby", "counter", "side", "warmup"};

    static @Nullable Field field(Object on, String name){
        for(Class<?> c = on.getClass(); c != Object.class; c = c.getSuperclass()){
            try{
                Field f = c.getDeclaredField(name);
                f.setAccessible(true);
                return f;
            }catch(NoSuchFieldException e){
                // the superclass's, then
            }
        }
        return null;
    }

    /** Sets a static final field, for the effects upstream names itself. */
    static void setStatic(Class<?> type, String name, Object value) throws Exception{
        Field unsafes = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafes.setAccessible(true);
        sun.misc.Unsafe unsafe = (sun.misc.Unsafe)unsafes.get(null);
        Field f = type.getField(name);
        unsafe.putObject(unsafe.staticFieldBase(f), unsafe.staticFieldOffset(f), value);
    }

    static final String[] abilityKinds = {"ForceField", "ShieldArc", "RepairField", "EnergyField", "ShieldRegenField", "StatusField", "SuppressionField",
        "UnitSpawn", "SpawnDeath", "LiquidRegen", "LiquidExplode", "MoveEffect", "MoveLightning", "Regen", "ArmorPlate"};
    static final int[] abilityCases = {20, 40, 40, 32, 8, 8, 14, 8, 8, 8, 10, 14, 14, 3, 3};

    static float half(Rand rand, float usual, float from, float to){
        return rand.random(1) == 0 ? usual : rand.random(from, to);
    }

    /** An ability with random fields, noted for the spec. */
    static Ability randomAbility(String kind, Rand rand, StringJoiner n) throws Exception{
        Ability a;
        if(kind.equals("ForceField")){
            a = new ForceFieldAbility(60f, 0.1f, 200f, 300f);
            set(n, a, "radius", rand.random(20f, 90f));
            set(n, a, "regen", rand.random(0.1f, 4f));
            set(n, a, "max", rand.random(5f, 150f));
            set(n, a, "cooldown", rand.random(1f, 40f));
            set(n, a, "sides", rand.random(3, 9));
            set(n, a, "rotation", rand.random(360f));
        }else if(kind.equals("ShieldArc")){
            a = new ShieldArcAbility();
            set(n, a, "radius", rand.random(20f, 70f));
            set(n, a, "regen", rand.random(0.1f, 8f));
            set(n, a, "max", rand.random(20f, 900f));
            set(n, a, "cooldown", rand.random(1f, 10f));
            set(n, a, "angle", rand.random(60f, 340f));
            set(n, a, "angleOffset", half(rand, 0f, -90f, 90f));
            set(n, a, "x", half(rand, 0f, -12f, 12f));
            set(n, a, "y", half(rand, 0f, -12f, 12f));
            set(n, a, "whenShooting", rand.random(1) == 0);
            set(n, a, "width", rand.random(3f, 16f));
            set(n, a, "chanceDeflect", rand.random(2) == 0 ? -1f : rand.random(0.2f, 1.1f));
            set(n, a, "reflectBuildingDamage", rand.random(2) == 0 ? -1f : rand.random(0.1f, 2f));
            set(n, a, "reflectVel", half(rand, 1f, -2f, 2f));
            set(n, a, "reflectTime", rand.random(1f));
            set(n, a, "missileUnitMultiplier", rand.random(3) == 0 ? -1f : rand.random(0.01f, 2f));
            set(n, a, "pushUnits", rand.random(4) != 0);
            set(n, a, "pushDiffLayer", rand.random(1) == 0);
        }else if(kind.equals("RepairField")){
            a = new RepairFieldAbility();
            set(n, a, "amount", rand.random(1f, 30f));
            set(n, a, "reload", rand.random(1f, 12f));
            set(n, a, "range", rand.random(3) == 0 ? rand.random(1f, 20f) : rand.random(30f, 160f));
            set(n, a, "healPercent", half(rand, 0f, 1f, 12f));
            set(n, a, "parentizeEffects", rand.random(1) == 0);
            set(n, a, "sameTypeHealMult", half(rand, 1f, 0.2f, 1.5f));
            set(n, a, "maxTargets", rand.random(1) == 0 ? -1 : rand.random(0, 4));
            set(n, a, "smartHeal", rand.random(3) != 0);
            set(n, a, "smartHealPercent", half(rand, 0f, 0.05f, 0.5f));
            set(n, a, "smartHealStrength", rand.random(0.5f, 12f));
            set(n, a, "smartDowntime", rand.random(2f, 60f));
            set(n, a, "smartInterval", rand.random(0.5f, 8f));
            set(n, a, "randDesync", half(rand, -1f, 0.1f, 1f));
        }else if(kind.equals("EnergyField")){
            a = new EnergyFieldAbility(1f, 1f, 1f);
            set(n, a, "damage", rand.random(1f, 50f));
            set(n, a, "reload", rand.random(1f, 7f));
            set(n, a, "range", rand.random(3) == 0 ? rand.random(1f, 20f) : rand.random(40f, 160f));
            set(n, a, "statusDuration", rand.random(1f, 400f));
            set(n, a, "x", half(rand, 0f, -12f, 12f));
            set(n, a, "y", half(rand, 0f, -12f, 12f));
            set(n, a, "targetGround", rand.random(3) != 0);
            set(n, a, "targetAir", rand.random(3) != 0);
            set(n, a, "hitBuildings", rand.random(4) != 0);
            set(n, a, "hitUnits", rand.random(4) != 0);
            set(n, a, "maxTargets", rand.random(1) == 0 ? 25 : rand.random(1, 5));
            set(n, a, "healPercent", rand.random(1f, 20f));
            set(n, a, "sameTypeHealMult", half(rand, 1f, 0.2f, 1.5f));
        }else if(kind.equals("ShieldRegenField")){
            a = new ShieldRegenFieldAbility(1f, 1f, 1f, 1f);
            set(n, a, "amount", rand.random(1f, 40f));
            set(n, a, "max", rand.random(20f, 100f));
            set(n, a, "reload", rand.random(1f, 12f));
            set(n, a, "range", rand.random(20f, 160f));
            set(n, a, "parentizeEffects", rand.random(1) == 0);
        }else if(kind.equals("StatusField")){
            StatusFieldAbility s = new StatusFieldAbility(StatusEffects.overclock, 1f, 1f, 1f);
            a = s;
            set(n, a, "duration", rand.random(1f, 400f));
            set(n, a, "reload", rand.random(1f, 12f));
            set(n, a, "range", rand.random(20f, 160f));
            set(n, a, "onShoot", rand.random(1) == 0);
            set(n, a, "effectX", half(rand, 0f, -12f, 12f));
            set(n, a, "effectY", half(rand, 0f, -12f, 12f));
            set(n, a, "parentizeEffects", rand.random(1) == 0);
            set(n, a, "effectSizeParam", rand.random(1) == 0);
        }else if(kind.equals("SuppressionField")){
            a = new SuppressionFieldAbility();
            set(n, a, "reload", rand.random(1f, 90f));
            set(n, a, "maxDelay", rand.random(1f, 12f));
            set(n, a, "range", rand.random(20f, 120f));
            set(n, a, "x", half(rand, 0f, -40f, 40f));
            set(n, a, "y", half(rand, 0f, -40f, 40f));
            set(n, a, "active", rand.random(6) != 0);
        }else if(kind.equals("UnitSpawn")){
            a = new UnitSpawnAbility();
            set(n, a, "spawnTime", rand.random(3f, 20f));
            set(n, a, "spawnX", rand.range(30f));
            set(n, a, "spawnY", rand.range(30f));
            set(n, a, "parentizeEffects", rand.random(1) == 0);
        }else if(kind.equals("SpawnDeath")){
            a = new SpawnDeathAbility();
            set(n, a, "amount", rand.random(0, 4));
            set(n, a, "randAmount", rand.random(0, 3));
            set(n, a, "spread", rand.random(1f, 30f));
            set(n, a, "faceOutwards", rand.random(1) == 0);
        }else if(kind.equals("LiquidRegen")){
            a = new LiquidRegenAbility();
            ((LiquidRegenAbility)a).liquid = Liquids.water;
            set(n, a, "slurpSpeed", rand.random(1f, 20f));
            set(n, a, "regenPerSlurp", rand.random(0.1f, 2f));
            set(n, a, "slurpEffectChance", rand.random(0.1f, 0.8f));
        }else if(kind.equals("LiquidExplode")){
            a = new LiquidExplodeAbility();
            set(n, a, "amount", half(rand, 120f, 1f, 14f));
            set(n, a, "radAmountScale", rand.random(0.5f, 5f));
            set(n, a, "radScale", rand.random(0.4f, 1.8f));
            set(n, a, "noiseMag", rand.random(4f, 20f));
            set(n, a, "noiseScl", rand.random(1f, 9f));
        }else if(kind.equals("MoveEffect")){
            a = new MoveEffectAbility();
            set(n, a, "minVelocity", rand.random(0.02f, 1.5f));
            set(n, a, "interval", rand.random(1f, 12f));
            set(n, a, "chance", half(rand, 0f, 0.05f, 0.5f));
            set(n, a, "amount", rand.random(1, 3));
            set(n, a, "x", rand.range(12f));
            set(n, a, "y", rand.range(12f));
            set(n, a, "rotation", rand.range(180f));
            set(n, a, "rangeX", half(rand, 0f, 1f, 9f));
            set(n, a, "rangeY", half(rand, 0f, 1f, 9f));
            set(n, a, "rangeLengthMin", rand.random(3f));
            set(n, a, "rangeLengthMax", half(rand, 0f, 4f, 9f));
            set(n, a, "rotateEffect", rand.random(1) == 0);
            set(n, a, "effectParam", rand.random(9f));
            set(n, a, "teamColor", rand.random(1) == 0);
            set(n, a, "parentizeEffects", rand.random(1) == 0);
        }else if(kind.equals("MoveLightning")){
            a = new MoveLightningAbility(1f, 1, 1f, 1f, 1f, 1f, Color.valueOf("a9d8ff"));
            set(n, a, "damage", rand.random(1f, 50f));
            set(n, a, "chance", rand.random(0.1f, 1.5f));
            set(n, a, "length", rand.random(1) == 0 ? rand.random(0, 2) : rand.random(3, 14));
            set(n, a, "minSpeed", rand.random(0.1f, 1f));
            set(n, a, "maxSpeed", rand.random(1.2f, 4f));
            set(n, a, "x", rand.range(12f));
            set(n, a, "y", rand.range(12f));
            set(n, a, "alternate", rand.random(1) == 0);
            set(n, a, "bulletAngle", rand.range(90f));
            set(n, a, "bulletSpread", half(rand, 0f, 1f, 30f));
            set(n, a, "parentizeEffects", rand.random(1) == 0);
        }else if(kind.equals("Regen")){
            a = new RegenAbility();
            set(n, a, "percentAmount", rand.random(2f));
            set(n, a, "amount", rand.random(5f));
        }else{
            a = new ArmorPlateAbility();
            set(n, a, "healthMultiplier", rand.random(2f));
        }
        return a;
    }

    static String abilities() throws Exception{
        Vars.world.resize(WORLD, WORLD);
        Vars.world.tiles.fill();
        Groups.resize(-Vars.finalWorldBounds, -Vars.finalWorldBounds, WORLD * 8 + Vars.finalWorldBounds * 2, WORLD * 8 + Vars.finalWorldBounds * 2);
        setStatic(Fx.class, "absorb", new ProbeEffect(20));
        setStatic(Fx.class, "shieldBreak", new ProbeEffect(21));
        setStatic(Fx.class, "arcShieldBreak", new ProbeEffect(22));
        setStatic(Fx.class, "healBlockFull", new ProbeEffect(23));
        setStatic(Fx.class, "lightning", new Effect(){
            @Override public void create(float x, float y, float rotation, Color color, Object data){ log.row(LIGHTNING, color.rgba8888()); }
        });
        // a group finds nothing in its tree while it is empty, and the probes are only in the tree
        Bullet resident = new Bullet(){};
        Groups.bullet.add(resident);
        Bullets.damageLightning = new LightningType();
        SpawnType spawned = new SpawnType();
        Events.on(EventType.UnitCreateEvent.class, e -> log.row(EVENT, 0, ((Target)e.unit).index(), e.spawner == null, e.spawnerUnit == owner));

        List<String> cases = new ArrayList<>();
        Rand rand = new Rand(seed + 9);
        int count = 0;
        for(int k = 0; k < abilityKinds.length; k++){
            for(int i = 0; i < abilityCases[k]; i++){
                StringJoiner note = new StringJoiner(", ", "{", "}");
                Ability ability = randomAbility(abilityKinds[k], rand, note);
                cases.add("{\"kind\": " + quote(abilityKinds[k]) + ", \"seed\": " + (seed + count) + ", \"ability\": " + note
                    + ", \"log\": " + runAbility(seed + count++, ability, spawned) + "}");
            }
        }
        // every unit type's own, by its index
        for(UnitType type : Vars.content.units()){
            for(int i = 0; i < type.abilities.size; i++){
                cases.add("{\"unit\": " + quote(type.name) + ", \"index\": " + i + ", \"seed\": " + (seed + count)
                    + ", \"log\": " + runAbility(seed + count++, type.abilities.get(i).copy(), spawned) + "}");
            }
        }
        Groups.bullet.remove(resident);
        return "{\"ticks\": 40, \"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    static String runAbility(int caseSeed, Ability ability, SpawnType spawned) throws Exception{
        Rand rand = new Rand(caseSeed);
        Time.clear();
        log = new Log(64);
        for(int i = 0; i < effectFields.length; i++){
            Field f = field(ability, effectFields[i]);
            if(f != null && Effect.class.isAssignableFrom(f.getType())) f.set(ability, new ProbeEffect(i + 1));
        }
        if(ability instanceof UnitSpawnAbility a) a.unit = spawned;
        if(ability instanceof SpawnDeathAbility a) a.unit = spawned;
        if(ability instanceof MoveLightningAbility a) a.bullet = rand.random(2) == 0 ? null : ProbeBulletType.of(new BulletType(1f, 1f), 10f);
        if(ability instanceof ShieldArcAbility a) a.color = rand.random(1) == 0 ? null : Color.valueOf("12ab34");

        Rules rules = Vars.state.rules;
        rules.unitHealthMultiplier = half(rand, 1f, 0.5f, 2f);
        rules.unitDamageMultiplier = half(rand, 1f, 0.5f, 2f);
        rules.unitBuildSpeedMultiplier = half(rand, 1f, 0.5f, 2f);
        rules.coreCapture = rand.random(1) == 0;
        rules.unitCap = 0;
        rules.unitCapVariable = false;

        Rect bounds = Vars.world.getQuadBounds(new Rect());
        Team[] teams = {Team.sharded, Team.crux, Team.derelict};
        Vars.state.teams.present.clear();
        Seq<Team> active = new Seq<>(Team.class);
        for(Team team : teams){
            Vars.state.teams.present.add(team.data());
            team.data().unitTree = new QuadTree<>(bounds);
            team.data().buildingTree = new QuadTree<>(bounds);
            active.add(team);
        }
        field(Vars.indexer, "activeTeams").set(Vars.indexer, active);

        AbilityUnit[] units = new AbilityUnit[UNITS];
        for(int i = 0; i < UNITS; i++){
            units[i] = new AbilityUnit(i);
            units[i].type = Vars.content.unit(unitTypes[rand.random(unitTypes.length - 1)]);
            units[i].hitSize = rand.random(4f, 40f);
            units[i].maxHealth = rand.random(50f, 400f);
            units[i].health = units[i].maxHealth * rand.random(0.1f, 1f);
            units[i].team = i == 0 ? Team.sharded : teams[Math.min(rand.random(4) / 2, 2)];
            units[i].shield = rand.random(1) == 0 ? 0f : rand.random(80f);
        }
        AbilityUnit unit = units[0];
        owner = unit;
        Block[] blocks = {Blocks.duo, Blocks.router, Blocks.worldProcessor, Blocks.scrapWallLarge, Blocks.shockMine};
        AbilityBuilding[] builds = new AbilityBuilding[BUILDS + WALLS];
        for(int i = 0; i < builds.length; i++){
            AbilityBuilding b = builds[i] = new AbilityBuilding(20 + i);
            b.block = i >= BUILDS ? Blocks.plastaniumWall : blocks[rand.random(blocks.length - 1)];
            b.team = teams[Math.min(rand.random(4) / 2, 2)];
            b.maxHealth = rand.random(50f, 400f);
            b.health = rand.random(2) == 0 ? b.maxHealth : b.maxHealth * rand.random(0.1f, 1f);
            int tx = 30 + rand.random(-9, 9), ty = 30 + rand.random(-9, 9);
            b.set(tx * 8f, ty * 8f);
            // the walls stand in the world, where lightning meets them, and the rest only in the tree
            if(i >= BUILDS && ability instanceof EnergyFieldAbility) Vars.world.tile(tx, ty).build = b;
            b.team.data().buildingTree.insert(b);
        }
        BulletType[] bulletTypes = new BulletType[3];
        for(int i = 0; i < bulletTypes.length; i++){
            bulletTypes[i] = new BulletType(1f, 1f);
            bulletTypes[i].absorbable = i != 1;
            bulletTypes[i].reflectable = i != 2;
            bulletTypes[i].shieldDamageMultiplier = half(rand, 1f, 0.2f, 2f);
        }
        Liquid[] liquids = {Liquids.water, Liquids.oil};
        if(ability instanceof LiquidRegenAbility){
            for(int x = 22; x < 38; x++) for(int y = 22; y < 38; y++){
                if(rand.random(2) == 0) continue;
                Puddle p = Puddle.create();
                p.liquid = liquids[rand.random(3) / 3];
                p.amount = rand.random(70f);
                Vars.world.tiles.setPuddle(Vars.world.packArray(x, y), p);
            }
        }
        float[] amounts = new float[WORLD * WORLD];
        for(int i = 0; i < amounts.length; i++) if(Vars.world.tiles.getPuddle(i) != null) amounts[i] = Vars.world.tiles.getPuddle(i).amount;

        if(ability instanceof MoveEffectAbility && rand.random(7) != 0){
            Vars.headless = false;
            Vars.player = Player.create();
        }
        // after making the units, whose fields draw from Mathf.rand
        Mathf.rand.setSeed(caseSeed + 1);
        ability.created(unit);
        for(int tick = 0; tick < 40; tick++){
            float delta = deltas[rand.random(deltas.length - 1)];
            Time.setDeltaProvider(() -> delta);
            Time.update();
            for(int i = 0; i < UNITS; i++){
                AbilityUnit u = units[i];
                boolean close = rand.random(1) == 0;
                u.set(240f + rand.range(i == 0 ? 12f : close ? 50f : 140f), 240f + rand.range(i == 0 ? 12f : close ? 50f : 140f));
                u.rotation = rand.random(360f);
                u.vel.set(rand.range(3f), rand.range(3f));
                u.deltaX = rand.range(20f);
                u.deltaY = rand.range(20f);
                u.elevation = rand.random(1);
                u.missile = rand.random(4) == 0;
                u.targetable = rand.random(5) != 0;
                if(rand.random(5) == 0) u.health = u.maxHealth * rand.random(0.02f, 1f);
            }
            unit.isShooting = rand.random(3) != 0;
            unit.fog = rand.random(5) == 0;
            unit.damageMultiplier = half(rand, 1f, 0.5f, 2f);
            unit.healthMultiplier = 1f;
            for(Team team : teams) team.data().unitTree.clear();
            for(AbilityUnit u : units) u.team.data().unitTree.insert(u);
            Groups.bullet.tree().clear();
            AbilityBullet[] bullets = new AbilityBullet[BULLETS];
            for(int i = 0; i < BULLETS; i++){
                AbilityBullet b = bullets[i] = new AbilityBullet(i);
                b.type = bulletTypes[rand.random(bulletTypes.length - 1)];
                b.team = rand.random(4) == 0 ? Team.sharded : Team.crux;
                b.set(unit.x + rand.range(80f), unit.y + rand.range(80f));
                b.vel.set(rand.random(7) == 0 ? 0f : rand.range(6f), 0f);
                b.vel.y = b.vel.x == 0f ? 0f : rand.range(6f);
                b.deltaX = rand.range(20f);
                b.deltaY = rand.range(20f);
                b.damage = rand.random(1f, 40f);
                b.lifetime = rand.random(10f, 90f);
                b.time = rand.random(9f);
                b.hitSize = 4f;
                Groups.bullet.tree().insert(b);
            }
            spawned.made = 0;
            spawned.useUnitCap = rand.random(3) == 0;
            LightningType.count = 0;

            ability.update(unit);
            // these only act on a death
            if(ability instanceof SpawnDeathAbility || ability instanceof LiquidExplodeAbility ? tick % 8 == 7 : tick == 39) ability.death(unit);

            for(int i = 0; i < stateFields.length; i++){
                Field f = field(ability, stateFields[i]);
                if(f != null) log.row(STATE, i, f.get(ability));
            }
            if(LightningType.count > 0) log.row(LIGHTNING, LightningType.count);
            for(int i = 0; i < spawned.made; i++) log.row(SPAWN, i, spawned.ready[i].x, spawned.ready[i].y, spawned.ready[i].rotation);
            for(AbilityUnit u : units) log.row(UNIT, u.index, u.x, u.y, u.vel.x, u.vel.y, u.health, u.shield, u.shieldAlpha);
            log.row(UNIT, unit.healthMultiplier);
            for(AbilityBuilding b : builds) log.row(BUILD, b.index, b.health);
            for(AbilityBullet b : bullets){
                log.row(BULLET, b.x, b.y, b.vel.x, b.vel.y, b.time, b.team.id, b.owner == unit, b.buildingDamageMultiplier, b.absorbed);
            }
            for(int i = 0; i < amounts.length; i++){
                Puddle p = Vars.world.tiles.getPuddle(i);
                float amount = p == null ? 0f : p.amount;
                if(amount != amounts[i]) log.row(PUDDLE, i, p.liquid.id, amount);
                if(ability instanceof LiquidExplodeAbility) Vars.world.tiles.setPuddle(i, null);
                else amounts[i] = amount;
            }
            log.row(RAND, (int)Mathf.rand.getState(0), (int)Mathf.rand.getState(1));
        }
        log.row(DRAWS, Mathf.rand.nextInt());
        Vars.headless = true;
        Vars.player = null;
        for(int i = 0; i < amounts.length; i++){
            Vars.world.tiles.setPuddle(i, null);
            Vars.world.tiles.geti(i).build = null;
        }
        rules.unitHealthMultiplier = rules.unitDamageMultiplier = rules.unitBuildSpeedMultiplier = 1f;
        Time.clear();
        return log.json();
    }

    static final int WEATHER = 20, ENTRY = 21, WEATHER_TICKS = 90;

    /** Weather that starts, overlaps, blows and affects units, fades, ends and is removed, by upstream's own Groups.update. */
    static String weather() throws Exception{
        Groups.resize(-Vars.finalWorldBounds, -Vars.finalWorldBounds, WORLD * 8 + Vars.finalWorldBounds * 2, WORLD * 8 + Vars.finalWorldBounds * 2);
        // what the lightning and the liquids of the abilities left
        Groups.clear();
        Groups.updatePooling();
        Weather plain = new Weather("rodustry-plain");
        ParticleWeather gust = new ParticleWeather("rodustry-gust"), breeze = new ParticleWeather("rodustry-breeze");
        Seq<Weather> all = Seq.with(plain, gust, breeze, Weathers.rain, Weathers.snow, Weathers.sandstorm, Weathers.sporestorm, Weathers.fog, Weathers.suspendParticles);
        StatusEffect[] effects = {StatusEffects.none, StatusEffects.wet, StatusEffects.sporeSlowed, StatusEffects.burning};
        AbilityUnit[] units = new AbilityUnit[UNITS];
        for(int i = 0; i < UNITS; i++){
            units[i] = new AbilityUnit(i);
            units[i].type = UnitTypes.dagger;
            Groups.unit.add(units[i]);
        }
        List<String> cases = new ArrayList<>();
        for(int c = 0; c < 60; c++){
            Rand rand = new Rand(seed + c);
            log = new Log(64);
            Time.clear();
            // create makes the pool on its first call, and the pool exists after it
            WeatherState.create();
            Pools.get(WeatherState.class, () -> null).clear();
            for(int i = 0; i < 3; i++){
                Weather w = all.get(i);
                w.duration = rand.random(200f, 500f);
                w.status = effects[rand.random(effects.length - 1)];
                w.statusDuration = rand.random(1f, 60f);
                w.statusAir = rand.random(1) == 0;
                w.statusGround = rand.random(2) != 0;
                if(w instanceof ParticleWeather p) p.force = rand.random(3) == 0 ? rand.random(0.002f) : rand.random(20f);
            }
            for(AbilityUnit u : units){
                u.hitSize = rand.random(4f, 40f);
                u.set(rand.random(480f), rand.random(480f));
                u.vel.setZero();
                u.elevation = rand.random(1);
            }
            Mathf.rand.setSeed(seed + c + 1);
            for(int tick = 0; tick < WEATHER_TICKS; tick++){
                float delta = deltas[rand.random(deltas.length - 1)];
                Time.setDeltaProvider(() -> delta);
                Time.update();
                Weather w = all.get(rand.random(1) == 0 ? rand.random(2) : rand.random(all.size - 1));
                int action = rand.random(9);
                float intensity = rand.random(-0.2f, 1.3f), duration = rand.random(1) == 0 ? rand.random(1f, 60f) : rand.random(230f, 330f);
                float windX = rand.range(1f), windY = rand.range(1f);
                if(action == 0){
                    created(w.create());
                }else if(action == 1){
                    created(w.create(intensity));
                }else if(action == 2){
                    created(w.create(intensity, duration));
                }else if(action == 3){
                    Weather.createWeather(w, intensity, duration, windX, windY);
                }else if(action == 4){
                    w.remove();
                }

                Groups.update();

                log.row(WEATHER, Groups.weather.size(), Groups.all.size(), Groups.sync.size(), Groups.draw.size());
                for(int i = 0; i < all.size; i++){
                    WeatherState found = all.get(i).instance();
                    log.row(WEATHER, i, all.get(i).isActive(), found == null ? 0f : found.life);
                }
                for(WeatherState state : Groups.weather){
                    log.row(STATE, all.indexOf(state.weather), state.intensity, state.opacity, state.life, state.effectTimer, state.windVector.x, state.windVector.y);
                }
                for(AbilityUnit u : units) log.row(UNIT, u.index, u.vel.x, u.vel.y);
                log.row(RAND, (int)Mathf.rand.getState(0), (int)Mathf.rand.getState(1));
            }
            while(Groups.weather.size() > 0) Groups.weather.index(0).remove();
            Groups.updatePooling();
            log.row(WEATHER, Groups.all.size(), Groups.sync.size(), Groups.draw.size());
            log.row(DRAWS, Mathf.rand.nextInt());
            cases.add("{\"seed\": " + (seed + c) + ", \"log\": " + log.json() + "}");
        }
        for(AbilityUnit u : units) Groups.unit.remove(u);

        log = new Log(1);
        Mathf.rand.setSeed(seed);
        for(Weather w : all){
            entry(new Weather.WeatherEntry(w));
            entry(new Weather.WeatherEntry(w, 0.3f, 7.7f, 2.1f, 9f));
        }
        entry(new Weather.WeatherEntry());
        Time.clear();
        return "{\"ticks\": " + WEATHER_TICKS + ", \"cases\": [\n" + String.join(",\n", cases) + "\n],\n\"durations\": ["
            + bits(plain.duration) + "," + bits(gust.duration) + "," + bits(breeze.duration) + "], \"entries\": " + log.json() + "}\n";
    }

    /** A state as it is made, before anything updates it. */
    static void created(WeatherState state){
        log.row(CREATE, state.weather.id, state.intensity, state.opacity, state.life, state.effectTimer, state.windVector.x, state.windVector.y, state.isAdded());
    }

    static void entry(Weather.WeatherEntry e){
        log.row(ENTRY, e.weather.id, e.minFrequency, e.maxFrequency, e.minDuration, e.maxDuration, e.cooldown, e.intensity, e.always);
    }

    static final int MOUNT_STEPS = 60;

    /** A unit's own use of its mounts, for every unit type with weapons: making, aiming, controlling and removing them. */
    static String mounts() throws Exception{
        List<String> cases = new ArrayList<>();
        int count = 0;
        for(UnitType type : Vars.content.units()){
            if(type.weapons.isEmpty()) continue;
            int caseSeed = seed + count++;
            Rand rand = new Rand(caseSeed);
            log = new Log(32);
            UnitEntity u = new UnitEntity(){};
            UnitEntity other = new UnitEntity(){};
            u.type = type;
            u.team = Team.sharded;
            u.controller(new NoAI());
            u.setupWeapons(type);
            log.row(CREATE, u.mounts.length);
            for(int i = 0; i < u.mounts.length; i++) log.row(CREATE, u.mounts[i].weapon == type.weapons.get(i), u.mounts[i] instanceof mindustry.type.weapons.RepairBeamWeapon.HealBeamMount);
            for(int step = 0; step < MOUNT_STEPS; step++){
                if(rand.random(2) == 0) u.set(rand.random(400f), rand.random(400f));
                for(WeaponMount mount : u.mounts){
                    if(rand.random(2) == 0) mount.target = other;
                    if(rand.random(2) == 0){
                        mount.bullet = new ProbeBullet();
                        mount.bullet.owner = rand.random(2) == 0 ? other : u;
                        // a short one, less 10, is a float only once it is rounded
                        mount.bullet.lifetime = rand.random(1f, rand.random(1) == 0 ? 4f : 90f);
                    }
                }
                // on the unit, inside its least distance or anywhere
                float reach = rand.random(4) == 0 ? 0f : rand.random(1) == 0 ? 6f : 300f;
                float x = u.x + rand.range(reach), y = u.y + rand.range(reach), rotation = rand.random(360f);
                boolean first = rand.random(1) == 0, second = rand.random(1) == 0;
                List<Bullet> bullets = new ArrayList<>();
                for(WeaponMount mount : u.mounts) bullets.add(mount.bullet);
                switch(rand.random(8)){
                    case 0 -> u.aim(x, y);
                    case 1 -> u.aim(x, y, first);
                    case 2 -> u.aim(new Vec2(x, y));
                    case 3 -> u.controlWeapons(first);
                    case 4 -> u.controlWeapons(first, second);
                    case 5 -> u.setWeaponRotation(rotation);
                    case 6 -> u.disarmed = first;
                    default -> {
                        field(u, "added").set(u, true);
                        u.remove();
                    }
                }
                log.row(UNIT, u.x, u.y, u.aimX, u.aimY, u.isRotate(), u.isShooting, u.canShoot());
                for(int i = 0; i < u.mounts.length; i++){
                    WeaponMount m = u.mounts[i];
                    log.row(MOUNT, m.rotation, m.rotate, m.shoot, m.aimX, m.aimY, m.target != null, m.bullet != null, bullets.get(i) == null ? 0f : bullets.get(i).time);
                }
            }
            log.row(DRAWS, rand.nextInt());
            cases.add("{\"unit\": " + quote(type.name) + ", \"seed\": " + caseSeed + ", \"log\": " + log.json() + "}");
        }
        return "{\"steps\": " + MOUNT_STEPS + ", \"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    // Controllers a unit type gives, in the order a log numbers them.
    static final List<Class<?>> CONTROLLERS = List.of(GroundAI.class, FlyingAI.class, CommandAI.class, SuicideAI.class, DefenderAI.class,
        BuilderAI.class, FlyingFollowAI.class, HugAI.class, CargoAI.class, AssemblerAI.class, NoAI.class, MissileAI.class);
    static final String[] UNIT_CLASSES = {"UnitEntity", "MechUnit", "LegsUnit", "UnitWaterMove", "PayloadUnit", "TimedKillUnit", "TankUnit",
        "ElevationMoveUnit", "BuildingTetherPayloadUnit", "CrawlUnit", "BlockUnitUnit", "TargetDummyUnit", "MechUnitLegacyNova", "PayloadUnitLegacyQuad"};
    static final int CONTROLLER = 21, STANCE = 22, REQUIRE = 23, SENSE = 24, PATH = 25, QUERY = 26, CHILD = 27, TYPE = 28;
    static final int[] TEAMS = {0, 1, 2, 5, 100};
    static final int CREATE_ROUNDS = 10, STANCE_ROUNDS = 8, PATHS = 300, QUERIES = 200, SEGMENTED = 120, MADE = 160;

    /** A unit in segments, which no unit type of the base game is. It logs the segments it is given. */
    static class SegmentUnit extends UnitEntity implements Segmentc{
        static int made;
        final int index = made++;
        @Override public void addChild(Unit other){ log.row(CHILD, index, other instanceof SegmentUnit s ? s.index : -1); }
        @Override public Segmentc childSegment(){ return null; }
        @Override public Segmentc headSegment(){ return null; }
        @Override public Segmentc parentSegment(){ return null; }
        @Override public boolean isHead(){ return true; }
        @Override public int parentId(){ return -1; }
        @Override public int segmentIndex(){ return 0; }
        @Override public void checkParent(){}
        @Override public void childSegment(Segmentc s){}
        @Override public void headSegment(Segmentc s){}
        @Override public void parentId(int id){}
        @Override public void parentSegment(Segmentc s){}
        @Override public void segmentIndex(int i){}
        @Override public void updateSegment(Segmentc head, Segmentc parent, int index){}
    }

    /** Units whose class id isn't registered, and is registered for a class with another. */
    static class UnlistedUnit extends UnitEntity{ @Override public int classId(){ return 200; } }
    static class MislistedUnit extends UnitEntity{ @Override public int classId(){ return 201; } }

    static int typeId(@Nullable UnitType type){ return type == null ? -1 : type.id; }

    /** A unit a type made. */
    static void madeUnit(Unit u){
        log.row(UNIT, u.classId(), u.type.id, u.team.id, u.x, u.y, u.rotation, u.elevation, u.health, u.maxHealth, u.armor, u.drag, u.hitSize,
            u instanceof TimedKillc t ? t.lifetime() : -1f, u.shield, u.mounts.length, u.isAdded());
        for(Ability a : u.abilities) log.row(MOUNT, a.data);
        controller(u.controller(), u);
    }

    static void controller(UnitController c, Unit u){
        if(c == null) throw new IllegalStateException("no controller: " + u);
        int kind = -1;
        for(int i = 0; i < CONTROLLERS.size(); i++) if(c.getClass() == CONTROLLERS.get(i)) kind = i;
        if(kind == -1) throw new IllegalStateException("a controller no list has: " + c.getClass());
        UnitCommand command = c instanceof CommandAI ai ? ai.command : null;
        log.row(CONTROLLER, kind, c.unit() == u, command == null ? -1 : command.id);
        if(c instanceof BuilderAI b) log.row(CONTROLLER, b.alwaysFlee, b.fleeRange, b.onlyAssist);
    }

    static final int TARGET = 29, TARGETING = 160, TARGET_TICKS = 24, AROUND = 10;

    static class TargetBuilding extends AbilityBuilding{
        boolean valid, discovered;
        TargetBuilding(int index){ super(index); }
        @Override public boolean isValid(){ return valid; }
        @Override public boolean isDiscovered(Team viewer){ return discovered; }
    }

    /** What a weapon found: 0, or 1 + a unit's place among units, a building's 20 + its index or a bullet's 200. */
    static int found(Object t, Unit[] units){
        if(t == null) return 0;
        for(int i = 0; i < units.length; i++) if(t == units[i]) return 1 + i;
        return (t instanceof AbilityBullet b ? 200 : 20) + ((t instanceof AbilityBullet b ? b.index : ((Target)t).index()));
    }

    /** Weapons that find their own targets, among real units, and buildings and bullets that only their trees hold. */
    static String targeting() throws Exception{
        java.lang.reflect.Method find = Weapon.class.getDeclaredMethod("findTarget", Unit.class, float.class, float.class, float.class, boolean.class, boolean.class);
        java.lang.reflect.Method check = Weapon.class.getDeclaredMethod("checkTarget", Unit.class, Teamc.class, float.class, float.class, float.class);
        String[] names = {"auto", "defense", "defenseBullet", "repair"};
        String[] unitTypes = {"dagger", "flare", "mono", "nova", "zenith", "risso", "crawler", "quasar", "horizon", "stell"};
        Block[] blocks = {Blocks.duo, Blocks.conveyor, Blocks.router, Blocks.scrapWallLarge, Blocks.shockMine, Blocks.thoriumReactor};
        Team[] teams = {Team.sharded, Team.crux, Team.derelict, Team.malis};
        Rect bounds = new Rect(-500f, -500f, 1000f, 1000f);
        BlockIndexer indexer = Vars.indexer;
        List<String> cases = new ArrayList<>();
        for(int c = 0; c < TARGETING; c++){
            int caseSeed = seed + 5000 + c, kind = c % 4;
            Rand rand = new Rand(caseSeed);
            Groups.clear();
            Time.clear();
            Vars.state.rules = new Rules();
            Vars.state.teams = new Teams();
            Vars.state.rules.unitCap = 1000;
            Vars.indexer = new BlockIndexer();
            Seq<Team> active = new Seq<>(Team.class);
            for(Team team : teams){
                Vars.state.teams.present.add(team.data());
                team.data().unitTree = new QuadTree<>(bounds);
                team.data().buildingTree = new QuadTree<>(bounds);
                active.add(team);
            }
            field(Vars.indexer, "activeTeams").set(Vars.indexer, active);
            Bullet resident = new Bullet(){};
            Groups.bullet.add(resident);

            Mathf.rand.setSeed(caseSeed);
            Unit[] units = new Unit[AROUND];
            for(int i = 0; i < units.length; i++){
                units[i] = Vars.content.unit(unitTypes[rand.random(unitTypes.length - 1)]).create(teams[i == 0 ? 0 : rand.random(teams.length - 1)]);
                units[i].add();
            }
            Unit unit = units[0];
            owner = unit;
            // a missile's bullets are its shooter's
            if(rand.random(2) == 0){
                MissileAI ai = new MissileAI();
                ai.shooter = rand.random(3) == 0 ? unit : units[1];
                unit.controller(ai);
            }
            TargetBuilding[] builds = new TargetBuilding[AROUND];
            for(int i = 0; i < builds.length; i++){
                TargetBuilding b = builds[i] = new TargetBuilding(i);
                b.block = blocks[rand.random(blocks.length - 1)];
                b.team = teams[rand.random(teams.length - 1)];
                b.maxHealth = 100f;
                b.set(rand.random(-20, 20) * 8f, rand.random(-20, 20) * 8f);
                b.team.data().buildingTree.insert(b);
            }

            Weapon w = kind == 0 ? new Weapon() : kind == 1 ? new PointDefenseWeapon() : kind == 2 ? new PointDefenseBulletWeapon() : new RepairBeamWeapon();
            BulletType shot = new BulletType(rand.random(1f, 9f), rand.random(1f, 30f));
            ProbeBulletType b = ProbeBulletType.of(shot, 30f);
            b.range = rand.random(40f, 260f);
            b.keepVelocity = rand.random(1) == 0;
            b.collidesAir = rand.random(3) != 0;
            b.collidesGround = rand.random(3) != 0;
            w.bullet = b;
            w.ejectEffect = new ProbeEffect(5);
            if(w instanceof PointDefenseWeapon p) p.beamEffect = new ProbeEffect(6);
            if(w instanceof RepairBeamWeapon r){
                r.healEffect = new ProbeEffect(6);
                r.targetUnits = rand.random(3) != 0;
                r.targetBuildings = rand.random(3) != 0;
            }
            if(w instanceof PointDefenseBulletWeapon p) p.damageTargetWeight = rand.random(400f);
            w.autoTarget = true;
            w.controllable = false;
            w.rotate = true;
            w.predictTarget = rand.random(3) != 0;
            w.x = rand.range(12f);
            w.y = rand.range(12f);
            w.shootY = rand.range(30f);
            w.reload = rand.random(1f, 6f);
            w.rotateSpeed = 360f;
            w.shootCone = 60f;
            w.targetInterval = rand.random(1f, 6f);
            w.targetSwitchInterval = rand.random(1f, 6f);
            w.init();
            WeaponMount mount = w.mountType.get(w);
            unit.mounts = new WeaponMount[]{mount};
            boolean under = unit.type.targetUnderBlocks;
            log = new Log(24);
            for(int tick = 0; tick < TARGET_TICKS; tick++){
                float delta = deltas[rand.random(deltas.length - 1)];
                Time.setDeltaProvider(() -> delta);
                Time.update();
                for(Team team : teams) team.data().unitTree.clear();
                for(int i = 0; i < units.length; i++){
                    Unit u = units[i];
                    // some stand close enough to tie on what counts
                    u.set(rand.range(i == 0 ? 20f : 200f), rand.range(i == 0 ? 20f : 200f));
                    u.rotation = rand.random(360f);
                    u.elevation = rand.random(1);
                    u.deltaX = rand.range(8f);
                    u.deltaY = rand.range(8f);
                    u.health = rand.random(2) == 0 ? u.maxHealth : u.maxHealth * rand.random(0.1f, 1f);
                    u.dead = i != 0 && rand.random(6) == 0;
                    u.team.data().unitTree.insert(u);
                }
                for(TargetBuilding o : builds){
                    o.health = rand.random(1) == 0 ? 100f : rand.random(10f, 99f);
                    o.valid = rand.random(5) != 0;
                    o.discovered = rand.random(5) != 0;
                }
                Groups.bullet.tree().clear();
                AbilityBullet[] bullets = new AbilityBullet[AROUND];
                for(int i = 0; i < bullets.length; i++){
                    AbilityBullet o = bullets[i] = new AbilityBullet(i);
                    o.type = new BulletType(1f, 1f);
                    o.type.hittable = rand.random(4) != 0;
                    o.type.collidesAir = rand.random(2) != 0;
                    o.type.collidesTiles = rand.random(1) != 0;
                    o.team = teams[rand.random(teams.length - 1)];
                    o.damage = rand.random(1f, 80f);
                    o.hitSize = 4f;
                    o.set(rand.range(200f), rand.range(200f));
                    Groups.bullet.tree().insert(o);
                }
                unit.type.targetUnderBlocks = rand.random(1) == 0;

                float x = rand.range(100f), y = rand.range(100f), range = rand.random(20f, 300f);
                boolean air = rand.random(2) != 0, ground = rand.random(2) != 0;
                log.row(TARGET, found(find(w, find, unit, x, y, range, air, ground), units));
                Teamc[] some = {units[rand.random(AROUND - 1)], builds[rand.random(AROUND - 1)], bullets[rand.random(AROUND - 1)], null};
                // update never asks about none, which only Weapon's own can take
                for(Teamc t : some) if(t != null || kind == 0) log.row(TARGET, find(w, check, unit, t, x, y, range));

                w.update(unit, mount);
                log.row(TARGET, found(mount.target, units), mount.aimX, mount.aimY, mount.shoot, mount.rotation, mount.retarget, mount.reload);
                for(Unit u : units) log.row(TARGET, u.health);
                for(AbilityBullet o : bullets) log.row(TARGET, o.damage);
            }
            log.row(DRAWS, Mathf.rand.nextInt());
            unit.type.targetUnderBlocks = under;
            cases.add("{\"name\": " + quote(names[kind] + " " + c) + ", \"seed\": " + caseSeed + ", \"log\": " + log.json() + "}");
        }
        Groups.clear();
        Time.clear();
        Vars.indexer = indexer;
        return "{\"cases\": [\n" + String.join(",\n", cases) + "\n]}\n";
    }

    /** Calls the weapon's own override of a protected method. */
    static <T> T find(Weapon w, java.lang.reflect.Method base, Object... args) throws Exception{
        for(Class<?> c = w.getClass(); c != null; c = c.getSuperclass()){
            try{
                java.lang.reflect.Method m = c.getDeclaredMethod(base.getName(), base.getParameterTypes());
                m.setAccessible(true);
                @SuppressWarnings("unchecked") T out = (T)m.invoke(w, args);
                return out;
            }catch(NoSuchMethodException e){
                // the superclass has it
            }
        }
        throw new IllegalStateException(base.getName());
    }

    /** Rules that decide who is an AI. */
    static void typeRules(Rand rand){
        Groups.clear();
        Vars.state.rules = new Rules();
        Vars.state.teams = new Teams();
        Vars.state.rules.unitCap = 1000;
        Vars.state.rules.waves = rand.random(2) != 0;
        Vars.state.rules.attackMode = rand.random(3) == 0;
        Vars.state.rules.pvp = rand.random(5) == 0;
        Vars.state.rules.defaultTeam = Team.get(TEAMS[rand.random(TEAMS.length - 1)]);
        for(int team : TEAMS) Vars.state.rules.teams.get(Team.get(team)).rtsAi = rand.random(2) == 0;
    }

    static Team someTeam(Rand rand){ return Team.get(TEAMS[rand.random(TEAMS.length - 1)]); }

    /** Every way a type makes a unit, one of them each round. */
    static void makeUnit(Rand rand, UnitType type){
        Team team = someTeam(rand);
        float x = rand.random(-500f, 500f), y = rand.random(-500f, 500f), rotation = rand.random(-400f, 400f);
        Vec2 pos = new Vec2(x, y);
        Cons<Unit> cons = u -> log.row(SPAWN, u.type.id, u.x, u.y, u.rotation, u.isAdded());
        int way = rand.random(8);
        // a block's own unit can't join the game
        switch(type == UnitTypes.block ? 0 : way){
            case 0 -> madeUnit(type.create(team));
            case 1 -> madeUnit(type.spawn(team, x, y, rotation, cons));
            case 2 -> madeUnit(type.spawn(team, x, y, rotation, null));
            case 3 -> madeUnit(type.spawn(team, x, y, rotation));
            case 4 -> madeUnit(type.spawn(team, x, y));
            case 5 -> madeUnit(type.spawn(x, y));
            case 6 -> madeUnit(type.spawn(team, pos));
            case 7 -> madeUnit(type.spawn(pos));
            default -> madeUnit(type.spawn(pos, team));
        }
    }

    static String typeCase(String name, int caseSeed){
        return "{\"name\": " + quote(name) + ", \"seed\": " + caseSeed + ", \"log\": " + log.json() + "}";
    }

    static void stacks(ItemStack[] stacks){
        if(stacks == null){
            log.row(REQUIRE, -1);
            return;
        }
        for(ItemStack s : stacks) log.row(REQUIRE, s.item.id, s.amount);
        log.row(REQUIRE, stacks.length);
    }

    static void messageOf(Throwable t){
        while(t instanceof InvocationTargetException) t = t.getCause();
        int hash = 0x811c9dc5;
        byte[] text = (t.getClass().getSimpleName() + ": " + t.getMessage()).getBytes(StandardCharsets.UTF_8);
        for(byte b : text) hash = (hash ^ (b & 255)) * 0x01000193;
        log.row(EVENT, text.length, hash);
    }

    /** What unit types do: the units they make and what controls those, stances, requirements, logic, paths and init. */
    static String types() throws Exception{
        List<UnitType> all = new ArrayList<>();
        // the base game's, less the one BuildTurret makes and the abilities' own SpawnType
        for(UnitType type : Vars.content.units()) if(!type.name.startsWith("turret-unit") && !(type instanceof SpawnType)) all.add(type);
        Seq<UnitCommand> commands = Vars.content.unitCommands();
        Seq<UnitStance> stances = Vars.content.unitStances();
        List<String> made = new ArrayList<>(), told = new ArrayList<>(), data = new ArrayList<>();
        int count = 0;
        BlockIndexer indexer = Vars.indexer;
        List<UnitType> spawned = new ArrayList<>(all);
        spawned.remove(UnitTypes.block);

        for(UnitType type : all){
            int caseSeed = seed + count++;
            Rand rand = new Rand(caseSeed);
            log = new Log(24);
            boolean flying = type.flying, playerControllable = type.playerControllable;
            UnitCommand usual = type.defaultCommand;
            Mathf.rand.setSeed(caseSeed);
            for(int round = 0; round < CREATE_ROUNDS; round++){
                typeRules(rand);
                if(rand.random(2) == 0) type.flying = rand.random(1) == 0;
                if(rand.random(2) == 0) type.playerControllable = rand.random(1) == 0;
                if(rand.random(2) == 0) type.defaultCommand = rand.random(3) == 0 ? null : commands.get(rand.random(commands.size - 1));
                makeUnit(rand, type);
                Unit u = type.create(someTeam(rand));
                controller(type.createController(u), null);
                type.flying = flying;
                type.playerControllable = playerControllable;
                type.defaultCommand = usual;
            }
            log.row(DRAWS, Mathf.rand.nextInt());
            made.add(typeCase(type.name, caseSeed));
        }

        for(int i = 0; i < SEGMENTED; i++){
            int caseSeed = seed + count++;
            Rand rand = new Rand(caseSeed);
            log = new Log(24);
            UnitType head = spawned.get(rand.random(spawned.size() - 1)), body = spawned.get(rand.random(spawned.size() - 1)), end = spawned.get(rand.random(spawned.size() - 1));
            Prov<? extends Unit>[] provs = new Prov[]{head.constructor, body.constructor};
            Unit sample = head.sample;
            float spacing = head.segmentSpacing;
            typeRules(rand);
            Mathf.rand.setSeed(caseSeed);
            SegmentUnit.made = 0;
            // the example may be in segments while the unit isn't, and the other way round
            boolean segmented = rand.random(4) != 0;
            if(rand.random(4) != 0) head.sample = new SegmentUnit();
            if(segmented) head.constructor = SegmentUnit::new;
            body.constructor = segmented ? SegmentUnit::new : body.constructor;
            head.segmentUnits = rand.random(1, 5);
            head.segmentUnit = rand.random(1) == 0 ? null : body;
            head.segmentEndUnit = rand.random(1) == 0 ? null : end;
            head.segmentSpacing = rand.random(1f, 40f);
            for(int round = 0; round < 3; round++) makeUnit(rand, head);
            log.row(DRAWS, Mathf.rand.nextInt());
            body.constructor = provs[1];
            head.constructor = provs[0];
            head.sample = sample;
            head.segmentUnits = 1;
            head.segmentUnit = head.segmentEndUnit = null;
            head.segmentSpacing = spacing;
            made.add(typeCase(head.name + "," + body.name + "," + end.name, caseSeed));
        }

        for(UnitType type : all){
            int caseSeed = seed + count++;
            Rand rand = new Rand(caseSeed);
            log = new Log(48);
            int tier = type.mineTier;
            boolean floor = type.mineFloor, walls = type.mineWalls;
            for(int round = 0; round < STANCE_ROUNDS; round++){
                typeRules(rand);
                ObjectSet<Item> floors = new ObjectSet<>(), onWalls = new ObjectSet<>();
                Seq<Item> present = new Seq<>();
                for(Item item : Vars.content.items()){
                    if(rand.random(2) == 0) floors.add(item);
                    if(rand.random(2) == 0) onWalls.add(item);
                    if(rand.random(3) != 0) present.add(item);
                }
                Vars.indexer = new BlockIndexer(){
                    @Override public Seq<Item> getAllPresentOres(){ return present; }
                    @Override public boolean hasOre(Item item){ return floors.contains(item); }
                    @Override public boolean hasWallOre(Item item){ return onWalls.contains(item); }
                };
                type.mineTier = rand.random(-1, 5);
                type.mineFloor = rand.random(2) != 0;
                type.mineWalls = rand.random(2) != 0;
                Unit u = type.create(someTeam(rand));
                if(rand.random(5) != 0) u.controller(new CommandAI());
                if(u.controller() instanceof CommandAI ai){
                    int command = rand.random(commands.size + 2);
                    ai.command = command < commands.size ? commands.get(command) : command == commands.size ? null : UnitCommand.mineCommand;
                }
                Seq<UnitStance> out = new Seq<>();
                type.getUnitStances(u, out);
                for(UnitStance stance : out) log.row(STANCE, stance.id);
                for(UnitStance stance : stances) log.row(STANCE, stance.id, type.allowStance(u, stance));
                for(UnitCommand command : commands) log.row(STANCE, command.id, type.allowCommand(u, command));
            }
            type.mineTier = tier;
            type.mineFloor = floor;
            type.mineWalls = walls;
            told.add(typeCase(type.name, caseSeed));
        }
        Vars.indexer = indexer;
        typeRules(new Rand(seed));

        for(UnitType type : all){
            log = new Log(16);
            type.beforeParse();
            field(type, "buildTime").set(type, -1f);
        }
        for(UnitType type : all){
            log = new Log(16);
            UnitType[] prev = {null};
            float[] time = {-1f};
            stacks(type.getRequirements(prev, time));
            log.row(REQUIRE, typeId(prev[0]), time[0]);
            stacks(type.getRequirements(null, null));
            stacks(type.getFirstRequirements());
            log.row(REQUIRE, type.getBuildTime());
            stacks(type.getTotalRequirements());
            log.row(REQUIRE, type.getBuildTime());
            stacks(type.researchRequirements());
            type.getDependencies(c -> log.row(REQUIRE, c.getContentType().ordinal(), c.id));
            for(mindustry.logic.LAccess access : mindustry.logic.LAccess.all){
                long value = Double.doubleToLongBits(type.sense(access));
                Object object = type.senseObject(access);
                log.row(SENSE, access.ordinal(), (int)(value >>> 32), (int)value, object == mindustry.logic.Senseable.noSensed, type.name.equals(object));
            }
            log.row(TYPE, type.isBanned());
            Vars.state.rules.bannedUnits.add(type);
            log.row(TYPE, type.isBanned());
            Vars.state.rules.unitWhitelist = true;
            log.row(TYPE, type.isBanned());
            typeRules(new Rand(seed));
            type.stats = new mindustry.world.meta.Stats();
            type.setStats();
            StringJoiner shown = new StringJoiner(";");
            for(var cat : type.stats.toMap()) for(var stat : cat.value) shown.add(cat.key.name + ">" + stat.key.name + ":" + stat.value.size);
            data.add("{\"name\": " + quote(type.name) + ", \"stats\": " + quote(shown.toString()) + ", \"log\": " + log.json() + "}");
        }

        Rand rand = new Rand(seed);
        Log paths = log = new Log(16);
        Method initPathType = UnitType.class.getDeclaredMethod("initPathType");
        initPathType.setAccessible(true);
        UnitType walker = UnitTypes.dagger;
        Pathfinder.PathCost foreign = (team, tile) -> 1;
        for(int i = 0; i < PATHS; i++){
            walker.naval = rand.random(3) == 0;
            walker.allowLegStep = rand.random(3) == 0;
            walker.flying = rand.random(3) == 0;
            walker.hovering = rand.random(3) == 0;
            walker.flowfieldPathType = rand.random(-1, 5) < 2 ? -1 : rand.random(5);
            int cost = rand.random(8);
            walker.pathCost = cost < 4 ? ControlPathfinder.costTypes.get(cost) : cost == 4 ? foreign : null;
            walker.pathCostId = 77;
            if(rand.random(3) == 0) walker.afterPatch();
            else initPathType.invoke(walker);
            log.row(PATH, walker.flowfieldPathType, walker.pathCost == foreign ? 9 : ControlPathfinder.costTypes.indexOf(walker.pathCost), walker.pathCostId);
        }
        walker.naval = walker.allowLegStep = walker.flying = walker.hovering = false;
        walker.afterPatch();

        Log queries = log = new Log(16);
        for(int i = 0; i < QUERIES; i++){
            UnitType type = rand.random(1) == 0 ? UnitTypes.mega : UnitTypes.dagger;
            type.targetable = rand.random(1) == 0;
            type.hittable = rand.random(1) == 0;
            type.killable = rand.random(1) == 0;
            type.vulnerableWithPayloads = rand.random(1) == 0;
            Unit u = type.create(Team.sharded);
            if(rand.random(1) == 0 && u instanceof Payloadc p) p.addPayload(new mindustry.world.blocks.payloads.UnitPayload(UnitTypes.flare.create(Team.sharded)));
            log.row(QUERY, type.targetable(u, Team.crux), type.killable(u), type.hittable(u));
            for(UnitType t : new UnitType[]{UnitTypes.mega, UnitTypes.dagger}){
                t.targetable = t.hittable = t.killable = true;
                t.vulnerableWithPayloads = false;
            }
        }

        Log errors = log = new Log(1);
        Method check = UnitType.class.getDeclaredMethod("checkEntityMapping", Unit.class);
        check.setAccessible(true);
        Prov<? extends Unit> constructor = walker.constructor;
        EntityMapping.idMap[201] = UnitEntity::create;
        for(int i = 0; i < 4; i++){
            walker.constructor = i == 0 ? null : constructor;
            Unit example = i == 1 ? new UnlistedUnit() : i == 2 ? new MislistedUnit() : UnitEntity.create();
            try{
                check.invoke(walker, example);
                log.row(EVENT, 0);
            }catch(InvocationTargetException e){
                messageOf(e);
            }
        }
        EntityMapping.idMap[201] = null;
        walker.constructor = constructor;

        // types of random fields, made and initialized last: they join the content
        List<String> inits = new ArrayList<>();
        for(int i = 0; i < MADE; i++) inits.add(madeType(i, seed + 5000 + i, all, commands, stances));

        return "{\"seed\": " + seed + ", \"createRounds\": " + CREATE_ROUNDS + ", \"stanceRounds\": " + STANCE_ROUNDS + ", \"paths\": " + PATHS + ", \"queries\": " + QUERIES
            + ",\n\"made\": [\n" + String.join(",\n", made) + "\n],\n\"told\": [\n" + String.join(",\n", told) + "\n],\n\"data\": [\n" + String.join(",\n", data)
            + "\n],\n\"path\": " + paths.json() + ",\n\"query\": " + queries.json() + ",\n\"error\": " + errors.json()
            + ",\n\"init\": [\n" + String.join(",\n", inits) + "\n]}\n";
    }

    /** One of a few values that decide something, or any. */
    static float setting(Rand rand, float usual, float from, float to){ return rand.random(1) == 0 ? usual : rand.random(from, to); }

    static String madeType(int index, int caseSeed, List<UnitType> all, Seq<UnitCommand> commands, Seq<UnitStance> stances) throws Exception{
        Rand rand = new Rand(caseSeed);
        log = new Log(8);
        String unit = UNIT_CLASSES[index % UNIT_CLASSES.length];
        String name = "rodustry-" + index;
        UnitType type = new UnitType(name);
        log.row(TYPE, type.constructor.get().classId());
        Prov<? extends Unit> prov = EntityMapping.map(unit);
        type.constructor = prov;
        type.flying = rand.random(1) == 0;
        type.hovering = rand.random(3) == 0;
        type.allowLegStep = rand.random(3) == 0;
        type.naval = rand.random(5) == 0;
        type.canBoost = rand.random(2) == 0;
        type.lowAltitude = rand.random(1) == 0;
        type.allowedInPayloads = rand.random(2) != 0;
        type.forceMultiTarget = rand.random(3) == 0;
        type.buildSpeed = setting(rand, -1f, 0f, 3f);
        type.mineTier = rand.random(-1, 3);
        type.shadowElevation = setting(rand, -1f, 0f, 1f);
        type.hitSize = rand.random(1f, 60f);
        type.lightRadius = setting(rand, -1f, 0f, 200f);
        type.flyingLayer = setting(rand, -1f, 0f, 200f);
        type.clipSize = setting(rand, -1f, 0f, 300f);
        type.itemCapacity = rand.random(1) == 0 ? -1 : rand.random(100);
        type.range = setting(rand, -1f, 0f, 300f);
        type.maxRange = setting(rand, -1f, 0f, 300f);
        type.mineRange = rand.random(300f);
        type.fogRadius = setting(rand, -1f, 0f, 90f);
        type.mechStride = setting(rand, -1f, 0f, 20f);
        type.segmentSpacing = setting(rand, -1f, 0f, 30f);
        type.aimDst = setting(rand, -1f, 0f, 30f);
        type.stepShake = setting(rand, -1f, 0f, 3f);
        type.engineSize = setting(rand, 2.5f, -1f, 6f);
        type.engineOffset = rand.random(20f);
        type.mineBeamOffset = setting(rand, Float.NEGATIVE_INFINITY, 0f, 9f);
        type.databaseTag = rand.random(2) == 0 ? "" : null;
        if(rand.random(2) == 0) for(int i = rand.random(1, 3); i > 0; i--) type.commands.add(commands.get(rand.random(commands.size - 1)));
        if(rand.random(2) == 0) type.defaultCommand = commands.get(rand.random(commands.size - 1));
        if(rand.random(2) == 0) for(int i = rand.random(1, 3); i > 0; i--) type.stances.add(stances.get(rand.random(stances.size - 1)));
        for(int i = rand.random(3); i > 0; i--){
            UnitType from = all.get(rand.random(all.size() - 1));
            if(from.weapons.isEmpty()) continue;
            Weapon w = from.weapons.get(rand.random(from.weapons.size - 1)).copy();
            w.mirror = rand.random(1) == 0;
            w.useAttackRange = rand.random(3) != 0;
            w.recoilTime = setting(rand, -1f, 1f, 60f);
            type.weapons.add(w);
        }

        type.init();
        type.postInit();

        log.row(TYPE, type.naval, type.allowLegStep, type.canDrown, type.emitWalkSound, type.omniMovement, type.canHeal, type.canAttack, type.singleTarget, type.mechStepParticles);
        log.row(TYPE, type.immunities.size, type.immunities.contains(StatusEffects.wet), type.flowfieldPathType, ControlPathfinder.costTypes.indexOf(type.pathCost), type.pathCostId, type.envEnabled, type.itemCapacity);
        log.row(TYPE, type.shadowElevation, type.lightRadius, type.flyingLayer, type.clipSize, type.range, type.maxRange, type.fogRadius, type.mechStride, type.segmentSpacing, type.aimDst, type.stepShake, type.mineBeamOffset, type.dpsEstimate);
        log.row(TYPE, type.engines.size, type.commands.size, type.stances.size, type.weapons.size, type.defaultCommand == null ? -1 : type.defaultCommand.id);
        for(UnitCommand c : type.commands) log.row(TYPE, c.id);
        for(UnitStance s : type.stances) log.row(TYPE, s.id);
        for(Weapon w : type.weapons) log.row(TYPE, w.reload, w.recoilTime, w.otherSide, w.x, w.mirror);
        log.row(TYPE, type.sample.classId(), type.sample.type == UnitTypes.alpha, EntityMapping.map(name) == prov,
            type.databaseTag.equals("unit-air") ? 1 : type.databaseTag.equals("unit-naval") ? 2 : 3, type.treadEffect != null);
        return "{\"name\": " + quote(name) + ", \"unit\": " + quote(unit) + ", \"seed\": " + caseSeed + ", \"log\": " + log.json() + "}";
    }
}

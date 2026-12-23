// Rodustry: original file (GPL-3.0).
// The units lane's test vectors (docs/LANES.md): what upstream's weapons, mounts and build plans do for fixed inputs,
// written to RODUSTRY_OUT/vectors/units-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUnits.java
//
// Floats are written as their bits (Float.floatToRawIntBits), so the specs compare them exactly.
package rodustry;

import arc.*;
import arc.backend.headless.*;
import arc.files.*;
import arc.graphics.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.entities.bullet.*;
import mindustry.entities.pattern.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.type.weapons.*;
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

    /** A log of ints. Every value goes into an FNV-1a hash; the first rows, one in STEP and the last are kept to read. */
    static class Log{
        static final int KEEP = 6, STEP = 16;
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
    static final int CREATE = 1, EFFECT = 2, APPLY = 3, MOUNT = 4, UNIT = 5, BULLET = 6, HEAL = 7, REMOVE = 8, DRAWS = 9;

    static Log log;
    static Unit owner;

    static class ProbeEffect extends Effect{
        final int code;
        ProbeEffect(int code){ this.code = code; }

        @Override
        public void create(float x, float y, float rotation, Color color, Object data){
            log.row(EFFECT, code, x, y, rotation, color.rgba8888(), data == null ? 0 : data == owner ? 1 : data instanceof Vec2 ? 2 : 3);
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
        log = new Log();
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
}

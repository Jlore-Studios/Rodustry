// Rodustry: original file (GPL-3.0).
// The defense lane's test vectors for the turrets (docs/LANES.md), written to RODUSTRY_OUT/vectors/defense-turrets.json.
// Run it as VectorsDefense.java is run, along with it, since it shares its probes:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsDefense.java tools/extract/VectorsDefenseTurrets.java
//
// Each scenario drives one real turret building against foes that move around it, with upstream's own Units and Predict.
// Its bullet types log what they are asked to make. tests/core/world/blocks/defense/turrets/TurretVectors.spec.luau has
// the same scenarios, in the same order.
package rodustry;

import arc.*;
import arc.audio.*;
import arc.func.*;
import arc.graphics.*;
import arc.math.*;
import arc.math.geom.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.entities.*;
import mindustry.entities.bullet.*;
import mindustry.entities.pattern.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.logic.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.defense.turrets.*;
import mindustry.world.consumers.*;
import org.junit.jupiter.api.*;

import java.io.*;

import static rodustry.VectorsDefense.*;

public class VectorsDefenseTurrets{
    /** CALL rows of the turrets' own, past VectorsDefense's. */
    static final int HANDLE = 40, MOVER = 41, DAMAGE = 42, APPLY = 43, PULL = 44;

    @Test
    public void write() throws Throwable{
        VectorsDefense.launch("defense-turrets", VectorsDefenseTurrets::turrets);
    }

    static String turrets() throws Throwable{
        open();
        for(Trigger trigger : new Trigger[]{Trigger.turretCool, Trigger.flameAmmo, Trigger.resupplyTurret}){
            Events.run(trigger, () -> row(CALL, TRIGGER, trigger.ordinal()));
        }
        someone = Player.create();
        items = new Item[]{Items.copper, Items.graphite, Items.pyratite, Items.silicon};
        sorts();
        plain();
        charge();
        barrels();
        heat();
        heal();
        always();
        controlled();
        ammo();
        power();
        liquid();
        return file.toString();
    }

    static Player someone;

    /** A turret's unit that a player may take over. */
    static class Gunner extends BlockUnitUnit{
        boolean player;
        @Override public boolean isPlayer(){ return player; }
        @Override public mindustry.entities.units.UnitController controller(){ return player ? someone : super.controller(); }
    }

    /** How a foe moves, and what it answers. */
    static class Foe{
        final Unit unit;
        float dx, dy;
        boolean ground, valid = true, seen = true, hidden;

        Foe(UnitType type, Team team, boolean ground, boolean missile){
            this.ground = ground;
            unit = missile ? new TimedKillUnit(){
                @Override public float deltaX(){ return dx; }
                @Override public float deltaY(){ return dy; }
                @Override public boolean isGrounded(){ return Foe.this.ground; }
                @Override public boolean isValid(){ return valid; }
                @Override public boolean targetable(Team by){ return seen; }
                @Override public boolean inFogTo(Team by){ return hidden; }
                @Override public boolean checkTarget(boolean air, boolean ground){ return Foe.this.ground ? ground : air; }
                @Override public void damageContinuousPierce(float amount){ row(CALL, DAMAGE, amount); }
                @Override public void apply(StatusEffect effect, float duration){ row(CALL, APPLY, effect.id, duration); }
                @Override public void impulseNet(Vec2 v){ row(CALL, PULL, v.x, v.y); }
            } : new UnitEntity(){
                @Override public float deltaX(){ return dx; }
                @Override public float deltaY(){ return dy; }
                @Override public boolean isGrounded(){ return Foe.this.ground; }
                @Override public boolean isValid(){ return valid; }
                @Override public boolean targetable(Team by){ return seen; }
                @Override public boolean inFogTo(Team by){ return hidden; }
                @Override public boolean checkTarget(boolean air, boolean ground){ return Foe.this.ground ? ground : air; }
                @Override public void damageContinuousPierce(float amount){ row(CALL, DAMAGE, amount); }
                @Override public void apply(StatusEffect effect, float duration){ row(CALL, APPLY, effect.id, duration); }
                @Override public void impulseNet(Vec2 v){ row(CALL, PULL, v.x, v.y); }
            };
            unit.type = type;
            unit.team = team;
            unit.hitSize = type.hitSize;
        }
    }

    static Seq<Foe> foes = new Seq<>();

    static class Ammo extends ProbeBulletType{
        Ammo(float speed, float damage, float range){
            this.speed = speed;
            this.damage = damage;
            this.range = range;
            shootEffect = new ProbeEffect(10);
            smokeEffect = new ProbeEffect(11);
            chargeEffect = new ProbeEffect(12);
            hitColor = Color.valueOf("12345678");
            despawnEffect = hitEffect = Fx.none;
        }

        @Override
        public Bullet create(Entityc owner, Entityc shooter, Team team, float x, float y, float angle, float damage, float velocityScl,
            float lifetimeScl, Object data, Mover mover, float aimX, float aimY, Teamc target){
            if(mover != null) row(CALL, MOVER);
            return super.create(owner, shooter, team, x, y, angle, damage, velocityScl, lifetimeScl, data, mover, aimX, aimY, target);
        }
    }

    static boolean cheats;
    static float heatIn;

    static class ItemProbe extends ItemTurret.ItemTurretBuild{
        ItemProbe(ItemTurret block){ block.super(); }
        @Override protected void handleBullet(Bullet bullet, float x, float y, float angle){ row(CALL, HANDLE, x, y, angle); }
        @Override public boolean cheating(){ return cheats; }
        @Override public float calculateHeat(float[] side){ return heatIn; }
    }

    static class PowerProbe extends PowerTurret.PowerTurretBuild{
        PowerProbe(PowerTurret block){ block.super(); }
        @Override protected void handleBullet(Bullet bullet, float x, float y, float angle){ row(CALL, HANDLE, x, y, angle); }
        @Override public boolean cheating(){ return cheats; }
        @Override public float calculateHeat(float[] side){ return heatIn; }
    }

    static class LiquidProbe extends LiquidTurret.LiquidTurretBuild{
        LiquidProbe(LiquidTurret block){ block.super(); }
        @Override protected void handleBullet(Bullet bullet, float x, float y, float angle){ row(CALL, HANDLE, x, y, angle); }
        @Override public boolean cheating(){ return cheats; }
    }

    /** The build at 160, 160 with a gunner, and then the game's random numbers from a fixed place, since a unit draws some. */
    static <T extends Turret.TurretBuild> T ready(T build, Block block, int seed) throws Throwable{
        cheats = false;
        heatIn = 0f;
        put(build, block, Team.sharded, 160f, 160f);
        Gunner gunner = new Gunner();
        gunner.type = UnitTypes.block;
        gunner.team = Team.sharded;
        build.unit = gunner;
        foes.clear();
        indexed.clear();
        Mathf.rand.setSeed(seed);
        Time.clear();
        Time.setInternalTime(0);
        return build;
    }

    /** The effects and sounds every turret here logs. */
    static <T extends Turret> T dressed(T block){
        block.ammoUseEffect = new ProbeEffect(13);
        block.coolEffect = new ProbeEffect(14);
        block.shootSound = new ProbeSound();
        block.chargeSound = new ProbeSound();
        block.loopSound = new ProbeSound();
        block.loopSoundVolume = 0.8f;
        Core.audio = new Audio(false){
            @Override public void set(int id, float pan, float volume){ row(CALL, VOICE, id, pan, volume); }
            @Override public void stop(int id){ row(CALL, STOP, id); }
        };
        return block;
    }

    static void tick(){
        Time.delta = in.random(0.5f, 2f);
        Time.update();
    }

    /** Moves the foes, and puts the ones still there in their team's tree. */
    static void field(int i){
        for(int k = 0; k < foes.size; k++){
            Foe foe = foes.get(k);
            if(i % 45 == k * 9){
                float angle = in.random(360f), far = in.random(20f, 150f);
                foe.unit.set(160f + Mathf.cosDeg(angle) * far, 160f + Mathf.sinDeg(angle) * far);
                foe.dx = in.range(1.5f);
                foe.dy = in.range(1.5f);
            }
            foe.valid = i % 60 < 55;
            foe.seen = (i + k * 7) % 50 > 3;
            foe.hidden = (i + k * 11) % 80 < 5;
            foe.unit.x += foe.dx;
            foe.unit.y += foe.dy;
        }
        var data = Team.crux.data();
        data.unitTree = null;
        for(Foe foe : foes) data.tree().insert(foe.unit);
        Vars.state.teams.present.clear();
        Vars.state.teams.present.add(data);
    }

    /** Makes something without the game's random numbers it draws: units do, and a turret makes one. */
    static <T> T quiet(Prov<T> make){
        long first = Mathf.rand.getState(0), second = Mathf.rand.getState(1);
        T out = make.get();
        Mathf.rand.setState(first, second);
        return out;
    }

    static Foe foe(UnitType type, boolean ground, boolean missile){
        Foe foe = quiet(() -> new Foe(type, Team.crux, ground, missile));
        foe.unit.maxHealth = type.health;
        foes.add(foe);
        return foe;
    }

    static int which(Posc target){
        if(target == null) return -1;
        int k = foes.indexOf(f -> f.unit == target);
        if(k >= 0) return k;
        k = indexed.indexOf(b -> b == target);
        return k >= 0 ? 100 + k : 200 + ((Fire)target).tile.x;
    }

    static void state(Turret.TurretBuild b){
        row(STATE, which(b.target), b.rotation, ((Building)b).rotation, b.reloadCounter, b.shootWarmup, b.warmupHold, b.curRecoil, b.heat, b.charge,
            b.recoilOffset.x, b.recoilOffset.y, b.targetPos.x, b.targetPos.y);
        row(STATE, b.totalAmmo, b.ammo.size, b.isShooting, b.wasShooting, b.totalShots, b.barrelCounter, b.queuedBullets, b.logicControlTime,
            b.activationTimer, b.heatReq, b.unit.aimX(), b.unit.aimY(), b.unit.rotation(), b.unit.ammo(), b.unit.hitSize());
        row(STATE, b.status().ordinal(), b.isActive(), b.shouldConsume(), b.canConsume(), b.logicControlled(), b.controlled(), b.unit.team().id);
        if(b.curRecoils != null) for(float r : b.curRecoils) row(STATE, r);
    }

    static final LAccess[] sensed = {LAccess.ammo, LAccess.ammoCapacity, LAccess.rotation, LAccess.shootX, LAccess.shootY, LAccess.shooting,
        LAccess.progress, LAccess.health, LAccess.heat};
    static Item[] items;

    /** What it answers when asked. */
    static void asked(Turret.TurretBuild b){
        row(STATE, b.range(), b.minRange(), b.trackingRange(), b.fogRadius(), b.estimateDps(), b.status().ordinal(), b.isActive(), b.isShooting(),
            b.shouldConsume(), b.canConsume(), b.warmup(), b.drawrot(), b.buildRotation(), b.progress(), b.getAmmoFraction(), b.canControl(),
            b.isControlled(), b.shouldAutoTarget(), b.activeSoundVolume(), b.shouldActiveSound(), b.charging());
        Object[] values = new Object[sensed.length + 1];
        values[0] = STATE;
        for(int i = 0; i < sensed.length; i++) values[i + 1] = b.sense(sensed[i]);
        row(values);
        ((Unit)b.unit).team = Team.derelict;
        row(STATE, b.unit() == b.unit, b.unit().team.id, b.unit().maxHealth, b.version());
    }

    static void efficient(Building b, int i){
        b.potentialEfficiency = i % 50 < 44 ? 1f : 0f;
        b.efficiency = b.potentialEfficiency * in.random(0.6f, 1f);
        b.enabled = i % 70 < 66;
    }

    static ItemTurret item(String name, Object... ammo){
        ItemTurret block = dressed(new ItemTurret(name));
        block.health = 400;
        block.ammo(ammo);
        return block;
    }

    interface Step{ void at(int i) throws Throwable; }

    /** Runs the turret for a while, with more ammo now and then. */
    static void run(ItemProbe b, int steps, Item[] feed, Step extra) throws Throwable{
        for(int i = 0; i < steps; i++){
            tick();
            field(i);
            efficient(b, i);
            if(i % 4 == 1){
                Item item = feed[(i / 4) % feed.length];
                boolean takes = b.acceptItem(null, item);
                row(STATE, takes);
                if(takes) b.handleItem(null, item);
            }
            extra.at(i);
            b.updateTile();
            state(b);
            if(i % 10 == 5) asked(b);
        }
    }

    static final Units.Sortf[] sortfs = {UnitSorts.closest, UnitSorts.farthest, UnitSorts.strongest, UnitSorts.weakest, UnitSorts.grouped};

    /** Which unit each turret of the game prefers, and each bullet. */
    static void sorts() throws Throwable{
        scenario("sorts", 99, () -> {
            for(Block block : Vars.content.blocks()){
                if(block instanceof Turret turret) row(STATE, block.id, Structs.indexOf(sortfs, turret.unitSort));
            }
            for(BulletType bullet : Vars.content.bullets()) row(STATE, bullet.id, Structs.indexOf(sortfs, bullet.unitSort));
        });
    }

    static void plain() throws Throwable{
        Ammo copper = new Ammo(2.5f, 9f, 110f), graphite = new Ammo(3.5f, 18f, 126f);
        copper.ammoMultiplier = 2f;
        copper.inaccuracy = 1f;
        graphite.ammoMultiplier = 4.5f;
        graphite.reloadMultiplier = 0.6f;
        graphite.rangeChange = 16f;
        graphite.inaccuracy = 2f;
        ItemTurret block = item("vectors-plain", Items.copper, copper, Items.graphite, graphite);
        block.range = 110f;
        block.reload = 14f;
        block.inaccuracy = 4f;
        block.velocityRnd = 0.1f;
        block.lifeRnd = 0.15f;
        block.xRand = 2f;
        block.recoil = 1.5f;
        block.recoils = 1;
        block.rotateSpeed = 14f;
        block.init();
        scenario("turret-plain", 100, () -> {
            ItemProbe b = ready(new ItemProbe(block), block, 1100);
            foe(UnitTypes.dagger, true, false);
            foe(UnitTypes.flare, false, false);
            foe(UnitTypes.fortress, true, false);
            indexed.add(put(Blocks.copperWall.newBuilding(), Blocks.copperWall, Team.crux, 200f, 160f));
            run(b, 200, new Item[]{Items.copper, Items.graphite}, i -> {
                if(i >= 80 && i < 110) foes.each(f -> f.seen = false);
            });
        });
    }

    static void charge() throws Throwable{
        for(int kind = 0; kind < 3; kind++) charge(kind);
    }

    /** One that holds still as it charges, one that moves and reloads meanwhile, and one that aims without the delay. */
    static void charge(int kind) throws Throwable{
        Ammo ammo = new Ammo(4f, 30f, 150f);
        ammo.ammoMultiplier = 3f;
        ammo.scaleLife = true;
        ammo.minRangeChange = 5f;
        ammo.rangeChange = -10f;
        ItemTurret block = item("vectors-charge-" + kind, Items.copper, ammo);
        block.range = 150f;
        block.minRange = 40f;
        block.reload = 30f;
        block.extraLife = 0.05f;
        block.extraVelocity = 0.2f;
        block.scaleLifetimeOffset = 0.1f;
        block.moveWhileCharging = kind == 1;
        block.reloadWhileCharging = kind == 1;
        block.accurateDelay = kind != 2;
        block.targetBlocks = kind != 1;
        ammo.targetBlocks = kind != 2;
        block.shootCone = 30f;
        block.shoot = new ShootPattern();
        block.shoot.firstShotDelay = 12f;
        block.shoot.shotDelay = 5f;
        block.shoot.shots = 3;
        block.init();
        scenario("turret-charge-" + kind, 110 + kind, () -> {
            ItemProbe b = ready(new ItemProbe(block), block, 1101);
            indexed.add(put(Blocks.copperWall.newBuilding(), Blocks.copperWall, Team.crux, 240f, 160f));
            foe(UnitTypes.mace, true, false);
            foe(UnitTypes.horizon, false, false);
            run(b, 220, new Item[]{Items.copper}, i -> {
                // Dead while shots are still on their way.
                b.dead = i > 200;
            });
        });
    }

    static void barrels() throws Throwable{
        Ammo ammo = new Ammo(5f, 12f, 100f), other = new Ammo(0f, 12f, 100f);
        ammo.ammoMultiplier = 5f;
        other.ammoMultiplier = 1f;
        other.shootPattern = new ShootSpread(3, 7f);
        ItemTurret block = item("vectors-barrels", Items.graphite, ammo, Items.silicon, other);
        block.range = 100f;
        block.reload = 9f;
        block.maxAmmo = 24;
        block.shoot = new ShootAlternate(){{ spread = 4f; barrels = 3; shots = 2; shotDelay = 3f; }};
        block.recoils = 3;
        block.recoilTime = 20f;
        block.consumeAmmoOnce = false;
        block.ammoPerShot = 2;
        block.linearWarmup = true;
        block.shootWarmupSpeed = 0.05f;
        block.minWarmup = 0.6f;
        block.warmupMaintainTime = 15f;
        block.shootX = 1.5f;
        block.shootY = 3f;
        block.ammoEjectBack = 5f;
        block.shake = 2f;
        block.shootSoundVolume = 0.7f;
        block.shootEffect = new ProbeEffect(15);
        block.smokeEffect = new ProbeEffect(16);
        block.rotate = false;
        block.init();
        scenario("turret-barrels", 102, () -> {
            ItemProbe b = ready(new ItemProbe(block), block, 1102);
            foe(UnitTypes.dagger, true, false);
            foe(UnitTypes.flare, false, true);
            b.applyBoost(1.5f, 100f);
            run(b, 240, new Item[]{Items.graphite, Items.silicon, Items.silicon}, i -> {});
            b.reloadCounter = block.reload;
            b.isShooting = false;
            state(b);
        });
    }

    static void heat() throws Throwable{
        Ammo ammo = new Ammo(3f, 12f, 90f), far = new Ammo(0.8f, 12f, 90f);
        ammo.unitSort = UnitSorts.strongest;
        far.rangeChange = 24f;
        ItemTurret block = item("vectors-heat", Items.copper, ammo, Items.graphite, far);
        block.range = 90f;
        block.trackingRange = 150f;
        block.rotateSpeed = 12f;
        block.reload = 16f;
        block.targetGround = false;
        block.heatRequirement = 10f;
        block.maxHeatEfficiency = 2f;
        block.activationTime = 25f;
        block.fogRadiusMultiplier = 0.5f;
        block.targetInterval = 3f;
        block.newTargetInterval = 25f;
        block.init();
        scenario("turret-heat", 103, () -> {
            ItemProbe b = ready(new ItemProbe(block), block, 1103);
            // What loading a world makes: the fog of each team, none yet.
            var fog = FogControl.class.getDeclaredField("fog");
            fog.setAccessible(true);
            fog.set(Vars.fogControl, java.lang.reflect.Array.newInstance(fog.getType().getComponentType(), 256));
            Vars.state.rules.fog = true;
            foe(UnitTypes.flare, false, false);
            foe(UnitTypes.horizon, false, false);
            foe(UnitTypes.dagger, true, false);
            b.placed();
            for(float amount : new float[]{0f, 4f, 10f, 15f, 35f}) for(int cheat = 0; cheat < 2; cheat++){
                b.heatReq = amount;
                cheats = cheat == 1;
                b.efficiency = 0.8f;
                b.updateEfficiencyMultiplier();
                row(STATE, b.efficiency);
            }
            cheats = false;
            b.heatReq = 0f;
            run(b, 320, new Item[]{Items.copper, Items.copper, Items.graphite}, i -> {
                heatIn = i % 80 < 10 ? 0f : 3f + i % 40;
                row(STATE, get(Turret.TurretBuild.class, "lastRangeChange", b));
            });
            Vars.state.rules.fog = false;
        });
    }

    static void heal() throws Throwable{
        Ammo ammo = new Ammo(3f, 12f, 120f);
        ammo.collidesTeam = true;
        ammo.healPercent = 5f;
        ammo.reloadMultiplier = 1.3f;
        ItemTurret block = item("vectors-heal", Items.silicon, ammo);
        block.range = 120f;
        block.reload = 25f;
        block.targetHealing = true;
        block.liquidCapacity = 15f;
        block.hasLiquids = true;
        block.coolant = block.consumeCoolant(0.2f);
        block.coolantMultiplier = 3f;
        block.init();
        scenario("turret-heal", 104, () -> {
            ItemProbe b = ready(new ItemProbe(block), block, 1104);
            foe(UnitTypes.dagger, true, false);
            for(int k = 0; k < 2; k++){
                Building hurt = put(Blocks.copperWall.newBuilding(), Blocks.copperWall, Team.sharded, 120f + k * 80f, 176f);
                hurt.health = 40f;
                indexed.add(hurt);
            }
            run(b, 220, new Item[]{Items.silicon}, i -> {
                foes.first().seen &= i % 90 < 45;
                if(i == 120) indexed.first().health = indexed.first().maxHealth;
                b.optionalEfficiency = i % 50 < 44 ? b.efficiency : 1f;
                if(i % 20 == 2 && i < 160){
                    b.handleLiquid(null, i < 100 ? Liquids.water : Liquids.cryofluid, i == 102 ? 0f : 3f);
                    if(i == 82) b.liquids.clear();
                }
                row(STATE, b.liquids.currentAmount());
            });
        });
    }

    static void always() throws Throwable{
        Ammo ammo = new Ammo(3f, 12f, 100f);
        ammo.targetMissiles = false;
        ItemTurret block = item("vectors-always", Items.copper, ammo);
        block.range = 100f;
        block.reload = 12f;
        block.alwaysShooting = true;
        block.predictTarget = false;
        block.targetAir = false;
        block.targetUnderBlocks = false;
        block.unitSort = UnitSorts.farthest;
        block.unitFilter = u -> u.type != UnitTypes.fortress;
        block.shoot = new ShootHelix();
        block.shootWarmupSpeed = 0.2f;
        block.init();
        scenario("turret-always", 105, () -> {
            ItemProbe b = ready(new ItemProbe(block), block, 1105);
            foe(UnitTypes.dagger, true, true);
            foe(UnitTypes.fortress, true, false);
            foe(UnitTypes.dagger, true, false);
            foe(UnitTypes.mace, true, false);
            foe(UnitTypes.flare, false, false);
            indexed.add(put(Blocks.conveyor.newBuilding(), Blocks.conveyor, Team.crux, 176f, 160f));
            indexed.add(put(Blocks.copperWall.newBuilding(), Blocks.copperWall, Team.crux, 176f, 176f));
            b.onProximityAdded();
            row(STATE, b.totalAmmo);
            cheats = true;
            b.onProximityAdded();
            row(STATE, b.totalAmmo);
            run(b, 160, new Item[]{Items.copper}, i -> {
                cheats = i % 60 < 20;
                if(i == 100) b.rotation = Float.NaN;
                if(i == 120) b.reloadCounter = Float.NaN;
                if(i > 90) foes.each(f -> f.seen = false);
            });
        });
    }

    static void controlled() throws Throwable{
        Ammo ammo = new Ammo(3f, 12f, 100f);
        ItemTurret block = item("vectors-controlled", Items.copper, ammo);
        block.range = 100f;
        block.reload = 12f;
        block.playerControllable = false;
        block.shoot = new ShootBarrel(){{ barrels = new float[]{-3f, 1.5f, 0f, 4f, -2.5f, 10f}; }};
        block.warmupMaintainTime = 5f;
        block.init();
        scenario("turret-controlled", 106, () -> {
            ItemProbe b = ready(new ItemProbe(block), block, 1106);
            Gunner gunner = (Gunner)b.unit;
            foe(UnitTypes.dagger, true, false);
            run(b, 220, new Item[]{Items.copper}, i -> {
                // Before it has ammo, a target is nothing to it.
                if(i == 0) b.control(LAccess.shootp, foes.first().unit, 0, 0, 0);
                if(i == 40) b.control(LAccess.shoot, 12.5, 30.25, 1, 0);
                if(i == 60) b.control(LAccess.shoot, 25, 21, 0, 0);
                if(i == 80) b.control(LAccess.shootp, foes.first().unit, 1, 0, 0);
                if(i == 100) b.control(LAccess.shootp, "none", 1, 0, 0);
                if(i == 110) b.control(LAccess.enabled, 0, 0, 0, 0);
                gunner.player = i >= 130 && i < 190;
                if(gunner.player){
                    gunner.aimX = 160f + in.range(60f);
                    gunner.aimY = 160f + in.range(60f);
                    gunner.isShooting = i % 30 < 20;
                }
                if(i == 140) b.control(LAccess.shoot, 1, 1, 1, 0);
                if(i == 150) b.control(LAccess.shootp, foes.first().unit, 1, 0, 0);
            });
        });
    }

    static void held(ItemTurret.ItemTurretBuild b){
        row(STATE, b.totalAmmo, b.ammo.size);
        for(var entry : b.ammo) row(STATE, Structs.indexOf(items, ((ItemTurret.ItemEntry)entry).item), entry.amount);
        row(STATE, Structs.indexOf(items, (Item)b.senseObject(LAccess.currentAmmoType)), Structs.indexOf(items, (Item)b.getAmmoContent()),
            b.senseObject(LAccess.type) == b.block, b.hasAmmo(), b.getAmmoFraction(), b.block.<ConsumeItemFilter>findConsumer(c -> c instanceof ConsumeItemFilter).efficiency(b));
    }

    static void ammo() throws Throwable{
        Ammo copper = new Ammo(3f, 12f, 100f), pyratite = new Ammo(3f, 12f, 100f), silicon = new Ammo(3f, 12f, 100f);
        copper.ammoMultiplier = 2.5f;
        pyratite.ammoMultiplier = 0.4f;
        silicon.ammoMultiplier = 5f;
        ItemTurret block = item("vectors-ammo", Items.copper, copper, Items.pyratite, pyratite, Items.silicon, silicon);
        block.maxAmmo = 30;
        block.ammoPerShot = 3;
        block.init();
        scenario("turret-ammo", 107, () -> {
            ItemProbe b = ready(new ItemProbe(block), block, 1107);
            b.potentialEfficiency = 1f;
            held(b);
            for(int i = 0; i < 120; i++){
                Item item = items[in.random(3)];
                cheats = i % 40 > 36;
                int amount = in.random(1, 6);
                row(STATE, b.acceptItem(null, item), b.acceptStack(item, amount, null));
                if(i % 5 == 0) b.handleStack(item, b.acceptStack(item, amount, null), null);
                else if(b.acceptItem(null, item) || i % 30 == 7) b.handleItem(null, item);
                if(i % 3 == 1 && b.hasAmmo()) row(STATE, b.useAmmo() == block.ammoTypes.get(items[0]), b.peekAmmo() == null);
                if(i % 25 == 3) row(STATE, b.removeStack(item, 2));
                held(b);
            }
            cheats = false;
            b.rotation = 77.5f;
            b.reloadCounter = 3.25f;
            saved(b);
            for(int revision : new int[]{0, 1, 2}){
                // Without the ammo, whose ids were a byte before revision 2: what an old save could have held.
                ItemProbe other = quiet(() -> new ItemProbe(block));
                put(other, block, Team.sharded, 160f, 160f);
                other.handleItem(null, Items.silicon);
                var bytes = new ByteArrayOutputStream();
                var write = new Writes(new DataOutputStream(bytes));
                if(revision > 0){ write.f(4.5f); write.f(33f); }
                write.b(3);
                for(int id : new int[]{Items.silicon.id, Items.coal.id, Items.copper.id}){
                    if(revision < 2) write.b(id); else write.s(id);
                    write.s(id == Items.copper.id ? 90 : 7);
                }
                other.read(new Reads(new DataInputStream(new ByteArrayInputStream(bytes.toByteArray()))), (byte)revision);
                other.potentialEfficiency = 1f;
                row(STATE, other.rotation, other.reloadCounter);
                held(other);
            }
            var bytes = new ByteArrayOutputStream();
            b.health = 123f;
            b.writeAll(new Writes(new DataOutputStream(bytes)));
            ItemProbe other = quiet(() -> new ItemProbe(block));
            put(other, block, Team.sharded, 160f, 160f);
            other.rotation = 12f;
            other.reloadCounter = 1f;
            other.readSync(new Reads(new DataInputStream(new ByteArrayInputStream(bytes.toByteArray()))), b.version());
            row(STATE, other.rotation, other.reloadCounter, other.health, other.totalAmmo);
            // Placed facing a way, it starts turned that way.
            other.tile.build = other;
            ((Building)other).rotation = 3;
            block.placeEnded(other.tile, null, 3, null);
            row(STATE, other.rotation);
            block.rotate = false;
            ((Building)other).rotation = 1;
            block.placeEnded(other.tile, null, 1, null);
            row(STATE, other.rotation);
        });
    }

    static void power() throws Throwable{
        Ammo ammo = new Ammo(0f, 40f, 90f);
        PowerTurret block = dressed(new PowerTurret("vectors-power"));
        block.shootType = ammo;
        block.range = 90f;
        block.reload = 20f;
        block.consumePower(2f);
        block.rotateSpeed = 15f;
        block.heatRequirement = 4f;
        block.init();
        PowerTurret cold = dressed(new PowerTurret("vectors-power-cold"));
        cold.shootType = ammo;
        cold.reload = 20f;
        cold.init();
        scenario("turret-power", 108, () -> {
            PowerProbe b = ready(new PowerProbe(block), block, 1108);
            foe(UnitTypes.dagger, true, false);
            for(int i = 0; i < 140; i++){
                tick();
                field(i);
                efficient(b, i);
                heatIn = i % 40;
                b.power.status = b.efficiency;
                b.updateTile();
                state(b);
                if(i % 10 == 5) asked(b);
            }
            PowerProbe other = ready(new PowerProbe(cold), cold, 1109);
            asked(other);
            row(STATE, other.power != null, other.useAmmo() == ammo, b.useAmmo() == ammo);
            b.power = null;
            asked(b);
        });
    }

    static class ProbeFire extends Fire{
        ProbeFire(int x, int y){
            tile = Vars.world.tile(x, y);
            lifetime = 100f;
            set(tile.worldx(), tile.worldy());
        }
        @Override public boolean isAdded(){ return true; }
    }

    static void liquid() throws Throwable{
        Ammo water = new Ammo(3f, 1f, 90f), slag = new Ammo(3f, 6f, 90f);
        water.ammoMultiplier = 0.4f;
        slag.ammoMultiplier = 3f;
        LiquidTurret block = dressed(new LiquidTurret("vectors-liquid"));
        block.ammo(Liquids.water, water, Liquids.slag, slag);
        block.range = 60f;
        block.reload = 5f;
        block.liquidCapacity = 20f;
        block.init();
        scenario("turret-liquid", 109, () -> {
            LiquidProbe b = ready(new LiquidProbe(block), block, 1110);
            foe(UnitTypes.dagger, true, false);
            Vars.world.tile(16, 16).build = null;
            put(Blocks.copperWall.newBuilding(), Blocks.copperWall, Team.crux, 176f, 160f);
            put(Blocks.copperWall.newBuilding(), Blocks.copperWall, Team.sharded, 168f, 184f);
            Liquid[] fed = {Liquids.water, Liquids.water, Liquids.slag, Liquids.water};
            ProbeFire[] burning = quiet(() -> new ProbeFire[]{new ProbeFire(16, 18), new ProbeFire(24, 23), new ProbeFire(22, 20), new ProbeFire(20, 20), new ProbeFire(21, 23)});
            for(int i = 0; i < 260; i++){
                tick();
                field(i);
                efficient(b, i);
                // The fires come one at a time, the nearest last, and then go out.
                if(i >= 40 && i % 15 == 0 && (i - 40) / 15 < burning.length) Fires.register(burning[(i - 40) / 15]);
                if(i == 118) burning[4].time = 200f;
                if(i == 180) for(ProbeFire fire : burning) Fires.remove(fire.tile);
                for(Liquid liquid : new Liquid[]{Liquids.water, Liquids.slag, Liquids.oil}) row(STATE, b.acceptLiquid(null, liquid));
                Liquid liquid = fed[(i / 65) % 4];
                if(i % 4 == 0 && b.acceptLiquid(null, liquid)) b.handleLiquid(null, liquid, 4f);
                // A shot's worth more or less, now and then.
                if(i % 11 == 5) b.liquids.set(b.liquids.current(), in.random(4f));
                if(i == 200){ b.liquids.clear(); b.liquids.add(Liquids.oil, 1f); }
                block.extinguish = i < 122 || i > 126;
                cheats = i % 90 > 80;
                b.updateTile();
                state(b);
                row(STATE, b.liquids.currentAmount(), b.shouldActiveSound(), b.getAmmoFraction(), b.senseObject(LAccess.currentAmmoType) == Liquids.slag,
                    b.getAmmoContent() == null, b.acceptItem(null, Items.copper), b.hasAmmo());
            }
        });
    }
}

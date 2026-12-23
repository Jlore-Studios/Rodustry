// Rodustry: original file (GPL-3.0).
// The defense lane's test vectors for the turrets that hold on to something: a beam's bullet, a bullet to shoot down, a
// unit to pull, or payloads (docs/LANES.md), written to RODUSTRY_OUT/vectors/defense-beams.json. Run it as
// VectorsDefense.java is run, along with it and VectorsDefenseTurrets.java, since it shares their probes.
// tests/core/world/blocks/defense/turrets/BeamVectors.spec.luau has the same scenarios, in the same order.
package rodustry;

import arc.func.*;
import arc.graphics.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.entities.*;
import mindustry.entities.bullet.*;
import mindustry.entities.pattern.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.logic.*;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.defense.turrets.*;
import mindustry.world.blocks.payloads.*;
import org.junit.jupiter.api.*;

import java.io.*;

import static rodustry.VectorsDefense.*;
import static rodustry.VectorsDefenseTurrets.*;

public class VectorsDefenseBeams{
    @Test
    public void write() throws Throwable{
        VectorsDefense.launch("defense-beams", VectorsDefenseBeams::beams);
    }

    static String beams() throws Throwable{
        open();
        laser(false);
        laser(true);
        continuous(false);
        continuous(true);
        continuousLiquid();
        payload();
        pointDefense(false);
        pointDefense(true);
        tractor(false);
        tractor(true);
        return file.toString();
    }

    /** A bullet that says whether it is there. */
    static class Held extends ProbeBullet{
        boolean here = true;
        Held(BulletType type, Team team, float x, float y, float damage){ super(type, team, x, y, damage); }
        @Override public boolean isAdded(){ return here; }
        @Override public float damageMultiplier(){ return 1.25f; }
        @Override public void remove(){ super.remove(); here = false; }
    }

    static Seq<Held> held = new Seq<>();

    static Bullet hold(BulletType type, Entityc owner, Team team, float x, float y, float angle, float lifetimeScl, float aimX, float aimY){
        Held out = quiet(() -> new Held(type, team, x, y, type.damage));
        out.owner = owner;
        out.vel.trns(angle, 2f);
        out.lifetime = type.lifetime * lifetimeScl;
        out.aimX = aimX;
        out.aimY = aimY;
        held.add(out);
        return out;
    }

    static class Beam extends Ammo{
        Beam(float speed, float damage, float range){ super(speed, damage, range); }

        @Override
        public Bullet create(Entityc owner, Entityc shooter, Team team, float x, float y, float angle, float damage, float velocityScl,
            float lifetimeScl, Object data, Mover mover, float aimX, float aimY, Teamc target){
            super.create(owner, shooter, team, x, y, angle, damage, velocityScl, lifetimeScl, data, mover, aimX, aimY, target);
            return hold(this, owner, team, x, y, angle, lifetimeScl, aimX, aimY);
        }
    }

    /** One of upstream's own continuous types, for its damage interval. */
    static class LongBeam extends ContinuousBulletType{
        {
            shootEffect = smokeEffect = Fx.none;
            speed = 0f;
        }

        @Override
        public Bullet create(Entityc owner, Entityc shooter, Team team, float x, float y, float angle, float damage, float velocityScl,
            float lifetimeScl, Object data, Mover mover, float aimX, float aimY, Teamc target){
            return hold(this, owner, team, x, y, angle, lifetimeScl, aimX, aimY);
        }
    }

    static void beam(Seq<Turret.BulletEntry> bullets){
        row(STATE, bullets.size);
        for(var entry : bullets){
            Bullet b = entry.bullet;
            row(STATE, held.indexOf((Held)b), entry.x, entry.y, entry.rotation, entry.life, b.x, b.y, b.vel.x, b.vel.y, b.time, b.keepAlive, b.aimX, b.aimY, b.damage);
            b.keepAlive = false;
        }
    }

    /** Now and then, what ends a beam before its time. */
    static void ends(int i, Seq<Turret.BulletEntry> bullets){
        if(bullets.isEmpty()) return;
        Bullet b = bullets.first().bullet;
        if(i % 100 == 45) ((Held)b).here = false;
        if(i % 100 == 70) b.owner = null;
        if(i % 100 == 95) b.type = null;
    }

    static class LaserProbe extends LaserTurret.LaserTurretBuild{
        LaserProbe(LaserTurret block){ block.super(); }
        @Override public boolean cheating(){ return cheats; }
    }

    static void laser(boolean wet) throws Throwable{
        Beam beam = new Beam(0f, 30f, 120f);
        beam.lifetime = 50f;
        beam.optimalLifeFract = 0.4f;
        LaserTurret block = dressed(new LaserTurret("vectors-laser-" + wet));
        block.shootType = beam;
        block.range = 120f;
        block.reload = 30f;
        block.shootDuration = 25f;
        block.firingMoveFract = 0.4f;
        block.rotateSpeed = 9f;
        block.shootX = 1f;
        block.minWarmup = 0.2f;
        block.consumePower(3f);
        block.shoot = new ShootBarrel(){{ barrels = new float[]{-3f, 1.5f, 5f, 3f, 2f, -5f}; shots = 2; shotDelay = wet ? 4f : 0f; }};
        if(wet){
            block.liquidCapacity = 30f;
            block.hasLiquids = true;
            block.coolantMultiplier = 2f;
            block.consumeCoolant(0.4f).update(false);
        }
        block.init();
        scenario("laser-" + wet, wet ? 201 : 200, () -> {
            held.clear();
            LaserProbe b = ready(new LaserProbe(block), block, 1200);
            row(STATE, block.coolant != null);
            foe(UnitTypes.dagger, true, false);
            foe(UnitTypes.flare, false, false);
            b.placed();
            for(int i = 0; i < 260; i++){
                tick();
                if(i == 60) b.applyBoost(1.5f, 100f);
                field(i);
                efficient(b, i);
                b.power.status = b.efficiency;
                cheats = i % 90 > 75;
                if(wet && i % 5 == 0 && i % 130 < 100) b.liquids.add(i < 130 ? Liquids.water : Liquids.cryofluid, 1.5f);
                ends(i, b.bullets);
                b.updateTile();
                state(b);
                beam(b.bullets);
                if(wet) row(STATE, b.liquids.currentAmount());
                if(i % 10 == 5) asked(b);
            }
        });
    }

    static class ContinuousProbe extends ContinuousTurret.ContinuousTurretBuild{
        ContinuousProbe(ContinuousTurret block){ block.super(); }
        @Override public boolean cheating(){ return cheats; }
    }

    static void continuous(boolean wet) throws Throwable{
        BulletType beam = wet ? new Beam(0f, 30f, 120f) : new LongBeam();
        beam.damage = 30f;
        beam.lifetime = 40f;
        beam.optimalLifeFract = 0.6f;
        ContinuousTurret block = dressed(new ContinuousTurret("vectors-continuous-" + wet));
        block.shootType = beam;
        block.range = 110f;
        block.rotateSpeed = 6f;
        block.shootY = 3f;
        block.recoil = 2.5f;
        block.minWarmup = 0.3f;
        if(wet){
            block.aimChangeSpeed = 1.5f;
            block.scaleDamageEfficiency = true;
            block.liquidCapacity = 10f;
            block.consumeLiquid(Liquids.water, 0.1f);
            block.shoot = new ShootBarrel(){{ barrels = new float[]{-3f, 1.5f, 5f, 3f, 2f, -5f}; shots = 2; }};
        }
        block.init();
        scenario("continuous-" + wet, wet ? 203 : 202, () -> {
            held.clear();
            ContinuousProbe b = ready(new ContinuousProbe(block), block, 1202);
            row(STATE, b.lastLength);
            foe(UnitTypes.dagger, true, false);
            foe(UnitTypes.flare, false, false);
            for(int i = 0; i < 240; i++){
                tick();
                if(i == 60) b.applyBoost(1.5f, 100f);
                field(i);
                efficient(b, i);
                if(i % 30 > 20) b.efficiency *= 1.6f;
                if(wet && i % 8 == 0) b.liquids.set(Liquids.water, i % 80 / 8f);
                ends(i, b.bullets);
                b.updateTile();
                state(b);
                beam(b.bullets);
                row(STATE, b.lastLength, b.useAmmo() == beam, b.peekAmmo() == beam);
                if(i % 10 == 5) asked(b);
            }
            saved(b);
            ContinuousProbe other = quiet(() -> new ContinuousProbe(block));
            put(other, block, Team.sharded, 160f, 160f);
            for(int revision = 1; revision < 4; revision += 2){
                other.read(new Reads(new DataInputStream(new ByteArrayInputStream(new byte[]{64, 0, 0, 0, 65, 0, 0, 0, 66, 0, 0, 0}))), (byte)revision);
                row(STATE, other.reloadCounter, other.rotation, other.lastLength);
            }
        });
    }

    static class SprayProbe extends ContinuousLiquidTurret.ContinuousLiquidTurretBuild{
        SprayProbe(ContinuousLiquidTurret block){ block.super(); }
        @Override public boolean cheating(){ return cheats; }
    }

    static void continuousLiquid() throws Throwable{
        Beam water = new Beam(0f, 3f, 80f), slag = new Beam(0f, 8f, 80f);
        water.ammoMultiplier = 0.7f;
        water.rangeChange = 12f;
        slag.ammoMultiplier = 2f;
        water.lifetime = slag.lifetime = 40f;
        ContinuousLiquidTurret block = dressed(new ContinuousLiquidTurret("vectors-continuous-liquid"));
        block.shootEffect = new ProbeEffect(15);
        block.smokeEffect = new ProbeEffect(16);
        block.ammo(Liquids.water, water, Liquids.slag, slag);
        block.range = 90f;
        block.rotateSpeed = 8f;
        block.liquidConsumed = 0.25f;
        block.liquidCapacity = 8f;
        block.init();
        scenario("continuous-liquid", 204, () -> {
            held.clear();
            SprayProbe b = ready(new SprayProbe(block), block, 1204);
            foe(UnitTypes.dagger, true, false);
            foe(UnitTypes.flare, false, false);
            Liquid[] fed = {Liquids.water, Liquids.slag, Liquids.oil, Liquids.water};
            for(int i = 0; i < 280; i++){
                tick();
                field(i);
                efficient(b, i);
                for(Liquid liquid : new Liquid[]{Liquids.water, Liquids.slag, Liquids.oil}) row(STATE, b.acceptLiquid(null, liquid));
                Liquid liquid = fed[(i / 70) % 4];
                if(i % 70 < 45 && i % 3 == 0 && b.acceptLiquid(null, liquid)) b.handleLiquid(null, liquid, 0.9f);
                // What none of its bullets take, as a payload could have held it.
                if(i == 140){ b.liquids.clear(); b.liquids.add(Liquids.oil, 1f); }
                if(i == 160) b.liquids.clear();
                b.liquids.remove(b.liquids.current(), Math.min(0.25f, b.liquids.currentAmount()));
                ends(i, b.bullets);
                b.updateTile();
                state(b);
                beam(b.bullets);
                row(STATE, b.liquids.currentAmount(), b.hasCorrectAmmo(), b.hasAmmo(), b.shouldActiveSound(), b.getAmmoFraction(),
                    b.getAmmoContent() == Liquids.slag, b.getAmmoContent() == null, b.senseObject(LAccess.currentAmmoType) == Liquids.water,
                    b.useAmmo() == b.peekAmmo(), b.peekAmmo() == null, b.acceptItem(null, Items.copper));
                if(i % 10 == 5) asked(b);
            }
        });
    }

    static class PayloadProbe extends PayloadAmmoTurret.PayloadTurretBuild{
        PayloadProbe(PayloadAmmoTurret block){ block.super(); }
        @Override protected void handleBullet(Bullet bullet, float x, float y, float angle){ row(CALL, HANDLE, x, y, angle); }
        @Override public boolean cheating(){ return cheats; }
    }

    static void payload() throws Throwable{
        Ammo light = new Ammo(4f, 30f, 120f), heavy = new Ammo(3f, 80f, 120f);
        PayloadAmmoTurret block = dressed(new PayloadAmmoTurret("vectors-payload"));
        block.ammo(Blocks.copperWall, light, Blocks.titaniumWall, heavy);
        block.range = 120f;
        block.reload = 14f;
        block.rotateSpeed = 12f;
        block.maxAmmo = 4;
        block.init();
        // The map hands its keys back by their address, so a run's order is its own.
        var keys = PayloadAmmoTurret.class.getDeclaredField("ammoKeys");
        keys.setAccessible(true);
        keys.set(block, new mindustry.ctype.UnlockableContent[]{Blocks.copperWall, Blocks.titaniumWall});
        scenario("payload", 205, () -> {
            PayloadProbe b = ready(new PayloadProbe(block), block, 1205);
            foe(UnitTypes.dagger, true, false);
            foe(UnitTypes.flare, false, false);
            Block[] walls = {Blocks.titaniumWall, Blocks.copperWall, Blocks.thoriumWall};
            for(int i = 0; i < 200; i++){
                tick();
                field(i);
                efficient(b, i);
                if(i % 6 == 2 && i % 80 < 60){
                    Block wall = walls[in.random(2)];
                    Payload payload = quiet(() -> new BuildPayload(wall, Team.sharded));
                    boolean takes = b.acceptPayload(null, payload);
                    row(STATE, takes);
                    if(takes) b.handlePayload(null, payload);
                }
                cheats = i % 50 > 45;
                b.updateTile();
                state(b);
                row(STATE, b.payloads.total(), b.getPayloads() == b.payloads, b.currentAmmo() == null, b.currentAmmo() == Blocks.copperWall,
                    b.getAmmoContent() == b.currentAmmo(), b.peekAmmo() == heavy, b.peekAmmo() == light,
                    block.consumers[0].efficiency(b));
                if(i % 10 == 5) asked(b);
            }
            b.payloads.clear();
            row(STATE, b.useAmmo() == null, b.peekAmmo() == null, b.getAmmoContent() == null);
            b.payloads.add(Blocks.titaniumWall, 2);
            // One kind, since the order of more is again the map's.
            saved(b);
            b.payloads.add(Blocks.copperWall, 1);
            b.payloads.add(Blocks.thoriumWall, 1);
            var bytes = new ByteArrayOutputStream();
            b.write(new Writes(new DataOutputStream(bytes)));
            PayloadProbe other = quiet(() -> new PayloadProbe(block));
            put(other, block, Team.sharded, 160f, 160f);
            other.read(new Reads(new DataInputStream(new ByteArrayInputStream(bytes.toByteArray()))), b.version());
            row(STATE, other.payloads.total(), other.payloads.get(Blocks.titaniumWall), other.payloads.get(Blocks.thoriumWall));
        });
    }

    /** The bullets, by where they were asked for. */
    static class Flying extends ProbeGroup<Bullet>{
        Flying(){ super(Bullet.class); }

        @Override
        public Seq<Bullet> intersect(float x, float y, float width, float height){
            row(CALL, INTERSECT, x, y, width, height);
            return list.copy();
        }
    }

    /** What a turret without a unit starts with. */
    static <T extends Building> T bare(T build, Block block, int seed) throws Throwable{
        put(build, block, Team.sharded, 160f, 160f);
        foes.clear();
        indexed.clear();
        Mathf.rand.setSeed(seed);
        Time.clear();
        Time.setInternalTime(0);
        return build;
    }

    static void pointDefense(boolean wet) throws Throwable{
        PointDefenseTurret block = new PointDefenseTurret("vectors-point-defense-" + wet);
        block.range = 90f;
        block.reload = 7f;
        block.rotateSpeed = 12f;
        block.shootCone = 8f;
        block.bulletDamage = 25f;
        block.shootLength = 4.5f;
        block.color = Color.valueOf("12345678");
        block.beamEffect = new ProbeEffect(20);
        block.shootEffect = new ProbeEffect(21);
        block.hitEffect = new ProbeEffect(22);
        block.coolEffect = new ProbeEffect(14);
        block.shootSound = new ProbeSound();
        if(wet){
            block.liquidCapacity = 30f;
            block.hasLiquids = true;
            block.coolant = block.consumeCoolant(0.3f);
        }
        block.init();
        scenario("point-defense-" + wet, wet ? 207 : 206, () -> {
            Flying flying = new Flying();
            Groups.bullet = flying;
            Vars.state.rules.blockDamageMultiplier = 1.2f;
            var b = bare(block.new PointDefenseBuild(), block, 1206);
            BulletType plain = new BulletType(), tough = new BulletType();
            tough.hittable = false;
            for(int i = 0; i < 240; i++){
                tick();
                efficient(b, i);
                b.optionalEfficiency = b.efficiency;
                if(i % 12 == 0){
                    flying.list.clear();
                    for(int k = 0; k < 4; k++){
                        BulletType type = in.chance(0.2) ? tough : plain;
                        Team team = in.chance(0.2) ? Team.sharded : Team.crux;
                        float x = 160f + in.range(100f), y = 160f + in.range(100f), damage = in.random(1f, 80f);
                        flying.list.add(quiet(() -> new Held(type, team, x, y, damage)));
                    }
                }
                if(b.target != null){
                    if(i % 40 == 17) ((Held)b.target).here = false;
                    if(i % 40 == 27) b.target.team = Team.sharded;
                    if(i % 80 == 37) b.target.type = tough;
                    if(i % 80 == 77){
                        // A bullet given back to its pool has no type, and is in no group.
                        flying.list.remove(b.target);
                        b.target.type = null;
                    }
                }
                if(wet && i % 5 == 0) b.liquids.add(Liquids.water, 1.2f);
                b.updateTile();
                row(STATE, b.target == null ? -1 : flying.list.indexOf(b.target), b.target == null ? 0f : b.target.damage, b.rotation, b.reloadCounter,
                    b.shouldConsume(), b.estimateDps(), b.range(), b.buildRotation(), wet ? b.liquids.currentAmount() : 0f);
            }
            saved(b);
            b.read(new Reads(new DataInputStream(new ByteArrayInputStream(new byte[]{66, 0, 0, 0}))), (byte)0);
            row(STATE, b.rotation);
            Vars.state.rules.blockDamageMultiplier = 1f;
        });
    }

    static void tractor(boolean wet) throws Throwable{
        TractorBeamTurret block = new TractorBeamTurret("vectors-tractor-" + wet);
        block.range = 110f;
        block.rotateSpeed = 11f;
        block.force = 4f;
        block.targetGround = wet;
        block.shootSound = new ProbeSound();
        block.coolEffect = new ProbeEffect(14);
        if(wet){
            block.scaledForce = 6f;
            block.damage = 0.3f;
            block.status = StatusEffects.burning;
            block.statusDuration = 40f;
            block.statusChance = 0.4f;
            block.liquidCapacity = 30f;
            block.hasLiquids = true;
            block.coolant = block.consumeCoolant(0.3f);
        }else{
            block.activationTime = 20f;
        }
        block.init();
        scenario("tractor-" + wet, wet ? 209 : 208, () -> {
            Vars.state.rules.blockDamageMultiplier = 1.2f;
            var b = bare(block.new TractorBeamBuild(), block, 1208);
            foe(UnitTypes.dagger, true, false);
            foe(UnitTypes.flare, false, false);
            foe(UnitTypes.horizon, false, false);
            b.placed();
            for(int i = 0; i < 260; i++){
                tick();
                if(i == 60) b.applyBoost(1.5f, 100f);
                field(i);
                efficient(b, i);
                if(i % 50 == 30) b.efficiency = 0.02f;
                if(b.target != null && i % 60 == 57) b.target.team = Team.sharded;
                if(b.target != null && i % 60 == 59) for(Foe foe : foes) foe.unit.team = Team.crux;
                if(wet && i % 5 == 0 && i % 130 < 100) b.liquids.add(i < 130 ? Liquids.water : Liquids.cryofluid, 1.2f);
                b.updateTile();
                row(STATE, which(b.target), b.rotation, b.lastX, b.lastY, b.strength, b.any, b.coolantMultiplier, b.activationTimer,
                    b.shouldConsume(), b.estimateDps(), b.status().ordinal(), wet ? b.liquids.currentAmount() : 0f);
            }
            saved(b);
            b.read(new Reads(new DataInputStream(new ByteArrayInputStream(new byte[]{66, 0, 0, 0}))), (byte)0);
            row(STATE, b.rotation);
            Vars.state.rules.blockDamageMultiplier = 1f;
        });
    }
}

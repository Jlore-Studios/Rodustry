// Rodustry: original file (GPL-3.0).
// The bullets lane's test vectors (docs/LANES.md): what upstream's status effects, damage and bullets do for fixed
// inputs, written to RODUSTRY_OUT/vectors/bullets-<name>.json. Run it as Vectors.java is run:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsBullets.java
//
// Floats are written as their bits (Float.floatToRawIntBits), so the specs compare them exactly.
package rodustry;

import arc.*;
import arc.files.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import arc.util.pooling.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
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
            rows.add(row(damage, armor, mindustry.entities.Damage.applyArmor(damage, armor), mult, mindustry.entities.Damage.applyArmor(damage, armor * mult)));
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
}

// Rodustry: original file (GPL-3.0).
// Test vectors for the payloads lane: what upstream's payload, unit and campaign blocks do in a small headless world,
// written to RODUSTRY_OUT/vectors/payloadblocks.json, unitblocks.json and campaignblocks.json. tests/worldreplay.luau
// replays each scenario in the port and holds it to these numbers bit for bit.
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsPayloads.java
//
// A scenario is a list of ops, run here as they are listed (Scenario's methods) and again by the replay. "step" runs n
// ticks of a fixed delta and samples every so many: each sample is every building in Groups.build's order as
// [x, y, block, bytes, watched], where bytes are what writeAll writes (so a carried payload's whole state is in them) and
// watched are the values of the fields the scenario names for that block, which a save doesn't hold. A float is its bits
// as an unsigned int, a Building its [tile x, tile y], a Payload its content's name, content its name, an enum its
// name, a Unit its id. A scenario that watches units also samples each unit in Groups.unit's order as [id, type, x, y,
// rotation, health, team]. "id" is the entity id a scenario starts from, the same in the replay.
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
import mindustry.*;
import mindustry.ai.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.entities.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.gen.*;
import mindustry.graphics.Layer;
import mindustry.graphics.Shaders;
import mindustry.logic.*;
import mindustry.net.Net;
import mindustry.type.*;
import mindustry.world.*;
import mindustry.world.blocks.*;
import mindustry.world.blocks.environment.*;
import mindustry.world.blocks.payloads.*;
import mindustry.world.blocks.units.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

import static mindustry.Vars.*;

public class VectorsPayloads{
    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        launch();
        java.nio.file.Files.write(dir.resolve("payloadblocks.json"), payloadBlocks().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("unitblocks.json"), unitBlocks().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("campaignblocks.json"), campaignBlocks().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("payloaddraws.json"), Draws.payloads().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("unitdraws.json"), Draws.units().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("campaigndraws.json"), Draws.campaign().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("payloadrevisions.json"), revisions().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("unitorders.json"), unitOrders().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("acceleratorlaunch.json"), acceleratorLaunch().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("unitoutputs.json"), unitOutputs().getBytes(StandardCharsets.UTF_8));
        // The other recorders have these as they left them.
        String thousands = UI.thousands, millions = UI.millions, billions = UI.billions;
        var outlined = mindustry.ui.Styles.outlineLabel;
        java.nio.file.Files.write(dir.resolve("blockmenus.json"), blockMenus().getBytes(StandardCharsets.UTF_8));
        java.nio.file.Files.write(dir.resolve("blockbars.json"), blockBars().getBytes(StandardCharsets.UTF_8));
        UI.thousands = thousands;
        UI.millions = millions;
        UI.billions = billions;
        mindustry.ui.Styles.outlineLabel = outlined;
    }

    /** Starts Mindustry headless, as ParityRun does, then stops its loop so this thread steps it. */
    static void launch() throws Throwable{
        boolean[] begins = {false};
        Throwable[] error = {null};

        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-vectors").toFile()));
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                headless = true;
                net = new Net(null);
                tree = new FileTree();
                Vars.init();
                world = new World();
                content.createBaseContent();
                add(logic = new Logic());
                add(netServer = new NetServer());
                content.init();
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
            if(error[0] != null) throw error[0];
            Thread.sleep(10);
        }
        Thread.sleep(100);
    }

    static String quote(String s){
        return "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n") + "\"";
    }

    static String bits(float f){
        return Long.toString(Float.floatToIntBits(f) & 0xffffffffL);
    }

    static Block block(String name){
        Block found = content.block(name);
        if(found == null || !found.name.equals(name)) throw new IllegalArgumentException("no block " + name);
        return found;
    }

    static UnlockableContent named(ContentType type, String name){
        UnlockableContent found = content.getByName(type, name);
        if(found == null) throw new IllegalArgumentException("no " + type + " " + name);
        return found;
    }

    static class Scenario{
        final StringBuilder json = new StringBuilder();
        final Map<String, String[]> watch = new LinkedHashMap<>();
        boolean first = true;
        int tick = 0;
        boolean units = false;
        static int count = 0;

        Scenario(String name, int w, int h){
            logic.reset();
            Groups.clear();
            emptyPools();
            created.clear();
            Time.setInternalTime(0);
            Time.time = 0f;
            Time.delta = 1f;
            Mathf.rand.setSeed(20261223L);
            // The next lightning's seed, which counts up all game.
            try{
                Field seed = mindustry.entities.Lightning.class.getDeclaredField("lastSeed");
                seed.setAccessible(true);
                seed.setInt(null, 0);
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
            int id = ++count * 1000000;
            EntityGroup.checkNextId(id - 1);
            Tiles tiles = world.resize(w, h);
            world.beginMapLoad();
            tiles.fill();
            for(Tile tile : tiles) tile.setFloor(block("stone").asFloor());
            world.endMapLoad();
            state.set(GameState.State.playing);
            json.append("{\"name\": ").append(quote(name)).append(", \"w\": ").append(w).append(", \"h\": ").append(h)
                .append(", \"id\": ").append(id)
                .append(", \"ops\": [\n");
        }

        /** Empties arc's pools: a new entity takes an id and one from a pool doesn't, whatever an earlier scenario left. */
        static void emptyPools(){
            Groups.updatePooling();
            try{
                Field pools = arc.util.pooling.Pools.class.getDeclaredField("typePools");
                pools.setAccessible(true);
                ((ObjectMap<?, ?>)pools.get(null)).clear();
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
        }

        /** The fields of a block's buildings that each sample holds beside their save bytes. */
        Scenario watch(String block, String... fields){
            watch.put(block, fields);
            StringJoiner names = new StringJoiner(", ", "[", "]");
            for(String f : fields) names.add(quote(f));
            op("watch", "\"block\": " + quote(block) + ", \"fields\": " + names);
            return this;
        }

        Scenario watchUnits(){
            units = true;
            op("watchUnits", "");
            return this;
        }

        void op(String name, String args){
            if(!first) json.append(",\n");
            first = false;
            json.append("{\"op\": ").append(quote(name)).append(args.isEmpty() ? "" : ", " + args).append("}");
        }

        static String at(int x, int y){
            return "\"x\": " + x + ", \"y\": " + y;
        }

        static Building build(int x, int y){
            Building b = world.build(x, y);
            if(b == null) throw new IllegalArgumentException("no building at " + x + ", " + y);
            return b;
        }

        /** A rule, by its field's name. */
        void rule(String name, Object value) throws Exception{
            Rules.class.getField(name).set(state.rules, value);
            op("rule", "\"name\": " + quote(name) + ", \"value\": " + (value instanceof Float f ? "{\"f\": " + bits(f) + "}" : value));
        }

        /** Everything consumed is free for this team, so its blocks run at full efficiency. */
        void cheat(Team team){
            state.rules.teams.get(team).cheat = true;
            op("cheat", "\"team\": " + team.id);
        }

        void place(String name, int x, int y, int rotation, Team team){
            world.tile(x, y).setBlock(block(name), team, rotation);
            op("place", "\"block\": " + quote(name) + ", " + at(x, y) + ", \"rot\": " + rotation + ", \"team\": " + team.id);
        }

        void place(String name, int x, int y, int rotation){
            place(name, x, y, rotation, Team.sharded);
        }

        void remove(int x, int y){
            world.tile(x, y).remove();
            op("remove", at(x, y));
        }

        void config(int x, int y, Object value){
            build(x, y).configured(null, value);
            String text;
            if(value == null) text = "null";
            else if(value instanceof Block b) text = "{\"block\": " + quote(b.name) + "}";
            else if(value instanceof UnitType u) text = "{\"unit\": " + quote(u.name) + "}";
            else if(value instanceof Item i) text = "{\"item\": " + quote(i.name) + "}";
            else if(value instanceof Point2 p) text = "{\"point\": [" + p.x + ", " + p.y + "]}";
            else if(value instanceof Integer i) text = "{\"int\": " + i + "}";
            else if(value instanceof UnitCommand c) text = "{\"command\": " + quote(c.name) + "}";
            else throw new IllegalArgumentException("config " + value);
            op("config", at(x, y) + ", \"value\": " + text);
        }

        void enabled(int x, int y, boolean on){
            build(x, y).enabled = on;
            op("enabled", at(x, y) + ", \"value\": " + on);
        }

        /** What a logic processor's control instruction does. */
        void control(int x, int y, LAccess type, double p1){
            build(x, y).control(type, p1, 0, 0, 0);
            op("control", at(x, y) + ", \"type\": " + quote(type.name()) + ", \"p1\": " + p1);
        }

        void items(int x, int y, String item, int amount){
            build(x, y).items.add((Item)named(ContentType.item, item), amount);
            op("items", at(x, y) + ", \"item\": " + quote(item) + ", \"amount\": " + amount);
        }

        void liquid(int x, int y, String liquid, float amount){
            build(x, y).liquids.add((Liquid)named(ContentType.liquid, liquid), amount);
            op("liquid", at(x, y) + ", \"liquid\": " + quote(liquid) + ", \"amount\": " + bits(amount));
        }

        /** Whether a building takes an item, a liquid or a payload from itself, which neither side changes. */
        void accepts(int x, int y, String kind, String name){
            Building b = build(x, y);
            boolean result = switch(kind){
                case "item" -> b.acceptItem(b, (Item)named(ContentType.item, name));
                case "liquid" -> b.acceptLiquid(b, (Liquid)named(ContentType.liquid, name));
                default -> b.acceptPayload(b, new BuildPayload(block(name), b.team));
            };
            op("accepts", at(x, y) + ", \"kind\": " + quote(kind) + ", \"name\": " + quote(name) + ", \"out\": " + result);
        }

        /** Hands a building a new block as a payload, from another building (or itself), if it accepts it. */
        void payload(int x, int y, int sx, int sy, String name, Object... fill){
            Building to = build(x, y), from = build(sx, sy);
            BuildPayload pay = new BuildPayload(block(name), to.team);
            StringJoiner filled = new StringJoiner(", ", "[", "]");
            for(int i = 0; i < fill.length; i += 2){
                if(fill[i].equals("power")){
                    pay.build.power.status = (Float)fill[i + 1];
                    filled.add("{\"power\": " + bits((Float)fill[i + 1]) + "}");
                }else if(fill[i + 1] instanceof Float amount){
                    pay.build.liquids.add((Liquid)named(ContentType.liquid, (String)fill[i]), amount);
                    filled.add("{\"liquid\": " + quote((String)fill[i]) + ", \"amount\": " + bits(amount) + "}");
                }else{
                    pay.build.items.add((Item)named(ContentType.item, (String)fill[i]), (Integer)fill[i + 1]);
                    filled.add("{\"item\": " + quote((String)fill[i]) + ", \"amount\": " + fill[i + 1] + "}");
                }
            }
            boolean accepted = to.acceptPayload(from, pay);
            if(accepted) to.handlePayload(from, pay);
            op("payload", at(x, y) + ", \"sx\": " + sx + ", \"sy\": " + sy + ", \"block\": " + quote(name)
                + ", \"fill\": " + filled + ", \"out\": " + accepted);
        }

        /** Adds a unit to the world. */
        void unit(String name, float x, float y, float rotation, float health, Team team){
            Unit u = ((UnitType)named(ContentType.unit, name)).create(team);
            u.set(x, y);
            u.rotation = rotation;
            u.health = health;
            u.add();
            op("unit", "\"type\": " + quote(name) + ", \"x\": " + bits(x) + ", \"y\": " + bits(y) + ", \"rot\": " + bits(rotation)
                + ", \"health\": " + bits(health) + ", \"team\": " + team.id);
        }

        /** Removes every unit. */
        void removeUnits(){
            while(Groups.unit.size() > 0) Groups.unit.index(0).remove();
            op("removeUnits", "");
        }

        /** Hands a building a new unit as a payload, from another building (or itself), if it accepts it. */
        void unitPayload(int x, int y, int sx, int sy, String name){
            Building to = build(x, y), from = build(sx, sy);
            UnitPayload pay = new UnitPayload(((UnitType)named(ContentType.unit, name)).create(to.team));
            boolean accepted = to.acceptPayload(from, pay);
            if(accepted) to.handlePayload(from, pay);
            op("unitPayload", at(x, y) + ", \"sx\": " + sx + ", \"sy\": " + sy + ", \"type\": " + quote(name) + ", \"out\": " + accepted);
        }

        /** What a building answers to a method without parameters. */
        void ask(int x, int y, String... methods) throws Exception{
            for(String method : methods){
                op("ask", at(x, y) + ", \"method\": " + quote(method) + ", \"out\": " + value(build(x, y).getClass().getMethod(method).invoke(build(x, y))));
            }
        }

        /** The object a logic processor reads off a building. */
        void senseObject(int x, int y, LAccess type){
            Object out = build(x, y).senseObject(type);
            op("senseObject", at(x, y) + ", \"type\": " + quote(type.name()) + ", \"out\": " + (out == mindustry.logic.Senseable.noSensed ? "\"noSensed\"" : value(out)));
        }

        /** An int field of a building, as an old save could leave it. */
        void set(int x, int y, String name, int value) throws Exception{
            Building b = build(x, y);
            b.getClass().getField(name).setInt(b, value);
            op("set", at(x, y) + ", \"name\": " + quote(name) + ", \"value\": " + value);
        }

        /** A flag of a block, which the scenario puts back. */
        void flag(String block, String name, boolean value) throws Exception{
            block(block).getClass().getField(name).setBoolean(block(block), value);
            op("flag", "\"block\": " + quote(block) + ", \"name\": " + quote(name) + ", \"value\": " + value);
        }

        /** A flag of a unit type, which the scenario puts back. */
        void unitFlag(String type, String name, boolean value) throws Exception{
            UnitType.class.getField(name).setBoolean(named(ContentType.unit, type), value);
            op("unitFlag", "\"type\": " + quote(type) + ", \"name\": " + quote(name) + ", \"value\": " + value);
        }

        /** What each unit was told: its command and where to. */
        void commands(){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(Unit u : Groups.unit){
                if(!(u.controller() instanceof mindustry.ai.types.CommandAI ai)) out.add("[" + u.id + "]");
                else out.add("[" + u.id + ", " + (ai.command == null ? "null" : quote(ai.command.name)) + ", "
                    + (ai.targetPos == null ? "null" : "[" + bits(ai.targetPos.x) + ", " + bits(ai.targetPos.y) + "]") + "]");
            }
            op("commands", "\"out\": " + out);
        }

        /** The units buildings said they made since the last time this was asked. */
        void created(){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(EventType.UnitCreateEvent e : created){
                out.add("[" + e.unit.id + ", " + quote(e.unit.type.name) + ", " + e.spawner.tile.x + ", " + e.spawner.tile.y + "]");
            }
            created.clear();
            op("created", "\"out\": " + out);
        }

        static final Seq<EventType.UnitCreateEvent> created = new Seq<>();
        static{
            Events.on(EventType.UnitCreateEvent.class, created::add);
        }

        /** Bans a unit type. */
        void ban(String unit){
            state.rules.bannedUnits.add((UnitType)named(ContentType.unit, unit));
            op("ban", "\"type\": " + quote(unit));
        }

        /** Kills the unit at an index of the units' group. */
        void killUnit(int index){
            Groups.unit.index(index).kill();
            op("killUnit", "\"index\": " + index);
        }

        /** Tells a building which one it replaced. */
        void overwrote(int x, int y, int ox, int oy){
            build(x, y).overwrote(Seq.with(build(ox, oy)));
            op("overwrote", at(x, y) + ", \"ox\": " + ox + ", \"oy\": " + oy);
        }

        /** Has a building read its own bytes, as one a save or a server sends does. */
        void load(int x, int y){
            Building b = build(x, y);
            ByteArrayOutputStream stream = new ByteArrayOutputStream();
            b.writeAll(new Writes(new DataOutputStream(stream)));
            b.readAll(new Reads(new DataInputStream(new ByteArrayInputStream(stream.toByteArray()))), b.version());
            op("load", at(x, y));
        }

        /** Where a block may go: for each rotation, every tile of the map by rows, 1 or 0. */
        void places(String name, Team team){
            StringJoiner turns = new StringJoiner(", ", "[", "]");
            for(int rotation = 0; rotation < 4; rotation++){
                StringBuilder can = new StringBuilder();
                for(Tile tile : world.tiles) can.append(block(name).canPlaceOn(tile, team, rotation) ? '1' : '0');
                turns.add(quote(can.toString()));
            }
            op("places", "\"block\": " + quote(name) + ", \"team\": " + team.id + ", \"out\": " + turns);
        }

        /** Where a player tells a building's units to go. */
        void command(int x, int y, float tx, float ty){
            build(x, y).onCommand(new Vec2(tx, ty));
            op("command", at(x, y) + ", \"tx\": " + bits(tx) + ", \"ty\": " + bits(ty));
        }

        /** What a logic processor reads off a building. */
        void sense(int x, int y, LAccess type){
            op("sense", at(x, y) + ", \"type\": " + quote(type.name()) + ", \"out\": " + quote(Long.toHexString(Double.doubleToLongBits(build(x, y).sense(type)))));
        }

        /** Makes this a sector of Serpulo's campaign that exports to another, and imports one item at a rate a second. */
        void campaign(int sector, int destination, String item, float rate){
            Sector current = Planets.serpulo.sectors.get(sector);
            current.info = new SectorInfo();
            current.info.destination = Planets.serpulo.sectors.get(destination);
            current.info.destination.info = new SectorInfo();
            current.info.importRateCache = new float[content.items().size];
            current.info.importRateCache[named(ContentType.item, item).id] = rate;
            state.rules.sector = current;
            op("campaign", "\"sector\": " + sector + ", \"destination\": " + destination + ", \"item\": " + quote(item) + ", \"rate\": " + bits(rate));
        }

        /** The campaign's counts that the pads change: an item's cooldown timer, and what was exported and imported. */
        void sectorInfo(String item) throws Exception{
            SectorInfo info = state.rules.sector.info;
            Item of = (Item)named(ContentType.item, item);
            op("sectorInfo", "\"item\": " + quote(item) + ", \"timer\": " + bits(info.importCooldownTimers.get(of, -1f))
                + ", \"exported\": " + counter(info.export, of) + ", \"imported\": " + counter(info.imports, of));
        }

        static String counter(ObjectMap<Item, SectorInfo.ExportStat> stats, Item item) throws Exception{
            SectorInfo.ExportStat stat = stats.get(item);
            return stat == null ? "null" : bits((Float)field(stat, "counter"));
        }

        /** The cursor over a building, by its name, where a building of its kind answers itself. */
        void cursor(int x, int y){
            op("cursor", at(x, y) + ", \"out\": " + quote(((Enum<?>)build(x, y).getCursor()).name()));
        }

        static class NoLoad extends mindustry.ui.fragments.LoadingFragment{}

        /** Notes which sectors it is asked for, and answers with one. */
        static class Pick extends mindustry.ui.dialogs.PlanetDialog{
            static StringJoiner calls;
            static Cons<Sector> listener;

            @Override
            public void showPlanetLaunch(Sector sector, Seq<Planet> candidates, Cons<Sector> cons){
                calls.add("[\"showPlanetLaunch\", " + sector.id + ", " + quote(sector.planet.name) + ", " + candidates.size + "]");
                listener = cons;
            }
        }

        static class Show extends Renderer{
            @Override
            public void showLaunch(mindustry.world.blocks.LaunchAnimator animator){
                Pick.calls.add("[\"showLaunch\"]");
                try{
                    set(this, "launchAnimator", animator);
                    set(this, "launching", true);
                    set(this, "landTime", animator.launchDuration());
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                animator.beginLaunch(true);
            }
        }

        static class Play extends Control{
            @Override
            public void playSector(Sector sector){
                StringJoiner items = new StringJoiner(", ", "[", "]");
                for(ItemStack stack : universe.getLaunchResources()) items.add("[" + quote(stack.item.name) + ", " + stack.amount + "]");
                mindustry.game.Schematic loadout = universe.getLastLoadout();
                boolean known;
                try{
                    known = (Boolean)Draws.field(UnlockableContent.class, "unlocked").get(block("breach"));
                }catch(Exception e){
                    throw new RuntimeException(e);
                }
                Pick.calls.add("[\"playSector\", " + sector.id + ", " + quote(sector.planet.name) + ", " + items + ", " + quote(loadout.tiles.first().block.name)
                    + ", " + loadout.tiles.size + ", " + loadout.width + ", " + loadout.height + ", " + known + ", " + Core.settings.has("lastloadout-core-shard") + "]");
            }
        }

        static void set(Object of, String name, Object value) throws Exception{
            Draws.field(of.getClass(), name).set(of, value);
        }

        /**
         * The launch of an accelerator with a battery at its right, as a client that sees all of it does: its settings opened when it can't launch and when it
         * can, the sector picked, each tick of the cutscene, and what the launch leaves. "ticks" are [what happened,
         * launchTime, the zoom, the camera's x and y, the fading image's alpha or null once it is gone, launching].
         */
        void launch(int x, int y, float delta) throws Exception{
            var b = (mindustry.world.blocks.campaign.Accelerator.AcceleratorBuild)build(x, y);
            var kind = (mindustry.world.blocks.campaign.Accelerator)b.block;
            Object[] was = {Core.camera, Core.atlas, Core.scene, renderer, control, ui, kind.powerBufferRequirement, kind.chargeSound, kind.constructSound, kind.launchSound, kind.lightningSound, universe};
            StringJoiner ticks = new StringJoiner(",\n", "[\n", "\n]");
            Pick.calls = new StringJoiner(", ", "[", "]");
            Pick.listener = null;
            Seq<String> heard = new Seq<>();
            String[] names = {"chargeSound", "constructSound", "launchSound", "lightningSound"};
            for(String name : names){
                set(kind, name, new arc.audio.Sound(){
                    @Override
                    public int at(float x, float y, float pitch, float volume){
                        heard.add("[" + quote(name) + ", " + bits(x) + ", " + bits(y) + ", " + bits(pitch) + ", " + bits(volume) + "]");
                        return 0;
                    }
                });
            }
            Map<Effect, String> effects = new IdentityHashMap<>();
            for(Field f : mindustry.content.Fx.class.getFields()) if(f.get(null) instanceof Effect e) effects.put(e, f.getName());
            Core.camera = new Camera();
            Core.camera.width = Core.camera.height = 10000f;
            Core.atlas = new TextureAtlas();
            Core.atlas.addRegion("white", new Tex("white", 1, 1), 0, 0, 1, 1);
            GL20 gl = Core.gl, gl20 = Core.gl20;
            Core.gl = Core.gl20 = new arc.mock.MockGL20();
            Core.scene = new arc.scene.Scene();
            renderer = (Show)unmade(Show.class);
            renderer.enableEffects = true;
            universe = new Universe();
            ui = (UI)unmade(UI.class);
            ui.planet = (Pick)unmade(Pick.class);
            ui.loadfrag = (NoLoad)unmade(NoLoad.class);
            arc.scene.ui.layout.Table over = new arc.scene.ui.layout.Table();
            set(ui.loadfrag, "table", over);
            Core.scene.add(over);
            Draws.select(null);
            Object input = control.input;
            control = (Play)unmade(Play.class);
            control.input = (mindustry.input.InputHandler)input;
            Time.setDeltaProvider(() -> delta);
            // What Time.runTask schedules would run by the wall clock, on another thread. It runs by hand at its time.
            arc.util.Timer timer = arc.util.Timer.instance();
            Object thread = Draws.field(arc.util.Timer.class, "thread").get(null);
            arc.util.Timer.Task[] task = {null};
            float[] due = {0f};
            set(thread, "instance", new arc.util.Timer(){
                @Override
                public Task scheduleTask(Task run, float delaySeconds){
                    task[0] = run;
                    due[0] = delaySeconds;
                    return run;
                }
            });
            Core.settings.put("lastloadout-core-shard", "old");
            // Dust has its floor's color, brightened.
            Color floor = Blocks.stone.asFloor().mapColor, map = floor.cpy();
            floor.set(0x61473dff);
            // The planet's own is a core, which is always unlocked.
            Planets.erekir.unlockedOnLand.add(block("breach"));
            boolean[] used = {false};
            Events.run(EventType.Trigger.acceleratorUse, () -> used[0] = true);
            headless = false;

            // Not built, short of power, just short, idle, with just enough, and with more.
            StringJoiner opened = new StringJoiner(", ", "[", "]");
            var graph = b.power.graph;
            for(Building battery : graph.batteries) battery.power.status = 0.8f;
            // What they hold when they are at 0.8, to the bit.
            kind.powerBufferRequirement = graph.getBatteryStored();
            float needs = kind.powerBufferRequirement;
            for(float[] state : new float[][]{{0.99f, 1f, 1f}, {1f, 0.5f, 1f}, {1f, 0.7999f, 1f}, {1f, 0.9f, 0f}, {1f, 0.8f, 1f}, {1f, 0.9f, 1f}}){
                b.progress = state[0];
                for(Building battery : graph.batteries) battery.power.status = state[1];
                b.efficiency = state[2];
                used[0] = false;
                b.buildConfiguration(null);
                String hand = b.canLaunch() ? quote(((Enum<?>)b.getCursor()).name()) : "null";
                opened.add("[" + bits(state[0]) + ", " + bits(state[1]) + ", " + bits(state[2]) + ", " + b.canLaunch() + ", " + used[0] + ", " + (Pick.listener != null) + ", " + hand + "]");
            }
            // A launch that can't happen any more, then one that does.
            Sector target = Planets.erekir.sectors.get(10);
            b.progress = 0.5f;
            Pick.listener.get(target);
            b.progress = 1f;
            int carried = b.items.total();
            Pick.listener.get(target);
            String begun = "[" + carried + ", " + b.items.total() + ", " + bits(b.progress) + ", " + bits(graph.getBatteryStored()) + ", " + b.launching + ", " + bits((Float)field(b, "cloudSeed")) + "]";
            arc.scene.Element image = Core.scene.root.getChildren().peek();
            String fade = "[" + quote(image.touchable.name()) + ", " + image.fillParent + ", " + bits(image.color.a) + "]";
            // Something else is put over them, until they next act.
            Core.scene.add(new arc.scene.Element());

            float time = b.launchDuration();
            while(true){
                tick++;
                Time.update();
                if(task[0] != null && b.launchDuration() - time >= due[0] * 60f){
                    task[0].run();
                    task[0] = null;
                }
                set(renderer, "landTime", time);
                b.updateLaunch();
                float zoom = b.zoomLaunch(), cx = Core.camera.position.x, cy = Core.camera.position.y;
                Core.camera.position.setZero();
                Core.scene.act(delta / 60f);
                StringJoiner now = new StringJoiner(", ", "[", "]");
                for(String sound : heard) now.add(sound);
                heard.clear();
                for(EffectState e : Groups.effect.copy(new Seq<>())){
                    StringJoiner points = new StringJoiner(", ", "[", "]");
                    if(e.data instanceof Seq<?> line) for(Object at : line) points.add(bits(((Vec2)at).x)).add(bits(((Vec2)at).y));
                    now.add("[" + quote(effects.get(e.effect)) + ", " + bits(e.x) + ", " + bits(e.y) + ", " + bits(e.rotation) + ", " + (e.color.rgba() & 0xffffffffL) + ", " + points + "]");
                    e.remove();
                }
                for(Bullet shot : Groups.bullet.copy(new Seq<>())){
                    now.add("[\"bullet\", " + bits(shot.x) + ", " + bits(shot.y) + ", " + bits(shot.rotation()) + ", " + bits(shot.damage) + ", " + shot.team.id + "]");
                    shot.remove();
                }
                float shook = (Float)field(renderer, "shakeIntensity");
                if(shook != 0f) now.add("[\"shake\", " + bits(shook) + ", " + bits((Float)field(renderer, "shakeTime")) + "]");
                set(renderer, "shakeIntensity", 0f);
                set(renderer, "shakeTime", 0f);
                ticks.add("[" + now + ", " + bits(b.launchTime) + ", " + bits(zoom) + ", " + bits(cx) + ", " + bits(cy) + ", "
                    + (image.parent == null ? "null" : bits(image.color.a)) + ", " + b.launching + ", " + image.getZIndex() + ", " + over.getZIndex() + "]");
                time -= delta;
                if(time <= 0f) break;
            }
            b.endLaunch();
            // The image stays for a moment.
            int stays = 0;
            while(image.parent != null){
                Core.scene.act(delta / 60f);
                stays++;
            }
            String ended = "[" + b.launching + ", " + bits(b.launchTime) + ", " + stays + "]";

            // One that lands does nothing, and the menu takes the image away.
            b.beginLaunch(false);
            boolean landing = b.launching;
            b.beginLaunch(true);
            image = Core.scene.root.getChildren().peek();
            Core.scene.act(0.1f);
            boolean shown = image.parent != null, over0 = image.getZIndex() < over.getZIndex();
            state.set(GameState.State.menu);
            Core.scene.act(0.1f);
            boolean gone = image.parent == null;
            state.set(GameState.State.playing);
            b.endLaunch();
            boolean over1 = b.launching;
            floor.set(map);
            Time.clear();
            set(thread, "instance", timer);
            Core.settings.remove("lastloadout-core-shard");

            headless = true;
            for(EffectState e : Groups.effect.copy(new Seq<>())) e.remove();
            Planets.erekir.unlockedOnLand.pop().clearUnlock();
            Core.camera = (Camera)was[0];
            Core.atlas = (TextureAtlas)was[1];
            Core.scene = (arc.scene.Scene)was[2];
            Core.gl = gl;
            Core.gl20 = gl20;
            renderer = (Renderer)was[3];
            control = (Control)was[4];
            ui = (UI)was[5];
            kind.powerBufferRequirement = (Float)was[6];
            for(int i = 0; i < 4; i++) set(kind, names[i], was[7 + i]);
            universe = (Universe)was[11];
            op("launch", at(x, y) + ", \"delta\": " + bits(delta) + ", \"needs\": " + bits(needs) + ", \"opened\": " + opened + ", \"begun\": " + begun + ", \"due\": " + bits(due[0]) + ", \"fade\": " + fade + ", \"ticks\": " + ticks
                + ", \"calls\": " + Pick.calls + ", \"ended\": " + ended + ", \"after\": [" + landing + ", " + shown + ", " + over0 + ", " + gone + ", " + over1 + "]");
        }

        /** Logic.updateEntities: the order the game updates its groups in, which isn't Groups.update()'s. */
        static void updateEntities(){
            Groups.updatePooling();
            Groups.bullet.updatePhysics();
            Groups.unit.updatePhysics();
            Groups.player.update();
            Groups.effect.update();
            Groups.all.update();
            Groups.unit.update();
            Groups.powerGraph.update();
            Groups.build.update();
            Groups.bullet.update();
            Groups.bullet.collide();
        }

        /** Runs n ticks of the given delta, sampling every so many (and at the last). */
        void step(int n, int every, float delta) throws Exception{
            Time.setDeltaProvider(() -> delta);
            StringJoiner samples = new StringJoiner(",\n", "[\n", "\n]");
            for(int i = 1; i <= n; i++){
                tick++;
                state.tick += delta;
                state.updateId++;
                state.teams.updateTeamStats();
                Time.update();
                updateEntities();
                if(i % every == 0 || i == n) samples.add("{\"tick\": " + tick + ", \"builds\": " + sample() + (units ? ", \"units\": " + unitSample() : "") + "}");
            }
            op("step", "\"n\": " + n + ", \"every\": " + every + ", \"delta\": " + bits(delta) + ", \"samples\": " + samples);
        }

        String sample() throws Exception{
            StringJoiner builds = new StringJoiner(", ", "[", "]");
            for(Building b : Groups.build){
                StringJoiner watched = new StringJoiner(", ", "[", "]");
                for(String f : watch.getOrDefault(b.block.name, new String[0])) watched.add(value(field(b, f)));
                builds.add("[" + b.tile.x + ", " + b.tile.y + ", " + quote(b.block.name) + ", " + quote(bytes(b)) + ", " + watched + "]");
            }
            return builds.toString();
        }

        static String unitSample(){
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(Unit u : Groups.unit){
                out.add("[" + u.id + ", " + quote(u.type.name) + ", " + bits(u.x) + ", " + bits(u.y) + ", " + bits(u.rotation) + ", "
                    + bits(u.health) + ", " + u.team.id + "]");
            }
            return out.toString();
        }

        static String hex(Cons<Writes> writer){
            ByteArrayOutputStream stream = new ByteArrayOutputStream();
            writer.get(new Writes(new DataOutputStream(stream)));
            StringBuilder hex = new StringBuilder();
            for(byte v : stream.toByteArray()) hex.append(Character.forDigit((v >> 4) & 15, 16)).append(Character.forDigit(v & 15, 16));
            return hex.toString();
        }

        /**
         * A building's save bytes. An assembler writes what it was given in the order of a map keyed by content, which has
         * Object's hash code: another JVM may have another order. So its entries, seven bytes each after their number, are
         * sorted here.
         */
        static String bytes(Building b){
            String hex = hex(b::writeAll);
            if(b instanceof mindustry.world.blocks.units.UnitAssembler.UnitAssemblerBuild assembler){
                String blocks = hex(assembler.blocks::write);
                Seq<String> entries = new Seq<>();
                for(int i = 4; i < blocks.length(); i += 14) entries.add(blocks.substring(i, i + 14));
                int at = hex.lastIndexOf(blocks);
                hex = hex.substring(0, at) + blocks.substring(0, 4) + entries.sort().toString("") + hex.substring(at + blocks.length());
            }
            return hex;
        }

        static Object field(Object of, String name) throws Exception{
            for(Class<?> c = of.getClass(); c != null; c = c.getSuperclass()){
                try{
                    Field f = c.getDeclaredField(name);
                    f.setAccessible(true);
                    return f.get(of);
                }catch(NoSuchFieldException ignored){
                }
            }
            throw new NoSuchFieldException(of.getClass() + "." + name);
        }

        static String value(Object v){
            if(v == null) return "null";
            if(v instanceof Float f) return bits(f);
            if(v instanceof Boolean || v instanceof Integer) return v.toString();
            if(v instanceof Building b) return "[" + b.tile.x + ", " + b.tile.y + "]";
            if(v instanceof Payload p) return quote(p.content().name);
            if(v instanceof UnlockableContent c) return quote(c.name);
            if(v instanceof UnitCommand c) return quote(c.name);
            if(v instanceof Enum<?> e) return quote(e.name());
            if(v instanceof Vec2 vec) return "[" + bits(vec.x) + ", " + bits(vec.y) + "]";
            if(v instanceof float[] a){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(float x : a) out.add(bits(x));
                return out.toString();
            }
            if(v instanceof Unit u) return Integer.toString(u.id);
            if(v instanceof Seq<?> q){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(Object x : q) out.add(value(x));
                return out.toString();
            }
            if(v instanceof arc.struct.Queue<?> q){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(Object x : q) out.add(value(x));
                return out.toString();
            }
            throw new IllegalArgumentException("can't write a " + v.getClass());
        }

        /** Each building's bytes read into a new building of its block and written again. */
        void reread(){
            StringJoiner builds = new StringJoiner(", ", "[", "]");
            for(Building b : Groups.build){
                ByteArrayOutputStream stream = new ByteArrayOutputStream();
                b.writeAll(new Writes(new DataOutputStream(stream)));
                Building other = b.block.newBuilding().create(b.block, b.team);
                other.tile = b.tile;
                other.readAll(new Reads(new DataInputStream(new ByteArrayInputStream(stream.toByteArray()))), b.version());
                builds.add(quote(bytes(other)));
            }
            op("reread", "\"out\": " + builds);
        }

        /** The scenario's JSON, with where its random numbers ended. */
        String end(){
            return json + "\n], \"rand\": [\"" + Long.toHexString(Mathf.rand.getState(0)) + "\", \""
                + Long.toHexString(Mathf.rand.getState(1)) + "\"]}";
        }
    }

    static final String[] conveyorFields = {"rotation", "step", "stepAccepted", "animation", "curInterp", "lastInterp", "blocked", "next", "item"};
    static final String[] routerFields = {"rotation", "step", "stepAccepted", "animation", "curInterp", "lastInterp", "blocked", "next", "item",
        "matches", "smoothRot", "controlTime"};
    static final String[] payloadFields = {"rotation", "efficiency", "payload"};
    static final String[] driverFields = {"rotation", "efficiency", "payload", "targetSize", "curSize", "payLength", "effectDelayTimer", "lastOther",
        "waitingShooters", "recPayload"};
    static final String[] deconstructorFields = {"rotation", "efficiency", "payload", "deconstructing", "accum", "time", "speedScl", "overlayTime"};
    static final String[] producerFields = {"rotation", "efficiency", "payload", "time", "heat"};
    static final String[] loaderFields = {"rotation", "efficiency", "payload", "exporting"};
    static final String[] unloaderFields = {"rotation", "efficiency", "payload", "exporting", "lastOutputPower"};

    /**
     * Every save revision of the lane's blocks: [block, version, bytes, reads], where bytes are what a building with the
     * fields below set writes, and reads has, for each revision up to its version, what a new building that read the bytes
     * at that revision writes, and how many bytes it left. A unit assembler's drone is on no map, so its readUnits are what
     * is left of it: they come last.
     */
    static String revisions() throws Exception{
        Object[] fields = {"progress", 0.625f, "commandPos", new Vec2(12.5f, -3.25f), "exporting", true, "turretRotation", 33.5f, "rotation", 71.25f,
            "link", 77, "reloadCounter", 0.375f, "charge", 41.5f, "loaded", true, "charging", true, "sorted", Blocks.router, "recDir", 3,
            "configBlock", Blocks.conveyor, "currentPlan", 1, "command", mindustry.ai.UnitCommand.mineCommand, "config", Items.lead, "priority", 6,
            "cooldown", 0.8f, "arriving", Items.titanium, "arrivingTimer", 0.45f, "liquidRemoved", 9.5f, "launchCounter", 130.25f};
        StringJoiner out = new StringJoiner(",\n", "{\"blocks\": [\n", "\n]}\n");
        for(Block block : content.blocks()){
            if(!block.hasBuilding() || !block.newBuilding().getClass().getName().matches("mindustry\\.world\\.blocks\\.(payloads|units|campaign)\\..*")) continue;
            Building b = block.newBuilding().create(block, Team.sharded);
            for(int i = 0; i < fields.length; i += 2){
                for(Class<?> c = b.getClass(); c != Building.class && c != Object.class; c = c.getSuperclass()){
                    Field f;
                    try{
                        f = c.getDeclaredField((String)fields[i]);
                    }catch(NoSuchFieldException none){
                        continue;
                    }
                    f.setAccessible(true);
                    // A module's link is a building, a driver's an int.
                    if(!f.getName().equals("link") || f.getType() == int.class) f.set(b, fields[i + 1]);
                    break;
                }
            }
            if(b instanceof mindustry.world.blocks.units.UnitAssembler.UnitAssemblerBuild assembler){
                Unit drone = UnitTypes.assemblyDrone.create(Team.sharded);
                drone.id = 31;
                assembler.units.add(drone);
            }
            ByteArrayOutputStream stream = new ByteArrayOutputStream();
            b.writeAll(new Writes(new DataOutputStream(stream)));
            StringJoiner reads = new StringJoiner(", ", "[", "]");
            for(int r = 0; r <= b.version(); r++){
                Building other = block.newBuilding().create(block, Team.sharded);
                ByteArrayInputStream in = new ByteArrayInputStream(stream.toByteArray());
                other.readAll(new Reads(new DataInputStream(in)), (byte)r);
                String units = other instanceof mindustry.world.blocks.units.UnitAssembler.UnitAssemblerBuild ? ", " + Scenario.field(other, "readUnits") : "";
                reads.add("[" + quote(Scenario.bytes(other)) + ", " + in.available() + units + "]");
            }
            out.add("[" + quote(block.name) + ", " + b.version() + ", " + quote(Scenario.bytes(b)) + ", " + reads + "]");
        }
        return out.toString();
    }

    static String payloadBlocks() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        Scenario s;

        // A source feeding a belt that turns a corner into a void.
        s = new Scenario("belt to void", 30, 20);
        s.watch("payload-conveyor", conveyorFields).watch("payload-source", "rotation", "scl", "payload").watch("payload-void", payloadFields);
        s.place("payload-source", 4, 5, 0);
        s.place("payload-conveyor", 8, 5, 0);
        s.place("payload-conveyor", 11, 5, 1);
        s.place("payload-conveyor", 11, 8, 0);
        s.place("payload-void", 15, 8, 0);
        s.config(4, 5, block("repair-point"));
        s.step(400, 9, 1f);
        s.config(4, 5, block("payload-conveyor"));
        s.accepts(11, 8, "payload", "payload-conveyor");
        s.accepts(11, 8, "payload", "payload-source");
        s.step(150, 10, 0.5f);
        s.config(4, 5, null);
        s.step(200, 25, 2.75f);
        s.reread();
        out.add(s.end());

        // Belts that end at nothing, at a wall and at a bigger and a misaligned block, one of them disabled for a while.
        s = new Scenario("belt ends", 40, 40);
        s.watch("payload-conveyor", conveyorFields).watch("reinforced-payload-conveyor", conveyorFields).watch("payload-void", payloadFields);
        s.place("payload-conveyor", 5, 5, 0);
        s.place("payload-conveyor", 5, 10, 0);
        s.place("repair-point", 7, 10, 0);
        s.place("reinforced-payload-conveyor", 5, 20, 1);
        s.place("payload-void", 6, 24, 0);
        s.place("reinforced-payload-conveyor", 20, 20, 2);
        s.place("payload-void", 16, 22, 0);
        s.place("payload-conveyor", 30, 5, 0);
        s.place("payload-conveyor", 33, 5, 2);
        s.payload(5, 5, 5, 5, "repair-point");
        s.payload(5, 10, 5, 10, "repair-point");
        s.payload(5, 20, 5, 20, "payload-router");
        s.payload(20, 20, 20, 20, "payload-router");
        s.payload(30, 5, 33, 5, "repair-point");
        s.step(100, 7, 1f);
        s.enabled(5, 20, false);
        s.payload(5, 20, 5, 20, "repair-point");
        s.step(50, 10, 1f);
        s.enabled(5, 20, true);
        s.remove(7, 10);
        s.remove(33, 5);
        s.step(200, 13, 1f);
        s.reread();
        out.add(s.end());

        // Routers: unsorted, sorted, inverted by content, and turned by logic.
        s = new Scenario("routers", 40, 40);
        s.watch("payload-conveyor", conveyorFields).watch("payload-router", routerFields).watch("reinforced-payload-router", routerFields)
            .watch("payload-source", "rotation", "scl", "payload").watch("payload-void", payloadFields);
        s.place("payload-source", 6, 12, 0);
        s.place("payload-router", 10, 12, 0);
        s.place("payload-conveyor", 13, 12, 0);
        s.place("payload-conveyor", 10, 15, 1);
        s.place("payload-conveyor", 10, 9, 3);
        s.place("payload-void", 17, 12, 0);
        s.place("payload-void", 10, 19, 0);
        s.place("reinforced-payload-router", 10, 6, 0);
        s.place("payload-void", 14, 6, 0);
        s.config(6, 12, block("repair-point"));
        s.step(500, 11, 1f);
        s.config(10, 12, block("repair-point"));
        s.step(300, 17, 1f);
        s.config(10, 12, block("payload-conveyor"));
        s.step(500, 17, 1f);
        s.control(10, 12, LAccess.config, 3);
        s.step(120, 10, 1f);
        s.control(10, 12, LAccess.config, -2);
        s.step(400, 20, 1.25f);
        s.config(10, 12, null);
        s.step(100, 20, 1f);
        s.reread();
        out.add(s.end());

        // A constructor building onto a belt, fed by hand, then blocked, then given another recipe.
        s = new Scenario("constructor", 40, 20);
        s.cheat(Team.sharded);
        s.watch("payload-conveyor", conveyorFields).watch("large-constructor", producerFields);
        s.place("large-constructor", 6, 6, 0);
        s.place("payload-conveyor", 10, 6, 0);
        s.accepts(6, 6, "item", "graphite");
        s.step(5, 1, 1f);
        s.config(6, 6, block("payload-conveyor"));
        s.accepts(6, 6, "item", "graphite");
        s.accepts(6, 6, "item", "lead");
        s.accepts(6, 6, "payload", "repair-point");
        s.items(6, 6, "graphite", 20);
        s.accepts(6, 6, "item", "graphite");
        s.items(6, 6, "copper", 20);
        s.step(250, 10, 1f);
        s.config(6, 6, block("payload-router"));
        s.step(60, 20, 1f);
        s.config(6, 6, block("repair-point"));
        s.step(60, 20, 0.75f);
        s.config(6, 6, null);
        s.step(20, 10, 1f);
        s.reread();
        out.add(s.end());

        // Deconstructors, small and large: items out of a belt's payloads, then full.
        s = new Scenario("deconstructor", 40, 20);
        s.cheat(Team.sharded);
        s.watch("small-deconstructor", deconstructorFields).watch("deconstructor", deconstructorFields).watch("payload-conveyor", conveyorFields);
        s.place("small-deconstructor", 8, 6, 0);
        s.place("payload-conveyor", 5, 6, 0);
        s.place("deconstructor", 20, 8, 0);
        s.payload(5, 6, 5, 6, "payload-conveyor");
        s.payload(20, 8, 20, 8, "payload-mass-driver", "power", 0.5f);
        s.step(300, 9, 1f);
        s.payload(5, 6, 5, 6, "payload-mass-driver");
        s.payload(20, 8, 20, 8, "large-constructor");
        s.payload(20, 8, 20, 8, "launch-pad");
        s.step(300, 20, 1f);
        s.payload(8, 6, 5, 6, "payload-mass-driver");
        s.payload(8, 6, 8, 6, "payload-mass-driver");
        s.payload(8, 6, 5, 6, "payload-router");
        s.step(300, 20, 1.5f);
        s.reread();
        out.add(s.end());

        // Loaders and unloaders over blocks with items, liquids and charge.
        s = new Scenario("loader", 40, 30);
        s.cheat(Team.sharded);
        s.watch("payload-loader", loaderFields).watch("payload-unloader", unloaderFields).watch("payload-conveyor", conveyorFields);
        s.place("payload-loader", 6, 6, 0);
        s.place("payload-conveyor", 9, 6, 0);
        s.place("payload-unloader", 12, 6, 0);
        s.place("payload-conveyor", 15, 6, 0);
        s.items(6, 6, "copper", 35);
        s.items(6, 6, "lead", 9);
        s.liquid(6, 6, "water", 63.5f);
        s.accepts(6, 6, "item", "copper");
        s.accepts(6, 6, "liquid", "water");
        s.accepts(6, 6, "liquid", "oil");
        s.accepts(6, 6, "payload", "repair-point");
        s.accepts(6, 6, "payload", "payload-loader");
        s.accepts(12, 6, "item", "copper");
        s.accepts(12, 6, "liquid", "water");
        s.payload(6, 6, 9, 6, "payload-loader");
        s.payload(12, 6, 9, 6, "payload-loader", "titanium", 41, "cryofluid", 77.25f);
        s.step(120, 5, 1f);
        s.items(6, 6, "graphite", 60);
        s.step(200, 15, 1f);
        s.payload(6, 6, 9, 6, "unit-cargo-unload-point");
        s.step(300, 20, 0.6f);
        s.reread();
        out.add(s.end());

        // Mass drivers: linked by a relative point and by a position, two shooters to one receiver, and an unlinked one.
        s = new Scenario("mass drivers", 60, 40);
        s.cheat(Team.sharded);
        s.watch("payload-mass-driver", driverFields).watch("payload-conveyor", conveyorFields).watch("payload-void", payloadFields);
        s.place("payload-mass-driver", 6, 6, 0);
        s.place("payload-mass-driver", 30, 14, 1);
        s.place("payload-mass-driver", 9, 28, 2);
        s.place("payload-void", 30, 18, 0);
        s.config(6, 6, new Point2(24, 8));
        s.config(9, 28, Point2.pack(30, 14));
        s.accepts(6, 6, "payload", "repair-point");
        s.accepts(6, 6, "payload", "payload-conveyor");
        s.payload(6, 6, 6, 6, "repair-point");
        s.payload(9, 28, 9, 28, "unit-cargo-unload-point");
        s.step(260, 6, 1f);
        s.payload(6, 6, 30, 14, "unit-cargo-unload-point");
        s.step(400, 15, 1f);
        s.payload(9, 28, 30, 14, "repair-point");
        s.step(60, 15, 1f);
        s.remove(30, 14);
        s.step(200, 25, 1.4f);
        s.config(6, 6, -1);
        s.step(30, 10, 1f);
        s.reread();
        out.add(s.end());

        return out.toString();
    }

    static final String[] factoryFields = {"rotation", "efficiency", "payload", "progress", "currentPlan", "time", "speedScl", "commandPos"};
    static final String[] reconstructorFields = {"rotation", "efficiency", "payload", "progress", "constructing", "time", "speedScl", "commandPos"};
    static final String[] repairFields = {"efficiency", "target", "offset", "strength", "rotation"};
    static final String[] towerFields = {"efficiency", "refresh", "warmup", "totalProgress", "targets"};
    static final String[] cargoFields = {"efficiency", "buildProgress", "totalProgress", "warmup", "readyness", "unit"};
    static final String[] pointFields = {"item", "staleTimer", "stale"};
    static final String[] assemblerFields = {"efficiency", "payload", "units", "modules", "progress", "warmup", "droneWarmup", "powerWarmup",
        "sameTypeWarmup", "invalidWarmup", "currentTier", "lastTier", "wasOccupied", "droneProgress", "totalDroneProgress"};
    static final String[] moduleFields = {"efficiency", "payload", "link", "lastChange"};

    static String unitBlocks() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        Scenario s;

        // Factories: a plan changed halfway, a unit walking out, one onto a belt, and one that nothing powers.
        s = new Scenario("factories", 50, 40);
        s.cheat(Team.sharded);
        s.rule("unitCap", 20);
        s.rule("unitBuildSpeedMultiplier", 6f);
        s.watchUnits().watch("ground-factory", factoryFields).watch("air-factory", factoryFields).watch("payload-conveyor", conveyorFields);
        s.place("ground-factory", 8, 8, 0);
        s.place("air-factory", 8, 20, 1);
        s.place("payload-conveyor", 8, 23, 1);
        s.place("ground-factory", 30, 8, 2, Team.crux);
        s.accepts(8, 8, "item", "silicon");
        s.accepts(8, 8, "item", "titanium");
        s.items(8, 8, "silicon", 20);
        s.accepts(8, 8, "item", "silicon");
        s.step(100, 10, 1f);
        s.sense(8, 8, LAccess.progress);
        s.sense(8, 8, LAccess.itemCapacity);
        s.config(8, 8, 1);
        s.accepts(8, 8, "item", "coal");
        s.step(180, 9, 1f);
        s.config(8, 20, named(ContentType.unit, "mono"));
        s.step(200, 20, 1.5f);
        s.config(8, 20, -1);
        s.step(40, 20, 1f);
        s.reread();
        out.add(s.end());

        // Reconstructors: fed by a factory, given what they take and don't, and told where units go.
        s = new Scenario("reconstructors", 50, 40);
        s.cheat(Team.sharded);
        s.rule("unitCap", 20);
        s.rule("unitBuildSpeedMultiplier", 6f);
        s.watchUnits().watch("air-factory", factoryFields).watch("additive-reconstructor", reconstructorFields)
            .watch("multiplicative-reconstructor", reconstructorFields);
        s.place("air-factory", 8, 8, 0);
        s.place("additive-reconstructor", 11, 8, 0);
        s.place("multiplicative-reconstructor", 20, 20, 1);
        s.accepts(11, 8, "item", "silicon");
        s.accepts(11, 8, "item", "copper");
        s.accepts(11, 8, "payload", "repair-point");
        s.flag("additive-reconstructor", "showAllCommands", false);
        s.cursor(11, 8);
        s.flag("additive-reconstructor", "showAllCommands", true);
        s.unitPayload(11, 8, 8, 8, "zenith");
        s.unitPayload(20, 20, 20, 20, "horizon");
        s.command(20, 20, 300f, 300f);
        s.config(11, 8, UnitCommand.moveCommand);
        s.command(11, 8, 240f, 80f);
        s.step(260, 10, 1f);
        s.sense(11, 8, LAccess.progress);
        s.sense(20, 20, LAccess.itemCapacity);
        s.step(200, 20, 1f);
        s.enabled(11, 8, false);
        s.step(100, 20, 1f);
        s.reread();
        out.add(s.end());

        // Repair points, a repair turret with coolant and a tower, over damaged units in and out of reach.
        s = new Scenario("repair", 60, 40);
        s.cheat(Team.sharded);
        s.rule("unitCap", 20);
        s.watchUnits().watch("repair-point", repairFields).watch("repair-turret", repairFields).watch("unit-repair-tower", towerFields);
        s.place("repair-point", 8, 8, 0);
        s.place("repair-turret", 20, 20, 0);
        s.place("unit-repair-tower", 40, 20, 0);
        s.liquid(20, 20, "cryofluid", 10f);
        s.unit("dagger", 100f, 70f, 0f, 50f, Team.sharded);
        s.unit("mace", 200f, 200f, 90f, 100f, Team.sharded);
        s.unit("dagger", 340f, 190f, 90f, 30f, Team.sharded);
        s.unit("dagger", 320f, 100f, 90f, 30f, Team.crux);
        s.step(200, 10, 1f);
        s.removeUnits();
        s.unit("fortress", 60f, 90f, 0f, 200f, Team.sharded);
        s.step(100, 10, 1.3f);
        s.reread();
        out.add(s.end());

        // The point cargo is taken to, dumping what it holds, and going stale once full with nowhere to dump.
        s = new Scenario("unload points", 30, 20);
        s.watch("unit-cargo-unload-point", pointFields);
        s.place("unit-cargo-unload-point", 5, 5, 0);
        s.place("container", 7, 5, 0);
        s.place("unit-cargo-unload-point", 15, 5, 0);
        s.config(5, 5, named(ContentType.item, "copper"));
        s.config(15, 5, named(ContentType.item, "lead"));
        s.items(5, 5, "copper", 60);
        s.items(15, 5, "lead", 100);
        s.accepts(15, 5, "item", "lead");
        s.step(400, 25, 1f);
        s.config(15, 5, null);
        s.step(20, 10, 1f);
        s.reread();
        out.add(s.end());

        // The cargo loader's drone, made and flying items to a point; then made again once it is lost.
        s = new Scenario("cargo loader", 40, 30);
        s.cheat(Team.sharded);
        s.rule("unitCap", 20);
        s.watchUnits().watch("unit-cargo-loader", cargoFields).watch("unit-cargo-unload-point", pointFields);
        s.place("unit-cargo-loader", 6, 6, 0);
        s.place("unit-cargo-unload-point", 24, 14, 0);
        s.config(24, 14, named(ContentType.item, "copper"));
        s.accepts(6, 6, "item", "copper");
        s.items(6, 6, "copper", 200);
        s.accepts(6, 6, "item", "copper");
        s.step(1400, 40, 1f);
        s.removeUnits();
        s.step(100, 20, 1f);
        s.reread();
        out.add(s.end());

        // An assembler and its module: drones, what it needs handed in, the unit it makes, and a gap when both go.
        s = new Scenario("assembler", 60, 50);
        s.cheat(Team.sharded);
        s.rule("unitCap", 40);
        s.rule("unitBuildSpeedMultiplier", 10f);
        s.watchUnits().watch("tank-assembler", assemblerFields).watch("basic-assembler-module", moduleFields);
        s.place("tank-assembler", 12, 20, 0);
        s.place("power-source", 9, 20, 0);
        s.accepts(12, 20, "payload", "tungsten-wall-large");
        s.accepts(12, 20, "payload", "carbide-wall-large");
        s.accepts(12, 20, "payload", "repair-point");
        s.step(200, 10, 1f);
        for(int i = 0; i < 10; i++){
            s.payload(12, 20, 12, 20, "tungsten-wall-large");
            s.step(40, 40, 1f);
        }
        for(int i = 0; i < 5; i++){
            s.unitPayload(12, 20, 12, 20, "stell");
            s.step(100, 50, 1f);
        }
        s.sense(12, 20, LAccess.progress);
        s.command(12, 20, 400f, 350f);
        s.step(500, 20, 1f);
        s.place("basic-assembler-module", 21, 11, 1);
        s.step(60, 10, 1f);
        s.accepts(21, 11, "payload", "carbide-wall-large");
        s.payload(21, 11, 21, 11, "carbide-wall-large");
        s.step(60, 10, 1f);
        s.remove(21, 11);
        s.step(40, 10, 1f);
        s.reread();
        out.add(s.end());

        return out.toString();
    }

    static final String[] factoryOrderFields = {"efficiency", "payload", "progress", "currentPlan", "time", "speedScl", "commandPos", "command"};
    static final String[] reconstructorOrderFields = {"efficiency", "payload", "progress", "constructing", "time", "speedScl", "commandPos", "command"};

    /** The unit blocks told what to do, on power and items of their own, with what gets in their way. */
    static String unitOrders() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        String[] asked = {"status", "canSetCommand", "unit", "config", "getCommandPosition", "shouldConsume", "fraction"};
        Scenario s;

        // Factories that wait to be allowed, whose units cost more, with commands that snap to a building of their team.
        // Only flying units are commanded: one on the ground asks ControlPathfinder's thread, which answers when it can.
        s = new Scenario("factory orders", 60, 40);
        s.rule("unitCap", 20);
        s.rule("unitBuildSpeedMultiplier", 7.3f);
        s.rule("unitCostMultiplier", 1.3f);
        s.rule("unitFactoryActivationDelay", 30f);
        s.watchUnits().watch("ground-factory", factoryOrderFields).watch("air-factory", factoryOrderFields);
        s.place("ground-factory", 8, 8, 0);
        s.place("power-source", 8, 6, 0);
        s.place("air-factory", 8, 20, 1);
        s.place("power-source", 8, 18, 0);
        s.place("air-factory", 24, 8, 0);
        s.place("power-source", 24, 6, 0);
        s.config(24, 8, named(ContentType.unit, "mono"));
        s.items(24, 8, "silicon", 60);
        s.items(24, 8, "lead", 30);
        s.place("container", 40, 30, 0);
        s.place("container", 30, 34, 0, Team.crux);
        s.ask(8, 8, asked);
        s.senseObject(8, 8, LAccess.config);
        s.items(8, 8, "silicon", 13);
        s.items(8, 8, "lead", 12);
        s.accepts(8, 8, "item", "lead");
        s.items(8, 8, "lead", 39);
        s.accepts(8, 8, "item", "lead");
        s.items(8, 8, "lead", 1);
        s.accepts(8, 8, "item", "lead");
        s.accepts(8, 8, "item", "coal");
        s.items(8, 20, "silicon", 70);
        s.config(8, 20, 0);
        s.config(8, 20, UnitCommand.enterPayloadCommand);
        s.command(8, 20, 322f, 237f);
        s.ask(8, 20, asked);
        s.step(29, 10, 1f);
        s.ask(8, 8, asked);
        s.step(115, 10, 1f);
        s.step(35, 1, 1f);
        s.commands();
        s.ask(8, 8, asked);
        s.sense(8, 8, LAccess.itemCapacity);
        s.sense(8, 8, LAccess.progress);
        s.command(8, 20, 242f, 270f);
        s.step(150, 5, 0.7f);
        s.config(8, 20, UnitCommand.moveCommand);
        s.command(8, 20, 322f, 237f);
        s.step(150, 10, 0.7f);
        s.command(8, 20, 100f, 30f);
        s.rule("unitCap", 3);
        s.step(200, 10, 1f);
        s.commands();
        s.created();
        s.config(8, 8, -1);
        s.accepts(8, 8, "item", "lead");
        s.set(8, 8, "currentPlan", 3);
        s.step(3, 1, 1f);
        s.set(8, 8, "currentPlan", 7);
        s.step(3, 1, 1f);
        s.config(8, 8, 1);
        s.flag("ground-factory", "configurable", false);
        s.step(3, 1, 1f);
        s.config(8, 8, 2);
        s.ask(8, 8, asked);
        s.step(3, 1, 1f);
        s.flag("ground-factory", "configurable", true);
        for(int i = -1; i < 4; i++){
            s.config(8, 8, i);
            s.ask(8, 8, asked);
            s.senseObject(8, 8, LAccess.config);
        }
        s.config(8, 8, 1);
        s.items(8, 8, "coal", 20);
        s.step(60, 10, 1f);
        s.ban("crawler");
        s.step(10, 2, 1f);
        s.ask(8, 8, asked);
        out.add(s.end());

        // Reconstructors the same way, handed units they can't take, and one that stands where another was.
        s = new Scenario("reconstructor orders", 60, 40);
        s.rule("unitCap", 20);
        s.rule("unitBuildSpeedMultiplier", 7.3f);
        s.rule("unitCostMultiplier", 1.3f);
        s.rule("unitFactoryActivationDelay", 30f);
        s.watchUnits().watch("additive-reconstructor", reconstructorOrderFields);
        s.place("additive-reconstructor", 11, 8, 0);
        s.place("power-source", 11, 6, 0);
        s.place("additive-reconstructor", 11, 24, 1);
        s.place("multiplicative-reconstructor", 30, 24, 1);
        s.place("container", 40, 34, 0);
        s.place("container", 30, 34, 0, Team.crux);
        s.ask(11, 8, asked);
        s.senseObject(11, 8, LAccess.config);
        s.items(11, 8, "silicon", 60);
        s.items(11, 8, "graphite", 51);
        s.items(11, 24, "silicon", 7);
        s.items(30, 24, "silicon", 5);
        s.overwrote(11, 8, 11, 24);
        s.overwrote(11, 8, 30, 24);
        s.step(2, 1, 1f);
        s.accepts(11, 8, "item", "graphite");
        s.items(11, 8, "graphite", 52);
        s.accepts(11, 8, "item", "graphite");
        s.items(11, 8, "graphite", 1);
        s.accepts(11, 8, "item", "graphite");
        s.accepts(11, 8, "item", "lead");
        s.sense(11, 8, LAccess.itemCapacity);
        s.config(11, 8, UnitCommand.enterPayloadCommand);
        s.command(11, 8, 100f, 190f);
        s.ask(11, 8, "getCommandPosition");
        s.command(11, 8, 322f, 270f);
        s.unitPayload(11, 8, 11, 8, "flare");
        s.unitPayload(11, 8, 11, 8, "flare");
        s.ask(11, 8, asked);
        s.senseObject(11, 8, LAccess.config);
        s.step(29, 10, 1f);
        s.step(20, 5, 1f);
        s.ask(11, 8, asked);
        s.step(40, 5, 1f);
        s.sense(11, 8, LAccess.progress);
        s.step(80, 1, 1f);
        s.commands();
        s.created();
        s.step(40, 5, 1f);
        // One that was told nothing takes its own type's command, and one that shows only its unit's commands.
        s.flag("additive-reconstructor", "showAllCommands", false);
        s.ask(11, 24, "canSetCommand");
        s.place("power-source", 11, 22, 0);
        s.items(11, 24, "silicon", 60);
        s.items(11, 24, "graphite", 60);
        s.unitPayload(11, 24, 11, 24, "mono");
        s.ask(11, 24, "canSetCommand");
        s.unitPayload(11, 8, 11, 8, "flare");
        s.ask(11, 8, "canSetCommand");
        s.place("additive-reconstructor", 40, 8, 0);
        s.unitPayload(40, 8, 40, 8, "dagger");
        s.ask(40, 8, "canSetCommand");
        s.flag("additive-reconstructor", "showAllCommands", true);
        s.step(160, 5, 0.9f);
        s.commands();
        s.created();
        s.config(11, 8, UnitCommand.moveCommand);
        s.command(11, 8, 242f, 270f);
        s.items(11, 8, "silicon", 60);
        s.unitPayload(11, 8, 11, 8, "mono");
        s.step(200, 10, 0.7f);
        s.command(11, 8, 260f, 100f);
        s.unitPayload(11, 8, 11, 8, "horizon");
        s.ask(11, 8, asked);
        s.step(100, 10, 1f);
        s.ban("horizon");
        s.unitPayload(11, 8, 11, 8, "flare");
        s.ban("mono");
        s.unitPayload(11, 8, 11, 8, "mono");
        s.ask(11, 8, asked);
        s.step(100, 10, 1f);
        out.add(s.end());

        // An assembler that is off, then on, loses a drone, is read back, and has a unit where it builds: one of its own
        // type, then another. A second one has no power.
        s = new Scenario("assembler orders", 60, 50);
        s.cheat(Team.sharded);
        s.rule("unitCap", 40);
        s.rule("unitBuildSpeedMultiplier", 9.7f);
        s.rule("unitCostMultiplier", 1.3f);
        s.watchUnits().watch("tank-assembler", assemblerFields).watch("mech-assembler", assemblerFields)
            .watch("basic-assembler-module", moduleFields);
        s.place("tank-assembler", 12, 24, 1);
        s.place("power-source", 9, 24, 0);
        s.place("mech-assembler", 44, 12, 2, Team.crux);
        s.enabled(12, 24, false);
        s.step(30, 5, 1f);
        s.enabled(12, 24, true);
        s.step(150, 10, 1f);
        s.killUnit(1);
        s.step(120, 6, 0.7f);
        s.load(12, 24);
        s.step(20, 4, 1f);
        s.ask(12, 24, "status", "unit", "getCommandPosition", "shouldConsume");
        for(int i = 0; i < 14; i++){
            s.payload(12, 24, 12, 24, "tungsten-wall-large");
            s.step(30, 30, 1f);
        }
        Vec2 spawn = ((mindustry.world.blocks.units.UnitAssembler.UnitAssemblerBuild)Scenario.build(12, 24)).getUnitSpawn().cpy();
        s.unit("vanquish", spawn.x + 4f, spawn.y - 6f, 90f, 500f, Team.sharded);
        s.step(40, 5, 1f);
        s.ask(12, 24, "status", "shouldConsume");
        s.removeUnits();
        s.step(20, 5, 1f);
        s.unit("fortress", spawn.x - 10f, spawn.y + 6f, 0f, 500f, Team.sharded);
        s.step(120, 8, 0.7f);
        s.unitPayload(12, 24, 12, 24, "stell");
        s.step(40, 20, 1f);
        s.accepts(12, 24, "payload", "tungsten-wall-large");
        s.removeUnits();
        s.step(150, 10, 1f);
        for(int i = 0; i < 5; i++){
            s.unitPayload(12, 24, 12, 24, "stell");
            s.step(80, 20, 0.9f);
        }
        s.ask(12, 24, "status", "shouldConsume");
        s.step(60, 5, 0.9f);
        s.sense(12, 24, LAccess.progress);
        // A module halfway through a unit starts the next tier's from nothing.
        s.place("basic-assembler-module", 3, 33, 0);
        s.step(4, 1, 1f);
        s.accepts(12, 24, "payload", "carbide-wall-large");
        s.accepts(3, 33, "payload", "carbide-wall-large");
        s.ask(12, 24, "unit");
        s.remove(3, 33);
        s.step(290, 20, 1f);
        s.command(12, 24, 130f, 380f);
        s.step(60, 1, 1f);
        s.commands();
        s.created();
        // Outside the map's limits it stops, and its drones die.
        s.rule("limitX", 30);
        s.rule("limitY", 0);
        s.rule("limitWidth", 30);
        s.rule("limitHeight", 50);
        s.rule("limitMapArea", true);
        s.step(20, 2, 1f);
        s.rule("limitMapArea", false);
        s.enabled(12, 24, true);
        s.step(60, 5, 1f);
        s.remove(9, 24);
        s.step(30, 5, 1f);
        s.enabled(12, 24, false);
        s.step(30, 5, 1f);
        out.add(s.end());

        // Where assemblers and their modules may go beside those there are, for both teams.
        s = new Scenario("assembler places", 46, 42);
        s.place("tank-assembler", 9, 9, 0);
        s.place("ship-assembler", 34, 8, 1);
        s.place("mech-assembler", 35, 33, 2);
        s.place("tank-assembler", 8, 33, 3);
        for(Team team : new Team[]{Team.sharded, Team.crux}){
            s.places("tank-assembler", team);
            s.places("basic-assembler-module", team);
        }
        out.add(s.end());

        return out.toString();
    }

    static final String[] launchFields = {"efficiency", "launchCounter"};
    static final String[] landingFields = {"efficiency", "config", "priority", "cooldown", "landParticleTimer", "arrivingTimer", "arriving", "liquidRemoved"};
    static final String[] acceleratorFields = {"efficiency", "heat", "statusLerp", "progress", "time", "launchHeat", "launching", "launchTime"};

    static String campaignBlocks() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        Scenario s;

        // Outside the campaign: a launch pad's pod carries its items nowhere, and a landing pad makes its own.
        s = new Scenario("custom game", 50, 40);
        s.cheat(Team.sharded);
        s.watch("launch-pad", launchFields).watch("advanced-launch-pad", launchFields).watch("landing-pad", landingFields)
            .watch("interplanetary-accelerator", acceleratorFields);
        s.place("launch-pad", 6, 6, 0);
        s.place("advanced-launch-pad", 14, 6, 0);
        s.cheat(Team.crux);
        s.place("landing-pad", 24, 6, 0);
        s.place("landing-pad", 34, 6, 0, Team.crux);
        s.place("container", 37, 6, 0, Team.crux);
        s.place("interplanetary-accelerator", 12, 24, 0);
        s.items(6, 6, "copper", 60);
        s.items(6, 6, "lead", 40);
        s.items(14, 6, "copper", 50);
        s.accepts(6, 6, "item", "lead");
        s.accepts(14, 6, "item", "copper");
        s.accepts(14, 6, "item", "lead");
        s.accepts(24, 6, "item", "lead");
        s.accepts(12, 24, "item", "silicon");
        s.accepts(12, 24, "item", "sand");
        s.cursor(6, 6);
        s.config(24, 6, named(ContentType.item, "lead"));
        s.config(34, 6, named(ContentType.item, "lead"));
        s.liquid(34, 6, "water", 3000f);
        s.step(600, 20, 1f);
        s.sense(6, 6, LAccess.progress);
        s.config(34, 6, null);
        s.step(800, 40, 1f);
        s.reread();
        out.add(s.end());

        // In a sector: the pod's items are exported, and two landing pads take turns at what arrives.
        s = new Scenario("campaign", 50, 40);
        s.campaign(15, 20, "copper", 90f);
        s.cheat(Team.sharded);
        s.watch("launch-pad", launchFields).watch("landing-pad", landingFields);
        s.place("launch-pad", 6, 6, 0);
        s.place("landing-pad", 14, 6, 0);
        s.place("landing-pad", 24, 6, 0);
        s.place("container", 17, 6, 0);
        s.place("container", 27, 6, 0);
        s.items(6, 6, "lead", 100);
        s.config(14, 6, named(ContentType.item, "copper"));
        s.config(24, 6, named(ContentType.item, "copper"));
        s.liquid(14, 6, "water", 3000f);
        s.liquid(24, 6, "water", 3000f);
        s.step(500, 20, 1f);
        s.sectorInfo("copper");
        s.config(24, 6, named(ContentType.item, "lead"));
        s.step(1000, 40, 1f);
        s.sectorInfo("copper");
        s.sectorInfo("lead");
        s.reread();
        out.add(s.end());

        return out.toString();
    }

    /** acceleratorlaunch.json: accelerators that launch a core at another planet (Scenario.launch). */
    static String acceleratorLaunch() throws Exception{
        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        Scenario s;

        for(float delta : new float[]{1f, 1.7f}){
            s = new Scenario("accelerator launch " + delta, 50, 40);
            s.campaign(15, 20, "copper", 90f);
            s.cheat(Team.sharded);
            s.place("interplanetary-accelerator", 20, 20, 0);
            s.place("battery", 24, 20, 0);
            // The core takes what it costs of these, and the rest goes along.
            s.items(20, 20, "copper", 8060);
            s.items(20, 20, "silicon", 5025);
            s.items(20, 20, "lead", 40);
            s.items(20, 20, "sand", 7);
            s.step(2, 1, 1f);
            s.launch(20, 20, delta);
            out.add(s.end());
        }

        return out.toString();
    }

    // unitoutputs.json: the tables of what a unit block makes, each as VectorsPower's Trees writes it. A case is the block,
    // whether there is a campaign, the units that are banned, those that are unlocked, whether its plans are made up
    // (madePlans) and the tree.

    /** An assembler's plans that content has none of: more than a row of each, nothing but blocks, and liquids. */
    static Seq<UnitAssembler.AssemblerUnitPlan> madePlans(){
        Seq<PayloadStack> many = new Seq<>(), few = new Seq<>();
        String[] parts = {"copper-wall", "titanium-wall", "router", "duo", "conveyor", "junction", "sorter"};
        for(int i = 0; i < parts.length; i++) many.add(new PayloadStack(block(parts[i]), i * 3 + 1));
        few.add(new PayloadStack(UnitTypes.dagger, 2));
        var first = new UnitAssembler.AssemblerUnitPlan(UnitTypes.dagger, 60f * 12.34f, many);
        var second = new UnitAssembler.AssemblerUnitPlan(UnitTypes.nova, 90f, few);
        second.itemReq = ItemStack.with(Items.copper, 10, Items.lead, 2000, Items.sand, 3, Items.coal, 4, Items.titanium, 5, Items.thorium, 6, Items.silicon, 7);
        second.liquidReq = LiquidStack.with(Liquids.water, 0.25f, Liquids.slag, 1f / 7f);
        var third = new UnitAssembler.AssemblerUnitPlan(UnitTypes.crawler, 6000f, many);
        third.itemReq = ItemStack.with(Items.copper, 10, Items.lead, 20, Items.sand, 30);
        third.liquidReq = new LiquidStack[0];
        return Seq.with(first, second, third);
    }

    /** blockbars.json: the bars and the cursors of the lane's blocks, in the states that change them. */
    static String blockBars() throws Exception{
        Core.bundle = I18NBundle.createEmptyBundle();
        for(String[] text : new String[][]{{"bar.progress", "{0}% built"}, {"bar.items", "{0} items"}, {"bar.loadprogress", "loading {0}"}, {"bar.unitcap", "{0} {1} of {2}"},
            {"bar.powerbuffer", "{0} of {1}"}, {"bar.launchcooldown", "launch"}, {"bar.cooldown", "cooldown"}}){
            Core.bundle.getProperties().put(text[0], text[1]);
        }
        UI.thousands = "k";
        UI.millions = "m";
        UI.billions = "b";
        @SuppressWarnings("unchecked")
        var icons = (ObjectMap<String, String>)Draws.field(mindustry.ui.Fonts.class, "stringIcons").get(null);
        // The nova has none.
        for(UnitType unit : content.units()) if(unit != UnitTypes.nova) icons.put(unit.name, "<" + unit.name + ">");

        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        MenuScenario s = new MenuScenario("payload bars", 50, 40);
        s.planet("erekir");
        s.place("constructor", 8, 8, 0);
        s.place("small-deconstructor", 18, 8, 0);
        s.place("payload-loader", 28, 8, 0);
        s.place("payload-unloader", 38, 8, 0);
        s.place("payload-loader", 8, 20, 0);
        s.place("payload-loader", 18, 20, 0);
        s.bars(8, 8);
        s.config(8, 8, block("tungsten-wall-large"));
        s.bars(8, 8);
        for(float progress : new float[]{0f, 17.3f, 1000f}){
            s.put(8, 8, "progress", progress);
            s.bars(8, 8);
        }
        for(float progress : new float[]{0f, 0.337f, 0.996f, 1f}){
            s.put(18, 8, "progress", progress);
            s.bars(18, 8);
        }
        s.bars(28, 8);
        s.payload(28, 8, 28, 8, "container", "copper", 120, "lead", 13);
        s.payload(38, 8, 38, 8, "container", "copper", 299);
        s.payload(8, 20, 8, 20, "battery", "power", 0.4f);
        s.payload(18, 20, 18, 20, "liquid-tank", "water", 321.5f);
        s.bars(28, 8);
        s.bars(38, 8);
        s.bars(8, 20);
        s.bars(18, 20);
        out.add(s.end());

        s = new MenuScenario("unit bars", 60, 60);
        s.place("ground-factory", 8, 8, 0);
        s.place("additive-reconstructor", 18, 8, 0);
        s.place("tank-assembler", 12, 24, 0);
        s.place("unit-cargo-loader", 30, 8, 0);
        int[][] all = {{8, 8}, {18, 8}, {12, 24}, {30, 8}};
        s.rule("unitCap", 5);
        for(int[] at : all) s.bars(at[0], at[1]);
        s.config(8, 8, -1);
        s.bars(8, 8);
        s.config(8, 8, UnitTypes.dagger);
        s.unitPayload(18, 8, 18, 8, "dagger");
        s.put(8, 8, "progress", 300f);
        s.put(18, 8, "progress", 123.4f);
        s.put(12, 24, "progress", 0.678f);
        for(int[] at : all) s.bars(at[0], at[1]);
        String[] made = {"dagger", "dagger", "mace", "vanquish", "vanquish", "vanquish", "manifold"};
        for(int i = 0; i < made.length; i++) s.unit(made[i], 300f + i * 20f, 400f, 0f, 100f, Team.sharded);
        s.unit("dagger", 100f, 400f, 0f, 100f, Team.crux);
        s.step(1, 1, 1f);
        for(int[] at : all) s.bars(at[0], at[1]);
        // Kinds that aren't counted.
        for(String type : new String[]{"dagger", "mace", "vanquish"}) s.unitFlag(type, "useUnitCap", false);
        s.unitFlag("manifold", "useUnitCap", false);
        for(int[] at : all) s.bars(at[0], at[1]);
        for(String type : new String[]{"dagger", "mace", "vanquish", "manifold"}) s.unitFlag(type, "useUnitCap", true);
        // One percent short of done.
        s.put(8, 8, "progress", 899f);
        s.put(18, 8, "progress", 598f);
        s.put(12, 24, "progress", 0.997f);
        s.rule("disableUnitCap", true);
        for(int[] at : all) s.bars(at[0], at[1]);
        s.rule("disableUnitCap", false);
        s.rule("unitCap", 0);
        s.rule("unitCapVariable", false);
        for(int[] at : all) s.bars(at[0], at[1]);
        s.config(8, 8, UnitTypes.nova);
        s.bars(8, 8);
        for(Team team : new Team[]{Team.sharded, Team.crux}) for(int[] at : all) s.pointer(at[0], at[1], team);
        s.place("additive-reconstructor", 40, 8, 0);
        s.unitPayload(40, 8, 40, 8, "poly");
        s.unlock("unit", "mace", true);
        s.pointer(18, 8, Team.sharded);
        s.pointer(18, 8, Team.crux);
        s.pointer(40, 8, Team.sharded);
        out.add(s.end());

        // Draws left it without one.
        ((mindustry.world.blocks.campaign.LandingPad)block("landing-pad")).consumeLiquid = Liquids.water;
        s = new MenuScenario("campaign bars", 60, 40);
        s.campaign(15, 20, "copper", 90f);
        s.place("interplanetary-accelerator", 12, 12, 0);
        s.place("battery-large", 17, 12, 0);
        s.place("battery-large", 17, 15, 0);
        s.place("landing-pad", 30, 10, 0);
        s.place("launch-pad", 40, 10, 0);
        s.place("advanced-launch-pad", 50, 10, 0);
        s.step(2, 2, 1f);
        for(float status : new float[]{0f, 0.013f, 0.42f, 1f}){
            s.charge(12, 12, status);
            s.bars(12, 12);
        }
        for(float cooldown : new float[]{0f, 0.29f, 1f}){
            s.put(30, 10, "cooldown", cooldown);
            s.bars(30, 10);
        }
        // The water it needs, short of it and with all of it.
        s.need(30, 10);
        s.liquid(30, 10, "water", 1499f);
        s.need(30, 10);
        s.liquid(30, 10, "water", 1f);
        s.need(30, 10);
        s.bars(30, 10);
        int[][] pads = {{40, 10}, {50, 10}};
        for(int[] at : pads){
            s.bars(at[0], at[1]);
            s.items(at[0], at[1], "copper", 37);
            s.items(at[0], at[1], "sand", 4);
            for(float counter : new float[]{12.5f, 333.3f, 1e6f}){
                s.put(at[0], at[1], "launchCounter", counter);
                s.bars(at[0], at[1]);
            }
        }
        int[][] four = {{12, 12}, {30, 10}, {40, 10}, {50, 10}};
        for(Team team : new Team[]{Team.sharded, Team.crux}) for(int[] at : four) s.pointer(at[0], at[1], team);
        out.add(s.end());

        s = new MenuScenario("pads' cursors out of a campaign", 50, 30);
        s.place("landing-pad", 30, 10, 0);
        s.place("launch-pad", 40, 10, 0);
        for(Team team : new Team[]{Team.sharded, Team.crux}) for(int x : new int[]{30, 40}) s.pointer(x, 10, team);
        out.add(s.end());
        return out.toString();
    }

    static String unitOutputs() throws Exception{
        VectorsPower.Trees.setup();
        String[] icons = {"cancel", "lock", "right"};
        for(String name : icons) Icon.class.getField(name).set(null, VectorsPower.Trees.drawable("icon-" + name));
        StringJoiner out = new StringJoiner(",\n", "{\"cases\": [\n", "\n]}\n");
        for(Block block : content.blocks()){
            boolean assembler = block instanceof UnitAssembler;
            if(!(block instanceof UnitFactory || block instanceof Reconstructor || assembler) || block.name.startsWith("test-")) continue;
            Seq<UnitType> made = new Seq<>();
            if(block instanceof UnitFactory f) for(var plan : f.plans) made.add(plan.unit);
            if(block instanceof Reconstructor r) for(var upgrade : r.upgrades) made.addAll(upgrade);
            if(block instanceof UnitAssembler a) for(var plan : a.plans) made.add(plan.unit);
            for(int i = 0; i < (assembler ? 6 : 5); i++){
                boolean campaign = i == 1 || i == 2 || i == 4, own = i == 5;
                state.rules.sector = campaign ? Planets.serpulo.sectors.get(15) : null;
                state.rules.bannedUnits.clear();
                StringJoiner banned = new StringJoiner(", ", "[", "]"), known = new StringJoiner(", ", "[", "]");
                Seq<UnitType> unlocked = new Seq<>();
                for(int n = 0; n < made.size; n++){
                    UnitType unit = made.get(n);
                    // Every other one is banned, and all but every third are known.
                    if((i == 3 || i == 4) && n % 2 == 1 && state.rules.bannedUnits.add(unit)) banned.add(quote(unit.name));
                    if((i == 2 || i == 4) && n % 3 != 2 && !unlocked.contains(unit)){
                        unlocked.add(unit);
                        known.add(quote(unit.name));
                        field(UnlockableContent.class, unit, "unlocked", true);
                    }
                }
                mindustry.world.meta.Stats stats = block.stats;
                Seq<UnitAssembler.AssemblerUnitPlan> plans = assembler ? ((UnitAssembler)block).plans : null;
                if(own) ((UnitAssembler)block).plans = madePlans();
                block.stats = new mindustry.world.meta.Stats();
                block.setStats();
                String tree = null;
                for(var category : block.stats.toMap().values()){
                    var values = category.get(mindustry.world.meta.Stat.output);
                    if(values != null) tree = VectorsPower.Trees.tree(VectorsPower.Trees.table(values.first()));
                }
                block.stats = stats;
                if(own) ((UnitAssembler)block).plans = plans;
                for(UnitType unit : unlocked) field(UnlockableContent.class, unit, "unlocked", false);
                out.add("[" + quote(block.name) + ", " + campaign + ", " + banned + ", " + known + ", " + own + ", " + quote(tree) + "]");
            }
        }
        state.rules.sector = null;
        state.rules.bannedUnits.clear();
        for(String name : icons) Icon.class.getField(name).set(null, null);
        return out.toString();
    }

    // blockmenus.json: what a building's configuration opens and what its information panel adds, on real elements with
    // made-up icons and a made-up font. Menus.tree says how an element is written.

    /** The menus of buildings in a client that has nothing but what they ask for. */
    static class Menus{
        static final Seq<String> log = new Seq<>();
        static Cons<Sector> chosen;
        static final Map<Object, String> styles = new IdentityHashMap<>();
        static final StringJoiner regions = new StringJoiner(", ", "[", "]");

        static class Config extends mindustry.ui.fragments.BlockConfigFragment{
            Building of;

            @Override
            public Building getSelected(){
                return of;
            }

            @Override
            public void hideConfig(){
                log.add("hide");
            }
        }

        static class Choose extends mindustry.ui.dialogs.PlanetDialog{
            @Override
            public void showSelect(Sector sector, Cons<Sector> listener){
                log.add("select from " + sector.id);
                chosen = listener;
            }
        }

        static arc.scene.ui.ImageButton.ImageButtonStyle button(String name){
            var style = new arc.scene.ui.ImageButton.ImageButtonStyle();
            style.up = VectorsPower.Trees.drawable(name + "-up");
            style.checked = VectorsPower.Trees.drawable(name + "-checked");
            styles.put(style.up, name);
            return style;
        }

        /** A made-up font: a letter's width comes from its code. */
        static Font font(){
            var data = new Font.FontData();
            data.capHeight = 13f;
            for(char ch = ' '; ch < 127; ch++){
                var glyph = new Font.Glyph();
                glyph.id = ch;
                glyph.width = ch % 7 + 3;
                glyph.height = 8;
                glyph.xadvance = ch % 5 + 4;
                data.setGlyph(ch, glyph);
            }
            return new Font(data, new TextureRegion(new Tex("font", 32, 32)), false);
        }

        static void setup() throws Exception{
            VectorsPower.Trees.setup();
            // The unit Draws made up.
            for(UnitType unit : content.units()) if(unit.name.startsWith("rodustry-")) unit.hidden = true;
            // Icons past what a button has room for, either way.
            Items.sand.selectionSize = 45f;
            Items.lead.selectionSize = -2f;
            // As a client does as it starts: a sector's destination is saved as its name.
            Core.settings.setJson(mindustry.io.JsonIO.json);
            Core.gl = Core.gl20 = new arc.mock.MockGL20();
            var font = font();
            Core.scene = new arc.scene.Scene();
            Core.scene.addStyle(arc.scene.ui.Label.LabelStyle.class, new arc.scene.ui.Label.LabelStyle(font, Color.white));
            Core.scene.addStyle(arc.scene.ui.Button.ButtonStyle.class, new arc.scene.ui.Button.ButtonStyle());
            UI.thousands = "K";
            mindustry.ui.Styles.outlineLabel = new arc.scene.ui.Label.LabelStyle(font, Color.white);
            var field = new arc.scene.ui.TextField.TextFieldStyle();
            field.font = font;
            field.fontColor = Color.white;
            Core.scene.addStyle(arc.scene.ui.TextField.TextFieldStyle.class, field);
            mindustry.gen.Tex.whiteui = (arc.scene.style.TextureRegionDrawable)VectorsPower.Trees.drawable("whiteui");
            for(String name : new String[]{"black3", "black6"}) mindustry.ui.Styles.class.getField(name).set(null, VectorsPower.Trees.drawable(name));
            for(String name : new String[]{"clearNoneTogglei", "clearNonei", "cleari"}) mindustry.ui.Styles.class.getField(name).set(null, button(name));
            mindustry.ui.Styles.smallPane = new arc.scene.ui.ScrollPane.ScrollPaneStyle();
            for(String name : new String[]{"cancel", "downOpen", "upOpen", "zoom"}) Icon.class.getField(name).set(null, VectorsPower.Trees.drawable("icon-" + name));
            for(UnitCommand command : content.unitCommands()){
                // One has an icon there is none of.
                if(!command.icon.equals("production")) Icon.icons.put(command.icon, (arc.scene.style.TextureRegionDrawable)VectorsPower.Trees.drawable("icon-" + command.icon));
            }
            for(String[] format : new String[][]{{"launch.destination", "to {0}"}, {"landing.sources", "from {0}"}, {"landing.import", "{0} at {1}"}}){
                Core.bundle.getProperties().put(format[0], format[1]);
            }
        }

        /**
         * An element: what it is, what is in it, its color where it isn't white, "off" where it's disabled, its tooltip, and
         * where it is and how big. T is a table with its background and cells, B an image button with its style and whether
         * it's checked, I an image, L a label, F a field with its text and message, and P a scroll pane with whether it's
         * kept from scrolling each way. A cell is its element and how it differs from a plain one.
         */
        static String tree(arc.scene.Element e) throws Exception{
            if(e == null) return "-";
            StringBuilder out = new StringBuilder();
            if(e instanceof arc.scene.ui.ScrollPane pane){
                out.append("P ").append(get(pane, "disableX")).append(" ").append(get(pane, "disableY")).append(" ").append(get(pane, "overscrollX")).append(" ").append(get(pane, "overscrollY"))
                    .append(" ").append(pane.getStyle() == mindustry.ui.Styles.smallPane).append(" [").append(tree(pane.getWidget())).append("]");
            }else if(e instanceof arc.scene.ui.TextField field){
                out.append("F '").append(field.getText()).append("' '").append(field.getMessageText()).append("'");
            }else if(e instanceof arc.scene.ui.Image image){
                out.append("I ").append(VectorsPower.Trees.icon(image.getDrawable())).append(" ").append(get(image, "scaling"));
            }else if(e instanceof arc.scene.ui.Label label){
                out.append("L '").append(label.getText()).append("' ").append(get(label, "wrap"));
            }else if(e instanceof arc.scene.ui.layout.Table table){
                if(e instanceof arc.scene.ui.ImageButton button) out.append("B ").append(styles.get(button.getStyle().up)).append(" ").append(VectorsPower.Trees.icon(button.getStyle().imageUp)).append(" ").append(button.isChecked());
                else out.append("T ").append(VectorsPower.Trees.icon(table.getBackground()));
                out.append(" ").append(table.getAlign()).append(" ").append(cells(table, 0));
            }else if(e instanceof mindustry.ui.ReqImage req){
                out.append("R ").append(req.valid()).append(" ").append(tree(req.getChildren().first()));
            }else if(e instanceof mindustry.ui.Bar bar){
                out.append("Bar '").append(get(bar, "name")).append("' ").append(VectorsPower.Trees.number(((arc.func.Floatp)get(bar, "fraction")).get()));
            }else if(e instanceof arc.scene.ui.layout.Stack stack){
                out.append("S [");
                for(var child : stack.getChildren()) out.append(tree(child)).append(";");
                out.append("]");
            }else throw new IllegalArgumentException(e.getClass().getName());
            if(!e.color.equals(Color.white)) out.append(" *").append(e.color);
            if(e instanceof arc.scene.utils.Disableable d && d.isDisabled()) out.append(" off");
            for(var listener : e.getListeners()){
                if(listener instanceof arc.scene.ui.Tooltip tip) out.append(" t").append(cells(tip.getContainer(), 0));
            }
            for(float at : new float[]{e.x, e.y, e.getWidth(), e.getHeight()}) out.append(" ").append(VectorsPower.Trees.number(at));
            return out.toString();
        }

        /** A table's cells from one on. */
        static String cells(arc.scene.ui.layout.Table table, int from) throws Exception{
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(int i = from; i < table.getCells().size; i++){
                var cell = table.getCells().get(i);
                StringBuilder one = new StringBuilder(tree(cell.get()));
                for(String name : VectorsPower.Trees.CELL){
                    String value = VectorsPower.Trees.number(VectorsPower.Trees.get(cell, name));
                    if(!value.equals(VectorsPower.Trees.number(VectorsPower.Trees.get(VectorsPower.Trees.plain, name)))) one.append(" ").append(name).append("=").append(value);
                }
                out.add(one);
            }
            return out.toString();
        }

        static Object get(Object of, String name) throws Exception{
            return Draws.field(of.getClass(), name).get(of);
        }

        static <T> void find(arc.scene.Element in, Class<T> type, Seq<T> out){
            if(type.isInstance(in)) out.add(type.cast(in));
            if(in instanceof arc.scene.Group group) for(var child : group.getChildren()) find(child, type, out);
        }

        static <T> Seq<T> all(arc.scene.Element in, Class<T> type){
            Seq<T> out = new Seq<>();
            find(in, type, out);
            return out;
        }

        static String config(Object value){
            return value instanceof MappableContent c ? c.name : String.valueOf(value);
        }
    }

    static class MenuScenario extends Scenario{
        final Seq<Sector> bases = new Seq<>();

        MenuScenario(String name, int w, int h){
            super(name, w, h);
        }

        /**
         * The bars of a building's block, in order. One that every block of its sort has is only its name. One of its own
         * is [its key, its value as it is made, and once it has acted: its text, its color, its blink's color, its fraction].
         */
        @SuppressWarnings("unchecked")
        void bars(int x, int y) throws Exception{
            Building b = build(x, y);
            var map = (OrderedMap<String, Func<Building, mindustry.ui.Bar>>)Draws.field(b.block.getClass(), "barMap").get(b.block);
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(String key : map.orderedKeys()){
                boolean pad = b.block instanceof mindustry.world.blocks.campaign.LaunchPad;
                if(key.equals("health") || key.equals("power") || key.startsWith("liquid") || (key.equals("items") && !pad)){
                    out.add(quote(key));
                    continue;
                }
                var bar = map.get(key).get(b);
                Class<?> type = mindustry.ui.Bar.class;
                float first = (Float)Draws.field(type, "value").get(bar);
                bar.act(0f);
                out.add("[" + quote(key) + ", " + bits(first) + ", " + quote((String)Draws.field(type, "name").get(bar)) + ", " + (bar.color.rgba() & 0xffffffffL) + ", "
                    + (((Color)Draws.field(type, "blinkColor").get(bar)).rgba() & 0xffffffffL) + ", " + bits(((arc.func.Floatp)Draws.field(type, "fraction").get(bar)).get()) + "]");
            }
            op("bars", at(x, y) + ", \"out\": " + out);
        }

        /** What a building's own consumer shows of itself, in a table. */
        void need(int x, int y) throws Exception{
            Building b = build(x, y);
            var table = new arc.scene.ui.layout.Table();
            for(var consumer : b.block.consumers) if(consumer.getClass().isAnonymousClass()) consumer.build(b, table);
            table.pack();
            op("need", at(x, y) + ", \"out\": " + quote(Menus.tree(table)));
        }

        /** A float field of a building. */
        void put(int x, int y, String name, float value) throws Exception{
            Building b = build(x, y);
            Draws.field(b.getClass(), name).set(b, value);
            op("put", at(x, y) + ", \"name\": " + quote(name) + ", \"value\": " + bits(value));
        }

        /** How full each battery of a building's graph is. */
        void charge(int x, int y, float status){
            for(Building battery : build(x, y).power.graph.batteries) battery.power.status = status;
            op("charge", at(x, y) + ", \"status\": " + bits(status));
        }

        /** The cursor over a building for a player of a team. */
        void pointer(int x, int y, Team team){
            player = Player.create();
            player.team(team);
            op("pointer", at(x, y) + ", \"team\": " + team.id + ", \"out\": " + quote(((Enum<?>)build(x, y).getCursor()).name()));
        }

        /** The planet whose content is shown. */
        void planet(String name){
            state.rules.planet = content.planet(name);
            op("planet", "\"name\": " + quote(name));
        }

        void unlock(String type, String name, boolean unlocked) throws Exception{
            VectorsPayloads.field(UnlockableContent.class, named(ContentType.valueOf(type), name), "unlocked", unlocked);
            op("unlock", "\"type\": " + quote(type) + ", \"name\": " + quote(name) + ", \"unlocked\": " + unlocked);
        }

        /** Gives a sector of Serpulo a core, exports of an item at a rate a tick, and a destination. */
        void base(int id, String item, float rate, int destination) throws Exception{
            Sector sector = Planets.serpulo.sectors.get(id);
            if(sector != state.rules.sector) sector.info = new SectorInfo();
            sector.info.hasCore = true;
            sector.save = (Saves.SaveSlot)unmade(Saves.SaveSlot.class);
            sector.info.destination = Planets.serpulo.sectors.get(destination);
            var stat = new SectorInfo.ExportStat();
            stat.mean = rate;
            sector.info.export.put((Item)named(ContentType.item, item), stat);
            bases.add(sector);
            op("base", "\"sector\": " + id + ", \"item\": " + quote(item) + ", \"rate\": " + bits(rate) + ", \"destination\": " + destination);
        }

        void legacy(boolean legacy){
            Planets.serpulo.campaignRules.legacyLaunchPads = legacy;
            op("legacy", "\"value\": " + legacy);
        }

        /** Every overload of buildTable: what it makes of the items. */
        void overloads() throws Exception{
            Block block = block("sorter");
            var items = content.items();
            Prov<Item> holder = () -> Items.lead;
            Cons<Item> consumer = item -> {};
            var tables = new arc.scene.ui.layout.Table[8];
            for(int i = 0; i < tables.length; i++) tables[i] = new arc.scene.ui.layout.Table();
            ItemSelection.buildTable(tables[0], items, holder, consumer);
            ItemSelection.buildTable(tables[1], items, holder, consumer, false);
            ItemSelection.buildTable(tables[2], items, holder, consumer, 7);
            ItemSelection.buildTable(block, tables[3], items, holder, consumer);
            ItemSelection.buildTable(block, tables[4], items, holder, consumer, false);
            ItemSelection.buildTable(block, tables[5], items, holder, consumer, 2, 6);
            ItemSelection.buildTable(tables[6], items, holder, consumer, 3, 5);
            ItemSelection.buildTable(block, tables[7], items, holder, consumer, false, 4, 3);
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            for(var table : tables){
                table.pack();
                out.add(quote(Menus.tree(table)));
            }
            op("overloads", "\"out\": " + out);
        }

        /** What each base exports to, and what is imported of an item. */
        String sectors() throws Exception{
            StringJoiner out = new StringJoiner(", ", "[", "]");
            for(Sector sector : bases){
                String key = sector.planet.name + "-s-" + sector.id + "-info";
                if(Core.settings.has(key)) Menus.log.add("saved " + sector.id);
                Core.settings.remove(key);
                float[] rates = sector.info.importRateCache;
                out.add("[" + (sector.info.destination == null ? -1 : sector.info.destination.id) + ", " + (rates == null ? "null" : bits(rates[Items.copper.id])) + "]");
            }
            return out.toString();
        }

        /**
         * Opens a building's configuration and does things to it: "click N" its Nth button, "type" into its search, "scroll"
         * to a place, "leave" its pane with the scroll focus on it or "pass" over it with it elsewhere, "choose" a sector, or one "abroad", or nothing. Each act is [what, what was
         * called, all of its elements, the block's selectScroll, the bases' sectors].
         */
        void menu(int x, int y, String... acts) throws Exception{
            Building b = build(x, y);
            var config = (Menus.Config)unmade(Menus.Config.class);
            config.of = b;
            Draws.select(b);
            set(control.input, "config", config);
            ui = (UI)unmade(UI.class);
            ui.planet = (Menus.Choose)unmade(Menus.Choose.class);
            Cons<EventType.ConfigEvent> listener = e -> Menus.log.add("configure " + Menus.config(e.value));
            Events.on(EventType.ConfigEvent.class, listener);
            headless = false;

            var table = new arc.scene.ui.layout.Table();
            Core.scene.add(table);
            StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
            for(String act : new Seq<String>().add("open").addAll(acts)){
                Menus.log.clear();
                String[] words = act.split(" ", 2);
                var pane = Menus.all(table, arc.scene.ui.ScrollPane.class).firstOpt();
                switch(words[0]){
                    case "open" -> b.buildConfiguration(table);
                    case "click" -> {
                        var buttons = Menus.all(table, arc.scene.ui.ImageButton.class);
                        int which = Integer.parseInt(words[1]);
                        if(which >= buttons.size)throw new IllegalArgumentException(buttons.size + " buttons for " + act + " of " + Arrays.toString(acts));
                        buttons.get(which).fireClick();
                    }
                    case "type" -> {
                        var field = Menus.all(table, arc.scene.ui.TextField.class).first();
                        field.setText(words.length == 1 ? "" : words[1]);
                        field.change();
                    }
                    case "scroll" -> pane.setScrollYForce(Float.parseFloat(words[1]));
                    case "leave", "pass" -> {
                        var focus = act.equals("leave") ? pane : table;
                        Core.scene.setScrollFocus(focus);
                        var event = new arc.scene.event.InputEvent();
                        event.type = arc.scene.event.InputEvent.InputEventType.exit;
                        pane.fire(event);
                        Menus.log.add("focus " + (Core.scene.getScrollFocus() == focus));
                    }
                    case "choose" -> Menus.chosen.get(Planets.serpulo.sectors.get(Integer.parseInt(words[1])));
                    case "abroad" -> Menus.chosen.get(Planets.erekir.sectors.get(Integer.parseInt(words[1])));
                }
                table.pack();
                Core.scene.act(1f / 60f);
                table.pack();
                String sectors = sectors();
                StringJoiner called = new StringJoiner(", ", "[", "]");
                for(String one : Menus.log) called.add(quote(one));
                out.add("[" + quote(act) + ", " + called + ", " + quote(Menus.tree(table)) + ", " + bits(b.block.selectScroll) + ", " + sectors + "]");
            }
            table.remove();
            headless = true;
            Events.remove(EventType.ConfigEvent.class, listener);
            op("menu", at(x, y) + ", \"acts\": " + out);
        }

        /** What a building's kind adds to the panel every building has, for a player of a team. */
        void display(int x, int y, Team team) throws Exception{
            Building b = build(x, y);
            player = Player.create();
            player.team(team);
            headless = false;
            var common = new arc.scene.ui.layout.Table();
            var type = java.lang.invoke.MethodType.methodType(void.class, arc.scene.ui.layout.Table.class);
            try{
                java.lang.invoke.MethodHandles.privateLookupIn(b.getClass(), java.lang.invoke.MethodHandles.lookup()).findSpecial(Building.class, "display", type, b.getClass()).invoke(b, common);
            }catch(Throwable e){
                throw new RuntimeException(e);
            }
            var table = new arc.scene.ui.layout.Table();
            Core.scene.add(table);
            b.display(table);
            table.pack();
            Core.scene.act(1f / 60f);
            table.pack();
            String panel = Menus.tree(table);
            // What the kind adds is also written alone, after a pack on its own.
            var alone = new arc.scene.ui.layout.Table();
            int from = common.getCells().size;
            boolean row = table.getCells().size > from && table.getCells().get(from - 1).isEndRow();
            for(int i = from; i < table.getCells().size; i++){
                var cell = table.getCells().get(i);
                var element = cell.get();
                alone.add(element).set(cell);
            }
            Core.scene.add(alone);
            alone.pack();
            String tree = Menus.tree(alone);
            alone.remove();
            table.remove();
            headless = true;
            player = null;
            op("display", at(x, y) + ", \"team\": " + team.id + ", \"row\": " + row + ", \"tree\": " + quote(tree) + ", \"panel\": " + quote(panel));
        }

        @Override
        String end(){
            for(Sector sector : bases) sector.save = null;
            return super.end();
        }
    }

    static String blockMenus() throws Exception{
        Menus.setup();
        StringJoiner out = new StringJoiner(",\n", "{\"scenarios\": [\n", "\n]}\n");
        MenuScenario s;

        // Rows enough to search and to scroll, and a source's, which has units too and is wider.
        s = new MenuScenario("constructor menu", 40, 40);
        s.planet("serpulo");
        s.place("constructor", 8, 8, 0);
        s.place("large-constructor", 20, 8, 0);
        s.menu(8, 8, "scroll 90", "wait", "leave");
        s.planet("erekir");
        s.menu(8, 8, "click 0", "wait", "click 3", "wait", "click 3", "pass", "leave");
        s.planet("serpulo");
        s.menu(20, 8, "wait", "click 2", "scroll 12.5", "wait", "type W", "click 1", "type scrap", "type nothing", "type", "click 34", "pass", "leave");
        // The place it was scrolled to is the block's, and what was searched for is gone.
        s.menu(8, 8, "wait");
        s.config(20, 8, null);
        s.menu(20, 8);
        out.add(s.end());

        s = new MenuScenario("source and router menus", 40, 40);
        s.planet("serpulo");
        s.place("payload-source", 8, 8, 0);
        s.place("payload-router", 20, 8, 0);
        s.place("reinforced-payload-router", 28, 8, 0);
        s.menu(8, 8, "type da", "click 0", "wait", "type flare", "click 0", "wait");
        s.menu(20, 8, "type dagger", "click 0", "wait", "click 0", "wait");
        s.planet("erekir");
        // 103 fill twelve rows of eight: one more and there would be a search.
        s.menu(8, 8, "click 102", "wait");
        s.menu(28, 8, "type stell", "click 0", "wait");
        // A planet's sun shows everything.
        s.planet("sun");
        s.menu(20, 8, "type wall", "scroll 40", "leave");
        out.add(s.end());

        s = new MenuScenario("the overloads", 10, 10);
        s.planet("erekir");
        s.overloads();
        out.add(s.end());

        s = new MenuScenario("unload point menu", 30, 30);
        s.planet("erekir");
        s.place("unit-cargo-unload-point", 8, 8, 0);
        s.menu(8, 8, "click 2", "wait", "click 2", "wait", "click 1", "wait");
        out.add(s.end());

        // A factory's units and then its unit's commands.
        s = new MenuScenario("factory menus", 50, 30);
        s.planet("serpulo");
        s.place("ground-factory", 8, 8, 0);
        s.place("air-factory", 18, 8, 0);
        s.place("naval-factory", 28, 8, 0);
        s.config(8, 8, -1);
        s.menu(8, 8, "wait");
        s.display(8, 8, Team.sharded);
        s.menu(8, 8, "click 0", "wait");
        s.display(8, 8, Team.crux);
        s.menu(8, 8, "wait", "click 2", "wait", "click 2");
        s.menu(8, 8, "wait");
        s.config(18, 8, named(ContentType.unit, "mono"));
        s.menu(18, 8, "wait", "click 2", "wait", "click 3", "wait");
        s.config(18, 8, named(ContentType.unit, "flare"));
        s.config(18, 8, named(ContentType.unit, "mono"));
        // The command it has by default, while it has none.
        for(int i = 2; i < 5; i++){
            s.config(18, 8, null);
            s.menu(18, 8, "wait", "click " + i, "wait");
        }
        s.unitFlag("mono", "allowChangeCommands", false);
        s.menu(18, 8, "wait");
        s.unitFlag("mono", "allowChangeCommands", true);
        s.menu(28, 8, "click 1");
        s.menu(28, 8, "wait", "click 3", "wait");
        s.ban("dagger");
        s.ban("nova");
        s.menu(8, 8, "wait");
        s.ban("crawler");
        s.menu(8, 8, "wait");
        out.add(s.end());

        s = new MenuScenario("campaign factory menu", 30, 30);
        s.campaign(15, 20, "copper", 90f);
        s.place("ground-factory", 8, 8, 0);
        s.place("payload-source", 18, 8, 0);
        s.menu(8, 8);
        s.unlock("unit", "nova", true);
        s.unlock("block", "router", true);
        s.unlock("block", "titanium-wall", true);
        s.menu(8, 8, "click 0", "wait");
        s.menu(8, 8, "wait", "click 4", "wait");
        s.menu(18, 8, "click 1", "wait", "click 2");
        s.unlock("unit", "nova", false);
        s.unlock("block", "router", false);
        s.unlock("block", "titanium-wall", false);
        out.add(s.end());

        // What it upgrades decides a reconstructor's commands, and one that shows all has them before.
        s = new MenuScenario("reconstructor menus", 50, 30);
        s.planet("serpulo");
        s.cheat(Team.sharded);
        s.place("additive-reconstructor", 10, 8, 0);
        s.place("tank-refabricator", 20, 8, 0);
        s.menu(10, 8, "click 0", "wait", "click 5", "wait");
        s.menu(20, 8);
        s.config(10, 8, null);
        s.rule("unitCap", 100);
        s.place("payload-source", 6, 8, 0);
        s.config(6, 8, named(ContentType.unit, "nova"));
        s.step(200, 200, 1f);
        s.menu(10, 8, "wait", "click 1", "wait");
        s.flag("additive-reconstructor", "showAllCommands", false);
        s.menu(10, 8, "wait", "click 0", "wait");
        s.flag("additive-reconstructor", "showAllCommands", true);
        out.add(s.end());

        s = new MenuScenario("pad menus", 50, 30);
        s.campaign(15, 20, "copper", 90f);
        s.place("landing-pad", 8, 8, 0);
        s.place("launch-pad", 18, 8, 0);
        s.place("landing-pad", 28, 8, 0, Team.crux);
        s.display(8, 8, Team.sharded);
        s.display(18, 8, Team.sharded);
        s.unlock("item", "copper", true);
        s.unlock("item", "lead", true);
        s.menu(8, 8, "click 2", "click 0", "wait");
        s.display(8, 8, Team.sharded);
        // Two that export it elsewhere, one that has it come here already, one that exports none and one of another item.
        s.base(15, "sand", 3f, 20);
        s.base(20, "copper", 0.25f, 30);
        s.base(30, "copper", 1.3f, 15);
        s.base(40, "copper", 0f, 30);
        s.base(50, "lead", 0.7f, 20);
        s.base(60, "copper", 0.1f, 30);
        s.display(8, 8, Team.sharded);
        s.display(8, 8, Team.crux);
        s.display(28, 8, Team.crux);
        s.display(18, 8, Team.sharded);
        s.display(18, 8, Team.crux);
        s.menu(8, 8, "wait", "click 3", "wait", "click 1", "wait", "click 3", "click 1", "click 3", "wait");
        s.config(8, 8, Items.copper);
        s.display(8, 8, Team.sharded);
        // Less than one a tick.
        s.base(30, "copper", 0.4f, 15);
        s.display(8, 8, Team.sharded);
        s.legacy(true);
        s.display(8, 8, Team.sharded);
        s.legacy(false);
        s.menu(28, 8);
        s.menu(18, 8, "click 0", "choose 60", "wait", "abroad 7", "choose 50");
        s.display(18, 8, Team.sharded);
        s.unlock("item", "copper", false);
        s.unlock("item", "lead", false);
        out.add(s.end());

        // It closes itself, and out of a campaign that is all.
        s = new MenuScenario("accelerator menu", 40, 40);
        s.place("interplanetary-accelerator", 20, 20, 0);
        s.menu(20, 20, "wait");
        out.add(s.end());

        s = new MenuScenario("pads out of a campaign", 50, 30);
        s.planet("serpulo");
        s.place("landing-pad", 8, 8, 0);
        s.place("launch-pad", 18, 8, 0);
        s.menu(8, 8, "click 4", "wait");
        s.display(8, 8, Team.sharded);
        s.menu(18, 8);
        s.display(18, 8, Team.sharded);
        out.add(s.end());

        // What the lane's other blocks need, before they have any and after.
        s = new MenuScenario("panels", 80, 40);
        s.planet("serpulo");
        s.place("constructor", 8, 8, 0);
        s.place("payload-loader", 16, 8, 0);
        s.place("payload-unloader", 24, 8, 0);
        s.place("deconstructor", 32, 8, 0);
        s.place("payload-mass-driver", 40, 8, 0);
        s.place("additive-reconstructor", 50, 8, 0);
        s.place("tetrative-reconstructor", 60, 14, 0);
        s.place("repair-turret", 70, 8, 0);
        s.place("air-factory", 8, 20, 0);
        s.place("unit-cargo-loader", 18, 20, 0);
        s.place("interplanetary-accelerator", 30, 26, 0);
        int[][] all = {{8, 8}, {16, 8}, {24, 8}, {32, 8}, {40, 8}, {50, 8}, {60, 14}, {70, 8}, {8, 20}, {18, 20}, {30, 26}};
        for(int[] at : all) s.display(at[0], at[1], Team.sharded);
        s.config(8, 8, block("copper-wall-large"));
        s.config(8, 20, named(ContentType.unit, "mono"));
        s.display(8, 8, Team.sharded);
        s.display(8, 20, Team.sharded);
        s.cheat(Team.sharded);
        s.step(3, 3, 1f);
        for(int[] at : all) s.display(at[0], at[1], Team.sharded);
        s.display(8, 8, Team.crux);
        out.add(s.end());

        // An assembler with its modules: one of a kind is shown once.
        s = new MenuScenario("assembler display", 60, 60);
        s.planet("erekir");
        s.cheat(Team.sharded);
        s.place("tank-assembler", 12, 20, 0);
        s.step(2, 2, 1f);
        s.display(12, 20, Team.sharded);
        s.place("basic-assembler-module", 21, 11, 1);
        s.step(2, 2, 1f);
        s.display(12, 20, Team.sharded);
        s.place("basic-assembler-module", 21, 29, 3);
        s.step(2, 2, 1f);
        s.display(12, 20, Team.sharded);
        s.display(12, 20, Team.crux);
        out.add(s.end());

        return out.toString();
    }

    static void field(Class<?> type, Object of, String name, Object value) throws Exception{
        Draws.field(type, name).set(of, value);
    }

    // Drawing.
    //
    // payloaddraws.json: what a building draws, with its fields set by hand and no world around it. Core.batch writes down
    // every call that reaches it, as VectorsView's does (tests/drawn.luau reads it), and every region of a block is a
    // texture named "<block>.<field>" with a size and no image. A case is:
    //   block, x, y (its tile), rot, time (Time.time), blends (what blends(0..3) answers), fields (the building's, set
    //   before each call), regions ([name, w, h]) and draws ([method, what it drew] in order).
    // A field's value is {"f": bits}, {"v": [bits, bits]}, {"i": int}, {"b": boolean}, {"content": [type, name]} or
    // {"payload": block}, a new building of that block, whose fullIcon is all it draws, or a building [block, x, y, id] or
    // a unit [x, y, rotation, hitSize, id] of its own. The field "copper" is an amount of it in the building's items, and
    // "tile" at true puts the building on emptyTile, as a payload's is. A block's fields in "clear" are null, or a
    // region that isn't found.

    static final class Tex extends Texture{
        final String name;

        Tex(String name, int width, int height){
            this.name = name;
            this.width = width;
            this.height = height;
        }

        @Override
        public boolean isDisposed(){
            return false;
        }

        @Override
        public String toString(){
            return name;
        }
    }
    static String f(float value){
        if(Float.isNaN(value) || Float.isInfinite(value)) return "\"" + value + "\"";
        return Float.toString(value);
    }
    static String blend(Blending b){
        return b == Blending.normal ? "\"normal\"" : b == Blending.additive ? "\"additive\"" : b == Blending.disabled ? "\"disabled\"" : "\"other\"";
    }
    static String name(TextureRegion region){
        return region instanceof TextureAtlas.AtlasRegion a ? a.name : region.texture == null ? "null" : region.texture.toString();
    }
    static String sprite(TextureRegion region, float x, float y, float ox, float oy, float w, float h, float rot, float color, float mix, float z, Blending blending){
        return "[\"r\", \"" + name(region) + "\", " + f(x) + ", " + f(y) + ", " + f(ox) + ", " + f(oy) + ", " + f(w) + ", " + f(h)
            + ", " + f(rot) + ", " + bits(color) + ", " + bits(mix) + ", " + f(z) + ", " + blend(blending)
            + (region.u == 0f && region.v == 0f && region.u2 == 1f && region.v2 == 1f ? "" : ", " + f(region.u) + ", " + f(region.v) + ", " + f(region.u2) + ", " + f(region.v2)) + "]";
    }
    static void quads(Seq<String> out, Texture texture, float[] v, int offset, int count, float z, Blending blending){
        for(int i = offset; i < offset + count; i += 24){
            StringBuilder s = new StringBuilder("[\"q\", \"" + texture + "\", " + f(z) + ", " + blend(blending) + ", " + bits(v[i + 5]));
            for(int c = i; c < i + 24; c += 6){
                s.append(", ").append(f(v[c])).append(", ").append(f(v[c + 1])).append(", ").append(bits(v[c + 2]))
                    .append(", ").append(f(v[c + 3])).append(", ").append(f(v[c + 4]));
            }
            out.add(s.append("]").toString());
        }
    }
    static final class Recorder extends Batch{
        final Seq<String> out = new Seq<>();
        /** For each entry of out, the shader it is drawn with and that shader's parameters, or null. */
        final Seq<String> shaded = new Seq<>();

        /** The renderer draws all of Layer.blockBuilding with Shaders.blockbuild, which only gets its parameters here. */
        void shade(){
            String now = "null";
            if(customShader == Shaders.build && customShader != null){
                Shaders.UnitBuildShader b = Shaders.build;
                now = "[\"build\", " + quote(name(b.region)) + ", " + f(b.progress) + ", " + f(b.time) + ", " + f(b.color.r) + ", " + f(b.color.g) + ", " + f(b.color.b) + ", " + f(b.color.a) + "]";
            }else if(z == Layer.blockBuilding){
                Shaders.BlockBuildShader b = Shaders.blockbuild;
                now = "[\"blockbuild\", " + quote(name(b.region)) + ", " + f(b.progress) + ", " + f(b.time) + ", " + f(b.alpha) + "]";
            }
            while(shaded.size < out.size) shaded.add(now);
        }

        @Override
        protected void draw(Texture texture, float[] vertices, int offset, int count){
            quads(out, texture, vertices, offset, count, z, blending);
            shade();
        }

        @Override
        protected void draw(TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            out.add(sprite(region, x, y, originX, originY, width, height, rotation, colorPacked, mixColorPacked, z, blending));
            shade();
        }

        @Override
        protected void flush(){
        }
    }
    static String take(){
        Seq<String> out = ((Recorder)Core.batch).out;
        String text = "[" + out.toString(", ") + "]";
        out.clear();
        ((Recorder)Core.batch).shaded.clear();
        return text;
    }

    /** The shaders of what take() returns next, if any: [[index, shader's name, its parameters...], ...], then the alpha
     *  that blockbuild is left with. */
    static String shaders(){
        StringJoiner text = new StringJoiner(", ", "[", "]");
        Seq<String> shaded = ((Recorder)Core.batch).shaded;
        for(int i = 0; i < shaded.size; i++) if(!shaded.get(i).equals("null")) text.add("[" + i + ", " + shaded.get(i).substring(1));
        if(text.length() > 2) text.add("[-1, \"after\", \"alpha\", " + f(Shaders.blockbuild.alpha) + "]");
        return text.toString();
    }

    static Object unmade(Class<?> type) throws Exception{
        Field unsafeField = Class.forName("sun.misc.Unsafe").getDeclaredField("theUnsafe");
        unsafeField.setAccessible(true);
        return unsafeField.get(null).getClass().getMethod("allocateInstance", Class.class).invoke(unsafeField.get(null), type);
    }

    static final class Draws{
        final StringBuilder json = new StringBuilder("{\"cases\": [\n");
        final Set<String> regions = new LinkedHashSet<>();
        boolean first = true;

        static Field field(Class<?> type, String name) throws Exception{
            for(Class<?> c = type; c != null; c = c.getSuperclass()){
                for(Field f : c.getDeclaredFields()){
                    if(f.getName().equals(name)){
                        f.setAccessible(true);
                        return f;
                    }
                }
            }
            throw new IllegalArgumentException("no field " + name + " in " + type);
        }

        void region(String name, int w, int h){
            Core.atlas.addRegion(name, new Tex(name, w, h), 0, 0, w, h);
            regions.add("[" + quote(name) + ", " + w + ", " + h + "]");
        }

        /** Gives a block (or a unit type) its regions; those left out stay without a texture. */
        void regions(UnlockableContent content, String... names) throws Exception{
            int size = content instanceof Block b ? b.size * 32 : 40;
            if(content instanceof Block b){
                b.teamRegion = Core.atlas.find("none");
                b.teamRegions = null;
            }
            for(int i = 0; i < names.length; i++){
                String name = content.name + "." + names[i];
                // Not square, and each its own size, so that no two could be taken for each other.
                region(name, size + i * 2, size + i);
                field(content.getClass(), names[i]).set(content, Core.atlas.find(name));
            }
        }

        static BuildPayload payload(String name){
            return new BuildPayload(block(name), Team.sharded);
        }

        String value(Object v){
            if(v instanceof Float f) return "{\"f\": " + bits(f) + "}";
            if(v instanceof Vec2 p) return "{\"v\": [" + bits(p.x) + ", " + bits(p.y) + "]}";
            if(v instanceof Integer i) return "{\"i\": " + i + "}";
            if(v instanceof Boolean b) return "{\"b\": " + b + "}";
            if(v instanceof UnitPayload p) return p.unit.type == blank ? "{\"blank\": true}" : "{\"carried\": [" + quote(p.unit.type.name) + ", " + bits(p.unit.rotation) + "]}";
            if(v instanceof Unit[] list){
                StringJoiner out = new StringJoiner(", ", "[", "]");
                for(Unit u : list){
                    mindustry.ai.types.AssemblerAI ai = (mindustry.ai.types.AssemblerAI)u.controller();
                    out.add("[" + bits(u.x) + ", " + bits(u.y) + ", " + bits(u.rotation) + ", " + bits(ai.targetPos.x) + ", " + bits(ai.targetPos.y) + ", " + bits(ai.targetAngle) + "]");
                }
                return "{\"drones\": " + out + "}";
            }
            if(v instanceof BuildPayload p) return "{\"payload\": " + quote(p.block().name) + "}";
            if(v instanceof Building b) return "{\"building\": [" + quote(b.block.name) + ", " + b.tile.x + ", " + b.tile.y + ", " + b.id + "]}";
            if(v instanceof Unit u) return "{\"unit\": [" + bits(u.x) + ", " + bits(u.y) + ", " + bits(u.rotation) + ", " + bits(u.hitSize) + ", " + u.id + "]}";
            if(v instanceof UnlockableContent c) return "{\"content\": [" + quote(c.getContentType().name()) + ", " + quote(c.name) + "]}";
            throw new IllegalArgumentException("value " + v);
        }

        /** One case: calls are the building's methods, or "plan" for its block's drawPlanRegion. */
        static Building building(String name, int x, int y, int id) throws Exception{
            Block block = block(name);
            Tile tile = new Tile(x, y);
            field(Tile.class, "block").set(tile, block);
            Building b = made(block.newBuilding(), block);
            b.tile = tile;
            b.set(tile.drawx(), tile.drawy());
            b.id = id;
            return b;
        }

        String[] clear = {};
        /** The case's other buildings: each stands on a map of 60 by 60. */
        Building[] near = {};
        /** Whether shields are animated, for a case that asks the renderer. Null leaves it without one. */
        Boolean animated;
        /** The building selected as a block is placed, or null. */
        Building selected;

        /** After each call: a sprite and a line, which show the color, layer, scale and stroke that the call left. */
        static void probe(){
            Draw.rect("probe", 1f, 2f);
            Lines.line(3f, 4f, 5f, 6f);
        }

        /** Shows b's settings, as a player who tapped it sees them. Null shows nothing. */
        static void select(Building b) throws Exception{
            Field unsafeField = Class.forName("sun.misc.Unsafe").getDeclaredField("theUnsafe");
            unsafeField.setAccessible(true);
            Object unsafe = unsafeField.get(null);
            java.lang.reflect.Method make = unsafe.getClass().getMethod("allocateInstance", Class.class);
            control = (mindustry.core.Control)make.invoke(unsafe, mindustry.core.Control.class);
            control.input = (mindustry.input.InputHandler)make.invoke(unsafe, mindustry.input.DesktopInput.class);
            Object config = make.invoke(unsafe, mindustry.ui.fragments.BlockConfigFragment.class);
            Object table = make.invoke(unsafe, arc.scene.ui.layout.Table.class);
            field(table.getClass(), "visible").set(table, true);
            field(config.getClass(), "table").set(config, table);
            field(config.getClass(), "selected").set(config, b);
            field(mindustry.input.InputHandler.class, "config").set(control.input, config);
        }

        void add(Building b, int x, int y, int rot, float time, boolean[] blends, Object[] fields, String... calls) throws Exception{
            Block block = b.block;
            Tile tile = new Tile(x, y);
            field(Tile.class, "block").set(tile, block);
            Time.time = time;
            StringJoiner cleared = new StringJoiner(", ", "[", "]");
            for(String name : clear){
                field(block.getClass(), name).set(block, name.endsWith("Region") ? Core.atlas.find("none") : null);
                cleared.add(quote(name));
            }
            mindustry.world.Tiles map = world.tiles;
            world.tiles = new mindustry.world.Tiles(60, 60);
            world.tiles.fill();
            StringJoiner others = new StringJoiner(", ", "[", "]");
            for(Building other : near){
                field(Tile.class, "block").set(world.tile(other.tile.x, other.tile.y), other.block);
                world.tile(other.tile.x, other.tile.y).build = other;
                other.tile = world.tile(other.tile.x, other.tile.y);
                others.add("[" + quote(other.block.name) + ", " + other.tile.x + ", " + other.tile.y + ", " + other.rotation + "]");
            }
            select(selected);
            mindustry.core.Renderer before = renderer;
            if(animated != null){
                renderer = (mindustry.core.Renderer)unmade(mindustry.core.Renderer.class);
                renderer.animateShields = animated;
            }
            StringJoiner sets = new StringJoiner(", ", "{", "}"), draws = new StringJoiner(",\n  ", "[", "]");
            for(int i = 0; i < fields.length; i += 2) sets.add(quote((String)fields[i]) + ": " + value(fields[i + 1]));
            for(String call : calls){
                b.tile = tile;
                b.rotation = rot;
                b.set(tile.drawx(), tile.drawy());
                for(int i = 0; i < fields.length; i += 2){
                    if(fields[i].equals("copper")){
                        b.items.set(Items.copper, (Integer)fields[i + 1]);
                        continue;
                    }
                    if(fields[i].equals("tile")){
                        b.tile = emptyTile;
                        continue;
                    }
                    Field f = field(b.getClass(), (String)fields[i]);
                    // Another building goes into the queue or the list.
                    if(f.get(b) instanceof arc.struct.Queue<?> || f.get(b) instanceof Seq<?>){
                        for(java.lang.reflect.Method m : f.get(b).getClass().getMethods()){
                            if(m.getName().equals("clear") && m.getParameterCount() == 0) m.invoke(f.get(b));
                        }
                        if(f.get(b) instanceof arc.struct.Queue q) q.add(fields[i + 1]);
                        if(f.get(b) instanceof Seq q && fields[i + 1] instanceof Unit[] list) for(Unit u : list) q.add(u);
                        else if(f.get(b) instanceof Seq q) q.add(fields[i + 1]);
                        continue;
                    }
                    if(fields[i + 1] instanceof Vec2 v) ((Vec2)f.get(b)).set(v);
                    else f.set(b, fields[i + 1]);
                }
                Draw.reset();
                Draw.scl();
                Draw.z(Layer.block);
                take();
                unshade();
                if(call.equals("placeNear")){
                    block.drawPlace(x, y, rot, true);
                }else if(call.startsWith("place")){
                    // Off the world, where no power node is near.
                    block.drawPlace(x + 1000, y, rot, call.equals("place"));
                }else if(call.equals("plan")){
                    block.drawPlanRegion(new BuildPlan(x, y, rot, block), new Seq<>());
                }else{
                    b.getClass().getMethod(call).invoke(b);
                }
                probe();
                String shaders = shaders();
                draws.add("[" + quote(call) + ", " + take() + (shaders.equals("[]") ? "" : ", " + shaders) + "]");
            }
            world.tiles = map;
            control = null;
            renderer = before;
            json.append(first ? "" : ",\n").append("{\"block\": ").append(quote(block.name)).append(", \"x\": ").append(x).append(", \"y\": ").append(y)
                .append(", \"rot\": ").append(rot).append(", \"time\": ").append(bits(time)).append(", \"blends\": ").append(Arrays.toString(blends))
                .append(", \"near\": ").append(others)
                .append(animated == null ? "" : ", \"animated\": " + animated)
                .append(selected == null ? "" : ", \"selected\": " + value(selected)).append(", \"clear\": ").append(cleared).append(", \"fields\": ").append(sets).append(",\n \"draws\": ").append(draws).append("}");
            first = false;
        }

        /** A unit payload's warning over a unit type that draws nothing: [overlayTime, Time.delta, what it drew, overlayTime after]. */
        /** Content can't be made twice. */
        static UnitType blank;

        /** A payload of a unit type that only draws one region, turned as the unit is: its size is the unit's elevation, and the scale. */
        UnitPayload blank() throws Exception{
            if(!Core.atlas.has("warned")) region("warned", 50, 34);
            if(blank == null) blank = new UnitType("rodustry-blank"){
                @Override public void draw(Unit unit){
                    Draw.rect("warned", unit.x, unit.y, unit.elevation * 10f + 1f, Draw.xscl, unit.rotation);
                }
            };
            Unit unit = UnitTypes.mono.create(Team.sharded);
            unit.type = blank;
            unit.elevation = 0.75f;
            unit.set(41.5f, -3f);
            return new UnitPayload(unit);
        }

        /** A unit payload's warning: [overlayTime, delta, what it draws, overlayTime after, the unit's elevation, the layer]. */
        void warnings() throws Exception{
            UnitPayload pay = blank();
            Unit unit = pay.unit;
            pay.overlayRegion = Core.atlas.find("warned");
            StringJoiner out = new StringJoiner(",\n ", "[", "]");
            for(float[] at : new float[][]{{0f, 1f}, {1f, 1f}, {0.6f, 0.5f}, {0.35f, 1.7f}, {0.02f, 3f}}){
                pay.overlayTime = at[0];
                Time.delta = at[1];
                Draw.reset();
                Draw.scl(0.5f);
                Draw.z(Layer.blockOver);
                take();
                pay.draw();
                float layer = Draw.z();
                probe();
                out.add("[" + bits(at[0]) + ", " + bits(at[1]) + ", " + take() + ", " + bits(pay.overlayTime) + ", " + bits(unit.elevation) + ", " + bits(layer) + "]");
            }
            // With no region of its own, it warns with the icon. So does a deconstructor.
            region("warning-icon", 34, 31);
            Icon.warning = new arc.scene.style.TextureRegionDrawable(Core.atlas.find("warning-icon"));
            pay.overlayRegion = null;
            PayloadDeconstructor taker = (PayloadDeconstructor)block("deconstructor");
            PayloadDeconstructor.PayloadDeconstructorBuild build = made(taker.new PayloadDeconstructorBuild(){
                @Override public boolean blends(int i){ return false; }
            }, taker);
            build.set(21.5f, 64f);
            StringJoiner icons = new StringJoiner(",\n ", "[", "]");
            for(float[] at : new float[][]{{0f, 1f}, {1f, 1f}, {0.6f, 0.5f}, {0.35f, 1.7f}, {0.02f, 3f}}){
                pay.overlayTime = build.overlayTime = at[0];
                Time.delta = at[1];
                StringJoiner row = new StringJoiner(", ", "[", "]").add(bits(at[0])).add(bits(at[1]));
                for(int i = 0; i < 2; i++){
                    Draw.reset();
                    Draw.scl();
                    Draw.z(Layer.blockOver);
                    take();
                    if(i == 0) pay.draw();
                    else build.draw();
                    row.add(bits(Draw.z()));
                    probe();
                    row.add(take()).add(bits(i == 0 ? pay.overlayTime : build.overlayTime));
                }
                icons.add(row.toString());
            }
            Icon.warning = null;
            Time.delta = 1f;
            Draw.scl();
            extra = ", \"warnings\": " + out + ", \"icons\": " + icons;
        }

        String extra = "";

        String end(){
            return json + "\n]" + extra + ", \"regions\": [" + String.join(", ", regions) + "]}\n";
        }

        static boolean[] sides(int bits){
            return new boolean[]{(bits & 1) != 0, (bits & 2) != 0, (bits & 4) != 0, (bits & 8) != 0};
        }

        /** The shaders that things under construction are drawn with, as they start. */
        static void unshade() throws Exception{
            if(Shaders.build == null) Shaders.build = (Shaders.UnitBuildShader)unmade(Shaders.UnitBuildShader.class);
            if(Shaders.blockbuild == null) Shaders.blockbuild = (Shaders.BlockBuildShader)unmade(Shaders.BlockBuildShader.class);
            Shaders.build.color = new Color();
            Shaders.blockbuild.region = Core.atlas.find("probe");
            Shaders.blockbuild.progress = Shaders.blockbuild.time = 0f;
            Shaders.blockbuild.alpha = 1f;
        }

        /** A drone of an assembler's at a place, sent to another. */
        static Unit drone(float x, float y, float rotation, float toX, float toY, float toAngle){
            Unit unit = UnitTypes.assemblyDrone.create(Team.sharded);
            unit.set(x, y);
            unit.rotation = rotation;
            mindustry.ai.types.AssemblerAI ai = new mindustry.ai.types.AssemblerAI();
            unit.controller(ai);
            ai.targetPos.set(toX, toY);
            ai.targetAngle = toAngle;
            return unit;
        }

        static Draws start(){
            // The campaign's scenarios leave their sector, under which nothing is unlocked.
            state.rules.sector = null;
            Core.batch = new Recorder();
            Core.atlas = new TextureAtlas();
            Core.camera = new Camera();
            Draws d = new Draws();
            d.region("error", 32, 32);
            Core.atlas.setErrorRegion("error");
            for(String s : new String[]{"white", "circle", "circle-shadow", "square-shadow", "block-select", "probe"}) d.region(s, s.equals("white") ? 1 : 60, s.equals("white") ? 1 : 60);
            return d;
        }

        static <T extends Building> T made(T b, Block block){
            b.create(block, Team.sharded);
            return b;
        }

        static String units() throws Exception{
            Draws d = start();
            d.regions(UnitTypes.dagger, "fullIcon", "uiIcon");
            d.regions(UnitTypes.nova, "fullIcon", "uiIcon");
            int n = 0;

            Block factory = block("ground-factory");
            d.regions(factory, "region", "topRegion", "outRegion");
            for(int rot = 0; rot < 4; rot++){
                d.add(made(factory.newBuilding(), factory), 7, 6, rot, 0f, sides(0), new Object[]{"currentPlan", -1}, "draw", "drawSelect", "plan");
            }
            d.add(made(factory.newBuilding(), factory), 7, 6, 0, 0f, sides(0), new Object[]{"currentPlan", 0}, "drawSelect");

            for(String name : new String[]{"additive-reconstructor", "multiplicative-reconstructor"}){
                Reconstructor maker = (Reconstructor)block(name);
                d.regions(maker, "region", "topRegion", "inRegion", "outRegion");
                for(int sides : new int[]{0, 4, 13}){
                    boolean[] on = sides(sides);
                    d.add(made(maker.new ReconstructorBuild(){
                        @Override public boolean blends(int i){ return on[i]; }
                    }, maker), 9, 9, n++ % 4, 0f, on, new Object[0], "draw", "plan");
                    // A unit it can't upgrade passes through.
                    if(sides == 4) d.add(made(maker.new ReconstructorBuild(){
                        @Override public boolean blends(int i){ return on[i]; }
                    }, maker), 9, 9, 1, 0f, on, new Object[]{"payload", d.blank(), "payVector", new Vec2(4f, -2.5f), "payRotation", 45f}, "draw");
                }
            }

            Block tower = block("unit-repair-tower");
            d.regions(tower, "region", "glow");
            d.add(made(tower.newBuilding(), tower), 12, 11, 0, 5f, sides(0), new Object[]{"warmup", 0.001f, "totalProgress", 3f}, "draw", "drawSelect", "place");
            d.add(made(tower.newBuilding(), tower), 12, 11, 0, 133.5f, sides(0), new Object[]{"warmup", 0.7f, "totalProgress", 12.34f}, "draw");
            d.add(made(tower.newBuilding(), tower), 12, 11, 0, 7f, sides(0), new Object[]{"warmup", 0.25f, "totalProgress", 5.5f}, "draw");
            d.add(made(tower.newBuilding(), tower), 12, 11, 0, 20000.25f, sides(0), new Object[]{"warmup", 1f, "totalProgress", 0.9f}, "draw");

            Unit walker = UnitTypes.dagger.create(Team.sharded);
            walker.set(88.5f, 140.25f);
            walker.rotation = 37.5f;
            walker.id = 4321;
            Unit runner = UnitTypes.mono.create(Team.sharded);
            runner.set(171.25f, 100f);
            runner.rotation = -80f;
            runner.id = 900;
            for(String name : new String[]{"repair-point", "repair-turret"}){
                Block turret = block(name);
                d.regions(turret, "region", "baseRegion", "laser", "laserEnd", "laserTop", "laserTopEnd");
                d.add(made(turret.newBuilding(), turret), 15, 13, 0, 0f, sides(0), new Object[]{"id", 50}, "draw", "drawSelect", "place");
                d.add(made(turret.newBuilding(), turret), 15, 13, 0, 71.25f, sides(0),
                    new Object[]{"id", 51, "rotation", 201.5f, "strength", 0.8f, "lastEnd", new Vec2(90f, 80f)}, "draw");
                d.add(made(turret.newBuilding(), turret), 15, 13, 0, 912.7f, sides(0),
                    new Object[]{"id", 52, "rotation", 118f, "strength", 0.35f, "target", runner}, "draw", "draw");
                // One right at the turret's muzzle, which its beam is no shorter for.
                Unit close = UnitTypes.dagger.create(Team.sharded);
                close.set(15 * tilesize + turret.offset + Angles.trnsx(60f, ((RepairTurret)turret).length) + 0.5f, 13 * tilesize + turret.offset + Angles.trnsy(60f, ((RepairTurret)turret).length) - 0.25f);
                close.id = 77;
                d.add(made(turret.newBuilding(), turret), 15, 13, 0, 44.5f, sides(0), new Object[]{"id", 54, "rotation", 60f, "strength", 1f, "target", close}, "draw");
                d.add(made(turret.newBuilding(), turret), 15, 13, 0, 100001.5f, sides(0),
                    new Object[]{"id", 53, "rotation", -12.5f, "strength", 1f, "target", walker}, "draw");
            }

            // drawBeam itself, at a building, as a unit's repair beam draws it.
            RepairTurret point = (RepairTurret)block("repair-point");
            Building hurt = building("ground-factory", 20, 16, 901);
            Vec2 end = new Vec2(), off = new Vec2();
            Time.time = 345.5f;
            Draw.reset();
            Draw.z(Layer.block);
            take();
            RepairTurret.drawBeam(100f, 90f, 33f, 5f, 7, hurt, Team.sharded, 0.9f, 2f, 6f, 1f, end, off, point.laserColor, point.laserTopColor,
                point.laser, point.laserEnd, point.laserTop, point.laserTopEnd);
            d.extra = ", \"beam\": {\"time\": " + bits(345.5f) + ", \"target\": " + d.value(hurt) + ", \"end\": " + d.value(end) + ", \"draws\": " + take() + "}";

            for(String name : new String[]{"tank-assembler", "mech-assembler"}){
                UnitAssembler maker = (UnitAssembler)block(name);
                d.regions(maker, "region", "topRegion", "inRegion", "sideRegion1", "sideRegion2");
                for(int rot = 0; rot < 4; rot++){
                    boolean[] on = sides(new int[]{0, 9, 6, 15}[rot]);
                    Object[] held = rot == 1 ? new Object[]{"tile", true} : new Object[]{"tile", true, "payload", payload("payload-conveyor"), "payVector", new Vec2(-7f, rot)};
                    if(rot == 0) d.regions(block("payload-conveyor"), "fullIcon");
                    d.add(made(maker.new UnitAssemblerBuild(){
                        @Override public boolean blends(int i){ return on[i]; }
                    }, maker), 21, 22, rot, 0f, on, held, "draw");
                    d.add(made(maker.newBuilding(), maker), 21, 22, rot, 0f, on, rot == 0 ? new Object[]{"modules", building("basic-assembler-module", 30, 20 + rot, 902)} : new Object[]{"invalidWarmup", rot * 0.3f}, "drawSelect", "plan", "place", "placeInvalid");
                }
            }

            UnitAssemblerModule module = (UnitAssemblerModule)block("basic-assembler-module");
            d.regions(module, "region", "topRegion", "inRegion", "sideRegion1", "sideRegion2");
            for(int rot = 0; rot < 4; rot++){
                boolean[] on = sides(new int[]{0, 9, 6, 15}[rot]);
                d.add(made(module.new UnitAssemblerModuleBuild(){
                    @Override public boolean blends(int i){ return on[i]; }
                }, module), 17, 5, rot, 0f, on, rot == 2 ? new Object[]{"link", building("tank-assembler", 20, 9, 901)} : new Object[]{"payload", payload("payload-conveyor")}, "draw", "drawSelect", "plan");
            }

            Block loader = block("unit-cargo-loader");
            d.regions(loader, "region");
            d.add(made(loader.newBuilding(), loader), 4, 4, 0, 333.3f, sides(0), new Object[]{"unit", walker, "readyness", 0.45f}, "draw");
            Block unload = block("unit-cargo-unload-point");
            d.regions(unload, "region", "topRegion");
            d.add(made(unload.newBuilding(), unload), 4, 4, 0, 0f, sides(0), new Object[0], "draw", "drawSelect");
            d.regions(Items.titanium, "fullIcon");
            d.add(made(unload.newBuilding(), unload), 4, 4, 0, 0f, sides(0), new Object[]{"item", Items.titanium}, "draw", "drawSelect");

            // What is being made.
            d.add(made(factory.newBuilding(), factory), 7, 6, 2, 0f, sides(0), new Object[]{"currentPlan", 0, "progress", 900f, "speedScl", 0.65f, "time", 47.5f}, "draw");
            // A unit held turns with its block.
            d.add(made(factory.newBuilding(), factory), 7, 6, 3, 0f, sides(0), new Object[]{"currentPlan", -1, "payload", d.blank(), "payVector", new Vec2(1.5f, -3f), "payRotation", 45f}, "draw");
            d.regions(UnitTypes.fortress, "fullIcon");
            d.regions(UnitTypes.mace, "fullIcon");
            float[][] rebuilt = {{0f, 0f}, {333f, 0.005f}};
            for(float[] at : rebuilt){
                Reconstructor maker = (Reconstructor)block("additive-reconstructor");
                Unit dagger = UnitTypes.dagger.create(Team.sharded);
                dagger.rotation = 123.5f;
                d.add(made(maker.newBuilding(), maker), 9, 9, 1, 0f, sides(0),
                    new Object[]{"payload", new UnitPayload(dagger), "payVector", new Vec2(at[1], 0f), "payRotation", 90f, "progress", at[0], "speedScl", 0.8f, "time", 1234.5f}, "draw");
            }
            d.regions(((UnitCargoLoader)loader).unitType, "fullIcon");
            d.add(made(loader.newBuilding(), loader), 4, 4, 0, 5f, sides(0), new Object[]{"buildProgress", 0.35f, "warmup", 0.9f, "totalProgress", 77.7f}, "draw");
            d.regions(UnitTypes.assemblyDrone, "fullIcon");
            for(String name : new String[]{"tank-assembler", "mech-assembler"}){
                UnitAssembler maker = (UnitAssembler)block(name);
                d.regions(maker.plans.first().unit, "fullIcon");
                d.regions(maker.plans.peek().unit, "fullIcon");
                for(int rot = 0; rot < 4; rot++){
                    // Two of these are in their place, one is too far from it and one is turned away.
                    Unit[] drones = {drone(100f, 120f, 30f, 104f, 121f, 40f), drone(230f, 90f, 200f, 230f, 90f, 200f), drone(150f, 90f, 0f, 170f, 90f, 0f), drone(150f, 200f, 0f, 150f, 200f, 90f)};
                    Object[][] states = {
                        {},
                        {"progress", 0.4f, "warmup", 0.75f, "powerWarmup", 0.9f, "sameTypeWarmup", 0.6f, "droneWarmup", 0.5f, "droneProgress", 0.25f, "totalDroneProgress", 61.5f, "units", drones},
                        {"progress", 0.99f, "warmup", 0.3f, "powerWarmup", 0.2f, "sameTypeWarmup", 1f, "invalidWarmup", 0.45f, "droneWarmup", 0.001f, "units", drones, "currentTier", 5},
                        {"progress", 0.1f, "warmup", 1f, "powerWarmup", 1f, "sameTypeWarmup", 1f, "invalidWarmup", 0.95f, "droneWarmup", 0.0011f, "units", drones},
                    };
                    d.animated = rot != 2;
                    d.add(made(maker.newBuilding(), maker), 21, 22, rot, 500.5f + rot, sides(0), states[rot], "draw");
                    d.animated = null;
                    d.add(made(maker.newBuilding(), maker), 21, 22, rot, 0f, sides(0), new Object[]{"tile", true, "payload", d.blank(), "payVector", new Vec2(rot, 4f), "payRotation", 45f}, "draw");
                }
            }
            d.full();
            return d.end();
        }

        interface Drawing{
            void draw() throws Exception;
        }

        /** What drawing gives with a font and the bundle's own texts, on an empty map of 60 by 60. */
        static String written(Drawing drawing) throws Exception{
            I18NBundle bundle = Core.bundle;
            Font outline = mindustry.ui.Fonts.outline;
            mindustry.core.Renderer before = renderer;
            mindustry.world.Tiles map = world.tiles;
            Core.bundle = I18NBundle.createEmptyBundle();
            Core.bundle.getProperties().put("bar.cargounitcap", "Too many Units");
            Core.bundle.getProperties().put("bar.nobatterypower", "no Power, 0");
            mindustry.ui.Fonts.outline = Menus.font();
            renderer = (mindustry.core.Renderer)unmade(mindustry.core.Renderer.class);
            world.tiles = new mindustry.world.Tiles(60, 60);
            world.tiles.fill();
            select(null);
            Draw.reset();
            Draw.scl();
            Draw.z(Layer.block);
            take();
            drawing.draw();
            probe();
            control = null;
            world.tiles = map;
            renderer = before;
            mindustry.ui.Fonts.outline = outline;
            Core.bundle = bundle;
            return take();
        }

        /** A cargo loader being placed: [the units there may be, valid, what it draws]. */
        void full() throws Exception{
            Block loader = block("unit-cargo-loader");
            StringJoiner out = new StringJoiner(",\n ", "[", "]");
            boolean variable = state.rules.unitCapVariable;
            int cap = state.rules.unitCap;
            state.rules.unitCapVariable = false;
            player = Player.create();
            player.team(Team.sharded);
            for(int most : new int[]{0, 1}){
                for(boolean valid : new boolean[]{true, false}){
                    state.rules.unitCap = most;
                    out.add("[" + most + ", " + valid + ", " + written(() -> loader.drawPlace(1004, 7, 0, valid)) + "]");
                }
            }
            player = null;
            state.rules.unitCapVariable = variable;
            state.rules.unitCap = cap;
            extra += ", \"full\": " + out;
        }

        /** An accelerator that is looked at: [the power it needs, launching, what it draws]. Its batteries hold nothing. */
        void lacking(mindustry.world.blocks.campaign.Accelerator accelerator) throws Exception{
            StringJoiner out = new StringJoiner(",\n ", "[", "]");
            float need = accelerator.powerBufferRequirement;
            for(float power : new float[]{0f, 0.5f}){
                for(boolean launching : new boolean[]{false, true}){
                    accelerator.powerBufferRequirement = power;
                    var b = (mindustry.world.blocks.campaign.Accelerator.AcceleratorBuild)building(accelerator.name, 14, 15, 903);
                    b.launching = launching;
                    out.add("[" + bits(power) + ", " + launching + ", " + written(b::drawSelect) + "]");
                }
            }
            accelerator.powerBufferRequirement = need;
            extra += ", \"lacking\": " + out;
        }

        /** Launch pads' pods: [x, y, id, time, lifetime, what each drew]. */
        void pods() throws Exception{
            region("launchpod", 44, 52);
            StringJoiner out = new StringJoiner(",\n ", "[", "]");
            for(float[] at : new float[][]{{0f, 120f}, {30f, 120f}, {77.7f, 120f}, {119f, 120f}, {120f, 120f}}){
                LaunchPayload p = LaunchPayload.create();
                // Off the world, so that no pad is under it.
                p.set(-4000.5f, -3000.25f);
                p.id = 70 + (int)at[0];
                p.time = at[0];
                p.lifetime = at[1];
                Draw.reset();
                Draw.z(Layer.block);
                take();
                p.draw();
                out.add("[" + bits(p.x) + ", " + bits(p.y) + ", " + p.id + ", " + bits(p.time) + ", " + bits(p.lifetime) + ", " + take() + "]");
            }
            extra = ", \"pods\": " + out;
        }

        static String campaign() throws Exception{
            Draws d = start();
            Block accelerator = block("interplanetary-accelerator");
            d.regions(accelerator, "region", "arrowRegion");
            d.regions(((mindustry.world.blocks.campaign.Accelerator)accelerator).launchBlock, "fullIcon");
            Object[][] launches = {
                {"launching", true, "launchTime", 0f, "statusLerp", 0f, "heat", 0f},
                {"launching", true, "launchTime", 77.5f, "statusLerp", 0.4f, "heat", 0.25f, "launchHeat", 0.1f, "time", 41.5f},
                {"launching", true, "launchTime", 200f, "statusLerp", 1f, "heat", 1f, "launchHeat", 0.85f, "time", 2050.25f},
                {"launching", true, "launchTime", 300f, "statusLerp", 0.9f, "heat", 0.6f, "launchHeat", 1f, "time", 3f},
            };
            for(int i = 0; i < launches.length; i++){
                d.add(made(accelerator.newBuilding(), accelerator), 14, 15, 0, 51.75f * i, sides(0), launches[i], "draw");
            }

            // What it builds before that.
            Block core = ((mindustry.world.blocks.campaign.Accelerator)accelerator).launchBlock;
            d.regions(core, "region");
            field(Block.class, "generatedIcons").set(core, null);
            for(Object[] building : new Object[][]{{}, {"progress", 0.45f, "heat", 0.3f, "time", 91.5f, "statusLerp", 0.5f}, {"progress", 1f, "heat", 1f, "time", 700.25f, "statusLerp", 1f}}){
                d.add(made(accelerator.newBuilding(), accelerator), 14, 15, 0, 12.5f, sides(0), building, "draw");
            }

            Block landing = block("landing-pad");
            d.regions(landing, "region", "podRegion");
            d.clear = new String[]{"consumeLiquid"};
            d.regions(Items.lead, "fullIcon");
            Object[][] lands = {
                {}, {"cooldown", 0.3f}, {"cooldown", 1f, "config", Items.lead},
                {"id", 11, "arriving", Items.lead, "arrivingTimer", 0f}, {"id", 12, "arriving", Items.lead, "arrivingTimer", 0.37f, "cooldown", 0.5f},
                {"id", 13, "arriving", Items.lead, "arrivingTimer", 0.8f}, {"id", 14, "arriving", Items.lead, "arrivingTimer", 1.02f},
            };
            for(Object[] land : lands){
                d.add(made(landing.newBuilding(), landing), 18, 11, 0, 0f, sides(0), land, "draw", "drawSelect");
            }

            for(String name : new String[]{"launch-pad", "advanced-launch-pad"}){
                Block pad = block(name);
                d.regions(pad, "region", "podRegion");
                d.clear = new String[]{"drawLiquid", "lightRegion"};
                d.add(made(pad.newBuilding(), pad), 6, 8, 0, 0f, sides(0), new Object[]{"copper", 30, "launchCounter", 100f}, "draw");
                d.regions(pad, "lightRegion");
                d.clear = new String[]{"drawLiquid"};
                d.add(made(pad.newBuilding(), pad), 6, 8, 0, 0f, sides(0), new Object[]{"copper", pad.itemCapacity / 2, "launchCounter", 1e6f}, "draw");
                d.add(made(pad.newBuilding(), pad), 6, 8, 0, 0f, sides(0), new Object[]{"copper", pad.itemCapacity, "launchCounter", 130.5f}, "draw");
            }
            d.pods();
            d.launches((mindustry.world.blocks.campaign.Accelerator)accelerator);
            d.lacking((mindustry.world.blocks.campaign.Accelerator)accelerator);
            return d.end();
        }

        /**
         * What an accelerator draws of its launch: [launching, landTime, the display's scale, cloudSeed, the clouds' color,
         * whether the team has a region of its own, Time.time, drawLaunch, drawLaunchGlobalZ, chargeDuration, the scale
         * drawLaunch leaves, the next random number].
         */
        void launches(mindustry.world.blocks.campaign.Accelerator kind) throws Exception{
            mindustry.world.blocks.storage.CoreBlock core = (mindustry.world.blocks.storage.CoreBlock)kind.launchBlock;
            region(kind.name + ".selectArrowRegion", 36, 33);
            region(core.name + ".thruster1", 40, 37);
            region(core.name + ".thruster2", 42, 38);
            region("own-team", 90, 70);
            kind.selectArrowRegion = Core.atlas.find(kind.name + ".selectArrowRegion");
            core.thruster1 = Core.atlas.find(core.name + ".thruster1");
            core.thruster2 = Core.atlas.find(core.name + ".thruster2");
            Object assets = Core.assets, was = core.teamRegions;
            var b = made((mindustry.world.blocks.campaign.Accelerator.AcceleratorBuild)kind.newBuilding(), kind);
            b.set(113.5f, 87.25f);
            Core.assets = new arc.assets.AssetManager(){
                @Override
                @SuppressWarnings("unchecked")
                public synchronized <T> T get(String name, Class<T> type){
                    return (T)new Tex(name, 256, 256);
                }
            };
            renderer = (mindustry.core.Renderer)unmade(mindustry.core.Renderer.class);
            field(mindustry.core.Renderer.class, "launchAnimator").set(renderer, b);
            Core.camera.width = 480f;
            Core.camera.height = 270f;
            int[] colors = {0, 0xffffff80, 0x4a6b8cff};
            StringJoiner out = new StringJoiner(",\n ", "[", "]");
            float[] left = {1f, 0.95f, 0.85f, 0.7f, 0.61f, 0.6f, 0.52f, 0.4f, 0.25f, 0.13f, 0.04f, 0.005f};
            float charge = kind.chargeDuration, scale = core.region.scale;
            // Around the lift: how much is left, whether it launches or lands, and how long the charge is. The last has just its charge behind it.
            float[][] lift = {{0.35f, 1f, charge}, {0.347f, 1f, charge}, {0.341f, 1f, charge}, {0.33f, 1f, charge}, {0.318f, 1f, charge}, {0.9f, 0f, 2f}, {0.8f, 0f, 2f}, {-1f, 1f, charge}, {-1f, 0f, 0f}};
            core.region.scale = 0.5f;
            for(int i = 0; i < left.length * 2 + lift.length; i++){
                boolean lifting = i >= left.length * 2, launching = i % 2 == 0, own = i % 3 == 1;
                kind.chargeDuration = charge;
                float time = lifting ? 0f : left[i / 2] * b.launchDuration();
                if(lifting){
                    float[] one = lift[i - left.length * 2];
                    launching = one[1] == 1f;
                    kind.chargeDuration = one[2];
                    time = one[0] < 0f ? b.launchDuration() - kind.chargeDuration : one[0] * b.launchDuration();
                }
                float  display = 1.5f + i % 3 * 1.25f, seed = i * 0.0625f;
                Time.time = 17.25f * i;
                field(mindustry.core.Renderer.class, "launching").set(renderer, launching);
                field(mindustry.core.Renderer.class, "landTime").set(renderer, time);
                field(mindustry.core.Renderer.class, "camerascale").set(renderer, display);
                field(b.getClass(), "cloudSeed").set(b, seed);
                state.rules.cloudColor.set(colors[i / 2 % 3]);
                core.teamRegions = new TextureRegion[256];
                Arrays.fill(core.teamRegions, core.teamRegion);
                if(own) core.teamRegions[Team.sharded.id] = Core.atlas.find("own-team");
                Core.camera.position.set(100f, 80f);
                StringJoiner draws = new StringJoiner(", ");
                Mathf.rand.setSeed(i);
                float left0 = 0f;
                for(int half = 0; half < 2; half++){
                    Draw.reset();
                    Draw.scl();
                    Draw.z(Layer.block);
                    take();
                    if(half == 0){
                        b.drawLaunch();
                        left0 = Draw.xscl;
                    }else b.drawLaunchGlobalZ();
                    probe();
                    draws.add(take());
                }
                out.add("[" + launching + ", " + bits(time) + ", " + bits(display) + ", " + bits(seed) + ", " + (colors[i / 2 % 3] & 0xffffffffL) + ", " + own
                    + ", " + bits(Time.time) + ", " + draws + ", " + bits(kind.chargeDuration) + ", " + bits(left0) + ", " + bits(Mathf.random()) + "]");
            }
            kind.chargeDuration = charge;
            core.region.scale = scale;
            state.rules.cloudColor.set(0);
            core.teamRegions = (TextureRegion[])was;
            Core.assets = (arc.assets.AssetManager)assets;
            renderer = null;
            extra += ", \"launches\": " + out;
        }

        static Building driverAt(Block driver, int x, int y, int id) throws Exception{
            return building(driver.name, x, y, id);
        }

        /** A belt's clipRegion: [bounds, sprite, a region's u, v, u2 and v2, its texture's side, the region out, its width and height]. */
        void clips() throws Exception{
            Rand rand = new Rand(42);
            PayloadConveyor belt = (PayloadConveyor)block("payload-conveyor");
            Object build = belt.newBuilding();
            java.lang.reflect.Method clip = PayloadConveyor.PayloadConveyorBuild.class.getDeclaredMethod("clipRegion", Rect.class, Rect.class, TextureRegion.class);
            clip.setAccessible(true);
            StringJoiner out = new StringJoiner(",\n ", "[", "]");
            for(int i = 0; i < 24; i++){
                Rect bounds = new Rect(rand.random(-20f, 20f), rand.random(-20f, 20f), rand.random(5f, 24f), rand.random(5f, 24f));
                Rect sprite = new Rect(rand.random(-20f, 20f), rand.random(-20f, 20f), rand.random(5f, 24f), rand.random(5f, 24f));
                TextureRegion region = new TextureRegion(new Tex("clip", 256, 200));
                region.set(rand.random(0f, 0.4f), rand.random(0f, 0.4f), rand.random(0.5f, 1f), rand.random(0.5f, 1f));
                region.scale = i % 3 == 0 ? 0.5f : 1f;
                TextureRegion got = (TextureRegion)clip.invoke(build, bounds, sprite, region);
                float[] v = {bounds.x, bounds.y, bounds.width, bounds.height, sprite.x, sprite.y, sprite.width, sprite.height, region.u, region.v, region.u2, region.v2,
                    region.scale, got.u, got.v, got.u2, got.v2, got.scale};
                StringJoiner line = new StringJoiner(", ", "[", "]");
                for(float f : v) line.add(bits(f));
                out.add(line.add("" + got.width).add("" + got.height).toString());
            }
            extra += ", \"clips\": " + out;
        }

        static String payloads() throws Exception{
            Draws d = start();
            String cargo = "payload-conveyor", big = "reinforced-payload-conveyor";
            d.regions(block(cargo), "region", "topRegion", "edgeRegion", "fullIcon", "uiIcon");
            d.regions(block(big), "region", "topRegion", "edgeRegion", "fullIcon", "uiIcon");

            for(int sides : new int[]{0, 5, 15}){
                boolean[] on = sides(sides);
                Block none = block("payload-void");
                if(sides == 0) d.regions(none, "region", "topRegion", "inRegion");
                PayloadVoid empty = (PayloadVoid)none;
                Object[] held = sides == 0 ? new Object[0] : new Object[]{"payload", payload(cargo), "payVector", new Vec2(3.25f, -6.5f), "payRotation", 90f};
                d.add(made(empty.new PayloadVoidBuild(){
                    @Override public boolean blends(int i){ return on[i]; }
                }, none), 9, 4, 0, 0f, on, held, "draw");
            }

            Block source = block("payload-source");
            d.regions(source, "region", "topRegion", "outRegion");
            for(int rot = 0; rot < 4; rot++){
                d.add(made(source.newBuilding(), source), 6, 7, rot, 0f, sides(0),
                    rot == 0 ? new Object[]{"scl", 0.4f} : new Object[]{"payload", payload(rot == 1 ? big : cargo), "scl", 0.3f * rot, "payVector", new Vec2(rot * 2.5f, 1f)}, "draw", "plan");
            }

            for(String name : new String[]{"payload-loader", "payload-unloader"}){
                PayloadLoader loader = (PayloadLoader)block(name);
                d.regions(loader, name.equals("payload-loader") ? new String[]{"region", "topRegion", "inRegion", "outRegion", "overRegion"} : new String[]{"region", "topRegion", "inRegion", "outRegion"});
                if(name.equals("payload-unloader")) loader.overRegion = Core.atlas.find("none");
                for(int sides : new int[]{0, 2, 11}){
                    boolean[] on = sides(sides);
                    d.add(made(loader.new PayloadLoaderBuild(){
                        @Override public boolean blends(int i){ return on[i]; }
                    }, loader), 12, 5, 1, 0f, on, sides == 0 ? new Object[0] : new Object[]{"payload", payload(cargo), "payVector", new Vec2(-4f, 2.125f)}, "draw", "plan");
                }
            }

            for(String name : new String[]{"small-deconstructor", "deconstructor"}){
                PayloadDeconstructor taker = (PayloadDeconstructor)block(name);
                d.regions(taker, "region", "topRegion", "inRegion");
                boolean[] on = sides(name.equals("deconstructor") ? 6 : 9);
                d.add(made(taker.new PayloadDeconstructorBuild(){
                    @Override public boolean blends(int i){ return on[i]; }
                }, taker), 5, 5, 0, 0f, on, new Object[]{"payload", payload(cargo), "payVector", new Vec2(7f, 0f)}, "draw");
                d.add(made(taker.newBuilding(), taker), 5, 5, 0, 0f, sides(0),
                    new Object[]{"deconstructing", payload(cargo), "payVector", new Vec2(-1.5f, 0.5f), "payRotation", 180f, "progress", 0.35f, "time", 88.25f}, "draw");
                // A unit, over its shadow.
                for(UnitType type : new UnitType[]{UnitTypes.dagger, UnitTypes.nova}){
                    if(name.equals("small-deconstructor")) d.regions(type, "fullIcon", "region", "softShadowRegion");
                    Unit taken = type.create(Team.sharded);
                    taken.rotation = 12.5f;
                    d.add(made(taker.newBuilding(), taker), 5, 5, 0, 0f, sides(0),
                        new Object[]{"deconstructing", new UnitPayload(taken), "payVector", new Vec2(-1.5f, 0.5f), "payRotation", 201.25f, "progress", type == UnitTypes.dagger ? 0.35f : 0.8f, "time", 31f}, "draw");
                }
            }

            for(String name : new String[]{"constructor", "large-constructor"}){
                Block maker = block(name);
                d.regions(maker, "region", "topRegion", "outRegion");
                d.add(made(maker.newBuilding(), maker), 8, 8, 3, 0f, sides(0), new Object[]{"payload", payload(cargo), "payVector", new Vec2(0f, -9f)}, "draw", "drawSelect", "plan");
                d.add(made(maker.newBuilding(), maker), 8, 8, 2, 0f, sides(0), new Object[]{"recipe", block(big)}, "drawSelect");
                Block box = block("container");
                if(name.equals("constructor")) d.regions(box, "region", "fullIcon");
                for(Block recipe : new Block[]{box, block(cargo), block(big)}){
                    field(Block.class, "generatedIcons").set(recipe, null);
                    d.add(made(maker.newBuilding(), maker), 8, 8, 2, 0f, sides(0),
                        new Object[]{"recipe", recipe, "progress", recipe.buildTime * 0.3f, "heat", 0.85f, "time", 66.5f}, "draw");
                }
            }

            for(String name : new String[]{"payload-mass-driver", "large-payload-mass-driver"}){
                PayloadMassDriver driver = (PayloadMassDriver)block(name);
                d.regions(driver, "region", "topRegion", "inRegion", "outRegion", "baseRegion", "capRegion", "leftRegion", "rightRegion", "capOutlineRegion",
                    "leftOutlineRegion", "rightOutlineRegion", "arrow");
                boolean[] on = sides(name.startsWith("large") ? 13 : 2);
                Object[][] fields = {
                    {"turretRotation", 90f, "curSize", 24f},
                    {"turretRotation", 213.75f, "reloadCounter", 0.625f, "curSize", 31.3f, "payload", payload(cargo), "loaded", true},
                    {"turretRotation", 5.5f, "reloadCounter", 0.1f, "curSize", 90f, "payload", payload(cargo), "loaded", false, "payVector", new Vec2(2f, 3f)},
                    {"effectDelayTimer", 4f, "payload", payload(cargo)},
                };
                for(int i = 0; i < fields.length; i++){
                    Building b = made(driver.new PayloadDriverBuild(){
                        @Override public boolean blends(int side){ return on[side]; }
                    }, driver);
                    if(i == 0) d.selected = driverAt(driver, 1015, 14, 5);
                    d.add(b, 10, 9, new int[]{0, 3, 1, 1}[i], new float[]{17f, 23.5f, 140.25f, 0f}[i], on, fields[i], i == 0 ? new String[]{"draw", "drawConfigure", "plan", "place"} : new String[]{"draw"});
                    d.selected = null;
                }
                // One that shoots at another, which another shoots at.
                d.near = new Building[]{driverAt(driver, 26, 17, 6), driverAt(driver, 5, 30, 7)};
                for(float charge : new float[]{0f, 21.5f, driver.chargeTime}){
                    d.add(made(driver.newBuilding(), driver), 10, 9, 2, 77.25f + charge, sides(0), new Object[]{"link", d.near[0].pos(), "charge", charge, "curSize", 29f,
                        "turretRotation", 26.5f, "waitingShooters", d.near[1]}, "draw", "drawConfigure", "plan");
                }
                d.near = new Building[0];
                d.selected = driverAt(block(name.startsWith("large") ? "payload-mass-driver" : "large-payload-mass-driver"), 1015, 14, 8);
                d.add(made(driver.newBuilding(), driver), 10, 9, 0, 3f, sides(0), new Object[]{"charge", 9f}, "draw", "plan", "place");
                d.selected = null;
            }

            // A carried building's layers: a driver's are under, around and over the units.
            for(int i = 0; i < 2; i++){
                d.add(made(source.newBuilding(), source), 6, 7, i, 0f, sides(0), new Object[]{"payload", payload("payload-mass-driver"), "scl", 1f, "payVector", new Vec2(i * 2.5f, 1f)}, "draw");
            }
            d.warnings();
            d.clips();

            // Placing a belt shows the belts it would feed or be fed by.
            Block belts = block(cargo);
            Building[] around = {building(cargo, 24, 20, 1), building("payload-router", 20, 23, 2), building(cargo, 17, 20, 3), building("payload-loader", 20, 17, 4),
                building(cargo, 23, 20, 5), building("payload-void", 17, 20, 6), building(big, 20, 23, 7)};
            int[] facing = {0, 1, 0, 3, 2, 0, 1};
            for(int i = 0; i < around.length; i++) around[i].rotation = facing[i];
            for(int rot = 0; rot < 4; rot++){
                d.near = new Building[][]{{around[1], around[2], around[3], around[4]}, {around[0], around[5], around[6]}, {around[4], around[2], around[3]}, {around[1], around[5]}}[rot];
                d.add(made(belts.newBuilding(), belts), 20, 20, rot, 0f, sides(0), new Object[]{"progress", 0f}, "placeNear", "drawBottom");
            }
            d.near = new Building[0];

            // Belts: a router is one, and so are its rotations.
            for(String name : new String[]{cargo, big, "payload-router", "reinforced-payload-router"}){
                PayloadConveyor belt = (PayloadConveyor)block(name);
                if(belt instanceof PayloadRouter) d.regions(belt, "region", "topRegion", "edgeRegion", "overRegion", "fullIcon");
                for(int i = 0; i < 4; i++){
                    boolean[] on = sides(new int[]{1, 6, 15, 8}[i]);
                    Building b = belt instanceof PayloadRouter r ? r.new PayloadRouterBuild() : belt.new PayloadConveyorBuild(){
                        @Override public boolean blends(int side){ return on[side]; }
                    };
                    Object[] fields = {"progress", belt.moveTime * new float[]{0f, 0.3f, 0.55f, 0.9f}[i]};
                    if(belt instanceof PayloadRouter) fields = new Object[]{fields[0], fields[1], "smoothRot", i * 81.5f};
                    if(i % 2 == 1){
                        fields = Arrays.copyOf(fields, fields.length + 2);
                        fields[fields.length - 2] = "item";
                        fields[fields.length - 1] = payload(cargo);
                    }
                    d.add(made(b, belt), 11, 6, i, 0f, on, fields, "draw");
                }
            }
            return d.end();
        }
    }
}

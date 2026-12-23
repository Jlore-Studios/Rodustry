// Rodustry: original file (GPL-3.0). Runs inside upstream's tests module (tools/upstream-test.sh), never in the port.
//
// Writes data/upstream/vectors/net-client.json, for tests/core/core/NetClient.spec.luau: random scripts on Java's own
// NetClient, with a real world, units, players and rules. Its interface, connection and input only write down what they
// are asked.
//   "errors": [[[[class, message], ...] of an exception and its causes, the class its first line is in or null], whether
//     the game is a client, what happened], ...], of Net.showError.
//   "runs": [steps, ...]. A step is [operation, its arguments, what happened, what changed]. What happened is, in order,
//     each call of the interface ("ui.join.hide"), of the connection ("connection closes"), log line and event as text, and
//     each packet sent as [name, whether reliable, [[field, value], ...]], without the fields that are null.
//     What changed is {part: its state now, ...}, of the parts state() has.
//
// Also writes net-client-snapshots.json: what a server's NetServer.clientSnapshot does with what a client says of itself.
//   "runs": [steps, ...]. A step is [operation, its arguments, the packets sent and actions asked about, the state then].
//
// A tile is [x, y], a plan [x, y, rotation, block or null, whether it breaks], bytes are hex, and a time is "now".
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.math.*;
import arc.math.geom.Point2;
import arc.mock.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import arc.util.io.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.entities.*;
import mindustry.entities.units.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.game.MapObjectives.*;
import mindustry.gen.*;
import mindustry.input.*;
import mindustry.io.*;
import mindustry.logic.*;
import mindustry.mod.data.*;
import mindustry.net.*;
import mindustry.net.Administration.*;
import mindustry.net.Net;
import mindustry.net.Packets.*;
import mindustry.type.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import mindustry.world.*;
import mindustry.world.modules.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.Files;
import java.nio.file.*;
import java.util.*;
import java.util.stream.*;

public class VectorsClient{
    static final HexFormat HEX = HexFormat.of();
    static final int SIZE = 24, ME = 1;
    static List<Object> happened = new ArrayList<>();
    static List<Runnable> posted = new ArrayList<>();
    static Random random;
    static NetClient client;
    static Runnable button = () -> {};
    static boolean chatting, open;
    static String uuid = "AAAAAAAAAAA=";
    static List<Object[]> synced = new ArrayList<>();
    static long started;

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        Path dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);

        String[] result = {null}, snapshots = {null};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new arc.files.Fi(Files.createTempDirectory("rodustry-client").toFile()));
                    Vars.headless = true;
                    Vars.net = new Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    Vars.content.init();
                    snapshots[0] = snapshots();
                    result[0] = client();
                }catch(Throwable t){
                    error[0] = t;
                }
            }
        };
        new arc.backend.headless.HeadlessApplication(core, t -> error[0] = t);
        while(result[0] == null && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw error[0];
        Files.write(dir.resolve("net-client.json"), result[0].getBytes(StandardCharsets.UTF_8));
        Files.write(dir.resolve("net-client-snapshots.json"), snapshots[0].getBytes(StandardCharsets.UTF_8));
    }

    // JSON ---------------------------------------------------------------------------------------------------------------

    static String json(Object v){
        if(v == null || v instanceof Boolean || v instanceof Number) return String.valueOf(v);
        if(v instanceof Object[] a) return json(Arrays.asList(a));
        if(v instanceof Collection<?> c) return c.stream().map(VectorsClient::json).collect(Collectors.joining(", ", "[", "]"));
        if(v instanceof Map<?, ?> m) return m.entrySet().stream().map(e -> json(e.getKey()) + ": " + json(e.getValue())).collect(Collectors.joining(", ", "{", "}"));
        StringBuilder b = new StringBuilder("\"");
        for(char ch : v.toString().toCharArray()){
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    static Object[] row(Object... values){
        return values;
    }

    static Field field(Class<?> type, String name) throws Exception{
        Field f = type.getDeclaredField(name);
        f.setAccessible(true);
        return f;
    }

    static Object get(String name) throws Exception{
        return field(NetClient.class, name).get(client);
    }

    static <T> T pick(T[] array){
        return array[random.nextInt(array.length)];
    }

    static boolean chance(int n){
        return random.nextInt(n) == 0;
    }

    // What the client talks to ---------------------------------------------------------------------------------------------

    @SuppressWarnings("unchecked")
    static <T> T blank(Class<T> type) throws Exception{
        Field f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        f.setAccessible(true);
        return (T)((sun.misc.Unsafe)f.get(null)).allocateInstance(type);
    }

    static void ui(String name, Object... args){
        happened.add("ui." + name + (args.length == 0 ? "" : " " + Arrays.stream(args).map(String::valueOf).collect(Collectors.joining(" | "))));
    }

    static class Loading extends LoadingFragment{
        @Override public void show(){ VectorsClient.ui("loadfrag.show"); }
        @Override public void show(String text){ VectorsClient.ui("loadfrag.show", text); }
        @Override public void hide(){ VectorsClient.ui("loadfrag.hide"); }
        @Override public void setText(String text){ VectorsClient.ui("loadfrag.setText", text); }
        @Override public void showProgressBar(){ VectorsClient.ui("loadfrag.showProgressBar"); }
        @Override public void setProgress(float progress){ VectorsClient.ui("loadfrag.setProgress", (int)progress); }
        @Override public void snapProgress(){ VectorsClient.ui("loadfrag.snapProgress"); }
        @Override public void setButton(Runnable listener){
            VectorsClient.ui("loadfrag.setButton");
            button = listener;
        }
    }

    static class Chat extends ChatFragment{
        @Override public void addMessage(String message){ VectorsClient.ui("chatfrag.addMessage", message); }
        @Override public void clearMessages(){ VectorsClient.ui("chatfrag.clearMessages"); }
        @Override public boolean shown(){ return chatting; }
    }

    static class Join extends JoinDialog{
        @Override public void connect(String ip, int port){ VectorsClient.ui("join.connect", ip, port); }
        @Override public void reconnect(){ VectorsClient.ui("join.reconnect"); }
        @Override public void hide(){ VectorsClient.ui("join.hide"); }
    }

    static class Traces extends TraceDialog{
        @Override public void show(Player player, TraceInfo info){ VectorsClient.ui("traces.show", player.name, info.ip); }
    }

    static class Screens extends UI{
        @Override public void showErrorMessage(String text){ VectorsClient.ui("showErrorMessage", text); }
        @Override public void showSmall(String title, String text){ VectorsClient.ui("showSmall", title, text); }
        @Override public void showException(String text, Throwable e){ VectorsClient.ui("showException", text, e.getClass().getName()); }
        @Override public void showText(String title, String text){ VectorsClient.ui("showText", title, text); }
        @Override public void showText(String title, String text, int align){ VectorsClient.ui("showText", title, text, align); }
    }

    static class Input extends DesktopInput{
        @Override public void getSyncedPlans(Seq<BuildPlan> out){
            for(Object[] p : synced) out.add(plan(p));
        }
    }

    static BuildPlan plan(Object[] p){
        BuildPlan plan = new BuildPlan((Integer)p[0], (Integer)p[1], (Integer)p[2], p[3] == null ? null : Vars.content.block((String)p[3]));
        plan.breaking = (Boolean)p[4];
        return plan;
    }

    static Object shown(Object v){
        if(v instanceof Tile t) return row(t.x, t.y);
        if(v instanceof Block b) return b.name;
        if(v instanceof BuildPlan p) return row(p.x, p.y, p.rotation, p.block == null ? null : p.block.name, p.breaking);
        if(v instanceof Iterable<?> all){
            List<Object> list = new ArrayList<>();
            for(Object one : all) list.add(shown(one));
            return list;
        }
        if(v instanceof short[] s){
            List<Object> list = new ArrayList<>();
            for(short one : s) list.add(one);
            return list;
        }
        if(v instanceof Long l) return Math.abs(l - Time.millis()) < 1000 ? "now" : String.valueOf(l);
        return v;
    }

    static class Provider implements Net.NetProvider{
        @Override public void connectClient(String ip, int port, Runnable success){
            happened.add("connection to " + ip + " " + port);
            open = true;
        }
        @Override public void sendClient(Object object, boolean reliable){
            try{
                List<Object> fields = new ArrayList<>();
                for(Field f : object.getClass().getFields()){
                    if(Modifier.isStatic(f.getModifiers()) || f.get(object) == null) continue;
                    Object value = f.get(object);
                    if(object instanceof ConnectPacket){
                        // the packet's version is written as it is sent, and a new usid is random
                        if(f.getName().equals("version")) continue;
                        if(f.getName().equals("usid")) value = usid((String)value);
                    }
                    fields.add(row(f.getName(), shown(value)));
                }
                happened.add(row(object.getClass().getSimpleName().replaceAll("CallPacket\\d*$", ""), reliable, fields));
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
        }
        static String usid(String value){
            for(String key : Core.settings.keys()) if(key.startsWith("usid-") && Core.settings.getString(key).equals(value)) return key;
            return "unknown";
        }
        @Override public void disconnectClient(){
            happened.add("connection closes");
        }
        @Override public void sendAllServer(Object object, Iterable<NetConnection> connections, boolean reliable){}
        @Override public void sendAllServer(Object object, boolean reliable){}
        @Override public void sendExceptServer(NetConnection except, Object object, boolean reliable){}
        @Override public void discoverServers(arc.func.Cons<Host> callback, Runnable done){}
        @Override public void pingHost(String address, int port, arc.func.Cons<Host> valid, arc.func.Cons<Exception> failed){}
        @Override public void hostServer(int port){}
        @Override public Iterable<? extends NetConnection> getConnections(){ return new Seq<>(); }
        @Override public void closeServer(){}
    }

    // Time ---------------------------------------------------------------------------------------------------------------

    static void timers(java.util.function.LongUnaryOperator change) throws Exception{
        for(String name : new String[]{"playerSyncTime", "planSyncTime", "pingTime"}){
            Object timer = field(NetClient.class, name).get(null);
            Field f = field(Timekeeper.class, "lastTime");
            f.set(timer, change.applyAsLong(f.getLong(timer)));
        }
        Field f = field(NetClient.class, "lastSnapshotTimestamp");
        f.set(client, change.applyAsLong(f.getLong(client)));
    }

    /** Makes the time since the last step began ms, whatever Java took, and since anything it did. */
    static void pass(long ms) throws Exception{
        long before = started, now = Time.millis();
        timers(t -> t == 0 ? 0 : Math.min(t, before) + now - before - ms);
        started = now;
    }

    static void posts(){
        List<Runnable> now = posted;
        posted = new ArrayList<>();
        for(Runnable r : now) r.run();
    }

    /** What was to run a moment later runs now, in turn: a real clock would run it whenever it liked. */
    static void later() throws Exception{
        Seq<?> tasks = (Seq<?>)field(arc.util.Timer.class, "tasks").get(arc.util.Timer.instance());
        List<Runnable> all = new ArrayList<>();
        for(Object task : tasks) all.add((Runnable)task);
        arc.util.Timer.instance().clear();
        for(Runnable task : all){
            happened.add("later");
            task.run();
        }
    }

    // The operations -------------------------------------------------------------------------------------------------------

    static final String[] TYPES = {"flare", "dagger", "nova", "alpha", "poly", "risso"}, WORLD = {"container", "router", "battery", "conveyor", "vault", "duo"};
    static final String[] REASONS = {"closed", "timeout", "error", "null"};
    static final String[][] RULES = {{"waves", "true"}, {"waves", "false"}, {"waveSpacing", "120"}, {"waveSpacing", "90.5"}, {"winWave", "30"}, {"winWave", "1.5"}, {"unitDamageMultiplier", "2.5"}, {"nothing", "1"}, {"waves", "\"abc\""}, {"waveTeam", "\"malis\""}, {"waveTeam", "3"}, {"env", "3"}, {"waves", "{"}, {"modeName", "\"a \u00e9 name\""}, {"modeName", "null"}, {"bannedBlocks", "[\"router\"]"}, {"loadout", "[{item: copper, amount: 100}]"}, {"pvp", ""}, {"tags", "{a: b}"}, {"lighting", "true"}, {"ambientLight", "\"ff0000ff\""}};
    static final int STEP = 52;
    static final ArrayDeque<Object[]> scene = new ArrayDeque<>();
    static int units;

    static float number(int from, int to){
        return from + random.nextInt((to - from) * 4) / 4f;
    }

    static List<Object> plans(int count){
        List<Object> all = new ArrayList<>();
        for(int i = 0; i < count; i++) all.add(chance(4) ? row(random.nextInt(SIZE), random.nextInt(SIZE), 0, null, true) : row(random.nextInt(SIZE), random.nextInt(SIZE), random.nextInt(4), pick(WORLD), false));
        return all;
    }

    static Object[] join(){
        return row("join", pick(new String[]{"10.0.0.1", "10.0.0.2", "example/10.0.0.3", "10.0.0.3"}), 6567);
    }

    static Object[] connected(){
        return row("connected", pick(new String[]{"/10.0.0.1", "/10.0.0.2", "example/10.0.0.3", "10.0.0.3"}), chance(12) ? null : "AAAAAAAAAAA=");
    }

    static Object[] next() throws Exception{
        if(scene.isEmpty() && !Vars.net.client() && chance(3)){
            scene.add(join());
            if(!chance(8)) scene.add(connected());
            if(chance(2)) scene.add(aRequirement());
            if(chance(2)) scene.add(row("begin", "world", random.nextInt(3000000)));
            if(!chance(5)) scene.add(row("world"));
        }
        if(!scene.isEmpty()) return scene.poll();
        if(open && !Vars.net.client() && !chance(3)) return row("disconnect", chance(4) ? null : pick(REASONS));
        return switch(random.nextInt(40)){
            case 0 -> join();
            case 1 -> connected();
            case 2 -> row("disconnect", chance(4) ? null : pick(REASONS));
            case 3 -> chance(3) ? row("quiet", pick(new String[]{"setQuiet", "disconnectNoReset", "disconnectQuietly", "beginConnecting", "resetTimeout"})) : row("player", "copper", chance(2));
            case 4 -> chance(2) ? aRequirement() : row("begin", pick(new String[]{"world", "textures"}), random.nextInt(3000000));
            case 5 -> chance(3) ? row("kick", pick(KickReason.values()).name()) : row("cancel");
            case 6 -> chance(4) ? row("kickText", pick(new String[]{"a reason", "[red]Bye", ""})) : row("begin", "world", random.nextInt(2000));
            case 7 -> chance(4) ? row("worldDataBegin") : row("message", "hello", chance(2) ? null : "hi", chance(2));
            case 8 -> row("ping", random.nextInt(4000));
            case 9, 10, 11 -> {
                String[] rule = pick(RULES);
                yield row("rule", rule[0], rule[1]);
            }
            case 12 -> row("rules", pick(new String[]{"{waveSpacing: 200, waves: true}", "{}", "{objectives: [{class: Flag, flag: a, flagsAdded: [b], parents: []}, {class: Timer, duration: 60, parents: [0]}, {class: Flag, flag: c, flagsRemoved: [b], parents: []}]}"}));
            case 13 -> chance(5) ? row("clearObjectives") : row("completeObjective", random.nextInt(4));
            case 14 -> row("setPosition", number(0, 100), number(0, 100));
            case 15 -> row("camera", number(0, 100), number(0, 100));
            case 16 -> row("gone", chance(3) ? 100 + random.nextInt(8) : 200 + random.nextInt(3));
            case 17 -> row("used", chance(2) ? "clear" : "add", 100 + random.nextInt(8));
            case 18, 19, 20, 21 -> entities();
            case 22 -> row("hidden", 100 + random.nextInt(8), 100 + random.nextInt(12), ME);
            case 23, 24, 25 -> blocks();
            case 26, 27, 28 -> stateSnapshot();
            case 29 -> row("custom", pick(new String[]{"a", "b", "c"}), chance(2), chance(2));
            case 30 -> row("redirect", pick(new String[]{"10.0.0.5", "steam:123", "steamserver:4", "10.0.0.6"}), random.nextInt(9999));
            case 31 -> row("trace", chance(3));
            case 32, 33 -> control();
            case 34 -> row("plans", plans(!chance(6) ? random.nextInt(5) : pick(new Integer[]{74, 75, 76, 150, 151, 1003})));
            default -> row("update", pick(new Integer[]{0, 1, 1, 1, 2, 2, 5, 10, 20, 180, 385}) * STEP, pick(new Object[]{1, 1, 0.5, 3, 40, 700, 1800}));
        };
    }

    static Object[] aRequirement(){
        List<Object> assets = new ArrayList<>();
        for(int i = random.nextInt(5); i > 0; i--) assets.add(random.nextInt(6));
        return row("required", assets);
    }

    static Object[] control(){
        String type = chance(5) ? null : pick(TYPES);
        if(type == null) return row("control", null, number(0, 100), number(0, 100));
        return row("control", type, number(0, 100), number(0, 100), number(0, 360), number(0, 360), number(0, 300), number(0, 300), number(-3, 3), number(-3, 3),
            chance(3) ? row(random.nextInt(SIZE), random.nextInt(SIZE)) : null, plans(random.nextInt(4)),
            chance(2), chance(2), chance(2), chance(2), chance(2) ? null : pick(WORLD), random.nextInt(4),
            number(0, 100), number(0, 100), number(100, 900), number(100, 900));
    }

    /** What a server's snapshot of these entities would be, of them or, now and then, cut short. */
    static Object[] entities(){
        var bytes = new ByteArrayOutputStream();
        var stream = new DataOutputStream(bytes);
        Writes write = new Writes(stream);
        int count = 1 + random.nextInt(3);
        List<Object> of = new ArrayList<>();
        for(int i = 0; i < count; i++){
            int id = 100 + random.nextInt(8);
            Syncc entity;
            if(id == 107 || (chance(10) && Vars.player.unit() == null)){
                if(id != 107) id = ME;
                Player player = Player.create();
                player.name = "other";
                player.color.set(random.nextInt());
                player.team(Team.crux);
                player.set(number(0, 100), number(0, 100));
                entity = player;
            }else{
                Unit unit = Vars.content.unit(TYPES[id % TYPES.length]).create(Team.get(1 + id % 2));
                unit.set(number(0, 100), number(0, 100));
                unit.rotation = number(0, 360);
                unit.health = number(1, 60);
                entity = unit;
            }
            write.i(id);
            write.b(entity.classId());
            entity.writeSync(write);
            of.add(id);
        }
        byte[] all = bytes.toByteArray();
        if(chance(8)) all = Arrays.copyOf(all, random.nextInt(all.length));
        return row("entities", of, count, HEX.formatHex(all));
    }

    static Object[] blocks(){
        var bytes = new ByteArrayOutputStream();
        var stream = new DataOutputStream(bytes);
        Writes write = new Writes(stream);
        int count = 1 + random.nextInt(3);
        for(int i = 0; i < count; i++){
            int at = random.nextInt(WORLD.length);
            Block block = Vars.content.block(WORLD[at]);
            Building build = block.newBuilding().create(block, Team.sharded);
            build.tile = new Tile(5 + at * 3, 12);
            build.proximity = new Seq<>();
            build.health = random.nextInt(60) + 1;
            if(build.items != null) build.items.set(chance(2) ? Items.copper : Items.lead, random.nextInt(9));
            write.i(chance(12) ? Point2.pack(random.nextInt(40), 3) : Point2.pack(5 + at * 3, 12));
            write.s(chance(12) ? block.id + 1 : block.id);
            build.writeSync(write);
        }
        byte[] all = bytes.toByteArray();
        if(chance(8)) all = Arrays.copyOf(all, random.nextInt(all.length));
        return row("blocks", count, HEX.formatHex(all));
    }

    static Object[] stateSnapshot(){
        var bytes = new ByteArrayOutputStream();
        Writes write = new Writes(new DataOutputStream(bytes));
        int teams = random.nextInt(3);
        write.b(teams);
        for(int i = 0; i < teams; i++){
            write.b(pick(new Integer[]{1, 1, 2, 200}));
            ItemModule items = new ItemModule();
            for(int k = random.nextInt(3); k > 0; k--) items.set(Vars.content.item(random.nextInt(8)), random.nextInt(4000));
            items.write(write);
        }
        return row("state", number(0, 9000), random.nextInt(20), random.nextInt(50), chance(3), chance(6), random.nextInt(100000), random.nextInt(256) - 128,
            String.valueOf(random.nextLong()), String.valueOf(random.nextLong()), HEX.formatHex(bytes.toByteArray()));
    }

    static float f(Object v){
        return ((Number)v).floatValue();
    }

    static void act(String op, Object[] a) throws Throwable{
        switch(op){
            case "join" -> Vars.net.connect((String)a[0], (Integer)a[1], () -> {});
            case "connected" -> {
                uuid = (String)a[1];
                Connect packet = new Connect();
                packet.addressTCP = (String)a[0];
                Vars.net.handleClientReceived(packet);
            }
            case "disconnect" -> {
                open = false;
                Vars.net.disconnect();
                Disconnect packet = new Disconnect();
                packet.reason = "null".equals(a[0]) ? null : (String)a[0];
                Vars.net.handleClientReceived(packet);
            }
            case "quiet" -> NetClient.class.getMethod((String)a[0]).invoke(client);
            case "player" -> {
                Vars.player.name = (String)a[0];
                Vars.player.admin = (Boolean)a[1];
            }
            case "required" -> {
                Seq<DataAsset> assets = new Seq<>();
                for(Object n : (List<?>)a[0]){
                    var asset = new BundleAsset();
                    asset.setHash(hash("asset " + n));
                    assets.add(asset);
                }
                var bytes = new ByteArrayOutputStream();
                NetworkIO.writeRequiredAssets(new FastDeflaterOutputStream(bytes), assets);
                AssetRequirementStream packet = new AssetRequirementStream();
                packet.stream = new ByteArrayInputStream(bytes.toByteArray());
                client.resetTimeout();
                Vars.net.handleClientReceived(packet);
            }
            case "begin" -> {
                StreamBegin packet = new StreamBegin();
                packet.type = (byte)(a[0].equals("world") ? Net.packetIdWorldStream : Net.packetIdTextureStream);
                packet.total = (Integer)a[1];
                Vars.net.handleClientReceived(packet);
            }
            case "world" -> world();
            case "kick" -> NetClient.kick(KickReason.valueOf((String)a[0]));
            case "kickText" -> NetClient.kick((String)a[0]);
            case "cancel" -> button.run();
            case "worldDataBegin" -> NetClient.worldDataBegin();
            case "message" -> NetClient.sendMessage((String)a[0], (String)a[1], (Boolean)a[2] ? Vars.player : null);
            case "ping" -> {
                NetClient.pingResponse(Time.millis() - (Integer)a[0]);
                NetClient.ping(Vars.player, 5L);
            }
            case "rule" -> NetClient.setRule((String)a[0], (String)a[1]);
            case "rules" -> NetClient.setRules(JsonIO.read(Rules.class, (String)a[0]));
            case "clearObjectives" -> NetClient.clearObjectives();
            case "completeObjective" -> NetClient.completeObjective((Integer)a[0]);
            case "setPosition" -> NetClient.setPosition(f(a[0]), f(a[1]));
            case "camera" -> NetClient.setCameraPosition(f(a[0]), f(a[1]));
            case "gone" -> NetClient.playerDisconnect((Integer)a[0]);
            case "used" -> {
                if(a[0].equals("clear")) client.clearRemovedEntity((Integer)a[1]);
                else client.addRemovedEntity((Integer)a[1]);
                happened.add("used " + client.isEntityUsed((Integer)a[1]));
            }
            case "entities" -> NetClient.entitySnapshot(((Integer)a[1]).shortValue(), HEX.parseHex((String)a[2]));
            case "hidden" -> NetClient.hiddenSnapshot(IntSeq.with((Integer)a[0], (Integer)a[1], (Integer)a[2]));
            case "blocks" -> NetClient.blockSnapshot(((Integer)a[0]).shortValue(), HEX.parseHex((String)a[1]));
            case "state" -> NetClient.stateSnapshot(f(a[0]), (Integer)a[1], (Integer)a[2], (Boolean)a[3], (Boolean)a[4], (Integer)a[5], ((Integer)a[6]).byteValue(), Long.parseLong((String)a[7]), Long.parseLong((String)a[8]), HEX.parseHex((String)a[9]));
            case "custom" -> {
                if((Boolean)a[1]){
                    if((Boolean)a[2]) NetClient.clientPacketReliable((String)a[0], "text");
                    else NetClient.clientPacketUnreliable((String)a[0], "text");
                }else{
                    if((Boolean)a[2]) NetClient.clientBinaryPacketReliable((String)a[0], new byte[]{1, -2});
                    else NetClient.clientBinaryPacketUnreliable((String)a[0], new byte[]{1, -2});
                }
            }
            case "redirect" -> NetClient.connect((String)a[0], (Integer)a[1]);
            case "trace" -> NetClient.traceInfo((Boolean)a[0] ? null : Vars.player, new TraceInfo("1.2.3.4", "u", "en", false, false, 1, 2, new String[]{}, new String[]{}));
            case "control" -> control(a);
            case "plans" -> {
                synced.clear();
                for(Object p : (List<?>)a[0]) synced.add((Object[])p);
            }
            case "update" -> {
                Time.setDeltaProvider(() -> f(a[1]));
                Time.update();
                posts();
                client.update();
            }
        }
    }

    static void control(Object[] a){
        Player player = Vars.player;
        Unit old = player.unit();
        player.clearUnit();
        if(old != null) old.remove();
        if(a[0] == null){
            player.set(f(a[1]), f(a[2]));
            return;
        }
        Unit unit = Vars.content.unit((String)a[0]).create(player.team());
        unit.id = 5000 + units++;
        unit.set(f(a[1]), f(a[2]));
        unit.rotation = f(a[3]);
        if(unit instanceof Mechc m) m.baseRotation(f(a[4]));
        unit.aim(f(a[5]), f(a[6]));
        unit.vel.set(f(a[7]), f(a[8]));
        unit.mineTile = a[9] == null ? null : Vars.world.tile((Integer)((Object[])a[9])[0], (Integer)((Object[])a[9])[1]);
        for(Object p : (List<?>)a[10]) unit.plans.addLast(plan((Object[])p));
        unit.add();
        player.unit(unit);
        player.boosting = (Boolean)a[11];
        player.shooting = (Boolean)a[12];
        chatting = (Boolean)a[13];
        Vars.control.input.isBuilding = (Boolean)a[14];
        player.selectedBlock = a[15] == null ? null : Vars.content.block((String)a[15]);
        player.selectedRotation = (Integer)a[16];
        Core.camera.position.set(f(a[17]), f(a[18]));
        Core.camera.width = f(a[19]);
        Core.camera.height = f(a[20]);
    }

    static byte[] hash(String text){
        try{
            return java.security.MessageDigest.getInstance("SHA-256").digest(text.getBytes(StandardCharsets.UTF_8));
        }catch(Exception e){
            throw new RuntimeException(e);
        }
    }

    /** A world has come: NetworkIO.loadWorld, but of a small world made here, and what the client does then. */
    static void world() throws Exception{
        client.resetTimeout();
        Groups.clear();
        Vars.world.resize(SIZE, SIZE).fill();
        for(Tile tile : Vars.world.tiles) tile.setFloor(Blocks.stone.asFloor());
        Vars.world.tile(12, 4).setBlock(Blocks.coreShard, Team.sharded, 0);
        for(int i = 0; i < WORLD.length; i++) Vars.world.tile(5 + i * 3, 12).setBlock(Vars.content.block(WORLD[i]), Team.sharded, 0);
        Vars.player.reset();
        Vars.player.id = ME;
        Vars.player.add();
        Method finish = NetClient.class.getDeclaredMethod("finishConnecting");
        finish.setAccessible(true);
        finish.invoke(client);
    }

    static LinkedHashMap<String, Object> state() throws Exception{
        LinkedHashMap<String, Object> parts = new LinkedHashMap<>();
        parts.put("connecting", client.isConnecting());
        parts.put("quiet", row(get("quiet"), get("quietReset")));
        parts.put("timeout", get("timeoutTime"));
        parts.put("snapshots", row(get("lastSent"), (Long)get("lastSnapshotTimestamp") > 0));
        parts.put("ping", client.getPing() / 50);
        parts.put("net", row(Vars.net.active(), Vars.net.client(), field(Net.class, "clientLoaded").get(Vars.net)));
        int[] removed = ((IntSet)get("removed")).iterator().toArray().toArray();
        Arrays.sort(removed);
        parts.put("removed", Arrays.stream(removed).boxed().toList());
        GameState s = Vars.state;
        parts.put("game", row(s.getState().name(), s.wave, s.wavetime, s.enemies, s.gameOver, s.serverTps, Vars.universe.seconds()));
        parts.put("rand", row(String.valueOf(GlobalVars.rand.seed0), String.valueOf(GlobalVars.rand.seed1)));
        parts.put("rules", JsonIO.write(s.rules));
        List<Object> objectives = new ArrayList<>();
        for(MapObjective o : s.rules.objectives) objectives.add(o.isCompleted());
        parts.put("objectives", objectives);
        Player p = Vars.player;
        parts.put("player", row(p.name, p.admin, p.color.toString(), p.x, p.y, p.team().id, p.lastText(), p.textFadeTime(), p.lastPreviewPlanGroup, p.unit() == null ? null : row(p.unit().id, p.unit().x, p.unit().y)));
        List<Object> entities = new ArrayList<>();
        for(Syncc e : Groups.sync) entities.add(row(e.id(), e.getClass().getSimpleName(), ((Posc)e).x(), ((Posc)e).y()));
        entities.sort(Comparator.comparingInt(e -> (Integer)((Object[])e)[0]));
        parts.put("entities", entities);
        List<Object> builds = new ArrayList<>();
        for(Tile tile : Vars.world.tiles) if(tile.build != null && tile.isCenter()){
            List<Object> items = new ArrayList<>();
            if(tile.build.items != null) tile.build.items.each((item, amount) -> items.add(row(item.name, amount)));
            builds.add(row(tile.build.block.name, tile.build.health, items));
        }
        parts.put("builds", builds);
        parts.put("camera", row(Core.camera.position.x, Core.camera.position.y));
        return parts;
    }

    // The runs ----------------------------------------------------------------------------------------------------------

    static <T> void hear(Class<T> type, arc.func.Func<T, Object> text){
        Events.on(type, e -> happened.add(type.getSimpleName() + " " + text.get(e)));
    }

    static String client() throws Throwable{
        Application app = Core.app;
        Core.app = (Application)Proxy.newProxyInstance(VectorsClient.class.getClassLoader(), new Class<?>[]{Application.class}, (proxy, method, args) -> {
            if(method.getName().equals("post")){
                posted.add((Runnable)args[0]);
                return null;
            }
            return method.invoke(app, args);
        });
        Core.graphics = new MockGraphics();
        Core.camera = new Camera();
        Log.level = Log.LogLevel.debug;
        Log.useColors = false;
        // a stack trace is Java's own: only what it is of, without the exception
        Log.logger = (level, text) -> happened.add(level.name() + ": " + (text.contains("\n") ? text.replaceAll("(?s)[\\w.$]+(Exception|Error).*", "an exception") : text));
        Version.type = "official";
        Version.build = 160;
        Vars.platform = new Platform(){
            @Override public String getUUID(){ return uuid; }
            @Override public void updateRPC(){ happened.add("updateRPC"); }
        };
        for(int i = 0; i < 6; i += 2) Vars.assetCache.add(("asset " + i).getBytes(StandardCharsets.UTF_8));
        Screens ui = blank(Screens.class);
        ui.loadfrag = new Loading();
        ui.chatfrag = blank(Chat.class);
        ui.join = blank(Join.class);
        ui.traces = blank(Traces.class);
        Vars.ui = ui;
        Vars.control = blank(Control.class);
        Vars.control.input = blank(Input.class);
        Vars.logic = new Logic(){
            @Override public void reset(){
                happened.add("logic resets");
                super.reset();
            }
        };

        arc.util.Timer.instance().stop();
        arc.util.Timer.instance().clear();

        List<String> runs = new ArrayList<>();
        for(int r = 0; r < 12; r++){
            random = new Random(900 + r);
            Vars.mobile = r % 2 == 1;
            Vars.universe = new Universe();
            Events.clear();
            hear(ClientServerConnectEvent.class, e -> e.ip + " " + e.port);
            hear(WaveEvent.class, e -> "");
            hear(StateChangeEvent.class, e -> e.from + " " + e.to);
            hear(PlayerChatEvent.class, e -> e.player.name + " " + e.message);
            Core.settings.clear();
            Core.settings.put("name", "Frog");
            Core.settings.put("color-0", 0x336699ff);
            Core.settings.put("locale", "fr");
            posted.clear();
            scene.clear();
            synced.clear();
            Time.clear();
            Groups.clear();
            units = 0;
            open = false;
            chatting = false;
            button = () -> {};
            Vars.control.input.isBuilding = false;
            Core.camera.position.set(0, 0);
            Core.camera.width = Core.camera.height = 0;
            GlobalVars.rand.seed0 = GlobalVars.rand.seed1 = 1;
            Vars.world.tiles = new Tiles(0, 0);
            Vars.state = new GameState();
            Vars.net = new Net(new Provider());
            Vars.player = Player.create();
            Vars.player.id = ME;
            Vars.player.name = "me";
            Vars.netClient = client = new NetClient();
            client.addPacketHandler("a", text -> happened.add("a hears " + text));
            client.addPacketHandler("a", text -> happened.add("a hears " + text + " too"));
            client.addBinaryPacketHandler("b", bytes -> happened.add("b hears " + bytes.length));
            started = Time.millis();
            timers(t -> 0);

            List<String> steps = new ArrayList<>();
            Map<String, Object> before = new HashMap<>();
            for(int i = 0; i < 300; i++){
                // what a server sends is of a game of its own
                GameState mine = Vars.state;
                Vars.state = new GameState();
                Object[] one = next();
                Vars.state = mine;
                String op = (String)one[0];
                Object[] args = Arrays.copyOfRange(one, 1, one.length);
                happened.clear();
                pass(op.equals("update") ? (Integer)args[0] : 0);
                act(op, args);
                later();
                LinkedHashMap<String, Object> changed = new LinkedHashMap<>();
                for(var part : state().entrySet()){
                    String text = json(part.getValue());
                    if(!text.equals(before.put(part.getKey(), text))) changed.put(part.getKey(), part.getValue());
                }
                steps.add(json(row(op, args, happened, changed)));
            }
            runs.add("[\n" + String.join(",\n", steps) + "\n]");
        }
        Vars.mobile = false;
        return "{\n\"errors\": [\n" + String.join(",\n", errors()) + "\n],\n\"runs\": [\n" + String.join(",\n", runs) + "\n]\n}\n";
    }

    static Throwable error(String type, String message) throws Exception{
        Class<?> kind = Class.forName(type);
        if(message == null) return (Throwable)kind.getConstructor().newInstance();
        return (Throwable)kind.getConstructor(String.class).newInstance(message);
    }

    static List<String> errors() throws Exception{
        Object[][] all = {
            {"java.nio.BufferUnderflowException", null}, {"java.nio.BufferOverflowException", null},
            {"java.lang.RuntimeException", "Outer", "java.io.EOFException", null}, {"java.io.EOFException", null},
            {"java.io.EOFException", "end"}, {"java.lang.RuntimeException", "a", "java.lang.RuntimeException", "b", "java.io.EOFException", null},
            {"java.io.IOException", "Mismatch"}, {"java.io.IOException", "a mismatch"}, {"net.jpountz.lz4.LZ4Exception", "bad"},
            {"java.lang.RuntimeException", "x", "net.jpountz.lz4.LZ4Exception", "bad"},
            {"java.lang.IndexOutOfBoundsException", null}, {"java.lang.IndexOutOfBoundsException", "5"},
            {"java.lang.ArrayIndexOutOfBoundsException", "5"}, {"java.lang.StringIndexOutOfBoundsException", "5"},
            {"java.lang.IllegalArgumentException", "Port out of range: 99999"}, {"java.net.SocketException", "Invalid argument"},
            {"java.io.IOException", "Invalid address"}, {"java.io.IOException", "invalid name"}, {"java.io.IOException", "the address"},
            {"java.net.UnknownHostException", "No address associated with hostname"}, {"java.net.UnknownHostException", "nowhere"},
            {"java.lang.RuntimeException", "No address associated", "java.io.IOException", "other"},
            {"java.lang.RuntimeException", null, "java.net.UnknownHostException", null},
            {"java.net.ConnectException", "Connection refused: connect"}, {"java.net.NoRouteToHostException", "No route to host"},
            {"java.net.SocketTimeoutException", null}, {"java.net.SocketTimeoutException", "Connected, but timed out"},
            {"java.lang.RuntimeException", "x", "java.util.concurrent.TimeoutException", null},
            {"java.lang.IllegalStateException", "alreadyconnected"}, {"java.lang.IllegalStateException", "is alreadyconnected"},
            {"java.io.IOException", "The connection is closed."}, {"java.lang.IllegalStateException", "Something else"},
            {"java.lang.IllegalStateException", null}, {"java.lang.IllegalStateException", ""},
            {"java.lang.RuntimeException", "Outer message", "java.lang.IllegalStateException", null},
        };
        Vars.headless = false;
        var words = Core.bundle.getProperties();
        words.put("connectfail", "Failed: {0}");
        List<String> out = new ArrayList<>();
        for(Object[] one : all) for(String frame : new String[]{null, "java.nio.HeapByteBuffer", "java.util.ArrayList"}) for(boolean joined : new boolean[]{false, true}){
            if(joined && frame != null) continue;
            Throwable e = null;
            List<Object> chain = new ArrayList<>();
            for(int i = one.length - 2; i >= 0; i -= 2){
                Throwable outer = error((String)one[i], (String)one[i + 1]);
                if(e != null) outer.initCause(e);
                e = outer;
                e.setStackTrace(frame == null ? new StackTraceElement[0] : new StackTraceElement[]{new StackTraceElement(frame, "get", null, -1)});
                chain.add(0, row(one[i], e.getMessage()));
            }
            Vars.net = new Net(new Provider());
            if(joined) Vars.net.connect("10.0.0.1", 1, () -> {});
            happened.clear();
            Vars.net.showError(e);
            out.add(json(row(row(chain, frame), joined, happened)));
        }
        words.remove("connectfail");
        Vars.headless = true;
        return out;
    }

    // A server and what a client says of itself --------------------------------------------------------------------------

    static final String[] MOVERS = {"dagger", "nova", "pulsar", "alpha", "poly", "flare", "atrax", "risso", "mace"};
    static final Object[] ODD = {"NaN", "Infinity", "-Infinity"};

    /** The clock moved on during a step, which would show in what the step did. */
    static class Late extends RuntimeException{}

    static float odd(Object v){
        return v instanceof String s ? Float.parseFloat(s) : f(v);
    }

    static double exact(float v){
        return v;
    }

    static Object coordinate(float at, int around){
        return chance(40) ? pick(ODD) : at + number(-around, around);
    }

    static Player mover;
    static Unit moved;
    static long clock;

    /** Now, at the start of a millisecond. */
    static long fresh(){
        long now = Time.millis();
        while(Time.millis() == now) Thread.onSpinWait();
        return Time.millis();
    }

    /** A field of a generated unit, which may be its parent class's. */
    static float target(Unit unit, String name) throws Exception{
        for(Class<?> type = unit.getClass(); ; type = type.getSuperclass()){
            try{
                return field(type, name).getFloat(unit);
            }catch(NoSuchFieldException e){
                if(type == Unit.class) throw e;
            }
        }
    }

    static Object[] nextOfServer(int id){
        if(moved == null ? chance(4) : chance(25)) return row("unit", pick(MOVERS), number(8, 176), number(8, 176), chance(4));
        if(chance(60)) return row("noUnit");
        if(chance(14)) return row("strict", !chance(3));
        if(chance(12)) return row("arrive");
        if(chance(14)) return row("elevation", chance(2) ? 0 : pick(new Double[]{0.25, 1d}));
        if(chance(12)) return row("block", 8 + random.nextInt(5), 8 + random.nextInt(5), pick(new String[]{"air", "router", "conveyor", "copper-wall", "duo"}), random.nextInt(4), chance(5) ? 0 : 1);
        float x = moved == null ? 0 : moved.x, y = moved == null ? 0 : moved.y;
        int around = pick(new Integer[]{1, 4, 20, 150});
        List<Object> plans = null;
        if(chance(2)){
            plans = new ArrayList<>();
            for(int i = random.nextInt(7); i > 0; i--){
                int px = chance(15) ? 40 : 8 + random.nextInt(5), py = 8 + random.nextInt(5);
                plans.add(chance(3) ? row(px, py, 0, null, true) : row(px, py, random.nextInt(4), chance(12) ? null : pick(new String[]{"router", "conveyor", "copper-wall", "duo"}), false));
            }
        }
        return row("snapshot", pick(new Integer[]{0, 1, 16, 17, 66, 200, 1000, 1499, 1501, 9000}),
            chance(10) ? id - 1 - random.nextInt(3) : id, chance(8) ? 1 : 0, chance(8),
            coordinate(x, around), coordinate(y, around), coordinate(90, 90), coordinate(90, 90),
            coordinate(180, 180), coordinate(180, 180), coordinate(0, 4), coordinate(0, 4),
            chance(3) ? row(random.nextInt(SIZE), random.nextInt(SIZE)) : null,
            chance(2), chance(2), chance(2), chance(2), chance(2) ? null : pick(WORLD), random.nextInt(4), plans,
            number(0, 100), number(0, 100), number(100, 900), number(100, 900));
    }

    static void actOfServer(String op, Object[] a) throws Exception{
        switch(op){
            case "unit" -> {
                Unit old = mover.unit();
                mover.clearUnit();
                if(old != null) old.remove();
                moved = Vars.content.unit((String)a[0]).create(Team.sharded);
                moved.id = 5000 + units++;
                moved.set(f(a[1]), f(a[2]));
                moved.elevation = (Boolean)a[3] || moved.type.flying ? 1 : 0;
                moved.add();
                mover.unit(moved);
            }
            case "noUnit" -> {
                mover.clearUnit();
                if(moved != null) moved.remove();
                moved = null;
            }
            case "strict" -> Config.strict.set(a[0]);
            case "arrive" -> {
                if(moved != null) moved.set(target(moved, "x_TARGET_"), target(moved, "y_TARGET_"));
            }
            case "elevation" -> {
                if(moved != null) moved.elevation = f(a[0]);
            }
            case "block" -> Vars.world.tile((Integer)a[0], (Integer)a[1]).setBlock(Vars.content.block((String)a[2]), Team.get((Integer)a[4]), (Integer)a[3]);
            case "snapshot" -> {
                arc.struct.Queue<BuildPlan> plans = null;
                if(a[19] != null){
                    plans = new arc.struct.Queue<>();
                    for(Object p : (List<?>)a[19]) plans.addLast(plan((Object[])p));
                }
                Object[] mine = (Object[])a[12];
                NetConnection con = mover.con;
                clock = fresh();
                if(con.lastReceivedClientTime != 0) con.lastReceivedClientTime = clock - (Integer)a[0];
                if(moved != null && moved.lastUpdated() != 0) moved.lastUpdated(clock - (Integer)a[0]);
                NetServer.clientSnapshot(mover, (Integer)a[1], (moved == null ? -1 : moved.id) + (Integer)a[2], (Boolean)a[3],
                    odd(a[4]), odd(a[5]), odd(a[6]), odd(a[7]), odd(a[8]), odd(a[9]), odd(a[10]), odd(a[11]),
                    mine == null ? null : Vars.world.tile((Integer)mine[0], (Integer)mine[1]),
                    (Boolean)a[13], (Boolean)a[14], (Boolean)a[15], (Boolean)a[16], a[17] == null ? null : Vars.content.block((String)a[17]), (Integer)a[18], plans,
                    f(a[20]), f(a[21]), f(a[22]), f(a[23]));
                if(Time.millis() != clock) throw new Late();
            }
        }
    }

    static Object stateOfServer() throws Exception{
        Player p = mover;
        NetConnection con = p.con;
        Object[] player = row(exact(p.x), exact(p.y), exact(p.mouseX), exact(p.mouseY), p.typing, p.shooting, p.boosting, p.selectedBlock == null ? null : p.selectedBlock.name, p.selectedRotation);
        Object[] connection = row(con.lastReceivedClientSnapshot, con.rejectedRequests.size, exact(con.viewX), exact(con.viewY), exact(con.viewWidth), exact(con.viewHeight));
        Unit u = p.unit();
        if(u == null) return row(player, connection, null);
        List<Object> synced = new ArrayList<>(), mounts = new ArrayList<>(), plans = new ArrayList<>();
        for(String name : u instanceof Mechc ? new String[]{"baseRotation", "rotation", "x", "y"} : new String[]{"rotation", "x", "y"}){
            synced.add(exact(target(u, name + "_LAST_")));
            synced.add(exact(target(u, name + "_TARGET_")));
        }
        for(WeaponMount m : u.mounts) mounts.add(row(m.shoot, m.rotate, exact(m.aimX), exact(m.aimY)));
        for(BuildPlan b : u.plans) plans.add(shown(b));
        return row(player, connection, row(u.type.name, exact(u.x), exact(u.y), exact(u.rotation), exact(u.vel.x), exact(u.vel.y), exact(u.aimX), exact(u.aimY),
            u.isShooting, u.updateBuilding, u.mineTile == null ? null : row(u.mineTile.x, u.mineTile.y), u.updateSpacing(), synced, mounts, plans));
    }

    static String snapshotRun(int seed) throws Exception{
        random = new Random(seed);
        units = 0;
        moved = null;
        Events.clear();
        Groups.clear();
        Vars.state = new GameState();
        Vars.state.rules.unitCap = 100; // a server's units over it die as they come
        Vars.world.resize(SIZE, SIZE).fill();
        for(Tile tile : Vars.world.tiles) tile.setFloor((tile.x > 16 && tile.y > 14 ? Blocks.deepwater : Blocks.stone).asFloor());
        for(int i = 0; i < SIZE; i++) if(i % 5 != 0) Vars.world.tile(i, 6).setBlock(Blocks.stoneWall);
        Vars.net = new Net(new Provider());
        field(Net.class, "server").set(Vars.net, true);
        field(Net.class, "active").set(Vars.net, true);
        Vars.netServer = new NetServer();
        Vars.netServer.admins.actionFilters.clear();
        Vars.netServer.admins.addActionFilter(action -> {
            happened.add(row("asks", action.type.name(), action.tile.x, action.tile.y, action.block == null ? null : action.block.name, action.rotation));
            return (action.tile.x + action.tile.y) % 3 != 0;
        });
        Config.strict.set(true);
        mover = Player.create();
        mover.name = "mover";
        mover.team(Team.sharded);
        mover.con = new NetConnection("10.0.0.9"){
            @Override public void send(Object object, boolean reliable){
                try{
                    List<Object> fields = new ArrayList<>();
                    for(Field f : object.getClass().getFields()){
                        if(Modifier.isStatic(f.getModifiers()) || f.get(object) == null) continue;
                        Object value = f.get(object);
                        fields.add(row(f.getName(), value instanceof Float v ? exact(v) : shown(value)));
                    }
                    happened.add(row(object.getClass().getSimpleName().replaceAll("CallPacket\\d*$", ""), reliable, fields));
                }catch(ReflectiveOperationException e){
                    throw new RuntimeException(e);
                }
            }
            @Override public void close(){}
        };
        mover.con.player = mover;
        List<String> steps = new ArrayList<>();
        for(int i = 0; i < 250; i++){
            Object[] one = nextOfServer(i);
            Object[] args = Arrays.copyOfRange(one, 1, one.length);
            happened.clear();
            actOfServer((String)one[0], args);
            steps.add(json(row(one[0], args, happened, stateOfServer())));
        }
        return "[\n" + String.join(",\n", steps) + "\n]";
    }

    static String snapshots() throws Exception{
        Core.graphics = new MockGraphics();
        List<String> runs = new ArrayList<>();
        for(int r = 0; r < 8; r++){
            for(int tries = 0; ; tries++){
                try{
                    runs.add(snapshotRun(400 + r));
                    break;
                }catch(Late e){
                    if(tries == 200) throw e;
                }
            }
        }
        Events.clear();
        Vars.netServer = null;
        return "{\n\"runs\": [\n" + String.join(",\n", runs) + "\n]\n}\n";
    }
}

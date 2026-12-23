// Rodustry: original file (GPL-3.0).
// The entities lane's vectors for the network's dialogs, mindustry.ui.dialogs' JoinDialog, HostDialog, AdminsDialog,
// BansDialog and TraceDialog, and for Arc's Http and Mindustry's LegacyIO.readServers. A case makes a dialog and clicks and
// types through it as VectorsArcDialogs' cases do, whose steps and format these are, and VectorsSavesEditor packs its trees.
// Written to RODUSTRY_OUT/vectors/net-dialogs.json for tests/netdialogs.luau, which replays it:
//
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUiStyles.java tools/extract/VectorsUiScreens.java \
//     tools/extract/VectorsArcDialogs.java tools/extract/VectorsSavesEditor.java tools/extract/VectorsEntitiesDialogs.java
//
// A step is written "name" or "name argument". An argument that is no number goes by its place in "words". Nothing answers by
// itself: the dialogs' pings, searches for servers and web requests wait until a step answers them (near, nearby, pong,
// lost, reply). What the dialogs ask of the net, the interface and the game is told.
package rodustry;

import arc.*;
import arc.files.*;
import arc.func.*;
import arc.graphics.*;
import arc.graphics.g2d.*;
import arc.input.*;
import arc.math.*;
import arc.mock.*;
import arc.scene.*;
import arc.scene.ui.*;
import arc.scene.ui.layout.*;
import arc.struct.*;
import arc.util.*;
import arc.util.serialization.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.editor.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.io.versions.*;
import mindustry.net.*;
import mindustry.net.Administration.*;
import mindustry.ui.*;
import mindustry.ui.dialogs.*;
import mindustry.ui.fragments.*;
import org.junit.jupiter.api.*;

import java.io.*;
import java.lang.reflect.*;
import java.net.*;
import java.nio.charset.*;
import java.util.*;
import java.util.concurrent.*;

import static rodustry.VectorsArcDialogs.*;
import static rodustry.VectorsUiScreens.*;
import static rodustry.VectorsUiStyles.*;

public class VectorsEntitiesDialogs{
    static final LinkedHashMap<String, String> bundle = new LinkedHashMap<>();
    static{
        for(String key : ("back name hostserver joingame joingame.title joingame.ip server.add server.edit server.admins server.admins.none server.bans server.bans.none confirm confirmunban server.delete trace trace.ips trace.names "
            + "server.port host host.invalid servers.local servers.remote servers.global servers.sortping servers.sortplayers servers.showhidden server.shown server.hidden search hosts.none hosts.discovering.any server.refreshing "
            + "cancel ok server.outdated server.outdated.client server.custombuild server.kicked.clientOutdated server.kicked.serverOutdated mode.survival.name mode.pvp.name").split(" ")) bundle.put(key, key.replace('.', ' '));
        for(String key : "confirmunadmin trace.playername trace.ip trace.language trace.id trace.modclient trace.mobile trace.times.joined trace.times.kicked players players.single save.map".split(" ")) bundle.put(key, key.replace('.', ' ') + " {0}");
        bundle.put("server.version", "v{0} {1}");
        bundle.put("server.versions", "yours {0}\ntheirs {1}");
    }

    /** Servers, by name: what one says of itself. ping, name, address, port, map, wave, players, version, type, mode, limit, description, mode's name. */
    static final LinkedHashMap<String, Host> hosts = new LinkedHashMap<>();
    static void host(String key, int ping, String name, String address, int port, String map, int players, int version, String type, Gamemode mode, int limit, String description, String modeName){
        hosts.put(key, new Host(ping, name, address, port, map, 3, players, version, type, mode, limit, description, modeName));
    }
    static{
        host("lone", 1, "full of one", "10.0.0.11", 6567, "Alone", 1, 146, "official", Gamemode.survival, 1, "", null);
        host("many", 2, "one of two", "10.0.0.12", 6567, "Pair", 1, 146, "official", Gamemode.survival, 2, "", null);
        host("same", 40, "a server", "10.0.0.1", 6567, "Glacier", 0, 146, "official", Gamemode.survival, 0, "", null);
        host("one", 0, "one\nplayer", "10.0.0.2", 7000, "a\nmap", 1, 146, "official", Gamemode.pvp, 0, "abc\ncab\nbca\nabc cab bca abc cab bca abc cab bca abc cab bca abc cab bca abc cab bca", null);
        host("full", 999, "a [red]long[] name that goes on and on and on and on and on and on and on and on and on", "b.c", 6567, "a map with a name as long as that, which goes on and on and on and on and on", 1, 146, "bleeding-edge", Gamemode.survival, 30, "[accent]cab", "[red]Hex\nmode");
        host("old", 12, "older", "10.0.0.4", 6567, "map", 5, 140, "official", Gamemode.survival, 5, "", null);
        host("new", 12, "newer", "10.0.0.5", 6567, "map", 6, 150, "beta", Gamemode.survival, 0, "", "");
        host("custom", 12, "custom", "10.0.0.6", 6567, "map", 7, -1, "custom", Gamemode.survival, 0, "", null);
        host("ancient", 12, "ancient", "10.0.0.7", 6567, "map", 8, 0, "official", Gamemode.survival, 0, "", null);
        host("hub", 12, "The [sky]HUB[]", "10.0.0.8", 6567, "map", 99, 146, "official", Gamemode.survival, 0, "", null);
        host("busy", 12, "Busy", "10.0.0.9", 6567, "map", 20, 146, "official", Gamemode.survival, 0, "", "Tower");
        host("six", 12, "six", "::1", 7000, "map", 2, 146, "official", Gamemode.survival, 0, "abc", null);
    }

    /** What the web answers with. */
    static final LinkedHashMap<String, String> pages = new LinkedHashMap<>();
    static{
        pages.put("list", "[{\"name\": \"First\", \"address\": [\"a.b\", \"a.b:7000\"]}, {\"name\": \"\", \"address\": \"b.c\"}, {\"name\": \"Third One\", \"addresses\": [\"c.d:80:90\", \"d.e\", \"e.f\"], \"prioritized\": true}, {\"address\": \"f.g:x\"}]");
        pages.put("other", "[{name: Cached, address: \"x.y\"}, {name: Empty, address: []}, {address: []}, {}]");
        pages.put("wrong", "{\"name\": 1}");
        pages.put("colon", "[{\"name\": \"Bad\", \"address\": [\"a.b:\"]}]");
        pages.put("text", "abc \u00e9\u4e2d");
        pages.put("bare", "bare");
    }

    // What the dialogs talk to ----------------------------------------------------------------------------------------

    static void tell(String what){
        told.append(what.replace(Core.settings.getDataDirectory().absolutePath(), "").replace('\n', '/')).append(' ');
    }

    record Ping(String address, int port, Cons<Host> valid, Cons<Exception> failed){}
    static final Seq<Ping> pings = new Seq<>();
    static final Seq<Runnable> web = new Seq<>();
    static Cons<Host> nearby;
    static Runnable searched, confirmed, denied, cancel, connected;
    static boolean client;
    static String hosting;

    static class FakeNet extends mindustry.net.Net{
        FakeNet(){ super(null); }
        @Override public boolean active(){ return online[0]; }
        @Override public boolean client(){ return client; }
        @Override public void reset(){ tell("net.reset"); }
        @Override public void connect(String ip, int port, Runnable success){ tell("connect " + ip + " " + port); connected = success; }
        @Override public void host(int port) throws IOException{
            tell("host " + port);
            if(hosting != null) throw new IOException(hosting.equals("null") ? null : hosting);
        }
        @Override public void discoverServers(Cons<Host> cons, Runnable done){ tell("discover"); nearby = cons; searched = done; }
        @Override public void pingHost(String address, int port, Cons<Host> valid, Cons<Exception> failed){
            tell("ping " + address + " " + port);
            pings.add(new Ping(address, port, valid, failed));
        }
    }
    static class FakeLoading extends LoadingFragment{
        @Override public void show(String text){ tell("loading " + text); }
        @Override public void hide(){ tell("loaded"); }
        @Override public void setButton(Runnable listener){ tell("cancellable"); cancel = listener; }
    }
    static class FakeUI extends UI{
        @Override public void showInfo(String info){ tell("info " + info); }
        @Override public void showInfoFade(String info){ tell("fade " + info); }
        @Override public void showConfirm(String title, String text, Runnable yes){ tell("confirm " + title + " " + text); confirmed = yes; }
        @Override public void showCustomConfirm(String title, String text, String yes, String no, Runnable then, Runnable otherwise){ tell("ask " + title + " " + text + " " + yes + " " + no); confirmed = then; denied = otherwise; }
        @Override public void showException(String text, Throwable t){ tell("exception " + text + " " + t.getMessage()); }
    }
    static class FakeClient extends NetClient{
        @Override public void disconnectQuietly(){ tell("client.disconnect"); }
        @Override public void beginConnecting(){ tell("client.connecting"); }
    }
    static class FakeLogic extends Logic{
        @Override public void reset(){ tell("logic.reset"); }
    }
    static class FakeEditor extends MapEditorDialog{
        @Override public void hide(){ tell("editor.hide"); }
    }
    static class FakeList extends PlayerListFragment{
        @Override public void rebuild(){ tell("list.rebuild"); }
    }

    /** A connection that gets what the step says: "404 page", or "fail text". */
    static String reply;
    static class FakeConnection extends HttpURLConnection{
        final ByteArrayOutputStream sent = new ByteArrayOutputStream();
        FakeConnection(URL url){ super(url); }
        @Override public void disconnect(){ if(method.equals("POST")) tell("sent " + sent.toString(StandardCharsets.UTF_8)); }
        @Override public boolean usingProxy(){ return false; }
        @Override public void connect() throws IOException{
            tell(method + " " + url + " " + getRequestProperties() + " " + getConnectTimeout() + " " + getReadTimeout() + " " + HttpURLConnection.getFollowRedirects());
            if(reply.startsWith("fail ")) throw new IOException(reply.substring(5));
        }
        @Override public OutputStream getOutputStream(){ return sent; }
        @Override public int getResponseCode(){ return Integer.parseInt(reply.split(" ")[0]); }
        @Override public String getHeaderField(String name){ return name.equalsIgnoreCase("content-length") ? bare() ? null : "" + body().length : name.equalsIgnoreCase("X-Kind") ? "last" : null; }
        @Override public int getContentLength(){ return bare() ? -1 : body().length; }
        // as the JDK's own connection has them: the status line under null, names as they came, values in order
        @Override public java.util.Map<String, List<String>> getHeaderFields(){
            java.util.Map<String, List<String>> out = new HashMap<>();
            out.put(null, List.of("HTTP/1.1 200 OK"));
            if(!bare()) out.put("Content-Length", List.of("" + body().length));
            out.put("x-kind", List.of("first", "again"));
            out.put("X-Kind", List.of("last"));
            return out;
        }
        // a page that says nothing of its length
        boolean bare(){ return reply.split(" ")[1].equals("bare"); }
        byte[] body(){ return pages.get(reply.split(" ")[1]).getBytes(StandardCharsets.UTF_8); }
        @Override public InputStream getInputStream() throws IOException{
            if(getResponseCode() >= 400) throw new IOException("no body");
            return new ByteArrayInputStream(body());
        }
        @Override public InputStream getErrorStream(){ return new ByteArrayInputStream(body()); }
    }

    static void web() throws Exception{
        URL.setURLStreamHandlerFactory(protocol -> !protocol.startsWith("http") ? null : new URLStreamHandler(){
            @Override protected URLConnection openConnection(URL url){ return new FakeConnection(url); }
        });
        Field exec = Http.class.getDeclaredField("exec");
        exec.setAccessible(true);
        exec.set(null, new AbstractExecutorService(){
            @Override public void execute(Runnable run){ web.add(run); }
            @Override public void shutdown(){}
            @Override public List<Runnable> shutdownNow(){ return List.of(); }
            @Override public boolean isShutdown(){ return false; }
            @Override public boolean isTerminated(){ return false; }
            @Override public boolean awaitTermination(long timeout, TimeUnit unit){ return true; }
        });
    }

    // Steps -----------------------------------------------------------------------------------------------------------

    /** What the cases ask for that isn't there: all of it, to be told at once. */
    static final Seq<String> mistakes = new Seq<>();
    /** Whether the dialogs throw this themselves. */
    static boolean allowed(String step, Throwable e){
        return e instanceof ArrayIndexOutOfBoundsException || e instanceof ClassCastException || e.getMessage().equals("again") || e instanceof NullPointerException && e.getMessage().contains("\"container\" is null");
    }

    static final ArrayList<String> words = new ArrayList<>();
    static final ObjectMap<String, Cons<String>> named = new ObjectMap<>();
    static JoinDialog join;
    static Dialog dialog;

    static <T> T get(Object of, Class<?> in, String field){
        try{
            Field f = in.getDeclaredField(field);
            f.setAccessible(true);
            return (T)f.get(of);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }
    static void put(Object of, Class<?> in, String field, Object value){
        try{
            Field f = in.getDeclaredField(field);
            f.setAccessible(true);
            f.set(of, value);
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
    }
    static Object call(Object of, Class<?> in, String method, Object... args){
        try{
            for(Method m : in.getDeclaredMethods()) if(m.getName().equals(method) && m.getParameterCount() == args.length){
                m.setAccessible(true);
                return m.invoke(of, args);
            }
        }catch(ReflectiveOperationException e){
            throw new RuntimeException(e);
        }
        throw new IllegalArgumentException(method);
    }

    static Ping pinged(String address){
        for(int i = 0; i < pings.size; i++) if((pings.get(i).address + " " + pings.get(i).port).equals(address)) return pings.remove(i);
        StringJoiner all = new StringJoiner(", ");
        for(Ping p : pings) all.add(p.address + " " + p.port);
        throw new IllegalStateException("no ping of " + address + " in " + all);
    }

    static{
        // the k-th button with this icon or text, or "any" button. A server's has buttons of its own in it, all icons
        named.put("press", v -> VectorsSavesEditor.<Element>find(v, (e, n) -> n.equals("any") ? e instanceof Button : (e instanceof ImageButton || !n.startsWith("Icon.")) && VectorsSavesEditor.isButton(e, n)).fireClick());
        // the nth text field has the keyboard, or none has
        named.put("focus", v -> Core.scene.setKeyboardFocus(v.isEmpty() ? null : VectorsArcDialogs.nth(TextField.class, Integer.parseInt(v))));
        // until a dialog has come or gone
        named.put("settle", v -> { for(int i = 0; i < 5; i++) Core.scene.act(0.5f); });
        // the nth text field, and what it is to have
        named.put("write", v -> VectorsArcDialogs.type(Integer.parseInt(v.substring(0, 1)), v.substring(2)));
        named.put("near", v -> nearby.get(hosts.get(v)));
        named.put("nearby", v -> searched.run());
        named.put("pong", v -> {
            String[] at = v.split("=");
            pinged(at[0]).valid.get(hosts.get(at[1]));
        });
        named.put("lost", v -> pinged(v).failed.get(new IOException("lost")));
        named.put("waiting", v -> {
            for(Ping p : pings) tell(p.address + " " + p.port);
            tell("" + web.size);
        });
        named.put("forget", v -> { pings.clear(); web.clear(); });
        named.put("reply", v -> {
            reply = v;
            web.remove(0).run();
        });
        named.put("yes", v -> confirmed.run());
        named.put("no", v -> denied.run());
        named.put("cancel", v -> cancel.run());
        named.put("connected", v -> {
            client = true;
            connected.run();
            client = false;
        });
        named.put("refused", v -> connected.run());
        named.put("hosting", v -> hosting = v.isEmpty() ? null : v);
        named.put("clock", v -> Time.setInternalTime(Double.parseDouble(v)));
        named.put("set", v -> {
            String[] at = v.split("=", 2);
            Core.settings.put(at[0], at[1].equals("true") ? Boolean.TRUE : at[1].equals("false") ? Boolean.FALSE : (Object)at[1]);
        });
        named.put("called", v -> Vars.player.name = v);
        named.put("player", v -> tell(Vars.player.name + " " + Vars.player.color + " " + Vars.player.admin));
        named.put("mobile", v -> Vars.mobile = v.equals("true"));
        named.put("version", v -> {
            mindustry.core.Version.build = Integer.parseInt(v.split(" ")[0]);
            mindustry.core.Version.type = v.split(" ")[1];
        });
        // the servers the player added, as the dialog has them and as the settings do
        named.put("servers", v -> {
            for(Object s : (Seq<?>)get(join, JoinDialog.class, "servers")) tell(call(s, JoinDialog.Server.class, "displayIP") + "|" + ((JoinDialog.Server)s).ip + "|" + ((JoinDialog.Server)s).port);
            byte[] bytes = Core.settings.getBytes("servers");
            if(bytes != null) for(byte b : bytes) told.append(String.format("%02x", b));
        });
        named.put("make", v -> dialog = join = new JoinDialog());
        named.put("opened", v -> dialog.show());
        named.put("reconnect", v -> join.reconnect());
        named.put("fetch", v -> JoinDialog.fetchServers());
        named.put("fetched", v -> {
            tell(Vars.fetchedServers + " " + Vars.loadedServerCache);
            for(var list : new Seq[]{Vars.defaultServers, Vars.cachedServers}) for(Object x : list){
                ServerGroup g = (ServerGroup)x;
                tell(g.name + ":" + String.join(",", g.addresses) + ":" + g.prioritized + ":" + g.hidden() + ":" + g.favorite());
            }
            tell("" + Vars.serverCacheFile.exists());
        });
        named.put("cache", v -> Vars.serverCacheFile.writeString(pages.get(v)));
        named.put("uncached", v -> Vars.serverCacheFile.delete());
        // a folder where the file goes, so it can't be written
        named.put("blocked", v -> Vars.serverCacheFile.child("x").writeString("x"));
        named.put("unblocked", v -> Vars.serverCacheFile.deleteDirectory());
        named.put("be", v -> Vars.forceBeServers = v.equals("true"));
        named.put("legacy", v -> Core.settings.put("server-list", legacy(v)));
        named.put("admins", v -> {
            for(PlayerInfo info : Vars.netServer.admins.getAdmins()) tell(info.id);
            for(Player p : Groups.player) tell(p.name + " " + p.admin);
        });
        named.put("bans", v -> {
            for(PlayerInfo info : Vars.netServer.admins.getBanned()) tell(info.id);
            for(String ip : Vars.netServer.admins.getBannedIPs()) tell(ip);
        });
        named.put("trace", v -> ((TraceDialog)dialog).show(Vars.player, traces()[Integer.parseInt(v)]));
        named.put("tips", v -> VectorsSavesEditor.each(Core.scene.root, e -> {
            for(arc.scene.event.EventListener l : e.getListeners()) if(l instanceof Tooltip tip) VectorsSavesEditor.each(tip.getContainer(), x -> {
                x.act(0f);
                if(x instanceof Label text) tell("tip:" + text.getText());
            });
        }));
        // the interface as the player hears of it
        named.put("seed", v -> Mathf.rand.setSeed(Long.parseLong(v)));
        // Http by itself: a method, a url, what it sends, and how the answer is read
        named.put("http", v -> {
            String[] at = v.split(" ");
            Http.HttpRequest request = at[0].equals("POST") ? Http.post(at[1], at[2].equals("null") ? null : at[2]) : Http.get(at[1]);
            if(at[0].equals("GET") && !at[2].equals("null")) request.content(at[2]);
            if(at[0].equals("STREAM")) request = Http.request(Http.HttpMethod.POST, at[1]).content(new ByteArrayInputStream(at[2].getBytes(StandardCharsets.UTF_8)));
            request.header("a", "b").timeout(1234).redirects(at[3].equals("true"));
            request.error(e -> {
                tell("failed " + e);
                if(e instanceof Http.HttpStatusException s) tell(s.status + " " + s.status.code + " " + s.response.getStatus() + " " + s.response.getResultAsString());
                if(at[4].equals("twice") && !e.getMessage().equals("again") || at[4].equals("always")) throw new IllegalStateException("again");
            });
            request.submit(response -> {
                tell("answered " + response.getStatus() + " " + response.getStatus().code + " " + response.getContentLength() + " " + response.getHeader("x-kind") + " " + response.getHeader("none"));
                if(at[4].equals("text")) tell(response.getResultAsString());
                if(at[4].equals("bytes")) tell("" + response.getResult().length);
                if(at[4].equals("headers")){
                    var headers = response.getHeaders();
                    for(String name : headers.keys().toSeq().sort()) tell(name + "=" + headers.get(name));
                }
                if(!at[4].equals("text") && !at[4].equals("bytes") && !at[4].equals("headers")) throw new IllegalStateException("thrown");
            });
        });
        named.put("httplog", v -> Http.get(v, response -> tell("answered")));
        named.put("httpboth", v -> Http.get(v, response -> tell("answered"), e -> tell("failed " + e.getMessage())));
        named.put("httppost", v -> Http.post(v, response -> tell("posted")));
        // one that waits for its answer, whose handlers throw: what the last throws is block's
        named.put("httpblock", v -> {
            reply = v;
            try{
                Http.get("http://a.b").error(e -> {
                    tell("failed " + e);
                    if(!e.getMessage().equals("thrown")) throw new IllegalStateException("thrown");
                    throw new IllegalStateException("out");
                }).block(response -> {
                    tell("answered");
                    if(v.endsWith("bare")) throw new IllegalStateException("thrown");
                });
                tell("done");
            }catch(IllegalStateException e){
                tell("lost " + e.getMessage());
            }
        });
        named.put("httpcodes", v -> {
            for(Http.HttpStatus s : Http.HttpStatus.values()) tell(s + " " + s.ordinal() + " " + s.code + " " + Http.HttpStatus.byCode(s.code));
            for(Http.HttpMethod m : Http.HttpMethod.values()) tell(m.name());
            tell(Http.HttpStatus.byCode(599).name());
        });
        named.put("httpnone", v -> {
            try{
                Http.get(null);
            }catch(NullPointerException e){
                tell(e.getMessage());
            }
            Http.get("http://a").url(null).error(e -> tell(e.toString())).block(response -> {});
        });
    }

    static TraceInfo[] traces(){
        return new TraceInfo[]{
            new TraceInfo("1.2.3.4", "uuid==", "en_US", true, false, 12, 3, new String[]{"1.2.3.4", "5.6.7.8"}, new String[]{"abc", "[red]cab", "a name that goes on and on and on and on and on"}),
            new TraceInfo("::1", "", "", false, true, 0, 0, new String[]{}, new String[]{})
        };
    }

    /** Servers as a version before settings kept objects wrote them. */
    static byte[] legacy(String what){
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        try(DataOutputStream out = new DataOutputStream(bytes)){
            String[] all = what.isEmpty() ? new String[0] : what.split(",");
            // one more than there are, when the last is "cut"
            out.writeInt(all.length);
            if(all.length > 0) out.writeUTF("io.anuke.mindustry.ui.dialogs.JoinDialog$Server");
            for(String one : all){
                if(one.equals("cut")) break;
                out.writeUTF(one.split(" ")[0]);
                out.writeInt(Integer.parseInt(one.split(" ")[1]));
            }
        }catch(IOException e){
            throw new RuntimeException(e);
        }
        return bytes.toByteArray();
    }

    /** A case of these steps, one a string. A number as an argument is itself, and any other text its place in words. */
    static Play play(Runnable build, String... steps){
        Play c = new Play();
        c.build = build;
        for(var entry : named){
            // a map's iterator has one entry
            Cons<String> op = entry.value;
            String name = entry.key;
            c.ops.put(name, v -> {
                try{
                    op.get(words.get((int)v));
                }catch(RuntimeException e){
                    Throwable cause = e;
                    while(cause.getCause() != null) cause = cause.getCause();
                    if(!allowed(name, cause)) mistakes.add(name + " " + words.get((int)v) + ": " + cause);
                    tell("threw");
                }
            });
        }
        Seq<Object> all = new Seq<>();
        for(String block : steps) for(String step : block.split("; ")){
            int at = step.indexOf(' ');
            String name = at < 0 ? step : step.substring(0, at), argument = at < 0 ? "" : step.substring(at + 1);
            all.add(name);
            if(named.containsKey(name)){
                if(!words.contains(argument)) words.add(argument);
                all.add(words.indexOf(argument));
            }else all.add(argument.isEmpty() ? 0 : name.equals("key") ? KeyCode.valueOf(argument).ordinal() : Float.parseFloat(argument));
        }
        c.steps = all.toArray(Object.class);
        return c;
    }

    // Cases -----------------------------------------------------------------------------------------------------------

    static void people(){
        Administration admins = Vars.netServer.admins = new Administration();
        String[] names = {"abc", "[red]cab", "a name that goes on and on and on and on", "bca", "me"};
        for(int i = 0; i < names.length; i++){
            String id = "id" + i;
            admins.updatePlayerJoined(id, "10.0.0." + i, names[i]);
            if(i % 2 == 0) admins.adminPlayer(id, "usid" + i);
            Player p = Player.create();
            p.name = names[i];
            p.admin = i % 2 == 0;
            if(i < 4){
                p.con = new NetConnection("10.0.0." + i){
                    @Override public void send(Object object, boolean reliable){}
                    @Override public void close(){}
                };
                p.con.uuid = id;
            }else Vars.player = p;
            Groups.player.add(p);
        }
        admins.banPlayerID("id1");
        admins.banPlayerID("id2");
        admins.banPlayerIP("10.0.0.3");
    }

    static final String FRAME = "act 0.1; draw", OPEN = "opened; act 0.6; act 0.1; draw";

    static LinkedHashMap<String, Play> cases(){
        LinkedHashMap<String, Play> c = new LinkedHashMap<>();
        c.put("trace", play(() -> dialog = new TraceDialog(), "trace 0; settle; draw; press Icon.copySmall#0; press Icon.copySmall#1; press Icon.copySmall#2; press Icon.copySmall#3; trace 1; " + FRAME + "; press Icon.copySmall#2; press back; settle"));
        c.put("admins", play(() -> { people(); dialog = new AdminsDialog(); }, OPEN + "; admins; press Icon.cancel#1; admins; yes; admins; " + FRAME + "; press Icon.cancel#1; yes; press Icon.cancel#0; yes; " + FRAME + "; admins; press back; settle; opened; act 0.1"));
        c.put("bans", play(() -> { people(); dialog = new BansDialog(); }, OPEN + "; bans; press Icon.cancel#0; yes; bans; " + FRAME + "; press Icon.cancel#0; yes; bans; press Icon.cancel#0; yes; bans; " + FRAME + "; press back; settle; opened; act 0.1"));
        c.put("host", play(() -> dialog = new HostDialog(),
            // its info comes once
            OPEN + "; kept; press host; write 0 abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrst; player; write 0 abc; player; press ?; press host; timer; hosting taken; timer; settle; player; opened; " + OPEN,
            "write 1 0; " + FRAME + "; kept; press host; write 1 65536; " + FRAME + "; write 1 123456; write 1 x; kept; " + FRAME + "; write 1 1; " + FRAME + "; write 1 65535; " + FRAME + "; kept",
            "press host; timer; settle; opened; settle; hosting Address already in use: bind; press host; timer; hosting null; press host; timer; hosting; press host; timer; settle",
            "opened; settle; press any#0; settle; press any#3; settle; draw; player; kept; press back; settle"));
        String made = "seed 5; version 146 official; make; ";
        c.put("join", play(() -> {},
            made + "waiting; kept; " + OPEN + "; waiting; clock 11; act 0.1; clock 40; act 0.1; clock 0; nearby; " + FRAME + "; press Icon.refresh; act 0.1; near same; near one; " + FRAME + "; near full; near old; near new; near custom; near ancient; nearby; " + FRAME,
            // joins one of those nearby
            "press a server; set name=abc; called  ; press a server; called abc; press a server; timer; act 0.1; cancel; refused; act 0.1; connected; settle",
            "opened; settle; nearby; near old; near new; near custom; near ancient; near same; press older; press newer; press custom; timer; press ancient; version -1 custom; press older; timer; near old; near new; " + FRAME + "; version 146 official; key f5; act 0.1; press back; settle"));
        c.put("added", play(() -> {},
            made + OPEN + "; nearby; press server add; settle; draw; write 2 ; act 0.1; write 2 a123456789a123456789a123456789a123456789a123456789a123456789a123456789a123456789a123456789a123456789a123456789; act 0.1; write 2 ; act 0.1; press ok; write 2 10.0.0.1; online 1; act 0.1; draw; online 0; act 0.1; press ok; settle; servers; draw; lost 10.0.0.1 6567; " + FRAME,
            "press Icon.refresh#1; clock 23; act 0.1; pong 10.0.0.1 6567=same; " + FRAME,
            "press server add; settle; write 2 [::1]:7000; press ok; settle; servers; press server add; settle; write 2 ::1; press ok; settle; press server add; settle; write 2 a:x; press ok; settle; press server add; settle; write 2 a.b:; press ok; settle; press server add; settle; write 2 [::1]:; press ok; settle; press server add; settle; write 2 a.b:6567; press cancel; settle; press server add; settle; write 2 c.d:123; press ok; settle; servers; waiting; " + FRAME,
            "pong ::1 7000=six; pong c.d 123=full; lost ::1 6567; " + FRAME,
            // up and down, and past the ends
            "press Icon.upOpen#1; servers; act 0.05; draw; act 0.1; press Icon.downOpen#1; act 0.1; press Icon.downOpen#2; act 0.1; servers; waiting; press Icon.upOpen#2; servers; act 0.1; press Icon.downOpen#6; servers; act 0.1; press Icon.downOpen#7; servers; act 0.1",
            "press Icon.upOpen#4; act 0.1; servers; press Icon.upOpen#3; act 0.1; servers; press Icon.downOpen#0; act 0.1; servers; press Icon.downOpen#5; act 0.1; servers; press Icon.downOpen#4; act 0.1; servers; clock 45; act 0.1; clock 34; " + FRAME,
            // edits one, deletes one, and joins one that answered and one that hasn't
            "press Icon.pencil#1; settle; draw; write 2 z.y:9; press ok; settle; servers; press Icon.trash#0; servers; yes; servers; act 0.1; draw; called abc; press [accent]#0; timer; pong z.y 9=same; press [accent]#0; timer; press [accent]#0; timer; connected; settle",
            // and they are there the next time
            "forget; make; servers; " + OPEN + "; servers"));
        c.put("community", play(() -> {},
            made + "reply 404 text; act 0; fetched; reply 200 list; fetched; kept; " + OPEN + "; nearby; waiting; pong c.d 80=busy; act 0.1; pong a.b 6567=same; act 0.1; draw; pong a.b 7000=full; act 0.1; pong b.c 6567=one; act 0.1; pong d.e 6567=hub; pong e.f 6567=busy; act 0.1; draw; pong f.g -2147483648=old; act 0.1; draw; tips",
            // hides one, and shows it again
            "press Icon.eyeSmall#1; act 0.1; kept; fetched; press Icon.eyeOffSmall#0; act 0.1; waiting; pong a.b 6567=same; pong a.b 7000=busy; pong b.c 6567=one; pong c.d 80=new; pong f.g -2147483648=old; act 0.1; draw; tips; press Icon.eyeOffSmall#0; act 0.1; tips",
            // a favorite, by players
            "press Icon.star#0; act 0.1; press Icon.star#1; act 0.1; press Icon.star#1; act 0.1; draw; fetched; press Icon.chartBar#0; act 0.1; draw; kept; waiting; forget; key f5; act 0.1; pong a.b 6567=same; pong b.c 6567=one; act 0.1; pong c.d 80=hub; pong f.g -2147483648=busy; act 0.1; pong a.b 7000=full; pong e.f 6567=new; act 0.1; pong d.e 6567=busy; act 0.1; draw; tips",
            // searches
            "forget; write 1   THIRD   one ; press Icon.zoom; pong a.b 6567=same; pong c.d 80=busy; act 0.1; forget; write 1 cab; focus 1; key enter; focus ; pong a.b 6567=one; pong a.b 7000=full; pong b.c 6567=same; act 0.1; forget; write 1 glacier; press Icon.zoom; pong a.b 6567=one; pong a.b 7000=same; pong b.c 6567=busy; act 0.1; forget; write 1 tow; press Icon.zoom; pong a.b 6567=one; pong a.b 7000=busy; act 0.1; forget; write 1 hub; press Icon.zoom; pong a.b 6567=hub; act 0.1; write 1 ; press Icon.zoom; act 0.1; pong a.b 6567=one; act 0.1",
            // one that was asked for before is not listened to
            "key f5; pong a.b 7000=same; act 0.1; draw",
            // one without a name is kept by its address
            "forget; key f5; pong b.c 6567=one; act 0.1; press Icon.eyeSmall#1; act 0.1; kept; draw",
            // favorites are there before they answer, and stay above the others as their players are counted
            "forget; key f5; pong a.b 6567=one; act 0.1; press Icon.star#0; act 0.1; kept; forget; key f5; act 0.1; draw; pong f.g -2147483648=busy; act 0.1; pong c.d 80=same; act 0.1; pong a.b 6567=one; act 0.1; draw; pong d.e 6567=six; act 0.1; pong a.b 7000=new; act 0.1; draw; pong e.f 6567=busy; act 0.1; draw"));
        // an address that ends where its port should be: upstream's own mistake
        c.put("colon", play(() -> {}, made + "reply 200 colon; opened; kept"));
        c.put("disclaimer", play(() -> {},
            made + "reply 200 list; " + OPEN + "; nearby; called abc; pong a.b 6567=same; pong b.c 6567=old; act 0.1; press a server; no; kept; press a server; yes; timer; kept; press a server; timer; press older; press Icon.add#1; act 0.1; servers; press a server#0; timer"));
        c.put("sections", play(() -> {},
            made + "reply 200 list; " + OPEN + "; nearby; press Icon.upOpen#0; act 0.1; draw; press Icon.downOpen#0; act 0.1; act 0.1; draw; kept; press Icon.upOpen#1; act 0.2; act 0.1; kept; width 2400; act 0.1; draw; pong a.b 6567=same; act 0.1; forget; key f5; act 0.1; pong a.b 6567=same; pong a.b 7000=one; pong b.c 6567=busy; pong c.d 80=hub; pong d.e 6567=old; pong e.f 6567=new; act 0.1; draw; near same; near one; near busy; near old; near new; act 0.1; draw",
            "width 2390; act 0.1; width 500; act 0.1; act 0.1; draw; height 700; act 0.1; width 1300; act 0.1; height 1300; act 0.1; width 556; act 0.1; width 555; act 0.1; width 1310; act 0.1; write 0 cab; player; kept",
            "write 0 abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz; player; press any#0; settle; press any#3; settle; player; kept; near lone; near many; " + FRAME));
        c.put("alone", play(() -> {},
            // no community servers, and on a phone
            "mobile true; set communityservers=false; set joininfo=true; " + made + "waiting; " + OPEN + "; waiting; key f5; act 0.1; mobile false; make; set communityservers=true; set sort-servers-ping=false; act 0.1; make; waiting"));
        c.put("cached", play(() -> {},
            made + "cache other; make; fetched; " + OPEN + "; waiting; pong x.y 6567=same; act 0.1; draw; reply fail no route; act 0; waiting; reply fail nothing at all; act 0; fetched; press Icon.zoom; waiting; reply 200 wrong; act 0; reply 200 list; act 0; reply 200 list; act 0; fetched; press Icon.zoom; waiting; act 0.1",
            "forget; fetch; reply 200 other; act 0; fetch; reply 404 text; fetched"));
        c.put("broken", play(() -> {},
            made + "reply fail no route; reply fail none at all; blocked; make; act 0; fetched; reply 200 other; act 0; fetched; act 0; unblocked"));
        c.put("wrongcache", play(() -> {}, made + "cache wrong; fetch; act 0; fetched; be true; fetch; waiting; reply 200 text; reply 500 text; reply 200 list; reply 200 list; reply 200 list; act 0; be false; version 146 bleeding-edge; fetch; reply 200 list; fetched"));
        c.put("legacy", play(() -> {}, "legacy ; " + made + "servers; legacy 10.0.0.1 6567,::1 7000,a.b 5,a:x 5,::1 6567; make; servers; kept; legacy a.b 5,cut; make; servers; legacy ; make; servers"));
        c.put("reconnect", play(() -> {},
            made + "reconnect; " + OPEN + "; nearby; near same; called abc; press a server; timer; reconnect; act 0; timer; act 0; waiting; lost 10.0.0.1 6567; waiting; reconnect; timer; pong 10.0.0.1 6567=same; timer; waiting; reconnect; timer; act 0; cancel; cancel; pong 10.0.0.1 6567=same; timer; act 0; waiting"));
        c.put("http", play(() -> {},
            "http GET http://a.b/c null true text; reply 200 text; http GET http://a.b/c?d x=1 true text; reply 200 text; http GET https://a.b/c?d x=1 false bytes; reply 299 text; http POST http://a.b/c some true text; reply 201 text; http POST http://a.b null true text; reply 200 text; http STREAM http://a.b streamed true text; reply 200 text",
            "http GET http://a.b/c null true text; reply 404 text; http GET http://a.b/c q=1 true text; reply 599 text; http GET http://a.b/c null true throws; reply 200 text; http GET http://a.b/c null true twice; reply 200 text; http GET http://a.b/c null true twice; reply 418 text; http GET http://a.b/c null true twice; reply fail no route; http GET http://a.b/c null true always; reply 200 text; http GET http://a.b/c null true always; reply 418 text; http GET http://a.b/c null true always; reply fail no route; http GET http://a.b/c null true text; reply fail no route",
            "httplog http://a.b; reply 200 text; httplog http://a.b; reply 451 text; httplog http://a.b; reply fail gone; httpboth http://a.b; reply 200 text; httpboth http://a.b; reply 300 text; httpboth http://a.b; reply 400 text; httppost http://a.b; reply 200 text; httpnone; httpcodes; http GET http://a.b/c null true headers; reply 200 text; http GET http://a.b/c null true headers; reply 200 bare; http GET http://a.b/c null true bytes; reply 200 bare; httpblock 200 text; httpblock 200 bare; httpblock 404 text; httpblock fail thrown"));
        return c;
    }

    // Writing ---------------------------------------------------------------------------------------------------------

    static String played(Play c) throws Exception{
        Core.bundle.setProperties(ObjectMap.of(entries(bundle)));
        client = false;
        hosting = null;
        nearby = null;
        searched = confirmed = denied = cancel = connected = null;
        dialog = join = null;
        pings.clear();
        web.clear();
        Vars.defaultServers.clear();
        Vars.cachedServers.clear();
        Vars.fetchedServers = Vars.loadedServerCache = Vars.forceBeServers = Vars.mobile = false;
        Vars.serverCacheFile.delete();
        mindustry.core.Version.build = 146;
        mindustry.core.Version.type = "official";
        Groups.clear();
        Time.setInternalTime(0);
        Time.clear();
        Vars.player = Player.create();
        Vars.player.name = "";
        Vars.player.color.set(Vars.playerColors[5]);
        Runnable build = c.build;
        c.build = () -> {
            // as Control has them
            Core.settings.defaults("ip", "localhost", "name", "", "color-0", 5);
            build.run();
        };
        return VectorsArcDialogs.play(c);
    }

    static Object[] entries(Map<String, String> map){
        Seq<Object> out = new Seq<>();
        map.forEach((key, value) -> out.add(key, value));
        return out.toArray(Object.class);
    }

    static String write() throws Exception{
        r = new java.util.Random(91);
        names.clear();
        arc.util.Timer.instance().stop();
        web();
        Core.app = new MockApplication(){
            @Override public void post(Runnable run){ posted.add(run); }
            @Override public void setClipboardText(String text){ tell("copies " + text); }
        };
        Core.graphics = new MockGraphics(){
            @Override public int getWidth(){ return width; }
            @Override public int getHeight(){ return height; }
            @Override public int getBackBufferWidth(){ return width; }
            @Override public int getBackBufferHeight(){ return height; }
        };
        Core.input = new MockInput();
        Core.gl = Core.gl20 = new MockGL20();
        Core.batch = new Recorder(){
            @Override protected void draw(Texture texture, float[] v, int offset, int count){
                super.draw(texture, v, offset, count);
                if(count == 24 && v[offset + 2] != v[offset + 14]) told.append(bits(v[offset + 14])).append(' ');
            }
        };
        Core.camera = new Camera();
        Core.bundle = I18NBundle.createEmptyBundle();
        Scl.setProduct(1.25f);
        Time.delta = 1.5f;
        Atlas atlas = new Atlas();
        Core.atlas = atlas;
        String small = VectorsSavesEditor.letters(fontFile(23, false)), large = fontFile(30, true);
        Fonts.def = font(small, 0);
        Fonts.outline = font(small, 0);
        Fonts.icon = font(large, 2);
        Fonts.iconLarge = font(large, 2);
        Fonts.tech = font(large, 0);
        Fonts.logic = font(small, 0);
        Fonts.monospace = font(small, 0);
        // as VectorsArcDialogs has them
        for(char ch : "0123456789def".toCharArray()) Fonts.def.getData().setGlyph(ch, Fonts.def.getData().getGlyph('a'));
        Tex.load();
        Icon.load();
        Styles.load();
        for(Class<?> from : new Class<?>[]{Fonts.class, Tex.class, Icon.class, Styles.class})
            for(Field f : from.getFields()) if(!(f.get(null) instanceof ObjectMap)) names.put(f.get(null), from.getSimpleName() + "." + f.getName());
        Sounds.uiBack = new arc.audio.Sound(){
            @Override public int play(){ tell("uiBack"); return -1; }
        };
        Vars.ui = VectorsSavesEditor.bare(FakeUI.class);
        Vars.ui.loadfrag = new FakeLoading();
        Vars.ui.listfrag = new FakeList();
        Vars.ui.editor = VectorsSavesEditor.bare(FakeEditor.class);
        Vars.netClient = VectorsSavesEditor.bare(FakeClient.class);
        Vars.netServer = VectorsSavesEditor.bare(NetServer.class);
        Vars.logic = VectorsSavesEditor.bare(FakeLogic.class);
        Events.on(HostEvent.class, e -> tell("hosted"));
        Events.on(ClientPreConnectEvent.class, e -> tell("joins " + e.host.name));

        // printStackTrace, where the port has a log
        System.setErr(new PrintStream(System.err){
            @Override public void println(Object x){ if(x instanceof Throwable) tell("err " + x); }
        });
        // without the stack of an exception
        Log.logger = (level, text) -> tell(level + " " + text.split("\n")[0]);
        StringJoiner cases = new StringJoiner(",\n", "{\n", "\n}"), out = new StringJoiner(",\n", "{\n", "\n}\n");
        for(Map.Entry<String, Play> c : cases().entrySet()){
            mistakes.add(c.getKey());
            try{
                cases.add(str(c.getKey()) + ": " + VectorsSavesEditor.packed(played(c.getValue())));
                if(mistakes.peek().equals(c.getKey())) mistakes.pop();
            }catch(Throwable e){
                throw new RuntimeException(c.getKey() + ": " + e + " after " + told, e);
            }
        }
        out.add("\"cases\": " + cases);
        out.add("\"elements\": [\n" + String.join(",\n", VectorsSavesEditor.elements.keySet()) + "\n]");
        StringJoiner texts = new StringJoiner(",\n", "{\n", "\n}"), all = new StringJoiner(", ", "[", "]"), web = new StringJoiner(",\n", "{\n", "\n}"), said = new StringJoiner(",\n", "{\n", "\n}");
        bundle.forEach((name, text) -> texts.add(str(name) + ": " + str(text)));
        words.forEach(word -> all.add(str(word)));
        pages.forEach((name, text) -> web.add(str(name) + ": " + str(text)));
        hosts.forEach((name, h) -> said.add(str(name) + ": [" + h.ping + ", " + str(h.name) + ", " + str(h.address) + ", " + h.port + ", " + str(h.mapname) + ", " + h.wave + ", " + h.players + ", " + h.version + ", " + str(h.versionType) + ", " + str(h.mode.name()) + ", " + h.playerLimit + ", " + str(h.description) + ", " + (h.modeName == null ? "null" : str(h.modeName)) + "]"));
        out.add("\"words\": " + all).add("\"pages\": " + web).add("\"hosts\": " + said).add("\"bundle\": " + texts);
        out.add("\"small\": " + str(small)).add("\"large\": " + str(large)).add("\"regions\": " + atlas.made);
        return out.toString();
    }

    @Test
    public void writes() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = java.nio.file.Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        Throwable[] error = {null};
        boolean[] done = {false};
        new arc.backend.headless.HeadlessApplication(new ApplicationCore(){
            @Override public void setup(){
                Application app = Core.app;
                try{
                    Core.settings.setDataDirectory(new Fi(java.nio.file.Files.createTempDirectory("rodustry-net").toFile()));
                    Vars.headless = true;
                    Vars.net = new FakeNet();
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    Groups.init();
                    java.nio.file.Files.write(dir.resolve("net-dialogs.json"), write().getBytes(StandardCharsets.UTF_8));
                    if(mistakes.any()) throw new IllegalStateException(mistakes.toString("\n"));
                }catch(Throwable e){
                    error[0] = e;
                }finally{
                    Core.app = app;
                }
                done[0] = true;
            }
        }, e -> error[0] = e);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new RuntimeException(error[0]);
    }
}

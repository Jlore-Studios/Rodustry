// Rodustry: original file (GPL-3.0).
// The mod lane's test vectors for net/ (docs/LANES.md), written to RODUSTRY_OUT/vectors/net-<name>.json:
//   RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsNet.java
//
// net-regex.json is java.util.regex's work, for tests/core/java/Pattern.spec.luau: [[regex, flags, result], ...]. The
// result is the message of the PatternSyntaxException, or [[text, matches(), [[group 0, group 1, ...], ...]], ...], the
// groups of each find(). The last ones are random: parts strung together, so many are broken.
//
// net-admin.json is Administration's and NetConnection.kick's work, for tests/core/net/Administration.spec.luau:
//   "players": [[uuid, usid, ip, name, admin], ...], the last one the local player, without a connection,
//   "configs": [[name, key, description, default, isNum, isBool, isString], ...] on a headless server,
//   "runs": [[config changes, steps], ...], each on a new server. A step is [operation, its arguments, its result, what
//     happened: packets, closed connections and events], and every so often the state after it (state()). Times are
//     in tenths of a second from now, 0 for never. A step [wait, ms] stands for time that passes.
//   "saved": what forceSave() leaves in the settings, in hex, and the state it was.
//   "lower": [[text, toLowerCase(), trim()], ...].
//
// net-server.json is NetServer's and NetClient's work, for tests/core/core/NetServer.spec.luau:
//   "names": [[name, fixName(name)], ...], "commands": [[text, params, description], ...],
//   "assign": [[seed, wave team, waves, [[team, has a core, protects its cores], ...], the players' teams, the new
//     player's team or -1, isWaitingForPlayers()], ...], each with pvp,
//   "io": what NetworkIO writes, in hex: [the asset bytes, writeRequiredAssets, writeAssets, packTexture],
//   "runs": [[config changes, steps], ...], each a headless server of its own that clients join, talk to and leave,
//     without a cooldown between votes in the first four. A
//     step is [operation, its arguments, what happened: packets, streams, closed connections, events and the log], and
//     every so often who is there (present()). What several clients in a row were sent is one text. A client is its index in the order they connected.
//
// net-calls.json is what upstream's annotation processor made of every @Remote method, for tools/calls: calls() says how.
package rodustry;

import arc.*;
import arc.func.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.core.*;
import mindustry.game.*;
import mindustry.game.EventType.*;
import mindustry.gen.*;
import mindustry.net.*;
import mindustry.net.Administration.*;
import mindustry.net.Packets.*;
import org.junit.jupiter.api.*;

import java.lang.reflect.*;
import java.nio.charset.*;
import java.nio.file.*;
import java.nio.file.Files;
import java.util.*;
import java.util.Random;
import java.util.regex.*;

public class VectorsNet{
    static Path dir;

    @Test
    public void write() throws Throwable{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        dir = Paths.get(out, "vectors");
        Files.createDirectories(dir);
        save("regex", regex());
        save("admin", admin());
        save("calls", calls());
        save("server", serverVectors);
    }

    static void save(String name, String text) throws Exception{
        Files.write(dir.resolve("net-" + name + ".json"), text.getBytes(StandardCharsets.UTF_8));
    }

    static String quote(String s){
        if(s == null) return "null";
        StringBuilder b = new StringBuilder("\"");
        for(int i = 0; i < s.length(); i++){
            char ch = s.charAt(i);
            if(ch == '"' || ch == '\\') b.append('\\').append(ch);
            else if(ch < 0x20 || ch > 0x7e) b.append(String.format("\\u%04x", (int)ch));
            else b.append(ch);
        }
        return b.append('"').toString();
    }

    // Regex --------------------------------------------------------------------------------------------------------

    static final String[] TEXTS = {"", "a", "abc", "ABC", "Admin", "xx admin 42", "aaa\nbbb", "a.b*c", "\r\n", "a\r\nb", "]-^&\\", "\u00e9t\u00e9", "\u0430\u0434\u043c\u0438\u043d", "\ud83d\ude00!", "[red]Bob[]", "a b\tc_d-e", "foobar", "barfoo", "abab", "aabb"};

    static final String[] REGEXES = {
        "", "a", "abc", "admin", "ADMIN", "^admin$", "adm(i|1)n", "a.c", ".", ".*", ".+?", "a*", "a+b", "(a+)+b", "(a*)*", "(a*)+", "(?:a|b)*c", "a{2}", "a{2,}", "a{1,2}b", "a{0}", "a{2,3}?", "a{1,2}+a",
        "a++a", "a*+", "a?+a", "(?>a+)a", "(?>a|ab)c", "[abc]", "[^abc]", "[a-z]+", "[A-Z]+", "[a-]", "[-a]", "[]a]", "[^]a]", "[a\\]]", "[a-c-e]", "[a&&b]", "[a-z&&[^bc]]+", "[a-z&&b-d]", "[a-z&&[b-d]x]", "[ab[cd]]+", "[&&a]",
        "[a&b]", "[a&&]", "[^a&&b]", "[^a-c&&[b-z]]", "[a&&b&&c]", "[a-c&&b-d&&c-e]", "[.*+]", "[$^]", "[\\d\\s]", "[\\w-]", "[\\D]", "[^\\W\\d]+", "[\\Qa-c\\E]", "[\\x41-\\x43]", "[\\t]", "[ \\p{Punct}]", "[\\P{Alpha}]",
        "\\d+", "\\D+", "\\w+", "\\W+", "\\s", "\\S+", "\\h", "\\H", "\\v", "\\V+", "\\R", "\\R\\n", "\\bad", "\\Ba", "\\b", "\\B", "\\bfoo\\b", "\\Aa", "a\\z", "b\\Z", "$", "^", "^$", "\\Z", "\\z", "c$", "\\n$", "\\r$",
        "\\.", "\\*", "\\\\", "\\[red\\]", "\\/", "\\-", "\\_", "\\ ", "\\t", "\\n", "\\r", "\\f", "\\a", "\\e", "\\x61", "\\x{61}", "\\x{1F600}", "\\u0061", "\\u00e9", "\\uD83D\\uDE00", "\\060", "\\0141", "\\0777", "\\cA", "\\Qa.b*c\\E", "\\Qa.b", "x\\Qx a\\Ed",
        "(a)(b)?", "(a)\\1", "(ab)\\1", "(a)|(b)", "(a|ab)(c|bcd)?", "((a)(b))c", "(a)\\2", "\\1", "\\1(a)", "(a)\\10", "(?<x>a)\\k<x>", "(?<name>b+)", "(?<x>a)|(?<y>b)", "(?i)admin", "(?i:A)b", "(?i)a(?-i)b", "((?i)a)b", "(?i)[a-c]+", "(?i)(a)\\1", "(?i)\\p{Lower}+", "(?i)\\p{Upper}+", "(?i)[^a]", "(?i)[^A-C]", "(?i)\\u00c9", "(?s).+", "(?m)^b+$", "(?m)^", "(?m)$", "(?d).+", "(?d)$", "(?md)$", "(?md)^", "(?is-m)A.B", "(?-i)a", "(?i-)a", "a(?i)|b", "(?i)|A",
        "foo(?=bar)", "foo(?!bar)", "(?<=foo)bar", "(?<!foo)bar", "(?<=a|bar)f", "(?<=a{1,2})b", "(?<!^)b", "(?=(a+))a", "(?!a)\\w", "(?<=(a))b", "(?=a)*b", "(?:)", "(|a)+", "(a|)+b", "a||b", "|a", "a|", "(a?)*?b", "(a|b)*?b", "(?:a{1,2}){2}", "(a{0,2}){1,2}b", "^*a", "$+", "\\b+a", "(a)*", "(a)+?b", "([ab])*\\1", "(?:(a)|b)*", "(?:(a)|(b))+",
        "\\p{Alpha}+", "\\p{Digit}", "\\p{Alnum}+", "\\p{Punct}", "\\p{Graph}+", "\\p{Print}+", "\\p{Blank}", "\\p{Cntrl}", "\\p{XDigit}+", "\\p{Space}", "\\p{ASCII}+", "\\P{ASCII}+", "\\p{Lower}+", "\\p{Upper}+", "\u00e9", "\ud83d\ude00", "[\ud83d\ude00]", "[\u0430-\u044f]+", "a]", "a}", "}", "]",
        // broken ones
        "(", ")", "a)", "(a", "((a)", "(?", "(?:", "(?:a", "(?z)a", "(?z", "(?iz)", "(?i", "(?i:a", "(?<", "(?<>a)", "(?<1>a)", "(?<a", "(?<a-b>c)", "(?<a>b)(?<a>c)", "(?<=a*)b", "(?<=a+)b", "(?<=(a|b*))c", "(?=", "(?!a", "(?$a)", "(?@a)", "(?'a)", "[", "[a", "[^", "[]", "[^]", "[a-", "[b-a]", "[a[b]", "[a&&", "[&&]", "[&&&&]", "[a&&&]", "[a-\\d]", "[\\", "[\\y]", "[\\Q]\\E", "*", "+a", "?", "a**", "a+*", "a?+?", "a{", "a{x}", "a{,2}", "a{1", "a{1,", "a{1,x}", "a{2,1}", "a{99999999999}", "a{1,99999999999}", "{", "{1}", "(*a)", "|*", "a|*", "(?i)*", "^{", "\\", "a\\", "\\y", "\\q", "\\i", "\\x", "\\x1", "\\xg1", "\\x{", "\\x{61", "\\x{}", "\\x{110000}", "\\x{fffffffff}", "\\u", "\\u12", "\\u12g4", "\\c", "\\0", "\\08", "\\09a", "\\k", "\\kx", "\\k<", "\\k<a", "\\k<a>", "\\k<1>", "\\p", "\\p{", "\\p{Alpha", "\\p{}", "\\8", "\\9", "(a)\\9", "\\E", "a\\E", "\\Qa\\Eb\\E", "\\E\\Qa"};

    static final String[] PARTS = {"a", "b", "c", "a", "b", "A", ".", "[ab]", "[^a]", "[a-c&&[^b]]", "\\w", "\\d", "\\b", "^", "$", "\\1", "\\2", "*", "+", "?", "*?", "+?", "??", "*+", "++", "{2}", "{1,2}", "{0,2}?", "{1,}", "(", "(", "(", "(?:", "(?:", ")", ")", ")", ")", "|", "|", "(?=", "(?!", "(?<=", "(?<!", "(?>", "(?i)", "(?i:", "[", "]", "\\", "{", "&&", "-"};

    static final String[] SHORT = {"", "a", "b", "ab", "aab", "abc", "ABa", "abab", "cab b", "aaaa", "bca\n"};

    static String regex(){
        List<String> cases = new ArrayList<>();
        for(String regex : REGEXES) for(int flags : new int[]{0, Pattern.CASE_INSENSITIVE}) cases.add(regex(regex, flags, TEXTS));
        for(String regex : new String[]{"^.b$", "a.+b", "b$"}) for(int flags : new int[]{Pattern.MULTILINE, Pattern.DOTALL, Pattern.UNIX_LINES, Pattern.MULTILINE | Pattern.DOTALL}) cases.add(regex(regex, flags, TEXTS));
        Random random = new Random(5);
        Set<String> seen = new HashSet<>();
        while(seen.size() < 4000){
            StringBuilder b = new StringBuilder();
            int open = 0;
            for(int i = 1 + random.nextInt(8); i > 0; i--){
                String part = PARTS[random.nextInt(PARTS.length)];
                // most broken ones say little, so few are kept
                if(random.nextInt(12) != 0){
                    if(part.equals(")") && open == 0) continue;
                    if(part.length() == 1 && "[]\\{-".contains(part)) continue;
                    if("*+?{".indexOf(part.charAt(0)) >= 0 && (b.length() == 0 || "*+?{(|:=!>})".indexOf(b.charAt(b.length() - 1)) >= 0)) continue;
                }
                if(part.startsWith("(") && !part.equals("(?i)")) open++;
                if(part.equals(")")) open--;
                b.append(part);
            }
            if(random.nextInt(12) != 0) while(open-- > 0) b.append(")");
            if(seen.add(b.toString())) cases.add(regex(b.toString(), 0, SHORT));
        }
        return "[\n" + String.join(",\n", cases) + "\n]\n";
    }

    static String regex(String regex, int flags, String[] texts){
        String start = "[" + quote(regex) + ", " + flags + ", ";
        Pattern pattern;
        try{
            pattern = Pattern.compile(regex, flags);
        }catch(PatternSyntaxException e){
            return start + quote(e.getMessage()) + "]";
        }
        List<String> results = new ArrayList<>();
        for(String text : texts){
            Matcher matcher = pattern.matcher(text);
            List<String> finds = new ArrayList<>();
            while(matcher.find()){
                // nothing, found between the halves of a surrogate pair: the port's strings have no such place
                int at = matcher.start();
                if(at > 0 && at < text.length() && Character.isSurrogatePair(text.charAt(at - 1), text.charAt(at))) continue;
                List<String> groups = new ArrayList<>();
                for(int i = 0; i <= matcher.groupCount(); i++) groups.add(quote(matcher.group(i)));
                finds.add("[" + String.join(", ", groups) + "]");
            }
            results.add("[" + quote(text) + ", " + pattern.matcher(text).matches() + ", [" + String.join(", ", finds) + "]]");
        }
        return start + "[" + String.join(", ", results) + "]]";
    }

    // Call -------------------------------------------------------------------------------------------------------------

    static final Pattern CALL = Pattern.compile("\n  (public )?static void (\\w+)\\(([^)]*)\\) \\{\n(.*?)\n  \\}\n", Pattern.DOTALL);
    static final String SERVER = "mindustry.Vars.net.server()", CLIENT = "mindustry.Vars.net.client()", OFFLINE = "!mindustry.Vars.net.active()";

    static List<String[]> parameters(String text){
        List<String[]> result = new ArrayList<>();
        for(String one : text.trim().split("\\s*,\\s*")) if(!one.isEmpty()) result.add(one.trim().split("\\s+"));
        return result;
    }

    static String first(String regex, String text, int group){
        Matcher m = Pattern.compile(regex).matcher(text);
        return m.find() ? m.group(group) : null;
    }

    /**
     * What each method of the generated Call does, read from the generated source, in its order. For each: its name; its
     * parameters' [type, name]; the class whose method of the same name it and its packet run, when it does ("server" is a server or no net,
     * "client" a client or no net, "always", or null for never) and with which arguments; who sends its packet ("server",
     * "client" or "both"), the packet's class name, its fields (one only a server fills in has a "?"), to whom ("all",
     * "one" or "except") and whether reliably; then the packet's priority, who may be sent it ("server", "client" or
     * "both"), and how a server forwards one it is sent, null if it doesn't.
     */
    static String calls() throws Throwable{
        Path root = Paths.get("").toAbsolutePath();
        while(!Files.exists(root.resolve("core/build/generated"))) root = root.getParent();
        String source = Files.readString(root.resolve("core/build/generated/source/kapt/main/mindustry/gen/Call.java"));
        LinkedHashMap<String, String> forwards = new LinkedHashMap<>();
        List<Object[]> rows = new ArrayList<>();
        Matcher m = CALL.matcher(source);
        while(m.find()){
            String name = m.group(2), body = m.group(4).replaceAll("\\s+", " ");
            if(name.equals("registerPackets")) continue;
            String packet = first("new (\\w+)\\(\\);", body, 1), to = body.contains("playerConnection.send(") ? "one" : body.contains("net.sendExcept(") ? "except" : "all";
            if(name.endsWith("__forward")){
                forwards.put(packet, to);
                continue;
            }
            String run = null, runs = null;
            List<Object> arguments = new ArrayList<>();
            Matcher call = Pattern.compile("(if\\(([^{]*)\\) \\{ )?(mindustry\\.(?!Vars)[\\w.]+)\\." + name + "\\(([^;]*)\\);").matcher(body);
            if(call.find()){
                String when = call.group(2);
                run = when == null ? "always" : when.equals(SERVER + " || " + OFFLINE) ? "server" : when.equals(CLIENT + " || " + OFFLINE) ? "client" : null;
                if(run == null) throw new IllegalStateException(name + " runs if " + when);
                runs = call.group(3);
                for(String argument : call.group(4).split(", ")) if(!argument.isEmpty()) arguments.add(argument.replace("mindustry.Vars.", ""));
            }
            String sending = body.substring(0, body.indexOf(packet + " packet"));
            sending = sending.substring(sending.lastIndexOf("if(") + 3, sending.lastIndexOf(") {"));
            String sends = sending.equals(SERVER) ? "server" : sending.equals(CLIENT) ? "client" : sending.equals(SERVER + " || " + CLIENT) ? "both" : null;
            if(sends == null) throw new IllegalStateException(name + " is sent if " + sending);
            List<Object> fields = new ArrayList<>();
            Matcher field = Pattern.compile("(if\\(mindustry\\.Vars\\.net\\.server\\(\\)\\) \\{ )?packet\\.(\\w+) = (\\w+);").matcher(body);
            while(field.find()){
                if(!field.group(2).equals(field.group(3))) throw new IllegalStateException(name + ": " + field.group());
                fields.add(field.group(2) + (field.group(1) != null ? "?" : ""));
            }
            // The packet runs the method with its fields: on a server, with the player who sent it first.
            String handler = Files.readString(root.resolve("core/build/generated/source/kapt/main/mindustry/gen/" + packet + ".java")).replaceAll("\\s+", " ");
            Matcher handles = Pattern.compile("void handle(Server\\(NetConnection con|Client\\()\\) \\{ (if[^}]*\\} mindustry.gen.Player player = con.player; )?(mindustry\\.(?!Vars|gen)[\\w.]+)\\." + name + "\\(([^;]*)\\);").matcher(handler);
            int handlers = 0;
            while(handles.find()){
                handlers++;
                if(runs == null) runs = handles.group(3);
                List<String> given = new ArrayList<>();
                if(handles.group(1).startsWith("Server")) given.add("player");
                for(Object f : fields) if(given.isEmpty() || !f.equals("player?")) given.add(((String)f).replace("?", ""));
                if(!runs.equals(handles.group(3)) || !String.join(", ", given).equals(handles.group(4))) throw new IllegalStateException(packet + ": " + handles.group());
            }
            Class<?> type = Class.forName("mindustry.gen." + packet);
            Packet made = (Packet)type.getConstructor().newInstance();
            boolean server = made.allow(true), client = made.allow(false);
            if(handlers != (server && client ? 2 : 1)) throw new IllegalStateException(packet + " has " + handlers + " handlers");
            List<Object> parameters = new ArrayList<>();
            for(String[] parameter : parameters(m.group(3))) parameters.add(parameter);
            rows.add(new Object[]{name, parameters, runs, run, arguments, sends, packet, fields, to, body.contains("(packet, true)") || body.contains(", packet, true)"), made.getPriority(), server && client ? "both" : server ? "server" : "client"});
        }
        List<String> out = new ArrayList<>();
        for(Object[] r : rows){
            List<Object> one = new ArrayList<>(Arrays.asList(r));
            one.add(forwards.get((String)r[6]));
            out.add(json(one));
        }
        return "[\n" + String.join(",\n", out) + "\n]\n";
    }

    // Administration -----------------------------------------------------------------------------------------------

    static String json(Object value){
        if(value instanceof String s) return quote(s);
        if(value instanceof Object[] a) return json(Arrays.asList(a));
        if(value instanceof Iterable<?> i){
            StringJoiner joiner = new StringJoiner(", ", "[", "]");
            for(Object o : i) joiner.add(json(o));
            return joiner.toString();
        }
        return String.valueOf(value);
    }

    static Object[] row(Object... values){
        return values;
    }

    static final String[][] PEOPLE = {{"uuidA", "usidA", "10.0.0.1", "[red]Bob"}, {"uuidB", "usidB", "10.0.0.2", "Ann"}, {"uuidC", "usidC", "10.0.1.3", "[#00ff00]Cleo[]"}, {"uuidD", "usidD", "192.168.0.4", "admin"}, {"[LOCAL]", "[LOCAL]", "localhost", "Me"}};
    static final String[] IDS = {"uuidA", "uuidB", "uuidC", "uuidD", "uuidE", "uuidF", "bob"};
    static final String[] USIDS = {"usidA", "usidB", "usidC", "usidD", "other"};
    static final String[] IPS = {"10.0.0.1", "10.0.0.2", "10.0.1.3", "192.168.0.4", "192.168.0.40", "8.8.8.8"};
    static final String[] SUBNETS = {"10.0.0", "192.168.0.4", "8.", "10.0.1.3"};
    static final String[] NAMES = {"[red]Bob", "Ann", "[#00ff00]Cleo[]", "admin", "ANN", " [royal]Ann[] ", "[[x]", "\u039f\u0394\u03a5\u03a3\u03a3\u0395\u03a5\u03a3", "\u00c9lan", "bob", "Bobby", "uuidB"};
    static final String[] SEARCHES = {"bob", "Bob", "ann", "ANN", "cleo", "[", "x", "\u03bf\u03b4\u03c5\u03c3\u03c3\u03b5\u03c5\u03c2", "\u00e9", "10.0.0.1", "uuidA", "", "nobody"};
    static final String[] REGEX_BANS = {"^admin$", "b+", "[\u0391-\u03a9]{3,}", "(", "\\[#?\\w+\\]ann", "x$"};
    static final String[] TEXTS_SAID = {"hi", "hi", "hello", "gg"};

    static List<String> happened = new ArrayList<>();

    static class Connection extends NetConnection{
        boolean closed;

        Connection(String address){
            super(address);
        }

        @Override
        public void send(Object object, boolean reliable){
            try{
                String name = object.getClass().getSimpleName().replaceAll("CallPacket\\d*$", "");
                StringBuilder b = new StringBuilder(uuid + (reliable ? " gets " : " may get ") + name);
                for(Field f : object.getClass().getFields()){
                    if(Modifier.isStatic(f.getModifiers()) || f.get(object) == null) continue;
                    Object value = f.get(object);
                    b.append(" ").append(f.getName()).append("=").append(shown(value));
                }
                happened.add(b.toString());
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
        }

        @Override
        public void sendStream(Streamable stream, java.io.ByteArrayOutputStream bytes){
            happened.add(uuid + " gets a " + stream.getClass().getSimpleName());
        }

        @Override
        public void close(){
            happened.add(uuid + " closes");
            closed = true;
        }
    }

    /** A value in a packet. */
    static String shown(Object value){
        if(value instanceof Enum<?> e) return e.name();
        if(value instanceof Player p) return p.name;
        if(value instanceof TraceInfo t) return "(" + String.join(", ", t.ip, t.uuid, t.locale, t.modded + "", t.mobile + "", t.timesJoined + "", t.timesKicked + "", String.join(" ", t.ips), String.join(" ", t.names)) + ")";
        return value.toString();
    }

    static long last;

    /** How far past its whole tenth of a second, counted from now, a remembered time is put. */
    static final long LATE = 40;

    /**
     * A remembered time, moved. A step's calls take a millisecond now and then, more on a busy machine, and waits can add
     * up to a limit exactly: then that millisecond would decide. So what is left over a tenth of a second is replaced,
     * and a limit reached exactly is never passed, however long the call took (up to LATE).
     */
    static long moved(long time, long by){
        return time == 0 ? 0 : last + Math.floorDiv(time + by - last, 100L) * 100 + LATE;
    }

    /** Makes the time since the last call ms, for all that remembers when it was, whatever Java took. */
    static void pass(long ms) throws Exception{
        long now = Time.millis(), by = now - last - ms;
        last = now;
        Administration admins = Vars.netServer.admins;
        for(PlayerInfo info : admins.playerInfo.values()){
            info.lastKicked = moved(info.lastKicked, by);
            info.lastMessageTime = moved(info.lastMessageTime, by);
            info.rate.lastTime = moved(info.rate.lastTime, by);
        }
        for(String ip : admins.kickedIPs.keys().toSeq()) admins.kickedIPs.put(ip, moved(admins.kickedIPs.get(ip), by));
        ObjectMap<String, ?> encountered = Reflect.get(Administration.class, admins, "encounteredIDsForIp");
        for(Object info : encountered.values()) Reflect.set(info, "initialTime", moved(Reflect.<Long>get(info, "initialTime"), by));
        for(PlayerInfo info : admins.playerInfo.values()) info.lastSyncTime = moved(info.lastSyncTime, by);
        for(NetConnection con : everyone){
            con.connectTime = moved(con.connectTime, by);
            con.chatRate.lastTime = moved(con.chatRate.lastTime, by);
        }
        // or a restart would read the times as they were
        admins.save();
        Time.time += ms / 1000f * 60f;
    }

    static long relative(long time){
        return time == 0 ? 0 : Math.round((time - last) / 100.0);
    }

    static Object[] infos(Iterable<PlayerInfo> all){
        List<Object> ids = new ArrayList<>();
        for(PlayerInfo info : all) ids.add(info.id);
        return ids.toArray();
    }

    /** An ObjectSet of players is in the order of their identity hashes. */
    static Object[] sorted(Object[] ids){
        Arrays.sort(ids);
        return ids;
    }

    /** What the server knows of its players, as it is now. */
    static Object[] state(){
        Administration a = Vars.netServer.admins;
        List<Object> players = new ArrayList<>(), kicked = new ArrayList<>();
        for(PlayerInfo i : a.playerInfo.values()) players.add(row(i.id, i.lastName, i.plainLastName(), i.lastIP, i.ips.copy(), i.names.copy(), i.adminUsid == null ? "null" : i.adminUsid, i.timesKicked, i.timesJoined, i.banned, i.admin, relative(i.lastKicked), relative(i.lastMessageTime), i.lastSentMessage == null ? "null" : i.lastSentMessage, i.messageInfractions, i.rate.occurences, relative(i.rate.lastTime)));
        for(var e : a.kickedIPs) kicked.add(row(e.key, relative(e.value)));
        return row(players, kicked, a.bannedIPs.copy(), a.whitelist.copy(), a.subnetBans.copy(), a.bannedNames.map(Pattern::pattern));
    }

    static <T> T pick(Random random, T[] from){
        return from[random.nextInt(from.length)];
    }

    static final String[] OPS = {"join", "join", "join", "banPlayer", "banPlayerIP", "banPlayerID", "unbanPlayerIP", "unbanPlayerID", "adminPlayer", "unAdminPlayer", "whitelist", "unwhitelist", "isWhitelisted", "isAdmin", "isIPBanned", "isIDBanned",
        "isSubnetBanned", "addSubnetBan", "removeSubnetBan", "addNameBan", "isNameBanned", "isNameBanned", "findByName", "searchNames", "searchNames", "findByIPs", "findByIP", "getInfoOptional", "getAdmins", "getBanned", "getWhitelisted", "checkUuidChanges", "checkUuidChanges",
        "handleKicked", "getKickTime", "blacklistDos", "unBlacklistDos", "isDosBlacklisted", "setPlayerLimit", "getPlayerLimit", "chat", "chat", "chat", "chat", "chat", "action", "action", "action", "action", "kick", "kick", "back", "back", "wait", "wait", "wait", "restart"};

    static Object[] arguments(String op, Random r){
        return switch(op){
            case "join" -> row(pick(r, IDS), pick(r, IPS), pick(r, NAMES));
            case "banPlayer", "banPlayerID", "unbanPlayerID", "unAdminPlayer", "whitelist", "unwhitelist", "isIDBanned", "getInfoOptional" -> row(pick(r, IDS));
            case "banPlayerIP", "unbanPlayerIP", "isIPBanned", "isSubnetBanned", "findByIPs", "findByIP", "blacklistDos", "unBlacklistDos", "isDosBlacklisted" -> row(pick(r, IPS));
            case "adminPlayer", "isWhitelisted", "isAdmin" -> row(pick(r, IDS), pick(r, USIDS));
            case "addSubnetBan", "removeSubnetBan" -> row(pick(r, SUBNETS));
            case "addNameBan" -> row(pick(r, REGEX_BANS));
            case "isNameBanned" -> row(pick(r, NAMES));
            case "findByName", "searchNames" -> row(r.nextBoolean() ? pick(r, SEARCHES) : pick(r, NAMES));
            case "checkUuidChanges" -> row(pick(r, IPS), "id" + r.nextInt(8));
            case "handleKicked" -> row(pick(r, IDS), pick(r, IPS), r.nextInt(5) * 5000);
            case "getKickTime" -> row(pick(r, IDS), pick(r, IPS));
            case "setPlayerLimit" -> row(r.nextInt(40));
            case "chat" -> row(r.nextInt(5), pick(r, TEXTS_SAID));
            case "action" -> row(r.nextInt(5), pick(r, ActionType.values()).name(), 1 + r.nextInt(4));
            case "kick" -> row(r.nextInt(4), r.nextInt(4) == 0 ? "" : r.nextInt(3) == 0 ? "Because\nof that" : pick(r, KickReason.all).name(), r.nextInt(3) == 0 ? r.nextInt(3) * 10000 : -1);
            case "back" -> row(r.nextInt(4));
            case "wait" -> row(new Object[]{100, 700, 1300, 1700, 3100, 11000, 3700000}[r.nextInt(7)]);
            default -> row();
        };
    }

    static Player[] players = new Player[PEOPLE.length];

    static Object run(String op, Object[] a) throws Exception{
        Administration admins = Vars.netServer.admins;
        String s = a.length > 0 && a[0] instanceof String t ? t : null, u = a.length > 1 && a[1] instanceof String t ? t : null;
        switch(op){
            case "join" -> admins.updatePlayerJoined(s, u, (String)a[2]);
            case "banPlayer" -> { return admins.banPlayer(s); }
            case "banPlayerIP" -> { return admins.banPlayerIP(s); }
            case "banPlayerID" -> { return admins.banPlayerID(s); }
            case "unbanPlayerIP" -> { return admins.unbanPlayerIP(s); }
            case "unbanPlayerID" -> { return admins.unbanPlayerID(s); }
            case "adminPlayer" -> { return admins.adminPlayer(s, u); }
            case "unAdminPlayer" -> { return admins.unAdminPlayer(s); }
            case "whitelist" -> { return admins.whitelist(s); }
            case "unwhitelist" -> { return admins.unwhitelist(s); }
            case "isWhitelisted" -> { return admins.isWhitelisted(s, u); }
            case "isAdmin" -> { return admins.isAdmin(s, u); }
            case "isIPBanned" -> { return admins.isIPBanned(s); }
            case "isIDBanned" -> { return admins.isIDBanned(s); }
            case "isSubnetBanned" -> { return admins.isSubnetBanned(s); }
            case "addSubnetBan" -> admins.addSubnetBan(s);
            case "removeSubnetBan" -> admins.removeSubnetBan(s);
            case "addNameBan" -> {
                try{
                    admins.addNameBan(s);
                }catch(PatternSyntaxException e){
                    return e.getMessage();
                }
            }
            case "isNameBanned" -> { return admins.isNameBanned(s); }
            case "findByName" -> { return sorted(infos(admins.findByName(s))); }
            case "searchNames" -> { return sorted(infos(admins.searchNames(s))); }
            case "findByIPs" -> { return infos(admins.findByIPs(s)); }
            case "findByIP" -> { return admins.findByIP(s) == null ? "none" : admins.findByIP(s).id; }
            case "getInfoOptional" -> { return admins.getInfoOptional(s) != null; }
            case "getAdmins" -> { return infos(admins.getAdmins()); }
            case "getBanned" -> { return infos(admins.getBanned()); }
            case "getWhitelisted" -> { return infos(admins.getWhitelisted()); }
            case "checkUuidChanges" -> { return admins.checkUuidChanges(s, u); }
            case "handleKicked" -> admins.handleKicked(s, u, (Integer)a[2]);
            case "getKickTime" -> { return relative(admins.getKickTime(s, u)); }
            case "blacklistDos" -> admins.blacklistDos(s);
            case "unBlacklistDos" -> admins.unBlacklistDos(s);
            case "isDosBlacklisted" -> { return admins.isDosBlacklisted(s); }
            case "setPlayerLimit" -> admins.setPlayerLimit((Integer)a[0]);
            case "getPlayerLimit" -> { return admins.getPlayerLimit(); }
            case "chat" -> {
                String said = admins.filterMessage(players[(Integer)a[0]], u);
                return said == null ? "nothing" : said;
            }
            case "action" -> {
                Player player = players[(Integer)a[0]];
                List<Object> allowed = new ArrayList<>();
                for(int i = 0; i < (Integer)a[2]; i++) allowed.add(admins.allowAction(player, ActionType.valueOf(u), action -> action.itemAmount++));
                return allowed;
            }
            case "kick" -> {
                NetConnection con = players[(Integer)a[0]].con;
                int duration = (Integer)a[2];
                KickReason reason = u.isEmpty() || u.contains(" ") ? null : KickReason.valueOf(u);
                if(u.isEmpty()) con.kick();
                else if(reason != null && duration < 0) con.kick(reason);
                else if(reason != null) con.kick(reason, duration);
                else if(duration < 0) con.kick(u);
                else con.kick(u, duration);
                return con.kicked;
            }
            case "back" -> players[(Integer)a[0]].con.kicked = false;
            case "wait" -> pass((Integer)a[0]);
            case "restart" -> {
                admins.forceSave();
                Vars.netServer.admins = new Administration();
            }
        }
        return true;
    }

    static final Object[][][] CONFIGS = {{}, {{"messageRateLimit", 3}, {"interactRateLimit", 3}, {"interactRateKick", 6}, {"uuidChangeLimit", 3}, {"whitelist", true}}, {{"messageRateLimit", 2}, {"messageSpamKick", 0}, {"interactRateLimit", 2}, {"interactRateWindow", 2}, {"uuidChangeLimit", 1}, {"uuidChangeTimePeriod", 1}}, {{"antiSpam", false}, {"whitelist", true}, {"uuidChangeLimit", 2}, {"uuidChangeTimePeriod", 1}}};

    static final List<NetConnection> connections = new ArrayList<>(), everyone = new ArrayList<>();
    static String serverVectors;

    static String admin() throws Throwable{
        String[] result = {null};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new arc.files.Fi(Files.createTempDirectory("rodustry-net").toFile()));
                    Vars.headless = true;
                    Vars.net = new Net(new Net.NetProvider(){
                        public void connectClient(String ip, int port, Runnable success){}
                        public void sendClient(Object object, boolean reliable){}
                        public void disconnectClient(){}
                        public void discoverServers(arc.func.Cons<Host> callback, Runnable done){}
                        public void pingHost(String address, int port, arc.func.Cons<Host> valid, arc.func.Cons<Exception> failed){}
                        public void hostServer(int port){}
                        public Iterable<? extends NetConnection> getConnections(){ return connections; }
                        public void closeServer(){}
                    });
                    Vars.platform = new Platform(){};
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.net.host(1);
                    String text = administration();
                    serverVectors = server();
                    result[0] = text;
                }catch(Throwable t){
                    error[0] = t;
                }
            }
        };
        new arc.backend.headless.HeadlessApplication(core, t -> error[0] = t);
        while(result[0] == null && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw error[0];
        return result[0];
    }

    static String administration() throws Exception{
        List<Object> configs = new ArrayList<>(), runs = new ArrayList<>(), people = new ArrayList<>(), lower = new ArrayList<>();
        for(String text : new String[]{"ABC", "\u0130x", "\u03a3", "A\u03a3", "\u03a3A", "A\u03a3A", "A\u03a3 B", "A'\u03a3.", "A\u03a3.B", "\u00c9\u0410\u0416", "  a b\t\n", "\u00a0x\u00a0", "", "   ", "\ud801\udc00"}) lower.add(row(text, text.toLowerCase(Locale.ROOT), text.trim()));

        Events.on(PlayerIpBanEvent.class, e -> happened.add("PlayerIpBanEvent " + e.ip));
        Events.on(PlayerIpUnbanEvent.class, e -> happened.add("PlayerIpUnbanEvent " + e.ip));
        Events.on(PlayerBanEvent.class, e -> happened.add("PlayerBanEvent " + e.uuid + " " + (e.player == null ? "none" : e.player.name)));
        Events.on(PlayerUnbanEvent.class, e -> happened.add("PlayerUnbanEvent " + e.uuid + " " + (e.player == null ? "none" : e.player.name)));

        for(int r = 0; r < CONFIGS.length * 2; r++){
            Core.settings.clear();
            Vars.netServer = new NetServer();
            Groups.clear();
            if(r == 0) for(Config c : Config.all) configs.add(row(c.name, c.key, c.description, c.defaultValue, c.isNum(), c.isBool(), c.isString()));
            for(int i = 0; i < PEOPLE.length; i++){
                Player player = players[i] = Player.create();
                player.name = PEOPLE[i][3];
                player.admin = i == 3;
                if(r == 0) people.add(row(PEOPLE[i][0], PEOPLE[i][1], PEOPLE[i][2], PEOPLE[i][3], player.admin));
                if(i == 4){
                    Vars.player = player;
                    continue;
                }
                player.con = new Connection(PEOPLE[i][2]);
                player.con.uuid = PEOPLE[i][0];
                player.con.usid = PEOPLE[i][1];
                player.add();
            }
            Object[][] settings = CONFIGS[r % CONFIGS.length];
            for(Object[] setting : settings) Config.all.find(c -> c.name.equals(setting[0])).set(setting[1]);
            Random random = new Random(100 + r);
            List<Object> steps = new ArrayList<>();
            last = Time.millis();
            for(int i = 0; i < 400; i++){
                String op = pick(random, OPS);
                Object[] arguments = arguments(op, random);
                pass(0);
                happened.clear();
                Object value = run(op, arguments);
                List<Object> step = new ArrayList<>(Arrays.asList(row(op, arguments, value, new ArrayList<>(happened))));
                if(i % 20 == 19) step.add(state());
                steps.add(step);
            }
            runs.add(row(settings, steps));
        }

        Core.settings.clear();
        Administration saved = Vars.netServer.admins = new Administration();
        saved.updatePlayerJoined("uuidA", "10.0.0.1", "[red]Bob");
        saved.updatePlayerJoined("uuidA", "10.0.0.2", "\u00c9lan");
        saved.adminPlayer("uuidA", "usidA");
        saved.banPlayerIP("10.0.0.2");
        saved.getInfo("uuidB").lastKicked = 1766000000123L;
        saved.getInfo("uuidB").timesKicked = 40000;
        saved.whitelist("uuidA");
        saved.addSubnetBan("8.8");
        saved.addNameBan("^a.*\\d$");
        saved.kickedIPs.put("10.0.0.1", 1766000000456L);
        saved.forceSave();
        List<Object> keys = new ArrayList<>();
        for(String key : new String[]{"player-data", "ip-kicks", "ip-bans", "whitelist-ids", "banned-subnets", "banned-names"}) keys.add(row(key, HexFormat.of().formatHex(Core.settings.getBytes(key))));
        last = 0;
        Object state = state();
        return "{\n\"players\": " + json(people) + ",\n\"lower\": " + json(lower) + ",\n\"configs\": " + json(configs) + ",\n\"saved\": " + json(row(keys, state)) + ",\n\"runs\": [\n" + String.join(",\n", runs.stream().map(run -> "[" + json(((Object[])run)[0]) + ", [\n" + String.join(",\n", ((List<?>)((Object[])run)[1]).stream().map(VectorsNet::json).toList()) + "\n]]").toList()) + "\n]\n}\n";
    }

    static final String[] JOINING = {"Bob", "bob", "[red]Ann", "[#00000000]Cleo", "Dora ", "Eve", "[clear]Finn", "  ", "[", "Gus\n[[x]", "a name that is far too long for what a server lets one have"};
    static final String[] SAID = {"hi", "hello", "line\nbreak", "/help", "/help 2", "/help 0", "/help x", "/hlep", "/votekik", "/syncabc", "/nonsense", "/", "/t to my team", "/t", "/a to the admins", "/votekick", "/votekick Bob", "/votekick BOB being rude", "/votekick [red]Ann she is loud", "/votekick Eve why not", "/votekick Nobody at all", "/votekick #x y", "/vote y", "/vote y", "/vote Yes", "/vote n", "/vote NO", "/vote maybe", "/vote c", "/vote C", "/vote y y", "/vote", "/sync", "/sync", "/sync", "/sync", "/sync now", "x".repeat(150), "x".repeat(151), "\u00e9".repeat(150)};
    static final String[] SERVER_OPS = {"connect", "connect", "connect", "join", "join", "join", "confirm", "confirm", "confirm", "say", "say", "say", "say", "say", "say", "say", "say", "say", "say", "say", "say", "say", "say", "say", "say", "votekick", "votekick", "votekick", "vote", "vote", "vote", "vote", "vote", "request", "request", "request", "disconnect", "endVote", "wait", "wait", "wait", "wait", "wait", "wait", "wait", "admin", "admin", "team", "ban"};
    static final String[] VOTING_OPS = {"votekick", "votekick", "votekick", "vote", "vote", "vote", "vote", "vote", "vote", "vote", "vote", "vote", "endVote", "wait", "wait", "wait", "admin", "admin", "request", "team", "say", "say", "disconnect", "come", "come", "come"};
    static final String[] VOTES = {"/vote y", "/vote y", "/vote y", "/vote Yes", "/vote yes", "/vote n", "/vote NO", "/vote maybe", "/vote c", "/vote C"};

    static int addresses;

    /** What happened, with what several clients in a row were sent as one: "a b gets ...". */
    static List<String> gathered(){
        List<String> all = new ArrayList<>();
        String sent = null;
        for(String text : happened){
            int at = text.indexOf(" gets ");
            String rest = at == -1 ? null : text.substring(at);
            if(rest != null && rest.equals(sent)){
                String before = all.remove(all.size() - 1);
                all.add(before.substring(0, before.length() - rest.length()) + " " + text);
            }else all.add(text);
            sent = rest;
        }
        return all;
    }

    /** One of the clients that this is true of, but now and then any of them. */
    static int client(Random r, List<Connection> clients, Boolf<Connection> pred){
        List<Integer> fit = new ArrayList<>();
        for(int i = 0; i < clients.size(); i++) if(pred.get(clients.get(i)) && connections.contains(clients.get(i))) fit.add(i);
        return clients.isEmpty() ? 0 : fit.isEmpty() || r.nextInt(16) == 0 ? r.nextInt(clients.size()) : fit.get(r.nextInt(fit.size()));
    }

    static Object[] serverArguments(String op, Random r, List<Connection> clients){
        Boolf<Connection> playing = c -> c.player != null && c.hasConnected;
        int client = client(r, clients, op.equals("join") ? c -> c.player == null : op.equals("confirm") ? c -> c.player != null && !c.hasConnected : playing);
        return switch(op){
            case "connect" -> row("10.0.0." + r.nextInt(addresses));
            case "join" -> {
                int who = r.nextInt(10);
                yield row(client, r.nextInt(16) == 0 ? 159 + 2 * r.nextInt(2) : r.nextInt(12) == 0 ? -1 : 160, r.nextInt(20) == 0 ? "" : r.nextInt(20) == 0 ? "custom" : "official", r.nextInt(6) == 0 ? pick(r, JOINING) : JOINING[who % JOINING.length], "uuid" + who, "usid" + who, r.nextInt(), r.nextBoolean(), r.nextInt(24) == 0 ? "a:1 b:2" : "", r.nextInt(8) == 0 ? "" : "fr");
            }
            case "say" -> row(client, pick(r, SAID));
            case "votekick" -> row(client, client(r, clients, playing));
            case "vote" -> row(client, pick(r, VOTES));
            case "request" -> row(client, client(r, clients, playing), pick(r, AdminAction.values()).name(), r.nextInt(3));
            case "disconnect" -> row(client, "left");
            case "wait" -> row(new Object[]{101, 452, 643, 2107, 5113, 31009}[r.nextInt(6)]);
            case "admin" -> row(client, r.nextBoolean());
            case "team" -> row(client, 1 + r.nextInt(5) / 4);
            case "ban" -> row("uuid" + r.nextInt(10), r.nextInt(3) == 0);
            default -> row(client);
        };
    }

    static void serve(String op, Object[] a, List<Connection> clients){
        NetServer server = Vars.netServer;
        Connection con = a.length > 0 && a[0] instanceof Integer i && i < clients.size() ? clients.get(i) : null;
        if(con == null && !Arrays.asList("connect", "wait", "ban", "endVote").contains(op)) return;
        switch(op){
            case "connect" -> {
                Connect packet = new Connect();
                packet.addressTCP = (String)a[0];
                con = new Connection(packet.addressTCP);
                con.uuid = "client" + clients.size();
                clients.add(con);
                connections.add(con);
                everyone.add(con);
                Vars.net.handleServerReceived(con, packet);
            }
            case "join" -> {
                ConnectPacket packet = new ConnectPacket();
                packet.version = (Integer)a[1];
                packet.versionType = a[2].equals("") ? null : (String)a[2];
                packet.name = (String)a[3];
                packet.uuid = (String)a[4];
                packet.usid = (String)a[5];
                packet.color = (Integer)a[6];
                packet.mobile = (Boolean)a[7];
                packet.mods = a[8].equals("") ? new Seq<>() : Seq.with(((String)a[8]).split(" "));
                packet.locale = a[9].equals("") ? null : (String)a[9];
                Vars.net.handleServerReceived(con, packet);
            }
            case "confirm" -> Vars.net.handleServerReceived(con, new ConnectConfirmCallPacket());
            case "say", "vote" -> {
                SendChatMessageCallPacket packet = new SendChatMessageCallPacket(){
                    // its fields are set here, not read
                    @Override
                    public void handled(){}
                };
                packet.message = (String)a[1];
                Vars.net.handleServerReceived(con, packet);
            }
            case "votekick" -> {
                int target = (Integer)a[1];
                SendChatMessageCallPacket packet = new SendChatMessageCallPacket(){
                    // its fields are set here, not read
                    @Override
                    public void handled(){}
                };
                packet.message = "/votekick #" + (target < clients.size() && clients.get(target).player != null ? clients.get(target).player.id : 100000) + " a reason";
                Vars.net.handleServerReceived(con, packet);
            }
            case "request" -> {
                int target = (Integer)a[1];
                AdminRequestCallPacket packet = new AdminRequestCallPacket(){
                    // its fields are set here, not read
                    @Override
                    public void handled(){}
                };
                packet.other = target < clients.size() ? clients.get(target).player : null;
                packet.action = AdminAction.valueOf((String)a[2]);
                packet.params = (Integer)a[3] == 0 ? null : Team.get((Integer)a[3]);
                Vars.net.handleServerReceived(con, packet);
            }
            case "disconnect" -> {
                Disconnect packet = new Disconnect();
                packet.reason = (String)a[1];
                connections.remove(con);
                Vars.net.handleServerReceived(con, packet);
            }
            case "endVote" -> {
                if(server.currentlyKicking != null) Reflect.<arc.util.Timer.Task>get(server.currentlyKicking, "task").run();
            }
            case "admin" -> {
                if(con.player == null) return;
                con.player.admin = (Boolean)a[1];
                if(con.player.admin) server.admins.adminPlayer(con.uuid, con.usid);
                else server.admins.unAdminPlayer(con.uuid);
            }
            case "team" -> {
                if(con.player != null) con.player.team(Team.get((Integer)a[1]));
            }
            case "ban" -> {
                if((Boolean)a[1]) server.admins.banPlayerID((String)a[0]);
                else server.admins.unbanPlayerID((String)a[0]);
            }
        }
    }

    static Object[] present(){
        List<Object> all = new ArrayList<>();
        for(Player p : Groups.player) all.add(row(p.id, p.name, p.uuid(), p.usid(), p.admin, p.team().id, p.locale, p.color.toString(), p.con.mobile, p.con.modclient, p.con.hasConnected, p.con.hasDisconnected, p.con.kicked, p.lastText()));
        return row(all, Vars.netServer.currentlyKicking == null ? "no vote" : Vars.netServer.currentlyKicking.getClass().getSimpleName(), Vars.netServer.votesRequired());
    }

    static <T> void hear(Class<T> type, Func<T, Object> text){
        Events.on(type, e -> happened.add(type.getSimpleName() + " " + text.get(e)));
    }

    static final Object[][][] SERVERS = {{}, {{"showConnectMessages", false}, {"motd", "Welcome!"}, {"playerLimit", 5}}, {{"enableVotekick", false}, {"strict", false}, {"whitelist", true}}, {{"allowCustomClients", true}, {"chatSpamLimit", 4}, {"logCommands", false}, {"uuidChangeLimit", 3}}, {}, {}, {{"enableVotekick", false}, {"motd", "off"}}, {}};

    static String server() throws Exception{
        Log.level = Log.LogLevel.debug;
        Log.useColors = false;
        Log.logger = (level, text) -> happened.add(level.name() + ": " + text);
        Version.type = "official";
        Version.build = 160;
        hear(ConnectionEvent.class, e -> e.connection.address);
        hear(ConnectPacketEvent.class, e -> e.packet.name);
        hear(PlayerConnect.class, e -> e.player.name);
        hear(PlayerConnectionConfirmed.class, e -> e.player.name);
        hear(PlayerJoin.class, e -> e.player.name);
        hear(PlayerLeave.class, e -> e.player.name);
        hear(PlayerChatEvent.class, e -> e.player.name + " " + e.message);
        hear(AdminRequestEvent.class, e -> e.player.name + " " + e.other.name + " " + e.action.name());
        Vars.logic = new Logic(){
            @Override
            public void skipWave(){
                happened.add("skipWave");
            }
        };

        List<Object> names = new ArrayList<>(), commands = new ArrayList<>(), assign = new ArrayList<>(), runs = new ArrayList<>();
        Core.settings.clear();
        NetServer first = new NetServer();
        for(var c : first.clientCommands.getCommandList()) commands.add(row(c.text, c.paramText, c.description));
        List<String> all = new ArrayList<>(Arrays.asList(JOINING));
        all.addAll(Arrays.asList(NAMES));
        all.addAll(Arrays.asList("]", "[]", "[]a", "[[", "a[", "[clear]", "[clear][clear]a", "[CLEAR]a", "[Clear]a", "[#ffffff80]a[#ffffffff]b", "[#ffffff]a", "[white]a[clear]b", "[[clear]a", "[white", "[a]b]c", "[red]a]clear]", "[nothing]a", "[ff00ff00]x", "[ffff]x", "\ta\n\tb\n", "\u00e9".repeat(30), "\u20ac".repeat(20), "\ud83d\ude00".repeat(12), "a" + "\ud83d\ude00".repeat(12), "abc" + "\u20ac".repeat(20), "ab" + "\ud83d\ude00".repeat(12), "\u0131", "[cl\u0117ar]x", "x".repeat(39) + "\ud83d\ude00", "x".repeat(40) + "y",
            // as many bytes as fit, and what is over
            "x".repeat(38) + "\u007f\u007fyz", "x".repeat(38) + "\u0080yz", "x".repeat(38) + "\u07ffyz", "x".repeat(37) + "\u0800yz", "x".repeat(37) + "\uffffyz", "x".repeat(36) + "\ud800\udc00yz", "x".repeat(36) + "\udbff\udfffyz"));
        Random random = new Random(7);
        String[] parts = {"[", "[", "]", "]", "clear", "red", "#ff00ff00", "#00ff0080", "#12", "a", "\u00e9", "\u20ac", "\ud83d\ude00", " ", "\t", "scarlet", "WHITE"};
        for(int i = 0; i < 300; i++){
            StringBuilder b = new StringBuilder();
            for(int k = random.nextInt(12); k >= 0; k--) b.append(pick(random, parts));
            all.add(b.toString());
        }
        for(String name : all) names.add(row(name, first.fixName(name)));

        Vars.state.rules.pvp = true;
        for(int i = 0; i < 60; i++){
            Groups.clear();
            Vars.state.teams = new Teams();
            Vars.state.rules.waveTeam = Team.get(random.nextInt(5));
            Vars.state.rules.waves = random.nextBoolean();
            Mathf.rand.setSeed(i);
            List<Object> teams = new ArrayList<>(), on = new ArrayList<>();
            for(int id = 0; id < 5; id++){
                Team team = Team.get(id);
                team.rules().protectCores = random.nextInt(6) > 0;
                if(random.nextInt(3) == 0) continue;
                boolean core = random.nextInt(5) > 0;
                if(core) team.data().cores.add((mindustry.world.blocks.storage.CoreBlock.CoreBuild)null);
                Vars.state.teams.getActive().add(team.data());
                teams.add(row(id, core, team.rules().protectCores));
            }
            for(int k = random.nextInt(7); k > 0; k--){
                Player player = Player.create();
                player.team(Team.get(random.nextInt(5)));
                on.add(player.team().id);
                player.add();
            }
            Vars.state.set(GameState.State.playing);
            Team team = first.assignTeam(Player.create());
            assign.add(row(i, Vars.state.rules.waveTeam.id, Vars.state.rules.waves, teams, on, team == null ? -1 : team.id, first.isWaitingForPlayers()));
        }
        Vars.state = new GameState();

        var bytes = new java.io.ByteArrayOutputStream();
        HexFormat hex = HexFormat.of();
        List<Object> io = new ArrayList<>(), contents = new ArrayList<>();
        Seq<mindustry.mod.data.DataAsset> assets = new Seq<>();
        for(String text : new String[]{"one", "2", "a third asset"}){
            byte[] content = text.getBytes(StandardCharsets.UTF_8);
            contents.add(hex.formatHex(content));
            var asset = new mindustry.mod.data.BundleAsset();
            asset.setHash(Vars.assetCache.add(content));
            assets.add(asset);
        }
        io.add(contents);
        NetworkIO.writeRequiredAssets(bytes, assets);
        io.add(hex.formatHex(bytes.toByteArray()));
        bytes.reset();
        NetworkIO.writeAssets(bytes, assets);
        io.add(hex.formatHex(bytes.toByteArray()));
        bytes.reset();
        NetworkIO.packTexture(bytes, "a \u00e9 texture", new byte[]{1, 2, -3});
        io.add(hex.formatHex(bytes.toByteArray()));

        for(int r = 0; r < SERVERS.length; r++){
            Core.settings.clear();
            Groups.clear();
            connections.clear();
            everyone.clear();
            Vars.player = null;
            Reflect.set(mindustry.entities.EntityGroup.class, null, "lastId", 0);
            // the world is the saves' to write
            Vars.netServer = new NetServer(){
                @Override
                public void sendWorldData(Player player){
                    player.con.sendStream(new WorldStream(), null);
                }
            };
            for(Object[] setting : SERVERS[r]) if(setting[0].equals("playerLimit")) Vars.netServer.admins.setPlayerLimit((Integer)setting[1]);
            else Config.all.find(c -> c.name.equals(setting[0])).set(setting[1]);
            Random rand = new Random(500 + r);
            List<Connection> clients = new ArrayList<>();
            List<Object> steps = new ArrayList<>();
            last = Time.millis();
            long waited = 0;
            // a client who joins without trouble, in runs about votes
            NetServer.voteCooldown = r < 4 ? 0 : 300;
            addresses = r == 3 ? 6 : 40;
            Deque<String> coming = new ArrayDeque<>();
            int come = 0;
            for(int i = 0; i < (r < 4 ? 1200 : 500); i++){
                String op = !coming.isEmpty() ? coming.remove() : r >= 4 && i < 6 * 3 ? "come" : i < 18 ? new String[]{"connect", "join", "confirm"}[i % 3] : pick(rand, r >= 4 ? VOTING_OPS : SERVER_OPS);
                if(op.equals("come")){
                    op = "connect";
                    coming.addAll(List.of("join", "confirm"));
                    come++;
                }
                Object[] arguments = r < 4 || !List.of("connect", "join", "confirm").contains(op) ? serverArguments(op, rand, clients) : switch(op){
                    case "connect" -> row("10.0.1." + come);
                    case "join" -> row(clients.size() - 1, 160, "official", (come % 3 == 0 ? "[sky]Ed" : "Jo") + come, "uuid" + come, "usid" + come, come * 1000000, false, "", "en");
                    default -> row(clients.size() - 1);
                };
                // the votes' cooldown reads a clock of its own, which must not run out here
                if(r >= 4 && op.equals("wait") && (waited += (Integer)arguments[0]) >= 290000) arguments[0] = 0;
                happened.clear();
                pass(op.equals("wait") ? (Integer)arguments[0] : 0);
                serve(op, arguments, clients);
                // then the net says that those the server closed are gone
                for(Connection con : clients){
                    if(!con.closed || !connections.remove(con)) continue;
                    Disconnect packet = new Disconnect();
                    packet.reason = "closed";
                    Vars.net.handleServerReceived(con, packet);
                }
                List<Object> step = new ArrayList<>(Arrays.asList(row(op, arguments, gathered())));
                if(i % 20 == 19) step.add(present());
                steps.add(step);
            }
            runs.add(row(SERVERS[r], steps));
        }
        return "{\n\"names\": " + json(names) + ",\n\"commands\": " + json(commands) + ",\n\"assign\": " + json(assign) + ",\n\"io\": " + json(io) + ",\n\"runs\": [\n" + String.join(",\n", runs.stream().map(run -> "[" + json(((Object[])run)[0]) + ", [\n" + String.join(",\n", ((List<?>)((Object[])run)[1]).stream().map(VectorsNet::json).toList()) + "\n]]").toList()) + "\n]\n}\n";
    }
}

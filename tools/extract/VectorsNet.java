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
// net-calls.json is what upstream's annotation processor made of every @Remote method, for tools/calls: calls() says how.
package rodustry;

import arc.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.core.*;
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
                    b.append(" ").append(f.getName()).append("=").append(value instanceof Enum<?> e ? e.name() : value.toString());
                }
                happened.add(b.toString());
            }catch(ReflectiveOperationException e){
                throw new RuntimeException(e);
            }
        }

        @Override
        public void close(){
            happened.add(uuid + " closes");
        }
    }

    static long last;

    static long moved(long time, long by){
        return time == 0 ? 0 : time + by;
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

    static String admin() throws Throwable{
        String[] result = {null};
        Throwable[] error = {null};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new arc.files.Fi(Files.createTempDirectory("rodustry-net").toFile()));
                    Vars.headless = true;
                    List<NetConnection> connections = new ArrayList<>();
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
                    result[0] = administration();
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
}

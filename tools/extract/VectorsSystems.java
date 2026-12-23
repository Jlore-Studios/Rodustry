// Rodustry: original file (GPL-3.0).
// The systems lane's test vectors (docs/LANES.md): what upstream's logic package gives for fixed inputs, from a
// headless game, written to RODUSTRY_OUT/vectors/logic.json. tests/core/logic/Logic.spec.luau checks the port against
// them. tools/extract/run.sh runs this with Vectors.java.
//
// A number is its double's bits, 16 hex digits, NaN always as Java's one NaN. A variable's value is that, or "=" and what
// print shows for an object.
package rodustry;

import arc.*;
import arc.graphics.*;
import arc.math.*;
import arc.struct.*;
import arc.util.*;
import mindustry.*;
import mindustry.content.*;
import mindustry.core.*;
import mindustry.ctype.*;
import mindustry.game.*;
import mindustry.gen.Building;
import mindustry.gen.WeatherState;
import mindustry.logic.*;
import mindustry.logic.LExecutor.*;
import mindustry.type.*;
import mindustry.world.*;
import org.junit.jupiter.api.*;

import java.nio.charset.*;
import java.nio.file.*;
import java.util.*;

public class VectorsSystems{
    @Test
    public void write() throws Exception{
        String out = System.getenv("RODUSTRY_OUT");
        if(out == null) throw new IllegalStateException("set RODUSTRY_OUT to the output folder");
        java.nio.file.Path dir = Paths.get(out, "vectors");
        java.nio.file.Files.createDirectories(dir);
        // Both in one boot, before its application's loop starts: a running loop sets Time.delta from its own thread.
        boot(() -> {
            java.nio.file.Files.write(dir.resolve("logic.json"), logic().getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("logicweather.json"), weather().getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("logicblocks.json"), blocks().getBytes(StandardCharsets.UTF_8));
            return "";
        });
    }

    interface Job{
        String run() throws Exception;
    }

    /** Runs the job in a headless game with its content loaded, as Vectors.build() does. */
    static String boot(Job job) throws Exception{
        String[] result = {null};
        Throwable[] error = {null};
        boolean[] done = {false};
        ApplicationCore core = new ApplicationCore(){
            @Override
            public void setup(){
                try{
                    Core.settings.setDataDirectory(new arc.files.Fi(
                        java.nio.file.Files.createTempDirectory("rodustry-vectors").toFile()));
                    Vars.headless = true;
                    Vars.net = new mindustry.net.Net(null);
                    Vars.tree = new FileTree();
                    Vars.init();
                    Vars.world = new World();
                    Vars.content.createBaseContent();
                    add(Vars.logic = new Logic());
                    add(Vars.netServer = new NetServer());
                    Vars.content.init();
                    result[0] = job.run();
                }catch(Throwable t){
                    error[0] = t;
                }
                done[0] = true;
            }
        };
        new arc.backend.headless.HeadlessApplication(core, t -> error[0] = t);
        while(!done[0] && error[0] == null) Thread.sleep(10);
        if(error[0] != null) throw new Exception(error[0]);
        return result[0];
    }

    static String quote(String s){
        StringBuilder out = new StringBuilder("\"");
        for(int i = 0; i < s.length(); i++){
            char c = s.charAt(i);
            if(c == '"' || c == '\\') out.append('\\').append(c);
            else if(c < 32 || c > 126) out.append(String.format("\\u%04x", (int)c));
            else out.append(c);
        }
        return out.append('"').toString();
    }

    static String bits(double d){
        return String.format("%016x", Double.doubleToLongBits(d));
    }

    static String value(LVar v){
        return v.isobj ? "=" + PrintI.toString(v.objval) : bits(v.numval);
    }

    static final double[] NUMBERS = {0, -0.0, 1, -1, 2, 3, -3, 0.5, -2.5, 1e-7, 7.25, 63, 255, -256, 100.75, 1e10,
        -4294967297.0, 9007199254740993.0, 1e19, -1e300};

    static LVar num(double d){
        LVar v = new LVar("v");
        v.numval = d;
        return v;
    }

    static LVar obj(Object o){
        LVar v = new LVar("v");
        v.isobj = true;
        v.objval = o;
        return v;
    }

    static String list(Iterable<String> items){
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(String s : items) out.add(s);
        return out.toString();
    }

    static String ops(){
        java.util.List<String> out = new ArrayList<>();
        LVar[] operands = new LVar[NUMBERS.length + 5];
        for(int i = 0; i < NUMBERS.length; i++) operands[i] = num(NUMBERS[i]);
        operands[NUMBERS.length] = obj(null);
        operands[NUMBERS.length + 1] = obj("text");
        operands[NUMBERS.length + 2] = obj(new String("text"));
        operands[NUMBERS.length + 3] = obj(Items.copper);
        operands[NUMBERS.length + 4] = obj(Team.crux);
        GlobalVars.rand.setSeed(1234);
        StringJoiner reads = new StringJoiner(" ", "\"", "\"");
        for(LVar a : operands){
            reads.add(bits(a.num())).add(bits(a.numOrNan())).add(bits(a.numf())).add(bits(a.numfOrNan()))
                .add("" + a.numi()).add("" + a.bool());
        }
        out.add("{\"reads\": " + reads + "}");
        for(LogicOp op : LogicOp.all){
            StringJoiner values = new StringJoiner(" ", "\"", "\"");
            for(LVar a : operands){
                for(LVar b : op.unary ? new LVar[]{operands[0]} : operands){
                    LVar dest = new LVar("d");
                    new OpI(op, a, b, dest).run(null);
                    values.add(value(dest));
                }
            }
            out.add("{\"op\": " + quote(op.name()) + ", \"out\": " + values + "}");
        }
        for(ConditionOp op : ConditionOp.all){
            StringBuilder values = new StringBuilder();
            for(LVar a : operands) for(LVar b : operands) values.append(op.test(a, b) ? '1' : '0');
            out.add("{\"condition\": " + quote(op.name()) + ", \"out\": " + quote(values.toString()) + "}");
        }
        return list(out);
    }

    /** A world 12 by 9: floors in a check, a column of ore, a row of walls. */
    static void world(){
        Vars.world.loadGenerator(12, 9, tiles -> {
            for(int x = 0; x < 12; x++){
                for(int y = 0; y < 9; y++){
                    tiles.set(x, y, new Tile(x, y, (x + y) % 2 == 0 ? Blocks.stone : Blocks.sand,
                        x == 3 ? Blocks.oreCopper : Blocks.air, y == 4 ? Blocks.stoneWall : Blocks.air));
                }
            }
        });
    }

    /** Every tile's floor, overlay and block, for a program that has a world of its own. */
    static String tiles(String code){
        StringJoiner out = new StringJoiner(" ", "\"", "\"");
        if(code.contains("block")){
            for(Tile tile : Vars.world.tiles) out.add(tile.floor().name + "," + tile.overlay().name + "," + tile.block().name);
        }
        return out.toString();
    }

    static String rules(){
        Rules r = Vars.state.rules;
        StringJoiner out = new StringJoiner(" ", "\"", "\"");
        {
            Rules.TeamRule t = r.teams.get(Team.crux);
            for(double d : new double[]{Vars.state.wave, Vars.state.wavetime, r.waveSpacing, r.enemyCoreBuildRadius,
                r.dropZoneRadius, r.unitCap, r.musicVolume, r.solarMultiplier, r.dragMultiplier, r.limitX, r.limitY,
                r.limitWidth, r.limitHeight, r.ambientLight.toDoubleBits(), t.buildSpeedMultiplier,
                t.unitHealthMultiplier, t.unitBuildSpeedMultiplier, t.unitMineSpeedMultiplier, t.unitCostMultiplier,
                t.unitDamageMultiplier, t.blockHealthMultiplier, t.blockDamageMultiplier, t.rtsMinWeight,
                t.rtsMinSquad}) out.add(bits(d));
        }
        for(boolean b : new boolean[]{r.waveTimer, r.waves, r.waveSending, r.attackMode, r.lighting, r.canGameOver,
            r.pauseDisabled, r.unitLight, r.limitMapArea, r.bannedBlocks.contains(Blocks.router),
            r.bannedUnits.contains(UnitTypes.dagger), r.objectiveFlags.contains("flag")}) out.add(b ? "1" : "0");
        return out.toString();
    }

    /** The program, run for some steps in a fresh game state, and all it left. */
    static String program(String code, boolean privileged, int steps){
        Vars.state = new GameState();
        if(code.contains("block")) world();
        Vars.state.tick = 12345.5;
        Vars.state.wavetime = 100;
        Vars.logicVars.update();
        GlobalVars.rand.setSeed(99);
        // Drawing does nothing headless.
        String head = "{\"code\": " + quote(code) + ", \"privileged\": " + privileged + ", \"steps\": " + steps;
        LExecutor exec = new LExecutor();
        exec.privileged = privileged;
        try{
            exec.load(LAssembler.assemble(code, privileged));
        }catch(RuntimeException e){
            return head + ", \"error\": " + quote(String.valueOf(e.getMessage())) + "}";
        }
        int yields = 0;
        for(int i = 0; i < steps && exec.instructions.length > 0; i++){
            boolean draw = exec.counter.numval >= 0 && exec.counter.numval < exec.instructions.length
                && exec.instructions[(int)exec.counter.numval] instanceof DrawI;
            Vars.headless = !draw;
            exec.runOnce();
            Vars.headless = true;
            if(exec.yield) yields++;
            exec.yield = false;
        }
        StringJoiner vars = new StringJoiner(", ", "[", "]");
        for(LVar v : exec.vars) vars.add(quote(v.name) + ", " + quote(value(v)));
        StringJoiner graphics = new StringJoiner(" ", "\"", "\"");
        for(int i = 0; i < exec.graphicsBuffer.size; i++) graphics.add(String.format("%016x", exec.graphicsBuffer.items[i]));
        return head + ", \"instructions\": " + exec.instructions.length + ", \"yields\": " + yields + ", \"stop\": "
            + exec.stop + ", \"text\": " + quote(exec.textBuffer.toString()) + ", \"graphics\": " + graphics
            + ", \"tiles\": " + tiles(code) + ", \"rules\": " + rules() + ", \"mission\": " + quote(String.valueOf(Vars.state.rules.mission))
            + ", \"vars\": " + vars + "}";
    }

    static final String[] PROGRAMS = {
        "set a 5\nset b a\nset c \"x\"\nset d c\nset @pi 4\nset e @pi\nset f @e\nset g null\nset h true\nset @unit 3",
        "loop:\nop add i i 1\njump loop lessThan i 10\nprint i\nstop",
        "print \"a\"\nprint 1\nprint 1.5\nprint -0\nprint 1e18\nprint 9223372036854775807\nprint 1e20\nprint 0.000001\nprint null\nprint @copper\nprint @router\nprint @dagger\nprint @sharded\nprint @health\nprint @overdrive\nprint @status-burning\nprint 3.00000999\nprint 3.0001\nstop",
        "print \"{0} {1} {9} {a} {\"\nformat \"zero\"\nformat 1\nformat 2.5\nformat 3\nstop",
        "print \"{0}{0}\"\nformat \"{1}{0}\"\nformat @copper\nstop",
        "loop:\nprint \"0123456789abcdefghijklmnopqrstuvwxyz\"\njump loop always",
        "loop:\nprint \"{0}\"\nformat \"0123456789abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz\"\nop add i i 1\njump loop lessThan i 40",
        "printchar 65\nprintchar 8364.9\nprintchar -1\nprintchar 65601\nprintchar 1e30\nprintchar @copper\nprintchar \"x\"\nprintchar null\nstop",
        "read a \"h\\u20acllo\" 1\nread b \"hello\" 5\nread c \"hello\" -1\nread d null 0\nread e @copper 0\nwrite 5 \"x\" 0\nwrite 5 cell1 0\nread f \"hello\" 4.9\nstop",
        "sensor a @copper @color\nsensor b @copper @id\nsensor c @copper @name\nsensor d @copper @health\nsensor e null @dead\nsensor f null @health\nsensor g \"hello\" @size\nsensor h \"h\\u20ac\" @bufferSize\nsensor i @router @copper\nsensor j @router @lead\nsensor k @router @water\nsensor l @sharded @name\nsensor m @sharded @id\nsensor n @sharded @color\nsensor o @dagger @copper\nsensor p @status-burning @name\nsensor q \"hello\" @health\nsensor r @dagger @speed\nsensor s @router 5\nstop",
        "lookup block a 0\nlookup block b 100\nlookup unit c 0\nlookup item d 3\nlookup liquid e 1\nlookup team f 2\nlookup team g 256\nlookup team h -1\nlookup item i 9999\nlookup item j -1\nlookup item k null\nstop",
        "packcolor a 1 0.5 0.25 1\npackcolor b 2 -1 0 0.999\nunpackcolor r g b2 a2 %ff8000c0\nunpackcolor r1 g1 b1 a1 %[red]\nunpackcolor r2 g2 b22 a22 5\npackcolor c 0 0 0 0\nstop",
        "select a equal 1 1 \"yes\" \"no\"\nselect b notEqual 1 1 \"yes\" \"no\"\nselect c strictEqual null 0 1 2\nselect d equal null 0 1 2\nselect @pi equal 1 1 5 6\nselect e always x y 1 2\nselect f lessThan \"a\" 5 1 2\nstop",
        "wait 0.05\nset a 1\nwait 0\nset b 2\nwait -5\nset c 3\nwait null\nset d 4\nend\nset e 5",
        "set a 1\nstop\nset b 2",
        "end\nset b 2",
        "set @counter 3\nset a 1\nset b 2\nset c 3\nset d 4\nstop",
        "op add @counter @counter 1.5\nset a 1\nset b 2\nset c 3\nstop",
        "set @counter -5\nset a 1",
        "set @counter null\nset a 1\nstop",
        "set @counter \"x\"\nset a 1\nstop",
        "set t @time\nset k @tick\nset s @second\nset m @minute\nset w @waveNumber\nset wt @waveTime\nset x @mapw\nset y @maph\nset sv @server\nset cl @client\nset cn @clientName\nset ct @clientTeam\nset l @links\nset i @ipt\nset th @this\nset tx @thisx\nset bc @blockCount\nset uc @unitCount\nset cp @ctrlProcessor\nset cr @colorRed\nset tl @topLeft\nset wa @wait\nstop",
        "draw clear 1 2 3 0 0 0\ndraw color 255 128 64 0 0 0\ndraw col %ff8040c0 0 0 0 0 0\ndraw stroke 5 0 0 0 0 0\ndraw line 1 2 -3 4 0 0\ndraw rect -600 1000 511 512 1023 1024\ndraw lineRect 1.9 -1.9 1e10 -1e10 0 0\ndraw poly 1 2 3 4 5 6\ndraw linePoly 1 2 3 4 5 6\ndraw triangle 1 2 3 4 5 6\ndraw image 10 20 @router 32 45 0\ndraw image 10 20 @copper 32 45 0\ndraw image 10 20 null 32 45 0\ndraw image 10 20 @dagger 32 45 0\ndraw translate 5 -5 0 0 0 0\ndraw scale 1.5 -0.33 0 0 0 0\ndraw rotate 0 0 90 0 0 0\ndraw reset 0 0 0 0 0 0\nstop",
        "loop:\ndraw line i 2 3 4 0 0\nop add i i 1\njump loop always",
        "draw line 1 2 3 4 0 0\ndrawflush display1\nprint \"a\"\nprintflush message1\nstop",
        "getlink a 0\ngetlink b -1\ngetlink c 5\ncontrol enabled block1 0 0 0 0\nradar enemy any any distance turret1 1 r\nsetrate 10\nsync a\nclientdata \"c\" 5 1\nstop",
        "ubind @dagger\nset a @unit\nubind null\nubind @copper\nucontrol move 1 2 3 4 5\nucontrol within 1 2 3 d 5\nulocate ore core true @copper x y found build\nuradar enemy any any distance 0 1 r\nstop",
        "fetch unit a @sharded 0 @dagger\nfetch unitCount b @sharded 0 @dagger\nfetch unitCount c @sharded 0 null\nfetch core g @sharded 0 null\nfetch coreCount h @sharded 0 null\nfetch player i @sharded 0 null\nfetch playerCount j @sharded 0 null\nfetch coreCount k null 0 null\nfetch coreCount l 300 0 null\nstop",
        "fetch build d @sharded 0 @router\nfetch buildCount e @sharded 0 @router\nfetch buildCount f 1 0 null\nfetch build m @sharded -1 null\nstop",
        "getblock floor a 1 1\ngetblock floor b 1 2\ngetblock ore c 3 1\ngetblock ore d 4 1\ngetblock block e 2 4\ngetblock block f 2 3\ngetblock building g 2 4\ngetblock block h -1 0\ngetblock block i 0.5 3.5\ngetblock block j 100 3\ngetblock floor k 1.4 1.6\nsetblock block null 1 1 @sharded 0\nsetblock block @router 100 1 @sharded 0\nsetblock floor @router 1 1 @sharded 0\nsetblock ore @router 1 1 @sharded 0\nsetblock block @stone 1 1 @sharded 0\nsetblock floor @stone 1 1 @sharded 0\nsetblock ore @ore-copper 3 1 @sharded 0\nstop",
        "setblock floor @grass 1 1 @sharded 0\nsetblock ore @ore-lead 3 1 @sharded 0\nsetblock ore @air 3 2 @sharded 0\nsetblock block @stone-wall 5 5 @sharded 0\nsetblock block @boulder 6 6 null 0\nsetblock block @air 2 4 @sharded 1\nsetblock floor @grass 4 4 @sharded 0\nsetblock ore @ore-lead 5 4 @sharded 0\nsetblock floor @ore-lead 7 7 @sharded 0\nsetblock ore @grass 7 7 @sharded 0\nsetblock floor @air 7 8 @sharded 0\nsetblock floor @copper 8 8 @sharded 0\nsetblock block @boulder 7.9 8.9 @sharded 5\nstop",
        "setrule waveTimer 0 0 0 0 0\nsetrule wave 12.7 0 0 0 0\nsetrule currentWaveTime 3.3 0 0 0 0\nsetrule waves 1 0 0 0 0\nsetrule waveSending 0 0 0 0 0\nsetrule attackMode 1 0 0 0 0\nsetrule waveSpacing 10.1 0 0 0 0\nsetrule enemyCoreBuildRadius 33.3 0 0 0 0\nsetrule dropZoneRadius 5.7 0 0 0 0\nsetrule unitCap -5 0 0 0 0\nsetrule lighting 1 0 0 0 0\nsetrule canGameOver 0 0 0 0 0\nsetrule pauseDisabled 1 0 0 0 0\nsetrule musicVolume 1.5 0 0 0 0\nsetrule ambientLight %11223344 0 0 0 0\nsetrule unitLight 0 0 0 0 0\nsetrule solarMultiplier -2 0 0 0 0\nsetrule dragMultiplier 0.3 0 0 0 0\nstop",
        "setrule wave -3 0 0 0 0\nsetrule currentWaveTime -3 0 0 0 0\nsetrule unitCap 24 0 0 0 0\nsetrule ban @router 0 0 0 0\nsetrule ban @dagger 0 0 0 0\nsetrule ban @copper 0 0 0 0\nstop",
        "setrule ban @router 0 0 0 0\nsetrule ban @dagger 0 0 0 0\nsetrule unban @router 0 0 0 0\nsetrule unban @dagger 0 0 0 0\nstop",
        "setrule buildSpeed 60 @crux 0 0 0\nsetrule unitHealth 0 @crux 0 0 0\nsetrule unitBuildSpeed -1 @crux 0 0 0\nsetrule unitMineSpeed 1.1 @crux 0 0 0\nsetrule unitCost -1 @crux 0 0 0\nsetrule unitDamage 2.2 @crux 0 0 0\nsetrule blockHealth 0.0001 @crux 0 0 0\nsetrule blockDamage 3.3 @crux 0 0 0\nsetrule rtsMinWeight -4.4 @crux 0 0 0\nsetrule rtsMinSquad 5.9 @crux 0 0 0\nsetrule unitCost 9 null 0 0 0\nstop",
        "setrule buildSpeed 0.5 @crux 0 0 0\nsetrule unitHealth 0.5 @crux 0 0 0\nsetrule unitBuildSpeed 0.5 @crux 0 0 0\nsetrule unitMineSpeed 0.5 @crux 0 0 0\nsetrule unitCost 0.5 @crux 0 0 0\nsetrule unitDamage 0.5 @crux 0 0 0\nsetrule blockHealth 0.5 @crux 0 0 0\nsetrule blockDamage 0.5 @crux 0 0 0\nsetrule rtsMinWeight 0.5 @crux 0 0 0\nsetrule rtsMinSquad 0.5 @crux 0 0 0\nstop",
        "setrule buildSpeed -1 @crux 0 0 0\nsetrule unitHealth -1 @crux 0 0 0\nsetrule unitBuildSpeed -1 @crux 0 0 0\nsetrule unitMineSpeed -1 @crux 0 0 0\nsetrule unitCost -1 @crux 0 0 0\nsetrule unitDamage -1 @crux 0 0 0\nsetrule blockHealth -1 @crux 0 0 0\nsetrule blockDamage -1 @crux 0 0 0\nsetrule rtsMinWeight -1 @crux 0 0 0\nsetrule rtsMinSquad -1 @crux 0 0 0\nstop",
        "setrule buildSpeed 1000 @crux 0 0 0\nsetrule unitHealth 1000 @crux 0 0 0\nsetrule unitBuildSpeed 1000 @crux 0 0 0\nsetrule unitMineSpeed 1000 @crux 0 0 0\nsetrule unitCost 1000 @crux 0 0 0\nsetrule unitDamage 1000 @crux 0 0 0\nsetrule blockHealth 1000 @crux 0 0 0\nsetrule blockDamage 1000 @crux 0 0 0\nsetrule rtsMinWeight 1000 @crux 0 0 0\nsetrule rtsMinSquad 1000 @crux 0 0 0\nstop",
        "setrule buildSpeed 0 2 0 0 0\nsetrule unitBuildSpeed 60 2 0 0 0\nstop",
        "setrule mapArea 0 2 3 5 4\nstop",
        "setrule mapArea 0 2 3 5 4\nsetrule mapArea 0 2 1 6 6\nstop",
        "setrule mapArea 0 2 3 5 4\nsetrule mapArea 0 2 3 5 5\nstop",
        "setrule mapArea 0 -2 -3 500 400\nstop",
        "setrule mapArea 0 2 3 5 4\nsetrule mapArea 0 0 0 500 500\nstop",
        "setrule mapArea 0 2 3 5 4\nsetrule mapArea 0 1 1 6 6\nsetrule mapArea 0 1 1 6 6\nstop",
        "setflag \"flag\" 1\ngetflag a \"flag\"\ngetflag b \"other\"\ngetflag c 5\nsetflag \"other\" 0\nsetflag 5 1\nstop",
        "setflag \"flag\" 1\nsetflag \"flag\" 0\ngetflag a \"flag\"\nstop",
        "print \"Mission :warning: go :nothing: a:b :ok:\"\nmessage mission 3 s\nprint \"left\"\nstop",
        "print \"none:\"\nmessage mission 3 @wait\nstop",
        "print \"gone\"\nmessage announce 3 s\neffect explosion 1 2 3 %ffaaff\nplaysound 0 @sfx-pew 1 1 0 0 0 0\nplaymusic \"x\" 0\ncutscene pan 1 2 3 0\nstop",
        "spawn null 1 2 90 @sharded r\nstatus false wet unit 10\nstatus true burning null 10\nweathersense w @copper\nweatherset null 1\nspawnbullet b null 0 1 2 3 @sharded null 1 1 1 0 0\nspawnbullet b @dagger 99 1 2 3 @sharded null 1 1 1 0 0\nspawnbullet b @duo @lead 1 2 3 @sharded null 1 1 1 0 0\nsetprop @health null 5\nsetprop @health @copper 5\nexplosion @crux 1 2 3 -5 1 1 0 1\nlocaleprint 5\nstop",
        "query rect unit 1 2 3 4 null\nset a @queries\nsensor b @queries @size\nread c @queries 0\nread d @queries -1\nstop",
        "query circle building 1 2 3 4 @sharded\nsensor b @queries @size\nquery rect bullet 1 2 3 4 null\nstop",
        "op rand a 10\nop rand b 1\nop rand c -5\nstop",
        "set x \"unclosed\nset y 1",
        "jump nowhere always",
        "a:\na:\nset x 1",
        "set a \"b\"c",
        "print a b c d e f g h i j k l m n o p q r",
        "set a \"\\u12\"",
        "set a\"b\" 5",
        "set a b\"c\"",
        "set a b#c\nset b 1;set c 2",
        "print a b c d e f g h i j k l m n o\nstop",
        "print a b c d e f g h i j k l m n o p\nstop",
        "configure x\ncontrol configure block1 @configure 0 0 0\nset a @configure\nstop",
        "op atan2 a 1 2\nop dst b 3 4\nstop",
        "",
        "# only a comment\n; ;\n   \t",
        "set a 1 ; set b 2 # c\nset c 3; #x\n\tset d 4\nstop",
        "jump 2 always\nset a 1\nset b 2\nstop",
        "jump -1 always\nset a 1\njump 99 always\nset b 2",
        "jump end always\nset a 1\nend:\nstop",
        "set x 0x10\nset y -0b101\nset z %ff0000\nset w 0xFFFFFFFFFFFFFFFF\nset v 1e400\nset u -.5e-3\nset t 1f\nset s 5.\nset r +7\nset q --7\nset p .\nstop",
    };

    static final String[] TOKENS = {"a", "b", "c", "d", "0", "1", "-1", "2.5", "1e9", "0xff", "%ff00ff", "null", "true", "\"str\"",
        "\"{0}{2}\"", "\"\\n\\\"\"", "@copper", "@router", "@sharded", "@pi", "@counter2", "@topLeft", "@size", "@name", "@id", "@color"};
    static final String[] EXACT = {"add", "sub", "mul", "div", "idiv", "mod", "emod", "equal", "notEqual", "land", "lessThan",
        "lessThanEq", "greaterThan", "greaterThanEq", "strictEqual", "shl", "shr", "ushr", "or", "and", "xor", "not", "max",
        "min", "angle", "angleDiff", "len", "noise", "abs", "sign", "floor", "ceil", "round", "sqrt", "rand"};

    /** A program of random instructions that need nothing but the executor. */
    static String randomProgram(Rand r, int lines){
        StringBuilder out = new StringBuilder();
        for(int i = 0; i < lines; i++){
            String kind = pick(r, "set", "op", "op", "op", "select", "jump", "print", "format", "printchar", "packcolor",
                "unpackcolor", "read", "sensor", "lookup", "draw");
            out.append(kind);
            int args = 5;
            switch(kind){
                case "op" -> out.append(' ').append(pick(r, EXACT)).append(' ').append(pick(r, "a", "b", "c", "d"));
                case "select" -> out.append(' ').append(pick(r, "a", "b", "c", "d")).append(' ').append(ConditionOp.all[r.random(ConditionOp.all.length - 1)].name());
                case "jump" -> out.append(' ').append(r.random(lines)).append(' ').append(ConditionOp.all[r.random(ConditionOp.all.length - 1)].name());
                case "lookup" -> out.append(' ').append(pick(r, "block", "unit", "item", "liquid", "team")).append(' ').append(pick(r, "a", "b", "c", "d"));
                case "draw" -> out.append(' ').append(pick(r, "clear", "color", "col", "line", "rect", "image", "scale", "rotate"));
                default -> out.append(' ').append(pick(r, "a", "b", "c", "d"));
            }
            for(int j = 0; j < args; j++) out.append(' ').append(pick(r, TOKENS));
            out.append('\n');
        }
        return out.toString();
    }

    static String pick(Rand r, String... from){
        return from[r.random(from.length - 1)];
    }

    static String parse(String text, boolean privileged){
        String head = "{\"text\": " + quote(text) + ", \"privileged\": " + privileged;
        try{
            return head + ", \"out\": " + quote(LAssembler.write(LAssembler.read(text, privileged))) + "}";
        }catch(RuntimeException e){
            return head + ", \"error\": " + quote(String.valueOf(e.getMessage())) + "}";
        }
    }

    /** Text the parser reads: every statement at each length, then random lines of good and bad tokens. */
    static String parses(){
        java.util.List<String> out = new ArrayList<>();
        StringBuilder all = new StringBuilder();
        for(var prov : mindustry.gen.LogicIO.allStatements){
            StringBuilder text = new StringBuilder();
            prov.get().write(text);
            all.append(text).append('\n');
            String[] parts = text.toString().split(" ");
            StringBuilder cut = new StringBuilder();
            for(String part : parts){
                cut.append(cut.length() == 0 ? "" : " ").append(part);
                if(parts[0].equals("op") && cut.toString().equals("op")) continue;
                out.add(parse(cut + "\n", true));
            }
            out.add(parse(text + "\n", false));
        }
        String[] lines = all.toString().split("\n");
        Rand r = new Rand(77);
        for(int i = 0; i < 150; i++){
            StringBuilder text = new StringBuilder();
            for(int j = 0; j < 8; j++){
                String[] parts = pick(r, lines).split(" ");
                for(int k = 0; k < parts.length; k++){
                    if(k > 0 && r.chance(0.3f)) parts[k] = pick(r, r.chance(0.5f) ? TOKENS : pick(r, lines).split(" "));
                    text.append(parts[k]).append(pick(r, " ", " ", " ", " ", " ", "  ", "\t"));
                }
                text.append(pick(r, "\n", "\n", "\n", "\r\n", ";", "# c\n"));
                if(r.chance(0.05f)) text.append(pick(r, "x:\n", "\"", "jump x always\n", "\"\\u00e9\"", "bad stuff\n"));
            }
            out.add(parse(text.toString(), r.chance(0.7f)));
        }
        return list(out);
    }

    static String globals() throws Exception{
        var field = GlobalVars.class.getDeclaredField("vars");
        field.setAccessible(true);
        @SuppressWarnings("unchecked")
        ObjectMap<String, LVar> vars = (ObjectMap<String, LVar>)field.get(Vars.logicVars);
        java.util.List<String> names = new ArrayList<>();
        for(String name : vars.keys()) names.add(name);
        Collections.sort(names);
        java.util.List<String> out = new ArrayList<>();
        for(String name : names){
            LVar v = vars.get(name);
            out.add("[" + quote(name) + ", " + quote(value(v)) + ", " + quote(value(Vars.logicVars.get(name, false))) + "]");
        }
        return list(out);
    }

    static String entries(){
        java.util.List<String> out = new ArrayList<>();
        for(var e : Vars.logicVars.getEntries()) out.add("[" + quote(e.name) + ", " + e.privileged + "]");
        return list(out);
    }

    static String ids(){
        java.util.List<String> out = new ArrayList<>();
        for(ContentType type : GlobalVars.writableLookableContent){
            StringJoiner names = new StringJoiner(" ", "\"", "\"");
            for(int i = 0; i < 600; i++){
                Object found = Vars.logicVars.lookupContent(type, i);
                names.add(found == null ? "-" : ((UnlockableContent)found).name);
            }
            StringJoiner back = new StringJoiner(" ", "\"", "\"");
            for(Content c : Vars.content.getBy(type)) back.add("" + Vars.logicVars.lookupLogicId((UnlockableContent)c));
            out.add("[" + quote(type.name()) + ", " + names + ", " + back + "]");
        }
        return list(out);
    }

    static String sense(){
        java.util.List<String> out = new ArrayList<>();
        Vars.state = new GameState();
        Vars.state.rules.buildCostMultiplier = 1.3f;
        for(ContentType type : GlobalVars.writableLookableContent){
            for(Content c : Vars.content.getBy(type)){
                Senseable s = (Senseable)c;
                StringJoiner values = new StringJoiner(" ", "\"", "\"");
                for(LAccess access : LAccess.all){
                    double d = s.sense(access);
                    if(!Double.isNaN(d)) values.add(access.name() + " " + bits(d));
                }
                for(Item item : Vars.content.items()){
                    double d = s.sense(item);
                    if(d != 0 && !Double.isNaN(d)) values.add(item.name + " " + bits(d));
                }
                out.add("[" + quote(type.name()) + ", " + quote(((UnlockableContent)c).name) + ", " + values + "]");
            }
        }
        return list(out);
    }

    static String logic() throws Exception{
        String sense = sense();
        java.util.List<String> programs = new ArrayList<>();
        for(String code : PROGRAMS){
            programs.add(program(code, true, 60));
        }
        for(String code : PROGRAMS){
            if(!code.contains("query") && code.length() > 0) programs.add(program(code, false, 60));
        }
        programs.add(program(PROGRAMS[5], true, 200));
        programs.add(program(PROGRAMS[6], true, 200));
        programs.add(program(PROGRAMS[23], true, 1200));
        programs.add(program("op add i i 1\n".repeat(1003), true, 60));
        Rand r = new Rand(4242);
        for(int i = 0; i < 150; i++) programs.add(program(randomProgram(r, 25), true, 120));
        return "{\n\"ops\": " + ops() + ",\n\"programs\": " + list(programs) + ",\n\"parse\": " + parses()
            + ",\n\"globals\": " + globals() + ",\n\"entries\": " + entries() + ",\n\"ids\": " + ids()
            + ",\n\"sense\": " + sense + "\n}\n";
    }

    // The buildings of world/blocks/logic: worlds of them, changed a step at a time, with what each step left.

    /** A world of buildings and the steps taken in it, each written with every building's state after it. */
    static final class Site{
        final StringJoiner steps = new StringJoiner(",\n", "[\n", "\n]");
        final java.util.List<Building> builds = new ArrayList<>();
        final String name;

        Site(String name){
            this.name = name;
            Vars.state = new GameState();
            Vars.logicVars.update();
            GlobalVars.rand.setSeed(7);
            Time.delta = 1f;
            Vars.world.loadGenerator(40, 40, tiles -> {
                for(int x = 0; x < 40; x++){
                    for(int y = 0; y < 40; y++) tiles.set(x, y, new Tile(x, y, Blocks.stone, Blocks.air, Blocks.air));
                }
            });
        }

        /** Writes a step: its action's JSON fields, and the state. */
        Site step(String action){
            StringJoiner states = new StringJoiner(", ", "[", "]");
            for(Building b : builds) states.add(quote(state(b)));
            steps.add("{" + action + ", \"after\": " + states + "}");
            return this;
        }

        Building at(int x, int y){
            return Vars.world.build(x, y);
        }

        Site place(String block, int x, int y, int team){
            Tile tile = Vars.world.tile(x, y);
            builds.remove(tile.build);
            tile.setBlock(Vars.content.block(block), Team.all[team], 0);
            tile.build.efficiency = 1f;
            builds.add(tile.build);
            return step("\"do\": \"place\", \"block\": " + quote(block) + ", \"x\": " + x + ", \"y\": " + y + ", \"team\": " + team);
        }

        Site place(String block, int x, int y){
            return place(block, x, y, 1);
        }

        Site remove(int x, int y){
            builds.remove(at(x, y));
            Vars.world.tile(x, y).setAir();
            return step("\"do\": \"remove\", \"x\": " + x + ", \"y\": " + y);
        }

        /** A config, as Block's handler for its class takes it. */
        Site config(int x, int y, Object value){
            Building b = at(x, y);
            @SuppressWarnings("unchecked")
            var handler = (arc.func.Cons2<Building, Object>)(Object)b.block.configurations.get(value.getClass());
            handler.get(b, value);
            String text = value instanceof byte[] bytes ? "\"hex\": " + quote(hex(bytes)) : value instanceof String str ? "\"text\": " + quote(str)
                : value instanceof Character c ? "\"char\": " + (int)c : value instanceof Boolean bool ? "\"bool\": " + bool
                : "\"int\": " + value;
            return step("\"do\": \"config\", \"x\": " + x + ", \"y\": " + y + ", " + text);
        }

        /** Code and relative links, name, x and y each, as a schematic or the editor gives them. */
        Site code(int x, int y, String code, Object... links){
            Seq<mindustry.world.blocks.logic.LogicBlock.LogicLink> all = new Seq<>();
            for(int i = 0; i < links.length; i += 3){
                all.add(new mindustry.world.blocks.logic.LogicBlock.LogicLink((int)links[i + 1], (int)links[i + 2], (String)links[i], true));
            }
            return config(x, y, mindustry.world.blocks.logic.LogicBlock.compress(code, all));
        }

        Site link(int x, int y, int tx, int ty){
            return config(x, y, arc.math.geom.Point2.pack(tx, ty));
        }

        Site tick(int count){
            for(int i = 0; i < count; i++){
                // What an update loop gives a building that uses no power.
                for(Building b : builds) b.efficiency = 1f;
                for(Building b : builds) b.updateTile();
            }
            return step("\"do\": \"tick\", \"count\": " + count);
        }

        Site rule(String name, boolean value) throws Exception{
            Rules.class.getField(name).setBoolean(Vars.state.rules, value);
            return step("\"do\": \"rule\", \"name\": " + quote(name) + ", \"value\": " + value);
        }

        Site team(int x, int y, int team){
            at(x, y).team = Team.all[team];
            return step("\"do\": \"team\", \"x\": " + x + ", \"y\": " + y + ", \"team\": " + team);
        }

        /** What a control instruction of the processor at (bx, by) leaves of a building it disabled. */
        Site disable(int x, int y, int bx, int by){
            at(x, y).enabled = false;
            at(x, y).lastDisabler = at(bx, by);
            return step("\"do\": \"disable\", \"x\": " + x + ", \"y\": " + y + ", \"bx\": " + bx + ", \"by\": " + by);
        }

        /** Reads bytes of an older save into a building. */
        Site old(int x, int y, int revision, arc.func.Cons<arc.util.io.Writes> writer){
            var out = new java.io.ByteArrayOutputStream();
            writer.get(new arc.util.io.Writes(new java.io.DataOutputStream(out)));
            byte[] bytes = out.toByteArray();
            at(x, y).read(new arc.util.io.Reads(new java.io.DataInputStream(new java.io.ByteArrayInputStream(bytes))), (byte)revision);
            at(x, y).afterReadAll();
            return step("\"do\": \"old\", \"x\": " + x + ", \"y\": " + y + ", \"revision\": " + revision + ", \"hex\": " + quote(hex(bytes)));
        }

        /** Saves a building and reads the bytes into a new one in its place. */
        Site reload(int x, int y){
            Building old = at(x, y);
            var out = new java.io.ByteArrayOutputStream();
            old.write(new arc.util.io.Writes(new java.io.DataOutputStream(out)));
            byte[] bytes = out.toByteArray();
            int index = builds.indexOf(old);
            Tile tile = old.tile;
            Team team = old.team;
            tile.setBlock(old.block, team, 0);
            Building fresh = tile.build;
            fresh.efficiency = 1f;
            fresh.read(new arc.util.io.Reads(new java.io.DataInputStream(new java.io.ByteArrayInputStream(bytes))), old.version());
            fresh.afterReadAll();
            builds.set(index, fresh);
            return step("\"do\": \"reload\", \"x\": " + x + ", \"y\": " + y + ", \"hex\": " + quote(hex(bytes)));
        }

        String json(){
            return "{\"name\": " + quote(name) + ", \"steps\": " + steps + "}";
        }
    }

    static String hex(byte[] bytes){
        StringBuilder out = new StringBuilder();
        for(byte b : bytes) out.append(String.format("%02x", b));
        return out.toString();
    }

    /** A variable's value, a building with its place. */
    static String placed(LVar v){
        return v.isobj && v.objval instanceof Building b ? "=" + b.block.name + "@" + b.tileX() + "," + b.tileY() : value(v);
    }

    static final LAccess[] OWN_SENSES = {LAccess.memoryCapacity, LAccess.bufferSize, LAccess.displayWidth,
        LAccess.displayHeight, LAccess.operations};

    /** All a logic building holds that a program or a save can see. */
    static String state(Building b){
        StringBuilder out = new StringBuilder(b.block.name + " enabled=" + b.enabled);
        if(b instanceof mindustry.world.blocks.logic.LogicBlock.LogicBuild l){
            out.append(" code=").append(l.code.hashCode()).append(" accumulator=").append(bits(l.accumulator)).append(" ipt=").append(l.ipt)
                .append(" tag=").append(l.tag).append(" icon=").append((int)l.iconTag).append(" counter=").append(l.executor.counter == null ? "-" : placed(l.executor.counter));
            for(var link : l.links){
                out.append("\nlink ").append(link.name).append(' ').append(link.x).append(' ').append(link.y).append(' ').append(link.valid);
            }
            out.append("\nlinks=").append(l.executor.links.length).append(' ').append(l.linksVar == null ? "-" : value(l.linksVar));
            for(Building link : l.executor.links) out.append(' ').append(link.tileX()).append(',').append(link.tileY());
            java.util.List<String> vars = new ArrayList<>();
            for(LVar v : l.executor.vars) vars.add(v.name + (v.constant ? ":" : "=") + placed(v));
            Collections.sort(vars);
            for(String v : vars) out.append('\n').append(v);
            for(var i : l.executor.instructions) if(i instanceof WaitI w) out.append("\nwait ").append(bits(w.curTime));
            out.append("\ntext=").append(l.executor.textBuffer);
        }else if(b instanceof mindustry.world.blocks.logic.MessageBlock.MessageBuild m){
            out.append(" message=").append(m.message);
        }else if(b instanceof mindustry.world.blocks.logic.MemoryBlock.MemoryBuild m){
            LVar at = new LVar("at"), to = new LVar("to");
            for(int i = 0; i < 12; i++){
                at.numval = i;
                m.read(at, to);
                out.append(' ').append(placed(to));
            }
        }else if(b instanceof mindustry.world.blocks.logic.LogicDisplay.LogicDisplayBuild d){
            out.append(" index=").append(d.index).append(" operations=").append(d.operations).append(" root=");
            // Upstream picks the root of displays that don't fill a rectangle by the order of a set of identity hashes.
            boolean anyRoot = d instanceof mindustry.world.blocks.logic.TileableLogicDisplay.TileableLogicDisplayBuild t && !t.rectangular && (t.tilesWidth > 1 || t.tilesHeight > 1);
            out.append(anyRoot ? "any" : d.rootDisplay.tile.x + "," + d.rootDisplay.tile.y);
            for(int i = 0; i < Math.min(d.commands.size, 8); i++) out.append(' ').append(String.format("%016x", d.commands.get(i)));
            if(d instanceof mindustry.world.blocks.logic.TileableLogicDisplay.TileableLogicDisplayBuild t){
                out.append(" tiles=").append(t.tilesWidth).append('x').append(t.tilesHeight).append('+').append(t.originX).append(',').append(t.originY)
                    .append(" bits=").append(t.bits).append(" rectangular=").append(t.rectangular).append(" needs=").append(t.needsUpdate).append(" near=");
                java.util.List<String> nears = new ArrayList<>(); // In a hash set's order.
                for(Building near : t.proximity) nears.add(near.tileX() + "," + near.tileY() + ";");
                Collections.sort(nears);
                for(String near : nears) out.append(near);
            }
        }else if(b instanceof mindustry.world.blocks.logic.CanvasBlock.CanvasBuild c){
            out.append(" blending=").append(c.blending).append(" data=").append(hex(c.data));
        }
        if(b.getClass().getPackageName().endsWith("blocks.logic")){
            for(LAccess access : OWN_SENSES){
                double d = b.sense(access);
                if(!Double.isNaN(d)) out.append(' ').append(access.name()).append('=').append(bits(d));
            }
        }
        return out.toString();
    }

    static String blocks() throws Exception{
        java.util.List<String> out = new ArrayList<>();

        out.add(new Site("a counter prints to a message and a cell")
            .place("micro-processor", 10, 10).place("message", 12, 10).place("memory-cell", 10, 12)
            .code(10, 10, "read n cell1 0\nop add n n 1\nwrite n cell1 0\nwrite \"text\" cell1 1\nwrite @copper cell1 2\nwrite null cell1 3\nwrite processor1 cell1 4\nwrite 1.5 cell1 100\nread far cell1 100\nread neg cell1 -1\nprint \"n = \"\nprint n\nprintflush message1\nsensor cap cell1 @memoryCapacity\nsensor len message1 @bufferSize\nread c message1 0\nread d message1 99\ngetlink l 0\ngetlink m 1\ngetlink o 2",
                "message1", 2, 0, "cell1", 0, 2)
            .tick(1).tick(10).tick(1).tick(1).tick(1).tick(1).tick(7).tick(40)
            .reload(12, 10).tick(3).tick(30).remove(12, 10).tick(1).tick(30).place("message", 12, 10).tick(1).tick(40).json());

        out.add(new Site("links come and go")
            .place("logic-processor", 10, 10).place("router", 14, 10).place("router", 14, 12).place("copper-wall-large", 10, 14)
            .place("duo", 39, 39).place("router", 14, 14, 2).place("world-processor", 8, 8)
            .code(10, 10, "set a router1\nset b router2\nset c wall1\nset n @links\nset x @thisx\nset y @thisy\nset t @this\nwait 0.5")
            .tick(1).link(10, 10, 14, 10).link(10, 10, 14, 12).link(10, 10, 11, 15).tick(4).link(10, 10, 39, 39).link(10, 10, 14, 14).link(10, 10, 8, 8)
            .link(10, 10, 0, 0).tick(10).link(10, 10, 14, 10).tick(20).link(10, 10, 14, 10).tick(20)
            .remove(14, 12).tick(1).place("duo", 14, 12).tick(1).tick(20).place("message", 14, 12).tick(1).team(14, 10, 2).tick(1).tick(30).team(14, 10, 1).tick(1).tick(30)
            .link(10, 10, 10, 14).tick(20).json());

        out.add(new Site("saved links get their names back")
            .place("micro-processor", 10, 10).place("router", 12, 10).place("container", 14, 10).place("switch", 10, 12)
            .code(10, 10, "set a router1\nset b wrong1\nset c container1\nset d switch1",
                "wrong1", 2, 0, "container7", 4, 0, "container1", 5, 0, "switch1", 0, 2, "gone1", 3, 3)
            .tick(1).tick(20).reload(10, 10).tick(1).tick(9).config(10, 12, false).config(10, 12, true).config(10, 12, false).reload(10, 12).tick(1).json());

        out.add(new Site("processors read and write each other")
            .place("micro-processor", 10, 10).place("hyper-processor", 14, 10)
            .code(10, 10, "op add i i 1\nwrite i processor1 \"shared\"\nwrite 5 processor1 \"@counter\"\nwrite 1 processor1 \"absent\"\nread back processor1 \"twice\"\nread link processor1 \"processor1\"\nread index processor1 0\nread none processor1 \"nothing\"\nread num processor1 \"none9\"", "processor1", 4, 0)
            .code(14, 10, "op mul twice shared 2\nset s \"x\"\nwait 0.1\nset w @waveNumber", "processor1", -4, 0)
            .tick(1).tick(1).tick(1).tick(10).tick(40).reload(14, 10).tick(1).tick(25).json());

        out.add(new Site("bad code runs nothing")
            .place("micro-processor", 10, 10)
            .code(10, 10, "jump nowhere always").tick(2).code(10, 10, "set a 1").tick(4).config(10, 10, new byte[]{1, 2, 3}).tick(1)
            .code(10, 10, "set a \"open").tick(2).code(10, 10, "").tick(1).config(10, 10, "tag").json());

        Site drawn = new Site("displays queue what processors draw")
            .place("micro-processor", 10, 10).place("logic-display", 14, 10).place("large-logic-display", 10, 16).place("hyper-processor", 5, 10)
            .code(10, 10, "draw clear 1 2 3 0 0 0\ndraw line 1 2 3 4 0 0\ndrawflush display1\nsensor w display1 @displayWidth\nsensor b display1 @bufferSize\nsensor o display1 @operations\nsensor h display1 @displayHeight\ndraw image 5 5 display1 32 0 0\ndrawflush display1", "display1", 4, 0)
            .code(5, 10, "loop:\ndraw rect i 2 3 4 0 0\nop add i i 1\njump loop lessThan i 200\nset i 0\ndrawflush display1", "display1", 9, 0);
        Vars.headless = false;
        try{
            drawn.tick(1).tick(12).tick(20).tick(100).tick(200).remove(14, 10).tick(1);
        }finally{
            Vars.headless = true;
        }
        out.add(drawn.json());

        out.add(new Site("tiled displays join")
            .place("tile-logic-display", 10, 10).place("tile-logic-display", 11, 10).place("tile-logic-display", 10, 11).tick(1)
            .place("tile-logic-display", 11, 11).tick(1).place("tile-logic-display", 9, 12).tick(1).place("tile-logic-display", 10, 12).tick(1)
            .remove(10, 11).tick(1).place("tile-logic-display", 10, 11, 2).tick(1).json());

        out.add(new Site("a canvas holds pixels")
            .place("canvas", 10, 10).place("large-canvas", 14, 10).place("micro-processor", 10, 14)
            .code(10, 14, "write 3 canvas1 0\nwrite 7 canvas1 1\nwrite 5 canvas1 63\nwrite 8 canvas1 2\nwrite 1 canvas1 64\nwrite 1 canvas1 144\nwrite 1 canvas1 143\nwrite 1 canvas1 -1\nwrite 2 canvas1 9\nread a canvas1 1\nread b canvas1 63\nread c canvas1 999\nsensor w canvas1 @displayWidth\nwrite 0 canvas1 1", "canvas1", 0, -4)
            .tick(30).reload(10, 10).config(10, 10, new byte[]{1, 2, 3}).json());

        out.add(new Site("messages take text")
            .place("message", 10, 10).config(10, 10, "  h\u00e9 \u20ac\n\nthere \n ").config(10, 10, "a\n".repeat(40)).config(10, 10, "x".repeat(401)).config(10, 10, "\u20ac".repeat(400))
            .reload(10, 10).config(10, 10, "").json());

        out.add(new Site("world blocks obey the rules")
            .place("world-processor", 10, 10).place("world-cell", 12, 10).place("world-message", 14, 10).place("world-switch", 16, 10).place("message", 20, 20).place("micro-processor", 11, 13)
            .code(10, 10, "set a 1").config(14, 10, "no").rule("allowEditWorldProcessors", true)
            .code(10, 10, "print \"w\"\nprintflush message1\nwrite 4 cell1 511\nread r cell1 511\nset l @links\nsetrate 25\nset i @ipt\nset p message2", "message1", 4, 0, "cell1", 2, 0, "message2", 10, 10)
            .config(10, 10, "a tag").config(10, 10, "t".repeat(32)).config(10, 10, 'Z').config(14, 10, "yes").tick(1).tick(4)
            .code(11, 13, "read r cell1 0\nprint \"m\"\nprintflush message1\nset n @links", "cell1", 1, -3, "message1", 3, -3).tick(6)
            .reload(10, 10).tick(2).rule("disableWorldProcessors", true).tick(3).rule("disableWorldProcessors", false).rule("worldProcessorPlayerLink", false).tick(1).tick(2)
            .reload(12, 10).json());

        out.add(new Site("canvases blend with their neighbors")
            .place("canvas", 10, 10).place("canvas", 12, 10).place("canvas", 10, 12, 2).place("canvas", 8, 11).place("canvas", 10, 8).place("large-canvas", 20, 20)
            .place("large-canvas", 23, 20).place("canvas", 14, 10).remove(12, 10).remove(10, 8).json());

        out.add(new Site("cells save what they hold")
            .place("micro-processor", 10, 10).place("memory-cell", 12, 10).place("message", 10, 12).place("memory-bank", 14, 10)
            .code(10, 10, "write @copper cell1 0\nwrite \"a b\" cell1 1\nwrite null cell1 2\nwrite message1 cell1 3\nwrite @this cell1 63\nwrite @router cell1 4\nwrite @sharded cell1 5\nwrite @health cell1 6\nwrite 0.1 cell1 7\nwrite @unit cell1 64\nwrite message1 bank1 511\nwrite 3 bank1 @copper\nwrite 4 bank1 null\nread last cell1 63\nread obj cell1 @copper\nset held message1\nset team @crux\nset item @lead\nset text \"kept\"\nset none null\nset access @config\nstop",
                "cell1", 2, 0, "message1", 0, 2, "bank1", 4, 0)
            .tick(14).reload(12, 10).reload(14, 10).tick(1).tick(3).reload(10, 10).tick(1).tick(10).remove(10, 12).reload(12, 10).tick(2).reload(10, 10).tick(3).json());

        out.add(new Site("a processor saves where it was")
            .rule("allowEditWorldProcessors", true).place("world-processor", 10, 10).place("micro-processor", 12, 10).place("router", 10, 12).place("router", 12, 12)
            .code(10, 10, "setrate 30\nop add i i 1\nwait 0.35\nwait 2\nset done i").config(10, 10, "h\u00e9 tag").config(10, 10, '\ue810')
            .code(12, 10, "op add i i 0.1\nwait 0.2\nprint i\nset a router1\nset b router2\nset l @links", "router1", 0, 2, "router2", -2, 2, "router9", 0, 2)
            .tick(1).tick(7).reload(10, 10).reload(12, 10).tick(1).tick(11).reload(10, 10).reload(12, 10).tick(40).reload(10, 10).tick(200)
            .remove(10, 12).remove(12, 12).tick(1).place("router", 12, 12).place("message", 10, 12).tick(1).tick(30).json());

        out.add(new Site("addresses that name nothing")
            .place("micro-processor", 10, 10).place("micro-processor", 12, 10).place("world-processor", 14, 10).place("micro-processor", 10, 12, 2)
            .code(12, 10, "set v 5\nset w \"w\"", "processor1", -2, 0)
            .code(10, 10, "read a processor1 \"v\"\nread b processor1 @copper\nread c processor1 null\nread d processor1 -1\nread e processor1 1\nread f processor1 0.9\nread g processor1 \"\"\nread h processor1 \"processor\"\nread i processor1 \"processor2\"\nwrite 8 processor1 @copper\nwrite 9 processor1 \"@links\"\nwrite 7 processor1 \"w\"\nset k 1\nread k processor1 \"processor1\"\nread j processor1 \"@counter\"\nread m processor1 \"@links\"",
                "processor1", 2, 0, "processor2", 4, 0, "processor3", 0, 2)
            .tick(1).tick(9).tick(2).tick(20).json());

        out.add(new Site("a link reaches as far as its range")
            .place("micro-processor", 10, 10).place("router", 20, 10).place("router", 21, 10).place("container", 8, 21).place("container", 12, 20).place("vault", 20, 14).place("vault", 21, 6).place("copper-wall-large", 0, 10)
            .code(10, 10, "set n @links").tick(1).link(10, 10, 20, 10).link(10, 10, 21, 10).link(10, 10, 8, 21).link(10, 10, 12, 20).link(10, 10, 20, 14).link(10, 10, 21, 6).link(10, 10, 0, 10).link(10, 10, 10, 10).tick(2).json());

        out.add(new Site("links without a variable are read by name")
            .place("micro-processor", 10, 10).place("micro-processor", 12, 10).place("router", 14, 10).place("router", 14, 12)
            .code(12, 10, "op add x x 1").code(10, 10, "read a processor1 \"router1\"\nread b processor1 \"router2\"\nread c processor1 \"router\"\nread d processor1 \"router3\"\nread e processor1 0\nread f processor1 1\nread g processor1 2\nread h processor1 -1", "processor1", 2, 0)
            .link(12, 10, 14, 10).link(12, 10, 14, 12).tick(1).tick(12).remove(14, 10).tick(1).tick(12).link(12, 10, 14, 12).tick(12).json());

        out.add(new Site("a disabled building comes back when its processor goes")
            .place("micro-processor", 10, 10).place("micro-processor", 10, 14).place("switch", 14, 10).place("router", 14, 12).place("message", 14, 14)
            .code(10, 10, "set n @links", "switch1", 4, 0, "router1", 4, 2, "message1", 4, 4).tick(1)
            .disable(14, 10, 10, 10).disable(14, 12, 10, 10).disable(14, 14, 10, 14).link(10, 10, 14, 10).link(10, 10, 14, 12).link(10, 10, 14, 14).tick(1).link(10, 10, 14, 12).disable(14, 12, 10, 14).link(10, 10, 14, 12)
            .disable(14, 10, 10, 10).link(10, 10, 14, 14).link(10, 10, 14, 10).link(10, 10, 14, 12).tick(1).disable(14, 12, 10, 10).remove(10, 10).json());

        out.add(new Site("what a cell remembers can change hands")
            .place("micro-processor", 10, 10).place("memory-cell", 12, 10).place("memory-cell", 14, 10).place("micro-processor", 10, 12).place("world-processor", 20, 20).place("world-cell", 18, 20)
            .code(10, 12, "op add x x 1")
            .code(10, 10, "write cell2 cell1 0\nwrite processor1 cell1 1\nread c cell1 0\nread p cell1 1\nop add i i 1\nwrite i c 2\nread r c 2\nread x p \"x\"\nwrite 100 p \"x\"\njump 4 always", "cell1", 2, 0, "cell2", 4, 0, "processor1", 0, 2)
            .rule("allowEditWorldProcessors", true).code(20, 20, "op add i i 1\nwrite i cell2 3\nread r cell2 3\nread x processor1 \"x\"\nwrite i cell1 0", "cell1", -2, 0, "cell2", -6, -10, "processor1", -10, -8)
            .tick(1).tick(20).team(14, 10, 2).team(10, 12, 2).tick(10).remove(14, 10).remove(10, 12).tick(10).json());

        out.add(new Site("older saves still read")
            .rule("allowEditWorldProcessors", true).place("memory-cell", 10, 10).place("micro-processor", 12, 10).place("world-processor", 14, 10).place("router", 12, 12)
            .old(10, 10, 0, w -> { w.i(3); w.d(1.5); w.d(-2); w.d(7); })
            .old(10, 10, 0, w -> { w.i(70); for(int i = 0; i < 70; i++) w.d(i); })
            .old(10, 10, 1, w -> { w.i(70); for(int i = 0; i < 70; i++) mindustry.io.TypeIO.writeObject(w, i % 2 == 0 ? Items.lead : (Object)(i * 3)); })
            .old(12, 10, 0, w -> { w.str("set a 1\nset b c"); w.s(2); w.i(5); w.i(6); w.i(2); w.str("a"); mindustry.io.TypeIO.writeObject(w, 5); w.str("gone"); mindustry.io.TypeIO.writeObject(w, "x"); w.i(2); w.d(1); w.d(2); })
            .old(12, 10, 1, w -> { byte[] c = old1(12, 12); w.i(c.length); w.b(c); w.i(1); w.str("a"); mindustry.io.TypeIO.writeObject(w, 5f); w.i(0); })
            .old(14, 10, 2, w -> { byte[] c = old1(12, 12); w.i(c.length); w.b(c); w.i(1); w.str("a"); mindustry.io.TypeIO.writeObject(w, 12L); w.i(0); w.s(900); })
            .old(14, 10, 3, w -> { byte[] c = old1(12, 12); w.i(c.length); w.b(c); w.i(0); w.i(0); w.s(-3); mindustry.io.TypeIO.writeString(w, "old tag"); w.s(65000); })
            .old(12, 10, 4, w -> { byte[] c = old1(12, 12); w.i(c.length); w.b(c); w.i(0); w.i(0); mindustry.io.TypeIO.writeString(w, null); w.s(0); w.s(2); w.s(2); w.f(0.2f); w.s(1); w.f(0.3f); w.f(1.7f); })
            .old(12, 10, 5, w -> { byte[] c = old1(12, 12); w.i(c.length); w.b(c); w.i(0); w.i(0); w.s(1); mindustry.io.TypeIO.writeString(w, ""); w.s(0); w.s(1); w.s(40); w.f(0.2f); w.f(0.4f); })
            .tick(1).tick(5).json());

        return "{\"sites\": " + list(out) + "}\n";
    }

    /** Code with a wait and a link to (x, y), as the editor compresses them. */
    static byte[] old1(int x, int y){
        return mindustry.world.blocks.logic.LogicBlock.compress("set a router1\nset b 2\nwait 0.5",
            Seq.with(new mindustry.world.blocks.logic.LogicBlock.LogicLink(x, y, "router1", true)));
    }

    /** weathersense and weatherset, a step at a time: a line of code run on a fresh executor, or a life set by hand. */
    static String weather(){
        java.util.List<String> out = new ArrayList<>();
        mindustry.gen.Groups.clear();
        arc.math.Mathf.rand.setSeed(11);
        String[] steps = {"weathersense w @rain", "weatherset @rain true", "weathersense w @rain", "weatherset @copper true",
            "weatherset null true", "weatherset @snowing 3", "life 5000", "weatherset @snowing 1", "life 5000", "weatherset @snowing 0",
            "life 100", "weatherset @snowing false", "weatherset @snowing true", "weatherset @sandstorm 0", "weatherset @sporestorm null",
            "weatherset @fog true", "life 600", "weatherset @fog false", "life 601", "weatherset @fog false", "weathersense w @fog", "weathersense w null"};
        for(String step : steps){
            LVar w = null;
            var all = mindustry.gen.Groups.weather;
            if(step.startsWith("life ")){
                WeatherState last = all.index(all.size() - 1);
                last.life = Float.parseFloat(step.substring(5));
            }else{
                LExecutor exec = new LExecutor();
                exec.privileged = true;
                exec.load(LAssembler.assemble(step, true));
                exec.runOnce();
                w = exec.optionalVar("w");
            }
            StringJoiner states = new StringJoiner(", ", "[", "]");
            for(WeatherState s : all){
                states.add(quote(s.weather.name + " " + bits(s.life) + " " + bits(s.intensity) + " " + bits(s.opacity) + " " + bits(s.windVector.x) + " " + bits(s.windVector.y)));
            }
            out.add("{\"step\": " + quote(step) + ", \"w\": " + quote(w == null ? "" : value(w)) + ", \"after\": " + states + "}");
        }
        mindustry.gen.Groups.clear();
        return "{\"steps\": " + list(out) + "}\n";
    }
}

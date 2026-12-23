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
        java.nio.file.Files.write(dir.resolve("logic.json"), boot(VectorsSystems::logic).getBytes(StandardCharsets.UTF_8));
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
}

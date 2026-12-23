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
import mindustry.gen.Unit;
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
            java.nio.file.Files.write(dir.resolve("logicworld.json"), worlds().getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("logicblocks.json"), blocks().getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("logiceditor.json"), restoring(VectorsSystems::editor).getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("logicdraws.json"), restoring(VectorsSystems::draws).getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("logicdisplays.json"), restoring(VectorsSystems::displays).getBytes(StandardCharsets.UTF_8));
            java.nio.file.Files.write(dir.resolve("logicclient.json"), restoring(VectorsSystems::clients).getBytes(StandardCharsets.UTF_8));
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

    // The instructions on a live world: its units, buildings, bullets, markers and waves. A step is a program that one
    // privileged or unprivileged executor runs through, with the unit it had bound, and what it left.

    static final class Live{
        final StringJoiner steps = new StringJoiner(",\n", "[\n", "\n]");
        /** An instruction that never runs, so that the variables it names stay. */
        static final String NAMES = "\nquery rect building core box proc near found u";

        final String name;
        final LExecutor exec = new LExecutor();
        /** Whether it makes units. */
        boolean units;
        /** Those that its steps make, for the calls that take one. */
        final java.util.List<Unit> made = new ArrayList<>();
        /** The effects that this step's effect instructions made: a headless game makes none, so these have their own. */
        final java.util.List<String> effects = new ArrayList<>();
        java.util.List<String> last = new ArrayList<>();
        final IdentityHashMap<Object, Integer> ids = new IdentityHashMap<>();

        Live(String name){
            this.name = name;
            Vars.state = new GameState();
            Vars.logicVars.update();
            GlobalVars.rand.setSeed(7);
            mindustry.gen.Groups.clear();
            Time.clear();
            // The clock runs on from world to world. In its first 90 ticks no unit could move an item.
            for(int i = 0; i < 200; i++) Time.update();
            Vars.world.loadGenerator(40, 40, tiles -> {
                for(int x = 0; x < 40; x++){
                    for(int y = 0; y < 40; y++){
                        tiles.set(x, y, new Tile(x, y, x > 30 ? Blocks.sand : Blocks.stone,
                            x == 35 && y == 6 ? Blocks.spawn : x / 4 == 3 && y / 4 == 3 ? Blocks.oreCopper : x / 4 == 4 && y / 4 == 3 ? Blocks.oreLead : Blocks.air, Blocks.air));
                    }
                }
            });
            // Else a core's reach is the whole of so small a map.
            Vars.state.rules.enemyCoreBuildRadius = 80f;
            exec.team = Team.sharded;
            exec.privileged = true;
        }

        /** Notes a step that has been taken. */
        Live step(String action){
            Vars.state.teams.updateTeamStats();
            java.util.List<String> now = lines();
            StringJoiner added = new StringJoiner(", ", "[", "]");
            for(String line : now) if(!last.contains(line)) added.add(quote(line));
            steps.add("{" + action + ", \"count\": " + now.size() + ", \"new\": " + added + "}");
            last = now;
            effects.clear();
            return this;
        }

        Live place(String block, int x, int y, int team, int rotation){
            Mathf.rand.setSeed(5);
            Vars.world.tile(x, y).setBlock(Vars.content.block(block), Team.all[team], rotation);
            return step("\"do\": \"place\", \"block\": " + quote(block) + ", \"x\": " + x + ", \"y\": " + y + ", \"team\": " + team + ", \"rotation\": " + rotation);
        }

        Live items(int x, int y, String item, int amount){
            Vars.world.build(x, y).items.set(Vars.content.item(item), amount);
            return step("\"do\": \"items\", \"x\": " + x + ", \"y\": " + y + ", \"item\": " + quote(item) + ", \"amount\": " + amount);
        }

        Live health(int x, int y, float health){
            Vars.world.build(x, y).health = health;
            // As a hit does: the indexer keeps the damaged buildings.
            Vars.indexer.notifyHealthChanged(Vars.world.build(x, y));
            return step("\"do\": \"health\", \"x\": " + x + ", \"y\": " + y + ", \"health\": " + health);
        }

        Live unit(String type, float x, float y, int team){
            units = true;
            Mathf.rand.setSeed(9);
            made.add(Vars.content.unit(type).spawn(Team.all[team], x * 8f, y * 8f, 90f));
            return step("\"do\": \"unit\", \"type\": " + quote(type) + ", \"x\": " + x + ", \"y\": " + y + ", \"team\": " + team);
        }

        /** An argument by its text: a building, a unit by its number, an item or liquid by name, or nothing. */
        Object arg(String text){
            if(text.equals("null")) return null;
            if(text.matches("b\\d.*")) return Vars.world.build(Integer.parseInt(text.substring(1, text.indexOf(','))), Integer.parseInt(text.substring(text.indexOf(',') + 1)));
            if(text.matches("u\\d")) return made.get(Integer.parseInt(text.substring(1)));
            return Vars.content.item(text) != null ? Vars.content.item(text) : Vars.content.liquid(text);
        }

        static int[] places(String text){
            return Arrays.stream(text.split(" ")).mapToInt(t -> arc.math.geom.Point2.pack(Integer.parseInt(t.split(",")[0]), Integer.parseInt(t.split(",")[1]))).toArray();
        }

        /** One of InputHandler's static methods, its arguments as text. */
        Live call(String name, String... a){
            Mathf.rand.setSeed(13);
            Building b = arg(a[0]) instanceof Building x ? x : null;
            Unit u = arg(a[0]) instanceof Unit x ? x : null;
            switch(name){
                case "setItem" -> mindustry.input.InputHandler.setItem(b, (Item)arg(a[1]), Integer.parseInt(a[2]));
                case "setItems" -> mindustry.input.InputHandler.setItems(b, Arrays.stream(a[1].split(" ")).map(t -> new ItemStack((Item)arg(t.split("=")[0]), Integer.parseInt(t.split("=")[1]))).toArray(ItemStack[]::new));
                case "setTileItems" -> mindustry.input.InputHandler.setTileItems((Item)arg(a[0]), Integer.parseInt(a[1]), places(a[2]));
                case "clearItems" -> mindustry.input.InputHandler.clearItems(b);
                case "setLiquid" -> mindustry.input.InputHandler.setLiquid(b, (Liquid)arg(a[1]), Float.parseFloat(a[2]));
                case "setLiquids" -> mindustry.input.InputHandler.setLiquids(b, Arrays.stream(a[1].split(" ")).map(t -> new LiquidStack((Liquid)arg(t.split("=")[0]), Float.parseFloat(t.split("=")[1]))).toArray(LiquidStack[]::new));
                case "setTileLiquids" -> mindustry.input.InputHandler.setTileLiquids((Liquid)arg(a[0]), Float.parseFloat(a[1]), places(a[2]));
                case "clearLiquids" -> mindustry.input.InputHandler.clearLiquids(b);
                case "takeItems" -> mindustry.input.InputHandler.takeItems(b, (Item)arg(a[1]), Integer.parseInt(a[2]), (Unit)arg(a[3]));
                case "transferItemToUnit" -> mindustry.input.InputHandler.transferItemToUnit((Item)arg(a[0]), 80f, 90f, (Unit)arg(a[1]));
                case "transferItemTo" -> mindustry.input.InputHandler.transferItemTo(u, (Item)arg(a[1]), Integer.parseInt(a[2]), 80f, 90f, (Building)arg(a[3]));
                case "pickedUnitPayload" -> mindustry.input.InputHandler.pickedUnitPayload(u, (Unit)arg(a[1]));
                case "pickedBuildPayload" -> mindustry.input.InputHandler.pickedBuildPayload(u, (Building)arg(a[1]), a[2].equals("true"));
                case "payloadDropped" -> mindustry.input.InputHandler.payloadDropped(u, Float.parseFloat(a[1]) * 8f, Float.parseFloat(a[2]) * 8f);
                case "unitEnteredPayload" -> mindustry.input.InputHandler.unitEnteredPayload(u, (Building)arg(a[1]));
                case "unitBuildingControlSelect" -> mindustry.input.InputHandler.unitBuildingControlSelect(u, (Building)arg(a[1]));
                default -> throw new IllegalArgumentException(name);
            }
            return step("\"do\": \"call\", \"name\": " + quote(name) + ", \"args\": " + list(Arrays.stream(a).map(VectorsSystems::quote).toList()));
        }

        /** Runs each instruction of the program once, in order. It has the last one's variables, and is the processor at (8, 10). */
        Live run(String code){
            Object bound = exec.unit == null ? null : exec.unit.objval;
            LVar[] old = exec.vars;
            exec.load(LAssembler.assemble(code + NAMES, exec.privileged));
            exec.unit.setconst(bound);
            exec.thisv.setconst(Vars.world.build(8, 10));
            for(LVar v : exec.vars){
                for(LVar was : old) if(!v.constant && was.name.equals(v.name)) v.set(was);
            }
            for(LExecutor.LInstruction i : exec.instructions){
                if(!(i instanceof LExecutor.EffectI effect) || effect.type == null) continue;
                boolean rotate = effect.type.rotate;
                effect.type = new LogicFx.EffectEntry(new mindustry.entities.Effect(){
                    @Override
                    public void create(float x, float y, float rotation, Color color, Object data){
                        effects.add("effect " + f(x) + "," + f(y) + " " + f(rotation) + " " + color + " " + thing(data));
                    }
                });
                effect.type.rotate = rotate;
            }
            return again("\"do\": \"run\", \"code\": " + quote(code));
        }

        /** Runs the last program again: its instructions keep what they found. */
        Live again(){
            return again("\"do\": \"again\"");
        }

        Live again(String action){
            Mathf.rand.setSeed(11);
            exec.counter.numval = 0;
            // Not the last, which only has every program keep the names.
            for(int i = 0; i < exec.instructions.length - 1; i++) exec.runOnce();
            return step(action);
        }

        /** Time passes for what waits for it, and every unit's radar may look again. */
        Live tick(int count) throws Exception{
            for(int i = 0; i < count; i++) Time.update();
            var radars = mindustry.ai.types.LogicAI.class.getDeclaredField("radars");
            radars.setAccessible(true);
            for(Unit u : mindustry.gen.Groups.unit){
                if(!(u.controller() instanceof mindustry.ai.types.LogicAI ai)) continue;
                ((ObjectSet<?>)radars.get(ai)).clear();
                // As if it had built some of it: a new plan starts again.
                ai.plan.progress = 0.25f;
                ai.plan.stuck = true;
            }
            return step("\"do\": \"tick\", \"count_\": " + count);
        }

        Live privileged(boolean on){
            exec.privileged = on;
            return step("\"do\": \"privileged\", \"on\": " + on);
        }

        Live rule(String name, boolean value) throws Exception{
            Rules.class.getField(name).setBoolean(Vars.state.rules, value);
            return step("\"do\": \"rule\", \"name\": " + quote(name) + ", \"value\": " + value);
        }

        /** A wave of a type, unscaled: amount units from the start, at a packed spawn or at every one. */
        Live group(String type, int amount, int spawn, int team){
            return group(type, amount, spawn, team, 0);
        }

        /** One that starts at a wave of its own. */
        Live group(String type, int amount, int spawn, int team, int begin){
            units = true;
            var group = new SpawnGroup(Vars.content.unit(type));
            group.unitAmount = amount;
            group.max = amount;
            group.unitScaling = SpawnGroup.never;
            group.spawn = spawn;
            group.begin = begin;
            group.shields = 20f;
            group.effect = StatusEffects.boss;
            if(team >= 0) group.team = Team.all[team];
            Vars.state.rules.spawns.add(group);
            return step("\"do\": \"group\", \"type\": " + quote(type) + ", \"amount\": " + amount + ", \"spawn\": " + spawn + ", \"team\": " + team + ", \"begin\": " + begin);
        }

        Live noWaves(){
            Vars.state.rules.spawns = new Seq<>();
            return step("\"do\": \"noWaves\"");
        }

        String thing(Object o){
            if(o instanceof Building b) return b.block.name + "@" + b.tileX() + "," + b.tileY();
            if(o instanceof Unit u) return u.type.name + "#" + ids.computeIfAbsent(u, k -> ids.size());
            if(o instanceof mindustry.gen.Bullet b) return "bullet#" + ids.computeIfAbsent(b, k -> ids.size());
            if(o instanceof Tile t) return "tile@" + t.x + "," + t.y;
            if(o instanceof Seq<?> s) return "list of " + s.size;
            return o instanceof String text ? "'" + text : PrintI.toString(o);
        }

        String shown(LVar v){
            return v.isobj ? "=" + thing(v.objval) : bits(v.numval);
        }

        java.util.List<String> lines(){
            java.util.List<String> out = new ArrayList<>();
            // First, so that the units are numbered in the group's order.
            for(Unit u : mindustry.gen.Groups.unit) thing(u);
            for(Unit u : mindustry.gen.Groups.unit){
                StringBuilder t = new StringBuilder(thing(u));
                t.append(" team=").append(u.team.id).append(" x=").append(f(u.x)).append(" y=").append(f(u.y)).append(" rotation=").append(f(u.rotation))
                    .append(" health=").append(f(u.health)).append(" shield=").append(f(u.shield)).append(" flag=").append(bits(u.flag)).append(" stack=").append(u.stack.item.name).append(':').append(u.stack.amount)
                    .append(" mine=").append(u.mineTile == null ? "null" : u.mineTile.x + "," + u.mineTile.y).append(" boss=").append(u.isBoss()).append(" building=").append(u.updateBuilding);
                for(var plan : u.plans) t.append(" plan=").append(plan(plan));
                if(u instanceof mindustry.gen.Payloadc pay){
                    for(var load : pay.payloads()) t.append(" carries=").append(load.content().name);
                }
                if(u.controller() instanceof mindustry.ai.types.LogicAI ai){
                    t.append(" logic control=").append(ai.control.name()).append(" move=").append(f(ai.moveX)).append(',').append(f(ai.moveY)).append(',').append(f(ai.moveRad))
                        .append(" timer=").append(f(ai.controlTimer)).append(" aim=").append(ai.aimControl.name()).append(' ').append(f(ai.posTarget.x())).append(',').append(f(ai.posTarget.y()))
                        .append(" main=").append(thing(ai.mainTarget)).append(" boost=").append(ai.boost).append(" shoot=").append(ai.shoot).append(" by=").append(thing(ai.controller)).append(" own=").append(plan(ai.plan));
                }else{
                    t.append(" ").append(u.controller().getClass().getSimpleName());
                }
                out.add(t.toString());
            }
            for(Building b : mindustry.gen.Groups.build){
                StringBuilder t = new StringBuilder(thing(b));
                t.append(" team=").append(b.team.id).append(" rotation=").append(b.rotation).append(" health=").append(f(b.health)).append(" enabled=").append(b.enabled);
                if(b.items != null) b.items.each((item, amount) -> t.append(' ').append(item.name).append(':').append(amount));
                if(b.liquids != null) b.liquids.each((liquid, amount) -> t.append(' ').append(liquid.name).append(':').append(f(amount)));
                if(b.getPayload() != null) t.append(" holds=").append(b.getPayload().content().name);
                if(b instanceof mindustry.world.blocks.defense.turrets.Turret.TurretBuild turret){
                    t.append(" shoots=").append(turret.logicShooting).append(" at=").append(f(turret.targetPos.x)).append(',').append(f(turret.targetPos.y)).append(" control=").append(f(turret.logicControlTime));
                }
                out.add(t.toString());
            }
            for(var b : mindustry.gen.Groups.bullet){
                out.add(thing(b) + " team=" + b.team.id + " x=" + f(b.x) + " y=" + f(b.y) + " rotation=" + f(b.rotation()) + " speed=" + f(b.vel.len()) + " damage=" + f(b.damage)
                    + " lifetime=" + f(b.lifetime) + " aim=" + f(b.aimX) + "," + f(b.aimY) + " owner=" + thing(b.owner));
            }
            var markers = Vars.state.markers;
            for(int id = -2; id < 40; id++){
                if(markers.has(id)) out.add("marker " + id + " " + marker(markers.get(id)));
            }
            int[] places = {0, 0};
            for(var m : markers) places[0]++;
            out.add("markers=" + markers.size() + " shown=" + places[0]);
            if(exec.unit != null){
                for(LVar v : exec.vars) out.add(v.name + (v.constant ? ":" : "=") + shown(v));
                out.add("unit " + shown(exec.unit));
                if(exec.textBuffer.length() > 0) out.add("text " + exec.textBuffer);
            }
            out.addAll(effects);
            out.add("wave=" + Vars.state.wave + " countdown=" + f(Vars.state.wavetime));
            out.add("random=" + String.format("%016x", Mathf.rand.getState(0)));
            return out;
        }

        String plan(mindustry.entities.units.BuildPlan p){
            return (p.breaking ? "break" : "build") + ":" + p.x + "," + p.y + "," + p.rotation + "," + (p.block == null ? "null" : p.block.name) + "," + (p.config == null ? "null" : thing(p.config))
                + "," + f(p.progress) + "," + p.initialized + "," + p.stuck;
        }

        Live units(){
            units = true;
            return this;
        }

        String json(){
            return "{\"name\": " + quote(name) + ", \"units\": " + units + ", \"steps\": " + steps + "}";
        }
    }

    static String f(float v){
        return Float.isNaN(v) ? "nan" : String.format("%08x", Float.floatToRawIntBits(v));
    }

    /** A marker's public and protected fields, by name. */
    static String marker(Object m){
        TreeMap<String, String> all = new TreeMap<>();
        try{
            for(Class<?> c = m.getClass(); c != Object.class; c = c.getSuperclass()){
                for(var field : c.getDeclaredFields()){
                    int mod = field.getModifiers();
                    if(java.lang.reflect.Modifier.isStatic(mod) || java.lang.reflect.Modifier.isTransient(mod)) continue;
                    field.setAccessible(true);
                    Object v = field.get(m);
                    String text = v instanceof Float n ? f(n) : v instanceof Integer || v instanceof Boolean || v instanceof Byte ? v.toString() : v instanceof String str ? "'" + str
                        : v instanceof arc.math.geom.Vec2 p ? f(p.x) + "," + f(p.y) : v instanceof Color c1 ? c1.toString() : null;
                    if(text != null) all.put(field.getName(), text);
                }
            }
        }catch(Exception e){
            throw new RuntimeException(e);
        }
        StringBuilder out = new StringBuilder(m.getClass().getSimpleName());
        for(var e : all.entrySet()) out.append(' ').append(e.getKey()).append('=').append(e.getValue());
        return out.toString();
    }

    /** Two cores with items, and some buildings of each team around them. */
    static Live base(String name){
        Live live = new Live(name);
        return live.place("core-shard", 6, 6, 1, 0).items(6, 6, "copper", 500).items(6, 6, "lead", 300).place("core-shard", 30, 30, 2, 0)
            .place("container", 12, 6, 1, 0).items(12, 6, "titanium", 40).place("router", 15, 6, 1, 0)
            .place("micro-processor", 8, 10, 1, 0).place("copper-wall-large", 20, 20, 2, 0).place("mender", 22, 20, 2, 0).place("conveyor", 14, 9, 1, 1)
            .place("world-processor", 2, 2, 1, 0).run("getblock building proc 8 10\ngetblock building core 6 6\ngetblock building box 12 6\ngetblock building near 15 6\ngetblock building found 10 10");
    }

    /** The same, with a turret of each team. */
    static Live armed(String name){
        return base(name).place("duo", 10, 10, 1, 0).place("duo", 28, 24, 2, 1).run("getblock building found 10 10");
    }

    /** A random line on the unit in hand, near which most of its points are. */
    static String line(Rand r, int[] at){
        String x = "" + (r.chance(0.8) ? at[0] + r.range(4) : r.random(-3, 43)) + (r.chance(0.3) ? ".5" : "");
        String y = "" + (r.chance(0.8) ? at[1] + r.range(4) : r.random(-3, 43)) + (r.chance(0.2) ? ".25" : "");
        String build = r.random(0, 5) == 0 ? "null" : new String[]{"core", "box", "proc", "u", "found", "near"}[r.random(0, 5)];
        String item = new String[]{"@copper", "@lead", "@titanium", "@air", "null"}[r.random(0, 4)];
        String block = new String[]{"@router", "@duo", "@copper-wall-large", "@conveyor", "@air", "@core-nucleus", "@unloader", "@sand-floor", "3"}[r.random(0, 8)];
        String bool = r.chance(0.5) ? "1" : "0";
        switch(r.random(0, 24)){
            case 0: return "ucontrol idle";
            case 1: return "ucontrol stop";
            case 2: return "ucontrol move " + x + " " + y;
            case 3: return "ucontrol approach " + x + " " + y + " " + r.random(0, 9);
            case 4: return "ucontrol " + (r.chance(0.5) ? "pathfind " + x + " " + y : "autoPathfind");
            case 5: return "ucontrol boost " + bool;
            case 6: return "ucontrol target " + x + " " + y + " " + bool;
            case 7: return "ucontrol targetp " + build + " " + bool;
            case 8: return "ucontrol itemDrop " + (r.chance(0.2) ? "@air" : build) + " " + r.random(-1, 30);
            case 9: case 10: return "ucontrol itemTake " + (r.chance(0.7) ? "core" : build) + " " + item + " " + r.random(-1, 40);
            case 11: return "ucontrol payDrop";
            case 12: return "ucontrol payTake " + bool;
            case 13: return "ucontrol payEnter";
            case 14: case 15: return "ucontrol mine " + (r.chance(0.7) ? r.random(12, 18) + " " + r.random(12, 15) : x + " " + y);
            case 16: return "ucontrol flag " + r.random(-5, 5) + ".5";
            case 17: case 18: return "ucontrol build " + x + " " + y + " " + block + " " + r.random(-5, 6) + " " + (r.chance(0.5) ? item : build);
            case 19: return "ucontrol deconstruct " + (r.chance(0.6) ? "15 6" : x + " " + y);
            case 20: return "ucontrol getBlock " + x + " " + y + " type near floor";
            case 21: return "ucontrol within " + x + " " + y + " " + r.random(0, 8) + " in";
            case 22: return "ucontrol unbind";
            case 23: return "ulocate " + new String[]{"ore", "building", "spawn", "damaged"}[r.random(0, 3)] + " " + new String[]{"core", "turret", "storage", "factory", "repair"}[r.random(0, 4)] + " " + bool + " " + item + " ox oy of found";
            default: return "uradar " + targets(r) + " 0 " + bool + " u";
        }
    }

    static String targets(Rand r){
        String[] targets = {"any", "enemy", "ally", "player", "attacker", "flying", "boss", "ground"}, sorts = {"distance", "health", "shield", "armor", "maxHealth"};
        return targets[r.random(0, 7)] + " " + (r.chance(0.6) ? "any" : targets[r.random(0, 7)]) + " " + (r.chance(0.8) ? "any" : targets[r.random(0, 7)]) + " " + sorts[r.random(0, 4)];
    }

    static String worlds() throws Exception{
        java.util.List<String> out = new ArrayList<>();
        Rand kept = Mathf.rand;
        Mathf.rand = new Rand(1);
        Time.setDeltaProvider(() -> 1f);
        try{
            // Buildings and explosions.
            out.add(armed("control").run("getblock building d 10 10\ncontrol shoot d 14 15 1\nsensor s d @shooting\nsensor x d @shootX")
                .run("getblock building d 10 10\ncontrol enabled d 0\nsensor s d @enabled").run("control enabled proc 0\ncontrol enabled box 0\ncontrol color box 5\ncontrol config box @copper")
                .run("getblock building d 28 24\ncontrol shoot d 3 4 1").run("getblock building d 10 10\ncontrol shootp d core 1").privileged(false)
                .run("control enabled box 1\nradar enemy any any distance box 1 r").json());
            out.add(base("explosions").run("explosion @crux 13 7 5 20 1 1 0 0").tick(1).run("explosion @sharded 20 20 4 30 1 1 0 1").tick(1).run("explosion @crux 13 7 5 20 1 0 0 0").tick(1)
                .run("explosion null 14 8 6 25.5 0 1 1 1").tick(1).run("explosion @crux 13 7 500 3 1 1 1 0").tick(1).run("explosion @crux 13 7 5 -20 1 1 0 0").tick(1).run("explosion @derelict 15 7 1 1000 1 1 0 0").tick(1)
                .run("explosion @crux 10 10 3 90 1 1 0 0").tick(1).tick(5).json());
            out.add(base("queries").run("query rect building @sharded 10 5 8 4\nset a @queries\nsensor n @queries @size\nread b @queries 0\nread c @queries 1")
                .run("query circle building null 20 20 2 0\nsensor n @queries @size\nread b @queries 0\nread c @queries 1").run("query circle building @sharded 13 6 2.5 0\nsensor n @queries @size")
                .run("query rect building @blue 0 0 40 40\nsensor n @queries @size").run("query rect bullet null 0 0 40 40\nsensor n @queries @size")
                .run("fetch build b @sharded 1 @conveyor\nfetch buildCount c @sharded 0 @router\nfetch core d @crux 0\nfetch coreCount e @crux").json());
            out.add(base("blocks set and seen").run("setblock block @router 20 10 @crux 0\nsetblock block @junction 21 10 @sharded 7\nsetblock floor @sand-floor 5 20 0 0\nsetblock ore @ore-lead 5 21 0 0\nsetblock block @air 15 6 0 0")
                .run("getblock block a 20 10\ngetblock building b 21 10\ngetblock floor c 5 20\ngetblock ore d 5 21\ngetblock ore e 35 6").json());

            // Markers, of every type under both its names.
            Live marks = base("markers");
            int id = 0;
            for(String type : mindustry.game.MapObjectives.allMarkerTypeNames){
                String simple = arc.util.Strings.capitalize(type);
                marks.run("makemarker " + type + " " + id + " " + (id + 3) + ".5 " + id + " 1\nmakemarker " + simple + " " + (id + 20) + " 4 5 0");
                for(LMarkerControl control : LMarkerControl.all){
                    if(control == LMarkerControl.remove || control == LMarkerControl.texture || control == LMarkerControl.flushText) continue;
                    marks.run("setmarker " + control.name() + " " + id + " 1 2.5 7").run("setmarker " + control.name() + " " + id + " 0 null -3").run("setmarker " + control.name() + " " + id + " null 6 1");
                }
                marks.run("setmarker color " + id + " %ff8040c0\nsetmarker colori " + id + " 2 %10203040\nsetmarker posi " + id + " 3 5 6\nsetmarker uvi " + id + " 1 0.25 0.5\nsetmarker posi " + id + " 9 5 6\nsetmarker posi " + id + " -1 5 6")
                    .run("print \"some text\"\nsetmarker flushText " + id + " 0").run("print \"more\"\nsetmarker flushText " + id + " 1").run("print \"router\"\nsetmarker texture " + id + " 1 0").run("setmarker texture " + id + " 0 @duo")
                    .run("setmarker texture " + id + " 0 \"error\"").run("setmarker texture " + id + " 0 null").run("setmarker texture " + id + " 0 5");
                id++;
            }
            marks.run("makemarker shape 1 9 9 0\nmakemarker shape 2 9 9 1\nmakemarker nothing 30 1 1 1\nmakemarker text -2 1 1 1").run("setmarker remove 0\nsetmarker remove 99\nsetmarker pos 99 1 2")
                .run("setmarker remove 2\nsetmarker remove 21\nsetmarker remove -2").run("print \"kept\"\nsetmarker flushText 99 1");
            out.add(marks.json());

            // Bullets, from every kind of content that has them.
            Live bullets = base("bullets");
            for(String from : new String[]{"@dagger 0", "@dagger 1", "@dagger 2", "@dagger 9", "@dagger -1", "@fortress 0", "@duo @copper", "@duo @graphite", "@duo @lead", "@duo 1", "@wave @water", "@wave @copper", "@sublimate @ozone", "@sublimate @water", "@arc 0", "@lancer 0", "@lustre 0",
                "@router 0", "null 0", "@copper 0", "@flare 0", "@ripple @graphite"}){
                bullets.run("bullet made " + from + " 10 11.5 30 @crux core 12 1.5 0.5 20 21").run("bullet made " + from + " 5 5 -45 null box -1 1 1 -1 -1").run("bullet made " + from + " 5 5 400 null null 0 0 2 null null");
            }
            out.add(bullets.json());

            // Waves.
            out.add(base("a wave of nothing").noWaves().run("spawnwave 10 10 1").run("spawnwave 10 10 0").json());
            int spot = arc.math.geom.Point2.pack(12, 13);
            out.add(base("waves").noWaves().group("dagger", 2, -1, -1).group("flare", 1, spot, 1).group("nova", 1, -1, -1, 1).group("atrax", 1, -1, -1, 2).run("spawnwave 12 13 0").run("spawnwave 13.9 13 0").run("spawnwave 12.9 13.5 0").json());

            // The next wave, from the spawn at (35, 6) and from the edges: some of it comes 20 ticks later.
            out.add(base("the next wave").noWaves().group("dagger", 2, -1, -1).group("flare", 1, -1, -1).group("mono", 1, -1, 1).run("spawnwave 1 1 1").tick(21).tick(60).run("spawnwave 1 1 1").tick(21).json());

            // Units.
            out.add(base("bound units").unit("mono", 9, 9, 1).unit("mono", 11, 9, 1).unit("poly", 9, 12, 1).unit("dagger", 20, 24, 2)
                .run("ubind @mono").run("ubind @mono").run("ubind @mono").run("ubind @poly\nset held @unit").run("ubind @mono").run("fetch unit a @crux 0 @dagger\nubind a").privileged(false)
                .run("ubind @dagger").run("ubind @flare").run("ubind @mono\nfetch unit a @crux 0 @dagger").rule("logicUnitControl", false).run("ubind @poly").run("ucontrol flag 3").rule("logicUnitControl", true).run("ucontrol flag 3").json());
            out.add(base("items").unit("mono", 9, 9, 1).run("ubind @mono").run("ucontrol itemTake core @copper 10").run("ucontrol itemTake core @copper 10").run("ucontrol itemTake core @copper 5").tick(89).run("ucontrol itemDrop box 4").tick(1).run("ucontrol itemDrop box 4").tick(90)
                .run("ucontrol itemTake core @lead 5").run("ucontrol itemDrop core 1").tick(90).run("ucontrol itemDrop @air").run("ucontrol itemTake core @lead 500").tick(90).run("ucontrol itemDrop core 500").tick(90).run("ucontrol itemTake box @lead 5")
                .rule("onlyDepositCore", true).run("ucontrol itemTake box @titanium 5").tick(90).run("ucontrol itemDrop box 5").run("ucontrol itemDrop core 5").json());
            out.add(base("building").unit("poly", 14, 10, 1).run("ubind @poly").run("ucontrol build 14 12 @router 0 @copper").run("ucontrol build 14 12 @router 0 core").run("ucontrol build 14.5 12.5 @copper-wall-large 5 0").run("ucontrol build 15 6 @router 0 0")
                .run("ucontrol deconstruct 15 6").run("ucontrol deconstruct 15 6").run("ucontrol deconstruct 16 7").run("ucontrol deconstruct 20 20").run("ucontrol build 14 12 @duo -1 0\nucontrol stop").privileged(false)
                .run("ucontrol build 14 12 @duo 1 0").run("ucontrol deconstruct 15 6").rule("logicUnitBuild", false).rule("logicUnitDeconstruct", false).run("ucontrol build 14 13 @duo 1 0").run("ucontrol deconstruct 14 9").json());
            out.add(base("payloads").unit("mega", 14, 9, 1).unit("dagger", 14.5f, 9, 1).run("ubind @mega").run("ucontrol payTake 1").run("ucontrol payTake 0").tick(90).run("ucontrol payTake 0").tick(90).run("ucontrol payDrop").run("ucontrol payDrop").tick(90)
                .run("ucontrol payDrop").tick(90).run("ucontrol payDrop").run("ucontrol payEnter").json());
            // Just in and just out of reach, and a plan with only one of its coordinates another.
            out.add(base("reach").unit("mega", 14, 9, 1).unit("dagger", 16.6f, 9, 1).run("ubind @mega").run("ucontrol payTake 1").tick(90).unit("dagger", 15.9f, 11.1f, 1).run("ucontrol payTake 1").tick(90).unit("dagger", 15.2f, 9, 1).run("ucontrol payTake 1").tick(90)
                .run("ucontrol build 14 12 @router 0 0").tick(1).run("ucontrol build 14 12 @router 0 0").tick(1).run("ucontrol build 14 13 @router 0 0").tick(1).run("ucontrol build 15 13 @router 0 0").tick(1).run("ucontrol build 15 13 @conveyor 0 0").tick(1)
                .run("ucontrol deconstruct 15 13").tick(1).run("ucontrol deconstruct 15 6").tick(1).run("ucontrol deconstruct 14 6").tick(1).run("ucontrol deconstruct 14 9").json());
            out.add(base("the unit is let go").unit("mono", 9, 9, 1).run("ubind @mono").run("ucontrol move 1 2").run("ucontrol unbind").run("ucontrol within 9 9 1 in").run("ucontrol within 12 9 1 in").run("ucontrol mine 13 13").run("ucontrol mine 1 1").run("ucontrol unbind").json());
            out.add(base("what a unit finds").unit("poly", 14, 10, 1).unit("dagger", 16, 12, 2).unit("flare", 18, 12, 2).health(15, 6, 10f).run("ubind @poly").run("ulocate building core 1 @copper x y f b").again().tick(1).again()
                .run("ulocate building core 0 @copper x y f b").run("ulocate damaged core 0 @copper x y f b").run("ulocate spawn core 0 @copper x y f b").run("ulocate ore core 0 @lead x y f b").run("ulocate ore core 0 @thorium x y f b").run("ulocate building factory 0 0 x y f b").run("ulocate building storage 0 0 x y f b").health(12, 6, 20f).health(15, 6, 100000f).run("ulocate damaged core 0 0 x y f b")
                .run("uradar enemy any any distance 0 1 u").again().run("uradar enemy flying any distance 0 0 u").run("uradar any any any maxHealth 0 1 u").run("uradar ally any any health 0 1 u").json());
            Live radars = armed("what a turret finds").unit("dagger", 13, 12, 2).unit("flare", 14, 12, 2).unit("mono", 9, 12, 1).unit("fortress", 11, 14, 2);
            Rand r = new Rand(88);
            for(int i = 0; i < 40; i++) radars.run("getblock building d 10 10\nradar " + targets(r) + " d " + (i % 2) + " u");
            // The same instruction, from one turret and then the other.
            radars.run("set x 10\nset y 10").run("getblock building d x y\nradar enemy any any distance d 1 u\nop sub x 38 x\nop sub y 34 y").again().again().tick(40).again().again();
            out.add(radars.again().tick(40).again().json());
            out.add(base("spawned units").run("spawn @dagger 12 12 45 @crux u 0").run("spawn @flare 12 12 45 @crux u 1").run("spawn @dagger 12 12 45 null u 0").run("spawn @router 12 12 45 @crux u 0").run("spawn @block 12 12 45 @crux u 0")
                .run("status false wet u 3\nfetch unit u @crux 0 @dagger\nstatus false burning u 3").run("explosion @sharded 12 12 5 20 1 1 0 0").tick(1).run("explosion @sharded 12 12 5 20 0 1 0 0").tick(1).run("query rect unit null 10 10 5 5\nsensor n @queries @size\nquery circle unit @crux 13 12 0.5 0\nsensor m @queries @size").units().json());

            out.add(base("effects").run("effect explosion 1 2 3 %ffaaff").run("effect warn 1.5 2.5 2000 %ff000080 @router").run("effect lightBlock 3 4 2000 %00ff00 @copper").run("effect placeBlock 3 4 2000 %00ff00").run("effect shootBig 3 4 2000.5 %123456 core").run("effect trail 3 4 -5 0 0")
                .run("effect nothing 3 4 5 %ffffff").json());

            // What a processor can't ask for: InputHandler's methods, called with these.
            out.add(base("remote calls").place("liquid-router", 24, 10, 1, 0).unit("mega", 14, 9, 1).unit("dagger", 16, 9, 1).unit("poly", 10, 9, 1)
                .call("setItem", "b12,6", "copper", "7").call("setItem", "null", "copper", "7").call("setItem", "b24,10", "copper", "7").call("setItems", "b12,6", "copper=3 lead=9").call("setItems", "null", "copper=3").call("setItems", "b24,10", "copper=3")
                .call("setTileItems", "titanium", "11", "12,6 24,10 6,6 1,1").call("setLiquid", "b24,10", "water", "8").call("setLiquid", "b12,6", "water", "8").call("setLiquid", "null", "water", "8").call("setLiquids", "b24,10", "oil=4 water=2.5")
                .call("setLiquids", "b12,6", "oil=4").call("setLiquids", "null", "oil=4").call("setTileLiquids", "slag", "3", "12,6 24,10 1,1").call("clearLiquids", "b12,6").call("clearLiquids", "null").call("clearLiquids", "b24,10")
                .call("takeItems", "b12,6", "titanium", "5", "u0").call("takeItems", "b12,6", "sand", "5", "u0").call("takeItems", "null", "titanium", "5", "u0").call("takeItems", "b12,6", "titanium", "5", "null").call("takeItems", "b12,6", "titanium", "500", "u2")
                .call("transferItemToUnit", "copper", "u1").tick(30).tick(60).call("transferItemToUnit", "copper", "null").tick(90)
                .call("transferItemTo", "u0", "titanium", "2", "b6,6").call("transferItemTo", "u0", "copper", "2", "b6,6").call("transferItemTo", "null", "copper", "0", "b6,6").call("transferItemTo", "u0", "titanium", "50", "b6,6").call("transferItemTo", "u0", "titanium", "1", "null")
                .call("transferItemTo", "u0", "null", "1", "b6,6").call("transferItemTo", "u0", "titanium", "1", "b24,10").tick(90).call("clearItems", "b24,10").call("clearItems", "null").call("clearItems", "b12,6").json());
            out.add(base("carrying").place("payload-conveyor", 24, 10, 1, 0).unit("mega", 14, 9, 1).unit("dagger", 16, 9, 1).unit("poly", 10, 9, 1).unit("dagger", 24, 10, 1).unit("dagger", 24, 10, 2).unit("nova", 9, 12, 1)
                .call("pickedUnitPayload", "u0", "null").call("pickedUnitPayload", "u0", "u1").call("payloadDropped", "u0", "18.5", "7").call("payloadDropped", "u2", "18.5", "7").call("payloadDropped", "u0", "18.5", "7").call("pickedUnitPayload", "u2", "u1")
                .call("pickedBuildPayload", "u0", "null", "true").call("pickedBuildPayload", "u0", "b15,6", "true").call("payloadDropped", "u0", "18", "7").call("pickedBuildPayload", "u0", "b6,6", "true").call("pickedBuildPayload", "u0", "b14,9", "false")
                .call("pickedBuildPayload", "u2", "b14,9", "false").call("pickedBuildPayload", "u2", "b14,9", "true").call("pickedBuildPayload", "u0", "b24,10", "false")
                .call("unitEnteredPayload", "u3", "null").call("unitEnteredPayload", "null", "b24,10").call("unitEnteredPayload", "u4", "b24,10").call("unitEnteredPayload", "u3", "b24,10").call("pickedBuildPayload", "u0", "b24,10", "false")
                .call("unitBuildingControlSelect", "null", "b24,10").call("unitBuildingControlSelect", "u4", "b24,10").call("unitBuildingControlSelect", "u5", "b24,10").call("unitBuildingControlSelect", "u2", "b12,6").json());
            out.add(base("entering").place("payload-conveyor", 24, 10, 1, 0).unit("nova", 24, 10, 1).unit("nova", 25, 10, 2).unit("mega", 9, 9, 1).run("ubind @nova").run("ucontrol payEnter").run("ucontrol payEnter").run("ubind @mega").run("ucontrol payEnter").run("ucontrol move 24 10\nucontrol payTake 0")
                .run("ucontrol payDrop").json());

            // Random programs on a team of units.
            String[] types = {"mono", "poly", "mega", "dagger", "nova", "alpha", "flare", "quad"};
            for(int n = 0; n < 40; n++){
                Rand rand = new Rand(900 + n);
                int[] at = {rand.random(8, 16), rand.random(7, 13)};
                String type = types[n % types.length];
                Live live = armed("random " + n).unit(type, at[0], at[1], 1).unit(types[rand.random(0, 7)], at[0] + 1, at[1], 1).unit("dagger", at[0] + 4, at[1] + 2, 2).health(15, 6, 20f).run("ubind @" + type);
                if(n % 4 == 3) live.privileged(false);
                for(int i = 0; i < 24; i++){
                    if(rand.chance(0.35)) live.tick(rand.random(40, 100));
                    live.run(line(rand, at));
                }
                out.add(live.json());
            }
        }finally{
            Mathf.rand = kept;
            Time.setDeltaProvider(() -> 1f);
            mindustry.gen.Groups.clear();
        }
        return "{\"sites\": " + list(out) + "}\n";
    }

    // The editor: upstream's LCanvas, LStatements' UI and LogicDialog, in a scene whose styles, icons and text are stand-ins
    // that carry their names. A state is a line of text; the file holds each different one once.

    static class Named extends arc.scene.style.TextureRegionDrawable{
        final String label;

        Named(String label){
            super(new arc.graphics.g2d.TextureRegion());
            this.label = label;
        }

        @Override
        public float imageSize(){
            return 32f;
        }
    }

    /** A bundle that notes the keys it was asked for and has. */
    static class Asked extends ObjectMap<String, String>{
        final TreeSet<String> keys = new TreeSet<>();

        @Override
        public String get(String key){
            String text = super.get(key);
            if(text != null) keys.add(key);
            return text;
        }

        @Override
        public String get(String key, String other){
            String text = get(key);
            return text == null ? other : text;
        }

        @Override
        public boolean containsKey(String key){
            boolean has = super.containsKey(key);
            if(has) keys.add(key);
            return has;
        }
    }

    /** What runs after the frame, and running it. */
    static final java.util.List<Runnable> posted = new ArrayList<>();

    static void runPosted(){
        while(!posted.isEmpty()) posted.remove(0).run();
    }

    static final int[] screen = {1300, 900};
    static final Asked asked = new Asked();
    static final IdentityHashMap<Object, String> contentIcons = new IdentityHashMap<>();
    static final LinkedHashMap<String, Integer> states = new LinkedHashMap<>();
    static arc.func.Cons<Color> picking;
    static Color shownColor;
    static arc.func.Cons<LogicFx.EffectEntry> choosing;

    static Object peek(Object from, Class<?> type, String name) throws Exception{
        java.lang.reflect.Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        return field.get(from);
    }

    static void poke(Object on, Class<?> type, String name, Object value) throws Exception{
        java.lang.reflect.Field field = type.getDeclaredField(name);
        field.setAccessible(true);
        field.set(on, value);
    }

    @SuppressWarnings("unchecked")
    static <T> T allocate(Class<T> type) throws Exception{
        java.lang.reflect.Field unsafe = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        unsafe.setAccessible(true);
        return (T)((sun.misc.Unsafe)unsafe.get(null)).allocateInstance(type);
    }

    /** Runs the job, and puts back the statics it changes: another lane's vectors may run after it. */
    static String restoring(Job job) throws Exception{
        LinkedHashMap<java.lang.reflect.Field, Object> before = new LinkedHashMap<>();
        for(Class<?> type : new Class<?>[]{Core.class, Vars.class, mindustry.gen.Icon.class, mindustry.gen.Tex.class, mindustry.ui.Styles.class, mindustry.ui.Fonts.class, mindustry.gen.Sounds.class}){
            for(var field : type.getDeclaredFields()){
                int modifiers = field.getModifiers();
                if(!java.lang.reflect.Modifier.isStatic(modifiers) || java.lang.reflect.Modifier.isFinal(modifiers)) continue;
                field.setAccessible(true);
                before.put(field, field.get(null));
            }
        }
        Rules rules = Vars.state.rules;
        GameState.State state = Vars.state.getState();
        HashMap<UnlockableContent, arc.graphics.g2d.TextureRegion> icons = new HashMap<>();
        for(var type : ContentType.all) Vars.content.getBy(type).each(c -> {
            if(c instanceof UnlockableContent u) icons.put(u, u.uiIcon);
        });
        try{
            return job.run();
        }finally{
            for(var entry : before.entrySet()) entry.getKey().set(null, entry.getValue());
            Vars.state.rules = rules;
            Vars.state.set(state);
            icons.forEach((content, icon) -> content.uiIcon = icon);
        }
    }

    static void scene() throws Exception{
        Core.graphics = new arc.mock.MockGraphics(){
            @Override
            public int getWidth(){
                return screen[0];
            }

            @Override
            public int getHeight(){
                return screen[1];
            }
        };
        Core.gl = Core.gl20 = new arc.mock.MockGL20();
        Core.input = new arc.mock.MockInput();
        Core.app = new arc.mock.MockApplication(){
            @Override
            public void post(Runnable task){
                posted.add(task);
            }
        };
        var data = new arc.graphics.g2d.Font.FontData();
        data.capHeight = 13f;
        data.lineHeight = 20f;
        data.down = -20f;
        for(char c = 32; c < 127; c++){
            var glyph = new arc.graphics.g2d.Font.Glyph();
            glyph.id = c;
            glyph.width = 8;
            glyph.height = 13;
            glyph.xadvance = 9;
            data.setGlyph(c, glyph);
        }
        Texture sheet = allocate(Texture.class);
        sheet.width = sheet.height = 256;
        Core.atlas = new arc.graphics.g2d.TextureAtlas();
        for(String name : new String[]{"white", "error"}) Core.atlas.addRegion(name, sheet, 0, 0, 1, 1);
        Core.atlas.setErrorRegion("error");
        var region = new arc.graphics.g2d.TextureRegion();
        region.texture = sheet;
        var font = new arc.graphics.g2d.Font(data, region, false);
        mindustry.ui.Fonts.outline = mindustry.ui.Fonts.def = font;

        for(Class<?> type : new Class<?>[]{mindustry.gen.Icon.class, mindustry.gen.Tex.class, mindustry.ui.Styles.class}){
            for(var field : type.getDeclaredFields()){
                if(!java.lang.reflect.Modifier.isStatic(field.getModifiers())) continue;
                field.setAccessible(true);
                Object value;
                if(field.getType().isAssignableFrom(Named.class)){
                    value = new Named(field.getName());
                }else if(field.getType().getSimpleName().endsWith("Style")){
                    value = field.getType().getConstructor().newInstance();
                    for(var part : field.getType().getFields()){
                        if(java.lang.reflect.Modifier.isStatic(part.getModifiers())) continue;
                        if(part.getType() == arc.graphics.g2d.Font.class) part.set(value, font);
                        if(part.getName().equals("fontColor") || part.getName().equals("titleFontColor")) part.set(value, Color.white);
                        if(part.getName().equals("up") || value instanceof arc.scene.ui.TextField.TextFieldStyle && part.getName().equals("background")){
                            part.set(value, new Named(field.getName()));
                        }
                    }
                }else continue;
                field.set(null, value);
            }
        }

        Core.scene = new arc.scene.Scene();
        Core.scene.addStyle(arc.scene.ui.Button.ButtonStyle.class, mindustry.ui.Styles.defaultb);
        Core.scene.addStyle(arc.scene.ui.TextButton.TextButtonStyle.class, mindustry.ui.Styles.defaultt);
        Core.scene.addStyle(arc.scene.ui.ImageButton.ImageButtonStyle.class, mindustry.ui.Styles.defaulti);
        Core.scene.addStyle(arc.scene.ui.ScrollPane.ScrollPaneStyle.class, mindustry.ui.Styles.defaultPane);
        Core.scene.addStyle(arc.scene.ui.Slider.SliderStyle.class, mindustry.ui.Styles.defaultSlider);
        Core.scene.addStyle(arc.scene.ui.Label.LabelStyle.class, mindustry.ui.Styles.defaultLabel);
        Core.scene.addStyle(arc.scene.ui.TextField.TextFieldStyle.class, mindustry.ui.Styles.defaultField);
        Core.scene.addStyle(arc.scene.ui.CheckBox.CheckBoxStyle.class, mindustry.ui.Styles.defaultCheck);
        Core.scene.addStyle(arc.scene.ui.Dialog.DialogStyle.class, mindustry.ui.Styles.defaultDialog);

        // The real bundle's keys, each with its last word in capitals for text, so that a translation tells itself from the name.
        var keys = arc.util.I18NBundle.createBundle(new arc.files.Fi(System.getProperty("user.dir")).parent().child("assets/bundles/bundle"), Locale.ENGLISH);
        for(String key : keys.getKeys()) asked.put(key, key.substring(key.lastIndexOf('.') + 1).toUpperCase(Locale.ROOT));
        Core.bundle = arc.util.I18NBundle.createEmptyBundle();
        Core.bundle.setProperties(asked);
        asked.keys.clear();

        for(var type : new ContentType[]{ContentType.item, ContentType.liquid, ContentType.unit, ContentType.block, ContentType.status}){
            for(var content : Vars.content.<UnlockableContent>getBy(type)){
                content.uiIcon = new arc.graphics.g2d.TextureRegion();
                contentIcons.put(content.uiIcon, content.name);
            }
        }

        Vars.ui = allocate(UI.class);
        Vars.ui.picker = new mindustry.ui.dialogs.ColorPicker(){
            @Override
            public void show(Color color, arc.func.Cons<Color> consumer){
                shownColor = color.cpy();
                picking = consumer;
            }
        };
        Vars.ui.effects = new mindustry.ui.dialogs.EffectsDialog(){
            @Override
            public arc.scene.ui.Dialog show(arc.func.Cons<LogicFx.EffectEntry> listener){
                choosing = listener;
                return this;
            }
        };
        Vars.ui.logic = new LogicDialog();
    }

    static String drawable(Object drawable){
        if(drawable == null) return "-";
        if(drawable instanceof Named n) return n.label;
        if(drawable instanceof arc.scene.style.TextureRegionDrawable t && contentIcons.containsKey(t.getRegion())) return contentIcons.get(t.getRegion());
        return "?";
    }

    static String number(float f){
        return f == Float.NEGATIVE_INFINITY ? "-" : f == (int)f ? (int)f + "" : f + "";
    }

    static String numbers(Object from, Class<?> type, String... names) throws Exception{
        StringJoiner out = new StringJoiner(",");
        for(String name : names){
            Object value = peek(from, type, name);
            out.add(value instanceof Float f ? number(f) : value instanceof Boolean b ? (b ? "1" : "0") : value.toString());
        }
        return out.toString();
    }

    static String tip(arc.scene.Element e){
        for(var listener : e.getListeners()){
            if(listener instanceof arc.scene.ui.Tooltip t){
                return "^" + ((arc.scene.ui.Label)t.container.getChildren().first()).getText();
            }
        }
        return "";
    }

    /** An element and all in it: its kind, what it shows, and its cells. */
    static void element(StringBuilder out, arc.scene.Element e) throws Exception{
        Class<?> table = arc.scene.ui.layout.Table.class;
        if(e == null){
            out.append("none");
        }else if(e instanceof LCanvas.JumpButton){
            out.append("jump");
        }else if(e instanceof arc.scene.ui.ImageButton b){
            var image = b.getImageCell();
            out.append("imageButton ").append(drawable(b.getStyle().imageUp)).append(' ').append(drawable(b.getStyle().up)).append(' ')
                .append(number(((Float)peek(image, arc.scene.ui.layout.Cell.class, "maxWidth"))));
        }else if(e instanceof arc.scene.ui.TextButton b){
            var first = b.getCells().first().get();
            out.append("textButton ").append(quote(b.getText().toString())).append((Boolean)peek(b.getLabel(), arc.scene.ui.Label.class, "wrap") ? " wrap " : " ").append(drawable(b.getStyle().up)).append(' ')
                .append(first instanceof arc.scene.ui.Image i ? drawable(i.getDrawable()) : "-");
            if((Integer)peek(b.getLabel(), arc.scene.ui.Label.class, "labelAlign") == arc.util.Align.left) out.append(" left ").append(numbers(b.getLabelCell(), arc.scene.ui.layout.Cell.class, "padLeft"));
        }else if(e instanceof arc.scene.ui.TextField f){
            out.append(e instanceof arc.scene.ui.TextArea ? "area " : "field ").append(quote(f.getText())).append(' ').append(drawable(f.getStyle().background));
        }else if(e instanceof arc.scene.ui.Label l){
            out.append("label ").append(quote(l.getText().toString())).append(' ').append(peek(l, arc.scene.ui.Label.class, "labelAlign"))
                .append(' ').append((Boolean)peek(l, arc.scene.ui.Label.class, "wrap") ? 1 : 0);
        }else if(e instanceof arc.scene.ui.Image i){
            out.append("image ").append(drawable(i.getDrawable()));
        }else if(e instanceof arc.scene.ui.layout.Table t){
            out.append(e instanceof arc.scene.ui.Button b ? "button " + drawable(b.getStyle().up) : e instanceof arc.scene.ui.layout.WrapTable ? "wrap" : "table");
            out.append(' ').append(numbers(t, table, "marginTop", "marginLeft", "marginBot", "marginRight", "align").replace("-,-,-,-,", ""));
        }else if(e instanceof arc.scene.ui.layout.Stack){
            out.append("stack");
        }else{
            out.append("element");
        }
        if(e == null) return;
        if(!e.color.equals(Color.white)) out.append(" #").append(e.color);
        if(e instanceof arc.scene.ui.Button b && !(e instanceof LCanvas.JumpButton)) out.append(b.isChecked() ? " on" : "").append(b.isDisabled() ? " off" : "");
        out.append(tip(e));
        if(e instanceof arc.scene.ui.layout.Stack s){
            out.append('{');
            for(var child : s.getChildren()) element(out, child);
            out.append('}');
        }else if(e instanceof arc.scene.ui.layout.Table t && !(e instanceof arc.scene.ui.ImageButton) && !(e instanceof arc.scene.ui.TextButton)){
            Class<?> type = arc.scene.ui.layout.Cell.class;
            out.append('{');
            for(int i = 0; i < t.getCells().size; i++){
                var cell = t.getCells().get(i);
                out.append(numbers(cell, type, "minWidth", "minHeight", "maxWidth", "maxHeight", "padTop", "padLeft", "padBottom", "padRight",
                    "fillX", "fillY", "expandX", "expandY", "align", "colspan", "uniformX").replace("-,-,-,-,0,0,0,0,0,0,0,0,0,1,0", "").replace(",0,0,0,0,0,1,0", "*")).append(cell.isEndRow() && !ended(t, i) ? "/ " : " ");
                element(out, cell.get());
                out.append(';');
            }
            out.append('}');
        }
    }

    /** Whether the row after the cell at i was ended by a layout, not by the statement. */
    static boolean ended(arc.scene.ui.layout.Table t, int i) throws Exception{
        return i == t.getCells().size - 1 && (Boolean)peek(t, arc.scene.ui.layout.Table.class, "implicitEndRow");
    }

    static String element(arc.scene.Element e) throws Exception{
        StringBuilder out = new StringBuilder();
        element(out, e);
        return out.toString();
    }

    static int state(String text){
        return states.computeIfAbsent(text, t -> states.size());
    }

    /** The buttons, or the text fields, of an element, in order. */
    static <T> java.util.List<T> all(Class<T> type, arc.scene.Element in){
        java.util.List<T> out = new ArrayList<>();
        if(type.isInstance(in)){
            if(!(in instanceof LCanvas.JumpButton)) out.add(type.cast(in));
            return out;
        }
        if(in instanceof arc.scene.ui.ScrollPane p) return all(type, p.getWidget());
        if(in instanceof arc.scene.Group g) for(var child : g.getChildren()) out.addAll(all(type, child));
        return out;
    }

    static LCanvas canvas() throws Exception{
        return (LCanvas)peek(null, LCanvas.class, "canvas");
    }

    static arc.scene.Element popup;

    /** The body of a statement, which is its second cell. */
    static arc.scene.ui.layout.Table body(LCanvas.StatementElem e){
        return (arc.scene.ui.layout.Table)e.getCells().get(1).get();
    }

    /** A click on a button, and the popup it opened, or whether it closed the one that was open. */
    static void click(arc.scene.ui.Button button){
        int before = Core.scene.root.getChildren().size;
        button.fireClick();
        if(Core.scene.root.getChildren().size > before){
            popup = Core.scene.root.getChildren().peek();
            popup.clearActions();
        }else if(popup != null && popup.hasActions()){
            popup = null;
        }
        if(popup == null) closePopup();
    }

    /** Takes away all that's over the editor. */
    static void closePopup(){
        popup = null;
        while(Core.scene.root.getChildren().size > 1) Core.scene.root.getChildren().peek().remove();
    }

    /** Puts the dialog that the canvas is in on the scene, or takes it off: a popup goes once its button isn't on one. */
    static void onScene(boolean on) throws Exception{
        arc.scene.Element top = canvas();
        while(top.parent != null && top.parent != Core.scene.root) top = top.parent;
        Core.scene.root.clearChildren();
        if(on) Core.scene.root.addChild(top);
    }

    static final String[] TYPED = {"x1", "", ";", "\"a b\"", "a b#c;d\"e", "12.5", "%ff00aa", "@copper", "\"q\\n\\z\"", "@status-burning", "@status-boss", "@bottomLeft", "%zz", "%00ff0080", "shootDuo"};

    static String after(LCanvas.StatementElem e, String did) throws Exception{
        runPosted();
        e.act(0f);
        StringBuilder code = new StringBuilder();
        e.st.saveUI();
        e.st.write(code);
        String shown = "null";
        if(popup != null){
            var content = ((arc.scene.ui.ScrollPane)((arc.scene.ui.layout.Table)popup).getCells().first().get()).getWidget();
            content.act(0f);
            shown = "" + state(element(content));
        }
        return "[" + did + ", " + state(element(body(e))) + ", " + shown + ", " + quote(code.toString()) + "]";
    }

    /** Opens the button's popup, and picks from it until it closes. */
    static void choose(java.util.List<String> steps, LCanvas.StatementElem e, int at, int option, Rand r) throws Exception{
        click(all(arc.scene.ui.Button.class, body(e)).get(at));
        if(picking != null){
            // Twice: the second time, it shows the color it has.
            for(int i = 0; i < 2; i++){
                String was = shownColor.toString();
                Color color = new Color();
                color.set(r.random(1f), r.random(1f), r.random(1f), r.chance(0.5) ? 1f : r.random(0.9f));
                color.set(color.rgba());
                var consumer = picking;
                picking = null;
                consumer.get(color);
                steps.add(after(e, "\"color\", " + at + ", " + quote(was) + ", " + quote(color.toString())));
                if(i == 0) click(all(arc.scene.ui.Button.class, body(e)).get(at));
            }
            picking = null;
            return;
        }
        if(choosing != null){
            Seq<LogicFx.EffectEntry> entries = new Seq<>();
            for(var known : LogicFx.entries()) entries.add(known);
            int entry = option >= 0 ? option % entries.size : r.random(entries.size - 1);
            var consumer = choosing;
            choosing = null;
            consumer.get(entries.get(entry));
            steps.add(after(e, "\"effect\", " + at + ", " + entry));
            return;
        }
        steps.add(after(e, "\"open\", " + at));
        for(int i = 0; i < 4 && popup != null; i++){
            var options = all(arc.scene.ui.Button.class, popup);
            int pick = i == 0 && option >= 0 ? option % options.size() : r.random(options.size() - 1);
            click(options.get(pick));
            steps.add(after(e, "\"pick\", " + pick));
        }
        if(popup != null){
            hide();
            steps.add(after(e, "\"hide\""));
        }
    }

    /** A touch outside the popup, on what lies under it. */
    static void hide(){
        for(var listener : Core.scene.root.getChildren().get(1).getListeners()){
            if(listener instanceof arc.scene.event.InputListener i) i.touchDown(new arc.scene.event.InputEvent(), 0f, 0f, 0, arc.input.KeyCode.mouseLeft);
        }
        if(!popup.hasActions()) throw new IllegalStateException("the popup is still there");
        closePopup();
    }

    /** A sound that notes what it's asked. One whose name has an odd length has ended by the time anyone looks. */
    static class Heard extends arc.audio.Sound{
        final String name;
        boolean playing;

        Heard(String name){
            this.name = name;
        }

        @Override
        public int play(float volume, float pitch, float pan, boolean loop, boolean checkFrame, arc.audio.AudioBus bus){
            heard.add(name + " " + number(volume) + " " + number(pitch) + " " + number(pan) + " " + loop + " " + checkFrame + " " + (bus == Vars.control.sound.uiBus ? "ui" : "another bus"));
            playing = name.length() % 2 == 0;
            return 1;
        }

        @Override
        public int countPlaying(){
            return playing ? 1 : 0;
        }

        @Override
        public void stop(){
            heard.add(name + " stop");
            playing = false;
        }
    }

    static final java.util.List<String> heard = new ArrayList<>();

    /** Sounds in folders, in none, with the same name, and two that the list leaves out. */
    static final String[] SOUND_FILES = {"sounds/shoot/shootDuo.ogg", "sounds/ui/uiButton.ogg", "sounds/shoot/shootArc.ogg", "sounds/loops/loopFire.mp3", "dp-beep", "dp-a_song.ogg", "sounds\\ui\\back.ogg", "loops/loopHum.ogg", "shoot.ogg",
        "sounds/ui/Zap.ogg", "sounds/explosions/a.b.ogg", "/top.ogg", "sounds/explosions/boom.ogg", "sounds/none.ogg", "sounds/nofile.ogg"};

    static void soundFiles() throws Exception{
        ObjectMap<String, arc.audio.Sound> files = new ObjectMap<>();
        for(String path : SOUND_FILES){
            var sound = new Heard(path);
            if(!path.contains("nofile")) sound.file = new arc.files.Fi(path);
            files.put(path, sound);
        }
        mindustry.gen.Sounds.uiButton = files.get("sounds/ui/uiButton.ogg");
        mindustry.gen.Sounds.none = files.get("sounds/none.ogg");
        Core.assets = new arc.assets.AssetManager(arc.files.Fi::new){
            @SuppressWarnings("unchecked")
            @Override
            public synchronized <T> Seq<ObjectMap.Entry<String, T>> getAllEntries(Class<T> type, Seq<ObjectMap.Entry<String, T>> out){
                for(String path : SOUND_FILES){
                    var entry = new ObjectMap.Entry<String, T>();
                    entry.key = path;
                    entry.value = (T)files.get(path);
                    out.add(entry);
                }
                return out;
            }
        };
        Vars.control = allocate(Control.class);
        var control = allocate(mindustry.audio.SoundControl.class);
        control.uiBus = allocate(arc.audio.AudioBus.class);
        poke(Vars.control, Control.class, "sound", control);
        poke(null, LStatements.PlaySoundStatement.class, "lastPreview", null);
        heard.clear();
    }


    static String statement(LStatement st, int width, boolean privileged, Rand r) throws Exception{
        LCanvas canvas = canvas();
        canvas.clearStatements();
        canvas.add(st);
        var e = (LCanvas.StatementElem)canvas.statements.getChildren().first();
        java.util.List<String> steps = new ArrayList<>();
        soundFiles();
        onScene(true);
        steps.add(after(e, "\"new\""));
        int options = 1;
        for(int option = 0; option < options; option++){
            int buttons = all(arc.scene.ui.Button.class, body(e)).size();
            for(int at = 0; at < buttons; at++){
                buttons = all(arc.scene.ui.Button.class, body(e)).size();
                if(at >= buttons) continue;
                if(at == 0 && option == 0){
                    // How many there are to pick from.
                    click(all(arc.scene.ui.Button.class, body(e)).get(0));
                    options = choosing != null || st instanceof LStatements.PlaySoundStatement ? 45 : popup == null ? 3 : Math.min(all(arc.scene.ui.Button.class, popup).size(), 45);
                    picking = null;
                    choosing = null;
                    steps.add(after(e, "\"open\", 0"));
                    if(popup != null){
                        hide();
                        steps.add(after(e, "\"hide\""));
                    }
                }
                choose(steps, e, at, at == 0 ? option : -1, r);
                buttons = all(arc.scene.ui.Button.class, body(e)).size();
            }
            for(int at = 0; option % 4 == 0 && at < all(arc.scene.ui.TextField.class, body(e)).size(); at++){
                var field = all(arc.scene.ui.TextField.class, body(e)).get(at);
                String text = TYPED[r.random(TYPED.length - 1)];
                field.setProgrammaticChangeEvents(true);
                field.setText(text);
                field.setProgrammaticChangeEvents(false);
                steps.add(after(e, "\"type\", " + at + ", " + quote(text)));
            }
        }
        onScene(false);
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(String step : steps) out.add(step);
        return "{\"statement\": " + quote(st.getClass().getSimpleName()) + ", \"width\": " + width + ", \"title\": " + quote(element(e.getCells().first().get()))
            + (heard.isEmpty() ? "" : ", \"heard\": " + list(heard.stream().map(VectorsSystems::quote).toList())) + ", \"steps\": " + out + "}";
    }

    static String editor() throws Exception{
        Vars.state.rules = new Rules();
        scene();
        Rand r = new Rand(2024);
        java.util.List<String> statements = new ArrayList<>();
        int[] widths = {800, 1300, 2200};
        int n = 0;
        var provs = mindustry.gen.LogicIO.allStatements.copy();
        for(int round = 0; round < 2; round++){
            for(var prov : provs){
                screen[0] = widths[(n + round) % 3];
                Core.settings.put("logiclocalization", round == 0 || n % 4 != 0);
                Vars.state.rules.logicUnitBuild = n % 3 != 0;
                Vars.state.rules.logicUnitDeconstruct = n % 2 != 0;
                var st = prov.get();
                // The list of sounds is narrower on a narrow screen.
                if(round == 1 && st instanceof LStatements.PlaySoundStatement) screen[0] = 400;
                canvas().rebuild();
                statements.add(statement(st, screen[0], true, r));
                n++;
            }
        }
        java.util.List<String> sessions = new ArrayList<>();
        Core.settings.put("logiclocalization", true);
        for(int i = 0; i < 16; i++) sessions.add(session(i, r));
        String kinds = kinds(), rows = globalRows();
        StringJoiner bundle = new StringJoiner(", ", "{", "}");
        for(String key : asked.keys) bundle.add(quote(key) + ": " + quote(asked.get(key)));
        return "{\"bundle\": " + bundle + ",\n\"sounds\": " + list(Arrays.stream(SOUND_FILES).map(VectorsSystems::quote).toList()) + ",\n\"states\": " + list(states.keySet().stream().map(VectorsSystems::quote).toList())
            + ",\n\"sanitized\": " + sanitized() + ",\n\"kinds\": " + kinds + ",\n\"globals\": " + rows + ",\n\"sessions\": " + list(sessions) + ",\n\"statements\": " + list(statements) + "}\n";
    }

    // The dialog and the canvas.

    static String stamp(float f){
        return Integer.toHexString(Float.floatToRawIntBits(f));
    }

    static arc.scene.event.InputListener listener(arc.scene.Element e){
        for(var l : e.getListeners()){
            if(l instanceof arc.scene.event.InputListener i && l.getClass().isAnonymousClass() && !(l instanceof arc.scene.event.ClickListener) && l.getClass().getName().contains("LCanvas")) return i;
        }
        throw new IllegalStateException("no listener on " + e);
    }

    static LCanvas.StatementElem elem(int i) throws Exception{
        return (LCanvas.StatementElem)canvas().statements.getChildren().get(i);
    }

    static java.util.List<LCanvas.JumpButton> jumps(arc.scene.Element in){
        java.util.List<LCanvas.JumpButton> out = new ArrayList<>();
        if(in instanceof LCanvas.JumpButton b) out.add(b);
        else if(in instanceof arc.scene.Group g) for(var child : g.getChildren()) out.addAll(jumps(child));
        return out;
    }

    static class Drawn extends RuntimeException{
    }

    /** Where the canvas shows that a dragged statement will go. */
    static String placement(LCanvas canvas) throws Exception{
        String[] place = {""};
        if(peek(canvas, LCanvas.class, "dragging") == null) return "";
        mindustry.gen.Tex.pane = new Named("pane"){
            @Override
            public void draw(float x, float y, float width, float height){
                place[0] = stamp(x) + " " + stamp(y) + " " + stamp(width) + " " + stamp(height);
                throw new Drawn();
            }
        };
        Core.batch = new Blank();
        try{
            canvas.statements.draw();
        }catch(Drawn ignored){
        }
        Core.batch = null;
        return place[0];
    }

    /** A batch that draws nothing. */
    static class Blank extends arc.graphics.g2d.Batch{
        @Override
        protected void draw(Texture texture, float[] v, int offset, int count){
        }

        @Override
        protected void draw(arc.graphics.g2d.TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
        }

        @Override
        protected void flush(){
        }
    }

    /** The text, or if it is a full canvas's, its end. */
    static String end(String text){
        return text.length() > 20000 ? text.substring(text.length() - 1000) : text;
    }

    /** Lays the canvas out until nothing moves, and gives all it holds. ends are where a curve is drawn from and to. */
    static String canvasState(String did, float[] ends) throws Exception{
        runPosted();
        LCanvas canvas = canvas();
        var statements = canvas.statements;
        for(int i = 0; i < 3; i++){
            for(var e : statements.getChildren().copy()) e.act(0f);
            statements.invalidate();
            statements.validate();
        }
        // Each height, and how many statements in a row have it.
        StringJoiner heights = new StringJoiner(" ", "\"", "\"");
        var children = statements.getChildren();
        for(int i = 0, from = 0; i < children.size; i++){
            if(i + 1 < children.size && children.get(i + 1).getPrefHeight() == children.get(i).getPrefHeight()) continue;
            heights.add(stamp(children.get(i).getPrefHeight()) + "*" + (i + 1 - from));
            from = i + 1;
        }
        statements.invalidate();
        statements.validate();
        for(var e : statements.getChildren()) e.act(0f);

        StringJoiner rows = new StringJoiner(" ");
        for(var child : statements.getChildren()){
            var e = (LCanvas.StatementElem)child;
            var title = (arc.scene.ui.layout.Table)e.getCells().first().get();
            rows.add(e.index + ":" + stamp(e.y) + ":" + stamp(e.getHeight()) + ":" + stamp(e.translation.x) + ":" + stamp(e.translation.y) + ":"
                + ((arc.scene.ui.Label)title.getCells().first().get()).getText().toString().replace(' ', '_') + ":"
                + ((arc.scene.ui.Label)title.getCells().get(2).get()).getText());
        }
        StringJoiner curves = new StringJoiner(" ");
        for(var child : statements.jumps.getChildren()){
            var curve = (LCanvas.JumpCurve)child;
            Core.batch = new Blank();
            curve.drawCurve(ends[0], ends[1], ends[2], ends[3]);
            Core.batch = null;
            FloatSeq line = (FloatSeq)peek(null, arc.graphics.g2d.Lines.class, "floatBuilder");
            StringBuilder points = new StringBuilder();
            for(int i = 0; i < line.size; i++) points.append(',').append(stamp(line.get(i)));
            curves.add(curve.button.elem.index + ":" + curve.predHeight + ":" + curve.jumpUIBegin + ":" + curve.jumpUIEnd + ":" + (curve.flipped ? 1 : 0)
                + ":" + points.substring(1));
        }
        return "{\"did\": [" + did + "], \"heights\": " + heights + ", \"placement\": " + quote(placement(canvas)) + ", \"ends\": \"" + stamp(ends[0]) + " " + stamp(ends[1]) + " " + stamp(ends[2]) + " " + stamp(ends[3])
            + "\", \"size\": \"" + stamp(statements.getWidth()) + " " + stamp(statements.getHeight()) + " " + stamp((Float)peek(canvas, LCanvas.class, "targetWidth"))
            + " " + peek(statements, LCanvas.DragLayout.class, "insertPosition") + "\", \"rows\": " + quote(end(rows.toString())) + ", \"curves\": " + quote(end(curves.toString())) + ", \"code\": " + quote(end(canvas.save())) + "}";
    }

    /** The dialog to add a statement: its list, a line for a category and a line for a button. */
    static String adding(arc.scene.ui.Dialog dialog) throws Exception{
        var table = (arc.scene.ui.layout.Table)dialog.cont.getCells().first().get();
        var list = (arc.scene.ui.layout.Table)((arc.scene.ui.ScrollPane)table.getCells().get(1).get()).getWidget();
        StringBuilder out = new StringBuilder();
        for(var cell : list.getCells()){
            var part = (arc.scene.ui.layout.Table)cell.get();
            if(part.name == null){
                for(var e : part.getChildren()){
                    if(e instanceof arc.scene.ui.Label l) out.append("= ").append(l.getText()).append(tip(l));
                    else if(e.getHeight() >= 0 && drawable(((arc.scene.ui.Image)e).getDrawable()).equals("whiteui")) out.append('\n');
                    else out.append(drawable(((arc.scene.ui.Image)e).getDrawable())).append(' ');
                }
            }else{
                for(var e : part.getChildren()){
                    var b = (arc.scene.ui.TextButton)e;
                    out.append(part.name).append(' ').append(b.getText()).append(' ').append(b.getStyle().fontColor).append(tip(b)).append('\n');
                }
            }
        }
        return out.toString();
    }

    static arc.scene.ui.Dialog top(){
        return (arc.scene.ui.Dialog)Core.scene.root.getChildren().peek();
    }

    static String session(int n, Rand r) throws Exception{
        LogicDialog dialog = Vars.ui.logic;
        boolean privileged = n % 3 == 2;
        screen[0] = n % 2 == 0 ? 1300 : 800;
        screen[1] = 900;
        Vars.state.rules.logicUnitControl = n % 5 != 0;
        Vars.state.set(n % 4 == 0 ? GameState.State.menu : n % 4 == 1 ? GameState.State.paused : GameState.State.playing);
        String paused = Vars.state.getState().name();
        StringBuilder code = new StringBuilder();
        int lines = 4 + r.random(8);
        for(int i = 0; i < lines; i++){
            code.append(r.chance(0.6) ? "jump " + r.random(-1, lines) + " " + ConditionOp.all[r.random(ConditionOp.all.length - 1)].name() + " x " + i
                : pick(r, "set x " + i, "print \"a\"", "op add x x 1", "end", "sensor a b @health", "nonsense", "setrate 5", "draw color 1 2 3 4 0 0", "ubind @flare")).append('\n');
        }
        if(n == 7) code.append("jump 5 always 1 2\n".repeat(LExecutor.maxInstructions + 3 - lines));
        String source = code.toString();
        String[] got = {null};
        LExecutor executor = new LExecutor();
        executor.load(LAssembler.assemble(source, privileged));
        for(int i = 0; i < 20; i++) executor.runOnce();
        dialog.show(source, executor, privileged, result -> got[0] = result);
        dialog.clearActions();
        paused += " " + Vars.state.getState().name();

        java.util.List<String> steps = new ArrayList<>();
        java.util.List<String> added = new ArrayList<>();
        steps.add(canvasState("\"show\"", new float[]{0, 0, 10, 50}));
        int total = n == 7 ? 6 : 26;
        for(int k = 0; k < total; k++){
            LCanvas canvas = canvas();
            int size = canvas.statements.getChildren().size;
            int what = n == 7 ? new int[]{3, 0, 4, 0, 3, 3}[k] : size == 0 ? 0 : r.random(9);
            float[] ends = {r.random(400f), r.random(400f), r.random(400f), r.chance(0.2) ? 0 : r.random(400f)};
            if(what <= 1){
                int at = size == 0 ? -1 : r.random(-1, size - 1);
                if(at == -1){
                    if(size >= LExecutor.maxInstructions) at = 0;
                }
                String did = "\"add\", " + at;
                if(at == -1) dialog.showAddDialog();
                else ((arc.scene.ui.Button)((arc.scene.ui.layout.Table)elem(at).getCells().first().get()).getCells().get(3).get()).fireClick();
                if(Core.scene.root.getChildren().size < 2 && top() == dialog){
                    steps.add(canvasState(did + ", \"full\"", ends));
                    continue;
                }
                runPosted();
                var box = top();
                String text = pick(r, "", "", "u", "set", "SE", "radar", "zzz", "o", "unit r", "jum", ".", "%a");
                var table = (arc.scene.ui.layout.Table)box.cont.getCells().first().get();
                var field = all(arc.scene.ui.TextField.class, table.getCells().first().get()).get(0);
                field.setProgrammaticChangeEvents(true);
                field.setText(text);
                did += ", " + quote(text) + ", " + state(adding(box));
                var options = all(arc.scene.ui.Button.class, table.getCells().get(1).get());
                if(options.isEmpty() || r.chance(0.4)){
                    did += ", \"enter\"";
                    for(var l : field.getListeners().copy()){
                        if(l instanceof arc.scene.event.InputListener i && l.getClass().getName().startsWith("arc.scene.Element")) i.keyDown(new arc.scene.event.InputEvent(), arc.input.KeyCode.enter);
                    }
                }else{
                    int pick = r.random(options.size() - 1);
                    did += ", " + pick;
                    options.get(pick).fireClick();
                }
                box.hide((arc.scene.Action)null);
                steps.add(canvasState(did, ends));
            }else if(what == 2 || what == 8){
                int at = r.random(size - 1);
                ((arc.scene.ui.Button)((arc.scene.ui.layout.Table)elem(at).getCells().first().get()).getCells().get(5).get()).fireClick();
                steps.add(canvasState("\"remove\", " + at, ends));
            }else if(what == 3){
                int at = r.random(size - 1);
                elem(at).copy();
                steps.add(canvasState("\"copy\", " + at, ends));
            }else if(what == 4 || what == 5){
                // A drag, in the statements' coordinates.
                int at = r.random(size - 1);
                var e = elem(at);
                var title = e.getCells().first().get();
                var drag = listener(title);
                var event = new arc.scene.event.InputEvent();
                event.targetActor = title;
                float x = r.random(100f), y = r.random(20f);
                var v = e.localToParentCoordinates(new arc.math.geom.Vec2(x, y));
                String did = "\"down\", " + at + ", \"" + stamp(v.x) + " " + stamp(v.y) + "\"";
                drag.touchDown(event, x, y, 0, arc.input.KeyCode.mouseLeft);
                steps.add(canvasState(did, ends));
                for(int m = 0; m < 3; m++){
                    x += r.random(-30f, 30f);
                    y += r.random(-300f, 300f);
                    v = e.localToParentCoordinates(new arc.math.geom.Vec2(x, y));
                    did = "\"dragged\", \"" + stamp(v.x) + " " + stamp(v.y) + "\"";
                    drag.touchDragged(event, x, y, 0);
                    steps.add(canvasState(did, ends));
                }
                drag.touchUp(event, x, y, 0, arc.input.KeyCode.mouseLeft);
                steps.add(canvasState("\"up\"", ends));
            }else if(what == 6 || what == 9){
                int at = -1;
                for(int i = 0, from = r.random(size - 1); i < size; i++) if(!jumps(elem((from + i) % size)).isEmpty()){
                    at = (from + i) % size;
                    break;
                }
                if(at == -1) continue;
                var button = jumps(elem(at)).get(0);
                var touch = listener(button);
                touch.touchDown(null, 3f, 4f, 0, arc.input.KeyCode.mouseLeft);
                steps.add(canvasState("\"jumpdown\", " + at, ends));
                int to = r.random(-1, size - 1);
                poke(canvas, LCanvas.class, "hovered", to == -1 ? null : elem(to));
                touch.touchUp(null, 3f, 4f, 0, arc.input.KeyCode.mouseLeft);
                poke(canvas, LCanvas.class, "hovered", null);
                steps.add(canvasState("\"jumpup\", " + at + ", " + to, ends));
            }else{
                screen[0] = pick(r, "700", "1000", "1079", "1081", "1300", "2200").length() == 3 ? 700 + r.random(380) : 1000 + r.random(1200);
                screen[1] = 700 + r.random(500);
                Events.fire(new EventType.ResizeEvent());
                steps.add(canvasState("\"resize\", " + screen[0] + ", " + screen[1], ends));
            }
        }

        StringJoiner variables = new StringJoiner(",\n", "[\n", "\n]");
        if(!Vars.state.isMenu()){
            ((arc.scene.ui.Button)dialog.buttons.find("variables")).fireClick();
            paused += " " + Vars.state.getState().name();
            var box = top();
            var pane = ((arc.scene.ui.ScrollPane)box.cont.getCells().first().get()).getWidget();
            pane.act(1f);
            var labels = all(arc.scene.ui.Label.class, pane);
            var images = all(arc.scene.ui.Image.class, pane);
            for(int i = 0; i * 3 < labels.size(); i++){
                variables.add("[" + quote(labels.get(i * 3).getText().toString()) + ", " + quote(labels.get(i * 3 + 1).getText().toString()) + ", "
                    + quote(labels.get(i * 3 + 2).getText().toString()) + ", " + quote(images.get(i * 5 + 4).color.toString()) + "]");
            }
            box.hide();
            box.remove();
            paused += " " + Vars.state.getState().name();
        }
        dialog.hide();
        paused += " " + Vars.state.getState().name();
        dialog.remove();
        Core.scene.root.clearChildren();
        StringJoiner out = new StringJoiner(",\n", "[\n", "\n]");
        for(String step : steps) out.add(step);
        return "{\"code\": " + quote(source) + ", \"privileged\": " + privileged + ", \"width\": " + (n % 2 == 0 ? 1300 : 800) + ", \"unitControl\": " + Vars.state.rules.logicUnitControl
            + ", \"states\": " + quote(paused) + ", \"variables\": " + variables + ", \"result\": " + (got[0] == null ? "null" : quote(got[0])) + ",\n\"steps\": " + out + "}";
    }

    /** What a field's text becomes, so that it can't break the program. */
    static String sanitized() throws Exception{
        StringJoiner out = new StringJoiner(", ", "[", "]");
        java.util.List<String> texts = new ArrayList<>(List.of("", "a", "\"", ";", " ", "\n", "\t", "#", "\\", "\"\"", "a;b", "a\tb\nc", "\"a\nb\"", "\"a\"b\"", "\"\\\"", "\"\\\\\"",
            "\"\\u00e9\"", "\"\\u00eg\"", "\"\\u00e\"", "\"x\\u00E9y\"", "\"\\n\\t\"", "\"a", "a\"", "\u00e9 \u4e00"));
        Rand r = new Rand(7);
        String from = "\"\\nu0aF;# x\n";
        for(int i = 0; i < 300; i++){
            StringBuilder text = new StringBuilder(i % 3 == 0 ? "" : "\"");
            for(int k = r.random(12); k >= 0; k--) text.append(from.charAt(r.random(from.length() - 1)));
            texts.add(text + (i % 3 == 0 ? "" : "\""));
        }
        for(String text : texts) out.add("[" + quote(text) + ", " + quote(LStatement.sanitize(text)) + "]");
        return out.toString();
    }

    /** What a variable's kind is called, and its color. */
    static String kinds() throws Exception{
        Tile tile = new Tile(0, 0);
        Object[] values = {null, "text", Items.copper, Blocks.duo, UnitTypes.dagger, StatusEffects.burning, Team.crux, LAccess.health, LogicOp.add, 5.0, tile, new int[0],
            Blocks.message.newBuilding(), UnitTypes.dagger.constructor.get()};
        StringJoiner out = new StringJoiner(", ", "[", "]");
        out.add("[" + quote(LogicDialog.typeName(num(1))) + ", " + quote(LogicDialog.typeColor(num(1), new Color()).toString()) + "]");
        for(Object value : values) out.add("[" + quote(LogicDialog.typeName(obj(value))) + ", " + quote(LogicDialog.typeColor(obj(value), new Color()).toString()) + "]");
        return out.toString();
    }

    static String globalRows() throws Exception{
        var dialog = new GlobalVarsDialog();
        var setup = GlobalVarsDialog.class.getDeclaredMethod("setup");
        setup.setAccessible(true);
        setup.invoke(dialog);
        java.util.List<String> out = new ArrayList<>();
        for(var label : all(arc.scene.ui.Label.class, dialog.cont)) out.add(quote(label.getText().toString()));
        return list(out);
    }

    // What the blocks of world/blocks/logic draw (VectorsView's recording batch), and their cursors: scenes of a processor
    // with links that still hold or no longer do, units that it or another controls, switches and messages. The renderer
    // says it pixelates, which leaves out the text: a headless game has no fonts.

    /** The size of each region that a switch draws, no two alike. */
    static final Object[][] SWITCH_REGIONS = {{"switch", 32, 32}, {"switch-on", 30, 28}, {"world-switch", 34, 32}, {"world-switch-on", 26, 28}, {"world-switch-team", 16, 18}};

    static String draws() throws Exception{
        VectorsView.setup();
        for(Object[] region : SWITCH_REGIONS){
            String name = (String)region[0];
            int w = (int)region[1], h = (int)region[2];
            Core.atlas.addRegion(name, new VectorsView.Tex(name, w, h), 0, 0, w, h);
        }
        Vars.content.block("switch").load();
        Vars.content.block("world-switch").load();
        Vars.renderer = allocate(Renderer.class);
        Vars.renderer.pixelate = true;
        java.util.List<String> scenes = new ArrayList<>();
        Rand r = new Rand(23);
        VectorsView.brief = true; // A circle is many lines, and places compare within a tolerance.
        for(int n = 0; n < 24; n++) scenes.add(drawScene(n, r));
        VectorsView.brief = false;
        mindustry.gen.Groups.clear();
        return "{\"scenes\": [\n" + String.join(",\n", scenes) + "\n]}\n";
    }

    static String drawScene(int n, Rand r) throws Exception{
        java.util.List<String> did = new ArrayList<>();
        // With a player, the global variables read a client's music.
        Vars.player = null;
        Site site = new Site("");
        mindustry.gen.Groups.clear();
        Vars.player = mindustry.gen.Player.create();
        Vars.player.team(Team.all[1]);
        String[] rules = {"allowEditWorldProcessors", "editor", "worldProcessorPlayerLink"};
        for(String rule : rules){
            site.rule(rule, true);
            did.add("[\"rule\", " + quote(rule) + ", true]");
        }
        String processor = new String[]{"micro-processor", "logic-processor", "hyper-processor", "world-processor"}[n % 4];
        site.place(processor, 22, 22);
        did.add("[\"place\", " + quote(processor) + ", 22, 22, 1]");
        // Every fourth tile, so that none overlap.
        java.util.List<int[]> places = new ArrayList<>();
        for(int x = 6; x <= 38; x += 4){
            for(int y = 6; y <= 38; y += 4) if(x != 22 || y != 22) places.add(new int[]{x, y});
        }
        java.util.List<int[]> targets = new ArrayList<>();
        for(int i = 0; i < 9; i++){
            int[] at = places.remove(r.random(places.size() - 1));
            String block = pick(r, "router", "container", "vault", "switch", "message", "memory-cell", "world-switch", "world-message", "duo", "micro-processor");
            int team = r.chance(0.8) ? 1 : 2;
            site.place(block, at[0], at[1], team).link(22, 22, at[0], at[1]);
            did.add("[\"place\", " + quote(block) + ", " + at[0] + ", " + at[1] + ", " + team + "]");
            did.add("[\"link\", " + at[0] + ", " + at[1] + "]");
            targets.add(at);
        }
        for(int i = 0; i < targets.size(); i++){
            int[] at = targets.get(i);
            if(r.chance(0.2)){
                int team = r.random(0, 2);
                site.team(at[0], at[1], team);
                did.add("[\"team\", " + at[0] + ", " + at[1] + ", " + team + "]");
            }
            if(r.chance(0.5)){
                site.at(at[0], at[1]).enabled = false;
                did.add("[\"disable\", " + at[0] + ", " + at[1] + "]");
            }
            if(i < 2){
                site.remove(at[0], at[1]);
                did.add("[\"remove\", " + at[0] + ", " + at[1] + "]");
            }
        }
        targets.subList(0, 2).clear();
        for(int i = 0; i < 4; i++){
            float x = r.random(300f), y = r.random(300f), rotation = r.random(360f), size = r.random(4f, 40f);
            Unit unit = UnitTypes.flare.create(Team.all[1]);
            unit.set(x, y);
            unit.rotation = rotation;
            unit.hitSize = size;
            // The processor's own, another's, or not a processor's.
            int by = r.random(0, 3);
            int[] at = by == 0 ? targets.get(0) : new int[]{22, 22};
            if(by < 3){
                var ai = new mindustry.ai.types.LogicAI();
                ai.controller = site.at(at[0], at[1]);
                unit.controller(ai);
            }
            mindustry.gen.Groups.unit.add(unit);
            did.add("[\"unit\", " + quote(f(x)) + ", " + quote(f(y)) + ", " + quote(f(rotation)) + ", " + quote(f(size)) + (by < 3 ? ", " + at[0] + ", " + at[1] : "") + "]");
        }
        for(String rule : rules){
            boolean value = r.chance(0.5);
            site.rule(rule, value);
            did.add("[\"rule\", " + quote(rule) + ", " + value + "]");
        }
        int team = r.chance(0.7) ? 1 : 2;
        Vars.player.team(Team.all[team]);
        did.add("[\"player\", " + team + "]");

        java.util.List<String> calls = new ArrayList<>();
        arc.graphics.g2d.Draw.reset();
        Building main = site.at(22, 22);
        int px = r.random(0, 39), py = r.random(0, 39);
        main.block.drawPlace(px, py, 0, true);
        calls.add("[\"drawPlace\", " + px + ", " + py + ", " + drew() + "]");
        targets.add(0, new int[]{22, 22});
        for(int[] at : targets){
            Building b = site.at(at[0], at[1]);
            String where = ", " + at[0] + ", " + at[1] + ", ";
            if(!b.getClass().getPackageName().endsWith("blocks.logic")) continue;
            calls.add("[\"getCursor\"" + where + quote(b.getCursor().toString()) + "]");
            b.drawSelect();
            calls.add("[\"drawSelect\"" + where + drew() + "]");
            b.drawConfigure();
            calls.add("[\"drawConfigure\"" + where + drew() + "]");
            if(!(b instanceof mindustry.world.blocks.logic.SwitchBlock.SwitchBuild)) continue;
            b.draw();
            calls.add("[\"draw\"" + where + drew() + "]");
        }
        return "{\"did\": " + list(did) + ",\n\"calls\": " + list(calls) + "}";
    }

    /** What a call drew, then a sprite and a line, which show the color, layer and stroke that it left. */
    static String drew(){
        arc.graphics.g2d.Draw.rect("plain", 1f, 2f);
        arc.graphics.g2d.Lines.line(3f, 4f, 5f, 6f);
        return VectorsView.take();
    }

    // What the displays draw: upstream's own batch and frame buffers, with a batch that writes down the corners of what
    // reaches its mesh, and a Gl that writes down which buffer that goes into. A buffer is "buffer 1", "buffer 2", ...
    // by when it was first drawn into, and "screen" is the screen.

    static final java.util.List<String> shown = new ArrayList<>();
    static final Map<Integer, String> bufferNames = new HashMap<>();
    /** By a buffer's handle, that of its texture. */
    static final Map<Integer, Integer> bufferTextures = new HashMap<>();
    static int handles, bound;
    static float[] clearing;

    static String bufferName(int handle){
        return handle == 0 ? "screen" : bufferNames.computeIfAbsent(handle, h -> "buffer " + (bufferNames.size() + 1));
    }

    static GL20 displayGl(){
        return (GL20)java.lang.reflect.Proxy.newProxyInstance(VectorsSystems.class.getClassLoader(), new Class[]{GL20.class}, (proxy, method, args) -> {
            switch(method.getName()){
                case "glGenFramebuffer", "glGenTexture" -> { return ++handles; }
                case "glCheckFramebufferStatus" -> { return GL20.GL_FRAMEBUFFER_COMPLETE; }
                case "glBindFramebuffer" -> bound = (int)args[1];
                case "glFramebufferTexture2D" -> bufferTextures.put(bound, (Integer)args[3]);
                // A buffer is bound as it is made, too, but only a begin or an end sets the viewport.
                case "glViewport" -> shown.add("[\"into\", " + quote(bufferName(bound)) + "]");
                case "glClearColor" -> clearing = new float[]{(float)args[0], (float)args[1], (float)args[2], (float)args[3]};
                case "glClear" -> shown.add("[\"clear\", " + VectorsView.f(clearing[0]) + ", " + VectorsView.f(clearing[1]) + ", " + VectorsView.f(clearing[2]) + ", " + VectorsView.f(clearing[3]) + "]");
                case "glDeleteFramebuffer" -> shown.add("[\"dispose\", " + quote(bufferName((int)args[0])) + "]");
            }
            Class<?> type = method.getReturnType();
            return type == int.class ? (Object)0 : type == boolean.class ? (Object)false : type == float.class ? (Object)0f : null;
        });
    }

    static String mat(Mat m){
        StringJoiner out = new StringJoiner(", ", "[", "]");
        for(float v : m.val) out.add(quote(f(v)));
        return out.toString();
    }

    static final class Screen extends arc.graphics.g2d.SpriteBatch{
        final float[] corners = new float[24];
        String projected = "", transformed = "";

        Screen(){
            super(0);
        }

        @Override
        protected void discard(){
        }

        void corners(Texture texture, float[] v, int offset, int count){
            String projection = mat(getProjection()), transform = mat(getTransform());
            if(!projection.equals(projected)) shown.add("[\"proj\", " + projection + "]");
            if(!transform.equals(transformed)) shown.add("[\"trans\", " + transform + "]");
            projected = projection;
            transformed = transform;
            String name = texture.toString();
            if(!(texture instanceof VectorsView.Tex)){
                for(var entry : bufferTextures.entrySet()) if(entry.getValue() == texture.getTextureObjectHandle()) name = bufferName(entry.getKey());
            }
            // A screen's layer has the buffer's identity hash in it, which differs from run to run.
            float layer = sort ? 0f : z > mindustry.graphics.Layer.block + 0.0005f && z < mindustry.graphics.Layer.block + 0.0115f ? -1f : z;
            for(int i = offset; i < offset + count; i += 24){
                StringBuilder s = new StringBuilder("[\"q\", " + quote(name) + ", " + VectorsView.full(layer) + ", " + VectorsView.blend(blending) + ", " + VectorsView.bits(v[i + 5]));
                for(int c = i; c < i + 24; c += 6){
                    s.append(", ").append(VectorsView.f(v[c])).append(", ").append(VectorsView.f(v[c + 1])).append(", ").append(VectorsView.bits(v[c + 2]))
                        .append(", ").append(VectorsView.f(v[c + 3])).append(", ").append(VectorsView.f(v[c + 4]));
                }
                shown.add(s + "]");
            }
        }

        @Override
        protected void drawSuper(Texture texture, float[] vertices, int offset, int count){
            corners(texture, vertices, offset, count);
        }

        @Override
        protected void drawSuper(arc.graphics.g2d.TextureRegion region, float x, float y, float originX, float originY, float width, float height, float rotation){
            constructVertices(corners, 0, region, x, y, originX, originY, width, height, rotation);
            corners(region.texture, corners, 0, 24);
        }
    }

    static long frame;

    static String displays() throws Exception{
        VectorsView.setup();
        arc.graphics.Gl.reset();
        Core.gl = Core.gl20 = displayGl();
        Core.graphics = new arc.mock.MockGraphics(){
            @Override
            public long getFrameId(){
                return frame;
            }
        };
        for(int i = 0; i < 47; i++) Core.atlas.addRegion("tile-logic-display-" + i, new VectorsView.Tex("tile-logic-display-" + i, 32, 32), 0, 0, 32, 32);
        for(String name : new String[]{"tile-logic-display-back", "logic-display", "large-logic-display"}) Core.atlas.addRegion(name, new VectorsView.Tex(name, 32, 32), 0, 0, 32, 32);
        for(String name : new String[]{"tile-logic-display", "logic-display", "large-logic-display"}) Vars.content.block(name).load();
        // Icons of some shapes, by a content's id.
        HashMap<UnlockableContent, arc.graphics.g2d.TextureRegion> icons = new HashMap<>();
        for(var type : ContentType.all) Vars.content.getBy(type).each(c -> {
            if(c instanceof UnlockableContent u){
                icons.put(u, u.fullIcon);
                u.fullIcon = Core.atlas.find(new String[]{"plain", "wide", "half"}[u.id % 3]);
            }
        });
        Vars.renderer = allocate(Renderer.class);
        Vars.player = null;
        VectorsView.brief = true;
        java.util.List<String> scenes = new ArrayList<>();
        Rand r = new Rand(41);
        for(int n = 0; n < 24; n++) scenes.add(displayScene(n, r));
        VectorsView.brief = false;
        for(String name : new String[]{"tile-logic-display", "logic-display", "large-logic-display"}) ((mindustry.world.blocks.logic.LogicDisplay)Vars.content.block(name)).scaleFactor = 1f;
        new Site(""); // Disposes of the last scene's buffers while there is a Gl.
        icons.forEach((content, icon) -> content.fullIcon = icon);
        return "{\"scenes\": [\n" + String.join(",\n", scenes) + "\n]}\n";
    }

    static int coordinate(Rand r){
        return (r.chance(0.1) ? r.random(511) : r.random(100)) * (r.chance(0.2) ? -1 : 1);
    }

    static int sign(int value){
        return (Math.abs(value) & 511) | (value < 0 ? 512 : 0);
    }

    static long command(Rand r){
        int type;
        do{
            type = r.chance(0.2) ? mindustry.world.blocks.logic.LogicDisplay.commandImage : r.random(0, 15);
        }while(type == mindustry.world.blocks.logic.LogicDisplay.commandColorPack || type == mindustry.world.blocks.logic.LogicDisplay.commandPrint);
        int x = coordinate(r), y = coordinate(r), p1 = coordinate(r), p2 = coordinate(r), p3 = coordinate(r), p4 = coordinate(r);
        if(type == mindustry.world.blocks.logic.LogicDisplay.commandClear || type == mindustry.world.blocks.logic.LogicDisplay.commandColor){
            x = r.random(255);
            y = r.random(255);
            p1 = r.random(255);
            p2 = r.random(255);
        }else if(type == mindustry.world.blocks.logic.LogicDisplay.commandStroke){
            x = r.random(1, 9);
        }else if(type == mindustry.world.blocks.logic.LogicDisplay.commandPoly || type == mindustry.world.blocks.logic.LogicDisplay.commandLinePoly){
            p1 = r.random(3, 30);
        }else if(type == mindustry.world.blocks.logic.LogicDisplay.commandScale){
            x = r.random(5, 40) * (r.chance(0.2) ? -1 : 1);
            y = r.random(5, 40);
        }else if(type == mindustry.world.blocks.logic.LogicDisplay.commandImage){
            // Another display or this one, one that isn't there, or content of any kind.
            boolean display = r.chance(0.6);
            int kind = display ? mindustry.world.blocks.logic.LogicDisplay.displayDrawType : r.random(0, 31);
            int packed = ((display ? r.random(0, r.chance(0.7) ? 3 : 9) : r.random(0, 60)) << 5) | kind;
            return mindustry.gen.DisplayCmd.get((byte)type, sign(x), sign(y), packed & 0x3FF, sign(p2), sign(p3), packed >> 10);
        }
        return mindustry.gen.DisplayCmd.get((byte)type, sign(x), sign(y), sign(p1), sign(p2), sign(p3), sign(p4));
    }

    /** A building's proximity is made from a set, in the order of identity hashes. This puts it in that of the edges, as the port has it. */
    static void orderProximity(Building b){
        Seq<Building> ordered = new Seq<>();
        for(var p : Edges.getEdges(b.block.size)){
            Building other = Vars.world.build(b.tile.x + p.x, b.tile.y + p.y);
            if(other != null && b.proximity.contains(other)) ordered.addUnique(other);
        }
        if(ordered.size != b.proximity.size) throw new IllegalStateException("lost a neighbor");
        b.proximity.set(ordered);
    }

    static String displayScene(int n, Rand r) throws Exception{
        mindustry.gen.Groups.clear();
        Events.fire(new mindustry.game.EventType.ResetEvent());
        Site site = new Site("");
        bufferNames.clear();
        bufferTextures.clear();
        shown.clear();
        // Sorted draws have one tiled display only, which grows tile by tile: the order of two is their hashes'.
        boolean sorted = n % 3 == 2;
        Vars.renderer.drawDisplays = true;
        float scale = n < 16 ? 1f : 1.5f;
        for(String name : new String[]{"tile-logic-display", "logic-display", "large-logic-display"}) ((mindustry.world.blocks.logic.LogicDisplay)Vars.content.block(name)).scaleFactor = scale;
        java.util.List<String> did = new ArrayList<>(), frames = new ArrayList<>();
        java.util.List<int[]> at = new ArrayList<>(), free = new ArrayList<>();
        String[] plain = {"logic-display", "large-logic-display", "logic-display"};
        for(int i = 0; i < 3; i++){
            int[] p = {5 + i * 9, 30};
            site.place(plain[i], p[0], p[1]);
            did.add("[\"place\", " + quote(plain[i]) + ", " + p[0] + ", " + p[1] + "]");
            at.add(p);
        }
        // A blob of tiles, or a line that is as long as a display can be, or longer.
        boolean row = n % 8 == 7, column = n % 8 == 3;
        int most = n < 8 ? 17 : 16;
        int w = row ? most : column ? 1 : r.random(1, 4), h = column ? most : row ? 1 : r.random(1, 4);
        // The column is left of the plain displays.
        for(int x = 0; x < w; x++) for(int y = 0; y < h; y++) free.add(new int[]{(column ? 1 : 10) + x, 10 + y});
        // Another, apart from it.
        if(!sorted) for(int x = 0; x < 3; x++) free.add(new int[]{30 + x, 10});
        float keep = row || column || r.chance(0.5) ? 1f : 0.7f;
        int first = r.random(1, free.size());
        for(int[] p : new ArrayList<>(free)){
            if(sorted ? first-- <= 0 : !r.chance(keep)) continue;
            free.remove(p);
            at.add(p);
            site.place("tile-logic-display", p[0], p[1]);
            orderProximity(site.at(p[0], p[1]));
            did.add("[\"place\", \"tile-logic-display\", " + p[0] + ", " + p[1] + "]");
        }

        Screen screen = new Screen();
        Core.batch = screen;
        arc.graphics.g2d.Draw.proj(0f, 0f, 200f, 150f);
        arc.graphics.g2d.Draw.trans(new Mat());
        arc.graphics.g2d.Draw.reset();
        for(int i = 0; i < 7; i++){
            // The first frame draws what no processor has drawn to.
            if(i > 0){
                for(int k = 0; k < 3; k++){
                    int[] p = at.get(r.random(at.size() - 1));
                    LongSeq commands = new LongSeq();
                    StringJoiner text = new StringJoiner(" ", "\"", "\"");
                    for(int c = r.random(1, 9); c > 0; c--){
                        long command = command(r);
                        commands.add(command);
                        text.add(String.format("%016x", command));
                    }
                    ((mindustry.world.blocks.logic.LogicDisplay.LogicDisplayBuild)site.at(p[0], p[1])).draw(commands);
                    did.add("[\"draw\", " + p[0] + ", " + p[1] + ", " + text + "]");
                }
                if(r.chance(0.5) && !free.isEmpty()){
                    int[] p = free.remove(sorted ? 0 : r.random(free.size() - 1));
                    at.add(p);
                    site.place("tile-logic-display", p[0], p[1]);
                    orderProximity(site.at(p[0], p[1]));
                    did.add("[\"place\", \"tile-logic-display\", " + p[0] + ", " + p[1] + "]");
                }
                if(r.chance(0.4) && at.size() > 1 && !(sorted && at.get(0)[1] != 30)){
                    int[] p = at.remove(sorted ? 0 : r.random(at.size() - 1));
                    if(site.at(p[0], p[1]).block.name.startsWith("tile")) free.add(p);
                    // Those next to it make theirs anew.
                    Seq<Building> beside = site.at(p[0], p[1]).proximity.copy();
                    site.remove(p[0], p[1]);
                    beside.each(VectorsSystems::orderProximity);
                    did.add("[\"remove\", " + p[0] + ", " + p[1] + "]");
                }
                boolean on = r.chance(0.85);
                Vars.renderer.drawDisplays = on;
                did.add("[\"show\", " + on + "]");
            }
            // What is still to link may wait for a frame, as a display of its own.
            if(sorted || r.chance(0.85)){
                for(int[] p : at) site.at(p[0], p[1]).updateTile();
                did.add("[\"update\"]");
            }
            screen.projected = screen.transformed = "";
            frame++;
            arc.graphics.g2d.Draw.sort(sorted);
            for(int[] p : at){
                arc.graphics.g2d.Draw.z(mindustry.graphics.Layer.block);
                site.at(p[0], p[1]).draw();
                arc.graphics.g2d.Draw.reset();
            }
            arc.graphics.g2d.Draw.flush();
            arc.graphics.g2d.Draw.sort(false);
            java.util.List<String> after = new ArrayList<>();
            for(int[] p : at){
                var b = (mindustry.world.blocks.logic.LogicDisplay.LogicDisplayBuild)site.at(p[0], p[1]);
                StringBuilder s = new StringBuilder(b.index + " " + b.commands.size + " " + b.operations + " " + f(b.color) + " " + f(b.stroke) + " " + b.processing + " " + b.rootDisplay.index);
                s.append(' ').append((int)b.sense(LAccess.displayWidth)).append(' ').append((int)b.sense(LAccess.displayHeight));
                s.append(' ').append(b.buffer == null ? "none" : bufferName(b.buffer.getFramebufferHandle())).append(' ').append(b.transform == null ? "null" : mat(b.transform).replace("\"", ""));
                after.add(quote(s.toString()));
            }
            frames.add("{\"did\": " + list(did) + ",\n\"drawn\": " + list(shown) + ",\n\"after\": " + list(after) + "}");
            did.clear();
            shown.clear();
        }
        // What each saves.
        java.util.List<String> saved = new ArrayList<>();
        for(int[] p : at){
            var out = new java.io.ByteArrayOutputStream();
            site.at(p[0], p[1]).write(new arc.util.io.Writes(new java.io.DataOutputStream(out)));
            saved.add(quote(hex(out.toByteArray())));
        }
        return "{\"sorted\": " + sorted + ", \"scale\": " + scale + ", \"frames\": " + list(frames) + ",\n\"saved\": " + list(saved) + "}";
    }

    // What a program asks of a client: its messages and cutscenes, by a UI, a HUD and a renderer that write down their calls.

    static final java.util.List<String> calledClient = new ArrayList<>();
    static boolean announced, toasted;

    static final class Announcer extends UI{
        @Override
        public boolean hasAnnouncement(){
            return announced;
        }

        @Override
        public void announce(String text, float duration){
            calledClient.add("announce " + f(duration) + " " + text);
        }

        @Override
        public void showInfoToast(String text, float duration){
            calledClient.add("infoToast " + f(duration) + " " + text);
        }
    }

    static final class Hud extends mindustry.ui.fragments.HudFragment{
        @Override
        public boolean hasToast(){
            return toasted;
        }

        @Override
        public void showToast(arc.scene.style.Drawable icon, String text){
            calledClient.add("toast " + (icon == mindustry.gen.Icon.info ? "info" : "other") + " " + text);
        }
    }

    static final class Shaken extends Renderer{
        @Override
        public void shake(float intensity, float duration){
            calledClient.add("shake " + f(intensity) + " " + f(duration));
        }
    }

    static String asks() throws Exception{
        java.util.List<String> out = new ArrayList<>();
        String[] codes = {
            "print \"hello\"\nmessage notify 3 s\nprint \"left\"", "print \"hello :copper:\"\nmessage announce 2.5 s", "print \"@both\"\nmessage toast 4 s", "print \"@nothing\"\nmessage announce null s", "print \"m\"\nmessage mission 3 s",
            "print \"hello\"\nmessage notify 3 @wait\nset after 1", "print \"hello\"\nmessage announce 3 @wait\nset after 1", "print \"hello\"\nmessage toast 3 @wait\nset after 1", "print \"hello\"\nmessage mission 3 @wait\nset after 1",
            "cutscene pan 10.5 -3 0.3 0\ncutscene active a 0 0 0", "cutscene zoom 0.4 0 0 0\ncutscene active a 0 0 0", "cutscene zoom 4 0 0 0", "cutscene zoom -4 0 0 0\ncutscene stop 0 0 0 0\ncutscene active a 0 0 0", "cutscene shake 3 2.5 0 0", "cutscene shake 1.1 0.7 0 0",
            "cutscene getHud a 0 0 0\ncutscene setHud 0 0 0 0\ncutscene getHud b 0 0 0\ncutscene setHud 1 0 0 0\ncutscene getHud c 0 0 0", "cutscene setHud null 0 0 0", "cutscene pan 1e10 null 0 0",
        };
        Vars.renderer = allocate(Shaken.class);
        Vars.ui = allocate(Announcer.class);
        Vars.ui.hudfrag = allocate(Hud.class);
        mindustry.gen.Icon.info = new arc.scene.style.TextureRegionDrawable(new arc.graphics.g2d.TextureRegion());
        try{
            for(int busy = 0; busy < 4; busy++){
                announced = (busy & 1) != 0;
                toasted = (busy & 2) != 0;
                for(boolean headless : new boolean[]{false, true}){
                    for(String code : codes){
                        Vars.state = new GameState();
                        var input = allocate(mindustry.input.DesktopInput.class);
                        poke(input, mindustry.input.InputHandler.class, "logicCamPan", new arc.math.geom.Vec2(1f, 2f));
                        input.logicCamSpeed = 0.1f;
                        input.logicCutsceneZoom = -1f;
                        Vars.control.input = input;
                        Vars.headless = true;
                        Vars.logicVars.update();
                        LExecutor exec = new LExecutor();
                        exec.privileged = true;
                        exec.load(LAssembler.assemble(code, true));
                        Vars.headless = headless;
                        calledClient.clear();
                        int yields = 0, steps = exec.instructions.length;
                        for(int i = 0; i < steps; i++){
                            exec.runOnce();
                            if(exec.yield) yields++;
                            exec.yield = false;
                        }
                        StringJoiner calls = new StringJoiner(", ", "[", "]"), vars = new StringJoiner(", ", "{", "}");
                        for(String call : calledClient) calls.add(quote(call));
                        for(String name : new String[]{"s", "a", "b", "c", "after"}){
                            LVar v = exec.optionalVar(name);
                            if(v != null) vars.add(quote(name) + ": " + quote(value(v)));
                        }
                        out.add("{\"code\": " + quote(code) + ", \"announced\": " + announced + ", \"toasted\": " + toasted + ", \"headless\": " + headless + ", \"calls\": " + calls + ", \"vars\": " + vars
                            + ", \"text\": " + quote(exec.textBuffer.toString()) + ", \"mission\": " + quote(String.valueOf(Vars.state.rules.mission)) + ", \"yields\": " + yields + ", \"counter\": " + (int)exec.counter.numval
                            + ", \"input\": " + quote(input.logicCutscene + " " + input.logicHideHud + " " + f(input.logicCamPan.x) + " " + f(input.logicCamPan.y) + " " + f(input.logicCamSpeed) + " " + f(input.logicCutsceneZoom)) + "}");
                    }
                }
            }
        }finally{
            Vars.headless = true;
        }
        return list(out);
    }

    static final class Jukebox extends mindustry.audio.SoundControl{
        static arc.audio.Music music;
        static boolean playing;

        @Override
        public boolean isPlaying(){
            return playing;
        }

        @Override
        public arc.audio.Music getCurrent(){
            return music;
        }
    }

    /** What instructions read of the client's settings and of players: bundles, the map's locales, and a player's unit. */
    static String clients() throws Exception{
        Vars.state = new GameState();
        String[][] bundle = {{"mission.one", "The first mission"}, {"both", "of the game"}, {"game.mobile", "the game's, on a phone"}, {"empty", ""}};
        String[][] en = {{"both", "of the map"}, {"only", "English"}, {"touch", "click"}, {"touch.mobile", "tap"}, {"long", "0123456789".repeat(41)}, {"full", "0123456789".repeat(40)}};
        String[][] de = {{"both", "der Karte"}, {"touch", "klicken"}, {"dagger", "Dolch"}, {"empty", ""}};
        Core.bundle = I18NBundle.createEmptyBundle();
        ObjectMap<String, String> properties = new ObjectMap<>();
        for(String[] entry : bundle) properties.put(entry[0], entry[1]);
        Core.bundle.setProperties(properties);
        StringMap english = new StringMap(), german = new StringMap();
        for(String[] entry : en) english.put(entry[0], entry[1]);
        for(String[] entry : de) german.put(entry[0], entry[1]);
        Object locale = Core.settings.get("locale", "default");
        boolean mobile = Vars.mobile;
        java.util.List<String> cases = new ArrayList<>();
        String[] codes = {
            "localeprint \"both\"", "localeprint \"only\"\nlocaleprint \"touch\"", "localeprint \"nothing\"", "localeprint \"mission.one\"", "localeprint \"game\"", "localeprint \"empty\"\nprint \"|\"",
            "localeprint @dagger", "localeprint null", "localeprint 5", "localeprint @copper", "localeprint \"long\"\nlocaleprint \"both\"", "localeprint \"full\"\nlocaleprint \"both\"", "print \"a\"\nlocaleprint \"touch\"\nprint \"b\"",
            "print \"@mission.one\"\nmessage mission 3 s", "print \"@both\"\nmessage mission 3 s", "print \"@nothing\"\nmessage mission 3 s", "print \"@\"\nmessage mission 3 s", "print \"@empty\"\nmessage mission 3 s",
            "print \"x @both\"\nmessage mission 3 s",
        };
        for(String language : new String[]{"en", "de", "xx"}){
            for(boolean phone : new boolean[]{false, true}){
                for(String code : codes){
                    Vars.state = new GameState();
                    Vars.state.mapLocales.put("en", english);
                    Vars.state.mapLocales.put("de", german);
                    Vars.logicVars.update();
                    Core.settings.put("locale", language);
                    Vars.mobile = phone;
                    LExecutor exec = new LExecutor();
                    exec.privileged = true;
                    exec.load(LAssembler.assemble(code, true));
                    for(int i = 0; i < exec.instructions.length; i++) exec.runOnce();
                    cases.add("{\"locale\": " + quote(language) + ", \"mobile\": " + phone + ", \"code\": " + quote(code) + ", \"text\": " + quote(exec.textBuffer.toString())
                        + ", \"mission\": " + quote(String.valueOf(Vars.state.rules.mission)) + "}");
                }
            }
        }
        Vars.mobile = mobile;
        Core.settings.put("locale", locale);

        // Players: one with a unit, one with none, and one who controls a building.
        Site site = new Site("");
        site.place("duo", 10, 10);
        java.util.List<String> fetched = new ArrayList<>();
        Unit flare = UnitTypes.flare.create(Team.all[1]);
        var block = (mindustry.gen.BlockUnitUnit)((mindustry.world.blocks.ControlBlock)site.at(10, 10)).unit();
        for(Unit unit : new Unit[]{flare, null, block}){
            var player = mindustry.gen.Player.create();
            if(unit != null) player.unit(unit);
            Vars.state.teams.get(Team.all[1]).players.add(player);
        }
        for(int i = -1; i < 4; i++){
            LExecutor exec = new LExecutor();
            exec.privileged = true;
            exec.load(LAssembler.assemble("fetch player p @sharded " + i + "\nfetch playerCount c @sharded 0", true));
            exec.runOnce();
            exec.runOnce();
            Object got = exec.optionalVar("p").objval;
            fetched.add("[" + i + ", " + quote(got == null ? "null" : got == flare ? "flare" : got == site.at(10, 10) ? "duo" : "other") + ", " + (int)exec.optionalVar("c").numval + "]");
        }
        // The variables of a client, by its player, its sound and its network. A step keeps what the last one set.
        java.util.List<String> updates = new ArrayList<>();
        Vars.control = allocate(Control.class);
        Vars.control.sound = allocate(Jukebox.class);
        Vars.state.data = new mindustry.mod.DataManager(){
            @Override
            public String getAudioName(arc.files.Fi file){
                return file.name().equals("asset.ogg") ? "a map's own" : null;
            }
        };
        Object[][] steps = {
            {null, "en", 1, null, false, null, false, "none"},
            {"frog", "en", 1, null, false, null, false, "server"},
            {"frog", "de", 2, flare, true, "game1.mp3", true, "client"},
            {"[red]a b", "pt_BR", 0, flare, false, "asset.ogg", false, "none"},
            {"frog", "de", 1, null, true, "", true, "server"},
            {null, "en", 1, null, false, null, false, "client"},
        };
        mindustry.net.Net net = Vars.net;
        Vars.net = new mindustry.net.Net(null);
        for(Object[] step : steps){
            Vars.player = null;
            if(step[0] != null){
                Vars.player = mindustry.gen.Player.create();
                Vars.player.name = (String)step[0];
                Vars.player.locale = (String)step[1];
                if(step[3] != null) poke(Vars.player, mindustry.gen.Player.class, "unit", step[3]);
                poke(Vars.player, mindustry.gen.Player.class, "team", Team.all[(int)step[2]]);
            }
            Vars.mobile = (boolean)step[4];
            Jukebox.music = step[5] == null ? null : allocate(arc.audio.Music.class);
            if(step[5] != null && !step[5].equals("")) Jukebox.music.file = new arc.files.Fi("music/" + step[5]);
            Jukebox.playing = (boolean)step[6];
            poke(Vars.net, mindustry.net.Net.class, "active", !step[7].equals("none"));
            poke(Vars.net, mindustry.net.Net.class, "server", step[7].equals("server"));
            Vars.logicVars.update();
            StringJoiner values = new StringJoiner(", ", "{", "}");
            for(String name : new String[]{"@server", "@client", "@clientLocale", "@clientUnit", "@clientName", "@clientTeam", "@clientMobile", "@clientMusicPlaying", "@clientCurrentMusic"}){
                LVar v = Vars.logicVars.get(name, true);
                values.add(quote(name) + ": " + (v.isobj ? quote(v.objval == null ? "null" : v.objval == flare ? "flare" : v.objval.toString()) : String.valueOf((int)v.numval)));
            }
            StringJoiner fields = new StringJoiner(", ", "[", "]");
            for(Object value : step) fields.add(value == null ? "\"null\"" : value == flare ? "\"flare\"" : value instanceof String str ? quote(str) : value.toString());
            updates.add("{\"step\": " + fields + ", \"values\": " + values + "}");
        }
        Vars.net = net;
        Vars.mobile = mobile;
        String asks = asks();
        Vars.player = null;

        StringJoiner texts = new StringJoiner(", ", "{", "}");
        String[][][] tables = {bundle, en, de};
        String[] names = {"bundle", "en", "de"};
        for(int i = 0; i < 3; i++){
            java.util.List<String> entries = new ArrayList<>();
            for(String[] entry : tables[i]) entries.add("[" + quote(entry[0]) + ", " + quote(entry[1]) + "]");
            texts.add(quote(names[i]) + ": " + list(entries));
        }
        return "{\"texts\": " + texts + ",\n\"cases\": " + list(cases) + ",\n\"players\": " + list(fetched) + ",\n\"updates\": " + list(updates) + ",\n\"asks\": " + asks + "}\n";
    }
}

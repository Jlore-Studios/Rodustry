// Rodustry: original file (GPL-3.0).
// Runs bench/native-falls.luau with Luau's own counters in the native code, or with a look every so often at what runs (native-falls.sh).
// `gain` as the first word runs bench/native-gain.luau instead (native-choose.luau).
#include "Luau/CodeGen.h"
#include "Luau/CodeGenOptions.h"
#include "Luau/Common.h"
#include "Luau/NativeProtoExecData.h"
#include "lua.h"
#include "lualib.h"
#include "luacode.h"
#include "lapi.h"
#include "lstate.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cxxabi.h>
#include <dlfcn.h>
#include <fstream>
#include <map>
#include <csignal>
#include <sstream>
#include <string>
#include <sys/stat.h>
#include <time.h>
#include <ucontext.h>
#include <tuple>
#include <vector>

struct Chunk
{
    std::string name;
    int ref;
};

static std::vector<Chunk> chunks;

static int readFile(lua_State* L)
{
    std::ifstream file(luaL_checkstring(L, 1), std::ios::binary);
    if (!file)
        luaL_error(L, "no file %s", lua_tostring(L, 1));
    std::stringstream text;
    text << file.rdbuf();
    std::string all = text.str();
    lua_pushlstring(L, all.data(), all.size());
    return 1;
}

// env(name): a variable of the environment, or nothing.
static int env(lua_State* L)
{
    lua_pushstring(L, getenv(luaL_checkstring(L, 1)));
    return 1;
}

static int isKind(lua_State* L, bool folder)
{
    struct stat found;
    bool there = stat(luaL_checkstring(L, 1), &found) == 0;
    lua_pushboolean(L, there && (folder ? S_ISDIR(found.st_mode) : S_ISREG(found.st_mode)));
    return 1;
}

static int isFile(lua_State* L)
{
    return isKind(L, false);
}

static int isDir(lua_State* L)
{
    return isKind(L, true);
}

struct Module
{
    std::string name;
    size_t code, data;
};

struct Size
{
    std::string file, function;
    int defined;
    size_t bytes;
    unsigned instructions;
};

static std::vector<Module> modules;
static std::vector<Size> functionSizes;

// The native code of each function in a chunk. One that is made in two places, as where it was inlined, is there once.
static void addSizes(const std::string& file, Proto* p)
{
    if (p->execdata)
    {
        const auto& header = Luau::CodeGen::getNativeProtoExecDataHeader(static_cast<const uint32_t*>(p->execdata));
        functionSizes.push_back({file, p->debugname ? getstr(p->debugname) : "?", p->linedefined, header.nativeCodeSize, header.bytecodeInstructionCount});
    }
    for (int i = 0; i < p->sizep; i++)
        addSizes(file, p->p[i]);
}

// sizes(module, function): module(file, code, data) for each that has native code, and function(file, name, line, bytes, instructions of bytecode).
static int sizes(lua_State* L)
{
    for (const Module& module : modules)
    {
        lua_pushvalue(L, 1);
        lua_pushstring(L, module.name.c_str());
        lua_pushnumber(L, double(module.code));
        lua_pushnumber(L, double(module.data));
        lua_call(L, 3, 0);
    }
    for (const Size& size : functionSizes)
    {
        lua_pushvalue(L, 2);
        lua_pushstring(L, size.file.c_str());
        lua_pushstring(L, size.function.c_str());
        lua_pushinteger(L, size.defined);
        lua_pushnumber(L, double(size.bytes));
        lua_pushinteger(L, int(size.instructions));
        lua_call(L, 5, 0);
    }
    return 0;
}

// load(source, name, native, counted): the chunk's function, compiled as a Roblox server does, with counters in it if asked.
static int load(lua_State* L)
{
    size_t length;
    const char* source = luaL_checklstring(L, 1, &length);
    std::string name = luaL_checkstring(L, 2);
    bool native = lua_toboolean(L, 3);
    lua_CompileOptions options = {};
    options.optimizationLevel = 2;
    options.debugLevel = 1;
    size_t size;
    char* bytecode = luau_compile(source, length, &options, &size);
    int failed = luau_load(L, ("=" + name).c_str(), bytecode, size, 0);
    free(bytecode);
    if (failed)
        lua_error(L);
    if (native)
    {
        Luau::CodeGen::CompilationOptions how;
        how.recordCounters = lua_toboolean(L, 4);
        Luau::CodeGen::CompilationStats stats;
        auto result = Luau::CodeGen::compile(L, -1, how, &stats);
        modules.push_back({name, stats.nativeCodeSizeBytes, stats.nativeDataSizeBytes});
        addSizes(name, clvalue(luaA_toobject(L, -1))->l.p);
        for (auto& failure : result.protoFailures)
            printf("not native: %s:%d %s\n", name.c_str(), failure.line, failure.debugname.c_str());
        lua_pushvalue(L, -1);
        chunks.push_back({name, lua_ref(L, -1)});
        lua_pop(L, 1);
    }
    return 1;
}

using Key = std::tuple<int, std::string, int, std::string, int>; // kind, file, the function's line and name, line

struct Count
{
    std::string file, function;
    int defined = 0;
    std::map<Key, uint64_t> hits;
};

// counts(add): each counter, as add(kind, file, function, where it is defined, line, hits).
static int counts(lua_State* L)
{
    luaL_checktype(L, 1, LUA_TFUNCTION);
    Count count;
    for (const Chunk& chunk : chunks)
    {
        count.file = chunk.name;
        lua_getref(L, chunk.ref);
        lua_getcounters(
            L,
            -1,
            &count,
            [](void* context, const char* function, int line)
            {
                Count* to = static_cast<Count*>(context);
                to->function = function ? function : "?";
                to->defined = line;
            },
            [](void* context, int kind, int line, uint64_t hits)
            {
                Count* to = static_cast<Count*>(context);
                if (hits > 0)
                    to->hits[{kind, to->file, to->defined, to->function, line}] += hits;
            }
        );
        lua_pop(L, 1);
    }
    for (auto& [key, hits] : count.hits)
    {
        lua_pushvalue(L, 1);
        lua_pushinteger(L, std::get<0>(key));
        lua_pushstring(L, std::get<1>(key).c_str());
        lua_pushstring(L, std::get<3>(key).c_str());
        lua_pushinteger(L, std::get<2>(key));
        lua_pushinteger(L, std::get<4>(key));
        lua_pushnumber(L, double(hits));
        lua_call(L, 6, 0);
    }
    return 0;
}

static std::map<std::pair<Proto*, Proto*>, uint64_t> calls;

// Before each instruction of the interpreter: whether a function begins, and which one called it. One that C calls is nobody's.
static void onStep(lua_State* L, lua_Debug*)
{
    CallInfo* ci = L->ci;
    if (ci == L->base_ci || !ci->p || ci->savedpc != ci->p->code + 1)
        return;
    if (Proto* from = (ci - 1)->p)
        calls[{from, ci->p}]++;
}

// step(run): runs it and notes each call from one function to another, in what is interpreted.
static int step(lua_State* L)
{
    luaL_checktype(L, 1, LUA_TFUNCTION);
    lua_callbacks(L)->debugstep = onStep;
    lua_singlestep(L, 1);
    lua_pushvalue(L, 1);
    lua_call(L, 0, 0);
    lua_singlestep(L, 0);
    lua_callbacks(L)->debugstep = nullptr;
    return 0;
}

// calls(each): each(file, name, line, file, name, line, how often), the caller first.
static int eachCall(lua_State* L)
{
    for (auto& [pair, count] : calls)
    {
        lua_pushvalue(L, 1);
        for (Proto* p : {pair.first, pair.second})
        {
            lua_pushstring(L, getstr(p->source));
            lua_pushstring(L, p->debugname ? getstr(p->debugname) : "?");
            lua_pushinteger(L, p->linedefined);
        }
        lua_pushnumber(L, double(count));
        lua_call(L, 7, 0);
    }
    return 0;
}

struct Sample
{
    Proto* p;
    void* helper; // the VM's function that native code had called, or none
};

static lua_State* running;
static const int kSamples = 2000000;
static Sample samples[kSamples];
static volatile int taken;
static char* low;
static char* high;

static bool ours(void* pc)
{
    return pc >= low && pc < high;
}

static void onTime(int, siginfo_t*, void* context)
{
    if (taken >= kSamples)
        return;
    auto& registers = static_cast<ucontext_t*>(context)->uc_mcontext.gregs;
    Sample& sample = samples[taken];
    sample.helper = nullptr;
    CallInfo* ci = running->ci;
    while (ci > running->base_ci && !ci->p)
        ci--;
    sample.p = ci->p;
    void** frame = reinterpret_cast<void**>(registers[REG_RBP]);
    void* pc = reinterpret_cast<void*>(registers[REG_RIP]);
    char* stack = reinterpret_cast<char*>(registers[REG_RSP]);
    for (int i = 0; i < 12 && ours(pc); i++)
    {
        sample.helper = pc;
        if (reinterpret_cast<char*>(frame) < stack || reinterpret_cast<char*>(frame) > stack + 100000)
            break;
        pc = frame[1];
        frame = reinterpret_cast<void**>(frame[0]);
    }
    taken = taken + 1;
}

// sample(on, us): looks each `us` microseconds, or each 1000. By the clock and not by the processor's time, which the kernel only counts
// in its own ticks of some milliseconds.
static int sample(lua_State* L)
{
    static timer_t timer;
    static bool made;
    itimerspec every = {};
    if (lua_toboolean(L, 1))
    {
        running = L;
        if (!made)
        {
            struct sigaction action = {};
            action.sa_sigaction = onTime;
            action.sa_flags = SA_SIGINFO | SA_RESTART;
            sigaction(SIGPROF, &action, nullptr);
            sigevent event = {};
            event.sigev_notify = SIGEV_SIGNAL;
            event.sigev_signo = SIGPROF;
            if (timer_create(CLOCK_MONOTONIC, &event, &timer) != 0)
                luaL_error(L, "no timer");
            made = true;
        }
        every.it_interval.tv_nsec = every.it_value.tv_nsec = luaL_optinteger(L, 2, 1000) * 1000;
    }
    timer_settime(timer, 0, &every, nullptr);
    return 0;
}

static std::string symbol(void* pc)
{
    Dl_info info;
    if (!pc)
        return "";
    if (!dladdr(pc, &info) || !info.dli_sname)
        return ours(pc) ? "another part of the VM" : "a library";
    int status;
    char* plain = abi::__cxa_demangle(info.dli_sname, nullptr, nullptr, &status);
    std::string name = plain ? plain : info.dli_sname;
    free(plain);
    return name.substr(0, name.find('('));
}

// samples(each): each sample, as each(file, function, line, helper).
static int eachSample(lua_State* L)
{
    for (int i = 0; i < taken; i++)
    {
        lua_pushvalue(L, 1);
        Proto* p = samples[i].p;
        lua_pushstring(L, p ? getstr(p->source) : "?");
        lua_pushstring(L, p && p->debugname ? getstr(p->debugname) : "?");
        lua_pushinteger(L, p ? p->linedefined : 0);
        lua_pushstring(L, symbol(samples[i].helper).c_str());
        lua_call(L, 4, 0);
    }
    return 0;
}

int main(int argc, char** argv)
{
    extern char __executable_start, etext;
    low = &__executable_start;
    high = &etext;

    lua_State* L = luaL_newstate();
    Luau::CodeGen::create(L);
    luaL_openlibs(L);
    static const luaL_Reg host[] = {
        {"readFile", readFile}, {"isFile", isFile}, {"isDir", isDir}, {"load", load}, {"counts", counts}, {"sample", sample}, {"samples", eachSample}, {"sizes", sizes}, {"step", step}, {"calls", eachCall}, {"env", env}, {nullptr, nullptr}};
    // As Roblox does. Without it no function may take a library's functions for what they are, and each leaves at its first.
    luaL_sandbox(L);
    bool gain = argc > 1 && strcmp(argv[1], "gain") == 0;
    std::ifstream file(gain ? "bench/native-gain.luau" : "bench/native-falls.luau");
    std::stringstream text;
    text << file.rdbuf();
    std::string source = text.str();
    size_t size;
    char* bytecode = luau_compile(source.data(), source.size(), nullptr, &size);
    lua_State* thread = lua_newthread(L);
    luaL_sandboxthread(thread);
    int failed = luau_load(thread, gain ? "=bench/native-gain.luau" : "=bench/native-falls.luau", bytecode, size, 0);
    free(bytecode);
    // What the script gets: these functions, and the words after its name.
    lua_newtable(thread);
    luaL_register(thread, nullptr, host);
    lua_newtable(thread);
    for (int i = gain ? 2 : 1; i < argc; i++)
    {
        lua_pushstring(thread, argv[i]);
        lua_rawseti(thread, -2, gain ? i - 1 : i);
    }
    if (failed || lua_resume(thread, nullptr, 2) != 0)
    {
        fprintf(stderr, "%s\n%s\n", lua_tostring(thread, -1), lua_debugtrace(thread));
        return 1;
    }
    return 0;
}

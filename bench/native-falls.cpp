// Rodustry: original file (GPL-3.0).
// Runs bench/native-falls.luau with Luau's own counters in the native code, or with a look every so often at what runs (native-falls.sh).
#include "Luau/CodeGen.h"
#include "Luau/CodeGenOptions.h"
#include "Luau/Common.h"
#include "lua.h"
#include "lualib.h"
#include "luacode.h"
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
#include <sys/time.h>
#include <ucontext.h>
#include <sys/stat.h>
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
        auto result = Luau::CodeGen::compile(L, -1, how);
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

static const int DEEP = 40;

struct Sample
{
    Proto* p;
    void* helper; // the VM's function that native code had called, or none
    Proto* callers[DEEP]; // who runs, then who called it, and so on
    int deep;
};

static lua_State* running;
static Sample samples[200000];
static volatile int taken;
static char* low;
static char* high;

static bool ours(void* pc)
{
    return pc >= low && pc < high;
}

static void onTime(int, siginfo_t*, void* context)
{
    if (taken >= 200000)
        return;
    auto& registers = static_cast<ucontext_t*>(context)->uc_mcontext.gregs;
    Sample& sample = samples[taken];
    sample.helper = nullptr;
    CallInfo* ci = running->ci;
    while (ci > running->base_ci && !ci->p)
        ci--;
    sample.p = ci->p;
    sample.deep = 0;
    for (CallInfo* at = ci; at > running->base_ci && sample.deep < DEEP; at--)
        if (at->p)
            sample.callers[sample.deep++] = at->p;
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

// sample(on, fine). fine is by the clock on the wall, five times a millisecond, where the processor's time comes in steps of 4 ms: only for
// a process that has a processor of its own.
static int sample(lua_State* L)
{
    itimerval every = {};
    static int which = ITIMER_PROF;
    if (lua_toboolean(L, 1))
    {
        which = lua_toboolean(L, 2) ? ITIMER_REAL : ITIMER_PROF;
        running = L;
        struct sigaction action = {};
        action.sa_sigaction = onTime;
        action.sa_flags = SA_SIGINFO | SA_RESTART;
        sigaction(which == ITIMER_REAL ? SIGALRM : SIGPROF, &action, nullptr);
        every.it_interval.tv_usec = every.it_value.tv_usec = which == ITIMER_REAL ? 200 : 1000;
    }
    setitimer(which, &every, nullptr);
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

static std::string nameOf(Proto* p)
{
    return std::string(getstr(p->source)) + ":" + std::to_string(p->linedefined) + " " + (p->debugname ? getstr(p->debugname) : "?");
}

// stacks(each): each sample, as each(names), the names of who runs, who called it and so on, with a line break between them.
static int eachStack(lua_State* L)
{
    for (int i = 0; i < taken; i++)
    {
        std::string names;
        for (int k = 0; k < samples[i].deep; k++)
            names += (k ? "\n" : "") + nameOf(samples[i].callers[k]);
        lua_pushvalue(L, 1);
        lua_pushlstring(L, names.data(), names.size());
        lua_call(L, 1, 0);
    }
    return 0;
}

static int environment(lua_State* L)
{
    const char* value = getenv(luaL_checkstring(L, 1));
    if (value)
        lua_pushstring(L, value);
    else
        lua_pushnil(L);
    return 1;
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
        {"readFile", readFile}, {"isFile", isFile}, {"isDir", isDir}, {"load", load}, {"counts", counts}, {"sample", sample}, {"samples", eachSample}, {"stacks", eachStack}, {"env", environment}, {nullptr, nullptr}};
    // As Roblox does. Without it no function may take a library's functions for what they are, and each leaves at its first.
    luaL_sandbox(L);
    std::ifstream file("bench/native-falls.luau");
    std::stringstream text;
    text << file.rdbuf();
    std::string source = text.str();
    size_t size;
    char* bytecode = luau_compile(source.data(), source.size(), nullptr, &size);
    lua_State* thread = lua_newthread(L);
    luaL_sandboxthread(thread);
    int failed = luau_load(thread, "=bench/native-falls.luau", bytecode, size, 0);
    free(bytecode);
    // What the script gets: these functions, and the words after its name.
    lua_newtable(thread);
    luaL_register(thread, nullptr, host);
    lua_newtable(thread);
    for (int i = 1; i < argc; i++)
    {
        lua_pushstring(thread, argv[i]);
        lua_rawseti(thread, -2, i);
    }
    if (failed || lua_resume(thread, nullptr, 2) != 0)
    {
        fprintf(stderr, "%s\n%s\n", lua_tostring(thread, -1), lua_debugtrace(thread));
        return 1;
    }
    return 0;
}

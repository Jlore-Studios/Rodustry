// Rodustry: original file (GPL-3.0).
// Runs bench/instructions.luau in a Luau whose interpreter counts its instructions, or is looked at every so often (instructions.sh).
#include "Luau/Bytecode.h"
#include "Luau/Common.h"
#include "lua.h"
#include "lualib.h"
#include "luacode.h"
#include "lapi.h"
#include "ldebug.h"
#include "lobject.h"
#include "lstate.h"
#include "lstring.h"
#include "ltable.h"
#include "ltm.h"

#include <algorithm>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <map>
#include <sstream>
#include <string>
#include <sys/stat.h>
#include <sys/time.h>
#include <unordered_map>
#include <vector>

// The names of the instructions, in the order of Luau's own list. instructions.sh makes it no longer than that.
static const char* const NAMES[] = {"NOP", "BREAK", "LOADNIL", "LOADB", "LOADN", "LOADK", "MOVE", "GETGLOBAL", "SETGLOBAL", "GETUPVAL", "SETUPVAL",
    "CLOSEUPVALS", "GETIMPORT", "GETTABLE", "SETTABLE", "GETTABLEKS", "SETTABLEKS", "GETTABLEN", "SETTABLEN", "NEWCLOSURE", "NAMECALL", "CALL", "RETURN",
    "JUMP", "JUMPBACK", "JUMPIF", "JUMPIFNOT", "JUMPIFEQ", "JUMPIFLE", "JUMPIFLT", "JUMPIFNOTEQ", "JUMPIFNOTLE", "JUMPIFNOTLT", "ADD", "SUB", "MUL",
    "DIV", "MOD", "POW", "ADDK", "SUBK", "MULK", "DIVK", "MODK", "POWK", "AND", "OR", "ANDK", "ORK", "CONCAT", "NOT", "MINUS", "LENGTH", "NEWTABLE",
    "DUPTABLE", "SETLIST", "FORNPREP", "FORNLOOP", "FORGLOOP", "FORGPREP_INEXT", "FASTCALL3", "FORGPREP_NEXT", "NATIVECALL", "GETVARARGS",
    "DUPCLOSURE", "PREPVARARGS", "LOADKX", "JUMPX", "FASTCALL", "COVERAGE", "CAPTURE", "SUBRK", "DIVRK", "FASTCALL1", "FASTCALL2", "FASTCALL2K",
    "FORGPREP", "JUMPXEQKNIL", "JUMPXEQKB", "JUMPXEQKN", "JUMPXEQKS", "IDIV", "IDIVK"};

static const char* nameOf(unsigned op)
{
    return op < sizeof(NAMES) / sizeof(NAMES[0]) ? NAMES[op] : "another";
}

const unsigned* volatile runningPc;
bool counting;

// How often each instruction was run, by where it is, and the reads of a field that weren't where the instruction expected it.
static std::unordered_map<const unsigned*, uint64_t> hits;
struct Long
{
    std::string field, how;
};
static std::map<std::pair<const unsigned*, std::string>, uint64_t> longs;
// Which function an instruction is of.
static std::vector<Proto*> protos;

// Who called: the function's first instruction and the caller's, with how often.
static std::map<std::pair<const unsigned*, const unsigned*>, uint64_t> calls;

void countOne(lua_State* L, const unsigned* pc)
{
    hits[pc]++;
    if (LUAU_INSN_OP(*pc) == LOP_RETURN && L->ci > L->base_ci)
    {
        const CallInfo* from = L->ci - 1;
        calls[{(const unsigned*)L->ci->p->code, from->p ? (const unsigned*)from->savedpc - 1 : nullptr}]++;
    }
}

// Where the read finds its field: in the object itself, in the class so many up, or nowhere.
void countLong(lua_State* L, const LuaTable* h, const TString* key, const unsigned* pc)
{
    std::string how = "class ";
    LuaTable* at = const_cast<LuaTable*>(h);
    for (int up = 0;; up++)
    {
        if (!ttisnil(luaH_getstr(at, const_cast<TString*>(key))))
        {
            how = up == 0 ? (sizenode(at) > 256 ? "own, large" : "own") : "up " + std::to_string(up);
            break;
        }
        const TValue* next = at->metatable ? luaH_getstr(at->metatable, L->global->tmname[TM_INDEX]) : luaO_nilobject;
        if (!ttistable(next))
        {
            how = (ttisnil(next) ? "nil after " : "a function after ") + std::to_string(up + 1);
            break;
        }
        at = hvalue(next);
    }
    // A call's method would have been found at once in the class, but for one of these.
    if (LUAU_INSN_OP(*pc) == LOP_NAMECALL && how == "up 1")
    {
        const LuaTable* type = hvalue(luaH_getstr(h->metatable, L->global->tmname[TM_INDEX]));
        const LuaNode* own = &h->node[key->hash & (sizenode(h) - 1)];
        size_t at = size_t((const char*)luaH_getstr(const_cast<LuaTable*>(type), const_cast<TString*>(key)) - (const char*)type->node) / sizeof(LuaNode);
        how += gnext(own) != 0 ? ", another key in the way" : at > 255 ? ", past slot 255" : ", another class than last time";
    }
    longs[{pc, std::string(getstr(key)) + "\t" + how}]++;
}

static void gather(Proto* p)
{
    protos.push_back(p);
    for (int i = 0; i < p->sizep; i++)
        gather(p->p[i]);
}

static Proto* ownerOf(const unsigned* pc)
{
    // by where their code begins
    auto after = std::upper_bound(protos.begin(), protos.end(), pc, [](const unsigned* at, Proto* p) { return at < (const unsigned*)p->code; });
    if (after == protos.begin())
        return nullptr;
    Proto* p = *(after - 1);
    return pc < (const unsigned*)p->code + p->sizecode ? p : nullptr;
}

static std::string placeOf(const unsigned* pc)
{
    Proto* p = ownerOf(pc);
    if (!p)
        return "?";
    return std::string(getstr(p->source)) + "\t" + (p->debugname ? getstr(p->debugname) : "?") + "\t" +
           std::to_string(luaG_getline(p, int(pc - (const unsigned*)p->code)));
}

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

// load(source, name): the chunk's function, compiled as Roblox does.
static int load(lua_State* L)
{
    size_t length;
    const char* source = luaL_checklstring(L, 1, &length);
    std::string name = luaL_checkstring(L, 2);
    lua_CompileOptions options = {};
    options.optimizationLevel = 2;
    options.debugLevel = 1;
    size_t size;
    char* bytecode = luau_compile(source, length, &options, &size);
    int failed = luau_load(L, ("=" + name).c_str(), bytecode, size, 0);
    free(bytecode);
    if (failed)
        lua_error(L);
    // for good, so that no other function gets this one's place in memory
    lua_ref(L, -1);
    gather(clvalue(luaA_toobject(L, -1))->l.p);
    return 1;
}

static int count(lua_State* L)
{
    counting = lua_toboolean(L, 1);
    return 0;
}

struct Sample
{
    const unsigned* pc;
};
static Sample samples[400000];
static volatile int taken;

static void onTime(int)
{
    if (taken < 400000)
    {
        samples[taken].pc = runningPc;
        taken = taken + 1;
    }
}

static int sample(lua_State* L)
{
    itimerval every = {};
    if (lua_toboolean(L, 1))
    {
        struct sigaction action = {};
        action.sa_handler = onTime;
        action.sa_flags = SA_RESTART;
        sigaction(SIGALRM, &action, nullptr);
        every.it_interval.tv_usec = every.it_value.tv_usec = 500;
    }
    setitimer(ITIMER_REAL, &every, nullptr);
    return 0;
}

static void sortProtos()
{
    std::sort(protos.begin(), protos.end(), [](Proto* a, Proto* b) { return a->code < b->code; });
}

static void give(lua_State* L, const unsigned* pc, uint64_t times)
{
    // the last bit is set as a field is searched for
    bool far = size_t(pc) & 1;
    pc = (const unsigned*)(size_t(pc) & ~size_t(1));
    lua_pushvalue(L, 1);
    // What a module holds in a local of its own, another module most often, and reads a field of: Vars.state, Mathf.sin.
    Proto* p = ownerOf(pc);
    bool module = LUAU_INSN_OP(*pc) == LOP_GETTABLEKS && p && pc > (const unsigned*)p->code && LUAU_INSN_OP(pc[-1]) == LOP_GETUPVAL &&
                  LUAU_INSN_A(pc[-1]) == LUAU_INSN_B(*pc);
    lua_pushstring(L, (std::string(nameOf(LUAU_INSN_OP(*pc))) + (module ? " of a module" : "") + (far ? " the long way" : "")).c_str());
    lua_pushstring(L, placeOf(pc).c_str());
    lua_pushnumber(L, double(times));
}

// counts(each): each(instruction, place, times), and samples(each) the same with how often it was seen.
static int counts(lua_State* L)
{
    sortProtos();
    for (auto& [pc, times] : hits)
    {
        give(L, pc, times);
        lua_call(L, 3, 0);
    }
    return 0;
}

static int eachSample(lua_State* L)
{
    sortProtos();
    std::map<const unsigned*, uint64_t> seen;
    for (int i = 0; i < taken; i++)
        if (samples[i].pc)
            seen[samples[i].pc]++;
    for (auto& [pc, times] : seen)
    {
        give(L, pc, times);
        lua_call(L, 3, 0);
    }
    return 0;
}

// calls(each): each(place of the function, place of the caller, times).
static int eachCall(lua_State* L)
{
    sortProtos();
    for (auto& [key, times] : calls)
    {
        lua_pushvalue(L, 1);
        lua_pushstring(L, placeOf(key.first).c_str());
        lua_pushstring(L, key.second ? placeOf(key.second).c_str() : "?");
        lua_pushnumber(L, double(times));
        lua_call(L, 3, 0);
    }
    return 0;
}

// longs(each): each(instruction, place, times, "field\thow").
static int eachLong(lua_State* L)
{
    sortProtos();
    for (auto& [key, times] : longs)
    {
        give(L, key.first, times);
        lua_pushstring(L, key.second.c_str());
        lua_call(L, 4, 0);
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

int main(int argc, char** argv)
{
    lua_State* L = luaL_newstate();
    luaL_openlibs(L);
    static const luaL_Reg host[] = {{"readFile", readFile}, {"isFile", isFile}, {"isDir", isDir}, {"load", load}, {"count", count}, {"counts", counts},
        {"sample", sample}, {"samples", eachSample}, {"longs", eachLong}, {"calls", eachCall}, {"env", environment}, {nullptr, nullptr}};
    luaL_sandbox(L);
    std::ifstream file("bench/instructions.luau");
    std::stringstream text;
    text << file.rdbuf();
    std::string source = text.str();
    size_t size;
    char* bytecode = luau_compile(source.data(), source.size(), nullptr, &size);
    lua_State* thread = lua_newthread(L);
    luaL_sandboxthread(thread);
    int failed = luau_load(thread, "=bench/instructions.luau", bytecode, size, 0);
    free(bytecode);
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

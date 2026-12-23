// Rodustry: original file (GPL-3.0).
// Prints how many bytes of native code each file given makes, then its functions and its name (native-size.sh).
#include "Luau/CodeGen.h"
#include "Luau/Common.h"
#include "lua.h"
#include "luacode.h"
#include "lualib.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <sstream>
#include <string>

int main(int argc, char** argv)
{
    int failed = 0;
    for (int i = 1; i < argc; i++)
    {
        std::ifstream file(argv[i]);
        std::stringstream text;
        text << file.rdbuf();
        std::string source = text.str();

        lua_State* L = luaL_newstate();
        Luau::CodeGen::create(L);
        lua_CompileOptions options = {};
        options.optimizationLevel = 2;
        options.debugLevel = 1;
        size_t size;
        char* bytecode = luau_compile(source.data(), source.size(), &options, &size);
        if (luau_load(L, argv[i], bytecode, size, 0) != 0)
        {
            fprintf(stderr, "%s\n", lua_tostring(L, -1));
            failed = 1;
        }
        else
        {
            Luau::CodeGen::CompilationStats stats;
            Luau::CodeGen::CompilationOptions native;
            auto result = Luau::CodeGen::compile(L, -1, native, &stats);
            printf("%9zu %4u %s%s\n", stats.nativeCodeSizeBytes + stats.nativeDataSizeBytes, stats.functionsCompiled, argv[i],
                result.protoFailures.empty() ? "" : " (some functions are over a limit, and stay interpreted)");
        }
        free(bytecode);
        lua_close(L);
    }
    return failed;
}

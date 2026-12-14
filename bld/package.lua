-- Declarative static build manifest for Luametry (C++ Manifold CSG engine).
return {
    bin = "luametry",
    entry = "entry.lua",
    luam = "0.5.0",
    strict = true,
    with = {"lfs", "zip"},
    always_include = {"shapes", "slicer", "paths", "dkjson"},
    native = {
        {
            name = "csg.manifold",
            luaopen = "luaopen_csg_manifold",
            sources = {"src/csg_manifold.cpp"},
            cxx = true,
            cflags_env = "MANIFOLD_CFLAGS",
            ldflags_env = "MANIFOLD_LDFLAGS",
        },
    },
}

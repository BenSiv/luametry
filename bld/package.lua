-- Declarative static build manifest for Luametry (C++ Manifold CSG engine).
return {
    bin = "luametry",
    entry = "entry.lua",
    luam = "88f473f273732b6792e0ed36f54b9648f0e9ef8c",
    strict = true,
    with = {"lfs"},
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

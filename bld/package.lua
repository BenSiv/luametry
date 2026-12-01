-- Declarative static build manifest for Luametry (C++ Manifold CSG engine).
return {
    bin = "luametry",
    entry = "entry.lua",
    luam = "16a362f6ce8faebf0960827177bfa2eeb54b97ee",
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

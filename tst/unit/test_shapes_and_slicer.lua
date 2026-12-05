-- Regression tests for `shapes.arch`, `slicer.segments_to_shape`, and `slicer.project_mesh`
-- verifying both scene-graph construction and Manifold CSG volume evaluation.

const cad = require("cad")
const shapes = require("shapes")
const slicer = require("slicer")

arch_solid = shapes.arch({width = 12, height = 3, thickness = 2, fn = 32})
assert(type(arch_solid) == "table" and arch_solid.type == "op" and arch_solid.op == "difference",
    "shapes.arch with positive inner_width builds difference scene node")
arch_vol = cad.query.volume(arch_solid)
assert(arch_vol > 100 and arch_vol < 230, "shapes.arch renders non-zero hollow cylinder volume: " .. tostring(arch_vol))

arch_full = shapes.arch({width = 6, height = 4, thickness = 2, fn = 32})
assert(type(arch_full) == "table" and arch_full.type == "shape" and arch_full.shape == "cylinder",
    "shapes.arch with non-positive inner_width returns outer cylinder")
assert(cad.query.volume(arch_full) > 50, "shapes.arch solid cylinder renders positive volume")

segs = {
    {{x = 0, y = 0, z = 0}, {x = 4, y = 0, z = 0}},
    {{x = 4, y = 0, z = 0}, {x = 4, y = 3, z = 0}},
}
seg_node = slicer.segments_to_shape(segs, 0.5)
assert(type(seg_node) == "table" and seg_node.type == "op" and seg_node.op == "union",
    "slicer.segments_to_shape unions segment cubes")
assert(cad.query.volume(seg_node) > 1.0, "slicer.segments_to_shape renders positive Manifold volume")

empty_node = slicer.segments_to_shape({}, 0.2)
assert(type(empty_node) == "table" and empty_node.type == "shape" and empty_node.shape == "cube",
    "slicer.segments_to_shape empty input returns zero cube")

-- Unit tetrahedron mesh for `slicer.project_mesh`
tetra_mesh = {
    facets = {
        {vertices = {{x = 0, y = 0, z = 0}, {x = 2, y = 0, z = 0}, {x = 0, y = 2, z = 0}}},
        {vertices = {{x = 0, y = 0, z = 0}, {x = 2, y = 0, z = 0}, {x = 0, y = 0, z = 2}}},
        {vertices = {{x = 0, y = 0, z = 0}, {x = 0, y = 2, z = 0}, {x = 0, y = 0, z = 2}}},
        {vertices = {{x = 2, y = 0, z = 0}, {x = 0, y = 2, z = 0}, {x = 0, y = 0, z = 2}}},
    },
}
proj_node = slicer.project_mesh(tetra_mesh, "z", 0.5)
assert(type(proj_node) == "table" and proj_node.type == "op" and proj_node.op == "union",
    "slicer.project_mesh unions multi-slice projections")
assert(cad.query.volume(proj_node) > 0.05, "slicer.project_mesh renders positive Manifold volume")

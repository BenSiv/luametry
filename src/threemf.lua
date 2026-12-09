-- 3MF (3D Manufacturing Format) OPC/ZIP package encoder.

const zip = require("zip")

const threemf = {}

function threemf.encode_model_xml(mesh)
    lines = {
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
        "<model unit=\"millimeter\" xml:lang=\"en-US\" xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\">",
        "  <metadata name=\"Title\">Luametry Model</metadata>",
        "  <resources>",
        "    <object id=\"1\" type=\"model\">",
        "      <mesh>",
        "        <vertices>",
    }

    for _, v in ipairs(mesh.verts) do
        table.insert(lines, string.format("          <vertex x=\"%.6f\" y=\"%.6f\" z=\"%.6f\" />", v[1], v[2], v[3]))
    end

    table.insert(lines, "        </vertices>")
    table.insert(lines, "        <triangles>")

    for _, f in ipairs(mesh.faces) do
        table.insert(lines, string.format("          <triangle v1=\"%d\" v2=\"%d\" v3=\"%d\" />", f[1] - 1, f[2] - 1, f[3] - 1))
    end

    table.insert(lines, "        </triangles>")
    table.insert(lines, "      </mesh>")
    table.insert(lines, "    </object>")
    table.insert(lines, "  </resources>")
    table.insert(lines, "  <build>")
    table.insert(lines, "    <item objectid=\"1\" />")
    table.insert(lines, "  </build>")
    table.insert(lines, "</model>")

    return table.concat(lines, "\n")
end

function threemf.encode_content_types()
    return """<?xml version="1.0" encoding="UTF-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml" />
  <Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml" />
</Types>"""
end

function threemf.encode_rels()
    return """<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rel0" Target="/3D/3dmodel.model" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel" />
</Relationships>"""
end

function threemf.export(mesh, filename)
    archive_bytes, zerr = zip.write({
        {name = "[Content_Types].xml", data = threemf.encode_content_types()},
        {name = "_rels/.rels", data = threemf.encode_rels()},
        {name = "3D/3dmodel.model", data = threemf.encode_model_xml(mesh)},
    })
    if archive_bytes == nil then
        return false, zerr
    end
    out_file, ferr = io.open(filename, "wb")
    if out_file == nil then
        return false, ferr
    end
    ok_w, werr = io.write(out_file, archive_bytes)
    io.close(out_file)
    if ok_w == nil then
        return false, werr
    end
    return true, nil
end

return threemf

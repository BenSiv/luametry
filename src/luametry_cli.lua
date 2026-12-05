-- cli.lua
-- Command-line interface for Luametry

const data = require("data")
const lfs = require("lfs")

const cli = {}

cli.SETTINGS_SCHEMA = {
    fields = {
        viewer = "string",
        viewer_args = "string",
    },
    reject_secrets = true,
}

-- Default configuration
default_viewer = os.getenv("LUAMETRY_VIEWER")
if default_viewer == nil then
    default_viewer = "f3d"
end
cli.config = {
    viewer = default_viewer,
    viewer_args = "--up +Z --grid --grid-absolute --resolution 1200,800"
}

-- Helper to get the real home directory (handles sudo)
function cli.get_real_home()
    h = os.getenv("HOME")
    su = os.getenv("SUDO_USER")
    if su != nil and su != "" then
        tmp = "/tmp/luam_home"
        os.execute("getent passwd " .. su .. " | cut -d: -f6 > " .. tmp)
        f = io.open(tmp, "r")
        if f != nil then
            io.input(f)
            rh = io.read("*l")
            io.close(f)
            os.remove(tmp)
            if rh != nil and rh != "" then
                return rh
            end
        end
    end
    return h
end

-- Load user settings strictly as a pure data literal (`mode = "td"`) against a closed schema.
function cli.load_config(custom_path)
    settings_path = custom_path
    if settings_path == nil then
        home = cli.get_real_home()
        if home == nil or home == "" then
            return true, nil
        end
        settings_path = home .. "/.config/luametry/settings.lua"
    end
    cfg, err = data.load(settings_path, {optional = true, literal = true})
    if err != nil then
        io.write(io.stderr, "luametry: invalid config " .. tostring(err) .. "\n")
        return false, err
    end
    if cfg == nil then
        return true, nil
    end
    ok_v, verr = data.validate(cfg, cli.SETTINGS_SCHEMA, settings_path)
    if not ok_v then
        io.write(io.stderr, "luametry: invalid config " .. tostring(verr) .. "\n")
        return false, verr
    end
    for k, v in pairs(cfg) do
        cli.config[k] = v
    end
    return true, nil
end
cli.load_config()

-- Help strings for each command
cli.help_strings = {
    ["luametry"] = """
Usage: luametry <command> [options]

luametry run <file>
luametry live <file> [-v viewer]
luametry analyze <file>
luametry reverse <file>

defaults:
run  -> execute script, generate STL + manifest
live -> run + watch + viewer
analyze -> show model structure and metadata
reverse -> reverse engineer STL to Luametry code

luametry <command> -h for more info
    """,
    ["luametry run"] = """
Description:
Runs a CAD script and generates an STL file.

Required:
<file>  Path to the Lua CAD script.

Examples:
luametry run tst/benchy.lua
    """,
    ["luametry live"] = """
Description:
Live preview mode: runs the script, watches for changes, 
and opens a 3D viewer that reloads on file changes.

Required:
<file>  Path to the Lua CAD script.

Examples:
luametry live tst/benchy.lua
luametry live tst/benchy.lua -v meshlab
    """,
    ["luametry analyze"] = """
Description:
Analyzes a CAD script and prints the structure of the returned shape, 
including labels and source code locations.

Required:
<file>  Path to the Lua CAD script.

Examples:
luametry analyze tst/examples/hex_bolt_simple.lua
    """,
    ["luametry reverse"] = """
Description:
Analyzes a CAD script and attempts to reverse-engineer it back into 
parametric Luametry code.

Required:
<file>  Path to the Lua CAD script.

Examples:
luametry reverse tst/benchy.lua
    """,
    ["luametry export"] = """
Description:
Runs a script and exports the returned shape to a file.

Required:
<file>         Path to the Lua CAD script.
-o, --output   Path to the output file (STL or STEP).

Examples:
luametry export tst/benchy.lua -o out/result.stl
luametry export tst/bolt.lua -o out/bolt.step
    """,
    ["luametry install"] = """
Description:
Installs the luametry binary to /usr/local/bin/luametry.
Requires sudo/administrative privileges.

Examples:
sudo luametry install
    """,
    ["luametry update"] = """
Description:
Updates Luametry by pulling latest from git and rebuilding.
Does not automatically install to system path.

Examples:
luametry update
    """,
    ["luametry screenshot"] = """
Description:
Generates a PNG screenshot of a CAD script using f3d.

Required:
<file>  Path to the Lua CAD script.

Optional:
-o --output <file>  Output PNG path (default: out/<script>.png)
--width <n>         Image width (default: 1200)
--height <n>        Image height (default: 800)
--show              Open the image after rendering

Examples:
luametry screenshot tst/examples/hex_bolt.lua
luametry screenshot tst/examples/hex_bolt.lua -o bolt.png --show
    """
}

function cli.get_help(command)
    help_str = cli.help_strings[command]
    if help_str == nil then
        help_str = cli.help_strings["luametry"]
    end
    return string.dedent(help_str)
end

-- Helper to resolve script filename, auto-appending .lua if needed
function cli.resolve_script_path(script)
    if script == nil then return nil end
    if lfs.attributes(script) == nil and lfs.attributes(script .. ".lua") != nil then
        return script .. ".lua"
    end
    return script
end

-- Helper to recursively find all .lua files in a directory
function cli.scan_dir(dir, results)
    for entry in lfs.dir(dir) do
        if entry != "." and entry != ".." then
            path = dir .. "/" .. entry
            attr = lfs.attributes(path)
            if attr.mode == "directory" then
                cli.scan_dir(path, results)
            elseif string.match(entry, "%.lua$") != nil then
                table.insert(results, path)
            end
        end
    end
end

-- Helper to collect all files that should trigger a rebuild
function cli.get_watch_files(script)
    files = {}
    -- 1. Core source files
    if lfs.attributes("src") != nil then
        cli.scan_dir("src", files)
    end
    
    -- 2. Script directory
    if script != nil then
        script_dir = string.match(script, "(.*)/")
        if script_dir == nil then
            script_dir = "."
        end
        if script_dir != "src" then -- Avoid double scan
            for entry in lfs.dir(script_dir) do
                if string.match(entry, "%.lua$") != nil then
                    table.insert(files, script_dir .. "/" .. entry)
                end
            end
        end
    end
    
    -- 3. Config
    conf = cli.get_real_home() .. "/.config/luametry/settings.lua"
    if lfs.attributes(conf) != nil then
        table.insert(files, conf)
    end
    
    return files
end

function cli.get_mtimes(paths)
    mtimes = {}
    for _, path in ipairs(paths) do
        attr = lfs.attributes(path)
        if attr != nil then
            mtimes[path] = attr.modification
        end
    end
    return mtimes
end

-- Watch files and call callback on change
function cli.watch_loop(script, on_change)
    print("Watching for changes")
    
    last_files = cli.get_watch_files(script)
    last_mtimes = cli.get_mtimes(last_files)
    
    while true do
        os.execute("sleep 1")
        
        current_files = cli.get_watch_files(script)
        current_mtimes = cli.get_mtimes(current_files)
        
        changed = false
        
        -- Check for changes in mtimes or new/deleted files
        for path, mtime in pairs(current_mtimes) do
            if last_mtimes[path] != mtime then
                if last_mtimes[path] != nil then
                    print("Changed: " .. path)
                else
                    print("New file detected: " .. path)
                end
                changed = true
                break
            end
        end
        
        -- Check for deleted files
        if changed == false then
            for path, _ in pairs(last_mtimes) do
                if current_mtimes[path] == nil then
                    print("File removed: " .. path)
                    changed = true
                    break
                end
            end
        end

        if changed then
            on_change()
            last_mtimes = current_mtimes
        end
    end
end

-- Custom error handler for xpcall
function cli.error_handler(err)
    return debug.traceback(err, 2)
end

function cli.safe_dofile(path)
    ok, res = xpcall(function() return dofile(path) end, cli.error_handler)
    if not ok then
        print("\n" .. string.rep("-", 40))
        print("LUAMETRY SCRIPT ERROR")
        print(string.rep("-", 40))
        print(res)
        print(string.rep("-", 40) .. "\n")
        return nil, res
    end
    return res
end

-- Run a script
function cli.do_run(cmd_args)
    -- Check for help flags first
    for _, a in ipairs(cmd_args) do
        if a == "-h" or a == "--help" then
            print(cli.get_help("luametry run"))
            return "success"
        end
    end
    
    script = nil
    output_path = nil
    
    i = 1
    while i <= #cmd_args do
        a = cmd_args[i]
        if a == "-o" or a == "--output" then
            output_path = cmd_args[i + 1]
            i = i + 2
        else
            if script == nil then
                script = a
            end
            i = i + 1
        end
    end
    
    if script == nil then
        io.write(io.stderr, "Error: No script specified" .. "\n")
        print(cli.get_help("luametry run"))
        return "error"
    end

    script = cli.resolve_script_path(script)

    res = cli.safe_dofile(script)
    if res == nil then return "error" end
    
    -- If script returns a shape, export it
    if type(res) == "table" and res.type != nil then
        if output_path == nil then
            basename = string.match(script, "([^/]+)%.lua$")
            if basename == nil then
                basename = "output"
            end
            output_path = "out/" .. basename .. ".stl"
        end
        cad_mod = require("cad")
        print("Exporting to " .. output_path)
        if cad_mod.export(res, output_path) == false then
            return "error"
        end
        
        -- Automatic Manifest Export
        manifest_path = output_path .. ".manifest.json"
        print("Exporting manifest to " .. manifest_path)
        cad_mod.export_manifest(res, manifest_path)
        
        print("Success.")
    end
    
    return "success"
end

-- Analyze model structure
function cli.do_analyze(cmd_args)
     -- Check for help flags first
    for _, a in ipairs(cmd_args) do
        if a == "-h" or a == "--help" then
            print(cli.get_help("luametry analyze"))
            return "success"
        end
    end
    
    script = cmd_args[1]
    if script == nil then
        io.write(io.stderr, "Error: No script specified" .. "\n")
        return "error"
    end

    script = cli.resolve_script_path(script)
    
    res = cli.safe_dofile(script)
    if res == nil then return "error" end
    
    if type(res) != "table" or res.type == nil then
        io.write(io.stderr, "Error: Script did not return a valid shape." .. "\n")
        return "error"
    end
    
    print("\nLUAMETRY MODEL ANALYSIS")
    print(string.rep("=", 40))
    
    function format_params(p)
        if p == nil then return "" end
        if type(p) != "table" then return " (" .. tostring(p) .. ")" end
        
        parts = {}
        for k, v in pairs(p) do
            if type(v) != "function" then
                v_str = ""
                if type(v) == "table" then
                    i_parts = {}
                    for ik, iv in pairs(v) do
                        if #i_parts > 10 then break end
                        if type(ik) == "number" then
                            table.insert(i_parts, tostring(iv))
                        else
                            table.insert(i_parts, ik .. "=" .. tostring(iv))
                        end
                    end
                    v_str = "{" .. table.concat(i_parts, ", ") .. "}"
                else
                    v_str = tostring(v)
                end
                
                if type(k) == "number" then
                    table.insert(parts, v_str)
                else
                    table.insert(parts, k .. "=" .. v_str)
                end
            end
        end
        if #parts == 0 then return "" end
        return " (" .. table.concat(parts, ", ") .. ")"
    end
    
    function dump_node(node, indent)
        prefix = string.rep("  ", indent)
        label = ""
        if node.label != nil then
            label = " [" .. node.label .. "]"
        end
        source = ""
        if node.source_info != nil then
            source = " (" .. string.match(node.source_info.source, "([^/]+)$") .. ":" .. node.source_info.line .. ")"
        end
        
        info = ""
        if node.type == "shape" then
            info = node.shape
        elseif node.type == "transform" then
            info = node.transform
        elseif node.type == "op" then
            info = node.op
        else
            info = node.type
        end
        
        params = format_params(node.params)
        
        print(prefix .. "- " .. info .. label .. params .. source)
        
        if node.child != nil then
            dump_node(node.child, indent + 1)
        end
        if node.children != nil then
            for _, child in ipairs(node.children) do
                dump_node(child, indent + 1)
            end
        end
    end
    
    dump_node(res, 0)
    print(string.rep("=", 40) .. "\n")
    return "success"
end

-- Live preview
function cli.do_live(cmd_args)
    -- Check for help flags first
    for _, a in ipairs(cmd_args) do
        if a == "-h" or a == "--help" then
            print(cli.get_help("luametry live"))
            return "success"
        end
    end
    
    -- Parse optional viewer flag
    viewer = cli.config.viewer
    script = nil
    i = 1
    while i <= #cmd_args do
        a = cmd_args[i]
        if a == "-v" or a == "--viewer" then
            viewer = cmd_args[i + 1]
            i = i + 2
        else
            if script == nil then
                script = a
            end
            i = i + 1
        end
    end
    
    if script == nil then
        io.write(io.stderr, "Error: No script specified" .. "\n")
        print(cli.get_help("luametry live"))
        return "error"
    end

    script = cli.resolve_script_path(script)
    
    print("Luametry Live Mode")
    print("Script: " .. script)
    print("Viewer: " .. viewer)
    
    basename = string.match(script, "([^/]+)%.lua$")
    if basename == nil then
        basename = "output"
    end
    output_file = "out/" .. basename .. ".stl"
    
    -- Function to build and export
    function build_and_export()
        res = cli.safe_dofile(script)
        if type(res) == "table" and res.type != nil then
            cad_mod = require("cad")
            cad_mod.export(res, output_file)
        end
    end

    -- Initial build
    build_and_export()
    
    -- Launch viewer in background
    viewer_cmd = viewer .. " " .. cli.config.viewer_args .. " " .. output_file .. " &"
    print("Tip: Press R in f3d to reload after changes.")
    os.execute(viewer_cmd)
    
    -- Give viewer time to start
    os.execute("sleep 0.5")
    
    function viewer_running()
        ret = os.execute("pgrep -x " .. viewer .. " > /dev/null 2>&1")
        return ret == 0 or ret == true
    end
    
    print("Watching for changes (Ctrl+C or close viewer to stop)")
    last_files = cli.get_watch_files(script)
    last_mtimes = cli.get_mtimes(last_files)
    
    while viewer_running() do
        os.execute("sleep 1")
        
        current_files = cli.get_watch_files(script)
        current_mtimes = cli.get_mtimes(current_files)
        
        changed = false
        for path, mtime in pairs(current_mtimes) do
            if last_mtimes[path] != mtime then
                print("Changed: " .. path .. " - Rebuilding")
                build_and_export()
                changed = true
                break
            end
        end
        
        if changed == false then
             for path, _ in pairs(last_mtimes) do
                if current_mtimes[path] == nil then
                    print("File removed - Rebuilding")
                    build_and_export()
                    changed = true
                    break
                end
            end
        end

        if changed then
            last_mtimes = current_mtimes
        end
    end
    
    print("Live mode stopped.")
    print("Live mode stopped.")
    return "success"
end

-- Export command
function cli.do_export(cmd_args)
    -- Check for help flags first
    for _, a in ipairs(cmd_args) do
        if a == "-h" or a == "--help" then
            print(cli.get_help("luametry export"))
            return "success"
        end
    end
    
    script = nil
    output_path = nil
    
    i = 1
    while i <= #cmd_args do
        a = cmd_args[i]
        if a == "-o" or a == "--output" then
            output_path = cmd_args[i + 1]
            i = i + 2
        else
            if script == nil then
                script = a
            end
            i = i + 1
        end
    end
    
    if script == nil then
        io.write(io.stderr, "Error: No script specified" .. "\n")
        print(cli.get_help("luametry export"))
        return "error"
    end

    script = cli.resolve_script_path(script)
    
    if output_path == nil then
        io.write(io.stderr, "Error: No output file specified (-o/--output)" .. "\n")
        print(cli.get_help("luametry export"))
        return "error"
    end
    
    -- Execute script and get result
    -- We assume the script returns the shape
    result = dofile(script)
    
    if result == nil then
        io.write(io.stderr, "Error: Script did not return a shape." .. "\n")
        print("Ensure your script ends with 'return my_shape'")
        return "error"
    end
    
    cad_mod = require("cad")
    print("Exporting to " .. output_path)
    success = cad_mod.export(result, output_path)
    
    if success then
        -- Automatic Manifest Export
        manifest_path = output_path .. ".manifest.json"
        print("Exporting manifest to " .. manifest_path)
        cad_mod.export_manifest(result, manifest_path)
        
        print("Success.")
        return "success"
    else
        print("Export failed.")
        return "error"
    end
end

-- Install command
function cli.do_install(cmd_args)
    -- Check for help flags first
    for _, a in ipairs(cmd_args) do
        if a == "-h" or a == "--help" then
            print(cli.get_help("luametry install"))
            return "success"
        end
    end

    print("Installing Luametry to /usr/local/bin/luametry")
    -- Ensure you are in the project root
    source = "bin/luametry"
    if lfs.attributes(source) == nil then
        io.write(io.stderr, "Error: Could not find binary at " .. source .. "\n")
        print("Ensure you are running this from the project root.")
        return "error"
    end

    -- 1. Setup global config
    home = cli.get_real_home()
    if home != nil then
        config_dir = home .. "/.config/luametry"
        settings_file = config_dir .. "/settings.lua"
        
        -- Create directory
        os.execute("mkdir -p " .. config_dir)
        
        -- Create default settings if missing
        if lfs.attributes(settings_file) == nil then
            print("Initializing config: " .. settings_file)
            f = io.open(settings_file, "w")
            if f != nil then
                io.write(f, "return {\n")
                io.write(f, "    -- Default 3D viewer\n")
                io.write(f, "    viewer = \"f3d\",\n")
                io.write(f, "    -- Arguments passed to viewer in live mode\n")
                io.write(f, "    viewer_args = \"--up +Z --grid --grid-absolute --resolution 1200,800\"\n")
                io.write(f, "}\n")
                io.close(f)
            end
        else
            print("Config already exists: " .. settings_file)
        end
    end

    -- 2. Install binary
    cmd = "cp " .. source .. " /usr/local/bin/luametry"
    print("Running: " .. cmd)
    ret = os.execute(cmd)
    
    if ret == 0 or ret == true then
        print("Successfully installed luametry.")
        return "success"
    else
        print("Installation failed. Did you run with sudo?")
        return "error"
    end
end

-- Update command
function cli.do_update(cmd_args)
    print("Updating Luametry")
    
    -- Check for git
    if lfs.attributes(".git") == nil then
        io.write(io.stderr, "Error: Not a git repository. Update command only works inside the source repo." .. "\n")
        return "error"
    end
    
    print("Pulling latest changes")
    os.execute("git pull")
    
    print("Rebuilding")
    ret = os.execute("bash bld/build.sh")
    
    if ret == 0 or ret == true then
        print("\nUpdate complete. New binary at bin/luametry")
        print("Run 'sudo luametry install' to update your system-wide installation.")
        return "success"
    else
        print("\nBuild failed during update.")
        return "error"
    end
end

-- Screenshot command
function cli.do_screenshot(cmd_args)
    -- Check for help flags first
    for _, a in ipairs(cmd_args) do
        if a == "-h" or a == "--help" then
            print(cli.get_help("luametry screenshot"))
            return "success"
        end
    end
    
    script = nil
    output_path = nil
    width = 1200
    height = 800
    show = false
    
    i = 1
    while i <= #cmd_args do
        a = cmd_args[i]
        if a == "-o" or a == "--output" then
            output_path = cmd_args[i + 1]
            i = i + 2
        elseif a == "--width" then
            width = tonumber(cmd_args[i + 1])
            i = i + 2
        elseif a == "--height" then
            height = tonumber(cmd_args[i + 1])
            i = i + 2
        elseif a == "--show" then
            show = true
            i = i + 1
        else
            if script == nil then
                script = a
            end
            i = i + 1
        end
    end
    
    if script == nil then
        io.write(io.stderr, "Error: No script specified" .. "\n")
        print(cli.get_help("luametry screenshot"))
        return "error"
    end

    script = cli.resolve_script_path(script)
    
    if output_path == nil then
        basename = string.match(script, "([^/]+)%.lua$")
        if basename == nil then
            basename = "screenshot"
        end
        output_path = "out/" .. basename .. ".png"
    end
    
    res = cli.safe_dofile(script)
    if res == nil then return "error" end
    
    if type(res) == "table" and res.type != nil then
        cad_mod = require("cad")
        
        -- We need an STL to screenshot
        tmp_stl = "/tmp/luam_ss_" .. os.time() .. ".stl"
        cad_mod.export(res, tmp_stl)
        
        print("Rendering screenshot to " .. output_path)
        f3d_args = cli.config.viewer_args
        if f3d_args == nil then
            f3d_args = "--up +Z"
        end
        cmd = string.format("f3d %s --output %s --resolution %d,%d %s > /dev/null 2>&1", 
                           f3d_args, output_path, width, height, tmp_stl)
        
        ret = os.execute(cmd)
        os.remove(tmp_stl)
        
        if ret == 0 or ret == true then
            print("Success.")
            if show then
                os.execute("xdg-open " .. output_path .. " &")
            end
            return "success"
        else
            io.write(io.stderr, "Error: f3d rendering failed. Is f3d installed?" .. "\n")
            return "error"
        end
    else
        io.write(io.stderr, "Error: Script did not return a shape." .. "\n")
        return "error"
    end
end

-- Reverse CAD command
function cli.do_reverse(cmd_args)
    -- Check for help flags first
    for _, a in ipairs(cmd_args) do
        if a == "-h" or a == "--help" then
            print(cli.get_help("luametry reverse"))
            return "success"
        end
    end
    
    script = cmd_args[1]
    if script == nil then
        io.write(io.stderr, "Error: No script specified" .. "\n")
        return "error"
    end

    script = cli.resolve_script_path(script)
    
    val = nil
    if string.match(script, "%.stl$") != nil then
        print("Importing mesh: " .. script)
        cad = require("cad")
        ok, res = xpcall(function() return cad.create.from_stl(script) end, cli.error_handler)
        if ok then val = res end
    elseif string.match(script, "%.obj$") != nil then
        print("Importing mesh: " .. script)
        cad = require("cad")
        ok, res = xpcall(function() return cad.create.from_obj(script) end, cli.error_handler)
        if ok then val = res end
    else
        val = cli.safe_dofile(script)
    end
    
    if val == nil then return "error" end
    
    if type(val) != "table" or val.type == nil then
        io.write(io.stderr, "Error: Script did not return a valid shape." .. "\n")
        return "error"
    end
    
    print("Analyzing geometry for primitives")
    re = require("reparameterize")
    cad_mod = require("cad")
    analysis = re.analyze(val, cad_mod)
    
    print("\nREVERSE CAD RESULT")
    print(string.rep("=", 40))
    print(re.to_code(analysis))
    print(string.rep("=", 40) .. "\n")
    
    basename = string.match(script, "([^/]+)%.lua$")
    if basename == nil then
        basename = "output"
    end
    print("Suggested recovery script: " .. basename .. "_re.lua")
    return "success"
end

-- Main entry point
function cli.main(argv)
    args = argv
    if args == nil then
        args = arg
    end
    command_funcs = {
        ["run"] = cli.do_run,
        ["live"] = cli.do_live,
        ["export"] = cli.do_export,
        ["install"] = cli.do_install,
        ["update"] = cli.do_update,
        ["screenshot"] = cli.do_screenshot,
        ["analyze"] = cli.do_analyze,
        ["reverse"] = cli.do_reverse
    }
    
    command = args[1]
    
    -- Check for help flags at top level
    if command == nil or command == "-h" or command == "--help" then
        print(cli.get_help("luametry"))
        if command == nil then
            return 1
        end
        return 0
    end
    
    -- Update arg[0] for subcommand help
    if _G.arg != nil then
        _G.arg[0] = "luametry " .. command
    end
    
    -- Collect remaining arguments
    cmd_args = {}
    for i = 2, #args do
        table.insert(cmd_args, args[i])
    end
    
    func = command_funcs[command]
    if func == nil then
        io.write(io.stderr, "Error: '" .. command .. "' is not a valid command\n\n")
        io.write(io.stderr, cli.get_help("luametry") .. "\n")
        return 1
    end
    
    status = func(cmd_args)
    if status != "success" and status != 0 then
        return 1
    end
    return 0
end

return cli

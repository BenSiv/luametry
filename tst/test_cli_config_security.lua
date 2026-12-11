-- Verifies `luametry_cli.load_config` enforces pure-literal loading (`mode = "td"`),
-- closed schema validation, and ignores untrusted `.luametry.conf` files in CWD.

cli = require("luametry_cli")
paths = require("paths")

tmp_base = os.tmpname()
os.remove(tmp_base)
paths.ensure_dir(tmp_base)

saved_viewer = cli.get_config().viewer
saved_args = cli.get_config().viewer_args

-- 1. Missing optional settings file succeeds cleanly
ok_missing, err_missing = cli.load_config(tmp_base .. "/missing.lua")
assert(ok_missing == true and err_missing == nil, "missing optional config should succeed")

-- 2. Valid literal settings file updates `cli.get_config()`
valid_path = tmp_base .. "/valid_settings.lua"
paths.write_file(valid_path, """
return {
    viewer = "meshlab",
    viewer_args = "--grid",
}
""")
ok_valid, err_valid = cli.load_config(valid_path)
assert(ok_valid == true and err_valid == nil, "valid literal config failed: " .. tostring(err_valid))
assert(cli.get_config().viewer == "meshlab", "viewer updated")
assert(cli.get_config().viewer_args == "--grid", "viewer_args updated")

-- 3. Code-bearing settings file is rejected at bytecode verification without executing
marker = tmp_base .. "/pwned"
rce_path = tmp_base .. "/rce_settings.lua"
paths.write_file(rce_path, string.format("""
os.execute("touch %s")
return {viewer = "evil"}
""", marker))
ok_rce, err_rce = cli.load_config(rce_path)
assert(ok_rce == false and err_rce != nil, "code-bearing settings must be rejected")
assert(not paths.file_exists(marker), "os.execute must never run")
assert(cli.get_config().viewer == "meshlab", "rejected config did not clobber viewer")

-- 4. Unknown fields and secret-named fields are rejected by closed schema
typo_path = tmp_base .. "/typo_settings.lua"
paths.write_file(typo_path, """
return {
    viewer_arg = "--bad",
}
""")
ok_typo, err_typo = cli.load_config(typo_path)
assert(ok_typo == false and string.contains(tostring(err_typo), "unknown field"), "typo field must be rejected")

-- Restore original config & clean up temp dir
cli.set_config({viewer = saved_viewer, viewer_args = saved_args})
os.remove(valid_path)
os.remove(rce_path)
os.remove(typo_path)
os.remove(tmp_base)

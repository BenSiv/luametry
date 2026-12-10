-- Main entry point for Luametry

cli = require("cli")
luametry_cli = require("luametry_cli")

cli.main("luametry", luametry_cli.main, arg, {prefix = false})

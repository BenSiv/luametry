-- Main entry point for Luametry

const cli = require("cli")
const luametry_cli = require("luametry_cli")

cli.main("luametry", luametry_cli.main, arg, {prefix = false})

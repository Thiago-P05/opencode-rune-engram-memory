--!strict
-- Edit this file in the installed copy, then restart Rune.
-- Arguments are passed directly, not interpreted by a shell.
-- env adds/overrides variables inherited from Rune. Do not commit secrets.
-- Example project override: args = { "mcp", "--project", "my-project" }
-- Or use env = { ENGRAM_PROJECT = "my-project" }. Check your Engram version.
return {
    program = "engram",
    args = { "mcp" },
    env = {} :: { [string]: string },
}

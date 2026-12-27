---@meta _

std = "luajit"
cache = true
codes = true
-- Tests and the demo set fields such as vim.env and vim.o.
globals = { "vim" }
files["tests/**"] = {
  read_globals = {
    "arg",
    "assert",
    "describe",
    "it",
    "before_each",
    "after_each",
  },
}
files["docs/demo/**"] = { read_globals = { "arg" } }

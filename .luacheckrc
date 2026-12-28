---@meta _

std = "luajit"
cache = true
codes = true
-- docs/reference/ shows each annotation, which stays on one line.
max_comment_line_length = false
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
files["scripts/**"] = { read_globals = { "arg" } }

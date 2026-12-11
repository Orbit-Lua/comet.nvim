local comet = require("comet")
local render = require("comet.ui.render")
local state = require("comet.state")

describe("comet list icons", function()
  local buffer

  after_each(function()
    state.clear()
    if buffer and vim.api.nvim_buf_is_valid(buffer) then
      vim.api.nvim_buf_delete(buffer, { force = true })
    end
  end)

  it("uses the session fallback for iconless table and string items", function()
    state.init({
      { name = "Plain" },
      "String",
      { name = "Explicit", icon = "X" },
    }, { default_icon = "D" }, { list_h = 3 })
    buffer = vim.api.nvim_create_buf(false, true)
    state.get().list_buf = buffer
    render.list()
    local lines = vim.api.nvim_buf_get_lines(buffer, 0, -1, false)
    assert.are.same({ "  D  Plain", "  D  String", "  X  Explicit" }, lines)
  end)
end)

describe("comet output colors", function()
  after_each(function()
    if state.is_open() then
      require("comet.ui.window").close()
    end
  end)

  it("colors the check and failure icons of Nerd Fonts", function()
    local lines = {
      "  Failed  (exit code 1)",
      "  Done",
      "✗ broken",
      "✓ fine",
    }
    comet.open({
      {
        name = "Print",
        action = function(ctx)
          for _, line in ipairs(lines) do
            ctx:append(line)
          end
        end,
      },
    }, { session_id = "render-spec", insert_mode = false })
    require("comet.action").run_selected()

    local S = state.get()
    local buf_lines = vim.api.nvim_buf_get_lines(S.output_buf, 0, -1, false)
    local marks = vim.api.nvim_buf_get_extmarks(
      S.output_buf,
      S.out_ns,
      0,
      -1,
      { details = true }
    )
    local colors = {}
    for _, mark in ipairs(marks) do
      colors[buf_lines[mark[2] + 1]] = mark[4].line_hl_group
    end
    assert.are.same({
      [lines[1]] = "DiagnosticError",
      [lines[2]] = "DiagnosticOk",
      [lines[3]] = "DiagnosticError",
      [lines[4]] = "DiagnosticOk",
    }, colors)
  end)
end)

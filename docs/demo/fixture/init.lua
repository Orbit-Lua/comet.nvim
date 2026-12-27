-- The demo configuration: a palette of Git tasks and a palette of jobs for the
-- project in the working directory. It uses only the public API of comet.nvim.

---Run one Git command as a job and write its output to the page of `ctx`.
---@param ctx CometCtx
---@param args string[]
local function git(ctx, args)
  ctx:append("$ git " .. table.concat(args, " "))
  local function write(_, lines)
    ctx:write(lines)
  end
  local job = vim.fn.jobstart(vim.list_extend({ "git" }, args), {
    stdout_buffered = true,
    stderr_buffered = true,
    on_stdout = write,
    on_stderr = write,
    on_exit = function(id, code)
      if code == 0 then
        ctx:done(id)
      else
        ctx:error(id)
      end
    end,
  })
  ctx:start_async_task(job)
end

local commands = {
  {
    name = "Status",
    icon = " ",
    desc = "Show the changed files",
    action = function(ctx)
      ctx:clear()
      git(ctx, { "status", "--short" })
    end,
  },
  {
    name = "Stage files",
    icon = " ",
    desc = "Add files to the index",
    action = function(ctx)
      local files = vim.fn.systemlist({
        "git",
        "ls-files",
        "--others",
        "--modified",
        "--exclude-standard",
      })
      ctx:select(files, {
        title = "Stage files",
        multi_select = true,
        on_select = function(marked, child)
          git(child, vim.list_extend({ "add", "--" }, marked))
        end,
      })
    end,
  },
  {
    name = "Log",
    icon = " ",
    desc = "Show the last commits",
    action = function(ctx)
      ctx:clear()
      git(ctx, { "log", "--oneline", "-5" })
    end,
  },
}

vim.api.nvim_create_user_command("Tasks", function()
  require("comet").open(commands, { session_id = "Project Tasks" })
end, { desc = "Open the project tasks" })

---Run a command that needs a terminal. Its output has the echo of each input.
---@param ctx CometCtx
---@param argv string[]
---@return integer job
local function interactive(ctx, argv)
  ctx:clear()
  ctx:append("$ " .. argv[#argv])
  local out = ctx:writer()
  local job = vim.fn.jobstart(argv, {
    pty = true,
    -- Git lays out its menu for this width, which fits the output panel.
    width = 60,
    env = { GIT_CONFIG_PARAMETERS = "'color.ui=never'" },
    on_stdout = function(_, data)
      out(data)
    end,
    on_exit = function(id, code)
      if code == 0 then
        ctx:done(id)
      else
        ctx:error(id)
      end
    end,
  })
  ctx:start_async_task(job)
  return job
end

---Suggest the Git commands that start with the typed text.
---@param request CometCompletionRequest
---@param reply CometCompletionReply
local function complete(request, reply)
  local items = {}
  local names = vim.fn.systemlist({ "git", "--list-cmds=list-mainporcelain" })
  for _, name in ipairs(names) do
    if vim.startswith(name, request.text) then
      items[#items + 1] =
        { label = name, text = name, start = 0, finish = request.cursor }
    end
  end
  reply(items)
end

local jobs = {
  {
    name = "Watch",
    icon = " ",
    desc = "Show the changed files each second",
    action = function(ctx)
      local loop = "while git status --short; do sleep 1; done"
      interactive(ctx, { "sh", "-c", loop })
    end,
  },
  {
    name = "Discard notes",
    icon = " ",
    desc = "Ask, then remove the file",
    action = function(ctx)
      local clean = "git clean --interactive notes.md"
      ctx:terminal(interactive(ctx, { "sh", "-c", clean }))
    end,
  },
  {
    name = "Git",
    icon = " ",
    desc = "Type its arguments",
    action = function(ctx)
      ctx:command({
        title = "Git command",
        complete = complete,
        submit = function(text, child)
          child:clear()
          git(child, vim.split(vim.trim(text), "%s+"))
        end,
      })
    end,
  },
}

vim.api.nvim_create_user_command("Jobs", function()
  require("comet").open(jobs, { session_id = "Project Jobs" })
end, { desc = "Open the project jobs" })

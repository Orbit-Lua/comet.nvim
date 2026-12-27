-- Record the README GIFs from a pushed commit, in a disposable session.
-- Usage: nvim -l docs/demo/record.lua [--out DIR] [--rehearse [--tape NAME]]
-- See README.md in this directory.
local uv = vim.uv
local DEMO = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h")
local REPO = vim.fs.dirname(vim.fs.dirname(DEMO))
local IMAGES = vim.fs.joinpath(REPO, "docs", "images")

-- The font comes from this nixpkgs revision. README.md takes the tools from it too.
local NIXPKGS = "github:NixOS/nixpkgs/9166c1c574e359658c018c4a8a852ded7e553a18"
local NVIM_VERSION = "NVIM v0.12.6"
local FONT = { family = "FiraCode Nerd Font", package = "nerd-fonts.fira-code" }
local ACCOUNT = "demo"
local HOME = "/home/" .. ACCOUNT
local HOST = "demo"
local PROJECT = HOME .. "/project"
local FIXTURE = { "README.md", "notes.md", "todo.md" }
-- The file on screen must not hold the text that a wait or the Story gate seeks.
local FORBIDDEN =
  { "tasks", "output", "git", "stage", "log", "notes.md", "todo.md" }
local PROOF = "git status --short"
local WIDTH, HEIGHT = 1280, 720
local BYTES = 2000000

---@class Comet.DemoTape
---@field name string Tape file name and GIF file name, without the extension.
---@field commands string[] Shell commands of the tape, in order.
---@field seconds number The longest duration of the GIF.
---@field removed? string A fixture file that the story removes.

---@type Comet.DemoTape[]
local TAPES = {
  { name = "demo", commands = { "nvim README.md", PROOF }, seconds = 35 },
  {
    name = "jobs",
    commands = { "nvim README.md" },
    seconds = 35,
    removed = "notes.md",
  },
}
local ENTER = [[Type 'source "$COMET_DEMO_ENTER"']]
local GIF_FILTER = "fps=15,split[a][b];[a]palettegen=max_colors=256:stats_mode=full[p];"
  .. "[b][p]paletteuse=dither=none:diff_mode=rectangle"
local PACK = ".local/share/nvim/site/pack/demo/start/comet.nvim"

-- Each session shell has this prompt and writes one status line for each command.
-- Without HISTFILE unset, the first prompt repeats a command of an earlier shell.
-- luacheck: push ignore 631
local BASHRC = [[
PS1='$ '
unset HISTFILE
PROMPT_COMMAND='s=$?; printf "%s\t%s\n" "$s" "$(HISTTIMEFORMAT= history 1 | sed "s/^ *[0-9]* *//")" >>"$COMET_DEMO_STATUS"'
]]
-- luacheck: pop

-- The hidden setup: the project is a Git repository with one commit.
local SETUP = table.concat({
  "cd " .. PROJECT,
  "git init -q -b main",
  "git add README.md",
  'git -c user.name=demo -c user.email=demo@demo.invalid commit -q -m "docs: start the project"',
}, " && ")

---Stop the run. The caller removes the work directory and publishes nothing.
---@param message string
local function reject(message)
  error({ rejected = message }, 0)
end

---@param path string
---@return string
local function read(path)
  local file = assert(io.open(path, "rb"))
  local text = file:read("*a")
  file:close()
  return text
end

---@param path string
---@param text string
local function write(path, text)
  local file = assert(io.open(path, "wb"))
  file:write(text)
  file:close()
end

---Run one command and return its trimmed output.
---@param argv string[]
---@param opts? {cwd?: string, env?: table<string, string>, check?: boolean}
---@return string output
---@return integer code
local function run(argv, opts)
  opts = opts or {}
  local result =
    vim.system(argv, { cwd = opts.cwd, env = opts.env, text = true }):wait()
  if result.code ~= 0 and opts.check ~= false then
    io.stderr:write(result.stdout or "", result.stderr or "")
    reject(table.concat(argv, " ") .. " failed")
  end

  return vim.trim(result.stdout or ""), result.code
end

---The argv that runs a command inside the session of a work directory.
---@param root string
---@param argv string[]
---@return string[]
local function session_argv(root, argv)
  -- The network namespace has no interface but loopback.
  local enter = {
    "unshare",
    "--map-root-user",
    "--mount",
    "--uts",
    "--net",
    "--pid",
    "--fork",
    "--kill-child",
    "--mount-proc",
    "--",
  }
  -- A copy in the work directory: the transcript then names no path of the maintainer.
  local script = vim.fs.joinpath(root, "record.lua")
  vim.list_extend(
    enter,
    { uv.fs_realpath(vim.v.progpath), "-l", script, "--enter", root, "--" }
  )
  return vim.list_extend(enter, argv)
end

---Run one command inside the session.
---@param root string
---@param argv string[]
---@param check? boolean
---@return string output
---@return integer code
local function session(root, argv, check)
  return run(session_argv(root, argv), { check = check })
end

---The caller's PATH as the session sees it: resolved, and without the hidden home.
---@return string
local function session_path()
  local entries = {}
  for _, entry in ipairs(vim.split(vim.env.PATH or "", ":", { plain = true })) do
    local real = uv.fs_realpath(entry)
    if
      real
      and not vim.startswith(real, "/home/")
      and not vim.list_contains(entries, real)
    then
      entries[#entries + 1] = real
    end
  end

  return table.concat(entries, ":")
end

---Become the session, then run a command in it. This runs in new user, mount, UTS,
---network and PID namespaces: a private /tmp, an empty /home that holds only the
---account `demo`, and the host name `demo`. So no command of the session can read
---or show the maintainer's home, account or host name. Lua has no API for these
---calls; LuaJIT FFI has.
---@param root string
---@param argv string[]
local function enter(root, argv)
  local ffi = require("ffi")
  ffi.cdef([[
    int mount(const char *source, const char *target, const char *type,
              unsigned long flags, const void *data);
    int sethostname(const char *name, size_t length);
    int clearenv(void);
    int setenv(const char *name, const char *value, int overwrite);
    int chdir(const char *path);
    int execvp(const char *file, const char *const argv[]);
  ]])
  local bind = 4096 -- MS_BIND
  local environment = {
    HOME = HOME,
    USER = ACCOUNT,
    LOGNAME = ACCOUNT,
    SHELL = assert(
      uv.fs_realpath(vim.fn.exepath("bash")),
      "bash is not on PATH"
    ),
    PATH = session_path(),
    TERM = vim.env.TERM or "xterm-256color",
    COLORTERM = "truecolor",
    LANG = "C.UTF-8",
    COMET_DEMO_STATUS = vim.fs.joinpath(root, "status"),
  }
  assert(ffi.C.mount("tmpfs", "/tmp", "tmpfs", 0, nil) == 0, "cannot hide /tmp")
  assert(
    ffi.C.mount("tmpfs", "/home", "tmpfs", 0, nil) == 0,
    "cannot hide /home"
  )
  assert(uv.fs_mkdir(HOME, 493))
  assert(
    ffi.C.mount(vim.fs.joinpath(root, "home"), HOME, nil, bind, nil) == 0,
    "cannot bind"
  )
  assert(ffi.C.sethostname(HOST, #HOST) == 0, "cannot set the host name")
  assert(ffi.C.clearenv() == 0)
  for name, value in pairs(environment) do
    assert(ffi.C.setenv(name, value, 1) == 0)
  end

  assert(ffi.C.chdir(HOME) == 0)
  local list = ffi.new("const char *[?]", #argv + 1)
  for index, value in ipairs(argv) do
    list[index - 1] = value
  end

  ffi.C.execvp(argv[1], list)
  error("cannot run " .. argv[1])
end

---Reject a tape that types anything before its hidden line enters the session.
---@param tape Comet.DemoTape
local function check_tape(tape)
  local hidden = false
  local file = tape.name .. ".tape"
  for line in vim.gsplit(read(vim.fs.joinpath(DEMO, file)), "\n") do
    if line == "Hide" or line == "Show" then
      hidden = line == "Hide"
    elseif vim.startswith(line, "Type") then
      if line ~= ENTER or not hidden then
        reject(file .. " must enter the session first, hidden")
      end

      return
    end
  end

  reject(file .. " never enters the session")
end

---The commit to record: a clean worktree whose HEAD is on origin/main.
---@param rehearse boolean
---@return string sha
local function source_commit(rehearse)
  if run({ "git", "-C", REPO, "status", "--porcelain" }) ~= "" then
    reject("The worktree is dirty; commit first")
  end

  local _, code = run(
    { "git", "-C", REPO, "merge-base", "--is-ancestor", "HEAD", "origin/main" },
    { check = false }
  )
  if code ~= 0 and not rehearse then
    reject("HEAD is not on origin/main; push the recorder first")
  end

  return (run({ "git", "-C", REPO, "rev-parse", "HEAD" }))
end

---Write a fontconfig file that knows only the pinned font. Return its path and
---the file of the regular style.
---@param root string
---@return string config
---@return string regular
local function pin_font(root)
  local store = run({
    "nix",
    "build",
    "--no-link",
    "--print-out-paths",
    NIXPKGS .. "#" .. FONT.package,
  })
  local config = vim.fs.joinpath(root, "fonts.conf")
  write(
    config,
    table.concat({
      '<?xml version="1.0"?>',
      '<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">',
      "<fontconfig>",
      "  <dir>" .. store .. "/share/fonts</dir>",
      "  <cachedir>" .. vim.fs.joinpath(root, "fontcache") .. "</cachedir>",
      "</fontconfig>",
      "",
    }, "\n")
  )
  local files = {}
  for _, style in ipairs({ "Regular", "Bold" }) do
    local file = run(
      { "fc-match", "--format", "%{file}", FONT.family .. ":style=" .. style },
      { env = { FONTCONFIG_FILE = config } }
    )
    if not vim.startswith(file, store .. "/") then
      reject(
        ("%s %s resolves to %s, outside the pinned font"):format(
          FONT.family,
          style,
          file
        )
      )
    end

    print(("fc-match %s:style=%s -> %s"):format(FONT.family, style, file))
    files[style] = file
  end

  return config, files.Regular
end

---The code points that a font file holds, as a list of inclusive ranges.
---@param file string
---@return integer[][]
local function charset(file)
  local ranges = {}
  local text = run({ "fc-query", "--format", "%{charset}", file })
  for first, last in text:gmatch("(%x+)%-?(%x*)") do
    local low = tonumber(first, 16)
    ranges[#ranges + 1] = { low, last ~= "" and tonumber(last, 16) or low }
  end
  if #ranges == 0 then
    reject("fc-query lists no charset for " .. file)
  end

  return ranges
end

---Reject a transcript with a character that the font lacks. The font has no
---fallback, so such a character shows as a box that no text gate sees.
---@param text string the cleaned transcript
---@param ranges integer[][]
local function check_glyphs(text, ranges)
  local missing, seen = {}, {}
  -- LuaJIT has no utf8 library. Each match is one encoded character above U+007F.
  for char in text:gmatch("[\194-\244][\128-\191]+") do
    local code = not seen[char] and vim.fn.char2nr(char)
    seen[char] = true
    if code then
      local found = false
      for _, range in ipairs(ranges) do
        if code >= range[1] and code <= range[2] then
          found = true
          break
        end
      end
      if not found then
        missing[#missing + 1] = ("U+%04X"):format(code)
      end
    end
  end
  if #missing > 0 then
    reject("The font lacks " .. table.concat(missing, ", "))
  end
end

---The plugin checkout in the session home.
---@param root string
---@return string
local function checkout(root)
  return vim.fs.joinpath(root, "home", PACK)
end

---Reject a plugin checkout with a change.
---@param root string
---@param moment string
local function require_clean_tree(root, moment)
  local status = run({ "git", "-C", checkout(root), "status", "--porcelain" })
  if status ~= "" then
    reject(("The comet.nvim checkout is dirty %s:\n%s"):format(moment, status))
  end
end

---@param root string
---@return string
local function porcelain(root)
  return (
    session(root, { "git", "-C", PROJECT, "status", "--porcelain" }):gsub(
      "\n+$",
      ""
    )
  )
end

---Reject a project that differs from the fixture. Before the tape, the project
---holds only the fixture files and the repository, with two untracked files.
---After it, only the file that the story removes may be absent.
---@param root string
---@param fixture string
---@param before boolean
---@param removed? string
local function check_project(root, fixture, before, removed)
  local project = vim.fs.joinpath(root, "home", vim.fs.basename(PROJECT))
  if before then
    local names = {}
    for name in vim.fs.dir(project) do
      names[#names + 1] = name
    end
    table.sort(names)
    local expected = vim.list_extend({ ".git" }, FIXTURE)
    table.sort(expected)
    if not vim.deep_equal(names, expected) then
      reject(
        "The project holds other files than the fixture: "
          .. table.concat(names, ", ")
      )
    end
    local status = porcelain(root)
    if status ~= "?? notes.md\n?? todo.md" then
      reject("The project status before the tape differs: " .. status)
    end
  end

  for _, name in ipairs(FIXTURE) do
    local path = vim.fs.joinpath(project, name)
    local same
    if not before and name == removed then
      same = not uv.fs_stat(path)
    else
      same = uv.fs_stat(path)
        and read(path) == read(vim.fs.joinpath(fixture, name))
    end
    if not same then
      reject(
        ("The project gate rejects %s %s the tape"):format(
          name,
          before and "before" or "after"
        )
      )
    end
  end
end

---Create the session home: comet.nvim as a package, the fixture init.lua and
---the fixture project as a Git repository. Return the fixture directory of the
---clone.
---@param root string
---@param sha string
---@return string
local function prepare(root, sha)
  local home = vim.fs.joinpath(root, "home")
  local clone = checkout(root)
  assert(vim.fn.mkdir(vim.fs.dirname(clone), "p") == 1)
  assert(vim.fn.mkdir(vim.fs.joinpath(home, ".config", "nvim"), "p") == 1)
  write(vim.fs.joinpath(home, ".bashrc"), BASHRC)

  -- A local clone hard-links objects, which fails across file systems.
  run({ "git", "clone", "--quiet", "--no-hardlinks", REPO, clone })
  -- The remote holds a path of the maintainer.
  run({ "git", "-C", clone, "remote", "remove", "origin" })
  if run({ "git", "-C", clone, "rev-parse", "HEAD" }) ~= sha then
    reject("The plugin checkout is not at " .. sha)
  end

  local fixture = vim.fs.joinpath(clone, "docs", "demo", "fixture")
  local init = vim.fs.joinpath(home, ".config", "nvim", "init.lua")
  assert(uv.fs_copyfile(vim.fs.joinpath(fixture, "init.lua"), init))
  if read(init) ~= read(vim.fs.joinpath(fixture, "init.lua")) then
    reject("The session init.lua differs from the fixture")
  end

  local project_fixture = vim.fs.joinpath(fixture, "project")
  local shown = read(vim.fs.joinpath(project_fixture, "README.md")):lower()
  for _, text in ipairs(FORBIDDEN) do
    if shown:find(text, 1, true) then
      reject(
        ("fixture/project/README.md holds %q, which a wait seeks"):format(text)
      )
    end
  end
  local project = vim.fs.joinpath(home, vim.fs.basename(PROJECT))
  assert(vim.fn.mkdir(project, "p") == 1)
  for _, name in ipairs(FIXTURE) do
    assert(
      uv.fs_copyfile(
        vim.fs.joinpath(project_fixture, name),
        vim.fs.joinpath(project, name)
      )
    )
  end

  local nvim = session(root, { "bash", "-c", "command -v nvim" }, false)
  if not vim.startswith(nvim, "/nix/store/") then
    reject("nvim must come from /nix/store in the session: " .. nvim)
  end
  local version = session(root, { "nvim", "--version" }):match("^[^\n]*")
  if version ~= NVIM_VERSION then
    reject(("The session has %s, not %s"):format(version, NVIM_VERSION))
  end

  session(root, { "bash", "-c", SETUP })
  return project_fixture
end

---Run one tape in VHS. Return its GIF, reduced to its published form.
---@param root string
---@param tape Comet.DemoTape
---@param fontconfig string
---@return string gif
local function render(root, tape, fontconfig)
  local file = tape.name .. ".tape"
  local frames = vim.fs.joinpath(root, tape.name .. ".vhs.gif")
  local gif = vim.fs.joinpath(root, tape.name .. ".gif")
  local path = vim.fs.joinpath(root, file)
  write(
    path,
    ('Output "%s"\n%s'):format(frames, read(vim.fs.joinpath(DEMO, file)))
  )
  local command = table.concat(
    vim.tbl_map(
      vim.fn.shellescape,
      session_argv(root, { "bash", "-c", "cd " .. PROJECT .. " && exec bash" })
    ),
    " "
  )
  local transcript = vim.fs.joinpath(root, "transcript")
  local script = "script --quiet --flush --append --command %s %s\n"
  write(
    vim.fs.joinpath(root, "enter.sh"),
    script:format(vim.fn.shellescape(command), vim.fn.shellescape(transcript))
  )
  local environment = {
    FONTCONFIG_FILE = fontconfig,
    COMET_DEMO_ENTER = vim.fs.joinpath(root, "enter.sh"),
  }
  run({ "vhs", "--quiet", path }, { cwd = root, env = environment })
  run({
    "ffmpeg",
    "-v",
    "error",
    "-y",
    "-i",
    frames,
    "-filter_complex",
    GIF_FILTER,
    gif,
  })
  return gif
end

---A transcript as text, without terminal controls.
---@param raw string
---@return string
local function clean(raw)
  raw = raw:gsub("\27%][^\7\27]*\7", ""):gsub("\27%][^\7\27]*\27\\", "")
  raw = raw:gsub("\27P[^\27]*\27\\", "")
  raw = raw:gsub("\27%[[0-?]*[ -/]*[@-~]", "")
  return (
    raw:gsub("\27[()][0-9A-Za-z]", ""):gsub("\27[=>78]", ""):gsub("%z", "")
  )
end

---Each maintainer identifier that a cleaned transcript holds.
---@param text string
---@param account string
---@param hostname string
---@return string[]
local function identifiers(text, account, hostname)
  local found = {}
  local lower = text:lower()
  local fixed = {
    "-dirty",
    "/home/" .. account,
    "c:\\users\\" .. account,
    account .. "@",
    "@" .. hostname,
  }
  for _, needle in ipairs(fixed) do
    if lower:find(needle:lower(), 1, true) then
      found[#found + 1] = needle
    end
  end

  for address in text:gmatch("[%w.+-]+@[%w-]+%.[%w.-]*%a%a") do
    if not vim.startswith(address, "git@") then
      found[#found + 1] = address
    end
  end

  return found
end

---Accept only the expected commands, each with status 0.
---@param status string
---@param expected string[]
local function check_statuses(status, expected)
  local ran = {}
  for line in vim.gsplit(status, "\n", { trimempty = true }) do
    local code, command = line:match("^(%d+)\t(.*)$")
    -- The first prompt of a shell writes a line without a command.
    if command ~= "" and command ~= "clear" then
      if code ~= "0" then
        reject(("`%s` ended with status %s"):format(command, code))
      end

      ran[#ran + 1] = command
    end
  end

  if not vim.deep_equal(ran, expected) then
    reject(
      "The recorded commands differ from the tape: " .. table.concat(ran, "; ")
    )
  end
end

---The gate of each story, by tape. It rejects a story that did not happen.
---`text` is the cleaned transcript.
---@type table<string, fun(root: string, text: string)>
local STORIES = {}

---The two files are staged, the palette staged them, and the shell shows them.
function STORIES.demo(root, text)
  local status = porcelain(root)
  if status ~= "A  notes.md\nA  todo.md" then
    reject("The project status after the tape differs: " .. status)
  end
  local commits =
    session(root, { "git", "-C", PROJECT, "rev-list", "--count", "HEAD" })
  if commits ~= "1" then
    reject("The project holds " .. commits .. " commits, not 1")
  end

  for _, line in ipairs({
    "$ git add -- notes.md todo.md",
    "Stage files (2 selected)",
  }) do
    if not text:find(line, 1, true) then
      reject("The transcript lacks " .. line)
    end
  end

  local last
  local from = 1
  while true do
    local start, finish = text:find(PROOF, from, true)
    if not start then
      break
    end
    last, from = finish, finish + 1
  end
  local notes = last and text:find("A  notes.md", last, true)
  if not notes or not text:find("A  todo.md", notes, true) then
    reject("The transcript lacks the staged files after `" .. PROOF .. "`")
  end
end

---Ctrl-C stopped one job, the answer reached the other, and `notes.md` is gone.
function STORIES.jobs(root, text)
  local status = porcelain(root)
  if status ~= "?? todo.md" then
    reject("The project status after the tape differs: " .. status)
  end

  for _, line in ipairs({
    "[Process Terminated by User]",
    "Removing notes.md",
    "$ git status --short",
  }) do
    if not text:find(line, 1, true) then
      reject("The transcript lacks " .. line)
    end
  end
end

---Reject a GIF outside its budget. Return its summary.
---@param path string
---@param tape Comet.DemoTape
---@return string
local function check_budget(path, tape)
  local entries = "stream=width,height:format=duration,size"
  local probe = run({
    "ffprobe",
    "-v",
    "error",
    "-show_entries",
    entries,
    "-of",
    "json",
    path,
  })
  local data = vim.json.decode(probe)
  local width, height = data.streams[1].width, data.streams[1].height
  local bytes = assert(uv.fs_stat(path)).size
  local seconds = tonumber(data.format.duration)
  local summary = ("%s: %dx%d, %d bytes, %.1f s"):format(
    vim.fs.basename(path),
    width,
    height,
    bytes,
    seconds
  )
  if width ~= WIDTH or height ~= HEIGHT then
    reject(("%s; expected %dx%d"):format(summary, WIDTH, HEIGHT))
  end

  if bytes > BYTES or seconds > tape.seconds then
    reject(summary .. "; over its budget")
  end

  return summary
end

---Record one tape in its own session and run the gates. Return the GIF to
---publish.
---@param root string
---@param sha string
---@param tape Comet.DemoTape
---@return string
local function record(root, sha, tape)
  local fontconfig, regular = pin_font(root)
  local fixture = prepare(root, sha)
  require_clean_tree(root, "before the tape")
  check_project(root, fixture, true)
  local gif = render(root, tape, fontconfig)
  require_clean_tree(root, "after the tape")
  check_project(root, fixture, false, tape.removed)
  check_statuses(read(vim.fs.joinpath(root, "status")), tape.commands)
  local text = clean(read(vim.fs.joinpath(root, "transcript")))
  write(vim.fs.joinpath(root, "transcript.txt"), text)
  STORIES[tape.name](root, text)
  -- Neovim prints E1568 when the terminal does not answer a status request.
  -- Only the first frame can show it, so a frame check can miss it.
  if text:find("E1568", 1, true) then
    reject("The transcript holds E1568")
  end
  check_glyphs(text, charset(regular))
  if
    #identifiers(text, uv.os_get_passwd().username, uv.os_gethostname()) > 0
  then
    reject("A maintainer identifier reached the transcript")
  end

  print(check_budget(gif, tape))
  return gif
end

---@param message string
local function usage(message)
  io.stderr:write(
    message,
    "\nusage: nvim -l docs/demo/record.lua [--out DIR] [--rehearse [--tape NAME]]\n"
  )
  os.exit(2)
end

---Copy the files of each tape, without its session home, to `out`/<tape>.
---@param root string
---@param out string
local function copy_out(root, out)
  for tape in vim.fs.dir(root) do
    local from, to = vim.fs.joinpath(root, tape), vim.fs.joinpath(out, tape)
    assert(vim.fn.mkdir(to, "p") == 1)
    for name, kind in vim.fs.dir(from) do
      if kind == "file" then
        local target = vim.fs.joinpath(to, name)
        assert(uv.fs_copyfile(vim.fs.joinpath(from, name), target))
      end
    end
  end
end

local function main()
  local out, only, rehearse = nil, nil, false
  local index = 1
  while arg[index] do
    if
      arg[index] == "--enter"
      and arg[index + 2] == "--"
      and arg[index + 3]
    then
      return enter(arg[index + 1], vim.list_slice(arg, index + 3))
    elseif arg[index] == "--out" and arg[index + 1] then
      out = vim.fs.normalize(vim.fn.fnamemodify(arg[index + 1], ":p"))
      index = index + 1
    elseif arg[index] == "--tape" and arg[index + 1] then
      only = arg[index + 1]
      index = index + 1
    elseif arg[index] == "--rehearse" then
      rehearse = true
    else
      usage("unknown argument: " .. arg[index])
    end

    index = index + 1
  end

  if rehearse and not out then
    usage("--rehearse needs --out")
  end

  local tapes = vim.tbl_filter(function(tape)
    return not only or tape.name == only
  end, TAPES)
  if #tapes == 0 or (only and not rehearse) then
    usage("--tape needs --rehearse and the name of a tape")
  end

  local tools = {
    "git",
    "nix",
    "unshare",
    "script",
    "bash",
    "fc-match",
    "fc-query",
    "vhs",
    "ffmpeg",
    "ffprobe",
  }
  for _, tool in ipairs(tools) do
    if vim.fn.executable(tool) ~= 1 then
      usage(tool .. " is not on PATH")
    end
  end

  -- The session hides /home and /tmp, so the work directory must be elsewhere.
  local root = assert(uv.fs_mkdtemp("/var/tmp/comet-demo-XXXXXX"))
  local ok, result = xpcall(function()
    if not vim.startswith(uv.os_homedir(), "/home/") then
      reject("The home must be under /home")
    end

    vim.iter(tapes):each(check_tape)
    local sha = source_commit(rehearse)
    local gifs = {}
    for _, tape in ipairs(tapes) do
      local work = vim.fs.joinpath(root, tape.name)
      assert(uv.fs_mkdir(work, 448))
      assert(
        uv.fs_copyfile(
          vim.fs.joinpath(DEMO, "record.lua"),
          vim.fs.joinpath(work, "record.lua")
        )
      )
      gifs[#gifs + 1] = record(work, sha, tape)
    end

    if not rehearse then
      assert(vim.fn.mkdir(IMAGES, "p") == 1)
      for _, gif in ipairs(gifs) do
        local target = vim.fs.joinpath(IMAGES, vim.fs.basename(gif))
        assert(uv.fs_copyfile(gif, target))
      end
    end

    return rehearse and ("Rehearsed commit %s; nothing published"):format(sha)
      or ("Recorded from commit %s. Inspect the frames before committing"):format(
        sha
      )
  end, function(failure)
    return type(failure) == "table" and failure.rejected
      or debug.traceback(failure)
  end)
  if out then
    copy_out(root, out)
  end

  vim.fn.delete(root, "rf")
  if not ok then
    io.stderr:write(result, "; nothing published\n")
    os.exit(1)
  end

  print(result)
end

main()

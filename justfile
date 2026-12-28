set shell := ["sh", "-cu"]
set windows-shell := ["cmd.exe", "/d", "/c"]

lua_paths := "lua plugin tests scripts docs/demo"
format_paths := lua_paths + " .luacheckrc"

# Check formatting and lint, then run the specs
all: fmt-check lint test

# Rewrite Lua formatting
fmt:
    stylua {{ format_paths }} --config-path=.stylua.toml

# Check formatting without rewriting
fmt-check:
    stylua --check {{ format_paths }} --config-path=.stylua.toml

# Run Luacheck
lint:
    luacheck {{ lua_paths }}

# Check the files that are not Lua, with tools that Nix pins
[unix]
check-files:
    scripts/check-files.sh

# Write docs/reference/ from the annotations, with tools that Nix pins
[unix]
reference:
    scripts/check-files.sh --reference

# Format the files that are not Lua
[unix]
fmt-files:
    scripts/check-files.sh --fix

# Run every spec
test:
    nvim --headless --clean -i NONE -l tests/run.lua

# Run one spec
test-spec spec:
    nvim --headless --clean -i NONE -l tests/run.lua "{{ spec }}"

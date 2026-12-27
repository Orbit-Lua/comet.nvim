ifeq ($(OS),Windows_NT)
    LUACHECK := luacheck.bat
else
    LUACHECK := luacheck
endif

all: fmt lint test

fmt:
	echo "===> Formatting"
	stylua lua plugin tests docs/demo --config-path=.stylua.toml

lint:
	echo "===> Linting"
	$(LUACHECK) lua plugin tests docs/demo --globals vim

test:
	just test

ifeq ($(OS),Windows_NT)
    LUACHECK := luacheck.bat
else
    LUACHECK := luacheck
endif

all: fmt lint test

fmt:
	echo "===> Formatting"
	just fmt

lint:
	echo "===> Linting"
	$(LUACHECK) lua plugin tests scripts docs/demo

test:
	just test

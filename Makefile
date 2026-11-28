.PHONY: test lint fmt check

test:
	busted

lint:
	luacheck .
	stylua --check .

fmt:
	stylua .

check: lint test

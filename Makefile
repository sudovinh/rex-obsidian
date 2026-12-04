.PHONY: test test-install lint fmt check

test:
	busted

test-install:
	sh spec/install_test.sh

lint:
	luacheck .
	stylua --check .

fmt:
	stylua .

check: lint test test-install

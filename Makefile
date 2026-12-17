EMACS ?= emacs
TREE_SITTER ?= tree-sitter

.PHONY: generate test check byte-compile

generate:
	$(TREE_SITTER) generate --abi 14

byte-compile:
	$(EMACS) -Q --batch -L emacs --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile emacs/cssex-ts-mode.el

test:
	$(TREE_SITTER) test
	$(EMACS) -Q --batch -L emacs -l test/emacs/run-tests.el

check: byte-compile test

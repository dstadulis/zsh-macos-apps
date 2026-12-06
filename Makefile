# SPDX-License-Identifier: MIT

ZSH ?= zsh
# Oh My Zsh exports ZSH=$HOME/.oh-my-zsh (a directory); only honor env ZSH if it is an executable binary.
ifeq ($(origin ZSH),environment)
  ifneq ($(findstring /,$(ZSH)),)
    ZSH_BIN := $(shell if [ -f "$(ZSH)" ] && [ -x "$(ZSH)" ]; then printf '%s' "$(ZSH)"; else printf '%s' zsh; fi)
  else
    ZSH_BIN := $(ZSH)
  endif
else
  ZSH_BIN := $(ZSH)
endif
SCRIPTS := macos-apps.zsh zsh-macos-apps.plugin.zsh init.zsh functions/macos-apps completions/_macos-apps completions/_macos_apps_cmd install.sh uninstall.sh tests/run_tests.zsh

.PHONY: all check lint test zcompile clean bench install uninstall

all: test

lint:
	@for f in $(SCRIPTS); do \
		$(ZSH_BIN) -n "$$f" || exit 1; \
	done
	test -x install.sh && test -x uninstall.sh && test -x tests/run_tests.zsh

test: lint
	$(ZSH_BIN) -f ./tests/run_tests.zsh

zcompile:
	@ZSH_MACOS_APPS_FORCE_OS=1 ZSH_MACOS_APPS_ENABLE_DEFAULT=0 ZSH_MACOS_APPS_MAP_INSTALLED=0 \
		$(ZSH_BIN) -fc 'source ./macos-apps.zsh && macos-apps compile'

clean:
	rm -f -- *.zwc *.zwc.old functions/*.zwc functions/*.zwc.old completions/*.zwc completions/*.zwc.old .zcompdump*

bench:
	@$(ZSH_BIN) -fc '\
		emulate -L zsh; \
		if [[ "$${OSTYPE:-}" != darwin* ]]; then \
			print -r -- "bench: skipping live macOS app scan on non-Darwin host ($${OSTYPE:-unknown})"; \
			exit 0; \
		fi; \
		zmodload zsh/datetime; \
		t0=$$EPOCHREALTIME; \
		ZSH_MACOS_APPS_MAP_INSTALLED=1 source ./zsh-macos-apps.plugin.zsh; \
		t1=$$EPOCHREALTIME; \
		printf "Cold load (default + installed): %.2f ms (%d default, %d installed, %d commands)\n" \
			$$(( (t1 - t0) * 1000.0 )) $${#MACOS_DEFAULT_APPS} $${#MACOS_INSTALLED_APPS} $${#MACOS_APPS}'

check: test bench

install:
	./install.sh

uninstall:
	./uninstall.sh

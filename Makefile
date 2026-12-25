# SPDX-License-Identifier: Apache-2.0
# Course developer targets. All tools run in containers: install nothing on the host.
# `mira` is a download into the gitignored .dev/, not an install.

DOCKER      ?= docker --context colima
# Where labs run; the node image must be there.
LAB_CONTEXT ?= colima-mira-storage
LAB_DOCKER  ?= docker --context $(LAB_CONTEXT)
# core's home for validate and verify. Not MIRA_LAB_HOME on purpose: the real ~/.mira-lab is never used.
LAB_HOME    ?= $(CURDIR)/.dev/home

VERSION      := $(shell awk '$$1 == "version:" {print $$2}' course.yaml)
IMAGE        := ghcr.io/mirastacklabs-ai/mira-storage-node
MIRA_VERSION := 0.3.0
MIRA         := .dev/mira
MIRA_OS      := $(shell uname -s | tr '[:upper:]' '[:lower:]')
MIRA_ARCH    := $(patsubst x86_64,amd64,$(patsubst aarch64,arm64,$(shell uname -m)))
MIRA_TGZ     := mira_$(MIRA_VERSION)_$(MIRA_OS)_$(MIRA_ARCH).tar.gz
MIRA_URL     := https://github.com/mirastacklabs-ai/mira-lab-core/releases/download/v$(MIRA_VERSION)

# Images are pinned by digest: update tag and digest together.
MDLINT_IMAGE     ?= davidanson/markdownlint-cli2:v0.24.2@sha256:c768e94d8bb161c449bde28f60656929ca1f02c3010a405f65c9cac71563a889
SHELLCHECK_IMAGE ?= koalaman/shellcheck:v0.10.0@sha256:2097951f02e735b613f4a34de20c40f937a6c8f18ecb170612c88c34517221fb
YAMLLINT_IMAGE   ?= cytopia/yamllint:latest@sha256:3e9eb827ab2b12a5ea5f49d4257bb3aca94bba9f1ba427c8bc7f2456385a5204
TAR_IMAGE        ?= debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979
JQ_IMAGE         ?= ghcr.io/jqlang/jq:1.7.1@sha256:096b83865ad59b5b02841f103f83f45c51318394331bf1995e187ea3be937432

UID_GID := $(shell id -u):$(shell id -g)
RUN      = $(DOCKER) run --rm --user $(UID_GID) -v "$(CURDIR)":/w -w /w

# m8 carries copies of these (lab:file under files/).
M8 := labs/m8-troubleshooting/files
SYNC_M8 := m4-deleted-open-file:src/m4-svc.c m4-deleted-open-file:m4-rotate m5-slow-io:check-await.sh

.DEFAULT_GOAL := help
.PHONY: help lint lint-md lint-sh lint-yaml version-check contract-check sync-m8 sync-m8-check sync-rules sync-rules-check validate dev-mira \
        image image-smoke course.tar.gz verify leak-check leak-sweep tutor-smoke panel-smoke clean

SMOKE = MIRA="$(MIRA)" LAB_CONTEXT=$(LAB_CONTEXT) LAB_DOCKER="$(LAB_DOCKER)" JQ="$(DOCKER) run --rm -i $(JQ_IMAGE)"

tutor-smoke: dev-mira ## Drive `mira mcp` against the running lab (no model, no API key)
	$(SMOKE) sh scripts/tutor-smoke.sh

panel-smoke: dev-mira ## Check `mira lab panel` (port 13111) against the running lab
	$(SMOKE) sh scripts/panel-smoke.sh

help: ## Show this help
	@awk 'BEGIN{FS=":.*## "} /^[a-zA-Z0-9_.-]+:.*## /{printf "  \033[36m%-15s\033[0m %s\n",$$1,$$2}' $(MAKEFILE_LIST)

lint: lint-md lint-sh lint-yaml version-check contract-check sync-m8-check sync-rules-check validate ## All checks

lint-md: ## Lint Markdown
	$(RUN) $(MDLINT_IMAGE) "**/*.md"

SH_FILES := images/node/mira-storage.sh images/node/mira-storage images/node/mira-storage-init images/node/smoke.sh \
  $(wildcard scripts/*.sh)

lint-sh: ## shellcheck the image and host scripts, *.sh and sh-shebang scripts under labs/*/files
	@files="$$(for f in labs/*/files/*; do [ -f "$$f" ] || continue; \
	  case "$$f" in (*.sh) echo "$$f" ;; (*) if head -n1 "$$f" | grep -q '^#!.*sh'; then echo "$$f"; fi ;; esac; done)"; \
	echo "lint-sh:" $(SH_FILES) $$files; $(RUN) $(SHELLCHECK_IMAGE) -s sh $(SH_FILES) $$files

lint-yaml: ## Lint YAML
	$(RUN) $(YAMLLINT_IMAGE) --strict course.yaml $(wildcard labs/*/*.yaml labs/*/*.clab.yml .github/workflows/*.yml)

version-check: ## course.yaml version == every topology image tag (== TAG without "v" when TAG is set)
	@test -n "$(VERSION)" || { echo "FAIL: no version in course.yaml"; exit 1; }
	@rc=0; for f in labs/*/*.clab.yml; do \
	  tags="$$(sed -n 's|^ *image: *$(IMAGE):||p' "$$f")"; \
	  [ -n "$$tags" ] || { echo "FAIL: $$f does not use $(IMAGE):<version>"; rc=1; continue; }; \
	  for t in $$tags; do [ "$$t" = "$(VERSION)" ] || { echo "FAIL: $$f image tag $$t != $(VERSION)"; rc=1; }; done; \
	done; \
	if [ -n "$${TAG:-}" ] && [ "$${TAG#v}" != "$(VERSION)" ]; then echo "FAIL: tag $$TAG != version $(VERSION)"; rc=1; fi; \
	exit $$rc

# device creation outside the helper, and calls that act on the whole VM
BANNED := losetup +(-f|--find)|dmsetup +create|mdadm +(--create|-C )|drop_caches|sysctl +-w|> *\/proc\/sys|(^|[;&|{]) *sync *($$|[;&|\#}])

contract-check: ## per lab: telemetry, defaults.kind, task sections, tutor commands, no banned commands
	@rc=0; for d in labs/*/; do d=$${d%/}; \
	  grep -qE '^telemetry: false$$' $$d/lab.yaml || { echo "FAIL: $$d/lab.yaml needs 'telemetry: false'"; rc=1; }; \
	  awk '/^  [a-z]/ {d = ($$1 == "defaults:")} d && /^    kind: linux$$/ {ok=1} END {exit !ok}' $$d/*.clab.yml \
	    || { echo "FAIL: $$d topology needs topology.defaults.kind: linux"; rc=1; }; \
	  n=$$(grep -cE '^  - id: t[0-9]+$$' $$d/lab.yaml); \
	  want=$$(awk -v n="$$n" 'BEGIN {for (i = 1; i <= n; i++) printf "%d:", i}'); \
	  got=$$(sed -n 's/^## Task \([0-9]*\):.*/\1/p' $$d/README.md | tr '\n' ':'); \
	  [ "$$got" = "$$want" ] || { echo "FAIL: $$d/README.md needs '## Task 1..$$n:' in order, has '$$got'"; rc=1; }; \
	  grep -qx '## Tutor commands' $$d/teacher.md || { echo "FAIL: $$d/teacher.md needs '## Tutor commands'"; rc=1; }; \
	  if grep -nE '$(BANNED)' $$d/lab.yaml $$(find $$d/files -type f); then echo "FAIL: $$d uses a banned command"; rc=1; fi; \
	done; \
	[ $$(wc -c < teacher/instructions.md) -le 49152 ] || { echo "FAIL: teacher/instructions.md is over 48 KiB"; rc=1; }; \
	exit $$rc

sync-m8: ## Copy the m2, m3, m5 files into m8
	@for p in $(SYNC_M8); do src=labs/$${p%%:*}/files/$${p#*:}; dst=$(M8)/$${p#*:}; \
	  mkdir -p "$$(dirname "$$dst")" && cp "$$src" "$$dst" && echo "$$src -> $$dst" || exit 1; done

sync-m8-check: ## Fail if m8's copies drifted (skips source labs that are not there yet)
	@[ -d labs/m8-troubleshooting ] || exit 0; rc=0; for p in $(SYNC_M8); do \
	  [ -d labs/$${p%%:*} ] || continue; \
	  cmp labs/$${p%%:*}/files/$${p#*:} $(M8)/$${p#*:} || { echo "FAIL: $(M8)/$${p#*:} drifted: make sync-m8"; rc=1; }; \
	done; exit $$rc

# teacher/session-rules.md goes at the top of every labs/*/teacher.md, between these lines.
RULES := teacher/session-rules.md

# Sets $$new to what lab file $$f should hold, for each file, then runs $(1). No temporary files.
define each_teacher
@rc=0; for f in labs/*/teacher.md; do \
  body="$$(awk '$$0 == "<!-- session-rules:begin -->" {skip = 1; next} \
      skip {if ($$0 == "<!-- session-rules:end -->") {skip = 0; blank = 1}; next} \
      blank {blank = 0; if ($$0 == "") next} \
      {print} END {exit skip}' "$$f")" || { echo "FAIL: $$f has no session-rules:end line"; exit 1; }; \
  new="$$(echo '<!-- session-rules:begin -->'; cat $(RULES); printf '<!-- session-rules:end -->\n\n%s' "$$body")"; \
  $(1); \
done; exit $$rc
endef

sync-rules: ## Put teacher/session-rules.md at the top of every labs/*/teacher.md
	$(call each_teacher,printf '%s\n' "$$new" | cmp -s - "$$f" || { printf '%s\n' "$$new" > "$$f" && echo "$(RULES) -> $$f"; })

sync-rules-check: ## Fail if a teacher.md lacks the session rules or drifted from them
	@[ $$(wc -c < $(RULES)) -lt 2000 ] || { echo "FAIL: $(RULES) must stay under 2000 characters"; exit 1; }
	$(call each_teacher,printf '%s\n' "$$new" | cmp -s - "$$f" || { echo "FAIL: $$f drifted from $(RULES): make sync-rules"; rc=1; })

validate: dev-mira ## core's own validation of every lab
	MIRA_LAB_HOME="$(LAB_HOME)/validate" MIRA_DOCKER_CONTEXT=$(LAB_CONTEXT) $(MIRA) --context $(LAB_CONTEXT) course add ./

dev-mira: $(MIRA) ## Download mira into .dev/ (checksum verified)

$(MIRA):
	mkdir -p .dev/dl
	cd .dev/dl && curl -fsSL -o $(MIRA_TGZ) $(MIRA_URL)/$(MIRA_TGZ) \
	  && curl -fsSL -o checksums.txt $(MIRA_URL)/checksums.txt \
	  && grep ' $(MIRA_TGZ)$$' checksums.txt | shasum -a 256 -c - \
	  && tar -xzf $(MIRA_TGZ) mira && mv mira ../mira

image: ## Build the node image and put it where labs run (controller only)
	$(DOCKER) build -t $(IMAGE):$(VERSION) images/node
	@if [ "$(DOCKER)" != "$(LAB_DOCKER)" ]; then echo "load into: $(LAB_DOCKER)"; \
	  $(DOCKER) save $(IMAGE):$(VERSION) | $(LAB_DOCKER) load; fi

image-smoke: ## Smoke test the node image where labs run (loop, dm, ext4, fio, teardown)
	$(LAB_DOCKER) run --rm --privileged -v "$(CURDIR)/images/node/smoke.sh":/smoke.sh:ro $(IMAGE):$(VERSION) sh /smoke.sh

LEAK = LAB_DOCKER="$(LAB_DOCKER)" IMAGE=$(IMAGE):$(VERSION) sh scripts/leak-check.sh

leak-check: ## Fail if a lab node that is gone left a loop, dm or md device (STRICT=1: no node may have any)
	STRICT=$(STRICT) $(LEAK)

leak-sweep: ## Remove the devices of lab nodes that are gone, then leak-check
	STRICT=$(STRICT) $(LEAK) sweep

clean: ## Remove the packaged course and smoke logs, by name (the rest of .dev/ stays)
	rm -f course.tar.gz course.tar.gz.sha256 .dev/mcp.out .dev/mcp.err .dev/panel.log

course.tar.gz: ## Package the course
	$(RUN) -e SOURCE_DATE_EPOCH=$(shell git log -1 --format=%ct) $(TAR_IMAGE) sh -c \
	  'tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@$$SOURCE_DATE_EPOCH --exclude=.DS_Store -czf course.tar.gz course.yaml labs $(wildcard teacher) LICENSE README.md'

verify: dev-mira ## Replay every lab (start, check, solution, check, destroy)
	MIRA_LAB_HOME="$(LAB_HOME)" MIRA_DOCKER_CONTEXT=$(LAB_CONTEXT) $(MIRA) --context $(LAB_CONTEXT) course add ./
	MIRA_LAB_HOME="$(LAB_HOME)" MIRA_DOCKER_CONTEXT=$(LAB_CONTEXT) $(MIRA) --context $(LAB_CONTEXT) lab verify --all --course storage --verbose
	$(MAKE) leak-check STRICT=1

# Dockerized sandbox for manually testing the Couchbase agent skills with the
# real Claude Code CLI. Usage: make <target>
COMPOSE := docker compose

.PHONY: help build sandbox sandbox-remote sandbox-setup sandbox-setup-remote sandbox-setup-cold sandbox-plugin smoke scenarios smoke-plugin clean ensure-env

help:
	@echo "Targets:"
	@echo "  build           Build the sandbox image"
	@echo "  sandbox         Fresh interactive Claude Code REPL on a local cluster (MCP pre-wired)"
	@echo "  sandbox-remote  Fresh interactive REPL against a remote cluster from .env (MCP pre-wired)"
	@echo "  sandbox-setup        REPL on a local cluster with NO MCP pre-wired — test couchbase-mcp-setup"
	@echo "  sandbox-setup-remote REPL with NO MCP pre-wired against Capella — test the Capella setup path"
	@echo "  sandbox-setup-cold   Like sandbox-setup but NO CB_* in the env either — a true first-time setup"
	@echo "  smoke           Automated one-per-skill gate (headless) — fast, keep green"
	@echo "  scenarios       Automated broader curated suite (headless) — smoke + more cases"
	@echo "  sandbox-plugin  REPL with the Claude Code plugin installed from this checkout (local cluster)"
	@echo "  smoke-plugin    Smoke gate through the Claude Code plugin from this checkout (headless)"
	@echo "  clean           Tear down containers + the local cluster volume"

ensure-env:
	@test -f .env || { \
	  echo "Missing testing/sandbox/.env. Create it:"; \
	  echo "    cp .env.example .env   # then paste your CLAUDE_CODE_OAUTH_TOKEN"; \
	  exit 1; }

build: ensure-env
	$(COMPOSE) build runner

# Which cluster you hit is decided by the TARGET, never your shell. Local targets
# fix the cluster to the bundled container (the entrypoint overrides any CB_*);
# remote targets read CB_* from .env. HARNESS_MODE / CB_PROFILE are injected per-run
# via `run -e` so a stray exported var can't change the run.
sandbox: ensure-env
	$(COMPOSE) --profile local run --rm \
	  -e HARNESS_MODE=sandbox -e CB_PROFILE=local \
	  runner

sandbox-remote: ensure-env
	$(COMPOSE) run --rm \
	  -e HARNESS_MODE=sandbox -e CB_PROFILE=remote \
	  runner

# Setup-flow targets: identical to the sandbox targets except HARNESS_PREWIRE_MCP=0,
# so the REPL starts with NO MCP server connected — the state couchbase-mcp-setup
# expects to drive itself. Local target still provisions the bundled cluster (so the
# skill has a real backend at couchbase://couchbase); remote target leaves the
# connection to the skill (set CB_* in .env to verify against real Capella, or leave
# them blank to exercise the cold "gather details" path).
sandbox-setup: ensure-env
	$(COMPOSE) --profile local run --rm \
	  -e HARNESS_MODE=sandbox -e CB_PROFILE=local -e HARNESS_PREWIRE_MCP=0 \
	  runner

sandbox-setup-remote: ensure-env
	$(COMPOSE) run --rm \
	  -e HARNESS_MODE=sandbox -e CB_PROFILE=remote -e HARNESS_PREWIRE_MCP=0 \
	  runner

# True first-time setup: provisions the bundled local cluster, then strips ALL CB_*
# from the session env (HARNESS_SEED_CB_ENV=0) before launching the REPL — so the
# agent sees no connection string, creds, or MCP server at all and must drive the
# whole couchbase-mcp-setup flow from scratch. (Cold Capella: use sandbox-setup-remote
# with a blank .env.)
sandbox-setup-cold: ensure-env
	$(COMPOSE) --profile local run --rm \
	  -e HARNESS_MODE=sandbox -e CB_PROFILE=local \
	  -e HARNESS_PREWIRE_MCP=0 -e HARNESS_SEED_CB_ENV=0 \
	  runner

# Automated tests: headless `claude -p` across the curated eval cases, scoring
# each skill's auto-trigger + MCP tool calls + answer. Both targets run in two
# phases, each putting the skill in its meaningful environment (mirrors `sandbox`
# vs `sandbox-setup`): the query/modeling skills run with MCP pre-wired so they
# hit the live cluster; couchbase-mcp-setup runs with NO MCP pre-wired so it
# actually drives the setup flow. Exit non-zero if any case fails.
#
#   smoke      — the one-per-skill gate (`"smoke": true`). Fast; keep it green.
#   scenarios  — the broader curated set (smoke + `"scenario": true`). Run while
#                iterating on a skill. (smoke ⊆ scenarios ⊆ all cases.)
#
# TEST_SELECT is the knob both share; `smoke`/`scenarios` just preset it.
TEST_SELECT ?= smoke

smoke: TEST_SELECT = smoke
scenarios: TEST_SELECT = scenarios

smoke scenarios: ensure-env
	@rc=0; \
	echo "── $(TEST_SELECT) 1/2: query + modeling skills (MCP pre-wired) ──"; \
	$(COMPOSE) --profile local run --rm \
	  -e HARNESS_MODE=test -e CB_PROFILE=local -e HARNESS_TEST_SELECT=$(TEST_SELECT) \
	  -e HARNESS_TEST_ARGS="--skip-skill couchbase-mcp-setup" \
	  runner || rc=1; \
	echo "── $(TEST_SELECT) 2/2: couchbase-mcp-setup (no MCP pre-wired — setup flow) ──"; \
	$(COMPOSE) --profile local run --rm \
	  -e HARNESS_MODE=test -e CB_PROFILE=local -e HARNESS_PREWIRE_MCP=0 -e HARNESS_TEST_SELECT=$(TEST_SELECT) \
	  -e HARNESS_TEST_ARGS="--skill couchbase-mcp-setup" \
	  runner || rc=1; \
	exit $$rc

# Claude Code plugin targets: install the plugin from this checkout (/work as a
# directory marketplace) instead of copying skills + pre-wiring mcp.json. This
# exercises what a Claude Code user actually gets: plugins/couchbase/.claude-plugin/plugin.json, its
# userConfig settings (filled in by the entrypoint from the local cluster's creds)
# and the locked `uv run --frozen` MCP server. Run smoke-plugin before releasing any
# change to the plugin manifest, plugins/couchbase/pyproject.toml or uv.lock.
#
# smoke-plugin skips couchbase-mcp-setup: the plugin always provides a connected
# server, so the setup skill's "nothing configured yet" cases don't apply.
sandbox-plugin: ensure-env
	$(COMPOSE) --profile local run --rm \
	  -e HARNESS_MODE=sandbox -e CB_PROFILE=local -e SKILL_INSTALL_MODE=plugin \
	  runner

smoke-plugin: ensure-env
	$(COMPOSE) --profile local run --rm \
	  -e HARNESS_MODE=test -e CB_PROFILE=local -e SKILL_INSTALL_MODE=plugin \
	  -e HARNESS_TEST_SELECT=smoke -e HARNESS_TEST_ARGS="--skip-skill couchbase-mcp-setup" \
	  runner

clean:
	-$(COMPOSE) --profile local down -v --remove-orphans

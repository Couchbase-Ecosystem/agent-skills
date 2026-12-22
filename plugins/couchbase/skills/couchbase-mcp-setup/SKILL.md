---
name: couchbase-mcp-setup
description: >-
  Guide a user through configuring the Couchbase MCP server in their coding
  agent. Use this skill when the Couchbase MCP server is installed but its
  connection fails or the CB_* environment variables aren't set, or when the
  user asks to connect to Couchbase or Capella and doesn't yet have a connection
  string and credentials configured. Does NOT tune your application's SDK
  connection or run data queries (use couchbase-natural-language-querying).
license: Apache-2.0
---

# Couchbase MCP Server Setup

This skill connects the [Couchbase MCP server](https://github.com/couchbase/mcp-server-couchbase) to a live cluster so the other Couchbase skills and tools can actually query and inspect data. It runs *before* the connection works, so it's driven by editing the client's MCP config file (or running its CLI where one exists), ending with a verification that calls a Couchbase MCP tool.

> **It works with any MCP-compatible client.** The Couchbase MCP server is a standard MCP server, so it runs in any client that speaks MCP — Claude Code, Codex, Cursor, Windsurf, Claude Desktop, VS Code, JetBrains, Factory, and others. The per-client examples below are worked patterns, **not** a list of the only clients that work; every client registers the server the same way (a `command`/`args`/`env` entry), differing only in *where* that entry lives and minor syntax. Help with whichever client the user names, even if it isn't the one this skill is running in.

**The server needs three required values:**

| Value | Env var | Example |
|-------|---------|---------|
| Connection string | `CB_CONNECTION_STRING` | `couchbases://cb.abc.cloud.couchbase.com` (Capella) · `couchbase://localhost` (local) |
| Username | `CB_USERNAME` | a **database** user — on Capella this is the **Cluster Access Name** (not the UI login) |
| Password | `CB_PASSWORD` | the database user's password |

Optional: `CB_MCP_READ_ONLY_MODE` (default `true`), `CB_MCP_DISABLED_TOOLS` / `CB_MCP_CONFIRMATION_REQUIRED_TOOLS` (fine-grained tool safety), `CB_MCP_TRANSPORT` (default `stdio`).

> **One server instance connects to one cluster**, fixed at startup (all of that cluster's buckets are reachable through the tools). There is no tool to switch clusters at runtime — to use a different cluster, update `CB_CONNECTION_STRING` and credentials and restart the client (see Step 5).

Work through the steps in order. Be imperative and never print secret values back to the user.

## Step 0 — Detect the environment

Determine two things before configuring anything:

1. **Which harness** is the user in — Claude Code (most common), Codex, Cursor, Windsurf, Claude Desktop, VS Code, JetBrains, or any other MCP-compatible client? Hints: `env | grep '^CODEX_'` (non-empty → Codex); in Claude Code, `claude mcp list` works. A client not named here still works — see [`references/client-setup.md`](references/client-setup.md) for its config-file location and any per-client quirks.
2. **How they installed** — via the Couchbase **plugin** or **manually** (no server registered yet). The plugin already defines the `couchbase` server and pins the safety defaults, but where it gets the credentials depends on the harness:
   - **Claude Code plugin:** from the plugin's **settings dialog** (shown on install/enable; reopen with `/plugin configure couchbase@<marketplace>`, e.g. `couchbase@couchbase-plugins`). The password is stored in the system keychain. It does **not** read `CB_*` from your shell. The server runs from the plugin's locked environment (`uv run --frozen` against its bundled `uv.lock`), which needs `uv` and Python 3.11–3.14 installed.
   - **Codex / Cursor / Copilot CLI plugin:** the bundled `mcp.json` launches the server with `uvx` and passes through `CB_CONNECTION_STRING`/`CB_USERNAME`/`CB_PASSWORD` from whatever environment the client launches it in.

   Either way, a `local`-scoped `claude mcp add` (Step 5) overrides the plugin's definition.

## Step 1 — Check existing configuration (never reveal secrets)

Find which `CB_*` values are already set — they live either in your shell environment or in the client's MCP config file, depending on how the server was registered:

- **Claude Code plugin settings:** ask the user to open `/plugin configure couchbase@<marketplace>` and confirm the connection string and username are filled in (never ask them to read the password back).
- **Shell environment** (Codex / Cursor / Copilot CLI bundled-template route, where the server inherits exported `CB_*`): `env | grep '^CB_' | sed 's/=.*/=<set>/'`.
- **Client MCP config file**: inspect it and mask values — `claude mcp list` then `claude mcp get couchbase` (Claude Code), the `[mcp_servers.couchbase]` block in `~/.codex/config.toml` (Codex), or the `mcpServers.couchbase` entry in the client's MCP settings JSON (Cursor / Windsurf / Claude Desktop / JetBrains; VS Code uses a top-level `servers` key instead — see [`references/client-setup.md`](references/client-setup.md)).

**If a `couchbase` server is already registered** (from a previous attempt or the plugin), deal with it before adding another — two registrations can conflict silently, with the wrong one answering tool calls:

- It already works → verify a tool call and skip to **Step 6**; you're done.
- It's stale or misconfigured → remove it before re-adding in Step 5 — `claude mcp remove couchbase` (Claude Code), or delete the `couchbase` entry from the client's MCP config. In Claude Code a `--scope local` add outranks a same-named plugin / `user` / `project` server (precedence in Step 5), but a duplicate at the *same* scope — or the server registered in two different places — still causes confusion, so clear the old one first.

If all three values are present and a tool call already works, skip to **Step 6** to verify. Otherwise continue.

## Step 2 — Choose where Couchbase lives

Ask the user which applies; each path produces the three values above:

- **A) Capella** (managed cloud) → follow [`references/capella-setup.md`](references/capella-setup.md)
- **B) Local Couchbase Server** (Docker / dev machine) → follow [`references/local-setup.md`](references/local-setup.md)
- **C) Self-managed / remote cluster** → the user already has a connection string and a database user; continue with those.

## Step 3 — Get your connection details

Use the reference for the chosen deployment to collect `CB_CONNECTION_STRING`, `CB_USERNAME`, and `CB_PASSWORD`.

**Connection-string scheme matters:**
- `couchbase://…` — non-TLS, for local/self-managed dev clusters.
- `couchbases://…` — **TLS, required for Capella**. Plain `couchbase://` is rejected by Capella.

## Step 4 — Decide the access level (default: read-only)

**Ask the user before generating any config:** should the agent have **read-only** access (the safe default) or **read-write** access? Default to read-only unless they explicitly ask for write.

- `CB_MCP_READ_ONLY_MODE=true` blocks all writes — KV mutations and data-modifying SQL++ (write tools are not even loaded). **Keep it `true`** for exploration and for safety — most skills only read. The plugin defaults it to `true` (the **Read-only mode** toggle in the Claude Code plugin's settings; the bundled `mcp.json` for Codex / Cursor / Copilot CLI), but the server's *own* default is `false` on `1.0+`, so on the `claude mcp add` / direct-config routes **set it explicitly** rather than relying on the default.
- For a stronger guarantee, have the user create a **least-privilege credential** with only **Read** access scoped to the bucket(s)/scope(s) you want readable, instead of reusing an admin account — on Capella this is a **Basic Cluster Access credential** (available on all tiers; role-based fine-grained privileges like `data_reader` / `query_select` are an Advanced, **paid-plan** option). See the reference for the chosen deployment.
- Set `CB_MCP_READ_ONLY_MODE=false` only when the user explicitly chose read-write access above — and confirm once more before generating it. `CB_MCP_READ_ONLY_MODE` is the **single write switch** — this one variable governs both KV and query writes.
- **Fine-grained tool control (optional):** `CB_MCP_DISABLED_TOOLS` takes a comma-separated list of tool names (or a file path) to drop specific tools; `CB_MCP_CONFIRMATION_REQUIRED_TOOLS` makes the listed tools require explicit confirmation before they run (client-dependent). Note: disabling tools is **not** a security boundary — the database user's RBAC permissions are the authoritative control.

## Step 5 — Write the credentials into your client

In **any** harness you have the same two-way choice: **apply the config for the user** (run their CLI or edit their MCP config file directly), or hand them the **command/config block to apply themselves** — which keeps their credentials out of the chat. Default to doing it for them; offer the self-apply path to anyone who'd rather not share secrets in the conversation. Claude Code below is the worked example.

**Claude Code with the Couchbase plugin (recommended):** have the user run `/plugin configure couchbase@<marketplace>` (e.g. `couchbase@couchbase-plugins`) and fill in the connection string, username, password, and the **Read-only mode** toggle (from Step 4), then `/reload-plugins`. The user types the values into the dialog themselves, so nothing passes through the chat; the password goes to the system keychain and the values are injected only into the server process. This is the only route on which the plugin's bundled server picks up credentials — it does not read `CB_*` from the shell.

**Claude Code without the plugin (or to override it):** use `claude mcp add --scope local`. It stores the credentials in `~/.claude.json` (outside your repo), injected only into the server process and never exported to your shell — so they can't leak into other shells, tools, or projects — and it outranks the plugin's bundled definition (precedence: `local` > `project` > `user` > plugin), so it works whether or not the plugin is installed.

**What each `--scope` means** — choose deliberately; the wrong one can leak secrets:

- **`local`** *(recommended, the CLI default)* — this project only, stored in `~/.claude.json` (outside your repo) and never exported to your shell. Highest precedence.
- **`user`** — shared across *all* your Claude Code projects (also in `~/.claude.json`). Use only when you want this cluster available everywhere.
- **`project`** — written to a `.mcp.json` that is **committed to the repo**. Avoid it: this puts credentials into version control where they get shared and leak.

Present both ways every time and let the user choose:

- **Paste your credentials and I'll configure it** *(simplest - requires pasting secrets in chat)*: the user gives you the connection string, username, and password, and you run the command for them. Fastest path, nothing for them to copy. (The values are entered in the chat, so briefly communicate the risk for those who'd rather keep secrets out of the transcript and steer them to the next option. Never repeat the password back in your replies.)
- **I'll run the command myself**: hand the user the ready-to-fill command below to paste into their **own terminal** (or via the `!` prefix). Their password stays local and never appears in the conversation.

```bash
claude mcp add couchbase --scope local \
  -e CB_CONNECTION_STRING="…" -e CB_USERNAME="…" \
  -e CB_PASSWORD="…" \
  -e CB_MCP_READ_ONLY_MODE="true" \
  -- uvx --from "couchbase-mcp-server==1.1.0" couchbase-mcp-server
```

Pass `CB_MCP_READ_ONLY_MODE` **explicitly** (as above) on this and the other direct-config routes — don't rely on the server default (`true` on current releases), so the access level is visible in the config and survives a default change. To enable writes, pass `-e CB_MCP_READ_ONLY_MODE="false"`.

**Codex / Cursor / Copilot CLI plugin — shell env vars (`direnv`):** those plugins' bundled `mcp.json` inherits `CB_CONNECTION_STRING` / `CB_USERNAME` / `CB_PASSWORD` from the environment the client is launched in — scope them to the project via a git-ignored `.envrc`, not a global `~/.zshrc`, and fully restart the client to pick them up. (This does not apply to the Claude Code plugin, which uses its settings dialog.)

**Other clients** — same two-way choice: **write the block into their config file for them**, or hand them the block to paste. Full blocks (+ Docker/source/Streamable-HTTP launch alternatives and cluster switching) are in [`references/client-setup.md`](references/client-setup.md):

- **Codex:** the `[mcp_servers.couchbase]` block (with `[mcp_servers.couchbase.env]`) in `~/.codex/config.toml`.
- **Cursor / Windsurf / Claude Desktop / JetBrains:** the `mcpServers.couchbase` JSON block in that client's MCP settings.
- **VS Code:** the same JSON block but under the top-level **`servers`** key (not `mcpServers`), in `.vscode/mcp.json` (workspace) or the user config. The **Couchbase VS Code Extension** (v3.0.0+) also bundles the server and can start it on cluster connect.
- **Any other MCP client:** drop the same `command`/`args`/`env` entry into that client's MCP config.

**Safety vars:** set `CB_MCP_READ_ONLY_MODE`, `CB_MCP_DISABLED_TOOLS`, and `CB_MCP_CONFIRMATION_REQUIRED_TOOLS` the same way as the connection values — the matching fields in the Claude Code plugin's settings dialog, `-e` on `claude mcp add`, or scoped exports for the Codex / Cursor / Copilot CLI bundled template (which defaults `CB_MCP_READ_ONLY_MODE` to `true` and passes any you set through). **Don't edit the plugin's bundled files** (`plugin.json`, `mcp.json`): per-user changes there don't apply to the installed (cached) copy and are overwritten on plugin update.

**Switching clusters:** a server connects to one cluster, fixed at startup — there is no runtime switch. To point it at a different cluster, update `CB_CONNECTION_STRING` and credentials and restart the client.

**Secret hygiene:** never commit credentials; don't hardcode secrets into version-controlled files (including a `project`-scoped `.mcp.json`). The Claude Code plugin's settings dialog keeps the password in the system keychain; the `--scope local` route keeps credentials in `~/.claude.json`, outside your repo. If you instead use the Codex / Cursor / Copilot CLI bundled-template route (exporting `CB_*` for the server to inherit), `chmod 600` and **git-ignore** the file holding them (e.g. `.envrc`) and avoid global `~/.zshrc` exports, which leak into other shells and projects.

## Step 6 — Restart and verify

1. Apply the config — **reload or restart the client** so it loads the server. You can't tell whether the user is in the Claude Code CLI or the Claude Desktop app, so **tell them both paths explicitly** and let them pick: in the **Claude Code CLI**, run `/reload-plugins` to pick it up without losing the session; in the **Claude Desktop app**, `/reload-plugins` does **not** exist — they must fully **quit and restart the app**. If the tools don't appear either way, a full restart is the guaranteed fallback for any registration route. (Plugin **skills** activate the same way: if `/reload-plugins` shows **0 skills** right after installing the plugin, run `/reload-skills` to activate the `couchbase:*` skills, and fully quit and relaunch if they still don't appear.) Other clients: fully quit and relaunch (Codex); in **Cursor**, open **Customize** in the sidebar, find the `couchbase` MCP server, and click **Reload** (MCP servers are no longer under Cursor Settings), falling back to fully quitting and relaunching Cursor; reload MCP servers (Windsurf / JetBrains; VS Code: **MCP: List Servers** → restart). Any other client: reload or restart it so it re-reads its MCP config.

   > **Shell env-var (Codex / Cursor / Copilot CLI bundled-template) route — reloading is not enough.** The server inherits `CB_*` from the client's launch environment, so any values you set or changed *after* launching (e.g. you just ran `direnv allow` or `source ~/.zshrc`) are **not** picked up by a reload — the already-running server keeps its old environment. Fully **quit and relaunch** the client for the new credentials to take effect. (The Claude Code plugin settings / `claude mcp add` / config-file routes don't have this caveat, but a full restart is always the guaranteed fallback.)
2. Verify by asking the agent to call a Couchbase MCP tool — *"list my buckets"* (`get_buckets_in_cluster`) or *"run `SELECT 'ok' AS status`"*. A real result means you're connected. On **Capella**, 10 admin/diagnostic tools (e.g. `get_cluster_health_snapshot`, `get_index_stats`, `get_active_queries`) are not loaded by design, so don't treat their absence as a failure. See the `[SM]` tag in [`references/tools.md`](references/tools.md).
3. If it fails, re-run the masked check from Step 1 and see Troubleshooting.

### Setup verification checklist

- [ ] `CB_CONNECTION_STRING`, `CB_USERNAME`, `CB_PASSWORD` are all set (masked check from Step 1)
- [ ] Scheme matches the deployment — `couchbases://` for Capella, `couchbase://` for local
- [ ] Username is a **database / Cluster Access** credential, not the Capella **UI login**
- [ ] (Capella) your IP is in the **Allowed IP** list
- [ ] Access level is intentional — read-only (`CB_MCP_READ_ONLY_MODE=true`) unless write was explicitly chosen
- [ ] Client reloaded/restarted so the server picked up the config
- [ ] A real tool call succeeds — `test_cluster_connection` / `get_buckets_in_cluster` (if no tools appear yet, wait a few seconds and re-check / `/reload-plugins` before concluding it failed — the first launch downloads the server's packages and can lag; see Troubleshooting)

## Troubleshooting

| Symptom | Likely cause / fix |
|---------|--------------------|
| Connection **times out** | Capella: your IP isn't in the **Allowed IP** list; or you used `couchbase://` instead of `couchbases://`. Network: cluster unreachable. |
| **Auth fails** | You used the Capella **UI login** instead of a **Cluster Access** credential; or the password's case is wrong (passwords are case-sensitive). |
| **"bucket not found"** | The bucket name passed to a tool is wrong or **case-sensitive**; confirm the bucket exists in the cluster. |
| `couchbase://` **rejected** | Capella requires TLS — use `couchbases://`. |
| **TLS cert rejected** (self-signed / untrusted) | Set `CB_CA_CERT_PATH` to the CA root cert. Not needed for Capella (bundled CA used automatically). |
| `uv: command not found` / `uvx: command not found` | Install `uv` by following its [installation guide](https://docs.astral.sh/uv/getting-started/installation/), then restart the client. |
| Claude Code plugin's server **won't start: no Python interpreter found** | The plugin runs the server on an already-installed Python 3.11–3.14 and doesn't download one. Install a supported Python (see the [Python downloads page](https://www.python.org/downloads/) or [uv's Python install guide](https://docs.astral.sh/uv/guides/install-python/)), then restart Claude Code. |
| MCP server in **Docker** can't reach a local cluster | Use `couchbase://host.docker.internal`, not `localhost`. |
| **Capella: some diagnostic tools are missing** (`get_cluster_health_snapshot`, `get_index_stats`, `get_active_queries`, …) | Expected. The server skips the 10 self-managed-only `[SM]` tools on `*.cloud.couchbase.com` hosts, so the install isn't broken. Verify with `test_cluster_connection` / `get_cluster_health_and_services`. |
| Server starts but **no tools appear** | Ensure transport is `stdio`; run `/reload-plugins`, then fully restart if they still don't appear. |
| **Tools missing right after a restart, then present on a later one** (intermittent) | Startup-timing race: on a cold cache the launcher (`uv run` for the Claude Code plugin, `uvx` elsewhere) downloads the server's packages before the MCP handshake, so a slow first launch can exceed the client's startup window. Wait a few seconds and re-check (or `/reload-plugins`) before concluding it's not installed; later launches reuse uv's cache. Raise the window by launching with `MCP_TIMEOUT=30000` (ms); on the `uvx` routes, pre-warm with `uvx --from "couchbase-mcp-server==1.1.0" couchbase-mcp-server --version` so later launches skip resolution/download (for a persistent install, see [uv's tools guide](https://docs.astral.sh/uv/guides/tools/)). |
| HTTP transport **port in use** | Change `CB_MCP_PORT` (default `8000`). |
| **Writes are blocked** | Expected — `CB_MCP_READ_ONLY_MODE` is `true` by default. Set it to `false` only if the user wants writes. |

## References

Load the one that matches what you're doing — each is self-contained.

**Deployment** (Steps 2–3, get connection string + credentials):

- [`references/capella-setup.md`](references/capella-setup.md) — Capella: connection string, Cluster Access credentials, Allowed IP, sample bucket.
- [`references/local-setup.md`](references/local-setup.md) — local Couchbase Server: Docker, default credentials, `couchbase://localhost`.

**Wiring & server reference:**

- [`references/client-setup.md`](references/client-setup.md) — *how each client registers the server*: per-harness config blocks + Docker/source/Streamable-HTTP launch alternatives + cluster switching (Step 5).
- [`references/configuration.md`](references/configuration.md) — *the server's own knobs*: full `CB_*` env var table (+ CLI args), authentication modes (basic/mTLS/TLS CA), transport, version/package requirements.
- [`references/safety.md`](references/safety.md) — read-only mode (truth table + gated tools), disabling tools, confirmation prompts, RBAC (Step 4).
- [`references/tools.md`](references/tools.md) — the MCP tool catalog (exact tool names) for verification and disable/confirm lists.

# Per-client configuration

The Couchbase MCP server is a standard MCP server — it works with **any MCP-compatible client**, not only the ones below. Every client registers it the same way: a server entry with a `command` (`uvx`), `args`, and an `env` map holding `CB_CONNECTION_STRING` / `CB_USERNAME` / `CB_PASSWORD`. The blocks below differ only in *where* that entry lives and minor syntax (notably VS Code's top-level key). For a client not listed here, drop the same entry into its MCP config file.

How to register the Couchbase MCP server in each harness, plus launch alternatives. The default launch command for manual setups is `uvx --from "couchbase-mcp-server==1.1.0" couchbase-mcp-server`, pinned to an exact version. The Claude Code plugin doesn't use `uvx`: it runs the same release from a fully locked environment (`pyproject.toml` + `uv.lock` + `server.py` at the plugin root, started with `uv run --frozen`). To upgrade, change the pin in `pyproject.toml` (then run `uv lock`), `mcp.json`, `gemini-extension.json`, and here. The server's own `CB_MCP_READ_ONLY_MODE` default is `true` (read-only), but on the routes below **always set `CB_MCP_READ_ONLY_MODE` explicitly** rather than relying on it, so the access level is visible in the config.

## Claude Code

### Recommended — `claude mcp add --scope local`

Register the server with its credentials in Claude Code's own per-project config. The values are stored in `~/.claude.json` (outside your repo) and injected only into the server process — they are **never exported to your shell**, so they can't leak into other shells, tools, or projects:

```bash
claude mcp add couchbase --scope local \
  -e CB_CONNECTION_STRING="couchbases://cb.abc.cloud.couchbase.com" \
  -e CB_USERNAME="app_user" \
  -e CB_PASSWORD="…" \
  -e CB_MCP_READ_ONLY_MODE="true" \
  -- uvx --from "couchbase-mcp-server==1.1.0" couchbase-mcp-server
```

Set `CB_MCP_READ_ONLY_MODE` **explicitly** as shown — don't omit it. The server's own default is `true`, but stating it keeps the access level visible and intentional. To enable writes instead, pass `-e CB_MCP_READ_ONLY_MODE="false"`. Check it with `claude mcp list` / `claude mcp get couchbase`.

**Scopes** (highest precedence first; a same-named server in a higher scope wins outright — entries are *not* merged): `local` (default, this project only — **recommended for credentials**) › `project` (writes a committed `.mcp.json` — **don't put secrets here**) › `user` (all your projects) › plugin-provided. Because `local` outranks the plugin, this registration overrides the plugin's bundled `couchbase` server, so it works the same whether or not the plugin is installed — and needs no `${CB_*}` shell exports.

### With the Couchbase plugin — its settings dialog

If you installed the Couchbase plugin, it already defines `couchbase` and pins the safety defaults. Claude Code asks for the connection values in the plugin's settings dialog when you install or enable it; reopen the dialog any time with:

```
/plugin configure couchbase@couchbase-plugins
```

(Use the marketplace name you installed from if it isn't `couchbase-plugins`.) Fill in **Connection string**, **Database username**, and **Database password**, and leave **Read-only mode** on unless you want writes; **Disabled tools** and **Tools that need confirmation** take comma-separated tool names. The password is stored in the system keychain, the values are injected only into the server process, and the plugin does **not** read `CB_*` from your shell. Apply with `/reload-plugins`.

The plugin runs the server from its own locked environment (`uv run --frozen` against the bundled `uv.lock`), so it needs [`uv`](https://docs.astral.sh/uv/getting-started/installation/) and an installed Python 3.11–3.14; it won't download Python itself.

### Codex / Cursor / Copilot CLI plugin — the bundled `mcp.json`

The Codex, Cursor, and GitHub Copilot CLI plugins use the bundled `mcp.json`, which launches the server with `uvx` and passes `CB_CONNECTION_STRING`, `CB_USERNAME`, and `CB_PASSWORD` (plus the optional safety vars, read-only defaulting to `true`) through from the environment the client is launched in. **Scope them to the project** — a git-ignored `.envrc` loaded by `direnv` — rather than a global `~/.zshrc` export, which is visible to every shell, subprocess, and project. Fully restart the client to pick up changes. A GUI-launched client may not inherit your shell at all; in that case write the values into its MCP config instead (sections below).

## Codex

Add to `~/.codex/config.toml` (Windows: `%USERPROFILE%\.codex\config.toml`):

```toml
[mcp_servers.couchbase]
command = "uvx"
args = ["--from", "couchbase-mcp-server==1.1.0", "couchbase-mcp-server"]

[mcp_servers.couchbase.env]
CB_CONNECTION_STRING = "couchbases://cb.abc.cloud.couchbase.com"
CB_USERNAME = "app_user"
CB_PASSWORD = "…"
CB_MCP_READ_ONLY_MODE = "true"
```

Fully quit and relaunch Codex to apply (it does not inherit your shell env when launched from a GUI). Set `CB_MCP_READ_ONLY_MODE` explicitly (as above) on every direct-config route — the server's own default is `true`, but an explicit value keeps the access level visible.

## Cursor / Windsurf / Claude Desktop / JetBrains

Add this JSON `mcpServers` entry in the client's MCP settings:

```json
{
  "mcpServers": {
    "couchbase": {
      "command": "uvx",
      "args": ["--from", "couchbase-mcp-server==1.1.0", "couchbase-mcp-server"],
      "env": {
        "CB_CONNECTION_STRING": "couchbases://cb.abc.cloud.couchbase.com",
        "CB_USERNAME": "app_user",
        "CB_PASSWORD": "…",
        "CB_MCP_READ_ONLY_MODE": "true"
      }
    }
  }
}
```

Where to put it:
- **Cursor:** `~/.cursor/mcp.json` (global) or `.cursor/mcp.json` (project), or add it from the **Customize** page in the sidebar. MCP servers are managed in **Customize**, not Cursor Settings. To apply a change, open **Customize**, find the `couchbase` server, and click **Reload**. If the tools still don't appear, fully quit and relaunch Cursor.
- **Windsurf:** Command Palette → Windsurf MCP Configuration (or Settings → Advanced → Cascade → MCP Servers).
- **Claude Desktop:** `~/Library/Application Support/Claude/claude_desktop_config.json` (macOS) / `%APPDATA%\Claude\claude_desktop_config.json` (Windows).
- **JetBrains** (IntelliJ, PyCharm, etc.): Settings → Tools → AI Assistant (or Junie) → MCP Server → **+**. Requires the AI Assistant or Junie plugin.

## VS Code

VS Code (MCP support via GitHub Copilot) registers the server the same way, with **two differences** from the JSON block above:

1. The top-level key is **`servers`**, not `mcpServers`.
2. The config lives in `.vscode/mcp.json` (workspace scope) or the user config — open the latter with **MCP: Open User Configuration** from the Command Palette (on macOS it's `~/Library/Application Support/Code/User/mcp.json`).

```json
{
  "servers": {
    "couchbase": {
      "command": "uvx",
      "args": ["--from", "couchbase-mcp-server==1.1.0", "couchbase-mcp-server"],
      "env": {
        "CB_CONNECTION_STRING": "couchbases://cb.abc.cloud.couchbase.com",
        "CB_USERNAME": "app_user",
        "CB_PASSWORD": "…",
        "CB_MCP_READ_ONLY_MODE": "true"
      }
    }
  }
}
```

Manage and inspect it with **MCP: List Servers** in the Command Palette (→ Show Output for logs). See the [VS Code MCP docs](https://code.visualstudio.com/docs/copilot/chat/mcp-servers).

**Shortcut — Couchbase VS Code Extension:** the [Couchbase extension](https://marketplace.visualstudio.com/items?itemName=Couchbase.vscode-couchbase) (v3.0.0+) bundles the MCP server and prompts to start it (stdio) when you connect to a cluster — no manual `mcp.json` needed. Command Palette: `Couchbase: Start MCP Server`, `Couchbase: Get MCP Server Config`, `Couchbase: MCP Server Settings` (disabled tools, read-only mode, elicitation, export paths, etc.).

## Factory and other MCP clients

- **Factory:** `droid mcp add couchbase-mcp 'uvx --from couchbase-mcp-server==1.1.0 couchbase-mcp-server …' --type stdio` (Droid CLI), or add the `mcpServers.couchbase` block to `~/.factory/mcp.json`.
- **Any other MCP-compatible client:** use the same `mcpServers` entry (command `uvx`, the pinned `--from` args, and the `CB_*` env map) in that client's MCP config file. The only common variant is VS Code's top-level `servers` key (above). Where a client launches from a GUI and doesn't inherit your shell environment, set the `CB_*` values in the entry's `env` map rather than relying on exported shell vars.

## Switching clusters

One server instance connects to a single cluster, fixed at startup via `CB_CONNECTION_STRING` — there is no tool to switch clusters at runtime. To point the server at a different cluster, update `CB_CONNECTION_STRING` and the credentials in the config above and restart the client.

## Launch alternatives

Swap the `command`/`args` in any of the blocks above.

**Docker** (no Python toolchain needed). Pick the image tag for the line you want: `:1.0` tracks the `1.0.x` line (a floating tag; use an exact tag to pin, matching the uvx pin above). For a **local** cluster, use `host.docker.internal` in the connection string:

```json
{
  "command": "docker",
  "args": ["run", "--rm", "-i",
    "-e", "CB_CONNECTION_STRING=couchbase://host.docker.internal",
    "-e", "CB_USERNAME=Administrator",
    "-e", "CB_PASSWORD=…",
    "-e", "CB_MCP_READ_ONLY_MODE=true",
    "couchbaseecosystem/mcp-server-couchbase:1.0"]
}
```

(Set `CB_MCP_READ_ONLY_MODE` explicitly here too, so the access level is visible rather than inherited from the image default.)

**From source** (handy while developing the server):

```json
{
  "command": "uv",
  "args": ["--directory", "/path/to/mcp-server-couchbase/", "run", "src/mcp_server.py"]
}
```

## Streamable HTTP transport

By default the server uses `stdio` — the local transport coding agents launch directly. To run it instead as a long-lived networked server that multiple clients can share, start it with the `http` (Streamable HTTP) transport:

```bash
CB_CONNECTION_STRING="couchbases://cb.abc.cloud.couchbase.com" \
CB_USERNAME="app_user" CB_PASSWORD="…" \
CB_MCP_READ_ONLY_MODE="true" \
CB_MCP_TRANSPORT="http" CB_MCP_HOST="127.0.0.1" CB_MCP_PORT="8000" \
uvx --from "couchbase-mcp-server==1.1.0" couchbase-mcp-server
```

- `CB_MCP_TRANSPORT=http` selects Streamable HTTP (the legacy `sse` transport is deprecated).
- `CB_MCP_HOST` (default `127.0.0.1`) and `CB_MCP_PORT` (default `8000`) set the bind address; the endpoint is `http://<host>:<port>/mcp`.
- This mode has **no authorization support** — bind it to localhost or a trusted network only.

Then point a client at the URL instead of giving it a launch command:

```json
{
  "mcpServers": {
    "couchbase-http": {
      "url": "http://localhost:8000/mcp"
    }
  }
}
```

(Claude Code: `claude mcp add --transport http couchbase-http http://localhost:8000/mcp`.)

## Useful checks

- Version: `uvx --from "couchbase-mcp-server==1.1.0" couchbase-mcp-server --version`
- Access safety (read-only mode, disabling tools, confirmation prompts): [`safety.md`](safety.md).
- Full env var / auth / transport reference: [`configuration.md`](configuration.md).

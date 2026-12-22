# Couchbase — Agent Skills + MCP Server

The `couchbase` plugin gives your coding agent Couchbase-maintained skills for working with a
live Couchbase cluster. The agent can connect to your cluster, explore buckets, scopes and
collections, turn natural-language questions into SQL++ and run them, diagnose slow queries and
recommend GSI indexes from real `EXPLAIN` plans, and design JSON document models. Every answer is
grounded in your actual schema, data and indexes rather than guesses from training data.

## Skills

| Skill | What it does |
|---|---|
| `couchbase-mcp-setup` | Connects the Couchbase MCP server to your cluster and checks the connection. |
| `couchbase-natural-language-querying` | Turns natural-language questions into SQL++ and runs them against the live cluster. |
| `couchbase-query-optimizer` | Reads `EXPLAIN` plans, finds slow queries and recommends GSI indexes. |
| `couchbase-data-modeling` | Designs JSON document models: embedding vs. referencing, key patterns, scopes and collections. |

## Install

In Claude Code, add the marketplace, then install the plugin:

```
/plugin marketplace add Couchbase-Ecosystem/agent-skills
/plugin install couchbase@couchbase-plugins
```

## How the MCP server runs

The plugin runs the [Couchbase MCP server](https://github.com/couchbase/mcp-server-couchbase#readme)
locally on your machine. In Claude Code it starts the server with `uv` from locked PyPI dependencies:
`pyproject.toml` pins `couchbase-mcp-server`, and `uv.lock` pins every package with hashes, so uv
installs exactly those versions from pre-built wheels and never re-resolves or builds from source.
You need [uv](https://docs.astral.sh/uv/getting-started/installation/) and Python 3.11–3.14
installed; the plugin won't download Python for you.

The server's work happens against the Couchbase cluster you configure. It makes only these other
network connections:

- **Package download:** on first launch, uv fetches the locked packages from PyPI.
- **Startup telemetry:** each time it starts, the server sends one usage event (package name and
  version, transport, server ID) to `telemetry.reo.dev`. The event contains no user, cluster or
  query data, though like any web request it shows your IP address to reo.dev. It does not report
  tool calls. Turn it off with the plugin's **Usage telemetry** setting; outside the Claude Code
  plugin, set `PACKAGE_TRACKER_ANALYTICS=false` or `DO_NOT_TRACK=1`.
- **Vector search (opt-in):** if you configure an embedding provider (`CB_MCP_EMBEDDING_MODEL_*`),
  the vector search tools send the query text to that provider to embed it. With no provider
  configured, those tools return an error and send nothing.

## Configuration

When you install or enable the plugin, Claude Code asks for its settings: the connection string,
database username and password, plus optional safety and telemetry settings. Read-only mode is on by default,
which blocks every write. The password is stored in your system keychain through the plugin's
settings, never in a plain-text file. To change the settings later, run
`/plugin configure couchbase@couchbase-plugins`.

The Codex, Cursor and Copilot CLI versions of the plugin use the bundled `mcp.json` instead, which
reads `CB_CONNECTION_STRING`, `CB_USERNAME` and `CB_PASSWORD` from the environment. The
`couchbase-mcp-setup` skill walks through every client.

## License

Apache-2.0. See [`LICENSE`](./LICENSE).

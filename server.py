"""Start the Couchbase MCP server from the plugin's locked environment.

Run by the Claude Code plugin (see .claude-plugin/plugin.json) via `uv run --frozen`,
so every package comes from uv.lock. This file only hands off to the server's own
entry point (the `couchbase-mcp-server` console script, `mcp_server:main`).
"""

from mcp_server import main

if __name__ == "__main__":
    main()

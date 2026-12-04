# Firecrawl Plugin for Antigravity

Connects Antigravity to Firecrawl's official hosted Streamable HTTP MCP server (`https://mcp.firecrawl.dev/v2/mcp`) with zero local Node.js dependencies and no API key required out of the box.

## Included
- **MCP Server**: `firecrawl` (`https://mcp.firecrawl.dev/v2/mcp`, keyless tier: `firecrawl_search`, `firecrawl_scrape`, `firecrawl_parse`)
- **Skill**: `firecrawl-mcp`

## Optional Upgrade (Higher Limits & Full Toolset)
If you hit the free daily keyless rate limit or need `firecrawl_map` / `firecrawl_agent`:
- **Browser OAuth**: Change `url` in `mcp_config.json` to `https://mcp.firecrawl.dev/v2/mcp-oauth`
- **API Key**: Add `"headers": { "Authorization": "Bearer fc-YOUR_KEY" }` in your **local** `~/.gemini/config/mcp_config.json` (do not commit API keys into `agy-sync`).

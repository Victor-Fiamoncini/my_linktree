# Agent-facing surface

`/AGENTS.md` and `/llms.txt`.

- **Agent-facing surface**: `/AGENTS.md` (prose, `text/markdown`) and `/llms.txt` (a link index in
  the [llmstxt.org](https://llmstxt.org) shape, `text/plain`) are two *different* bodies for two
  conventions, both in `config/agents.yml` and rendered by `AgentsContent`. Both lead with the MCP
  endpoint and its five tools and keep `POST /api/hire` as the fallback for clients that don't
  speak MCP. URLs are never typed by hand — they interpolate `%{site_url}`/`%{mcp_endpoint}`/
  `%{github_url}`/`%{linkedin_url}`/`%{privacy_policy_url}` from `SeoConfig`, so **a literal `%` in either body raises on
  render**. Two hand-written bodies means two chances to drift, so `spec/requests/static_spec.rb`
  guards both: every `Api::McpController::TOOLS` name must appear, and every `SeoConfig::SITE_URL`
  link must recognize under some HTTP verb. `/llms.txt` also links the English Privacy policy, the
  agent's stand-in for the Privacy notice it never sees (see `mcp.md` for the tool descriptions).

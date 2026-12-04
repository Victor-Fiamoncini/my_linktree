# MCP server

How `/api/mcp` builds its server, proxies the transport, and how tools are shaped.

- **MCP server** (`Api::McpController`): builds a fresh `MCP::Server` + stateless
  `MCP::Server::Transports::StreamableHTTPTransport` per request (official `mcp` gem) and proxies
  its Rack `[status, headers, body]` triple straight through the Rails response (`self.status=`,
  `response.set_header`, `self.response_body=`) rather than using `render`, so both the plain-JSON
  and SSE shapes pass through untouched. The transport sets `dns_rebinding_protection: false` — the
  gem's default `Host`/`Origin` allow-listing guards a *loopback-bound* server, which this isn't:
  it's a public, unauthenticated, cookie-free endpoint called by arbitrary external MCP clients
  whose `Origin` values can't be enumerated, and `Host` is already validated by Rails'
  `config.hosts`. `set_cors_headers` reflects whatever `Origin` is present for the same reason —
  safe because the endpoint never sets `Access-Control-Allow-Credentials`. The 5 tools subclass
  `ApplicationTool < MCP::Tool`, the same template-method shape as `Api::BaseController`: its
  `call` records the agent connection under `tool_name`, runs the subclass's `perform` and
  JSON-encodes the result. They deliberately don't declare `required:` in their `input_schema`:
  the gem would short-circuit before calling the tool, but the connection is recorded *before*
  validating, even for calls that go on to fail. Validation happens inside the use cases. An
  `ArgumentError` goes to the subclass's `rejected` hook: `match_job` and `schedule_meeting`
  override it to emit their `.rejected` event and answer `error: true` at HTTP 200; the default
  re-raises, so a bug elsewhere still reaches `mcp.exception`.

- **Personal data**: a new endpoint, field or tool argument that takes a person's data needs a
  row in `PrivacyPolicy::DATA_ITEMS` and its text in both locales (`docs/architecture/pages.md`),
  and any new provider it reaches needs a `PrivacyPolicy::PROVIDERS` entry and a line in
  `operations.md`'s **Providers and personal data**. Agents never see the Privacy notice, so a tool
  that takes a person's data also ends its `description` with a sentence pointing at
  `SeoConfig::PRIVACY_POLICY_URL` (and naming any provider the data reaches, as `match_job` names
  OpenAI). `spec/requests/api/mcp_spec.rb` fails any tool that takes arguments without that link.

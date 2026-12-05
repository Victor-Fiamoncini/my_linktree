module SeoConfig
  SITE_URL = "https://www.victorfiamon.com.br"
  SITE_NAME = "Victor Fiamoncini"
  AUTHOR_NAME = "Victor Fiamoncini"
  LINKEDIN_URL = "https://www.linkedin.com/in/victor-fiamoncini-b74b72159"
  GITHUB_URL = "https://github.com/Victor-Fiamoncini"
  ASHEN_VAULT_RELEASE_URL = "https://github.com/Victor-Fiamoncini/my_ashen_vault/releases/tag/v2.1.0"
  MCP_ENDPOINT = "#{SITE_URL}/api/mcp".freeze
  MCP_ICON_192 = "#{SITE_URL}/web-app-manifest-192x192.png".freeze
  MCP_ICON_512 = "#{SITE_URL}/web-app-manifest-512x512.png".freeze
  # English, the language agents are answered in (the MCP server and /llms.txt are English-only).
  PRIVACY_POLICY_URL = "#{SITE_URL}/en/privacy".freeze

  # Bump this when page content meaningfully changes — used as the sitemap's
  # <lastmod>, which should reflect real content changes, not request time.
  SITE_LAST_MODIFIED = "2026-08-31"
end

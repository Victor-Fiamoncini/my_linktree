Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Machine-facing / locale-independent endpoints — deliberately not locale-scoped.
  get "sitemap.xml" => "static#sitemap"
  get "AGENTS.md" => "static#agents_md"
  get "llms.txt" => "static#llms_txt"

  namespace :api do
    post "contact" => "contacts#create"
    post "job_match" => "job_matches#create"
    get "telemetry" => "telemetry#index"
    post "hire" => "hire#create"
    match "mcp" => "mcp#create", via: [ :post, :get, :options, :delete ]
  end

  # 302, never 301 — a cached permanent redirect would pin a browser to one language forever.
  get "/", to: "pages#root_redirect"

  scope "/:locale", constraints: { locale: /en|pt-BR/ } do
    root "pages#home"
    get "telemetry" => "telemetry_page#show"
    get "privacy" => "privacy_policy#show", as: :privacy_policy
  end
end

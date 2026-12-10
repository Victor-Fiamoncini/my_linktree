require "active_support/core_ext/integer/time"

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Turn on fragment caching in view templates.
  config.action_controller.perform_caching = true

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"

  # Store uploaded files on the local file system (see config/storage.yml for options).
  config.active_storage.service = :local

  # Assume all access to the app is happening through a SSL-terminating reverse proxy.
  config.assume_ssl = true

  # Force all access to the app over SSL, use Strict-Transport-Security, and use secure cookies.
  config.force_ssl = true

  # Skip http-to-https redirect for the default health check endpoint.
  config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Log to STDOUT with the current request id as a default log tag.
  config.log_tags = [ :request_id ]
  config.logger   = ActiveSupport::TaggedLogging.logger(STDOUT)

  # Change to "debug" to log everything (including potentially personally-identifiable information!).
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  # Ship logs to Better Stack when a source token is configured, and write the same JSON to STDOUT,
  # which Docker sends to the server's journal. The token is absent during the Docker build's
  # `assets:precompile`, where the plain STDOUT logger above stays.
  better_stack = Rails.application.credentials.better_stack

  if better_stack&.dig(:source_token).present?
    config.logger = Logtail::Logger
      .create_default_logger(better_stack[:source_token], ingesting_host: better_stack[:ingesting_host])
      .tap do |logger|
        stdout_logger = Logtail::Logger.new(STDOUT)
        # `tagged` only reaches the main logger, so Active Job's tags (job class, job ID) need sharing.
        stdout_logger.formatter.define_singleton_method(:current_tags) { logger.formatter.current_tags }
        logger.broadcast_to(stdout_logger)

        # Set by hand: Rails skips `config.log_level` for a broadcast logger, and Logtail defaults to DEBUG.
        logger.broadcasts.each { |broadcast| broadcast.level = config.log_level }
      end
  end

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/up"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Replace the default in-process memory cache store with a durable alternative.
  config.cache_store = :solid_cache_store

  # Replace the default in-process and non-durable queuing backend for Active Job.
  config.active_job.queue_adapter = :solid_queue
  config.solid_queue.connects_to = { database: { writing: :queue } }

  # Ignore bad email addresses and do not raise email delivery errors.
  # Set this to true and configure the email server for immediate delivery to raise delivery errors.
  # config.action_mailer.raise_delivery_errors = false

  # Set host to be used by links generated in mailer templates.
  config.action_mailer.default_url_options = { host: "example.com" }

  # Deliver mail through Resend (see config/initializers/resend.rb for the API key).
  config.action_mailer.delivery_method = :resend

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # Only use :id for inspections in production.
  config.active_record.attributes_for_inspect = [ :id ]

  # Enable DNS rebinding protection and other `Host` header attacks.
  config.hosts = [
    "victorfiamon.com.br",     # Allow requests from victorfiamon.com.br
    /.*\.victorfiamon\.com\.br/ # Allow requests from subdomains like `www.victorfiamon.com.br`
  ]

  # Skip DNS rebinding protection for the default health check endpoint.
  config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
end

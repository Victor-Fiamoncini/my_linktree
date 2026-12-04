# This file is copied to spec/ when you run 'rails generate rspec:install'
require 'spec_helper'
ENV['RAILS_ENV'] ||= 'test'
require_relative '../config/environment'
# Prevent database truncation if the environment is production
abort("The Rails environment is running in production mode!") if Rails.env.production?
# Uncomment the line below in case you have `--require rails_helper` in the `.rspec` file
# that will avoid rails generators crashing because migrations haven't been run yet
# return unless Rails.env.test?
require 'rspec/rails'
# Add additional requires below this line. Rails is not loaded until this point!
require 'capybara/rspec'
require 'capybara/cuprite'

# Cuprite drives a real headless Chrome via CDP (no chromedriver/Selenium version to manage) for
# spec/system specs, so client-side JS (Stimulus controllers, fetch calls) gets real coverage
# instead of just the JSON contract request specs already exercise. Its options live on
# `driven_by` below: that call re-registers :cuprite, so a `register_driver` here would be ignored.
Capybara.default_driver = :cuprite
Capybara.javascript_driver = :cuprite

# Requires supporting ruby files with custom matchers and macros, etc, in
# spec/support/ and its subdirectories. Files matching `spec/**/*_spec.rb` are
# run as spec files by default. This means that files in spec/support that end
# in _spec.rb will both be required and run as specs, causing the specs to be
# run twice. It is recommended that you do not name files matching this glob to
# end with _spec.rb. You can configure this pattern with the --pattern
# option on the command line or in ~/.rspec, .rspec or `.rspec-local`.
#
# The following line is provided for convenience purposes. It has the downside
# of increasing the boot-up time by auto-requiring all files in the support
# directory. Alternatively, in the individual `*_spec.rb` files, manually
# require only the support files necessary.
#
Rails.root.glob('spec/support/**/*.rb').sort_by(&:to_s).each { |f| require f }

# Ensures that the test database schema matches the current schema file.
# If there are pending migrations it will invoke `db:test:prepare` to
# recreate the test database by loading the schema.
# If you are not using ActiveRecord, you can remove these lines.
begin
  ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end
RSpec.configure do |config|
  config.include ActiveSupport::Testing::TimeHelpers
  config.include ActionMailer::TestHelper

  # Rails' rate_limit macro shares the process-wide Rails.cache (MemoryStore in test) for its
  # counters, so state must be cleared between examples or one spec's requests would count
  # toward another spec's rate limit.
  config.before { Rails.cache.clear }

  # System specs render through the compiled stylesheet in app/assets/builds/, which is gitignored
  # and goes stale the moment a template gains a new utility class; neither `rspec` nor a spec file
  # rebuilds it. A stale build fails layout assertions in ways that look like real bugs (a `sticky`
  # that never sticks), so rebuild it whenever the run includes a system spec.
  config.before(:suite) do
    if RSpec.world.example_groups.any? { |group| group.metadata[:type] == :system }
      system("bin/rails", "tailwindcss:build", out: File::NULL, exception: true)
    end
  end

  # A cold headless Chrome on a CI runner can take over Ferrum's 10s default to start.
  config.before(:each, type: :system) do
    driven_by(:cuprite, screen_size: [ 1400, 1400 ], options: { process_timeout: 30, timeout: 10 })
  end

  # `config.action_controller.allow_forgery_protection` is off for the test env (see
  # config/environments/test.rb), which makes `csrf_meta_tags` render nothing at all — but
  # system specs drive a real browser running real client-side JS that reads that meta tag
  # (e.g. contact_form_controller.js), so they need real CSRF behavior turned back on to get
  # accurate coverage instead of a false failure from a missing meta tag.
  config.around(:each, type: :system) do |example|
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    example.run
    ActionController::Base.allow_forgery_protection = original
  end

  # Remove this line if you're not using ActiveRecord or ActiveRecord fixtures
  config.fixture_paths = [
    Rails.root.join('spec/fixtures')
  ]

  # If you're not using ActiveRecord, or you'd prefer not to run each of your
  # examples within a transaction, remove the following line or assign false
  # instead of true.
  config.use_transactional_fixtures = true

  # You can uncomment this line to turn off ActiveRecord support entirely.
  # config.use_active_record = false

  # RSpec Rails uses metadata to mix in different behaviours to your tests,
  # for example enabling you to call `get` and `post` in request specs. e.g.:
  #
  #     RSpec.describe UsersController, type: :request do
  #       # ...
  #     end
  #
  # The different available types are documented in the features, such as in
  # https://rspec.info/features/8-0/rspec-rails
  #
  # You can also infer these behaviours automatically by location, e.g.
  # /spec/models would pull in the same behaviour as `type: :model` but this
  # behaviour is considered legacy and will be removed in a future version.
  #
  # To enable this behaviour uncomment the line below.
  # config.infer_spec_type_from_file_location!

  # Filter lines from Rails gems in backtraces.
  config.filter_rails_from_backtrace!
  # arbitrary gems may also be filtered via:
  # config.filter_gems_from_backtrace("gem name")
end

require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_record/railtie"
require "active_job/railtie"
require "action_mailer/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "rails/test_unit/railtie"

Bundler.require(*Rails.groups)

module Rankzy
  class Application < Rails::Application
    config.load_defaults 8.0
    config.autoload_lib(ignore: %w[assets tasks])

    # Pakistan Standard Time. The "Today" board resets at midnight PKT.
    config.time_zone = "Asia/Karachi"

    config.generators.system_tests = nil

    # Background work (fetching listing logos) runs in-process: there is no separate worker to deploy.
    # A job lost on restart is harmless; `bin/rails logos:fetch` picks up anything missed.
    config.active_job.queue_adapter = :async
  end
end

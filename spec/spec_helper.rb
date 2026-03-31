# frozen_string_literal: true

require "simplecov"
SimpleCov.start do
  add_filter "/spec/"
end

require "webmock/rspec"
Dir[File.expand_path("support/**/*.rb", __dir__)].sort.each { |f| require f }
require "sifen_rb"

WebMock.disable_net_connect!(allow_localhost: true)

RSpec.configure do |config|
  config.order = :random
end

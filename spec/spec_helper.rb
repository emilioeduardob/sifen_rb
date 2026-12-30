# frozen_string_literal: true

require "bigdecimal"
require "base64"
require "openssl"
require "sifen_rb"
require "sifen_rb/kude/pdf"

Dir[File.join(__dir__, "support", "*.rb")].sort.each { |file| require file }

RSpec.configure do |config|
  config.expect_with(:rspec) { |c| c.syntax = :expect }
  config.disable_monkey_patching!
  config.expose_dsl_globally = true
  config.order = :random
  Kernel.srand config.seed
end

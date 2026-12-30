# frozen_string_literal: true

module SifenRb
  class Configuration
    attr_accessor :environment,
                  :ruc,
                  :csc,
                  :csc_key,
                  :certificate_path,
                  :certificate_pem,
                  :private_key_path,
                  :private_key_pem,
                  :timeout,
                  :logger,
                  :tls_certificate_path,
                  :tls_private_key_path,
                  :tls_certificate_pem,
                  :tls_private_key_pem

    BASE_URLS = {
      test: "https://sifen-test.set.gov.py/de/ws",
      production: "https://sifen.set.gov.py/de/ws"
    }.freeze

    def initialize(**attrs)
      @environment = :test
      @timeout = 30
      @logger = nil
      attrs.each { |k, v| public_send("#{k}=", v) if respond_to?("#{k}=") }
    end

    def base_url
      BASE_URLS[environment&.to_sym] || raise(ConfigurationError, "environment must be :test or :production")
    end

    def validate_for_signing!
      raise(ConfigurationError, "certificate_path or certificate_pem is required") if blank?(certificate_path) && blank?(certificate_pem)
      raise(ConfigurationError, "private_key_path or private_key_pem is required") if blank?(private_key_path) && blank?(private_key_pem)
    end

    def validate_for_qr!
      raise(ConfigurationError, "csc (the id of the CSC) is required") if blank?(csc)
      raise(ConfigurationError, "csc_key is required") if blank?(csc_key)
    end

    def validate_for_cdc!
      raise(ConfigurationError, "ruc is required") if blank?(ruc)
      raise(ConfigurationError, "csc_key is required") if blank?(csc_key)
    end

    private

    def blank?(value)
      value.nil? || (value.respond_to?(:empty?) && value.empty?)
    end
  end

  class << self
    def configuration
      @configuration ||= Configuration.new
    end

    def configuration=(config)
      @configuration = config
    end

    def configure
      yield configuration
      configuration
    end
  end
end

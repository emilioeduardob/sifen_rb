# frozen_string_literal: true

module SifenRb
  class Error < StandardError; end

  class ConfigurationError < Error; end

  class InvalidCdcError < Error; end

  class XmlBuildError < Error; end

  class SigningError < Error; end

  class ApiError < Error
    attr_reader :code, :http_status, :sifen_status

    def initialize(message = nil, code: nil, http_status: nil, sifen_status: nil)
      super(message)
      @code = code
      @http_status = http_status
      @sifen_status = sifen_status
    end

    def rejected?
      sifen_status.to_s.casecmp("rechazado").zero? || message.to_s.include?("Rechazado")
    end
  end

  class RucInvalidError < Error; end
end

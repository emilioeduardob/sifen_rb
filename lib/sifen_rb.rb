# frozen_string_literal: true

require_relative "sifen_rb/version"
require_relative "sifen_rb/errors"
require_relative "sifen_rb/configuration"
require_relative "sifen_rb/cdc_generator"
require_relative "sifen_rb/document/sections/item"
require_relative "sifen_rb/document/sections/totales"
require_relative "sifen_rb/document/sections/emisor"
require_relative "sifen_rb/document/sections/receptor"
require_relative "sifen_rb/document/sections/condicion_pago"
require_relative "sifen_rb/xml_builder"
require_relative "sifen_rb/document/base"
require_relative "sifen_rb/document/factura"
require_relative "sifen_rb/document/nota_credito"
require_relative "sifen_rb/document/nota_debito"
require_relative "sifen_rb/document/nota_remision"
require_relative "sifen_rb/document/autofactura"
require_relative "sifen_rb/signer"
require_relative "sifen_rb/qr_builder"
require_relative "sifen_rb/response"
require_relative "sifen_rb/event"
require_relative "sifen_rb/lote"
require_relative "sifen_rb/client"

module SifenRb
  class << self
    def root
      File.expand_path("..", __dir__)
    end
  end
end

# frozen_string_literal: true

require "nokogiri"

require_relative "sifen_rb/version"

module SifenRb
  # Namespace de todos los XML de SIFEN (manual técnico v150 §7.2.2).
  XML_NAMESPACE = "http://ekuatia.set.gov.py/sifen/xsd"
  XSD_DIR = File.join(__dir__, "sifen_rb", "xsd")
end

require_relative "sifen_rb/errors"
require_relative "sifen_rb/util"
require_relative "sifen_rb/time"
require_relative "sifen_rb/modulo11"
require_relative "sifen_rb/cdc"
require_relative "sifen_rb/amount"
require_relative "sifen_rb/number_to_words"
require_relative "sifen_rb/endpoints"
require_relative "sifen_rb/types"
require_relative "sifen_rb/certificate"
require_relative "sifen_rb/credentials"
require_relative "sifen_rb/signer"
require_relative "sifen_rb/signature_verifier"
require_relative "sifen_rb/schema_validator"
require_relative "sifen_rb/qr"
require_relative "sifen_rb/export/countries"
require_relative "sifen_rb/export/rules"
require_relative "sifen_rb/export/data"
require_relative "sifen_rb/export/checks"
require_relative "sifen_rb/lines"
require_relative "sifen_rb/receiver"
require_relative "sifen_rb/invoice_xml"
require_relative "sifen_rb/credit_note_xml"
require_relative "sifen_rb/event_xml"
require_relative "sifen_rb/cancellation_xml"
require_relative "sifen_rb/invalidation_xml"
require_relative "sifen_rb/emitter"
require_relative "sifen_rb/issuer_checks"
require_relative "sifen_rb/transport"
require_relative "sifen_rb/client"
require_relative "sifen_rb/retry_policy"
require_relative "sifen_rb/transmission"
require_relative "sifen_rb/simulated_transport"
require_relative "sifen_rb/kude/ticket"
require_relative "sifen_rb/kude/esc_pos"
# El PDF necesita prawn y rqrcode: se carga aparte con require "sifen_rb/kude/pdf".

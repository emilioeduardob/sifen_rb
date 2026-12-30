# frozen_string_literal: true

module SifenRb
  module Util
    module_function

    def blank?(value) = value.nil? || value == false || value.to_s.strip.empty?

    # El valor, o nil si está vacío.
    def presence(value) = blank?(value) ? nil : value

    def squish(value) = value.to_s.gsub(/[[:space:]]+/, " ").strip

    # Serializa sin reformatear: reindentar un XML firmado cambiaría su DigestValue.
    def to_xml(node) = node.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
  end
end

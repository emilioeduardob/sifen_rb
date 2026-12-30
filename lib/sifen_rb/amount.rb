# frozen_string_literal: true

require "bigdecimal"

module SifenRb
  # Montos tal como van en el XML: sin ceros sobrantes y con hasta 8 decimales (tMontoBase).
  module Amount
    module_function

    def format(value)
      text = BigDecimal(value.to_s).round(8).to_s("F")
      text.sub(/(\.\d*?)0+\z/, '\1').delete_suffix(".")
    end
  end
end

# frozen_string_literal: true

module SifenRb
  module Util
    module_function

    def blank?(value) = value.nil? || value == false || value.to_s.strip.empty?

    # El valor, o nil si está vacío.
    def presence(value) = blank?(value) ? nil : value

    def squish(value) = value.to_s.gsub(/[[:space:]]+/, " ").strip

    def sentence(list)
      list.size > 1 ? "#{list[0..-2].join(', ')} y #{list.last}" : list.first.to_s
    end
  end
end

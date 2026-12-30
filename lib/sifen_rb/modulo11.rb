# frozen_string_literal: true

module SifenRb
  # Dígito verificador módulo 11 de la SET (RUC y CDC): pesos 2..11 de derecha a
  # izquierda, repitiendo desde 2; resto 0 o 1 da dígito 0.
  module Modulo11
    BASE_MAX = 11

    module_function

    def digit(number)
      total = number.to_s.reverse.each_char.with_index.sum { |char, index| char.to_i * (index % (BASE_MAX - 1) + 2) }
      remainder = total % 11
      remainder > 1 ? 11 - remainder : 0
    end
  end
end

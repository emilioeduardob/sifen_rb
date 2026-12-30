# frozen_string_literal: true

module SifenRb
  # Montos en letras, en español.
  module NumberToWords
    UNIDADES = %w[
      cero uno dos tres cuatro cinco seis siete ocho nueve
      diez once doce trece catorce quince dieciséis diecisiete dieciocho diecinueve
    ].freeze

    # Solo las formas compuestas de veinte llevan tilde (veintidós, veintitrés, veintiséis).
    VEINTI_ACCENTED = { 2 => "dós", 3 => "trés", 6 => "séis" }.freeze

    DECENAS = %w[
      _ _ veinte treinta cuarenta cincuenta sesenta setenta ochenta noventa
    ].freeze

    CENTENAS = %w[
      _ ciento doscientos trescientos cuatrocientos quinientos
      seiscientos setecientos ochocientos novecientos
    ].freeze

    def self.number_to_words(number)
      n = number.to_i
      return UNIDADES[0] if n == 0
      return "menos #{number_to_words(-n)}" if n < 0

      parts = []

      millones = n / 1_000_000
      resto = n % 1_000_000

      if millones > 0
        parts << (millones == 1 ? "un millón" : "#{apocope(convert_miles(millones))} millones")
      end

      if resto > 0
        parts << convert_miles(resto)
      end

      parts.join(" ").strip
    end

    def self.convert_miles(n)
      return "" if n == 0

      miles = n / 1000
      resto = n % 1000

      result = ""
      if miles > 0
        result += (miles == 1 ? "mil" : "#{apocope(convert_centenas(miles))} mil")
      end

      if resto > 0
        result += " " unless result.empty?
        result += convert_centenas(resto)
      end

      result
    end

    def self.convert_centenas(n)
      return "" if n == 0
      return UNIDADES[n] if n < 20

      centena = n / 100
      resto = n % 100

      result = ""
      if centena > 0
        result += (n == 100 ? "cien" : CENTENAS[centena])
      end

      if resto > 0
        result += " " unless result.empty?
        result += convert_decenas(resto)
      end

      result
    end

    def self.convert_decenas(n)
      return "" if n == 0
      return UNIDADES[n] if n < 20

      decena = n / 10
      unidad = n % 10

      if unidad == 0
        DECENAS[decena]
      elsif decena == 2
        "veinti#{VEINTI_ACCENTED[unidad] || UNIDADES[unidad]}"
      else
        "#{DECENAS[decena]} y #{UNIDADES[unidad]}"
      end
    end

    # Antes de «mil» y «millones» «uno» pierde la o: veintiún mil, treinta y un millones.
    def self.apocope(words)
      words.sub(/veintiuno\z/, "veintiún").sub(/uno\z/, "un")
    end
  end
end

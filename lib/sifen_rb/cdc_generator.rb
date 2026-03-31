# frozen_string_literal: true

require "date"

module SifenRb
  # Builds the 44-character CDC (Código de Control del Documento Electrónico)
  # per SET layout: positions 1–43 numeric payload + position 44 verification digit (modulo 11).
  #
  # RUC base uses 7 digits (XSD tCDC); pad with leading zeros. DV may be 0–9 or A–D (SET).
  class CdcGenerator
    WEIGHTS = [2, 3, 4, 5, 6, 7, 8, 9].freeze

    class << self
      def call(**kwargs)
        new(**kwargs).call
      end

      # @return [Boolean] true if the 44-char CDC has a valid check digit (modulo 11)
      def valid_check_digit?(cdc)
        return false unless cdc.is_a?(String) && cdc.length == 44
        return false unless cdc.match?(/\A[0-9A-D]{44}\z/i)

        body = cdc[0, 43]
        expected = verification_digit_for(body)
        cdc[43].to_i == expected
      end

      def verification_digit_for(digits_43)
        raise(InvalidCdcError, "expected 43 digits, got #{digits_43.bytesize}") unless digits_43.length == 43

        sum = 0
        digits_43.each_char.with_index do |ch, i|
          d = digit_value(ch)
          sum += d * WEIGHTS[i % 8]
        end
        r = sum % 11
        v = 11 - r
        return 0 if v == 11
        return 1 if v == 10

        v
      end

      private

      def digit_value(ch)
        case ch
        when "0".."9" then ch.to_i
        when "A", "a" then 10
        when "B", "b" then 11
        when "C", "c" then 12
        when "D", "d" then 13
        else
          raise(InvalidCdcError, "invalid CDC character: #{ch.inspect}")
        end
      end
    end

    def initialize(
      tipo_documento:,
      ruc:,
      establishment_number:,
      point_number:,
      document_number:,
      tipo_contribuyente:,
      issue_date:,
      tipo_emision:,
      csc_key:,
      ruc_dv: nil
    )
      @tipo_documento = tipo_documento
      @ruc = ruc
      @establishment_number = establishment_number
      @point_number = point_number
      @document_number = document_number
      @tipo_contribuyente = tipo_contribuyente
      @issue_date = issue_date
      @tipo_emision = tipo_emision
      @csc_key = csc_key
      @ruc_dv = ruc_dv
    end

    def call
      td = Integer(@tipo_documento)
      raise(InvalidCdcError, "tipo_documento out of range") unless [1, 4, 5, 6, 7].include?(td)

      tipo = pad_int(td, 2)
      ruc_body8, dv_char = split_ruc(@ruc, @ruc_dv)
      est = pad_int(@establishment_number, 3)
      pnt = pad_int(@point_number, 3)
      doc = pad_int(@document_number, 7)
      tcontrib = pad_int(@tipo_contribuyente, 1)
      fecha = format_date(@issue_date)
      temi = pad_int(@tipo_emision, 2)
      csc8 = csc_last_eight(@csc_key)

      body = +"#{tipo}#{ruc_body8}#{dv_char}#{est}#{pnt}#{doc}#{tcontrib}#{fecha}#{temi}#{csc8}"
      raise(InvalidCdcError, "internal CDC body length must be 43, got #{body.length}") unless body.length == 43

      dv = self.class.verification_digit_for(body)
      "#{body}#{dv}"
    end

    private

    def pad_int(value, width)
      n = Integer(value)
      raise(InvalidCdcError, "value #{value} out of range for width #{width}") if n.negative?

      s = n.to_s
      raise(InvalidCdcError, "#{value} exceeds #{width} digits") if s.length > width

      s.rjust(width, "0")
    end

    def format_date(date)
      d = case date
          when Date then date
          when Time then date.to_date
          else
            raise(InvalidCdcError, "issue_date must be Date or Time")
          end
      d.strftime("%Y%m%d")
    end

    def csc_last_eight(key)
      s = key.to_s
      raise(InvalidCdcError, "csc_key must be non-empty") if s.empty?

      tail = s[-8, 8] || s
      raise(InvalidCdcError, "csc_key last 8 chars must be digits") unless tail.match?(/\A[0-9]{8}\z/)

      tail
    end

    # @return [Array<String>] [ruc_body_8, dv_char] — SET layout: 8-digit RUC base + 1 DV (positions 3–11)
    def split_ruc(ruc, explicit_dv)
      if explicit_dv
        body = ruc.to_s.gsub(/\D/, "")
        dv = explicit_dv.to_s.upcase
      elsif (m = ruc.to_s.strip.match(/\A(\d+)-([0-9A-Da-d])\z/))
        body = m[1]
        dv = m[2].upcase
      else
        raise(InvalidCdcError, "cannot parse RUC / DV from #{ruc.inspect}")
      end

      raise(InvalidCdcError, "ruc body is blank") if body.empty?

      body8 = body.length > 8 ? body[-8, 8] : body.rjust(8, "0")
      raise(InvalidCdcError, "RUC base must be 8 digits") unless body8.match?(/\A\d{8}\z/)

      raise(InvalidCdcError, "DV must be [0-9A-D]") unless dv.match?(/\A[0-9A-D]\z/)

      [body8, dv]
    end
  end
end

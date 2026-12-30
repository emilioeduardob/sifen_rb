# frozen_string_literal: true

require "date"

module SifenRb
  # Builds the 44-character CDC (Código de Control del Documento Electrónico),
  # Manual Técnico v150 section 10:
  #   type(2) ruc(8) dv(1) establishment(3) point(3) number(7) taxpayer(1)
  #   date(8) emission(1) security code(9) check digit(1)
  #
  # The check digit is SET's modulo 11, the same one used for RUC.
  class CdcGenerator
    MAX_WEIGHT = 11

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

        unless digits_43.match?(/\A[0-9A-D]{43}\z/i)
          raise(InvalidCdcError, "invalid CDC characters: #{digits_43.inspect}")
        end

        # Letters count as their ASCII code; weights 2..11 repeat from the right.
        digits = digits_43.upcase.gsub(/[A-D]/) { |letter| letter.ord.to_s }
        sum = digits.reverse.each_char.with_index.sum { |d, i| d.to_i * (2 + (i % (MAX_WEIGHT - 1))) }
        remainder = sum % 11
        remainder > 1 ? 11 - remainder : 0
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
      security_code:,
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
      @security_code = security_code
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
      temi = pad_int(@tipo_emision, 1)
      security = security_digits

      body = +"#{tipo}#{ruc_body8}#{dv_char}#{est}#{pnt}#{doc}#{tcontrib}#{fecha}#{temi}#{security}"
      raise(InvalidCdcError, "internal CDC body length must be 43, got #{body.length}") unless body.length == 43

      dv = self.class.verification_digit_for(body)
      "#{body}#{dv}"
    end

    private

    def pad_int(value, width)
      # Base 10: "010" must not be read as octal.
      n = Integer(value.to_s, 10)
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

    def security_digits
      code = @security_code.to_s
      raise(InvalidCdcError, "security_code must be 9 digits") unless code.match?(/\A[0-9]{9}\z/) && code.to_i.positive?

      code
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

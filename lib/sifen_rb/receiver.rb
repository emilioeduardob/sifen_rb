# frozen_string_literal: true

require "bigdecimal"

module SifenRb
  # Receptor del DE (grupo D3, manual técnico v150): qué se informa según el nombre y el documento
  # (texto libre) del cliente.
  #
  #   "80012345-6"  -> contribuyente (RUC con DV válido); persona jurídica si empieza con 80
  #   "1234567"     -> no contribuyente con cédula paraguaya
  #   vacío         -> innominado ("Sin Nombre"), solo si el total es menor a Gs. 60.000.000;
  #                    con un nombre pero sin documento: tipo "Otro" y número 0
  class Receiver
    NAMELESS = "Sin Nombre"
    NAMELESS_LIMIT = 60_000_000
    RUC_FORMAT = /\A(\d{3,8})-(\d)\z/

    attr_reader :ruc, :check_digit, :taxpayer_type, :document_type, :document_type_description, :document_number, :name, :email,
                :country, :address

    def self.build(name:, document:, total:, email: nil)
      name = name.to_s.strip
      raw = document.to_s.strip
      receiver =
        if (match = RUC_FORMAT.match(raw))
          contributor(match[1], match[2], name, raw)
        elsif raw.match?(/\A[\d.]{1,20}\z/)
          identified(1, "Cédula paraguaya", raw.delete("."), name)
        elsif raw.empty?
          without_document(name, BigDecimal(total.to_s))
        else
          identified(9, "Otro", raw[0, 20], name)
        end
      # Un innominado no se identifica: no lleva correo.
      receiver.tap { |r| r.email = Util.presence(email) unless r.nameless? }
    end

    # Comprador del exterior: país y dirección en lugar de documento de identidad (B2F).
    def self.abroad(name:, country:, address:, email: nil)
      new(name: name.to_s.strip, country: country, address: Util.squish(address)).tap { |r| r.email = Util.presence(email) }
    end

    def self.contributor(ruc, check_digit, name, raw)
      raise Error, "RUC del cliente inválido: #{raw}" unless Modulo11.digit(ruc).to_s == check_digit
      raise Error, "Falta el nombre del cliente con RUC #{raw}" if name.empty?

      new(ruc: ruc, check_digit: check_digit, taxpayer_type: ruc.start_with?("80") ? 2 : 1, name: name)
    end
    private_class_method :contributor

    def self.identified(type, description, number, name)
      raise Error, "Falta el nombre del cliente con documento #{number}" if name.empty?

      new(document_type: type, document_type_description: description, document_number: number, name: name)
    end
    private_class_method :identified

    def self.without_document(name, total)
      if name.empty? || name.casecmp?(NAMELESS)
        raise Error, "Una factura de Gs. #{total.to_i} no puede ser innominada (límite Gs. 60.000.000)" if total >= NAMELESS_LIMIT

        new(document_type: 5, document_type_description: "Innominado", document_number: "0", name: NAMELESS)
      else
        new(document_type: 9, document_type_description: "Sin documento", document_number: "0", name: name)
      end
    end
    private_class_method :without_document

    attr_writer :email

    def initialize(name:, ruc: nil, check_digit: nil, taxpayer_type: nil, document_type: nil, document_type_description: nil,
                   document_number: nil, country: Export::Countries::LOCAL, address: nil)
      @name = name
      @country = country
      @address = address
      @ruc = ruc
      @check_digit = check_digit
      @taxpayer_type = taxpayer_type
      @document_type = document_type
      @document_type_description = document_type_description
      @document_number = document_number
    end

    def contributor? = !Util.blank?(ruc)
    def nameless? = document_type == 5
    def foreign? = country != Export::Countries::LOCAL
    def country_name = Export::Countries.name_of(country)

    def operation_type
      return Export::Rules::SIFEN_OPERATION_TYPE if foreign? # B2F

      contributor? ? 1 : 2 # B2B / B2C
    end

    # Parámetro de identificación del QR (dRucRec o dNumIDRec).
    def qr_identification = contributor? ? { ruc: ruc } : { document_number: document_number }
  end
end

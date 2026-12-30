# frozen_string_literal: true

require "digest"

module SifenRb
  # URL del código QR del KuDE (manual técnico v150 §13.8). Contiene datos del DE y un
  # hash SHA-256 de esos datos + el CSC; el CSC nunca viaja en la URL.
  #
  # La fecha y el DigestValue de la firma se incluyen en hexadecimal (de los bytes del
  # texto, no del valor decodificado).
  module Qr
    VERSION = 150

    module_function

    # receiver: { ruc: "88899990" } para un contribuyente (sin DV), o
    # { document_number: "1234567" } para un receptor identificado por documento; si no
    # hay receptor identificable, el parámetro se completa con "0".
    def url(environment:, cdc:, issued_at:, total:, vat_total:, items_count:, digest_value:, csc_id:, csc:, receiver: {})
      receiver_key, receiver_value = receiver_param(receiver)
      params = [
        [ "nVersion", VERSION ],
        [ "Id", cdc ],
        [ "dFeEmiDE", hex(issued_at.strftime("%Y-%m-%dT%H:%M:%S")) ],
        [ receiver_key, receiver_value ],
        [ "dTotGralOpe", amount(total) ],
        [ "dTotIVA", amount(vat_total) ],
        [ "cItems", items_count ],
        [ "DigestValue", hex(digest_value) ],
        [ "IdCSC", csc_id ]
      ]
      query = params.map { |name, value| "#{name}=#{value}" }.join("&")
      hash = Digest::SHA256.hexdigest(query + csc.to_s)

      "#{Endpoints.qr_url(environment)}#{query}&cHashQR=#{hash}"
    end

    def hex(text) = text.to_s.unpack1("H*")

    def amount(value)
      number = BigDecimal(value.to_s)
      number.frac.zero? ? number.to_i.to_s : number.to_s("F")
    end

    def receiver_param(receiver)
      if Util.presence(receiver[:ruc])
        [ "dRucRec", receiver[:ruc] ]
      elsif Util.presence(receiver[:document_number])
        [ "dNumIDRec", receiver[:document_number] ]
      else
        [ "dNumIDRec", "0" ]
      end
    end
    private_class_method :receiver_param
  end
end

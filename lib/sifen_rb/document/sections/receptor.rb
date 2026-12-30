# frozen_string_literal: true

module SifenRb
  module Document
    module Sections
      module Receptor
        # iTipIDRec and its description, Manual Técnico v150 fields D208 and D209.
        ID_TYPES = {
          1 => "Cédula paraguaya",
          2 => "Pasaporte",
          3 => "Cédula extranjera",
          4 => "Carnet de residencia",
          5 => "Innominado",
          6 => "Tarjeta Diplomática de exoneración fiscal",
          9 => nil # the caller describes it
        }.freeze
        INNOMINATE = 5
        # An innominate buyer is only accepted below this total, in guaraníes (rule 1321).
        INNOMINATE_LIMIT = 60_000_000
        B2C = 2

        module_function

        # Identity document of a buyer without RUC. A plain number is taken as a cédula;
        # no number at all means an innominate buyer. Other documents need
        # :tipo_documento, and type 9 also :descripcion_documento.
        def identity(receptor, operation_type:, total:)
          number = receptor[:ruc_or_ci].to_s.strip
          type = receptor[:tipo_documento] && Integer(receptor[:tipo_documento])
          type ||= number.empty? || number == "0" ? INNOMINATE : cedula_type(number)

          return innominate(operation_type, total) if type == INNOMINATE

          raise(XmlBuildError, "unknown receptor tipo_documento: #{type}") unless ID_TYPES.key?(type)

          description = ID_TYPES[type] || receptor[:descripcion_documento]
          raise(XmlBuildError, "receptor descripcion_documento is required") if description.to_s.empty?
          raise(XmlBuildError, "receptor document number is required") if number.empty?

          number = number.delete(". ") if type == 1
          { type: type, description: description, number: number, name: receptor.fetch(:razon_social) }
        end

        def cedula_type(number)
          return 1 if number.match?(/\A[\d. ]+\z/)

          raise(XmlBuildError, "receptor document #{number.inspect} is not a cédula: set tipo_documento")
        end

        def innominate(operation_type, total)
          raise(XmlBuildError, "a receptor without document is only allowed for B2C") unless operation_type == B2C
          if total >= INNOMINATE_LIMIT
            raise(XmlBuildError, "a receptor document is required from #{INNOMINATE_LIMIT} guaraníes")
          end

          { type: INNOMINATE, description: ID_TYPES[INNOMINATE], number: "0", name: "Sin Nombre" }
        end

        def parse_ruc(ruc)
          m = ruc.to_s.strip.match(/\A(\d+)-([0-9A-Da-d])\z/)
          raise(XmlBuildError, "invalid receptor RUC/CI: #{ruc.inspect}") unless m

          [m[1], m[2].upcase]
        end
      end
    end
  end
end

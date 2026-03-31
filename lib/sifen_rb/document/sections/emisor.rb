# frozen_string_literal: true

module SifenRb
  module Document
    module Sections
      # Normalizes emisor hash for DE gEmis (SET DE_v150 tgEmis).
      module Emisor
        module_function

        def parse_ruc(ruc)
          m = ruc.to_s.strip.match(/\A(\d+)-([0-9A-Da-d])\z/)
          raise(XmlBuildError, "invalid emisor RUC: #{ruc.inspect}") unless m

          body = m[1]
          dv = m[2].upcase
          dvemi = dv.match?(/\A[0-9]\z/) ? dv.to_i : (raise(XmlBuildError, "emisor DV must be 0-9 for XSD dDVEmi"))
          [body, dvemi]
        end
      end
    end
  end
end

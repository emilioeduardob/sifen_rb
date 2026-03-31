# frozen_string_literal: true

module SifenRb
  module Document
    module Sections
      module Receptor
        module_function

        def parse_ruc(ruc)
          m = ruc.to_s.strip.match(/\A(\d+)-([0-9A-Da-d])\z/)
          raise(XmlBuildError, "invalid receptor RUC/CI: #{ruc.inspect}") unless m

          [m[1], m[2].upcase]
        end
      end
    end
  end
end

# frozen_string_literal: true

require "bigdecimal"

module SifenRb
  module Document
    module Sections
      class Item
        attr_reader :description, :quantity, :unit, :unit_price, :iva_rate, :tax_type, :line_number

        def initialize(line_number:, description:, quantity:, unit:, unit_price:, iva_rate:, tax_type:)
          @line_number = line_number
          @description = description
          @quantity = quantity
          @unit = unit
          @unit_price = Integer(unit_price)
          @iva_rate = Integer(iva_rate)
          @tax_type = tax_type.to_sym
        end

        # Line total in guaraníes (integer) before document-level rounding
        def line_total
          q = decimal_quantity
          (q * unit_price).round
        end

        def decimal_quantity
          q = quantity
          q.is_a?(BigDecimal) ? q : BigDecimal(q.to_s)
        end

        # IVA amount for this line (guaraníes, integer)
        def iva_amount
          tot = line_total
          case iva_rate
          when 0 then 0
          when 5
            tax_type == :included ? ((tot * 5) / 105) : ((tot * 5) / 100)
          when 10
            tax_type == :included ? ((tot * 10) / 110) : ((tot * 10) / 100)
          else
            raise(XmlBuildError, "iva_rate must be 0, 5, or 10")
          end
        end

        # Taxable base (without IVA) for 5% and 10%; for exenta, full amount is exempt
        def base_imponible
          tot = line_total
          return tot if iva_rate.zero?

          tax_type == :included ? (tot - iva_amount) : tot
        end

        def to_h
          {
            description: description,
            quantity: quantity,
            unit: unit,
            unit_price: unit_price,
            iva_rate: iva_rate,
            tax_type: tax_type,
            line_total: line_total,
            iva_amount: iva_amount,
            base_imponible: base_imponible
          }
        end
      end
    end
  end
end

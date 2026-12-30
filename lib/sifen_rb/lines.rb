# frozen_string_literal: true

require "bigdecimal"

module SifenRb
  # Ítems y totales tal como los pide SIFEN (grupos E8 y F, manual v150).
  #
  # - Los descuentos globales (SifenRb::Discount) no existen en SIFEN: se reparten,
  #   proporcionalmente, como descuento de los ítems con la misma tasa de IVA.
  # - IVA por ítem: base = total / 1,1 (o 1,05) y liquidación = base x tasa, redondeados al
  #   guaraní (la tolerancia de las validaciones es de 50 céntimos).
  class Lines
    VAT_RATES = [ 0, 5, 10 ].freeze
    DIVISORS = { 5 => BigDecimal("1.05"), 10 => BigDecimal("1.1") }.freeze

    Line = Struct.new(:code, :description, :info, :quantity, :unit_price, :gross, :discount, :net, :vat_rate, :vat_base,
                      :vat_amount, keyword_init: true) do
      def unit_discount = (discount / quantity).round(8)
      def discount_percentage = (unit_discount / unit_price * 100).round(8)
    end

    Totals = Struct.new(:exempt, :sub5, :sub10, :operation, :discount, :iva5, :iva10, :vat, :base5, :base10, :base, :general,
                        keyword_init: true)

    attr_reader :lines

    # +items+: SifenRb::Item; +discounts+: SifenRb::Discount; +total+: total del comprobante, contra
    # el que se verifica la suma.
    def initialize(items, total:, discounts: [])
      @total = decimal(total)
      @lines = items.map { |item| build_line(item) }
      raise Error, "El comprobante no tiene ítems" if @lines.empty?

      discounts.each { |discount| apply_discount(discount) }
      @lines.each { |line| price_vat(line) }
      verify_total
    end

    def totals
      by_rate = ->(rate, field) { lines.select { |l| l.vat_rate == rate }.sum(&field) }
      general = lines.sum(&:net)
      Totals.new(
        exempt: by_rate.(0, :net), sub5: by_rate.(5, :net), sub10: by_rate.(10, :net), operation: general,
        discount: lines.sum(&:discount), iva5: by_rate.(5, :vat_amount), iva10: by_rate.(10, :vat_amount),
        vat: lines.sum(&:vat_amount), base5: by_rate.(5, :vat_base), base10: by_rate.(10, :vat_base),
        base: lines.sum(&:vat_base), general: general
      )
    end

    private

    def build_line(item)
      description = item.description.to_s.strip
      raise Error, "Un ítem del comprobante no tiene descripción" if description.empty?

      quantity = decimal(item.quantity)
      price = decimal(item.unit_price)
      gross = quantity * price
      discount = decimal(item.discount || 0)
      rate = item.vat_rate.to_i
      raise Error, "El descuento del ítem «#{description}» supera su valor" if discount > gross
      raise Error, "El ítem «#{description}» tiene una tasa de IVA no admitida (#{rate}%)" unless VAT_RATES.include?(rate)

      code = Util.presence(item.code) || raise(Error, "El ítem «#{description}» no tiene código de producto")
      Line.new(code: code, description: description, info: item.info, quantity: quantity, unit_price: price, gross: gross,
               discount: discount, net: gross - discount, vat_rate: rate)
    end

    def decimal(value) = BigDecimal(value.to_s)

    def apply_discount(discount)
      amount = decimal(discount.amount)
      return if amount.zero?
      raise Error, "Un descuento global no puede ser negativo" if amount.negative?

      targets = lines.select { |line| line.vat_rate == discount.vat_rate.to_i }
      raise Error, "El descuento de IVA #{discount.vat_rate.to_i}% no tiene ítems a los que aplicarse" if targets.empty?

      allocate(amount, targets)
    end

    # Reparte el descuento en guaraníes enteros, proporcional al valor de cada ítem; el
    # último se queda con el resto para que la suma sea exacta.
    def allocate(amount, targets)
      base = targets.sum(&:net)
      raise Error, "El descuento supera el valor de los ítems" if amount > base

      remaining = amount
      targets.each_with_index do |line, index|
        share = index == targets.size - 1 ? remaining : decimal((amount * line.net / base).round(0))
        line.discount += share
        line.net -= share
        remaining -= share
      end
    end

    def price_vat(line)
      divisor = DIVISORS[line.vat_rate]
      if divisor
        # BigDecimal#round(0) devuelve un Integer: se vuelve a BigDecimal para no truncar al dividir.
        line.vat_base = decimal((line.net / divisor).round(0))
        line.vat_amount = decimal((line.vat_base * line.vat_rate / 100).round(0))
      else
        line.vat_base = line.vat_amount = BigDecimal("0")
      end
    end

    def verify_total
      difference = (lines.sum(&:net) - @total).abs
      return if difference <= 1

      raise Error, "Los ítems suman Gs. #{lines.sum(&:net).to_i} pero el comprobante tiene Gs. #{@total.to_i}"
    end
  end
end

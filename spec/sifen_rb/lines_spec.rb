require "spec_helper"

RSpec.describe SifenRb::Lines do
  def lines(items, total:, discounts: []) = described_class.new(items, total: total, discounts: discounts)

  it "desagrega el IVA incluido al guaraní" do
    totals = lines([ sifen_item, sifen_item(vat_rate: 5, unit_price: 21_000), sifen_item(vat_rate: 0, unit_price: 5_000) ],
                   total: 136_000).totals

    expect([ totals.base10, totals.iva10, totals.base5, totals.iva5, totals.exempt, totals.general ].map(&:to_i))
      .to eq([ 100_000, 10_000, 20_000, 1_000, 5_000, 136_000 ])
  end

  it "reparte un descuento global en guaraníes enteros, sin perder el resto" do
    result = lines(Array.new(3) { sifen_item(unit_price: 10_000) }, total: 29_000,
                   discounts: [ SifenRb::Discount.new(vat_rate: 10, amount: 1_000) ])

    expect(result.lines.map { |line| line.discount.to_i }).to eq([ 333, 333, 334 ])
  end

  it "rechaza ítems o descuentos que SIFEN no admite" do
    expect { lines([], total: 0) }.to raise_error(SifenRb::Error, /no tiene ítems/)
    expect { lines([ sifen_item(code: "") ], total: 110_000) }.to raise_error(SifenRb::Error, /código de producto/)
    expect { lines([ sifen_item(vat_rate: 7) ], total: 110_000) }.to raise_error(SifenRb::Error, /tasa de IVA/)
    expect { lines([ sifen_item(discount: 200_000) ], total: 0) }.to raise_error(SifenRb::Error, /supera su valor/)
    expect { lines([ sifen_item ], total: 90_000) }.to raise_error(SifenRb::Error, /Los ítems suman/)
    expect { lines([ sifen_item ], total: 110_000, discounts: [ SifenRb::Discount.new(vat_rate: 5, amount: 1) ]) }
      .to raise_error(SifenRb::Error, /no tiene ítems a los que aplicarse/)
  end
end

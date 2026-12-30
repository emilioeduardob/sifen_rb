# frozen_string_literal: true

# Un emisor y comprobantes sintéticos para los specs.
module SifenScenario
  def sifen_setting(environment: "test")
    SifenRb::Setting.new(environment: environment, csc_id: "0001", csc: "ABCD0000000000000000000000000000",
                         credentials: SifenRb::Credentials.new(p12: build_p12, password: "secret"))
  end

  def sifen_issuer(**overrides)
    SifenRb::Issuer.new(**{
      ruc: "80012345", ruc_check_digit: "0", taxpayer_type: 2, name: "EMPRESA DE PRUEBA S.A.", address: "Avda. España",
      house_number: "123", department_code: 1, department_description: "CAPITAL", city_code: 1,
      city_description: "ASUNCION (DISTRITO)", phone: "021 123-456", email: "facturas@example.com", branch_name: "Matriz",
      economic_activities: [ SifenRb::Activity.new(code: "47721", description: "Venta al por menor de productos farmacéuticos") ]
    }.merge(overrides))
  end

  def sifen_item(**overrides)
    SifenRb::Item.new(**{ code: "7001", description: "Producto", quantity: 1, unit_price: 110_000, vat_rate: 10 }.merge(overrides))
  end

  def sifen_document(items: [ sifen_item ], discounts: [], total: nil, receiver: nil, number: 1, **overrides)
    total ||= items.sum { |i| i.quantity * i.unit_price - i.discount } - discounts.sum(&:amount)
    receiver ||= SifenRb::Receiver.build(name: "CLIENTE DE PRUEBA", document: "88899990-9", total: total)
    SifenRb::Document.new(**{
      issuer: sifen_issuer, receiver: receiver, lines: SifenRb::Lines.new(items, discounts: discounts, total: total),
      timbrado: SifenRb::Timbrado.new(number: "80012345", valid_from: Date.new(2026, 10, 1)), establishment: "001",
      expedition_point: "001", number: number, emitted_at: Time.utc(2026, 10, 22, 13, 0, 0)
    }.merge(overrides))
  end

  def sifen_credit_note(reference:, **overrides)
    sifen_document(credit_note: SifenRb::CreditNoteData.new(reason_code: 2, reason_description: "Devolución", reference: reference),
                   condition: nil, **overrides)
  end

  def issue(document = sifen_document, setting: sifen_setting)
    SifenRb::Emitter.new(setting).issue(document)
  end
end

RSpec.configure { |config| config.include SifenScenario }

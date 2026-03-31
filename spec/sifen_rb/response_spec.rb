# frozen_string_literal: true

require "spec_helper"
require "json"

RSpec.describe SifenRb::Response do
  it "parses JSON body" do
    cdc = "1" * 44
    body = JSON.generate("dEstRes" => "Aprobado", "dCDC" => cdc)
    r = described_class.new(body: body, http_status: 200)
    expect(r.sifen_status).to eq("Aprobado")
    expect(r.cdc).to eq(cdc)
  end
end

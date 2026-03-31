# frozen_string_literal: true

require "spec_helper"
require "webmock/rspec"
require "json"
require "date"

RSpec.describe SifenRb::Client do
  let(:config) do
    SifenRb::Configuration.new(
      environment: :test,
      ruc: "8012345-6",
      csc: "0001",
      csc_key: "ABCDEFGH12345678",
      timeout: 5
    )
  end

  let(:client) { described_class.new(config) }

  describe "endpoints" do
    it "uses test host for environment :test" do
      expect(config.base_url).to include("sifen-test.set.gov.py")
    end

    it "uses production host for environment :production" do
      c = SifenRb::Configuration.new(environment: :production, ruc: "1-1", csc_key: "12345678")
      expect(c.base_url).to include("sifen.set.gov.py")
      expect(c.base_url).not_to include("test")
    end
  end

  describe "#query" do
    it "raises ApiError on HTTP 500" do
      stub_request(:get, %r{sifen-test\.set\.gov\.py/de/ws/consulta}).to_return(status: 500, body: "err")
      expect { client.query(cdc: "1" * 44) }.to raise_error(SifenRb::ApiError)
    end

    it "retries on timeout then succeeds" do
      uri = %r{https://sifen-test\.set\.gov\.py/de/ws/consulta}
      stub_request(:get, uri).to_timeout.then.to_return(status: 200, body: JSON.generate("dEstRes" => "Aprobado"))
      res = client.query(cdc: "1" * 44)
      expect(res.success?).to be(true)
    end
  end

  describe "rejected response" do
    it "returns rejected? true when SET returns Rechazado" do
      stub_request(:get, %r{sifen-test\.set\.gov\.py/de/ws/consulta}).to_return(
        status: 200,
        body: JSON.generate("dEstRes" => "Rechazado", "dMsgRes" => "x"),
        headers: { "Content-Type" => "application/json" }
      )
      res = client.query(cdc: "1" * 44)
      expect(res.rejected?).to be(true)
      expect(res.success?).to be(false)
    end
  end
end

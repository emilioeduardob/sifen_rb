# frozen_string_literal: true

require "spec_helper"

RSpec.describe SifenRb::CdcGenerator do
  describe ".call" do
    it "builds a 44-character CDC from known inputs" do
      cdc = described_class.new(
        tipo_documento: 1,
        ruc: "8012345-6",
        establishment_number: "001",
        point_number: "001",
        document_number: "47",
        tipo_contribuyente: 2,
        issue_date: Date.new(2024, 1, 1),
        tipo_emision: 1,
        csc_key: "ABCDEFGH12345678"
      ).call

      expect(cdc.length).to eq(44)
      expect(cdc[0, 2]).to eq("01")
      expect(cdc[35, 8]).to eq("12345678")
    end

    it "verification digit passes modulo-11 check" do
      cdc = described_class.new(
        tipo_documento: 1,
        ruc: "8012345-6",
        establishment_number: "001",
        point_number: "001",
        document_number: "47",
        tipo_contribuyente: 2,
        issue_date: Date.new(2024, 1, 1),
        tipo_emision: 1,
        csc_key: "ABCDEFGH12345678"
      ).call

      expect(described_class.valid_check_digit?(cdc)).to be(true)
    end

    it "raises InvalidCdcError on out-of-range inputs" do
      expect do
        described_class.new(
          tipo_documento: 99,
          ruc: "8012345-6",
          establishment_number: "001",
          point_number: "001",
          document_number: "47",
          tipo_contribuyente: 2,
          issue_date: Date.new(2024, 1, 1),
          tipo_emision: 1,
          csc_key: "ABCDEFGH12345678"
        ).call
      end.to raise_error(SifenRb::InvalidCdcError)
    end
  end
end

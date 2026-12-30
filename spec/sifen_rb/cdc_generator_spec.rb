# frozen_string_literal: true

require "spec_helper"

RSpec.describe SifenRb::CdcGenerator do
  # Example printed in the Manual Técnico v150, section 10.1.
  let(:manual_cdc) { "01444444017001001001452822017012515873260988" }

  it "builds the CDC of the manual example" do
    cdc = described_class.new(
      tipo_documento: 1, ruc: "44444401-7", establishment_number: "001", point_number: "001",
      document_number: "14528", tipo_contribuyente: 2, issue_date: Date.new(2017, 1, 25),
      tipo_emision: 1, security_code: "587326098"
    ).call

    expect(cdc).to eq(manual_cdc)
  end

  it "reads numbers with leading zeros in base 10" do
    cdc = described_class.new(
      tipo_documento: 1, ruc: "8012345-6", establishment_number: "010", point_number: "009",
      document_number: "0000049", tipo_contribuyente: 2, issue_date: Date.new(2024, 1, 1),
      tipo_emision: 1, security_code: "123456789"
    ).call

    expect(cdc[11, 13]).to eq("0100090000049")
  end

  it "rejects a CDC with a wrong check digit" do
    expect(described_class.valid_check_digit?(manual_cdc)).to be(true)
    expect(described_class.valid_check_digit?(manual_cdc[0, 43] + "0")).to be(false)
  end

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
        security_code: "123456789"
      ).call

      expect(cdc.length).to eq(44)
      expect(cdc[0, 2]).to eq("01")
      expect(cdc[33, 1]).to eq("1")
      expect(cdc[34, 9]).to eq("123456789")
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
        security_code: "123456789"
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
          security_code: "123456789"
        ).call
      end.to raise_error(SifenRb::InvalidCdcError)
    end
  end
end

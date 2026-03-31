# frozen_string_literal: true

require "spec_helper"

RSpec.describe SifenRb::QrBuilder do
  describe ".build" do
    it "returns a URL on ekuatia.set.gov.py with CDC" do
      url = described_class.build(cdc: "0" * 44, ruc: "8012345-6")
      expect(url).to start_with("https://ekuatia.set.gov.py/consultas/qr")
      expect(url).to include("cdc")
    end
  end
end

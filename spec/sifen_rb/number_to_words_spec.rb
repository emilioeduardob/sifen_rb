# frozen_string_literal: true

require "spec_helper"

RSpec.describe SifenRb::NumberToWords do
  describe ".number_to_words" do
    it "converts small numbers" do
      expect(described_class.number_to_words(0)).to eq("cero")
      expect(described_class.number_to_words(1)).to eq("uno")
      expect(described_class.number_to_words(15)).to eq("quince")
      expect(described_class.number_to_words(21)).to eq("veintiuno")
    end

    it "converts hundreds" do
      expect(described_class.number_to_words(100)).to eq("cien")
      expect(described_class.number_to_words(123)).to eq("ciento veintitrés")
    end

    it "converts thousands" do
      expect(described_class.number_to_words(1_000)).to eq("mil")
      expect(described_class.number_to_words(2_500)).to eq("dos mil quinientos")
    end

    it "solo acentúa veintidós, veintitrés y veintiséis" do
      expect(described_class.number_to_words(103)).to eq("ciento tres")
      expect(described_class.number_to_words(36)).to eq("treinta y seis")
      expect(described_class.number_to_words(22)).to eq("veintidós")
      expect(described_class.number_to_words(26)).to eq("veintiséis")
    end

    it "apocopa «uno» antes de mil y millones" do
      expect(described_class.number_to_words(21_000)).to eq("veintiún mil")
      expect(described_class.number_to_words(31_000)).to eq("treinta y un mil")
      expect(described_class.number_to_words(1_021_000)).to eq("un millón veintiún mil")
      expect(described_class.number_to_words(21_000_000)).to eq("veintiún millones")
    end

    it "converts millions" do
      expect(described_class.number_to_words(1_000_000)).to eq("un millón")
      expect(described_class.number_to_words(2_000_000)).to eq("dos millones")
      expect(described_class.number_to_words(1_250_000)).to eq("un millón doscientos cincuenta mil")
    end
  end
end

# frozen_string_literal: true

module SifenRb
  module Document
    module Sections
      class Totales
        attr_reader :d_sub_exe, :d_sub_exo, :d_sub5, :d_iva5, :d_sub10, :d_iva10,
                    :d_tot_iva, :d_tot_gral_ope, :d_tot_ope, :d_base_grav5, :d_base_grav10

        def self.from_items(items)
          items = Array(items).map { |i| i.is_a?(Item) ? i : raise(XmlBuildError, "expected Item") }

          d_sub_exe = 0
          d_sub_exo = 0
          d_sub5 = 0
          d_iva5 = 0
          d_sub10 = 0
          d_iva10 = 0

          items.each do |it|
            tot = it.line_total
            case it.iva_rate
            when 0
              d_sub_exe += tot
            when 5
              d_sub5 += it.base_imponible
              d_iva5 += it.iva_amount
            when 10
              d_sub10 += it.base_imponible
              d_iva10 += it.iva_amount
            end
          end

          d_tot_iva = d_iva5 + d_iva10
          d_tot_ope = items.sum(&:line_total)
          d_tot_gral_ope = d_tot_ope

          new(
            d_sub_exe: d_sub_exe,
            d_sub_exo: d_sub_exo,
            d_sub5: d_sub5,
            d_iva5: d_iva5,
            d_sub10: d_sub10,
            d_iva10: d_iva10,
            d_tot_iva: d_tot_iva,
            d_tot_gral_ope: d_tot_gral_ope,
            d_tot_ope: d_tot_ope,
            d_base_grav5: d_sub5,
            d_base_grav10: d_sub10
          )
        end

        def initialize(d_sub_exe:, d_sub_exo:, d_sub5:, d_iva5:, d_sub10:, d_iva10:,
                       d_tot_iva:, d_tot_gral_ope:, d_tot_ope:, d_base_grav5:, d_base_grav10:)
          @d_sub_exe = d_sub_exe
          @d_sub_exo = d_sub_exo
          @d_sub5 = d_sub5
          @d_iva5 = d_iva5
          @d_sub10 = d_sub10
          @d_iva10 = d_iva10
          @d_tot_iva = d_tot_iva
          @d_tot_gral_ope = d_tot_gral_ope
          @d_tot_ope = d_tot_ope
          @d_base_grav5 = d_base_grav5
          @d_base_grav10 = d_base_grav10
        end

        def to_h
          {
            dSubExe: d_sub_exe,
            dSubExo: d_sub_exo,
            dSub5: d_sub5,
            dIVA5: d_iva5,
            dSub10: d_sub10,
            dIVA10: d_iva10,
            dTotIVA: d_tot_iva,
            dTotGralOpe: d_tot_gral_ope,
            dTotOpe: d_tot_ope,
            dBaseGrav5: d_base_grav5,
            dBaseGrav10: d_base_grav10
          }
        end
      end
    end
  end
end

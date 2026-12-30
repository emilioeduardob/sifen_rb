# frozen_string_literal: true

module SifenRb
  # Datos del emisor que faltan para poder emitir, en español y listos para mostrar.
  # Recibe los campos de SifenRb::Issuer sueltos, porque todavía pueden estar incompletos.
  module IssuerChecks
    module_function

    def missing(ruc:, ruc_check_digit:, taxpayer_type:, address:, department_code:, city_code:, email:, phone:, economic_activities:)
      issues = []
      issues << "RUC con dígito verificador" unless valid_ruc?(ruc, ruc_check_digit)
      issues << "tipo de contribuyente" if Util.blank?(taxpayer_type)
      issues << "dirección" if Util.blank?(address)
      issues << "departamento y ciudad (códigos SIFEN)" if Util.blank?(department_code) || Util.blank?(city_code)
      issues << "correo electrónico" if Util.blank?(email)
      issues << "teléfono" if Util.blank?(phone)
      issues << "al menos una actividad económica" if economic_activities.to_a.empty?
      issues
    end

    def valid_ruc?(ruc, check_digit)
      ruc.to_s.match?(/\A\d{3,8}\z/) && check_digit.to_s == Modulo11.digit(ruc).to_s
    end
  end
end

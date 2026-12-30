# frozen_string_literal: true

require "openssl"
require "base64"

module SifenRb
  # Abre un .p12/.pfx, valida que cumpla lo que SIFEN exige a un certificado de
  # emisor (manual técnico v150 §7.5–§7.9, validaciones AA01–AA07) y extrae los
  # datos que la aplicación puede mostrar. No toca la base ni el disco.
  class Certificate
    class Error < SifenRb::Error; end

    RUC_PATTERN = /\ARUC(\d{3,8})-(\d)\z/
    MIN_KEY_BITS = 2048
    RUC_OID = "2.5.4.5" # serialNumber

    attr_reader :pkcs12

    def self.open(bytes, password)
      new(bytes, password)
    end

    def initialize(bytes, password)
      raise Error, "El archivo del certificado está vacío" if bytes.nil? || bytes.empty?

      @pkcs12 = OpenSSL::PKCS12.new(bytes, password.to_s)
      raise Error, "El archivo no contiene un certificado" if certificate.nil?
      raise Error, "El archivo no contiene la clave privada" if private_key.nil?
    rescue OpenSSL::PKCS12::PKCS12Error
      raise Error, "No se pudo abrir el certificado: archivo inválido o contraseña incorrecta"
    end

    def certificate = @pkcs12.certificate
    def private_key = @pkcs12.key
    def ca_certificates = Array(@pkcs12.ca_certs)

    def subject = certificate.subject.to_s(OpenSSL::X509::Name::RFC2253)
    def serial = certificate.serial.to_s(16).upcase
    def not_before = certificate.not_before
    def not_after = certificate.not_after
    def fingerprint = OpenSSL::Digest::SHA256.hexdigest(certificate.to_der).scan(/../).join(":").upcase
    def expired?(now = Time.now) = not_after < now
    def not_yet_valid?(now = Time.now) = not_before > now

    # RUC tal como figura en el certificado: "RUC80012345-6" -> ["80012345", "6"].
    # Persona jurídica: Subject serialNumber. Persona física (también quien firma por una
    # empresa): SubjectAlternativeName, y el Subject serialNumber trae su cédula ("CI…").
    def ruc_parts
      @ruc_parts ||= begin
        match = [ subject_serial_number, san_serial_number ].filter_map { |raw| RUC_PATTERN.match(raw.to_s.strip) }.first
        match && [ match[1], match[2] ]
      end
    end

    def ruc = ruc_parts && "#{ruc_parts[0]}-#{ruc_parts[1]}"

    def key_bits = private_key.respond_to?(:n) ? private_key.n.num_bits : 0

    def client_auth? = extended_key_usage.include?("clientAuth")

    def digital_signature?
      usage = extension("keyUsage")
      usage.nil? || usage.value.include?("Digital Signature")
    end

    # Problemas que SIFEN rechazaría; lista vacía = certificado utilizable.
    def problems(now = Time.now)
      list = []
      list << "El certificado está vencido (venció el #{not_after.strftime('%d/%m/%Y')})" if expired?(now)
      list << "El certificado todavía no está vigente" if not_yet_valid?(now)
      list << "La clave debe ser RSA de #{MIN_KEY_BITS} bits o más" if key_bits < MIN_KEY_BITS
      list << "El certificado no permite firma digital" unless digital_signature?
      list << "El certificado no tiene el uso de clave «clientAuth» que exige SIFEN para la conexión TLS" unless client_auth?
      list << "El certificado no informa el RUC (formato RUC12345678-9 en serialNumber)" if ruc_parts.nil?
      list
    end

    def metadata
      {
        certificate_subject: subject,
        certificate_ruc: ruc,
        certificate_serial: serial,
        certificate_fingerprint: fingerprint,
        certificate_not_before: not_before,
        certificate_not_after: not_after
      }
    end

    private

    def extension(oid_name)
      certificate.extensions.find { |ext| ext.oid == oid_name }
    end

    def extended_key_usage
      ext = extension("extendedKeyUsage")
      ext ? ext.value.split(/,\s*/).map { |v| v.sub(/\ATLS Web Client Authentication\z/, "clientAuth") } : []
    end

    def subject_serial_number
      certificate.subject.to_a.find { |name, _value, _type| name == "serialNumber" || name == RUC_OID }&.at(1)
    end

    def san_serial_number
      san = extension("subjectAltName")
      return unless san

      san.value.to_s[/RUC\d{3,8}-\d/]
    end
  end
end

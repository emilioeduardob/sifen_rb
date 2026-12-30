# Genera certificados .p12 autofirmados en memoria para los specs de SIFEN; nunca se
# versiona un certificado real.
module SifenCertificates
  def build_p12(password: "secret", ruc: "RUC80012345-0", bits: 2048, client_auth: true,
                digital_signature: true, san_ruc: nil, not_before: (Time.now - 86_400), not_after: (Time.now + 365 * 86_400))
    key = OpenSSL::PKey::RSA.new(bits)
    subject = [ [ "CN", "EMPRESA DE PRUEBA S.A." ], [ "C", "PY" ] ]
    subject << [ "serialNumber", ruc ] if ruc
    name = OpenSSL::X509::Name.new(subject)

    cert = OpenSSL::X509::Certificate.new
    cert.version = 2
    cert.serial = rand(1..2**32)
    cert.subject = name
    cert.issuer = name
    cert.public_key = key.public_key
    cert.not_before = not_before
    cert.not_after = not_after

    factory = OpenSSL::X509::ExtensionFactory.new(cert, cert)
    cert.add_extension(factory.create_extension("keyUsage", "digitalSignature,nonRepudiation", true)) if digital_signature
    cert.add_extension(factory.create_extension("extendedKeyUsage", "clientAuth,emailProtection")) if client_auth
    if san_ruc
      factory.config = OpenSSL::Config.parse("[san_dir]\ntitle=PRESIDENTE\nserialNumber=#{san_ruc}\n")
      cert.add_extension(factory.create_extension("subjectAltName", "email:firmante@example.com,dirName:san_dir"))
    end
    cert.sign(key, OpenSSL::Digest.new("SHA256"))

    OpenSSL::PKCS12.create(password, "test", key, cert).to_der
  end
end

RSpec.configure { |config| config.include SifenCertificates }

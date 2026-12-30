# frozen_string_literal: true

require_relative "lib/sifen_rb/version"

Gem::Specification.new do |spec|
  spec.name          = "sifen_rb"
  spec.version       = SifenRb::VERSION
  spec.summary       = "Facturación electrónica de Paraguay (SIFEN, DNIT)"
  spec.description   = "CDC, XML, firma, QR, validación contra XSD, web services SOAP, eventos, lotes y KuDE de SIFEN, sin depender de Rails."
  spec.authors       = [ "Cesta contributors" ]
  spec.homepage      = "https://github.com/emilioeduardob/sifen_rb"
  spec.license       = "MIT"
  spec.required_ruby_version = ">= 3.2"

  spec.metadata["source_code_uri"] = spec.homepage

  spec.files         = Dir.chdir(__dir__) { Dir["lib/**/*.{rb,xsd,md}"] + [ "README.md" ] }
  spec.require_paths = [ "lib" ]

  spec.add_dependency "base64", ">= 0.1"
  spec.add_dependency "bigdecimal", ">= 3.0"
  spec.add_dependency "nokogiri", ">= 1.15"
  spec.add_dependency "rubyzip", ">= 2.3"
  spec.add_dependency "tzinfo", ">= 2.0"

  spec.add_development_dependency "prawn", "~> 2.4"
  spec.add_development_dependency "rake"
  spec.add_development_dependency "rqrcode", ">= 2.0"
  spec.add_development_dependency "rspec", "~> 3.12"
end

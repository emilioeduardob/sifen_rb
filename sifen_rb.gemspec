# frozen_string_literal: true

require_relative "lib/sifen_rb/version"

Gem::Specification.new do |spec|
  spec.name          = "sifen_rb"
  spec.version       = SifenRb::VERSION
  spec.summary       = "Ruby client for Paraguay's SIFEN electronic invoicing"
  spec.description   = "Framework-agnostic XML builder, CDC, xmldsig signing, and SET/SIFEN HTTP client for Paraguay electronic tax documents (DE)."
  spec.authors       = ["Cesta contributors"]
  spec.email         = ["support@example.com"]
  spec.homepage       = "https://github.com/example/sifen_rb"
  spec.license       = "MIT"
  spec.required_ruby_version = ">= 3.1"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage

  spec.files = Dir.chdir(__dir__) do
    tracked = `git ls-files -z 2>/dev/null`.split("\x0").reject { |f| f.match?(%r{^(spec|\.git)/}) }
    tracked.any? ? tracked : (Dir["lib/**/*"] + ["README.md", "sifen_rb.gemspec"]).select { |f| File.file?(f) }
  end
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "nokogiri", ">= 1.15"

  spec.add_development_dependency "rspec", "~> 3.12"
  spec.add_development_dependency "simplecov", "~> 0.22"
  spec.add_development_dependency "webmock", "~> 3.23"
end

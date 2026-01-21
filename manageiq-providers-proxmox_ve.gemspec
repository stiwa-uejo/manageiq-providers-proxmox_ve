# coding: utf-8

lib = File.expand_path('lib', __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require 'manageiq/providers/proxmox_ve/version'

Gem::Specification.new do |spec|
  spec.name          = "manageiq-providers-proxmox_ve"
  spec.version       = ManageIQ::Providers::ProxmoxVe::VERSION
  spec.authors       = ["ManageIQ Authors"]

  spec.summary       = "ManageIQ plugin for the Proxmox Ve provider."
  spec.description   = "ManageIQ plugin for the Proxmox Ve provider."
  spec.homepage      = "https://github.com/ManageIQ/manageiq-providers-proxmox_ve"
  spec.license       = "Apache-2.0"

  spec.files         = `git ls-files -z`.split("\x0").reject { |f| f.match(%r{^(test|spec|features)/}) }
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "pve-sdk-ruby"
  spec.add_development_dependency "manageiq-style"
  spec.add_development_dependency "simplecov",  ">= 0.21.2"
end

# frozen_string_literal: true

require_relative 'lib/lich_lode/install'

Gem::Specification.new do |spec|
  # rubygems.org has an unrelated gem called lode, so this one is lich-lode.
  spec.name = 'lich-lode'
  spec.version = LichLode::Install.version
  spec.authors = ['Elanthia Online']
  spec.summary = 'LODE, a one-window display for GemStone IV on Lich 5, and its installer'
  spec.description = <<~TEXT
    LODE, the Lich Omnibus Display Environment, shows the game in one Lich
    WebUI window, beside any frontend or as the only one. This gem carries the
    script and an installer: `lode install` copies it into a Lich install.
  TEXT
  spec.license = 'BSD-3-Clause'
  spec.homepage = 'https://github.com/elanthia-online/lode'
  spec.metadata = {
    'source_code_uri'       => spec.homepage,
    'rubygems_mfa_required' => 'true',
    # Lich's lich5-update loads this file and calls LichLode::Install.install(lich_dir)
    'lich_install'          => 'lich_lode/install#LichLode::Install'
  }
  # The installer is plain Ruby; any current Ruby runs it, not only Lich's.
  spec.required_ruby_version = '>= 3.0' # rubocop:disable Gemspec/RequiredRubyVersion

  spec.files = Dir.chdir(__dir__) { Dir['lib/**/*.rb', 'exe/*', 'README.md', 'LICENSE', 'NOTICE'] } +
               LichLode::Install.payload_files(File.join(__dir__, 'scripts')).map { |rel| "scripts/#{rel}" }
  spec.bindir = 'exe'
  spec.executables = ['lode']
  spec.require_paths = ['lib']
end

# frozen_string_literal: true

# Lich refuses a package larger than this (lib/common/update/gem_packages.rb).
LICH_MAX_BYTES = 10 * 1024 * 1024

desc 'Build the lich-lode gem into dist/'
task :gem do
  require 'fileutils'
  require 'rubygems/package'
  spec = Gem::Specification.load(File.join(__dir__, 'lich-lode.gemspec'))
  header = File.read(File.join(__dir__, 'scripts', 'lode.lic'))[/^\s*Version:\s*(\S+)/, 1]
  abort "lode.lic's header says #{header}, Lode::VERSION is #{spec.version}" unless header == spec.version.to_s
  FileUtils.mkdir_p(File.join(__dir__, 'dist'))
  Dir.chdir(__dir__) do
    file = Gem::Package.build(spec)
    FileUtils.mv(file, File.join('dist', file))
    size = File.size(File.join('dist', file))
    abort "dist/#{file} is #{size} bytes; Lich takes at most #{LICH_MAX_BYTES}" if size > LICH_MAX_BYTES
    puts "built dist/#{file} (#{spec.files.size} files, #{size / 1024} KB)"
  end
end

desc 'Remove dist/'
task :clean do
  require 'fileutils'
  FileUtils.rm_rf(File.join(__dir__, 'dist'))
end

task default: :gem

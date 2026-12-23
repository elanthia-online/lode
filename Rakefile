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

# The same pictures always make the same bytes: names in order, one fixed
# time, so the checksum in scripts/lode/art/install.rb can be checked by
# anyone who builds the pack again.
desc 'Build the optional art pack into dist/ (ART_DIR=a folder holding the folders of Lode::FULL_ART_DIRS)'
task :art do
  require 'digest'
  require 'fileutils'
  require 'rubygems/package'
  require 'stringio'
  require 'zlib'
  # The time RubyGems stamps on each entry: its own fixed one (1980-01-02),
  # set here for an older RubyGems that would use the current time.
  ENV['SOURCE_DATE_EPOCH'] = '315619200'
  folders = File.read(File.join(__dir__, 'scripts/lode/art/install.rb'))[/FULL_ART_DIRS = %w\[([^\]]+)\]/, 1].split
  dir = ENV.fetch('ART_DIR') { abort "Set ART_DIR to the folder that holds #{folders.join(', ')}." }
  names = folders.flat_map do |d|
    found = Dir.children(File.join(dir, d)).grep(/\A[a-z0-9_-]+\.png\z/).sort
    abort "#{d} has no pictures" if found.empty?
    found.map { |n| "#{d}/#{n}" }
  end
  tar = StringIO.new(+'', 'wb')
  Gem::Package::TarWriter.new(tar) do |t|
    names.each do |n|
      bytes = File.binread(File.join(dir, n))
      t.add_file_simple(n, 0o644, bytes.bytesize) { |io| io.write(bytes) }
    end
  end
  gz = StringIO.new(+'', 'wb')
  z = Zlib::GzipWriter.new(gz, Zlib::BEST_COMPRESSION)
  z.mtime = 1
  z.write(tar.string)
  z.close
  FileUtils.mkdir_p(File.join(__dir__, 'dist'))
  out = File.join(__dir__, 'dist', 'lode-optional-art.tar.gz')
  File.binwrite(out, gz.string)
  puts "built #{out}: #{names.size} pictures, #{gz.string.bytesize} bytes, sha256 #{Digest::SHA256.hexdigest(gz.string)}"
end

desc 'Remove dist/'
task :clean do
  require 'fileutils'
  FileUtils.rm_rf(File.join(__dir__, 'dist'))
end

task default: :gem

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

desc 'Pack a folder of creature pictures into dist/lode-creatures.tar.gz, for the creature-art release'
task :creature_art, [:folder] do |_, args|
  require 'fileutils'
  require 'stringio'
  require_relative 'scripts/lode/feeds/creature_art'
  art = Lode::CreatureArt
  pics = Dir.glob('*.png', base: args[:folder] || abort('rake "creature_art[folder of pictures]"')).sort
  abort "no pictures in #{args[:folder]}" if pics.empty?
  # The same pictures always make the same file, so nobody downloads a set they have.
  ENV['SOURCE_DATE_EPOCH'] = '1'
  out = StringIO.new(String.new(encoding: Encoding::BINARY))
  Zlib::GzipWriter.wrap(out, Zlib::BEST_COMPRESSION) do |gz|
    gz.mtime = 1
    Gem::Package::TarWriter.new(gz) do |tar|
      about = File.binread(File.join(__dir__, 'NOTICE')).delete("\r")
      tar.add_file_simple(art::ABOUT, 0o644, about.bytesize) { |io| io.write(about) }
      pics.each do |name|
        png = File.binread(File.join(args[:folder], name))
        abort "#{name}: save it with a palette (8-bit), as it is several times smaller" unless png.byteslice(24, 2) == "\x08\x03".b
        tar.add_file_simple(name, 0o644, png.bytesize) { |io| io.write(png) }
      end
    end
    gz.finish
  end
  art.unpack(out.string) # as LODE does before it takes one
  FileUtils.mkdir_p(File.join(__dir__, 'dist'))
  File.binwrite(File.join(__dir__, 'dist', art::PACK), out.string)
  puts "built dist/#{art::PACK} (#{pics.size} pictures, #{out.string.bytesize / 1024} KB)"
end

desc 'Pack a folder of redrawn maps (maps/*.png and rooms/*.json) into dist/lode-maps.tar.gz, for the regional-maps release'
task :map_pack, [:folder] do |_, args|
  require 'fileutils'
  require 'stringio'
  require_relative 'scripts/lode/feeds/creature_art'
  require_relative 'scripts/lode/feeds/map_pack'
  pack = Lode::MapPack
  from = args[:folder] || abort('rake "map_pack[folder]"')
  files = Dir.glob('{maps/*.png,rooms/*.json}', base: from).sort
  abort "no maps in #{from}" if files.empty?
  ENV['SOURCE_DATE_EPOCH'] = '1' # the same maps always make the same file
  out = StringIO.new(String.new(encoding: Encoding::BINARY))
  Zlib::GzipWriter.wrap(out, Zlib::BEST_COMPRESSION) do |gz|
    gz.mtime = 1
    Gem::Package::TarWriter.new(gz) do |tar|
      about = File.binread(File.join(__dir__, 'NOTICE-MAPS')).delete("\r")
      tar.add_file_simple(pack::ABOUT, 0o644, about.bytesize) { |io| io.write(about) }
      files.each do |name|
        data = File.binread(File.join(from, name))
        abort "#{name}: save it with a palette (8-bit), as it is several times smaller" if name.end_with?('.png') && data.byteslice(24, 2) != "\x08\x03".b
        tar.add_file_simple(name, 0o644, data.bytesize) { |io| io.write(data) }
      end
    end
    gz.finish
  end
  maps, = pack.survey(out.string) # as LODE does before it takes one
  FileUtils.mkdir_p(File.join(__dir__, 'dist'))
  File.binwrite(File.join(__dir__, 'dist', pack::PACK), out.string)
  puts "built dist/#{pack::PACK} (#{maps.size} maps, #{out.string.bytesize / 1024} KB)"
end

desc 'Remove dist/'
task :clean do
  require 'fileutils'
  FileUtils.rm_rf(File.join(__dir__, 'dist'))
end

task default: :gem

# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'

# The lich-lode gem's installer: copies the script the gem carries into a
# Lich install, and takes it out again. Ordinary Ruby that never loads Lich.
# Lich's lich5-update calls LichLode::Install.install; `exe/lode` is its
# command line.
module LichLode
  # Install, upgrade, uninstall and report on LODE in a Lich directory.
  #
  # What was installed is recorded in a manifest beside the files, so an
  # upgrade removes a file a newer version dropped and an uninstall removes
  # exactly what was put there. A file the player changed is copied to
  # data/lode/replaced/ before it is replaced or removed. Nothing else under
  # data/ is touched.
  module Install
    # The paths under `scripts/` that make up an install.
    PAYLOAD = %w[lode.lic lode].freeze

    # Where the manifest is kept, relative to Lich's `scripts/`.
    MANIFEST = 'lode/.install-manifest.json'

    # Where a player's changed files are kept, relative to the Lich folder.
    REPLACED = 'data/lode/replaced'

    # Directory names a Lich install usually has, for .candidates.
    LICH_NAMES = %w[Lich5 lich5 Lich lich].freeze

    # Raised for anything the command line should report and stop on.
    class Error < StandardError; end

    module_function

    # @return [String] the `scripts/` directory this gem carries
    def payload_root = File.expand_path('../../scripts', __dir__)

    # @param root [String] a `scripts/` directory
    # @return [Array<String>] every file of the install, relative and sorted
    def payload_files(root = payload_root)
      files = PAYLOAD.flat_map do |entry|
        path = File.join(root, entry)
        next [entry] if File.file?(path)

        Dir.glob('**/*', base: path).select { |rel| File.file?(File.join(path, rel)) }.map { |rel| "#{entry}/#{rel}" }
      end
      (files - [MANIFEST]).sort
    end

    # @param root [String] a `scripts/` directory
    # @return [String] the version it carries, from Lode::VERSION
    def version(root = payload_root)
      File.read(File.join(root, 'lode', 'version.rb'))[/VERSION\s*=\s*'([^']+)'/, 1] or raise Error, 'cannot read Lode::VERSION'
    end

    # @param root [String] a `scripts/` directory
    # @return [String] the Lich version lode.lic's header requires
    def required_lich(root = payload_root)
      File.read(File.join(root, 'lode.lic'))[/required:\s*Lich\s*>=\s*(\d+(?:\.\d+)*)/i, 1] or raise Error, 'cannot read the required Lich version'
    end

    # @param dir [String]
    # @return [Boolean] whether it looks like a Lich install
    def lich?(dir)
      File.file?(File.join(dir, 'lich.rbw')) && File.directory?(File.join(dir, 'scripts'))
    end

    # @param dir [String] a Lich directory
    # @return [String, nil] its LICH_VERSION, or nil when it cannot be read
    def lich_version(dir)
      path = File.join(dir, 'lib', 'version.rb')
      File.file?(path) ? File.read(path)[/LICH_VERSION\s*=\s*['"]([^'"]+)['"]/, 1] : nil
    end

    # Whether a Lich is new enough. A beta counts as the release it leads to,
    # because the beta already has what LODE needs.
    #
    # @param dir [String] a Lich directory
    # @param root [String] a `scripts/` directory
    # @return [Boolean, nil] nil when the version is unknown
    def lich_supported?(dir, root = payload_root)
      found = lich_version(dir)
      return unless found && Gem::Version.correct?(found)

      Gem::Version.new(found).release >= Gem::Version.new(required_lich(root))
    end

    # @param home [String] the user's home directory
    # @param drives [Array<String>] drive roots to look under (Windows)
    # @return [Array<String>] places a Lich install is usually found
    def candidates(home: Dir.home, drives: windows_drives)
      roots = [home, File.join(home, 'Documents'), File.join(home, 'Desktop')] + drives
      roots.product(LICH_NAMES).map { |(root, name)| File.join(root, name) }.uniq
    end

    # @return [Array<String>] the drive roots that exist, C: to Z:, on Windows
    def windows_drives
      return [] unless Gem.win_platform?

      ('C'..'Z').map { |letter| "#{letter}:/" }.select { |root| File.directory?(root) }
    end

    # The Lich directory to install into.
    #
    # @param explicit [String, nil] --lich-dir, which must be a Lich install
    # @param env [String, nil] LICH_DIR, likewise
    # @param candidates [Array<String>] places to look otherwise
    # @return [String]
    # @raise [Error] when none is found, or several are and none was named
    def find_lich(explicit: nil, env: ENV.fetch('LICH_DIR', nil), candidates: self.candidates)
      [[explicit, '--lich-dir'], [env, 'LICH_DIR']].each do |(dir, source)|
        next if dir.nil? || dir.empty?
        raise Error, "#{source} #{dir} is not a Lich install (no lich.rbw and scripts/)" unless lich?(dir)

        return File.expand_path(dir)
      end
      found = candidates.select { |dir| lich?(dir) }.uniq { |dir| File.realpath(dir) }.map { |dir| File.expand_path(dir) }
      return found.first if found.size == 1
      raise Error, 'no Lich install found; name it with --lich-dir <path>' if found.empty?

      raise Error, "several Lich installs found (#{found.join(', ')}); name one with --lich-dir <path>"
    end

    # What is recorded as installed. The file is only data: an entry that
    # names anything but LODE's own files is dropped, so no command can be
    # led to another file by it.
    #
    # @param lich_dir [String] a Lich directory
    # @return [Hash, nil] 'version' and 'files' (path => digest), or nil when
    #   nothing readable is recorded
    def manifest(lich_dir)
      path = File.join(lich_dir, 'scripts', MANIFEST)
      return unless File.file?(path)

      record = JSON.parse(File.read(path, encoding: 'UTF-8'))
      files = record['files'] if record.is_a?(Hash)
      return unless files.is_a?(Hash) && files.values.all?(String)

      { 'version' => record['version'].to_s, 'files' => files.select { |rel, _| own_path?(rel) } }
    rescue JSON::ParserError, EncodingError
      nil
    end

    # @param rel [String] a path from a manifest
    # @return [Boolean] whether it can only be one of LODE's own files
    def own_path?(rel)
      return true if rel == 'lode.lic'
      return false if rel == MANIFEST || rel.match?(/[\\:\x00-\x1f]/)

      first, *rest = rel.split('/', -1)
      first == 'lode' && rest.any? && rest.none? { |part| part.empty? || part.match?(/\A\.+\z|[. ]\z/) }
    end

    # Copy the script into Lich, replacing an earlier install.
    #
    # The manifest is written last, so an install that fails still has the old
    # one and can be run again; lich5-update does so at the next login.
    #
    # @param lich_dir [String] a Lich directory
    # @param root [String] a `scripts/` directory to install from
    # @return [Hash] :version, :copied and :removed (relative paths), and
    #   :saved (where the player's changed files were copied)
    def install(lich_dir, root: payload_root)
      raise Error, "#{lich_dir} is not a Lich install" unless lich?(lich_dir)

      new_version = version(root)
      files = payload_files(root)
      digests = files.to_h { |rel| [rel, digest(File.join(root, rel))] }
      old = manifest(lich_dir)&.fetch('files') || {}
      stale = old.keys - files
      scripts = File.join(lich_dir, 'scripts')
      saved = save_changed(lich_dir, files + stale, old, digests)
      replace_all(root, scripts, files)
      stale.each { |rel| FileUtils.rm_f(File.join(scripts, rel)) }
      prune(scripts, stale)
      write_manifest(File.join(scripts, MANIFEST), 'version' => new_version, 'files' => digests)
      { version: new_version, copied: files, removed: stale, saved: saved }
    end

    # Remove exactly what the manifest says was installed.
    #
    # @param lich_dir [String] a Lich directory
    # @return [Array<String>] the relative paths removed
    # @raise [Error] when nothing readable is recorded
    def uninstall(lich_dir)
      record = manifest(lich_dir) or raise Error, "no LODE install recorded in #{lich_dir}"
      scripts = File.join(lich_dir, 'scripts')
      files = record['files']
      save_changed(lich_dir, files.keys, files)
      files.each_key { |rel| FileUtils.rm_f(File.join(scripts, rel)) }
      FileUtils.rm_f(File.join(scripts, MANIFEST))
      prune(scripts, files.keys + [MANIFEST])
      files.keys
    end

    # What is installed, and whether the files are still as installed.
    #
    # @param lich_dir [String] a Lich directory
    # @return [Hash, nil] :version, :missing and :changed (relative paths),
    #   or nil when nothing readable is recorded
    def check(lich_dir)
      record = manifest(lich_dir) or return nil
      scripts = File.join(lich_dir, 'scripts')
      missing, present = record['files'].partition { |(rel, _)| !File.file?(File.join(scripts, rel)) }
      changed = present.reject { |(rel, was)| digest(File.join(scripts, rel)) == was }
      { version: record['version'], missing: missing.map(&:first), changed: changed.map(&:first) }
    end

    # Copy the player's changed files aside before any of them is touched.
    #
    # @param rels [Array<String>] files about to be replaced or removed
    # @param old [Hash] path => digest the last install recorded
    # @param new [Hash] path => digest about to be installed
    # @return [Array<String>] the absolute paths of the copies
    def save_changed(lich_dir, rels, old, new = {})
      scripts = File.join(lich_dir, 'scripts')
      changed = rels.select do |rel|
        path = File.join(scripts, rel)
        File.file?(path) && ![old[rel], new[rel]].include?(digest(path))
      end
      return [] if changed.empty?

      folder = replaced_folder(lich_dir)
      changed.map do |rel|
        copy = File.join(folder, rel)
        FileUtils.mkdir_p(File.dirname(copy))
        FileUtils.cp(File.join(scripts, rel), copy, preserve: true)
        copy
      end
    end

    # @return [String] a new, empty folder for one install's copies
    def replaced_folder(lich_dir)
      base = File.expand_path(REPLACED, lich_dir)
      FileUtils.mkdir_p(base)
      stamp = Time.now.strftime('%Y%m%d-%H%M%S')
      (1..).each do |n|
        folder = File.join(base, n == 1 ? stamp : "#{stamp}-#{n}")
        Dir.mkdir(folder)
        return folder
      rescue Errno::EEXIST
        next
      end
    end

    # Copy every new file beside the one it replaces, then rename them all.
    # A copy that fails (a full disk, say) changes nothing, so the version in
    # use stays whole.
    def replace_all(root, scripts, files)
      parts = files.to_h { |rel| [File.join(scripts, "#{rel}.new-part"), File.join(scripts, rel)] }
      files.zip(parts.keys) do |rel, part|
        FileUtils.mkdir_p(File.dirname(part))
        FileUtils.cp(File.join(root, rel), part)
      end
      parts.each { |part, target| File.rename(part, target) }
    ensure
      parts&.each_key { |part| FileUtils.rm_f(part) }
    end

    def write_manifest(path, record)
      part = "#{path}.part"
      File.binwrite(part, JSON.pretty_generate(record))
      File.rename(part, path)
    end

    def digest(path) = Digest::SHA256.file(path).hexdigest

    # Remove the folders an install left empty, deepest first.
    def prune(scripts, rels)
      dirs = rels.flat_map do |rel|
        parts = rel.split('/')[0...-1]
        (1..parts.size).map { |n| parts.first(n).join('/') }
      end
      dirs.uniq.sort_by { |dir| -dir.count('/') }.each do |dir|
        path = File.join(scripts, dir)
        Dir.rmdir(path) if File.directory?(path) && Dir.empty?(path)
      end
    end
  end
end

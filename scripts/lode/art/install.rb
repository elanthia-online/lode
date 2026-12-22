# The full color line art: an optional download of about 6 MB from LODE's
# GitHub release (;lode art install, or SETTINGS). The black and white and
# color line art is drawn on first run and needs none of this.

require 'digest'
require 'net/http'
require 'rubygems/package'
require 'stringio'
require 'zlib'

module Lode
  # The pack on the release page. A new pack gets a new tag, so a file once
  # published never changes under its checksum.
  FULL_ART = { tag: 'art-1', file: 'lode-full-color-line-art.tar.gz',
               sha256: '6a8a8be4e36426393abae5728ac61a04e63f933662a96c03aaf6144d7fe10511', bytes: 6_258_567 }.freeze
  FULL_ART_URL = "https://github.com/elanthia-online/lode/releases/download/#{FULL_ART[:tag]}/#{FULL_ART[:file]}".freeze
  FULL_ART_DIRS = %w[full1line hotfull1line].freeze
  # The only names the pack may hold: a picture in one of the two folders.
  FULL_ART_ENTRY = %r{\A(?:full1line|hotfull1line)/[a-z0-9_-]+\.png\z}
  FULL_ART_MAX_FILE = 512 * 1024
  FULL_ART_REDIRECTS = 5

  def self.full_art_dir = File.join(DATA_DIR, 'lode')

  def self.full_art_installed?(dir = full_art_dir)
    FULL_ART_DIRS.all? { |d| !Dir[File.join(dir, d, '*.png')].empty? }
  end

  def self.full_art_busy? = @full_art_job&.alive? ? true : false

  # ;lode art install|remove (no word: whether it is installed).
  def self.art_command(word)
    case word.to_s.downcase
    when 'install' then full_art_install
    when 'remove' then full_art_remove
    else
      msg(full_art_installed? ? 'The full color line art is installed. ;lode art remove takes it away.' :
          "The full color line art is not installed. ;lode art install downloads it (about #{full_art_size}); " \
          'with the window open, use the box in SETTINGS or type ;force lode art install.')
    end
  end

  # SETTINGS' box: the download runs beside the window, which carries on.
  # shown is what the box showed when SETTINGS opened: a box left as it was
  # does nothing, even if the art came or went in the meantime.
  def self.full_art_want(on, shown: nil)
    return if on == shown || on == full_art_installed? || full_art_busy?

    @full_art_job = Thread.new { on ? full_art_install : full_art_remove }
  end

  def self.full_art_size = FULL_ART[:bytes].positive? ? "#{(FULL_ART[:bytes] / 1024.0 / 1024).round(1)} MB" : '6 MB'

  # Downloads the pack, checks it against its checksum, and puts its two
  # folders in data/lode. Both folders change or neither does.
  # @return [Boolean] true when it was installed
  def self.full_art_install(dir = full_art_dir, fetch: method(:full_art_fetch))
    msg "Downloading the full color line art (#{full_art_size})..."
    body = fetch.call(FULL_ART_URL)
    sum = Digest::SHA256.hexdigest(body)
    unless sum == FULL_ART[:sha256]
      msg 'The download did not match the art LODE expects, so nothing was installed. Try again later.'
      return false
    end

    full_art_unpack(body, dir)
    full_art_refresh(dir)
    msg 'The full color line art is installed. Pick Full color under Color of the icons (SETTINGS, or right-click a part).'
    true
  rescue StandardError => e
    msg "The full color line art was not installed: #{e.message}"
    false
  end

  # @return [Boolean] true when there was art to take away
  def self.full_art_remove(dir = full_art_dir)
    had = FULL_ART_DIRS.select { |d| File.directory?(File.join(dir, d)) }
    had.each { |d| FileUtils.rm_rf(File.join(dir, d)) }
    full_art_refresh(dir)
    msg(had.empty? ? 'The full color line art was not installed.' : 'The full color line art is removed. Statuses in full color show the color line art.')
    !had.empty?
  rescue SystemCallError => e
    msg "The full color line art could not all be removed: #{e.message}"
    false
  end

  # @return [String] the file's bytes
  def self.full_art_fetch(url, hops = FULL_ART_REDIRECTS)
    uri = URI(url)
    raise ArgumentError, 'the download must use https' unless uri.is_a?(URI::HTTPS)

    limit = [FULL_ART[:bytes], 4 * 1024 * 1024].max * 2
    Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 15, read_timeout: 60) do |http|
      http.request(Net::HTTP::Get.new(uri)) do |res|
        case res
        when Net::HTTPRedirection
          raise 'too many redirects' if hops <= 0

          return full_art_fetch(URI.join(url, res['location']).to_s, hops - 1)
        when Net::HTTPSuccess
          body = +''
          res.read_body do |chunk|
            body << chunk
            raise 'the download is larger than the art can be' if body.bytesize > limit
          end
          return body
        else raise "#{uri.host} answered #{res.code}"
        end
      end
    end
  end

  # Unpacks into folders beside the old ones, then swaps both in. A swap cut
  # short puts every old folder back.
  def self.full_art_unpack(body, dir)
    full_art_sweep(dir)
    stage = File.join(dir, ".full-art.#{Process.pid}.part")
    FULL_ART_DIRS.each { |d| FileUtils.mkdir_p(File.join(stage, d)) }
    count = Hash.new(0)
    Zlib::GzipReader.wrap(StringIO.new(body)) do |gz|
      Gem::Package::TarReader.new(gz).each do |entry|
        next if entry.directory? && FULL_ART_DIRS.include?(entry.full_name.chomp('/'))
        raise "the pack holds #{entry.full_name}, which is not art" unless entry.file? && FULL_ART_ENTRY.match?(entry.full_name)
        raise "#{entry.full_name} is too large" if entry.header.size > FULL_ART_MAX_FILE

        File.binwrite(File.join(stage, entry.full_name), entry.read || '')
        count[entry.full_name[%r{\A[^/]+}]] += 1
      end
    end
    empty = FULL_ART_DIRS.reject { |d| count[d].positive? }
    raise "the pack has no pictures for #{empty.join(' or ')}" unless empty.empty?

    full_art_swap(stage, dir)
    count.values.sum
  ensure
    FileUtils.rm_rf(stage) if stage
  end

  def self.full_art_swap(stage, dir)
    moved = []
    FULL_ART_DIRS.each do |d|
      place = File.join(dir, d)
      old = "#{place}.old.#{Process.pid}"
      File.rename(place, old) if File.directory?(place)
      moved << [place, old]
      File.rename(File.join(stage, d), place)
    end
    moved.each { |_place, old| FileUtils.rm_rf(old) }
  rescue SystemCallError
    moved.each do |place, old|
      next unless File.directory?(old)

      FileUtils.rm_rf(place)
      File.rename(old, place)
    end
    raise
  end

  # What a run stopped part way left: its unpacked pictures, and any old
  # folder it had set aside, which goes back if its place is empty.
  def self.full_art_sweep(dir)
    Dir.glob(File.join(dir, '.full-art.*.part')).each { |p| FileUtils.rm_rf(p) }
    FULL_ART_DIRS.each do |d|
      place = File.join(dir, d)
      Dir.glob("#{place}.old.*").sort.each do |old|
        File.directory?(place) ? FileUtils.rm_rf(old) : File.rename(old, place)
      end
    end
  end

  # An open window shows the new pictures from its next draw.
  def self.full_art_refresh(dir)
    return unless art.is_a?(Hash)

    self.art = art.merge(full: BwArt.found_full(dir), hot_full: HotArt.found_full(dir))
  end
end

# The optional art: the icon art (statuses, hotbars, the feed pictures and
# the lich dolls), the full color line art and the two plain dolls, from
# LODE's GitHub release (;lode art install, or SETTINGS). The black and
# white and color line art, the race dolls and the hair are drawn on first
# run and need none of this.

require 'digest'
require 'net/http'
require 'rubygems/package'
require 'stringio'
require 'zlib'

module Lode
  # The pack on the release page. A new pack gets a new tag, so a file once
  # published never changes under its checksum.
  FULL_ART = { tag: 'art-2', file: 'lode-optional-art.tar.gz',
               sha256: '3dad9e0cf426c45209f3388bab92fae944f3bc3dd2bb3a274e162fd5243ba76f', bytes: 20_876_416 }.freeze
  FULL_ART_URL = "https://github.com/elanthia-online/lode/releases/download/#{FULL_ART[:tag]}/#{FULL_ART[:file]}".freeze
  FULL_ART_DIRS = %w[lich bw1 hotbar1 full1 hotfull1 msg1/icons msg1/full full1line hotfull1line msg1/fullline doll].freeze
  # The only names the pack may hold: a picture in one of its folders.
  FULL_ART_ENTRY = %r{\A(?:#{FULL_ART_DIRS.map { |d| Regexp.escape(d) }.join('|')})/[a-z0-9_-]+\.png\z}
  FULL_ART_MAX_FILE = 2 * 1024 * 1024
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
      msg(full_art_installed? ? 'The optional art (icon art, full color line art and the plain dolls) is installed. ;lode art remove takes it away.' :
          "The optional art (icon art, full color line art and the plain dolls) is not installed. ;lode art install downloads it (about #{full_art_size}); " \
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

  def self.full_art_size = FULL_ART[:bytes].positive? ? "#{(FULL_ART[:bytes] / 1024.0 / 1024).round(1)} MB" : '20 MB'

  # Downloads the pack, checks it against its checksum, and puts its
  # folders in data/lode. Every folder changes or none does.
  # @return [Boolean] true when it was installed
  def self.full_art_install(dir = full_art_dir, fetch: method(:full_art_fetch))
    msg "Downloading the optional art (#{full_art_size})..."
    body = fetch.call(FULL_ART_URL)
    sum = Digest::SHA256.hexdigest(body)
    unless sum == FULL_ART[:sha256]
      msg 'The download did not match the art LODE expects, so nothing was installed. Try again later.'
      return false
    end

    full_art_unpack(body, dir)
    full_art_refresh(dir)
    msg 'The optional art is installed: the plain and lich dolls are in the doll menu. The toolbar button that reads LINE ART ' \
        'turns to ICON ART, and the one that reads COLOR to FULL COLOR (or for one part: right-click it, Text style...).'
    true
  rescue StandardError => e
    msg "The optional art was not installed: #{e.message}"
    false
  end

  # @return [Boolean] true when there was art to take away
  def self.full_art_remove(dir = full_art_dir)
    full_art_sweep(dir) # an install cut short: its old folders, and what is yours in them
    had = FULL_ART_DIRS.select { |d| File.directory?(File.join(dir, d)) }
    had.each do |d|
      place = File.join(dir, d)
      owned = full_art_owned(place, d)
      next FileUtils.rm_rf(place) unless owned

      (owned + [FULL_ART_LIST]).each { |n| FileUtils.rm_f(File.join(place, File.basename(n))) }
      Dir.rmdir(place) if Dir.empty?(place)
    end
    full_art_refresh(dir)
    msg(had.empty? ? 'The optional art was not installed.' : 'The optional art is removed. Icon art shows the line art, and full color the color line art.')
    !had.empty?
  rescue SystemCallError => e
    msg "The optional art could not all be removed: #{e.message}"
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
        next if entry.directory? && (FULL_ART_DIRS + ['msg1']).include?(entry.full_name.chomp('/'))
        raise "the pack holds #{entry.full_name}, which is not art" unless entry.file? && FULL_ART_ENTRY.match?(entry.full_name)
        raise "#{entry.full_name} is too large" if entry.header.size > FULL_ART_MAX_FILE

        File.binwrite(File.join(stage, entry.full_name), entry.read || '')
        count[File.dirname(entry.full_name)] += 1
      end
    end
    empty = FULL_ART_DIRS.reject { |d| count[d].positive? }
    raise "the pack has no pictures for #{empty.join(' or ')}" unless empty.empty?

    full_art_swap(stage, dir)
    count.values.sum
  ensure
    FileUtils.rm_rf(stage) if stage
  end

  # Each folder's list of the pictures the pack put there. Anything else in
  # the folder (a doll picture of your own) is yours: kept by an install and
  # left by a remove.
  FULL_ART_LIST = '.lode-pack.txt'
  # An install from before the list: the pictures the pack had in a folder
  # you may have added your own to.
  FULL_ART_LEGACY = { 'doll' => %w[male.png female.png] }.freeze

  # @return [Array<String>, nil] the pack's file names in place, nil for every file
  def self.full_art_owned(place, d)
    list = File.join(place, FULL_ART_LIST)
    return File.read(list).split("\n").reject(&:empty?) if File.file?(list)

    FULL_ART_LEGACY[d]
  end

  # A copy on its way into a folder, until it is whole.
  FULL_ART_PART = /\A\.lode-keep\.\d+\.tmp\z/

  # Your own files in a folder set aside (old) go into the one in its place.
  # Copied, not moved: a run cut short still finds them in the old folder.
  def self.full_art_keep(old, place, d)
    owned = full_art_owned(old, d) or return # no list: every file in it was the pack's
    pack = File.file?(File.join(place, FULL_ART_LIST)) ? full_art_owned(place, d) : []
    Dir.children(place).grep(FULL_ART_PART).each { |n| FileUtils.rm_f(File.join(place, n)) }
    Dir.children(old).each do |n|
      next if n == FULL_ART_LIST || owned.include?(n) || FULL_ART_PART.match?(n)

      full_art_keep_one(File.join(old, n), File.join(place, n), pack.include?(n))
    end
  end

  # One file or folder of yours. A file arrives under another name and takes
  # its own only when every byte is there, so a copy cut short is never
  # taken for the picture. One already in place stays, and yours goes beside
  # it (name.kept.png) when the two differ; the start of yours and no more
  # is a copy an older run left cut short, and yours replaces it.
  def self.full_art_keep_one(from, to, packs = false)
    if File.directory?(from)
      return full_art_keep_one(from, full_art_beside(from, to)) if File.exist?(to) && !File.directory?(to)

      FileUtils.mkdir_p(to)
      Dir.children(to).grep(FULL_ART_PART).each { |n| FileUtils.rm_f(File.join(to, n)) }
      return Dir.children(from).each { |n| full_art_keep_one(File.join(from, n), File.join(to, n)) unless FULL_ART_PART.match?(n) }
    end
    if File.exist?(to)
      return if File.file?(to) && FileUtils.identical?(from, to)

      to = full_art_beside(from, to) unless !packs && full_art_cut_short?(from, to)
      return unless to
    end
    part = File.join(File.dirname(to), ".lode-keep.#{Process.pid}.tmp")
    FileUtils.cp(from, part, preserve: true)
    File.rename(part, to)
  end

  # @return [Boolean] whether to holds the start of from and no more
  def self.full_art_cut_short?(from, to)
    File.file?(to) && File.binread(from, File.size(to)) == File.binread(to)
  end

  # @return [String, nil] a free name beside to for from, nil with a copy there
  def self.full_art_beside(from, to)
    ext = File.extname(to)
    (1..).each do |i|
      name = "#{to.delete_suffix(ext)}.kept#{i if i > 1}#{ext}"
      return name unless File.exist?(name)
      return nil if File.file?(name) && File.file?(from) && FileUtils.identical?(from, name)
      return name if File.directory?(name) && File.directory?(from)
    end
  end

  # A folder set aside, once what is yours in it is safe. Its list goes
  # last: without it a run cut short here would take the old pack's
  # pictures for yours.
  def self.full_art_drop(old)
    return unless File.directory?(old)

    (Dir.children(old) - [FULL_ART_LIST]).each { |n| FileUtils.rm_rf(File.join(old, n)) }
    FileUtils.rm_rf(old)
  end

  def self.full_art_swap(stage, dir)
    moved = []
    made = [] # the folders (msg1) made to hold one
    FULL_ART_DIRS.each do |d|
      place = File.join(dir, d)
      old = "#{place}.old.#{Process.pid}"
      File.rename(place, old) if File.directory?(place)
      moved << [place, old, d]
      parent = File.dirname(place)
      unless File.directory?(parent)
        FileUtils.mkdir_p(parent)
        made << parent
      end
      File.write(File.join(stage, d, FULL_ART_LIST), "#{Dir.children(File.join(stage, d)).sort.join("\n")}\n")
      File.rename(File.join(stage, d), place)
    end
    moved.each { |place, old, d| full_art_keep(old, place, d) if File.directory?(old) }
    moved.each { |_place, old, _d| full_art_drop(old) }
  rescue SystemCallError
    moved.each do |place, old, _d|
      FileUtils.rm_rf(place) # the new folder, where it got that far
      File.rename(old, place) if File.directory?(old)
    end
    made.reverse_each { |parent| Dir.rmdir(parent) if Dir.empty?(parent) }
    raise
  end

  # What a run stopped part way left: its unpacked pictures, and any old
  # folder it had set aside, which goes back if its place is empty. With a
  # new folder already in its place, your own files in it are kept first.
  def self.full_art_sweep(dir)
    Dir.glob(File.join(dir, '.full-art.*.part')).each { |p| FileUtils.rm_rf(p) }
    FULL_ART_DIRS.each do |d|
      place = File.join(dir, d)
      Dir.glob("#{place}.old.*").sort.each do |old|
        next File.rename(old, place) unless File.directory?(place)

        full_art_keep(old, place, d)
        full_art_drop(old)
      end
    end
  end

  # What the window draws with that the optional art can change.
  # @return [Hash] art's keys for it
  def self.pack_art(dir)
    sets = MSG_SETS.select { |set| File.file?(File.join(dir, MSG_DIR, set, 'death.png')) }
    { lich: LichArt.installed?(dir), hot: HotArt.found(dir), bw: BwArt.found(dir), full: BwArt.found_full(dir),
      hot_full: HotArt.found_full(dir), dolls: silhouettes?(dir), msg: !(sets & %w[icons line]).empty?,
      msg_icons: sets.include?('icons'), msg_sets: sets }
  end

  # An open window shows the new pictures from its next draw.
  def self.full_art_refresh(dir)
    return unless art.is_a?(Hash)

    self.art = art.merge(pack_art(dir))
  end
end

# The creatures' pictures for BATTLE: too many to come with LODE, so they are a
# download of their own, from LODE's page on GitHub, and only when you ask for it.

require 'digest'
require 'fileutils'
require 'json'
require 'net/http'
require 'rubygems/package'
require 'stringio'
require 'zlib'

module Lode
  module CreatureArt
    # One release holds the newest set; its file is replaced as pictures are added.
    # It is a pre-release, so Lich never takes it for a new LODE.
    RELEASE = 'https://api.github.com/repos/elanthia-online/lode/releases/tags/creature-art'.freeze
    PACK = 'lode-creatures.tar.gz'.freeze
    NOTE = 'pack.txt'.freeze # beside the pictures: which set it is, and each picture's check
    ABOUT = 'NOTICE.txt'.freeze # in the file and beside the pictures: that they are AI-generated and unofficial
    AGENT = 'Lich5-lode-pictures/1.0'.freeze
    HOSTS = /\A(?:api\.github\.com|github\.com|[a-z0-9-]+\.githubusercontent\.com)\z/
    NAME = /\A[a-z0-9][a-z0-9_-]{0,79}\.png\z/
    MOST = 150 * 1024 * 1024 # bytes: the whole set, packed or not
    EACH = 1024 * 1024 # one picture
    SIDE = 1024 # and its longest side, in pixels

    @said = nil # how the last try ended
    @step = nil # what it is doing now

    def self.folder = File.join(DATA_DIR, 'lode', BattleArt::FOLDER)
    def self.busy? = @job&.alive? ? true : false

    # @return [Hash] none: no pictures at all, busy: what it is doing now, said: how the last try ended
    def self.view = { none: BattleArt.all.empty?, count: BattleArt.all.size, busy: busy? ? @step : nil, said: @said }

    def self.start
      return if busy?

      @said = nil
      @step = 'asking'
      @job = Thread.new { run }
    end

    def self.run
      set = offer
      if set[:sha] == note[0] && note[1].keys.all? { |name| File.file?(File.join(folder, name)) }
        return tell("You have the newest creature pictures (#{note[1].size}).")
      end

      @step = '0%'
      bytes = get(set[:url], MOST) { |so_far| @step = "#{(so_far * 100 / set[:size]).clamp(0, 100)}%" }
      raise 'the file did not arrive whole; try again' unless bytes.bytesize == set[:size] && Digest::SHA256.hexdigest(bytes) == set[:sha]

      done = take(bytes, set[:sha])
      BattleArt.forget
      kept = done[:kept].positive? ? " #{done[:kept]} of your own stayed as they are." : ''
      tell("Creature pictures: #{done[:new]} new or changed, #{done[:all]} in all.#{kept}")
    rescue StandardError => e
      tell("The creature pictures could not be downloaded: #{e.message[0, 160]}")
    end

    def self.tell(text)
      @said = text
      Lode.msg(text)
    end

    # What GitHub has: where, how large, and its SHA-256.
    def self.offer(from = RELEASE, pack = PACK, most = MOST)
      release = JSON.parse(get(from, EACH))
      asset = Array(release['assets']).find { |a| a['name'] == pack && a['state'] == 'uploaded' } or raise 'there are none on GitHub yet'
      sha = asset['digest'].to_s[/\Asha256:(\h{64})\z/, 1] or raise 'GitHub gave no checksum for them'
      size = asset['size'].to_i
      raise 'the file on GitHub has a size it should not have' unless size.between?(1, most)

      { url: asset['browser_download_url'].to_s, size: size, sha: sha.downcase }
    end

    # @yieldparam so_far [Integer] bytes received
    # @return [String] the file, never more than most bytes
    def self.get(url, most, hops = 5, &progress)
      uri = URI(url)
      raise 'the download led away from GitHub' unless uri.scheme == 'https' && uri.host.to_s.match?(HOSTS)

      body = String.new(encoding: Encoding::BINARY)
      onward = nil
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 30) do |http|
        http.request(Net::HTTP::Get.new(uri, 'User-Agent' => AGENT)) do |answer|
          case answer
          when Net::HTTPRedirection then onward = URI.join(url, answer['location'].to_s).to_s
          when Net::HTTPNotFound then raise 'there are none on GitHub yet'
          when Net::HTTPSuccess
            answer.read_body do |part|
              body << part
              raise 'the file is larger than it should be' if body.bytesize > most

              progress&.call(body.bytesize)
            end
          else raise "GitHub answered #{answer.code}"
          end
        end
      end
      return body unless onward
      raise 'GitHub sent it around in circles' unless hops.positive?

      get(onward, most, hops - 1, &progress)
    end

    # Every picture is read and checked before the first one is written. One in
    # the folder that is not from an earlier set is your own, and stays; none is
    # ever deleted, as a page that still names it could not be drawn.
    # at: the folder, for another set than the creatures (CustomArt).
    # @return [Hash] all, new and kept: how many
    def self.take(bytes, sha, at = folder)
      about = nil
      pics = unpack(bytes) { |text| about = text }
      was, before = note(at)
      FileUtils.mkdir_p(at)
      fresh = kept = 0
      here_now = {} # the pictures that are the new set's already
      sums = pics.to_h do |name, png|
        path = File.join(at, name)
        sum = check(png)
        here = File.file?(path) ? check(File.binread(path)) : nil
        if here && here != sum && here != before[name] then kept += 1
        else
          if here != sum
            Art.place(path, png)
            # Windows can refuse while the page reads it; noted as done, it would pass for your own from then on.
            raise "#{name} is in use; try again" unless check(File.binread(path)) == sum

            fresh += 1
          end
          here_now[name] = sum
        end
        [name, sum]
      end
      Art.place(File.join(at, ABOUT), about) if about
      Art.place(File.join(at, NOTE), noted(sha, sums))
      here_now = nil
      { all: pics.size, new: fresh, kept: kept }
    ensure
      # Stopped part-way: the pictures already replaced are noted under the set that was here. The next try then
      # downloads again, and a later set does not take them for your own.
      (Art.place(File.join(at, NOTE), noted(was, before.merge(here_now))) rescue nil) if here_now && !here_now.empty?
    end

    def self.noted(sha, sums) = "#{sha}\n#{sums.map { |name, sum| "#{name} #{sum}\n" }.join}"

    # @yieldparam about [String] the notice, when the file has one
    # @return [Hash] { file name => picture }; raises at anything else that is not a plain picture
    def self.unpack(bytes)
      pics = {}
      total = 0
      Zlib::GzipReader.wrap(StringIO.new(bytes)) do |gz|
        Gem::Package::TarReader.new(gz).each do |entry|
          name = entry.full_name
          size = entry.header.size
          total += size
          if name == ABOUT && entry.file? && size.between?(1, 20_000)
            text = entry.read
            yield text if block_given?
            next
          end
          png = entry.file? && name.match?(NAME) && !pics.key?(name) && size.between?(33, EACH) && total <= MOST ? entry.read : nil
          raise 'the file holds something that is not a picture' unless png && picture?(png)

          pics[name] = png
        end
      end
      raise 'the file is empty' if pics.empty?

      pics
    end

    def self.picture?(png)
      return false unless png.getbyte(0) == 0x89 && png.byteslice(1, 3) == 'PNG' && png.byteslice(12, 4) == 'IHDR'

      png.byteslice(16, 8).unpack('NN').all? { |side| side.between?(1, SIDE) }
    end

    def self.check(bytes) = Zlib.crc32(bytes).to_s(16)

    # @return [Array(String, Hash)] the set that is here, and { file name => check }
    def self.note(at = folder)
      sha, *rest = File.readlines(File.join(at, NOTE), chomp: true)
      [sha, rest.map(&:split).select { |pair| pair.size == 2 }.to_h]
    rescue SystemCallError
      [nil, {}]
    end
  end
end

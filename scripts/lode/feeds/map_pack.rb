# The redrawn maps: a town and its surroundings on one picture, or one guild,
# hall or hunting ground. They are a download of their own, from LODE's page on
# GitHub and only when you ask, and this puts them on their rooms.

require 'digest'
require 'fileutils'
require 'json'
require 'monitor'
require 'rubygems/package'
require 'stringio'
require 'zlib'

module Lode
  # Each map is a file in data/regional_maps with its picture's name and
  # checksum, its title and every room's click box; the pictures are in the
  # maps folder. Only the rooms in memory are changed, never the saved map
  # database, so the usual maps are back when the choice is off.
  module MapPack
    # One release holds the newest set; its file is replaced as maps are redrawn.
    # It is a pre-release, so Lich never takes it for a new LODE.
    RELEASE = 'https://api.github.com/repos/elanthia-online/lode/releases/tags/regional-maps'.freeze
    PACK = 'lode-maps.tar.gz'.freeze
    NOTE = 'pack.txt'.freeze # beside the room files: which set it is, and each file's check
    ABOUT = 'NOTICE.txt'.freeze # who drew the maps these follow, and that they are unofficial
    # No other map has a name like this, so a set can never replace one of Lich's.
    PICTURE = %r{\Amaps/([a-z0-9][a-z0-9_-]{0,79}_(?:redrawn|environs)(?:_plain)?\.png)\z}
    ROOMS = %r{\Arooms/([a-z0-9][a-z0-9_-]{0,79}_(?:redrawn|environs)\.json)\z}
    MOST = 150 * 1024 * 1024 # bytes: the whole set, packed or not
    EACH = 8 * 1024 * 1024 # one picture or room file
    SIDE = 16_384 # and a picture's longest side, in pixels
    CHECK_SECS = 3
    STOP_WAIT = 2 # seconds for the worker to end
    # Whoever changes the rooms holds this, and the worker is only ever stopped by one who
    # holds it: so never halfway through putting the maps on or taking them off.
    GUARD = Monitor.new
    FILE_NAME = /\A[a-z0-9][a-z0-9_-]{0,79}\.png\z/.freeze # a picture of the maps folder, and nothing else

    @said = nil # how the last try ended
    @step = nil # what it is doing now

    def self.folder = File.join(DATA_DIR, 'regional_maps')
    def self.place_of(name) = name.start_with?('maps/') ? File.join(MAP_DIR, name.delete_prefix('maps/')) : File.join(folder, name.delete_prefix('rooms/'))
    def self.busy? = @job&.alive? ? true : false

    # @return [Hash] count: maps on their rooms now, busy: what it is doing, said: how the last try ended,
    #   have: whether there is any map here, script: ;regional_maps puts them on instead
    def self.view = { have: @have ? true : false, count: @on ? @on.size : 0, script: @script ? true : false, busy: busy? ? @step : nil, said: @said }

    # --- the download ---------------------------------------------------------
    def self.fetch
      return if busy?

      @said = nil
      @step = 'asking'
      @job = Thread.new { run }
    end

    def self.run
      set = CreatureArt.offer(RELEASE, PACK, MOST)
      if set[:sha] == note[0] && note[1].keys.all? { |name| File.file?(place_of(name)) }
        return tell("You have the newest maps (#{note[1].keys.grep(ROOMS).size}).")
      end

      @step = '0%'
      bytes = CreatureArt.get(set[:url], MOST) { |so_far| @step = "#{(so_far * 100 / set[:size]).clamp(0, 100)}%" }
      raise 'the file did not arrive whole; try again' unless bytes.bytesize == set[:size] && Digest::SHA256.hexdigest(bytes) == set[:sha]

      @step = 'putting them in place'
      done = take(bytes, set[:sha])
      kept = done[:kept].positive? ? " #{done[:kept]} of your own stayed as they are." : ''
      tell("Maps: #{done[:new]} new or changed, #{done[:all]} in all.#{kept}")
    rescue StandardError => e
      tell("The maps could not be downloaded: #{e.message[0, 160]}")
    end

    def self.tell(text)
      @said = text
      Lode.msg(text)
    end

    # Everything is checked before the first file is written. A map that is not
    # from an earlier set is your own and stays. Of a map the new set has no
    # more, the room file goes, as its rooms may be on another map now.
    # @return [Hash] all, new and kept: how many maps
    def self.take(bytes, sha)
      about = nil
      maps, sums = survey(bytes) { |text| about = text }
      was, before = note
      FileUtils.mkdir_p(folder)
      here_now = before.dup
      here = sums.keys.to_h { |name| [name, File.file?(place_of(name)) ? check(File.binread(place_of(name))) : nil] }
      kept, mine = maps.partition { |files| files.any? { |name| here[name] && here[name] != sums[name] && here[name] != before[name] } }
      fresh = mine.select { |files| files.any? { |name| here[name] != sums[name] } }
      write = fresh.flatten.to_h { |name| [name, true] }
      each_file(bytes) do |name, data|
        next unless write[name] && here[name] != sums[name]

        Art.place(place_of(name), data)
        # Windows can refuse while the page reads it; noted as done, it would pass for your own from then on.
        raise "#{name} is in use; try again" unless check(File.binread(place_of(name))) == sums[name]

        here_now[name] = sums[name]
      end
      (before.keys.grep(ROOMS) - sums.keys).each { |name| FileUtils.rm_f(place_of(name)) if File.file?(place_of(name)) && check(File.binread(place_of(name))) == before[name] }
      Art.place(File.join(folder, ABOUT), about) if about
      Art.place(File.join(folder, NOTE), CreatureArt.noted(sha, sums))
      here_now = nil
      { all: maps.size, new: fresh.size, kept: kept.size }
    ensure
      # Stopped part-way: what is already replaced is noted under the set that was here, so the next try downloads
      # again and does not take it for your own.
      (Art.place(File.join(folder, NOTE), CreatureArt.noted(was, here_now)) rescue nil) if here_now && !here_now.empty?
    end

    # @return [Array(Array, Hash)] each map's files (rooms, picture, picture without words), and { file => check }
    def self.survey(bytes)
      rooms = {}
      sums = {}
      md5 = {}
      each_file(bytes) do |name, data|
        if name == ABOUT
          yield data if block_given?
          next
        end
        raise 'the file has something twice' if sums.key?(name)

        sums[name] = check(data)
        if name.match?(PICTURE)
          raise "#{name} is not a picture" unless picture?(data)

          md5[name] = Digest::MD5.hexdigest(data)
        else
          rooms[name] = room_file(data) || raise("#{name} is not a map's room file")
        end
      end
      raise 'the file is empty' if rooms.empty?

      maps = rooms.map do |name, map|
        full = "maps/#{map['image']}"
        bare = "maps/#{map['plain']}"
        raise "#{name} does not go with its picture" unless File.basename(name, '.json') == File.basename(full, '.png') && md5[full] == map['md5'] && md5[bare] == map['plain_md5']

        [name, full, bare]
      end
      raise 'the file has a picture no map names' unless (md5.keys - maps.flatten).empty?

      [maps, sums]
    end

    # Each file of the set in turn; raises at anything that is not one of ours.
    def self.each_file(bytes)
      total = 0
      Zlib::GzipReader.wrap(StringIO.new(bytes)) do |gz|
        Gem::Package::TarReader.new(gz).each do |entry|
          name = entry.full_name
          size = entry.header.size
          total += size
          good = entry.file? && total <= MOST && (name == ABOUT ? size.between?(1, 20_000) : size.between?(2, EACH) && (name.match?(PICTURE) || name.match?(ROOMS)))
          raise 'the file holds something that is not a map' unless good

          yield name, entry.read
        end
      end
    end

    def self.picture?(png)
      return false unless png.bytesize > 32 && png.getbyte(0) == 0x89 && png.byteslice(1, 3) == 'PNG' && png.byteslice(12, 4) == 'IHDR'

      png.byteslice(16, 8).unpack('NN').all? { |side| side.between?(1, SIDE) }
    end

    # @return [Hash, nil] the map, when it is in the shape it should be
    def self.room_file(text)
      map = JSON.parse(text.dup.force_encoding('UTF-8'))
      return nil unless map.is_a?(Hash) && %w[image plain md5 plain_md5 title short].all? { |k| map[k].is_a?(String) } && map['rooms'].is_a?(Hash)
      return nil unless map['rooms'].all? { |id, box| id.match?(/\A\d{1,7}\z/) && box.is_a?(Array) && box.size == 4 && box.all?(Integer) }

      map
    rescue JSON::ParserError
      nil
    end

    def self.check(bytes) = CreatureArt.check(bytes)

    # @return [Array(String, Hash)] the set that is here, and { file => check }
    def self.note
      sha, *rest = File.readlines(File.join(folder, NOTE), chomp: true)
      [sha, rest.map(&:split).select { |pair| pair.size == 2 && (pair[0].match?(PICTURE) || pair[0].match?(ROOMS)) }.to_h]
    rescue SystemCallError
      [nil, {}]
    end

    # --- on their rooms -------------------------------------------------------
    def self.start
      stop
      @have = @script = @seen = nil
      return unless XMLData.game.to_s.start_with?('GS')

      turn = @turn = Object.new
      @keeper = Thread.new do
        while @turn.equal?(turn) # (stopped from inside a look: that was the last one)
          begin
            tick
          rescue StandardError => e
            Lode.debug "redrawn maps: #{e.message}"
          end
          sleep CHECK_SECS
        end
      end
    end

    # The worker is gone before the maps are taken off, and it is never stopped while it changes a room.
    def self.stop
      keeper = @keeper
      @keeper = @turn = nil
      if keeper && keeper != Thread.current
        GUARD.synchronize { keeper.kill }
        keeper.join(STOP_WAIT)
      end
      take_off
    end

    # Whether the rooms have the redrawn maps now, from here or from ;regional_maps.
    def self.redrawn? = (@on && !@on.empty?) || @script ? true : false

    # Puts the maps on, off, or on again: after a download (here or in another
    # LODE), a choice in SETTINGS, or a map database reload, which makes every room anew.
    def self.tick
      # ;regional_maps does the same without LODE; where it runs, it has them.
      if (@script = Script.running?('regional_maps') ? true : false)
        @have = true
        hand_over
        return
      end
      at = File.directory?(folder) ? File.mtime(folder) : nil
      @have = at && !Dir.empty?(folder) ? true : false
      return take_off unless @have && Lode.settings['regional-maps'] != false
      return if busy? || Time.now - at < CHECK_SECS # still being written
      return if @on && at == @seen && !reloaded?

      take_off
      put_on(read_all)
      @seen = at
    end

    def self.reloaded? = @on.any? { |_, _, room| room && !Room.list[room.id].equal?(room) }

    # A room file as put_on needs it: names, and every room a box of four whole numbers.
    def self.sound?(map)
      map.is_a?(Hash) && %w[title short].all? { |key| map[key].is_a?(String) && !map[key].empty? } && map['image'].to_s.match?(FILE_NAME) &&
        (map['plain'].nil? || map['plain'].to_s.match?(FILE_NAME)) && map['rooms'].is_a?(Hash) && !map['rooms'].empty? &&
        map['rooms'].all? { |id, box| id.to_s.match?(/\A\d{1,7}\z/) && box.is_a?(Array) && box.size == 4 && box.all?(Integer) }
    end

    # The maps whose pictures are the ones their click boxes were made for.
    def self.read_all
      Dir[File.join(folder, '*.json')].sort.filter_map do |file|
        map = JSON.parse(File.read(file, encoding: 'UTF-8'))
        raise 'not a room file' unless sound?(map)

        wrong = [%w[image md5], %w[plain plain_md5]].find do |name, sum|
          map[name] && !(File.file?(File.join(MAP_DIR, map[name])) && Digest::MD5.file(File.join(MAP_DIR, map[name])).hexdigest == map[sum])
        end
        next map unless wrong

        Lode.debug "redrawn map left out: #{map[wrong[0]]} is missing or not the picture its room file was made for"
        nil
      rescue StandardError => e
        Lode.debug "redrawn map left out: #{File.basename(file)}: #{e.message}"
        nil
      end
    end

    # Only the picture and click box of a room are replaced. The menus take a
    # map's name from the first room that has one, so the title goes in front of
    # the tags of the map's lowest room.
    def self.put_on(maps)
      list = Room.list
      return if list.nil? || list.empty? # not read yet: at the next look

      GUARD.synchronize do
        # Each change is on record before it is made: an error halfway leaves
        # take_off everything it needs to put the rooms back as they were.
        @before ||= {}.compare_by_identity
        @ours ||= {}
        @on ||= []
        maps.each do |map|
          @on << (one = [map, [], nil, nil])
          @ours[map['image']] = true
          rooms = map['rooms'].filter_map do |id, box|
            room = list[id.to_i] or next
            @before[room] ||= [room.image, room.image_coords]
            room.image = map['image']
            room.image_coords = box
            room
          end
          first = rooms.min_by(&:id) or next
          names = ["meta:mapname:#{map['title']}", "meta:mapshortname:#{map['short']}"]
          # (how many of each the room had of its own: taking them off goes back to that, however often it is tried)
          one[3] = names.to_h { |tag| [tag, first.tags.count(tag)] }
          one[1] = names
          one[2] = first
          names.reverse_each { |tag| first.tags.unshift(tag) }
        end
        @on.select! { |_, _, first| first }
        LodeMap.pictures_changed(names_of(@on)) unless @on.empty?
      end
    rescue StandardError
      take_off
      raise
    end

    # The titles LODE put on a map's lowest room come off: the first of each, until the room has as
    # many as it had of its own. Stopped halfway and tried again, it takes no title of the room's.
    def self.untitle(on)
      on.each do |_, names, first, had|
        next unless first && had

        names.each do |tag|
          while first.tags.count(tag) > had[tag].to_i
            i = first.tags.index(tag) or break
            first.tags.delete_at(i)
          end
        end
      end
    end

    # ;regional_maps has the rooms now. It looks for these very titles before it adds its own, so
    # LODE's stay where they are; they and what the rooms were before stay on record, for when
    # that script has ended and the maps are switched off here.
    def self.hand_over
      GUARD.synchronize do
        on = @on
        next if on.nil?

        @held = (@held || []) + on
        @on = nil
        LodeMap.pictures_changed(names_of(on)) unless on.empty? # (that script's boxes are the ones to click now)
      end
    end

    # The usual maps again. A room something else has given another picture since is left as it is.
    # What is on record is forgotten only once every room is back: stopped or failed halfway, the
    # next call goes on where this one ended.
    def self.take_off
      GUARD.synchronize do
        on = (@held || []) + (@on || [])
        ours = @ours # every picture LODE gave a room since the rooms were last as they had been
        next @on = nil if ours.nil? || (@on.nil? && @script) # nothing of ours on the rooms, or the script's to keep

        untitle(on)
        (@before || {}).each do |room, (image, box)|
          next unless ours[room.image]

          room.image_coords = box # (the box first: while the picture is still LODE's, a call cut short here is done again)
          room.image = image # nil where it was on no map
        end
        @on = @before = @ours = @held = nil
        LodeMap.pictures_changed(names_of(on)) unless on.empty? # (also after ;regional_maps had them: the boxes are others now)
      end
    end

    def self.names_of(on) = on.flat_map { |map, _, _| [map['image'], map['plain']].compact }
  end
end

# More pictures for hotbar buttons of your own (Choose Art): a download of
# their own from LODE's page on GitHub, and only when you ask for it.

require 'digest'

module Lode
  # A picture of your own goes in the same folder (small letters, digits, _ and -
  # in its file name) and is offered with the others; no download replaces it.
  # A name can start with its heading in the picker: travel--old_map.png.
  module CustomArt
    # One release holds the newest set; its file is replaced as pictures are added.
    # It is a pre-release, so Lich never takes it for a new LODE.
    RELEASE = 'https://api.github.com/repos/elanthia-online/lode/releases/tags/custom-hotbars'.freeze
    PACK = 'lode-custom-hotbars.tar.gz'.freeze
    FOLDER = 'custom_hotbars'.freeze # in data/lode
    GRAY = 'gray_custom_hotbars1'.freeze # the same in grayscale, made here
    MOST = 50 * 1024 * 1024 # bytes: the whole set, packed or not
    PRE = 'pack_'.freeze # before a picture's name as a button has it, so it is never one of LODE's own
    SAVED = /\Ap:pack_[a-z0-9][a-z0-9_-]{0,79}\.stun\z/.freeze # what a button keeps, whether the picture is here or not
    LOOK_SECONDS = 5 # between two looks at the folder
    HEADING = 150 # pictures under one heading: a drawing holds 512 layers, up to three a picture

    @said = nil # how the last try ended
    @step = nil # what it is doing now
    @all = nil
    @looked = 0
    @stale = {} # those whose grayscale was made of another picture of that name
    @fine = {} # the files that were looked into and are pictures

    def self.folder = File.join(DATA_DIR, 'lode', FOLDER)
    def self.busy? = @job&.alive? ? true : false

    # @return [Hash] count: pictures here, busy: what it is doing now, said: how the last try ended
    def self.view = { count: all.size, busy: busy? ? @step : nil, said: @said }

    # @return [Hash] { name => true }, the pictures in the folder
    def self.all
      was = @all # (a download in its own thread lets go of it)
      return was if was && (Time.now.to_i - @looked).between?(0, LOOK_SECONDS - 1)

      @looked = Time.now.to_i
      now = files.select { |file| @fine[file] ||= ours?(File.join(folder, file)) }.sort.to_h { |file| [file.delete_suffix('.png'), true] }
      now = was if now == was
      @all = now.freeze
      now
    end

    # (Dir.glob is several times as slow with a few hundred of them)
    def self.files
      Dir.children(folder).select { |file| file.end_with?('.png') }
    rescue SystemCallError
      []
    end

    def self.ours?(path)
      return false unless File.basename(path).match?(CreatureArt::NAME)

      head = File.binread(path, 24).to_s
      head.bytesize == 24 && CreatureArt.picture?(head)
    rescue SystemCallError
      false
    end

    # A button's picture ('pack_eloot_sell') as its name here, nil when it is none of these.
    def self.name_of(drawn)
      name = drawn.to_s
      name.start_with?(PRE) && all.key?(name.delete_prefix(PRE)) ? name.delete_prefix(PRE) : nil
    end

    # Its picture for a page; in color until its grayscale is made (WebUI refuses a page that names a missing one).
    def self.url(src, drawn, gray: false)
      name = name_of(drawn) or return
      "#{src[:prefix]}#{gray && !@stale[name] && File.file?(File.join(DATA_DIR, 'lode', GRAY, "#{name}.png")) ? GRAY : FOLDER}/#{name}.png"
    end

    # For the picker: [[title, [[drawn, name], ...]], ...], those without a heading first; empty while there are none.
    def self.groups
      under = all.keys.group_by { |name| name[/\A(.+?)--./, 1].to_s }
      under.sort_by(&:first).flat_map do |heading, names|
        title = heading.empty? ? 'CUSTOM HOTBARS' : "CUSTOM HOTBARS: #{heading.tr('_-', ' ').upcase}"
        names.each_slice(HEADING).with_index.map do |part, i|
          [i.zero? ? title : "#{title} #{i + 1}", part.map { |name| ["#{PRE}#{name}.stun", name.delete_prefix("#{heading}--").tr('_-', ' ').squeeze(' ').strip.capitalize] }]
        end
      end
    end

    # A picture that no grayscale can be made of (not a palette PNG) shows in color, also when one of
    # that name had its own before.
    def self.ensure_gray
      place = File.join(DATA_DIR, 'lode', GRAY)
      Pictures.make_grays(FOLDER, place, :gray_png, folder, all.keys)
      made = Pictures.made_list(File.join(place, Pictures::GRAY_LIST))
      @stale = all.keys.reject { |name| made[name] == CreatureArt.check(File.binread(File.join(folder, "#{name}.png"))) }.to_h { |name| [name, true] }
    end

    def self.start
      return if busy?

      @said = nil
      @step = 'asking'
      @job = Thread.new { run }
    end

    def self.run
      set = CreatureArt.offer(RELEASE, PACK, MOST)
      sha, here = CreatureArt.note(folder)
      if set[:sha] == sha && here.keys.all? { |name| File.file?(File.join(folder, name)) }
        return tell("You have the newest Custom Hotbars pictures (#{here.size}).")
      end

      @step = '0%'
      bytes = CreatureArt.get(set[:url], MOST) { |so_far| @step = "#{(so_far * 100 / set[:size]).clamp(0, 100)}%" }
      raise 'the file did not arrive whole; try again' unless bytes.bytesize == set[:size] && Digest::SHA256.hexdigest(bytes) == set[:sha]

      done = CreatureArt.take(bytes, set[:sha], folder)
      @all = nil
      ensure_gray
      kept = done[:kept].positive? ? " #{done[:kept]} of your own stayed as they are." : ''
      tell("Custom Hotbars pictures: #{done[:new]} new or changed, #{done[:all]} in all.#{kept}")
    rescue StandardError => e
      tell("The Custom Hotbars pictures could not be downloaded: #{e.message[0, 160]}")
    end

    def self.tell(text)
      @said = text
      Lode.msg(text)
    end
  end
end

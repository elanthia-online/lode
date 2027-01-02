# Speech, thoughts and announcements.

module Lode
  # --- speech, thoughts and announcements (L4) --------------------------------
  # The game's speech, thoughts and announcements streams, kept for the whole
  # session in every design (the game and emessaging keep no history). emessaging's channel icons are used when
  # it is loaded, and its familiar speech copies, which bypass the hooks, are
  # caught from the main stream with its own pattern.

  FEED_HOOK = 'lode_feed'.freeze
  FEED_KEEP = 5000 # per feed: a long session, and a bound on memory
  FEED_STREAMS = { 'speech' => :speech, 'thoughts' => :thoughts, 'announcements' => :announcements }.freeze
  # An ESP channel's lines are kept beside the thoughts they came in, so a
  # channel's own module has the session's history when it is first shown.
  ESP_KINDS = ESP_CHANNELS.to_h { |id, (word, _)| [word, id.to_sym] }.freeze
  ESP_TAG = /\A\s*\[([A-Za-z]+)\]/.freeze
  FEED_KINDS = (FEED_STREAMS.values + ESP_KINDS.values).freeze
  FEED_STEP = 3 # messages per wheel notch
  FEED_TOKEN = /<pushStream\b[^>]*\bid=['"]([^'"]+)['"][^>]*>|(<popStream\b[^>]*>)|<prompt\b[^>]*>.*?<\/prompt>|<[^>]*>|([^<]+)/m.freeze
  ENTITIES = { 'lt' => '<', 'gt' => '>', 'amp' => '&', 'quot' => '"', 'apos' => "'" }.freeze

  def self.feed_lines = (@feed ||= FEED_KINDS.to_h { |k| [k, []] })
  # Each kept line's runs of [text, preset key], beside feed_lines, so the
  # lines are painted by the presets and highlights in use when drawn.
  def self.feed_sources = (@feed_src ||= FEED_KINDS.to_h { |k| [k, []] })
  # When each kept line came (Unix seconds), beside feed_lines; ANNOUNCEMENTS shows it.
  def self.feed_times = (@feed_at ||= FEED_KINDS.to_h { |k| [k, []] })
  # How many messages back from the newest each feed is scrolled.
  def self.feed_back = (@feed_back ||= FEED_KINDS.to_h { |k| [k, 0] })
  def self.feed_mutex = (@feed_mutex ||= Mutex.new)

  # Entities decoded, control characters made spaces, the channel names made
  # emessaging's icons.
  def self.feed_decode(text)
    text = text.gsub(/&#x([0-9a-f]+);/i) { [Regexp.last_match(1).hex].pack('U') }
               .gsub(/&#(\d+);/) { [Regexp.last_match(1).to_i].pack('U') }
               .gsub(/&(lt|gt|amp|quot|apos);/) { ENTITIES[Regexp.last_match(1)] }
    text = text.gsub(/[\x00-\x1f]/, ' ')
    text
  end

  # A line's runs of [text, preset key] (the game's speech, whisper and
  # thought presets), cleaned as feed_text cleans the whole line: one space
  # for any run of them, none at either end.
  def self.feed_segs(segs)
    kept = []
    segs.each do |text, key|
      feed_decode(text.to_s).each_char do |c|
        next if c == ' ' && (kept.empty? || kept.last[0] == ' ')

        kept << [c, key]
      end
    end
    kept.pop while kept.last && kept.last[0] == ' '
    kept.each_with_object([]) do |(c, key), runs|
      runs.last && runs.last[1] == key ? runs.last[0] << c : runs << [+c, key]
    end
  end

  def self.feed_add(kind, text, segs = nil)
    segs = feed_segs(segs || [[text.to_s, nil]])
    text = segs.map(&:first).join
    return if text.empty?

    alert_feed(kind, text)
    channel = kind == :thoughts ? esp_kind(text) : nil
    apart = channel && esp_out.include?(channel)
    runs = segs.map { |t, k| [t.freeze, k].freeze }.freeze
    feed_mutex.synchronize do
      feed_keep(kind, text, runs, seen: !apart)
      feed_keep(channel, text, runs) if channel
    end
    feed_story(kind, segs) unless apart
    feed_story(channel, segs) if channel
  end

  # One more line of a feed (feed_mutex held). seen: whether the feed shows it.
  def self.feed_keep(kind, text, runs, seen: true)
    list = (feed_lines[kind] ||= [])
    list << text
    src = (feed_sources[kind] ||= [])
    src << runs
    times = (feed_times[kind] ||= [])
    times.unshift(nil) while times.size < list.size - 1 # lines from before an update that began keeping times
    times << Time.now.to_i
    list.shift while list.size > FEED_KEEP
    src.shift while src.size > list.size
    times.shift while times.size > list.size
    @feed_count = @feed_count.to_i + 1
    # Scrolled back, the view stays on the same lines as new ones arrive.
    feed_back[kind] = [feed_back[kind].to_i + 1, list.size - 1].min if seen && feed_back[kind].to_i.positive?
  end

  # The module of the ESP channel a thought came over, or nil: a channel
  # without one, or a thought sent to you alone.
  def self.esp_kind(text) = (m = ESP_TAG.match(text.to_s)) && ESP_KINDS[m[1].downcase]

  # The channels THOUGHTS leaves out: switched off there, or in a module of
  # their own that shows (@esp_apart, read from the board at each look).
  def self.esp_out = ESP_KEYS.filter_map { |id, key| id.to_sym if settings[key] == false } | Array(@esp_apart)

  # What the board says of the channels, for the model: [id] with a module
  # that shows, and [id] switched off in THOUGHTS.
  def self.esp_view(l6)
    @esp_apart = ESP_CHANNELS.keys.select { |id| part_on_board?(l6, id) }.map(&:to_sym).freeze
    { apart: @esp_apart, off: ESP_KEYS.filter_map { |id, key| id if settings[key] == false } }
  end

  # THOUGHTS with a channel in it or not, from its right-click menu.
  def self.esp_set(id, on)
    key = ESP_KEYS[id.to_s] or return
    settings[key] = on ? true : false
    save_settings
  end

  # What the command answers: what is set, and where the channel goes now.
  def self.esp_said(id, on)
    name = ESP_CHANNELS[id].last
    safely('channels', nil) { esp_view(l6_view) } # (none was read yet at the start)
    return "THOUGHTS #{on ? 'shows' : 'no longer shows'} #{name}" unless on && Array(@esp_apart).include?(id.to_sym)

    "THOUGHTS is set to show #{name}, but #{name} goes to its own module while that is on the board"
  end

  # A channel in a module of its own, or back in THOUGHTS.
  def self.esp_module(id, on)
    return unless ESP_CHANNELS.key?(id.to_s)
    return esp_back(id.to_s) unless on

    # Where you left it, while that is clear. (A layout that was copied or
    # imported has a place for every part, one on the other.) Else where nothing shows.
    rects, = l6_framed(arrange: true)
    x, y, w, h = settings[l6_slot].is_a?(Hash) ? settings[l6_slot][id.to_s] : nil
    clear = x && rects.except(id.to_s).values.none? { |rx, ry, rw, rh| rx < x + w && rx + rw > x && ry < y + h && ry + rh > y }
    l6_save(id.to_s, clear ? nil : l6_free_spot(rects, *ESP_START), on: true)
  end

  # Its module hidden. In a module of your own it is that one's to let go, so that is said instead.
  def self.esp_back(id)
    l6 = l6_view
    panel, = (l6[:panels] || {}).find { |one, pn| Array(pn[:parts]).include?(id) && part_on_board?(l6, one) }
    return part_hide(id) if panel.nil? || (l6[:rects] || {}).key?(id) || tab_group_of(l6, id)

    msg "#{L6_NAMES[id]} is in your module #{l6_name({ names: custom_names }, panel)}: take it out there (CUSTOMIZE LAYOUT, CUSTOM MODULES) to have it in THOUGHTS again."
  end

  # Which lines of a feed it shows (feed_mutex held): nil for all of them, else their places in it.
  def self.feed_shown(kind)
    return nil unless kind == :thoughts

    out = esp_out
    return nil if out.empty?

    key = [@feed_count, feed_lines[kind].size, out]
    return @feed_shown[1] if @feed_shown && @feed_shown[0] == key

    list = feed_lines[kind]
    @feed_shown = [key, list.each_index.reject { |i| out.include?(esp_kind(list[i])) }.freeze]
    @feed_shown[1]
  end

  # The line in the feed's story window too (L6, with Lich's story window):
  # coloured as the story is, by the presets and highlights; a highlight's
  # sound and toast are the story's alone.
  def self.feed_story(kind, segs)
    line, = story_paint(segs.map { |t, k| [t, k, nil, false] }, segs.map(&:first).join, story_rules)
    story_push(kind.to_s, line)
  rescue StandardError
    nil
  end

  # Scrolls a feed by notches of the wheel (positive: toward the newest), or
  # to the newest with nil.
  def self.feed_scroll(kind, notches)
    return unless FEED_KINDS.include?(kind)

    feed_mutex.synchronize do
      last = [(feed_shown(kind) || feed_lines[kind] || []).size - 1, 0].max
      feed_back[kind] = notches.nil? ? 0 : (feed_back[kind].to_i - notches * FEED_STEP).clamp(0, last)
    end
  end

  # Reads each chunk without changing it: text inside a speech or thoughts
  # stream becomes a line at the stream's end or at each line break.
  def self.feed_scan(chunk)
    @feed_stream ||= nil
    @feed_buffer ||= +''
    familiar = @familiar_speech_on ? (LodeMessaging.messaging_familiar_re rescue nil) : nil
    if familiar && @feed_stream.nil?
      chunk.each_line { |line| feed_familiar(Regexp.last_match(1)) if line =~ familiar }
    end
    chunk.scan(FEED_TOKEN) do |push, pop, text|
      token = Regexp.last_match(0)
      if push
        flush_feed
        @feed_stream = FEED_STREAMS[push.downcase]
        @feed_key = nil
      elsif pop
        flush_feed
        @feed_stream = nil
        @feed_key = nil
      elsif text && @feed_stream
        parts = text.split(/\r?\n/, -1)
        parts.each_with_index do |part, i|
          @feed_buffer << part
          (@feed_segs ||= []) << [part, @feed_key] unless part.empty?
          flush_feed if i < parts.size - 1
        end
      elsif text.nil? && @feed_stream && token.start_with?('<prompt')
        flush_feed
        @feed_stream = nil
        @feed_key = nil
      elsif text.nil? && token =~ /\A<preset\b[^>]*\bid=['"](\w+)['"]/
        @feed_key = STORY_PRESET_KEYS[Regexp.last_match(1)]
      elsif text.nil? && token.start_with?('</preset')
        @feed_key = nil
      end
    end
  end

  # Your familiar speaking (familiar_voice), caught with the messaging
  # pattern, markup and all: made plain text in the speech preset's colour,
  # then into each window of your own that shows the familiar stream, or
  # into Speech when there is none.
  def self.feed_familiar(xml)
    key = nil
    segs = []
    xml.to_s.scan(/<[^>]*>|[^<]+/) do |tok|
      if !tok.start_with?('<') then segs << [tok, key]
      elsif tok =~ /\A<preset\b[^>]*\bid=['"](\w+)['"]/ then key = STORY_PRESET_KEYS[Regexp.last_match(1)]
      elsif tok.start_with?('</preset') then key = nil
      end
    end
    return if segs.empty?

    to = familiar_windows
    return feed_add(:speech, nil, segs) if to.empty?

    clean = feed_segs(segs)
    return if clean.empty?

    line, = story_paint(clean.map { |t, k| [t, k, nil, false] }, clean.map(&:first).join, story_rules)
    to.each { |id| story_push(id, line) }
  rescue StandardError
    nil
  end

  # The windows of your own that show the game's familiar stream.
  def self.familiar_windows = (story_rules[:streams] || []).select { |st| st[:sources].include?('familiar') }.map { |st| st[:id] }

  def self.flush_feed
    feed_add(@feed_stream, @feed_buffer.to_s, @feed_segs) if @feed_stream && !@feed_buffer.to_s.strip.empty?
    @feed_buffer = +''
    @feed_segs = []
  end

  # Snapshot the feed preferences for this run before installing its hooks.
  def self.start_messaging
    @messaging_on = settings['messaging'] != false
    @familiar_speech_on = settings['familiar-speech'] != false
    LodeMessaging.start(mark_messages: @messaging_on, familiar_speech: @familiar_speech_on)
  end

  # After Lich's quiet-command suppressor, as the story is, so a quiet
  # command's reply stays out of the feeds too.
  def self.watch_feed
    hook = proc do |chunk|
      begin
        if chunk.is_a?(String)
          feed_scan(chunk)
          alert_scan(chunk)
          reconnect_hear(chunk)
          track_hear(chunk)
        end
      rescue StandardError
        nil
      end
      chunk
    end
    begin
      DownstreamHook.add(FEED_HOOK, hook, priority: story_hook_priority, persist: false)
    rescue ArgumentError
      DownstreamHook.add(FEED_HOOK, hook)
    end
  end

  def self.feed_state
    # Only the lines a view can reach: those before the scroll point, enough to fill it.
    cut = feed_mutex.synchronize do
      FEED_KINDS.to_h do |kind|
        list = (feed_lines[kind] ||= [])
        src = (feed_sources[kind] ||= [])
        if (shown = feed_shown(kind))
          size = shown.size
          # (a channel taken out or put back: never scrolled past what is there)
          back = feed_back[kind] = feed_back[kind].to_i.clamp(0, [size - 1, 0].max)
          at = shown[0, size - back].last(40)
          lead = list.size - src.size
          next [kind, [at.map { |i| list[i] }, at.map { |i| i < lead ? nil : src[i - lead] }, back, size, nil]]
        end
        back = feed_back[kind].to_i
        n = list.size - back
        reach = [n - 40, 0].max...[n, 0].max
        [kind, [list[0, n].last(40), src[reach], back, list.size, kind == :announcements ? feed_times[kind][reach] : nil]]
      end
    end
    rules = (story_rules rescue nil)
    cut.transform_values do |lines, srcs, back, total, times|
      lead = lines.size - srcs.size # lines with no runs kept (none, unless the two lists ever part)
      { lines: lines.each_with_index.map { |t, i| feed_painted(t, i < lead ? nil : srcs[i - lead], rules) }, back: back, total: total, times: times }.compact
    end
  end

  # A feed line as the story would colour it: { text:, bg:, runs: } with
  # the runs' [text, fg, bg, bold, italic, underline] (nil fg: the feed's own
  # colour), or the plain text when nothing colours it. Kept per line until
  # the rules change, so a highlight added or a preset changed recolours
  # the lines already shown.
  def self.feed_painted(text, src, rules)
    return text unless src && rules

    @feed_paint = {}.compare_by_identity unless @feed_paint && @feed_paint_rules.equal?(rules)
    @feed_paint_rules = rules
    @feed_paint.clear if @feed_paint.size > 600 # lines long gone from every view
    @feed_paint[src] ||= feed_paint_line(text, src, rules)
  rescue StandardError
    text
  end

  # One line painted, nothing kept: feed_painted's hash or the plain text.
  def self.feed_paint_line(text, src, rules)
    line, = story_paint(src.map { |t, k| [t, k, nil, false] }, text, rules)
    base = rules[:text]
    runs = line[1].map { |r| [r[0], r[1] == base ? nil : r[1], r[2], r[3], r[4], r[6]] }
    return text if line[0].nil? && runs.all? { |r| r[1..].none? }

    { text: text, bg: line[0], runs: runs }.freeze
  end
end

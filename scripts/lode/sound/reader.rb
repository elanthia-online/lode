# Read aloud.

module Lode
  # --- Read aloud (1.47.0) ----------------------------------------------------
  # New lines of the story windows you pick, read to your screen reader (the
  # page's hidden live region, which Narrator, NVDA and JAWS speak), to the
  # computer's own voice (Windows' speech, say on a Mac, spd-say or espeak
  # on Linux), or both. READ in the toolbar or *lode read switches it; SETTINGS,
  # Screen reader picks what is read and the voice. Your own commands are
  # not read, and a line two windows show is read once.
  READ_CMD = /\A\*lode\s+read(?:\s+(\w+))?\s*\z/i.freeze
  READER_KEEP = 2000 # characters of one batch for the screen reader: the newest
  READER_SAME = 3 # seconds a line just read is not read again (it reached two windows)
  VOICE_BEHIND = 5 # lines the voice may fall behind before it skips to the newest
  READER_WINDOWS = { 'story' => 'reader-story', 'speech' => 'reader-speech', 'thoughts' => 'reader-thoughts',
                     'announcements' => 'reader-announcements' }.freeze

  def self.reader_mutex = (@reader_mutex ||= Mutex.new)
  def self.reader_on? = settings['reader'] == true
  def self.reader_to = READER_TO.key?(settings['reader-to']) ? settings['reader-to'] : 'auto'

  # Where it goes now: auto is the screen reader while one runs, else the voice.
  def self.reader_now
    to = reader_to
    to == 'auto' ? (screen_reader_running? ? 'screen' : 'voice') : to
  end

  def self.reader_screen? = reader_on? && reader_now != 'voice'
  def self.reader_voice? = reader_on? && reader_now != 'screen'

  # Whether a screen reader runs (Windows says so: Narrator, NVDA and JAWS
  # set its flag), asked at most every few seconds. Elsewhere: not known, false.
  def self.screen_reader_running?
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return @sr_running if @sr_asked && now - @sr_asked < 5

    @sr_asked = now
    @sr_running = OS_KIND == :windows ? windows_screen_reader? : false
  rescue StandardError, LoadError
    @sr_running = false
  end

  def self.windows_screen_reader?
    require 'fiddle'
    @spi ||= Fiddle::Function.new(Fiddle.dlopen('user32')['SystemParametersInfoW'],
                                  [Fiddle::TYPE_INT, Fiddle::TYPE_INT, Fiddle::TYPE_VOIDP, Fiddle::TYPE_INT], Fiddle::TYPE_INT)
    buf = Fiddle::Pointer.malloc(4, Fiddle::RUBY_FREE)
    @spi.call(0x0046, 0, buf, 0) != 0 && buf[0, 4].unpack1('l') != 0 # SPI_GETSCREENREADER
  end

  # Where it goes, as words: auto says which it is now.
  def self.reader_where
    now = reader_now
    return READER_TO[now] unless reader_to == 'auto'

    now == 'screen' ? "#{READER_TO['screen']}, which is running" : "#{READER_TO['voice']} (no screen reader is running)"
  end

  # Whether a line of window id is read: the story, the feeds by their own
  # switch, your own windows (and Saga's streams) by one switch for them all.
  def self.reader_source?(id, s = settings)
    # (a channel is read as the thoughts are, and from its own module only while that shows)
    return s['reader-thoughts'] != false && Array(@esp_apart).include?(id.to_sym) if ESP_CHANNELS.key?(id.to_s)

    key = READER_WINDOWS[id.to_s]
    key ? s[key] != false : s['reader-windows'] == true
  end

  # A line on its way into window id (story_push): read it when it should be.
  def self.reader_hear(id, line, game = true)
    s = settings
    return unless s['reader'] == true && reader_source?(id, s)

    source = line[4]
    return if source.is_a?(Array) && !source.empty? && source.all? { |seg| seg[1] == 'commands' } # your own command

    text = line[1].map(&:first).join.gsub(/\s+/, ' ').strip
    return if text.empty? || text.match?(/\A\w{0,2}>\z/) # a bare prompt
    return if !game && s['reader-lich'] != true # Lich's and the scripts' own lines (echo, respond)

    feed = ESP_CHANNELS.key?(id.to_s) || (READER_WINDOWS.key?(id.to_s) && id.to_s != 'story')
    if !feed && (who = reader_movers(text, source))
      case s['reader-moves']
      when 'all' then nil
      when 'none' then return
      else return unless reader_friend?(who) # your befriend list only
      end
    elsif id.to_s == 'story' && s['reader-others'] != true && !reader_yours?(text, source)
      return
    end

    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    reader_mutex.synchronize do
      @reader_recent = (@reader_recent || []).reject { |_, t| now - t > READER_SAME }
      return if @reader_recent.any? { |said, _| said == text }

      @reader_recent << [text, now]
      (@reader_pending ||= []) << text if reader_screen?
    end
    voice_say(text) if reader_voice?
  rescue StandardError
    nil
  end

  # With others' actions off, the story lines still read: speech, whispers
  # and thoughts (the game marks them), anything with you or your in it
  # (what you do, what is done to you), the room you are in (its name,
  # description, who is here, the exits), your roundtime, and a script's own
  # [message]. What is left is someone else doing something.
  READER_YOURS_KINDS = %w[speech whispers thoughts watching roomName roomDesc players exits].freeze
  READER_YOU = /\b(?:you|your|yours|yourself)\b/i.freeze
  READER_YOURS_LINE = /\A(?:\[|(?:Cast )?Roundtime|\.\.\.wait|Obvious (?:paths|exits):|Also here:)/.freeze

  # Someone coming or going: Bob just arrived. Bob just went north. Bob just
  # came through the gate. Bob, Sue and your luck spirit followed. The names
  # that moved, or nil for any other line (a creature's moves are its own:
  # bold, or a, an, the).
  READER_MOVE = /\A(?<who>[A-Z][a-z'-]+(?:(?:,\s*|\s+and\s+)(?:[A-Z][a-z'-]+|(?:your|an?|the|his|her|their)\s[^,.]+?))*),?\s+
                 (?:just\s+(?:arrived|left)\b|
                    just\s+[a-z]+\s+(?:in|out|off|up|down|over|across|around|away|through|into|from|towards?|back|along|
                                     northeast|northwest|southeast|southwest|north|south|east|west)\b|
                    followed\b|(?:arrives|leaves|departs)\b)/x.freeze
  READER_NOT_NAMES = %w[A An The Your You Some It He She They His Her Their Several Two Three Four Five].freeze

  def self.reader_movers(text, source = nil)
    m = READER_MOVE.match(text)
    return nil unless m
    return nil if source.is_a?(Array) && source.any? { |seg| seg[1].to_s.start_with?('creatures') }

    names = m[:who].split(/,\s*|\s+and\s+/).map(&:strip).select { |w| w.match?(/\A[A-Z][a-z'-]+\z/) } - READER_NOT_NAMES
    names.empty? ? nil : names
  end

  # Whether one of names is on your befriend list (the game's BEFRIEND LIST,
  # asked quietly the first time someone moves, and again after you
  # BEFRIEND or CLEAR someone; kept between sessions).
  def self.reader_friend?(names)
    friends_fetch unless @friends_asked
    list = Array(settings['reader-friend-list']).map(&:downcase)
    names.any? { |n| list.include?(n.downcase) }
  end

  FRIENDS_START = /friends|befriend|\A\s*\d+\.\s/i.freeze
  FRIEND_ROW = /\A\s*\d+\.\s+([A-Z][A-Za-z'-]+)/.freeze

  # Asks the game for your befriend list, quietly, in the background. Hooks
  # call this on Lich's own threads, where a thread started would not be the
  # script's: ;kill would not reach it and it would have no script to send
  # for it. So this only notes the request, and the suite's loop starts the
  # thread (friends_tick).
  def self.friends_fetch(delay: 0, say: false)
    @friends_asked = true
    @friends_due = [Time.now + delay, say || (@friends_due && @friends_due[1]) || false]
  end

  def self.friends_tick
    due = @friends_due
    return if due.nil? || Time.now < due[0] || @friends_thread&.alive?

    @friends_due = nil
    say = due[1]
    @friends_thread = Thread.new do
      names = friends_ask('befriend list all')
      names = friends_ask('befriend list') if names.nil?
      if names
        settings['reader-friend-list'] = names
        save_settings
      end
      if say
        text = if names.nil? then 'The befriend list did not come back; try *lode read friends again.'
               elsif names.empty? then 'Your befriend list is empty: only people on it are read coming and going.'
               else "#{names.size} on your befriend list: #{names.join(', ')}."
               end
        reader_notice(text)
      end
    rescue StandardError
      nil
    end
  end

  # The names on the list, [] for none, nil when nothing came back.
  def self.friends_ask(command)
    return nil if LodeCharManager.open?

    lines = Lich::Util.issue_command(command, FRIENDS_START, /<prompt/, include_end: false, timeout: 6, silent: true,
                                                                        usexml: false, quiet: true)
    return nil if lines.nil? || lines.empty?

    Array(lines).filter_map { |l| FRIEND_ROW.match(strip_xml(l.to_s))&.[](1) }.uniq
  rescue StandardError
    nil
  end

  def self.reader_yours?(text, source = nil)
    return true if source.is_a?(Array) && source.any? { |seg| READER_YOURS_KINDS.include?(seg[1].to_s) }

    text.match?(READER_YOU) || text.match?(READER_YOURS_LINE) || text.match?(/"[^"]+"/)
  end

  # What the page announces: the newest batch and its number. Taking the
  # lines waiting makes the next batch; with none waiting it stays as it was.
  def self.reader_state
    on = reader_on?
    reader_mutex.synchronize do
      list = @reader_pending
      if list && !list.empty?
        keep = []
        size = 0
        list.reverse_each do |t|
          break if size + t.size > READER_KEEP && !keep.empty?

          keep.unshift(t[0, READER_KEEP])
          size += t.size + 1
        end
        @reader_n = (@reader_n || 0) + 1
        @reader_said = keep.join("\n")
        @reader_loud = on || @reader_forced # *lode read test's line is read with reading off
        @reader_forced = false
        list.clear
      end
      @reader_said = nil unless on || @reader_loud
      now = reader_now
      { on: on, to: reader_to, now: now, screen: now != 'voice' && (on || @reader_loud) ? true : false, n: @reader_n.to_i, text: @reader_said }
    end
  end

  # *lode read, and READ in the toolbar (word nil): switches reading on or off.
  def self.reader_command(word)
    case (w = word.to_s.downcase)
    when '' then settings['reader'] = !reader_on?
    when 'on' then settings['reader'] = true
    when 'off' then settings['reader'] = false
    when 'stop', 'hush' then return voice_stop
    when 'auto', 'screen', 'voice', 'both'
      settings['reader-to'] = w
      settings['reader'] = true
    when 'test'
      return reader_test
    when 'friends'
      return friends_fetch(say: true)
    else
      return reader_notice('*lode read switches reading aloud on or off. *lode read on, *lode read off; *lode read auto, *lode read screen, *lode read voice or *lode read both ' \
                           'for where it goes; *lode read stop hushes the voice (so does Ctrl); *lode read test says a line; *lode read friends ' \
                           'asks for your befriend list again. SETTINGS, Screen reader picks what is read.')
    end
    save_settings
    unless reader_on?
      voice_stop
      reader_mutex.synchronize do
        (@reader_pending ||= []).clear
        @reader_loud = false
        @reader_said = nil
      end
    end
    return reader_notice('Reading aloud is off.') unless reader_on?

    reader_notice("Reading aloud to #{reader_where}.")
    if reader_now != 'voice' && !screen_reader_running? && OS_KIND == :windows
      reader_notice('No screen reader is running, so nothing will be heard: start Narrator (Win+Ctrl+Enter) or NVDA, ' \
          "or type *lode read auto (the computer's voice until one runs).")
    end
  end

  # The reader's own answers: shown, and read where reading goes (on or
  # not), so *lode read is heard even with Lich's lines left out. The line it
  # shows is marked as read, so it is not read twice.
  def self.reader_notice(text)
    msg(text)
    shown = "[lode] #{text}".gsub(/\s+/, ' ').strip
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    reader_mutex.synchronize { (@reader_recent ||= []) << [shown, now] }
    reader_say_now(text)
  end

  # Read now, both ways as reading goes, whether it is on or not.
  def self.reader_say_now(text)
    if reader_now != 'voice'
      reader_mutex.synchronize do
        (@reader_pending ||= []) << text
        @reader_forced = true
      end
    end
    voice_say(text, force: true) if reader_now != 'screen'
  end

  # A line read both ways at once, reading on or not.
  def self.reader_test
    text = "LODE reads this to #{reader_where}."
    if reader_now != 'voice'
      reader_mutex.synchronize do
        (@reader_pending ||= []) << text
        @reader_forced = true
      end
    end
    voice_say(text, force: true) if reader_now != 'screen'
    msg(reader_on? ? 'A test line, read now.' : 'A test line, read now (reading aloud itself is off: *lode read turns it on).')
  end

  # SETTINGS' Screen reader tab.
  def self.reader_fields
    voices = [{ value: '', label: "The computer's default voice" }] + voice_names.map { |n| { value: n, label: n } }
    to = READER_TO.map { |k, v| { value: k, label: "To #{v}" } }
    [{ key: 'reader', type: :checkbox, label: 'Read new game text aloud (READ in the toolbar, or type *lode read)' },
     { key: 'reader-to', type: :select, label: 'Read it', options: to,
       tooltip: 'A screen reader speaks with its own voice and keys; the computer\'s voice needs no screen reader' },
     { key: 'reader-story', type: :checkbox, label: 'The story (the game\'s main window)' },
     { key: 'reader-others', type: :checkbox, label: 'Others\' actions in the story (off: only speech, thoughts, the room and what concerns you)',
       tooltip: 'Off skips story lines about other people and creatures (Bob nods. A troll arrives.); speech, whispers, thoughts, ' \
                'the room, your own actions and anything done to you are still read' },
     { key: 'reader-moves', type: :select, label: 'People coming and going in the story',
       options: [{ value: 'friends', label: 'Only your befriend list (BEFRIEND)' }, { value: 'all', label: 'Everyone' },
                 { value: 'none', label: 'No one' }],
       tooltip: 'Bob just arrived, Bob just went north, Bob followed. *lode read friends asks the game for the list again' },
     { key: 'reader-lich', type: :checkbox, label: 'Lich and script messages (echo, respond, --- Lich:)',
       tooltip: 'Off: only the game is read. The reader\'s own answers to *lode read are always read' },
     { key: 'reader-speech', type: :checkbox, label: 'Speech' },
     { key: 'reader-thoughts', type: :checkbox, label: 'Thoughts' },
     { key: 'reader-announcements', type: :checkbox, label: 'Announcements' },
     { key: 'reader-windows', type: :checkbox, label: 'Your own windows (familiar, deaths, logons...)' },
     { key: 'reader-voice', type: :select, label: 'Voice', options: voices },
     { key: 'reader-rate', type: :number_input, label: 'Voice speed (-10 slow to 10 fast)', min: -10, max: 10 },
     { key: 'reader-volume', type: :number_input, label: 'Voice volume (0 - 100)', min: 0, max: 100, step: 5 }]
      .map { |f| f.merge(group: 'Screen reader') }
  end
end

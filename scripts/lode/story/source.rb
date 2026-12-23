# Where the story's text comes from.

module Lode
  # Asks the window for one redraw however many lines come before it draws.
  def self.story_changed
    q = @story_events
    return unless q

    l6_lock.synchronize do
      q << [:story] unless @story_pending
      @story_pending = true
    end
  end

  def self.story_take
    l6_lock.synchronize { @story_pending = false }
    wait = STORY_PAINT - (l6_now - @story_painted.to_f)
    sleep(wait) if wait.positive?
    @story_painted = l6_now
  end

  def self.story_frac = (@story_frac ||= Hash.new(0.0))
  def self.story_splits = (@story_splits ||= {})

  # Scrolls a story window by wheel pixels (positive: toward the newest;
  # 100 is one notch, STORY_STEP lines), or to the newest with nil. A
  # touchpad's small movements add up to whole lines instead of each one
  # jumping a notch. The first scroll back from the newest splits the window
  # where the pointer is (at: its share of the window's height), as Saga
  # does: the lines scrolled to above, the live ones below.
  def self.story_scroll(id, pixels, at: nil)
    story_mutex.synchronize do
      if pixels.nil?
        story_back[id] = 0
        story_frac[id] = 0.0
        story_splits.delete(id)
        next
      end

      last = [story_lines[id].size - 1, 0].max
      lines = story_frac[id] + pixels.to_f / 100 * STORY_STEP
      n = lines.truncate
      story_frac[id] = lines - n
      was = story_back[id]
      story_back[id] = (was - n).clamp(0, last)
      if story_back[id].zero?
        # At the newest: going on down adds nothing up; going up keeps adding.
        story_frac[id] = 0.0 if pixels.positive?
        story_splits.delete(id)
      elsif was.zero?
        story_splits[id] = (at || 0.6).to_f.clamp(*STORY_SPLIT).round(3)
      end
    end
  end

  def self.story_state
    return nil unless board?(settings['design'])

    split = settings['story-split'] != false
    ids = ['story'] + saga_streams.map { |st| st['id'] }
    # Speech, thoughts and announcements as story windows, when shown.
    ids += L6_FEEDS & l6_layout[0].keys if story_native? && !feed_pictures?
    story_mutex.synchronize do
      ids.to_h do |id|
        list = story_lines[id]
        if story_native?
          serial = story_serial[id]
          floor = serial - [list.size, STORY_NATIVE_SEND].min
          asked, ends = story_history[id]
          story_history.delete(id) if ends && ends <= Process.clock_gettime(Process::CLOCK_MONOTONIC)
          # Never fewer than the newest STORY_NATIVE_LIVE, whatever was asked.
          count = story_history[id] ? [serial - [asked, floor].max, STORY_NATIVE_LIVE].max : STORY_NATIVE_LIVE
          sent = list.last(count.clamp(0, STORY_NATIVE_SEND))
          next [id, { wire: sent.map { |l| l[3] }, serial: serial - sent.size, floor: floor, total: list.size }]
        end

        back = story_back[id]
        view = { lines: list[0, list.size - back].last(STORY_SEND), back: back, total: list.size }
        if split && back.positive?
          view[:split] = story_splits[id] || 0.6
          view[:live] = list.last(STORY_LIVE)
        end
        [id, view]
      end
    end
  end

  # --- where the story's text comes from ----------------------------------
  # What the front end is sent, as it is sent. Lich writes the game's lines
  # to the client after every downstream hook, so a quiet command's reply
  # (hidden by the suppressor Lich runs last) stays hidden here too, and it
  # writes the scripts' respond and _respond output in the order the front
  # end gets it, escaped as the front end gets it. A Saga panel's stream push
  # is one write of many lines; read with the game's text, as Saga reads it,
  # none of them reaches the story. ClientTap is prepended to the client
  # socket and copies each queued write onto a bounded queue; this script's
  # own thread reads it, so the game thread does no more than a push.
  module ClientTap
    class << self
      attr_accessor :sink
    end

    private

    def enqueue_item_locked(item)
      result = super
      begin
        ClientTap.sink&.call(self, item)
      rescue StandardError
        nil
      end
      result
    end
  end

  # The client the front end reads: an attached detachable client gets all
  # the game's output and the scripts', else the main client does.
  # @return [Lich::Common::SynchronizedSocket, nil]
  def self.story_client
    registry = $_DETACHABLE_CLIENT_REGISTRY_
    detached = registry.respond_to?(:primary) ? registry.primary : nil
    client = detached || $_DETACHABLE_CLIENT_ || $_CLIENT_
    story_tappable?(client) ? client : nil
  rescue StandardError
    nil
  end

  def self.story_tappable?(client)
    defined?(Lich::Common::SynchronizedSocket) && client.is_a?(Lich::Common::SynchronizedSocket) &&
      Lich::Common::SynchronizedSocket.private_method_defined?(:enqueue_item_locked) ? true : false
  end

  # Taps client (once: the module stays, quiet, when the script stops).
  def self.story_tap(client)
    sc = client.singleton_class
    sc.prepend(ClientTap) unless sc.include?(ClientTap)
    @story_watched = client
  end

  # A queued write as text: puts ends each piece with a newline, as IO#puts does.
  def self.story_item_text(item)
    kind, args, = item
    return nil unless %i[puts write].include?(kind)

    pieces = Array(args).flatten.map { |a| story_utf8(a.to_s) }
    return "\n" if kind == :puts && pieces.empty?

    pieces = pieces.map { |t| t.end_with?("\n") ? t : "#{t}\n" } if kind == :puts
    pieces.join
  end

  # Lich's strings are UTF-8 as a rule; bytes that are not are read as the
  # game sends them (Windows-1252), as Saga reads them.
  def self.story_utf8(text)
    return text if text.encoding == Encoding::UTF_8 && text.valid_encoding?

    utf = text.dup.force_encoding(Encoding::UTF_8)
    return utf if utf.valid_encoding?

    text.dup.force_encoding(Encoding::Windows_1252).encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
  end

  # The story's text, and the commands from the command hook (story_command):
  # from the front end's stream when there is a front end to tap, else from a
  # downstream hook and Lich's script-output buffer.
  def self.watch_story(events)
    @story_epoch = nil
    @story_history = nil
    @story_events = events
    stop_story_sources
    client = story_client
    client ? watch_client_story(client) : watch_hook_story
    load_sound
  end

  def self.watch_client_story(client)
    queue = SizedQueue.new(STORY_TAP_MAX)
    story_tap(client)
    ClientTap.sink = proc do |sock, item|
      queue.push([sock, item], true) if sock.equal?(@story_watched)
    rescue ThreadError
      nil # full: the reader is gone or far behind
    end
    @story_reader = Thread.new do
      parser = story_parser(:auto)
      loop do
        got = queue.pop(timeout: 1)
        text = got && story_item_text(got[1])
        story_feed(parser, text) if text && !text.empty?
        now = story_client
        if now && !now.equal?(@story_watched) # the front end came back on a new connection
          story_tap(now)
          parser = story_parser(:auto)
        end
      rescue StandardError
        nil
      end
    end
  end

  # With no front end to tap: the game's text from a downstream hook run
  # after Lich's quiet-command suppressor, and the scripts' output from
  # Lich's buffer, a line at a time (see story_script_line).
  def self.watch_hook_story
    @story_game = story_parser(true)
    hook = proc do |chunk|
      begin
        if chunk.is_a?(String)
          story_feed(@story_game, chunk) if @story_game
          @story_prompted = true if chunk.include?('<prompt')
        end
      rescue StandardError
        nil
      end
      chunk
    end
    begin
      DownstreamHook.add(STORY_HOOK, hook, priority: story_hook_priority, persist: false)
    rescue ArgumentError
      DownstreamHook.add(STORY_HOOK, hook)
    end
    @story_reader = Thread.new do
      script = story_parser(false)
      Buffer.streams = Buffer::SCRIPT_OUTPUT
      loop do
        line = Buffer.gets.to_s
        begin
          # The game's prompt closes whatever a script left open, as it does for Saga.
          if @story_prompted
            @story_prompted = false
            script.restart
          end
          story_script_line(script, line)
        rescue StandardError
          nil
        end
      end
    end
  end

  # A parser whose lines go to story_route, and its hidden feeds' lines to
  # the triggers. game: as StoryParser takes it.
  def self.story_parser(game)
    parser = StoryParser.new(game: game) { |segs, markup, from_game| story_route(segs, markup, from_game) }
    parser.on_hidden = proc { |text, from| story_triggers(text); story_from_stream(from, text) } unless game == false
    parser.on_prompt = proc { |text| story_prompt(text) } unless game == false
    parser
  end

  # Below Lich's quiet-command suppressor, the last hook: lower runs later.
  def self.story_hook_priority
    base = defined?(Lich::Util::CAPTURE_SUPPRESSOR_PRIORITY) ? Lich::Util::CAPTURE_SUPPRESSOR_PRIORITY : -1_000_000_000
    base - 1
  end

  # One line from the script-output buffer (when there is no front end to
  # tap). Markup (Lich's presets, a panel's dialogs and stream pushes) is
  # read as the game's text is, and so is every line while one is open: a
  # panel's stream push comes as many lines, and those between its push and
  # pop have no markup of their own. Plain respond text is shown as sent.
  def self.story_script_line(parser, line)
    if parser.inside? || story_markup?(line)
      parser.feed("#{line}\n")
      parser.drop_hold
    else
      parser.line(line)
    end
  end

  # Whether a script's line carries front-end markup (see STORY_FE_TAG).
  def self.story_markup?(line)
    return false unless line.include?('<')

    line.scan(STORY_FE_TAG).any? do |close, name, attrs|
      next false unless STORY_FE_TAGS.include?(name)

      !close.empty? || attrs.end_with?('/') || attrs =~ /\A\s+[\w-]+\s*=/ ||
        line =~ %r{</#{Regexp.escape(name)}\s*>}i
    end
  end

  def self.stop_story
    stop_story_sources
    @story_events = nil
    @story_pending = false
  end

  def self.stop_story_sources
    ClientTap.sink = nil
    DownstreamHook.remove(STORY_HOOK) rescue nil
    @story_reader&.kill
    @story_reader = @story_game = @story_watched = nil
    @story_prompted = false
  end

  # The game's prompt in the story (story-prompt), as Saga shows it: ">",
  # or with its status letters ("R>" in roundtime). The story window only
  # adds lines, so the prompt waits: a command sent next goes on its line
  # (R>look), as in Saga; anything else the game or a script says first
  # puts it on a line of its own above that. Prompts with nothing between
  # them (a script's hidden command) make one line, not many.
  def self.story_prompt_on? = settings['story-prompt'] == true

  def self.story_prompt(text)
    @story_prompt_pending = text.to_s[0, 40] if story_prompt_on?
  end

  # The waiting prompt, taken: nil when there is none.
  def self.story_prompt_take
    pending = @story_prompt_pending
    @story_prompt_pending = nil
    story_prompt_on? ? pending : nil
  end

  # A command as it was sent, from the command hook.
  def self.story_command(text)
    text = text.to_s.strip
    # Empty, or the front end's own (Saga's _menu, _drag...): not shown, as Saga does not.
    return if text.empty? || text.start_with?('_') || settings['local-echo'] == false

    shown = "#{story_prompt_take || '>'}#{text}"
    story_route([[shown, 'commands']], shown, false, prompted: true)
  end

  # The folders each system keeps fonts in (the user's own included).
  def self.font_dirs
    home = (Dir.home rescue nil)
    case OS_KIND
    when :windows
      [ENV['WINDIR'] && File.join(ENV['WINDIR'], 'Fonts'),
       ENV['LOCALAPPDATA'] && File.join(ENV['LOCALAPPDATA'], 'Microsoft', 'Windows', 'Fonts')]
    when :mac
      ['/Library/Fonts', '/System/Library/Fonts', home && File.join(home, 'Library', 'Fonts')]
    else
      ['/usr/share/fonts', '/usr/local/share/fonts',
       home && File.join(home, '.local', 'share', 'fonts'), home && File.join(home, '.fonts')]
    end.compact.map { |d| d.tr('\\', '/') }.select { |d| File.directory?(d) }
  end

  # Whether the system has Fira Code (for the story's character widths).
  # Windows keeps fonts in one folder; Mac and Linux file them in subfolders,
  # and Linux can also ask fontconfig.
  def self.fira_installed?
    pattern = OS_KIND == :windows ? 'Fira*Code*' : File.join('**', '*[Ff]ira*[Cc]ode*')
    return true if font_dirs.any? { |d| !Dir.glob(File.join(d, pattern)).empty? }
    return false unless OS_KIND == :linux && command_path('fc-list')

    IO.popen(['fc-list', ':', 'family'], err: File::NULL, &:read).to_s.match?(/\bFira Code\b/i)
  rescue StandardError
    false
  end

  # The full path of a program on PATH, else nil.
  def self.command_path(name)
    ENV['PATH'].to_s.split(File::PATH_SEPARATOR).each do |dir|
      next unless dir.start_with?('/')

      path = File.join(dir, name)
      return path if File.file?(path) && File.executable?(path)
    end
    nil
  end
end

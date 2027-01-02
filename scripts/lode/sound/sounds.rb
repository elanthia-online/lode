# Highlight sounds.

module Lode
  # --- sounds: Saga's highlight sounds -------------------------------------------
  # Windows plays them itself. A Mac plays them with afplay; Linux with the
  # first of PulseAudio's or PipeWire's player, else ALSA's (.wav only), and
  # .mp3 with mpg123 or ffplay when there is one.
  SOUND_PLAYERS = { mac: %w[afplay], linux: %w[paplay pw-play aplay] }.freeze
  LINUX_MP3 = { 'mpg123' => %w[-q], 'ffplay' => %w[-nodisp -autoexit -loglevel quiet] }.freeze

  def self.sound_missing_note
    case OS_KIND
    when :windows then 'Sounds cannot play here (no Windows sound).'
    when :mac then 'Sounds cannot play here (afplay, the Mac sound player, is missing).'
    else 'Sounds cannot play here: install paplay (PulseAudio or PipeWire) or aplay (alsa-utils).'
    end
  end

  # A sound's file, with ~ for the home folder on a Mac or Linux.
  def self.sound_file(file)
    file = file.to_s.strip
    OS_KIND != :windows && file.start_with?('~') ? File.expand_path(file) : file
  rescue StandardError
    file
  end

  def self.load_sound
    return @sound_ready unless @sound_ready.nil?

    @sound_ready = false
    unless OS_KIND == :windows
      @sound_cmd = SOUND_PLAYERS.fetch(OS_KIND, []).filter_map { |n| command_path(n) }.first
      @mp3_cmd = LINUX_MP3.filter_map { |n, flags| (found = command_path(n)) && [found, *flags] }.first if OS_KIND == :linux
      return @sound_ready = !@sound_cmd.nil?
    end

    require 'ffi'
    unless const_defined?(:WinSound, false)
      mod = Module.new
      mod.extend(FFI::Library)
      mod.ffi_lib 'winmm'
      mod.attach_function :PlaySound, [:string, :pointer, :uint], :bool
      const_set(:WinSound, mod)
    end
    @sound_ready = true
  rescue StandardError, LoadError
    @sound_ready = false
  end

  def self.story_sound(file)
    sound_play(file) if settings['sounds'] != false
  end

  def self.sound_play(file)
    return unless @sound_ready && file.is_a?(String) && !file.empty?

    now = l6_now
    @sound_at ||= {}
    return if @sound_at[file] && now - @sound_at[file] < SOUND_GAP

    @sound_at[file] = now
    path = sound_file(file)
    return unless File.file?(path)
    if OS_KIND == :windows && mp3?(path)
      WinSound.PlaySound(nil, nil, 0) # a .wav still playing
      return mp3_play(path)
    end
    if OS_KIND == :windows # SND_ASYNC | SND_FILENAME
      mp3_stop
      return path.ascii_only? ? WinSound.PlaySound(path, nil, 0x0001 | 0x00020000) : sound_play_wide(path)
    end

    play_sound_file(path)
  rescue StandardError
    nil
  end

  # A Windows path with letters PlaySound's plain form cannot take.
  def self.sound_play_wide(path)
    unless const_defined?(:WinSoundWide, false)
      mod = Module.new
      mod.extend(FFI::Library)
      mod.ffi_lib 'winmm'
      mod.attach_function :PlaySoundW, [:pointer, :pointer, :uint], :bool
      const_set(:WinSoundWide, mod)
    end
    @sound_wide = FFI::MemoryPointer.from_string("#{path}\0".encode('UTF-16LE').b)
    WinSoundWide.PlaySoundW(@sound_wide, nil, 0x0001 | 0x00020000)
  end

  # Plays a file with the Mac or Linux player, cutting off the one before
  # as Windows does, so sounds never pile up.
  def self.play_sound_file(path)
    # Only a player still running is stopped: once it ends (and is reaped)
    # its process number may belong to something else.
    if @sound_waiter&.alive?
      begin
        Process.kill('TERM', @sound_waiter.pid)
      rescue StandardError
        nil
      end
    end
    player = @mp3_cmd && mp3?(path) ? @mp3_cmd : [@sound_cmd]
    pid = Process.spawn(*player, path, in: File::NULL, out: File::NULL, err: File::NULL)
    @sound_waiter = Process.detach(pid)
  end

  # --- MP3 sounds ------------------------------------------------------------------
  # PlaySound reads .wav only, so Windows' media player (MCI) plays .mp3. It
  # answers only the thread that opened a sound: one thread plays them all,
  # taking paths from a queue (nil: stop).
  def self.mp3?(path) = File.extname(path.to_s).casecmp?('.mp3')

  def self.mp3_play(path)
    @mp3_queue ||= Queue.new
    @mp3_queue << path
    return if @mp3_thread&.alive?

    @mp3_thread = Thread.new do
      loop { mp3_next }
    rescue StandardError, LoadError => e
      Lich.log "error: lode: mp3 player: #{e.class}: #{e.message}"
    ensure
      mci('close lode') rescue nil
    end
  end

  # Cuts off the MP3 playing, as a new sound does.
  def self.mp3_stop
    @mp3_queue << nil if @mp3_thread&.alive?
  end

  # Plays the next path, letting go of the file when it ends.
  def self.mp3_next
    path = @mp3_queue.pop
    path = @mp3_queue.pop until @mp3_queue.empty? # the newest
    mci('close lode')
    return unless path

    code, = mci("open \"#{path.tr('/', '\\')}\" type mpegvideo alias lode")
    code, = mci('play lode') if code.zero?
    unless code.zero?
      Lich.log "info: lode: Windows cannot play a sound (MCI error #{code})"
      @story_events << [:dialog, :sound_failed, File.basename(path)] if @dialog && @story_events
    end
    sleep 0.1 while code.zero? && @mp3_queue.empty? && mci('status lode mode')[1] == 'playing'
    mci('close lode')
  end

  # One MCI command: [error code, answer].
  def self.mci(command)
    unless const_defined?(:WinMci, false)
      mod = Module.new
      mod.extend(FFI::Library)
      mod.ffi_lib 'winmm'
      mod.attach_function :mciSendStringW, %i[pointer pointer uint pointer], :uint, blocking: true
      const_set(:WinMci, mod)
    end
    answer = FFI::MemoryPointer.new(:uint16, 128)
    code = WinMci.mciSendStringW(FFI::MemoryPointer.from_string("#{command}\0".encode('UTF-16LE').b), answer, 128, nil)
    [code, answer.read_bytes(256).force_encoding('UTF-16LE').encode('UTF-8', invalid: :replace, undef: :replace)[/\A[^\0]*/]]
  end

  # --- alert sounds: announcements, whispers to you, focused thoughts ---------------
  # settings['alert-<kind>'] turns one on; settings['alert-<kind>-sound'] is
  # 'default' or the file name of one of the system's own sounds.
  ALERT_KINDS = { 'announce' => 'announcement', 'whispers' => 'whisper to you', 'focused' => 'focused thought',
                  'ready' => 'hotbar button that is ready again', 'calendar' => 'calendar alarm',
                  'apart' => 'separated group (GROUP over the map)' }.freeze
  ALERT_DEFAULTS = {
    windows: { 'announce' => 'Windows Notify System Generic.wav', 'whispers' => 'Windows Notify Messaging.wav',
               'focused' => 'Windows Notify Email.wav', 'ready' => 'Windows Notify Calendar.wav', 'calendar' => 'Alarm01.wav', 'apart' => 'Alarm05.wav', :rest => %w[notify.wav chimes.wav ding.wav] },
    mac: { 'announce' => 'Glass.aiff', 'whispers' => 'Ping.aiff', 'focused' => 'Submarine.aiff', 'ready' => 'Tink.aiff', 'calendar' => 'Hero.aiff', 'apart' => 'Sosumi.aiff', :rest => %w[Pop.aiff Tink.aiff] },
    linux: { 'announce' => 'message.oga', 'whispers' => 'message-new-instant.oga', 'focused' => 'bell.oga', 'calendar' => 'alarm-clock-elapsed.oga', 'apart' => 'dialog-warning.oga',
             :rest => %w[complete.oga dialog-information.oga] }
  }.freeze
  ALERT_MAX = 200 # sounds in the list
  # A player whispering to you, as read: Arlen whispers, "Hi." or (OOC)
  # Arlen's player whispers, "Hi." To the group and aloud say so, and the
  # game's own whisperers (a voice, the sprite) are not a bare name.
  ALERT_WHISPER = /\A(?:\(OOC\) )?(?:The ghost of )?[A-Z][A-Za-z'-]*(?:'s player)?(?: [a-z]+ly)? whispers, "/.freeze
  ALERT_FOCUSED = /\A\[Focused\]/.freeze # [Focused to Arlen] is your own

  # Where the system keeps its sounds.
  def self.alert_globs
    case OS_KIND
    when :windows then ["#{(ENV['SystemRoot'] || ENV['WINDIR'] || 'C:/Windows').tr('\\', '/')}/Media/*.wav"]
    when :mac then ['/System/Library/Sounds/*.aiff']
    else # aplay reads .wav only
      %w[/usr/share/sounds/freedesktop/stereo/*.oga /usr/share/sounds/freedesktop/stereo/*.ogg].reject { File.basename(@sound_cmd.to_s) == 'aplay' } +
        %w[/usr/share/sounds/freedesktop/stereo/*.wav /usr/share/sounds/alsa/*.wav /usr/share/sounds/*.wav]
    end
  end

  # The system's sounds, file name => path, looked up once.
  def self.alert_sounds
    @alert_sounds ||= alert_globs.flat_map { |g| Dir.glob(g) }.uniq { |p| File.basename(p) }
                                 .sort_by { |p| File.basename(p).downcase }.first(ALERT_MAX).to_h { |p| [File.basename(p), p] }
  rescue StandardError
    {}
  end

  # The sound a kind has until you pick one: the first of its choices the system has.
  def self.alert_default(kind)
    d = ALERT_DEFAULTS.fetch(OS_KIND, ALERT_DEFAULTS[:linux])
    names = alert_sounds.keys
    [d[kind], *d[:rest]].filter_map { |want| names.find { |n| n.casecmp?(want.to_s) } }.first || names.first
  end

  def self.alert_file(kind, name = settings["alert-#{kind}-sound"])
    return name if alert_custom?(name) && File.file?(name)

    alert_sounds[name] || alert_sounds[alert_default(kind)]
  end

  # The list SETTINGS offers for a kind, your own file (Browse...) second.
  def self.alert_options(kind)
    usual = alert_default(kind)
    mine = settings["alert-#{kind}-sound"]
    [{ value: 'default', label: usual ? "Default (#{File.basename(usual, '.*')})" : 'Default (no system sounds found)' }] +
      (alert_custom?(mine) ? [alert_own_option(mine)] : []) +
      alert_sounds.keys.map { |n| { value: n, label: File.basename(n, '.*') } }
  end

  def self.alert(kind)
    sound_play(alert_file(kind)) if settings["alert-#{kind}"] == true
  end

  # A line that reached a feed.
  def self.alert_feed(kind, text)
    if kind == :announcements then alert('announce')
    elsif kind == :thoughts && text.match?(ALERT_FOCUSED) then alert('focused')
    end
  end

  def self.alert_whisper?(line)
    line.include?(' whispers') && feed_decode(line.gsub(/<[^>]+>/, '')).strip.match?(ALERT_WHISPER)
  end

  # The game's text, for whispers to you (they come in the story, not a feed).
  def self.alert_scan(chunk)
    return unless settings['alert-whispers'] == true && chunk.include?(' whispers')

    alert('whispers') if chunk.each_line.any? { |line| alert_whisper?(line) }
  end

  # Play beside a sound's list in SETTINGS: the one picked there, saved or not.
  def self.alert_try(kind, name)
    return dialog_note(sound_missing_note, error: true) unless @sound_ready

    file = alert_file(kind, name.to_s)
    return dialog_note('This computer has no system sounds where LODE looks for them.', error: true) unless file

    (@sound_at ||= {}).delete(file)
    sound_play(file)
  end

  # --- Browse... for an alert sound -------------------------------------------------
  # The system's own Open window. It runs in a program of its own: it waits
  # for you without holding the suite up, and nothing it loads is in Lich.
  PICK_TITLE = 'Choose a sound for LODE'.freeze
  PICK_SOURCE = <<~'PICK'.freeze
      # frozen_string_literal: true

      # Windows' Open window for LODE's Browse... button: prints the file
      # picked, nothing when it was cancelled.
      #   rubyw pick_sound.rb TITLE [FOLDER]
      require 'fiddle/import'

      module LodePick
        extend Fiddle::Importer
        dlload 'comdlg32', 'user32'
        extern 'int GetOpenFileNameW(void*)'
        extern 'unsigned int CommDlgExtendedError()'
        extern 'void* CreateWindowExW(unsigned int, void*, void*, unsigned int, int, int, int, int, void*, void*, void*, void*)'
        extern 'int SetProcessDPIAware()'

        ROOM = 4096 # characters for the path
        FLAGS = 0x80000 | 0x1000 | 0x800 | 0x8 | 0x4 # explorer look, the file and folder must exist, folder kept, no read-only box

        def self.wide(text) = "#{text}\0".encode('UTF-16LE')

        # @return [Array(String, Integer)] the path ('' for none) and Windows' error (0: none, or cancelled)
        def self.open(title, folder = nil, name = '')
          SetProcessDPIAware()
          # An unseen window kept on top owns it, so it opens over the game.
          owner = CreateWindowExW(0x8 | 0x80, wide('Static'), wide(title), 0x80000000, 0, 0, 0, 0, nil, nil, nil, nil)
          file = wide(name).b.ljust(ROOM * 2, "\0".b)
          filter = wide("Sound files (*.wav, *.mp3)\0*.wav;*.mp3\0")
          caption = wide(title)
          start = folder.to_s.empty? ? nil : wide(folder.tr('/', '\\'))
          at = ->(s) { s ? Fiddle::Pointer[s].to_i : 0 }
          # OPENFILENAMEW, 64-bit
          ofn = [152, owner.to_i, 0, at.(filter), 0, 0, 1, at.(file), ROOM, 0, 0, at.(start), at.(caption), FLAGS, 0, 0, 0, 0, 0, 0, 0, 0, 0]
                .pack('L x4 Q Q Q Q L L Q L x4 Q L x4 Q Q L S S Q Q Q Q Q L L')
          return ['', CommDlgExtendedError()] if GetOpenFileNameW(ofn).zero?

          [file.dup.force_encoding('UTF-16LE').encode('UTF-8')[/\A[^\0]*/], 0]
        end
      end

      if $PROGRAM_NAME == __FILE__
        $stdout.binmode
        $stdout.write(LodePick.open(*ARGV).first)
      end
  PICK

  # What the sound player here can play.
  def self.alert_types
    case OS_KIND
    when :windows then %w[.wav .mp3]
    when :mac then %w[.aiff .aif .wav .mp3 .m4a .aac .caf]
    else (File.basename(@sound_cmd.to_s) == 'aplay' ? %w[.wav] : %w[.wav .oga .ogg .flac]) + (@mp3_cmd ? %w[.mp3] : [])
    end
  end

  # A sound of your own: a full path, kept in the same setting as the list's names.
  def self.alert_custom?(value) = value.to_s.match?(%r{\A(?:[A-Za-z]:[\\/]|[\\/])})

  # The command that opens the system's file window, nil when there is none.
  def self.pick_command(folder)
    case OS_KIND
    when :windows
      path = File.join(DATA_DIR, 'lode', 'pick_sound.rb')
      FileUtils.mkdir_p(File.dirname(path))
      File.binwrite(path, PICK_SOURCE) unless File.file?(path) && File.binread(path) == PICK_SOURCE
      ruby = RbConfig.ruby.sub(/ruby(\.exe)?\z/i, 'rubyw.exe')
      [File.file?(ruby) ? ruby : RbConfig.ruby, path, PICK_TITLE, folder.to_s]
    when :mac
      ['/usr/bin/osascript', '-e', "POSIX path of (choose file with prompt \"#{PICK_TITLE}\" of type {\"public.audio\"})"]
    else
      if (zenity = command_path('zenity'))
        [zenity, '--file-selection', "--title=#{PICK_TITLE}", "--file-filter=Sounds | #{alert_types.map { |t| "*#{t}" }.join(' ')}"]
      elsif (kdialog = command_path('kdialog'))
        [kdialog, '--title', PICK_TITLE, '--getopenfilename', folder || Dir.home, alert_types.map { |t| "*#{t}" }.join(' ')]
      end
    end
  end

  # Browse...: opens the file window; what is picked comes back as an event.
  def self.alert_browse(kind)
    return dialog_note('The file window is already open. Look behind this one.', error: true) if @pick_thread&.alive?

    now = settings["alert-#{kind}-sound"]
    command = pick_command(alert_custom?(now) ? File.dirname(now) : nil)
    return dialog_note('Browse needs zenity or kdialog installed.', error: true) unless command

    events = @story_events
    rev = @dialog[:rev]
    @pick_thread = Thread.new do
      IO.popen(command, 'rb', err: File::NULL) do |io|
        @pick_pid = io.pid
        path = io.read.force_encoding('UTF-8').chomp
        events << [:dialog, :alert_picked, kind, path, rev] unless path.empty?
      end
    rescue StandardError => e
      Lich.log "error: lode: file window: #{e.class}: #{e.message}"
    ensure
      @pick_pid = nil
    end
  end

  # The file picked: added to that alert's list and chosen there. Okay keeps it.
  def self.alert_picked(kind, path, rev)
    return unless @dialog && @dialog[:kind] == 'settings' && @dialog[:rev] == rev

    path = path.to_s.tr('\\', '/') if OS_KIND == :windows
    unless path.valid_encoding? && path.length <= 1000 && alert_custom?(path) && File.file?(path)
      return dialog_note('That file cannot be opened.', error: true)
    end
    unless alert_types.include?(File.extname(path).downcase)
      return dialog_note("#{File.basename(path)} cannot be played here. Pick a #{alert_types.join(', ')} file.", error: true)
    end

    draft = @dialog[:draft]
    field = settings_section_fields(draft['sections']).find { |f| f[:key] == "alert-#{kind}-sound" }
    field[:options] = field[:options].reject { |o| alert_custom?(o[:value]) }.insert(1, alert_own_option(path))
    field[:turn] = field[:turn].to_i + 1 # a new control, so the page shows the new choice
    draft['values'][field[:key]] = path
    dialog_note("#{File.basename(path)} chosen. Play to hear it, Okay to keep it.")
  end

  def self.alert_own_option(path) = { value: path, label: "Mine: #{File.basename(path, '.*')}" }

  def self.pick_stop
    Process.kill(:KILL, @pick_pid) if @pick_pid
    @pick_thread&.kill
    @pick_thread = @pick_pid = nil
  end

  # --- the window after the game session ends ----------------------------------------
  # settings['stay-open'], off until ticked. Lich closes its windows as it
  # exits, so the program above opens one of its own in the same place: the
  # story's last lines, why the session ended, and a Reconnect button.
  SIGNED_OUT_LINES = 400
  SIGNED_OUT_WAIT = 3 # seconds this window stays for that one to appear

  # Why the session is ending, in words; nil when it is not (the script was
  # stopped or restarted) or the window's X was what ended it.
  def self.signed_out_why(reason)
    return 'You logged out.' if @quit_typed
    return nil if reason.nil? || end_session?
    return 'You logged out.' if reason == :user_exit

    said = @end_said && l6_now - @end_said[1] < RECONNECT_SAID ? @end_said[2].to_s : ''
    case said
    when /login key|someone else/i then 'This account logged in somewhere else.'
    when /IDLE TOO LONG/ then 'The game logged you out for being idle.'
    when /game is/i then 'The game is closed.'
    else RECONNECT_REASONS.include?(reason) ? 'The connection to the game was lost.' : 'The game closed the connection.'
    end
  end

  # What the program needs to open the window, nil when it should not.
  def self.signed_out_window(reason)
    return nil unless settings['stay-open'] == true && sole_frontend? && (why = signed_out_why(reason))

    path = reconnect_job.sub(/\.json\z/, '.html')
    File.write(path, signed_out_page)
    size = @window || (page_size(model) rescue nil) || [1200, 800]
    at = settings['window'].is_a?(Hash) ? settings['window']['position'] : nil
    { page: path, why: why, lib: LIB_DIR, size: size, position: (at if at.is_a?(Array) && at.size == 2) }
  end

  # A story line as HTML. The colors are ours or the import's: only #hex passes.
  def self.signed_out_line(line)
    css = ->(prop, c) { c.to_s.match?(/\A#\h{6}(?:\h\h)?\z/) ? "#{prop}:#{c};" : '' }
    runs = line[1].map do |text, fg, bg, bold, ital, _link, under, mono|
      style = css.('color', fg) + css.('background', bg)
      style += 'font-weight:bold;' if bold
      style += 'font-style:italic;' if ital
      style += 'text-decoration:underline;' if under
      style += 'font-family:monospace;' if mono
      "<span style=\"#{style}\">#{CGI.escapeHTML(text.to_s)}</span>"
    end
    "<div style=\"#{css.('background', line[0])}\">#{runs.join}&#8203;</div>"
  end

  def self.signed_out_page
    lines = story_mutex.synchronize { story_lines['story'].last(SIGNED_OUT_LINES) }
    bg = settings['background'].to_s
    bg = '#000000' unless bg.match?(/\A#\h{6}\z/)
    px = (BODY_SIZE * settings['font-scale'].to_f * model_scale).round.clamp(11, 48)
    SIGNED_OUT_HTML.sub('@TITLE@') { CGI.escapeHTML("#{Char.name} - LODE") }
                   .sub('@BG@') { bg }.sub('@PX@') { px.to_s }
                   .sub('@LINES@') { lines.map { |l| signed_out_line(l) }.join }
  end

  # How much the window is enlarged, as the last drawing had it.
  def self.model_scale
    s, = fit(model)
    (model[:scale].to_f * s.to_f).clamp(0.5, 4.0)
  rescue StandardError
    1.0
  end

  SIGNED_OUT_HTML = <<~'HTML'.freeze
    <!DOCTYPE html>
    <html lang="en"><head><meta charset="utf-8"><title>@TITLE@</title><style>
    html,body{height:100%;margin:0;background:@BG@;color:#c1c1c1}
    body{display:flex;flex-direction:column;font:@PX@px/1.35 "Segoe UI",system-ui,sans-serif}
    #story{flex:1;overflow-y:auto;padding:8px 12px;white-space:pre-wrap;overflow-wrap:anywhere;opacity:.75}
    #bar{display:flex;flex-wrap:wrap;gap:12px;align-items:center;padding:12px;border-top:1px solid #5b6270;background:#14171f;color:#e8ecf2;font-size:16px}
    #text{flex:1;min-width:12em}
    button{font:inherit;padding:9px 20px;border:1px solid #6a7180;border-radius:4px;background:#3a3f4a;color:#fff;cursor:pointer}
    #go{background:#2463b5;border-color:#4d8fe6;font-weight:600}
    button:focus-visible{outline:2px solid #fff;outline-offset:2px}
    [hidden]{display:none}
    </style></head><body>
    <div id="story" tabindex="0" role="log" aria-label="Story">@LINES@</div>
    <div id="bar"><div id="text" role="status"></div><button id="go" hidden></button><button id="stop" hidden></button></div>
    <script>
    const $ = id => document.getElementById(id), story = $('story');
    // At the end until you scroll up, whatever the bar or the window's size does.
    let end = true, high = 0;
    story.addEventListener('scroll', () => {
      if (story.clientHeight === high) end = story.scrollHeight - story.scrollTop - high < 8;
    });
    new ResizeObserver(() => { high = story.clientHeight; if (end) story.scrollTop = story.scrollHeight; }).observe(story);
    let missed = 0, shown = '';
    const draw = s => {
      const now = JSON.stringify(s);
      if (now === shown) return;
      shown = now;
      if ($('text').textContent !== s.text) $('text').textContent = s.text;
      for (const id of ['go', 'stop']) { $(id).hidden = !s[id]; $(id).textContent = s[id] || ''; }
      if (s.go && document.activeElement !== $('stop')) $('go').focus();
    };
    const look = async () => {
      try { draw(await (await fetch('state', { cache: 'no-store' })).json()); missed = 0; }
      catch (e) { if (++missed > 5) window.close(); }
    };
    for (const id of ['go', 'stop']) $(id).addEventListener('click', async () => {
      $('go').hidden = $('stop').hidden = true;
      shown = '';
      try { await fetch(id, { method: 'POST' }); } catch (e) { }
    });
    look(); setInterval(look, 300);
    </script></body></html>
  HTML
end

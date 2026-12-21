# The computer's voice.

module UberSuiteWebUI
  # --- the computer's voice ---

  def self.voice_queue = (@voice_queue ||= Queue.new)

  def self.voice_say(text, force: false)
    return unless force || reader_voice?

    voice_queue << [:say, text.to_s]
    voice_start
  end

  # Hushes the voice and drops what it had still to say.
  def self.voice_stop
    return unless @voice_thread&.alive?

    voice_queue.clear
    voice_queue << [:stop]
    @voice_pid && (Process.kill('TERM', @voice_pid) rescue nil)
  end

  def self.voice_shutdown
    voice_stop
    @voice_thread&.kill
    @voice_thread = nil
  end

  def self.voice_start
    return if @voice_thread&.alive?

    @voice_thread = Thread.new do
      OS_KIND == :windows ? voice_sapi : voice_process
    rescue Exception => e # rubocop:disable Lint/RescueException
      msg "The voice stopped: #{e.message}" unless e.is_a?(SystemExit)
    end
  end

  # [rate, volume, voice name] as the settings have them.
  def self.voice_wanted
    s = settings
    [s['reader-rate'].to_i.clamp(-10, 10), s['reader-volume'].to_i.clamp(0, 100), s['reader-voice'].to_s]
  end

  # Windows: the speech engine (SAPI) in this thread. It queues what it is
  # given; past VOICE_BEHIND lines behind it skips to the newest.
  def self.voice_sapi
    require 'win32ole'
    v = WIN32OLE.new('SAPI.SpVoice')
    set = nil
    loop do
      kind, text = voice_queue.pop
      if kind == :stop
        v.Speak('', 3) # async, purge
        next
      end
      want = voice_wanted
      if want != set
        v.Rate = want[0]
        v.Volume = want[1]
        unless want[2].empty?
          token = v.GetVoices.each.find { |t| t.GetDescription == want[2] }
          v.Voice = token if token
        end
        set = want
      end
      st = v.Status
      behind = st.RunningState == 2 ? st.LastStreamNumberQueued - st.CurrentStreamNumber : 0
      v.Speak(text, behind >= VOICE_BEHIND ? 19 : 17) # async, plain text (and purge first when behind)
    end
  end

  # Mac and Linux: one line at a time through the system's speech command.
  def self.voice_process
    loop do
      kind, text = voice_queue.pop
      next if kind == :stop || voice_queue.size >= VOICE_BEHIND # behind: on to the newer lines

      cmd = voice_command(text)
      return msg('No speech command found (say, spd-say or espeak): the voice cannot speak here.') unless cmd

      @voice_pid = Process.spawn(*cmd, %i[out err] => File::NULL)
      Process.wait(@voice_pid)
      @voice_pid = nil
    end
  end

  def self.voice_command(text)
    rate, volume, name = voice_wanted
    if OS_KIND == :mac
      return ['say', '-r', (175 + rate * 15).to_s, *(name.empty? ? [] : ['-v', name]), '--', "[[volm #{(volume / 100.0).round(2)}]] #{text.to_s.tr('[', '(')}"]
    end

    exe = %w[spd-say espeak-ng espeak].find { |e| voice_which(e) }
    case exe
    when 'spd-say' then ['spd-say', '-w', '-r', (rate * 10).to_s, '-i', (volume * 2 - 100).to_s, '--', text]
    when nil then nil
    else [exe, '-s', (175 + rate * 15).to_s, '-a', (volume * 2).to_s, '--', text]
    end
  end

  def self.voice_which(exe) = ENV['PATH'].to_s.split(File::PATH_SEPARATOR).any? { |d| File.executable?(File.join(d, exe)) }

  # The voices the computer has, for the Voice list (asked once).
  def self.voice_names
    @voice_names ||= case OS_KIND
                     when :windows
                       require 'win32ole'
                       WIN32OLE.new('SAPI.SpVoice').GetVoices.each.map(&:GetDescription)
                     when :mac
                       `say -v '?' 2>/dev/null`.lines.map { |l| l[/\A(.+?)\s{2,}\S+\s+#/, 1] }.compact
                     else []
                     end
  rescue StandardError, LoadError
    @voice_names = []
  end
end

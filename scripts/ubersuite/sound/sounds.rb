# Highlight sounds.

module UberSuiteWebUI
  # --- sounds: Saga's highlight sounds -------------------------------------------
  # Windows plays them itself. A Mac plays them with afplay; Linux with the
  # first of PulseAudio's or PipeWire's player, else ALSA's (.wav only).
  SOUND_PLAYERS = { mac: %w[afplay], linux: %w[paplay pw-play aplay] }.freeze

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
    return unless @sound_ready && file.is_a?(String) && !file.empty? && settings['sounds'] != false

    now = l6_now
    @sound_at ||= {}
    return if @sound_at[file] && now - @sound_at[file] < SOUND_GAP

    @sound_at[file] = now
    path = sound_file(file)
    return unless File.file?(path)
    return WinSound.PlaySound(path, nil, 0x0001 | 0x00020000) if OS_KIND == :windows # SND_ASYNC | SND_FILENAME

    play_sound_file(path)
  rescue StandardError
    nil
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
    pid = Process.spawn(@sound_cmd, path, in: File::NULL, out: File::NULL, err: File::NULL)
    @sound_waiter = Process.detach(pid)
  end
end

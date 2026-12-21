# Playing with no other front end, and the launcher's entry.

module UberSuiteWebUI
  BOOLEAN = { 'on' => true, 'true' => true, 'yes' => true, 'off' => false, 'false' => false, 'no' => false }.freeze

  def self.msg(text) = Lich::Messaging.mono(Lich::Messaging.xml_encode("[ubersuite_webui_frontend] #{text}"))

  # --- as the only front end -------------------------------------------------
  # True when this window is all the player has: started from the launcher's
  # UberSuite frontend entry (frontend_entry?), or Lich runs with no front end
  # (--without-frontend) and no detachable client can attach. Closing the
  # window then logs out, as closing Saga does.
  # The Saga panel suite and its panels draw only for Saga, and the suite has
  # everything they show built in: while it runs they are stopped (checked at
  # the start and every few seconds, so an autostart that comes later is too).
  # They are not started again when it closes; the message says so.
  SAGA_PANEL_SCRIPT = /\A(?:esagapanelsuite|\w+_sagapanel)\z/i.freeze

  def self.stop_saga_panels
    @saga_panels_at = Time.now
    found = (Script.running + Script.hidden).select { |scr| scr.name.to_s.match?(SAGA_PANEL_SCRIPT) }
    return if found.empty?

    found.each { |scr| scr.kill rescue nil }
    msg "stopped #{found.map(&:name).uniq.join(', ')}: the suite has what they show built in. " \
        'It does not start them again; start them yourself after closing the suite if you play in Saga.'
  rescue StandardError => e
    debug "saga panels: #{e.message}"
  end

  def self.saga_panels_tick
    stop_saga_panels if @saga_panels_at.nil? || Time.now - @saga_panels_at > 5
  end

  def self.sole_frontend?
    return true if frontend_entry? # the connector shows nothing; this window is the game

    ARGV.include?('--without-frontend') &&
      ARGV.none? { |arg| arg.to_s.start_with?('--detachable-client') } &&
      $_DETACHABLE_LISTENER_.nil?
  rescue StandardError
    false
  end

  # Set when the window closed (or QUIT was typed) with no front end.
  def self.end_session? = @end_session == true

  # Logs out the way a front end's QUIT does: Lich stops the other scripts
  # (their before_dying runs), saves settings, sends QUIT and closes the
  # connection when the game lets go (or after 10 seconds), and Lich exits.
  def self.end_session
    Lich.log 'info: ubersuite_webui_frontend: window closed with no front end; logging out'
    unless defined?(Lich::Main::UserExitDispatch) && defined?(Lich::Common::ShutdownIntent)
      put 'quit'
      return
    end

    Lich::Main::UserExitDispatch.run_orderly_user_shutdown(
      source: :ubersuite_webui_frontend,
      current_script: Script.current,
      server_exit_command: "#{$cmd_prefix}quit"
    )
  rescue StandardError => e
    Lich.log "error: ubersuite_webui_frontend: logging out: #{e.class}: #{e.message}"
    begin
      put 'quit'
    rescue StandardError
      nil
    end
  end

  # --- the launcher's Frontends entry ------------------------------------------
  # ;ubersuite_webui_frontend frontend install lists UberSuite on the Lich
  # launcher's Frontends tab, beside Profanity and the rest. Picked there,
  # Lich runs this connector in place of a game client: it logs in, starts
  # the suite once the game is up and holds the connection, so this window is
  # the game. Lich's own FrontendSettings writes data/frontends.yml, as the
  # tab's Save does, and every other entry is kept. The connector is written
  # to data/ubersuite_webui/connector.rb and kept in step with this script.
  FRONTEND_CAPABILITIES = %w[xml streams mono room_window sentinel room_element game_links double_bold].freeze

  CONNECTOR_SOURCE = <<~'CONNECTOR'.freeze
      # frozen_string_literal: true

      # UberSuite connector: the program Lich launches when a player picks
      # "UberSuite" on the Frontends tab (a custom frontend entry).
      #
      # Lich starts it with the usual custom-frontend placeholders:
      #
      #   rubyw connector.rb %host% %port% %key%
      #
      # It connects as Lich's primary client, sends the login key and a frontend
      # version line (Lich replaces that line with its own handshake), starts
      # ubersuite_webui_frontend once the game is up, and then just holds the
      # connection. UberSuite draws everything in its WebUI window.
      #
      # Lifecycle, all through the normal frontend path in Lich:
      # - UberSuite closes its window: it logs out, the game ends, Lich closes this
      #   connection and the connector exits.
      # - UberSuite exits or is killed: the connector waits GRACE seconds for it to
      #   start again (;jinx update, ;ubersuite_webui_frontend), asks Lich whether
      #   it runs, and types QUIT if not, the same as quitting from any frontend.
      # - UberSuite never starts: the player has no window, so the connector says
      #   why and types QUIT.
      # - The connector itself ends: Lich sees the client go away, as when Wrayth
      #   is closed.
      #
      # This connection carries the whole game, other players' words included, so no
      # text on it decides anything. Lich's "has exited" line only prompts a
      # question; the answer comes from Lich itself, in a tag (players cannot send
      # one: their < arrives as &lt;) with a random code made for that question.
      #
      # The key is never logged or printed.

      require 'securerandom'
      require 'socket'

      module UberSuiteConnector
        SCRIPT = 'ubersuite_webui_frontend'
        FE_LINE = '/FE:WRAYTH /VERSION:1.0.1.28 /P:WIN_UNKNOWN /XML'

        # Seconds. Tests shorten these.
        TIMES = {
          login: 180,   # connect -> first prompt
          autostart: 3, # first prompt -> start it ourselves if no autostart did
          start: 45,    # start command -> it must be running
          grace: 20,    # exit -> give up waiting for a restart
          answer: 5,    # a question to Lich -> ask again
          quit: 15      # QUIT -> wait for Lich to close the connection
        }.freeze
        ASKS = 3 # questions left unanswered before it counts as not running

        # What Lich prints when the script ends, alone at the start of a line but
        # for Lich's own tags.
        ENDED = %r{\A(?:<[^>]*>)*--- Lich: (?:custom/)?#{SCRIPT} (?:has exited\.|was killed\.)}

        # Runs quietly in Lich and writes its answer to this connection alone, as a
        # tag frontends ignore.
        QUESTION = ';eq $_CLIENT_.puts_main_stream(%[<output class="" ubersuite="CODE ' \
                   "\#{Script.running?('#{SCRIPT}') ? :yes : :no}\"/>])".freeze

        class Session
          attr_reader :events

          def initialize(host, port, key, times: TIMES, notify: nil)
            @host = host
            @port = port.to_i
            @key = key.to_s
            @times = TIMES.merge(times)
            @notify = notify || method(:notify)
            @events = []
            @lock = Mutex.new
            @prompted_at = nil
            @state = :login # then :starting (we started it) and :up
            @start_sent_at = nil
            @exited_at = nil # the first exit line of this wait
            @last_exit = nil
            @asked_at = nil
            @code = nil
            @asks = 0
            @quit_at = nil
            @started_at = nil
          end

          def run
            @sock = TCPSocket.new(@host, @port)
            @started_at = now
            write(@key)
            write(FE_LINE)
            event(:connected)
            reader = Thread.new { read_loop }
            until reader.join(0.1)
              tick
              break if @quit_at && now - @quit_at > @times[:quit]
            end
            event(:closed)
          rescue Errno::ECONNREFUSED, Errno::ECONNRESET, IOError, SystemCallError => e
            event(:error, e.class.name)
          ensure
            @sock&.close rescue nil
          end

          private

          def read_loop
            while (line = @sock.gets)
              see(line)
            end
          rescue IOError, SystemCallError
            nil
          end

          def see(line)
            line = line.b
            @lock.synchronize do
              @prompted_at ||= now if line.include?('<prompt')
              if @code && (answer = line[/<output class="" ubersuite="#{@code} (yes|no)"/, 1])
                answered(answer == 'yes')
              elsif @state != :login && line.match?(ENDED)
                @last_exit = now
                @exited_at ||= @last_exit
                event(:exit_line)
              end
            end
          end

          def tick
            @lock.synchronize do
              return if @quit_at

              t = now
              if @asked_at
                return if t - @asked_at <= @times[:answer]

                @asks < ASKS ? ask : answered(false)
              elsif !@prompted_at
                give_up('the game did not finish logging in') if t - @started_at > @times[:login]
              elsif @state == :login
                ask if t - @prompted_at > @times[:autostart]
              elsif @exited_at
                ask if t - @exited_at > @times[:grace]
              elsif @state == :starting
                ask if t - @start_sent_at > @times[:start]
              end
            end
          end

          # Asks Lich whether the script is running.
          def ask
            @asks += 1
            @asked_at = now
            @code = SecureRandom.hex(16)
            event(:asked)
            write(QUESTION.sub('CODE', @code))
          end

          def answered(running)
            asked_at = @asked_at
            @asked_at = @code = nil
            @asks = 0
            event(running ? :running : :not_running)
            if running
              @state = :up
              # Lich prints the exit line a moment before the script leaves its
              # list, so one from just before the question is looked at again.
              @exited_at = @last_exit && @last_exit > asked_at - 1 ? @last_exit : nil
            elsif @state == :login
              start_script
            elsif @exited_at
              quit("#{SCRIPT} closed")
            else
              give_up("#{SCRIPT} did not start")
            end
          end

          def start_script
            @state = :starting
            @start_sent_at = now
            write(";#{SCRIPT}")
            event(:start_sent)
          end

          def give_up(reason)
            @notify.call("UberSuite could not open: #{reason}. Logging out.\n\nCheck that #{SCRIPT}.lic is in your Lich scripts folder and that this Lich has WebUI.")
            quit(reason)
          end

          def quit(reason)
            @quit_at = now
            event(:quit, reason)
            write('quit')
          end

          def write(text)
            @sock.write("#{text}\r\n")
          rescue IOError, SystemCallError
            nil
          end

          def event(name, detail = nil)
            @events << [name, detail]
            log = ENV.fetch('UBERSUITE_CONNECTOR_LOG', nil)
            File.open(log, 'a') { |f| f.puts("#{Time.now.strftime('%H:%M:%S.%L')} #{name} #{detail}") } if log
          rescue SystemCallError
            nil
          end

          def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

          # rubyw has no console, so failures go to a message box on Windows.
          def notify(text)
            if Gem.win_platform?
              require 'fiddle/import'
              mod = Module.new do
                extend Fiddle::Importer
                dlload 'user32'
                extern 'int MessageBoxW(void*, void*, void*, unsigned int)'
              end
              wide = ->(s) { "#{s}\0".encode('UTF-16LE') }
              mod.MessageBoxW(nil, wide.call(text), wide.call('UberSuite'), 0x30)
            else
              warn text
            end
          rescue StandardError, LoadError
            warn text
          end
        end
      end

      if $PROGRAM_NAME == __FILE__
        host, port, key = ARGV
        abort 'usage: connector.rb HOST PORT KEY' unless host && port && key
        UberSuiteConnector::Session.new(host, port, key).run
      end
  CONNECTOR

  # How the connector's question to Lich starts (its QUESTION); the story does not echo it.
  CONNECTOR_QUESTION = ';eq $_CLIENT_.puts_main_stream(%[<output class="" ubersuite="'

  def self.connector_path = File.join(DATA_DIR, 'ubersuite_webui', 'connector.rb')

  # Lich's settings for the Frontends tab, or nil on a Lich without them.
  def self.frontend_settings
    require File.join(LIB_DIR, 'common', 'frontend_settings') unless defined?(Lich::Common::FrontendSettings)
    Lich::Common::FrontendSettings
  rescue LoadError, NameError
    nil
  end

  # The Ruby that runs Lich: rubyw on Windows, so the connector opens no console.
  # Ruby4Lich5 keeps each Ruby in its own folder beside a "current" link to the
  # one in use; when that link leads here, the entry names it, so it still
  # starts after a Ruby update removes this folder.
  def self.frontend_command(bindir = RbConfig::CONFIG['bindir'])
    win = File.join(bindir, 'rubyw.exe')
    ruby = Gem.win_platform? && File.exist?(win) ? win : RbConfig.ruby
    current = File.join(File.dirname(File.dirname(bindir)), 'current', 'bin', File.basename(ruby))
    File.exist?(current) && File.realpath(current) == File.realpath(ruby) ? current : ruby
  rescue SystemCallError
    ruby
  end

  def self.frontend_definition
    { 'label' => 'UberSuite', 'command' => frontend_command,
      'arguments' => [connector_path, '%host%', '%port%', '%key%'], 'capabilities' => FRONTEND_CAPABILITIES.dup }
  end

  # Writes the connector when it is missing or older than this script's.
  # @return [Boolean] true when it wrote the file
  def self.write_connector
    return false if File.file?(connector_path) && File.binread(connector_path) == CONNECTOR_SOURCE

    FileUtils.mkdir_p(File.dirname(connector_path))
    File.binwrite(connector_path, CONNECTOR_SOURCE)
    true
  end

  # A suite started by the connector brings an old one up to date for the next login.
  def self.refresh_connector
    write_connector if frontend_entry? && File.file?(connector_path)
  rescue StandardError => e
    debug "connector: #{e.message}"
  end

  FRONTENDS_FILE = 'frontends.yml'.freeze

  # True when everything in frontends.yml is in what Lich loaded from it.
  # Lich answers a file it cannot parse with an empty list, and one with an
  # entry it refuses with the list it had before; written back, either would
  # drop the player's other entries.
  def self.frontends_file_read?(now, path = File.join(DATA_DIR, FRONTENDS_FILE))
    return true unless File.file?(path)

    raw = YAML.safe_load_file(path, permitted_classes: [], permitted_symbols: [], aliases: false)
    return true unless raw.is_a?(Hash)

    fe = defined?(Lich::Common::Frontend) ? Lich::Common::Frontend : nil
    names = { 'custom'   => ->(k) { k.to_s.strip.downcase },
              'builtins' => ->(k) { fe.respond_to?(:canonical_name) ? fe.canonical_name(k.to_s.strip).to_s : k.to_s.strip } }
    names.all? do |key, name|
      have = raw[key]
      next true unless have.is_a?(Hash)

      loaded = (now[key] || {}).keys.map(&:to_s)
      have.all? { |id, entry| !entry.is_a?(Hash) || loaded.include?(name.call(id)) }
    end
  rescue Psych::Exception, SystemCallError
    false
  end

  # ;ubersuite_webui_frontend frontend [install|remove]
  def self.frontend(action)
    fs = frontend_settings
    return msg('This Lich has no Frontends tab to add UberSuite to.') unless fs

    now = fs.load!
    custom = (now['custom'] || {}).dup
    if %w[install remove].include?(action.to_s.downcase) && !frontends_file_read?(now)
      return msg("Lich could not read all of data/#{FRONTENDS_FILE}, so nothing was changed: saving now would drop the entries " \
                 'it could not read. Open the launcher\'s Frontends tab and fix or remove the entry it complains about, or edit the file by hand if it names none, ' \
                 'then try again.')
    end

    case action.to_s.downcase
    when 'install'
      write_connector
      fs.replace!(builtins: now['builtins'] || {}, custom: custom.merge(FRONTEND_ENTRY => frontend_definition))
      msg 'UberSuite is on the Frontends tab now. On the launcher, pick UberSuite as the frontend to play in this window alone ' \
          '(closing it logs out). The other frontends are as they were.'
    when 'remove'
      if custom.delete(FRONTEND_ENTRY)
        fs.replace!(builtins: now['builtins'] || {}, custom: custom)
        msg 'UberSuite is off the Frontends tab. Pick another frontend for characters that used it.'
      else
        msg 'UberSuite is not on the Frontends tab.'
      end
      File.delete(connector_path) if File.file?(connector_path)
    else
      on = custom.key?(FRONTEND_ENTRY)
      msg "UberSuite is #{on ? '' : 'not '}on the launcher's Frontends tab. " \
          "#{on ? 'Remove it with' : 'Add it with'} ;ubersuite_webui_frontend frontend #{on ? 'remove' : 'install'}."
    end
  rescue StandardError => e
    msg "Frontends tab: #{e.class}: #{e.message}"
  end
end

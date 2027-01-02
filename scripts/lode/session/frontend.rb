# Playing with no other front end, and the launcher's entry.

module Lode
  BOOLEAN = { 'on' => true, 'true' => true, 'yes' => true, 'off' => false, 'false' => false, 'no' => false }.freeze

  def self.msg(text) = Lich::Messaging.mono(Lich::Messaging.xml_encode("[lode] #{text}"))

  # --- as the only front end -------------------------------------------------
  # True when this window is all the player has: started from the launcher's
  # LODE frontend entry (frontend_entry?), or Lich runs with no front end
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
    Lich.log 'info: lode: window closed with no front end; logging out'
    unless defined?(Lich::Main::UserExitDispatch) && defined?(Lich::Common::ShutdownIntent)
      put 'quit'
      return
    end

    Lich::Main::UserExitDispatch.run_orderly_user_shutdown(
      source: :lode,
      current_script: Script.current,
      server_exit_command: "#{$cmd_prefix}quit"
    )
  rescue StandardError => e
    Lich.log "error: lode: logging out: #{e.class}: #{e.message}"
    begin
      put 'quit'
    rescue StandardError
      nil
    end
  end

  # --- logging back in after a dropped connection ---------------------------------
  # settings['reconnect'], off until ticked. When the connection itself fails
  # (Lich records why a session ended), a small program of its own waits for
  # this Lich to close, then starts Lich again with the command this session
  # was started with. Lich signs in with the login saved in it: nothing here
  # sees a password. Never after you quit, a login elsewhere on the account,
  # a game shutdown, an idle disconnect, or a session under two minutes old.
  RECONNECT_REASONS = %i[game_timeout connection_reset connection_pipe connection_aborted connection_tls_error
                         game_stream_desync unrecoverable_game_thread_error].freeze
  # What the game says as it closes a connection for good. A real drop says
  # nothing: Lich reports the failed connection, and that alone decides it.
  RECONNECT_FINAL = /Invalid login key|[Ss]omeone else is logging on with this account|[Gg]ame is (?:now )?closed|IDLE TOO LONG/.freeze
  RECONNECT_SAID = 60 # seconds those words count for
  RECONNECT_MIN = 120 # seconds a session must have lasted

  RECONNECT_SOURCE = <<~'RECONNECT'.freeze
      # frozen_string_literal: true

      # Logs LODE back in after the connection to the game drops, or when
      # you press Reconnect in the window it leaves open. Written
      # and started by lode: rubyw reconnect.rb JOB
      #
      # JOB is a small file naming the Lich that is closing and the command that
      # started it (no password: Lich signs in with the login saved in it). It
      # is also the off switch: LODE deletes it when the character is back,
      # however they came back, and this program stops as soon as it is gone.

      require 'json'
      require 'securerandom'
      require 'socket'

      module LodeReconnect
        # Seconds. Tests shorten these.
        TIMES = {
          ask: 10,      # the Cancel box
          close: 90,    # for the old Lich to exit
          offline: 10,  # between looks for the network
          limit: 900,   # give up after this long
          up: 180,      # a Lich still running after this long is in
          linger: 4,    # this window, once the new one is on its way
          tick: 0.25
        }.freeze
        WAITS = [15, 30, 60].freeze # after a sign-in that failed: four in all
        LOGIN_HOST = ['eaccess.play.net', 7910].freeze # where Lich signs in

        class Runner
          attr_reader :events

          def initialize(path, times: {}, waits: WAITS, ask: nil, notify: nil, online: nil, window: nil)
            @path = path
            @text = File.read(path)
            @job = JSON.parse(@text)
            @times = TIMES.merge(times)
            @waits = waits
            @ask = ask || method(:ask_box)
            @notify = notify || method(:notify_box)
            @online = online || method(:online?)
            @events = []
            @window = @job['window'] && (window || Window.new(@job['window']))
          end

          # @return [Symbol] :back, :cancelled, :stopped or :failed
          def run
            @window = nil unless @window&.open
            File.write("#{@path}.up", '') if @window
            if @job['auto'] != false
              result = attempt_all
              return result if %i[back stopped].include?(result)
            end
            return by_hand(result) if @window&.open?

            @notify.call("LODE could not log #{@job['character']} back in. Start Lich to log in yourself.") if result == :failed
            result || :cancelled
          ensure
            taken = !wanted? # the character is back: the new window is on its way
            File.delete(@path) unless taken
            if @window
              sleep @times[:linger] if @window.open? && (result == :back || taken)
              @window.close
            end
          end

          private

          # The window waits for its button, for as long as it is open.
          def by_hand(result)
            say = result == :failed ? 'Could not log back in.' : @job['window']['why']
            loop do
              @window.show(say, go: 'Reconnect', stop: 'Close')
              choice = nil
              sleep @times[:tick] until (choice = @window.pick) || !@window.open? || !wanted?
              return :stopped unless wanted?
              return result || :cancelled unless choice == 'go'

              say = by_hand_once or return :back
            end
          end

          # @return [String, nil] what went wrong, nil when logged in
          def by_hand_once
            @window.show('Closing the last session...')
            return 'The last session has not closed yet. Try again in a moment.' unless pause(@times[:close]) { !alive?(@job['pid']) }

            @window.show("Logging #{@job['character']} in...")
            return 'No connection to the login server. Check your internet connection.' unless @online.call

            @events << :try
            sign_in ? nil : 'Could not log in. The game may be down, or the saved login may need updating in Lich.'
          end

          def attempt_all
            return :cancelled unless go_ahead?

            @window&.show('Logging back in...')

            return (wanted? ? :failed : :stopped) unless pause(@times[:close]) { !alive?(@job['pid']) }

            give_up = now + @times[:limit]
            tries = 0
            while now < give_up
              return :stopped unless wanted?
              return :cancelled if @window && !@window.open?

              unless @online.call
                pause(@times[:offline])
                next
              end
              tries += 1
              @events << :try
              result = sign_in
              return result if result

              wait = @waits[tries - 1]
              return :failed unless wait

              pause(wait)
            end
            :failed
          end

          # Counts down in the window, or in a box of its own without one.
          def go_ahead?
            unless @window
              return @ask.call("#{@job['character']} lost the connection to the game.\n\n" \
                               "Logging back in in #{@times[:ask]} seconds. OK: now. Cancel: stay logged out.", @times[:ask])
            end
            give_up = now + @times[:ask]
            said = nil
            while (left = (give_up - now).ceil).positive?
              @window.show("#{@job['window']['why']} Logging back in in #{left}...", go: 'Reconnect now', stop: 'Stay logged out') unless said == left
              said = left
              case @window.pick
              when 'go' then return true
              when 'stop' then return false
              end
              return false unless @window.open?

              sleep @times[:tick]
            end
            true
          end

          # Starts Lich. One that ends with an error could not sign in.
          # @return [Symbol, nil] nil to try again
          def sign_in
            pid = Process.spawn(*@job['command'], chdir: @job['dir'], in: File::NULL, out: File::NULL, err: File::NULL)
            give_up = now + @times[:up]
            while now < give_up
              _, status = Process.wait2(pid, Process::WNOHANG)
              return status.success? ? :back : nil if status
              break unless wanted? # LODE is up

              sleep @times[:tick]
            end
            Process.detach(pid)
            :back
          rescue SystemCallError
            nil
          end

          # Waits; with a block, until it is true.
          # @return [Boolean] whether the block came true in time (always, without one)
          def pause(seconds)
            give_up = now + seconds
            while now < give_up && wanted?
              return true if block_given? && yield

              sleep [@times[:tick], seconds].min
            end
            block_given? ? false : true
          end

          def wanted?
            File.read(@path) == @text
          rescue SystemCallError
            false
          end

          def alive?(pid)
            return running?(pid) if Gem.win_platform?

            Process.kill(0, pid)
            true
          rescue Errno::EPERM
            true
          rescue SystemCallError
            false
          end

          # Windows keeps a closed program's number while anyone holds on to it
          # (kill 0 still finds it), so ask whether it has ended.
          def running?(pid)
            require 'fiddle/import'
            @kernel ||= Module.new do
              extend Fiddle::Importer
              dlload 'kernel32'
              extern 'void* OpenProcess(unsigned int, int, unsigned int)'
              extern 'unsigned int WaitForSingleObject(void*, unsigned int)'
              extern 'int CloseHandle(void*)'
            end
            handle = @kernel.OpenProcess(0x00100000, 0, pid) # SYNCHRONIZE
            return false if handle.null?

            begin
              @kernel.WaitForSingleObject(handle, 0) == 0x102 # WAIT_TIMEOUT: not ended
            ensure
              @kernel.CloseHandle(handle)
            end
          end

          def online?
            Socket.tcp(*LOGIN_HOST, connect_timeout: 5).close
            true
          rescue SystemCallError, SocketError
            false
          end

          def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

          # @return [Boolean] false when Cancel was pressed
          def ask_box(text, seconds)
            return true unless Gem.win_platform?

            box(text, 0x1 | 0x30 | 0x10000, seconds * 1000) != 2 # OK and Cancel, in front
          end

          def notify_box(text)
            Gem.win_platform? ? box(text, 0x30 | 0x10000, 0) : warn(text)
          end

          # A message box that closes itself after ms (0: never).
          def box(text, style, ms)
            require 'fiddle/import'
            mod = Module.new do
              extend Fiddle::Importer
              dlload 'user32'
              extern 'int MessageBoxTimeoutW(void*, void*, void*, unsigned int, unsigned short, unsigned int)'
            end
            wide = ->(s) { "#{s}\0".encode('UTF-16LE') }
            mod.MessageBoxTimeoutW(nil, wide.call(text), wide.call('LODE'), style, 0, ms.zero? ? 0xFFFFFFFF : ms)
          rescue StandardError, LoadError
            0
          end
        end

      # The window left after the game session ends: the story as it was, why it
      # ended, and a button that logs back in. A page this program serves to this
      # computer only, under an address nobody else is told.
      class Window
        CHOICES = %w[go stop].freeze

        # spec: 'page' (the HTML), 'title', 'size', 'position', 'lib' (Lich's lib folder)
        def initialize(spec, opener: nil)
          @html = File.read(spec['page'], encoding: 'UTF-8')
          File.delete(spec['page']) # it holds game text
          @spec = spec
          @opener = opener || method(:open_browser)
          @token = SecureRandom.hex(24)
          @state = { text: '', go: nil, stop: nil }
          @picks = Queue.new
        end

        # @return [Boolean] whether the window opened
        def open
          @server = TCPServer.new('127.0.0.1', 0)
          @port = @server.addr[1]
          @thread = Thread.new { serve }
          w, h = @spec['size']
          @opened = @opener.call("http://127.0.0.1:#{@port}/#{@token}/", { width: w, height: h, position: @spec['position'] }) ? true : false
        rescue StandardError, LoadError
          @opened = false
        end

        def open? = @opened == true && !@gone

        # What the window says. go and stop are the buttons' names, nil for none.
        def show(text, go: nil, stop: nil)
          @picks.clear unless @state.values_at(:go, :stop) == [go, stop] # a countdown keeps a press
          @state = { text: text, go: go, stop: stop }
        end

        # @return [String, nil] the button pressed since show: 'go', 'stop' or nil
        def pick
          @picks.pop(true)
        rescue ThreadError
          nil
        end

        def close
          Process.kill(Gem.win_platform? ? 'KILL' : 'TERM', @pid) if @pid && !@gone
        rescue SystemCallError
          nil
        ensure
          @monitor&.join(3) # it removes the browser's own folder
          @thread&.kill
          @server&.close
        end

        private

        # Lich's own way of opening a window, so it is the same kind of window.
        def open_browser(url, geometry)
          $LOAD_PATH.unshift(@spec['lib'])
          require 'os'
          Object.const_set(:Lich, Module.new) unless defined?(::Lich)
          require File.join(@spec['lib'], 'webui', 'browser_launcher')
          ::Lich::WebUI::BrowserLauncher.open(url, geometry: geometry, on_start: ->(pid) { @pid = pid }, on_exit: -> { @gone = true },
                                                   thread_factory: ->(*a, &b) { @monitor = Thread.new(*a, &b) })
        end

        def serve
          loop do
            client = @server.accept
            Thread.new do
              answer(client)
            rescue StandardError
              nil
            ensure
              client.close
            end
          end
        rescue IOError, SystemCallError
          nil
        end

        def answer(client)
          client.timeout = 5 if client.respond_to?(:timeout=)
          verb, path, = client.gets("\r\n", 4096).to_s.split
          host = nil
          while (line = client.gets("\r\n", 8192)) && line != "\r\n"
            host = line.split(':', 2)[1].strip if line.match?(/\Ahost:/i)
          end
          root = "/#{@token}/"
          return reply(client, '404 Not Found', 'text/plain', '') unless host == "127.0.0.1:#{@port}" && path.to_s.start_with?(root)

          what = path.delete_prefix(root)
          if verb == 'GET' && what.empty?
            reply(client, '200 OK', 'text/html', @html)
          elsif verb == 'GET' && what == 'state'
            reply(client, '200 OK', 'application/json', JSON.generate(@state))
          elsif verb == 'POST' && CHOICES.include?(what) && @state[what.to_sym]
            @picks << what
            reply(client, '200 OK', 'text/plain', '')
          else
            reply(client, '404 Not Found', 'text/plain', '')
          end
        end

        def reply(client, status, type, body)
          client.write("HTTP/1.1 #{status}\r\nContent-Type: #{type}; charset=utf-8\r\nContent-Length: #{body.bytesize}\r\n" \
                       "Cache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nX-Content-Type-Options: nosniff\r\n" \
                       "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; " \
                       "connect-src 'self'; frame-ancestors 'none'\r\nConnection: close\r\n\r\n")
          client.write(body)
        end
      end
      end

      LodeReconnect::Runner.new(ARGV.fetch(0)).run if $PROGRAM_NAME == __FILE__
  RECONNECT

  def self.reconnect_path = File.join(DATA_DIR, 'lode', 'reconnect.rb')
  def self.reconnect_job = File.join(DATA_DIR, 'lode', "reconnect-#{Char.name.to_s.gsub(/[^A-Za-z]/, '')}.json")

  # The suite is up: anything still trying to log this character in stops.
  def self.reconnect_begin
    @session_at = l6_now
    @end_said = nil
    @quit_typed = false
    # The program that logs back in reads this file while it waits, and
    # Windows will not delete a file that is being read: try for a second.
    job = reconnect_job
    20.times do
      break unless File.file?(job)

      begin
        File.delete(job)
      rescue SystemCallError
        sleep 0.05
      end
    end
  rescue StandardError
    nil
  end

  # Remembers the game's own words on why it is closing the connection.
  # The idle warning is only final when it goes unanswered: a command to the
  # game after it means the player is back, so a later drop is a drop.
  def self.reconnect_awake(text)
    return unless @end_said && @end_said[2].to_s.include?('IDLE') && text.match?(/\A[^;*\s]/)

    @end_said = nil
  end

  def self.reconnect_hear(chunk)
    at = chunk =~ RECONNECT_FINAL or return nil
    # Somebody saying those words is not the game closing: nothing after a quote mark counts.
    return nil if chunk[0...at][/[^\n]*\z/].include?('"')

    @end_said = [:final, l6_now, chunk[RECONNECT_FINAL]]
  end

  # Whether the session that is ending was cut off rather than closed.
  def self.reconnect_wanted?(reason)
    return false unless settings['reconnect'] == true && sole_frontend?
    return false if @session_at.nil? || l6_now - @session_at < RECONNECT_MIN

    said = @end_said && l6_now - @end_said[1] < RECONNECT_SAID ? @end_said[0] : nil
    return false if said == :final

    RECONNECT_REASONS.include?(reason)
  end

  # The command this session was started with, nil when it cannot be used
  # again: not a saved login, or Lich's own --reconnect has the job.
  def self.reconnect_command(argv = ARGV)
    return nil unless argv.include?('--login')
    return nil if argv.any? { |a| a.match?(/\A--(?:password|account|reconnect)(?:=|\z)/i) }

    ruby = RbConfig.ruby
    windowed = ruby.sub(/ruby(\.exe)?\z/i, 'rubyw.exe')
    ruby = windowed if OS_KIND == :windows && File.file?(windowed)
    [ruby, File.expand_path($PROGRAM_NAME), *argv]
  end

  # As the suite ends: starts the program that logs back in, when it was a
  # drop or a window is to stay open.
  def self.reconnect_end
    return unless defined?(Lich::Common::ShutdownCoordinator)

    reason = Lich::Common::ShutdownCoordinator.reason
    auto = !@quit_typed && reconnect_wanted?(reason)
    return unless auto || (settings['stay-open'] == true && signed_out_why(reason))

    command = reconnect_command
    return Lich.log('info: lode: the session ended; this login cannot be repeated') unless command

    FileUtils.mkdir_p(File.dirname(reconnect_path))
    File.binwrite(reconnect_path, RECONNECT_SOURCE)
    window = signed_out_window(reason)
    up = "#{reconnect_job}.up"
    File.delete(up) if File.file?(up)
    File.write(reconnect_job, JSON.generate(pid: Process.pid, at: Time.now.to_f, character: Char.name.to_s, dir: LICH_DIR, command: command,
                                            auto: auto, window: window))
    own = OS_KIND == :windows ? { new_pgroup: true } : { pgroup: true }
    Process.detach(Process.spawn(command[0], reconnect_path, reconnect_job, in: File::NULL, out: File::NULL, err: File::NULL, **own))
    Lich.log "info: lode: the session ended; #{auto ? 'logging back in once this Lich has closed' : 'the Reconnect window is open'}"
    # That window first, then this one closes.
    give_up = l6_now + SIGNED_OUT_WAIT
    sleep 0.05 while window && !File.file?(up) && l6_now < give_up
    File.delete(up) if File.file?(up)
  end

  # --- the launcher's Frontends entry ------------------------------------------
  # ;lode frontend install lists LODE on the Lich
  # launcher's Frontends tab, beside Profanity and the rest. Picked there,
  # Lich runs this connector in place of a game client: it logs in, starts
  # the suite once the game is up and holds the connection, so this window is
  # the game. Lich's own FrontendSettings writes data/frontends.yml, as the
  # tab's Save does, and every other entry is kept. The connector is written
  # to data/lode/connector.rb and kept in step with this script.
  FRONTEND_CAPABILITIES = %w[xml streams mono room_window sentinel room_element game_links double_bold].freeze

  CONNECTOR_SOURCE = <<~'CONNECTOR'.freeze
      # frozen_string_literal: true

      # LODE connector: the program Lich launches when a player picks
      # "LODE" on the Frontends tab (a custom frontend entry).
      #
      # Lich starts it with the usual custom-frontend placeholders:
      #
      #   rubyw connector.rb %host% %port% %key%
      #
      # It connects as Lich's primary client, sends the login key and a frontend
      # version line (Lich replaces that line with its own handshake), starts lode
      # so its window opens during the login (and again once the game is up,
      # should it not run by then), and then just holds the connection. LODE draws everything in its WebUI window.
      #
      # Lifecycle, all through the normal frontend path in Lich:
      # - LODE closes its window: it logs out, the game ends, Lich closes this
      #   connection and the connector exits.
      # - LODE exits or is killed: the connector waits GRACE seconds for it to
      #   start again (;jinx update, ;lode), asks Lich whether
      #   it runs, and types QUIT if not, the same as quitting from any frontend.
      # - LODE never starts: the player has no window, so the connector says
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

      module LodeConnector
        SCRIPT = 'lode'
        FE_LINE = '/FE:WRAYTH /VERSION:1.0.1.28 /P:WIN_UNKNOWN /XML'

        # Seconds. Tests shorten these.
        TIMES = {
          login: 180,   # connect -> first prompt
          wake: 1,      # no prompt yet, and our last line this long ago -> an empty line
          autostart: 3, # first prompt -> start it ourselves if no autostart did
          settle: 0.5,  # autostart has ended -> the same, without waiting longer
          patience: 60, # first prompt -> start it although autostart still runs
          start: 45,    # start command -> it must be running
          grace: 20,    # exit -> give up waiting for a restart
          answer: 5,    # a question to Lich -> ask again
          quit: 15      # QUIT -> wait for Lich to close the connection
        }.freeze
        WAKES = 5 # empty lines at most
        ASKS = 3 # questions left unanswered before it counts as not running

        # The game knows the character by this tag, and then waits for a line from
        # the front end before it goes on. Saga sends this one first, as Wrayth does.
        KNOWN = /<playerID\b/
        FIRST_LINE = '_STATE CHATMODE OFF'

        # Lich's autostart is through: what it starts is running.
        AUTOSTARTED = %r{\A(?:<[^>]*>)*--- Lich: (?:custom/)?autostart has exited\.}

        # What Lich prints when the script ends, alone at the start of a line but
        # for Lich's own tags.
        ENDED = %r{\A(?:<[^>]*>)*--- Lich: (?:custom/)?#{SCRIPT} (?:has exited\.|was killed\.)}

        # Runs quietly in Lich and writes its answer to this connection alone, as a
        # tag frontends ignore. wait: it does not run, but autostart does.
        QUESTION = ';eq $_CLIENT_.puts_main_stream(%[<output class="" lode="CODE ' \
                   "\#{Script.running?('#{SCRIPT}') ? :yes : Script.running?('(?:custom/)?autostart') ? :wait : :no}\"/>])".freeze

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
            @woken_at = nil # the last line sent to have the game go on
            @wakes = 0 # empty lines sent
            @known = false
            @autostarted_at = nil
            @held_at = nil # the last time autostart was found still running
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
            # (the empty line ends the handshake, as Saga's does)
            write('')
            # Lich is up: LODE's window can open while the game logs the character in.
            write(";#{SCRIPT} early")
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
              # Without a line from us the login stood still until Lich's own nudge, six seconds later.
              if !@prompted_at && !@known && line.match?(KNOWN)
                @known = true
                wake(FIRST_LINE)
              end
              @autostarted_at ||= now if @state == :login && line.match?(AUTOSTARTED)
              if @code && (answer = line[/<output class="" lode="#{@code} (yes|wait|no)"/, 1])
                answer == 'wait' && hold? ? hold : answered(answer == 'yes')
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
                wake('') if @wakes < WAKES && t - (@woken_at || @started_at) > @times[:wake]
                give_up('the game did not finish logging in') if t - @started_at > @times[:login]
              elsif @state == :login
                ask if login_due?(t)
              elsif @exited_at
                ask if t - @exited_at > @times[:grace]
              elsif @state == :starting
                ask if t - @start_sent_at > @times[:start]
              end
            end
          end

          def wake(line)
            @woken_at = now
            @wakes += 1 if line.empty?
            write(line)
            event(:woke)
          end

          # Whether to ask now: soon after autostart's end, or a while after the
          # first prompt, and again every while as long as autostart still runs.
          def login_due?(now)
            return true if @autostarted_at && now - [@autostarted_at, @held_at].compact.max > @times[:settle]

            now - (@held_at || @prompted_at) > @times[:autostart]
          end

          # Before the script was first started autostart may still be about to
          # start it: that is waited for, but not without end.
          def hold? = @state == :login && now - @prompted_at < @times[:patience]

          def hold
            @held_at = now
            @asked_at = @code = nil
            @asks = 0
            event(:held)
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
            @notify.call("LODE could not open: #{reason}. Logging out.\n\nCheck that #{SCRIPT}.lic is in your Lich scripts folder and that this Lich has WebUI.")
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
            log = ENV.fetch('LODE_CONNECTOR_LOG', nil)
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
              mod.MessageBoxW(nil, wide.call(text), wide.call('LODE'), 0x30)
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
        LodeConnector::Session.new(host, port, key).run
      end
  CONNECTOR

  # How the connector's question to Lich starts (its QUESTION); the story does not echo it.
  CONNECTOR_QUESTION = ';eq $_CLIENT_.puts_main_stream(%[<output class="" lode="'

  def self.connector_path = File.join(DATA_DIR, 'lode', 'connector.rb')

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
    { 'label' => 'LODE', 'command' => frontend_command,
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

  # Before its release LODE was UberSuite, and players who tried it then may
  # have its entry on the Frontends tab; LODE's own takes its place.
  OLD_FRONTEND_ENTRY = 'ubersuite'
  # Marks that the first start has put LODE on the Frontends tab, so a player
  # who takes it off keeps it off.
  FRONTEND_MARK = '.frontend-added'

  def self.old_frontend?(entry)
    entry.is_a?(Hash) && Array(entry['arguments']).any? { |a| a.to_s.tr('\\', '/').end_with?('ubersuite_webui/connector.rb') }
  end

  # The first start puts LODE on the launcher's Frontends tab, once, in place
  # of an old UberSuite entry, and says so.
  # @return [Boolean] true when it changed the tab
  def self.frontend_first_start(dir = File.join(DATA_DIR, 'lode'))
    mark = File.join(dir, FRONTEND_MARK)
    return false if File.file?(mark)

    fs = frontend_settings
    return false unless fs

    now = fs.load!
    return false unless frontends_file_read?(now)

    custom = (now['custom'] || {}).dup
    old = old_frontend?(custom[OLD_FRONTEND_ENTRY]) && custom.delete(OLD_FRONTEND_ENTRY)
    # The mark goes down once the tab is as it should be: a save that fails
    # is tried again at the next start.
    done = lambda do
      FileUtils.mkdir_p(dir)
      File.write(mark, "#{Time.now.utc.strftime('%FT%TZ')}\n")
    end
    if custom.key?(FRONTEND_ENTRY) && !old
      done.call
      return false
    end

    write_connector
    fs.replace!(builtins: now['builtins'] || {}, custom: custom.merge(FRONTEND_ENTRY => frontend_definition))
    done.call
    msg("LODE is on the launcher's Frontends tab now#{old ? ', in place of UberSuite' : ''}: pick it there to play in LODE's " \
        'window alone. ;lode frontend remove takes it off.')
    true
  end

  # ;lode frontend [install|remove]
  def self.frontend(action)
    fs = frontend_settings
    return msg('This Lich has no Frontends tab to add LODE to.') unless fs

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
      msg 'LODE is on the Frontends tab now. On the launcher, pick LODE as the frontend to play in this window alone ' \
          '(closing it logs out). The other frontends are as they were.'
    when 'remove'
      if custom.delete(FRONTEND_ENTRY)
        fs.replace!(builtins: now['builtins'] || {}, custom: custom)
        msg 'LODE is off the Frontends tab. Pick another frontend for characters that used it.'
      else
        msg 'LODE is not on the Frontends tab.'
      end
      File.delete(connector_path) if File.file?(connector_path)
      mark = File.join(File.dirname(connector_path), FRONTEND_MARK)
      File.write(mark, "removed\n") unless File.file?(mark)
    else
      on = custom.key?(FRONTEND_ENTRY)
      msg "LODE is #{on ? '' : 'not '}on the launcher's Frontends tab. " \
          "#{on ? 'Remove it with' : 'Add it with'} ;lode frontend #{on ? 'remove' : 'install'}."
    end
  rescue StandardError => e
    msg "Frontends tab: #{e.class}: #{e.message}"
  end
end

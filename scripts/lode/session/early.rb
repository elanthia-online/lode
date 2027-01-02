# The window before the character is in the game.

module Lode
  # --- the window while the game logs you in ------------------------------
  # Lich knows the character it is about to log in, and their settings are
  # saved here. So the connector starts LODE at once (;lode early), and the
  # window opens in its usual place with every module where you put it, empty.
  # Lode.run takes the same window over once the game knows the character.
  #
  # Until then nothing in it can be clicked or typed, no command goes out, and
  # nothing is saved: Lich keeps settings by the game's name for you, which it
  # does not have yet. LODE reports itself as Saga only after that too: the
  # player's autostart would start every Saga panel.
  EARLY_ARG = 'early'
  EARLY_GAMES = { 'GS3' => 'GSIV', 'GSX' => 'GSPlat', 'GSF' => 'GSF', 'GST' => 'GST' }.freeze
  EARLY_SLOW = 15 # seconds until the window says that the game is slow to answer
  AUTOSTART_MAX = 3 # seconds after the login that LODE waits for the player's autostart to begin
  AUTOSTART_PATIENCE = 60 # and for one that runs to end, as the connector does: what it starts must not take LODE for Saga yet
  AUTOSTART_SETTLE = 0.5 # after it ended, for the scripts it started
  EXPERIENCE_MAX = 30 # seconds to go without the experience line

  # Takes what an early window gets before it is live: nothing there is acted on.
  class DeadEvents
    def <<(_event) = self
    def push(*) = self
  end
  DEAD_EVENTS = DeadEvents.new.freeze

  # The character Lich was started for, and their saved settings.
  # @return [Hash, nil] { name:, scope:, saved: }, nil when Lich was not told or nothing is saved
  def self.early_who(argv = ARGV)
    at = argv.index('--login')
    name = at && argv[at + 1].to_s
    return nil unless name.to_s.match?(/\A[A-Za-z]+\z/)

    game = EARLY_GAMES[Lich::Common::Authentication::LoginHelpers.resolve_instance(argv)] or return nil
    [name, name.capitalize].uniq.each do |known|
      saved = Lich::Common::Settings.get_scoped_setting("#{game}:#{known}", :settings, script_name: 'lode')
      return { name: known, game: game, saved: Marshal.load(Marshal.dump(saved)) } if saved.is_a?(Hash) && !saved.empty?
    end
    nil
  end

  # Whose window it is: the game's name for you, or Lich's before the login.
  def self.who_name = @early ? @early[:name] : Char.name.to_s

  # Opens the window, empty. Anything that goes wrong here leaves LODE to
  # open it after the login, as it always could.
  # @return [Boolean] whether it is open
  def self.early_open(owner = Script.current)
    return false unless XMLData.name.to_s.empty? && (@early = early_who)

    @settings = nil # read again, from what was just found
    @early.merge!(events: Queue.new, at: l6_now)
    return early_drop || false if simple? # (that one opens after the login)

    prepare_art(owner)
    auto = settings['auto-resize']
    @window = window_first if auto
    self.model = early_model
    @early[:page] = make_page(owner, @early[:events])
    return true if Lich::API.webui_open(page: @early[:page])

    early_drop
    false
  rescue StandardError => e
    Lich.log "info: lode: no window before the login: #{e.class}: #{e.message}"
    early_drop
    false
  end

  # Waits for the game, with the window or without one.
  # @return [Symbol] :in, or :closed when the player closed the window
  def self.early_wait
    @login_at = @autostart_ended = @autostart_ran = nil
    started = l6_now
    until login_done?
      ev = @early ? @early[:events].pop(timeout: 0.05) : sleep(0.05) && nil
      case ev&.first
      when :close
        early_drop
        @end_session = sole_frontend?
        return :closed
      when :configure
        g = ev[1]
        next unless g[:width].to_i >= 50 && g[:height].to_i >= 50

        @early[:geometry] = g
        @window = [g[:width].to_i, g[:height].to_i]
      end
      next unless @early

      fresh = early_model(l6_now - started)
      next if fresh == model

      self.model = fresh
      redraw(@early[:page])
    end
    # Someone else is in: theirs is a window of its own.
    early_drop if @early && (XMLData.name != @early[:name] || XMLData.game != @early[:game])
    :in
  end

  # The game knows the character, Lich has loaded what it needs for the game,
  # and what the player's autostart starts is running.
  def self.login_done?
    return false if XMLData.name.to_s.empty? || !defined?(Lich::Common::PostLoad)

    now = l6_now
    @login_at ||= now
    return false unless experience_known? || now - @login_at > EXPERIENCE_MAX

    if Script.running?('(?:custom/)?autostart')
      @autostart_ran = true
      @autostart_ended = nil
      return now - @login_at > AUTOSTART_PATIENCE
    end
    @autostart_ended ||= now if @autostart_ran
    @autostart_ended ? now - @autostart_ended > AUTOSTART_SETTLE : now - @login_at > AUTOSTART_MAX
  end

  # The experience line comes with the login.
  def self.experience_known?
    XMLData.next_level_text =~ /(experience|until next level)/ && XMLData.next_level_value.integer? ? true : false
  end

  # Hands the window over to Lode.run: from here on the settings are the game's.
  # @return [Hash, nil] { page:, events:, geometry: }, nil without an early window
  def self.early_take
    taken = @early
    return nil unless taken

    @early = nil
    @settings = nil
    # The main loop keeps the place and size it was given meanwhile, and a close. Keys pressed until now are nobody's.
    left = []
    left << taken[:events].pop until taken[:events].empty?
    taken[:events] << [:configure, taken[:geometry]] if taken[:geometry]
    left.each { |ev| taken[:events] << ev if %i[close configure].include?(ev[0]) }
    taken
  end

  # Closes the early window for good.
  def self.early_drop
    page = @early && @early[:page]
    @early = nil
    @settings = nil
    @window = nil
    self.model = nil
    return unless page

    # (Its name has to be free for the window that opens after the login.)
    Lich::WebUI.close(page) rescue nil
    Lich::WebUI.service.registry.unregister(page.owner, page.id) rescue nil
  end

  # What the window says in the story's place.
  def self.early_words(seconds = 0)
    return ["#{@early[:name]} is not in: the game closed the connection."] if early_refused?

    return ["#{@early[:name]} is in.", 'Waiting for your autostart to finish...'] if @login_at && @autostart_ran && seconds > EARLY_SLOW

    ["Logging #{@early[:name]} in..."] + (seconds > EARLY_SLOW ? ['The game is taking longer than usual to answer.'] : [])
  end

  def self.early_refused? = defined?(Game) && Game.respond_to?(:closed?) && Game.closed? ? true : false

  # The page as it is for a character nothing is known of: their layout,
  # colors, text and icons, and nothing in any module.
  def self.early_model(seconds = 0)
    s = settings
    l6 = l6_view
    {
      early: early_words(seconds),
      esp: esp_view(l6), scale: s['scale'].to_f, on_top: s['on-top'] ? true : false,
      window: s['auto-resize'] ? @window : nil, inner: s['auto-resize'] ? nil : @window,
      background: s['background'], palette: s['palette'], bars_off: bars_off,
      show: { room: s['display-room'], silver: s['display-silver'], bounty: s['display-bounty'],
              atp: s['display-atp'], tp: s['display-tp'], percentcap: s['display-percentcap'] },
      today: 0, per_hour: 0, pulse: 0, silver: 0, bounty: 0,
      health: [0, 0], mana: [0, 0], stamina: [0, 0], spirit: [0, 0], atp_next: 0, atp_total: 0, tp_value: 0, tp_text: '',
      mind_value: 0, mind_text: '', stance_value: 0, stance_text: '', enc_value: 0, enc_text: '',
      percentcap: s['display-percentcap'] ? 0.0 : nil, wounds: {}, font: s['font-scale'].to_f,
      suite: { filters: safely('filters', {}) { filters_state } },
      design: s['design'], layouts: layout_list, l6: l6, styles: style_view, fill: fill_view(s), fill_bottom: bottom_view(s),
      quick: quick_shown, wheel: false, story_native: false, feed_pictures: feed_pictures?,
      icons: s['icons'], icon_color: s['icon-color'], doll: s['doll'], doll_hurt: s['doll-hurt-only'] == true,
      icon_sizes: { effects: s['effect-icons'], creatures: s['creature-icons'], players: s['player-icons'], gems: s['gem-icons'] }
    }
  end

  # These say nothing about a character: drawn as they always are.
  EARLY_WHOLE = %w[quick prompt].freeze

  # A module's layers with nothing in it yet: the background, its heading, and
  # the empty bars of those that have any. What a module says while it has
  # nothing to show (a hint, a button) is for a character who is in.
  def self.early_blank(id, layers)
    return layers if EARLY_WHOLE.include?(id)
    return layers.reject { |ly| %i[label region].include?(ly[:kind]) } if id == 'bars'

    head = no_titles? ? 0 : title_px
    layers.select do |ly|
      next false unless %i[label rectangle].include?(ly[:kind]) && ly[:x].to_f <= 4 && ly[:y].to_f < head

      ly[:kind] == :label ? ly[:emphasis] == :strong : ly[:h].to_f <= head
    end
  end

  # The words, in the middle of the module they stand in.
  def self.early_label(layers, words, w, h)
    line = 20 * font_scale
    top = ((h - line * words.size) / 2).floor
    words.each_with_index do |text, i|
      label(layers, 4, (top + line * i).floor, [w - 8, 1].max, line.ceil, text, i.zero? ? VALUE : CAPTION, align: :center, size: i.zero? ? 14 : 11, strong: i.zero?)
    end
  end
end

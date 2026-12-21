# The story's text: settings and the game's markup.

module UberSuiteWebUI
  # --- the story, the command line and Saga's settings (L6) -------------------
  # The game's main window as a front end shows it: every line outside the
  # streams other windows take (speech, thoughts, the room window, the
  # inventory...), coloured as Saga colours it (monsterbold, speech, room
  # names, links), with the commands sent and the scripts' output. Saga's
  # highlights, ignores and custom streams come in with --import-saga. It
  # reads what the front end is sent (see watch_story) and changes nothing:
  # Saga and every other front end get it as before.

  STORY_HOOK = 'ubersuite_webui_story'.freeze
  STORY_KEEP = 3000 # lines kept per window: a long session, and a bound on memory (ADVANCED: Scroll Back Buffer)
  STORY_KEEP_RANGE = (500..20_000).freeze
  def self.story_keep = (settings['story-buffer'] || STORY_KEEP).to_i.clamp(STORY_KEEP_RANGE.first, STORY_KEEP_RANGE.last)
  STORY_SEND = 150 # lines sent to the page, enough to fill a tall window
  STORY_NATIVE_SEND = 300 # at most this many lines go to Lich's story window; each viewer keeps its own scrollback
  # Lines a render carries normally. Lich checks every line of every render,
  # so 300 each time cost several ms; a viewer missing older ones (it just
  # opened, or skipped renders) asks with the window's history event.
  STORY_NATIVE_LIVE = 40
  STORY_HISTORY_SECS = 2.0 # how long an answer to history goes on carrying the older lines
  STORY_NATIVE_KEEP = 3000 # lines that scrollback holds, as the canvas story does
  STORY_SEG_MAX = 512 # runs a line may have in the story window (the page's bound)
  STORY_TEXT_MAX = 4096 # characters a run may have there
  STORY_STEP = 3 # lines per wheel notch (100 pixels of wheel), as Saga's system default
  STORY_LIVE = 60 # lines sent for the live pane under a split
  STORY_SPLIT = [0.3, 0.75].freeze # where a split may fall, as a share of the story's height
  STORY_TAP_MAX = 20_000 # client writes held for the reader; past this the newest are dropped
  # Lich puts this before every game line for a front end that asks (Saga
  # does): a line without it is Lich's or a script's. Saga drops it.
  STORY_SENTINEL = "\x1f"
  STORY_PAINT = 0.1 # seconds between redraws for new text (a full redraw is about 17 ms)
  STORY_HISTORY = 100 # commands the command line remembers
  STORY_HOLD = 65_536 # the most kept while waiting for the end of a tag or a room block
  # Elements whose text is shown; the text of any other (a room window
  # component, a dialog, the inventory) belongs to another window.
  STORY_TEXT_TAGS = %w[a d b i u preset span em strong roomdesc].freeze # lower case, as the element stack keeps them
  # The elements Saga reads as markup, as Saga's parser lists them (names are
  # case-sensitive there too). A tag of any other name is shown as written,
  # as Saga shows it.
  STORY_FE_TAGS = %w[pushStream popStream stream clearStream exposeStream streamWindow container deleteContainer
                     clearContainer closeContainers exposeContainer inv compDef component style preset output sep
                     streamId roomDesc a d b br pushBold popBold app playerID mode prompt roundTime castTime indicator
                     resource settings settingsInfo sentSettings endSetup FEVersion FEStart flag forcesave presets
                     macros palette getSkinVersion monopolize popup tipInfo annotate LaunchURL launchURL
                     pushInputState popInputState pulse celebration PantheonStatus nav compass dir roommeta
                     crtrStatus hostile worldEvent egMerchant room name description exists players exits extra left
                     right spell dialogData openDialog opendialog closeDialog closedialog exposeDialog clearDialog
                     dynaStream clearDynaStream progressBar label skin cmdButton closeButton checkBox radio
                     dropDownBox editBox upDownEditBox hScrollBar vScrollBar link menuLink menuImage image timer
                     string sagaImage sagaimage sagaLichScripts menu mi nomenu updateverbs noverbupdates cmdlist cli
                     cmdtimestamp switchQuickBar inventoryManager inventoryViewItem i continuation result objectives
                     objective task reward action].to_set.freeze
  # A tag as Saga finds one: "<" then a letter, "/" or "!", up to a ">" on
  # the same line (a quoted value, after "=", may hold either).
  # Possessive (*+), so a long line with no ">" fails at once and never backtracks.
  STORY_TAG = /\G<(\/?)([A-Za-z!][^\s\/>=]*)((?:=\s*"[^"]*"|=\s*'[^']*'|=|[^>\n=])*+)>/.freeze
  STORY_TAG_MAX = 8192 # longer than this, Saga reads the "<" as text
  STORY_FE_TAG = %r{<(/?)([A-Za-z][\w-]*)([^<>\n]*)>}.freeze
  STORY_ENTITIES = { 'lt' => '<', 'gt' => '>', 'amp' => '&', 'quot' => '"', 'apos' => "'" }.freeze
  # The game's presets, by the name Saga gives their colours.
  STORY_PRESET_KEYS = { 'speech' => 'speech', 'whisper' => 'whispers', 'thought' => 'thoughts', 'watching' => 'watching' }.freeze
  # Saga's text presets (Appearance > Reading and Attention > Text Presets),
  # in its order, with Saga 0.11.6's defaults: key => [label, default].
  # Selected Text and the two Selected Links have no use here yet (the story
  # window has no selection colour of its own); they are kept so an import
  # and the settings window carry them.
  STORY_TEXT = '#c1c1c1'.freeze
  STORY_PRESET_TABLE = {
    'roomName'          => ['Room Names', { 'color' => '#fed27af8', 'bold' => true }],
    'roomDesc'          => ['Room Descriptions', { 'color' => '#b5c3d9' }],
    'creatures'         => ['Boldtext', { 'color' => '#ff5252', 'bold' => true }],
    'noncombatants'     => ['Non-Hostile Creatures', { 'color' => '#05bd86', 'bold' => true }],
    'creaturesMono'     => ['Boldtext (fixedwidth)', { 'color' => '#ff5252', 'bold' => true }],
    'flares'            => ['Flares', { 'color' => '#ffd75e', 'bold' => true }],
    'speech'            => ['Speech', { 'color' => '#b4ff9d' }],
    'whispers'          => ['Whispers', { 'color' => '#31faff', 'italic' => true }],
    'thoughts'          => ['Thoughts', { 'color' => '#c1bbff', 'italic' => true }],
    'watching'          => ['Watching', { 'color' => '#ffaa72', 'italic' => true }],
    'players'           => ['Player Characters', { 'color' => '#f2c66d' }],
    'exits'             => ['Obvious Exits', { 'color' => '#7ee787' }],
    'links'             => ['Links', { 'color' => '#7ab6fe' }],
    'linksMono'         => ['Links (fixedwidth)', { 'color' => '#7ab6fe' }],
    'selectedLinks'     => ['Selected Links', { 'color' => '#5f86f9' }],
    'selectedLinksMono' => ['Selected Links (fixedwidth)', { 'color' => '#5f86f9' }],
    'commands'          => ['Commands', { 'color' => '#b5b5b5' }],
    'selectedText'      => ['Selected Text', { 'background' => '#608cf0e6' }]
  }.freeze
  STORY_PRESETS = STORY_PRESET_TABLE.transform_values { |_label, style| style.freeze }.freeze
  STORY_PRESET_FIELDS = %w[color background bold italic underline].freeze
  # The presets Saga colours inside fixed-width text only while Color Presets
  # in Fixed-Width Text is on.
  STORY_MONO_PRESETS = %w[speech whispers thoughts watching].freeze
  # The link presets: plain text colour while links are off, unless Keep Link
  # Colors When Links Are Off.
  STORY_LINK_KEYS = %w[links linksMono players exits].freeze
  SOUND_GAP = 1.0 # seconds before the same sound plays again
  # The longest one imported pattern may take on a line: they run on the
  # game's thread, so one that backtracks without end must not stop the game.
  SAGA_TIMEOUT = 0.05

  # A pattern from Saga, compiled with the timeout where this Ruby has one.
  def self.saga_regexp(src, flags)
    opts = flags == 'i' ? Regexp::IGNORECASE : 0
    Regexp.new(src, opts, timeout: SAGA_TIMEOUT)
  rescue ArgumentError
    Regexp.new(src, opts)
  end

  # One source's markup state, kept across server strings: a tag or a room
  # block cut in two waits for the rest.
  class StoryParser
    # game: whether its lines are the game's (true), a script's (false), or
    # :auto, from the front end's stream: Lich marks each game line with
    # STORY_SENTINEL for a front end that asks for it (Saga does); until one
    # is seen, every line counts as the game's. Triggers fire on the game's.
    # on_hidden, when set, gets each line of the streams in TRIGGER_STREAMS
    # (thoughts, speech...), which the story does not show.
    attr_accessor :on_hidden
    # on_prompt, when set, gets the text of each game prompt (">", "R>"...)
    # as it closes; the story shows it when story-prompt is on.
    attr_accessor :on_prompt

    def initialize(game: true, &emit)
      @emit = emit
      @game = game
      @hold = +''
      reset
      @segs = []
      @markup = +''
      @hidden = +''
    end

    # Back to plain main text: at every prompt, so an element the game never
    # closed hides nothing past it.
    def reset
      @elements = []
      @streams = []
      @bold = 0
      @preset = nil
      @style = nil
      @link = nil
      @mono = false
    end

    # Whether the line being read is the game's.
    def game_line?
      return @game unless @game == :auto

      @marked ? @line_marked == true : true
    end

    def feed(chunk)
      text = @hold + chunk.to_s
      @hold = +''
      # A room block (Saga's stream) is read whole, as the legacy lines.
      if (open = text.rindex('<room>')) && !text.index('</room>', open)
        @hold = text.size > STORY_HOLD ? +'' : text
        return
      end
      if text.include?('<room>') && defined?(Lich::Common::RoomBlock)
        text = (Lich::Common::RoomBlock.legacy_shape(text) rescue text)
      end
      tokens(text)
    end

    # Forget everything open or held: a script's lines each stand alone
    # unless they carry markup.
    def restart
      reset
      @hold = +''
      @tail = nil
      @segs = []
      @markup = +''
      @hidden = +''
      @line_marked = false
    end

    # An attribute's value, its entities read, or nil. It ends at the kind of
    # quote it began with: cmd="ask #1 about Ta'Vaalor". In single quotes, one
    # inside a word is an apostrophe.
    def self.attr(attrs, key)
      m = attrs.match(/\b#{key}=(?:"([^"]*)|'((?:[^']|'(?=\w))*))/) or return
      (m[1] || m[2]).gsub(/&(lt|gt|amp|quot|apos);/) { STORY_ENTITIES[Regexp.last_match(1)] }
    end

    # What a link points at: the game's object (<a exist noun>) or a command
    # (<d cmd>, or a <d> without one, whose text is the command).
    def self.link(name, attrs)
      return { exist: attr(attrs, 'exist'), noun: attr(attrs, 'noun'), coord: attr(attrs, 'coord') }.compact if name == 'a'

      cmd = attr(attrs, 'cmd')
      cmd ? { cmd: cmd } : { text: +'' }
    end

    # Drop a cut-off tag kept for the next chunk (script lines are whole).
    def drop_hold = (@hold = +'')

    # Whether text now would be hidden (inside a stream or a dialog).
    def inside? = !visible?

    # A whole line of plain text (a script's output), styled as key.
    def line(text, key = nil)
      @emit.call([[text.to_s, key]], text.to_s, @game == true)
    end

    private

    def visible? = @streams.empty? && @elements.all? { |e| STORY_TEXT_TAGS.include?(e) }

    # Text and tags, read the way Saga reads them: a "<" that starts no tag
    # is text, and so is a tag Saga does not know. A tag cut off at the end
    # waits for the next chunk.
    def tokens(text)
      pos = 0
      n = text.size
      while pos < n
        lt = text.index('<', pos)
        unless lt
          words(text[pos..])
          break
        end
        words(text[pos...lt]) if lt > pos
        prev = lt.positive? ? text[lt - 1] : @tail
        if text[lt, 4] == '<!--'
          stop = text.index('-->', lt + 4)
          return hold(text[lt..]) unless stop

          pos = stop + 3
          next
        end
        nxt = text[lt + 1]
        return hold(text[lt..]) if nxt.nil?

        if prev == '$' || !nxt.match?(%r{[A-Za-z/!]})
          words('<', decode: false)
          pos = lt + 1
          next
        end
        m = STORY_TAG.match(text, lt)
        if m.nil? || m[0].size > STORY_TAG_MAX
          rest = text[lt..]
          return hold(rest) if m.nil? && !rest.include?("\n") && rest.size <= STORY_TAG_MAX

          words('<', decode: false)
          pos = lt + 1
          next
        end
        if STORY_FE_TAGS.include?(m[2])
          tag(m[1] == '/', m[2], m[3])
        else
          words(m[0], decode: false)
        end
        pos = m.end(0)
      end
      @tail = text[-1] unless text.empty?
    end

    def hold(rest)
      @hold = rest if rest.size < STORY_HOLD
      nil
    end

    def tag(close, name, attrs)
      self_closing = attrs.end_with?('/')
      lname = name.downcase
      case lname
      when 'pushstream'
        flush_hidden
        @streams << (attrs[/\bid=["']([^"']*)/, 1] || '?')
      when 'popstream'
        flush_hidden
        @streams.pop
      when 'output' then @mono = attrs.match?(/\bclass=["'][^"']*\bmono\b/)
      when 'pushbold' then @bold += 1
      when 'popbold' then @bold = [@bold - 1, 0].max
      when 'style' then @style = attrs[/\bid=["']([^"']*)/, 1].to_s.then { |s| s.empty? ? nil : s }
      when 'prompt'
        if close
          shown = @prompt.to_s.gsub(/&(lt|gt|amp|quot|apos);/) { STORY_ENTITIES[Regexp.last_match(1)] }.strip
          @prompt = nil
          @on_prompt&.call(shown) if !shown.empty? && game_line?
          reset
        end
        @elements << lname unless close || self_closing
      when 'stream'
        close ? @streams.pop : (@streams << 'stream' unless self_closing)
      when 'br' then finish
      else
        if close
          i = @elements.rindex(lname)
          @elements.slice!(i..) if i
        elsif !self_closing
          @elements << lname
          @elements.shift while @elements.size > 32
        end
        case lname
        when 'preset' then @preset = close ? nil : attrs[/\bid=["']([^"']*)/, 1]
        when 'a', 'd' then @link = close ? nil : StoryParser.link(lname, attrs)
        # The game's verb menus and verb list (see story_menu_tag).
        when 'launchurl' then UberSuiteWebUI.launch_url(attrs) unless @game == false || close
        when 'menu', 'mi', 'nomenu', 'cmdlist', 'cli', 'cmdtimestamp'
          UberSuiteWebUI.story_menu_tag(lname, close, attrs) unless @game == false
        end
        @markup << (close ? "</#{lname}>" : "<#{name}#{attrs}>") if lname == 'a' && visible?
      end
    end

    def words(body, decode: true)
      unless visible?
        hidden_words(body)
        return
      end

      text = body
      if decode && text.include?('&')
        text = body.gsub(/&#x([0-9a-f]+);/i) { [Regexp.last_match(1).hex].pack('U') }
                   .gsub(/&#(\d+);/) { [Regexp.last_match(1).to_i].pack('U') }
                   .gsub(/&(lt|gt|amp|quot|apos);/) { STORY_ENTITIES[Regexp.last_match(1)] }
      end
      parts = text.split("\n", -1)
      parts.each_with_index do |part, i|
        mark(part)
        part = part.delete("\r#{STORY_SENTINEL}").tr("\t", ' ')
        unless part.empty?
          key = current_key
          last = @segs.last
          @link[:text] << part if @link&.key?(:text)
          if last && last[1] == key && last[2].equal?(@link) && last[3] == @mono
            last[0] << part
          else
            @segs << [+part, key, @link, @mono]
          end
          @markup << part
        end
        finish if i < parts.size - 1
      end
    end

    # A game line carries the sentinel where it starts.
    def mark(part)
      return unless @game == :auto && part.include?(STORY_SENTINEL)

      @marked = true
      @line_marked = true
    end

    # Text the story does not show: a line of a stream triggers read goes to
    # on_hidden; the rest is dropped.
    def hidden_words(body)
      if @on_prompt && @streams.empty? && @elements.last == 'prompt'
        @prompt ||= +''
        @prompt << body if @prompt.size < 40
      end
      keep = @on_hidden && TRIGGER_STREAMS.include?(@streams.last) && @elements.all? { |e| STORY_TEXT_TAGS.include?(e) }
      parts = body.split("\n", -1)
      parts.each_with_index do |part, i|
        mark(part)
        if keep && @hidden.size < STORY_TEXT_MAX
          @hidden << part.delete("\r#{STORY_SENTINEL}")
          @hidden_from = @streams.last
        end
        flush_hidden(eol: true) if i < parts.size - 1
      end
    end

    # The end of a hidden line (eol), or a stream that starts or ends.
    def flush_hidden(eol: false)
      text = @hidden
      @hidden = +''
      game = game_line?
      @line_marked = false if (eol || !text.empty?) && @segs.empty?
      return if text.strip.empty? || !@on_hidden || !game

      text = text.gsub(/&(lt|gt|amp|quot|apos);/) { STORY_ENTITIES[Regexp.last_match(1)] } if text.include?('&')
      from = @hidden_from
      @hidden_from = nil
      @on_hidden.call(text, from)
    end

    def current_key
      return (@mono ? 'creaturesMono' : 'creatures') if @bold.positive?
      return STORY_PRESET_KEYS[@preset] || @preset if @preset
      return (@mono ? 'linksMono' : 'links') if @link
      return @style if %w[roomName roomDesc].include?(@style)

      nil
    end

    def finish
      segs = @segs
      markup = @markup
      game = game_line?
      @segs = []
      @markup = +''
      @line_marked = false
      return if segs.all? { |t, _| t.strip.empty? }

      plain = segs.map(&:first).join
      # The room's players and its exits, as Saga colours them.
      swap = if plain.start_with?('Also here:') then 'players'
             elsif plain =~ /\AObvious (?:paths|exits):/ then 'exits'
             end
      segs = segs.map { |t, k, ln, mo| [t, STORY_LINK_KEYS.first(2).include?(k) ? swap : k, ln, mo] } if swap
      @emit.call(segs, markup, game)
    end
  end

  def self.story_mutex = (@story_mutex ||= Mutex.new)

  # Whether this Lich's WebUI has the story window (a Lich release
  # that has it) and it is wanted: native scrolling, selection,
  # links, find and timestamps. Else the story is drawn on the canvas.
  def self.story_native?
    settings['story-native'] != false && story_component?
  end

  def self.story_component?
    defined?(Lich::WebUI::Contract::TYPES) && Lich::WebUI::Contract::TYPES.include?(:story) ? true : false
  end

  # Names this run's story, so a page left open from an earlier run starts
  # over (and so does every window after a repaint, see story_repaint).
  def self.story_epoch
    @story_epoch ||= "run#{Process.clock_gettime(Process::CLOCK_REALTIME, :millisecond)}x#{@story_epochs = (@story_epochs || 0) + 1}"
  end

  # A click on a link in the story window: a command goes out as if typed;
  # a game object opens the game's menu of verbs for it at the pointer, as
  # Saga's point-and-click does (see story_menu_request). A right-click
  # sends nothing, and with links off (Alt+L) nothing is a link.
  def self.story_link(payload)
    p = payload || {}
    return if p[:button].to_s == 'secondary' || !links_on?
    return open_url(p[:command].to_s) if p[:command].to_s.match?(STORY_URL_WHOLE)

    if p[:command].to_s.strip != ''
      do_client(p[:command].to_s.dup)
    elsif p[:exist].to_s =~ /\A\d+\z/
      story_menu_request(p[:exist].to_s, p[:noun].to_s, p[:x], p[:y])
    elsif story_feature?(p[:exist].to_s)
      story_menu_request(p[:exist].to_s, p[:noun].to_s, p[:x], p[:y], go: true)
    end
  rescue StandardError => e
    msg "Could not send that: #{e.message}"
  end
  STORY_URL = %r{https?://[^\s<>"']+[^\s<>"'.,;:!?)\]]}
  STORY_URL_WHOLE = /\A#{STORY_URL}\z/

  # A web page in the system's own browser (Windows, Mac open, Linux xdg-open).
  def self.open_url(url)
    url = url.to_s
    return unless url.match?(STORY_URL_WHOLE)

    if defined?(Win32) && Win32.respond_to?(:ShellExecute)
      Win32.ShellExecute(hwnd: 0, lpOperation: 'open', lpFile: url, lpParameters: nil, lpDirectory: nil, nShowCmd: 1)
    elsif RUBY_PLATFORM.include?('darwin')
      Process.detach(Process.spawn('open', url))
    else
      Process.detach(Process.spawn('xdg-open', url))
    end
  rescue StandardError => e
    msg "Could not open the browser: #{e.message}"
  end

  # The quick links shown (ADVANCED turns each on or off).
  def self.quick_keys = QUICK_LINKS.map(&:first).select { |k| settings["quick-#{k}"] != false }

  # A quick link clicked: its command as if typed, the game's menu under
  # it, or the GOALS menu.
  def self.quick_link(key)
    _, _text, what, = QUICK_LINKS.find { |k, *| k == key }
    case what
    when String then do_client(what.dup)
    when :goals then goals_menu(key)
    when Array then story_menu_request(what[1], '', *quick_menu_at(key), quick: true)
    end
  end

  # The GOALS menu under its link, drawn as the game's menus are.
  def self.goals_menu(key)
    @menu_rev = (@menu_rev || 0) + 1
    @menu_pending = nil
    @story_menu = { rev: @menu_rev, items: GOALS_MENU.map(&:dup), pos: quick_menu_at(key) }
  end
end

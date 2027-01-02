# Which of your wounds bleed, and which are bandaged. The game says it only
# in HEALTH, so LODE reads every HEALTH that goes by and asks for one quietly
# while you bleed: when the bleeding starts or stops, when your wounds change,
# after you tend one, when a bandage comes off, and now and then in between. The doll marks them, and a
# click on a wound tends it (TEND, first aid) or cures it (CURE, an Empath's).
module Lode
  BLEED_HEARS = 'lode_bleeding'
  BLEED_FIRST = 100 # its place among Lich's hooks: ahead of anything that hides a HEALTH another script asked for
  BLEED_GAP = 3 # seconds between two quiet HEALTHs, at least
  BLEED_AGAIN = 30 # and one this often while you bleed: a wound bleeds less as it heals
  BLEED_CLEAR = 0.5 # seconds with no command of yours on its way before one: INFO and others open as a HEALTH does, and it takes the first that comes
  BLEED_HELD = 10 # and no longer than this: a script can send without a pause, or what gets no prompt
  BLEED_LINES = 80 # a HEALTH is shorter than this
  BLEED_OPENS = '<output class="mono"/>'
  BLEED_SHUTS = '<output class=""/>'
  BLEED_TABLE = 'Bleeding:'
  # Back                 1                   No               Yes                3s
  # Right arm         0 of 3                2010s              (bandaged: what still bleeds of what did, a time, and no more)
  BLEED_ROW = %r{\A(?:<d cmd=[^>]*>)?([A-Z][A-Za-z ]*?)(?:</d>)?\s{2,}(\d+)(?: of \d+)?\s+(Yes|No|\d+s)(?:\s+(Yes|No)(?:\s+(\S+))?)?\z}
  BLEED_ENDS = /Maximum Health Points:/ # every HEALTH has it, after the table
  # A wound was tended, or its bandage came off ("... come loose and you begin to bleed again."): ask again.
  BLEED_NEWS = /\A(?:After some effort you manage to (?:stop|reduce) the bleeding|The bandages on your [a-z ]+ come loose)/
  # What a click on a wound of the doll does.
  DOLL_CLICKS = { 'auto' => 'Cure it as an Empath, tend it as anyone else', 'cure' => 'Cure it (CURE, an Empath\'s)',
                  'tend' => 'Tend it (TEND, first aid)', 'off' => 'Nothing' }.freeze
  TEND_AREAS = %w[head neck chest abdomen back rightArm leftArm rightHand leftHand rightLeg leftLeg].freeze # what TEND takes: eyes and nerves do not bleed
  BLEED_MARK_PX = 10
  BLEED_RED = rgb(226, 44, 44)
  DOLL_KEYS = { 'doll-bleed' => [true, false], 'doll-click' => DOLL_CLICKS.keys }.freeze

  # What a HEALTH says of your bleeding: { area => { rate:, bandaged:, tend:, time: } },
  # {} when nothing bleeds, and nil when the lines are no HEALTH.
  def self.bleed_read(lines)
    lines = Array(lines).flat_map { |text| text.to_s.lines }.map(&:strip)
    return nil unless lines.any? { |line| line.match?(BLEED_ENDS) }

    from = lines.index(BLEED_TABLE)
    return {} unless from

    lines.drop(from + 1).each_with_object({}) do |line, rows| # (nothing after the table looks like one of its rows)
      area, rate, bandaged, tend, time = line.match(BLEED_ROW)&.captures
      key = area && BODY.find { |_, (name, *)| name == area.downcase }&.first
      rows[key] = { rate: rate.to_i, bandaged: bandaged != 'No', tend: tend == 'Yes', time: time } if key
    end
  end

  # What a HEALTH said (from then on LODE knows what is bandaged too).
  def self.bleed_take(rows)
    @bleed_read = true
    @bleed = rows.freeze
  end

  # One line of the game, as it came: a HEALTH is read when its last part has gone by.
  def self.bleed_hear(text)
    text.to_s.each_line do |line|
      @bleed_news = @bleed_news.to_i + 1 if line.match?(BLEED_NEWS)
      @bleed_others&.prompted if line.include?('<prompt ')
      if line.include?(BLEED_OPENS) then @bleed_block = []
      elsif @bleed_block
        @bleed_block << line
        if line.match?(BLEED_ENDS)
          bleed_take(bleed_read(@bleed_block))
          @bleed_block = nil
        elsif line.include?(BLEED_SHUTS) || @bleed_block.size > BLEED_LINES
          @bleed_block = nil
        end
      end
    end
  end

  # Whether anything shows it: the DOLL part, or BATTLE with your doll.
  def self.bleed_wanted?(l6)
    return false if settings['doll-bleed'] == false

    part_read?(l6, 'doll') || (part_shown?(l6, 'battle') && BATTLE_DOLL_SIDES.key?(settings['battle-doll']) && settings['battle-doll'] != 'off')
  end

  # For the page: what is known (nil until a HEALTH was read, and while nothing shows it).
  def self.bleed_state(l6) = bleed_wanted?(l6) ? @bleed : nil

  def self.bleed_tick
    want = bleed_wanted?(model && model[:l6])
    bleed_listen(want)
    bleed_ask if want
  end

  # Only listens: every line goes on as it came, whatever happens in here.
  def self.bleed_listen(want)
    return if want == (@bleed_heard == true)

    @bleed, @bleed_sig, @bleed_block, @bleed_asked, @bleed_read, @bleed_due = nil # what was known is old by the time it is wanted again
    @bleed_heard = want ? true : nil
    @bleed_others = want ? SentCommands.new : nil
    return (DownstreamHook.remove(BLEED_HEARS) rescue nil) unless want

    hook = proc do |text|
      bleed_hear(text) rescue nil # an error here must not cost a line of the game
      text
    end
    DownstreamHook.add(BLEED_HEARS, hook, priority: BLEED_FIRST, persist: false)
  rescue StandardError
    nil
  end

  def self.bleed_icon? = (XMLData.indicator['IconBLEEDING'] == 'y' rescue false)
  def self.bleed_dead? = (XMLData.indicator['IconDEAD'] == 'y' rescue false)

  # Asks HEALTH quietly when what it would say may have changed. With no blood
  # and nothing bandaged there is nothing to ask: nothing bleeds.
  def self.bleed_ask(now = Time.now)
    icon = bleed_icon?
    wounds = (model || {})[:wounds] || {}
    sig = [icon, wounds, @bleed_news.to_i]
    if sig == @bleed_sig && !(icon && @bleed_asked && (now - @bleed_asked).abs >= BLEED_AGAIN) # (whichever way the clock went)
      @bleed_due = nil
      return
    end

    # (until a HEALTH was read, a deep wound may be one that is bandaged already)
    open = @bleed_read ? !@bleed.empty? : wounds.any? { |_, (wound, _)| wound.to_i > 1 }
    unless icon || open
      @bleed = {}.freeze
      @bleed_sig = sig
      @bleed_due = nil
      return
    end
    # (when the last one went to the game, which switching the marks off and on does not forget)
    return if (@bleed_sent && (now - @bleed_sent).abs < BLEED_GAP) || bleed_dead? || LodeCharManager.open? || Script.running?('go2')

    @bleed_due ||= now
    return if @bleed_others && !@bleed_others.clear?(BLEED_CLEAR) && (now - @bleed_due).abs < BLEED_HELD # (the next turn asks)

    asked = quiet_job do
      rows = bleed_read(Lich::Util.quiet_command_xml('health', /#{Regexp.escape(BLEED_OPENS)}/, /<prompt time=/))
      bleed_take(rows) if rows
    end
    @bleed_asked, @bleed_sent, @bleed_sig, @bleed_due = now, now, sig, nil if asked
  end

  def self.bleed_stop
    bleed_listen(false)
  end

  # --- a click on the doll ---------------------------------------------------------

  # cure, tend or off: what is chosen, and for auto what your profession does.
  def self.doll_way(prof)
    way = DOLL_CLICKS.key?(settings['doll-click']) ? settings['doll-click'] : 'auto'
    way == 'auto' ? (prof.to_s == 'Empath' ? 'cure' : 'tend') : way
  end

  # What a HEALTH said of an area, in words: nil when it said nothing of it.
  def self.bleed_words(row)
    return nil unless row

    still = "bleeding #{row[:rate]} a round"
    row[:bandaged] ? ['bandaged', (still if row[:rate].positive?)].compact.join(', ') : still
  end

  # What a click on an area of the doll does.
  # @return [Array(String, String)] the command to send (nil: none), and what its tip says
  def self.doll_act(area, m)
    name = BODY.dig(area, 0)
    return [nil, nil] unless name

    known = m[:bleed]
    row = (known || {})[area]
    state = bleed_words(row)
    case doll_way(m[:profession])
    when 'cure' then ["cure #{name}", ["cure #{name}", state].compact.join(' - ')]
    when 'tend'
      if !TEND_AREAS.include?(area) then [nil, "#{name} - first aid cannot tend it"]
      elsif known.nil? then ["tend my #{name}", "tend #{name}"] # no HEALTH read yet: the game says whether it bleeds
      elsif row.nil? then [nil, "#{name} - not bleeding, so there is nothing to tend"]
      elsif row[:tend] then ["tend my #{name}", "tend #{name} - #{state}#{", takes #{row[:time]}" if row[:time]}"]
      else [nil, "#{name} - #{state}#{', beyond your first aid' unless row[:bandaged]}"]
      end
    else [nil, [name, state].compact.join(' - ')]
    end
  end

  # The doll's settings, from its menu: the marks, and what a click does.
  def self.doll_set(key, value)
    return unless DOLL_KEYS.key?(key) && DOLL_KEYS[key].include?(value)

    settings[key] = value
    save_settings
  end

  # The mark beside a wound's badge: a drop for one that bleeds, a cross for one that is bandaged.
  def self.bleed_mark(l, src, x, y, row)
    return unless src[:dot]

    px = BLEED_MARK_PX
    if row[:bandaged]
      tinted(l, src[:dot], x - 1, y - 1, px + 2, px + 2, rgb(20, 24, 32))
      tinted(l, src[:dot], x, y, px, px, rgb(244, 244, 238))
      l << { kind: :rectangle, mode: :fill, x: x + 2, y: y + (px / 2) - 1, w: px - 4, h: 2, color: BLEED_RED }
      l << { kind: :rectangle, mode: :fill, x: x + (px / 2) - 1, y: y + 2, w: 2, h: px - 4, color: BLEED_RED }
    else
      # A drop: a point over a round.
      tinted(l, src[:dot], x, y + 3, px, px, rgb(20, 24, 32))
      tinted(l, src[:dot], x + 1, y + 4, px - 2, px - 2, BLEED_RED)
      [[4, 1, 2], [3, 3, 4], [2, 5, 6]].each { |dx, dy, w| l << { kind: :rectangle, mode: :fill, x: x + dx, y: y + dy, w: w, h: 2, color: BLEED_RED } }
    end
  end
end

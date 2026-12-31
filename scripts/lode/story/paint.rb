# Highlights, presets, links and toasts.

module Lode
  # Under the link, in page pixels.
  def self.quick_menu_at(key)
    r = l6_framed[0]['quick']
    return [0, 0] unless r

    scale = l6_geometry[0]
    # At the text size the links are drawn at.
    font = with_font(settings['font-scale'].to_f.clamp(*FONT_RANGE)) { l6_part_font('quick', r[2], r[3]) }
    with_font(font) do
      _, _, sx, sy, = quick_slots(quick_shown, r[2]).find { |k, *| k == key } || [nil, nil, 0, 0]
      top = l6_bar_rect ? 0 : l6_bar_h
      [((r[0] + sx) * scale).round, ((top + r[1] + sy + quick_row) * scale).round]
    end
  end

  # The game's answer to GOALS (and its news, calendar and other pages): a
  # <LaunchURL src="/gs4/..."/> on play.net, signed for this character.
  # Saga, Wrayth and Lich's Wizard translation open it themselves; with no
  # front end but this window (or one that cannot) the browser opens it
  # here, the address never shown or logged.
  LAUNCH_SRC = %r{\A/[^\s"'<>]+\z}
  FE_OPENS_URLS = /wizard|stormfront|wrayth|saga|avalon/i
  def self.launch_url(attrs)
    src = StoryParser.attr(attrs, 'src').to_s.gsub('&amp;', '&')
    return unless src.match?(LAUNCH_SRC)

    asked = @goals_at && l6_now - @goals_at < 60
    return unless sole_frontend? || (asked && !$frontend.to_s.match?(FE_OPENS_URLS))

    @goals_at = nil
    open_url("https://www.play.net#{src}")
  end

  # A room feature: a negative id (a door, an arch, a shop) that is not a
  # player's (players have negative ids too, and a click on one sends nothing).
  def self.story_feature?(exist)
    exist.match?(/\A-\d+\z/) && Array(GameObj.pcs).none? { |pc| pc.id.to_s == exist }
  rescue StandardError
    false
  end

  def self.story_lines = (@story_lines ||= Hash.new { |h, k| h[k] = [] })
  def self.story_back = (@story_back ||= Hash.new(0))

  # Saga's settings as imported (see saga_import), or none.
  def self.saga = settings['saga'].is_a?(Hash) ? settings['saga'] : {}
  # Saga's custom streams, then your own windows.
  def self.saga_streams = Array(saga['streams']) + own_windows

  # Saga's Links settings, the room name brackets, and the rest of the
  # story's own settings (the setup window's Story tab).
  def self.links_on? = settings['links'] != false

  # The text presets in use: Saga's defaults, then what --import-saga
  # brought, then what the setup window changed.
  def self.story_presets
    mine = @hl_preview ? @hl_preview[:presets] : settings['presets']
    mine = {} unless mine.is_a?(Hash)
    got = saga['presets'].is_a?(Hash) ? saga['presets'] : {}
    STORY_PRESETS.to_h { |key, style| [key, style.merge(got[key].is_a?(Hash) ? got[key] : {}).merge(mine[key].is_a?(Hash) ? mine[key] : {})] }
  end

  # The imported rules, compiled once per import (or change of presets).
  def self.story_rules
    data = @hl_preview ? @hl_preview[:saga] : saga
    mine = @hl_preview ? @hl_preview[:presets] : settings['presets']
    own = settings['windows']
    rules = @story_rules
    return rules if rules && rules[:from].equal?(data) && rules[:mine].equal?(mine) && rules[:own].equal?(own)

    compile = ->(list) { Array(list).filter_map { |r| (saga_regexp(r['src'], r['flags']) rescue nil) } }
    presets = story_presets
    flares = presets['flares'] || {}
    @story_rules = {
      from: data, mine: mine, own: own,
      ignores: settings['ignores-off'] == true ? [] : compile.(data['ignores']),
      streams: saga_streams.map do |st|
        { id: st['id'], move: st['mode'] != 'copy', rules: compile.(st['rules']), sources: Array(st['sources']).map(&:to_s) }
      end,
      highlights: Array(data['highlights']).filter_map do |h|
        rx = (saga_regexp(h['src'], h['flags']) rescue nil)
        next unless rx

        # A Flares highlight takes the Flares preset for what it leaves unset
        # (or off: the import writes every B and I).
        style = ->(k) { h['type'] == 'flares' ? (h[k] || flares[k]) : h[k] }
        scope = { 'line' => :line, 'group' => :group }.fetch(h['scope'], :match)
        { rx: rx, scope: scope, line: scope == :line, color: style.('color'), background: style.('background'),
          bold: style.('bold'), italic: style.('italic'), underline: style.('underline'), sound: h['sound'],
          notify: h['notify'] == true }
      end,
      presets: presets,
      text: data['text'] || STORY_TEXT
    }
  end

  # Whether rx matches text. A pattern that runs past its timeout is turned
  # off for the rest of the session (and said once), never tried again.
  def self.saga_hit?(rx, text)
    return false if @saga_slow&.key?(rx)

    rx.match?(text)
  rescue RegexpError
    saga_slow(rx)
    false
  end

  def self.saga_slow(rx)
    (@saga_slow ||= {})[rx] = true
    msg "A Saga pattern took too long and is off until the next import or restart: #{rx.source[0, 80]}"
  end

  # A finished line: its triggers fired (the game's lines only), dropped
  # when ignored, given to the custom streams it matches (taken out of the
  # story when a stream moves its lines), coloured and highlighted, and its
  # highlight's sound played and toast shown.
  def self.story_route(segs, markup, game = false, prompted: false)
    plain = segs.map(&:first).join
    story_triggers(plain) if game
    rules = story_rules
    return if rules[:ignores].any? { |rx| saga_hit?(rx, plain) }

    to = []
    moved = false
    rules[:streams].each do |st|
      next unless st[:rules].any? { |rx| saga_hit?(rx, plain) || (markup != plain && saga_hit?(rx, markup)) }

      to << st[:id]
      moved ||= st[:move]
    end
    # The waiting prompt goes above what the story shows; it waits on past a
    # line that was ignored or moved, else each of those would leave a bare >.
    if !moved && !prompted && (pending = story_prompt_take)
      story_route([[pending, 'commands']], pending, false, prompted: true)
    end
    to.unshift('story') unless moved
    line, sound, toast = story_paint(segs, plain, rules)
    to.each { |id| story_push(id, line, game: game) }
    story_sound(sound) if sound
    story_toast(line[1].map(&:first).join) if toast
  end

  # Whether a bold creature link is one the game knows as non-hostile
  # (Saga's Non-Hostile Creatures preset).
  def self.story_peaceful?(link)
    id = link && link[:exist]
    return false unless id

    npc = Array(GameObj.npcs).find { |o| o.id.to_s == id }
    type = npc.respond_to?(:type) ? npc.type.to_s : ''
    type.include?('passive') && !type.include?('aggressive')
  rescue StandardError
    false
  end

  # The room name without the brackets the game puts round it, as Saga
  # shows it unless Brackets Around Room Names is on.
  def self.story_unbracket(segs)
    opened = closed = false
    segs.map do |t, k, *rest|
      next [t, k, *rest] unless k == 'roomName'

      t = t.sub(/\A(\s*)\[/) { opened = true; Regexp.last_match(1) } unless opened
      t = t.sub(']') { closed = true; '' } if opened && !closed
      [t, k, *rest]
    end
  end

  # [line background, runs of [text, colour, background, bold, italic,
  # link, underline], the time it came, the story window's form of it
  # (story_wire), the parser's runs (to paint it again)], colours as
  # #rrggbb(aa). Presets first, then the highlights: the longest match
  # underneath and a shorter one inside it on top, as Saga (and Wrayth)
  # layer them; a rule scoped to its group colours only the first capture
  # group. Also the first sound and whether a highlight asks for a toast.
  def self.story_paint(segs, plain, rules, time = nil)
    source = segs
    presets = rules[:presets]
    base = rules[:text]
    s = settings
    links = s['links'] != false
    keep_colors = s['link-colors'] == true
    underline_links = s['link-underline'] == true
    mono_presets = s['mono-presets'] != false
    if s['room-brackets'] == false && segs.any? { |_, k| k == 'roomName' }
      segs = story_unbracket(segs)
      plain = segs.map(&:first).join
    end
    fg = []
    bg = []
    bold = []
    ital = []
    under = []
    link = []
    creature = []
    fixed = []
    segs.each do |text, key, ln, mono|
      key = 'noncombatants' if key == 'creatures' && story_peaceful?(ln)
      key = nil if mono && !mono_presets && STORY_MONO_PRESETS.include?(key)
      pr = (key && presets[key]) || {}
      pr = {} if !links && !keep_colors && STORY_LINK_KEYS.include?(key)
      n = text.length
      fg.concat([pr['color'] || base] * n)
      bg.concat([pr['background']] * n)
      bold.concat([pr['bold'] ? true : false] * n)
      ital.concat([pr['italic'] ? true : false] * n)
      under.concat([pr['underline'] || (ln && links && underline_links) ? true : false] * n)
      link.concat([links ? ln : nil] * n)
      creature.concat([%w[creatures creaturesMono noncombatants].include?(key)] * n)
      fixed.concat([mono ? true : false] * n)
    end
    # Make URL Links: a web address the game did not link opens in the browser.
    if links && s['url-links'] != false && plain.include?('://')
      plain.to_enum(:scan, STORY_URL).each do
        md = Regexp.last_match
        ln = { cmd: md[0] }.freeze
        (md.begin(0)...md.end(0)).each { |i| link[i] ||= ln }
      end
    end
    line_bg = nil
    sound = nil
    toast = false
    spans = []
    rules[:highlights].each do |h|
      next if @saga_slow&.key?(h[:rx])

      hit = false
      begin
        if h[:scope] == :line
          if h[:rx].match?(plain)
            hit = true
            spans << [0, plain.length, h]
            line_bg = h[:background] if h[:background]
          end
        else
          plain.scan(h[:rx]) do
            md = Regexp.last_match
            b, e = h[:scope] == :group && md.size > 1 && md.begin(1) ? md.offset(1) : md.offset(0)
            next if e <= b

            hit = true
            spans << [b, e, h]
          end
        end
      rescue RegexpError
        saga_slow(h[:rx])
        next
      end
      next unless hit

      sound ||= h[:sound]
      toast ||= h[:notify]
    end
    pre = s['bold-over-highlights'] == true ? [fg.dup, bold.dup] : nil
    spans.each_with_index.sort_by { |(b, e, _), i| [b - e, i] }.each do |(b, e, h), _|
      (b...e).each do |i|
        fg[i] = h[:color] if h[:color]
        bg[i] = h[:background] if h[:background] && !h[:line]
        bold[i] = true if h[:bold]
        ital[i] = true if h[:italic]
        under[i] = true if h[:underline]
      end
    end
    # Monsterbold over highlights: a creature keeps its own colour.
    if pre
      creature.each_with_index do |c, i|
        next unless c

        fg[i] = pre[0][i]
        bold[i] = pre[1][i]
      end
    end
    runs = []
    plain.each_char.with_index do |c, i|
      last = runs.last
      if last && last[1] == fg[i] && last[2] == bg[i] && last[3] == bold[i] && last[4] == ital[i] &&
         last[5].equal?(link[i]) && last[6] == under[i] && last[7] == fixed[i]
        last[0] << c
      else
        runs << [+c, fg[i], bg[i], bold[i], ital[i], link[i], under[i], fixed[i]]
      end
    end
    runs.each { |r| r[0].freeze }
    time ||= Time.now.to_i
    [[line_bg, runs, time, story_wire(line_bg, runs, time, base, presets.dig('links', 'color')), source].freeze, sound, toast]
  end

  # While the Text Highlights window is open its draft colours the story and
  # the feeds, past lines too, as Saga's does: each add or change shows at
  # once, and Cancel puts the saved ones back. Okay keeps them.
  def self.hl_preview_sync
    d = @dialog
    dr = d && d[:kind] == 'highlights' ? d[:draft] : nil
    was = @hl_preview
    if dr.nil?
      return unless was

      @hl_preview = nil
    else
      sig = [dr['highlights'], dr['presets']].hash
      return if was && was[:sig] == sig

      list = Array(dr['highlights']).reject { |h| h['src'].to_s.empty? }.map(&:dup)
      @hl_preview = { sig: sig, changed: was ? true : false, saga: saga.merge('highlights' => list),
                      presets: dr['presets'].transform_values { |st| st.compact } }
    end
    @story_rules = nil
    # Opened, or shut with nothing changed: the lines already look like this.
    story_repaint if (@hl_preview || was)[:changed]
  rescue StandardError
    nil
  end

  # Paints every kept line again (links switched, presets changed), and
  # starts the story windows over so they show the new colours.
  def self.story_repaint
    rules = story_rules
    story_mutex.synchronize do
      story_lines.each_value do |list|
        list.map! { |l| l[4] ? story_paint(l[4], l[4].map(&:first).join, rules, l[2])[0] : l }
      end
    end
    @story_epoch = nil
    @story_history = nil
    story_changed
  end

  # Alt+L, the links button: Saga's Enable Clickable Links. Off, linked
  # text shows in the plain text colour and runs nothing.
  def self.links_toggle
    settings['links'] = !links_on?
    save_settings
    story_repaint
    @story_menu = nil
    msg(links_on? ? 'Links are on.' : 'Links are off: linked text is plain (Alt+L turns them on).')
  end

  # --- toasts: a highlight's Notify ----------------------------------------
  TOAST_MAX = 4 # toasts waiting to show; past this the oldest go
  TOAST_TEXT = 300

  def self.story_toast(text)
    return if settings['toasts'] == false

    story_mutex.synchronize do
      list = (@toasts ||= [])
      list << text.strip[0, TOAST_TEXT]
      list.shift while list.size > TOAST_MAX
    end
  end

  def self.toast_pending? = !(@toasts.nil? || @toasts.empty?)
  def self.take_toast = story_mutex.synchronize { @toasts&.shift }
end

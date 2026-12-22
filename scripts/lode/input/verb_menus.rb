# The game's verb menus.

module Lode
  # --- the game's verb menus (Saga's point-and-click) ------------------------
  # Clicking an object asks the game for its menu: "_menu #<id> <n>", answered
  # by <menu id="n"> with an <mi coord=...> for each verb. A coord names a
  # verb in the game's verb list (<cmdlist>, which "_menu update" sends, as
  # Saga sends it at login), kept in data/lode/verbs.json. With no
  # menu (or none in MENU_WAIT seconds) the click looks at the object, as before.
  MENU_WAIT = 3.0
  MENU_IDS = (10..99).freeze # Saga numbers its own 1 to 9
  MENU_MAX = 60 # verbs shown
  VERBS_FILE = 'verbs.json'.freeze

  def self.verbs_path = File.join(DATA_DIR, 'lode', VERBS_FILE)

  # coord => [menu text, command, menu category].
  def self.verbs
    @verbs ||= begin
      d = File.file?(verbs_path) ? JSON.parse(File.read(verbs_path)) : {}
      d['verbs'].is_a?(Hash) ? d['verbs'] : {}
    rescue StandardError
      {}
    end
  end

  def self.story_menu_state = @story_menu

  # go: a room feature (a door, an arch, a shop): its menu's go (or climb)
  # runs at once, as Saga goes through on a click; one without shows its menu.
  # extra: [[menu text, command]] added to the game's verbs (the inventory's recall).
  def self.story_menu_request(exist, noun, x, y, go: false, quick: false, extra: nil)
    @menu_seq = ((@menu_seq || MENU_IDS.last) - MENU_IDS.first + 1) % MENU_IDS.size + MENU_IDS.first
    id = @menu_seq.to_s
    @menu_pending = { id: id, exist: exist, noun: noun, pos: [x.to_i.clamp(0, 65_536), y.to_i.clamp(0, 65_536)], at: l6_now,
                      go: go, quick: quick, extra: extra }
    @menu_waiting = nil
    @story_menu = nil
    if verbs.empty? && !@verbs_asked
      @verbs_asked = true
      put '_menu update 0'
    end
    put "_menu ##{exist} #{id}"
  end

  # The menu tags as the parser reads them, from the game's text.
  def self.story_menu_tag(name, close, attrs)
    a = ->(k) { StoryParser.attr(attrs, k) }
    case name
    when 'menu'
      if close
        cap = @menu_cap
        @menu_cap = nil
        story_menu_open(cap) if cap
      else
        @menu_cap = { id: a.('id').to_s, items: [] }
      end
    when 'mi'
      if @menu_cap && @menu_cap[:items].size < 400
        @menu_cap[:items] << { coord: a.('coord').to_s, noun: a.('noun'), exist: a.('exist'), cat: a.('menu_cat'),
                               text: a.('text'), cmd: a.('cmd') }.compact
      end
    when 'nomenu'
      pend = @menu_pending
      story_menu_fallback if pend && [nil, pend[:id]].include?(a.('id'))
    when 'cmdlist'
      if close
        cap = @cmdlist_cap
        @cmdlist_cap = nil
        verbs_learn(cap) if cap
      else
        @cmdlist_cap = { stamp: a.('timestamp').to_s, verbs: {} }
      end
    when 'cli'
      coord = a.('coord')
      if @cmdlist_cap && coord && @cmdlist_cap[:verbs].size < 50_000
        @cmdlist_cap[:verbs][coord] = [a.('menu').to_s, a.('command').to_s, a.('menu_cat').to_s]
      end
    end
  rescue StandardError => e
    debug "verb menu: #{e.message}"
  end

  def self.verbs_learn(cap)
    return if cap[:verbs].empty?

    @verbs = verbs.merge(cap[:verbs])
    begin
      FileUtils.mkdir_p(File.dirname(verbs_path))
      File.write(verbs_path, JSON.generate({ 'timestamp' => cap[:stamp], 'verbs' => @verbs }))
    rescue StandardError => e
      debug "verbs.json: #{e.message}"
    end
    waiting = @menu_waiting
    @menu_waiting = nil
    story_menu_open(waiting) if waiting
  end

  # A verb's text with the object put in, as Saga does: # becomes #<id>
  # (its noun in the menu's own text) and @ the noun.
  def self.story_verb_fill(text, exist, noun, label: false)
    t = text.to_s
    t = t.gsub(/(^|\s)#(?=\s|$)/) { "#{Regexp.last_match(1)}#{label ? noun : "##{exist}"}" } if exist && !exist.empty?
    t = t.gsub(/(^|\s)@(?=\s|$)/) { "#{Regexp.last_match(1)}#{noun}" } if noun && !noun.empty?
    t.strip
  end

  def self.story_menu_open(cap)
    pend = @menu_pending
    return unless pend && cap[:id] == pend[:id]

    if verbs.empty?
      @menu_waiting = cap # the verb list is on its way
      return
    end
    items = cap[:items].filter_map do |mi|
      menu, command, cat = verbs[mi[:coord]]
      text = mi[:text] || menu
      cmd = mi[:cmd] || command
      next if text.to_s.strip.empty? || cmd.to_s.strip.empty?

      exist = mi[:exist] || pend[:exist]
      noun = mi[:noun] || pend[:noun]
      [story_verb_fill(text, exist, noun, label: true), story_verb_fill(cmd, exist, noun), (mi[:cat] || cat).to_s]
    end
    @menu_pending = nil
    return story_menu_fallback(pend) if items.empty?

    items += story_menu_extra(pend, items)

    if pend[:go] && (enter = STORY_GO_VERBS.lazy.filter_map { |rx| items.find { |_t, c, _k| c.match?(rx) } }.first)
      return do_client(enter[1].dup)
    end

    @menu_rev = (@menu_rev || 0) + 1
    @story_menu = { rev: @menu_rev, items: items.first(MENU_MAX), pos: pend[:pos] }
    @story_events&.<<([:story_menu])
  end

  # The verbs of our own a menu was asked for with, but those the game's
  # menu already has, listed with its first verbs.
  def self.story_menu_extra(pend, items)
    cat = items.first ? items.first[2] : ''
    Array(pend[:extra]).reject { |_text, cmd| items.any? { |_t, c, _k| c.to_s.split.first.to_s.casecmp?(cmd.to_s.split.first.to_s) } }
                       .map { |text, cmd| [text, cmd, cat] }
  end

  # A room feature's menu items that go through it, best first.
  STORY_GO_VERBS = [/\Ago\s/i, /\Aclimb\s/i].freeze

  # No menu for it: look at it, as a click did before (a room feature: go).
  def self.story_menu_fallback(pend = @menu_pending)
    @menu_pending = @menu_waiting = nil
    # A quick link's menu that never came: nothing to look at instead.
    return unless pend && !pend[:quick]

    # Asked for with verbs of our own: a menu of look and those.
    if pend[:extra]
      @menu_rev = (@menu_rev || 0) + 1
      @story_menu = { rev: @menu_rev, items: [['look', "look ##{pend[:exist]}", '']] + story_menu_extra(pend, []), pos: pend[:pos] }
      @story_events&.<<([:story_menu])
      return
    end

    do_client(pend[:go] && !pend[:noun].to_s.empty? ? "go #{pend[:noun]}" : "look ##{pend[:exist]}")
  end

  # From the run loop: a menu the game never answered.
  def self.story_menu_tick
    pend = @menu_pending
    story_menu_fallback if pend && l6_now - pend[:at] > MENU_WAIT
  end

  # From the run loop: [:story_verb, rev, i] or [:story_menu_closed, rev].
  def self.story_menu_event(kind, rev, index = nil)
    sm = @story_menu
    return unless sm && sm[:rev] == rev

    @story_menu = nil
    cmd = kind == :story_verb && sm[:items][index.to_i]&.at(1)
    do_client(cmd.dup) if cmd
  end

  # The menu's category label, from the game's menu_cat (for example
  # 5_emotes): the words after the number.
  def self.story_menu_cat(cat)
    words = cat.to_s.split('_', 2)[1].to_s.tr('_', ' ').strip
    words.empty? ? 'More' : words.capitalize
  end

  # The verb menu at the pointer, in page pixels: its verbs by category,
  # a long category in a submenu of its own when the menu is long.
  def self.story_menu(b, events, sm)
    rev = sm[:rev]
    pr = @story_menu_procs
    unless pr && pr[:queue].equal?(events) && pr[:rev] == rev
      pr = @story_menu_procs = { queue: events, rev: rev, dismiss: proc { events << [:story_menu_closed, rev] },
                                 pick: Hash.new { |h, i| h[i] = proc { events << [:story_verb, rev, i] } } }
    end
    groups = sm[:items].each_with_index.group_by { |(_, _, cat), _| cat.to_s.split('_').first.to_s }.values
    long = sm[:items].size > 25
    b.instance_exec do
      verb = ->((label, _cmd, _cat), i) { button(key: "v#{i}", label: label[0, 60], on: { activate: pr[:pick][i] }) }
      group(key: "story_menu_#{rev}", menu: :context, open: true, popup_position: sm[:pos], on: { dismiss: pr[:dismiss] }) do
        groups.each_with_index do |list, gi|
          divider(key: "d#{gi}") if gi.positive?
          if long && list.size >= 6
            group(key: "g#{gi}", menu: :submenu, label: Lode.story_menu_cat(list.first[0][2])) { list.each { |it, i| verb.(it, i) } }
          else
            list.each { |it, i| verb.(it, i) }
          end
        end
      end
    end
  end

  # The directions a coord link can name: with no verb list yet, these still go.
  STORY_DIRECTIONS = %w[north northeast east southeast south southwest west northwest up down out].freeze

  # What a click on a link sends, or '' for an object (whose menu opens). A
  # <d> sends its cmd or its text. An <a> with a coord is a command from the
  # game's verb list (Wrayth's cmdlist), as Saga runs it: the room's
  # exits are coord 2524,1864, "go @", so clicking north goes north; a spell
  # list's are "prepare @" and the like.
  def self.story_link_command(ln)
    if ln[:coord]
      _menu, cmd, = verbs[ln[:coord]]
      cmd ||= 'go @' if STORY_DIRECTIONS.include?(ln[:noun].to_s)
      return story_verb_fill(cmd, ln[:exist], ln[:noun]) if cmd && !cmd.to_s.strip.empty?
    end
    return '' if ln[:exist]

    (ln[:cmd] || ln[:text]).to_s.strip
  end

  # A painted line as Lich's story window takes it: runs of text with their
  # colours and links, within the page's bounds.
  # base: the story's own text colour, links: its links' (the links preset).
  # Text in one of them is sent with no colour, so it takes the window's
  # (a part's Text style colours, else those same two).
  def self.story_wire(line_bg, runs, time, base = nil, links = nil)
    segs = runs.map do |text, fg, bg, bold, ital, ln, under, mono|
      text = text[0, STORY_TEXT_MAX]
      seg = { text: text }
      plain = (base && fg == base) || (ln && links && fg == links)
      (c = story_rgb(fg)) && !plain && (seg[:color] = c)
      seg[:mono] = true if mono
      (c = story_rgb(bg)) && (seg[:background] = c)
      seg[:bold] = true if bold
      seg[:italic] = true if ital
      seg[:underline] = true if under
      if ln
        cmd = story_link_command(ln)
        to = {}
        to[:command] = cmd[0, 4000] unless cmd.empty?
        to[:exist] = ln[:exist][0, 200] if ln[:exist] && cmd.empty?
        to[:noun] = ln[:noun][0, 200] if ln[:noun]
        seg[:link] = to unless to.empty?
      end
      seg.size == 1 ? text : seg
    end
    if segs.size > STORY_SEG_MAX
      rest = segs[STORY_SEG_MAX - 1..].map { |g| g.is_a?(Hash) ? g[:text] : g }.join
      segs = segs.first(STORY_SEG_MAX - 1) << rest[0, STORY_TEXT_MAX]
    end
    line = { segments: segs, time: time }
    (c = story_rgb(line_bg)) && (line[:background] = c)
    line
  end

  def self.story_serial = (@story_serial ||= Hash.new(0))
  # Story id => [first serial a viewer asked for, monotonic time the answer ends].
  def self.story_history = (@story_history ||= {})

  # A story window lacks lines from serial from on: renders carry them (back
  # to what can be sent) for STORY_HISTORY_SECS.
  def self.story_history_request(id, from)
    story_mutex.synchronize do
      was = story_history[id]
      from = [from.to_i, was[0]].min if was
      story_history[id] = [from.to_i, Process.clock_gettime(Process::CLOCK_MONOTONIC) + STORY_HISTORY_SECS]
    end
  end

  def self.story_push(id, line, game: true)
    story_mutex.synchronize do
      list = story_lines[id]
      list << line
      story_serial[id] += 1
      keep = story_keep
      list.shift(list.size - keep) if list.size > keep
      # Scrolled back, the view stays on the same lines as new ones arrive.
      story_back[id] = [story_back[id] + 1, list.size - 1].min if story_back[id].positive?
    end
    reader_hear(id, line, game)
    story_changed
  end
end

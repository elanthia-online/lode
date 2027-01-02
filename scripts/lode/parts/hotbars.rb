# The hotbars.

module Lode
  # --- the hotbars ---------------------------------------------------------------
  # Two parts, hidden until shown. Hotbar: attack, two stances of your
  # choice (settings hot-stance-1 and -2), skin, loot and loot the room, then what you know how to do.
  # Magic hotbar: a button for every spell of the profession's circles Lich
  # says you know, with the time left on it, its cooldown, and dimmed when
  # you have too little mana. Each button sends one command, as if typed.
  HOTBAR_START = [300, 96].freeze
  HOTMAGIC_START = [400, 300].freeze
  HOTFAV_START = [300, 96].freeze
  HOT_W = 92 # the narrowest a button gets
  HOT_LOOK = 5 # seconds between looks at which spells are known, while none are (after that: on start and after ;infomon sync)
  HOT_STANCES = %w[offensive advance forward neutral guarded defensive].freeze
  HOT_STANCE_NAMES = HOT_STANCES.to_h { |s| [s, s.capitalize] }.freeze
  # The spell circles a profession's magic bar shows: [circle, heading].
  HOT_CIRCLES = {
    'Bard'     => [[10, 'BARD'], [4, 'MINOR ELEMENTAL']],
    'Cleric'   => [[3, 'CLERIC'], [2, 'MAJOR SPIRIT'], [1, 'MINOR SPIRIT']],
    'Empath'   => [[11, 'EMPATH'], [2, 'MAJOR SPIRIT'], [1, 'MINOR SPIRIT']],
    'Monk'     => [[12, 'MINOR MENTAL'], [1, 'MINOR SPIRIT']],
    'Paladin'  => [[16, 'PALADIN'], [1, 'MINOR SPIRIT']],
    'Ranger'   => [[6, 'RANGER'], [1, 'MINOR SPIRIT']],
    'Rogue'    => [[4, 'MINOR ELEMENTAL'], [1, 'MINOR SPIRIT']],
    'Sorcerer' => [[7, 'SORCERER'], [4, 'MINOR ELEMENTAL'], [1, 'MINOR SPIRIT']],
    'Warrior'  => [[4, 'MINOR ELEMENTAL'], [1, 'MINOR SPIRIT']],
    'Wizard'   => [[9, 'WIZARD'], [5, 'MAJOR ELEMENTAL'], [4, 'MINOR ELEMENTAL']]
  }.freeze
  HOT_FOREVER = 86_400 * 365 # a time left past this is none at all (Lich writes ten years)
  # A button's edge, by what its spell is for.
  HOT_KINDS = { attack: [214, 92, 92], ward: [96, 150, 224], boost: [224, 170, 80], help: [96, 190, 140] }.freeze

  def self.hot_kind(type)
    case type.to_s
    when /\Aattack|\battack\z/ then :attack
    when /offense/ then :boost
    when /defense/ then :ward
    else :help
    end
  end

  def self.hot_h = ((ROW * 2 + 2) * [font_scale, 1.0].max).round

  # The parts' state while they show, nil otherwise (a hidden part costs nothing).
  def self.hotbar_state(l6)
    return nil unless part_read?(l6, 'hotbar')

    @hot_shared = (['hotmagic'] + HOT_SPLITS).any? { |part| part_on_board?(l6, part) }
    @hot_fav_on = part_on_board?(l6, 'hotfav')
    target, corpse = hot_targets
    hot_row_state(target, corpse).merge(order: hot_list('hotbar', :order), hidden: hot_list('hotbar', :hidden) | hot_favs_out('hotbar'), keys: hot_key_names,
                                        moving: hot_moving('hotbar'), look: hot_look('hotbar'), moves: safely('techniques', []) { hot_move_groups(target&.id) })
  end

  # What the hotbar's usual row is drawn from.
  def self.hot_row_state(target, corpse)
    { target: target&.name, corpse: corpse&.name, stances: [1, 2].map { |i| hot_stance(i) }, stance: Char.stance.to_s.downcase, own: hot_own('hotbar'),
      essence: safely('shadow essence', nil) { shadow_essence } }
  end

  def self.hot_stance(index)
    saved = settings["hot-stance-#{index}"].to_s
    HOT_STANCES.include?(saved) ? saved : %w[offensive defensive][index - 1]
  end

  # The live target, and the dead creature SKIN and LOOT are for: the one
  # you had targeted last (the game drops a target, or moves on, as it dies).
  def self.hot_targets
    npcs = Array(GameObj.npcs)
    id = XMLData.current_target_id.to_s
    @hot_seen ||= []
    if !id.empty? && @hot_seen.last != id
      @hot_seen.delete(id)
      @hot_seen << id
      @hot_seen.shift while @hot_seen.size > 20
    end
    dead = npcs.select { |o| o.status.to_s.match?(/\bdead\b/) }
    corpse = dead.max_by { |o| @hot_seen.index(o.id.to_s) || -1 }
    [npcs.find { |o| o.id.to_s == id && !dead.include?(o) }, corpse]
  end

  # The magic bar: [{ title:, spells: [...] }] by circle, or why there is none.
  # part: the magic bar itself, or one of HOT_SPLITS, which shows one circle and takes it off the magic bar.
  def self.hotmagic_state(l6, part = 'hotmagic')
    return nil unless part_read?(l6, part)

    @hot_shared = true
    @hot_fav_on = part_on_board?(l6, 'hotfav')
    prof = Stats.prof.to_s
    circles = HOT_CIRCLES[prof]
    return { none: 'Your profession has no circle for this bar' } if part != 'hotmagic' && !hot_split_circle(part)

    own = hot_own('hotmagic')
    if !circles && hot_added(own).empty?
      return { none: prof.empty? ? 'Waiting for your profession' : "No magic bar for a #{prof} yet. Right-click to add buttons of your own" }
    end

    known = circles ? hot_known(circles) : []
    groups = hot_magic_groups_held(known, own)
    out = hot_splits_on(l6)
    look = { own: hot_own('hotbar').merge(own), keys: hot_key_names, moving: hot_moving('hotmagic'), look: hot_look('hotmagic') }
    if part != 'hotmagic'
      mine = groups.select { |g| out[g[:id]] == part }
      return look.merge(groups: mine) unless mine.empty?

      return { none: 'Nothing to show just now. Right-click, Show, to change that' }
    end
    return { none: 'Its circles are on bars of their own' } if !groups.empty? && groups.all? { |g| out.key?(g[:id]) }

    groups = groups.reject { |g| out.key?(g[:id]) }
    if groups.empty?
      return { none: 'Lich knows no spells for you yet' } if known.empty?

      gone = hot_groups('hotmagic').flatten - hot_list('hotmagic', :hidden) - hot_list('hotbar', :hidden)
      return { none: gone.empty? ? HOT_EMPTY : 'Nothing to show just now. Right-click, Show, to change that' }
    end

    look.merge(groups: groups)
  end

  # The circle a bar of its own shows: your profession's second, and its third.
  def self.hot_split_circle(part)
    circle = (HOT_CIRCLES[Stats.prof.to_s] || [])[HOT_SPLITS.index(part).to_i + 1]
    circle && circle[0].to_s
  end

  # The circles off the magic bar just now: { circle => the part that shows it }.
  def self.hot_splits_on(l6)
    HOT_SPLITS.select { |part| part_on_board?(l6, part) }.filter_map { |part| (id = hot_split_circle(part)) && [id, part] }.to_h
  end

  # After Infomon's sync the spells known are read again.
  module InfomonSync
    def sync(*args, **kw, &blk)
      super
    ensure
      ::Lode.instance_variable_set(:@hot_known, nil) if defined?(::Lode)
    end
  end

  def self.hot_watch_sync
    return unless defined?(Lich::Gemstone::Infomon) && Lich::Gemstone::Infomon.respond_to?(:sync)

    sc = Lich::Gemstone::Infomon.singleton_class
    sc.prepend(InfomonSync) unless sc.ancestors.include?(InfomonSync)
  end

  # A spell newer than Lich's own list, shown until the list has it.
  HotUnlisted = Struct.new(:num, :name, :type, :mana_cost, :circle) do
    def known? = defined?(Lich::Gemstone::Spells) && [Lich::Gemstone::Spells.public_send(circle).to_i, XMLData.level.to_i].min >= num % 100
  end
  # A mana cost of 0 is one not known: the button then says none, and is never dimmed for it.
  HOT_UNLISTED = [[550, 'Time Stop', 'utility', 0, :majorelemental], [750, 'Summon Horde', 'utility', 50, :sorcerer], [1140, 'Solace', 'healing', 40, :empath]]
                 .to_h { |row| [row[0], HotUnlisted.new(*row)] }.freeze
  # What a spell's button sends where INCANT will not do: Time Stop has a command
  # of its own (it works in roundtime and stunned), and Solace needs a player's name.
  HOT_SPELL_SENDS = { 550 => 'stop time', 1140 => 'prepare 1140' }.freeze
  def self.hot_spell_sends(num) = HOT_SPELL_SENDS[num.to_i] || "incant #{num}"

  def self.hot_spell_press(num)
    do_client(+hot_spell_sends(num))
    return unless num.to_i == 1140

    prompt_set('cast ') if prompt_text.empty?
    msg 'Solace: CAST and the name of a player.'
  end

  # Spells the game has renamed: number => [the name Lich still has, the name now].
  HOT_RENAMED = { 707 => ['Eye Spy', 'Minor Summoning'], 725 => ['Minor Summoning', 'Major Summoning'],
                  730 => ['Animate Dead', 'Glimpse of Misfortune'] }.freeze
  def self.hot_spell_name(spell)
    was, now = HOT_RENAMED[spell.num.to_i]
    was && spell.name.to_s == was ? now : spell.name.to_s
  end

  # The spells known, by circle (the cost of one is a formula, so it is kept).
  def self.hot_known(circles)
    now = l6_now
    # Read once, then again only after ;infomon sync (or while none are known yet).
    return @hot_known if @hot_known && (!@hot_known.empty? || now - @hot_looked < HOT_LOOK)

    hot_watch_sync
    @hot_looked = now
    listed = Spell.list
    by = (listed + HOT_UNLISTED.values.reject { |n| listed.any? { |s| s.num.to_i == n.num } }).group_by { |s| s.num.to_i / 100 }
    # your profession's circles first, then any other circle you know a spell in (from an item, a guild, ...)
    all = circles + HOT_CIRCLE_NAMES.reject { |c, _| circles.any? { |mine, _| mine == c } }.to_a
    @hot_known = all.filter_map do |circle, title|
      list = Array(by[circle]).select { |s| s.num.to_i % 100 <= 50 && s.type && s.known? }.sort_by(&:num).uniq(&:num)
      next if list.empty?

      [title, list.map { |s| { num: s.num, name: hot_spell_name(s), kind: hot_kind(s.type), type: s.type.to_s, cost: safely('spell cost', 0) { s.mana_cost.to_i } } }]
    end
    @hot_known
  end

  # What is running: { active: {number or name => ends}, cooling: {...} }, from the game's own lists.
  def self.hot_times
    now = Time.now.to_f
    live = ->(list) { list.to_h.select { |_, ends| ends.to_f > now } }
    { active: live.(Effects::Spells).merge(live.(Effects::Buffs)), cooling: live.(Effects::Cooldowns), now: now }
  end

  HOT_READY_FOR = 4 # seconds a button flashes once its cooldown ends

  # Whether the button is lit by its flash just now (on and off twice a second).
  # The game clears its cooldown list for a moment each time it sends it, so one
  # that ends early counts only when it stays gone.
  def self.hot_ready_flash?(key, ends, now)
    @hot_cools ||= {}
    if ends
      @hot_cools[key] = { ends: ends.to_f, seen: now } if ends.to_f - now < HOT_FOREVER
      return false
    end
    c = @hot_cools[key] or return false
    stale = now - c[:seen] > 5 # its bar was hidden or folded meanwhile
    c[:seen] = now
    if stale || (c[:ready] && now - c[:ready] >= HOT_READY_FOR)
      @hot_cools.delete(key)
      return false
    end
    unless c[:ready]
      c[:gone] ||= now
      return false unless c[:ends] - now <= 1 || now - c[:gone] >= 1.5

      c[:ready] = now
      region = key.is_a?(Integer) ? "hot_s_#{key}" : key.to_s
      alert('ready') unless HOT_BARS.any? { |bar| hot_list(bar, :hidden).include?(region) } # removed from its bar
    end
    settings['hot-ready-flash'] != false && ((now - c[:ready]) * 2).floor.even?
  end

  # Over a drawn button: its flash, and its key in the corner.
  def self.hot_marks(l, bar, b, key, x, y, w)
    h = hot_tall(bar)
    if b[:flash]
      l << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: h, color: rgb(96, 220, 140, 0.3) }
      l << { kind: :rectangle, mode: :stroke, x: x + 1, y: y + 1, w: w - 2, h: h - 2, line_width: 2, color: rgb(96, 220, 140) }
    end
    return unless key

    text = key.gsub('Ctrl+', 'C+').gsub('Alt+', 'A+').gsub('Shift+', 'S+')
    kw = [text_w(text, CAP_SIZE, strong: true).ceil + 5, w].min
    kh = hot_cap_h
    kx, ky = text_window?(bar) ? [x + w - kw - 1, y + h - kh - 1] : [x, y]
    l << { kind: :rectangle, mode: :fill, x: kx, y: ky, w: kw, h: kh, color: rgb(20, 23, 30, 0.85), under: true }
    label(l, kx + 2, ky, kw - 2, kh, clip_w(text, kw - 2, CAP_SIZE, strong: true), GOLD, size: CAP_SIZE, strong: true)
  end

  def self.hot_spell(spell, times, mana)
    on = times[:active][spell[:num]] || times[:active][spell[:name]]
    cool = times[:cooling][spell[:num]] || times[:cooling][spell[:name]]
    out = spell.merge(on: on ? true : false, cooling: cool ? true : false, poor: spell[:cost] > mana)
    out[:flash] = true if hot_ready_flash?(spell[:num], cool, times[:now])
    ends = cool || on
    return out.merge(long: on ? true : false) unless ends && ends.to_f - times[:now] < HOT_FOREVER

    left = ends.to_f - times[:now]
    # Roughly, so the page is not drawn again for every minute of it.
    out.merge!(long: true, left: left > 3600 ? "about #{(left / 3600).round}h" : "under #{(left / 600).ceil * 10}m") if !cool && left > HOT_SOON
    if fx_clock?
      # The same end every time it is read, so the page is drawn once and the browser counts.
      end_ms = (ends.to_f * 1000).round
      @hot_ends ||= {}
      key = [spell[:num], cool ? :cool : :on]
      held = @hot_ends[key]
      @hot_ends[key] = end_ms unless held && (held - end_ms).abs < 2000
      out.merge(end_ms: @hot_ends[key])
    else
      out.merge(time: effect_time(ends.to_f - times[:now]))
    end
  end

  # One button: a colored edge, its name over a second line, a time at the right.
  def self.hot_button(l, x, y, w, key, top, under, tip, edge: nil, lit: false, dim: false, cooling: false, time: nil, end_ms: nil)
    h = hot_h
    line = (h - 2) / 2
    fill = if lit then rgb(62, 54, 26) else rgb(0, 0, 0, cooling ? 0.6 : 0.35) end
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: h, color: fill }
    l << { kind: :rectangle, mode: :stroke, x: x + 0.5, y: y + 0.5, w: w - 1, h: h - 1, line_width: 1, color: lit ? GOLD : EDGE_DIM }
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: 3, h: h, color: rgb(*(edge || [150, 158, 172]), dim || cooling ? 0.4 : 1.0) }
    tw = text_w('00m', BODY_SIZE).ceil + 4
    timed = (time || end_ms) && w - 10 - tw >= 8
    tw = 0 unless timed
    faint = rgb(150, 158, 172, 0.55)
    label(l, x + 7, y + 1, w - 10 - tw, line, clip_w(top, w - 10 - tw, BODY_SIZE, strong: true), dim || cooling ? faint : VALUE, size: BODY_SIZE, strong: true)
    if timed
      label(l, x + w - tw - 3, y + 1, tw, line, end_ms ? ' ' : time, cooling ? rgb(240, 150, 90) : GOLD, align: :end, size: BODY_SIZE)
      l.last[:countdown] = { end: end_ms, format: 'compact' } if end_ms
    end
    label(l, x + 7, y + 1 + line, w - 10, line, clip_w(under, w - 10, CAP_SIZE), dim || cooling ? faint : CAPTION, size: CAP_SIZE)
    l.last[:under] = true
    l << { kind: :region, key: key, x1: x, y1: y, x2: x + w, y2: y + h, label: clip(hot_spoken(top, tip), 120), activates: true }
  end

  # A button's tip, with the word drawn on it in front unless the tip has it.
  def self.hot_spoken(word, tip) = tip.to_s.downcase.include?(word.to_s.downcase) ? tip : spoken_tip(word, tip)

  # Where the nth button goes: [x, y, width], as many across as fit.
  def self.hot_slot(index, w, top, bar = nil, count = nil)
    least = (HOT_W * [font_scale, 1.0].max).round
    cols = [(w - 8) / (least + 4), 1].max
    cw = (w - 8) / cols
    c, r = hot_cell(bar, index, cols, count)
    [4 + cw * c, top + (hot_h + 4) * r, cw - 4]
  end

  # The nth of count buttons' [column, row] in cols columns: row by row, or
  # down each column when the bar fills top to bottom (as few rows as hold them all).
  def self.hot_cell(bar, index, cols, count)
    return [index % cols, index / cols] unless count && bar && fill_down?(bar)

    rows = (count + cols - 1) / cols
    [index / rows, index % rows]
  end
end

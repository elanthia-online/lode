# Vitals bars, treasure, kill tracker and the message feeds.

module Lode
  # --- design 3 (L3) ---------------------------------------------------------
  # The doll with nine bars beside it, then buffs, debuffs, hands and what is
  # at your feet; room, players, killtracker and the room's treasure; hazards
  # over creatures. Large puts the room column first, the doll in the middle.

  L3_BAR_X = 96
  L3_BAR_W = 98
  KILLTRACKER_H = TITLE_H + 2 + ROW * 3
  GEMS_H = TITLE_H + 2 + 28 # the title and a row of 24-pixel pictures

  def self.feet_h(rows) = row_px * rows
  def self.treasure_h(rows) = title_px + 1 + row_px * rows
  HANDS_BARE_H = 2 + ROW * 6 # the hand rows without their title
  def self.l3_vital_h(o) = 172 + effects_h(o[:buffs]) + effects_h(o[:debuffs], 'debuffs') + HANDS_BARE_H + feet_h(o[:feet])
  L3_WIDE = LARGE.merge(debuffs: 1, feet: 3, treasure: 4).freeze
  L4_TREASURE = 4
  L4_PLAYER_H = ROW
  L4_PLAYER_ROWS = 4 # 24 players; the feeds take the rest
  L4_FEED_LINES = 6 # speech and thoughts; announcements get what is left
  L4_TOP_H = 4 + ROOM_BAND_H
  L4_HAZARD_ROWS = 2 # two to a row
  FEED_LINE_H = ROW
  def self.l3_wide_h = l3_vital_h(L3_WIDE)

  # Draws the block with text at k times its size instead of the A- / A+ factor.
  def self.with_font(k)
    old = Thread.current[:lode_font]
    Thread.current[:lode_font] = k
    yield
  ensure
    Thread.current[:lode_font] = old
  end

  # 163000 => "163k", 13421 => "13.4k".
  def self.k(n)
    n = n.to_i
    return n.to_s if n < 1000

    format('%.1f', n / 1000.0).delete_suffix('.0') + 'k'
  end

  # Clickable item rows (get #id): what is at your feet or on the ground.
  # Fills cols columns across w, row by row.
  def self.item_rows(l, _src, list, top, rows, key, none, w: SUITE_W, cols: 1, scroll: nil, scroll_id: nil)
    cells = rows * cols
    cw = (w - 8) / cols
    if scroll
      total = (list.size + cols - 1) / cols
      first = list_clamp(scroll_id, scroll, total - rows)
      shown = list[first * cols, cells] || []
      list_bar(l, w - 3, top, rows * row_px, first, rows, total)
    else
      shown = list.size > cells ? list.first(cells - 1) : list
    end
    shown.each_with_index do |it, i|
      x = 4 + cw * (i % cols)
      y = top + row_px * (i / cols)
      label(l, x + 2, y, cw - 4, row_px, clip_w(it[:name], cw - 6, BODY_SIZE), VALUE, size: BODY_SIZE)
      l << { kind: :region, key: "#{key}_#{it[:id]}", x1: x, y1: y, x2: x + cw - 2, y2: y + row_px, label: "get #{it[:full] || it[:name]}",
             activates: true }
    end
    if list.size > cells && !scroll
      label(l, 4 + cw * (cols - 1) + 2, top + row_px * (rows - 1), cw - 4, row_px, "+#{list.size - cells + 1} more", CAPTION,
            size: BODY_SIZE)
    end
    label(l, 4, top, w - 8, row_px, none, CAPTION, size: BODY_SIZE) if list.empty?
  end

  # A list's scroll bar at x, h tall from y: the thumb is the shown rows'
  # share of all of them. Nothing when they all fit.
  def self.list_bar(l, x, y, h, first, rows, total)
    return unless total > rows

    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: 2, h: h, color: track }
    thumb = [(h * rows.to_f / total).round, 6].max
    ty = y + ((h - thumb) * first.to_f / (total - rows)).round
    l << { kind: :rectangle, mode: :fill, x: x, y: ty, w: 2, h: thumb, color: rgb(150, 158, 172, 0.7) }
  end

  # The largest first row each list may take, as its last drawing found.
  def self.list_max = (@list_max ||= {})

  # Where a list's items go in cols columns, rows of them in view: row by row
  # (across), or down each column in turn (down: a column is as long as the
  # view, or longer when the list is). The wheel (scroll, kept as scroll_id)
  # moves a row at a time; without it, a list too long leaves its last place
  # for "+N more".
  # @return [Array] [[item, its index in list, column, row in view], ...], the first row in view, the rows in all
  def self.grid_place(list, cols, rows, down, scroll_id: nil, scroll: nil)
    cols = [cols, 1].max
    rows = [rows, 1].max
    list = list.first(rows * cols - 1) if !scroll && list.size > rows * cols
    total = down ? [rows, (list.size + cols - 1) / cols].max : (list.size + cols - 1) / cols
    first = scroll ? list_clamp(scroll_id, scroll, total - rows) : 0
    placed = []
    (first...[first + rows, total].min).each do |r|
      cols.times do |c|
        i = down ? c * total + r : r * cols + c
        placed << [list[i], i, c, r - first] if i < list.size
      end
    end
    [placed, first, total]
  end

  # The row a list starts at, kept in 0..max, and max kept for list_scroll.
  def self.list_clamp(id, top, max)
    max = [max.to_i, 0].max
    list_max[id] = max if id
    top.to_i.clamp(0, max)
  end

  # Killtracker's week as gemstone progress: searches, the weekly and monthly
  # gemstones with their resets, codex pages and dust. Gold once a goal is met.
  # Each cell's picture (MSG_DIR), before its name.
  GEM_PICS = { 'SEARCHES' => 'searches', 'SINCE GEM' => 'since_gem', 'WEEKLY' => 'weekly', 'MONTHLY' => 'monthly',
               'CODEX' => 'codex', 'DUST' => 'dust' }.freeze
  GEM_CELL_MAX = 190 # the widest a gemstones cell is drawn, at 100% text

  def self.killtracker_layers(l, src, s, y0, w: SUITE_W, cols: 2, h: nil)
    in_window('gems') { gem_cells(l, src, s, y0, w, cols, h) }
  end

  # GEMSTONES' cell pictures: their size, nil while it shows text or without the art.
  def self.gem_px(src = art) = src && src[:msg] && !text_window?('gems') ? window_px('gems') : nil

  # A GEMSTONES row: tall enough for its pictures, at least a text row.
  def self.gem_row(src = art, h = nil)
    rh = (px = gem_px(src)) ? [row_px, px + 4].max : row_px
    h ? [[rh, h - title_px - 2].min, row_px].max : rh
  end

  def self.gem_cells(l, src, s, y0, w, cols, h)
    kt = (s[:treasure] || {})[:killtracker]
    section(l, y0, 'GEMSTONES', w: w)
    unless kt
      label(l, 4, y0 + title_px, w - 8, row_px, clip_w('Start killtracker to see gem searches here', w - 8, BODY_SIZE), CAPTION,
            size: BODY_SIZE)
      return
    end
    cells = [
      ['SEARCHES', commas(kt[:searches]), nil, false, "Ascension searches this week: #{kt[:searches]}"],
      ['SINCE GEM', commas(kt[:since_gem]), nil, false, "Searches since your last gemstone: #{kt[:since_gem]}"],
      ['WEEKLY', "#{kt[:week_gem]}/1", kt[:week_reset], kt[:week_gem] >= 1,
       "Weekly gemstone: #{kt[:week_gem]}/1, resets in #{kt[:week_reset]}"],
      ['MONTHLY', "#{kt[:month_gem]}/3", kt[:month_reset], kt[:month_gem] >= 3,
       "Monthly gemstones: #{kt[:month_gem]}/3, resets in #{kt[:month_reset]}"],
      ['CODEX', "#{kt[:codex]}/#{kt[:codex_cap]}", nil, kt[:codex] >= kt[:codex_cap],
       "Codex this week: #{kt[:codex]}/#{kt[:codex_cap]}"],
      ['DUST', commas(kt[:dust]), nil, false,
       "Dust this week: #{kt[:dust]}; #{kt[:since_dust]} searches since the last"]
    ]
    # Three across: weekly, codex, dust over monthly, searches, since gem.
    # Six across (L6, one row): the gemstones first, the searches last.
    order = case cols
            when 3 then [2, 4, 5, 3, 0, 1]
            when 6 then [2, 3, 4, 5, 0, 1]
            else (0...cells.size).to_a
            end
    cw = (w - 8) / cols
    # A wide cell keeps its count near its name (GEM_CELL_MAX), not at the
    # far edge against the next cell's name.
    cc = [cw, (GEM_CELL_MAX * font_scale).round].min
    order.map { |k| [cells[k], k] }.each_with_index do |((name, value, reset, done, tip), k), i|
      x = 4 + cw * (i % cols)
      rh = gem_row(src, h)
      top = y0 + title_px + rh * (i / cols)
      y = top + ((rh - row_px) / 2) # the text in the row's middle
      sz = gem_px(src) && [gem_px(src), rh - 4].min
      pic = sz && GEM_PICS[name]
      l << msg_image(src, pic, x, top + ((rh - sz) / 2), sz) if pic
      pw = pic ? msg_w(pic, sz) + 3 : 0
      label(l, x + pw, y, cc - pw, row_px, name, CAPTION, size: CAP_SIZE, strong: true)
      vw = (text_w(value, BODY_SIZE) + 2).ceil
      name_end = pw + text_w(name, CAP_SIZE, strong: true)
      rw = reset ? (text_w(reset, BODY_SIZE) + 2).ceil : 0
      fits = reset && cc - 4 - vw - 6 - rw >= name_end + 4
      label(l, x + cc - 4 - vw - 6 - rw, y, rw, row_px, reset.to_s, CAPTION, align: :end, size: BODY_SIZE) if fits
      label(l, x + cc - 4 - vw, y, vw, row_px, value, done ? GOLD : VALUE, align: :end, size: BODY_SIZE)
      l << { kind: :region, key: "kt_#{k}", x1: x, y1: top, x2: x + cc - 2, y2: top + rh, label: tip }
    end
  end

  # With NAME / NOUN beside the title, as creatures have: nouns only shows
  # each item's noun, its full name still in the tooltip.
  def self.treasure_layers(l, src, s, y0, rows, w: SUITE_W, cols: 1, scroll: nil)
    t = s[:treasure] || {}
    list = t[:loot] || []
    title = "TREASURE #{list.size}"
    section(l, y0, title, w: w)
    noun = t[:names] == 'noun'
    cx = no_titles? ? 4 : [50, (8 + text_w(title, CAP_SIZE, strong: true)).ceil].max
    if cx + chip_width('NOUN') <= w - 4
      chip(l, src, cx, y0, chip_width('NOUN'), noun ? 'NOUN' : 'NAME', noun, key: 'tw_names',
                                                                             tip: noun ? 'Showing nouns only; click for full names' : 'Showing full names; click for nouns only', state: '')
    end
    list = list.map { |it| it[:noun] ? it.merge(name: it[:noun], full: it[:name]) : it } if noun
    item_rows(l, src, list, y0 + title_px, rows, 'get', 'No treasure here', w: w, cols: cols, scroll: scroll, scroll_id: 'treasure')
  end

  # What the model holds for each bar.
  VITAL_MODEL = { health: %i[health], mana: %i[mana], stamina: %i[stamina], spirit: %i[spirit], stance: %i[stance_value stance_text],
                  burden: %i[enc_value enc_text], mind: %i[mind_value mind_text fxp] }.freeze

  # The bars nobody sees now: off in the BARS part, or that part hidden, and off among BATTLE's
  # own, or no bars there. (The simple page reads the bars out on terms of its own, and a layout
  # being arranged is left alone: nothing is idle then.)
  # @return [Array<Symbol>]
  def self.vitals_idle(l6)
    return [] if simple? || @l6_arrange

    idle = VITAL_MODEL.keys
    idle &= bars_off if part_shown?(l6, 'bars')
    idle &= BATTLE_BAR_SHOWS.filter_map { |what, (key, _)| what.to_sym if settings[key] == false } if part_shown?(l6, 'battle') && settings['battle-bars'] == true
    idle
  end

  # Your vitals for the model: each one only while a bar shows it. One that no bar shows is
  # nil, so the page is not drawn again every time it changes.
  def self.vitals_state(l6)
    idle = vitals_idle(l6)
    read = {
      health: -> { [Char.health, Char.max_health] }, mana: -> { [Char.mana, Char.max_mana] },
      stamina: -> { [Char.stamina, Char.max_stamina] }, spirit: -> { [Char.spirit, Char.max_spirit] },
      stance_value: -> { XMLData.stance_value.to_i }, stance_text: -> { XMLData.stance_text.to_s },
      enc_value: -> { XMLData.encumbrance_value.to_i }, enc_text: -> { XMLData.encumbrance_text.to_s },
      mind_value: -> { XMLData.mind_value.to_i },
      mind_text: -> { settings['display-fxp'] ? "#{XMLData.mind_text} (#{Experience.fxp_current}/#{Experience.fxp_max})" : XMLData.mind_text.to_s },
      fxp: -> { [Experience.fxp_current.to_i, Experience.fxp_max.to_i] rescue nil }
    }
    VITAL_MODEL.each_with_object({}) { |(bar, keys), now| keys.each { |key| now[key] = idle.include?(bar) ? nil : read.fetch(key).call } }
  end

  # The bars vital_bars draws, as [kind, gradient, name, fraction, value,
  # tip], and the one text size they share. With art (src) the names are in
  # the tips, so only the values share the size.
  # @return [Array(Array<Array>, Float)]
  BAR_TEXT_MAX = 1.25 # the largest text a bar holds, top to bottom
  def self.vital_bar_rows(m, src = nil)
    rows = VITALS.map do |key, name|
      cur, max = m[key]
      [:pill, key, name, max.to_i.positive? ? cur.to_f / max : 0, "#{cur}/#{max}", nil]
    end
    rows << [:pill, :stance, 'STANCE', m[:stance_value].to_f / 100, m[:stance_text], nil]
    rows << [:pill, :burden, 'ENC', m[:enc_value].to_f / 100, m[:enc_text], "Encumbrance: #{m[:enc_text]}"]
    cur, max = m[:fxp]
    rows << if max.to_i.positive?
              [:pill, :mind, 'MIND', cur.to_f / max, "#{commas(cur)}/#{commas(max)}", "Mind: #{m[:mind_text]}"]
            else
              [:pill, :mind, 'MIND', m[:mind_value].to_f / 100, "#{m[:mind_value].to_i}%", "Mind: #{m[:mind_text]}"]
            end
    off = m[:bars_off] || []
    rows.reject! { |r| off.include?(r[1]) }
    if m[:resources]
      weekly, total = m[:resources]
      type = m[:resource_type].to_s.strip.upcase
      rows << [:slim, :mana, 'WEEKLY', weekly.to_f / 50_000, "#{k(weekly)}/50k", "Resource this week: #{commas(weekly)}/50,000"] unless off.include?(:weekly)
      unless off.include?(:total)
        rows << [:slim, :mana, type.empty? ? 'TOTAL' : type[0, 9], total.to_f / 200_000, "#{k(total)}/200k",
                 "#{type.empty? ? 'Resource' : m[:resource_type]} total: #{commas(total)}/200,000"]
      end
    end
    if src && bar_art?(src)
      rows.each { |r| r[5] ||= "#{r[2].capitalize}: #{r[4]}" } # the art shows no names
      return [rows, bar_value_scale(rows)]
    end

    # One text size for every bar: as large as A- / A+ asks while each name
    # and value fits; the resource bars drop their fixed maximum first.
    room = L3_BAR_W - 16
    plain = ->(name, value) { (text_w(name, CAP_SIZE, strong: true) + text_w(value, BODY_SIZE)) / font_scale }
    rows = rows.map do |r|
      r[0] == :slim && plain.(r[2], r[4]) * font_scale > room ? r.dup.tap { |x| x[4] = x[4].split('/').first } : r
    end
    k = rows.map { |r| room / plain.(r[2], r[4]) }.push(font_scale, BAR_TEXT_MAX).min.floor(3)
    [rows, k]
  end

  # The feeds on L4's left canvas, top to bottom: [kind, top, height, title, empty text].
  def self.l4_feed_boxes
    top = L4_TOP_H + title_px + 2 + L4_PLAYER_ROWS * l4_player_h
    h = title_px + 1 + row_px * L4_FEED_LINES
    [[:speech, top, h, 'SPEECH', 'Nothing said yet'], [:thoughts, top + h, h, 'THOUGHTS', 'No thoughts heard yet'],
     [:announcements, top + 2 * h, l3_wide_h - top - 2 * h, 'ANNOUNCEMENTS', 'No announcements yet']]
  end

  # A feed's [title, empty text], by its module's id; nil for another module.
  def self.feed_words(id)
    _, name = ESP_CHANNELS[id.to_s]
    return [name.upcase, "Nothing heard on #{name} yet"] if name

    l4_feed_boxes.find { |kind, *| kind.to_s == id.to_s }&.last(2)
  end

  # One feed: lines ending back messages before the newest (0 = the newest at
  # the bottom), wrapped to the full width. A leading emoji (emessaging's
  # channel icon) gets a slot of its own, so a wrapped line lines up with the
  # text above it. The mouse wheel scrolls back through the session; a bar on
  # the right shows where, and NEWER jumps to the latest.
  # The picture a feed line starts with (pictures/feed; msg1/line in data/lode for grayscale), and the line without
  # its tag: a death, an announcement, a thought channel. None while statuses show as text
  # or without the art: the line keeps its tag.
  MSG_DIR = 'msg1'

  # How much wider than tall each picture is (those not named: square).
  MSG_ASPECT = { 'announcement' => 1.4, 'dust' => 1.21, 'help' => 1.08, 'invoker' => 1.13, 'merchant' => 1.09, 'monthly' => 1.5, 'realm' => 1.19 }.freeze
  def self.msg_w(name, h) = (h * MSG_ASPECT.fetch(name, 1.0)).round

  # A picture's image layer: full color, or white in grayscale.
  def self.msg_image(src, name, x, y, sz)
    l = { kind: :image, x: x, y: y, w: msg_w(name, sz), h: sz }
    mono? ? l.merge(src: "#{src[:prefix]}#{MSG_DIR}/line/#{name}.png", tint: MONO_INK) : l.merge(src: "#{src[:pics]}feed/#{name}.png")
  end
  MSG_CHANNELS = { 'merchant' => 'merchant', 'general' => 'general', 'help' => 'help', 'wyrmwatch' => 'wyrmwatch',
                   'onslaughts' => 'onslaught', 'realm' => 'realm', 'invoker' => 'invoker' }.freeze
  # What each feed picture stands for, shown when the mouse is over it.
  MSG_TIPS = {
    'general'      => 'General: the ESP channel for everyday talk with everyone',
    'help'         => 'Help: the ESP channel for questions; other players and volunteer helpers answer',
    'merchant'     => 'Merchant: the ESP channel for buying, selling and offering services',
    'wyrmwatch'    => "Wyrmwatch: the players' ESP channel for wyrm hunts (ESP TUNE Wyrmwatch)",
    'onslaught'    => 'Onslaughts: the ESP channel for Onslaught events',
    'realm'        => 'Realm: news the game sends to the whole land, such as where the Invoker is going',
    'invoker'      => 'Invoker: where and when the Invoker is offering spells',
    'announcement' => 'Announcement: a notice the game sends to everyone',
    'death'        => 'Death: an adventurer has fallen',
    'thoughts'     => "Thoughts: someone's thoughts you heard, or an ESP channel with no picture of its own"
  }.freeze

  def self.msg_tip(pic, text)
    return MSG_TIPS[pic] unless pic == 'thoughts' && (m = text.to_s.match(/\A\[([A-Za-z]+)\]/))

    "#{m[1]}: an ESP channel (ESP TUNE #{m[1]} to follow it)"
  end

  def self.msg_pic(line, src)
    t = line.to_s
    return [nil, t] if text_mode? || !src[:msg]

    return ['death', t.sub(/\s*\[RIP\]\s*/, ' ').strip] if t.include?('[RIP]')
    return ['announcement', t.sub(/\A\s*\[Announcement\]\s*/, '')] if t.match?(/\A\s*\[Announcement\]/)
    if (m = t.match(/\A\s*\[([A-Za-z]+)\]\s*/))
      return [MSG_CHANNELS[m[1].downcase] || 'thoughts', t.sub(m[0], MSG_CHANNELS[m[1].downcase] ? '' : "[#{m[1]}] ")]
    end
    return ['thoughts', t] if t.match?(/\AYou hear the (?:faint )?thoughts of/)

    [nil, t]
  end

  # Each wrapped part's characters' styles ([fg, bg, bold, italic,
  # underline]), found in the painted line in order: the picture's channel
  # tag, a leading emoji and the spaces at the wraps are left out of the
  # parts, never moved. nil when the runs are not the line's. +line+ is the
  # text the parts were wrapped from: the search starts where it starts, or
  # a name's first letters would be found in the tag ("[Merchant] Mara").
  def self.feed_part_styles(runs, raw, parts, line = nil)
    per = runs.flat_map { |r| [r[1..].freeze] * r[0].length }
    return unless per.size == raw.length

    j = line && raw.end_with?(line) ? raw.length - line.length : 0
    parts.map do |part|
      part.each_char.map do |c|
        j += 1 while j < raw.length && raw[j] != c
        (j < raw.length ? per[j] : nil).tap { j += 1 }
      end
    end
  end

  # One row of feed text: one label when it is all one style, else a label
  # for each run, side by side as the feed's font measures them.
  def self.feed_text(l, x, y, room, text, styles)
    st = styles&.first
    if !styles || (styles.uniq.size <= 1 && !st&.at(1) && !st&.at(4)) # one colour, no background or underline: one label
      label(l, x, y, room, row_px, text, story_rgb(st&.first) || VALUE, size: BODY_SIZE, strong: st&.at(2) ? true : false)
      l.last[:font_style] = :italic if st&.at(3)
      return
    end

    right = x + room
    text.each_char.zip(styles).chunk_while { |a, b| a[1] == b[1] }.each do |group|
      piece = group.map(&:first).join
      fg, bg, bold, ital, under = group[0][1]
      wide = text_w(piece, BODY_SIZE, strong: bold)
      room_left = right - x
      break if room_left <= 0

      color = story_rgb(fg) || VALUE
      (c = story_rgb(bg)) && l << { kind: :rectangle, mode: :fill, x: x.floor, y: y, w: [wide.ceil, room_left.floor].min, h: row_px, color: c }
      unless piece.strip.empty?
        label(l, x.round, y, [wide.ceil + 2, room_left.floor].min, row_px, piece, color, size: BODY_SIZE, strong: bold ? true : false)
        l.last[:font_style] = :italic if ital
        if under
          l << { kind: :rectangle, mode: :fill, x: x.floor, y: y + row_px - 2, w: [text_w(piece.rstrip, BODY_SIZE, strong: bold).ceil, room_left.floor].min,
                 h: 1, color: color }
        end
      end
      x += wide
    end
  end

  def self.feed_layers(l, src, y0, w, h, title, feed, none, kind = :feed)
    feed = { lines: feed || [], back: 0, total: (feed || []).size } unless feed.is_a?(Hash)
    lines = feed[:lines] || []
    back = feed[:back].to_i
    total = feed[:total].to_i
    section(l, y0, title, w: w)
    room = (h - title_px - 1) / row_px
    return if room < 1 # a part sized below one line at this text size: its title only

    slot = 4 + (BODY_SIZE * 1.45 * font_scale).ceil
    text_w_max = w - 12 # the scroll bar keeps the last 6 pixels
    times = feed[:times] || [] # when each line came, for a feed that shows it
    time_w = text_w('12:00 PM', BODY_SIZE).ceil + 6
    rows = []
    lines.each_with_index.reverse_each do |entry, li|
      painted = entry.is_a?(Hash) ? entry : nil # coloured by the presets and highlights (feed_painted)
      raw = painted ? painted[:text].to_s : entry.to_s
      pic, line = msg_pic(raw, src)
      mark = pic ? [:pic, pic] : line.to_s[LEAD_EMOJI, 1]
      x = pic ? 4 + msg_w(pic, row_px) + 3 : (mark ? slot : 4) # the text after the picture, however wide
      # The time has a column of its own, or its own row where the text would have too little left.
      time = times[li] && Time.at(times[li]).strftime('%-I:%M %p')
      over = time && text_w_max - x - time_w < 2 * time_w
      tx = x
      x += time_w if time && !over
      parts = wrap_w(mark && !pic ? line.sub(LEAD_EMOJI, '') : line, text_w_max - x, BODY_SIZE)
      styles = painted && feed_part_styles(painted[:runs], raw, parts, line.to_s)
      own = parts.each_with_index.map { |part, i| [i.zero? && !over ? mark : nil, x, part, styles&.at(i), painted && painted[:bg], line, i.zero? && !over ? time : nil, tx] }
      own.unshift([mark, x, '', nil, painted && painted[:bg], line, time, tx]) if over
      rows = own + rows
      break if rows.size >= room
    end
    rows = rows.last(room)
    label(l, 4, y0 + title_px, w - 8, row_px, none, CAPTION, size: BODY_SIZE) if rows.empty?
    rows.each_with_index do |(mark, x, text, styles, line_bg, whole, time, time_x), i|
      y = y0 + title_px + row_px * i
      (c = story_rgb(line_bg)) && l << { kind: :rectangle, mode: :fill, x: 0, y: y, w: text_w_max + 2, h: row_px, color: c }
      if mark.is_a?(Array)
        sz = row_px # as tall as the line of text beside it
        l << msg_image(src, mark[1], 4, y, sz)
        if (tip = msg_tip(mark[1], whole))
          l << { kind: :region, key: "feed_pic_#{kind}_#{i}", x1: 4, y1: y, x2: 4 + msg_w(mark[1], sz), y2: y + sz, label: tip }
        end
      elsif mark
        label(l, 4, y, slot - 5, row_px, mark, VALUE, align: :center, size: BODY_SIZE)
      end
      label(l, time_x, y, [time_w, text_w_max - time_x].min, row_px, time, CAPTION, size: BODY_SIZE) if time && text_w_max > time_x
      feed_text(l, x, y, [text_w_max - x, 0].max, text, styles) unless text.empty?
    end
    return unless total > room / 2 || back.positive?

    # Where this view sits in the session: the thumb is the shown share of it.
    track_h = h - title_px - 2
    l << { kind: :rectangle, mode: :fill, x: w - 5, y: y0 + title_px, w: 2, h: track_h, color: track }
    shown = [rows.size.to_f / [total, 1].max, 1.0].min
    thumb = [(track_h * shown).round, 6].max
    pos = total.positive? ? (1.0 - (back.to_f / total)) : 1.0
    ty = y0 + title_px + ((track_h - thumb) * pos).round
    l << { kind: :rectangle, mode: :fill, x: w - 5, y: ty, w: 2, h: thumb, color: rgb(150, 158, 172, 0.7) }
    return unless back.positive?

    text = "NEWER #{back}"
    cw = chip_width(text)
    chip(l, src, w - 10 - cw, y0, cw, text, true, key: "feed_newest_#{kind}", tip: 'Back to the newest lines', state: '')
  end
end

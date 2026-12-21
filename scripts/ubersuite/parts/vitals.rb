# Vitals bars, treasure, kill tracker and the message feeds.

module UberSuiteWebUI
  # --- design 3 (L3) ---------------------------------------------------------
  # The doll with nine bars beside it, then buffs, debuffs, hands and what is
  # at your feet; room, players, killtracker and the room's treasure; hazards
  # over creatures. Large puts the room column first, the doll in the middle.

  L3_BAR_X = 96
  L3_BAR_W = 98
  KILLTRACKER_H = TITLE_H + 2 + ROW * 3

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
    old = Thread.current[:ubersuite_font]
    Thread.current[:ubersuite_font] = k
    yield
  ensure
    Thread.current[:ubersuite_font] = old
  end

  # 163000 => "163k", 13421 => "13.4k".
  def self.k(n)
    n = n.to_i
    return n.to_s if n < 1000

    format('%.1f', n / 1000.0).delete_suffix('.0') + 'k'
  end

  # Clickable item rows (get #id): what is at your feet or on the ground.
  # Fills cols columns across w, row by row.
  def self.item_rows(l, src, list, top, rows, key, none, w: SUITE_W, cols: 1, scroll: nil, scroll_id: nil)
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
      icon(l, src, it[:icon], x + 2, y + 2, 10, emoji: it[:emoji])
      label(l, x + 15, y, cw - 17, row_px, clip_w(it[:name], cw - 19, BODY_SIZE), VALUE, size: BODY_SIZE)
      l << { kind: :region, key: "#{key}_#{it[:id]}", x1: x, y1: y, x2: x + cw - 2, y2: y + row_px, label: "get #{it[:full] || it[:name]}",
             activates: true }
    end
    if list.size > cells && !scroll
      label(l, 4 + cw * (cols - 1) + 15, top + row_px * (rows - 1), cw - 17, row_px, "+#{list.size - cells + 1} more", CAPTION,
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

  # The row a list starts at, kept in 0..max, and max kept for list_scroll.
  def self.list_clamp(id, top, max)
    max = [max.to_i, 0].max
    list_max[id] = max if id
    top.to_i.clamp(0, max)
  end

  # Killtracker's week as gemstone progress: searches, the weekly and monthly
  # gemstones with their resets, codex pages and dust. Gold once a goal is met.
  GEM_CELL_MAX = 190 # the widest a gemstones cell is drawn, at 100% text

  def self.killtracker_layers(l, src, s, y0, w: SUITE_W, cols: 2)
    kt = (s[:treasure] || {})[:killtracker]
    section(l, y0, 'GEMSTONES', w: w)
    unless kt
      label(l, 4, y0 + title_px, w - 8, row_px, clip_w('Start killtracker to see gem searches here', w - 8, BODY_SIZE), CAPTION,
            size: BODY_SIZE)
      return
    end
    cells = [
      ['lens.gem', 'SEARCHES', commas(kt[:searches]), nil, false, "Ascension searches this week: #{kt[:searches]}"],
      ['lens.gem', 'SINCE GEM', commas(kt[:since_gem]), nil, false, "Searches since your last gemstone: #{kt[:since_gem]}"],
      ['gem.gem', 'WEEKLY', "#{kt[:week_gem]}/1", kt[:week_reset], kt[:week_gem] >= 1,
       "Weekly gemstone: #{kt[:week_gem]}/1, resets in #{kt[:week_reset]}"],
      ['gem.gem', 'MONTHLY', "#{kt[:month_gem]}/3", kt[:month_reset], kt[:month_gem] >= 3,
       "Monthly gemstones: #{kt[:month_gem]}/3, resets in #{kt[:month_reset]}"],
      ['book.codex', 'CODEX', "#{kt[:codex]}/#{kt[:codex_cap]}", nil, kt[:codex] >= kt[:codex_cap],
       "Codex this week: #{kt[:codex]}/#{kt[:codex_cap]}"],
      ['sparkle.gem', 'DUST', commas(kt[:dust]), nil, false,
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
    order.map { |k| [cells[k], k] }.each_with_index do |((spec, name, value, reset, done, tip), k), i|
      x = 4 + cw * (i % cols)
      y = y0 + title_px + row_px * (i / cols)
      emoji = { 'gem.gem' => U8[0x1F48E], 'book.codex' => U8[0x1F4DA], 'sparkle.gem' => U8[0x2728] }[spec]
      icon(l, src, spec, x, y + 2, 10, emoji: emoji || U8[0x1F50D])
      label(l, x + 13, y, cc - 13, row_px, name, CAPTION, size: CAP_SIZE, strong: true)
      vw = (text_w(value, BODY_SIZE) + 2).ceil
      name_end = 13 + text_w(name, CAP_SIZE, strong: true)
      rw = reset ? (text_w(reset, BODY_SIZE) + 2).ceil : 0
      fits = reset && cc - 4 - vw - 6 - rw >= name_end + 4
      label(l, x + cc - 4 - vw - 6 - rw, y, rw, row_px, reset.to_s, CAPTION, align: :end, size: BODY_SIZE) if fits
      label(l, x + cc - 4 - vw, y, vw, row_px, value, done ? GOLD : VALUE, align: :end, size: BODY_SIZE)
      l << { kind: :region, key: "kt_#{k}", x1: x, y1: y, x2: x + cc - 2, y2: y + row_px, label: tip }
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
                                                                             tip: noun ? 'Showing nouns only; click for full names' : 'Showing full names; click for nouns only')
    end
    list = list.map { |it| it[:noun] ? it.merge(name: it[:noun], full: it[:name]) : it } if noun
    item_rows(l, src, list, y0 + title_px, rows, 'get', 'No treasure here', w: w, cols: cols, scroll: scroll, scroll_id: 'treasure')
  end

  # The bars vital_bars draws, as [kind, gradient, name, fraction, value,
  # tip], and the one text size they share.
  # @return [Array(Array<Array>, Float)]
  def self.vital_bar_rows(m)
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
    if m[:resources]
      weekly, total = m[:resources]
      type = m[:resource_type].to_s.strip.upcase
      rows << [:slim, :mana, 'WEEKLY', weekly.to_f / 50_000, "#{k(weekly)}/50k", "Resource this week: #{commas(weekly)}/50,000"]
      rows << [:slim, :mana, type.empty? ? 'TOTAL' : type[0, 9], total.to_f / 200_000, "#{k(total)}/200k",
               "#{type.empty? ? 'Resource' : m[:resource_type]} total: #{commas(total)}/200,000"]
    end
    # One text size for every bar: as large as A- / A+ asks while each name
    # and value fits; the resource bars drop their fixed maximum first.
    room = L3_BAR_W - 16
    plain = ->(name, value) { (text_w(name, CAP_SIZE, strong: true) + text_w(value, BODY_SIZE)) / font_scale }
    rows = rows.map do |r|
      r[0] == :slim && plain.(r[2], r[4]) * font_scale > room ? r.dup.tap { |x| x[4] = x[4].split('/').first } : r
    end
    k = rows.map { |r| room / plain.(r[2], r[4]) }.push(font_scale).min.floor(3)
    [rows, k]
  end

  # The feeds on L4's left canvas, top to bottom: [kind, top, height, title, empty text].
  def self.l4_feed_boxes
    top = L4_TOP_H + title_px + 2 + L4_PLAYER_ROWS * l4_player_h
    h = title_px + 1 + row_px * L4_FEED_LINES
    [[:speech, top, h, 'SPEECH', 'Nothing said yet'], [:thoughts, top + h, h, 'THOUGHTS', 'No thoughts heard yet'],
     [:announcements, top + 2 * h, l3_wide_h - top - 2 * h, 'ANNOUNCEMENTS', 'No announcements yet']]
  end

  # One feed: lines ending back messages before the newest (0 = the newest at
  # the bottom), wrapped to the full width. A leading emoji (emessaging's
  # channel icon) gets a slot of its own, so a wrapped line lines up with the
  # text above it. The mouse wheel scrolls back through the session; a bar on
  # the right shows where, and NEWER jumps to the latest.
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
    rows = []
    lines.reverse_each do |line|
      mark = line.to_s[LEAD_EMOJI, 1]
      x = mark ? slot : 4
      parts = wrap_w(mark ? line.sub(LEAD_EMOJI, '') : line, text_w_max - x, BODY_SIZE)
      rows = parts.each_with_index.map { |part, i| [i.zero? ? mark : nil, x, part] } + rows
      break if rows.size >= room
    end
    rows = rows.last(room)
    label(l, 4, y0 + title_px, w - 8, row_px, none, CAPTION, size: BODY_SIZE) if rows.empty?
    rows.each_with_index do |(mark, x, text), i|
      y = y0 + title_px + row_px * i
      label(l, 4, y, slot - 5, row_px, mark, VALUE, align: :center, size: BODY_SIZE) if mark
      label(l, x, y, [text_w_max - x, 0].max, row_px, text, VALUE, size: BODY_SIZE)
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
    chip(l, src, w - 10 - cw, y0, cw, text, true, key: "feed_newest_#{kind}", tip: 'Back to the newest lines')
  end
end

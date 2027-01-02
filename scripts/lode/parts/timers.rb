# The timers as rows, tiles and columns.

module Lode
  # --- design 5 (L5) ---------------------------------------------------------
  # L4 made narrower, with etimers' timers beside the doll: gemstones (two
  # across) and the room, five columns of players and the feeds; the doll;
  # the timers, as wide as the doll; hazards, creatures and treasure in two
  # columns of L5_COL_W. Large only.

  L5_LEFT_W = 500
  L5_ROOM_W = 240
  L5_COL_W = 170
  TIMER_NOTE_H = 12 # a circle name or a bonus under its spell

  def self.timer_row_h(row) = %i[sub note].include?(row[:kind]) ? TIMER_NOTE_H : row_px

  # How far down the missing spells start below the rest, with "Missing
  # spells go: At the bottom": all the room left over, so they end at the
  # part's foot. None when the list is longer than the part (it scrolls).
  # @param free [Numeric] the height nothing is drawn in
  def self.timer_gap(tm, free) = tm[:missing_low] && free.positive? ? free.floor : 0

  # The heading the missing spells start with.
  def self.timer_missing_head?(row) = row[:sec] == :missing && %i[colhead head].include?(row[:kind])

  # etimers' rows from y0, h tall and w wide, starting back rows down the
  # list; the mouse wheel scrolls them (a bar on the right shows where).
  # key names the back-to-the-top region (the Bonuses part has its own).
  def self.timers_layers(l, _src, tm, y0, w, h, key: 'timers', none: nil)
    tm ||= {}
    rows = tm[:rows] || []
    none ||= Array(tm[:hide]).empty? ? 'Nothing active or missing' : 'Nothing to show. Right-click to show the kinds you hid'
    text = tm[:live] ? none : 'The timers are starting...'
    return label(l, 4, y0, w - 8, row_px, text, CAPTION, size: BODY_SIZE) if rows.empty?

    rows = timer_list_lines(tm)
    total = rows.sum { |r| timer_line_h(r) }
    scroll = total > h
    right = scroll ? w - 8 : w - 4
    back = scroll ? tm[:back].to_i.clamp(0, [rows.size - 1, 0].max) : 0
    gap = timer_gap(tm, h - total)
    y = y0
    shown = 0
    rows.drop(back).each do |r|
      rh = timer_line_h(r)
      y += gap if timer_missing_head?(r)
      break if y + rh > y0 + h

      case r[:kind]
      when :colhead then timer_col_head(l, r, y, right)
      when :none then label(l, 4, y, right - 4, row_px, 'None', CAPTION, size: BODY_SIZE)
      else timer_row(l, r, y, rh, right, tm[:left])
      end
      y += rh
      shown += 1
    end
    return unless scroll

    l << { kind: :rectangle, mode: :fill, x: w - 5, y: y0, w: 2, h: h, color: track }
    thumb = [(h * shown.to_f / rows.size).round, 6].max
    ty = y0 + ((h - thumb) * [back.to_f / [rows.size - shown, 1].max, 1.0].min).round
    l << { kind: :rectangle, mode: :fill, x: w - 5, y: ty, w: 2, h: thumb, color: rgb(150, 158, 172, 0.7) }
    l << { kind: :region, key: "#{key}_top", x1: w - 7, y1: y0, x2: w, y2: y0 + h, label: 'Back to the top', activates: true } if back.positive?
  end

  TIMER_RED = rgb(214, 72, 80)
  TIMER_YELLOW = rgb(224, 154, 30)
  TIMER_GREEN = rgb(84, 168, 148)

  # One timer row: its icon, the name (click: etimers' track, recast or cast
  # command), the time left, colored as it runs out, and a red triangle that
  # hides the row (etimers' ignore). Headers track everything under them.
  def self.timer_row(l, r, y, h, right, left)
    case r[:kind]
    when :head
      label(l, 4, y, right - 4, h, clip_w(r[:text], right - 6, CAP_SIZE, strong: true), CAPTION, size: CAP_SIZE, strong: true)
      l << { kind: :region, key: "tmc_#{r[:cmd]}", x1: 4, y1: y, x2: right, y2: y + h, label: r[:tip], activates: true } if r[:cmd]
    when :stat
      xw = r[:x] ? 12 : 0
      vw = (text_w('00000', BODY_SIZE) + 2).ceil
      label(l, 8, y, vw, h, r[:value].to_s, VALUE, align: :end, size: BODY_SIZE)
      nx = 8 + vw + 6
      label(l, nx, y, right - xw - nx, h, clip_w(r[:text], right - xw - nx - 2, BODY_SIZE), CAPTION, size: BODY_SIZE)
      l << { kind: :region, key: "tip_#{r[:x]}", x1: 4, y1: y, x2: right - xw, y2: y + h, label: clip(r[:tip], 200) } if r[:tip] && r[:x]
      if r[:x]
        label(l, right - xw, y, xw, h, U8[0x25BC], TIMER_RED, align: :center, size: 7, fixed: true)
        l << { kind: :region, key: "tmc_#{r[:x]}", x1: right - xw, y1: y, x2: right, y2: y + h, label: 'Hide this total (etimers ignore)',
               activates: true }
      end
    when :sub, :note
      color = r[:kind] == :note ? GOLD : CAPTION
      label(l, 22, y, right - 22, h, clip_w(r[:text], right - 24, CAP_SIZE), color, size: CAP_SIZE)
    else
      secs = r[:secs]
      xw = r[:x] ? 12 : 0
      time = r[:time].to_s
      tw = time.empty? ? 0 : (text_w(r[:time_w] || time, BODY_SIZE) + 4).ceil
      tone = timer_tone(secs)
      if left
        label(l, 4, y, tw, h, time, tone, size: BODY_SIZE)
        ix = 4 + tw
      else
        label(l, right - xw - tw, y, tw, h, time, tone, align: :end, size: BODY_SIZE)
        ix = 4
      end
      l.last[:countdown] = r[:clock] if r[:clock] && !time.empty?
      nx = ix + 4
      nw = (left ? right - xw : right - xw - tw) - nx
      # A time as wide as the part leaves the name no room: no name, and no bar.
      label(l, nx, y, nw, h, clip_w(r[:name], nw - 2, BODY_SIZE), r[:missing] ? TIMER_RED : VALUE, size: BODY_SIZE) if nw.positive?
      timer_bar(l, nx, y + h - 2, nw - 4, secs, r[:clock]) if r[:bar]
      l << { kind: :region, key: "tmc_#{r[:cmd]}", x1: 4, y1: y, x2: right - xw, y2: y + h, label: clip(r[:tip], 200), activates: true } if r[:cmd]
      tip = r[:missing] ? 'Stop watching this spell' : 'Hide this row (etimers ignore)'
      tip_key = r[:x] ? "tmc_#{r[:x]}" : nil
      return unless tip_key

      label(l, right - xw, y, xw, h, U8[0x25BC], TIMER_RED, align: :center, size: 7, fixed: true)
      l << { kind: :region, key: tip_key, x1: right - xw, y1: y, x2: right, y2: y + h, label: tip, activates: true }
    end
  end

  # etimers' bar: green against 4h10m, then yellow refilling for the last ten
  # minutes, then red for the last 1:40; endless ones stay full.
  TIMER_BAR_STEPS = 10 # pieces of a counting bar, each put out by the browser in its turn
  TIMER_BAR_FITS = [TIMER_BAR_STEPS, 5, 3, 0].freeze # fewer pieces for a list too long for those; 0: plain bars
  TIMER_LAYER_ROOM = 16 # layers of a part kept for what is drawn after its timers

  # The bar the browser runs, as the roundtime blocks: in the color it is
  # in now, TIMER_BAR_STEPS pieces, each shown until its share of the
  # time is gone. The page is drawn again when the color changes.
  def self.timer_bar_clock(l, x, y, w, end_ms)
    left = (end_ms - Time.now.to_f * 1000) / 1000.0
    color, whole = if left > 600 then [TIMER_GREEN, 15_000.0]
                   elsif left > 100 then [TIMER_YELLOW, 600.0]
                   else [TIMER_RED, 100.0]
                   end
    # Pictures sit on whole pixels: the bar is 2 high here, its track too.
    top = y.round
    l << { kind: :rectangle, mode: :fill, x: x, y: top, w: w, h: 2, color: track }
    steps = @timer_bar_steps || TIMER_BAR_STEPS
    edges = (0..steps).map { |k| (x + w * k / steps.to_f).round }
    steps.times do |k|
      next if left * 1000 <= whole * k / steps * 1000 # already out

      out = end_ms - (whole * k / steps * 1000).round
      l << { kind: :image, src: art[:solid], x: edges[k], y: top, w: [edges[k + 1] - edges[k], 1].max, h: 2, tint: color, shown_until: out }
    end
  end

  def self.timer_bar(l, x, y, w, secs, clock = nil)
    return unless w.positive? # a time that leaves the name no room leaves the bar none either
    return timer_bar_clock(l, x, y, w, clock[:end]) if clock && (art || {})[:solid] && @timer_bar_steps != 0

    secs = secs.to_f
    color, frac = if secs.infinite? || secs > 600 then [TIMER_GREEN, secs.infinite? ? 1.0 : secs / 15_000.0]
                  elsif secs > 100 then [TIMER_YELLOW, secs / 600.0]
                  else [TIMER_RED, secs / 100.0]
                  end
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: 1.5, color: track }
    fw = (w * frac.clamp(0.0, 1.0)).round(1)
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: fw, h: 1.5, color: color } if fw.positive?
  end

  # A time left's color: plain over ten minutes (or endless), yellow for the
  # last ten, red for the last 1:40.
  def self.timer_tone(secs)
    if secs.nil? || secs.to_f.infinite? || secs > 600 then VALUE
    elsif secs > 100 then TIMER_YELLOW
    else TIMER_RED
    end
  end

  # --- the timers as tiles (L6) ----------------------------------------------
  # A timers part much wider than tall shows each timer as a tile, the way
  # buffs and debuffs are drawn: the name
  # (as *lode display and *lode abbr have it: 218, Spirit Servant, 218 S
  # Servant...) broken at a space onto two lines at most, the time under it.
  # Headers take a line of their own; a bonus note goes into its spell's tip.
  TILE_MAX_CHARS = 12 # the widest a tile's name line gets, in characters
  TILE_ASPECT = 1.5 # tiles once the part is this many times wider than tall
  TILE_MIN_COLS = 3 # ...and at least this many tiles fit across it

  # The tiles' shared shape for these rows: the name lines' width (the
  # longest word, within 4 to TILE_MAX_CHARS characters) and one tile's
  # width with its gap. Each line of tiles is as tall as its longest name.
  # @return [Array(Numeric, Integer)] text width, tile width
  def self.timer_tile_shape(rows)
    names = rows.select { |r| r[:kind] == :row }.map { |r| r[:name].to_s }
    word = names.flat_map(&:split).map { |wd| text_w(wd, BODY_SIZE) }.max.to_f
    tw = word.clamp(text_w('0' * 4, BODY_SIZE), text_w('0' * TILE_MAX_CHARS, BODY_SIZE)).ceil
    time_w = rows.map { |r| text_w((r[:time_w] || r[:time]).to_s, BODY_SIZE) }.max.to_f
    [tw, (4 + [tw, time_w].max + 14).ceil]
  end

  # A tile's name on one or two lines tw wide, broken only between words
  # (218 S / Servant, Spirit / Servant); what does not fit ends in "..".
  def self.tile_lines(text, tw)
    lines = []
    text.to_s.split.each do |word|
      joined = lines.empty? ? nil : "#{lines[-1]} #{word}"
      joined && text_w(joined, BODY_SIZE) <= tw ? lines[-1] = joined : lines << word
    end
    lines = [lines[0], lines[1..].join(' ')] if lines.size > 2
    lines = [''] if lines.empty?
    lines.map { |t| clip_w(t, tw, BODY_SIZE) }
  end

  # True when the timers draw as tiles in a part w by h.
  def self.timer_tiles?(tm, w, h)
    rows = (tm || {})[:rows] || []
    return false if rows.none? { |r| r[:kind] == :row } || w < TILE_ASPECT * h

    (w - 6) / timer_tile_shape(rows)[1] >= TILE_MIN_COLS
  end

  # The timers as tiles from y0, w by h: lines of tiles and headers, starting
  # back lines down; the mouse wheel scrolls them a line at a time. down: each
  # kind's tiles fill its columns top to bottom (else row by row).
  def self.timer_tiles(l, tm, y0, w, h, down: false)
    rows = tm[:rows] || []
    tw, tile_w = timer_tile_shape(rows)
    cols = [(w - 6) / tile_w, 1].max
    lines = []
    tiles = nil
    rows.each do |r|
      case r[:kind]
      when :head, :sub, :stat
        lines << [:head, r]
        tiles = nil
      when :note
        last = tiles&.last
        tiles[-1] = last.merge(tip: "#{last[:tip]} (#{r[:text]})") if last
      else
        lines << [:tiles, tiles = []] if tiles.nil? || (tiles.size == cols && !down)
        tiles << r
      end
    end
    lines = lines.flat_map { |kind, item| kind == :tiles ? timer_down(item, cols).map { |t| [:tiles, t] } : [[kind, item]] } if down
    name_rows = ->(tiles) { tiles.map { |r| tile_lines(r[:name], tw).size }.max }
    line_h = ->(line) { line[0] == :head ? row_px : row_px * (name_rows.(line[1]) + 1) + 5 }
    total = lines.sum(&line_h)
    scroll = total > h
    right = scroll ? w - 8 : w - 4
    back = scroll ? tm[:back].to_i.clamp(0, [lines.size - 1, 0].max) : 0
    gap = timer_gap(tm, h - total)
    y = y0
    shown = 0
    lines.drop(back).each do |kind, item|
      lh = line_h.([kind, item])
      y += gap if kind == :head && timer_missing_head?(item)
      break if y + lh > y0 + h

      if kind == :head
        timer_row(l, item, y, row_px, right, false) # a category header, or a circle's name indented
      else
        n = name_rows.(item)
        item.each_with_index { |r, i| timer_tile(l, r, 4 + tile_w * i, y, tw, n, tile_w) }
      end
      y += lh
      shown += 1
    end
    return unless scroll

    l << { kind: :rectangle, mode: :fill, x: w - 5, y: y0, w: 2, h: h, color: track }
    thumb = [(h * shown.to_f / lines.size).round, 6].max
    ty = y0 + ((h - thumb) * [back.to_f / [lines.size - shown, 1].max, 1.0].min).round
    l << { kind: :rectangle, mode: :fill, x: w - 5, y: ty, w: 2, h: thumb, color: rgb(150, 158, 172, 0.7) }
    l << { kind: :region, key: 'timers_top', x1: w - 7, y1: y0, x2: w, y2: y0 + h, label: 'Back to the top', activates: true } if back.positive?
  end

  # One tile at x, y: the name on up to two lines (red when the
  # spell is missing), the time under it in its color with etimers' bar,
  # and the red triangle (etimers' ignore) at its top right.
  def self.timer_tile(l, r, x, y, tw, nlines, tile_w)
    names = tile_lines(r[:name], tw)
    nx = x + 4
    inner = tile_w - 4 - 14
    names.first(nlines).each_with_index do |text, j|
      label(l, nx, y + row_px * j, inner + 2, row_px, text, r[:missing] ? TIMER_RED : VALUE, size: BODY_SIZE)
    end
    ty = y + row_px * nlines
    unless r[:time].to_s.empty?
      label(l, nx, ty, inner + 2, row_px, r[:time].to_s, timer_tone(r[:secs]), size: BODY_SIZE)
      l.last[:countdown] = r[:clock] if r[:clock]
    end
    timer_bar(l, nx, ty + row_px, inner, r[:secs], r[:clock]) if r[:bar]
    xr = x + tile_w - 12
    if r[:cmd]
      l << { kind: :region, key: "tmc_#{r[:cmd]}", x1: x, y1: y, x2: xr, y2: ty + row_px, label: clip(r[:tip], 200), activates: true }
    end
    return unless r[:x]

    label(l, xr, y, 10, row_px, U8[0x25BC], TIMER_RED, align: :center, size: 7, fixed: true)
    l << { kind: :region, key: "tmc_#{r[:x]}", x1: xr, y1: y, x2: xr + 10, y2: y + row_px, activates: true,
           label: r[:missing] ? 'Stop watching this spell' : 'Hide this timer (etimers ignore)' }
  end

  # --- the timers in columns (L6) --------------------------------------------
  # A timers part wide enough for two columns shows the timers by kind, each
  # under a small header with its count: active spells (the Invoker and the
  # offense, defense, both and society groups too), buffs, cooldowns,
  # debuffs and missing spells. Five columns once there is room; fewer take
  # the kinds in that order, split so the tallest column is as short as it
  # can be. A kind with nothing in it keeps its header, over "None".
  TIMER_SECTIONS = [[:spells, 'ACTIVE SPELLS'], [:buffs, 'BUFFS'], [:cooldowns, 'COOLDOWNS'], [:debuffs, 'DEBUFFS'],
                    [:missing, 'MISSING SPELLS']].freeze
  # The kinds as the right-click menu names them.
  TIMER_KIND_NAMES = { spells: 'Active spells', buffs: 'Buffs', cooldowns: 'Cooldowns', debuffs: 'Debuffs',
                       missing: 'Missing spells' }.freeze
  # etimers' categories, by the column each goes in.
  TIMER_COLUMN_OF = { spells: :spells, offense: :spells, defense: :spells, both: :spells, society: :spells,
                      buffs: :buffs, debuffs: :debuffs, cooldowns: :cooldowns }.freeze
  TIMER_COL_W = 200 # the narrowest a column gets
  TIMER_COLS_MIN_H = 6 * ROW # a wide part shorter than this shows tiles instead

  # A row's kind: its own, else missing or an active spell.
  def self.timer_sec(r) = r[:sec] || (r[:missing] || r[:text].to_s.include?('Missing Spells') ? :missing : :spells)

  # Columns for a part w by h: 0 when it is too narrow or short for two.
  # hide: the kinds left out, which take no column.
  def self.timer_cols(w, h, hide = [])
    n = ((w - 4) / wide_px(TIMER_COL_W)).clamp(0, (TIMER_SECTIONS.map(&:first) - Array(hide)).size)
    n >= 2 && h >= TIMER_COLS_MIN_H ? n : 0
  end

  # The kinds in order, split into n columns: the tallest as short as it can be, the rest as even.
  # @param heights [Hash{Symbol=>Integer}] each kind's height
  # @return [Array<Array<Symbol>>] each column's kinds
  def self.timer_packing(heights, n)
    ids = heights.keys
    return ids.map { |id| [id] } if n >= ids.size

    best = nil
    (1...ids.size).to_a.combination(n - 1).each do |cuts|
      parts = ([0] + cuts + [ids.size]).each_cons(2).map { |a, b| ids[a...b] }
      sums = parts.map { |p| p.sum { |id| heights[id] } }
      score = [sums.max, sums.sum { |x| x * x }] # the tallest, then the most even
      best = [score, parts] if best.nil? || (score <=> best[0]).negative?
    end
    best[1]
  end

  # Each kind's lines: its header, then its rows (or "None"). etimers' own
  # header for the kind is left out (the column's stands for it); the
  # offense, defense, both and society headers stay inside active spells.
  # With "Missing spells go: At the top" those come first, when there are any
  # (an empty heading up there would only push the timers down).
  def self.timer_section_lines(tm)
    kinds = TIMER_SECTIONS.reject { |id, _| Array(tm[:hide]).include?(id) }
    kinds = kinds.partition { |id, _| id == :missing }.flatten(1) if tm[:missing_top] && (tm[:rows] || []).any? { |r| r[:missing] }
    by = kinds.to_h { |id, _| [id, []] }
    (tm[:rows] || []).each do |r|
      next if r[:sec] == :totals

      sec = timer_sec(r)
      next unless by.key?(sec)
      next if r[:kind] == :head && (r[:own] || sec == :missing)

      by[sec] << r
    end
    kinds.to_h do |id, title|
      list = by[id]
      count = list.count { |r| r[:kind] == :row }
      head = { kind: :colhead, sec: id, text: count.positive? ? "#{title}  #{count}" : title, lit: count.positive?,
               cmd: (tm[:track_all] || {})[id] }
      [id, [head] + (list.empty? ? [{ kind: :none }] : list)]
    end
  end

  def self.timer_line_h(r) = %i[colhead none].include?(r[:kind]) ? row_px : timer_row_h(r)

  # The one-column list: each kind under its own header with its count (as
  # the columns have them), then etimers' totals, and under those the missing
  # spells when they go at the bottom. Before etimers is up: its rows as they come.
  def self.timer_list_lines(tm)
    rows = tm[:rows] || []
    return rows unless tm[:live]

    sections = timer_section_lines(tm)
    low = tm[:missing_low] ? Array(sections.delete(:missing)) : []
    sections.values.flatten(1) + rows.select { |r| r[:sec] == :totals } + low
  end

  # The timers in n columns from y0, w by h. The wheel moves every column
  # back the same number of lines; the bar on the right follows the longest.
  def self.timer_columns(l, tm, y0, w, h, n)
    sections = timer_section_lines(tm)
    heights = sections.transform_values { |lines| lines.sum { |r| timer_line_h(r) } }
    cols = timer_packing(heights, n).map { |ids| ids.flat_map { |id| sections[id] } }
    longest = cols.max_by(&:size)
    scroll = cols.any? { |c| c.sum { |r| timer_line_h(r) } > h }
    back = scroll ? tm[:back].to_i.clamp(0, [longest.size - 1, 0].max) : 0
    inner = scroll ? w - 6 : w
    cw = inner / n
    shown = 0
    cols.each_with_index do |lines, i|
      col = []
      # (a column that fits has its own foot, whatever another needs, and does not scroll away from it)
      free = h - lines.sum { |r| timer_line_h(r) }
      gap = timer_gap(tm, free)
      from = tm[:missing_low] && free >= 0 && lines.any? { |r| timer_missing_head?(r) } ? 0 : back
      y = y0
      count = 0
      lines.drop(from).each do |r|
        rh = timer_line_h(r)
        y += gap if timer_missing_head?(r)
        break if y + rh > y0 + h

        case r[:kind]
        when :colhead then timer_col_head(col, r, y, cw - 4)
        when :none then label(col, 4, y, cw - 8, row_px, 'None', CAPTION, size: BODY_SIZE)
        else timer_row(col, r, y, rh, cw - 4, tm[:left])
        end
        y += rh
        count += 1
      end
      shown = count if lines.equal?(longest)
      l << { kind: :rectangle, mode: :fill, x: i * cw, y: y0, w: 1, h: h, color: track } if i.positive? && !no_dividers?
      l.concat(shift(col, i * cw, 0))
    end
    return unless scroll

    l << { kind: :rectangle, mode: :fill, x: w - 5, y: y0, w: 2, h: h, color: track }
    thumb = [(h * shown.to_f / longest.size).round, 6].max
    ty = y0 + ((h - thumb) * [back.to_f / [longest.size - shown, 1].max, 1.0].min).round
    l << { kind: :rectangle, mode: :fill, x: w - 5, y: ty, w: 2, h: thumb, color: rgb(150, 158, 172, 0.7) }
    l << { kind: :region, key: 'timers_top', x1: w - 7, y1: y0, x2: w, y2: y0 + h, label: 'Back to the top', activates: true } if back.positive?
  end

  # A kind's tiles in lines of up to cols, filled down each column in turn
  # (as few lines as hold them all).
  def self.timer_down(tiles, cols)
    rows = (tiles.size + cols - 1) / cols
    (0...rows).map { |j| (0...cols).filter_map { |c| tiles[c * rows + j] } }
  end

  # The timers in n columns, filled left to right: each kind's header across
  # the part, then its timers row by row (a note goes in its timer's tip).
  # The wheel moves a line at a time.
  def self.timer_columns_across(l, tm, y0, w, h, n)
    lines = []
    timer_section_lines(tm).each_value do |list|
      cells = nil
      list.each do |r|
        case r[:kind]
        when :colhead, :none, :head, :sub, :stat
          lines << [r[:kind] == :colhead ? :colhead : :head, r]
          cells = nil
        when :note
          last = cells&.last
          cells[-1] = last.merge(tip: "#{last[:tip]} (#{r[:text]})") if last
        else
          lines << [:cells, cells = []] if cells.nil? || cells.size == n
          cells << r
        end
      end
    end
    scroll = lines.size * row_px > h
    back = scroll ? tm[:back].to_i.clamp(0, [lines.size - 1, 0].max) : 0
    right = scroll ? w - 8 : w - 4
    cw = (scroll ? w - 6 : w) / n
    gap = timer_gap(tm, h - lines.size * row_px)
    y = y0
    shown = 0
    lines.drop(back).each do |kind, item|
      y += gap if kind == :colhead && timer_missing_head?(item)
      break if y + row_px > y0 + h

      case kind
      when :colhead then timer_col_head(l, item, y, right)
      when :head
        if item[:kind] == :none then label(l, 4, y, right - 4, row_px, 'None', CAPTION, size: BODY_SIZE)
        else timer_row(l, item, y, row_px, right, false)
        end
      else
        item.each_with_index do |r, i|
          cell = []
          timer_row(cell, r, y, row_px, cw - 4, tm[:left])
          l.concat(shift(cell, i * cw, 0))
        end
      end
      y += row_px
      shown += 1
    end
    return unless scroll

    l << { kind: :rectangle, mode: :fill, x: w - 5, y: y0, w: 2, h: h, color: track }
    thumb = [(h * shown.to_f / lines.size).round, 6].max
    ty = y0 + ((h - thumb) * [back.to_f / [lines.size - shown, 1].max, 1.0].min).round
    l << { kind: :rectangle, mode: :fill, x: w - 5, y: ty, w: 2, h: thumb, color: rgb(150, 158, 172, 0.7) }
    l << { kind: :region, key: 'timers_top', x1: w - 7, y1: y0, x2: w, y2: y0 + h, label: 'Back to the top', activates: true } if back.positive?
  end

  # A column's small header over a hairline: red for missing spells when
  # there are any. A click tracks everything in it (as etimers' headers).
  def self.timer_col_head(l, r, y, right)
    color = r[:sec] == :missing && r[:lit] ? TIMER_RED : CAPTION
    label(l, 4, y, right - 4, row_px - 1, clip_w(r[:text], right - 6, CAP_SIZE, strong: true), color, size: CAP_SIZE, strong: true)
    l << { kind: :rectangle, mode: :fill, x: 4, y: y + row_px - 2, w: right - 4, h: 1, color: track } unless no_dividers?
    return unless r[:cmd]

    l << { kind: :region, key: "tmc_#{r[:cmd]}", x1: 4, y1: y, x2: right, y2: y + row_px, label: spoken_tip(r[:text], 'Track every one of these'), activates: true }
  end
end

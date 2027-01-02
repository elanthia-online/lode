# The players and creatures lists.

module Lode
  def self.players_layers(l, src, s, y0, rows, w: SUITE_W, cols: 2, row_h: nil, filters: true, scroll: nil)
    p = s[:players] || {}
    th = no_head?('players') ? 0 : title_px # its heading, unless its switch is off: the rows have that room
    section(l, y0, "PLAYERS #{p[:count]}", w: w) if th.positive?
    chips, dim = filters && th.positive? ? filter_chips(s) : [[], false]
    widths = chips.map { |c| chip_width(c[1]) }
    # Larger text can crowd the chips into the title; then they keep their size.
    room = w - 8 - (8 + text_w("PLAYERS #{p[:count]}", CAP_SIZE, strong: true))
    plain = widths.sum + 2 * (chips.size - 1) > room
    widths = chips.map { |c| fixed_chip_width(c[1]) } if plain
    x = w - 4 - widths.sum - 2 * (chips.size - 1)
    chips.zip(widths) do |(key, text, lit, tip), cw|
      chip(l, src, x, y0, cw, text, lit && !dim, key: "pf_#{key}", tip: tip, dim: dim, fixed: plain)
      x += cw + 2
    end
    row_h = [row_h || 0, pc_row].max
    px = list_px(:players)
    cells = rows * cols
    cw = (w - 8) / cols
    dy = ((row_h - px - 1) / 2.0).floor # icons centred in taller rows
    list = p[:list] || []
    placed, first, total = grid_place(list, cols, rows, fill_down?('players'), scroll_id: 'players', scroll: scroll)
    list_bar_for('players', l, w - 3, y0 + th, rows * row_h, first, rows, total) if scroll
    in_window('players') do
      placed.each do |pc, at, c, r|
        x = 4 + cw * c
        y = y0 + th + row_h * view_row('players', r, rows)
        if text_mode?
          # Text only: the name, then the status in its own color.
          name = clip_w(pc[:name], cw - 4, BODY_SIZE)
          label(l, x, y, cw - 4, row_h - 1, name, pc[:group] ? GOLD : VALUE, size: BODY_SIZE)
          sx = x + text_w(name, BODY_SIZE).ceil + 4
          status = pc[:status].to_s
          if !status.empty? && sx < x + cw - 12
            label(l, sx, y, x + cw - 4 - sx, row_h - 1, clip_w(status, x + cw - 4 - sx, BODY_SIZE), status_text, size: BODY_SIZE)
          end
        else
          icon(l, src, pc[:icon], x, y + dy, px + 1, prof: pc[:prof])
          badge = (pc[:badges] || []).first
          # Big icons in a narrow column: the name keeps some room before the
          # badge does, and no width is ever negative.
          badge = nil if badge && x + cw - 4 - (x + 2 * px + 4) < 24
          if badge
            icon(l, src, badge, x + px + 2, y + dy + 1, px, lich: (pc[:badge_lich] || []).first)
          end
          nx = badge ? x + 2 * px + 4 : x + px + 3
          nw = x + cw - 4 - nx
          if nw >= 8
            label(l, nx, y, nw, row_h - 1, clip_w(pc[:name], nw, BODY_SIZE), pc[:group] ? GOLD : VALUE, size: BODY_SIZE)
          end
        end
        l << { kind: :region, key: "pc_#{at}", x1: x, y1: y, x2: x + cw - 4, y2: y + row_h - 1, label: pc[:tip] }
      end
    end
    if list.size > cells && !scroll
      label(l, 4 + cw * (cols - 1), y0 + th + row_h * view_row('players', rows - 1, rows), cw - 4, row_h - 1, "+#{list.size - cells + 1} more", CAPTION,
            size: BODY_SIZE)
    end
    label(l, 4, y0 + th, w - 8, row_px, 'Nobody else here', CAPTION, size: BODY_SIZE) if list.empty?
  end

  # The target's own row, over the rest of CREATURES, the whole part wide:
  # its portrait at TARGET_PX, its name in gold with its health under it and
  # every status beside the portrait (two lines of them, room for six and
  # more). Text only: the name, then its statuses in words.
  TARGET_PX = 72
  def self.target_badge_px = list_px(:creatures).clamp(10, 28)

  def self.target_row_h
    return row_px * 2 + 6 if text_window?(:creatures)

    [TARGET_PX + 6, row_px + 10 + 2 * (target_badge_px + 2)].max
  end

  # A creature's health as the numbers chosen (CREATURE_HP_SHOWS): "150/300",
  # "150", "max 300", "50%", or several ("150/300 50%"). nil: none chosen, or
  # its health is not known.
  def self.hp_text(hp, show)
    show = Array(show)
    return if hp.nil? || show.empty? || hp[1].to_i <= 0

    cur, max = hp
    parts = []
    if show.include?('current') && show.include?('max') then parts << "#{cur}/#{max}"
    elsif show.include?('current') then parts << cur.to_s
    elsif show.include?('max') then parts << "max #{max}"
    end
    parts << "#{(cur * 100.0 / max).round}%" if show.include?('percent')
    parts.join(' ')
  end

  # The health bar's colour for a share of health left.
  def self.hp_color(frac) = frac > 0.5 ? rgb(84, 168, 148) : (frac > 0.25 ? rgb(224, 154, 30) : rgb(214, 72, 80))

  # The health numbers at the right end of a row (right edge at right): the
  # width they take, 0 when there are none or the row has no room for them
  # beside min_left pixels of name.
  def self.hp_numbers(l, cr, show, right, y, room)
    text = cr[:dead] ? nil : hp_text(cr[:hp], show)
    return 0 unless text

    tw = text_w(text, BODY_SIZE).ceil + 2
    return 0 if room - tw - 6 < 40

    frac = (cr[:hp][0].to_f / cr[:hp][1]).clamp(0.0, 1.0)
    label(l, right - tw, y, tw, row_px - 1, text, hp_color(frac), align: :end, size: BODY_SIZE)
    tw + 6
  end

  # A creature's own picture in the square its sign has, whole and standing on the square's floor,
  # faded when it is dead; the sign itself where it has no picture, or pictures are off.
  def self.creature_face(l, src, cr, x, y, size)
    pic = cr[:art] && src[:prefix] && BattleArt.all[cr[:art]]
    return icon(l, src, cr[:icon], x, y, size) unless pic && size.positive?

    _, iw, ih = pic
    k = [size / iw.to_f, size / ih.to_f].min
    w = [(iw * k).round, 1].max
    h = [(ih * k).round, 1].max
    l << { kind: :image, x: x + ((size - w) / 2), y: y + size - h, w: w, h: h, opacity: cr[:dead] ? BATTLE_DEAD_FADE : 1.0, src: BattleArt.url(src, cr[:art]) }
  end

  def self.target_row(l, src, cr, y, w)
    h = target_row_h
    outlined(l, {}, 4, y, [w - 8, 0].max, h - 1, GOLD)
    if text_mode?
      nx = 10
      tw = [w - nx - 8, 0].max
      nw = tw - hp_numbers(l, cr, cr[:hp_show], nx + tw, y + 2, tw)
      label(l, nx, y + 2, nw, row_px - 1, clip_w(cr[:name], nw, BODY_SIZE), GOLD, size: BODY_SIZE, strong: true)
      words = (cr[:statuses] || []).map { |wd| wd.to_s.tr('_', ' ') }.join(', ')
      label(l, nx, y + 2 + row_px, tw, row_px - 1, clip_w(words.empty? ? 'no statuses' : words, tw, BODY_SIZE),
            words.empty? ? CAPTION : status_text, size: BODY_SIZE)
      bar_y = y + h - 4
    else
      # A very narrow part shrinks the portrait so the name keeps some room.
      ipx = [[w - 96, 16].max, TARGET_PX].min
      creature_face(l, src, cr, 9, y + ((h - 2 - ipx) / 2.0).floor, ipx)
      nx = 9 + ipx + 8
      tw = [w - nx - 8, 0].max
      nw = tw - hp_numbers(l, cr, cr[:hp_show], nx + tw, y + 3, tw)
      label(l, nx, y + 3, nw, row_px - 1, clip_w(cr[:name], nw, BODY_SIZE), GOLD, size: BODY_SIZE, strong: true)
      bar_y = y + 3 + row_px + 1
      # The statuses, wrapped onto as many lines as the row has room for.
      bpx = target_badge_px
      by = bar_y + 5
      # As large as the icon size asks and the card has room for, with every status on it.
      room_h = (y + h - 2) - by
      count = (cr[:badges] || []).size
      [list_px(:creatures), room_h - 2].min.downto(bpx + 1) do |sz|
        next unless [(tw + 2) / (sz + 2), 1].max * [room_h / (sz + 2), 1].max >= count

        bpx = sz
        break
      end
      per = [(tw + 2) / (bpx + 2), 1].max
      lines = [room_h / (bpx + 2), 1].max
      liches = cr[:badge_lich] || []
      all = cr[:badges] || []
      room = per * lines
      # More statuses than room: the last place says how many are left off
      # (the tip still names them all).
      shown = all.size > room ? all.first(room - 1) : all
      shown.each_with_index do |b, j|
        icon(l, src, b, nx + (bpx + 2) * (j % per), by + (bpx + 2) * (j / per), bpx, lich: liches[j])
      end
      if shown.size < all.size
        j = shown.size
        more = "+#{all.size - j}"
        label(l, nx + (bpx + 2) * (j % per), by + (bpx + 2) * (j / per) + ((bpx - row_px) / 2.0).floor, [bpx + 8, tw].min, row_px - 1,
              more, status_text, size: BODY_SIZE, strong: true)
      end
    end
    if cr[:hp] && tw > 8
      cur, max = cr[:hp]
      frac = (cur.to_f / max).clamp(0.0, 1.0)
      bw = [tw - 4, 0].max
      l << { kind: :rectangle, mode: :fill, x: nx, y: bar_y, w: bw, h: 3, color: track }
      if frac.positive?
        l << { kind: :rectangle, mode: :fill, x: nx, y: bar_y, w: (bw * frac).round(1), h: 3, color: hp_color(frac) }
      end
    end
    words = (cr[:statuses] || []).join(', ')
    tip = "your target: #{cr[:full] || cr[:name]}"
    tip += " - #{words}" unless words.empty?
    tip += " - #{cr[:hp][0]}/#{cr[:hp][1]} health" if cr[:hp]
    l << { kind: :region, key: "tgt_#{cr[:id]}", x1: 4, y1: y, x2: [w - 4, 5].max, y2: y + h - 2, label: clip(tip, 200),
           activates: true }
  end

  CREATURE_BADGE_MIN = 10 # the smallest a creature row's status is drawn to fit more

  # A creature row's statuses: as large as px while they all fit in room_w by
  # room_h, else smaller (to CREATURE_BADGE_MIN), on as many lines as fit.
  # @return [Array(Integer, Integer, Integer, Integer)] size, per line, lines, how many are drawn (the rest: "+N")
  def self.creature_badge_fit(count, px, room_w, room_h)
    least = [CREATURE_BADGE_MIN, px].min
    size = least
    px.downto(least) do |sz|
      next unless [(room_w + 1) / (sz + 1), 0].max * [(room_h + 1) / (sz + 1), 1].max >= count

      size = sz
      break
    end
    per = [(room_w + 1) / (size + 1), 0].max
    lines = [(room_h + 1) / (size + 1), 1].max
    room = per * lines
    [size, per, lines, count > room ? [room - 1, 0].max : count]
  end

  # One creature: its icon, name, every status as an icon on the right and,
  # when there is room and the game reports it, a thin health bar. dx moves
  # the row into a second column.
  def self.creature_row(l, src, cr, y, h, opts, dx = 0)
    return l.concat(shift(creature_row([], src, cr, y, h, opts), dx, 0)) unless dx.zero?

    cw = opts[:col_w] || SUITE_W # the column's width
    if cr[:target]
      outlined(l, {}, 4, y, cw - 8, h, GOLD)
    end
    px = list_px(:creatures)
    dy = ((h - 1 - px) / 2.0).floor # icons centred in the row
    ty = y + ((h - row_px) / 2.0).floor # and the name
    color = cr[:dead] ? CAPTION : (cr[:target] ? GOLD : VALUE)
    if text_mode?
      # Text only: the name, then its statuses as words (the name gives up
      # room for them, down to 60% of the row).
      nx = 8
      name_w = [cw - 16, 0].max
      name_w -= hp_numbers(l, cr, opts[:hp_show], nx + name_w, ty, name_w)
      words = (cr[:statuses] || []).map { |wd| wd.to_s.tr('_', ' ') }.join(', ')
      room = words.empty? ? name_w - 2 : [name_w * 0.6, name_w - 6 - text_w(words, BODY_SIZE)].max
      shown = clip_w(cr[:name], room, BODY_SIZE)
      label(l, nx, ty, name_w, row_px - 1, shown, color, size: BODY_SIZE)
      sx = nx + text_w(shown, BODY_SIZE).ceil + 4
      if !words.empty? && sx < nx + name_w - 8
        label(l, sx, ty, nx + name_w - sx, row_px - 1, clip_w(words, nx + name_w - sx, BODY_SIZE), status_text, size: BODY_SIZE)
      end
    else
      nx = px + 12
      creature_face(l, src, cr, 8, y + dy, px + 1)
      all = cr[:badges] || []
      hpw = hp_numbers(l, cr, opts[:hp_show], cw - 6, ty, cw - nx - 8) # at the right end, the statuses before them
      bpx, per, _lines, keep = creature_badge_fit(all.size, px, cw - nx - 8 - 40 - hpw, h - 2)
      places = keep < all.size ? keep + 1 : keep # the last one says how many are left off
      down = places.positive? && per.positive? ? (places + per - 1) / per : 0 # lines in use, as even as they go
      across = down.positive? ? (places + down - 1) / down : 0
      # Never a negative width (the schema refuses the whole refresh).
      name_w = [cw - nx - 8 - hpw - (bpx + 1) * across, 0].max
      shown = clip_w(cr[:name], name_w - 2, BODY_SIZE)
      label(l, nx, ty, name_w, row_px - 1, shown, color, size: BODY_SIZE)
      liches = cr[:badge_lich] || []
      # The statuses straight after the name (a long name is clipped to leave them room).
      bx = nx + [text_w(shown, BODY_SIZE).ceil, name_w - 2].min + 4
      by = y + ((h - (bpx + 1) * down) / 2.0).floor + 1
      all.first(keep).each_with_index do |b, j|
        icon(l, src, b, bx + (bpx + 1) * (j % across), by + (bpx + 1) * (j / across), bpx, lich: liches[j])
      end
      if keep < all.size && across.positive?
        mx = bx + (bpx + 1) * (keep % across)
        more = "+#{all.size - keep}"
        mw = [text_w(more, BODY_SIZE).ceil + 2, cw - 4 - mx].min
        if mw >= 6
          label(l, mx, by + (bpx + 1) * (keep / across) + ((bpx - row_px) / 2.0).floor, mw, row_px - 1, more, status_text,
                size: BODY_SIZE, strong: true)
        end
      end
    end
    if opts[:hp] && cr[:hp] && name_w > 8
      cur, max = cr[:hp]
      frac = (cur.to_f / max).clamp(0.0, 1.0)
      l << { kind: :rectangle, mode: :fill, x: nx, y: ty + row_px - 1, w: name_w - 4, h: 1.5, color: track }
      if frac.positive?
        l << { kind: :rectangle, mode: :fill, x: nx, y: ty + row_px - 1, w: ((name_w - 4) * frac).round(1), h: 1.5, color: hp_color(frac) }
      end
    end
    words = (cr[:statuses] || []).join(', ')
    tip = "#{cr[:dead] ? 'loot' : 'target'} #{cr[:full] || cr[:name]}"
    tip += " - #{words}" unless words.empty?
    tip += " - #{cr[:hp][0]}/#{cr[:hp][1]} health" if cr[:hp]
    l << { kind: :region, key: cr[:dead] ? "loot_#{cr[:id]}" : "tgt_#{cr[:id]}", x1: 4, y1: y, x2: cw - 4, y2: y + h - 1,
           label: clip(tip, 200), activates: true }
  end

  # A heading count in words (text only): [one, more than one, short].
  COUNT_WORDS = { 'claw.creature' => %w[creature creatures crit], 'hazard.hazard' => %w[hazard hazards haz],
                  'skull.dead' => %w[dead dead dead], 'alien.alien' => %w[Empyrean Empyrean emp],
                  'saucer.saucer' => %w[skyship skyship ship] }.freeze

  # A count's words: "3 creatures", or short ("3 crit").
  def self.count_text(spec, n, short)
    one, more, brief = COUNT_WORDS.fetch(spec) { [spec.to_s.split('.').last] * 3 }
    "#{n} #{short ? brief : (n == 1 ? one : more)}"
  end

  # The heading's counts, from x up to right, as many as fit in order (all
  # creatures first): each an icon at the creature icon size and
  # its number, or in text only "3 creatures" (short words when the long
  # ones do not all fit, and smaller, down to 9, when those do not either).
  # head: the heading's height.
  def self.creature_counts(l, src, counts, x, y0, head, right)
    return if counts.empty? # (and no 0 / 0 for the size, with no room)

    px = list_px(:creatures)
    ty = y0 + (head - title_px) / 2
    room = right - x + 10
    wide = ->(short) { counts.sum { |spec, n, _| text_w(count_text(spec, n, short), BODY_SIZE) + 10 } }
    short = text_mode? && wide.(false) > room
    size = short && wide.(true) > room ? [BODY_SIZE * (room - 11 * counts.size) / (wide.(true) - 10 * counts.size), 9].max : BODY_SIZE
    counts.each_with_index do |(spec, n, tip), i|
      x0 = x
      if text_mode?
        text = count_text(spec, n, short)
        tw = text_w(text, size).ceil
        break if x + tw > right

        label(l, x, ty, tw + 2, title_px - 2, text, VALUE, size: size.round(2))
        x += tw
      else
        tw = text_w(n.to_s, BODY_SIZE).ceil
        break if x + px + 2 + tw > right

        icon(l, src, spec, x, y0 + (head - 2 - px) / 2, px)
        label(l, x + px + 2, ty, tw + 2, title_px - 2, n.to_s, VALUE, size: BODY_SIZE)
        x += px + 2 + tw
      end
      l << { kind: :region, key: "tip_count_#{i}", x1: x0, y1: y0, x2: x, y2: y0 + head - 2, label: tip } if tip
      x += 10
    end
  end

  # Its heading's text size: as large as asked while all the counts fit beside the title.
  def self.creatures_head_font(counts, w)
    return font_scale if font_scale <= 1

    room = w - 26
    text = with_font(1.0) do
      words = counts.sum { |spec, n, _| text_w(text_mode? ? count_text(spec, n, true) : n.to_s, BODY_SIZE) + 1 }
      (no_titles? ? 0 : text_w('CREATURES', CAP_SIZE, strong: true)) + chip_width('NOUN') + words
    end
    room -= counts.size * (text_mode? ? 10 : list_px(:creatures) + 13)
    [font_scale, [room / text, 1.0].max].min.floor(2)
  end

  # Down to its counts and bounty: each count on a line under the heading, then
  # the bounty and its button, so the part can be narrow. A part too low for
  # that has more of them on a line, then its usual heading, then smaller icons:
  # the counts always show.
  # @return [Hash] per: how many counts to a line (nil: in the heading), px: their icons, fits: whether it all does
  def self.creature_lines(c, w, h)
    counts = c[:counts] || []
    most = text_window?(:creatures) ? 0 : list_px(:creatures)
    return { per: 1, px: most, fits: true } if counts.empty?

    room = h - (no_head?('creatures') ? 0 : title_px) - creature_bounty_h(c, w)
    wide = ->(px) { in_window('creatures') { counts.map { |spec, n, _| creature_count_w(spec, n, text_mode? ? 1 : 2, px) }.max } }
    fit = ->(px) { (1..counts.size).find { |per| (w - 8) / per >= wide.(px) && cr_count_h(px) * (counts.size / per.to_f).ceil <= room } }
    per = fit.(most)
    return { per: per, px: most, fits: true } if per
    return { per: nil, px: most, fits: true } if creature_heading_fits?(c, w) && creatures_top(0, creatures_extra(c, w)) <= h

    least = [most, row_px].min
    px = most.step(least, -1).find(&fit) || least
    { per: fit.(px) || ((w - 8) / wide.(px)).clamp(1, counts.size), px: px, fits: fit.(px) ? true : false }
  end

  # The bounty's lines and button, right under each other.
  def self.creature_bounty_h(c, w) = cr_info(c[:lines], w).sum { |i| i[4] } + (c[:action] ? chip_h + 4 : 0)

  # Whether the bounty's button goes beside its words: where the part (h high; nil, not known) ends before a
  # button under them would, and the words keep at least half the width. top: where the words start.
  def self.creature_action_beside?(c, w, h, top, act_w, brief)
    return false unless c[:action] && h.to_i.positive? && !Array(c[:lines]).empty? && act_w + 6 <= w / 2

    under = if brief then top + cr_info(c[:lines], w).sum { |i| i[4] } + 2
            else top + (2 * in_window('creatures') { cr_line_h }) + creatures_extra(c, w)
            end
    under + chip_h > h
  end

  # Whether every count has room in the heading, at its smallest.
  def self.creature_heading_fits?(c, w)
    with_font(1.0) do
      at = [50, (8 + text_w('CREATURES', CAP_SIZE, strong: true)).ceil].max + chip_width('NOUN') + 6
      in_window('creatures') { at + (c[:counts] || []).sum { |spec, n, _| creature_count_w(spec, n, text_mode? ? 1 : 2, list_px(:creatures)) + 10 } - 10 <= w - 4 }
    end
  end

  # A count's words, as many as fit: "3 creatures", "3 crit", or 3 beside its icon.
  def self.creature_count_words(spec, n, short) = short == 2 && !text_mode? ? n.to_s : count_text(spec, n, short.positive?)
  def self.creature_count_w(spec, n, short, px) = (text_mode? ? 0 : px + 4) + text_w(creature_count_words(spec, n, short), BODY_SIZE).ceil + 2

  def self.creature_count_lines(l, src, counts, y0, w, per, px)
    high = cr_count_h(px)
    wide = (w - 8) / per
    short = (text_mode? ? [0, 1] : [0, 2]).find { |s| counts.all? { |spec, n, _| creature_count_w(spec, n, s, px) <= wide } } || 2
    counts.each_with_index do |(spec, n, tip), i|
      x = 4 + (wide * (i % per))
      y = y0 + (high * (i / per))
      tx = x + (text_mode? ? 0 : px + 4)
      icon(l, src, spec, x, y + ((high - px) / 2), px) unless text_mode?
      room = [x + wide - tx, 8].max
      label(l, tx, y + ((high - row_px) / 2), room, row_px, clip_w(creature_count_words(spec, n, short), room, BODY_SIZE), VALUE, size: BODY_SIZE)
      l << { kind: :region, key: "tip_count_#{i}", x1: x, y1: y, x2: x + wide, y2: y + high, label: tip } if tip
    end
    high * ((counts.size + per - 1) / per)
  end

  # The creatures heading, counts, the onslaught and bounty lines and the
  # rows, across w; with cols, the rows fill one 200 pixel column, then the next.
  # across: filled a row at a time, left to right (L6), else down each column.
  def self.creatures_layers(l, src, s, y0, opts, w: SUITE_W, cols: 1, scroll: nil, across: false)
    c = s[:creatures] || {}
    per, px = creature_lines(c, w, opts[:h].to_i).values_at(:per, :px) if opts[:brief]
    bare = no_head?('creatures') # its switch: no title, NAME / NOUN or counts in a heading, the rows have that room
    head = per && !bare ? title_px : cr_head_h
    noun = c[:names] == 'noun'
    bare || with_font(in_window('creatures') { creatures_head_font(per ? [] : c[:counts] || [], w) }) do
      section(l, y0, 'CREATURES', w: w, h: head)
      cx = no_titles? ? 4 : [50, (8 + text_w('CREATURES', CAP_SIZE, strong: true)).ceil].max
      ty = y0 + (head - title_px) / 2 # the title's line in the heading
      chip(l, src, cx, ty, chip_width('NOUN'), noun ? 'NOUN' : 'NAME', noun, key: 'cw_names',
                                                                             tip: noun ? 'Showing nouns only; click for full names' : 'Showing full names; click for nouns only', state: '') unless per && cx + chip_width('NOUN') > w - 4
      in_window('creatures') { creature_counts(l, src, c[:counts] || [], cx + chip_width('NOUN') + 6, y0, head, w - 4) } unless per
    end
    head += in_window('creatures') { creature_count_lines(l, src, c[:counts] || [], y0 + head, w, per, px) } if per
    act = c[:action]
    act_w = act ? [chip_width(act[0]), w - 8].min : 0
    # The onslaught and bounty lines, each wrapped onto as many lines as it needs.
    y = y0 + head
    info = cr_info(c[:lines], w)
    # A part too low for the button under the bounty's words has it beside them, at the right, and
    # the words wrap in what is left: low and wide, it all still shows.
    beside = creature_action_beside?(c, w, opts[:h], y0 + head, act_w, per ? true : false)
    tw = beside ? w - act_w - 6 : w
    info = cr_info(c[:lines], tw) if beside
    info.each do |texts, tone, spec, x, lh|
      color = tone == :gold ? GOLD : (tone == :dim ? CAPTION : VALUE)
      line_h, ipx = in_window('creatures') { [cr_line_h, cr_line_px] }
      in_window('creatures') { icon(l, src, spec, 4, y + ((line_h - ipx) / 2), ipx) if spec && !text_mode? && src[:prefix] }
      ty = y + (line_h - row_px) / 2 # the first line in the icon's middle
      texts.each_with_index { |t, j| label(l, x, ty + row_px * j, tw - 4 - x, row_px, t, color, size: BODY_SIZE) }
      y += lh
    end
    extra = creatures_extra(c, w)
    if act && beside
      chip(l, src, w - 4 - act_w, y0 + head + [(in_window('creatures') { cr_line_h } - chip_h) / 2, 0].max, act_w, act[0], act[2], key: act[2] ? 'cw_action' : nil, tip: act[1])
    elsif act
      chip(l, src, 4, per ? y + 2 : y0 + head + 2 * in_window('creatures') { cr_line_h } + extra, act_w, act[0], act[2], key: act[2] ? 'cw_action' : nil, tip: act[1])
    end
    return list_clamp('creatures', 0, 0) if opts[:brief] # BATTLE has the list

    rows = opts[:creatures]
    h = cr_h(opts[:creature_h])
    top = creatures_top(y0, extra)
    list = c[:list] || []
    low = fill_bottom?('creatures')
    # A live target on its own row over the rest, or under them when the list
    # starts at the bottom (it leaves the list; a dead one stays in it, to be looted).
    hero = c.fetch(:target_row, true) ? list.find { |cr| cr[:target] && !cr[:dead] } : nil
    base = top + h * rows # the list's bottom edge, when it starts there
    if hero
      th = target_row_h
      hy = low ? base - th : top
      card = (noun && hero[:noun] ? hero.merge(name: hero[:noun]) : hero).merge(hp_show: c[:hp_show])
      in_window('creatures') { target_row(l, src, card, hy, w) }
      if low then base -= th
      else top += th
      end
      rows = [rows - (th.to_f / h).ceil, 0].max
      list = list.reject { |cr| cr.equal?(hero) }
    end
    return if rows.zero?

    top = base - h * rows if low # the rows hug the bottom, whatever is left over goes above them
    cells = rows * cols
    col_w = opts[:col_w] || SUITE_W
    row_opts = opts.merge(hp_show: c[:hp_show]) # before the loop: c is a column number in it
    # Rows of cols across, or as one tall list down each column; the wheel moves a row at a time.
    placed, first, total = grid_place(list, cols, rows, !across, scroll_id: 'creatures', scroll: scroll)
    list_bar_for('creatures', l, w - 3, top, h * rows, first, rows, total) if scroll
    in_window('creatures') do
      placed.each do |cr, _, c, r|
        creature_row(l, src, noun && cr[:noun] ? cr.merge(name: cr[:noun]) : cr, top + h * view_row('creatures', r, rows), h, row_opts, col_w * c)
      end
    end
    if list.size > cells && !scroll
      label(l, col_w * (cols - 1) + 22, top + h * view_row('creatures', rows - 1, rows), col_w - 30, row_px - 1,
            "+#{list.size - cells + 1} more", CAPTION, size: BODY_SIZE)
    end
    label(l, 4, low ? base - row_px : top, col_w - 8, row_px, 'No creatures', CAPTION, size: BODY_SIZE) if list.empty? && !hero
  end

  # The onslaught and bounty lines (two at most), each wrapped to the part's
  # width w: [[its lines, tone, icon, text x, height], ...]. A line as tall
  # as its icon, and a text line more for each line it wraps onto.
  def self.cr_info(lines, w)
    line_h, ipx = in_window('creatures') { [cr_line_h, cr_line_px] }
    pics = in_window('creatures') { !text_mode? }
    Array(lines).first(2).map do |text, tone, spec|
      x = spec && pics ? 4 + ipx + 3 : 4
      texts = wrap_words(text, [w - 4 - x, 8].max, BODY_SIZE)
      [texts, tone, spec, x, line_h + row_px * (texts.size - 1)]
    end
  end

  # How much taller the wrapped lines make the heading than one line each.
  def self.cr_info_extra(lines, w) = cr_info(lines, w).sum { |i| i[4] } - Array(lines).first(2).size * in_window('creatures') { cr_line_h }

  # Text broken between words onto lines width wide; a word too long is clipped.
  def self.wrap_words(text, width, size)
    out = []
    text.to_s.split.each do |word|
      joined = out.empty? ? nil : "#{out[-1]} #{word}"
      joined && text_w(joined, size) <= width ? out[-1] = joined : out << word
    end
    (out.empty? ? [''] : out).map { |t| clip_w(t, width, size) }
  end
end

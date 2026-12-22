# The players and creatures lists.

module Lode
  def self.players_layers(l, src, s, y0, rows, w: SUITE_W, cols: 2, row_h: nil, filters: true, scroll: nil)
    p = s[:players] || {}
    section(l, y0, "PLAYERS #{p[:count]}", w: w)
    chips, dim = filters ? filter_chips(s) : [[], false]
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
    first = 0
    if scroll
      total = (list.size + cols - 1) / cols
      first = list_clamp('players', scroll, total - rows)
      shown = list[first * cols, cells] || []
      list_bar(l, w - 3, y0 + title_px, rows * row_h, first, rows, total)
    else
      shown = list.size > cells ? list.first(cells - 1) : list
    end
    in_window('players') do
      shown.each_with_index do |pc, i|
        x = 4 + cw * (i % cols)
        y = y0 + title_px + row_h * (i / cols)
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
        l << { kind: :region, key: "pc_#{first * cols + i}", x1: x, y1: y, x2: x + cw - 4, y2: y + row_h - 1, label: pc[:tip] }
      end
    end
    if list.size > cells && !scroll
      label(l, 4 + cw * (cols - 1), y0 + title_px + row_h * (rows - 1), cw - 4, row_h - 1, "+#{list.size - cells + 1} more", CAPTION,
            size: BODY_SIZE)
    end
    label(l, 4, y0 + title_px, w - 8, row_px, 'Nobody else here', CAPTION, size: BODY_SIZE) if list.empty?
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

  def self.target_row(l, src, cr, y, w)
    h = target_row_h
    outlined(l, {}, 4, y, [w - 8, 0].max, h - 1, GOLD)
    if text_mode?
      nx = 10
      tw = [w - nx - 8, 0].max
      label(l, nx, y + 2, tw, row_px - 1, clip_w(cr[:name], tw, BODY_SIZE), GOLD, size: BODY_SIZE, strong: true)
      words = (cr[:statuses] || []).map { |wd| wd.to_s.tr('_', ' ') }.join(', ')
      label(l, nx, y + 2 + row_px, tw, row_px - 1, clip_w(words.empty? ? 'no statuses' : words, tw, BODY_SIZE),
            words.empty? ? CAPTION : status_text, size: BODY_SIZE)
      bar_y = y + h - 4
    else
      # A very narrow part shrinks the portrait so the name keeps some room.
      ipx = [[w - 96, 16].max, TARGET_PX].min
      icon(l, src, cr[:icon], 9, y + ((h - 2 - ipx) / 2.0).floor, ipx)
      nx = 9 + ipx + 8
      tw = [w - nx - 8, 0].max
      label(l, nx, y + 3, tw, row_px - 1, clip_w(cr[:name], tw, BODY_SIZE), GOLD, size: BODY_SIZE, strong: true)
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
        color = frac > 0.5 ? rgb(84, 168, 148) : (frac > 0.25 ? rgb(224, 154, 30) : rgb(214, 72, 80))
        l << { kind: :rectangle, mode: :fill, x: nx, y: bar_y, w: (bw * frac).round(1), h: 3, color: color }
      end
    end
    words = (cr[:statuses] || []).join(', ')
    tip = "your target: #{cr[:full] || cr[:name]}"
    tip += " - #{words}" unless words.empty?
    tip += " - #{cr[:hp][0]}/#{cr[:hp][1]} health" if cr[:hp]
    l << { kind: :region, key: "tgt_#{cr[:id]}", x1: 4, y1: y, x2: [w - 4, 5].max, y2: y + h - 2, label: clip(tip, 200),
           activates: true }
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
      icon(l, src, cr[:icon], 8, y + dy, px + 1)
      badges = (cr[:badges] || []).first(opts[:badges])
      # Big icons in a narrow column: shed badges that no longer fit, and never
      # hand the page a negative width (the schema refuses the whole refresh).
      badges.pop while badges.any? && cw - nx - 8 - (px + 1) * badges.size < 40
      name_w = [cw - nx - 8 - (px + 1) * badges.size, 0].max
      shown = clip_w(cr[:name], name_w - 2, BODY_SIZE)
      label(l, nx, ty, name_w, row_px - 1, shown, color, size: BODY_SIZE)
      liches = cr[:badge_lich] || []
      # The statuses straight after the name (a long name is clipped to leave them room).
      bx = nx + [text_w(shown, BODY_SIZE).ceil, name_w - 2].min + 4
      badges.each_with_index do |b, j|
        icon(l, src, b, bx + (px + 1) * j, y + dy + 1, px, lich: liches[j])
      end
    end
    if opts[:hp] && cr[:hp] && name_w > 8
      cur, max = cr[:hp]
      frac = (cur.to_f / max).clamp(0.0, 1.0)
      l << { kind: :rectangle, mode: :fill, x: nx, y: ty + row_px - 1, w: name_w - 4, h: 1.5, color: track }
      if frac.positive?
        color = frac > 0.5 ? rgb(84, 168, 148) : (frac > 0.25 ? rgb(224, 154, 30) : rgb(214, 72, 80))
        l << { kind: :rectangle, mode: :fill, x: nx, y: ty + row_px - 1, w: ((name_w - 4) * frac).round(1), h: 1.5, color: color }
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

  # The creatures heading, counts, the onslaught and bounty lines and the
  # rows, across w; with cols, the rows fill one 200 pixel column, then the next.
  # across: filled a row at a time, left to right (L6), else down each column.
  def self.creatures_layers(l, src, s, y0, opts, w: SUITE_W, cols: 1, scroll: nil, across: false)
    c = s[:creatures] || {}
    head = cr_head_h
    noun = c[:names] == 'noun'
    with_font(in_window('creatures') { creatures_head_font(c[:counts] || [], w) }) do
      section(l, y0, 'CREATURES', w: w, h: head)
      cx = no_titles? ? 4 : [50, (8 + text_w('CREATURES', CAP_SIZE, strong: true)).ceil].max
      ty = y0 + (head - title_px) / 2 # the title's line in the heading
      chip(l, src, cx, ty, chip_width('NOUN'), noun ? 'NOUN' : 'NAME', noun, key: 'cw_names',
                                                                             tip: noun ? 'Showing nouns only; click for full names' : 'Showing full names; click for nouns only')
      in_window('creatures') { creature_counts(l, src, c[:counts] || [], cx + chip_width('NOUN') + 6, y0, head, w - 4) }
    end
    act = c[:action]
    act_w = act ? [chip_width(act[0]), w - 8].min : 0
    (c[:lines] || []).first(2).each_with_index do |(text, tone, spec), i|
      color = tone == :gold ? GOLD : (tone == :dim ? CAPTION : VALUE)
      lh, ipx = in_window('creatures') { [cr_line_h, cr_line_px] }
      y = y0 + head + lh * i
      x = 4
      in_window('creatures') do
        if spec && !text_mode? && src[:prefix]
          icon(l, src, spec, x, y + ((lh - ipx) / 2), ipx)
          x += ipx + 3
        end
      end
      y += (lh - row_px) / 2 # the text in the line's middle
      line = [font_scale, [(w - 4 - x) * font_scale / [text_w(text, BODY_SIZE), 1].max, 1.0].max].min.floor(2)
      with_font(font_scale > 1 ? line : font_scale) do
        label(l, x, y, w - 4 - x, row_px, clip_w(text, w - 4 - x, BODY_SIZE), color, size: BODY_SIZE)
      end
    end
    chip(l, src, 4, y0 + head + 2 * in_window('creatures') { cr_line_h }, act_w, act[0], act[2], key: act[2] ? 'cw_action' : nil, tip: act[1]) if act
    rows = opts[:creatures]
    h = cr_h(opts[:creature_h])
    top = creatures_top(y0)
    list = c[:list] || []
    # A live target on its own row over the rest (it leaves the list; a dead
    # one stays in it, to be looted).
    hero = c.fetch(:target_row, true) ? list.find { |cr| cr[:target] && !cr[:dead] } : nil
    if hero
      in_window('creatures') { target_row(l, src, noun && hero[:noun] ? hero.merge(name: hero[:noun]) : hero, top, w) }
      th = target_row_h
      top += th
      rows = [rows - (th.to_f / h).ceil, 0].max
      list = list.reject { |cr| cr.equal?(hero) }
    end
    return if rows.zero?

    cells = rows * cols
    col_w = opts[:col_w] || SUITE_W
    if scroll && across
      # Rows of cols across, the wheel moving a row at a time.
      total = (list.size + cols - 1) / cols
      first = list_clamp('creatures', scroll, total - rows)
      placed = (list[first * cols, cells] || []).each_with_index.map { |cr, i| [cr, i % cols, i / cols] }
      list_bar(l, w - 3, top, h * rows, first, rows, total)
    elsif scroll
      # As one tall list in cols columns, rows of it in view.
      per = [rows, (list.size + cols - 1) / cols].max
      first = list_clamp('creatures', scroll, per - rows)
      placed = (0...cols).flat_map { |c| (0...rows).map { |r| [list[c * per + first + r], c, r] } }
      placed.reject! { |cr, c, r| cr.nil? || first + r >= per || c * per + first + r >= list.size }
      list_bar(l, w - 3, top, h * rows, first, rows, per)
    else
      shown = list.size > cells ? list.first(cells - 1) : list
      placed = shown.each_with_index.map { |cr, i| [cr, i / rows, i % rows] }
    end
    in_window('creatures') do
      placed.each do |cr, c, r|
        creature_row(l, src, noun && cr[:noun] ? cr.merge(name: cr[:noun]) : cr, top + h * r, h, opts, col_w * c)
      end
    end
    if list.size > cells && !scroll
      label(l, col_w * (cols - 1) + 22, top + h * (rows - 1), col_w - 30, row_px - 1, "+#{list.size - cells + 1} more", CAPTION,
            size: BODY_SIZE)
    end
    label(l, 4, top, col_w - 8, row_px, 'No creatures', CAPTION, size: BODY_SIZE) if list.empty? && !hero
  end
end

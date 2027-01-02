# Removing and moving a hotbar's buttons.

module Lode
  # --- removing and moving a hotbar's buttons ----------------------------------
  # Kept per bar: the order you made and the buttons you removed, by region
  # key. A button not in the order yet (a spell just learned) sits after the
  # one it usually follows. Spells move within their own heading.
  HOT_LISTS = { 'hotbar' => { order: 'hot-order', hidden: 'hot-hidden', favorites: 'hot-favorites' }, 'hotmagic' => { order: 'hot-magic-order', hidden: 'hot-magic-hidden', favorites: 'hot-magic-favorites' } }.freeze
  HOT_REGIONS = %w[hot_kill hot_sacrifice hot_stance_1 hot_stance_2 hot_skin hot_loot hot_room].freeze
  HOT_EMPTY = 'Every button is removed. Right-click here to bring them back'.freeze
  HOT_MOVE_WAIT = 20 # seconds "click the place" waits

  def self.hot_list(bar, what, list = settings[HOT_LISTS.dig(bar, what)])
    list.is_a?(Array) ? list.map(&:to_s).grep(HOT_OWN_RX[bar]).uniq : []
  end

  def self.hot_list_save(bar, what, list)
    settings[HOT_LISTS.dig(bar, what)] = list.empty? ? nil : list
    save_settings
  end

  def self.hot_sorted(usual, order)
    return usual if order.empty?

    out = order & usual
    usual.each_with_index do |k, i|
      next if out.include?(k)

      before = usual[0...i].reverse.find { |o| out.include?(o) }
      out.insert(before ? out.index(before) + 1 : 0, k)
    end
    out
  end

  # The bar's buttons in their usual order, by heading.
  def self.hot_groups(bar)
    return [hot_fav_row] if bar == 'hotfav'

    mine = hot_added(hot_own(bar))
    favorites = hot_favs_out(bar)
    rows = if bar == 'hotbar' then [HOT_REGIONS + mine, *Array(@hot_moves).map { |g| g[:list].map { |mv| mv[:key] } }]
           else Array(@hot_known).map { |_, list| list.map { |s| "hot_s_#{s[:num]}" } } + [mine]
           end
    rows.map { |r| r - favorites }
  end

  # The bar's favorites while FAVORITES shows them (off the bar then), else none.
  def self.hot_favs_out(bar) = @hot_fav_on ? hot_list(bar, :favorites) : []

  # FAVORITES in its order: the magic bar's spells and buttons, then the hotbar's, or as you moved them.
  def self.hot_fav_row
    spells = Array(@hot_known).flat_map { |_, list| list.map { |s| "hot_s_#{s[:num]}" } } + hot_added(hot_own('hotmagic'))
    usual = hot_sorted(hot_favorites(spells), hot_list('hotmagic', :order))
    usual += hot_sorted(hot_favorites(hot_physical, 'hotbar'), hot_list('hotbar', :order))
    hot_sorted(usual, hot_fav_order)
  end

  def self.hot_fav_order = hot_names_kept('hot-favorites-order').select { |r| hot_bar_of(r) }.uniq

  # The bar a button is on: a favorite is on FAVORITES while that shows.
  def self.hot_at(region)
    bar = hot_bar_of(region)
    bar && hot_favs_out(bar).include?(region) ? 'hotfav' : bar
  end

  # The button's heading as you arranged it, without those removed.
  def self.hot_row(bar, region)
    group = hot_groups(bar).find { |g| g.include?(region) }
    return [] unless group

    group = hot_sorted(group, hot_list(bar, :order)) unless bar == 'hotfav'
    group - hot_list('hotbar', :hidden) - hot_list('hotmagic', :hidden)
  end

  def self.hot_ends_of(bar, region)
    row = hot_row(bar, region)
    { first: row.first == region, last: row.last == region }
  end

  # The button takes the place's spot; those between shift along.
  def self.hot_place_at(bar, region, place)
    row = bar == 'hotfav' ? hot_fav_row : []
    if row.include?(region)
      at = row.index(place) or return false
      row.delete(region)
      row.insert(at, region)
      settings['hot-favorites-order'] = row + (hot_fav_order - row)
      save_settings
      return true
    end
    order = hot_list(bar, :order)
    groups = hot_groups(bar).map { |g| hot_sorted(g, order).dup }
    row = groups.find { |g| g.include?(region) && g.include?(place) } or return false
    at = row.index(place)
    row.delete(region)
    row.insert(at, region)
    # Those out of sight (a spell not known just now) keep their place in the list.
    kept = order - groups.flatten
    hot_list_save(bar, :order, groups.flatten + kept)
    true
  end

  def self.hot_shift(region, by)
    bar = hot_at(region) or return
    row = hot_row(bar, region)
    i = row.index(region) or return
    to = i + (by.to_i.negative? ? -1 : 1)
    hot_place_at(bar, region, row[to]) if to.between?(0, row.size - 1)
  end

  # Move to...: the next button clicked on the bar is the place.
  def self.hot_move(region)
    bar = hot_at(region) or return
    @hot_moving = { bar: bar, region: region, until: l6_now + HOT_MOVE_WAIT, name: hot_name(hot_bar_of(region), region) }
  end

  # The move waiting on this bar, as the page shows it, or nil.
  def self.hot_moving(bar)
    mv = @hot_moving
    return unless mv && mv[:bar] == bar

    @hot_moving = nil if l6_now > mv[:until]
    @hot_moving&.slice(:region, :name)
  end

  def self.hot_put(bar, place)
    region = @hot_moving[:region]
    @hot_moving = nil
    return if region == place # itself: never mind

    msg 'A button moves within its own heading.' unless hot_place_at(bar, region, place)
  end

  def self.hot_remove(region)
    bar = hot_bar_of(region) or return
    @hot_moving = nil if @hot_moving && @hot_moving[:region] == region # a move of it was waiting for its place
    hot_list_save(bar, :hidden, hot_list(bar, :hidden) | [region])
    msg "#{hot_name(bar, region)} is off the bar. Right-click the bar, Removed buttons, to bring it back."
  end

  # region, or a bar for all of its own.
  def self.hot_restore(what)
    if HOT_BARS.include?(what)
      return hot_list_save(what, :hidden, [])
    end

    bar = hot_bar_of(what) or return
    hot_list_save(bar, :hidden, hot_list(bar, :hidden) - [what])
  end

  def self.hot_name(bar, region)
    own = hot_own(bar).dig(region, :text)
    num = region[/\Ahot_s_(\d+)\z/, 1]
    spell = num && Array(@hot_known).flat_map(&:last).find { |s| s[:num].to_s == num }
    own ||= hot_own(bar).dig(region, :command) if hot_new?(region)
    own || (spell ? "#{num} #{spell[:name]}" : hot_usual(region)[0])
  end

  # The hotbars in a part: itself, or those in a panel of yours.
  def self.hot_bars_in(part)
    return ['hotmagic'] if HOT_SPLITS.include?(part) # a circle of the magic bar's: what that bar shows and holds
    return [part] if HOT_PARTS.include?(part)

    (Array((own_panels.find { |p| p['id'] == part } || {})['parts']) & HOT_PARTS).map { |bar| HOT_SPLITS.include?(bar) ? 'hotmagic' : bar }.uniq
  end

  # What was removed, for the menus: [[bar, [[region, name], ...]], ...].
  def self.hot_removed(bars)
    bars.filter_map do |bar|
      gone = HOT_BARS.flat_map { |b| hot_list(b, :hidden) }.select { |r| hot_at(r) == bar } # a favorite of the hotbar's was on the magic one
      gone = hot_sorted(gone.sort_by { |r| [r[/\d+/].to_i, r] }, hot_groups(bar).flatten)
      [bar, gone.map { |r| [r, hot_name(hot_bar_of(r), r)] }] unless gone.empty?
    end
  end

  # go: a command as the proc that sends it.
  def self.hot_removed_menu(b, removed, go)
    Array(removed).each do |bar, gone|
      b.instance_exec do
        group(key: "gone_#{bar}", menu: :submenu, label: "Removed buttons (#{gone.size})") do
          button(key: 'all', label: 'Bring them all back', on: { activate: go.([:hot_restore, bar]) })
          divider(key: 'd_all')
          gone.each { |region, name| button(key: region, label: name[0, 60], on: { activate: go.([:hot_restore, region]) }) }
        end
      end
    end
  end

  def self.hot_title(usual, st) = st[:moving] ? "CLICK WHERE #{st[:moving][:name].upcase} GOES" : usual

  # The button as its bar shows it; the one being moved stands out.
  def self.hot_held(button, st)
    button = button.merge(look: st[:look]) if st[:look]
    st[:moving] && st[:moving][:region] == button[:key] ? button.merge(lit: true, dim: false, cooling: false) : button
  end

  # An icon tile: the picture, in a gold ring while the spell runs, and a short
  # line under it (the number or the word, and the time left). The name is in its tip.
  def self.hot_px(bar) = font_scale > 1 ? (window_px(bar) * font_scale).round : window_px(bar)
  def self.hot_cap_h = (13 * [font_scale, 1.0].max).ceil

  def self.hot_tile(bar, look = nil)
    least = look && !look[:captions] ? '00m' : '0000 00m'
    [[hot_px(bar) + 10, text_w(least, CAP_SIZE, strong: true).ceil + 6].max, hot_px(bar) + 10 + hot_cap_h]
  end

  # How tall a button of the bar is, and where the nth goes.
  def self.hot_tall(bar) = text_window?(bar) ? hot_h : hot_tile(bar)[1]

  def self.hot_place(bar, index, w, top, look = nil, count = nil)
    return hot_slot(index, w, top, bar, count) if text_window?(bar)

    tw, th = hot_tile(bar, look)
    cols = [(w - 4) / (tw + 4), 1].max
    c, r = hot_cell(bar, index, cols, count)
    [4 + (tw + 4) * c, top + (th + 4) * r, tw]
  end

  # One button in the bar's mode: hot_button for text, else a tile.
  # b: { key:, top:, cap: (a tile's shorter name), under:, tip:, art:, kind:, lit:, dim:, cooling:, time:, end_ms: }
  def self.hot_draw(l, src, bar, b, x, y, w)
    edge = HOT_KINDS[b[:kind]] unless window_mono?(bar)
    unless b[:kind] && !text_window?(bar)
      return hot_button(l, x, y, w, b[:key], b[:top], b[:under], b[:tip], edge: edge, lit: b[:lit], dim: b[:dim], cooling: b[:cooling],
                                                                         time: b[:time], end_ms: b[:end_ms])
    end

    px = hot_px(bar)
    h = hot_tile(bar)[1]
    show = b[:look] || { captions: true }
    faded = b[:dim] || b[:cooling]
    # On its part's own background, or the color you picked for the bar's buttons. At most six
    # layers a button: a full magic bar has to fit one canvas.
    look = icon_sizes.fetch(bar)
    back = (!look[:tile] && Thread.current[:lode_back]) || look[:back] || BG
    light = back.values_at(:r, :g, :b).zip([0.299, 0.587, 0.114]).sum { |c, k| c * k } > 140
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: h, color: back } if look[:tile]
    lit = b[:lit] && !b[:cooling] # running, if too costly to cast again just now
    at = lit ? (px * 0.86).round : px # room for the ring
    ax = x + (w - at) / 2
    ay = y + 5 + (px - at) / 2
    _, slug, spec = HOT_ART[b[:art]] || HOT_ART[:magic]
    if src[:prefix]
      ink = HOT_USE_LINES[b[:use]] unless window_mono?(bar)
      ink = ink ? rgb(*(light ? ink.map { |c| (c * 0.55).round } : ink)) : (light ? rgb(18, 20, 26) : MONO_INK)
      if slug && !b[:drawn]
        in_window(bar) { icon(l, src, spec, ax, ay, at, lich: slug, ink: ink) }
      else
        drawn = (b[:drawn] || spec).split('.').first
        pic = HotArt.url(src, drawn, gray: window_mono?(bar))
        drawn = HOT_PLAIN[:macro].split('.').first if pic.nil? && drawn.start_with?(CustomArt::PRE) # (deleted a moment ago)
        l << { kind: :image, src: pic || src[:prefix] + Line.file_name(drawn), x: ax, y: ay, w: at, h: at }
        l.last[:tint] = ink unless pic
      end
      l.last[:opacity] = 0.38 if faded
    end
    if lit && src[:prefix]
      l << { kind: :image, src: src[:prefix] + Line.file_name('ring'), x: x + (w - px) / 2 - 4, y: y + 1, w: px + 8, h: px + 8, tint: light ? rgb(150, 100, 0) : GOLD }
    end
    # A cooldown's time always, a running spell's as it nears its end.
    timed = (b[:time] || b[:end_ms]) && (b[:cooling] || !b[:long] || show[:times])
    tw = timed ? text_w('00m', CAP_SIZE, strong: true).ceil + 2 : 0
    cy = y + px + 9
    named = show[:captions]
    if named
      label(l, x + 2, cy, w - 4 - tw, hot_cap_h, clip_w(b[:cap] || b[:top], w - 4 - tw, CAP_SIZE, strong: true), faded ? (light ? rgb(60, 64, 74, 0.7) : rgb(150, 158, 172, 0.7)) : (light ? rgb(18, 20, 26) : VALUE),
            align: timed ? :start : :center, size: CAP_SIZE, strong: true)
      l.last[:under] = true # the first to go on a bar too full for one canvas
    end
    if timed
      tx, tw = named ? [x + w - tw - 2, tw] : [x + 1, w - 2]
      label(l, tx, cy, tw, hot_cap_h, b[:end_ms] ? ' ' : b[:time], hot_time_color(b[:cooling], light), align: named ? :end : :center, size: CAP_SIZE, strong: true)
      l.last[:countdown] = { end: b[:end_ms], format: 'compact' } if b[:end_ms]
    end
    l << { kind: :region, key: b[:key], x1: x, y1: y, x2: x + w, y2: y + h, label: clip(hot_spoken(b[:cap] || b[:top], b[:tip]), 120), activates: true }
  end

  def self.hotbar_layers(l, src, st, w)
    st ||= {}
    top = hot_top(l, 'hotbar', st, w)
    buttons = hotbar_buttons(st)
    moves = Array(st[:moves])
    return label(l, 4, top, w - 8, row_px, clip_w(HOT_EMPTY, w - 8, BODY_SIZE), CAPTION, size: BODY_SIZE) if buttons.empty? && moves.empty?

    own = st[:own] || {}
    blocks = moves.map { |g| [g, g[:buttons].map { |b| hot_held(hot_mine(b, own[b[:key]]), st) }] }
    blocks.unshift([nil, buttons]) unless buttons.empty?
    y = top
    hot_shelves(blocks.map { |g, bs| hot_block_w(g, bs, st) }, w).each do |row|
      row = row.map { |i, x, bw| [*blocks[i], x, bw] }
      titled = row.any?(&:first)
      y = row.map do |g, bs, x, bw|
        part = []
        at = g ? hot_heading(part, g, "hot_b_#{g[:id]}", y, bw) : y + (titled ? row_px : 0) # its buttons level with the others'
        foot = hot_spread(part, src, 'hotbar', bs, st, at, bw) + (g ? 2 : 0)
        l.concat(shift(part, x, 0))
        foot
      end.max
    end
    hot_thin(l)
  end

  HOT_GAP = 14 # between two of the hotbar's sections side by side

  # How wide a section of the hotbar is with its buttons in one row.
  def self.hot_block_w(group, buttons, st)
    each = text_window?('hotbar') ? (HOT_W * [font_scale, 1.0].max).round + 4 : hot_tile('hotbar', st[:look])[0] + 4
    title = group ? text_w("00 #{group[:title]} (000)", CAP_SIZE, strong: true).ceil + 12 : 0
    [(each * buttons.size) + (text_window?('hotbar') ? 8 : 4), title].max
  end

  # The hotbar's sections in rows, side by side while the next one still fits:
  # [[index, x, width], ...] a row. One on a row of its own has all of it.
  def self.hot_shelves(widths, w)
    rows = []
    x = 0
    widths.each_with_index do |bw, i|
      if rows.empty? || x + bw > w
        rows << []
        x = 0
      end
      rows.last << [i, x, bw]
      x += bw + HOT_GAP
    end
    rows.each { |row| row[0][2] = w if row.size == 1 }
  end

  # A sorcerer's SACRIFICE: takes shadow essence from your target. Dimmed with no target, or when you can hold no more.
  def self.hot_sacrifice_button(target, essence)
    full = essence >= ESSENCE_MOST
    held = "essence #{essence}/#{ESSENCE_MOST}"
    { key: 'hot_sacrifice', top: 'SACRIFICE', under: full ? "full #{essence}/#{ESSENCE_MOST}" : held, kind: :attack, art: :ghost, drawn: 'sacrifice.debuff', dim: target.nil? || full,
      tip: "#{target ? "Sacrifice #{target}" : 'Sacrifice your target'}: shadow essence #{essence} of #{ESSENCE_MOST}#{', you can hold no more' if full}" }
  end

  # The hotbar's usual row and the buttons you added, as they come.
  def self.hot_usual_row(st)
    corpse = st[:corpse]
    body = corpse || 'nothing dead here'
    buttons = [{ key: 'hot_kill', top: 'KILL', under: st[:target] || 'no target', kind: :attack, art: :claws, drawn: 'kill.debuff', dim: st[:target].nil?,
                 tip: st[:target] ? "Attack #{st[:target]}: kill" : 'Attack your target: kill' }]
    buttons << hot_sacrifice_button(st[:target], st[:essence]) if st[:essence]
    Array(st[:stances]).each_with_index do |s, i|
      now = s == st[:stance]
      buttons << { key: "hot_stance_#{i + 1}", top: s.upcase, cap: HOT_STANCE_CAPS[s], under: now ? 'your stance' : 'stance', kind: :ward, art: HOT_STANCE_ART[s], drawn: HOT_STANCE_DRAWN[s], lit: now,
                   tip: "#{now ? 'You are in this stance' : "stance #{s}"}. Right-click to pick another for this button" }
    end
    buttons << { key: 'hot_skin', top: 'SKIN', under: body, kind: :help, art: :knife, drawn: 'skin.stun', dim: corpse.nil?,
                 tip: corpse ? "Skin #{corpse}" : 'Skin the creature you killed' }
    buttons << { key: 'hot_loot', top: 'LOOT', under: body, kind: :boost, art: :chest, drawn: 'loot.stun', dim: corpse.nil?,
                 tip: corpse ? "Loot #{corpse}" : 'Loot the creature you killed' }
    buttons << { key: 'hot_room', top: 'LOOT ROOM', cap: 'LOOT ALL', under: 'everything', kind: :boost, art: :broom, drawn: 'loot_all.stun', tip: 'Loot everything here: loot room' }
    own = st[:own] || {}
    buttons.concat(hot_added(own).map { |k| hot_blank(k, own[k]) })
  end

  def self.hotbar_buttons(st)
    own = st[:own] || {}
    by = hot_usual_row(st).to_h { |b| [b[:key], b] }
    (hot_sorted(by.keys, Array(st[:order])) - Array(st[:hidden])).map { |k| hot_held(hot_mine(by[k], own[k]), st) }
  end

  # FAVORITES: { buttons: [...], own:, keys:, moving:, look: }, or { none: why }.
  HOT_FAV_EMPTY = 'No favorites yet. Right-click a button on the Hotbar or Magic hotbar: Add to favorites'.freeze
  def self.hotfav_state(l6)
    @hot_fav_on = part_on_board?(l6, 'hotfav')
    return nil unless part_read?(l6, 'hotfav')

    hot_moves_known unless hot_list('hotbar', :favorites).empty?
    circles = HOT_CIRCLES[Stats.prof.to_s]
    known = circles ? hot_known(circles) : []
    keys = hot_fav_row - hot_list('hotbar', :hidden) - hot_list('hotmagic', :hidden)
    return { none: HOT_FAV_EMPTY } if keys.empty?

    times = hot_times
    mana = Char.mana.to_i
    by = known.flat_map(&:last).to_h { |sp| ["hot_s_#{sp[:num]}", sp] }
    own = hot_own('hotbar').merge(hot_own('hotmagic'))
    physical = safely('favorites', {}) { hot_physical_buttons(keys.select { |k| hot_bar_of(k) == 'hotbar' }) }
    buttons = keys.filter_map do |k|
      if by[k] then hot_spell_button(hot_spell(by[k], times, mana))
      elsif hot_bar_of(k) == 'hotbar' then physical[k]
      elsif own[k] then hot_blank(k, own[k])
      end
    end
    return { none: HOT_FAV_EMPTY } if buttons.empty?

    { buttons: buttons, own: own, keys: hot_key_names, moving: hot_moving('hotfav'), look: hot_look('hotfav') }
  end

  def self.hotfav_layers(l, src, st, w)
    st ||= {}
    y = hot_top(l, 'hotfav', st, w)
    return label(l, 4, y, w - 8, row_px, clip_w((st[:none] || HOT_FAV_EMPTY).to_s, w - 8, BODY_SIZE), CAPTION, size: BODY_SIZE) unless st[:buttons]

    own = st[:own] || {}
    hot_spread(l, src, 'hotfav', st[:buttons].map { |b| hot_held(hot_mine(b, own[b[:key]]), st) }, st, y, w)
    hot_thin(l)
  end

  # A spell's button, from what hot_spell says of it.
  def self.hot_spell_button(s)
    { key: "hot_s_#{s[:num]}", top: s[:num].to_s, under: s[:name], tip: hot_tip(s), kind: s[:kind], lit: s[:on] && !s[:cooling], long: s[:long],
      art: HOT_SPELL_ART[s[:num]] || HOT_KIND_ART[s[:kind]], drawn: HOT_SPELL_DRAWN[s[:num]] || HOT_KIND_DRAWN[s[:kind]], dim: s[:poor], cooling: s[:cooling], time: s[:time], end_ms: s[:end_ms], flash: s[:flash] }
  end

  # part: the magic bar, or one of its circles as a bar of its own (its heading is its title, its icons its own size).
  def self.hotmagic_layers(l, src, st, w, part = 'hotmagic')
    st ||= {}
    y = part == 'hotmagic' || st[:moving] ? hot_top(l, 'hotmagic', st, w) : 2
    return label(l, 4, y, w - 8, row_px, clip_w(st[:none].to_s, w - 8, BODY_SIZE), CAPTION, size: BODY_SIZE) unless st[:groups]

    st[:groups].each do |g|
      y = hot_heading(l, g, "hot_c_#{g[:id]}", y, w)
      buttons = g[:spells].map { |s| hot_spell_button(s) }
      own = st[:own] || {}
      buttons += Array(g[:mine]).filter_map { |k| own[k] && hot_blank(k, own[k]) }
      y = hot_spread(l, src, part, buttons.map { |b| hot_held(hot_mine(b, own[b[:key]]), st) }, st, y, w) + 2
    end
    hot_thin(l)
  end
end

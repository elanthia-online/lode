# AS, CS, DS and TD.

module Lode
  # --- the AS/CS/DS/TD part (L6) ---------------------------------------------
  # The game's own numbers (LodeCombatStats) per stat: Average (of the
  # last combat rolls that showed it, in the stance held now) and Current
  # (COMBAT OFFENSE / DEFENSE for that stance). Its right-click menu picks
  # Average, Current or both, and with both, each stat's two together or
  # all the averages then all the current (settings combat-show and
  # combat-order, also --combat-show= / --combat-order=). Narrow, the blocks
  # stagger down one column: name, caption, value under it. Wider, they flow
  # into side-by-side columns. Names are the timers' shorthand (pAS, bDS,
  # elemTD) unless every long name fits, or always by a switch, which also
  # lets more columns into a row; another switch draws a line between the
  # stats (combat-short, combat-lines). REFRESH asks now; the caption beside
  # it says how old the reading is. The id stays 'bonuses' so saved layouts
  # keep its place.
  COMBAT_SIDE_W = 190 # a column this wide shows a stat's two values side by side
  COMBAT_SHORT_W = 120 # the same with shorthand names asked for: more columns in a row
  COMBAT_LINE_GAP = 4 # room for a line between two stats of a column
  COMBAT_SWITCHES = { 'combat-head' => 'REFRESH and how old the reading is', 'combat-stance' => 'The stance line (Offensive: AS 100% / DS 0%)',
                      'combat-short' => 'Shorthand names always (pAS, bDS, elemTD)', 'combat-lines' => 'A line between each stat' }.freeze
  COMBAT_USUAL = { 'combat-head' => true, 'combat-stance' => true }.freeze # the switches that start on

  def self.combat_switch?(key) = settings[key].nil? ? COMBAT_USUAL[key] == true : settings[key] == true
  COMBAT_CAPTIONS = %w[Average Current].freeze
  COMBAT_SHOWS = %w[both average current].freeze
  COMBAT_ORDERS = %w[together grouped].freeze
  COMBAT_SHOW_NAMES = { 'both' => 'Average and current', 'average' => 'Average only', 'current' => 'Current only' }.freeze
  COMBAT_ORDER_NAMES = { 'together' => "Each stat's two together", 'grouped' => 'All averages, then all current' }.freeze

  def self.combat_show = COMBAT_SHOWS.include?(settings['combat-show']) ? settings['combat-show'] : 'both'
  def self.combat_order = COMBAT_ORDERS.include?(settings['combat-order']) ? settings['combat-order'] : 'together'

  # The right-click menu's picks (and --combat-show= / --combat-order=).
  def self.combat_set(key, value)
    if COMBAT_SWITCHES.key?(key.to_s)
      settings[key.to_s] = value == :flip ? !combat_switch?(key.to_s) : value == true
      return save_settings
    end
    list = { 'combat-show' => COMBAT_SHOWS, 'combat-order' => COMBAT_ORDERS }[key.to_s]
    return unless list&.include?(value.to_s)

    settings[key.to_s] = value.to_s
    save_settings
  end

  def self.combat_layers(l, src, cs, w, h)
    cs ||= {}
    on = cs[:switches] || {}
    y = 2
    unless on['combat-head'] == false
      cw = fixed_chip_width('REFRESH')
      chip(l, src, 4, 2, cw, 'REFRESH', false, key: 'combat_refresh', dim: cs[:reading],
                                               tip: 'Ask the game for COMBAT OFFENSE and COMBAT DEFENSE now', fixed: true)
      sx = 4 + cw + 6
      label(l, sx, 2, w - sx - 4, chip_h(fixed: true), clip_w(cs[:status].to_s, w - sx - 6, CAP_SIZE), CAPTION, size: CAP_SIZE)
      y = 2 + chip_h(fixed: true) + 2
    end
    if cs[:stance] && on['combat-stance'] != false
      label(l, 4, y, w - 8, row_px, clip_w(cs[:stance], w - 10, CAP_SIZE), CAPTION, size: CAP_SIZE)
      l << { kind: :region, key: 'tip_cs_stance', x1: 4, y1: y, x2: w - 4, y2: y + row_px,
             label: "Averages and current are for #{cs[:stance]}" }
      y += row_px
    end
    blocks = cs[:blocks] || []
    if blocks.none? { |b| b[:kind] == :stat }
      return label(l, 4, y, w - 8, row_px, clip_w(cs[:none].to_s, w - 10, BODY_SIZE), CAPTION, size: BODY_SIZE)
    end

    combat_grid(l, blocks, y, w, h - y - 2, cs[:back].to_i, short: on['combat-short'] == true, lines: on['combat-lines'] == true)
  end

  # What to draw, in order: a stat with captioned cells (both, together),
  # or a heading (Average / Current) and its stats with a bare value each.
  # @return [Array<Hash>] { kind: :head, text: } or
  #   { kind: :stat, key:, short:, long:, cells: [{ slot:, cap:, value:, tip: }] }
  def self.combat_blocks(items, show, order)
    slots = { 'both' => [0, 1], 'average' => [0], 'current' => [1] }.fetch(show, [0, 1])
    cell = lambda do |it, slot, cap|
      value = slot.zero? ? it[:avg] : it[:cur]
      value && { slot: slot, cap: cap ? COMBAT_CAPTIONS[slot] : nil, value: value, tip: slot.zero? ? it[:avg_tip] : it[:cur_tip] }
    end
    stat = ->(it, key, cells) { { kind: :stat, key: key, short: it[:short], long: it[:long], cells: cells } }
    if slots.size == 2 && order == 'together'
      return items.filter_map do |it|
        cells = slots.filter_map { |s| cell.(it, s, true) }
        stat.(it, it[:key], cells) unless cells.empty?
      end
    end

    slots.flat_map do |s|
      stats = items.filter_map { |it| (c = cell.(it, s, false)) && stat.(it, "#{it[:key]}_#{s}", [c]) }
      stats.empty? ? [] : [{ kind: :head, text: COMBAT_CAPTIONS[s] }] + stats
    end
  end

  # The blocks from block back on, down each column then across. Narrower
  # than one side-by-side column: one staggered column. Wider: as many
  # side-by-side columns as fit.
  # short: shorthand names whatever fits, and narrower columns. lines: a
  # line between two stats of a column and between two columns.
  def self.combat_grid(l, blocks, y0, w, h, back, short: false, lines: false)
    least = short ? COMBAT_SHORT_W : COMBAT_SIDE_W
    side = w - 8 >= least
    n = side ? ((w - 8) / least).clamp(1, blocks.size) : 1
    cw = (w - 8) / n
    long = !short && blocks.all? { |b| b[:kind] != :stat || text_w(b[:long], BODY_SIZE, strong: true) <= cw - 8 }
    lh = row_px
    col = 0
    y = y0
    shown = 0
    blocks.drop(back).each do |b|
      bh = combat_block_h(b, side, lh)
      gap = lines && y > y0 ? COMBAT_LINE_GAP : 0
      if y + gap + bh > y0 + h && y > y0
        col += 1
        break if col >= n

        y = y0
        gap = 0
      end
      break if y + bh > y0 + h

      x = 2 + col * cw
      l << { kind: :rectangle, mode: :fill, x: x + 2, y: y + (gap / 2), w: cw - 8, h: 1, color: track } if gap.positive?
      l << { kind: :rectangle, mode: :fill, x: x - 2, y: y0, w: 1, h: h, color: track } if lines && col.positive? && y == y0
      y += gap
      if b[:kind] == :head
        label(l, x + 2, y, cw - 6, lh, b[:text].upcase, CAPTION, size: CAP_SIZE, strong: true)
        l << { kind: :rectangle, mode: :fill, x: x + 2, y: y + lh - 2, w: cw - 8, h: 1, color: track }
      else
        combat_block(l, b, x, y, cw, lh, side, long)
      end
      y += bh
      shown += 1
    end
    return if back.zero? && shown == blocks.size

    l << { kind: :rectangle, mode: :fill, x: w - 4, y: y0, w: 2, h: h, color: track }
    thumb = [(h * shown.to_f / blocks.size).round, 6].max
    ty = y0 + ((h - thumb) * [back.to_f / [blocks.size - shown, 1].max, 1.0].min).round
    l << { kind: :rectangle, mode: :fill, x: w - 4, y: ty, w: 2, h: thumb, color: rgb(150, 158, 172, 0.7) }
    l << { kind: :region, key: 'bonuses_top', x1: w - 6, y1: y0, x2: w, y2: y0 + h, label: 'Back to the top', activates: true } if back.positive?
  end

  # A heading: one line. A stat, staggered: its name, then a caption line
  # and a value line per cell (a bare value: its line alone). Side by
  # side: name, captions, values; bare: name and value on one line.
  def self.combat_block_h(b, side, lh)
    return lh if b[:kind] == :head

    capped = b[:cells].any? { |c| c[:cap] }
    if side then capped ? 3 * lh : lh
    else (1 + b[:cells].sum { |c| c[:cap] ? 2 : 1 }) * lh
    end
  end

  def self.combat_block(l, b, x, y, cw, lh, side, long)
    name = long ? b[:long] : b[:short]
    tip = ->(c, x1, y1, x2, y2) { l << { kind: :region, key: "tip_cs_#{b[:key]}_#{c[:slot]}", x1: x1, y1: y1, x2: x2, y2: y2, label: clip(c[:tip], 200) } if c[:tip] }
    capped = b[:cells].any? { |c| c[:cap] }
    if side && !capped
      c = b[:cells].first
      vw = (text_w(c[:value], BODY_SIZE) + 4).ceil
      label(l, x + 2, y, cw - vw - 10, lh, clip_w(name, cw - vw - 12, BODY_SIZE, strong: true), VALUE, size: BODY_SIZE, strong: true)
      label(l, x + cw - vw - 6, y, vw, lh, c[:value], GOLD, align: :end, size: BODY_SIZE)
      return tip.(c, x + 2, y, x + cw - 4, y + lh)
    end

    label(l, x + 2, y, cw - 6, lh, clip_w(name, cw - 8, BODY_SIZE, strong: true), VALUE, size: BODY_SIZE, strong: true)
    if side
      half = (cw - 14) / 2
      b[:cells].each do |c|
        cx = x + 10 + c[:slot] * half
        label(l, cx, y + lh, half - 4, lh, c[:cap], CAPTION, size: CAP_SIZE)
        label(l, cx + 6, y + 2 * lh, half - 10, lh, clip_w(c[:value], half - 12, BODY_SIZE), GOLD, size: BODY_SIZE)
        tip.(c, cx, y + lh, cx + half - 4, y + 3 * lh)
      end
    else
      yy = y + lh
      b[:cells].each do |c|
        if c[:cap]
          label(l, x + 10, yy, cw - 14, lh, c[:cap], CAPTION, size: CAP_SIZE)
          yy += lh
        end
        label(l, x + 18, yy, cw - 22, lh, clip_w(c[:value], cw - 24, BODY_SIZE), GOLD, size: BODY_SIZE)
        tip.(c, x + 2, c[:cap] ? yy - lh : yy, x + cw - 4, yy + lh)
        yy += lh
      end
    end
  end

  def self.combat_state
    v = LodeCombatStats.view(offhand: offhand_weapon?)
    show = combat_show
    order = combat_order
    blocks = combat_blocks(v[:items], show, order)
    @bonus_rows = blocks.size
    # Averages only, none yet: they come from combat, not from asking.
    none = blocks.empty? && show == 'average' && v[:items].any? ? 'No combat rolls yet: averages start with the next attack.' : v[:none]
    v.merge(blocks: blocks, show: show, order: order, switches: COMBAT_SWITCHES.keys.to_h { |k| [k, combat_switch?(k)] }, none: none, back: [bonus_back, [@bonus_rows - 1, 0].max].min)
  end

  # Whether the left hand holds a weapon (gameobj-data's type), so the
  # off hand AS is worth showing.
  def self.offhand_weapon?
    lh = GameObj.left_hand
    lh&.id ? lh.type?('weapon') : false
  rescue StandardError
    false
  end

  # Everything the game's totals depend on that Lich sees change: effect
  # names (stacks count, time left does not), hands, worn gear,
  # encumbrance and level. The stance goes separately: each stance has its
  # own reading. Cheap enough for every pass of the loop.
  def self.combat_signature
    fx = %i[Buffs Debuffs Spells].map do |k|
      Effects.const_defined?(k) ? Effects.const_get(k).to_h.keys : []
    rescue StandardError
      []
    end
    [fx, XMLData.encumbrance_value.to_i, GameObj.right_hand&.id, GameObj.left_hand&.id,
     (Array(GameObj.inv).map(&:id) rescue nil), (Stats.level.to_i rescue 0)]
  end

  # Whether the board shows the part, on its own or inside one of your panels.
  def self.combat_shown?
    return false unless board?(settings['design'])

    rects, = l6_layout
    rects.key?('bonuses') || own_panels.any? { |p| rects.key?(p['id']) && Array(p['parts']).include?('bonuses') }
  rescue StandardError
    true
  end

  # Only while the part shows: hidden, nothing is asked. Nothing is asked
  # while go2 walks either; the part keeps its last reading until it stops.
  def self.combat_tick
    return unless combat_shown?
    return if LodeCharManager.open?
    return if Script.running?('go2')

    LodeCombatStats.start unless LodeCombatStats.started?
    LodeCombatStats.tick(combat_signature, XMLData.stance_value.to_i)
  rescue StandardError => e
    debug "combat stats: #{e.message}"
  end
end

# The parts of a layout: styles, places and defaults.

module Lode
  # --- design 6 (L6) ---------------------------------------------------------
  # Your own arrangement. Every part is a canvas of its own, at the place and
  # size saved for it (board pixels: x from the left, y from under the
  # toolbar). ARRANGE shows them as frames: drag one to move it, its corner
  # to size it, x to hide it; HIDDEN brings one back. Lists and feeds show
  # more as they grow; the doll, the bars and the compass zoom instead.

  # [id, name, fit (shows more as it grows) or zoom (scales)], in drawing order.
  L6_PARTS = [
    %w[gems Gemstones fit], %w[room Room fit], %w[compass Compass zoom], %w[players Players fit],
    %w[speech Speech fit], %w[thoughts Thoughts fit], %w[announcements Announcements fit], %w[doll Doll zoom],
    %w[bars Bars fit], %w[buffs Buffs fit], %w[debuffs Debuffs fit], ['hands', 'Hands and feet', 'fit'],
    %w[timers Timers fit], ['bonuses', 'AS/CS/DS/TD', 'fit'], %w[rt Roundtime fit], %w[hazards Hazards fit], %w[creatures Creatures fit], %w[battle Battle fit], %w[treasure Treasure fit],
    %w[bigshot Bigshot fit], %w[calendar Calendar fit], %w[inventory Inventory fit],
    %w[hotbar Hotbar fit], ['hotmagic', 'Magic hotbar', 'fit'], ['hotfav', 'Favorites hotbar', 'fit'],
    ['hotmagic2', 'Magic hotbar: second circle', 'fit'], ['hotmagic3', 'Magic hotbar: third circle', 'fit'],
    %w[story Story fit], ['prompt', 'Command line', 'fit'], ['quick', 'Quick links', 'fit'], %w[map Map fit],
    *ESP_CHANNELS.map { |id, (_, name)| [id, "Thoughts: #{name}", 'fit'] }
  ].freeze
  L6_IDS = L6_PARTS.map(&:first).freeze
  L6_NAMES = L6_PARTS.to_h { |id, name, _| [id, name] }.freeze
  # A zoomed part's own size at 100%.
  L6_NATURAL = { 'compass' => [90, 56], 'doll' => [94, 182] }.freeze
  L6_ZOOM_RANGE = [0.5, 3.0].freeze
  # The corners a part is sized from while arranging: [right?, bottom?] (0 or 1).
  # :size is the bottom right, the map's grip outside ARRANGE too.
  L6_CORNERS = { size_nw: [0, 0], size_ne: [1, 0], size_sw: [0, 1], size: [1, 1] }.freeze
  # The bars fit their part: in as many columns as draws them largest, the
  # text growing with them. One bar's cell at 100%, and the part's first size.
  L6_BAR_CELL = [L3_BAR_W + 4, 16].freeze
  L6_BARS_START = [102, 176].freeze # ten bars and the chips in two rows
  L6_HAND_W = 150 # hands and feet: the narrowest a column gets
  L6_MIN = [60, TITLE_H + ROW].freeze # the smallest a part that shows more can be
  L6_DOLL_DY = 12 # the doll drawn lower, so NERVES over its head stays inside
  L6_SNAP = 6 # an edge this close to another part's edge lines up with it
  L6_MIN_W = 800 # room for the toolbar (drawn L6_BAR_ZOOM larger), HIDDEN and the close button
  # The L6 toolbar drawn this much larger than the board, its buttons easier
  # to see and to hit; the board starts under it (L6_TOP).
  L6_BAR_ZOOM = 1.5
  L6_TOP = (TOOLBAR_H * L6_BAR_ZOOM).ceil # where the board starts, under the toolbar at 100% text
  L6_GRID = 50 # the faint grid while arranging
  L6_BAR_GRIP = 16 # the toolbar's grip while customizing, board pixels
  L6_BAR_END = 10 # its sizing grip at the right end
  L6_BAR_MIN_W = 320
  # A region's label that is no tip (a blank one; WebUI would show the key
  # for none): the click-off layers under an open menu or dialog.
  QUIET_TIP = ' '.freeze
  # A part's own text style (Text style... in its right-click menu, or in
  # OPTIONS): settings['styles'][id] = { 'font', 'fixed', 'size', 'color', 'link', 'bg' }.
  # The fonts offered are the ones the system ships (any other can be typed).
  STYLE_FONTS = case OS_KIND
                when :mac
                  ['Fira Code', 'Menlo', 'Monaco', 'Courier New', 'Andale Mono', 'Helvetica Neue', 'Arial', 'Verdana',
                   'Avenir Next', 'Gill Sans', 'Georgia', 'Times New Roman']
                when :linux
                  ['Fira Code', 'DejaVu Sans Mono', 'Liberation Mono', 'Noto Sans Mono', 'Ubuntu Mono', 'DejaVu Sans',
                   'Liberation Sans', 'Noto Sans', 'Ubuntu', 'DejaVu Serif', 'Liberation Serif', 'Noto Serif']
                else
                  ['Fira Code', 'Consolas', 'Cascadia Mono', 'Courier New', 'Lucida Console', 'Segoe UI', 'Arial', 'Verdana',
                   'Tahoma', 'Calibri', 'Georgia', 'Times New Roman']
                end.freeze
  STYLE_FONT_RX = /\A[A-Za-z0-9][A-Za-z0-9 .\-]{0,59}\z/
  STYLE_SIZES = [50, 250].freeze # the size, in percent

  # A number as its box can show it: the nearest step from min. The WebUI refuses
  # the whole page for one between two steps, and a file or a command may have set any.
  def self.on_step(value, min, max, step = 1)
    value = value.to_f
    value = min unless value.finite?
    low, by = [min, step].map { |n| Rational(n.to_s) }
    n = ((Rational(value.clamp(min, max).to_s) - low) / by).round.clamp(0, ((Rational(max.to_s) - low) / by).floor)
    at = low + (n * by)
    at.denominator == 1 && [min, step].all?(Integer) ? at.to_i : at.to_f
  end
  STYLE_LINK = rgb(127, 170, 255) # a story window's links, with no Saga colour for them
  # A font's name as a font list, the usual font behind it (one the system
  # lacks falls back to it), else nil. At most 128 characters, the page's
  # limit: a long name drops fallbacks before monospace.
  def self.style_font(name)
    n = name.to_s.strip
    return nil unless n.match?(STYLE_FONT_RX)

    list = [%("#{n}")] + FONT.split(', ')
    list.delete_at(-2) while list.join(', ').length > 128 && list.size > 2
    list.join(', ')
  end

  # Every part has a text style but the map (it has a menu of its own) and the command line.
  def self.style_part?(id) = !%w[map prompt].include?(id.to_s)
  # What is behind a part: its own background, else the window's.
  def self.part_back(st, usual) = (st.is_a?(Hash) && hex_rgb(st['bg'])) || usual
  # Size zooms a drawn part; the compass and doll have zoom of their own, the bars fit theirs.
  def self.style_sizable?(id) = style_part?(id) && !L6_NATURAL.key?(id.to_s) && id.to_s != 'bars'

  # A style's size as a factor, nil at 100% or none.
  def self.style_factor(st)
    pct = (st || {})['size'].to_i
    pct.between?(*STYLE_SIZES) && pct != 100 ? pct / 100.0 : nil
  end

  # A drawn part in its text style: its font on every label; its colour for
  # the plain text (the titles and captions a little dimmer); its link colour
  # for the plain words that do something when clicked. Text in a colour of
  # its own (a status, a warning) and the buttons (chips) keep theirs.
  def self.l6_restyle(layers, st, chips = nil)
    font = style_font(st['font'])
    fg = hex_rgb(st['color'])
    link = hex_rgb(st['link'])
    return layers unless font || fg || link

    dim = fg&.merge(a: 0.66)
    hot = link ? layers.select { |ly| ly[:kind] == :region && ly[:activates] } : []
    layers.map do |ly|
      next ly unless ly[:kind] == :label

      out = ly.dup
      out[:font_family] = font if font
      if [VALUE, CAPTION].include?(ly[:foreground]) && !chips&.key?(ly)
        cx = ly[:x].to_f + ly[:w].to_f / 2
        cy = ly[:y].to_f + ly[:h].to_f / 2
        if link && hot.any? { |r| cx.between?(*[r[:x1], r[:x2]].minmax) && cy.between?(*[r[:y1], r[:y2]].minmax) }
          out[:foreground] = link
        elsif fg
          out[:foreground] = ly[:foreground] == VALUE ? fg : dim
        end
      end
      out
    end
  end

  # The parts' right-click menus, from the model.
  def self.part_menus(b, events, ids, m, src, opened: nil, tabbed: [])
    v = m[:l6] || {}
    suite = m[:suite] || {}
    creatures = suite[:creatures] || {}
    style_menus(b, events, ids, m[:styles] || {}, v[:own] || [], v[:resets] || [], v[:names] || {}, m[:doll], creatures.fetch(:target_row, true), src, m[:rt],
                suite[:combat], quick: m[:quick], opened: opened, timers: suite[:timers], hp_show: creatures[:hp_show],
                hazards_show: m[:hazard_corner] || {}, tabbed: tabbed, battle: m[:battle], brief: creatures[:brief] == true, cr_shows: creatures[:shows] || {})
  end

  # Each part's right-click menu: Text style... and back to the usual one,
  # and Reset to default settings (resets: the parts with any to reset).
  # The same callbacks every render, so a pick as the page redraws counts.
  def self.style_menus(b, events, ids, styles, own = [], resets = [], names = {}, doll_now = nil, target_row = true, src = {}, rt = nil, combat_now = nil, quick: nil, opened: nil, timers: nil, hp_show: nil, hazards_show: {}, tabbed: [], battle: nil, brief: false, cr_shows: {})
    @style_procs = nil unless @style_queue.equal?(events)
    @style_queue = events
    @style_procs ||= {}
    ids.each do |id|
      open = (@style_procs[[id, :open]] ||= proc { @style_queue << [:dialog, :style_open, id] })
      behind = (@style_procs[[id, :behind]] ||= proc { @style_queue << [:dialog, :bg_open, id] })
      clear = (@style_procs[[id, :clear]] ||= proc { @style_queue << [:dialog, :style_clear, id] })
      styled = styles[id].is_a?(Hash) && !styles[id].except(*STATUS_STYLE_KEYS).empty?
      panel = id.start_with?('cp_')
      edit = if own.include?(id)
               @style_procs[[id, :edit]] ||= proc { @style_queue << [:dialog, panel ? :panel_edit : :window_edit, id] }
             end
      # A status window: its statuses as text or art, its ink, its icons larger or smaller.
      status = if STATUS_WINDOWS.include?(id)
                 px = window_px(id)
                 { mode: window_mode(id), px: px,
                   picks: STATUS_MODES.to_h { |mo| [mo, @style_procs[[id, :mode, mo]] ||= proc { @style_queue << [:dialog, :status_mode, id, mo] }] },
                   ink: window_ink(id),
                   inks: STATUS_INKS.to_h { |k| [k, @style_procs[[id, :ink, k]] ||= proc { @style_queue << [:dialog, :status_ink, id, k] }] },
                   up: @style_procs[[id, :up]] ||= proc { @style_queue << [:dialog, :status_step, id, ICON_PX_STEP] },
                   down: @style_procs[[id, :down]] ||= proc { @style_queue << [:dialog, :status_step, id, -ICON_PX_STEP] },
                   max: px >= ICON_PX_RANGE[1], min: px <= ICON_PX_RANGE[0] }
               end
      # The doll: which doll to draw, and a doll image of your own.
      doll = if id == 'doll'
               { now: doll_choice(doll_now), have: DOLL_CHOICES.to_h { |k| [k, doll_available?(k, src || {})] },
                 picks: DOLL_CHOICES.to_h do |k|
                   [k, @style_procs[[id, :doll, k]] ||= proc { @style_queue << [:dialog, :doll_pick, k] }]
                 end,
                 file: @style_procs[[id, :doll_file]] ||= proc { @style_queue << [:dialog, :open, 'settings'] },
                 hurt: (hurt = settings['doll-hurt-only'] == true), flip_hurt: @style_procs[[id, :hurt, hurt]] ||= proc { @style_queue << [:dialog, :doll_hurt, !hurt] },
                 bleed: (bleed = settings['doll-bleed'] != false), flip_bleed: @style_procs[[id, :bleed, bleed]] ||= proc { @style_queue << [:dialog, :doll_set, 'doll-bleed', !bleed] },
                 click: DOLL_CLICKS.key?(settings['doll-click']) ? settings['doll-click'] : 'auto',
                 clicks: DOLL_CLICKS.to_h { |k, _| [k, @style_procs[[id, :click, k]] ||= proc { @style_queue << [:dialog, :doll_set, 'doll-click', k] }] },
                 looks: if (src || {})[:looks]
                          on = settings['doll-looks'] != false
                          { on: on, flip: @style_procs[[id, :looks, on]] ||= proc { @style_queue << [:dialog, :doll_looks, !on] },
                            again: @style_procs[[id, :looks_again]] ||= proc { @style_queue << [:dialog, :doll_looks_again] },
                            clothes: @style_procs[[id, :clothes]] ||= proc { @style_queue << [:dialog, :clothes_open, id] } }
                        end }
             end
      # CREATURES: the target on a row of its own, or listed with the rest.
      hero = if id == 'creatures'
               shows = Array(hp_show)
               { hp: CREATURE_HP_SHOWS.map do |k; on|
                       on = shows.include?(k)
                       [k, on, @style_procs[[id, :hp, k, on]] ||= proc { @style_queue << [:dialog, :creature_hp, k, !on] }]
                     end,
                 shows: CREATURE_SHOW_NAMES.map do |k, text; on|
                          on = cr_shows[k] != false
                          [k, text, on, @style_procs[[id, :show, k, on]] ||= proc { @style_queue << [:dialog, :creature_show, k, !on] }]
                        end,
                 pics: (pics = settings['creature-pictures'] != false), flip_pics: @style_procs[[id, :pics, pics]] ||= proc { @style_queue << [:dialog, :creature_pictures, !pics] },
                 brief: brief, flip_brief: @style_procs[[id, :brief, brief]] ||= proc { @style_queue << [:dialog, :creature_brief, !brief] },
                 on: target_row != false,
                 flip: @style_procs[[id, :target_row, target_row != false]] ||=
                         proc { @style_queue << [:dialog, :target_row, target_row == false] } }
             end
      # INVENTORY: your hands at the top of its list, or not.
      inv_hands = if id == 'inventory'
                    hands = inventory_hands?
                    { on: hands, flip: @style_procs[[id, :hands, hands]] ||= proc { @style_queue << [:dialog, :inv_hands, !hands] } }
                  end
      # THOUGHTS: each channel in it or not, and each in a module of its own or not.
      esp = if id == 'thoughts'
              ESP_CHANNELS.map do |ch, (_, name)|
                inside = settings[ESP_KEYS[ch]] != false
                apart = Array(@esp_apart).include?(ch.to_sym)
                [ch, name, inside, apart, @style_procs[[id, :esp, ch, inside]] ||= proc { @style_queue << [:dialog, :esp_set, ch, !inside] },
                 @style_procs[[id, :esp_mod, ch, apart]] ||= proc { @style_queue << [:dialog, :esp_module, ch, !apart] }]
              end
            end
      # Its heading, on or off.
      heading = if HEAD_PARTS.key?(id)
                  shown = settings[HEAD_PARTS[id]] != false
                  { on: shown, flip: @style_procs[[id, :head, shown]] ||= proc { @style_queue << [:dialog, :part_head, id, !shown] } }
                end
      # BARS: each of them on or off.
      gauges = if id == 'bars'
                 BAR_SHOWS.map do |k, (key, text); on|
                   on = settings[key] != false
                   [k, text, on, @style_procs[[id, :show, k, on]] ||= proc { @style_queue << [:dialog, :bar_show, k, !on] }]
                 end
               end
      # HAZARDS: behind the story's corner too.
      both = if id == 'hazards'
               on = hazards_show[:mode] == 'both'
               test = hazards_show[:test] ? true : false
               named = hazards_show[:names] != false
               { test: test, flip_test: @style_procs[[id, :test, test]] ||= proc { @style_queue << [:dialog, :hazard_test, !test] },
                 named: named, flip_named: @style_procs[[id, :named, named]] ||= proc { @style_queue << [:dialog, :hazard_names, !named] },
                 on: on, flip: @style_procs[[id, :both, on]] ||= proc { @style_queue << [:dialog, :hazard_both, !on] } }
             end
      # BATTLE: what is under each creature, and its test.
      fight = if id == 'battle'
                now = battle || {}
                flip = lambda do |key, on, action|
                  @style_procs[[id, key, on]] ||= proc { @style_queue << (%i[battle_test hazard_test].include?(action) ? [:dialog, action, !on] : [:dialog, action, key, !on]) }
                end
                { own: BATTLE_BAR_SHOWS.map { |k, (key, text)| [key, text, !(now[:bars_off] || []).include?(k.to_sym)] }.push([*BATTLE_BAR_RT, settings[BATTLE_BAR_RT[0]] != false])
                                       .map { |key, text, on| [key, text, on, flip.(key, on, :battle_set)] },
                  bars: now[:bars], flip_bars: flip.('battle-bars', !now[:bars].nil?, :battle_set), steps: [1, -1].to_h { |way| [way, @style_procs[[id, :bars, way]] ||= proc { @style_queue << [:dialog, :battle_bars_step, way] }] },
                  health: now[:health], art: now[:art] || {}, get: @style_procs[[id, :art]] ||= proc { @style_queue << [:dialog, :creature_art] },
                  healths: BATTLE_HP_SHOWS.to_h { |k, _| [k, @style_procs[[id, :health, k]] ||= proc { @style_queue << [:dialog, :battle_set, 'battle-health', k] }] },
                  # (what is chosen, also while the part has no room for it)
                  picks: BATTLE_PICKS.except('battle-health').to_h do |key, names|
                    [key, [names.key?(settings[key]) ? settings[key] : (names.key?(DEFAULT_SETTINGS[key]) ? DEFAULT_SETTINGS[key] : names.keys.first),
                           names.to_h { |k, _| [k, @style_procs[[id, key, k]] ||= proc { @style_queue << [:dialog, :battle_set, key, k] }] }]]
                  end,
                  map: { on: settings['battle-map'] == true, flip: flip.('battle-map', settings['battle-map'] == true, :battle_set), opacity: battle_map_opacity,
                         plates: settings['battle-map-plates'] != false, flip_plates: flip.('battle-map-plates', settings['battle-map-plates'] != false, :battle_set),
                         steps: [1, -1].to_h { |way| [way, @style_procs[[id, :map, way]] ||= proc { @style_queue << [:dialog, :battle_map_step, way] }] } },
                  doll_size: battle_doll_size, doll_drawn: battle_doll_drawn, left_ask: battle_left_ask, dead: battle_dead_show,
                  fixed: BATTLE_FIXED.to_h { |what, _| [what, battle_fixed_get(what)] }, fixed_drawn: battle_fixed_drawn,
                  fit: settings['battle-fixed-fit'] != false, flip_fit: flip.('battle-fixed-fit', settings['battle-fixed-fit'] != false, :battle_set), form_pic: battle_form_preview(src),
                  fixed_steps: BATTLE_FIXED.keys.product([1, -1]).to_h { |what, way| [[what, way], @style_procs[[id, :fixed, what, way]] ||= proc { @style_queue << [:dialog, :battle_fixed_step, what, way] }] },
                  doll_fill: [settings['battle-doll-fill'] == true, flip.('battle-doll-fill', settings['battle-doll-fill'] == true, :battle_set)],
                  doll_steps: [1, -1].to_h { |way| [way, @style_procs[[id, :doll_size, way]] ||= proc { @style_queue << [:dialog, :battle_doll_step, way] }] },
                  doll: [['battle-doll-status', 'Your statuses in a row of their own over it'], ['battle-doll-debuffs', 'Your debuffs at its left'], ['battle-doll-buffs', 'Your buffs at its right'], ['battle-doll-times', 'Their time left under each'],
                         ['battle-doll-hurt-only', 'Eyes, BACK and NERVES only where you are hurt'], ['battle-doll-hits', 'The damage you take, as numbers over it'],
                         ['battle-doll-ring', 'Your roundtime as a ring under its feet']].map { |key, text| [key, text, settings[key] != false, flip.(key, settings[key] != false, :battle_set)] }.push(['doll-bleed', 'The wounds that bleed or are bandaged, marked (on DOLL too)', settings['doll-bleed'] != false, flip.('doll-bleed', settings['doll-bleed'] != false, :doll_set)]),
                  click: DOLL_CLICKS.key?(settings['doll-click']) ? settings['doll-click'] : 'auto',
                  clicks: DOLL_CLICKS.to_h { |k, _| [k, @style_procs[[id, :doll_click, k]] ||= proc { @style_queue << [:dialog, :doll_set, 'doll-click', k] }] },
                  people: [['battle-group', 'Your group along the top', now.dig(:people, :group) == true], ['battle-room', 'Everyone else in the room too', now.dig(:people, :room) == true],
                           ['battle-group-hurt', "Your group's injuries in words, and all their statuses", settings['battle-group-hurt'] != false]].map { |key, text, on| [key, text, on, flip.(key, on, :battle_set)] },
                  repeated: (@style_procs[[id, :repeated]] ||= proc { @style_queue << [:dialog, :seen, :open] }),
                  switches: [['battle-names', 'Names', now[:names] != false, :battle_set],
                             ['battle-hazards', 'Hazards too, before the creatures', !now[:hazards].nil?, :battle_set],
                             *LOOT_KEYS.map { |key, text| [key, text, settings[key] == true, :battle_set] },
                             (['battle-haz-test', 'Test: show every hazard', now[:hazard_test] == true, :hazard_test] if now[:hazards]),
                             ['battle-test', 'Test: show every creature picture', now[:test] == true, :battle_test]].compact.map { |key, text, on, action| [key, text, on, flip.(key, on, action)] } }
              end
      # The parts that fill rows of items: left to right, or top to bottom,
      # and the lists that can start from the bottom.
      fill = if FILL_PARTS.key?(id)
               { now: fill_of(id),
                 picks: fill_choices(id).to_h { |k| [k, @style_procs[[id, :fill, k]] ||= proc { @style_queue << [:dialog, :fill_set, id, k] }] } }
             end
      if fill && BOTTOM_PARTS.include?(id)
        low = fill_bottom?(id)
        fill.merge!(low: low, flip_low: @style_procs[[id, :bottom, low]] ||= proc { @style_queue << [:dialog, :bottom_set, id, !low] })
      end
      # ROUNDTIME: its look, its gauges side by side or not, and the cast gauge.
      rtm = if id == 'rt'
              rt ||= {}
              cast = rt[:cast_on] != false
              { style: rt[:style], layout: rt[:layout], cast: cast,
                styles: RT_STYLES.to_h { |k| [k, @style_procs[[id, :rt_style, k]] ||= proc { @style_queue << [:dialog, :rt_set, 'rt-style', k] }] },
                layouts: RT_LAYOUTS.to_h do |k|
                  [k, @style_procs[[id, :rt_layout, k]] ||= proc { @style_queue << [:dialog, :rt_set, 'rt-layout', k] }]
                end,
                flip: @style_procs[[id, :rt_cast, cast]] ||= proc { @style_queue << [:dialog, :rt_set, 'rt-cast', !cast] } }
            end
      # AS/CS/DS/TD: average, current or both; with both, together or grouped.
      # From the model (combat_state): the render half never reads settings.
      combat = if id == 'bonuses'
                 now = combat_now || {}
                 show = COMBAT_SHOWS.include?(now[:show]) ? now[:show] : 'both'
                 order = COMBAT_ORDERS.include?(now[:order]) ? now[:order] : 'together'
                 { show: show, order: order, on: COMBAT_SWITCHES.keys.to_h { |k| [k, (now[:switches] || {})[k] == true] },
                   flips: COMBAT_SWITCHES.keys.to_h { |k| [k, @style_procs[[id, :cflip, k]] ||= proc { @style_queue << [:dialog, :combat_set, k, :flip] }] },
                   shows: COMBAT_SHOWS.to_h { |k| [k, @style_procs[[id, :cshow, k]] ||= proc { @style_queue << [:dialog, :combat_set, 'combat-show', k] }] },
                   orders: COMBAT_ORDERS.to_h { |k| [k, @style_procs[[id, :corder, k]] ||= proc { @style_queue << [:dialog, :combat_set, 'combat-order', k] }] } }
               end
      # TIMERS: each kind shown or hidden. [name, shown, its flip]
      kinds = if id == 'timers'
                TIMER_KIND_NAMES.map do |k, text; on|
                  on = !Array((timers || {})[:hide]).include?(k)
                  [k, text, on, @style_procs[[id, :kind, k, on]] ||= proc { @style_queue << [:dialog, :timers_show, k, !on] }]
                end
              end
      # TIMERS: what it can do at once (every timer option: Settings: Timers... below).
      tacts = if id == 'timers'
                TIMER_ACTIONS.map { |label, words, ask| [label, ask, @style_procs[[id, :tact, words]] ||= proc { @style_queue << [:dialog, :timer_action, words] }] }
              end
      # QUICK LINKS: add a link of your own, or take one away.
      links = if id == 'quick'
                { add: @style_procs[[id, :ql_add]] ||= proc { @style_queue << [:quick, :open] },
                  own: Array(quick).select { |k| k.is_a?(Array) }.map do |key, text, *|
                    [key, text, @style_procs[[id, :ql_rm, key, text]] ||= proc { @style_queue << [:quick, :remove, key, text] }]
                  end }
              end
      reset = (@style_procs[[id, :reset]] ||= proc { @style_queue << [:dialog, :part_reset, id] })
      hide = part_hide_proc(events, id)
      to_settings = part_settings_proc(events, id)
      settings_label = part_settings_label(id)
      what = ['its text style', status ? 'statuses and icon size' : nil, PART_SWITCH_NAMES[id]].compact
      ask = "Put #{l6_name({ names: names }, id)} back to its default settings (#{what.join(', ')})? Where it sits stays."
      can_reset = resets.include?(id)
      b.instance_exec do
        # A hotbar's opens from here (its buttons have menus of their own), any other's in the browser.
        here = opened && opened[:part] == id && !opened[:region]
        shown = here ? { open: !opened[:shut], popup_position: opened[:pos], on: { dismiss: proc { events << [:quick, :hot_closed, opened[:rev]] } } } : {}
        # A key of its own each time: the page remembers an opened menu by its key, so the same one opens once.
        group(key: "l6cm_#{id}#{"_#{opened[:rev]}" if here}", menu: :context, **shown) do
          button(key: 'style', label: 'Text style...', on: { activate: open })
          button(key: 'back', label: 'Background color...', on: { activate: behind })
          button(key: 'plain', label: 'Usual text style', disabled: !styled, on: { activate: clear })
          button(key: 'settings', label: settings_label, on: { activate: to_settings })
          if status
            divider(key: 'd_status')
            what = HOT_PARTS.include?(id) ? 'Buttons' : 'Status'
            { 'text' => "#{what} as text only", 'icons' => "#{what} as art" }.each do |mo, text|
              button(key: "st_#{mo}", label: text, indicator: :radio, checked: status[:mode] == mo, on: { activate: status[:picks][mo] })
            end
            if status[:ink]
              divider(key: 'd_ink')
              STATUS_INKS.each do |k|
                button(key: "ink_#{k}", label: "In #{STATUS_INK_NAMES[k]}", indicator: :radio, checked: status[:ink] == k, on: { activate: status[:inks][k] })
              end
            end
            divider(key: 'd_size')
            button(key: 'st_up', label: "Larger icons (now #{status[:px]} px)", disabled: status[:max], on: { activate: status[:up] })
            button(key: 'st_down', label: 'Smaller icons', disabled: status[:min], on: { activate: status[:down] })
            button(key: 'st_size', label: 'Icon size (2-72)...', on: { activate: open })
          end
          if heading
            divider(key: 'd_head')
            button(key: 'part_head', label: HEAD_NAMES[id], indicator: :check, checked: heading[:on], on: { activate: heading[:flip] })
          end
          if esp
            divider(key: 'd_esp')
            group(key: 'esp_in_menu', menu: :submenu, label: 'Channels shown here') do
              esp.each do |ch, name, inside, apart, flip, _|
                button(key: "esp_in_#{ch}", label: apart ? "#{name} (in its own module)" : name, indicator: :check, checked: inside && !apart, disabled: apart, on: { activate: flip })
              end
            end
            group(key: 'esp_mod_menu', menu: :submenu, label: 'Channels in modules of their own') do
              esp.each do |ch, name, _, apart, _, flip|
                button(key: "esp_mod_#{ch}", label: name, indicator: :check, checked: apart, on: { activate: flip })
              end
            end
          end
          if inv_hands
            divider(key: 'd_inv_hands')
            button(key: 'inv_hands', label: INV_HANDS_NAME, indicator: :check, checked: inv_hands[:on], on: { activate: inv_hands[:flip] })
          end
          if hero
            divider(key: 'd_hero')
            button(key: 'target_row', label: 'Target on its own row', indicator: :check, checked: hero[:on],
                   on: { activate: hero[:flip] })
            button(key: 'cr_pics', label: 'Creature pictures', indicator: :check, checked: hero[:pics], on: { activate: hero[:flip_pics] })
            button(key: 'cr_brief', label: 'Only counts and bounty while BATTLE shows', indicator: :check, checked: hero[:brief],
                   on: { activate: hero[:flip_brief] })
            divider(key: 'd_shows')
            hero[:shows].each { |k, text, on, flip| button(key: "cr_show_#{k.tr('.', '_')}", label: text, indicator: :check, checked: on, on: { activate: flip }) }
            divider(key: 'd_hp')
            hero[:hp].each { |k, on, flip| button(key: "hp_#{k}", label: CREATURE_HP_NAMES[k], indicator: :check, checked: on, on: { activate: flip }) }
          end
          if gauges
            divider(key: 'd_gauges')
            gauges.each { |k, text, on, flip| button(key: "gauge_#{k}", label: text, indicator: :check, checked: on, on: { activate: flip }) }
          end
          if fight
            divider(key: 'd_battle')
            BATTLE_HP_SHOWS.each { |k, text| button(key: "bhp_#{k}", label: text, indicator: :radio, checked: fight[:health] == k, on: { activate: fight[:healths][k] }) }
            divider(key: 'd_battle_shows')
            fight[:switches].each { |key, text, on, go| button(key: key, label: text, indicator: :check, checked: on, on: { activate: go }) }
            button(key: 'battle-repeated', label: 'Repeated lines: see and clear them...', on: { activate: fight[:repeated] })
            group(key: 'battle-dead-menu', menu: :submenu, label: 'Dead creatures') do
              _, ways = fight[:picks]['battle-dead']
              BATTLE_DEADS.each { |k, text| button(key: "battle-dead-#{k}", label: text, indicator: :radio, checked: fight[:dead] == k, on: { activate: ways[k] }) }
            end
            face, faces = fight[:picks]['battle-face']
            side, sides = fight[:picks]['battle-doll']
            form, forms = fight[:picks]['battle-formation']
            group(key: 'battle-people-menu', menu: :submenu, label: 'Players along the top') do
              none = fight[:people].first(2).none? { |_, _, on,| on }
              fight[:people].each { |key, text, on, go| button(key: key, label: text, indicator: :check, checked: on, disabled: key == 'battle-group-hurt' && none, on: { activate: go }) }
              divider(key: 'battle-people-d1')
              edge, edges = fight[:picks]['battle-group-align']
              BATTLE_GROUP_ALIGNS.each { |k, text| button(key: "battle-people-#{k}", label: text, indicator: :radio, checked: edge == k, disabled: none, on: { activate: edges[k] }) }
            end
            group(key: 'battle-form-menu', menu: :submenu, label: 'Creature formation') do
              composite(key: 'battle-form-pic', width: BATTLE_FORM_PIC[0], height: BATTLE_FORM_PIC[1], scale: 1, layers: fight[:form_pic])
              BATTLE_FORMATIONS.each { |k, text| button(key: "battle-form-#{k}", label: text, indicator: :radio, checked: form == k, on: { activate: forms[k] }) }
              loose = form != 'fixed'
              divider(key: 'battle-form-d0')
              stand, stands = fight[:picks]['battle-justify']
              BATTLE_JUSTIFIES.each { |k, text| button(key: "battle-form-stand-#{k}", label: text, indicator: :radio, checked: stand == k, disabled: !loose, on: { activate: stands[k] }) }
              divider(key: 'battle-form-d1')
              size, space, rows = fight[:fixed].values_at('size', 'space', 'rows')
              seen = loose ? nil : fight[:fixed_drawn]
              tight = seen ? seen < size : false
              least = ->(what) { BATTLE_FIXED[what][1][0] }
              most = ->(what) { BATTLE_FIXED[what][1][1] }
              fit = fight[:fit]
              button(key: 'battle-form-fit', label: 'Creatures as large as their rows have room for', indicator: :check, checked: fit, disabled: loose, on: { activate: fight[:flip_fit] })
              now = if fit && !loose then "now #{seen || size} px: they fill their rows"
                    else tight ? "now #{seen} px: BATTLE has no room for more" : "now #{size} px"
                    end
              button(key: 'battle-form-size-up', label: "Larger creatures (#{now})", disabled: loose || fit || tight || size >= most.('size'), on: { activate: fight[:fixed_steps][['size', 1]] })
              button(key: 'battle-form-size-down', label: 'Smaller creatures', disabled: loose || fit || [size, seen || size].min <= least.('size'), on: { activate: fight[:fixed_steps][['size', -1]] })
              button(key: 'battle-form-space-up', label: "Farther apart (now #{space}% of their size)", disabled: loose || space >= most.('space'), on: { activate: fight[:fixed_steps][['space', 1]] })
              button(key: 'battle-form-space-down', label: 'Closer together (under 100% they overlap)', disabled: loose || space <= least.('space'), on: { activate: fight[:fixed_steps][['space', -1]] })
              button(key: 'battle-form-rows-up', label: "More rows (now #{rows})", disabled: loose || rows >= most.('rows'), on: { activate: fight[:fixed_steps][['rows', 1]] })
              button(key: 'battle-form-rows-down', label: 'Fewer rows', disabled: loose || rows <= least.('rows'), on: { activate: fight[:fixed_steps][['rows', -1]] })
            end
            group(key: 'battle-face-menu', menu: :submenu, label: side == 'off' ? 'The creatures face' : 'The creatures face (your doll, while it shows)') do
              # (left asks first, while its pictures are not made)
              BATTLE_FACES.each do |k, text|
                button(key: "battle-face-#{k}", label: text, indicator: :radio, checked: face == k, **(k == 'left' && face != k && fight[:left_ask] ? { confirm: fight[:left_ask] } : {}), on: { activate: faces[k] })
              end
            end
            group(key: 'battle-doll-menu', menu: :submenu, label: 'Your injury doll') do
              BATTLE_DOLL_SIDES.each do |k, text|
                button(key: "battle-doll-#{k}", label: text, indicator: :radio, checked: side == k, **(k == 'left' && side != k && fight[:left_ask] ? { confirm: fight[:left_ask] } : {}), on: { activate: sides[k] })
              end
              divider(key: 'battle-doll-d1')
              fight[:doll].each { |key, text, on, go| button(key: key, label: text, indicator: :check, checked: on, disabled: side == 'off', on: { activate: go }) }
              group(key: 'battle-doll-acts-menu', menu: :submenu, label: 'What you did last, in lines under its feet') do
                lines, ways = fight[:picks]['battle-doll-actions']
                ACT_LINES.each { |k, text| button(key: "battle-doll-acts-#{k}", label: text, indicator: :radio, checked: lines == k, disabled: side == 'off', on: { activate: ways[k] }) }
              end
              group(key: 'battle-doll-click-menu', menu: :submenu, label: 'A click on a wound (on DOLL too)') do
                DOLL_CLICKS.each { |k, text| button(key: "battle-doll-click-#{k}", label: text, indicator: :radio, checked: fight[:click] == k, disabled: side == 'off', on: { activate: fight[:clicks][k] }) }
              end
              divider(key: 'battle-doll-d2')
              # Its size: what is asked, and what is drawn where the part has no room for that.
              size = fight[:doll_size]
              seen = side == 'off' ? nil : fight[:doll_drawn]
              tight = seen ? seen < size : false
              roomy, flip_roomy = fight[:doll_fill]
              button(key: 'battle-doll-fill', label: 'As large as BATTLE has room for', indicator: :check, checked: roomy, disabled: side == 'off', on: { activate: flip_roomy })
              larger = if roomy then seen ? "Larger (now #{seen}%: it fills BATTLE)" : 'Larger'
                       else tight ? "Larger (now #{seen}%: BATTLE has no room for more)" : "Larger (now #{size}%)"
                       end
              button(key: 'battle-doll-up', label: larger,
                     disabled: side == 'off' || roomy || tight || size >= BATTLE_DOLL_SIZE[1], on: { activate: fight[:doll_steps][1] })
              button(key: 'battle-doll-down', label: 'Smaller', disabled: side == 'off' || (roomy ? (seen || size) : [size, seen || size].min) <= BATTLE_DOLL_SIZE[0],
                     on: { activate: fight[:doll_steps][-1] })
            end
            group(key: 'battle-bars-menu', menu: :submenu, label: 'Your bars') do
              size = fight[:bars]
              place, places = fight[:picks]['battle-bars-place']
              button(key: 'battle-bars', label: 'Show them', indicator: :check, checked: !size.nil?, on: { activate: fight[:flip_bars] })
              BATTLE_BARS_PLACES.each do |k, text|
                button(key: "battle-bars-#{k}", label: text, indicator: :radio, checked: place == k, disabled: size.nil? || (k != 'bottom' && side == 'off'), on: { activate: places[k] })
              end
              divider(key: 'battle-bars-d1')
              fight[:own].each { |key, text, on, go| button(key: key, label: text, indicator: :check, checked: on, disabled: size.nil?, on: { activate: go }) }
              divider(key: 'battle-bars-d2')
              button(key: 'battle-bars-up', label: size ? "Larger (now #{size}%)" : 'Larger', disabled: size.nil? || size >= BATTLE_BARS_SIZE[1], on: { activate: fight[:steps][1] })
              button(key: 'battle-bars-down', label: 'Smaller', disabled: size.nil? || size <= BATTLE_BARS_SIZE[0], on: { activate: fight[:steps][-1] })
            end
            group(key: 'battle-map-menu', menu: :submenu, label: 'The map behind the creatures') do
              map = fight[:map]
              aim, aims = fight[:picks]['battle-map-clicks']
              button(key: 'battle-map', label: 'Show it', indicator: :check, checked: map[:on], on: { activate: map[:flip] })
              divider(key: 'battle-map-d1')
              BATTLE_MAP_CLICKS.each { |k, text| button(key: "battle-map-clicks-#{k}", label: text, indicator: :radio, checked: aim == k, disabled: !map[:on], on: { activate: aims[k] }) }
              divider(key: 'battle-map-d2')
              button(key: 'battle-map-up', label: "Stronger (now #{map[:opacity]}%)", disabled: !map[:on] || map[:opacity] >= BATTLE_MAP_OPACITY[1], on: { activate: map[:steps][1] })
              button(key: 'battle-map-down', label: 'Fainter', disabled: !map[:on] || map[:opacity] <= BATTLE_MAP_OPACITY[0], on: { activate: map[:steps][-1] })
              button(key: 'battle-map-plates', label: 'Dark plates behind the names and words on it', indicator: :check, checked: map[:plates], disabled: !map[:on], on: { activate: map[:flip_plates] })
            end
            divider(key: 'd_battle_art')
            busy = fight[:art][:busy]
            button(key: 'battle_art', label: busy ? "Downloading creature pictures: #{busy}" : (fight[:art][:none] ? 'Download the creature pictures' : 'Look for new creature pictures'),
                   disabled: busy ? true : false, on: { activate: fight[:get] })
          end
          if both
            divider(key: 'd_haz')
            button(key: 'haz_story', label: 'Show in the story too', indicator: :check, checked: both[:on], on: { activate: both[:flip] })
            button(key: 'haz_names', label: 'Names on the pictures in the story', indicator: :check, checked: both[:named], on: { activate: both[:flip_named] })
            button(key: 'haz_test', label: 'Test: show every hazard', indicator: :check, checked: both[:test], on: { activate: both[:flip_test] })
          end
          if rtm
            divider(key: 'd_rt')
            RT_STYLES.each do |k|
              button(key: "rts_#{k}", label: RT_STYLE_NAMES[k], indicator: :radio, checked: rtm[:style] == k,
                     on: { activate: rtm[:styles][k] })
            end
            divider(key: 'd_rt_layout')
            RT_LAYOUTS.each do |k|
              button(key: "rtl_#{k}", label: RT_LAYOUT_NAMES[k], indicator: :radio, checked: rtm[:layout] == k,
                     on: { activate: rtm[:layouts][k] })
            end
            divider(key: 'd_rt_cast')
            button(key: 'rt_cast', label: 'Cast roundtime too', indicator: :check, checked: rtm[:cast], on: { activate: rtm[:flip] })
          end
          if combat
            divider(key: 'd_cshow')
            COMBAT_SHOWS.each do |k|
              button(key: "cshow_#{k}", label: COMBAT_SHOW_NAMES[k], indicator: :radio, checked: combat[:show] == k,
                     on: { activate: combat[:shows][k] })
            end
            divider(key: 'd_corder')
            COMBAT_ORDERS.each do |k|
              button(key: "corder_#{k}", label: COMBAT_ORDER_NAMES[k], indicator: :radio, checked: combat[:order] == k,
                     disabled: combat[:show] != 'both', on: { activate: combat[:orders][k] })
            end
            divider(key: 'd_cflip')
            COMBAT_SWITCHES.each do |k, text|
              button(key: k.tr('-', '_'), label: text, indicator: :check, checked: combat[:on][k], on: { activate: combat[:flips][k] })
            end
          end
          if fill
            divider(key: 'd_fill')
            fill[:picks].each do |k, pick|
              button(key: "fill_#{k}", label: FILL_MENU[k], indicator: :radio, checked: fill[:now] == k, on: { activate: pick })
            end
            if fill.key?(:low)
              button(key: 'fill_bottom', label: 'Start from the bottom', indicator: :check, checked: fill[:low], on: { activate: fill[:flip_low] })
            end
          end
          if kinds
            divider(key: 'd_kinds')
            kinds.each { |k, text, on, flip| button(key: "tk_#{k}", label: text, indicator: :check, checked: on, on: { activate: flip }) }
            divider(key: 'd_tacts')
            tacts.each_with_index do |(label, ask, go), i|
              button(key: "tact_#{i}", label: label, **(ask ? { confirm: ask } : {}), on: { activate: go })
            end
          end
          if doll
            divider(key: 'd_doll')
            DOLL_CHOICES.each do |kind|
              have = doll[:have][kind]
              why = kind == 'custom' ? 'pick an image first' : 'not installed'
              button(key: "doll_#{kind}", label: have ? DOLL_MENU_NAMES[kind] : "#{DOLL_MENU_NAMES[kind]} - #{why}", indicator: :radio,
                     checked: doll[:now] == kind, disabled: !have, on: { activate: doll[:picks][kind] })
            end
            button(key: 'doll_file', label: 'Pick my doll image...', on: { activate: doll[:file] })
            button(key: 'doll_hurt', label: 'Eyes, BACK and NERVES only where I am hurt', indicator: :check, checked: doll[:hurt], on: { activate: doll[:flip_hurt] })
            button(key: 'doll_bleed', label: 'Mark the wounds that bleed or are bandaged', indicator: :check, checked: doll[:bleed], on: { activate: doll[:flip_bleed] })
            group(key: 'doll_click_menu', menu: :submenu, label: 'A click on a wound') do
              DOLL_CLICKS.each { |k, text| button(key: "doll_click_#{k}", label: text, indicator: :radio, checked: doll[:click] == k, on: { activate: doll[:clicks][k] }) }
            end
            if doll[:looks]
              button(key: 'doll_looks', label: 'My hair and skin (from PROFILE)', indicator: :check, checked: doll[:looks][:on],
                     on: { activate: doll[:looks][:flip] })
              button(key: 'doll_looks_again', label: 'Read my PROFILE again', disabled: !doll[:looks][:on], on: { activate: doll[:looks][:again] })
              button(key: 'doll_clothes', label: 'Clothes color...', on: { activate: doll[:looks][:clothes] })
            end
          end
          if HOT_PARTS.include?(id)
            button(key: 'tile', label: 'Button color...', on: { activate: proc { events << [:dialog, :tile_open, id] } })
          end
          if here
            go = ->(w) { proc { events << [:quick, *w] } }
            Lode.hot_look_menu(self, opened[:shows], go)
            Lode.hot_add_menu(self, opened[:bars], opened[:pos], go)
            Lode.hot_removed_menu(self, opened[:removed], go)
          end
          if links
            divider(key: 'd_links')
            button(key: 'ql_add', label: 'Add your own link...', on: { activate: links[:add] })
            links[:own].each { |key, text, rm| button(key: "ql_rm_#{key}", label: "Remove my link: #{text}", on: { activate: rm }) }
          end
          if edit
            divider(key: 'd_win')
            button(key: 'win', label: panel ? 'Edit this module...' : 'Edit this stream...', on: { activate: edit })
          end
          divider(key: 'd_tab')
          Lode.tab_menu_entries(self, events, id, tabbed.include?(id))
          divider(key: 'd_reset')
          button(key: 'reset', label: 'Reset to default settings', disabled: !can_reset, confirm: ask, on: { activate: reset })
          button(key: 'hide', label: HIDE_PART, on: { activate: hide })
        end
      end
    end
  end

  # Every part's right-click menu ends with it, the map's and the command line's too.
  HIDE_PART = 'Hide this module'.freeze

  def self.part_hide_proc(events, id)
    @hide_procs = { queue: events } unless @hide_procs && @hide_procs[:queue].equal?(events)
    @hide_procs[id] ||= proc { events << [:dialog, :part_hide, id] }
  end

  # The command line's right-click menu (its frame's: the box you type in has the browser's own).
  def self.prompt_menu(b, events)
    hide = part_hide_proc(events, 'prompt')
    to_settings = part_settings_proc(events, 'prompt')
    settings_label = part_settings_label('prompt')
    b.group(key: 'l6cm_prompt', menu: :context) do
      button(key: 'settings', label: settings_label, on: { activate: to_settings })
      button(key: 'hide', label: HIDE_PART, on: { activate: hide },
             confirm: 'Hide the command line? You could not type until you bring it back: CUSTOMIZE LAYOUT, HIDDEN, Command line.')
    end
  end

  # Where the board starts in this render: under the toolbar's strip, or at
  # the top once the toolbar is moved onto the board (render_l6 sets it).
  def self.l6_top = Thread.current[:lode_top] || L6_TOP

  # How large the toolbar is drawn: the same at every text size, so the board
  # under it never moves (its open menus grow with A+, see l6_grow_menu).
  def self.l6_bar_zoom = L6_BAR_ZOOM

  # The toolbar's height on the board: one row, or two when it does not fit
  # across (rows as it was last laid out).
  def self.l6_bar_h(rows = nil) = (TOOLBAR_H * (rows || @l6_bar_rows || 1) * l6_bar_zoom).ceil

  # How many rows the toolbar takes at a width (board pixels), as it is drawn.
  def self.l6_bar_rows(m, board_w)
    _, _, rows = l6_toolbar(m, {}, (board_w / l6_bar_zoom).floor)
    @l6_bar_rows = rows
  rescue StandardError
    @l6_bar_rows = 1
  end
  L6_COL = 170 # hazards, creatures and treasure: one column per 170 pixels
  L6_STORY_H = 300 # the story's height to start with, under everything L5 has
  L6_STREAM_H = 150 # a custom stream's, under the command line
  L6_BONUS_H = 150 # the Bonuses part's, under the timers
  # Wrayth's quick links (the game's own "main" bar, <openDialog id="quick">):
  # [key, text, what it does, tip]. What it does: a command sent as typed,
  # [:menu, exist] for the game's menu (roleplay..., actions...), or :goals,
  # the GOALS menu: skill goals (the trainer in the browser) and the training windows.
  # ADVANCED shows or hides each (settings quick-<key>).
  QUICK_LINKS = [
    %w[look look look] + ['LOOK: the room again'],
    ['roleplay', 'roleplay...', [:menu, 'qlinkrp'], 'The game\'s roleplay menu: emotes and gestures'],
    ['actions', 'actions...', [:menu, 'qlinkmech'], 'The game\'s actions menu'],
    %w[search search search] + ['SEARCH the room'],
    %w[inventory inventory inventory] + ['INVENTORY: what you wear and carry'],
    ['sheet', 'character sheet', 'info', 'INFO: your stats, skills and experience'],
    ['goals', 'goals...', :goals, 'Skill goals, and the training windows: maneuvers, armor, shield, feats, weapon, ascension'],
    %w[directions directions directions] + ['DIRECTIONS to the places in town'],
    ['assist', 'get assistance', 'assist', 'ASSIST: advice, help, bugs, policy and the assist queue'],
    %w[society society society] + ['SOCIETY: your rank and its abilities'],
    %w[simucoins SimuCoins simucoin] + ['SIMUCOIN: your balance and pending deliveries'],
    ['disarms', 'last disarm', :disarms, 'The rooms you were last disarmed or lost an item in, and a way back (*lode disarms)'],
    ['gone', 'where did it go', :gone, 'The items that left you, where and how (*lode gone)'],
    ['finditems', 'find items', :find_items, 'Search everything you wear, hold and carry (*lode inventory)']
  ].freeze
  QUICK_H = 22 # the part's height: one row of links
  QUICK_ROW = 18
  def self.quick_row = font_scale > 1 ? (QUICK_ROW * font_scale).round : QUICK_ROW
  QUICK_SIZE = 11
  # The smallest a part can be: the quick links are a single row.
  def self.l6_min(id) = id == 'quick' ? [60, QUICK_ROW + 2] : L6_MIN

  # Parts with a wheel of their own.
  def self.l6_wheel?(id) = %w[timers bonuses story].include?(id) || L6_FEEDS.include?(id) || l6_story_id?(id) ||
    L6_LISTS.include?(id) || L6_PANES.include?(id)

  def self.l6_story_id?(id) = id == 'story' || id.start_with?('cs_')
  # The lists the wheel scrolls (L6): the rows past the part's foot.
  L6_LISTS = %w[players creatures treasure buffs debuffs hazards].freeze
  L6_ROOM_LISTS = %w[players creatures treasure hazards].freeze # back to the top in a new room
  # Parts that show everything they have when they fit: when they do not,
  # the wheel moves their contents by pixels (gems, room, hands and the quick links).
  L6_PANES = %w[gems room hands quick bigshot calendar inventory hotbar hotmagic hotfav hotmagic2 hotmagic3].freeze
  # The feeds: story windows when Lich has them (story_native?).
  L6_FEEDS = (%w[speech thoughts announcements] + ESP_CHANNELS.keys).freeze
  ESP_START = [400, 120].freeze # a channel's own module, when first shown
  LIST_STEP = 3 # rows a wheel notch moves a list, as the feeds

  # A part's name: its own, or the custom stream's (from the view).
  def self.l6_name(v, id) = L6_NAMES[id] || ((v || {})[:names] || {})[id] || id

  # L5's arrangement, as L6 starts: [x, y, w, h] for every part. The doll's
  # column is 10 taller than L5's, the doll keeping its NERVES label inside.
  # The rows depend on the icon sizes, so it is worked out again when they change.
  # How wide Custom 1 is as it comes: its parts' right edge.
  def self.l6_default_w = l6_defaults.values.map { |x, _, w, _| x.to_i + w.to_i }.max.to_i

  def self.l6_defaults
    @l6_defaults = nil unless @l6_defaults_sizes == icon_sizes
    @l6_defaults_sizes = icon_sizes
    @l6_defaults ||= begin
      bottom = l3_wide_h + 10
      vx = L5_LEFT_W
      tx = vx + SUITE_W
      hx = tx + SUITE_W
      bw = 2 * L5_COL_W
      haz = hazards_h(L4_HAZARD_ROWS)
      tt = bottom - treasure_h(L4_TREASURE)
      fx = L6_NATURAL['doll'][1]
      d = {
        'gems'      => [0, 4, L5_LEFT_W - L5_ROOM_W, KILLTRACKER_H],
        'room'      => [L5_LEFT_W - L5_ROOM_W, 4, L5_ROOM_W - 92, ROOM_BAND_H],
        'compass'   => [L5_LEFT_W - 92, 4, *L6_NATURAL['compass']],
        'players'   => [0, L4_TOP_H, L5_LEFT_W, players_h(L4_PLAYER_ROWS)],
        'doll'      => [vx, 0, *L6_NATURAL['doll']],
        'bars'      => [vx + L3_BAR_X - 2, 4, *L6_BARS_START],
        'buffs'     => [vx, fx, SUITE_W, effects_h(2)],
        'debuffs'   => [vx, fx + effects_h(2), SUITE_W, effects_h(1, 'debuffs')],
        'hands'     => [vx, fx + effects_h(2) + effects_h(1, 'debuffs'), SUITE_W, bottom - fx - effects_h(2) - effects_h(1, 'debuffs')],
        'timers'    => [tx, 4, SUITE_W, bottom - 4 - L6_BONUS_H],
        'bonuses'   => [tx, bottom - L6_BONUS_H, SUITE_W, L6_BONUS_H],
        'hazards'   => [hx, 4, bw, haz],
        'creatures' => [hx, 4 + haz, bw, tt - 4 - haz],
        'treasure'  => [hx, tt, bw, bottom - tt]
      }
      l4_feed_boxes.each { |kind, top, h| d[kind.to_s] = [0, top, L5_LEFT_W, h] }
      d['announcements'][3] = bottom - d['announcements'][1]
      # The story and the command line across everything, under it.
      d['story'] = [0, bottom + 2, hx + bw, L6_STORY_H]
      d['prompt'] = [0, bottom + 2 + L6_STORY_H, hx + bw, STORY_PROMPT_H]
      d['quick'] = [0, bottom + 2 + L6_STORY_H + STORY_PROMPT_H, hx + bw, QUICK_H]
      d.freeze
    end
  end
end

# Icon sizes, status badges, chips and section headings.

module Lode
  # --- the suite: hands, room, players, creatures, effects ---------------------
  # Each section is drawn in a 200 pixel column from a given top (y0), with a
  # given number of rows, so the compact and large layouts share the code.

  SUITE_W = 200
  # A- / A+: 5% steps to 100%, 10% to 200%, then 25% to 300% (1.1.0). Only
  # the text grows: every part keeps its place and size.
  FONT_RANGE = [0.75, 3.0].freeze
  FONT_STEPS = ((75..100).step(5).to_a + (110..200).step(10).to_a + (225..300).step(25).to_a).map { |p| p / 100.0 }.freeze
  TOOLBAR_H = 13 # the strip along the top with the BG and layout buttons
  GOLD = rgb(232, 200, 120)
  STATUS_TEXT = rgb(236, 150, 120) # a status as words (text only windows)
  EXIT_GRID = [%w[nw n ne], %w[w out e], %w[sw s se]].freeze
  EXIT_LABEL = { 'nw' => 'NW', 'n' => 'N', 'ne' => 'NE', 'w' => 'W', 'out' => 'OUT', 'e' => 'E',
                 'sw' => 'SW', 's' => 'S', 'se' => 'SE', 'up' => U8[0x2191], 'down' => U8[0x2193] }.freeze
  EXIT_WORD = { 'nw' => 'northwest', 'n' => 'north', 'ne' => 'northeast', 'w' => 'west', 'out' => 'out', 'e' => 'east', 'sw' => 'southwest',
                's' => 'south', 'se' => 'southeast', 'up' => 'up', 'down' => 'down' }.freeze
  MODE_SHORT = { 'all' => 'ALL', '3p' => '3P', 'off' => 'OFF', 'you' => 'YOU', 'numbers' => 'NUM', 'damage' => 'DMG' }.freeze
  COMBAT_MODE_TIPS = { 'all' => 'every attack is hidden, also those on you', 'you' => "only creatures' attacks on you and other players show",
                       'numbers' => 'attacks, rolls and damage show', 'damage' => 'attacks show, with their damage added up', 'off' => 'everything shows' }.freeze

  # One type scale for the panels, in Fira Code (Saga's font): captions
  # (uppercase titles and field names, bold), body text (every value, name
  # and line) and the chips' button text. 100% is body text at 12, as Saga
  # shows it; A- / A+ step from there. Color shows state (gold, dim); size
  # and weight do not.
  CAP_SIZE = 10
  BODY_SIZE = 12
  CHIP_SIZE = 7.5
  CHIP_H = 9 # a chip's height
  # In an L6 part a chip is larger, to see and to click (the L6 toolbar is
  # drawn larger as a whole instead, see L6_BAR_ZOOM). 13: a cap height Art draws.
  L6_CHIP_H = 13
  L6_CHIP_SIZE = 10.0
  ROW = 14 # one line of body text
  TITLE_H = 14 # a section title over its hairline; the rows start under it
  # Over 100% text the rows and titles grow with it (A+ goes to 300%), so
  # larger text never runs into the line below; under 100% they keep their size.
  def self.row_px = font_scale > 1 ? (ROW * font_scale).round : ROW
  def self.title_px = font_scale > 1 ? (TITLE_H * font_scale).round : TITLE_H
  # A width that holds text: larger with it over 100%.
  def self.wide_px(px) = font_scale > 1 ? (px * font_scale).round : px

  # Fira Code is monospaced: every character 0.6 of the font size, regular
  # and bold alike (measured in Chrome).
  MONO_W = 60
  # Capitals are wider in most other fonts: about how wide, plain and bold, so
  # a title never runs into what is beside it. The rest is no wider than MONO_W.
  FACE_CAPS = { 'Arial' => [68, 73], 'Helvetica Neue' => [68, 73], 'Liberation Sans' => [68, 73], 'Segoe UI' => [66, 70], 'Tahoma' => [62, 71],
                'Calibri' => [60, 62], 'Verdana' => [71, 81], 'DejaVu Sans' => [71, 81], 'Georgia' => [72, 82], 'Times New Roman' => [70, 74] }.freeze
  FACE_CAPS_OTHER = [70, 78].freeze
  FACE_MONO = /mono|code|courier|consol|console|menlo|monaco|terminal/i
  # A part's font as glyph_w's widths, nil for one as wide as ours.
  def self.face_caps(name)
    name = name.to_s.strip
    name.empty? || name.match?(FACE_MONO) ? nil : FACE_CAPS.fetch(name, FACE_CAPS_OTHER)
  end

  # A leading emoji (with its joiners and variation selectors) and the space after it.
  LEAD_EMOJI = Regexp.new("\\A(\\p{Extended_Pictographic}[#{U8[0xFE0F]}#{U8[0x200D]}#{U8[0x1F3FB]}-#{U8[0x1F3FF]}" \
                           '\p{Extended_Pictographic}]*)\s*').freeze

  LARGE = { players: 10, creatures: 20, creature_h: ROW + 1, badges: 6, hp: true, effects: 2, buffs: 2, debuffs: 2,
            hazards: 3, feet: 4, treasure: 8 }.freeze

  # The status windows: each shows its statuses as text or art, its icons any
  # size from 2 to 72 pixels, in full color or grayscale. The two toolbar
  # buttons set the mode ('icons') and the ink ('icon-color') for all;
  # setup's Window tab the usual sizes
  # ('effect-icons' for buffs and debuffs, 'creature-icons', 'player-icons');
  # a board part's right-click menu or Text style its own (its style's
  # 'status', 'ink' and 'icons'). A combined effects window goes by buffs. Taken
  # from the model by page_size and render (apply_icon_sizes).
  STATUS_WINDOWS = %w[buffs debuffs players creatures battle hotbar hotmagic hotfav hotmagic2 hotmagic3 gems].freeze
  STATUS_MODES = %w[text icons].freeze
  STATUS_MODE_NAMES = { 'text' => 'text only', 'icons' => 'art' }.freeze
  STATUS_INKS = %w[full bw].freeze
  STATUS_INK_NAMES = { 'full' => 'full color', 'bw' => 'grayscale' }.freeze
  STATUS_STYLE_KEYS = %w[status ink icons tile clothes].freeze # a part's style keys that are not its text style
  # A part's fill order: its items row by row (across) or column by column
  # (down). The usual one of each part: TIMERS' fills as it fits (its columns
  # go down a kind at a time, its tiles across).
  FILL_PARTS = { 'creatures' => 'across', 'players' => 'across', 'timers' => 'auto', 'buffs' => 'across', 'debuffs' => 'across',
                 'hotbar' => 'across', 'hotmagic' => 'across', 'hotfav' => 'across', 'hotmagic2' => 'across', 'hotmagic3' => 'across' }.freeze
  FILL_ORDERS = %w[across down].freeze
  FILL_NAMES = { 'auto' => 'As it fits (columns top to bottom, tiles left to right)', 'across' => 'Left to right, row by row',
                 'down' => 'Top to bottom, column by column' }.freeze
  FILL_MENU = { 'auto' => 'Fill as it fits', 'across' => 'Fill left to right', 'down' => 'Fill top to bottom' }.freeze
  # The lists that can start at the bottom of the part and fill upward (the
  # first row nearest the newest story lines). Off: they start at the top.
  BOTTOM_PARTS = %w[creatures players buffs debuffs].freeze
  # The switches a part's own buttons set (NAME / NOUN), back to these by
  # its right-click Reset to default settings.
  PART_SWITCHES = { 'creatures' => { 'creature-names' => 'full', 'target-row' => 'true', 'creature-pictures' => 'true', 'creature-hp-current' => 'false',
                                    'creature-hp-max' => 'false', 'creature-hp-percent' => 'false', 'creature-brief' => 'false', 'creatures-head' => 'true',
                                    **%w[count hazards dead bounty].to_h { |k| ["creature-show-#{k}", 'true'] } },
                    'players' => { 'players-head' => 'true' },
                    'inventory' => { 'inventory-hands' => 'true' },
                    'thoughts' => ESP_KEYS.values.to_h { |key| [key, 'true'] },
                    'bars' => %w[health mana stamina spirit stance burden mind weekly total lum fash rpa scroll].to_h { |k| ["bar-#{k}", 'true'] },
                    'battle' => { 'battle-names' => 'true', 'battle-dead' => 'count', 'battle-health' => 'numbers', 'battle-hazards' => 'false', 'battle-loot' => 'false', 'battle-arrivals' => 'false', 'battle-hazard-lines' => 'false', 'battle-companion' => 'false', 'battle-flavor' => 'false', 'battle-group' => 'false',
                                  'battle-room' => 'false', 'battle-bars' => 'false', 'battle-bars-size' => '100',
                                  'battle-bars-place' => 'bottom', 'battle-face' => 'right', 'battle-formation' => 'dynamic', 'battle-justify' => 'center', 'battle-fixed-size' => '96',
                                  'battle-fixed-space' => '100', 'battle-fixed-rows' => '1', 'battle-doll' => 'right', 'battle-doll-size' => '100', 'battle-doll-debuffs' => 'true',
                                  'battle-doll-buffs' => 'true', 'battle-doll-times' => 'true', 'battle-doll-hurt-only' => 'true', 'battle-doll-hits' => 'true', 'battle-doll-ring' => 'true', 'battle-doll-fill' => 'false', 'battle-doll-status' => 'true', 'battle-doll-actions' => '3',
                                  'battle-map' => 'false', 'battle-map-opacity' => '30', 'battle-map-clicks' => 'creatures', 'battle-map-plates' => 'true',
                                  'battle-fixed-fit' => 'true', 'battle-group-hurt' => 'true', 'battle-group-align' => 'center',
                                  **%w[health mana stamina spirit stance burden mind lum fash rpa scroll rt].to_h { |k| ["battle-bar-#{k}", 'true'] } },
                    'hazards' => { 'story-hazards' => 'auto', 'story-hazard-names' => 'true' }, 'treasure' => { 'treasure-names' => 'full' }, 'doll' => { 'doll' => 'auto', 'doll-looks' => 'true', 'doll-hurt-only' => 'false', 'doll-bleed' => 'true', 'doll-click' => 'auto' },
                    'rt' => { 'rt-style' => 'dial', 'rt-layout' => 'auto', 'rt-cast' => 'true' },
                    'bonuses' => { 'combat-show' => 'both', 'combat-order' => 'together', 'combat-head' => 'true', 'combat-stance' => 'true', 'combat-short' => 'false', 'combat-lines' => 'false' }, 'timers' => { 'timers-hide' => '' },
                    'hotbar' => { 'hot-stance-1' => 'offensive', 'hot-stance-2' => 'defensive', 'hot-own' => '',
                                  'hot-order' => '', 'hot-hidden' => '', 'hot-folded' => '', 'hot-captions' => 'true', 'hot-title' => 'true' },
                    'hotmagic' => { 'hot-magic-own' => '', 'hot-magic-order' => '', 'hot-magic-hidden' => '',
                                    'hot-magic-folded' => '', 'hot-magic-uses-off' => '', 'hot-magic-captions' => 'true', 'hot-magic-title' => 'true',
                                    'hot-magic-times' => 'false', 'hot-magic-hide-running' => 'false' },
                    'hotfav' => { 'hot-favorites' => '', 'hot-magic-favorites' => '', 'hot-favorites-order' => '',
                                  'hot-fav-captions' => 'true', 'hot-fav-times' => 'false', 'hot-fav-title' => 'true' } }
                  .merge(FILL_PARTS.to_h { |id, usual| [id, { "#{id}-fill" => usual }] }) { |_, own, fill| own.merge(fill) }
                  .merge(BOTTOM_PARTS.to_h { |id| [id, { "#{id}-bottom" => 'false' }] }) { |_, own, low| own.merge(low) }.freeze
  # What those switches are, as Reset to default settings names them.
  PART_SWITCH_NAMES = { 'creatures' => 'NAME or NOUN, the target row, the health numbers, the counts and bounty, and whether BATTLE takes its list away', 'treasure' => 'NAME or NOUN',
                        'bars' => 'which bars it shows', 'thoughts' => 'which channels it shows', 'inventory' => 'whether it lists your hands',
                        'battle' => 'its names, health numbers, the dead, the hazards, the players along the top, your bars, your doll and the way the creatures face',
                        'hazards' => 'whether they show behind the story too, and their names there',
                        'doll' => 'which doll, and your own looks on it', 'rt' => 'its look and gauges',
                        'bonuses' => 'average, current and their order', 'timers' => 'the kinds it hides', 'hotbar' => 'what it shows, its stances, its keys, and the buttons you added, customized, moved or removed',
                        'hotmagic' => 'what it shows, its keys, and the buttons you added, customized, moved or removed',
                        'hotfav' => 'what it shows, and which buttons are favorites and their order' }
                      .merge(FILL_PARTS.to_h { |id, _| [id, 'its fill order'] }) { |_, own, fill| "#{own}, #{fill}" }.freeze
  ICON_PX_RANGE = [2, 72].freeze
  ICON_PX_DEFAULTS = { 'buffs' => 36, 'debuffs' => 36, 'players' => 24, 'creatures' => 24, 'battle' => 24, 'hotbar' => 36, 'hotmagic' => 36, 'hotfav' => 36, 'hotmagic2' => 36, 'hotmagic3' => 36, 'gems' => 24 }.freeze
  ICON_SIZE_SETTING = { 'buffs' => :effects, 'debuffs' => :effects, 'players' => :players, 'creatures' => :creatures, 'gems' => :gems }.freeze
  # The sizes by name before 1.39.0 (--effect-icons=large still works).
  LEGACY_ICON_PX = { 'xxlarge' => 48, 'xlarge' => 40, 'large' => 32, 'medium' => 24, 'small' => 16 }.freeze
  # A size in pixels from a number or a legacy name; else nil.
  def self.icon_px(value)
    n = if value.is_a?(Numeric) then value.positive? ? value.round : nil
        else LEGACY_ICON_PX[value.to_s] || (value.to_s.match?(/\A\d+(?:\.\d+)?\z/) ? value.to_f.round : nil)
        end
    n&.clamp(*ICON_PX_RANGE)
  end

  # A status mode; older ones (line, lich, emoji) are art now.
  def self.status_mode(value)
    v = value.to_s
    STATUS_MODES.include?(v) ? v : (%w[art line lich emoji].include?(v) ? 'icons' : nil)
  end

  # 'full' (full color) or 'bw' (grayscale), nil for anything else. 'color' was one color, by use.
  def self.status_ink(value) = { 'full' => 'full', 'color' => 'full', 'bw' => 'bw', 'gray' => 'bw', 'grey' => 'bw', 'grayscale' => 'bw' }[value.to_s]

  # { window => { px:, mode:, mono: } }, from the toolbar's mode and ink, the usual sizes
  # and each part's own style.
  def self.status_windows(m)
    given = m[:icon_sizes] || {}
    styles = m[:styles] || {}
    global = status_mode(m[:icons]) || 'icons'
    ink = status_ink(m[:icon_color]) || 'full'
    STATUS_WINDOWS.to_h do |win|
      st = styles[win].is_a?(Hash) ? styles[win] : {}
      px = icon_px(st['icons']) || icon_px(given[ICON_SIZE_SETTING[win]]) || ICON_PX_DEFAULTS[win]
      own = status_ink(st['ink']) || ink
      look = { px: px, mode: status_mode(st['status']) || global, mono: own == 'bw' }
      if HOT_PARTS.include?(win) # the buttons' own color, and what is behind them
        tile = hex_rgb(st['tile'])
        look.merge!(tile: tile ? true : false, back: tile || hex_rgb(m[:background]) || BG)
      end
      [win, look.freeze]
    end.freeze
  end

  def self.icon_sizes = @icon_sizes || (@icon_sizes_default ||= status_windows({}))

  # The parts that can do without their heading, each by a switch of its own.
  HEAD_PARTS = { 'creatures' => 'creatures-head', 'players' => 'players-head' }.freeze
  HEAD_NAMES = { 'creatures' => 'Its heading (CREATURES, NAME / NOUN and the counts)', 'players' => 'Its heading (PLAYERS and how many)' }.freeze

  # The parts with their heading off, for the model; and as the render half reads it.
  def self.headless_view(s = settings) = HEAD_PARTS.select { |_, key| s[key] == false }.keys
  def self.no_head?(id) = Array(@headless).include?(id.to_s)

  def self.apply_icon_sizes(m)
    @headless = (m[:l6] || {})[:headless]
    @fill = m[:fill]
    @fill_bottom = m[:fill_bottom]
    @icon_sizes = status_windows(m)
  end

  # A part's fill orders to choose from (TIMERS' as it fits too).
  def self.fill_choices(id) = FILL_PARTS[id.to_s] == 'auto' ? ['auto', *FILL_ORDERS] : FILL_ORDERS

  # A part's fill order from its setting: one of its choices, else the usual one.
  def self.fill_setting(id, value)
    v = value.to_s.downcase
    fill_choices(id).include?(v) ? v : FILL_PARTS[id.to_s]
  end

  # Every part's fill order, for the model.
  def self.fill_view(s = settings) = FILL_PARTS.to_h { |id, _| [id, fill_setting(id, s["#{id}-fill"])] }

  # As the render half reads it (the model's, by apply_icon_sizes).
  def self.fill_of(id) = (@fill || {})[id.to_s] || FILL_PARTS[id.to_s] || 'across'
  def self.fill_down?(id) = fill_of(id) == 'down'

  # The lists that start at the bottom, for the model.
  def self.bottom_view(s = settings) = BOTTOM_PARTS.select { |id| s["#{id}-bottom"] == true }

  def self.fill_bottom?(id) = Array(@fill_bottom).include?(id.to_s)

  # Where row r of a list's rows in view is drawn: counted from the top, or from the bottom.
  def self.view_row(id, r, rows) = fill_bottom?(id) ? rows - 1 - r : r

  # A list's scroll bar, its thumb at the bottom while the list starts there.
  def self.list_bar_for(id, l, x, y, h, first, rows, total)
    list_bar(l, x, y, h, fill_bottom?(id) ? [total - rows - first, 0].max : first, rows, total)
  end

  # The window an effects list draws as: buffs or debuffs, a combined one as buffs.
  def self.fx_window(win) = win.to_s == 'debuffs' ? 'debuffs' : 'buffs'
  def self.window_px(win) = icon_sizes.fetch(win.to_s)[:px]
  def self.window_mode(win) = icon_sizes.fetch(win.to_s)[:mode]
  def self.text_window?(win) = window_mode(win) == 'text'
  def self.window_mono?(win) = icon_sizes.fetch(win.to_s)[:mono] ? true : false
  def self.window_ink(win) = window_mono?(win) ? 'bw' : 'full'

  # An effect: its icon, the ring around it, the step to the next, a row with its time under it.
  # Over 100% text the icons grow with it, so they stay as easy to see as their times.
  def self.fx_px(win = 'buffs') = font_scale > 1 ? (window_px(fx_window(win)) * font_scale).round : window_px(fx_window(win))
  def self.fx_ring(win = 'buffs') = fx_px(win) + 6
  # Wide enough for the time under it too, which grows with A+ while the icon keeps its size.
  def self.fx_pitch(win = 'buffs') = [fx_px(win) + 8, text_w('00m', CAP_SIZE, strong: true).ceil + 4].max
  def self.fx_row(win = 'buffs') = fx_px(win) + (font_scale > 1 ? (16 * font_scale).round : 16)
  def self.list_px(kind) = window_px(kind)
  # A list row tall enough for its icons, at least ROW; text only: ROW.
  def self.list_row(kind) = text_window?(kind) ? row_px : [row_px, list_px(kind) + 4].max
  def self.cr_h(row_h) = [row_h, list_row(:creatures)].max
  def self.pc_row = list_row(:players)
  def self.l4_player_h = [L4_PLAYER_H, pc_row].max

  def self.players_h(rows) = title_px + 2 + pc_row * rows

  # The creatures heading: the title, or the counts' icons when they are
  # taller (text only: the title).
  def self.cr_head_h
    return 0 if no_head?('creatures')

    text_window?(:creatures) ? title_px : [title_px, list_px(:creatures) + 4].max
  end

  # The heading, two lines, the bounty button row, the rows.
  # extra: the onslaught and bounty lines' wrapped lines (cr_info_extra).
  def self.creatures_top(y0, extra = 0) = y0 + cr_head_h + 2 * cr_line_h + extra + chip_h + 3 # under the bounty's chip

  # c: creatures_state. With the bounty off, the list has its room.
  def self.creatures_extra(c, w)
    return cr_info_extra((c || {})[:lines], w) unless (c || {}).dig(:shows, 'bounty') == false

    -(2 * in_window('creatures') { cr_line_h }) - chip_h
  end

  # A count on a line of its own, its icon px large.
  def self.cr_count_h(px) = text_window?(:creatures) ? row_px : [row_px, px + 2].max

  # The onslaught and bounty lines: an icon half the creatures' size, never under the text.
  def self.cr_line_px = (list_px(:creatures) * 0.5).round.clamp(row_px - 1, [36, row_px - 1].max)
  def self.cr_line_h = text_window?(:creatures) ? row_px : [row_px, cr_line_px + 1].max
  def self.effects_h(rows, win = 'buffs') = title_px + fx_row(win) * rows

  # Cuts text to max characters (fewer when the text is drawn larger).
  def self.clip(text, max)
    max = [(max / font_scale).floor, 4].max
    text = text.to_s.strip
    text.length > max ? "#{text[0, max - 2].rstrip}.." : text
  end

  # Cuts text to fit room pixels at size (before A- / A+), ending in "..".
  def self.clip_w(text, room, size, strong: false)
    text = text.to_s.strip
    return text if text_w(text, size, strong: strong) <= room

    "#{text[0, fit_chars(text, room - text_w('..', size, strong: strong), size, strong: strong)].rstrip}.."
  end

  # How many leading characters of text fit in room pixels at size.
  def self.fit_chars(text, room, size, strong: false)
    k = size * font_scale / 100.0
    used = 0.0
    text.each_char.with_index do |c, i|
      used += glyph_w(c, strong) * k
      return i if used > room
    end
    text.length
  end

  # Breaks text into lines that fit room pixels at size, at spaces when it can.
  def self.wrap_w(text, room, size)
    lines = []
    rest = text.to_s.strip
    until rest.empty?
      cut = [fit_chars(rest, room, size), 1].max
      if cut < rest.length
        space = rest.rindex(' ', cut)
        cut = space if space && space > cut / 2
      end
      lines << rest[0, cut].rstrip
      rest = rest[cut..].lstrip
    end
    lines.empty? ? [''] : lines
  end

  def self.hairline(layers, x, y, w)
    return if no_dividers?

    layers << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: 1, color: rgb(150, 158, 172, 0.45) }
  end

  # True while drawing L6 parts with their titles off (part-titles).
  def self.no_titles? = Thread.current[:lode_bare] ? true : false
  # True while drawing L6 parts with their divider lines off (part-dividers).
  def self.no_dividers? = Thread.current[:lode_nolines] ? true : false

  # A section title over a hairline. With titles off, neither: the line
  # underlines the title. With divider lines off, the title alone.
  # h: a taller heading (the title centred in it, the line under it).
  def self.section(layers, y, title, w: SUITE_W, h: title_px)
    return if no_titles?

    label(layers, 4, y + (h - title_px) / 2, w - 8, title_px - 2, title, CAPTION, size: CAP_SIZE, strong: true)
    hairline(layers, 4, y + h - 2, w - 8)
  end

  # The status mode being drawn: the window's own while one is drawn
  # (in_window), else the toolbar's.
  def self.status_now = Thread.current[:lode_status] || 'icons'

  # True while a window shows its statuses as words.
  def self.text_mode? = status_now == 'text'

  # True while a window draws in grayscale: white and grays on its background.
  def self.mono? = Thread.current[:lode_mono] ? true : false
  MONO_INK = rgb(240, 243, 248)

  MONO_STATUS = rgb(186, 192, 204) # a status as words, a shade under the name beside it
  def self.status_text = mono? ? MONO_STATUS : STATUS_TEXT

  # Layers with their colours taken out, for black and white: anything
  # coloured is white, the greys stay. keep: colours left as they are (the
  # background's, and one you picked).
  def self.to_mono(layers, keep = [])
    kept = [track, *keep].compact.map { |c| c.values_at(:r, :g, :b) }
    layers.map do |ly|
      at = { rectangle: :color, label: :foreground, image: :tint }[ly[:kind]]
      c = at && ly[at]
      next ly unless c.is_a?(Hash)

      three = c.values_at(:r, :g, :b)
      top = three.max
      sat = top - three.min
      next ly if sat <= 12 || kept.include?(three)

      v = sat > 60 && top >= 120 ? 255 : top
      ly.merge(at => c.merge(r: v, g: v, b: v))
    end
  end

  # The parts drawn in the game's own colours or yours.
  MONO_NEVER = (%w[story map quick speech thoughts announcements] + ESP_CHANNELS.keys).freeze
  def self.part_mono?(id)
    return false if MONO_NEVER.include?(id) || id.start_with?('cs_', 'cp_')

    STATUS_WINDOWS.include?(id) ? window_mono?(id) : mono?
  end

  # Draws the block in a status window's own mode and ink.
  def self.in_window(win, mono: window_mono?(win))
    was = Thread.current[:lode_status]
    was_mono = Thread.current[:lode_mono]
    Thread.current[:lode_status] = window_mode(win)
    Thread.current[:lode_mono] = mono
    yield
  ensure
    Thread.current[:lode_status] = was
    Thread.current[:lode_mono] = was_mono
  end

  # The toolbar buttons' order: text only, art; full color, grayscale.
  def self.next_status_mode(current) = STATUS_MODES[((STATUS_MODES.index(status_mode(current) || 'icons') || 0) + 1) % STATUS_MODES.size]
  STATUS_CHIP = { 'text' => 'TEXT', 'icons' => 'ART' }.freeze
  def self.next_status_ink(current) = STATUS_INKS[((STATUS_INKS.index(status_ink(current) || 'full') || 0) + 1) % STATUS_INKS.size]
  STATUS_INK_CHIP = { 'full' => 'FULL COLOR', 'bw' => 'GRAYSCALE' }.freeze

  # Where READ sends what it reads, in its tip and the settings.
  READER_TO = { 'auto' => "your screen reader when one is running, else the computer's voice",
                'screen' => 'your screen reader (Narrator, NVDA, JAWS)', 'voice' => "the computer's voice",
                'both' => "your screen reader and the computer's voice" }.freeze

  def self.reader_tip(rd)
    to = READER_TO[rd[:now] || rd[:to]] || READER_TO['auto']
    if rd[:on]
      "Reading aloud to #{to}. Click to stop reading. Ctrl hushes the voice; SETTINGS, Screen reader picks what is read"
    else
      "Read new game text aloud to #{to}. Type *lode read to switch it from the command line; SETTINGS, Screen reader picks what is read"
    end
  end

  def self.status_toggle_tip(mode)
    "Statuses: #{STATUS_MODE_NAMES[mode]} in every window; click for #{STATUS_MODE_NAMES[next_status_mode(mode)]} " \
      '(right-click a window for its own and its icon size)'
  end

  def self.status_ink_tip(ink)
    "Statuses, hotbars and roundtime: #{STATUS_INK_NAMES[ink]} in every window; click for #{STATUS_INK_NAMES[next_status_ink(ink)]} " \
      '(right-click a window for its own)'
  end

  # A status, effect, profession or count: its picture (StatusArt), in full
  # color, or white in grayscale. lich: the picture's name, when its spec
  # alone does not say; name: an effect with a picture of its own; ink: a
  # color of its own in grayscale.
  def self.icon(layers, src, spec, x, y, size, tip = nil, lich: nil, prof: nil, name: nil, ink: nil)
    return unless spec && src[:pics]

    art = StatusArt.pick(spec, slug: lich, prof: prof, name: name)
    layers << { kind: :image, x: x, y: y, w: size, h: size, **StatusArt.image(src, art, ink: ink) }
    layers << { kind: :region, key: "tip_#{x}_#{y}", x1: x, y1: y, x2: x + size, y2: y + size, label: tip } if tip
  end

  # A small rounded chip, lit (gold) or dim, with an optional click region.
  # Its tip starts with its words, and says when it is on: what a screen reader
  # speaks (and speech control listens for) is what is on the button.
  # state: another word than on for one that is lit, '' for none.
  def self.chip(layers, src, x, y, w, text, lit, key: nil, tip: nil, dim: false, activates: !dim, fixed: false, state: 'on')
    h = chip_h(fixed: fixed)
    if h == CHIP_H # a small one: a pixel more above and below, so its outline clears the letters
      y -= 1
      h += 2
    end
    button_shape(layers, src, x, y, w, h, lit, dim: dim)
    label(layers, x, y, w, h, text, lit ? DARK : (dim ? rgb(150, 158, 172, 0.6) : VALUE), align: :center,
          size: chip_size, strong: true, fixed: fixed)
    (chips = Thread.current[:lode_chips]) && (chips[layers.last] = true)
    layers << { kind: :region, key: key, x1: x, y1: y, x2: x + w, y2: y + h, label: spoken_tip(text, tip, lit ? state : ''), activates: activates } if key
  end

  # A tip that starts with the words drawn. (No symbol: an arrow or a mark is no word.)
  def self.spoken_tip(text, tip, state = '')
    word = text.to_s.gsub(/[^\x20-\x7e]/, ' ').squeeze(' ').strip.sub(/[. ]+\z/, '')
    tip = tip.to_s
    state = '' if !state.to_s.empty? && tip.match?(/\b#{state}\b/i) # it says so itself
    head = [tip.downcase.start_with?(word.downcase) ? nil : word, state.to_s.empty? ? nil : state].compact.join(', ')
    return tip if head.empty?
    return "#{word}, #{state}#{tip[word.size..]}"[0, 500] if tip.downcase.start_with?(word.downcase)

    (tip.empty? ? head : "#{head}: #{tip}")[0, 500]
  end

  # Whether chips draw at L6's larger size (while an L6 part is drawn).
  def self.big_chips? = Thread.current[:lode_chip] ? true : false

  # Over 100% text a chip grows with its words, but not one of fixed size (the toolbar's).
  def self.chip_h(fixed: false)
    h = big_chips? ? L6_CHIP_H : CHIP_H
    fixed || font_scale <= 1 ? h : (h * font_scale).round
  end

  def self.chip_size = big_chips? ? L6_CHIP_SIZE : CHIP_SIZE
  def self.chip_pad = big_chips? ? 12 : 8

  # One character's width in hundredths of the font size. Joiners and
  # variation selectors take none; symbols (another script's emoji too) about 1.37.
  def self.glyph_w(char, strong)
    o = char.ord
    if o.between?(32, 126)
      face = o.between?(65, 90) && Thread.current[:lode_face] # a capital in a part's own font
      return face ? face[strong ? 1 : 0] : MONO_W
    end
    return 0 if o == 0xFE0F || o == 0x200D || o.between?(0x1F3FB, 0x1F3FF)

    o >= 0x2600 ? 137 : 60
  end

  # How wide text is drawn at this render's text size (A- / A+), in pixels.
  def self.text_w(text, size, strong: false)
    text.to_s.each_char.sum { |c| glyph_w(c, strong) } * size * font_scale / 100.0
  end

  def self.chip_width(text) = (text_w(text, chip_size, strong: true) + chip_pad).round

  # One exit cell of the compass: lit and clickable when the exit is open.
  def self.exit_cell(l, src, exits, dir, x, y, w, h)
    open = exits.include?(dir)
    arrow = %w[up down].include?(dir)
    button_shape(l, src, x, y, w, h, open, dim: true)
    label(l, x, y, w, h, EXIT_LABEL[dir], open ? DARK : rgb(150, 158, 172, 0.5), align: :center,
                                         size: arrow ? (h > 14 ? 11 : 9) : (w > 14 ? 8 : 6), strong: true, fixed: true)
    l << { kind: :region, key: "exit_#{dir}", x1: x, y1: y, x2: x + w, y2: y + h, label: "#{dir.upcase}: go #{EXIT_WORD[dir]}", activates: true } if open
  end

  # L# and U# on one line from x. @return the x after them.
  def self.room_numbers(l, room, x, y)
    [['L#', room[:lich]], ['U#', room[:uid]]].each do |cap, value|
      cw = (text_w(cap, CAP_SIZE, strong: true) + 3).ceil
      label(l, x, y, cw, row_px, cap, CAPTION, size: CAP_SIZE, strong: true)
      vw = (text_w(value || '?', BODY_SIZE) + 8).ceil
      label(l, x + cw, y, vw, row_px, value || '?', VALUE, size: BODY_SIZE)
      x += cw + vw
    end
    x
  end

  ROOM_BAND_H = 58 # L4's room: three compass rows of 18

  # The players filters as [key, text, lit, tip], and whether they are dim
  # (the filters not running). Lit means on; off is just the name, dark.
  # FLARES and COMBAT add their mode and cycle through them as eplayer does.
  # long spells the names out.
  def self.filter_chips(s, long: false)
    f = s[:filters] || {}
    dim = !f[:live]
    why = dim ? ' (the filters are not running)' : ''
    mode = ->(v) { v.nil? || v.to_s == 'off' ? '' : " #{long ? v.to_s.upcase : (MODE_SHORT[v] || '?')}" }
    chips = [['spam', 'SPAM', f[:spam], "Spam filter: #{f[:spam] ? 'on' : 'off'}#{why}"],
             ['flare', "#{long ? 'FLARES' : 'FLR'}#{mode.(f[:flare])}", f[:flare] && f[:flare] != 'off',
              "Flare filter: #{f[:flare] || 'unknown'}; click for the next mode#{why}"],
             ['combat', "#{long ? 'COMBAT' : 'CMBT'}#{mode.(f[:combat])}", f[:combat] && f[:combat] != 'off',
              "Combat filter: #{[f[:combat] || 'unknown', COMBAT_MODE_TIPS[f[:combat]]].compact.join(', ')}; click for the next mode#{why}"],
             ['animals', long ? 'ANIMALS' : 'ANML', f[:animals], "Animal filter: #{f[:animals] ? 'on' : 'off'}#{why}"]]
    [chips, dim]
  end

  # A chip's width at the toolbar's fixed text size.
  def self.fixed_chip_width(text) = (text_w(text, chip_size, strong: true) / font_scale + chip_pad).round

  # FILTERS and its chips along the toolbar row (L4), from x.
  def self.toolbar_filters(l, src, s, x)
    chips, dim = filter_chips(s, long: true)
    fw = (text_w('FILTERS', CHIP_SIZE, strong: true) / font_scale).ceil + 2
    label(l, x, 2, fw, 10, 'FILTERS', CAPTION, size: CHIP_SIZE, strong: true, fixed: true)
    x += fw + 2
    chips.each do |key, text, lit, tip|
      cw = fixed_chip_width(text)
      chip(l, src, x, 2, cw, text, lit && !dim, key: "pf_#{key}", tip: tip, dim: dim, fixed: true)
      x += cw + 3
    end
    x
  end
end

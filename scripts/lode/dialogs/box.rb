# The in-page dialog: frame, buttons, lists and colour pickers.

module Lode
  # --- the in-page dialogs (L6): Wrayth's Options, in this window -------------
  # HIGHLIGHTS, TRIGGERS, MACROS and SETTINGS along the toolbar open one of
  # these over the board instead of a window of its own (the setup command
  # opens them here too while the suite shows L6). A dialog's changes stay in
  # a draft until Okay; Cancel and the x drop them. The state and the saving
  # are the dialog_* methods by setup; these draw d, dialog_view's hash.
  DIALOG_TOOLS = [
    ['highlights', 'HIGHLIGHTS', 'Text highlights: the preset colors, your own highlights, names and ignores'],
    ['triggers', 'TRIGGERS', 'Commands sent when the game says something'],
    ['macros', 'MACROS', 'Keys that send commands, and their sets'],
    ['settings', 'SETTINGS', 'Options for the whole window and for each part, a tab each'],
    ['advanced', 'ADVANCED', 'Wrayth\'s advanced options: links, local echo, scroll back, sound and the quick links']
  ].freeze
  DIALOG_TITLES = { 'highlights' => 'Text Highlights', 'triggers' => 'Triggers', 'macros' => 'Macros',
                    'settings' => 'Settings', 'advanced' => 'Advanced Options', 'style' => 'Text Style',
                    'windows' => 'Custom Streams', 'panels' => 'Custom Modules', 'transfer' => 'Import / Export',
                    'layouts' => 'Layouts', 'training' => 'Training', 'inventory' => 'Inventory', 'repeated' => 'Repeated Lines' }.freeze
  # The parts a panel of your own can hold: the drawn ones (the story, the
  # streams, the map and the command line are windows of their own).
  L6_PANEL_PARTS = %w[gems room compass players speech thoughts announcements doll bars buffs debuffs hands timers bonuses rt hazards
                      creatures treasure quick bigshot calendar hotbar hotmagic].concat(ESP_CHANNELS.keys).freeze
  OWN_PANEL_RX = /\Acp_u[0-9a-z]{4,16}\z/
  # The game's streams a window of your own can show (as Wrayth's stream
  # windows do): [stream id, what it is called here].
  WINDOW_SOURCES = [%w[familiar Familiar], %w[death Deaths], ['logons', 'Arrivals and departures'], %w[group Group],
                    %w[atmospherics Atmospherics], %w[whispers Whispers], %w[thoughts Thoughts], %w[speech Speech]].freeze
  # A window of your own's id (Saga's are cs_ and Saga's own id).
  OWN_WINDOW_RX = /\Acs_u[0-9a-z]{4,16}\z/
  HL_TABS = %w[Preset Custom Names Ignore].freeze
  TRANSFER_TABS = %w[Import Export].freeze # IMPORT/EXPORT's tabs
  DIALOG_W = 680
  DIALOG_LIST_H = 250 # a table's height before it scrolls
  DIALOG_MIN_W = 360 # the narrowest a dialog is drawn, or sized by its grip
  DIALOG_MAX = 4000 # the widest, and the most height its grip adds
  DIALOG_GRIP = 14 # the size grip in a dialog's bottom right corner
  DIALOG_HEAD_H = 22 # the title strip that moves it
  SETTINGS_SCROLL_H = 510 # a SETTINGS tab's height (as tall as its list of tabs); it scrolls past that

  # The height the user added to the open dialog with its grip: its list or
  # scrolling box grows by that much (dialog_box sets it while it draws).
  def self.dialog_grow = @dialog_grow.to_i

  # A dialog's list or scrolling box: base pixels tall, and as much taller
  # as the grip added. The box always has that height (as Wrayth's lists do),
  # so the dialog grows by exactly as much as the grip is dragged.
  def self.dialog_grew? = @dialog_grew ? true : false

  def self.dialog_area(base)
    @dialog_grew = true
    base + dialog_grow
  end

  # The dialog's title strip and size grip handlers: the same procs on every
  # render, as l6_pointer's, or WebUI drops the drag.
  def self.dialog_pointer(events, kind)
    @dialog_pointers = { queue: events } unless @dialog_pointers && @dialog_pointers[:queue].equal?(events)
    @dialog_pointers[kind] ||= {
      pointer_press: proc do |ev|
        events << [:l6, :press, 'dlg', kind, ev.payload[:x].to_i, ev.payload[:y].to_i, 1.0, 0, 0, ev.payload[:click_count].to_i]
      end,
      pointer_motion: proc { |ev| Lode.l6_motion(events, ev.payload[:x].to_i, ev.payload[:y].to_i) },
      pointer_release: proc { |ev| events << [:l6, :release, ev.payload[:x].to_i, ev.payload[:y].to_i] }
    }
  end

  # The title strip's drawing: grip dots, the title, and the tip that says
  # it moves the dialog.
  def self.dialog_head_layers(title, w)
    h = DIALOG_HEAD_H
    l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: h, color: rgb(0, 0, 0) },
         { kind: :rectangle, mode: :fill, x: 0, y: h - 1, w: w, h: 1, color: EDGE_DIM }]
    3.times { |r| 2.times { |c| l << { kind: :rectangle, mode: :fill, x: 6 + 4 * c, y: 5 + 5 * r, w: 2, h: 2, color: rgb(150, 158, 172) } } }
    l << { kind: :label, x: 20, y: 0, w: [w - 24, 1].max, h: h, text: title.to_s, align: :start, font_unit: :px, font_size: 14,
           font_family: FONT, foreground: rgb(232, 236, 242), emphasis: :strong }
    l << { kind: :region, key: 'dlg_head_drag', x1: 0, y1: 0, x2: w, y2: h,
           label: 'Drag here to move this window. Double-click: back where it starts.' }
    l
  end

  def self.dialog_grip_layers
    g = DIALOG_GRIP
    l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: g, h: g, color: rgb(0, 0, 0) }]
    [[g - 4, 3], [g - 8, 7], [g - 12, 11]].each do |x, n|
      n.times { |i| l << { kind: :rectangle, mode: :fill, x: x + i, y: g - 2 - i, w: 1, h: 1, color: GOLD } } if x >= 0
    end
    l << { kind: :region, key: 'dlg_grip', x1: 0, y1: 0, x2: g, y2: g,
           label: 'Drag to make this window bigger. Double-click: back to its usual size.' }
    l
  end

  # Wrayth's palette, colour for colour from its Text Highlights: 24 across,
  # 5 down. Its transparent (and on Preset, default) blocks take the right
  # of the last two rows.
  DIALOG_PALETTE = [
    %w[ffff90 ffd2a1 ff9099 ff6699 ff3399 ff00a1 ff0000 ff3300 ff6600 ff9000 ffd200 ffff00 33ff08 39cc00 399900 296b00 293900 291808 08007b 333399
       336699 2999a1 4ae3b9 33f390],
    %w[ffffde ffd6ce ffa0e6 ff6bd2 e916b3 ea0ecc e70000 ff3333 e65a29 f89439 e7bd18 fff147 31e739 80ff80 298c31 316339 312931 291831 2108e7 3129ce
       184aad 319cce 29d6ce 29f7ce],
    %w[ffffff ffcefb ff94f7 e67bf7 fb31ff ff00fb ff0063 a5186b ff6b73 ffa077 e2cb6d 9ca510 00b529 008421 005218 104a39 292963 441477 0000ff 2108d6
       3163f7 2994f7 29ceff 65f9e9],
    %w[ffefff c698f7 a008d6 470062 390852 50185a 4a2142 4a1818 523131 7b3900 5a4a31 304000 292129 393939 52525a 73736b b5b5b5 000000 ffffff],
    %w[000000 000080 008000 008080 800000 800080 808000 c0c0c0 808080 0000ff 00ff00 00ffff ff0000 ff00ff ffff00 e1e1e1 a0a0a0 606060 ffffff]
  ].map { |row| row.map { |h| "##{h}".freeze }.freeze }.freeze
  PAL_X = 18 # a palette cell's step across and down
  PAL_Y = 17
  DIALOG_ROW_H = 17 # a coloured list's row
  DLG_TEXT = rgb(193, 193, 193) # the story's own text colour, for a phrase with none
  DLG_FRAME = PANEL_EDGE

  # A Saga colour (#rrggbb or #rrggbbaa) as WebUI's rgba, else nil.
  def self.dlg_rgb(hex)
    m = hex.to_s.match(/\A#(\h{2})(\h{2})(\h{2})(\h{2})?\z/)
    m && rgb(m[1].hex, m[2].hex, m[3].hex, m[4] ? (m[4].hex / 255.0).round(3) : 1.0)
  end

  # Under the toolbar while a dialog or a menu is open: the board dimmed for
  # a dialog, clear for a menu; a click on it closes either, nothing kept.
  # For the mouse alone (Esc closes a dialog), so it is no stop for Tab. The
  # toolbar is inert under a dialog, and a click on it lands here: its
  # buttons are here too, each where it is drawn, and still work.
  def self.l6_backdrop(b, m, scale, cw, ch, events, bar, bar_at, bar_zoom)
    dim = m[:dialog] ? [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: cw, h: ch, color: rgb(6, 8, 12, 0.55) }] : []
    tip = QUIET_TIP # no tip over the whole board: a click anywhere off it closes it, as everywhere
    layers = dim + [{ kind: :region, key: m[:dialog] ? 'dlg_off' : 'menu_off', x1: 0, y1: 0, x2: cw, y2: ch, label: tip }]
    if m[:dialog]
      x = bar_at[:x] / scale
      y = bar_at[:y] / scale
      bar.each do |ly|
        next unless ly[:kind] == :region && ly[:key] != 'menu_off'

        layers << { kind: :region, key: ly[:key], x1: (x + ly[:x1] * bar_zoom).round, y1: (y + ly[:y1] * bar_zoom).round,
                    x2: (x + ly[:x2] * bar_zoom).round, y2: (y + ly[:y2] * bar_zoom).round, label: ly[:label] }
      end
    end
    layers = trim(layers)
    b.composite(key: 'l6_off', placement: { x: 0, y: 0 }, width: cw, height: [ch, 1].max, scale: scale, layers: layers,
                surface_events: true, on: { surface_activate: surface_proc(layers) { |key| events << [:region, key] } })
  end

  # A drawing's clicks for the mouse alone: its regions are no buttons, so
  # Tab does not stop at every row or color of it. (A real control beside it
  # does the same from the keyboard.)
  def self.mouse_layers(layers) = layers.map { |ly| ly[:kind] == :region ? ly.except(:activates) : ly }

  # The handler of such a drawing: go gets the key of the region clicked.
  def self.surface_proc(layers, &go)
    proc do |ev|
      at = ev.payload
      key = at[:region] || region_at(layers, at[:x].to_i, at[:y].to_i)
      go.call(key.to_s) if key && at[:button].to_s == 'primary'
    end
  end

  # The region drawn last at x, y, nil for none.
  def self.region_at(layers, x, y)
    hit = layers.reverse_each.find { |ly| ly[:kind] == :region && x >= ly[:x1] && x < ly[:x2] && y >= ly[:y1] && y < ly[:y2] }
    hit && hit[:key]
  end

  # Where the focus goes as a dialog opens, and as a question over it closes:
  # the first control that is not its title's X. Only then; a redraw or a
  # change in the dialog leaves the focus where you put it.
  FOCUS_TYPES = %i[text_input textarea number_input select button toggle checkbox radio slider].freeze

  def self.first_control(draft)
    draft.children.each do |c|
      next if c.cid.end_with?('columns:dlg_head') || c.props[:hidden] || c.props[:disabled]
      return c.cid if FOCUS_TYPES.include?(c.type)

      found = first_control(c)
      return found if found
    end
    nil
  end

  # The focus facility moves the focus when this changes.
  def self.dialog_focus_rev(d)
    # (A question over it, and FIND's box, which starts empty again: with each.)
    return 1_500_000_000 + d[:rev].to_i * 1000 + d[:ed].to_i if d[:prompt] || d[:kind] == 'inventory'

    1_900_000_000 + (d[:rev].to_i % 2_000_000) * 100 + d[:pn].to_i % 100
  end

  # The open dialog over the board, which is dimmed behind it (the toolbar
  # stays live), and a question of its own over it (Add..., Edit...).
  # @return [String, nil] the cid of the box to focus
  def self.dialog_box(b, events, d, scale, _cw, ch, page_w)
    top = (l6_top * scale).round
    # Training is as wide as Custom 1 starts (its table has six columns); the rest are Wrayth's size.
    room = [page_w.floor - 16, DIALOG_MIN_W].max
    geo = d[:geo] || {}
    width = (geo[:w] || (%w[training inventory].include?(d[:kind]) ? [l6_default_w, DIALOG_W].max : DIALOG_W)).clamp(DIALOG_MIN_W, room)
    # Dragged: where it was let go, kept on the page (its title strip at least).
    px = (geo[:x] || ((page_w - width) / 2).floor).clamp(0, [page_w.floor - width, 0].max)
    py = (geo[:y] || top + 6).clamp(0, [top + (ch * scale).round - DIALOG_HEAD_H - 16, 0].max)
    @dialog_grow = geo[:grow].to_i.clamp(0, DIALOG_MAX)
    @dialog_at = [px, py, width, @dialog_grow]
    @dialog_grew = false
    out = { w: width - 18 }
    cancel = proc { events << [:dialog, :cancel] }
    move = dialog_pointer(events, :dlg_move)
    size = dialog_pointer(events, :dlg_size)
    head = dialog_head_layers(d[:title], width - 18 - 36)
    grip = dialog_grip_layers
    box = nil
    b.instance_exec do
      box = group(key: "dlg_#{d[:kind]}_#{d[:rev]}", placement: { x: px, y: py }, width: width, padding: 8, border_width: 1, radius: 4,
                  a11y_role: 'dialog', a11y_label: d[:title].to_s,
                  border_color: Lode::PANEL_EDGE, background: Lode::PANEL_BG) do
        columns(key: 'dlg_head', count: 2, weights: [1, 0], row_align: :center) do
          overlay(slot: '0', key: 'dlg_move', pointer_events: true, pointer_tracking: true, on: move) do
            composite(key: 'dlg_head_c', width: width - 18 - 36, height: Lode::DIALOG_HEAD_H, scale: 1, layers: head)
          end
          button(slot: '1', key: 'dlg_x', label: 'X', tooltip: 'Close without saving (as Cancel, or Esc)', a11y_label: 'X, close without saving', on: { activate: cancel })
        end
        case d[:kind]
        when 'highlights' then Lode.dialog_highlights(self, events, d, out)
        when 'triggers' then Lode.dialog_triggers(self, events, d, out)
        when 'macros' then Lode.dialog_macros(self, events, d, out)
        when 'advanced' then Lode.dialog_advanced(self, d, out)
        when 'style' then Lode.dialog_style(self, events, d, out)
        when 'windows' then Lode.dialog_windows(self, events, d, out)
        when 'panels' then Lode.dialog_panels(self, events, d, out)
        when 'transfer' then Lode.dialog_transfer(self, events, d, out)
        when 'layouts' then Lode.dialog_layouts(self, events, d, out)
        when 'training' then Lode.dialog_training(self, events, d, out)
        when 'inventory' then Lode.dialog_inventory(self, events, d, out)
        when 'repeated' then Lode.dialog_repeated(self, events, d, out)
        else Lode.dialog_settings(self, events, d, out)
        end
        # A dialog with no list to make taller grows by blank room above its buttons.
        stack(key: 'dlg_spacer', height: Lode.dialog_grow) { nil } if !Lode.dialog_grew? && Lode.dialog_grow.positive?
        text(key: "dlg_note_#{d[:ed]}", content: d[:note], tone: d[:error] ? :danger : :positive) if d[:note] && !d[:prompt]
        refs = out[:refs] || {}
        ok = proc { |ev| events << [:dialog, :ok, refs.transform_values { |r| ev.submission[r.cid] }] }
        columns(key: 'dlg_foot', count: 2, weights: [1, 0], row_align: :end) do
          text(slot: '0', key: 'dlg_foot_gap', content: ' ')
          stack(slot: '1', key: 'dlg_foot_btns', orientation: :horizontal, gap: 6) do
            okb = out[:ok] || {}
            button(key: 'dlg_ok', label: okb[:label] || 'Okay', variant: :primary, tooltip: okb[:tooltip] || 'Save these changes and close',
                   disabled: okb[:disabled] ? true : false, **(okb[:confirm] ? { confirm: okb[:confirm] } : {}),
                   **(refs.empty? ? {} : { submit: refs.values }), on: { activate: ok }) unless out[:no_ok]
            button(key: 'dlg_cancel', label: out[:cancel] || 'Cancel', tooltip: out[:cancel] ? 'Close' : 'Close without saving',
                   on: { activate: cancel })
            # The size grip, in the corner.
            overlay(key: 'dlg_size', pointer_events: true, pointer_tracking: true, vertical_align: :end, on: size) do
              composite(key: 'dlg_grip_c', width: Lode::DIALOG_GRIP, height: Lode::DIALOG_GRIP, scale: 1, layers: grip)
            end
          end
        end
      end
    end
    # (Below a table's header: WebUI keeps that header over anything placed later.)
    dialog_prompt(b, events, d, out, px + 40, py - 6 + { 'highlights' => 96, 'training' => 270 }.fetch(d[:kind], 150), width - 80) if d[:prompt]
    d[:prompt] ? out[:focus] : (out[:focus] || first_control(box))
  end

  # A switch whose change is kept in the draft at once (name: its draft key).
  def self.dialog_check(b, events, d, name, label, on, tip = nil, disabled: false)
    b.checkbox(key: "dlg_c_#{name}_#{d[:rev]}_#{d[:ed]}", label: label, checked: on ? true : false, disabled: disabled,
               **(tip ? { tooltip: tip } : {}), on: { change: proc { |ev| events << [:dialog, :flag, name, ev.payload[:value] ? true : false] } })
  end

  # Wrayth's buttons over a list: Add... Edit... Delete Reset... on the left;
  # on the right sort by Color / Content / Length, or what right: draws.
  # labels: the four buttons' words (Macros say Create... and Delete...).
  def self.dialog_buttons(b, events, d, what, reset: nil, sort: false, labels: %w[Add... Edit... Delete Reset...], right: nil)
    has = d[:sel].is_a?(Integer)
    fire = ->(*a) { proc { events << [:dialog, *a] } }
    b.columns(key: 'dlg_btns', count: 2, weights: [1, 0], row_align: :end) do
      stack(slot: '0', key: 'dlg_btnl', orientation: :horizontal, gap: 8) do
        button(key: 'dlg_add', label: labels[0], tooltip: "A new #{what}", on: { activate: fire.(:add) })
        button(key: 'dlg_edit', label: labels[1], disabled: !has, tooltip: "Change the #{what} picked in the list", on: { activate: fire.(:edit) })
        button(key: 'dlg_del', label: labels[2], disabled: !has, tooltip: "Delete the #{what} picked in the list",
               **(labels[2].end_with?('...') ? { confirm: "Delete this #{what}?" } : {}), on: { activate: fire.(:delete) })
        button(key: 'dlg_reset', label: labels[3], confirm: reset, tooltip: reset, on: { activate: fire.(:reset) }) if reset
      end
      stack(slot: '1', key: 'dlg_btnr', orientation: :horizontal, gap: 6) do
        if sort
          text(key: 'dlg_sortby', content: 'sort by', tone: :neutral)
          %w[Color Content Length].each do |s|
            key = s.downcase
            button(key: "dlg_sort_#{key}", label: s, variant: d[:sort] == key ? :primary : :default, tooltip: "List them by #{key}",
                   on: { activate: fire.(:sort, key) })
          end
        end
        right&.call(self)
      end
    end
  end

  # A list of phrases, each drawn in its own colours on black as Wrayth lists
  # them; a click picks one (arrow: the Preset list's pointer). items: Hashes
  # with :i (the index to pick), :text, :color, :background, :bold, :italic, :underline.
  def self.dialog_list(b, events, d, items, name, w, h, arrow: false)
    h = dialog_area(h)
    pick = proc { |ev| events << [:dialog, :into, ev.payload[:value].to_i] if ev.payload[:value].to_s.match?(/\A\d+\z/) }
    rows = [items.size * DIALOG_ROW_H + 4, h].max
    chunks = items.each_slice(120).to_a
    chunks = [[]] if chunks.empty?
    box = w
    w -= 20 # the scrollbar's room
    b.group(key: "dlg_lb_#{name}", width: box, padding: 0, border_width: 1, radius: 0, border_color: Lode::PANEL_EDGE,
            background: Lode.rgb(0, 0, 0)) do
      scroll(key: "dlg_ls_#{name}_#{d[:rev]}_#{d[:tkey]}", height: h, **Lode.dialog_list_at(d, items, h)) do
        chunks.each_with_index do |chunk, ci|
          last = ci == chunks.size - 1
          ch = last ? rows - ci * 120 * DIALOG_ROW_H : chunk.size * DIALOG_ROW_H
          l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: ch, color: Lode.rgb(0, 0, 0) }]
          if items.empty?
            Lode.label(l, 8, 6, w - 16, 14, 'Nothing here yet: Add... makes one.', Lode.rgb(150, 158, 172), size: 12, fixed: true)
          end
          chunk.each_with_index do |it, j|
            y = 2 + j * DIALOG_ROW_H
            if it[:i] == d[:sel]
              l << { kind: :rectangle, mode: :fill, x: 0, y: y, w: w, h: DIALOG_ROW_H, color: Lode.rgb(44, 66, 108) }
              l << { kind: :label, x: 3, y: y + 1, w: 14, h: 14, text: U8[0x25BA], font_unit: :px, font_size: 12,
                     font_family: Lode::FONT, foreground: Lode.rgb(64, 170, 255) } if arrow
            end
            text = it[:text].to_s
            room = w - 28
            text = "#{text[0, (room / 7.3).floor - 2]}.." if Lode.text_w(text, 12) / Lode.font_scale > room
            tw = [Lode.text_w(text, 12, strong: it[:bold]) / Lode.font_scale + 4, room].min
            if (bg = Lode.dlg_rgb(it[:background]))
              l << { kind: :rectangle, mode: :fill, x: 20, y: y + 1, w: tw, h: DIALOG_ROW_H - 2, color: bg }
            end
            fg = Lode.dlg_rgb(it[:color]) || DLG_TEXT
            l << { kind: :label, x: 22, y: y + 1, w: room, h: 15, text: text.empty? ? ' ' : text, font_unit: :px, font_size: 12,
                   font_family: Lode::FONT, foreground: fg, emphasis: it[:bold] ? :strong : :normal,
                   font_style: it[:italic] ? :italic : :normal }
            l << { kind: :rectangle, mode: :fill, x: 22, y: y + 14, w: tw - 4, h: 1, color: fg } if it[:underline]
            l << { kind: :region, key: "row_#{it[:i]}", x1: 0, y1: y, x2: w, y2: y + DIALOG_ROW_H, label: text[0, 80].then { |s| s.empty? ? 'row' : s } }
          end
          composite(key: "dlg_lc_#{name}_#{ci}", width: w, height: ch, scale: 1, layers: l, surface_events: true,
                    on: { surface_activate: Lode.surface_proc(l) { |key| events << [:dialog, :region, key] } })
        end
      end
    end
    return if items.empty?

    # The same list for the keyboard and a screen reader: arrows, or the first letters.
    b.component(:select, key: "dlg_lp_#{name}_#{d[:rev]}_#{d[:tkey]}", label: 'Picked', width: box, options: dialog_list_options(items, d[:sel]),
                         value: d[:sel].is_a?(Integer) ? d[:sel].to_s : '', tooltip: 'Picks one in the list: type its first letters, or use the arrow keys',
                         on: { change: pick })
  end

  LIST_PICK_MAX = 500 # a select's most options: those around the one picked

  def self.dialog_list_options(items, sel)
    at = items.index { |it| it[:i] == sel } || 0
    from = (at - LIST_PICK_MAX / 2).clamp(0, [items.size - LIST_PICK_MAX, 0].max)
    list = items[from, LIST_PICK_MAX].map { |it| { value: it[:i].to_s, label: it[:text].to_s.strip.empty? ? '(blank)' : it[:text].to_s[0, 120] } }
    sel.is_a?(Integer) ? list : [{ value: '', label: 'None yet' }] + list
  end

  # The picked row brought into view, once for each pick.
  def self.dialog_list_at(d, items, h)
    at = d[:sel].is_a?(Integer) && items.index { |it| it[:i] == d[:sel] }
    return {} unless at && d[:into].to_i.positive?

    { scroll_position: [(at * DIALOG_ROW_H) - ((h - DIALOG_ROW_H) / 2), 0].max, scroll_revision: d[:into] }
  end

  # Wrayth's text and background squares (the background behind, lower
  # right; checkered when it has none): click one to colour it next.
  def self.dialog_swatch_layers(fg, bg, target)
    l = []
    square = lambda do |x, y, s, hex|
      l << { kind: :rectangle, mode: :fill, x: x, y: y, w: s, h: s, color: DLG_FRAME }
      if (c = dlg_rgb(hex))
        l << { kind: :rectangle, mode: :fill, x: x + 3, y: y + 3, w: s - 6, h: s - 6, color: c }
      else
        l << { kind: :rectangle, mode: :fill, x: x + 3, y: y + 3, w: s - 6, h: s - 6, color: rgb(255, 255, 255) }
        n = ((s - 6) / 4.0).ceil
        n.times do |cy|
          n.times do |cx|
            next unless (cx + cy).odd?

            l << { kind: :rectangle, mode: :fill, x: x + 3 + cx * 4, y: y + 3 + cy * 4, w: [4, s - 6 - cx * 4].min,
                   h: [4, s - 6 - cy * 4].min, color: rgb(0, 0, 0) }
          end
        end
      end
    end
    tx, ty, ts = 18, 17, 30
    bx, by, bs = 36, 35, 22
    square.(bx, by, bs, bg)
    square.(tx, ty, ts, fg)
    sx, sy, ss = target == 'background' ? [bx, by, bs] : [tx, ty, ts]
    l << { kind: :rectangle, mode: :stroke, x: sx - 2.5, y: sy - 2.5, w: ss + 5, h: ss + 5, color: GOLD, line_width: 2 }
    label(l, 12, 0, 60, 13, 'text', VALUE, size: 11, fixed: true)
    label(l, 0, 61, 92, 13, 'background', VALUE, size: 11, fixed: true)
    l << { kind: :region, key: 'tgt_color', x1: tx, y1: ty, x2: tx + ts, y2: ty + ts, label: 'Color the text', activates: true }
    l << { kind: :region, key: 'tgt_color_name', x1: 8, y1: 0, x2: 50, y2: 13, label: 'Color the text', activates: true }
    l << { kind: :region, key: 'tgt_background', x1: tx + ts, y1: by, x2: bx + bs, y2: by + bs, label: 'Color the background', activates: true }
    l << { kind: :region, key: 'tgt_background_low', x1: bx, y1: ty + ts, x2: tx + ts, y2: by + bs, label: 'Color the background',
           activates: true }
    l << { kind: :region, key: 'tgt_background_name', x1: 0, y1: 61, x2: 92, y2: 75, label: 'Color the background', activates: true }
    l
  end

  # The modern palette: a named row for each color, pale to nearly black.
  # [name, hue, strength]
  MODERN_COLORS = [['Red', 0, 0.75], ['Orange', 26, 0.8], ['Yellow', 50, 0.8], ['Lime', 85, 0.6], ['Green', 130, 0.5], ['Teal', 175, 0.6],
                   ['Blue', 210, 0.7], ['Indigo', 240, 0.6], ['Purple', 275, 0.6], ['Pink', 325, 0.7], ['Brown', 25, 0.35], ['Gray', 0, 0]].freeze
  MODERN_SHADES = 16
  MODERN_PALETTE = MODERN_COLORS.to_h do |name, hue, strength|
    [name, (0...MODERN_SHADES).map do |i|
      # Gray runs all the way from white to black.
      light = strength.zero? ? 1 - (i / (MODERN_SHADES - 1.0)) : 0.95 - (i * 0.058)
      amp = strength * [light, 1 - light].min
      rgb = [0, 8, 4].map do |n|
        k = (n + (hue / 30.0)) % 12
        ((light - (amp * [k - 3, 9 - k, 1].min.clamp(-1, 1))) * 255).round
      end
      format('#%02x%02x%02x', *rgb).freeze
    end.freeze]
  end.freeze
  # Which palette every color choice shows (settings 'palette').
  PALETTE_NAMES = { 'modern' => 'Modern: a row for each color, light to dark', 'classic' => "Classic: Wrayth's own colors" }.freeze
  MODERN_STEP = [24, 15].freeze
  MODERN_LEFT = 48 # the names' column

  def self.palette_style = settings['palette'] == 'classic' ? 'classic' : 'modern'

  # [width, height] of a palette as it is drawn.
  def self.palette_size(style)
    return [24 * PAL_X + 2, DIALOG_PALETTE.size * PAL_Y + 2] if style == 'classic'

    [MODERN_LEFT + (MODERN_SHADES * MODERN_STEP[0]) + 2, ((MODERN_PALETTE.size + 1) * MODERN_STEP[1]) + 6]
  end

  # The modern palette, the color in use framed; transparent, default or
  # usual along its foot, as the classic one has them at its right.
  def self.modern_palette_layers(current, blocks)
    w, h = palette_size('modern')
    sx, sy = MODERN_STEP
    l = [{ kind: :rectangle, mode: :fill, x: MODERN_LEFT, y: 0, w: w - MODERN_LEFT, h: (MODERN_PALETTE.size * sy) + 2, color: rgb(0, 0, 0) }]
    framed = nil
    MODERN_PALETTE.each_with_index do |(name, shades), r|
      y = 2 + (r * sy)
      label(l, 0, y, MODERN_LEFT - 4, sy - 2, name, CAPTION, size: 10, fixed: true)
      shades.each_with_index do |hex, c|
        x = MODERN_LEFT + 2 + (c * sx)
        l << { kind: :rectangle, mode: :fill, x: x, y: y, w: sx - 2, h: sy - 2, color: hex_rgb(hex) }
        l << { kind: :region, key: "pal_#{hex.delete('#')}", x1: x, y1: y, x2: x + sx - 2, y2: y + sy - 2, label: "#{name} #{hex}", activates: true }
        framed ||= [x, y] if hex == current
      end
    end
    l << { kind: :rectangle, mode: :stroke, x: framed[0] - 1, y: framed[1] - 1, w: sx, h: sy, color: GOLD, line_width: 2 } if framed
    bw = (w - MODERN_LEFT) / blocks.size
    blocks.each_with_index { |(text, key, tip), i| palette_block(l, MODERN_LEFT + (i * bw), h - 17, bw - 2, 17, text, key, tip) }
    l
  end

  def self.palette_block(l, x, y, w, h, text, key, tip)
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: h, color: rgb(106, 106, 106) }
    label(l, x, y + ((h - 13) / 2), w, 13, text, rgb(236, 236, 236), align: :center, size: 10, fixed: true)
    l << { kind: :region, key: key, x1: x, y1: y, x2: x + w, y2: y + h, label: tip, activates: true }
  end

  # The palette, the colour in use framed; transparent (no colour) and on
  # Preset default (Saga's own) at the right.
  def self.dialog_palette_layers(current, presets, usual: false, style: 'modern')
    none = ['transparent', 'pal_none', 'No colour (transparent)']
    blocks = if usual then [['usual', 'pal_default', "The panel's usual colour"]]
             elsif presets then [none, ['default', 'pal_default', "Saga's own colour"]]
             else [none]
             end
    return modern_palette_layers(current, blocks) unless style == 'classic'

    w, h = palette_size(style)
    l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: h, color: rgb(0, 0, 0) }]
    framed = nil
    DIALOG_PALETTE.each_with_index do |row, r|
      row.each_with_index do |hex, c|
        x = 2 + c * PAL_X
        y = 2 + r * PAL_Y
        l << { kind: :rectangle, mode: :fill, x: x, y: y, w: PAL_X - 2, h: PAL_Y - 2, color: hex_rgb(hex) }
        l << { kind: :region, key: "pal_#{r}_#{c}", x1: x, y1: y, x2: x + PAL_X - 2, y2: y + PAL_Y - 2, label: hex, activates: true }
        framed ||= [x, y] if hex == current
      end
    end
    if framed
      l << { kind: :rectangle, mode: :stroke, x: framed[0] - 1, y: framed[1] - 1, w: PAL_X, h: PAL_Y, color: GOLD, line_width: 2 }
    end
    rows = 2 / blocks.size
    blocks.each_with_index do |(text, key, tip), i|
      palette_block(l, 2 + 19 * PAL_X, 2 + (3 + i) * PAL_Y, 5 * PAL_X - 2, rows * PAL_Y - 2, text, key, tip)
    end
    l
  end

  # A colour typed whole: #rrggbb or #rrggbbaa, the # optional.
  HEX_WHOLE = /\A#?(?:\h{6}|\h{8})\z/.freeze

  # The colour row: the two squares, the palette and a typed #rrggbb.
  def self.dialog_colors(b, events, d, fg, bg, presets: false, disabled: false)
    target = d[:target] == 'background' ? 'background' : 'color'
    # The field shows it whole: a see-through one is #rrggbbaa. The palette frames its #rrggbb.
    current = (target == 'color' ? fg : bg).to_s.downcase
    region = proc { |key| events << [:dialog, :region, key] unless disabled }
    pick_target = proc { |ev| events << [:dialog, :target, ev.payload[:value].to_s] }
    hex_go = proc { |ev| events << [:dialog, :pick, ev.submission.values.first.to_s] }
    # A whole colour pasted or typed takes at once; a part of one waits. So does
    # a see-through one with only its last two digits taken off: new ones may
    # follow, and Enter takes it as it is.
    hex_typed = proc do |ev|
      v = ev.payload[:value].to_s.strip
      part = current.size == 9 && v.downcase.delete_prefix('#') == current[1, 6]
      events << [:dialog, :pick, v] if v.match?(HEX_WHOLE) && !part
    end
    swatch = mouse_layers(dialog_swatch_layers(fg, bg, target))
    palette = mouse_layers(dialog_palette_layers(current[0, 7], presets, style: d[:palette]))
    pw, ph = palette_size(d[:palette])
    b.instance_exec do
      stack(key: 'dlg_colors', orientation: :horizontal, gap: 8) do
        composite(key: 'dlg_swatch', width: 92, height: 76, scale: 1, layers: swatch, surface_events: true,
                  on: { surface_activate: Lode.surface_proc(swatch, &region) })
        composite(key: 'dlg_palette', width: pw, height: ph, scale: 1, layers: palette, surface_events: true,
                  on: { surface_activate: Lode.surface_proc(palette, &region) })
        # (The words of its label are the squares' own: text and background.)
        stack(key: 'dlg_hexes', gap: 6, align: :end) do
          component(:select, key: "dlg_tgt_#{d[:rev]}_#{d[:tab]}", value: target, width: 104, disabled: disabled, a11y_label: 'Color of',
                             options: [{ value: 'color', label: 'Text' }, { value: 'background', label: 'Background' }],
                             tooltip: 'Which one the next color is for (or click its square)', on: { change: pick_target })
          hex = text_input(key: "dlg_hex_#{d[:rev]}_#{d[:ed]}_#{target}_#{current.delete('#')}", value: current, placeholder: '#rrggbb',
                           max_length: 9, width: 104, disabled: disabled, a11y_label: 'Color as #rrggbb', tooltip: 'Or type or paste a colour: #rrggbb, or #rrggbbaa for a see-through one (aa: 00 clear, ff solid)',
                           change_mode: :input, on: { submit: hex_go, change: hex_typed })
          submit(hex, [hex])
        end
      end
    end
  end

  # HIGHLIGHTS: Wrayth's Text Highlights tabs.
  def self.dialog_highlights(b, events, d, out)
    tab = d[:tab].to_i
    b.tabs(key: "dlg_tabs_#{d[:rev]}", names: HL_TABS, selected: tab,
           on: { select: proc { |ev| events << [:dialog, :tab, ev.payload[:index].to_i] } }) do
      HL_TABS.each_with_index do |name, i|
        group(key: "dlg_tab_#{i}", slot: name) do
          next unless i == tab

          case i
          when 0 then Lode.dialog_presets(self, events, d, out)
          when 3 then Lode.dialog_ignores(self, events, d, out)
          else Lode.dialog_hl_list(self, events, d, out)
          end
        end
      end
    end
  end
end

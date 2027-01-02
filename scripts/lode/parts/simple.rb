# The simple page: one column of text and real buttons.

module Lode
  # --- the simple page ------------------------------------------------------------
  # The same game without the drawings: the story, the command line, then
  # every part of your layout as text and buttons under a heading, in one
  # column as wide as the window. The browser's own zoom works on it (Ctrl
  # and +), Tab goes from button to button, and a screen reader reads it as
  # any web page. What each part shows and does is taken from its drawing
  # (l6_part_layers), so a change to a part is a change here too.
  SIMPLE_TIP = 'One column of text and plain buttons: for a screen reader, the keyboard, or very large text (Ctrl and + zooms it)'.freeze
  SIMPLE_CMD = /\A\*lode\s+simple\s*\z/i.freeze
  SIMPLE_ORDER = %w[bars rt hands room compass map creatures battle players doll hazards treasure buffs debuffs timers bonuses hotmagic hotbar hotfav
                    gems bigshot calendar inventory quick speech thoughts announcements].concat(ESP_CHANNELS.keys).freeze
  SIMPLE_OPEN = %w[bars rt hands room compass creatures players doll].freeze # those open until you say
  SIMPLE_W = 620 # each part is drawn this wide, and as tall as it needs, so no name is cut
  SIMPLE_H = 6000
  SIMPLE_NARROW = { 'timers' => 250 }.freeze # one column, so each heading is over its own rows
  SIMPLE_PAD = 10
  SIMPLE_BAR = 18 # the page's scroll bar
  SIMPLE_BUTTON_W = 230 # the narrowest a button gets before there are fewer in a row
  SIMPLE_MAX = 200 # buttons and lines of one part
  SIMPLE_TEXT = 16 # its text at 100%, in pixels

  def self.simple_open = settings['simple-open'].is_a?(Array) ? settings['simple-open'] : SIMPLE_OPEN

  # The parts it lists: your layout's, those of its modules and behind its tabs too, and the map.
  def self.simple_ids(v)
    ids = (v[:rects] || {}).keys + (v[:tabs] || []).flat_map { |g| g[:ids] }
    ids += ids.flat_map { |id| Array((v[:panels] || {}).dig(id, :parts)) }
    own = ids.uniq.select { |id| id.start_with?('cs_') }
    (SIMPLE_ORDER & (ids + ['map'])) + own # the map in words needs no map on the layout
  end

  def self.simple_px(k = 1.0) = (SIMPLE_TEXT * font_scale * k).round(1).clamp(6, 96)

  def self.render_simple(ui, m, src, events)
    battle_map_on_page(false)
    w, h = m[:window] || [900, 900]
    top_was = Thread.current[:lode_top]
    bare_was = Thread.current[:lode_bare]
    Thread.current[:lode_top] = 0
    Thread.current[:lode_bare] = true # no titles in the drawings: each has a heading here
    over = simple_over(ui, m, src, events, w, h)
    cmd = ask = nil
    unless over
      inner = [w - (2 * SIMPLE_PAD) - SIMPLE_BAR, 120].max
      ui.group(key: 'simple', padding: SIMPLE_PAD, border_width: 0, radius: 0, margin: 0, background: BG) do
        stack(key: 'sp_all', gap: 10) do
          Lode.simple_boxes(self, m, events, inner)
          Lode.simple_separated(self, m[:track])
          Lode.simple_tools(self, m, events, inner)
          Lode.simple_heading(self, 'sp_h_story', 'Story')
          Lode.simple_story(self, m, events, 'story', inner, [(h * 0.45).round, 140].max)
          cmd = Lode.simple_prompt(self, m, events, inner)
          Lode.simple_ids(m[:l6] || {}).each { |id| ask = Lode.simple_part(self, m, src, events, id, inner) || ask }
          Lode.simple_hidden(self, m, events, inner)
        end
      end
      story_menu(ui, events, m[:story_menu]) if m[:story_menu]
      set_menu = (m[:prompt] || {})[:set_menu]
      macro_menu(ui, events, set_menu) if set_menu
    end
    simple_facilities(ui, m, over || (ask && [ask, 1_100_000_000 + m[:map_words][:dialog][:rev].to_i]), cmd)
  ensure
    Thread.current[:lode_top] = top_was
    Thread.current[:lode_bare] = bare_was
  end

  # A dialog, or a box that asks something, has the page to itself.
  # @return [Array, nil] what the focus goes to and its revision
  def self.simple_over(ui, m, src, events, w, h)
    box = m[:quick_box]
    return nil unless m[:dialog] || box

    out = nil
    ui.overlay(key: 'simple_over', positioned: true) do
      if m[:dialog]
        cid = Lode.dialog_box(self, events, m[:dialog], 1.0, w, h, w)
        out = [cid, Lode.dialog_focus_rev(m[:dialog])]
      else
        out = [Lode.quick_box(self, events, box, 1.0, w, h, src: src), 1_200_000_000 + box[:rev].to_i]
      end
    end
    out
  end

  # The disarms and what left you: over the top of the page, as in the full
  # window. They open by themselves, in a fight too, so the story and the
  # command line stay and keep the focus.
  def self.simple_boxes(ui, m, events, w)
    return unless m[:gone_box] || m[:disarm_box]

    ui.overlay(key: 'simple_boxes', positioned: true) do
      Lode.disarm_box(self, events, m[:disarm_box], 1.0, w) if m[:disarm_box]
      Lode.gone_draw(self, events, m[:gone_box], 1.0, w) if m[:gone_box]
    end
  end

  # Who is apart from your group, in words.
  def self.simple_separated(ui, apart)
    return unless apart

    lost = apart[:lost] || []
    words = lost.any? ? "YOUR GROUP IS SEPARATED. #{lost.join('; ')}" : apart[:quiet].to_a.join('; ')
    ui.text(key: 'sp_apart', content: words[0, 4000], font_size: simple_px(1.2), font_unit: :px, foreground: lost.any? ? MAP_MATE_LOST : VALUE, emphasis: lost.any? ? :strong : :normal)
  end

  # The focus, the keys and what is read aloud, as the full window has them.
  # Tab is left to the browser here, whatever it does in the full window.
  def self.simple_facilities(ui, m, over, cmd)
    rd = m[:reader]
    if rd && rd[:screen] && !rd[:text].to_s.empty?
      ui.facility(:announce, { text: rd[:n].to_i.odd? ? "#{rd[:text]} " : rd[:text], politeness: :polite })
    end
    if (toast = take_macro_note || take_toast)
      ui.facility(:notify, { text: toast, level: :info })
    end
    target, rev = over || [cmd, (m[:prompt] || {})[:focus].to_i]
    if macro_keys?
      keys = if m[:dialog] then [{ code: 'Escape', state: 0, in_text: true }]
             elsif over && m[:quick_box] then m[:quick_box][:key_for] && hot_key_capture
             else macro_keymap(recall: !over).reject { |k| k[:code] == 'Tab' } # Up and Down stay with the map's note or Find box
             end
      ui.facility(:keymap, keys) if keys
      caret = (m[:prompt] || {})[:caret]
      ui.facility(:focus_caret, caret.clamp(0, 65_536)) if caret && !over
    end
    return unless target

    ui.facility(:focus, target)
    ui.facility(:focus_revision, rev.clamp(1, 2_147_483_647))
  end

  # A heading a screen reader can jump to.
  def self.simple_heading(b, key, text)
    b.text(key: key, content: text, a11y_role: 'heading', emphasis: :strong, font_size: simple_px(1.15), font_unit: :px)
  end

  # Buttons side by side, as many in a row as the page has room for.
  # list: [key, words, spoken name, what it does, what it asks first (or nil)]; a press of one keeps the focus on it.
  def self.simple_buttons(b, key, list, inner)
    cols = (inner / (SIMPLE_BUTTON_W * [font_scale, 1.0].max)).floor.clamp(1, 6)
    fs = simple_px
    b.grid(key: key, cols: cols, gap: 6) do
      list.each do |k, words, name, go, ask|
        button(key: k, label: words[0, 500], a11y_label: name[0, 500], font_size: fs, font_unit: :px, on: { activate: go }, **(ask ? { confirm: ask } : {}))
      end
    end
  end

  def self.simple_tools(b, m, events, inner)
    go = ->(region) { proc { events << [:region, region] } }
    pct = "#{((m[:font] || 1.0).to_f * 100).round}%"
    rd = m[:reader] || {}
    simple_heading(b, 'sp_h_tools', 'LODE')
    list = [['sp_full', 'Full window', 'Full window: leave the simple page', go.('design_simple')],
            ['sp_down', 'Smaller text', "Smaller text, now #{pct}", go.('font_down')], ['sp_up', 'Larger text', "Larger text, now #{pct}", go.('font_up')],
            ['sp_read', "Read aloud: #{rd[:on] ? 'on' : 'off'}", "Read aloud: #{rd[:on] ? 'on' : 'off'}. #{reader_tip(rd)}"[0, 500], go.('reader_toggle')]]
    list += DIALOG_TOOLS.map { |kind, text, tip| ["sp_dlg_#{kind}", text.capitalize, "#{text.capitalize}: #{tip}", go.("dlg_#{kind}")] }
    simple_buttons(b, 'sp_tools', list, inner)
  end

  # One of Lich's story windows, or its last lines where Lich has none.
  def self.simple_story(b, m, events, id, w, h)
    view = (m[:story] || {})[id]
    style = (m[:styles] || {})[id]
    return b.text(key: "sp_none_#{id}", content: 'The scrolling story window is off (SETTINGS, Story).') unless m[:story_native]

    b.overlay(key: "sp_s_#{id}", positioned: true, width: w, height: h) do
      Lode.story_window(self, events, id, view, 0, 0, w, h, 1.0, Lode.part_back(style, BG), top: 0, style: style)
    end
  end

  def self.simple_prompt(b, m, events, inner)
    pr = m[:prompt] || {}
    box = nil
    ask = pr[:ask] ? "The macro asks: #{pr[:ask]}"[0, 200] : 'Command line (Enter sends; Up and Down: earlier ones)'
    send = proc { events << [:prompt, :submit, Lode.prompt_text.dup] }
    fs = simple_px
    b.instance_exec do
      box = text_input(key: "cmd_#{pr[:rev].to_i.clamp(1, 2_147_483_647)}", value: pr[:text].to_s, label: ask, change_mode: :input, width: inner,
                       font_family: FONT, font_size: fs, font_unit: :px, on: { change: proc { |ev| Lode.prompt_typed(ev.payload[:value]) }, submit: send })
    end
    box.cid
  end

  # One part: its heading, a button that shows or hides it, its options and what is on it.
  # @return [String, nil] a box the map has open, to take the focus
  def self.simple_part(b, m, src, events, id, inner)
    name = l6_name(m[:l6], id)
    open = (m[:simple_open] || SIMPLE_OPEN).include?(id)
    toggle = proc { events << [:simple, :toggle, id] }
    fs = simple_px
    ask = nil
    b.stack(key: "sp_p_#{id}", gap: 6) do
      Lode.simple_heading(self, "sp_h_#{id}", name)
      button(key: "sp_t_#{id}", label: "#{open ? 'Hide' : 'Show'} #{name}", align: :start, font_size: fs, font_unit: :px, on: { activate: toggle })
      if open
        items = Lode.l6_story_id?(id) || L6_FEEDS.include?(id) || id == 'map' ? [] : Lode.simple_read(id, m, src)
        Lode.simple_options(self, m, src, events, id, items, inner) if Lode.style_part?(id)
        if id == 'map' then ask = Lode.simple_map(self, m, events, inner)
        elsif Lode.l6_story_id?(id) || (L6_FEEDS.include?(id) && m[:story_native] && !m[:feed_pictures])
          Lode.simple_story(self, m, events, id, inner, 180)
        else
          items = Lode.simple_read(id, m, src) if L6_FEEDS.include?(id)
          Lode.simple_items(self, id, items, events, inner)
        end
      end
    end
    ask
  end

  # Text as text, and buttons next to each other as a row of buttons.
  def self.simple_items(b, id, items, events, inner)
    items = [[:text, 'Nothing here now']] if items.empty?
    fs = simple_px
    more = items.size - SIMPLE_MAX
    items = items.first(SIMPLE_MAX) + [[:text, "And #{more} more: the full window has them all"]] if more.positive?
    items.slice_when { |a, c| a[0] != c[0] }.each_with_index do |run, i|
      if run[0][0] == :text
        b.text(key: "sp_x_#{id}_#{i}", content: run.map { |_, t| t }.join("\n")[0, 4000], font_size: fs, font_unit: :px)
      else
        list = run.map { |_, words, spoken, key, event| ["sp_b_#{id}_#{key}".gsub(/[^\w:.-]/, '_'), words, spoken, proc { events << event }] }
        simple_buttons(b, "sp_g_#{id}_#{i}", list, inner)
      end
    end
  end

  # A part as items, top to bottom: [:text, words] or [:button, words, name, key, event].
  def self.simple_read(id, m, src)
    return simple_bars(m) if id == 'bars'
    return simple_doll(m) if id == 'doll'
    return simple_rt(m[:rt] || {}) if id == 'rt'

    # Every creature in words: a place each, and no numbers flying off them.
    if id == 'battle' && (bt = m[:battle])
      seen = m.merge(battle: bt.merge(hits: {}, bars: nil, whole: true)) # (its bars are read below)
      return simple_layers_read(with_font(1.0) { l6_part_layers(id, seen, src, BATTLE_SLOT_TEXT * 2 * ([bt[:list].size, 1].max + (bt[:hazards] ? 4 : 0) + bt[:group].to_a.size), 300) }) +
             (bt[:bars] ? simple_battle_bars(m, bt) : [])
    end
    # (without BATTLE, so CREATURES always reads out its list)
    w, h = L6_NATURAL[id] || [SIMPLE_NARROW[id] || SIMPLE_W, SIMPLE_H]
    items = simple_layers_read(with_font(1.0) { l6_part_layers(id, m.merge(lists: {}, battle: nil), src, w, h) })
    return items.map { |it| it[0] == :text && it[1].to_s =~ /\A(RIGHT|LEFT|PREP|FEET)\z/ ? [:text, "#{it[1]} nothing"] : it } if id == 'hands'
    return items unless id == 'compass'

    # The drawing has every direction on it; the ways out are its buttons.
    ways = items.select { |kind,| kind == :button }
    ways.empty? ? [[:text, 'No obvious exits']] : ways
  end

  def self.simple_layers_read(layers)
    regions = layers.select { |ly| ly[:kind] == :region && ly[:label].to_s.strip != '' }
    words = Hash.new { |hash, key| hash[key] = [] }.compare_by_identity
    loose = []
    layers.each do |ly|
      next unless ly[:kind] == :label && ly[:text].to_s =~ /[[:alnum:]]/

      x = ly[:x].to_f + (ly[:w].to_f / 2)
      y = ly[:y].to_f + (ly[:h].to_f / 2)
      over = regions.reverse_each.find { |r| x >= r[:x1] && x <= r[:x2] && y >= r[:y1] && y <= r[:y2] }
      over ? words[over] << ly : loose << ly
    end
    # A heading drawn beside its fold button is that button's name already.
    tips = regions.map { |r| r[:label].to_s.downcase }
    items = simple_lines(loose).reject { |_, _, text| (t = simple_plain(text).downcase).empty? || tips.any? { |tip| tip.start_with?("#{t}:") } }
                               .map { |y, x, text| [y, x, [:text, text]] }
    seen = Hash.new(0)
    regions.each do |r|
      said = simple_said(words[r], r[:label])
      name = spoken_tip(said, r[:label])
      key = r[:key].to_s
      row = words[r].any? { |ly| ly[:text].to_s.match?(/[a-z]{3}/i) } # words on it, not only a mark such as x
      n = seen[key] += 1
      key = "#{key}.#{n}" if n > 1
      item = if key.start_with?('inv_')
               [:button, simple_words(said, name), name, key, [:simple, :inv, inv_mark(inv_hit([(r[:x1] + r[:x2]) / 2, (r[:y1] + r[:y2]) / 2]))], row]
             elsif r[:activates]
               [:button, simple_words(said, name), name, key, [:region, r[:key].to_s], row]
             else
               [:text, said.match?(/\A[\d,]+\z/) && r[:label].to_s !~ /\b#{said}\b/ ? "#{r[:label]}: #{said}" : name]
             end
      items << [r[:y1].to_f, r[:x1].to_f, item]
    end
    simple_apart(items.sort_by.with_index { |(y, x, _), i| [(y / 6).round, x, i] }.map(&:last).uniq)
  end

  # Marks of one name ("Hide this row" on every row) say which row: the button before them.
  def self.simple_apart(items)
    row = nil
    same = items.select { |kind,| kind == :button }.map { |it| it[2] }.tally
    items.map do |it|
      next it unless it[0] == :button
      next (row = it) if it[5] || same[it[2]] == 1 || row.nil?

      [:button, "#{it[1]}: #{row[1]}", "#{it[2]}: #{row[1]}", *it[3..]]
    end
  end

  def self.simple_plain(text) = text.to_s.gsub(/[^\x20-\x7e]/, ' ').squeeze(' ').strip

  # What is drawn on a region; nothing when a name was cut to fit and its tip has it whole.
  def self.simple_said(labels, tip)
    cut = labels.any? { |ly| (part = ly[:text].to_s[/\A(.+?)\.\.+\z/, 1]) && tip.to_s.downcase.include?(part.strip.downcase) }
    cut ? '' : simple_lines(labels).map(&:last).join(' ')
  end

  # Labels as lines: [y, x, text].
  def self.simple_lines(labels)
    labels.sort_by { |ly| [ly[:y].to_f, ly[:x].to_f] }.slice_when { |a, c| (c[:y].to_f - a[:y].to_f).abs > 4 }
          .map { |row| [row[0][:y].to_f, row.map { |ly| ly[:x].to_f }.min, row.sort_by { |ly| ly[:x].to_f }.map { |ly| kb_word(ly) }.join(' ')] }
  end

  # A button's words: what is drawn on it when that is a word, else the start of its tip.
  def self.simple_words(said, name)
    words = simple_plain(said)
    words = name if words !~ /[a-z]{2}/i || words.size < 3
    words.size > 90 ? "#{words[0, 88]}.." : words
  end

  def self.simple_vitals(rows) = rows.map { |_, _, name, _, value, tip| [:text, tip && tip.include?(value.to_s) ? tip : "#{name.capitalize}: #{value}"] }

  # Your bars in BATTLE, without those BARS reads out on the page already.
  def self.simple_battle_bars(m, bt)
    said = simple_ids(m[:l6] || {}).include?('bars') && (m[:simple_open] || SIMPLE_OPEN).include?('bars')
    rows = vital_bar_rows(m.merge(resources: nil, bars_off: bt[:bars_off]))[0]
    rows -= vital_bar_rows(m.merge(resources: nil))[0] if said
    rows.empty? ? [] : [[:text, 'You'], *simple_vitals(rows)]
  end

  def self.simple_bars(m)
    rows = simple_vitals(vital_bar_rows(m)[0])
    rows += (m[:bonuses] || []).map { |_, _, _, tip| [:text, tip.to_s] }
    rows.empty? ? [[:text, "#{BARS_NONE}. #{BARS_NONE_TIP}"]] : rows
  end

  # ROUNDTIME: the seconds left of each. The drawing has the running look and
  # the idle one that follows it at once, for the browser's clock to choose.
  def self.simple_rt(rt)
    (rt[:cast_on] == false ? RT_KINDS.first(1) : RT_KINDS).map do |kind, _, long|
      secs = rt_left(rt[kind] || {})
      [:text, secs.positive? ? "#{long}: #{secs} #{secs == 1 ? 'second' : 'seconds'} left" : "#{long}: none now"]
    end
  end

  # The wounds and scars, and a button to cure or tend each, as a click on the doll does.
  def self.simple_doll(m)
    hurt = (m[:wounds] || {}).select { |_, (wound, scar)| wound.to_i.positive? || scar.to_i.positive? }
    return [[:text, 'No wounds or scars']] if hurt.empty?

    hurt.map do |area, (wound, scar)|
      name = BODY.dig(area, 0) || (area == 'nsys' ? 'nerves' : area)
      what = [("wound #{wound}" if wound.to_i.positive?), ("scar #{scar}" if scar.to_i.positive?)].compact.join(', ')
      cmd, = doll_act(area, m)
      what = [what, bleed_words((m[:bleed] || {})[area])].compact.join(', ')
      next [:text, "#{name}: #{what}"] unless cmd

      verb = cmd.split.first.capitalize
      [:button, "#{name}: #{what}. #{verb}", "#{name}: #{what}. #{verb} #{name}", area, [:region, area]]
    end
  end

  # What an inventory row stands for, wherever it is drawn: a hand, a button, or an item's own id.
  def self.inv_mark(row) = row && row.slice(:kind, :side, :id)

  # [:simple, :toggle, part], [:simple, :options, part, a hotbar's button], [:simple, :walk, room]
  # or [:simple, :inv or :inv_menu, an inventory row's mark].
  def self.simple_handle(ev)
    case ev[1]
    when :toggle
      list = simple_open.dup
      list.include?(ev[2]) ? list.delete(ev[2]) : list << ev[2]
      settings['simple-open'] = list
      save_settings
    when :options
      now = { part: ev[2], region: ev[3] }
      # Again on a part shuts its options; on one button's it goes back to the part's.
      @simple_menu = ev[3].nil? && @simple_menu == now ? nil : now
    when :walk then LodeMap.walk(ev[2])
    when :inv, :inv_menu
      # The row as it is now; none, should the item have left meanwhile.
      row = ev[2] && Array(@inv_drawn).map(&:last).find { |r| inv_mark(r) == ev[2] } or return
      row = row.merge(toggle: true) if ev[1] == :inv && row[:kind] == :box && row[:shut] != 'locked'
      inv_click(row, 40, 40)
    end
  end

  def self.simple? = settings['simple-page'] == true

  # On or off; the layout in use is still there under it.
  def self.simple_switch(on = !simple?)
    settings['simple-page'] = on ? true : false
    save_settings
    @l6_arrange = @l6_menu = @l6_options = false
    @l6_drag = @l6_size = @l6_frozen = @simple_menu = nil
    kb_leave
    prompt_refocus
  end
end

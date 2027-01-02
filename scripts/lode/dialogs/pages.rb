# What each dialog shows.

module Lode
  # Preset: the game's elements in their colours, about the one picked, a sample of it, its colours.
  def self.dialog_presets(b, events, d, out)
    list = d[:preset_list] || []
    st = list[d[:sel].to_i] || list.first || {}
    flags = d[:flags] || {}
    w = out[:w] - 14 # inside the tab panel
    sample = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: 40, color: rgb(0, 0, 0) }]
    lines = st[:sample].to_s.split("\n")
    lines.first(2).each_with_index do |line, i|
      y = 4 + i * 17
      if (bg = dlg_rgb(st[:background]))
        sample << { kind: :rectangle, mode: :fill, x: 6, y: y, w: [text_w(line, 12, strong: st[:bold]) / font_scale + 4, w - 12].min,
                    h: 16, color: bg }
      end
      fg = dlg_rgb(st[:color]) || DLG_TEXT
      sample << { kind: :label, x: 8, y: y, w: w - 16, h: 16, text: line.empty? ? ' ' : line, font_unit: :px, font_size: 12, font_family: FONT,
                  foreground: fg, emphasis: st[:bold] ? :strong : :normal, font_style: st[:italic] ? :italic : :normal }
      if st[:underline]
        sample << { kind: :rectangle, mode: :fill, x: 8, y: y + 14, w: [text_w(line, 12) / font_scale, w - 16].min, h: 1, color: fg }
      end
    end
    b.instance_exec do
      text(key: 'dlg_pre_help', content: 'Choose colors for common game elements.')
      columns(key: 'dlg_pre_box', count: 2, weights: [0, 1], row_align: :start) do
        group(slot: '0', key: 'dlg_pre_names', padding: 0, border_width: 0) do
          Lode.dialog_list(self, events, d, list, 'presets', 240, 186, arrow: true)
        end
        stack(slot: '1', key: 'dlg_pre_about', gap: 4) do
          text(key: "dlg_pre_name_#{st[:i]}", content: "#{st[:text]}:", emphasis: :strong)
          text(key: "dlg_pre_desc_#{st[:i]}", content: st[:desc].to_s)
        end
      end
      text(key: 'dlg_pre_sample_t', content: 'Sample:')
      composite(key: 'dlg_pre_sample', width: w, height: 40, scale: 1, layers: sample)
      unless st[:key] == 'selectedText'
        stack(key: 'dlg_pre_biu', orientation: :horizontal, gap: 12) do
          Lode.dialog_check(self, events, d, 'bold', 'Bold', st[:bold])
          Lode.dialog_check(self, events, d, 'italic', 'Italic', st[:italic])
          Lode.dialog_check(self, events, d, 'underline', 'Underline', st[:underline])
        end
      end
      Lode.dialog_colors(self, events, d, st[:color], st[:background], presets: true)
      stack(key: 'dlg_pre_more', orientation: :horizontal, gap: 12) do
        Lode.dialog_check(self, events, d, 'room-brackets', 'Room name brackets', flags['room-brackets'],
                          'Brackets around room names')
        Lode.dialog_check(self, events, d, 'mono-presets', 'Presets in fixed-width', flags['mono-presets'],
                          'Color speech, whispers, thoughts and watching inside fixed-width text too')
        Lode.dialog_check(self, events, d, 'bold-over-highlights', 'Bold over highlights',
                          flags['bold-over-highlights'], 'Creatures keep their bold color over your highlights')
      end
    end
  end

  # Custom and Names: Wrayth's list of phrases in their colours, its
  # switches and colours for the one picked, and (Custom) its sound.
  def self.dialog_hl_list(b, events, d, out)
    list = d[:list] || []
    names = d[:tab].to_i == 2
    what = names ? 'name' : 'phrase'
    it = d[:sel].is_a?(Integer) ? list.find { |x| x[:i] == d[:sel] } : nil
    off = it.nil?
    it ||= {}
    w = out[:w]
    b.text(key: "dlg_hl_help_#{d[:tab]}",
           content: names ? 'Highlight specific player character names.' : 'Add custom text phrases. Select sound or color to associate with each phrase.')
    dialog_buttons(b, events, d, what, sort: true,
                                       reset: "Remove every #{names ? 'name' : 'custom'} highlight? (Cancel the dialog to undo.)")
    dialog_list(b, events, d, list, names ? 'names' : 'custom', w, 140)
    b.instance_exec do
      stack(key: 'dlg_hl_flags', orientation: :horizontal, gap: 14) do
        Lode.dialog_check(self, events, d, 'line', 'Entire Paragraph', it[:line], 'Color the whole line, not only the phrase',
                          disabled: off)
        Lode.dialog_check(self, events, d, 'partial', 'Match Partial Word', !off && !it[:whole],
                          'Also inside longer words (off: whole words only)', disabled: off)
        Lode.dialog_check(self, events, d, 'icase', 'Ignore Case', it[:icase], disabled: off)
      end
      stack(key: 'dlg_hl_flags2', orientation: :horizontal, gap: 14) do
        Lode.dialog_check(self, events, d, 'regex', 'Regular expression', it[:regex], disabled: off)
        Lode.dialog_check(self, events, d, 'bold', 'Bold', it[:bold], disabled: off)
        Lode.dialog_check(self, events, d, 'italic', 'Italic', it[:italic], disabled: off)
        Lode.dialog_check(self, events, d, 'underline', 'Underline', it[:underline], disabled: off)
        Lode.dialog_check(self, events, d, 'notify', 'Toast', it[:notify], 'A pop-up note when it shows', disabled: off)
      end
      Lode.dialog_colors(self, events, d, it[:color], it[:background], disabled: off)
      unless names
        sound = it[:sound].to_s
        stack(key: 'dlg_hl_sound', orientation: :horizontal, gap: 8) do
          text(key: 'dlg_snd_t', content: 'sound', align: :center)
          button(key: 'dlg_snd_sel', label: 'Select...', disabled: off, tooltip: 'The sound file it plays (.wav or .mp3)',
                 on: { activate: proc { events << [:dialog, :prompt, 'sound'] } })
          button(key: 'dlg_snd_listen', label: 'Listen', disabled: sound.empty?, on: { activate: proc { events << [:dialog, :listen, sound] } })
          button(key: 'dlg_snd_clear', label: 'Clear', disabled: sound.empty?, on: { activate: proc { events << [:dialog, :sound, nil] } })
          text(key: "dlg_snd_file_#{d[:ed]}", content: sound.empty? ? '(none)' : File.basename(sound.tr('\\', '/')), tone: :neutral,
               align: :center, **(sound.empty? ? {} : { tooltip: sound }))
        end
      end
    end
  end

  # Ignore: the phrases left out of the story, Disable Ignores, and the picked one's switches.
  def self.dialog_ignores(b, events, d, out)
    list = d[:list] || []
    flags = d[:flags] || {}
    it = d[:sel].is_a?(Integer) ? list.find { |x| x[:i] == d[:sel] } : nil
    off = it.nil?
    it ||= {}
    b.text(key: 'dlg_ig_help', content: 'Add text phrases to ignore.')
    right = lambda do |bb|
      Lode.dialog_check(bb, events, d, 'ignores-off', 'Disable Ignores', flags['ignores-off'],
                        'Show every line again; the phrases are kept for later')
    end
    dialog_buttons(b, events, d, 'phrase', labels: %w[Add... Edit... Delete Reset], right: right,
                                           reset: 'Remove every ignore? (Cancel the dialog to undo.)')
    dialog_list(b, events, d, list.map { |x| x.merge(color: nil, background: nil, bold: false, italic: false, underline: false) },
                'ignores', out[:w], 200)
    b.stack(key: 'dlg_ig_flags', orientation: :horizontal, gap: 14) do
      Lode.dialog_check(self, events, d, 'partial', 'Match Partial Word', !off && !it[:whole], disabled: off)
      Lode.dialog_check(self, events, d, 'icase', 'Ignore Case', it[:icase], disabled: off)
      Lode.dialog_check(self, events, d, 'regex', 'Regular expression', it[:regex], disabled: off)
    end
  end

  # A list as a table: rows of cells, one selectable; selecting a row picks it.
  def self.dialog_table(b, events, d, columns, rows, name)
    sel = d[:sel].is_a?(Integer) ? ["r#{d[:sel]}"] : []
    pick = proc do |ev|
      row = Array(ev.payload[:rows]).first.to_s
      events << [:dialog, :select, row.delete_prefix('r').to_i] if row.start_with?('r')
    end
    if rows.empty?
      b.text(key: "dlg_empty_#{name}", content: "No #{name} yet: Create... makes one.", tone: :neutral)
      return
    end
    # In a scroll, which keeps its place when the page is drawn again (a
    # table scrolling itself went back to the top on every redraw).
    b.scroll(key: "dlg_ts_#{name}_#{d[:rev]}_#{d[:tkey]}", height: dialog_area(DIALOG_LIST_H)) do
      table(key: "dlg_t_#{name}_#{d[:rev]}_#{d[:tkey]}", headers: true, selection: :single, scrollable: false,
            grid_lines: :horizontal, sortable: true, columns: columns, rows: rows, selected: sel,
            on: { selection_change: pick })
    end
  end

  # TRIGGERS: the list, as Macros' (Create... and Edit... ask in a box of their own).
  def self.dialog_triggers(b, events, d, _out)
    list = d[:list] || []
    b.stack(key: 'dlg_trigger_switches', orientation: :horizontal, gap: 12) do
      Lode.dialog_check(self, events, d, 'triggers-on', 'Triggers on', d[:on], 'Turning this off pauses all saved rules')
      Lode.dialog_check(self, events, d, 'trigger-help', 'Show trigger help', d[:help])
    end
    if d[:help] && !d[:prompt]
      b.scroll(key: 'dlg_trigger_help', max_height: 176) do
        stack(key: 'dlg_trigger_guide', gap: 5) do
          text(key: 'dlg_trigger_purpose', content: 'Triggers send a command automatically when incoming game text matches. ' \
                                                   'They watch the story and game feeds such as speech and thoughts. Script output and command echoes are skipped.')
          text(key: 'dlg_trigger_setup', content: 'Choose Create... and enter the phrase to match and the game or Lich command to send. ' \
                                                 'Use Regular expression for patterns and Ignore case to match any capitalization. ' \
                                                 'At most every is the minimum time between sends, in seconds (default 1). Use On to enable a rule.')
          text(key: 'dlg_trigger_example', content: 'To refresh your view when a stun ends, match "You are no longer stunned." and send "look". ' \
                                                   'Set At most every to 5, then choose Okay in the Triggers window to save.')
          text(key: 'dlg_trigger_syntax', content: 'Use \r between commands and \p for a one-second pause. With a regular expression, ' \
                                                  'use $1 or $<name> in the command to insert part of the matched text.')
        end
      end
    end
    rows = list.each_with_index.map do |t, i|
      { key: "r#{i}", cells: { 'pattern' => t[:pattern], 'command' => t[:command], 'every' => format('%gs', t[:cooldown]),
                               'on' => t[:on] ? 'on' : 'off' },
        **(t[:on] ? {} : { cell_foregrounds: %w[pattern command].map { |c| { column: c, color: rgb(150, 158, 172, 0.6) } } }) }
    end
    dialog_table(b, events, d, [{ key: 'pattern', label: 'When the game says', expand: true }, { key: 'command', label: 'Send', expand: true },
                                { key: 'every', label: 'At most every', align: :end }, { key: 'on', label: 'On', align: :center }],
                 rows, 'triggers')
    dialog_buttons(b, events, d, 'trigger', labels: %w[Create... Edit... Delete...])
  end

  # CUSTOM STREAMS: story windows of your own, and Saga's custom streams
  # (only listed: IMPORT/EXPORT brings them in again). Create... Edit... Delete....
  def self.dialog_windows(b, events, d, _out)
    list = d[:list] || []
    b.text(key: 'dlg_win_help', tone: :neutral,
           content: 'Custom streams are story windows of your own: the lines with words you pick (moved out of the story, or in both), and what a ' \
                    'game stream sends (your familiar, deaths...). CUSTOMIZE LAYOUT places them; a right-click changes one.')
    rows = list.each_with_index.map do |w, i|
      { key: "r#{i}", cells: { 'name' => w[:name], 'lines' => w[:catches], 'story' => w[:copy] ? 'yes' : 'no', 'from' => w[:saga] ? 'Saga' : 'you' },
        **(w[:saga] ? { cell_foregrounds: %w[name lines].map { |c| { column: c, color: rgb(150, 158, 172, 0.7) } } } : {}) }
    end
    dialog_table(b, events, d, [{ key: 'name', label: 'Stream' }, { key: 'lines', label: 'Shows', expand: true },
                                { key: 'story', label: 'Story too', align: :center }, { key: 'from', label: 'Made by' }], rows, 'windows')
    dialog_buttons(b, events, d, 'stream', labels: %w[Create... Edit... Delete...])
  end

  # CUSTOM MODULES: panels of your own, each holding parts you pick, one
  # under another or side by side. Create... Edit... Delete....
  def self.dialog_panels(b, events, d, _out)
    list = d[:list] || []
    b.text(key: 'dlg_pan_help', tone: :neutral,
           content: 'Custom modules are parts you pick, together in one module you move and size as one. ' \
                    'CUSTOMIZE LAYOUT places it; a right-click on it changes it.')
    rows = list.each_with_index.map do |p, i|
      { key: "r#{i}", cells: { 'name' => p[:name], 'holds' => p[:holds], 'way' => p[:across] ? 'side by side' : 'one under another' } }
    end
    dialog_table(b, events, d, [{ key: 'name', label: 'Module' }, { key: 'holds', label: 'Holds', expand: true },
                                { key: 'way', label: 'Laid out' }], rows, 'panels')
    dialog_buttons(b, events, d, 'module', labels: %w[Create... Edit... Delete...])
  end

  # LAYOUTS: Custom 1 and your own layouts, as many as you like. Save as
  # new... copies a layout (the one in use to start with) under a name of
  # its own; Rename... Delete... and Use, kept on Okay.
  def self.dialog_layouts(b, events, d, _out)
    list = d[:list] || []
    b.text(key: 'dlg_lay_help', tone: :neutral,
           content: 'Your layouts: each keeps where every part sits, which are hidden, and the toolbar. CUSTOMIZE LAYOUT ' \
                    'changes the one in use; the button beside BG switches them.')
    rows = list.each_with_index.map do |r, i|
      { key: "r#{i}", cells: { 'name' => r[:name], 'shown' => r[:shown].to_s, 'use' => r[:use] ? 'in use' : '', 'note' => r[:note].to_s } }
    end
    # The page sizes a column from its header, not its cells: the name as wide
    # as the longest, the room left over to Note (not between name and count).
    name_w = ((list.map { |r| r[:name].to_s.size }.max.to_i * 8.6) + 24).round.clamp(140, 360)
    dialog_table(b, events, d, [{ key: 'name', label: 'Layout', min_width: name_w }, { key: 'shown', label: 'Parts shown', align: :end },
                                { key: 'use', label: 'In use', align: :center }, { key: 'note', label: 'Note', expand: true }], rows, 'layouts')
    use = lambda do |bb|
      bb.button(key: 'dlg_lay_use', label: 'Use', disabled: !d[:sel].is_a?(Integer), tooltip: 'Switch to the layout picked (on Okay)',
                on: { activate: proc { events << [:dialog, :use] } })
    end
    dialog_buttons(b, events, d, 'layout', labels: ['Save as new...', 'Rename...', 'Delete...'], right: use)
  end

  # INVENTORY: what to look for and where, the list, and the item picked
  # with what the game says about it (see the inventory manager).
  def self.dialog_inventory(b, events, d, out)
    v = d[:inv] || {}
    fire = ->(*a) { proc { events << [:dialog, :inv, *a] } }
    k = "#{d[:rev]}_#{d[:ed]}"
    out[:no_ok] = true
    out[:cancel] = 'Close'
    b.columns(key: 'dlg_iv_head', count: 2, weights: [1, 0], row_align: :center) do
      q = text_input(slot: '0', key: "dlg_iv_q_#{k}", a11y_label: 'Search your things', value: v[:query].to_s, max_length: 100, search: true, change_mode: :input,
                     placeholder: 'Search: a name, a word from its description, or a kind such as gem or weapon',
                     on: { change: proc { |ev| events << [:dialog, :inv, :query, ev.payload[:value].to_s] } })
      out[:focus] = q.cid
      stack(slot: '1', key: 'dlg_iv_btns', orientation: :horizontal, gap: 6) do
        button(key: 'dlg_iv_clear', label: 'Clear', disabled: v[:query].to_s.empty? && v[:show].to_s == 'all',
               tooltip: 'List everything again', on: { activate: fire.(:clear) })
        button(key: 'dlg_iv_refresh', label: 'Refresh', tooltip: 'Ask the game for your inventory again', on: { activate: fire.(:refresh) })
      end
    end
    b.stack(key: 'dlg_iv_bar', orientation: :horizontal, gap: 8) do
      if v[:shows]
        component(:select, key: "dlg_iv_show_#{k}", value: v[:show].to_s, tooltip: 'Which items the list shows', width: 260,
                           options: v[:shows].map { |key, label| { value: key, label: label } },
                           on: { change: proc { |ev| events << [:dialog, :inv, :show, ev.payload[:value].to_s] } })
      end
      text(key: 'dlg_iv_status', content: v[:status].to_s, tone: :neutral)
    end
    rows = v[:rows] || []
    item = v[:item]
    b.scroll(key: "dlg_iv_ts_#{k}_#{v[:n]}", height: dialog_area(220)) do
      if rows.empty?
        text(key: 'dlg_iv_none', content: v[:shows] ? 'Nothing you wear, hold or carry matches.' : ' ', tone: :neutral)
      else
        pick = proc { |ev| events << [:dialog, :inv, :pick, Array(ev.payload[:rows]).first.to_s.delete_prefix('i')] unless Array(ev.payload[:rows]).empty? }
        table(key: "dlg_iv_t_#{k}_#{v[:n]}", headers: true, selection: :single, scrollable: false, grid_lines: :horizontal, sortable: true,
              columns: [{ key: 'name', label: 'Item', expand: true, min_width: 200 }, { key: 'where', label: 'Where', min_width: 150 },
                        { key: 'weight', label: 'Pounds', align: :end }, { key: 'type', label: 'Kind', min_width: 110 }],
              rows: rows.map { |r| { key: "i#{r[:id]}", cells: { 'name' => r[:name], 'where' => r[:where], 'weight' => r[:weight], 'type' => r[:type] } } },
              selected: item && rows.any? { |r| r[:id] == item[:id] } ? ["i#{item[:id]}"] : [], on: { selection_change: pick })
      end
    end
    Lode.dialog_inventory_item(b, events, v, item, k)
  end

  def self.dialog_inventory_item(b, events, v, item, k)
    unless item
      b.text(key: 'dlg_iv_pick', content: v[:shows] ? 'Pick an item to see what LOOK, ANALYZE and RECALL say about it.' : ' ', tone: :neutral)
      return
    end
    facts = [item[:kind] == :in ? "in #{item[:where]}" : item[:where], "#{item[:weight]} lb"]
    if item[:box]
      facts << item[:shut] if item[:shut]
      facts << "#{item[:count]} inside" if item[:count]
      facts << "#{item[:used]} of #{item[:holds]} lb used" if item[:used] && item[:holds]
    end
    places = v[:places] || []
    b.text(key: 'dlg_iv_name', content: "#{item[:name]}: #{facts.join(', ')}", emphasis: :strong)
    unless places.empty?
      b.stack(key: 'dlg_iv_move', orientation: :horizontal, gap: 8) do
        text(key: 'dlg_iv_move_l', content: 'Move to', tone: :neutral)
        component(:select, key: "dlg_iv_to_#{k}_#{item[:id]}", value: v[:to].to_s, width: 260, tooltip: 'An empty hand, or an open container you wear or hold',
                           options: places.map { |key, label| { value: key, label: label } },
                           on: { change: proc { |ev| events << [:dialog, :inv, :to, ev.payload[:value].to_s] } })
        button(key: 'dlg_iv_go', label: 'Move', disabled: v[:busy] ? true : false,
               tooltip: 'Through a free hand, never onto the ground. Refused, it stays in your hand',
               on: { activate: proc { events << [:dialog, :inv, :move, [item[:id], v[:to], item[:name]]] } })
      end
    end
    note = v[:busy] || v[:note]
    b.text(key: 'dlg_iv_note', content: note, foreground: v[:busy] ? Lode.rgb(232, 200, 120) : Lode.rgb(120, 214, 140)) if note
    view = v[:view] || {}
    b.scroll(key: "dlg_iv_view_#{item[:id]}", height: 190) do
      stack(key: 'dlg_iv_said', gap: 4) do
        case view[:state]
        when :ready
          view[:results].each_with_index do |r, i|
            text(key: "dlg_iv_c#{i}", content: r[:name], emphasis: :strong, foreground: Lode.rgb(232, 200, 120))
            text(key: "dlg_iv_r#{i}", content: r[:text], **(r[:mono] ? { font_family: 'Consolas, Menlo, monospace' } : {}))
          end
        when :failed
          text(key: 'dlg_iv_fail', content: 'The game did not answer about this item. It may have moved: Refresh, then try again.', tone: :caution)
          button(key: 'dlg_iv_again', label: 'Try again', on: { activate: proc { events << %i[dialog inv again] } })
        else text(key: 'dlg_iv_wait', content: 'Asking the game...', tone: :neutral)
        end
      end
    end
  end

  # GOALS' training windows (1.46.0): the game's training systems as the
  # dialog's tabs, [the verb the game takes, the tab's name].
  TRAINING_SYSTEMS = [%w[cman Maneuvers], %w[armor Armor], %w[shield Shield], %w[feat Feats], %w[weapon Weapon],
                      %w[ascension Ascension]].freeze
  TRAINING_FILTERS = [%w[all All], %w[trained Trained], ['plan', 'In the plan']].freeze

  # Training: one system's abilities with your ranks, a goal for each (each
  # row's -10, -1, +1 and +10, or pick it and type the goal), what the plan costs
  # against the points you have, saved plans, and Train (the footer's
  # button) to have the game learn and unlearn it rank by rank.
  def self.dialog_training(b, events, d, out)
    t = d[:tr] || {}
    tab = d[:tab].to_i
    b.tabs(key: "dlg_trtabs_#{d[:rev]}", names: TRAINING_SYSTEMS.map(&:last), selected: tab,
           on: { select: proc { |ev| events << [:dialog, :tab, ev.payload[:index].to_i] } }) do
      TRAINING_SYSTEMS.each_with_index do |(_, name), i|
        group(key: "dlg_trtab_#{i}", slot: name) do
          Lode.dialog_training_tab(self, events, d, t) if i == tab
        end
      end
    end
    run = t[:run]
    out[:ok] = { label: 'Train', tooltip: t[:train_tip] || 'Learn and unlearn what the plan says, one rank at a time',
                 disabled: t[:can_train] ? false : true, confirm: t[:confirm] }
    out[:cancel] = 'Close'
    return unless run

    b.columns(key: 'dlg_tr_run', count: 2, weights: [1, 0], row_align: :center) do
      text(slot: '0', key: "dlg_tr_run_t_#{run[:running] ? 1 : 0}", content: run[:text], tone: run[:tone] || :neutral)
      if run[:running]
        button(slot: '1', key: 'dlg_tr_stop', label: 'Stop', tooltip: 'Stop after the rank in progress',
               on: { activate: proc { events << [:dialog, :tr, :stop] } })
      else
        text(slot: '1', key: 'dlg_tr_run_gap', content: ' ')
      end
    end
  end

  def self.dialog_training_tab(b, events, d, t)
    fire = ->(*a) { proc { events << [:dialog, :tr, *a] } }
    k = "#{d[:rev]}_#{d[:tkey]}"
    b.columns(key: 'dlg_tr_head', count: 2, weights: [1, 0], row_align: :center) do
      text(slot: '0', key: "dlg_tr_status_#{t[:state]}", content: t[:status].to_s, tone: t[:state] == :failed ? :danger : :neutral)
      button(slot: '1', key: 'dlg_tr_refresh', label: 'Refresh', disabled: t[:busy] ? true : false,
             tooltip: 'Ask the game for your ranks and points again', on: { activate: fire.(:refresh) })
    end
    return if t[:rows].nil?

    b.columns(key: 'dlg_tr_bar', count: 2, weights: [1, 0], row_align: :center) do
      stack(slot: '0', key: 'dlg_tr_show', orientation: :horizontal, gap: 8) do
        text(key: 'dlg_tr_show_l', content: 'Show', tone: :neutral)
        component(:select, key: "dlg_tr_filter_#{k}", value: t[:filter].to_s, tooltip: 'Which abilities the list shows',
                           options: TRAINING_FILTERS.map { |v, l| { value: v, label: l } },
                           on: { change: proc { |ev| events << [:dialog, :tr, :filter, ev.payload[:value].to_s] } })
        unless t[:rows].empty?
          # The list below for the keyboard and a screen reader: the ability picked has its goal under the list.
          component(:select, key: "dlg_tr_row_#{k}", value: d[:sel].is_a?(Integer) ? d[:sel].to_s : '', a11y_label: 'Ability picked', width: 210,
                             tooltip: 'Picks an ability in the list: type its first letters, or use the arrow keys',
                             options: Lode.training_options(t[:rows], d[:sel]),
                             on: { change: proc { |ev| events << [:dialog, :select, ev.payload[:value].to_i] unless ev.payload[:value].to_s.empty? } })
          # Each column both ways round: a list sends nothing when the entry it shows is chosen again.
          component(:select, key: "dlg_tr_sort_#{k}", value: Array(t[:sort]).join(':'), a11y_label: 'Sort by', width: 120,
                             tooltip: 'What the list is sorted by, and which way round', options: Lode.training_sorts,
                             on: { change: proc { |ev| events << [:dialog, :tr, :sort, *ev.payload[:value].to_s.split(':')] unless ev.payload[:value].to_s.empty? } })
        end
      end
      button(slot: '1', key: 'dlg_tr_clear', label: 'Clear plan', disabled: t[:planned] ? false : true,
             confirm: 'Set every goal on this tab back to the ranks you have?', on: { activate: fire.(:clear) })
    end
    fixed = t[:fixed_system]
    if t[:rows].empty?
      b.text(key: 'dlg_tr_none', content: t[:filter] == 'all' ? 'The game listed nothing here.' : 'None to show: Show All lists them all.',
             tone: :neutral)
    else
      dialog_training_list(b, events, d, t, k)
    end
    # Under the list: as it grows or shrinks by a line, the rows' buttons stay under the mouse.
    b.text(key: "dlg_tr_plan_#{t[:plan_tone]}", content: t[:plan_text].to_s, tone: t[:plan_tone] || :neutral) if t[:plan_text]
    s = t[:sel]
    if s
      b.columns(key: 'dlg_tr_selbar', count: 2, weights: [1, 0], row_align: :center) do
        text(slot: '0', key: 'dlg_tr_sel_t', content: s[:text])
        stack(slot: '1', key: 'dlg_tr_steps', orientation: :horizontal, gap: 6) do
          can = !s[:fixed] && !fixed
          goal = proc { |ev| events << [:dialog, :tr, :goal, d[:sel], ev.payload[:value]] unless ev.payload[:value].to_s.strip.empty? }
          text(key: 'dlg_tr_goal_l', content: 'Goal', tone: :neutral)
          text_input(key: "dlg_tr_goal_#{d[:sel]}_#{d[:ed]}_#{k}", a11y_label: 'Ranks you want', value: s[:goal].to_s, max_length: 2, width: 56, disabled: !can,
                     tooltip: 'Type the ranks you want', on: { change: goal })
          button(key: 'dlg_tr_max', label: 'Max', disabled: !can || s[:goal] >= s[:max], tooltip: 'All its ranks', on: { activate: fire.(:max) })
          button(key: 'dlg_tr_asnow', label: 'As now', disabled: !can || s[:goal] == s[:ranks], tooltip: 'Leave it as it is',
                 on: { activate: fire.(:as_now) })
        end
      end
      b.text(key: 'dlg_tr_sel_needs', content: s[:needs], tone: s[:needs_tone] || :neutral) if s[:needs]
    end
    plans = t[:plans] || []
    b.columns(key: 'dlg_tr_plans', count: 2, weights: [1, 0], row_align: :center) do
      stack(slot: '0', key: 'dlg_tr_plans_l', orientation: :horizontal, gap: 8) do
        text(key: 'dlg_tr_plans_t', content: 'Saved plans', tone: :neutral)
        if plans.empty?
          text(key: 'dlg_tr_plans_none', content: 'none yet', tone: :neutral)
        else
          component(:select, key: "dlg_tr_pick_#{k}_#{plans.size}", value: t[:pick].to_i.to_s, tooltip: 'A plan you saved (every tab)',
                             options: plans.each_with_index.map { |n, i| { value: i.to_s, label: n } },
                             on: { change: proc { |ev| events << [:dialog, :tr, :pick, ev.payload[:value].to_i] } })
        end
      end
      stack(slot: '1', key: 'dlg_tr_plans_r', orientation: :horizontal, gap: 6) do
        button(key: 'dlg_tr_load', label: 'Load', disabled: plans.empty?, tooltip: 'Put the goals of the plan picked on every tab',
               confirm: 'Replace the goals on every tab with this plan?', on: { activate: fire.(:load_plan) })
        button(key: 'dlg_tr_delplan', label: 'Delete...', disabled: plans.empty?, confirm: 'Delete the plan picked?',
               on: { activate: fire.(:delete_plan) })
        button(key: 'dlg_tr_saveplan', label: 'Save as...', tooltip: 'Keep these goals (every tab) under a name',
               on: { activate: fire.(:name_plan) })
      end
    end
  end

  def self.training_options(rows, sel)
    list = rows.first(LIST_PICK_MAX).map { |r| { value: r[:i].to_s, label: "#{r[:name]}: #{r[:ranks]}, goal #{r[:goal]}"[0, 120] } }
    list.any? { |o| o[:value] == sel.to_s } ? list : [{ value: '', label: 'Pick an ability' }] + list
  end

  TRAINING_ROW_H = 30
  TRAINING_LIST_TRIM = 44 # what the tab's edges and the scroll bar take
  TRAINING_CHUNK = 20 # rows to a drawing (WebUI takes 512 layers in one)
  TRAINING_STEPS = { 'sub10' => -10, 'sub1' => -1, 'add1' => 1, 'add10' => 10 }.freeze
  TRAINING_HEADS = { 'name' => 'Ability', 'ranks' => 'Ranks', 'goal' => 'Goal', 'cost' => 'Cost', 'total' => 'Total', 'type' => 'Type',
                     'group' => 'Group' }.freeze
  TRAINING_NUMBERS = %w[ranks goal cost total].freeze
  TRAINING_TIPS = { 'cost' => 'What the next rank after the goal costs. ', 'total' => 'What every rank up to the goal costs, the ones you have too. ' }.freeze

  # The Sort by list: every column, the one way and the other.
  def self.training_sorts
    [{ value: '', label: 'Sort by...' }] + TRAINING_HEADS.flat_map do |col, name|
      ways = TRAINING_NUMBERS.include?(col) ? %w[low-high high-low] : %w[A-Z Z-A]
      %w[asc desc].zip(ways).map { |dir, way| { value: "#{col}:#{dir}", label: "#{name} #{way}" } }
    end
  end

  # Where each column of the Training list starts and how wide it is. In a
  # narrow window Group and Type go, then part of the name, the tens and Total.
  def self.training_columns(rows, room, fixed)
    wide = { 'name' => ((rows.map { |r| r[:name].to_s.size }.max.to_i * 8.5) + 16).round.clamp(120, 330), 'ranks' => 60, 'sub10' => 50, 'sub1' => 46,
             'goal' => 42, 'add1' => 46, 'add10' => 50, 'cost' => 56, 'total' => 66, 'type' => 118, 'group' => 170 }
    TRAINING_STEPS.each_key { |c| wide.delete(c) } if fixed
    %w[group type].each { |c| wide.delete(c) if wide.values.sum > room }
    %w[sub10 add10 total].each { |c| wide.delete(c) if wide.values.sum - wide['name'] + 100 > room }
    wide['name'] = [wide['name'] - [wide.values.sum - room, 0].max, 80].max
    wide['group'] = room - wide.except('group').values.sum if wide['group']
    x = 0
    wide.to_h { |c, w| [c, [(x += w) - w, w]] }
  end

  # The list: the column names (click one to sort) over the rows, which
  # scroll. Drawn here and not as a table, whose cells hold no buttons.
  def self.dialog_training_list(b, events, d, t, key)
    fixed = t[:fixed_system]
    room = [@dialog_at[2] - 18 - TRAINING_LIST_TRIM, 240].max
    cols = training_columns(t[:rows], room, fixed)
    head = proc { |region| events << [:dialog, :tr, :sort, region.delete_prefix('sort_')] }
    act = proc do |region|
      what, row = region.split('_', 2)
      n = TRAINING_STEPS[what]
      events << (n ? [:dialog, :tr, :add, row.to_i, n] : [:dialog, :select, row.to_i])
    end
    heads = mouse_layers(training_head_layers(cols, room, t[:sort]))
    b.stack(key: 'dlg_tr_list', gap: 0) do
      composite(key: "dlg_tr_heads_#{d[:tab]}", width: room, height: TRAINING_ROW_H, scale: 1,
                layers: heads, surface_events: true, on: { surface_activate: Lode.surface_proc(heads, &head) })
      scroll(key: "dlg_tr_ts_#{d[:tab]}_#{key}", height: Lode.dialog_area(DIALOG_LIST_H + 60)) do
        stack(key: 'dlg_tr_rows', gap: 0) do
          t[:rows].each_slice(TRAINING_CHUNK).with_index do |rows, i|
            l = Lode.mouse_layers(rows.each_with_index.flat_map { |r, n| Lode.training_row_layers(r, n * TRAINING_ROW_H, cols, room, fixed) })
            composite(key: "dlg_tr_rows_#{i}", width: room, height: rows.size * TRAINING_ROW_H, scale: 1, layers: l,
                      surface_events: true, on: { surface_activate: Lode.surface_proc(l, &act) })
          end
        end
      end
    end
  end

  def self.training_label(text, at, y, color, align: :start, strong: false)
    { kind: :label, x: at[0] + 6, y: y, w: [at[1] - 12, 1].max, h: TRAINING_ROW_H, text: text.to_s, align: align, font_unit: :px,
      font_size: 14, font_family: FONT, foreground: color, **(strong ? { emphasis: :strong } : {}) }
  end

  def self.training_align(col)
    return :center if TRAINING_STEPS.key?(col)

    return :center if col == 'goal'

    %w[ranks cost total].include?(col) ? :end : :start
  end

  def self.training_head_layers(cols, room, sort)
    l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: room, h: TRAINING_ROW_H, color: rgb(45, 45, 45) }]
    cols.each do |c, at|
      step = TRAINING_STEPS.key?(c)
      mark = sort && sort[0] == c ? " #{[sort[1] == :desc ? 0x25be : 0x25b4].pack('U')}" : ''
      l << training_label(step ? '' : "#{TRAINING_HEADS[c]}#{mark}", at, 0, rgb(238, 238, 236), align: training_align(c), strong: true)
      next if step

      l << { kind: :region, key: "sort_#{c}", x1: at[0], y1: 0, x2: at[0] + at[1], y2: TRAINING_ROW_H, activates: true,
             label: "#{TRAINING_TIPS[c]}Sort by #{TRAINING_HEADS[c]} (again: the other way round)" }
    end
    l
  end

  def self.training_row_layers(row, y, cols, room, fixed)
    h = TRAINING_ROW_H
    grey = rgb(150, 158, 172, 0.75)
    plain = rgb(238, 238, 236)
    off = row[:fixed] || fixed
    color = { 'cost' => grey, 'type' => plain, 'group' => plain, 'name' => off ? grey : plain, 'ranks' => off ? grey : plain,
              'goal' => { up: rgb(120, 214, 140), down: rgb(236, 186, 92) }[row[:dir]] || (off ? grey : plain) }
    color['total'] = color['goal']
    color['name'] = rgb(240, 120, 110) if row[:warn]
    l = []
    l << { kind: :rectangle, mode: :fill, x: 0, y: y, w: room, h: h, color: rgb(53, 132, 228, 0.28) } if row[:sel]
    l << { kind: :rectangle, mode: :fill, x: 0, y: y + h - 1, w: room, h: 1, color: rgb(255, 255, 255, 0.09) }
    l << { kind: :region, key: "pick_#{row[:i]}", x1: 0, y1: y, x2: room, y2: y + h, activates: true, label: "#{row[:name]}: click to pick it" }
    cols.each do |c, at|
      n = TRAINING_STEPS[c]
      next l << training_label(row[c.to_sym], at, y, color[c], align: training_align(c)) unless n
      next if off || row[n.positive? ? :full : :none]

      l << { kind: :rectangle, mode: :fill, x: at[0] + 4, y: y + 4, w: at[1] - 8, h: h - 9, color: rgb(74, 78, 86) }
      l << training_label(format('%+d', n), at, y - 1, plain, align: :center)
      l << { kind: :region, key: "#{c}_#{row[:i]}", x1: at[0] + 4, y1: y + 4, x2: at[0] + at[1] - 4, y2: y + h - 5, activates: true,
             label: "#{row[:name]}: #{n.abs} #{n.abs == 1 ? 'rank' : 'ranks'} #{n.positive? ? 'more' : 'fewer'}" }
    end
    l
  end

  # IMPORT/EXPORT: Saga's Import Settings and Export Settings as tabs. A
  # file's categories (how many of each) to tick, and whether the lists
  # merge with yours or replace them; or what to write to a file.
  def self.dialog_transfer(b, events, d, out)
    tab = d[:tab].to_i
    b.tabs(key: "dlg_txtabs_#{d[:rev]}", names: TRANSFER_TABS, selected: tab,
           on: { select: proc { |ev| events << [:dialog, :tab, ev.payload[:index].to_i] } }) do
      TRANSFER_TABS.each_with_index do |name, i|
        group(key: "dlg_txtab_#{i}", slot: name) do
          next unless i == tab

          i.zero? ? Lode.dialog_import(self, events, d, out) : Lode.dialog_export(self, events, d, out)
        end
      end
    end
  end

  # The categories as two columns of switches: name (count), what it is under it.
  # what: :pick (import) or :out (export).
  def self.dialog_tx_cats(b, events, d, rows, what)
    k = "#{d[:rev]}_#{(d[:tx] || {})[:k]}"
    return if rows.empty?

    half = (rows.size + 1) / 2
    b.columns(key: "dlg_tx_#{what}_cols", count: 2, weights: [1, 1], row_align: :start) do
      rows.each_slice(half).with_index do |col, ci|
        stack(slot: ci.to_s, key: "dlg_tx_#{what}_col#{ci}", orientation: :vertical, gap: 2) do
          col.each do |r|
            label = r[:label] || r[:name]
            tip = r[:can] ? r[:about] : "#{r[:about]}: none in this file"
            checkbox(key: "dlg_tx_#{what}_#{r[:key]}_#{k}", label: label, checked: r[:on] && r[:can] ? true : false, disabled: !r[:can],
                     tooltip: tip, on: { change: proc { |ev| events << [:dialog, :tx, what, r[:key], ev.payload[:value] ? true : false] } })
            text(key: "dlg_tx_#{what}_#{r[:key]}_about", content: r[:about], tone: :neutral, opacity: r[:can] ? 0.75 : 0.45)
          end
        end
      end
    end
  end

  # "Uncheck all  4 of 9 selected" (Saga's), over the categories.
  def self.dialog_tx_count(b, events, rows, what)
    can = rows.count { |r| r[:can] }
    on = rows.count { |r| r[:can] && r[:on] }
    all = on < can
    b.columns(key: "dlg_tx_#{what}_sel", count: 2, weights: [0, 1], row_align: :center) do
      button(slot: '0', key: "dlg_tx_#{what}_all", label: all ? 'Check all' : 'Uncheck all', disabled: can.zero?,
             on: { activate: proc { events << [:dialog, :tx, what == :pick ? :pick_all : :out_all, all] } })
      text(slot: '1', key: "dlg_tx_#{what}_n", content: "#{on} of #{can} selected", tone: :neutral)
    end
  end

  def self.dialog_import(b, events, d, out)
    t = d[:tx] || {}
    k = "#{d[:rev]}_#{t[:k]}"
    rows = t[:cats] || []
    b.instance_exec do
      text(key: 'dlg_im_help', tone: :neutral,
           content: 'Settings files: a LODE export or backup, Saga\'s (Saga: Settings > Export saves saga-settings.json) ' \
                    'or Wrayth\'s (its Export Settings saves Wrayth.xml; the copy Wrayth keeps for each character is listed too).')
      files = t[:files] || []
      if files.empty?
        text(key: 'dlg_im_none', content: 'No settings files found yet: type where one is below.', tone: :caution)
      else
        component(:select, key: "dlg_im_sel_#{k}", label: 'File', options: files.map { |v, l| { value: v, label: l } },
                           **(t[:file] ? { value: t[:file].to_s } : { placeholder: 'Pick a file' }),
                           on: { change: proc { |ev| events << [:dialog, :tx, :file, ev.payload[:value].to_s] } })
      end
      columns(key: 'dlg_im_other', count: 2, weights: [1, 0], row_align: :end) do
        ti = nil
        go = proc { |ev| events << [:dialog, :tx, :path, ev.submission[ti.cid].to_s] }
        ti = text_input(slot: '0', key: "dlg_im_path_#{k}", label: 'Or a file anywhere', value: t[:file] ? '' : t[:path].to_s, max_length: 1000,
                        placeholder: 'Its full path, or a name in the Lich folder', on: { submit: go })
        button(slot: '1', key: 'dlg_im_open', label: 'Open', submit: [ti], tooltip: 'Read the file typed', on: { activate: go })
      end
      if t[:error]
        text(key: "dlg_im_err_#{k}", content: t[:error], tone: :danger)
      elsif t[:kind]
        from = { 'saga' => 'Saga settings', 'wrayth' => 'Wrayth settings', 'backup' => 'LODE backup', 'lode' => 'LODE settings' }[t[:kind]]
        who = t[:character].to_s.empty? ? '' : " of #{t[:character]}"
        text(key: "dlg_im_from_#{k}", content: "#{from}#{who}, #{t[:made]}. It all applies to #{t[:who].to_s.empty? ? 'this character' : t[:who]}.")
        text(key: "dlg_im_fnote_#{k}", content: t[:note], tone: :neutral) if t[:note]
        t[:notes].each_with_index { |n, i| text(key: "dlg_im_note_#{k}_#{i}", content: n, tone: :caution) }
      end
      Lode.dialog_tx_count(self, events, rows, :pick)
      Lode.dialog_tx_cats(self, events, d, rows, :pick)
      radio(key: "dlg_im_mode_#{k}", group: "dlg_im_mode_#{k}", label: 'Existing settings',
            options: [{ value: 'merge', label: 'Keep and merge' }, { value: 'replace', label: 'Clear and overwrite' }],
            selected: t[:merge] ? 'merge' : 'replace',
            on: { change: proc { |ev| events << [:dialog, :tx, :merge, ev.payload[:value].to_s == 'merge'] } })
      text(key: 'dlg_im_rules', tone: :neutral,
           content: (if t[:merge]
                       'Lists merge: yours stay and the file\'s come in (where both have the same one, the file\'s wins). ' \
                       'The file\'s layouts come in as new layouts of your own. Your hotbar buttons and quick links merge too. '
                     else
                       "Each list ticked is the file's, and yours go#{t[:kind] == 'saga' ? '; your layouts stay. ' : '; so do your layouts, Custom 1 included. '}" +
                         (t[:buttons] ? 'With Preferences, your own hotbar buttons, their keys and your quick links go too. ' : '')
                     end) +
                    'The window, text presets, fonts and preferences are the file\'s. Before anything changes, what is here is saved ' \
                    'in lode-backups, listed above to bring back.')
    end
    picked = rows.select { |r| r[:can] && r[:on] }
    layout = picked.any? { |r| r[:key] == 'layout' }
    out[:ok] = { label: 'Import', disabled: picked.empty?,
                 tooltip: picked.empty? ? 'Pick a file and tick what to bring in' : "Bring in #{picked.map { |r| r[:name].downcase }.join(', ')}",
                 confirm: layout && !t[:merge] && t[:kind] != 'saga' ? 'Clear and overwrite puts the file\'s layouts in place of yours, Custom 1 included ' \
                                                 '(a backup is made first). Import?' : nil }
    out[:cancel] = 'Close'
  end

  def self.dialog_export(b, events, d, out)
    t = d[:tx] || {}
    k = "#{d[:rev]}_#{t[:k]}"
    rows = t[:out] || []
    ti = nil
    b.instance_exec do
      text(key: 'dlg_ex_help', tone: :neutral,
           content: 'Saves what you tick to a file that IMPORT/EXPORT brings in, on another character or in another computer\'s Lich.')
      Lode.dialog_tx_count(self, events, rows, :out)
      Lode.dialog_tx_cats(self, events, d, rows, :out)
      outs = t[:outs] || []
      unless outs.empty?
        component(:select, key: "dlg_ex_sel_#{k}", label: 'File', options: outs.map { |v, l| { value: v, label: l } },
                           tooltip: 'One of your LODE files to save over',
                           **(t[:out_file] ? { value: t[:out_file].to_s } : { placeholder: 'A new file: name it below' }),
                           on: { change: proc { |ev| events << [:dialog, :tx, :out_file, ev.payload[:value].to_s] } })
      end
      ti = text_input(key: "dlg_ex_name_#{k}_#{d[:tkey]}", label: outs.empty? ? 'File name' : 'Or a new file\'s name', value: t[:name].to_s, max_length: 1000,
                      placeholder: 'lode-settings.json')
      text(key: 'dlg_ex_where', tone: :neutral, content: 'In the Lich folder, unless you type a whole path. Settings for your own ' \
                                                         'eyes: a file can hold sound file paths and what your triggers send.')
    end
    picked = rows.select { |r| r[:on] }
    out[:refs] = { 'name' => ti }
    out[:ok] = { label: 'Export', disabled: picked.empty?,
                 tooltip: picked.empty? ? 'Tick what to save' : "Save #{picked.map { |r| r[:name].downcase }.join(', ')} to the file" }
    out[:cancel] = 'Close'
  end

  # MACROS: Wrayth's Macros: the set and whether it is Active, its keys, Create... Edit... Delete... Reset... and Variables....
  def self.dialog_macros(b, events, d, _out)
    list = d[:list] || []
    sets = d[:sets] || []
    view = sets[d[:view].to_i] || 'Default'
    b.instance_exec do
      columns(key: 'dlg_mc_top', count: 2, weights: [1, 0], row_align: :center) do
        stack(slot: '0', key: 'dlg_mc_set', orientation: :horizontal, gap: 8) do
          text(key: "dlg_mc_setn_#{d[:view]}", content: "Macro Set #{d[:view].to_i + 1}", align: :center)
          component(:select, key: "dlg_mc_set_#{d[:rev]}_#{d[:tkey]}", value: d[:view].to_i.to_s, tooltip: 'The set to look at',
                             options: sets.each_with_index.map { |n, i| { value: i.to_s, label: n } },
                             on: { change: proc { |ev| events << [:dialog, :set_view, ev.payload[:value].to_i] } })
          Lode.dialog_check(self, events, d, 'in-use', 'Active', view == d[:active], 'Use this set (Alt+0 to Alt+9 switch sets)')
        end
        stack(slot: '1', key: 'dlg_mc_sets', orientation: :horizontal, gap: 6) do
          button(key: 'dlg_mc_newset', label: 'New set...', on: { activate: proc { events << [:dialog, :new_set] } })
          button(key: 'dlg_mc_delset', label: 'Delete set...', disabled: sets.size < 2, confirm: "Delete the set #{view}?",
                 on: { activate: proc { events << [:dialog, :del_set] } })
        end
      end
    end
    rows = list.each_with_index.map { |m, i| { key: "r#{i}", cells: { 'key' => m[:key], 'content' => m[:content] } } }
    dialog_table(b, events, d, [{ key: 'key', label: 'Shortcut' }, { key: 'content', label: 'Content', expand: true }], rows, 'macros')
    vars = lambda do |bb|
      bb.button(key: 'dlg_mc_vars', label: 'Variables...', tooltip: 'What \r, \x, @ and the rest do in Content',
                on: { activate: proc { events << [:dialog, :prompt, 'vars'] } })
    end
    dialog_buttons(b, events, d, 'macro', labels: %w[Create... Edit... Delete... Reset...], right: vars,
                                          reset: "Put the set #{view} back as it comes? (Cancel the dialog to undo.)")
    b.instance_exec do
      stack(key: 'dlg_mc_sw', orientation: :horizontal, gap: 14) do
        Lode.dialog_check(self, events, d, 'macros-on', 'Macros on', d[:on])
        Lode.dialog_check(self, events, d, 'macros-numlock', 'Numpad macros with NumLock on', d[:numlock],
                          'Off: with NumLock on the numpad types its digits, as in Saga')
        Lode.dialog_check(self, events, d, 'tab-target', 'Tab targets the next creature', d[:tab],
                          'Tab in the command line sends TARGET NEXT, as in Wrayth and Saga. ' \
                          'Off: Tab moves to the next control')
      end
      unless d[:keys]
        text(key: 'dlg_mc_patch', tone: :caution,
             content: 'This version of Lich does not pass keys to WebUI windows, so macro keys do nothing yet. ' \
                      'Your macros are kept and work once Lich adds key support.')
      end
    end
  end

  MACRO_VARIABLES = [
    ['\r', 'sends what is typed so far (end a command with it)'], ['\x', 'clears the command line first'],
    ['\p', 'waits a second'], ['\a', 'your target'], ['@', 'where the caret goes when it only types'],
    ['{clear}', 'clears the command line'], ['{repeat last}', 'sends the last command again'],
    ['{next set}', 'the next macro set'], ['{set 0} to {set 9}', 'that macro set'],
    ['Shortcut', 'F1, Ctrl+F2, Shift+Alt+A, Num8, NumEnter, Esc...']
  ].freeze

  # The box over the dialog for Add... and Edit... (Wrayth's Add Highlight
  # Text), a sound, a trigger, a macro, a set's name or the variables.
  def self.dialog_prompt(b, events, d, out, x, y, width)
    pr = d[:prompt]
    k = "#{d[:rev]}_#{pr[:n]}"
    cancel = proc { events << [:dialog, :prompt_cancel] }
    item = pr[:item] || {}
    title, ask = case pr[:kind]
                 when 'text'
                   word = { 2 => 'Name', 3 => 'Ignore' }.fetch(d[:tab].to_i, 'Highlight')
                   ["#{pr[:mode] == :edit ? 'Edit' : 'Add'} #{word} Text",
                    "Enter the #{d[:tab].to_i == 2 ? 'name' : 'text'} that you want #{d[:tab].to_i == 3 ? 'ignored' : 'highlighted'}."]
                 when 'sound' then ['Highlight Sound', 'Enter the sound file (.wav or .mp3) to play when it shows.']
                 when 'trigger' then ["#{pr[:mode] == :edit ? 'Edit' : 'Create'} Trigger", nil]
                 when 'macro' then ["#{pr[:mode] == :edit ? 'Edit' : 'Create'} Macro", nil]
                 when 'window' then ["#{pr[:mode] == :edit ? 'Edit' : 'Create'} Custom Stream", nil]
                 when 'panel' then ["#{pr[:mode] == :edit ? 'Edit' : 'Create'} Custom Module", nil]
                 when 'layout' then pr[:mode] == :edit ? ['Rename Layout', 'Enter its new name.'] : ['Save as New Layout', nil]
                 when 'set_name' then ['New Macro Set', 'Enter a name for the new set.']
                 when 'plan_name' then ['Save Plan', 'Enter a name for this plan (it keeps the goals on every tab).']
                 else ['Macro Variables', nil]
                 end
    note = d[:note]
    error = d[:error]
    b.instance_exec do
      group(key: "dlg_p_#{pr[:kind]}_#{k}", placement: { x: x, y: y }, width: width, padding: 8, border_width: 1, radius: 4,
            a11y_role: 'dialog', a11y_label: title, border_color: Lode::PANEL_EDGE, background: Lode::PANEL_BG) do
        columns(key: 'dlg_p_head', count: 2, weights: [1, 0], row_align: :center) do
          text(slot: '0', key: 'dlg_p_title', content: title, emphasis: :strong)
          button(slot: '1', key: 'dlg_p_x', label: 'X', tooltip: 'Cancel', a11y_label: 'X, cancel', on: { activate: cancel })
        end
        inputs = []
        go = nil
        columns(key: 'dlg_p_body', count: 2, weights: [1, 0], row_align: :start) do
          stack(slot: '0', key: 'dlg_p_left', gap: 8) do
            text(key: 'dlg_p_ask', content: ask) if ask
            case pr[:kind]
            when 'text', 'sound', 'set_name', 'plan_name'
              t = text_input(key: "dlg_p_t_#{k}", a11y_label: title, value: (pr[:kind] == 'sound' ? item[:sound] : item[:text]).to_s, max_length: 500,
                             placeholder: { 'sound' => SOUND_EXAMPLE, 'set_name' => 'Hunting', 'plan_name' => 'Level 100' }.fetch(pr[:kind], ''),
                             on: { submit: proc { |ev| go.call(ev) } })
              inputs << t
              go = case pr[:kind]
                   when 'text' then proc { |ev| events << [:dialog, :apply, { 'text' => ev.submission[t.cid].to_s }] }
                   when 'sound' then proc { |ev| events << [:dialog, :sound, ev.submission[t.cid].to_s] }
                   when 'plan_name' then proc { |ev| events << [:dialog, :tr, :save_plan, ev.submission[t.cid].to_s] }
                   else proc { |ev| events << [:dialog, :set_name, ev.submission[t.cid].to_s] }
                   end
            when 'trigger'
              p = text_input(key: "dlg_p_tp_#{k}", label: 'When the game says', value: item[:pattern].to_s, max_length: 1000,
                             placeholder: 'You are stunned', on: { submit: proc { |ev| go.call(ev) } })
              c = text_input(key: "dlg_p_tc_#{k}", label: 'Send', value: item[:command].to_s, max_length: 1000, placeholder: 'stand',
                             on: { submit: proc { |ev| go.call(ev) } })
              e = rx = ic = on = nil
              stack(key: 'dlg_p_tf', orientation: :horizontal, gap: 12) do
                every = Lode.on_step(item[:cooldown] || 1.0, 0, 3600, 0.5)
                e = number_input(key: "dlg_p_te_#{k}", label: 'At most every (s)', value: every,
                                 min: 0, max: 3600, step: 0.5, digits: 1, width: 130)
                rx = checkbox(key: "dlg_p_trx_#{k}", label: 'Regular expression', checked: item[:regex] ? true : false, align: :end)
                ic = checkbox(key: "dlg_p_tic_#{k}", label: 'Ignore case', checked: item.key?(:icase) ? item[:icase] : true, align: :end)
                on = checkbox(key: "dlg_p_ton_#{k}", label: 'On', checked: item.key?(:on) ? item[:on] : true, align: :end)
              end
              inputs.concat([p, c, e, rx, ic, on])
              go = proc do |ev|
                s = ev.submission
                events << [:dialog, :apply, { 'pattern' => s[p.cid].to_s, 'command' => s[c.cid].to_s, 'cooldown' => (s[e.cid].to_f - every).abs < 0.001 ? item[:cooldown] || every : s[e.cid],
                                              'regex' => s[rx.cid], 'icase' => s[ic.cid], 'on' => s[on.cid] }]
              end
              text(key: 'dlg_p_th', tone: :neutral,
                   content: 'In Send: $1 is what a (group) of the pattern caught, \r between commands, \p waits a second.')
            when 'window'
              nm = text_input(key: "dlg_p_wn_#{k}", label: 'Name', value: item[:name].to_s, max_length: 40, placeholder: 'Loot', width: 240,
                              on: { submit: proc { |ev| go.call(ev) } })
              ph = textarea(key: "dlg_p_wp_#{k}", label: 'Story lines with any of these (one a line)', value: item[:phrases].to_s, rows: 4,
                            max_length: 4000)
              wrx = wcs = wcp = nil
              stack(key: 'dlg_p_wf', orientation: :horizontal, gap: 12) do
                wrx = checkbox(key: "dlg_p_wrx_#{k}", label: 'Regular expressions', checked: item[:regex] ? true : false)
                wcs = checkbox(key: "dlg_p_wcs_#{k}", label: 'Match case', checked: item[:case] ? true : false)
                wcp = checkbox(key: "dlg_p_wcp_#{k}", label: 'In the story too', checked: item[:copy] ? true : false,
                               tooltip: 'Off: the lines move out of the story into this window')
              end
              text(key: 'dlg_p_wsrc', content: 'And everything the game sends to:', tone: :neutral)
              srcs = {}
              Lode::WINDOW_SOURCES.each_slice(4).with_index do |row, r|
                stack(key: "dlg_p_ws#{r}", orientation: :horizontal, gap: 12) do
                  row.each do |id, name|
                    srcs[id] = checkbox(key: "dlg_p_ws_#{id}_#{k}", label: name, checked: Array(item[:sources]).include?(id))
                  end
                end
              end
              inputs.concat([nm, ph, wrx, wcs, wcp, *srcs.values])
              go = proc do |ev|
                s = ev.submission
                events << [:dialog, :apply, { 'name' => s[nm.cid].to_s, 'phrases' => s[ph.cid].to_s, 'regex' => s[wrx.cid], 'case' => s[wcs.cid],
                                              'copy' => s[wcp.cid], 'sources' => srcs.select { |_, c| s[c.cid] == true }.keys }]
              end
            when 'panel'
              nm = text_input(key: "dlg_p_pn_#{k}", label: 'Name', value: item[:name].to_s, max_length: 40, placeholder: 'Combat', width: 240,
                              on: { submit: proc { |ev| go.call(ev) } })
              text(key: 'dlg_p_ph', content: 'Holds (in this order):', tone: :neutral)
              picks = {}
              Lode::L6_PANEL_PARTS.each_slice(5).with_index do |row, r|
                stack(key: "dlg_p_pp#{r}", orientation: :horizontal, gap: 12) do
                  row.each do |id|
                    picks[id] = checkbox(key: "dlg_p_pp_#{id}_#{k}", label: Lode::L6_NAMES[id], checked: Array(item[:parts]).include?(id))
                  end
                end
              end
              pac = phd = nil
              stack(key: 'dlg_p_pf', orientation: :horizontal, gap: 12) do
                pac = checkbox(key: "dlg_p_pac_#{k}", label: 'Side by side', checked: item[:across] ? true : false,
                               tooltip: 'Off: one under another')
                if pr[:mode] == :add
                  phd = checkbox(key: "dlg_p_phd_#{k}", label: 'Hide those parts on the board', checked: true,
                                 tooltip: 'The module takes their place (HIDDEN brings a part back)')
                end
              end
              inputs.concat([nm, *picks.values, pac, *[phd].compact])
              go = proc do |ev|
                s = ev.submission
                events << [:dialog, :apply, { 'name' => s[nm.cid].to_s, 'parts' => picks.select { |_, c| s[c.cid] == true }.keys,
                                              'across' => s[pac.cid], 'hide' => phd ? s[phd.cid] : false }]
              end
            when 'layout'
              ln = text_input(key: "dlg_p_ln_#{k}", label: 'Name', value: item[:name].to_s, max_length: 40, placeholder: 'Hunting', width: 240,
                              on: { submit: proc { |ev| go.call(ev) } })
              from = nil
              if pr[:mode] == :add
                from = component(:select, key: "dlg_p_lf_#{k}", label: 'A copy of', value: item[:from].to_s,
                                          options: Array(item[:choices]).map { |v, l| { value: v, label: l } })
              end
              inputs.concat([ln, *[from].compact])
              go = proc do |ev|
                s = ev.submission
                events << [:dialog, :apply, { 'name' => s[ln.cid].to_s, 'from' => from ? s[from.cid].to_s : nil }]
              end
            when 'macro'
              sk = text_input(key: "dlg_p_mk_#{k}", label: 'Shortcut', value: item[:key].to_s, max_length: 40, placeholder: 'F2', width: 160,
                              on: { submit: proc { |ev| go.call(ev) } })
              c = text_input(key: "dlg_p_mc_#{k}", label: 'Content', value: item[:content].to_s, max_length: 2000,
                             placeholder: 'incant 1615\r', on: { submit: proc { |ev| go.call(ev) } })
              ty = checkbox(key: "dlg_p_mt_#{k}", label: 'Put it in the command line (do not send)', checked: item[:type] ? true : false)
              inputs.concat([sk, c, ty])
              go = proc do |ev|
                s = ev.submission
                events << [:dialog, :apply, { 'key' => s[sk.cid].to_s, 'content' => s[c.cid].to_s, 'type' => s[ty.cid] }]
              end
            else
              Lode::MACRO_VARIABLES.each_with_index do |(code, about), i|
                columns(key: "dlg_p_v#{i}", count: 2, weights: [1, 3]) do
                  text(slot: '0', key: "dlg_p_vc#{i}", content: code, emphasis: :strong)
                  text(slot: '1', key: "dlg_p_va#{i}", content: about)
                end
              end
              go = cancel
            end
            text(key: "dlg_p_note_#{d[:ed]}", content: note, tone: error ? :danger : :positive) if note
          end
          stack(slot: '1', key: 'dlg_p_btns', gap: 6) do
            button(key: 'dlg_p_ok', label: 'Okay', variant: :primary, **(inputs.empty? ? {} : { submit: inputs }),
                   on: { activate: proc { |ev| go.call(ev) } })
            button(key: 'dlg_p_cancel', label: 'Cancel', on: { activate: cancel }) unless inputs.empty?
          end
        end
        inputs.each { |i| submit(i, inputs) if i.type.to_s == 'text_input' }
        out[:focus] = inputs.first.cid if inputs.first && d[:focus_ed] == d[:ed]
      end
    end
  end

  # ADVANCED, as Wrayth's Advanced Options: each option's name with its box
  # on the right, in a black list, kept on Okay. values come from the view.
  def self.dialog_advanced(b, d, out)
    values = d[:values] || {}
    refs = {}
    rows = (d[:fields] || []).group_by { |f| f[:group] }
    b.instance_exec do
      group(key: "dlg_adv_#{d[:rev]}", width: out[:w], padding: 6, border_width: 1, radius: 0,
            border_color: Lode::DLG_FRAME, background: Lode.rgb(0, 0, 0)) do
        scroll(key: 'dlg_adv_s', height: Lode.dialog_area(330)) do
          rows.each_with_index do |(name, list), gi|
            text(key: "dlg_adv_g#{gi}", content: name, emphasis: :strong) if name
            list.each do |f|
              key = "dlg_a_#{f[:key]}_#{d[:rev]}"
              v = values[f[:key]]
              columns(key: "dlg_ar_#{f[:key]}", count: 2, weights: [1, 0], row_align: :center) do
                text(slot: '0', key: "#{key}_t", content: f[:label])
                refs[f[:key]] = if f[:type] == :number_input
                                  number_input(slot: '1', key: key, label: '', value: Lode.on_step(v, f[:min], f[:max], f[:step] || 1), min: f[:min],
                                               max: f[:max], step: f[:step], width: 96, tooltip: f[:tooltip])
                                else
                                  checkbox(slot: '1', key: key, label: '', checked: v ? true : false, tooltip: f[:tooltip])
                                end
              end
            end
          end
        end
      end
      text(key: 'dlg_adv_about', content: 'Point at an option for what it does. Story Window Auto-hide, Tip of the Day and Music ' \
                                           'have nothing to do here.', tone: :neutral)
    end
    out[:refs] = refs
  end

  # TEXT STYLE: one panel's font, fixed-width font (a story window's), size
  # and colours. Each change shows at once on the board behind the dialog;
  # Okay keeps them, Cancel puts them back.
  def self.dialog_style(b, events, d, out)
    st = d[:style] || {}
    k = "#{d[:rev]}_#{d[:sk].to_i}"
    set = ->(key) { proc { |ev| events << [:dialog, :style_set, key, ev.payload[:value]] } }
    fire = ->(*a) { proc { events << [:dialog, *a] } }
    bar = HOT_PARTS.include?(d[:part])
    target = d[:target] == 'bg' || d[:target] == 'link' || (d[:target] == 'tile' && bar) || (d[:target] == 'clothes' && d[:part] == 'doll') ? d[:target] : 'color'
    current = st[target].to_s.downcase
    region = proc { |key| events << [:dialog, :region, key] }
    hex_go = proc { |ev| events << [:dialog, :pick, ev.submission.values.first.to_s] }
    # A whole colour pasted or typed takes at once; a part of one waits.
    hex_typed = proc { |ev| v = ev.payload[:value].to_s.strip; events << [:dialog, :pick, v] if v.match?(HEX_WHOLE) }
    palette = mouse_layers(dialog_palette_layers(current, false, usual: true, style: d[:palette]))
    pw, ph = palette_size(d[:palette])
    preview = style_preview_layers(d, out[:w] - 2)
    parts = (d[:parts] || []).map { |id, name| { value: id, label: name } }
    fonts = ->(usual) { [{ value: '', label: usual }] + STYLE_FONTS.map { |f| { value: f, label: f } } }
    size = (st['size'] || 100).to_i
    b.instance_exec do
      stack(key: 'dlg_sty_top', orientation: :horizontal, gap: 12) do
        component(:select, key: "dlg_sty_p_#{k}", label: 'Panel', options: parts, value: d[:part].to_s,
                  tooltip: 'The panel to style (a right-click on a panel opens this for it)',
                  on: { change: proc { |ev| events << [:dialog, :style_part, ev.payload[:value].to_s] } })
        number_input(key: "dlg_sty_z_#{k}", label: 'Size %', value: Lode.on_step(size, *STYLE_SIZES, 5), min: STYLE_SIZES[0], max: STYLE_SIZES[1],
                     step: 5, width: 90, disabled: !d[:sizable],
                     tooltip: d[:sizable] ? (d[:window] ? 'Its text larger or smaller' : 'The panel drawn larger or smaller: its text and icons') : 'The compass, doll and bars have their own size (CUSTOMIZE LAYOUT)',
                     on: { change: set.('size') })
      end
      if (sv = d[:status])
        # A status window: its statuses as text or art, its ink, and its icon size.
        modes = [{ value: '', label: "Same as the toolbar (#{Lode::STATUS_MODE_NAMES[sv[:global]]})" }] +
                Lode::STATUS_MODES.map { |mo| { value: mo, label: Lode::STATUS_MODE_NAMES[mo].capitalize } }
        stack(key: 'dlg_sty_status', orientation: :horizontal, gap: 12) do
          component(:select, key: "dlg_sty_s_#{k}", label: 'Status as', options: modes, value: Lode.status_mode(st['status']).to_s,
                    tooltip: 'Its statuses as words or art (the toolbar button sets every window)',
                    on: { change: set.('status') })
          inks = [{ value: '', label: "Same as the toolbar (#{Lode::STATUS_INK_NAMES[sv[:ink]]})" }] +
                 Lode::STATUS_INKS.map { |i| { value: i, label: Lode::STATUS_INK_NAMES[i].capitalize } }
          component(:select, key: "dlg_sty_k_#{k}", label: 'In', options: inks, value: Lode.status_ink(st['ink']).to_s,
                    tooltip: 'Its icons in full color or grayscale (the toolbar button sets every window)', on: { change: set.('ink') })
          number_input(key: "dlg_sty_i_#{k}", label: 'Icon size (px)', value: Lode.on_step(sv[:px], *Lode::ICON_PX_RANGE), min: Lode::ICON_PX_RANGE[0],
                       max: Lode::ICON_PX_RANGE[1], step: 1, width: 90,
                       tooltip: 'Its icons, 2 to 72 pixels (rows grow to fit)', on: { change: set.('icons') })
        end
      end
      stack(key: 'dlg_sty_fonts', orientation: :horizontal, gap: 12) do
        component(:select, key: "dlg_sty_f_#{k}", label: 'Font', editable: true, options: fonts.('Fira Code (usual)'),
                  value: st['font'].to_s, tooltip: 'Pick one, or type any font your computer has', on: { change: set.('font') })
        if d[:window]
          component(:select, key: "dlg_sty_m_#{k}", label: 'Fixed-width font', editable: true, options: fonts.('Fira Code (usual)'),
                    value: st['fixed'].to_s, tooltip: 'For the game\'s fixed-width text (tables, maps, some messages)',
                    on: { change: set.('fixed') })
        end
      end
      stack(key: 'dlg_sty_tgt', orientation: :horizontal, gap: 6) do
        text(key: 'dlg_sty_tgt_t', content: 'Color of', tone: :neutral)
        button(key: 'dlg_sty_tc', label: 'Text', a11y_label: "Text#{target == 'color' ? ', picked' : ''}", variant: target == 'color' ? :primary : :default,
               tooltip: 'Pick the color of its plain text (titles a little dimmer)', on: { activate: fire.(:target, 'color') })
        button(key: 'dlg_sty_tl', label: 'Links', a11y_label: "Links#{target == 'link' ? ', picked' : ''}", variant: target == 'link' ? :primary : :default,
               tooltip: 'Pick the color of the words you can click', on: { activate: fire.(:target, 'link') })
        button(key: 'dlg_sty_tb', label: 'Background', a11y_label: "Background#{target == 'bg' ? ', picked' : ''}", variant: target == 'bg' ? :primary : :default,
               tooltip: 'What is behind the whole panel (usual: the window\'s background)', on: { activate: fire.(:target, 'bg') })
        if bar
          button(key: 'dlg_sty_tt', label: 'Buttons', a11y_label: "Buttons#{target == 'tile' ? ', picked' : ''}", variant: target == 'tile' ? :primary : :default,
                 tooltip: 'What is behind its icons (usual: the panel\'s background)', on: { activate: fire.(:target, 'tile') })
        end
        if d[:part] == 'doll'
          button(key: 'dlg_sty_tw', label: 'Clothes', a11y_label: "Clothes#{target == 'clothes' ? ', picked' : ''}", variant: target == 'clothes' ? :primary : :default,
                 tooltip: 'The clothes of the race dolls (usual: white)', on: { activate: fire.(:target, 'clothes') })
        end
      end
      stack(key: 'dlg_sty_colors', orientation: :horizontal, gap: 8) do
        composite(key: 'dlg_palette', width: pw, height: ph, scale: 1, layers: palette, surface_events: true,
                  on: { surface_activate: Lode.surface_proc(palette, &region) })
        hex = text_input(key: "dlg_hex_#{k}_#{target}_#{current.delete('#')}", value: current, placeholder: '#rrggbb', max_length: 9,
                         width: 86, align: :end, a11y_label: 'Color as #rrggbb', tooltip: 'Or type or paste a color: #rrggbb',
                         change_mode: :input, on: { submit: hex_go, change: hex_typed })
        submit(hex, [hex])
      end
      composite(key: 'dlg_sty_preview', width: out[:w] - 2, height: preview[:h], scale: 1, layers: preview[:layers])
      stack(key: 'dlg_sty_btns', orientation: :horizontal, gap: 8) do
        button(key: 'dlg_sty_reset', label: 'Usual style', tooltip: 'This panel back to the usual font, size and colors',
               on: { activate: fire.(:style_reset) })
        button(key: 'dlg_sty_all', label: 'Use on every panel', tooltip: 'Every panel gets this font, size and colors (Cancel undoes it)',
               on: { activate: fire.(:style_all) })
      end
      text(key: 'dlg_sty_about', content: "Text in a color of its own (status, warnings, highlights)#{' and the buttons' unless bar} keeps it.",
           tone: :neutral)
    end
  end

  # Text Style's sample: the panel's background, its text in the style.
  # @return [Hash] :layers and :h
  def self.style_preview_layers(d, w)
    st = d[:style] || {}
    size = (12 * (style_factor(st) || 1)).round(1)
    font = style_font(st['font']) || FONT
    fg = hex_rgb(st['color']) || VALUE
    link = hex_rgb(st['link']) || (d[:window] ? STYLE_LINK : VALUE)
    lines = [['Your plain text: You also see a wooden chest.', fg, font],
             ['Words you click: a wooden chest', link, font],
             ['TITLES AND CAPTIONS', d[:window] ? nil : (hex_rgb(st['color'])&.merge(a: 0.66) || CAPTION), font],
             ['Fixed-width text:  |  1  |  22  |  333  |', d[:window] ? fg : nil, style_font(st['fixed']) || FONT]]
    lines.select! { |_, c, _| c }
    row = (size * 1.5).ceil
    h = 8 + row * lines.size
    l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: h, color: part_back(st, hex_rgb(d[:bg]) || BG) },
         { kind: :rectangle, mode: :stroke, x: 0.5, y: 0.5, w: w - 1, h: h - 1, color: DLG_FRAME, line_width: 1 }]
    lines.each_with_index do |(text, color, family), i|
      l << { kind: :label, x: 8, y: 4 + row * i, w: w - 16, h: row, text: text, align: :start, font_unit: :px, font_size: size,
             font_family: family, foreground: color, emphasis: :normal }
    end
    { layers: l, h: h }
  end

  # A list of sounds with a Play button for the one picked.
  def self.dialog_sound_choice(ui, events, kind, choice)
    sel = nil
    ui.stack(key: "#{choice[:key]}_row", orientation: :horizontal, gap: 8) do
      sel = component(:select, **choice)
      button(key: "#{choice[:key]}_play", label: 'Play', submit: [sel],
             on: { activate: proc { |ev| events << [:dialog, :alert_play, kind, ev.submission[sel.cid].to_s] } })
      button(key: "#{choice[:key]}_browse", label: 'Browse...', tooltip: 'Use a sound file of your own',
             on: { activate: proc { events << [:dialog, :alert_browse, kind] } })
    end
    sel
  end

  # The creature pictures: how many there are, and the button for more. Not a setting, so nothing for Okay to keep.
  def self.dialog_creature_art(ui, events)
    art = CreatureArt.view
    have = art[:none] ? 'You have none yet, so every creature has the claw sign.' : "You have #{art[:count]}."
    ui.divider(key: 'dlg_creature_art_d')
    ui.text(key: 'dlg_creature_art_h', content: 'Creature pictures', emphasis: :strong)
    ui.text(key: 'dlg_creature_art_m', content: "From LODE's page on GitHub, and only when you ask. A picture you made yourself (data/lode/creatures) is left alone.\n" \
                                                       'They are AI-generated under human creative direction: unofficial interpretations, not official GemStone IV artwork.', tone: :neutral)
    ui.stack(key: 'dlg_creature_art', orientation: :horizontal, gap: 8) do
      button(key: 'dlg_creature_art_get', label: art[:busy] ? "Downloading: #{art[:busy]}" : (art[:none] ? 'Download the pictures' : 'Look for new ones'), disabled: art[:busy] ? true : false,
             on: { activate: proc { events << [:dialog, :creature_art] } })
      text(key: 'dlg_creature_art_said', content: art[:busy] ? '' : art[:said] || have, tone: :neutral)
    end
  end

  # REPEATED LINES: what BATTLE's five-times rule has counted, and the ways to clear it. Nothing to save: each button acts at once.
  def self.dialog_repeated(b, events, d, out)
    seen = d[:seen] || { rows: [], total: 0, out: 0 }
    most = Lode::LOOT_SAME
    state = if !seen[:on] then 'The switch is off (right-click BATTLE, Repeated lines): nothing is counted or left out now.'
            elsif !seen[:combat] then 'COMBAT is not on ALL or YOU: nothing is counted or left out now.'
            else 'On: counting, and leaving out what is over the count.'
            end
    ti = nil
    b.instance_exec do
      text(key: 'dlg_rep_help', tone: :neutral,
           content: "A creature's idle line is shown #{most} times and left out of the story after that, for every character in LODE on this computer. " \
                    'A line you clear shows again and counts from none. Never a line with you or a player in it, a death, a spell being prepared or a creature hiding.')
      text(key: 'dlg_rep_state', content: "#{state} #{seen[:total]} lines counted, #{seen[:out]} left out.")
      if seen[:rows].empty?
        text(key: 'dlg_rep_none', content: 'No lines are counted yet.', tone: :neutral)
      else
        # (the line picked, not its row: the list sorts itself again as the counts go up)
        at = d[:line] ? seen[:rows].index { |line, _| line == d[:line] } : d[:sel]
        sel = at.is_a?(Integer) ? ["r#{at}"] : []
        pick = proc do |ev|
          row = Array(ev.payload[:rows]).first.to_s
          i = row.delete_prefix('r').to_i
          events << [:dialog, :select, i] << [:dialog, :seen, :pick, (seen[:rows][i] || []).first] if row.start_with?('r')
        end
        rows = seen[:rows].each_with_index.map do |(line, n), i|
          { key: "r#{i}", cells: { 'line' => line, 'times' => n > most ? "#{most}+" : n.to_s, 'now' => n > most ? 'left out' : 'shown' },
            **(n > most ? {} : { cell_foregrounds: %w[line now].map { |c| { column: c, color: Lode.rgb(150, 158, 172, 0.7) } } }) }
        end
        scroll(key: "dlg_rep_s_#{d[:rev]}_#{d[:tkey]}", height: Lode.dialog_area(Lode::DIALOG_LIST_H)) do
          table(key: "dlg_rep_t_#{d[:rev]}_#{d[:tkey]}", headers: true, selection: :single, scrollable: false, grid_lines: :horizontal, sortable: true,
                columns: [{ key: 'line', label: 'Line', expand: true }, { key: 'times', label: 'Times', align: :end }, { key: 'now', label: 'Now' }],
                rows: rows, selected: sel, on: { selection_change: pick })
        end
        text(key: 'dlg_rep_more', tone: :neutral, content: "The #{seen[:rows].size} most seen of #{seen[:total]}. *lode repeated <name or noun> lists the others that name it.") if seen[:total] > seen[:rows].size
      end
      stack(key: 'dlg_rep_btns', orientation: :horizontal, gap: 8) do
        button(key: 'dlg_rep_line', label: 'Clear this line', disabled: !d[:sel].is_a?(Integer), tooltip: 'The line picked in the list shows again and counts from none',
               on: { activate: proc { events << [:dialog, :seen, :line] } })
        button(key: 'dlg_rep_all', label: 'Clear all...', disabled: seen[:total].zero?, confirm: 'Clear every repeated line? They all show again and count from none.',
               tooltip: 'Every line shows again', on: { activate: proc { events << [:dialog, :seen, :all] } })
      end
      stack(key: 'dlg_rep_word', orientation: :horizontal, gap: 8) do
        ti = text_input(key: "dlg_rep_w_#{d[:rev]}_#{d[:tkey]}", label: 'A name or a noun', value: '', max_length: 60, placeholder: 'golem, or gorefrost golem')
        button(key: 'dlg_rep_word_go', label: 'Clear every line that names it', submit: [ti], tooltip: 'Every counted line with that name or noun in it shows again',
               on: { activate: proc { |ev| events << [:dialog, :seen, :word, ev.submission[ti.cid].to_s] } })
      end
    end
    out[:no_ok] = true
    out[:cancel] = 'Close'
  end

  # The redrawn maps: how many are on their rooms, and the button for more. Not a setting, so nothing for Okay to keep.
  def self.dialog_map_pack(ui, events)
    maps = MapPack.view
    have = if maps[:script] then ';regional_maps is running and puts them on itself, whatever is ticked above.'
           elsif maps[:count].positive? then "#{maps[:count]} are on."
           elsif maps[:have] then 'You have them; they are off.'
           else 'You have none yet.'
           end
    ui.divider(key: 'dlg_map_pack_d')
    ui.text(key: 'dlg_map_pack_h', content: 'Redrawn maps', emphasis: :strong)
    ui.text(key: 'dlg_map_pack_m', content: "Each town with its surroundings on one map, and the guilds, halls and hunting grounds, all in one style. About 35 MB, from LODE's page on GitHub, and only when you ask.\n" \
                                            'They follow the maps players have drawn over the years, and name their makers where the old map did. They are unofficial, and your saved map database is not changed. ' \
                                            'If you save or upload the map database yourself, untick "Use the redrawn maps" first: saved with them on, they stay in it.', tone: :neutral)
    ui.stack(key: 'dlg_map_pack', orientation: :horizontal, gap: 8) do
      button(key: 'dlg_map_pack_get', label: maps[:busy] ? "Downloading: #{maps[:busy]}" : (maps[:have] ? 'Look for new ones' : 'Download the maps'), disabled: maps[:busy] ? true : false,
             on: { activate: proc { events << [:dialog, :map_pack] } })
      text(key: 'dlg_map_pack_said', content: maps[:busy] ? '' : maps[:said] || have, tone: :neutral)
    end
  end

  # SETTINGS: a tab down the left for the whole window and for each part
  # with options, one plain line on what it covers, its everyday choices,
  # then the rest under headings (all shown: nothing folded away), and a
  # note on where its other options live. Kept on Okay.
  def self.dialog_settings(b, events, d, out)
    values = d[:values] || {}
    sections = d[:sections] || []
    order = d[:order] || 'grouped'
    refs = {}
    field = lambda do |ui, f|
      key = "dlg_s_#{f[:key]}_#{d[:rev]}"
      v = values[f[:key]]
      tip = f[:tooltip] ? { tooltip: f[:tooltip] } : {}
      refs[f[:key]] = case f[:type]
                      when :checkbox then ui.checkbox(key: key, label: f[:label], checked: v ? true : false, **tip)
                      when :select
                        choice = { key: f[:turn] ? "#{key}_#{f[:turn]}" : key, label: f[:label], options: f[:options], **tip,
                                   **(f[:options].any? { |o| o[:value] == v.to_s } ? { value: v.to_s } : {}) }
                        f[:play] ? dialog_sound_choice(ui, events, f[:play], choice) : ui.component(:select, **choice)
                      when :number_input
                        ui.number_input(key: key, label: f[:label], value: Lode.on_step(v, f[:min], f[:max], f[:step] || 1), min: f[:min], max: f[:max],
                                        step: f[:step] || 1, **tip)
                      when :textarea
                        ui.component(:textarea, key: key, label: f[:label], value: v.to_s, rows: f[:rows] || 4, max_length: 8000, **tip)
                      else ui.text_input(key: key, label: f[:label], value: v.to_s, max_length: 200, **tip,
                                         **(f[:placeholder] ? { placeholder: f[:placeholder] } : {}))
                      end
      ui.text(key: "#{key}_ex", content: "For example:\n#{f[:example]}", tone: :neutral) if f[:example]
    end
    # As tall as the list of tabs beside it (taller when the grip pulls it).
    height = dialog_area([SETTINGS_SCROLL_H, (sections.size * SETTINGS_TAB_H).round].max)
    names = sections.map { |s| s[:name] }
    open = names.index(d[:stab].to_s) || 0
    sorts = {}
    b.instance_exec do
      stack(key: 'dlg_s_order', orientation: :horizontal, gap: 6) do
        text(key: 'dlg_s_order_t', content: 'Order of the tabs (Frontend stays first):', tone: :neutral)
        Lode::SETTINGS_ORDERS.each do |k, label|
          sorts[k] = button(key: "dlg_s_order_#{k}", label: label, tooltip: Lode::SETTINGS_ORDER_TIPS[k], variant: order == k ? :primary : :default,
                            on: { activate: proc { |ev| events << [:dialog, :settings_order, k, refs.transform_values { |r| ev.submission[r.cid] }] } })
        end
      end
      tabs(key: "dlg_stabs_#{d[:rev]}_#{d[:skey].to_i}", names: names, vertical: true, selected: open,
           on: { select: proc { |ev| events << [:dialog, :stab, names[ev.payload[:index].to_i]] } }) do
        sections.each_with_index do |s, i|
          slug = Lode.settings_slug(s[:name])
          group(key: "dlg_sg_#{slug}", slot: s[:name]) do
            scroll(key: "dlg_ss_#{slug}", height: height) do
              stack(key: "dlg_sst_#{slug}", gap: 10) do
                text(key: "dlg_sa_#{i}", content: s[:about], tone: :neutral) if s[:about]
                s[:fields].each { |f| field.(self, f) }
                Array(s[:more]).each_with_index do |(heading, list, about), j|
                  divider(key: "dlg_sx_#{slug}_#{j}")
                  text(key: "dlg_sh_#{slug}_#{j}", content: heading, emphasis: :strong)
                  text(key: "dlg_sm_#{slug}_#{j}", content: about, tone: :neutral) if about
                  list.each { |f| field.(self, f) }
                end
                Lode.dialog_creature_art(self, events) if s[:creature_art]
                Lode.dialog_map_pack(self, events) if s[:map_pack]
                text(key: "dlg_sn_#{slug}", content: s[:note], tone: :neutral) if s[:note]
              end
            end
          end
        end
      end
      text(key: 'dlg_s_hint', content: 'Pick a part of the window on the left to see its options.', tone: :neutral)
      sorts.each_value { |btn| submit(btn, refs.values) } unless refs.empty?
    end
    out[:refs] = refs
  end
end

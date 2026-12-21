# Which dialog is open and what is in it.

module UberSuiteWebUI
  # --- the in-page dialogs: their state and saving (dialog_box draws them) ----
  # @dialog: { kind:, rev: (one per opening), ed: (a new editor), tkey: (a new
  # list), tab:, sel: (the row picked, :new while adding, nil), target:
  # ('color' or 'background'), note:, error:, focus_ed:, naming:, draft: }.
  # The draft is what Okay keeps; nothing is saved before it.
  DIALOG_FOR_TAB = { 'story' => 'triggers', 'macros' => 'macros', 'text' => 'highlights' }.freeze
  HL_HEAD = '(?<![A-Za-z0-9_])(?:'
  HL_TAIL = ')(?![A-Za-z0-9_])'
  HL_NEW_COLOR = { 'name' => '#7ee787', nil => '#ffd75e' }.freeze
  DIALOG_PROMPT_FOR = { 'highlights' => 'text', 'triggers' => 'trigger', 'macros' => 'macro', 'windows' => 'window',
                        'panels' => 'panel', 'layouts' => 'layout' }.freeze
  # The Preset tab's words on each element, and a line or two to show it.
  PRESET_ABOUT = {
    'roomName'          => ['The name of the room you are currently in.', "[Wehnimer's, Outside Gate]"],
    'roomDesc'          => ['What the room looks like.', 'Citizens, merchants and assorted dregs of society jostle against...'],
    'creatures'         => ['Creatures and the other bold text the game sends.', 'You also see a cave troll.'],
    'noncombatants'     => ['Creatures that will not fight you.', 'You also see a domestic cat.'],
    'creaturesMono'     => ['Bold text inside fixed-width text, as in tables.', '  cave troll           3'],
    'flares'            => ['Weapon, armor and spell flares.', '** Your longsword flares with a burst of flame! **'],
    'speech'            => ['What people say.', 'Somebody says, "Well met."'],
    'whispers'          => ['What people whisper.', 'Somebody whispers, "Over here."'],
    'thoughts'          => ['What you hear over the ESP network.', '[General]-Somebody: "Anyone selling a cloak?"'],
    'watching'          => ['What you watch others do.', 'Somebody just arrived.'],
    'players'           => ["Other characters' names.", 'Also here: Somebody'],
    'exits'             => ['The obvious exits.', 'Obvious paths: north, east, out'],
    'links'             => ['Words you can click for their verbs.', 'You also see a wooden chest.'],
    'linksMono'         => ['Clickable words inside fixed-width text.', '  a wooden chest'],
    'selectedLinks'     => ['A link while its menu is open.', 'You also see a wooden chest.'],
    'selectedLinksMono' => ['A link inside fixed-width text while its menu is open.', '  a wooden chest'],
    'commands'          => ['The commands you send, as they show in the story.', '>look'],
    'selectedText'      => ['Text you select with the mouse.', 'Text you drag the mouse over.']
  }.freeze

  def self.dialog_open(kind)
    return unless DIALOG_TITLES.key?(kind)
    return if @dialog && @dialog[:kind] == kind

    training_keep(@dialog[:draft]) if @dialog && @dialog[:kind] == 'training' # another dialog in its place: the goals stay

    @dialog_rev = @dialog_rev.to_i + 1
    @dialog = { kind: kind, rev: @dialog_rev, ed: 0, tkey: 0, tab: 0, sel: kind == 'highlights' ? 0 : nil, target: 'color',
                note: nil, error: false, sort: nil, prompt: nil, pn: 0, draft: dialog_draft(kind) }
    @l6_options = @l6_menu = false
  end

  # Where a dialog was dragged to and how much bigger it was made, by kind:
  # { x:, y:, w:, grow: } in page pixels (grow: the height added to its
  # list), nil while it opens where it always did. The one being dragged
  # shows where it is now; the saved one once let go.
  def self.dialog_geo(kind)
    live = @dialog_live
    return live[:geo] if live && live[:kind] == kind

    g = (settings['dialog-geo'] || {})[kind]
    return nil unless g.is_a?(Hash)

    { x: g['x']&.to_i, y: g['y']&.to_i, w: g['w']&.to_i, grow: g['grow'].to_i }
  end

  # The title strip (:dlg_move) or the corner grip (:dlg_size) pressed. A
  # double-click on either puts the dialog back where and as big as it
  # starts. @return [Symbol, nil] :dialog to draw it again
  def self.dialog_drag_press(kind, x, y, clicks)
    d = @dialog
    at = @dialog_at
    return nil unless d && at

    if clicks.to_i >= 2
      @l6_drag = @dialog_live = nil
      geo = settings['dialog-geo']
      if geo.is_a?(Hash) && geo.key?(d[:kind])
        settings['dialog-geo'] = geo.except(d[:kind])
        save_settings
      end
      return :dialog
    end
    l6_take_motion
    @l6_drag = { id: 'dlg', kind: kind, dkind: d[:kind], x0: x.to_i, y0: y.to_i, from: at, now: at }
    nil
  end

  # The dialog as the pointer has it: moved by its title, or sized by its
  # corner (no smaller than it starts; dialog_box keeps it on the page).
  def self.dialog_dragged(drag, x, y)
    px, py, w, grow = drag[:from]
    dx = x.to_i - drag[:x0]
    dy = y.to_i - drag[:y0]
    if drag[:kind] == :dlg_size
      { x: px, y: py, w: (w + dx).clamp(DIALOG_MIN_W, DIALOG_MAX), grow: (grow + dy).clamp(0, DIALOG_MAX) }
    else
      { x: px + dx, y: py + dy, w: w, grow: grow }
    end
  end

  # Motion and release while a dialog is held. @return [Symbol, nil]
  def self.dialog_drag(drag, x, y, done)
    @l6_drag = nil if done
    unless @dialog && @dialog[:kind] == drag[:dkind]
      @dialog_live = nil
      return nil
    end
    geo = dialog_dragged(drag, x, y)
    if done
      @dialog_live = nil
      return :dialog if (x.to_i - drag[:x0]).abs <= 2 && (y.to_i - drag[:y0]).abs <= 2 # a click, not a drag

      all = settings['dialog-geo'].is_a?(Hash) ? settings['dialog-geo'].dup : {}
      all[drag[:dkind]] = geo.transform_keys(&:to_s)
      settings['dialog-geo'] = all
      save_settings
      return :dialog
    end
    return nil if @dialog_live && @dialog_live[:geo] == geo

    @dialog_live = { kind: drag[:dkind], geo: geo }
    @l6_painted = l6_now
    :dialog
  end

  def self.dialog_close
    training_keep(@dialog[:draft]) if @dialog && @dialog[:kind] == 'training'
    @l6_drag = nil if @l6_drag && @l6_drag[:id] == 'dlg'
    @dialog_live = nil
    @dialog = nil
    prompt_refocus rescue nil
  end

  def self.dialog_draft(kind)
    case kind
    when 'highlights'
      { 'presets' => story_presets.transform_values(&:dup), 'highlights' => Array(saga['highlights']).map(&:dup),
        'ignores' => Array(saga['ignores']).map(&:dup), 'ignores-off' => settings['ignores-off'] == true,
        **%w[room-brackets mono-presets bold-over-highlights].to_h { |k| [k, l6_option_on?(k)] } }
    when 'training'
      { 'goals' => training_clean_goals(settings['training-goals']), 'filter' => 'all', 'pick' => 0 }
    when 'triggers'
      { 'lines' => settings['triggers'].to_s.lines.map(&:chomp), 'triggers-on' => settings['triggers-on'] != false,
        'trigger-help' => settings['trigger-help'] != false }
    when 'macros'
      sets = macro_text_sets(settings['macros'].to_s.strip.empty? ? MACRO_DEFAULTS : settings['macros'])
      active = sets.index { |s| s[:name] == macro_set_name } || 0
      { 'sets' => sets, 'view' => active, 'active' => sets[active][:name], 'macros-on' => macros_on?,
        'macros-numlock' => settings['macros-numlock'] == true, 'tab-target' => tab_target? }
    when 'advanced'
      fields = advanced_fields
      { 'fields' => fields, 'values' => fields.to_h { |f| [f[:key], advanced_value(f[:key])] } }
    when 'style'
      { 'part' => style_choices.first&.first, 'styles' => style_saved.transform_values(&:dup) }
    when 'windows'
      { 'windows' => own_windows.map { |w| w.merge('phrases' => Array(w['phrases']).dup, 'sources' => Array(w['sources']).dup) },
        'saga'    => Array(saga['streams']).map(&:dup) }
    when 'panels' then { 'panels' => own_panels.map { |p| p.merge('parts' => Array(p['parts']).dup) } }
    when 'transfer' then transfer_draft
    when 'layouts'
      list = [{ 'key' => 'l6', 'name' => 'Custom 1' }] + layout_list.map { |k, n| { 'key' => k, 'name' => n } }
      { 'list' => list, 'use' => settings['design'].to_s, 'n' => 0, 'shown' => list.to_h { |r| [r['key'], layout_shown(r['key'])] } }
    else
      sections = settings_sections
      { 'sections' => sections, 'values' => settings_section_fields(sections).to_h { |f| [f[:key], settings_value(f[:key])] } }
    end
  end

  # ADVANCED's options: Wrayth's that mean something here, then a box for
  # each quick link (QUICK_LINKS) to show it or not.
  def self.advanced_fields
    story = [
      { key: 'url-links', type: :checkbox, label: 'Make URL Links', tooltip: 'Web addresses in the story are links that open in your browser' },
      { key: 'links', type: :checkbox, label: 'Show Links',
        tooltip: 'Game links in the story: an object opens its menu, a command is sent (Alt+L switches them)' },
      { key: 'local-echo', type: :checkbox, label: 'Local Echo', tooltip: 'Each command you send, in the story after the prompt' },
      { key: 'story-buffer', type: :number_input, label: 'Scroll Back Buffer', min: STORY_KEEP_RANGE.first, max: STORY_KEEP_RANGE.last,
        step: 500, tooltip: 'Lines each story window keeps to scroll back through' },
      { key: 'sounds', type: :checkbox, label: 'Sound', tooltip: 'The sounds highlights play' }
    ].map { |f| f.merge(group: 'Story') }
    windows = [{ key: 'wheel-scroll', type: :checkbox, label: 'Mouse Wheel Scrolling', group: 'Windows',
                 tooltip: 'The wheel scrolls every part whose contents do not fit: the feeds, timers, players, creatures, ' \
                          'treasure, effects, hazards, gems, room, hands and quick links (the story windows always scroll)' }]
    quick = QUICK_LINKS.map do |key, label, _what, tip|
      { key: "quick-#{key}", type: :checkbox, label: label, tooltip: tip, group: 'Quick links' }
    end
    story + windows + quick
  end

  def self.advanced_value(key)
    case key
    when 'links' then links_on?
    when 'story-buffer' then story_keep
    else settings[key] != false
    end
  end

  # Every option SETTINGS can show, by its setting: the setup window's
  # fields, ADVANCED's, the screen reader's and the parts' own switches.
  def self.settings_catalog
    yes_no = ->(key, label) { { key: key, type: :checkbox, label: label } }
    pick = ->(key, label, names) { { key: key, type: :select, label: label, options: names.map { |k, v| { value: k, label: v } } } }
    own = [
      pick.('rt-style', 'Looks like', RT_STYLE_NAMES), pick.('rt-layout', 'The two gauges', RT_LAYOUT_NAMES),
      yes_no.('rt-cast', 'Show cast roundtime (blue) as well as roundtime (red)'),
      pick.('combat-show', 'Show', COMBAT_SHOW_NAMES), pick.('combat-order', 'Order', COMBAT_ORDER_NAMES),
      yes_no.('target-row', 'Show your target on its own row at the top'),
      yes_no.('onslaught', 'Ask the game when the next onslaught is, every minute'),
      yes_no.('messaging', 'Format game notices and channel messages'),
      yes_no.('familiar-speech', 'Copy familiar speech to a feed'),
      yes_no.('map-command', ';map opens this map (off: ;map opens its own window)'),
      yes_no.('bigshot-restart', 'Picking a profile while bigshot hunts stops it and starts it again with that profile'),
      yes_no.('bigshot-start', 'Start hunting as soon as I pick a profile (when bigshot is not running)')
    ]
    list = setup_main_fields + setup_story_fields.reject { |f| f[:key].start_with?('p_') } + setup_macro_fields + advanced_fields +
           reader_fields + own
    list.reject { |f| %i[text textarea].include?(f[:type]) }.to_h { |f| [f[:key], f.except(:group)] }
  end

  # SETTINGS' tabs: one for the whole window, then one for each part that
  # has options of its own. Each shows its everyday choices first, then the
  # rest under a heading or two. [{ name:, about:, fields:, more:
  # [[heading, fields]], note: }]
  def self.settings_sections
    c = settings_catalog
    f = ->(key, label = nil) { label ? c.fetch(key).merge(label: label) : c.fetch(key) }
    restyle = 'Its font and colors: right-click it in the window, then Text style...'
    [
      { name: 'Whole window', about: 'How the whole UberSuite window looks.',
        fields: [f.('font-scale', 'Text size (1 is normal, 2 is twice as big; A- and A+ in the toolbar too)'), f.('design', 'Layout'),
                 f.('icons', 'Show statuses as'), f.('icon-art', 'Icon pictures')],
        more: [['Window frame', [f.('on-top', 'Keep above other windows'), f.('auto-resize', 'Shrink or grow everything to fit the window'),
                                 f.('scale', 'Size (1 = 400 pixels wide)'), f.('background', 'Background color (#rrggbb)')]],
               ['Parts', [f.('part-titles', 'Show each part\'s title (CREATURES, TREASURE...)'),
                          f.('part-dividers', 'Show the thin grey lines inside parts'), f.('part-outlines', 'Draw an outline around each part'),
                          f.('wheel-scroll', 'The mouse wheel scrolls parts whose contents do not fit')]],
               ['For bug reports and Saga users', [f.('saga-import-now', 'When I press Okay, import my Saga settings (saga-settings.json in the Lich folder)'),
                                                   f.('silent-check-interval', 'Seconds between quiet experience and resource checks'),
                                                   f.('display-debug', 'Show debug messages (for bug reports)')]]],
        note: 'Keep above and size change the next time UberSuite starts.' },
      { name: 'Story', about: 'The main window with the game\'s text.',
        fields: [f.('links', 'Clickable links (Alt+L switches them)'), f.('story-times', 'Show the time of each line'),
                 f.('story-prompt', 'Show the game\'s > prompt (R> in roundtime)'), f.('toasts', 'Pop up a note for highlights set to notify')],
        more: [['Links', [f.('link-colors', 'Keep link colors while links are off'), f.('link-underline', 'Always underline links'),
                          f.('url-links', 'Web addresses open in your browser')]],
               ['Scrolling back', [f.('story-native', 'Scrolling window: select, copy, find (Ctrl+F)'),
                                   f.('story-split', 'Scrolling back splits the window, the newest lines below'),
                                   f.('story-buffer', 'Lines kept to scroll back through')]],
               ['Text', [f.('local-echo', 'Show each command you send'), f.('room-brackets', 'Brackets around room names'),
                         f.('mono-presets', 'Colors in fixed-width text (speech, whispers, thoughts)'),
                         f.('bold-over-highlights', 'Creatures stay bold under a highlight')]],
               ['Sounds and triggers', [f.('sounds', 'Play the sounds highlights have'), f.('triggers-on', 'Triggers on')]]],
        note: 'Colors for words: HIGHLIGHTS in the toolbar. Commands sent when the game says something: TRIGGERS. ' + restyle },
      { name: 'Command line', about: 'Where you type, and the keys that send commands.',
        fields: [f.('macros-on', 'Macro keys on (F-keys, number pad...)'), f.('tab-target', 'Tab targets the next creature'),
                 f.('macro-set', 'Macro set in use (Alt+0 to Alt+9 switch sets)')],
        more: [['Number pad', [f.('macros-numlock', 'Number pad macros work with NumLock on (off: NumLock types numbers)')]]],
        note: 'What each key sends: MACROS in the toolbar.' },
      { name: 'Bars', about: 'Health, mana, stamina, spirit, stance, encumbrance and mind.',
        fields: [f.('display-fxp', 'Show field experience numbers in the mind bar'), f.('display-resources', 'Show your profession\'s resource bars'),
                 f.('display-bonuses', 'Show the Lumnis, Fash\'lo\'nae, RPA and 50% scroll chips')],
        more: [['Experience', [f.('display-loudxp', 'Say each experience pulse in the story')]]], note: restyle },
      { name: 'Doll', about: 'The figure that shows your wounds and scars.',
        fields: [f.('doll', 'Doll picture (right-click the doll to change it too)')],
        more: [['Your own picture', [f.('doll-file', "Full path to a .png (empty: scripts/#{DOLL_FILE})")]]] },
      { name: 'Creatures', about: 'The creatures in the room with you.',
        fields: [f.('creature-names', 'Names'), f.('target-row'), f.('creature-icons', 'Icon size (pixels)')],
        more: [['Onslaught', [f.('onslaught', 'Ask the game when the next onslaught is, every minute (when UberSuite starts)')]]], note: restyle },
      { name: 'Players', about: 'The other people in the room.', fields: [f.('player-icons', 'Icon size (pixels)')], note: restyle },
      { name: 'Treasure', about: 'What is on the ground around you.', fields: [f.('treasure-names', 'Names')], note: restyle },
      { name: 'Buffs and debuffs', about: 'Your spells and effects, with the time each has left.',
        fields: [f.('effect-icons', 'Icon size (pixels)')], note: restyle },
      { name: 'Roundtime', about: 'How long until you can act again.', fields: [f.('rt-style'), f.('rt-layout'), f.('rt-cast')] },
      { name: 'AS/CS/DS/TD', about: 'Your attack and defense numbers for the stance you are in.',
        fields: [f.('combat-show'), f.('combat-order')], note: restyle },
      { name: 'Speech and feeds', about: 'Speech, thoughts and announcements.',
        fields: [f.('messaging'), f.('familiar-speech')],
        note: "Formatting shortens recognized death, login and logout notices, replaces channel tags with icons, and marks announcements.\n" \
              "\"Arlen just bit the dust!\" becomes \"Arlen #{UberSuiteMessaging::DEATH_MARKER} Wehnimer's Landing\". " \
              "\"Arlen joins the adventure.\" becomes \"Arlen On\" and \"Arlen has disconnected.\" becomes \"Arlen Off\".\n" \
              "\"[Help]-Arlen: Where is the bank?\" becomes \"#{UberSuiteMessaging::CHANNEL_ICONS_UTF8.fetch('Help')}-Arlen: Where is the bank?\". " \
              "Announcements start with #{UberSuiteMessaging::ANNOUNCEMENT_MARKER_UTF8}.\n\n" \
              "Familiar speech goes to Speech or to your custom familiar windows if you have them. For example, a familiar saying \"Hello!\" in the story " \
              "also appears in that feed. Both options take effect the next time UberSuite starts. " + restyle },
      { name: 'Map', about: 'The map of the area you are in.', fields: [f.('map-command')] },
      { name: 'Bigshot', about: 'Your saved bigshot profiles: click one to hunt with it. HUNT, STOP and SETUP are in the part.',
        fields: [f.('bigshot-restart'), f.('bigshot-start')],
        note: "Profiles are made and changed in bigshot's own setup window (SETUP in the part): Save Current Settings as... " \
              'saves one. While that window is open, close it before picking a profile, as it saves its own settings when it closes.' },
      { name: 'Quick links', about: 'The row of links to common commands. Tick the ones to show.',
        fields: QUICK_LINKS.map { |key, label, *| f.("quick-#{key}", label) } },
      { name: 'Screen reader', about: 'Reading the game aloud (READ in the toolbar).',
        fields: [f.('reader', 'Read new game text aloud'), f.('reader-to'), f.('reader-voice')],
        more: [['What is read', %w[reader-story reader-others reader-moves reader-lich reader-speech reader-thoughts reader-announcements
                                   reader-windows].map { |k| f.(k) }],
               ['Voice', [f.('reader-rate'), f.('reader-volume')]]] }
    ]
  end

  # Every field the sections show, in order.
  def self.settings_section_fields(sections)
    sections.flat_map { |s| s[:fields] + Array(s[:more]).flat_map(&:last) }
  end

  # An option's value as SETTINGS shows it: each as the rest of the suite
  # reads it, so a box shows what is in effect.
  def self.settings_value(key)
    case key
    when 'saga-import-now' then false
    when 'links', 'story-buffer', 'url-links', 'local-echo', 'sounds', 'wheel-scroll', /\Aquick-/ then advanced_value(key)
    when 'macro-set' then macro_set_name
    when 'rt-cast' then settings['rt-cast'].to_s != 'false'
    when 'combat-show' then combat_show
    when 'combat-order' then combat_order
    when *L6_OPTION_KEYS then l6_option_on?(key)
    else settings[key]
    end
  end

  # SETTINGS' Okay: each value as its field takes it. A choice that is not
  # among its options, a colour that is not #rrggbb, or a box the page did
  # not send keeps what it was. @return [Array<String>] the settings changed
  def self.settings_save(values, fields)
    by_key = fields.to_h { |f| [f[:key], f] }
    changed = []
    values.each do |k, v|
      k = k.to_s
      f = by_key[k]
      next if f.nil? || v.nil? || k == 'saga-import-now'

      v = case f[:type]
          when :checkbox then v ? true : false
          when :number_input
            n = v.to_f.clamp(f[:min], f[:max])
            f[:step].is_a?(Float) ? n.round(2) : n.round
          when :select then f[:options].any? { |o| o[:value] == v.to_s } ? v.to_s : next
          else v.to_s.strip
          end
      next if k == 'background' && !hex_rgb(v)
      next if v == settings_value(k)

      settings[k] = v
      changed << k
    end
    @macro_sets = @macro_bindings = nil if changed.include?('macro-set')
    @trigger_rules = nil if changed.include?('triggers-on')
    @story_menu = nil if changed.include?('links')
    changed
  end

  # The flat list of SETTINGS' fields (the tests and anything else that
  # asks which options it holds).
  def self.dialog_settings_fields = settings_section_fields(settings_sections)

  # The macros box as its sets: [{name:, lines:}], lines as typed (comments
  # kept). Lines before the first [Name] are Saga's Default set.
  def self.macro_text_sets(text)
    sets = []
    text.to_s.each_line do |line|
      line = line.chomp
      if (r = macro_parse(line)).is_a?(Hash) && r[:set]
        # Comments before the first [Name] go with it, not a Default of their own.
        if sets.size == 1 && sets[0][:implicit] && macro_rows(sets[0]).empty?
          sets[0] = { name: r[:set], lines: sets[0][:lines] }
        else
          sets << { name: r[:set], lines: [] }
        end
        next
      end
      next if line.strip.empty? && sets.empty?

      sets << { name: 'Default', lines: [], implicit: true } if sets.empty?
      sets.last[:lines] << line
    end
    sets << { name: 'Default', lines: [] } if sets.empty?
    sets.map { |st| st.except(:implicit) }
  end

  def self.macro_sets_text(sets)
    sets.map { |s| (["[#{s[:name]}]"] + s[:lines].reject { |l| l.strip.empty? }).join("\n") }.join("\n\n")
  end

  # A highlight or ignore as the dialog shows it: the text typed and its switches.
  def self.hl_fields(h)
    src = h['src'].to_s
    whole = src.start_with?(HL_HEAD) && src.end_with?(HL_TAIL)
    core = whole ? src[HL_HEAD.size...-HL_TAIL.size] : src
    pat = h['pattern'].to_s
    pat = core if pat.empty?
    regex = h.key?('regex') ? h['regex'] == true : core != Regexp.escape(pat)
    { text: pat, whole: whole, regex: regex, icase: h['flags'].to_s.include?('i'), line: h['scope'] == 'line',
      color: h['color'], background: h['background'], bold: h['bold'] == true, italic: h['italic'] == true,
      underline: h['underline'] == true, notify: h['notify'] == true, sound: h['sound'] }
  end

  # h with its pattern made again from f; nil when Ruby cannot read it.
  # scope: a highlight's (whole line, the match or its group); not an ignore's.
  def self.hl_build(h, f, scope: true)
    pat = saga_pattern(f[:text], regex: f[:regex], whole: f[:whole], case_sensitive: !f[:icase])
    return nil unless pat

    out = h.merge('src' => pat[0], 'flags' => pat[1], 'pattern' => f[:text], 'regex' => f[:regex] ? true : false)
    out['scope'] = f[:line] ? 'line' : (h['scope'] == 'group' ? 'group' : 'match') if scope
    out
  end

  # The draft's indexes the Custom (1) or Names (2) tab lists.
  def self.hl_indexes(dr, tab)
    dr['highlights'].each_index.select { |i| (dr['highlights'][i]['kind'] == 'name') == (tab == 2) }
  end

  # A trigger line as the dialog shows it, nil for a blank or comment line.
  def self.trigger_fields(line)
    raw = line.to_s.strip
    on = true
    if raw.start_with?('#')
      raw = raw.sub(/\A#+\s*/, '')
      on = false
    end
    r = trigger_parse(raw)
    return nil unless r.is_a?(Hash)

    if (m = TRIGGER_RX.match(raw))
      pattern = m[1]
      regex = true
      icase = m[2] == 'i'
    else
      pattern = raw[0...raw.index('=>')].strip
      regex = false
      icase = true
    end
    { pattern: pattern, regex: regex, icase: icase, command: r[:command], cooldown: r[:cooldown], on: on }
  end

  # The line for a trigger: plain text when it can be, else /regex/.
  def self.trigger_line(t)
    pattern = t[:pattern].to_s.strip
    cmd = t[:command].to_s.strip.gsub(/\r?\n/, '\r')
    plain = !t[:regex] && t[:icase] && !pattern.include?('=>') && !pattern.start_with?('/', '#')
    line = plain ? "#{pattern} => #{cmd}" : "/#{t[:regex] ? pattern : Regexp.escape(pattern)}/#{t[:icase] ? 'i' : ''} => #{cmd}"
    line += " => #{format('%g', t[:cooldown])}" unless (t[:cooldown].to_f - TRIGGER_COOLDOWN).abs < 0.001
    t[:on] ? line : "# #{line}"
  end

  # The trigger lines the list shows: [line index, fields].
  def self.trigger_rows(lines) = lines.each_with_index.filter_map { |l, i| (f = trigger_fields(l)) && [i, f] }

  # The macro lines of a set the list shows: [line index, fields].
  def self.macro_rows(set)
    set[:lines].each_with_index.filter_map do |line, i|
      r = macro_parse(line)
      next unless r.is_a?(Hash) && r[:code]

      [i, { key: macro_key_name(r[:code], r[:state], r[:typing]), content: r[:func] ? "{#{r[:func]}}" : r[:cmd].to_s,
            type: !r[:send] }]
    end
  end

  # What the open dialog draws (no draft objects: copies for the page).
  def self.dialog_view
    d = @dialog
    return nil unless d

    dr = d[:draft]
    v = d.slice(:kind, :rev, :ed, :tkey, :tab, :sel, :target, :note, :error, :focus_ed, :naming, :sort).merge(title: DIALOG_TITLES[d[:kind]])
    v[:prompt] = d[:prompt].merge(item: dialog_prompt_item) if d[:prompt]
    case d[:kind]
    when 'highlights'
      v[:presets] = dr['presets'].transform_values(&:dup)
      v[:flags] = dr.slice('room-brackets', 'mono-presets', 'bold-over-highlights', 'ignores-off')
      if d[:tab].to_i.zero?
        v[:preset_list] = STORY_PRESET_TABLE.each_with_index.map do |(k, (name, _)), i|
          st = dr['presets'][k] || {}
          about, sample = PRESET_ABOUT.fetch(k, ['', name])
          { i: i, key: k, text: name, desc: about, sample: sample, color: st['color'], background: st['background'],
            bold: st['bold'] == true, italic: st['italic'] == true, underline: st['underline'] == true }
        end
      end
      v[:list] = case d[:tab]
                 when 1, 2 then dialog_sorted(hl_indexes(dr, d[:tab]).each_with_index.map { |j, i| hl_fields(dr['highlights'][j]).merge(i: i) })
                 when 3 then dialog_sorted(dr['ignores'].each_with_index.map { |h, i| hl_fields(h).merge(i: i) })
                 end
    when 'training'
      v[:tr] = training_view(d)
    when 'triggers'
      v[:on] = dr['triggers-on']
      v[:help] = dr['trigger-help']
      v[:list] = trigger_rows(dr['lines']).map(&:last)
    when 'macros'
      set = dr['sets'][dr['view']] || dr['sets'].first
      v.merge!(sets: dr['sets'].map { |s| s[:name] }, view: dr['view'], active: dr['active'], on: dr['macros-on'],
               numlock: dr['macros-numlock'], tab: dr['tab-target'], keys: macro_keys?, list: macro_rows(set).map(&:last))
    when 'windows'
      v[:list] = window_rows(dr).map(&:last)
    when 'panels'
      v[:list] = dr['panels'].map do |p|
        { name: p['name'].to_s, holds: Array(p['parts']).map { |id| L6_NAMES[id] || id }.join(', '), across: p['across'] == true }
      end
    when 'style'
      id = dr['part'].to_s
      v.merge!(part: id, sk: d[:sk].to_i, parts: style_choices, style: (dr['styles'][id] || {}).dup, window: style_window?(id),
               sizable: style_sizable?(id), bg: settings['background'],
               status: STATUS_WINDOWS.include?(id) ? { px: status_window_px(id, dr['styles']), global: status_mode(settings['icons']) || 'icons' } : nil)
    when 'layouts'
      v[:list] = dr['list'].map do |r|
        note = if r['from'] then "new: a copy of #{layout_name(r['from'])}"
               elsif r['key'] == 'l6' then 'always here'
               end
        { name: r['name'], shown: dr['shown'][r['key']], use: dr['use'] == r['key'], note: note }
      end
    when 'transfer'
      v[:title] = d[:tab].to_i.zero? ? 'Import Settings' : 'Export Settings'
      v[:tx] = transfer_view(dr)
    when 'advanced'
      v.merge!(fields: dr['fields'], values: dr['values'])
    else
      v.merge!(sections: dr['sections'], values: dr['values'])
    end
    v[:geo] = dialog_geo(d[:kind])
    v
  end

  # The list in the order sort by asks (the saved order is kept: it is the
  # order Saga tries them in).
  def self.dialog_sorted(list)
    case @dialog[:sort]
    when 'content' then list.sort_by { |x| [x[:text].to_s.downcase, x[:i]] }
    when 'length' then list.sort_by { |x| [x[:text].to_s.length, x[:text].to_s.downcase, x[:i]] }
    when 'color' then list.sort_by { |x| [dialog_hue(x[:color]), x[:color].to_s, x[:i]] }
    else list
    end
  end

  # A colour's place in a by-colour list: round the hues, then the greys light to dark, then none.
  def self.dialog_hue(hex)
    m = hex.to_s.match(/\A#(\h{2})(\h{2})(\h{2})/)
    return 999 unless m

    r, g, b = m.captures.map { |c| c.hex / 255.0 }
    hi, lo = [r, g, b].max, [r, g, b].min
    return 400 + (1 - hi) * 10 if hi - lo < 0.08

    h = if hi == r then ((g - b) / (hi - lo)) % 6
        elsif hi == g then (b - r) / (hi - lo) + 2
        else (r - g) / (hi - lo) + 4
        end
    (h * 60).round(1)
  end
end

# Which dialog is open and what is in it.

module Lode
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
    hl_preview_sync # a highlights draft not kept: the saved colours again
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
    when 'inventory' then { 'query' => '', 'show' => 'all', 'pick' => nil, 'to' => nil, 'n' => 0 }
    when 'repeated' then {}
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
      values = settings_section_fields(sections).to_h { |f| [f[:key], settings_value(f[:key])] }
      # What the boxes showed, so Okay acts only on a box the player changed:
      # a copy of its own, since a new tab order writes what was typed into 'values'.
      { 'sections' => sections, 'values' => values, 'opened' => values.transform_values { |v| v.is_a?(String) ? v.dup : v } }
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
    side = ->(key, label) { { key: key, type: :number_input, label: label, min: WINDOW_SIZES.min, max: WINDOW_SIZES.max, step: 1 } }
    own = [
      yes_no.('window-lock', 'Lock the window to the size below (it opens at it, and goes back to it when resized or maximized)'),
      yes_no.('window-top', 'When it opens, put its title bar at the top of the screen (Windows)'),
      side.('window-width', 'Locked width (pixels)'), side.('window-height', 'Locked height (pixels)'),
      yes_no.('window-lock-own', format('When I press Okay, lock it to this arrangement\'s own size (%d x %d: a part\'s pixels are the window\'s then)', *window_own_size)),
      pick.('rt-style', 'Looks like', RT_STYLE_NAMES), pick.('rt-layout', 'The two gauges', RT_LAYOUT_NAMES),
      yes_no.('rt-cast', 'Show cast roundtime (blue) as well as roundtime (red)'),
      pick.('combat-show', 'Show', COMBAT_SHOW_NAMES), pick.('combat-order', 'Order', COMBAT_ORDER_NAMES),
      *COMBAT_SWITCHES.map { |k, text| yes_no.(k, text) },
      *HEAD_PARTS.map { |id, key| yes_no.(key, HEAD_NAMES[id]) },
      yes_no.('target-row', 'Show your target on its own row (at the top, or at the bottom when the list starts from the bottom)'),
      yes_no.('creature-pictures', 'Each creature\'s own picture in the list and the target row, where it has one (the pictures of BATTLE; a dead one is faded)'),
      yes_no.('creature-brief', 'Only the counts and your bounty while BATTLE is showing (the list is back when you hide BATTLE)'),
      *CREATURE_SHOWS.map { |what, key| yes_no.(key, what == 'bounty' ? 'Your bounty, and the button for its next step' : CREATURE_SHOW_NAMES[what]) },
      yes_no.('creature-hp-current', 'HP: current (150), when the game reports it'),
      yes_no.('creature-hp-max', 'HP: maximum (300; with current, 150/300)'),
      yes_no.('creature-hp-percent', 'HP: percent (50%)'),
      yes_no.('battle-names', 'Names under the creatures'), pick.('battle-health', 'Health in the bar', BATTLE_HP_SHOWS),
      pick.('battle-dead', 'Dead creatures (a click loots one)', BATTLE_DEADS),
      pick.('battle-formation', 'Formation', BATTLE_FORMATIONS),
      pick.('battle-justify', 'Dynamic: where the creatures stand', BATTLE_JUSTIFIES.transform_values { |text| text.sub(/\ADynamic: they stand /, '').capitalize }),
      yes_no.('battle-fixed-fit', 'Fixed: creatures as large as their rows have room for'),
      { key: 'battle-fixed-size', type: :number_input, label: 'Fixed: size of a creature when they are not (pixels)', min: BATTLE_FIXED['size'][1][0], max: BATTLE_FIXED['size'][1][1], step: 4 },
      { key: 'battle-fixed-space', type: :number_input, label: 'Fixed: from one to the next (percent of the size; under 100 they overlap, the nearer in front)', min: BATTLE_FIXED['space'][1][0], max: BATTLE_FIXED['space'][1][1], step: 5 },
      { key: 'battle-fixed-rows', type: :number_input, label: 'Fixed: rows', min: BATTLE_FIXED['rows'][1][0], max: BATTLE_FIXED['rows'][1][1], step: 1 },
      pick.('battle-face', 'The creatures face', BATTLE_FACES.merge('left' => battle_left_label(BATTLE_FACES['left']))),
      pick.('battle-doll', 'Your injury doll', BATTLE_DOLL_SIDES.merge('left' => battle_left_label(BATTLE_DOLL_SIDES['left']))),
      yes_no.('battle-doll-fill', 'The doll as large as BATTLE has room for, whatever its size (it takes up to half the width)'),
      { key: 'battle-doll-size', type: :number_input, label: 'Size of the doll (percent of its own size)', min: BATTLE_DOLL_SIZE[0], max: BATTLE_DOLL_SIZE[1], step: 5 },
      yes_no.('battle-doll-status', 'Your statuses in a row of their own over the doll, which keeps its room (off: they head the debuffs)'),
      yes_no.('battle-doll-times', 'The time left under each status, debuff and buff beside the doll'),
      yes_no.('battle-doll-debuffs', 'Your debuffs in a column at the doll\'s left'), yes_no.('battle-doll-buffs', 'Your buffs at its right'),
      yes_no.('battle-doll-hurt-only', 'Eyes, BACK and NERVES on it only where you have a wound or a scar'),
      yes_no.('battle-doll-hits', 'The damage you take, as numbers over the doll'),
      yes_no.('battle-doll-ring', 'Your roundtime as a ring under the doll\'s feet (red; your cast roundtime blue, inside it)'),
      pick.('battle-doll-actions', 'What you did last, in lines under the doll\'s feet', ACT_LINES),
      pick.('battle-bars-place', 'Where your bars go', BATTLE_BARS_PLACES),
      yes_no.('doll-hurt-only', 'Show the eyes, BACK and NERVES only where you have a wound or a scar'),
      yes_no.('doll-bleed', 'Mark the wounds that bleed (a drop) and those that are bandaged (a cross); LODE asks HEALTH quietly while you bleed'),
      pick.('doll-click', 'A click on a wound', DOLL_CLICKS),
      yes_no.('battle-group', 'Your group along the top, with their statuses and health'),
      yes_no.('battle-room', 'Everyone else in the room along the top too (your group has gold names)'),
      yes_no.('battle-group-hurt', "Your group's injuries in words under each one, and all their statuses"), pick.('battle-group-align', 'They stand', BATTLE_GROUP_ALIGNS),
      yes_no.('battle-bars', 'Your own bars'),
      *BATTLE_BAR_SHOWS.values.map { |key, name| yes_no.(key, name) },
      yes_no.(BATTLE_BAR_RT[0], 'Roundtime and cast roundtime among the compact bars (the ring under the doll shows them too)'),
      { key: 'battle-bars-size', type: :number_input, label: 'Size of those bars (percent; nothing else changes size)', min: BATTLE_BARS_SIZE[0], max: BATTLE_BARS_SIZE[1], step: 5 },
      yes_no.('battle-hazards', "The room's hazards too, small, before the creatures"),
      yes_no.('battle-loot', 'What a search or skinning gave you over its creature (a +1 once you hold it) for 10 seconds or until you move, and not in the story'),
      yes_no.('battle-arrivals', 'Leave creatures coming and going out of the story while BATTLE shows (their pictures show them)'),
      yes_no.('battle-hazard-lines', 'Leave hazards forming and fading out of the story while BATTLE shows the hazards'),
      yes_no.('battle-companion', "Leave your companion's following and idling out of the story while BATTLE shows (what it does with your weapon stays)"),
      yes_no.('battle-flavor', "Show a creature's very same idle line only five times, while BATTLE shows and COMBAT is on ALL or YOU (never a line with you or a player in it; " \
                               "right-click BATTLE, Repeated lines, lists and clears them)"),
      yes_no.('battle-map', 'The map behind the creatures'),
      { key: 'battle-map-opacity', type: :number_input, label: 'How strong it is drawn (percent; at 100 it is as on MAP)', min: BATTLE_MAP_OPACITY[0], max: BATTLE_MAP_OPACITY[1], step: BATTLE_MAP_STEP },
      pick.('battle-map-clicks', 'Over it', BATTLE_MAP_CLICKS), yes_no.('battle-map-plates', 'Dark plates behind the names and words that stand on it'),
      *FILL_PARTS.keys.map { |id| pick.("#{id}-fill", 'Fill order', fill_choices(id).to_h { |k| [k, FILL_NAMES[k]] }) },
      *BOTTOM_PARTS.map { |id| yes_no.("#{id}-bottom", 'Start from the bottom and fill upward (nearest the newest story lines)') },
      yes_no.('onslaught', 'Ask the game about the Gem Onslaught for the calendar'),
      yes_no.('messaging', 'Format game notices and channel messages'),
      yes_no.('familiar-speech', 'Copy familiar speech to a feed'),
      yes_no.('map-command', ';map opens this map (off: ;map opens its own window)'),
      yes_no.('regional-maps', 'Use the redrawn maps (off: the usual ones)'),
      pick.('map-track', 'My characters on this computer', TRACK_MODES),
      yes_no.('bigshot-restart', 'Picking a profile while bigshot hunts stops it and starts it again with that profile'),
      yes_no.('bigshot-start', 'Start hunting as soon as I pick a profile (when bigshot is not running)'),
      *CAL_LIST.map { |c| yes_no.("cal-show-#{c[:key]}", "The #{c[:name]} calendar") },
      yes_no.('cal-grouped', 'A section for each calendar (off: every calendar in one list)'),
      yes_no.('item-drag', 'Drag items between containers (an item is never put on the ground)'),
      yes_no.('inventory-hands', INV_HANDS_NAME),
      *ESP_CHANNELS.map { |id, (_, name)| yes_no.(ESP_KEYS[id], name) },
      pick.('hot-stance-1', 'First stance button', HOT_STANCE_NAMES), pick.('hot-stance-2', 'Second stance button', HOT_STANCE_NAMES),
      yes_no.('reconnect', 'Log me back in when the connection to the game drops'),
      pick.('palette', 'Colors to choose from', PALETTE_NAMES),
      yes_no.('stay-open', 'Keep a window open with a Reconnect button when I quit or the game logs me out'),
      yes_no.('disarm-box', 'Show the room in a box when I am disarmed or lose an item'),
      yes_no.('item-log', 'Keep a list of the items that leave me, and the room (*lode gone)'),
      yes_no.('hot-ready-flash', 'Flash a hotbar button when its cooldown ends'),
      *ALERT_KINDS.flat_map do |kind, name|
        [yes_no.("alert-#{kind}", "Play a sound for #{name.start_with?('a') ? 'an' : 'a'} #{name}"),
         { key: "alert-#{kind}-sound", type: :select, label: "Sound for #{name.start_with?('a') ? 'an' : 'a'} #{name}", options: alert_options(kind), play: kind }]
      end
    ]
    list = setup_main_fields + setup_story_fields.reject { |f| f[:key].start_with?('p_') } + setup_macro_fields + advanced_fields +
           reader_fields + own
    list.reject { |f| %i[text textarea].include?(f[:type]) }.to_h { |f| [f[:key], f.except(:group)] }
  end

  # SETTINGS' tabs: one for the whole window, then one for each part that
  # has options of its own. Each shows its everyday choices first, then the
  # rest under a heading or two. [{ name:, about:, fields:, more:
  # [[heading, fields]], note: }]
  def self.settings_sections(order = settings_order) = settings_sorted(settings_sections_grouped, order)

  def self.settings_sections_grouped
    c = settings_catalog
    f = ->(key, label = nil) { label ? c.fetch(key).merge(label: label) : c.fetch(key) }
    restyle = 'Its font and colors: right-click it in the window, then Text style...'
    [
      { name: 'Frontend', about: 'How the whole LODE window looks and behaves.',
        fields: [f.('font-scale', 'Text size (1 is normal, 2 is twice as big, 3 the largest; A- and A+ in the toolbar too)'), f.('design', 'Layout'), f.('simple-page'),
                 f.('icons', 'Show statuses as'), f.('icon-color', 'Color of the icons'), f.('palette')],
        more: [['Window frame', [f.('on-top', 'Keep above other windows'), f.('auto-resize', 'Shrink or grow everything to fit the window'),
                                 f.('window-lock'), f.('window-width'), f.('window-height'), f.('window-lock-own'), f.('window-top'),
                                 f.('scale', 'Size (1 = 400 pixels wide)'), f.('background', 'Background color (#rrggbb)').merge(placeholder: 'e.g. #1b212d')]],
               ['Parts', [f.('part-titles', 'Show each part\'s title (CREATURES, TREASURE...)'),
                          f.('part-dividers', 'Show the thin grey lines inside parts'), f.('part-outlines', 'Draw an outline around each part'),
                          f.('wheel-scroll', 'The mouse wheel scrolls parts whose contents do not fit')]],
               ['When you log out or the connection drops', [f.('stay-open'), f.('reconnect')]],
               ['For bug reports and Saga users', [f.('saga-import-now', 'When I press Okay, import my Saga settings (saga-settings.json in the Lich folder)'),
                                                   f.('silent-check-interval', 'Seconds between quiet experience and resource checks'),
                                                   f.('display-debug', 'Show debug messages (for bug reports)')]]],
        note: "Keep above and size change the next time LODE starts.\n\n" \
              "Logging back in needs LODE started from the launcher with a saved login. Closing the window with its X closes everything.\n\n" \
              'Logging in by itself waits 10 seconds, with a way to stop it, and never happens after you quit, when the account logs in somewhere else, or when the game shuts down or drops you for being idle. ' \
              'Your hunting scripts do not start again by themselves.' },
      { name: 'Story', about: 'The main window with the game\'s text.',
        fields: [f.('links', 'Clickable links (Alt+L switches them)'), f.('story-times', 'Show the time of each line'), f.('death-lines', 'A line (NOUN DIES) for each death the spam filter hides'),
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
        more: [['Playing without a mouse', [f.('access-key', 'Keyboard cursor key: steps through every button and row')], kb_about],
               ['Number pad', [f.('macros-numlock', 'Number pad macros work with NumLock on (off: NumLock types numbers)')]],
               ['Saga scripts', [f.('script-lich', 'Saga scripts may send Lich commands, like ;go2 bank')],
                'Off, a script that sends one stops there. Those commands can install and run anything on this computer, so turn it on only if you trust every script you have. ' \
                'On or off, a line that begins with one of your own Lich aliases still runs that alias.']],
        note: 'What each key sends: MACROS in the toolbar.' },
      { name: 'Bars', about: 'Health, mana, stamina, spirit, stance, encumbrance and mind.',
        fields: [f.('display-fxp', 'Show field experience numbers in the mind bar')],
        more: [['Bars to show', BAR_SHOWS.values.map { |key, name| f.(key, name) }, 'The bars that are left fill the space. Your bars in BATTLE have switches of their own.'],
               ['Experience', [f.('display-loudxp', 'Say each experience pulse in the story')]]], note: restyle },
      { name: 'Doll', about: 'The figure that shows your wounds and scars.',
        fields: [f.('doll', 'Doll picture (right-click the doll to change it too)'), f.('doll-hurt-only'), f.('doll-bleed'), f.('doll-click')],
        more: [['Your own picture', [f.('doll-file', "Full path to a .png (empty: scripts/#{DOLL_FILE})").merge(placeholder: OS_KIND == :windows ? 'e.g. C:\Pictures\my doll.png' : 'e.g. ~/Pictures/my doll.png')]]] },
      { name: 'Creatures', about: 'The creatures in the room with you.',
        fields: [f.('creature-names', 'Names'), f.('target-row'), f.('creature-pictures'), f.('creature-brief'), f.('creatures-head'), f.('creature-icons', 'Icon size (pixels)'), f.('creatures-fill'),
                 f.('creatures-bottom')],
        more: [['Over the list', CREATURE_SHOWS.values.map { |key| f.(key) }, 'These count with and without BATTLE. Down to the counts and your bounty, each has a line of its own, so the part can be narrow.'],
               ['Health beside each creature', [f.('creature-hp-current'), f.('creature-hp-max'), f.('creature-hp-percent')],
                'Any or all three, at the right end of the row next to its health bar. Only creatures whose health Lich knows have them.'],
               ['Onslaught', [f.('onslaught', 'Ask the game about the Gem Onslaught, for the Onslaught calendar: when LODE starts, when the skyships come or go, and every few hours (when LODE starts)')]]], note: restyle },
      { name: 'Battle', about: 'The creatures in the room as pictures, side by side: statuses over their heads, damage on them, health under them.',
        fields: [f.('battle-names'), f.('battle-health'), f.('battle-dead'), f.('battle-face'), f.('battle-hazards'), f.('battle-loot'), f.('battle-arrivals'),
                 f.('battle-hazard-lines'), f.('battle-companion'), f.('battle-flavor')],
        more: [['Players along the top', [f.('battle-group'), f.('battle-room'), f.('battle-group-hurt'), f.('battle-group-align')],
                "Their place is kept while nobody is there. The game tells nobody's health or injuries but yours, so these show for your own characters, each in LODE on this computer: " \
                'where one of your group is hurt is under their bar in words (R arm 2 is a rank 2 wound of the right arm), the wounds first and the worst first, ' \
                'and the statuses only they can see (bleeding, poisoned) stand before their name with the ones the room shows.'],
               ['Formation', [f.('battle-formation'), f.('battle-justify'), f.('battle-fixed-rows'), f.('battle-fixed-fit'), f.('battle-fixed-size'), f.('battle-fixed-space')],
                'Dynamic sizes the creatures to fill the part, so they grow and shrink as others come and go; ' \
                'while they are too few to fill it they stand in the middle, at the left or at the right, as you choose. ' \
                'Fixed draws every creature at one size and leaves each in the place it took: the first stands nearest your doll (without the doll, at the side they face), ' \
                'the next ones go out from there, in columns when there is more than one row. Filling their rows, a creature is as tall as a row has room for ' \
                'and no wider than leaves four places side by side; with that off they have the size you give, and are drawn smaller only where the rows do not fit the height.'],
               ['Your doll', [f.('battle-doll'), f.('battle-doll-size'), f.('battle-doll-fill'), f.('battle-doll-status'), f.('battle-doll-debuffs'), f.('battle-doll-buffs'), f.('battle-doll-times'), f.('battle-doll-hurt-only'), f.('battle-doll-hits'), f.('battle-doll-ring'), f.('battle-doll-actions')],
                'Your injury doll at one side, from the heading down, with your statuses in a row over it (or, with that off, ahead of your debuffs), your debuffs in a column at its left and your buffs at its right, all sized with it. The creatures face it. ' \
                'It is drawn smaller than its size where BATTLE is too low or too narrow for it, and in a part too low for all of it the lines of what you did go first, then your bars, then the statuses and debuffs, then the buffs: ' \
                'make BATTLE taller for a larger doll and all the rest. A click on a wound tends it, or cures it for an Empath, as on DOLL, and a wound that bleeds or is bandaged is marked as there. ' \
                'The damage you take rises over it as a red number, twice the size of a creature\'s and up twice as long: it is what your health fell by, whatever took it. ' \
                'Under its feet your roundtime is a ring on the ground: red, lit for what is left of it, with your cast roundtime a blue ring inside it and the seconds left under its ends. ' \
                'Between the feet and your bars is a line for each of the last things you did, the newest first: an attack as what it rolled, its target and all the damage it did ' \
                '(AS - warg - 118, and CS, UAF and SMR likewise), Heal and whom for a wound cured, taken over or bandaged, Buff and whom for a spell of defense or offense cast at a player or at yourself, ' \
                'and for anything else that gave you roundtime an hourglass with its seconds, red, or blue for a spell. Point at a line for what the game said. ' \
                'LODE reads them from the game\'s own lines while they show and sends nothing. The lines keep their room under the doll, so it is drawn smaller in a part with no room to spare: fewer lines, or None, give it back. ' \
                "The pictures are drawn facing right, so the doll is at the right unless you move it. With the doll at the left, or the creatures facing left, LODE draws each picture again the other way round, " \
                "once, into data/lode/#{BattleArt::LEFT} (as large again as the pictures: the choice says how large before you make it, and the menu asks). That folder can be deleted while nothing faces left."],
               ['Your bars', [f.('battle-bars'), f.('battle-bars-place'), *BATTLE_BAR_SHOWS.values.map { |key, _| f.(key) }, f.(BATTLE_BAR_RT[0]), f.('battle-bars-size')],
                'What is ticked in BARS does not count here. Along the bottom they are drawn smaller than their size where the creatures would have too little room: make BATTLE taller for larger ones. ' \
                'Under your doll they are plain bars with the numbers inside, and the size does not count.'],
               ['The map behind the creatures', [f.('battle-map'), f.('battle-map-opacity'), f.('battle-map-clicks'), f.('battle-map-plates')],
                "The map of where you are, under the creatures' side of BATTLE and nowhere else of it: it fills that side whatever its size, with your room in the middle, " \
                'and the creatures, their bars and every word are drawn over it. It is the MAP part\'s own map (its zoom, FOLLOW and menu are shared), and MAP need not show. ' \
                'The strip along its top has MENU, FOLLOW, where clicks go, how strong it is drawn and the zoom. With clicks on the creatures it is a picture only; ' \
                'with clicks on the map, a click walks you to that room and a hover says the way out, as on MAP, and the creatures take none (Ctrl+wheel zooms). ' \
                'With clicks on the map you can drag it too, and Shift with the arrow keys moves it either way; Shift+Home or your next room puts it back on you. Not drawn while BATTLE is in a panel of your own.']],
        creature_art: true,
        note: "To show the part: CUSTOMIZE LAYOUT, HIDDEN, Battle. It takes its place from the foot of the story, which has it back when you hide it. Click a creature to target it.\n" \
              "The damage numbers come from Lich's combat tracking, which the part turns on.\n" \
              "Your group and the others: the game does not tell anyone's health but yours, so it shows for your own characters, each in LODE on this computer.\n#{restyle}" },
      { name: 'Players', about: 'The other people in the room.', fields: [f.('players-head'), f.('player-icons', 'Icon size (pixels)'), f.('players-fill'), f.('players-bottom')],
        note: "#{restyle}\nSpell preps the spam filter learned by itself: *lode filter preps lists them, *lode filter preps clear 3 (or all) shows them again." },
      { name: 'Hazards', about: 'Clouds, webs, voids and the like in the room.',
        fields: [f.('story-hazards', 'Show them behind the story, bottom right'), f.('story-hazard-names', 'Their names on the pictures there'),
                 f.('story-hazard-size', 'Picture size there (pixels)'),
                 f.('story-hazard-strength', 'How solid the pictures there are (1 to 100 percent; lower is fainter and easier to read over)')], note: restyle },
      { name: 'Treasure', about: 'What is on the ground around you.', fields: [f.('treasure-names', 'Names')], note: restyle },
      { name: 'Gemstones', about: 'Your gemstone searches this week, from killtracker.', fields: [f.('gem-icons', 'Icon size (pixels)')], note: restyle },
      { name: 'Buffs and debuffs', about: 'Your spells and effects, with the time each has left.',
        fields: [f.('effect-icons', 'Icon size (pixels)'), f.('buffs-fill', 'Buffs fill order'), f.('debuffs-fill', 'Debuffs fill order'),
                 f.('buffs-bottom', 'Buffs start from the bottom and fill upward'), f.('debuffs-bottom', 'Debuffs start from the bottom and fill upward')],
        note: restyle },
      timer_settings_section(f),
      { name: 'Roundtime', about: 'How long until you can act again.', fields: [f.('rt-style'), f.('rt-layout'), f.('rt-cast')] },
      { name: 'AS/CS/DS/TD', about: 'Your attack and defense numbers for the stance you are in.',
        fields: [f.('combat-show'), f.('combat-order'), *COMBAT_SWITCHES.keys.map { |k| f.(k) }], note: restyle },
      { name: 'Communication', about: 'Speech, whispers, thoughts and announcements.',
        fields: [f.('messaging'), f.('familiar-speech'), f.('feed-pictures', 'Pictures before each line (off: select, copy, find and links instead)')],
        more: [['Channels shown in THOUGHTS', ESP_KEYS.values.map { |key| f.(key) },
                'A channel can have a module of its own too: right-click THOUGHTS, or CUSTOMIZE LAYOUT, then HIDDEN. While that shows, THOUGHTS leaves the channel to it. ' \
                'With the pictures off, a change here is for the lines that come from then on.'],
               ['Sound alerts', (ALERT_KINDS.keys - %w[ready calendar apart]).flat_map { |k| [f.("alert-#{k}"), f.("alert-#{k}-sound")] }]],
        note: "Formatting shortens recognized death, login and logout notices and marks announcements.\n" \
              "\"Arlen just bit the dust!\" becomes \"Arlen #{LodeMessaging::DEATH_MARKER} Wehnimer's Landing\". " \
              "\"Arlen joins the adventure.\" becomes \"Arlen On\" and \"Arlen has disconnected.\" becomes \"Arlen Off\".\n" \
              "Announcements start with #{LodeMessaging::ANNOUNCEMENT_MARKER}.\n\n" \
              "Familiar speech goes to Speech or to your custom familiar windows if you have them. For example, a familiar saying \"Hello!\" in the story " \
              "also appears in that feed. Those two options take effect the next time LODE starts.\n\n" \
              'The list has the sounds your computer comes with; Browse... takes a file of your own' \
              "#{' (.wav or .mp3)' if OS_KIND == :windows}. " \
              'Whispers to the group or aloud, and focused thoughts you send, play nothing. ' + restyle },
      { name: 'Map', about: 'The map of the area you are in.', fields: [f.('map-command'), f.('regional-maps'), f.('map-track'), f.('alert-apart'), f.('alert-apart-sound')], map_pack: true,
        note: "TRACK and GROUP over the map are this choice too. It is one for all your characters on this computer: each needs LODE running.\n" \
              "With GROUP on, who is left behind outside a town pauses its scripts (healing ones go on), walks to the leader's room and joins again; then they go on. " \
              "The leader gets the warning and the sound, sends GROUP OPEN so that the other can join, and is otherwise left alone. LEAVE and DISBAND end it: LEAVE first to go off alone. Who parts in town may have errands there: it goes back " \
              "once both have stood still for 30 seconds and it is not a long way. Bring my group to its leader now, in the map's menu, calls it at once." },
      calendar_settings_section(f),
      { name: 'Bigshot', about: 'Your saved bigshot profiles: click one to hunt with it. HUNT, STOP and SETUP are in the part.',
        fields: [f.('bigshot-restart'), f.('bigshot-start')],
        note: "Profiles are made and changed in bigshot's own setup window (SETUP in the part): Save Current Settings as... " \
              'saves one. While that window is open, close it before picking a profile, as it saves its own settings when it closes.' },
      { name: 'Inventory', about: 'The containers you wear and hold, and what is in them.',
        fields: [f.('item-drag'), f.('inventory-hands')],
        note: "Type *lode inventory to search everything you wear, hold and carry, or *lode inventory and a word (*lode inventory sapphire). " \
              "Pick an item there to see what LOOK, ANALYZE and RECALL say about it, or to move it. FIND in the part opens it too, " \
              "and so does the find items quick link.\n" \
              "To show the part: CUSTOMIZE LAYOUT, HIDDEN, Inventory. Click a container to list what is in it.\n" \
              "How many items you carry is at its top right. A + after it means a locked container may hold more: click it once " \
              "(INVENTORY QUANTITY) and the game's own count is kept from then on.\n" \
              "With dragging on, drag an item onto another container (or onto anything inside it), or onto an empty hand while your hands are listed. " \
              "The item goes through a free hand, so one hand must be empty.\n" \
              'Nothing is ever dropped: let go anywhere else and no command is sent, and if the container is closed, full or ' \
              'refuses the item, it stays in your hand.' },
      { name: 'Hotbars', about: 'Buttons for fighting, for what you know how to do, and for every spell you know.',
        fields: [f.('hot-stance-1'), f.('hot-stance-2'), f.('hot-ready-flash'), f.('alert-ready'), f.('alert-ready-sound')],
        more: [['Fill order', [f.('hotbar-fill', 'Hotbar'), f.('hotmagic-fill', 'Magic hotbar'), f.('hotfav-fill', 'Favorites hotbar'),
                               f.('hotmagic2-fill', 'Magic hotbar: second circle'), f.('hotmagic3-fill', 'Magic hotbar: third circle')]]],
        note: "Show them first: CUSTOMIZE LAYOUT, HIDDEN, then Hotbar, Magic hotbar and Favorites hotbar.\n" \
              "Right-click a button to customize it: its name, its icon, and what it does (a command, a ;script or a macro), to move it, or to remove it. " \
              "Add a button... there makes a new one of your own. " \
              "Add to favorites puts it on the Favorites hotbar, a part of its own with favorites from both bars, in the order you move them to: " \
              "place it anywhere in CUSTOMIZE LAYOUT. While it is hidden, each favorite is back on its own bar. " \
              "Set a key... gives a button a key (F5, Alt+Q, Num7...), shown on the button. It presses the button while this window has the keyboard, and comes before a macro on the same key.\n" \
              "Right-click beside the buttons for text or art, full color or grayscale, and to bring removed ones back.\n" \
              "SKIN and LOOT are for the dead creature you targeted last, or the first dead one here when you targeted none of them.\n" \
              "Under them: hide, ambush and waylay, and every maneuver, weapon technique, shield and armor specialization, feat and warcry Lich says you know " \
              "(;infomon sync if some are missing). Passive ones have nothing to press and are left out. " \
              "A click on a heading folds it.\n" \
              "A spell button sends INCANT and its number, so an attack (Heal, 1101, too) goes at your target. Gold: it is on you, with the time left. " \
              'Dark, with an orange time: on cooldown. Dim: not enough mana.' },
      { name: 'Disarms', about: 'The rooms you were disarmed or lost an item in, newest first, with a way back to each.',
        fields: [f.('disarm-box'), f.('item-log')],
        note: 'Disarms, itch curse drops, thefts, and anything else the game says RECOVER ITEM can bring back. Type *lode disarms to open the box at any time, or tick last disarm under Quick links for a link to it. ' \
              "The last #{DISARM_MAX} are kept. Go walks you with go2; nothing else is sent to the game.\n" \
              "*lode gone (or *lode gone and a word, *lode gone wand) lists the last #{GONE_MAX} items that left you: sold, dropped, given, put in a locker or a bin. " \
              'Each has the room, and what the game said when LODE saw it. An item you get back goes off the list. Ammunition, coins, and food and herbs you use up are left out.' },
      { name: 'Quick links', about: 'The row of links to common commands. Tick the ones to show.',
        fields: QUICK_LINKS.map { |key, label, *| f.("quick-#{key}", label) },
        note: 'Links of your own: right-click the quick links in the window, then Add your own link... The same menu removes one.' },
      { name: 'Screen reader', about: 'Reading the game aloud (READ in the toolbar).',
        fields: [f.('reader', 'Read new game text aloud'), f.('reader-to'), f.('reader-voice')],
        more: [['What is read', %w[reader-story reader-others reader-moves reader-lich reader-speech reader-thoughts reader-announcements
                                   reader-windows].map { |k| f.(k) }],
               ['Voice', [f.('reader-rate'), f.('reader-volume')]]] }
    ]
  end

  # Every field the sections show, in order.
  def self.settings_section_fields(sections)
    sections.flat_map { |s| s[:fields] + Array(s[:more]).flat_map { |m| m[1] } }
  end

  # An option's value as SETTINGS shows it: each as the rest of the suite
  # reads it, so a box shows what is in effect.
  def self.settings_value(key)
    return special_setting_value(key) if special_setting?(key)

    case key
    when 'saga-import-now', 'window-lock-own' then false
    when 'links', 'story-buffer', 'url-links', 'local-echo', 'sounds', 'wheel-scroll', /\Aquick-/ then advanced_value(key)
    when 'macro-set' then macro_set_name
    when 'window-width', 'window-height' then window_lock_value(key)
    when 'rt-cast' then settings['rt-cast'].to_s != 'false'
    when 'combat-show' then combat_show
    when 'combat-order' then combat_order
    when *COMBAT_SWITCHES.keys then combat_switch?(key)
    when *FILL_PARTS.keys.map { |id| "#{id}-fill" } then fill_setting(key.delete_suffix('-fill'), settings[key])
    when *L6_OPTION_KEYS then l6_option_on?(key)
    when /\Acal-show-(\w+)\z/ then cal_on?(Regexp.last_match(1))
    else settings[key]
    end
  end

  # A value as its field takes it, or :none for a choice that is not among
  # its options.
  def self.settings_typed(f, v)
    case f[:type]
    when :checkbox then v ? true : false
    when :number_input
      on_step(v, f[:min], f[:max], f[:step] || 1)
    when :select then f[:options].any? { |o| o[:value] == v.to_s } ? v.to_s : :none
    else v.to_s.strip
    end
  end

  # SETTINGS' Okay: each value as its field takes it. A choice that is not
  # among its options, a colour that is not #rrggbb, or a box the page did
  # not send keeps what it was. So does a box that still shows what it
  # showed when SETTINGS opened (+opened+): what changed meanwhile by a
  # command, a menu or the game is not put back.
  # @return [Array<String>] the settings changed
  def self.settings_save(values, fields, opened = {})
    by_key = fields.to_h { |f| [f[:key], f] }
    changed = []
    values.each do |k, v|
      k = k.to_s
      f = by_key[k]
      next if f.nil? || v.nil? || k == 'saga-import-now' || k == 'window-lock-own'

      v = settings_typed(f, v)
      next if v == :none
      next if k == 'background' && !hex_rgb(v)
      next if opened.key?(k) && v == settings_typed(f, opened[k])
      next if v == settings_value(k)
      next changed << k if special_setting?(k) && special_setting_save(k, v)
      next if special_setting?(k)

      settings[k] = v
      changed << k
    end
    changed.concat(window_lock_own) if values.any? { |k, v| k.to_s == 'window-lock-own' && v }
    # The saved window size would win over the new scale next time (as --scale does it).
    @scale_changed = true if changed.include?('scale')
    if changed.include?('scale') && settings['window'].is_a?(Hash)
      at = settings['window']['position']
      settings['window'] = at ? { 'position' => at } : nil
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
    v = d.slice(:kind, :rev, :ed, :tkey, :tab, :sel, :target, :note, :error, :focus_ed, :naming, :sort, :stab, :skey, :pn, :into).merge(title: DIALOG_TITLES[d[:kind]], palette: palette_style)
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
    when 'inventory'
      v[:inv] = inv_find_view(dr)
    when 'repeated'
      v[:seen] = loot_seen_view
      if d[:line] # the line picked keeps its mark wherever it is now; gone from the list, nothing is picked
        at = v[:seen][:rows].index { |line, _| line == d[:line] }
        d[:line] = nil unless at
        v.merge!(sel: d[:sel] = at, line: d[:line])
      end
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
               status: STATUS_WINDOWS.include?(id) ? { px: status_window_px(id, dr['styles']), global: status_mode(settings['icons']) || 'icons', ink: status_ink(settings['icon-color']) || 'full' } : nil)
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
      v.merge!(sections: dr['sections'], values: dr['values'], order: settings_order)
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

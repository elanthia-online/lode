# Saved settings, options, help and the setup window.

module Lode
  def self.settings
    @settings ||= begin
      s = (@early ? @early[:saved] : CharSettings[:settings] || ubersuite_settings).dup
      # 1.28.0's defaults, once over what was saved: extra large effects,
      # large creatures and players, the lich outline doll (a custom doll or
      # the drawn figure stays).
      if s['defaults-rev'].to_i < 2
        s.merge!('effect-icons' => 'xlarge', 'creature-icons' => 'large', 'player-icons' => 'large')
        s['doll'] = 'outline' unless %w[custom figure].include?(s['doll'].to_s)
        s['defaults-rev'] = 2
      end
      # 1.39.0: statuses as icons, emoji or text only; the neon icons; sizes
      # in pixels, 36 for buffs and debuffs, 24 for creatures and players.
      if s['defaults-rev'].to_i < 3
        s['icons'] = status_mode(s['icons']) || 'icons'
        s.merge!('effect-icons' => 36, 'creature-icons' => 24, 'player-icons' => 24)
        s['defaults-rev'] = 3
      end
      # 1.48.1: read aloud starts on auto (1.47.0's screen reader only was
      # silent with none running); a choice made after this stays.
      if s['defaults-rev'].to_i < 4
        s['reader-to'] = 'auto' if s['reader-to'].nil? || s['reader-to'] == 'screen'
        s['defaults-rev'] = 4
      end
      # 1.49.0: the doll matches the character (a doll of your own, the robed
      # lich or the drawn figure, each picked on purpose, stays).
      if s['defaults-rev'].to_i < 5
        s['doll'] = 'auto' unless %w[custom figure robed].include?(s['doll'].to_s)
        s['defaults-rev'] = 5
      end
      # 1.1.0: a doll for every race; the silhouettes and the lich outline make way for it.
      if s['defaults-rev'].to_i < 6
        s['doll'] = 'auto' unless %w[custom figure robed].include?(s['doll'].to_s)
        s['defaults-rev'] = 6
      end
      # 1.2.0: shadow essence shows among the buffs; until now its switch did nothing, and was off.
      if s['defaults-rev'].to_i < 7
        s['display-shadow-essence'] = true
        s['defaults-rev'] = 7
      end
      # 1.45.0: the old designs L1 to L5 are gone; Custom 1 takes their place.
      s['design'] = 'l6' if %w[l1 l2 l3 l4 l5].include?(s['design'].to_s)
      s['icons'] = status_mode(s['icons']) || 'icons' # emoji and line art are gone
      s['icon-color'] = status_ink(s['icon-color']) || 'full' # and one color by use
      %w[icon-art hot-tint hot-magic-tint].each { |k| s.delete(k) } # one set of pictures, one color switch
      s.delete('layout')
      s['familiar-speech'] = s['messaging'] != false if s['familiar-speech'].nil?
      s['battle-dead'] = battle_dead_read(s['battle-dead'])
      DEFAULT_SETTINGS.each { |k, v| s[k] = v if s[k].nil? }
      split_bar_groups(s)
      # 100% became Fira Code at 12 in v1.15.0 (older sizes were for smaller text).
      s['font-scale'] = 1.0 unless s['text-base'] == 'fira-12'
      s['text-base'] = 'fira-12'
      s
    end
  end

  # Before the login there is no name to save under (session/early).
  def self.save_settings
    CharSettings[:settings] = split_bar_groups(settings).dup unless @early
  end

  def self.debug(text) = (echo(text) if settings['display-debug'])

  # Applies --name=value flags the way uberbar_eo does.
  def self.apply_flags(args)
    args.each do |arg|
      name, value = arg.sub(/\A--/, '').split('=', 2)
      case name
      when /\Adisplay-/
        raise "unknown option --#{name}" unless DEFAULT_SETTINGS.key?(name)

        new_value = BOOLEAN[value.to_s.downcase]
        new_value = true if value.nil?
        raise "--#{name} takes on or off" if new_value.nil?

        keys = BAR_GROUPS.fetch(name, [name])
        msg "#{name} changing from #{keys.any? { |k| settings[k] }} to #{new_value}"
        keys.each { |k| settings[k] = new_value }
      when 'silent-check-interval'
        msg "#{name} changing from #{settings[name]} to #{value.to_i}"
        settings[name] = [value.to_i, 10].max
      when 'scale'
        v = value.to_f
        raise '--scale takes a number from 0.5 to 4' unless v.between?(0.5, 4)

        msg "scale changing from #{settings['scale']} to #{v} (the window opens at that size again)"
        settings['scale'] = v
        @scale_changed = true
        at = settings['window'].is_a?(Hash) ? settings['window']['position'] : nil
        settings['window'] = at ? { 'position' => at } : nil
      when 'background'
        color = value.to_s.start_with?('#') ? value.to_s : "##{value}"
        raise '--background takes a color like #1b212d' unless hex_rgb(color)

        settings['background'] = color.downcase
        msg "background is now #{settings['background']}"
      when 'auto-resize'
        settings['auto-resize'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "auto-resize is now #{settings['auto-resize']}"
      when 'import-saga'
        saga_import_message(value)
      when 'font-scale'
        v = value.to_f
        raise '--font-scale takes 0.75 to 3' unless v.between?(*FONT_RANGE)

        settings['font-scale'] = ((v * 20).round / 20.0).round(2)
        msg "text size is now #{(settings['font-scale'] * 100).round}%"
      when 'onslaught'
        settings['onslaught'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "asking the game about the Gem Onslaught is now #{settings['onslaught'] ? 'on' : 'off'} (restart the suite to apply)"
      when 'messaging'
        settings['messaging'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "the death, arrival and channel markers are now #{settings['messaging'] ? 'on' : 'off'} (restart the suite to apply)"
      when 'creature-names'
        raise '--creature-names takes full or noun' unless %w[full noun].include?(value.to_s.downcase)

        settings['creature-names'] = value.to_s.downcase
        msg "creature names are now #{settings['creature-names']}"
      when 'treasure-names'
        raise '--treasure-names takes full or noun' unless %w[full noun].include?(value.to_s.downcase)

        settings['treasure-names'] = value.to_s.downcase
        msg "treasure names are now #{settings['treasure-names']}"
      when 'part-titles'
        settings['part-titles'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "the parts #{settings['part-titles'] ? 'show' : 'no longer show'} their titles"
      when 'part-dividers'
        settings['part-dividers'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "the parts #{settings['part-dividers'] ? 'show' : 'no longer show'} their divider lines"
      when 'part-outlines'
        settings['part-outlines'] = BOOLEAN.fetch(value.to_s.downcase, false)
        msg "the parts #{settings['part-outlines'] ? 'now have' : 'no longer have'} an outline"
      when 'story-split'
        settings['story-split'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "scrolling the story back #{settings['story-split'] ? 'now splits it, the live lines below' : 'no longer splits it'}"
      when 'feed-pictures'
        settings['feed-pictures'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg(settings['feed-pictures'] ? 'speech, thoughts and announcements now show their pictures (drawn: the wheel scrolls them)' \
                                     : 'speech, thoughts and announcements are scrolling windows again (select, copy, find, links)')
      when 'story-native'
        settings['story-native'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg(if !story_component? then "this version of Lich has no scrolling WebUI story window; the story stays drawn"
            elsif settings['story-native'] then 'the story is now a scrolling window: select, copy, find (Ctrl+F), click links'
            else 'the story is now drawn as before'
            end)
      when 'links'
        settings['links'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "story links are now #{settings['links'] ? 'on' : 'off (linked text shows as plain text)'}; Alt+L switches them while it runs"
      when 'triggers'
        settings['triggers-on'] = BOOLEAN.fetch(value.to_s.downcase, true)
        n = trigger_rules.size
        msg "triggers are now #{settings['triggers-on'] ? 'on' : 'off'} (#{n} set; ;lode setup, Story tab, to change them)"
      when 'macros'
        settings['macros-on'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "macros are now #{settings['macros-on'] ? 'on' : 'off'} (set #{macro_set_name}; ;lode setup, Macros tab, to change them)"
      when 'macro-set'
        sets = macro_sets
        want = value.to_s.strip
        i = want =~ /\A\d+\z/ ? want.to_i : sets.index { |n, _| n.casecmp?(want) }
        raise "no macro set #{want.inspect} (#{sets.map(&:first).join(', ')})" unless i && sets[i]

        settings['macro-set'] = sets[i][0]
        msg "the macro set in use is now #{sets[i][0]}"
      when 'story-prompt'
        settings['story-prompt'] = BOOLEAN.fetch(value.to_s.downcase, false)
        msg "the story #{settings['story-prompt'] ? 'now shows' : 'no longer shows'} the game's > prompt"
      when 'story-hazards'
        want = value.to_s.downcase
        raise "--story-hazards takes #{HAZARD_CORNER_MODES.keys.join(', ')}" unless HAZARD_CORNER_MODES.key?(want)

        settings['story-hazards'] = want
        msg "the room's hazards behind the story: #{HAZARD_CORNER_MODES[want].downcase.sub('hazards', 'HAZARDS')}"
      when 'story-hazard-names'
        settings['story-hazard-names'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "the hazard pictures in the story #{settings['story-hazard-names'] ? 'now have' : 'no longer have'} their names"
      when 'story-hazard-size', 'story-hazard-strength'
        size = name == 'story-hazard-size'
        range = size ? HAZARD_CORNER_SIZE : HAZARD_CORNER_STRENGTH
        want = value.to_s[/\A\s*(\d+)\s*(?:px|%)?\s*\z/, 1]&.to_i
        raise "--#{name} takes #{size ? 'pixels' : 'a percent'}, #{range.join(' to ')}" unless want&.between?(*range)

        settings[name] = want
        msg "the hazard pictures in the story are now #{want}#{size ? ' pixels' : '% strong'}"
      when 'death-lines'
        settings['death-lines'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "the spam filter #{settings['death-lines'] ? 'now says' : 'no longer says'} NOUN DIES for a death it hides"
      when 'story-times'
        settings['story-times'] = BOOLEAN.fetch(value.to_s.downcase, false)
        msg "the story #{settings['story-times'] ? 'now shows' : 'no longer shows'} the time of each line (the story window only)"
      when 'icons'
        want = value.to_s.downcase
        mode = status_mode(want)
        raise '--icons takes text or art' unless mode

        status_mode_all(mode)
        msg "every window now shows its statuses as #{STATUS_MODE_NAMES[mode]}"
      when 'icon-color'
        ink = status_ink(value.to_s.downcase)
        raise '--icon-color takes full or grayscale' unless ink

        status_ink_all(ink)
        msg "every window now shows its statuses in #{STATUS_INK_NAMES[ink]}"
      when 'effect-icons', 'creature-icons', 'player-icons', 'gem-icons'
        px = icon_px(value.to_s.downcase)
        raise "--#{name} takes a size in pixels, #{ICON_PX_RANGE.join(' to ')}" unless px

        settings[name] = px
        msg "the usual #{{ 'effect' => 'buff and debuff', 'creature' => 'creature', 'player' => 'player', 'gem' => 'gemstone' }[name.split('-').first]} icon size is now #{px} px"
      when 'doll'
        raise "--doll takes #{DOLL_CHOICES.join(', ')}" unless DOLL_CHOICES.include?(value.to_s.downcase)

        settings['doll'] = value.to_s.downcase
        msg "the doll is now #{DOLL_NAMES[settings['doll']]}#{ART_MISSING unless doll_available?(settings['doll'], art_on_disk)}"
      when 'doll-file'
        want = value.to_s.strip.delete('"')
        raise '--doll-file takes a .png (it is served under that name)' \
          unless want.empty? || File.extname(want).casecmp('.png').zero?
        raise "there is no file #{want}" unless want.empty? || File.file?(want)

        settings['doll-file'] = want
        reload_custom_doll
        msg(want.empty? ? "your own doll image is back to scripts/#{DOLL_FILE}" : "your own doll image is #{want}")
      when 'design'
        want = value.to_s.downcase.delete(' ')
        want = 'l6' if want == 'custom1'
        named = layout_list.find { |k, n| k == want || n.downcase.delete(' ') == want }
        want = named[0] if named
        unless (['l6'] + BOARD_KEYS).include?(want) || named
          raise "--design takes custom1, a layout of your own by name, or #{BOARD_KEYS.join(', ')}"
        end

        settings['design'] = want
        msg "design is now #{layout_name(want)}"
      when 'on-top'
        settings['on-top'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "on-top is now #{settings['on-top']}"
      when 'rt-style'
        want = value.to_s.downcase
        raise "--rt-style takes #{RT_STYLES.join(', ')}" unless RT_STYLES.include?(want)

        settings['rt-style'] = want
        msg "ROUNDTIME is now drawn as #{RT_STYLE_NAMES[want].sub(/ \(.*/, '').downcase}"
      when 'rt-layout'
        want = value.to_s.downcase
        raise "--rt-layout takes #{RT_LAYOUTS.join(', ')}" unless RT_LAYOUTS.include?(want)

        settings['rt-layout'] = want
        msg "ROUNDTIME's gauges: #{RT_LAYOUT_NAMES[want].downcase}"
      when 'rt-cast'
        settings['rt-cast'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg(settings['rt-cast'] ? 'ROUNDTIME shows cast roundtime too' : 'ROUNDTIME shows roundtime only')
      when 'combat-show'
        want = value.to_s.downcase
        raise "--combat-show takes #{COMBAT_SHOWS.join(', ')}" unless COMBAT_SHOWS.include?(want)

        settings['combat-show'] = want
        msg "AS/CS/DS/TD shows: #{COMBAT_SHOW_NAMES[want].downcase}"
      when *COMBAT_SWITCHES.keys
        settings[name] = BOOLEAN.fetch(value.to_s.downcase, COMBAT_USUAL[name] == true)
        msg "AS/CS/DS/TD: #{COMBAT_SWITCHES[name]} #{settings[name] ? 'on' : 'off'}"
      when 'combat-order'
        want = value.to_s.downcase
        raise "--combat-order takes #{COMBAT_ORDERS.join(', ')}" unless COMBAT_ORDERS.include?(want)

        settings['combat-order'] = want
        msg "AS/CS/DS/TD: #{COMBAT_ORDER_NAMES[want].downcase}"
      when *FILL_PARTS.keys.map { |id| "#{id}-fill" }
        id = name.delete_suffix('-fill')
        want = value.to_s.downcase
        raise "--#{name} takes #{fill_choices(id).join(', ')}" unless fill_choices(id).include?(want)

        settings[name] = want
        msg "#{L6_NAMES[id] || id}: #{FILL_MENU[want].downcase}"
      when *BOTTOM_PARTS.map { |id| "#{id}-bottom" }
        id = name.delete_suffix('-bottom')
        settings[name] = BOOLEAN.fetch(value.to_s.downcase, true)
        list_tops[id] = 0
        msg "#{L6_NAMES[id] || id} #{settings[name] ? 'starts from the bottom and fills upward' : 'starts from the top'}"
      when *HEAD_PARTS.values
        settings[name] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "#{L6_NAMES[HEAD_PARTS.key(name)]} #{settings[name] ? 'shows' : 'no longer shows'} its heading"
      when *ESP_KEYS.values
        settings[name] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg esp_said(ESP_KEYS.key(name), settings[name])
      when 'inventory-hands'
        settings[name] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg "INVENTORY #{settings[name] ? 'lists' : 'no longer lists'} your hands"
      when 'target-row'
        settings['target-row'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg(settings['target-row'] ? "your target is on a row of its own at the #{settings['creatures-bottom'] == true ? 'bottom' : 'top'} of CREATURES" : 'your target is listed with the rest')
      when 'regional-maps'
        settings['regional-maps'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg(settings['regional-maps'] ? 'the map now shows the redrawn maps, where you have them (SETTINGS, Map downloads them)' : 'the map now shows the usual maps')
      when 'map-track'
        raise "--map-track is #{TRACK_MODES.keys.join(', ')}" unless TRACK_MODES.key?(value.to_s.downcase)

        track_set(value.to_s.downcase)
        msg("your characters on this computer: #{TRACK_MODES[track_mode]}")
      when 'map-command'
        settings['map-command'] = BOOLEAN.fetch(value.to_s.downcase, true)
        msg(settings['map-command'] ? ';map now opens the suite\'s map while the suite is open' : ";map now starts ;map's own window again")
      else
        raise "unknown option --#{name}"
      end
    end
    save_settings
  end

  def self.help
    msg "Version #{VERSION}. The UberBar and the Saga e-panels in one WebUI window."
    respond ''
    respond '  ;lode                        open the suite'
    respond '  ;lode help                   this list'
    respond '  ;lode list                   show the saved settings'
    respond '  ;lode frontend install|remove add LODE to the launcher\'s Frontends tab, or take it off'
    respond '  ;lode setup                  change the settings in a window (setup macros, story or text: at that tab)'
    respond ''
    DISPLAY_HELP.each { |k, v| respond format('  --%-24s on|off  %s', k, v) }
    respond '  --rt-style=dial|blocks|hourglass     ROUNDTIME\'s look: a dial (as Saga), blocks (as Wrayth) or an hourglass (dial)'
    respond '  --rt-layout=auto|across|down         ROUNDTIME\'s two gauges: fit the part, side by side, or one above the other (auto)'
    respond '  --rt-cast=on|off                     ROUNDTIME shows cast roundtime as well as roundtime (on)'
    respond '  --silent-check-interval=<seconds>    time between quiet EXP / RESOURCE checks'
    respond '  --scale=<0.5-4>                      the size it first opens at; 1 is the layout\'s own size'
    respond '  --on-top=on|off                      keep the window above other windows'
    respond '  --auto-resize=on|off                 scale it to fit the window as you resize it'
    respond '  --design=custom1|<name>|<board>      the layout (or the button by BG): custom1 is your own, a name one'
    respond '                                       of yours (Layouts... in that list saves more),'
    respond "                                       a board fills a screen: #{BOARD_KEYS.join(', ')}"
    respond '  --icons=text|art                     statuses in every window as text only or art'
    respond '  --icon-color=full|grayscale          pictures in full color or grayscale'
    respond '  --effect-icons=<2-72>                buff and debuff icon size in pixels (a window can have its own)'
    respond '  --combat-show=both|average|current   AS/CS/DS/TD: averages from combat rolls, COMBAT\'s current, or both (both)'
    respond '  --combat-order=together|grouped      AS/CS/DS/TD with both: each stat\'s two together, or all averages then all current'
    respond '  --combat-head=on|off                 AS/CS/DS/TD: REFRESH and how old the reading is (on)'
    respond '  --combat-stance=on|off               AS/CS/DS/TD: the stance line over the numbers (on)'
    respond '  --combat-short=on|off                AS/CS/DS/TD: shorthand names always, and more stats in a row (off)'
    respond '  --combat-lines=on|off                AS/CS/DS/TD: a line between each stat (off)'
    respond '  --creature-icons=<2-72>              creature status icon size in pixels'
    respond '  --player-icons=<2-72>                player icon size in pixels'
    respond '  --gem-icons=<2-72>                   GEMSTONES icon size in pixels'
    respond '  --doll=auto|male|female|outline|robed|custom|figure'
    respond '                                       which paper doll; auto (the default) matches the race and gender of your character'
    respond '  --creatures-fill=across|down         a part filled left to right or top to bottom; also players-fill,'
    respond '                                       buffs-fill, debuffs-fill, hotbar-fill, hotmagic-fill, hotfav-fill,'
    respond '                                       and timers-fill (auto, across or down; auto: columns down, tiles across)'
    respond '  --creatures-bottom=on|off            start from the bottom and fill upward; also players-bottom,'
    respond '                                       buffs-bottom, debuffs-bottom (off)'
    respond '  --creatures-head=on|off              CREATURES\' heading: its title, NAME / NOUN and the counts (on)'
    respond '  --players-head=on|off                PLAYERS\' heading: its title and how many (on)'
    respond '  --inventory-hands=on|off             INVENTORY: the RIGHT and LEFT rows at its top (on)'
    respond "  --thoughts-<channel>=on|off          THOUGHTS: #{ESP_CHANNELS.values.map(&:first).join(', ')} (on)"
    respond '  --target-row=on|off                  your target on a row of its own in CREATURES, at the top (at the bottom with --creatures-bottom) (on)'
    respond '  --doll-file=<path>                   your own doll image (empty: scripts/customuberbarwebuidoll.png)'
    respond '  --creature-names=full|noun           full creature names or nouns only (or click NAME/NOUN)'
    respond '  --treasure-names=full|noun           full treasure names or nouns only (or click NAME/NOUN by TREASURE)'
    respond '  --part-titles=on|off                 each part\'s title (CREATURES, TREASURE...)'
    respond '  --part-dividers=on|off               the parts\' thin grey divider lines'
    respond '  --part-outlines=on|off               an outline around each part'
    respond '  --onslaught=on|off                   ask the game about the Gem Onslaught, for the calendar'
    respond '  --messaging=on|off                   death, arrival and channel markers in the story, familiar speech in Speech'
    respond '  --story-split=on|off                 scrolling the story back splits it, the live lines below'
    respond '  --story-native=on|off                the story as a scrolling window, when this Lich has one (selection, find, links)'
    respond '  --feed-pictures=on|off               speech, thoughts and announcements drawn with their pictures'
    respond '  --story-times=on|off                 the time of each line in the story window'
    respond '  --death-lines=on|off                 NOUN DIES for each death the spam filter hides'
    respond "  --story-hazards=auto|both|off        the room's hazards behind the story's corner: while no module shows them, always, never"
    respond '  --story-hazard-size=60-400, --story-hazard-strength=1-100   their pixels, and how solid (percent)'
    respond '  --story-hazard-names=on|off          each one\'s name on its picture there'
    respond '  --story-prompt=on|off                the game\'s > prompt (R> in roundtime) in the story, as Saga shows it'
    respond '  --links=on|off                       story links: click to send, an object for its verbs (or Alt+L while it runs)'
    respond '  --triggers=on|off                    run the triggers (TRIGGERS in the toolbar sets them)'
    respond '  --macros=on|off                      the macro keys (MACROS in the toolbar; F-keys, numpad, sets)'
    respond '  --macro-set=<name or number>         the macro set in use (or Alt+0 to Alt+9, or the keyboard button)'
    respond '  --map-command=on|off                 ;map opens the suite\'s map (on) or ;map\'s own window (off); ;map help lists the rest'
    respond '  --map-track=off|track|group          your characters on this computer on the map; group keeps your group together'
    respond '  --regional-maps=on|off               the redrawn maps (on) or the usual ones (off); SETTINGS, Map downloads them'
    respond '  --font-scale=0.75-3                  text size, in steps of 0.05 (or click A- / A+ at the top)'
    respond '  *lode read [on|off|auto|screen|voice|both|stop|test|friends] read new game text aloud (READ at the top; *lode read help)'
    respond '  --import-saga[=file]                 Saga highlights, sounds, toasts, triggers, text presets, ignores and custom streams'
    respond '                                       (Saga: Settings > Export; saga-settings.json in the Lich folder by default)'
    respond '  --background=#rrggbb                 background color (or click BG in the corner)'
    respond ''
    respond '  Turning off atp, tp, fxp and percentcap stops the quiet EXPERIENCE checks.'
    respond '  Turning off favor, resources and shadow-essence stops the quiet RESOURCE checks.'
  end

  # Whether the suite runs as another script than this one (setup's own).
  def self.suite_elsewhere?
    Script.running.any? { |scr| scr.name == Script.current.name && !scr.equal?(Script.current) }
  rescue StandardError
    false
  end

  # The setup window's Show and Window fields (the Settings dialog's too).
  def self.setup_main_fields
    fields = DISPLAY_HELP.except(*BAR_GROUPS.keys).merge(BAR_SHOWS.values.to_h).map { |k, v| { key: k, type: :checkbox, label: v, group: 'Show' } }
    fields << { key: 'silent-check-interval', type: :number_input, label: 'Seconds between quiet checks',
                min: 10, max: 3600, group: 'Window' }
    fields << { key: 'scale', type: :number_input, label: 'Size (1 = 400 pixels wide)', min: 0.5, max: 4, step: 0.05,
                group: 'Window' }
    fields << { key: 'on-top', type: :checkbox, label: 'Keep above other windows', group: 'Window' }
    fields << { key: 'auto-resize', type: :checkbox, label: 'Scale to fit the window', group: 'Window' }
    designs = [{ value: 'l6', label: 'Custom 1: your own arrangement (CUSTOMIZE LAYOUT in the toolbar)' }] +
              layout_pick_list.map { |k, n| { value: k, label: "#{n}: a layout of your own" } } +
              BOARDS.map { |key, name, kind, *| { value: key, label: "#{name}: #{kind}" } }
    fields << { key: 'design', type: :select, label: 'Layout', group: 'Window', options: designs }
    fields << { key: 'simple-page', type: :checkbox, label: 'Simple page: one column of text and plain buttons', group: 'Window', tooltip: SIMPLE_TIP }
    fields << { key: 'saga-import-now', type: :checkbox, group: 'Window',
                label: 'On save, import Saga highlights, sounds, triggers, text presets and custom streams (saga-settings.json in the Lich folder)' }
    fields << { key: 'icons', type: :select, label: 'Statuses in every window (a right-click on a window sets its own)', group: 'Window',
                options: [{ value: 'text', label: 'Text only' }, { value: 'icons', label: 'Art' }] }
    fields << { key: 'icon-color', type: :select, label: 'Full color or grayscale, every window (a right-click on a window sets its own)', group: 'Window',
                options: STATUS_INKS.map { |k| { value: k, label: STATUS_INK_NAMES[k].capitalize } } }
    have = art_on_disk
    missing = ->(ok, label) { ok ? label : "#{label} (not installed)" }
    range = { min: ICON_PX_RANGE[0], max: ICON_PX_RANGE[1], group: 'Window' }
    fields << { key: 'effect-icons', type: :number_input, label: 'Buff and debuff icon size (pixels)', **range }
    fields << { key: 'creature-icons', type: :number_input, label: 'Creature icon size (pixels)', **range }
    fields << { key: 'player-icons', type: :number_input, label: 'Player icon size (pixels)', **range }
    fields << { key: 'gem-icons', type: :number_input, label: 'Gemstones icon size (pixels)', **range }
    fields << { key: 'doll', type: :select, label: 'Doll (a right-click on the doll picks it too)', group: 'Window',
                options: DOLL_CHOICES.map { |v| { value: v, label: missing.(doll_available?(v, have), DOLL_NAMES[v].sub(/\Athe /, '').capitalize) } } }
    fields << { key: 'doll-file', type: :text_input, group: 'Window',
                label: 'Your own doll image (full path to a .png; empty: scripts/' + DOLL_FILE + ')' }
    fields << { key: 'story-split', type: :checkbox, label: 'Scrolling the story back splits it (the live lines below)', group: 'Window' }
    fields << { key: 'story-native', type: :checkbox, label: 'The story as a scrolling window when Lich has it (select, find, click links)', group: 'Window' }
    fields << { key: 'feed-pictures', type: :checkbox, label: 'Speech, thoughts and announcements with their pictures (no select, find or links there)', group: 'Window' }
    fields << { key: 'story-times', type: :checkbox, label: 'Show the time of each line in the story window', group: 'Window' }
    fields << { key: 'death-lines', type: :checkbox, label: 'Say NOUN DIES for each death the spam filter hides', group: 'Window' }
    fields << { key: 'story-hazards', type: :select, label: "The room's hazards behind the story's bottom right corner", group: 'Window',
                options: HAZARD_CORNER_MODES.map { |k, text| { value: k, label: text } } }
    fields << { key: 'story-hazard-names', type: :checkbox, label: "Each hazard's name on its picture in the story", group: 'Window' }
    fields << { key: 'story-hazard-size', type: :number_input, label: 'Hazard picture size in the story (pixels)', min: HAZARD_CORNER_SIZE[0], max: HAZARD_CORNER_SIZE[1], group: 'Window' }
    fields << { key: 'story-hazard-strength', type: :number_input, label: 'How solid the hazard pictures in the story are (percent)', min: HAZARD_CORNER_STRENGTH[0],
                max: HAZARD_CORNER_STRENGTH[1], group: 'Window' }
    fields << { key: 'story-prompt', type: :checkbox, label: "Show the game's > prompt in the story (R> in roundtime), as Saga does",
                group: 'Window' }
    fields << { key: 'creature-names', type: :select, label: 'Creature names', group: 'Window',
                options: [{ value: 'full', label: 'Full names' }, { value: 'noun', label: 'Nouns only' }] }
    fields << { key: 'treasure-names', type: :select, label: 'Treasure names', group: 'Window',
                options: [{ value: 'full', label: 'Full names' }, { value: 'noun', label: 'Nouns only' }] }
    fields << { key: 'part-titles', type: :checkbox, label: 'Each part\'s title (CREATURES, TREASURE...)', group: 'Window' }
    fields << { key: 'part-dividers', type: :checkbox, label: 'The thin grey divider lines', group: 'Window' }
    fields << { key: 'part-outlines', type: :checkbox, label: 'An outline around each part', group: 'Window' }
    fields << { key: 'font-scale', type: :number_input, label: 'Text size (0.75 - 3)', min: FONT_RANGE[0], max: FONT_RANGE[1],
                step: 0.05, group: 'Window' }
    fields << { key: 'background', type: :text_input, label: 'Background color (#rrggbb)', group: 'Window' }
    fields
  end

  def self.setup(tab = nil)
    # While the suite shows L6, the dialog opens there, not in a window of its own.
    if (q = @macro_events) && board?(settings['design']) && suite_elsewhere?
      q << [:dialog, :open, DIALOG_FOR_TAB.fetch(tab.to_s, 'settings')]
      return msg('Opened in the LODE window.')
    end

    fields = setup_main_fields
    fields.concat(setup_story_fields)
    fields.concat(setup_macro_fields)
    values = settings.slice(*fields.reject { |f| f[:type] == :text }.map { |f| f[:key] }).merge('saga-import-now' => false, 'presets-reset' => false)
    values.merge!(setup_preset_values)
    values.merge!('macros' => settings['macros'] || MACRO_DEFAULTS, 'macro-set' => macro_set_name)
    normalize = proc do |draft|
      bad = trigger_errors(draft['triggers'])
      raise ArgumentError, "These triggers cannot be read (pattern => command): #{bad.first(3).join(' | ')}" unless bad.empty?

      bad = macro_errors(draft['macros'])
      raise ArgumentError, "These macros cannot be read (key => command): #{bad.first(3).join(' | ')}" unless bad.empty?

      draft
    end
    result = Lich::WebUI::SettingsForm.edit(owner: Script.current, id: 'lode_setup', title: 'LODE settings',
                                            values: values, fields: fields, normalize: normalize, tabbed: true,
                                            layout: setup_layout(fields, tab))
    return msg('No changes.') unless result

    # Saga's defaults stay as nil, so a later version's defaults come in.
    result['macros'] = nil if result['macros'].to_s.strip.empty? || result['macros'].to_s.strip == MACRO_DEFAULTS.strip
    settings['macros'] = result.delete('macros')
    @macro_sets = @macro_bindings = nil
    saga_import_message if result.delete('saga-import-now')
    setup_save_presets(result)
    result['background'] = settings['background'] unless hex_rgb(result['background'])
    settings.merge!(result)
    save_settings
    reload_custom_doll
    # A window that is open shares these settings: its story takes the new colours now.
    story_repaint rescue nil
    msg 'Saved. An open LODE window uses the story, preset, trigger and macro changes now; restart it for the window ones.'
  end

  # The Macros tab: on or off, NumLock, the set in use and the sets.
  def self.setup_macro_fields
    g = 'Macros'
    names = macro_sets.map(&:first).uniq
    names = ['Default'] if names.empty?
    fields = [
      { key: 'macros-on', type: :checkbox, label: 'Macros on (the command line\'s keyboard button switches them too)', group: g },
      { key: 'macros-numlock', type: :checkbox, label: 'Numpad macros work with NumLock on (else NumLock on types the digits, as in Saga)', group: g },
      { key: 'tab-target', type: :checkbox, label: 'Tab in the command line targets the next creature (TARGET NEXT, as in Wrayth and Saga)', group: g },
      { key: 'access-key', type: :select, label: 'Keyboard cursor: this key steps through every button and row', group: g,
        options: KB_KEY_CHOICES.map { |k| { value: k, label: k.empty? ? 'No key (off)' : k } }, tooltip: KB_KEY_ABOUT },
      { key: 'script-lich', type: :checkbox, label: 'Saga scripts may send Lich commands (;go2 bank): those can run anything on this computer', group: g },
      { key: 'macro-set', type: :select, label: 'Set in use (Alt+0 to Alt+9 while it runs)', group: g,
        options: names.first(40).map { |n| { value: n, label: n } } }
    ]
    unless macro_keys?
      fields << { key: 'macros-patch', type: :text, group: g,
                  content: 'This version of Lich does not pass keys to WebUI windows, so macro keys do nothing yet. ' \
                           'Your macros are kept and work once Lich adds key support.' }
    end
    fields << { key: 'macros-help', type: :text, group: g,
                content: '[Name] starts a set. Key => command sends it; Key ~> text puts it in the command line (@ marks the caret). ' \
                         'Keys: F1, Ctrl+F2, Shift+Alt+A, Num8, Num., Num+, NumEnter, Esc, Enter, Up, Home... In the command: \r ' \
                         'between commands, \p waits a second, \x clears, \a is your target, \? asks you first. {clear}, ' \
                         '{repeat last}, {repeat second}, {return or repeat}, {links}, {toasts}, {map}, {left drawer}, {right drawer}, {top drawer}, {pause script}, {next set}, {previous set} and ' \
                         '{set 0} to {set 9} do what they say. A plain letter key works while you type only with ! after it ' \
                         '(A! => ...). # at the start turns a line off. Empty the box for Saga\'s default set.' }
    fields << { key: 'macros', type: :textarea, label: 'Macros', group: g }
  end

  # The Story tab: Saga's Links settings, its highlight toasts and triggers.
  def self.setup_story_fields
    g = 'Story'
    [
      { key: 'links', type: :checkbox, label: 'Clickable links (Alt+L, or the link button by the command line, switches them)', group: g },
      { key: 'link-colors', type: :checkbox, label: 'Keep link colors when links are off', group: g },
      { key: 'link-underline', type: :checkbox, label: 'Always underline links (else only under the pointer)', group: g },
      { key: 'bold-over-highlights', type: :checkbox, label: 'Creatures keep their bold color over highlights', group: g },
      { key: 'toasts', type: :checkbox, label: 'A toast for each highlight Saga set to notify', group: g },
      { key: 'triggers-on', type: :checkbox, label: 'Triggers on', group: g },
      { key: 'triggers-help', type: :text, group: g,
        content: 'Triggers, one a line: pattern => command, /regex/i => command, or ... => command => 5 (at most every ' \
                 '5 seconds). $1 or $<name> is what the pattern caught, \r separates commands, \p waits a second, ' \
                 '# at the start turns a line off. They read the game\'s lines only: the story, thoughts, speech and the other feeds.' },
      { key: 'triggers', type: :textarea, label: 'Triggers', group: g }
    ] + [
      { key: 'room-brackets', type: :checkbox, label: 'Brackets around room names', group: 'Text presets' },
      { key: 'mono-presets', type: :checkbox, label: 'Color presets in fixed-width text (speech, whispers, thoughts, watching)',
        group: 'Text presets' },
      { key: 'presets-reset', type: :checkbox, label: 'On save, put every preset back to Saga\'s defaults', group: 'Text presets' }
    ] + STORY_PRESET_TABLE.keys.flat_map do |key|
      STORY_PRESET_FIELDS.map do |part|
        type = %w[color background].include?(part) ? :text_input : :checkbox
        label = { 'color' => 'Color', 'background' => 'Background', 'bold' => 'B', 'italic' => 'I', 'underline' => 'U' }[part]
        { key: "p_#{key}_#{part}", type: type, label: label, group: 'Text presets',
          **(type == :text_input ? { placeholder: '#rrggbb' } : {}) }
      end
    end
  end

  def self.setup_preset_values
    presets = story_presets
    STORY_PRESET_TABLE.keys.each_with_object({}) do |key, h|
      STORY_PRESET_FIELDS.each do |part|
        v = presets.dig(key, part)
        h["p_#{key}_#{part}"] = %w[color background].include?(part) ? v.to_s : v == true
      end
    end
  end

  # The form's own tabs, with the presets as Saga lays them out: a row each,
  # its name, B, I, U, colour and background.
  def self.setup_layout(fields, tab = nil)
    groups = fields.group_by { |f| f[:group] }
    first = tab.to_s.empty? ? 0 : groups.keys.index { |g| g.downcase.start_with?(tab.to_s.downcase) } || 0
    lambda do |b, field, save|
      b.tabs(key: 'sections', names: groups.keys, selected: first, on: { select: proc {} }) do
        groups.each_with_index do |(label, list), i|
          group(label: label, key: "section-#{i}", slot: label) do
            list.reject { |f| f[:key].start_with?('p_') }.each { |f| field.(self, f[:key]) }
            next unless label == 'Text presets'

            STORY_PRESET_TABLE.each do |key, (name, _)|
              columns(key: "pr_#{key}", count: 6, weights: [5, 1, 1, 1, 3, 3], row_align: :end, gap: 6) do
                text(slot: '0', key: "pn_#{key}", content: name)
                STORY_PRESET_FIELDS.each do |part|
                  next if key == 'selectedText' && %w[bold italic underline].include?(part)

                  field.(self, "p_#{key}_#{part}", slot: (%w[bold italic underline color background].index(part) + 1).to_s)
                end
              end
            end
          end
        end
      end
      save.(b)
    end
  end

  # The presets from the form: kept as set (a colour that is not #rrggbb or
  # #rrggbbaa keeps the one before; empty is none), or Saga's defaults again.
  def self.setup_save_presets(result)
    reset = result.delete('presets-reset')
    was = story_presets
    mine = {}
    STORY_PRESET_TABLE.each_key do |key|
      mine[key] = STORY_PRESET_FIELDS.to_h do |part|
        v = result.delete("p_#{key}_#{part}")
        next [part, v == true] unless %w[color background].include?(part)

        text = v.to_s.strip
        [part, text.empty? ? nil : (saga_color(text) || was.dig(key, part))]
      end
    end
    if reset
      settings.delete('presets')
      settings['saga']['presets'] = {} if settings['saga'].is_a?(Hash)
    else
      settings['presets'] = mine
    end
  end
end

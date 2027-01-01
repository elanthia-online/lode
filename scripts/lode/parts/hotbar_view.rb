# What a hotbar shows.

module Lode
  # --- what a hotbar shows ------------------------------------------------------
  # From the bar's right-click menu, Show. A bar's own switches; the names
  # and times are for its pictures, text mode always looks the same.
  HOT_LOOKS = { 'hotbar'   => { title: 'hot-title', captions: 'hot-captions' },
                'hotfav'   => { title: 'hot-fav-title', captions: 'hot-fav-captions', times: 'hot-fav-times' },
                'hotmagic' => { title: 'hot-magic-title', captions: 'hot-magic-captions', times: 'hot-magic-times', running: 'hot-magic-hide-running' } }.freeze
  HOT_LOOK_NAMES = { 'hotbar'   => { title: 'Its title (HOTBAR)', captions: 'Names under the icons' },
                     'hotfav'   => { title: 'Its title (FAVORITES)', captions: 'Names under the icons', times: 'Every time left (not only the last 10 minutes)' },
                     'hotmagic' => { title: 'Its title (MAGIC)', captions: 'Numbers under the icons', times: 'Every time left (not only the last 10 minutes)',
                                     running: 'Hide buffs while they run' } }.freeze
  HOT_TITLES = { 'hotbar' => 'HOTBAR', 'hotfav' => 'FAVORITES', 'hotmagic' => 'MAGIC' }.freeze

  # A bar's title and where its buttons start: no title with the bar's own
  # switch off (or every part's), except while a button is being moved, when
  # the title says where to click.
  def self.hot_top(l, bar, st, w)
    shown = (st[:look] || {})[:title] != false || st[:moving]
    section(l, 0, hot_title(HOT_TITLES.fetch(bar), st), w: w) if shown
    shown && !no_titles? ? title_px + 2 : 2
  end
  # What a spell is for, by its icon's color.
  HOT_USES = { 'debuff' => 'Attacks', 'stun' => 'Utility', 'spell' => 'Buffs', 'alien' => 'Healing' }.freeze
  HOT_SOON = 600 # seconds left from when a running spell shows its time, and is back on a bar that hides those running
  HOT_FOLD_RX = /\Ahot_([bc])_(\w{1,3})\z/.freeze # b the hotbar's headings, c the magic bar's
  HOT_FOLDS = { 'hotbar' => 'hot-folded', 'hotmagic' => 'hot-magic-folded' }.freeze

  def self.hot_look(bar) = HOT_LOOKS.fetch(bar).transform_values { |key| settings[key] == true }

  def self.hot_use(num, kind = nil) = (HOT_SPELL_DRAWN[num] || HOT_KIND_DRAWN[kind] || HOT_KIND_DRAWN[:help]).split('.').last

  # A magic bar list of names kept in the settings: uses not shown, headings folded.
  def self.hot_names_kept(key) = settings[key].is_a?(Array) ? settings[key].map(&:to_s) : []

  def self.hot_names_flip(key, name)
    list = hot_names_kept(key)
    list = list.include?(name) ? list - [name] : list + [name]
    settings[key] = list.empty? ? nil : list
    save_settings
  end

  # Your favorites among these buttons: a row of their own over the rest.
  def self.hot_favorites(have, bar = 'hotmagic') = hot_list(bar, :favorites) & have

  def self.hot_favorite(region)
    bar = hot_bar_of(region) or return
    @hot_moving = nil if @hot_moving && @hot_moving[:region] == region # it is elsewhere now
    list = hot_list(bar, :favorites)
    adding = !list.include?(region)
    hot_list_save(bar, :favorites, adding ? list + [region] : list - [region])
    return unless adding && board?(settings['design']) && !part_on_board?(l6_view, 'hotfav')

    rects, = l6_framed(arrange: true) # where nothing shown is just now
    l6_save('hotfav', l6_free_spot(rects, *HOTFAV_START), on: true)
    @hot_fav_on = true
    msg 'Your favorites are on the Favorites hotbar now: drag it where you like in CUSTOMIZE LAYOUT.'
  end

  # Folds or opens every heading but the favorites'.
  def self.hot_fold_all(fold, bar = 'hotmagic')
    return unless HOT_FOLDS.key?(bar)

    ids = bar == 'hotbar' ? Array(@hot_moves).map { |g| g[:id] } : Array(@hot_known).map { |_, list| (list.first[:num].to_i / 100).to_s } + ['own']
    settings[HOT_FOLDS[bar]] = fold ? ids : nil
    save_settings
  end

  # Running with a good while to go: no time under it, and off a bar that hides those.
  def self.hot_settled?(spell) = spell[:on] && !spell[:cooling] && spell[:long]

  HOT_GROUPS_FOR = 1.0 # seconds the magic bar's buttons are kept while nothing they show changed

  # hot_magic_groups, kept for up to HOT_GROUPS_FOR while what the buttons
  # show is unchanged: your mana, spells known, active spells and cooldowns
  # and the bars' settings. Not kept while a button flashes ready.
  def self.hot_magic_groups_held(known, own)
    flashing = (@hot_cools || {}).any? { |_, c| c[:gone] || c[:ready] }
    sig = [known.object_id, own, Char.mana.to_i, Effects::Spells.to_h, Effects::Buffs.to_h, Effects::Cooldowns.to_h,
           @hot_fav_on, settings.select { |k, _| k.to_s.start_with?('hot') }].hash
    now = l6_now
    held = @hot_groups_held
    return held[:groups] if !flashing && held && held[:sig] == sig && now - held[:at] < HOT_GROUPS_FOR

    groups = hot_magic_groups(known, own)
    @hot_groups_held = { sig: sig, at: now, groups: groups }
    groups
  end

  # The magic bar's headings: [{ id:, title:, folded:, count:, spells: [...], mine: [...] }], without the
  # favorites while FAVORITES shows them.
  def self.hot_magic_groups(known, own)
    times = hot_times
    mana = Char.mana.to_i
    order = hot_list('hotmagic', :order)
    hidden = hot_list('hotmagic', :hidden)
    off = hot_names_kept('hot-magic-uses-off')
    folded = hot_names_kept('hot-magic-folded')
    running = hot_look('hotmagic')[:running]
    added = hot_added(own)
    by = known.flat_map(&:last).to_h { |sp| ["hot_s_#{sp[:num]}", sp] }
    favorites = hot_favs_out('hotmagic')
    put = lambda do |id, title, keys, all = false|
      keys = hot_sorted(keys, order) - hidden
      others = keys.select { |k| hot_bar_of(k) == 'hotbar' }
      spells, mine = (keys - others).partition { |k| by[k] }
      spells = spells.map { |k| hot_spell(by[k], times, mana) }
      spells = spells.reject { |s| off.include?(hot_use(s[:num], s[:kind])) || (running && hot_settled?(s)) } unless all
      next if spells.empty? && mine.empty? && others.empty?

      shut = folded.include?(id)
      group = { id: id, title: title, folded: shut, count: spells.size + mine.size + others.size, spells: shut ? [] : spells }
      next group if shut

      group[:mine] = mine unless mine.empty?
      group
    end
    [*known.map { |title, list| put.((list.first[:num].to_i / 100).to_s, title, list.map { |sp| "hot_s_#{sp[:num]}" } - favorites) },
     put.('own', HOT_NEW_TITLE, added - favorites)].compact
  end

  # Show, in the right-click menu: the bar's switches, and for the magic bar what it lists.
  def self.hot_look_menu(b, shows, go)
    Array(shows).each do |bar, now|
      b.instance_exec do
        group(key: "look_#{bar}", menu: :submenu, label: shows.size > 1 ? "Show on the #{L6_NAMES[bar]}" : 'Show') do
          HOT_LOOK_NAMES[bar].each do |what, text|
            button(key: what.to_s, label: text, indicator: :check, checked: now[:look][what], on: { activate: go.([:hot_look, bar, what.to_s]) })
          end
          if bar == 'hotmagic'
            divider(key: 'd_uses')
            HOT_USES.each do |use, text|
              button(key: "use_#{use}", label: text, indicator: :check, checked: !now[:off].include?(use), on: { activate: go.([:hot_use, use]) })
            end
          end
          if HOT_FOLDS.key?(bar)
            divider(key: 'd_fold')
            button(key: 'fold', label: 'Fold every heading', on: { activate: go.([:hot_fold_all, true, bar]) })
            button(key: 'unfold', label: 'Open every heading', disabled: !now[:folded], on: { activate: go.([:hot_fold_all, false, bar]) })
          end
        end
      end
    end
  end

  # What that menu needs to know, for each bar in the part.
  def self.hot_shows(bars)
    bars.to_h do |bar|
      [bar, { look: hot_look(bar), off: hot_names_kept('hot-magic-uses-off'), folded: HOT_FOLDS.key?(bar) && !hot_names_kept(HOT_FOLDS[bar]).empty? }]
    end
  end

  def self.hot_look_flip(bar, what)
    key = HOT_LOOKS.dig(bar, what.to_s.to_sym) or return
    settings[key] = settings[key] != true
    save_settings
  end
end

# Timers: groups, tracking and what a click does.

module UberSuiteTimers
  # Whether spell currently has a net-positive bonus of each kind -- "net
  # positive" so a spell with a negative side-effect bonus in an
  # offense-shaped slot (trading away AS for DS, say) doesn't count as
  # granting offense just because that bonus entry exists. Returns
  # :offense, :defense, :both, or nil.
  def self.combat_classification(spell)
    # Patron's Blessing (1611) stores its offensive contribution as a
    # Combat Maneuvers bonus rather than a physical-AS bonus field.
    return :offense if spell.num.to_i == 1611 && spell.combatmaneuvers.to_i.positive?

    bonus = spell._bonus
    offense = OFFENSE_BONUS_TYPES.any? do |bonus_type|
      next false unless bonus.key?(bonus_type)

      UberSuiteTimers.spell_bonus(spell, bonus_type) > 0
    end
    defense = DEFENSE_BONUS_TYPES.any? do |bonus_type|
      next false unless bonus.key?(bonus_type)

      UberSuiteTimers.spell_bonus(spell, bonus_type) > 0
    end
    return :both if offense && defense
    return :offense if offense
    return :defense if defense

    nil
  rescue StandardError
    nil
  end

  # Which BUCKET_CATEGORIES entry (if any) a name should be pulled into,
  # given the current *tm cat toggles -- nil means "stays in its normal
  # category," the common case (most buffs/debuffs/cooldowns aren't spells
  # at all, and most spells aren't a society sign or don't grant a combat
  # bonus either way).
  def self.classify_entry(name)
    # Rage Armor is a synthetic row (see raw_category_entries), not a
    # real spell/buff dialog entry -- it always stays in Buffs regardless
    # of the Offense/Defense/Both toggles, same as it isn't pulled into
    # Society either.
    return nil if name == "Rage Armor"

    spell = UberSuiteTimers.spell_lookup(name)
    return nil unless spell

    circle = UberSuiteTimers.circle_num(spell.num)
    return :society if SOCIETY_ICONS.key?(circle)

    combat = UberSuiteTimers.combat_classification(spell)
    return :offense if combat == :offense && UberSuiteTimers.cat_offense
    return :defense if combat == :defense && UberSuiteTimers.cat_defense
    return :both if combat == :both && UberSuiteTimers.cat_both

    nil
  rescue StandardError
    nil
  end

  # *tm <#> <command chain> -- registers a ">"-separated command chain
  # against a spell number. When that spell is in Missing Spells, its name
  # becomes clickable (instead of plain text) and runs this chain, one
  # command per ">"-delimited step. Intended for "recast + prep" macros
  # like combining a store-all chain with getting/rubbing/stowing a prep
  # item -- see the header docstring for the exact example this was built
  # for.
  def self.set_macro!(num, command_chain)
    settings = load_window_settings
    self.macros[num] = command_chain
    settings["timers"]["macros"] = macros
    save_window_settings(settings)
  end

  # Returns false if num had no macro registered.
  def self.remove_macro!(num)
    return false unless macros.key?(num)

    settings = load_window_settings
    macros.delete(num)
    settings["timers"]["macros"] = macros
    save_window_settings(settings)
    true
  end

  # Runs the registered macro for num, one ">"-delimited step at a time,
  # with a short pause between steps so they don't all hit the game in the
  # same network burst. Returns false if nothing is registered for num.
  def self.run_macro(num)
    chain = macros[num]
    return run_reserve_item_default(num) if chain.nil? && reserve_item_spell?(num)
    return run_606_default if chain.nil? && default_action_spell?(num) && num.to_i == SCROLL_SPELL
    return false unless chain

    chain.split(/\s*>\s*/).each do |step|
      step = step.strip
      next if step.empty?

      put step
      sleep 0.3
    end
    true
  end

  # UpstreamHook callbacks are not executed with Script.current set.  Run
  # commands that wait for game output in an anonymous script so fput,
  # dothistimeout, and Lich::Util.issue_command have the context they require.
  def self.start_macro(num)
    return false unless defined?(SubScript)
    return false unless macros.key?(num.to_i) || reserve_item_spell?(num) ||
                        (default_action_spell?(num) && num.to_i == SCROLL_SPELL)

    SubScript.start(parent: nil, quiet: true) { run_macro(num) }
  rescue StandardError
    false
  end

  # Spell circle number for a spell number, e.g. 1109 -> 11 (Empath) -- the
  # leading digits before the last two, same scheme Lich::Gemstone::Spells.
  # get_circle_name expects and the same one the game's own "spell all"
  # report groups by.
  def self.circle_num(num)
    num / 100
  end

  # Circle display name for an entry name, or nil if it isn't a real spell
  # (most buffs/debuffs aren't) -- callers group those under their own
  # "Other" bucket rather than skipping them.
  def self.circle_name(name_or_num)
    spell = UberSuiteTimers.spell_lookup(name_or_num)
    return nil unless spell

    Lich::Gemstone::Spells.get_circle_name(circle_num(spell.num))
  rescue StandardError
    nil
  end

  # Regroups a flat [[name, duration], ...] list (already in the caller's
  # chosen sort order) into [[circle_label, [[name, duration], ...]], ...],
  # circle order ascending (lowest circle number first, "Other" last for
  # anything Spell[] can't resolve), preserving each entry's relative order
  # within its own circle.
  def self.group_by_circle(entries)
    buckets = Hash.new { |h, k| h[k] = [] }
    entries.each do |name, duration, secs|
      spell = UberSuiteTimers.spell_lookup(name)
      key = spell ? circle_num(spell.num) : :other
      buckets[key] << [name, duration, secs]
    end

    numbered = buckets.keys.reject { |k| k == :other }.sort
    ordered_keys = numbered + (buckets.key?(:other) ? [:other] : [])
    ordered_keys.map do |key|
      label = key == :other ? "Other" : Lich::Gemstone::Spells.get_circle_name(key)
      [label, buckets[key]]
    end
  rescue StandardError
    [["Other", entries]]
  end

  # Returns false (and does nothing) if name was already hidden, true if it
  # was actually newly added -- so callers can tell "just hid this" apart
  # from "was already hidden" instead of always reporting success.
  def self.add_ignored!(name)
    key = UberSuiteTimers.key(name)
    return false if ignored.include?(key)

    settings = load_window_settings
    self.ignored |= [key]
    settings["timers"]["ignored"] = ignored
    save_window_settings(settings)
    true
  end

  # Returns false (and does nothing) if name wasn't hidden to begin with.
  def self.remove_ignored!(name)
    key = UberSuiteTimers.key(name)
    return false unless ignored.include?(key)

    settings = load_window_settings
    self.ignored -= [key]
    settings["timers"]["ignored"] = ignored
    save_window_settings(settings)
    true
  end

  def self.unignore_all!
    settings = load_window_settings
    self.ignored = []
    settings["timers"]["ignored"] = []
    save_window_settings(settings)
  end

  # Returns false (and does nothing) if spell was already tracked, true if
  # it was actually newly added -- same reasoning as add_ignored!.
  def self.track!(spell)
    return false if tracked.include?(spell.num)

    settings = load_window_settings
    self.tracked |= [spell.num]
    settings["timers"]["tracked"] = tracked
    save_window_settings(settings)
    true
  end

  # Returns false (and does nothing) if num wasn't tracked to begin with.
  def self.untrack!(num)
    return false unless tracked.include?(num)

    settings = load_window_settings
    self.tracked -= [num]
    settings["timers"]["tracked"] = tracked
    save_window_settings(settings)
    true
  end

  def self.untrack_all!
    settings = load_window_settings
    self.tracked = []
    settings["timers"]["tracked"] = []
    save_window_settings(settings)
  end

  # *tm stop -- bulk-cancels every currently active spell whose number
  # isn't on the tracked (watch) list, via the same "stop <#>" command
  # every other script in this codebase already uses to cancel a spell
  # (disarmed.lic/bigshot.lic/tpick.lic/1status.lic). Reads Spell.active
  # directly rather than any of the category helpers above, since those
  # all build DISPLAY lists (ignored-filtered, bucket-classified, etc.) --
  # this needs the raw set of genuinely active spells with real numbers.
  # SPELL_COOLDOWN_NUMBERS entries are skipped since "stop" doesn't apply
  # to those (they're cooldown timers, not toggleable spell effects).
  # Pure computation only -- no fput here. See send_stop_commands! for why
  # the actual commands can't be sent from this same call.
  def self.untracked_active_spell_numbers
    UberSuiteTimers.active_spells.each_with_object([]) do |spell, nums|
      next unless spell&.num
      next if SPELL_COOLDOWN_NUMBERS.include?(spell.num)
      next if tracked.include?(spell.num)

      nums << spell.num
    end
  rescue StandardError
    []
  end

  # Sends "stop <#>" for each number in nums, one at a time with a brief
  # pause between each -- firing them back-to-back with no pause is what
  # produced a "waitfor: Unable to identify calling script" line per
  # command. Same underlying cause and same fix as start_macro above:
  # UpstreamHook callbacks run with no Script.current, so fput (which
  # waits for the command's own echo) needs a real script context --
  # hence SubScript, not a direct call from the hook.
  def self.send_stop_commands!(nums)
    return if nums.empty? || !defined?(SubScript)

    SubScript.start(parent: nil, quiet: true) do
      nums.each do |num|
        fput "stop #{num}"
        sleep 0.3
      end
    end
  end

  # Same source as category_entries, but WITHOUT the ignored-list filter --
  # "ignored" means "hide from the live categories," not "exclude from
  # ever being trackable," so track-all operations need the raw active
  # list, not the display-filtered one. Names only.
  # Names only, one of the NORMAL_CATEGORIES, unfiltered by ignored/bucket
  # classification -- the shared raw source both active_names and
  # category_entries build on. See raw_category_entries for the
  # duration-carrying version.
  def self.raw_category_names(category)
    if category == :spells
      claimed = UberSuiteTimers.other_category_names
      UberSuiteTimers.active_spells.map(&:name).reject do |name|
        claimed.include?(UberSuiteTimers.key(name)) || SPELL_COOLDOWN_NUMBERS.include?(UberSuiteTimers.spell_lookup(name)&.num.to_i)
      end
    else
      registry = case category
                 when :buffs then Effects::Buffs
                 when :debuffs then Effects::Debuffs
                 when :cooldowns then Effects::Cooldowns
                 end
      return [] unless registry

      names = registry.to_h.keys.select { |name| name.is_a?(String) }
      if category == :cooldowns
        SPELL_COOLDOWN_NUMBERS.each do |num|
          spell = UberSuiteTimers.spell_lookup(num)
          names << spell.name if spell&.active? && spell.name
        end
      end
      names.uniq
    end
  rescue StandardError
    []
  end

  # For a NORMAL_CATEGORIES member: everything raw_category_names reports,
  # minus anything classify_entry has pulled into a bucket category. For a
  # BUCKET_CATEGORIES member: everything across all 4 normal categories
  # that classify_entry assigns to it. Unfiltered by ignored -- see
  # category_entries for the display version, which adds that filter (this
  # one is for track-all operations, which should reach ignored-but-active
  # things same as always).
  def self.active_names(category)
    if NORMAL_CATEGORIES.include?(category)
      UberSuiteTimers.raw_category_names(category).reject { |name| UberSuiteTimers.classify_entry(name) }
    elsif BUCKET_CATEGORIES.include?(category)
      NORMAL_CATEGORIES.flat_map { |c| UberSuiteTimers.raw_category_names(c) }.select { |name| UberSuiteTimers.classify_entry(name) == category }
    else
      []
    end
  rescue StandardError
    []
  end

  # *tm track all -- everything currently active across all 4 categories
  # (the same set "spell active" reports as Spells/Cooldowns/Buffs/
  # Debuffs), not just Active Spells. Same Spell[] resolution as
  # *tm trackall <category>/clicking a header, just for every category at
  # once. Returns how many were actually added.
  def self.track_all!
    added = 0
    CATEGORY_ORDER.each do |category|
      active_names(category).each do |name|
        spell = UberSuiteTimers.spell_lookup(name)
        next unless spell

        added += 1 if track!(spell)
      end
    end
    added
  end

  # Every string-keyed name currently in Effects::Buffs/Debuffs/Cooldowns,
  # lowercased -- what category_entries(:spells) excludes from Spell.active
  # so something like Celerity (a spell mechanically, but a Buff as far as
  # the game's own dialogs are concerned) doesn't show up in both Active
  # Spells and Buffs at once.
  def self.other_category_names
    (Effects::Buffs.to_h.keys + Effects::Debuffs.to_h.keys + Effects::Cooldowns.to_h.keys)
      .select { |name| name.is_a?(String) }
      .map { |name| UberSuiteTimers.key(name) }
  rescue StandardError
    []
  end

  # [name, duration] pairs for everything currently active in the given
  # category, minus anything on the ignored list. Order follows
  # UberSuiteTimers.sort_mode (*tm sort az/za/dhigh/dlow) -- these can hold a couple
  # dozen entries at once (see the screenshot this panel was built from),
  # so a stable, scannable order matters more than "order applied."
  #
  # :spells uses Spell.active (lib/common/spell.rb -- same thing
  # Lich::Gemstone::Spells.active calls), not Effects::Spells. The Active
  # Spells *dialog* feed (Effects::Spells) can carry some active spells as
  # integer-keyed entries only, depending on the player's spell-name
  # display preference -- those got silently dropped by the
  # name.is_a?(String) filter every other category still needs, so
  # "Active Spells" (and *tm track all/trackall spells, which reads this
  # same method) under-counted against what "spell active" or
  # Spell.active actually report. Spell.active doesn't have that gap.
  # [name, duration, duration_secs] triples for a NORMAL_CATEGORIES member,
  # unfiltered by ignored/bucket classification -- what category_entries
  # and active_names(bucket) both build on, so duration is only ever
  # computed once per name from its one real source (Spell.active for
  # :spells, the relevant Effects::* registry otherwise), regardless of
  # which category ends up displaying it.
  def self.raw_category_entries(category)
    now = Time.now.to_f
    entries = []

    if category == :spells
      # Spell.active includes things the game itself categorizes as a Buff
      # (Celerity/506 being the one that surfaced this -- it's in the
      # native Buffs dialog, never Active Spells), so anything currently
      # claimed by Buffs/Debuffs/Cooldowns is excluded here rather than
      # letting it double up in both sections. Those 3 registries stay the
      # authority on their own category; Spell.active is only needed to
      # fill the Active Spells gap Effects::Spells itself has.
      claimed = UberSuiteTimers.other_category_names
      UberSuiteTimers.active_spells.each do |spell|
        next if SPELL_COOLDOWN_NUMBERS.include?(spell.num.to_i)
        next if claimed.include?(UberSuiteTimers.key(spell.name))

        remaining = spell.secsleft.to_f
        next if remaining <= 0

        if UberSuiteTimers.indefinite_spell?(spell)
          entries << [spell.name, "", Float::INFINITY]
        else
          entries << [spell.name, UberSuiteTimers.format_duration(remaining), remaining]
        end
      end

      # Effects::Spells (the game's own Active Spells dialog) is the
      # authority on these -- Spell.active can (and eventually will) drop
      # one once its modeled 240-250s countdown runs out for real, even
      # though nothing happened in-game. Add it back as a synthetic row
      # (same pattern Rage Armor already uses below for :buffs) whenever
      # the dialog still reports it indefinite and the loop above didn't
      # already add it (e.g. because Spell.active no longer does).
      UberSuiteTimers.indefinite_dialog_entries.each do |label, _expiry|
        next unless label.is_a?(String)

        canonical_name = if (m = label.match(UberSuiteTimers::MEDITATIVE_RESISTANCE_LABEL))
                           "Meditative Resistance (#{m[1].downcase})"
                         else
                           label
                         end
        next if entries.any? { |entry_name, _duration, _secs| UberSuiteTimers.key(entry_name) == UberSuiteTimers.key(canonical_name) }

        entries << [canonical_name, "", Float::INFINITY]
      end
    else
      registry = case category
                 when :buffs then Effects::Buffs
                 when :debuffs then Effects::Debuffs
                 when :cooldowns then Effects::Cooldowns
                 end
      return [] unless registry

      registry.to_h.each do |name, expires_at|
        next unless name.is_a?(String)

        remaining = expires_at.to_f - now
        next if remaining <= 0 && expires_at.to_f != 0

        duration_secs = expires_at.to_f == 0 ? Float::INFINITY : remaining
        duration = expires_at.to_f == 0 ? "" : UberSuiteTimers.format_duration(remaining)
        entries << [name, duration, duration_secs]
      end

      if category == :cooldowns
        SPELL_COOLDOWN_NUMBERS.each do |num|
          spell = UberSuiteTimers.spell_lookup(num)
          next unless spell&.active?
          next if entries.any? { |name, _duration, _seconds| name == spell.name }

          remaining = spell.secsleft.to_f
          next unless remaining.positive?

          entries << [spell.name, UberSuiteTimers.format_duration(remaining), remaining]
        end
      end

      # Rage Armor isn't a spell and never gets its own Effects::Buffs
      # entry -- rage_observe (see above) watches the "rage ignites"/
      # damage-surge lines itself and keeps a running Physical AS total.
      # Surface that here as a synthetic Buffs row (real duration: time
      # until the combined bonus fully decays) whenever there's currently
      # a nonzero bonus.
      if category == :buffs && UberSuiteTimers.rage_bonus.positive?
        entries << ["Rage Armor", UberSuiteTimers.format_duration(UberSuiteTimers.rage_seconds_left), UberSuiteTimers.rage_seconds_left]
      end
    end

    entries
  rescue StandardError
    []
  end

  # [name, duration] pairs actually shown for category, filtered by ignored
  # and ordered by UberSuiteTimers.sort_mode. NORMAL_CATEGORIES members exclude
  # anything classify_entry has pulled into a bucket category;
  # BUCKET_CATEGORIES members are everything across all 4 normal categories
  # that classify_entry assigns to them (see raw_category_entries/
  # classify_entry).
  def self.category_entries(category)
    entries = if category == :cooldowns
                # Cooldowns always render as Cooldowns, with the cooldown
                # icon -- never pulled into Offense/Defense/Both/Society.
                # Those buckets are about what's actively granting you a
                # bonus right now, and a cooldown (can't recast yet) isn't
                # an active spell or buff.
                UberSuiteTimers.raw_category_entries(:cooldowns)
              elsif NORMAL_CATEGORIES.include?(category)
                UberSuiteTimers.raw_category_entries(category).reject { |name, _duration, _secs| UberSuiteTimers.classify_entry(name) }
              elsif BUCKET_CATEGORIES.include?(category)
                (NORMAL_CATEGORIES - [:cooldowns]).flat_map { |c| UberSuiteTimers.raw_category_entries(c) }
                                                  .select { |name, _duration, _secs| UberSuiteTimers.classify_entry(name) == category }
              else
                []
              end

    # Collapse duplicate rows for the same name (Wall of Force has shown up
    # claimed by both Spell.active and Effects::Buffs at once, each with its
    # own countdown, when the two sources' name strings don't line up for
    # the other_category_names exclusion above) down to one row, keeping
    # whichever copy has the longer remaining duration.
    entries = entries.group_by { |name, _duration, _secs| UberSuiteTimers.key(name) }
                     .map { |_key, group| group.max_by { |_name, _duration, secs| secs } }

    entries = entries.reject { |name, _duration, _secs| UberSuiteTimers.ignored.include?(UberSuiteTimers.key(name)) }

    sorted = case UberSuiteTimers.sort_mode
             when "name_desc"     then entries.sort_by { |name, _duration, _secs| name }.reverse
             # Bucketed to the nearest 10s (name as tiebreak within a
             # bucket) instead of raw seconds -- sorting by exact remaining
             # time reorders the whole list nearly every poll as durations
             # tick down, which reads as constant jitter rather than a
             # stable "by duration" view. Two entries under 10s apart don't
             # swap places; only a real gap moves something.
             when "duration_asc"  then entries.sort_by { |name, _duration, secs| [UberSuiteTimers.duration_bucket(secs), name] }
             when "duration_desc" then entries.sort_by { |name, _duration, secs| [-UberSuiteTimers.duration_bucket(secs), name] }
             else                      entries.sort_by { |name, _duration, _secs| name }
             end

    sorted
  rescue StandardError
    []
  end

  # [num, name] pairs for every tracked spell that ISN'T currently active.
  # NOT filtered by the ignored list -- per the user, "ignored" only means
  # "hide from the live/active categories while it's up," it should never
  # suppress a tracked spell from the Missing Spells list, since that list
  # exists specifically to nag you into recasting it. Uses Spell[]
  # (lib/common/spell.rb), Lich's own spell tracking, rather than
  # Effects::Spells -- so this stays accurate even if the Active Spells
  # dialog hasn't been (re)opened.
  def self.missing_entries
    tracked.map do |num|
      spell = UberSuiteTimers.spell_lookup(num)
      next nil unless spell
      next nil if spell.active?
      # spell.active? alone isn't reliable for a tracked stance whose
      # spell-list.xml duration is a refreshable-but-not-really-timed
      # placeholder (see indefinite_spell?/indefinite_dialog_entries
      # above) -- it can read false once that modeled countdown runs out
      # even though the stance is genuinely still up in-game. Trust the
      # game's own Active Spells dialog for those specific names instead.
      next nil if UberSuiteTimers.indefinite_spell?(spell)

      [spell.num, spell.name]
    end.compact.sort_by { |_num, name| name }
  rescue StandardError
    []
  end

  def self.missing_spell_command(num)
    return "*tm run #{num}" if macros.key?(num)
    return "*tm run #{num}" if default_action_spell?(num)

    "incant #{num}"
  end

  def self.character_wizard?
    character_profession.to_s.casecmp?("Wizard")
  rescue StandardError
    false
  end

  def self.character_ranger?
    character_profession.to_s.casecmp?("Ranger")
  rescue StandardError
    false
  end

  def self.character_profession
    return nil unless defined?(Lich::Gemstone::Stats)

    if Lich::Gemstone::Stats.respond_to?(:profession)
      Lich::Gemstone::Stats.profession
    elsif Lich::Gemstone::Stats.respond_to?(:prof)
      Lich::Gemstone::Stats.prof
    end
  rescue StandardError
    nil
  end

  def self.reserve_item_spell?(num)
    spell_num = num.to_i
    return false unless RESERVE_ITEM_SPELLS.key?(spell_num)
    return false if spell_num == 509 && character_wizard?

    true
  rescue StandardError
    false
  end

  def self.default_action_spell?(num)
    reserve_item_spell?(num) || (num.to_i == SCROLL_SPELL && !character_ranger?)
  end

  def self.reserve_item?(object, item_regex)
    [object&.name, object&.noun].compact.join(" ") =~ item_regex
  end

  def self.reserve_item_in_slot?(item_regex)
    Array(GameObj.reserve).any? { |object| reserve_item?(object, item_regex) }
  rescue StandardError
    false
  end

  def self.held_reserve_item(item_regex)
    [GameObj.right_hand, GameObj.left_hand].compact.find { |object| reserve_item?(object, item_regex) }
  rescue StandardError
    nil
  end

  def self.refresh_reserve_for_item_action
    dothistimeout(
      "reserve list",
      5,
      /RESERVE|reserved for use in combat|Nothing is currently reserved|You currently have/i
    )
    sleep 0.2
  end

  def self.run_reserve_item_default(num)
    item_regex = RESERVE_ITEM_SPELLS[num.to_i]
    return false unless reserve_item_spell?(num)

    item_name = num.to_i == 1712 ? "small statue" : "white crystal"
    fput "stow all"
    refresh_reserve_for_item_action
    fput "get my #{item_name}" unless reserve_item_in_slot?(item_regex)
    fput "rub my #{item_name}"

    if (item = held_reserve_item(item_regex))
      fput "reserve ##{item.id}"
      return true
    end

    reserve_result = fput "reserve my #{item_name}"
    return true if reserve_result.to_s =~ /You reserve your .* for use in combat\./i

    refresh_reserve_for_item_action
    return true if reserve_item_in_slot?(item_regex)

    unless reserve_item_in_slot?(item_regex)
      fput "stow my #{item_name}" if held_reserve_item(item_regex)
      refresh_reserve_for_item_action
    end

    unless reserve_item_in_slot?(item_regex)
      fput "get my #{item_name}"
      item = held_reserve_item(item_regex)
      fput(item&.id ? "reserve ##{item.id}" : "reserve my #{item_name}")
    end
    true
  rescue StandardError => e
    echo "Timers: #{num} reserve-item action failed (#{e.class}: #{e.message})"
    false
  end

  def self.eloot_setting(name)
    return nil unless defined?(ELoot) && ELoot.respond_to?(:data) && ELoot.data

    settings = ELoot.data.settings
    settings[name] || settings[name.to_s]
  rescue StandardError
    nil
  end

  def self.scroll_container_names
    names = %i[scrollbag scrollsack].map { |key| eloot_setting(key) }
    names += begin
      [Vars.scrollbag, Vars.scrollsack]
    rescue StandardError
      []
    end
    Array(names).flat_map { |value| value.is_a?(Array) ? value : [value] }
                .map { |value| value.to_s.strip }
                .reject(&:empty?)
                .uniq
  rescue StandardError
    []
  end

  def self.scroll_container?(object, configured_name)
    target = configured_name.to_s.strip
    return false if target.empty?

    pattern = Regexp.new(Regexp.escape(target).gsub('\\ ', '\\s+'), Regexp::IGNORECASE)
    [object&.name, object&.noun].compact.any? { |value| value.to_s =~ pattern }
  end

  def self.configured_scroll_containers
    scroll_container_names.filter_map do |configured_name|
      object = configured_name.to_i.to_s == configured_name ? GameObj[configured_name.to_i] : nil
      object ||= GameObj.inv.to_a.find { |item| scroll_container?(item, configured_name) }
      object
    end.uniq { |object| object.id.to_s }
  rescue StandardError
    []
  end

  def self.scroll_object?(object)
    [object&.name, object&.noun, object&.type].compact.join(" ") =~ SCROLL_REGEX
  end

  def self.refresh_scroll_container(container)
    if defined?(ELoot::Inventory) && ELoot::Inventory.respond_to?(:container_contents)
      ELoot::Inventory.container_contents(container)
    elsif defined?(Lich::Util)
      Lich::Util.issue_command(
        "look in ##{container.id}",
        /./,
        /<prompt/,
        include_end: false,
        timeout: 5,
        silent: true,
        usexml: true,
        quiet: true
      )
    end
  rescue StandardError
    nil
  end

  def self.read_scroll(item)
    return [] unless item&.id && defined?(Lich::Util)

    Lich::Util.issue_command(
      "read ##{item.id}",
      /./,
      /<prompt/,
      include_end: false,
      timeout: 5,
      silent: true,
      usexml: true,
      quiet: true
    )
  rescue StandardError
    []
  end

  def self.scroll_contains_spell?(item, spell_num)
    read_scroll(item).any? { |line| line.to_s =~ /\b#{spell_num}\b/ }
  end

  def self.invoke_scroll_spell(item, container: nil)
    if container
      fput "get ##{item.id} from ##{container.id}"
    else
      fput "get ##{item.id}"
    end
    sleep 0.3
    return false unless scroll_contains_spell?(item, SCROLL_SPELL)

    fput "invoke #{SCROLL_SPELL}"
    fput "cast"
    if container
      fput "put ##{item.id} in ##{container.id}"
    else
      fput "reserve ##{item.id}"
    end
    true
  end

  def self.find_606_scroll_in_reserve
    refresh_reserve_for_item_action
    Array(GameObj.reserve).select { |item| scroll_object?(item) }.each do |scroll|
      if invoke_scroll_spell(scroll)
        return true
      end

      fput "reserve ##{scroll.id}"
      refresh_reserve_for_item_action
    end
    false
  end

  def self.find_606_scroll_in_containers
    configured_scroll_containers.each do |container|
      refresh_scroll_container(container)
      contents = Array(GameObj.containers[container.id] || container.contents)
      contents.select { |item| scroll_object?(item) }.each do |scroll|
        if invoke_scroll_spell(scroll, container: container)
          return true
        end

        fput "put ##{scroll.id} in ##{container.id}"
      end
    end
    false
  end

  def self.run_606_default
    return false if character_ranger?
    return true if find_606_scroll_in_reserve
    return true if find_606_scroll_in_containers

    echo "Timers: no scroll containing spell #{SCROLL_SPELL} found in reserve or configured scroll containers"
    true
  rescue StandardError => e
    echo "Timers: #{SCROLL_SPELL} scroll action failed (#{e.class}: #{e.message})"
    false
  end
end

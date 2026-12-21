# Timers: item bonuses, Rage Armor and totals.

module UberSuiteTimers
  # Splits "<name> <text>" (no separator) into [name, text] by matching
  # the longest known/currently-active name that prefixes rest, so
  # *tm setbonus doesn't need an explicit "|" as long as the buff is
  # currently showing in the panel (or was tracked/set before). Requires
  # a word boundary right after the matched name (whitespace, comma, or
  # end of string) so "Bulwark" can't wrongly match inside "Bulwark of
  # Souls". Returns nil if nothing known prefixes rest.
  def self.split_name_and_text(rest)
    known_entry_names.uniq.sort_by { |n| -n.length }.each do |candidate|
      next unless rest.downcase.start_with?(candidate.downcase)

      remainder = rest[candidate.length..-1].to_s
      next unless remainder.empty? || remainder[0] =~ /[\s,]/

      return [candidate, remainder.strip]
    end
    nil
  rescue StandardError
    nil
  end

  # *tm enchant <N> -- the wielded weapon's total enchant bonus. Lich has
  # no way to read this off the item itself, so it's set once by hand and
  # reused by Item Supercharger's own formula below (half of it, as Phys
  # AS) until changed again (e.g. after swapping weapons).
  def self.set_weapon_enchant!(value)
    settings = load_window_settings
    self.weapon_enchant = value.to_i
    settings["timers"]["weapon_enchant"] = weapon_enchant
    save_window_settings(settings)
    weapon_enchant
  end

  # *tm zelnorn <N> -- a Zelnorn (or similar) set bonus with no formula
  # Lich can compute on its own, added flat and equally to BOTH bAS and
  # pAS in Grand Totals until changed again.
  def self.set_zelnorn_bonus!(value)
    settings = load_window_settings
    self.zelnorn_bonus = value.to_i
    settings["timers"]["zelnorn_bonus"] = zelnorn_bonus
    save_window_settings(settings)
    zelnorn_bonus
  end

  # *tm gemstone <name> <text> -- a named, always-on character-level
  # bonus (gemstones, set bonuses, anything else with no formula Lich can
  # compute) added to Grand Totals unconditionally, same idea as
  # *tm zelnorn but multiple can coexist since each is keyed by its own
  # name. <text> is parsed the same "N label[, N label...]" way as
  # bonus_summary's own output (see BONUS_LINE_RE) when folding it into
  # Grand Totals.
  def self.set_gemstone!(name, text)
    settings = load_window_settings
    self.gemstones = gemstones.merge(UberSuiteTimers.key(name) => { "name" => name.to_s.strip, "text" => text.to_s.strip })
    settings["timers"]["gemstones"] = gemstones
    save_window_settings(settings)
  end

  def self.clear_gemstone!(name)
    key = UberSuiteTimers.key(name)
    return false unless gemstones.key?(key)

    settings = load_window_settings
    self.gemstones = gemstones.reject { |k, _v| k == key }
    settings["timers"]["gemstones"] = gemstones
    save_window_settings(settings)
    true
  end

  # Abbreviation shown for each effect-list.xml bonus type in the *tm
  # bonuses sub-line -- lifted directly from bonuses.lic's own labels
  # (";bonuses"), so the codes read the same in both places: bAS/pAS,
  # bDS/pDS, elemCS/mentCS/spirCS/sorcCS, elemTD/mentTD/spirTD/sorcTD,
  # str, dodge, con, health, CM, UAF, AsG. damagefactor/block are percent
  # values (see bonus_summary below) rather than flat +N, same as there.
  BONUS_ABBREVIATIONS = {
    "bolt-as"           => "bAS",
    "physical-as"       => "pAS",
    "elemental-cs"      => "elemCS",
    "mental-cs"         => "mentCS",
    "sorcerer-cs"       => "sorcCS",
    "spirit-cs"         => "spirCS",
    "cs"                => "CS",
    "bolt-ds"           => "bDS",
    "physical-ds"       => "pDS",
    "elemental-td"      => "elemTD",
    "mental-td"         => "mentTD",
    "sorcerer-td"       => "sorcTD",
    "spirit-td"         => "spirTD",
    "dodging"           => "dodge",
    "block"             => "block",
    "asg"               => "AsG",
    "damagefactor"      => "DF",
    "unarmed-af"        => "UAF",
    "fof-offset"        => "FoF offset",
    "combatmaneuvers"   => "CM",
    "stamina-reduction" => "stamRed",
    "constitution"      => "con",
    "strength"          => "str",
    "health"            => "health"
  }.freeze

  # bolt-as/physical-as/etc. render as "+N label"; damagefactor and block
  # are percentages and render as "N% label", matching bonuses.lic.
  PERCENT_BONUS_TYPES = %w[damagefactor block].freeze

  # -- Rage Armor tracking (self-contained -- no ragetracker.lic needed) -----
  #
  # Mirrors ragetracker.lic's own detection: the "rage ignites"/"as the
  # rage within surges" line doesn't carry the damage amount itself, so a
  # short rolling buffer of recent lines is kept to find the "N points of
  # damage!" line that triggered it. Each proc adds its own 30-second,
  # capped-at-50-total AS bonus, same numbers ragetracker.lic used.
  RAGE_TRIGGER_RE   = /rage ignites within you|your .*? as the rage within surges/i.freeze
  RAGE_DAMAGE_RE    = /(\d+) points? of damage!/i.freeze
  RAGE_BUFF_SECONDS = 30
  RAGE_CAP          = 50
  RAGE_LINE_BUFFER_SIZE = 5

  def self.rage_line_buffer
    @rage_line_buffer ||= []
  end

  def self.rage_buffs
    @rage_buffs ||= []
  end

  # Called on every incoming game line (see the DownstreamHook near the
  # bottom of this script).
  def self.rage_observe(line)
    buffer = rage_line_buffer
    buffer << line
    buffer.shift while buffer.length > RAGE_LINE_BUFFER_SIZE

    return unless line =~ RAGE_TRIGGER_RE

    recent_damage = buffer.reverse.find { |prev| prev =~ RAGE_DAMAGE_RE }
    return unless recent_damage

    damage = recent_damage.match(RAGE_DAMAGE_RE)[1].to_i
    rage_buffs << { bonus: damage, end_time: Time.now.to_i + RAGE_BUFF_SECONDS }
  rescue StandardError
    nil
  end

  # Current Rage Armor bonus (Physical AS only), capped at 50 same as
  # ragetracker.lic. Purges expired procs as a side effect.
  def self.rage_bonus
    now = Time.now.to_i
    rage_buffs.reject! { |b| now > b[:end_time] }
    [rage_buffs.sum { |b| b[:bonus] }, RAGE_CAP].min
  rescue StandardError
    0
  end

  # Seconds until the combined bonus fully decays -- the latest end_time
  # among active procs, not the soonest (each expires independently and
  # the total only drops as each one falls off).
  def self.rage_seconds_left
    return 0 if rage_buffs.empty?

    [rage_buffs.map { |b| b[:end_time] }.max - Time.now.to_i, 0].max
  rescue StandardError
    0
  end

  # Brine of the Rusalka (weapon flare, "Salty" cooldown) -- +10 AS/+6 CS
  # PER TARGET the wave knocks down, so unlike Surge of Blessings the
  # magnitude isn't encoded anywhere in the buff name itself; it has to be
  # counted from the room text when the wave actually fires. Watched via
  # rusalka_observe (called from the DownstreamHook near the bottom of
  # this script) rather than anything Effects::*/Spell.active exposes.
  #
  # RUSALKA_KNOCKDOWN_RE is a best-effort guess at the per-target knockdown
  # line's wording (exact text not confirmed against a live multi-target
  # proc) -- if it undercounts in practice, *tm setbonus Brine of the
  # Rusalka|... overrides it entirely.
  #
  # Confirmed against a live multi-target proc transcript:
  #   Strong currents tug at a stunted halfling bloodspeaker, pulling her
  #   about in an attempt to roll over her.
  #   [SMR result: 125 (Open d100: 36)]
  #   Succumbing to the force of the tidal wave, a stunted halfling
  #   bloodspeaker is thrown to the ground.
  #   Strong currents tug at an immense gold-bristled hinterboar, ...
  #   Succumbing to the force of the tidal wave, an immense gold-bristled
  #   hinterboar is thrown to the ground.
  #   Beads of saltwater cling to your skin, bolstering you with their
  #   briny presence.
  # -- one "tug" + "succumbing" pair per target actually knocked down, then
  # a single "beads of saltwater" line once the whole wave has resolved
  # and the buff is actually granted. Using that grant line to close the
  # count out is far more precise than guessing a fixed timeout.
  RUSALKA_TRIGGER_RE   = /Strong currents tug at .+?, pulling .+? about in an attempt to roll over/i.freeze
  RUSALKA_KNOCKDOWN_RE = /Succumbing to the force of the tidal wave, .+? is thrown to the ground/i.freeze
  RUSALKA_GRANT_RE     = /Beads of saltwater cling to your skin, bolstering you with their briny presence/i.freeze
  RUSALKA_WINDOW_SECONDS = 5.0 # safety cap only, in case the grant line is somehow missed
  RUSALKA_BUFF_SECONDS   = 10

  def self.rusalka_state
    @rusalka_state ||= { counting: false, count: 0, window_ends_at: 0.0, target_count: 0, expires_at: 0.0 }
  end

  # Called on every incoming game line (see the DownstreamHook near the
  # bottom of this script). Opens a counting window on the first "tug" of
  # a new wave, tallies each confirmed knockdown, and closes the window
  # the moment the buff-grant line itself arrives (with a timeout as a
  # fallback in case that line is ever missed).
  def self.rusalka_observe(line)
    state = rusalka_state
    now = Time.now.to_f

    if line =~ RUSALKA_TRIGGER_RE
      unless state[:counting]
        state[:counting] = true
        state[:count] = 0
        state[:window_ends_at] = now + RUSALKA_WINDOW_SECONDS
      end
      return
    end

    return unless state[:counting]

    if line =~ RUSALKA_KNOCKDOWN_RE
      state[:count] += 1
      return
    end

    return unless line =~ RUSALKA_GRANT_RE

    state[:counting] = false
    if state[:count] > 0
      state[:target_count] = state[:count]
      state[:expires_at] = now + RUSALKA_BUFF_SECONDS
    end
  rescue StandardError
    nil
  end

  # Fallback close-out if the grant line was somehow missed and the
  # window timeout elapsed instead -- normally rusalka_observe already
  # closes things out via RUSALKA_GRANT_RE before this ever applies.
  def self.rusalka_finalize_if_ready
    state = rusalka_state
    return unless state[:counting]
    return if Time.now.to_f <= state[:window_ends_at]

    state[:counting] = false
    if state[:count] > 0
      state[:target_count] = state[:count]
      state[:expires_at] = Time.now.to_f + RUSALKA_BUFF_SECONDS
    end
  rescue StandardError
    nil
  end

  def self.rusalka_target_count
    rusalka_finalize_if_ready
    state = rusalka_state
    return 0 if state[:expires_at] <= Time.now.to_f

    state[:target_count]
  rescue StandardError
    0
  end

  # Regex => lambda(MatchData) table for buffs whose bonus is known but
  # never carries effect-list.xml data (item flares/procs, not spells).
  # Checked in order; the first match wins. A lambda returning nil/empty
  # falls through to the normal Spell[]-based lookup below.
  NAME_BONUS_PROCS = {
    # Surge of Blessings -- Spiritual Lore: Blessings weapon flare. Each
    # active stack (the game shows the count in the name, "(N)", 1-3) is
    # worth +10 AS/+6 CS; 10s duration per stack, 3s cooldown between new
    # stacks stacking up to 3 concurrent. Uses "bAS"/"pAS" (both, same
    # value) rather than a bare "AS" -- a label bonus_totals/Grand Totals
    # doesn't recognize as any of the tracked types never gets summed
    # into anything, it just silently sits in its own orphan bucket.
    /\ASurge of Blessings(?:\s*\((\d+)\))?\z/i => lambda do |m|
      stacks = (m[1] || 1).to_i
      "#{10 * stacks} bAS, #{10 * stacks} pAS, #{6 * stacks} CS"
    end,

    # Crushing Dread -- each active stack (shown in the effect name as
    # "Crushing Dread (N)") imposes -5 physical AS and -3 CS.
    /\ACrushing Dread(?:\s*\((\d+)\))?\z/i     => lambda do |m|
      stacks = (m[1] || 1).to_i
      "-#{5 * stacks} pAS, -#{3 * stacks} CS"
    end,

    # Item Supercharger (9084) -- grants Physical AS equal to half the
    # wielded weapon's total enchant bonus, rounded DOWN (player-
    # confirmed against live numbers -- an odd enchant does not round up)
    # per the item's own loresong text. That enchant value isn't readable
    # from game data, so it's set once with *tm enchant <N> and reused
    # here.
    /\A(?:9084\s+)?Item Supercharger\z/i       => lambda do |_m|
      enchant = UberSuiteTimers.weapon_enchant
      enchant.zero? ? nil : "#{enchant / 2} pAS"
    end,

    # Enh. Strength -- enhancive Strength item, "Enh. Strength (+N)".
    # Strength converts to Physical AS at 1 AS per 2 points of bonus.
    /\AEnh\.?\s*Strength\s*\(\+?(\d+)\)\z/i    => lambda do |m|
      as = m[1].to_i / 2
      as.zero? ? nil : "#{as} pAS"
    end,

    # Brine of the Rusalka -- +10 AS/+6 CS per target knocked down by the
    # wave, counted live (see rusalka_observe above). 0 targets counted
    # (e.g. the buff is up but the knockdown line didn't match) falls
    # through to the plain Spell[] lookup, which will find nothing either
    # and correctly show no sub-line rather than a false "0 AS".
    /\ABrine of the Rusalka\z/i                => lambda do |_m|
      targets = UberSuiteTimers.rusalka_target_count
      targets.zero? ? nil : "#{10 * targets} bAS, #{10 * targets} pAS, #{6 * targets} CS"
    end,

    # Mystic Resonance doubles the configured Mystic Tattoo stat and skill
    # bonuses for the duration of the effect. The configured values are
    # rendered as the normal bonus labels and flow through bonus_totals.
    /\AMystic Resonance\z/i                    => lambda do |_m|
      UberSuiteTimers.mystic_tattoo_resonance_bonus_summary
    end,

    # Camouflage (608) -- +30 AS applies to the next melee or bolt attack,
    # and +18 Spiritual CS applies to the next warding spell. Hiding and
    # other utility effects are intentionally omitted from the summary.
    /\A(?:608\s+)?Camouflage\z/i               => lambda do |_m|
      "30 bAS, 30 pAS, 18 spirCS"
    end,

    # Elemental Targeting (425) -- effect-list.xml's own formula
    # ([25+((Spells.minorelemental-25)/2),50].min for bolt-as/physical-
    # as/elemental-cs, that /2 for sorcerer-cs) assumes you actually
    # trained the Minor Elemental circle. Knowing it via a Scroll of
    # Knowledge instead grants the spell at its baseline (as if ranks ==
    # 25) rather than being penalized for having 0 real ranks in that
    # circle -- player-confirmed live: 0 real ranks should show 25 bAS/
    # 25 pAS, not the formula's own under-scaled 12/12. Reuses the exact
    # same formula with ranks floored at 25, so this only overrides
    # anything while under-ranked and stops applying the moment real
    # Minor Elemental training reaches 25 on its own.
    /\AElemental Targeting\z/i                 => lambda do |_m|
      ranks = defined?(Lich::Gemstone::Spells) ? Lich::Gemstone::Spells.minorelemental.to_i : 25
      next nil if ranks >= 25

      # Formula floors ranks at 25 -> [25+((25-25)/2),50].min == 25 flat.
      bas = 25
      "#{bas} bAS, #{bas} pAS, #{bas} elemCS, #{bas / 2} sorcCS"
    end,

    # Thrill of Adventure -- not in effect-list.xml (no formula Lich can
    # read), so hardcoded from the user-reported flat bonuses: +15 AS/+15
    # DS across both bolt and physical, +15 UDF, +15 UAF, +10 CS/+10 TD
    # across all four schools. The +15 UAF is per the user only confirmed
    # while Guarded; shown unconditionally (not stance-gated) since it's
    # unconfirmed whether it also applies in Offensive -- revisit if that
    # turns out to matter.
    /\AThrill of Adventure\z/i                 => lambda do |_m|
      "15 bAS, 15 pAS, 15 bDS, 15 pDS, 15 UDF, 15 UAF, " \
        "10 elemCS, 10 mentCS, 10 sorcCS, 10 spirCS, " \
        "10 elemTD, 10 mentTD, 10 sorcTD, 10 spirTD"
    end
  }.freeze

  # "10 bDS, 5 elemTD, 8 sorcTD" style summary of every nonzero bonus a
  # spell grants -- same "value label" order and abbreviations as
  # bonuses.lic's own ";bonuses" output, no "+" on positive values (a
  # negative value's own "-" still shows, e.g. Spirit Barrier's
  # "-29 pAS, 29 bDS, 29 pDS"). Returns nil if name isn't a real spell or
  # has no bonus right now (a formula-based bonus can evaluate to 0
  # depending on current ranks/gear, same as combat_classification's own
  # "net positive" check).
  # Checks, in order: a user-pinned *tm setbonus override, the known
  # item-proc table above, the synthetic Rage Armor row, then falls back
  # to the normal spell-bonus lookup.
  def self.bonus_summary(name)
    if (manual = manual_bonuses[UberSuiteTimers.key(name)]) && !manual.empty?
      return manual
    end

    NAME_BONUS_PROCS.each do |pattern, formatter|
      next unless (match = name.to_s.match(pattern))

      result = formatter.call(match)
      return result if result && !result.empty?
    end

    return "#{UberSuiteTimers.rage_bonus} pAS" if name == "Rage Armor" && UberSuiteTimers.rage_bonus.positive?

    spell = UberSuiteTimers.spell_lookup(name)
    return nil unless spell

    # Patron's Blessing (1611) reports its bonus as Combat Maneuvers, but
    # only half of that value contributes to physical AS. Integer division
    # intentionally rounds down, matching the in-game calculation.
    if spell.num.to_i == 1611
      cman = spell.combatmaneuvers.to_i
      pas = cman / 2
      return pas.positive? ? "#{pas} pAS, #{cman} CM" : nil
    end

    parts = spell._bonus.keys.filter_map do |bonus_type|
      value = UberSuiteTimers.spell_bonus(spell, bonus_type)
      next if value.zero?

      label = BONUS_ABBREVIATIONS[bonus_type] || bonus_type
      PERCENT_BONUS_TYPES.include?(bonus_type) ? "#{value}% #{label}" : "#{value} #{label}"
    end

    parts.empty? ? nil : parts.join(", ")
  rescue StandardError
    nil
  end

  # -- *tm totals -----------------------------------------------------------
  #
  # Two sections, both rendered at the very bottom of the panel (see
  # build_dialog), each row individually hideable with the same red
  # triangle/*tm ignore mechanism as every other row:
  #
  #   1. "Total <label>" -- every "N label" pair bonus_summary would show
  #      for every currently active, non-ignored Spell/Buff/Debuff, summed
  #      by label. This is the same data *tm bonuses already displays per
  #      row -- these totals just add it up across everything at once,
  #      including manual *tm setbonus text (best-effort parse; freeform
  #      text that doesn't read as "<number> <label>" won't be picked up).
  #   2. "Grand Total <label>" -- the same totals from (1), PLUS current
  #      stat and weapon-skill bonuses straight from Lich::Gemstone::
  #      Stats/Skills (the same core data ;skill and ;stats read from
  #      Infomon): STR's stat bonus into pAS, DEX's stat bonus into bAS,
  #      every weapon skill's bonus (Edged/Blunt/Two-Handed/Polearm/
  #      Ranged/Thrown/Brawling) into pAS, Spell Aiming's into bAS, and
  #      half your Combat Maneuvers ranks into pAS. Shown as its own
  #      grand-total section rather than replacing (1), so it's still
  #      clear how much of the total is coming from active buffs versus
  #      your own character. Only STR/DEX and weapon skills are folded
  #      in -- the other 8 stats don't have a single reliable AS/DS/CS/TD
  #      role to fold into (which one applies depends on weapon type/
  #      stance/spell), so they're left out rather than guessed at.

  # [name, duration, duration_secs] triples for everything that could
  # currently be contributing a bonus -- every NORMAL_CATEGORIES entry
  # except Cooldowns (not currently active), deduped and ignore-filtered
  # the same way category_entries is, but *not* excluding anything pulled
  # into a bucket category (unlike category_entries, totals need every
  # active source regardless of which section it displays under).
  def self.totals_source_entries
    entries = (NORMAL_CATEGORIES - [:cooldowns]).flat_map { |c| UberSuiteTimers.raw_category_entries(c) }
    entries = entries.group_by { |name, _duration, _secs| UberSuiteTimers.key(name) }
                     .map { |_key, group| group.max_by { |_name, _duration, secs| secs } }
    entries.reject { |name, _duration, _secs| UberSuiteTimers.ignored.include?(UberSuiteTimers.key(name)) }
  rescue StandardError
    []
  end

  # "166 bDS, 171 pDS" -> {"bDS" => 166, "pDS" => 171}, summed across every
  # source in totals_source_entries. Tolerant of both "+N label"/"N label"
  # (bonus_summary's own output) and "N% label" (damagefactor/block).
  BONUS_LINE_RE = /([+-]?\d+)%?\s+([A-Za-z][\w.]*(?:\s[A-Za-z][\w.]*)?)/.freeze

  def self.bonus_totals
    totals = Hash.new(0)
    totals_source_entries.each do |name, _duration, _secs|
      summary = bonus_summary(name)
      next unless summary

      summary.scan(BONUS_LINE_RE) { |value, label| totals[label] += value.to_i }
    end
    totals
  rescue StandardError
    {}
  end

  # Weapon skills that feed Physical AS when you're actually wielding that
  # weapon type. Spell Aiming feeds Bolt AS instead (bolt/ranged spell
  # attacks), so it's kept separate below.
  MELEE_SKILL_METHODS = %i[edged_weapons blunt_weapons two_handed_weapons polearm_weapons ranged_weapons thrown_weapons brawling].freeze
  MYSTIC_TATTOO_STATS = %i[strength constitution dexterity agility discipline aura logic intuition wisdom influence].freeze
  MYSTIC_TATTOO_RESONANCE_NAME = "Mystic Resonance"

  def self.normalize_mystic_tattoo_token(value)
    value.to_s.downcase.gsub(/[^a-z0-9]/, "")
  end

  def self.mystic_tattoo_stat_key(value)
    aliases = { "str" => :strength, "con" => :constitution, "dex" => :dexterity,
                "agi" => :agility, "dis" => :discipline, "aur" => :aura,
                "log" => :logic, "int" => :intuition, "wis" => :wisdom,
                "inf" => :influence }
    token = normalize_mystic_tattoo_token(value)
    aliases[token] || MYSTIC_TATTOO_STATS.find { |stat| normalize_mystic_tattoo_token(stat) == token }
  end

  def self.mystic_tattoo_skill_key(value)
    token = normalize_mystic_tattoo_token(value)
    skills = if defined?(Lich::Gemstone::Enhancive::BONUS_SKILLS)
               Lich::Gemstone::Enhancive::BONUS_SKILLS
             else
               (MELEE_SKILL_METHODS + [:combat_maneuvers, :spell_aiming]).uniq
             end
    skills.find { |skill| normalize_mystic_tattoo_token(skill) == token }
  end

  def self.mystic_tattoo_resonance_active?
    return false unless defined?(Effects::Buffs)

    Effects::Buffs.active?(MYSTIC_TATTOO_RESONANCE_NAME) ||
      Effects::Buffs.to_h.keys.any? { |key| key.to_s.casecmp(MYSTIC_TATTOO_RESONANCE_NAME).zero? }
  rescue StandardError
    false
  end

  def self.mystic_tattoo_stat_value
    mystic_tattoo.is_a?(Hash) ? mystic_tattoo["stat_bonus"].to_i : 0
  end

  def self.mystic_tattoo_stat_bonus
    mystic_tattoo_stat_value / 2
  end

  def self.mystic_tattoo_skill_bonus
    mystic_tattoo.is_a?(Hash) ? mystic_tattoo["skill_bonus"].to_i : 0
  end

  def self.mystic_tattoo_stat
    key = mystic_tattoo.is_a?(Hash) ? mystic_tattoo["stat"] : nil
    mystic_tattoo_stat_key(key)
  end

  def self.mystic_tattoo_skill
    key = mystic_tattoo.is_a?(Hash) ? mystic_tattoo["skill"] : nil
    mystic_tattoo_skill_key(key)
  end

  def self.set_mystic_tattoo!(stat_bonus, stat, skill_bonus, skill)
    stat_key = mystic_tattoo_stat_key(stat)
    skill_key = mystic_tattoo_skill_key(skill)
    allowed_bonuses = [2, 4, 6, 8, 10]
    stat_bonus = stat_bonus.to_i
    skill_bonus = skill_bonus.to_i
    return false unless stat_key && skill_key && allowed_bonuses.include?(stat_bonus) && allowed_bonuses.include?(skill_bonus)

    settings = load_window_settings
    self.mystic_tattoo = {
      "stat"        => stat_key.to_s,
      "stat_bonus"  => stat_bonus,
      "skill"       => skill_key.to_s,
      "skill_bonus" => skill_bonus
    }
    settings["timers"]["mystic_tattoo"] = mystic_tattoo
    save_window_settings(settings)
    true
  end

  def self.clear_mystic_tattoo!
    settings = load_window_settings
    self.mystic_tattoo = { "stat" => "", "stat_bonus" => 0, "skill" => "", "skill_bonus" => 0 }
    settings["timers"]["mystic_tattoo"] = mystic_tattoo
    save_window_settings(settings)
    true
  end

  def self.mystic_tattoo_resonance_bonus_summary
    parts = []
    stat_bonus = mystic_tattoo_stat_bonus

    case mystic_tattoo_stat
    when :strength
      parts << "#{stat_bonus} pAS" unless stat_bonus.zero?
    when :dexterity
      parts << "#{stat_bonus} bAS" unless stat_bonus.zero?
    when :aura
      parts << "#{stat_bonus} elemCS" unless stat_bonus.zero?
      sorc_bonus = (stat_bonus / 2.0).round
      parts << "#{sorc_bonus} sorcCS" unless sorc_bonus.zero?
    when :wisdom
      parts << "#{stat_bonus} spirCS" unless stat_bonus.zero?
      sorc_bonus = (stat_bonus / 2.0).round
      parts << "#{sorc_bonus} sorcCS" unless sorc_bonus.zero?
    when :logic
      parts << "#{stat_bonus} mentCS" unless stat_bonus.zero?
    end

    skill_bonus = mystic_tattoo_skill_bonus
    unless skill_bonus.zero?
      case mystic_tattoo_skill
      when *MELEE_SKILL_METHODS
        parts << "#{skill_bonus} pAS"
      when :spell_aiming
        parts << "#{skill_bonus} bAS"
      when :combat_maneuvers
        cman_bonus = (skill_bonus / 2.0).round
        parts << "#{cman_bonus} pAS" unless cman_bonus.zero?
      end
    end

    parts.empty? ? nil : parts.join(", ")
  rescue StandardError
    nil
  end

  # {"pAS" => N, "bAS" => N} -- STR's live stat bonus, every weapon
  # skill's live bonus, Combat Maneuvers' half-ranks contribution, and
  # your *tm enchant weapon-enchant contribution. Used only to build the
  # Grand Total section in totals_entries -- never displayed as its own
  # rows.
  #
  # IMPORTANT (confirmed against a live *tm totalscheck vs the game's own
  # numbers): Infomon's trained values -- Skills.<skill> and
  # Stats.<stat>.enhanced.bonus -- already reflect enhancive items AND
  # ascension ranks baked in by the game itself (the "skill"/"info"
  # commands report your final effective number, not a trained-only
  # figure). Do NOT add Lich::Gemstone::Enhancive or ::Ascension values
  # on top of these -- that double-counts. Hand-verified: Skills.to_bonus
  # on a live blunt_weapons trained value of 205 (which already includes
  # that character's ascension + enhancive ranks) came out to exactly the
  # 305 pAS the player confirmed from their own in-game numbers.
  def self.character_bonus_contributions
    totals = Hash.new(0)

    if defined?(Lich::Gemstone::Stats)
      totals["pAS"] += Lich::Gemstone::Stats.strength.enhanced.bonus.to_i
      totals["bAS"] += Lich::Gemstone::Stats.dexterity.enhanced.bonus.to_i
    end

    if defined?(Lich::Gemstone::Skills)
      MELEE_SKILL_METHODS.each do |method|
        ranks = Lich::Gemstone::Skills.send(method).to_i
        next if ranks.zero?

        totals["pAS"] += Lich::Gemstone::Skills.to_bonus(ranks).to_i
      end

      aim_ranks = Lich::Gemstone::Skills.spell_aiming.to_i
      totals["bAS"] += Lich::Gemstone::Skills.to_bonus(aim_ranks).to_i unless aim_ranks.zero?

      # Combat Maneuvers -- half your total ranks add directly to
      # Physical AS (not run through the weapon-skill curve; a separate,
      # well-documented GS4 mechanic). Player-confirmed formula.
      cman_ranks = Lich::Gemstone::Skills.combat_maneuvers.to_i
      totals["pAS"] += (cman_ranks / 2.0).round unless cman_ranks.zero?
    end

    # *tm enchant -- your weapon's own enchant bonus adds its FULL value
    # to pAS unconditionally (a weapon's enchant level is a standing
    # property of the weapon, not something tied to a buff). Item
    # Supercharger is a separate, conditional +half-of-that on top, ONLY
    # while it's actually active -- that half is handled entirely by the
    # NAME_BONUS_PROCS "Item Supercharger" entry above and bonus_totals,
    # which already only count it when that buff is currently showing, so
    # it is NOT added again here (that would double it while active and
    # wrongly grant it while inactive).
    totals["pAS"] += UberSuiteTimers.weapon_enchant if UberSuiteTimers.weapon_enchant.positive?

    # *tm zelnorn -- flat set bonus, equally to both bAS and pAS.
    if UberSuiteTimers.zelnorn_bonus.positive?
      totals["bAS"] += UberSuiteTimers.zelnorn_bonus
      totals["pAS"] += UberSuiteTimers.zelnorn_bonus
    end

    # *tm gemstone -- every named always-on bonus, parsed the same way
    # bonus_totals parses bonus_summary text.
    UberSuiteTimers.gemstones.each_value do |gem|
      gem["text"].to_s.scan(BONUS_LINE_RE) { |value, label| totals[label] += value.to_i }
    end

    totals
  rescue StandardError
    {}
  end

  # Casting Strength, per gswiki.play.net/Casting_strength:
  #   CS = (Level x 3) + round(Primary Circle bonus)
  #        + ceiling(Secondary Circle A bonus) + ceiling(Secondary Circle B bonus)
  #        + round(Stat bonus) + round(Spell effects)
  #
  # Circle -> casting stat, per that same page:
  #   Aura:    Wizard Base, Bard Base, Minor/Major Elemental
  #   Wisdom:  Cleric Base, Empath Base, Ranger Base, Minor/Major Spirit
  #   Logic:   Minor Mental
  #   Aura+Wisdom avg: Sorcerer Base
  # Paladin Base isn't listed on that page; Wisdom is used here as the
  # best-supported guess (Paladin spells are conventionally Wisdom-keyed
  # in GS4) -- flag this if a live Grand Total CS row comes out wrong for
  # a Paladin.
  #
  # CS_CIRCLE_STAT keys are Lich::Gemstone::Spells.get_circle_name numbers;
  # CS_CIRCLE_METHOD maps each to the Spells method that returns its rank.
  CS_CIRCLE_STAT = {
    1 => :wisdom, 2 => :wisdom, 3 => :wisdom, 4 => :aura, 5 => :aura,
    6 => :wisdom, 7 => %i[aura wisdom], 9 => :aura, 10 => :aura,
    11 => :wisdom, 12 => :logic, 16 => :wisdom
  }.freeze
  CS_CIRCLE_METHOD = {
    1 => :minor_spiritual, 2 => :major_spiritual, 3 => :cleric, 4 => :minor_elemental,
    5 => :major_elemental, 6 => :ranger, 7 => :sorcerer, 9 => :wizard, 10 => :bard,
    11 => :empath, 12 => :minor_mental, 16 => :paladin
  }.freeze
  # Grand Total row label per circle -- short minor/major abbreviations
  # for the circles that split that way, otherwise grouped by casting
  # stat under the same elemCS/spirCS/sorcCS names bonus_totals already
  # uses (never "mentCS" here -- no base circle uses plain Logic; Minor/
  # Major Mental always use minM/majM instead). Multiple base circles
  # sharing a label (Wizard/Bard -> elemCS; Cleric/Ranger/Empath/Paladin
  # -> spirCS) is the same "most characters only have ranks in their own
  # profession's circles" reasoning as casting_strength_for's secondary-
  # circle scoping -- if a character genuinely has ranks in two of them,
  # their CS totals are summed under that shared label rather than shown
  # as two separate rows.
  CS_CIRCLE_LABEL = {
    1 => "minS", 2 => "majS", 3 => "spirCS", 4 => "minE", 5 => "majE",
    6 => "spirCS", 7 => "sorcCS", 9 => "elemCS", 10 => "elemCS",
    11 => "spirCS", 12 => "minM", 16 => "spirCS"
  }.freeze
  # The wiki's Stat-bonus table is written in terms of the CS "flavor"
  # each circle uses (elemental/spiritual/mental/sorcerer), which is
  # exactly what bonus_totals' own labels (elemCS/spirCS/mentCS/sorcCS --
  # same BONUS_LINE_RE-parsed totals feeding *tm totals) already track
  # from active buffs/spells (Elemental Targeting, etc.) -- reused
  # directly here as the formula's "Spell effects" term instead of
  # re-deriving it.
  CS_STAT_EFFECTS_LABEL = { aura: "elemCS", wisdom: "spirCS", logic: "mentCS" }.freeze

  def self.cs_circle_rank(circle)
    method = CS_CIRCLE_METHOD[circle]
    return 0 unless method && defined?(Lich::Gemstone::Spells)

    Lich::Gemstone::Spells.send(method).to_i
  rescue StandardError
    0
  end

  # Real level + *tm trandest's phantom-level bonus (+1 per rank, 0-10).
  # Used for every level-dependent piece of the CS formula (base, and the
  # primary/secondary tier boundaries), matching the user: a character
  # with trandest rank 1 is treated as level 101 throughout, not just for
  # the Level*3 base term.
  def self.cs_effective_level
    return 0 unless defined?(Lich::Gemstone::Stats)

    Lich::Gemstone::Stats.level.to_i + trandest_rank.to_i
  rescue StandardError
    0
  end

  def self.cs_primary_bonus(rank, level)
    return 0.0 if rank <= 0 || level <= 0

    remaining = rank
    total = 0.0
    [[level, 1.0], [20, 0.75], [40, 0.5], [40, 0.25], [Float::INFINITY, 0.125]].each do |width, rate|
      take = [remaining, width].min
      total += take * rate
      remaining -= take
      break if remaining <= 0
    end
    total
  end

  def self.cs_secondary_bonus(rank, level)
    return 0.0 if rank <= 0 || level <= 0

    two_thirds = (2 * level) / 3
    remaining = rank
    total = 0.0
    [[two_thirds, 0.333], [level - two_thirds, 0.111], [Float::INFINITY, 0.05]].each do |width, rate|
      take = [remaining, width].min
      total += take * rate
      remaining -= take
      break if remaining <= 0
    end
    total
  end

  def self.cs_stat_bonus(stat)
    return 0 unless defined?(Lich::Gemstone::Stats)

    if stat.is_a?(Array)
      (stat.sum { |s| Lich::Gemstone::Stats.send(s).enhanced.bonus.to_i } / stat.length.to_f)
    else
      Lich::Gemstone::Stats.send(stat).enhanced.bonus.to_i
    end
  rescue StandardError
    0
  end

  def self.cs_spell_effects_bonus(stat)
    totals = bonus_totals
    flavor_label = stat.is_a?(Array) ? "sorcCS" : CS_STAT_EFFECTS_LABEL[stat]

    # A bare CS bonus has no spell-circle flavor attached to it. Treat it as
    # applying equally to elemental, mental, spiritual, and sorcerer CS.
    totals[flavor_label].to_i + totals["CS"].to_i
  end

  # Casting Strength with `primary_circle` as the spell circle being
  # cast -- every OTHER circle the character has any rank in (not just
  # ones belonging to the same profession) counts as a secondary circle.
  # This is a deliberate generalization of the wiki formula's literal
  # "Secondary Circle A/B" (exactly two slots): most characters only ever
  # have ranks in the small handful of circles their own profession
  # trains anyway, so summing every other trained circle lands on the
  # same result as the two-slot version for the common case, without
  # hardcoding a profession -> circle-list table this page didn't
  # actually provide. Flag it if a profession with 3+ relevant non-primary
  # circles (or unusual multi-circle access) comes out too high.
  def self.casting_strength_for(primary_circle)
    return nil unless CS_CIRCLE_STAT.key?(primary_circle)
    return nil unless defined?(Lich::Gemstone::Stats)

    level = cs_effective_level
    return nil if level <= 0

    stat = CS_CIRCLE_STAT[primary_circle]
    primary_rank = cs_circle_rank(primary_circle)

    secondary_total = 0
    CS_CIRCLE_STAT.each_key do |circle|
      next if circle == primary_circle

      rank = cs_circle_rank(circle)
      next if rank.zero?

      secondary_total += cs_secondary_bonus(rank, level).ceil
    end

    base = level * 3
    primary_bonus = cs_primary_bonus(primary_rank, level).round
    stat_bonus = cs_stat_bonus(stat).round
    effects_bonus = cs_spell_effects_bonus(stat).round

    {
      total: base + primary_bonus + secondary_total + stat_bonus + effects_bonus,
      base: base,
      primary_rank: primary_rank,
      primary_bonus: primary_bonus,
      secondary_total: secondary_total,
      stat: stat,
      stat_bonus: stat_bonus,
      effects_bonus: effects_bonus
    }
  rescue StandardError
    nil
  end

  # {"minE" => total, "spirCS" => total, ...} (CS_CIRCLE_LABEL) -- one
  # entry per label the character has any circle ranks feeding, folded
  # into Grand Totals by totals_entries the same way
  # character_bonus_contributions' pAS/bAS numbers are -- automatic, no
  # separate command needed. These labels intentionally DO overlap with
  # bonus_totals' own elemCS/spirCS/sorcCS (the raw spell-effects INPUT
  # this formula already consumes via cs_spell_effects_bonus) -- per the
  # user, that's the point: e.g. "Grand Total sorcCS" becomes the full
  # Sorcerer CS number, not a separate row alongside it. totals_entries
  # is responsible for NOT also adding the raw bonus_totals amount for any
  # label that appears here, since it's already folded in.
  def self.casting_strength_contributions
    totals = Hash.new(0)
    CS_CIRCLE_STAT.each_key do |circle|
      next unless cs_circle_rank(circle).positive?

      result = casting_strength_for(circle)
      next unless result

      totals[CS_CIRCLE_LABEL[circle]] += result[:total]
    end
    totals
  rescue StandardError
    {}
  end

  # Full plain-text report of literally everything totals_entries adds
  # up, one line per contributor, for *tm totalscheck. Not grouped by
  # label/bucketed like the panel itself -- this is meant for lining up
  # against the game's own numbers (;bonuses, AS on a swing, etc) to find
  # exactly which piece a mismatch is coming from.
  def self.totals_debug_report
    lines = []

    lines << "== Sources feeding 'From Buffs/Spells' totals =="
    sources = totals_source_entries
    if sources.empty?
      lines << "  (nothing currently active/non-hidden)"
    else
      sources.each do |name, _duration, _secs|
        summary = bonus_summary(name)
        next unless summary

        lines << "  #{name}: #{summary}"
      end
    end

    lines << ""
    lines << "== Total <label> (buffs/spells only, summed) =="
    bonus = bonus_totals
    if bonus.values.all?(&:zero?) || bonus.empty?
      lines << "  (nothing)"
    else
      bonus.sort.each { |label, value| lines << "  #{label}: #{value}" unless value.zero? }
    end

    lines << ""
    lines << "== Character contributions (folded into Grand Totals only) =="
    lines << "   (Skills.<x>/Stats.<x> already include ascension + enhancive --"
    lines << "    player-confirmed against live numbers, NOT added again here)"
    if defined?(Lich::Gemstone::Stats)
      lines << "  STR -> pAS: #{Lich::Gemstone::Stats.strength.enhanced.bonus.to_i} (Stats.strength.enhanced.bonus)"
      lines << "  DEX -> bAS: #{Lich::Gemstone::Stats.dexterity.enhanced.bonus.to_i} (Stats.dexterity.enhanced.bonus)"
    end

    if defined?(Lich::Gemstone::Skills)
      MELEE_SKILL_METHODS.each do |method|
        ranks = Lich::Gemstone::Skills.send(method).to_i
        next if ranks.zero?

        lines << "  #{method} -> pAS: #{ranks} ranks -> #{Lich::Gemstone::Skills.to_bonus(ranks).to_i} bonus"
      end

      aim_ranks = Lich::Gemstone::Skills.spell_aiming.to_i
      lines << "  spell_aiming -> bAS: #{aim_ranks} ranks -> #{Lich::Gemstone::Skills.to_bonus(aim_ranks).to_i} bonus" unless aim_ranks.zero?

      cman_ranks = Lich::Gemstone::Skills.combat_maneuvers.to_i
      lines << "  combat_maneuvers -> pAS: #{cman_ranks} ranks / 2 = #{(cman_ranks / 2.0).round}" unless cman_ranks.zero?
    end

    supercharger_active = totals_source_entries.any? { |name, _d, _s| UberSuiteTimers.key(name) == "item supercharger" }
    lines << "  *tm enchant -> pAS: #{UberSuiteTimers.weapon_enchant} (full weapon enchant, always counted)"
    if UberSuiteTimers.weapon_enchant.positive?
      lines << "  Item Supercharger -> pAS: #{supercharger_active ? UberSuiteTimers.weapon_enchant / 2 : 0} (half of enchant, rounded down, only while that buff is active -- currently #{supercharger_active ? 'ACTIVE' : 'not active'}; counted via 'From Buffs/Spells' above, not here)"
    end
    lines << "  *tm zelnorn -> bAS and pAS: #{UberSuiteTimers.zelnorn_bonus} each" if UberSuiteTimers.zelnorn_bonus.positive?
    UberSuiteTimers.gemstones.each_value { |gem| lines << "  #{gem['name']}: #{gem['text']}" }

    lines << ""
    lines << "== Casting Strength (gswiki.play.net/Casting_strength, folded into Grand Totals) =="
    cs = casting_strength_contributions
    if cs.empty?
      lines << "  (no known spell circle ranks)"
    else
      CS_CIRCLE_STAT.each_key do |circle|
        next unless cs_circle_rank(circle).positive?

        result = casting_strength_for(circle)
        next unless result

        stat_label = result[:stat].is_a?(Array) ? result[:stat].map(&:to_s).join("+") : result[:stat].to_s
        lines << "  #{Lich::Gemstone::Spells.get_circle_name(circle)} (rank #{result[:primary_rank]}) -> " \
                 "Grand Total #{CS_CIRCLE_LABEL[circle]}: #{result[:total]} " \
                 "[base #{result[:base]} + primary #{result[:primary_bonus]} + secondary #{result[:secondary_total]} " \
                 "+ #{stat_label} #{result[:stat_bonus]} + effects #{result[:effects_bonus]}]"
      end
    end

    lines << ""
    lines << "== Grand Total <label> (buffs/spells + character + casting strength, summed) =="
    entries = totals_entries
    if entries[:grand].empty?
      lines << "  (nothing)"
    else
      entries[:grand].each { |name, value| lines << "  #{name}: #{value}" }
    end

    lines
  rescue StandardError => e
    ["totals_debug_report error: #{e.message}"]
  end

  # { buffs: [[name, value_string], ...], grand: [...] } for the whole
  # *tm totals section, ignored rows already excluded -- build_dialog just
  # renders each list under its own header.
  def self.totals_entries
    bonus = bonus_totals

    buffs = bonus.sort.filter_map do |label, value|
      next if value.zero?

      name = "Total #{label}"
      next if UberSuiteTimers.ignored.include?(UberSuiteTimers.key(name))

      [name, value.to_s]
    end

    cs_contrib = casting_strength_contributions

    grand_totals = Hash.new(0)
    # Skip labels casting_strength_contributions also produces -- that raw
    # buff-only amount (e.g. Elemental Targeting's elemCS) is already
    # folded into each circle's CS total via cs_spell_effects_bonus, so
    # adding it again here would double it up under the same Grand Total
    # row. Labels no circle claims (there is no base "Mental" circle, so
    # "mentCS" never appears in cs_contrib) still pass through normally.
    bonus.each do |label, value|
      # Generic CS is folded into every flavor-specific CS contribution above;
      # keeping a separate Grand Total CS row would count it twice.
      next if label == "CS" || cs_contrib.key?(label)

      grand_totals[label] += value
    end
    character_bonus_contributions.each { |label, value| grand_totals[label] += value }
    cs_contrib.each { |label, value| grand_totals[label] += value }

    grand = grand_totals.sort.filter_map do |label, value|
      next if value.zero?

      name = "Grand Total #{label}"
      next if UberSuiteTimers.ignored.include?(UberSuiteTimers.key(name))

      [name, value.to_s]
    end

    { buffs: buffs, grand: grand }
  rescue StandardError
    { buffs: [], grand: [] }
  end
end

# Timers: spell lookups and saved settings.

# --- etimers_sagapanel's logic, built in (see timers_extract.rb) --------------
# Copied at build time from etimers_sagapanel.lic v1.1: active spells, effects,
# cooldowns, missing tracked spells, bonuses, totals and the *tm commands, for
# L5's timers. While etimers_sagapanel runs, its own copy is used instead.
# Edit them there and rebuild.

module UberSuiteTimers
  # Spell[] scans the whole spell list up to three times, building a regex for
  # every spell, whenever a name is not an exact spell name -- which is most
  # buffs, debuffs and cooldowns. Timers looks names up every second, so that
  # alone kept a CPU core half busy. Remember every answer, misses included;
  # the cache resets if Lich reloads its spell list (new Spell objects).
  @spell_cache = {}
  @spell_cache_list_id = nil
  @spell_cache_stats = { hits: 0, misses: 0, resets: 0, recent: [] }

  # Read by ;threadcpu to confirm the cache is doing its job.
  def self.spell_cache_stats
    @spell_cache_stats.merge(size: @spell_cache.size)
  end

  def self.spell_lookup(val)
    return Spell[val] if val.nil? || val.is_a?(Spell)
    list = Spell.list
    list_id = [list.size, list.first.object_id]
    if list_id != @spell_cache_list_id || @spell_cache.size > 5000
      @spell_cache = {}
      @spell_cache_list_id = list_id
      @spell_cache_stats[:resets] += 1
    end
    key = val.is_a?(String) ? val.dup.freeze : val
    if @spell_cache.key?(key)
      @spell_cache_stats[:hits] += 1
      return @spell_cache[key]
    end
    @spell_cache_stats[:misses] += 1
    recent = @spell_cache_stats[:recent]
    recent.shift if recent.size >= 8
    recent << key
    @spell_cache[key] = Spell[val]
  end

  # Spell.active asks every spell in Lich's list (514 of them) whether it is
  # up, and each answer rebuilds that spell's duration formula: about 3.5 ms
  # a call, and a timer pass makes at least one. Spell#active? is
  # "timeleft > 0 and @active", so a spell whose active flag is off is never
  # active; asking only the flagged ones gives the same spells in the same
  # order. A spell left unasked keeps its countdown, which Lich works out
  # from the time of its last update whenever it is next read.
  def self.active_spells
    list = Spell.list
    return Spell.active unless list.is_a?(Array) && list.first&.instance_variable_defined?(:@active)

    list.select { |spell| spell.instance_variable_get(:@active) && spell.active? }
  end

  # A spell bonus (spell.bonus_type, e.g. spell.physical_as) is Lich
  # eval'ing that bonus's effect-list.xml formula, which parses the Ruby
  # again on every read, and the totals read the same formulas many times a
  # second. spell_bonus gives the same number as
  # spell.send(bonus_type.tr('-', '_')).to_i: each formula is compiled once,
  # inside the same module nesting as Spell's own eval (so Spells, Stats and
  # the rest resolve the same way), then run with the spell as self, so the
  # value still comes from current ranks and stats. No formula, a real Spell
  # method of that name, or a formula that does not compile all take Lich's
  # own path.
  @bonus_procs = {}
  @bonus_procs_mutex = Mutex.new

  def self.spell_bonus(spell, bonus_type)
    meth = bonus_type.tr('-', '_')
    bonus = spell.instance_variable_get(:@bonus)
    formula = bonus.is_a?(Hash) ? bonus[meth.gsub('_', '-')] : nil
    compiled = formula.is_a?(String) && !Spell.method_defined?(meth) && bonus_proc(formula)
    return spell.send(meth).to_i unless compiled

    spell.instance_exec(&compiled).to_i
  end

  def self.bonus_proc(formula)
    cached = @bonus_procs_mutex.synchronize { @bonus_procs[formula] }
    return cached unless cached.nil?

    compiled = begin
      if Spell.name == 'Lich::Common::Spell'
        eval("module Lich; module Common; class Spell; proc { #{formula}\n}; end; end; end", TOPLEVEL_BINDING)
      else
        false
      end
    rescue ScriptError, StandardError
      false
    end
    @bonus_procs_mutex.synchronize do
      @bonus_procs.clear if @bonus_procs.size >= 2000
      @bonus_procs[formula.dup.freeze] = compiled
    end
  end
  extend self
  include Lich::Common if defined?(Lich::Common)

  ROW_HEIGHT = 18
  ICON_WIDTH = 16
  NAME_LEFT = 18
  NAME_WIDTH = 164
  # Tight enough for "h:mm:ss" (7 chars, the longest format this ever
  # shows) plus a hair of padding -- used to be a frozen 80, leaving a wide
  # dead gap before the removal triangle since real duration text rarely
  # fills that much space. Now user-adjustable (*tm width <N>, mirrors
  # *exp width in exp_sagapanel.lic -- entering the same N in both gives
  # both panels the same gap-before-the-triangle look), so this is just
  # the default, not a hard limit -- see duration_width/remove_left below.
  DEFAULT_DURATION_WIDTH = 38
  REMOVE_WIDTH = 20

  # Society circles pulled out of Buffs into their own category -- zombie
  # for Order of Voln, troll for Guardians of Sunfist, vampire for Council
  # of Light. Keyed by circle number (spell.num / 100), same scheme
  # Lich::Gemstone::Spells.get_circle_name expects.
  SOCIETY_ICONS = {
    98 => "&#x1F9DF;", # Order of Voln
    97 => "&#x1F9CC;", # Guardians of Sunfist
    99 => "&#x1F9DB;"  # Council of Light
  }.freeze
  SOCIETY_HEADER_ICON = "&#x1F9DF;&#x1F9CC;&#x1F9DB;".freeze

  # *tm cat o/d/b -- pulls anything that grants a net-positive offense
  # and/or defense combat bonus out of its normal category and into its
  # own, same idea as Society. Classification comes straight from the
  # spell's own parsed bonus data (Spell#_bonus/lib/common/spell.rb, built
  # from data/effect-list.xml), evaluated for the character's actual
  # current bonus amounts via Spell's method_missing -- not a hardcoded
  # name list, so it stays correct as ranks/gear change and covers any
  # spell effect-list.xml has data for. -as/-cs bonus types are "makes you
  # hit harder/more often" (offense); -ds/-td/dodging/block are "makes you
  # get hit less/take less damage" (defense). Only counts a bonus if it's
  # currently a net positive (a spell with a negative side-effect bonus,
  # e.g. Spirit Barrier trading away some of your own AS for DS, isn't
  # "offense" just because an offense-shaped bonus entry exists on it).
  OFFENSE_BONUS_TYPES = %w[bolt-as physical-as damagefactor unarmed-af elemental-cs mental-cs sorcerer-cs spirit-cs asg].freeze
  DEFENSE_BONUS_TYPES = %w[bolt-ds physical-ds dodging block elemental-td mental-td sorcerer-td spirit-td fof-offset].freeze

  # One icon per category, used two ways: prefixed onto the header text
  # (CATEGORY_LABELS) and shown standalone on the left of every row in that
  # category, in the slot the removal X used to occupy -- so at a glance
  # each row's category is identifiable without reading the header it's
  # grouped under. :society is deliberately absent -- its row icon is
  # resolved per-entry instead (see build_dialog), since it varies by which
  # of the 3 societies that particular spell belongs to.
  CATEGORY_ICONS = {
    spells: "&#x2705;",
    offense: "&#x1F5E1;&#xFE0F;",
    defense: "&#x1F6E1;&#xFE0F;",
    both: "&#x2696;&#xFE0F;",
    buffs: "&#x2B06;&#xFE0F;",
    debuffs: "&#x26A0;&#xFE0F;",
    cooldowns: "&#x23F0;"
  }.freeze
  # Clickable (see build_dialog/UpstreamHook "*tm trackall") -- clicking a
  # header attempts to Spell[] every name currently in that category and
  # adds whichever resolve to real spells to the watch list in one go.
  CATEGORY_LABELS = {
    spells: "#{CATEGORY_ICONS[:spells]} Active Spells - Click to Track All",
    offense: "#{CATEGORY_ICONS[:offense]} Offense - Click to Track All",
    defense: "#{CATEGORY_ICONS[:defense]} Defense - Click to Track All",
    both: "#{CATEGORY_ICONS[:both]} Both - Click to Track All",
    society: "#{SOCIETY_HEADER_ICON} Society - Click to Track All",
    buffs: "#{CATEGORY_ICONS[:buffs]} Buffs - Click to Track All",
    debuffs: "#{CATEGORY_ICONS[:debuffs]} Debuffs - Click to Track All",
    cooldowns: "#{CATEGORY_ICONS[:cooldowns]} Cooldown - Click to Track All"
  }.freeze
  # The 4 that read straight from Effects::*/Spell.active. :offense/
  # :defense/:both/:society don't have a source of their own -- they're
  # populated by pulling matching entries out of these 4 (see
  # category_entries/active_names).
  NORMAL_CATEGORIES = [:spells, :buffs, :debuffs, :cooldowns].freeze
  # :offense/:defense/:both only actually populate when their *tm cat
  # toggle is on (see classify_entry); :society always does. Society sorts
  # above Buffs specifically per how this was asked for; offense/defense/
  # both sort right after Active Spells since they're closely related to it.
  BUCKET_CATEGORIES = [:offense, :defense, :both, :society].freeze
  CATEGORY_ORDER = [:spells, :offense, :defense, :both, :society, :buffs, :debuffs, :cooldowns].freeze
  # Some PSM cooldowns are exposed through Spell.active instead of the
  # Effects::Cooldowns dialog. Keep them out of Active Spells and display
  # them in Cooldowns using their spell timer.
  SPELL_COOLDOWN_NUMBERS = [9010].freeze

  # CMAN "stances" (Rolling Krynch Stance and its kin) and the Meditative
  # Resistance family show as "Indefinite" in the game's own status
  # display: you hold them until you swap to a different stance/
  # resistance type, not until a fixed timer runs out. spell-list.xml
  # still models each with a real finite duration (240-250s, "refreshable"),
  # which is accurate only if you stop maintaining it -- when the ability
  # doesn't actually need re-issuing, Spell#secsleft's modeled countdown
  # hits 0 and calls putdown for real, dropping it out of Spell.active
  # entirely (and into Missing Spells) even though it's still genuinely
  # active. Confirmed via a live *tm panel screenshot: "9070 M Resistance
  # (puncture)" showed under Missing while the player's own status check
  # showed it active as "Indefinite" at that exact moment.
  #
  # An earlier version of this fix tried to track true state by watching
  # each stance's own start/end chat line directly (mirroring how
  # rage_observe tracks Rage Armor) -- abandoned after a live raw-XML
  # capture showed the actual line text doesn't match spell-list.xml's
  # abstracted message pattern closely enough to trust, and the approach
  # needed a hand-maintained list that couldn't cover something like Focus
  # Barrier at all (spell-list.xml gives it a real, non-refreshable 599s
  # duration, yet the game reports it as Indefinite too).
  #
  # The reliable source turns out to be the game's own PSM 3.0 "Active
  # Spells" progress-bar dialog (lib/common/xmlparser.rb's
  # parse_psm3_progressbar): a truly indefinite entry's <progressBar
  # time='Indefinite'/> is stored as an expiry ~10 years in the future
  # (DECADE), and that dialog IS Effects::Spells (see
  # lib/gemstone/effects.rb: "Spells = Registry.new('Active Spells')").
  # So instead of guessing from chat text, indefinite_spell? below asks
  # this registry directly -- authoritative, and it covers Focus Barrier
  # for free with no hardcoded list at all.
  #
  # Matching the registry's entries back to a Spell object is imperfect
  # for anything that ISN'T a real spellbook spell (Rolling Krynch Stance
  # et al are numbered as classic spells for Lich's own tracking, but the
  # PSM 3.0 dialog gives them some other per-instance id, not that spell
  # number) -- handled with a name fallback, and a further fuzzy fallback
  # for Meditative Resistance specifically, since the dialog's own label
  # ("Med. Resistance (Puncture", abbreviated and missing its closing
  # paren) doesn't string-match spell-list.xml's canonical name
  # ("Meditative Resistance (puncture)") at all.
  INDEFINITE_EXPIRY_CUTOFF_SECONDS = 86400 * 365 * 5 # 5 years -- comfortably below the DECADE (10y) sentinel, far past any real spell duration
  MEDITATIVE_RESISTANCE_LABEL = /\AMed(?:itative)?\.?\s*Resistance\s*\((\w+)/i.freeze

  # {name/num => Time} entries from Effects::Spells whose expiry is
  # implausibly far out -- i.e. the DECADE sentinel parse_psm3_progressbar
  # writes for a real time='Indefinite' progress bar, not a genuinely
  # long-duration spell (nothing in spell-list.xml comes remotely close).
  def self.indefinite_dialog_entries
    cutoff = Time.now + INDEFINITE_EXPIRY_CUTOFF_SECONDS
    Effects::Spells.to_h.select { |_key, expiry| expiry.is_a?(Time) && expiry > cutoff }
  rescue StandardError
    {}
  end

  def self.indefinite_spell?(spell)
    entries = UberSuiteTimers.indefinite_dialog_entries
    return true if entries.key?(spell.num)
    return true if entries.key?(spell.name)

    entries.keys.any? do |label|
      label.is_a?(String) && (m = label.match(MEDITATIVE_RESISTANCE_LABEL)) &&
        spell.name.casecmp?("Meditative Resistance (#{m[1].downcase})")
    end
  rescue StandardError
    false
  end

  # *tm invoker -- ported from invoker-window.lic's own schedule: she
  # appears every 2 Elanthian hours (00:00, 02:00, ... 22:00 Elanthian
  # time, which tracks US Eastern with the same DST rule) for
  # INVOKER_DURATION_MINUTES each time.
  # Woman Elf ZWJ sequence (elf + ZWJ + female sign + VS16), matching the
  # Invoker's in-game gender and the messaging channel icon.
  INVOKER_ICON = "&#x1F9DD;&#x200D;&#x2640;&#xFE0F;".freeze
  INVOKER_DURATION_MINUTES = 15
  # Icon and name both click through to her, per the user.
  INVOKER_GO2_CMD = ";go2 u3201036".freeze

  MISSING_ICON = "&#x2757;".freeze
  # Down-pointing red triangle -- replaces the old X entirely, moved to the
  # far right of each row (after the duration) instead of the left, since
  # the left slot now holds the category icon.
  REMOVE_ICON = "&#x1F53B;".freeze
  # *tm totals section, at the very bottom of the panel (see build_dialog).
  TOTALS_ICON = "&#x1F4CA;".freeze
  # *tm bars -- every row's bar fills relative to this same fixed
  # ceiling (4h10m), not its own original duration, so a long buff and
  # a short one read on one consistent scale (see render_row).
  BARS_MAX_SECONDS = (4 * 3600) + (10 * 60)
  BARS_CELL_COUNT  = 10
  BARS_EMPTY_ICON  = "&#x2B1B;".freeze # black large square
  # Filled-cell color shifts by remaining time, not by fill fraction --
  # a nearly-full bar on a long buff still needs to visibly warn once
  # THAT buff itself is about to run out.
  BARS_GREEN_ICON  = "&#x1F7E9;".freeze # > 10 min left
  BARS_YELLOW_ICON = "&#x1F7E8;".freeze # <= 10 min left, > 1:40 left
  BARS_RED_ICON    = "&#x1F7E5;".freeze # <= 1:40 left
  BARS_YELLOW_THRESHOLD_SECONDS = 10 * 60       # 10 min -- yellow tier's own refill window
  BARS_RED_THRESHOLD_SECONDS    = (1 * 60) + 40 # 1:40 -- red tier's own refill window
  RESERVE_ITEM_SPELLS = {
    1712 => /\bsmall statue\b/i,
    509  => /\bwhite crystal\b/i
  }.freeze
  SCROLL_SPELL = 606
  SCROLL_REGEX = /\b(?:scroll|parchment|papyrus|vellum)\b/i

  # No "unless defined?" guard -- this module persists in Lich's Ruby
  # process across script restarts (only killing Lich itself clears it), so
  # a guard would freeze this constant at whatever shape it had the first
  # time the script loaded this session. See the identical reasoning in
  # effectsbar_sagapanel.lic.
  SORT_MODES = %w[name_asc name_desc duration_asc duration_desc].freeze
  # *tm display name/number/both -- how every row's name column renders.
  # "number"/"both" fall back to the plain name for anything Spell[]
  # can't resolve to a real spell number (most buffs/debuffs aren't
  # spells), so nothing ever renders blank.
  NAME_DISPLAYS = %w[name number both].freeze
  # *tm left/*tm right -- which side of each row the duration column
  # renders on. "left" puts it in front of the row icon; "right" (default)
  # is the original layout, duration after the name.
  DURATION_POSITIONS = %w[left right].freeze
  # *tm time -- cycles between the panel's native h:mm:ss/m:ss duration
  # text and effectsbar_sagapanel.lic's single-dominant-unit "compact"
  # style (see format_duration_compact).
  DURATION_FORMATS = %w[native compact].freeze
  # *tm abbr -- words dropped entirely (case-insensitive) when abbreviating
  # a name, per the user. Only ever checked past the first word -- the
  # first word is always reduced to its initial regardless of whether it's
  # one of these.
  ABBR_STOPWORDS = %w[of the a].freeze

  ST_DEFAULT_SETTINGS = {
    "timers" => {
      "tracked"           => [],
      "ignored"           => [],
      "missing_position"  => "top",
      "sort_mode"         => "name_asc",
      "name_display"      => "name",
      "panel_headers"     => false,
      "macros"            => {},
      "category_headers"  => true,
      "cat_offense"       => false,
      "cat_defense"       => false,
      "cat_both"          => false,
      "show_bonuses"      => false,
      "manual_bonuses"    => {},
      "weapon_enchant"    => 0,
      "show_totals"       => false,
      "show_bars"         => false,
      "zelnorn_bonus"     => 0,
      "gemstones"         => {},
      "mystic_tattoo"     => { "stat" => "", "stat_bonus" => 0, "skill" => "", "skill_bonus" => 0 },
      "duration_width"    => DEFAULT_DURATION_WIDTH,
      "hide_arrows"       => false,
      "trandest_rank"     => 0,
      "invoker_enabled"   => true,
      "duration_position" => "right",
      "duration_format"   => "native",
      "abbr_mode"         => false,
    }
  }
  TRANDEST_MAX_RANK = 10

  class << self
    attr_accessor :tracked, :ignored, :missing_position, :sort_mode, :name_display, :panel_headers, :macros,
                  :category_headers, :cat_offense, :cat_defense, :cat_both, :show_bonuses, :manual_bonuses,
                  :weapon_enchant, :show_totals, :show_bars, :zelnorn_bonus, :gemstones, :duration_width,
                  :mystic_tattoo, :hide_arrows, :trandest_rank, :invoker_enabled,
                  :duration_position, :duration_format, :abbr_mode
  end

  # DURATION_ICON_GAP mirrors the existing 2px gap already baked into
  # remove_left below. Derived live (not frozen constants) since
  # *tm width/*tm left/*tm right can all change these at runtime.
  DURATION_ICON_GAP = 2

  # Icon column start -- 0 normally, pushed right past the duration column
  # when *tm left has moved the duration in front of it.
  def self.icon_left
    duration_position == "left" ? (duration_width + DURATION_ICON_GAP) : 0
  end

  # NAME_LEFT (18) already encodes ICON_WIDTH (16) + a 2px gap, so reusing
  # it as an offset from icon_left keeps that same spacing in both modes.
  def self.name_left
    icon_left + NAME_LEFT
  end

  def self.duration_left
    duration_position == "left" ? 0 : (name_left + NAME_WIDTH)
  end

  def self.remove_left
    duration_position == "left" ? (name_left + NAME_WIDTH + DURATION_ICON_GAP) : (duration_left + duration_width + DURATION_ICON_GAP)
  end

  def self.window_settings_path(name: Char.name)
    base_dir = "#{$data_dir}#{XMLData.game}/#{name}"
    Dir.mkdir("#{$data_dir}#{XMLData.game}") unless File.exist?("#{$data_dir}#{XMLData.game}")
    Dir.mkdir(base_dir) unless File.exist?(base_dir)
    File.join(base_dir, "lichwindows.yaml")
  end

  # lichwindows.yaml is a file SHARED with other scripts (creaturewindow/
  # playerwindow/exitwindow/treasurewindow/rafflewindow/languagewindow/
  # speechpopup/exp_sagapanel/effectsbar_sagapanel/
  # professionresource_sagapanel, at least). Matches creaturewindow.lic's
  # strict permitted_classes list exactly (no Time, no Symbol) and its
  # rescue-and-rebuild-defaults recovery, so a corrupt/foreign file
  # self-heals with a visible message instead of raising and killing this
  # script outright.
  LICHWINDOWS_PERMITTED_CLASSES = [Hash, Array, String, Integer, Float, TrueClass, FalseClass, NilClass].freeze

  def self.load_window_settings
    filename = UberSuiteTimers.window_settings_path
    settings_hash = if File.exist?(filename)
                      begin
                        YAML.safe_load(File.read(filename), permitted_classes: LICHWINDOWS_PERMITTED_CLASSES, aliases: false)
                      rescue StandardError => e
                        echo "Timers panel: Corrupt settings file detected (#{e.message}). Rebuilding defaults..."
                        {}
                      end
                    else
                      {}
                    end
    settings_hash = {} unless settings_hash.is_a?(Hash)
    settings_hash["timers"] = UberSuiteTimers::ST_DEFAULT_SETTINGS["timers"].merge(settings_hash["timers"] || {})
    settings_hash["timers"]["tracked"] = Array(settings_hash["timers"]["tracked"]).map(&:to_i).uniq
    settings_hash["timers"]["ignored"] = Array(settings_hash["timers"]["ignored"]).map { |name| UberSuiteTimers.key(name) }.uniq
    unless %w[top bottom].include?(settings_hash["timers"]["missing_position"])
      settings_hash["timers"]["missing_position"] = "top"
    end
    unless UberSuiteTimers::SORT_MODES.include?(settings_hash["timers"]["sort_mode"])
      settings_hash["timers"]["sort_mode"] = "name_asc"
    end
    unless UberSuiteTimers::NAME_DISPLAYS.include?(settings_hash["timers"]["name_display"])
      settings_hash["timers"]["name_display"] = "name"
    end
    settings_hash["timers"]["panel_headers"] = !!settings_hash["timers"]["panel_headers"]
    raw_macros = settings_hash["timers"]["macros"]
    raw_macros = {} unless raw_macros.is_a?(Hash)
    settings_hash["timers"]["macros"] = raw_macros.each_with_object({}) { |(num, cmd), acc| acc[num.to_i] = cmd.to_s }
    settings_hash["timers"]["cat_offense"] = !!settings_hash["timers"]["cat_offense"]
    settings_hash["timers"]["cat_defense"] = !!settings_hash["timers"]["cat_defense"]
    settings_hash["timers"]["cat_both"] = !!settings_hash["timers"]["cat_both"]
    settings_hash["timers"]["show_bonuses"] = !!settings_hash["timers"]["show_bonuses"]
    raw_manual_bonuses = settings_hash["timers"]["manual_bonuses"]
    raw_manual_bonuses = {} unless raw_manual_bonuses.is_a?(Hash)
    # Re-key through UberSuiteTimers.key every load, same as "ignored" above -- so
    # a bonus pinned before UberSuiteTimers.key started stripping "(N)" suffixes
    # keeps matching a name whose trailing number has since changed,
    # instead of going stale the moment it first ticks over.
    settings_hash["timers"]["manual_bonuses"] = raw_manual_bonuses.each_with_object({}) { |(k, v), acc| acc[UberSuiteTimers.key(k)] = v.to_s }
    settings_hash["timers"]["weapon_enchant"] = settings_hash["timers"]["weapon_enchant"].to_i
    settings_hash["timers"]["show_totals"] = !!settings_hash["timers"]["show_totals"]
    settings_hash["timers"]["show_bars"] = !!settings_hash["timers"]["show_bars"]
    settings_hash["timers"]["zelnorn_bonus"] = settings_hash["timers"]["zelnorn_bonus"].to_i
    raw_gemstones = settings_hash["timers"]["gemstones"]
    raw_gemstones = {} unless raw_gemstones.is_a?(Hash)
    settings_hash["timers"]["gemstones"] = raw_gemstones.each_with_object({}) do |(k, v), acc|
      v = v.is_a?(Hash) ? v : {}
      acc[UberSuiteTimers.key(k)] = { "name" => v["name"].to_s, "text" => v["text"].to_s }
    end
    raw_mystic_tattoo = settings_hash["timers"]["mystic_tattoo"]
    raw_mystic_tattoo = {} unless raw_mystic_tattoo.is_a?(Hash)
    settings_hash["timers"]["mystic_tattoo"] = {
      "stat"        => raw_mystic_tattoo["stat"].to_s,
      "stat_bonus"  => raw_mystic_tattoo["stat_bonus"].to_i,
      "skill"       => raw_mystic_tattoo["skill"].to_s,
      "skill_bonus" => raw_mystic_tattoo["skill_bonus"].to_i
    }
    width = settings_hash["timers"]["duration_width"].to_i
    settings_hash["timers"]["duration_width"] = width.positive? ? width : UberSuiteTimers::DEFAULT_DURATION_WIDTH
    settings_hash["timers"]["hide_arrows"] = !!settings_hash["timers"]["hide_arrows"]
    trandest = settings_hash["timers"]["trandest_rank"].to_i
    settings_hash["timers"]["trandest_rank"] = trandest.clamp(0, UberSuiteTimers::TRANDEST_MAX_RANK)
    settings_hash["timers"]["invoker_enabled"] = !!settings_hash["timers"]["invoker_enabled"]
    unless UberSuiteTimers::DURATION_POSITIONS.include?(settings_hash["timers"]["duration_position"])
      settings_hash["timers"]["duration_position"] = "right"
    end
    unless UberSuiteTimers::DURATION_FORMATS.include?(settings_hash["timers"]["duration_format"])
      settings_hash["timers"]["duration_format"] = "native"
    end
    settings_hash["timers"]["abbr_mode"] = !!settings_hash["timers"]["abbr_mode"]
    settings_hash
  end

  def self.set_duration_width!(width)
    return false unless width.positive?

    settings = load_window_settings
    self.duration_width = width
    settings["timers"]["duration_width"] = width
    save_window_settings(settings)
    true
  end

  # *tm left / *tm right -- direct-set, matching *tm missing top/bottom's
  # style rather than a bare cycle, since the user asked for these as two
  # named commands.
  def self.set_duration_position!(position)
    return false unless UberSuiteTimers::DURATION_POSITIONS.include?(position)

    settings = load_window_settings
    self.duration_position = position
    settings["timers"]["duration_position"] = position
    save_window_settings(settings)
    true
  end

  # *tm time -- bare command cycles native -> compact -> native, matching
  # *tm invoker/*tm headers' toggle style, extended to a named 2-value list
  # (DURATION_FORMATS) instead of a plain boolean so a third style could be
  # added later without changing this method's shape.
  def self.cycle_duration_format!
    next_index = (UberSuiteTimers::DURATION_FORMATS.index(duration_format).to_i + 1) % UberSuiteTimers::DURATION_FORMATS.size
    set_duration_format!(UberSuiteTimers::DURATION_FORMATS[next_index])
  end

  def self.set_duration_format!(format)
    settings = load_window_settings
    settings["timers"]["duration_format"] = format
    save_window_settings(settings)
    self.duration_format = format
  end

  # *tm abbr -- on by default off, toggles abbreviate_name below on/off
  # for every row/totals name in the panel.
  def self.toggle_abbr!
    settings = load_window_settings
    self.abbr_mode = !abbr_mode
    settings["timers"]["abbr_mode"] = abbr_mode
    save_window_settings(settings)
    abbr_mode
  end

  # *tm abbr -- per the user: first word reduced to its initial, any
  # ABBR_STOPWORDS word dropped entirely (wherever it falls, not just
  # adjacent to the first word), every other word (including the last)
  # kept in full. A trailing "(N)" stack-count suffix -- e.g. "Surge of
  # Blessings (1)" -- is pulled off before splitting and reappended
  # untouched, so the count never gets mistaken for the "last word."
  # No-op (returns name as-is) when abbr_mode is off, name is a single
  # word already, or stripping stopwords would leave nothing to abbreviate.
  #
  #   Surge of Blessings (1)   -> S Blessings (1)
  #   Mystic Resonance         -> M Resonance
  #   Charged Presence         -> C Presence
  #   Soul Crusher             -> S Crusher
  #   Momentum of the Tempest  -> M Tempest
  #
  # Meditative Resistance (X) gets its own special case ahead of the
  # general algorithm below: the general rule only initials the FIRST
  # word, so "Meditative Resistance (puncture)" only ever shortens to
  # "M Resistance (puncture)" -- at 23 characters, still too wide for
  # NAME_WIDTH in "both" name-display mode (spell number + abbreviated
  # name), where it wrapped to a second line and visually overlapped the
  # row below it. "MedRes Puncture" drops both "Meditative"/"Resistance"
  # down to one short tag and the parens, landing well under half that
  # width for every one of the 15 damage types.
  def self.abbreviate_name(name)
    # The game itself truncates some buff names mid-parenthetical, e.g.
    # text="Spellblade's Fury (+32 AS" -- close the dangling paren.
    name = name.to_s
    name += ")" if name.count("(") > name.count(")")
    return name unless abbr_mode

    if (m = name.to_s.match(/\AMeditative Resistance \((\w+)\)\z/i))
      # Damage-type word itself capped at 6 characters -- "puncture"/
      # "unbalance"/"electrical"/"disruption"/"disintegration" would
      # otherwise still run long enough (up to 14 characters alone) to
      # risk the same wrap-and-overlap this whole special case exists to
      # avoid. Still unambiguous shortened ("Disint", "Electr", "Unbala").
      return "MedRes #{m[1].capitalize[0, 6]}"
    end

    raw = name.to_s
    suffix = ''
    if raw =~ /\s+(\(\d+\))\z/
      suffix = " #{Regexp.last_match(1)}"
      raw = raw[0...Regexp.last_match.begin(0)]
    end

    words = raw.strip.split(/\s+/)
    return name if words.size <= 1

    content_words = words.each_with_index.reject { |w, i| i.positive? && UberSuiteTimers::ABBR_STOPWORDS.include?(w.downcase) }.map(&:first)
    return name if content_words.size <= 1

    "#{content_words.first[0, 1]} #{content_words[1..-1].join(' ')}#{suffix}"
  rescue StandardError
    name
  end

  # *tm updates -- partial updates (default ON) send only the rows whose
  # text changed, the way the game updates its own vitals bars. OFF goes
  # back to redrawing the whole panel every time.
  # *tm hidearrows -- mirrors exp_sagapanel.lic's *exp hidearrows exactly:
  # suppresses every red hide-triangle link (missing-spell untrack, row
  # ignore, totals ignore) without touching what those triangles would
  # have hidden -- purely a "declutter the panel" toggle, not the same
  # thing as *tm ignore hiding individual rows.
  def self.toggle_hide_arrows!
    settings = load_window_settings
    self.hide_arrows = !hide_arrows
    settings["timers"]["hide_arrows"] = hide_arrows
    save_window_settings(settings)
    hide_arrows
  end

  # *tm invoker -- on by default; toggles the Invoker countdown row.
  # Works both as the typed command and as what the row's own hide-arrow
  # runs, so either one flips the same setting.
  def self.toggle_invoker!
    settings = load_window_settings
    self.invoker_enabled = !invoker_enabled
    settings["timers"]["invoker_enabled"] = invoker_enabled
    save_window_settings(settings)
    invoker_enabled
  end

  # Elanthian time tracks US Eastern, with the same DST rule
  # invoker-window.lic uses (UTC-4 during DST, UTC-5 otherwise).
  def self.invoker_elanthian_now(now = Time.now)
    elanthian_offset = now.dst? ? -14400 : -18000
    now + (elanthian_offset - now.utc_offset)
  end

  # The Invoker appears on the top of every even Elanthian hour (00:00,
  # 02:00, ... 22:00) and stays for INVOKER_DURATION_MINUTES. Returns
  # [:here, seconds left this visit] or [:away, seconds until next
  # arrival] -- real Time arithmetic off invoker_elanthian_now rather than
  # invoker-window.lic's own manual hour/minute bucketing, so day/month
  # rollover is handled for free instead of needing its own rollover case.
  def self.invoker_status(now = Time.now)
    elanthian = invoker_elanthian_now(now)
    into_hour = (elanthian.min * 60) + elanthian.sec
    if elanthian.hour.even? && into_hour < (INVOKER_DURATION_MINUTES * 60)
      [:here, (INVOKER_DURATION_MINUTES * 60) - into_hour]
    elsif elanthian.hour.even?
      [:away, (2 * 3600) - into_hour]
    else
      [:away, 3600 - into_hour]
    end
  end

  def self.invoker_row_value(now = Time.now)
    state, secs = invoker_status(now)
    state == :here ? "Here" : UberSuiteTimers.format_duration(secs)
  end

  # *tm trandest <0-10> -- the Transcend Destiny ascension ability. Each
  # rank raises your "phantom level" by +1 (rank 1 casts as if level 101,
  # rank 10 as if level 110), per the user -- used ONLY by the Casting
  # Strength calc (cs_effective_level), nowhere else in this script, since
  # every other level-dependent thing here (missing spells, macros, etc.)
  # has nothing to do with CS.
  def self.set_trandest_rank!(rank)
    return false unless (0..UberSuiteTimers::TRANDEST_MAX_RANK).cover?(rank)

    settings = load_window_settings
    self.trandest_rank = rank
    settings["timers"]["trandest_rank"] = rank
    save_window_settings(settings)
    true
  end

  def self.save_window_settings(settings)
    File.write(UberSuiteTimers.window_settings_path, settings.to_yaml)
  end

  # *tm save -- forces every currently-active in-memory setting back out to
  # disk in one shot, same rationale as ExpPanel.save_all! in
  # exp_sagapanel.lic: this panel only loads lichwindows.yaml once at
  # startup, so if the on-disk file gets truncated by another script's
  # corruption rebuild while this panel keeps running, the live values
  # here are still correct and this is the recovery path.
  def self.save_all!
    settings = load_window_settings
    settings["timers"]["tracked"] = tracked
    settings["timers"]["ignored"] = ignored
    settings["timers"]["missing_position"] = missing_position
    settings["timers"]["sort_mode"] = sort_mode
    settings["timers"]["name_display"] = name_display
    settings["timers"]["panel_headers"] = panel_headers
    settings["timers"]["macros"] = macros
    settings["timers"]["category_headers"] = category_headers
    settings["timers"]["cat_offense"] = cat_offense
    settings["timers"]["cat_defense"] = cat_defense
    settings["timers"]["cat_both"] = cat_both
    settings["timers"]["show_bonuses"] = show_bonuses
    settings["timers"]["manual_bonuses"] = manual_bonuses
    settings["timers"]["weapon_enchant"] = weapon_enchant
    settings["timers"]["show_totals"] = show_totals
    settings["timers"]["show_bars"] = show_bars
    settings["timers"]["zelnorn_bonus"] = zelnorn_bonus
    settings["timers"]["gemstones"] = gemstones
    settings["timers"]["mystic_tattoo"] = mystic_tattoo
    settings["timers"]["duration_width"] = duration_width
    settings["timers"]["hide_arrows"] = hide_arrows
    settings["timers"]["trandest_rank"] = trandest_rank
    settings["timers"]["invoker_enabled"] = invoker_enabled
    settings["timers"]["duration_position"] = duration_position
    settings["timers"]["duration_format"] = duration_format
    settings["timers"]["abbr_mode"] = abbr_mode
    save_window_settings(settings)
  end

  # Normalizes a name for identity purposes (ignored list, manual bonus
  # overrides, ignored/track membership checks) -- strips everything from
  # the first "(" onward. Some debuffs/buffs carry a value that varies
  # over time right in the name text the game itself sends, e.g. the raw
  # Debuffs dialog line is literally text="Hypothermia (90) 32 mins" (not
  # just a trailing "(N)" -- there's freeform text *after* the paren
  # too), and Surge of Blessings' stack count ticks "(1)" -> "(2)" -> "(3)".
  # Stripping from the first "(" instead of anchoring a "(\d+)" pattern
  # at the end handles both shapes, so hiding or pinning a bonus for one
  # of these tracks the base name alone and keeps matching as the
  # trailing text changes, instead of silently stopping the moment it
  # first ticks over.
  def self.key(name)
    name.to_s.strip.sub(/\s*\(.*\z/, '').strip.downcase
  end

  def self.sanitize_xml(value)
    value.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub("'", "&apos;").gsub('"', "&quot;")
  end

  # Pushes plain-text lines into the Story window (streamWindow id='main')
  # rather than wherever a bare respond/echo call from inside the
  # UpstreamHook proc would otherwise land -- used for *tm totalscheck's
  # (potentially long) debug report.
  def self.send_to_story(lines)
    body = Array(lines).map { |line| UberSuiteTimers.sanitize_xml(line) }.join("\r\n")
    _respond("<pushStream id=\"main\"/>#{body}\r\n<popStream/>\r\n")
  end

  # *tm time -- dispatches to whichever style duration_format is currently
  # set to. Every existing call site already goes through this one method,
  # so *tm time needed no other changes to take effect everywhere.
  def self.format_duration(seconds)
    duration_format == "compact" ? format_duration_compact(seconds) : format_duration_native(seconds)
  end

  # Saga's own h:mm:ss / m:ss convention (see the exp/status report style
  # duration formatting already used elsewhere) -- the default. Not
  # effectsbar's single-dominant-unit "3h"/"45m" style; that's
  # format_duration_compact below, toggled in via *tm time.
  def self.format_duration_native(seconds)
    return "" if seconds.nil? || seconds <= 0

    total = seconds.to_i
    hours = total / 3600
    minutes = (total % 3600) / 60
    secs = total % 60

    hours > 0 ? format("%d:%02d:%02d", hours, minutes, secs) : format("%d:%02d", minutes, secs)
  end

  # *tm time -- ported verbatim from EffectsBar.format_duration
  # (effectsbar_sagapanel.lic): single dominant unit, switching hours ->
  # minutes -> seconds at 99-minute/99-second thresholds (not the plain
  # 60-based ones), 2-digit zero-padded.
  def self.format_duration_compact(seconds)
    return "" if seconds.nil? || seconds <= 0

    if seconds >= 5940 # 99 minutes
      "#{(seconds / 3600).to_i.to_s.rjust(2, '0')}h"
    elsif seconds >= 99
      "#{(seconds / 60).to_i.to_s.rjust(2, '0')}m"
    else
      "#{seconds.to_i.to_s.rjust(2, '0')}s"
    end
  end

  # 10-second buckets for duration sorting (see category_entries) --
  # Float::INFINITY (indefinite-duration entries) can't be floored, so it's
  # passed through as-is; it already sorts as the "highest" bucket either
  # way.
  def self.duration_bucket(seconds)
    return Float::INFINITY if seconds.infinite?

    (seconds / 10.0).floor
  end

  def self.set_missing_position!(position)
    return false unless %w[top bottom].include?(position)

    settings = load_window_settings
    self.missing_position = position
    settings["timers"]["missing_position"] = position
    save_window_settings(settings)
    true
  end

  def self.set_sort_mode!(mode)
    return false unless SORT_MODES.include?(mode)

    settings = load_window_settings
    self.sort_mode = mode
    settings["timers"]["sort_mode"] = mode
    save_window_settings(settings)
    true
  end

  def self.set_name_display!(mode)
    return false unless NAME_DISPLAYS.include?(mode)

    settings = load_window_settings
    self.name_display = mode
    settings["timers"]["name_display"] = mode
    save_window_settings(settings)
    true
  end

  # What a row actually shows for a given entry name, per *tm display. Falls
  # back to the plain name whenever Spell[] can't resolve it (most buffs/
  # debuffs/cooldowns aren't real spells), so "number"/"both" never render
  # a blank row.
  # Categories whose rows never show a spell number, whatever *tm display says.
  TEXT_ONLY_CATEGORIES = %i[buffs debuffs cooldowns].freeze
  # Lich numbers item effects and the like from 9000 up (9084 Item
  # Supercharger, 9655 Absorb Magic): not spells, so never shown as numbers.
  FIRST_PSEUDO_SPELL = 9000

  # The number to show before (or instead of) a name: a real spell's, and
  # only outside the buffs, debuffs and cooldowns.
  def self.shown_number(name, category = nil)
    return nil if TEXT_ONLY_CATEGORIES.include?(category)

    spell = UberSuiteTimers.spell_lookup(name)
    spell && spell.num.to_i < FIRST_PSEUDO_SPELL ? spell.num : nil
  end

  def self.display_text(name, category = nil)
    # Spell[] lookups below always use the real name -- abbreviate_name's
    # output ("S Blessings") would never resolve. Only the text actually
    # shown gets abbreviated.
    base = UberSuiteTimers.abbreviate_name(name)
    # Live running Rage Armor total inline, same look as the game's own
    # "Spellblade's Fury (+32 AS)" row.
    if name == "Rage Armor" && (rage = UberSuiteTimers.rage_bonus).positive?
      base = "#{base} (+#{rage} AS)"
    end
    case name_display
    when "number"
      num = shown_number(name, category)
      num ? num.to_s : base
    when "both"
      num = shown_number(name, category)
      num ? "#{num} #{base}" : base
    else
      base
    end
  rescue StandardError
    name
  end

  def self.toggle_panel_headers!
    settings = load_window_settings
    self.panel_headers = !panel_headers
    settings["timers"]["panel_headers"] = panel_headers
    save_window_settings(settings)
    panel_headers
  end

  # *tm headers -- the main "<icon> Category - Click to Track All" header
  # row per category (default on), and (per the user) the "Totals"/"From
  # Buffs/Spells"/"Grand Totals" section headers under *tm totals -- same
  # toggle covers both, since they're the same kind of thing (a label
  # above a group of rows). Distinct from *tm pheaders, which is the
  # spell-circle sub-headers. Each row's own icon (leftmost column) still
  # identifies its category either way, so turning this off just removes
  # the header text/click-to-track-all row, not the per-row identification.
  def self.toggle_category_headers!
    settings = load_window_settings
    self.category_headers = !category_headers
    settings["timers"]["category_headers"] = category_headers
    save_window_settings(settings)
    category_headers
  end

  def self.toggle_cat_offense!
    settings = load_window_settings
    self.cat_offense = !cat_offense
    settings["timers"]["cat_offense"] = cat_offense
    save_window_settings(settings)
    cat_offense
  end

  def self.toggle_cat_defense!
    settings = load_window_settings
    self.cat_defense = !cat_defense
    settings["timers"]["cat_defense"] = cat_defense
    save_window_settings(settings)
    cat_defense
  end

  def self.toggle_cat_both!
    settings = load_window_settings
    self.cat_both = !cat_both
    settings["timers"]["cat_both"] = cat_both
    save_window_settings(settings)
    cat_both
  end

  def self.toggle_bonuses!
    settings = load_window_settings
    self.show_bonuses = !show_bonuses
    settings["timers"]["show_bonuses"] = show_bonuses
    save_window_settings(settings)
    show_bonuses
  end

  def self.toggle_totals!
    settings = load_window_settings
    self.show_totals = !show_totals
    settings["timers"]["show_totals"] = show_totals
    save_window_settings(settings)
    show_totals
  end

  def self.toggle_bars!
    settings = load_window_settings
    self.show_bars = !show_bars
    settings["timers"]["show_bars"] = show_bars
    save_window_settings(settings)
    show_bars
  end

  # *tm setbonus <name>|<text> -- pins a fixed bonus sub-line for a name
  # that never carries effect-list.xml bonus data (an artifact/vissi
  # effect the game itself doesn't publish a formula for, e.g. Soul
  # Crusher or Lumnis' Enlightenment). Checked before NAME_BONUS_PROCS and
  # the normal Spell[] lookup, so it always wins if set.
  def self.set_manual_bonus!(name, text)
    settings = load_window_settings
    self.manual_bonuses = manual_bonuses.merge(UberSuiteTimers.key(name) => text)
    settings["timers"]["manual_bonuses"] = manual_bonuses
    save_window_settings(settings)
  end

  def self.clear_manual_bonus!(name)
    key = UberSuiteTimers.key(name)
    return false unless manual_bonuses.key?(key)

    settings = load_window_settings
    self.manual_bonuses = manual_bonuses.reject { |k, _v| k == key }
    settings["timers"]["manual_bonuses"] = manual_bonuses
    save_window_settings(settings)
    true
  end

  # Every name currently showing anywhere in the panel (all 4 normal
  # categories -- bucket categories are just a subset of these, so no
  # need to scan them separately), plus anything already tracked or
  # already manually-bonused. What *tm setbonus matches against to find
  # where the name ends and the bonus text begins when no "|" is given.
  def self.known_entry_names
    names = NORMAL_CATEGORIES.flat_map { |c| UberSuiteTimers.raw_category_entries(c).map { |name, _d, _s| name } }
    names += manual_bonuses.keys
    names += tracked.filter_map { |n| UberSuiteTimers.spell_lookup(n)&.name }
    names.compact.uniq
  rescue StandardError
    []
  end
end

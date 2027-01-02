# Player filters: patterns, settings and classifiers.

# *cwcustom1 -- a fixed, special-purpose layout replacing the entire
# panel (not layered on top of the normal one), per the user. Three real
# side-by-side columns -- Creatures (narrow, ~1/4 width) | Bounty | Gem
# Onslaught -- not one shared text column:
#   Row 1: Creature count | Bounty Status (bounty_status_line -- the
#          field that actually carries specifics, e.g. "Find 8 - a small
#          gold nugget", once known)                        | Onslaught
#          header ("Next Onslaught" or "<Location> Onslaught"), with a
#          fixed right-edge slot for the Empyrean kill counter (alien
#          emoji + bare count -- see EMPYREAN_KILL_NAMES/
#          track_empyrean_kills, counts only those specific Hive Onslaught
#          creatures, regardless of room claim, never reset by inactivity)
#   Row 2: Dead count     | complete-task button (bounty_action_line/
#          bounty_action_cmd, clickable), same column as the status line
#          above it                                          | (the
#          Onslaught time is in the calendar now: Lode.cal_onslaught_events)
#          -- plus a fixed right-edge slot, directly under row 1's alien counter, for the
#          flying-saucer "kills since last captain" counter
#          (EMPYREAN_SINCE_CAPTAIN_ICON) -- resets to 0 whenever a
#          battle-worn Empyrean captain's encounter ends (see
#          CAPTAIN_FLEE_PATTERN/CAPTAIN_DEFEATED_PATTERN/
#          reset_empyrean_since_captain_count!), counts back up again for
#          the next corridor-fighting phase
#   Row 3: Hazard count   | (blank)                          | (blank)
#   Row 4: hazard names, comma-separated, plain text, spanning the full
#          panel width (not confined to one of the three columns)
#   then the creature grid, hard-coded 3 columns, filled COLUMN-major
#   (down column 1 first, then column 2, then column 3) instead of the
#   row-major order every other layout in this script uses.
#   bounty_task_line ("Icemule Trace - Gem" etc.) is not shown at all in
#   this layout -- it's redundant with the count/icon on this same row and
#   never reflects specifics the way bounty_status_line does.
# Dead creatures are counted (the Row 2 count) AND stay in the creature
# list itself, in their same stable arrival-order slot, rather than
# disappearing once they die. Ignores every other display_*/
# hazard_display_mode/header_mode/grid_cols/grid_rows/grid_flow setting
# while active -- this
# is its own complete template, not a variation on the normal one.

# --- eplayer_sagapanel's filters, built in (see filters_extract.rb) ------------
# Copied at build time from eplayer_sagapanel.lic v1.0: the spam, flare, combat and
# animal filters with their saved settings, so they work without the Saga
# panel. While eplayer_sagapanel runs, its own filters are used instead.
# Edit them there and rebuild.

module LodeFilters
  extend self
  include Lich::Common if defined?(Lich::Common)
  SETTINGS_MUTEX = Mutex.new
  PLAYER_ROW_HEIGHT = 20
  PLAYER_COLUMN_WIDTH = 120
  PLAYER_HEADER_WIDTH = 200

  class << self
    attr_accessor :filter_spam,
                  :filter_animals,
                  :flare_filter_mode,
                  :combat_filter_mode,
                  :single_column,
                  :columns,
                  :show_filter_buttons,
                  :show_claim_status,
                  :show_movement,
                  :debug_filter_enabled,
                  :flare_patterns,
                  :hidden_player_detected,
                  :group_dirty,
                  :group_display,
                  :show_group_display,
                  :show_headers,
                  :saga_status_mode,
                  :show_profession_icons,
                  :profession_display_filter,
                  :profession_map,
                  :pending_parse_queue
  end

  BLOCKED_NOUNS = [
    "albatross", "badger", "bandicoot", "banishara", "bat", "baza", "bear", "beetle", "bloodhound", "boar", "boarrat", "bobcat", "bush", "bushwag", "buzzard", "caiverine", "caligos", "caracara", "caraval", "canid", "capybara", "castorides", "cat", "catamount", "cheetah", "chameleon", "cockatiel", "colocolo", "condor", "cougar", "coydog", "coyote", "crow", "culpeo", "curhound", "curwolf", "cygnet", "deerhound", "dhole", "dog", "dobrem", "elf-owl", "eagle", "falcon", "fennec", "ferret", "fishing", "fox", "foxhound", "frog", "fossa", "giraffe", "goshawk", "graiphel", "groundhog", "gryfalcon", "gannet", "hare", "harpy", "harrier", "hedgehog", "heron", "howler", "hound", "hawk", "hawk-eagle", "hispid", "hummingbird", "hyena", "iguana", "jackal", "jabady", "jaguar", "jaguarundi", "jungle", "karet", "kingfisher", "kite", "kodkod", "ledisa", "lemur", "leopard", "lion", "lizard", "loper", "lugger", "lynx", "macaw", "magpie", "maned", "margay", "marmot", "marmoset", "mastiff", "melomys", "merlin", "mink", "mongoose", "monkey", "mole", "mouse", "mudcat", "muskrat", "muzzlerat", "narmo", "nutria", "ocicat", "ocelot", "oncilla", "opossum", "osprey", "owl", "panther", "parakeet", "parrot", "passo", "pelican", "penguin", "peregrine", "petrel", "phantom", "phantasma", "pigeonhawk", "pitohui", "porcupine", "pterosaur", "puppet", "puma", "puppy", "pygmy-parrot", "rabbit", "raccoon", "raptor", "rasper", "rat", "raven", "redtail", "ringtail", "rockrat", "rodent", "rowl", "sandrat", "samoyed", "saker", "screech-owl", "seal", "seagull", "seahawk", "sealion", "seal-pup", "serpent", "serval", "shrika", "shrike", "skua", "sloth", "snowcat", "snow-owl", "sparrowhawk", "spirit", "spider", "squirrel", "stratis", "swift", "tanuki", "tamarin", "tarsier", "tigrina", "tiger", "toad", "tothis", "toucan", "trakel", "tunnelcat", "turtle", "vole", "vulture", "warthog", "weasel", "whale", "whiskrat", "wildcat", "wolf", "wolfhound", "wolverine", "woodchuck", "woodpecker", "woodshrew", "wombat", "wyrdling", "viper", "mandrake", "lamb", "scarab", "teadragon", "kitten"
  ].freeze

  PW_DEFAULT_WINDOW_SETTINGS = {
    "playerwindow" => {
      "single_column"             => false,
      "columns"                   => 2,
      "filter_animals"            => false,
      "flare_filter_mode"         => "off",
      "combat_filter_mode"        => "off",
      "filter_spam"               => true,
      "show_filter_buttons"       => true,
      "show_claim_status"         => true,
      "show_movement"             => true,
      "saga_status_mode"          => "unicode",
      "show_profession_icons"     => false,
      "profession_display_filter" => nil,
      "show_group_display"        => true,
      "show_headers"              => true
    },
  }.freeze

  SAGA_STATUS_MODES = %w[text unicode emoji].freeze
  PROFESSION_NAMES = %w[Warrior Rogue Wizard Cleric Empath Sorcerer Ranger Bard Monk Paladin].freeze

  def load_flare_patterns_file
    scripts_dir = "#{$script_dir}"
    flare_patterns_filename = "flare_patterns.rb"
    flare_patterns_path = File.join(scripts_dir, flare_patterns_filename)

    return false unless File.exist?(flare_patterns_path)

    load flare_patterns_path
    true
  rescue StandardError
    false
  end

  def deep_merge_hash(base, override)
    base.merge(override) do |_k, base_val, override_val|
      if base_val.is_a?(Hash) && override_val.is_a?(Hash)
        deep_merge_hash(base_val, override_val)
      else
        override_val
      end
    end
  end

  # Flare procs are wrapped in "** ... **" and end in "!" or "..." --
  # confirmed against real logged flares (scepter/mace procs, spirit
  # warden strikes, etc.) covering the vast majority on its own, without
  # needing a per-flare-type entry in flare_patterns.rb. Kept as a
  # fallback alongside the curated DMGFLARE_PATTERNS/NODMGFLARE_PATTERNS
  # list (not a replacement for it) in case a flare's own text ever
  # doesn't fit this shape.
  GENERIC_FLARE_PATTERN = /(?:\*\*[^\r\n]*(?:!|\.\.\.)\s*\*\*|\*\*\s*Exploding in a tumbling current of frothy foam|suddenly lights up with hundreds of tiny blue sparks!|You hear the soft tinkle of rolling dice, followed by the sound of coins dropping!)/.freeze

  # Flares the shared flare_patterns.rb does not know, read from play: the
  # jewelry's barbs in the colours other than its "Fiery red", and the three
  # lines of a worn thing's shadows answering an attack that missed you.
  # Never a line of something striking you.
  LODE_FLARE_PATTERNS = [
    /\b[a-z]+ barbs uncoil from the shadows nearby and lash out at (?!you\b)/,
    /Shadows ripple across your [^.!]+? as the attack slips past you, coiling back outward in a hungry, retaliatory lash\./,
    /Tendrils of darkness lurch forward, striking (?!you\b)/,
    /The restless shadows surrounding your [^.!]+? withdraw, slipping back into stillness\./
  ].freeze

  # What your own abilities and worn things do by themselves, hidden by COMBAT
  # ALL and YOU whatever the flare filter is set to: the flares above, a
  # gemstone's living earth, and the strength an absorbed spell gives you.
  # Never a line of something striking you.
  COMBAT_OWN_PROCS = Regexp.union(*LODE_FLARE_PATTERNS, /\ALiving earth erupts around (?!you\b)/,
                                  /\AYour strength swells and you are fortified by the absorbed energy!/).freeze

  def load_flare_filter_patterns
    patterns = [GENERIC_FLARE_PATTERN, *LODE_FLARE_PATTERNS]
    patterns.concat(DMGFLARE_PATTERNS.values) if defined?(DMGFLARE_PATTERNS) && DMGFLARE_PATTERNS.is_a?(Hash)
    patterns.concat(NODMGFLARE_PATTERNS.values) if defined?(NODMGFLARE_PATTERNS) && NODMGFLARE_PATTERNS.is_a?(Hash)
    patterns.select { |pattern| pattern.is_a?(Regexp) }
  end

  def claim_label
    LodeCreatures.claim_owned_room? ? "True" : "False"
  rescue StandardError
    "False"
  end

  def claim_status_text
    show_claim_status ? " CLAIM: #{claim_label}" : ""
  end

  def window_settings_path(name: Char.name)
    # Use $data_dir and XMLData.game for Lich data structure
    base_dir = "#{$data_dir}#{XMLData.game}/#{name}"
    Dir.mkdir("#{$data_dir}#{XMLData.game}") unless File.exist?("#{$data_dir}#{XMLData.game}")
    Dir.mkdir(base_dir) unless File.exist?(base_dir)
    File.join(base_dir, "lichwindows.yaml")
  end

  LICHWINDOWS_PERMITTED_CLASSES = [Hash, Array, String, Integer, Float, TrueClass, FalseClass, NilClass].freeze

  # The settings hash in lichwindows.yaml, or nil when it can't be read as one.
  # The file is shared with the other window scripts, which rewrite it
  # whenever they save, so a read can land mid-write and see a cut-off or
  # empty file. Tries a second time before giving up; a file that is still
  # empty then is really empty (blank_ok) and safe to treat as {}.
  def read_window_settings_file(filename, blank_ok: false)
    2.times do |attempt|
      sleep 0.05 if attempt.positive?
      raw = File.read(filename)
      return {} if raw.strip.empty? && blank_ok && attempt.positive?

      parsed = begin
        YAML.safe_load(raw, permitted_classes: LICHWINDOWS_PERMITTED_CLASSES, aliases: false)
      rescue StandardError
        nil
      end
      return parsed if parsed.is_a?(Hash)
    end
    nil
  rescue StandardError
    nil
  end

  def load_window_settings(name: Char.name)
    filename = window_settings_path(name: name)
    settings_hash = nil

    if File.exist?(filename) && name == Char.name
      parsed = read_window_settings_file(filename, blank_ok: true)
      unless parsed
        # Defaults in memory only: writing them would erase every other
        # window script's section of the shared file.
        respond "Playerwindow: #{filename} could not be read. Using default settings; the file was left as it is."
        parsed = {}
      end
      settings_hash = deep_merge_hash(PW_DEFAULT_WINDOW_SETTINGS, parsed)
    elsif !File.exist?(filename) && name != Char.name
      echo "Window settings: Attempt to load a profile (#{name}) that does not exist."
      settings_hash = nil
    elsif !File.exist?(filename) && name == Char.name
      echo "Window settings: No current settings found. Loading defaults..."
      settings_hash = deep_merge_hash(PW_DEFAULT_WINDOW_SETTINGS, {})
      File.write(filename, settings_hash.to_yaml)
    else
      echo "Window settings: Unknown error loading profile (#{name})"
      settings_hash = nil
    end

    settings_hash
  rescue StandardError => e
    respond "Playerwindow: error loading window settings (#{e.message}). Using defaults; the file was left as it is."
    deep_merge_hash(PW_DEFAULT_WINDOW_SETTINGS, {})
  end

  def save_window_settings(settings, name: Char.name)
    filename = window_settings_path(name: name)
    File.write(filename, settings.to_yaml)
  end

  # Every write to lichwindows.yaml goes through here: one at a time, on a
  # fresh read, and never over a file that can't be read (that would wipe
  # the other window scripts' sections). The in-memory setting still
  # applies when the save is skipped. Returns true when saved.
  def update_player_settings(changes)
    SETTINGS_MUTEX.synchronize do
      filename = window_settings_path
      settings = File.exist?(filename) ? read_window_settings_file(filename, blank_ok: true) : {}
      unless settings
        respond "Playerwindow: #{filename} could not be read, so this change was not saved. The file was left as it is."
        return false
      end
      settings["playerwindow"] = {} unless settings["playerwindow"].is_a?(Hash)
      settings["playerwindow"].merge!(changes)
      save_window_settings(settings)
      true
    end
  end

  def update_player_setting(key, value)
    update_player_settings(key => value)
  end

  # One profession roster shared by every character on this game instance
  # (data/<game>/playerwindow_professions.yaml), instead of each character's
  # own lichwindows.yaml -- a *lode roster on any character now shows up on all
  # of them.
  def shared_profession_map_path
    File.join("#{$data_dir}#{XMLData.game}", "playerwindow_professions.yaml")
  end

  def sanitize_profession_map(raw)
    return {} unless raw.is_a?(Hash)

    raw.each_with_object({}) do |(name, profession), map|
      name = name.to_s.strip.downcase
      profession = profession.to_s
      next if name.empty? || !LodeFilters::PROFESSION_NAMES.include?(profession)

      map[name] = profession
    end
  end

  def read_shared_profession_map
    path = shared_profession_map_path
    File.exist?(path) ? sanitize_profession_map(YAML.load_file(path)) : {}
  rescue StandardError
    {}
  end

  # First run with no shared file yet: fold every character's old
  # per-character profession_map into it, so nothing already parsed is lost.
  def load_shared_profession_map
    SETTINGS_MUTEX.synchronize do
      path = shared_profession_map_path
      return read_shared_profession_map if File.exist?(path)

      map = {}
      Dir.glob(File.join("#{$data_dir}#{XMLData.game}", "*", "lichwindows.yaml")).each do |file|
        data = YAML.load_file(file) rescue nil
        map.merge!(sanitize_profession_map(data.is_a?(Hash) ? data.dig("playerwindow", "profession_map") : nil))
      end
      File.write(path, map.to_yaml)
      map
    end
  rescue StandardError
    {}
  end

  # Merges into whatever's on disk rather than overwriting it, so two
  # characters running at once never erase each other's parses -- and
  # picks up the other session's additions in memory while it's at it.
  def save_profession_map!
    SETTINGS_MUTEX.synchronize do
      merged = read_shared_profession_map.merge(profession_map)
      LodeFilters.profession_map = merged
      File.write(shared_profession_map_path, merged.to_yaml)
    end
  end

  def center_text(text, width = 80)
    trimmed = text.to_s.strip
    return trimmed if trimmed.empty?

    pad = [(width - trimmed.length) / 2, 0].max
    (" " * pad) + trimmed
  end

  def plain_text(line)
    line.to_s.gsub(/<[^>]*>/, " ").gsub(/\s+/, " ").strip
  end

  def roundtime_prompt_line?(line)
    line.to_s.match?(/<prompt\b[^>]*>\s*(?:R(?:&gt;|>)|&gt;|>)\s*<\/prompt>/i)
  end

  def prompt_line?(line)
    line.to_s.match?(/<prompt\b[^>]*>.*?<\/prompt>/i)
  end

  # Takes text the caller has already stripped, so the hook does not strip
  # the same line a second time.
  def combat_damage_line?(plain_line)
    plain_line.match?(/\.\.\.\s+(?:(?:and hit for|and cause)\s+)?\d+\s+points? of damage!/i)
  end

  def combat_death_line?(line)
    LodeFilters.fast(/collapses to the ground\, dead\.|succumbs to death\.|form goes still\.|surrendering to death\.|surrenders to death\.|life goes out of|as the power animating| collapses\, life|\, lifeless\.|animation departs?|collapses into a puddle|talons and feathers\.|many eyes close\.|death claims|ground\, still\.|goes still in death\.|ground\, unmoving\.|begins (?:to lose|losing) cohesion\.|at last going still\.|sags\, lifeless\,|becoming completely still\.|\, then goes still\.|the ground\, motionless\.|side and dies\.|and goes still\,|before expiring\.|dissolve from the bottom up\!|the life fading from|movement completely ceases\.|and collapses into the water\.|and into nothingness\!|a silhouette onto the ground beneath|collapses\, wings folding limply against|before collapsing\, lifeless\,|succumbs to death\, a|eyes go wide and surprised\.|explodes forth in a dazzling torrent\, searing the ground|belches a cloud of viridian cinders\, collapsing with a last wild spasm\.|slathering and gnashing\, until death stills|undulating madly before going pathetically still\.|features as death spasms rock/i).match?(line.to_s)
  end

  # Recognizes combat lines with lich-5's own Gemstone combat definitions --
  # the same source combatstream.lic classifies from -- instead of the
  # hand-rolled "You swing/slash/..." + AS:/CS:/SSR/SMR regex this filter
  # used before. Covers far more than self-initiated attacks: any
  # resolution roll, damage line, attack (self or otherwise), outcome,
  # flare, status, UCS, spell loss, sequence, assault, crit-rider or crit-
  # rank flavor text, and (on lich-5 newer than 5.21) the scattered
  # Definitions::Messages family. Unlike combatstream.lic, this never
  # routes anything anywhere -- the filter below just drops what classifies
  # (that's the whole point: omit it, not move it to another window).
  module CombatClassifier
    CANDIDATES = [
      [:resolution, 'Definitions::Resolutions', :parse],
      [:damage,     'Definitions::Damage',      :parse],
      [:attack,     'Parser',                   :parse_attack],
      [:outcome,    'Definitions::Outcomes',    :parse],
      [:flare,      'Definitions::Flares',      :parse],
      [:status,     'Definitions::Statuses',    :parse],
      [:ucs,        'Definitions::UCS',         :parse],
      [:spell_loss, 'Definitions::SpellLosses', :parse],
      [:sequence,   'Definitions::Sequences',   :parse_start],
      [:sequence,   'Definitions::Sequences',   :parse_end],
      [:assault,    'Definitions::Assaults',    :parse_start],
      [:assault,    'Definitions::Assaults',    :parse_end],
      [:crit_rider, 'Definitions::Resolutions', :crit_rider_line?]
    ].freeze

    def self.build(gemstone = Lich::Gemstone)
      combat = gemstone.const_get(:Combat, false)
      families = CANDIDATES.filter_map do |family, path, meth|
        mod = lookup(combat, path)
        [family, mod.method(meth)] if mod.respond_to?(meth)
      end

      messages = lookup(combat, 'Definitions::Messages')
      families << [:message, ->(line) { messages.scan(line).any? }] if messages.respond_to?(:scan)

      crits = lookup(gemstone, 'CritRanks')
      families << [:crit, ->(line) { crits.parse(line).any? }] if crits.respond_to?(:parse)

      families
    end

    def self.lookup(root, path)
      path.split('::').reduce(root) do |ns, name|
        ns&.const_defined?(name, false) ? ns.const_get(name, false) : nil
      end
    end

    # @return [Array(Symbol, Object), nil] the first family that recognizes
    #   line plus that matcher's own result (e.g. parse_attack's hash, whose
    #   :inbound flag marks an attack aimed at us), or nil
    def self.classify(families, line)
      families.each do |family, matcher|
        result = matcher.call(line)
        return [family, result] if result
      end
      nil
    end
  end

  # A long "phrase|phrase|..." regex, tried one phrase at a time. Same
  # matches as the whole regex, but each phrase on its own gets the regex
  # engine's fast literal search, which one giant alternation can't use:
  # on a replayed 8,000-line session the filter's long phrase lists took
  # about 1,440 us a line as written and 160 us split. Only for rules that
  # test whether a line matches; captures ($1, $~) are not set.
  class AnyOf
    OPTION_BITS = Regexp::IGNORECASE | Regexp::EXTENDED | Regexp::MULTILINE

    def initialize(regex)
      options = regex.options & OPTION_BITS
      @parts = AnyOf.split(regex.source).map { |part| Regexp.new(part, options) }
    end

    def match?(text)
      @parts.any? { |part| part.match?(text) }
    end

    # `line =~ matcher` calls this for anything that isn't a Regexp.
    def =~(text)
      match?(text) ? 0 : nil
    end

    # Splits a regex source at its top-level "|": not inside a group or a
    # character class, and not escaped.
    def self.split(source)
      parts = []
      part = +""
      depth = 0
      in_class = false
      escaped = false
      source.each_char do |char|
        if escaped
          escaped = false
        elsif char == "\\"
          escaped = true
        elsif in_class
          in_class = false if char == "]"
        elsif char == "["
          in_class = true
        elsif char == "("
          depth += 1
        elsif char == ")"
          depth -= 1
        elsif char == "|" && depth.zero?
          parts << part
          part = +""
          next
        end
        part << char
      end
      parts << part
    end
  end

  FAST_MATCHERS = {}.compare_by_identity

  # The AnyOf for a regex literal, built the first time that literal runs.
  def fast(regex)
    FAST_MATCHERS[regex] ||= AnyOf.new(regex)
  end

  INBOUND_ATTACK_TEXT = /\b(?:at|toward|towards) you\b|\btries to \w+ you\b/i.freeze
  # Social emotes aimed at you ("Amerek waves at you.") are not attacks.
  # Only the bare emote is matched: "waves an oak wand at you" and
  # "gestures at you" (a spell) still count as inbound.
  SOCIAL_AT_YOU = /\b(?:smiles?|grins?|winks?|nods?|bows?|waves?|glances?|looks?|stares?|gazes?|peers?|laughs?|chuckles?|giggles?|beams?|blinks?|frowns?|scowls?|glares?|pouts?|leers?|snickers?|smirks?|points?|squints?|shrugs?|sighs?|cackles?|grimaces?|blows? a kiss|raises? an eyebrow)(?: \w+ly)? (?:at|toward|towards) you\b/i.freeze

  def inbound_attack_text?(plain_line)
    return false if plain_line =~ /\A\s*You\b/ || plain_line =~ /\b(?:says|asks|exclaims|whispers),\s*["']/i
    return false if plain_line.match?(SOCIAL_AT_YOU)

    plain_line.match?(INBOUND_ATTACK_TEXT)
  end

  # The Hinterwilds' storms, as they come and as they hurt: no creature's, and they end a creature's attack on you.
  # (Lich knows the other cold lines as the environment's.)
  WEATHER_STARTS = ["Gusting winds fling", "Howling wind blows", "Bitter polar winds whip", "Stormwinds whip", "The fury of the storm assails",
                    "A brief lull in the cutting wind", "Terrible cold rips at your", "You shiver uncontrollably as the cold",
                    "An illusion of warmth blossoms in your flesh", "The freezing cold winds shriek"].freeze
  WEATHER = /\A#{Regexp.union(WEATHER_STARTS)}\b/.freeze
  # The creature you knocked off its feet, falling past you (when it lands on you, the line goes on "In a vain attempt, you leap ...").
  TOPPLES_PAST_YOU = /\btopples toward you!\s+You leap to the side and avoid\b/.freeze
  # A creature's link: the game puts creatures in bold, and your own gear and other things not.
  CREATURE_LINK = /<pushBold\/>(?:[A-Za-z]+ )?<a exist="\d/.freeze
  CREATURE_FIRST = /\A\s*#{CREATURE_LINK.source}/.freeze
  # What is done to you without a word before it.
  STRUCK = /\AYou are struck!/.freeze

  # For the YOU mode: whose attack a line starts.
  # @return [Boolean, nil] true for a creature's on you, false for any other, nil when the line starts none
  def creature_attack_on_you(line, plain_line, family, result)
    return false if family.nil? && plain_line.match?(WEATHER)

    at_you = inbound_attack_text?(plain_line) && family != :crit && !plain_line.match?(TOPPLES_PAST_YOU)
    return true if family.nil? && plain_line.match?(STRUCK)
    case family
    when :attack
      found = result.is_a?(Hash) ? result : {}
      # Lich can miss that it is you ("tries to bite into you!"): then it names no other creature.
      told = at_you
      at_you ||= found[:inbound] || (found.dig(:target, :id).nil? && line.match?(CREATURE_LINK) && happens_to_you?(line, plain_line))
      return false unless at_you

      by = found[:attacker]
      return true if by && by[:id].to_i.positive?
      # A thing of the room that strikes you ("a bolt of electricity streaks toward you!") is an attack on you as well;
      # the weather names no thing and stays out.
      return true if told && by && by[:name] == 'environment' && line.match?(/<a exist="\d/)
      return false if by && (by[:id].to_i.negative? || %w[self environment].include?(by[:name]))
    when :outcome
      return true if plain_line.match?(YOU_DEFEND)
      return nil unless at_you
    when :sequence, :assault
      return plain_line.match?(/\bbeneath you\b/i)
    else
      return nil unless at_you
    end
    # No name to go by: a hidden creature's attack names nobody, a player's has their link.
    !line.match?(/<a exist="-/)
  end

  # A creature's attack on another player: YOU shows that as well. Lich names the
  # creature, and says that whom it went for is no creature (foreign_target).
  def creature_attack_on_player?(line, family, result)
    return false unless family == :attack && result.is_a?(Hash) && result[:foreign_target] && !result[:inbound]

    by = result[:attacker]
    by.is_a?(Hash) && by[:id].to_i.positive? && line.match?(/<a exist="-\d/)
  end

  # Something a creature or a spell does to you ("Flames erupt to consume you!"), by no player.
  def happens_to_you?(line, plain_line)
    return false if plain_line.match?(/\AYou\b/) || line.match?(/<a exist="-|<preset/)

    line.include?('<a exist="') ? plain_line.match?(/\byou\b/i) : plain_line.match?(/\byou!\z/i)
  end

  # "you" as the one it is done to: "strikes you in a blinding flash", "engulf you!", and not "as you turn", "you feel".
  DONE_TO_YOU = /\b[a-z]+ (?<!\bas |\band |\bbut |\bif |\bwhen |\bwhile |\bthat |\bthen |\bso |\bor |\buntil )you(?:[!.,;]|\z| (?:in|with|to|into|from|off|back|down|across|aside|away|for|on|at|by|like|through|over|under)\b)/.freeze

  # After a roll nobody claimed: a line that says it struck you ("Searing lightning strikes you in a blinding flash ...").
  # It names nobody else, and no sentence of it starts with "You", which is you acting.
  def done_to_you?(line, plain_line)
    return false if line.include?('<a exist="') || line.include?("<preset") || plain_line.match?(/(?:\A|[.!?]\s+)You\b/)

    plain_line.match?(DONE_TO_YOU)
  end

  # A line that starts with a creature and says what it did to you ("A troll throws its arms around you!"):
  # this alone may start an attack on you inside a block that is hidden.
  def creature_does_to_you?(line, plain_line)
    line.match?(CREATURE_FIRST) && plain_line.match?(DONE_TO_YOU)
  end

  # A flare in asterisks is gear striking: yours at the creature ("** A spike on your shield jabs into the troll! **"),
  # unless it only names you, which is the creature's at you ("** The club flares and burns you! **").
  # One that names no creature may be your cloak flaring before the blow: that counts only once the attack is over.
  # The lines of armor and shields taking a blow have no asterisks.
  def flare_strikes_back?(line, plain_line, attack_over)
    return false unless plain_line.lstrip.start_with?("**") && (attack_over || line.match?(CREATURE_LINK))

    !(plain_line.match?(/\byou\b/i) && !plain_line.match?(/\byour\b/i))
  end

  # A line about a creature and not about you ("your" may be in it: "... seeps out of your lips toward a troll").
  def creature_alone?(line, plain_line)
    line.match?(CREATURE_LINK) && !plain_line.match?(/\byou\b/i)
  end

  # You against a blow, whatever words it came in.
  YOU_DEFEND = /\byou (?:barely |just |gracefully |skillfully |easily )?(?:manage to )?(?:block|parry|evade|dodge|interpose|avoid|outmaneuver)\b/i.freeze

  # An attack on you that is over without damage: you defended, or it missed.
  ATTACK_OVER = Regexp.union(YOU_DEFEND, /\A\s*(?:A clean miss\.|Warded off!)/).freeze

  # Your own death and the time left: no filter hides them, nor what comes with them.
  # (The SPAM filter takes a line that ends in "..." for a spell prep.)
  # How many lines of a hidden block are kept, to show again should you die before the prompt.
  HIDDEN_BLOCK_MOST = 40
  OWN_DEATH = /\A(?:It seems you have died\b|\.\.\.departing in \d+ )/.freeze

  # Lich's combat definitions, built once. If they can't be built (an older
  # or half-loaded Lich), say so once and try again every 30 seconds rather
  # than leave the Combat Filter silently doing nothing for the session.
  def combat_families
    return @combat_families if @combat_families && !@combat_families.empty?

    now = Time.now
    return [] if @combat_families_retry_at && now < @combat_families_retry_at

    @combat_families = CombatClassifier.build
    raise "no combat definitions found" if @combat_families.empty?

    @combat_families
  rescue StandardError, ScriptError => e
    @combat_families_retry_at = (now || Time.now) + 30
    unless @combat_families_warned
      @combat_families_warned = true
      respond "Playerwindow: Combat Filter can't load Lich's combat definitions (#{e.class}: #{e.message}). Retrying every 30 seconds."
    end
    @combat_families = []
  end

  # Room and container listings: XML the combat definitions can never match
  # (Lich's own combat processor skips component lines too), and far the
  # slowest lines to run them against.
  # Both spellings occur: the game sends room name/desc/objs/players and
  # exits as <component id=...> or <compDef id=...> depending on the packet.
  # Missing compDef here ran the combat definitions over the longest lines
  # the server sends (about 100 of them a session), and left them droppable
  # by the generic combat-block rule.
  def non_combat_xml_line?(line)
    line.include?("<component id=") || line.include?("<compDef id=") ||
      line.start_with?("<exposeContainer", "<container", "<clearContainer", "<inv ")
  end

  # Who made the attack on this line, for the DMG mode damage totals: "You",
  # a player's name, or a creature's name; nil if no one is named.
  COMBAT_PRONOUNS = /\A(?:he|she|it|they|him|her|his|its|their|them)\z/i.freeze

  def combat_actor(line, plain_line)
    return "You" if plain_line.match?(/\AYou\b/)

    link = line.match(/<a exist="-?\d+" noun="([^"]+)">([^<]+)<\/a>/)
    return nil unless link

    link[2].match?(COMBAT_PRONOUNS) ? link[1] : link[2]
  end

  # The Combat Filter, cycled in this order by *lode filter combat:
  #   "all"     - hides every recognized combat line, even AS/DS/CS/TD/SMR
  #               resolution rolls and damage numbers.
  #   "you"     - "all", but a creature's attack on you or on another player
  #               shows, with its rolls and its damage. No player's does.
  #   "numbers" - keeps attack/resolution lines and every damage line as-is
  #               (uncondensed); drops only the combat flavor in between.
  #   "damage"  - same as "numbers", but damage lines are rolled into one
  #               "N points of damage total (M hits)!" line per round.
  #   "off"     - no filtering or condensing at all.
  COMBAT_FILTER_MODES = %w[all you numbers damage off].freeze

  # Whether a mode hides attacks, rolls and damage (YOU: but for a creature's on a player).
  def hides_combat?(mode) = %w[all you].include?(mode)

  # What somebody else does to a creature, which no attack rule knows as one (the
  # opening of a weapon technique, a flourish between two blows): the line opens with
  # another player of the room, names a creature you can fight and says nothing of you,
  # or is the end of such a move. Never speech, never a search or a skinning (BATTLE's
  # own switch is for those), never the room's own text, and never what a creature does
  # to a player: that line opens with the creature.
  OTHERS_MOVE_TARGET = /\AYou are now targeting .+\.\z/.freeze
  OTHERS_MOVE_ENDS = Regexp.union(/\ABloodstained light spills down from the heavens in an undulating deluge, bathing /,
                                  /\AFlowing with deadly grace, \w+ smoothly reverses the direction of \w+ blade and slashes again!\z/,
                                  /\AThe mesmerizing sway of body and blade glides to its inevitable end with one final twirl of \w+'s /,
                                  /\AWith a broad flourish, \w+ sweeps \w+ .+ into a whirling display /).freeze
  OTHERS_MOVE_NOT = /"|\b(?:you|your|yours|yourself)\b|\b(?:search|skinn|gather|loot|point|nod|wave|smile|bow|whisper)(?:s|es|d|ed|ded|ing|ding)?\b/i.freeze
  # What a creature does, told with the player's name first: never this rule's to hide.
  OTHERS_MOVE_FOE = /\A\s*(?:[A-Z][a-z]+ (?:manages to (?:evade|dodge|block|parry)|notices|is \w+(?: \w+){0,4} by)\b|An empty void opens beside)|\bmental struggle\b|\bglances in \w+ direction\b/.freeze
  OTHERS_MOVE_ROOM = /<style|<component|<inv |You also see|Also here/.freeze # (a room's own text, or a list)

  def others_move?(line, plain_line)
    plain = plain_line.strip
    return true if plain.match?(OTHERS_MOVE_TARGET)
    return false if plain.match?(OTHERS_MOVE_NOT) || plain.match?(OTHERS_MOVE_FOE) || line.match?(OTHERS_MOVE_ROOM)
    return true if plain.match?(OTHERS_MOVE_ENDS)

    # (scenery has an id below zero as a player has: the first link has to be somebody in the room)
    first = line.match(/<a exist="(-?\d+)" noun="([^"]+)"/) or return false
    return false unless first[1].start_with?('-') && others_here.include?(first[2])

    foes = others_foes
    line.scan(%r{<pushBold/>[^<]*<a exist="(\d+)"}).flatten.any? { |id| foes.include?(id) }
  end

  # The room's other players by name, and the ids of what can be fought or lies dead here:
  # a mount, a companion or a shopkeeper is none of those.
  def others_here
    me = Char.name.to_s
    (GameObj.pcs || []).map { |pc| pc.noun.to_s }.reject { |name| name.empty? || name == me }
  rescue StandardError
    []
  end

  def others_foes
    [GameObj.targets, GameObj.dead].flat_map { |all| all.to_a.map { |one| one.id.to_s } }
  rescue StandardError
    []
  end

  # Reads the persisted mode, migrating the old boolean "filter_combat_math"
  # setting (true -> "numbers", false/missing -> "off") for anyone upgrading
  # from before the 3-state cycle existed.
  def normalize_combat_filter_mode(pw)
    mode = pw["combat_filter_mode"]
    return mode if LodeFilters::COMBAT_FILTER_MODES.include?(mode)

    pw["filter_combat_math"] ? "numbers" : "off"
  end

  # Three-state Flare Filter, cycled in this order by *lode filter flares:
  #   "all" - hides every flare, yours and other players'.
  #   "3p"  - hides only flares that name another player (any PC name in
  #           the line that isn't Char.name); yours still show.
  #   "off" - no flare filtering.
  FLARE_FILTER_MODES = %w[all 3p off].freeze

  # Reads the persisted mode, migrating the old boolean "filter_flares"
  # setting (true -> "all", false/missing -> "off").
  def normalize_flare_filter_mode(pw)
    mode = pw["flare_filter_mode"]
    return mode if LodeFilters::FLARE_FILTER_MODES.include?(mode)

    pw["filter_flares"] ? "all" : "off"
  end

  def cycle_flare_filter_mode!
    modes = LodeFilters::FLARE_FILTER_MODES
    current = modes.include?(LodeFilters.flare_filter_mode) ? LodeFilters.flare_filter_mode : "off"
    LodeFilters.flare_filter_mode = modes[(modes.index(current) + 1) % modes.length]
  end

  # Ascension gemstone/dust finds share a flare's "** ... ! **" shape but must
  # never be filtered -- a 10/11 geode find was once swallowed
  # by the generic flare pattern.
  # "*** ... ***" banners are game announcements (Nyessem denizen alerts,
  # library notices, raffle wins), not flares: flares use two asterisks.
  NOT_A_FLARE = /A glint of light catches your eye, and you notice|scintillating mote of gemstone dust|\*\*\*[^*]*\*\*\*/.freeze

  # The dice math under an attack, cast or maneuver: AS/DS, UAF/UDF, CS/TD,
  # [SMR/SSR result: ...] and "1d100: N + Modifiers: N == N". Combat DMG hides
  # these, for attacks at you as well as yours; NUM and OFF show them.
  # Second line of a flare already counted by the DMG summary (a somnis
  # mace's mana drain spilling into you), so one flare isn't counted twice.
  FLARE_FOLLOW_ON = /overflows into you!/.freeze

  # Your roundtime, as an action's last lines say it.
  COMBAT_ROUNDTIME = /\A\s*(?:Roundtime: \d+ sec\.|Roundtime changed to \d+ seconds?\.|Cast Roundtime \d+ Seconds?\.)\s*\z/.freeze
  COMBAT_ROLL_LINE = /\A\s*(?:AS: [+-]?\d+ vs DS:|UAF: [+-]?\d+ vs UDF:|CS: [+-]?\d+ - TD:|\[(?:SMR|SSR|Roll) result:|\d+d100: -?\d+ \+ Modifiers:)/.freeze

  # Extra combat-adjacent noise hidden only in Combat ALL mode -- the stance
  # flipping, gear readying, sigil/buff upkeep and recovery messages that
  # repeat every fight but aren't part of the lich combat definitions.
  COMBAT_ALL_NOISE = Regexp.union(
    /\AYou are now in an? \w+ stance\.\z/,
    /\AYou can't skin anything in here!\z/,
    /\AYou feel ready to use .+ once again\.\z/,
    /\AAs you concentrate on your sigil, /,
    /\AYour heightened awareness of your foes fades away\.\z/,
    /\AYou feel fully energetic again\.\z/,
    /\AYou feel at full magical power again\.\z/,
    /\AYou suddenly feel less light-footed\.\z/,
    /\ABlood red mist erupts from your .+? and engulfs you!\z/,
    /\AThe arcane fury within you subsides\.\z/,
    /\AThe rush of power from your mystic tattoo fades\.\z/,
    /\AYou remove an? .*\b(?:mace|greatshield|shield|sword|katar|pata|staff|axe|hammer|dagger|scimitar|spear|blade|bow) .*from in your .+\.\z/
  ).freeze

  # 2026 custom spell preps, both the seen and the hidden-caster versions.
  # Names arrive wrapped in <a> tags, so nothing here is anchored.
  CUSTOM_SPELL_PREPS_2026 = Regexp.union(
    /Stark light hardens around .+, throwing sharp-edged shadows, as \w+ steels/,
    /Sharp light hardens in a severe beam, throwing sharp-edged shadows\./,
    /Emberlike light kindles in the air, drifting down like ash/,
    /Emberlike light kindles in the air around .+, drifting down like ash as/,
    /rattles off an incantation in an eager, breathless rush\./,
    /An eager, rapid-fire incantation spills from unseen lips/,
    /flurry of brilliant and colorful sugar crystal sparkles dances around/,
    /A bright laugh rings out as a flurry of candy-bright sparkles/,
    /A copper shimmer creeps across .+ hands like a patina\./,
    /A copper shimmer appears in the air, taking the shape of patinated hands\./,
    /Dusky light gathers (?:at .+ brow, forming a tarnished halo|like a tarnished halo as a voice)/,
    /hums an eerie tune to (?:himself|herself|themselves)\./,
    /An eerie tune rises from somewhere close\./,
    /snaps \w+ fingers, releasing a lively shower of dancing golden motes\./,
    /The sharp snap of fingers echoes nearby, accompanied by a sudden shower of dancing golden motes\./,
    /[Aa]shen runes char themselves into the air/,
    /speaks an incantation in a low, even cadence, each word set down like a stone\./,
    /draws in a steadying breath and exhales a slow, quiet incantation\./,
    /Someone nearby breathes out a slow, quiet incantation\./,
    /narrows \w+ eyes to a cold, determined glare\./,
    /shoots a furtive glance around as \w+ mutters something under \w+ breath\./,
    /You hear a faint muttering from somewhere nearby\./,
    /Threads of ember orange mana wind (?:up .+ arms|in the air) and gutter like dying coals\./,
    /Wan motes drift up .*and wink out .*keening wail\./,
    /Misty pink dreamphlox petals cascade from/,
    /cuts angular runes with sharp flicks of \w+ hand, \w+ face lit with the carved grin of a jack-o'-lantern\./,
    /A glowing jack-o'-lantern flickers into being in midair, hovers a moment, and blinks away\./,
    /a shiver of force ripples from \w+, the light dimming a shade in its passing\./,
    /A shiver of force ripples through the area, the light dimming a shade in its passing\./,
    /face flushes as an incantation spills from \w+ lips\./,
    /An incantation spills from unseen lips, low and rushing\./,
    /Spectral leaves in rust and gold spiral .*scatter on an unfelt breeze/,
    /Jagged lines of sanguine light rend the air/,
    /Sepulchral shadows pool (?:beneath .+|along the ground)\./,
    /chirps a merry little tune that rings/,
    /A merry little tune is whistled nearby, accompanied by a gentle, melodic chime\./,
    /A voice not \w+ own trails .+ incantation in a sibilant whisper, a quarter-beat late\./,
    /a second sibilant voice trails it a quarter-beat late\./,
    /drones the syllables of \w+ chant without pause, each one blurring into the next\./,
    /A droning chant sounds nearby, each syllable blurring into the next\./,
    /Shadows coalesce at .+ back into a second, taller silhouette as \w+ whispers/,
    /A looming, humanoid shadow coalesces nearby as a hushed whisper carries through the air\./,
    /leaving the scent of sweet spun sugar and warm ozone trailing in \w+ wake\./,
    /The scent of sweet spun sugar and crackling ozone fills the air/,
    /Shadows gather close to .+, softening \w+ edges\./,
    /Shadows gather in a humanoid form\./,
    /Ghostly toadstools sprout (?:around .+|in a fairy ring), their ethereal forms shriveling into decay/,
    /skin as \w+ face furrows in fierce concentration\./,
    /With a wild look in \w+ eyes, .+ flails \w+ hand through the air\./
  ).freeze

  # Spell preps LODE learns. Custom preps change only the prep wording; the
  # cast line after one is always the game's own ("Name gestures."). With
  # INCANT or a script casting at once, the prep and that cast line come
  # together before the prompt, so a player's line right before their own
  # cast line is their prep. It is saved as a key (player names "@", their
  # pronouns "~", titles dropped) in data/lode/learned_preps2.txt, so the
  # same prep is hidden later when its cast comes separately.
  #
  # One cast after a line proves nothing ("Pel nods." then Pel casts): a
  # line is learned only once its cast has followed it PREP_PROOF times and
  # at least half the times it was seen. A nod seen all day without a cast
  # never gets there. Lines learned before this rule (learned_preps.txt) are
  # not read: they are learned again.
  PREP_CAST_LINE = /\A(?:<[^>]+>)*(?:[\w'-]+ )*<a exist="-\d+" noun="(\w+)">[^<]*<\/a> (?:gestures|makes a complex gesture|channels|sings a melody|skillfully begins to weave|continues to wax|concentrates)/.freeze
  PREP_PRONOUN = /\A(?:he|she|they|it|him|her|them|his|hers|its|their|theirs|himself|herself|itself|themselves|themself)\z/i.freeze
  PREP_PRONOUN_WORDS = /\b(?:he|she|they|him|her|them|his|hers|their|theirs|himself|herself|themselves|themself)\b/i.freeze
  PREP_AT_YOU = /\byou\b/i.freeze # not "your": a prep can reach your ears
  LEARNED_PREPS_MAX = 2000
  LEARNED_PREPS_LOCK = Mutex.new # the game's thread learns, *lode filter preps clear forgets
  PREP_PROOF = 3
  PREP_SEEN_MAX = 5000

  # The text without tags, as the lists above are written: a tag becomes
  # nothing, so "<a ...>Pel</a>'s" reads "Pel's" and a linked pronoun reads
  # "his". (plain_text puts a space for each tag.)
  def prep_text(line) = line.to_s.gsub(/<[^>]*>/, '').gsub(/\s+/, ' ').strip

  def prep_key(line)
    s = line.to_s.gsub(/<a exist="-\d+" noun="[^"]*">([^<]*)<\/a>/) { Regexp.last_match(1).strip.match?(PREP_PRONOUN) ? '~' : '@' }
    return nil unless s.include?('@')

    s = s.gsub(/<[^>]*>/, '').gsub(PREP_PRONOUN_WORDS, '~')
    s.gsub(/(?:\b[A-Z][\w'-]* )+@/, '@').gsub(/\s+/, ' ').strip
  end

  # The players a line could be the prep of, or nil when it can't be one:
  # no player in it, game state, speech, the player's own lines, a cast
  # line, hiding (shown, as for movement), or something done to you: someone
  # could do it before each of their casts to have it hidden from then on.
  def prep_candidate(line)
    s = line.to_s
    return nil unless s.include?('exist="-')
    return nil if s =~ /<(?:component|compDef|prompt|preset|pushStream|dialogData|nav)\b/ || s =~ PREP_CAST_LINE

    text = prep_text(s)
    return nil if text.empty? || text.start_with?('You') || text.match?(PREP_AT_YOU) || text.include?('"') || text =~ /\bhid(?:e|es|ing|den)\b/i

    who = s.scan(/<a exist="-\d+" noun="(\w+)">/).flatten.uniq
    who.empty? ? nil : who
  end

  def learned_preps_file = File.join(DATA_DIR, 'lode', 'learned_preps2.txt')

  # Counts a line that could be a prep (seen) or one its own cast followed
  # (cast: true). @return [Boolean] whether it is now clearly a prep
  def prep_seen(key, cast: false)
    return false if key.nil?

    @prep_counts = {} if @prep_counts.nil? || @prep_counts.size > PREP_SEEN_MAX
    c = (@prep_counts[key] ||= [0, 0])
    unless cast
      c[0] += 1
      return false
    end

    c[1] += 1
    c[1] >= PREP_PROOF && c[1] * 2 >= c[0]
  end

  def learned_preps
    @learned_preps ||= begin
      learned_preps_read
    rescue StandardError
      Set.new
    end
  end

  # The file's, but for lines about you learned before those were refused.
  def learned_preps_read
    file = learned_preps_file
    return Set.new unless File.exist?(file)

    File.readlines(file, chomp: true, encoding: 'UTF-8').map(&:scrub).reject { |key| key.empty? || key.match?(PREP_AT_YOU) }.to_set
  end

  # For *lode filter preps: read again, as every character's LODE adds to the one file.
  # @return [Array<String>] in the order they were learned
  def learned_preps_list = LEARNED_PREPS_LOCK.synchronize { (@learned_preps = learned_preps_read).to_a }

  # Forgets one learned prep, or all of them; each takes PREP_PROOF casts to be learned again.
  def forget_preps(key = nil)
    LEARNED_PREPS_LOCK.synchronize do
      left = key ? learned_preps_read.delete(key) : Set.new
      File.binwrite(learned_preps_file, left.map { |k| "#{k}\n" }.join) if File.exist?(learned_preps_file)
      @learned_preps = left
      key ? @prep_counts&.delete(key) : @prep_counts = nil
    end
  end

  # A learned prep as it reads in the game, near enough.
  def prep_words(key) = key.gsub('@', 'Someone').gsub('~', 'their')

  def learned_prep?(line)
    return false if learned_preps.empty? || !line.to_s.include?('exist="-')

    (key = prep_key(line)) ? learned_preps.include?(key) : false
  end

  def learn_prep(key)
    return if key.nil? || key.size > 400 || learned_preps.include?(key) || learned_preps.size >= LEARNED_PREPS_MAX

    LEARNED_PREPS_LOCK.synchronize do
      learned_preps << key
      FileUtils.mkdir_p(File.dirname(learned_preps_file))
      File.open(learned_preps_file, 'ab') { |out| out.write("#{key}\n") }
    end
  rescue StandardError
    nil
  end

  # Corpse and gear decay, known by the room as well as by a list of phrases.
  # When a corpse rots away (or a dead creature's gear crumbles) the game takes
  # it out of the room objects in the same burst as the text, so a line whose
  # every link is something that just left the room, that is not about you
  # and not a loot line, is decay. A living creature leaving (it walked or
  # fled) doesn't count. The odd burst whose room update comes after the text
  # falls back on the decay messages in Lich's creature templates, and the
  # wordings below are decay whatever the room says: some come with no link,
  # some as you walk in, some name you ("you notice that the corpse of").
  # "goes still in death" is with them for a death that got no NOUN DIES line.
  DECAY_WORDS = Regexp.new([
    /goes still in death|immense form decays away into a mound of|crumbles and decays away\./,
    /sublimates rapidly into luminous mist that swiftly disperses into the air|seep into the ground and vanish/,
    /collapsing into a lightless sphere that erupts soundlessly\, bathing the area in momentary darkness|falls away to reveal only crumbling bones/,
    /quickly decays away|flesh crumbles to reveal the corpse of|Traceries of mold race to reclaim|Rivulets of golden light blush beneath the skin of/,
    /Shadows coil around the broken form of|body rots away\, leaving only a small stain on the ground|decays away, leaving behind little more than dust/,
    /finally stops twitching and decays away|body\, leaving little behind\.|corpse succumbs to rot|^Creeping decay races across/,
    /collapses into a pile of tangled wool and huge bones|remnants rapidly dissolving into the air\.|dissolve away\, leaving nothing behind\./,
    /decays into compost\.|quickly scattering and dissolving out of sight\.|body crumbles until only a pile of rubble marks/,
    /then fades from view like a dissipating phantom|decays into a pile|bony form as fingers of rust race to consume/,
    /collapses into blanched powder and blows away\.|dance before drifting away\.|leaving little but brittle bones\.|breaking into fine black powder\./,
    /yellowing bones and stinking effluvia\.|the remaining folds of skin\.|into shards of inert ice\.|ruined meat and patchy bristles\./,
    /and soon nothing more than a grim| pile of reddish\-black grit\.|surrenders to decay\.|erupts into a cloud of dust\!|fades into nothingness\,/,
    /body crumbles|then fades from view like a dissipating phantom\.|\, leaving nothing behind\.|leaves no corpse behind\./,
    /body is engulfed by shimmers of luminous color|^Colors race over the still form of|exoskeleton cracks and dries\, collapsing in upon itself in places/,
    /naught but glittering black dust left to mark/,
    /sags inward\, the caustic fluids within (?:<[^>]*>)*(?:him|her|it)(?:<[^>]*>)* eating away at flesh and bone until only a grisly smudge remains/,
    /vast abdomen deflates\, oozing fluids as (?:<[^>]*>)*the (?:<[^>]*>)*ravager(?:<[^>]*>)* succumbs to rapid decay/,
    /the corpse of .+? is no longer where it was lying|Scales flake to the ground in an iridescent cascade|leaving only glowing green cinders behind\./,
    /flesh crumbles away until only bones remain\.|dissipating until .+? is no more\.|consumed in a cloud of corrosive yellow smoke\./
  ].map(&:source).join('|'), Regexp::IGNORECASE).freeze
  # Things on the ground because what held them went: a disk, whatever it is made to look like.
  DECAY_DROPS = /\bdropping\b.*\b(?:on|to|onto) the (?:ground|floor)\b|<a [^>]*noun="disk"/i
  DECAY_LOOT = /\d[\d,]* (?:silvers?|coins?)\b|nothing (?:of interest|else of value)|didn't carry any silver/i
  DECAY_LINK = /<a exist="(-?\d+)"/
  DECAY_NEVER = /(?!)/
  DECAY_YOU = /\byou(?:r|rs|rself)?\b/i
  DECAY_SMALL_WORDS = %w[a an the some].freeze
  DECAY_IDS_MAX = 4000
  DECAY_TAKEN = /\b(?:picks?|gathers?|scoops?|snatch(?:es)?|lifts?) up\b|\b(?:grabs?|takes?|retrieves?|pockets?|stows?)\b/i

  def decay_dead = (@decay_dead ||= Set.new)

  def decay_creatures = (@decay_creatures ||= Set.new)
  def decay_gone = (@decay_gone ||= Set.new)

  # Creatures (and which of them are dead) from any <crtrStatus> tag.
  def decay_marks(line)
    return unless line.include?('<crtrStatus')

    # The oldest half goes, not all: gear crumbles a while after its creature died.
    [decay_dead, decay_creatures].each { |set| set.replace(set.to_a.last(DECAY_IDS_MAX / 2)) if set.size > DECAY_IDS_MAX }
    line.scan(/<crtrStatus exist="(\d+)"([^>]*)>/) do |id, rest|
      decay_creatures << id
      rest.include?('dead="1"') ? decay_dead << id : decay_dead.delete(id) # it got back up
    end
  end

  # A room objs update: what left the room since the last one.
  def decay_room_objs(line)
    decay_marks(line)
    # Bold in the room list is a creature, whether or not a status came with it.
    line.scan(%r{<pushBold/>(.*?)<popBold/>}) { |(seg)| seg.scan(DECAY_LINK) { |(id)| decay_creatures << id } }
    now = line.scan(DECAY_LINK).flatten
    (@decay_objs - now).each { |id| decay_gone << id if decay_dead.include?(id) || !decay_creatures.include?(id) } if @decay_objs
    @decay_objs = now
  end

  # Each prompt ends a burst; moving rooms empties the old room at once.
  def decay_prompt = decay_gone.clear

  def decay_moved
    @decay_objs = nil
    decay_prompt
  end

  def decay_line?(line, _plain = nil)
    return false if line.match?(DECAY_DROPS)
    return true if line =~ LodeFilters.fast(DECAY_WORDS) && !line.match?(/<comp(?:onent|Def)\b/)
    return false unless line.include?('<a exist="')

    ids = line.scan(DECAY_LINK).flatten
    text = line.gsub(/<[^>]*>/, '').gsub(/\s+/, ' ').strip
    return false if ids.empty? || text =~ DECAY_YOU || text =~ DECAY_LOOT
    # A bare item name ("a golden hinterboar mane") is a find going into your
    # pack, not decay: decay says what happens to the thing.
    return false if (line.gsub(%r{<a [^>]*>.*?</a>}, ' ').gsub(/<[^>]*>/, ' ').scan(/[a-z']+/i).map(&:downcase) - DECAY_SMALL_WORDS).empty?
    # Someone taking a thing ("Someone picks up a spear.", the actor plain
    # text) is not the thing rotting, though all its links just left too.
    return false if text =~ DECAY_TAKEN
    return true if ids.all? { |id| decay_gone.include?(id) }

    ids.all? { |id| decay_dead.include?(id) && Array(@decay_objs).include?(id) } && text.match?(decay_shapes)
  end

  # Every decay message in Lich's creature templates, the creature's name
  # (and the article and adjectives before it) left open so one shape fits
  # every creature that rots the same way.
  def decay_shapes
    @decay_shapes ||= begin
      shapes = Lich::Gemstone::CreatureTemplate.all.flat_map do |t|
        name = t.name.to_s.downcase
        Array(t.messaging.decay).flat_map { |m| Array(m.respond_to?(:template) ? m.template : m) }.map { |x| decay_shape(x.to_s, name) }
      end.compact.uniq
      shapes.empty? ? DECAY_NEVER : Regexp.new("\\A(?:#{shapes.join('|')})\\z", Regexp::IGNORECASE)
    rescue StandardError, LoadError
      DECAY_NEVER
    end
  end

  def decay_shape(text, name)
    text = text.gsub(/\s+/, ' ').strip
    return nil if text.empty?

    esc = lambda do |part|
      Regexp.escape(part).gsub('\\ ', '\\s+').gsub(/\\\{\w+\\\}/, '\\w+')
    end
    at = name.empty? ? nil : text.downcase.index(name)
    return esc.call(text) unless at

    "#{esc.call(text[0, at].sub(/\b(?:an?|the) \z/i, ''))}.+?#{esc.call(text[(at + name.size)..])}"
  end

  def flare_line?(line)
    return false if line =~ NOT_A_FLARE

    LodeFilters.flare_patterns.any? { |pattern| line =~ pattern }
  end

  # True when a flare names a player other than us -- a linked PC
  # (<a exist="-..." noun="Name">) or any PC in the room whose name appears
  # in the text.
  def other_player_flare?(line, plain_line)
    me = Char.name.to_s.downcase
    names = line.scan(/<a exist="-\d+" noun="([^"]+)"/i).flatten
    names.concat(GameObj.pcs.map { |pc| pc.noun.to_s }.select { |n| !n.empty? && plain_line =~ /\b#{Regexp.escape(n)}\b/ })
    names.any? { |n| n.downcase != me }
  rescue StandardError
    false
  end

  def hide_flare?(line, plain_line)
    case LodeFilters.flare_filter_mode
    when "all" then true
    when "3p" then other_player_flare?(line, plain_line)
    else false
    end
  end

  def cycle_combat_filter_mode!
    modes = LodeFilters::COMBAT_FILTER_MODES
    current = modes.include?(LodeFilters.combat_filter_mode) ? LodeFilters.combat_filter_mode : "off"
    LodeFilters.combat_filter_mode = modes[(modes.index(current) + 1) % modes.length]
  end

  def spell_falloff_patterns
    return @spell_falloff_patterns if @spell_falloff_patterns

    @spell_falloff_patterns = []
    down_messages =
      if defined?(Spell) && Spell.respond_to?(:downmsgs)
        Spell.downmsgs
      else
        []
      end

    Array(down_messages).each do |msg|
      next if msg.nil? || msg.strip.empty?

      source = msg.to_s
      source = source.gsub(/\A\^/, "").gsub(/\$\z/, "")
      begin
        @spell_falloff_patterns << Regexp.new(source, Regexp::IGNORECASE)
      rescue RegexpError
        next
      end
    end
    @spell_falloff_patterns
  end

  # plain is the already-stripped line when the caller has one. Each pattern
  # is tried against the raw line and the stripped one, so when the two are
  # the same (ordinary text with no tags) the second try is skipped.
  def spell_falloff_line?(line, plain = nil)
    line = line.to_s
    plain ||= plain_text(line)
    return false if plain.match?(/\A(?:You|Your)\b/i)

    same = (plain == line)
    matcher = proc { |regex| (line =~ regex) || (!same && plain =~ regex) }

    return true if matcher.call(/The constricting bands surrounding .* shatter into nothingness\./i)
    return true if matcher.call(/ground beneath .* suddenly calms\.?/i)
    return true if matcher.call(/The guiding force leaves .*\./i)
    return true if matcher.call(/.* seems to lose an aura of confidence\./i)
    return true if matcher.call(/illuminated mantle protecting .* begins to falter.*fades away\.?/i)

    spell_falloff_patterns.any? { |pattern| matcher.call(pattern) }
  end

  # Whether a death the spam filter hides is said in a line of LODE's own (death-lines).
  def self.death_lines? = (Lode.settings['death-lines'] != false rescue true)

  def extract_noun_from_line(line)
    xml_nouns = line.scan(/noun="([^"]+)"/i).flatten
    return xml_nouns.last if xml_nouns.any?

    plain = line.gsub(/<[^>]*>/, " ").strip
    return Regexp.last_match(1).strip if plain =~ /\b(?:a|an|the|some)\s+([a-z][a-z' -]{2,40})\b/i

    nil
  end

  def hidden_player_line?(line)
    LodeFilters.plain_text(line).match?(/\bobvious signs of someone hiding\b/i)
  end

  def room_text_state_line?(line)
    raw = line.to_s
    return true if raw.match?(/<(?:component|compDef) id=['"]room objs['"]>/i)
    return true if raw.match?(/<(?:component|compDef) id=['"]room desc['"]>/i)
    return true if raw.match?(/<style id=["']roomDesc["']/i)
    return true if raw.match?(/\bYou also see\b/i)

    false
  end

  def set_hidden_player_detected(value)
    value = !!value
    return if LodeFilters.hidden_player_detected == value

    LodeFilters.hidden_player_detected = value
    LodeFilters.group_dirty = true
  end
end

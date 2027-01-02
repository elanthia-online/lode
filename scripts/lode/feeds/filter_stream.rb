# Player filters, applied to the game's lines.

LodeFilters::PRESERVED_ON_DROP = %r{
  <output\ class="[^"]*"\s*/>
  | <prompt\b[^>]*>.*?</prompt>
  | <(?:pushBold|popBold|popStream)\s*/>
  | <(?:exposeContainer|container|clearContainer)\b[^>]*/> | <inv\b[^>]*>.*?</inv>
  | <(?:roundTime|castTime|pushStream|clearStream|indicator|nav|streamWindow)\b[^>]*/>
  | <(?<pw_block>dialogData|openDialog|compass|left|right|spell)\b[^>]*(?<!/)>.*?</\k<pw_block>>
  | <(?:dialogData|left|right|spell)\b[^>]*/>
}x.freeze

# The saved filter settings (lichwindows.yaml, shared with eplayer_sagapanel).
def LodeFilters.load_settings!
  LodeFilters.load_flare_patterns_file
  window_settings        = LodeFilters.load_window_settings
  window_settings      ||= LodeFilters.deep_merge_hash(LodeFilters::PW_DEFAULT_WINDOW_SETTINGS, {})
  player_window_settings = window_settings["playerwindow"] || {}

  LodeFilters.filter_spam      = player_window_settings["filter_spam"]      || false
  LodeFilters.filter_animals   = player_window_settings["filter_animals"]   || false
  LodeFilters.show_filter_buttons = player_window_settings.fetch("show_filter_buttons", true) != false
  LodeFilters.flare_filter_mode = LodeFilters.normalize_flare_filter_mode(player_window_settings)
  LodeFilters.combat_filter_mode = LodeFilters.normalize_combat_filter_mode(player_window_settings)
  LodeFilters.columns = begin
    c = player_window_settings["columns"].to_i
    c = (player_window_settings["single_column"] ? 1 : 2) unless (1..8).include?(c)
    [[c, 1].max, 8].min
  end
  LodeFilters.single_column = (LodeFilters.columns == 1)
  LodeFilters.show_claim_status   = player_window_settings.fetch("show_claim_status", true)
  LodeFilters.show_movement       = player_window_settings.fetch("show_movement", true)
  LodeFilters.show_group_display  = player_window_settings.fetch("show_group_display", true)
  LodeFilters.show_headers        = player_window_settings.fetch("show_headers", true)
  LodeFilters.saga_status_mode    = player_window_settings.fetch("saga_status_mode", "unicode")
  LodeFilters.saga_status_mode    = "unicode" unless LodeFilters::SAGA_STATUS_MODES.include?(LodeFilters.saga_status_mode)
  LodeFilters.show_profession_icons = player_window_settings.fetch("show_profession_icons", false)
  LodeFilters.profession_display_filter = begin
    saved = player_window_settings["profession_display_filter"]
    if saved.is_a?(Array)
      filtered = saved.select { |p| LodeFilters::PROFESSION_NAMES.include?(p) }
      filtered.empty? ? nil : filtered
    end
  end
  LodeFilters.profession_map = LodeFilters.load_shared_profession_map
  LodeFilters.pending_parse_queue = []
  LodeFilters.debug_filter_enabled = false # no command toggles it
  LodeFilters.flare_patterns = LodeFilters.load_flare_filter_patterns
  LodeFilters.hidden_player_detected = false
end

def LodeFilters.debug_filter(reason, line)
  echo "*** FILTERED by #{reason}: #{line.inspect}" if LodeFilters.debug_filter_enabled
end

# eplayer's downstream filter, as a proc for DownstreamHook (state in this module).
def LodeFilters.downstream_proc
  @pw_skip_next_line = false
  @pw_combat_block_active = false
  @pw_block_died = false
  # DMG mode totals since the last prompt, per attacker: name => [damage, hits, flares]
  @pw_damage_totals = {}
  @pw_damage_actor = nil
  @pw_inbound_attack_active = false
  @pw_named_you = false
  @pw_inbound_resolved = false
  @pw_inbound_answered = false
  @pw_not_yours = false
  @pw_other_attack = false
  @pw_held_roll = nil
  @pw_held_opener = nil
  @pw_hidden_block = []

  downstream_proc = proc { |line, _server_string|
    line = line.to_s # Ensure line is always a String.
    LodeFilters.decay_marks(line)
    flare_hit = nil # flare_line? result, once it has been checked for this line

    # READ: written text ("In the Common language, it reads:" and what follows)
    # passes through untouched, empty lines included, until the next prompt.
    # Its paragraph spacing is the empty lines the filters would otherwise drop.
    if @pw_reading_since
      if LodeFilters.prompt_line?(line) || Time.now - @pw_reading_since > 5
        @pw_reading_since = nil # the prompt itself goes on to the usual handling
      else
        next line
      end
    end
    if line.gsub(/<[^>]*>/, '') =~ /\bit reads:\s*\z/
      @pw_reading_since = Time.now
      next line
    end

    if LodeFilters.prompt_line?(line)
      @pw_combat_block_active = false
      @pw_block_died = false
      @pw_inbound_attack_active = false
      @pw_named_you = false
      @pw_inbound_resolved = false
      @pw_inbound_answered = false
      @pw_not_yours = false
      @pw_other_attack = false
      @pw_held_roll = nil
      @pw_held_opener = nil
      @pw_hidden_block.clear
      # The "second line" of a cast or item use comes before the prompt; a flag
      # still set here would hide some unrelated later line instead.
      @pw_skip_next_line = false
      # A movement message comes before the prompt that follows its room-players update.
      @pw_moved = nil
      LodeFilters.decay_prompt
      # One attacker: the attack line above already says who. More than one
      # (two players fighting before the same prompt): name each total.
      # A flare can land with no attacker known yet (no attack line since the
      # last prompt): that leaves a 0-hit entry. It isn't a second attacker,
      # so it doesn't trigger naming; its flares go to the one real attacker.
      hit_entries = @pw_damage_totals.reject { |_, (_, hits, _)| hits.zero? }
      stray_flares = @pw_damage_totals.select { |_, (_, hits, _)| hits.zero? }.sum { |_, (_, _, f)| f }
      hit_entries.values.first[2] += stray_flares if hit_entries.size == 1
      named = hit_entries.size > 1
      hit_entries.each do |actor, (total, hits, flares)|
        who = named ? "#{actor || 'Unknown'}: " : ""
        flare_note = flares.positive? ? "(#{flares} flare#{'s' unless flares == 1})" : ""
        respond "   ... #{who}#{total} point#{'s' unless total == 1} of damage total (#{hits} hit#{'s' unless hits == 1})#{flare_note}!"
      end
      @pw_damage_totals.clear
      @pw_damage_actor = nil
      next line
    end

    # Strip the tags once, below the prompt return: nothing above this needs
    # the plain text, and prompts are a large share of all lines.
    plain_line = LodeFilters.plain_text(line)

    # You died: this and the lines after it always show. An attack hides
    # what follows it until the prompt, and that took your own death along.
    if plain_line.match?(LodeFilters::OWN_DEATH)
      @pw_combat_block_active = false
      @pw_inbound_attack_active = false
      # Never a silent death: what this prompt's block hid comes back above it.
      shown = @pw_hidden_block.map { |held| held.end_with?("\n") ? held : "#{held}\n" }.join
      @pw_hidden_block.clear
      next shown + line
    end

    # Combat message filtering -- recognized via lich-5's own Gemstone combat
    # definitions (LodeFilters::CombatClassifier, built the same way
    # combatstream.lic builds its own), not the hand-rolled "You swing/
    # slash/..." + AS:/CS:/SSR/SMR regex this used before. Five modes,
    # cycled by *lode filter combat:
    #   "off"     - no combat filtering at all.
    #   "numbers" - an attack (self or otherwise) or an AS/DS/CS/TD/SMR
    #               resolution roll stays visible and opens a block; damage
    #               lines in that block also show as-is, one per hit;
    #               everything else the classifier recognizes as combat is
    #               dropped until the next death line or prompt.
    #   "damage"  - like "numbers" but without the rolls (AS/CS/SMR/d100
    #               lines, see COMBAT_ROLL_LINE), and every damage line in the
    #               block is combined into a single
    #               "N points of damage total (M hits)!" summary emitted at
    #               the next prompt instead of showing each hit separately
    #               (same idea as combatbrief.lic/combatfilter_sagapanel.lic's
    #               own damage roll-up); everything else the classifier
    #               recognizes as combat -- and any unclassified flavor text
    #               in between -- is dropped until the next death line or
    #               prompt.
    #   "all"     - hides attack/damage/resolution lines too, on top of
    #               everything "numbers" already drops; no damage summary
    #               either, since there's nothing left to total.
    #   "you"     - like "all", but a creature's attack on you or on another
    #               player shows whole, from its first line until another
    #               attack, gear striking back, or the prompt.
    # Unlike combatstream.lic, nothing here gets moved to another window:
    # this filter only omits.
    mode = LodeFilters.combat_filter_mode
    # Lines with only XML (vitals, dialogs, stream tags) and room or container
    # listings are never combat: skip the combat definitions for them. Blank
    # lines still go in: inside an attack aimed at you they keep its spacing.
    xml_only = plain_line.empty? && !line.strip.empty?
    if mode != "off" && !xml_only && !LodeFilters.non_combat_xml_line?(line)
      # Gemstone/dust finds usually land mid-fight, inside a combat block whose
      # flavor lines get dropped -- always let them through.
      next line if line =~ LodeFilters::NOT_A_FLARE

      # Combat DMG: attack lines and the damage total stay, the rolls go.
      # Checked before the classifier, so flare SMR rolls and rolls under an
      # attack aimed at you (both passed through further down) go too.
      if mode == "damage" && plain_line.match?(LodeFilters::COMBAT_ROLL_LINE)
        LodeFilters.debug_filter("COMBAT DMG (roll)", line)
        next nil
      end

      # Combat ALL and YOU hide the routine stance/gear/buff upkeep messages too.
      if LodeFilters.hides_combat?(mode) && plain_line.strip.match?(LodeFilters::COMBAT_ALL_NOISE)
        LodeFilters.debug_filter("COMBAT #{mode.upcase} (upkeep noise)", line)
        next nil
      end

      # ... and what your own abilities and worn things do by themselves.
      # (never what somebody says, who may be quoting one)
      if LodeFilters.hides_combat?(mode) && !plain_line.include?('"') && plain_line.strip.match?(LodeFilters::COMBAT_OWN_PROCS)
        LodeFilters.debug_filter("COMBAT #{mode.upcase} (your own proc)", line)
        next nil
      end

      family, result = LodeFilters::CombatClassifier.classify(LodeFilters.combat_families, line)

      # Each new attack sets the direction for its following rolls and hits.
      # Unclassified creature attacks can still identify the target in prose.
      inbound = (family == :attack && result.is_a?(Hash) && result[:inbound]) ||
                LodeFilters.inbound_attack_text?(plain_line)
      flare_hit = LodeFilters.flare_line?(line) unless family == :flare
      flare = family == :flare || flare_hit
      next line if flare && plain_line.include?('"') # somebody quoting a flare is speech: no part of the fight, whatever COMBAT is
      held = nil
      if mode == "you"
        mine = LodeFilters.creature_attack_on_you(line, plain_line, family, result)
        # A creature's attack on another player shows as one on you does.
        on_player = mine == false && LodeFilters.creature_attack_on_player?(line, family, result)
        mine = true if on_player
        # A dodge or a block right after an attack known to be somebody else's belongs to that attack.
        mine = nil if mine && family == :outcome && @pw_other_attack
        # An attack Lich has no words for: a roll or damage right after a line that names you. Inside a hidden block
        # only a creature's line that says it was done to you counts; it was hidden, so it goes out with the roll.
        if mine.nil? && @pw_named_you && (!@pw_combat_block_active || @pw_held_opener) && %i[resolution damage].include?(family)
          mine = true
          held = @pw_held_opener
        end
        # Or the roll came first, and only the next line says it was you ("Searing lightning strikes you ...").
        # Nothing since the prompt may have been yours or another's, and the roll that was held back goes out with it.
        if mine.nil? && family.nil? && !flare && @pw_held_roll && LodeFilters.done_to_you?(line, plain_line)
          mine = true
          held = @pw_held_roll
        end
        @pw_held_roll = nil
        @pw_not_yours ||= mine == false || on_player || (mine.nil? && plain_line.match?(/\AYou [a-z]/))
        if mine.nil? && family == :resolution && !@pw_inbound_attack_active && !@pw_combat_block_active && !@pw_not_yours
          @pw_held_roll = line
        end
        unless mine.nil?
          @pw_inbound_resolved = @pw_inbound_answered = false if mine # each attack on you starts over
          @pw_inbound_attack_active = mine
          @pw_player_attacked = on_player
          @pw_other_attack = !mine unless family == :outcome
        end
        @pw_other_attack = false if %i[resolution damage].include?(family) # that attack has moved on
        # (another player's dodge, block or parry is an outcome to Lich, whatever its words)
        if @pw_inbound_attack_active && (family == :damage || plain_line.match?(LodeFilters::ATTACK_OVER) || (@pw_player_attacked && family == :outcome))
          @pw_inbound_resolved = true
        end
        # Your armor answering between the line that names you and the roll changes nothing.
        unless flare
          @pw_named_you = mine != false && family.nil? && LodeFilters.happens_to_you?(line, plain_line)
          hidden = @pw_combat_block_active && !@pw_inbound_attack_active
          @pw_held_opener = (line if @pw_named_you && hidden && LodeFilters.creature_does_to_you?(line, plain_line))
        end
      elsif family == :attack || inbound
        @pw_inbound_attack_active = inbound
      end

      # Flares follow the Flare toggle alone, for attacks at creatures and at
      # us alike: hidden when it's on, shown when it's off -- never swallowed
      # by the combat filter or let through by the inbound pass-through below.
      if flare
        # Your gear striking back ends the creature's attack on you: what follows happens to the creature.
        # A flare that names no creature waits for that attack to hit or miss: until then your armor, shield and cloak are defending you.
        if mode == "you" && @pw_inbound_attack_active && LodeFilters.flare_strikes_back?(line, plain_line, @pw_inbound_resolved)
          @pw_inbound_attack_active = false
          @pw_combat_block_active = true
        end
        if mode == "damage" && !plain_line.match?(LodeFilters::FLARE_FOLLOW_ON)
          (@pw_damage_totals[@pw_damage_actor] ||= [0, 0, 0])[2] += 1
        end
        if LodeFilters.hide_flare?(line, plain_line)
          LodeFilters.debug_filter("FLARE (...)", line)
          next nil
        end
        next line
      end

      # Once the attack has hit or missed, a line about a creature alone may be your gear's answer or the next thing.
      # That line still shows; a roll or damage after it is no longer the attack on you.
      if mode == "you" && @pw_inbound_attack_active && @pw_inbound_resolved
        if family.nil? && LodeFilters.creature_alone?(line, plain_line)
          @pw_inbound_answered = true
        elsif @pw_inbound_answered && %i[resolution damage].include?(family)
          @pw_inbound_attack_active = false # the roll or the damage hides itself and what follows, below
        end
      end

      # A creature that dies of attacking you is said as every other death is.
      if @pw_inbound_attack_active && mode != "all" && !(mode == "you" && LodeFilters.combat_death_line?(line))
        LodeFilters.debug_filter("COMBAT (inbound attack, pass-through)", line)
        next held ? "#{held.sub(/\r?\n\z/, '')}\r\n#{line}" : line
      end

      if family == :damage && mode == "numbers"
        @pw_combat_block_active = true
        next line
      end

      if family == :damage && mode == "damage"
        @pw_combat_block_active = true
        amount = result[:damage] if result.is_a?(Hash)
        next line unless amount.is_a?(Numeric)

        entry = (@pw_damage_totals[@pw_damage_actor] ||= [0, 0, 0])
        entry[0] += amount
        entry[1] += 1
        LodeFilters.debug_filter("COMBAT (damage, buffered)", line)
        next nil
      end

      if family == :attack && mode == "damage"
        @pw_damage_actor = LodeFilters.combat_actor(line, plain_line) || @pw_damage_actor
      end

      if (family == :attack || family == :resolution) && (mode == "numbers" || mode == "damage")
        @pw_combat_block_active = true
        next line
      end

      # "all" and "you": attack/damage/resolution fall through to the generic
      # combat-block drop below instead of passing through or being buffered.
      @pw_combat_block_active = true if family == :attack || family == :damage || family == :resolution

      # The death let the rest of the block through, and with it the roundtime of the attack
      # that killed: that was hidden with the attack, and stays hidden.
      if @pw_block_died && !@pw_combat_block_active && plain_line.match?(LodeFilters::COMBAT_ROUNDTIME)
        LodeFilters.debug_filter("COMBAT BLOCK (roundtime after a death)", line)
        next nil
      end

      if @pw_combat_block_active
        if LodeFilters.combat_death_line?(line)
          # A death ends the block, as the mode descriptions above say it
          # should. Leaving the flag set swallowed whatever arrived before the
          # next prompt: arrivals, the dying creature's own flavor line, dodge
          # messages (80 such lines in one 30,000-line hunt).
          @pw_combat_block_active = false
          @pw_block_died = true

          if LodeFilters.filter_spam
            death_noun = LodeFilters.extract_noun_from_line(line)
            if death_noun && death_noun.downcase != Char.name.downcase
              respond "#{death_noun} dies {?}".upcase.center(45) if LodeFilters.death_lines?
              next nil
            end
          end

          next line
        end

        LodeFilters.debug_filter("COMBAT BLOCK (...)", line)
        @pw_hidden_block << line if @pw_hidden_block.size < LodeFilters::HIDDEN_BLOCK_MOST
        next nil
      end

      if family
        LodeFilters.debug_filter("COMBAT (#{family})", line)
        next nil
      end

      # Last, a line no rule above took and that would show: what another player does to a
      # creature, and a few lines of the fight that are not an attack. Hidden here, after
      # all that reads a line for what follows it, so nothing else changes by it.
      if LodeFilters.hides_combat?(mode) && LodeFilters.others_move?(line, plain_line)
        LodeFilters.debug_filter("COMBAT #{mode.upcase} (another player's move)", line)
        next nil
      end
    end

    # Always pass through prompt/nav/timing XML early so packet-level filters
    # cannot accidentally suppress core client update signals.
    if line =~ /<prompt time=["']\d+["']>.*?<\/prompt>/i ||
       line =~ /<roundTime value=["']\d+["']\/>/i ||
       line =~ /<castTime value=["']\d+["']\/>/i ||
       line =~ %r{^(<nav rm=["']|<d cmd=["']go )}i
      if line =~ %r{^(<nav rm=["']|<d cmd=["']go )}i
        @pw_recent_self_movement = true
        LodeFilters.decay_moved
        @pw_pending_joins&.clear
        @pw_pending_leavers&.clear
        LodeFilters.set_hidden_player_detected(false)
      end
      next line
    end

    # Room name, description and objects always go through untouched, before
    # any spam rule sees them. Two reasons: a "skip the next line" flag set by
    # a spell-prep or item rule used to swallow a room objs update that came
    # next (seen twice in testing, leaving the room
    # window stale), and these are the longest lines the server sends, so the
    # spam phrase lists cost the most on them (about 1.9 ms per room update).
    # The animal filter already let them through this way; the hidden-player
    # check below the filters now runs here for them too.
    if line =~ /<(component|compDef) id='(room name|room desc|room objs)'/i
      LodeFilters.decay_room_objs(line) if line.include?("id='room objs'")
      LodeFilters.set_hidden_player_detected(LodeFilters.hidden_player_line?(line)) if LodeFilters.room_text_state_line?(line)
      next line
    end

    # Early suppression so XML dialog pass-through rules do not leak this line.
    if LodeFilters.filter_spam && plain_line =~ /You feel more refreshed\./i
      LodeFilters.debug_filter("CERTAIN YOU LINE (...)", line)
      next nil
    end

    if LodeFilters.filter_animals && line =~ /noun="([^"]+)"/i
      nouns = line.scan(/noun="([^"]+)"/i).flatten.map(&:downcase)

      if line =~ /^<pushBold\/>(Weapons|Armor|Containers|Wands|Magic Items|Scrolls|Clothing|Special) \[/
        next line
      end

      # Allow structured room data through unconditionally
      if line =~ /<(component|compDef) id='(room name|room desc|room objs)'/i
        next line
      end

      # Allow talking animals
      if line =~ /\b(says|asks|exclaims|shouts|mutters|growls|meows|snarls|purrs|sings|chants),\s*[""''']/
        next line
      end

      # Allow room descriptions that include "You also see"
      if line =~ /You also see .*<a .*?noun="([^"]+)"/
        next line
      end

      if line =~ /Uncapping the base of your .*? you easily pluck/
        next line
      end

      # Block everything else if a blocked animal noun is present
      if (nouns & LodeFilters::BLOCKED_NOUNS).any?
        LodeFilters.debug_filter("ANIMAL (...)", line)
        next nil
      end

      # Animates
      if LodeFilters.filter_animals && line =~ /<a .*?>([^<]*animated[^<]*)<\/a>/i
        LodeFilters.debug_filter("ANIMAL (...)", line)
        next nil
      end
    end

    # flare_hit is nil when the combat section didn't check (Combat OFF, or a
    # room/container listing, which never holds a flare).
    if LodeFilters.flare_filter_mode != "off" && !LodeFilters.non_combat_xml_line?(line) &&
       (flare_hit.nil? ? LodeFilters.flare_line?(line) : flare_hit)
      # (never what somebody says, who may be quoting a flare)
      if !plain_line.include?('"') && LodeFilters.hide_flare?(line, plain_line)
        LodeFilters.debug_filter("FLARE (...)", line)
        next nil
      end
    end

    # Always keep damage lines, even when mixed into larger raw XML packets --
    # UNLESS the Combat Filter is in "all" or "you" mode, which hide every bit of
    # combat math including damage numbers; this unconditional rule predates
    # them and would otherwise leak damage back in regardless.
    if LodeFilters.combat_damage_line?(plain_line)
      next nil if LodeFilters.hides_combat?(LodeFilters.combat_filter_mode)
      next line
    end

    # Suppress whitespace-only lines only while any filter is enabled.
    any_filter_enabled = (
      LodeFilters.filter_spam ||
      LodeFilters.filter_animals ||
      LodeFilters.flare_filter_mode != "off" ||
      LodeFilters.combat_filter_mode != "off"
    )
    if any_filter_enabled && line.strip.empty?
      next nil
    end

    if LodeFilters.room_text_state_line?(line)
      LodeFilters.set_hidden_player_detected(LodeFilters.hidden_player_line?(line))
    end

    next line unless LodeFilters.filter_spam

    # A line with no story text (vitals, dialogs, style and stream tags) can't
    # match a spam phrase: send it on without running the phrase lists. Room
    # components still go on to the room-players handling below.
    next line if plain_line.empty? && line !~ /<(?:component|compDef) id=/

    # Conversation always goes through, before any phrase rule below: a line
    # someone says is never dropped for the words in it.
    # Was hardcoded to double quotes (<preset id="speech">), which never
    # matches the game's actual single-quoted XML (<preset id='speech'>,
    # confirmed via a live raw-XML capture) -- this guard has silently never
    # fired. Fixed to accept either quote style, and broadened to
    # whisper/thought too (same "always let conversation through" intent as
    # combatstream.lic's own CONVERSATION guard).
    if line =~ /<preset id=["'](?:speech|whisper|thought)["']>/i
      next line
    end

    # Condensed death messaging (separate from decay filters below).
    # Keep this early so broad pattern filters do not swallow death lines first.
    if LodeFilters.combat_death_line?(line)
      death_noun = LodeFilters.extract_noun_from_line(line)
      if death_noun && death_noun.downcase != Char.name.downcase
        respond "#{death_noun} dies {?}".upcase.center(45) if LodeFilters.death_lines?
        next nil
      end
    end

    # Filter spell-expiration lines from enemies/other players using built-in spell end messages.
    if LodeFilters.spell_falloff_line?(line, plain_line)
      LodeFilters.debug_filter("SPELL FALLOFF (...)", line)
      next nil
    end

    # Looting - No Silver
    # (No leading "(?:<[^>]+>)*\s*": the match isn't anchored, so it never
    # changed what matched, and it kept the engine from searching for the
    # literal phrase.)
    if line =~ /(?:He|She|It)(?:<[^>]+>)*\s+didn't carry any silver\./i
      LodeFilters.debug_filter("No Silver (loot)", line)
      next nil
    end

    # Looting - Nothing of Interest / Value
    if line =~ /(?:He|She|It)(?:<[^>]+>)*\s+had nothing (?:of interest|else of value)\./i
      LodeFilters.debug_filter("Nothing of Interest (loot)", line)
      next nil
    end

    # Looting - Decay Message: the corpse or gear that rots away leaves the
    # room objects in the same burst, or a wording known for it (LodeFilters.decay_line?).
    if LodeFilters.decay_line?(line)
      LodeFilters.debug_filter("Decay Message (loot)", line)
      next nil
    end

    # Always allow core XML state signals through
    if line =~ /<indicator /
      next line
    end

    # always let the room-exits component through
    if line =~ /^<compDef id='room exits'>/i
      next line
    end

    if line =~ /^<spell exist/i
      next line
    end

    # always let the compass XML through
    if line =~ /^<compass>/i
      next line
    end

    if line =~ /^<pushBold\/>(Weapons|Armor|Containers|Wands|Magic Items|Scrolls|Clothing|Special) \[/
      next line
    end

    if line =~ /^<right\b/i
      next line
    end

    if line =~ /^<left\b/i
      next line
    end

    if line =~ /^<dialogData id='combat'/i
      next line
    end

    if line =~ /^<dialogData id='minivitals'/i
      next line
    end

    if line =~ /^<dialogData id='injuries'/i
      next line
    end

    if line =~ /^<dialogData id='stance'/i
      next line
    end

    if line =~ /^<dialogData id='Buffs'/i
      next line
    end

    if line =~ /^<dialogData id='encum'/i
      next line
    end

    if line =~ /<style id="roomName"/i
      next line
    end

    if line =~ /<style id="roomDesc"/i
      next line
    end

    if line =~ /^Also here:/i
      next line
    end

    if line =~ /<style id=".*?"\/>\s*You also see/i
      next line
    end

    if line =~ /^Obvious (paths|players):/i
      next line
    end

    if line =~ /<roundTime value=["']\d+["']\/>/
      next line
    end

    if line =~ /<castTime value=["']\d+["']\/>/
      next line
    end

    if line =~ /<prompt time=["']\d+["']>(.*?)<\/prompt>/
      next line
    end

    if line =~ /Speaking in .*? says something you don't understand\.|Borne on threads of spun magic and will, you cast forth your summons/
      next line
    end

    if line =~ %r{^(<nav rm=["']|<d cmd=["']go )}
      @pw_pending_leavers&.clear
      next line
    end

    # Skip certain You lines
    if line =~ LodeFilters.fast(/You are blinded momentarily by a flash of intense light\.|You notice .*? moving stealthily|You hear someone reciting a series of mystical phrases|You hear someone calling upon the powers of the elements|You hear someone chanting an arcane phrase|You feel more refreshed|You hear a distant song that lifts your spirits and touches memories of revelry long past|As your sight returns\, you realize|You see a blur out of the corner of your eye\, and .*? suddenly appears\.|You hear very soft footsteps\.|You hear someone deeply intoning a sonorous mantra|You see a golden ripple of light out of the corner of your eye that is reminiscent of a forge|You notice quicksilver seeping up from a nearby crack in the ground\,|You hear someone preparing a spell nearby|^You hear a slight crackling sound as .* slides .* into .*\.|Rising on the air\, the sound of horses\' clip\-clopping hooves greets your ears\, and within seconds you|^A veritable horde of butterflies descends on the area from every direction\,|^Pale\, swirling mist begins to billow out from nothingness before you\, and quickly coalesces into a small orb of shifting essence\.|^A large iridescent bubble floats into view and drifts down to the ground\,|^A greenish pulsing glow builds around|^A whirling bluish\-gray mist quickly coalesces nearby|^Shattered pieces of porcelain arrive on an errant breeze and begin to assemble themselves before your very eyes|^You feel .* protection extend to you as an incandescent veil coalesces around you|^You discard the .*? useless equipment\.|^You twinge slightly as your Empathic Link to|^You feel the unnatural surge of necrotic power wane away|^You are now in an offensive stance|^You currently have no valid target|You feel more refreshed|You hear a sound like a child weeping as a white glow separates itself from/i)
      LodeFilters.debug_filter("CERTAIN YOU LINE (...)", line)
      next nil
    end

    # CUSTOM SPELL PREP (2026) and learned preps (LodeFilters.learn_prep), matched
    # on the text without tags: written against plain text, the lists missed
    # every prep whose pronoun the game sends as a link. Ahead of the "You" pass-through so the
    # hidden-caster "You hear a faint muttering" variant is caught too
    if LodeFilters.prep_text(line) =~ LodeFilters.fast(LodeFilters::CUSTOM_SPELL_PREPS_2026) || LodeFilters.learned_prep?(line)
      LodeFilters.debug_filter("CUSTOM SPELL PREP 2026 (...)", line)
      next nil
    end

    if line =~ /^You|You prepare to cast/
      next line
    end

    if line =~ /^Your/
      next line
    end

    if line =~ /\byou\b/i && line =~ /\byour\b/i
      next line
    end

    # SECOND LINE OF SPELL CAST
    # Only a story line is "the next line": a room component (players, objects)
    # arriving in between used to be swallowed in its place.
    if @pw_skip_next_line && line !~ /<(?:component|compDef) id=/
      @pw_skip_next_line = false
      LodeFilters.debug_filter("SKIPPING SECOND LINE OF SPELL CAST (...)", line)
      next nil
    end

    # Gesture & Sing
    if line =~ /gestures at you\./
      @pw_skip_next_line = false
    elsif line =~ /<a [^>]+>[^<]+<\/a> gestures at <a [^>]+>[^<]+<\/a>\./i ||
          line =~ /<a [^>]+>[^<]+<\/a> gestures at a/i ||
          line =~ /<a [^>]+>[^<]+<\/a> makes a complex gesture at <a [^>]+>[^<]+<\/a>\./i ||
          line =~ /gestures\.|makes a complex gesture\.|continues to wax\.|skillfully begins to weave another verse into|sings a melody\.|gestures into the air\./
      LodeFilters.debug_filter("GESTURE (...)", line)
      @pw_skip_next_line = true
      next nil
    end

    # STANDARD SPELL PREP
    if line =~ /\.\.\.\s*$/ && line !~ /^You\b/ && line !~ /^Your\b/ && line !~ /#{Regexp.escape(Char.name)}/
      LodeFilters.debug_filter("STANDARD SPELL PREP (...)", line)
      next nil
    end

    # CUSTOM SPELL PREP (on the text without tags, as above)
    if LodeFilters.prep_text(line) =~ LodeFilters.fast(/rips the ethereal image asunder\, the motes coalescing at the tips of|rests a hand on .* chest\, eyes closed\, as a faint hum slowly builds in the air nearby\.|begins to make sinuous gestures with both hands\.|^Weaving .* hands in a complicated pattern\,|murmurs words of power into the air, summoning the elements to do .* bidding\.|intones a mystical orison, petitioning for the aid of .* patron\.|murmurs soft words into the air, the liquid syllables summoning the spirits to .* aid\.|traces a burning rune into the air, melding the spiritual and elemental powers by sheer force of will\.|whispers quietly into the wind, summoning the forces of nature to .* call\.|raises .* voice in rhythmic song, commanding the aid of the elements\.|lifts .* voice in a rallying cry, calling confidently on the power of .* patron for aid\.|weaves .* hands through the air, streamers of elemental mana twisting between .* fingers\.|raises .* clasped hands, fervently calling on the guidance of .* patron\.|outlines a luminous rune in the air, summoning the spirits to .* aid\.|scribes a hazy, dark sigil into the air, fusing elemental and spiritual power\.|casts .* voice into the air, causing the spirits to swirl around (?:him|her|them) with a sound like rustling leaves\.|lifts .* voice in song, skillfully twining elemental mana into .* harmony\.|traces .* patron's holy symbol in the air, using it to focus .* invocation\.|quickly intones a battle chant, imploring .* patron to lend (?:him|her|them) aid\.|melds a climactic chord into .* melody, .* voice rising in a crescendo\.|murmurs a twisting phrase, commanding both the elements and spirits together\.|invokes a short blessing, .* hands clasped in prayer\.|chants a short phrase, embers leaping from .* fingertips, as .* clenches .* hand into a smoke-shrouded fist\.|intones a mystical phrase, .* words flowing in a burst of speed, as .* hands move rapidly\.|chants a reverent prayer, imploring .* patron for aid in restoring the fallen to life\.|whispers a mystical phrase, as a nebulous haze shimmers into view around .* hands, casting them in murky shadows\.|whispers a mystical phrase, as pearlescent energy builds around .* hands, casting them in an opalescent silhouette\.|utters a sharp phrase, tiny thorns rippling across .* arms in a wave that moves toward .* hands\.|tucks .* hand behind .* back for a moment before moving it back to .* side\.|shower of sparks cascade from .* hands as .* intones a few words\.|gallimaufry of sounds pours from .* mouth as .* stumbles over some words\.|utters a plaintive plea to .*\.|lips move soundlessly\.|whispers a short prayer to .* followed by a soft incantation\.|fingertips momentarily glow a deep sanguine red as .* murmurs a few words\.|Looking bored, .* drones out a few words in a monotone\.|steeples .* fingers together and touches .* forehead to .* thumbs as .* prepares a spell\.|makes small, intricately twisting movements with .* hands at .* chest before projecting them outward abruptly\.|Inky shadows and twinkling lights commix around .* in a hypnotic eddy\.|rasps out a few words as tendrils of white smoke slither from .* mouth\.|Seven phantom tentacles sprout from the base of .* spine, wrapping .* in a binding embrace\.|gestures and quietly utters a phrase of magic\.|whispers something softly, and a whirlwind of flower petals envelops (?:him|her|them) before fading away into nothingness\.|Crystalline snowflakes drift softly down upon .* as .* says a few words\.|The scent of mournblooms fills the air as .* speaks a few words\.|A loud ticking sound emanates from .* as .* murmurs a short phrase\.|invokes the fury of a storm as .* prepares a spell\.|Anguished whispers amplify into a cacophony of sound that nearly drowns out .* attempts to prepare a spell\.|sketches a tart symbol and mutters an invocation to an unintelligible arkati followed by cheerful recitation\.|As .* slowly chants, swirls of tea-scented steam twist about .* before fading to nothingness\.|hands over the ground\, and a sudden chill fills the air as shadows rise to|chants in an arcane language which causes|face suddenly darkens as a ghostly death mask pinches|calling the forces of nature to aid|A swarm of ethereal crimson butterflies circle around|Polychromatic tentacles wrap about .* as .* chants a magical phrase\.|wrists and condenses into thrice\-wrapped coils as|face twisted with pain as if .* very bones are aflame|upturned palms and drift upwards as they build in intensity|traces a series of glowing runes along|whispers a quiet invocation\.|intones a sonorous mantra and shifts|Reciting the mystical phrases of|skin is suffused with a subtle gold glow as|pulses with a white-blue light\!|murmurs a brief incantation with a casual gesture\.|A soft\, white glow briefly surrounds|A strange cracking noise cuts across|hums an ancient hymnal that causes the shadows to strectch towards|intones a soft prayer and the patterns, which now dance like eels beneath waves|Calling out to the powers of chaos and life|Mystical phrases fill the air|whispers and a strawberry-hued wisp is summoned, flitting around|sending the cat back down its awkward perch as it accepts its bounty|murmurs a prayer to the spirits of the|eyes to the heavens as the fading image of Liabo appears behind|quickly growing in size as numerous sinuous misty tentacles reach out from within their untold depths|Someone begins singing|As someone sings|Someone unseen begins singing|eyes in concentration\, the runes on|murmurs a prayer to the dead that is an entreaty for aid|renews .* songs|stops singing\.|shaped vortex of air moves|releases upon .* a flurry of abjurations|Suddenly, a small bolt of energy arcs between them|eyes, looking slightly drained\.|strains, but nothing happens\.|The powerful look leaves|The light blue glow leaves|The very powerful look leaves|The white light leaves|The deep blue glow leaves|an eerie white glow blurring the outline of the bones beneath|Grating out an incomprehensible phrase|asking to be empassioned and have his desires fulfilled\.|fingers weave gossamer threads of energy into a weblike sigil\.|quickly intones a battle chant\, imploring|beseeches a reverent phrase while manifesting the elements\.|beseeches a reverent phrase while manifesting the elements\.|eyes flare and then emanate an amalgamation of elemental energy|With a sudden burst of enthusiasm, the sparks jump into .*? seems to glow with power\.|A vibrant stream of rainbow colors burst forth\, streaming alongside .*? motions before dispersing into an imperceptible mist\.|languidly traces a rune in the air\.|patron as sunlit gold radiance begins to take form\, swirling violently around|removes one of the chords from .*? harmony while maintaining the symmetry of those that remain\.|fingers\.\.\. but little else happens\.|gestures discreetly while murmuring a quiet incantation|stirring fingers through the ephemeral wings on|plucks two illusory strands out of the air and knots them together\.|gestures and utters a phrase of magic\.|prepares to sing\.|skillfully begins to weave another verse into|sings\, a squall of wind briefly swirls about|gestures while calling upon the lesser spirits for aid|A caliginous power manifests around|completes several complex gestures while an incantation tumbles from|intonation carrying a somber but determined quality\.|hums an ancient hymnal that causes the shadows to stretch towards|A salty sea breeze stirs as .* chants an old sailor's ditty|invokes the spirits of the harvest|sings a melody\, directing the sound of|hums a nearly inaudible tune\.|hand through the air\, cutting invisible runes\.|skillfully weaves another verse into|hisses a magical phrase at an incomprehensibly rapid pace\.|^Flickers of verdant green light emanate from|whispers arcane incantations\, and the air about|eyes glow crimson as a swarm of ethereal crimson\-eyed scarabs envelop|invokes the virtues of the stars, swirls of constellations appearing momentarily beneath|^The branches of .* sprout fresh green leaves in harmony with .* magical incantations\.|^The folds of .* float for a moment\, drifting in the currents of a phantom wind as .* calls the spirits to his aid\.|^As .* begins .* incantations\, the .* encircling .* begin to brighten as the fire lashes out\, engulfing|head\, reciting a quiet prayer of reverence as divine energy radiates from|^A vereri mirage briefly materializes to embrace|ripples with multihued elemental mana\, slowly unfurling into wispy tendrils of colorful light|liltingly begins to sing a sea chanty|you hear a number of ingredients being listed with a count of outstretched fingers|Wisps of .* light begin to swirl around|the drifting grains briefly sketching runes in the air\.|whispers something softly\, and a whirlwind of flower petals envelops|hands like effervescent cyclones before abruptly popping in unison\.|releases an audible breath of air\, something between a gasp and a sigh\.|^Rivulets of glowing mana trickle from|knuckles\, causing an ethereal coin of mana to appear\.|rattles off an incantation in an eager, breathless rush\.|chirps a merry little tune that rings with melodically through the air\./i)
      LodeFilters.debug_filter("CUSTOM SPELL PREP (...)", line)
      next nil
    end

    # Effects or Spells Beginning
    if line =~ LodeFilters.fast(/is surrounded by a white light\.|energy flicker restlessly about|A shimmering aura surrounds|form seems to momentarily waver and blend with the shadows\.|form shifts back from the shadows\.|With a crackling and splintering sound\, a latticework|vines dotted with crimson\-tipped thorns wrap eagerly about|carefully recombining the two halves of|body seems to glow with an internal strength\.|Wisps of blue flame crackle like static around|appears considerably more powerful.|The barrier of thorns surrounding|gains a look of renewed cognition of|assumes a stern, rough countenance, though|A faint blue glow surrounds|As the fragrant haze settles over .*? looks revitalized\.|blurs before your eyes\.|exhibits a much more regal air, power coursing through|appears to be keenly aware of|A faint .*? haze briefly tints the air about|appearance shimmers briefly\.|A brilliant aura surrounds|stands tall and appears more confident\.|as the violet flames surrounding it gain new life|causing violet flames to spring to life around it|blurs before your eyes\.|A fiery aura envelops|stops shimmering\.|The evanescent shield shrouding|Granules of cobalt light coalesce and dance around|Motes of .*? light appear and begin to swirl around|A sphere of snapping and crackling ethereal ripples expands outward from|Bolts of electricity dance restlessly around|The tempest of electricity swirls violently around|The sanguine liquid is visible for only an instant before it sinks into|Strands of translucent mana swirl about .*? in a protective barrier\.|You hear a loud \*POP\* come from .*? muscles\!|A churning spectral aura suddenly materializes around|appears filled with a confident and fearless composure\.|Dark red droplets seep out of .*? skin and evaporate\.|body suddenly grows darker\.|stands taller\, as if bolstered with a sense of confidence\.|body is surrounded by a dim dancing aura\.|is surrounded by a shimmering field of energy\.|appears somehow changed\.|is again\.  Perhaps it was a trick of the light\.|muscles seem to strain for an instant\.  A sense of loss can be seen in|face takes on a curiously blank expression\.|gives .*? arms a quick shake\.|sings something in Guildspeak that you don't understand\.|The .*? seems to respond to the magic of .*? song\.|A look of intense focus comes over|seems to blend into the surroundings better|The air about .*? shimmers slightly\.|looks more aware of the surroundings\.eyes begin to shine with an inner strength\.is surrounded by an aura of natural confidence\.|begins to move with cat\-like grace\.|suddenly looks much more dextrous\.|looks charged with power\.|basks in a divine force that suddenly surrounds|and it dissolves into a puff of emerald-hued smoke\.  A verdant mist seeps from|the gem appears to improve in quality and color\.|sparkles a little more and is void of some natural imperfections\.|the gem appears to improve in quality and color\.|is surrounded by an aura of natural confidence\.|With a stuttering jolt\,|focuses intently\, and a faint shimmer of mystic energy ripples across|The divine force suddenly surrounds|A wave of snapping and crackling ethereal ripples moves outward from|Rippling cylinders of spiritual force encompass|The dully illuminated mantle surrounding|acquires a look of determination and appears more clearly focused\.|appears filled with a renewed confidence and fearlessness\./) && line !~ /#{Regexp.escape(Char.name)}/
      LodeFilters.debug_filter("EFFECTS BEGINNING (...)", line)
      next nil
    end

    # Effects or Spells Ending
    if line =~ LodeFilters.fast(/seems hesitant, looking unsure of|seems slightly different|air stops shimmering around|spirits are no longer lifted|undulate and grow stronger|slow down and become less nimble|slow down and become a bit less nimble|energy fades from around|gleam fades from|creaks and twists briefly before disintegrating|returns to its natural state|look of grim determination|slowly exhales as|suddenly appears less powerful|appears less powerful\.|seems somewhat less buoyant|posture becomes noticeably more relaxed|The bright luminescence fades from around|appears to be less protected|appears to lose some confidence|The shimmering aura fades from around|loses some awareness\.|seems a bit less imposing\.|appears slightly less composed\.|The wall of force disappears from around|The mote of white light next to|becomes unbalanced for a second, then recovers\.|appears to lose some internal strength\.|The appearance of great calm leaves|The brilliant aura fades away from|The faint blue glow fades from around|complexion returns to normal\.|dull golden nimbus fades from around|look of renewed cognition fades\.|seems to thin slightly\.|becomes solid again\.|aura suddenly vanishes from around|undulate and fade away\.|movements no longer appear to be influenced by a divine power|seems less resolute\.|chest slows before dying away with a final burst of energy|blood shield shrivel and dry|doesn't seem quite the same as|The lust for blood fades from|flare up one last time before vanishing with a staticky crackle\.|suddenly stops moving light\-footedly|is no longer moving so silently\.|no longer moving so silently\.|A few withered tendrils of .*? fall away from|body\, swiftly dissipating into the air\.|relaxes a little\.|seems to lose some dexterity\.|returns to normal color\.|The brilliant luminescence fades from around|regal air swiftly drifts away\.|Cobalt light separates itself from|Slowly evaporating, a faint hint of brine is all that remains upon|falls away\, unraveling as it fades\.|ethereal censer fades away\, leaving only a faint lingering scent of incense\.|The .*? fades from .*? eyes\.|The misty halo fades from|The focused look leaves|A blue\-green aura briefly flares up .*? before dissipating into nothingness\.|An incandescent veil fades from|The shimmering multicolored sphere fades from around|The tingling sensation and sense of security leaves|The silvery luminescence fades from around|glances around, looking a bit less confident\.|surge of empowerment fades\.|posture relaxes briefly\.|The sparking electricity surrounding|hazy and indistinct form returns to normal\.|appears somehow different\.|is no longer protected by the shimmering field of energy\.|no longer bristles with energy\.|The layer of raw elemental energy surrounding|spell falters as it takes hold on|one last time before fading entirely\.|The swirling whirlwind around|A faint silvery glow fades from around|The forceful strain in|glistening faintly before stilling to normalcy|looks less calm and refreshed than a moment ago\.|skin withdraw\, submerging out of sight|appears less dazed and confused\.|The rage fades from|The fiery aura surrounding|The ineffable aura of allure fades from|A look of concentration briefly passes across|loses .*? murky complexion\.|skin settles into quiescence\.|tension abates somewhat\.|suddenly shoot off in all directions, then quickly fade away\.|appears less confident\.|begins to breathe less deeply\.|The dim aura fades from around|Deep blue motes swirl away from|The opalescent aura fades from around|The dim aura fades from around|The air calms down around|A silvery fog coalesces around|stance\, no longer braced for impact|barrier flashes rapidly and the sound of breaking crystal can be heard as it cascades down around|sloughing away with a faint shimmer\.|The scant motes of darkness clinging to|The subtle nimbus that radiates from|The blood red haze dissipates from around|Swirls of mana encircling .*? slowly dissipate|seems to lose some internal strength\.|flickers once and shudders before fading completely\.|Dim steel grey lines of energy flicker one last time about|The radiant golden light that fills|As abruptly as it began\, the tailwind embracing .*? goes still\.|looks slightly less tense than he did a moment ago\.|intense rage dwindles away\.|appears less secure\.|The pure white radiance swirling around|shimmers and flickers briefly before fading\.|^An ethereal golden collection bowl drifts out of|Darkness punctuated by a constellation of starry pinpoints wells up around|^A white glow rushes away from|shimmers momentarily before the evanescent shield surrounding|A silver light faintly flickers around|The layer of raw elemental energy surrounding|You twinge slightly as your Empathic Link to|loses its focused look\.|seems to lose some focus as his eyes narrow and shift momentarily to one side\.|^The last hints of auroral color die from around|exhales the last of a virulent green mist\.|looks momentarily uneasy\, but quickly recovers\.|^A shadow seems to detach itself from/) && line !~ /#{Regexp.escape(Char.name)}/
      LodeFilters.debug_filter("EFFECTS ENDING (...)", line)
      next nil
    end

    # Scroll Infusion
    if line =~ /^An ethereal wisp suddenly leaps from/ && line !~ /#{Regexp.escape(Char.name)}/
      LodeFilters.debug_filter("Scroll Infusion (...)", line)
      next nil
    end

    # Scripted Items
    if line =~ LodeFilters.fast(/idly spins the base of|and adopts a nefarious expression\.|center-most crystal winks briefly, but nothing else happens|A ripple of .*? light shimmers over the surface of the|A brief shimmer of .*? light erupts from inside the|A fiery plume of hissing smoke trails|then sets to work on each piece, meticulously checking the shaft, fletching, and tips for damage|the illumination of its sigils slowly ebbs away|touch, a number of sigils worked into its grain take on a faint luminescence|tracing the outline of an arcane sigil before sinking away|armoire|and the .*? flying above .*? shoulder glow slightly\.|shoulder places its hands out in front of itself|shoulder whispers something to|single .*? tentacle rises from its surface|at the top of .* disappearing back into the|The .*? flying over .*? shoulder says|and removes the silky strands that were binding it to|pushes the heel of .*? empty hand against|Fibrous tendrils of mana coalesce from the surroundings and coats|ear as the magical ward protecting|ripples faintly with contained energy\.|burst into baneful white flames|Impenetrable darkness erupts midair for a moment before vanishing into nothingness\.|separates the weapon into two halves\.|appears incorporated into some of the decorations on the|their rhythmic movement an ever\-shifting constellation|The distorted surface begins to mend as glyphs appear and fade across its surface|shoulder vanishes in a brief, white flash of light\.|eyes glow brightly for a moment and .*? appears energized\!|and adopts a grim look of empowerment\.|burst into pure white flames\!|Several sigils incised along .*? flicker briefly with|A low thrumming \*BOOM\* fills the area as ethereal motes form into a small pile of flickering sand that collects at|by the loop on the end of its handle\.|The latticework of .*? surrounding the|murmured invocation\, the sigil\'s power blazes forth in trails of pale energy and surges into|gently taps and strokes the vines wrapped around .*? and the vines recede|A wayward .*? shoulder and drifts to the floor.|glimmers of .*? energy flicker away from its billowing fabric like sparks and swirl around|runes scribed into the grain of its pole flare bright and fade in sequence one after another in a pattern reminiscent of tumbling embers|and an impenetrable darkness erupts around|fist\, a faint flicker of energy dances about|with a flash of .*?  A powerful burst of .*? lingers briefly in the air\.|hand drags itself by dint of arm strength and sheer will up|A low crackling sound accompanies the momentary flare of a sigil on|The mirror-like clones of the .*? fade away\.|flying over .*? shoulder says|skin painfully rip away\, vines quickly retreating\.|the shroud of misty white thorns coalescing around it part slightly|causing the coraesine relic bound to hilt to take on|invokes the .*? name of the gods|light\.  A low rumble lingers briefly in the air\.|bracer twice in quick succession\, opening a small spring-loaded compartment|easily plucks .*? out of it and twists the end cap back into place\.|With a quick flourish .*? notes the foraged item with a few strokes of chalk before placing the writing instrument back into the|Bending over .*? and plucks it free from|^A lump bulges the skin of|opening its lid and shaking a|into a series of straps on the back of|A hissing cloud of green necrotic haze trails|^With careful precision\,|^With a sudden cross\-body motion toward|lifts the sheer gauze veil on|dramatically brushes .*? fingers lightly across .*? case\, causing a spark to ignite across the surface\.|^A .* energy trails .*? as .*? stows it in|^Ribbons of bluish\-green light burn into existence and swirl around|^An ethereal bluish\-green light swirls around the blade of|^A haze of virescent fumes dissipates from around .*? as .*? slings it over .*? shoulder\.|glyph winks briefly\, but nothing else happens\.|moths flutters out from inside|slowly raises one hand to the sky and lets loose a sonorous shout|With a raised arm and sonorous howl|\, and adopts a malicious expression\.|shoulder glows brightly as a single .*? sphere begins to circle around|^The shadows disperse from around the sinuous body and the serpent returns to its customary position\./) && line !~ /#{Regexp.escape(Char.name)}/
      LodeFilters.debug_filter("SCRIPTED ITEM (...)", line)
      next nil
    end

    # Arcariums
    if line =~ /pulses a malevolent crimson before inexorably drawing a/ && line !~ /#{Regexp.escape(Char.name)}/
      LodeFilters.debug_filter("ARCARIUMS (...)", line)
      next nil
    end

    # Selling Interaction
    if line =~ LodeFilters.fast(/<a [^>]*?noun="([^"]+)">[^<]*<\/a>\s*?(steps)|glances at it briefly\, then hands <a [^>]*?noun="[^"]+">(?:him|her)<\/a>|^[A-Z][a-z]+ asks .* if .* would like to buy.*|^[A-Z][a-z]+ asks .* to appraise|^The <pushBold\/><a [^>]*?noun="([^"]+)">[^<]*<\/a><popBold\/> says\, \"Sorry\, <a [^>]*?noun="([^"]+)">[^<]*<\/a>\, I'm not buying anything this valuable today\.  Maybe tomorrow\.\"|^The <pushBold\/><a [^>]*?noun="([^"]+)">[^<]*<\/a><popBold\/> removes the gems and hands|^The <pushBold\/><a [^>]*?noun="([^"]+)">[^<]*<\/a><popBold\/> takes .*?\, inspects the contents carefully\, and removes the gems|and says\, \"I don't have that much spare silver\, so I will have to give you a|^The <pushBold\/><a [^>]*?noun="([^"]+)">[^<]*<\/a><popBold\/> takes .*? inspects (?:it|the contents) carefully|^The <pushBold\/><a [^>]*?noun="([^"]+)">[^<]*<\/a><popBold\/> says\, \"That's not quite my field\,|^The <pushBold\/><a [^>]*?noun="([^"]+)">[^<]*<\/a><popBold\/> then returns .*? to|^<a [^>]*?noun="([^"]+)">[^<]*<\/a> touches .*? as .*? asks <pushBold\/><a [^>]*?noun="([^"]+)">[^<]*<\/a><popBold\/> a question\.|^[A-Z][a-z]+ steps aside to talk with .*? about|^<pushBold\/><a [^>]*?noun="([^"]+)">[^<]*<\/a><popBold\/> takes .*?\, examines it\, and quickly returns it to .*? with a shrug\.|^<a [^>]*?noun="([^"]+)">[^<]*<\/a> asks .*? (?:to appraise|if he would like to buy)|Grundael takes .*?\.  Realizing it's empty\, his face reddens and he returns it\.|Grundael frowns and says\, \"Oh no no\.\.\.|hesitantly before paying <a [^>]*?noun="([^"]+)">[^<]*<\/a> some silvers\.|hands it back to <a [^>]*?noun="([^"]+)">[^<]*<\/a> along with some silver\.|exclaims\, \"Quit wasting my time <a [^>]*?noun="([^"]+)">[^<]*<\/a>\!\"/) && line !~ /#{Regexp.escape(Char.name)}/
      LodeFilters.debug_filter("SELLING (...)", line)
      next nil
    end

    # Inventory Interaction
    # An everyday verb ("draws", "raises", "takes") counts only with an item in
    # the line: item links have a positive id, a player's is negative. Without
    # that, emotes went too ("draws a measured breath", "raises an eyebrow").
    if line =~ LodeFilters.fast(/^<a [^>]*?noun="([^"]+)">[^<]*<\/a>\s*?(absent\-mindedly drops|carefully adds|carefully eyes|carefully hangs|carefully pins|carefully places|carefully pours|carefully removes|carefully secures|carefully unpins|carefully straps|casually tosses|deftly removes|discreetly stows|discreetly removes|fiddles with the|flutters out from inside .*? dropping|gently layers|is admiring|just opened|just closed|put .*? in|quickly whips|searches through|securely attaches|sheathes|stows|summons a swarm|unsheathes|vanishes|opens the various containers on|closes the various containers on|traces a (?:series of glowing runes|sign|simple symbol) |raises a hand while murmuring|slips (?:in|through) |takes on a sickly pallor|draws <a [^>]*>\w+<\/a> \w+ wings )|^<a [^>]*?noun="([^"]+)">[^<]*<\/a>\s*?(adjusts|attaches|brushes|digs|drapes|draws|equips|flips|grabs|hangs|passes|pops|pours|presses|produces|pulls|pushes|puts|raises|reaches|removes|retrieves|rummages|secures|seizes|slides|slings|slips|swaps|takes|throws|traces|tosses|tries|tucks|twists|withdraws|works)\b.*?<a exist="\d|reaches toward the|slides out a|With a slight roll of .*? shoulder|vanishes into the depths of|seemingly floats up out of|^Slipping its loop from|^Flicking .*? opens the blades of .*? in one smooth\, silent motion\.|^As .*? draws a|from a series of straps on the back of|then suddenly several articles of clothing fly out of the|one of the smaller compartments inside|squeezes .*? with all of .*? might and it shatters apart, revealing|carefully applies dollops of .*? poison to key areas of|picks at the knot holding|ties .*? shut tightly\./) && line !~ /#{Regexp.escape(Char.name)}/
      LodeFilters.debug_filter("INVENTORY (...)", line)
      next nil
    end

    # Drinking, Eating, Healing, Transferring
    if line =~ LodeFilters.fast(/takes a drink|takes a bite|concentrates|gradually fades\, forming on|dwarf empath tattoo|begins to look better as the cuts on|focuses on .* with intense concentration|The cuts on .*? close and the bruises fade|The scar on .*? glows faintly white before fading altogether|The bruises around .*? fade\.|begins to look a little better\.|appears entirely restored\.|looks much more calm and refreshed\.|veins stand out briefly\.|begins to look better|gradually fades\, affecting|fingertips using a gentle\, circular motion\.|pours a dose|flesh as dark essence restores|wavers with sudden fatigue|looks better\.|skin looks healthier\.|loses some of .*? pallor.|bears the wound in|gobbles down a big bite|in one enormous bite|There is a bright flash and|flinches visibly in pain as|with an air of determination\.|An image of Liabo reflects in|is bathed in a column of silver moonlight\, invigorating|is bathed in a column of silver moonlight\, fully restored at|own keeping\, leaving behind new-grown flesh\.|Golden\-green warmth extends from|looks a little better\.|forages around briefly|forages briefly and manages to find|A swarm of scarabs erupts below .*? removing|^Crimson mist seeps from|skin takes on a slight flush as|wounds begin to mend as the argent cocoon pulses with light|then dissolves into thousands of tiny lights before fading away|mouth open\, and pours in a small amount of/) && line !~ /#{Regexp.escape(Char.name)}/
      @pw_skip_next_line = true
      next nil
    end

    # Lockpicking
    if line =~ LodeFilters.fast(/^<a [^>]*?noun="([^"]+)">[^<]*<\/a>\s*?(begins to meticulously examine|detaches a|settles into the difficult task of picking the lock on|appears extremely focused|looks up with a big grin on|goes about disarming|no longer appears focused|speaks briefly with|fiddles with .*? for a moment|gets .*? stuck in the lock|carefully pushes a small wad of cotton into the lock mechanism.\|removes a pair of metal grips from|refines .*? a bit\.)|Then\.\.\.CLICK\!  It opens\!|and slips it into the crack between the lid and the base, apparently cutting something within|and carefully reaches into the locking mechanism|The scintillating light fades from .*? hands\.|Using a pair of metal grips|peers thoughtfully into the lock mechanism of|Taking a small lump of putty from/) && line !~ /#{Regexp.escape(Char.name)}/
      LodeFilters.debug_filter("LOCKPICKING(...)", line)
      next nil
    end

    # Magic Items
    if line =~ /rubs a.*?<a [^>]*?noun="[^"]+">[^<]+<\/a>.*?in <a [^>]*?noun="[^"]+">(?:his|her)<\/a> hand\./
      LodeFilters.debug_filter("MAGIC ITEM (...)", line)
      @pw_skip_next_line = true
      next nil
    elsif line =~ /rubs <a [^>]*?noun="[^"]+">(?:his|her)<\/a> <a [^>]*?noun="[^"]+">[^<]+<\/a>/
      LodeFilters.debug_filter("MAGIC ITEM (...)", line)
      @pw_skip_next_line = true
      next nil
    elsif line =~ /suddenly disintegrates\!/i && line !~ /^Your .* suddenly disintegrates\!/
      LodeFilters.debug_filter("MAGIC ITEM (...)", line)
      next nil
    end

    # Disks
    if line =~ /goes off in search of its master.|arrives in the room, shivering violently.  It then disintegrates./
      LodeFilters.debug_filter("DISK (...)", line)
      next nil
    end

    # Player Ambients
    if line =~ /A feral golden gleam flashes through .*? eyes\./
      LodeFilters.debug_filter("PLAYER AMBIENTS (...)", line)
      next nil
    end

    # Environment Ambients
    if line =~ LodeFilters.fast(/^A swirling current tugs .*? gently back and forth\.|^The sand shifts beneath .*? feet\, sending up small clouds of sea bottom\.|^Something silver and swift darts between .*? ankles\.|^A crab scuttles sideways across a rock carpeted in mossy growth before darting away from|^Shifting currents set .*? hair aswirl in a slow .*? cloud about .*? head and face\.|^Tiny bubbles drift upward from a hidden fissure in the seabed\, floating around .*? before disappearing into the depths\.|^A swell of turbulence sends .*? drifting off to one side\.|^A tiny bubble escapes .*? mustache\.|^A sub\-surface swell bobs .*? lightly up and down\.|almost loses its content as it sways about in the water\.|^A wee bubble of air escapes .*? beard\./)
      LodeFilters.debug_filter("ENVIRONMENT (...)", line)
      next nil
    end

    # NPCs
    if line =~ LodeFilters.fast(/stops to speak with|confers quietly with|lumbers in, swathed in darkness\.|falls deeper into bloodthirst\, the darkness swathing|lumbers .*? desiccated tendons in .*? legs popping as he goes\.|slack lips release a tormented moan\.|missing ears as if beset by voices only|taking on monstrous proportions before diminishing back to its original shape\.|decaying teeth in a horrible parody of a warrior's snarl\.|glowing tattoos pulses once, brightening precipitously before returning to normal\.|scampers up to .*? on its wooden legs\./)
      LodeFilters.debug_filter("NPC (...)", line)
      next nil
    end

    # Duskruin
    if line =~ /An announcer shouts\, \"Our next combatant/
      LodeFilters.debug_filter("Duskruin (...)", line)
      next nil
    end

    # ManaTrawl
    if line =~ LodeFilters.fast(/negotiates with a robe\-draped trawl\-caster in order to play Mana Trawl|waggles with intent|waggle steadies into rhythm|waggle appears right this time|stuffing some consolation aevit into .*? pocket\.|gesture is perfect\, at least in theory|waggles through apparent injury|A robe\-draped trawl\-caster chuckles\. \"<a [^>]*?noun="[^"]+">[^<]+<\/a> did something\!\" they exclaim\, while handing|, passing <a [^>]*?noun="[^"]+">[^<]+<\/a> a box in exchange\.|They hand <a [^>]*?noun="[^"]+">[^<]+<\/a> a faintly humming container as acknowledgment\.|<a [^>]*?noun="[^"]+">[^<]+<\/a> waggles with measured grace\.|offers <a [^>]*?noun="[^"]+">[^<]+<\/a> a token package in its place\.|and hands <a [^>]*?noun="[^"]+">[^<]+<\/a> a box in quiet recognition\.|<a [^>]*?noun="[^"]+">[^<]+<\/a> humming creation wrapped in a impressive package\.|giggles while speaking with <a [^>]*?noun="[^"]+">[^<]+<\/a>\.|<a [^>]*?noun="[^"]+">[^<]+<\/a> waggles in rhythm with your pulse\./)
      LodeFilters.debug_filter("ManaTrawl (...)", line)
      next nil
    end

    # initialize tracking variables
    @pw_pending_joins        ||= {}   # name => Time.first_seen
    @pw_confirmed_players    ||= []   # names we've announced "enters" for
    @pw_pending_leavers      ||= []   # names queued for directional-leave handling
    @pw_last_seen_players    ||= []   # remember who was here last

    if LodeFilters.show_movement
      # Movement messages, by what happened rather than by wording: the game
      # sends the room-players list first, then the message for whoever came
      # or went, then the prompt. A line in that gap naming one of them is
      # their movement message, however it is worded (spells, prestige
      # walks, new effects). Hiding and coming out of hiding change the list
      # too; those stay shown, and are all the list change was about: what
      # that player does next is not movement. The line is theirs when the first player in
      # it is one of them: not what someone else does to a newcomer, nor a
      # thing that shares their name (players' links have negative ids).
      # (Speech never gets this far: it went through above.) A stun or its
      # end is shown, with their movement line still to come. So is a line
      # with a creature in it (an attack, a creature's spell), and after it
      # nothing more of theirs is taken for movement: they are here and
      # fighting. The room's player list sent again is not their line either.
      movers = line.scan(/<a exist="-\d+" noun="([^"]+)"/).flatten.map(&:capitalize) if @pw_moved
      @pw_moved -= movers if @pw_moved && (line.include?('<pushBold/>') || plain_line =~ /\bhid(?:e|es|ing|den)\b|from the shadows/i)
      if @pw_moved && Time.now - @pw_moved_at < 2 && !(plain_line =~ /\bstun/i) &&
         !line.match?(/<comp(?:onent|Def) id=['"]room players/) &&
         @pw_moved.include?(movers.first) && !(named = movers & @pw_moved).empty?
        LodeFilters.debug_filter("MOVEMENT (#{named.join(', ')})", line)
        # One line each: what a newcomer does next (a wave, a bow) is shown.
        @pw_moved -= named
        if (leaver = (named & @pw_pending_leavers).first)
          way = line[/<d cmd='go (\w+)'>/, 1] || line[/through an? <a [^>]*>(.*?)<\/a>/, 1]&.downcase
          respond(way ? "#{leaver} leaves #{way}." : "#{leaver} leaves.")
          @pw_pending_leavers.delete(leaver)
        end
        next nil
      end

      # detect your own movement so we don't mis-attribute joins/leaves
      if line =~ %r{^(?:<nav rm='\d+'/>|<d cmd='go \w+'>\w+</d>|You (?:go|walk|move) \w+)}i
        @pw_recent_self_movement = true
        @pw_pending_joins.clear
        @pw_pending_leavers.clear
        LodeFilters.set_hidden_player_detected(false)
        next line
      end

      # raw XML room-player updates
      if line =~ /<(?:component|compDef) id=['"]room players['"]>(.*?)<\/(?:component|compDef)>/i
        current_players = $1.scan(/noun="([^"]+)"/i).flatten.map(&:capitalize).uniq
        LodeFilters.group_dirty = true
        self_movement = @pw_recent_self_movement

        unless self_movement
          # schedule joins
          (current_players - @pw_last_seen_players).each do |name|
            @pw_pending_joins[name] = Time.now
          end

          # schedule leaves
          leaves = @pw_confirmed_players & (@pw_last_seen_players - current_players)
          @pw_confirmed_players -= leaves
          @pw_pending_leavers = leaves.reject { |n| n == Char.name }
        else
          @pw_pending_leavers = []
        end

        # With whoever an earlier list in this gap brought and no line has shown yet.
        @pw_moved    = self_movement ? nil : @pw_moved.to_a | (current_players - @pw_last_seen_players) | (@pw_last_seen_players - current_players)
        @pw_moved_at = Time.now
        @pw_last_seen_players    = current_players
        @pw_recent_self_movement = false
        LodeFilters.debug_filter("ROOM PLAYERS (...)", line)
        next nil
      end

      # announce delayed joins
      now    = Time.now
      joined = []

      @pw_pending_joins.dup.each do |name, first_seen|
        if now - first_seen >= 3
          if @pw_last_seen_players.include?(name)
            joined << name
            @pw_confirmed_players << name unless @pw_confirmed_players.include?(name)
          end
          @pw_pending_joins.delete(name)
        end
      end

      case joined.size
      when 1 then respond "#{joined.first} enters."
      when 0 then # nothing
      else respond "#{joined.last}'s group enters."
      end

      # handle directional and plain leaves
      if @pw_pending_leavers.any?

        if line =~ /AS\:/i
          next line
        end

        if line =~ /CS\:/i
          next line
        end

        if line =~ %r{^<a [^>]+>[^<]+</a>\s+(?:kneels|stands|sits|lies)}
          next line
        end

        if line =~ /<a .*?noun="([^"]+)">[^<]+<\/a> just went (?:<d cmd='go (\w+)'>\w+<\/d>|through a <a .*?>(.*?)<\/a>)/i
          name      = $1.capitalize
          direction = $2 || $3&.downcase
          if @pw_pending_leavers.include?(name)
            respond "#{name} leaves #{direction}."
            @pw_pending_leavers.delete(name)
            next nil
          end
        end

        respond "#{@pw_pending_leavers.first} leaves."
        @pw_pending_leavers.clear
      end
    end

    if LodeFilters.debug_filter_enabled && line.strip == ">"
      echo "*** DEBUG: Unfiltered '>' line passed through: #{line.inspect} ***"
    end

    line
  }

  # downstream_proc has ~40 separate "next nil" suppression points across its
  # combat/arrival/spam filters. If the server ever bundles a genuine
  # <output class="..."/> mono-formatting tag onto a line one of those
  # branches drops, the tag goes with it -- and since the matching open/close
  # tag isn't necessarily on the SAME line, dropping just one half leaves the
  # FE stuck thinking it's still in (or out of) mono mode with no balancing
  # tag ever arriving to clear it. Rather than audit/patch every branch
  # individually, wrap the whole proc: whatever it decides to suppress, any
  # <output> tag riding on that line still gets forwarded on its own.
  #
  # Originally only covered <output>. A live raw-XML capture showed the
  # server can glue a <popBold/> directly onto a <prompt .../> with no
  # separator on the same chunk (e.g. "<popBold/><prompt time='...'>&gt;
  # </prompt>", seen right after a speech line that happened to be
  # re-sent bold-wrapped) -- if any suppression branch ever matches a line
  # like that, the exact same stuck-mono-mode class of bug applies to the
  # prompt cycle itself (the FE never gets the prompt refresh that line
  # carried) and to bold state (a lone <popBold/> with no matching
  # <pushBold/> ever arriving, or vice versa). Widened to preserve those
  # too, for the same reason <output> already was.

  @pw_prep_held = nil
  downstream_proc_filtered = downstream_proc
  downstream_proc = proc { |line, server_string|
    result = downstream_proc_filtered.call(line, server_string)
    next result unless result.nil?

    # Roundtime/casttime and stream open/close tags ride along on combat
    # lines too (confirmed live: "<roundTime value='...'/>Bloodstained light
    # spills..."), so they're kept for the same reason -- a dropped
    # <popStream/> leaves later text routed to the wrong window.
    #
    # Panel and state XML rides along the same way: vitals and minivitals bars,
    # experience, stance and injuries (dialogData), status icons (indicator),
    # compass, hands and prepared spell. A live replay showed ten vitals
    # updates and a hidden-icon update thrown away in five minutes of Combat
    # ALL, leaving the bars stale. The filters above already let these through
    # when they arrive on their own line; this keeps them when they arrive glued
    # to a line that gets dropped. Room components are deliberately left out:
    # the room-players component is dropped on purpose.
    next nil unless line.to_s.include?('<')

    preserved = line.to_s.to_enum(:scan, LodeFilters::PRESERVED_ON_DROP).map { Regexp.last_match[0] }.join
    preserved.empty? ? nil : preserved
  }

  # Learning preps (see LodeFilters.learn_prep): a line that could be a
  # player's prep waits for the next line, which comes in the same packet a
  # few milliseconds later (at worst the prompt). If that is the same
  # player's cast line, it counts toward the line being their prep
  # (LodeFilters.prep_seen): learned and dropped once that is clear, else
  # it goes out just ahead of the next line, unchanged.
  # Lich parsed both before any hook ran, so game state never waits.
  downstream_proc_kept = downstream_proc
  downstream_proc = proc { |line, server_string|
    held = @pw_prep_held
    @pw_prep_held = nil
    if held && (caster = line.to_s[LodeFilters::PREP_CAST_LINE, 1]) && held[:who].first == caster &&
       LodeFilters.prep_seen(held[:key], cast: true)
      LodeFilters.debug_filter("LEARNED SPELL PREP (...)", held[:line])
      LodeFilters.learn_prep(held[:key])
      # The prep goes, but not the timing, prompt or stream tags riding on
      # it: those still go out, once and in order, ahead of the cast.
      kept = held[:line].to_s.to_enum(:scan, LodeFilters::PRESERVED_ON_DROP).map { Regexp.last_match[0] }.join
      held = kept.empty? ? nil : { line: kept, tags: true }
    end
    result = downstream_proc_kept.call(line, server_string)
    if LodeFilters.filter_spam && result.is_a?(String) && result == line.to_s && (who = LodeFilters.prep_candidate(line))
      key = LodeFilters.prep_key(result)
      LodeFilters.prep_seen(key)
      @pw_prep_held = { line: result, who: who, key: key }
      result = nil
    end
    next result unless held

    out = held[:line]
    out = "#{out}\r\n" unless held[:tags] || out.end_with?("\n")
    result ? out + result : out
  }
  downstream_proc
end

# The lines BATTLE shows for itself: what a search gave you, the creatures
# coming and going, the hazards, your companion, a creature's repeated doings.

module Lode
  # --- BATTLE takes over some kinds of lines -----------------------------------
  # While BATTLE shows, each by a switch of its own that starts off:
  #   battle-loot          the lines of a search and of skinning (what it had,
  #                        a boost it gave, what you skinned, your picking it
  #                        up) leave the story; each find shows over its
  #                        creature instead, by name, and with a +1 once you
  #                        hold it, for LOOT_MS or until you are in another room.
  #   battle-arrivals      a creature walking in or away leaves the story: its
  #                        picture shows it.
  #   battle-hazard-lines  a hazard forming or fading, while BATTLE shows the
  #                        hazards.
  #   battle-companion     your own companion following you and idling. What it
  #                        does with your weapon stays.
  #   battle-flavor        a line about one creature alone, from the sixth time
  #                        the very same line comes (counted for good, in a
  #                        file of LODE's own).
  # Never a line with you in it, or with a player's name: your own moves, and
  # what is done to you and to the others, are the story's.
  # A hook of its own, the last one before the story's: every other listener
  # (the last actions, the treasure at your feet, experience, the filter, other
  # scripts) has had the line by then. With no switch on, or BATTLE hidden,
  # there is no hook at all.
  LOOT_HEARS = 'lode_loot'
  LOOT_LEAD = %r{\A.*</(?:dialogData|component|compDef|compass|spell)>} # what the game sent ahead of the words on their line: kept
  LOOT_MS = 10_000
  LOOT_MOST = 8 # finds shown, the newest first
  LOOT_SAME = 5 # times the very same line is shown before it is left out
  LOOT_SEEN = 4000 # different lines counted
  LOOT_SEEN_FILE = 'seen_lines.json'
  LOOT_SEEN_EVERY = 30 # seconds between two writes of the counts
  LOOT_CLEAR_FILE = 'seen_cleared.json' # what was cleared and when, for the other characters' LODE, each of which writes the whole table
  LOOT_CLEARS = 200 # of them kept
  LOOT_CLEAR_TRIES = 4
  LOOT_ANSWER_SECS = 5 # a command is owed its answer this long
  LOOT_OWED_MOST = 20
  LOOT_CLEAR_LOOK = 5 # seconds between two looks at that file
  LOOT_TAKEN = ' cleared to' # in the table's file: the time of the newest clear it has taken in (no line: its value is no whole number)
  LOOT_SEEN_SHOWN = 300 # lines the review lists
  LOOT_SEEN_SAID = 40 # lines the command prints
  REPEATED_CMD = /\A\*lode\s+repeated(?:\s+(\S.*?))?\s*\z/i.freeze
  # Never counted, so never left out: what you act on or the combat filter owns. A death, a spell
  # being prepared, hiding and being found, and a creature's state (down, up, held, stunned, weakened).
  LOOT_DEATH = /\b(?:dies|death|dead|lifeless|life going out|decay(?:s|ing)? (?:away|into)|collapses|crumbles|expires)\b/i.freeze
  LOOT_SAME_NOT = Regexp.union(
    LOOT_DEATH,
    /\b(?:webbing|ensnared|restraining|curls up|disoriented|confused|blinded|wakes up|startled|falls down|stands back up|upright|sits down|stirs|staggers|totters|slumps|in a daze|enthralled)\b/i,
    /\b(?:spell form|raw mana|waves (?:his|her|its|a) \w+|flicks (?:his|her|its) hands|sing(?:s|ing)?|song|chanty|shanty|sigil|syllable|blends with|vanish\w*|from sight|never to be seen)\b/i,
    /\b(?:awkward proposition|is struck|unable to avoid|avoids the|launches itself|regain (?:his|her|its) composure|recover some strength|lose some|back into action|waking up|does not react|unaffected|lips working)\b/i,
    /\b(?:incantation|phrase|chant(?:s|ing)?|prayer|invocation|utters|murmur\w*|mutter\w*|rasps out|gestures?|traces|steeples|raises (?:his|her|its) voice)\b/i,
    /\b(?:hiding|into the shadows|fades (?:from|into)|slips (?:into|out of)|comes into view|is revealed)\b/i,
    /\b(?:falls over|knocked (?:down|to the ground|out of)|to the ground|stands up|(?:to|onto|on) (?:his|her|its) feet|standing position|struggles to rise|rises? (?:slowly|fluidly|back)|leaps up|jerks up)\b/i,
    /\b(?:rooted|stunned|unconscious|consciousness|awareness|recovers|recover (?:his|her|its)|vulnerable|no longer|less protected|protected by|weak and feeble|sluggish\w*|dazed)\b/i,
    /\b(?:confusion|somehow different|slow down|distracted|panic\w*|terror|recoils|freezes|dodges|evades?|favor (?:his|her|its) wounded|surrounded by|buffeted|convulses|pinned|tumbles)\b/i,
    /\b(?:webbed|loses (?:an?|his|her|its)|lose an aura|less (?:imposing|confident|nimble)|does not seem to be affected|regain focus)\b/i,
    # (a way of arriving the arrivals rule does not know, the start of an attack, a change of strength)
    /\b(?:bursts through|emerges|forms from|swoops|slams|advances|less powerful|regenerates?|with power|expression clears)\b/i
  ).freeze
  LOOT_KEYS = { 'battle-loot'         => 'Treasure: what a search or skinning gave, over its creature and not in the story',
                'battle-arrivals'     => 'Arrivals and departures: not in the story (the pictures show them)',
                'battle-hazard-lines' => 'Hazard lines: not in the story (while the hazards show here)',
                'battle-companion'    => 'Companions: their following and idling not in the story (weapon lines stay)',
                'battle-flavor'       => "Repeated lines: a creature's very same idle line only five times (while COMBAT is on ALL or YOU)" }.freeze
  LOOT_SEARCH = /\AYou search the (.+?)\.\z/
  LOOT_OPENS = /\AYou discard the .+? useless equipment\.\z/
  LOOT_SILVER = /\A(?:He|She|It|They) had ([\d,]+) (?:silvers?|coins?) on /
  LOOT_ITEM = /\A(?:(?:He|She|It|They) had|Interesting, (?:he|she|it|they) carried) (?:an? |some )?(.+?) on (?:him|her|it|them)[.!]\z/
  LOOT_SKIN = /\AYou skinned the (.+?), yielding (?:an? |some )?(.+?)\.\z/
  LOOT_BOOST = /\AYou have been awarded (?:\d+ activations? of )?(.+?)!  You may use the BOOST command/
  LOOT_NONE = /\A(?:He|She|It|They) (?:didn't carry any silver|had nothing (?:of interest|else of value))\.\z/
  LOOT_COINS = /\AYou gather the remaining ([\d,]+) coins?\.\z/
  LOOT_TOOK = /\AYou (?:put|pick up|slip|tuck|stow|place|carefully add) / # your hands on something: a find of yours, when it is one
  LOOT_GROUND = /room objs|You (?:also )?see / # (where a find still lies)
  # A <pushBold/>creature at the head of the line that comes in: "pads in, deadly
  # quiet", "rides a battle mastodon in, swaying", "marches into the area", "just arrived."
  LOOT_CAME = %r{\A<pushBold/>(?:[A-Z][a-z]* )?<a exist="(\d+)" noun="[^"]+">(?=[a-z])(?![^<]*'s?</a>)} # (not one with a name of its own, nor something of a creature's)
  LOOT_NAMED = /(?<![.!?] )(?<![.!?]  )\b[A-Z][a-z]{2,}/ # somebody's name in it: their familiar or companion, which BATTLE does not show
  LOOT_CAME_SAYS = /\A(?:An? |The |Another )?.+?(?: just arrived\.| arrives(?:[.,!]| \w+ing\b| on\b)| (?:\w+[ -]){0,9}?(?:in|into (?:the (?:area|room)|view))(?:[.,!]| (?:with|before|and|from|on|through|as|while)\b))/
  # (straight after its name, more ways to say it: "stalks in silently, her cold eyes", "wanders in chanting an orison!")
  LOOT_CAME_DOES = /\A(?!is\b|was\b|are\b|lies\b|sits\b|stands\b|stays\b|remains\b)\w+ in(?: \w+ly)?(?:[.,!]| \w+ing\b)/
  # One that comes in a line that opens with something else: "Mad, guttural chanting precedes the arrival of a ...",
  # "With halting, uneven steps, a ... lurches in, clawing", "... precedes her as she crawls in uncertainly, antennae twitching."
  # "... heralding the undulating bulk of a ...", "... as it twists and darts in, its movement erratic", "... as a ... arrives, her"
  LOOT_CAME_MID = %r{the arrival of <pushBold/>|herald(?:s|ing)? the [^<.]*<pushBold/>|coalesces into <pushBold/>|</a><popBold/> (?:arrives(?:[.,!]| )|emerges and\b)|</a><popBold/> (?:\w+ and )?\w+ (?:in|into (?:the (?:area|room)|view))(?: \w+ly)?(?:[.,!]| (?:with|before|and|from|on|through|as|while)\b)|\bmaterializ\w+ [^.]*\bshape of <pushBold/>}
  # ... and one that goes so: "Its tiny feet making no sound, a ... hurtles west.", "Rising up on her stick-like legs, a ... creeps silently northwest."
  LOOT_WENT_MID = %r{</a><popBold/> \w+(?: \w+ly)? (?:north|south|east|west|northeast|northwest|southeast|southwest|away|off|out of sight)(?:[.,!]| (?:on|with|and|through|as|while|into|toward|towards|at|in)\b)}
  # (what fades, rots or backs away has not left)
  LOOT_NOT_GONE = /\b(?:backs?|flickers?|blinks?|fades?|wanes?|turns?|looks?|shies|pulls?|breaks?|wastes?|melts?|rots?|decays?|withers?|crumbles?|burns?|flakes?|sloughs?|blows?|wears?|falls?|dies|drops?|slips?|passes|withdraws?|shakes?|brushes|fends?|fights?|wards?|casts?|throws?|tears?|rips?|cuts?|hacks?|bites?|takes?|sets?|goes|cools?|calms?|dozes|nods?|trails?|tapers?|peels?|chips?|boils?|ebbs?|dissipates?|drains?|seeps?|leaks?|washes|eats?|gnaws?|chews?) (?:\w+ )?(?:away|off)\b/
  # ... and one that goes: "glides north on rotting wings", "charges east, shaking the ground", "glides off."
  LOOT_WAY = 'north|south|east|west|northeast|northwest|southeast|southwest'
  LOOT_WENT_WAY = /\A(?:An? |The |Another )?.+? (?:just went (?:#{LOOT_WAY}|up|down|out)\.|\w+ (?:#{LOOT_WAY})(?:[.,!]| (?:on|with|and|through|as|while|into|toward|towards|at|in)\b))/
  LOOT_WENT_SAYS = /\A(?:An? |The |Another )?.+? \w+ (?:(?:off|away)(?:[.!]\z|, )|out of sight[.!])/
  # (up, down and out only straight after its name: "shambles down.", "drifts up on swirling eddies")
  LOOT_WENT_UP = /\A\w+ (?:up|down|out)(?:[.,!]| (?:on|with|and|through|as|while|into|toward|towards)\b)/
  # (standing up and lying down are not going up and down)
  LOOT_STAYS = /\b(?:stands?|gets?|jumps?|leaps?|sits?|rises?|looks?|wakes?|springs?|straightens?|rears?|falls?|lies|lays?|kneels?|crouch(?:es)?|settles?|calms?|slows?|goes|knocked|struck|bears?|stares?|glances?|peers?|gazes?|passes|passed|spreads?|lashes|cries|calls?|screams?|shouts?|lets?|blurts?|bursts?|breaks?|reach(?:es)?|holds?|stretch(?:es)?|lash(?:es)?|strikes?|thrusts?|sets?|hunkers?|bows?|drops?|slumps?|topples?|crashes|tumbles?|sinks?) (?:\w+ )?(?:up|down|out)\b/
  LOOT_PAL = /\b[Yy]our .+ followed\.\z|, following you\.\z/ # the one that follows you is yours
  LOOT_PALS = 6 # companions remembered
  LOOT_HELD_KEPT = 24 # things that were in your hands, remembered
  # What it does with your weapon; and what you would want to know: it will not follow, it is spoken to or hurt, you are dead.
  LOOT_PAL_ACTS = /concentrates intently|flickers for a moment|hands? (?:\w+ )?to you|refuses|appreciate|corpse|out of (?:the room|sight)|"|!\z/
  LOOT_ROOM = /<style|<component|<inv |You also see|Also here/ # (a room's own text, or a list of things)

  def self.loot_on?(key) = settings[key] == true

  # Whether there is anything to listen for.
  def self.loot_wanted?(l6) = part_shown?(l6, 'battle') && !simple? && LOOT_KEYS.keys.any? { |key| loot_on?(key) }

  def self.loot_tick(events)
    want = loot_wanted?(model && model[:l6])
    events << [:battle] if @loot_heard && loot_stale?
    loot_seen_save if @loot_seen_new && Time.now.to_f - @loot_seen_at.to_f >= LOOT_SEEN_EVERY
    loot_clears_apply if @loot_seen
    return if want == (@loot_heard == true)

    want ? loot_start(events) : loot_stop
  end

  def self.loot_start(events)
    @loot_heard = true
    @loot_sent = $_CLIENTBUFFER_&.last || :none # (only what is sent from now on is waited for)
    @loot_owed = []
    @loot_open = nil
    hook = proc do |text|
      loot_hear(text, events)
    rescue StandardError
      text # an error here must not cost a line of the game
    end
    DownstreamHook.add(LOOT_HEARS, hook, priority: story_hook_priority + 1, persist: false)
  rescue StandardError
    nil
  end

  def self.loot_stop
    3.times do # (there is no later turn: a file busy for a moment is tried again)
      break unless @loot_seen_new

      loot_seen_save
      sleep 0.02 if @loot_seen_new
    end
    @loot_heard = @loot_open = @loot_pal = @loot_seen = nil
    battle_lock.synchronize { @loots = nil }
    DownstreamHook.remove(LOOT_HEARS) rescue nil
  end

  # What the game sent, without the lines BATTLE shows for itself; nil when that is all of it.
  def self.loot_hear(text, events)
    return text unless text.is_a?(String)

    took = false
    kept = text.each_line.filter_map do |line|
      next line unless loot_line?(line, events)

      took = true
      # (the game's own data ahead of the words, your experience say, is not part of them)
      (lead = line[LOOT_LEAD]) ? "#{lead}#{line[/\r?\n\z/]}" : nil
    end
    return text unless took

    kept.empty? ? nil : kept.join
  end

  # Whether a line is BATTLE's own now.
  def self.loot_line?(line, events)
    if line.include?('<prompt ')
      loot_prompted
      return (@loot_open = nil)
    end

    body = line.sub(LOOT_LEAD, '')
    plain = body.gsub(/<[^>]+>/, '').strip
    loot_held(line, events) if loot_on?('battle-loot') # (a find in your pack's list counts, words or none)
    return false if plain.empty?

    ids = body.scan(/<a exist="(-?\d+)"/).flatten
    (loot_on?('battle-loot') && loot_find?(plain, ids, events)) || loot_came?(body, plain, ids) || loot_hazard?(body, plain) ||
      loot_pal?(body, plain, ids) || loot_same?(body, plain, ids)
  end

  # A line of a search or of skinning: what it gave is noted for its creature.
  def self.loot_find?(plain, ids, events)
    if (who = plain[LOOT_SEARCH, 1]) || plain.match?(LOOT_OPENS)
      @loot_open = { id: ids.first, name: who || (@loot_open && @loot_open[:name]) }
      return true
    end
    if (coins = plain[LOOT_COINS, 1])
      loot_got(events) { |one| one[:kind] == 'silver' && one[:text] == "#{coins} silver" }
      return true
    end
    return loot_got(events) { |one| ids.include?(one[:item]) } if plain.match?(LOOT_TOOK)

    if (skin = plain.match(LOOT_SKIN))
      loot_note(events, 'item', skin[2], id: ids.first, item: ids[1], who: skin[1])
    elsif (silver = plain[LOOT_SILVER, 1]) then loot_note(events, 'silver', "#{silver} silver", id: ids.first)
    elsif (item = plain[LOOT_ITEM, 1]) then loot_note(events, 'item', item, id: ids.first, item: ids.find { |id| id != ids.first })
    elsif @loot_open && (boost = plain[LOOT_BOOST, 1]) then loot_note(events, 'boost', boost, id: @loot_open[:id])
    else return plain.match?(LOOT_NONE)
    end
    true
  end

  # A find of yours named where your things are listed: you hold it now.
  def self.loot_held(line, events)
    return unless line.include?('<inv ') || line.match?(/\A\s+(?:an? |some )?<a exist=/)

    ids = line.scan(/<a exist="(-?\d+)"/).flatten
    loot_got(events) { |one| ids.include?(one[:item]) }
  end

  # The finds the block picks are in your hands: each says so, for its time again.
  # @return [Boolean] whether there was one
  def self.loot_got(events)
    found = false
    battle_lock.synchronize do
      @loots = (@loots || []).map do |one|
        next one if one[:got] || !yield(one)

        found = true
        one.merge(got: true, at: battle_now, text: one[:kind] == 'silver' ? "+#{one[:text]}" : "+1 #{one[:text]}").freeze
      end
    end
    events << [:battle] if found
    found
  end

  # A creature walking in or away. Not one that comes to somebody (a player's
  # name in the line), and not a line with you in it.
  def self.loot_came?(body, plain, ids)
    return false if !loot_on?('battle-arrivals') || plain.include?('"') # (what is said is never taken)
    return ids.uniq.size == 1 && loot_moves?(body, plain) && loot_theirs?(plain) if body.match?(LOOT_CAME)

    body = body.gsub(%r{</?d(?: [^>]*)?>}, '') # (a way to go is a link of its own)
    # (one creature and nothing else in the line, which is a sentence of its own)
    (body.match?(LOOT_CAME_MID) || (body.match?(LOOT_WENT_MID) && !plain.match?(LOOT_NOT_GONE))) && ids.uniq.size == 1 && !body.match?(/exist="-|<a exist="\d+" noun="[^"]+">[A-Z]/) && !body.match?(LOOT_ROOM) && plain.match?(/\A[A-Z]/) &&
      loot_theirs?(plain) && !plain.sub(/\A\w+/, '').match?(LOOT_NAMED)
  end

  def self.loot_moves?(body, plain)
    return true if plain.match?(LOOT_CAME_SAYS) || plain.match?(LOOT_WENT_WAY)

    does = body[%r{</a><popBold/>(.*)}m, 1].to_s.gsub(/<[^>]+>/, '').strip # (what comes after its name)
    does.match?(LOOT_CAME_DOES) || (plain.match?(LOOT_WENT_SAYS) && !plain.match?(LOOT_NOT_GONE)) || (does.match?(LOOT_WENT_UP) && !plain.match?(LOOT_STAYS))
  end

  def self.loot_theirs?(plain) = !plain.match?(/\byou(?:r|rs|rself)?\b/i) && !plain[1..].match?(LOOT_NAMED)

  # A hazard of the room, with no creature and nobody in the line.
  def self.loot_hazard?(body, plain)
    return false unless loot_on?('battle-hazard-lines') && settings['battle-hazards'] == true && !body.include?('<pushBold/>')

    mine = loot_mine_ids # (read at every such line, to know what passed through your hands)
    # (a sentence of its own; a player and the room's scenery have ids below zero)
    return false if body.match?(LOOT_ROOM) || body.include?('exist="-') || !plain.match?(/\A[A-Z].*[.!]\z/)

    body.scan(/<a exist="(\d+)" noun="([^"]+)">/).any? { |id, noun| loot_hazards.include?(noun.downcase) && !mine.include?(id) } && loot_theirs?(plain) && !plain.sub(/\A\w+/, '').match?(LOOT_NAMED)
  end

  # The ids of what you wear, hold, or held a moment ago: an orb you handed to a clerk is no hazard.
  def self.loot_mine_ids
    held = [GameObj.right_hand, GameObj.left_hand].compact.map { |o| o.id.to_s }.reject(&:empty?)
    @loot_held = ((@loot_held || []) | held).last(LOOT_HELD_KEPT)
    @loot_held | (GameObj.inv || []).map { |o| o.id.to_s }
  rescue StandardError
    @loot_held || []
  end

  # The nouns the hazards go by: the last word of each of their names.
  def self.loot_hazards = @loot_hazards ||= HAZARD_RX.source[/\((.*)\)/, 1].split('|').map { |name| name.split.last }.uniq.freeze

  # Your companion: the one the game says follows you. Its lines go, but for
  # what it does with your weapon.
  def self.loot_pal?(body, plain, ids)
    return false unless loot_on?('battle-companion')

    if plain.match?(LOOT_PAL) && body.include?('<pushBold/>')
      # (each of them, "Your spirit and your owl followed."; with a player in the line it is theirs to read)
      @loot_pal = ((@loot_pal || []) | ids.reject { |id| id.start_with?('-') }).last(LOOT_PALS)
      return !body.include?('exist="-')
    end
    pal = ids.uniq
    pal.size == 1 && (@loot_pal || []).include?(pal[0]) && !plain.match?(/\A\[|\byou(?:r|rs|rself)?\b/i) && !plain.match?(LOOT_PAL_ACTS) && !plain.match?(LOOT_DEATH) && !body.match?(LOOT_ROOM) && !loot_foe?(pal[0])
  end

  # Whether the id is one you can fight: what follows you to attack you is no companion.
  def self.loot_foe?(id)
    GameObj.targets.to_a.any? { |one| one.id.to_s == id }
  rescue StandardError
    false
  end

  # A line about one creature alone that has been shown LOOT_SAME times already.
  # Only while the combat filter is on ALL or YOU (it is that filter's cleaning, carried on), and
  # never a line of LOOT_SAME_NOT, nor one that comes between a command and the next prompt:
  # that may be the game's answer to it (a LOOK at the creature, a manoeuvre it refuses).
  def self.loot_same?(body, plain, ids)
    return false unless loot_on?('battle-flavor') && loot_combat_hidden? && body.match?(LOOT_CAME) && ids.uniq.size == 1 && loot_theirs?(plain) && !loot_moves?(body, plain)
    return false if loot_answer?
    return false unless loot_creature?(ids.first) # (a thing of yours can be in bold too)
    return false if plain.match?(LOOT_SAME_NOT) || LodeFilters.combat_death_line?(body)

    seen = (@loot_seen ||= loot_seen_read)
    return true if seen[plain].to_i > LOOT_SAME # (counted no further: nothing more to keep)

    seen.shift if seen.size >= LOOT_SEEN && !seen.key?(plain)
    @loot_seen_new = true
    (seen[plain] = seen[plain].to_i + 1) > LOOT_SAME
  end

  # Whether a command that went to the game, typed or a script's, still waits for its prompt.
  # Each has LOOT_ANSWER_SECS of its own, so one that gets none is owed no longer after them,
  # whatever is sent meanwhile. Commands for Lich or LODE are not waited for.
  def self.loot_answer?
    loot_sent_look
    loot_owed_now.any?
  end

  # When each command that still waits was sent, the oldest first.
  def self.loot_owed_now
    late = Time.now.to_f - LOOT_ANSWER_SECS
    @loot_owed = (@loot_owed || []).select { |at| at > late }
  end

  # One that goes to Lich (;go2) or LODE (*lode), not to the game.
  def self.loot_sent_here?(line) = line.to_s.match?(/\A(?:<c>)?(?:#{Regexp.escape($clean_lich_char || ';')}|\*)/)

  # Takes in the commands sent since the last look.
  def self.loot_sent_look
    sent = $_CLIENTBUFFER_
    last = sent&.last
    return if last.nil? || last.equal?(@loot_sent)

    at = @loot_sent == :none ? -1 : (@loot_sent && sent.rindex { |one| one.equal?(@loot_sent) }) # (:none: nothing had been sent when LODE began to listen)
    more = (at ? sent.to_a.drop(at + 1) : [last]).count { |one| !loot_sent_here?(one) }
    @loot_sent = last
    return unless more.positive?

    now = Time.now.to_f
    owed = loot_owed_now
    @loot_owed_from = now if owed.empty?
    @loot_owed = (owed + ([now] * [more, LOOT_OWED_MOST].min)).last(LOOT_OWED_MOST)
  rescue StandardError
    nil
  end

  # A prompt does not say what it answers: it is the oldest command's. When something has been
  # owed without a break for twice LOOT_ANSWER_SECS, one of them had no prompt: then it is the
  # newest's, and the one without runs out.
  def self.loot_prompted
    loot_sent_look
    owed = loot_owed_now
    stuck = Time.now.to_f - @loot_owed_from.to_f > 2 * LOOT_ANSWER_SECS
    @loot_owed = stuck ? owed[0...-1] : owed.drop(1)
  end

  def self.loot_combat_hidden?
    defined?(LodeFilters) && LodeFilters.hides_combat?(LodeFilters.combat_filter_mode) ? true : false
  rescue StandardError
    false
  end

  def self.loot_seen_path = File.join(DATA_DIR, 'lode', LOOT_SEEN_FILE)
  def self.loot_clear_path = File.join(File.dirname(loot_seen_path), LOOT_CLEAR_FILE)

  # The counts of earlier runs: a line left out once stays out, until it is cleared.
  # What is cleared from now on is taken out of this table too (loot_clears_apply).
  def self.loot_seen_read
    @loot_clear_at = Time.now.to_f
    @loot_clear_looked = nil
    table, taken, = loot_seen_raw || [{}, 0.0]
    late = loot_clears_read.select { |one| one['at'] > taken } # (told, and not out of the file yet)
    table.delete_if { |line, _| late.any? { |one| loot_cleared?(one, line) } }
    @loot_base = table # (what the file had: only what is counted over it is added at a write)
    @loot_base.dup
  end

  # The file as it is now: [the table, the time of the newest clear it has taken in, whether there is no file].
  # nil where there is a file and it cannot be read now: nothing is written over it then.
  def self.loot_seen_raw
    all = JSON.parse(File.read(loot_seen_path))
    return [{}, 0.0, false] unless all.is_a?(Hash)

    taken = all[LOOT_TAKEN]
    taken = File.mtime(loot_seen_path).to_f unless taken.is_a?(Numeric) # (a file of before there was such a time)
    [all.select { |line, n| line.is_a?(String) && n.is_a?(Integer) && !line.match?(LOOT_SAME_NOT) }.first(LOOT_SEEN).to_h, taken.to_f, false]
  rescue Errno::ENOENT
    [{}, 0.0, true]
  rescue JSON::ParserError
    [{}, 0.0, false] # (not a table: begun anew)
  rescue StandardError
    nil
  end

  # The table as the file has it now; nil where there is none to read.
  def self.loot_seen_disk = loot_seen_raw&.first

  # One LODE at a time reads and writes the shared files. Not had after a few tries: nil, and the next turn tries again.
  def self.loot_locked
    FileUtils.mkdir_p(File.dirname(loot_seen_path))
    File.open("#{loot_seen_path}.lock", File::RDWR | File::CREAT) do |lock|
      LOOT_CLEAR_TRIES.times do |n|
        if lock.flock(File::LOCK_EX | File::LOCK_NB)
          begin
            return yield
          ensure
            lock.flock(File::LOCK_UN)
          end
        end
        sleep(0.02 * (n + 1))
      end
    end
    nil
  rescue SystemCallError => e
    Lode.debug "repeated lines: nothing is saved (#{e.class}: #{loot_seen_path}.lock)" unless @loot_lock_said
    @loot_lock_said = true
    nil
  end

  # A whole file or none; a reader may hold the old one for an instant: tried again.
  def self.loot_write(path, text)
    part = "#{path}.#{Process.pid}.part"
    LOOT_CLEAR_TRIES.times do |n|
      File.write(part, text)
      File.rename(part, path)
      return true
    rescue SystemCallError
      sleep(0.02 * (n + 1))
    end
    File.delete(part) if File.exist?(part)
    false
  rescue StandardError
    false
  end

  # What was cleared, the newest last: [{ 'at' => seconds, 'all' => true | 'lines' => [...] | 'word' => '...' }].
  # strict: nil where there is a file and it cannot be read now (nothing is written over it then).
  def self.loot_clears_read(strict: false)
    all = JSON.parse(File.read(loot_clear_path))
    soon = Time.now.to_f + 60 # (a time that cannot be would stop every later clear)
    all.is_a?(Array) ? all.select { |one| one.is_a?(Hash) && one['at'].is_a?(Numeric) && one['at'].to_f.between?(0, soon) }.last(LOOT_CLEARS) : []
  rescue Errno::ENOENT, JSON::ParserError
    []
  rescue StandardError
    strict ? nil : []
  end

  # Whether a clearing takes the line: all of them, the lines picked, or every line that names the word.
  def self.loot_cleared?(one, line)
    return true if one['all'] == true
    return true if Array(one['lines']).include?(line)

    word = one['word'].to_s.strip
    word.size >= 3 && line.match?(/(?<![A-Za-z])#{Regexp.escape(word)}(?![A-Za-z])/i)
  end

  # Takes out of this LODE's table what any LODE cleared since it last looked. Each LODE writes
  # the whole table, so one that did not clear would put a cleared line back otherwise.
  # now: look whatever the time (before a write, after a clearing).
  # log: the clears, where they are read already.
  # @return [Integer] how many lines went
  def self.loot_clears_apply(now: false, log: nil)
    seen = @loot_seen or return 0
    at = Time.now.to_f
    return 0 if !now && at - @loot_clear_looked.to_f < LOOT_CLEAR_LOOK

    @loot_clear_looked = at
    fresh = (log || loot_clears_read).select { |one| one['at'] > @loot_clear_at.to_f }
    return 0 if fresh.empty?

    @loot_clear_at = fresh.map { |one| one['at'] }.max
    before = seen.size
    [seen, @loot_base].compact.each { |table| table.delete_if { |line, _| fresh.any? { |one| loot_cleared?(one, line) } } }
    before - seen.size
  end

  # Clears lines for every LODE on this computer: they show again and count from none.
  # what: { 'all' => true }, { 'lines' => [...] } or { 'word' => 'golem' }.
  # @return [Integer] how many lines went here
  def self.loot_seen_clear(what)
    @loot_seen ||= loot_seen_read
    loot_clears_apply(now: true)
    one = what.slice('all', 'lines', 'word')
    # Here first, so that what is said is what was done; then told to the others.
    before = @loot_seen.size
    [@loot_seen, @loot_base].compact.each { |table| table.delete_if { |line, _| loot_cleared?(one, line) } }
    gone = before - @loot_seen.size
    (@loot_clear_owed ||= []) << one # (kept until the others are told: the write that tells them takes it out of the file)
    @loot_clear_owed.shift while @loot_clear_owed.size > LOOT_CLEARS
    loot_seen_save
    @loot_clear_told = @loot_clear_owed.empty?
    gone
  rescue StandardError
    0
  end

  # Tells every LODE what this one cleared and has not told yet. Called with the lock held, so a
  # clear and the table without its lines are one step to every other LODE: each reads the clears
  # under the same lock before it writes. The time of a clear is the time it is told.
  # @return [Boolean] whether nothing is left to tell
  def self.loot_clears_tell
    owed = @loot_clear_owed
    return true if owed.nil? || owed.empty?

    log = loot_clears_read(strict: true) or return false
    at = [Time.now.to_f, @loot_clear_at.to_f + 0.001, log.last ? log.last['at'] + 0.001 : 0].max
    mine = owed.each_with_index.map { |one, i| one.merge('at' => at + (i * 0.001)) }
    return false unless loot_write(loot_clear_path, JSON.generate((log + mine).last(LOOT_CLEARS)))

    @loot_clear_at = mine.last['at'] # (done here already, when it was asked)
    owed.shift(mine.size)
    true
  end

  # The table for the review: [[line, times]], the most seen first.
  def self.loot_seen_rows
    @loot_seen ||= loot_seen_read
    loot_clears_apply(now: true)
    @loot_seen.sort_by { |line, n| [-n, line] }
  end

  def self.loot_seen_view
    rows = loot_seen_rows
    { rows: rows.first(LOOT_SEEN_SHOWN), total: rows.size, out: rows.count { |_, n| n > LOOT_SAME }, on: loot_on?('battle-flavor'), combat: loot_combat_hidden? }
  end

  # The review's buttons, and *lode repeated [clear all | clear <word>].
  def self.seen_event(what, arg = nil)
    d = @dialog if @dialog && @dialog[:kind] == 'repeated'
    case what
    when :open then return dialog_open('repeated')
    when :command then return seen_command(arg.to_s.strip)
    when :all then gone = loot_seen_clear('all' => true)
    when :pick then return (d[:line] = arg.is_a?(String) ? arg : nil if d)
    when :line
      # (the line as it was picked; its row may be another by now)
      line = d && (d[:line] || (d[:sel].is_a?(Integer) ? (loot_seen_rows[d[:sel]] || []).first : nil))
      return seen_said(d, 'Pick a line in the list first.', true) unless line

      gone = loot_seen_clear('lines' => [line])
    when :word
      word = arg.to_s.strip
      return seen_said(d, 'Type a name or a noun of three letters or more.', true) if word.size < 3

      gone = loot_seen_clear('word' => word)
    else return
    end
    d&.merge!(sel: nil, line: nil, tkey: d[:tkey].to_i + 1)
    said = gone == 1 ? '1 line cleared: it shows again and counts from none.' : "#{gone} lines cleared: they show again and count from none."
    said += ' Another LODE that is open could not be told now: it learns it when it next saves its counts.' if @loot_clear_told == false
    seen_said(d, said)
  end

  def self.seen_said(d, text, error = false)
    d ? d.merge!(note: text, error: error) : msg(text)
  end

  def self.seen_command(arg)
    return seen_event(:all) if arg.match?(/\Aclear\s+all\z/i)
    return seen_event(:word, Regexp.last_match(1)) if arg =~ /\Aclear\s+(\S.*)\z/i
    rows = loot_seen_rows
    return msg('No repeated lines are counted yet.') if rows.empty?

    unless arg.empty? # *lode repeated <name or noun>: the lines that name it, which reaches what the lists below leave out
      named = rows.select { |line, _| loot_cleared?({ 'word' => arg }, line) }
      return msg("No counted line names \"#{arg}\" (three letters or more). *lode repeated: the list; *lode repeated clear all, or clear <name or noun>.") if named.empty?

      msg("Repeated lines that name \"#{arg}\": #{named.size}.")
      named.first(LOOT_SEEN_SAID).each { |line, n| respond format('  %<n>4d%<out>s %<line>s', n: [n, LOOT_SAME + 1].min, out: n > LOOT_SAME ? '+ out' : '     ', line: line) }
      return msg(named.size > LOOT_SEEN_SAID ? "... and #{named.size - LOOT_SEEN_SAID} more. *lode repeated clear #{arg} shows all of them again." : "*lode repeated clear #{arg} shows them again.")
    end

    msg("Repeated lines: #{rows.size} counted, #{rows.count { |_, n| n > LOOT_SAME }} left out of the story now (more than #{LOOT_SAME} times).")
    rows.first(LOOT_SEEN_SAID).each { |line, n| respond format('  %<n>4d%<out>s %<line>s', n: [n, LOOT_SAME + 1].min, out: n > LOOT_SAME ? '+ out' : '     ', line: line) }
    if rows.size > LOOT_SEEN_SAID
      msg("... and #{rows.size - LOOT_SEEN_SAID} more. BATTLE's right-click menu, Repeated lines..., lists the #{LOOT_SEEN_SHOWN} most seen; *lode repeated <name or noun> lists those that name it.")
    end
    msg('*lode repeated clear all, or *lode repeated clear <name or noun>, shows them again.')
  end

  # Written from the part's own tick, not while a line of the game waits. Every character's LODE
  # shares the file: what this one counted since it last read it is added to what the file has
  # now, so two that learn different lines keep both, and a line cleared meanwhile stays cleared.
  # All of it is one step under the lock: the clears of the others are taken in, this LODE's own
  # are told, and the table is read, cleared of what it has not taken in yet, added to and written.
  # A file that is there and cannot be read is never written over, and without the clears nothing
  # is added either (it would put back what another LODE cleared): the next turn tries again.
  def self.loot_seen_save
    @loot_seen_new = false
    @loot_seen_at = Time.now.to_f
    done = loot_locked do
      log = loot_clears_read(strict: true) or next false
      loot_clears_apply(now: true, log: log)
      next false unless loot_clears_tell

      disk, taken, none = loot_seen_raw
      next false if disk.nil?

      log = loot_clears_read(strict: true) or next false # (with what was just told)
      late = log.select { |one| one['at'] > taken }
      disk.delete_if { |line, _| late.any? { |one| loot_cleared?(one, line) } }
      taken = [taken, *log.map { |one| one['at'] }].max
      mine = (@loot_seen || {}).dup
      base = none ? {} : (@loot_base || {}) # (no file: this LODE's table is all there is)
      mine.each do |line, n|
        more = n - base[line].to_i
        disk[line] = [disk[line].to_i + more, LOOT_SAME + 1].min if more.positive?
      end
      disk = disk.to_a.last(LOOT_SEEN).to_h
      next false unless loot_write(loot_seen_path, JSON.generate(disk.merge(LOOT_TAKEN => taken)))

      # (a line counted while this was written is not lost: it is over what the file has, for the next write)
      @loot_base = disk.dup
      (@loot_seen || {}).each { |line, n| (more = n - mine[line].to_i).positive? && (disk[line] = [disk[line].to_i + more, LOOT_SAME + 1].min) }
      @loot_seen_new = true unless disk == @loot_base
      @loot_seen = disk
      true
    end
    @loot_seen_new = true if !done || !(@loot_clear_owed || []).empty? # (the next turn writes it)
    nil
  rescue StandardError
    @loot_seen_new = true
    nil
  end

  # Whether the id is a creature's in the room, alive or dead.
  def self.loot_creature?(id)
    [GameObj.npcs, GameObj.dead].any? { |all| all.to_a.any? { |one| one.id.to_s == id } }
  rescue StandardError
    false
  end

  def self.loot_room = (XMLData.room_count rescue nil)

  # more: id, the creature's; item, the find's own; who, the creature's name.
  def self.loot_note(events, kind, text, more = {})
    battle_lock.synchronize do
      @loot_n = @loot_n.to_i + 1
      one = { n: @loot_n, kind: kind, text: text, who: more[:who] || (@loot_open && @loot_open[:name]), id: more[:id], item: more[:item], at: battle_now, room: loot_room }
      @loots = ([one.compact.freeze] + (@loots || [])).first(LOOT_MOST)
    end
    events << [:battle]
  end

  # Whether one of them has had its time, or was found in another room: the part is drawn again without it.
  def self.loot_stale?
    now = battle_now
    room = loot_room
    battle_lock.synchronize { (@loots || []).any? { |one| one[:at] + LOOT_MS <= now || one[:room] != room } }
  end

  # The ones still up, the newest first.
  def self.loot_now
    now = battle_now
    room = loot_room
    battle_lock.synchronize do
      (@loots ||= []).reject! { |one| one[:at] + LOOT_MS <= now || one[:room] != room }
      @loots.dup
    end
  end

  # One of each, for BATTLE's test: over the creature id, when there is one.
  def self.loot_test(id = nil)
    [{ n: 3, kind: 'boost', text: '15 minute Urchin Guide Access', who: 'cave troll', id: id },
     { n: 2, kind: 'item', text: '+1 green starstone', who: 'cave troll', id: id, got: true },
     { n: 1, kind: 'silver', text: '732 silver', who: 'cave troll', id: id }]
  end
end

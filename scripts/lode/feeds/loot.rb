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
  LOOT_KEYS = { 'battle-loot'         => 'Treasure: what a search or skinning gave, over its creature and not in the story',
                'battle-arrivals'     => 'Arrivals and departures: not in the story (the pictures show them)',
                'battle-hazard-lines' => 'Hazard lines: not in the story (while the hazards show here)',
                'battle-companion'    => 'Companions: their following and idling not in the story (weapon lines stay)',
                'battle-flavor'       => "Repeated lines: a creature's very same line only five times in the story" }.freeze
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
  # What it does with your weapon; and what you would want to know: it will not follow, it is spoken to or hurt, you are dead.
  LOOT_PAL_ACTS = /concentrates intently|flickers for a moment|hands? (?:\w+ )?to you|refuses|corpse|out of (?:the room|sight)|"|!\z/
  LOOT_ROOM = /<style|<component|<inv |You also see|Also here/ # (a room's own text, or a list of things)

  def self.loot_on?(key) = settings[key] == true

  # Whether there is anything to listen for.
  def self.loot_wanted?(l6) = part_shown?(l6, 'battle') && !simple? && LOOT_KEYS.keys.any? { |key| loot_on?(key) }

  def self.loot_tick(events)
    want = loot_wanted?(model && model[:l6])
    events << [:battle] if @loot_heard && loot_stale?
    loot_seen_save if @loot_seen_new && Time.now.to_f - @loot_seen_at.to_f >= LOOT_SEEN_EVERY
    return if want == (@loot_heard == true)

    want ? loot_start(events) : loot_stop
  end

  def self.loot_start(events)
    @loot_heard = true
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
    loot_seen_save if @loot_seen_new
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
    return (@loot_open = nil) if line.include?('<prompt ')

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
    return false unless loot_on?('battle-arrivals')
    return loot_moves?(body, plain) && loot_theirs?(plain) if body.match?(LOOT_CAME)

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
    # (a sentence of its own; a player and the room's scenery have ids below zero)
    return false if body.match?(LOOT_ROOM) || body.include?('exist="-') || !plain.match?(/\A[A-Z].*[.!]\z/)

    body.scan(/<a exist="\d+" noun="([^"]+)">/).flatten.any? { |noun| loot_hazards.include?(noun.downcase) } && loot_theirs?(plain) && !plain.sub(/\A\w+/, '').match?(LOOT_NAMED)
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
    pal.size == 1 && (@loot_pal || []).include?(pal[0]) && !plain.match?(/\A(?:You |\[)/) && !plain.match?(LOOT_PAL_ACTS) && !body.match?(LOOT_ROOM) && !loot_foe?(pal[0])
  end

  # Whether the id is one you can fight: what follows you to attack you is no companion.
  def self.loot_foe?(id)
    GameObj.targets.to_a.any? { |one| one.id.to_s == id }
  rescue StandardError
    false
  end

  # A line about one creature alone that has been shown LOOT_SAME times already.
  def self.loot_same?(body, plain, ids)
    return false unless loot_on?('battle-flavor') && body.match?(LOOT_CAME) && ids.uniq.size == 1 && loot_theirs?(plain) && !loot_moves?(body, plain)
    return false unless loot_creature?(ids.first) # (a thing of yours can be in bold too)

    seen = (@loot_seen ||= loot_seen_read)
    return true if seen[plain].to_i > LOOT_SAME # (counted no further: nothing more to keep)

    seen.shift if seen.size >= LOOT_SEEN && !seen.key?(plain)
    @loot_seen_new = true
    (seen[plain] = seen[plain].to_i + 1) > LOOT_SAME
  end

  def self.loot_seen_path = File.join(DATA_DIR, 'lode', LOOT_SEEN_FILE)

  # The counts of earlier runs: a line left out once stays out.
  def self.loot_seen_read
    all = JSON.parse(File.read(loot_seen_path))
    all.is_a?(Hash) ? all.select { |line, n| line.is_a?(String) && n.is_a?(Integer) }.first(LOOT_SEEN).to_h : {}
  rescue StandardError
    {}
  end

  # Written from the part's own tick, not while a line of the game waits.
  def self.loot_seen_save
    @loot_seen_new = false
    @loot_seen_at = Time.now.to_f
    FileUtils.mkdir_p(File.dirname(loot_seen_path))
    part = "#{loot_seen_path}.#{Process.pid}.part" # (each character's LODE writes its own, the last one stays)
    File.write(part, JSON.generate((@loot_seen || {}).dup))
    File.rename(part, loot_seen_path)
  rescue StandardError
    @loot_seen_new = true # (a line was counted meanwhile, say: the next turn writes it)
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

# What a search gave you, for BATTLE; and the creatures that walk in.

module Lode
  # --- BATTLE takes over two kinds of lines ------------------------------------
  # While BATTLE shows, each by a switch of its own that starts off:
  #   battle-loot      the lines of a search (You search the ..., what it had,
  #                    a boost it gave) leave the story; the silver, the items
  #                    and the boosts show over the creatures instead, for
  #                    LOOT_MS or until you are in another room.
  #   battle-arrivals  a creature walking in leaves the story: its picture
  #                    shows it.
  # A hook of its own, the last one before the story's: every other listener
  # (the last actions, the treasure at your feet, experience, the filter, other
  # scripts) has had the line by then. With neither switch on, or BATTLE
  # hidden, there is no hook at all.
  LOOT_HEARS = 'lode_loot'
  LOOT_LEAD = %r{\A.*</(?:dialogData|component|compDef)>} # what the game sent ahead of the words on their line: kept
  LOOT_MS = 10_000
  LOOT_MOST = 6 # lines shown, the newest first
  LOOT_KEYS = { 'battle-loot'     => 'What a search gave you over the creatures, not in the story',
                'battle-arrivals' => 'No arrival lines in the story (the pictures show them)' }.freeze
  LOOT_SEARCH = /\AYou search the (.+?)\.\z/
  LOOT_SILVER = /\A(?:He|She|It|They) had ([\d,]+) (?:silvers?|coins?) on /
  LOOT_ITEM = /\A(?:He|She|It|They) had (?:an? |some )?(.+?) on (?:him|her|it|them)!\z/
  LOOT_BOOST = /\AYou have been awarded (?:\d+ activations? of )?(.+?)!  You may use the BOOST command/
  LOOT_NONE = /\A(?:You discard the .+? useless equipment\.|(?:He|She|It|They) (?:didn't carry any silver|had nothing (?:of interest|else of value))\.|You gather the remaining [\d,]+ coins?\.)\z/
  # A <pushBold/>creature at the head of the line that comes in: "pads in, deadly
  # quiet", "rides a battle mastodon in, swaying", "marches into the area", "just arrived."
  LOOT_CAME = %r{\A<pushBold/>(?:[A-Z][a-z]* )?<a exist="\d+" noun="[^"]+">}
  LOOT_NAMED = /(?<![.!?] )(?<![.!?]  )\b[A-Z][a-z]{2,}/ # somebody's name in it: their familiar or companion, which BATTLE does not show
  LOOT_CAME_SAYS = /\A(?:An? |The |Another )?.+?(?: just arrived\.| (?:\w+[ -]){0,9}?(?:in|into the (?:area|room))(?:[.,!]| (?:with|before|and|from|on|through|as|while)\b))/

  def self.loot_on?(key) = settings[key] == true

  # Whether there is anything to listen for.
  def self.loot_wanted?(l6) = part_shown?(l6, 'battle') && !simple? && LOOT_KEYS.keys.any? { |key| loot_on?(key) }

  def self.loot_tick(events)
    want = loot_wanted?(model && model[:l6])
    events << [:battle] if @loot_heard && loot_stale?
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
    @loot_heard = @loot_open = nil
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

  # Whether a line is BATTLE's own now: one of a search, or a creature coming in.
  def self.loot_line?(line, events)
    return (@loot_open = nil) if line.include?('<prompt ')

    plain = line.gsub(/<[^>]+>/, '').strip
    return false if plain.empty?
    return loot_came?(line, plain) unless loot_on?('battle-loot')

    if (who = plain[LOOT_SEARCH, 1])
      @loot_open = who
      return true
    end
    return loot_came?(line, plain) unless @loot_open

    found = if (silver = plain[LOOT_SILVER, 1]) then ['silver', "#{silver} silver"]
            elsif (item = plain[LOOT_ITEM, 1]) then ['item', item]
            elsif (boost = plain[LOOT_BOOST, 1]) then ['boost', boost]
            end
    return plain.match?(LOOT_NONE) || loot_came?(line, plain) unless found

    loot_note(events, *found)
    true
  end

  def self.loot_came?(line, plain)
    loot_on?('battle-arrivals') && line.match?(LOOT_CAME) && plain.match?(LOOT_CAME_SAYS) && !plain.match?(/\byou\b/i) && !plain[1..].match?(LOOT_NAMED)
  end

  def self.loot_room = (XMLData.room_count rescue nil)

  def self.loot_note(events, kind, text)
    battle_lock.synchronize do
      @loot_n = @loot_n.to_i + 1
      @loots = ([{ n: @loot_n, kind: kind, text: text, who: @loot_open, at: battle_now, room: loot_room }.freeze] + (@loots || [])).first(LOOT_MOST)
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

  # One of each, for BATTLE's test.
  def self.loot_test
    [{ n: 3, kind: 'boost', text: '15 minute Urchin Guide Access', who: 'cave troll' },
     { n: 2, kind: 'item', text: 'green starstone', who: 'cave troll' },
     { n: 1, kind: 'silver', text: '732 silver', who: 'cave troll' }]
  end
end

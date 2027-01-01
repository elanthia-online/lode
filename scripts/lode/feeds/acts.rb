# What you just did, for BATTLE: each action that put you in roundtime, the
# newest first, under your doll. The game says it in the lines of the action
# itself, which end with its roundtime and a prompt. LODE listens to them
# while the list shows, changes none of them and sends nothing.
#
#   AS - warg - 118     an attack that rolled AS (UAF and SMR likewise), its target, all its damage
#   CS - warg - 64      a spell that rolled CS
#   Heal - Somebody     a wound cured, taken over or bandaged
#   Buff - Somebody     a spell of defense or offense cast at a player, or at you
#   (hourglass) 3s      anything else with roundtime; the blue one for cast roundtime, and both where it gave both
module Lode
  ACTS_HEARS = 'lode_actions'
  ACTS_FIRST = 100 # its place among Lich's hooks: ahead of the filter, which hides the fight
  ACTS_MOST = 5 # the most that are kept, and shown
  ACTS_BLOCK = 400 # lines: what the game sends between two prompts is shorter
  ACT_LINES = { '0' => 'None', '1' => 'The last one', '2' => 'The last 2', '3' => 'The last 3', '4' => 'The last 4', '5' => 'The last 5' }.freeze
  #   AS: +512 vs DS: +341 with AvD: +35 + d100 roll: +60 = +266
  #   CS: +562 - TD: +373 + CvA: +20 + d100: +51 == +260
  #   UAF: 542 vs UDF: 479 = 1.131 * MM: 119 + d100: 2 = 136
  # [SMR result: 259 (Open d100: 117)]
  ACTS_ROLL = /\A(?:(AS|CS|UAF): [+-]?\d|\[(SMR) result: \d)/
  #   ... and hit for 28 points of damage!        ... 15 points of damage!
  ACTS_DAMAGE = /\A\.\.\. (?:and hits? for )?(\d+) points? of damage!/
  # Roundtime: 5 sec.   then, with haste:   Roundtime changed to 3 seconds.
  ACTS_HARD = /\ARoundtime(?:: (\d+) sec| changed to (\d+) second)/
  ACTS_CAST = /\ACast Roundtime (\d+) Seconds?\./
  # A creature is bold and has a number of its own; a player's number is below zero.
  ACTS_FOE = %r{<pushBold/>(?:[A-Za-z]+ )?<a exist="(\d+)" noun="([^"]+)">}
  ACTS_PLAYER = /<a exist="-\d+" noun="([A-Z][a-z]+)">/
  ACTS_SPELL = %r{<spell(?: exist='spell')?>([^<]*)</spell>} # the spell you have ready, and None once it is cast
  ACTS_ROOM = %r{<component\b.*?(?:</component>|\z)} # the room's own lists name every creature: not part of what you did
  ACTS_TAG = /<[^>]+>/
  ACTS_LEAD = %r{\A(?:\s+|<(?!pushBold)[^>]*/>)+} # (your posture's icons come ahead of the line that knocked you down)
  ACTS_AT_YOU = /\byou[!.,]?(?:\s|\z)/ # a creature's line that is about you: its attack, not yours
  # Yours: "Your chest feels better." (CURE), "You begin to do your best to bandage your wound." (TEND),
  # and for another: "... to bandage Somebody's wounded chest."
  ACTS_HEAL = /\A(?:Your [a-z ]+ feels? better\.|You feel a lot better\.|You begin to do your best to bandage (?:your wound|([A-Z][a-z]+)'s wounded))/
  # A wound taken over, or blood given, has no roundtime and is yours all the same:
  # "Somebody's abdomen scar gradually fades, forming on your abdomen instead."
  ACTS_TAKEN = /\A(?:([A-Z][a-z]+)'s [a-z ]+ gradually fades?, forming on your |You infuse ([A-Z][a-z]+) with your own strength)/
  ACTS_BUFF = /defen|offens/ # a spell's type in Lich's list
  ACTS_ROLLS = %w[as cs uaf smr].freeze
  ACTS_NAMES = { 'as' => 'AS', 'cs' => 'CS', 'uaf' => 'UAF', 'smr' => 'SMR', 'heal' => 'Heal', 'buff' => 'Buff', 'hard' => 'Roundtime', 'cast' => 'Cast roundtime' }.freeze

  # How many of them show under the doll (battle-doll-actions).
  def self.acts_lines = ACT_LINES.key?(settings['battle-doll-actions'].to_s) ? settings['battle-doll-actions'].to_i : DEFAULT_SETTINGS['battle-doll-actions'].to_i

  # Whether anything shows them: BATTLE with your doll, and at least one line asked for.
  def self.acts_wanted?(l6)
    part_shown?(l6, 'battle') && BATTLE_DOLL_SIDES.key?(settings['battle-doll']) && settings['battle-doll'] != 'off' && acts_lines.positive? && !simple?
  end

  def self.acts_tick(events)
    want = acts_wanted?(model && model[:l6])
    return if want == (@acts_heard == true)

    want ? acts_start(events) : acts_stop
  end

  # Only listens: every line goes on as it came, whatever happens in here.
  def self.acts_start(events)
    @acts_heard = true
    @act = nil
    hook = proc do |text|
      acts_hear(text, events) rescue nil # an error here must not cost a line of the game
      text
    end
    DownstreamHook.add(ACTS_HEARS, hook, priority: ACTS_FIRST, persist: false)
  rescue StandardError
    nil
  end

  # What was done is old by the time it is wanted again.
  def self.acts_stop
    @acts_heard = nil
    battle_lock.synchronize { @acts = nil }
    @act = @act_ready = nil
    DownstreamHook.remove(ACTS_HEARS) rescue nil
  end

  # The game's lines, as they come: what is between two prompts is one block,
  # and a block that gave you roundtime is one action.
  def self.acts_hear(text, events)
    text.to_s.each_line do |line|
      if line.include?('<prompt ')
        done = acts_done(@act)
        @act = nil
        next unless done

        battle_lock.synchronize do
          @acts_n = @acts_n.to_i + 1
          was = @acts || []
          # (wounds taken over one after another are one line, not five)
          was = was.drop(1) if done[:secs].nil? && was.first && was.first.slice(:kind, :who, :secs) == done.slice(:kind, :who, :secs)
          @acts = ([done.merge(n: @acts_n).freeze] + was).first(ACTS_MOST)
        end
        events << [:battle]
      else
        acts_line(line)
      end
    end
  end

  # One line of a block: what it says of the action.
  def self.acts_line(line)
    act = (@act ||= { lines: 0, spell: @act_ready, dmg: 0, foes: [] })
    return @act = nil if (act[:lines] += 1) > ACTS_BLOCK

    if (spell = line[ACTS_SPELL, 1])
      @act_ready = spell == 'None' ? nil : spell
      act[:spell] = spell unless spell == 'None'
    end
    raw = line.gsub(ACTS_ROOM, '').gsub(ACTS_SPELL, '')
    plain = raw.gsub(ACTS_TAG, '').strip
    return if plain.empty?

    # Whose turn the next roll is: yours after a line that starts with you, a creature's after one that starts with it.
    if plain.start_with?('You ', 'Your ') then act[:theirs] = false
    elsif !act[:roll] && raw.sub(ACTS_LEAD, '').start_with?('<pushBold/>') && plain.match?(ACTS_AT_YOU) then act[:theirs] = true
    end
    if plain.start_with?('You ') && !act[:you]
      act[:you] = plain
      act[:who] = raw[ACTS_PLAYER, 1]
    end
    if (m = plain.match(ACTS_HARD)) then act[:hard] = (m[1] || m[2]).to_i
    elsif (m = plain.match(ACTS_CAST)) then act[:cast] = m[1].to_i
    elsif (m = plain.match(ACTS_HEAL)) then act[:heal] = m[1] || act[:who] || true
    elsif (m = plain.match(ACTS_TAKEN)) then act[:heal] = act[:free] = m[1] || m[2]
    end
    return if act[:theirs]

    flared = act[:flared]
    act[:flared] = plain.start_with?('**')
    if (m = plain.match(ACTS_ROLL))
      # A weapon's flare rolls for itself ahead of the swing's own roll; with the blow parried, or the flare the death of it, it is the only one.
      roll = flared && m[2] ? 'flare' : (m[1] || m[2]).downcase
      act[:roll] = roll if act[:roll].nil? || (%w[smr flare].include?(act[:roll]) && m[1])
    elsif (m = plain.match(ACTS_DAMAGE)) then act[:dmg] += m[1].to_i if act[:roll]
    elsif plain.start_with?('Warding failed') then act[:warded] = false
    end
    raw.scan(ACTS_FOE) { |id, noun| act[:foes] << [id, noun] unless act[:foes].any? { |was, _| was == id } } if act[:you] || act[:roll]
  end

  # The action a block was: nil for one that gave no roundtime.
  # @return [Hash, nil] kind, who, text, secs, tip
  def self.acts_done(act)
    return nil unless act && (act[:hard] || act[:cast] || act[:free])

    secs = act[:hard] || act[:cast]
    # Both at once (a belt that sets off three items: "Cast Roundtime 3 Seconds." thrice, which count once, and
    # "Roundtime changed to 1 second."): the roundtime is secs, the cast roundtime beside it.
    both = act[:hard] && act[:cast] ? { cast: act[:cast] } : {}
    base = { secs: secs, tip: act[:you], soft: act[:hard].nil? && !act[:cast].nil? }.merge(both)
    if act[:roll] && secs
      kind = act[:roll] == 'flare' ? 'as' : act[:roll]
      noun = act[:foes].first&.last
      more = act[:foes].size - 1
      who = noun && more.positive? ? "#{noun} +#{more}" : noun
      text = if act[:dmg].positive? then act[:dmg].to_s
             elsif kind == 'cs' then act[:warded] == false ? 'hit' : 'warded'
             elsif kind == 'smr' then nil
             else 'miss'
             end
      return base.merge(kind: kind, who: who, text: text)
    end
    return base.merge(kind: 'heal', who: act[:heal] == true ? 'you' : act[:heal]) if act[:heal]
    return base.merge(kind: 'buff', who: act[:who] || 'you') if act[:cast] && acts_spell_type(act[:spell]).to_s.match?(ACTS_BUFF)

    base.merge(kind: act[:hard] ? 'hard' : 'cast', text: "#{secs}s")
  end

  # A spell's type as Lich's list has it ("defense", "attack", "utility"), looked up once a name.
  def self.acts_spell_type(name)
    return nil if name.to_s.empty?

    @acts_types ||= {}
    return @acts_types[name] if @acts_types.key?(name)

    @acts_types[name] = (Spell[name]&.type rescue nil)
  end

  # For the page: the newest first, as many as are asked for.
  def self.acts_now
    battle_lock.synchronize { (@acts || []).first(acts_lines) }
  end

  # What BATTLE's test shows there: one of each.
  def self.acts_test
    [{ n: 5, kind: 'as', who: 'warg', text: '118', secs: 5, tip: 'You swing a mace at a giant warg!' },
     { n: 4, kind: 'cs', who: 'berserker', text: '64', secs: 3, tip: 'You gesture at a gigas berserker.' },
     { n: 3, kind: 'heal', who: 'Somebody', secs: 3, tip: 'You begin to do your best to bandage a wound.' },
     { n: 2, kind: 'buff', who: 'you', secs: 3, tip: 'You gesture.' },
     { n: 1, kind: 'hard', text: '3s', secs: 3, tip: 'You search the warg.' }].first(acts_lines)
  end
end

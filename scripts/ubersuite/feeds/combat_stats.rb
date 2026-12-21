# AS, CS, DS and TD, read from the game.

# --- AS / CS / DS / TD ---------------------------------------------------------
# The character's attack, casting and defense strengths and target defense as
# the game itself works them out, from two free sources and one cheap one:
#   - every swing, attack on you, warding spell and spell at you prints the
#     real numbers ("AS: +815 vs DS: +536 ...", "CS: +562 - TD: +373 ..."),
#     read as they go by;
#   - COMBAT OFFENSE / COMBAT DEFENSE typed by hand or by another script,
#     read as they go by;
#   - COMBAT OFFENSE / COMBAT DEFENSE asked quietly (no roundtime), kept
#     per stance: AS and DS shift with stance, so a reading taken standing
#     defensive says nothing about swinging offensive. A stance's reading
#     is asked for when it has none, or when something it depends on
#     (effects, hands, worn gear, encumbrance, level) changed since; only
#     once that and the stance have held still SETTLE seconds, and never
#     more often than MIN_GAP.
module UberSuiteCombatStats
  HOOK = 'ubersuite_webui_combat_stats'.freeze
  SETTLE = 1.5     # seconds of no change before asking
  MIN_GAP = 10.0   # seconds between readings
  MAX_GAP = 120.0  # the longest wait after readings that failed
  MANUAL_GAP = 2.0 # REFRESH clicked twice in a row asks once
  OFFENSE_START = /your offensive stats are as follows/.freeze
  DEFENSE_START = /your defensive stats are as follows/.freeze
  MAX_LINES = 80   # a reply seen in passing longer than this is not one
  TD_ORDER = %w[Generic Elemental Spiritual Mental Ele/Spr Men/Spr Men/Ele].freeze
  # XMLData.stance_value is the stance's share of the defense, 0 offensive ..
  # 100 defensive; the rest goes to offense. CS and TD do not follow it.
  STANCE_STEPS = 20
  STANCE_NAMES = %w[Offensive Advance Forward Neutral Guarded Defensive].freeze

  # Combat lines. A roll line belongs to the last attack announced within
  # ANNOUNCE_LINES lines: yours ("You swing...", "You gesture at...") or one
  # at you ("... tries to strangle you", "... swings ... at you!").
  ANNOUNCE_LINES = 8
  ROLLS_KEPT = 20 # Average is of the last this many rolls of a kind, per stance
  OUT_RE = /\AYou\s(?:swing|thrust|slash|punch|kick|jab|grapple|fire|hurl|throw|gesture|channel|attack|feint|bash|
                    charge|lunge|cleave|smite|strike|launch|lash|shoot|toss|pound|stab|slice|rake|claw|bite|
                    tackle|spin|leap|snap|aim|loose)\b/x.freeze
  IN_RE = /\b(?:swings?|thrusts?|slash(?:es)?|claws?|bites?|strikes?|lunges?|hurls?|fires?|gestures|channels|tries|
              attempts|leaps|charges|pounds|stabs|lash(?:es)?|kicks?|punch(?:es)?|rakes?|hurtles|snaps|swipes?|
              pounces?|butts?|stomps?|gores?|stings?|spits?|shoots?|flings?)\b.*\byou\b/x.freeze
  # Any line ending "at you!" or "toward you!" is an attack at you, whatever the verb.
  AT_YOU_RE = /\b(?:at|toward|towards) you[!.]?\z/.freeze
  IN_BOLT_RE = /\b(?:gestures|channels|points)\b/.freeze
  IN_RANGED_RE = /\b(?:fires|hurls|shoots|flings|spits|throws)\b/.freeze
  SPELL_RE = /\AYou\s(?:gesture|channel)\b/.freeze
  # The same words without "you": somebody else attacking somebody else.
  OTHER_RE = Regexp.new(IN_RE.source.sub(%q(.*\byou\b), %q()), IN_RE.options)
  AS_RE = /\AAS: ([+-]?\d+) vs DS: ([+-]?\d+)/.freeze
  CS_RE = /\ACS: ([+-]?\d+) - TD: ([+-]?\d+)/.freeze
  UAF_RE = /\AUAF: ([+-]?\d+) vs UDF: ([+-]?\d+)/.freeze

  @lock = Mutex.new

  class << self
    def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    # Everything back to "never read", as at the start of a run.
    def reset!
      @lock.synchronize do
        @readings = {} # stance value => { offense:, defense:, at:, inputs: }
        @last_key = nil
        @inputs = nil
        @changed_at = 0.0
        @stance = nil
        @stance_at = 0.0
        @reading = false
        @failures = 0
        @error = nil
        @next_ok = 0.0
        @passive = nil
        @seen = {} # kind (:pas, :pds, :cs...) => the last roll, { value:, vs:, stance:, at: }
        @rolls = {} # kind => { stance => [[value, vs, at], ...] }, the last ROLLS_KEPT
        @dir = nil
        @dir_left = 0
      end
    end

    def started? = @started ? true : false

    def start
      reset!
      DownstreamHook.remove(HOOK) rescue nil
      DownstreamHook.add(HOOK, proc do |server_string|
        begin
          observe(server_string)
        rescue StandardError
          nil # an observer error must never get the hook removed
        end
        server_string
      end, persist: false)
      @started = true
    end

    def stop
      DownstreamHook.remove(HOOK) rescue nil
      @started = false
    end

    def stance_value = (XMLData.stance_value.to_i rescue nil)

    # Whether this stance has no reading, or one taken before a change.
    def stale?(stance, inputs)
      r = @readings[stance]
      r.nil? || r[:inputs] != inputs
    end

    # Called about four times a second with what the numbers depend on
    # (everything but the stance) and the stance. Starts a reading (on a
    # thread of its own) when this stance's is missing or stale, both have
    # held still SETTLE, and MIN_GAP (or the wait after a failure) has passed.
    # @return [Boolean] whether a reading started
    def tick(inputs, stance = stance_value, at: now)
      go = false
      @lock.synchronize do
        if inputs != @inputs
          @inputs = inputs
          @changed_at = at
        end
        if stance != @stance
          @stance = stance
          @stance_at = at
        end
        if !@reading && stale?(stance, inputs) && at - @changed_at >= SETTLE && at - @stance_at >= SETTLE && at >= @next_ok
          @reading = true
          go = true
        end
      end
      start_read if go
      go
    end

    # REFRESH: read now, unless reading or just read.
    def request!(at: now)
      @lock.synchronize do
        last = @readings[stance_value]
        return false if @reading || (last && at - last[:at] < MANUAL_GAP)

        @reading = true
      end
      start_read
      true
    end

    # Must be called from the script's own thread (or one it started):
    # Lich::Util.issue_command needs Script.current.
    def start_read
      Thread.new { read_now }
    end

    def read_now
      before = stance_value
      inputs = @inputs
      off = ask('combat offense', OFFENSE_START)
      dfn = ask('combat defense', DEFENSE_START)
      if stance_value == before
        store(off && parse_offense(off), dfn && parse_defense(dfn), asked: true, stance: before, inputs: inputs)
      else
        # The stance moved while asking: the reply may be for either. Ask
        # again once it holds still.
        @lock.synchronize { @next_ok = now + SETTLE }
      end
    rescue StandardError => e
      failed!(e.message)
    ensure
      @lock.synchronize { @reading = false }
    end

    def ask(command, start)
      lines = Lich::Util.issue_command(command, start, /<prompt/, include_end: false, timeout: 5, silent: true,
                                                                  usexml: false, quiet: true)
      lines.nil? || lines.empty? ? nil : lines
    end

    # Keeps what came back for that stance (one half alone, when only that
    # was seen).
    def store(offense, defense, asked: false, stance: stance_value, inputs: @inputs, at: now)
      if offense.nil? && defense.nil?
        failed!('the game did not answer', at: at) if asked
        return false
      end

      @lock.synchronize do
        r = (@readings[stance] ||= {})
        r[:offense] = offense if offense
        r[:defense] = defense if defense
        r[:at] = at
        r[:inputs] = inputs
        @last_key = stance
        @error = nil
        if asked
          @failures = 0
          @next_ok = at + MIN_GAP
        end
      end
      true
    end

    # Waits longer after each failure in a row, and tries again then.
    def failed!(message, at: now)
      @lock.synchronize do
        @failures += 1
        @next_ok = at + [MIN_GAP * (2**@failures), MAX_GAP].min
        @error = message.to_s
      end
    end

    # Every server string: combat roll lines, and a COMBAT reply typed by
    # hand or by another script (not this module's own, read already).
    def observe(server_string, at: now)
      server_string.to_s.split("\n").each do |raw|
        text = clean(raw)
        combat_line(text, at) unless text.empty?
        passive_line(raw, text) unless @reading
      end
    end

    def combat_line(text, at)
      if text.match?(OUT_RE)
        @dir = :out
        @dir_left = ANNOUNCE_LINES
        @spell = text.match?(SPELL_RE)
        @flare = false
        return
      end
      if !text.start_with?('You') && (text.match?(IN_RE) || text.match?(AT_YOU_RE))
        @dir = :in
        @dir_left = ANNOUNCE_LINES
        @spell = true
        @flare = false
        # Which DS its AS line meets: bolt for a spell, ranged for a missile.
        @in_kind = if text.match?(IN_BOLT_RE) then :bds
                   elsif text.match?(IN_RANGED_RE) then :rds
                   else :pds
                   end
        return
      end
      # A flare's own roll ("** ...your spell reforms into a hex **") is not
      # the spell you cast.
      @flare = true if text.start_with?('**')
      # (A line that mentions you is yours or about you: your flares, auras.)
      if !text.match?(/\byou(?:r|rs|rself)?\b/i) && text.match?(OTHER_RE)
        @dir = nil # their roll line is not yours
        return
      end
      return @dir = nil if (@dir_left -= 1).negative?
      return unless @dir && (text.start_with?('AS:', 'CS:', 'UAF:'))

      if (m = text.match(AS_RE))
        # A bolt spell's AS follows your gesture or channel; any other is physical.
        @dir == :out ? seen(@spell ? :bas : :pas, m[1], m[2], at) : seen(@in_kind || :pds, m[2], m[1], at)
      elsif (m = text.match(CS_RE))
        return unless @spell && !@flare

        @dir == :out ? seen(:cs, m[1], m[2], at) : seen(:td, m[2], m[1], at)
      elsif (m = text.match(UAF_RE))
        @dir == :out ? seen(:uaf, m[1], m[2], at) : seen(:udf, m[2], m[1], at)
      end
    end

    # The last roll of a kind, and the last ROLLS_KEPT of it per stance.
    def seen(kind, value, vs, at)
      st = stance_value
      @lock.synchronize do
        @seen[kind] = { value: value.to_i, vs: vs.to_i, stance: st, at: at }
        list = ((@rolls[kind] ||= {})[st] ||= [])
        list << [value.to_i, vs.to_i, at]
        list.shift while list.size > ROLLS_KEPT
      end
    end

    def passive_line(raw, text)
      if @passive.nil?
        if text.match?(OFFENSE_START) then @passive = { kind: :offense, lines: [text] }
        elsif text.match?(DEFENSE_START) then @passive = { kind: :defense, lines: [text] }
        end
        return
      end
      if raw.include?('<prompt')
        got = @passive
        @passive = nil
        got[:kind] == :offense ? store(parse_offense(got[:lines]), nil) : store(nil, parse_defense(got[:lines]))
        return
      end
      @passive[:lines] << text unless text.empty?
      @passive = nil if @passive[:lines].size > MAX_LINES
    end

    def clean(raw)
      raw.to_s.gsub(/<[^>]*>/, '').gsub('&gt;', '>').gsub('&lt;', '<').gsub('&amp;', '&').strip
    end

    # COMBAT OFFENSE: [name, value] lines for AS and CS, and any "Long Name
    # (ABBR): value" line (UAF and the like) under other.
    # @return [Hash, nil] { as: [...], cs: [...], other: [[abbr, value, long name]] }
    def parse_offense(lines)
      out = { as: [], cs: [], other: [] }
      sec = :as
      Array(lines).each do |raw|
        t = clean(raw)
        next if t.empty? || t.match?(OFFENSE_START)

        if t.start_with?('Attack Strength (AS)') then sec = :as
        elsif t.start_with?('Casting Strength (CS)') then sec = :cs
        elsif (m = t.match(/\A(.+?) \(([A-Za-z]+)\):\s*(.+)\z/))
          out[:other] << [m[2], m[3].strip, m[1].strip]
        elsif (m = t.match(%r{\A(.+?):\s*(-?\d[\d,]*(?:\s*/\s*-?\d[\d,]*)?)\z}))
          out[sec] << [m[1].strip, m[2].gsub(%r{\s*/\s*}, ' / ')]
        end
      end
      out.values.all?(&:empty?) ? nil : out
    end

    # COMBAT DEFENSE: DS by kind of attack (its total and avoidance, and the
    # evade/block/parry parts), effective TD by kind of spell, and any "Long
    # Name (ABBR): value" line (UDF, SMR) under other.
    def parse_defense(lines)
      out = { ds: [], td: [], other: [] }
      group = nil
      Array(lines).each do |raw|
        t = clean(raw)
        next if t.empty? || t.start_with?('Note:') || t.match?(DEFENSE_START)

        if (m = t.match(/\A(Melee|Spell|Ranged):\z/))
          group = { name: m[1], parts: [] }
          out[:ds] << group
        elsif (m = t.match(%r{\A([\w/]+) = TD: ([+-]?\d+) - CvA: ([+-]?\d+) == (-?\d+)\z}))
          group = nil
          out[:td] << { name: m[1], value: m[4].to_i, td: m[2], cva: m[3] }
        elsif group && (m = t.match(/\A(Evade|Block|Parry|Total): (-?\d+) DS, (-?\d+)% avoidance\z/))
          if m[1] == 'Total'
            group[:total] = m[2].to_i
            group[:avoid] = m[3].to_i
          else
            group[:parts] << [m[1], m[2].to_i, m[3].to_i]
          end
        elsif t.match?(/\A(?:Evade, Block, Parry|Target Defense \(TD\))/)
          group = nil
        elsif (m = t.match(/\A(.+?) \(([A-Za-z]+)\):\s*(.+)\z/))
          group = nil
          out[:other] << [m[2], m[3].strip, m[1].strip]
        end
      end
      out[:ds].select! { |g| g[:total] }
      out.values.all?(&:empty?) ? nil : out
    end

    def stance_name(value)
      return nil if value.nil?

      STANCE_NAMES[(value.to_i.clamp(0, 100) / STANCE_STEPS.to_f).round.clamp(0, STANCE_NAMES.size - 1)]
    end

    # "Offensive: AS 100% / DS 0%" for a stance value (0 offensive .. 100 defensive).
    def stance_line(value)
      return nil if value.nil?

      ds = value.to_i.clamp(0, 100)
      "#{stance_name(ds)}: AS #{100 - ds}% / DS #{ds}%"
    end

    # An attack line's tip. "593 / 207" is main hand, then off hand (two
    # weapon combat training raises the second).
    def as_tip(name, value)
      main, off = value.to_s.split(' / ')
      off ? "#{name} AS: #{main} main hand, #{off} off hand" : "#{name} AS: #{main}"
    end

    # "now", "3m", "2h": how long ago.
    def ago(then_at, at = now)
      return nil unless then_at

      secs = (at - then_at).to_i
      if secs < 60 then 'now'
      elsif secs < 3600 then "#{secs / 60}m"
      else "#{secs / 3600}h"
      end
    end

    # Short names (the timers' shorthand) and long ones, for the circles and
    # spell kinds COMBAT OFFENSE / DEFENSE name.
    CIRCLE_SHORT = { 'Minor Spiritual' => 'MnS', 'Major Spiritual' => 'MjS', 'Minor Elemental' => 'MnE',
                     'Major Elemental' => 'MjE', 'Minor Mental' => 'MnM', 'Major Mental' => 'MjM',
                     'Cleric' => 'Clr', 'Empath' => 'Emp', 'Ranger' => 'Rng', 'Paladin' => 'Pal',
                     'Wizard' => 'Wiz', 'Sorcerer' => 'Sor', 'Bard' => 'Brd', 'Savant' => 'Sav', 'Monk' => 'Mnk' }.freeze
    TD_NAMES = { 'Generic' => ['gTD', 'Generic TD'], 'Elemental' => ['elemTD', 'Elemental TD'],
                 'Spiritual' => ['spirTD', 'Spiritual TD'], 'Mental' => ['mentTD', 'Mental TD'],
                 'Ele/Spr' => ['sorcTD', 'Sorcerous TD'], 'Men/Spr' => ['msTD', 'Mental/Spiritual TD'],
                 'Men/Ele' => ['meTD', 'Mental/Elemental TD'] }.freeze
    DS_NAMES = { 'Melee' => ['pDS', 'Melee DS', :pds], 'Ranged' => ['rDS', 'Ranged DS', :rds],
                 'Spell' => ['bDS', 'Bolt DS', :bds] }.freeze
    # [whose, rolls of this kind (plural), your number, theirs]
    SEEN_TIPS = { pas: %w[your attacks AS DS], bas: ['your', 'bolt spells', 'AS', 'DS'],
                  cs: ['your', 'warding spells', 'CS', 'TD'], pds: ['the', 'attacks at you', 'DS', 'AS'],
                  rds: ['the', 'missiles at you', 'DS', 'AS'], bds: ['the', 'bolts at you', 'DS', 'AS'],
                  td: ['the', 'spells at you', 'TD', 'CS'], uaf: ['your', 'unarmed attacks', 'UAF', 'UDF'],
                  udf: ['the', 'unarmed attacks at you', 'UDF', 'UAF'] }.freeze

    # The average of the last ROLLS_KEPT rolls of a kind in the stance held
    # now; with none in this stance, those of the stance last rolled in
    # (its tip names it). [value, tip] or [nil, nil].
    def average(by_stance, kind, stance, last, at)
      return [nil, nil] if by_stance.nil? || by_stance.empty? || last.nil?

      st = by_stance[stance].to_a.empty? ? last[:stance] : stance
      list = by_stance[st].to_a
      return [nil, nil] if list.empty?

      vals = list.map(&:first)
      mean = (vals.sum.to_f / vals.size).round
      whose, what, mine, theirs = SEEN_TIPS[kind]
      n = vals.size
      span = n > 1 ? " (#{vals.min} to #{vals.max}, the oldest #{ago(list.first[2], at)} ago)" : ''
      span = span.sub(' now ago', ' just now')
      lv, lvs, = list.last
      where = "at #{stance_name(st) || 'an unknown'} stance"
      tip = if n == 1
              "#{mine} #{mean} vs #{theirs} #{lvs} on #{whose} last #{what.sub(/s\b/, '')} #{where}; only one so far."
            else
              "#{mine} #{mean}: the average of #{whose} last #{n} #{what} #{where}#{span}. " \
                "Last one: #{mine} #{lv} vs #{theirs} #{lvs}."
            end
      [mean.to_s, tip]
    end

    # What the part shows: one item per stat, each with its shorthand and
    # long name, Average (of the last combat rolls that showed it) and Current
    # (COMBAT OFFENSE / DEFENSE for the stance held now, else the latest).
    # offhand: whether a weapon is in the left hand; without one the off
    # hand AS (the second number) is left out of the value, kept in its tip.
    # Each item: { key:, short:, long:, avg:, avg_tip:, cur:, cur_tip: }.
    # @return [Hash] { items:, stance:, status:, reading:, none: }
    def view(at: now, offhand: true)
      readings, last_key, stance, inputs, reading, error, seen_now, rolls = @lock.synchronize do
        [@readings.dup, @last_key, @stance || stance_value, @inputs, @reading, @error, @seen.dup,
         @rolls.transform_values { |by| by.transform_values(&:dup) }]
      end
      key = readings.key?(stance) ? stance : last_key
      r = key.nil? ? nil : readings[key]
      off = (r && r[:offense]) || {}
      dfn = (r && r[:defense]) || {}
      items = []
      add = lambda do |key_, short, long, cur: nil, cur_tip: nil, seen: nil|
        av, at_ = seen ? average(rolls[seen], seen, stance, seen_now[seen], at) : [nil, nil]
        next if cur.nil? && av.nil?

        items << { key: key_, short: short, long: long, avg: av, avg_tip: at_, cur: cur&.to_s, cur_tip: cur_tip }
      end

      aim, weapons = Array(off[:as]).partition { |n, _| n.match?(/\ASpell Aim\z/i) }
      weapons.each_with_index do |(n, v), i|
        short = weapons.size == 1 ? 'pAS' : "#{n} AS"
        add.("pas#{i}", short, "Physical AS (#{n})", cur: offhand ? v : v.split(' / ').first, cur_tip: as_tip(n, v),
                                                     seen: i.zero? ? :pas : nil)
      end
      add.('pas', 'pAS', 'Physical AS', seen: :pas) if weapons.empty?
      _, v = aim.first
      add.('bas', 'bAS', 'Bolt AS', cur: v, cur_tip: v && "Spell Aim AS: #{v}", seen: :bas)
      uaf = Array(off[:other]).find { |abbr, *| abbr == 'UAF' }
      add.('uaf', 'UAF', 'Unarmed Attack Factor', cur: uaf&.at(1), cur_tip: uaf && "#{uaf[2]}: #{uaf[1]}", seen: :uaf)

      add.('cs', 'CS', 'Last spell CS', seen: :cs)
      Array(off[:cs]).each_with_index do |(name, val), i|
        short = CIRCLE_SHORT[name] || name[0, 3]
        add.("cs#{i}", "#{short} CS", "#{name} CS", cur: val, cur_tip: "#{name} CS: #{val}")
      end

      ds = Array(dfn[:ds]).to_h { |g| [g[:name], g] }
      DS_NAMES.each do |name, (short, long, kind)|
        g = ds[name]
        tip = g && begin
          parts = g[:parts].map { |pn, pd, av| "#{pn.downcase} #{pd} (#{av}%)" }.join(', ')
          "#{long} #{g[:total]}, #{g[:avoid]}% avoidance#{parts.empty? ? '' : " - #{parts}"}"
        end
        add.(kind.to_s, short, long, cur: g && g[:total], cur_tip: tip, seen: kind)
      end
      udf = Array(dfn[:other]).find { |abbr, *| abbr == 'UDF' }
      add.('udf', 'UDF', 'Unarmed Defense Factor', cur: udf&.at(1), cur_tip: udf && "#{udf[2]}: #{udf[1]}", seen: :udf)
      smr = Array(dfn[:other]).find { |abbr, *| abbr == 'SMR' }
      add.('smr', 'SMR', 'Maneuver roll', cur: smr && smr[1][/-?\d+%/], cur_tip: smr && "#{smr[2]}: #{smr[1]}") if smr

      add.('td', 'TD', 'Last spell TD', seen: :td)
      Array(dfn[:td]).sort_by { |t| TD_ORDER.index(t[:name]) || TD_ORDER.size }.each do |t|
        short, long = TD_NAMES[t[:name]] || [t[:name], "#{t[:name]} TD"]
        add.("td_#{short}", short, long, cur: t[:value], cur_tip: "#{long}: TD #{t[:td]}, CvA #{t[:cva]}, #{t[:value]} effective")
      end
      (Array(off[:other]) + Array(dfn[:other])).each do |abbr, val, long|
        next if %w[UAF UDF SMR].include?(abbr)

        add.("o_#{abbr}", abbr, long, cur: val, cur_tip: "#{long}: #{val}")
      end

      due = stance.nil? || stale?(stance, inputs)
      status = if reading then 'reading'
               elsif error && readings.empty? then 'no answer'
               elsif r && due then "#{ago(r[:at], at)}, update due"
               else ago(r && r[:at], at)
               end
      none = if error then "The game did not answer (#{error}); trying again soon."
             else 'Reading COMBAT OFFENSE and COMBAT DEFENSE...'
             end
      { items: items, stance: r ? stance_line(key) : nil, status: status.to_s, reading: reading ? true : false, none: none }
    end
  end
end

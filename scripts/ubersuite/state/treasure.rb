# Feet, treasure and kill tracker.

module UberSuiteWebUI
  # The experience numbers L2 shows by the doll: our own counts, with the
  # last hour summed from the gains seen since we started.

  def self.own_last_hour
    total = @exp[:total].to_i
    @hour_log ||= []
    @hour_mark ||= 0
    @hour_mark = 0 if total < @hour_mark
    @hour_log << [Time.now, total - @hour_mark] if total > @hour_mark
    @hour_mark = total
    cutoff = Time.now - 3600
    @hour_log.reject! { |t, _| t < cutoff }
    @hour_log.sum { |_, gain| gain }
  end

  def self.grind_state
    last = own_last_hour
    { pulse: commas(@exp[:last_pulse].to_i + @asc[:pulse].to_i), today: commas(UserVars.uberbar_xp_per_day),
      per_hour: commas(@exp[:per_hour]), last_hour: commas(last) }
  end

  # --- treasure, at feet and killtracker (L3) ---------------------------------
  # What is at your feet: Lich's Inventory snapshot, asked again when a game
  # line says something arrived at or left your feet.

  TREASURE_SKIP = /message board|cart|disk|door|patchworked saiful sphere|stairs|shop|swirled steel bowl full of sticks|wastebin|wide-mouthed wicker basket|rubbish bin|portal|barrel|arch|establishment|hut|gate|locksmith|firefly|cask|table|cafe|bench|shanty|plant|twisted pile of metal|puppy|flying .*? tome/i.freeze
  TREASURE_TYPES = /ammo|armor|box|clothing|collectible|cursed|gem|herb|jewelry|junk|magic|reagent|scarab|scroll|skin|uncommon|valuable|wand|weapon/i.freeze
  FEET_LINE_RE = /\bat your feet\b|\balongside you\b/i.freeze
  FEET_NOISE_RE = /dead at your feet|nothing (?:stowable )?placed alongside you|placed alongside you:|roomDesc|<compo|<compDef|<dialogData|<pushStream id=.(?:thoughts|talk|whisper|lnet|speech)/i.freeze
  FEET_HOOK = 'ubersuite_webui_feet'.freeze

  def self.watch_feet
    DownstreamHook.add(FEET_HOOK, proc do |line|
      @feet_dirty = true if line.is_a?(String) && line =~ FEET_LINE_RE && line !~ FEET_NOISE_RE
      line
    end, persist: false)
  end

  def self.item_rec(obj)
    type = obj.respond_to?(:type) ? obj.type.to_s : ''
    spec = if type =~ /gem|jewelry|valuable/i then 'gem.gem'
           elsif type =~ /box/i then 'chest.treasure'
           elsif type =~ /scroll|magic|wand/i then 'sack.treasure'
           else 'coin.treasure'
           end
    noun = obj.respond_to?(:noun) ? obj.noun.to_s : ''
    { id: obj.id.to_s, name: obj.name.to_s.sub(/\A(?:an?|some|the)\s+/i, ''), noun: noun.empty? ? nil : noun, icon: spec }
  end

  def self.feet_items
    return [] unless defined?(Lich::Common::Inventory)

    inv = Lich::Common::Inventory
    refresh_feet(inv) if (%w[l3 l4 l5].include?(settings['design']) || board?(settings['design']))
    snap = inv.current
    return [] unless snap

    here = XMLData.room_id.to_i
    there = snap.room_id.to_i
    return [] if here.positive? && there.positive? && here != there

    hands = [GameObj.right_hand&.id, GameObj.left_hand&.id].compact.map(&:to_s)
    Array(snap.at_feet).reject { |item| hands.include?(item.id.to_s) }
  end

  # The inventory request returns the whole tree, so ask only after a feet
  # line (or once, when there is no snapshot yet), at most every 3 seconds.
  def self.refresh_feet(inv)
    return if @feet_thread&.alive?

    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return if now < @feet_next.to_f
    return unless @feet_dirty || (!inv.current && !@feet_tried)
    return unless checkrt.to_i.zero?

    @feet_dirty = false
    @feet_tried = true
    @feet_next = now + 3
    @feet_thread = Thread.new { inv.refresh rescue nil }
  end

  def self.reset_text(seconds)
    return 'soon' if seconds <= 0
    return "#{seconds / 86_400}d" if seconds > 86_400
    return "#{seconds / 3600}h" if seconds > 3600

    "#{[seconds / 60, 1].max}m"
  end

  # Killtracker resets its monthly count on the 1st, US Eastern.
  def self.monthly_reset(now)
    require 'tzinfo'
    eastern = TZInfo::Timezone.get('America/New_York')
    local = eastern.to_local(now)
    nxt = Date.new(local.year, local.month, 1) >> 1
    eastern.local_time(nxt.year, nxt.month, 1)
  rescue LoadError, StandardError
    nxt = Date.new(now.year, now.month, 1) >> 1
    Time.new(nxt.year, nxt.month, 1)
  end

  def self.killtracker_state
    kt = $killtracker if defined?($killtracker)
    return unless kt.is_a?(Hash) && Script.running?('killtracker')

    now = Time.now
    { searches: kt[:weekly_ascension_searches].to_i, since_gem: kt[:searches_since_jewel].to_i,
      week_gem: kt[:weekly_gemstone].to_i, month_gem: kt[:monthly_gemstones].to_i,
      codex: kt[:weekly_codex].to_i, codex_cap: (kt[:codex_cap] || 10).to_i,
      dust: kt[:weekly_dust].to_i, since_dust: kt[:searches_since_dust].to_i,
      week_reset: reset_text(kt[:cached_reset_time].to_i - now.to_i),
      month_reset: reset_text((monthly_reset(now) - now).to_i) }
  end

  def self.treasure_state
    loot = (GameObj.loot || []).select { |o| o.name.to_s !~ TREASURE_SKIP && o.type.to_s =~ TREASURE_TYPES }
    { loot: loot.map { |o| item_rec(o) }, feet: feet_items.map { |o| item_rec(o) },
      killtracker: safely('killtracker', nil) { killtracker_state },
      names: settings['treasure-names'] == 'noun' ? 'noun' : 'full' }
  end
end
